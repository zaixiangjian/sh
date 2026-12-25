#!/bin/bash
# LDNMP_SCHEDULE_API=1
# Standalone LDNMP updater. Never sources or invokes kejilion.sh.
# --check (default): metadata only. --apply: 30 minutes from LDNMP_SCHEDULE (Asia/Shanghai).
# --apply-anytime: deliberate foreground maintenance override.
set -o pipefail
umask 077
export PATH=/usr/sbin:/usr/bin:/sbin:/bin:/usr/local/bin:/usr/local/sbin

ldnmp_auto_log_writer() {
  python3 -c '
import os, pathlib, stat, sys, tempfile
base = pathlib.Path(sys.argv[1]); cap = int(sys.argv[2]); current = base / "upgrade.log"
guide = ("==================================\n快速查找脚本运行情况\n"
         "本轮结果：更新成功\n本轮结果：更新失败\n"
         "==================================\n").encode() if len(sys.argv) > 3 else b""
flags = os.O_WRONLY | os.O_APPEND | os.O_CREAT | os.O_NOFOLLOW | os.O_NONBLOCK
def normalize():
    for i, name in enumerate(("upgrade.log", "upgrade.log.1", "upgrade.log.2")):
        path = base / name
        try:
            with os.fdopen(os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK), "rb") as f:
                info = os.fstat(f.fileno())
                if not stat.S_ISREG(info.st_mode) or info.st_uid != os.geteuid() or info.st_nlink != 1 or info.st_mode & 0o077:
                    raise OSError("unsafe log file")
                if i == 2:
                    path.unlink(); continue
                if f.read(len(guide)) == guide and info.st_size <= cap:
                    continue
                remaining = cap - len(guide)
                f.seek(max(0, info.st_size - remaining))
                data = f.read(remaining)
        except FileNotFoundError:
            continue
        if data.startswith(b"==================================\n"):
            data = data.split(b"==================================\n", 2)[-1]
        with tempfile.NamedTemporaryFile(dir=base, prefix=".upgrade-log-", delete=False) as tmp:
            try:
                tmp.write(guide + data)
                tmp.close()
                os.replace(tmp.name, path)
            finally:
                if os.path.exists(tmp.name): os.unlink(tmp.name)
def open_log():
    fd = os.open(current, flags, 0o600)
    info = os.fstat(fd)
    if not stat.S_ISREG(info.st_mode) or info.st_uid != os.geteuid() or info.st_nlink != 1 or info.st_mode & 0o077:
        os.close(fd)
        raise OSError("unsafe log file")
    file = os.fdopen(fd, "ab", buffering=0)
    if not info.st_size and guide:
        file.write(guide)
    return file, info.st_size or len(guide)
def emit(stream):
    if guide: normalize()
    file, size = open_log()
    try:
        while chunk := stream.read1(65536):
            pending = memoryview(chunk)
            while pending:
                if size >= cap:
                    file.close()
                    os.replace(current, base / "upgrade.log.1")
                    file, size = open_log()
                count = file.write(pending[:cap - size]); size += count; pending = pending[count:]
    finally:
        file.close()
try:
    emit(sys.stdin.buffer)
except (OSError, ValueError) as exc:
    print(f"LDNMP log writer: {exc}", file=sys.stderr)
    # Keep draining so a logging failure does not interrupt an in-flight database cutover.
    while chunk := sys.stdin.buffer.read1(65536):
        sys.stderr.buffer.write(chunk)
    sys.exit(1)
' "$@"
}

ldnmp_auto_run_logged() (
  local logdir=/home/web/log/LDNMP-ScheduledUpgrade dir rc AUTO_STATUS source=手动执行 spool started
  local -a status
  local spool_fd
  [ "$EUID" -eq 0 ] || return 1
  for dir in /home/web /home/web/log "$logdir"; do
    [ ! -L "$dir" ] || { echo "日志路径不能是符号链接：$dir" >&2; return 1; }
    [ -d "$dir" ] || mkdir -m 0700 -- "$dir" || return 1
    [ "$(stat -c '%u' -- "$dir")" = 0 ] || return 1
    local mode; mode=$(stat -c '%a' -- "$dir") || return 1
    (( (8#$mode & 0022) == 0 )) || return 1
  done
  [ "$(stat -c '%a' -- "$logdir")" = 700 ] || { echo "日志目录需为 0700：$logdir" >&2; return 1; }
  exec 7>/run/kejilion-ldnmp-auto-log.lock || return 1
  flock -n 7 || { echo '已有自动更新任务运行，跳过。'; return 0; }
  AUTO_STATUS=$(mktemp /run/ldnmp-auto-status.XXXXXXXX) || return 1
  spool=$(mktemp /run/ldnmp-auto-output.XXXXXXXX) || { rm -f -- "$AUTO_STATUS"; return 1; }
  export AUTO_STATUS
  trap 'rm -f -- "$AUTO_STATUS" "$spool"' EXIT
  exec {spool_fd}>"$spool" || return 1
  if [ "$1" = --apply ] && [ -n "${INVOCATION_ID:-}" ]; then source=定时执行; fi
  started=$(TZ=Asia/Shanghai date '+%F %T %z')
  main "$@" 2>&1 | tail -c 983040 >&"$spool_fd"
  status=("${PIPESTATUS[@]}")
  exec {spool_fd}>&-
  rc=${status[0]}
  if [ "${status[1]}" != 0 ]; then echo '本轮日志暂存失败。' >&2; [ "$rc" != 0 ] || rc=1; fi
  if [ "$rc" = 0 ] && ! grep -Eq $'^(nginx|mysql|php|redis|php74)\t已更新 ' "$AUTO_STATUS"; then
    cat -- "$spool"
    return 0
  fi
  {
    printf '%s\n%s\n%s（北京时间）\n' '------------------------------------------------' "$source" "$started"
    ldnmp_auto_print_result "$AUTO_STATUS" "$rc" "$spool"
    printf '结束时间：%s（北京时间）\n退出码：%s\n%s\n' "$(TZ=Asia/Shanghai date '+%F %T %z')" "$rc" '------------------------------------------------'
    exit "$rc"
  } 2>&1 | ldnmp_auto_log_writer "$logdir" $((1024 * 1024)) with-guide
  status=("${PIPESTATUS[@]}")
  [ "${status[0]}" = 0 ] || return "${status[0]}"
  return "${status[1]}"
)

ldnmp_auto_status() {
  [ -z "${AUTO_STATUS:-}" ] || printf '%s\t%s\n' "$1" "$2" >> "$AUTO_STATUS"
}

ldnmp_auto_print_result() {
  local service value name any=n failed=n details=${3:-} reason version_text
  local -A values=() names=([nginx]=Nginx [mysql]=MySQL [php]=php [redis]=Redis [php74]=php74)
  while IFS=$'\t' read -r service value; do
    [[ "$service" =~ ^(nginx|mysql|php|redis|php74)$ ]] || continue
    values[$service]=$value
  done < "$1"
  for service in nginx mysql php redis php74; do
    name=${names[$service]}; value=${values[$service]:-未检查}
    case "$value" in
      '候选 '*) value="未切换 — ${value#候选 }" ;;
      '已更新 '*)
        any=y; value=${value#已更新 }
        case "$service" in
          php|php74)
            version_text=${value%%；ionCube *}
            value="$version_text，扩展验收通过${value#"$version_text"}" ;;
          *) value+=，切换成功 ;;
        esac ;;
      更新失败*)
        failed=y
        if [ -n "$details" ] && [[ "$service" = php || "$service" = php74 ]]; then
          reason=$(grep -E "^${service} 的 (PHP-FPM 未加载扩展：|php(-fpm)? 有原环境扩展未包含在新成品中：)" "$details" | tail -n 1)
          [ -z "$reason" ] || value+=" — ${reason#* 的 }"
        fi ;;
    esac
    printf '%s：%s\n' "$name" "$value"
  done
  if [ "$2" != 0 ]; then
    if [ "$failed" = n ] && [ -n "$details" ]; then
      reason=$(grep -E '^(组件检查失败：|预检未完成，|存在.*备份，|维护窗口已过，|Compose 已变化，|Docker 磁盘可用空间不足|任务中断或恢复未确认，|MySQL 已升级，但临时备份清理失败)' "$details" | tail -n 1)
      [ -z "$reason" ] || printf '失败原因：%s\n' "$reason"
    fi
    echo '本轮结果：更新失败'
  elif [ "$any" = y ]; then echo '本轮结果：更新成功'
  else echo '本轮结果：无变化'; fi
}

ldnmp_auto_cleanup_builds() {
  local refs ref label
  refs=$(timeout 20 docker image ls --filter 'label=org.kejilion.ldnmp.auto-build=true' --format '{{.Repository}}:{{.Tag}}') || return 1
  while IFS= read -r ref; do
    case "$ref" in kejilion-auto-build/php:temporary|kejilion-auto-build/php74:temporary) ;; *) continue ;; esac
    label=$(timeout 15 docker image inspect --format '{{index .Config.Labels "org.kejilion.ldnmp.auto-build"}}' "$ref") || return 1
    [ "$label" = true ] && timeout 30 docker image rm "$ref" >/dev/null || {
      echo "暂存构建镜像清理失败：$ref；不继续积累。" >&2; return 1;
    }
  done <<< "$refs"
}

ldnmp_auto_backup_space() {
  local bytes free reserve=$((1024 * 1024 * 1024))
  bytes=$(timeout 30 du -sx --block-size=1 -- "$1") || return 1
  bytes=${bytes%%[[:space:]]*}
  free=$(df -B1 --output=avail -- "$2" | python3 -c 'import sys; print(sys.stdin.read().split()[-1])') || return 1
  [[ "$bytes" =~ ^[0-9]+$ && "$free" =~ ^[0-9]+$ ]] && ((free >= 2 * bytes + reserve)) || {
    echo '磁盘余量不足：需预留两份 MySQL 数据体积和 1 GiB，未停止数据库。' >&2; return 1;
  }
}

ldnmp_auto_docker_space() {
  local root free
  root=$(timeout 15 docker info --format '{{.DockerRootDir}}') || return 1
  [ -d "$root" ] || return 1
  free=$(df -B1 --output=avail -- "$root" | python3 -c 'import sys; print(sys.stdin.read().split()[-1])') || return 1
  [[ "$free" =~ ^[0-9]+$ ]] && ((free >= 5 * 1024 * 1024 * 1024)) || {
    echo 'Docker 磁盘可用空间不足 5 GiB，跳过自动更新。' >&2; return 1;
  }
}

ldnmp_compose_set_image() {
  local service="$1"
  local image="$2"
  local compose_file="${3:-/home/web/docker-compose.yml}"
  [ -f "$compose_file" ] || return 1
  python3 - "$compose_file" "$service" "$image" <<'PY'
import sys
path, service, image = sys.argv[1:4]
lines = open(path, encoding='utf-8').read().splitlines(True)
out = []
in_service = False
service_indent = None
changed = False
for line in lines:
    stripped = line.lstrip(' ')
    indent = len(line) - len(stripped)
    if stripped.startswith(service + ':') and indent >= 2:
        in_service = True
        service_indent = indent
        out.append(line)
        continue
    if in_service and stripped and not stripped.startswith('#') and indent <= service_indent and ':' in stripped:
        in_service = False
        service_indent = None
    if in_service and stripped.startswith('image:'):
        newline = '\n' if line.endswith('\n') else ''
        out.append(' ' * indent + 'image: ' + image + newline)
        changed = True
    else:
        out.append(line)
if not changed:
    sys.exit(1)
open(path, 'w', encoding='utf-8').write(''.join(out))
PY
}

