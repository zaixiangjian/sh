#!/bin/bash

# ======================================================
# 基础配置
# ======================================================
CONFIG_FILE="/etc/caddy/Caddyfile"
BACKUP_DIR="/home/web"
RESTORE_DIRS=("/home" "/root" "$BACKUP_DIR")
BACKUP_KEEP=3
CADDY_DATA_DIR="/var/lib/caddy/.local/share/caddy"
CADDY_BIN="/usr/bin/caddy"
CADDY_STATE_DIR="/var/lib/caddy"
CADDY_UNIT_FILE="/etc/systemd/system/caddy.service"

# 颜色定义
GREEN="\033[32m"
RED="\033[31m"
YELLOW="\033[33m"
CYAN="\033[36m"
RESET="\033[0m"

# ======================================================
# 核心功能函数
# ======================================================

# 1. 安装 Caddy
install_caddy() {
    echo -e "${GREEN}🔄 正在检查并安装/修复 Caddy...${RESET}"
    
    # 基础依赖安装（非交互，保留现有 Caddyfile，避免 dpkg 卡在配置文件确认）
    export DEBIAN_FRONTEND=noninteractive
    chmod 1777 /tmp 2>/dev/null || true
    apt-get update && apt-get install -y -o Dpkg::Options::="--force-confold" sudo curl ca-certificates gnupg lsb-release

    if command -v caddy >/dev/null 2>&1; then
        if ! caddy version >/dev/null 2>&1; then
            echo -e "${YELLOW}⚠️ 检测到 Caddy 已损坏，准备强制修复...${RESET}"
            rm -f /usr/bin/caddy
        fi
    fi

    if ! command -v caddy >/dev/null 2>&1; then
        curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' | gpg --dearmor --yes -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
        curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' | tee /etc/apt/sources.list.d/caddy-stable.list
        apt-get update && apt-get install -y -o Dpkg::Options::="--force-confold" caddy
    fi

    # --- 关键改进点 ---
    # 不管 apt 有没有创建用户，我们都调用修复函数强制补齐用户和权限
    fix_caddy_env cloudflare || return 1

    echo -e "${GREEN}✨ Caddy 就绪：$(caddy version)${RESET}"
}

# 2. 添加普通反向代理
add_domain() {
    # --- 1. 输入校验 ---
    while true; do
        read -rp "请输入你的域名（例如 www.123.com）: " DOMAIN || return 0
        [[ -n "$DOMAIN" ]] && break
        echo "❌ 域名不能为空"
    done

    while true; do
        read -rp "请输入反向代理端口（例如 8008）: " PORT || return 0
        valid_caddy_port "$PORT" && break
        echo "❌ 端口必须是 1–65535 的整数"
    done

    while true; do
        read -rp "请输入该网站的备注（必填，例如：网盘）: " COMMENT || return 0
        [[ -n "$COMMENT" ]] && break
        echo "❌ 备注不能为空，良好的备注是后期维护的关键"
    done

    # --- 2. 查重逻辑（防止配置冲突） ---
    if grep -Fq -- "$DOMAIN" "$CONFIG_FILE"; then
        echo "⚠️  域名 $DOMAIN 已存在于 Caddyfile 中，请勿重复添加！"
        read -rp "按回车返回..." _
        return
    fi

    # --- 3. 写入配置（带备注） ---
    # 格式：# [备注] 域名
    echo "📝 正在添加 $DOMAIN 的配置..."
    append_caddy_config <<EOF || return 1

# TAG: $COMMENT
$DOMAIN {
    reverse_proxy 127.0.0.1:$PORT {
        header_up X-Real-IP {client_ip}
        header_up -CF-Connecting-IP
    }
}
EOF


    echo "✅ 域名 $DOMAIN 已成功添加！"
    sleep 2
}

# 3. 重载配置
reload_caddy() {
    echo "▶️ 正在重载 Caddy 配置..."
    if systemctl reload caddy; then
        echo -e "${GREEN}✅ 重载成功${RESET}"
    else
        echo -e "${RED}❌ 重载失败${RESET}"
    fi
    sleep 2
}

# 4. 重启 Caddy
restart_caddy() {
    echo "🔁 正在重启 Caddy..."
    if systemctl restart caddy; then
        echo -e "${GREEN}✅ 重启成功${RESET}"
    else
        echo -e "${RED}❌ 重启失败${RESET}"
    fi
    sleep 2
}

# 5. 停止 Caddy
stop_caddy() {
    echo "🛑 正在停止 Caddy..."
    if systemctl stop caddy; then
        echo -e "${RED}❌ 已停止${RESET}"
    else
        echo -e "${RED}❌ 停止操作失败${RESET}"
    fi
    sleep 2
}

# 6. 添加 TLS Skip Verify 反向代理（已修正为多行格式）
add_tls_skip_verify() {
    read -rp "请输入你的域名: " DOMAIN && read -rp "请输入端口: " PORT && read -rp "请输入该网站的备注（必填）: " COMMENT || return 0
    valid_caddy_port "$PORT" || { echo '端口无效。' >&2; return 1; }
    
    append_caddy_config <<EOF || return 1

# TAG: $COMMENT
$DOMAIN {
    reverse_proxy https://127.0.0.1:$PORT {
        transport http {
            tls_insecure_skip_verify
        }
        header_up X-Real-IP {client_ip}
        header_up -CF-Connecting-IP
    }
}
EOF
    echo "✅ TLS Skip Verify 配置已添加！"
    sleep 2
}

