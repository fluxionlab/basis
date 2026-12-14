#!/usr/bin/env bash
# Run in a clean checkout of the product with dependencies already linked.
# The probe lives only in a private copy and links the ordinary selected archive.
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH"
evidence=$(cd "$(dirname "$0")" && pwd)
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"
scratch=$(mktemp -d "$TMPDIR/accept1.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
cp -R src scripts platforms moon.mod moon.work README.mbt.md "$scratch/"
ln -s "$PWD/.deps" "$scratch/.deps"
cd "$scratch"
cp "$evidence/accept1.mbt.txt" src/app/accept1_wbtest.mbt
cp "$evidence/accept1.c.txt" accept1.c
result=0
for target in native js wasm-gc; do
    code=0
    moon test --target "$target" ./src/app/accept1_wbtest.mbt -v > "$target.txt" 2>&1 || code=$?
    echo "target=$target exit=$code"
    cat "$target.txt"
    if [[ $code != 0 ]]; then result=1; fi
done
bash scripts/build-button-root.sh canvas
python3 scripts/canvas-journey.py > _build/hosts/canvas_journey.h
clang -std=c11 -Wall -Wextra -Werror -Wswitch-enum -fwrapv -fno-strict-aliasing -ffp-contract=off \
    -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared -I_build/hosts \
    platforms/shared/{basis,canvas,editor}.c accept1.c _build/hosts/canvas/button_native.a -lm -o _build/accept1
code=0
_build/accept1 || code=$?
echo "C11 exit=$code"
if [[ $code != 0 ]]; then result=1; fi
exit "$result"