ldnmp_prepare_php_socket_binds() {
  # The host files are the only managed listener overrides.
  python3 - "$@" <<'LDNMP_FPM_SOCKET'
import json, os, pathlib, re, subprocess, sys, tempfile
compose = pathlib.Path(sys.argv[1]).absolute()
root = pathlib.Path(sys.argv[2]).absolute()
selected = sys.argv[3:]
directory = root / 'php-fpm'
target = '/usr/local/etc/php-fpm.d/zzz-unix-socket.conf'
command = ['docker', 'compose', '--project-directory', str(root), '-f']

def model(file):
    run = subprocess.run(command + [str(file), 'config', '--format', 'json'], stdout=subprocess.PIPE, check=True)
    return json.loads(run.stdout)['services']

def validate_file(path, expected):
    if path.is_symlink() or not path.is_file():
        raise ValueError(f'{path} 必须是普通文件，未覆盖。')
    actual = [s.strip() for s in path.read_text().splitlines() if s.strip() and not s.lstrip().startswith((';', '#'))]
    normalized = lambda s: re.sub(r'\s*=\s*', '=', s)
    if not actual or actual[0] != '[www]' or sorted(map(normalized, actual[1:])) != sorted(map(normalized, expected[1:])):
        raise ValueError(f'{path} 与预期的 PHP Socket 配置冲突，未覆盖。')

try:
    if not selected or set(selected) - {'php', 'php74'}:
        raise ValueError('PHP Socket 服务名无效。')
    if root.is_symlink() or compose.is_symlink() or directory.is_symlink():
        raise ValueError('PHP Socket 配置路径不能是符号链接。')
    services = model(compose)
    if services['nginx'].get('network_mode') != 'host':
        sys.exit(0)
    original = compose.read_bytes()
    lines = original.decode().splitlines(keepends=True)
    files = {}
    for name in selected:
        path = directory / (name + '.conf')
        expected = ['[www]', f'listen = /run/{name}/php-fpm.sock', 'listen.owner = 101', 'listen.group = 101', 'listen.mode = 0660']
        if path.exists() or path.is_symlink():
            validate_file(path, expected)
        files[name] = (path, expected)
        mounts = services[name].get('volumes', [])
        volume = lambda vs: next((v['source'] for v in vs if v['type'] == 'volume' and v['target'] == '/run/' + name), None)
        if not volume(mounts) or volume(mounts) != volume(services['nginx'].get('volumes', [])):
            raise ValueError(f'{name} 缺少与 Nginx 共用的 Socket 卷。')
        for v in mounts:
            dest = v['target']
            if dest == target:
                if v['type'] != 'bind' or pathlib.Path(v['source']) != path or not v.get('read_only'):
                    raise ValueError(f'{name} 的 PHP Socket 配置挂载冲突。')
            elif dest == '/usr/local/etc/php-fpm.d' or (
                pathlib.PurePosixPath(dest).parent == pathlib.PurePosixPath(target).parent
                and pathlib.PurePosixPath(dest).match('*socket*.conf')
            ):
                raise ValueError(f'{name} 有其他 PHP-FPM 配置覆盖挂载，请先处理冲突。')
        start = next(i for i, line in enumerate(lines) if line.rstrip() == '  ' + name + ':')
        end = next((i for i in range(start+1, len(lines)) if lines[i].strip() and not lines[i].lstrip().startswith('#') and len(lines[i])-len(lines[i].lstrip()) <= 2), len(lines))
        insert = next(i for i in range(start+1, end) if lines[i].rstrip() == '    volumes:') + 1
        prefix = f'      - ./php-fpm/{name}.conf:'
        newline = '\r\n' if lines[insert-1].endswith('\r\n') else '\n'
        relevant = [i for i in range(insert, end) if lines[i].rstrip() == prefix + target + ':ro']
        if len(relevant) != sum(v['target'] == target for v in mounts):
            raise ValueError(f'{name} 的挂载格式非标准或重复，未修改。')
        if not relevant:
            lines.insert(insert, prefix + target + ':ro' + newline)

    directory.mkdir(mode=0o755, exist_ok=True)
    for path, expected in files.values():
        if not path.exists() and not path.is_symlink():
            with tempfile.NamedTemporaryFile(dir=directory, prefix='.socket-', delete=False) as stage:
                pending = pathlib.Path(stage.name)
                stage.write(('\n'.join(expected) + '\n').encode())
            try:
                os.chmod(pending, 0o644)
                try:
                    os.link(pending, path)
                except FileExistsError:
                    pass
            finally:
                pending.unlink()
        validate_file(path, expected)
    updated = ''.join(lines).encode()
    if updated != original:
        with tempfile.NamedTemporaryFile(dir=compose.parent, prefix='.php-socket-compose-', delete=False) as stage:
            pending = pathlib.Path(stage.name)
            stage.write(updated)
        try:
            result = model(pending)
            for name, service in services.items():
                if name not in selected and result[name] != service:
                    raise ValueError(f'{name} 不应被本次 PHP Socket 配置修改。')
            for name, (path, _) in files.items():
                mounts = [v for v in result[name].get('volumes', []) if v['target'] == target]
                if len(mounts) != 1 or mounts[0]['target'] != target or mounts[0]['source'] != str(path) or not mounts[0].get('read_only'):
                    raise ValueError(f'{name} 的新 Socket 配置挂载未通过校验。')
            if compose.read_bytes() != original:
                raise ValueError('Compose 在预检期间已被修改，未覆盖。')
            os.chmod(pending, compose.stat().st_mode & 0o777)
            os.replace(pending, compose)
        finally:
            pending.unlink(missing_ok=True)
except (OSError, ValueError, KeyError, StopIteration, subprocess.CalledProcessError) as exc:
    sys.exit(f'PHP Socket 配置准备失败：{exc or "未找到标准服务或 volumes 列表"}')
LDNMP_FPM_SOCKET
}

ldnmp_wait_php_socket() {
  local container="$1" service="$2" i
  case "$service" in php|php74) ;; *) return 1 ;; esac
  for ((i=0; i<20; i++)); do
    docker exec "$container" php -n -r 'exit(@stream_socket_client("unix://".$argv[1],$n,$e,1) ? 0 : 1);' -- "/run/$service/php-fpm.sock" >/dev/null 2>&1 && return 0
    sleep 1
  done
  echo "$service 的 PHP-FPM Socket 未就绪。" >&2
  return 1
}

