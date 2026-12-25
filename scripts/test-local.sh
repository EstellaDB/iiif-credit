#!/usr/bin/env bash
# Run from the module root with MoonBit and Node on PATH.
set -euo pipefail
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT
moon version --all
moon fmt --check
cp pkg.generated.mbti "$out/api"
for target in native js wasm; do
  moon check --deny-warn --target "$target"
  moon build --target "$target"
  moon test --deny-warn --target "$target"
  moon run --target "$target" cmd/main > "$out/selected-$target.json"
  cmp selected-credit.json "$out/selected-$target.json"
done
moon info -p EstellaDB/iiif-credit --target native,js,wasm
cmp pkg.generated.mbti "$out/api"
python3 scripts/test-cli.py
moon coverage analyze -- -f full_summary
if [[ "${CHECK_PACKAGE:-0}" == 1 ]]; then
  moon package --list
  python3 -m zipfile -t _build/publish/EstellaDB-iiif-credit-0.3.1.zip
fi
