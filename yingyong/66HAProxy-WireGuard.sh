#!/bin/bash
# 只在这里改新增配置的默认值；不改变已经保存或生效的配置。
ZHONGZHUAN_DIR=/home/docker/HAProxy-WireGuard/zhongzhuan
NEIWANG_DIR=/home/docker/HAProxy-WireGuard/neiwang
HAPROXY_PUBLIC_PORT=2096
HOME_HTTPS_PORT=8443
WG_LISTEN_PORT=51820
RELAY_WG_IP=10.77.0.1
HOME_WG_IP=10.77.0.2

# Bash 新进程通过 FD 3 把终端或管道输入交给内置的管理程序。
if [[ ${BASH_SOURCE[0]} != "$0" ]]; then return 0; fi
first_choice=
if ! command -v python3 >/dev/null 2>&1; then
    if (( EUID != 0 )) || ! command -v apt-get >/dev/null 2>&1 || [[ ! -d /run/systemd/system ]]; then
        printf '%s\n' '缺少 python3。自动补装要求以 root 在 Debian/Ubuntu + systemd 上运行。' >&2
        exit 1
    fi
    supported=
    while IFS= read -r line; do
        case "$line" in ID=debian|ID=ubuntu|'ID="debian"'|'ID="ubuntu"') supported=yes ;; esac
    done < /etc/os-release
    if [[ $supported != yes ]]; then
        printf '%s\n' '仅支持 Debian/Ubuntu + systemd。' >&2
        exit 1
    fi
    printf '%s\n' '未安装 python3，请选择本机用途：' '1. 安装中转 HAProxy 和 WireGuard' '2. 更新中转 HAProxy-WireGuard' '21. 安装内网 WireGuard' '22. 更新内网 WireGuard' '0. 返回上一级'
    printf '%s' '请输入你的选择：'
    if ! IFS= read -r first_choice; then exit 0; fi
    case "$first_choice" in
        1|2) printf '%s\n' '中转：按需补装 Python 3；然后检查 haproxy、wireguard-tools、iproute2、procps。' ;;
        21|22) printf '%s\n' '内网：按需补装 Python 3；然后检查 wireguard-tools、iproute2。' ;;
        0) printf '%s\n' '已退出'; exit 0 ;;
        *) printf '%s\n' '无效的选择。未安装软件。'; exit 1 ;;
    esac
    case "$first_choice" in
        2|22)
            primary_ready=
            primary_packages=(wireguard-tools)
            [[ $first_choice != 2 ]] || primary_packages+=(haproxy)
            for pkg in "${primary_packages[@]}"; do
                if [[ $(dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null) == 'install ok installed' ]]; then
                    primary_ready=yes
                    break
                fi
            done
            if [[ $primary_ready != yes ]]; then
                if [[ $first_choice == 2 ]]; then install_choice=1; else install_choice=21; fi
                printf '还未安装对应软件，请先使用菜单 %s 安装。\n' "$install_choice"
                exit 0
            fi ;;
    esac
    printf '%s\n' 'APT 可能启动或重启发行版服务；不会修改本工具的对接配置。'
    printf '%s' '请输入 yes 确认执行，否则退出：'
    if ! IFS= read -r answer || [[ $answer != yes ]]; then printf '%s\n' '已取消。'; exit 0; fi
    if ! apt-get update </dev/null || ! apt-get --no-remove install --no-install-recommends -y python3 </dev/null || ! command -v python3 >/dev/null 2>&1; then
        printf '%s\n' 'python3 补装或可用性检查失败。' >&2
        exit 1
    fi
fi

if ! python3 -I -c 'import sys; sys.exit(sys.version_info < (3, 9))'; then
    printf '%s\n' '本脚本要求可用的 Python 3.9 或更高版本。' >&2
    exit 1
fi
umask 077
exec python3 -I - "$ZHONGZHUAN_DIR" "$NEIWANG_DIR" "$HAPROXY_PUBLIC_PORT" "$HOME_HTTPS_PORT" "$WG_LISTEN_PORT" "$RELAY_WG_IP" "$HOME_WG_IP" "$first_choice" 3<&0 <<'PY_MANAGER'
import base64
import contextlib
import datetime
import fcntl
import grp
import ipaddress
import json
import os
import pwd
from pathlib import Path
import re
import shutil
import socket
import stat
import subprocess
import sys
import tempfile
import unicodedata
import uuid

os.dup2(3, 0)
os.close(3)
sys.stdin = open(0, encoding='utf-8', errors='replace', closefd=False)
TTY = sys.stdout.isatty() and os.environ.get('TERM', 'dumb') != 'dumb'
LINE = '=' * 34
DASH = '-' * 24
UNITDIR = Path('/etc/systemd/system')
LOCKDIR = Path('/run/lock/haproxy-wireguard66')
DIRS = dict(zip(('relay', 'home'), map(Path, sys.argv[1:3])))
PUB, HOME, UDP, RELAY_IP, HOME_IP, FIRST_CHOICE = sys.argv[3:]
ROLE = {'relay': '中转', 'home': '内网'}
IFACE = {'relay': 'wg66-relay', 'home': 'wg66-home'}
WG_UNIT = {role: 'haproxy-wg66-' + role + '.service' for role in ROLE}
HA_UNIT = 'haproxy-wg66-tcp.service'
HA_USER, HA_GROUP = 'haproxy', 'haproxy'
OWNER = '# 66HAProxy-WireGuard.sh managed v1\n'
PACKAGES = {'relay': ('haproxy', 'wireguard-tools'), 'home': ('wireguard-tools',)}
TOOLS = {'wireguard-tools': ('wg', 'wg-quick'), 'haproxy': ('haproxy',),
         'iproute2': ('ip', 'ss'), 'procps': ('ps',), 'python3': ('python3',)}
DEPENDENCIES = {'relay': ('iproute2', 'procps', 'python3'), 'home': ('iproute2', 'python3')}
PUBLIC_ADDRESS_CACHE = None


class Failure(Exception):
    pass


def run(args, *, data=None, seconds=25, quiet=True, check=True):
    kwargs = {'input': data} if data is not None else {'stdin': subprocess.DEVNULL}
    try:
        p = subprocess.run(args, text=True, stdout=subprocess.PIPE if quiet else None,
                           stderr=subprocess.PIPE if quiet else None, timeout=seconds, **kwargs)
    except subprocess.TimeoutExpired as e:
        raise Failure(f'{args[0]} 执行超时。') from e
    except OSError as e:
        raise Failure(f'无法执行 {args[0]}：{e.strerror}') from e
    if check and p.returncode:
        # wg 的配置错误输出有可能包含私钥，永不转印命令的 stderr。
        raise Failure(f'{" ".join(args[:2])} 执行失败（退出码 {p.returncode}）。')
    return p


