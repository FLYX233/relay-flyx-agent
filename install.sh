#!/usr/bin/env bash
set -euo pipefail
umask 077

readonly repo=FLYX233/relay-flyx-agent
PINNED_VERSION=""
version=${VERSION:-$PINNED_VERSION}
address=""
secret=""
destination="./relay-flyx-agent"
assets=""

fail() {
  printf '%s\n' "$*" >&2
  exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -a|-s|--directory|--assets)
      [[ $# -ge 2 && -n "$2" ]] || fail "缺少 $1 的值"
      case "$1" in
        -a) address=$2 ;;
        -s) secret=$2 ;;
        --directory) destination=$2 ;;
        --assets) assets=$2 ;;
      esac
      shift 2
      ;;
    *) fail "未知参数 $1" ;;
  esac
done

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
  for file in "$asset" "$asset.sha256"; do
    curl --proto '=https' --proto-redir '=https' -fsSL --retry 2 \
      "$release/$file" -o "$staging/$file"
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
printf '进入该目录后执行 ./flyx-agent -C ./gost.json 在前台启动。\n'