ldnmp_latest_redis_extension_version() (
  set -o pipefail
  curl -fsSL --connect-timeout 8 --max-time 20 https://pecl.php.net/rest/r/redis/allreleases.xml | python3 -c '
import re, sys, xml.etree.ElementTree as ET
root = ET.parse(sys.stdin).getroot()
versions = [v for release in root.findall("{*}r")
            if release.findtext("{*}s") == "stable"
            for v in [release.findtext("{*}v", "")]
            if re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", v)]
if not versions:
    sys.exit("PECL 未返回有效的 Redis 扩展正式版。")
print(max(versions, key=lambda v: tuple(map(int, v.split(".")))))
'
)

ldnmp_fetch_latest_php_extension_installer() (
  set -o pipefail
  local dir="$1" metadata release asset_url installer_sha asset="$1/install-php-extensions"
  mkdir -p -- "$dir" || return 1
  if [ ! -f "$asset" ]; then
    metadata=$(curl -fsSL --connect-timeout 8 --max-time 30 \
      https://api.github.com/repos/mlocati/docker-php-extension-installer/releases/latest | python3 -c '
import json, re, sys
release = json.load(sys.stdin)
tag = release["tag_name"]
if not re.fullmatch(r"v?[0-9]+(?:\.[0-9]+){2}", tag) or release.get("draft") or release.get("prerelease"):
    sys.exit("无效的扩展安装器正式版。")
assets = [asset for asset in release["assets"] if asset["name"] == "install-php-extensions"]
url = f"https://github.com/mlocati/docker-php-extension-installer/releases/download/{tag}/install-php-extensions"
if len(assets) != 1 or assets[0].get("browser_download_url") != url:
    sys.exit("未找到官方扩展安装器资产。")
digest = assets[0].get("digest") or ""
if not re.fullmatch(r"sha256:[0-9a-f]{64}", digest):
    sys.exit("官方扩展安装器缺少有效 SHA-256。")
print(tag, url, digest[7:])
') || return 1
    read -r release asset_url installer_sha <<< "$metadata"
    trap 'rm -f -- "$asset.part"' EXIT
    curl -fsSL --connect-timeout 8 --max-time 60 -o "$asset.part" "$asset_url" || return 1
    printf '%s  %s\n' "$installer_sha" "$asset.part" | sha256sum -c --status || return 1
    sh -n "$asset.part" || return 1
    mv -T -- "$asset.part" "$asset" || return 1
    printf 'PHP 扩展安装器：%s（SHA-256 已校验）\n' "$release" >&2
  fi
  sha256sum < "$asset" | cut -d ' ' -f 1
)

ldnmp_stage_php_image() {
  local service="$1" base="$2" ioncube="$3" dir="$4/php-build" key tag base_id
  local installer_sha redis_version="${6:-}"
  [[ "$redis_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || return 1
  base_id=$(docker image inspect "$base" --format '{{.Id}}') || return 1
  [ "$base_id" = "${5:-$base_id}" ] || return 1
  installer_sha=$(ldnmp_fetch_latest_php_extension_installer "$dir") || {
    echo '最新 PHP 扩展安装器获取或校验失败，未切换容器。' >&2
    return 1
  }
  key=$(printf '%s\n' "$base" "$base_id" "$ioncube" "$installer_sha" "$redis_version" 'ldnmp-php-v4' | sha256sum) || return 1
  tag="kejilion-auto-build/$service:temporary"
  printf '正在预编译 %s 扩展并刷新编译依赖，旧容器继续运行。\n' "$service" >&2
  timeout 900 docker build --no-cache --pull=false --progress=plain --build-arg "PHP_BASE=$base" --build-arg "IONCUBE=$ioncube" \
      --build-arg "REDIS_EXTENSION_VERSION=$redis_version" --label "org.kejilion.ldnmp.auto-build-key=${key:0:32}" \
      -t "$tag" -f - "$dir" >&2 <<'LDNMP_PHP_BUILD' || return 1
ARG PHP_BASE
FROM ${PHP_BASE}
ARG PHP_BASE
ARG IONCUBE
ARG REDIS_EXTENSION_VERSION
LABEL org.kejilion.ldnmp.php-base=${PHP_BASE} org.kejilion.ldnmp.auto-build=true
COPY --chmod=0755 install-php-extensions /usr/local/bin/install-php-extensions
RUN set -eu; \
    install-php-extensions imagick mysqli pdo_mysql gd intl zip exif bcmath opcache "redis-${REDIS_EXTENSION_VERSION}"; \
    if [ "$IONCUBE" = y ]; then install-php-extensions ioncube_loader; \
      for f in "$PHP_INI_DIR"/conf.d/*ioncube*.ini; do \
        [ "$f" = "$PHP_INI_DIR/conf.d/00-ioncube.ini" ] || mv "$f" "$PHP_INI_DIR/conf.d/00-ioncube.ini"; \
      done; \
    fi; \
    printf '%s\n' 'upload_max_filesize=50M' 'post_max_size=50M' 'memory_limit=256M' \
      'max_execution_time=1200' 'max_input_time=600' 'max_input_vars=3000' > "$PHP_INI_DIR/conf.d/zz-kejilion.ini"
LDNMP_PHP_BUILD
  [ "$(docker image inspect "$base" --format '{{.Id}}')" = "$base_id" ] || return 1
  docker run --rm --pull never --network none --entrypoint sh "$tag" -ec '
    php-fpm -t
    php -r '\''foreach (["imagick","mysqli","pdo_mysql","gd","intl","zip","exif","bcmath","Zend OPcache","redis"] as $m) { if (!extension_loaded($m)) { fwrite(STDERR,"Missing extension: $m\n"); exit(1); } } exit(extension_loaded("ionCube Loader") === ($argv[1] === "y") ? 0 : 1);'\'' "$1"
    php-fpm -F &
    pid=$!
    trap '\''kill "$pid" 2>/dev/null || :; wait "$pid" 2>/dev/null || :'\'' EXIT
    for i in 1 2 3 4 5; do
      php -r '\''exit(@fsockopen("127.0.0.1",9000,$e,$m,1) ? 0 : 1);'\'' && exit 0
      sleep 1
    done
    exit 1
  ' sh "$ioncube" >&2 || return 1
  printf '%s\n' "$tag"
}

ldnmp_php_update_modules() {
  local modules extension
  docker exec "$1" test -x /usr/local/bin/install-php-extensions || {
    printf '%s 缺少可执行的 PHP 扩展安装器。\n' "$1" >&2
    return 1
  }
  docker exec "$1" php -r 'foreach (["imagick","mysqli","pdo_mysql","gd","intl","zip","exif","bcmath","Zend OPcache","redis"] as $m) { if (!extension_loaded($m)) { fwrite(STDERR,"Missing extension: $m\n"); exit(1); } } exit(extension_loaded("ionCube Loader") === ($argv[1] === "y") ? 0 : 1);' "$2" || return 1
  modules=$(timeout 15 docker exec "$1" php-fpm -m) || return 1
  for extension in imagick mysqli pdo_mysql gd intl zip exif bcmath 'Zend OPcache' redis; do
    grep -Fxq -- "$extension" <<< "$modules" || { printf '%s 的 PHP-FPM 未加载扩展：%s\n' "$1" "$extension" >&2; return 1; }
  done
  if grep -Fxq 'ionCube Loader' <<< "$modules"; then [ "$2" = y ]; else [ "$2" = n ]; fi || {
    printf '%s 的 PHP-FPM ionCube 状态不符合原配置。\n' "$1" >&2; return 1;
  }
  timeout 15 docker exec "$1" php-fpm -t
}

ldnmp_stage_php_runtime() (
  local service="$1" base="$2" built="$3" ioncube="$4" work="$5" socket_root="$6" network_mode="$7" old="${8:-}" stock= prepared= i path
  trap 'for id in "$stock" "$prepared"; do [ -z "$id" ] || docker rm -f "$id" >/dev/null 2>&1 || :; done; rm -f -- "$work/$service.stock" "$work/$service.built"' EXIT
  local -a mounts=()
  if [ "$network_mode" = host ]; then
    mounts=(--tmpfs "/run/$service" --mount "type=bind,src=$socket_root/php-fpm/$service.conf,dst=/usr/local/etc/php-fpm.d/zzz-unix-socket.conf,readonly")
  fi
  stock=$(docker create --pull never --network none "${mounts[@]}" "$base") || return 1
  prepared=$(docker create --pull never --network none "$built") || return 1
  docker export "$stock" > "$work/$service.stock" && docker export "$prepared" > "$work/$service.built" || return 1
  local -a tune=()
  if [ -n "$old" ]; then
    docker exec "$old" true || return 1
    for path in /usr/local/etc/php/php.ini /usr/local/etc/php/conf.d/optimized_php.ini /usr/local/etc/php-fpm.d/www.conf; do
      if docker exec "$old" test -f "$path"; then
        docker exec "$old" test ! -L "$path" || return 1
        docker cp "$old:$path" "$work/$service.${path##*/}" || return 1
        tune+=("$path" "$work/$service.${path##*/}")
      fi
    done
  fi
  python3 - "$work/$service.stock" "$work/$service.built" "$work/$service.runtime.tar" "${tune[@]}" <<'LDNMP_PHP_RUNTIME' || return 1
import copy, hashlib, pathlib, sys, tarfile

def signature(archive, member):
    h = hashlib.sha256()
    if member.isfile():
        with archive.extractfile(member) as stream:
            for block in iter(lambda: stream.read(1024 * 1024), b''):
                h.update(block)
    return member.type, member.linkname, member.mode, member.uid, member.gid, h.digest()

with tarfile.open(sys.argv[1]) as stock, tarfile.open(sys.argv[2]) as built, tarfile.open(sys.argv[3], 'w') as out:
    original = {m.name: m for m in stock}
    for member in built:
        name = member.name
        if name == 'usr/local/bin/install-php-extensions':
            if not member.isfile() or not member.mode & 0o111:
                raise SystemExit('Invalid PHP extension installer in built image')
        elif not name.startswith(('lib/', 'usr/lib/', 'usr/local/lib/php/extensions/', 'usr/local/etc/php/conf.d/')):
            continue
        if not (member.isfile() or member.issym() or member.islnk()):
            continue
        if pathlib.PurePosixPath(name).is_absolute() or '..' in pathlib.PurePosixPath(name).parts:
            raise SystemExit('Invalid PHP runtime path')
        previous = original.get(name)
        if previous is not None and signature(stock, previous) == signature(built, member):
            continue
        if name == 'usr/local/etc/php/conf.d/zz-kejilion.ini':
            member = copy.copy(member)
            member.name = 'usr/local/etc/php/conf.d/10-kejilion-defaults.ini'
            out.addfile(member, built.extractfile(built.getmember(name)))
            continue
        if member.islnk():
            target = built.getmember(member.linkname)
            link = copy.copy(member)
            link.type, link.linkname, link.size = tarfile.REGTYPE, '', target.size
            out.addfile(link, built.extractfile(member))
        else:
            out.addfile(member, built.extractfile(member) if member.isfile() else None)
    for name, file in zip(sys.argv[4::2], sys.argv[5::2]):
        if not pathlib.Path(file).is_file() or pathlib.Path(file).is_symlink():
            raise SystemExit('Invalid PHP tuning file')
        out.add(file, arcname=name.lstrip('/'), recursive=False)
LDNMP_PHP_RUNTIME
  docker cp -a - "$stock:/" < "$work/$service.runtime.tar" && docker start "$stock" >/dev/null || return 1
  ldnmp_php_update_modules "$stock" "$ioncube" || return 1
  if [ -n "$old" ]; then
    local extra sapi
    for sapi in php php-fpm; do
      timeout 15 docker exec "$old" "$sapi" -m > "$work/$service.$sapi.previous-modules" &&
        timeout 15 docker exec "$stock" "$sapi" -m > "$work/$service.$sapi.next-modules" || return 1
      extra=$(python3 - "$work/$service.$sapi.previous-modules" "$work/$service.$sapi.next-modules" <<'LDNMP_EXTRA_MODULES'
from pathlib import Path
import sys
def modules(path):
    return {line.strip().lower() for line in Path(path).read_text().splitlines()
            if line.strip() and not line.startswith('[')}
previous, candidate = map(modules, sys.argv[1:])
print(', '.join(sorted(previous - candidate)))
LDNMP_EXTRA_MODULES
      ) || return 1
      if [ -n "$extra" ]; then
        printf '%s 的 %s 有原环境扩展未包含在新成品中：%s；未切换容器。\n' "$service" "$sapi" "$extra" >&2
        return 1
      fi
    done
  fi
  for i in 1 2 3 4 5; do
    if docker exec "$stock" php -r 'exit(@stream_socket_client($argv[1],$n,$e,1)?0:1);' \
      "$([ "$network_mode" = host ] && printf 'unix:///run/%s/php-fpm.sock' "$service" || printf 'tcp://127.0.0.1:9000')"; then
      return 0
    fi
    sleep 1
  done
  return 1
)

ldnmp_update_readiness() {
  local service="$1" i reply
  case "$service" in
    php|php74)
      reply=$(docker inspect --type container --format '{{.HostConfig.NetworkMode}}' nginx) || return 1
      if [ "$reply" = host ]; then
        ldnmp_wait_php_socket "$service" "$service" &&
          docker exec -u nginx nginx test -S "/run/$service/php-fpm.sock" &&
          docker exec -u nginx nginx test -w "/run/$service/php-fpm.sock"
        return $?
      fi ;;
  esac
  for ((i=0; i<60; i++)); do
    case "$service" in
      mysql)
        docker exec mysql sh -ec 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql --protocol=socket -uroot -Nse "SELECT 1"' >/dev/null 2>&1 && return 0 ;;
      redis)
        reply=$(docker exec redis redis-cli PING 2>/dev/null) && [ "$reply" = PONG ] && return 0 ;;
      php|php74)
        docker exec "$service" php -r 'exit(@fsockopen("127.0.0.1",9000,$e,$m,1) ? 0 : 1);' >/dev/null 2>&1 && return 0 ;;
      nginx)
        docker exec nginx sh -ec 'test -s /var/run/nginx.pid && kill -0 "$(cat /var/run/nginx.pid)" && nginx -t' >/dev/null 2>&1 && return 0 ;;
    esac
    sleep 2
  done
  echo "$service 未通过运行检查，请查看容器日志。" >&2
  return 1
}

ldnmp_update_check_nginx() {
  local model="$1" work="$2" output main_conf="${3:-}"
  # 只挂载候选需要的只读配置和证书；不发布端口、不运行入口脚本。
  python3 - "$model" "$work/nginx-check.json" "$main_conf" <<'LDNMP_NGINX_CHECK' || return 1
import json, sys
with open(sys.argv[1]) as f:
    model = json.load(f)
svc = model['services']['nginx']
mode = svc.get('network_mode')
if mode not in (None, '', 'host') or svc.get('entrypoint') or svc.get('command'):
    raise SystemExit('Nginx 有自定义网络模式或启动参数；需要单独预检，未切换。')
mounts = []
volumes = {}
for v in svc.get('volumes', []):
    target = v['target']
    if target.startswith('/etc/nginx/') or target in ('/var/www/letsencrypt', '/etc/letsencrypt'):
        if v['type'] != 'bind':
            raise SystemExit('Nginx 配置不是可只读验证的 bind mount')
        source = sys.argv[3] if target == '/etc/nginx/nginx.conf' and sys.argv[3] else v['source']
        mounts.append({'type':'bind','source':source,'target':target,'read_only':True,'bind':{'create_host_path':False}})
    elif mode == 'host' and target in ('/run/php','/run/php74'):
        if v['type'] != 'volume':
            raise SystemExit('Nginx 的 PHP Socket 不是命名卷')
        key = v['source']
        volumes[key] = {'external':True,'name':model['volumes'][key]['name']}
        mounts.append({'type':'volume','source':key,'target':target,'read_only':True,'volume':{'nocopy':True}})
networks = {key:{'external':True,'name':model['networks'][key]['name']} for key in (svc.get('networks') or {})}
probe = {'image':svc['image'],'volumes':mounts,'tmpfs':svc.get('tmpfs',[])}
if mode == 'host':
    probe['network_mode'] = 'host'
elif networks:
    probe['networks'] = list(networks)
if svc.get('extra_hosts'):
    probe['extra_hosts'] = svc['extra_hosts']
with open(sys.argv[2],'w') as f:
    json.dump({'services':{'check':probe},'networks':networks,'volumes':volumes},f)
LDNMP_NGINX_CHECK
  if ! output=$(docker compose -p "kejilion-nginx-check-${BASHPID}" -f "$work/nginx-check.json" \
      run --rm --no-deps -T --pull never --entrypoint nginx check -t 2>&1); then
    printf 'Nginx 配置预检失败：\n%s\n' "$output" >&2
    return 1
  fi
  echo 'Nginx 配置预检通过。'
}

ldnmp_redis_compare() {
  python3 - "$1" "$2" <<'LDNMP_REDIS_VERSION'
import re, sys
def version(text):
    m = re.search(r'\bv=(\d+)\.(\d+)\.(\d+)(?=\s|$)', text)
    if not m: sys.exit('Redis 版本无法确认，未切换。')
    return tuple(map(int,m.groups()))
old,new = map(version,sys.argv[1:])
if new < old:
    sys.exit('Redis 自动更新禁止降级，未切换。')
print('y' if old == new else 'n')
LDNMP_REDIS_VERSION
}

