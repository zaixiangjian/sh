#!/usr/bin/env bash
# RustFS 单机 Docker 管理；不会操作现有 MinIO。
set -o pipefail
APP_DIR=/home/docker/rustfs
NAME=rustfs
IMAGE=rustfs/rustfs:latest

pause() { read -r -p "按回车继续..." _; }
require_docker() {
    command -v docker >/dev/null && docker info >/dev/null 2>&1 && docker compose version >/dev/null 2>&1 || {
        echo "缺少可用的 Docker / Docker Compose，请先安装并启动。"; return 1;
    }
}
installed() { [ -f "$APP_DIR/compose.yaml" ] && [ -f "$APP_DIR/runtime.env" ]; }
confirm() {
    local answer
    IFS= read -r -p "确认请输入小写 yes：" answer || return 1
    [ "$answer" = yes ]
}
compose() { docker compose -p rustfs -f "$APP_DIR/compose.yaml" "$@"; }
healthy() {
    local i
    for i in {1..60}; do
        if [ "$(docker inspect -f '{{.State.Running}}' "$NAME" 2>/dev/null)" != true ]; then
            sleep 1; continue
        fi
        if docker exec "$NAME" sh -c 'curl -fsS http://127.0.0.1:9000/health >/dev/null && curl -fsS http://127.0.0.1:9001/rustfs/console/health >/dev/null' 2>/dev/null; then return 0; fi
        sleep 1
    done
    echo "健康检查未通过，请选择日志查看；不等同于安装成功。"
    return 1
}
addresses() {
    local api console
    api=$(docker port "$NAME" 9000/tcp 2>/dev/null)
    console=$(docker port "$NAME" 9001/tcp 2>/dev/null)
    echo "S3 API：http://$api"
    echo "管理控制台：http://$console/rustfs/console/"
    echo "若绑定 0.0.0.0，请将地址中的 0.0.0.0 换成服务器 IP。"
    echo "若绑定 127.0.0.1，需本机访问、SSH 隧道或反向代理。"
    echo "凭证保存在：$APP_DIR/runtime.env（仅 root 可读）"
}
port_input() {
    local label="$1" default="$2" destination="$3" value
    IFS= read -r -p "$label（回车 $default）：" value >&2 || return 1
    value=${value:-$default}
    [[ "$value" =~ ^[0-9]{1,5}$ ]] && ((10#$value >= 1 && 10#$value <= 65535)) || { echo "端口无效" >&2; return 1; }
    python3 - "$value" <<'PY'
import socket,sys
s=socket.socket()
try: s.bind(('0.0.0.0',int(sys.argv[1])))
except OSError: sys.exit('端口已占用，取消安装')
finally: s.close()
PY
    [ $? -eq 0 ] || return 1
    printf -v "$destination" '%s' "$value"
}
bind_input() {
    local value
    printf '%s' '请输入地址（回车默认 127.0.0.1；可输入0.0.0.0允许公网IP加端口访问）：' >&2
    IFS= read -r value || { echo '已取消，未修改绑定。' >&2; return 1; }
    case "$value" in
        ''|127.0.0.1) printf -v "$1" '%s' 127.0.0.1 ;;
        0.0.0.0)
            echo '注意：S3 API 和管理控制台将监听所有 IPv4 网卡，请检查防火墙和访问控制。' >&2
            printf -v "$1" '%s' 0.0.0.0 ;;
        *) echo '地址无效，只允许 127.0.0.1 或 0.0.0.0；未修改绑定。' >&2; return 1 ;;
    esac
}
verify_bind() {
    local bind="$1" target mapping
    for target in 9000 9001; do
        if ! mapping=$(docker port "$NAME" "$target/tcp") ||
            [[ ! "$mapping" =~ ^([0-9.]+):[0-9]+$ ]] || [ "${BASH_REMATCH[1]}" != "$bind" ]; then
            echo "容器端口 $target/tcp 的实际绑定未验证为 $bind。" >&2
            return 1
        fi
    done
}
# 仅新安装部署本应用独立的主机日志接收器；不修改 Docker 全局配置或 cron。
log_runtime_preflight() {
    [ -x /usr/bin/python3 ] && command -v systemctl >/dev/null && [ -d /run/systemd/system ] || {
        echo "编号日志需要主机 Python3 和正在运行的 systemd；未部署。"; return 1;
    }
    local endpoint
    endpoint=$(docker context inspect --format '{{.Endpoints.docker.Host}}') || return 1
    case "$endpoint" in unix://*) ;; *) echo "日志接收器仅支持本机 Unix socket Docker，不支持远程 Docker。"; return 1 ;; esac
    [ -z "${DOCKER_HOST:-}" ] || { echo "请取消 DOCKER_HOST 后使用本机 Docker context。"; return 1; }
    local unit="/etc/systemd/system/$NAME-runtime-log.service" fragment
    fragment=$(systemctl show -p FragmentPath --value "$NAME-runtime-log.service" 2>/dev/null)
    if [ -e "$unit" ] || [ -L "$unit" ] || [ -n "$fragment" ]; then
        [ -z "$fragment" ] || [ "$fragment" = "$unit" ] || { echo "外部同名日志服务，拒绝覆盖。"; return 1; }
        python3 - "$unit" "$APP_DIR" "$NAME" <<'PYLOGREUSE'
import pathlib,subprocess,sys
p=pathlib.Path(sys.argv[1]);root,app=sys.argv[2:]
if p.is_symlink() or not p.is_file():raise SystemExit('日志服务文件不安全')
s=p.stat()
if s.st_uid!=0 or s.st_mode & 0o022:raise SystemExit('日志服务权限不安全')
text=p.read_text()
expected=f'ExecStart=/usr/bin/python3 {root}/.runtime-log/logger.py {root}/logs {app} /run/{app}-runtime-log/syslog.sock'
if not text.startswith(f'# Installer-owned numbered runtime logger v1: {app}\n') or expected not in text.splitlines():
    raise SystemExit('非本脚本日志服务，拒绝覆盖')
base=pathlib.Path(root)
helper_dir=base/'.runtime-log'
helper=helper_dir/'logger.py'
for directory in (base,helper_dir):
    if directory.is_symlink() or (directory.exists() and not directory.is_dir()):
        raise SystemExit('日志辅助程序目录不安全，拒绝覆盖')
if helper.is_symlink() or (helper.exists() and not helper.is_file()):
    raise SystemExit('已有日志服务辅助程序不安全，拒绝覆盖')
for item in (helper_dir,helper):
    if item.exists():
        metadata=item.stat()
        if metadata.st_uid!=0 or metadata.st_mode & 0o022:
            raise SystemExit('已有日志服务辅助程序权限不安全，拒绝覆盖')
if not helper.exists():
    state=subprocess.run(['systemctl','show','-p','ActiveState','--value',p.name],capture_output=True,text=True)
    if state.returncode or state.stdout.strip() not in ('inactive','failed'):
        raise SystemExit('已有日志服务辅助程序缺失，但服务未确认停止，拒绝自动修复')
PYLOGREUSE
        [ $? -eq 0 ] || return 1
    fi
}
prepare_runtime_log_directory() {
    /usr/bin/python3 - "$APP_DIR/logs" <<'PYLOGDIRECTORY'
import os,stat,sys
from pathlib import Path
p=Path(sys.argv[1])
fd=os.open('/',os.O_RDONLY|os.O_DIRECTORY)
try:
    for part in p.parts[1:]:
        try:os.mkdir(part,0o750,dir_fd=fd)
        except FileExistsError:pass
        nxt=os.open(part,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW,dir_fd=fd)
        os.close(fd);fd=nxt
    os.fchown(fd,0,0)
    os.fchmod(fd,0o750)
    s=os.fstat(fd)
    if s.st_uid!=0 or s.st_gid!=0 or stat.S_IMODE(s.st_mode)!=0o750:
        raise ValueError('日志目录权限修复未通过')
finally:os.close(fd)
PYLOGDIRECTORY
}

