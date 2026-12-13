#!/usr/bin/env bash
set -euo pipefail
mkdir -p _build/tmp
scratch=$(mktemp -d "$PWD/_build/tmp/edge.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
cp -R src scripts platforms moon.mod moon.work README.mbt.md "$scratch/"
ln -s "$PWD/.deps" "$scratch/.deps"
cp docs/embedded-canvas/evidence/cycle-4/accept4-edge.mbt.txt "$scratch/src/app/edge_wbtest.mbt"
cd "$scratch"
for target in native js wasm-gc; do
    echo "$target"
    moon test --target "$target" ./src/app/edge_wbtest.mbt -v > edge.log 2>&1 || { tail -25 edge.log; exit 1; }
    grep -E '^edge frames=360 pixels=35303220$' edge.log
    grep -E '^terminal cases=12 clean=12$' edge.log
    grep 'Total tests: 2, passed: 2, failed: 0' edge.log
done