ldnmp_redis_validate_mount() {
  local mounts
  mounts=$(docker inspect --type container --format '{{json .Mounts}}' "$2") || return 1
  python3 - "$1" "$mounts" <<'LDNMP_REDIS_MOUNT'
import json, os, sys
path='/home/web/redis'
s=json.load(open(sys.argv[1]))['services']['redis']; volumes=s.get('volumes',[]); mounts=json.loads(sys.argv[2])
def fail(): sys.exit('Redis 数据挂载或启动配置不符合试升条件，未停服务。')
if len(volumes)!=1 or len(mounts)!=1 or any(s.get(k) for k in ('command','entrypoint','tmpfs','volumes_from','read_only','configs','secrets')): fail()
v,m=volumes[0],mounts[0]
if (v['type'],v['source'],v['target'],bool(v.get('read_only')))!=('bind',path,'/data',False): fail()
if (m['Type'],m['Source'],m['Destination'],m['RW'])!=('bind',path,'/data',True): fail()
if os.path.realpath(path)!=path or not os.path.isdir(path): fail()
with open('/proc/self/mountinfo') as f:
    if any(line.split()[4]==path or line.split()[4].startswith(path+'/') for line in f): fail()
LDNMP_REDIS_MOUNT
  [ "$(timeout 10 docker exec redis redis-cli --raw CONFIG GET dir)" = $'dir\n/data' ] &&
    [ "$(timeout 10 docker exec redis redis-cli --raw CONFIG GET appendonly)" = $'appendonly\nno' ] &&
    [ "$(timeout 10 docker exec redis redis-cli --raw CONFIG GET dbfilename)" = $'dbfilename\ndump.rdb' ] &&
    [[ "$(timeout 10 docker exec redis redis-cli --raw CONFIG GET save)" =~ ^save[[:space:]][0-9]+[[:space:]][0-9]+ ]] || {
      echo 'Redis 使用非标准持久化配置（仅验证了默认 RDB），请手动更新。' >&2; return 1;
    }
}

ldnmp_redis_test_copy() {
  local probe="$1" image="$2" data="$3" i
  [ -s "$data/dump.rdb" ] || { echo 'Redis 冷备份缺少 dump.rdb，未切换。' >&2; return 1; }
  timeout 30 docker run -d --pull never --name "$probe" --network none \
    --mount "type=bind,src=$data,dst=/data" "$image" redis-server --save '' --appendonly no >/dev/null || return 1
  for ((i=0;i<15;i++)); do
    if [ "$(timeout 4 docker exec "$probe" redis-cli PING 2>/dev/null)" = PONG ]; then
      timeout 4 docker exec "$probe" redis-cli INFO keyspace >/dev/null || return 1
      echo 'Redis 持久化副本加载成功，未接入业务网络。'
      return 0
    fi
    [ "$(timeout 4 docker inspect --type container --format '{{.State.Running}}' "$probe")" = true ] || break
    sleep 1
  done
  echo 'Redis 持久化副本试升失败。' >&2
  timeout 5 docker logs --tail 20 "$probe" >&2 || :
  return 1
}

ldnmp_update_restore_service() {
  local service="$1" previous_image="$2" live="$3" work="$4" previous_container="$5" current previous_ref
  case "$service" in nginx|php|php74|redis) ;; *) return 1 ;; esac
  if [ "$service" = redis ] && [ "${redis_same_version:-n}" != y ]; then
    echo "Redis 新版可能已接收写入，不自动覆盖数据；保留冷备份：${redis_backup:-未找到}。" >&2
    return 1
  fi
  cmp -s -- "$live" "$work/original" || return 1
  previous_ref=$(set -o pipefail; docker compose --project-directory "${live%/*}" -f "$work/before-service.yml" config --format json |
    python3 -c 'import json,sys; print(json.load(sys.stdin)["services"][sys.argv[1]]["image"])' "$service") || return 1
  docker image tag "$previous_image" "$previous_ref" &&
    [ "$(docker image inspect --format '{{.Id}}' "$previous_ref")" = "$previous_image" ] &&
    cmp -s -- "$live" "$work/original" || return 1
  current=$(docker inspect --type container --format '{{.Id}}' "$service" 2>/dev/null) || current=
  if [ "$current" != "$previous_container" ] || ! ldnmp_update_readiness "$service"; then
    docker compose --project-directory "${live%/*}" -f "$live" \
      up -d --no-deps --no-build --pull never --force-recreate "$service" || return 1
    [ "$(docker inspect --type container --format '{{.Image}}' "$service")" = "$previous_image" ] || return 1
    ldnmp_update_readiness "$service" || return 1
  fi
  if [[ "$service" = php || "$service" = php74 ]] && docker inspect --type container nginx >/dev/null 2>&1; then
    docker exec nginx nginx -t && docker exec nginx nginx -s reload || return 1
  fi
  if [ "$service" = redis ]; then
    [ "$(docker exec redis redis-cli CONFIG SET maxmemory 512mb)" = OK ] &&
      [ "$(docker exec redis redis-cli CONFIG SET maxmemory-policy allkeys-lru)" = OK ] || return 1
  fi
  echo "$service 已恢复运行，Compose 保留原标签 $previous_ref。" >&2
}

ldnmp_update_switch_service() {
  local service="$1" image_id="$2" candidate="$3" project_dir="${4:-${3%/*}}" runtime="${5:-}" ioncube="${6:-n}"
  local -a compose=(docker compose --project-directory "$project_dir" -f "$candidate")
  case "$service" in
    php|php74)
      [ -s "$runtime" ] || return 1
      "${compose[@]}" up --no-start --no-deps --no-build --pull never --force-recreate "$service" &&
        [ "$(docker inspect --type container --format '{{.Image}}' "$service")" = "$image_id" ] &&
        docker cp -a - "$service:/" < "$runtime" && docker start "$service" >/dev/null &&
        ldnmp_php_update_modules "$service" "$ioncube" || return 1 ;;
    *) "${compose[@]}" up -d --no-deps --no-build --pull never --force-recreate "$service" || return 1 ;;
  esac
  [ "$(docker inspect --type container --format '{{.Image}}' "$service")" = "$image_id" ] || return 1
  ldnmp_update_readiness "$service" || return 1
  if [ "$service" = redis ]; then
    [ "$(docker exec redis redis-cli CONFIG SET maxmemory 512mb)" = OK ] &&
      [ "$(docker exec redis redis-cli CONFIG SET maxmemory-policy allkeys-lru)" = OK ] || return 1
  fi
  if [[ "$service" = php || "$service" = php74 ]] && docker inspect --type container nginx >/dev/null 2>&1; then
    docker exec nginx nginx -t && docker exec nginx nginx -s reload || return 1
  fi
}

ldnmp_update_can_skip_recreate() {
  local service="$1" image_id="$2" container_id="$3" compose_file="$4" project_dir="$5"
  local rendered name hash extra running
  rendered=$(docker compose --project-directory "$project_dir" -f "$compose_file" config --hash "$service") || return 1
  [[ "$rendered" != *$'\n'* ]] || return 1
  read -r name hash extra <<< "$rendered"
  [[ "$name" = "$service" && "$hash" =~ ^[[:xdigit:]]{64}$ && -z "$extra" ]] || return 1
  running=$(docker inspect --type container --format '{{.Id}} {{.Image}} {{index .Config.Labels "com.docker.compose.config-hash"}}' "$service") || return 1
  [ "$running" = "$container_id $image_id $hash" ] && ldnmp_update_readiness "$service"
}

ldnmp_mysql_require_new_patch() {
  python3 - "$1" "$2" <<'LDNMP_MYSQL_CHECK'
import sys, re
def ver(text):
    m = re.search(r'\bVer (\d+)\.(\d+)\.(\d+)(?![\d.])', text)
    if not m:
        sys.exit('无法识别 MySQL 版本，未切换。')
    return tuple(map(int, m.groups()))
old, new = map(ver, sys.argv[1:])
source, target = ('.'.join(map(str, v)) for v in (old, new))
if new < old:
    sys.exit(f'禁止 MySQL 降级：{source} → {target}。')
if new[:2] != old[:2] or new == old:
    sys.exit(f'自动任务仅更新 MySQL 同线新补丁：{source} → {target}。')
LDNMP_MYSQL_CHECK
}

ldnmp_mysql_upgrade_source() {
  local model="$1" container="$2" mounts
  mounts=$(docker inspect --type container --format '{{json .Mounts}}' "$container") || return 1
  python3 - "$model" "$mounts" <<'LDNMP_MYSQL_SOURCE'
import json, os, sys
s = json.load(open(sys.argv[1]))['services']['mysql']
vols, mounts = s.get('volumes', []), json.loads(sys.argv[2])
path = '/home/web/mysql'
def reject():
    sys.exit('MySQL 跨版本升级仅支持现有数据目录 /home/web/mysql 的标准可写绑定，未切换。')
if any(s.get(k) for k in ('tmpfs', 'secrets', 'configs', 'volumes_from', 'read_only')) or len(vols) != 1 or len(mounts) != 1:
    reject()
v, m = vols[0], mounts[0]
dest = '/var/lib/mysql'
if (v['type'], v['source'], v['target'], bool(v.get('read_only'))) != ('bind', path, dest, False):
    reject()
if (m['Type'], m['Source'], m['Destination'], m['RW']) != ('bind', path, dest, True):
    reject()
if os.path.realpath(path) != path or not os.path.isfile(path + '/mysql.ibd'):
    reject()
with open('/proc/self/mountinfo') as info:
    if any(line.split()[4].startswith(path + '/') for line in info):
        reject()
print(path)
LDNMP_MYSQL_SOURCE
}

ldnmp_require_probe_absent() {
  local names
  names=$(docker ps -a --format '{{.Names}}') || return 1
  if grep -Fxq -- "$1" <<< "$names"; then
    echo "已有隔离试升容器 $1，未覆盖；请先检查。" >&2
    return 1
  fi
  return 0
}

ldnmp_mysql_site_inventory() {
  local -a env_args=()
  [ "${1:-mysql}" = mysql ] || env_args=(-e MYSQL_ROOT_PASSWORD)
  timeout 30 docker exec "${env_args[@]}" "${1:-mysql}" sh -ec '
    test -n "$MYSQL_ROOT_PASSWORD"
    MYSQL_PWD="$MYSQL_ROOT_PASSWORD" exec mysql --protocol=socket -uroot --batch --skip-column-names --connect-timeout=5 -e "$1"
  ' sh "SELECT HEX(SCHEMA_NAME), '' FROM information_schema.SCHEMATA
    WHERE SCHEMA_NAME NOT IN ('mysql','sys','information_schema','performance_schema')
    UNION ALL
    SELECT HEX(TABLE_SCHEMA), HEX(TABLE_NAME) FROM information_schema.TABLES
    WHERE TABLE_TYPE='BASE TABLE' AND TABLE_SCHEMA NOT IN ('mysql','sys','information_schema','performance_schema')
    ORDER BY 1, 2;"
}

ldnmp_mysql_check_site_tables() {
  local inventory="$1" queries="$2"
  local -a env_args=()
  [ "${3:-mysql}" = mysql ] || env_args=(-e MYSQL_USER -e MYSQL_PASSWORD)
  python3 - "$inventory" > "$queries" <<'LDNMP_MYSQL_SITE_QUERIES' || return 1
import sys
def identifier(value):
    return '`' + bytes.fromhex(value).decode('utf-8').replace('`', '``') + '`'
with open(sys.argv[1], encoding='ascii') as inventory:
    for line in inventory:
        schema, table = line.rstrip('\n').split('\t')
        if table:
            print(f'SELECT * FROM {identifier(schema)}.{identifier(table)} LIMIT 1;')
LDNMP_MYSQL_SITE_QUERIES
  [ -s "$queries" ] || return 0
  timeout 120 docker exec -i "${env_args[@]}" "${3:-mysql}" sh -ec '
    test -n "$MYSQL_USER" && test "$MYSQL_USER" != root && test -n "$MYSQL_PASSWORD"
    MYSQL_PWD="$MYSQL_PASSWORD" exec mysql --protocol=tcp --host=127.0.0.1 --user="$MYSQL_USER" \
      --batch --binary-mode --skip-column-names --default-character-set=utf8mb4 --connect-timeout=5
  ' < "$queries" >/dev/null
}

