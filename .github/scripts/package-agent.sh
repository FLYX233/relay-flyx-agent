#!/usr/bin/env bash
set -euo pipefail

version=$1
if [[ ! "$version" =~ ^[0-9]+(\.[0-9]+){2}(-[0-9A-Za-z][0-9A-Za-z.-]*)?$ ]]; then
  echo "Expected a version such as 3.13.1 or 3.13.1-rc.1." >&2
  exit 1
fi

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
output="$root/dist"
mkdir -p "$output"

cd "$root/go-gost"
for arch in amd64 arm64; do
  CGO_ENABLED=0 GOOS=linux GOARCH="$arch" go build -trimpath \
    -ldflags "-s -w -X main.version=$version" -o "$output/gost-$arch" .
  upx --best --lzma "$output/gost-$arch"
done

cd "$output"
for arch in amd64 arm64; do
  sha256sum "gost-$arch" > "gost-$arch.sha256"
done
sed -E "s|^PINNED_VERSION=\"\"|PINNED_VERSION=\"$version\"|" "$root/install.sh" > install.sh
grep -Fx "PINNED_VERSION=\"$version\"" install.sh
bash -n install.sh
