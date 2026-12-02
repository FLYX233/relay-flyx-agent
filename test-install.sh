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
printf 'altered\n' > "$dir/$asset"
if VERSION=3.13.1 bash ./install.sh -a panel.example.invalid -s test \
  --assets "$dir" --directory "$dir/unverified"; then
  exit 1
fi
test ! -e "$dir/unverified"
echo "Agent installer checks passed"