ldnmp_remove_verified_backup() {
  [ -d "$1" ] && [ ! -L "$1" ] &&
    rm -rf --one-file-system -- "$1" && [ ! -e "$1" ] && [ ! -L "$1" ]
}

ldnmp_mysql_root_sql() {
  timeout 15 docker exec mysql sh -ec 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" exec mysql --protocol=socket -uroot -Nse "$1"' sh "$1"
}

ldnmp_mysql_verify_writable_cutover() {
  local baseline="$1" work="$2" flags
  flags=$(ldnmp_mysql_root_sql 'SELECT CONCAT(@@GLOBAL.read_only, CHAR(58), @@GLOBAL.super_read_only)') &&
    [ "$flags" = '0:0' ] || { echo '未确认 MySQL 已关闭 read_only 和 super_read_only。' >&2; return 1; }
  ldnmp_mysql_site_inventory > "$work/mysql-sites.writable" &&
    cmp -s -- "$baseline" "$work/mysql-sites.writable" &&
    ldnmp_mysql_check_site_tables "$baseline" "$work/mysql-sites.writable.sql" || {
      echo '恢复写入后，业务库清单或站点账号读表复查失败。' >&2; return 1;
    }
}

ldnmp_mysql_rollback_cutover() {
  local live="$1" work="$2" backup="$3" source="$4" image="$5" previous_ref
  local -a dc=(docker compose --project-directory "${live%/*}" -f "$live")
  cmp -s -- "$live" "$work/mysql-held.yml" &&
    [ -f "$backup/copy-complete" ] && [ -d "$backup/mysql" ] && [ ! -L "$source" ] || return 1
  cp -a --reflink=auto --sparse=always -- "$backup/mysql" "$backup/mysql.restore" || return 1
  previous_ref=$(docker compose --project-directory "${live%/*}" -f "$backup/docker-compose.before.yml" config --images mysql) || return 1
  [ -n "$previous_ref" ] && cmp -s -- "$live" "$work/mysql-held.yml" || return 1
  "${dc[@]}" rm --stop --force mysql || return 1
  mv -T -- "$source" "$backup/mysql.failed" &&
    mv -T -- "$backup/mysql.restore" "$source" &&
    docker image tag "$image" "$previous_ref" &&
    cp -p -- "$backup/docker-compose.before.yml" "$work/mysql-restore.publish" &&
    mv -fT -- "$work/mysql-restore.publish" "$live" || return 1
  ldnmp_update_switch_service mysql "$image" "$live" "${live%/*}" &&
    ldnmp_mysql_site_inventory > "$work/mysql-sites.rollback" &&
    cmp -s -- "$backup/site-tables.before" "$work/mysql-sites.rollback" &&
    ldnmp_mysql_check_site_tables "$backup/site-tables.before" "$work/mysql-sites.rollback.sql" &&
    ldnmp_remove_verified_backup "$backup"
}

