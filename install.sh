#!/usr/bin/env bash
set -euo pipefail
umask 077

readonly repo=FLYX233/relay-flyx-agent
PINNED_VERSION=""
version=${VERSION:-$PINNED_VERSION}
address=""
secret=""
destination=""
assets=""
start="auto"
mirror=${FLYX_INSTALL_MIRROR:-${PROXY_URL:-}}
[[ ${PROXY_ENABLED:-} != false ]] || mirror=direct

fail() {
  printf '%s\n' "$*" >&2
  exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -a|-s|--directory|--assets|--mirror)
      [[ $# -ge 2 && -n "$2" ]] || fail "缺少 $1 的值"
      case "$1" in
        -a) address=$2 ;;
        -s) secret=$2 ;;
        --directory) destination=$2 ;;
        --assets) assets=$2 ;;
        --mirror) mirror=$2 ;;
      esac
      shift 2
      ;;
    --no-start) start=no; shift ;;
    --service) start=yes; shift ;;
    --help|-h)
      printf '%s\n' '用法: install.sh [-a 面板地址] [-s 节点密钥] [--mirror HTTPS镜像或direct] [--no-start] [--directory 目录] [--assets 离线文件目录]'
      exit 0
      ;;
    *) fail "未知参数 $1" ;;
  esac
done

if [[ "$start" == auto ]]; then
  if [[ -z "$destination" ]]; then start=yes; else start=no; fi
fi

service_manager=""
if [[ "$start" == yes ]]; then
  etc_root=${FLYX_AGENT_ETC_ROOT:-/etc}
  [[ "$etc_root" != /etc || $EUID -eq 0 ]] || fail "请使用 root 账号安装系统服务。"
  destination=${destination:-"$etc_root/flyx-agent"}
  parent=$(cd -- "$(dirname -- "$destination")" && pwd -P) ||
    fail "请先创建安装目录的上级目录。"
  destination="${parent%/}/$(basename -- "$destination")"
  [[ "$destination" =~ ^/[a-zA-Z0-9_./-]+$ ]] || fail "服务安装目录不能包含空格或特殊字符。"
  if command -v rc-service >/dev/null && command -v rc-update >/dev/null && [[ -f "$etc_root/alpine-release" ]]; then
    service_manager=openrc
    service_file="$etc_root/init.d/flyx-agent"
  elif command -v systemctl >/dev/null && [[ -d /run/systemd/system || "$etc_root" != /etc ]]; then
    service_manager=systemd
    service_file="$etc_root/systemd/system/flyx-agent.service"
  else
    fail "此系统需要 systemd 或 OpenRC 才能自动启动 Agent，也可以使用 Docker 安装。"
  fi
  [[ ! -e "$service_file" && ! -L "$service_file" ]] || fail "flyx-agent 服务已经存在，请从面板升级现有节点。"
fi
destination=${destination:-./relay-flyx-agent}

[[ $(uname -s) == Linux ]] || fail "Agent 需要 Linux"
case "$(uname -m)" in
  x86_64) arch=amd64 ;;
  aarch64|arm64) arch=arm64 ;;
  *) fail "该架构暂未提供发布包" ;;
esac
[[ "$version" =~ ^[0-9]+(\.[0-9]+){2}(-[0-9A-Za-z][0-9A-Za-z.-]*)?$ ]] ||
  fail "请从 Agent Release 下载对应版本的安装脚本，或设置 VERSION。"
[[ -n "$address" ]] || read -r -p "面板地址: " address
if [[ -z "$secret" ]]; then
  read -r -s -p "节点密钥: " secret
  printf '\n'
fi
[[ -n "$address" && -n "$secret" && "$address$secret" != *[[:cntrl:]]* ]] ||
  fail "请输入有效的面板地址和节点密钥。"
[[ ! -e "$destination" && ! -L "$destination" ]] || fail "目标目录已存在，请选择新的安装目录。"

