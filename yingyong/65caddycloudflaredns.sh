#!/usr/bin/env bash
set -o pipefail
umask 077

CADDY_BIN="/usr/local/bin/caddydns"
CADDY_DIR="/etc/caddydns"
CADDY_FILE="$CADDY_DIR/Caddyfile"
CERT_DIR="$CADDY_DIR/certificates"
SERVICE_NAME="caddydns.service"
SERVICE_FILE="/etc/systemd/system/$SERVICE_NAME"
DROPIN_DIR="${SERVICE_FILE}.d"
ENV_FILE="$DROPIN_DIR/env.conf"
BACKUP_DIR="/home/web"
RESTORE_DIRS=("/home" "/root" "$BACKUP_DIR")
BACKUP_KEEP=3
ADMIN_ADDR="127.0.0.1:2020"
HTTPS_PORT=2096
GOPROXY_URL="https://goproxy.cn,direct"
YELLOW=$'\033[33m'; RED=$'\033[31m'; GREEN=$'\033[32m'; RESET=$'\033[0m'

say() { if [[ -t 1 && ${TERM:-dumb} != dumb ]]; then printf '%s%s%s\n' "$1" "$2" "$RESET"; else printf '%s\n' "$2"; fi; }
err() { say "$RED" "$*" >&2; }
confirm() { local answer; IFS= read -r -p '(请输入yes确认,回车或其他输入取消):' answer && [[ $answer == yes ]]; }
compile_warning() {
    if [[ $1 == install ]]; then
        say "$YELLOW" '编译需要下载所需依赖'
        say "$YELLOW" '低性机器编译时间较久'
    else
        say "$YELLOW" '更新编译低性机器编译时间较久'
        say "$RED" '可能会出现域名暂时无法访问的情况'
    fi
}
compile_confirm() { local answer; IFS= read -r -p '请输入 y 确认编译，回车或其他输入取消：' answer && [[ $answer == y ]]; }
workdir() { mktemp -d; }
regular_or_missing() { [[ ! -L $1 && ( ! -e $1 || -f $1 ) ]]; }
dir_or_missing() { [[ ! -L $1 && ( ! -e $1 || -d $1 ) ]]; }
check_paths() {
    dir_or_missing "$CADDY_DIR" && dir_or_missing "$DROPIN_DIR" && regular_or_missing "$CADDY_BIN" &&
    regular_or_missing "$CADDY_FILE" && regular_or_missing "$ENV_FILE" && regular_or_missing "$SERVICE_FILE" || { err '拒绝操作符号链接或非预期文件。'; return 1; }
}
has_dns() { [[ -x $1 ]] && "$1" list-modules 2>/dev/null | grep -Fx 'dns.providers.cloudflare' >/dev/null; }
caddy_core_version() {
    local output version
    output=$("$1" version) || return 1
    read -r version _ <<< "$output"
    [[ $version =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || return 1
    printf '%s\n' "$version"
}
official_caddy_version() {
    curl --proto '=https' -fsS --max-time 15 -H 'Accept: application/vnd.github+json' \
        https://api.github.com/repos/caddyserver/caddy/releases/latest |
        python3 -c 'import json,re,sys
d=json.load(sys.stdin); v=d.get("tag_name", "")
if d.get("draft") is not False or d.get("prerelease") is not False or not re.fullmatch(r"v[0-9]+\.[0-9]+\.[0-9]+", v): sys.exit(1)
print(v)' 2>/dev/null
}
compile_dns() (
    local dest=$1 target=${2:-} actual
    local -a build_args=()
    if [[ -n $target ]]; then build_args+=("$target"); fi
    local -a deps=()
    command -v curl >/dev/null || deps+=(curl)
    command -v go >/dev/null || deps+=(golang-go)
    command -v git >/dev/null || deps+=(git)
    command -v gcc >/dev/null || deps+=(build-essential)
    command -v python3 >/dev/null || deps+=(python3)
    [[ -s /etc/ssl/certs/ca-certificates.crt ]] || deps+=(ca-certificates)
    if ((${#deps[@]})); then apt-get update && apt-get install -y "${deps[@]}" || exit 1; fi
    export GOPROXY="$GOPROXY_URL" GOBIN="$(dirname "$dest")/tools"
    mkdir -p "$GOBIN" || exit 1
    go install github.com/caddyserver/xcaddy/cmd/xcaddy@latest || exit 1
    cd "$(dirname "$dest")" || exit 1
    "$GOBIN/xcaddy" build "${build_args[@]}" --output "$dest" --with github.com/caddy-dns/cloudflare || exit 1
    has_dns "$dest" || { err '候选程序缺少 Cloudflare DNS 模块。'; exit 1; }
    if [[ -n $target ]]; then
        actual=$(caddy_core_version "$dest") && [[ $actual == "$target" ]] || { err '编译产物版本与官方目标不一致，未替换现有程序。'; exit 1; }
    fi
    "$dest" version || exit 1
)
config_init() {
    dir_or_missing "$CADDY_DIR/sites" || return 1
    install -d -m 700 "$CADDY_DIR" "$CADDY_DIR/sites" "$DROPIN_DIR" || return 1
    if [[ ! -e $CADDY_FILE ]]; then
        printf '{\n    admin %s\n    auto_https disable_redirects\n    storage file_system %s\n}\n\nimport sites/*.caddy\n' "$ADMIN_ADDR" "$CADDY_DIR" > "$CADDY_FILE" || return 1
    fi
    [[ -e $ENV_FILE ]] || printf '[Service]\n' > "$ENV_FILE"
}
render_service() {
    printf '[Unit]\nDescription=Caddy Cloudflare DNS Server\nAfter=network-online.target\nWants=network-online.target\n\n[Service]\nType=notify\nWorkingDirectory=%s\nExecStart=%s run --config %s --adapter caddyfile\nExecReload=%s reload --config %s --adapter caddyfile --address %s --force\nRestart=on-failure\n\n[Install]\nWantedBy=multi-user.target\n' "$CADDY_DIR" "$CADDY_BIN" "$CADDY_FILE" "$CADDY_BIN" "$CADDY_FILE" "$ADMIN_ADDR"
}
# Use only the manager's literal token syntax; never source a systemd drop-in as shell.
validate_config() (
    local bin=$1 file=$2 env_file=$3 line json tmp
    [[ -x $bin && -f $file ]] || exit 1
    if [[ -f $env_file ]]; then
        while IFS= read -r line || [[ -n $line ]]; do
            if [[ $line =~ ^Environment=\"([A-Za-z_][A-Za-z0-9_]*)=([A-Za-z0-9_-]+)\"$ ]]; then
                [[ ${BASH_REMATCH[1]} == CF_API_TOKEN || ${BASH_REMATCH[1]} == CLOUDFLARE_API_TOKEN ]] || exit 1
                export "${BASH_REMATCH[1]}=${BASH_REMATCH[2]}"
            elif [[ -n $line && $line != '[Service]' && $line != \#* ]]; then
                err 'env.conf 含不支持的配置；仅接受 [Service] 和本脚本的 Cloudflare Token 行。'; exit 1
            fi
        done < "$env_file"
    fi
    tmp=$(workdir) || exit 1
    trap 'rm -rf -- "$tmp"' EXIT
    json="$tmp/caddy.json"
    "$bin" adapt --config "$file" --adapter caddyfile > "$json" 2>"$tmp/error" || { err 'Caddyfile 转换失败，请检查配置（未输出潜在凭据）。'; exit 1; }
    python3 - "$json" "$CADDY_DIR" "$ADMIN_ADDR" <<'PY' || exit 1
import json,sys
x=json.load(open(sys.argv[1])); storage=x.get('storage',{}); admin=x.get('admin',{})
if storage.get('module')!='file_system' or storage.get('root')!=sys.argv[2] or admin.get('listen')!=sys.argv[3] or admin.get('disabled'):
    sys.exit('配置必须使用独立存储和本机管理端口。')
apps=x.get('apps',{})
if set(apps)-{'http','tls'}: sys.exit('此脚本仅管理 HTTP/TLS 应用。')
for server in apps.get('http',{}).get('servers',{}).values():
    if not server.get('automatic_https',{}).get('disable_redirects'): sys.exit('必须关闭自动 HTTP 跳转。')
    for endpoint in server.get('listen',[]):
        port=endpoint.rsplit(':',1)[-1]
        if not port.isascii() or not port.isdecimal() or not 1<=int(port)<=65535 or int(port) in (80,443,2019,2020): sys.exit('配置占用了保留端口或端口格式不受支持。')
PY
    # Validate against private temporary storage to keep preflight read-only on live files.
    python3 - "$json" "$tmp/storage" <<'PY' || exit 1
import json,sys
p=sys.argv[1]; x=json.load(open(p)); x['storage']['root']=sys.argv[2]; json.dump(x,open(p,'w'))
PY
    "$bin" validate --config "$json" >"$tmp/result" 2>&1 || { err 'Caddy 配置验证失败，检查 DNS Token、模块和站点配置。'; exit 1; }
)
start_service() { systemctl daemon-reload && systemctl enable "$SERVICE_NAME" >/dev/null && systemctl restart "$SERVICE_NAME" && systemctl is-active --quiet "$SERVICE_NAME"; }
reload_caddy() {
    validate_config "$CADDY_BIN" "$CADDY_FILE" "$ENV_FILE" || return 1
    if systemctl is-active --quiet "$SERVICE_NAME"; then systemctl reload "$SERVICE_NAME"; else systemctl start "$SERVICE_NAME"; fi
}
replace_caddy_binary() {
    local source=$1 staged
    staged=$(mktemp -- "${CADDY_BIN}.new.XXXXXX") || return 1
    if ! install -m755 -- "$source" "$staged" || ! mv -T -- "$staged" "$CADDY_BIN"; then
        rm -f -- "$staged"
        return 1
    fi
}
# Replace the binary only after validating the candidate. Never stop the ordinary Caddy.
apply_build() (
    local candidate=$1 temp=$2 config old=0 active=0 had_unit=0 enabled=0 failed=0
    check_paths && config_init || exit 1
    config=$(mktemp "$CADDY_DIR/.Caddyfile.cf.XXXXXX") || exit 1
    trap 'rm -f -- "$config"' EXIT
    cp -p -- "$CADDY_FILE" "$temp/old-config" && render_cloudflare_trust "$CADDY_FILE" "$config" &&
        validate_config "$candidate" "$config" "$ENV_FILE" || exit 1
    systemctl is-active --quiet "$SERVICE_NAME" && active=1
    systemctl is-enabled --quiet "$SERVICE_NAME" && enabled=1
    if [[ -f $CADDY_BIN ]]; then cp -p -- "$CADDY_BIN" "$temp/old-bin" || exit 1; old=1; fi
    if [[ -f $SERVICE_FILE ]]; then had_unit=1; fi
    replace_caddy_binary "$candidate" || exit 1
    if mv -T -- "$config" "$CADDY_FILE" && { ((had_unit)) || { render_service > "$SERVICE_FILE" && chmod 644 "$SERVICE_FILE"; }; } && start_service; then echo 'caddydns 已启动。'; exit 0; fi
    if systemctl is-active --quiet "$SERVICE_NAME"; then systemctl stop "$SERVICE_NAME" || failed=1; fi
    cp -p -- "$temp/old-config" "$CADDY_FILE" || failed=1
    if ((old)); then replace_caddy_binary "$temp/old-bin" || failed=1; else rm -f -- "$CADDY_BIN" || failed=1; fi
    if ((!enabled)) && systemctl is-enabled --quiet "$SERVICE_NAME"; then systemctl disable "$SERVICE_NAME" || failed=1; fi
    if ((!had_unit)); then rm -f -- "$SERVICE_FILE" || failed=1; fi
    systemctl daemon-reload || failed=1
    if ((active && !failed)); then systemctl start "$SERVICE_NAME" && systemctl is-active --quiet "$SERVICE_NAME" || failed=1; fi
    if ((failed)); then
        : > "$temp/keep-recovery"
        err "新版本启动失败，回滚未完成，恢复材料保留在：$temp"
    else
        err '新版本启动失败，已恢复原配置、程序和服务状态。'
    fi
    exit 1
)
install_or_update() (
    local mode=$1 temp current target= newest
    check_paths || exit 1
    if [[ $mode == install && -e $CADDY_BIN ]]; then err '已安装，请使用 2 更新。'; exit 1; fi
    if [[ $mode == update && ! -x $CADDY_BIN ]]; then err '未安装，请使用 1 安装。'; exit 1; fi
    if [[ $mode == update ]]; then
        current=$(caddy_core_version "$CADDY_BIN") || { err '无法识别当前 Caddy 稳定版版本号，未编译。'; exit 1; }
        target=$(official_caddy_version) || { err '无法核实 GitHub 官方最新稳定版，未编译。'; exit 1; }
        if [[ $current == "$target" ]]; then printf '已是官方最新稳定版 %s，不编译、不重启。\n' "$current"; exit 0; fi
        newest=$(printf '%s\n' "$current" "$target" | LC_ALL=C sort -V | tail -n 1) || exit 1
        if [[ $newest != "$target" ]]; then printf '本机 %s 高于官方稳定版 %s，不降级、不编译。\n' "$current" "$target"; exit 0; fi
        printf 'Caddy 核心：%s → %s\n' "$current" "$target"
    fi
    compile_warning "$mode"; confirm || { echo '已取消'; exit 0; }
    temp=$(workdir) || exit 1; trap '[[ -e $temp/keep-recovery ]] || rm -rf -- "$temp"' EXIT
    compile_dns "$temp/caddydns" "$target" && apply_build "$temp/caddydns" "$temp" || exit 1
    if [[ $mode == update ]]; then printf 'Caddy 核心更新完成：%s → %s\n' "$current" "$target"; fi
)
add_api() (
    local name token temp active=0
    check_paths && config_init || exit 1
    IFS= read -r -p '请输入变量名（默认 CLOUDFLARE_API_TOKEN）：' name || exit 1
    name=${name:-CLOUDFLARE_API_TOKEN}
    [[ $name == CF_API_TOKEN || $name == CLOUDFLARE_API_TOKEN ]] || { err '仅支持 CF_API_TOKEN 或 CLOUDFLARE_API_TOKEN。'; exit 1; }
    IFS= read -rs -p '请输入 API Token（输入不回显）：' token || exit 1; echo
    if ! [[ $token =~ ^[A-Za-z0-9_-]{35,50}$ || $token =~ ^cf(ut|at)_[A-Za-z0-9_-]{32,256}$ ]]; then
        err 'Cloudflare API Token 格式无效。'; exit 1
    fi
    temp=$(workdir) || exit 1; trap 'rm -rf -- "$temp"' EXIT
    cp -p -- "$ENV_FILE" "$temp/old" || exit 1
    {
        printf '[Service]\n'
        awk -v key="$name" '$0 != "[Service]" && index($0, "Environment=\"" key "=") != 1' "$temp/old" &&
        printf 'Environment="%s=%s"\n' "$name" "$token"
    } > "$temp/new" || exit 1
    unset token
    systemctl is-active --quiet "$SERVICE_NAME" && active=1
    if (( active )); then validate_config "$CADDY_BIN" "$CADDY_FILE" "$temp/new" || exit 1; fi
    install -m 600 -- "$temp/new" "$ENV_FILE" || exit 1
    if ! systemctl daemon-reload || { (( active )) && ! systemctl restart "$SERVICE_NAME"; }; then
        install -m 600 -- "$temp/old" "$ENV_FILE" && systemctl daemon-reload || exit 1
        if (( active )); then systemctl restart "$SERVICE_NAME" || err '旧服务启动失败。'; fi
        exit 1
    fi
    printf '已保存 %s；其他变量未修改。\n' "$name"
)
port_ok() { [[ $1 =~ ^[0-9]{1,5}$ ]] && (( 10#$1 >= 1 && 10#$1 <= 65535 )); }
configured_token_names() {
    local name
    regular_or_missing "$ENV_FILE" || return 1
    [[ -f $ENV_FILE ]] || return 0
    for name in CLOUDFLARE_API_TOKEN CF_API_TOKEN; do
        if grep -Eq "^Environment=\"${name}=[A-Za-z0-9_-]+\"$" "$ENV_FILE"; then printf '%s\n' "$name"; fi
    done
}
choose_site_token() {
    local names n i
    local -a options=()
    names=$(configured_token_names) || return 1
    if [[ -z $names ]]; then err '没有可用的 Cloudflare API Token，请先用 3 添加。'; return 1; fi
    mapfile -t options <<< "$names"
    if ((${#options[@]} == 1)); then printf '%s\n' "${options[0]}"; return 0; fi
    echo '请选择站点使用的 Cloudflare API 变量：' >&2
    for i in "${!options[@]}"; do printf '%s. %s\n' "$((i+1))" "${options[i]}" >&2; done
    IFS= read -r -p '请输入序号选择（回车默认取消）：' n || return 2
    [[ -n $n ]] || return 2
    [[ $n =~ ^[1-9][0-9]{0,6}$ ]] && ((n<=${#options[@]})) || { err '无效选择。'; return 1; }
    printf '%s\n' "${options[n-1]}"
}
add_reverse_proxy() (
    local mode=${1:-http} remark domain public host port file token_name='' rc other url existing_token names backend_domain
    if [[ $mode == tls-skip-verify ]]; then
        say "$YELLOW" '此选项只用于可信内网的自签 HTTPS 后端。Caddy 不会校验后端证书，无法确认后端身份；访客访问 Caddy 的 HTTPS 和 DNS-01 不受影响。'
        confirm || { echo '已取消'; exit 0; }
    fi
    check_paths && config_init || exit 1
    IFS= read -r -p '请输入该网站的备注（必填）：' remark || exit 1
    [[ $remark =~ [^[:space:]] && $remark != *[[:cntrl:]]* ]] || { err '备注无效。'; exit 1; }
    IFS= read -r -p '请输入域名（不含协议和端口）：' domain || exit 1
    domain=${domain,,}; [[ $domain =~ ^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$ && ${#domain} -le 253 ]] || { err '域名无效，请使用普通域名或 Punycode。'; exit 1; }
    IFS= read -r -p "HTTPS 访问端口（回车默认 $HTTPS_PORT）：" public || exit 1
    public=${public:-$HTTPS_PORT}; port_ok "$public" || { err '访问端口无效。'; exit 1; }; public=$((10#$public))
    case $public in 80|443|2019|2020) err '此端口保留给普通版或管理接口。'; exit 1;; esac
    IFS= read -r -p '反代地址（默认 127.0.0.1）：' host || exit 1
    host=${host:-127.0.0.1}; [[ $host =~ ^[A-Za-z0-9_.-]+$ ]] || { err '后端地址无效。'; exit 1; }
    IFS= read -r -p '反代端口（必填）：' port || exit 1
    port_ok "$port" || { err '后端端口无效。'; exit 1; }; port=$((10#$port))
    file="$CADDY_DIR/sites/$domain-$public.caddy"
    [[ ! -e $file && ! -L $file ]] || { err '此域名和 HTTPS 端口组合已存在。'; exit 1; }
    if [[ $mode == tls-verify ]]; then
        IFS= read -r -p "后端站点域名（用于 Host 和 TLS SNI，回车默认 $domain）：" backend_domain || exit 1
        backend_domain=${backend_domain:-$domain}; backend_domain=${backend_domain,,}
        [[ $backend_domain =~ ^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$ && ${#backend_domain} -le 253 ]] || { err '后端站点域名无效，不含协议和端口。'; exit 1; }
    fi
    for other in "$CADDY_DIR"/sites/*.caddy; do
        [[ -f $other && ! -L $other ]] || continue
        url=$(site_address "$other") || continue
        [[ ${url,,} == "https://$domain:"* ]] || continue
        [[ ${url##*:} != "$public" ]] || { err '此域名和 HTTPS 端口组合已存在。'; exit 1; }
        existing_token=$(site_token_name "$other") || { err '该域名已有站点，但无法识别其 API 变量。'; exit 1; }
        [[ -z $token_name || $token_name == "$existing_token" ]] || { err '该域名的 API 变量不一致，请先用 24 统一。'; exit 1; }
        token_name=$existing_token
    done
    if [[ -n $token_name ]]; then
        names=$(configured_token_names) && grep -Fxq -- "$token_name" <<< "$names" || { err '该域名使用的 API 变量未配置，请先用 3 添加。'; exit 1; }
        printf '沿用该域名的 API 变量：%s\n' "$token_name"
    else
        token_name=$(choose_site_token) || { rc=$?; if ((rc==2)); then echo '已取消'; exit 0; fi; exit 1; }
    fi
    (
        set -o noclobber
        {
            printf '# TAG: %s\nhttps://%s:%s {\n    tls {\n        dns cloudflare {env.%s}\n    }\n' "$remark" "$domain" "$public" "$token_name"
            if [[ $mode == tls-skip-verify ]]; then
                printf '    reverse_proxy https://%s:%s {\n        transport http {\n            tls_insecure_skip_verify\n        }\n    }\n' "$host" "$port"
            elif [[ $mode == tls-verify ]]; then
                printf '    reverse_proxy https://%s:%s {\n        header_up Host %s\n        transport http {\n            tls_server_name %s\n        }\n    }\n' "$host" "$port" "$backend_domain" "$backend_domain"
            else
                printf '    reverse_proxy %s:%s\n' "$host" "$port"
            fi
            printf '}\n'
        } > "$file"
    ) || exit 1
    if ! reload_caddy; then rm -f -- "$file"; err '配置未生效，已移除新增站点。'; exit 1; fi
    printf '访问地址：https://%s:%s\n' "$domain" "$public"
)
site_address() {
    awk '$1 ~ /^https:\/\/[a-zA-Z0-9.-]+:[0-9]+$/ && $2=="{" {print $1; found=1; exit} END {if(!found) exit 1}' "$1"
}
site_label() {
    awk '
        /^# TAG: / && tag=="" {tag=substr($0,8); next}
        $1 ~ /^https:\/\/[a-zA-Z0-9.-]+:[0-9]+$/ && $2=="{" {url=$1; exit}
        END {if (url=="") exit 1; printf "[%s] %s\n", (tag==""?"无备注":tag), url}
    ' "$1"
}
site_token_name() {
    awk '
        $1=="dns" && $2=="cloudflare" {
            total++
            if ($3 ~ /^\{env\.(CF_API_TOKEN|CLOUDFLARE_API_TOKEN)\}$/ && NF==3) name=substr($3,6,length($3)-6)
        }
        END {if (total!=1 || name=="") exit 1; print name}
    ' "$1"
}
collect_site_list() {
    local -n out_files=$1 out_labels=$2
    local file label
    out_files=(); out_labels=()
    for file in "$CADDY_DIR"/sites/*.caddy; do
        [[ -f $file && ! -L $file ]] || continue
        label=$(site_label "$file") || continue
        out_files+=("$file"); out_labels+=("$label")
    done
}
switch_site_token() (
    local file current key n i temp rc url domain failed
    local -a files=() labels=() tokens=() pending=() applied=()
    check_paths && dir_or_missing "$CADDY_DIR/sites" || exit 1
    collect_site_list files labels
    ((${#files[@]})) || { echo '暂无站点。'; exit 0; }
    echo '请选择站点；切换会应用到同一域名的所有端口：'
    for i in "${!files[@]}"; do
        tokens[i]=$(site_token_name "${files[i]}") || tokens[i]=''
        printf '%s. %s\n（当前：%s）\n\n' "$((i+1))" "${labels[i]}" "${tokens[i]:-无法识别，不可切换}"
    done
    IFS= read -r -p '请输入序号选择（回车默认取消）：' n || exit 0
    [[ -n $n ]] || exit 0
    [[ $n =~ ^[1-9][0-9]{0,6}$ ]] && ((n<=${#files[@]})) || { err '无效选择。'; exit 1; }
    url=$(site_address "${files[n-1]}") || exit 1
    domain=${url%:*}; domain=${domain,,}
    for i in "${!files[@]}"; do
        url=$(site_address "${files[i]}") || exit 1
        [[ ${url,,} == "$domain:"* ]] || continue
        [[ -n ${tokens[i]} ]] || { err '同域名有站点的 API 变量无法识别，未修改配置。'; exit 1; }
        pending+=("$i")
    done
    key=$(choose_site_token) || { rc=$?; if ((rc==2)); then echo '已取消'; exit 0; fi; exit 1; }
    temp=$(mktemp -d "$CADDY_DIR/sites/.token-switch.XXXXXX") || exit 1
    trap 'rm -rf -- "$temp"' EXIT
    for i in "${pending[@]}"; do
        file=${files[i]}; current=${tokens[i]}
        [[ $current != "$key" ]] || continue
        cp -p -- "$file" "$temp/old.$i" || exit 1
        awk -v old="{env.$current}" -v new="{env.$key}" '
        $1=="dns" && $2=="cloudflare" && $3==old && NF==3 {
            sub(/\{env\.[A-Z_]+\}/,new); changed++
        }
        {print}
        END {if (changed!=1) exit 1}
        ' "$temp/old.$i" > "$temp/new.$i" || exit 1
        chmod --reference="$file" "$temp/new.$i" || exit 1
    done
    for i in "${pending[@]}"; do
        [[ -f $temp/new.$i ]] || continue
        if mv -T -- "$temp/new.$i" "${files[i]}"; then applied+=("$i"); else failed=1; break; fi
    done
    if ((${#applied[@]} == 0)) && [[ -z $failed ]]; then echo '该域名已统一使用此 API 变量。'; exit 0; fi
    if [[ -n $failed ]] || ! reload_caddy; then
        failed=''
        for i in "${applied[@]}"; do mv -T -- "$temp/old.$i" "${files[i]}" || failed=1; done
        if [[ -n $failed ]]; then trap - EXIT; err "部分站点未能恢复，原文件保留在：$temp"
        else err '切换未生效，已恢复原配置。'; fi
        exit 1
    fi
    printf '已统一切换：%s 的 %s 个端口 → %s\n' "${domain#https://}" "${#pending[@]}" "$key"
)
list_sites() {
    local -a files=() labels=()
    collect_site_list files labels
    if ((${#labels[@]})); then printf '%s\n' "${labels[@]}"; else echo '暂无站点。'; fi
}
delete_reverse_proxy() (
    local file n temp i answer host url other cert shared=0 removed=0
    local -a files=() labels=()
    check_paths && dir_or_missing "$CERT_DIR" && dir_or_missing "$CADDY_DIR/sites" || exit 1
    collect_site_list files labels
    echo '请选择要删除的反代配置：'
    for i in "${!files[@]}"; do printf '%s. %s\n' "$((i+1))" "${labels[i]}"; done
    ((${#files[@]})) || { echo '暂无站点。'; exit 0; }
    IFS= read -r -p '请输入序号选择（回车默认取消）：' n || exit 0
    [[ $n =~ ^[1-9][0-9]{0,6}$ ]] && ((n<=${#files[@]})) || exit 0
    printf '将删除：%s\n' "${labels[n-1]}"
    echo '如果域名没有其他站点使用，也会删除它在本机存储中的证书和私钥；不会撤销证书。'
    if ! IFS= read -r -p '请输入 y 确认删除（回车或其他输入取消）：' answer || [[ $answer != y ]]; then
        echo '已取消删除。'; exit 0
    fi
    file=${files[n-1]}
    url=${labels[n-1]##* https://}; host=${url%:*}; host=${host,,}
    [[ $host =~ ^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$ ]] || { err '无法识别域名，已取消删除。'; exit 1; }
    temp=$(mktemp "$CADDY_DIR/sites/.deleted.XXXXXX") || exit 1
    mv -T -- "$file" "$temp" || exit 1
    if ! reload_caddy; then mv -T -- "$temp" "$file"; exit 1; fi
    rm -f -- "$temp" || exit 1
    printf '已删除：%s\n' "${labels[n-1]}"
    # Inspect the remaining adapted config, including imports, before removing exact-host storage.
    if ! "$CADDY_BIN" adapt --config "$CADDY_FILE" --adapter caddyfile 2>/dev/null | python3 -c '
import json,sys
host=sys.argv[1]
def refers(obj):
    if isinstance(obj,dict): return any(refers(v) for v in obj.values())
    if isinstance(obj,list): return any(refers(v) for v in obj)
    return isinstance(obj,str) and host in obj.lower()
sys.exit(1 if refers(json.load(sys.stdin).get("apps",{})) else 0)
' "$host" 2>/dev/null; then shared=1; fi
    if ((shared)); then echo '仍有配置引用此域名，或无法确认引用情况，保留证书。'; exit 0; fi
    for other in "$CERT_DIR"/*; do
        [[ -d $other && ! -L $other ]] || continue
        cert="$other/$host"
        [[ -d $cert && ! -L $cert ]] || continue
        rm -rf -- "$cert" || { err '站点已删除，但证书清理失败。'; exit 1; }
        ((removed+=1))
    done
    printf '已清理此域名的证书目录：%s 个。\n' "$removed"
)
edit_file() (
    local file=$1 mode=$2 temp candidate had=0 active=0
    check_paths || exit 1
    temp=$(mktemp -d -- "$(dirname "$file")/.caddy-edit.XXXXXX") || exit 1
    candidate="$temp/$(basename "$file")"
    local validation_file="$CADDY_FILE" validation_env="$ENV_FILE" cfg_candidate=''
    trap '[[ -z $cfg_candidate ]] || rm -f -- "$cfg_candidate"; rm -rf -- "$temp"' EXIT
    if [[ -f $file ]]; then cp -p -- "$file" "$temp/old" && cp -- "$file" "$candidate" || exit 1; had=1; fi
    "${EDITOR:-nano}" "$candidate" || { err '编辑器退出失败，未修改原文件。'; exit 1; }
    [[ -f $candidate && ! -L $candidate ]] && chmod "$mode" "$candidate" || exit 1
    if [[ $file == "$CADDY_FILE" ]]; then
        # Validate beside the live file so relative imports resolve as before.
        cfg_candidate=$(mktemp "$CADDY_DIR/.Caddyfile.edit.XXXXXX") || exit 1
        cat -- "$candidate" > "$cfg_candidate" || exit 1
        validation_file=$cfg_candidate
    else
        validation_env=$candidate
    fi
    validate_config "$CADDY_BIN" "$validation_file" "$validation_env" || exit 1
    systemctl is-active --quiet "$SERVICE_NAME" && active=1
    mv -T -- "$candidate" "$file" || exit 1
    if systemctl daemon-reload && { ((!active)) || { systemctl restart "$SERVICE_NAME" && systemctl is-active --quiet "$SERVICE_NAME"; }; }; then
        if ((active)); then echo '修改已生效。'; else echo '修改已保存，服务保持停止。'; fi
        exit 0
    fi
    if ! { if ((had)); then mv -T -- "$temp/old" "$file"; else rm -f -- "$file"; fi; }; then
        trap - EXIT
        err "无法恢复原文件，恢复材料保留在：$temp"; exit 1
    fi
    if systemctl daemon-reload && { ((!active)) || { systemctl start "$SERVICE_NAME" && systemctl is-active --quiet "$SERVICE_NAME"; }; }; then
        err '修改未生效，已恢复原文件。'
    else
        err '原文件已恢复，但服务状态未能恢复。'
    fi
    exit 1
)
render_cloudflare_trust() (
    local input=$1 output=$2 temp
    temp=$(workdir) || exit 1
    trap 'rm -rf -- "$temp"' EXIT
    local family
    for family in 4 6; do
        curl --proto '=https' -fsS --max-time 15 "https://www.cloudflare.com/ips-v$family" -o "$temp/ips$family" || { err 'Cloudflare 官方网段下载失败，未应用新配置。'; exit 2; }
    done
    python3 - "$input" "$temp" "$output" <<'PY'
import ipaddress, pathlib, re, sys
config, stage, output = map(pathlib.Path, sys.argv[1:])
networks = []
for family in (4, 6):
    rows = (stage / f'ips{family}').read_text().splitlines()
    if not rows or len(rows) > 256:
        print('Cloudflare 地址清单为空或异常，未修改配置。', file=sys.stderr)
        sys.exit(2)
    for row in rows:
        try:
            net = ipaddress.ip_network(row)
            if net.version != family or not net.is_global or net.prefixlen < (8 if family == 4 else 16):
                raise ValueError
        except ValueError:
            print('Cloudflare 地址清单含异常网段，未修改配置。', file=sys.stderr)
            sys.exit(2)
        networks.append(str(net))
s = config.read_text()
start, end = '    # BEGIN CADDYDNS CLOUDFLARE TRUST', '    # END CADDYDNS CLOUDFLARE TRUST'
if s.count(start) != s.count(end) or s.count(start) > 1:
    sys.exit('已有托管标记异常，未修改配置。')
s = re.sub(r'(?ms)^' + re.escape(start) + r'\n.*?^' + re.escape(end) + r'\n', '', s)
if re.search(r'(?m)^\s*(?:servers|trusted_proxies|client_ip_headers)(?=\s|$)', s):
    sys.exit('已有自定义 servers 或代理信任配置，未覆盖。')
m = re.match(r'(?m)\A(?:[ \t]*(?:#[^\n]*)?\n)*[ \t]*\{[ \t]*\n', s)
if not m:
    sys.exit('找不到开头的 Caddyfile 全局配置块。')
block = (f'{start}\n    servers {{\n'
         f'        trusted_proxies static {" ".join(dict.fromkeys(networks))}\n'
         '        client_ip_headers CF-Connecting-IP\n'
         f'    }}\n{end}\n')
output.write_text(s[:m.end()] + block + s[m.end():])
PY
)
refresh_cloudflare_trust() (
    local temp
    check_paths && [[ -f $CADDY_FILE ]] || { err '请先安装 CaddyDNS。'; exit 1; }
    temp=$(mktemp -d "$CADDY_DIR/.cf-trust.XXXXXX") || exit 1
    trap 'rm -rf -- "$temp"' EXIT
    # Keep the candidate beside Caddyfile so relative imports resolve identically.
    local candidate
    candidate=$(mktemp "$CADDY_DIR/.Caddyfile.cf.XXXXXX") || exit 1
    trap 'rm -f -- "$candidate"; rm -rf -- "$temp"' EXIT
    cp -p -- "$CADDY_FILE" "$temp/original" && render_cloudflare_trust "$CADDY_FILE" "$candidate" || exit 1
    validate_config "$CADDY_BIN" "$candidate" "$ENV_FILE" || exit 1
    mv -T -- "$candidate" "$CADDY_FILE" || exit 1
    if systemctl is-active --quiet "$SERVICE_NAME" && ! systemctl reload "$SERVICE_NAME"; then
        mv -T -- "$temp/original" "$CADDY_FILE" || { trap - EXIT; err "恢复原文件失败，请检查：$temp"; exit 1; }
        systemctl reload "$SERVICE_NAME" || err '原配置已恢复，但重新加载失败。'
        err '加载失败，未保留新配置。'; exit 1
    fi
    echo '已保存 Cloudflare 官方 IPv4/IPv6 信任清单。直连仍允许，但不信任其 CF-Connecting-IP。'
)
repair_dns() (
    local temp bin old_bin=0 old_unit=0 active=0 enabled=0 failed=0
    check_paths || exit 1
    echo '仅修复 caddydns.service 和 DNS 版程序；保留站点配置、证书和 Token。'
    if ! has_dns "$CADDY_BIN"; then compile_warning install; fi
    confirm || { echo '已取消'; exit 0; }
    temp=$(workdir) || exit 1
    trap 'rm -rf -- "$temp"' EXIT
    bin=$CADDY_BIN
    if ! has_dns "$bin"; then
        bin="$temp/caddydns"
        compile_dns "$bin" || exit 1
    fi
    config_init && validate_config "$bin" "$CADDY_FILE" "$ENV_FILE" || exit 1
    if [[ -f $SERVICE_FILE ]]; then cp -p -- "$SERVICE_FILE" "$temp/old-unit" || exit 1; old_unit=1; fi
    systemctl is-active --quiet "$SERVICE_NAME" && active=1
    systemctl is-enabled --quiet "$SERVICE_NAME" && enabled=1
    render_service > "$temp/unit" || exit 1
    if [[ $bin != "$CADDY_BIN" ]]; then
        if [[ -f $CADDY_BIN ]]; then cp -p -- "$CADDY_BIN" "$temp/old-bin" || exit 1; old_bin=1; fi
        replace_caddy_binary "$bin" || exit 1
    fi
    if install -m644 -- "$temp/unit" "$SERVICE_FILE" && start_service; then
        echo '修复完成，caddydns 正在运行。'; exit 0
    fi
    systemctl stop "$SERVICE_NAME" || failed=1
    if ((!enabled)); then systemctl disable "$SERVICE_NAME" >/dev/null 2>&1 || failed=1; fi
    if ((old_unit)); then cp -p -- "$temp/old-unit" "$SERVICE_FILE" || failed=1; else rm -f -- "$SERVICE_FILE" || failed=1; fi
    if [[ $bin != "$CADDY_BIN" ]]; then
        if ((old_bin)); then replace_caddy_binary "$temp/old-bin" || failed=1; else rm -f -- "$CADDY_BIN" || failed=1; fi
    fi
    systemctl daemon-reload || failed=1
    if ((active)); then systemctl start "$SERVICE_NAME" || failed=1; fi
    if ((failed)); then trap - EXIT; err "修复失败，回滚未完全成功，原文件留在：$temp"; else err '修复失败，已恢复修复前的文件和服务状态。'; fi
    exit 1
)
# List only direct regular files, dedupe roots, and sort by filename timestamp.
archives() {
    python3 - "$@" <<'PY'
import os,re,sys
from pathlib import Path
seen=set(); rows=[]
for root in sys.argv[1:]:
    if not os.path.isdir(root): continue
    for p in Path(root).iterdir():
        if re.fullmatch(r'caddydns-[0-9]{8}-[0-9]{6}\.tar\.gz',p.name) and p.is_file() and not p.is_symlink():
            key=str(p.resolve())
            if key not in seen: seen.add(key); rows.append((p.name,key))
for _,p in sorted(rows,reverse=True): sys.stdout.buffer.write(os.fsencode(p)+b'\0')
PY
}
backup_app() (
    local tmp out ts i active=0 restart_failed=0; local -a copies=() env_entry=()
    check_paths && dir_or_missing "$BACKUP_DIR" && [[ -f $CADDY_FILE ]] || exit 1
    mkdir -p -- "$BACKUP_DIR" || exit 1
    tmp=$(mktemp -d "$BACKUP_DIR/.caddydns-backup.XXXXXX") || exit 1
    cleanup() { local rc=$?; trap - EXIT; if ((active)); then systemctl start "$SERVICE_NAME" || rc=1; fi; rm -rf -- "$tmp"; exit "$rc"; }
    trap cleanup EXIT; trap 'exit 1' HUP INT TERM
    if systemctl is-active --quiet "$SERVICE_NAME"; then systemctl stop "$SERVICE_NAME" || exit 1; active=1; fi
    [[ ! -f $ENV_FILE ]] || { cp -- "$ENV_FILE" "$tmp/env.conf" || exit 1; env_entry=(-C "$tmp" env.conf); }
    tar -czf "$tmp/archive" -C "$(dirname "$CADDY_DIR")" "$(basename "$CADDY_DIR")" "${env_entry[@]}" || exit 1
    mkdir "$tmp/check" && safe_extract "$tmp/archive" "$tmp/check" || exit 1
    chmod 600 "$tmp/archive" || exit 1
    while :; do
        ts=$(date +%Y%m%d-%H%M%S) || exit 1; out="$BACKUP_DIR/caddydns-$ts.tar.gz"
        if ln -T -- "$tmp/archive" "$out"; then break; fi
        [[ -e $out || -L $out ]] || exit 1; sleep 1
    done
    if ((active)); then
        if systemctl start "$SERVICE_NAME" && systemctl is-active --quiet "$SERVICE_NAME"; then active=0
        else restart_failed=1; err "备份已验证并保留，但服务启动失败：$out"; fi
    fi
    # Prune validated, published backups even when restarting the service failed.
    archives "$BACKUP_DIR" > "$tmp/list" || exit 1; mapfile -d '' -t copies < "$tmp/list"
    for ((i=BACKUP_KEEP;i<${#copies[@]};i++)); do
        [[ ${copies[i]} != "$out" ]] || { err '系统时间异常：新备份不在最新三份内，保留全部备份，未清理。'; exit 1; }
    done
    for ((i=BACKUP_KEEP;i<${#copies[@]};i++)); do rm -- "${copies[i]}" || exit 1; done
    printf '备份完成：%s\n' "$out"
    (( ! restart_failed ))
)
safe_extract() {
    python3 - "$1" "$2" <<'PY'
import os,shutil,sys,tarfile
from pathlib import Path
out=Path(sys.argv[2]); seen=set()
with tarfile.open(sys.argv[1], 'r:gz') as t:
    members=t.getmembers()
    for m in members:
        parts=m.name.split('/')
        if any(p in ('','.','..') for p in parts) or (parts[0]!='caddydns' and parts!=['env.conf']) or not (m.isdir() or m.isfile()) or m.name in seen or m.name=='env.conf' and not m.isfile():
            sys.exit('备份存在越界路径、重复项、链接或特殊文件。')
        seen.add(m.name)
    if not any(m.name=='caddydns/Caddyfile' and m.isfile() for m in members): sys.exit('备份缺少 Caddyfile。')
    for m in members:
        p=out/m.name
        if m.isdir(): p.mkdir(parents=True,exist_ok=True,mode=0o700)
        else:
            p.parent.mkdir(parents=True,exist_ok=True,mode=0o700)
            with t.extractfile(m) as source, p.open('xb') as target: shutil.copyfileobj(source,target)
PY
}
restore_app() (
    local temp stage save n selected mode bin trust_rc had_bin=0 had_data=0 had_env=0 had_unit=0 active=0 old_enabled=0; local -a files=()
    check_paths || exit 1
    temp=$(workdir) || exit 1; trap 'rm -rf -- "$temp"' EXIT
    archives "${RESTORE_DIRS[@]}" > "$temp/list" || exit 1; mapfile -d '' -t files < "$temp/list"
    ((${#files[@]})) || { echo '暂无备份。'; exit 0; }
    echo '检测到以下备份文件：'
    for n in "${!files[@]}"; do printf '%s. %s\n' "$((n+1))" "${files[n]}"; done
    IFS= read -r -p '请选择要恢复的备份编号（回车恢复最新备份）:' n || exit 0
    n=${n:-1}; [[ $n != 0 ]] || exit 0
    [[ $n =~ ^[1-9][0-9]{0,6}$ ]] && ((n<=${#files[@]})) || { err '备份编号无效。'; exit 1; }
    selected=${files[n-1]}; stage="$temp/stage"; mkdir "$stage" && safe_extract "$selected" "$stage" || exit 1
    if render_cloudflare_trust "$stage/caddydns/Caddyfile" "$stage/caddydns/Caddyfile"; then
        echo '恢复将使用最新的 Cloudflare 官方网段。'
    else
        trust_rc=$?
        ((trust_rc == 2)) || exit 1
        say "$YELLOW" '无法获取有效的 Cloudflare 官方网段，将沿用备份中的配置，不扩大信任范围。'
    fi
    if has_dns "$CADDY_BIN"; then bin=$CADDY_BIN
    else
        if [[ -e $CADDY_BIN || -e $SERVICE_FILE ]]; then mode=update; else mode=install; fi
        compile_warning "$mode"; compile_confirm || { echo '已取消'; exit 0; }
        bin="$temp/caddydns"; compile_dns "$bin" || exit 1
    fi
    validate_config "$bin" "$stage/caddydns/Caddyfile" "$stage/env.conf" || exit 1
    printf '覆盖恢复：将替换当前站点、证书和 API 变量。备份中没有的站点不会保留。\n备份：%s\n' "$selected"
    echo '备份中可识别的站点（恢复不修改访问端口）：'
    ( CADDY_DIR="$stage/caddydns"; list_sites )
    confirm || { echo '已取消'; exit 0; }
    save=$(mktemp -d "${CADDY_DIR}.before_restore.XXXXXX") || exit 1
    install -d -m 700 "$DROPIN_DIR" || exit 1
    if [[ $bin != "$CADDY_BIN" && -f $CADDY_BIN ]]; then cp -p "$CADDY_BIN" "$save/bin" || exit 1; had_bin=1; fi
    if [[ -f $ENV_FILE ]]; then cp -p "$ENV_FILE" "$save/env" || exit 1; had_env=1; fi
    if [[ -f $SERVICE_FILE ]]; then cp -p "$SERVICE_FILE" "$save/unit" || exit 1; had_unit=1; fi
    systemctl is-enabled --quiet "$SERVICE_NAME" && old_enabled=1
    systemctl is-active --quiet "$SERVICE_NAME" && active=1
    if ((active)); then systemctl stop "$SERVICE_NAME" || exit 1; fi
    rollback() {
        local failed=0
        systemctl stop "$SERVICE_NAME" 2>/dev/null || true
        if [[ -e $CADDY_DIR ]]; then mv -T -- "$CADDY_DIR" "$save/failed" || failed=1; fi
        if ((had_data)); then mv -T -- "$save/data" "$CADDY_DIR" || failed=1; fi
        if [[ $bin != "$CADDY_BIN" ]]; then
            if ((had_bin)); then replace_caddy_binary "$save/bin" || failed=1; else rm -f "$CADDY_BIN" || failed=1; fi
        fi
        if ((had_env)); then install -m600 "$save/env" "$ENV_FILE" || failed=1; else rm -f "$ENV_FILE" || failed=1; fi
        if ((!old_enabled)); then systemctl disable "$SERVICE_NAME" >/dev/null 2>&1 || true; fi
        if ((had_unit)); then cp -p "$save/unit" "$SERVICE_FILE" || failed=1; else rm -f "$SERVICE_FILE" || failed=1; fi
        systemctl daemon-reload || failed=1
        if ((active)); then systemctl start "$SERVICE_NAME" || failed=1; fi
        if ((failed)); then err "回滚未完全成功，材料保留：$save"; else err "恢复失败，已回滚；诊断材料：$save"; fi
    }
    if [[ -e $CADDY_DIR ]]; then
        if ! mv -T -- "$CADDY_DIR" "$save/data"; then if ((active)); then systemctl start "$SERVICE_NAME" || true; fi; exit 1; fi
        had_data=1
    fi
    if ! mv -T -- "$stage/caddydns" "$CADDY_DIR" ||
       { [[ $bin != "$CADDY_BIN" ]] && ! replace_caddy_binary "$bin"; } ||
       ! { if [[ -f $stage/env.conf ]]; then install -m600 "$stage/env.conf" "$ENV_FILE"; else printf '[Service]\n' > "$ENV_FILE"; fi; } ||
       ! { render_service > "$SERVICE_FILE" && chmod 644 "$SERVICE_FILE"; } || ! start_service; then
        rollback; exit 1
    fi
    rm -rf -- "$save" || exit 1
    echo '恢复完成，caddydns 已启动。'
)
uninstall_dns() {
    check_paths || return 1
    echo "将彻底卸载 DNS 版：删除 $CADDY_BIN、$SERVICE_FILE、$DROPIN_DIR 和 $CADDY_DIR（包括配置、证书、私钥和 Token）。"
    echo '保留备份归档、普通版 Caddy 和共享依赖。'
    confirm || { echo '已取消'; return 0; }
    local state
    state=$(systemctl show "$SERVICE_NAME" -p LoadState --value) || return 1
    if [[ $state != not-found || -f $SERVICE_FILE ]]; then
        systemctl stop "$SERVICE_NAME" && systemctl disable "$SERVICE_NAME" || return 1
    fi
    rm -f -- "$CADDY_BIN" "$SERVICE_FILE" && rm -rf -- "$DROPIN_DIR" "$CADDY_DIR" && systemctl daemon-reload || return 1
    [[ ! -e $CADDY_BIN && ! -e $SERVICE_FILE && ! -e $DROPIN_DIR && ! -e $CADDY_DIR ]] || return 1
    echo 'caddydns 已彻底卸载，备份归档保留。'
}
view_live_logs() (
    trap 'exit 0' INT
    echo '正在查看 CaddyDNS 实时日志，按 Ctrl+C 返回。'
    journalctl -u "$SERVICE_NAME" -n 50 -f --no-pager
)
show_menu() {
    [[ -t 1 && ${TERM:-dumb} != dumb ]] && clear
    echo '===== Caddy Cloudflare DNS 管理 ====='
    printf '程序：%s\n配置：%s\n证书：%s\n服务：%s\n环境：%s\n管理地址：%s\n备份目录：%s\n' "$CADDY_BIN" "$CADDY_FILE" "$CERT_DIR" "$SERVICE_FILE" "$ENV_FILE" "$ADMIN_ADDR" "$BACKUP_DIR"
    echo '----- 当前站点（备注名 / 域名与端口） -----'
    list_sites
    echo '-----------------------------------------'
    echo '1. 编译安装caddyDNS版'
    echo '2. 编译更新'
    echo '3. 添加 Cloudflare API 配置'
    echo '4. 添加反向代理配置'
    echo '5. 重载 CaddyDNS'
    echo '6. 停止 CaddyDNS'
    echo '7. 删除反向代理配置'
    echo '8. 编辑 CaddyDNS 配置文件'
    if [[ -t 1 && ${TERM:-dumb} != dumb ]]; then
        printf '9. %s默认启用%s/更新 Cloudflare 真实 IP 信任\n' "$GREEN" "$RESET"
    else
        echo '9. 默认启用/更新 Cloudflare 真实 IP 信任'
    fi
    echo '10. 实时日志'
    echo '11. 添加 TLS Skip Verify 反向代理'
    echo '12. 添加 HTTPS 域名反代（验证证书）'
    if [[ -t 1 && ${TERM:-dumb} != dumb ]]; then
        printf '21. 备份%s（备份到%s目录）%s\n' "$GREEN" "$BACKUP_DIR" "$RESET"
    else
        printf '21. 备份（备份到%s目录）\n' "$BACKUP_DIR"
    fi
    echo '22. 恢复'
    echo '23. 编辑环境变量文件'
    echo '24. 查看/切换站点 API 密钥'

    echo '99. 卸载caddyDNS'
    echo '00. 修复'
    echo '0. 退出'
}
main() {
    [[ $EUID == 0 ]] || { err '请用 root 运行。'; return 1; }
    local choice
    while :; do
        show_menu
        IFS= read -r -p '请选择操作编号：' choice || return 0
        local -a action=()
        case $choice in
            1) action=(install_or_update install);; 2) action=(install_or_update update);;
            3) action=(add_api);; 4) action=(add_reverse_proxy);;
            5) action=(reload_caddy);; 6) action=(systemctl stop "$SERVICE_NAME");; 7) action=(delete_reverse_proxy);;
            8) action=(edit_file "$CADDY_FILE" 600);; 9) action=(refresh_cloudflare_trust);;
            10) view_live_logs || err '读取 CaddyDNS 日志失败。'; continue;;
            11) action=(add_reverse_proxy tls-skip-verify);;
            12) action=(add_reverse_proxy tls-verify);;
            21) action=(backup_app);; 22) action=(restore_app);;
            23) action=(edit_file "$ENV_FILE" 600);; 24) action=(switch_site_token);;
            99) action=(uninstall_dns);; 00) action=(repair_dns);; 0) echo '已退出'; return 0;;
            *) echo '无效选项';;
        esac
        if ((${#action[@]})); then
            if ! ( flock -n 9 || { err '已有操作在执行。'; exit 1; }; "${action[@]}" ) 9>/run/lock/caddydns-manager.lock; then err '操作未完成。'; fi
        fi
        IFS= read -r -p '按回车继续...' || return 0
    done
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then main "$@"; fi