ldnmp_update_prepared() (
  local mode="${1:-switch}" ioncube=n php74_ioncube=n
  local live=/home/web/docker-compose.yml work candidate model service tag old_version new_version changes service_ioncube nginx_mode preflight_php_tag
  local -a targets=() php_targets=() dc=(docker compose --project-directory /home/web -f "$live")
  local -A prepared_ids=() old_ids=() prepared_tags=() running_images=() php_snapshots=()
  local active_service= active_rollback= active_ready=n redis_extension_version=
  local mysql_source= mysql_backup= mysql_restart_old=n mysql_rollback_armed=n
  local attempted_service= redis_same_version=n redis_old_version redis_new_version
  local redis_backup= redis_restart_old=n redis_trial= redis_recovery_ref=
  [ "$EUID" -eq 0 ] && [ -s "$live" ] && [ ! -L "$live" ] && [ ! -L /home/web ] || return 1
  flock -n 8 || return 1 # lock inherited from main
  # Fixed private staging slot under the update lock; no accumulating backup files.
  work=/home/web/.kejilion-update.work
  [ ! -L "$work" ] || return 1
  if [ -e /home/.kejilion-mysql-upgrade-backup ] || [ -L /home/.kejilion-mysql-upgrade-backup ]; then
    echo '存在待处理的 MySQL 更新备份，未覆盖备份或工作目录。' >&2; return 1
  fi
  ldnmp_require_probe_absent kejilion-mysql-update-probe || return 1
  ldnmp_require_probe_absent kejilion-redis-update-probe || return 1
  if [ -e "$work" ]; then
    [ "$(stat -c '%u:%a:%F' -- "$work")" = '0:700:directory' ] || return 1
    rm -rf --one-file-system -- "$work" || return 1
  fi
  (umask 077; mkdir -- "$work") || return 1
  ldnmp_cleanup_update() {
    local status="$1" snapshot
    local keep_work=n
    trap '' INT TERM HUP
    if [ -n "$redis_trial" ] && ! docker rm -f "$redis_trial" >/dev/null 2>&1 &&
       ! ldnmp_require_probe_absent "$redis_trial"; then
      keep_work=y; status=1
    fi
    if [ "$redis_restart_old" = y ]; then
      if docker start "${old_ids[redis]}" >/dev/null && ldnmp_update_readiness redis; then
        echo 'Redis 未切换，原容器已恢复。' >&2
        [ "$keep_work" = y ] || ldnmp_remove_verified_backup "$redis_backup" || status=1
      else
        echo "Redis 原容器恢复未确认，保留冷备份：$redis_backup" >&2
        [ -z "${AUTO_STOP:-}" ] || : > "$AUTO_STOP"
        keep_work=y; status=1
      fi
    fi
    if [ -n "$redis_recovery_ref" ] && [ ! -e "$redis_backup" ]; then
      docker image rm "$redis_recovery_ref" >/dev/null || status=1
    fi
    if [ "$mysql_rollback_armed" = y ]; then
      if ldnmp_mysql_rollback_cutover "$live" "$work" "$mysql_backup" "$mysql_source" "${running_images[mysql]}"; then
        echo 'MySQL 切换失败，已恢复原数据库并验证业务表，已删除临时备份。' >&2
      else
        echo "MySQL 回滚未确认，保留备份 $mysql_backup 与工作目录 $work。" >&2
        [ -z "${AUTO_STOP:-}" ] || : > "$AUTO_STOP"
        keep_work=y
      fi
      status=1
    fi
    if [ "$mysql_restart_old" = y ]; then
      if docker start "${old_ids[mysql]}" >/dev/null && ldnmp_update_readiness mysql; then
        echo '未启动生产新版，已恢复原 MySQL 容器。' >&2
        if [ -n "$mysql_backup" ] && [ -d "$mysql_backup" ]; then
          ldnmp_mysql_check_site_tables "$work/mysql-sites.before" "$work/mysql-sites.recovered.sql" &&
            ldnmp_remove_verified_backup "$mysql_backup" || status=1
        fi
      else
        echo '未确认原 MySQL 恢复运行，请立即检查。' >&2
        [ -z "${AUTO_STOP:-}" ] || : > "$AUTO_STOP"
        status=1
      fi
    fi
    ldnmp_auto_cleanup_builds || status=1
    for snapshot in "${php_snapshots[@]}"; do docker image rm "$snapshot" >/dev/null 2>&1 || :; done
    if [ "$keep_work" = n ]; then
      rm -rf --one-file-system -- "$work" || status=1
    fi
    if [ "$status" != 0 ] && [ -n "$attempted_service" ]; then
      ldnmp_auto_status "$attempted_service" "更新失败（${phase:-预检}）" || :
    fi
    exit "$status"
  }
  trap 'ldnmp_cleanup_update "$?"' EXIT
  ldnmp_auto_cleanup_builds || return 1
  ldnmp_interrupt_update() {
    local status="$1"
    trap '' INT TERM HUP
    case "$active_service" in
      nginx|php|php74|redis)
        if [ "$active_ready" = y ] && cmp -s -- "$live" "$work/switch.yml"; then
          echo "$active_service 已通过运行检查，未继续更新其他服务。" >&2
        elif ldnmp_update_restore_service "$active_service" "$active_rollback" "$live" "$work" "${old_ids[$active_service]}"; then
          unset 'php_snapshots[$active_service]'
        else
          unset 'php_snapshots[$active_service]'
          echo "$active_service 中断后恢复未确认，保留恢复镜像 $active_rollback。" >&2
        fi ;;
      mysql) echo "$active_service 切换中断，未尝试自动降级；请检查容器和数据。" >&2 ;;
    esac
    exit "$status"
  }
  trap 'ldnmp_interrupt_update 130' INT
  trap 'ldnmp_interrupt_update 143' TERM
  trap 'ldnmp_interrupt_update 129' HUP
  candidate="$work/compose.yml"; model="$work/model.json"
  cp -p -- "$live" "$work/original" && cp -p -- "$live" "$candidate" || return 1
  local -a trial=(docker compose --project-directory /home/web -f "$candidate")

  local -A expected_ids=() selected_refs=() selected_manifests=() original_refs=()
  local -A transition=()
  local row ref digest config_id container_id loader change phase=预检
  while IFS=$'\t' read -r row ref digest config_id container_id loader change; do
    transition[$row]=$change
    targets+=("$row"); expected_ids[$row]=$config_id; selected_refs[$row]=$ref; selected_manifests[$row]=$digest
    case "$row" in
      php) php_targets+=(php); ioncube=$loader ;;
      php74) php_targets+=(php74); php74_ioncube=$loader ;;
    esac
    [ "$(docker inspect --type container --format '{{.Id}} {{.State.Running}}' "$row")" = "$container_id true" ] || return 1
    original_refs[$row]=$("${dc[@]}" config --images "$row") || return 1
    local original_ref=${original_refs[$row]}
    [ "${original_ref#docker.io/library/}" = "$ref" ] || {
      echo "$row 的 Compose 标签已变化，未切换。" >&2; return 1;
    }
    ldnmp_compose_set_image "$row" "docker.io/library/${ref%%:*}@$digest" "$candidate" || return 1
  done < "$AUTO_PLAN"
  ((${#targets[@]} == 1)) || { echo '组件更新计划必须恰好包含一项。' >&2; return 1; }
  if ((${#php_targets[@]})); then
    # A rollback retags the original reference. Do not retag a reference shared
    # by both PHP services, even if only one is a candidate this round.
    local php_ref php74_ref declared_services
    php_ref=$("${dc[@]}" config --images php) || return 1
    declared_services=$("${dc[@]}" config --services) || return 1
    if grep -Fxq php74 <<< "$declared_services"; then
      php74_ref=$("${dc[@]}" config --images php74) || return 1
      if [ "${php_ref#docker.io/library/}" = "${php74_ref#docker.io/library/}" ]; then
        echo 'PHP 与 php74 共用同一个镜像标签，无法独立安全回滚，未切换。' >&2; return 1
      fi
    fi
    ldnmp_prepare_php_socket_binds "$candidate" "${live%/*}" "${php_targets[@]}" || return 1
  fi
  "${trial[@]}" config --format json > "$model" || return 1
  nginx_mode=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["services"]["nginx"].get("network_mode") or "")' "$model") || return 1
  for service in "${targets[@]}"; do
    old_ids[$service]=$(docker inspect --type container --format '{{.Id}}' "$service") || return 1
    running_images[$service]=$(docker inspect --type container --format '{{.Image}}' "$service") || return 1
    # Do not silently discard manually attached networks on replacement.
    docker inspect --type container --format '{{json .NetworkSettings.Networks}}' "$service" > "$work/networks.json" || return 1
    python3 - "$model" "$work/networks.json" "$service" <<'LDNMP_NETWORK_CHECK' || return 1
import json, sys
m = json.load(open(sys.argv[1])); n = json.load(open(sys.argv[2])); name = sys.argv[3]
s = m['services'][name]
expected = {m['networks'][k]['name'] for k in (s.get('networks') or {})}
if s.get('network_mode') == 'host': expected = {'host'}
if s.get('container_name') != name or set(n) != expected:
    sys.exit(f'{name} 的容器名称或网络与 Compose 不一致；请先声明现有网络，未切换。')
if name in ('mysql','redis') and (s.get('command') or s.get('entrypoint') or
       any(v['target'] != ('/var/lib/mysql' if name == 'mysql' else '/data') for v in s.get('volumes',[]))):
    sys.exit(f'{name} 有自定义启动参数或挂载；需要单独预检，未切换。')
if name in ('php','php74'):
    runtime = ('/lib', '/usr/lib', '/usr/local/lib/php/extensions', '/usr/local/etc/php/conf.d')
    runtime += ('/usr/local/etc/php/php.ini', '/usr/local/etc/php-fpm.d/www.conf', '/usr/local/bin/install-php-extensions')
    destinations = [v['target'] for v in s.get('volumes',[])] + [v.split(':',1)[0] for v in (s.get('tmpfs') or [])]
    if s.get('command') or s.get('entrypoint') or s.get('read_only') or any(
        t.rstrip('/') == r or t.startswith(r+'/') or r.startswith(t.rstrip('/')+'/')
        for t in destinations for r in runtime
    ):
        sys.exit(f'{name} 的自定义启动参数、只读根目录或挂载与扩展成品冲突；未切换。')
LDNMP_NETWORK_CHECK
  done

  echo '正在准备候选镜像，生产容器保持运行。'
  for service in "${targets[@]}"; do
    attempted_service=$service; phase=拉取镜像
    ref=${selected_refs[$service]}
    pinned="docker.io/library/${ref%%:*}@${selected_manifests[$service]}"
    timeout 240 docker pull "$pinned" || return 1
    local pulled_id
    pulled_id=$(docker image inspect "$pinned" --format '{{.Id}}') || return 1
    if [ "$pulled_id" != "${expected_ids[$service]}" ] && [ "$pulled_id" != "${selected_manifests[$service]}" ]; then
      echo "$service 拉取后的镜像 ID 与已校验的配置和平台清单均不匹配，未切换。" >&2; return 1
    fi
    expected_ids[$service]=$pulled_id
  done
  "${trial[@]}" config --format json > "$model" || return 1
  for service in "${targets[@]}"; do
    tag=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["services"][sys.argv[2]]["image"])' "$model" "$service") || return 1
    attempted_service=$service; phase=镜像预检
    prepared_ids[$service]=$(docker image inspect "$tag" --format '{{.Id}}') || return 1
    [ "${prepared_ids[$service]}" = "${expected_ids[$service]}" ] || {
      echo "$service 的候选镜像已变化，未切换。" >&2; return 1;
    }
    case "$service" in
      mysql)
        old_version=$(docker exec mysql mysqld --version) || return 1
        new_version=$(docker run --rm --pull never --network none --entrypoint mysqld "${prepared_ids[$service]}" --version) || return 1
        ldnmp_mysql_require_new_patch "$old_version" "$new_version" || return 1
        mysql_source=$(ldnmp_mysql_upgrade_source "$model" "${old_ids[mysql]}") || return 1
        printf 'MySQL 同线更新预检：%s → %s；目标标签 %s。\n' "$old_version" "$new_version" "$tag"
        docker run --rm --pull never --network none --entrypoint mysqld "${prepared_ids[$service]}" --validate-config || return 1 ;;
      redis)
        redis_old_version=$(docker exec redis redis-server --version) || return 1
        redis_new_version=$(docker run --rm --network none --pull never --entrypoint redis-server "${prepared_ids[$service]}" --version) || return 1
        redis_same_version=$(ldnmp_redis_compare "$redis_old_version" "$redis_new_version") || return 1
        docker run --rm --pull never --network none --entrypoint sh "$tag" -ec '
          redis-server --port 0 --unixsocket /tmp/kejilion-redis.sock --save "" --appendonly no --daemonize yes
          for i in 1 2 3 4 5; do
            if [ "$(redis-cli -s /tmp/kejilion-redis.sock PING)" = PONG ]; then
              [ "$(redis-cli -s /tmp/kejilion-redis.sock CONFIG SET maxmemory 512mb)" = OK ] &&
              [ "$(redis-cli -s /tmp/kejilion-redis.sock CONFIG SET maxmemory-policy allkeys-lru)" = OK ]
              exit $?
            fi
            sleep 1
          done
          exit 1
        ' || return 1 ;;
      php|php74)
        service_ioncube="$ioncube"
        [ "$service" != php74 ] || service_ioncube="$php74_ioncube"
        if [ -z "$redis_extension_version" ]; then
          redis_extension_version=$(ldnmp_latest_redis_extension_version) || { echo '无法获取 Redis 扩展最新正式版，未切换容器。' >&2; return 1; }
        fi
        phase=扩展编译或验证
        preflight_php_tag=$(ldnmp_stage_php_image "$service" "$tag" "$service_ioncube" "$work" "${prepared_ids[$service]}" "$redis_extension_version") || return 1
        phase=运行成品预检
        ldnmp_stage_php_runtime "$service" "${prepared_ids[$service]}" "$preflight_php_tag" "$service_ioncube" "$work" "${live%/*}" "$nginx_mode" "${old_ids[$service]}" || return 1 ;;
    esac
    prepared_tags[$service]="$tag"
  done
  attempted_service=${targets[0]}; phase=切换前复核
  # The staged manifest contains credentials. Keep it inside the private workspace.
  "${trial[@]}" config --format json > "$model" || return 1
  if [[ " ${targets[*]} " == *' nginx '* || " ${targets[*]} " == *' php '* || " ${targets[*]} " == *' php74 '* ]]; then
    ldnmp_update_check_nginx "$model" "$work" || return 1
  fi
  for service in "${targets[@]}"; do
    [ "$(docker inspect --type container --format '{{.Id}}' "$service")" = "${old_ids[$service]}" ] || return 1
    tag=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["services"][sys.argv[2]]["image"])' "$model" "$service") || return 1
    [ "$(docker image inspect "$tag" --format '{{.Id}}')" = "${prepared_ids[$service]}" ] || return 1
  done
  cmp -s -- "$live" "$work/original" || { echo '预检期间 Compose 被修改，未切换。'; return 1; }
  if [ "$mode" = preflight ]; then
    echo '预检通过；未切换任何生产容器。'
    return 0
  fi
  [ "$SECONDS" -lt "$AUTO_DEADLINE" ] || { echo "预检超出维护窗口，未切换。" >&2; return 1; }
  printf '%s 预检通过，开始切换。\n' "${targets[0]}"
  for service in "${targets[@]}"; do
    [ "$SECONDS" -lt "$AUTO_DEADLINE" ] || { echo "维护窗口已过，停止后续切换。" >&2; return 1; }
    attempted_service="$service"; phase=切换或验收
    if ! cmp -s -- "$live" "$work/original"; then
      echo '切换期间 Compose 被其他操作修改，停止后续更新。' >&2
      return 1
    fi
    cp -p -- "$live" "$work/switch.yml" || return 1
    case "$service" in php|php74) ldnmp_prepare_php_socket_binds "$work/switch.yml" "${live%/*}" "$service" || return 1 ;; esac
    if [ ! -e "$work/$service.runtime.tar" ] && ldnmp_update_can_skip_recreate "$service" "${prepared_ids[$service]}" "${old_ids[$service]}" "$work/switch.yml" /home/web; then
      echo "$service 镜像和配置未变，运行正常，跳过重建。"
      ldnmp_auto_status "$service" "无补丁" || return 1
      attempted_service=
      continue
    fi
    local rollback_image="${running_images[$service]}"
    if [[ "$service" = php || "$service" = php74 ]]; then
      # Old installs may have compiled extensions only in the writable layer.
      changes=$(docker diff "${old_ids[$service]}") || return 1
      if [ -n "$changes" ]; then
        php_snapshots[$service]=$(docker commit --pause=false "${old_ids[$service]}") || return 1
        rollback_image="${php_snapshots[$service]}"
      fi
    fi
    cmp -s -- "$live" "$work/original" || return 1
    [ "$(docker inspect --type container --format '{{.Id}}' "$service")" = "${old_ids[$service]}" ] &&
      [ "$(docker image inspect "${prepared_tags[$service]}" --format '{{.Id}}')" = "${prepared_ids[$service]}" ] || {
        echo "$service 的容器或镜像在切换前发生变化，停止后续更新。" >&2; return 1;
      }
    cp -p -- "$live" "$work/before-service.yml" &&
      cmp -s -- "$live" "$work/original" || return 1
    service_ioncube="$ioncube"
    [ "$service" != php74 ] || service_ioncube="$php74_ioncube"
    if [ "$service" = mysql ]; then
      local stop_state mysql_events mysql_ro mysql_sro source_dev backup_dev
      source_dev=$(stat -c %d -- "$mysql_source") && backup_dev=$(stat -c %d -- /home) &&
        [ "$source_dev" = "$backup_dev" ] && ! mountpoint -q -- "$mysql_source" || {
          echo 'MySQL 数据目录与固定回滚目录不在同一文件系统，或数据目录本身是挂载点；未停库。' >&2; return 1;
        }
      echo '将暂停数据库服务并备份，更新同版本线补丁；正式验证前禁止业务写入。'
      cmp -s -- "$live" "$work/original" && [ "$(docker inspect --type container --format '{{.Id}}' mysql)" = "${old_ids[mysql]}" ] || return 1
      ldnmp_update_readiness mysql || return 1
      read -r mysql_ro mysql_sro mysql_events <<< "$(ldnmp_mysql_root_sql 'SELECT @@global.read_only, @@global.super_read_only, @@global.event_scheduler')"
      [[ "$mysql_ro $mysql_sro" = '0 0' && "$mysql_events" =~ ^(ON|OFF|DISABLED)$ ]] || { echo '检测到非标准 MySQL 只读或事件配置，未切换。' >&2; return 1; }
      ldnmp_mysql_site_inventory > "$work/mysql-sites.before" &&
        ldnmp_mysql_check_site_tables "$work/mysql-sites.before" "$work/mysql-sites.sql" || {
          echo '升级前无法用站点数据库账号读取现有业务表，未停止 MySQL。若有使用独立账号的库，请先核对。' >&2; return 1;
        }
      ldnmp_auto_backup_space "$mysql_source" /home || return 1
      mysql_backup=/home/.kejilion-mysql-upgrade-backup
      (umask 077; mkdir -- "$mysql_backup") || { echo "固定备份目录 $mysql_backup 无法创建；若有上次备份，请先核对，未覆盖。" >&2; return 1; }
      cp -p -- "$live" "$mysql_backup/docker-compose.before.yml" &&
        cp -- "$work/mysql-sites.before" "$mysql_backup/site-tables.before" &&
        printf '%s\n' "${running_images[mysql]}" > "$mysql_backup/image.before" || return 1
      mysql_restart_old=y
      docker stop -t 120 "${old_ids[mysql]}" >/dev/null || return 1
      stop_state=$(docker inspect --type container --format '{{.State.Status}} {{.State.ExitCode}}' "${old_ids[mysql]}") || return 1
      [ "$stop_state" = 'exited 0' ] || { echo 'MySQL 未正常关闭，取消跨版本升级。' >&2; return 1; }
      cp -a --reflink=auto --sparse=always -- "$mysql_source" "$mysql_backup/mysql" &&
        touch "$mysql_backup/copy-complete" || { echo "冷备份不完整：$mysql_backup" >&2; return 1; }
      echo "已保留升级前冷备份：$mysql_backup"
      cmp -s -- "$live" "$work/original" &&
        [ "$(docker inspect --type container --format '{{.Id}} {{.State.Status}}' mysql)" = "${old_ids[mysql]} exited" ] &&
        [ "$(docker image inspect "${prepared_tags[mysql]}" --format '{{.Id}}')" = "${prepared_ids[mysql]}" ] || return 1
      # Use a persistent read-only manifest until all checks pass, including across daemon restart.
      cp -p -- "$work/switch.yml" "$work/mysql-held-base.yml" &&
        ldnmp_compose_set_image mysql "${prepared_tags[mysql]}" "$work/mysql-held-base.yml" || return 1
      printf 'services:\n  mysql:\n    command: ["--super-read-only=ON", "--event-scheduler=OFF"]\n' > "$work/mysql-hold.override.yml" || return 1
      local -a mysql_held=(docker compose --project-directory "${live%/*}" -f "$work/mysql-held-base.yml" -f "$work/mysql-hold.override.yml")
      (umask 077; "${mysql_held[@]}" config --no-interpolate > "$work/mysql-held.yml") &&
        docker compose --project-directory "${live%/*}" -f "$work/mysql-held.yml" config -q &&
        cmp -s -- "$live" "$work/original" && cp -p -- "$work/mysql-held.yml" "$work/mysql-held.publish" || return 1
      trap '' INT TERM HUP
      mv -fT -- "$work/mysql-held.publish" "$live" || return 1
      mysql_restart_old=n
      mysql_rollback_armed=y
      active_service=mysql
      trap 'ldnmp_interrupt_update 130' INT
      trap 'ldnmp_interrupt_update 143' TERM
      trap 'ldnmp_interrupt_update 129' HUP
      if ! "${dc[@]}" up -d --no-deps --no-build --pull never --force-recreate mysql ||
         ! ldnmp_update_readiness mysql ||
         [ "$(docker inspect --type container --format '{{.Image}}' mysql)" != "${prepared_ids[mysql]}" ] ||
         [ "$(ldnmp_mysql_root_sql 'SELECT @@global.super_read_only')" != 1 ]; then
        echo 'MySQL 切换或只读验证失败，尝试回滚。' >&2
        return 1
      fi
      if ! ldnmp_mysql_site_inventory > "$work/mysql-sites.after" ||
         ! cmp -s -- "$work/mysql-sites.before" "$work/mysql-sites.after" ||
         ! ldnmp_mysql_check_site_tables "$work/mysql-sites.before" "$work/mysql-sites.sql"; then
        echo 'MySQL 业务库清单或站点账号读表验证未通过，尝试回滚。' >&2
        return 1
      fi
      cmp -s -- "$live" "$work/mysql-held.yml" && cp -p -- "$work/switch.yml" "$work/publish.yml" || return 1
      # Point ordinary Compose invocations at the new engine before permitting writes.
      # After the commit point never restore a historical data copy automatically.
      trap '' INT TERM HUP
      docker image tag "${prepared_ids[mysql]}" "${original_refs[mysql]}" || return 1
      mv -fT -- "$work/publish.yml" "$live" || return 1
      mysql_rollback_armed=n
      cp -p -- "$live" "$work/original" || return 1
      trap 'ldnmp_interrupt_update 130' INT
      trap 'ldnmp_interrupt_update 143' TERM
      trap 'ldnmp_interrupt_update 129' HUP
      if ! ldnmp_update_switch_service mysql "${prepared_ids[mysql]}" "$live" "${live%/*}"; then
        echo "MySQL 已通过只读验证，但恢复写入未确认；保留备份 $mysql_backup，不自动覆盖可能已有的新写入。" >&2
        return 1
      fi
      if ! ldnmp_mysql_verify_writable_cutover "$work/mysql-sites.before" "$work"; then
        echo "MySQL 已尝试恢复写入，但最终验证未通过；保留备份 $mysql_backup，不自动覆盖可能已有的新写入。" >&2
        return 1
      fi
      active_service=
      ldnmp_auto_status mysql "已更新 ${transition[mysql]}" || return 1
      attempted_service=
      ldnmp_remove_verified_backup "$mysql_backup" || { echo "MySQL 已升级，但临时备份清理失败：$mysql_backup" >&2; return 1; }
      echo 'MySQL 已升级，已确认恢复可写且站点账号能读表，已删除升级前临时备份。'
      continue
    fi
    if [ "$service" = redis ] && [ "$redis_same_version" != y ]; then
      phase='冷备份或隔离试升'
      ldnmp_redis_validate_mount "$model" "${old_ids[redis]}" || return 1
      ldnmp_auto_backup_space /home/web/redis /home || return 1
      (umask 077; mkdir /home/.kejilion-redis-upgrade-backup) || { echo '已有 Redis 冷备份或无法创建，未停 Redis。' >&2; return 1; }
      redis_backup=/home/.kejilion-redis-upgrade-backup
      redis_recovery_ref="kejilion-auto-recovery/redis:${rollback_image#sha256:}"
      docker image tag "$rollback_image" "$redis_recovery_ref" || return 1
      cp -p -- "$live" "$redis_backup/docker-compose.before.yml" &&
        printf '%s\n' "$rollback_image" > "$redis_backup/image.before" &&
        printf '%s\n' "$redis_recovery_ref" > "$redis_backup/recovery-reference" || return 1
      redis_restart_old=y
      [ "$(timeout 30 docker exec redis redis-cli SAVE)" = OK ] &&
        docker stop -t 30 "${old_ids[redis]}" >/dev/null &&
        [ "$(docker inspect --format '{{.State.Status}} {{.State.ExitCode}}' "${old_ids[redis]}")" = 'exited 0' ] || return 1
      cp -a --reflink=auto --sparse=always -- /home/web/redis "$redis_backup/data" &&
        touch "$redis_backup/copy-complete" &&
        cp -a --reflink=auto --sparse=always -- "$redis_backup/data" "$work/redis-trial-data" || return 1
      redis_trial=kejilion-redis-update-probe
      ldnmp_redis_test_copy "$redis_trial" "${prepared_ids[redis]}" "$work/redis-trial-data" || return 1
      docker rm -f "$redis_trial" >/dev/null || return 1
      redis_trial=
      rm -rf --one-file-system -- "$work/redis-trial-data" || return 1
      cmp -s -- "$live" "$work/original" &&
        [ "$(docker inspect --format '{{.Id}} {{.State.Status}}' redis)" = "${old_ids[redis]} exited" ] &&
        [ "$(docker image inspect "${prepared_tags[redis]}" --format '{{.Id}}')" = "${prepared_ids[redis]}" ] || return 1
      [ "$SECONDS" -lt "$AUTO_DEADLINE" ] || return 1
    fi
    active_service="$service" active_rollback="$rollback_image" active_ready=n
    trap '' INT TERM HUP
    if ! docker image tag "${prepared_ids[$service]}" "${original_refs[$service]}"; then
      echo "$service 镜像标签切换失败，未启动新版。" >&2
      return 1
    fi
    if [ "$service" = redis ] && [ "$redis_same_version" != y ]; then
      redis_restart_old=n
      phase='正式切换或验收'
    fi
    trap 'ldnmp_interrupt_update 130' INT
    trap 'ldnmp_interrupt_update 143' TERM
    trap 'ldnmp_interrupt_update 129' HUP
    if ! { ldnmp_update_switch_service "$service" "${prepared_ids[$service]}" "$work/switch.yml" "${live%/*}" "$work/$service.runtime.tar" "$service_ioncube" &&
      { [[ "$service" != nginx && "$service" != php && "$service" != php74 ]] || [ -z "$AUTO_PROBE_URL" ] ||
        curl --noproxy '*' -fsS --max-time 8 -o /dev/null -- "$AUTO_PROBE_URL"; }; }; then
      case "$service" in
        nginx|php|php74|redis)
          trap '' INT TERM HUP
          if ldnmp_update_restore_service "$service" "$rollback_image" "$live" "$work" "${old_ids[$service]}"; then
            phase='切换或验收，已回滚'
            if [ "$(docker inspect --type container --format '{{.Image}}' "$service")" = "$rollback_image" ]; then
              unset 'php_snapshots[$service]'
            fi
          else
            phase='切换或验收，回滚未确认'
            unset 'php_snapshots[$service]'
            echo "$service 自动恢复未确认，保留恢复镜像 $rollback_image，请检查容器日志。" >&2
            [ -z "${AUTO_STOP:-}" ] || : > "$AUTO_STOP"
          fi ;;
        *) echo "$service 切换失败：未写入新标签，不自动降级或覆盖数据；检查容器和数据后再重建。" >&2 ;;
      esac
      echo "$service 更新未完成。" >&2
      return 1
    fi
    active_ready=y
    cmp -s -- "$live" "$work/original" || { echo "$service 已切换，但 Compose 被其他操作修改，未覆盖配置。" >&2; return 1; }
    if ! cmp -s -- "$work/switch.yml" "$live"; then
      if ! { cp -p -- "$work/switch.yml" "$work/publish.yml" && mv -fT -- "$work/publish.yml" "$live"; }; then
        [ -z "${AUTO_STOP:-}" ] || : > "$AUTO_STOP"
        echo "$service 已启动，但配置保存失败，停止后续更新。" >&2; return 1
      fi
    fi
    active_service=
    ldnmp_auto_status "$service" "已更新 ${transition[$service]}" || return 1
    attempted_service=
    if [ "$service" = redis ] && [ -n "$redis_backup" ]; then
      ldnmp_remove_verified_backup "$redis_backup" || { echo "Redis 已更新，冷备份清理失败：$redis_backup" >&2; return 1; }
    fi
  done
  echo '更新完成，目标容器已通过运行检查。'
)

