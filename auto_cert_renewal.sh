#!/bin/bash
# 无参数供 cron 扫描续签；指定域名默认只测试签发。
set -euo pipefail
umask 077

certs_directory="/home/web/certs/"
days_before_expiry=10
webroot=/home/web/letsencrypt

usage() { printf '用法：%s [域名 [--deploy]]\n无参数：只续签剩余不超过 %s 天的证书。指定域名默认测试；--deploy 手动正式签发。\n' "$0" "$days_before_expiry" >&2; }
if [[ $# -gt 2 || ( $# -eq 2 && "$2" != --deploy && "$2" != --renew-due ) ]]; then usage; exit 2; fi
(( EUID == 0 )) || { echo '请用 root 运行。' >&2; exit 1; }

certs=${certs_directory%/}
[[ -d "$webroot/.well-known/acme-challenge" ]] || { echo '验证目录不存在。' >&2; exit 1; }

if (( $# == 0 )); then
    shopt -s nullglob
    status=0
    for cert_file in "$certs"/*_cert.pem; do
        domain=${cert_file##*/}
        domain=${domain%_cert.pem}
        "$BASH" "$0" "$domain" --renew-due || status=1
        printf '%s\n' '--------------------------'
    done
    exit "$status"
fi

domain=$1
[[ "$domain" =~ ^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$ && ${#domain} -le 253 ]] || { echo '请输入小写域名。' >&2; exit 2; }
args=(certonly --webroot -w "$webroot" -d "$domain" --cert-name "$domain" --non-interactive --agree-tos --key-type ecdsa)
if [[ -n ${CERTBOT_EMAIL:-} ]]; then args+=(--email "$CERTBOT_EMAIL"); else args+=(--register-unsafely-without-email); fi

if [[ $# -eq 1 ]]; then
    work=$(mktemp -d /run/kejilion-acme-test.XXXXXX)
    trap 'rm -rf -- "$work"' EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    trap 'exit 129' HUP
    certbot "${args[@]}" --dry-run --config-dir "$work/config" --work-dir "$work/work" --logs-dir "$work/logs"
    echo 'webroot 测试签发通过；未部署证书，未重载 nginx。'
    exit 0
fi

exec 9>/run/kejilion-cert-renewal.lock
flock -n 9 || { echo '续签任务正在执行，请稍后再试。' >&2; exit 1; }
cert="$certs/${domain}_cert.pem"
key="$certs/${domain}_key.pem"
[[ -f "$cert" && ! -L "$cert" && -f "$key" && ! -L "$key" ]] || { echo '未找到现有站点的证书和私钥；本脚本不用于首次建站。' >&2; exit 1; }
if [[ $2 = --renew-due ]]; then
    printf '检查证书过期日期： %s\n' "$domain"
    if ! enddate=$(LC_ALL=C openssl x509 -in "$cert" -noout -enddate) ||
       ! expiry=$(LC_ALL=C date -d "${enddate#notAfter=}" +%s); then
        printf '%s 现有证书无法解析，未续签。\n' "$domain" >&2
        exit 1
    fi
    printf '过期日期： %s\n' "${enddate#notAfter=}"
    remaining=$((expiry - $(date +%s)))
    if (( remaining > days_before_expiry * 86400 )); then
        printf '证书仍然有效，距离过期还有 %s 天。\n' "$((remaining / 86400))"
        exit 0
    fi
    printf '%s 证书剩余不超过 %s 天，开始续签。\n' "$domain" "$days_before_expiry"
fi
docker exec nginx nginx -t
certbot "${args[@]}" --force-renewal

work=$(mktemp -d "$certs/.cert-deploy.XXXXXX")
replace_started=0
cleanup() {
    local rc=$?
    if (( replace_started )); then
        if cp -p -- "$work/old-cert" "$work/restore-cert" &&
           cp -p -- "$work/old-key" "$work/restore-key" &&
           mv -fT -- "$work/restore-cert" "$cert" && mv -fT -- "$work/restore-key" "$key"; then
            echo '部署未完成，已恢复原证书和私钥。' >&2
        else
            echo "恢复失败；原文件保留在 $work，请立即检查。" >&2
            return 1
        fi
    fi
    rm -rf -- "$work"
    return "$rc"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

lineage="/etc/letsencrypt/live/$domain"
install -m 0644 -- "$lineage/fullchain.pem" "$work/new-cert"
install -m 0600 -- "$lineage/privkey.pem" "$work/new-key"
openssl x509 -in "$work/new-cert" -noout -checkend 0
[[ $(LC_ALL=C openssl x509 -in "$work/new-cert" -noout -checkhost "$domain") == "Hostname $domain does match certificate" ]] || { echo '证书域名不匹配。' >&2; exit 1; }
openssl x509 -in "$work/new-cert" -noout -pubkey > "$work/cert-pubkey"
openssl pkey -in "$work/new-key" -pubout > "$work/key-pubkey"
cmp -s "$work/cert-pubkey" "$work/key-pubkey" || { echo '证书和私钥不匹配。' >&2; exit 1; }
cp -p -- "$cert" "$work/old-cert"
cp -p -- "$key" "$work/old-key"
replace_started=1
mv -fT -- "$work/new-cert" "$cert"
mv -fT -- "$work/new-key" "$key"
docker exec nginx nginx -t
docker exec nginx nginx -s reload
replace_started=0
printf '%s 新证书已部署，已向 nginx 发出热重载信号。\n' "$domain"