write_runtime_logger() {
    prepare_runtime_log_directory || return 1
    # Owned existing receiver is reused, not rewritten while serving a live socket.
    if [ -f "/etc/systemd/system/$NAME-runtime-log.service" ]; then
        log_runtime_preflight || return 1
        if [ -f "$APP_DIR/.runtime-log/logger.py" ]; then return 0; fi
        echo '检测到已停止的 RustFS 日志服务缺少辅助程序，正在重新生成。'
    fi
    [ ! -L "$APP_DIR/.runtime-log" ] && [ ! -L "$APP_DIR/.runtime-log/logger.py" ] || { echo "日志程序路径不能是符号链接"; return 1; }
    mkdir -p -m 700 "$APP_DIR/.runtime-log" || return 1
    [ -d "$APP_DIR/.runtime-log" ] || return 1
    chown root:root "$APP_DIR/.runtime-log" && chmod 700 "$APP_DIR/.runtime-log" || return 1
    cat > "$APP_DIR/.runtime-log/logger.py" <<'PYRUNTIMELOG'
#!/usr/bin/env python3
# Installer-owned runtime logger v1: Docker syslog -> bounded plain application files.
import fcntl
import os
import selectors
import socket
import stat
import sys

LIMIT = 10 * 1024 * 1024  # 10 MiB; three files including active.

class Rotator:
    def __init__(self, directory, app, limit=LIMIT, prefix=""):
        self.limit = limit
        self.names = [f'{prefix}{i}.log' for i in (1, 2, 3)]
        self.directory = os.open(directory, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
        s = os.fstat(self.directory)
        if s.st_uid != os.getuid() or s.st_mode & 0o022:
            raise RuntimeError('untrusted log directory')
        self.fd = None
        self.open_active()

    def validate(self, name):
        try:
            s = os.stat(name, dir_fd=self.directory, follow_symlinks=False)
        except FileNotFoundError:
            return
        if not stat.S_ISREG(s.st_mode) or s.st_nlink != 1 or s.st_uid != os.getuid():
            raise RuntimeError('unsafe numbered log file')

    def open_active(self):
        for name in self.names:
            self.validate(name)
        self.fd = os.open(self.names[0], os.O_WRONLY | os.O_APPEND | os.O_CREAT | os.O_NOFOLLOW,
                          0o600, dir_fd=self.directory)
        self.size = os.fstat(self.fd).st_size
        if self.size > self.limit:
            raise RuntimeError('existing active log exceeds limit; manual migration required')

    def rotate(self):
        for name in self.names:
            self.validate(name)
        os.close(self.fd)
        self.fd = None
        try:
            os.unlink(self.names[2], dir_fd=self.directory)
        except FileNotFoundError:
            pass
        for src, dst in ((self.names[1], self.names[2]), (self.names[0], self.names[1])):
            try:
                os.rename(src, dst, src_dir_fd=self.directory, dst_dir_fd=self.directory)
            except FileNotFoundError:
                pass
        self.open_active()

    def write(self, data):
        # Normal lines stay whole; oversized lines split without cutting UTF-8 codepoints.
        if len(data) <= self.limit and self.size + len(data) > self.limit:
            self.rotate()
        while data:
            available = self.limit - self.size
            n = min(len(data), available)
            if n < len(data):
                while n and data[n] & 0xc0 == 0x80:
                    n -= 1
            if not n:
                self.rotate()
                continue
            chunk, data = data[:n], data[n:]
            while chunk:
                count = os.write(self.fd, chunk)
                self.size += count
                chunk = chunk[count:]

    def close(self):
        if self.fd is not None:
            os.close(self.fd)
        os.close(self.directory)


def message(frame, app):
    # RFC5424: PRI+VERSION TIMESTAMP HOST APP PROCID MSGID STRUCTURED-DATA MESSAGE.
    fields = frame.split(b' ', 7)
    if len(fields) != 8 or not fields[0].endswith(b'>1') or fields[3] != app.encode() or fields[6] != b'-':
        raise RuntimeError('unexpected syslog format/tag')
    priority = int(fields[0][1:fields[0].index(b'>')]) & 7
    if priority not in (3, 6):
        raise RuntimeError('unexpected Docker stream priority')
    return priority == 3, fields[7] + b'\n'


def serve(directory, app, path):
    os.umask(0o077)
    # Lock only the logger, not interactive installer menus. Lock inode is never removed.
    lock = os.open(path + '.lock', os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW, 0o600)
    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    try:
        s = os.lstat(path)
    except FileNotFoundError:
        pass
    else:
        if not stat.S_ISSOCK(s.st_mode) or s.st_uid != os.getuid():
            raise RuntimeError('unsafe socket path')
        os.unlink(path)
    writer = Rotator(directory, app)
    errors = Rotator(directory, app, prefix=app)
    def record(frame):
        stderr, data = message(frame, app)
        (errors if stderr else writer).write(data)
    server = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    server.bind(path)
    server.listen(16)
    server.setblocking(False)
    sel = selectors.DefaultSelector()
    sel.register(server, selectors.EVENT_READ, None)
    notify = os.environ.get('NOTIFY_SOCKET')
    if notify:
        address = '\0' + notify[1:] if notify.startswith('@') else notify
        with socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM) as ready:
            ready.connect(address)
            ready.sendall(b'READY=1')
    try:
        while True:
            for key, _ in sel.select():
                if key.fileobj is server:
                    conn, _ = server.accept()
                    conn.setblocking(False)
                    sel.register(conn, selectors.EVENT_READ, bytearray())
                    continue
                data = key.fileobj.recv(65536)
                buffer = key.data
                if not data:
                    if buffer:
                        record(bytes(buffer))
                    sel.unregister(key.fileobj)
                    key.fileobj.close()
                    continue
                buffer.extend(data)
                while b'\n' in buffer:
                    frame, _, rest = buffer.partition(b'\n')
                    buffer[:] = rest
                    record(bytes(frame))
                # Docker's line reader emits bounded fragments; reject unbounded peer input.
                if len(buffer) > LIMIT:
                    raise RuntimeError('syslog frame exceeds limit')
    finally:
        writer.close()
        errors.close()
        sel.close()
        server.close()

if __name__ == '__main__':
    serve(sys.argv[1], sys.argv[2], sys.argv[3])
PYRUNTIMELOG
    chmod 600 "$APP_DIR/.runtime-log/logger.py" || return 1
    python3 -m py_compile "$APP_DIR/.runtime-log/logger.py" || return 1
}
start_runtime_logger() {
    prepare_runtime_log_directory || return 1
    local unit="/etc/systemd/system/$NAME-runtime-log.service" i
    # 新安装预检后仍排他创建；不能覆盖现有服务或符号链接。
    python3 - "$unit" "$APP_DIR" "$NAME" <<'PYRUNTIMEUNIT'
import os, sys
path, root, app=sys.argv[1:]
text=f'''# Installer-owned numbered runtime logger v1: {app}
[Unit]
Description={app} numbered application runtime logs
Before=docker.service
[Service]
Type=notify
ExecStart=/usr/bin/python3 {root}/.runtime-log/logger.py {root}/logs {app} /run/{app}-runtime-log/syslog.sock
Restart=on-failure
RestartSec=1
RuntimeDirectory={app}-runtime-log
RuntimeDirectoryMode=0700
UMask=0077
NoNewPrivileges=true
ProtectSystem=strict
ProtectHome=read-only
ReadWritePaths={root}/logs /run/{app}-runtime-log
[Install]
WantedBy=multi-user.target
'''
if os.path.exists(path):
    if os.path.islink(path): raise RuntimeError('拒绝符号链接日志服务')
    old=open(path).read()
    expected=f'ExecStart=/usr/bin/python3 {root}/.runtime-log/logger.py {root}/logs {app} /run/{app}-runtime-log/syslog.sock'
    if not old.startswith(f'# Installer-owned numbered runtime logger v1: {app}\n') or expected not in old.splitlines():
        raise RuntimeError('外部同名日志服务，拒绝覆盖')
    raise SystemExit(0)
fd=os.open(path,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o644)
with os.fdopen(fd,'w') as stream: stream.write(text)
os.chmod(path,0o644)
if open(path).read()!=text: raise RuntimeError('日志服务配置回读失败')
PYRUNTIMEUNIT
    [ $? -eq 0 ] || return 1
    systemctl daemon-reload || return 1
    # A newly written unit may not yet be loaded; reset only an actual failed unit.
    if systemctl is-failed --quiet "$NAME-runtime-log.service"; then
        systemctl reset-failed "$NAME-runtime-log.service" || return 1
    fi
    systemctl enable --now "$NAME-runtime-log.service" || return 1
    for i in {1..50}; do
        if systemctl is-active --quiet "$NAME-runtime-log.service" &&
            python3 - "/run/$NAME-runtime-log/syslog.sock" <<'PYRUNTIMEREADY'
import socket,sys
with socket.socket(socket.AF_UNIX,socket.SOCK_STREAM) as s:
    s.settimeout(1)
    s.connect(sys.argv[1])
PYRUNTIMEREADY
        then return 0; fi
        sleep .1
    done
    echo "日志接收器未就绪，未启动存储容器；请检查 $NAME-runtime-log.service。"
    return 1
}
stop_runtime_logger() {
    local unit="/etc/systemd/system/$NAME-runtime-log.service"
    [ -e "$unit" ] || [ -L "$unit" ] || return 0
    # 已有/外部服务不自动管理；仅停止本脚本生成且命令一致的接收器，保留文件。
    python3 - "$unit" "$APP_DIR" "$NAME" <<'PYRUNTIMEOWNED'
import pathlib,sys
p=pathlib.Path(sys.argv[1]); root,app=sys.argv[2:]
if p.is_symlink(): raise SystemExit('拒绝符号链接日志服务')
text=p.read_text()
expected=f'ExecStart=/usr/bin/python3 {root}/.runtime-log/logger.py {root}/logs {app} /run/{app}-runtime-log/syslog.sock'
if not text.startswith(f'# Installer-owned numbered runtime logger v1: {app}\n') or expected not in text.splitlines():
    raise SystemExit('非本脚本日志服务，保留且不自动停止')
PYRUNTIMEOWNED
    [ $? -eq 0 ] || return 1
    systemctl disable --now "$NAME-runtime-log.service" || return 1
    if systemctl is-active --quiet "$NAME-runtime-log.service" || systemctl is-enabled --quiet "$NAME-runtime-log.service"; then
        echo "日志服务停止/禁用未验证通过。"; return 1
    fi
}

discard_logging_rollback() {
    local saved="$1"
    rm -f -- "$saved/compose.yaml" "$saved/runtime.env" && rmdir -- "$saved" || {
        echo "无法清理本次临时回滚目录：$saved" >&2
        return 1
    }
}

apply_numbered_logging() {
    local target="$1" bind="$2" saved recreate_attempted=0
    log_runtime_preflight || return 1
    if [ -L "$APP_DIR/compose.yaml" ] || [ -L "$APP_DIR/runtime.env" ]; then
        echo '拒绝更新符号链接配置。' >&2
        return 1
    fi
    umask 077
    saved=$(mktemp -d "${TMPDIR:-/var/tmp}/rustfs-rollback.XXXXXXXX") || return 1
    if ! cp -p "$APP_DIR/compose.yaml" "$saved/compose.yaml" ||
        ! cp -p "$APP_DIR/runtime.env" "$saved/runtime.env"; then
        discard_logging_rollback "$saved"
        echo '无法暂存原配置，未继续更新。' >&2
        return 1
    fi
    if ! python3 - "$APP_DIR" "$NAME" "$target" "$bind" <<'PYLOGMIGRATE'
import json,os,subprocess,sys,tempfile
from pathlib import Path
root=Path(sys.argv[1]);name,image,bind=sys.argv[2:]
for filename in ('compose.yaml','runtime.env'):
    if (root/filename).is_symlink():raise ValueError('拒绝符号链接配置')
r=subprocess.run(['docker','compose','-f',str(root/'compose.yaml'),'config','--no-env-resolution','--format','json'],capture_output=True,text=True,check=True)
config=json.loads(r.stdout)
service=config.get('services',{}).get(name)
if not service:raise ValueError('Compose没有预期服务，未修改')
for target in (9000,9001):
    mappings=[p for p in service.get('ports',[]) if p.get('target')==target and p.get('protocol','tcp')=='tcp']
    if len(mappings)!=1 or not str(mappings[0].get('published','')).isdecimal():
        raise SystemExit(f'容器端口 {target}/tcp 没有唯一固定的宿主机端口，取消更新。')
    mappings[0]['host_ip']=bind
# Preserve resolved deployment values; JSON is also valid Compose YAML.
env=service.setdefault('environment',{})
if not isinstance(env,dict):raise ValueError('环境格式不支持')
env['RUSTFS_OBS_LOG_DIRECTORY']=''
env['RUSTFS_OBS_LOG_STDOUT_ENABLED']='true'
service['logging']={'driver':'syslog','options':{'syslog-address':'unix:///run/'+name+'-runtime-log/syslog.sock','syslog-format':'rfc5424micro','tag':name,'mode':'blocking','cache-disabled':'true'}}
if image:service['image']=image
text=(root/'runtime.env').read_text()
lines=[line for line in text.splitlines() if not line.startswith(('RUSTFS_OBS_LOG_DIRECTORY=','RUSTFS_OBS_LOG_STDOUT_ENABLED='))]
lines+=['RUSTFS_OBS_LOG_DIRECTORY=','RUSTFS_OBS_LOG_STDOUT_ENABLED=true']
for filename,content in [('compose.yaml',json.dumps(config,ensure_ascii=False,indent=2)+'\n'),('runtime.env','\n'.join(lines)+'\n')]:
    fd,tmp=tempfile.mkstemp(dir=root,prefix='.logging-stage-')
    try:
        os.fchmod(fd,0o600)
        with os.fdopen(fd,'w') as f:f.write(content)
        os.replace(tmp,root/filename)
    finally:
        if os.path.exists(tmp):os.unlink(tmp)
PYLOGMIGRATE
    then
        echo '配置转换失败，未重建容器。' >&2
    elif compose config --quiet && write_runtime_logger && start_runtime_logger; then
        recreate_attempted=1
        if compose up -d --force-recreate "$NAME" && verify_bind "$bind" && healthy &&
            [ "$(docker inspect -f '{{.HostConfig.LogConfig.Type}}' "$NAME")" = syslog ] && systemctl is-active --quiet "$NAME-runtime-log.service"; then
            echo "编号日志已启用：1.log/2.log/3.log 与 rustfs1.log/rustfs2.log/rustfs3.log。"
            echo '仅新输出写入编号日志，已有日志不读取、不改名、不删除。'
            discard_logging_rollback "$saved"
            return $?
        fi
    fi
    if ! cp -p "$saved/compose.yaml" "$APP_DIR/compose.yaml" ||
        ! cp -p "$saved/runtime.env" "$APP_DIR/runtime.env"; then
        echo "恢复旧配置失败，请从 $saved 手动恢复。" >&2
        return 1
    fi
    if [ "$recreate_attempted" -eq 1 ] && ! compose up -d --force-recreate "$NAME"; then
        echo "已恢复旧配置，但恢复旧容器失败，请检查：$saved" >&2
        return 1
    fi
    echo "更新未验证成功，已恢复旧配置；已有日志和数据未删除。" >&2
    discard_logging_rollback "$saved"
    return 1
}