ldnmp_auto_apply_components() {
  local plan="$1" one="$2" component row rc=0 result before compose_before="${2}.compose"
  local AUTO_PLAN="$one" AUTO_STOP="${one}.stop"
  while IFS= read -r row; do
    component=${row%%$'\t'*}
    if (( SECONDS >= AUTO_DEADLINE )); then echo '维护窗口已过，不再开始切换后续组件。' >&2; return 1; fi
    if [ -e /home/.kejilion-mysql-upgrade-backup ] || [ -L /home/.kejilion-mysql-upgrade-backup ] ||
       [ -e /home/.kejilion-redis-upgrade-backup ] || [ -L /home/.kejilion-redis-upgrade-backup ]; then
      echo '存在未处理的 MySQL 或 Redis 恢复备份，停止后续更新。' >&2; return 1
    fi
    printf '%s\n' "$row" > "$one" || return 1
    cp -- /home/web/docker-compose.yml "$compose_before" || return 1
    before=0
    [ -z "${AUTO_STATUS:-}" ] || before=$(wc -l < "$AUTO_STATUS") || return 1
    if ldnmp_update_prepared switch </dev/null; then
      continue
    else
      result=$?
    fi
    rc=1
    if [ -n "${AUTO_STATUS:-}" ] && [ "$(wc -l < "$AUTO_STATUS")" = "$before" ]; then
      ldnmp_auto_status "$component" '更新失败（预检或切换）' || return 1
    fi
    if [ "$result" -ge 128 ] || [ -e "$AUTO_STOP" ] || ! cmp -s -- "$compose_before" /home/web/docker-compose.yml; then
      echo '任务中断或恢复未确认，停止后续切换。' >&2; return "$result"
    fi
    printf '%s 更新未完成；继续检查并处理下一独立组件。\n' "$component" >&2
  done < "$plan"
  return "$rc"
}