asset="gost-$arch"
parent=$(dirname -- "$destination")
staging=$(mktemp -d "$parent/.relay-flyx-agent.XXXXXX")
cleanup() {
  rm -f -- "$staging/$asset" "$staging/$asset.sha256" "$staging/flyx-agent" \
    "$staging/config.json" "$staging/gost.json"
  rmdir -- "$staging" 2>/dev/null || true
}
trap cleanup EXIT

if [[ -n "$assets" ]]; then
  cp -- "$assets/$asset" "$assets/$asset.sha256" "$staging/"
else
  release="https://github.com/$repo/releases/download/$version"
  mirror=${mirror:-https://gcode.hostcentral.cc}
  if [[ "$mirror" != direct ]]; then
    [[ "$mirror" == *://* ]] || mirror="https://$mirror"
    [[ "$mirror" =~ ^https://[^/?#@[:space:]]+(/[^?#[:space:]]*)?$ ]] || fail "镜像源须为 HTTPS 地址，或填写 direct。"
    mirror=${mirror%/}
  fi
  for file in "$asset" "$asset.sha256"; do
    url="$release/$file"
    if [[ "$mirror" != direct ]] && curl -q --proto '=https' --proto-redir '=https' -fsSL --connect-timeout 10 \
        "$mirror/$url" -o "$staging/$file"; then
      continue
    fi
    curl -q --proto '=https' --proto-redir '=https' -fsSL --connect-timeout 10 --retry 2 \
      "$url" -o "$staging/$file"
  done
fi

read -r expected filename extra < "$staging/$asset.sha256" || fail "无法读取发布校验文件。"
[[ "$expected" =~ ^[[:xdigit:]]{64}$ && "$filename" == "$asset" && -z "$extra" ]] ||
  fail "发布校验文件格式不正确。"
actual=$(sha256sum -- "$staging/$asset")
[[ "${actual%% *}" == "${expected,,}" ]] || fail "Agent 校验失败。"

json_string() {
  local value=${1//\\/\\\\}
  printf '"%s"' "${value//\"/\\\"}"
}
mv -- "$staging/$asset" "$staging/flyx-agent"
chmod 700 -- "$staging/flyx-agent"
printf '{"addr":%s,"secret":%s}\n' "$(json_string "$address")" "$(json_string "$secret")" > "$staging/config.json"
printf '{}\n' > "$staging/gost.json"
rm -f -- "$staging/$asset.sha256"
mv -nT -- "$staging" "$destination"
[[ ! -e "$staging" ]] || fail "目标目录已存在，请选择新的安装目录。"
trap - EXIT
printf 'Agent %s 已校验并安装到 %s。\n' "$version" "$destination"
case "$service_manager" in
  systemd)
    mkdir -p -- "$(dirname -- "$service_file")"
    (set -C; cat > "$service_file") <<EOF
[Unit]
Description=Relay-FLYX Agent
After=network-online.target
Wants=network-online.target

[Service]
Type=exec
WorkingDirectory=$destination
ExecStart=$destination/flyx-agent -C $destination/gost.json
Restart=on-failure
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF
    chmod 644 -- "$service_file"
    systemctl daemon-reload && systemctl enable --now flyx-agent ||
      fail "Agent 已安装，服务启动失败。修复后运行 systemctl enable --now flyx-agent。"
    ;;
  openrc)
    mkdir -p -- "$(dirname -- "$service_file")"
    (set -C; cat > "$service_file") <<EOF
#!/sbin/openrc-run
description="Relay-FLYX Agent"
command="$destination/flyx-agent"
command_args="-C $destination/gost.json"
directory="$destination"
supervisor="supervise-daemon"
respawn_delay=3
output_log="/var/log/flyx-agent.log"
error_log="/var/log/flyx-agent.log"

depend() {
  need net
}
EOF
    chmod 755 -- "$service_file"
    rc-update add flyx-agent default && rc-service flyx-agent start ||
      fail "Agent 已安装，服务启动失败。修复后运行 rc-service flyx-agent start。"
    ;;
  *)
    printf '进入该目录后执行 ./flyx-agent -C ./gost.json 在前台启动。\n'
    exit 0
    ;;
esac
printf 'flyx-agent 已启动并设置开机启动。\n'