def ask(label, default=None):
    print(label + (f'（回车默认 {default}）' if default is not None else '') + '：', end='', flush=True)
    value = sys.stdin.readline()
    if not value:
        raise EOFError
    value = value.removesuffix('\n')
    return default if value == '' and default is not None else value


def yes(label):
    return ask(label) == 'yes'


def pause():
    ask('按回车继续...')


def width(value):
    return sum(2 if unicodedata.east_asian_width(ch) in 'WF' else 1 for ch in value)


def clear():
    if TTY:
        print('\033[H\033[2J', end='')


def title(label, intro=None):
    print(LINE)
    print(' ' * max(0, (len(LINE) - width(label)) // 2) + label)
    if intro:
        print(intro)
    print(LINE)


def port(value, avoid=()):
    value = str(value)
    if not re.fullmatch(r'[0-9]{1,5}', value) or not 1 <= int(value) <= 65535:
        raise Failure('端口必须是 1–65535 的整数。')
    n = int(value)
    if n in avoid:
        raise Failure(f'端口 {n} 保留给现有 Web 服务，请选其他端口。')
    return n


def ip(value):
    try:
        a = ipaddress.IPv4Address(value)
        if not (a in ipaddress.IPv4Network('10.0.0.0/8') or
                a in ipaddress.IPv4Network('172.16.0.0/12') or
                a in ipaddress.IPv4Network('192.168.0.0/16')):
            raise ValueError
        return str(a)
    except ValueError as e:
        raise Failure('隧道 IP 必须是有效的私有 IPv4 地址，不带 /32。') from e


def hostname(value):
    try:
        return str(ipaddress.ip_address(value.strip('[]')))
    except ValueError:
        if not re.fullmatch(r'(?=.{1,253}\Z)(?:[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)+[A-Za-z](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?', value):
            raise Failure('请输入有效的中转公网 IP 或域名，不带协议或端口。')
        return value.lower()


def endpoint(host, n):
    return f'[{host}]:{n}' if ':' in host else f'{host}:{n}'


def key(value):
    try:
        raw = base64.b64decode(value, validate=True)
        if len(raw) != 32 or not any(raw) or base64.b64encode(raw).decode() != value:
            raise ValueError
        return value
    except (ValueError, TypeError) as e:
        raise Failure('无效的 WireGuard 密钥格式。请粘贴对方公钥。') from e


def remark(value):
    if not value.strip() or len(value) > 32 or any(unicodedata.category(c).startswith('C') for c in value):
        raise Failure('备注不能为空，最多 32 字，不允许控制字符。')
    return value.strip()


def directory(path, create=False, private=False):
    if not path.is_absolute() or '..' in path.parts or path == Path('/'):
        raise Failure('配置目录必须是安全的绝对路径。')
    cur = Path('/')
    for part in path.parts[1:]:
        cur /= part
        try:
            st = cur.lstat()
        except FileNotFoundError:
            if not create:
                return False
            cur.mkdir(mode=0o700, exist_ok=True)
            st = cur.lstat()
        # /run/lock 可由系统设置为 sticky；锁本身在本工具的 root 专用子目录。
        sticky_lock = cur == Path('/run/lock') and bool(st.st_mode & stat.S_ISVTX)
        if not stat.S_ISDIR(st.st_mode) or st.st_uid or (st.st_mode & 0o022 and not sticky_lock):
            raise Failure(f'目录不安全或不是 root 所有：{cur}')
        if private and cur == path and st.st_mode & 0o077:
            raise Failure(f'目录权限应为 0700：{cur}')
    return True


def readfile(path, private=False):
    if not directory(path.parent, private=private):
        return None
    try:
        st = path.lstat()
    except FileNotFoundError:
        return None
    if not stat.S_ISREG(st.st_mode) or st.st_uid or st.st_nlink != 1 or st.st_mode & (0o077 if private else 0o022):
        raise Failure(f'拒绝读取不安全文件：{path}')
    if st.st_size > 1024 * 1024:
        raise Failure(f'文件超出管理大小：{path}')
    return path.read_text(encoding='utf-8')


def put(path, text, mode=0o600):
    old = readfile(path, private=(path.parent in DIRS.values()))
    if old == text:
        return
    if text is None:
        if old is not None:
            path.unlink()
        return
    fd, tmp = tempfile.mkstemp(prefix='.wg66-', dir=path.parent)
    try:
        with os.fdopen(fd, 'w', encoding='utf-8') as out:
            os.fchmod(out.fileno(), mode)
            out.write(text)
            out.flush()
            os.fsync(out.fileno())
        os.replace(tmp, path)
    finally:
        Path(tmp).unlink(missing_ok=True)


@contextlib.contextmanager
def locked(role):
    if os.geteuid() != 0:
        raise Failure('此操作需要 root。')
    directory(LOCKDIR, create=True, private=True)
    fd = os.open(LOCKDIR / (role + '.lock'), os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW | os.O_NONBLOCK, 0o600)
    try:
        st = os.fstat(fd)
        if st.st_uid or not stat.S_ISREG(st.st_mode) or st.st_nlink != 1 or st.st_mode & 0o077:
            raise Failure('锁文件不安全。')
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError as e:
            raise Failure('该角色正在执行其他操作。') from e
        yield
    finally:
        os.close(fd)


def site_domain(value):
    if not isinstance(value, str) or not re.fullmatch(
        r'(?=.{1,253}\Z)(?:[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)+[A-Za-z](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?', value
    ):
        raise Failure('请输入网站域名（不含协议、端口或通配符；国际域名请用 Punycode）。')
    return value.lower()


def validate(role, rows):
    if not isinstance(rows, list) or len(rows) > 128:
        raise Failure('配置列表格式错误或超过 128 条。')
    names, keys, ips, ids = set(), set(), set(), set()
    listeners = {}
    optional = {'id', 'domain'} if role == 'relay' else {'id'}
    fields = ('name', 'key', 'peer', 'local', 'public', 'backend') if role == 'relay' else (
        'name', 'key', 'peer', 'local', 'host', 'udp', 'backend')
    for row in rows:
        if not isinstance(row, dict) or set(row) - optional != set(fields):
            raise Failure('配置条目字段不正确。')
        if 'id' in row:
            ident = row['id']
            if not isinstance(ident, str) or not re.fullmatch(r'[0-9a-f]{32}', ident) or ident in ids:
                raise Failure('配置 ID 无效或重复。')
            ids.add(ident)
        name, pubkey, peer, local = remark(row['name']), key(row['key']), ip(row['peer']), ip(row['local'])
        port(row['backend'])
        if peer == local or name in names:
            raise Failure('对端与本机隧道 IP 不能相同，备注名也不能重复。')
        names.add(name)
        if role == 'relay':
            listen = port(row['public'], (80, 443))
            if peer in ips or pubkey in keys or local != rows[0]['local']:
                raise Failure('内网 IP、公钥必须各自唯一；中转隧道 IP 必须一致。')
            domain = site_domain(row['domain']) if 'domain' in row else None
            group = listeners.setdefault(listen, set())
            if group and (domain is None or None in group):
                raise Failure(f'公网 TCP {listen} 要共用，请为该端口的每条配置填写网站域名。')
            if domain in group:
                raise Failure(f'公网 TCP {listen} 下网站域名 {domain} 重复。')
            ips.add(peer)
            keys.add(pubkey)
            group.add(domain)
        else:
            hostname(row['host'])
            port(row['udp'])
    if role == 'relay' and rows and rows[0]['local'] in ips:
        raise Failure('中转隧道 IP 与内网对端冲突。')


def profiles(role):
    txt = readfile(DIRS[role] / 'profiles.json', private=True)
    if txt is None:
        return []
    try:
        rows = json.loads(txt)
        validate(role, rows)
        return rows
    except (TypeError, ValueError, AttributeError, KeyError) as e:
        raise Failure('已保存配置不可读；未更改文件。') from e


def public_address(role, row):
    if role == 'relay':
        backend = f"{row['peer']}:{row['backend']}"
        return f"{row['domain']}:{row['public']} → {backend}" if 'domain' in row else backend
    return f"{row['peer']}  /  {endpoint(row['host'], row['udp'])} UDP"


def listing(role, rows):
    print('备注名          IP与转发端口')
    if not rows:
        print('\033[31m暂无\033[0m' if TTY else '暂无')
        return
    for i, row in enumerate(rows, 1):
        label = f"{i}. {row['name']}"
        print(label + ' ' * max(2, 16 - width(label)) + public_address(role, row))


def choose(rows, label):
    if not rows:
        raise Failure('暂无可选配置。')
    choice = ask(label + '（回车取消）')
    if not choice:
        return None
    if not re.fullmatch(r'[1-9][0-9]{0,2}', choice) or int(choice) > len(rows):
        raise Failure('无效的配置序号。')
    return int(choice) - 1


def kr(role, direction, required=True):
    path = DIRS[role] / 'private.key'
    text = readfile(path, private=True)
    if text is None:
        if required:
            raise Failure(f'请先用菜单 {3 if role == "relay" else 23} 生成本机密钥。')
        return None
    if direction == 'private':
        return key(text.strip())
    return key(run(['wg', 'pubkey'], data=key(text.strip()) + '\n').stdout.strip())


def key_snapshot(role):
    private = kr(role, 'private', required=False)
    if private is None:
        return None, None
    label = readfile(DIRS[role] / 'key-remark', private=True)
    # Existing installations can view their keys without rewriting any files.
    return (remark(label.removesuffix('\n')) if label is not None else ROLE[role] + '本机公钥'), private


def generate_key(role, snapshot):
    label = remark(ask('公钥备注名', snapshot[0]))
    with locked(role):
        if key_snapshot(role) != snapshot:
            raise Failure('公钥记录已变更，请重新打开菜单。')
        private = snapshot[1]
        if not private:
            private = key(run(['wg', 'genkey']).stdout.strip())
            directory(DIRS[role], create=True, private=True)
            put(DIRS[role] / 'private.key', private + '\n')
        public = kr(role, 'public')
        put(DIRS[role] / 'key-remark', label + '\n')
    print(f'公钥备注名：{label}')
    print(f'{ROLE[role]} WireGuard 公钥（只复制这一行，不交换私钥）：')
    print(public)


def form(role, rows, previous=None):
    old = previous or {}
    row = {'name': remark(ask('备注名', old.get('name')))}
    row['key'] = key(ask('对方 WireGuard 公钥（回车保留）' if old else '对方 WireGuard 公钥') or old.get('key', ''))
    if row['key'] == kr(role, 'public'):
        raise Failure('不能把本机公钥填成对端公钥。')
    if role == 'relay':
        row['local'] = ip(ask('中转隧道 IP', old.get('local', rows[0]['local'] if rows else RELAY_IP)))
        row['peer'] = ip(ask('内网隧道 IP', old.get('peer', HOME_IP)))
        row['public'] = port(ask('中转公网 TCP 端口', old.get('public', PUB)), (80, 443))
    else:
        row['host'] = hostname(ask('中转公网域名或 IP', old.get('host')))
        row['udp'] = port(ask('中转 WireGuard UDP 端口', old.get('udp', UDP)))
        row['peer'] = ip(ask('中转隧道 IP', old.get('peer', RELAY_IP)))
        row['local'] = ip(ask('内网本机隧道 IP', old.get('local', HOME_IP)))
    row['backend'] = port(ask('内网 Caddy HTTPS TCP 端口', old.get('backend', HOME)))
    if role == 'relay':
        domain = ask('网站域名（回车留空，独占端口）' if not old.get('domain')
                     else '网站域名（输入 - 清除）', old.get('domain'))
        if domain not in ('', '-'):
            row['domain'] = site_domain(domain)
    return row


def describe(role, row):
    if role == 'relay':
        return f"{row['name']}：公网 TCP {row['public']} → {public_address(role, row)}，本机隧道 IP {row['local']}"
    return f"{row['name']}：{public_address(role, row)}，本机隧道 IP {row['local']}，本机 Caddy TCP {row['backend']}"


def manage_action(role, rows, choice):
    if choice not in ('1', '2', '3'):
        raise Failure('无效的选择。')
    idx = None if choice == '1' else choose(rows, '请选择要修改的序号' if choice == '2' else '请选择要删除的序号')
    if choice != '1' and idx is None:
        return
    new = list(rows)
    if choice == '3':
        print('将删除：' + describe(role, rows[idx]))
        if not yes('请输入 yes 确认删除'):
            print('已取消。')
            return
        del new[idx]
    else:
        if idx is not None:
            print('当前：' + describe(role, rows[idx]))
        changed = form(role, rows, None if idx is None else rows[idx])
        changed['id'] = (None if idx is None else rows[idx].get('id')) or uuid.uuid4().hex
        if idx is None:
            new.append(changed)
        else:
            new[idx] = changed
            print('修改后：' + describe(role, changed))
            if changed['key'] != rows[idx]['key']:
                print('对方公钥将更换。')
            if not yes('请输入 yes 确认修改'):
                print('已取消。')
                return
    validate(role, new)
    with locked(role):
        if profiles(role) != rows:
            raise Failure('配置已被另一个会话修改，请重新选择。')
        if choice == '3':
            applied = active_config(role)
            live_rows = applied.get('rows', [])
            ident = rows[idx].get('id')
            # Old snapshots have no stable IDs: fail closed until stopped or applied again.
            may_be_applied = bool(live_rows) and (not ident or any(not r.get('id') or r['id'] == ident for r in live_rows))
            if may_be_applied and any(running(u) for u in units(role)):
                raise Failure(f'该配置正在使用，请先用菜单 {6 if role == "relay" else 26} 停止服务再删除。')
            # Do not leave a deleted peer launchable merely because the unit is stopped.
            if may_be_applied:
                stop(role, disable=True)
                put(DIRS[role] / 'applied.json', None)
                put(DIRS[role] / (IFACE[role] + '.conf'), None)
                if role == 'relay':
                    put(DIRS[role] / 'haproxy.cfg', None)
        directory(DIRS[role], create=True, private=True)
        put(DIRS[role] / 'profiles.json', json.dumps(new, ensure_ascii=False, indent=2) + '\n')
    print(f'已保存。用菜单 {5 if role == "relay" else 25} 应用配置。')


def submenu(role):
    while True:
        clear()
        title(ROLE[role] + '对接配置')
        rows = read_listing(role)
        print(DASH)
        print('1. 添加内网公钥，配置 TCP 转发' if role == 'relay' else '1. 添加中转地址与公钥')
        print('2. 修改配置')
        print('3. 删除配置')
        print(DASH)
        print('0. 返回上一级')
        choice = ask('请输入你的选择')
        if choice == '0':
            return
        if rows is not None:
            action(lambda: manage_action(role, rows, choice))
        pause()


def peer_menu(role):
    while True:
        clear()
        title(ROLE[role] + ' WireGuard 公钥管理')
        print('公钥备注名')
        error = False
        try:
            snapshot = key_snapshot(role)
            label = snapshot[0]
        except (Failure, OSError, ValueError) as e:
            label, error = None, True
            print(f'无法读取公钥记录：{e}')
        if label is not None:
            print(f'1. {label}')
        elif not error:
            print('\033[31m暂无\033[0m' if TTY else '暂无')
        print(DASH)
        print('1. 生成WireGuard公钥')
        print('2. 查看公钥')
        print('3. 删除配置')
        print(DASH)
        print('0. 返回上一级')
        choice = ask('请输入你的选择')
        if choice == '0':
            return
        if not error:
            action(lambda: key_action(role, choice, snapshot))
        pause()


def key_action(role, choice, snapshot):
    label, baseline = snapshot
    if choice == '1':
        generate_key(role, snapshot)
        return
    if choice not in ('2', '3'):
        raise Failure('无效的选择。')
    if label is None:
        raise Failure('尚未生成本机密钥，请先选择 1. 生成WireGuard公钥。')
    verb = '查看公钥' if choice == '2' else '删除公钥配置'
    if choose([label], f'请选择要{verb}的序号') is None:
        return
    print(f'将{verb}：{label}')
    if not yes(f'请输入 yes 确认{verb}'):
        print('已取消。')
        return
    # Viewing takes no filesystem lock and writes nothing.
    with (locked(role) if choice == '3' else contextlib.nullcontext()):
        if key_snapshot(role) != snapshot:
            raise Failure('公钥记录已变更，请重新选择。')
        if choice == '2':
            print('WireGuard 公钥（复制下一行到对端）：')
            print(key(run(['wg', 'pubkey'], data=baseline + '\n').stdout.strip()))
        else:
            if profiles(role) or active_config(role).get('rows') or any(owned(u) and running(u) for u in units(role)):
                raise Failure(f'本机密钥仍关联对接。请先停止服务，并到菜单 {4 if role == "relay" else 24} 删除对接配置。')
            base = DIRS[role]
            put(base / 'key-remark', None)
            put(base / 'private.key', None)
            print('已删除本机密钥及备注；重新生成后需用新公钥配对。')


def available(name):
    return shutil.which(name) is not None


def packages(role, update, confirmed=False):
    primary, deps = PACKAGES[role], DEPENDENCIES[role]
    names = primary + deps
    distro = Path('/etc/os-release').read_text(encoding='utf-8')
    if not re.search(r'^ID="?(debian|ubuntu)"?$', distro, re.M) or not available('apt-get'):
        raise Failure('仅支持使用 APT 和 systemd 的 Debian / Ubuntu。')
    if not Path('/run/systemd/system').is_dir() or not available('systemctl'):
        raise Failure('未检测到运行中的 systemd。')
    def installed(name):
        p = run(['dpkg-query', '-W', '-f=${Status} ${Version}', name], check=False)
        return p.stdout.removeprefix('install ok installed ') if p.returncode == 0 and p.stdout.startswith('install ok installed ') else None
    before = {n: installed(n) for n in names}
    missing_tools = {n for n in names if any(not available(cmd) for cmd in TOOLS[n])}
    install_choice = 1 if role == 'relay' else 21
    if update and not any(before[n] for n in primary):
        raise Failure(f'还未安装对应软件，请先使用菜单 {install_choice} 安装。')
    if update:
        missing_primary = [n for n in primary if not before[n]]
        if missing_primary:
            print(f'未安装的主软件：{"、".join(missing_primary)}，请用菜单 {install_choice} 安装。')
    scope = [n for n in names if not update or n in deps or before[n]]
    fresh = [n for n in scope if not before[n]]
    repairs = [n for n in scope if before[n] and n in missing_tools]
    upgrades = [n for n in scope if update and before[n] and n not in missing_tools]
    targets = fresh + repairs + upgrades
    if not targets:
        print('所需软件包和命令均已就绪。')
        return
    args = ['apt-get', '--no-remove', 'install', '--no-install-recommends']
    if fresh:
        print('APT 补装：' + '、'.join(fresh))
    if repairs:
        print('APT 修复（已安装但命令缺失）：' + '、'.join(repairs))
    if upgrades:
        print('APT 更新检查：' + '、'.join(upgrades))
    print('软件包安装或升级钩子可能启动或重启发行版服务；不会改写本工具的对接配置。')
    if not confirmed and not yes('请输入 yes 确认'):
        print('已取消。')
        return
    with locked(role):
        expected = {u: running(u) for u in units(role) if owned(u)}
        run(['apt-get', 'update'], seconds=240, quiet=False)
        if fresh or repairs:
            run(args + (['--reinstall'] if repairs else []) + ['-y'] + fresh + repairs, seconds=420, quiet=False)
            missing = [n for n in fresh + repairs if not installed(n) or any(not available(c) for c in TOOLS[n])]
            if missing:
                absent = [cmd for n in missing for cmd in TOOLS[n] if not available(cmd)]
                raise Failure('补装或修复未通过核验：' + '、'.join(missing) +
                              ('；仍找不到命令：' + '、'.join(absent) if absent else '') + '。未继续更新。')
        if upgrades:
            run(args + ['--only-upgrade', '-y'] + upgrades, seconds=420, quiet=False)
        after = {n: installed(n) for n in targets}
        if not all(after.values()):
            raise Failure('APT 已返回，但软件包安装状态未通过核验。')
        absent = [cmd for n in scope for cmd in TOOLS[n] if not available(cmd)]
        if absent:
            raise Failure('APT 已返回，但仍找不到命令：' + '、'.join(absent) + '。请检查 PATH 或重新安装。')
        if any(running(u) != state for u, state in expected.items()):
            raise Failure('软件包已变更，但脚本管理的服务运行状态发生变化，请查看状态菜单。')
    for n in targets:
        print(f"{n}: {before[n] or '未安装'} → {after[n]}")
    if role == 'relay' and update and before.get('haproxy') != after.get('haproxy') and expected.get(HA_UNIT):
        print('运行中的专用 HAProxy 仍可能是旧进程；请择时用菜单 5 应用新二进制。')


def units(role):
    return (HA_UNIT, WG_UNIT[role]) if role == 'relay' else (WG_UNIT[role],)


def owned(unit):
    value = readfile(UNITDIR / unit)
    if value is not None and not value.startswith(OWNER):
        raise Failure(f'发现同名非本脚本服务，拒绝接管：{unit}')
    return value is not None


def ctl(*args, check=True):
    return run(['systemctl', *args], check=check)


def unit_state(unit):
    p = ctl('show', '--property=LoadState,ActiveState', unit, check=False)
    fields = dict(x.split('=', 1) for x in p.stdout.splitlines() if '=' in x)
    if 'ActiveState' not in fields:
        raise Failure(f'无法核实 systemd 服务状态：{unit}')
    return fields['ActiveState']


def running(unit):
    return unit_state(unit) in ('active', 'activating', 'reloading', 'deactivating')


def active_config(role):
    txt = readfile(DIRS[role] / 'applied.json', private=True)
    if txt is None:
        return {}
    try:
        result = json.loads(txt)
        if not isinstance(result, dict):
            raise ValueError
        validate(role, result['rows'])
        if role == 'relay':
            port(result['udp'])
        return result
    except (KeyError, ValueError, TypeError, AttributeError) as e:
        raise Failure('已应用配置记录损坏；拒绝覆盖。') from e


def system_path(path):
    # Explicit absolute paths only; disallow systemd specifiers and escape syntax.
    if not re.fullmatch(r'/[A-Za-z0-9_./+\-]+', str(path)):
        raise Failure('配置路径含不支持的字符。')
    return str(path)


def executable(name):
    value = shutil.which(name)
    if not value:
        raise Failure(f'缺少 {name}，请先使用对应安装菜单。')
    return system_path(Path(value).resolve())


def haproxy_identity():
    try:
        user = pwd.getpwnam(HA_USER)
        group = grp.getgrnam(HA_GROUP)
    except KeyError as e:
        raise Failure('缺少 HAProxy 软件包提供的 haproxy 用户或组；请修复 APT 安装。拒绝以 root 运行工作进程。') from e
    if user.pw_uid == 0 or group.gr_gid == 0 or Path(user.pw_shell).name not in ('nologin', 'false'):
        raise Failure('HAProxy 运行账号不是预期的低权限、禁止登录账号。')
    return user.pw_uid, group.gr_gid


def build(role, rows, udp, private):
    first = rows[0]
    base = DIRS[role]
    wg = executable('wg-quick')
    cfg = system_path(base / (IFACE[role] + '.conf'))
    text = f"[Interface]\nAddress = {first['local']}/32\nPrivateKey = {private}\n"
    if role == 'relay':
        text += f'ListenPort = {udp}\n'
    for row in rows:
        text += f"\n[Peer]\nPublicKey = {row['key']}\nAllowedIPs = {row['peer']}/32\n"
        if role == 'home':
            text += f"Endpoint = {endpoint(row['host'], row['udp'])}\nPersistentKeepalive = 25\n"
    files = {Path(cfg): text, UNITDIR / WG_UNIT[role]: OWNER + f'''[Unit]
Description=66 HAProxy-WireGuard {role} tunnel
Wants=network-online.target
After=network-online.target

[Service]
Type=oneshot
RemainAfterExit=yes
Environment=WG_ENDPOINT_RESOLUTION_RETRIES=2
TimeoutStartSec=18s
TimeoutStopSec=15s
ExecStart={wg} up {cfg}
ExecStop={wg} down {cfg}

[Install]
WantedBy=multi-user.target
'''}
    if role == 'relay':
        haproxy_identity()
        haproxy = executable('haproxy')
        hcfg = system_path(base / 'haproxy.cfg')
        ha = f'''global
    maxconn 2048
    user {HA_USER}
    group {HA_GROUP}

defaults
    mode tcp
    timeout connect 5s
    timeout client 5m
    timeout server 5m
'''
        listeners = {}
        for i, row in enumerate(rows, 1):
            listeners.setdefault(port(row['public']), []).append((i, row))
        for listen, entries in listeners.items():
            ha += f'\nfrontend tcp_{listen}\n    bind 0.0.0.0:{listen}\n'
            if len(entries) == 1 and 'domain' not in entries[0][1]:
                ha += f'    default_backend home_{entries[0][0]}\n'
            else:
                ha += '    tcp-request inspect-delay 5s\n    acl tls_hello req.ssl_hello_type 1\n'
                for i, row in entries:
                    ha += f"    acl site_{i} req.ssl_sni -i {site_domain(row['domain'])}\n"
                    ha += f'    tcp-request content accept if tls_hello site_{i}\n'
                ha += '    tcp-request content reject if tls_hello\n    tcp-request content reject if WAIT_END\n'
                for i, _ in entries:
                    ha += f'    use_backend home_{i} if site_{i}\n'
        for i, row in enumerate(rows, 1):
            ha += f'''
backend home_{i}
    source {row['local']}
    server home {row['peer']}:{row['backend']} check
'''
        files[Path(hcfg)] = ha
        files[UNITDIR / HA_UNIT] = OWNER + f'''[Unit]
Description=66 HAProxy-WireGuard TCP passthrough
BindsTo={WG_UNIT[role]}
After={WG_UNIT[role]}

[Service]
Type=notify
TimeoutStartSec=20s
TimeoutStopSec=15s
ExecStartPre={haproxy} -c -q -f {hcfg}
ExecStart={haproxy} -Ws -f {hcfg}
Restart=on-failure
NoNewPrivileges=yes

[Install]
WantedBy=multi-user.target
'''
    return files


def verify_render(role, files):
    with tempfile.TemporaryDirectory(prefix='validate-', dir=DIRS[role]) as td:
        work = Path(td)
        for p, text in files.items():
            if p.suffix != '.service':
                put(work / p.name, text)
        stripped = run(['wg-quick', 'strip', str(work / (IFACE[role] + '.conf'))]).stdout
        if '[Interface]' not in stripped or '[Peer]' not in stripped or '\nAddress' in stripped:
            raise Failure('WireGuard 候选配置无法解析。')
        if role == 'relay':
            run(['haproxy', '-c', '-f', str(work / 'haproxy.cfg')])


def listener_free(n, proto):
    typ = socket.SOCK_STREAM if proto == 'TCP' else socket.SOCK_DGRAM
    try:
        with socket.socket(socket.AF_INET, typ) as s:
            # Match HAProxy's normal rapid restart behavior with lingering TCP connections.
            if proto == 'TCP':
                s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
            s.bind(('0.0.0.0', n))
    except OSError as e:
        raise Failure(f'{proto} {n} 无法绑定：{e.strerror}。') from e


def verify_routes(role, rows, active):
    own = IFACE[role]
    routes = json.loads(run(['ip', '-j', '-4', 'route', 'show', 'table', 'main']).stdout)
    for row in rows:
        for address in (row['local'], row['peer']):
            for route in routes:
                dst = route.get('dst', 'default')
                if dst == 'default' or (route.get('dev') == own and active):
                    continue
                if ipaddress.IPv4Address(address) in ipaddress.IPv4Network(dst, strict=False):
                    raise Failure(f'隧道 IP {address} 与现有路由 {dst} 冲突。')
    if not active and run(['ip', 'link', 'show', 'dev', own], check=False).returncode == 0:
        raise Failure(f'发现非活动托管接口 {own}，拒绝接管。')


def stop(role, disable=False):
    managed = [u for u in units(role) if owned(u)]
    for u in managed:
        ctl('stop', u)
        if running(u):
            raise Failure(f'服务仍未停止：{u}')
        if disable:
            ctl('disable', u)
            if ctl('is-enabled', u, check=False).stdout.strip() == 'enabled':
                raise Failure(f'无法禁用 {u}。')


def ready(role, rows, udp):
    wg_if = IFACE[role]
    peers = set(run(['wg', 'show', wg_if, 'peers']).stdout.split())
    if peers != {r['key'] for r in rows}:
        raise Failure('运行中的 WireGuard 对端与配置不一致。')
    allowed = dict((line.split()[0], line.split()[1:]) for line in run(['wg', 'show', wg_if, 'allowed-ips']).stdout.splitlines() if line.split())
    if any(allowed.get(r['key']) != [r['peer'] + '/32'] for r in rows):
        raise Failure('运行中的 WireGuard 路由权限不一致。')
    if role == 'relay':
        if run(['wg', 'show', wg_if, 'listen-port']).stdout.strip() != str(udp):
            raise Failure('实际 WireGuard UDP 监听与配置不一致。')
        pid = ctl('show', '--property=MainPID', '--value', HA_UNIT).stdout.strip()
        if not pid.isdecimal() or int(pid) == 0:
            raise Failure('无法核对 HAProxy 主进程。')
        for listen in sorted({port(row['public']) for row in rows}):
            s = run(['ss', '-Hlnpt', f'sport = :{listen}']).stdout
            # The worker, not necessarily MainPID, owns the listener.
            holders = set(re.findall(r'pid=(\d+)', s))
            if pid not in holders:
                parents = {run(['ps', '-o', 'ppid=', '-p', child], check=False).stdout.strip() for child in holders}
                if pid not in parents:
                    raise Failure(f'未核实专用 HAProxy 正在监听 TCP {listen}。')


def apply(role):
    saved = profiles(role)
    if not saved:
        if active_config(role).get('rows'):
            raise Failure(f'没有已保存的对接配置，但仍有上次应用的记录；请先用菜单 {6 if role == "relay" else 26} 停止服务。')
        raise Failure('请先添加对接配置。')
    print('应用配置会重启本角色的专用服务，已有连接可能短暂中断。')
    prior_choice = None
    if role == 'home':
        listing(role, saved)
        first = 0 if len(saved) == 1 else choose(saved, '请选择要连接的配置序号')
        if first is None:
            return
        rows = [saved[first]]
        r = rows[0]
        print(f"请先在家里防火墙确认：{IFACE[role]} 只允许 {r['peer']} → {r['local']} TCP {r['backend']}；拒绝访问其他服务及转发到 LAN。")
        print('脚本不修改、也不能替你核实防火墙策略。请勿把内网 Caddy 端口对公网开放。')
        if not yes('已独立设置并核对防火墙，请输入 yes 连接'):
            print('已取消。')
            return
    else:
        rows = saved
        prior_choice = active_config(role)
        current_udp = port(prior_choice.get('udp', UDP))
        if prior_choice and port(UDP) != current_udp:
            print(f'脚本顶部默认是 UDP {UDP}；已有配置仍是 UDP {current_udp}。')
        udp_choice = port(ask('中转 WireGuard UDP 监听端口', current_udp))
        if prior_choice and udp_choice != current_udp:
            print(f'将 UDP {current_udp} 改为 UDP {udp_choice}。请同步改内网 Endpoint 和防火墙，无需换公钥。')
            if not yes('请输入 yes 确认更改 UDP 端口'):
                print('已取消。')
                return
    with locked(role):
        if profiles(role) != saved:
            raise Failure('配置已变更，请重新选择。')
        private = kr(role, 'private')
        local_public = kr(role, 'public')
        if any(r['key'] == local_public for r in rows):
            raise Failure('对端公钥与本机公钥相同。')
        old_applied = active_config(role)
        if role == 'relay' and old_applied != prior_choice:
            raise Failure('已应用配置发生变化，请重新确认 UDP 端口。')
        udp = udp_choice if role == 'relay' else None
        rows = [{**r, 'id': r.get('id') or uuid.uuid4().hex} for r in rows]
        prior = {}
        for u in units(role):
            has = owned(u)
            state = unit_state(u)
            if not has and state != 'inactive':
                raise Failure(f'存在无法确认归属的活动服务：{u}')
            if state in ('activating', 'reloading', 'deactivating'):
                raise Failure(f'服务正在切换状态：{u}，请稍后重试。')
            prior[u] = (state == 'active', ctl('is-enabled', u, check=False).stdout.strip() == 'enabled' if has else False)
        verify_routes(role, rows, prior[WG_UNIT[role]][0])
        if role == 'relay':
            if not prior[WG_UNIT[role]][0] or old_applied.get('udp') != udp:
                listener_free(udp, 'UDP')
            existing = {port(r['public']) for r in old_applied.get('rows', [])} if prior[HA_UNIT][0] else set()
            for listen in sorted({port(r['public']) for r in rows} - existing):
                listener_free(listen, 'TCP')
        else:
            listeners = run(['ss', '-Hlnte', f"sport = :{rows[0]['backend']}"]).stdout
            for line in listeners.splitlines():
                if len(line.split()) < 5:
                    continue
                bind = line.split()[3].rsplit(':', 1)[0]
                if bind in ('0.0.0.0', rows[0]['local']) or (bind in ('*', '[::]') and 'v6only:1' not in line):
                    break
            else:
                raise Failure(f"未发现能接受 WireGuard IPv4 的 TCP {rows[0]['backend']} 监听；请检查 Caddy。")
        files = build(role, rows, udp, private)
        verify_render(role, files)
        if role == 'relay':
            for r in rows:
                print(describe(role, r))
            print(f'外部放行以上 TCP 端口以及 WireGuard UDP {udp}；不要放行同号 UDP 视频入口。')
        directory(UNITDIR)
        mark = DIRS[role] / 'applied.json'
        profile_file = DIRS[role] / 'profiles.json'
        prior_files = {p: readfile(p, private=(p.parent == DIRS[role])) for p in [*files, mark, profile_file]}
        published = False
        try:
            stop(role)
            published = True
            for p, text in files.items():
                put(p, text, 0o644 if p.parent == UNITDIR else 0o600)
            ctl('daemon-reload')
            for u in reversed(units(role)):
                ctl('start', u)
                if unit_state(u) != 'active':
                    raise Failure(f'服务启动后未处于 active：{u}')
            ready(role, rows, udp)
            for u in reversed(units(role)):
                ctl('enable', u)
                if ctl('is-enabled', u).stdout.strip() != 'enabled':
                    raise Failure(f'未核实开机启用：{u}')
            put(mark, json.dumps({'rows': rows, 'udp': udp}, ensure_ascii=False, indent=2) + '\n')
            updated_profiles = rows if role == 'relay' else [rows[0] if i == first else r for i, r in enumerate(saved)]
            if updated_profiles != saved:
                put(profile_file, json.dumps(updated_profiles, ensure_ascii=False, indent=2) + '\n')
        except (Failure, OSError, KeyboardInterrupt) as e:
            errors = []
            def attempt(fn):
                try:
                    fn()
                except (Failure, OSError) as issue:
                    errors.append(str(issue))
            if published:
                attempt(lambda: stop(role, disable=True))
                for p, text in prior_files.items():
                    attempt(lambda: put(p, text, 0o644 if p.parent == UNITDIR else 0o600))
                attempt(lambda: ctl('daemon-reload'))
            for u in reversed(units(role)):
                if published and prior[u][1]:
                    attempt(lambda: ctl('enable', u))
                if prior[u][0]:
                    attempt(lambda: ctl('start', u))
            if errors:
                raise Failure(f'应用失败：{e}。回滚未完整完成：' + '；'.join(errors)) from e
            raise Failure(f'应用失败：{e}。已恢复原配置和服务目标状态。') from e
    print('已启动并核对本机服务配置。请再查 WireGuard 最近握手和实际域名 HTTPS。')


def stop_action(role):
    with locked(role):
        stop(role, disable=True)
    print('该角色的托管服务已停止并禁用开机启动。')


def status(role):
    saved = profiles(role)
    info = active_config(role)
    applied = info.get('rows', [])
    for u in reversed(units(role)):
        print(f'{u}：{unit_state(u) if owned(u) else "未配置"}')
    if role == 'relay' and info:
        print(f"中转 WireGuard UDP：{info['udp']}")
    if saved != applied and (role == 'relay' or any(r not in saved for r in applied) or not applied):
        print('存在尚未应用的配置。')
    if not applied or not owned(WG_UNIT[role]) or unit_state(WG_UNIT[role]) != 'active':
        return
    wg_if = IFACE[role]
    handshakes = dict(line.split() for line in run(['wg', 'show', wg_if, 'latest-handshakes']).stdout.splitlines())
    for r in applied:
        stamp = int(handshakes.get(r['key'], 0))
        when = datetime.datetime.fromtimestamp(stamp).astimezone().isoformat(timespec='seconds') if stamp else '未握手'
        print(describe(role, r) + '｜最近握手：' + when)
    print('握手不代表网站可访问，请用原域名验证 HTTPS。')


def uninstall(role):
    base = DIRS[role]
    print(f'将仅卸载{ROLE[role]}托管服务：' + '、'.join(units(role)))
    print(f'将删除该角色的密钥和托管配置：{base}')
    print('保留共享 APT 软件包、另一角色、其他 WireGuard、HAProxy、Nginx/Caddy 和公网 443。')
    if role == 'relay':
        print('保留 APT 创建的 haproxy 系统账号和组；不影响其他 HAProxy 实例。')
    if not yes('请输入 yes 确认卸载'):
        print('已取消。')
        return
    with locked(role):
        unit_paths = [UNITDIR / u for u in units(role) if owned(u)]
        names = ['private.key', 'key-remark', 'profiles.json', 'applied.json', IFACE[role] + '.conf']
        if role == 'relay':
            names.append('haproxy.cfg')
        managed = [base / name for name in names if readfile(base / name, private=True) is not None]
        if unit_paths:
            stop(role, disable=True)
        if unit_paths or available('ip'):
            interfaces = json.loads(run(['ip', '-j', 'link', 'show']).stdout)
            if any(i.get('ifname') == IFACE[role] for i in interfaces):
                raise Failure(f'接口 {IFACE[role]} 仍存在；保留配置和密钥，请检查是否有残留或同名接口。')
        for p in unit_paths:
            put(p, None)
        if unit_paths:
            ctl('daemon-reload')
            for u in unit_paths:
                p = ctl('show', '--property=LoadState', '--value', u.name, check=False)
                if p.stdout.strip() != 'not-found':
                    raise Failure(f'未确认服务已从 systemd 移除：{u.name}；尚未删除数据。')
        for p in managed:
            put(p, None)
        if directory(base, private=True) and not any(base.iterdir()):
            base.rmdir()
        elif base.exists():
            print('目录内有非托管文件，保留目录和这些文件。')
    print(f'{ROLE[role]}托管服务和配置已卸载。')


def action(fn):
    try:
        fn()
    except (Failure, OSError, ValueError) as e:
        print(f'失败：{e}')


def read_listing(role):
    try:
        rows = profiles(role)
        listing(role, rows)
        return rows
    except (Failure, OSError, ValueError) as e:
        print('备注名          IP与转发端口')
        print(f'无法读取配置：{e}')
        return None


def relay_public_addresses():
    global PUBLIC_ADDRESS_CACHE
    if PUBLIC_ADDRESS_CACHE is not None:
        return PUBLIC_ADDRESS_CACHE

    def public_v4(value):
        try:
            addr = ipaddress.IPv4Address(value)
        except (ValueError, TypeError):
            return None
        return str(addr) if addr.is_global and not addr.is_multicast else None

    addresses = []
    if available('ip'):
        try:
            output = json.loads(run(['ip', '-j', '-4', 'addr', 'show', 'scope', 'global'], seconds=1).stdout)
            for iface in output:
                for item in iface.get('addr_info', []):
                    addr = public_v4(item.get('local'))
                    if addr and addr not in addresses:
                        addresses.append(addr)
        except (Failure, ValueError, AttributeError, TypeError):
            pass
    if addresses:
        PUBLIC_ADDRESS_CACHE = (addresses, '本机网卡')
    elif TTY:
        # NAT hosts may only have private interface addresses. Query once per menu
        # session, with a hard parent-process timeout; never probe from pipe tests.
        try:
            code = ('from urllib.request import urlopen\n'
                    'with urlopen("https://api.ipify.org", timeout=1.5) as r:\n'
                    '    print(r.read(64).decode("ascii").strip())')
            addr = public_v4(run([sys.executable, '-I', '-c', code], seconds=2).stdout.strip())
        except Failure:
            addr = None
        PUBLIC_ADDRESS_CACHE = ([addr], '公网出口，入站仍需确认') if addr else ([], '')
    else:
        PUBLIC_ADDRESS_CACHE = ([], '')
    return PUBLIC_ADDRESS_CACHE


def show_relay_endpoint():
    print('公网IP:WireGuard端口')
    try:
        default_udp = port(UDP)
        applied = active_config('relay')
        listen = port(applied.get('udp', default_udp))
    except (Failure, OSError, ValueError) as e:
        print(f'无法读取 WireGuard 端口：{e}')
        return
    addresses, source = relay_public_addresses()
    for addr in addresses:
        value = endpoint(addr, listen)
        if TTY:
            value = f'\033[32m{value}\033[0m'
        print(f'{value}（UDP，{source}）')
    if not addresses:
        print(f'公网 IPv4 未获取；WireGuard UDP {listen}')
    if listen != default_udp:
        print(f'上次应用 UDP {listen}；脚本默认 UDP {default_udp}')


def show_menu():
    clear()
    title('HAProxy-WireGuard 管理', '用 WireGuard 将公网 HTTPS 转发到内网。')
    print('中转：HAProxy + WireGuard')
    read_listing('relay')
    print(DASH)
    show_relay_endpoint()
    print(DASH)
    print('1. 安装HAProxy 和 WireGuard')
    print('2. 更新HAProxy-WireGuard')
    print('3. 中转对接与公钥管理')
    print('4. 添加家里公钥、配置 TCP 转发')
    print('5. 启动与重载配置')
    print('6. 停止本脚本管理的服务')
    print('7. 查看服务、端口及最近握手')
    print('9. 卸载中转HAProxy 和 WireGuard所有配置')
    print(LINE)
    print('内网：WireGuard')
    home_rows = read_listing('home')
    print(DASH)
    print('中转对接IP填写')
    if home_rows:
        for i, row in enumerate(home_rows, 1):
            addr = row['host']
            value = f'{addr}（UDP {row["udp"]}）'
            if TTY:
                value = f'\033[32m{value}\033[0m'
            print(value if len(home_rows) == 1 else f'{i}. {row["name"]}  {value}')
    elif home_rows is None:
        print('无法读取中转地址')
    else:
        print('未配置（请在 24 填写中转公网 IP 或域名）')
    print(DASH)
    print('21. 安装 WireGuard')
    print('22. 更新WireGuard')
    print('23. 内网对接与公钥管理')
    print('24. 填写中转机域名或 IP，以及中转机公钥')
    print('25. 启动并重载连接')
    print('26. 停止隧道')
    print('27. 查看隧道状态和最近握手')
    print('29. 卸载内网WireGuard所有配置')
    print(LINE)
    print('0. 返回上一级')


def main():
    if os.geteuid() != 0:
        raise Failure('请以 root 运行本脚本。')
    if DIRS['relay'] == DIRS['home'] or any(p in q.parents for p, q in (tuple(DIRS.values()), tuple(reversed(DIRS.values())))):
        raise Failure('中转与内网配置目录必须相互独立。')
    if FIRST_CHOICE:
        action(lambda: packages('relay' if FIRST_CHOICE in ('1', '2') else 'home',
                                FIRST_CHOICE in ('2', '22'), confirmed=True))
        if TTY:
            pause()
    while True:
        show_menu()
        c = ask('请输入你的选择')
        if c == '0':
            return
        if c in ('4', '24'):
            submenu('relay' if c == '4' else 'home')
            continue
        if c in ('3', '23'):
            peer_menu('relay' if c == '3' else 'home')
            continue
        role = 'home' if c in ('21', '22', '23', '25', '26', '27', '29') else 'relay'
        if c in ('1', '21', '2', '22'):
            action(lambda: packages(role, c in ('2', '22')))
        elif c in ('5', '25'):
            action(lambda: apply(role))
        elif c in ('6', '26'):
            action(lambda: stop_action(role))
        elif c in ('7', '27'):
            action(lambda: status(role))
        elif c in ('9', '29'):
            action(lambda: uninstall(role))
        else:
            print('无效的选择。')
        pause()


try:
    main()
except (EOFError, KeyboardInterrupt):
    pass
except (Failure, OSError) as e:
    print(f'失败：{e}', file=sys.stderr)
    sys.exit(1)
print('\n已退出')
PY_MANAGER