main() (
  local action=${1:---check} clock AUTO_EXECUTE=no AUTO_DEADLINE=0 AUTO_PLAN schedule=${LDNMP_SCHEDULE:-}
  [[ $# -le 1 && "$action" =~ ^--(check|apply|apply-anytime)$ ]] || { echo 'Usage: LDNMP-ScheduledUpgrade.sh [--check|--apply|--apply-anytime]' >&2; return 2; }
  [ -f /home/web/docker-compose.yml ] || { echo '未安装 LDNMP，跳过。'; return 0; }
  [ "$EUID" = 0 ] && [ ! -L /home/web ] && [ ! -L /home/web/docker-compose.yml ] || return 1
  if [ "$action" = --apply ]; then
    [[ "$schedule" =~ ^([01][0-9]|2[0-3]):[0-5][0-9]$ ]] || { echo '请由定时任务传入北京时间 LDNMP_SCHEDULE=HH:MM，未执行更新。' >&2; return 1; }
    clock=$(TZ=Asia/Shanghai date +%H:%M:%S) || return 1
    local h m sec sh sm elapsed
    IFS=: read -r h m sec <<< "$clock"
    IFS=: read -r sh sm <<< "$schedule"
    elapsed=$(((86400 + (10#$h - 10#$sh)*3600 + (10#$m - 10#$sm)*60 + 10#$sec) % 86400))
    ((elapsed < 1800)) || { echo "不在北京时间 $schedule 起的 30 分钟维护窗口，跳过。"; return 0; }
    AUTO_DEADLINE=$((SECONDS + 1800 - elapsed))
    AUTO_EXECUTE=yes
  elif [ "$action" = --apply-anytime ]; then
    AUTO_DEADLINE=$((SECONDS + 1800)); AUTO_EXECUTE=yes
  fi
  exec 8>/run/kejilion-ldnmp-update.lock || return 1
  flock -n 8 || { echo '其他 LDNMP 操作运行中，跳过。'; return 0; }
  local plan_dir AUTO_PROBE_URL=${LDNMP_PROBE_URL:-}
  if [ -n "$AUTO_PROBE_URL" ] && [[ ! "$AUTO_PROBE_URL" =~ ^http://(127\.0\.0\.1|localhost)(:[0-9]+)?/ ]]; then
    echo 'LDNMP_PROBE_URL 只接受本机 HTTP 地址。' >&2; return 1
  fi
  plan_dir=$(mktemp -d /run/ldnmp-auto-plan.XXXXXXXX) || return 1
  trap 'rm -rf -- "$plan_dir"' EXIT
  AUTO_PLAN=$plan_dir/targets
  cp -p /home/web/docker-compose.yml "$plan_dir/original" || return 1
  python3 - "$AUTO_PLAN" <<'LDNMP_AUTO_PLAN'
import concurrent.futures, json, os as environ, pathlib, re, subprocess, sys, urllib.parse, urllib.request
from hashlib import sha256

def run(*argv):
    return subprocess.check_output(argv, timeout=15)
def obj(*argv):
    return json.loads(run(*argv))
def api(url, headers=None):
    req=urllib.request.Request(url,headers=headers or {})
    with urllib.request.urlopen(req,timeout=10) as r:
        return r.read(8*1024*1024+1)
def verified(data,digest):
    if digest!='sha256:'+sha256(data).hexdigest(): raise ValueError('registry digest mismatch')
    return json.loads(data)
def version(text):
    m=re.search(r'(?<![\d.])(\d+)\.(\d+)\.(\d+)(?![\d.])',text)
    if not m: raise ValueError('unknown version')
    return tuple(map(int,m.groups()))
def remote(repo,tag):
    scope=urllib.parse.urlencode({'service':'registry.docker.io','scope':f'repository:library/{repo}:pull'})
    token=json.loads(api('https://auth.docker.io/token?'+scope))['token']
    headers={'Authorization':'Bearer '+token,'Accept':'application/vnd.oci.image.index.v1+json, application/vnd.docker.distribution.manifest.list.v2+json, application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json'}
    base=f'https://registry-1.docker.io/v2/library/{repo}'
    data=api(f'{base}/manifests/{tag}',headers); index=json.loads(data)
    if 'manifests' in index:
        entries=[m['digest'] for m in index['manifests'] if m.get('platform',{}).get('os')==os and m.get('platform',{}).get('architecture')==arch and m.get('platform',{}).get('variant','') in variants]
        if len(entries)!=1: raise ValueError('ambiguous or unavailable platform')
        manifest=entries[0]; index=verified(api(f'{base}/manifests/{manifest}',headers),manifest)
    else: manifest='sha256:'+sha256(data).hexdigest()
    config=index['config']['digest']; cfg=verified(api(f'{base}/blobs/{config}',headers),config)
    if cfg.get('os')!=os or cfg.get('architecture')!=arch: raise ValueError('image platform mismatch')
    return manifest,config,dict(x.split('=',1) for x in cfg['config'].get('Env',[]) if '=' in x)

def status(service, text):
    if path := environ.environ.get('AUTO_STATUS'):
        with open(path,'a') as f: print(service,text,sep='\t',file=f)
def dotted(v): return 'v'+'.'.join(map(str,v))

root='/home/web'; compose=root+'/docker-compose.yml'
if any(pathlib.Path(root,x).exists() for x in ('.kejilion-install-socket','.kejilion-install-nginx','.kejilion-install-expand')):
    print('安装或补装尚未完成，跳过。'); sys.exit(0)
model=obj('docker','compose','--project-directory',root,'-f',compose,'config','--format','json')
all_services=model['services']; supported={'nginx','redis','mysql','php','php74'}
if set(all_services)=={'nginx'}: keys=['nginx']
elif {'nginx','redis','mysql','php'}<=set(all_services) and not (set(all_services)-supported): keys=[x for x in ('mysql','redis','php','php74','nginx') if x in all_services]
else: print('不完整或自定义 LDNMP 拓扑，跳过。'); sys.exit(0)
for n in supported-set(all_services): status(n,'未安装')
os,machine=run('docker','info','--format','{{.OSType}} {{.Architecture}}').decode().split()
arch={'x86_64':'amd64','amd64':'amd64','aarch64':'arm64','arm64':'arm64'}.get(machine)
if os!='linux' or not arch: sys.exit('未支持的 Docker 平台')
variants={'','v8'} if arch=='arm64' else {''}

def choose(service):
    s=all_services[service]
    ids=run('docker','compose','--project-directory',root,'-f',compose,'ps','-a','-q','--no-trunc',service).decode().split()
    if len(ids)!=1: return None, '未找到唯一已部署容器，跳过'
    c=obj('docker','inspect','--type','container',ids[0])[0]; labels=c['Config']['Labels']
    if (c['Id']!=ids[0] or c['Name']!='/'+service or s.get('container_name')!=service
        or not model.get('name') or labels.get('com.docker.compose.project')!=model['name']
        or labels.get('com.docker.compose.project.working_dir')!=root or labels.get('com.docker.compose.service')!=service):
        raise ValueError(f'{service}: 容器不属于受管 Compose')
    if not c['State']['Running']: return None,'已停用，不自动启动'
    expected={model['networks'][k]['name'] for k in (s.get('networks') or {})} if s.get('network_mode')!='host' else {'host'}
    if set(c['NetworkSettings']['Networks'])!=expected: raise ValueError(f'{service}: 容器网络已偏离配置')
    ref=s.get('image','').removeprefix('docker.io/library/'); loader='n'; repo='php' if service.startswith('php') else service
    if ref.startswith('kejilion-rollback/'):
        prefix=f'kejilion-rollback/{service}:'
        if not ref.startswith(prefix): raise ValueError(f'{service}: 回滚标签属于其他组件')
        suffix=ref.removeprefix(prefix)
        identity=obj('docker','image','inspect',ref)[0]['Id']
        if identity!=c['Image'] or not suffix.endswith(identity.removeprefix('sha256:')):
            raise ValueError(f'{service}: 回滚镜像与运行容器不一致')
        return None,'使用历史回滚标签，恢复官方标签后再自动更新'
    if not ref.startswith(repo+':'): raise ValueError(f'{service}: 非官方受管镜像 {ref}')
    tag=ref.split(':',1)[1]
    current=None
    if repo=='php':
        if not re.fullmatch(r'\d+\.\d+-fpm-alpine',tag): raise ValueError(f'{service}: 不支持的 PHP 版本线标签')
        raw,loader=run('docker','exec',service,'php','-r','echo PHP_VERSION," ",(function_exists("ioncube_loader_version")?"y":"n");').decode().split()
        current=version(raw); line=tuple(map(int,tag.split('-')[0].split('.')))
    elif repo=='mysql':
        if not re.fullmatch(r'\d+\.\d+',tag): raise ValueError('MySQL 自动更新只接受显式版本线')
        current=version(run('docker','exec',service,'mysqld','--version').decode()); line=tuple(map(int,tag.split('.')))
    elif tag!='alpine': raise ValueError(f'{service}: 自动更新只支持官方 alpine 标签')
    manifest,config,env=remote(repo,tag)
    if current is not None:
        value=env['PHP_VERSION' if repo=='php' else 'MYSQL_VERSION']
        if repo=='mysql':
            m=re.fullmatch(r'(\d+\.\d+\.\d+)(?:\.\d+)?(?:-[A-Za-z0-9._+~-]+)?',value)
            if not m: raise ValueError('unknown MySQL package version')
            value=m[1]
        candidate=version(value)
        if current[:2]!=line or candidate[:2]!=line or candidate<current: raise ValueError(f'{service}: 拒绝跨线、降级或版本不明的自动更新')
        if repo=='php' and candidate==current: return None,'无补丁'
        if repo=='mysql' and candidate==current: return None,'无补丁（同版本镜像变更不自动停库）'
    if c['Image'] in (config,manifest): return None,'无补丁'
    if current is None:
        try:
            old=version(run('docker','exec',service,'sh','-ec','nginx -v 2>&1' if repo=='nginx' else 'redis-server --version').decode()); new=version(env['NGINX_VERSION' if repo=='nginx' else 'REDIS_VERSION'])
        except (ValueError,KeyError,subprocess.SubprocessError): old=new=None
        if repo=='redis' and (old is None or new is None or new<old): return None,'目标是降级或版本未知，留给手动处理'
    else: old,new=current,candidate
    transition=(f'{dotted(old)} → {dotted(new)}' if old and new and old!=new else (f'{dotted(new)}（镜像变更）' if new else '镜像变更'))
    if repo=='php': transition+='；ionCube '+('已启用，保留' if loader=='y' else '未安装，保持不安装')
    return (service,ref,manifest,config,c['Id'],loader,transition), '候选 '+transition
def plan_one(service):
    try: return choose(service)
    except Exception as e:
        status(service,'更新失败（远程检查）'); raise ValueError(f'{service}: {e}') from e
try:
    with concurrent.futures.ThreadPoolExecutor(max_workers=5) as pool:
        tasks={n:pool.submit(plan_one,n) for n in keys}; rows=[]; errors=[]
        for n,job in tasks.items():
            try:
                row,message=job.result(); status(n,message); rows.append((n,row,message))
            except Exception as e: errors.append(str(e))
        for error in errors: print(f'组件检查失败：{error}',file=sys.stderr)
except Exception as e:
    sys.exit(f'预检未完成，整批不切换：{e}')
with open(sys.argv[1],'w') as out:
    for n,row,message in rows:
        print(f'{n}：{message}'+('（不拉取、不编译）' if n.startswith('php') and not row and message=='无补丁' else ''))
        if row: print(*row,sep='\t',file=out)
if errors: sys.exit(3)
LDNMP_AUTO_PLAN
  local plan_rc=$? update_rc=0
  [ "$plan_rc" = 0 ] || [ "$plan_rc" = 3 ] || return 1
  [ -s "$AUTO_PLAN" ] || { [ "$plan_rc" = 0 ]; return; }
  [ "$AUTO_EXECUTE" = yes ] || { echo '仅检查元数据，未拉取、编译或切换。'; [ "$plan_rc" = 0 ]; return; }
  cmp -s /home/web/docker-compose.yml "$plan_dir/original" || { echo 'Compose 已变化，未切换。' >&2; return 1; }
  ldnmp_auto_docker_space || return 1
  ldnmp_auto_apply_components "$AUTO_PLAN" "$plan_dir/component" || update_rc=$?
  [ "$update_rc" = 0 ] || return "$update_rc"
  [ "$plan_rc" = 0 ]
)
if [ "${1:-}" = --schedule-api ]; then
  echo 'ldnmp-schedule-v1'
elif [[ ${1:-} = --apply || ${1:-} = --apply-anytime ]] && [ -f /home/web/docker-compose.yml ]; then
  ldnmp_auto_run_logged "$@"
else
  main "$@"
fi
