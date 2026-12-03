#!/usr/bin/env bash
set -euo pipefail

dir=$(mktemp -d)
trap 'rm -rf -- "$dir"' EXIT
case "$(uname -m)" in
  x86_64) arch=amd64 ;;
  aarch64|arm64) arch=arm64 ;;
esac
asset="gost-$arch"
printf '#!/bin/sh\necho test-agent\n' > "$dir/$asset"
(cd "$dir" && sha256sum "$asset" > "$asset.sha256")

VERSION=3.13.1 bash ./install.sh -a 'https://panel.example.invalid' -s 'test"secret' \
  --assets "$dir" --directory "$dir/install"
test "$("$dir/install/flyx-agent")" = test-agent
test "$(stat -c %a "$dir/install/config.json")" = 600
grep -Fx '{"addr":"https://panel.example.invalid","secret":"test\"secret"}' "$dir/install/config.json"
test "$(stat -c %a "$dir/install/gost.json")" = 600
grep -Fx '{}' "$dir/install/gost.json"
printf '{"services":[]}\n' > "$dir/install/gost.json"
if VERSION=3.13.1 bash ./install.sh -a panel.example.invalid -s another \
  --assets "$dir" --directory "$dir/install"; then
  exit 1
fi
grep -Fx '{"services":[]}' "$dir/install/gost.json"
grep -Fx '{"addr":"https://panel.example.invalid","secret":"test\"secret"}' "$dir/install/config.json"
mkdir -p "$dir/bin" "$dir/etc"
cat > "$dir/bin/systemctl" <<'SH'
#!/bin/sh
printf '%s\n' "$*" >> "$INSTALLER_TEST_LOG"
SH
cat > "$dir/bin/curl" <<'SH'
#!/bin/sh
while [ "$1" != -o ]; do
  url=$1
  shift
done
printf '%s\n' "$url" >> "$INSTALLER_TEST_LOG"
cp -- "$INSTALLER_TEST_ASSETS/${url##*/}" "$2"
SH
chmod +x "$dir/bin/systemctl" "$dir/bin/curl"
env PATH="$dir/bin:$PATH" FLYX_AGENT_ETC_ROOT="$dir/etc"   INSTALLER_TEST_LOG="$dir/calls" INSTALLER_TEST_ASSETS="$dir" VERSION=3.13.3   bash ./install.sh -a panel.example.invalid -s native --mirror https://mirror.example
grep -Fx 'daemon-reload' "$dir/calls"
grep -Fx 'enable --now flyx-agent' "$dir/calls"
grep -Fx "WorkingDirectory=$dir/etc/flyx-agent" "$dir/etc/systemd/system/flyx-agent.service"
grep -Fx "ExecStart=$dir/etc/flyx-agent/flyx-agent -C $dir/etc/flyx-agent/gost.json" "$dir/etc/systemd/system/flyx-agent.service"
grep -Fx "https://mirror.example/https://github.com/FLYX233/relay-flyx-agent/releases/download/3.13.3/$asset" "$dir/calls"
grep -Fx "https://mirror.example/https://github.com/FLYX233/relay-flyx-agent/releases/download/3.13.3/$asset.sha256" "$dir/calls"

mkdir -p "$dir/alpine"
touch "$dir/alpine/alpine-release"
cp -- "$dir/bin/systemctl" "$dir/bin/rc-service"
cp -- "$dir/bin/systemctl" "$dir/bin/rc-update"
env PATH="$dir/bin:$PATH" FLYX_AGENT_ETC_ROOT="$dir/alpine" INSTALLER_TEST_LOG="$dir/calls" VERSION=3.13.3   bash ./install.sh -a panel.example.invalid -s alpine --assets "$dir"
grep -Fx 'add flyx-agent default' "$dir/calls"
grep -Fx 'flyx-agent start' "$dir/calls"
grep -Fx 'supervisor="supervise-daemon"' "$dir/alpine/init.d/flyx-agent"

printf 'altered\n' > "$dir/$asset"
if VERSION=3.13.1 bash ./install.sh -a panel.example.invalid -s test \
  --assets "$dir" --directory "$dir/unverified"; then
  exit 1
fi
test ! -e "$dir/unverified"
echo "Agent installer checks passed"