install() {
    local api console bind access secret
    require_docker || return 1
    log_runtime_preflight || return 1
    if installed && ! docker container inspect "$NAME" >/dev/null 2>&1; then
        echo "复用已有部署配置及数据，切换到 $IMAGE 并启用编号日志；保留账号及端口。"
        bind_input bind || return 1
        confirm || { echo "已取消"; return 0; }
        docker pull "$IMAGE" || return 1
        apply_numbered_logging "$IMAGE" "$bind" || return 1
        addresses; return 0
    fi
    if [ -e "$APP_DIR" ] || docker container inspect "$NAME" >/dev/null 2>&1; then
        echo "已有目录或容器，不覆盖；完整部署请选2/22更新。"; return 1
    fi
    port_input "网页端口" 9101 console || return 1
    port_input "API 端口" 9100 api || return 1
    [ "$api" != "$console" ] || { echo "两个端口不能相同"; return 1; }
    bind_input bind || return 1

    access=$(openssl rand -hex 16) || return 1
    secret=$(openssl rand -hex 24) || return 1
    docker pull "$IMAGE" || return 1
    umask 077
    mkdir -p "$APP_DIR/data" "$APP_DIR/logs" || return 1
    chown 10001:10001 "$APP_DIR/data" || return 1
    chown 0:0 "$APP_DIR/logs" || return 1
    chmod 750 "$APP_DIR/data" "$APP_DIR/logs"
    printf 'RUSTFS_ACCESS_KEY=%s\nRUSTFS_SECRET_KEY=%s\nRUSTFS_CONSOLE_ENABLE=true\nRUSTFS_OBS_LOG_DIRECTORY=\nRUSTFS_OBS_LOG_STDOUT_ENABLED=true\n' "$access" "$secret" > "$APP_DIR/runtime.env"
    cat > "$APP_DIR/compose.yaml" <<EOF
services:
  rustfs:
    image: $IMAGE
    container_name: rustfs
    restart: unless-stopped
    env_file:
      - runtime.env
    ports:
      - "$bind:$api:9000"
      - "$bind:$console:9001"
    volumes:
      - ./data:/data
      - ./logs:/logs
    command: ["/data"]
    logging:
      driver: syslog
      options:
        syslog-address: "unix:///run/$NAME-runtime-log/syslog.sock"
        syslog-format: "rfc5424micro"
        tag: "$NAME"
        mode: "blocking"
        cache-disabled: "true"
EOF
    compose config --quiet || return 1
    write_runtime_logger && start_runtime_logger || return 1
    compose up -d || { echo "容器启动失败，日志接收器与配置保留供排查。"; return 1; }
    verify_bind "$bind" || return 1
    healthy || return 1
    systemctl is-active --quiet "$NAME-runtime-log.service" || { echo "日志接收器异常，不能宣称完整安装成功。"; return 1; }
    echo "容器 stdout 运行日志：$APP_DIR/logs/1.log（最新）、2.log、3.log。"
    echo "容器 stderr 单独写入 $APP_DIR/logs/${NAME}1.log、${NAME}2.log、${NAME}3.log（含警告，不等于 ERROR 级别）。"
    echo "stdout / stderr 各自每文件最多 10 MiB（10485760 字节），各保留 3 个（每应用共 6 个、最多 60 MiB）；写入前按字节轮转，不按天数清理。"
    echo "日志经本机 Docker syslog 直接写入主机目录；接收器故障可能阻塞输出，不保证断电/故障无日志丢失。"
    echo "安装完成，单机单盘不提供磁盘冗余，请另做备份。"
    echo "管理员账号：$access"
    echo "管理员密码：$secret"
    addresses
}
install_custom_image() {
    # Bash 动态作用域仅对这次 install 生效，不改变官方入口和已安装配置。
    local IMAGE="zaixiangjian/rustfs:latest"
    install
}
update_custom_image() {
    local bind
    installed || { echo "尚未安装，请先使用1或21安装。"; return 1; }
    require_docker || return 1
    echo "更新自定义镜像及编号日志；保留数据、端口、账号。请先暂停镜像传送并制作一致性备份。"
    bind_input bind || return 1
    confirm || { echo "已取消"; return 0; }
    docker pull zaixiangjian/rustfs:latest || return 1
    apply_numbered_logging zaixiangjian/rustfs:latest "$bind" || return 1
    echo "自定义镜像更新完成"; addresses
}

login_docker_hub() {
    require_docker || return 1
    docker login
}
push_custom_image() {
    require_docker || return 1
    local target="zaixiangjian/rustfs:latest" source local_id
    # 优先使用实际运行/已创建容器的不可变镜像ID，不误推送另一个 latest。
    source=$(docker inspect -f '{{.Image}}' "$NAME" 2>/dev/null)
    if [ -z "$source" ]; then
        source="$IMAGE"
        if ! docker image inspect "$source" >/dev/null 2>&1; then
            echo "本机没有源镜像，请先使用 1 号安装或拉取官方镜像；不拉取目标仓库。"
            return 1
        fi
    fi
    local_id=$(docker image inspect "$source" -f '{{.Id}}') || return 1
    echo "源镜像：$local_id"
    echo "将打标签并推送到：$target（不修改运行中的容器）"
    docker tag "$source" "$target" && docker push "$target" || return 1
    # 远程 config digest 与本地 image ID 对照；不 pull 覆盖本地标签。
    if ! docker manifest inspect --verbose "$target" | python3 -c '
import json,sys
items=json.load(sys.stdin)
if not isinstance(items,list): items=[items]
digests=[]
for item in items:
    m=item.get("SchemaV2Manifest", item.get("OCIManifest",{}))
    digest=m.get("config",{}).get("digest")
    if digest: digests.append(digest)
if sys.argv[1] not in digests:
    sys.exit("远端镜像摘要未匹配，不能确认推送结果；请检查 Docker Hub。")
print("远端镜像配置摘要与本地一致，推送验证通过。")
' "$local_id"; then
        echo "推送后的远端校验未通过，请检查网络和仓库。"; return 1
    fi
}

update() {
    local bind
    installed || { echo "尚未安装"; return 1; }
    require_docker || return 1
    echo "更新当前配置镜像及编号日志；保留数据、账号、端口。请先暂停镜像传送并制作一致性备份。"
    bind_input bind || return 1
    confirm || { echo "已取消"; return 0; }
    compose pull || return 1
    apply_numbered_logging '' "$bind" || return 1
    echo "更新完成"; addresses
}

