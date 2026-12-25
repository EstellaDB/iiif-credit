#!/usr/bin/env bash
# Linux x86_64 only. Use a fresh, absolute MOON_TOOLCHAIN_ROOT.
set -euo pipefail
test "$(uname -s):$(uname -m)" = "Linux:x86_64"
root="${MOON_TOOLCHAIN_ROOT:?Set an isolated toolchain directory}"
[[ "$root" = /* ]] || { echo "Use an absolute path" >&2; exit 1; }
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
cd "$scratch"
version='1.0.0-rc3%2B59b6157b9'
base=https://cli.moonbitlang.com
curl -fsSL --retry 2 --max-time 180 "$base/binaries/$version/moonbit-linux-x86_64.tar.gz" -o moon.tar.gz
curl -fsSL --retry 2 --max-time 180 "$base/cores/core-$version.tar.gz" -o core.tar.gz
printf '%s\n' '578dae6dfa7abb5d2a3e7c5072457daeacfeb0ae025623a987a576d43cc10e74  moon.tar.gz' '29b5deb23d0deee17dfac59f71a68e74df41d5c6fc3a94a8029a50404c88c5e8  core.tar.gz' | sha256sum -c -
mkdir -m 700 "$root"
tar xf moon.tar.gz -C "$root"
tar xf core.tar.gz -C "$root/lib"
chmod +x "$root/bin/"* "$root/bin/internal/tcc"
export MOON_HOME="$root" PATH="$root/bin:$PATH"
moon version --all
moon -C "$root/lib/core" bundle --warn-list -a --all
