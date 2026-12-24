#!/bin/bash
sh_v="0.1.9"

bai='\033[0m'
hui='\e[37m'

gl_hong='\033[31m'
gl_lv='\033[32m'
gl_huang='\033[33m'
gl_lan='\033[34m'
gl_bai='\033[0m'
gl_zi='\033[35m'
gl_kjlan='\033[96m'


# 修复缺失的初始化/统计函数；本地版本默认关闭统计，避免调用不存在时报错或向外发送统计。
ENABLE_STATS="false"

send_stats() {
    return 0
}



ip_address() {
ipv4_address=$(curl -s ipv4.ip.sb)
ipv6_address=$(curl -s --max-time 1 ipv6.ip.sb)
}



install() {
	if [ $# -eq 0 ]; then
		echo "未提供软件包参数!"
		return
	fi

	for package in "$@"; do
		if ! command -v "$package" &>/dev/null; then
			echo -e "${gl_huang}正在安装 $package...${gl_bai}"
			if command -v dnf &>/dev/null; then
				dnf -y update
				dnf install -y epel-release
				dnf install -y "$package"
			elif command -v yum &>/dev/null; then
				yum -y update
				yum install -y epel-release
				yum -y install "$package"
			elif command -v apt &>/dev/null; then
				apt update -y
				apt install -y "$package"
			elif command -v apk &>/dev/null; then
				apk update
				apk add "$package"
			elif command -v pacman &>/dev/null; then
				pacman -Syu --noconfirm
				pacman -S --noconfirm "$package"
			elif command -v zypper &>/dev/null; then
				zypper refresh
				zypper install -y "$package"
			elif command -v opkg &>/dev/null; then
				opkg update
				opkg install "$package"
			else
				echo "未知的包管理器!"
				return
			fi
		else
			echo -e "${gl_lv}$package 已经安装${gl_bai}"
		fi
	done

	return
}


install_dependency() {
	  clear
	  install wget socat unzip tar
}


remove() {
	if [ $# -eq 0 ]; then
		echo "未提供软件包参数!"
		return
	fi

	for package in "$@"; do
		echo -e "${gl_huang}正在卸载 $package...${gl_bai}"
		if command -v dnf &>/dev/null; then
			dnf remove -y "${package}"*
		elif command -v yum &>/dev/null; then
			yum remove -y "${package}"*
		elif command -v apt &>/dev/null; then
			apt purge -y "${package}"*
		elif command -v apk &>/dev/null; then
			apk del "${package}*"
		elif command -v pacman &>/dev/null; then
			pacman -Rns --noconfirm "${package}"
		elif command -v zypper &>/dev/null; then
			zypper remove -y "${package}"
		elif command -v opkg &>/dev/null; then
			opkg remove "${package}"
		else
			echo "未知的包管理器!"
			return
		fi
	done

	return
}


# 通用 systemctl 函数，适用于各种发行版
systemctl() {
	COMMAND="$1"
	SERVICE_NAME="$2"

	if command -v apk &>/dev/null; then
		service "$SERVICE_NAME" "$COMMAND"
	else
		/bin/systemctl "$COMMAND" "$SERVICE_NAME"
	fi
}


# 重启服务
restart() {
	systemctl restart "$1"
	if [ $? -eq 0 ]; then
		echo "$1 服务已重启。"
	else
		echo "错误：重启 $1 服务失败。"
	fi
}

# 启动服务
start() {
	systemctl start "$1"
	if [ $? -eq 0 ]; then
		echo "$1 服务已启动。"
	else
		echo "错误：启动 $1 服务失败。"
	fi
}

# 停止服务
stop() {
	systemctl stop "$1"
	if [ $? -eq 0 ]; then
		echo "$1 服务已停止。"
	else
		echo "错误：停止 $1 服务失败。"
	fi
}

# 查看服务状态
status() {
	systemctl status "$1"
	if [ $? -eq 0 ]; then
		echo "$1 服务状态已显示。"
	else
		echo "错误：无法显示 $1 服务状态。"
	fi
}


enable() {
	SERVICE_NAME="$1"
	if command -v apk &>/dev/null; then
		rc-update add "$SERVICE_NAME" default
	else
	   /bin/systemctl enable "$SERVICE_NAME"
	fi

	echo "$SERVICE_NAME 已设置为开机自启。"
}



break_end() {
	  echo -e "${gl_lv}操作完成${gl_bai}"
	  echo "按任意键继续..."
	  read -n 1 -s -r -p ""
	  echo ""
	  clear
}

kejilion() {
			cd ~
			kejilion_sh
}



check_port() {
	local tcp udp
	tcp=$(ss -H -ltnp '( sport = :80 or sport = :443 )') &&
	  udp=$(ss -H -lunp 'sport = :443') || { echo '无法检查 80/443 端口，未继续。' >&2; return 1; }
	if [ -n "$tcp$udp" ]; then
	  printf '80/443 端口已被占用，未停止或删除任何服务。\n%s\n%s\n' "$tcp" "$udp" >&2
	  return 1
	fi
}





install_add_docker_guanfang() {
	curl -fsSL https://get.docker.com | sh
	enable docker
	start docker

}



install_add_docker() {
	echo -e "${gl_huang}正在安装docker环境...${gl_bai}"
	if  [ -f /etc/os-release ] && grep -q "Fedora" /etc/os-release; then
		install_add_docker_guanfang
	elif command -v dnf &>/dev/null; then
		dnf update -y
		dnf install -y yum-utils device-mapper-persistent-data lvm2
		rm -f /etc/yum.repos.d/docker*.repo > /dev/null
		arch=$(uname -m)
		if [ "$arch" = "x86_64" ]; then
			yum-config-manager --add-repo https://download.docker.com/linux/centos/docker-ce.repo > /dev/null
		elif [ "$arch" = "aarch64" ]; then
			yum-config-manager --add-repo https://download.docker.com/linux/centos/arm64/docker-ce.repo > /dev/null
		fi
		dnf install -y docker-ce docker-ce-cli containerd.io
		enable docker
		start docker

	elif [ -f /etc/os-release ] && grep -q "Kali" /etc/os-release; then
		apt update
		apt upgrade -y
		apt install -y apt-transport-https ca-certificates curl gnupg lsb-release
		rm -f /usr/share/keyrings/docker-archive-keyring.gpg
		arch=$(uname -m)
		if [ "$arch" = "x86_64" ]; then
			sed -i '/^deb \[arch=amd64 signed-by=\/usr\/share\/keyrings\/docker-archive-keyring.gpg\] https:\/\/download.docker.com\/linux\/debian bullseye stable/d' /etc/apt/sources.list.d/docker.list > /dev/null
			mkdir -p /etc/apt/keyrings
			curl -fsSL https://download.docker.com/linux/debian/gpg | gpg --dearmor -o /etc/apt/keyrings/docker-archive-keyring.gpg > /dev/null
			echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/docker-archive-keyring.gpg] https://download.docker.com/linux/debian bullseye stable" | tee /etc/apt/sources.list.d/docker.list > /dev/null
		elif [ "$arch" = "aarch64" ]; then
			sed -i '/^deb \[arch=arm64 signed-by=\/usr\/share\/keyrings\/docker-archive-keyring.gpg\] https:\/\/download.docker.com\/linux\/debian bullseye stable/d' /etc/apt/sources.list.d/docker.list > /dev/null
			mkdir -p /etc/apt/keyrings
			curl -fsSL https://download.docker.com/linux/debian/gpg | gpg --dearmor -o /etc/apt/keyrings/docker-archive-keyring.gpg > /dev/null
			echo "deb [arch=arm64 signed-by=/etc/apt/keyrings/docker-archive-keyring.gpg] https://download.docker.com/linux/debian bullseye stable" | tee /etc/apt/sources.list.d/docker.list > /dev/null
		fi
		apt update
		apt install -y docker-ce docker-ce-cli containerd.io
		enable docker
		start docker

	elif command -v apt &>/dev/null || command -v yum &>/dev/null; then
		install_add_docker_guanfang
	else
		install docker docker-compose
		enable docker
		start docker
	fi
	sleep 2
}


install_docker() {
	if ! command -v docker &>/dev/null; then
		install_add_docker
	else
		echo -e "${gl_lv}Docker环境已经安装${gl_bai}"
	fi

	if ! command -v docker &>/dev/null; then
		echo -e "${gl_hong}Docker安装失败或docker命令不可用，已停止继续安装应用。${gl_bai}"
		return 1
	fi

	if ! docker info &>/dev/null; then
		echo -e "${gl_huang}Docker服务未运行，正在启动...${gl_bai}"
		start docker >/dev/null 2>&1 || /bin/systemctl start docker >/dev/null 2>&1
	fi

	if ! docker info &>/dev/null; then
		echo -e "${gl_hong}Docker服务启动失败，已停止继续安装应用。${gl_bai}"
		return 1
	fi
}


docker_ps() {
while true; do
	clear
	send_stats "Docker容器管理"
	echo "Docker容器列表"
	docker ps -a
	echo ""
	echo "容器操作"
	echo "------------------------"
	echo "1. 创建新的容器"
	echo "------------------------"
	echo "2. 启动指定容器             6. 启动所有容器"
	echo "3. 停止指定容器             7. 停止所有容器"
	echo "4. 删除指定容器             8. 删除所有容器"
	echo "5. 重启指定容器             9. 重启所有容器"
	echo "------------------------"
	echo "11. 进入指定容器           12. 查看容器日志"
	echo "13. 查看容器网络           14. 查看容器占用"
	echo "------------------------"
	echo "0. 返回上一级选单"
	echo "------------------------"
	read -e -p "请输入你的选择: " sub_choice
	case $sub_choice in
		1)
			send_stats "新建容器"
			read -e -p "请输入创建命令: " dockername
			$dockername
			;;
		2)
			send_stats "启动指定容器"
			read -e -p "请输入容器名（多个容器名请用空格分隔）: " dockername
			docker start $dockername
			;;
		3)
			send_stats "停止指定容器"
			read -e -p "请输入容器名（多个容器名请用空格分隔）: " dockername
			docker stop $dockername
			;;
		4)
			send_stats "删除指定容器"
			read -e -p "请输入容器名（多个容器名请用空格分隔）: " dockername
			docker rm -f $dockername
			;;
		5)
			send_stats "重启指定容器"
			read -e -p "请输入容器名（多个容器名请用空格分隔）: " dockername
			docker restart $dockername
			;;
		6)
			send_stats "启动所有容器"
			docker start $(docker ps -a -q)
			;;
		7)
			send_stats "停止所有容器"
			docker stop $(docker ps -q)
			;;
		8)
			send_stats "删除所有容器"
			read -e -p "$(echo -e "${gl_hong}注意: ${gl_bai}确定删除所有容器吗？(Y/N): ")" choice
			case "$choice" in
			  [Yy])
				docker rm -f $(docker ps -a -q)
				;;
			  [Nn])
				;;
			  *)
				echo "无效的选择，请输入 Y 或 N。"
				;;
			esac
			;;
		9)
			send_stats "重启所有容器"
			docker restart $(docker ps -q)
			;;
		11)
			send_stats "进入容器"
			read -e -p "请输入容器名: " dockername
			docker exec -it $dockername /bin/sh
			break_end
			;;
		12)
			send_stats "查看容器日志"
			read -e -p "请输入容器名: " dockername
			docker logs $dockername
			break_end
			;;
		13)
			send_stats "查看容器网络"
			echo ""
			container_ids=$(docker ps -q)
			echo "------------------------------------------------------------"
			printf "%-25s %-25s %-25s\n" "容器名称" "网络名称" "IP地址"
			for container_id in $container_ids; do
				container_info=$(docker inspect --format '{{ .Name }}{{ range $network, $config := .NetworkSettings.Networks }} {{ $network }} {{ $config.IPAddress }}{{ end }}' "$container_id")
				container_name=$(echo "$container_info" | awk '{print $1}')
				network_info=$(echo "$container_info" | cut -d' ' -f2-)
				while IFS= read -r line; do
					network_name=$(echo "$line" | awk '{print $1}')
					ip_address=$(echo "$line" | awk '{print $2}')
					printf "%-20s %-20s %-15s\n" "$container_name" "$network_name" "$ip_address"
				done <<< "$network_info"
			done
			break_end
			;;
		14)
			send_stats "查看容器占用"
			docker stats --no-stream
			break_end
			;;
		0)
			break  # 跳出循环，退出菜单
			;;
		*)
			break  # 跳出循环，退出菜单
			;;
	esac
done
}


docker_image() {
while true; do
	clear
	send_stats "Docker镜像管理"
	echo "Docker镜像列表"
	docker image ls
	echo ""
	echo "镜像操作"
	echo "------------------------"
	echo "1. 获取指定镜像             3. 删除指定镜像"
	echo "2. 更新指定镜像             4. 删除所有镜像"
	echo "------------------------"
	echo "0. 返回上一级选单"
	echo "------------------------"
	read -e -p "请输入你的选择: " sub_choice
	case $sub_choice in
		1)
			send_stats "拉取镜像"
			read -e -p "请输入镜像名（多个镜像名请用空格分隔）: " imagenames
			for name in $imagenames; do
				echo -e "${gl_huang}正在获取镜像: $name${gl_bai}"
				docker pull $name
			done
			;;
		2)
			send_stats "更新镜像"
			read -e -p "请输入镜像名（多个镜像名请用空格分隔）: " imagenames
			for name in $imagenames; do
				echo -e "${gl_huang}正在更新镜像: $name${gl_bai}"
				docker pull $name
			done
			;;
		3)
			send_stats "删除镜像"
			read -e -p "请输入镜像名（多个镜像名请用空格分隔）: " imagenames
			for name in $imagenames; do
				docker rmi -f $name
			done
			;;
		4)
			send_stats "删除所有镜像"
			read -e -p "$(echo -e "${gl_hong}注意: ${gl_bai}确定删除所有镜像吗？(Y/N): ")" choice
			case "$choice" in
			  [Yy])
				docker rmi -f $(docker images -q)
				;;
			  [Nn])
				;;
			  *)
				echo "无效的选择，请输入 Y 或 N。"
				;;
			esac
			;;
		0)
			break  # 跳出循环，退出菜单
			;;
		*)
			break  # 跳出循环，退出菜单
			;;
	esac
done


}





check_crontab_installed() {
	if command -v crontab >/dev/null 2>&1; then
		echo -e "${gl_lv}crontab 已经安装${gl_bai}"
		return
	else
		install_crontab
		return
	fi
}



install_crontab() {

	if [ -f /etc/os-release ]; then
		. /etc/os-release
		case "$ID" in
			ubuntu|debian|kali)
				apt update
				apt install -y cron
				systemctl enable cron
				systemctl start cron
				;;
			centos|rhel|almalinux|rocky|fedora)
				yum install -y cronie
				systemctl enable crond
				systemctl start crond
				;;
			alpine)
				apk add --no-cache cronie
				rc-update add crond
				rc-service crond start
				;;
			arch|manjaro)
				pacman -S --noconfirm cronie
				systemctl enable cronie
				systemctl start cronie
				;;
			opensuse|suse|opensuse-tumbleweed)
				zypper install -y cron
				systemctl enable cron
				systemctl start cron
				;;
			openwrt|lede)
				opkg update
				opkg install cron
				/etc/init.d/cron enable
				/etc/init.d/cron start
				;;
			*)
				echo "不支持的发行版: $ID"
				return
				;;
		esac
	else
		echo "无法确定操作系统。"
		return
	fi

	echo -e "${gl_lv}crontab 已安装且 cron 服务正在运行。${gl_bai}"
}



docker_ipv6_on() {
mkdir -p /etc/docker &>/dev/null

cat > /etc/docker/daemon.json << EOF

{
  "ipv6": true,
  "fixed-cidr-v6": "2001:db8:1::/64"
}

EOF

k restart docker

echo "Docker已开启v6访问"

}


docker_ipv6_off() {

rm -rf etc/docker/daemon.json &>/dev/null

k restart docker

echo "Docker已关闭v6访问"

}





iptables_open() {
	iptables -P INPUT ACCEPT
	iptables -P FORWARD ACCEPT
	iptables -P OUTPUT ACCEPT
	iptables -F

	ip6tables -P INPUT ACCEPT
	ip6tables -P FORWARD ACCEPT
	ip6tables -P OUTPUT ACCEPT
	ip6tables -F

}



add_swap() {
	# 获取当前系统中所有的 swap 分区
	swap_partitions=$(grep -E '^/dev/' /proc/swaps | awk '{print $1}')

	# 遍历并删除所有的 swap 分区
	for partition in $swap_partitions; do
	  swapoff "$partition"
	  wipefs -a "$partition"  # 清除文件系统标识符
	  mkswap -f "$partition"
	done

	# 确保 /swapfile 不再被使用
	swapoff /swapfile

	# 删除旧的 /swapfile
	rm -f /swapfile

	# 创建新的 swap 分区
	dd if=/dev/zero of=/swapfile bs=1M count=$new_swap
	chmod 600 /swapfile
	mkswap /swapfile
	swapon /swapfile

	if [ -f /etc/alpine-release ]; then
		echo "/swapfile swap swap defaults 0 0" >> /etc/fstab
		echo "nohup swapon /swapfile" >> /etc/local.d/swap.start
		chmod +x /etc/local.d/swap.start
		rc-update add local
	else
		echo "/swapfile swap swap defaults 0 0" >> /etc/fstab
	fi

	echo -e "虚拟内存大小已调整为${gl_huang}${new_swap}${gl_bai}MB"
}



check_swap() {

swap_total=$(free -m | awk 'NR==3{print $2}')

 # 判断是否需要创建虚拟内存
if [ "$swap_total" -gt 0 ]; then
	:
else
	new_swap=1024
	add_swap
fi

}









ldnmp_v() {

	  # 获取nginx版本
	  nginx_version=$(docker exec nginx nginx -v 2>&1)
	  nginx_version=$(echo "$nginx_version" | grep -oP "nginx/\K[0-9]+\.[0-9]+\.[0-9]+")
	  echo -n -e "nginx : ${gl_huang}v$nginx_version${gl_bai}"

	  # 获取mysql版本
	  dbrootpasswd=$(grep -oP 'MYSQL_ROOT_PASSWORD:\s*\K.*' /home/web/docker-compose.yml | tr -d '[:space:]')
	  mysql_version=$(docker exec mysql mysql -u root -p"$dbrootpasswd" -e "SELECT VERSION();" 2>/dev/null | tail -n 1)
	  echo -n -e "            mysql : ${gl_huang}v$mysql_version${gl_bai}"

	  # 获取php版本
	  php_version=$(docker exec php php -v 2>/dev/null | grep -oP "PHP \K[0-9]+\.[0-9]+\.[0-9]+")
	  echo -n -e "            php : ${gl_huang}v$php_version${gl_bai}"

	  # 获取redis版本
	  redis_version=$(docker exec redis redis-server -v 2>&1 | grep -oP "v=+\K[0-9]+\.[0-9]+")
	  echo -e "            redis : ${gl_huang}v$redis_version${gl_bai}"

	  echo "------------------------"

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

# 安装/更新的默认 MySQL 标签；37 菜单使用所选标签，跨线通过数据副本试升才切换。
ldnmp_default_mysql_version="9.7"
ldnmp_default_php_version="8.3"
ldnmp_default_php74_version="8.4"
ldnmp_selected_mysql_version="$ldnmp_default_mysql_version"
ldnmp_selected_php_version="$ldnmp_default_php_version"
ldnmp_selected_ioncube="n"

ldnmp_detect_current_versions() {
  local cur_mysql cur_php
  cur_mysql=$(docker exec mysql mysqld --version 2>/dev/null | grep -aoE 'Ver [0-9]+\.[0-9]+\.[0-9]+' | head -n1 | awk '{print $2}')
  cur_php=$(docker exec php php -r 'echo PHP_VERSION;' 2>/dev/null)
  [ -n "$cur_mysql" ] && echo "当前 MySQL：$cur_mysql"
  [ -n "$cur_php" ] && echo "当前 PHP：$cur_php"
}

# 两套 PHP 分别选择 ionCube。
ldnmp_select_ioncube() {
  local answer scope="${1:-main}" prompt
  ldnmp_selected_ioncube="n"
  case "$scope" in
    php74) prompt='是否为第二套 PHP（php74）安装 ionCube Loader？（y/n，回车默认 n）：' ;;
    *) prompt='是否安装ionCube Loader？（y/n，回车默认n）：' ;;
  esac
  while true; do
    if ! read -e -p "$prompt" answer; then
      echo "已取消 ionCube 选择。"
      return 1
    fi
    case "$answer" in
      [Yy]) ldnmp_selected_ioncube="y"; return 0 ;;
      ""|[Nn]) return 0 ;;
      *) echo "输入无效，请按提示选择。" ;;
    esac
  done
}

ldnmp_select_install_php74_ioncube() {
  ldnmp_install_php74_ioncube=$(ldnmp_select_ioncube php74 >&2 && printf '%s' "$ldnmp_selected_ioncube")
}

ldnmp_apply_ioncube() {
  local actual_php service="${1:-php}"
  case "$service" in php|php74) ;; *) return 1;; esac
  actual_php=$(docker exec "$service" php -n -r 'echo PHP_MAJOR_VERSION,".",PHP_MINOR_VERSION;') || { echo "读取 PHP 实际版本失败。"; return 1; }
  [ -n "$actual_php" ] || { echo "PHP 实际版本为空。"; return 1; }
  # 先清理旧加载项，避免旧版本 Loader 阻止 PHP/扩展安装工具启动。
  # 仅删除 ionCube 的加载行和专属 .so，保留同一 ini 中的其他设置。
  if ! docker exec -i "$service" sh -s <<'IONCUBE_CLEANUP'
set -eu
ini_dir="${PHP_INI_DIR:-/usr/local/etc/php}"
ext_dir=$(php -n -r 'echo ini_get("extension_dir");')
for file in "$ini_dir/php.ini" "$ini_dir"/conf.d/*.ini; do
  [ -f "$file" ] || continue
  if grep -Ei '^[[:space:]]*(zend_extension|extension)[[:space:]]*=.*ioncube' "$file" >/dev/null; then
    sed -i '/^[[:space:]]*[Zz][Ee][Nn][Dd]_[Ee][Xx][Tt][Ee][Nn][Ss][Ii][Oo][Nn][[:space:]]*=.*[Ii][Oo][Nn][Cc][Uu][Bb][Ee]/d; /^[[:space:]]*[Ee][Xx][Tt][Ee][Nn][Ss][Ii][Oo][Nn][[:space:]]*=.*[Ii][Oo][Nn][Cc][Uu][Bb][Ee]/d' "$file"
  fi
 done
for file in "$ext_dir"/ioncube*.so; do
  [ -f "$file" ] || continue
  rm -f "$file"
done
IONCUBE_CLEANUP
  then
    echo "清理旧 ionCube 失败，请检查只读挂载或文件权限。"
    return 1
  fi
  if [ "${ldnmp_selected_ioncube:-n}" = "y" ]; then
    echo "正在安装适配 PHP ${actual_php} 的 ionCube Loader……"
    docker exec "$service" install-php-extensions ioncube_loader || { echo "$service 的 ionCube 安装失败。"; return 1; }
    # Loader 必须在 OPcache 前加载，00 前缀优先于常规扩展配置。
    docker exec "$service" sh -ec '
      dir="${PHP_INI_DIR:-/usr/local/etc/php}/conf.d"
      for file in "$dir"/*.ini; do
        [ -f "$file" ] || continue
        if grep -Ei "^[[:space:]]*zend_extension[[:space:]]*=.*ioncube" "$file" >/dev/null; then
          [ "$file" = "$dir/00-ioncube.ini" ] || mv "$file" "$dir/00-ioncube.ini"
        fi
      done
    ' || { echo "调整 ionCube 加载顺序失败。"; return 1; }
  fi
  docker exec "$service" php-fpm -t || { echo "$service 的 PHP-FPM 配置检查失败。"; return 1; }
  docker restart "$service" >/dev/null || { echo "$service 重启失败。"; return 1; }
  if [ "${ldnmp_selected_ioncube:-n}" = "y" ]; then
    docker exec "$service" php -r 'exit(extension_loaded("ionCube Loader") && function_exists("ioncube_loader_version") ? 0 : 1);' || { echo "ionCube 未成功加载，不能确认配置完成。"; return 1; }
    echo "$service：ionCube Loader 已启用（PHP ${actual_php}）。"
  else
    docker exec "$service" php -r 'exit(extension_loaded("ionCube Loader") || function_exists("ioncube_loader_version") ? 1 : 0);' || { echo "ionCube 仍然加载或 PHP 检查失败。"; return 1; }
    echo "$service：ionCube Loader 未启用（PHP ${actual_php}）。"
  fi
}

ldnmp_show_php74_update() {
  local actual
  if actual=$(docker exec php74 php -n -r 'echo PHP_VERSION;' 2>/dev/null) && [ -n "$actual" ]; then
    printf '7. 更新php74（实际运行版本：%bv%s%b）\n' "${gl_lv:-}" "$actual" "${gl_bai:-}"
  else
    printf '7. 更新php74（实际运行版本：%b无法读取%b）\n' "${gl_hong:-}" "${gl_bai:-}"
  fi
}

ldnmp_confirm_mysql_version() {
  local answer
  while true; do
    printf '回车确认mysql版本号（当前 %s）: ' "$ldnmp_default_mysql_version" >&2
    read -r answer || return 1
    [ -z "$answer" ] && return 0
    printf '此处不选择版本；请直接回车确认，或按 Ctrl+C 取消。\n' >&2
  done
}

ldnmp_select_versions() {
  local php_version
  ldnmp_detect_current_versions
  ldnmp_confirm_mysql_version || return 1
  read -e -p "请输入php版本号 （如: 7.4 8.0 8.1 8.2 8.3 8.4 8.5）（回车默认$ldnmp_default_php_version）: " php_version || return 1
  php_version=${php_version:-$ldnmp_default_php_version}
  ldnmp_selected_mysql_version="$ldnmp_default_mysql_version"
  ldnmp_selected_php_version="$php_version"
  ldnmp_select_ioncube "${1:-main}" || return 1
}

ldnmp_apply_versions() {
  local mysql_version="${1:-$ldnmp_selected_mysql_version}"
  local php_version="${2:-$ldnmp_selected_php_version}"
  local compose_file="${3:-/home/web/docker-compose.yml}"
  local php74_version="${4:-}"
  ldnmp_compose_set_image mysql "mysql:${mysql_version}" "$compose_file" || return 1
  ldnmp_compose_set_image php "php:${php_version}-fpm-alpine" "$compose_file" || return 1
  [ -z "$php74_version" ] || ldnmp_compose_set_image php74 "php:${php74_version}-fpm-alpine" "$compose_file" || return 1
  ldnmp_compose_set_image nginx "nginx:alpine" "$compose_file" || return 1
  ldnmp_compose_set_image redis "redis:alpine" "$compose_file"
}
ldnmp_show_default_versions() {
  echo -e "${gl_huang}默认版本策略 包括安装 还原全站数据 更新完整环境${gl_bai}"
  echo -e "1. nginx：${gl_lv}最新${gl_bai}"
  echo -e "2. mysql：${gl_hong}默认${ldnmp_default_mysql_version}${gl_bai}"
  echo -e "3. php：${gl_hong}默认${ldnmp_default_php_version}，可选 8.4/8.5${gl_bai}"
  echo -e "4. redis：${gl_lv}最新${gl_bai}"
  echo -e "5. php74：${gl_hong}默认${ldnmp_default_php74_version}${gl_bai}"
  echo "------------------------"
}
# Nginx 文件日志按大小轮转：保留份数不含当前日志；修改后安装/更新 nginx 生效。
ldnmp_nginx_log_keep=7
ldnmp_nginx_log_size_mb=30
ldnmp_nginx_error_log_keep=7
ldnmp_nginx_error_log_size_mb=10
ldnmp_nginx_log_check_seconds=30

ldnmp_render_nginx_log_rotation() {
  local keep="$ldnmp_nginx_log_keep" size="$ldnmp_nginx_log_size_mb" interval="$ldnmp_nginx_log_check_seconds"
  local error_keep="$ldnmp_nginx_error_log_keep" error_size="$ldnmp_nginx_error_log_size_mb"
  local value
  for value in "$keep" "$size" "$error_keep" "$error_size" "$interval"; do
    case "$value" in ''|*[!0-9]*|0|0*) echo "Nginx 日志轮转参数必须为不带前导零的正整数。" >&2; return 1 ;; esac
    [ "${#value}" -le 6 ] || { echo "Nginx 日志轮转参数过大。" >&2; return 1; }
  done
  {
    printf '#!/bin/sh\nACCESS_KEEP=%s\nACCESS_SIZE_MB=%s\nERROR_KEEP=%s\nERROR_SIZE_MB=%s\nCHECK_SECONDS=%s\n' "$keep" "$size" "$error_keep" "$error_size" "$interval"
    cat <<'NGINX_ROTATE'
# Executed by the official nginx entrypoint, not by host cron.
if [ "${1:-}" != "--worker" ]; then
    "$0" --worker &
    exit 0
fi
# Wait for nginx to start; container termination stops this worker as well.
while [ ! -s /var/run/nginx.pid ]; do sleep 1; done
while :; do
    pid=$(cat /var/run/nginx.pid 2>/dev/null) || exit 0
    kill -0 "$pid" 2>/dev/null || exit 0
    rotated=0
    for log in /var/log/nginx/access.log /var/log/nginx/error.log; do
        case "$log" in
            */access.log) KEEP=$ACCESS_KEEP; limit=$((ACCESS_SIZE_MB * 1024 * 1024)) ;;
            */error.log) KEEP=$ERROR_KEEP; limit=$((ERROR_SIZE_MB * 1024 * 1024)) ;;
        esac
        # Never follow a symlink (e.g. image defaults pointing to stdout).
        [ ! -L "$log" ] || continue
        if [ ! -f "$log" ]; then
            # Retry a previous reopen failure without shifting any archives.
            [ ! -f "$log.1" ] || rotated=1
            continue
        fi
        bytes=$(stat -c %s "$log" 2>/dev/null) || continue
        [ "$bytes" -ge "$limit" ] || continue
        # Drop only numeric archives outside the configured retention count.
        for archive in "$log".*; do
            suffix=${archive##*.}
            case "$suffix" in ''|*[!0-9]*) continue ;; esac
            [ "$suffix" -lt "$KEEP" ] 2>/dev/null || rm -f -- "$archive"
        done
        n=$((KEEP - 1))
        while [ "$n" -ge 1 ]; do
            if [ -f "$log.$n" ]; then
                mv -f -- "$log.$n" "$log.$((n + 1))" || exit 1
            fi
            n=$((n - 1))
        done
        # nginx keeps writing to this inode until USR1 reopens the active path.
        mv -f -- "$log" "$log.1" || exit 1
        rotated=1
    done
    if [ "$rotated" = 1 ]; then
        nginx -s reopen || printf '%s\n' 'Nginx log reopen failed; will retry.' >&2
    fi
    sleep "$CHECK_SECONDS"
done
NGINX_ROTATE
  }
}

ldnmp_restore_nginx_log_rotation_on_entry() (
  local root=/home/web dir hook staged
  dir=$root/log/nginx-log
  hook=$dir/nginx-logrotation.sh
  [[ -f $root/docker-compose.yml ]] || return 0
  [[ ! -L $root && ! -L $root/log && ! -L $dir && ! -L $hook ]] || return 1
  [[ ! -e $hook ]] || { [[ -f $hook ]]; return; }
  mkdir -p -- "$dir" || return 1
  staged=$(mktemp "$dir/.nginx-logrotation.XXXXXX") || return 1
  trap 'rm -f -- "$staged"' EXIT
  ldnmp_render_nginx_log_rotation > "$staged" && sh -n "$staged" && chmod 0755 "$staged" || return 1
  ln -T -- "$staged" "$hook" 2>/dev/null || [[ -f $hook && ! -L $hook ]]
)

ldnmp_prepare_nginx_log_rotation() (
  command -v python3 >/dev/null 2>&1 || install python3
  command -v python3 >/dev/null 2>&1 || return 1
  local root=/home/web dir=/home/web/log/nginx-log hook staged
  hook=$dir/nginx-logrotation.sh
  [[ ! -L $root && ! -L $root/log && ! -L $dir && ! -L $root/log/nginx && ! -L $hook && ! -L $root/docker-compose.yml ]] || return 1
  [[ ! -e $hook || -f $hook ]] || return 1
  mkdir -p -- "$dir" "$root/log/nginx" || return 1
  staged=$(mktemp "$dir/.nginx-logrotation.XXXXXX") || return 1
  trap 'rm -f -- "$staged"' EXIT
  ldnmp_render_nginx_log_rotation > "$staged" && [ -s "$staged" ] && sh -n "$staged" && chmod 0755 "$staged" || return 1
  # Add a read-only entrypoint hook mount only; leave ports/images/other mounts intact.
  python3 - "$root/docker-compose.yml" <<'PY' || return 1
import pathlib, re, sys
path = pathlib.Path(sys.argv[1])
lines = path.read_text().splitlines(True)
start = next((i for i, line in enumerate(lines) if re.fullmatch(r'  nginx:\s*\n?', line)), None)
if start is None:
    raise SystemExit('未找到标准 nginx Compose 服务，未添加轮转挂载。')
end = next((i for i in range(start+1, len(lines)) if lines[i].strip() and not lines[i].lstrip().startswith('#') and len(lines[i])-len(lines[i].lstrip()) <= 2), len(lines))
mount = '      - ./log/nginx-log/nginx-logrotation.sh:/docker-entrypoint.d/nginx-logrotation.sh:ro\n'
hook_target = ':/docker-entrypoint.d/nginx-logrotation.sh:'
existing = [i for i in range(start+1, end) if hook_target in lines[i]]
if existing:
    # 只维护当前入口脚本的挂载，删除重复项。
    lines[existing[0]] = mount
    for i in reversed(existing[1:]):
        del lines[i]
    updated = ''.join(lines)
    if updated != path.read_text():
        path.write_text(updated)
    raise SystemExit(0)
vol = next((i for i in range(start+1, end) if re.fullmatch(r'    volumes:\s*\n?', lines[i])), None)
if vol is None:
    raise SystemExit('未找到 nginx volumes 列表，未添加轮转挂载。')
lines.insert(vol+1, mount)
path.write_text(''.join(lines))
PY
  if [ -f "$hook" ] && cmp -s -- "$staged" "$hook"; then
    chmod 0755 -- "$hook"
  else
    mv -fT -- "$staged" "$hook"
  fi
)

ldnmp_generate_mysql_credentials() {
  local generated
  generated=$(python3 -c 'import secrets, string
alphabet = string.ascii_letters + string.digits
def token(length):
    return secrets.choice(string.ascii_letters) + "".join(secrets.choice(alphabet) for _ in range(length - 1))
print(token(28), token(8), token(18))') || return 1
  read -r dbrootpasswd dbuse dbusepasswd <<< "$generated"
  [[ "$dbrootpasswd" =~ ^[A-Za-z0-9]{28}$ && "$dbuse" =~ ^[A-Za-z][A-Za-z0-9]{7}$ && "$dbusepasswd" =~ ^[A-Za-z0-9]{18}$ ]]
}

install_ldnmp_conf() {
  local required_mode="${1:-}"
  case "$required_mode" in socket|nginx) ;; *) return 1 ;; esac
    (
      local stage candidate dbrootpasswd dbuse dbusepasswd file dir
      stage=$(mktemp -d /home/.kejilion-lnmp-install.XXXXXX) || return 1
      trap 'rm -rf -- "$stage"' EXIT
      candidate="$stage/docker-compose.yml"
      umask 077
      wget -O "$candidate" ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/docker/main/LNMP-docker-compose-10.yml &&
        ldnmp_validate_socket_compose "$candidate" || return 1
      mkdir -p "$stage"/{conf.d,certs} || return 1
      wget -O "$stage/nginx.conf" ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/nginx/main/nginx10.conf &&
        wget -O "$stage/conf.d/default.conf" ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/nginx/main/default10.conf &&
        [ -s "$stage/nginx.conf" ] && [ -s "$stage/conf.d/default.conf" ] && default_server_ssl "$stage/certs" || return 1
      ldnmp_generate_mysql_credentials || return 1
      sed -Ei -e "s#^([[:blank:]]+MYSQL_ROOT_PASSWORD:[[:blank:]]*).*#\1$dbrootpasswd#" -e "s#^([[:blank:]]+MYSQL_USER:[[:blank:]]*).*#\1$dbuse#" -e "s#^([[:blank:]]+MYSQL_PASSWORD:[[:blank:]]*).*#\1$dbusepasswd#" "$candidate" &&
        ldnmp_apply_versions "$ldnmp_selected_mysql_version" "$ldnmp_selected_php_version" "$candidate" "${ldnmp_selected_php74_version:-}" &&
        ldnmp_validate_socket_compose "$candidate" || return 1
      [ ! -L /home/web ] && [ ! -e /home/web/docker-compose.yml ] && [ ! -L /home/web/docker-compose.yml ] || return 1
      for dir in html mysql certs conf.d redis log log/nginx letsencrypt letsencrypt/.well-known letsencrypt/.well-known/acme-challenge; do
        [ ! -L "/home/web/$dir" ] || return 1
      done
      (umask 022; mkdir -p /home/web/{html,mysql,certs,conf.d,redis,log/nginx,letsencrypt/.well-known/acme-challenge}) || return 1
      # Commit Compose last; it is the existing-install marker checked by the menu.
      for file in nginx.conf conf.d/default.conf certs/{default_server.key,default_server.crt,ticket12.key,ticket13.key}; do
        mv -fT -- "$stage/$file" "/home/web/$file" || return 1
      done
      local pending="/home/web/.kejilion-install-$required_mode" marker="$stage/install-pending"
      (set -o pipefail; sha256sum "$candidate" | cut -d ' ' -f 1 > "$marker") || return 1
      ln -T -- "$marker" "$pending" || return 1
      if ! ln -T -- "$candidate" /home/web/docker-compose.yml; then
        rm -f -- "$pending"
        return 1
      fi
    )
}

ldnmp_install_pending() {
  local mode="$1" path="/home/web/.kejilion-install-$1" owner expected
  [ -f "$path" ] && [ ! -L "$path" ] && [ ! -L /home/web/docker-compose.yml ] || return 1
  owner=$(stat -c '%u:%a' -- "$path") || return 1
  [ "$owner" = 0:600 ] && read -r expected < "$path" && [[ "$expected" =~ ^[[:xdigit:]]{64}$ ]] || return 1
  local actual
  actual=$(sha256sum /home/web/docker-compose.yml) || return 1
  [ "${actual%% *}" = "$expected" ]
}

ldnmp_refresh_install_pending() {
  local mode="$1" actual path
  [ -n "$mode" ] || return 0
  path="/home/web/.kejilion-install-$mode"
  [ -f "$path" ] && [ ! -L "$path" ] || return 1
  actual=$(sha256sum /home/web/docker-compose.yml) || return 1
  printf '%s\n' "${actual%% *}" > "$path"
}





ldnmp_use_official_alpine_source() {
  local service="$1"
  case "$service" in php|php74) ;; *) return 1 ;; esac
  docker exec "$service" sed -Ei \
    's#https?://(dl-cdn\.alpinelinux\.org|cdn\.alpinelinux\.org|mirrors\.aliyun\.com)/(alpine/)?(v[0-9]+\.[0-9]+|edge)/#https://cdn.alpinelinux.org/\3/#g' \
    /etc/apk/repositories
}

ldnmp_validate_socket_compose() {
  local compose_file="$1"
  (set -o pipefail; docker compose -f "$compose_file" config --format json | python3 -c '
import json, sys
s = json.load(sys.stdin)["services"]
if s["nginx"].get("network_mode") != "host":
    sys.exit("10 → 1 只支持 Host + Unix Socket，请先发布新版 Compose 模板。")
def source(name, target):
    return next((v["source"] for v in s[name].get("volumes", []) if v["type"] == "volume" and v["target"] == target), None)
for name in ("php", "php74"):
    path = "/run/" + name
    a = source("nginx", path)
    if not a or a != source(name, path):
        sys.exit(name + " 缺少与 Nginx 共用的 Socket 卷。")
')
}

ldnmp_validate_restore_socket() (
  local candidate probe
  cd /home/ || return 1
  probe=$(mktemp -d /home/.kejilion-lnmp-restore.XXXXXX) || return 1
  trap 'rm -rf -- "$probe"' EXIT
  candidate="$probe/docker-compose.yml"
  python3 - "$1" "$candidate" <<'LDNMP_RESTORE_CHECK' || return 1
import pathlib, sys, tarfile
try:
    destination = pathlib.Path(sys.argv[2])
    socket_files = {f'web/php-fpm/{name}.conf' for name in ('php', 'php74')}
    overrides = {}
    with tarfile.open(sys.argv[1], 'r|gz') as archive:
        found = None
        for member in archive:
            name = (member.name[2:] if member.name.startswith('./') else member.name).rstrip('/')
            if name == 'web/php-fpm' and not member.isdir():
                raise ValueError('备份中的 PHP Socket 配置目录无效。')
            if name in socket_files:
                if name in overrides or not member.isfile() or not 0 < member.size <= 65536:
                    raise ValueError('备份中的 PHP Socket 配置重复或不是有效的普通文件。')
                overrides[name] = archive.extractfile(member).read()
            if name != 'web/docker-compose.yml':
                continue
            if found is not None or not member.isfile() or not 0 < member.size <= 1024 * 1024:
                raise ValueError('备份中的 Compose 重复或不是有效的普通文件。')
            found = archive.extractfile(member).read()
        if not found:
            raise ValueError('备份缺少 web/docker-compose.yml。')
    destination.write_bytes(found)
    for name, data in overrides.items():
        path = destination.parent.joinpath(*pathlib.PurePosixPath(name).parts[1:])
        path.parent.mkdir(exist_ok=True)
        path.write_bytes(data)
except (OSError, ValueError, tarfile.TarError) as exc:
    sys.exit(f'备份预检失败：{exc}')
LDNMP_RESTORE_CHECK
  ldnmp_validate_socket_compose "$candidate" || return 1
  ldnmp_prepare_php_socket_binds "$candidate" "$probe" php php74 || return 1
  (set -o pipefail; docker compose -f "$candidate" config --format json | python3 -c '
import json,sys
image=json.load(sys.stdin)["services"]["php74"].get("image")
if not image:
    sys.exit("备份没有明确指定 php74 镜像。")
')
)

ldnmp_pull_stack_images() {
  local image
  for image in nginx:alpine "mysql:$1" "php:$2-fpm-alpine" "php:$3-fpm-alpine" redis:alpine; do
    docker pull "$image" || return 1
  done
}

ldnmp_extract_restore_tree() {
  python3 - "$1" "$2" <<'LDNMP_RESTORE_TREE'
import posixpath, sys, tarfile

def path(name):
    name = name.removeprefix('./').rstrip('/')
    if (name != 'web' and not name.startswith('web/')) or any(p in ('', '.', '..') for p in name.split('/')):
        raise ValueError('备份包含无效路径')
    return name

with tarfile.open(sys.argv[1], 'r:gz') as archive:
    entries = {}
    runtime_socket = 'web/mysql/mysql.sock'
    for item in archive:
        name = path(item.name)
        relative = name.removeprefix('web/').split('/')[0]
        if relative in ('auto_cert_renewal.sh', 'LDNMP-ScheduledUpgrade.sh', 'LDNMP-upgrade.sh') or relative.startswith(('.auto_cert_renewal.', '.kejilion-update.work', '.ldnmp-publish.')):
            continue
        if name in entries or not (item.isdir() or item.isfile() or item.issym() or item.islnk()):
            raise ValueError(f'重复或不支持的成员：{name}')
        if name == runtime_socket and not (item.issym() and item.linkname == '/var/run/mysqld/mysqld.sock'):
            raise ValueError(f'MySQL 运行时 Socket 链接与预期不符：{name}')
        entries[name] = item
    if 'web' not in entries or not entries['web'].isdir() or 'web/docker-compose.yml' not in entries or not entries['web/docker-compose.yml'].isfile():
        raise ValueError('备份缺少 web 目录或 Compose 文件')
    for name, item in entries.items():
        parent = posixpath.dirname(name)
        while parent:
            if parent in entries and not entries[parent].isdir():
                raise ValueError(f'成员经过非目录父路径：{name}')
            parent = posixpath.dirname(parent)
        if item.issym() and name != runtime_socket and not posixpath.normpath(posixpath.join(posixpath.dirname(name), item.linkname)).startswith('web/'):
            raise ValueError(f'符号链接指向网站目录外：{name}')
        if item.islnk() and (path(item.linkname) not in entries or not entries[path(item.linkname)].isfile()):
            raise ValueError(f'硬链接缺少普通文件目标：{name}')
    def checked(item, destination):
        tarfile.data_filter(item, destination)
        if item.islnk():
            return item.replace(mode=entries[path(item.linkname)].mode & 0o777)
        return item.replace(mode=item.mode & 0o777)
    # MySQL recreates this container-local runtime link on startup; never extract it.
    ordinary = [item for name, item in entries.items() if name != runtime_socket and not item.islnk()]
    hardlinks = [item for item in entries.values() if item.islnk()]
    archive.extractall(sys.argv[2], members=ordinary + hardlinks, numeric_owner=True, filter=checked)
LDNMP_RESTORE_TREE
}

ldnmp_full_restore() (
  local archive="$1" extension_version="$2" root="${3:-/home/web}" work previous config service cid image status ref line
  local phase=prepare had_tree=n had_compose=n restore_probe= mysql_data mysql_image mysql_password mysql_site_user mysql_site_password
  local -a running=() old=() recovery_refs=()
  [[ ${root##*/} = web && ! -L $root && ! -L $root/docker-compose.yml ]] || return 1
  archive=$(realpath -e -- "$archive") && cd -- "${root%/*}" || return 1
  case "$archive" in "$root"/*) echo '请先将备份压缩包移到网站目录外，避免切换时随旧目录一起清理。' >&2; return 1 ;; esac
  exec 8>/run/kejilion-ldnmp-update.lock && flock -n 8 || return 1
  if [ -e /home/.kejilion-mysql-upgrade-backup ] || [ -L /home/.kejilion-mysql-upgrade-backup ]; then
    echo '存在待处理的 MySQL 更新备份，未继续全站还原。' >&2; return 1
  fi
  work="${root%/*}/.kejilion-LDNMP.restore"
  if [ -e "$work" ] || [ -L "$work" ]; then
    printf '已有还原工作目录：%s。请先核对并处理，未覆盖或停止环境。\n' "$work" >&2
    return 1
  fi
  line=$(docker image ls -q --filter 'reference=kejilion-restore/*:ldnmp') || return 1
  if [ -n "$line" ]; then
    echo '仍有上次 LDNMP 回滚镜像标签，请先核对是否仍在使用；未覆盖或停止环境。' >&2
    return 1
  fi
  (umask 077; mkdir -- "$work") || return 1
  previous="$work/previous"
  config="$work/web/docker-compose.yml"
  old=(docker compose --project-directory "$root" -f "$root/docker-compose.yml")
  ldnmp_finish_full_restore() {
    local rc=$? recovered=y
    trap - EXIT
    trap '' INT TERM HUP
    if [ -n "$restore_probe" ] && ! ldnmp_mysql_remove_probe "$restore_probe"; then
      printf '试升容器清理未确认，保留工作目录：%s\n' "$work" >&2
      exit 1
    fi
    case "$phase" in
      prepare)
        if ((${#recovery_refs[@]})) && ! docker image rm "${recovery_refs[@]}" >/dev/null; then
          printf '临时镜像清理失败；请检查：%s\n' "$work" >&2
        else
          rm -rf --one-file-system -- "$work"
        fi ;;
      stopping|old_saved|swapped)
        if [ "$phase" = swapped ] || { [ "$phase" = old_saved ] && [ ! -e "$work/web" ] && [ -d "$root" ]; }; then
          "${old[@]}" down || recovered=n
          if [ "$recovered" = y ]; then mv -T -- "$root" "$work/failed" || recovered=n; fi
        fi
        if [ "$recovered" = y ] && [ -d "$previous" ]; then mv -T -- "$previous" "$root" || recovered=n; fi
        if [ "$recovered" = y ] && [ "$had_compose" = y ]; then
          cp -p -- "$work/rollback.yml" "$root/.kejilion-restore-compose" &&
            mv -fT -- "$root/.kejilion-restore-compose" "$root/docker-compose.yml" || recovered=n
          if [ "$recovered" = y ] && ((${#running[@]})); then
            "${old[@]}" up -d --no-deps --no-build --pull never "${running[@]}" || recovered=n
            if [ "$recovered" = y ]; then
              for service in "${running[@]}"; do ldnmp_update_readiness "$service" || recovered=n; done
            fi
          fi
        fi
        if [ "$recovered" = y ]; then
          printf '还原失败，原目录和原运行服务已恢复；恢复资料：%s\n' "$work" >&2
        else
          printf '还原失败，自动回滚未确认；请保留并检查：%s\n' "$work" >&2
        fi
        rc=1 ;;
      complete)
        if { ((${#recovery_refs[@]} == 0)) || docker image rm "${recovery_refs[@]}" >/dev/null; } &&
           ldnmp_mysql_cleanup_backup "$work"; then
          echo '还原成功，已清理临时回滚目录和镜像标签。'
        else
          printf '还原已成功，但临时回滚资料清理未完成：%s\n' "$work" >&2
        fi
        : ;;
    esac
    return "$rc"
  }
  trap ldnmp_finish_full_restore EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  trap 'exit 129' HUP
  ldnmp_extract_restore_tree "$archive" "$work" || return 1
  ldnmp_apply_versions "$ldnmp_selected_mysql_version" "$ldnmp_selected_php_version" "$config" "$ldnmp_selected_php74_version" || return 1
  ldnmp_validate_socket_compose "$config" && ldnmp_prepare_php_socket_binds "$config" "$work/web" php php74 || return 1
  docker compose --project-directory "$work/web" -f "$config" config --format json > "$work/candidate.json" || return 1
  python3 - "$work/candidate.json" "$work/web" <<'LDNMP_RESTORE_MOUNTS' || return 1
import json, pathlib, sys
services = json.load(open(sys.argv[1]))['services']
root = pathlib.Path(sys.argv[2]).resolve()
for name, target in (('mysql', '/var/lib/mysql'), ('redis', '/data')):
    mounts = [v for v in services[name].get('volumes', []) if v['target'] == target]
    if len(mounts) != 1 or mounts[0]['type'] != 'bind' or not pathlib.Path(mounts[0]['source']).resolve().is_relative_to(root):
        sys.exit(f'{name} 的数据必须随备份还原到独立目录，未停止原环境。')
    if not pathlib.Path(mounts[0]['source']).is_dir():
        sys.exit(f'备份缺少 {name} 数据目录，未停止原环境。')
LDNMP_RESTORE_MOUNTS
  mysql_data=$(ldnmp_mysql_restore_value "$work/candidate.json" "$work/web" data) &&
    mysql_password=$(ldnmp_mysql_restore_value "$work/candidate.json" "$work/web" password) &&
    mysql_site_user=$(ldnmp_mysql_restore_value "$work/candidate.json" "$work/web" user) &&
    mysql_site_password=$(ldnmp_mysql_restore_value "$work/candidate.json" "$work/web" site-password) || return 1
  mysql_image=$(docker image inspect "mysql:$ldnmp_selected_mysql_version" --format '{{.Id}}') || return 1
  ldnmp_mysql_probe_available kejilion-mysql-restore-probe || return 1
  echo '正在用隔离副本验证备份数据库，原环境继续运行……'
  cp -a --reflink=auto --sparse=always -- "$mysql_data" "$work/mysql-probe-data" || return 1
  restore_probe=kejilion-mysql-restore-probe
  MYSQL_USER="$mysql_site_user" MYSQL_PASSWORD="$mysql_site_password" ldnmp_mysql_probe_upgrade \
    "$restore_probe" "$mysql_image" "$work/mysql-probe-data" "$mysql_password" "$work/restore-sites" || return 1
  restore_probe= mysql_password= mysql_site_password=
  rm -rf --one-file-system -- "$work/mysql-probe-data" || return 1
  ldnmp_fetch_latest_php_extension_installer "$work/php-installer" >/dev/null || {
    echo 'PHP 扩展安装器预下载失败，未停止原环境。' >&2; return 1;
  }
  [ ! -d "$root" ] || had_tree=y
  if [ -f "$root/docker-compose.yml" ]; then
    had_compose=y
    cp -p -- "$root/docker-compose.yml" "$work/rollback.yml" || return 1
    "${old[@]}" config --services > "$work/services" || return 1
    while IFS= read -r service; do
      case "$service" in nginx|mysql|redis|php|php74) ;; *) echo "原 Compose 含额外服务：$service，未停止环境。" >&2; return 1 ;; esac
      cid=$("${old[@]}" ps -a -q --no-trunc "$service") || return 1
      [ -n "$cid" ] || continue
      [[ "$cid" =~ ^[a-f0-9]{64}$ ]] || return 1
      line=$(docker inspect --type container -f '{{.Image}} {{.State.Status}}' "$cid") || return 1
      read -r image status <<< "$line"
      case "$status" in running) running+=("$service") ;; exited|created) ;; *) return 1 ;; esac
      ref="kejilion-restore/$service:ldnmp"
      case "$service" in
        php|php74) docker commit --pause=false "$cid" "$ref" >/dev/null || return 1 ;;
        *) docker image tag "$image" "$ref" || return 1 ;;
      esac
      recovery_refs+=("$ref")
      ldnmp_compose_set_image "$service" "$ref" "$work/rollback.yml" || return 1
    done < "$work/services"
    docker compose --project-directory "$root" -f "$work/rollback.yml" config -q || return 1
  fi
  for line in auto_cert_renewal.sh .auto_cert_renewal.tmp; do
    if [ -f "$root/$line" ] && [ ! -L "$root/$line" ]; then
      cp -p -- "$root/$line" "$work/web/$line" || return 1
    fi
  done
  line=LDNMP-ScheduledUpgrade.sh
  if [ -f "$root/$line" ] && [ ! -L "$root/$line" ] &&
     [ "$(stat -c '%u:%g:%a' -- "$root/$line")" = 0:0:700 ] &&
     grep -Fxq '# LDNMP_SCHEDULE_API=1' "$root/$line"; then
    cp -p -- "$root/$line" "$work/web/$line" || return 1
  fi
  [ "$(docker image inspect "mysql:$ldnmp_selected_mysql_version" --format '{{.Id}}')" = "$mysql_image" ] || {
    echo 'MySQL 目标镜像已变化，未停止原环境。' >&2; return 1;
  }
  phase=stopping
  if [ "$had_compose" = y ]; then "${old[@]}" down || return 1; fi
  if [ "$had_tree" = y ]; then mv -T -- "$root" "$previous" || return 1; fi
  phase=old_saved
  mv -T -- "$work/web" "$root" || return 1
  phase=swapped
  check_port && LDNMP_PREPARED_PHP_INSTALLER="$work/php-installer/install-php-extensions" install_ldnmp '' "$extension_version" y || return 1
  [ "$(docker inspect --type container --format '{{.Image}}' mysql)" = "$mysql_image" ] || return 1
  ldnmp_mysql_site_inventory > "$work/restore-sites.after" &&
    cmp -s -- "$work/restore-sites" "$work/restore-sites.after" &&
    ldnmp_mysql_check_site_tables "$work/restore-sites" "$work/restore-sites.sql" || return 1
  phase=complete
  install_certbot
  return 0
)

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

ldnmp_convert_site_fastcgi() {
  local conf_dir="$1" file
  for file in "$conf_dir"/*.conf; do
    [ -f "$file" ] && [ ! -L "$file" ] || continue
    grep -Eq '^[[:space:]]*fastcgi_pass[[:space:]]+php(74)?:9000[[:space:]]*;' "$file" || continue
    sed -Ei 's|^([[:space:]]*fastcgi_pass[[:space:]]+)(php(74)?):9000[[:space:]]*;|\1unix:/run/\2/php-fpm.sock;|' "$file" || return 1
  done
  return 0
}

ldnmp_install_latest_site_package() (
  set -o pipefail
  local app="$1" destination="$2" work url source
  case "$app" in discuz|kodbox) ;; *) return 1 ;; esac
  [ ! -e "$destination" ] && [ ! -L "$destination" ] || return 1
  work=$(mktemp -d "${destination%/*}/.kejilion-site.XXXXXXXX") || return 1
  trap 'rm -rf -- "$work"' EXIT
  case "$app" in
    discuz) source=DiscuzTeam/DiscuzX ;;
    kodbox) source=kalcaddle/kodbox ;;
  esac
  url=$(curl -fsSL --connect-timeout 8 --max-time 20 "https://api.github.com/repos/$source/releases/latest" | python3 -c '
import json, re, sys
app = sys.argv[1]
release = json.load(sys.stdin)
tag = release["tag_name"]
if release.get("draft") or release.get("prerelease"):
    sys.exit("未找到正式版。")
if app == "kodbox" and re.fullmatch(r"[0-9]+(?:\.[0-9]+){2}", tag):
    print(f"https://codeload.github.com/kalcaddle/kodbox/zip/refs/tags/{tag}")
elif app == "discuz" and re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]*", tag):
    expected = f"https://github.com/DiscuzTeam/DiscuzX/releases/download/{tag}/"
    assets = [a["browser_download_url"] for a in release["assets"]
              if re.fullmatch(r"Discuz_[A-Za-z0-9._-]+\.zip", a["name"])
              and a["browser_download_url"] == expected + a["name"]]
    if len(assets) != 1:
        sys.exit("Discuz 正式版未提供唯一的安装 ZIP。")
    print(assets[0])
else:
    sys.exit("无效的站点程序版本。")
' "$app") || return 1
  curl -fsSL --connect-timeout 8 --max-time 90 -o "$work/release.zip" "$url" || return 1
  python3 - "$app" "$work" <<'LDNMP_SITE_ZIP' || return 1
import pathlib, stat, sys, zipfile
app, work = sys.argv[1], pathlib.Path(sys.argv[2])
payload = work / 'payload'
with zipfile.ZipFile(work / 'release.zip') as archive:
    paths = set()
    for item in archive.infolist():
        name = pathlib.PurePosixPath(item.filename)
        kind = stat.S_IFMT(item.external_attr >> 16)
        if (name.is_absolute() or '..' in name.parts or '\\' in item.filename
                or name in paths or kind not in (0, stat.S_IFREG, stat.S_IFDIR)):
            sys.exit('安装 ZIP 含有不支持的路径或文件类型。')
        paths.add(name)
    archive.extractall(payload)
if app == 'discuz':
    if not (payload / 'upload/index.php').is_file() or not (payload / 'upload/install/index.php').is_file():
        sys.exit('Discuz ZIP 缺少安装入口。')
else:
    roots = [root for root in payload.glob('kodbox-*') if (root / 'index.php').is_file()]
    if len(roots) != 1:
        sys.exit('可道云 ZIP 缺少唯一安装目录。')
    roots[0].rename(payload / 'kodbox')
LDNMP_SITE_ZIP
  mv -nT -- "$work/payload" "$destination" && [ ! -e "$work/payload" ]
)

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

ldnmp_append_php_install_steps() {
  local service="$1" redis_version="${2:-}" module setting
  case "$service" in php|php74) ;; *) return 1 ;; esac
  [[ "$redis_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || return 1
  commands+=("docker exec $service install-php-extensions imagick")
  for module in mysqli pdo_mysql gd intl zip exif bcmath opcache; do
    commands+=("docker exec $service install-php-extensions $module > /dev/null 2>&1")
  done
  # 显式版本让安装器正确禁用未安装的 phpser 支持；保留 Redis 编译错误输出。
  commands+=("docker exec $service install-php-extensions redis-$redis_version")
  for setting in upload_max_filesize:50M:uploads post_max_size:50M:post memory_limit:256M:memory \
    max_execution_time:1200:max_execution_time max_input_time:600:max_input_time max_input_vars:3000:max_input_vars; do
    local key="${setting%%:*}" value="${setting#*:}" file="${setting##*:}"
    value="${value%:*}"
    case "$key" in upload_max_filesize|post_max_size) value+=' ' ;; esac
    commands+=("docker exec $service sh -c 'echo \"$key=$value\" > /usr/local/etc/php/conf.d/$file.ini' > /dev/null 2>&1")
  done
  commands+=(
    "docker restart $service > /dev/null 2>&1"
  )
}

ldnmp_install_container_php_extension_installer() (
  local work service asset="${LDNMP_PREPARED_PHP_INSTALLER:-}"
  [ "$#" -gt 0 ] || set -- php php74
  for service; do
    case "$service" in php|php74) ;; *) return 1 ;; esac
  done
  if [ -z "$asset" ]; then
    work=$(mktemp -d) || return 1
    trap 'rm -rf -- "$work"' EXIT
    ldnmp_fetch_latest_php_extension_installer "$work" >/dev/null || return 1
    asset="$work/install-php-extensions"
  fi
  [ -s "$asset" ] || return 1
  for service; do
    docker cp "$asset" "$service:/usr/local/bin/install-php-extensions" &&
      docker exec "$service" chmod +x /usr/local/bin/install-php-extensions || return 1
  done
)

install_ldnmp() {
  local service pending="${1:-}" redis_extension_version="${2:-}" images_prepared="${3:-n}"
  local total_commands i command percentage completed remaining progressBar j
  local -a commands=()
	  if [ -z "$redis_extension_version" ]; then
	    redis_extension_version=$(ldnmp_latest_redis_extension_version) || { echo '无法获取 Redis 扩展最新正式版，未继续安装环境。' >&2; return 1; }
	  fi
	  [[ "$redis_extension_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || return 1
	  ldnmp_validate_socket_compose /home/web/docker-compose.yml || return 1
	  ldnmp_prepare_php_socket_binds /home/web/docker-compose.yml /home/web php php74 || return 1
	  ldnmp_refresh_install_pending "$pending" || return 1
	  if [ "$pending" != expand ]; then
	    check_swap
	    ldnmp_prepare_nginx_log_rotation || { echo "Nginx 日志轮转配置失败，已停止安装。"; return 1; }
	  fi
	  ldnmp_refresh_install_pending "$pending" || return 1
	  cd /home/web || return 1
	  # 浮动标签也要主动拉取；扩容保留正在服务的 Nginx。
	  if [ "$pending" = expand ]; then
	    docker compose pull --policy always mysql php php74 redis || return 1
	  elif [ "$images_prepared" != y ]; then
	    docker compose pull --policy always nginx mysql php php74 redis || return 1
	  fi
	  if [ "$pending" = expand ]; then
	    docker compose up -d --pull never --no-deps mysql || return 1
	    ldnmp_update_readiness mysql || return 1
	    docker compose up -d --pull never --no-deps php php74 redis || return 1
	  else
	    docker compose up -d --pull never php php74 redis || return 1
	  fi
	  for service in php php74; do
	    ldnmp_use_official_alpine_source "$service" || { echo "$service 的 Alpine 软件源配置失败。" >&2; return 1; }
	    ldnmp_wait_php_socket "$service" "$service" || return 1
	  done
	  if [ "$pending" != expand ]; then
	    ldnmp_convert_site_fastcgi /home/web/conf.d || return 1
	    docker compose up -d --pull never || return 1
	  fi
	  ldnmp_install_container_php_extension_installer || {
	    echo 'PHP 扩展安装器获取、校验或复制失败，未继续安装扩展。' >&2
	    return 1
	  }
	  clear
	  echo "正在配置LDNMP环境，请耐心稍等……"

	  # 定义要执行的命令
	  if [ "$pending" != expand ]; then
	    docker exec nginx install -d -o nginx -g nginx -m 0750 /var/cache/nginx /var/cache/nginx/proxy || return 1
	  fi
	  for service in php php74; do
	    ldnmp_append_php_install_steps "$service" "$redis_extension_version" || return 1
	  done

	  commands+=(
		  # redis调优
		  "docker exec redis redis-cli CONFIG SET maxmemory 512mb > /dev/null 2>&1"
		  "docker exec redis redis-cli CONFIG SET maxmemory-policy allkeys-lru > /dev/null 2>&1"

	  )

	  total_commands=${#commands[@]}  # 计算总命令数

	  for ((i = 0; i < total_commands; i++)); do
		  command="${commands[i]}"
		  eval "$command" || printf '安装步骤 %d 未成功，将检查最终运行状态。\n' "$((i + 1))" >&2

		  # 打印百分比和进度条
		  percentage=$(( (i + 1) * 100 / total_commands ))
		  completed=$(( percentage / 2 ))
		  remaining=$(( 50 - completed ))
		  progressBar="["
		  for ((j = 0; j < completed; j++)); do
			  progressBar+="#"
		  done
		  for ((j = 0; j < remaining; j++)); do
			  progressBar+="."
		  done
		  progressBar+="]"
		  echo -ne "\r[${gl_lv}$percentage%${gl_bai}] $progressBar"
	  done

	  echo  # 打印换行，以便输出不被覆盖


	  for service in php php74; do
	    if [ "$service" = php74 ]; then
	      ldnmp_selected_ioncube="${ldnmp_install_php74_ioncube:-n}" ldnmp_apply_ioncube "$service" || { echo "LDNMP 的 $service/ionCube 配置失败，未确认安装完成。"; return 1; }
	    else
	      ldnmp_apply_ioncube "$service" || { echo "LDNMP 的 $service/ionCube 配置失败，未确认安装完成。"; return 1; }
	    fi
	    docker exec "$service" php -r 'foreach (["imagick","mysqli","pdo_mysql","gd","intl","zip","exif","bcmath","Zend OPcache","redis"] as $m) { if (!extension_loaded($m)) { fwrite(STDERR,"Missing extension: $m\n"); exit(1); } }' ||
	      { echo "$service 缺少必要扩展，未确认安装完成。"; return 1; }
	    ldnmp_wait_php_socket "$service" "$service" || return 1
	    docker exec -u nginx nginx test -S "/run/$service/php-fpm.sock" &&
	      docker exec -u nginx nginx test -w "/run/$service/php-fpm.sock" || return 1
	  done
	  docker exec nginx nginx -t || return 1
	  ldnmp_update_readiness mysql && ldnmp_update_readiness redis || return 1
	  [ -z "$pending" ] || rm -f -- "/home/web/.kejilion-install-$pending" || return 1
	  clear
	  echo "LDNMP环境安装完毕"
	  echo "------------------------"
	  ldnmp_v

}


ldnmp_cert_runner_valid() {
  local shebang
  [ -f "$1" ] && [ ! -L "$1" ] && [ -s "$1" ] || return 1
  IFS= read -r shebang < "$1" || return 1
  case "$shebang" in
    '#!/bin/bash'|'#!/usr/bin/bash'|'#!/usr/bin/env bash') ;;
    *) return 1 ;;
  esac
  BASH_ENV= bash -n -- "$1"
}

ldnmp_cert_renewal_cron() {
  local runner="$1" old new
  local job="0 0 * * * $runner"
  if ! old=$(LC_ALL=C crontab -l 2>&1); then
    case "$old" in
      'no crontab for root'|'crontab: no crontab for root') old= ;;
      *) return 1 ;;
    esac
  fi

  # 只管理直接执行当前续签脚本的任务，不删除引用路径的其他命令。
  new=$(printf '%s' "$old" | awk -v path="$runner" -v job="$job" '
    $1 ~ /^@[a-zA-Z]+$/ || ($1 ~ /^[0-9*,\/-]+$/ && $2 ~ /^[0-9*,\/-]+$/ &&
      $3 ~ /^[0-9*,\/-]+$/ && $4 ~ /^[[:alnum:]*/,\-]+$/ && $5 ~ /^[[:alnum:]*/,\-]+$/) {
      n=($1 ~ /^@/ ? 2 : 6)
      if ($n ~ /^(bash|\/bin\/bash|\/usr\/bin\/bash)$/) n++
      if ($n == path && (NF == n || $(n+1) ~ /^#/)) {
        if (!seen++) print job
        next
      }
    }
    { print }
    END { if (!seen) print job }
  ') || return 1
  [ "$new" = "$old" ] && return 0
  printf '%s\n' "$new" | crontab - || return 1
  [ "$(LC_ALL=C crontab -l)" = "$new" ] || return 1
  echo "证书续签定时任务已修复（每天 00:00）。"
}

ldnmp_cert_renewal_sync() (
  local mode="${1:-check}" dir=/home/web
  local runner="$dir/auto_cert_renewal.sh" pending="$dir/.auto_cert_renewal.tmp" stage= rc=0
  if (( EUID != 0 )) || ! command -v flock >/dev/null ||
     ! command -v crontab >/dev/null || ! command -v certbot >/dev/null; then
    echo "证书续签检查未完成：需要 root、flock、crontab 和 certbot。" >&2
    return 1
  fi
  if ! { exec 9>/run/kejilion-cert-renewal.lock && flock -w 2 9; }; then
    echo "证书续签检查未完成：无法取得同步锁。" >&2
    return 1
  fi
  if [ -L "$dir" ] || ! mkdir -p -- "$dir"; then
    echo "证书续签检查未完成：无法使用 $dir。" >&2
    return 1
  fi
  trap '[ -z "$stage" ] || rm -f -- "$stage"' EXIT
  if ! rm -f -- "$pending"; then
    echo "证书续签检查未完成：无法清理下载暂存文件。" >&2
    return 1
  fi

  if [ "$mode" = refresh ] || { [ ! -e "$runner" ] && [ ! -L "$runner" ]; }; then
    # 同一把锁内复用一个暂存名；下次同步也能回收强制退出留下的文件。
    if (umask 077; set -o noclobber; : > "$pending") &&
       stage="$pending" &&
       curl -fsSL --connect-timeout 4 --max-time 10 -o "$stage" \
         "${gh_proxy:-}https://raw.githubusercontent.com/zaixiangjian/sh/main/auto_cert_renewal.sh" &&
       ldnmp_cert_runner_valid "$stage" 2>/dev/null && chown 0:0 -- "$stage" && chmod 0700 -- "$stage" &&
       mv -fT -- "$stage" "$runner"; then
      stage=
      echo "证书续签脚本已同步：$runner"
    else
      echo "证书续签脚本同步失败，未覆盖本地文件。" >&2
      rc=1
    fi
  fi

  if ! ldnmp_cert_runner_valid "$runner" 2>/dev/null; then
    echo "新路径没有可用的续签脚本，保留现有定时任务。" >&2
    return 1
  fi
  if [ "$(stat -c '%u:%g:%a' -- "$runner")" != 0:0:700 ]; then
    if ! { chown 0:0 -- "$runner" && chmod 0700 -- "$runner"; }; then
      echo "证书续签脚本权限修复失败，保留现有定时任务。" >&2
      return 1
    fi
  fi
  if ! ldnmp_cert_renewal_cron "$runner"; then
    echo "证书续签定时任务修复未确认，请检查 root 的 crontab。" >&2
    return 1
  fi
  return "$rc"
)

ldnmp_auto_upgrade_manage() (
  local action="$1" hour="${2:-}" runner=/home/web/LDNMP-ScheduledUpgrade.sh base=/etc/systemd/system
  local name=kejilion-ldnmp-upgrade marker='# Managed by K LDNMP automatic upgrade v1' scope stage f rc=0
  local service="$base/$name.service" timer="$base/$name.timer" was_enabled=n was_active=n
  ((EUID == 0)) && [ -d /run/systemd/system ] && command -v systemctl >/dev/null || { echo '需要 root 和运行中的 systemd。' >&2; return 1; }
  exec 7>/run/kejilion-ldnmp-auto-log.lock && flock -n 7 || { echo '自动更新任务正在运行，请稍后再试。' >&2; return 1; }
  exec 8>/run/kejilion-ldnmp-update.lock && flock -n 8 || { echo 'LDNMP 正在执行其他操作，请稍后再试。' >&2; return 1; }
  [ ! -L /home/web ] && [ ! -L "$runner" ] || return 1
  for f in "$service" "$timer"; do
    [ ! -L "$f" ] || return 1
    if [ -e "$f" ]; then
      [ -f "$f" ] && grep -Fxq -- "$marker" "$f" || { echo "拒绝覆盖非本菜单管理的文件：$f" >&2; return 1; }
    fi
  done
  if command systemctl is-active --quiet "$name.service"; then echo '自动更新任务正在运行，不中断。' >&2; return 1; fi
  if [ "$action" = remove ]; then
    if [ ! -e "$service" ] && [ ! -e "$timer" ]; then
      if [ ! -e "$runner" ]; then echo '没有本菜单管理的定时任务或执行脚本。'; return 0; fi
      [ -f "$runner" ] && [ "$(stat -c '%u:%g:%a' -- "$runner")" = 0:0:700 ] &&
        grep -Fxq '# LDNMP_SCHEDULE_API=1' "$runner" || {
          echo '没有本菜单管理的定时任务，且无法确认执行脚本归属，未删除。' >&2; return 1;
        }
      rm -f -- "$runner" && [ ! -e "$runner" ] || return 1
      echo '定时任务已不存在，已清理遗留执行脚本，保留日志与网站数据。'
      return 0
    fi
    if [ -f "$timer" ]; then command systemctl disable --now "$name.timer" || return 1; fi
    rm -f -- "$timer" "$service" "$runner" && command systemctl daemon-reload || return 1
    [ ! -e "$timer" ] && [ ! -e "$service" ] && [ ! -e "$runner" ] &&
      ! command systemctl is-active --quiet "$name.timer" || return 1
    echo '已卸载定时任务和执行脚本，保留日志与网站数据。'
    return 0
  fi
  [[ "$action" = install || "$action" = update ]] && [[ "$hour" =~ ^([01][0-9]|2[0-3]):[0-5][0-9]$ ]] || return 1
  if [ "$action" = install ] && { [ -e "$service" ] || [ -e "$timer" ]; }; then echo '任务已安装，请使用 2. 更新。'; return 1; fi
  if [ "$action" = update ] && [ ! -f "$timer" ] && [ ! -f "$service" ]; then echo '任务尚未安装，请使用 1. 安装。'; return 1; fi
  [ -f /home/web/docker-compose.yml ] && [ ! -L /home/web/docker-compose.yml ] || { echo '未安装 LDNMP，不下载脚本。'; return 1; }
  for f in /home/web/.kejilion-install-{socket,expand,nginx}; do [ ! -e "$f" ] && [ ! -L "$f" ] || { echo '安装尚未完成，不启用任务。'; return 1; }; done
  scope=$(ldnmp_auto_upgrade_scope) || return 1
  stage=$(mktemp -d /run/kejilion-ldnmp-manager.XXXXXXXX) || return 1
  trap 'rm -rf -- "$stage"' EXIT
  curl -fsSL --connect-timeout 5 --max-time 20 --retry 1 -o "$stage/runner" \
    'https://raw.githubusercontent.com/zaixiangjian/sh/main/LDNMP-ScheduledUpgrade.sh' &&
    bash -n "$stage/runner" && grep -Fxq '# LDNMP_SCHEDULE_API=1' "$stage/runner" || {
      echo '远程执行脚本缺失、不兼容或校验失败，未变更原任务。' >&2; return 1;
    }
  printf '%s\n' "$marker" '[Unit]' 'Description=Managed LDNMP update' 'ConditionPathExists=/home/web/LDNMP-ScheduledUpgrade.sh' \
    '[Service]' 'Type=oneshot' "Environment=LDNMP_SCHEDULE=$hour" 'ExecStart=/bin/bash /home/web/LDNMP-ScheduledUpgrade.sh --apply' > "$stage/$name.service" || return 1
  printf '%s\n' "$marker" '[Unit]' 'Description=Daily LDNMP update in Beijing time' '[Timer]' \
    "OnCalendar=*-*-* $hour:00 Asia/Shanghai" 'Persistent=false' 'AccuracySec=1s' '[Install]' 'WantedBy=timers.target' > "$stage/$name.timer" || return 1
  systemd-analyze calendar "*-*-* $hour:00 Asia/Shanghai" >/dev/null &&
    systemd-analyze verify "$stage/$name.service" "$stage/$name.timer" || return 1
  for f in "$runner" "$service" "$timer"; do [ ! -e "$f" ] || cp -p -- "$f" "$stage/old.${f##*/}" || return 1; done
  command systemctl is-enabled --quiet "$name.timer" && was_enabled=y
  command systemctl is-active --quiet "$name.timer" && was_active=y
  if [ "$action" = update ] && [ "$was_enabled$was_active" = yy ] &&
     [ "$(stat -c '%u:%g:%a' -- "$runner" 2>/dev/null)" = 0:0:700 ] &&
     cmp -s -- "$stage/runner" "$runner" && cmp -s -- "$stage/$name.service" "$service" &&
     cmp -s -- "$stage/$name.timer" "$timer"; then
    echo "执行脚本和时间未变化：$scope；每天北京时间 $hour。"
    command systemctl list-timers --all "$name.timer" --no-pager
    return
  fi
  ldnmp_auto_publish() {
    local src="$1" dst="$2" perm="$3" tmp
    tmp=$(mktemp "${dst%/*}/.ldnmp-publish.XXXXXXXX") || return 1
    if ! command install -m "$perm" -o root -g root -- "$src" "$tmp" || ! mv -fT -- "$tmp" "$dst"; then rm -f -- "$tmp"; return 1; fi
  }
  if ! cmp -s -- "$stage/runner" "$runner" || [ "$(stat -c '%u:%g:%a' "$runner" 2>/dev/null)" != 0:0:700 ]; then
    ldnmp_auto_publish "$stage/runner" "$runner" 0700 || rc=1
  fi
  if ((rc == 0)); then
    ldnmp_auto_publish "$stage/$name.service" "$service" 0644 &&
      ldnmp_auto_publish "$stage/$name.timer" "$timer" 0644 && command systemctl daemon-reload &&
      command systemctl enable "$name.timer" && command systemctl restart "$name.timer" &&
      command systemctl is-enabled --quiet "$name.timer" && command systemctl is-active --quiet "$name.timer" &&
      cmp -s -- "$stage/runner" "$runner" && cmp -s -- "$stage/$name.service" "$service" &&
      cmp -s -- "$stage/$name.timer" "$timer" || rc=1
  fi
  if ((rc != 0)); then
    local recovered=y mode
    command systemctl disable --now "$name.timer" >/dev/null 2>&1 || :
    for f in "$runner" "$service" "$timer"; do
      if [ -f "$stage/old.${f##*/}" ]; then
        mode=$(stat -c '%a' "$stage/old.${f##*/}") && ldnmp_auto_publish "$stage/old.${f##*/}" "$f" "$mode" || recovered=n
      else rm -f -- "$f" || recovered=n; fi
    done
    command systemctl daemon-reload || recovered=n
    [ "$was_enabled" != y ] || command systemctl enable "$name.timer" || recovered=n
    [ "$was_active" != y ] || command systemctl start "$name.timer" || recovered=n
    echo "自动更新设置失败；原设置恢复：$recovered。" >&2; return 1
  fi
  echo "已设置：$scope；每天北京时间 $hour。未手动触发更新。"
  command systemctl list-timers --all "$name.timer" --no-pager
)

ldnmp_auto_upgrade_scope() {
  timeout 15 docker compose --project-directory /home/web -f /home/web/docker-compose.yml config --format json | python3 -c '
import json, subprocess, sys
m=json.load(sys.stdin); services=set(m["services"])
if services=={"nginx"}: scope="仅更新 Nginx"
elif {"nginx","redis","mysql","php"}<=services<={"nginx","redis","mysql","php","php74"}: scope="更新已部署的 LDNMP 组件"
else: sys.exit("不是受支持的已安装环境。")
for n in sorted(services):
    ids=subprocess.check_output(["docker","compose","--project-directory","/home/web","-f","/home/web/docker-compose.yml","ps","-a","-q","--no-trunc",n],timeout=8).decode().split()
    if len(ids)!=1: sys.exit(f"未安装或未识别到组件：{n}")
    c=json.loads(subprocess.check_output(["docker","inspect","--type","container",ids[0]],timeout=8))[0]; l=c["Config"]["Labels"]
    if c["Name"]!="/"+n or l.get("com.docker.compose.project")!=m["name"] or l.get("com.docker.compose.project.working_dir")!="/home/web" or l.get("com.docker.compose.service")!=n:
        sys.exit(f"组件归属不明：{n}")
print(scope)'
}

ldnmp_auto_upgrade_is_ready() {
  local runner=/home/web/LDNMP-ScheduledUpgrade.sh
  [ -f "$runner" ] && [ ! -L "$runner" ] && [ -x "$runner" ] &&
    command systemctl is-enabled --quiet kejilion-ldnmp-upgrade.timer 2>/dev/null &&
    command systemctl is-active --quiet kejilion-ldnmp-upgrade.timer 2>/dev/null
}

ldnmp_auto_upgrade_status_label() {
  if ldnmp_auto_upgrade_is_ready; then
    printf '（%b已有定时更新%b）' "${gl_lv:-}" "${gl_bai:-}"
  else
    printf '（%b暂无定时更新%b）' "${gl_hong:-}" "${gl_bai:-}"
  fi
}

ldnmp_auto_upgrade_read_time() {
  local saved="$1" hour minute
  [[ "$saved" =~ ^([01][0-9]|2[0-3]):[0-5][0-9]$ ]] || saved=23:30
  while true; do
    printf '北京时间小时（0–23，回车使用 %s）：' "${saved%:*}" >&2
    IFS= read -r hour || return 1
    hour=${hour:-${saved%:*}}
    [[ "$hour" =~ ^([01]?[0-9]|2[0-3])$ ]] && break
    echo '小时输入无效，请输入 0–23。' >&2
  done
  while true; do
    printf '北京时间分钟（0–59，回车使用 %s）：' "${saved#*:}" >&2
    IFS= read -r minute || return 1
    minute=${minute:-${saved#*:}}
    [[ "$minute" =~ ^[0-5]?[0-9]$ ]] && break
    echo '分钟输入无效，请输入 0–59。' >&2
  done
  printf '%02d:%02d\n' "$((10#$hour))" "$((10#$minute))"
}

ldnmp_auto_upgrade_menu() {
  local action clock current state
  while true; do
    current=$(grep -oE '^Environment=LDNMP_SCHEDULE=[0-9]{2}:[0-9]{2}$' /etc/systemd/system/kejilion-ldnmp-upgrade.service 2>/dev/null) || current=
    current=${current##*=}
    state=未安装
    if ldnmp_auto_upgrade_is_ready; then
      state=已启用
    elif [ -e /etc/systemd/system/kejilion-ldnmp-upgrade.timer ] || [ -e /etc/systemd/system/kejilion-ldnmp-upgrade.service ]; then
      state='定时任务未就绪，可选 2 修复或 3 卸载'
    fi
    printf '\n自动检测更新：%s\n执行时间（北京时间）：%s\n' "$state" "${current:-未设置}"
    printf '%s\n' '1. 安装' '2. 更新脚本或时间' '3. 卸载' '0. 返回'
    read -r -p '请选择：' action || return 0
    case "$action" in
      1|2)
        clock=$(ldnmp_auto_upgrade_read_time "$current") || return 0
        if [ "$action" = 1 ]; then action=install; else action=update; fi
        ldnmp_auto_upgrade_manage "$action" "$clock" || echo '操作未完成，请检查上方提示。' ;;
      3) ldnmp_auto_upgrade_manage remove || echo '卸载未完成，请检查上方提示。' ;;
      0) return 0 ;;
      *) echo '无效的选择。' ;;
    esac
  done
}

ldnmp_cert_renewal_on_entry() {
  local mounts
  [ -f /home/web/docker-compose.yml ] || return 0
  mounts=$(docker container inspect nginx --format '{{range .Mounts}}{{if eq .Destination "/etc/nginx/certs"}}{{println .Source}}{{end}}{{end}}' 2>/dev/null) || return 0
  [ "$mounts" = /home/web/certs ] || return 0
  ldnmp_cert_renewal_sync check
}

install_certbot() {
	install certbot
	if ! command -v crontab >/dev/null 2>&1; then
		check_crontab_installed
	fi
	ldnmp_cert_renewal_sync refresh || :
}


install_ssltls() (
  umask 077
  local domain="${yuming:-}" certs=/home/web/certs runner=/home/web/auto_cert_renewal.sh
  local cert key status stage= was_running=n certbot_version min_version oldest
  [[ "$domain" =~ ^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$ && ${#domain} -le 253 ]] || { echo '域名格式无效。' >&2; return 1; }
  cert="$certs/${domain}_cert.pem"; key="$certs/${domain}_key.pem"
  if [[ -e $cert || -e $key || -L $cert || -L $key ]]; then
    [[ -f $cert && ! -L $cert && -f $key && ! -L $key ]] || { echo '现有站点证书与私钥不完整或不是普通文件，未改动。' >&2; return 1; }
    ldnmp_cert_runner_valid "$runner" && [ "$(stat -c '%u:%g:%a' -- "$runner")" = 0:0:700 ] || { echo '续签脚本不可用，请先检查菜单 10 的续签提示。' >&2; return 1; }
    "$runner" "$domain" --deploy
    return $?
  fi

  # A new site may not have an HTTP validation vhost yet; retain standalone only here.
  [[ -d $certs && ! -L $certs ]] || return 1
  command -v certbot >/dev/null && command -v openssl >/dev/null || return 1
  exec 9>/run/kejilion-cert-renewal.lock && flock -n 9 || return 1
  status=$(docker inspect --type container --format '{{.State.Running}}' nginx) || return 1
  stage=$(mktemp -d "$certs/.cert-first.XXXXXX") || return 1
  ldnmp_first_cert_cleanup() {
    local rc=$?
    if [ "$was_running" = y ]; then docker start nginx >/dev/null || { echo '无法恢复 Nginx，请立即检查。' >&2; rc=1; }; fi
    rm -rf -- "$stage"
    return "$rc"
  }
  trap ldnmp_first_cert_cleanup EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  trap 'exit 129' HUP
  local -a args=(certonly --standalone --non-interactive -d "$domain" --cert-name "$domain" --agree-tos --force-renewal)
  if [ -n "${CERTBOT_EMAIL:-}" ]; then args+=(--email "$CERTBOT_EMAIL"); else args+=(--register-unsafely-without-email); fi
  certbot_version=$(certbot --version 2>&1) || return 1
  [[ "$certbot_version" =~ ([0-9]+\.[0-9]+\.[0-9]+) ]] || return 1
  certbot_version=${BASH_REMATCH[1]}; min_version=1.17.0
  oldest=$(printf '%s\n' "$certbot_version" "$min_version" | sort -V | head -n1) || return 1
  [ "$oldest" != "$min_version" ] || args+=(--key-type ecdsa)
  if [ "$status" = true ]; then
    was_running=y
    docker stop nginx >/dev/null || return 1
  fi
  iptables_open >/dev/null 2>&1
  certbot "${args[@]}" || return 1
  command install -m 0644 -- "/etc/letsencrypt/live/$domain/fullchain.pem" "$stage/cert" &&
    command install -m 0600 -- "/etc/letsencrypt/live/$domain/privkey.pem" "$stage/key" &&
    openssl x509 -in "$stage/cert" -noout -checkend 0 &&
    [ "$(LC_ALL=C openssl x509 -in "$stage/cert" -noout -checkhost "$domain")" = "Hostname $domain does match certificate" ] &&
    openssl x509 -in "$stage/cert" -noout -pubkey > "$stage/cert.pub" &&
    openssl pkey -in "$stage/key" -pubout > "$stage/key.pub" &&
    cmp -s -- "$stage/cert.pub" "$stage/key.pub" || return 1
  ln -T -- "$stage/cert" "$cert" || return 1
  if ! ln -T -- "$stage/key" "$key"; then [ ! "$stage/cert" -ef "$cert" ] || rm -f -- "$cert"; return 1; fi
  if [ "$was_running" = y ]; then docker start nginx >/dev/null || return 1; was_running=n; fi
)



install_ssltls_text() {
	echo -e "${gl_huang}$yuming 公钥信息${gl_bai}"
	cat /etc/letsencrypt/live/$yuming/fullchain.pem
	echo ""
	echo -e "${gl_huang}$yuming 私钥信息${gl_bai}"
	cat /etc/letsencrypt/live/$yuming/privkey.pem
	echo ""
	echo -e "${gl_huang}证书存放路径${gl_bai}"
	echo "公钥: /etc/letsencrypt/live/$yuming/fullchain.pem"
	echo "私钥: /etc/letsencrypt/live/$yuming/privkey.pem"
	echo ""
}





add_ssl() {

add_yuming || return 1
install_certbot
install_ssltls || { echo '证书签发或部署未完成。' >&2; return 1; }
install_ssltls_text
ssl_ps
}


ssl_ps() {
	echo -e "${gl_huang}已申请的证书到期情况${gl_bai}"
	echo "站点信息                      证书到期时间"
	echo "------------------------"
	for cert_dir in /etc/letsencrypt/live/*; do
	  cert_file="$cert_dir/fullchain.pem"
	  if [ -f "$cert_file" ]; then
		domain=$(basename "$cert_dir")
		expire_date=$(openssl x509 -noout -enddate -in "$cert_file" | awk -F'=' '{print $2}')
		formatted_date=$(date -d "$expire_date" '+%Y-%m-%d')
		printf "%-30s%s\n" "$domain" "$formatted_date"
	  fi
	done
	echo ""
}




default_server_ssl() {
local cert_dir="${1:-/home/web/certs}"
command -v openssl >/dev/null || install openssl || return 1

if command -v dnf &>/dev/null || command -v yum &>/dev/null; then
	openssl req -x509 -nodes -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -keyout "$cert_dir/default_server.key" -out "$cert_dir/default_server.crt" -days 5475 -subj "/C=US/ST=State/L=City/O=Organization/OU=Organizational Unit/CN=Common Name" || return 1
else
	openssl genpkey -algorithm Ed25519 -out "$cert_dir/default_server.key" || return 1
	openssl req -x509 -key "$cert_dir/default_server.key" -out "$cert_dir/default_server.crt" -days 5475 -subj "/C=US/ST=State/L=City/O=Organization/OU=Organizational Unit/CN=Common Name" || return 1
fi

openssl rand -out "$cert_dir/ticket12.key" 48 && openssl rand -out "$cert_dir/ticket13.key" 80

}


add_yuming() {
	  local entered target
	  ip_address
	  echo -e "先将域名解析到本机IP: ${gl_huang}$ipv4_address  $ipv6_address${gl_bai}"
	  IFS= read -r -e -p '请输入你解析的域名: ' entered || return 1
	  entered=${entered,,}
	  if ! [[ "$entered" =~ ^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$ && ${#entered} -le 253 ]]; then
	    echo '域名格式不正确，未继续。' >&2; return 1
	  fi
	  target="/home/web/conf.d/$entered.conf"
	  if [[ -e $target || -L $target ]]; then
	    echo "域名 $entered 已有站点配置，未覆盖。" >&2; return 1
	  fi
	  yuming=$entered
}


add_db() {
	  dbname=$(echo "$yuming" | sed -e 's/[^A-Za-z0-9]/_/g')

	  dbrootpasswd=$(grep -oP 'MYSQL_ROOT_PASSWORD:\s*\K.*' /home/web/docker-compose.yml | tr -d '[:space:]')
	  dbuse=$(grep -oP 'MYSQL_USER:\s*\K.*' /home/web/docker-compose.yml | tr -d '[:space:]')
	  dbusepasswd=$(grep -oP 'MYSQL_PASSWORD:\s*\K.*' /home/web/docker-compose.yml | tr -d '[:space:]')
	  docker exec mysql mysql -u root -p"$dbrootpasswd" -e "CREATE DATABASE $dbname; GRANT ALL PRIVILEGES ON $dbname.* TO \"$dbuse\"@\"%\";"
}

ldnmp_distinct_site_databases() {
  [[ "$1" =~ ^[A-Za-z0-9_]{1,64}$ && "$2" =~ ^[A-Za-z0-9_]{1,64}$ && "${1,,}" != "${2,,}" ]]
}

ldnmp_copy_site_database() (
  local old="$1" new="$2" work existing
  ldnmp_distinct_site_databases "$old" "$new" && [ -n "$dbrootpasswd" ] || return 1
  umask 077
  work=$(mktemp -d) || return 1
  trap 'rm -rf -- "$work"' EXIT
  local -a mysql=(docker exec mysql mysql -u root "-p$dbrootpasswd" --batch --skip-column-names)
  existing=$("${mysql[@]}" -e "SELECT SCHEMA_NAME FROM INFORMATION_SCHEMA.SCHEMATA WHERE SCHEMA_NAME='$new';") || return 1
  [ -z "$existing" ] || { echo '目标数据库已存在，未覆盖；如需重试，请先核对并处理该库。' >&2; return 1; }
  "${mysql[@]}" -D "$old" -e 'SHOW FULL TABLES;' > "$work/old.tables" && [ -s "$work/old.tables" ] || { echo '旧库不可读或没有表，未迁移。' >&2; return 1; }
  docker exec mysql mysqldump -u root "-p$dbrootpasswd" --single-transaction --no-tablespaces --set-gtid-purged=OFF "$old" > "$work/site.sql" &&
    [ -s "$work/site.sql" ] || { echo '数据库导出失败。' >&2; return 1; }
  add_db || { echo '创建或授权目标数据库失败。' >&2; return 1; }
  docker exec -i mysql mysql -u root "-p$dbrootpasswd" "$new" < "$work/site.sql" || { echo '导入失败，目标库可能不完整。' >&2; return 1; }
  "${mysql[@]}" -D "$new" -e 'SHOW FULL TABLES;' > "$work/new.tables" || return 1
  LC_ALL=C sort -o "$work/old.tables" "$work/old.tables" && LC_ALL=C sort -o "$work/new.tables" "$work/new.tables" &&
    cmp -s "$work/old.tables" "$work/new.tables" || { echo '新旧库表和视图清单不一致，停止切换。' >&2; return 1; }
)

ldnmp_replace_database_domain() {
  local schema="$1" old_domain="$2" new_domain="$3" columns table column
  local -a mysql=(docker exec mysql mysql -u root "-p$dbrootpasswd" --batch --skip-column-names)
  columns=$("${mysql[@]}" -D "$schema" -e "SELECT COLUMNS.COLUMN_NAME, COLUMNS.TABLE_NAME FROM INFORMATION_SCHEMA.COLUMNS JOIN INFORMATION_SCHEMA.TABLES USING (TABLE_SCHEMA,TABLE_NAME) WHERE TABLE_SCHEMA=DATABASE() AND TABLE_TYPE='BASE TABLE' AND DATA_TYPE IN ('char','varchar','tinytext','text','mediumtext','longtext') AND GENERATION_EXPRESSION='';") || return 1
  while IFS=$'\t' read -r column table; do
    [ -n "$column" ] || continue
    [[ "$table" =~ ^[A-Za-z0-9_-]+$ && "$column" =~ ^[A-Za-z0-9_-]+$ ]] || return 1
    "${mysql[@]}" -D "$schema" -e "UPDATE \`$table\` SET \`$column\`=REPLACE(\`$column\`, '$old_domain', '$new_domain') WHERE \`$column\` LIKE '%$old_domain%';" || return 1
  done <<< "$columns"
}

ldnmp_remove_migrated_site_database() {
  local old="$1" new="$2" answer found tables
  local -a mysql=(docker exec mysql mysql -u root "-p$dbrootpasswd" --batch --skip-column-names)
  if ! ldnmp_distinct_site_databases "$old" "$new" || [ -z "$dbrootpasswd" ]; then
    echo '无法确认新旧库的身份，未删除。' >&2
    return 1
  fi
  printf '新站点首页访问正常。删除旧库 %s 后无法撤销，请确认已有备份。\n' "$old"
  IFS= read -r -e -p '删除旧数据库？[Y/n，回车删除，输入 n 保留]：' answer || { echo "已取消删除，旧数据库 $old 保留。"; return 0; }
  case "$answer" in
    ''|Y|y) ;;
    *) echo "旧数据库 $old 已保留。"; return 0 ;;
  esac
  if ! tables=$("${mysql[@]}" -D "$new" -e 'SHOW FULL TABLES;') || [ -z "$tables" ]; then
    echo '新数据库不可读或没有表，未删除旧库。' >&2
    return 1
  fi
  "${mysql[@]}" -e "DROP DATABASE \`$old\`;" || { echo '删除命令失败，请核对旧库状态。' >&2; return 1; }
  found=$("${mysql[@]}" -e "SELECT SCHEMA_NAME FROM INFORMATION_SCHEMA.SCHEMATA WHERE SCHEMA_NAME='$old';") || return 1
  [ -z "$found" ] || { echo '仍能查到旧数据库，请检查。' >&2; return 1; }
  echo "旧数据库 $old 已删除。"
}

ldnmp_check_migrated_site() {
  local domain="$1" code i
  for ((i=0;i<5;i++)); do
    code=$(curl -sS --noproxy '*' --resolve "$domain:443:127.0.0.1" --max-time 8 -o /dev/null -w '%{http_code}' "https://$domain/" 2>/dev/null) && [[ "$code" == 200 ]] && return 0
    sleep 1
  done
  return 1
}

ldnmp_prepare_https_proxy() (
  local stage="$1" domain="$2" address="$3" port="$4" backend_name="${5:-}"
  wget -O "$stage" "${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/nginx/main/reverse-proxy-https.conf" || return 1
  python3 - "$stage" "$domain" "$address" "$port" "$backend_name" <<'LDNMP_HTTPS_PROXY'
import ipaddress, pathlib, re, sys
path, domain, address, port, backend_name = sys.argv[1:]
hostname = r'[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?)*'
try:
    addr = ipaddress.IPv4Address(address)
    assert not addr.is_unspecified and not addr.is_multicast
    assert re.fullmatch(hostname, domain)
    if backend_name:
        assert len(backend_name) <= 253 and '.' in backend_name
        assert all(re.fullmatch(r'[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?', label) for label in backend_name.split('.'))
    assert re.fullmatch(r'[0-9]{1,5}', port) and 1 <= int(port) <= 65535
except (AssertionError, ValueError):
    sys.exit('域名、后端 IPv4 或端口无效。')
p = pathlib.Path(path)
text = p.read_text()
replacements = (
    ('server_name yuming.com;', 'server_name '+domain+';', 2),
    ('/certs/yuming.com_', '/certs/'+domain+'_', 2),
    ('https://0.0.0.0:0000/', f'https://{addr}:{int(port)}/', 1),
    ('proxy_ssl_name upstream-cert.example;', 'proxy_ssl_name '+(backend_name or domain)+';', 1),
    ('proxy_ssl_verify on;', 'proxy_ssl_verify '+('on' if backend_name else 'off')+';', 1),
)
if backend_name:
    for directive in ('proxy_ssl_server_name on;', 'proxy_ssl_trusted_certificate /etc/ssl/certs/ca-certificates.crt;'):
        if text.count(directive) != 1:
            sys.exit('HTTPS 反代模板缺少 SNI 或 CA 信任配置，未安装站点。')
    replacements += (('proxy_set_header   Host $host;', 'proxy_set_header   Host '+backend_name+';', 1),)
for old, new, count in replacements:
    if text.count(old) != count:
        sys.exit('HTTPS 反代模板缺少预期占位符，未安装站点。')
    text = text.replace(old, new)
p.write_text(text)
LDNMP_HTTPS_PROXY
)

ldnmp_add_https_proxy() (
  local mode="${1:-skip}" address port target stage state backend_name='' cert
  state=$(docker inspect -f '{{.State.Running}} {{.HostConfig.NetworkMode}}' nginx 2>/dev/null)
  [[ $state == 'true '* ]] || { echo '请先启动 Nginx。'; return 1; }
  if [[ $mode == skip ]]; then
    echo '此选项只适用于可信的本机或内网自签 HTTPS 后端。不验证后端证书，访客侧 HTTPS 不受影响。'
  fi
  add_yuming || return 1
  target="/home/web/conf.d/$yuming.conf"
  read -r -e -p 'HTTPS 后端 IPv4（回车默认 127.0.0.1）：' address || return 1
  address=${address:-127.0.0.1}
  if [[ $address == 127.0.0.1 && $state != 'true host' ]]; then
    echo '反代宿主机回环地址需要 Host 模式 Nginx。'
    return 1
  fi
  read -r -e -p 'HTTPS 后端端口：' port || return 1
  if [[ $mode == verify ]]; then
    read -r -e -p "后端站点域名（用于 Host 和 TLS SNI，回车默认 $yuming）：" backend_name || return 1
    backend_name=${backend_name:-$yuming}; backend_name=${backend_name,,}
    [[ -n $backend_name ]] || return 1
  fi
  stage=$(mktemp /home/web/conf.d/.reverse-proxy-https.XXXXXX) || return 1
  trap 'rm -f -- "$stage"' EXIT
  ldnmp_prepare_https_proxy "$stage" "$yuming" "$address" "$port" "$backend_name" || {
    echo '无法准备 HTTPS 反代模板。请确认 reverse-proxy-https.conf 已上传到 GitHub 仓库根目录。'; return 1;
  }
  cert="/home/web/certs/${yuming}_cert.pem"
  if [[ $mode != verify ]] || ! { [ -s "/home/web/certs/${yuming}_key.pem" ] && openssl x509 -in "$cert" -noout -checkend 0 >/dev/null 2>&1; }; then
    install_ssltls || return 1
  fi
  [ -s "/home/web/certs/${yuming}_cert.pem" ] && [ -s "/home/web/certs/${yuming}_key.pem" ] || { echo '前端证书未就绪。'; return 1; }
  ln -T -- "$stage" "$target" || return 1
  if docker exec nginx nginx -t && docker exec nginx nginx -s reload; then
    nginx_web_on
    return 0
  fi
  if [ "$stage" -ef "$target" ]; then rm -f -- "$target"; fi
  return 1
)

reverse_proxy() (
  local upstream_port="$1" target="/home/web/conf.d/$yuming.conf" stage
  [[ "$yuming" =~ ^[A-Za-z0-9][A-Za-z0-9.-]*$ && "$upstream_port" =~ ^[0-9]+$ ]] || return 1
  stage=$(mktemp /home/web/conf.d/.reverse-proxy.XXXXXX) || return 1
  trap 'rm -f -- "$stage"' EXIT
  wget -O "$stage" "${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/nginx/main/reverse-proxy.conf" &&
    grep -Fq 'proxy_pass         http://0.0.0.0:0000/;' "$stage" &&
    sed -i -e "s/yuming\.com/$yuming/g" -e "s|http://0\.0\.0\.0:0000/|http://127.0.0.1:$upstream_port/|g" "$stage" &&
    ln -T -- "$stage" "$target" || return 1
  if docker exec nginx nginx -t && docker exec nginx nginx -s reload; then
    return 0
  fi
  if [ "$stage" -ef "$target" ]; then rm -f -- "$target"; fi
  return 1
)

ldnmp_activate_php_site() {
  local domain="$1" config mode login site
  [[ "$domain" =~ ^[A-Za-z0-9][A-Za-z0-9.-]*\.[A-Za-z0-9]+$ ]] || return 1
  config="/home/web/conf.d/$domain.conf"
  site="/home/web/html/$domain"
  [[ -s $config && ! -L $config && -d $site && ! -L $site ]] || return 1
  mode=$(docker inspect --type container --format '{{.HostConfig.NetworkMode}}' nginx) || return 1
  login=$(docker exec "${2:-php}" id -u www-data) || return 1
  [[ $login =~ ^[0-9]+$ ]] || return 1
  if ! { chown -hR -- "$login" "$site" &&
    { [ "$mode" != host ] || sed -Ei 's|^([[:space:]]*fastcgi_pass[[:space:]]+)(php(74)?):9000[[:space:]]*;|\1unix:/run/\2/php-fpm.sock;|' "$config"; } &&
    docker exec nginx nginx -t && docker exec nginx nginx -s reload; }; then
    local disabled
    disabled=$(mktemp "${config%.conf}.disabled.XXXXXX") && mv -fT -- "$config" "$disabled" &&
      printf '站点未上线，配置已移出加载范围：%s\n' "$disabled" >&2
    return 1
  fi
}

ldnmp_expand_nginx_only() (
  local existing="$1" service id identity state candidate digest dir contents mounts model
  local ldnmp_install_php74_ioncube=n
  local compose=/home/web/docker-compose.yml marker=/home/web/.kejilion-install-expand
  local -a dc=(docker compose --project-directory /home/web -f "$compose")
  [ -f "$compose" ] && grep -qx nginx <<< "$existing" || return 1
  [ ! -e /home/web/.kejilion-install-nginx ] && [ ! -L /home/web/.kejilion-install-nginx ] || return 1
  ldnmp_validate_socket_compose "$compose" || return 1
  id=$("${dc[@]}" ps -a -q --no-trunc nginx) && [ -n "$id" ] || return 1
  identity=$(docker inspect --type container --format '{{.Id}}|{{index .Config.Labels "com.docker.compose.project.working_dir"}}|{{index .Config.Labels "com.docker.compose.project.config_files"}}|{{index .Config.Labels "com.docker.compose.service"}}|{{.HostConfig.NetworkMode}}' nginx) || return 1
  [ "$identity" = "$id|/home/web|$compose|nginx|host" ] || return 1
  state=$(docker inspect --type container --format '{{.State.Status}}' "$id") || return 1
  case "$state" in
    running) ;;
    exited)
      echo '补装未完成：Nginx处于停止状态'
      echo '请使用 10 → 37 → 8 启动。'
      return 2 ;;
    *) return 1 ;;
  esac
  # A live Nginx from an older or modified Compose may not share these volumes.
  mounts=$(docker inspect --type container --format '{{json .Mounts}}' "$id") || return 1
  model=$("${dc[@]}" config --format json) || return 1
  python3 -c '
import json, sys
cfg = json.load(sys.stdin)
live = {m["Destination"]: m["Name"] for m in json.loads(sys.argv[1]) if m["Type"] == "volume"}
for path in ("/run/php", "/run/php74"):
    source = next(v["source"] for v in cfg["services"]["nginx"]["volumes"] if v["target"] == path)
    if live.get(path) != cfg["volumes"][source]["name"]:
        sys.exit("Nginx 的 Socket 卷与当前 Compose 不一致，未继续补装。")
' "$mounts" <<< "$model" || return 1
  if ldnmp_install_pending expand; then
    for service in mysql redis php php74; do
      grep -qx "$service" <<< "$existing" || continue
      identity=$(docker inspect --type container --format '{{index .Config.Labels "com.docker.compose.project.working_dir"}}|{{index .Config.Labels "com.docker.compose.project.config_files"}}|{{index .Config.Labels "com.docker.compose.service"}}' "$service") || return 1
      [ "$identity" = "/home/web|$compose|$service" ] || return 1
    done
    echo '继续补装 LDNMP，保留现有配置和数据库凭据。'
    ldnmp_select_ioncube && ldnmp_select_install_php74_ioncube || return 1
  else
    [ ! -e "$marker" ] && [ ! -L "$marker" ] || return 1
    [ ! -e /home/web/.kejilion-install-socket ] && [ ! -L /home/web/.kejilion-install-socket ] || return 1
    if grep -Eq '^(mysql|redis|php|php74)$' <<< "$existing"; then return 1; fi
    for dir in /home/web/mysql /home/web/redis; do
      [ ! -L "$dir" ] || return 1
      [ -e "$dir" ] || continue
      [ -d "$dir" ] && contents=$(find "$dir" -mindepth 1 -maxdepth 1 -print -quit) && [ -z "$contents" ] || return 1
    done
    echo '检测到仅安装的 Nginx，将保留 Nginx 和站点配置，补装 MySQL、Redis 和 PHP。'
    local ldnmp_selected_php74_version=
    ldnmp_select_versions || return 1
    ldnmp_select_php74_version || return 1
    ldnmp_select_install_php74_ioncube || return 1
    candidate=$(mktemp /home/web/.kejilion-expand.XXXXXX) || return 1
    trap 'rm -f -- "$candidate"' EXIT
    cp -- "$compose" "$candidate" &&
      ldnmp_compose_set_image mysql "mysql:${ldnmp_selected_mysql_version}" "$candidate" &&
      ldnmp_compose_set_image php "php:${ldnmp_selected_php_version}-fpm-alpine" "$candidate" &&
      ldnmp_compose_set_image php74 "php:${ldnmp_selected_php74_version}-fpm-alpine" "$candidate" &&
      ldnmp_validate_socket_compose "$candidate" || return 1
    digest=$(sha256sum "$candidate") || return 1
    (umask 077; set -o noclobber; printf '%s\n' "${digest%% *}" > "$marker") || return 1
    if ! mv -fT -- "$candidate" "$compose"; then
      rm -f -- "$marker"
      return 1
    fi
  fi
  install_ldnmp expand || return 1
)

ldnmp_install_entry() (
  local mode="$1" existing image result ldnmp_selected_php74_version=
  local ldnmp_install_php74_ioncube=n
  case "$mode" in socket|nginx) ;; *) return 1 ;; esac
  exec 8>/run/kejilion-ldnmp-update.lock || return 1
  flock -n 8 || { echo '已有 LDNMP 安装或更新正在进行。'; return 1; }
  [ ! -L /home/web ] && [ ! -L /home/web/docker-compose.yml ] || return 1
  if command -v docker >/dev/null; then existing=$(docker container ls -a --format '{{.Names}}') || return 1; fi
  if [ "$mode" = socket ] && [ -f /home/web/docker-compose.yml ] && grep -qx nginx <<< "$existing"; then
    if ldnmp_install_pending expand || ! grep -Eq '^(mysql|redis|php|php74)$' <<< "$existing"; then
      if ldnmp_expand_nginx_only "$existing"; then return 0; else result=$?; fi
      if [ "$result" -ne 2 ]; then
        echo '补装未完成：请检查 Nginx 是否由本机 Compose 管理且正在运行，以及组件或数据目录是否冲突。'
      fi
      return 1
    fi
  fi
  if ldnmp_install_pending "$mode"; then
    if [ "$mode" = nginx ] && grep -Eq '^(mysql|redis|php|php74)$' <<< "$existing"; then
      echo '检测到完整环境组件，未继续仅安装 Nginx。'; return 1
    fi
    echo '继续未完成的安装，保留现有配置和数据库凭据。'
    if [ "$mode" = socket ]; then
      image=$(docker compose -f /home/web/docker-compose.yml config --images mysql) || return 1
      printf '本次续装沿用已保存的 MySQL 镜像：%s\n' "$image"
    fi
    if [ "$mode" = socket ]; then ldnmp_select_ioncube && ldnmp_select_install_php74_ioncube || return 1; fi
  else
    if [ -e /home/web/docker-compose.yml ] || grep -Eq '^(nginx|mysql|redis|php|php74)$' <<< "$existing"; then
      echo '已有 LDNMP 配置或容器，未覆盖；更新请使用 10 → 37。'; return 1
    fi
    check_port || return 1
    install_dependency && install_docker && install_certbot || return 1
    existing=$(docker container ls -a --format '{{.Names}}') || return 1
    if grep -Eq '^(nginx|mysql|redis|php|php74)$' <<< "$existing"; then return 1; fi
    if [ "$mode" = socket ]; then
      ldnmp_select_versions && ldnmp_select_php74_version && ldnmp_select_install_php74_ioncube || return 1
    fi
    install_ldnmp_conf "$mode" || return 1
  fi
  if [ "$mode" = socket ]; then install_ldnmp socket; return $?; fi
  local -a dc=(docker compose --project-directory /home/web -f /home/web/docker-compose.yml)
  ldnmp_prepare_nginx_log_rotation && ldnmp_refresh_install_pending nginx || return 1
  "${dc[@]}" pull --policy always nginx || return 1
  image=$("${dc[@]}" config --images nginx) || return 1
  [ -n "$image" ] || return 1
  "${dc[@]}" run --rm --no-deps -T --pull never --entrypoint nginx nginx -t || return 1
  "${dc[@]}" up -d --no-deps --no-build --pull never nginx || return 1
  ldnmp_update_readiness nginx && docker exec nginx nginx -v || return 1
  rm -f -- /home/web/.kejilion-install-nginx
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
  tag="kejilion-ldnmp/$service:${key:0:32}"
  printf '正在预编译 %s 扩展并刷新编译依赖，旧容器继续运行。\n' "$service" >&2
  docker build --no-cache --pull=false --progress=plain --build-arg "PHP_BASE=$base" --build-arg "IONCUBE=$ioncube" \
      --build-arg "REDIS_EXTENSION_VERSION=$redis_version" \
      -t "$tag" -f - "$dir" >&2 <<'LDNMP_PHP_BUILD' || return 1
ARG PHP_BASE
FROM ${PHP_BASE}
ARG PHP_BASE
ARG IONCUBE
ARG REDIS_EXTENSION_VERSION
LABEL org.kejilion.ldnmp.php-base=${PHP_BASE}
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
  docker exec "$1" test -x /usr/local/bin/install-php-extensions || {
    printf '%s 缺少可执行的 PHP 扩展安装器。\n' "$1" >&2
    return 1
  }
  docker exec "$1" php -r 'foreach (["imagick","mysqli","pdo_mysql","gd","intl","zip","exif","bcmath","Zend OPcache","redis"] as $m) { if (!extension_loaded($m)) { fwrite(STDERR,"Missing extension: $m\n"); exit(1); } } exit(extension_loaded("ionCube Loader") === ($argv[1] === "y") ? 0 : 1);' "$2"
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
  ldnmp_php_update_modules "$stock" "$ioncube" && docker exec "$stock" php-fpm -t || return 1
  if [ -n "$old" ]; then
    local old_base extra
    old_base=$(docker inspect -f '{{.Image}}' "$old") || return 1
    docker run --rm --pull never --network none --entrypoint php "$old_base" -m > "$work/$service.base-modules" &&
      docker exec "$old" php -m > "$work/$service.previous-modules" &&
      docker exec "$stock" php -m > "$work/$service.next-modules" || return 1
    extra=$(python3 - "$work/$service.base-modules" "$work/$service.previous-modules" "$work/$service.next-modules" <<'LDNMP_EXTRA_MODULES'
from pathlib import Path
import sys
def modules(path):
    return {line.strip().lower() for line in Path(path).read_text().splitlines()
            if line.strip() and not line.startswith('[')}
base, previous, candidate = map(modules, sys.argv[1:])
print(', '.join(sorted(previous - base - candidate - {'ioncube loader'})))
LDNMP_EXTRA_MODULES
    ) || return 1
    if [ -n "$extra" ]; then
      printf '%s 有自定义 PHP 扩展未包含在新成品中：%s；未切换容器。\n' "$service" "$extra" >&2
      return 1
    fi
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
      phpmyadmin)
        ldnmp_phpmyadmin_http "$service" && return 0 ;;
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

ldnmp_tune() (
  local mode="$1" root=/home/web work service file name image nginx_connections redis_mb old_mem old_policy mysql_file pool ids
  case "$mode" in
    standard) nginx_connections=1024; redis_mb=512; mysql_file=custom_mysql_config-1.cnf; pool=www-1.conf ;;
    high) nginx_connections=10240; redis_mb=1024; mysql_file=custom_mysql_config.cnf; pool=www.conf ;;
    *) return 1 ;;
  esac
  exec 8>/run/kejilion-ldnmp-update.lock && flock -n 8 || return 1
  [[ -f $root/nginx.conf && ! -L $root/nginx.conf && -f $root/docker-compose.yml && ! -L $root/docker-compose.yml ]] || return 1
  ldnmp_install_status || return 1
  work=$(mktemp -d /home/.kejilion-tune.XXXXXX) || return 1
  local -a php_services=(php) active=()
  local -A old_id=() changed=()
  local keep_work=n
  trap '[ "$keep_work" = y ] || rm -rf -- "$work"' EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  ids=$(docker container ls -a --format '{{.Names}}') || return 1
  if grep -Fxq php74 <<< "$ids"; then php_services+=(php74); fi
  for service in nginx mysql redis "${php_services[@]}"; do
    old_id[$service]=$(docker inspect --type container -f '{{if .State.Running}}{{.Id}}{{end}}' "$service") || return 1
    [ -n "${old_id[$service]}" ] || { echo "$service 未运行，未应用调优。" >&2; return 1; }
  done
  for file in optimized_php.ini "$pool" "$mysql_file"; do
    curl -fsSL --connect-timeout 8 --max-time 30 -o "$work/$file" "${gh_proxy:-}https://raw.githubusercontent.com/zaixiangjian/sh/main/$file" || return 1
  done
  [ -s "$work/optimized_php.ini" ] && [ -s "$work/$pool" ] || return 1
  # The standard MySQL preset is intentionally empty (stock settings).
  if [ "$mode" = high ]; then [ -s "$work/$mysql_file" ] || return 1; fi
  if grep -Eq '^[[:space:]]*listen[[:space:]]*=' "$work/$pool"; then echo 'PHP 调优模板不能覆盖现有监听地址。' >&2; return 1; fi
  cp -p -- "$root/nginx.conf" "$work/nginx.old" || return 1
  python3 - "$work/nginx.old" "$work/nginx.new" "$nginx_connections" <<'LDNMP_TUNE_NGINX' || return 1
import pathlib, re, sys
a,b,n = sys.argv[1:]
data,count = re.subn(rb'(?m)^([ \t]*worker_connections[ \t]+)[0-9]+([ \t]*;)',lambda m:m[1]+n.encode()+m[2],pathlib.Path(a).read_bytes())
if count != 1: sys.exit('无法唯一定位有效的 worker_connections，未调优。')
pathlib.Path(b).write_bytes(data)
LDNMP_TUNE_NGINX
  if ! cmp -s -- "$work/nginx.old" "$work/nginx.new"; then
    changed[nginx]=y
    docker compose --project-directory "$root" -f "$root/docker-compose.yml" config --format json > "$work/model.json" || return 1
    image=$(docker inspect -f '{{.Image}}' nginx) || return 1
    python3 -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); d["services"]["nginx"]["image"]=sys.argv[2]; json.dump(d,open(p,"w"))' "$work/model.json" "$image" || return 1
    ldnmp_update_check_nginx "$work/model.json" "$work" "$work/nginx.new" || return 1
  fi
  local php_ini=/usr/local/etc/php/conf.d/optimized_php.ini php_pool=/usr/local/etc/php-fpm.d/www.conf mysql_dir=/etc/mysql/conf.d
  ldnmp_tune_check_container_paths() {
    local c="$1" mounts
    shift
    mounts=$(docker inspect -f '{{json .Mounts}}' "$c") || return 1
    python3 -c 'import json,posixpath,sys
for m in json.load(sys.stdin):
    target=m["Destination"]
    if any(posixpath.commonpath((target,p)) in (target,p) for p in sys.argv[1:]):
        sys.exit("调优目标由容器挂载管理，未覆盖："+target)' "$@" <<< "$mounts"
  }
  ldnmp_tune_snapshot() {
    local c="$1" src="$2" out="$3"
    if docker exec "$c" test -e "$src"; then
      docker exec "$c" sh -ec 'test -f "$1" && test ! -L "$1"' sh "$src" && docker cp "$c:$src" "$out"
    else
      docker exec "$c" test ! -L "$src"
    fi
  }
  ldnmp_tune_restore_file() {
    local c="$1" src="$2" dest="$3"
    if [ -f "$src" ]; then
      docker cp -a "$src" "$c:$dest"
    elif [ "$(docker inspect -f '{{.State.Running}}' "$c")" = true ]; then
      docker exec "$c" rm -f -- "$dest"
    else
      # A failed restart may leave the container stopped; neutralize the added override offline.
      : > "$work/empty" && docker cp "$work/empty" "$c:$dest"
    fi
  }
  for service in "${php_services[@]}"; do
    mkdir "$work/$service" || return 1
    ldnmp_tune_check_container_paths "$service" "$php_ini" "$php_pool" || return 1
    ldnmp_tune_snapshot "$service" "$php_ini" "$work/$service/ini" &&
      ldnmp_tune_snapshot "$service" "$php_pool" "$work/$service/pool" || return 1
    if cmp -s "$work/$service/ini" "$work/optimized_php.ini" && cmp -s "$work/$service/pool" "$work/$pool"; then continue; fi
    changed[$service]=y
    docker cp "$service:/usr/local/etc/php-fpm.d/." "$work/$service/fpm" || return 1
    cp -- "$work/$pool" "$work/$service/fpm/www.conf" || return 1
    image=$(docker inspect -f '{{.Image}}' "$service") || return 1
    docker run --rm --pull never --network none -e PHP_INI_SCAN_DIR= \
      --mount "type=bind,src=$work/$service/fpm,dst=/usr/local/etc/php-fpm.d,readonly" \
      --entrypoint php-fpm "$image" -n -t || return 1
    # Verify the downloaded PHP INI with the actual installed extension set without changing files.
    docker exec "$service" php -r 'exit(extension_loaded("Zend OPcache") ? 0 : 1);' || return 1
    docker run --rm -i --pull never --network none --entrypoint php "$image" -n -r \
      'exit(parse_ini_string(stream_get_contents(STDIN),false,INI_SCANNER_RAW)===false ? 1 : 0);' < "$work/optimized_php.ini" || return 1
  done
  mkdir "$work/mysql" || return 1
  ldnmp_tune_check_container_paths mysql "$mysql_dir/custom_mysql_config.cnf" "$mysql_dir/custom_mysql_config-1.cnf" || return 1
  for file in custom_mysql_config.cnf custom_mysql_config-1.cnf; do
    ldnmp_tune_snapshot mysql "$mysql_dir/$file" "$work/mysql/$file" || return 1
  done
  if { [ -s "$work/$mysql_file" ] || [ -e "$work/mysql/$mysql_file" ]; } && ! cmp -s "$work/mysql/$mysql_file" "$work/$mysql_file" ||
     { [ "$mode" = standard ] && [ -e "$work/mysql/custom_mysql_config.cnf" ]; } ||
     { [ "$mode" = high ] && [ -e "$work/mysql/custom_mysql_config-1.cnf" ]; }; then
    changed[mysql]=y
    docker cp "mysql:$mysql_dir/." "$work/mysql-probe" || return 1
    rm -f -- "$work/mysql-probe/custom_mysql_config.cnf" "$work/mysql-probe/custom_mysql_config-1.cnf" || return 1
    cp -- "$work/$mysql_file" "$work/mysql-probe/$mysql_file" || return 1
    image=$(docker inspect -f '{{.Image}}' mysql) || return 1
    docker run --rm --pull never --network none --mount "type=bind,src=$work/mysql-probe,dst=$mysql_dir,readonly" \
      --entrypoint mysqld "$image" --validate-config || return 1
  fi
  ldnmp_tune_redis_get() {
    local result
    result=$(docker exec redis redis-cli --raw CONFIG GET "$1") || return 1
    [[ "$result" = "$1"$'\n'* ]] || return 1
    printf '%s\n' "${result#*$'\n'}"
  }
  old_mem=$(ldnmp_tune_redis_get maxmemory) && old_policy=$(ldnmp_tune_redis_get maxmemory-policy) || return 1
  [[ "$old_mem" =~ ^[0-9]+$ && "$old_policy" =~ ^[a-z-]+$ ]] || return 1
  [ "$old_mem" = "$((redis_mb * 1024 * 1024))" ] && [ "$old_policy" = allkeys-lru ] || changed[redis]=y
  for service in nginx mysql redis "${php_services[@]}"; do
    [ "$(docker inspect -f '{{if .State.Running}}{{.Id}}{{end}}' "$service")" = "${old_id[$service]}" ] || return 1
  done
  cmp -s -- "$root/nginx.conf" "$work/nginx.old" || return 1
  ldnmp_tune_rollback() {
    local rc=$? ok=y c
    if [ "$rc" != 0 ]; then
      trap '' INT TERM
      for c in "${active[@]}"; do
        if [ "$(docker inspect -f '{{.Id}}' "$c")" != "${old_id[$c]}" ]; then ok=n; continue; fi
        case "$c" in
          nginx) cat "$work/nginx.old" > "$root/nginx.conf" && docker exec nginx nginx -t && docker exec nginx nginx -s reload || ok=n ;;
          php|php74) ldnmp_tune_restore_file "$c" "$work/$c/ini" "$php_ini" && ldnmp_tune_restore_file "$c" "$work/$c/pool" "$php_pool" && docker restart "$c" && ldnmp_update_readiness "$c" || ok=n ;;
          mysql)
            for name in custom_mysql_config.cnf custom_mysql_config-1.cnf; do ldnmp_tune_restore_file mysql "$work/mysql/$name" "$mysql_dir/$name" || ok=n; done
            docker restart mysql && ldnmp_update_readiness mysql || ok=n ;;
          redis) [ "$(docker exec redis redis-cli CONFIG SET maxmemory "$old_mem")" = OK ] && [ "$(docker exec redis redis-cli CONFIG SET maxmemory-policy "$old_policy")" = OK ] || ok=n ;;
        esac
      done
      if [ "$ok" = n ]; then keep_work=y; echo "调优恢复未确认，原配置保留在 $work" >&2; fi
    fi
    [ "$keep_work" = y ] || rm -rf -- "$work"
    return "$rc"
  }
  trap ldnmp_tune_rollback EXIT
  for service in nginx "${php_services[@]}" mysql redis; do
    [ "${changed[$service]:-}" = y ] || continue
    active=("$service" "${active[@]}")
    case "$service" in
      nginx) cat "$work/nginx.new" > "$root/nginx.conf" && docker exec nginx nginx -t && docker exec nginx nginx -s reload || return 1 ;;
      php|php74) docker cp "$work/optimized_php.ini" "$service:$php_ini" && docker cp "$work/$pool" "$service:$php_pool" && docker exec "$service" php-fpm -t && docker restart "$service" && ldnmp_update_readiness "$service" || return 1 ;;
      mysql)
        docker exec mysql rm -f -- "$mysql_dir/custom_mysql_config.cnf" "$mysql_dir/custom_mysql_config-1.cnf" || return 1
        if [ -s "$work/$mysql_file" ]; then docker cp "$work/$mysql_file" "mysql:$mysql_dir/$mysql_file" || return 1; fi
        docker restart mysql && ldnmp_update_readiness mysql || return 1 ;;
      redis) [ "$(docker exec redis redis-cli CONFIG SET maxmemory "${redis_mb}mb")" = OK ] && [ "$(docker exec redis redis-cli CONFIG SET maxmemory-policy allkeys-lru)" = OK ] && [ "$(ldnmp_tune_redis_get maxmemory)" = "$((redis_mb * 1024 * 1024))" ] && [ "$(ldnmp_tune_redis_get maxmemory-policy)" = allkeys-lru ] || return 1 ;;
    esac
  done
  echo 'LDNMP 调优完成；未变化的服务未重启。'
)

ldnmp_uninstall() (
  local root=/home/web reply file project ids remaining id details
  local -a manifests=()
  printf '将卸载 LDNMP 并删除 %s 及其中的网站、数据库和配置。/home 下的独立备份和共享镜像保留。\n' "$root"
  IFS= read -r -p '输入 yes 确认：' reply && [ "$reply" = yes ] || { echo '已取消。'; return 0; }
  exec 8>/run/kejilion-ldnmp-update.lock && flock -n 8 || return 1
  [[ -d $root && ! -L $root && -f $root/docker-compose.yml && ! -L $root/docker-compose.yml ]] || return 1
  cd /home || return 1
  for file in "$root/docker-compose.phpmyadmin.yml" "$root/docker-compose.yml"; do
    [[ ! -L $file ]] || return 1
    [ -e "$file" ] || continue
    [ -f "$file" ] || return 1
    project=$(set -o pipefail; docker compose --project-directory "$root" -f "$file" config --format json |
      python3 -c 'import json,sys; m=json.load(sys.stdin); s=m["services"]; assert m["name"] and set(s).issubset(sys.argv[1:]); assert all(v.get("container_name")==k for k,v in s.items()); print(m["name"])' nginx php php74 mysql redis phpmyadmin) || return 1
    ids=$(docker compose --project-directory "$root" -f "$file" ps -aq) || return 1
    for id in $ids; do
      [ "$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project"}} {{index .Config.Labels "com.docker.compose.project.working_dir"}}' "$id")" = "$project $root" ] || return 1
    done
    manifests+=("$file")
  done
  for file in "${manifests[@]}"; do
    docker compose --project-directory "$root" -f "$file" down || return 1
    remaining=$(docker compose --project-directory "$root" -f "$file" ps -aq) && [ -z "$remaining" ] || return 1
  done
  remaining=$(docker ps -a --format '{{.Names}}') || return 1
  if grep -Eq '^(nginx|php|php74|mysql|redis|phpmyadmin)$' <<< "$remaining"; then
    echo '仍有目标同名容器，保留网站目录。' >&2; return 1
  fi
  # Ignore an ancestor-only bind (e.g. an independent backup container mounting /home).
  ids=$(docker ps -q) || return 1
  for id in $ids; do
    details=$(docker inspect --type container "$id") || return 1
    python3 -c 'import json, os, sys
root = os.path.realpath(sys.argv[1])
blocked = False
for container in json.load(sys.stdin):
    for mount in container["Mounts"]:
        if mount["Type"] != "bind":
            continue
        source = mount["Source"]
        if os.path.commonpath((root, os.path.realpath(source))) == root:
            name = container["Name"]
            destination = mount["Destination"]
            print(f"容器 {name} 仍挂载 {source} → {destination}，保留网站目录。", file=sys.stderr)
            blocked = True
sys.exit(1 if blocked else 0)' "$root" <<< "$details" || return 1
  done
  rm -rf --one-file-system -- "$root" && [ ! -e "$root" ] && echo 'LDNMP 已卸载。'
)

ldnmp_update_restore_service() {
  local service="$1" previous_image="$2" live="$3" work="$4" previous_container="$5" current previous_ref rollback_ref suffix
  case "$service" in nginx|php|php74|phpmyadmin) ;; *) return 1 ;; esac
  cmp -s -- "$live" "$work/original" || return 1
  previous_ref=$(set -o pipefail; docker compose --project-directory "${live%/*}" -f "$work/before-service.yml" config --format json |
    python3 -c 'import json,sys; print(json.load(sys.stdin)["services"][sys.argv[1]]["image"])' "$service") || return 1
  rollback_ref="$previous_ref"
  if [ "$(docker image inspect --format '{{.Id}}' "$previous_ref" 2>/dev/null)" != "$previous_image" ]; then
    case "$service:$previous_ref" in
      php:php:*|php74:php:*) suffix="${previous_ref#php:}" ;;
      php:kejilion-rollback/*|php74:kejilion-rollback/*) suffix="${previous_ref##*:}"; suffix="${suffix%-*}" ;;
      php:*|php74:*)
        suffix=$(docker image inspect --format '{{index .Config.Labels "org.kejilion.ldnmp.php-base"}}' "$previous_image") || return 1
        suffix="${suffix#php:}" ;;
      *) suffix="$service" ;;
    esac
    [[ "$suffix" =~ ^[A-Za-z0-9_.-]+$ ]] || return 1
    rollback_ref="kejilion-rollback/$service:$suffix-${previous_image#sha256:}"
    docker image tag "$previous_image" "$rollback_ref" || return 1
  fi
  cp -p -- "$work/before-service.yml" "$work/restore.yml" &&
    ldnmp_compose_set_image "$service" "$rollback_ref" "$work/restore.yml" || return 1
  case "$service" in php|php74) ldnmp_prepare_php_socket_binds "$work/restore.yml" "${live%/*}" "$service" || return 1 ;; esac
  cmp -s -- "$live" "$work/original" && mv -fT -- "$work/restore.yml" "$live" || return 1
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
  echo "$service 已恢复运行，Compose 使用回滚镜像 $rollback_ref。" >&2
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

ldnmp_select_php74_version() {
  local entered
  read -e -r -p "请输入第二套 PHP 版本（服务名 php74，回车默认 $ldnmp_default_php74_version）：" entered || return 1
  entered=${entered:-$ldnmp_default_php74_version}
  [[ "$entered" =~ ^[0-9]{1,2}\.[0-9]{1,2}$ ]] || { echo '第二套 PHP 版本格式无效，请填写主次版本，例如 8.2。'; return 1; }
  ldnmp_selected_php74_version=$entered
}

ldnmp_mysql_update_path() {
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
# Compatibility is determined by the target server upgrading an isolated data copy.
print('same' if new[:2] == old[:2] else 'cross')
LDNMP_MYSQL_CHECK
}

# Only the standard writable bind is supported; never copy an assumed or different live mount.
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

ldnmp_mysql_restore_value() {
  python3 - "$1" "$2" "$3" <<'LDNMP_MYSQL_RESTORE_VALUE'
import json, pathlib, sys
s = json.load(open(sys.argv[1]))['services']['mysql']
root = pathlib.Path(sys.argv[2]).resolve()
mounts = s.get('volumes', [])
def reject():
    sys.exit('备份的 MySQL 挂载、启动配置或凭据不符合隔离预检要求，未停止原环境。')
if any(s.get(k) for k in ('command','entrypoint','tmpfs','secrets','configs','volumes_from','read_only','user')) or len(mounts) != 1:
    reject()
v = mounts[0]
data = pathlib.Path(v['source'])
if v['type'] != 'bind' or v['target'] != '/var/lib/mysql' or v.get('read_only') or data != data.resolve() or not data.is_relative_to(root) or data == root or ',' in str(data):
    reject()
dd = data / 'mysql.ibd'
password = s.get('environment', {}).get('MYSQL_ROOT_PASSWORD')
if not dd.is_file() or dd.is_symlink() or not password:
    reject()
print(data if sys.argv[3] == 'data' else s['environment'].get({'user':'MYSQL_USER','site-password':'MYSQL_PASSWORD'}.get(sys.argv[3], 'MYSQL_ROOT_PASSWORD')) or '')
LDNMP_MYSQL_RESTORE_VALUE
}

ldnmp_mysql_probe_available() {
  local names
  names=$(docker ps -a --format '{{.Names}}') || return 1
  if grep -Fxq -- "$1" <<< "$names"; then
    echo "已有隔离试升容器 $1，未覆盖；请先检查。" >&2
    return 1
  fi
  return 0
}

ldnmp_mysql_remove_probe() {
  local names
  docker rm -f "$1" >/dev/null 2>&1 && return 0
  names=$(docker ps -a --format '{{.Names}}') || return 1
  ! grep -Fxq -- "$1" <<< "$names"
}

# Root enumerates all non-system schemas; the same account used by K-managed
# sites must be able to read every existing base table, not just connect.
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

ldnmp_mysql_cleanup_backup() {
  [ -d "$1" ] && [ ! -L "$1" ] &&
    rm -rf --one-file-system -- "$1" && [ ! -e "$1" ] && [ ! -L "$1" ]
}

ldnmp_mysql_check_backup_space() {
  local data="$1" dest="$2" copies="$3" bytes available
  bytes=$(timeout 30 du -sx --block-size=1 -- "$data") || return 1
  bytes=${bytes%%[[:space:]]*}
  available=$(df -B1 --output=avail -- "$dest") || return 1
  available=${available##*$'\n'}
  read -r available <<< "$available"
  [[ "$bytes" =~ ^[0-9]+$ && "$available" =~ ^[0-9]+$ ]] &&
    (( available >= copies * bytes + 1024 * 1024 * 1024 )) || {
      echo 'MySQL 冷备份、试升或回滚所需磁盘空间不足，未停库。' >&2; return 1;
    }
}

ldnmp_mysql_probe_upgrade() {
  local probe="$1" image_id="$2" data="$3" password="$4" inventory="${5:-}" deadline=$((SECONDS + 300)) version
  local -a network_args=(--skip-networking)
  [ -z "$inventory" ] || network_args=(--bind-address=127.0.0.1)
  timeout 30 docker run -d --name "$probe" --network none --pull never \
    --mount "type=bind,src=$data,dst=/var/lib/mysql" "$image_id" "${network_args[@]}" --upgrade=AUTO >/dev/null || return 1
  while ((SECONDS < deadline)); do
    if version=$(MYSQL_PWD="$password" timeout 5 docker exec -e MYSQL_PWD "$probe" sh -ec '
      test "$(cat /proc/1/comm)" = mysqld
      exec mysql --protocol=socket -uroot -Nse "SELECT VERSION()"
    ' 2>/dev/null) && [ -n "$version" ]; then
      if [ -n "$inventory" ]; then
        MYSQL_ROOT_PASSWORD="$password" ldnmp_mysql_site_inventory "$probe" > "$inventory" &&
          ldnmp_mysql_check_site_tables "$inventory" "$inventory.sql" "$probe" || {
            echo '隔离副本的站点账号读表验证失败，未切换。' >&2; return 1;
          }
      fi
      echo "MySQL 数据副本升级并通过查询：$version"
      ldnmp_mysql_remove_probe "$probe"
      return $?
    fi
    [ "$(timeout 5 docker inspect --type container --format '{{.State.Running}}' "$probe")" = true ] || break
    sleep 2
  done
  echo 'MySQL 数据副本升级或查询失败，未启动生产新版。' >&2
  echo '如果日志提示不支持直升，请按 MySQL 官方路径先升级到所需中间版本。' >&2
  timeout 5 docker logs --tail 60 "$probe" >&2 || :
  return 1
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
  local live="$1" work="$2" backup="$3" source="$4" image="$5"
  local -a dc=(docker compose --project-directory "${live%/*}" -f "$live")
  cmp -s -- "$live" "$work/mysql-held.yml" &&
    [ -f "$backup/copy-complete" ] && [ -d "$backup/mysql" ] && [ ! -L "$source" ] || return 1
  cp -a --reflink=auto --sparse=always -- "$backup/mysql" "$backup/mysql.restore" || return 1
  cmp -s -- "$live" "$work/mysql-held.yml" || return 1
  "${dc[@]}" rm --stop --force mysql || return 1
  mv -T -- "$source" "$backup/mysql.failed" &&
    mv -T -- "$backup/mysql.restore" "$source" &&
    mv -fT -- "$work/mysql-rollback.yml" "$live" || return 1
  ldnmp_update_switch_service mysql "$image" "$live" "${live%/*}" &&
    ldnmp_mysql_site_inventory > "$work/mysql-sites.rollback" &&
    cmp -s -- "$backup/site-tables.before" "$work/mysql-sites.rollback" &&
    ldnmp_mysql_check_site_tables "$backup/site-tables.before" "$work/mysql-sites.rollback.sql" &&
    ldnmp_mysql_cleanup_backup "$backup"
}

ldnmp_update_prepared() (
  local choice="$1" mysql_version="${2:-}" php_version="${3:-}" ioncube="${4:-n}" mode="${5:-switch}"
  local php74_version="${6:-}" php74_ioncube="${7:-$ioncube}"
  local live=/home/web/docker-compose.yml work candidate model service base tag old_version new_version services changes service_ioncube nginx_mode preflight_php_tag
  local -a targets=() php_targets=() dc=(docker compose --project-directory /home/web -f "$live")
  local -A prepared_ids=() old_ids=() prepared_tags=() running_images=() php_snapshots=()
  local active_service= active_rollback= active_ready=n redis_extension_version=
  local mysql_update_kind= mysql_source= mysql_backup= mysql_probe= mysql_password= mysql_restart_old=n mysql_rollback_armed=n
  local -a updated=() skipped=()
  local attempted_service=
  [ "$EUID" -eq 0 ] && [ -s "$live" ] && [ ! -L "$live" ] && [ ! -L /home/web ] || return 1
  if [[ "$mysql_version" != '' && "$mysql_version" != latest && ! "$mysql_version" =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ ]]; then
    echo 'MySQL 版本格式错误。'; return 1
  fi
  case "$php_version" in '') ;; *[!0-9.]*|.*|*.) echo 'PHP 版本格式错误。'; return 1;; esac
  if [ -n "$php74_version" ]; then
    [[ "$choice" = all || "$choice" = php74 ]] && [[ "$php74_version" =~ ^[0-9]{1,2}\.[0-9]{1,2}$ ]] || return 1
  fi
  [[ "$php74_ioncube" = y || "$php74_ioncube" = n ]] || return 1
  exec 8>/run/kejilion-ldnmp-update.lock || return 1
  flock -n 8 || { echo '已有 LDNMP 更新正在进行。'; return 1; }
  # Fixed private staging slot under the update lock; no accumulating backup files.
  work=/home/web/.kejilion-update.work
  [ ! -L "$work" ] || return 1
  if [ -e /home/.kejilion-mysql-upgrade-backup ] || [ -L /home/.kejilion-mysql-upgrade-backup ]; then
    echo '存在待处理的 MySQL 更新备份，未覆盖备份或工作目录。' >&2; return 1
  fi
  ldnmp_mysql_probe_available kejilion-mysql-update-probe || return 1
  if [ -e "$work" ]; then
    [ "$(stat -c '%u:%a:%F' -- "$work")" = '0:700:directory' ] || return 1
    rm -rf -- "$work" || return 1
  fi
  (umask 077; mkdir -- "$work") || return 1
  ldnmp_cleanup_update() {
    local status="$1" snapshot
    local probe_clean=y keep_work=n
    trap '' INT TERM HUP
    if [ -n "$mysql_probe" ] && ! ldnmp_mysql_remove_probe "$mysql_probe"; then probe_clean=n; status=1; fi
    if [ "$mysql_rollback_armed" = y ]; then
      if ldnmp_mysql_rollback_cutover "$live" "$work" "$mysql_backup" "$mysql_source" "${running_images[mysql]}"; then
        echo 'MySQL 切换失败，已恢复原数据库并验证业务表，已删除临时备份。' >&2
      else
        echo "MySQL 回滚未确认，保留备份 $mysql_backup 与工作目录 $work。" >&2
        keep_work=y
      fi
      status=1
    fi
    if [ "$mysql_restart_old" = y ]; then
      if docker start "${old_ids[mysql]}" >/dev/null && ldnmp_update_readiness mysql; then
        echo '未启动生产新版，已恢复原 MySQL 容器。' >&2
        if [ -n "$mysql_backup" ] && [ -d "$mysql_backup" ] && [ "$probe_clean" = y ]; then
          ldnmp_mysql_check_site_tables "$work/mysql-sites.before" "$work/mysql-sites.recovered.sql" &&
            ldnmp_mysql_cleanup_backup "$mysql_backup" || status=1
        fi
      else
        echo '未确认原 MySQL 恢复运行，请立即检查。' >&2
        status=1
      fi
    fi
    for snapshot in "${php_snapshots[@]}"; do docker image rm "$snapshot" >/dev/null 2>&1 || :; done
    if [ "$probe_clean" = y ] && [ "$keep_work" = n ]; then
      rm -rf --one-file-system -- "$work" || status=1
    elif [ "$probe_clean" = n ]; then
      echo "试升容器清理未确认，保留工作目录：$work" >&2
    fi
    if [ "$choice" = all ] && [ "$mode" = switch ]; then
      printf '本次更新：已完成 [%s]；已跳过 [%s]；未完成 [%s]；未执行 [%s]。\n' "${updated[*]:-无}" "${skipped[*]:-无}" "${attempted_service:-无}" "$(for item in "${targets[@]}"; do [[ " ${updated[*]} ${skipped[*]} $attempted_service " == *" $item "* ]] || printf '%s ' "$item"; done)" >&2
    fi
    exit "$status"
  }
  trap 'ldnmp_cleanup_update "$?"' EXIT
  ldnmp_interrupt_update() {
    local status="$1"
    trap '' INT TERM
    case "$active_service" in
      nginx|php|php74)
        if [ "$active_ready" = y ] && cmp -s -- "$live" "$work/switch.yml"; then
          echo "$active_service 已通过运行检查，未继续更新其他服务。" >&2
        elif ldnmp_update_restore_service "$active_service" "$active_rollback" "$live" "$work" "${old_ids[$active_service]}"; then
          unset 'php_snapshots[$active_service]'
        else
          unset 'php_snapshots[$active_service]'
          echo "$active_service 中断后恢复未确认，保留恢复镜像 $active_rollback。" >&2
        fi ;;
      mysql|redis) echo "$active_service 切换中断，未尝试自动降级；请检查容器和数据。" >&2 ;;
    esac
    exit "$status"
  }
  trap 'ldnmp_interrupt_update 130' INT
  trap 'ldnmp_interrupt_update 143' TERM
  trap 'ldnmp_interrupt_update 129' HUP
  candidate="$work/compose.yml"; model="$work/model.json"
  cp -p -- "$live" "$work/original" && cp -p -- "$live" "$candidate" || return 1
  local -a trial=(docker compose --project-directory /home/web -f "$candidate")

  case "$choice" in
    nginx|mysql|redis) targets=("$choice") ;;
    php|php74) targets=("$choice"); php_targets=("$choice") ;;
    all)
      targets=(mysql redis php nginx); php_targets=(php)
      services=$("${dc[@]}" config --services) || return 1
      if printf '%s\n' "$services" | grep -Fxq php74; then
        targets=(mysql redis php php74 nginx); php_targets+=(php74)
      fi ;;
    *) return 1 ;;
  esac
  if ((${#php_targets[@]})); then
    ldnmp_prepare_php_socket_binds "$candidate" "${live%/*}" "${php_targets[@]}" || return 1
  fi
  [ -z "$mysql_version" ] || ldnmp_compose_set_image mysql "mysql:$mysql_version" "$candidate" || return 1
  [ -z "$php_version" ] || ldnmp_compose_set_image php "php:$php_version-fpm-alpine" "$candidate" || return 1
  if [ -n "$php74_version" ]; then
    [[ " ${php_targets[*]} " == *' php74 '* ]] || return 1
    ldnmp_compose_set_image php74 "php:$php74_version-fpm-alpine" "$candidate" || return 1
  fi
  case "$choice" in nginx|all) ldnmp_compose_set_image nginx nginx:alpine "$candidate" || return 1 ;; esac
  case "$choice" in redis|all) ldnmp_compose_set_image redis redis:alpine "$candidate" || return 1 ;; esac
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

  # Recover the upstream PHP tag from a previous locally prepared image.
  for service in "${php_targets[@]}"; do
    base=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["services"][sys.argv[2]]["image"])' "$model" "$service") || return 1
    case "$base" in
      kejilion-ldnmp/*)
        base=$(docker image inspect "$base" --format '{{index .Config.Labels "org.kejilion.ldnmp.php-base"}}') || return 1 ;;
      kejilion-rollback/*)
        base="${base##*:}"; base="php:${base%-*}" ;;
    esac
    case "$base" in php:*-fpm-alpine) ;; *) echo "不支持的 PHP 基础镜像：$base；旧容器不变。"; return 1;; esac
    ldnmp_compose_set_image "$service" "$base" "$candidate" || return 1
  done
  echo '预检：旧容器继续运行，先拉取目标镜像。'
  "${trial[@]}" pull --policy always "${targets[@]}" || return 1
  "${trial[@]}" config --format json > "$model" || return 1
  for service in "${targets[@]}"; do
    tag=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["services"][sys.argv[2]]["image"])' "$model" "$service") || return 1
    prepared_ids[$service]=$(docker image inspect "$tag" --format '{{.Id}}') || return 1
    case "$service" in
      mysql)
        old_version=$(docker exec mysql mysqld --version) || return 1
        new_version=$(docker run --rm --pull never --network none --entrypoint mysqld "${prepared_ids[$service]}" --version) || return 1
        mysql_update_kind=$(ldnmp_mysql_update_path "$old_version" "$new_version") || return 1
        mysql_source=$(ldnmp_mysql_upgrade_source "$model" "${old_ids[mysql]}") || return 1
        printf 'MySQL 更新预检（%s）：%s → %s；目标标签 %s。\n' "$([ "$mysql_update_kind" = cross ] && printf 跨版本 || printf 同版本线)" "$old_version" "$new_version" "$tag"
        docker run --rm --pull never --network none --entrypoint mysqld "${prepared_ids[$service]}" --validate-config || return 1 ;;
      redis)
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
        preflight_php_tag=$(ldnmp_stage_php_image "$service" "$tag" "$service_ioncube" "$work" "${prepared_ids[$service]}" "$redis_extension_version") || return 1
        ldnmp_stage_php_runtime "$service" "${prepared_ids[$service]}" "$preflight_php_tag" "$service_ioncube" "$work" "${live%/*}" "$nginx_mode" "${old_ids[$service]}" || return 1 ;;
    esac
    prepared_tags[$service]="$tag"
  done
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
    [ "$mysql_update_kind" != cross ] || echo 'MySQL 跨版本若需重建，确认更新并停库后才做数据副本试升。'
    return 0
  fi
  echo '预检通过：目标 PHP 使用新编译并验证的扩展，其他组件未变化则跳过。切换阶段不下载、不编译。'
  # Apply independently so a failed service does not rewrite the remaining service definitions.
  for service in "${targets[@]}"; do
    attempted_service="$service"
    if ! cmp -s -- "$live" "$work/original"; then
      echo '切换期间 Compose 被其他操作修改，停止后续更新。' >&2
      return 1
    fi
    cp -p -- "$live" "$work/switch.yml" &&
      ldnmp_compose_set_image "$service" "${prepared_tags[$service]}" "$work/switch.yml" || return 1
    case "$service" in php|php74) ldnmp_prepare_php_socket_binds "$work/switch.yml" "${live%/*}" "$service" || return 1 ;; esac
    if [ ! -e "$work/$service.runtime.tar" ] && ldnmp_update_can_skip_recreate "$service" "${prepared_ids[$service]}" "${old_ids[$service]}" "$work/switch.yml" /home/web; then
      if [ "$service" = mysql ] && ! cmp -s -- "$live" "$work/switch.yml"; then
        # The running container may already use the chosen tag; persist it without restarting.
        cp -p -- "$work/switch.yml" "$work/publish.yml" &&
          cmp -s -- "$live" "$work/original" && mv -fT -- "$work/publish.yml" "$live" &&
          cp -p -- "$live" "$work/original" || return 1
        echo "MySQL 已运行目标镜像，已写入 Compose 标签 ${prepared_tags[mysql]}。"
      else
        echo "$service 镜像和配置未变，运行正常，跳过重建。"
      fi
      skipped+=("$service")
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
      local confirm_mysql stop_state mysql_events mysql_ro mysql_sro rollback_tag source_dev backup_dev
      source_dev=$(stat -c %d -- "$mysql_source") && backup_dev=$(stat -c %d -- /home) &&
        [ "$source_dev" = "$backup_dev" ] && ! mountpoint -q -- "$mysql_source" || {
          echo 'MySQL 数据目录与固定回滚目录不在同一文件系统，或数据目录本身是挂载点；未停库。' >&2; return 1;
        }
      if [ "$mysql_update_kind" = cross ]; then
        echo "将暂停数据库服务，备份并试升 ${prepared_tags[mysql]}；正式验证前禁止业务写入。"
      else
        echo "将暂停数据库服务并备份，直接更新同版本线镜像 ${prepared_tags[mysql]}，不启动试升容器；正式验证前禁止业务写入。"
      fi
      read -r -p '确认更新 MySQL？输入 YES 继续：' confirm_mysql && [ "$confirm_mysql" = YES ] || return 1
      cmp -s -- "$live" "$work/original" && [ "$(docker inspect --type container --format '{{.Id}}' mysql)" = "${old_ids[mysql]}" ] || return 1
      ldnmp_update_readiness mysql || return 1
      read -r mysql_ro mysql_sro mysql_events <<< "$(ldnmp_mysql_root_sql 'SELECT @@global.read_only, @@global.super_read_only, @@global.event_scheduler')"
      [[ "$mysql_ro $mysql_sro" = '0 0' && "$mysql_events" =~ ^(ON|OFF|DISABLED)$ ]] || { echo '检测到非标准 MySQL 只读或事件配置，未切换。' >&2; return 1; }
      if [ "$mysql_update_kind" = cross ]; then
        mysql_password=$(docker exec "${old_ids[mysql]}" printenv MYSQL_ROOT_PASSWORD) && [ -n "$mysql_password" ] || return 1
      fi
      ldnmp_mysql_site_inventory > "$work/mysql-sites.before" &&
        ldnmp_mysql_check_site_tables "$work/mysql-sites.before" "$work/mysql-sites.sql" || {
          echo '升级前无法用站点数据库账号读取现有业务表，未停止 MySQL。若有使用独立账号的库，请先核对。' >&2; return 1;
        }
      ldnmp_mysql_check_backup_space "$mysql_source" /home 2 || return 1
      mysql_backup=/home/.kejilion-mysql-upgrade-backup
      (umask 077; mkdir -- "$mysql_backup") || { echo "固定备份目录 $mysql_backup 无法创建；若有上次备份，请先核对，未覆盖。" >&2; return 1; }
      cp -p -- "$live" "$mysql_backup/docker-compose.before.yml" &&
        cp -- "$work/mysql-sites.before" "$mysql_backup/site-tables.before" &&
        printf '%s\n' "${running_images[mysql]}" > "$mysql_backup/image.before" || return 1
      mysql_restart_old=y
      docker stop -t 120 "${old_ids[mysql]}" >/dev/null || return 1
      stop_state=$(docker inspect --type container --format '{{.State.Status}} {{.State.ExitCode}}' "${old_ids[mysql]}") || return 1
      [ "$stop_state" = 'exited 0' ] || { echo 'MySQL 未正常关闭，取消更新。' >&2; return 1; }
      cp -a --reflink=auto --sparse=always -- "$mysql_source" "$mysql_backup/mysql" &&
        touch "$mysql_backup/copy-complete" || { echo "冷备份不完整：$mysql_backup" >&2; return 1; }
      echo "已保留升级前冷备份：$mysql_backup"
      if [ "$mysql_update_kind" = cross ]; then
        cp -a --reflink=auto --sparse=always -- "$mysql_backup/mysql" "$work/mysql-probe-data" || return 1
        mysql_probe=kejilion-mysql-update-probe
        ldnmp_mysql_probe_upgrade "$mysql_probe" "${prepared_ids[mysql]}" "$work/mysql-probe-data" "$mysql_password" || return 1
        mysql_probe= mysql_password=
        rm -rf --one-file-system -- "$work/mysql-probe-data" || return 1
      fi
      cmp -s -- "$live" "$work/original" &&
        [ "$(docker inspect --type container --format '{{.Id}} {{.State.Status}}' mysql)" = "${old_ids[mysql]} exited" ] &&
        [ "$(docker image inspect "${prepared_tags[mysql]}" --format '{{.Id}}')" = "${prepared_ids[mysql]}" ] || return 1
      # Use a persistent read-only manifest until all checks pass, including across daemon restart.
      rollback_tag="kejilion-rollback/mysql:${running_images[mysql]#sha256:}"
      docker image tag "${running_images[mysql]}" "$rollback_tag" &&
        cp -p -- "$live" "$work/mysql-rollback.yml" &&
        ldnmp_compose_set_image mysql "$rollback_tag" "$work/mysql-rollback.yml" || return 1
      printf 'services:\n  mysql:\n    command: ["--super-read-only=ON", "--event-scheduler=OFF"]\n' > "$work/mysql-hold.override.yml" || return 1
      local -a mysql_held=(docker compose --project-directory "${live%/*}" -f "$work/switch.yml" -f "$work/mysql-hold.override.yml")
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
      updated+=(mysql)
      attempted_service=
      ldnmp_mysql_cleanup_backup "$mysql_backup" || { echo "MySQL 已升级，但临时备份清理失败：$mysql_backup" >&2; return 1; }
      docker image rm "$rollback_tag" >/dev/null 2>&1 || :
      echo 'MySQL 已升级，已确认恢复可写且站点账号能读表，已删除升级前临时备份。'
      continue
    fi
    active_service="$service" active_rollback="$rollback_image" active_ready=n
    if ! ldnmp_update_switch_service "$service" "${prepared_ids[$service]}" "$work/switch.yml" "${live%/*}" "$work/$service.runtime.tar" "$service_ioncube"; then
      case "$service" in
        nginx|php|php74)
          trap '' INT TERM
          if ldnmp_update_restore_service "$service" "$rollback_image" "$live" "$work" "${old_ids[$service]}"; then
            if [ "$(docker inspect --type container --format '{{.Image}}' "$service")" = "$rollback_image" ]; then
              unset 'php_snapshots[$service]'
            fi
          else
            unset 'php_snapshots[$service]'
            echo "$service 自动恢复未确认，保留恢复镜像 $rollback_image，请检查容器日志。" >&2
          fi ;;
        *) echo "$service 切换失败：未写入新标签，不自动降级或覆盖数据；检查容器和数据后再重建。" >&2 ;;
      esac
      echo '更新未完成，后续服务未切换。' >&2
      return 1
    fi
    active_ready=y
    cmp -s -- "$live" "$work/original" || { echo "$service 已切换，但 Compose 被其他操作修改，未覆盖配置。" >&2; return 1; }
    cp -p -- "$work/switch.yml" "$work/publish.yml" && mv -fT -- "$work/publish.yml" "$live" && cp -p -- "$live" "$work/original" || return 1
    active_service=
    updated+=("$service")
    attempted_service=
  done
  echo '更新完成，目标容器已通过运行检查。'
)

ldnmp_phpmyadmin_http() {
  docker exec "$1" php -d allow_url_fopen=1 -r '$c=stream_context_create(["http"=>["timeout"=>2]]); exit(@file_get_contents("http://127.0.0.1:80/",false,$c)===false ? 1 : 0);' >/dev/null 2>&1
}

phpmyadmin_upgrade() (
  local root=/home/web live=/home/web/docker-compose.phpmyadmin.yml work config image image_id old= old_image= probe= project i
  local ldnmp_pods=phpmyadmin
  local docker_port=8877
  local dbuse dbusepasswd

  [ -d "$root" ] && [ ! -L "$root" ] && [ ! -L "$live" ] || return 1
  exec 8>/run/kejilion-ldnmp-update.lock || return 1
  flock -n 8 || { echo '已有 LDNMP 更新正在进行。'; return 1; }
  work=$(mktemp -d "$root/.kejilion-phpmyadmin.XXXXXXXX") || return 1
  trap '[ -z "$probe" ] || docker rm -f "$probe" >/dev/null 2>&1 || :; rm -rf -- "$work"' EXIT
  config="$work/compose.yml"
  docker info --format '{{.ServerVersion}}' >/dev/null || return 1
  old=$(docker container ls -aq --no-trunc --filter 'name=^/phpmyadmin$') || return 1
  if [ -f "$live" ]; then
    cp -p -- "$live" "$work/original" && cp -p -- "$live" "$work/before-service.yml" && cp -p -- "$live" "$config" || return 1
  elif [ -z "$old" ]; then
    curl -fsSL --connect-timeout 8 --max-time 30 -o "$config" https://raw.githubusercontent.com/zaixiangjian/docker/refs/heads/main/docker-compose.phpmyadmin.yml || return 1
  else
    echo '未找到现有 phpMyAdmin 的 Compose；旧容器不会被删除。' >&2; return 1
  fi
  local -a dc=(docker compose --project-directory "$root" -f "$config")
  "${dc[@]}" config --format json > "$work/model.json" || return 1
  read -r project image < <(python3 - "$work/model.json" <<'LDNMP_PMA_MODEL'
import json, sys
m=json.load(open(sys.argv[1])); s=m['services']['phpmyadmin']
if s.get('container_name')!='phpmyadmin' or s.get('build') or s.get('entrypoint') or s.get('command') or s.get('volumes') or s.get('network_mode'):
    sys.exit('phpMyAdmin 使用自定义启动方式或挂载，未切换。')
print(m['name'], s['image'])
LDNMP_PMA_MODEL
  ) || return 1
  if [ "$image" != phpmyadmin:latest ]; then
    image=phpmyadmin:latest
    ldnmp_compose_set_image phpmyadmin "$image" "$config" || return 1
  fi
  if [ -n "$old" ]; then
    [ "$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project"}}/{{index .Config.Labels "com.docker.compose.service"}}' "$old")" = "$project/phpmyadmin" ] || return 1
    old_image=$(docker inspect -f '{{.Image}}' "$old") || return 1
    docker inspect -f '{{json .NetworkSettings.Networks}}' "$old" > "$work/networks.json" || return 1
    python3 -c 'import json,sys; m=json.load(open(sys.argv[1])); s=m["services"]["phpmyadmin"]; assert set(json.load(open(sys.argv[2])))=={m["networks"][k]["name"] for k in s.get("networks",{})}, "phpMyAdmin 网络与 Compose 不同，未切换"' "$work/model.json" "$work/networks.json" || return 1
  fi
  echo '先检查远程 phpMyAdmin 镜像，旧容器继续运行。'
  "${dc[@]}" pull --policy always phpmyadmin || return 1
  image_id=$(docker image inspect -f '{{.Id}}' "$image") || return 1
  if [ -n "$old" ] && ldnmp_update_can_skip_recreate phpmyadmin "$image_id" "$old" "$config" "$root"; then
    echo 'phpMyAdmin 镜像和配置未变，跳过重建。'; return 0
  fi
  probe=$(docker run -d --pull never --network none "$image_id") || return 1
  for ((i=0; i<20; i++)); do
    ldnmp_phpmyadmin_http "$probe" && break
    sleep 1
  done
  [ "$i" -lt 20 ] || { echo 'phpMyAdmin HTTP 预检失败，未切换。' >&2; return 1; }
  if [ -e "$work/original" ]; then cmp -s -- "$live" "$work/original" || return 1; else [ ! -e "$live" ] && [ ! -L "$live" ] || return 1; fi
  [ "$(docker container ls -aq --no-trunc --filter 'name=^/phpmyadmin$')" = "$old" ] &&
    [ "$(docker image inspect -f '{{.Id}}' "$image")" = "$image_id" ] || return 1
  if ! ldnmp_update_switch_service phpmyadmin "$image_id" "$config" "$root"; then
    if [ -n "$old" ]; then ldnmp_update_restore_service phpmyadmin "$old_image" "$live" "$work" "$old" || echo 'phpMyAdmin 恢复未确认，请检查容器。' >&2; fi
    return 1
  fi
  if [ -e "$work/original" ]; then
    cmp -s -- "$live" "$work/original" && mv -fT -- "$config" "$live" || return 1
  else
    ln -T -- "$config" "$live" || return 1
  fi
  cd "$root" || return 1
  dbuse=$(grep -oP 'MYSQL_USER:\s*\K.*' "$root/docker-compose.yml" | tr -d '[:space:]')
  dbusepasswd=$(grep -oP 'MYSQL_PASSWORD:\s*\K.*' "$root/docker-compose.yml" | tr -d '[:space:]')
  clear
  ip_address
  has_ipv4_has_ipv6
  check_docker_app_ip
  echo "登录信息: "
  echo "用户名: $dbuse"
  echo "密码: $dbusepasswd"
  echo
  send_stats "更新$ldnmp_pods"
  echo "更新${ldnmp_pods}完成"
)


cf_purge_cache() {
  local CONFIG_FILE="/home/web/config/cf-purge-cache.txt"
  local API_TOKEN
  local EMAIL
  local ZONE_IDS

  # 检查配置文件是否存在
  if [ -f "$CONFIG_FILE" ]; then
	# 从配置文件读取 API_TOKEN 和 zone_id
	read API_TOKEN EMAIL ZONE_IDS < "$CONFIG_FILE"
	# 将 ZONE_IDS 转换为数组
	ZONE_IDS=($ZONE_IDS)
  else
	# 提示用户是否清理缓存
	read -p "需要清理 Cloudflare 的缓存吗？（y/n）: " answer
	if [[ "$answer" == "y" ]]; then
	  echo "CF信息保存在$CONFIG_FILE，可以后期修改CF信息"
	  read -p "请输入你的 API_TOKEN: " API_TOKEN
	  read -p "请输入你的CF用户名: " EMAIL
	  read -p "请输入 zone_id（多个用空格分隔）: " -a ZONE_IDS

	  mkdir -p /home/web/config/
	  echo "$API_TOKEN $EMAIL ${ZONE_IDS[*]}" > "$CONFIG_FILE"
	fi
  fi

  # 循环遍历每个 zone_id 并执行清除缓存命令
  for ZONE_ID in "${ZONE_IDS[@]}"; do
	echo "正在清除缓存 for zone_id: $ZONE_ID"
	curl -X POST "https://api.cloudflare.com/client/v4/zones/$ZONE_ID/purge_cache" \
	-H "X-Auth-Email: $EMAIL" \
	-H "X-Auth-Key: $API_TOKEN" \
	-H "Content-Type: application/json" \
	--data '{"purge_everything":true}'
  done

  echo "缓存清除请求已发送完毕。"
}



# 定义缓存预热函数
preheat_cache() {
	local url_file="/home/web/config/urls.txt"

	# 检查文件是否存在
	if [[ ! -f "$url_file" ]]; then
		return
	fi

	# 从文件读取 URL 列表
	urls=()
	while IFS= read -r url; do
		urls+=("$url")
	done < "$url_file"

	# 遍历每个 URL 并进行缓存预热
	for url in "${urls[@]}"; do
		echo "预热缓存: $url"
		curl -s -o /dev/null \
			-H "User-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/91.0.4472.124 Safari/537.36" \
			-H "Accept: text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8" \
			"$url"
	done

	echo "缓存预热完成！"
}



web_cache() {
  send_stats "清理站点缓存"
  # docker exec -it nginx rm -rf /var/cache/nginx
  cf_purge_cache
  docker exec php php -r 'opcache_reset();'
  docker exec php74 php -r 'opcache_reset();'
  docker restart nginx php php74 redis
  docker exec redis redis-cli FLUSHALL
  docker exec -it redis redis-cli CONFIG SET maxmemory 512mb
  docker exec -it redis redis-cli CONFIG SET maxmemory-policy allkeys-lru
  preheat_cache
}




has_ipv4_has_ipv6() {

ip_address
if [ -z "$ipv4_address" ]; then
	has_ipv4=false
else
	has_ipv4=true
fi

if [ -z "$ipv6_address" ]; then
	has_ipv6=false
else
	has_ipv6=true
fi


}



check_docker_app() {

if docker inspect "$docker_name" &>/dev/null; then
	check_docker="${gl_lv}已安装${gl_bai}"
else
	check_docker="${hui}未安装${gl_bai}"
fi

}


check_docker_app_ip() {
echo "------------------------"
echo "访问地址:"
if $has_ipv4; then
	echo "http://$ipv4_address:$docker_port"
fi
if $has_ipv6; then
	echo "http://[$ipv6_address]:$docker_port"
fi

}



docker_app() {
send_stats "${docker_name}管理"
has_ipv4_has_ipv6
while true; do
	clear
	check_docker_app
	echo -e "$docker_name $check_docker"
	echo "$docker_describe"
	echo "$docker_url"
	if docker inspect "$docker_name" &>/dev/null; then
		check_docker_app_ip
	fi
	echo ""
	echo "------------------------"
	echo "1. 安装            2. 更新            3. 卸载"
	echo "------------------------"
	echo "0. 返回上一级"
	echo "------------------------"
	read -e -p "请输入你的选择: " choice
	 case $choice in
		1)
			install_docker || { break_end; continue; }
			eval "$docker_rum"
			clear
			echo "$docker_name 已经安装完成"
			check_docker_app_ip
			echo ""
			$docker_use
			$docker_passwd
			send_stats "安装$docker_name"
			;;
		2)
			install_docker || { break_end; continue; }
			docker rm -f "$docker_name"
			docker rmi -f "$docker_img"

			eval "$docker_rum"
			clear
			echo "$docker_name 已经安装完成"
			check_docker_app_ip
			echo ""
			$docker_use
			$docker_passwd
			send_stats "更新$docker_name"
			;;
		3)
			docker rm -f "$docker_name"
			docker rmi -f "$docker_img"
			rm -rf "/home/docker/$docker_name"
			echo "应用已卸载"
			send_stats "卸载$docker_name"
			;;
		0)
			break
			;;
		*)
			break
			;;
	 esac
	 break_end
done


}



cluster_python3() {
	cd ~/cluster/
	curl -sS -O ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/python-for-vps/main/cluster/$py_task
	python3 ~/cluster/$py_task
}


tmux_run() {
	# Check if the session already exists
	tmux has-session -t $SESSION_NAME 2>/dev/null
	# $? is a special variable that holds the exit status of the last executed command
	if [ $? != 0 ]; then
	  # Session doesn't exist, create a new one
	  tmux new -s $SESSION_NAME
	else
	  # Session exists, attach to it
	  tmux attach-session -t $SESSION_NAME
	fi
}


tmux_run_d() {

base_name="tmuxd"
tmuxd_ID=1

# 检查会话是否存在的函数
session_exists() {
  tmux has-session -t $1 2>/dev/null
}

# 循环直到找到一个不存在的会话名称
while session_exists "$base_name-$tmuxd_ID"; do
  tmuxd_ID=$((tmuxd_ID + 1))
done

# 创建新的 tmux 会话
tmux new -d -s "$base_name-$tmuxd_ID" "$tmuxd"


}



f2b_status() {
	 docker restart fail2ban
	 sleep 3
	 docker exec -it fail2ban fail2ban-client status
}

f2b_status_xxx() {
	docker exec -it fail2ban fail2ban-client status $xxx
}

f2b_install_sshd() {

	docker run -d \
		--name=fail2ban \
		--net=host \
		--cap-add=NET_ADMIN \
		--cap-add=NET_RAW \
		-e PUID=1000 \
		-e PGID=1000 \
		-e TZ=Etc/UTC \
		-e VERBOSITY=-vv \
		-v /path/to/fail2ban/config:/config \
		-v /var/log:/var/log:ro \
		-v /home/web/log/nginx/:/remotelogs/nginx:ro \
		--restart unless-stopped \
		lscr.io/linuxserver/fail2ban:latest

	sleep 3
	if grep -q 'Alpine' /etc/issue; then
		cd /path/to/fail2ban/config/fail2ban/filter.d
		curl -sS -O ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/config/main/fail2ban/alpine-sshd.conf
		curl -sS -O ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/config/main/fail2ban/alpine-sshd-ddos.conf
		cd /path/to/fail2ban/config/fail2ban/jail.d/
		curl -sS -O ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/config/main/fail2ban/alpine-ssh.conf
	elif command -v dnf &>/dev/null; then
		cd /path/to/fail2ban/config/fail2ban/jail.d/
		curl -sS -O ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/config/main/fail2ban/centos-ssh.conf
	else
		install rsyslog
		systemctl start rsyslog
		systemctl enable rsyslog
		cd /path/to/fail2ban/config/fail2ban/jail.d/
		curl -sS -O ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/config/main/fail2ban/linux-ssh.conf
	fi
}

f2b_sshd() {
	if grep -q 'Alpine' /etc/issue; then
		xxx=alpine-sshd
		f2b_status_xxx
	elif command -v dnf &>/dev/null; then
		xxx=centos-sshd
		f2b_status_xxx
	else
		xxx=linux-sshd
		f2b_status_xxx
	fi
}






server_reboot() {

	read -e -p "$(echo -e "${gl_huang}提示: ${gl_bai}现在重启服务器吗？(Y/N): ")" rboot
	case "$rboot" in
	  [Yy])
		echo "已重启"
		reboot
		;;
	  *)
		echo "已取消"
		;;
	esac


}

output_status() {
	output=$(awk 'BEGIN { rx_total = 0; tx_total = 0 }
		NR > 2 { rx_total += $2; tx_total += $10 }
		END {
			rx_units = "Bytes";
			tx_units = "Bytes";
			if (rx_total > 1024) { rx_total /= 1024; rx_units = "KB"; }
			if (rx_total > 1024) { rx_total /= 1024; rx_units = "MB"; }
			if (rx_total > 1024) { rx_total /= 1024; rx_units = "GB"; }

			if (tx_total > 1024) { tx_total /= 1024; tx_units = "KB"; }
			if (tx_total > 1024) { tx_total /= 1024; tx_units = "MB"; }
			if (tx_total > 1024) { tx_total /= 1024; tx_units = "GB"; }

			printf("总接收: %.2f %s\n总发送: %.2f %s\n", rx_total, rx_units, tx_total, tx_units);
		}' /proc/net/dev)

}


ldnmp_install_status() {
  local service
  for service in nginx php mysql redis; do
    [ "$(docker inspect --type container -f '{{.State.Running}}' "$service")" = true ] || {
      echo "$service 未运行或无法检查，未开始部署。" >&2; return 1;
    }
  done
}


nginx_install_status() {
  [ "$(docker inspect --type container -f '{{.State.Running}}' nginx)" = true ] || {
    echo 'Nginx 未运行或无法检查，未开始部署。' >&2; return 1;
  }
}


ldnmp_web_on() {
	  clear
	  echo "您的 $webname 搭建好了！"
	  echo "https://$yuming"
	  echo "------------------------"
	  echo "$webname 安装信息如下: "

}

nginx_web_on() {
	  clear
	  echo "您的 $webname 搭建好了！"
	  echo "https://$yuming"

}












check_panel_app() {

if $lujing ; then
	check_panel="${gl_lv}已安装${gl_bai}"
else
	check_panel="${hui}未安装${gl_bai}"
fi

}



install_panel() {
send_stats "${panelname}管理"
while true; do
	clear
	check_panel_app
	echo -e "$panelname $check_panel"
	echo "${panelname}是一款时下流行且强大的运维管理面板。"
	echo "官网介绍: $panelurl "

	echo ""
	echo "------------------------"
	echo "1. 安装            2. 管理            3. 卸载"
	echo "------------------------"
	echo "0. 返回上一级"
	echo "------------------------"
	read -e -p "请输入你的选择: " choice
	 case $choice in
		1)
			iptables_open
			install wget
			if grep -q 'Alpine' /etc/issue; then
				$ubuntu_mingling
				$ubuntu_mingling2
			elif command -v dnf &>/dev/null; then
				$centos_mingling
				$centos_mingling2
			elif grep -qi 'Ubuntu' /etc/os-release; then
				$ubuntu_mingling
				$ubuntu_mingling2
			elif grep -qi 'Debian' /etc/os-release; then
				$ubuntu_mingling
				$ubuntu_mingling2
			else
				echo "不支持的系统"
			fi
			send_stats "${panelname}安装"
			;;
		2)
			$gongneng1
			$gongneng1_1
			send_stats "${panelname}控制"
			;;
		3)
			$gongneng2
			$gongneng2_1
			$gongneng2_2
			send_stats "${panelname}卸载"
			;;
		0)
			break
			;;
		*)
			break
			;;
	 esac
	 break_end
done

}





current_timezone() {
	if grep -q 'Alpine' /etc/issue; then
	   date +"%Z %z"
	else
	   timedatectl | grep "Time zone" | awk '{print $3}'
	fi

}


set_timedate() {
  local shiqu="${1:-}"
  # 限定为 zoneinfo 相对名称，拒绝空值、选项、路径穿越和多余参数。
  if (( $# != 1 )) || [[ ! "$shiqu" =~ ^[A-Za-z0-9_][A-Za-z0-9_+-]*(/[A-Za-z0-9_][A-Za-z0-9_+-]*)*$ ]]; then
    echo "时区参数无效，例如：Asia/Shanghai 或 UTC。" >&2
    return 1
  fi
  if (( EUID != 0 )); then
    echo "请以 root 身份设置时区。" >&2
    return 1
  fi

  if [[ -f /etc/alpine-release ]]; then
    if ! command -v apk >/dev/null 2>&1; then
      echo "未找到 Alpine 包管理器 apk。" >&2
      return 1
    fi
    apk add --no-cache tzdata || return 1
    if [[ ! -f "/usr/share/zoneinfo/$shiqu" ]] ||
       [[ "$(LC_ALL=C head -c 4 "/usr/share/zoneinfo/$shiqu" 2>/dev/null)" != TZif ]]; then
      echo "不存在有效的时区数据：$shiqu" >&2
      return 1
    fi
    # 先移除 localtime 链接，避免 cp 沿旧链接覆盖其他时区数据。
    ln -sfn "/usr/share/zoneinfo/$shiqu" /etc/localtime || return 1
    printf '%s\n' "$shiqu" > /etc/timezone || return 1
    # 设置时区无需写硬件时钟，容器通常也没有 RTC。
  else
    if ! command -v timedatectl >/dev/null 2>&1; then
      echo "未找到 timedatectl，无法设置系统时区。" >&2
      return 1
    fi
    # 由 timedatectl 验证时区是否存在，并保留失败状态。
    timedatectl set-timezone "$shiqu" || return 1
  fi
  return 0
}


# 手动校时，不改变时区或覆盖已有 NTP 配置。开始
manual_clock_sync() {
  local backend answer previous current attempt marker=/run/systemd/timesync/synchronized
  _linux_require_root || return 1
  if command -v chronyc >/dev/null 2>&1 && timeout 5 chronyc tracking >/dev/null 2>&1; then
    backend=chrony
  elif command -v timedatectl >/dev/null 2>&1 && command systemctl is-active --quiet systemd-timesyncd.service; then
    backend=systemd-timesyncd
  else
    echo "未检测到正在运行且可用的 Chrony 或 systemd-timesyncd；未修改时间或 NTP 配置。"
    return 1
  fi
  echo "当前 UTC：$(date -u '+%Y-%m-%d %H:%M:%S UTC')"
  echo "使用 $backend 校时。系统时间可能跳变，影响正在运行的任务。"
  IFS= read -r -p '请输入小写 yes 继续，其他输入取消：' answer && [ "$answer" = yes ] || {
    echo "已取消校时。"; return 0;
  }
  if [ "$backend" = chrony ]; then
    if ! timeout 15 chronyc waitsync 3 0 0 3 >/dev/null; then
      echo "Chrony 尚未与时间源同步，请检查 chronyc sources -v；未执行强制校时。"
      return 1
    fi
    if ! timeout 10 chronyc makestep || ! timeout 15 chronyc waitsync 4 0.05 0 3; then
      echo "未验证 Chrony 校时成功，请检查 chronyc tracking。"; return 1
    fi
  else
    previous=$(stat -c '%y' "$marker" 2>/dev/null) || previous=''
    if ! command systemctl restart systemd-timesyncd.service; then
      echo "无法启动新一轮时间同步。"; return 1
    fi
    for ((attempt=0; attempt<20; attempt++)); do
      current=$(stat -c '%y' "$marker" 2>/dev/null) || current=''
      if [[ -n "$current" && "$current" != "$previous" ]] &&
          [ "$(timedatectl show -p NTPSynchronized --value 2>/dev/null)" = yes ]; then
        break
      fi
      sleep 1
    done
    if (( attempt == 20 )); then
      echo "未确认收到新的时间同步，请检查 timedatectl timesync-status。"; return 1
    fi
  fi
  echo "已验证时间同步。当前 UTC：$(date -u '+%Y-%m-%d %H:%M:%S UTC')"
}
# 手动校时，不改变时区或覆盖已有 NTP 配置。结束

install_chrony_for_clock_sync() {
  local unit units answer chrony_unit=''
  _linux_require_root || return 1
  if [ ! -d /run/systemd/system ] || ! command -v apt-get >/dev/null 2>&1; then
    echo "此入口仅支持使用 systemd 和 APT 的 Debian/Ubuntu 主机。"
    return 1
  fi
  units=$(command systemctl list-unit-files --type=service --no-legend --no-pager) || {
    echo "无法检查现有时间服务，未安装。"; return 1;
  }
  while read -r unit _; do
    case "$unit" in
      chrony.service) chrony_unit=$unit ;;
      chronyd.service) chrony_unit=${chrony_unit:-$unit} ;;
      systemd-timesyncd.service|ntp.service|ntpd.service|ntpsec.service|openntpd.service)
        echo "已存在 $unit；为避免替换现有时间服务，未安装 Chrony。"; return 1 ;;
    esac
  done <<< "$units"
  if [ -n "$chrony_unit" ] && command -v chronyc >/dev/null 2>&1 &&
      command systemctl is-active --quiet "$chrony_unit"; then
    echo "Chrony 已安装并运行，请选择 999 校时。"
    return 0
  fi
  echo "将安装或启动 Chrony 时间同步服务，不更改时区。服务启动后可能修正系统时间。"
  IFS= read -r -p '请输入小写 yes 继续，其他输入取消：' answer && [ "$answer" = yes ] || {
    echo "已取消。"; return 0;
  }
  if [ -z "$chrony_unit" ] || ! command -v chronyc >/dev/null 2>&1; then
    wait_for_lock 300 || return 1
    if ! apt-get -o DPkg::Lock::Timeout=300 -o APT::Update::Error-Mode=any update ||
        ! DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=300 --no-remove install -y chrony; then
      echo "Chrony 安装失败，请查看上面的 APT/dpkg 错误。"; return 1
    fi
    chrony_unit=${chrony_unit:-chrony.service}
  fi
  if ! command -v chronyc >/dev/null 2>&1 ||
      ! command systemctl enable --now "$chrony_unit" ||
      ! command systemctl is-active --quiet "$chrony_unit"; then
    echo "未验证 Chrony 已启动，请检查 $chrony_unit。"; return 1
  fi
  echo "Chrony 已启动。请等待连接时间源，再选择 999 校时。"
}

wait_for_lock() {
  local timeout="${1:-300}" start=$SECONDS
  local locks=(/var/lib/dpkg/lock-frontend /var/lib/dpkg/lock
               /var/lib/apt/lists/lock /var/cache/apt/archives/lock)
  [[ "$timeout" =~ ^[0-9]+$ ]] || return 1
  if ! command -v fuser >/dev/null 2>&1; then
    echo "提示：未安装 fuser，由包管理器自行检查锁。" >&2
    return 0
  fi
  while fuser "${locks[@]}" >/dev/null 2>&1; do
    if (( SECONDS - start >= timeout )); then
      echo "等待软件包管理器锁超时，停止操作。" >&2
      return 1
    fi
    echo "等待软件包管理器释放锁..."
    sleep 2
  done
}

fix_dpkg() {
  DEBIAN_FRONTEND=noninteractive dpkg --configure -a
}

_linux_require_root() {
  if (( EUID != 0 )); then
    echo "请以 root 身份运行。" >&2
    return 1
  fi
}

linux_update() {
  _linux_require_root || return 1
  echo -e "${gl_huang}正在系统更新...${gl_bai}"
  if command -v dnf >/dev/null 2>&1; then
    dnf -y update || return 1
  elif command -v yum >/dev/null 2>&1; then
    yum -y update || return 1
  elif command -v apt-get >/dev/null 2>&1; then
    wait_for_lock 300 || return 1
    fix_dpkg || return 1
    DEBIAN_FRONTEND=noninteractive apt-get \
      -o DPkg::Lock::Timeout=300 -o APT::Update::Error-Mode=any update || return 1
    # 常规升级，不自动移除已安装软件包。
    DEBIAN_FRONTEND=noninteractive apt-get \
      -o DPkg::Lock::Timeout=300 -y upgrade || return 1
  elif command -v apk >/dev/null 2>&1; then
    apk update || return 1
    apk upgrade || return 1
  elif command -v pacman >/dev/null 2>&1; then
    pacman -Syu --noconfirm || return 1
  elif command -v zypper >/dev/null 2>&1; then
    zypper --non-interactive refresh || return 1
    zypper --non-interactive update || return 1
  elif command -v opkg >/dev/null 2>&1; then
    opkg update || return 1
    echo "软件包列表已刷新；未执行 OpenWrt 全量软件包升级。"
    return 0
  else
    echo "未知的包管理器！" >&2
    return 1
  fi
  echo "系统更新命令执行完成（可能仍有保留的软件包或需要重启）。"
  return 0
}

linux_clean() {
  _linux_require_root || return 1
  echo -e "${gl_huang}正在清理软件包缓存...${gl_bai}"
  # 只清包缓存，不卸载软件，不清日志和临时目录。
  if command -v dnf >/dev/null 2>&1; then
    dnf clean packages || return 1
  elif command -v yum >/dev/null 2>&1; then
    yum clean packages || return 1
  elif command -v apt-get >/dev/null 2>&1; then
    wait_for_lock 300 || return 1
    apt-get -o DPkg::Lock::Timeout=300 clean || return 1
  elif command -v apk >/dev/null 2>&1; then
    apk cache clean || return 1
  elif command -v pacman >/dev/null 2>&1; then
    if command -v paccache >/dev/null 2>&1; then
      paccache -rk2 || return 1
    else
      echo "未安装 paccache，跳过包缓存清理，保留回退所需的软件包。"
    fi
  elif command -v zypper >/dev/null 2>&1; then
    zypper --non-interactive clean || return 1
  elif command -v opkg >/dev/null 2>&1; then
    echo "跳过 OpenWrt 缓存清理，不删除 /tmp 中的运行状态。"
  else
    echo "未知的包管理器！" >&2
    return 1
  fi
  echo "清理完成：未卸载软件，未清理系统日志或临时目录。"
  return 0
}



bbr_on() {

cat > /etc/sysctl.conf << EOF
net.ipv4.tcp_congestion_control=bbr
EOF
sysctl -p

}


set_dns() {

rm /etc/resolv.conf

# 检查机器是否有IPv6地址
ipv6_available=0
if [[ $(ip -6 addr | grep -c "inet6") -gt 0 ]]; then
	ipv6_available=1
fi

echo "nameserver $dns1_ipv4" > /etc/resolv.conf
echo "nameserver $dns2_ipv4" >> /etc/resolv.conf


if [[ $ipv6_available -eq 1 ]]; then
	echo "nameserver $dns1_ipv6" >> /etc/resolv.conf
	echo "nameserver $dns2_ipv6" >> /etc/resolv.conf
fi

echo "DNS地址已更新"
echo "------------------------"
cat /etc/resolv.conf
echo "------------------------"

}


restart_ssh() {
	restart sshd ssh > /dev/null 2>&1

}


new_ssh_port() {


  # 备份 SSH 配置文件
  cp /etc/ssh/sshd_config /etc/ssh/sshd_config.bak

  sed -i 's/^\s*#\?\s*Port/Port/' /etc/ssh/sshd_config

  # 替换 SSH 配置文件中的端口号
  sed -i "s/Port [0-9]\+/Port $new_port/g" /etc/ssh/sshd_config

  rm -rf /etc/ssh/sshd_config.d/* /etc/ssh/ssh_config.d/*

  # 重启 SSH 服务
  restart_ssh

  iptables_open
  remove iptables-persistent ufw firewalld iptables-services > /dev/null 2>&1

  echo "SSH 端口已修改为: $new_port"

  sleep 1

}



add_sshkey() {

# ssh-keygen -t rsa -b 4096 -C "xxxx@gmail.com" -f /root/.ssh/sshkey -N ""
ssh-keygen -t ed25519 -C "xxxx@gmail.com" -f /root/.ssh/sshkey -N ""

cat ~/.ssh/sshkey.pub >> ~/.ssh/authorized_keys
chmod 600 ~/.ssh/authorized_keys


ip_address
echo -e "私钥信息已生成，务必复制保存，可保存成 ${gl_huang}${ipv4_address}_ssh.key${gl_bai} 文件，用于以后的SSH登录"

echo "--------------------------------"
cat ~/.ssh/sshkey
echo "--------------------------------"

sed -i -e 's/^\s*#\?\s*PermitRootLogin .*/PermitRootLogin prohibit-password/' \
	   -e 's/^\s*#\?\s*PasswordAuthentication .*/PasswordAuthentication no/' \
	   -e 's/^\s*#\?\s*PubkeyAuthentication .*/PubkeyAuthentication yes/' \
	   -e 's/^\s*#\?\s*ChallengeResponseAuthentication .*/ChallengeResponseAuthentication no/' /etc/ssh/sshd_config
rm -rf /etc/ssh/sshd_config.d/* /etc/ssh/ssh_config.d/*
echo -e "${gl_lv}ROOT私钥登录已开启，已关闭ROOT密码登录，重连将会生效${gl_bai}"

}


add_sshpasswd() {

echo "设置你的ROOT密码"
passwd
sed -i 's/^\s*#\?\s*PermitRootLogin.*/PermitRootLogin yes/g' /etc/ssh/sshd_config;
sed -i 's/^\s*#\?\s*PasswordAuthentication.*/PasswordAuthentication yes/g' /etc/ssh/sshd_config;
rm -rf /etc/ssh/sshd_config.d/* /etc/ssh/ssh_config.d/*
restart_ssh
echo -e "${gl_lv}ROOT登录设置完毕！${gl_bai}"

}


root_use() {
clear
[ "$EUID" -ne 0 ] && echo -e "${gl_huang}提示: ${gl_bai}该功能需要root用户才能运行！" && break_end && kejilion
}



dd_xitong() {
		send_stats "重装系统"
		dd_xitong_MollyLau() {
			wget --no-check-certificate -qO InstallNET.sh "${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/Tools/master/Linux_reinstall/InstallNET.sh" && chmod a+x InstallNET.sh

		}

		dd_xitong_bin456789() {
			curl -O ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/reinstall/main/reinstall.sh
		}

		dd_xitong_1() {
		  echo -e "重装后初始用户名: ${gl_huang}root${gl_bai}  初始密码: ${gl_huang}LeitboGi0ro${gl_bai}  初始端口: ${gl_huang}22${gl_bai}"
		  echo -e "按任意键继续..."
		  read -n 1 -s -r -p ""
		  install wget
		  dd_xitong_MollyLau
		}

		dd_xitong_2() {
		  echo -e "重装后初始用户名: ${gl_huang}Administrator${gl_bai}  初始密码: ${gl_huang}Teddysun.com${gl_bai}  初始端口: ${gl_huang}3389${gl_bai}"
		  echo -e "按任意键继续..."
		  read -n 1 -s -r -p ""
		  install wget
		  dd_xitong_MollyLau
		}

		dd_xitong_3() {
		  echo -e "重装后初始用户名: ${gl_huang}root${gl_bai}  初始密码: ${gl_huang}123@@@${gl_bai}  初始端口: ${gl_huang}22${gl_bai}"
		  echo -e "按任意键继续..."
		  read -n 1 -s -r -p ""
		  dd_xitong_bin456789
		}

		dd_xitong_4() {
		  echo -e "重装后初始用户名: ${gl_huang}Administrator${gl_bai}  初始密码: ${gl_huang}123@@@${gl_bai}  初始端口: ${gl_huang}3389${gl_bai}"
		  echo -e "按任意键继续..."
		  read -n 1 -s -r -p ""
		  dd_xitong_bin456789
		}

		  while true; do
			root_use
			echo "重装系统"
			echo "--------------------------------"
			echo -e "${gl_hong}注意: ${gl_bai}重装有风险失联，不放心者慎用。重装预计花费15分钟，请提前备份数据。"
			echo -e "${hui}感谢MollyLau大佬和bin456789大佬的脚本支持！${gl_bai} "
			echo "------------------------"
			echo "原地址1"
			echo "			wget --no-check-certificate -qO InstallNET.sh "${gh_proxy}https://raw.githubusercontent.com/leitbogioro/Tools/master/Linux_reinstall/InstallNET.sh" && chmod a+x InstallNET.sh"
			echo "原地址2"
			echo "			curl -O ${gh_proxy}https://raw.githubusercontent.com/bin456789/reinstall/main/reinstall.sh"
   			echo "------------------------"
   			echo "133. Debian 13"
			echo "1. Debian 12                  2. Debian 11"
			echo "3. Debian 10                  4. Debian 9"
			echo "------------------------"
			echo "11. Ubuntu 24.04              12. Ubuntu 22.04"
			echo "13. Ubuntu 20.04              14. Ubuntu 18.04"
			echo "------------------------"
			echo "21. Rocky Linux 9             22. Rocky Linux 8"
			echo "23. Alma Linux 9              24. Alma Linux 8"
			echo "25. oracle Linux 9            26. oracle Linux 8"
			echo "27. Fedora Linux 41           28. Fedora Linux 40"
			echo "29. CentOS 7"
			echo "------------------------"
			echo "31. Alpine Linux              32. Arch Linux"
			echo "33. Kali Linux                34. openEuler"
			echo "35. openSUSE Tumbleweed"
			echo "------------------------"
			echo "41. Windows 11                42. Windows 10"
			echo "43. Windows 7                 44. Windows Server 2022"
			echo "45. Windows Server 2019       46. Windows Server 2016"
			echo "------------------------"
			echo "0. 返回上一级选单"
			echo "------------------------"
			read -e -p "请选择要重装的系统: " sys_choice
			case "$sys_choice" in
   			  133)
				send_stats "重装debian 13"
				dd_xitong_1
				bash InstallNET.sh -debian 13
				reboot
				exit
				;;
			  1)
				send_stats "重装debian 12"
				dd_xitong_1
				bash InstallNET.sh -debian 12
				reboot
				exit
				;;
			  2)
				send_stats "重装debian 11"
				dd_xitong_1
				bash InstallNET.sh -debian 11
				reboot
				exit
				;;
			  3)
				send_stats "重装debian 10"
				dd_xitong_1
				bash InstallNET.sh -debian 10
				reboot
				exit
				;;
			  4)
				send_stats "重装debian 9"
				dd_xitong_1
				bash InstallNET.sh -debian 9
				reboot
				exit
				;;
			  11)
				send_stats "重装ubuntu 24.04"
				dd_xitong_1
				bash InstallNET.sh -ubuntu 24.04
				reboot
				exit
				;;
			  12)
				send_stats "重装ubuntu 22.04"
				dd_xitong_1
				bash InstallNET.sh -ubuntu 22.04
				reboot
				exit
				;;
			  13)
				send_stats "重装ubuntu 20.04"
				dd_xitong_1
				bash InstallNET.sh -ubuntu 20.04
				reboot
				exit
				;;
			  14)
				send_stats "重装ubuntu 18.04"
				dd_xitong_1
				bash InstallNET.sh -ubuntu 18.04
				reboot
				exit
				;;


			  21)
				send_stats "重装rockylinux9"
				dd_xitong_3
				bash reinstall.sh rocky
				reboot
				exit
				;;

			  22)
				send_stats "重装rockylinux8"
				dd_xitong_3
				bash reinstall.sh rocky 8
				reboot
				exit
				;;

			  23)
				send_stats "重装alma9"
				dd_xitong_3
				bash reinstall.sh alma
				reboot
				exit
				;;

			  24)
				send_stats "重装alma8"
				dd_xitong_3
				bash reinstall.sh alma 8
				reboot
				exit
				;;

			  25)
				send_stats "重装oracle9"
				dd_xitong_3
				bash reinstall.sh oracle
				reboot
				exit
				;;

			  26)
				send_stats "重装oracle8"
				dd_xitong_3
				bash reinstall.sh oracle 8
				reboot
				exit
				;;

			  27)
				send_stats "重装fedora40"
				dd_xitong_3
				bash reinstall.sh fedora
				reboot
				exit
				;;

			  28)
				send_stats "重装fedora39"
				dd_xitong_3
				bash reinstall.sh fedora 40
				reboot
				exit
				;;

			  29)
				send_stats "重装centos 7"
				dd_xitong_1
				bash InstallNET.sh -centos 7
				reboot
				exit
				;;

			  31)
				send_stats "重装alpine"
				dd_xitong_1
				bash InstallNET.sh -alpine
				reboot
				exit
				;;

			  32)
				send_stats "重装arch"
				dd_xitong_3
				bash reinstall.sh arch
				reboot
				exit
				;;

			  33)
				send_stats "重装kali"
				dd_xitong_3
				bash reinstall.sh kali
				reboot
				exit
				;;

			  34)
				send_stats "重装openeuler"
				dd_xitong_3
				bash reinstall.sh openeuler
				reboot
				exit
				;;

			  35)
				send_stats "重装opensuse"
				dd_xitong_3
				bash reinstall.sh opensuse
				reboot
				exit
				;;

			  41)
				send_stats "重装windows11"
				dd_xitong_2
				bash InstallNET.sh -windows 11 -lang "cn"
				reboot
				exit
				;;
			  42)
				dd_xitong_2
				send_stats "重装windows10"
				bash InstallNET.sh -windows 10 -lang "cn"
				reboot
				exit
				;;
			  43)
				send_stats "重装windows7"
				dd_xitong_4
				URL="https://massgrave.dev/windows_7_links"
				web_content=$(wget -q -O - "$URL")
				iso_link=$(echo "$web_content" | grep -oP '(?<=href=")[^"]*cn[^"]*windows_7[^"]*professional[^"]*x64[^"]*\.iso')
				# bash reinstall.sh windows --image-name 'Windows 7 Professional' --lang zh-cn
				# bash reinstall.sh windows --iso='$iso_link' --image-name='Windows 7 PROFESSIONAL'
				bash reinstall.sh windows --iso="$iso_link" --image-name='Windows 7 PROFESSIONAL'
				reboot
				exit
				;;
			  44)
				send_stats "重装windows server 22"
				dd_xitong_4
				URL="https://massgrave.dev/windows_server_links"
				web_content=$(wget -q -O - "$URL")
				iso_link=$(echo "$web_content" | grep -oP '(?<=href=")[^"]*cn[^"]*windows_server[^"]*2022[^"]*x64[^"]*\.iso')
				bash reinstall.sh windows --iso="$iso_link" --image-name='Windows Server 2022 SERVERDATACENTER'
				reboot
				exit
				;;
			  45)
				send_stats "重装windows server 19"
				dd_xitong_2
				bash InstallNET.sh -windows 2019 -lang "cn"
				reboot
				exit
				;;
			  46)
				send_stats "重装windows server 16"
				dd_xitong_2
				bash InstallNET.sh -windows 2016 -lang "cn"
				reboot
				exit
				;;
			  0)
				break
				;;
			  *)
				echo "无效的选择，请重新输入。"
				break
				;;
			esac
		  done
}


bbrv3() {
		  root_use
		  send_stats "bbrv3管理"

		  cpu_arch=$(uname -m)
		  if [ "$cpu_arch" = "aarch64" ]; then
			bash <(curl -sL jhb.ovh/jb/bbrv3arm.sh)
			break_end
			linux_Settings
		  fi

		  if dpkg -l | grep -q 'linux-xanmod'; then
			while true; do
				  clear
				  kernel_version=$(uname -r)
				  echo "您已安装xanmod的BBRv3内核"
				  echo "当前内核版本: $kernel_version"

				  echo ""
				  echo "内核管理"
				  echo "------------------------"
				  echo "1. 更新BBRv3内核              2. 卸载BBRv3内核"
				  echo "------------------------"
				  echo "0. 返回上一级选单"
				  echo "------------------------"
				  read -e -p "请输入你的选择: " sub_choice

				  case $sub_choice in
					  1)
						apt purge -y 'linux-*xanmod1*'
						update-grub

						# wget -qO - https://dl.xanmod.org/archive.key | gpg --dearmor -o /usr/share/keyrings/xanmod-archive-keyring.gpg --yes
						wget -qO - ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/sh/main/archive.key | gpg --dearmor -o /usr/share/keyrings/xanmod-archive-keyring.gpg --yes

						# 步骤3：添加存储库
						echo 'deb [signed-by=/usr/share/keyrings/xanmod-archive-keyring.gpg] http://deb.xanmod.org releases main' | tee /etc/apt/sources.list.d/xanmod-release.list

						# version=$(wget -q https://dl.xanmod.org/check_x86-64_psabi.sh && chmod +x check_x86-64_psabi.sh && ./check_x86-64_psabi.sh | grep -oP 'x86-64-v\K\d+|x86-64-v\d+')
						version=$(wget -q ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/sh/main/check_x86-64_psabi.sh && chmod +x check_x86-64_psabi.sh && ./check_x86-64_psabi.sh | grep -oP 'x86-64-v\K\d+|x86-64-v\d+')

						apt update -y
						apt install -y linux-xanmod-x64v$version

						echo "XanMod内核已更新。重启后生效"
						rm -f /etc/apt/sources.list.d/xanmod-release.list
						rm -f check_x86-64_psabi.sh*

						server_reboot

						  ;;
					  2)
						apt purge -y 'linux-*xanmod1*'
						update-grub
						echo "XanMod内核已卸载。重启后生效"
						server_reboot
						  ;;
					  0)
						  break  # 跳出循环，退出菜单
						  ;;

					  *)
						  break  # 跳出循环，退出菜单
						  ;;

				  esac
			done
		else

		  clear
		  echo "设置BBR3加速"
		  echo "视频介绍: https://www.bilibili.com/video/BV14K421x7BS?t=0.1"
		  echo "------------------------------------------------"
		  echo "仅支持Debian/Ubuntu"
		  echo "请备份数据，将为你升级Linux内核开启BBR3"
		  echo "VPS是512M内存的，请提前添加1G虚拟内存，防止因内存不足失联！"
		  echo "------------------------------------------------"
		  read -e -p "确定继续吗？(Y/N): " choice

		  case "$choice" in
			[Yy])
			if [ -r /etc/os-release ]; then
				. /etc/os-release
				if [ "$ID" != "debian" ] && [ "$ID" != "ubuntu" ]; then
					echo "当前环境不支持，仅支持Debian和Ubuntu系统"
					break_end
					linux_Settings
				fi
			else
				echo "无法确定操作系统类型"
				break_end
				linux_Settings
			fi

			check_swap
			install wget gnupg

			# wget -qO - https://dl.xanmod.org/archive.key | gpg --dearmor -o /usr/share/keyrings/xanmod-archive-keyring.gpg --yes
			wget -qO - ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/sh/main/archive.key | gpg --dearmor -o /usr/share/keyrings/xanmod-archive-keyring.gpg --yes

			# 步骤3：添加存储库
			echo 'deb [signed-by=/usr/share/keyrings/xanmod-archive-keyring.gpg] http://deb.xanmod.org releases main' | tee /etc/apt/sources.list.d/xanmod-release.list

			# version=$(wget -q https://dl.xanmod.org/check_x86-64_psabi.sh && chmod +x check_x86-64_psabi.sh && ./check_x86-64_psabi.sh | grep -oP 'x86-64-v\K\d+|x86-64-v\d+')
			version=$(wget -q ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/sh/main/check_x86-64_psabi.sh && chmod +x check_x86-64_psabi.sh && ./check_x86-64_psabi.sh | grep -oP 'x86-64-v\K\d+|x86-64-v\d+')

			apt update -y
			apt install -y linux-xanmod-x64v$version

			bbr_on

			echo "XanMod内核安装并BBR3启用成功。重启后生效"
			rm -f /etc/apt/sources.list.d/xanmod-release.list
			rm -f check_x86-64_psabi.sh*
			server_reboot

			  ;;
			[Nn])
			  echo "已取消"
			  ;;
			*)
			  echo "无效的选择，请输入 Y 或 N。"
			  ;;
		  esac
		fi

}


elrepo_install() {
	# 导入 ELRepo GPG 公钥
	echo "导入 ELRepo GPG 公钥..."
	rpm --import https://www.elrepo.org/RPM-GPG-KEY-elrepo.org
	# 检测系统版本
	os_version=$(rpm -q --qf "%{VERSION}" $(rpm -qf /etc/os-release) 2>/dev/null | awk -F '.' '{print $1}')
	os_name=$(awk -F= '/^NAME/{print $2}' /etc/os-release)
	# 确保我们在一个支持的操作系统上运行
	if [[ "$os_name" != *"Red Hat"* && "$os_name" != *"AlmaLinux"* && "$os_name" != *"Rocky"* && "$os_name" != *"Oracle"* && "$os_name" != *"CentOS"* ]]; then
		echo "不支持的操作系统：$os_name"
		break_end
		linux_Settings
	fi
	# 打印检测到的操作系统信息
	echo "检测到的操作系统: $os_name $os_version"
	# 根据系统版本安装对应的 ELRepo 仓库配置
	if [[ "$os_version" == 8 ]]; then
		echo "安装 ELRepo 仓库配置 (版本 8)..."
		yum -y install https://www.elrepo.org/elrepo-release-8.el8.elrepo.noarch.rpm
	elif [[ "$os_version" == 9 ]]; then
		echo "安装 ELRepo 仓库配置 (版本 9)..."
		yum -y install https://www.elrepo.org/elrepo-release-9.el9.elrepo.noarch.rpm
	else
		echo "不支持的系统版本：$os_version"
		break_end
		linux_Settings
	fi
	# 启用 ELRepo 内核仓库并安装最新的主线内核
	echo "启用 ELRepo 内核仓库并安装最新的主线内核..."
	yum -y --enablerepo=elrepo-kernel install kernel-ml
	echo "已安装 ELRepo 仓库配置并更新到最新主线内核。"
	server_reboot

}


elrepo() {
		  root_use
		  send_stats "红帽内核管理"
		  if uname -r | grep -q 'elrepo'; then
			while true; do
				  clear
				  kernel_version=$(uname -r)
				  echo "您已安装elrepo内核"
				  echo "当前内核版本: $kernel_version"

				  echo ""
				  echo "内核管理"
				  echo "------------------------"
				  echo "1. 更新elrepo内核              2. 卸载elrepo内核"
				  echo "------------------------"
				  echo "0. 返回上一级选单"
				  echo "------------------------"
				  read -e -p "请输入你的选择: " sub_choice

				  case $sub_choice in
					  1)
						dnf remove -y elrepo-release
						rpm -qa | grep elrepo | grep kernel | xargs rpm -e --nodeps
						elrepo_install
						send_stats "更新红帽内核"
						server_reboot

						  ;;
					  2)
						dnf remove -y elrepo-release
						rpm -qa | grep elrepo | grep kernel | xargs rpm -e --nodeps
						echo "elrepo内核已卸载。重启后生效"
						send_stats "卸载红帽内核"
						server_reboot

						  ;;
					  0)
						  break  # 跳出循环，退出菜单
						  ;;

					  *)
						  break  # 跳出循环，退出菜单
						  ;;

				  esac
			done
		else

		  clear
		  echo "请备份数据，将为你升级Linux内核"
		  echo "视频介绍: https://www.bilibili.com/video/BV1mH4y1w7qA?t=529.2"
		  echo "------------------------------------------------"
		  echo "仅支持红帽系列发行版 CentOS/RedHat/Alma/Rocky/oracle "
		  echo "升级Linux内核可提升系统性能和安全，建议有条件的尝试，生产环境谨慎升级！"
		  echo "------------------------------------------------"
		  read -e -p "确定继续吗？(Y/N): " choice

		  case "$choice" in
			[Yy])
			  check_swap
			  elrepo_install
			  send_stats "升级红帽内核"
			  server_reboot
			  ;;
			[Nn])
			  echo "已取消"
			  ;;
			*)
			  echo "无效的选择，请输入 Y 或 N。"
			  ;;
		  esac
		fi

}




clamav_freshclam() {
	echo -e "${gl_huang}正在更新病毒库...${gl_bai}"
	docker run --rm \
		--name clamav \
		--mount source=clam_db,target=/var/lib/clamav \
		clamav/clamav-debian:latest \
		freshclam
}

clamav_scan() {
	if [ $# -eq 0 ]; then
		echo "请指定要扫描的目录。"
		return
	fi

	echo -e "${gl_huang}正在扫描目录$@... ${gl_bai}"

	# 构建 mount 参数
	MOUNT_PARAMS=""
	for dir in "$@"; do
		MOUNT_PARAMS+="--mount type=bind,source=${dir},target=/mnt/host${dir} "
	done

	# 构建 clamscan 命令参数
	SCAN_PARAMS=""
	for dir in "$@"; do
		SCAN_PARAMS+="/mnt/host${dir} "
	done

	mkdir -p /home/docker/clamav/log/ > /dev/null 2>&1
	> /home/docker/clamav/log/scan.log > /dev/null 2>&1

	# 执行 Docker 命令
	docker run -it --rm \
		--name clamav \
		--mount source=clam_db,target=/var/lib/clamav \
		$MOUNT_PARAMS \
		-v /home/docker/clamav/log/:/var/log/clamav/ \
		clamav/clamav-debian:latest \
		clamscan -r --log=/var/log/clamav/scan.log $SCAN_PARAMS

	echo -e "${gl_lv}$@ 扫描完成，病毒报告存放在${gl_huang}/home/docker/clamav/log/scan.log${gl_bai}"
	echo -e "${gl_lv}如果有病毒请在${gl_huang}scan.log${gl_lv}文件中搜索FOUND关键字确认病毒位置 ${gl_bai}"

}







clamav() {
		  root_use
		  send_stats "病毒扫描管理"
		  while true; do
				clear
				echo "clamav病毒扫描工具"
				echo "视频介绍: https://www.bilibili.com/video/BV1TqvZe4EQm?t=0.1"
				echo "------------------------"
				echo "是一个开源的防病毒软件工具，主要用于检测和删除各种类型的恶意软件。"
				echo "包括病毒、特洛伊木马、间谍软件、恶意脚本和其他有害软件。"
				echo "------------------------"
				echo -e "${gl_lv}1. 全盘扫描 ${gl_bai}             ${gl_huang}2. 重要目录扫描 ${gl_bai}            ${gl_kjlan} 3. 自定义目录扫描 ${gl_bai}"
				echo "------------------------"
				echo "0. 返回上一级选单"
				echo "------------------------"
				read -e -p "请输入你的选择: " sub_choice
				case $sub_choice in
					1)
					  send_stats "全盘扫描"
					  install_docker
					  docker volume create clam_db > /dev/null 2>&1
					  clamav_freshclam
					  clamav_scan /
					  break_end

						;;
					2)
					  send_stats "重要目录扫描"
					  install_docker
					  docker volume create clam_db > /dev/null 2>&1
					  clamav_freshclam
					  clamav_scan /etc /var /usr /home /root
					  break_end
						;;
					3)
					  send_stats "自定义目录扫描"
					  read -e -p "请输入要扫描的目录，用空格分隔（例如：/etc /var /usr /home /root）: " directories
					  install_docker
					  clamav_freshclam
					  clamav_scan $directories
					  break_end
						;;
					*)
					  break  # 跳出循环，退出菜单
						;;
				esac
		  done

}




# 高性能模式优化函数
optimize_high_performance() {
	echo -e "${gl_lv}切换到${tiaoyou_moshi}...${gl_bai}"

	echo -e "${gl_lv}优化文件描述符...${gl_bai}"
	ulimit -n 65535

	echo -e "${gl_lv}优化虚拟内存...${gl_bai}"
	sysctl -w vm.swappiness=10 2>/dev/null
	sysctl -w vm.dirty_ratio=15 2>/dev/null
	sysctl -w vm.dirty_background_ratio=5 2>/dev/null
	sysctl -w vm.overcommit_memory=1 2>/dev/null
	sysctl -w vm.min_free_kbytes=65536 2>/dev/null

	echo -e "${gl_lv}优化网络设置...${gl_bai}"
	sysctl -w net.core.rmem_max=16777216 2>/dev/null
	sysctl -w net.core.wmem_max=16777216 2>/dev/null
	sysctl -w net.core.netdev_max_backlog=250000 2>/dev/null
	sysctl -w net.core.somaxconn=4096 2>/dev/null
	sysctl -w net.ipv4.tcp_rmem='4096 87380 16777216' 2>/dev/null
	sysctl -w net.ipv4.tcp_wmem='4096 65536 16777216' 2>/dev/null
	sysctl -w net.ipv4.tcp_congestion_control=bbr 2>/dev/null
	sysctl -w net.ipv4.tcp_max_syn_backlog=8192 2>/dev/null
	sysctl -w net.ipv4.tcp_tw_reuse=1 2>/dev/null
	sysctl -w net.ipv4.ip_local_port_range='1024 65535' 2>/dev/null

	echo -e "${gl_lv}优化缓存管理...${gl_bai}"
	sysctl -w vm.vfs_cache_pressure=50 2>/dev/null

	echo -e "${gl_lv}优化CPU设置...${gl_bai}"
	sysctl -w kernel.sched_autogroup_enabled=0 2>/dev/null

	echo -e "${gl_lv}其他优化...${gl_bai}"
	# 禁用透明大页面，减少延迟
	echo never > /sys/kernel/mm/transparent_hugepage/enabled
	# 禁用 NUMA balancing
	sysctl -w kernel.numa_balancing=0 2>/dev/null


}

# 均衡模式优化函数
optimize_balanced() {
	echo -e "${gl_lv}切换到均衡模式...${gl_bai}"

	echo -e "${gl_lv}优化文件描述符...${gl_bai}"
	ulimit -n 32768

	echo -e "${gl_lv}优化虚拟内存...${gl_bai}"
	sysctl -w vm.swappiness=30 2>/dev/null
	sysctl -w vm.dirty_ratio=20 2>/dev/null
	sysctl -w vm.dirty_background_ratio=10 2>/dev/null
	sysctl -w vm.overcommit_memory=0 2>/dev/null
	sysctl -w vm.min_free_kbytes=32768 2>/dev/null

	echo -e "${gl_lv}优化网络设置...${gl_bai}"
	sysctl -w net.core.rmem_max=8388608 2>/dev/null
	sysctl -w net.core.wmem_max=8388608 2>/dev/null
	sysctl -w net.core.netdev_max_backlog=125000 2>/dev/null
	sysctl -w net.core.somaxconn=2048 2>/dev/null
	sysctl -w net.ipv4.tcp_rmem='4096 87380 8388608' 2>/dev/null
	sysctl -w net.ipv4.tcp_wmem='4096 32768 8388608' 2>/dev/null
	sysctl -w net.ipv4.tcp_congestion_control=bbr 2>/dev/null
	sysctl -w net.ipv4.tcp_max_syn_backlog=4096 2>/dev/null
	sysctl -w net.ipv4.tcp_tw_reuse=1 2>/dev/null
	sysctl -w net.ipv4.ip_local_port_range='1024 49151' 2>/dev/null

	echo -e "${gl_lv}优化缓存管理...${gl_bai}"
	sysctl -w vm.vfs_cache_pressure=75 2>/dev/null

	echo -e "${gl_lv}优化CPU设置...${gl_bai}"
	sysctl -w kernel.sched_autogroup_enabled=1 2>/dev/null

	echo -e "${gl_lv}其他优化...${gl_bai}"
	# 还原透明大页面
	echo always > /sys/kernel/mm/transparent_hugepage/enabled
	# 还原 NUMA balancing
	sysctl -w kernel.numa_balancing=1 2>/dev/null


}

# 还原默认设置函数
restore_defaults() {
	echo -e "${gl_lv}还原到默认设置...${gl_bai}"

	echo -e "${gl_lv}还原文件描述符...${gl_bai}"
	ulimit -n 1024

	echo -e "${gl_lv}还原虚拟内存...${gl_bai}"
	sysctl -w vm.swappiness=60 2>/dev/null
	sysctl -w vm.dirty_ratio=20 2>/dev/null
	sysctl -w vm.dirty_background_ratio=10 2>/dev/null
	sysctl -w vm.overcommit_memory=0 2>/dev/null
	sysctl -w vm.min_free_kbytes=16384 2>/dev/null

	echo -e "${gl_lv}还原网络设置...${gl_bai}"
	sysctl -w net.core.rmem_max=212992 2>/dev/null
	sysctl -w net.core.wmem_max=212992 2>/dev/null
	sysctl -w net.core.netdev_max_backlog=1000 2>/dev/null
	sysctl -w net.core.somaxconn=128 2>/dev/null
	sysctl -w net.ipv4.tcp_rmem='4096 87380 6291456' 2>/dev/null
	sysctl -w net.ipv4.tcp_wmem='4096 16384 4194304' 2>/dev/null
	sysctl -w net.ipv4.tcp_congestion_control=cubic 2>/dev/null
	sysctl -w net.ipv4.tcp_max_syn_backlog=2048 2>/dev/null
	sysctl -w net.ipv4.tcp_tw_reuse=0 2>/dev/null
	sysctl -w net.ipv4.ip_local_port_range='32768 60999' 2>/dev/null

	echo -e "${gl_lv}还原缓存管理...${gl_bai}"
	sysctl -w vm.vfs_cache_pressure=100 2>/dev/null

	echo -e "${gl_lv}还原CPU设置...${gl_bai}"
	sysctl -w kernel.sched_autogroup_enabled=1 2>/dev/null

	echo -e "${gl_lv}还原其他优化...${gl_bai}"
	# 还原透明大页面
	echo always > /sys/kernel/mm/transparent_hugepage/enabled
	# 还原 NUMA balancing
	sysctl -w kernel.numa_balancing=1 2>/dev/null

}



# 网站搭建优化函数
optimize_web_server() {
	echo -e "${gl_lv}切换到网站搭建优化模式...${gl_bai}"

	echo -e "${gl_lv}优化文件描述符...${gl_bai}"
	ulimit -n 65536

	echo -e "${gl_lv}优化虚拟内存...${gl_bai}"
	sysctl -w vm.swappiness=10 2>/dev/null
	sysctl -w vm.dirty_ratio=20 2>/dev/null
	sysctl -w vm.dirty_background_ratio=10 2>/dev/null
	sysctl -w vm.overcommit_memory=1 2>/dev/null
	sysctl -w vm.min_free_kbytes=65536 2>/dev/null

	echo -e "${gl_lv}优化网络设置...${gl_bai}"
	sysctl -w net.core.rmem_max=16777216 2>/dev/null
	sysctl -w net.core.wmem_max=16777216 2>/dev/null
	sysctl -w net.core.netdev_max_backlog=5000 2>/dev/null
	sysctl -w net.core.somaxconn=4096 2>/dev/null
	sysctl -w net.ipv4.tcp_rmem='4096 87380 16777216' 2>/dev/null
	sysctl -w net.ipv4.tcp_wmem='4096 65536 16777216' 2>/dev/null
	sysctl -w net.ipv4.tcp_congestion_control=bbr 2>/dev/null
	sysctl -w net.ipv4.tcp_max_syn_backlog=8192 2>/dev/null
	sysctl -w net.ipv4.tcp_tw_reuse=1 2>/dev/null
	sysctl -w net.ipv4.ip_local_port_range='1024 65535' 2>/dev/null

	echo -e "${gl_lv}优化缓存管理...${gl_bai}"
	sysctl -w vm.vfs_cache_pressure=50 2>/dev/null

	echo -e "${gl_lv}优化CPU设置...${gl_bai}"
	sysctl -w kernel.sched_autogroup_enabled=0 2>/dev/null

	echo -e "${gl_lv}其他优化...${gl_bai}"
	# 禁用透明大页面，减少延迟
	echo never > /sys/kernel/mm/transparent_hugepage/enabled
	# 禁用 NUMA balancing
	sysctl -w kernel.numa_balancing=0 2>/dev/null


}


Kernel_optimize() {
	root_use
	while true; do
	  clear
	  send_stats "Linux内核调优管理"
	  echo "Linux系统内核参数优化"
	  echo "视频介绍: https://www.bilibili.com/video/BV1Kb421J7yg?t=0.1"
	  echo "------------------------------------------------"
	  echo "提供多种系统参数调优模式，用户可以根据自身使用场景进行选择切换。"
	  echo -e "${gl_huang}提示: ${gl_bai}生产环境请谨慎使用！"
	  echo "--------------------"
	  echo "1. 高性能优化模式：     最大化系统性能，优化文件描述符、虚拟内存、网络设置、缓存管理和CPU设置。"
	  echo "2. 均衡优化模式：       在性能与资源消耗之间取得平衡，适合日常使用。"
	  echo "3. 网站优化模式：       针对网站服务器进行优化，提高并发连接处理能力、响应速度和整体性能。"
	  echo "4. 直播优化模式：       针对直播推流的特殊需求进行优化，减少延迟，提高传输性能。"
	  echo "5. 游戏服优化模式：     针对游戏服务器进行优化，提高并发处理能力和响应速度。"
	  echo "6. 还原默认设置：       将系统设置还原为默认配置。"
	  echo "--------------------"
	  echo "0. 返回上一级"
	  echo "--------------------"
	  read -e -p "请输入你的选择: " sub_choice
	  case $sub_choice in
		  1)
			  cd ~
			  clear
			  tiaoyou_moshi="高性能优化模式"
			  optimize_high_performance
			  send_stats "高性能模式优化"
			  ;;
		  2)
			  cd ~
			  clear
			  optimize_balanced
			  send_stats "均衡模式优化"
			  ;;
		  3)
			  cd ~
			  clear
			  optimize_web_server
			  send_stats "网站优化模式"
			  ;;
		  4)
			  cd ~
			  clear
			  tiaoyou_moshi="直播优化模式"
			  optimize_high_performance
			  send_stats "直播推流优化"
			  ;;
		  5)
			  cd ~
			  clear
			  tiaoyou_moshi="游戏服优化模式"
			  optimize_high_performance
			  send_stats "游戏服优化"
			  ;;
		  6)
			  cd ~
			  clear
			  restore_defaults
			  send_stats "还原默认设置"
			  ;;
		  0)
			  break
			  ;;
		  *)
			  echo "无效的选择，请重新输入。"
			  ;;
	  esac
	  break_end
	done
}





update_locale() {
	local lang=$1
	local locale_file=$2

	if [ -f /etc/os-release ]; then
		. /etc/os-release
		case $ID in
			debian|ubuntu|kali)
				install locales
				sed -i "s/^\s*#\?\s*${locale_file}/${locale_file}/" /etc/locale.gen
				locale-gen
				echo "LANG=${lang}" > /etc/default/locale
				export LANG=${lang}
				echo -e "${gl_lv}系统语言已经修改为: $lang 重新连接SSH生效。${gl_bai}"
				break_end
				;;
			centos|rhel|almalinux|rocky|fedora)
				install glibc-langpack-zh
				localectl set-locale LANG=${lang}
				echo "LANG=${lang}" | tee /etc/locale.conf
				echo -e "${gl_lv}系统语言已经修改为: $lang 重新连接SSH生效。${gl_bai}"
				break_end
				;;
			*)
				echo "不支持的系统: $ID"
				break_end
				;;
		esac
	else
		echo "不支持的系统，无法识别系统类型。"
		break_end
	fi
}




linux_language() {
root_use
send_stats "切换系统语言"
while true; do
  clear
  echo "当前系统语言: $LANG"
  echo "------------------------"
  echo "1. 英文          2. 简体中文          3. 繁体中文"
  echo "------------------------"
  echo "0. 返回上一级"
  echo "------------------------"
  read -e -p "输入你的选择: " choice

  case $choice in
	  1)
		  update_locale "en_US.UTF-8" "en_US.UTF-8"
		  send_stats "切换到英文"
		  ;;
	  2)
		  update_locale "zh_CN.UTF-8" "zh_CN.UTF-8"
		  send_stats "切换到简体中文"
		  ;;
	  3)
		  update_locale "zh_TW.UTF-8" "zh_TW.UTF-8"
		  send_stats "切换到繁体中文"
		  ;;
	  *)
		  break
		  ;;
  esac
done
}



shell_bianse_profile() {

if command -v dnf &>/dev/null || command -v yum &>/dev/null; then
	sed -i '/^PS1=/d' ~/.bashrc
	echo "${bianse}" >> ~/.bashrc
	# source ~/.bashrc
else
	sed -i '/^PS1=/d' ~/.profile
	echo "${bianse}" >> ~/.profile
	# source ~/.profile
fi
echo -e "${gl_lv}变更完成。重新连接SSH后可查看变化！${bai}"

break_end

}



shell_bianse() {
  root_use
  send_stats "命令行美化工具"
  while true; do
	clear
	echo "命令行美化工具"
	echo "------------------------"
	echo -e "1. \033[1;32mroot \033[1;34mlocalhost \033[1;31m~ \033[0m${bai}#"
	echo -e "2. \033[1;35mroot \033[1;36mlocalhost \033[1;33m~ \033[0m${bai}#"
	echo -e "3. \033[1;31mroot \033[1;32mlocalhost \033[1;34m~ \033[0m${bai}#"
	echo -e "4. \033[1;36mroot \033[1;33mlocalhost \033[1;37m~ \033[0m${bai}#"
	echo -e "5. \033[1;37mroot \033[1;31mlocalhost \033[1;32m~ \033[0m${bai}#"
	echo -e "6. \033[1;33mroot \033[1;34mlocalhost \033[1;35m~ \033[0m${bai}#"
	echo -e "7. root localhost ~ #"
	echo "------------------------"
	echo "0. 返回上一级"
	echo "------------------------"
	read -e -p "输入你的选择: " choice

	case $choice in
	  1)
		bianse="PS1='\[\033[1;32m\]\u\[\033[0m\]@\[\033[1;34m\]\h\[\033[0m\] \[\033[1;31m\]\w\[\033[0m\] # '"
		shell_bianse_profile

		;;
	  2)
		bianse="PS1='\[\033[1;35m\]\u\[\033[0m\]@\[\033[1;36m\]\h\[\033[0m\] \[\033[1;33m\]\w\[\033[0m\] # '"
		shell_bianse_profile
		;;
	  3)
		bianse="PS1='\[\033[1;31m\]\u\[\033[0m\]@\[\033[1;32m\]\h\[\033[0m\] \[\033[1;34m\]\w\[\033[0m\] # '"
		shell_bianse_profile
		;;
	  4)
		bianse="PS1='\[\033[1;36m\]\u\[\033[0m\]@\[\033[1;33m\]\h\[\033[0m\] \[\033[1;37m\]\w\[\033[0m\] # '"
		shell_bianse_profile
		;;
	  5)
		bianse="PS1='\[\033[1;37m\]\u\[\033[0m\]@\[\033[1;31m\]\h\[\033[0m\] \[\033[1;32m\]\w\[\033[0m\] # '"
		shell_bianse_profile
		;;
	  6)
		bianse="PS1='\[\033[1;33m\]\u\[\033[0m\]@\[\033[1;34m\]\h\[\033[0m\] \[\033[1;35m\]\w\[\033[0m\] # '"
		shell_bianse_profile
		;;
	  7)
		bianse=""
		shell_bianse_profile
		;;
	  *)
		break
		;;
	esac

  done
}




linux_trash() {
  root_use
  send_stats "系统回收站"

  local bashrc_profile="/root/.bashrc"
  local TRASH_DIR="$HOME/.local/share/Trash/files"

  while true; do

	local trash_status
	if ! grep -q "trash-put" "$bashrc_profile"; then
		trash_status="${hui}未启用${gl_bai}"
	else
		trash_status="${gl_lv}已启用${gl_bai}"
	fi

	clear
	echo -e "当前回收站 ${trash_status}"
	echo -e "启用后rm删除的文件先进入回收站，防止误删重要文件！"
	echo "------------------------------------------------"
	ls -l --color=auto "$TRASH_DIR" 2>/dev/null || echo "回收站为空"
	echo "------------------------"
	echo "1. 启用回收站          2. 关闭回收站"
	echo "3. 还原内容            4. 清空回收站"
	echo "------------------------"
	echo "0. 返回上一级"
	echo "------------------------"
	read -e -p "输入你的选择: " choice

	case $choice in
	  1)
		k add trash-cli
		sed -i '/alias rm/d' "$bashrc_profile"
		echo "alias rm='trash-put'" >> "$bashrc_profile"
		source "$bashrc_profile"
		echo "回收站已启用，删除的文件将移至回收站。"
		sleep 2
		;;
	  2)
		k del trash-cli
		sed -i '/alias rm/d' "$bashrc_profile"
		echo "alias rm='rm -i'" >> "$bashrc_profile"
		source "$bashrc_profile"
		echo "回收站已关闭，文件将直接删除。"
		sleep 2
		;;
	  3)
		read -e -p "输入要还原的文件名: " file_to_restore
		if [ -e "$TRASH_DIR/$file_to_restore" ]; then
		  mv "$TRASH_DIR/$file_to_restore" "$HOME/"
		  echo "$file_to_restore 已还原到主目录。"
		else
		  echo "文件不存在。"
		fi
		;;
	  4)
		read -e -p "确认清空回收站？[y/n]: " confirm
		if [[ "$confirm" == "y" ]]; then
		  trash-empty
		  echo "回收站已清空。"
		fi
		;;
	  *)
		break
		;;
	esac
  done
}




linux_ps() {

	clear
	send_stats "系统信息查询"

	ip_address

	cpu_info=$(lscpu | awk -F': +' '/Model name:/ {print $2; exit}')

	cpu_usage_percent=$(awk '{u=$2+$4; t=$2+$4+$5; if (NR==1){u1=u; t1=t;} else printf "%.0f\n", (($2+$4-u1) * 100 / (t-t1))}' \
		<(grep 'cpu ' /proc/stat) <(sleep 1; grep 'cpu ' /proc/stat))

	cpu_cores=$(nproc)

	mem_info=$(free -b | awk 'NR==2{printf "%.2f/%.2f MB (%.2f%%)", $3/1024/1024, $2/1024/1024, $3*100/$2}')

	disk_info=$(df -h | awk '$NF=="/"{printf "%s/%s (%s)", $3, $2, $5}')

	ipinfo=$(curl -s ipinfo.io)
	country=$(echo "$ipinfo" | grep 'country' | awk -F': ' '{print $2}' | tr -d '",')
	city=$(echo "$ipinfo" | grep 'city' | awk -F': ' '{print $2}' | tr -d '",')
	isp_info=$(echo "$ipinfo" | grep 'org' | awk -F': ' '{print $2}' | tr -d '",')


	cpu_arch=$(uname -m)

	hostname=$(uname -n)

	kernel_version=$(uname -r)

	congestion_algorithm=$(sysctl -n net.ipv4.tcp_congestion_control)
	queue_algorithm=$(sysctl -n net.core.default_qdisc)

	# 尝试使用 lsb_release 获取系统信息
	os_info=$(grep PRETTY_NAME /etc/os-release | cut -d '=' -f2 | tr -d '"')

	output_status

	current_time=$(date "+%Y-%m-%d %I:%M %p")


	swap_info=$(free -m | awk 'NR==3{used=$3; total=$2; if (total == 0) {percentage=0} else {percentage=used*100/total}; printf "%dMB/%dMB (%d%%)", used, total, percentage}')

	runtime=$(cat /proc/uptime | awk -F. '{run_days=int($1 / 86400);run_hours=int(($1 % 86400) / 3600);run_minutes=int(($1 % 3600) / 60); if (run_days > 0) printf("%d天 ", run_days); if (run_hours > 0) printf("%d时 ", run_hours); printf("%d分\n", run_minutes)}')

	timezone=$(current_timezone)


	echo ""
	echo -e "系统信息查询"
	echo -e "${gl_kjlan}------------------------"
	echo -e "${gl_kjlan}主机名: ${gl_bai}$hostname"
	echo -e "${gl_kjlan}运营商: ${gl_bai}$isp_info"
	echo -e "${gl_kjlan}------------------------"
	echo -e "${gl_kjlan}系统版本: ${gl_bai}$os_info"
	echo -e "${gl_kjlan}Linux版本: ${gl_bai}$kernel_version"
	echo -e "${gl_kjlan}------------------------"
	echo -e "${gl_kjlan}CPU架构: ${gl_bai}$cpu_arch"
	echo -e "${gl_kjlan}CPU型号: ${gl_bai}$cpu_info"
	echo -e "${gl_kjlan}CPU核心数: ${gl_bai}$cpu_cores"
	echo -e "${gl_kjlan}------------------------"
	echo -e "${gl_kjlan}CPU占用: ${gl_bai}$cpu_usage_percent%"
	echo -e "${gl_kjlan}物理内存: ${gl_bai}$mem_info"
	echo -e "${gl_kjlan}虚拟内存: ${gl_bai}$swap_info"
	echo -e "${gl_kjlan}硬盘占用: ${gl_bai}$disk_info"
	echo -e "${gl_kjlan}------------------------"
	echo -e "${gl_kjlan}$output"
	echo -e "${gl_kjlan}------------------------"
	echo -e "${gl_kjlan}网络拥堵算法: ${gl_bai}$congestion_algorithm $queue_algorithm"
	echo -e "${gl_kjlan}------------------------"
	echo -e "${gl_kjlan}公网IPv4地址: ${gl_bai}$ipv4_address"
	echo -e "${gl_kjlan}公网IPv6地址: ${gl_bai}$ipv6_address"
	echo -e "${gl_kjlan}------------------------"
	echo -e "${gl_kjlan}地理位置: ${gl_bai}$country $city"
	echo -e "${gl_kjlan}系统时区: ${gl_bai}$timezone"
	echo -e "${gl_kjlan}系统时间: ${gl_bai}$current_time"
	echo -e "${gl_kjlan}------------------------"
	echo -e "${gl_kjlan}系统运行时长: ${gl_bai}$runtime"
	echo



}



linux_tools() {

  while true; do
	  clear
	  # send_stats "常用工具"
	  echo -e "▶ 常用工具"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}1.   ${gl_bai}curl 下载工具 ${gl_huang}★${gl_bai}                   ${gl_kjlan}2.   ${gl_bai}wget 下载工具 ${gl_huang}★${gl_bai}"
	  echo -e "${gl_kjlan}3.   ${gl_bai}sudo 超级管理权限工具             ${gl_kjlan}4.   ${gl_bai}socat 通信连接工具"
	  echo -e "${gl_kjlan}5.   ${gl_bai}htop 系统监控工具                 ${gl_kjlan}6.   ${gl_bai}iftop 网络流量监控工具"
	  echo -e "${gl_kjlan}7.   ${gl_bai}unzip ZIP压缩解压工具             ${gl_kjlan}8.   ${gl_bai}tar GZ压缩解压工具"
	  echo -e "${gl_kjlan}9.   ${gl_bai}tmux 多路后台运行工具             ${gl_kjlan}10.  ${gl_bai}ffmpeg 视频编码直播推流工具"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}11.  ${gl_bai}btop 现代化监控工具 ${gl_huang}★${gl_bai}             ${gl_kjlan}12.  ${gl_bai}ranger 文件管理工具"
	  echo -e "${gl_kjlan}13.  ${gl_bai}ncdu 磁盘占用查看工具             ${gl_kjlan}14.  ${gl_bai}fzf 全局搜索工具"
	  echo -e "${gl_kjlan}15.  ${gl_bai}vim 文本编辑器                    ${gl_kjlan}16.  ${gl_bai}nano 文本编辑器 ${gl_huang}★${gl_bai}"
	  echo -e "${gl_kjlan}17.  ${gl_bai}git 版本控制系统"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}21.  ${gl_bai}黑客帝国屏保                      ${gl_kjlan}22.  ${gl_bai}跑火车屏保"
	  echo -e "${gl_kjlan}26.  ${gl_bai}俄罗斯方块小游戏                  ${gl_kjlan}27.  ${gl_bai}贪吃蛇小游戏"
	  echo -e "${gl_kjlan}28.  ${gl_bai}太空入侵者小游戏"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}31.  ${gl_bai}全部安装                          ${gl_kjlan}32.  ${gl_bai}全部安装（不含屏保和游戏）${gl_huang}★${gl_bai}"
	  echo -e "${gl_kjlan}33.  ${gl_bai}全部卸载"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}41.  ${gl_bai}安装指定工具                      ${gl_kjlan}42.  ${gl_bai}卸载指定工具"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}0.   ${gl_bai}返回主菜单"
	  echo -e "${gl_kjlan}------------------------${gl_bai}"
	  read -e -p "请输入你的选择: " sub_choice

	  case $sub_choice in
		  1)
			  clear
			  install curl
			  clear
			  echo "工具已安装，使用方法如下："
			  curl --help
			  send_stats "安装curl"
			  ;;
		  2)
			  clear
			  install wget
			  clear
			  echo "工具已安装，使用方法如下："
			  wget --help
			  send_stats "安装wget"
			  ;;
			3)
			  clear
			  install sudo
			  clear
			  echo "工具已安装，使用方法如下："
			  sudo --help
			  send_stats "安装sudo"
			  ;;
			4)
			  clear
			  install socat
			  clear
			  echo "工具已安装，使用方法如下："
			  socat -h
			  send_stats "安装socat"
			  ;;
			5)
			  clear
			  install htop
			  clear
			  htop
			  send_stats "安装htop"
			  ;;
			6)
			  clear
			  install iftop
			  clear
			  iftop
			  send_stats "安装iftop"
			  ;;
			7)
			  clear
			  install unzip
			  clear
			  echo "工具已安装，使用方法如下："
			  unzip
			  send_stats "安装unzip"
			  ;;
			8)
			  clear
			  install tar
			  clear
			  echo "工具已安装，使用方法如下："
			  tar --help
			  send_stats "安装tar"
			  ;;
			9)
			  clear
			  install tmux
			  clear
			  echo "工具已安装，使用方法如下："
			  tmux --help
			  send_stats "安装tmux"
			  ;;
			10)
			  clear
			  install ffmpeg
			  clear
			  echo "工具已安装，使用方法如下："
			  ffmpeg --help
			  send_stats "安装ffmpeg"
			  ;;

			11)
			  clear
			  install btop
			  clear
			  btop
			  send_stats "安装btop"
			  ;;
			12)
			  clear
			  install ranger
			  cd /
			  clear
			  ranger
			  cd ~
			  send_stats "安装ranger"
			  ;;
			13)
			  clear
			  install ncdu
			  cd /
			  clear
			  ncdu
			  cd ~
			  send_stats "安装ncdu"
			  ;;
			14)
			  clear
			  install fzf
			  cd /
			  clear
			  fzf
			  cd ~
			  send_stats "安装fzf"
			  ;;
			15)
			  clear
			  install vim
			  cd /
			  clear
			  vim -h
			  cd ~
			  send_stats "安装vim"
			  ;;
			16)
			  clear
			  install nano
			  cd /
			  clear
			  nano -h
			  cd ~
			  send_stats "安装nano"
			  ;;


			17)
			  clear
			  install git
			  cd /
			  clear
			  git --help
			  cd ~
			  send_stats "安装git"
			  ;;

			21)
			  clear
			  install cmatrix
			  clear
			  cmatrix
			  send_stats "安装cmatrix"
			  ;;
			22)
			  clear
			  install sl
			  clear
			  sl
			  send_stats "安装sl"
			  ;;
			26)
			  clear
			  install bastet
			  clear
			  bastet
			  send_stats "安装bastet"
			  ;;
			27)
			  clear
			  install nsnake
			  clear
			  nsnake
			  send_stats "安装nsnake"
			  ;;
			28)
			  clear
			  install ninvaders
			  clear
			  ninvaders
			  send_stats "安装ninvaders"
			  ;;

		  31)
			  clear
			  send_stats "全部安装"
			  install curl wget sudo socat htop iftop unzip tar tmux ffmpeg btop ranger ncdu fzf cmatrix sl bastet nsnake ninvaders vim nano git
			  ;;

		  32)
			  clear
			  send_stats "全部安装（不含游戏和屏保）"
			  install curl wget sudo socat htop iftop unzip tar tmux ffmpeg btop ranger ncdu fzf vim nano git
			  ;;


		  33)
			  clear
			  send_stats "全部卸载"
			  remove htop iftop unzip tmux ffmpeg btop ranger ncdu fzf cmatrix sl bastet nsnake ninvaders vim nano git
			  ;;

		  41)
			  clear
			  read -e -p "请输入安装的工具名（wget curl sudo htop）: " installname
			  install $installname
			  send_stats "安装指定软件"
			  ;;
		  42)
			  clear
			  read -e -p "请输入卸载的工具名（htop ufw tmux cmatrix）: " removename
			  remove $removename
			  send_stats "卸载指定软件"
			  ;;

		  0)
			  kejilion

			  ;;

		  *)
			  echo "无效的输入!"
			  ;;
	  esac
	  break_end
  done




}


linux_bbr() {
	clear
	send_stats "bbr管理"
	if [ -f "/etc/alpine-release" ]; then
		while true; do
			  clear
			  congestion_algorithm=$(sysctl -n net.ipv4.tcp_congestion_control)
			  queue_algorithm=$(sysctl -n net.core.default_qdisc)
			  echo "当前TCP阻塞算法: $congestion_algorithm $queue_algorithm"

			  echo ""
			  echo "BBR管理"
			  echo "------------------------"
			  echo "1. 开启BBRv3              2. 关闭BBRv3（会重启）"
			  echo "------------------------"
			  echo "0. 返回上一级选单"
			  echo "------------------------"
			  read -e -p "请输入你的选择: " sub_choice

			  case $sub_choice in
				  1)
					bbr_on
					send_stats "alpine开启bbr3"
					  ;;
				  2)
					sed -i '/net.ipv4.tcp_congestion_control=bbr/d' /etc/sysctl.conf
					sysctl -p
					server_reboot
					  ;;
				  0)
					  break  # 跳出循环，退出菜单
					  ;;

				  *)
					  break  # 跳出循环，退出菜单
					  ;;

			  esac
		done
	else
		install wget
		wget --no-check-certificate -O tcpx.sh ${gh_proxy}https://raw.githubusercontent.com/ylx2016/Linux-NetSpeed/master/tcpx.sh
		chmod +x tcpx.sh
		./tcpx.sh
	fi


}





linux_docker() {

	while true; do
	  clear
	  # send_stats "docker管理"
	  echo -e "▶ Docker管理"
	  echo -e "${gl_kjlan}------------------------"
	  if ! command -v docker >/dev/null 2>&1; then
		echo -e "${gl_hong}Docker未安装${gl_bai}"
	  elif ! docker info >/dev/null 2>&1; then
		echo -e "${gl_huang}Docker已安装但未运行${gl_bai}"
	  else
		local docker_container_count docker_image_count docker_network_count docker_volume_count
		docker_container_count="$(docker ps -a -q 2>/dev/null | wc -l | tr -d ' ')"
		docker_image_count="$(docker images -q 2>/dev/null | sort -u | wc -l | tr -d ' ')"
		docker_network_count="$(docker network ls -q 2>/dev/null | wc -l | tr -d ' ')"
		docker_volume_count="$(docker volume ls -q 2>/dev/null | wc -l | tr -d ' ')"
		echo -e "${gl_lv}Docker已安装${gl_bai}  容器：${gl_lv}${docker_container_count:-0}${gl_bai}  镜像：${gl_lv}${docker_image_count:-0}${gl_bai}  网络：${gl_lv}${docker_network_count:-0}${gl_bai}  卷：${gl_lv}${docker_volume_count:-0}${gl_bai}"
	  fi
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}1.   ${gl_bai}安装更新Docker环境 ${gl_huang}★${gl_bai}"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}2.   ${gl_bai}查看Docker全局状态 ${gl_huang}★${gl_bai}"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}3.   ${gl_bai}Docker容器管理 ▶ ${gl_huang}★${gl_bai}"
	  echo -e "${gl_kjlan}4.   ${gl_bai}Docker镜像管理 ▶"
	  echo -e "${gl_kjlan}5.   ${gl_bai}Docker网络管理 ▶"
	  echo -e "${gl_kjlan}6.   ${gl_bai}Docker卷管理 ▶"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}7.   ${gl_bai}清理无用的docker容器和镜像网络数据卷"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}8.   ${gl_bai}更换Docker源"
	  echo -e "${gl_kjlan}9.   ${gl_bai}编辑daemon.json文件"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}11.  ${gl_bai}开启Docker-ipv6访问"
	  echo -e "${gl_kjlan}12.  ${gl_bai}关闭Docker-ipv6访问"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}20.  ${gl_bai}卸载Docker环境"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}0.   ${gl_bai}返回主菜单"
	  echo -e "${gl_kjlan}------------------------${gl_bai}"
	  read -e -p "请输入你的选择: " sub_choice

	  case $sub_choice in
		  1)
			clear
			send_stats "安装docker环境"
			install_add_docker

			  ;;
		  2)
			  clear
			  send_stats "docker全局状态"
			  echo "Docker版本"
			  docker -v
			  docker compose version

			  echo ""
			  echo "Docker镜像列表"
			  docker image ls
			  echo ""
			  echo "Docker容器列表"
			  docker ps -a
			  echo ""
			  echo "Docker卷列表"
			  docker volume ls
			  echo ""
			  echo "Docker网络列表"
			  docker network ls
			  echo ""

			  ;;
		  3)
			  docker_ps
			  ;;
		  4)
			  docker_image
			  ;;

		  5)
			  while true; do
				  clear
				  send_stats "Docker网络管理"
				  echo "Docker网络列表"
				  echo "------------------------------------------------------------"
				  docker network ls
				  echo ""

				  echo "------------------------------------------------------------"
				  container_ids=$(docker ps -q)
				  printf "%-25s %-25s %-25s\n" "容器名称" "网络名称" "IP地址"

				  for container_id in $container_ids; do
					  container_info=$(docker inspect --format '{{ .Name }}{{ range $network, $config := .NetworkSettings.Networks }} {{ $network }} {{ $config.IPAddress }}{{ end }}' "$container_id")

					  container_name=$(echo "$container_info" | awk '{print $1}' | sed 's#^/##')
					  network_info=$(echo "$container_info" | cut -d' ' -f2-)

					  while IFS= read -r line; do
						  network_name=$(echo "$line" | awk '{print $1}')
						  ip_address=$(echo "$line" | awk '{print $2}')
						  case "$network_name" in
							  host) ip_address="宿主机网络" ;;
							  none) ip_address="无网络" ;;
						  esac
						  if [ -z "$ip_address" ] || [ "$ip_address" = "<no" ] || [ "$ip_address" = "<no value>" ] || [ "$ip_address" = "invalid" ]; then
							  ip_address="-"
						  fi

						  printf "%-20s %-20s %-15s\n" "$container_name" "$network_name" "$ip_address"
					  done <<< "$network_info"
				  done

				  echo ""
				  echo "网络操作"
				  echo "------------------------"
				  echo "1. 创建网络"
				  echo "2. 加入网络"
				  echo "3. 退出网络"
				  echo "4. 删除网络"
				  echo "------------------------"
				  echo "0. 返回上一级选单"
				  echo "------------------------"
				  read -e -p "请输入你的选择: " sub_choice

				  case $sub_choice in
					  1)
						  send_stats "创建网络"
						  read -e -p "设置新网络名: " dockernetwork
						  docker network create $dockernetwork
						  ;;
					  2)
						  send_stats "加入网络"
						  read -e -p "加入网络名: " dockernetwork
						  read -e -p "那些容器加入该网络（多个容器名请用空格分隔）: " dockernames

						  for dockername in $dockernames; do
							  docker network connect $dockernetwork $dockername
						  done
						  ;;
					  3)
						  send_stats "加入网络"
						  read -e -p "退出网络名: " dockernetwork
						  read -e -p "那些容器退出该网络（多个容器名请用空格分隔）: " dockernames

						  for dockername in $dockernames; do
							  docker network disconnect $dockernetwork $dockername
						  done

						  ;;

					  4)
						  send_stats "删除网络"
						  read -e -p "请输入要删除的网络名: " dockernetwork
						  docker network rm $dockernetwork
						  ;;
					  0)
						  break  # 跳出循环，退出菜单
						  ;;

					  *)
						  break  # 跳出循环，退出菜单
						  ;;
				  esac
			  done
			  ;;

		  6)
			  while true; do
				  clear
				  send_stats "Docker卷管理"
				  echo "Docker卷列表"
				  docker volume ls
				  echo ""
				  echo "卷操作"
				  echo "------------------------"
				  echo "1. 创建新卷"
				  echo "2. 删除指定卷"
				  echo "3. 删除所有卷"
				  echo "------------------------"
				  echo "0. 返回上一级选单"
				  echo "------------------------"
				  read -e -p "请输入你的选择: " sub_choice

				  case $sub_choice in
					  1)
						  send_stats "新建卷"
						  read -e -p "设置新卷名: " dockerjuan
						  docker volume create $dockerjuan

						  ;;
					  2)
						  read -e -p "输入删除卷名（多个卷名请用空格分隔）: " dockerjuans

						  for dockerjuan in $dockerjuans; do
							  docker volume rm $dockerjuan
						  done

						  ;;

					   3)
						  send_stats "删除所有卷"
						  read -e -p "$(echo -e "${gl_hong}注意: ${gl_bai}确定删除所有未使用的卷吗？(Y/N): ")" choice
						  case "$choice" in
							[Yy])
							  docker volume prune -f
							  ;;
							[Nn])
							  ;;
							*)
							  echo "无效的选择，请输入 Y 或 N。"
							  ;;
						  esac
						  ;;
					  0)
						  break  # 跳出循环，退出菜单
						  ;;

					  *)
						  break  # 跳出循环，退出菜单
						  ;;
				  esac
			  done
			  ;;
		  7)
			  clear
			  send_stats "Docker清理"
			  read -e -p "$(echo -e "${gl_huang}提示: ${gl_bai}将清理无用的镜像容器网络，包括停止的容器，确定清理吗？(Y/N): ")" choice
			  case "$choice" in
				[Yy])
				  docker system prune -af --volumes
				  ;;
				[Nn])
				  ;;
				*)
				  echo "无效的选择，请输入 Y 或 N。"
				  ;;
			  esac
			  ;;
		  8)
			  clear
			  send_stats "Docker源"
			  bash <(curl -sSL https://linuxmirrors.cn/docker.sh)
			  ;;

		  9)
			  clear
			  install nano
			  mkdir -p /etc/docker && nano /etc/docker/daemon.json
			  restart docker
			  ;;

		  11)
			  clear
			  send_stats "Docker v6 开"
			  docker_ipv6_on
			  ;;

		  12)
			  clear
			  send_stats "Docker v6 关"
			  docker_ipv6_off
			  ;;

		  20)
			  clear
			  send_stats "Docker卸载"
			  read -e -p "$(echo -e "${gl_hong}注意: ${gl_bai}确定卸载docker环境吗？(Y/N): ")" choice
			  case "$choice" in
				[Yy])
				  containers=$(docker ps -a -q 2>/dev/null)
				  images=$(docker images -q 2>/dev/null)
				  [ -n "$containers" ] && docker rm -f $containers
				  [ -n "$images" ] && docker rmi -f $images
				  docker network prune -f
				  remove docker docker-compose docker-ce docker-ce-cli containerd.io

				  ;;
				[Nn])
				  ;;
				*)
				  echo "无效的选择，请输入 Y 或 N。"
				  ;;
			  esac
			  ;;

		  0)
			  kejilion
			  ;;
		  *)
			  echo "无效的输入!"
			  ;;
	  esac
	  break_end


	done


}



linux_test() {

	while true; do
	  clear
	  # send_stats "测试脚本合集"
	  echo -e "▶ 测试脚本合集"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}IP及解锁状态检测"
	  echo -e "${gl_kjlan}1.   ${gl_bai}ChatGPT 解锁状态检测"
	  echo -e "${gl_kjlan}2.   ${gl_bai}Region 流媒体解锁测试"
	  echo -e "${gl_kjlan}3.   ${gl_bai}yeahwu 流媒体解锁检测"
	  echo -e "${gl_kjlan}4.   ${gl_bai}xykt IP质量体检脚本 ${gl_huang}★${gl_bai}"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}网络线路测速"
	  echo -e "${gl_kjlan}11.  ${gl_bai}besttrace 三网回程延迟路由测试"
	  echo -e "${gl_kjlan}12.  ${gl_bai}mtr_trace 三网回程线路测试"
	  echo -e "${gl_kjlan}13.  ${gl_bai}Superspeed 三网测速"
	  echo -e "${gl_kjlan}14.  ${gl_bai}nxtrace 快速回程测试脚本"
	  echo -e "${gl_kjlan}15.  ${gl_bai}nxtrace 指定IP回程测试脚本"
	  echo -e "${gl_kjlan}16.  ${gl_bai}ludashi2020 三网线路测试"
	  echo -e "${gl_kjlan}17.  ${gl_bai}i-abc 多功能测速脚本"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}硬件性能测试"
	  echo -e "${gl_kjlan}21.  ${gl_bai}yabs 性能测试"
	  echo -e "${gl_kjlan}22.  ${gl_bai}icu/gb5 CPU性能测试脚本"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}综合性测试"
	  echo -e "${gl_kjlan}31.  ${gl_bai}bench 性能测试"
	  echo -e "${gl_kjlan}32.  ${gl_bai}spiritysdx 融合怪测评 ${gl_huang}★${gl_bai}"
	  echo -e "${gl_kjlan}33.  ${gl_bai}NodeSeek论坛脚本测试 ${gl_huang}★${gl_bai}"
	  echo -e "${gl_kjlan}99.  ${gl_bai}原始脚本IP质量体检脚本https://github.com/xykt/IPQuality ${gl_huang}★${gl_bai}"
	  echo -e "${gl_kjlan}999.  ${gl_bai}IP质量体检脚本https://github.com/zaixiangjian/IPQuality/blob/main/ip.sh ${gl_huang}★${gl_bai}"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}0.   ${gl_bai}返回主菜单"
	  echo -e "${gl_kjlan}------------------------${gl_bai}"
	  read -e -p "请输入你的选择: " sub_choice

	  case $sub_choice in
		  1)
			  clear
			  send_stats "ChatGPT解锁状态检测"
			  bash <(curl -Ls https://cdn.jsdelivr.net/gh/missuo/OpenAI-Checker/openai.sh)
			  ;;
		  2)
			  clear
			  send_stats "Region流媒体解锁测试"
			  bash <(curl -L -s check.unlock.media)
			  ;;
		  3)
			  clear
			  send_stats "yeahwu流媒体解锁检测"
			  install wget
			  wget -qO- ${gh_proxy}https://github.com/yeahwu/check/raw/main/check.sh | bash
			  ;;
		  4)
			  clear
			  send_stats "xykt_IP质量体检脚本"
			  bash <(curl -Ls IP.Check.Place)
			  ;;
		  11)
			  clear
			  send_stats "besttrace三网回程延迟路由测试"
			  install wget
			  wget -qO- git.io/besttrace | bash
			  ;;
		  12)
			  clear
			  send_stats "mtr_trace三网回程线路测试"
			  curl ${gh_proxy}https://raw.githubusercontent.com/zhucaidan/mtr_trace/main/mtr_trace.sh | bash
			  ;;
		  13)
			  clear
			  send_stats "Superspeed三网测速"
			  bash <(curl -Lso- https://git.io/superspeed_uxh)
			  ;;
		  14)
			  clear
			  send_stats "nxtrace快速回程测试脚本"
			  curl nxtrace.org/nt |bash
			  nexttrace --fast-trace --tcp
			  ;;
		  15)
			  clear
			  send_stats "nxtrace指定IP回程测试脚本"
			  echo "可参考的IP列表"
			  echo "------------------------"
			  echo "北京电信: 219.141.136.12"
			  echo "北京联通: 202.106.50.1"
			  echo "北京移动: 221.179.155.161"
			  echo "上海电信: 202.96.209.133"
			  echo "上海联通: 210.22.97.1"
			  echo "上海移动: 211.136.112.200"
			  echo "广州电信: 58.60.188.222"
			  echo "广州联通: 210.21.196.6"
			  echo "广州移动: 120.196.165.24"
			  echo "成都电信: 61.139.2.69"
			  echo "成都联通: 119.6.6.6"
			  echo "成都移动: 211.137.96.205"
			  echo "湖南电信: 36.111.200.100"
			  echo "湖南联通: 42.48.16.100"
			  echo "湖南移动: 39.134.254.6"
			  echo "------------------------"

			  read -e -p "输入一个指定IP: " testip
			  curl nxtrace.org/nt |bash
			  nexttrace $testip
			  ;;

		  16)
			  clear
			  send_stats "ludashi2020三网线路测试"
			  curl ${gh_proxy}https://raw.githubusercontent.com/ludashi2020/backtrace/main/install.sh -sSf | sh
			  ;;

		  17)
			  clear
			  send_stats "i-abc多功能测速脚本"
			  bash <(curl -sL ${gh_proxy}https://raw.githubusercontent.com/i-abc/Speedtest/main/speedtest.sh)
			  ;;


		  21)
			  clear
			  send_stats "yabs性能测试"
			  check_swap
			  curl -sL yabs.sh | bash -s -- -i -5
			  ;;
		  22)
			  clear
			  send_stats "icu/gb5 CPU性能测试脚本"
			  check_swap
			  bash <(curl -sL bash.icu/gb5)
			  ;;

		  31)
			  clear
			  send_stats "bench性能测试"
			  curl -Lso- bench.sh | bash
			  ;;
		  32)
			  send_stats "spiritysdx融合怪测评"
			  clear
			  curl -L https://gitlab.com/spiritysdx/za/-/raw/main/ecs.sh -o ecs.sh && chmod +x ecs.sh && bash ecs.sh
			  ;;
		  33)
			  send_stats "NodeSeek论坛脚本检测"
			  clear
			  bash <(curl -sL https://run.NodeQuality.com)
			  ;;
		  99)
			  send_stats "IP质量体检脚本https://github.com/xykt/IPQuality"
			  clear
			  bash <(curl -Ls https://Check.Place) -I
			  ;;

		  999)
			  send_stats "IP质量体检脚本https://github.com/zaixiangjian/IPQuality"
			  clear
			  bash <(curl -sS https://raw.githubusercontent.com/zaixiangjian/IPQuality/main/ip.sh) 
			  ;;

		  0)
			  kejilion

			  ;;
		  *)
			  echo "无效的输入!"
			  ;;
	  esac
	  break_end

	done


}


linux_Oracle() {


	 while true; do
	  clear
	  send_stats "甲骨文云脚本合集"
	  echo -e "▶ 甲骨文云脚本合集"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}1.   ${gl_bai}安装闲置机器活跃脚本"
	  echo -e "${gl_kjlan}2.   ${gl_bai}卸载闲置机器活跃脚本"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}3.   ${gl_bai}DD重装系统脚本"
	  echo -e "${gl_kjlan}4.   ${gl_bai}R探长开机脚本"
	  echo -e "${gl_kjlan}5.   ${gl_bai}开启ROOT密码登录模式"
	  echo -e "${gl_kjlan}6.   ${gl_bai}IPV6恢复工具"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}0.   ${gl_bai}返回主菜单"
	  echo -e "${gl_kjlan}------------------------${gl_bai}"
	  read -e -p "请输入你的选择: " sub_choice

	  case $sub_choice in
		  1)
			  clear
			  echo "活跃脚本: CPU占用10-20% 内存占用20% "
			  read -e -p "确定安装吗？(Y/N): " choice
			  case "$choice" in
				[Yy])

				  install_docker

				  # 设置默认值
				  DEFAULT_CPU_CORE=1
				  DEFAULT_CPU_UTIL="10-20"
				  DEFAULT_MEM_UTIL=20
				  DEFAULT_SPEEDTEST_INTERVAL=120

				  # 提示用户输入CPU核心数和占用百分比，如果回车则使用默认值
				  read -e -p "请输入CPU核心数 [默认: $DEFAULT_CPU_CORE]: " cpu_core
				  cpu_core=${cpu_core:-$DEFAULT_CPU_CORE}

				  read -e -p "请输入CPU占用百分比范围（例如10-20） [默认: $DEFAULT_CPU_UTIL]: " cpu_util
				  cpu_util=${cpu_util:-$DEFAULT_CPU_UTIL}

				  read -e -p "请输入内存占用百分比 [默认: $DEFAULT_MEM_UTIL]: " mem_util
				  mem_util=${mem_util:-$DEFAULT_MEM_UTIL}

				  read -e -p "请输入Speedtest间隔时间（秒） [默认: $DEFAULT_SPEEDTEST_INTERVAL]: " speedtest_interval
				  speedtest_interval=${speedtest_interval:-$DEFAULT_SPEEDTEST_INTERVAL}

				  # 运行Docker容器
				  docker run -itd --name=lookbusy --restart=always \
					  -e TZ=Asia/Shanghai \
					  -e CPU_UTIL="$cpu_util" \
					  -e CPU_CORE="$cpu_core" \
					  -e MEM_UTIL="$mem_util" \
					  -e SPEEDTEST_INTERVAL="$speedtest_interval" \
					  fogforest/lookbusy
				  send_stats "甲骨文云安装活跃脚本"

				  ;;
				[Nn])

				  ;;
				*)
				  echo "无效的选择，请输入 Y 或 N。"
				  ;;
			  esac
			  ;;
		  2)
			  clear
			  docker rm -f lookbusy
			  docker rmi fogforest/lookbusy
			  send_stats "甲骨文云卸载活跃脚本"
			  ;;

		  3)
		  clear
		  echo "重装系统"
		  echo "--------------------------------"
    		  echo "原地址"
    		  echo "			  bash <(wget --no-check-certificate -qO- "${gh_proxy}https://raw.githubusercontent.com/MoeClub/Note/master/InstallNET.sh") $xitong -v 64 -p $vpspasswd -port 22"
    		  echo "--------------------------------"
		  echo -e "${gl_hong}注意: ${gl_bai}重装有风险失联，不放心者慎用。重装预计花费15分钟，请提前备份数据。"
		  read -e -p "确定继续吗？(Y/N): " choice

		  case "$choice" in
			[Yy])
			  while true; do
				read -e -p "请选择要重装的系统:  1. Debian12 | 2. Ubuntu20.04 : " sys_choice

				case "$sys_choice" in
				  1)
					xitong="-d 12"
					break  # 结束循环
					;;
				  2)
					xitong="-u 20.04"
					break  # 结束循环
					;;
				  *)
					echo "无效的选择，请重新输入。"
					;;
				esac
			  done

			  read -e -p "请输入你重装后的密码: " vpspasswd
			  install wget
			  bash <(wget --no-check-certificate -qO- "${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/Note/master/InstallNET.sh") $xitong -v 64 -p $vpspasswd -port 22
			  send_stats "甲骨文云重装系统脚本"
			  ;;
			[Nn])
			  echo "已取消"
			  ;;
			*)
			  echo "无效的选择，请输入 Y 或 N。"
			  ;;
		  esac
			  ;;

		  4)
			  clear
			  echo "该功能处于开发阶段，敬请期待！"
			  ;;
		  5)
			  clear
			  add_sshpasswd

			  ;;
		  6)
			  clear
			  bash <(curl -L -s jhb.ovh/jb/v6.sh)
			  echo "该功能由jhb大神提供，感谢他！"
			  send_stats "ipv6修复"
			  ;;
		  0)
			  kejilion

			  ;;
		  *)
			  echo "无效的输入!"
			  ;;
	  esac
	  break_end

	done



}






ldnmp_cf_shield_setup() (
  umask 077
  local zone token target="$HOME/CF-Under-Attack.sh" tmp jobs entry
  echo 'Cloudflare 控制台 → 我的个人资料 → API 令牌 → 创建自定义令牌。'
  echo '权限：区域（Zone）→ 区域设置（Zone Settings）→ 编辑（Edit）。'
  echo '区域资源：包含 → 特定区域 → 只选需要开盾的站点。'
  echo '到该站点的「概述」页面复制区域 ID（Zone ID）。'
  echo '即使令牌授权多个区域，本任务也只操作下面填写的一个区域。'
  IFS= read -r -s -p '输入 Cloudflare API Token（回车取消）: ' token || return 1
  printf '\n'
  [ -n "$token" ] || return 0
  IFS= read -r -p '输入区域 ID（Zone ID，回车取消）: ' zone || return 1
  [ -n "$zone" ] || return 0
  if ! [[ "$zone" =~ ^[[:xdigit:]]{32}$ && "$token" =~ ^[A-Za-z0-9_-]+$ ]]; then
    echo 'Token 或区域 ID 格式不正确。' >&2
    return 1
  fi
  command -v jq >/dev/null 2>&1 || install jq
  command -v jq >/dev/null 2>&1 && command -v curl >/dev/null 2>&1 || return 1
  check_crontab_installed
  command -v crontab >/dev/null 2>&1 || return 1
  tmp=$(mktemp -- "$HOME/.CF-Under-Attack.XXXXXX") || return 1
  trap 'rm -f -- "$tmp"' EXIT
  {
    printf '#!/bin/bash\nset -euo pipefail\nZONE_ID=%q\nCF_TOKEN=%q\n' "$zone" "$token"
    cat <<'CF_SHIELD_RUNNER'
CF_API="https://api.cloudflare.com/client/v4/zones/$ZONE_ID/settings/security_level"
cf_request() {
  printf 'Authorization: Bearer %s\n' "$CF_TOKEN" |
    curl --fail --silent --show-error --max-time 15 -H @- "$@" "$CF_API"
}
read -r current_load _ </proc/loadavg
response=$(cf_request) || { echo '读取 Cloudflare 安全级别失败。' >&2; exit 1; }
status=$(jq -er 'select(.success == true) | .result.value | strings | select(length > 0)' <<<"$response") || exit 1
if awk -v load="$current_load" 'BEGIN { exit !(load > 5.0) }'; then
  [ "$status" != under_attack ] || exit 0
  desired=under_attack
elif [ "$status" = under_attack ]; then
  desired=high
else
  exit 0
fi
response=$(cf_request -X PATCH -H 'Content-Type: application/json' --data "{\"value\":\"$desired\"}") || {
  echo '更新 Cloudflare 安全级别失败。' >&2
  exit 1
}
jq -e --arg desired "$desired" '.success == true and .result.value == $desired' <<<"$response" >/dev/null || exit 1
printf 'Cloudflare 安全级别已更新：%s\n' "$desired"
CF_SHIELD_RUNNER
  } > "$tmp" || return 1
  bash -n < "$tmp" && chmod 700 "$tmp" || return 1
  if ! jobs=$(LC_ALL=C crontab -l 2>&1); then
    if [[ "$jobs" == 'no crontab for '* ]]; then
      jobs=''
    else
      echo '无法读取现有定时任务，未替换开盾脚本。' >&2
      return 1
    fi
  fi
  entry='*/5 * * * * ~/CF-Under-Attack.sh'
  if ! grep -Fxq -- "$entry" <<< "$jobs"; then
    { [ -z "$jobs" ] || printf '%s\n' "$jobs"; printf '%s\n' "$entry"; } | crontab - || return 1
  fi
  mv -fT -- "$tmp" "$target" || return 1
  LC_ALL=C crontab -l | grep -Fxq -- "$entry" && [ -x "$target" ] || return 1
  echo '已保存此区域的自动开盾任务（每 5 分钟检查一次）。尚未验证 API Token 权限。'
)

linux_ldnmp() {
  local renewal_notice= PHP_Version
  if [ "${1:-}" = check-renewal ]; then
    renewal_notice=$(ldnmp_cert_renewal_on_entry 2>&1) || :
    local log_rotation_notice
    if ! log_rotation_notice=$(ldnmp_restore_nginx_log_rotation_on_entry 2>&1); then
      renewal_notice="${renewal_notice:+$renewal_notice$'\n'}Nginx 日志轮转脚本补回失败。${log_rotation_notice:+$'\n'$log_rotation_notice}"
    fi
  fi
  while true; do
	clear
	echo -e "${gl_huang}▶ LDNMP建站"
	if [ -n "$renewal_notice" ]; then
		printf '%s\n' "$renewal_notice"
		renewal_notice=
	fi
	echo -e "${gl_huang}------------------------"
	ldnmp_site_count="$(find /home/web/conf.d -maxdepth 1 -type f -name '*.conf' ! -name 'default.conf' 2>/dev/null | wc -l | tr -d ' ')"
	ldnmp_db_count="0"
	if docker inspect mysql >/dev/null 2>&1 && [ -f /home/web/docker-compose.yml ]; then
		dbrootpasswd="$(grep -oP 'MYSQL_ROOT_PASSWORD:\s*\K.*' /home/web/docker-compose.yml 2>/dev/null | tr -d '[:space:]')"
		if [ -n "$dbrootpasswd" ]; then
			ldnmp_db_count="$(docker exec mysql mysql -u root -p"$dbrootpasswd" -N -e "SHOW DATABASES;" 2>/dev/null | grep -Ev '^(information_schema|mysql|performance_schema|sys)$' | wc -l | tr -d ' ')"
		fi
	fi

	if docker inspect php >/dev/null 2>&1 || docker inspect mysql >/dev/null 2>&1 || docker inspect redis >/dev/null 2>&1; then
		echo -e "${gl_lv}环境已安装${gl_bai}  站点：${gl_lv}${ldnmp_site_count:-0}${gl_bai}  数据库：${gl_lv}${ldnmp_db_count:-0}${gl_bai}"
	elif docker inspect nginx >/dev/null 2>&1; then
		echo -e "${gl_kjlan}仅安装nginx${gl_bai}  站点：${gl_lv}${ldnmp_site_count:-0}${gl_bai}  数据库：${gl_lv}${ldnmp_db_count:-0}${gl_bai}"
	else
		echo -e "${gl_hong}环境未安装${gl_bai}  站点：${gl_lv}0${gl_bai}  数据库：${gl_lv}0${gl_bai}"
	fi
	echo -e "${gl_huang}------------------------"
	echo -e "${gl_huang}1.   ${gl_bai}安装LDNMP环境 ${gl_huang}★${gl_bai}"
	echo -e "${gl_huang}2.   ${gl_bai}安装WordPress ${gl_huang}★${gl_bai}"
	echo -e "${gl_huang}3.   ${gl_bai}安装Discuz论坛"
	echo -e "${gl_huang}4.   ${gl_bai}安装可道云桌面"
	echo -e "${gl_huang}------------------------"
	echo -e "${gl_huang}21.  ${gl_bai}仅安装nginx ${gl_huang}★${gl_bai}"
	echo -e "${gl_huang}22.  ${gl_bai}站点重定向"
	echo -e "${gl_huang}23.  ${gl_bai}站点反向代理-IP+端口 ${gl_huang}★${gl_bai}"
	echo -e "${gl_huang}24.  ${gl_bai}站点反向代理-域名（不验证证书）"
	echo -e "${gl_huang}25.  ${gl_bai}自定义静态站点"
	echo -e "${gl_huang}26.  ${gl_bai}自定义 PHP 站点"
	echo -e "${gl_huang}27.  ${gl_bai}安装Halo博客网站"
	echo -e "${gl_huang}28.  ${gl_bai}添加TLS Skip Verify 反向代理"
	echo -e "${gl_huang}29.  ${gl_bai}添加 HTTPS 域名反代（验证证书）"
	echo -e "${gl_huang}------------------------"
	echo -e "${gl_huang}31.  ${gl_bai}站点数据管理 ${gl_huang}★${gl_bai}"
	echo -e "${gl_huang}32.  ${gl_bai}备份全站数据"
	echo -e "${gl_huang}33.  ${gl_bai}定时远程备份"
	echo -e "${gl_huang}34.  ${gl_bai}还原全站数据"
	echo -e "${gl_huang}------------------------"
	echo -e "${gl_huang}35.  ${gl_bai}站点防御程序"
	echo -e "${gl_huang}------------------------"
	echo -e "${gl_huang}36.  ${gl_bai}优化LDNMP环境"
	printf '%b更新LDNMP环境%s\n' "${gl_huang}37.  ${gl_bai}" "$(ldnmp_auto_upgrade_status_label)"
	echo -e "${gl_huang}38.  ${gl_bai}卸载LDNMP环境"
	echo -e "${gl_huang}------------------------"
	echo -e "${gl_huang}0.   ${gl_bai}返回主菜单"
	echo -e "${gl_huang}------------------------${gl_bai}"
	read -e -p "请输入你的选择: " sub_choice || break


	case $sub_choice in
	  1)
	  send_stats "安装LDNMP环境"
	  root_use
	  ldnmp_install_entry socket || { echo 'LDNMP 安装未完成。'; break_end; continue; }

		;;
	  2)
	  clear
	  # wordpress
	  webname="WordPress"
	  send_stats "安装$webname"

	  ldnmp_install_status || { break_end; continue; }
	  add_yuming || { break_end; continue; }
	  install_ssltls || { echo '证书签发或部署未完成，未继续建站。' >&2; break; }
	  add_db || { echo '创建或授权站点数据库失败，未继续建站。' >&2; break_end; continue; }

	  wget -O /home/web/conf.d/$yuming.conf ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/nginx/main/wordpress.com.conf
	  sed -i "s/yuming.com/$yuming/g" /home/web/conf.d/$yuming.conf

	  cd /home/web/html
	  mkdir $yuming
	  cd $yuming
	  wget -O latest.zip https://cn.wordpress.org/latest-zh_CN.zip
	  unzip latest.zip
	  rm latest.zip

	  echo "define('FS_METHOD', 'direct'); define('WP_REDIS_HOST', 'redis'); define('WP_REDIS_PORT', '6379');" >> /home/web/html/$yuming/wordpress/wp-config-sample.php

	  ldnmp_activate_php_site "$yuming" || { echo '新站点未上线。' >&2; break_end; continue; }

	  ldnmp_web_on
	  echo "数据库名: $dbname"
	  echo "用户名: $dbuse"
	  echo "密码: $dbusepasswd"
	  echo "数据库地址: mysql"
	  echo "表前缀: wp_"

		;;

	  3)
	  clear
	  # Discuz论坛
	  webname="Discuz论坛"
	  send_stats "安装$webname"
	  ldnmp_install_status || { break_end; continue; }
	  add_yuming || { break_end; continue; }
	  install_ssltls || { echo '证书签发或部署未完成，未继续建站。' >&2; break; }
	  add_db || { echo '创建或授权站点数据库失败，未继续建站。' >&2; break_end; continue; }

	  ldnmp_install_latest_site_package discuz "/home/web/html/$yuming" || { echo 'Discuz 最新正式版安装包准备失败，未上线。' >&2; break_end; continue; }
	  wget -O "/home/web/conf.d/$yuming.conf" "${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/nginx/main/discuz.com.conf" &&
	    sed -i "s/yuming.com/$yuming/g" "/home/web/conf.d/$yuming.conf" || { break_end; continue; }

	  ldnmp_activate_php_site "$yuming" || { echo '新站点未上线。' >&2; break_end; continue; }


	  ldnmp_web_on
	  echo "数据库地址: mysql"
	  echo "数据库名: $dbname"
	  echo "用户名: $dbuse"
	  echo "密码: $dbusepasswd"
	  echo "表前缀: discuz_"


		;;

	  4)
	  clear
	  # 可道云桌面
	  webname="可道云桌面"
	  send_stats "安装$webname"
	  ldnmp_install_status || { break_end; continue; }
	  add_yuming || { break_end; continue; }
	  install_ssltls || { echo '证书签发或部署未完成，未继续建站。' >&2; break; }
	  add_db || { echo '创建或授权站点数据库失败，未继续建站。' >&2; break_end; continue; }

	  ldnmp_install_latest_site_package kodbox "/home/web/html/$yuming" || { echo '可道云最新正式版安装包准备失败，未上线。' >&2; break_end; continue; }
	  wget -O "/home/web/conf.d/$yuming.conf" "${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/nginx/main/kdy.com.conf" &&
	    sed -i "s/yuming.com/$yuming/g" "/home/web/conf.d/$yuming.conf" || { break_end; continue; }
	  ldnmp_activate_php_site "$yuming" || { echo '新站点未上线。' >&2; break_end; continue; }

	  ldnmp_web_on
	  echo "数据库地址: mysql"
	  echo "用户名: $dbuse"
	  echo "密码: $dbusepasswd"
	  echo "数据库名: $dbname"
	  echo "redis主机: redis"

		;;

	  21)
	  send_stats "安装nginx环境"
	  root_use
	  ldnmp_install_entry nginx || { echo 'Nginx 安装未完成。'; break; }
	  echo "nginx已安装完成"
	  echo ""
		;;

	  22)
	  clear
	  webname="站点重定向"
	  send_stats "安装$webname"
	  nginx_install_status || { break_end; continue; }
	  add_yuming || { break_end; continue; }
	  read -e -p "请输入跳转域名: " reverseproxy

	  install_ssltls || { echo '证书签发或部署未完成，未继续建站。' >&2; break; }

	  wget -O /home/web/conf.d/$yuming.conf ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/nginx/main/rewrite.conf
	  sed -i "s/yuming.com/$yuming/g" /home/web/conf.d/$yuming.conf
	  sed -i "s/baidu.com/$reverseproxy/g" /home/web/conf.d/$yuming.conf

	  docker restart nginx

	  nginx_web_on


		;;

	  23)
	  clear
	  webname="反向代理-IP+端口"
	  send_stats "安装$webname"
	  nginx_install_status || { break_end; continue; }
	  add_yuming || { break_end; continue; }
	  read -e -p "请输入你的反代IP（回车默认127.0.0.1）: " reverseproxy
	  reverseproxy=${reverseproxy:-127.0.0.1}
	  read -e -p "请输入你的反代端口（本地端口）: " port

	  install_ssltls || { echo '证书签发或部署未完成，未继续建站。' >&2; break; }

	  wget -O /home/web/conf.d/$yuming.conf ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/nginx/main/reverse-proxy.conf
	  sed -i "s/yuming.com/$yuming/g" /home/web/conf.d/$yuming.conf
	  sed -i "s/0.0.0.0/$reverseproxy/g" /home/web/conf.d/$yuming.conf
	  sed -i "s/0000/$port/g" /home/web/conf.d/$yuming.conf

	  docker restart nginx

	  nginx_web_on

		;;

	  24)
	  clear
	  webname="反向代理-域名"
	  send_stats "安装$webname"
	  nginx_install_status || { break_end; continue; }
	  add_yuming || { break_end; continue; }
	  echo -e "域名格式: ${gl_huang}google.com${gl_bai}"
	  read -e -p "请输入你的反代域名: " fandai_yuming

	  install_ssltls || { echo '证书签发或部署未完成，未继续建站。' >&2; break; }

	  wget -O /home/web/conf.d/$yuming.conf ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/nginx/main/reverse-proxy-domain.conf
	  sed -i "s/yuming.com/$yuming/g" /home/web/conf.d/$yuming.conf
	  sed -i "s|fandaicom|$fandai_yuming|g" /home/web/conf.d/$yuming.conf

	  docker restart nginx

	  nginx_web_on

		;;


	  25)
	  clear
	  webname="静态站点"
	  send_stats "安装$webname"
	  nginx_install_status || { break_end; continue; }
	  add_yuming || { break_end; continue; }
	  install_ssltls || { echo '证书签发或部署未完成，未继续建站。' >&2; break; }

	  wget -O /home/web/conf.d/$yuming.conf ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/nginx/main/html.conf
	  sed -i "s/yuming.com/$yuming/g" /home/web/conf.d/$yuming.conf

	  cd /home/web/html
	  mkdir $yuming
	  cd $yuming


	  clear
	  echo -e "[${gl_huang}1/2${gl_bai}] 上传静态源码"
	  echo "-------------"
	  echo "目前只允许上传zip格式的源码包，请将源码包放到/home/web/html/${yuming}目录下"
	  read -e -p "也可以输入下载链接，远程下载源码包，直接回车将跳过远程下载： " url_download

	  if [ -n "$url_download" ]; then
		  wget "$url_download"
	  fi

	  unzip $(ls -t *.zip | head -n 1)
	  rm -f $(ls -t *.zip | head -n 1)

	  clear
	  echo -e "[${gl_huang}2/2${gl_bai}] index.html所在路径"
	  echo "-------------"
	  find "$(realpath .)" -name "index.html" -print

	  read -e -p "请输入index.html的路径，类似（/home/web/html/$yuming/index/）： " index_lujing

	  sed -i "s#root /var/www/html/$yuming/#root $index_lujing#g" /home/web/conf.d/$yuming.conf
	  sed -i "s#/home/web/#/var/www/#g" /home/web/conf.d/$yuming.conf

	  docker exec nginx nginx -t && docker exec nginx nginx -s reload || { echo '静态站点未上线。' >&2; break_end; continue; }

	  nginx_web_on

		;;

	  26)
	  clear
	  webname="自定义 PHP 站点"
	  send_stats "安装$webname"
	  ldnmp_install_status || { break_end; continue; }
	  add_yuming || { break_end; continue; }
	  install_ssltls || { echo '证书签发或部署未完成，未继续建站。' >&2; break; }
	  add_db || { echo '创建或授权站点数据库失败，未继续建站。' >&2; break_end; continue; }

	  wget -O /home/web/conf.d/$yuming.conf ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/nginx/main/index_php.conf
	  sed -i "s/yuming.com/$yuming/g" /home/web/conf.d/$yuming.conf

	  cd /home/web/html
	  mkdir $yuming
	  cd $yuming

	  clear
	  echo -e "[${gl_huang}1/6${gl_bai}] 上传PHP源码"
	  echo "-------------"
	  echo "目前只允许上传zip格式的源码包，请将源码包放到/home/web/html/${yuming}目录下"
	  read -e -p "也可以输入下载链接，远程下载源码包，直接回车将跳过远程下载： " url_download

	  if [ -n "$url_download" ]; then
		  wget "$url_download"
	  fi

	  unzip $(ls -t *.zip | head -n 1)
	  rm -f $(ls -t *.zip | head -n 1)

	  clear
	  echo -e "[${gl_huang}2/6${gl_bai}] index.php所在路径"
	  echo "-------------"
	  find "$(realpath .)" -name "index.php" -print

	  read -e -p "请输入index.php的路径，类似（/home/web/html/$yuming/wordpress/）： " index_lujing

	  sed -i "s#root /var/www/html/$yuming/#root $index_lujing#g" /home/web/conf.d/$yuming.conf
	  sed -i "s#/home/web/#/var/www/#g" /home/web/conf.d/$yuming.conf

	  clear
	  echo -e "[${gl_huang}3/6${gl_bai}] 请选择PHP版本"
	  echo "-------------"
	  read -e -p "1. 主 PHP | 2. 第二套 PHP : " pho_v || break
	  case "$pho_v" in
		1)
		  PHP_Version="php"
		  ;;
		2)
		  sed -Ei 's#(^[[:blank:]]*fastcgi_pass[[:blank:]]+)php:9000([[:blank:]]*;)#\1php74:9000\2#; s#(^[[:blank:]]*fastcgi_pass[[:blank:]]+)unix:/run/php/php-fpm\.sock([[:blank:]]*;)#\1unix:/run/php74/php-fpm.sock\2#' "/home/web/conf.d/$yuming.conf" || break
		  PHP_Version="php74"
		  ;;
		*)
		  echo "无效的选择，请重新输入。"
		  break_end; continue
		  ;;
	  esac


	  clear
	  echo -e "[${gl_huang}4/6${gl_bai}] 安装指定扩展"
	  echo "-------------"
	  echo "已经安装的扩展"
	  docker exec "$PHP_Version" php -m || { echo '无法读取所选 PHP 服务，未继续。' >&2; break_end; continue; }

	  read -e -p "$(echo -e "输入需要安装的扩展名称，如 ${gl_huang}SourceGuardian imap ftp${gl_bai} 等等。直接回车将跳过安装 ： ")" php_extensions || break
	  if [ -n "$php_extensions" ]; then
		  local -a extensions=()
		  local ext_index requested_redis_version= extension_lookup_failed=n
		  read -r -a extensions <<< "$php_extensions"
		  if ((${#extensions[@]})); then
		    for ext_index in "${!extensions[@]}"; do
		      if [ "${extensions[ext_index],,}" = redis ]; then
		        if [ -z "$requested_redis_version" ]; then
		          requested_redis_version=$(ldnmp_latest_redis_extension_version) || { extension_lookup_failed=y; break; }
		        fi
		        extensions[ext_index]="redis-$requested_redis_version"
		      fi
		    done
		    [ "$extension_lookup_failed" != y ] || { echo '无法获取 Redis 扩展最新正式版，未继续。' >&2; break_end; continue; }
		    ldnmp_install_container_php_extension_installer "$PHP_Version" || { echo 'PHP 扩展安装器获取或校验失败，未继续。' >&2; break_end; continue; }
		    docker exec "$PHP_Version" install-php-extensions "${extensions[@]}" || { echo 'PHP 扩展安装失败，未上线。' >&2; break_end; continue; }
		  fi
	  fi


	  clear
	  echo -e "[${gl_huang}5/6${gl_bai}] 编辑站点配置"
	  echo "-------------"
	  echo "按任意键继续，可以详细设置站点配置，如伪静态等内容"
	  read -n 1 -s -r -p ""
	  install nano
	  nano /home/web/conf.d/$yuming.conf


	  clear
	  echo -e "[${gl_huang}6/6${gl_bai}] 数据库管理"
	  echo "-------------"
	  read -e -p "1. 我搭建新站        2. 我搭建老站有数据库备份： " use_db
	  case $use_db in
		  1)
			  echo
			  ;;
		  2)
			  echo "数据库备份必须是.gz结尾的压缩包。请放到/home/目录下，支持宝塔/1panel备份数据导入。"
			  read -e -p "也可以输入下载链接，远程下载备份数据，直接回车将跳过远程下载： " url_download_db

			  cd /home/
			  if [ -n "$url_download_db" ]; then
				  wget "$url_download_db"
			  fi
			  gunzip $(ls -t *.gz | head -n 1)
			  latest_sql=$(ls -t *.sql | head -n 1)
			  dbrootpasswd=$(grep -oP 'MYSQL_ROOT_PASSWORD:\s*\K.*' /home/web/docker-compose.yml | tr -d '[:space:]')
			  docker exec -i mysql mysql -u root -p"$dbrootpasswd" $dbname < "/home/$latest_sql"
			  echo "数据库导入的表数据"
			  docker exec -i mysql mysql -u root -p"$dbrootpasswd" -e "USE $dbname; SHOW TABLES;"
			  rm -f *.sql
			  echo "数据库导入完成"
			  ;;
		  *)
			  echo
			  ;;
	  esac

	  ldnmp_activate_php_site "$yuming" "$PHP_Version" || { echo '新站点未上线。' >&2; break_end; continue; }

	  ldnmp_web_on
	  echo "数据库地址: mysql"
	  echo "数据库名: $dbname"
	  echo "用户名: $dbuse"
	  echo "密码: $dbusepasswd"
	  echo "管理员登录信息自行设置"

		;;



	  27)
	  clear
	  webname="halo"
	  send_stats "安装$webname"
	  if [ "$(docker inspect -f '{{.State.Running}} {{.HostConfig.NetworkMode}}' nginx 2>/dev/null)" != 'true host' ]; then
	    echo 'Halo 需要已运行的 Host 模式 Nginx 才能通过 127.0.0.1 反代。'
	    break
	  fi
	  add_yuming || { break_end; continue; }
	  install_ssltls || { echo '证书签发或部署未完成，未继续建站。' >&2; break; }

	  docker run -d --name halo --restart always -p 127.0.0.1:8010:8090 -v "/home/web/html/$yuming/.halo2:/root/.halo2" halohub/halo:2 || { echo 'Halo 容器启动失败，未添加反代。'; break; }
	  reverse_proxy 8010 || { echo 'Halo 容器已启动，但反代配置失败，请检查上方错误。'; break; }

	  nginx_web_on

		;;



	  28)
	  ldnmp_add_https_proxy || echo 'HTTPS 反代未完成，请检查上方提示。'
		;;
	  29)
	  ldnmp_add_https_proxy verify || echo 'HTTPS 域名反代未完成，请检查上方提示。'
		;;

	31)
	root_use
	while true; do
		clear
		send_stats "LDNMP站点管理"
		echo "LDNMP环境"
		echo "------------------------"
		ldnmp_v

		echo "站点信息                      证书到期时间"
		echo "------------------------"
		local cert_file domain expire_date expiry now formatted_date cert_color
		now=$(date +%s)
		for cert_file in /home/web/certs/*_cert.pem; do
		  [[ -f $cert_file ]] || continue
		  domain=${cert_file##*/}
		  domain=${domain%_cert.pem}
		  [[ -n $domain ]] || continue
		  if ! expire_date=$(LC_ALL=C openssl x509 -noout -enddate -in "$cert_file" 2>/dev/null) ||
		     [[ $expire_date != notAfter=?* ]] ||
		     ! expiry=$(LC_ALL=C date -d "${expire_date#notAfter=}" +%s 2>/dev/null); then
			printf '%-30s%s\n' "$domain" '无法读取'
			continue
		  fi
		  formatted_date=$(date -d "@$expiry" '+%Y-%m-%d')
		  if (( expiry <= now )); then
			cert_color=$gl_hong
		  elif (( expiry - now <= 10 * 86400 )); then
			cert_color=$gl_huang
		  else
			cert_color=$gl_lv
		  fi
		  if [[ -t 1 && ${TERM:-dumb} != dumb ]]; then
			printf '%-30s%b%s%b\n' "$domain" "$cert_color" "$formatted_date" "$gl_bai"
		  else
			printf '%-30s%s\n' "$domain" "$formatted_date"
		  fi
		done

		echo "------------------------"
		echo ""
		echo "数据库信息"
		echo "------------------------"
		dbrootpasswd=$(grep -oP 'MYSQL_ROOT_PASSWORD:\s*\K.*' /home/web/docker-compose.yml | tr -d '[:space:]')
		docker exec mysql mysql -u root -p"$dbrootpasswd" -e "SHOW DATABASES;" 2> /dev/null | grep -Ev "Database|information_schema|mysql|performance_schema|sys"

		echo "------------------------"
		echo ""
		echo "站点目录"
		echo "------------------------"
		echo -e "数据 ${hui}/home/web/html${gl_bai}     证书 ${hui}/home/web/certs${gl_bai}     配置 ${hui}/home/web/conf.d${gl_bai}"
		echo "------------------------"
		echo ""
		echo "操作"
		echo "------------------------"
		echo "1. 申请/更新域名证书               2. 更换站点域名"
		echo "3. 清理站点缓存                    4. 查看站点分析报告"
		echo "5. 编辑全局配置                    6. 编辑站点配置"
		echo "------------------------"
		echo "7. 删除指定站点                    8. 删除指定数据库"
		echo "------------------------"
		echo "0. 返回上一级选单"
		echo "------------------------"
		read -e -p "请输入你的选择: " sub_choice
		case $sub_choice in
			1)
				send_stats "申请域名证书"
				read -e -p "请输入你的域名: " yuming || break
				install_certbot
				install_ssltls || { echo '证书签发或部署未完成。'; break_end; continue; }
				echo '证书已签发并部署。'

				;;

			2)
				send_stats "更换站点域名"
				echo -e "${gl_hong}请先备份并暂停站点写入。迁移和新站点首页检查都通过后，可删除旧库（回车默认删除）。${gl_bai}"
				read -e -r -p "请输入旧域名: " oddyuming && read -e -r -p "请输入新域名: " yuming || break
				local domain_pattern='^([A-Za-z0-9-]+\.)+[A-Za-z]{2,}$'
				if ! [[ "$oddyuming" =~ $domain_pattern && "$yuming" =~ $domain_pattern && "${oddyuming,,}" != "${yuming,,}" ]]; then
					echo '域名格式无效，或新旧域名相同。'
					break_end; continue
				fi
				if ! [[ -d "/home/web/html/$oddyuming" && -f "/home/web/conf.d/$oddyuming.conf" &&
					! -e "/home/web/html/$yuming" && ! -L "/home/web/html/$yuming" &&
					! -e "/home/web/conf.d/$yuming.conf" && ! -L "/home/web/conf.d/$yuming.conf" ]]; then
					echo '旧站点目录或配置缺失，或目标站点已存在，未迁移。'
					break_end; continue
				fi
				odd_dbname=$(echo "$oddyuming" | sed -e 's/[^A-Za-z0-9]/_/g')
				dbname=$(echo "$yuming" | sed -e 's/[^A-Za-z0-9]/_/g')
				if ! ldnmp_copy_site_database "$odd_dbname" "$dbname"; then
					echo '数据库迁移未通过，保留旧库和原站点；目标库如已创建，请核对后再重试。'
					break_end; continue
				fi
				if ! ldnmp_replace_database_domain "$dbname" "$oddyuming" "$yuming"; then
					echo '新库的域名替换失败，未切换站点；旧数据库保留。'
					break_end; continue
				fi

				install_certbot
				if ! install_ssltls || ! [[ -s "/home/web/certs/${yuming}_cert.pem" && -s "/home/web/certs/${yuming}_key.pem" ]]; then
					echo '未取得新站点证书，未切换站点；旧数据库保留。'
					break_end; continue
				fi


				# 网站目录替换：任一步失败均停止，不重载部分更新的配置。
				if ! { mv -T -- "/home/web/html/$oddyuming" "/home/web/html/$yuming" &&
				  find "/home/web/html/$yuming" -type f -exec sed -i "s/$odd_dbname/$dbname/g" {} + &&
				  find "/home/web/html/$yuming" -type f -exec sed -i "s/${oddyuming//./\\.}/$yuming/g" {} + &&
				  mv -T -- "/home/web/conf.d/$oddyuming.conf" "/home/web/conf.d/$yuming.conf" &&
				  sed -i "s/${oddyuming//./\\.}/$yuming/g" "/home/web/conf.d/$yuming.conf"; }; then
					echo '站点文件迁移未完成，未重载 Nginx。旧数据库保留；请检查站点目录与配置后再操作。'
					break_end; continue
				fi

				if docker exec nginx nginx -t && docker exec nginx nginx -s reload; then
					if ldnmp_check_migrated_site "$yuming"; then
						ldnmp_remove_migrated_site_database "$odd_dbname" "$dbname" || echo '旧库清理未通过，请检查上方提示。'
					else
						echo "新站点首页未返回 HTTP 200，旧数据库 $odd_dbname 已保留。"
					fi
				else
					echo 'Nginx 校验或重载失败，请检查站点目录和配置；旧数据库仍保留。'
				fi

				;;


			3)
				web_cache
				;;
			4)
				send_stats "查看站点数据"
				install goaccess
				goaccess --log-format=COMBINED /home/web/log/nginx/access.log

				;;

			5)
				send_stats "编辑全局配置"
				install nano
				nano /home/web/nginx.conf
				docker restart nginx
				;;

			6)
				send_stats "编辑站点配置"
				read -e -p "编辑站点配置，请输入你要编辑的域名: " yuming
				install nano
				nano /home/web/conf.d/$yuming.conf
				docker restart nginx
				;;

			7)
				send_stats "删除站点数据目录"
				read -e -p "删除站点数据目录，请输入你的域名: " yuming
				rm -r /home/web/html/$yuming
				rm /home/web/conf.d/$yuming.conf
				rm /home/web/certs/${yuming}_key.pem
				rm /home/web/certs/${yuming}_cert.pem
				docker restart nginx
				;;
			8)
				send_stats "删除站点数据库"
				read -e -p "删除站点数据库，请输入数据库名: " shujuku
				dbrootpasswd=$(grep -oP 'MYSQL_ROOT_PASSWORD:\s*\K.*' /home/web/docker-compose.yml | tr -d '[:space:]')
				docker exec mysql mysql -u root -p"$dbrootpasswd" -e "DROP DATABASE $shujuku;" 2> /dev/null
				;;
			0)
				break  # 跳出循环，退出菜单
				;;
			*)
				break  # 跳出循环，退出菜单
				;;
		esac
	done

	  ;;


	32)
	  clear
	  send_stats "LDNMP环境备份"

	  backup_filename="web_$(date +"%Y%m%d%H%M%S").tar.gz"
	  echo -e "${gl_huang}正在备份 $backup_filename ...${gl_bai}"
	  cd /home/ && tar --exclude='web/auto_cert_renewal.sh' --exclude='web/.auto_cert_renewal.*' --exclude='web/.kejilion-update.work' -czvf "$backup_filename" web

	  while true; do
		clear
		echo "备份文件已创建: /home/$backup_filename"
		read -e -p "要传送备份数据到远程服务器吗？(Y/N): " choice
		case "$choice" in
		  [Yy])
			read -e -p "请输入远端服务器IP:  " remote_ip
			if [ -z "$remote_ip" ]; then
			  echo "错误: 请输入远端服务器IP。"
			  continue
			fi
			latest_tar=$(ls -t /home/*.tar.gz | head -1)
			if [ -n "$latest_tar" ]; then
			  ssh-keygen -f "/root/.ssh/known_hosts" -R "$remote_ip"
			  sleep 2  # 添加等待时间
			  scp -o StrictHostKeyChecking=no "$latest_tar" "root@$remote_ip:/home/"
			  echo "文件已传送至远程服务器home目录。"
			else
			  echo "未找到要传送的文件。"
			fi
			break
			;;
		  [Nn])
			break
			;;
		  *)
			echo "无效的选择，请输入 Y 或 N。"
			;;
		esac
	  done
	  ;;

	33)
	  clear
	  send_stats "定时远程备份"
	  read -e -p "输入远程服务器IP: " useip
	  read -e -p "输入远程服务器密码: " usepasswd

	  cd ~
	  wget -O ${useip}_beifen.sh ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/sh/main/beifen.sh > /dev/null 2>&1
	  chmod +x ${useip}_beifen.sh

	  sed -i "s/0.0.0.0/$useip/g" ${useip}_beifen.sh
	  sed -i "s/123456/$usepasswd/g" ${useip}_beifen.sh

	  echo "------------------------"
	  echo "1. 每周备份                 2. 每天备份"
	  read -e -p "请输入你的选择: " dingshi

	  case $dingshi in
		  1)
			  check_crontab_installed
			  read -e -p "选择每周备份的星期几 (0-6，0代表星期日): " weekday
			  (crontab -l ; echo "0 0 * * $weekday ./${useip}_beifen.sh") | crontab - > /dev/null 2>&1
			  ;;
		  2)
			  check_crontab_installed
			  read -e -p "选择每天备份的时间（小时，0-23）: " hour
			  (crontab -l ; echo "0 $hour * * * ./${useip}_beifen.sh") | crontab - > /dev/null 2>&1
			  ;;
		  *)
			  break  # 跳出
			  ;;
	  esac

	  install sshpass

	  ;;


	34)
	  root_use
	  send_stats "LDNMP环境还原"
	  local restore_mode
	  while true; do
		  if [ -t 1 ] && [ "${TERM:-dumb}" != "dumb" ]; then clear; fi
		  echo "=================================="
		  echo "        备份恢复管理"
		  echo "=================================="
		  echo "1. 还原数据并安装LDNMP环境"
		  echo "自动安装所需环境时间可能较长"
		  echo "=================================="
		  echo "2. 只解压不安装环境"
		  echo "直接解压不安装环境"
		  echo "=================================="
		  echo "0.   返回主菜单"
		  echo "------------------------"
		  if ! IFS= read -r -e -p "请输入你的选择: " restore_mode; then
			  restore_mode=0
			  break
		  fi
		  case "$restore_mode" in
			  1|2|0) break ;;
			  *) echo "输入无效，请输入 1、2 或 0。"; break_end ;;
		  esac
	  done
	  [ "$restore_mode" == "0" ] && continue
	  echo "可用的站点备份"
	  echo "-------------------------"
	  local -a ldnmp_backups=()
	  local backup_index backup_choice backup_count
	  mapfile -d '' -t ldnmp_backups < <(
		  find /home -maxdepth 1 -type f -name '*.tar.gz' -printf '%T@ %p\0' 2>/dev/null |
		  sort -z -nr | cut -z -d ' ' -f2-
	  )
	  backup_count=${#ldnmp_backups[@]}
	  if [ "$backup_count" -eq 0 ]; then
		  echo "没有找到压缩包。"
		  break_end
		  continue
	  fi
	  for ((backup_index=0; backup_index<backup_count; backup_index++)); do
		  printf '%d. %s\n' "$((backup_index + 1))" "${ldnmp_backups[backup_index]##*/}"
	  done
	  echo ""
	  filename=""
	  while true; do
		  if ! IFS= read -r -e -p "回车键还原最新的备份，请选择需要恢复的备份，输入0退出：" backup_choice; then
			  break
		  fi
		  [ "$backup_choice" == "0" ] && break
		  backup_choice=${backup_choice:-1}
		  if [[ "$backup_choice" =~ ^[1-9][0-9]*$ ]] &&
			 [ "${#backup_choice}" -le "${#backup_count}" ] &&
			 [ "$backup_choice" -le "$backup_count" ]; then
			  filename=${ldnmp_backups[backup_choice-1]}
			  break
		  fi
		  echo "输入无效，请输入 1-${backup_count} 之间的备份序号，或输入0退出。"
	  done
	  if [ -z "$filename" ]; then
		  continue
	  fi

	  if [ "$restore_mode" == "2" ]; then
		  echo "仅解压到 /home/，同名文件会被覆盖；不会停止容器或安装环境。"
		  echo -e "${gl_huang}正在解压 $filename ...${gl_bai}"
		  if (cd /home/ && tar --exclude='web/auto_cert_renewal.sh' --exclude='web/.auto_cert_renewal.*' \
		    --exclude='web/LDNMP-ScheduledUpgrade.sh' --exclude='web/LDNMP-upgrade.sh' \
		    --exclude='web/.ldnmp-publish.*' -xzf "$filename"); then
			  echo "解压完成，未安装或启动LDNMP环境。"
		  else
			  echo "解压失败，请检查备份文件及上方错误。"
		  fi
		  break_end
		  continue
	  fi

		  if [ -L /home/web ]; then
			  echo "还原失败：/home/web 不能是符号链接。"
			  break
		  fi
		  local ldnmp_selected_php74_version= ldnmp_install_php74_ioncube=n
		  if ! ldnmp_validate_restore_socket "$filename" >/dev/null; then
			  echo '完整还原仅支持 Host + Unix Socket 备份；未停止容器或改动现有目录。'
			  break_end
			  continue
		  fi
		  echo "全站还原固定使用 K脚本配置的 MySQL 版本线。请先确认它与备份兼容；不兼容请取消并修改配置后再还原。"
		  ldnmp_select_versions || { echo "已取消环境版本选择。"; break; }
		  ldnmp_select_php74_version || { echo '已取消第二套 PHP 版本选择，未停止原环境。'; break; }
		  if ! ldnmp_select_install_php74_ioncube; then
		    echo '已取消第二套 PHP 的 ionCube 选择，未停止原环境。'; break
		  fi
		  install_dependency && command -v tar >/dev/null && install_docker || { echo '还原依赖准备失败，未停止原环境。'; break; }
		  local restore_redis_extension_version
		  restore_redis_extension_version=$(ldnmp_latest_redis_extension_version) || { echo '无法获取 Redis 扩展最新正式版，未停止原环境。'; break; }
		  ldnmp_pull_stack_images "$ldnmp_selected_mysql_version" "$ldnmp_selected_php_version" "$ldnmp_selected_php74_version" || { echo '还原所需镜像拉取失败，未停止原环境。'; break; }
		  echo '正在验证并解包到临时目录，原环境继续运行……'
		  ldnmp_full_restore "$filename" "$restore_redis_extension_version" || { echo '完整还原失败，请检查上方诊断。' >&2; break; }

	  ;;

	35)
	  while true; do
		  clear
		  echo "Cloudflare 站点防御"
		  echo "------------------------"
		  echo "1. 高负载开启5秒盾"
		  echo "0. 返回上一级"
		  echo "------------------------"
		  read -e -r -p "请输入你的选择（回车返回）：" sub_choice || break
		  case "$sub_choice" in
			  1)
					  send_stats "高负载开启5秒盾"
					  echo -e "${gl_huang}网站每5分钟自动检测，当达检测到高负载会自动开盾，低负载也会自动关闭5秒盾。${gl_bai}"
					  ldnmp_cf_shield_setup || echo '自动开盾配置未完成。'

					  ;;
				  0|'')
					  break
					  ;;
				  *)
					  echo "无效的选择，请重新输入。"
					  ;;
			  esac

	  break_end
	  done

		;;

	36)
		  while true; do
			  clear
			  send_stats "优化LDNMP环境"
			  echo "优化LDNMP环境"
			  echo "------------------------"
			  echo "1. 标准模式              2. 高性能模式 (推荐2H2G以上)"
			  echo "------------------------"
			  echo "0. 退出"
			  echo "------------------------"
			  read -e -p "请输入你的选择: " sub_choice
			  case $sub_choice in
				  1)
				  send_stats "站点标准模式"
				  ldnmp_tune standard || echo '标准模式未应用完成，请检查上方错误。' >&2

					  ;;
				  2)
				  send_stats "站点高性能模式"
				  ldnmp_tune high || echo '高性能模式未应用完成，请检查上方错误。' >&2

					  ;;
				  0)
					  break
					  ;;
				  *)
					  echo "无效的选择，请重新输入。"
					  ;;
			  esac
			  break_end

		  done
		;;


	37)
	  root_use
	  while true; do
		  clear
		  send_stats "更新LDNMP环境"
		  echo "更新LDNMP环境"
		  echo "------------------------"
		  ldnmp_v
		  ldnmp_show_default_versions
		  echo "1. 更新nginx               2. 更新mysql              3. 更新php              4. 更新redis"
		  echo "------------------------"
		  echo "5. 更新完整环境            6. 更新phpmyadmin"
		  echo "------------------------"
		  ldnmp_show_php74_update
		  echo "8. 启动/重启 nginx"
		  echo "9. 停止 nginx"
		  printf '10. 自动检测更新%s\n' "$(ldnmp_auto_upgrade_status_label)"
		  echo "0. 返回上一级"
		  echo "------------------------"
		  read -e -p "请输入你的选择: " sub_choice || break
		  case $sub_choice in
			  1)
			  ldnmp_cert_renewal_sync refresh || :
			  ldnmp_update_prepared nginx || echo "更新 nginx 失败，请检查上方错误。"

				  ;;

			  2)
			  ldnmp_confirm_mysql_version || { echo "已取消 MySQL 更新。"; break; }
			  ldnmp_update_prepared mysql "$ldnmp_default_mysql_version" || echo "更新 MySQL 失败，请检查上方错误。"

				  ;;
			  3)
			  read -e -p "请输入 PHP 版本号（回车默认 $ldnmp_default_php_version）: " version || { echo "已取消 PHP 更新。"; break; }
			  version=${version:-$ldnmp_default_php_version}
			  ldnmp_select_ioncube || break
			  ldnmp_update_prepared php '' "$version" "$ldnmp_selected_ioncube" || echo "更新 PHP 失败，请检查上方错误。"

				  ;;
			  4)
			  ldnmp_update_prepared redis || echo "更新 Redis 失败，请检查上方错误。"

				  ;;
			  5)
				read -e -p "$(echo -e "${gl_huang}提示: ${gl_bai}长时间不更新环境的用户，请慎重更新LDNMP环境，会有数据库更新失败的风险。确定更新LDNMP环境吗？(Y/N): ")" choice || { echo "已取消完整更新。"; break; }
				case "$choice" in
				  [Yy])
					send_stats "完整更新LDNMP环境"
					echo "完整更新先预检：MySQL 禁止降级，已验证的跨版本路径需要额外确认。"
					local php74_services ldnmp_selected_php74_version= ldnmp_update_php74_ioncube=n
					php74_services=$(docker compose -f /home/web/docker-compose.yml config --services) || { echo '无法读取 Compose 服务，未更新。'; break; }
					local ldnmp_selected_mysql_version= ldnmp_selected_php_version= ldnmp_selected_ioncube=n
					ldnmp_select_versions || { echo '已取消环境版本选择。'; break; }
					if grep -Fxq php74 <<< "$php74_services"; then
					  ldnmp_select_php74_version || { echo '已取消第二套 PHP 版本选择。'; break; }
					  ldnmp_update_php74_ioncube=$(ldnmp_select_ioncube php74 >&2 && printf '%s' "$ldnmp_selected_ioncube") || { echo '已取消第二套 PHP 的 ionCube 选择。'; break; }
					fi
					ldnmp_cert_renewal_sync refresh || :
					ldnmp_update_prepared all "$ldnmp_selected_mysql_version" "$ldnmp_selected_php_version" "$ldnmp_selected_ioncube" switch "$ldnmp_selected_php74_version" "$ldnmp_update_php74_ioncube" || echo "完整更新未完成，请检查上方错误。"
					;;
				  *)
					;;
				esac
				  ;;

			  6)
			  phpmyadmin_upgrade || echo 'phpMyAdmin 更新未完成，请检查上方错误。'
				  ;;
			  7)
			  local ldnmp_selected_php74_version=
			  ldnmp_select_php74_version || break
			  ldnmp_select_ioncube php74 || break
			  ldnmp_update_prepared php74 '' '' "$ldnmp_selected_ioncube" switch "$ldnmp_selected_php74_version" "$ldnmp_selected_ioncube" || echo "更新 php74 失败，请检查上方错误。"
				  ;;

			  8)
			  if ! docker container inspect nginx >/dev/null 2>&1; then
			    if docker info >/dev/null 2>&1; then
			      echo "nginx 未安装（未找到 nginx 容器）。"
			    else
			      echo "无法连接 Docker，未能检查 nginx。" >&2
			    fi
			  elif docker restart nginx >/dev/null && ldnmp_update_readiness nginx; then
			    echo "nginx 已启动并通过检查。"
			  else
			    echo "nginx 启动/重启失败，请检查 docker logs nginx。" >&2
			  fi
				  ;;

			  9)
			  if docker stop nginx >/dev/null && [ "$(docker inspect --type container --format '{{.State.Running}}' nginx)" = false ]; then
			    echo "nginx 已停止。"
			  else
			    echo "未能确认 nginx 已停止，请检查 Docker 状态。" >&2
			  fi
				  ;;
			  10)
			  ldnmp_auto_upgrade_menu
				  ;;

			  0)
				  break
				  ;;
			  *)
				  echo "无效的选择，请重新输入。"
				  ;;
		  esac
		  break_end
	  done


	  ;;

	38)
		root_use
		send_stats "卸载LDNMP环境"
		ldnmp_uninstall || echo '卸载未完成，未继续删除网站目录。' >&2
		printf '按任意键继续...'
		read -n 1 -s -r || break
		continue
		;;

	0)
		kejilion
	  ;;

	*)
		echo "无效的输入!"
	esac
	break_end

  done

}




# ===== 本地应用脚本更新逻辑 开始 =====
run_local_first_app_script() {
  local title="$1"
  local local_script="$2"
  local github_script="$3"
  local fallback_func="${4:-}"
  local tmp_script local_hash remote_hash local_version remote_version has_update="false" check_failed="false"

  clear
  echo "$title"
  mkdir -p "$(dirname "$local_script")"

  if [ ! -f "$local_script" ]; then
    echo "未检测到本地应用脚本，正在下载到: $local_script"
    if ! curl -fsSL "$github_script" -o "$local_script"; then
      echo "❌ GitHub脚本下载失败，请检查网络。"
      if [ -n "$fallback_func" ] && declare -F "$fallback_func" >/dev/null 2>&1; then
        "$fallback_func"
      else
        break_end
      fi
      return
    fi
    chmod +x "$local_script"
    bash "$local_script"
    return
  fi

  tmp_script="$(mktemp)" || check_failed="true"
  if [ "$check_failed" != "true" ] && ! curl -fsSL --connect-timeout 3 --max-time 6 "$github_script" -o "$tmp_script"; then
    check_failed="true"
  fi

  if [ "$check_failed" = "true" ]; then
    rm -f "$tmp_script" 2>/dev/null || true
    echo "------------------------------------------------"
    echo "GitHub是否有更新，本地保存目录"
    echo -e "${gl_hong}GitHub更新检测失败${gl_bai}"
    echo -e "${gl_lv}$local_script${gl_bai}"
    echo "------------------------------------------------"
    chmod +x "$local_script"
    bash "$local_script"
    return
  fi

  local_version="$(grep -m1 -E '^[[:space:]]*sh_v="[^"]+"' "$local_script" 2>/dev/null | sed -E 's/^[[:space:]]*sh_v="([^"]+)".*/\1/')"
  remote_version="$(grep -m1 -E '^[[:space:]]*sh_v="[^"]+"' "$tmp_script" 2>/dev/null | sed -E 's/^[[:space:]]*sh_v="([^"]+)".*/\1/')"
  local_hash="$(sha256sum "$local_script" 2>/dev/null | awk '{print $1}')"
  remote_hash="$(sha256sum "$tmp_script" 2>/dev/null | awk '{print $1}')"
  rm -f "$tmp_script"

  if [ -n "$local_version" ] || [ -n "$remote_version" ]; then
    [ -n "$local_version" ] && [ -n "$remote_version" ] && [ "$local_version" != "$remote_version" ] && has_update="true"
  elif [ -n "$local_hash" ] && [ -n "$remote_hash" ] && [ "$local_hash" != "$remote_hash" ]; then
    has_update="true"
  fi

  if [ "$has_update" != "true" ]; then
    echo "------------------------------------------------"
    echo "GitHub是否有更新，本地保存目录"
    [ -n "$local_version" ] || [ -n "$remote_version" ] && echo "当前版本：${local_version:-未知}" && echo "最新版本：${remote_version:-未知}"
    echo -e "${gl_lv}已是最新${gl_bai}"
    echo -e "${gl_lv}$local_script${gl_bai}"
    echo "------------------------------------------------"
    chmod +x "$local_script"
    bash "$local_script"
    return
  fi

  echo "------------------------------------------------"
  echo "GitHub是否有更新，本地保存目录"
  [ -n "$local_version" ] || [ -n "$remote_version" ] && echo "当前版本：${local_version:-未知}" && echo "最新版本：${remote_version:-未知}"
  echo -e "${gl_hong}有新内容${gl_bai}"
  echo -e "${gl_lv}$local_script${gl_bai}"
  echo "------------------------------------------------"
  echo "1.使用本地应用脚本"
  echo "2.使用GitHub更新脚本"
  echo "0. 返回上一级选单"
  echo "------------------------------------------------"
  local script_choice update_confirm
  read -e -p "请输入选项并回车（回车默认 1 ）: " script_choice
  script_choice=${script_choice:-1}
  case "$script_choice" in
    1)
      chmod +x "$local_script"
      bash "$local_script"
      ;;
    2)
      echo "使用GitHub更新将会覆盖本地文件"
      read -e -p "更新覆盖谨慎操作 (Y/N) [默认: N]: " update_confirm
      case "$update_confirm" in
        [Yy])
          curl -fsSL "$github_script" -o "$local_script" && chmod +x "$local_script" && bash "$local_script"
          ;;
        *)
          echo "已取消GitHub更新。"
          ;;
      esac
      ;;
    0)
      ;;
    *)
      echo "无效选项，已返回上一级选单。"
      ;;
  esac
}
# ===== 本地应用脚本更新逻辑 结束 =====

# ===== kejilion 主脚本更新检测逻辑 开始 =====
show_kejilion_update_status() {
  local github_script="${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/sh/main/kejilion.sh"
  local tmp_script remote_version
  echo -e "${gl_kjlan}------------------------${gl_bai}"
  echo "GitHub是否有更新"
  tmp_script="$(mktemp)" || {
    echo -e "${gl_hong}GitHub更新检测失败${gl_bai}"
    return 1
  }
  if ! curl -fsSL --connect-timeout 3 --max-time 6 "$github_script" -o "$tmp_script"; then
    rm -f "$tmp_script"
    echo -e "${gl_hong}GitHub更新检测失败${gl_bai}"
    return 1
  fi
  remote_version="$(grep -m1 -E '^[[:space:]]*sh_v="[^"]+"' "$tmp_script" 2>/dev/null | sed -E 's/^[[:space:]]*sh_v="([^"]+)".*/\1/')"
  rm -f "$tmp_script"

  if [ -n "$remote_version" ] && [ "$remote_version" != "$sh_v" ]; then
    echo -e "${gl_hong}有新内容 请使用 00 更新${gl_bai}"
    return 0
  fi
  echo -e "${gl_lv}已是最新${gl_bai}"
  return 1
}
# ===== kejilion 主脚本更新检测逻辑 结束 =====


linux_panel() {
  while true; do
    clear
    # Docker 项按运行中容器检测；非 Docker 项沿用各自的安装/配置检测。
    declare -a installed_items=()
    # 一次读取容器名和镜像，供所有 Docker 项复用。
    local docker_container_list="" docker_container_records=""
    if command -v docker &>/dev/null; then
        docker_container_records="$(docker ps --filter status=running --format '{{.Names}}\t{{.Image}}' 2>/dev/null || true)"
        docker_container_list="$(printf '%s\n' "$docker_container_records" | cut -f1)"
    fi
    check_docker() {
        local num="$1"
        local container_name="$2"
        if [ -n "$docker_container_list" ] && echo "$docker_container_list" | grep -Fxq "$container_name"; then
            installed_items+=("$num")
        fi
    }
    check_path() {
        local num="$1"
        local path="$2"
        if [ -d "$path" ] || [ -f "$path" ]; then
            installed_items+=("$num")
        fi
    }
    check_cmd() {
        local num="$1"
        local cmd="$2"
        if command -v "$cmd" &>/dev/null; then
            installed_items+=("$num")
        fi
    }

    # 检测各项服务
    check_path "1" "/www/server/panel"
    if [ -d "/www/server/panel" ] && grep -q "aapanel" /www/server/panel/class/common.py 2>/dev/null; then installed_items+=("2"); fi
    check_cmd "3" "1pctl"
    check_docker "4" "npm"
    check_path "5" "/opt/nezha"
    check_docker "6" "webtop-ubuntu"
    check_path "7" "/opt/nezha/dashboard"
    check_docker "8" "qbittorrent"
    check_docker "9" "mailserver"
    check_docker "10" "rocketchat"
    check_docker "11" "zentao-server"
    check_docker "12" "qinglong"
    check_docker "13" "cloudreve"
    check_docker "14" "easyimage"
    check_docker "15" "emby"
    check_docker "16" "looking-glass"
    check_docker "17" "adguardhome"
    check_docker "18" "onlyoffice"
    check_docker "19" "safeline-mgt"
    check_docker "20" "portainer"
    check_docker "21" "vscode-web"
    check_docker "22" "uptime-kuma"
    check_docker "23" "memos"
    check_docker "24" "webtop"
    check_docker "25" "nextcloud-aio"
    check_docker "26" "qd"
    check_docker "27" "dockge"
    check_docker "28" "speedtest"
    check_docker "29" "searxng"
    check_docker "30" "photoprism"
    check_docker "31" "s-pdf"
    check_docker "32" "drawio"
    check_docker "33" "sun-panel"
    check_docker "34" "pingvin-share"
    check_docker "35" "moments"
    check_docker "36" "lobe-chat"
    check_docker "37" "myip"
    check_docker "38" "alist"
    check_docker "39" "bililive-go"
    check_docker "40" "windows"
    check_path "41" "/www/server/panel-haozi"
    # Vaultwarden 42/43/44/45 共用同一个容器名，按容器环境变量区分安装类型
    if [ -n "$docker_container_list" ] && echo "$docker_container_list" | grep -Fxq "vaultwarden"; then
        vaultwarden_env="$(docker inspect vaultwarden --format '{{range .Config.Env}}{{println .}}{{end}}' 2>/dev/null || true)"
        if echo "$vaultwarden_env" | grep -qx 'SIGNUPS_ALLOWED=false'; then
            if echo "$vaultwarden_env" | grep -q '^SMTP_HOST='; then
                installed_items+=("43")
            else
                installed_items+=("44")
            fi
        elif echo "$vaultwarden_env" | grep -q '^SMTP_HOST='; then
            installed_items+=("45")
        else
            installed_items+=("42")
        fi
    fi
    check_docker "46" "aria2-pro"
    check_docker "48" "nexterm"
    check_docker "49" "vaultwarden"
    check_docker "50" "moontv"
    check_path "51" "/home/docker/jiguang"
	check_docker "53" "nexterm"
    check_docker "54" "webssh"
    if /bin/systemctl list-unit-files openlist.service 2>/dev/null | grep -q '^openlist\.service'; then
        installed_items+=("55")
    fi
    check_docker "56" "umami"
    check_docker "57" "dify"
    check_cmd "58" "caddy"
    check_docker "59" "hbbs"
    check_docker "60" "hbbr"
    check_path "62" "/usr/local/x-ui"
    check_docker "63" "rustfs"
    check_docker "64" "seaweedfs"
    check_cmd "65" "caddydns"
    check_cmd "66" "wg"
    check_docker "67" "owncloud"
    check_docker "68" "m38u8"
    check_docker "69" "it-tools"
    check_docker "70" "pansou"
    check_docker "71" "zfile"
    # Discourse 官方 launcher 默认容器名为 app，按镜像识别，不能仅匹配通用名称 app。
    if printf '%s\n' "$docker_container_list" | grep -Fxq 'discourse' ||
       printf '%s\n' "$docker_container_records" | awk -F '\t' '
         $2 ~ /^local_discourse\/[^\/:@]+([:@].*)?$/ { found=1 }
         END { exit !found }
       '; then
        installed_items+=("72")
    fi
    check_docker "73" "matrix-synapse-1"
    check_docker "74" "mattermost-mattermost-1"
    check_docker "75" "certimate"
    # 77/78 共用 Mailcow 部署；仅运行中的容器标绿，兼容 Compose v1/v2 容器名。
    if [ -n "$docker_container_list" ] && printf '%s\n' "$docker_container_list" | grep -Eq '^(mailcow|(((mailcow-dockerized|mailcowdockerized)[-_])?((nginx|postfix|dovecot|sogo|mysql|redis|rspamd|acme|php-fpm|watchdog|unbound|clamd|olefy|memcached|netfilter|dockerapi)-mailcow))([-_][0-9]+)?)$'; then
        installed_items+=("77" "78")
    fi
	check_docker "79" "nexterm"
    check_docker "84" "hitokoto"
    check_docker "85" "openlist-api-server"
    check_docker "86" "backrest"
    check_docker "87" "openlist"
    check_docker "88" "minio"
    check_docker "89" "nezha-dashboard"
    check_docker "90" "btc"
    check_docker "91" "chrome"
    check_docker "92" "cli-proxy-api"
    check_docker "93" "sub2api"
    check_path "94" "/root/.openclaw"
    check_docker "95" "open-webui"
    if [ -f "/home/myip.sh" ] || [ -f "/home/myip_db.txt" ] || crontab -l 2>/dev/null | grep -Fq "/home/myip.sh"; then
        installed_items+=("97")
    fi
    if [ -f "/home/jiancegoogle-telegram.sh" ] ||        [ -f "/home/jiancegoogle-Resend-email.sh" ] ||        [ -f "/home/jiancegoogle-smtp-email.sh" ] ||        [ -f "/home/jiancegoogle-qita-email.sh" ] ||        [ -f "/home/jiancegoogle-jingweidu-telegram.sh" ] ||        [ -f "/home/jiancegoogle-jingweidu-Resend-email.sh" ] ||        [ -f "/home/jiancegoogle-jingweidu-smtp-email.sh" ] ||        [ -f "/home/jiancegoogle-jingweidu-qita-email.sh" ] ||        crontab -l 2>/dev/null | grep -Eq 'jiancegoogle-(telegram|Resend-email|smtp-email|qita-email|jingweidu-telegram|jingweidu-Resend-email|jingweidu-smtp-email|jingweidu-qita-email)\.sh'; then
        installed_items+=("96")
    fi
    check_docker "98" "chromium"
    check_path "99" "/root/.hermes"
    check_docker "100" "lobehub"
    # agent-ai 是备份工具：仅下载脚本不算安装，至少配置一个远程目标才标记。
    if [ -f "/root/yingyong/agent-ai.d/agent-ai.sh" ]; then
        local agent_ai_config
        for agent_ai_config in /root/yingyong/agent-ai.d/*.conf; do
            [ -f "$agent_ai_config" ] || continue
            if grep -Eq "^REMOTE_HOST=['\"]?[^'\"[:space:]]+" "$agent_ai_config" && \
               grep -Eq "^REMOTE_USER=['\"]?[^'\"[:space:]]+" "$agent_ai_config"; then
                installed_items+=("101")
                break
            fi
        done
    fi
    check_docker "102" "epusdt"
    if { [ -n "$docker_container_list" ] && echo "$docker_container_list" | grep -Eq '^(epay-nginx|epay-php|epay-mysql)$'; }; then
        installed_items+=("103")
    fi
    check_docker "104" "acg-faka-app"
    check_docker "105" "dujiao-next"
    check_docker "106" "bepusdt"

    # 990 只按真实启用证据标记已安装：live 规则已生效，或 systemd 持久化恢复服务已启用且规则文件存在。
    # 不再仅凭 crontab 标记，避免旧 @reboot 残留导致菜单显示已安装但实际未启用。
    if { iptables -S KJ_APP_ALLOW >/dev/null 2>&1 && iptables -S INPUT 2>/dev/null | grep -q -- '-j KJ_APP_ALLOW'; } || \
       { command -v systemctl >/dev/null 2>&1 && \
         systemctl is-enabled kj-990-port-whitelist.service >/dev/null 2>&1 && \
         [ -x /usr/local/sbin/kj-990-port-whitelist-restore.sh ] && \
         [ -s /etc/iptables/rules.v4 ] && grep -q 'KJ_APP_ALLOW' /etc/iptables/rules.v4 2>/dev/null; }; then
        installed_items+=("990")
    fi
    check_docker "991" "fail2ban"
    if ! printf '%s
' "${installed_items[@]}" | grep -qx "991"; then
        if [ -f "/home/docker/fail2ban/notify/ssh-login-telegram.sh" ] ||            [ -f "/home/docker/fail2ban/notify/ssh-Resend-email-smtp.sh" ] ||            [ -f "/home/docker/fail2ban/notify/ssh-smtp-email-smtp.sh" ] ||            [ -f "/home/docker/fail2ban/notify/ssh-login-pam-alert.sh" ] ||            crontab -l 2>/dev/null | grep -Eq 'ssh-login-telegram|ssh-Resend-email-smtp|ssh-smtp-email-smtp|ssh-qita-email-smtp|ssh-login-pam-alert'; then
            installed_items+=("991")
        fi
    fi

    # 1004/1005 按编号接在 991 后；仅检测真实定时任务，不以下载文件/启用标记代替。
    local backup_menu_cron
    backup_menu_cron="$(crontab -l 2>/dev/null | LC_ALL=C grep -Ev '^[[:space:]]*(#|$)' | LC_ALL=C grep -E '^([[:space:]]*[^#[:space:]]+[[:space:]]+){5}|^[[:space:]]*@(reboot|yearly|annually|monthly|weekly|daily|midnight|hourly)[[:space:]]+' || true)"
    if [ -f '/home/备份/beifen.sh' ] && printf '%s\n' "$backup_menu_cron" | grep -Eq '(^|[[:space:]])(/bin/bash[[:space:]]+|bash[[:space:]]+)?/home/备份/beifen\.sh([[:space:]]|$)'; then
        installed_items+=("1004")
    fi
    if printf '%s\n' "$backup_menu_cron" | grep -Eq '(^|[[:space:]])/root/yingyong/beifenhebing-(web|forum|generated|local-sync|local-keep)\.py[[:space:]]+(check|scheduled-run)([[:space:]]|$)'; then
        installed_items+=("1005")
    fi

    panel_item_installed() {
        local num="$1"
        printf '%s
' "${installed_items[@]}" | grep -qx "$num"
    }
    # 命中检测条件时整项变绿，否则保留原样；不设置黄色停止状态。
    panel_menu_item_green_if_installed() {
        local num="$1"
        local normal_text="$2"
        local installed_text="$3"
        if panel_item_installed "$num"; then
            printf "%b" "${gl_lv}${installed_text}${gl_bai}"
        else
            printf "%b" "$normal_text"
        fi
    }

    echo -e "▶ 面板工具"
    echo -e "${gl_kjlan}------------------------"
    echo -e "$(panel_menu_item_green_if_installed 1 "${gl_kjlan}1. ${gl_bai}宝塔面板官方版" "1. 宝塔面板官方版")\033[48G$(panel_menu_item_green_if_installed 2 "${gl_kjlan}2. ${gl_bai}aaPanel宝塔国际版" "2. aaPanel宝塔国际版")"
    echo -e "$(panel_menu_item_green_if_installed 3 "${gl_kjlan}3. ${gl_bai}1Panel新一代管理面板" "3. 1Panel新一代管理面板")\033[48G$(panel_menu_item_green_if_installed 4 "${gl_kjlan}4. ${gl_bai}NginxProxyManager可视化面板" "4. NginxProxyManager可视化面板")"
    echo -e "$(panel_menu_item_green_if_installed 5 "${gl_kjlan}5. ${gl_bai}哪吒探针备份与恢复" "5. 哪吒探针备份与恢复")\033[48G$(panel_menu_item_green_if_installed 6 "${gl_kjlan}6. ${gl_bai}Ubuntu远程桌面网页版3006端口" "6. Ubuntu远程桌面网页版3006端口")"
    echo -e "$(panel_menu_item_green_if_installed 7 "${gl_kjlan}7. ${gl_bai}哪吒探针VPS监控面板" "7. 哪吒探针VPS监控面板")\033[48G$(panel_menu_item_green_if_installed 8 "${gl_kjlan}8. ${gl_bai}QB离线BT磁力下载面板" "8. QB离线BT磁力下载面板")"
    echo -e "$(panel_menu_item_green_if_installed 9 "${gl_kjlan}9. ${gl_bai}Poste.io邮件服务器程序" "9. Poste.io邮件服务器程序")\033[48G$(panel_menu_item_green_if_installed 10 "${gl_kjlan}10. ${gl_bai}RocketChat多人在线聊天系统" "10. RocketChat多人在线聊天系统")"
    echo -e "${gl_kjlan}------------------------"
    echo -e "$(panel_menu_item_green_if_installed 11 "${gl_kjlan}11. ${gl_bai}禅道项目管理软件" "11. 禅道项目管理软件")\033[48G$(panel_menu_item_green_if_installed 12 "${gl_kjlan}12. ${gl_bai}青龙面板定时任务管理平台" "12. 青龙面板定时任务管理平台")"
    echo -e "$(panel_menu_item_green_if_installed 13 "${gl_kjlan}13. ${gl_bai}Cloudreve网盘 ${gl_huang}★${gl_bai}" "13. Cloudreve网盘 ★")\033[48G$(panel_menu_item_green_if_installed 14 "${gl_kjlan}14. ${gl_bai}简单图床图片管理程序" "14. 简单图床图片管理程序")"
    echo -e "$(panel_menu_item_green_if_installed 15 "${gl_kjlan}15. ${gl_bai}emby多媒体管理系统" "15. emby多媒体管理系统")\033[48G$(panel_menu_item_green_if_installed 16 "${gl_kjlan}16. ${gl_bai}Speedtest测速面板" "16. Speedtest测速面板")"
    echo -e "$(panel_menu_item_green_if_installed 17 "${gl_kjlan}17. ${gl_bai}AdGuardHome去广告软件" "17. AdGuardHome去广告软件")\033[48G$(panel_menu_item_green_if_installed 18 "${gl_kjlan}18. ${gl_bai}onlyoffice在线办公OFFICE" "18. onlyoffice在线办公OFFICE")"
    echo -e "$(panel_menu_item_green_if_installed 19 "${gl_kjlan}19. ${gl_bai}雷池WAF防火墙面板" "19. 雷池WAF防火墙面板")\033[48G$(panel_menu_item_green_if_installed 20 "${gl_kjlan}20. ${gl_bai}portainer容器管理面板" "20. portainer容器管理面板")"
    echo -e "${gl_kjlan}------------------------"
    echo -e "$(panel_menu_item_green_if_installed 21 "${gl_kjlan}21. ${gl_bai}VScode网页版" "21. VScode网页版")\033[48G$(panel_menu_item_green_if_installed 22 "${gl_kjlan}22. ${gl_bai}UptimeKuma监控工具" "22. UptimeKuma监控工具")"
    echo -e "$(panel_menu_item_green_if_installed 23 "${gl_kjlan}23. ${gl_bai}Memos网页备忘录" "23. Memos网页备忘录")\033[48G$(panel_menu_item_green_if_installed 24 "${gl_kjlan}24. ${gl_bai}Webtop远程桌面   用6号或者99 ${gl_huang}★${gl_bai}" "24. Webtop远程桌面   用6号或者99 ★")"
    echo -e "$(panel_menu_item_green_if_installed 25 "${gl_kjlan}25. ${gl_bai}Nextcloud网盘" "25. Nextcloud网盘")\033[48G$(panel_menu_item_green_if_installed 26 "${gl_kjlan}26. ${gl_bai}QD-Today定时任务管理框架" "26. QD-Today定时任务管理框架")"
    echo -e "$(panel_menu_item_green_if_installed 27 "${gl_kjlan}27. ${gl_bai}Dockge容器堆栈管理面板" "27. Dockge容器堆栈管理面板")\033[48G$(panel_menu_item_green_if_installed 28 "${gl_kjlan}28. ${gl_bai}LibreSpeed测速工具" "28. LibreSpeed测速工具")"
    echo -e "$(panel_menu_item_green_if_installed 29 "${gl_kjlan}29. ${gl_bai}searxng聚合搜索站 ${gl_huang}★${gl_bai}" "29. searxng聚合搜索站 ★")\033[48G$(panel_menu_item_green_if_installed 30 "${gl_kjlan}30. ${gl_bai}PhotoPrism私有相册系统" "30. PhotoPrism私有相册系统")"
    echo -e "${gl_kjlan}------------------------"
    echo -e "$(panel_menu_item_green_if_installed 31 "${gl_kjlan}31. ${gl_bai}StirlingPDF工具大全" "31. StirlingPDF工具大全")\033[48G$(panel_menu_item_green_if_installed 32 "${gl_kjlan}32. ${gl_bai}drawio免费的在线图表软件 ${gl_huang}★${gl_bai}" "32. drawio免费的在线图表软件 ★")"
    echo -e "$(panel_menu_item_green_if_installed 33 "${gl_kjlan}33. ${gl_bai}Sun-Panel导航面板" "33. Sun-Panel导航面板")\033[48G$(panel_menu_item_green_if_installed 34 "${gl_kjlan}34. ${gl_bai}Pingvin-Share文件分享平台" "34. Pingvin-Share文件分享平台")"
    echo -e "$(panel_menu_item_green_if_installed 35 "${gl_kjlan}35. ${gl_bai}极简朋友圈" "35. 极简朋友圈")\033[48G$(panel_menu_item_green_if_installed 36 "${gl_kjlan}36. ${gl_bai}LobeChatAI聊天聚合网站" "36. LobeChatAI聊天聚合网站")"
    echo -e "$(panel_menu_item_green_if_installed 37 "${gl_kjlan}37. ${gl_bai}MyIP工具箱 ${gl_huang}★${gl_bai}" "37. MyIP工具箱 ★")\033[48G$(panel_menu_item_green_if_installed 38 "${gl_kjlan}38. ${gl_bai}小雅alist全家桶" "38. 小雅alist全家桶")"
    echo -e "$(panel_menu_item_green_if_installed 39 "${gl_kjlan}39. ${gl_bai}Bililive直播录制工具" "39. Bililive直播录制工具")\033[48G$(panel_menu_item_green_if_installed 40 "${gl_kjlan}40. ${gl_bai}远程Windows11" "40. 远程Windows11")"
    echo -e "${gl_kjlan}------------------------"
    echo -e "$(panel_menu_item_green_if_installed 41 "${gl_kjlan}41. ${gl_bai}耗子管理面板" "41. 耗子管理面板")\033[48G$(panel_menu_item_green_if_installed 42 "${gl_kjlan}42. ${gl_bai}vaultwarden(可以注册)" "42. vaultwarden(可以注册)")"
    echo -e "$(panel_menu_item_green_if_installed 43 "${gl_kjlan}43. ${gl_bai}vaultwarden(禁止注册SMTP设置)" "43. vaultwarden(禁止注册SMTP设置)")\033[48G$(panel_menu_item_green_if_installed 44 "${gl_kjlan}44. ${gl_bai}vaultwarden(禁止注册)" "44. vaultwarden(禁止注册)")"
    echo -e "$(panel_menu_item_green_if_installed 45 "${gl_kjlan}45. ${gl_bai}vaultwarden(注册SMTP设置)" "45. vaultwarden(注册SMTP设置)")\033[48G$(panel_menu_item_green_if_installed 46 "${gl_kjlan}46. ${gl_bai}Aria2离线下载" "46. Aria2离线下载")"
    echo -e "$(panel_menu_item_green_if_installed 47 "${gl_kjlan}47. ${gl_bai}Cloudreve网盘" "47. Cloudreve网盘")\033[48G$(panel_menu_item_green_if_installed 48 "${gl_kjlan}48. ${gl_bai}编译部署ssh Nexterm  用53 79" "48. 编译部署ssh Nexterm  用53 79")"
    echo -e "$(panel_menu_item_green_if_installed 49 "${gl_kjlan}49. ${gl_bai}vaultwarden完整脚本 ${gl_huang}★${gl_bai}" "49. vaultwarden完整脚本★")\033[48G$(panel_menu_item_green_if_installed 50 "${gl_kjlan}50. ${gl_bai}MoonTV" "50. MoonTV")"
    echo -e "${gl_kjlan}------------------------"
    echo -e "$(panel_menu_item_green_if_installed 51 "${gl_kjlan}51. ${gl_bai}极光面板" "51. 极光面板")\033[48G$(panel_menu_item_green_if_installed 52 "${gl_kjlan}52. ${gl_bai}emby安装" "52. emby安装")"
    echo -e "$(panel_menu_item_green_if_installed 53 "${gl_kjlan}53. ${gl_bai}NextermSSH链接 48 79${gl_huang}★${gl_bai}" "53. NextermSSH链接 48 79★")\033[48G$(panel_menu_item_green_if_installed 54 "${gl_kjlan}54. ${gl_bai}webssh ${gl_huang}★${gl_bai}" "54. webssh ★")"
    echo -e "$(panel_menu_item_green_if_installed 55 "${gl_kjlan}55. ${gl_bai}安装包openlist4.0.8 87 号" "55. 安装包openlist4.0.8 ★")\033[48G$(panel_menu_item_green_if_installed 56 "${gl_kjlan}56. ${gl_bai}umami网站流量统计系统" "56. umami网站流量统计系统")"
    echo -e "$(panel_menu_item_green_if_installed 57 "${gl_kjlan}57. ${gl_bai}dify安装 ${gl_huang}★${gl_bai}" "57. dify安装 ★")\033[48G$(panel_menu_item_green_if_installed 58 "${gl_kjlan}58. ${gl_bai}安装caddy（DNS版使用65）" "58. 安装caddy（DNS版使用65）")"
    echo -e "$(panel_menu_item_green_if_installed 59 "${gl_kjlan}59. ${gl_bai}docker安装rustdesk服务端 ${gl_huang}★${gl_bai}" "59. docker安装rustdesk服务端 ★")\033[48G$(panel_menu_item_green_if_installed 60 "${gl_kjlan}60. ${gl_bai}docker安装rustdesk中继端" "60. docker安装rustdesk中继端")"
    echo -e "${gl_kjlan}------------------------"
    echo -e "$(panel_menu_item_green_if_installed 61 "${gl_kjlan}61. ${gl_bai}安装rustdesk远程桌面 ${gl_huang}★${gl_bai}" "61. 安装rustdesk远程桌面 ★")\033[48G$(panel_menu_item_green_if_installed 62 "${gl_kjlan}62. ${gl_bai}安装x-ui" "62. 安装x-ui")"
    echo -e "$(panel_menu_item_green_if_installed 63 "${gl_kjlan}63. ${gl_bai}安装rustfs对象存储推荐 ${gl_huang}★${gl_bai}" "63. 安装rustfs对象存储推荐 ★")\033[48G$(panel_menu_item_green_if_installed 64 "${gl_kjlan}64. ${gl_bai}安装seaweedfs对象存储" "64. 安装seaweedfs对象存储")"
    echo -e "$(panel_menu_item_green_if_installed 65 "${gl_kjlan}65. ${gl_bai}安装caddy DNS版（官方版使用58） ${gl_huang}★${gl_bai}" "65. 安装caddy DNS版（官方版使用58） ★")\033[48G$(panel_menu_item_green_if_installed 66 "${gl_kjlan}66. ${gl_bai}WireGuard内网HTTPS中转" "66. WireGuard内网HTTPS中转")"
    echo -e "$(panel_menu_item_green_if_installed 67 "${gl_kjlan}67. ${gl_bai}ownCloud网盘安装 ${gl_huang}★${gl_bai}" "67. ownCloud网盘安装 ★")\033[48G$(panel_menu_item_green_if_installed 68 "${gl_kjlan}68. ${gl_bai}安装M38u8安装完成使用58添加反代" "68. 安装M38u8安装完成使用58添加反代")"
    echo -e "$(panel_menu_item_green_if_installed 69 "${gl_kjlan}69. ${gl_bai}it-tools工具箱 ${gl_huang}★${gl_bai}" "69. it-tools工具箱 ★")\033[48G$(panel_menu_item_green_if_installed 70 "${gl_kjlan}70. ${gl_bai}安装盘搜" "70. 安装盘搜")"
    echo -e "${gl_kjlan}------------------------"
    echo -e "$(panel_menu_item_green_if_installed 71 "${gl_kjlan}71. ${gl_bai}安装zfile网盘 ${gl_huang}★${gl_bai}" "71. 安装zfile网盘 ★")\033[48G$(panel_menu_item_green_if_installed 72 "${gl_kjlan}72. ${gl_bai}安装Discourse论坛" "72. 安装Discourse论坛")"
    echo -e "$(panel_menu_item_green_if_installed 73 "${gl_kjlan}73. ${gl_bai}安装Matrix加密聊天 ${gl_huang}★${gl_bai}" "73. 安装Matrix加密聊天 ★")\033[48G$(panel_menu_item_green_if_installed 74 "${gl_kjlan}74. ${gl_bai}Mattermost团队协作聊天" "74. Mattermost团队协作聊天")"
    echo -e "$(panel_menu_item_green_if_installed 75 "${gl_kjlan}75. ${gl_bai}Certimate 证书管理 ${gl_huang}★${gl_bai}" "75. Certimate 证书管理 ★")\033[48G$(panel_menu_item_green_if_installed 76 "${gl_kjlan}76. ${gl_bai}vaultwarden管理员禁止注册 ${gl_huang}★${gl_bai}" "76. vaultwarden管理员禁止注册 ★")"
    echo -e "$(panel_menu_item_green_if_installed 77 "${gl_kjlan}77. ${gl_bai}邮箱caddy与nginx都可用 ${gl_huang}★${gl_bai}" "77. 邮箱caddy与nginx都可用 ★")\033[48G$(panel_menu_item_green_if_installed 78 "${gl_kjlan}78. ${gl_bai}Caddy安装mailcow邮箱 ${gl_huang}★${gl_bai}" "78. Caddy安装mailcow邮箱 ★")"
    echo -e "$(panel_menu_item_green_if_installed 79 "${gl_kjlan}79. ${gl_bai}自编译ssh Nexterm 48 用53${gl_huang}★${gl_bai}" "79. 自编译ssh Nexterm 48 用53★")\033[48G$(panel_menu_item_green_if_installed 80 "${gl_kjlan}80. ${gl_bai}自编译导航Sun-Panel ${gl_huang}★${gl_bai}" "80. 自编译导航Sun-Panel ★")"
    echo -e "${gl_kjlan}------------------------"
    echo -e "$(panel_menu_item_green_if_installed 81 "${gl_kjlan}81. ${gl_bai}Sun-Panel压缩包安装33docker ${gl_huang}★${gl_bai}" "81. Sun-Panel压缩包安装33docker ★")\033[48G$(panel_menu_item_green_if_installed 82 "${gl_kjlan}82. ${gl_bai}Backrest安装包 86 docker安装 ${gl_huang}★${gl_bai}" "82. Backrest安装包 86 docker安装 ★")"
    echo -e "$(panel_menu_item_green_if_installed 83 "${gl_kjlan}83. ${gl_bai}自编译caddy-dns ${gl_huang}★${gl_bai}" "83. 自编译caddy-dns ★")\033[48G$(panel_menu_item_green_if_installed 84 "${gl_kjlan}84. ${gl_bai}Hitokoto API (一言)  ${gl_huang}★${gl_bai}" "84. Hitokoto API (一言)  ★")"
    echo -e "$(panel_menu_item_green_if_installed 85 "${gl_kjlan}85. ${gl_bai}OpenList网盘授权 ${gl_huang}★${gl_bai}" "85. OpenList网盘授权 ★")\033[48G$(panel_menu_item_green_if_installed 86 "${gl_kjlan}86. ${gl_bai}docker安装Backrest 资源备份 ${gl_huang}★${gl_bai}" "86. docker安装Backrest 资源备份 ★")"
    echo -e "$(panel_menu_item_green_if_installed 87 "${gl_kjlan}87. ${gl_bai}docker安装openlist ${gl_huang}★${gl_bai}" "87. docker安装openlist ★")\033[48G$(panel_menu_item_green_if_installed 88 "${gl_kjlan}88. ${gl_bai}自编译minio ${gl_huang}★${gl_bai}" "88. 自编译minio ★")"
    echo -e "$(panel_menu_item_green_if_installed 89 "${gl_kjlan}89. ${gl_bai}自编译docker安装哪吒v2官方7号 ${gl_huang}★${gl_bai}" "89. 自编译docker安装哪吒v2官方7号 ★")\033[48G$(panel_menu_item_green_if_installed 90 "${gl_kjlan}90. ${gl_bai}BTC安装 ${gl_huang}★${gl_bai}" "90. BTC安装 ★")"
    echo -e "${gl_kjlan}------------------------"
    echo -e "$(panel_menu_item_green_if_installed 91 "${gl_kjlan}91. ${gl_bai}自动进行谷歌浏览 ${gl_huang}★${gl_bai}" "91. 自动进行谷歌浏览 ★")\033[48G$(panel_menu_item_green_if_installed 92 "${gl_kjlan}92. ${gl_bai}CLIProxyAPI ${gl_huang}★${gl_bai}" "92. CLIProxyAPI ★")"
    echo -e "$(panel_menu_item_green_if_installed 93 "${gl_kjlan}93. ${gl_bai}Sub2API ${gl_huang}★${gl_bai}" "93. Sub2API ★")\033[48G$(panel_menu_item_green_if_installed 94 "${gl_kjlan}94. ${gl_bai}Openclaw ${gl_huang}★${gl_bai}" "94. Openclaw ★")"
    echo -e "$(panel_menu_item_green_if_installed 95 "${gl_kjlan}95. ${gl_bai}Open WebUI ${gl_huang}★${gl_bai}" "95. Open WebUI ★")\033[48G$(panel_menu_item_green_if_installed 96 "${gl_kjlan}96. ${gl_bai}Google检测" "96. Google检测")"
    echo -e "$(panel_menu_item_green_if_installed 97 "${gl_kjlan}97. ${gl_bai}IP白名单模式配置列表" "97. IP白名单模式配置列表")\033[48G$(panel_menu_item_green_if_installed 98 "${gl_kjlan}98. ${gl_bai}安装Google" "98. 安装Google")"
    echo -e "$(panel_menu_item_green_if_installed 99 "${gl_kjlan}99. ${gl_bai}Hermes机器人爱马仕" "99. Hermes机器人爱马仕")\033[48G$(panel_menu_item_green_if_installed 100 "${gl_kjlan}100. ${gl_bai}lobehub安装webai" "100. lobehub安装webai")"
    echo -e "${gl_kjlan}------------------------"
    echo -e "$(panel_menu_item_green_if_installed 101 "${gl_kjlan}101. ${gl_bai}agent-ai备份" "101. agent-ai备份")\033[48G$(panel_menu_item_green_if_installed 102 "${gl_kjlan}102. ${gl_bai}加密支付GMPay 又名 epusdt ${gl_huang}★${gl_bai}" "102. 加密支付GMPay 又名 epusdt ★")"
    echo -e "$(panel_menu_item_green_if_installed 103 "${gl_kjlan}103. ${gl_bai}易支付Epay ${gl_huang}★${gl_bai}" "103. 易支付Epay ★")\033[48G$(panel_menu_item_green_if_installed 104 "${gl_kjlan}104. ${gl_bai}异次元发卡" "104. 异次元发卡")"
    echo -e "$(panel_menu_item_green_if_installed 105 "${gl_kjlan}105. ${gl_bai}独角兽发卡 ${gl_huang}★${gl_bai}" "105. 独角兽发卡 ★")\033[48G$(panel_menu_item_green_if_installed 106 "${gl_kjlan}106. ${gl_bai}加密支付bepusdt" "106. 加密支付bepusdt")"
    echo -e "${gl_kjlan}------------------------"
    echo -e "$(panel_menu_item_green_if_installed 990 "${gl_kjlan}990. ${gl_bai}安装的应用以及应用端口" "990. 安装的应用以及应用端口")\033[48G$(panel_menu_item_green_if_installed 991 "${gl_kjlan}991. ${gl_bai}Fail2Ban SSH防暴力破解 ${gl_huang}★${gl_bai}" "991. Fail2Ban SSH防暴力破解 ★")"
    echo -e "${gl_kjlan}------------------------"
    echo -e "${gl_kjlan}996. ${gl_bai}CDN安装 ${gl_huang}★${gl_bai}\033[48G${gl_kjlan}997. ${gl_bai}PVE开小鸡面板"
    echo -e "${gl_kjlan}998. ${gl_bai}CDN迁移恢复 ${gl_huang}★${gl_bai}\033[48G${gl_kjlan}999. ${gl_bai}Webtop镜像版本管理 ${gl_huang}★${gl_bai}"
    echo -e "${gl_kjlan}1000. ${gl_bai}fnOS 系统重装 ${gl_huang}★${gl_bai}\033[48G${gl_kjlan}1001. ${gl_bai}主备容灾管理系统 ${gl_huang}★${gl_bai}"
    echo -e "${gl_kjlan}1002. ${gl_bai}win10长期服务版 ${gl_huang}★${gl_bai}\033[48G${gl_kjlan}1003. ${gl_bai}传送文件 ${gl_huang}★${gl_bai}"
    echo -e "$(panel_menu_item_green_if_installed 1004 "${gl_kjlan}1004. ${gl_bai}下载备份清理脚本 ${gl_huang}★${gl_bai}" "1004. 下载备份清理脚本 ★")\033[48G$(panel_menu_item_green_if_installed 1005 "${gl_kjlan}1005. ${gl_bai}网站论坛与其他备份合并 ${gl_huang}★${gl_bai}" "1005. 网站论坛与其他备份合并 ★")"
    echo -e "${gl_kjlan}------------------------"
    echo -e "${gl_kjlan}91自编译有48.80.83.84.85.86.87.88.89"
    echo -e "${gl_kjlan}0.   ${gl_bai}返回主菜单"
    echo -e "${gl_kjlan}------------------------${gl_bai}"
    
    # 打印重要项目固定提醒：已安装黄色，未安装红色
    local important_line=""
    local important_item=""
    local important_colored=""
    for important_item in 96 990 991; do
        if printf '%s
' "${installed_items[@]}" | grep -qx "$important_item"; then
            important_colored="${gl_huang}${important_item}${gl_bai}"
        else
            important_colored="${gl_hong}${important_item}${gl_bai}"
        fi
        if [ -z "$important_line" ]; then
            important_line="$important_colored"
        else
            important_line="$important_line $important_colored"
        fi
    done
    echo -e "${gl_kjlan}重要项目长显示（已安装显示为黄色）：${gl_bai}${important_line}"
    echo -e "${gl_kjlan}------------------------${gl_bai}"

    # 打印已安装的项目列表并自动折行输出
    if [ ${#installed_items[@]} -eq 0 ]; then
        echo -e "${gl_kjlan}已安装：无${gl_bai}"
    else
        echo -e -n "${gl_kjlan}已安装：${gl_bai}"
        local line=""
        local count=0
        local colored_item=""
        for item in "${installed_items[@]}"; do
            case "$item" in
                5|96|990|991)
                    colored_item="${gl_huang}${item}${gl_bai}"
                    ;;
                *)
                    colored_item="${gl_lv}${item}${gl_bai}"
                    ;;
            esac
            if [ $count -eq 0 ]; then
                line="$colored_item"
            else
                line="$line $colored_item"
            fi
            count=$((count + 1))
            if [ $((count % 12)) -eq 0 ]; then
                echo -e "$line"
                line=""
                count=0
            fi
        done
        if [ -n "$line" ]; then
            echo -e "$line"
        fi
    fi
    echo -e "${gl_kjlan}------------------------${gl_bai}"
    read -e -p "请输入你的选择: " sub_choice

    case $sub_choice in
      1)

      lujing="[ -d "/www/server/panel" ]"
      panelname="宝塔面板"

      gongneng1="bt"
      gongneng1_1=""
      gongneng2="curl -o bt-uninstall.sh http://download.bt.cn/install/bt-uninstall.sh > /dev/null 2>&1 && chmod +x bt-uninstall.sh && ./bt-uninstall.sh"
      gongneng2_1="chmod +x bt-uninstall.sh"
      gongneng2_2="./bt-uninstall.sh"

      panelurl="https://www.bt.cn/new/index.html"


      centos_mingling="wget -O install.sh https://download.bt.cn/install/install_6.0.sh"
      centos_mingling2="sh install.sh ed8484bec"

      ubuntu_mingling="wget -O install.sh https://download.bt.cn/install/install-ubuntu_6.0.sh"
      ubuntu_mingling2="bash install.sh ed8484bec"

      install_panel



        ;;
      2)

      lujing="[ -d "/www/server/panel" ]"
      panelname="aapanel"

      gongneng1="bt"
      gongneng1_1=""
      gongneng2="curl -o bt-uninstall.sh http://download.bt.cn/install/bt-uninstall.sh > /dev/null 2>&1 && chmod +x bt-uninstall.sh && ./bt-uninstall.sh"
      gongneng2_1="chmod +x bt-uninstall.sh"
      gongneng2_2="./bt-uninstall.sh"

      panelurl="https://www.aapanel.com/new/index.html"

      centos_mingling="wget -O install.sh http://www.aapanel.com/script/install_6.0_en.sh"
      centos_mingling2="bash install.sh aapanel"

      ubuntu_mingling="wget -O install.sh http://www.aapanel.com/script/install-ubuntu_6.0_en.sh"
      ubuntu_mingling2="bash install.sh aapanel"

      install_panel

        ;;
      3)

      lujing="command -v 1pctl > /dev/null 2>&1 "
      panelname="1Panel"

      gongneng1="1pctl user-info"
      gongneng1_1="1pctl update password"
      gongneng2="1pctl uninstall"
      gongneng2_1=""
      gongneng2_2=""

      panelurl="https://1panel.cn/"


      centos_mingling="curl -sSL https://resource.fit2cloud.com/1panel/package/quick_start.sh -o quick_start.sh"
      centos_mingling2="sh quick_start.sh"

      ubuntu_mingling="curl -sSL https://resource.fit2cloud.com/1panel/package/quick_start.sh -o quick_start.sh"
      ubuntu_mingling2="bash quick_start.sh"

      install_panel

        ;;
      4)

      docker_name="npm"
      docker_img="jc21/nginx-proxy-manager:latest"
      docker_port=81
      docker_rum="docker run -d \
              --name=$docker_name \
              -p 80:80 \
              -p 81:$docker_port \
              -p 443:443 \
              -v /home/docker/npm/data:/data \
              -v /home/docker/npm/letsencrypt:/etc/letsencrypt \
              --restart=always \
              $docker_img"
      docker_describe="如果您已经安装了其他面板工具或者LDNMP建站环境，建议先卸载，再安装npm！"
      docker_url="官网介绍: https://nginxproxymanager.com/"
      docker_use="echo \"初始用户名: admin@example.com\""
      docker_passwd="echo \"初始密码: changeme\""

      docker_app

        ;;


5)
  clear
  send_stats "哪吒监控管理"

  while true; do
    clear
    echo -e "${CYAN}=================================================${NC}"
    echo "哪吒监控管理"
    echo "开源、轻量、易用的服务器监控与运维工具"
    echo "开源地址"
    echo "https://github.com/nezhahq/nezha"
    echo -e "${CYAN}=================================================${NC}"
    echo "1. 安装 / 更新哪吒"
    echo "2. 二进制备份与恢复"
    echo "------------------------"
    echo "3. docker安装面板"
    echo "------------------------"
    echo "0. 退出"
    echo "------------------------"

    read -e -p "输入你的选择: " choice

    case $choice in

      1)
        # 安装 / 更新
        curl -L https://raw.githubusercontent.com/zaixiangjian/nezhav0/refs/heads/v0/install.sh -o nezha.sh
        chmod +x nezha.sh
        sudo bash ./nezha.sh
        ;;

      2)
        echo "▶️ 二进制哪吒面板安装..."
        run_local_first_app_script "▶️ 安装二进制哪吒面板..." "/root/yingyong/erjinzhinezhav0.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/ai/erjinzhinezhav0.sh"
        echo "✅ 二进制哪吒面板安装完成..."
        ;;

      3)
        echo "▶️ 正在启动哪吒docker安装..."
        run_local_first_app_script "▶️ 安装哪吒docker版..." "/root/yingyong/dockernezhav0.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/ai/dockernezhav0.sh"
        echo "✅ 哪吒docker安装完成..."
        ;;

      0)
        break
        ;;

      *)
        echo "无效选项"
        sleep 1
        ;;
    esac

    read -n 1 -s -r -p "按任意键继续..."
  done
  ;;


    6)
      docker_name="webtop-ubuntu"
      docker_img="lscr.io/linuxserver/webtop:ubuntu-kde"
      docker_port=3006
      docker_dir="/home/docker/webtop"

      clear
      echo "------------------------"
      echo "1. 安装"
      echo "2. 备份"
      echo "3. 卸载"
      echo "4. 恢复最新备份"
      echo "------------------------"
      echo "0. 返回上一级"
      echo "------------------------"
      echo -n "请输入你的选择: "
      read sub_choice

      case "$sub_choice" in
        1)
          # 生成随机18位密码
          random_passwd=$(tr -dc 'A-Za-z0-9' </dev/urandom | head -c 18)

          docker_rum="docker run -d \
              --name=webtop-ubuntu \
              --security-opt seccomp=unconfined \
              -e PUID=1000 \
              -e PGID=1000 \
              -e TZ=Asia/Shanghai \
              -e LC_ALL=zh_CN.UTF-8 \
              -e CUSTOM_USER=admin \
              -e PASSWORD=$random_passwd \
              -e SUBFOLDER=/ \
              -e TITLE=我的网站目录 \
              -p $docker_port:3000 \
              -v $docker_dir/data:/config \
              -v $docker_dir/Downloads:/home/abc/Downloads \
              --shm-size=\"1gb\" \
              --restart unless-stopped \
              $docker_img"

          # 启动容器
          eval "$docker_rum"

          echo ""
          echo "$docker_name 已安装 ✅"
          echo "webtop基于Ubuntu的容器，包含官方支持的完整桌面环境，可通过任何现代 Web 浏览器访问"
          echo "官网介绍: https://docs.linuxserver.io/images/docker-webtop/"
          echo ""
          echo "访问地址:"
          echo "http://$(curl -s ipv4.ip.sb):$docker_port"
          echo "http://[$(curl -s ipv6.ip.sb)]:$docker_port"
          echo ""
          echo "用户名: admin"
          echo "密码: $random_passwd"
          echo "⚠️ 此密码仅显示一次，请妥善保存！"
          ;;
        2)
          echo "正在备份 Webtop 数据..."
          backup_file="/home/docker/webtop_backup_$(date +%F_%H%M%S).tar.gz"
          tar -czvf "$backup_file" -C /home/docker webtop
          if [ $? -eq 0 ]; then
            echo "备份完成 ✅"
            echo "备份文件: $backup_file"
          else
            echo "⚠️ 备份失败"
          fi
          ;;
        3)
          echo "正在停止并删除容器 $docker_name ..."
          docker stop $docker_name >/dev/null 2>&1
          docker rm $docker_name >/dev/null 2>&1

          if [ $? -eq 0 ]; then
            echo "容器已成功删除 ✅"
          else
            echo "⚠️ 容器不存在或删除失败"
          fi

          echo "正在删除本地目录 $docker_dir ..."
          if [ -d "$docker_dir" ]; then
            rm -rf "$docker_dir"
            echo "目录已删除 ✅"
          else
            echo "⚠️ 本地目录不存在或已被删除"
          fi

          echo "Webtop 容器及数据已卸载完成 ✅"
          ;;
        4)
          echo "正在查找最新的备份文件..."
          latest_backup=$(ls -t /home/docker/webtop_backup_*.tar.gz 2>/dev/null | head -n 1)

          if [ -z "$latest_backup" ]; then
            echo "⚠️ 未找到任何备份文件"
          else
            echo "找到备份文件: $latest_backup"
            echo "正在恢复备份..."

            # 停止容器
            docker stop $docker_name >/dev/null 2>&1

            # 删除原数据
            rm -rf "$docker_dir"

            # 解压备份
            tar -xzvf "$latest_backup" -C /home/docker

            # 重启容器
            docker restart $docker_name >/dev/null 2>&1

            if [ $? -eq 0 ]; then
              echo "恢复并重启容器成功 ✅"
            else
              echo "⚠️ 恢复失败或容器启动失败"
            fi
          fi
          ;;
        0)
          echo "返回上一级菜单..."
          ;;
        *)
          echo "无效选项，请重新输入！"
          ;;
      esac
      ;;




      7)
      clear
      send_stats "搭建哪吒"
      while true; do
        clear
        echo "哪吒监控管理"
        echo "开源、轻量、易用的服务器监控与运维工具"
        echo "视频介绍: https://www.bilibili.com/video/BV1wv421C71t?t=0.1"
        echo "------------------------"
        echo "1. 使用           0. 返回上一级"
        echo "=============================="
        echo "⚠️ 使用5号配置进行备份与恢复配置 ⚠️"
        echo "=============================="
        read -e -p "输入你的选择: " choice

        case $choice in
          1)
            curl -L https://raw.githubusercontent.com/zaixiangjian/nezhav0/refs/heads/v0/install.sh -o nezha.sh && chmod +x nezha.sh && sudo ./nezha.sh
            ;;
          0)
            break
            ;;
          *)
            break
            ;;

        esac
        break_end
      done
        ;;

      8)

      docker_name="qbittorrent"
      docker_img="lscr.io/linuxserver/qbittorrent:latest"
      docker_port=8081
      docker_rum="docker run -d \
                  --name=qbittorrent \
                  -e PUID=1000 \
                  -e PGID=1000 \
                  -e TZ=Etc/UTC \
                  -e WEBUI_PORT=8081 \
                  -p 8081:8081 \
                  -p 6881:6881 \
                  -p 6881:6881/udp \
                  -v /home/docker/qbittorrent/config:/config \
                  -v /home/docker/qbittorrent/downloads:/downloads \
                  --restart unless-stopped \
                  lscr.io/linuxserver/qbittorrent:latest"
      docker_describe="qbittorrent离线BT磁力下载服务"
      docker_url="官网介绍: https://hub.docker.com/r/linuxserver/qbittorrent"
      docker_use="sleep 3"
      docker_passwd="docker logs qbittorrent"

      docker_app

        ;;

      9)
      send_stats "搭建邮局"
      clear
      install telnet
      docker_name="mailserver"
      while true; do
        check_docker_app

        clear
        echo -e "邮局服务 $check_docker"
        echo "poste.io 是一个开源的邮件服务器解决方案，"
        echo "视频介绍: https://www.bilibili.com/video/BV1wv421C71t?t=0.1"

        echo ""
        echo "端口检测"
        port=25
        timeout=3
        if echo "quit" | timeout $timeout telnet smtp.qq.com $port | grep 'Connected'; then
          echo -e "${gl_lv}端口 $port 当前可用${gl_bai}"
        else
          echo -e "${gl_hong}端口 $port 当前不可用${gl_bai}"
        fi
        echo ""

        if docker inspect "$docker_name" &>/dev/null; then
          yuming=$(cat /home/docker/mail/mail.txt)
          echo "访问地址: "
          echo "https://$yuming"
        fi

        echo "------------------------"
        echo "1. 安装           2. 更新           3. 卸载"
        echo "------------------------"
        echo "0. 返回上一级"
        echo "------------------------"
        read -e -p "输入你的选择: " choice

        case $choice in
          1)
            read -e -p "请设置邮箱域名 例如 mail.yuming.com : " yuming
            mkdir -p /home/docker/mail
            echo "$yuming" > /home/docker/mail/mail.txt
            echo "------------------------"
            ip_address
            echo "先解析这些DNS记录"
            echo "A           mail            $ipv4_address"
            echo "CNAME       imap            $yuming"
            echo "CNAME       pop             $yuming"
            echo "CNAME       smtp            $yuming"
            echo "MX          @               $yuming"
            echo "TXT         @               v=spf1 mx ~all"
            echo ""
            echo "------------------------"
            echo "按任意键继续..."
            read -n 1 -s -r -p ""

            install_docker

            docker run -d \
              --name mailserver \
              --hostname "$yuming" \
              -e TZ=Asia/Shanghai \
              -v /home/docker/mail/data:/data \
              -p 80:80 \
              -p 443:443 \
              -p 25:25 \
              -p 587:587 \
              -p 993:993 \
              -p 110:110 \
              -p 995:995 \
              -p 143:143 \
              -p 465:465 \
              -p 4190:4190 \
              --restart=always \
              analogic/poste.io

            clear
            echo "poste.io已经安装完成"
            echo "------------------------"
            echo "您可以使用以下地址访问poste.io:"
            echo "https://$yuming"
            echo ""
            ;;

          2)
            docker rm -f mailserver
            docker rmi -f analogic/poste.io
            yuming=$(cat /home/docker/mail/mail.txt)
            docker run -d \
              --name mailserver \
              --hostname "$yuming" \
              -e TZ=Asia/Shanghai \
              -v /home/docker/mail/data:/data \
              -p 80:80 \
              -p 443:443 \
              -p 25:25 \
              -p 587:587 \
              -p 993:993 \
              -p 110:110 \
              -p 995:995 \
              -p 143:143 \
              -p 465:465 \
              -p 4190:4190 \
              --restart=always \
              analogic/poste.io
            clear
            echo "poste.io已经安装完成"
            echo "------------------------"
            echo "您可以使用以下地址访问poste.io:"
            echo "https://$yuming"
            echo ""
            ;;

          3)
            docker rm -f mailserver
            docker rmi -f analogic/poste.io
            rm /home/docker/mail/mail.txt
            rm -rf /home/docker/mail/data
            echo "应用已卸载"
            ;;

          0)
            break
            ;;

          *)
            echo "无效选项"
            ;;

        esac
        break_end
      done
      ;;



      10)
      send_stats "搭建聊天"
      has_ipv4_has_ipv6
      docker_name=rocketchat
      docker_port=3897
      while true; do
        check_docker_app
        clear
        echo -e "聊天服务 $check_docker"
        echo "Rocket.Chat 是一个开源的团队通讯平台，支持实时聊天、音视频通话、文件共享等多种功能，"
        echo "官网介绍: https://www.rocket.chat"
        if docker inspect "$docker_name" &>/dev/null; then
          check_docker_app_ip
        fi
        echo ""

        echo "------------------------"
        echo "1. 安装           2. 更新           3. 卸载"
        echo "------------------------"
        echo "0. 返回上一级"
        echo "------------------------"
        read -e -p "输入你的选择: " choice

        case $choice in
          1)
            install_docker
            docker run --name db -d --restart=always \
              -v /home/docker/mongo/dump:/dump \
              mongo:latest --replSet rs5 --oplogSize 256
            sleep 1
            docker exec -it db mongosh --eval "printjson(rs.initiate())"
            sleep 5
            docker run --name rocketchat --restart=always -p 3897:3000 --link db --env ROOT_URL=http://localhost --env MONGO_OPLOG_URL=mongodb://db:27017/rs5 -d rocket.chat

            clear

            ip_address
            echo "rocket.chat已经安装完成"
            check_docker_app_ip
            echo ""

            ;;

          2)
            docker rm -f rocketchat
            docker rmi -f rocket.chat:6.3
            docker run --name rocketchat --restart=always -p 3897:3000 --link db --env ROOT_URL=http://localhost --env MONGO_OPLOG_URL=mongodb://db:27017/rs5 -d rocket.chat
            clear
            ip_address
            echo "rocket.chat已经安装完成"
            check_docker_app_ip
            echo ""
            ;;
          3)
            docker rm -f rocketchat
            docker rmi -f rocket.chat
            docker rm -f db
            docker rmi -f mongo:latest
            rm -rf /home/docker/mongo
            echo "应用已卸载"

            ;;

          0)
            break
            ;;
          *)
            break
            ;;

        esac
        break_end
      done
        ;;



      11)
      echo "正在安装: 禅道项目管理软件"
      docker_name="zentao-server"
      docker_img="idoop/zentao:latest"
      docker_port=82
      docker_rum="docker run -d -p 82:80 -p 3308:3306 \
                -e ADMINER_USER=\"root\" -e ADMINER_PASSWD=\"password\" \
                -e BIND_ADDRESS=\"false\" \
                -v /home/docker/zentao-server/:/opt/zbox/ \
                --add-host smtp.exmail.qq.com:163.177.90.125 \
                --name zentao-server \
                --restart=always \
                idoop/zentao:latest"
      docker_describe="禅道是通用的项目管理软件"
      docker_url="官网介绍: https://www.zentao.net/"
      docker_use="echo \"初始用户名: admin\""
      docker_passwd="echo \"初始密码: 123456\""
      docker_app

        ;;

      12)
      docker_name="qinglong"
      docker_img="whyour/qinglong:latest"
      docker_port=5700
      docker_rum="docker run -d \
            -v /home/docker/qinglong/data:/ql/data \
            -p 5700:5700 \
            --name qinglong \
            --hostname qinglong \
            --restart unless-stopped \
            whyour/qinglong:latest"
      docker_describe="青龙面板是一个定时任务管理平台"
      docker_url="官网介绍: ${gh_proxy}https://github.com/whyour/qinglong"
      docker_use=""
      docker_passwd=""
      docker_app

        ;;

      13)
        run_local_first_app_script "▶️ 安装 cloudreve 网盘..." "/root/yingyong/13cloudreve.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/yingyong/13cloudreve.sh"
        echo "✅ cloudreve 网盘安装成功..."
        ;;

      14)
      docker_name="easyimage"
      docker_img="ddsderek/easyimage:latest"
      docker_port=85
      docker_rum="docker run -d \
            --name easyimage \
            -p 85:80 \
            -e TZ=Asia/Shanghai \
            -e PUID=1000 \
            -e PGID=1000 \
            -v /home/docker/easyimage/config:/app/web/config \
            -v /home/docker/easyimage/i:/app/web/i \
            --restart unless-stopped \
            ddsderek/easyimage:latest"
      docker_describe="简单图床是一个简单的图床程序"
      docker_url="官网介绍: ${gh_proxy}https://github.com/icret/EasyImages2.0"
      docker_use=""
      docker_passwd=""
      docker_app
        ;;

      15)
      docker_name="emby"
      docker_img="linuxserver/emby:latest"
      docker_port=8096
      docker_rum="docker run -d --name=emby --restart=always \
            -v /homeo/docker/emby/config:/config \
            -v /homeo/docker/emby/share1:/mnt/share1 \
            -v /homeo/docker/emby/share2:/mnt/share2 \
            -v /mnt/notify:/mnt/notify \
            -p 8096:8096 -p 8920:8920 \
            -e UID=1000 -e GID=100 -e GIDLIST=100 \
            linuxserver/emby:latest"
      docker_describe="emby是一个主从式架构的媒体服务器软件，可以用来整理服务器上的视频和音频，并将音频和视频流式传输到客户端设备"
      docker_url="官网介绍: https://emby.media/"
      docker_use=""
      docker_passwd=""
      docker_app
        ;;

      16)
      docker_name="looking-glass"
      docker_img="wikihostinc/looking-glass-server"
      docker_port=89
      docker_rum="docker run -d --name looking-glass --restart always -p 89:80 wikihostinc/looking-glass-server"
      docker_describe="Speedtest测速面板是一个VPS网速测试工具，多项测试功能，还可以实时监控VPS进出站流量"
      docker_url="官网介绍: ${gh_proxy}https://github.com/wikihost-opensource/als"
      docker_use=""
      docker_passwd=""
      docker_app

        ;;
      17)

      docker_name="adguardhome"
      docker_img="adguard/adguardhome"
      docker_port=3000
      docker_rum="docker run -d \
              --name adguardhome \
              -v /home/docker/adguardhome/work:/opt/adguardhome/work \
              -v /home/docker/adguardhome/conf:/opt/adguardhome/conf \
              -p 53:53/tcp \
              -p 53:53/udp \
              -p 3000:3000/tcp \
              --restart always \
              adguard/adguardhome"
      docker_describe="AdGuardHome是一款全网广告拦截与反跟踪软件，未来将不止是一个DNS服务器。"
      docker_url="官网介绍: https://hub.docker.com/r/adguard/adguardhome"
      docker_use=""
      docker_passwd=""
      docker_app

        ;;


      18)

      docker_name="onlyoffice"
      docker_img="onlyoffice/documentserver"
      docker_port=8082
      docker_rum="docker run -d -p 8082:80 \
            --restart=always \
            --name onlyoffice \
            -v /home/docker/onlyoffice/DocumentServer/logs:/var/log/onlyoffice  \
            -v /home/docker/onlyoffice/DocumentServer/data:/var/www/onlyoffice/Data  \
             onlyoffice/documentserver"
      docker_describe="onlyoffice是一款开源的在线office工具，太强大了！"
      docker_url="官网介绍: https://www.onlyoffice.com/"
      docker_use=""
      docker_passwd=""
      docker_app

        ;;

      19)
      send_stats "搭建雷池"

      has_ipv4_has_ipv6
      docker_name=safeline-mgt
      docker_port=9443
      while true; do
        check_docker_app
        clear
        echo -e "雷池服务 $check_docker"
        echo "雷池是长亭科技开发的WAF站点防火墙程序面板，可以反代站点进行自动化防御"
        echo "视频介绍: https://www.bilibili.com/video/BV1mZ421T74c?t=0.1"
        if docker inspect "$docker_name" &>/dev/null; then
          check_docker_app_ip
        fi
        echo ""

        echo "------------------------"
        echo "1. 安装           2. 更新           3. 重置密码           4. 卸载"
        echo "------------------------"
        echo "0. 返回上一级"
        echo "------------------------"
        read -e -p "输入你的选择: " choice

        case $choice in
          1)
            install_docker
            bash -c "$(curl -fsSLk https://waf-ce.chaitin.cn/release/latest/setup.sh)"
            clear
            echo "雷池WAF面板已经安装完成"
            check_docker_app_ip
            docker exec safeline-mgt resetadmin

            ;;

          2)
            bash -c "$(curl -fsSLk https://waf-ce.chaitin.cn/release/latest/upgrade.sh)"
            docker rmi $(docker images | grep "safeline" | grep "none" | awk '{print $3}')
            echo ""
            clear
            echo "雷池WAF面板已经更新完成"
            check_docker_app_ip
            ;;
          3)
            docker exec safeline-mgt resetadmin
            ;;
          4)
            cd /data/safeline
            docker compose down
            docker compose down --rmi all
            echo "如果你是默认安装目录那现在项目已经卸载。如果你是自定义安装目录你需要到安装目录下自行执行:"
            echo "docker compose down && docker compose down --rmi all"
            ;;

          0)
            break
            ;;
          *)
            break
            ;;

        esac
        break_end
      done

        ;;

      20)
      docker_name="portainer"
      docker_img="portainer/portainer"
      docker_port=9050
      docker_rum="docker run -d \
          --name portainer \
          -p 9050:9000 \
          -v /var/run/docker.sock:/var/run/docker.sock \
          -v /home/docker/portainer:/data \
          --restart always \
          portainer/portainer"
      docker_describe="portainer是一个轻量级的docker容器管理面板"
      docker_url="官网介绍: https://www.portainer.io/"
      docker_use=""
      docker_passwd=""
      docker_app

        ;;

      21)
      docker_name="vscode-web"
      docker_img="codercom/code-server"
      docker_port=8180
      docker_rum="docker run -d -p 8180:8080 -v /home/docker/vscode-web:/home/coder/.local/share/code-server --name vscode-web --restart always codercom/code-server"
      docker_describe="VScode是一款强大的在线代码编写工具"
      docker_url="官网介绍: ${gh_proxy}https://github.com/coder/code-server"
      docker_use="sleep 3"
      docker_passwd="docker exec vscode-web cat /home/coder/.config/code-server/config.yaml"
      docker_app
        ;;
      22)
      docker_name="uptime-kuma"
      docker_img="louislam/uptime-kuma:latest"
      docker_port=3003
      docker_rum="docker run -d \
              --name=uptime-kuma \
              -p 3003:3001 \
              -v /home/docker/uptime-kuma/uptime-kuma-data:/app/data \
              --restart=always \
              louislam/uptime-kuma:latest"
      docker_describe="Uptime Kuma 易于使用的自托管监控工具"
      docker_url="官网介绍: ${gh_proxy}https://github.com/louislam/uptime-kuma"
      docker_use=""
      docker_passwd=""
      docker_app
        ;;

      23)
      docker_name="memos"
      docker_img="ghcr.io/usememos/memos:latest"
      docker_port=5230
      docker_rum="docker run -d --name memos -p 5230:5230 -v /home/docker/memos:/var/opt/memos --restart always ghcr.io/usememos/memos:latest"
      docker_describe="Memos是一款轻量级、自托管的备忘录中心"
      docker_url="官网介绍: ${gh_proxy}https://github.com/usememos/memos"
      docker_use=""
      docker_passwd=""
      docker_app
        ;;

    24)
      docker_name="webtop"
      docker_img="lscr.io/linuxserver/webtop:latest"
      docker_port=3083
      docker_dir="/home/docker/webtop"

      clear
      echo "------------------------"
      echo "1. 安装"
      echo "2. 备份"
      echo "3. 卸载"
      echo "4. 恢复最新备份"
      echo "------------------------"
      echo "0. 返回上一级"
      echo "------------------------"
      echo -n "请输入你的选择: "
      read sub_choice

      case "$sub_choice" in
        1)
          # 生成随机18位密码
          random_passwd=$(tr -dc 'A-Za-z0-9' </dev/urandom | head -c 18)

          docker_rum="docker run -d \
            --name=webtop \
            --security-opt seccomp=unconfined \
            -e PUID=1000 \
            -e PGID=1000 \
            -e TZ=Asia/Shanghai \
            -e LC_ALL=zh_CN.UTF-8 \
            -e DOCKER_MODS=linuxserver/mods:universal-package-install \
            -e INSTALL_PACKAGES=font-noto-cjk \
            -e CUSTOM_USER=admin \
            -e PASSWORD=$random_passwd \
            -e SUBFOLDER=/ \
            -e TITLE=我的网站目录 \
            -p $docker_port:3000 \
            -v $docker_dir/data:/config \
            -v $docker_dir/Downloads:/home/abc/Downloads \
            --shm-size=\"1gb\" \
            --restart unless-stopped \
            $docker_img"

          # 启动容器
          eval "$docker_rum"

          echo ""
          echo "安装完成"
          echo ""
          echo "$docker_name 已安装"
          echo "webtop基于 Alpine、Ubuntu、Fedora 和 Arch 的容器，包含官方支持的完整桌面环境，可通过任何现代 Web 浏览器访问"
          echo "官网介绍: https://docs.linuxserver.io/images/docker-webtop/"
          echo "------------------------"
          echo "Webtop 容器已安装完成 ✅"
          echo ""
          echo "访问地址:"
          echo "http://$(curl -s ipv4.ip.sb):$docker_port"
          echo "http://[$(curl -s ipv6.ip.sb)]:$docker_port"
          echo ""
          echo "用户名: admin"
          echo "密码: $random_passwd"
          echo "⚠️ 此密码仅显示一次，请妥善保存！"
          ;;
        2)
          echo "正在备份 Webtop 数据..."
          backup_file="/home/docker/webtop_backup_$(date +%F_%H%M%S).tar.gz"
          tar -czvf "$backup_file" -C /home/docker webtop
          if [ $? -eq 0 ]; then
            echo "备份完成 ✅"
            echo "备份文件: $backup_file"
          else
            echo "⚠️ 备份失败"
          fi
          ;;
        3)
          echo "正在停止并删除容器 $docker_name ..."
          docker stop $docker_name >/dev/null 2>&1
          docker rm $docker_name >/dev/null 2>&1

          if [ $? -eq 0 ]; then
            echo "容器已成功删除 ✅"
          else
            echo "⚠️ 容器不存在或删除失败"
          fi

          echo "正在删除本地目录 $docker_dir ..."
          if [ -d "$docker_dir" ]; then
            rm -rf "$docker_dir"
            echo "目录已删除 ✅"
          else
            echo "⚠️ 本地目录不存在或已被删除"
          fi

          echo "Webtop 容器及数据已卸载完成 ✅"
          ;;
        4)
          echo "正在查找最新的备份文件..."
          latest_backup=$(ls -t /home/docker/webtop_backup_*.tar.gz 2>/dev/null | head -n 1)

          if [ -z "$latest_backup" ]; then
            echo "⚠️ 未找到任何备份文件"
          else
            echo "找到备份文件: $latest_backup"
            echo "正在恢复备份..."

            # 停止容器
            docker stop $docker_name >/dev/null 2>&1

            # 删除原数据
            rm -rf "$docker_dir"

            # 解压备份
            tar -xzvf "$latest_backup" -C /home/docker

            # 重启容器
            docker restart $docker_name >/dev/null 2>&1

            if [ $? -eq 0 ]; then
              echo "恢复并重启容器成功 ✅"
            else
              echo "⚠️ 恢复失败或容器启动失败"
            fi
          fi
          ;;
        0)
          echo "返回上一级菜单..."
          ;;
        *)
          echo "无效选项，请重新输入！"
          ;;
      esac
      ;;


      25)
      docker_name="nextcloud-aio"
      docker_img="nextcloud/all-in-one:latest"
      docker_port="80 8080 8443"
      docker_rum="docker run \
--init \
--sig-proxy=false \
--name nextcloud-aio-mastercontainer \
--restart always \
--publish 80:80 \
--publish 8080:8080 \
--publish 8443:8443 \
--volume nextcloud_aio_mastercontainer:/mnt/docker-aio-config \
--volume /var/run/docker.sock:/var/run/docker.sock:ro \
nextcloud/all-in-one:latest"
      docker_describe="Nextcloud AIO 是官方推荐的多合一部署方式，简化了 Nextcloud 的部署和维护"
      docker_url="官网介绍: https://nextcloud.com/"
      docker_use="echo '容器已部署，请访问 https://<你的服务器IP>:8443 进行安装配置'"
      docker_passwd=""
      docker_app
        ;;



      26)
      docker_name="qd"
      docker_img="qdtoday/qd:latest"
      docker_port=8923
      docker_rum="docker run -d --name qd -p 8923:80 -v /home/docker/qd/config:/usr/src/app/config qdtoday/qd"
      docker_describe="QD-Today是一个HTTP请求定时任务自动执行框架"
      docker_url="官网介绍: https://qd-today.github.io/qd/zh_CN/"
      docker_use=""
      docker_passwd=""
      docker_app
        ;;
      27)
      docker_name="dockge"
      docker_img="louislam/dockge:latest"
      docker_port=5003
      docker_rum="docker run -d --name dockge --restart unless-stopped -p 5003:5001 -v /var/run/docker.sock:/var/run/docker.sock -v /home/docker/dockge/data:/app/data -v  /home/docker/dockge/stacks:/home/docker/dockge/stacks -e DOCKGE_STACKS_DIR=/home/docker/dockge/stacks louislam/dockge"
      docker_describe="dockge是一个可视化的docker-compose容器管理面板"
      docker_url="官网介绍: ${gh_proxy}https://github.com/louislam/dockge"
      docker_use=""
      docker_passwd=""
      docker_app
        ;;

      28)
      docker_name="speedtest"
      docker_img="ghcr.io/librespeed/speedtest:latest"
      docker_port=6681
      docker_rum="docker run -d \
              --name speedtest \
              --restart always \
              -e MODE=standalone \
              -p 6681:80 \
              ghcr.io/librespeed/speedtest:latest"
      docker_describe="librespeed是用Javascript实现的轻量级速度测试工具，即开即用"
      docker_url="官网介绍: ${gh_proxy}https://github.com/librespeed/speedtest"
      docker_use=""
      docker_passwd=""
      docker_app
        ;;

      29)
      docker_name="searxng"
      docker_img="alandoyle/searxng:latest"
      docker_port=8700
      docker_rum="docker run --name=searxng \
              -d --init \
              --restart=unless-stopped \
              -v /home/docker/searxng/config:/etc/searxng \
              -v /home/docker/searxng/templates:/usr/local/searxng/searx/templates/simple \
              -v /home/docker/searxng/theme:/usr/local/searxng/searx/static/themes/simple \
              -p 8700:8080/tcp \
              alandoyle/searxng:latest"
      docker_describe="searxng是一个私有且隐私的搜索引擎站点"
      docker_url="官网介绍: https://hub.docker.com/r/alandoyle/searxng"
      docker_use=""
      docker_passwd=""
      docker_app
        ;;

      30)
      docker_name="photoprism"
      docker_img="photoprism/photoprism:latest"
      docker_port=2342
      rootpasswd=$(< /dev/urandom tr -dc _A-Z-a-z-0-9 | head -c16)
      docker_rum="docker run -d \
              --name photoprism \
              --restart always \
              --security-opt seccomp=unconfined \
              --security-opt apparmor=unconfined \
              -p 2342:2342 \
              -e PHOTOPRISM_UPLOAD_NSFW="true" \
              -e PHOTOPRISM_ADMIN_PASSWORD="$rootpasswd" \
              -v /home/docker/photoprism/storage:/photoprism/storage \
              -v /home/docker/photoprism/Pictures:/photoprism/originals \
              photoprism/photoprism"
      docker_describe="photoprism非常强大的私有相册系统"
      docker_url="官网介绍: https://www.photoprism.app/"
      docker_use="echo \"账号: admin  密码: $rootpasswd\""
      docker_passwd=""
      docker_app
        ;;


      31)
      docker_name="s-pdf"
      docker_img="frooodle/s-pdf:latest"
      docker_port=8020
      docker_rum="docker run -d \
              --name s-pdf \
              --restart=always \
               -p 8020:8080 \
               -v /home/docker/s-pdf/trainingData:/usr/share/tesseract-ocr/5/tessdata \
               -v /home/docker/s-pdf/extraConfigs:/configs \
               -v /home/docker/s-pdf/logs:/logs \
               -e DOCKER_ENABLE_SECURITY=false \
               frooodle/s-pdf:latest"
      docker_describe="这是一个强大的本地托管基于 Web 的 PDF 操作工具，使用 docker，允许您对 PDF 文件执行各种操作，例如拆分合并、转换、重新组织、添加图像、旋转、压缩等。"
      docker_url="官网介绍: ${gh_proxy}https://github.com/Stirling-Tools/Stirling-PDF"
      docker_use=""
      docker_passwd=""
      docker_app
        ;;

      32)
      docker_name="drawio"
      docker_img="jgraph/drawio"
      docker_port=7080
      docker_rum="docker run -d --restart=always --name drawio -p 7080:8080 -v /home/docker/drawio:/var/lib/drawio jgraph/drawio"
      docker_describe="这是一个强大图表绘制软件。思维导图，拓扑图，流程图，都能画"
      docker_url="官网介绍: https://www.drawio.com/"
      docker_use=""
      docker_passwd=""
      docker_app
        ;;

      33)
      docker_name="sun-panel"
      docker_img="hslr/sun-panel"
      docker_port=3009
      docker_rum="docker run -d --restart=always -p 3009:3002 \
              -v /home/docker/sun-panel/conf:/app/conf \
              -v /home/docker/sun-panel/uploads:/app/uploads \
              -v /home/docker/sun-panel/database:/app/database \
              --name sun-panel \
              hslr/sun-panel"
      docker_describe="Sun-Panel服务器、NAS导航面板、Homepage、浏览器首页"
      docker_url="官网介绍: https://doc.sun-panel.top/zh_cn/"
      docker_use="echo \"账号: admin@sun.cc  密码: 12345678\""
      docker_passwd=""
      docker_app
        ;;

      34)
      docker_name="pingvin-share"
      docker_img="stonith404/pingvin-share"
      docker_port=3060
      docker_rum="docker run -d \
              --name pingvin-share \
              --restart always \
              -p 3060:3000 \
              -v /home/docker/pingvin-share/data:/opt/app/backend/data \
              stonith404/pingvin-share"
      docker_describe="Pingvin Share 是一个可自建的文件分享平台，是 WeTransfer 的一个替代品"
      docker_url="官网介绍: ${gh_proxy}https://github.com/stonith404/pingvin-share"
      docker_use=""
      docker_passwd=""
      docker_app
        ;;


      35)
      docker_name="moments"
      docker_img="kingwrcy/moments:latest"
      docker_port=8035
      docker_rum="docker run -d --restart unless-stopped \
              -p 8035:3000 \
              -v /home/docker/moments/data:/app/data \
              -v /etc/localtime:/etc/localtime:ro \
              -v /etc/timezone:/etc/timezone:ro \
              --name moments \
              kingwrcy/moments:latest"
      docker_describe="极简朋友圈，高仿微信朋友圈，记录你的美好生活"
      docker_url="官网介绍: ${gh_proxy}https://github.com/kingwrcy/moments?tab=readme-ov-file"
      docker_use="echo \"账号: admin  密码: a123456\""
      docker_passwd=""
      docker_app
        ;;



      36)
      docker_name="lobe-chat"
      docker_img="lobehub/lobe-chat:latest"
      docker_port=8036
      docker_rum="docker run -d -p 8036:3210 \
              --name lobe-chat \
              --restart=always \
              lobehub/lobe-chat"
      docker_describe="LobeChat聚合市面上主流的AI大模型，ChatGPT/Claude/Gemini/Groq/Ollama"
      docker_url="官网介绍: ${gh_proxy}https://github.com/lobehub/lobe-chat"
      docker_use=""
      docker_passwd=""
      docker_app
        ;;

      37)
      docker_name="myip"
      docker_img="ghcr.io/jason5ng32/myip:latest"
      docker_port=8037
      docker_rum="docker run -d -p 8037:18966 --name myip --restart always ghcr.io/jason5ng32/myip:latest"
      docker_describe="是一个多功能IP工具箱，可以查看自己IP信息及连通性，用网页面板呈现"
      docker_url="官网介绍: ${gh_proxy}https://github.com/jason5ng32/MyIP/blob/main/README_ZH.md"
      docker_use=""
      docker_passwd=""
      docker_app
        ;;

      38)
      send_stats "小雅全家桶"
      clear
      install_docker
      bash -c "$(curl --insecure -fsSL https://ddsrem.com/xiaoya_install.sh)"
        ;;

      39)

      if [ ! -d /home/docker/bililive-go/ ]; then
        mkdir -p /home/docker/bililive-go/ > /dev/null 2>&1
        wget -O /home/docker/bililive-go/config.yml ${gh_proxy}https://raw.githubusercontent.com/hr3lxphr6j/bililive-go/master/config.yml > /dev/null 2>&1
      fi

      docker_name="bililive-go"
      docker_img="chigusa/bililive-go"
      docker_port=8039
      docker_rum="docker run --restart=always --name bililive-go -v /home/docker/bililive-go/config.yml:/etc/bililive-go/config.yml -v /home/docker/bililive-go/Videos:/srv/bililive -p 8039:8080 -d chigusa/bililive-go"
      docker_describe="Bililive-go是一个支持多种直播平台的直播录制工具"
      docker_url="官网介绍: ${gh_proxy}https://github.com/hr3lxphr6j/bililive-go"
      docker_use=""
      docker_passwd=""
      docker_app
        ;;

      40)

      docker_name="windows"
      docker_img="dockurr/windows"
      docker_port=8040
      docker_rum="docker run -d \
              --name windows \
              --cap-add=NET_ADMIN \
              -e VERSION=win11 \
              -e KVM=N \
              -p 8040:8006 \
              -p 3389:3389/tcp \
              -p 3389:3389/udp \
              --restart unless-stopped \
              dockurr/windows"
      docker_describe="一款虚拟化远程Windows11 要求2核心2G内存及以上"
      docker_url="官网介绍: ${gh_proxy}https://github.com/dockur/windows"
      docker_use=""
      docker_passwd=""
      docker_app
        ;;

      41)
      send_stats "耗子面板"
      while true; do
        clear
        echo "耗子管理面板"
        echo "使用 Golang + Vue 开发的开源轻量 Linux 服务器运维管理面板。"
        echo "官方地址: ${gh_proxy}https://github.com/TheTNB/panel"
        echo "------------------------"
        echo "1. 安装            2. 管理            3. 卸载"
        echo "------------------------"
        echo "0. 返回上一级"
        echo "------------------------"
        read -e -p "输入你的选择: " choice

        case $choice in
          1)
            HAOZI_DL_URL="https://dl.cdn.haozi.net/panel"; curl -sSL -O ${HAOZI_DL_URL}/install_panel.sh && curl -sSL -O ${HAOZI_DL_URL}/install_panel.sh.checksum.txt && sha256sum -c install_panel.sh.checksum.txt && bash install_panel.sh || echo "Checksum 验证失败，文件可能被篡改，已终止操作"
            ;;
          2)
            panel
            ;;
          3)
            HAOZI_DL_URL="https://dl.cdn.haozi.net/panel"; curl -sSL -O ${HAOZI_DL_URL}/uninstall_panel.sh && curl -sSL -O ${HAOZI_DL_URL}/uninstall_panel.sh.checksum.txt && sha256sum -c uninstall_panel.sh.checksum.txt && bash uninstall_panel.sh || echo "Checksum 验证失败，文件可能被篡改，已终止操作"
            ;;
          0)
            break
            ;;
          *)
            break
            ;;

        esac
        break_end
      done
        ;;



42)

docker_name="vaultwarden"
docker_img="vaultwarden/server"
docker_port=3280

# 安装目录改为 /home/web/vaultwarden
install_dir="/home/web/vaultwarden"
mkdir -p "$install_dir"

docker_rum="docker run -d \
        --name vaultwarden \
        --restart always \
        -p 3280:80 \
        -v $install_dir/data:/data \
        vaultwarden/server"

docker_describe="一个开源的 Bitwarden 服务端实现，注册功能已开启"
docker_url="官网介绍: https://github.com/dani-garcia/vaultwarden"
docker_use=""
docker_passwd=""
docker_app
;;

43)
    # 交互式输入
    read -p "请输入 Vaultwarden 访问域名（如 https://mima.123.com）: " user_domain
    read -p "请输入 SMTP 邮件服务器（如 smtp.zoho.com）: " smtp_host
    read -p "请输入发件邮箱地址（如 admin@123.com）: " smtp_user
    read -p "请输入发件邮箱密码: " smtp_pass

    docker_name="vaultwarden"
    docker_img="vaultwarden/server"
    docker_port=3280

    # 安装目录改为 /home/web/vaultwarden
    install_dir="/home/web/vaultwarden"
    mkdir -p "$install_dir"

    docker_rum="docker run -d \
        --name vaultwarden \
        --restart always \
        -p 3280:80 \
        -e SIGNUPS_ALLOWED=false \
        -e SIGNUPS_VERIFY=true \
        -e DOMAIN=${user_domain} \
        -e SMTP_HOST=${smtp_host} \
        -e SMTP_FROM=${smtp_user} \
        -e SMTP_PORT=587 \
        -e SMTP_SECURITY=starttls \
        -e SMTP_USERNAME=${smtp_user} \
        -e SMTP_PASSWORD=${smtp_pass} \
        -v $install_dir/data:/data \
        vaultwarden/server"

    docker_describe="Vaultwarden 禁止注册 + SMTP 邮件设置（支持自定义域名和发信配置）"
    docker_url="官网介绍: https://github.com/dani-garcia/vaultwarden"
    docker_use="echo -e '\033[32m访问地址：$user_domain\033[0m\n邮箱发件人：$smtp_user（SMTP 启用）'"
    docker_passwd=""

    docker_app
    ;;


44)

docker_name="vaultwarden"
docker_img="vaultwarden/server"
docker_port=3280

# 安装目录改为 /home/web/vaultwarden
install_dir="/home/web/vaultwarden"
mkdir -p "$install_dir"

docker_rum="docker run -d \
        --name vaultwarden \
        -e SIGNUPS_ALLOWED=false \
        --restart always \
        -p 3280:80 \
        -v $install_dir/data:/data \
        vaultwarden/server"

docker_describe="一个开源的 Bitwarden 服务端实现（禁止注册，无 SMTP 设置）"
docker_url="官网介绍: https://github.com/dani-garcia/vaultwarden"
docker_use=""
docker_passwd=""
docker_app
;;

45)
    # 交互式输入
    read -p "请输入 Vaultwarden 访问域名（如 https://mima.123.com）: " user_domain
    read -p "请输入 SMTP 邮件服务器（如 smtp.zoho.com）: " smtp_host
    read -p "请输入发件邮箱地址（如 admin@123.com）: " smtp_user
    read -p "请输入发件邮箱密码: " smtp_pass

    docker_name="vaultwarden"
    docker_img="vaultwarden/server"
    docker_port=3280

    # 安装目录改为 /home/web/vaultwarden
    install_dir="/home/web/vaultwarden"
    mkdir -p "$install_dir"

    docker_rum="docker run -d \
        --name vaultwarden \
        --restart always \
        -p 3280:80 \
        -e SIGNUPS_VERIFY=true \
        -e DOMAIN=${user_domain} \
        -e SMTP_HOST=${smtp_host} \
        -e SMTP_FROM=${smtp_user} \
        -e SMTP_PORT=587 \
        -e SMTP_SECURITY=starttls \
        -e SMTP_USERNAME=${smtp_user} \
        -e SMTP_PASSWORD=${smtp_pass} \
        -v $install_dir/data:/data \
        vaultwarden/server"

    docker_describe="Vaultwarden 可以注册 + SMTP 邮件设置（支持自定义域名和发信配置）"
    docker_url="官网介绍: https://github.com/dani-garcia/vaultwarden"
    docker_use="echo -e '\033[32m访问地址：$user_domain\033[0m\n邮箱发件人：$smtp_user（SMTP 启用）'"
    docker_passwd=""

    docker_app
;;


      46)


      RPC_SECRET=$(head /dev/urandom | tr -dc A-Za-z0-9 | head -c16)

      docker_name="aria2-pro"
      docker_img="p3terx/aria2-pro"
      docker_port=6800
      docker_rum="docker run -d --restart=always \
              --name aria2-pro \
              -p 6800:6800 \
              -p 6888:6888 \
              -p 6888:6888/udp \
              -e RPC_SECRET=$RPC_SECRET \
              -e UPDATE_TRACKERS=true \
              -v /home/docker/aria2/config:/config \
              -v /home/docker/aria2/downloads:/downloads \
              p3terx/aria2-pro"
      docker_describe="Aria2 下载神器，支持 BT、磁力、百度网盘，配套 AriaNg 使用，自动更新 Tracker"
      docker_url="访问地址: http://ariang.js.org        项目地址: https://hub.docker.com/r/p3terx/aria2-pro"
      docker_use="echo \"✅ 默认 RPC 密钥: $RPC_SECRET\" && echo \"🌐 AriaNg 访问地址：http://ariang.js.org/\""
      docker_passwd=""
      docker_app
        ;;


          47)
            send_stats "搭建网盘"
            has_ipv4_has_ipv6

            docker_name=cloudreve
            docker_port=5212
            while true; do
              check_docker_app
              clear
              echo -e "网盘服务 $check_docker"
              echo "cloudreve是一个支持多家云存储的网盘系统"
              echo "视频介绍: https://www.bilibili.com/video/BV13F4m1c7h7?t=0.1"
              if docker inspect "$docker_name" &>/dev/null; then
                check_docker_app_ip
              fi
              echo ""

              echo "------------------------"
              echo "1. 安装           2. 更新           3. 卸载"
              echo "------------------------"
              echo "0. 返回上一级"
              echo "------------------------"
              read -e -p "输入你的选择: " choice

              case $choice in
                1)
                  install_docker

      [ ! -d /home/docker ] && mkdir -p /home/docker

      cd /home/docker && mkdir -p wangpan/cloudreve/{uploads,avatar} wangpan/aria2/config wangpan/data/aria2
                  touch /home/docker/wangpan/cloudreve/conf.ini

                  chmod -R 777 /home/docker/wangpan/data/aria2

                  cat > /home/docker/wangpan/aria2/config/aria2.conf <<EOF
enable-rpc=true
rpc-listen-port=6800
rpc-secret=cloudreve
continue=true
max-concurrent-downloads=10
max-connection-per-server=5
split=5
min-split-size=10M
bt-enable-lpd=true
bt-require-crypto=false
bt-enable-dht=true
bt-enable-trackers=true
EOF

                  cat > /home/docker/wangpan/docker-compose.yml <<EOF
version: '3'
services:
  cloudreve:
    image: cloudreve/cloudreve:4.10.1
    container_name: cloudreve
    restart: always
    ports:
      - "5212:5212"
    volumes:
      - /home/docker/wangpan/cloudreve/uploads:/cloudreve/uploads
      - /home/docker/wangpan/cloudreve/avatar:/cloudreve/avatar
      - /home/docker/wangpan/cloudreve/conf.ini:/cloudreve/conf.ini
      - /home/docker/wangpan/cloudreve/data:/cloudreve/data

  aria2:
    image: p3terx/aria2-pro
    container_name: aria2
    restart: always
    environment:
      - RPC_SECRET=cloudreve
      - UPDATE_TRACKERS=true
    ports:
      - "6800:6800"
    volumes:
      - /home/docker/wangpan/aria2/config:/config
      - /home/docker/wangpan/data/aria2:/downloads
EOF

                  cd /home/docker/wangpan && docker compose up -d

                  clear
                  echo "cloudreve已经安装完成"
                  check_docker_app_ip
                  sleep 3
                  docker logs cloudreve
                  echo ""
                  ;;
                2)
                  docker rm -f cloudreve aria2
                  docker rmi -f cloudreve/cloudreve:4.10.1 p3terx/aria2-pro

                  cd /home/docker && mkdir -p wangpan/cloudreve/{uploads,avatar} wangpan/aria2/config wangpan/data/aria2
                  touch /home/docker/wangpan/cloudreve/conf.ini

                  chmod -R 777 /home/docker/wangpan/data/aria2

                  cat > /home/docker/wangpan/aria2/config/aria2.conf <<EOF
enable-rpc=true
rpc-listen-port=6800
rpc-secret=cloudreve
continue=true
max-concurrent-downloads=10
max-connection-per-server=5
split=5
min-split-size=10M
bt-enable-lpd=true
bt-require-crypto=false
bt-enable-dht=true
bt-enable-trackers=true
EOF

                  cat > /home/docker/wangpan/docker-compose.yml <<EOF
version: '3'
services:
  cloudreve:
    image: cloudreve/cloudreve:4.10.1
    container_name: cloudreve
    restart: always
    ports:
      - "5212:5212"
    volumes:
      - /home/docker/wangpan/cloudreve/uploads:/cloudreve/uploads
      - /home/docker/wangpan/cloudreve/avatar:/cloudreve/avatar
      - /home/docker/wangpan/cloudreve/conf.ini:/cloudreve/conf.ini
      - /home/docker/wangpan/cloudreve/data:/cloudreve/data

  aria2:
    image: p3terx/aria2-pro
    container_name: aria2
    restart: always
    environment:
      - RPC_SECRET=cloudreve
      - UPDATE_TRACKERS=true
    ports:
      - "6800:6800"
    volumes:
      - /home/docker/wangpan/aria2/config:/config
      - /home/docker/wangpan/data/aria2:/downloads
EOF

                  cd /home/docker/wangpan && docker compose up -d
                  clear
                  echo "cloudreve已经更新完成"
                  check_docker_app_ip
                  sleep 3
                  docker logs cloudreve
                  echo ""
                  ;;
                3)
                  docker rm -f cloudreve aria2
                  docker rmi -f cloudreve/cloudreve:4.10.1 p3terx/aria2-pro
                  rm -rf /home/docker/wangpan
                  echo "应用已卸载"
                  ;;
                0)
                  break
                  ;;
                *)
                  break
                  ;;
              esac
              break_end
            done
            ;;




48)
            while true; do
              clear
              echo -e "------------------------------------------------"
              echo -e "         Nexterm 维护者编译与发布工具"
              echo -e "------------------------------------------------"
              echo -e "21) 自动检测并安装构建环境 (Node, pnpm, Docker)"
              echo -e "22) 克隆源码并编译 Docker 镜像"
              echo -e "23) 登录 Docker Hub"
              echo -e "24) 推送镜像到 Docker Hub (zaixiangjian/nexterm)"
              echo -e "------------------------------------------------"
              echo -e "5) 安装并运行本地容器 (测试用)"
              echo -e "6) 更新已安装容器"
              echo -e "7) 卸载并删除目录"
              echo -e "8) 备份 Nexterm"
              echo -e "9) 恢复 Nexterm"
              echo -e "------------------------------------------------"
              echo -e "0) 返回主菜单"
              echo -e "------------------------------------------------"
              read -p "请输入操作编号: " dev_choice

              # 共享配置变量
              base_dir="/home/docker/nexterm"
              nexterm_dir="/home/docker/nexterm/data"
              docker_name="nexterm"
              docker_img="zaixiangjian/nexterm:latest"
              docker_port=6989

              case $dev_choice in
                21)
                    echo "开始环境自检..."
                    
                    # 1. 检查 Docker
                    if ! command -v docker &> /dev/null; then
                        echo "未检测到 Docker，正在安装..."
                        curl -fsSL https://get.docker.com | bash -
                        systemctl enable --now docker
                    else
                        echo "✅ Docker 已安装"
                    fi

                    # 2. 检查 Node.js
                    if ! command -v node &> /dev/null; then
                        echo "未检测到 Node.js，正在安装 (NodeSource v20)..."
                        curl -fsSL https://deb.nodesource.com/setup_20.x | bash -
                        apt-get install -y nodejs
                    else
                        echo "✅ Node.js 已安装: $(node -v)"
                    fi

                    # 3. 检查 pnpm
                    if ! command -v pnpm &> /dev/null; then
                        echo "未检测到 pnpm，正在安装..."
                        npm install -g pnpm
                    else
                        echo "✅ pnpm 已安装: $(pnpm -v)"
                    fi

                    # 4. 开放防火墙端口 6989
                    echo "正在检查防火墙并放行端口 ${docker_port}..."
                    if command -v ufw &> /dev/null; then
                        ufw allow ${docker_port}/tcp
                    elif command -v firewall-cmd &> /dev/null; then
                        firewall-cmd --permanent --add-port=${docker_port}/tcp
                        firewall-cmd --reload
                    fi

                    echo "✅ 环境准备就绪！"
                    sleep 2
                    read -n1 -r -p "回车继续..." key
                    ;;
                22)
                    echo "正在克隆并编译镜像..."
                    # 检查是否安装了 git
                    if ! command -v git &> /dev/null; then apt-get install -y git; fi
                    
                    mkdir -p /home/docker/build_temp
                    cd /home/docker/build_temp
                    rm -rf Nexterm
                    git clone https://github.com/zaixiangjian/Nexterm.git
                    cd Nexterm
                    
                    echo "开始构建 Docker 镜像，这可能需要几分钟..."
                    docker build -t $docker_img .
                    
                    if [ $? -eq 0 ]; then
                        echo "✅ 镜像构建完成: $docker_img"
                    else
                        echo "❌ 镜像构建失败，请检查源码或 Dockerfile"
                    fi
                    sleep 2
                    read -n1 -r -p "回车继续..." key
                    ;;
                23)
                    echo "正在登录 Docker Hub..."
                    docker login
                    read -n1 -r -p "回车继续..." key
                    ;;
                24)
                    echo "正在推送镜像至云端..."
                    docker push $docker_img
                    [ $? -eq 0 ] && echo "✅ 推送成功！" || echo "❌ 推送失败"
                    sleep 2
                    read -n1 -r -p "回车继续..." key
                    ;;
                5)
                    if docker ps -a --format '{{.Names}}' | grep -qw $docker_name; then
                        echo "❌ 容器 $docker_name 已经存在"
                    else
                        encryption_key=$(openssl rand -hex 32)
                        mkdir -p $nexterm_dir
                        docker run -d --name $docker_name -e ENCRYPTION_KEY=$encryption_key --restart always -p ${docker_port}:6989 -v $nexterm_dir:/app/data $docker_img
                        echo "✅ 运行成功！"
                        echo "本地访问地址: http://$(hostname -I | awk '{print $1}'):${docker_port}"
                        echo "初始化密钥: $encryption_key"
                    fi
                    sleep 3
                    read -n1 -r -p "回车继续..." key
                    ;;
                6)
                    # 自动获取密钥更新
                    old_key=$(docker inspect --format='{{range .Config.Env}}{{println .}}{{end}}' $docker_name 2>/dev/null | grep ENCRYPTION_KEY | cut -d'=' -f2)
                    if [ -z "$old_key" ]; then
                        echo "❌ 容器未运行，无法自动获取密钥升级"
                    else
                        echo "同步镜像并重启容器..."
                        docker pull $docker_img
                        docker rm -f $docker_name
                        docker run -d --name $docker_name -e ENCRYPTION_KEY=$old_key --restart always -p ${docker_port}:6989 -v $nexterm_dir:/app/data $docker_img
                        echo "✅ 更新完成"
                    fi
                    sleep 2
                    read -n1 -r -p "回车继续..." key
                    ;;
                7)
                    read -p "🚨 危险操作：确认卸载并彻底删除本地目录 $base_dir？[y/N]: " confirm
                    if [[ "$confirm" =~ ^[Yy]$ ]]; then
                        docker rm -f $docker_name 2>/dev/null
                        rm -rf "$base_dir"
                        echo "✅ 容器已删除，目录已彻底清理。"
                    fi
                    sleep 2
                    read -n1 -r -p "回车继续..." key
                    ;;
                8)
                    echo "正在执行备份..."
                    timestamp=$(date +%Y%m%d%H%M%S)
                    [ ! -d "$nexterm_dir" ] && echo "❌ 数据目录不存在" && break
                    tar -czf "/home/docker/nexterm-${timestamp}.tar.gz" -C "$base_dir" data
                    echo "✅ 备份成功: /home/docker/nexterm-${timestamp}.tar.gz"
                    sleep 2
                    ;;
                9)
                    backups=($(ls -1t /home/docker/nexterm-*.tar.gz 2>/dev/null))
                    if [ ${#backups[@]} -eq 0 ]; then
                        echo "❌ 目录下未发现备份文件"
                    else
                        for i in "${!backups[@]}"; do echo "$((i+1)). $(basename ${backups[$i]})"; done
                        read -p "请选择恢复编号: " sel
                        restore_file="${backups[$((sel-1))]}"
                        read -p "请输入对应的原始加密密钥: " e_key
                        
                        docker rm -f $docker_name 2>/dev/null
                        rm -rf "$base_dir" && mkdir -p "$nexterm_dir"
                        tar -xzf "$restore_file" -C "$base_dir"
                        
                        docker run -d --name $docker_name -e ENCRYPTION_KEY=$e_key --restart always -p ${docker_port}:6989 -v $nexterm_dir:/app/data $docker_img
                        echo "✅ 恢复完成！"
                    fi
                    sleep 2
                    read -n1 -r -p "回车继续..." key
                    ;;
                0) break ;;
                *) echo "无效选择"; sleep 1 ;;
              esac
            done
            ;;

      49)
        echo "▶️ 正在启动 vaultwarden 安装..."
        run_local_first_app_script "▶️ 安装vaultwarden..." "/root/yingyong/vaultwarden.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/yingyong/vaultwarden.sh"
        echo "✅ vaultwarden 安装成功..."
        ;;

      50)

        PASSWORD="111111"

        docker_name="moontv"
        docker_img="ghcr.io/senshinya/moontv:latest"
        docker_port=3000
        docker_rum="docker run -d \
          --name moontv \
          --restart unless-stopped \
          -p 3000:3000 \
          -e PASSWORD=$PASSWORD \
          $docker_img"
        docker_describe="MoonTV 是一个 IPTV 播放平台，支持多种源解析"
        docker_url="项目地址: https://github.com/Senshinya/MoonTV"
        docker_use="echo \"✅ 设置密码: $PASSWORD\" && echo \"🌐 访问地址: http://localhost:$docker_port\""
        docker_passwd=""
        docker_app
          ;;

      51)
        clear
        echo "▶️ 正在运行极光面板一键脚本..."
        bash <(curl -fsSL https://raw.githubusercontent.com/zaixiangjian/deploy/main/install.sh)
        echo "✅ 极光面板脚本运行完成，若你选择了安装，请访问 http://服务器IP:8000"
        ;;

      52)
        run_local_first_app_script "▶️ 安装Emby..." "/root/yingyong/52Emby.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/yingyong/52Emby.sh"
        echo "✅ Emby 安装成功..."
        ;;

      53)
        run_local_first_app_script "▶️ 安装nextermSSH..." "/root/yingyong/nexterm.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/yingyong/nexterm.sh"
        echo "✅ nextermSSH 安装成功..."
        ;;

      54)
      while true; do
        clear
        echo "----------------------------"
        echo " 1. 安装并启动 webssh"
        echo " 2. 重设密码并重启服务"
        echo " 3. 卸载 webssh"
        echo " 0. 退出"
        echo "----------------------------"
        echo -n "请输入你的选择: "
        read choice

        case $choice in
          1)
            # 安装
            if [ ! -d /home/docker/webssh ]; then
              mkdir -p /home/docker/webssh > /dev/null 2>&1
            fi

            wget -O /home/docker/webssh/webssh_linux_amd64 https://github.com/zaixiangjian/ziyongcdn/releases/download/1.29/webssh_linux_amd64 > /dev/null 2>&1
            chmod +x /home/docker/webssh/webssh_linux_amd64

            password=$(tr -dc 'A-Za-z0-9' </dev/urandom | head -c 18)

            pkill -f /home/docker/webssh/webssh_linux_amd64 > /dev/null 2>&1 || true

            nohup /home/docker/webssh/webssh_linux_amd64 -p 5032 -a admin:$password >/dev/null 2>&1 &

            crontab -l 2>/dev/null | grep -v '/home/docker/webssh/webssh_linux_amd64' > /tmp/crontab.$$
            echo "@reboot sleep 10 && nohup /home/docker/webssh/webssh_linux_amd64 -p 5032 -a admin:$password >/dev/null 2>&1 &" >> /tmp/crontab.$$
            crontab /tmp/crontab.$$
            rm -f /tmp/crontab.$$

            echo
            echo "安装完成"
            echo "访问地址: http://$(hostname -I | awk '{print $1}'):5032"
            echo "账号: admin"
            echo "密码: $password"
            echo "密码只显示一次，请妥善保存！"
            read -p "按任意键返回菜单..."

            ;;
          2)
            # 重设密码
            if [ ! -x /home/docker/webssh/webssh_linux_amd64 ]; then
              echo "未检测到 webssh 服务，请先安装！"
              read -p "按任意键返回菜单..."
              continue
            fi

            password=$(tr -dc 'A-Za-z0-9' </dev/urandom | head -c 18)

            pkill -f /home/docker/webssh/webssh_linux_amd64 > /dev/null 2>&1 || true

            nohup /home/docker/webssh/webssh_linux_amd64 -p 5032 -a admin:$password >/dev/null 2>&1 &

            echo
            echo "密码已重置"
            echo "访问地址: http://$(hostname -I | awk '{print $1}'):5032"
            echo "账号: admin"
            echo "新密码: $password"
            echo "密码只显示一次，请妥善保存！"
            read -p "按任意键返回菜单..."

            ;;
          3)
            # 卸载
            echo "正在卸载 webssh..."
            pkill -f /home/docker/webssh/webssh_linux_amd64 > /dev/null 2>&1 || true
            crontab -l 2>/dev/null | grep -v '/home/docker/webssh/webssh_linux_amd64' | crontab -
            rm -rf /home/docker/webssh
            echo "卸载完成！"
            read -p "按任意键返回菜单..."
            ;;
          0)
            exit 0
            ;;
          *)
            echo "无效输入，请重新选择"
            read -p "按任意键继续..."
            ;;
        esac
      done
      ;;

55)
      INSTALL_PATH="/home/docker/openlist"
      SERVICE_FILE="/etc/systemd/system/openlist.service"
      
      echo "------------------------"
      echo "  OpenList 系统服务管理"
      echo "------------------------"
      echo " 1. 安装 OpenList (Systemd 守护运行)"
      echo " 2. 卸载 OpenList (完全清理)"
      echo " 0. 返回上一级"
      echo "------------------------"
      read -p "请输入选择 [0-2]: " sub_opt

      case $sub_opt in
        1)
          # --- 1. 下载与安装 ---
          mkdir -p "$INSTALL_PATH" > /dev/null 2>&1
          ARCH="amd64"
          [[ "$(uname -m)" == "aarch64" ]] && ARCH="arm64"
          
          echo "正在下载 OpenList ($ARCH)..."
          wget -O "$INSTALL_PATH/openlist.tar.gz" "https://github.com/zaixiangjian/ziyongcdn/releases/download/4.0.8/openlist-linux-$ARCH.tar.gz" > /dev/null 2>&1
          
          if [ ! -s "$INSTALL_PATH/openlist.tar.gz" ]; then
            echo "错误：下载失败！"
            return 1
          fi

          tar -xzf "$INSTALL_PATH/openlist.tar.gz" -C "$INSTALL_PATH/" > /dev/null 2>&1
          chmod +x "$INSTALL_PATH/openlist"

          # --- 2. 创建 Systemd 服务文件 ---
          echo "正在配置 Systemd 服务..."
          cat <<EOF > $SERVICE_FILE
[Unit]
Description=OpenList Service
After=network.target

[Service]
Type=simple
WorkingDirectory=$INSTALL_PATH
ExecStart=$INSTALL_PATH/openlist server
Restart=on-failure
RestartSec=5
StandardOutput=append:$INSTALL_PATH/openlist.log
StandardError=append:$INSTALL_PATH/openlist.log

[Install]
WantedBy=multi-user.target
EOF

          # --- 3. 启动服务 ---
          /bin/systemctl daemon-reload
          /bin/systemctl enable openlist > /dev/null 2>&1
          /bin/systemctl restart openlist

          echo "等待程序初始化并获取密码..."
          password=""
          for i in {1..15}; do
            sleep 1
            password=$(grep "initial password is:" "$INSTALL_PATH/openlist.log" | tail -n 1 | awk '{print $NF}')
            [ -n "$password" ] && break
          done

          ipv4=$(curl -s4 --max-time 3 ifconfig.me)

          clear
          echo "✅ OpenList 已通过 Systemd 安装成功"
          echo "------------------------------------------------"
          echo "服务状态：$(/bin/systemctl is-active openlist)"
          [ -n "$ipv4" ] && echo "访问地址：http://$ipv4:5244"
          [ -n "$password" ] && echo "初始密码：$password"
          echo "------------------------------------------------"
          echo "常用命令："
          echo "查看状态: systemctl status openlist"
          echo "停止服务: systemctl stop openlist"
          echo "查看日志: journalctl -u openlist -f"
          echo "------------------------------------------------"
          ;;

        2)
          # --- 卸载逻辑 ---
          echo "正在停止服务并清理残留..."
          /bin/systemctl stop openlist > /dev/null 2>&1
          /bin/systemctl disable openlist > /dev/null 2>&1
          rm -f "$SERVICE_FILE"
          /bin/systemctl daemon-reload
          /bin/systemctl reset-failed openlist > /dev/null 2>&1 || true
          docker rm -f openlist > /dev/null 2>&1 || true
          rm -rf "$INSTALL_PATH"
          
          # 清理旧的 crontab 防止冲突
          crontab -l 2>/dev/null | grep -v "$INSTALL_PATH/openlist" | crontab -
          
          echo "✅ 卸载完成！所有文件和服务已移除。"
          ;;
        *)
          return 0
          ;;
      esac
      
      echo ""
      read -p "按回车键继续..."
      ;;



      56)
      docker_name="umami"
      docker_img="docker.umami.is/umami-software/umami:postgresql-latest"
      docker_port=3000

      install_dir="/home/docker/umami"
      mkdir -p "$install_dir"

      umami_app_secret=$(openssl rand -hex 16)
      docker_rum="mkdir -p $install_dir && cd $install_dir && cat > docker-compose.yml <<UMAMI_EOF
version: '3.8'

services:
  umami-db:
    image: postgres:15
    container_name: umami-db
    restart: always
    environment:
      POSTGRES_DB: umami
      POSTGRES_USER: umami
      POSTGRES_PASSWORD: umami123
    volumes:
      - ./postgres:/var/lib/postgresql/data

  umami:
    image: docker.umami.is/umami-software/umami:postgresql-latest
    container_name: umami
    restart: always
    ports:
      - \"3000:3000\"
    environment:
      DATABASE_URL: postgres://umami:umami123@umami-db:5432/umami
      APP_SECRET: ${umami_app_secret}
    depends_on:
      - umami-db
UMAMI_EOF
docker compose up -d"

      docker_describe="Umami 网站流量统计系统，轻量、隐私友好"
      docker_url="GitHub: https://github.com/umami-software/umami"
      docker_use="echo -e '\033[32m访问地址：http://服务器IP:3000，默认账号：admin 默认密码：umami\033[0m'"
      docker_passwd=""
      docker_app
        ;;
    57)

      clear
      echo "Dify - 开源 AIGC 应用开发平台"
      echo "GitHub 项目地址: https://github.com/langgenius/dify"
      echo "功能介绍: 快速搭建属于自己的类 ChatGPT 平台，支持模型调用和 API 应用开发"
      echo
      echo "1. 安装 Dify"
      echo "2. 备份 Dify 数据"
      echo "3. 卸载 Dify"
      echo "4. 恢复 Dify 数据"
      read -p "请输入操作编号: " sub_choice

      dify_dir="/home/docker/dify"
      backup_dir="/home/docker"
      backup_prefix="dify"
      docker_compose_dir="${dify_dir}/docker"
      docker_compose_file="${docker_compose_dir}/docker-compose.yaml"  # 注意是 .yaml 不是 .yml
      docker_compose_env="${docker_compose_dir}/.env"
      local_ip=$(hostname -I | awk '{print $1}')
      ipv6_addr=$(ip -6 addr show scope global | grep inet6 | awk '{print $2}' | cut -d/ -f1 | head -n 1)

      case "$sub_choice" in
        1)
          mkdir -p /home/docker
          cd /home/docker || exit

          if [ -d "$dify_dir" ]; then
            echo "检测到已有 Dify 目录，正在更新代码..."
            cd "$dify_dir" || exit
            git pull
          else
            echo "正在克隆 Dify 仓库..."
            git clone https://github.com/langgenius/dify.git
            cd "$dify_dir" || exit
          fi

          cd "$docker_compose_dir" || exit

          # 复制 .env 配置文件（如果不存在就复制示例）
          if [ ! -f "$docker_compose_env" ]; then
            cp -f .env.example "$docker_compose_env"
          fi

          # 修改 .env 文件，设置端口变量为 8058 和 8443
          sed -i "s/^NGINX_PORT=.*/NGINX_PORT=8058/" "$docker_compose_env"
          sed -i "s/^NGINX_SSL_PORT=.*/NGINX_SSL_PORT=8443/" "$docker_compose_env"
          sed -i "s/^EXPOSE_NGINX_PORT=.*/EXPOSE_NGINX_PORT=8058/" "$docker_compose_env"
          sed -i "s/^EXPOSE_NGINX_SSL_PORT=.*/EXPOSE_NGINX_SSL_PORT=8443/" "$docker_compose_env"

          # 确认docker-compose.yaml中ports字段是使用变量映射端口
          # 这里不修改docker-compose.yaml的端口映射，默认使用环境变量

          echo "启动 Dify 容器..."
          if docker compose up -d; then
            echo "------------------------"
            echo "Dify 安装完成"
            echo "访问地址: http://${local_ip}:8058"
            [ -n "$ipv6_addr" ] && echo "http://[${ipv6_addr}]:8058"
          else
            echo "Dify 启动失败，请检查 Docker 和网络配置"
          fi
          ;;

        2)
          if [ -d "$dify_dir" ]; then
            timestamp=$(date +%Y%m%d%H%M%S)
            backup_file="${backup_prefix}-${timestamp}.tar.gz"
            tar -czf "${backup_dir}/${backup_file}" -C "$dify_dir" .
            echo "备份完成: ${backup_dir}/${backup_file}"
          else
            echo "未检测到安装目录，无法备份"
          fi
          ;;

        3)
          read -p "确认卸载 Dify？将删除 /home/docker/dify 目录及所有数据，且停止所有相关容器 [y/N]: " confirm
          if [[ "$confirm" =~ ^[Yy]$ ]]; then
            if [ -f "$docker_compose_file" ]; then
              docker compose -f "$docker_compose_file" down
            else
              echo "docker-compose.yaml 文件不存在，跳过停止容器"
            fi
            rm -rf "$dify_dir"
            echo "Dify 已卸载完成"
          else
            echo "操作已取消"
          fi
          ;;

        4)
          echo "可用备份文件："
          backups=($(ls -1t $backup_dir/${backup_prefix}-*.tar.gz 2>/dev/null))
          if [ ${#backups[@]} -eq 0 ]; then
            echo "无可用备份"
            break
          fi

          for i in "${!backups[@]}"; do
            echo "$((i+1)). $(basename ${backups[$i]})"
          done
          read -p "请输入备份编号（留空恢复最新）: " sel

          if [[ "$sel" =~ ^[0-9]+$ ]] && [ "$sel" -le "${#backups[@]}" ]; then
            restore_file="${backups[$((sel-1))]}"
          else
            restore_file="${backups[0]}"
          fi

          echo "恢复自: $(basename $restore_file)"

          if [ -f "$docker_compose_file" ]; then
            docker compose -f "$docker_compose_file" down
          else
            echo "docker-compose.yaml 文件不存在，跳过停止容器"
          fi

          rm -rf "$dify_dir"
          mkdir -p "$dify_dir"

          tar -xzf "$restore_file" -C "$dify_dir"

          cd "$docker_compose_dir" || exit

          echo "启动 Dify 容器..."
          if docker compose up -d; then
            echo "------------------------"
            echo "Dify 已恢复"
            echo "访问地址: http://${local_ip}:8058"
            [ -n "$ipv6_addr" ] && echo "http://[${ipv6_addr}]:8058"
          else
            echo "Dify 启动失败，请检查 Docker 和网络配置"
          fi
          ;;

        *)
          echo "无效选项"
          ;;
      esac

      read -p "按任意键继续..." -n1
      ;;


      58)
        run_local_first_app_script "▶️ 正在启动Caddy官方版..." "/root/yingyong/58caddy.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/main/yingyong/58caddy.sh" "linux_app_ports"
        echo "✅ Caddy官方版启动完成。"
        ;;


  59)
  
    # 放行端口规则
    ufw allow 21115:21119/tcp
    ufw allow 21116/udp
    ufw reload



    docker_name="hbbs"
    docker_img="rustdesk/rustdesk-server"
    docker_port=21116
    docker_rum="docker run --name hbbs -v /root/rustdesk/amd64:/root -td --net=host --restart=always rustdesk/rustdesk-server hbbs"

    docker_describe="rustdesk开源的远程桌面(服务端)，类似自己的向日葵私服。"
    docker_url="官网介绍: https://rustdesk.com/zh-cn/"
    docker_use="docker logs hbbs"
    docker_passwd="echo \"把你的IP和key记录下，会在远程桌面客户端中用到。去44选项装中继端吧！\""
    docker_app
      ;;
  
  60)

    # 放行端口规则
    ufw allow 21115:21119/tcp
    ufw allow 21116/udp
    ufw reload



    docker_name="hbbr"
    docker_img="rustdesk/rustdesk-server"
    docker_port=21116
    docker_rum="docker run --name hbbr -v /root/rustdesk/amd64:/root -td --net=host --restart=always rustdesk/rustdesk-server hbbr"

    docker_describe="rustdesk开源的远程桌面(中继端)，类似自己的向日葵私服。"
    docker_url="官网介绍: https://rustdesk.com/zh-cn/"
    docker_use="echo \"前往官网下载远程桌面的客户端: https://rustdesk.com/zh-cn/\""
    docker_passwd=""
    docker_app
      ;;




      61) 
      clear
      echo "🔄 更新系统..."
      apt update -y && apt upgrade -y

      echo "📦 安装 unzip 和 npm..."
      apt install -y unzip npm

      INSTALL_DIR="/root/rustdesk"
      DOWNLOAD_URL="https://github.com/rustdesk/rustdesk-server/releases/download/1.1.14/rustdesk-server-linux-amd64.zip"
      TMP_DIR="/root/rustdesk"

      echo "🗑 删除旧版本目录..."
      rm -rf $INSTALL_DIR
      mkdir -p $INSTALL_DIR

      echo "🌐 下载 RustDesk Server..."
      wget -O $TMP_DIR/rustdesk.zip "$DOWNLOAD_URL" || { echo "❌ 下载失败，检查链接或网络。"; exit 1; }

      echo "📂 解压到 $INSTALL_DIR ..."
      unzip -o $TMP_DIR/rustdesk.zip -d $INSTALL_DIR || { echo "❌ 解压失败。"; exit 1; }

      # 检查解压后的目录结构
      if [ ! -d "$INSTALL_DIR/amd64" ]; then
        echo "❌ 解压后的目录结构不正确，未找到 /root/rustdesk/amd64"
        exit 1
      fi

      echo "📦 安装 PM2..."
      npm install -g pm2 || { echo "❌ 安装 PM2 失败。"; exit 1; }

      echo "🚀 启动 hbbs / hbbr ..."
      cd $INSTALL_DIR/amd64 || { echo "❌ 进入 RustDesk 目录失败。"; exit 1; }

      pm2 delete hbbs >/dev/null 2>&1 || true
      pm2 delete hbbr >/dev/null 2>&1 || true

      pm2 start hbbs || { echo "❌ 启动 hbbs 失败。"; exit 1; }
      pm2 start hbbr || { echo "❌ 启动 hbbr 失败。"; exit 1; }

      echo "🧷 设置 PM2 开机启动..."
      pm2 startup || { echo "❌ 设置 PM2 开机启动失败。"; exit 1; }
      pm2 save || { echo "❌ 保存 PM2 配置失败。"; exit 1; }

      echo "====================================="
      echo "🎉 RustDesk Server 安装成功！"
      echo "📌 安装目录：$INSTALL_DIR"
      echo "📌 程序目录：$INSTALL_DIR/amd64"
      echo "🚀 hbbs / hbbr 已启动并开机自启"
      echo "====================================="

      # 放行端口 21115-21119/tcp 和 21116/udp
      echo "🔓 放行 RustDesk 所需的端口..."
      sudo ufw allow 21115:21119/tcp
      sudo ufw allow 21116/udp
      sudo ufw reload

      echo "⚡ 防火墙规则已更新，允许 RustDesk 所需的端口。"
      ;;


62)
        while true; do
            clear
            echo "--- X-UI 安装管理界面 ---"
            echo " 1. 安装原版 x-ui (vaxilu)"
            echo " 2. 安装增强版 3x-ui (mhsanaei)"
            echo " 0. 返回上一级菜单"
            echo "------------------------"
            echo "删除程序目录"
            echo "------------------------"
            echo "rm -rf /usr/local/x-ui
rm -rf /etc/x-ui"
            echo "------------------------"
            read -p "请输入选项 [0-2]: " sub_num

            case $sub_num in
                1)
                    echo "▶️ 开始安装原版 x-ui..."
                    bash <(curl -Ls https://raw.githubusercontent.com/vaxilu/x-ui/master/install.sh)
                    break # 安装完退出子循环，回到主菜单
                    ;;
                2)
                    echo "▶️ 开始安装增强版 3x-ui..."
                    bash <(curl -Ls https://raw.githubusercontent.com/mhsanaei/3x-ui/master/install.sh)
                    break
                    ;;
                0)
                    break # 跳出当前循环，返回主菜单
                    ;;
                *)
                    echo "❌ 输入错误，请重新选择"
                    sleep 1
                    ;;
            esac
        done
        ;;

      63)
        run_local_first_app_script "▶️ 安装RustFS..." "/root/yingyong/63RustFS.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/yingyong/63RustFS.sh"
        echo "✅ RustFS安装成功..."
        ;;

      64)
        run_local_first_app_script "▶️ 安装SeaweedFS..." "/root/yingyong/64SeaweedFS.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/yingyong/64SeaweedFS.sh"
        echo "✅ SeaweedFS安装成功..."
        ;;

      65)
        run_local_first_app_script "▶️ CaddyDNS版..." "/root/yingyong/65caddycloudflaredns.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/main/yingyong/65caddycloudflaredns.sh" "linux_app_ports"
        echo "✅ CaddyDNS版完成。"
        ;;

      66)
        run_local_first_app_script "▶️ HAProxy-WireGuard..." "/root/yingyong/66HAProxy-WireGuard.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/main/yingyong/66HAProxy-WireGuard.sh" "linux_app_ports"
        echo "✅ HAProxy-WireGuard 完成。"
        ;;



        67)
            # 交互式输入
            read -p "请输入 ownCloud 访问 IP（回车自动获取公网IP）: " user_ip
            if [ -z "$user_ip" ]; then
                user_ip=$(curl -s https://api.ipify.org)
                echo "自动获取公网IP: $user_ip"
            fi

            read -p "请输入访问域名（回车使用默认 www.wangpan.dev）: " user_domain
            if [ -z "$user_domain" ]; then
                user_domain="www.wangpan.dev"
                echo "使用默认域名: $user_domain"
            fi

            docker_name="owncloud"
            docker_img="owncloud/server:latest"
            docker_port=5210
            docker_rum="docker run -d \
                --name owncloud \
                --restart=unless-stopped \
                -p 5210:8080 \
                -v /home/docker/owncloud/data:/mnt/data \
                -e OWNCLOUD_DOMAIN=${user_ip},${user_domain} \
                -e OWNCLOUD_TRUSTED_DOMAINS=${user_ip},${user_domain} \
                -e OWNCLOUD_ADMIN_USERNAME=admin \
                -e OWNCLOUD_ADMIN_PASSWORD=admin123 \
                -e OWNCLOUD_DB_TYPE=sqlite \
                owncloud/server:latest"

            docker_describe="ownCloud 私有云文件存储，支持网页访问，SQLite 轻量版"
            docker_url="官网介绍: https://owncloud.com/"
            docker_use="echo -e '\033[32m访问地址：http://${user_ip}:5210 或 http://${user_domain}:5210\033[0m\n默认账号：admin 默认密码：admin'"

            docker_passwd=""

            docker_app
        ;;



      68)
        clear
        echo "▶️ 安装M38u8..."
        bash <(curl -fsSL https://raw.githubusercontent.com/zaixiangjian/sh/main/m3u8xiazai.sh)
        echo "✅ 安装M38u8完成 。"
        ;;

    69)
        docker_name="it-tools"
        docker_img="corentinth/it-tools:latest"
        docker_port=8064
        docker_rum="docker run -d \
                        --name it-tools \
                        --restart always \
                        -p ${docker_port}:80 \
                        -v /home/docker/it-tools/data:/data \
                        ${docker_img}"
        docker_describe="对开发人员和 IT 工作者来说非常有用的工具"
        docker_url="官网介绍: https://github.com/CorentinTh/it-tools"
        docker_use=""
        docker_passwd=""
        docker_app
    ;;



    70)
        docker_name="pansou"
        docker_img="ghcr.io/fish2018/pansou-web"
        docker_port=8107
        docker_rum="docker run -d \
                        --name pansou \
                        --restart always \
                        -p ${docker_port}:80 \
                        -v /home/docker/pansou/data:/app/data \
                        -v /home/docker/pansou/logs:/app/logs \
                        -e ENABLED_PLUGINS=hunhepan,jikepan,panwiki,pansearch,panta,qupansou,susu,thepiratebay,wanou,xuexizhinan,panyq,zhizhen,labi,muou,ouge,shandian,duoduo,huban,cyg,erxiao,miaoso,fox4k,pianku,clmao,wuji,cldi,xiaozhang,libvio,leijing,xb6v,xys,ddys,hdmoli,yuhuage,u3c3,javdb,clxiong,jutoushe,sdso,xiaoji,xdyh,haisou,bixin,djgou,nyaa,xinjuc,aikanzy,qupanshe,xdpan,discourse,yunsou,ahhhhfs,nsgame,gying \
                        ${docker_img}"
        docker_describe="PanSou 是一个高性能的网盘资源搜索 API 服务。"
        docker_url="官网介绍: https://github.com/fish2018/pansou"
        docker_use=""
        docker_passwd=""
        docker_app
    ;;



    71)
        docker_name="zfile"
        docker_img="zhaojun1998/zfile:latest"
        docker_port=8109
        docker_rum="docker run -d \
                        --name zfile \
                        --restart always \
                        -p ${docker_port}:8080 \
                        -v /home/docker/zfile/db:/root/.zfile-v4/db \
                        -v /home/docker/zfile/logs:/root/.zfile-v4/logs \
                        -v /home/docker/zfile/file:/data/file \
                        -v /home/docker/zfile/application.properties:/root/.zfile-v4/application.properties \
                        ${docker_img}"
        docker_describe="是一个适用于个人或小团队的在线网盘程序。"
        docker_url="官网介绍: https://github.com/zfile-dev/zfile"
        docker_use=""
        docker_passwd=""
        docker_app
    ;;

      72)
        clear
        echo "▶️ 安装discourse论坛..."
        bash <(curl -fsSL https://raw.githubusercontent.com/zaixiangjian/sh/main/discourse.sh)
        echo "✅ 安装discourse论坛 。"
        ;;

      73)
        run_local_first_app_script "▶️ 安装Matrix..." "/root/yingyong/73Matrix.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/yingyong/73Matrix.sh"
        echo "✅ Matrix安装成功..."
        ;;

      74)
        run_local_first_app_script "▶️ 安装Mattermost..." "/root/yingyong/74Mattermost.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/yingyong/74Mattermost.sh"
        echo "✅ Mattermost安装成功..."
        ;;

75)
while true; do
    clear
    echo "------------------------------------------------"
    echo "      Certimate SSL 证书管理工具 编译脚本"
    echo "------------------------------------------------"
    echo "【源码与镜像管理】"
    echo "1) 安装环境并修复 Docker"
    echo "2) 一键克隆源码并构建镜像"
    echo "3) 登录 Docker Hub"
    echo "4) 推送镜像到 Docker Hub"
    echo "------------------------------------------------"
    echo "【容器部署管理】"
    echo "11) 部署/启动 Certimate (/home/docker/certimate)"
    echo "12) 更新镜像到最新版本"
    echo "13) 卸载 Certimate"
    echo "0) 返回主菜单"
    echo "------------------------------------------------"
    read -p "请输入操作编号: " ct_choice

    # 核心变量配置
    my_github_url="https://github.com/zaixiangjian/certimate.git"
    my_docker_img="zaixiangjian/certimate:latest"


    case $ct_choice in
            1)
                echo -e "\n--- [1/3] 正在修复系统基础环境 ---"
                sudo rm /var/lib/dpkg/lock-frontend /var/lib/apt/lists/lock &>/dev/null
                sudo dpkg --configure -a
                sudo apt --fix-broken install -y
                
                echo -e "\n--- [2/3] 更新基础工具 ---"
                sudo apt update && sudo apt install -y git curl ca-certificates
                
                echo -e "\n--- [3/3] 检查并启动 Docker ---"
                if ! command -v docker &> /dev/null; then
                    curl -fsSL https://get.docker.com | bash -
                fi
                sudo systemctl enable --now docker
                sudo chmod 666 /var/run/docker.sock
                echo -e "\n✅ 环境准备就绪！"
                read -n1 -r -p "回车继续..." key
                ;;

            2)
                echo -e "\n--- 正在同步 Certimate 最新源码 ---"
                mkdir -p "$build_dir" && cd "$build_dir"
                [ -d "certimate" ] && rm -rf certimate
                
                git clone --depth 1 "$my_github_url"
                cd certimate
                
                echo -e "\n--- 开始执行 Docker 编译 (使用项目默认配置) ---"
                # 直接使用源码中的 Dockerfile 进行构建
                sudo docker build -t "$my_docker_img" .
                
                if [ $? -eq 0 ]; then
                    echo -e "\n✅ Certimate 镜像构建成功！"
                else
                    echo -e "\n❌ 编译失败，请检查 Dockerfile 内容或网络环境。"
                fi
                read -n1 -r -p "回车继续..." key
                ;;

            3)
                sudo docker login
                read -n1 -r -p "回车继续..." key
                ;;

            4)
                echo "正在推送镜像到 Docker Hub..."
                sudo docker push "$my_docker_img"
                read -n1 -r -p "回车继续..." key
                ;;

        11)
            echo "--- 部署/启动 Certimate ---"
            sudo docker rm -f certimate &>/dev/null
            mkdir -p "$install_dir/data"
            sudo chmod -R 777 "$install_dir/data"
            sudo docker run -d \
                --name certimate \
                --restart unless-stopped \
                -p 8090:8090 \
                -v /etc/localtime:/etc/localtime:ro \
                -v /etc/timezone:/etc/timezone:ro \
                -v "$install_dir/data:/app/pb_data" \
                "$my_docker_img"
            if [ $? -eq 0 ]; then
                loc_v4=$(hostname -I | awk '{print $1}')
                echo "✅ 启动成功！访问 http://$loc_v4:8090"
            else
                echo "❌ 启动失败"
            fi
                echo "账号"
                echo "admin@certimate.fun"
                echo "密码"
                echo "1234567890"
            read -n1 -r -p "回车继续..." key
            ;;

        12)
            echo "--- 拉取最新镜像 ---"
            sudo docker pull "$my_docker_img"
            echo "✅ 镜像已更新"
            read -n1 -r -p "回车继续..." key
            ;;


        13)
            echo "--- 卸载 Certimate ---"
            sudo docker rm -f certimate &>/dev/null
            sudo docker rmi "$my_docker_img" &>/dev/null
            sudo rm -rf "$install_dir"
            echo "✅ 已卸载完成"
            read -n1 -r -p "回车继续..." key
            ;;

            0) break ;;
            *) echo "无效选择"; sleep 1 ;;
        esac
    done
    ;;


76)

# 随机生成 ADMIN_TOKEN
ADMIN_TOKEN=$(head /dev/urandom | tr -dc A-Za-z0-9 | head -c20)

# 自动获取本机 IP（取第一个非 127.0.0.1 的 IP）
HOST_IP=$(hostname -I | awk '{print $1}')

docker_name="vaultwarden"
docker_img="vaultwarden/server"
docker_port=3280

# 安装目录改为 /home/web/vaultwarden
install_dir="/home/web/vaultwarden"
mkdir -p "$install_dir"

docker_rum="docker run -d \
                --name vaultwarden \
                -e SIGNUPS_ALLOWED=false \
                -e ADMIN_TOKEN=$ADMIN_TOKEN \
                --restart always \
                -p 3280:80 \
                -v $install_dir/data:/data \
                vaultwarden/server"

docker_describe="更改false改为true可注册，一个开源的 Bitwarden 服务端实现（禁止注册，自动生成管理员 Token，无 SMTP 设置）"
docker_url="官网介绍: https://github.com/dani-garcia/vaultwarden"
docker_use="echo \"✅ Vaultwarden 管理员 Token: $ADMIN_TOKEN\" && echo \"🌐 Web 访问: http://$HOST_IP:3280\""
docker_passwd=""
docker_app
;;





      77)
        clear
        echo "▶️ 全部caddy与nginx邮箱安装..."
        bash <(curl -fsSL https://raw.githubusercontent.com/zaixiangjian/sh/main/mailnginxcaddy.sh)
        echo "✅ caddy与nginx邮箱安装完成..."
        ;;




      78)
        clear
        echo "▶️ mailcow-dockerized邮箱安装..."
        bash <(curl -fsSL https://raw.githubusercontent.com/zaixiangjian/sh/main/mailcaddy.sh)
        echo "✅ mailcow-dockerized邮箱安装完成..."
        ;;






79)
            clear
            echo "Nexterm - 基于 Web 的终端访问工具 (zaixiangjian 编译版)"
            echo "官方 GitHub: https://github.com/gnmyt/Nexterm"
            echo "功能介绍: 使用浏览器远程访问主机终端，支持 SSH、VNC、RDP 及 SFTP"
            echo "------------------------------------------------"
            echo "1. 安装 Nexterm"
            echo "2. 备份 Nexterm"
            echo "------------------------------------------------"
            echo "3. 卸载 Nexterm (彻底删除本地数据)"
            echo "------------------------------------------------"
            echo "4. 恢复 Nexterm"
            echo "99. 更新 Nexterm 镜像 (自动继承配置)"
            echo "0. 返回主菜单"
            echo "------------------------------------------------"
            read -p "请输入操作编号: " sub_choice

            # 配置信息
            base_dir="/home/docker/nexterm"
            nexterm_dir="/home/docker/nexterm/data"
            backup_dir="/home/docker"
            backup_prefix="nexterm"
            docker_name="nexterm"
            docker_img="zaixiangjian/nexterm:latest"
            docker_port=6989

            local_ip=$(hostname -I | awk '{print $1}')
            ipv6_addr=$(ip -6 addr show scope global | grep inet6 | awk '{print $2}' | cut -d/ -f1 | head -n 1)

            case "$sub_choice" in
                1)
                    if docker ps -a --format '{{.Names}}' | grep -qw $docker_name; then
                        echo "$docker_name 已经安装完成"
                    else
                        encryption_key=$(openssl rand -hex 32)
                        mkdir -p $nexterm_dir
                        docker run -d \
                            --name $docker_name \
                            -e ENCRYPTION_KEY=$encryption_key \
                            --restart always \
                            -p ${docker_port}:6989 \
                            -v $nexterm_dir:/app/data \
                            $docker_img
                        echo "------------------------------------------------"
                        echo "✅ $docker_name 安装成功"
                        echo "加密密钥为: $encryption_key (请务必保存)"
                    fi
                    ;;
                2)
                    echo "正在备份..."
                    timestamp=$(date +%Y%m%d%H%M%S)
                    backup_file="${backup_prefix}-${timestamp}.tar.gz"
                    [ ! -d "$nexterm_dir" ] && echo "错误: 目录不存在" && break
                    tar -czf "${backup_dir}/${backup_file}" -C "$base_dir" data
                    echo "✅ 备份成功！保存为: ${backup_dir}/${backup_file}"
                    ls -t ${backup_dir}/${backup_prefix}-*.tar.gz | sed -n '4,$p' | xargs -r rm -f
                    ;;
                3)
                    read -p "🚨 确认卸载并彻底删除数据？将执行 [rm -rf $base_dir] [y/N]: " confirm
                    if [[ "$confirm" =~ ^[Yy]$ ]]; then
                        echo "正在停止并删除容器..."
                        docker rm -f $docker_name 2>/dev/null
                        echo "正在清理本地文件夹..."
                        rm -rf "$base_dir"
                        echo "✅ Nexterm 已彻底卸载，数据已清空。"
                    else
                        echo "操作已取消。"
                    fi
                    ;;
                4)
                    echo "可用备份清单："
                    backups=($(ls -1t $backup_dir/${backup_prefix}-*.tar.gz 2>/dev/null))
                    [ ${#backups[@]} -eq 0 ] && echo "❌ 无备份" && break
                    for i in "${!backups[@]}"; do echo "$((i+1)). $(basename ${backups[$i]})"; done
                    read -p "选择编号: " sel
                    restore_file="${backups[$((sel-1))]:-${backups[0]}}"
                    
                    read -p "请输入原始加密密钥: " encryption_key
                    [ -z "$encryption_key" ] && echo "密钥不能为空" && break

                    docker rm -f $docker_name 2>/dev/null
                    rm -rf "$base_dir"
                    mkdir -p "$nexterm_dir"
                    tar -xzf "$restore_file" -C "$base_dir"
                    
                    docker run -d --name $docker_name -e ENCRYPTION_KEY=$encryption_key --restart always -p ${docker_port}:6989 -v $nexterm_dir:/app/data $docker_img
                    echo "✅ 数据已恢复。"
                    ;;
                99)
                    echo "检查更新中..."
                    old_key=$(docker inspect --format='{{range .Config.Env}}{{println .}}{{end}}' $docker_name 2>/dev/null | grep ENCRYPTION_KEY | cut -d'=' -f2)
                    if [ -z "$old_key" ]; then
                        echo "❌ 容器未运行，无法自动获取密钥。"
                    else
                        docker pull $docker_img
                        docker rm -f $docker_name 2>/dev/null
                        docker run -d --name $docker_name -e ENCRYPTION_KEY=$old_key --restart always -p ${docker_port}:6989 -v $nexterm_dir:/app/data $docker_img
                        echo "✅ 更新完成！"
                    fi
                    ;;
                0) break ;;
                *) echo "无效选项" ;;
            esac
            read -p "按任意键继续..." -n1
            ;;


80)
while true; do

  clear
  echo -e "------------------------------------------------"
  echo -e "         Sun-Panel 镜像维护工具"
  echo -e "------------------------------------------------"
  echo -e "21) 安装依赖环境 (Node.js, pnpm, Docker)"
  echo -e "22) 克隆源码并编译 Docker 镜像"
  echo -e "23) 登录 Docker Hub"
  echo -e "24) 推送镜像到 Docker Hub (zaixiangjian/sun-panel:latest)"
  echo -e "5) 安装并运行 sun-panel 容器 (/home/docker/sun-panel)"
  echo -e "6) 更新已安装容器"
  echo -e "7) 卸载 sun-panel 并删除 /home/docker/sun-panel"
  echo -e "8) 备份 sun-panel 数据到 /home/docker"
  echo -e "9) 恢复 sun-panel 数据并自动启动"
  echo -e "0) 返回主菜单"
  echo -e "------------------------------------------------"
  read -e -p "请输入选择: " choice

  case $choice in
    21)
      echo -e "\n🚀 安装依赖环境..."
      apt update && apt install -y curl git build-essential lsb-release ca-certificates gnupg
      curl -fsSL https://deb.nodesource.com/setup_18.x | bash -
      apt install -y nodejs
      npm install -g pnpm

      if ! command -v docker &>/dev/null; then
        echo "安装 Docker..."
        mkdir -p /etc/apt/keyrings
        curl -fsSL https://download.docker.com/linux/debian/gpg | gpg --dearmor -o /etc/apt/keyrings/docker.gpg
        echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/debian $(lsb_release -cs) stable" | tee /etc/apt/sources.list.d/docker.list > /dev/null
        apt update
        apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
      else
        echo "Docker 已安装，跳过。"
      fi
      sleep 2
      read -n1 -r -p "回车继续..." key
      ;;

    22)
      echo -e "\n📂 克隆源码并编译 Docker 镜像..."
      mkdir -p /home/docker
      cd /home/docker
      rm -rf sun-panel
      git clone https://github.com/zaixiangjian/sun-panel.git
      cd sun-panel
      git checkout dev
      git pull

      echo -e "\n📝 修改 package.json build 脚本..."
      sed -i 's/"build": "run-p add-version type-check build-only"/"build": "run-p add-version build-only"/' package.json

      echo -e "\n📦 安装依赖..."
      pnpm install

      echo -e "\n🏗️ 编译前端..."
      pnpm build

      echo -e "\n📦 安装 go-bindata 工具..."
      go install github.com/elazarl/go-bindata-assetfs/...@latest

      echo -e "\n🏗️ 生成 Go 绑定资源..."
      cd service
      go-bindata-assetfs -o assets/bindata.go -pkg assets ../dist/assets/...

      echo -e "\n🏗️ 编译 Go 后端..."
      go build -o /home/docker/sun-panel/sun-panel main.go

      echo -e "\n🐳 构建 Docker 镜像 sun-panel:latest ..."
      cd /home/docker/sun-panel
      docker build -t sun-panel .

      echo -e "\n✅ 编译和 Docker 构建完成！"
      sleep 2
      read -n1 -r -p "回车继续..." key
      ;;

    23)
      echo -e "\n🔑 登录 Docker Hub ..."
      docker login
      read -n1 -r -p "回车继续..." key
      ;;

    24)
      echo -e "\n📤 推送镜像到 Docker Hub ..."
      docker tag sun-panel zaixiangjian/sun-panel:latest
      docker push zaixiangjian/sun-panel:latest
      if [ $? -eq 0 ]; then
        echo -e "✅ 镜像上传成功！"
      else
        echo -e "❌ 上传失败，请先登录 Docker Hub"
      fi
      sleep 2
      read -n1 -r -p "回车继续..." key
      ;;


5)
  echo -e "\n📦 安装并运行 sun-panel 容器..."

  DEFAULT_DIR="/home/docker/sun-panel"
  DEFAULT_PORT="3002"

  read -e -p "请输入宿主机目录 [默认: $DEFAULT_DIR]: " HOST_DIR
  HOST_DIR=${HOST_DIR:-$DEFAULT_DIR}

  read -e -p "请输入宿主机端口 [默认: $DEFAULT_PORT]: " HOST_PORT
  HOST_PORT=${HOST_PORT:-$DEFAULT_PORT}

  # 创建必要的子目录
  mkdir -p "$HOST_DIR"/{conf,data,database,lang,runtime}

  # 停止并删除已有容器
  docker stop sun-panel 2>/dev/null || true
  docker rm sun-panel 2>/dev/null || true

  # 启动容器，挂载全部目录
  docker run -d \
    --name sun-panel \
    --restart unless-stopped \
    -v "$HOST_DIR/conf":/app/conf \
    -v "$HOST_DIR/data":/app/data \
    -v "$HOST_DIR/database":/app/database \
    -v "$HOST_DIR/lang":/app/lang \
    -v "$HOST_DIR/runtime":/app/runtime \
    -p "$HOST_PORT":3002 \
    zaixiangjian/sun-panel:latest

  # 获取本机 IP
  HOST_IP=$(ip route get 1.1.1.1 2>/dev/null | awk '{print $7; exit}')
  [ -z "$HOST_IP" ] && HOST_IP=$(hostname -I | awk '{print $1}')

  echo -e "\n✅ 安装完成！"
  echo -e "👉 访问地址: http://${HOST_IP}:${HOST_PORT}"
  echo -e "账号: admin@sun.cc"
  echo -e "密码: 12345678"
  read -n1 -r -p "回车继续..." key
  ;;

6)
  echo -e "\n🔄 更新已安装容器..."
  DEFAULT_DIR="/home/docker/sun-panel"
  DEFAULT_PORT="3002"

  # 停止并删除旧容器
  docker stop sun-panel 2>/dev/null || true
  docker rm sun-panel 2>/dev/null || true

  # 拉取最新镜像
  docker pull zaixiangjian/sun-panel:latest

  # 重新运行容器，挂载完整目录
  docker run -d \
    --name sun-panel \
    --restart unless-stopped \
    -v "$DEFAULT_DIR/conf":/app/conf \
    -v "$DEFAULT_DIR/data":/app/data \
    -v "$DEFAULT_DIR/database":/app/database \
    -v "$DEFAULT_DIR/lang":/app/lang \
    -v "$DEFAULT_DIR/runtime":/app/runtime \
    -p "$DEFAULT_PORT":3002 \
    zaixiangjian/sun-panel:latest

  # 获取本机 IP
  HOST_IP=$(ip route get 1.1.1.1 2>/dev/null | awk '{print $7; exit}')
  [ -z "$HOST_IP" ] && HOST_IP=$(hostname -I | awk '{print $1}')

  echo -e "\n✅ 更新完成！访问地址: http://${HOST_IP}:${DEFAULT_PORT}"
  read -n1 -r -p "回车继续..." key
  ;;


    7)
      echo -e "\n🗑️ 卸载 sun-panel 并删除目录..."
      docker stop sun-panel 2>/dev/null || true
      docker rm sun-panel 2>/dev/null || true
      rm -rf /home/docker/sun-panel
      echo -e "\n✅ 已卸载并删除 /home/docker/sun-panel"
      read -n1 -r -p "回车继续..." key
      ;;

8)
  echo -e "\n📦 备份 sun-panel 数据..."

  BACKUP_DIR="/home/docker"
  BACKUP_NAME="sun-panel-backup-$(date +%Y%m%d_%H%M%S).tar.gz"
  CONTAINER_DATA="/home/docker/sun-panel"

  if [ ! -d "$CONTAINER_DATA" ]; then
    echo -e "❌ 数据目录不存在：$CONTAINER_DATA"
    read -n1 -r -p "回车继续..." key
    break
  fi

  tar -czf "$BACKUP_DIR/$BACKUP_NAME" -C "$CONTAINER_DATA" .

  if [ $? -eq 0 ]; then
    echo -e "✅ 备份成功：$BACKUP_DIR/$BACKUP_NAME"
  else
    echo -e "❌ 备份失败"
  fi

  read -n1 -r -p "回车继续..." key
  ;;


9)
  echo -e "\n♻️ 恢复 sun-panel 数据并启动容器..."

  DEFAULT_DIR="/home/docker/sun-panel"
  DEFAULT_PORT="3002"
  BACKUP_DIR="/home/docker"

  # 获取最新备份文件
  LATEST_BACKUP=$(ls -t $BACKUP_DIR/sun-panel-backup-*.tar.gz 2>/dev/null | head -n1)

  if [ -z "$LATEST_BACKUP" ]; then
    echo -e "❌ 没有找到任何备份文件"
    read -n1 -r -p "回车继续..." key
    break
  fi

  echo -e "\n📂 可用备份文件："
  ls -lh $BACKUP_DIR/sun-panel-backup-*.tar.gz 2>/dev/null
  echo -e "最新备份: $(basename "$LATEST_BACKUP")"

  read -e -p "请输入要恢复的备份文件名 [回车使用最新]: " BACKUP_FILE
  BACKUP_FILE=${BACKUP_FILE:-$(basename "$LATEST_BACKUP")}

  if [ ! -f "$BACKUP_DIR/$BACKUP_FILE" ]; then
    echo -e "❌ 备份文件不存在"
    read -n1 -r -p "回车继续..." key
    break
  fi

  read -e -p "恢复目录 [默认: $DEFAULT_DIR]: " HOST_DIR
  HOST_DIR=${HOST_DIR:-$DEFAULT_DIR}

  read -e -p "宿主机端口 [默认: $DEFAULT_PORT]: " HOST_PORT
  HOST_PORT=${HOST_PORT:-$DEFAULT_PORT}

  # 停止并删除旧容器
  docker stop sun-panel 2>/dev/null || true
  docker rm sun-panel 2>/dev/null || true

  # 清空并恢复数据
  rm -rf "$HOST_DIR"
  mkdir -p "$HOST_DIR"
  tar -xzf "$BACKUP_DIR/$BACKUP_FILE" -C "$HOST_DIR"

  # 确保挂载所有子目录
  mkdir -p "$HOST_DIR"/{conf,data,database,lang,runtime}

  # 启动容器
  docker run -d \
    --name sun-panel \
    --restart unless-stopped \
    -v "$HOST_DIR/conf":/app/conf \
    -v "$HOST_DIR/data":/app/data \
    -v "$HOST_DIR/database":/app/database \
    -v "$HOST_DIR/lang":/app/lang \
    -v "$HOST_DIR/runtime":/app/runtime \
    -p "$HOST_PORT":3002 \
    zaixiangjian/sun-panel:latest

  # 获取本机 IP
  HOST_IP=$(ip route get 1.1.1.1 2>/dev/null | awk '{print $7; exit}')
  [ -z "$HOST_IP" ] && HOST_IP=$(hostname -I | awk '{print $1}')

  echo -e "\n✅ 恢复完成并已启动"
  echo -e "👉 访问地址: http://${HOST_IP}:${HOST_PORT}"
  read -n1 -r -p "回车继续..." key
  ;;

    0)
      break
      ;;

    *)
      echo "输入错误"
      read -n1 -r -p "回车继续..." key
      ;;
  esac
done
;;


81)
        # 内部函数：更新 Hosts 回流
        update_sun_panel_hosts() {
            echo "🌐 正在配置本地回环地址 (Hosts)..."
            local domains=("api.sun-panel.top" "www.sun-panel.top" "pro.sun-panel.top" "sun-panel.top")
            for dom in "${domains[@]}"; do
                if ! grep -qE "127.0.0.1[[:space:]]+$dom" /etc/hosts; then
                    echo "127.0.0.1    $dom" >> /etc/hosts
                fi
                if ! grep -qE "::1[[:space:]]+$dom" /etc/hosts; then
                    echo "::1          $dom" >> /etc/hosts
                fi
            done
        }

        while true; do
            clear
            echo "------------------------------------------------"
            echo "          Sun-Panel 管理工具 (v1.8.1)"
            echo "------------------------------------------------"
            echo "1. 安装 Sun-Panel"
            echo "2. 卸载 Sun-Panel (含启动任务与目录)"
            echo "3. 备份 Sun-Panel (.tar.gz)"
            echo "4. 恢复 Sun-Panel (智能检索/默认最新)"
            echo "0. 返回上一级"
            echo "------------------------------------------------"
            read -e -p "请输入你的选择: " sub_choice

            PANEL_DIR="/home/docker/sun-panel"
            BACKUP_DIR="/home/docker"
            SERVICE_FILE="/etc/systemd/system/sun-panel.service"

            case $sub_choice in
                1)
                    echo "📦 正在安装 Sun-Panel..."
                    # 强力清理旧环境
                    systemctl stop sun-panel 2>/dev/null
                    systemctl disable sun-panel 2>/dev/null
                    fuser -k 3002/tcp 2>/dev/null 
                    pkill -f "sun-panel" 2>/dev/null
                    
                    mkdir -p "$PANEL_DIR"
                    cd "$PANEL_DIR" || continue
                    
                    echo "📥 正在下载资源包..."
                    wget -q --show-progress -O sun-panel.tar.gz https://github.com/zaixiangjian/ziyongcdn/releases/download/1.8.1/sun-panel_v1.8.1_linux_amd64.tar.gz
                    
                    echo "📦 正在解压并整理环境..."
                    tar -xzf sun-panel.tar.gz
                    if [ -d "sun-panel_v1.8.1_linux_amd64" ]; then
                        cp -rn sun-panel_v1.8.1_linux_amd64/* ./
                        rm -rf sun-panel_v1.8.1_linux_amd64
                    fi
                    rm -f sun-panel.tar.gz
                    chmod +x sun-panel
                    
                    update_sun_panel_hosts
                    
                    echo "⚙️ 写入服务配置..."
                    cat <<EOF > "$SERVICE_FILE"
[Unit]
Description=Sun-Panel Service
After=network.target

[Service]
Type=simple
User=root
WorkingDirectory=$PANEL_DIR
ExecStart=$PANEL_DIR/sun-panel
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

                    echo "🚀 启动服务..."
                    systemctl daemon-reload
                    systemctl enable sun-panel
                    systemctl start sun-panel
                    
                    echo "⏳ 正在验证端口 (3002)..."
                    sleep 5
                    if ss -tuln | grep -q ":3002 "; then
                        echo "✅ 安装完成！服务已在端口 3002 成功运行。"
                        echo "------------------------------------------------"
                        echo "账号: admin@sun.cc | 密码: 12345678"
                        echo "------------------------------------------------"
                    else
                        echo "⚠️ 服务已启动但端口未监听，请稍后检查。"
                        journalctl -u sun-panel -n 10 --no-pager
                    fi
                    read -n1 -r -p "回车返回菜单..."
                    ;;

                2)
                    echo "🗑️ 正在彻底卸载 Sun-Panel..."
                    # 1. 停止服务
                    echo "🛑 停止并禁用启动任务..."
                    systemctl stop sun-panel 2>/dev/null
                    systemctl disable sun-panel 2>/dev/null
                    
                    # 2. 删除服务文件
                    echo "📄 移除服务配置文件..."
                    rm -f "$SERVICE_FILE"
                    systemctl daemon-reload
                    systemctl reset-failed
                    
                    # 3. 清理残留进程
                    fuser -k 3002/tcp 2>/dev/null
                    pkill -f "sun-panel" 2>/dev/null
                    
                    # 4. 删除本地目录
                    echo "📂 删除程序目录: $PANEL_DIR"
                    rm -rf "$PANEL_DIR"
                    
                    echo "✅ 卸载完成！所有启动任务及本地目录已清除。"
                    read -n1 -r -p "回车返回菜单..."
                    ;;

                3)
                    echo "💾 正在压缩备份至 $BACKUP_DIR..."
                    BACKUP_FILE="sun-panel-backup-$(date +%Y%m%d%H%M%S).tar.gz"
                    tar -czf "$BACKUP_DIR/$BACKUP_FILE" --exclude="*.tar.gz" -C "$PANEL_DIR" .
                    echo "✅ 备份成功: $BACKUP_FILE"
                    read -n1 -r -p "回车返回菜单..."
                    ;;

                4)
                    echo "♻️ 恢复 Sun-Panel..."
                    mapfile -t backups < <(ls -t $BACKUP_DIR/sun-panel-backup-*.tar.gz 2>/dev/null)

                    if [ ${#backups[@]} -eq 0 ]; then
                        echo "❌ 未找到备份文件。"; read -n1 -r -p "回车返回..."; continue
                    fi

                    echo "💡 请选择备份（回车默认最新备份）:"
                    for i in "${!backups[@]}"; do
                        echo "  $((i+1)). $(basename "${backups[$i]}")"
                    done

                    read -p "选择序号: " b_idx
                    b_idx=${b_idx:-1}
                    SELECTED_BACKUP="${backups[$((b_idx-1))]}"

                    echo "🔄 正在恢复环境..."
                    systemctl stop sun-panel 2>/dev/null
                    fuser -k 3002/tcp 2>/dev/null
                    pkill -f "sun-panel" 2>/dev/null
                    
                    rm -rf "$PANEL_DIR"
                    mkdir -p "$PANEL_DIR"

                    echo "📦 正在解压备份数据..."
                    tar -xzf "$SELECTED_BACKUP" -C "$PANEL_DIR"
                    chmod +x "$PANEL_DIR/sun-panel"
                    update_sun_panel_hosts

                    echo "⚙️ 重构服务配置..."
                    cat <<EOF > "$SERVICE_FILE"
[Unit]
Description=Sun-Panel Service
After=network.target

[Service]
Type=simple
User=root
WorkingDirectory=$PANEL_DIR
ExecStart=$PANEL_DIR/sun-panel
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF
                    systemctl daemon-reload
                    systemctl enable sun-panel
                    systemctl start sun-panel
                    
                    echo "⏳ 正在验证恢复状态..."
                    sleep 5
                    if ss -tuln | grep -q ":3002 "; then
                        echo "✅ 恢复完成且启动成功！"
                    else
                        echo "⚠️ 恢复完成，但端口响应较慢，请稍后确认。"
                    fi
                    read -n1 -r -p "回车返回菜单..."
                    ;;

                0)
                    break
                    ;;
            esac
        done
        ;;

82)
        # --- 内部函数：显示定时任务 ---
        show_cron_jobs() {
            echo "======================================"
            echo "📅 当前 Rclone 定时任务状态："
            if crontab -l 2>/dev/null | grep -q "s3beifen"; then
                crontab -l | grep "s3beifen"
            else
                echo "暂无定时备份任务"
            fi
            echo "======================================"
        }

        # --- 内部函数：创建 Rclone 备份脚本 ---
        create_backup_job() {
            script_name="$1"
            echo "======== 添加 Rclone 备份任务 ($script_name) ========"
            read -p "请输入要备份的本地目录全路径（例如 /home/docker）: " local_dir
            if [ ! -d "$local_dir" ]; then echo "❌ 目录不存在！"; return; fi
            
            in_dir=$(basename "$local_dir")
            echo "当前 Rclone 远程列表："
            rclone listremotes
            read -p "请输入远程名称 (例如 r2): " remote_name
            read -p "请输入存储桶名称 (Bucket): " bucket_name
            
            backup_cmd="rclone copy ${local_dir} ${remote_name}:${bucket_name}/服务器备份/${in_dir}"
            
            echo "#!/bin/bash" > "/root/${script_name}"
            echo "$backup_cmd" >> "/root/${script_name}"
            chmod +x "/root/${script_name}"
            
            echo "🚀 尝试首次运行备份..."
            bash "/root/${script_name}"
            
            echo "📅 设置定时执行："
            read -p "每几天运行一次 (输入数字，0表示每小时模式): " period
            if [[ "$period" == "0" ]]; then
                read -p "每几小时运行一次 (1-23): " hours
                cron_rule="0 */$hours * * * /bin/bash /root/${script_name}"
            else
                read -p "每天几点执行 (0-23): " hour
                cron_rule="0 $hour */$period * * /bin/bash /root/${script_name}"
            fi

            (crontab -l 2>/dev/null | grep -v "/root/${script_name}"; echo "$cron_rule") | crontab -
            echo "✅ 定时任务已更新。"
        }

        while true; do
            clear
            show_cron_jobs
            echo "------------------------------------------------"
            echo "      Backrest & Rclone 综合管理 (备份专题)"
            echo "------------------------------------------------"
            echo " [ Backrest 网页备份 (端口 9898) ]"
            echo " 1. 安装 Backrest (1.10.1)"
            echo " 2. 卸载 Backrest (完全清理)"
            echo " 3. 重启 Backrest 服务"
            echo " 4. 查看服务状态/日志"
            echo "============================================================"
            echo "Backrest后台添加对象存储的配置路径"
            echo "例如"
            echo "rclone:r2:cunchu/全部备份"
            echo "============================================================"
            echo " [ Rclone 命令行/S3 备份 ]"
            echo " 20. 安装 Rclone (v1.72.1)"
            echo " 21. 获取配置文件路径"
            echo " 22. 交互式添加 Rclone 远程配置 (S3)"
            echo " 23. 修改配置文件 (nano)"
            echo " 24. 查看已添加的 Rclone 远程"
            echo " 25. 目录备份 -> s3beifen.sh"
            echo " 26. 目录备份 -> s3beifen1.sh"
            echo " 27. 目录备份 -> s3beifen2.sh"
            echo " 28. 删除所有 Rclone 定时任务"
            echo " 29. 卸载 Rclone"
            echo "------------------------------------------------"
            echo " [ 系统全量备份与恢复 ]"
            echo " 88. 备份全部内容 (Backrest + Rclone)"
            echo " 99. 自动恢复并启用 (从 /home/backrclone)"
            echo "------------------------------------------------"
            echo " 100. 完全卸载 (清理目录/服务/残留/环境)"
            echo "------------------------------------------------"
            echo " 0. 返回上一级菜单"
            echo "------------------------------------------------"
            read -e -p "请输入选择: " sub_choice

            BASE_DIR="/home/docker/BackyuRclone"
            BR_DIR="$BASE_DIR/backrest"
            RC_DIR="$BASE_DIR/Rclone"
            BR_SERVICE="/etc/systemd/system/backrest.service"
            BACKUP_SAVE_DIR="/home/backrclone"

            case $sub_choice in
                1)
                    echo "📦 正在安装 Backrest..."
                    systemctl stop backrest 2>/dev/null
                    mkdir -p "$BR_DIR" && cd "$BR_DIR"
                    wget -q --show-progress -O br.tar.gz https://github.com/zaixiangjian/ziyongcdn/releases/download/1.10.1/backrest_Linux_x86_64.tar.gz
                    tar -xzf br.tar.gz
                    find . -maxdepth 1 -type f -name "backrest*" ! -name "*.tar.gz" -exec mv {} backrest \;
                    chmod +x backrest
                    rm -f br.tar.gz
                    cat <<EOF > "$BR_SERVICE"
[Unit]
Description=Backrest Service
After=network.target

[Service]
Type=simple
WorkingDirectory=$BR_DIR
ExecStart=$BR_DIR/backrest
Restart=always
User=root

[Install]
WantedBy=multi-user.target
EOF
                    systemctl daemon-reload
                    systemctl enable backrest
                    systemctl start backrest
                    sleep 2
                    if systemctl is-active --quiet backrest; then
                        echo "✅ 安装成功！访问地址: http://$(curl -s ipv4.icanhazip.com):9898"
                    else
                        echo "❌ 启动失败，请检查端口 9898 是否被占用。"
                        journalctl -u backrest --no-pager -n 10
                    fi
                    read -p "回车继续..." ;;

                2)
                    systemctl stop backrest 2>/dev/null
                    systemctl disable backrest 2>/dev/null
                    rm -f "$BR_SERVICE"
                    rm -rf "$BR_DIR"
                    echo "✅ 已完全卸载。"
                    read -p "回车继续..." ;;

                3)
                    systemctl restart backrest
                    echo "✅ 已发出重启指令。"
                    read -p "回车继续..." ;;

                4)
                    journalctl -u backrest --no-pager -n 20
                    read -p "回车继续..." ;;

                20)
                    echo "📦 正在安装 Rclone v1.72.1..."
                    mkdir -p "$RC_DIR" && cd "$RC_DIR"
                    apt-get install -y unzip || yum install -y unzip
                    wget -q --show-progress -O rc.zip https://github.com/zaixiangjian/ziyongcdn/releases/download/1.10.1/rclone-v1.72.1-linux-amd64.zip
                    unzip -o rc.zip
                    RBIN_TMP=$(find . -name "rclone" -type f)
                    cp "$RBIN_TMP" /usr/bin/rclone
                    chmod +x /usr/bin/rclone
                    rm -rf rc.zip rclone-v1.72.1-linux-amd64
                    echo "✅ Rclone 安装完成！"
                    read -p "回车继续..." ;;

                21) rclone config file; read -p "回车继续..." ;;


                22)
                    echo "📝 --- 添加 Rclone S3 配置文件 ---"
                    read -p "请输入名称 (例如 r2): " rc_name
                    read -p "提供商或者备注 (例如 Cloudflare): " rc_provider
                    read -p "请输入 Access Key ID: " rc_id
                    read -p "请输入 Secret Access Key: " rc_key
                    read -p "请输入 Endpoint (例如 s3.ap-southeast-1.idrivee2.com): " rc_endpoint

                    mkdir -p /root/.config/rclone
                    cat >> /root/.config/rclone/rclone.conf <<EOF
[$rc_name]
type = s3
provider = $rc_provider
access_key_id = $rc_id
secret_access_key = $rc_key
endpoint = $rc_endpoint
EOF
                    echo "✅ 配置已写入 /root/.config/rclone/rclone.conf"
                    read -p "回车继续..." ;;
        23) nano /root/.config/rclone/rclone.conf ;;
                24) rclone listremotes; read -p "回车继续..." ;;
                25) create_backup_job "s3beifen.sh" ;;
                26) create_backup_job "s3beifen1.sh" ;;
                27) create_backup_job "s3beifen2.sh" ;;
                28)
                    crontab -l | grep -v "s3beifen" | crontab -
                    echo "✅ 已清理所有 Rclone 定时任务。"
                    read -p "回车继续..." ;;
                29)
                    rm -f /usr/bin/rclone
                    echo "✅ Rclone 已卸载。"
                    read -p "回车继续..." ;;



88)
                    echo "🗄️ 正在执行【深度全量】备份 (程序 + 数据库 + 账户配置)..."
                    mkdir -p "$BACKUP_SAVE_DIR"
                    BACKUP_FILE="$BACKUP_SAVE_DIR/backrclone-$(date +%Y%m%d%H%M%S).tar.gz"
                    
                    # 定义 Backrest 的三个核心路径
                    BR_BIN_DIR="/home/docker/BackyuRclone"        # 自定义安装目录
                    BR_DATA="/root/.local/share/backrest"    # 运行数据/restic路径
                    BR_CONF="/root/.config/backrest"         # ⚠️ 账户/面板设置/config.json
                    RC_CONF="/root/.config/rclone"           # Rclone配置
                    
                    echo "📦 正在全量压缩..."
                    # 确保这些目录存在，否则 tar 会报错
                    mkdir -p "$BR_DATA" "$BR_CONF" "$RC_CONF"
                    
                    tar -czf "$BACKUP_FILE" --absolute-names \
                        "$BR_BIN_DIR" \
                        "$BR_DATA" \
                        "$BR_CONF" \
                        "$RC_CONF" \
                        $(ls /root/s3beifen*.sh 2>/dev/null) 2>/dev/null
                    
                    if [ -f "$BACKUP_FILE" ]; then
                        echo "✅ 全量备份完成：$BACKUP_FILE"
                        echo "💡 已包含账户、密码、面板设置及所有任务。"
                    else
                        echo "❌ 备份失败！"
                    fi
                    read -p "回车继续..." ;;

99)
    echo "♻️ 正在执行全环境自动恢复..."
    LATEST_PKG=$(ls -t $BACKUP_SAVE_DIR/backrclone-*.tar.gz 2>/dev/null | head -n 1)
    if [ -z "$LATEST_PKG" ]; then
        echo "❌ /home/backrclone 下未发现备份文件"; read -p "回车继续..."; continue
    fi
    
    echo "🛑 停止旧服务并清理冲突配置..."
    systemctl stop backrest 2>/dev/null
    rm -rf /root/.config/backrest

    echo "📂 还原物理文件..."
    tar -xzf "$LATEST_PKG" -P --overwrite -C /

    echo "⚙️ 权限校准与服务重建..."
    chmod +x "$BR_DIR/backrest" 2>/dev/null
    [ -f "/root/.local/share/backrest/restic" ] && chmod +x "/root/.local/share/backrest/restic"
    # 如果备份里有 rclone，还原它
    [ -f "$RC_DIR/rclone" ] && cp -f "$RC_DIR/rclone" /usr/bin/rclone && chmod +x /usr/bin/rclone
    chmod +x /root/s3beifen*.sh 2>/dev/null

    cat > "$BR_SERVICE" <<EOF
[Unit]
Description=Backrest Service
After=network.target

[Service]
Type=simple
WorkingDirectory=$BR_DIR
ExecStart=$BR_DIR/backrest -bind-address :9898
Restart=always
User=root

[Install]
WantedBy=multi-user.target
EOF
    systemctl daemon-reload
    systemctl enable backrest >/dev/null 2>&1
    systemctl start backrest
    
    echo "⏳ 等待服务初始化 (5s)..."
    sleep 5
    
    # 使用稳健的判断逻辑
    BR_STATUS=$(systemctl is-active backrest)
    if [ "$BR_STATUS" = "active" ]; then
        echo "✅ Backrest 核心服务恢复成功！"
        echo "🌍 访问地址: http://$(curl -s ipv4.icanhazip.com):9898"
        
        echo "------------------------------------------------"
        echo "📦 正在自动为您安装 Rclone 环境..."
        # 直接复用 20 号的安装逻辑
        mkdir -p "$RC_DIR" && cd "$RC_DIR"
        apt-get update && apt-get install -y unzip || yum install -y unzip
        wget -q --show-progress -O rc.zip https://github.com/zaixiangjian/ziyongcdn/releases/download/1.10.1/rclone-v1.72.1-linux-amd64.zip
        unzip -o rc.zip >/dev/null
        RBIN_TMP=$(find . -name "rclone" -type f)
        cp -f "$RBIN_TMP" /usr/bin/rclone
        chmod +x /usr/bin/rclone
        echo "✅ Rclone 环境已自动就绪！"
        echo "------------------------------------------------"
        echo "💡 恢复流程已完成。"
        echo "👉 请接下来手动输入 [ 21 ] 获取配置文件路径，确认 Rclone 配置是否生效。"
    else
        echo "❌ 服务启动状态异常 ($BR_STATUS)，请检查选项 4 日志。"
    fi
    read -p "回车继续..." ;;

100)
                    echo "⚠️  正在准备完全卸载 Backrest & Rclone 环境..."
                    read -p "此操作将删除所有配置、备份任务及程序文件，确定吗？(y/n): " confirm
                    if [[ "$confirm" != "y" ]]; then echo "已取消。"; read -p "回车继续..."; continue; fi

                    echo "🛑 正在停止并禁用 Backrest 服务..."
                    systemctl stop backrest 2>/dev/null
                    systemctl disable backrest 2>/dev/null
                    rm -f /etc/systemd/system/backrest.service
                    systemctl daemon-reload

                    echo "🗑️  正在删除程序目录: $BASE_DIR ..."
                    # $BASE_DIR 即 /home/docker/BackyuRclone
                    rm -rf "$BASE_DIR"

                    echo "🗑️  正在清理 Backrest 系统残留 (配置与运行数据)..."
                    rm -rf "/root/.config/backrest"
                    rm -rf "/root/.local/share/backrest"

                    echo "🗑️  正在清理 Rclone 系统残留 (程序与配置)..."
                    rm -f /usr/bin/rclone
                    rm -rf "/root/.config/rclone"

                    echo "🗑️  正在清理定时任务 (Cron Jobs)..."
                    crontab -l 2>/dev/null | grep -v "s3beifen" | crontab -

                    echo "------------------------------------------------"
                    echo "✅ 卸载完成！"
                    echo "已清理清单："
                    echo "1. 安装目录: $BASE_DIR"
                    echo "2. 系统服务: backrest.service"
                    echo "3. Backrest配置: /root/.config/backrest"
                    echo "4. Rclone程序与配置: /usr/bin/rclone & .config/rclone"
                    echo "5. 所有相关的定时备份任务"
                    echo "------------------------------------------------"
                    read -p "回车继续..." ;;

                0) break ;;
            esac
        done
        ;;

83)
    while true; do
        clear
        echo -e "------------------------------------------------"
        echo -e "     Caddy & Cloudflare 自动化编译与安装工具"
        echo -e "------------------------------------------------"
        echo -e "【开发编译与推送】"
        echo -e "1)  一键安装环境并编译 Caddy (含 Cloudflare 插件)"
        echo -e "2)  登录 Docker Hub"
        echo -e "3)  推送镜像到 Docker Hub"
        echo -e "------------------------------------------------"
        echo -e "【Docker-Compose 管理 (推荐)】"
        echo -e "11) 安装/启动 Caddy (可自定义目录与 Token)"
        echo -e "12) 更新 Caddy 镜像 (latest)"
        echo -e "13) 查看 DNS 模块 (验证插件)"
        echo -e "14) 重载 Caddy 配置 (热更新)"
        echo -e "15) 卸载 Caddy (Compose 模式)"
        echo -e "------------------------------------------------"
        echo -e "【Docker Run 手动管理 (自定义路径)】"
        echo -e "21) 手动路径安装 (可自定义挂载目录)"
        echo -e "22) 更新 Caddy 镜像 (latest)"
        echo -e "23) 卸载 Caddy (Run 模式)"
        echo -e "------------------------------------------------"
        echo -e "0)  返回主菜单"
        echo -e "------------------------------------------------"
        read -p "请输入操作编号: " dev_choice

        # 基础变量配置
        build_base="/home/docker/build_temp"
        github_prefix="https://github.com/zaixiangjian"
        docker_img="zaixiangjian/caddy:latest"

        case $dev_choice in
            1)
                echo -e "\n--- 开始全自动构建环境与编译 ---"
                apt update && apt install -y git curl
                if ! command -v docker &> /dev/null; then
                    curl -fsSL https://get.docker.com | bash -
                    systemctl enable --now docker
                fi
                mkdir -p "$build_base" && cd "$build_base"
                rm -rf caddy
                echo "正在克隆源码并开始构建..."
                git clone "$github_prefix/caddy.git"
                cd caddy
                # 注意：此处依赖你仓库里的 Dockerfile 是否为多阶段插件编译版
                docker build --pull -t "$docker_img" .
                [ $? -eq 0 ] && echo "✅ 编译成功！" || echo "❌ 编译失败"
                read -n1 -r -p "回车继续..." key
                ;;

            2)
                docker login
                read -n1 -r -p "回车继续..." key
                ;;

            3)
                docker push "$docker_img"
                [ $? -eq 0 ] && echo "✅ 推送成功！" || echo "❌ 推送失败"
                read -n1 -r -p "回车继续..." key
                ;;

            11)
                echo -e "\n--- Compose 安装模式 ---"
                read -p "请输入安装根目录 (默认 /home/docker/caddy/): " caddy_path
                caddy_path=${caddy_path:-/home/docker/caddy/}
                mkdir -p "$caddy_path/data" "$caddy_path/config"
                cd "$caddy_path" || exit

                if [ ! -f "Caddyfile" ]; then
                    echo "创建默认 Caddyfile..."
                    echo -e ":80 {\n    respond \"Hello Caddy\"\n}" > Caddyfile
                fi

                if [ ! -f "docker-compose.yml" ]; then
                    read -p "请输入 Cloudflare Token (CF_API_TOKEN): " cf_token
                    cat <<EOF > docker-compose.yml
services:
  caddy:
    image: $docker_img
    container_name: caddy
    restart: always
    ports:
      - "8080:80"
      - "2053:443"
      - "2053:443/udp"
    environment:
      - CF_API_TOKEN=$cf_token
    volumes:
      - ./Caddyfile:/etc/caddy/Caddyfile
      - ./data:/data
      - ./config:/config
EOF
                fi
                docker compose up -d
                echo "✅ Compose 在 $caddy_path 启动完成"
                read -n1 -r -p "回车继续..." key
                ;;

            12|22)
                echo "正在强制拉取最新镜像..."
                docker pull "$docker_img"
                docker restart caddy
                echo "✅ 更新完毕（已尝试重启容器）"
                read -n1 -r -p "回车继续..." key
                ;;

            13)
                echo "--- 检查 DNS 模块状态 ---"
                if docker ps | grep -q caddy; then
                    docker exec -it caddy caddy list-modules | grep cloudflare
                else
                    echo "❌ Caddy 容器未运行"
                fi
                read -n1 -r -p "回车继续..." key
                ;;

            14)
                echo "正在平滑重载配置..."
                docker exec -it caddy caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile
                read -n1 -r -p "回车继续..." key
                ;;

            15)
                echo "正在通过 Compose 停止并卸载..."
                read -p "请输入安装根目录 (默认 /home/docker/caddy/): " del_path
                del_path=${del_path:-/home/docker/caddy/}
                if [ -d "$del_path" ]; then
                    cd "$del_path" && docker compose down
                    echo "✅ 容器已停止并移除"
                else
                    echo "❌ 找不到目录: $del_path"
                fi
                read -n1 -r -p "回车继续..." key
                ;;

            21)
                read -p "请输入安装根目录 (默认 /home/docker/caddy/): " run_path
                run_path=${run_path:-/home/docker/caddy/}
                mkdir -p "$run_path/data" "$run_path/config"
                [ ! -f "$run_path/Caddyfile" ] && echo ":80 { respond \"Hello\" }" > "$run_path/Caddyfile"
                
                read -p "请输入 Cloudflare API Token: " cf_token
                docker run -d \
                  --name caddy \
                  -p 8080:80 -p 2053:443 -p 2053:443/udp \
                  -v "$run_path/Caddyfile":/etc/caddy/Caddyfile \
                  -v "$run_path/data":/data \
                  -v "$run_path/config":/config \
                  -e CF_API_TOKEN="$cf_token" \
                  --restart always \
                  "$docker_img"
                echo "✅ Run 模式安装完成 (路径: $run_path)"
                read -n1 -r -p "回车继续..." key
                ;;

            23)
                echo "正在强制卸载 Caddy 容器..."
                docker rm -f caddy
                echo "✅ 容器 caddy 已被移除"
                read -n1 -r -p "回车继续..." key
                ;;

            0) break ;;
            *) echo "无效选择"; sleep 1 ;;
        esac
    done
    ;;

84)
        while true; do
            clear
            echo -e "------------------------------------------------"
            echo -e "      Hitokoto API (一言) 自动化管理工具"
            echo -e "------------------------------------------------"
            echo -e "【源码编译与推送】"
            echo -e "1)  一键安装环境并编译 Hitokoto API 镜像"
            echo -e "2)  登录 Docker Hub"
            echo -e "3)  推送镜像到 Docker Hub"
            echo -e "------------------------------------------------"
            echo -e "【部署与管理】"
            echo -e "11) 快速部署 (Docker Compose 模式)"
            echo -e "12) 查看 API 运行日志"
            echo -e "13) 检查 API 健康状态 (Curl 测试)"
            echo -e "14) 停止并卸载 API 容器"
            echo -e "------------------------------------------------"
            echo -e "0)  返回主菜单"
            echo -e "------------------------------------------------"
            read -p "请输入操作编号: " hito_choice

            # 基础变量配置
            build_base="/home/docker/build_hito"
            github_url="https://github.com/zaixiangjian/hitokoto-api.git"
            docker_img="zaixiangjian/hitokoto-api:latest"

            case $hito_choice in
                1)
                    echo -e "\n--- 开始全自动构建环境与编译 ---"
                    apt update && apt install -y git curl
                    if ! command -v docker &> /dev/null; then
                        curl -fsSL https://get.docker.com | bash -
                        systemctl enable --now docker
                    fi

                    mkdir -p "$build_base" && cd "$build_base"
                    rm -rf hitokoto-api

                    echo "正在从 $github_url 克隆源码..."
                    git clone "$github_url"
                    cd hitokoto-api || exit 1

                    echo "写入 Docker 专用 Dockerfile（禁用 husky）..."

cat > Dockerfile <<'EOF'
FROM node:20-slim

WORKDIR /app

ENV NODE_ENV=production

COPY package.json package-lock.json* ./

# 关键：彻底禁用 husky / postinstall
RUN npm install --legacy-peer-deps --omit=dev --ignore-scripts

COPY . .

EXPOSE 8000
CMD ["npm", "run", "start"]
EOF

                    echo "正在构建 Docker 镜像: $docker_img"
                    docker build --pull -t "$docker_img" .

                    if [ $? -eq 0 ]; then
                        echo "✅ 镜像编译成功！"
                    else
                        echo "❌ 编译失败"
                    fi

                    read -n1 -r -p "回车继续..." key
                    ;;

                2)
                    docker login
                    read -n1 -r -p "回车继续..." key
                    ;;

                3)
                    echo "正在推送镜像到仓库..."
                    docker push "$docker_img"
                    [ $? -eq 0 ] && echo "✅ 推送成功！" || echo "❌ 推送失败"
                    read -n1 -r -p "回车继续..." key
                    ;;

11)
    echo -e "\n--- Hitokoto API + Redis 强制配置部署 ---"
    read -p "请输入部署目录 (默认 /home/docker/hitokoto): " hito_path
    hito_path=${hito_path:-/home/docker/hitokoto}
    mkdir -p "$hito_path" && cd "$hito_path"

    # 创建一个强制配置文件
    echo "正在生成生产环境配置..."
    cat <<EOF > data.yml
# Hitokoto API 运行时配置
server:
  host: 0.0.0.0
  port: 8000
redis:
  host: hitokoto-redis
  port: 6379
  password: 
  database: 0
EOF

    echo "正在写入 docker-compose.yml..."
    cat <<EOF > docker-compose.yml
services:
  hitokoto-redis:
    image: redis:7-alpine
    container_name: hitokoto-redis
    restart: always
    healthcheck:
      test: ["CMD", "redis-cli", "ping"]
      interval: 5s
      timeout: 3s
      retries: 5

  hitokoto:
    image: $docker_img
    container_name: hitokoto-api
    restart: always
    ports:
      - "8000:8000"
    volumes:
      # 将外部配置强制覆盖到容器内的配置目录
      # 假设项目配置路径为 /app/data/config.yml 或类似的，这里根据源码调整
      - ./data.yml:/app/data/config.yml
    depends_on:
      hitokoto-redis:
        condition: service_healthy
    environment:
      - NODE_ENV=production
      - REDIS_HOST=hitokoto-redis
EOF

    echo "正在重启服务..."
    docker compose down
    docker compose up -d
    echo "✅ 部署更新完成！"
    read -n1 -r -p "回车继续..." key
    ;;



                12)
                    echo "--- 正在查看容器日志 (Ctrl+C 退出) ---"
                    docker logs -f hitokoto-api
                    ;;

                13)
                    echo "--- 正在测试接口响应 ---"
                    curl -s http://127.0.0.1:8000 | jq . 2>/dev/null || curl -s http://127.0.0.1:8000
                    echo -e "\n------------------------"
                    read -n1 -r -p "回车继续..." key
                    ;;

                14)
                    echo "正在停止并移除容器..."
                    read -p "请输入部署目录 (默认 /home/docker/hitokoto): " del_path
                    del_path=${del_path:-/home/docker/hitokoto}
                    if [ -d "$del_path" ]; then
                        cd "$del_path" && docker compose down
                        echo "✅ 容器已移除"
                    else
                        echo "❌ 找不到目录: $del_path"
                    fi
                    read -n1 -r -p "回车继续..." key
                    ;;

                0) break ;;
                *) echo "无效选择"; sleep 1 ;;
            esac
        done
        ;;


      85)
        run_local_first_app_script "▶️ 安装OpenList网盘授权..." "/root/yingyong/85openlist-api-server.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/yingyong/85openlist-api-server.sh"
        echo "✅ OpenList网盘授权安装成功..."
        ;;

      86)
        run_local_first_app_script "▶️ 安装Backrest..." "/root/yingyong/86Backrest.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/yingyong/86Backrest.sh"
        echo "✅ Backrest安装成功..."
        ;;

      87)
        run_local_first_app_script "▶️ 安装openlist..." "/root/yingyong/87openlist.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/yingyong/87openlist.sh"
        echo "✅ openlist安装成功..."
        ;;

      88)
        run_local_first_app_script "▶️ 安装MinIO..." "/root/yingyong/88minio.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/yingyong/88minio.sh"
        echo "✅ minio安装成功..."
        ;;


89)
while true; do
    clear
    echo "------------------------------------------------"
    echo "        Nezha 面板 Docker 管理脚本"

    echo "如果官方删除了可以使用这个版本"
    echo "Linux"
    echo "curl -L https://raw.githubusercontent.com/nezhahq/scripts/main/agent/install.sh -o agent.sh && chmod +x agent.sh && env NZ_SERVER=Agent对接地址:8008 NZ_TLS=false NZ_CLIENT_SECRET=hkQ9g4oFkA5qrdfeLQTaHY0AA6BHqfFX NZ_UUID=54180658-5d44-a82c-cdfe-7ef48ec1f864 ./agent.sh"
    echo "只需要把nezhahq改成zaixiangjian"
    echo "和更改Agent对接地址:8008"
    echo "------------------------------------------------"
    echo "Windows与macOS通用"
    echo "$env:NZ_SERVER="Agent对接地址:8008";$env:NZ_TLS="false";$env:NZ_CLIENT_SECRET="hkQ9g4oFkA5qrdfeLQTaHY0AA6BHqfFX";$env:NZ_UUID="54180658-5d44-a82c-cdfe-7ef48ec1f864"; [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Ssl3 -bor [Net.SecurityProtocolType]::Tls -bor [Net.SecurityProtocolType]::Tls11 -bor [Net.SecurityProtocolType]::Tls12;set-ExecutionPolicy RemoteSigned;Invoke-WebRequest https://raw.githubusercontent.com/nezhahq/scripts/main/agent/install.ps1 -OutFile C:install.ps1;powershell.exe C:install.ps1"
    echo "只需要把nezhahq改成zaixiangjian"
    echo "和更改Agent对接地址:8008"
    echo "------------------------------------------------"
    echo "【安装与更新】"
    echo "1) 安装 Nezha 面板"
    echo "2) 更新镜像到最新版本"
    echo "------------------------------------------------"
    echo "【数据备份与恢复】"
    echo "3) 备份数据 (/home/nezhav2-时间)"
    echo "4) 从 /home/ 恢复数据"
    echo "------------------------------------------------"
    echo "5) 卸载 Nezha 面板（含 /home/docker/nezha 和 /opt/agent）"
    echo "6) 只卸载/opt/agent"
    echo "0) 返回上一级"
    echo "------------------------------------------------"
    read -p "请输入操作编号: " choice

    install_dir="/home/docker/nezha"
    container_name="nezha-dashboard"
    docker_img="zaixiangjian/nezha:latest"
    agent_dir="/opt/nezha/agent"

    case $choice in
        1)
            echo "--- 安装 Nezha 面板 ---"

            DEFAULT_PORT="8008"
            read -e -p "请输入宿主机端口 [默认: $DEFAULT_PORT]: " HOST_PORT
            HOST_PORT=${HOST_PORT:-$DEFAULT_PORT}

            mkdir -p "$install_dir/data"

            docker stop $container_name 2>/dev/null || true
            docker rm $container_name 2>/dev/null || true

            docker run -d \
                --name $container_name \
                --restart unless-stopped \
                -v "$install_dir/data":/dashboard/data \
                -p "$HOST_PORT":8008 \
                -e ADMIN_USERNAME=admin \
                -e ADMIN_PASSWORD=admin \
                $docker_img

            HOST_IP=$(ip route get 1.1.1.1 2>/dev/null | awk '{print $7; exit}')
            [ -z "$HOST_IP" ] && HOST_IP=$(hostname -I | awk '{print $1}')

            echo "✅ 安装完成！访问 http://${HOST_IP}:${HOST_PORT} 账号:admin 密码:admin"
            read -n1 -r -p "回车继续..." key
            ;;

        2)
            echo "--- 更新镜像 ---"
            docker pull $docker_img
            echo "✅ 镜像已更新"
            read -n1 -r -p "回车继续..." key
            ;;

        3)
            timestamp=$(date +"%Y%m%d%H%M%S")
            backup_file="/home/nezhav2-$timestamp.tar.gz"
            
            if [ -d "$install_dir" ]; then
                tar -czf "$backup_file" -C "$install_dir" .
                echo "✅ 数据已备份到 $backup_file"
            else
                echo "❌ 安装目录 $install_dir 不存在，无法备份"
            fi

            read -n1 -r -p "回车继续..." key
            ;;

4)
    echo "可用备份文件："
    ls -1 /home/nezhav2-*.tar.gz 2>/dev/null
    latest_backup=$(ls -1 /home/nezhav2-*.tar.gz 2>/dev/null | sort | tail -n1)

    if [ -z "$latest_backup" ]; then
        echo "❌ 没有找到备份文件"
        read -n1 -r -p "回车继续..." key
        continue
    fi

    read -e -p "请输入要恢复的备份文件全路径 [回车使用最新: $latest_backup]: " restore_file
    restore_file=${restore_file:-$latest_backup}

    if [ ! -f "$restore_file" ]; then
        echo "❌ 文件不存在: $restore_file"
        read -n1 -r -p "回车继续..." key
        continue
    fi

    # 如果容器已存在，先停止
    if docker ps -a --format '{{.Names}}' | grep -q "^$container_name$"; then
        echo "--- 停止已有容器 ---"
        docker stop $container_name
        docker rm $container_name
    else
        # 容器不存在，先确保安装镜像可用
        docker pull $docker_img
    fi

    mkdir -p "$install_dir"
    tar -xzf "$restore_file" -C "$install_dir"
    echo "✅ 数据已恢复到 $install_dir"

    # 重新启动容器
    DEFAULT_PORT="8008"
    read -e -p "请输入宿主机端口 [默认: $DEFAULT_PORT]: " HOST_PORT
    HOST_PORT=${HOST_PORT:-$DEFAULT_PORT}

    docker run -d \
        --name $container_name \
        --restart unless-stopped \
        -v "$install_dir/data":/dashboard/data \
        -p "$HOST_PORT":8008 \
        -e ADMIN_USERNAME=admin \
        -e ADMIN_PASSWORD=admin \
        $docker_img

    HOST_IP=$(ip route get 1.1.1.1 2>/dev/null | awk '{print $7; exit}')
    [ -z "$HOST_IP" ] && HOST_IP=$(hostname -I | awk '{print $1}')

    echo "✅ 恢复并启动完成！"
    echo "http://${HOST_IP}:${HOST_PORT}"
    echo "账号"
    echo "admin"
    echo "密码"
    echo "admin"
    read -n1 -r -p "回车继续..." key
    ;;

        5)
            echo "--- 卸载 Nezha 面板 ---"
            docker stop $container_name 2>/dev/null || true
            docker rm $container_name 2>/dev/null || true
            docker rmi -f $docker_img 2>/dev/null || true
            rm -rf "$install_dir"
            rm -rf "$agent_dir"
            echo "✅ 卸载完成，已删除容器、镜像和目录"
            read -n1 -r -p "回车继续..." key
            ;;

6)
    echo "--- 彻底卸载 Nezha Agent ---"

    # 查找并停止正在运行的 Agent
    pid=$(pgrep -f 'nezha-agent|nezha/agent|agent' | head -n1)
    if [ -n "$pid" ]; then
        kill -9 $pid
        echo "✅ Agent 已停止 (PID: $pid)"
    else
        echo "ℹ️ 没有正在运行的 Agent"
    fi

    # 删除本地 Agent 目录
    if [ -d "$agent_dir" ]; then
        rm -rf "$agent_dir"
        echo "✅ 本地 Agent 目录已删除: $agent_dir"
    else
        echo "ℹ️ 本地 Agent 目录不存在"
    fi

    read -n1 -r -p "回车继续..." key
    ;;


        0) break ;;
        *) echo "无效选择"; sleep 1 ;;
    esac
done
;;

      90)
        clear
        echo "▶️ 正在启动btcpayserver-docker安装..."
        bash <(curl -fsSL https://raw.githubusercontent.com/zaixiangjian/sh/main/btcpayserver-docker.sh)
        echo "✅ btcpayserver-docker安装完成。"
        ;;

      91)
        clear
        echo "▶️ 正在启动谷歌自动浏览..."
        bash <(curl -fsSL https://raw.githubusercontent.com/zaixiangjian/sh/main/zidongliulan.sh)
        echo "✅ 谷歌自动浏览安装完成。"
        ;;

      92)
        clear
        echo "▶️ 正在启动CLIProxyAPI安装..."
		run_local_first_app_script "▶️ 正在启动CLIProxyAPI安装..." "/root/yingyong/CLIProxyAPI.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/ai/CLIProxyAPI.sh"
        echo "✅ CLIProxyAPI安装完成。"
        ;;

      93)
        clear
        echo "▶️ 正在启动Sub2API安装..."
		run_local_first_app_script "▶️ 正在启动Sub2API安装..." "/root/yingyong/Sub2API.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/ai/Sub2API.sh"
        echo "✅ Sub2API安装完成。"
        ;;


      94)
        run_local_first_app_script "▶️ 正在启动Openclaw安装..." "/root/yingyong/Openclaw.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/ai/Openclaw.sh"
        echo "✅ Openclaw安装完成。"
        ;;

      95)
        run_local_first_app_script "▶️ 安装open-webui..." "/root/yingyong/95open-webui.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/yingyong/95open-webui.sh"
        echo "✅ open-webui安装完成。"
        ;;


      96)
        clear
        echo "▶️ 安装谷歌地区检测..."
        bash <(curl -fsSL https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/yingyong/96jiecegoogle.sh)
        echo "✅ 谷歌地区检测安装成功..."
        ;;

      97)
        clear
        echo "▶️ 安装IP白名单模式..."
        bash <(curl -fsSL https://raw.githubusercontent.com/zaixiangjian/sh/main/k/myip.sh)
        echo "✅ 安装IP白名单模式..."
        ;;

      98)
        clear
        echo "▶️ 安装谷歌浏览器..."
        bash <(curl -fsSL https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/yingyong/98chromium.sh)
        echo "✅ 谷歌浏览器安装成功..."
        ;;

      99)
        run_local_first_app_script "▶️ 安装hermes-agent..." "/root/yingyong/hermes_manager.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/ai/hermes_manager.sh"
        echo "✅ hermes-agent安装成功..."
        ;;

      100)
        clear
        echo "▶️ 安装lobehub网页版本..."
		curl -fsSL https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/ai/lobehub.sh -o /root/lobehub.sh && chmod +x /root/lobehub.sh && /root/lobehub.sh
        echo "✅ lobehub安装成功..."
        ;;

      101)
        run_local_first_app_script "▶️ 正在启动agent-ai备份管理脚本..." "/root/yingyong/agent-ai.d/agent-ai.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/ai/agent-ai.sh"
        echo "✅ agent-ai备份管理脚本执行完成..."
        ;;

      102)
        run_local_first_app_script "▶️ 正在启动加密支付GMPay 又名 epusdt管理脚本..." "/root/yingyong/102GMPay.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/yingyong/102GMPay.sh"
        echo "✅ 加密支付GMPay 又名 epusdt管理脚本执行完成..."
        ;;


      103)
        run_local_first_app_script "▶️ 正在启动易支付Epay管理脚本..." "/root/yingyong/103Epay.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/yingyong/103Epay.sh"
        echo "✅ 易支付Epay管理脚本执行完成..."
        ;;

      104)
        run_local_first_app_script "▶️ 正在启动异次元发卡管理脚本..." "/root/yingyong/104acg-faka.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/yingyong/104acg-faka.sh"
        echo "✅ 异次元发卡管理脚本执行完成..."
        ;;

      105)
        run_local_first_app_script "▶️ 正在启动独角兽发卡管理脚本..." "/root/yingyong/105dujiao-next.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/yingyong/105dujiao-next.sh"
        echo "✅ 独角兽发卡管理脚本执行完成..."
        ;;

      106)
        run_local_first_app_script "▶️ 正在启动加密支付bepusdt管理脚本..." "/root/yingyong/106bepusdt.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/yingyong/106bepusdt.sh"
        echo "✅ 加密支付bepusdt管理脚本执行完成..."
        ;;

      990)
        run_local_first_app_script "▶️ 正在启动990端口白名单管理..." "/root/yingyong/990-port-whitelist.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/main/yingyong/990-port-whitelist.sh" "linux_app_ports"
        echo "✅ 990端口白名单管理完成。"
        ;;

      991)
        run_local_first_app_script "▶️ 安装Fail2Ban SSH防暴力破解..." "/root/yingyong/991docker-Fail2Ban.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/yingyong/991docker-Fail2Ban.sh"
        echo "✅ Fail2Ban SSH防暴力破解安装成功..."
        ;;

      996)

      grep -q '127.0.0.1 goedge.cloud' /etc/hosts || echo "127.0.0.1 goedge.cloud" >> /etc/hosts
      grep -q '127.0.0.1 goedge.cn' /etc/hosts || echo "127.0.0.1 goedge.cn" >> /etc/hosts
      grep -q '127.0.0.1 dl.goedge.cloud' /etc/hosts || echo "127.0.0.1 dl.goedge.cloud" >> /etc/hosts
      grep -q '127.0.0.1 dl.goedge.cn' /etc/hosts || echo "127.0.0.1 dl.goedge.cn" >> /etc/hosts
      grep -q '127.0.0.1 global.dl.goedge.cloud' /etc/hosts || echo "127.0.0.1 global.dl.goedge.cloud" >> /etc/hosts
      grep -q '127.0.0.1 global.dl.goedge.cn' /etc/hosts || echo "127.0.0.1 global.dl.goedge.cn" >> /etc/hosts
      grep -q '::1 goedge.cloud' /etc/hosts || echo "::1 goedge.cloud" >> /etc/hosts
      grep -q '::1 goedge.cn' /etc/hosts || echo "::1 goedge.cn" >> /etc/hosts
      grep -q '::1 dl.goedge.cloud' /etc/hosts || echo "::1 dl.goedge.cloud" >> /etc/hosts
      grep -q '::1 dl.goedge.cn' /etc/hosts || echo "::1 dl.goedge.cn" >> /etc/hosts
      grep -q '::1 global.dl.goedge.cloud' /etc/hosts || echo "::1 global.dl.goedge.cloud" >> /etc/hosts
      grep -q '::1 global.dl.goedge.cn' /etc/hosts || echo "::1 global.dl.goedge.cn" >> /etc/hosts

      # 创建安装目录
      if [ ! -d /home/cdn ]; then
        mkdir -p /home/cdn > /dev/null 2>&1
      fi
   
      if [ ! -d /home/cdn/备份 ]; then
        mkdir -p /home/cdn/备份 > /dev/null 2>&1
      fi

      # 下载并解压 edge-admin 到 /home/cdn
      wget -O /home/cdn/edge-admin.zip https://github.com/zaixiangjian/ziyongcdn/releases/download/1.3.9/edge-admin-linux-amd64-plus-v1.3.9.zip > /dev/null 2>&1
      unzip -o /home/cdn/edge-admin.zip -d /home/cdn/ > /dev/null 2>&1


      # 赋予执行权限
      chmod +x /home/cdn/edge-admin/bin/edge-admin

      # 启动 edge-admin 后台服务（无日志输出）
      nohup /home/cdn/edge-admin/bin/edge-admin start > /dev/null 2>&1 &

      # 添加开机自启
      crontab -l 2>/dev/null | grep -q '@reboot sleep 10 && nohup /home/cdn/edge-admin/bin/edge-admin start > /dev/null 2>&1 &' || (
        (crontab -l 2>/dev/null; echo '@reboot sleep 10 && nohup /home/cdn/edge-admin/bin/edge-admin start > /dev/null 2>&1 &') | crontab -
      )

      # 安装 MariaDB
      apt update > /dev/null 2>&1
      DEBIAN_FRONTEND=noninteractive apt install -y mariadb-server > /dev/null 2>&1

      # 修改 MariaDB 配置，监听 7789 端口
      sed -i '/^\[mysqld\]/a port=7789' /etc/mysql/mariadb.conf.d/50-server.cnf

      # 重启并设置开机启动
      systemctl restart mariadb
      systemctl enable mariadb

      # 生成随机 root 密码
      root_pass="RootPass$(tr -dc 'A-Za-z0-9' </dev/urandom | head -c 18)"

      # 设置 root 密码
      mysql -uroot <<EOF
ALTER USER 'root'@'localhost' IDENTIFIED BY '${root_pass}';
FLUSH PRIVILEGES;
EOF

      # 创建数据库名和用户及密码
      db_name="edge_admin"
      db_user="edge_admin"
      db_pass="EdgePass$(tr -dc 'A-Za-z0-9' </dev/urandom | head -c 18)"

      # 创建数据库及用户
      mysql -uroot -p"${root_pass}" <<EOF
CREATE DATABASE IF NOT EXISTS \`${db_name}\` DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;
CREATE USER IF NOT EXISTS '${db_user}'@'localhost' IDENTIFIED BY '${db_pass}';
GRANT ALL PRIVILEGES ON \`${db_name}\`.* TO '${db_user}'@'localhost';
FLUSH PRIVILEGES;
EOF

      # 输出安装信息
      clear
      echo "edge-admin 已安装完成"
      echo "-----------------------------------"
      echo "MySQL root密码: $root_pass"
      echo "数据库名称: $db_name"
      echo "数据库用户名: $db_user"
      echo "数据库密码: $db_pass"
      echo "数据库端口: 7789"

      local_ip=$(hostname -I | awk '{print $1}')
      echo "edge-admin 访问地址: http://$local_ip:7788"
      echo "-----------------------------------"
      echo "请使用以上数据库信息完成 edge-admin 安装配置页面填写"
      echo "-----------------------------------"
      echo "激活商业版"
      echo "F4BuVYEKSDWV+I13ISd5NUyBcWOlH0af4/ow9obzYBS3XvYC9IsK86k5UDyyBv9vqJWN2/FQTDbPyuAO0zxYlkLDC0c8rrShs+7PAkqM0O8wBIGknzForgidDZahky5Lo/ZWaPZ1dVFUxmV29ykb0I0b4tv7Q3OtnTylOuzf//MYrlvyw6VJQMGnsttmeHzsNL/r0yDONOEXZoGoLZsuBKnkfXt+qt6bZF+kM1ncbh+sY42BrPTWQ12sXqJS3qHlzU0FFl9lTNzLGYYhq5vi/4sJuPVE50/uLCtslTJdb9zOGR915hnM+jHYsR+jUk0QxOqtreaHpsvNuLkexXbkmA=="
      echo "------------------------"
      echo "1. 安装            2. 更新            3. 卸载"
      echo "------------------------"
      echo "0. 返回上一级"
      echo "------------------------"
      echo -n "请输入你的选择: "

      exit 0
      ;;


      997)
      clear
      send_stats "PVE开小鸡"
      curl -L ${gh_proxy}https://raw.githubusercontent.com/oneclickvirt/pve/main/scripts/install_pve.sh -o install_pve.sh && chmod +x install_pve.sh && bash install_pve.sh
      ;;


      998)
      echo "正在添加本地 hosts 解析..."
      grep -q '127.0.0.1 goedge.cloud' /etc/hosts || echo "127.0.0.1 goedge.cloud" >> /etc/hosts
      grep -q '127.0.0.1 goedge.cn' /etc/hosts || echo "127.0.0.1 goedge.cn" >> /etc/hosts
      grep -q '127.0.0.1 dl.goedge.cloud' /etc/hosts || echo "127.0.0.1 dl.goedge.cloud" >> /etc/hosts
      grep -q '127.0.0.1 dl.goedge.cn' /etc/hosts || echo "127.0.0.1 dl.goedge.cn" >> /etc/hosts
      grep -q '127.0.0.1 global.dl.goedge.cloud' /etc/hosts || echo "127.0.0.1 global.dl.goedge.cloud" >> /etc/hosts
      grep -q '127.0.0.1 global.dl.goedge.cn' /etc/hosts || echo "127.0.0.1 global.dl.goedge.cn" >> /etc/hosts
      grep -q '::1 goedge.cloud' /etc/hosts || echo "::1 goedge.cloud" >> /etc/hosts
      grep -q '::1 goedge.cn' /etc/hosts || echo "::1 goedge.cn" >> /etc/hosts
      grep -q '::1 dl.goedge.cloud' /etc/hosts || echo "::1 dl.goedge.cloud" >> /etc/hosts
      grep -q '::1 dl.goedge.cn' /etc/hosts || echo "::1 dl.goedge.cn" >> /etc/hosts
      grep -q '::1 global.dl.goedge.cloud' /etc/hosts || echo "::1 global.dl.goedge.cloud" >> /etc/hosts
      grep -q '::1 global.dl.goedge.cn' /etc/hosts || echo "::1 global.dl.goedge.cn" >> /etc/hosts
      echo "=== /etc/hosts 当前内容 ==="
      cat /etc/hosts

      echo ""
      echo "请选择操作："
      echo "1. 备份 edge-admin 和数据库"
      echo "2. 恢复 edge-admin 和数据库（可选版本）"
      echo "3. 卸载 edge-admin 和数据库"
         echo "-----------------------------------"
      echo "激活商业版"
      echo "F4BuVYEKSDWV+I13ISd5NUyBcWOlH0af4/ow9obzYBS3XvYC9IsK86k5UDyyBv9vqJWN2/FQTDbPyuAO0zxYlkLDC0c8rrShs+7PAkqM0O8wBIGknzForgidDZahky5Lo/ZWaPZ1dVFUxmV29ykb0I0b4tv7Q3OtnTylOuzf//MYrlvyw6VJQMGnsttmeHzsNL/r0yDONOEXZoGoLZsuBKnkfXt+qt6bZF+kM1ncbh+sY42BrPTWQ12sXqJS3qHlzU0FFl9lTNzLGYYhq5vi/4sJuPVE50/uLCtslTJdb9zOGR915hnM+jHYsR+jUk0QxOqtreaHpsvNuLkexXbkmA=="
      echo "------------------------"
      read -p "请输入选项 [1-3]: " action

      base_dir="/home/cdn"
      backup_dir="${base_dir}/备份"
      mkdir -p "$backup_dir"

      if [ "$action" = "1" ]; then
        timestamp=$(date +"%Y%m%d%H%M%S")
        program_tar="${backup_dir}/edge-${timestamp}.tar.gz"
        db_tar="${backup_dir}/mariadb-${timestamp}.tar.gz"

        echo "📦 开始备份 edge-admin 程序..."
        tar czf "$program_tar" -C /home/cdn edge-admin

        echo "📦 开始备份 MariaDB 数据库..."
        systemctl stop mariadb
        tar czf "$db_tar" -C /var/lib mysql
        systemctl start mariadb

        echo "🧹 保留最新的 3 个程序和数据库备份..."
        ls -tp "$backup_dir"/edge-*.tar.gz 2>/dev/null | grep -v '/$' | tail -n +4 | xargs -r rm -f
        ls -tp "$backup_dir"/mariadb-*.tar.gz 2>/dev/null | grep -v '/$' | tail -n +4 | xargs -r rm -f

        echo "✅ 已完成备份："
        echo "程序：$program_tar"
        echo "数据库：$db_tar"
        exit 0

      elif [ "$action" = "2" ]; then
        # edge-admin 备份选择
        echo ""
        echo "📂 当前可用 edge-admin 备份："
        ls "$backup_dir"/edge-*.tar.gz 2>/dev/null | nl
        echo ""
        read -p "请输入要恢复的 edge-admin 版本编号（回车恢复最新）: " edge_index

        edge_list=( $(ls -t "$backup_dir"/edge-*.tar.gz 2>/dev/null) )
        if [ -z "${edge_list[0]}" ]; then
          echo "❌ 找不到 edge-admin 备份文件"
          exit 1
        fi
        if [[ -z "$edge_index" ]]; then
          program_tar="${edge_list[0]}"
        else
          index=$((edge_index - 1))
          program_tar="${edge_list[$index]}"
        fi

        # mariadb 备份选择
        echo ""
        echo "📂 当前可用 mysql 备份："
        ls "$backup_dir"/mariadb-*.tar.gz 2>/dev/null | nl
        echo ""
        read -p "请输入要恢复的 mysql 版本编号（回车恢复最新）: " db_index

        db_list=( $(ls -t "$backup_dir"/mariadb-*.tar.gz 2>/dev/null) )
        if [ -z "${db_list[0]}" ]; then
          echo "❌ 找不到 mysql 备份文件"
          exit 1
        fi
        if [[ -z "$db_index" ]]; then
          db_tar="${db_list[0]}"
        else
          index=$((db_index - 1))
          db_tar="${db_list[$index]}"
        fi

        echo "🔄 正在恢复："
        echo "程序备份：$program_tar"
        echo "数据库备份：$db_tar"

        apt update > /dev/null 2>&1
        DEBIAN_FRONTEND=noninteractive apt install -y mariadb-server > /dev/null 2>&1
        sed -i '/^\[mysqld\]/a port=7789' /etc/mysql/mariadb.conf.d/50-server.cnf

        systemctl stop mariadb
        rm -rf /var/lib/mysql
        tar xzf "$db_tar" -C /var/lib
        chown -R mysql:mysql /var/lib/mysql

        # 恢复完毕后重启数据库
        systemctl restart mariadb
        systemctl enable mariadb

        rm -rf "$base_dir/edge-admin"
        tar xzf "$program_tar" -C "$base_dir"

        # 启动 edge-admin
        nohup "$base_dir/edge-admin/bin/edge-admin" start > /dev/null 2>&1 &

        # 设置开机自启
        crontab -l 2>/dev/null | grep -q "edge-admin/bin/edge-admin start" || (
          (crontab -l 2>/dev/null; echo "@reboot sleep 10 && nohup $base_dir/edge-admin/bin/edge-admin start > /dev/null 2>&1 &") | crontab -
        )

        clear
        echo "✅ 恢复完成"
        local_ip=$(hostname -I | awk '{print $1}')
        echo "edge-admin 访问地址: http://$local_ip:7788"
        exit 0

      elif [ "$action" = "3" ]; then
        systemctl stop mariadb
        systemctl disable mariadb
        apt purge -y mariadb-server mariadb-common > /dev/null 2>&1
        apt autoremove -y > /dev/null 2>&1
        rm -rf /var/lib/mysql /etc/mysql
        rm -rf "$base_dir/edge-admin"
        crontab -l | grep -v 'edge-admin' | crontab -
        echo "✅ edge-admin 与数据库已卸载"
        exit 0

      else
        echo "❌ 输入无效"
        exit 1
      fi
      ;;



    999)
      show_installed_webtop(){
        local installed=0
        echo "---------------------------------------------"
        for i in {1..24}; do
          case $i in
            1) name="webtop-ubuntu-kde";  img="lscr.io/linuxserver/webtop:ubuntu-kde"; port=3001; intro="资源占用高，KDE桌面，完整桌面体验";;
            2) name="webtop-latest";      img="lscr.io/linuxserver/webtop:latest";     port=3002; intro="轻量 Alpine + XFCE，资源占用低，基础桌面";;
            3) name="webtop-arch-kde";    img="lscr.io/linuxserver/webtop:arch-kde";   port=3003; intro="Arch Linux，KDE桌面，前沿软件，资源占用高";;
            4) name="webtop-ubuntu-gnome";img="lscr.io/linuxserver/webtop:ubuntu-gnome"; port=3004; intro="Ubuntu，GNOME桌面，现代风格，资源中等";;
            5) name="webtop-fedora-xfce"; img="lscr.io/linuxserver/webtop:fedora-xfce";  port=3005; intro="Fedora，XFCE桌面，轻量且稳定";;
            6) name="webtop-ubuntu-xfce"; img="lscr.io/linuxserver/webtop:ubuntu-xfce";  port=3006; intro="Ubuntu，XFCE桌面，轻量，资源低";;
            7) name="webtop-ubuntu-mate"; img="lscr.io/linuxserver/webtop:ubuntu-mate";  port=3007; intro="Ubuntu，MATE桌面，传统界面，中等资源";;
            8) name="webtop-ubuntu-i3";   img="lscr.io/linuxserver/webtop:ubuntu-i3";    port=3008; intro="Ubuntu，i3窗口管理器，极简，高效";;
            9) name="webtop-arch-xfce";   img="lscr.io/linuxserver/webtop:arch-xfce";    port=3009; intro="Arch，XFCE，轻量，滚动更新";;
            10) name="webtop-arch-mate";  img="lscr.io/linuxserver/webtop:arch-mate";   port=3010; intro="Arch，MATE，传统桌面，较轻量";;
            11) name="webtop-arch-i3";    img="lscr.io/linuxserver/webtop:arch-i3";     port=3011; intro="Arch，i3，极简窗口管理";;
            12) name="webtop-debian-xfce";img="lscr.io/linuxserver/webtop:debian-xfce"; port=3012; intro="Debian，XFCE，稳定，轻量";;
            13) name="webtop-debian-mate";img="lscr.io/linuxserver/webtop:debian-mate"; port=3013; intro="Debian，MATE，传统桌面，稳定";;
            14) name="webtop-debian-i3";  img="lscr.io/linuxserver/webtop:debian-i3";   port=3014; intro="Debian，i3，极简，稳定";;
            15) name="webtop-debian-kde"; img="lscr.io/linuxserver/webtop:debian-kde";  port=3015; intro="Debian，KDE，稳定，资源较高";;
            16) name="webtop-fedora-mate";img="lscr.io/linuxserver/webtop:fedora-mate"; port=3016; intro="Fedora，MATE，轻量且现代";;
            17) name="webtop-fedora-kde"; img="lscr.io/linuxserver/webtop:fedora-kde";  port=3017; intro="Fedora，KDE，现代桌面，资源中高";;
            18) name="webtop-fedora-i3";  img="lscr.io/linuxserver/webtop:fedora-i3";   port=3018; intro="Fedora，i3，极简，高效";;
            19) name="webtop-el-xfce";    img="lscr.io/linuxserver/webtop:el-xfce";     port=3019; intro="Enterprise Linux，XFCE，稳定";;
            20) name="webtop-el-mate";    img="lscr.io/linuxserver/webtop:el-mate";     port=3020; intro="Enterprise Linux，MATE，稳定";;
            21) name="webtop-el-i3";      img="lscr.io/linuxserver/webtop:el-i3";       port=3021; intro="Enterprise Linux，i3，极简";;
            22) name="webtop-alpine-xfce";img="lscr.io/linuxserver/webtop:alpine-xfce"; port=3022; intro="Alpine，XFCE，极轻量，基础桌面";;
            23) name="webtop-alpine-mate";img="lscr.io/linuxserver/webtop:alpine-mate"; port=3023; intro="Alpine，MATE，轻量桌面";;
            24) name="webtop-alpine-i3";  img="lscr.io/linuxserver/webtop:alpine-i3";   port=3024; intro="Alpine，i3，极简窗口管理器";;
          esac

          if docker ps -a --format '{{.Names}}' | grep -qw "$name"; then
            echo "已安装$i. $name"
            echo "访问地址: http://$(curl -s ipv4.ip.sb):$port"
            echo "访问地址: http://$(curl -s ipv6.ip.sb):$port"
            echo "介绍: $intro"
            echo "---------------------------------------------"
          fi
        done
      }

      clear
      show_installed_webtop

      echo "==== Webtop 镜像版本管理 ===="
      echo "请选择镜像版本："
      echo " 1. ubuntu-kde      【资源占用高，KDE桌面，完整桌面体验】"
      echo " 2. latest          【轻量 Alpine + XFCE，资源占用低，基础桌面】"
      echo " 3. arch-kde        【Arch Linux，KDE桌面，前沿软件，资源占用高】"
      echo " 4. ubuntu-gnome    【Ubuntu，GNOME桌面，现代风格，资源中等】"
      echo " 5. fedora-xfce     【Fedora，XFCE桌面，轻量且稳定】"
      echo " 6. ubuntu-xfce     【Ubuntu，XFCE桌面，轻量，资源低】"
      echo " 7. ubuntu-mate     【Ubuntu，MATE桌面，传统界面，中等资源】"
      echo " 8. ubuntu-i3       【Ubuntu，i3窗口管理器，极简，高效】"
      echo " 9. arch-xfce       【Arch，XFCE，轻量，滚动更新】"
      echo "10. arch-mate       【Arch，MATE，传统桌面，较轻量】"
      echo "11. arch-i3         【Arch，i3，极简窗口管理】"
      echo "12. debian-xfce     【Debian，XFCE，稳定，轻量】"
      echo "13. debian-mate     【Debian，MATE，传统桌面，稳定】"
      echo "14. debian-i3       【Debian，i3，极简，稳定】"
      echo "15. debian-kde      【Debian，KDE，稳定，资源较高】"
      echo "16. fedora-mate     【Fedora，MATE，轻量且现代】"
      echo "17. fedora-kde      【Fedora，KDE，现代桌面，资源中高】"
      echo "18. fedora-i3       【Fedora，i3，极简，高效】"
      echo "19. el-xfce         【Enterprise Linux，XFCE，稳定】"
      echo "20. el-mate         【Enterprise Linux，MATE，稳定】"
      echo "21. el-i3           【Enterprise Linux，i3，极简】"
      echo "22. alpine-xfce     【Alpine，XFCE，极轻量，基础桌面】"
      echo "23. alpine-mate     【Alpine，MATE，轻量桌面】"
      echo "24. alpine-i3       【Alpine，i3，极简窗口管理器】"
      echo "0. 返回上一级"
      echo -n "请输入你的选择(数字): "
      read img_choice

      case "$img_choice" in
        1) docker_img="lscr.io/linuxserver/webtop:ubuntu-kde"; docker_name="webtop-ubuntu-kde"; docker_port=3331;;
        2) docker_img="lscr.io/linuxserver/webtop:latest"; docker_name="webtop-latest"; docker_port=3332;;
        3) docker_img="lscr.io/linuxserver/webtop:arch-kde"; docker_name="webtop-arch-kde"; docker_port=3333;;
        4) docker_img="lscr.io/linuxserver/webtop:ubuntu-gnome"; docker_name="webtop-ubuntu-gnome"; docker_port=3334;;
        5) docker_img="lscr.io/linuxserver/webtop:fedora-xfce"; docker_name="webtop-fedora-xfce"; docker_port=3335;;
        6) docker_img="lscr.io/linuxserver/webtop:ubuntu-xfce"; docker_name="webtop-ubuntu-xfce"; docker_port=3336;;
        7) docker_img="lscr.io/linuxserver/webtop:ubuntu-mate"; docker_name="webtop-ubuntu-mate"; docker_port=3337;;
        8) docker_img="lscr.io/linuxserver/webtop:ubuntu-i3"; docker_name="webtop-ubuntu-i3"; docker_port=3338;;
        9) docker_img="lscr.io/linuxserver/webtop:arch-xfce"; docker_name="webtop-arch-xfce"; docker_port=3339;;
        10) docker_img="lscr.io/linuxserver/webtop:arch-mate"; docker_name="webtop-arch-mate"; docker_port=3340;;
        11) docker_img="lscr.io/linuxserver/webtop:arch-i3"; docker_name="webtop-arch-i3"; docker_port=33341;;
        12) docker_img="lscr.io/linuxserver/webtop:debian-xfce"; docker_name="webtop-debian-xfce"; docker_port=3342;;
        13) docker_img="lscr.io/linuxserver/webtop:debian-mate"; docker_name="webtop-debian-mate"; docker_port=3343;;
        14) docker_img="lscr.io/linuxserver/webtop:debian-i3"; docker_name="webtop-debian-i3"; docker_port=3344;;
        15) docker_img="lscr.io/linuxserver/webtop:debian-kde"; docker_name="webtop-debian-kde"; docker_port=3345;;
        16) docker_img="lscr.io/linuxserver/webtop:fedora-mate"; docker_name="webtop-fedora-mate"; docker_port=3346;;
        17) docker_img="lscr.io/linuxserver/webtop:fedora-kde"; docker_name="webtop-fedora-kde"; docker_port=3347;;
        18) docker_img="lscr.io/linuxserver/webtop:fedora-i3"; docker_name="webtop-fedora-i3"; docker_port=3348;;
        19) docker_img="lscr.io/linuxserver/webtop:el-xfce"; docker_name="webtop-el-xfce"; docker_port=3349;;
        20) docker_img="lscr.io/linuxserver/webtop:el-mate"; docker_name="webtop-el-mate"; docker_port=3350;;
        21) docker_img="lscr.io/linuxserver/webtop:el-i3"; docker_name="webtop-el-i3"; docker_port=3351;;
        22) docker_img="lscr.io/linuxserver/webtop:alpine-xfce"; docker_name="webtop-alpine-xfce"; docker_port=3352;;
        23) docker_img="lscr.io/linuxserver/webtop:alpine-mate"; docker_name="webtop-alpine-mate"; docker_port=3353;;
        24) docker_img="lscr.io/linuxserver/webtop:alpine-i3"; docker_name="webtop-alpine-i3"; docker_port=3354;;
        0)
          echo "返回上一级"
          ;;
        *)
          echo "无效输入"
          ;;
      esac

      if [[ "$img_choice" =~ ^[1-9][0-9]*$ ]] && [ "$img_choice" -ge 1 ] && [ "$img_choice" -le 24 ]; then
        clear
        echo "选择镜像：$docker_img"
        echo "容器名：$docker_name"
        echo "端口号：$docker_port"
        echo "操作："
        echo " 1. 安装"
        echo " 2. 备份"
        echo " 3. 卸载"
        echo " 4. 恢复最新备份"
        echo " 0. 返回上一级"
        echo -n "请输入操作编号: "
        read op_choice

        case "$op_choice" in
          1)
            if docker ps -a --format '{{.Names}}' | grep -qw "$docker_name"; then
              echo "---------------------------------------------"
              echo "容器 $docker_name 已安装，跳过安装"
              echo "访问地址: http://$(curl -s ipv4.ip.sb):$docker_port"
                     echo "访问地址: http://$(curl -s ipv6.ip.sb):$docker_port"
              echo "---------------------------------------------"
            else
              random_passwd=$(tr -dc 'A-Za-z0-9' </dev/urandom | head -c 18)
              docker run -d \
                --name=$docker_name \
                --security-opt seccomp=unconfined \
                -e PUID=1000 \
                -e PGID=1000 \
                -e TZ=Asia/Shanghai \
                -e LC_ALL=zh_CN.UTF-8 \
                -e CUSTOM_USER=admin \
                -e PASSWORD=$random_passwd \
                -e SUBFOLDER=/ \
                -e TITLE=我的网站目录 \
                -p $docker_port:3000 \
                -v /home/docker/$docker_name/data:/config \
                -v /home/docker/$docker_name/Downloads:/home/abc/Downloads \
                --shm-size="1gb" \
                --restart unless-stopped \
                $docker_img
              echo "安装完成"
              echo "访问地址: http://$(curl -s ipv4.ip.sb):$docker_port"
              echo "访问地址: http://$(curl -s ipv6.ip.sb):$docker_port"
              echo "用户名: admin"
              echo "密码: $random_passwd"
            fi
            ;;
          2)
            backup_file="/home/docker/${docker_name}_backup_$(date +%F_%H%M%S).tar.gz"
            tar -czvf "$backup_file" -C /home/docker "$docker_name"
            echo "备份完成，文件: $backup_file"
            ;;
          3)
            docker stop $docker_name >/dev/null 2>&1
            docker rm $docker_name >/dev/null 2>&1
            rm -rf /home/docker/$docker_name
            echo "容器和数据已删除"
            ;;
          4)
            latest_backup=$(ls -t /home/docker/${docker_name}_backup_*.tar.gz 2>/dev/null | head -n 1)
            if [ -z "$latest_backup" ]; then
              echo "未找到备份文件"
            else
              echo "恢复备份文件: $latest_backup"
              docker stop $docker_name >/dev/null 2>&1
              rm -rf /home/docker/$docker_name
              tar -xzvf "$latest_backup" -C /home/docker
              docker restart $docker_name >/dev/null 2>&1
              echo "恢复完成并重启容器"
            fi
            ;;
          0)
            echo "返回上一级"
            ;;
          *)
            echo "无效操作"
            ;;
        esac
      fi
      ;;

      1000)
        (
        FNOS_SCRIPT=/root/reinstall.sh
        FNOS_DOWNLOAD_URL=https://raw.githubusercontent.com/bin456789/reinstall/main/reinstall.sh
        while true; do
          [[ ! -t 1 || ${TERM:-dumb} == dumb ]] || clear
          echo '=================================='
          echo '        fnOS 系统重装'
          echo '警告：重装涉及系统盘数据清除，请先备份。'
          echo "脚本路径：$FNOS_SCRIPT"
          echo '=================================='
          echo '1. 下载脚本'
          echo '2. 执行安装（使用官方地址）'
          echo '3. 指定地址安装（执行时手动输入地址）'
          echo '0. 返回'
          IFS= read -r -p '请输入选项：' fnos_choice || break
          case "$fnos_choice" in
            1)
              if [[ -L $FNOS_SCRIPT ]]; then
                echo '目标脚本为符号链接，拒绝覆盖。'
              else
                fnos_tmp=$(mktemp /root/.reinstall-download.XXXXXX) || break
                if { curl -fL "$FNOS_DOWNLOAD_URL" -o "$fnos_tmp" || wget -O "$fnos_tmp" "$FNOS_DOWNLOAD_URL"; } && [[ -s $fnos_tmp ]] && bash -n "$fnos_tmp"; then
                  chmod 600 "$fnos_tmp" && mv -f -- "$fnos_tmp" "$FNOS_SCRIPT" && echo '脚本下载及语法检查完成；未执行重装。'
                else
                  echo '下载或语法检查失败，原脚本保留。'
                fi
                rm -f -- "$fnos_tmp"
              fi
              ;;
            2|3)
              if [[ ! -f $FNOS_SCRIPT || -L $FNOS_SCRIPT ]]; then
                echo '请先选择1下载脚本。'
              else
                ISO_URL=
                if [[ $fnos_choice == 3 ]]; then
                  IFS= read -r -p '请输入 fnOS ISO 下载地址：' ISO_URL || break
                  if [[ -z $ISO_URL ]]; then
                    echo '地址为空，已取消。'
                    continue
                  fi
                  case "$ISO_URL" in
                    http://*|https://*) ;;
                    *) echo '请输入完整HTTP/HTTPS下载地址。'; continue ;;
                  esac
                fi
                echo '警告：即将执行系统重装脚本，可能清除系统盘数据！'
                IFS= read -r -p '输入小写yes确认执行（其他取消）：' fnos_confirm || break
                if [[ $fnos_confirm == yes ]]; then
                  if [[ $fnos_choice == 3 ]]; then
                    bash "$FNOS_SCRIPT" fnos --iso "$ISO_URL"
                  else
                    bash "$FNOS_SCRIPT" fnos
                  fi
                  fnos_rc=$?
                  echo "重装脚本已退出，返回码：$fnos_rc（不代表系统已安装完成）。"
                else
                  echo '已取消。'
                fi
              fi
              ;;
            0) break ;;
            *) echo '无效选项' ;;
          esac
          IFS= read -r -p '按回车继续...' _ || break
        done
        )
        ;;



      1001)
        echo "▶️ 正在启动A-B-C MySQL 主备容灾管理系统..."
        run_local_first_app_script "▶️ 安装A-B-C MySQL 主备容灾管理系统..." "/root/yingyong/a-b-c-MySQL.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/yingyong/a-b-c-MySQL.sh"
        echo "✅ A-B-C MySQL 主备容灾管理系统安装完成。"
        ;;

      1002)
        clear
        echo "▶️ 正在启动win10ltls模块..."
        bash <(curl -fsSL https://raw.githubusercontent.com/zaixiangjian/sh/main/win10ltls.sh)
        echo "✅ 远程备份与传送模块执行完成。"
        ;;

      1003)
        (
        clear
        echo "▶️ 正在准备使用 rsync 手动传送文件夹..."

        # 检查并安装 rsync
        if ! command -v rsync > /dev/null 2>&1; then
            echo "⏳ 未检测到 rsync，正在安装中..."
            apt update > /dev/null 2>&1
            apt install -y rsync > /dev/null 2>&1
            echo "✅ rsync 安装完成。"
        else
            echo "✅ rsync 已安装，跳过安装步骤。"

        fi
        echo "------------------------"

        # 读取用户输入
        read -e -p "请输入本地目录路径（默认 /home/备份/，回车使用默认）: " local_path || exit 0
        local_path=${local_path:-/home/备份/}
        if [[ ! -d "$local_path" ]]; then
            echo "❌ 本地目录不存在：$local_path"
            exit 1
        fi
        if [[ $(readlink -f -- "$local_path") == / ]]; then
            echo "❌ 禁止传送整个根目录 /，请指定需要传送的文件夹。"
            exit 1
        fi
        # 如果本地路径末尾没有 /，则自动添加
        [[ "$local_path" != */ ]] && local_path="${local_path}/"

        read -e -p "远程 VPS 的 IP 地址（例如 1.1.1.1）: " remote_ip

        while true; do
            read -e -p "远程 VPS 的端口（默认22）: " remote_port || { remote_port=22; break; }
            remote_port=${remote_port:-22}
            if [[ "$remote_port" =~ ^[0-9]{1,5}$ ]] &&
               (( 10#$remote_port >= 1 && 10#$remote_port <= 65535 )); then
                remote_port=$((10#$remote_port))
                break
            fi
            echo "❌ 端口无效，请输入 1–65535。"
        done

        read -e -p "远程 VPS 的用户名（默认root）: " remote_user
        remote_user=${remote_user:-root}

        # SSH参数同时用于远端检查、安装和rsync传送。
        ssh_options=(-p "$remote_port")
        rsync_ssh="ssh -p $remote_port"
        while true; do
            read -e -p "登录方式默认1（1. 密码 2. SSH密钥 ）: " login_method || { login_method=1; break; }
            login_method=${login_method:-1}
            case "$login_method" in
                1|2) break ;;
                *) echo "❌ 请选择1或2。" ;;
            esac
        done
        if [[ "$login_method" == 2 ]]; then
            while true; do
                read -e -p "SSH私钥文件路径（默认 /root/.ssh/id_ed25519）: " ssh_key_path || { ssh_key_path=""; break; }
                ssh_key_path=${ssh_key_path:-/root/.ssh/id_ed25519}
                if [[ -f "$ssh_key_path" && -r "$ssh_key_path" && "$ssh_key_path" != *$'\n'* && "$ssh_key_path" != *$'\r'* ]]; then
                    break
                fi
                echo "❌ 私钥文件不存在、不可读或路径无效，请重新输入。"
            done
            if [[ -n "$ssh_key_path" ]]; then
                ssh_options+=(-i "$ssh_key_path" -o IdentitiesOnly=yes -o PreferredAuthentications=publickey)
                # rsync自行解析-e参数；引用路径以支持空格和中文。
                ssh_key_escaped=${ssh_key_path//\\/\\\\}
                ssh_key_escaped=${ssh_key_escaped//\"/\\\"}
                rsync_ssh+=" -i \"$ssh_key_escaped\" -o IdentitiesOnly=yes -o PreferredAuthentications=publickey"
            else
                echo "已取消。"
                exit 0
            fi
        else
            ssh_options+=(-o PubkeyAuthentication=no -o PreferredAuthentications=keyboard-interactive,password)
            rsync_ssh+=" -o PubkeyAuthentication=no -o PreferredAuthentications=keyboard-interactive,password"
        fi

        read -e -p "请输入远程目录路径（默认与本地一致，直接回车即可）: " remote_path
        if [ -z "$remote_path" ]; then
            remote_path="$local_path"
            echo "📂 未输入远程路径，已自动设置为与本地路径一致：$remote_path"
        fi


        # 仅复用本次操作的连接；目录内只保存控制socket，不保存密码。
        umask 077
        ssh_control_base=${TMPDIR:-/root/.cache}
        mkdir -p "$ssh_control_base" || exit 1
        ssh_control_dir=$(mktemp -d "$ssh_control_base/rsync-ssh.XXXXXX") || exit 1
        ssh_control_socket="$ssh_control_dir/control"
        cleanup_rsync_ssh() {
            ssh -p "$remote_port" -S "$ssh_control_socket" -O exit \
                "$remote_user@$remote_ip" </dev/null >/dev/null 2>&1 || true
            rm -rf -- "$ssh_control_dir"
        }
        trap cleanup_rsync_ssh EXIT
        trap 'exit 130' INT
        trap 'exit 143' TERM

        echo "🔐 建立SSH复用连接（密码/密钥口令仅由SSH交互读取，不保存）..."
        if ! ssh "${ssh_options[@]}" -o ControlMaster=yes \
            -o ControlPath="$ssh_control_socket" -o ControlPersist=60 \
            -o ConnectTimeout=15 -o ServerAliveInterval=15 -o ServerAliveCountMax=3 \
            -Nf "$remote_user@$remote_ip"; then
            echo "❌ SSH连接失败，取消传送。"
            exit 1
        fi
        # 禁止连接丢失后重新认证；失败则明确退出，不再次索要密码。
        ssh_options+=(-o ControlMaster=no -o ControlPath="$ssh_control_socket" -o BatchMode=yes -o ProxyCommand=false)
        ssh_socket_escaped=${ssh_control_socket//\\/\\\\}
        ssh_socket_escaped=${ssh_socket_escaped//\"/\\\"}
        rsync_ssh+=" -o ControlMaster=no -o ControlPath=\"$ssh_socket_escaped\" -o BatchMode=yes -o ProxyCommand=false"

        # 先创建目标目录；使用远端shell单引号转义，防止空格/中文/引号被拆分或执行。
        if [[ "$remote_path" == *$'\n'* || "$remote_path" == *$'\r'* ]]; then
            echo "❌ 远程目录不能包含换行或回车。"
            exit 1
        fi
        remote_path_quoted="'${remote_path//\'/\'\\\'\'}'"
        echo "📂 正在准备远程目录：$remote_path"
        if ! ssh "${ssh_options[@]}" "$remote_user@$remote_ip" \
            "mkdir -p -- $remote_path_quoted && test -d $remote_path_quoted && test -w $remote_path_quoted"; then
            echo "❌ 无法创建远程目录或目录不可写，取消传送：$remote_path"
            exit 1
        fi
        echo "✅ 远程目录已准备完成。"

        # 检查远程 VPS 是否安装 rsync
        echo "🕵️ 正在检查远程 VPS 是否已安装 rsync..."
        ssh "${ssh_options[@]}" "$remote_user@$remote_ip" "command -v rsync > /dev/null 2>&1"
        remote_rsync_status=$?
        if [[ "$remote_rsync_status" == 255 ]]; then
            echo "❌ SSH复用会话失败，无法判断远端是否安装rsync，取消传送。"
            exit 1
        fi
        if [ "$remote_rsync_status" -ne 0 ]; then
            echo "⚙️ 远程 VPS 未安装 rsync，正在安装..."
            if ! ssh "${ssh_options[@]}" "$remote_user@$remote_ip" "apt update > /dev/null 2>&1 && apt install -y rsync > /dev/null 2>&1 && command -v rsync > /dev/null 2>&1"; then
                echo "❌ 远端rsync安装或SSH连接失败，取消传送。"
                exit 1
            fi
            echo "✅ 远程 VPS 的 rsync 安装完成。"
        else
            echo "✅ 远程 VPS 已安装 rsync，跳过安装。"
        fi


        echo ""
        echo "🚀 开始传送："
        echo "从：$local_path"
        echo "到：$remote_user@$remote_ip:$remote_path（SSH端口：$remote_port）"
        echo ""


        if ! rsync -avz -e "$rsync_ssh" "$local_path" "$remote_user@$remote_ip:$remote_path"; then
            echo "❌ 文件传送失败，请检查连接、路径和权限。"
            exit 1
        fi

        echo ""
        echo "✅ 文件传送完成。"
        echo "------------------------"
        echo ""
        )
        ;;


      1004)
        (
          # 仅安装/管理定时任务，不在打开此选项时执行删除备份。
          local_script='/home/备份/beifen.sh'
          github_script='https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/beifen/beifen.sh'
          if [[ $EUID -ne 0 ]]; then echo '请使用root操作。'; exit 1; fi
          if ! command -v python3 >/dev/null 2>&1; then echo '需先安装python3，未作修改。'; exit 1; fi
          mkdir -p '/home/备份' || exit 1
          if [[ -L "$local_script" ]]; then echo '脚本路径是符号链接，拒绝操作。'; exit 1; fi
          if [[ ! -f "$local_script" ]]; then
            echo '▶️ 正在下载备份清理脚本...'
            tmp_script=$(mktemp '/home/备份/.beifen-download.XXXXXXXX') || exit 1
            trap 'rm -f -- "$tmp_script"' EXIT
            if ! curl -fsSL --connect-timeout 10 --max-time 60 "$github_script" -o "$tmp_script" ||
               [[ ! -s "$tmp_script" ]] || ! bash -n "$tmp_script"; then
              echo '❌ 下载失败或脚本语法错误，未安装、未添加任务。'; exit 1
            fi
            chmod 700 "$tmp_script" && mv -f -- "$tmp_script" "$local_script" || exit 1
            echo '✅ 备份清理脚本安装完成（未执行清理）。'
          else
            echo "本地脚本：$local_script（不执行清理）"
            tmp_script=$(mktemp '/home/备份/.beifen-check.XXXXXXXX') || exit 1
            trap 'rm -f -- "$tmp_script"' EXIT
            if ! curl -fsSL --connect-timeout 3 --max-time 10 "$github_script" -o "$tmp_script" ||
               [[ ! -s "$tmp_script" ]] || ! bash -n "$tmp_script"; then
              echo '远程更新检测失败或远程脚本语法异常，继续使用本地文件。'
            elif cmp -s -- "$local_script" "$tmp_script"; then
              echo '本地与远程内容一致，无需更新。'
            else
              echo -e "${gl_kjlan}------------------------${gl_bai}"
              echo '检测到远程与本地内容不同。更新会覆盖本地清理规则。'
              echo '远程文件在/beifen/beifen.sh'
              echo -e "${gl_kjlan}------------------------${gl_bai}"
              echo '1. 继续使用本地文件（默认）'
              echo '2. 更新为远程文件'
              echo -e "${gl_kjlan}------------------------${gl_bai}"
              echo '0. 返回上一级'
              IFS= read -r -p '请选择 [默认1]：' script_choice || exit 0
              case "${script_choice:-1}" in
                1) echo '保留本地文件，继续检查定时任务。' ;;
                2)
                  IFS= read -r -p '确认使用远程文件覆盖本地清理规则？[y/N]：' update_confirm || exit 0
                  case "$update_confirm" in
                    [Yy]|[Yy][Ee][Ss])
                      chmod 700 "$tmp_script" && mv -f -- "$tmp_script" "$local_script" || exit 1
                      echo '✅ 远程文件已更新，本地原文件未备份（未执行清理）。'
                      ;;
                    *) echo '已取消更新，继续使用本地文件。' ;;
                  esac
                  ;;
                0) exit 0 ;;
                *) echo '无效选项，未更新或修改定时任务。'; exit 1 ;;
              esac
            fi
          fi
          if ! bash -n "$local_script"; then echo '脚本语法错误，未配置定时任务。'; exit 1; fi
          if ! command -v crontab >/dev/null 2>&1; then
            echo '未安装crontab，请先安装cron/cronie后重新进入此选项。'; exit 1
          fi
          python3 - 3<&0 <<'PY_BE清理'
import fcntl,os,pathlib,re,subprocess,sys,tempfile,time
start='# 备份清理';end='# 备份清理结束'
job='*/5 * * * * /bin/bash /home/备份/beifen.sh >/dev/null 2>&1'
state=pathlib.Path('/home/备份/.beifen-cron-enabled')
def readcron():
    p=subprocess.run(['crontab','-l'],capture_output=True,text=True,env={**os.environ,'LC_ALL':'C'})
    if p.returncode==0:return p.stdout
    if p.returncode==1 and 'no crontab for' in p.stderr.lower():return ''
    raise ValueError('无法读取crontab，拒绝覆盖现有任务')
def task(line):
    s=line.strip()
    return bool(s and not s.startswith('#') and re.search(r'(?<![\w/])/home/备份/beifen\.sh(?=[\s\"\x27;]|$)',s))
def ask():
    print('是否添加每5分钟执行一次的备份清理任务？将按脚本规则自动删除旧备份。[y/N]：',end='',flush=True)
    with os.fdopen(os.dup(3)) as inp:return inp.readline().strip().lower() in ('y','yes')
try:
    with open('/run/lock/kejilion-beifen-cron.lock','a') as lock:
        fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
        if state.is_symlink():raise ValueError('启用状态文件是符号链接，拒绝操作')
        original=readcron();lines=original.splitlines()
        enabled=state.exists() or any(task(line) for line in lines)
        if not enabled and not ask():
            print('未启用定时清理；下次进入仍会询问。');sys.exit(0)
        # Remove only this task and its markers, leaving unrelated cron lines untouched.
        kept=[line for line in lines if line.strip() not in (start,end) and not task(line)]
        desired='\n'.join(kept+[start,job,end])+'\n'
        if original!=desired:
            backup=pathlib.Path('/home/备份')/('crontab.before-beifen-'+str(time.time_ns())+'.bak')
            fd=os.open(backup,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600)
            with os.fdopen(fd,'w') as out:out.write(original)
            if readcron()!=original:raise ValueError('其他程序修改了crontab，本次取消，请重试')
            subprocess.run(['crontab','-'],input=desired,text=True,check=True)
            print('原定时任务已备份：'+str(backup))
        if readcron()!=desired:raise ValueError('定时任务读回不一致，未确认成功，请检查crontab')
        fd,tmp=tempfile.mkstemp(prefix='.beifen-enabled-',dir=state.parent)
        try:
            with os.fdopen(fd,'w') as out:out.write('enabled\n')
            os.replace(tmp,state)
        finally:
            if os.path.exists(tmp):os.unlink(tmp)
        print('✅ 备份清理定时任务已启用并校验（每5分钟，已去重/修复）。')
        print(start+'\n'+job+'\n'+end)
        print('任务被意外删除后，再次进入此选项会自动恢复。')
        print('若要彻底停用，请同时删除此任务块和 /home/备份/.beifen-cron-enabled 状态文件。')
except BlockingIOError:print('另一窗口正在配置备份清理任务，请稍后重试。');sys.exit(1)
except (OSError,ValueError,subprocess.SubprocessError) as e:print('❌ 定时任务配置失败：'+str(e));sys.exit(1)
PY_BE清理
        )
        ;;
		
      1005)
        echo "▶️ 正在启动备份合并脚本..."
        run_local_first_app_script "▶️ 安装beifenhebing..." "/root/yingyong/beifenhebing.sh" "https://raw.githubusercontent.com/zaixiangjian/sh/refs/heads/main/yingyong/beifenhebing.sh"
        echo "✅ 备份合并脚本安装完成。"
        ;;




      0)
        kejilion
        ;;
      *)
        echo "无效的输入!"
        ;;
    esac
    break_end

  done
}


linux_work() {

	while true; do
	  clear
	  send_stats "我的工作区"
	  echo -e "▶ 我的工作区"
	  echo -e "系统将为你提供可以后台常驻运行的工作区，你可以用来执行长时间的任务"
	  echo -e "即使你断开SSH，工作区中的任务也不会中断，后台常驻任务。"
	  echo -e "${gl_huang}提示: ${gl_bai}进入工作区后使用Ctrl+b再单独按d，退出工作区！"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}1.   ${gl_bai}1号工作区"
	  echo -e "${gl_kjlan}2.   ${gl_bai}2号工作区"
	  echo -e "${gl_kjlan}3.   ${gl_bai}3号工作区"
	  echo -e "${gl_kjlan}4.   ${gl_bai}4号工作区"
	  echo -e "${gl_kjlan}5.   ${gl_bai}5号工作区"
	  echo -e "${gl_kjlan}6.   ${gl_bai}6号工作区"
	  echo -e "${gl_kjlan}7.   ${gl_bai}7号工作区"
	  echo -e "${gl_kjlan}8.   ${gl_bai}8号工作区"
	  echo -e "${gl_kjlan}9.   ${gl_bai}9号工作区"
	  echo -e "${gl_kjlan}10.  ${gl_bai}10号工作区"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}99.  ${gl_bai}工作区管理 ${gl_huang}★${gl_bai}"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}0.   ${gl_bai}返回主菜单"
	  echo -e "${gl_kjlan}------------------------${gl_bai}"
	  read -e -p "请输入你的选择: " sub_choice

	  case $sub_choice in

		  1)
			  clear
			  install tmux
			  SESSION_NAME="work1"
			  send_stats "启动工作区$SESSION_NAME"
			  tmux_run

			  ;;
		  2)
			  clear
			  install tmux
			  SESSION_NAME="work2"
			  send_stats "启动工作区$SESSION_NAME"
			  tmux_run
			  ;;
		  3)
			  clear
			  install tmux
			  SESSION_NAME="work3"
			  send_stats "启动工作区$SESSION_NAME"
			  tmux_run
			  ;;
		  4)
			  clear
			  install tmux
			  SESSION_NAME="work4"
			  send_stats "启动工作区$SESSION_NAME"
			  tmux_run
			  ;;
		  5)
			  clear
			  install tmux
			  SESSION_NAME="work5"
			  send_stats "启动工作区$SESSION_NAME"
			  tmux_run
			  ;;
		  6)
			  clear
			  install tmux
			  SESSION_NAME="work6"
			  send_stats "启动工作区$SESSION_NAME"
			  tmux_run
			  ;;
		  7)
			  clear
			  install tmux
			  SESSION_NAME="work7"
			  send_stats "启动工作区$SESSION_NAME"
			  tmux_run
			  ;;
		  8)
			  clear
			  install tmux
			  SESSION_NAME="work8"
			  send_stats "启动工作区$SESSION_NAME"
			  tmux_run
			  ;;
		  9)
			  clear
			  install tmux
			  SESSION_NAME="work9"
			  send_stats "启动工作区$SESSION_NAME"
			  tmux_run
			  ;;
		  10)
			  clear
			  install tmux
			  SESSION_NAME="work10"
			  send_stats "启动工作区$SESSION_NAME"
			  tmux_run
			  ;;

		  99)
			while true; do
			  clear
			  send_stats "工作区管理"
			  echo "当前已存在的工作区列表"
			  echo "------------------------"
			  tmux list-sessions
			  echo "------------------------"
			  echo "1. 创建/进入工作区"
			  echo "2. 注入命令到后台工作区"
			  echo "3. 删除指定工作区"
			  echo "------------------------"
			  echo "0. 返回上一级"
			  echo "------------------------"
			  read -e -p "请输入你的选择: " gongzuoqu_del
			  case "$gongzuoqu_del" in
				1)
				  read -e -p "请输入你创建或进入的工作区名称，如1001 kj001 work1: " SESSION_NAME
				  tmux_run
				  send_stats "自定义工作区"
				  ;;

				2)
				  read -e -p "请输入你要后台执行的命令，如:curl -fsSL https://get.docker.com | sh: " tmuxd
				  tmux_run_d
				  send_stats "注入命令到后台工作区"
				  ;;

				3)
				  read -e -p "请输入要删除的工作区名称: " gongzuoqu_name
				  tmux kill-window -t $gongzuoqu_name
				  send_stats "删除工作区"
				  ;;
				0)
				  break
				  ;;
				*)
				  echo "无效的选择，请输入 Y 或 N。"
				  ;;
			  esac
			done

			  ;;
		  0)
			  kejilion
			  ;;
		  *)
			  echo "无效的输入!"
			  ;;
	  esac
	  break_end

	done


}












linux_Settings() {

	while true; do
	  clear
	  # send_stats "系统工具"
	  echo -e "▶ 系统工具"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}1.   ${gl_bai}设置脚本启动快捷键                 ${gl_kjlan}2.   ${gl_bai}修改登录密码 ${gl_huang}★${gl_bai}"
	  echo -e "${gl_kjlan}3.   ${gl_bai}ROOT密码登录模式                   ${gl_kjlan}4.   ${gl_bai}安装Python指定版本"
	  echo -e "${gl_kjlan}5.   ${gl_bai}开放所有端口                       ${gl_kjlan}6.   ${gl_bai}修改SSH连接端口"
	  echo -e "${gl_kjlan}7.   ${gl_bai}优化DNS地址                        ${gl_kjlan}8.   ${gl_bai}一键重装系统 ${gl_huang}★${gl_bai}"
	  echo -e "${gl_kjlan}9.   ${gl_bai}禁用ROOT账户创建新账户             ${gl_kjlan}10.  ${gl_bai}切换优先ipv4/ipv6"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}11.  ${gl_bai}查看端口占用状态                   ${gl_kjlan}12.  ${gl_bai}修改虚拟内存大小"
	  echo -e "${gl_kjlan}13.  ${gl_bai}用户管理                           ${gl_kjlan}14.  ${gl_bai}用户/密码生成器"
	  echo -e "${gl_kjlan}15.  ${gl_bai}系统时区调整 ${gl_huang}★${gl_bai}                       ${gl_kjlan}16.  ${gl_bai}设置BBR3加速"
	  echo -e "${gl_kjlan}17.  ${gl_bai}防火墙高级管理器                   ${gl_kjlan}18.  ${gl_bai}修改主机名"
	  echo -e "${gl_kjlan}19.  ${gl_bai}切换系统更新源                     ${gl_kjlan}20.  ${gl_bai}定时任务管理"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}21.  ${gl_bai}本机host解析                       ${gl_kjlan}22.  ${gl_bai}fail2banSSH防御程序"
	  echo -e "${gl_kjlan}23.  ${gl_bai}限流自动关机                       ${gl_kjlan}24.  ${gl_bai}ROOT私钥登录模式"
	  echo -e "${gl_kjlan}25.  ${gl_bai}TG-bot系统监控预警                 ${gl_kjlan}26.  ${gl_bai}修复OpenSSH高危漏洞（岫源）"
	  echo -e "${gl_kjlan}27.  ${gl_bai}红帽系Linux内核升级                ${gl_kjlan}28.  ${gl_bai}Linux系统内核参数优化 ${gl_huang}★${gl_bai}"
	  echo -e "${gl_kjlan}29.  ${gl_bai}病毒扫描工具 ${gl_huang}★${gl_bai}                     ${gl_kjlan}30.  ${gl_bai}文件管理器"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}31.  ${gl_bai}切换系统语言                       ${gl_kjlan}32.  ${gl_bai}命令行美化工具"
	  echo -e "${gl_kjlan}33.  ${gl_bai}设置系统回收站"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}41.  ${gl_bai}留言板                             ${gl_kjlan}66.  ${gl_bai}一条龙系统调优 ${gl_huang}★${gl_bai}"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}99.  ${gl_bai}重启服务器                         ${gl_kjlan}100. ${gl_bai}隐私与安全"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}101. ${gl_bai}卸载科技lion脚本"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}0.   ${gl_bai}返回主菜单"
	  echo -e "${gl_kjlan}------------------------${gl_bai}"
	  read -e -p "请输入你的选择: " sub_choice

	  case $sub_choice in
		  1)
			  while true; do
				  clear
				  read -e -p "请输入你的快捷按键（输入0退出）: " kuaijiejian
				  if [ "$kuaijiejian" == "0" ]; then
					   break_end
					   linux_Settings
				  fi

				  sed -i '/alias .*='\''k'\''$/d' ~/.bashrc

				  echo "alias $kuaijiejian='k'" >> ~/.bashrc
				  sleep 1
				  source ~/.bashrc

				  echo "快捷键已设置"
				  send_stats "脚本快捷键已设置"
				  break_end
				  linux_Settings
			  done
			  ;;

		  2)
			  clear
			  send_stats "设置你的登录密码"
			  echo "设置你的登录密码"
			  passwd
			  ;;
		  3)
			  root_use
			  send_stats "root密码模式"
			  add_sshpasswd
			  ;;

		  4)
			root_use
			send_stats "py版本管理"
			echo "python版本管理"
			echo "视频介绍: https://www.bilibili.com/video/BV1Pm42157cK?t=0.1"
			echo "---------------------------------------"
			echo "该功能可无缝安装python官方支持的任何版本！"
			VERSION=$(python3 -V 2>&1 | awk '{print $2}')
			echo -e "当前python版本号: ${gl_huang}$VERSION${gl_bai}"
			echo "------------"
			echo "推荐版本:  3.12    3.11    3.10    3.9    3.8    2.7"
			echo "查询更多版本: https://www.python.org/downloads/"
			echo "------------"
			read -e -p "输入你要安装的python版本号（输入0退出）: " py_new_v


			if [[ "$py_new_v" == "0" ]]; then
				send_stats "脚本PY管理"
				break_end
				linux_Settings
			fi


			if ! grep -q 'export PYENV_ROOT="\$HOME/.pyenv"' ~/.bashrc; then
				if command -v yum &>/dev/null; then
					yum update -y && yum install git -y
					yum groupinstall "Development Tools" -y
					yum install openssl-devel bzip2-devel libffi-devel ncurses-devel zlib-devel readline-devel sqlite-devel xz-devel findutils -y

					curl -O https://www.openssl.org/source/openssl-1.1.1u.tar.gz
					tar -xzf openssl-1.1.1u.tar.gz
					cd openssl-1.1.1u
					./config --prefix=/usr/local/openssl --openssldir=/usr/local/openssl shared zlib
					make
					make install
					echo "/usr/local/openssl/lib" > /etc/ld.so.conf.d/openssl-1.1.1u.conf
					ldconfig -v
					cd ..

					export LDFLAGS="-L/usr/local/openssl/lib"
					export CPPFLAGS="-I/usr/local/openssl/include"
					export PKG_CONFIG_PATH="/usr/local/openssl/lib/pkgconfig"

				elif command -v apt &>/dev/null; then
					apt update -y && apt install git -y
					apt install build-essential libssl-dev zlib1g-dev libbz2-dev libreadline-dev libsqlite3-dev wget curl llvm libncurses5-dev libncursesw5-dev xz-utils tk-dev libffi-dev liblzma-dev libgdbm-dev libnss3-dev libedit-dev -y
				elif command -v apk &>/dev/null; then
					apk update && apk add git
					apk add --no-cache bash gcc musl-dev libffi-dev openssl-dev bzip2-dev zlib-dev readline-dev sqlite-dev libc6-compat linux-headers make xz-dev build-base  ncurses-dev
				else
					echo "未知的包管理器!"
					return
				fi

				curl https://pyenv.run | bash
				cat << EOF >> ~/.bashrc

export PYENV_ROOT="\$HOME/.pyenv"
if [[ -d "\$PYENV_ROOT/bin" ]]; then
  export PATH="\$PYENV_ROOT/bin:\$PATH"
fi
eval "\$(pyenv init --path)"
eval "\$(pyenv init -)"
eval "\$(pyenv virtualenv-init -)"

EOF

			fi

			sleep 1
			source ~/.bashrc
			sleep 1
			pyenv install $py_new_v
			pyenv global $py_new_v

			rm -rf /tmp/python-build.*
			rm -rf $(pyenv root)/cache/*

			VERSION=$(python -V 2>&1 | awk '{print $2}')
			echo -e "当前python版本号: ${gl_huang}$VERSION${gl_bai}"
			send_stats "脚本PY版本切换"

			  ;;

		  5)
			  root_use
			  send_stats "开放端口"
			  iptables_open
			  remove iptables-persistent ufw firewalld iptables-services > /dev/null 2>&1
			  echo "端口已全部开放"

			  ;;
		  6)
			root_use
			send_stats "修改SSH端口"

			while true; do
				clear
				sed -i 's/#Port/Port/' /etc/ssh/sshd_config

				# 读取当前的 SSH 端口号
				current_port=$(grep -E '^ *Port [0-9]+' /etc/ssh/sshd_config | awk '{print $2}')

				# 打印当前的 SSH 端口号
				echo -e "当前的 SSH 端口号是:  ${gl_huang}$current_port ${gl_bai}"

				echo "------------------------"
				echo "端口号范围1到65535之间的数字。（输入0退出）"

				# 提示用户输入新的 SSH 端口号
				read -e -p "请输入新的 SSH 端口号: " new_port

				# 判断端口号是否在有效范围内
				if [[ $new_port =~ ^[0-9]+$ ]]; then  # 检查输入是否为数字
					if [[ $new_port -ge 1 && $new_port -le 65535 ]]; then
						send_stats "SSH端口已修改"
						new_ssh_port
					elif [[ $new_port -eq 0 ]]; then
						send_stats "退出SSH端口修改"
						break
					else
						echo "端口号无效，请输入1到65535之间的数字。"
						send_stats "输入无效SSH端口"
						break_end
					fi
				else
					echo "输入无效，请输入数字。"
					send_stats "输入无效SSH端口"
					break_end
				fi
			done


			  ;;


		  7)
			root_use
			send_stats "优化DNS"

			while true; do
				clear
				echo "优化DNS地址"
				echo "------------------------"
				echo "当前DNS地址"
				cat /etc/resolv.conf
				echo "------------------------"
				echo ""
				echo "1. 国外DNS优化: "
				echo " v4: 1.1.1.1 8.8.8.8"
				echo " v6: 2606:4700:4700::1111 2001:4860:4860::8888"
				echo "2. 国内DNS优化: "
				echo " v4: 223.5.5.5 183.60.83.19"
				echo " v6: 2400:3200::1 2400:da00::6666"
				echo "3. 手动编辑DNS配置"
				echo "------------------------"
				echo "0. 返回上一级"
				echo "------------------------"
				read -e -p "请输入你的选择: " Limiting
				case "$Limiting" in
				  1)
					dns1_ipv4="1.1.1.1"
					dns2_ipv4="8.8.8.8"
					dns1_ipv6="2606:4700:4700::1111"
					dns2_ipv6="2001:4860:4860::8888"
					set_dns
					send_stats "国外DNS优化"
					;;
				  2)
					dns1_ipv4="223.5.5.5"
					dns2_ipv4="183.60.83.19"
					dns1_ipv6="2400:3200::1"
					dns2_ipv6="2400:da00::6666"
					set_dns
					send_stats "国内DNS优化"
					;;
				  3)
					install nano
					nano /etc/resolv.conf
					send_stats "手动编辑DNS配置"
					;;
				  *)
					break
					;;
				esac
			done
			  ;;

		  8)

			dd_xitong
			  ;;
		  9)
			root_use
			send_stats "新用户禁用root"
			read -e -p "请输入新用户名（输入0退出）: " new_username
			if [ "$new_username" == "0" ]; then
				break_end
				linux_Settings
			fi

			useradd -m -s /bin/bash "$new_username"
			passwd "$new_username"

			echo "$new_username ALL=(ALL:ALL) ALL" | tee -a /etc/sudoers

			passwd -l root

			echo "操作已完成。"
			;;


		  10)
			root_use
			send_stats "设置v4/v6优先级"
			while true; do
				clear
				echo "设置v4/v6优先级"
				echo "------------------------"
				ipv6_disabled=$(sysctl -n net.ipv6.conf.all.disable_ipv6)

				if [ "$ipv6_disabled" -eq 1 ]; then
					echo -e "当前网络优先级设置: ${gl_huang}IPv4${gl_bai} 优先"
				else
					echo -e "当前网络优先级设置: ${gl_huang}IPv6${gl_bai} 优先"
				fi
				echo ""
				echo "------------------------"
				echo "1. IPv4 优先          2. IPv6 优先          3. IPv6 修复工具          0. 退出"
				echo "------------------------"
				read -e -p "选择优先的网络: " choice

				case $choice in
					1)
						sysctl -w net.ipv6.conf.all.disable_ipv6=1 > /dev/null 2>&1
						echo "已切换为 IPv4 优先"
						send_stats "已切换为 IPv4 优先"
						;;
					2)
						sysctl -w net.ipv6.conf.all.disable_ipv6=0 > /dev/null 2>&1
						echo "已切换为 IPv6 优先"
						send_stats "已切换为 IPv6 优先"
						;;

					3)
						clear
						bash <(curl -L -s jhb.ovh/jb/v6.sh)
						echo "该功能由jhb大神提供，感谢他！"
						send_stats "ipv6修复"
						;;

					*)
						break
						;;

				esac
			done
			;;

		  11)
			clear
			ss -tulnape
			;;

		  12)
			root_use
			send_stats "设置虚拟内存"
			while true; do
				clear
				echo "设置虚拟内存"
				swap_used=$(free -m | awk 'NR==3{print $3}')
				swap_total=$(free -m | awk 'NR==3{print $2}')
				swap_info=$(free -m | awk 'NR==3{used=$3; total=$2; if (total == 0) {percentage=0} else {percentage=used*100/total}; printf "%dMB/%dMB (%d%%)", used, total, percentage}')

				echo -e "当前虚拟内存: ${gl_huang}$swap_info${gl_bai}"
				echo "------------------------"
				echo "1. 分配1024MB         2. 分配2048MB         3. 自定义大小         0. 退出"
				echo "------------------------"
				read -e -p "请输入你的选择: " choice

				case "$choice" in
				  1)
					send_stats "已设置1G虚拟内存"
					new_swap=1024
					add_swap

					;;
				  2)
					send_stats "已设置2G虚拟内存"
					new_swap=2048
					add_swap

					;;
				  3)
					read -e -p "请输入虚拟内存大小MB: " new_swap
					add_swap
					send_stats "已设置自定义虚拟内存"
					;;

				  *)
					break
					;;
				esac
			done
			;;

		  13)
			  while true; do
				root_use
				send_stats "用户管理"
				echo "用户列表"
				echo "----------------------------------------------------------------------------"
				printf "%-24s %-34s %-20s %-10s\n" "用户名" "用户权限" "用户组" "sudo权限"
				while IFS=: read -r username _ userid groupid _ _ homedir shell; do
					groups=$(groups "$username" | cut -d : -f 2)
					sudo_status=$(sudo -n -lU "$username" 2>/dev/null | grep -q '(ALL : ALL)' && echo "Yes" || echo "No")
					printf "%-20s %-30s %-20s %-10s\n" "$username" "$homedir" "$groups" "$sudo_status"
				done < /etc/passwd


				  echo ""
				  echo "账户操作"
				  echo "------------------------"
				  echo "1. 创建普通账户             2. 创建高级账户"
				  echo "------------------------"
				  echo "3. 赋予最高权限             4. 取消最高权限"
				  echo "------------------------"
				  echo "5. 删除账号"
				  echo "------------------------"
				  echo "0. 返回上一级选单"
				  echo "------------------------"
				  read -e -p "请输入你的选择: " sub_choice

				  case $sub_choice in
					  1)
					   # 提示用户输入新用户名
					   read -e -p "请输入新用户名: " new_username

					   # 创建新用户并设置密码
					   useradd -m -s /bin/bash "$new_username"
					   passwd "$new_username"

					   echo "操作已完成。"
						  ;;

					  2)
					   # 提示用户输入新用户名
					   read -e -p "请输入新用户名: " new_username

					   # 创建新用户并设置密码
					   useradd -m -s /bin/bash "$new_username"
					   passwd "$new_username"

					   # 赋予新用户sudo权限
					   echo "$new_username ALL=(ALL:ALL) ALL" | sudo tee -a /etc/sudoers

					   echo "操作已完成。"

						  ;;
					  3)
					   read -e -p "请输入用户名: " username
					   # 赋予新用户sudo权限
					   echo "$username ALL=(ALL:ALL) ALL" | sudo tee -a /etc/sudoers
						  ;;
					  4)
					   read -e -p "请输入用户名: " username
					   # 从sudoers文件中移除用户的sudo权限
					   sed -i "/^$username\sALL=(ALL:ALL)\sALL/d" /etc/sudoers

						  ;;
					  5)
					   read -e -p "请输入要删除的用户名: " username
					   # 删除用户及其主目录
					   userdel -r "$username"
						  ;;

					  0)
						  break  # 跳出循环，退出菜单
						  ;;

					  *)
						  break  # 跳出循环，退出菜单
						  ;;
				  esac
			  done
			  ;;

		  14)
			clear
			send_stats "用户信息生成器"
			echo "随机用户名"
			echo "------------------------"
			for i in {1..5}; do
				username="user$(< /dev/urandom tr -dc _a-z0-9 | head -c6)"
				echo "随机用户名 $i: $username"
			done

			echo ""
			echo "随机姓名"
			echo "------------------------"
			first_names=("John" "Jane" "Michael" "Emily" "David" "Sophia" "William" "Olivia" "James" "Emma" "Ava" "Liam" "Mia" "Noah" "Isabella")
			last_names=("Smith" "Johnson" "Brown" "Davis" "Wilson" "Miller" "Jones" "Garcia" "Martinez" "Williams" "Lee" "Gonzalez" "Rodriguez" "Hernandez")

			# 生成5个随机用户姓名
			for i in {1..5}; do
				first_name_index=$((RANDOM % ${#first_names[@]}))
				last_name_index=$((RANDOM % ${#last_names[@]}))
				user_name="${first_names[$first_name_index]} ${last_names[$last_name_index]}"
				echo "随机用户姓名 $i: $user_name"
			done

			echo ""
			echo "随机UUID"
			echo "------------------------"
			for i in {1..5}; do
				uuid=$(cat /proc/sys/kernel/random/uuid)
				echo "随机UUID $i: $uuid"
			done

			echo ""
			echo "16位随机密码"
			echo "------------------------"
			for i in {1..5}; do
				password=$(< /dev/urandom tr -dc _A-Z-a-z-0-9 | head -c16)
				echo "随机密码 $i: $password"
			done

			echo ""
			echo "32位随机密码"
			echo "------------------------"
			for i in {1..5}; do
				password=$(< /dev/urandom tr -dc _A-Z-a-z-0-9 | head -c32)
				echo "随机密码 $i: $password"
			done
			echo ""

			  ;;

		  15)
			root_use
			send_stats "换时区"
			while true; do
				clear
				echo "系统时间信息"

				# 获取当前系统时区
				timezone=$(current_timezone)

				# 获取当前系统时间
				current_time=$(date +"%Y-%m-%d %H:%M:%S")

				# 显示时区和时间
				echo "当前系统时区：$timezone"
				echo "当前系统时间：$current_time"

				echo ""
				echo "时区切换"
				echo "------------------------"
				echo "亚洲"
				echo "1.  中国上海时间             2.  中国香港时间"
				echo "3.  日本东京时间             4.  韩国首尔时间"
				echo "5.  新加坡时间               6.  印度加尔各答时间"
				echo "7.  阿联酋迪拜时间           8.  澳大利亚悉尼时间"
				echo "9.  泰国曼谷时间"
				echo "------------------------"
				echo "欧洲"
				echo "11. 英国伦敦时间             12. 法国巴黎时间"
				echo "13. 德国柏林时间             14. 俄罗斯莫斯科时间"
				echo "15. 荷兰尤特赖赫特时间       16. 西班牙马德里时间"
				echo "------------------------"
				echo "美洲"
				echo "21. 美国西部时间             22. 美国东部时间"
				echo "23. 加拿大时间               24. 墨西哥时间"
				echo "25. 巴西时间                 26. 阿根廷时间"
				echo "------------------------"
				echo "888. 安装 Chrony"
				echo "999. 手动校时（不改变时区）"
				echo "0. 返回上一级选单"
				echo "------------------------"
				read -e -p "请输入你的选择: " sub_choice || break

				case $sub_choice in
					1) set_timedate Asia/Shanghai ;;
					2) set_timedate Asia/Hong_Kong ;;
					3) set_timedate Asia/Tokyo ;;
					4) set_timedate Asia/Seoul ;;
					5) set_timedate Asia/Singapore ;;
					6) set_timedate Asia/Kolkata ;;
					7) set_timedate Asia/Dubai ;;
					8) set_timedate Australia/Sydney ;;
					9) set_timedate Asia/Bangkok ;;
					11) set_timedate Europe/London ;;
					12) set_timedate Europe/Paris ;;
					13) set_timedate Europe/Berlin ;;
					14) set_timedate Europe/Moscow ;;
					15) set_timedate Europe/Amsterdam ;;
					16) set_timedate Europe/Madrid ;;
					21) set_timedate America/Los_Angeles ;;
					22) set_timedate America/New_York ;;
					23) set_timedate America/Vancouver ;;
					24) set_timedate America/Mexico_City ;;
					25) set_timedate America/Sao_Paulo ;;
					26) set_timedate America/Argentina/Buenos_Aires ;;
					888) install_chrony_for_clock_sync; break_end ;;
					999) manual_clock_sync; break_end ;;
					0) break ;; # 跳出循环，退出菜单
					*) break ;; # 跳出循环，退出菜单
				esac
			done
			  ;;

		  16)

			bbrv3
			  ;;

		  17)
		  root_use
		  while true; do
			if dpkg -l | grep -q iptables-persistent; then
				  clear
				  echo "高级防火墙管理"
				  send_stats "高级防火墙管理"
				  echo "------------------------"
				  iptables -L INPUT

				  echo ""
				  echo "防火墙管理"
				  echo "------------------------"
				  echo "1. 开放指定端口              2. 关闭指定端口"
				  echo "3. 开放所有端口              4. 关闭所有端口"
				  echo "------------------------"
				  echo "5. IP白名单                  6. IP黑名单"
				  echo "7. 清除指定IP"
				  echo "------------------------"
				  echo "9. 卸载防火墙"
				  echo "------------------------"
				  echo "0. 返回上一级选单"
				  echo "------------------------"
				  read -e -p "请输入你的选择: " sub_choice

				  case $sub_choice in
					  1)
						   read -e -p "请输入开放的端口号: " o_port
						   sed -i "/COMMIT/i -A INPUT -p tcp --dport $o_port -j ACCEPT" /etc/iptables/rules.v4
						   sed -i "/COMMIT/i -A INPUT -p udp --dport $o_port -j ACCEPT" /etc/iptables/rules.v4
						   iptables-restore < /etc/iptables/rules.v4
						   send_stats "开放指定端口"

						  ;;
					  2)
						  read -e -p "请输入关闭的端口号: " c_port
						  sed -i "/--dport $c_port/d" /etc/iptables/rules.v4
						  iptables-restore < /etc/iptables/rules.v4
						  send_stats "关闭指定端口"
						  ;;

					  3)
						  current_port=$(grep -E '^ *Port [0-9]+' /etc/ssh/sshd_config | awk '{print $2}')

						  cat > /etc/iptables/rules.v4 << EOF
*filter
:INPUT ACCEPT [0:0]
:FORWARD ACCEPT [0:0]
:OUTPUT ACCEPT [0:0]
-A INPUT -m state --state ESTABLISHED,RELATED -j ACCEPT
-A OUTPUT -m state --state ESTABLISHED,RELATED -j ACCEPT
-A INPUT -i lo -j ACCEPT
-A FORWARD -i lo -j ACCEPT
-A INPUT -p tcp --dport $current_port -j ACCEPT
COMMIT
EOF
						  iptables-restore < /etc/iptables/rules.v4
						  send_stats "开放所有端口"
						  ;;
					  4)
						  current_port=$(grep -E '^ *Port [0-9]+' /etc/ssh/sshd_config | awk '{print $2}')

						  cat > /etc/iptables/rules.v4 << EOF
*filter
:INPUT DROP [0:0]
:FORWARD DROP [0:0]
:OUTPUT ACCEPT [0:0]
-A INPUT -m state --state ESTABLISHED,RELATED -j ACCEPT
-A OUTPUT -m state --state ESTABLISHED,RELATED -j ACCEPT
-A INPUT -i lo -j ACCEPT
-A FORWARD -i lo -j ACCEPT
-A INPUT -p tcp --dport $current_port -j ACCEPT
COMMIT
EOF
						  iptables-restore < /etc/iptables/rules.v4
						  send_stats "关闭所有端口"
						  ;;

					  5)
						  read -e -p "请输入放行的IP: " o_ip
						  sed -i "/COMMIT/i -A INPUT -s $o_ip -j ACCEPT" /etc/iptables/rules.v4
						  iptables-restore < /etc/iptables/rules.v4
						  send_stats "IP白名单"
						  ;;

					  6)
						  read -e -p "请输入封锁的IP: " c_ip
						  sed -i "/COMMIT/i -A INPUT -s $c_ip -j DROP" /etc/iptables/rules.v4
						  iptables-restore < /etc/iptables/rules.v4
						  send_stats "IP黑名单"
						  ;;

					  7)
						  read -e -p "请输入清除的IP: " d_ip
						  sed -i "/-A INPUT -s $d_ip/d" /etc/iptables/rules.v4
						  iptables-restore < /etc/iptables/rules.v4
						  send_stats "清除指定IP"
						  ;;

					  9)
						  remove iptables-persistent
						  rm /etc/iptables/rules.v4
						  send_stats "卸载防火墙"
						  break

						  ;;

					  *)
						  break  # 跳出循环，退出菜单
						  ;;

				  esac
			else

				clear
				echo "将为你安装防火墙，该防火墙仅支持Debian/Ubuntu"
				echo "------------------------------------------------"
				read -e -p "确定继续吗？(Y/N): " choice

				case "$choice" in
				  [Yy])
					if [ -r /etc/os-release ]; then
						. /etc/os-release
						if [ "$ID" != "debian" ] && [ "$ID" != "ubuntu" ]; then
							echo "当前环境不支持，仅支持Debian和Ubuntu系统"
							break_end
							linux_Settings
						fi
					else
						echo "无法确定操作系统类型"
						break
					fi

					clear
					iptables_open
					remove iptables-persistent ufw
					rm /etc/iptables/rules.v4

					apt update -y && apt install -y iptables-persistent

					current_port=$(grep -E '^ *Port [0-9]+' /etc/ssh/sshd_config | awk '{print $2}')

					cat > /etc/iptables/rules.v4 << EOF
*filter
:INPUT DROP [0:0]
:FORWARD DROP [0:0]
:OUTPUT ACCEPT [0:0]
-A INPUT -m state --state ESTABLISHED,RELATED -j ACCEPT
-A OUTPUT -m state --state ESTABLISHED,RELATED -j ACCEPT
-A INPUT -i lo -j ACCEPT
-A FORWARD -i lo -j ACCEPT
-A INPUT -p tcp --dport $current_port -j ACCEPT
COMMIT
EOF

					iptables-restore < /etc/iptables/rules.v4
					systemctl enable netfilter-persistent
					echo "防火墙安装完成"
					break_end
					;;
				  *)
					echo "已取消"
					break
					;;
				esac
			fi
		  done
			  ;;

		  18)
		  root_use
		  send_stats "修改主机名"

		  while true; do
			  clear
			  current_hostname=$(uname -n)
			  echo -e "当前主机名: ${gl_huang}$current_hostname${gl_bai}"
			  echo "------------------------"
			  read -e -p "请输入新的主机名（输入0退出）: " new_hostname
			  if [ -n "$new_hostname" ] && [ "$new_hostname" != "0" ]; then
				  if [ -f /etc/alpine-release ]; then
					  # Alpine
					  echo "$new_hostname" > /etc/hostname
					  hostname "$new_hostname"
				  else
					  # 其他系统，如 Debian, Ubuntu, CentOS 等
					  hostnamectl set-hostname "$new_hostname"
					  sed -i "s/$current_hostname/$new_hostname/g" /etc/hostname
					  systemctl restart systemd-hostnamed
				  fi

				  if grep -q "127.0.0.1" /etc/hosts; then
					  sed -i "s/127.0.0.1 .*/127.0.0.1       $new_hostname localhost localhost.localdomain/g" /etc/hosts
				  else
					  echo "127.0.0.1       $new_hostname localhost localhost.localdomain" >> /etc/hosts
				  fi

				  if grep -q "^::1" /etc/hosts; then
					  sed -i "s/^::1 .*/::1             $new_hostname localhost localhost.localdomain ipv6-localhost ipv6-loopback/g" /etc/hosts
				  else
					  echo "::1             $new_hostname localhost localhost.localdomain ipv6-localhost ipv6-loopback" >> /etc/hosts
				  fi

				  echo "主机名已更改为: $new_hostname"
				  send_stats "主机名已更改"
				  sleep 1
			  else
				  echo "已退出，未更改主机名。"
				  break
			  fi
		  done
			  ;;

		  19)
		  root_use
		  send_stats "换系统更新源"
		  clear
		  echo "选择更新源区域"
		  echo "接入LinuxMirrors切换系统更新源"
		  echo "------------------------"
		  echo "1. 中国大陆【默认】          2. 中国大陆【教育网】          3. 海外地区"
		  echo "------------------------"
		  echo "0. 返回上一级"
		  echo "------------------------"
		  read -e -p "输入你的选择: " choice

		  case $choice in
			  1)
				  send_stats "中国大陆默认源"
				  bash <(curl -sSL https://linuxmirrors.cn/main.sh)
				  ;;
			  2)
				  send_stats "中国大陆教育源"
				  bash <(curl -sSL https://linuxmirrors.cn/main.sh) --edu
				  ;;
			  3)
				  send_stats "海外源"
				  bash <(curl -sSL https://linuxmirrors.cn/main.sh) --abroad
				  ;;
			  *)
				  echo "已取消"
				  ;;

		  esac

			  ;;

		  20)
		  send_stats "定时任务管理"
			  while true; do
				  clear
				  check_crontab_installed
				  clear
				  echo "定时任务列表"
				  crontab -l
				  echo ""
				  echo "操作"
				  echo "------------------------"
				  echo "1. 添加定时任务              2. 删除定时任务              3. 编辑定时任务"
				  echo "------------------------"
				  echo "0. 返回上一级选单"
				  echo "------------------------"
				  read -e -p "请输入你的选择: " sub_choice

				  case $sub_choice in
					  1)
						  read -e -p "请输入新任务的执行命令: " newquest
						  echo "------------------------"
						  echo "1. 每月任务                 2. 每周任务"
						  echo "3. 每天任务                 4. 每小时任务"
						  echo "------------------------"
						  read -e -p "请输入你的选择: " dingshi

						  case $dingshi in
							  1)
								  read -e -p "选择每月的几号执行任务？ (1-30): " day
								  (crontab -l ; echo "0 0 $day * * $newquest") | crontab - > /dev/null 2>&1
								  ;;
							  2)
								  read -e -p "选择周几执行任务？ (0-6，0代表星期日): " weekday
								  (crontab -l ; echo "0 0 * * $weekday $newquest") | crontab - > /dev/null 2>&1
								  ;;
							  3)
								  read -e -p "选择每天几点执行任务？（小时，0-23）: " hour
								  (crontab -l ; echo "0 $hour * * * $newquest") | crontab - > /dev/null 2>&1
								  ;;
							  4)
								  read -e -p "输入每小时的第几分钟执行任务？（分钟，0-60）: " minute
								  (crontab -l ; echo "$minute * * * * $newquest") | crontab - > /dev/null 2>&1
								  ;;
							  *)
								  break  # 跳出
								  ;;
						  esac
						  send_stats "添加定时任务"
						  ;;
					  2)
						  read -e -p "请输入需要删除任务的关键字: " kquest
						  crontab -l | grep -v "$kquest" | crontab -
						  send_stats "删除定时任务"
						  ;;
					  3)
						  crontab -e
						  send_stats "编辑定时任务"
						  ;;
					  0)
						  break  # 跳出循环，退出菜单
						  ;;

					  *)
						  break  # 跳出循环，退出菜单
						  ;;
				  esac
			  done

			  ;;

		  21)
			  root_use
			  send_stats "本地host解析"
			  while true; do
				  clear
				  echo "本机host解析列表"
				  echo "如果你在这里添加解析匹配，将不再使用动态解析了"
				  cat /etc/hosts
				  echo ""
				  echo "操作"
				  echo "------------------------"
				  echo "1. 添加新的解析              2. 删除解析地址"
				  echo "------------------------"
				  echo "0. 返回上一级选单"
				  echo "------------------------"
				  read -e -p "请输入你的选择: " host_dns

				  case $host_dns in
					  1)
						  read -e -p "请输入新的解析记录 格式: 8.8.8.8 bing.com : " addhost
						  echo "$addhost" >> /etc/hosts
						  send_stats "本地host解析新增"

						  ;;
					  2)
						  read -e -p "请输入需要删除的解析内容关键字: " delhost
						  sed -i "/$delhost/d" /etc/hosts
						  send_stats "本地host解析删除"
						  ;;
					  0)
						  break  # 跳出循环，退出菜单
						  ;;

					  *)
						  break  # 跳出循环，退出菜单
						  ;;
				  esac
			  done
			  ;;

		  22)
		  root_use
		  send_stats "ssh防御"
		  while true; do
			if docker inspect fail2ban &>/dev/null ; then
					clear
					echo "SSH防御程序已启动"
					echo "------------------------"
					echo "1. 查看SSH拦截记录"
					echo "2. 日志实时监控"
					echo "------------------------"
					echo "9. 卸载防御程序"
					echo "------------------------"
					echo "0. 退出"
					echo "------------------------"
					read -e -p "请输入你的选择: " sub_choice
					case $sub_choice in

						1)
							echo "------------------------"
							f2b_sshd
							echo "------------------------"
							break_end
							;;
						2)
							tail -f /path/to/fail2ban/config/log/fail2ban/fail2ban.log
							break
							;;
						9)
							docker rm -f fail2ban
							rm -rf /path/to/fail2ban
							echo "Fail2Ban防御程序已卸载"
							break
							;;
						*)
							echo "已取消"
							break
							;;
					esac

			elif [ -x "$(command -v fail2ban-client)" ] ; then
				clear
				echo "卸载旧版fail2ban"
				read -e -p "确定继续吗？(Y/N): " choice
				case "$choice" in
				  [Yy])
					remove fail2ban
					rm -rf /etc/fail2ban
					echo "Fail2Ban防御程序已卸载"
					break_end
					;;
				  *)
					echo "已取消"
					break
					;;
				esac

			else

			  clear
			  echo "fail2ban是一个SSH防止暴力破解工具"
			  echo "官网介绍: ${gh_proxy}https://github.com/fail2ban/fail2ban"
			  echo "------------------------------------------------"
			  echo "工作原理：研判非法IP恶意高频访问SSH端口，自动进行IP封锁"
			  echo "------------------------------------------------"
			  read -e -p "确定继续吗？(Y/N): " choice

			  case "$choice" in
				[Yy])
				  clear
				  install_docker
				  f2b_install_sshd

				  cd ~
				  f2b_status
				  echo "Fail2Ban防御程序已开启"
				  send_stats "ssh防御安装完成"
				  break_end
				  ;;
				*)
				  echo "已取消"
				  break
				  ;;
			  esac
			fi
		  done
			  ;;


		  23)
			root_use
			send_stats "限流关机功能"
			while true; do
				clear
				echo "限流关机功能"
				echo "视频介绍: https://www.bilibili.com/video/BV1mC411j7Qd?t=0.1"
				echo "------------------------------------------------"
				echo "当前流量使用情况，重启服务器流量计算会清零！"
				output_status
				echo "$output"

				# 检查是否存在 Limiting_Shut_down.sh 文件
				if [ -f ~/Limiting_Shut_down.sh ]; then
					# 获取 threshold_gb 的值
					rx_threshold_gb=$(grep -oP 'rx_threshold_gb=\K\d+' ~/Limiting_Shut_down.sh)
					tx_threshold_gb=$(grep -oP 'tx_threshold_gb=\K\d+' ~/Limiting_Shut_down.sh)
					echo -e "${gl_lv}当前设置的进站限流阈值为: ${gl_huang}${rx_threshold_gb}${gl_lv}GB${gl_bai}"
					echo -e "${gl_lv}当前设置的出站限流阈值为: ${gl_huang}${tx_threshold_gb}${gl_lv}GB${gl_bai}"
				else
					echo -e "${hui}当前未启用限流关机功能${gl_bai}"
				fi

				echo
				echo "------------------------------------------------"
				echo "系统每分钟会检测实际流量是否到达阈值，到达后会自动关闭服务器！"
				read -e -p "1. 开启限流关机功能    2. 停用限流关机功能    0. 退出  : " Limiting

				case "$Limiting" in
				  1)
					# 输入新的虚拟内存大小
					echo "如果实际服务器就100G流量，可设置阈值为95G，提前关机，以免出现流量误差或溢出."
					read -e -p "请输入进站流量阈值（单位为GB）: " rx_threshold_gb
					read -e -p "请输入出站流量阈值（单位为GB）: " tx_threshold_gb
					read -e -p "请输入流量重置日期（默认每月1日重置）: " cz_day
					cz_day=${cz_day:-1}

					cd ~
					curl -Ss -o ~/Limiting_Shut_down.sh ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/sh/main/Limiting_Shut_down1.sh
					chmod +x ~/Limiting_Shut_down.sh
					sed -i "s/110/$rx_threshold_gb/g" ~/Limiting_Shut_down.sh
					sed -i "s/120/$tx_threshold_gb/g" ~/Limiting_Shut_down.sh
					check_crontab_installed
					crontab -l | grep -v '~/Limiting_Shut_down.sh' | crontab -
					(crontab -l ; echo "* * * * * ~/Limiting_Shut_down.sh") | crontab - > /dev/null 2>&1
					crontab -l | grep -v 'reboot' | crontab -
					(crontab -l ; echo "0 1 $cz_day * * reboot") | crontab - > /dev/null 2>&1
					echo "限流关机已设置"
					send_stats "限流关机已设置"
					;;
				  2)
					check_crontab_installed
					crontab -l | grep -v '~/Limiting_Shut_down.sh' | crontab -
					crontab -l | grep -v 'reboot' | crontab -
					rm ~/Limiting_Shut_down.sh
					echo "已关闭限流关机功能"
					;;
				  *)
					break
					;;
				esac
			done
			  ;;


		  24)
			  root_use
			  send_stats "私钥登录"
			  echo "ROOT私钥登录模式"
			  echo "视频介绍: https://www.bilibili.com/video/BV1Q4421X78n?t=209.4"
			  echo "------------------------------------------------"
			  echo "将会生成密钥对，更安全的方式SSH登录"
			  read -e -p "确定继续吗？(Y/N): " choice

			  case "$choice" in
				[Yy])
				  clear
				  send_stats "私钥登录使用"
				  add_sshkey
				  ;;
				[Nn])
				  echo "已取消"
				  ;;
				*)
				  echo "无效的选择，请输入 Y 或 N。"
				  ;;
			  esac

			  ;;

		  25)
			  root_use
			  send_stats "电报预警"
			  echo "TG-bot监控预警功能"
			  echo "视频介绍: https://youtu.be/vLL-eb3Z_TY"
			  echo "------------------------------------------------"
			  echo "您需要配置tg机器人API和接收预警的用户ID，即可实现本机CPU，内存，硬盘，流量，SSH登录的实时监控预警"
			  echo "到达阈值后会向用户发预警消息"
			  echo -e "${hui}-关于流量，重启服务器将重新计算-${gl_bai}"
			  read -e -p "确定继续吗？(Y/N): " choice

			  case "$choice" in
				[Yy])
				  send_stats "电报预警启用"
				  cd ~
				  install nano tmux bc jq
				  check_crontab_installed
				  if [ -f ~/TG-check-notify.sh ]; then
					  chmod +x ~/TG-check-notify.sh
					  nano ~/TG-check-notify.sh
				  else
					  curl -sS -O ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/sh/main/TG-check-notify.sh
					  chmod +x ~/TG-check-notify.sh
					  nano ~/TG-check-notify.sh
				  fi
				  tmux kill-session -t TG-check-notify > /dev/null 2>&1
				  tmux new -d -s TG-check-notify "~/TG-check-notify.sh"
				  crontab -l | grep -v '~/TG-check-notify.sh' | crontab - > /dev/null 2>&1
				  (crontab -l ; echo "@reboot tmux new -d -s TG-check-notify '~/TG-check-notify.sh'") | crontab - > /dev/null 2>&1

				  curl -sS -O ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/sh/main/TG-SSH-check-notify.sh > /dev/null 2>&1
				  sed -i "3i$(grep '^TELEGRAM_BOT_TOKEN=' ~/TG-check-notify.sh)" TG-SSH-check-notify.sh > /dev/null 2>&1
				  sed -i "4i$(grep '^CHAT_ID=' ~/TG-check-notify.sh)" TG-SSH-check-notify.sh
				  chmod +x ~/TG-SSH-check-notify.sh

				  # 添加到 ~/.profile 文件中
				  if ! grep -q 'bash ~/TG-SSH-check-notify.sh' ~/.profile > /dev/null 2>&1; then
					  echo 'bash ~/TG-SSH-check-notify.sh' >> ~/.profile
					  if command -v dnf &>/dev/null || command -v yum &>/dev/null; then
						 echo 'source ~/.profile' >> ~/.bashrc
					  fi
				  fi

				  source ~/.profile

				  clear
				  echo "TG-bot预警系统已启动"
				  echo -e "${hui}你还可以将root目录中的TG-check-notify.sh预警文件放到其他机器上直接使用！${gl_bai}"
				  ;;
				[Nn])
				  echo "已取消"
				  ;;
				*)
				  echo "无效的选择，请输入 Y 或 N。"
				  ;;
			  esac
			  ;;

		  26)
			  root_use
			  send_stats "修复SSH高危漏洞"
			  cd ~
			  curl -sS -O ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/sh/main/upgrade_openssh9.8p1.sh
			  chmod +x ~/upgrade_openssh9.8p1.sh
			  ~/upgrade_openssh9.8p1.sh
			  rm -f ~/upgrade_openssh9.8p1.sh
			  ;;

		  27)
			  elrepo
			  ;;
		  28)
			  Kernel_optimize
			  ;;

		  29)
			  clamav
			  ;;

		  30)
			  linux_file
			  ;;

		  31)
			  linux_language
			  ;;

		  32)
			  shell_bianse
			  ;;
		  33)
			  linux_trash
			  ;;
		  41)
			clear
			send_stats "留言板"
			install sshpass
			while true; do
			  remote_ip="66.42.61.110"
			  remote_user="liaotian123"
			  remote_file="/home/liaotian123/liaotian.txt"
			  password="kejilionYYDS"  # 替换为您的密码

			  clear
			  echo "科技lion留言板"
			  echo "------------------------"
			  # 显示已有的留言内容
			  sshpass -p "${password}" ssh -o StrictHostKeyChecking=no "${remote_user}@${remote_ip}" "cat '${remote_file}'"
			  echo ""
			  echo "------------------------"

			  # 判断是否要留言
			  read -e -p "是否要留言？(y/n): " leave_message

			  if [ "$leave_message" == "y" ] || [ "$leave_message" == "Y" ]; then
				  # 输入新的留言内容
				  read -e -p "输入你的昵称: " nicheng
				  read -e -p "输入你的聊天内容: " neirong

				  # 添加新留言到远程文件
				  sshpass -p "${password}" ssh -o StrictHostKeyChecking=no "${remote_user}@${remote_ip}" "echo -e '${nicheng}: ${neirong}' >> '${remote_file}'"
				  echo "已添加留言: "
				  echo "${nicheng}: ${neirong}"
			  else
				  echo "退出留言板"
				  break
			  fi
			break_end
			done
			  ;;

		  66)

			  root_use
			  send_stats "一条龙调优"
			  echo "一条龙系统调优"
			  echo "------------------------------------------------"
			  echo "将对以下内容进行操作与优化"
			  echo "1. 更新系统到最新"
			  echo "2. 清理系统垃圾文件"
			  echo -e "3. 设置虚拟内存${gl_huang}1G${gl_bai}"
			  echo -e "4. 设置SSH端口号为${gl_huang}5522${gl_bai}"
			  echo -e "5. 开放所有端口"
			  echo -e "6. 开启${gl_huang}BBR${gl_bai}加速"
			  echo -e "7. 设置时区到${gl_huang}上海${gl_bai}"
			  echo -e "8. 自动优化DNS地址${gl_huang}海外: 1.1.1.1 8.8.8.8  国内: 223.5.5.5 ${gl_bai}"
			  echo -e "9. 安装常用工具${gl_huang}docker wget sudo tar unzip socat btop nano vim${gl_bai}"
			  echo -e "10. Linux系统内核参数优化切换到${gl_huang}均衡优化模式${gl_bai}"
			  echo "------------------------------------------------"
			  read -e -p "确定一键保养吗？(Y/N): " choice

			  case "$choice" in
				[Yy])
				  clear
				  send_stats "一条龙调优启动"
				  echo "------------------------------------------------"
				  linux_update
				  echo -e "[${gl_lv}OK${gl_bai}] 1/10. 更新系统到最新"

				  echo "------------------------------------------------"
				  linux_clean
				  echo -e "[${gl_lv}OK${gl_bai}] 2/10. 清理系统垃圾文件"

				  echo "------------------------------------------------"
				  new_swap=1024
				  add_swap
				  echo -e "[${gl_lv}OK${gl_bai}] 3/10. 设置虚拟内存${gl_huang}1G${gl_bai}"

				  echo "------------------------------------------------"
				  new_port=5522
				  new_ssh_port
				  echo -e "[${gl_lv}OK${gl_bai}] 4/10. 设置SSH端口号为${gl_huang}5522${gl_bai}"
				  echo "------------------------------------------------"
				  echo -e "[${gl_lv}OK${gl_bai}] 5/10. 开放所有端口"

				  echo "------------------------------------------------"
				  bbr_on
				  echo -e "[${gl_lv}OK${gl_bai}] 6/10. 开启${gl_huang}BBR${gl_bai}加速"

				  echo "------------------------------------------------"
				  set_timedate Asia/Shanghai
				  echo -e "[${gl_lv}OK${gl_bai}] 7/10. 设置时区到${gl_huang}上海${gl_bai}"

				  echo "------------------------------------------------"
				  country=$(curl -s ipinfo.io/country)
				  if [ "$country" = "CN" ]; then
					  dns1_ipv4="223.5.5.5"
					  dns2_ipv4="183.60.83.19"
					  dns1_ipv6="2400:3200::1"
					  dns2_ipv6="2400:da00::6666"
				  else
					  dns1_ipv4="1.1.1.1"
					  dns2_ipv4="8.8.8.8"
					  dns1_ipv6="2606:4700:4700::1111"
					  dns2_ipv6="2001:4860:4860::8888"
				  fi

				  set_dns
				  echo -e "[${gl_lv}OK${gl_bai}] 8/10. 自动优化DNS地址${gl_huang}${gl_bai}"

				  echo "------------------------------------------------"
				  install_docker
				  install wget sudo tar unzip socat btop nano vim
				  echo -e "[${gl_lv}OK${gl_bai}] 9/10. 安装常用工具${gl_huang}docker wget sudo tar unzip socat btop${gl_bai}"
				  echo "------------------------------------------------"

				  echo "------------------------------------------------"
				  optimize_balanced
				  echo -e "[${gl_lv}OK${gl_bai}] 10/10. Linux系统内核参数优化"
				  echo -e "${gl_lv}一条龙系统调优已完成${gl_bai}"

				  ;;
				[Nn])
				  echo "已取消"
				  ;;
				*)
				  echo "无效的选择，请输入 Y 或 N。"
				  ;;
			  esac

			  ;;

		  99)
			  clear
			  send_stats "重启系统"
			  server_reboot
			  ;;
		  100)

			root_use
			while true; do
			  clear
			  status_message="${gl_lv}采集已关闭（本地版本不采集）${gl_bai}"
			  echo "隐私与安全"
			  echo "脚本将收集用户使用功能的数据，优化脚本体验，制作更多好玩好用的功能"
			  echo "将收集脚本版本号，使用的时间，系统版本，CPU架构，机器所属国家和使用的功能的名称，"
			  echo "------------------------------------------------"
			  echo -e "当前状态: $status_message"
			  echo "--------------------"
			  echo "1. 开启采集"
			  echo "2. 关闭采集"
			  echo "--------------------"
			  echo "0. 返回上一级"
			  echo "--------------------"
			  read -e -p "请输入你的选择: " sub_choice
			  case $sub_choice in
				  1)
					  cd ~
					  sed -i 's/^ENABLE_STATS="false"/ENABLE_STATS="true"/' /usr/local/bin/k
					  sed -i 's/^ENABLE_STATS="false"/ENABLE_STATS="true"/' ./kejilion.sh
					  echo "已开启采集"
					  send_stats "隐私与安全已开启采集"
					  ;;
				  2)
					  cd ~
					  sed -i 's/^ENABLE_STATS="true"/ENABLE_STATS="false"/' /usr/local/bin/k
					  sed -i 's/^ENABLE_STATS="true"/ENABLE_STATS="false"/' ./kejilion.sh
					  echo "已关闭采集"
					  send_stats "隐私与安全已关闭采集"
					  ;;
				  0)
					  break
					  ;;
				  *)
					  echo "无效的选择，请重新输入。"
					  ;;
			  esac
			done
			  ;;

		  101)
			  clear
			  send_stats "卸载科技lion脚本"
			  echo "卸载科技lion脚本"
			  echo "------------------------------------------------"
			  echo "将彻底卸载kejilion脚本，不影响你其他功能"
			  read -e -p "确定继续吗？(Y/N): " choice

			  case "$choice" in
				[Yy])
				  clear
				  rm -f /usr/local/bin/k
				  rm ./kejilion.sh
				  echo "脚本已卸载，再见！"
				  break_end
				  clear
				  exit
				  ;;
				[Nn])
				  echo "已取消"
				  ;;
				*)
				  echo "无效的选择，请输入 Y 或 N。"
				  ;;
			  esac
			  ;;

		  0)
			  kejilion

			  ;;
		  *)
			  echo "无效的输入!"
			  ;;
	  esac
	  break_end

	done



}


linux_cluster() {

	clear
	send_stats "集群控制"
	while true; do
	  clear
	  echo -e "▶ 服务器集群控制"
	  echo -e "视频介绍: https://www.bilibili.com/video/BV1hH4y1j74M?t=0.1"
	  echo -e "你可以远程操控多台VPS一起执行任务（仅支持Ubuntu/Debian）"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}1.   ${gl_bai}安装集群环境"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}2.   ${gl_bai}集群控制中心 ${gl_huang}★${gl_bai}"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}7.   ${gl_bai}备份集群环境"
	  echo -e "${gl_kjlan}8.   ${gl_bai}还原集群环境"
	  echo -e "${gl_kjlan}9.   ${gl_bai}卸载集群环境"
	  echo -e "${gl_kjlan}------------------------"
	  echo -e "${gl_kjlan}0.   ${gl_bai}返回主菜单"
	  echo -e "${gl_kjlan}------------------------${gl_bai}"
	  read -e -p "请输入你的选择: " sub_choice

	  case $sub_choice in
		  1)
			clear
			send_stats "安装集群环境"
			install python3 python3-paramiko speedtest-cli lrzsz
			mkdir cluster && cd cluster
			touch servers.py

			cat > ./servers.py << EOF
servers = [

]
EOF

			  ;;
		  2)

			  while true; do
				  clear
				  send_stats "集群控制中心"
				  echo "集群服务器列表"
				  cat ~/cluster/servers.py

				  echo ""
				  echo "操作"
				  echo "------------------------"
				  echo "1. 添加服务器                2. 删除服务器             3. 编辑服务器"
				  echo "------------------------"
				  echo "11. 安装科技lion脚本         12. 更新系统              13. 清理系统"
				  echo "14. 安装docker               15. 安装BBR3              16. 设置1G虚拟内存"
				  echo "17. 设置时区到上海           18. 开放所有端口"
				  echo "------------------------"
				  echo "51. 自定义指令"
				  echo "------------------------"
				  echo "0. 返回上一级选单"
				  echo "------------------------"
				  read -e -p "请输入你的选择: " sub_choice

				  case $sub_choice in
					  1)
						  send_stats "添加集群服务器"
						  read -e -p "服务器名称: " server_name
						  read -e -p "服务器IP: " server_ip
						  read -e -p "服务器端口（22）: " server_port
						  server_port=${server_port:-22}
						  read -e -p "服务器用户名（root）: " server_username
						  server_username=${server_username:-root}
						  read -e -p "服务器用户密码: " server_password

						  sed -i "/servers = \[/a\    {\"name\": \"$server_name\", \"hostname\": \"$server_ip\", \"port\": $server_port, \"username\": \"$server_username\", \"password\": \"$server_password\", \"remote_path\": \"/home/\"}," ~/cluster/servers.py

						  ;;
					  2)
						  send_stats "删除集群服务器"
						  read -e -p "请输入需要删除的关键字: " rmserver
						  sed -i "/$rmserver/d" ~/cluster/servers.py
						  ;;
					  3)
						  send_stats "编辑集群服务器"
						  install nano
						  nano ~/cluster/servers.py
						  ;;
					  11)
						  py_task=install_kejilion.py
						  cluster_python3
						  ;;
					  12)
						  py_task=update.py
						  cluster_python3
						  ;;
					  13)
						  py_task=clean.py
						  cluster_python3
						  ;;
					  14)
						  py_task=install_docker.py
						  cluster_python3
						  ;;
					  15)
						  py_task=install_bbr3.py
						  cluster_python3
						  ;;
					  16)
						  py_task=swap1024.py
						  cluster_python3
						  ;;
					  17)
						  py_task=time_shanghai.py
						  cluster_python3
						  ;;
					  18)
						  py_task=firewall_close.py
						  cluster_python3
						  ;;
					  51)
						  send_stats "自定义执行命令"
						  read -e -p "请输入批量执行的命令: " mingling
						  py_task=custom_tasks.py
						  cd ~/cluster/
						  curl -sS -O ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/python-for-vps/main/cluster/$py_task
						  sed -i "s#Customtasks#$mingling#g" ~/cluster/$py_task
						  python3 ~/cluster/$py_task
						  ;;
					  0)
						  break  # 跳出循环，退出菜单
						  ;;
					  0)
						  break  # 跳出循环，退出菜单
						  ;;

					  *)
						  break  # 跳出循环，退出菜单
						  ;;
				  esac
			  done

			  ;;
		  7)
			clear
			send_stats "备份集群"
			echo "将下载服务器列表数据，按任意键下载！"
			read -n 1 -s -r -p ""
			sz -y ~/cluster/servers.py

			  ;;

		  8)
			clear
			send_stats "还原集群"
			echo "请上传您的servers.py，按任意键开始上传！"
			read -n 1 -s -r -p ""
			cd ~/cluster/
			rz -y
			  ;;

		  9)

			clear
			send_stats "卸载集群"
			read -e -p "请先备份环境，确定要卸载集群控制环境吗？(Y/N): " choice
			case "$choice" in
			  [Yy])
				remove python3-paramiko speedtest-cli lrzsz
				rm -rf ~/cluster/
				;;
			  [Nn])
				echo "已取消"
				;;
			  *)
				echo "无效的选择，请输入 Y 或 N。"
				;;
			esac

			  ;;

		  0)
			  kejilion
			  ;;
		  *)
			  echo "无效的输入!"
			  ;;
	  esac
	  break_end

	done



}




linux_file() {
	root_use
	send_stats "文件管理器"
	while true; do
		clear
		echo "文件管理器"
		echo "------------------------"
		echo "当前路径"
		pwd
		echo "------------------------"
		ls --color=auto -x
		echo "------------------------"
		echo "1.  进入目录           2.  创建目录             3.  修改目录权限         4.  重命名目录"
		echo "5.  删除目录           6.  返回上一级目录"
		echo "------------------------"
		echo "11. 创建文件           12. 编辑文件             13. 修改文件权限         14. 重命名文件"
		echo "15. 删除文件"
		echo "------------------------"
		echo "21. 压缩文件目录       22. 解压文件目录         23. 移动文件目录         24. 复制文件目录"
		echo "25. 传文件至其他服务器"
		echo "------------------------"
		echo "0.  返回上一级"
		echo "------------------------"
		read -e -p "请输入你的选择: " Limiting

		case "$Limiting" in
			1)  # 进入目录
				read -e -p "请输入目录名: " dirname
				cd "$dirname" 2>/dev/null || echo "无法进入目录"
				send_stats "进入目录"
				;;
			2)  # 创建目录
				read -e -p "请输入要创建的目录名: " dirname
				mkdir -p "$dirname" && echo "目录已创建" || echo "创建失败"
				send_stats "创建目录"
				;;
			3)  # 修改目录权限
				read -e -p "请输入目录名: " dirname
				read -e -p "请输入权限 (如 755): " perm
				chmod "$perm" "$dirname" && echo "权限已修改" || echo "修改失败"
				send_stats "修改目录权限"
				;;
			4)  # 重命名目录
				read -e -p "请输入当前目录名: " current_name
				read -e -p "请输入新目录名: " new_name
				mv "$current_name" "$new_name" && echo "目录已重命名" || echo "重命名失败"
				send_stats "重命名目录"
				;;
			5)  # 删除目录
				read -e -p "请输入要删除的目录名: " dirname
				rm -rf "$dirname" && echo "目录已删除" || echo "删除失败"
				send_stats "删除目录"
				;;
			6)  # 返回上一级目录
				cd ..
				send_stats "返回上一级目录"
				;;
			11) # 创建文件
				read -e -p "请输入要创建的文件名: " filename
				touch "$filename" && echo "文件已创建" || echo "创建失败"
				send_stats "创建文件"
				;;
			12) # 编辑文件
				read -e -p "请输入要编辑的文件名: " filename
				install nano
				nano "$filename"
				send_stats "编辑文件"
				;;
			13) # 修改文件权限
				read -e -p "请输入文件名: " filename
				read -e -p "请输入权限 (如 755): " perm
				chmod "$perm" "$filename" && echo "权限已修改" || echo "修改失败"
				send_stats "修改文件权限"
				;;
			14) # 重命名文件
				read -e -p "请输入当前文件名: " current_name
				read -e -p "请输入新文件名: " new_name
				mv "$current_name" "$new_name" && echo "文件已重命名" || echo "重命名失败"
				send_stats "重命名文件"
				;;
			15) # 删除文件
				read -e -p "请输入要删除的文件名: " filename
				rm -f "$filename" && echo "文件已删除" || echo "删除失败"
				send_stats "删除文件"
				;;
			21) # 压缩文件/目录
				read -e -p "请输入要压缩的文件/目录名: " name
				install tar
				tar -czvf "$name.tar.gz" "$name" && echo "已压缩为 $name.tar.gz" || echo "压缩失败"
				send_stats "压缩文件/目录"
				;;
			22) # 解压文件/目录
				read -e -p "请输入要解压的文件名 (.tar.gz): " filename
				install tar
				tar -xzvf "$filename" && echo "已解压 $filename" || echo "解压失败"
				send_stats "解压文件/目录"
				;;

			23) # 移动文件或目录
				read -e -p "请输入要移动的文件或目录路径: " src_path
				if [ ! -e "$src_path" ]; then
					echo "错误: 文件或目录不存在。"
					send_stats "移动文件或目录失败: 文件或目录不存在"
					continue
				fi

				read -e -p "请输入目标路径 (包括新文件名或目录名): " dest_path
				if [ -z "$dest_path" ]; then
					echo "错误: 请输入目标路径。"
					send_stats "移动文件或目录失败: 目标路径未指定"
					continue
				fi

				mv "$src_path" "$dest_path" && echo "文件或目录已移动到 $dest_path" || echo "移动文件或目录失败"
				send_stats "移动文件或目录"
				;;


		   24) # 复制文件目录
				read -e -p "请输入要复制的文件或目录路径: " src_path
				if [ ! -e "$src_path" ]; then
					echo "错误: 文件或目录不存在。"
					send_stats "复制文件或目录失败: 文件或目录不存在"
					continue
				fi

				read -e -p "请输入目标路径 (包括新文件名或目录名): " dest_path
				if [ -z "$dest_path" ]; then
					echo "错误: 请输入目标路径。"
					send_stats "复制文件或目录失败: 目标路径未指定"
					continue
				fi

				# 使用 -r 选项以递归方式复制目录
				cp -r "$src_path" "$dest_path" && echo "文件或目录已复制到 $dest_path" || echo "复制文件或目录失败"
				send_stats "复制文件或目录"
				;;


			 25) # 传送文件至远端服务器
				read -e -p "请输入要传送的文件路径: " file_to_transfer
				if [ ! -f "$file_to_transfer" ]; then
					echo "错误: 文件不存在。"
					send_stats "传送文件失败: 文件不存在"
					continue
				fi

				read -e -p "请输入远端服务器IP: " remote_ip
				if [ -z "$remote_ip" ]; then
					echo "错误: 请输入远端服务器IP。"
					send_stats "传送文件失败: 未输入远端服务器IP"
					continue
				fi

				read -e -p "请输入远端服务器用户名 (默认root): " remote_user
				remote_user=${remote_user:-root}

				read -e -p "请输入远端服务器密码: " -s remote_password
				echo
				if [ -z "$remote_password" ]; then
					echo "错误: 请输入远端服务器密码。"
					send_stats "传送文件失败: 未输入远端服务器密码"
					continue
				fi

				read -e -p "请输入登录端口 (默认22): " remote_port
				remote_port=${remote_port:-22}

				# 清除已知主机的旧条目
				ssh-keygen -f "/root/.ssh/known_hosts" -R "$remote_ip"
				sleep 2  # 等待时间

				# 使用scp传输文件
				scp -P "$remote_port" -o StrictHostKeyChecking=no "$file_to_transfer" "$remote_user@$remote_ip:/home/" <<EOF
$remote_password
EOF

				if [ $? -eq 0 ]; then
					echo "文件已传送至远程服务器home目录。"
					send_stats "文件传送成功"
				else
					echo "文件传送失败。"
					send_stats "文件传送失败"
				fi

				break_end
				;;



			0)  # 返回上一级
				send_stats "返回上一级菜单"
				break
				;;
			*)  # 处理无效输入
				echo "无效的选择，请重新输入"
				send_stats "无效选择"
				;;
		esac
	done
}


kejilion_update() {

	send_stats "脚本更新"
	cd ~
	clear
	echo "更新日志"
	echo "------------------------"
	echo "全部日志: ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/sh/main/kejilion_sh_log.txt"
	echo "------------------------"

	curl -s ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/sh/main/kejilion_sh_log.txt | tail -n 35
	sh_v_new=$(curl -s ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/sh/main/kejilion.sh | grep -o 'sh_v="[0-9.]*"' | cut -d '"' -f 2)

	if [ "$sh_v" = "$sh_v_new" ]; then
		echo -e "${gl_lv}你已经是最新版本！${gl_huang}v$sh_v${gl_bai}"
		send_stats "脚本已经最新了，无需更新"
	else
		echo "发现新版本！"
		echo -e "当前版本 v$sh_v        最新版本 ${gl_huang}v$sh_v_new${gl_bai}"
		echo "------------------------"
		read -e -p "确定更新脚本吗？(Y/N): " choice
		case "$choice" in
			[Yy])
				clear
				country=$(curl -s ipinfo.io/country)
				if [ "$country" = "CN" ]; then
					curl -sS -O ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/sh/main/cn/kejilion.sh && chmod +x kejilion.sh
				else
					curl -sS -O ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/sh/main/kejilion.sh && chmod +x kejilion.sh
				fi
				if declare -F yinsiyuanquan2 >/dev/null 2>&1; then
					yinsiyuanquan2
				fi
				cp -f ./kejilion.sh /usr/local/bin/k > /dev/null 2>&1
				echo -e "${gl_lv}脚本已更新到最新版本！${gl_huang}v$sh_v_new${gl_bai}"
				send_stats "脚本已经最新$sh_v_new"
				break_end
				./kejilion.sh
				exit
				;;
			[Nn])
				echo "已取消"
				;;
			*)
				;;
		esac
	fi
}


kejilion_Affiliates() {

clear
send_stats "广告专栏"
echo "广告专栏"
echo "------------------------"
echo "将为用户提供更简单优雅的推广与购买体验！"
echo ""
echo -e "服务器优惠"
echo "------------------------"
echo -e "${gl_lan}RackNerd 10.18刀每年 美国 1核心 768M内存 15G硬盘 1T流量每月${gl_bai}"
echo -e "${gl_bai}网址: https://my.racknerd.com/aff.php?aff=5501&pid=792${gl_bai}"
echo "------------------------"
echo -e "${gl_lv}Cloudcone 10刀每年 美国 1核心 768M内存 5G硬盘 3T流量每月${gl_bai}"
echo -e "${gl_bai}网址: https://app.cloudcone.com.cn/vps/261/create?ref=8355&token=cloudcone.cc-24-vps-2${gl_bai}"
echo "------------------------"
echo -e "${gl_huang}搬瓦工 49刀每季 美国CN2GIA 日本软银 2核心 1G内存 20G硬盘 1T流量每月${gl_bai}"
echo -e "${gl_bai}网址: https://bandwagonhost.com/aff.php?aff=69004&pid=87${gl_bai}"
echo "------------------------"
echo -e "${gl_lan}DMIT 28刀每季 美国CN2GIA 1核心 2G内存 20G硬盘 800G流量每月${gl_bai}"
echo -e "${gl_bai}网址: https://www.dmit.io/aff.php?aff=4966&pid=100${gl_bai}"
echo "------------------------"
echo -e "${gl_zi}V.PS 6.9刀每月 东京软银 2核心 1G内存 20G硬盘 1T流量每月${gl_bai}"
echo -e "${gl_bai}网址: https://vps.hosting/cart/tokyo-cloud-kvm-vps/?id=148&?affid=1355&?affid=1355${gl_bai}"
echo "------------------------"
echo -e "${gl_kjlan}VPS更多热门优惠${gl_bai}"
echo -e "${gl_bai}网址: https://kejilion.pro/topvps/${gl_bai}"
echo "------------------------"
echo ""
echo -e "域名优惠"
echo "------------------------"
echo -e "${gl_lan}GNAME 8.8刀首年COM域名 6.68刀首年CC域名${gl_bai}"
echo -e "${gl_bai}网址: https://www.gname.com/register?tt=86836&ttcode=KEJILION86836&ttbj=sh${gl_bai}"
echo "------------------------"
echo ""
echo -e "科技lion周边"
echo "------------------------"
echo -e "${gl_kjlan}B站:   ${gl_bai}https://b23.tv/2mqnQyh              ${gl_kjlan}油管:     ${gl_bai}https://www.youtube.com/@kejilion${gl_bai}"
echo -e "${gl_kjlan}官网:  ${gl_bai}https://kejilion.pro/               ${gl_kjlan}导航:     ${gl_bai}https://dh.kejilion.pro/${gl_bai}"
echo -e "${gl_kjlan}博客:  ${gl_bai}https://blog.kejilion.pro/          ${gl_kjlan}软件中心: ${gl_bai}https://app.kejilion.pro/${gl_bai}"
echo "------------------------"
echo ""
}


kejilion_sh() {
while true; do
clear
echo -e "${gl_kjlan}_  _ ____  _ _ _    _ ____ _  _ "
echo "|_/  |___  | | |    | |  | |\ | "
echo "| \_ |___ _| | |___ | |__| | \| "
echo "                                "
echo -e "脚本工具箱 v$sh_v 只为更简单的Linux的使用！"
echo -e "适配Ubuntu/Debian/CentOS/Alpine/Kali/Arch/RedHat/Fedora/Alma/Rocky系统"
echo -e "-输入${gl_huang}k${gl_kjlan}可快速启动此脚本-${gl_bai}"
show_kejilion_update_status
echo -e "${gl_kjlan}------------------------${gl_bai}"
echo -e "${gl_kjlan}1.   ${gl_bai}系统信息查询"
echo -e "${gl_kjlan}2.   ${gl_bai}系统更新"
echo -e "${gl_kjlan}3.   ${gl_bai}系统清理"
echo -e "${gl_kjlan}4.   ${gl_bai}常用工具 ▶"
echo -e "${gl_kjlan}5.   ${gl_bai}BBR管理 ▶"
echo -e "${gl_kjlan}6.   ${gl_bai}Docker管理 ▶ "
echo -e "${gl_kjlan}7.   ${gl_bai}WARP管理 ▶ "
echo -e "${gl_kjlan}8.   ${gl_bai}测试脚本合集 ▶ "
echo -e "${gl_kjlan}9.   ${gl_bai}甲骨文云脚本合集 ▶ "
echo -e "${gl_huang}10.  ${gl_bai}LDNMP建站 ▶ "
echo -e "${gl_kjlan}11.  ${gl_bai}面板工具 ▶ "
echo -e "${gl_kjlan}12.  ${gl_bai}我的工作区 ▶ "
echo -e "${gl_kjlan}13.  ${gl_bai}系统工具 ▶ "
echo -e "${gl_kjlan}14.  ${gl_bai}服务器集群控制 ▶ "
echo -e "${gl_kjlan}15.  ${gl_bai}广告专栏"
echo -e "${gl_kjlan}------------------------${gl_bai}"
echo -e "${gl_kjlan}p.   ${gl_bai}幻兽帕鲁开服脚本 ▶"
echo -e "${gl_kjlan}------------------------${gl_bai}"
echo -e "${gl_kjlan}00.  ${gl_bai}脚本更新"
echo -e "${gl_kjlan}------------------------${gl_bai}"
echo -e "${gl_kjlan}0.   ${gl_bai}退出脚本"
echo -e "${gl_kjlan}------------------------${gl_bai}"
read -e -p "请输入你的选择: " choice

case $choice in
  1) linux_ps ;;
  2) clear ; send_stats "系统更新" ; linux_update ;;
  3) clear ; send_stats "系统清理" ; linux_clean ;;
  4) linux_tools ;;
  5) linux_bbr ;;
  6) linux_docker ;;
  7) clear ; send_stats "warp管理" ; install wget
	wget -N https://gitlab.com/fscarmen/warp/-/raw/main/menu.sh ; bash menu.sh [option] [lisence/url/token]
	;;
  8) linux_test ;;
  9) linux_Oracle ;;
  10) linux_ldnmp check-renewal ;;
  11) linux_panel ;;
  12) linux_work ;;
  13) linux_Settings ;;
  14) linux_cluster ;;
  15) kejilion_Affiliates ;;
  p) send_stats "幻兽帕鲁开服脚本" ; cd ~
	 curl -sS -O ${gh_proxy}https://raw.githubusercontent.com/zaixiangjian/sh/main/palworld.sh ; chmod +x palworld.sh ; ./palworld.sh
	 exit
	 ;;
  00) kejilion_update ;;
  0) clear ; exit ;;
  *) echo "无效的输入!" ;;
esac
	break_end
done
}


k_info() {
send_stats "k命令参考用例"
echo "无效参数"
echo "-------------------"
echo "视频介绍: https://www.bilibili.com/video/BV1ib421E7it?t=0.1"
echo "以下是k命令参考用例："
echo "启动脚本            k"
echo "安装软件包          k install nano wget | k add nano wget | k 安装 nano wget"
echo "卸载软件包          k remove nano wget | k del nano wget | k uninstall nano wget | k 卸载 nano wget"
echo "更新系统            k update | k 更新"
echo "清理系统垃圾        k clean | k 清理"
echo "打开重装系统面板    k dd | k 重装"
echo "打开bbr3控制面板    k bbr3 | k bbrv3"
echo "打开内核调优面膜    k nhyh | k 内核优化"
echo "打开系统回收站      k trash | k hsz | k 回收站"
echo "软件启动            k start sshd | k 启动 sshd "
echo "软件停止            k stop sshd | k 停止 sshd "
echo "软件重启            k restart sshd | k 重启 sshd "
echo "软件状态查看        k status sshd | k 状态 sshd "
echo "软件开机启动        k enable docker | k autostart docke | k 开机启动 docker "
echo "域名证书申请        k ssl"
echo "域名证书到期查询    k ssl ps"
echo "docker环境安装      k docker install |k docker 安装"
echo "docker容器管理      k docker ps |k docker 容器"
echo "docker镜像管理      k docker img |k docker 镜像"
echo "LDNMP缓存清理       k web cache"

}







if [ "$#" -eq 0 ]; then
	# 如果没有参数，运行交互式逻辑
	kejilion_sh
else
	# 如果有参数，执行相应函数
	case $1 in
		install|add|安装)
			shift
			send_stats "安装软件"
			install "$@"
			;;
		remove|del|uninstall|卸载)
			shift
			send_stats "卸载软件"
			remove "$@"
			;;
		update|更新)
			linux_update
			;;
		clean|清理)
			linux_clean
			;;
		dd|重装)
			dd_xitong
			;;
		bbr3|bbrv3)
			bbrv3
			;;
		nhyh|内核优化)
			Kernel_optimize
			;;
		trash|hsz|回收站)
			linux_trash
			;;
		status|状态)
			shift
			send_stats "软件状态查看"
			status "$@"
			;;
		start|启动)
			shift
			send_stats "软件启动"
			start "$@"
			;;
		stop|停止)
			shift
			send_stats "软件暂停"
			stop "$@"
			;;
		restart|重启)
			shift
			send_stats "软件重启"
			restart "$@"
			;;

		enable|autostart|开机启动)
			shift
			send_stats "软件开机自启"
			enable "$@"
			;;

		ssl)
		   shift
			if [ "$1" = "ps" ]; then
				send_stats "查看证书状态"
				ssl_ps
			elif [ -z "$1" ]; then
				add_ssl
				send_stats "快速申请证书"
			else
				k_info
			fi
			;;

		docker)
			shift
			case $1 in
				install|安装)
					send_stats "快捷安装docker"
					install_docker
					;;
				ps|容器)
					send_stats "快捷容器管理"
					docker_ps
					;;
				img|镜像)
					send_stats "快捷镜像管理"
					docker_image
					;;
				*)
					k_info
					;;
			esac
			;;

		web)
			shift
			case $1 in
				cache) web_cache ;;
				*) k_info ;;
			esac
			;;
		*)
			k_info
			;;
	esac
fi