# 7. Mailcow 配置
add_mailcow_config() {
    read -rp "请输入你的主域名: " DOMAIN && read -rp "请输入反向代理端口: " PORT && read -rp "请输入该网站的备注: " COMMENT || return 0
    valid_caddy_port "$PORT" || { echo '端口无效。' >&2; return 1; }
    append_caddy_config <<EOF || return 1

# TAG: $COMMENT
$DOMAIN, autodiscover.$DOMAIN, autoconfig.$DOMAIN {
    reverse_proxy 127.0.0.1:$PORT {
        header_up X-Real-IP {client_ip}
        header_up -CF-Connecting-IP
    }
}
EOF
    echo "✅ Mailcow 配置已添加！"
    sleep 2
}

# 8. 删除指定域名配置 (样式完全按照您的要求)
delete_config() (
    if [ ! -s "$CONFIG_FILE" ]; then echo "❌ 配置文件为空" ; return ; fi

    echo "=============================="
    echo "      🗑 删除配置管理"
    echo "=============================="
    
    local tmp i start end label selected answer
    local -a rows=()
    tmp=$(mktemp -d) || return 1
    trap 'rm -rf -- "$tmp"' EXIT
    cp -p -- "$CONFIG_FILE" "$tmp/original" || return 1
    awk '
        !start && /^# TAG: / {tag=substr($0,8); first=NR; next}
        !start && /^[^#[:space:]{}].*[[:space:]]\{[[:space:]]*$/ {start=(first==NR-1?first:NR); name=$0; sub(/[[:space:]]*\{[[:space:]]*$/, "",name); if(start==NR)tag=""}
        start && /^}[[:space:]]*$/ {printf "%d\t%d\t[%s] %s\n",start,NR,(tag==""?"无备注":tag),name; start=first=0; tag=""}
    ' "$tmp/original" > "$tmp/list" || return 1
    mapfile -t rows < "$tmp/list"
    
    if [ ${#rows[@]} -eq 0 ]; then echo "⚠️ 未发现配置" ; return ; fi

    for i in "${!rows[@]}"; do
        IFS=$'\t' read -r start end label <<< "${rows[i]}"
        printf '%s. %s\n' "$((i+1))" "$label"
    done
    echo "=============================="
    echo "详细信息"
    echo "=============================="
    list_config_internal
    echo "=============================="

    IFS= read -r -p "请输入要删除的序号: " selected || return 0
    if [[ ! $selected =~ ^[1-9][0-9]{0,6}$ ]] || ((selected>${#rows[@]})); then
        echo "❌ 无效选择" ; return
    fi

    IFS=$'\t' read -r start end label <<< "${rows[selected-1]}"
    IFS= read -r -p "确定要删除 $label 吗？(y/n): " answer && [[ $answer == y || $answer == Y ]] || return 0
    awk -v a="$start" -v b="$end" 'NR<a || NR>b' "$tmp/original" > "$tmp/new" || return 1
    apply_caddy_config "$tmp/new" "$tmp/original" || return 1
    printf '已删除：%s\n' "$label"
)

caddy_archives() (
    set -o pipefail
    local dir file name stamp
    local -A seen=()
    shopt -s nullglob
    for dir in "$@"; do
        [[ -d $dir ]] || continue
        for file in "$dir"/caddy-*.tar.gz; do
            [[ -f $file && ! -L $file ]] || continue
            name=${file##*/}
            [[ $name =~ ^caddy-([0-9]{8}-[0-9]{6})\.tar\.gz$ ]] || continue
            stamp=${BASH_REMATCH[1]}
            file=$(realpath -e -- "$file") || exit 1
            [[ ${seen[$file]+x} ]] && continue
            seen[$file]=1
            printf '%s\t%s\0' "$stamp" "$file"
        done
    done | LC_ALL=C sort -zr | cut -z -f2-
)

# Validate paths and file types before extraction. Never install a binary/unit from an archive.
caddy_extract_backup() {
    python3 - "$1" "$2" <<'PY'
import pathlib, shutil, sys, tarfile
archive, dest = sys.argv[1], pathlib.Path(sys.argv[2])
with tarfile.open(archive, 'r:gz') as tf:
    members = tf.getmembers()
    seen = set()
    for m in members:
        name = m.name
        if (any(x in ('', '.', '..') for x in name.split('/')) or name in seen
            or not (m.isfile() or m.isdir())
            or not (name in ('etc/caddy', 'var/lib/caddy', 'etc/systemd/system/caddy.service', 'usr/bin/caddy')
                    or name.startswith(('etc/caddy/', 'var/lib/caddy/')))):
            sys.exit('拒绝不安全或未知的 Caddy 备份条目。')
        seen.add(name)
    if not any(m.name == 'etc/caddy/Caddyfile' and m.isfile() for m in members):
        sys.exit('备份缺少 Caddyfile。')
    for m in members:
        if m.name in ('etc/systemd/system/caddy.service', 'usr/bin/caddy'):
            continue
        target = dest / m.name
        if m.isdir():
            target.mkdir(parents=True, exist_ok=True)
        else:
            target.parent.mkdir(parents=True, exist_ok=True)
            with tf.extractfile(m) as src, target.open('xb') as out:
                shutil.copyfileobj(src, out)
PY
}

backup_caddy() (
    umask 077
    local tmp out i active=0 restart_failed=0
    local -a entries=(etc/caddy var/lib/caddy) archives=()
    command -v python3 >/dev/null || { echo '备份需要 python3。' >&2; exit 1; }
    [[ -f $CONFIG_FILE && -d /var/lib/caddy && ! -L $BACKUP_DIR ]] || { echo '缺少 Caddy 配置或数据目录，或备份目录为链接。' >&2; exit 1; }
    mkdir -p -- "$BACKUP_DIR" || exit 1
    tmp=$(mktemp -d "$BACKUP_DIR/.caddy-backup.XXXXXX") || exit 1
    cleanup() {
        local rc=$?
        trap - EXIT
        if ((active)); then systemctl start caddy || rc=1; fi
        rm -rf -- "$tmp"
        exit "$rc"
    }
    trap cleanup EXIT
    trap 'exit 1' HUP INT TERM
    if systemctl is-active --quiet caddy; then systemctl stop caddy || exit 1; active=1; fi
    for i in etc/systemd/system/caddy.service usr/bin/caddy; do
        if [[ -f /$i && ! -L /$i ]]; then entries+=("$i"); fi
    done
    tar -czf "$tmp/archive" -C / "${entries[@]}" && gzip -t "$tmp/archive" &&
        mkdir "$tmp/check" && caddy_extract_backup "$tmp/archive" "$tmp/check" || exit 1
    while :; do
        local stamp
        stamp=$(date +%Y%m%d-%H%M%S) || exit 1
        out="$BACKUP_DIR/caddy-$stamp.tar.gz"
        if ln -T -- "$tmp/archive" "$out"; then break; fi
        [[ -e $out || -L $out ]] || exit 1
        sleep 1
    done
    if ((active)); then
        if systemctl start caddy && systemctl is-active --quiet caddy; then active=0
        else restart_failed=1; printf '备份已验证并保留，但 Caddy 启动失败：%s\n' "$out" >&2; fi
    fi
    printf '备份完成：%s\n' "$out"
    ((restart_failed == 0)) || exit 1
    caddy_archives "$BACKUP_DIR" > "$tmp/list" || exit 1
    mapfile -d '' -t archives < "$tmp/list"
    for ((i=BACKUP_KEEP;i<${#archives[@]};i++)); do
        [[ ! ${archives[i]} -ef $out ]] || { echo '新归档时间异常，未清理旧备份。' >&2; exit 1; }
    done
    for ((i=BACKUP_KEEP;i<${#archives[@]};i++)); do rm -- "${archives[i]}" || exit 1; done
)

restore_caddy_smart() (
    umask 077
    local tmp n selected answer recovered cfg cs='' ds='' active=0 cm=0 dm=0 cn=0 dn=0 failed=0
    local -a archives=()
    command -v python3 >/dev/null || { echo '恢复需要 python3。' >&2; exit 1; }
    tmp=$(mktemp -d) || exit 1
    trap 'if [[ -n $cs && -e $cs/old || -n $ds && -e $ds/old ]]; then printf "保留恢复材料：%s %s\n" "$cs" "$ds" >&2; else rm -rf -- "$tmp"; [[ -z $cs ]] || rm -rf -- "$cs"; [[ -z $ds ]] || rm -rf -- "$ds"; fi' EXIT
    caddy_archives "${RESTORE_DIRS[@]}" > "$tmp/list" || exit 1
    mapfile -d '' -t archives < "$tmp/list"
    ((${#archives[@]})) || { echo '未找到符合命名格式的 Caddy 备份。'; exit 0; }
    echo '检测到以下备份文件：'
    for n in "${!archives[@]}"; do printf '%s. %s\n' "$((n+1))" "${archives[n]}"; done
    IFS= read -r -p '请选择要恢复的备份编号（回车恢复最新备份，0 取消）：' n || exit 0
    n=${n:-1}; [[ $n != 0 ]] || exit 0
    [[ $n =~ ^[1-9][0-9]{0,6}$ ]] && ((n<=${#archives[@]})) || { echo '备份编号无效。' >&2; exit 1; }
    selected=${archives[n-1]}
    mkdir "$tmp/extract" && gzip -t "$selected" && caddy_extract_backup "$selected" "$tmp/extract" || exit 1
    printf '备份：%s\n恢复目标：%s 和 /var/lib/caddy（保留同名现有站点和证书）。\n' "$selected" "$CONFIG_FILE"
    IFS= read -r -p '请输入 yes 确认恢复：' answer && [[ $answer == yes ]] || { echo '已取消恢复。'; exit 0; }
    recovered="$tmp/extract/etc/caddy/Caddyfile"
    if [[ -f $CONFIG_FILE ]]; then
        cp -- "$CONFIG_FILE" "$tmp/merged" || exit 1
        awk '
            function addresses(line, remember,    a,n,i,k,conflict) {
                sub(/[[:space:]]*\{[[:space:]]*$/, "",line)
                n=split(tolower(line),a,/[[:space:],]+/)
                for(i=1;i<=n;i++) {
                    k=a[i]; if(k=="") continue
                    if(k ~ /^https:\/\//) sub(/^https:\/\//,"",k)
                    if(k !~ /^http:\/\//) sub(/:443$/,"",k)
                    if(remember) existing[k]=1
                    else if(k in existing) conflict=1
                }
                return conflict
            }
            FILENAME==ARGV[1] {if (/^[^#[:space:]{}].*[[:space:]]\{[[:space:]]*$/) addresses($0,1); next}
            /^# TAG: / && !inside {tag=$0; next}
            /^[^#[:space:]{}].*[[:space:]]\{[[:space:]]*$/ && !inside {
                inside=1; emit=!addresses($0,0)
                if(emit) {addresses($0,1); print ""; if(tag!="") print tag}
                else print "保留现有站点，跳过地址重叠的备份块：" $0 > "/dev/stderr"
                tag=""
            }
            inside && emit {print}
            inside && /^}[[:space:]]*$/ {inside=0; emit=0}
        ' "$CONFIG_FILE" "$recovered" >> "$tmp/merged" || exit 1
    else
        cp -- "$recovered" "$tmp/merged" || exit 1
    fi
    cfg=$(dirname "$CONFIG_FILE")
    for n in "$cfg" "$CADDY_STATE_DIR"; do [[ ! -L $n && ( ! -e $n || -d $n ) ]] || exit 1; done
    [[ ! -L $CONFIG_FILE ]] || exit 1
    cs=$(mktemp -d -- "$(dirname "$cfg")/.caddy-restore.XXXXXX") || exit 1
    ds=$(mktemp -d -- "$(dirname "$CADDY_STATE_DIR")/.caddy-restore.XXXXXX") || exit 1
    if [[ -d $cfg ]]; then cp -a -- "$cfg" "$cs/new"; else mkdir "$cs/new"; fi || exit 1
    cp -an -- "$tmp/extract/etc/caddy/." "$cs/new/" || exit 1
    cp -- "$tmp/merged" "$cs/new/${CONFIG_FILE##*/}" || exit 1
    prepare_cf_trust "$cs/new/${CONFIG_FILE##*/}" "$tmp/cf-candidate" "$recovered" &&
        cp -- "$tmp/cf-candidate" "$cs/new/${CONFIG_FILE##*/}" || exit 1
    if command -v caddy >/dev/null; then
        caddy validate --config "$cs/new/${CONFIG_FILE##*/}" --adapter caddyfile || { echo '候选配置无效，未停止服务。' >&2; exit 1; }
    fi
    systemctl is-active --quiet caddy && active=1
    if ((active)); then systemctl stop caddy || exit 1; fi
    stage_restore() {
        if [[ -d $CADDY_STATE_DIR ]]; then cp -a -- "$CADDY_STATE_DIR" "$ds/new"; else mkdir "$ds/new"; fi || return 1
        if [[ -d $tmp/extract/var/lib/caddy ]]; then cp -an -- "$tmp/extract/var/lib/caddy/." "$ds/new/" || return 1; fi

        if [[ -d $cfg ]]; then mv -T -- "$cfg" "$cs/old" || return 1; cm=1; fi
        mv -T -- "$cs/new" "$cfg" || return 1; cn=1
        if [[ -d $CADDY_STATE_DIR ]]; then mv -T -- "$CADDY_STATE_DIR" "$ds/old" || return 1; dm=1; fi
        mv -T -- "$ds/new" "$CADDY_STATE_DIR" || return 1; dn=1
        fix_caddy_env && systemctl is-active --quiet caddy
    }
    if stage_restore; then
        rm -rf -- "$cs/old" "$ds/old" || { echo 'Caddy 已启动，但旧数据暂存目录清理失败。' >&2; exit 1; }
        echo '恢复完成，Caddy 正在运行。'; exit 0
    fi
    if ((cn || dn)) && systemctl is-active --quiet caddy; then systemctl stop caddy || failed=1; fi
    if ((cn)); then mv -T -- "$cfg" "$cs/failed" || failed=1; fi
    if ((dn)); then mv -T -- "$CADDY_STATE_DIR" "$ds/failed" || failed=1; fi
    if ((cm)); then mv -T -- "$cs/old" "$cfg" || failed=1; fi
    if ((dm)); then mv -T -- "$ds/old" "$CADDY_STATE_DIR" || failed=1; fi
    if ((active && !failed)); then systemctl start caddy && systemctl is-active --quiet caddy || failed=1; fi
    if ((failed)); then trap - EXIT; printf '恢复失败且回滚未完成，保留材料：%s %s %s\n' "$cs" "$ds" "$tmp" >&2
    else echo '恢复失败，已还原恢复前的配置和数据。' >&2; fi
    exit 1
)

# 内部详细列表格式化输出
list_config_internal() {
    awk '
    BEGIN { tag = ""; block = ""; inside = 0 }
    /^# TAG: / { tag = substr($0, 8); next }
    /^[^# \t].*{$/ { inside = 1; block = $0; next }
    inside == 1 {
        block = block "\n" $0
        if ($0 ~ /^}/) {
            printf "[\033[36m%s\033[0m] %s\n\n", (tag==""?"无备注":tag), block
            tag = ""; block = ""; inside = 0
        }
    }' "$CONFIG_FILE"
}

# 菜单详细展示
list_config() {
    echo "=============================="
    echo "      🛠 Caddy 管理脚本"
    echo "📄 当前配置内容："
    echo "=============================="
    if [ ! -s "$CONFIG_FILE" ]; then echo "⚠️ 无配置。" ; return ; fi
    list_config_internal
}

# 其他维护功能
show_version() { caddy version ; }
view_logs() { journalctl -u caddy -f ; }
status_caddy() { systemctl status caddy ; }
uninstall_caddy() {
    local answer state package cfg
    cfg=$(dirname "$CONFIG_FILE")
    printf '将卸载普通版 Caddy，删除程序、服务及其覆盖配置、站点和证书。保留备份及 CaddyDNS。\n'
    IFS= read -r -p '请输入 yes 确认卸载：' answer && [[ $answer == yes ]] || { echo '已取消卸载。'; return 0; }
    state=$(systemctl show caddy.service -p LoadState --value) || return 1
    if [[ $state != not-found ]]; then
        systemctl stop caddy.service && systemctl disable caddy.service || return 1
    fi
    package=$(dpkg-query -W -f='${db:Status-Status}' caddy 2>/dev/null) || package=not-installed
    if [[ $package != not-installed ]]; then apt-get purge -y caddy || return 1; fi
    rm -f -- "$CADDY_BIN" "$CADDY_UNIT_FILE" || return 1
    rm -rf -- "${CADDY_UNIT_FILE}.d" "$cfg" "$CADDY_STATE_DIR" || return 1
    systemctl daemon-reload || return 1
    [[ ! -e $CADDY_BIN && ! -e $CADDY_UNIT_FILE && ! -e ${CADDY_UNIT_FILE}.d && ! -e $cfg && ! -e $CADDY_STATE_DIR ]] || return 1
    echo '普通版 Caddy 已卸载，备份及 CaddyDNS 保留。'
}



# 00. 更新 Caddy
update_caddy() (
    local OLD_VERSION NEW_VERSION ARCH TMP_FILE tmp config_candidate='' active=0 rollback_failed=0
    echo -e "${YELLOW}🚀 正在检查 Caddy 更新...${RESET}"

    # 当前版本
    [[ -x $CADDY_BIN && ! -L $CADDY_BIN && -f $CONFIG_FILE ]] || { echo '未找到现有程序或配置，请先安装或修复。' >&2; return 1; }
    OLD_VERSION=$("$CADDY_BIN" version) || return 1

    # 检测架构
    ARCH=$(uname -m)
    [[ "$ARCH" == "x86_64" ]] && ARCH="amd64"
    [[ "$ARCH" == "aarch64" || "$ARCH" == "arm64" ]] && ARCH="arm64"

    # 下载官方最新 Caddy
    tmp=$(mktemp -d -- "$(dirname "$CADDY_BIN")/.caddy-update.XXXXXX") || return 1
    trap '[[ -z $config_candidate ]] || rm -f -- "$config_candidate"; rm -rf -- "$tmp"' EXIT
    TMP_FILE="$tmp/candidate"
    echo "⏳ 下载官方最新 Caddy..."
    if ! curl -fsSL --max-time 120 "https://caddyserver.com/api/download?os=linux&arch=$ARCH" -o "$TMP_FILE" || [[ ! -s $TMP_FILE ]]; then
        echo -e "${RED}❌ 下载失败，可能网络或文件问题${RESET}"
        return 1
    fi

    chmod 755 "$TMP_FILE" || return 1

    # 检查版本
    NEW_VERSION=$("$TMP_FILE" version 2>/dev/null) && [[ $NEW_VERSION =~ ^v[0-9]+\.[0-9]+\.[0-9]+([[:space:]]|$) ]] || { echo '候选程序版本校验失败。' >&2; return 1; }
    if [[ ${OLD_VERSION%% *} == "${NEW_VERSION%% *}" ]]; then
        echo -e "${GREEN}✅ 已是最新版本 ($NEW_VERSION)${RESET}"
        refresh_caddy_cf_trust
        return $?
    fi

    local latest
    latest=$(printf '%s\n' "${OLD_VERSION%% *}" "${NEW_VERSION%% *}" | LC_ALL=C sort -V | tail -n 1) || return 1
    [[ $latest == "${NEW_VERSION%% *}" ]] || { echo '候选版本低于现有版本，未降级。'; return 0; }
    config_candidate=$(mktemp -- "$(dirname "$CONFIG_FILE")/.Caddyfile.cf.XXXXXX") || return 1
    prepare_cf_trust "$CONFIG_FILE" "$config_candidate" || return 1
    "$TMP_FILE" validate --config "$config_candidate" --adapter caddyfile || return 1
    cp -p -- "$CADDY_BIN" "$tmp/old" && cp -p -- "$CONFIG_FILE" "$tmp/old-config" || return 1
    chmod --reference="$CONFIG_FILE" "$config_candidate" && chown --reference="$CONFIG_FILE" "$config_candidate" || return 1
    systemctl is-active --quiet caddy && active=1
    mv -T -- "$TMP_FILE" "$CADDY_BIN" || return 1
    if mv -T -- "$config_candidate" "$CONFIG_FILE" && systemctl restart caddy && systemctl is-active --quiet caddy; then
        printf '更新成功：%s → %s\n' "${OLD_VERSION%% *}" "${NEW_VERSION%% *}"; return 0
    fi
    mv -T -- "$tmp/old" "$CADDY_BIN" || rollback_failed=1
    cp -p -- "$tmp/old-config" "$CONFIG_FILE" || rollback_failed=1
    if ((!rollback_failed)); then
        if ((active)); then systemctl restart caddy && systemctl is-active --quiet caddy || rollback_failed=1
        else systemctl stop caddy || rollback_failed=1; fi
    fi
    if ((rollback_failed)); then trap - EXIT; printf '更新失败且回滚未完成，保留材料：%s\n' "$tmp" >&2
    else echo '更新失败，已恢复原程序和服务状态。' >&2; fi
    return 1
)



# 000. 一键修复运行环境
fix_caddy_env() {
    echo -e "${YELLOW}🛠 正在检测并修复 Caddy 运行环境...${RESET}"

    # 0. 修复 /tmp 权限。apt/gpg 需要普通 _apt 用户可写 /tmp；权限错误会导致 mkstemp Permission denied。
    chmod 1777 /tmp 2>/dev/null || true

    # 1. 如果 Caddy 未安装，优先 apt 安装；apt 失败则下载官方单文件兜底。
    if ! command -v caddy >/dev/null 2>&1; then
        echo -e "${YELLOW}⚠️ 未检测到 caddy，尝试安装...${RESET}"
        apt-get update && apt-get install -y -o Dpkg::Options::="--force-confold" caddy || {
            echo -e "${YELLOW}⚠️ apt 安装失败，尝试官方下载二进制...${RESET}"
            ARCH=$(uname -m)
            [[ "$ARCH" == "x86_64" ]] && ARCH="amd64"
            [[ "$ARCH" == "aarch64" || "$ARCH" == "arm64" ]] && ARCH="arm64"
            curl -fsSL "https://caddyserver.com/api/download?os=linux&arch=$ARCH" -o /usr/bin/caddy
            chmod +x /usr/bin/caddy
        }
    fi

    # 2. 补齐组
    grep -q "^caddy:" /etc/group || groupadd --system caddy

    # 3. 补齐用户
    if ! id "caddy" >/dev/null 2>&1; then
        useradd --system -g caddy -d /var/lib/caddy -s /usr/sbin/nologin -c "Caddy web server" caddy
        echo -e "${GREEN}✅ 已创建 caddy 用户${RESET}"
    fi

    # 4. 修正目录权限
    mkdir -p /etc/caddy /var/lib/caddy /var/log/caddy
    [ -f "$CONFIG_FILE" ] || cat > "$CONFIG_FILE" <<'EOF'
:80 {
    respond "Caddy is running"
}
EOF
    chown -R caddy:caddy /etc/caddy /var/lib/caddy /var/log/caddy

    # 5. 如果 service 缺失，创建 systemd 服务
    if ! systemctl cat caddy >/dev/null 2>&1; then
        cat > /etc/systemd/system/caddy.service <<'EOF'
[Unit]
Description=Caddy web server
Documentation=https://caddyserver.com/docs/
After=network-online.target
Wants=network-online.target

[Service]
Type=notify
User=caddy
Group=caddy
ExecStart=/usr/bin/caddy run --environ --config /etc/caddy/Caddyfile
ExecReload=/usr/bin/caddy reload --config /etc/caddy/Caddyfile --force
TimeoutStopSec=5s
LimitNOFILE=1048576
LimitNPROC=512
PrivateTmp=true
ProtectSystem=full
AmbientCapabilities=CAP_NET_BIND_SERVICE
CapabilityBoundingSet=CAP_NET_BIND_SERVICE
NoNewPrivileges=true

[Install]
WantedBy=multi-user.target
EOF
    fi

    # 6. 校验配置并启动
    if [[ ${1:-} == cloudflare ]]; then
        refresh_caddy_cf_trust prepare || return 1
    fi
    systemctl daemon-reload
    systemctl enable caddy >/dev/null 2>&1 || true
    if ! caddy validate --config "$CONFIG_FILE" --adapter caddyfile >/dev/null 2>&1; then
        echo -e "${RED}❌ Caddyfile 配置有误，请先修复: $CONFIG_FILE${RESET}"
        caddy validate --config "$CONFIG_FILE" --adapter caddyfile
        sleep 2
        return 1
    fi
    if systemctl restart caddy; then
        echo -e "${GREEN}✅ 环境修复成功，Caddy 已启动！${RESET}"
    else
        echo -e "${RED}❌ 启动失败，最近日志如下：${RESET}"
        journalctl -u caddy -n 40 --no-pager
        return 1
    fi
    sleep 2
}








prepare_cf_trust() (
    local input=$1 output=$2 fallback=${3:-} tmp family online=1
    umask 077
    tmp=$(mktemp -d) || return 1
    trap 'rm -rf -- "$tmp"' EXIT
    for family in 4 6; do
        if ! curl --proto '=https' -fsS --max-time 15 "https://www.cloudflare.com/ips-v$family" -o "$tmp/ips$family"; then online=0; break; fi
    done
    python3 - "$input" "$output" "$fallback" "$tmp" "$online" <<'PY'
import ipaddress, pathlib, re, sys
src, dst, fallback, tmp, online = sys.argv[1:]
start = '# BEGIN CADDY CLOUDFLARE TRUST'
end = '# END CADDY CLOUDFLARE TRUST'
block = re.compile(r'(?ms)^[ \t]*' + re.escape(start) + r'[ \t]*\n(.*?)^[ \t]*' + re.escape(end) + r'[ \t]*(?:\n|$)')
def split(text):
    matches = list(block.finditer(text))
    if text.count(start) != len(matches) or text.count(end) != len(matches) or len(matches) > 1:
        sys.exit('Cloudflare 托管标记异常，未修改配置。')
    return block.sub('', text), matches[0][1] if matches else ''
def networks(rows):
    nets = [ipaddress.ip_network(x) for x in rows]
    if not 0 < len(nets) <= 256 or {n.version for n in nets} != {4, 6} or any(
        not n.is_global or n.prefixlen < (8 if n.version == 4 else 16) for n in nets
    ): raise ValueError('清单无效')
    return ' '.join(dict.fromkeys(map(str, nets)))
text, current = split(pathlib.Path(src).read_text())
if re.search(r'(?m)^[ \t]*(?:servers|trusted_proxies|client_ip_headers)(?=\s|$)', text):
    sys.exit('已有自定义 servers 或代理信任配置，未覆盖；请手动合并。')
ranges = ''
if online == '1':
    try:
        rows = []
        for family in (4, 6):
            lines = (pathlib.Path(tmp) / f'ips{family}').read_text().splitlines()
            if not lines or any(ipaddress.ip_network(x).version != family for x in lines): raise ValueError()
            rows += lines
        ranges = networks(rows)
    except (OSError, ValueError):
        pass
if not ranges:
    if not fallback: sys.exit('无法获取有效的 Cloudflare 官方网段，未修改配置。')
    _, saved = split(pathlib.Path(fallback).read_text())
    for label, old in [('备份', saved), ('本机', current)]:
        if not old: continue
        saved_match = re.fullmatch(r'\s*servers\s*\{\s*trusted_proxies static ([0-9a-fA-F:/\. ]+)\s*client_ip_headers CF-Connecting-IP\s*\}\s*', old)
        if not saved_match: sys.exit('保存的 Cloudflare 网段配置格式异常。')
        try: ranges = networks(saved_match[1].split())
        except ValueError: sys.exit('保存的 Cloudflare 网段无效。')
        print(f'无法获取有效的最新网段，沿用{label}保存的清单。')
        break
    else: print('无法获取最新网段，备份和本机均无托管清单；不新增信任。')
else: print('使用最新 Cloudflare 官方 IPv4/IPv6 网段。')
# Rewrite only the two legacy rules generated by this manager in the main file.
text = re.sub(r'(?m)^([ \t]*)header_up[ \t]+X-Real-IP[ \t]+\{http.request.header.CF-Connecting-IP\}[ \t]*$',
              r'\1header_up X-Real-IP {client_ip}', text)
text = re.sub(r'(?m)^([ \t]*)header_up[ \t]+X-Forwarded-For[ \t]+\{http.request.header.CF-Connecting-IP\}[ \t]*$',
              r'\1header_up -CF-Connecting-IP', text)
if ranges:
    managed = (f'    {start}\n    servers {{\n        trusted_proxies static {ranges}\n'
               f'        client_ip_headers CF-Connecting-IP\n    }}\n    {end}\n')
    glob = re.match(r'\A(?:[ \t]*(?:#[^\n]*)?\n)*[ \t]*\{[ \t]*(?:#[^\n]*)?\n', text)
    text = text[:glob.end()] + managed + text[glob.end():] if glob else '{\n' + managed + '}\n\n' + text
pathlib.Path(dst).write_text(text)
PY
)

refresh_caddy_cf_trust() (
    local tmp
    [[ -f $CONFIG_FILE && ! -L $CONFIG_FILE ]] || { echo '未找到普通版 Caddyfile。' >&2; return 1; }
    tmp=$(mktemp -d -- "$(dirname "$CONFIG_FILE")/.caddy-cf.XXXXXX") || return 1
    trap 'rm -rf -- "$tmp"' EXIT
    cp -p -- "$CONFIG_FILE" "$tmp/original" || return 1
    prepare_cf_trust "$tmp/original" "$tmp/new" || return 1
    if cmp -s -- "$tmp/original" "$tmp/new"; then echo 'Cloudflare 信任配置无需变更。'; return 0; fi
    if [[ ${1:-} == prepare ]]; then
        local candidate
        candidate=$(mktemp -- "$(dirname "$CONFIG_FILE")/.Caddyfile.cf.XXXXXX") || return 1
        trap 'rm -f -- "$candidate"; rm -rf -- "$tmp"' EXIT
        command cat -- "$tmp/new" > "$candidate" && caddy validate --config "$candidate" --adapter caddyfile &&
            chmod --reference="$CONFIG_FILE" "$candidate" && chown --reference="$CONFIG_FILE" "$candidate" &&
            cmp -s -- "$tmp/original" "$CONFIG_FILE" && mv -T -- "$candidate" "$CONFIG_FILE" || return 1
    else
        apply_caddy_config "$tmp/new" "$tmp/original" || return 1
    fi
    echo '已启用 Cloudflare 真实 IP 信任；不限制直连。'
)

valid_caddy_port() { [[ $1 =~ ^[0-9]{1,5}$ ]] && ((10#$1>=1 && 10#$1<=65535)); }

append_caddy_config() (
    local tmp
    tmp=$(mktemp -d) || return 1
    trap 'rm -rf -- "$tmp"' EXIT
    [[ -f $CONFIG_FILE && ! -L $CONFIG_FILE ]] && cp -p -- "$CONFIG_FILE" "$tmp/original" || return 1
    { command cat -- "$tmp/original"; printf '\n'; command cat; } > "$tmp/new" || return 1
    apply_caddy_config "$tmp/new" "$tmp/original"
)

apply_caddy_config() (
    local new=$1 original=$2 candidate active=0
    [[ -f $CONFIG_FILE && ! -L $CONFIG_FILE ]] && cmp -s -- "$original" "$CONFIG_FILE" || { echo 'Caddyfile 已变化，未应用。' >&2; return 1; }
    candidate=$(mktemp -- "$(dirname "$CONFIG_FILE")/.Caddyfile.XXXXXX") || return 1
    trap 'rm -f -- "$candidate"' EXIT
    command cat -- "$new" > "$candidate" && caddy fmt --overwrite "$candidate" && caddy validate --config "$candidate" --adapter caddyfile || return 1
    chmod --reference="$CONFIG_FILE" "$candidate" && chown --reference="$CONFIG_FILE" "$candidate" || return 1
    systemctl is-active --quiet caddy && active=1
    cmp -s -- "$original" "$CONFIG_FILE" && mv -T -- "$candidate" "$CONFIG_FILE" || return 1
    if systemctl restart caddy && systemctl is-active --quiet caddy; then return 0; fi
    if ! cp -p -- "$original" "$candidate" || ! mv -T -- "$candidate" "$CONFIG_FILE"; then
        local recovery
        recovery=$(mktemp "$(dirname "$CONFIG_FILE")/.Caddyfile.recovery.XXXXXX") && command cat -- "$original" > "$recovery" && printf '回滚失败，原配置保留在：%s\n' "$recovery" >&2
        return 1
    fi
    if ((active)); then systemctl restart caddy && systemctl is-active --quiet caddy || echo '原配置已恢复，但服务未恢复。' >&2
    else systemctl stop caddy || echo '原配置已恢复，但服务未能停止。' >&2; fi
    echo '应用失败，已恢复原配置。' >&2
    return 1
)

# ======================================================
# 主菜单
# ======================================================
menu() {
    clear
    list_config
    echo "1. 安装 Caddy"
    echo "2. 添加普通反向代理"
    echo "3. 重载配置"
    echo "4. 重启 Caddy"
    echo "5. 停止 Caddy"
    echo "=============================="
    echo "6. 添加 TLS Skip Verify 反向代理"
    echo "7. 添加邮箱 Mailcow 多子域名反向代理配置"
    echo "8. 删除指定域名配置"
    echo "9. 实时日志"
    echo "10. 查看状态"
    echo "=============================="
    if [[ -t 1 && ${TERM:-dumb} != dumb ]]; then
        printf '11. %b默认启用%b/更新 Cloudflare 真实 IP 信任\n' "$GREEN" "$RESET"
        printf '12. 备份 Caddy%b（备份到%s目录）%b\n' "$GREEN" "$BACKUP_DIR" "$RESET"
    else
        echo '11. 默认启用/更新 Cloudflare 真实 IP 信任'
        printf '12. 备份 Caddy（备份到%s目录）\n' "$BACKUP_DIR"
    fi
    echo "13. 恢复 Caddy（保留本地配置与证书）"
    echo "=============================="
    echo "88. 查看当前版本"
    echo "99. 卸载 Caddy"
    echo "00. 更新 Caddy"
    echo "000. 一键修复 Caddy 环境 (用户/权限问题)"
    echo "=============================="
    echo -e "证书路径是: ${CYAN}/var/lib/caddy/.local/share/caddy/certificates/${RESET}"
    echo -e "配置文件路径: ${CYAN}/etc/caddy/${RESET}"
    echo "=============================="
    echo "0. 退出"
    echo "=============================="
    read -p "请输入选项: " choice

    # 非交互管道输入结束时直接退出，避免 EOF 后无限循环刷“无效选项”
    [ -z "$choice" ] && exit 0

    case "$choice" in
        1) install_caddy ;; 2) add_domain ;; 3) reload_caddy ;;
        4) restart_caddy ;; 5) stop_caddy ;; 6) add_tls_skip_verify ;;
        7) add_mailcow_config ;; 8) delete_config ;; 9) view_logs ;;
        10) status_caddy ;; 11) refresh_caddy_cf_trust ;; 12) backup_caddy ;; 13) restore_caddy_smart ;;
        88) show_version ;; 99) uninstall_caddy ;; 00) update_caddy ;;
        000) fix_caddy_env ;;
        0) exit 0 ;; *) echo "❌ 无效选项" ; sleep 1 ;;
    esac
}

while true; do menu; done