# 自包含任务管理器；配置为 JSON，绝不 source/eval 凭证。
replication() {
    python3 - "$APP_DIR" "$(readlink -f "${BASH_SOURCE[0]}")" "$NAME" "$@" <<'PY'
import os, sys, json, re, stat, subprocess, pathlib, tempfile, fcntl, shlex, getpass, time, socket, signal, shutil
from urllib.parse import urlsplit, unquote
import ipaddress, datetime
# 终端 locale 或 PYTHONIOENCODING 可能为 latin-1；中文交互统一 UTF-8，不改系统环境。
for stream in (sys.stdout, sys.stderr):
    if hasattr(stream, 'reconfigure'):
        stream.reconfigure(encoding='utf-8', errors='replace')
# Python stdin 用于程序，交互始终从 /dev/tty 或独立的 fd 3 读取。
app, script, appname, action = sys.argv[1:5]
args=sys.argv[5:]
root=pathlib.Path(app)
marker='.replication-task'
lockpath='/run/lock/'+appname+'-replication.lock'
valid_name=lambda n: bool(re.fullmatch(r'[a-z][a-z0-9_-]{0,47}',n)) and n not in {'data','logs','tmp','temp','runtime','config','backup','compose','locks'}
def fail(message):
    print(message,file=sys.stderr); raise SystemExit(1)
def need(*names):
    for name in names:
        if not shutil.which(name): fail('缺少依赖：'+name+'；请先通过添加任务入口补齐依赖，或手动安装。')

def ensure_local_deps(*names):
    missing=[name for name in names if not shutil.which(name)]
    if not missing: return
    openssh=('ssh','ssh-keygen','ssh-keyscan')
    managers=(
        ('apt-get',['apt-get','install','-y','--no-install-recommends'],'cron','openssh-client'),
        ('dnf',['dnf','install','-y'],'cronie','openssh-clients'),
        ('yum',['yum','install','-y'],'cronie','openssh-clients'),
        ('apk',['apk','add'],'cronie','openssh-client-default'),
    )
    for manager,command,cron,ssh in managers:
        if not shutil.which(manager): continue
        packages={'flock':'util-linux','crontab':cron,**dict.fromkeys(openssh,ssh),
                  'rsync':'rsync','rclone':'rclone','sshpass':'sshpass'}
        selected=list(dict.fromkeys(packages[name] for name in missing))
        print('自动安装本机缺少的依赖：'+', '.join(selected),flush=True)
        env={**os.environ,'DEBIAN_FRONTEND':'noninteractive'}
        try:
            if manager=='apt-get':
                subprocess.run(['apt-get','update'],stdin=subprocess.DEVNULL,env=env,check=True)
            subprocess.run(command+selected,stdin=subprocess.DEVNULL,env=env,check=True)
        except (OSError,subprocess.CalledProcessError):
            fail('本机依赖安装失败：'+', '.join(selected)+'；请检查软件源，未注册任务。')
        remaining=[name for name in missing if not shutil.which(name)]
        if remaining:
            fail('安装后仍找不到本机命令：'+', '.join(remaining)+'；未注册任务。')
        return
    fail('未找到支持的包管理器；请手动安装本机依赖：'+', '.join(missing)+'；未注册任务。')
def ask(prompt,secret=False,default=None):
    try:
        if os.isatty(3):
            with os.fdopen(os.dup(3),'r') as stream:
                if secret: value=getpass.getpass(prompt,stream=open('/dev/tty','w'))
                else:
                    print(prompt,end='',flush=True); value=stream.readline()
        else:
            if not secret: print(prompt,end='',flush=True)
            # 每次直接读 fd，避免缓冲预读吞掉下一项。
            data=bytearray()
            while True:
                b=os.read(3,1)
                if not b: fail('输入结束，已取消。')
                if b==b'\n': break
                data+=b
            value=data.decode()
    except (EOFError,KeyboardInterrupt): fail('已取消。')
    value=value.rstrip('\r\n')
    return default if value=='' and default is not None else value
def yes(prompt):
    return ask(prompt+'（输入精确小写 yes）：')=='yes'
def port(v):
    if not re.fullmatch(r'[0-9]{1,5}',str(v)) or not 1<=int(v)<=65535: fail('端口无效。')
    return int(v)
def https_url(value):
    # urlsplit strips some controls: reject before parsing, never normalize unsafe input.
    if not isinstance(value,str) or not value or any(ord(ch)<33 or ord(ch)==127 for ch in value) or '\\' in value:
        fail('S3 端点 URL 无效，须为不含空白的 HTTPS API 地址。')
    try:
        u=urlsplit(value)
        if u.scheme!='https' or not u.netloc or not u.hostname or u.username is not None or u.password is not None or '?' in value or '#' in value:
            fail('S3 端点仅允许 HTTPS，不允许用户信息、查询或片段。')
        if u.port is not None: port(u.port)
        if u.netloc.endswith(':'): fail('S3 端点端口无效。')
        host=u.hostname
        if ':' in host: ipaddress.IPv6Address(host)
        elif not re.fullmatch(r'[a-zA-Z0-9](?:[a-zA-Z0-9.-]{0,251}[a-zA-Z0-9])?',host) or '..' in host:
            fail('S3 端点主机名无效。')
        if re.search(r'%(?![0-9a-fA-F]{2})',u.path): fail('S3 端点路径编码无效。')
        decoded=unquote(u.path)
        if any(ord(ch)<32 or ord(ch)==127 for ch in decoded) or '\\' in decoded or any(p in ('.','..') for p in decoded.split('/')):
            fail('S3 端点路径无效。')
    except ValueError: fail('S3 端点 URL 或端口无效。')
    return value
def destination_path_input():
    # 仅处理新输入，不规范化已有 task.json；保留至少三级目录的限制。
    default=str(root)
    while True:
        value=ask('远端目录（回车默认与本机一致 '+default+'）：',default=default)
        if value.endswith('/'):
            value=value[:-1]
        if re.fullmatch(r'(?:/[a-zA-Z0-9_-]+){3,}',value):
            return value
        print('目录错误重新输入')
def destination_url_input():
    value=ask('目标 S3 API 不是网页管理域名（例如https://example.com）：')
    # 仅为新输入的裸域名补 HTTPS；不修改已有任务或放宽 URL 校验。
    if value and '://' not in value:
        candidate='https://'+value
        https_url(candidate)
        value=candidate
        print('已自动添加 https://：'+value)
    return https_url(value)
INTERVALS=('1m','2m','5m','10m','15m','30m','1h','2h','4h','6h','12h','1d','3d','5d','7d')
def interval_value(c):
    value=c.get('interval','2m')
    if not isinstance(value,str) or value not in INTERVALS: fail('任务间隔无效。')
    return value
def interval_label(c):
    value=interval_value(c)
    return value[:-1]+{'m':'分','h':'小时','d':'天'}[value[-1]]
def interval_cron(c):
    value=interval_value(c); n=int(value[:-1])
    if value.endswith('m'): return ('*' if n==1 else '*/'+str(n))+' * * * *'
    if value.endswith('h'): return '0 '+('*' if n==1 else '*/'+str(n))+' * * *'
    return '0 0 * * *'
def interval_input():
    print('支持：1m/2m/5m/10m/15m/30m、1h/2h/4h/6h/12h、1d/3d/5d/7d')
    while True:
        value=ask('定时任务间隔，例如 2m/1h/1d [回车默认: 2m]: ',default='2m')
        if value in INTERVALS: return value
        print('输入无效：必须输入支持的间隔并带 m/h/d 单位，不能只输入数字，请重新输入。')
def scheduled_due(c,today=None):
    value=interval_value(c)
    if not value.endswith('d') or value=='1d': return True
    today=today or datetime.date.today()
    try: anchor=datetime.date.fromisoformat(c['schedule_anchor'])
    except (KeyError,TypeError,ValueError): fail('多日任务缺少有效的起始日期。')
    days=(today-anchor).days
    return days>=0 and days%int(value[:-1])==0
INTERVALS=('1m','2m','5m','10m','15m','30m','1h','2h','4h','6h','12h','1d','3d','5d','7d')
def interval_value(c):
    value=c.get('interval','2m')
    if not isinstance(value,str) or value not in INTERVALS: fail('任务间隔无效。')
    return value
def interval_label(c):
    value=interval_value(c)
    return value[:-1]+{'m':'分','h':'小时','d':'天'}[value[-1]]
def interval_cron(c):
    value=interval_value(c); n=int(value[:-1])
    if value.endswith('m'): return ('*' if n==1 else '*/'+str(n))+' * * * *'
    if value.endswith('h'): return '0 '+('*' if n==1 else '*/'+str(n))+' * * *'
    return '0 0 * * *'
def interval_input():
    print('支持：1m/2m/5m/10m/15m/30m、1h/2h/4h/6h/12h、1d/3d/5d/7d')
    while True:
        value=ask('定时任务间隔，例如 2m/1h/1d [回车默认: 2m]: ',default='2m')
        if value in INTERVALS: return value
        print('输入无效：必须输入支持的间隔并带 m/h/d 单位，不能只输入数字，请重新输入。')
def scheduled_due(c,today=None):
    value=interval_value(c)
    if not value.endswith('d') or value=='1d': return True
    today=today or datetime.date.today()
    try: anchor=datetime.date.fromisoformat(c['schedule_anchor'])
    except (KeyError,TypeError,ValueError): fail('多日任务缺少有效的起始日期。')
    days=(today-anchor).days
    return days>=0 and days%int(value[:-1])==0
def validate(c):
    if c.get('version')!=1 or c.get('mode') not in ('rsync','s3'): fail('任务配置无效。')
    interval_value(c)
    if interval_value(c) in ('3d','5d','7d'): scheduled_due(c)
    interval_value(c)
    if interval_value(c) in ('3d','5d','7d'): scheduled_due(c)
    connection=c.get('connection','ssh') if c['mode']=='s3' else 'ssh'
    if connection not in ('https','ssh'): fail('S3 连接方式无效。')
    if connection=='ssh':
        if not re.fullmatch(r'[a-zA-Z0-9][a-zA-Z0-9.-]{0,252}',c['host']): fail('SSH 主机无效，只接受主机名/IPv4。')
        if not re.fullmatch(r'[a-z_][a-z0-9_-]{0,31}',c['user']): fail('SSH 用户无效。')
        c['port']=port(c['port'])
        auth=c.get('auth','key')
        if auth not in ('key','password'): fail('SSH 认证方式无效。')
        if auth=='password':
            if not c.get('ssh_password') or any(ch in c['ssh_password'] for ch in '\r\n\x00'): fail('SSH 密码不能为空或含换行。')
        else:
            key=pathlib.Path(c['key'])
            if not key.is_absolute() or not re.fullmatch(r'/[a-zA-Z0-9_./-]+',str(key)) or key.is_symlink() or not key.is_file(): fail('密钥须为现有绝对路径普通文件（不含空格）。')
            if key.stat().st_uid!=os.getuid() or key.stat().st_mode&0o077: fail('SSH 私钥必须由当前用户持有，权限 600 或更严格。')
            if key.resolve().is_relative_to(root.resolve()): fail('SSH 私钥必须放在应用目录之外。')
    if c['mode']=='rsync':
        dest=c['destination']
        parts=pathlib.PurePosixPath(dest).parts
        if not re.fullmatch(r'/[a-zA-Z0-9_/-]+',dest) or len(parts)<4 or '..' in parts or '.' in parts or dest.endswith('/'): fail('目标必须为至少两级父目录下的专用绝对目录，例如 /home/docker/rustfs-mirror；禁止根目录和路径穿越。')
    else:
        if connection=='ssh':
            for k in ('source_port','remote_port','tunnel_port'): c[k]=port(c[k])
        else:
            c['destination_endpoint']=https_url(c['destination_endpoint'])
            if c.get('source_endpoint'):
                c['source_endpoint']=https_url(c['source_endpoint'])
            else:
                c['source_port']=port(c['source_port'])
        for k in ('source_bucket','destination_bucket'):
            if not re.fullmatch(r'[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]',c[k]) or '..' in c[k]: fail('桶名无效。')
        for k in ('source_access','source_secret','destination_access','destination_secret'):
            if not c.get(k) or any(ch in c[k] for ch in '\r\n\x00'): fail('凭证不能为空或含换行。')
    return c
def taskpath(name):
    if not valid_name(name): fail('名称须为小写字母开头、最多48位的小写字母/数字/_/-，禁止 data/logs 等保留名。')
    p=root/name
    if root.is_symlink() or p.is_symlink(): fail('拒绝符号链接任务目录。')
    return p
def load(name):
    p=taskpath(name)
    if not (p/marker).is_file() or (p/marker).is_symlink() or (p/marker).read_text()!=appname+' replication v1\n': fail('非本应用的任务目录，拒绝操作。')
    f=p/'task.json'
    if f.is_symlink() or not f.is_file() or f.stat().st_uid!=os.getuid() or f.stat().st_mode&0o077: fail('任务配置权限必须为 600 或更严格。')
    try: return validate(json.loads(f.read_text()))
    except (KeyError,ValueError,TypeError): fail('任务配置损坏。')
def tasks():
    if not root.is_dir(): return []
    return sorted(p.name for p in root.iterdir() if valid_name(p.name) and p.is_dir() and not p.is_symlink() and (p/marker).is_file() and not (p/marker).is_symlink() and (p/marker).read_text()==appname+' replication v1\n')
def cron_line(name,c=None):
    c=load(name) if c is None else c
    return interval_cron(c)+' /bin/bash '+shlex.quote(script)+' --task '+name+' --scheduled >/dev/null 2>&1'
def cron_read():
    need('crontab')
    p=subprocess.run(['crontab','-l'],capture_output=True,text=True,env={**os.environ,'LC_ALL':'C'})
    if p.returncode:
        if p.returncode==1 and re.fullmatch(r'no crontab for [^\n]+\n?',p.stderr.strip()): return ''
        fail('读取 crontab 失败，未修改任何任务。请检查 cron 权限/安装。')
    return p.stdout
def cron_set(old,name=None,add=None):
    cronfd=os.open('/run/lock/object-replication-cron.lock',os.O_RDWR|os.O_CREAT|os.O_NOFOLLOW,0o600)
    fcntl.flock(cronfd,fcntl.LOCK_EX)
    old=cron_read()
    display={'rustfs':'RustFS','seaweedfs':'SeaweedFS','minio':'MinIO'}[appname]
    header='# '+display+' 远程复制任务（勿删）'
    configs={}
    for task in tasks():
        c=load(task)
        configs[task]=c
    if add is False: configs.pop(name,None)
    owned_names=set(configs)
    if name is not None: owned_names.add(name)
    rows=old.splitlines()
    indices=[]
    legacy_display='MinIO' if appname=='minio' else display
    header_variants={header,'# '+display+' 定时复制（勿删）','# minio 定时复制（勿删）' if appname=='minio' else header,'# minio 2分钟复制（勿删）' if appname=='minio' else header,'# '+display+' 2分钟复制（勿删）','# '+display+' 2分钟复制（勿删）','# '+display+' 2分钟传送（勿删）','# '+legacy_display+' 2分钟传送（勿删）'}
    header_variants.update('# '+legacy_display+' '+kind+' 2分钟传送'+suffix for kind in ('s3','rsync') for suffix in ('','（勿删）'))
    kept=[]
    for line in rows:
        def owned_row(task):
            command='/bin/bash '+shlex.quote(script)+' --task '+task
            for interval in INTERVALS:
                for suffix in ('',' --scheduled'):
                    candidate=interval_cron({'interval':interval})+' '+command+suffix+' >/dev/null 2>&1'
                    if line in (candidate,candidate+' # '+appname+':replication:'+task): return True
            return False
        owned=line in header_variants or any(owned_row(task) for task in owned_names)
        if owned: indices.append(len(kept))
        else: kept.append(line)
    block=([header]+[cron_line(task,configs[task]) for task in sorted(configs)]) if configs else []
    # 在原有托管块位置插入，不把任务散落到其他说明下。
    position=indices[0] if indices else len(kept)
    kept[position:position]=block
    new='\n'.join(kept)+ ('\n' if kept else '')
    if new!=old:
        p=subprocess.run(['crontab','-'],input=new,text=True,capture_output=True)
        if p.returncode: fail('写入 crontab 失败，配置未删除。')
    if cron_read()!=new: fail('crontab 回读不一致，请检查；不宣称成功。')
    os.close(cronfd)

def reconcile_cron():
    if not root.is_dir() or not tasks(): return
    fd=acquire()
    need('crontab')
    cron_set(None)

def task_rows(mode=None,connection=None):
    rows=[]
    for name in tasks():
        try:
            c=json.loads((taskpath(name)/'task.json').read_text())
            kind=c.get('mode'); method=c.get('connection','ssh') if kind=='s3' else 'ssh'
            if (mode is None or kind==mode) and (connection is None or method==connection): rows.append((name,kind,method))
        except (OSError,ValueError,TypeError,AttributeError):
            if mode is None: rows.append((name,'配置损坏','配置损坏'))
    # The same central order drives both display and numbered actions.
    return sorted(rows,key=lambda row: (0 if row[1]=='s3' and row[2]=='https' else 1 if row[1]=='s3' else 2,row[0]))

def listing(mode=None,connection=None):
    print('已配置同步任务（本机 cron 时区，每个任务独立非阻塞锁）：')
    rows=task_rows(mode,connection)
    number=0
    def section(label,group):
        nonlocal number
        print('==================================' if mode is not None else '------------------------')
        print(label)
        print('存储桶   远程节点  方式')
        if not group: print('暂无')
        for name,kind,method in group:
            number+=1
            bucket='配置损坏'
            try:
                c=json.loads((root/name/'task.json').read_text())
                bucket=str(c.get('source_bucket','未配置')) if kind=='s3' else '整个实例目录'
                timing=interval_label(c)+' | '+interval_cron(c)
            except (OSError,ValueError,TypeError,AttributeError,SystemExit): timing='配置损坏 | -'
            print(str(number)+'. '+bucket+' | '+name+' | '+method+' | '+timing+' | '+str(root/name)+'/')
    if mode=='rsync':
        section('SSH 隧道连接',rows)
    else:
        for method,label in (('https','HTTPS S3 域名直连'),('ssh','SSH 隧道连接')):
            if connection is None or connection==method:
                section(label,[r for r in rows if r[1]=='s3' and r[2]==method])
        other=[r for r in rows if r[1]!='s3']
        if other: section('SSH/rsync 镜像传送',other)
    print('==================================')

def delete_number(mode,connection=None):
    # 在同一应用锁内生成与列表相同的排序并解析编号，避免选中其他类型任务。
    fd=acquire()
    rows=task_rows(mode,connection)
    if not rows: print('暂无可删除任务'); return
    value=ask('请输入要删除编号（0取消）：')
    if value=='0': print('已取消'); return
    if not re.fullmatch(r'[1-9][0-9]*',value) or int(value)>len(rows): fail('编号无效，未删除。')
    delete(rows[int(value)-1][0],locked=True)
def run_number(mode,connection=None):
    rows=task_rows(mode,connection)
    if not rows: print('暂无可运行任务'); return
    value=ask('请输入任务序号（0取消，回车全部执行）：')
    if value=='0': print('已取消'); return
    if value=='':
        selected=[name for name,kind,method in rows]
        failed=False
        for name in selected:
            print('正在执行：'+name)
            try: run(name)
            except SystemExit as e:
                if e.code!=0: failed=True; print('任务失败：'+name+'；继续下一任务。')
            except Exception as e:
                failed=True; print('任务失败：'+name+'（'+type(e).__name__+'）；继续下一任务。')
            finally:
                global active_lock,password_temp,password_file
                if active_lock is not None:
                    os.close(active_lock); active_lock=None
                if password_temp is not None:
                    password_temp.cleanup(); password_temp=None; password_file=None
        if failed: fail('全部任务已尝试执行，部分失败。')
        print('全部任务执行结束（正在运行的任务会跳过）。')
        return
    if not re.fullmatch(r'[1-9][0-9]*',value) or int(value)>len(rows): fail('序号无效，未执行。')
    name=rows[int(value)-1][0]
    run(name)

def acquire(name=None):
    path=lockpath if name is None else "/run/lock/"+appname+"-replication-"+name+".lock"
    fd=os.open(path,os.O_RDWR|os.O_CREAT|os.O_NOFOLLOW,0o600)
    try: fcntl.flock(fd,fcntl.LOCK_EX|fcntl.LOCK_NB)
    except BlockingIOError: os.close(fd); print('对应任务或配置操作正在运行，跳过本次操作。'); raise SystemExit(0)
    return fd
password_temp=None
password_file=None
def ssh_options(c):
    global password_temp,password_file
    base=['ssh','-F','/dev/null','-p',str(c['port']),'-o','StrictHostKeyChecking=yes','-o','ConnectTimeout=15','-o','ServerAliveInterval=30','-o','ServerAliveCountMax=3']
    if c.get('auth','key')=='key':
        return base+['-i',c['key'],'-o','BatchMode=yes','-o','PasswordAuthentication=no','-o','KbdInteractiveAuthentication=no','-o','IdentitiesOnly=yes']
    need('sshpass')
    if password_temp is None:
        import atexit
        password_temp=tempfile.TemporaryDirectory(prefix=appname+'-ssh-auth-',dir='/run')
        atexit.register(password_temp.cleanup)
        password_file=pathlib.Path(password_temp.name)/'password'
        fd=os.open(password_file,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600)
        with os.fdopen(fd,'w') as stream: stream.write(c['ssh_password']+'\n')
    return ['sshpass','-f',str(password_file)]+base+['-o','BatchMode=no','-o','PreferredAuthentications=password','-o','PubkeyAuthentication=no','-o','PasswordAuthentication=yes','-o','KbdInteractiveAuthentication=no','-o','NumberOfPasswordPrompts=1']
active_lock=None
def checked(cmd,**kw):
    # 第三方错误输出可能含端点/凭证，故不转发；只报告状态。
    p=subprocess.run(cmd,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,pass_fds=(active_lock,) if active_lock is not None else (),**kw)
    if p.returncode: fail('传送命令失败（退出码 '+str(p.returncode)+'），未宣称成功；检查依赖/信任/端点/权限。')
def run(name,scheduled=False):
    global active_lock
    taskpath(name)
    guard=acquire()
    try:
        fd=acquire(name); active_lock=fd; c=load(name)
        if scheduled and not scheduled_due(c): return
        need('flock')
    finally: os.close(guard)
    direct=c['mode']=='s3' and c.get('connection','ssh')=='https'
    if not direct:
        need('ssh')
        target=c['user']+'@'+c['host']; options=ssh_options(c)
    if c['mode']=='rsync':
        need('rsync')
        dest=pathlib.PurePosixPath(c['destination'])
        # 先逐级拒绝符号链接/非目录；只创建缺失目录，不更改已有目录权限。
        ancestors=[p for p in reversed([dest,*dest.parents]) if str(p)!='/']
        checks=[]
        for path in ancestors:
            quoted=shlex.quote(str(path))
            checks += ['test ! -L '+quoted, '( test ! -e '+quoted+' || test -d '+quoted+' )']
        quoted=shlex.quote(str(dest))
        create='( umask 077; mkdir -p -- '+quoted+' )'
        final=['test -d '+quoted, 'test -w '+quoted, 'test -x '+quoted]
        final += ['test ! -L '+shlex.quote(str(p)) for p in ancestors]
        # 两端允许运行；新目录默认700，已有目录保留权限但必须可写/可进入。
        checked(options+[target,' && '.join(checks+[create]+final)])
        # Only deployment files and object data; never pre-read the object tree.
        for name in ('compose.yaml', 'runtime.env', 'data'):
            source = root / name
            if source.is_symlink(): fail('同步源不能是符号链接：'+name)
            if not source.exists(): fail('缺少同步源，取消以防远端误删除：'+name)
            if (name == 'data' and not source.is_dir()) or (name != 'data' and not source.is_file()):
                fail('同步源类型异常：'+name)
        filters=['--include=/compose.yaml','--include=/runtime.env','--include=/data/***','--exclude=*']
        print('同步范围：compose.yaml、runtime.env、data/；不扫描文件内容，不传日志或任务配置。')
        # Excluded remote entries remain protected; no --delete-excluded.
        checked(['rsync','-a','--no-links','--delete','--protect-args','--chmod=Du=rwx,Dgo=,Fu=rw,Fgo=']+filters+['-e',shlex.join(options),'--',str(root)+'/',target+':'+c['destination']+'/'])
    else:
        need('rclone')
        # 只同步明确选择的一对桶；不对 S3 根路径 sync，也不删除其他桶。
        with tempfile.TemporaryDirectory(prefix=appname+'-replication-',dir='/run') as temp:
            temp=pathlib.Path(temp); os.chmod(temp,0o700)
            conf=temp/'rclone.conf'; control=temp/'ssh.sock'
            text=''
            source_endpoint=c.get('source_endpoint') if direct else None
            source_endpoint=source_endpoint or 'http://127.0.0.1:'+str(c['source_port'])
            destination_endpoint=c['destination_endpoint'] if direct else 'http://127.0.0.1:'+str(c['tunnel_port'])
            for section,prefix,endpoint in [('source','source',source_endpoint),('destination','destination',destination_endpoint)]:
                text+='['+section+']\ntype = s3\nprovider = Other\nenv_auth = false\naccess_key_id = '+c[prefix+'_access']+'\nsecret_access_key = '+c[prefix+'_secret']+'\nendpoint = '+endpoint+'\nregion = us-east-1\nforce_path_style = true\nsign_accept_encoding = false\n\n'
            conf.write_text(text); os.chmod(conf,0o600)
            def sync_bucket():
                base=['rclone','--config',str(conf)]
                src='source:'+c['source_bucket']; dst='destination:'+c['destination_bucket']
                checked(base+['lsf',src,'--max-depth','1'])
                checked(base+['mkdir',dst])
                checked(base+['sync',src,dst,'--modify-window','1s','--s3-upload-cutoff','32Mi','--s3-chunk-size','8Mi','--delete-after','--create-empty-src-dirs'])
            if direct:
                sync_bucket()
            else:
                tunnel=subprocess.Popen(options+['-M','-S',str(control),'-N','-o','ExitOnForwardFailure=yes','-L','127.0.0.1:'+str(c['tunnel_port'])+':127.0.0.1:'+str(c['remote_port']),target],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,pass_fds=(fd,))
                def stop(*unused):
                    if tunnel.poll() is None:
                        tunnel.terminate()
                        try: tunnel.wait(timeout=10)
                        except subprocess.TimeoutExpired: tunnel.kill(); tunnel.wait()
                previous={sig:signal.signal(sig,lambda s,f: sys.exit(128+s)) for sig in (signal.SIGTERM,signal.SIGINT)}
                try:
                    ready=False
                    for _ in range(100):
                        if tunnel.poll() is not None: break
                        p=subprocess.run(options+['-S',str(control),'-O','check',target],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,pass_fds=(fd,))
                        if p.returncode==0: ready=True; break
                        time.sleep(.1)
                    if not ready: fail('SSH 隧道建立失败，未执行对象删除。')
                    sync_bucket()
                finally:
                    stop()
                    for sig,handler in previous.items(): signal.signal(sig,handler)
    print('同步完成：'+name)
def tunnel_default():
    used=set()
    for app_root in (pathlib.Path('/home/docker/rustfs'),pathlib.Path('/home/docker/seaweedfs'),pathlib.Path('/home/docker/minio'),root):
        for config in app_root.glob('*/task.json'):
            if config.is_symlink() or not (config.parent/marker).is_file(): continue
            try:
                c=json.loads(config.read_text())
                if c.get('mode')=='s3' and c.get('connection','ssh')=='ssh': used.add(int(c['tunnel_port']))
            except (OSError,ValueError,KeyError,TypeError): pass
    for candidate in range(19101,65536):
        if candidate in used: continue
        with socket.socket() as sock:
            try: sock.bind(('127.0.0.1',candidate))
            except OSError: continue
        return str(candidate)
    fail('没有可用隧道端口。')

def check_tunnel_port(value):
    value=port(value)
    for app_root in (pathlib.Path('/home/docker/rustfs'),pathlib.Path('/home/docker/seaweedfs'),pathlib.Path('/home/docker/minio'),root):
        for config in app_root.glob('*/task.json'):
            if config.is_symlink() or not (config.parent/marker).is_file(): continue
            try:
                c=json.loads(config.read_text())
                if c.get('mode')=='s3' and c.get('connection','ssh')=='ssh' and int(c['tunnel_port'])==value: fail('隧道端口已被任务 '+config.parent.name+' 使用，请选择其他端口。')
            except (OSError,ValueError,KeyError,TypeError): pass
    with socket.socket() as sock:
        try: sock.bind(('127.0.0.1',value))
        except OSError: fail('隧道端口已占用，请选择其他端口。')
    return value

def local_api_default():
    fallback={'rustfs':'9100','seaweedfs':'9200','minio':'9000'}[appname]
    try:
        container_port='8333/tcp' if appname=='seaweedfs' else '9000/tcp'
        p=subprocess.run(['docker','port',appname,container_port],capture_output=True,text=True,timeout=10)
        if p.returncode==0 and p.stdout.strip():
            return str(port(p.stdout.splitlines()[0].rsplit(':',1)[-1]))
    except (OSError,subprocess.TimeoutExpired): pass
    return fallback

def verify_ssh(c):
    # 首次信任必须由用户通过独立渠道确认；不使用 StrictHostKeyChecking=no。
    need('ssh-keygen','ssh-keyscan')
    home=pathlib.Path.home()/'.ssh'; known=home/'known_hosts'
    if home.is_symlink() or known.is_symlink(): fail('拒绝符号链接 SSH 信任文件。')
    host=c['host'] if c['port']==22 else '['+c['host']+']:'+str(c['port'])
    found=subprocess.run(['ssh-keygen','-F',host,'-f',str(known)],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
    if found.returncode!=0:
        scan=subprocess.run(['ssh-keyscan','-T','10','-p',str(c['port']),'-t','ed25519,ecdsa,rsa',c['host']],capture_output=True,text=True,timeout=20)
        lines=[l for l in scan.stdout.splitlines() if l.startswith(host+' ') and len(l.split())==3 and l.split()[1] in ('ssh-ed25519','ecdsa-sha2-nistp256','ecdsa-sha2-nistp384','ecdsa-sha2-nistp521','ssh-rsa')]
        if not lines: fail('无法获取远端支持的 SSH 主机密钥，未注册任务。')
        with tempfile.TemporaryDirectory(prefix=appname+'-host-check-',dir='/run') as tmp:
            f=pathlib.Path(tmp)/'key';f.write_text('\n'.join(lines)+'\n')
            fp=subprocess.run(['ssh-keygen','-lf',str(f)],capture_output=True,text=True,check=True)
            print('远端提供的主机指纹（尚未验证）：\n'+fp.stdout.strip())
            print('请在远端可信控制台自动列出所有主机公钥指纹，核对上面扫描到的指纹：')
            print('for key in /etc/ssh/ssh_host_*_key.pub; do [ -f "$key" ] && ssh-keygen -lf "$key"; done')
            if not yes('确认已独立核验指纹完全一致，保存信任'): fail('未确认主机指纹，未注册任务。')
            home.mkdir(mode=0o700,exist_ok=True)
            fd=os.open(known,os.O_WRONLY|os.O_APPEND|os.O_CREAT|os.O_NOFOLLOW,0o600)
            with os.fdopen(fd,'w') as stream: stream.write('\n'.join(lines)+'\n')
    options=ssh_options(c)
    p=subprocess.run(options+[c['user']+'@'+c['host'],'true'],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=35)
    if p.returncode: fail('SSH 认证或主机指纹校验失败，未注册任务；检查密码、密钥、SSH端口和 known_hosts。')
    print('SSH 主机信任与认证检查通过。')

def ensure_remote_rsync(c):
    print('检查目标端rsync；已安装则复用，缺少时自动安装（仅rsync，不安装或重启RustFS）。')
    program = 'set -eu\nif command -v rsync >/dev/null 2>&1; then\n    echo REMOTE_RSYNC_READY\n    exit 0\nfi\nif [ "$(id -u)" != 0 ]; then\n    echo REMOTE_RSYNC_NEEDS_ROOT >&2\n    exit 41\nfi\nif command -v apt-get >/dev/null 2>&1; then\n    apt-get update -qq\n    DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends rsync\nelif command -v dnf >/dev/null 2>&1; then\n    dnf install -y -q rsync\nelif command -v yum >/dev/null 2>&1; then\n    yum install -y -q rsync\nelif command -v apk >/dev/null 2>&1; then\n    apk add --no-cache rsync\nelif command -v zypper >/dev/null 2>&1; then\n    zypper --non-interactive install rsync\nelse\n    echo REMOTE_PACKAGE_MANAGER_UNSUPPORTED >&2\n    exit 42\nfi\ncommand -v rsync >/dev/null 2>&1 || exit 43\nrsync --version >/dev/null\nprintf \'REMOTE_RSYNC_READY\\n\'\n'
    try:
        result = subprocess.run(ssh_options(c)+[c['user']+'@'+c['host'], 'sh -c '+shlex.quote(program)],
                                stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=600)
    except subprocess.TimeoutExpired:
        fail('远端rsync安装超时，未注册任务；请检查远端软件源及网络。')
    if result.returncode or b'REMOTE_RSYNC_READY' not in result.stdout:
        reason = ('远端非root且缺少rsync，请用root添加或手动安装' if b'REMOTE_RSYNC_NEEDS_ROOT' in result.stderr
                  else '远端包管理器不支持，请手动安装rsync' if b'REMOTE_PACKAGE_MANAGER_UNSUPPORTED' in result.stderr
                  else '远端SSH/软件源/安装校验失败（退出码 '+str(result.returncode)+'）')
        fail(reason+'；未注册任务。')
    print('目标端rsync就绪。')

def add(mode,connection='ssh'):
    if mode not in ('rsync','s3') or connection not in ('https','ssh'): fail('任务类型或连接方式无效。')
    direct=mode=='s3' and connection=='https'
    if not root.is_dir(): fail('应用目录不存在，请先安装。')
    ensure_local_deps('flock','crontab','rsync' if mode=='rsync' else 'rclone',
                      *(() if direct else ('ssh','ssh-keygen','ssh-keyscan')))
    fd=acquire()
    allocation_fd=os.open('/run/lock/object-replication-allocation.lock',os.O_RDWR|os.O_CREAT|os.O_NOFOLLOW,0o600)
    fcntl.flock(allocation_fd,fcntl.LOCK_EX)
    if not root.is_dir(): fail('应用目录不存在，请先安装。')
    old=cron_read()
    name=ask('任务名称（英文小写安全名称）：' if mode=='rsync' else '任务名称（小写安全名称）：'); p=taskpath(name)
    if p.exists(): fail('同名目录已存在，拒绝覆盖。')
    c={'version':1,'mode':mode,'interval':interval_input()}
    if c['interval'] in ('3d','5d','7d'):
        c['schedule_anchor']=datetime.date.today().isoformat()
        print('多日任务按本机日期每'+interval_label(c)+'零点触发，以今天为周期基准。')
    if mode=='s3': c['connection']=connection
    if not direct:
        print('严格校验 SSH 主机密钥；首次连接会显示指纹供独立核验确认。')
        c.update(host=ask('远端 SSH 主机 IP (例如：1.1.1.1)：' if mode=='rsync' else '远端 SSH 主机：'),user=ask('SSH 用户（回车默认 root）：',default='root'),port=ask('SSH 端口（回车默认 22）：',default='22'))
        auth=ask('SSH 认证：1. 密钥  2. 密码（回车 1）：',default='1')
        if auth=='1':
            c['auth']='key'; c['key']=ask('本机私钥绝对路径（600，应用目录外）：')
        elif auth=='2':
            ensure_local_deps('sshpass')
            c['auth']='password'; c['ssh_password']=ask('SSH 密码（隐藏输入）：',True)
            print('密码认证需在本机保存密码（权限600）；任务目录不会传送。' if mode=='rsync' else '密码认证需在本机任务配置中保存密码（权限600）；任务目录不会通过 rsync 传送。')
        else: fail('认证选项无效。')
    if mode=='rsync':
        c['destination']=destination_path_input()
    else:
        source_default=local_api_default()
        if direct:
            print('请输入 S3 API HTTPS 地址，不是管理控制台；保留证书校验。源端回车使用当前本地容器 API。')
            c['source_endpoint']=ask('源 HTTPS S3 API URL（可选，回车本地 http://127.0.0.1:'+source_default+'）：')
            if not c['source_endpoint']: c['source_port']=int(source_default)
            c['destination_endpoint']=destination_url_input()
        else:
            default={'rustfs':'9100','seaweedfs':'9200','minio':'9000'}[appname]
            tunnel_port_default=tunnel_default()
            print('本地 API 默认值按当前容器映射读取；远端端口请按远端实际部署确认。')
            c.update(source_port=ask('本地回环 S3 API 端口（回车默认 '+source_default+'）：',default=source_default),remote_port=ask('远端回环 S3 API 端口（回车默认 '+default+'）：',default=default),tunnel_port=ask('本地隧道空闲端口（自动检测，回车默认 '+tunnel_port_default+'，可手动指定）：',default=tunnel_port_default))
            c['tunnel_port']=check_tunnel_port(c['tunnel_port'])
        c['source_bucket']=ask('源桶名：')
        c['destination_bucket']=ask('目标桶名（回车默认与源桶名一致）：',default=c['source_bucket'])
        for k,label in [('source_access','本地 Access Key'),('source_secret','本地 Secret Key'),('destination_access','目标 Access Key'),('destination_secret','目标 Secret Key')]: c[k]=ask(label+'（隐藏输入）：',True)
        print('范围：仅此源桶 → 此目标桶，目标桶内多余对象会删除；不删除其他桶。不复制完整 IAM、历史版本或服务器配置。HTTPS 直连保持证书校验；SSH 模式经回环隧道；异步同步并非实时/原子备份。')
    validate(c)
    if not direct:
        if mode!='rsync': print('密码认证不代表自动信任远端；SSH 主机指纹必须核验。')
        print('请在远端服务器控制台执行：')
        print('for key in /etc/ssh/ssh_host_*_key.pub; do [ -f "$key" ] && ssh-keygen -lf "$key"; done')
        print('将结果与接下来显示的指纹核对；已有信任时直接检查登录。')
        ask('按回车继续核验 SSH 主机指纹与认证：')
        verify_ssh(c)
    if mode == 'rsync':
        if not yes('确认检查远端依赖，缺少rsync时允许自动安装（不修改存储服务）'):
            print('已取消，未检查或安装远端依赖，未注册任务。'); return
        ensure_remote_rsync(c)
    if not yes(('确认远端删除范围、权限及在线覆盖风险' if mode=='rsync' else '确认远端删除范围与权限')+'，注册每'+interval_label(c)+'任务'): print('已取消'); return
    os.mkdir(p,0o700)
    try:
        for filename,content in [(marker,appname+' replication v1\n'),('task.json',json.dumps(c,ensure_ascii=False)+'\n')]:
            f=os.open(p/filename,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
            with os.fdopen(f,'w') as stream: stream.write(content)
        cron_set(old,name,True)
    except BaseException:
        # 写 cron 后回读失败时保留配置，避免产生无配置的已注册任务。
        print('注册未完全验证，配置保留供检查：'+str(p),file=sys.stderr); raise
    print('任务已注册并回读验证：'+name+'（每'+interval_label(c)+'；本次不执行同步）')
    print('不保存传送日志；可在子菜单选择立即运行，查看现场成功或错误提示。')
def stop_and_lock_task(name):
    path='/run/lock/'+appname+'-replication-'+name+'.lock'
    fd=os.open(path,os.O_RDWR|os.O_CREAT|os.O_NOFOLLOW,0o600)
    try:
        fcntl.flock(fd,fcntl.LOCK_EX|fcntl.LOCK_NB); return fd
    except BlockingIOError: pass
    listing=subprocess.run(['lslocks','--json','-o','PID,PATH'],capture_output=True,text=True,check=True)
    holders={int(r['pid']) for r in json.loads(listing.stdout).get('locks',[]) if r.get('path')==path}
    if not holders:
        os.close(fd);fail('无法确定任务锁持有者；调度已暂停，未删除配置。')
    children={};identities={}
    for entry in pathlib.Path('/proc').iterdir():
        if not entry.name.isdigit():continue
        try:
            text=(entry/'stat').read_text(); fields=text[text.rfind(')')+2:].split()
            pid=int(entry.name);parent=int(fields[1]);identities[pid]=fields[19]
            children.setdefault(parent,[]).append(pid)
        except (OSError,ValueError,IndexError):continue
    targets=[]
    def collect(pid):
        for child in children.get(pid,[]):collect(child)
        if pid!=os.getpid():targets.append(pid)
    for pid in holders:collect(pid)
    def send(sig):
        for pid in set(targets):
            try:
                text=pathlib.Path('/proc/'+str(pid)+'/stat').read_text()
                if text[text.rfind(')')+2:].split()[19]==identities.get(pid):os.kill(pid,sig)
            except (OSError,IndexError):pass
    send(signal.SIGTERM)
    for tick in range(150):
        try:
            fcntl.flock(fd,fcntl.LOCK_EX|fcntl.LOCK_NB);return fd
        except BlockingIOError:
            if tick==99:send(signal.SIGKILL)
            time.sleep(.1)
    os.close(fd)
    fail('任务仍占锁（可能等待磁盘I/O）；调度已暂停，配置保留。请等待进程退出后再删除。')

def delete(name,locked=False):
    fd=None if locked else acquire()
    load(name); old=cron_read()
    if not yes('停止该任务及子进程并删除配置/cron，不删除本地和远端数据：'+name): print('已取消'); return
    cron_set(old,name,False)
    taskfd=stop_and_lock_task(name)
    p=taskpath(name)
    (p/'task.json').unlink(); (p/marker).unlink()
    try: p.rmdir()
    except OSError: print('目录有其他文件，保留目录，仅移除托管配置。')
    print('任务已删除；远端数据未操作。')
os.umask(0o077)
if action=='has-tasks': sys.exit(0 if tasks() else 1)
elif action=='list': listing(args[0] if args else None,args[1] if len(args)>1 else None)
elif action=='reconcile': reconcile_cron()
elif action=='run':
    if len(args) not in (1,2) or (len(args)==2 and args[1]!='--scheduled'): fail('用法：--task 名称 [--scheduled]')
    run(args[0],scheduled=len(args)==2)
elif action=='add': add(args[0],args[1]) if len(args)>1 else add(args[0])
elif action=='delete': delete(args[0])
elif action=='delete-number': delete_number(args[0],args[1]) if len(args)>1 else delete_number(args[0])
elif action=='run-number': run_number(args[0],args[1]) if len(args)>1 else run_number(args[0])
else: fail('未知任务动作。')
PY
}
find_replication_tasks() { replication has-tasks; }
install_rclone() {
    if command -v rclone >/dev/null 2>&1; then
        echo "rclone 已安装：$(command -v rclone)"
        rclone version
        return 0
    fi
    if command -v apt-get >/dev/null 2>&1; then
        apt-get update && apt-get install -y --no-install-recommends rclone || return 1
    elif command -v dnf >/dev/null 2>&1; then
        dnf install -y rclone || return 1
    elif command -v yum >/dev/null 2>&1; then
        yum install -y rclone || return 1
    elif command -v apk >/dev/null 2>&1; then
        apk add rclone || return 1
    else
        echo "未找到支持的包管理器，请手动安装 rclone。"; return 1
    fi
    command -v rclone >/dev/null && rclone version || return 1
    echo "rclone 安装完成（系统工具，两个脚本共用）。"
}
uninstall_rclone() {
    echo "将卸载系统 rclone，RustFS/SeaweedFS 的 S3 同步任务会无法执行。"
    echo "不删除存储数据、同步任务配置和 rclone 用户配置。"
    confirm || { echo "已取消"; return 0; }
    if command -v dpkg-query >/dev/null 2>&1 && dpkg-query -W -f='${Status}' rclone 2>/dev/null | grep -qx 'install ok installed'; then
        apt-get remove -y rclone || return 1
    elif command -v rpm >/dev/null 2>&1 && rpm -q rclone >/dev/null 2>&1; then
        if command -v dnf >/dev/null 2>&1; then dnf remove -y rclone || return 1
        else yum remove -y rclone || return 1; fi
    elif command -v apk >/dev/null 2>&1 && apk info -e rclone >/dev/null 2>&1; then
        apk del rclone || return 1
    elif command -v rclone >/dev/null 2>&1; then
        echo "rclone 非本脚本支持的系统包安装，不自动删除：$(command -v rclone)"; return 1
    else
        echo "rclone 未安装。"; return 0
    fi
    if command -v rclone >/dev/null 2>&1; then
        echo "系统包已移除，但 PATH 中仍有其他 rclone：$(command -v rclone)"; return 1
    fi
    echo "rclone 已卸载，任务与数据保留。"
}

replication_menu() {
    local mode="$1" connection="${2:-}" choice task
    if [ "$mode" = s3 ] && [ -z "$connection" ]; then connection=https; fi
    while true; do
        [ -t 1 ] && [ "${TERM:-dumb}" != dumb ] && clear
        echo "=================================="
        if [ "$mode" = rsync ]; then echo "SSH/rsync 镜像传送"; else echo "S3 API 异步同步（单桶映射）"; fi
        replication list "$mode" ${connection:+"$connection"} || return 1
        if [ "$mode" = rsync ]; then
            echo "1. 添加 SSH 隧道 任务"
        else
            echo "1. 添加 S3 API 任务"
        fi
        echo "2. 删除任务（仅配置/cron）"
        echo "3. 列出任务"
        echo "4. 立即运行已有任务"
        echo "8. 安装 rclone"
        echo "9. 卸载 rclone（需 yes 确认）"
        echo "0. 返回"
        IFS= read -r -p "请输入选项：" choice || return 0
        case "$choice" in
            1)
                if [ "$mode" = s3 ]; then replication add s3 https 3<&0
                else replication add "$mode" ${connection:+"$connection"} 3<&0; fi
                ;;
            2) replication delete-number "$mode" ${connection:+"$connection"} 3<&0 ;;
            3) replication list "$mode" ${connection:+"$connection"} ;;
            4) replication run-number "$mode" ${connection:+"$connection"} 3<&0 ;;
            8) install_rclone ;;
            9) uninstall_rclone ;;
            0) return 0 ;;
            *) echo "无效选项" ;;
        esac
        pause || return 0
    done
}
uninstall() {
    local names container_id='' ownership unit="/etc/systemd/system/$NAME-runtime-log.service" endpoint
    if find_replication_tasks; then
        echo "请先在同步子菜单删除全部任务，以移除对应 cron，再卸载。"; return 1
    fi
    if installed; then
        require_docker || return 1
        echo "将删除 RustFS 容器及 Compose 管理的网络，并停止本脚本专属日志接收器（不改已有 cron）；保留 $APP_DIR 本地数据和配置、/home 备份及 Docker。"
        confirm || { echo "已取消"; return 0; }
        compose down || return 1
        stop_runtime_logger || return 1
        echo "已卸载，本地数据和配置目录已保留：$APP_DIR；备份保留。"
        return 0
    fi

    echo '安装配置缺失，改为清理可确认归属的 RustFS 残留。'
    if command -v docker >/dev/null 2>&1; then
        endpoint=$(docker context inspect --format '{{.Endpoints.docker.Host}}') || return 1
        if [[ "$endpoint" != unix://* || -n "${DOCKER_HOST:-}" ]]; then
            echo '残留清理仅支持本机 Unix socket Docker，未清理。'; return 1
        fi
        names=$(docker ps -a --no-trunc --filter "name=^/$NAME\$" --format '{{.ID}}') || {
            echo '无法查询 Docker 容器，未清理；请先检查 Docker 服务。'; return 1;
        }
        if [ -n "$names" ]; then
            [[ "$names" =~ ^[a-f0-9]{64}$ ]] || { echo '无法唯一确认容器，未清理。'; return 1; }
            container_id=$names
            ownership=$(docker inspect --format '{{index .Config.Labels "com.docker.compose.project"}}|{{index .Config.Labels "com.docker.compose.service"}}|{{range .Mounts}}{{if and (eq .Type "bind") (eq .Destination "/data")}}{{.Source}}{{end}}{{end}}' "$container_id") || return 1
            if [ "$ownership" != "$NAME|$NAME|$APP_DIR/data" ]; then
                echo "同名容器不符合本脚本的 Compose 项目和数据挂载，拒绝删除。"; return 1
            fi
        fi
    fi
    if [ -z "$container_id" ] && [ ! -e "$unit" ] && [ ! -L "$unit" ]; then
        echo '未发现可清理的 RustFS 容器或专属日志服务。'; return 0
    fi
    echo '只删除确认归属的 RustFS 容器，并停止及禁用本脚本的专属日志服务。不会动数据、网络、卷、镜像、Docker 或 cron。'
    confirm || { echo "已取消"; return 0; }
    if [ -n "$container_id" ]; then
        docker rm -f "$container_id" || return 1
        names=$(docker ps -a --no-trunc --filter "id=$container_id" --format '{{.ID}}') || return 1
        [ -z "$names" ] || { echo '未能验证容器已删除。'; return 1; }
    fi
    stop_runtime_logger || return 1
    echo 'RustFS 残留清理完成；未删除本地数据、备份或共享资源。'
}

change_credentials() (
    local access secret answer saved attempted=0
    installed || { echo '尚未安装'; return 1; }
    require_docker || return 1
    if [ "$(docker inspect -f '{{.State.Running}}' "$NAME" 2>/dev/null)" != true ]; then
        echo '请先启动 RustFS，再修改账号与密钥。'; return 1
    fi
    if [ -L "$APP_DIR/compose.yaml" ] || [ -L "$APP_DIR/runtime.env" ]; then
        echo '拒绝修改符号链接配置。'; return 1
    fi
    IFS= read -r -p '请输入新账号（字母或数字）：' access || { echo '已取消'; return 0; }
    if [[ ! "$access" =~ ^[a-zA-Z0-9]+$ ]]; then echo '账号格式无效。'; return 1; fi
    IFS= read -rs -p '请输入新密钥（字母、数字、下划线或连字符）：' secret || { echo; echo '已取消'; return 0; }
    echo
    if [[ ! "$secret" =~ ^[a-zA-Z0-9_-]+$ ]] || [ "$secret" = "$access" ]; then echo '密钥格式无效，且不能与账号相同。'; return 1; fi
    echo '确认后会短暂重建 RustFS 容器；使用旧凭据的 S3 客户端和同步任务需改用新凭据。'
    if [ -t 1 ] && [ "${TERM:-dumb}" != dumb ]; then
        printf '\033[33m修改当前的账号与密钥\033[0m\n'
    else
        echo '修改当前的账号与密钥'
    fi
    printf '%s' '请输入yes确认其他输入默认取消：'
    IFS= read -r answer && [ "$answer" = yes ] || { echo '已取消'; return 0; }

    umask 077
    saved=$(mktemp -d "${TMPDIR:-/var/tmp}/rustfs-credentials.XXXXXXXX") || return 1
    if ! cp -p "$APP_DIR/compose.yaml" "$saved/compose.yaml" || ! cp -p "$APP_DIR/runtime.env" "$saved/runtime.env"; then
        discard_logging_rollback "$saved"
        echo '无法暂存原配置，未修改。'; return 1
    fi
    if python3 - "$APP_DIR" "$NAME" 3< <(printf '%s\0' "$access" "$secret") <<'PYCREDENTIALS'
import json, os, re, subprocess, sys, tempfile
from pathlib import Path

root, name = Path(sys.argv[1]), sys.argv[2]
keys = ('RUSTFS_ACCESS_KEY', 'RUSTFS_SECRET_KEY')
values = dict(zip(keys, os.fdopen(3, 'rb').read().decode('ascii').split('\0')))
compose = root / 'compose.yaml'
runtime = root / 'runtime.env'
cmd = ['docker', 'compose', '-p', name, '-f', str(compose), 'config', '--format', 'json']

def config(*flags):
    return json.loads(subprocess.check_output(cmd + list(flags), stderr=subprocess.DEVNULL))

def write(path, data):
    fd, tmp = tempfile.mkstemp(dir=root, prefix='.credentials-stage-')
    try:
        with os.fdopen(fd, 'wb') as f:
            f.write(data)
        os.replace(tmp, path)
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)

try:
    expected = config()
    expected['services'][name].setdefault('environment', {}).update(values)
    source = config('--no-env-resolution', '--no-interpolate')
    service = source['services'][name]
    env = service.get('environment', {})
    for key in keys:
        env.pop(key, None)
    files = service.setdefault('env_file', [])
    if not any(Path(entry['path'] if isinstance(entry, dict) else entry) == runtime for entry in files):
        files.append({'path': str(runtime), 'required': True})
    lines = runtime.read_bytes().splitlines(keepends=True)
    key_line = re.compile(rb'^\s*(?:export\s+)?(?:RUSTFS_ACCESS_KEY|RUSTFS_SECRET_KEY)(?:\s*[:=]|\s*$)')
    text = b''.join(line for line in lines if not key_line.match(line))
    if text and not text.endswith(b'\n'):
        text += b'\n'
    text += ''.join(f'{key}={values[key]}\n' for key in keys).encode('ascii')
    write(runtime, text)
    write(compose, (json.dumps(source, ensure_ascii=False, indent=2) + '\n').encode('utf-8'))
    resolved = config()
    # Compose may retain the env_file declaration alongside the resolved environment.
    for item in (expected, resolved):
        item['services'][name].pop('env_file', None)
    if resolved != expected:
        raise ValueError('resolved configuration changed unexpectedly')
except (OSError, ValueError, TypeError, KeyError, subprocess.CalledProcessError):
    sys.exit('凭据配置校验失败，未重建容器。')
PYCREDENTIALS
    then
        attempted=1
        if compose up -d --no-deps --pull never --force-recreate "$NAME" && healthy &&
            python3 - "$NAME" 3< <(printf '%s\0' "$access" "$secret") <<'PYVERIFYCREDENTIALS'
import json, os, subprocess, sys
try:
    access, secret, _ = os.fdopen(3, 'rb').read().decode('ascii').split('\0')
    container = json.loads(subprocess.check_output(['docker', 'inspect', sys.argv[1]], stderr=subprocess.DEVNULL))[0]
    env = dict(entry.split('=', 1) for entry in container['Config']['Env'])
    if (env.get('RUSTFS_ACCESS_KEY'), env.get('RUSTFS_SECRET_KEY')) != (access, secret):
        raise ValueError('credentials mismatch')
except (OSError, ValueError, KeyError, IndexError, subprocess.CalledProcessError):
    sys.exit('容器新凭据回读失败。')
PYVERIFYCREDENTIALS
        then
            discard_logging_rollback "$saved" || return 1
            echo '账号与密钥已修改，容器已加载新凭据。'
            return 0
        fi
    fi
    if ! cp -p "$saved/compose.yaml" "$APP_DIR/compose.yaml" || ! cp -p "$saved/runtime.env" "$APP_DIR/runtime.env"; then
        echo "恢复原配置失败，请从 $saved 手动恢复。" >&2; return 1
    fi
    if [ "$attempted" -eq 1 ] && ! { compose up -d --no-deps --pull never --force-recreate "$NAME" && healthy; }; then
        echo "原配置已恢复，但旧容器未恢复正常，请检查：$saved" >&2; return 1
    fi
    discard_logging_rollback "$saved"
    echo '修改失败，已恢复原配置。' >&2
    return 1
)

main() {
    [ "$(id -u)" -eq 0 ] || { echo "请以 root 运行"; return 1; }
    for tool in python3 openssl; do command -v "$tool" >/dev/null || { echo "缺少依赖：$tool"; return 1; }; done
    replication reconcile || echo "定时任务检查失败，请检查 cron 或任务配置；未宣称修复。"
    while true; do
        [ -t 1 ] && [ "${TERM:-dumb}" != dumb ] && clear
        echo "=================================="
        echo "        RustFS 管理脚本"
        echo "单机 Docker S3 对象存储，与 MinIO 独立"
        echo "开源地址："
        echo "https://github.com/rustfs/rustfs"
        echo "=================================="
        replication list
        echo "1. 安装（默认端口 网页9101/API9100）"
        echo "2. 更新"
        echo "3. SSH/rsync 镜像传送"
        echo "4. S3 API 异步同步"
        echo "5. 状态与地址"
        echo "6. 查看日志"
        echo "9. 卸载"
        if [ -t 1 ] && [ "${TERM:-dumb}" != dumb ]; then
            printf '\033[33m10. 修改账号与密钥\033[0m\n'
        else
            echo "10. 修改账号与密钥"
        fi
        echo "21. 自己安装zaixiangjian/rustfs:latest"
        echo "22. 从zaixiangjian更新"
        echo "23. 登录 Docker Hub"
        echo "24. 打上标签推送到zaixiangjian/rustfs:latest"
        echo "0. 退出"
        read -r -p "请输入选项：" choice || break
        case "$choice" in
            1) install ;;
            2) update ;;
            3) replication_menu rsync ;;
            4) replication_menu s3 ;;
            5) docker ps -a --filter name='^/rustfs$'; addresses ;;
            6) if [ -f "$APP_DIR/logs/1.log" ]; then
                   echo "stdout（最新）："; tail -n 100 -- "$APP_DIR/logs/1.log"
                   echo "stderr（最新，包含警告）："; tail -n 100 -- "$APP_DIR/logs/${NAME}1.log"
               else docker logs --tail 100 "$NAME"; fi ;;
            9) uninstall ;;
            10) change_credentials ;;
            21) install_custom_image ;;
            22) update_custom_image ;;
            23) login_docker_hub ;;
            24) push_custom_image ;;
            0) echo "已退出"; return 0 ;;
            *) echo "无效选项" ;;
        esac
        pause || break
    done
}
if [[ "${BASH_SOURCE[0]}" = "$0" ]]; then
    case "${1:-}" in
        --task) if [ "$#" -eq 2 ]; then replication run "$2"; elif [ "$#" -eq 3 ] && [ "$3" = --scheduled ]; then replication run "$2" --scheduled; else exit 1; fi ;;
        --list-safe) [ "$#" -eq 1 ] && replication list ;;
        "") main ;;
        *) echo "用法：$0 [--task 名称 | --list-safe]" >&2; exit 1 ;;
    esac
fi
