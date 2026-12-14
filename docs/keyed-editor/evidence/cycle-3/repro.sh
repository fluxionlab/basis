#!/usr/bin/env bash
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH" TMPDIR="$PWD/_build/tmp"
D=$PWD/docs/keyed-editor/evidence/cycle-2
probe=$(mktemp -d "$PWD/_build/editor-overlap.XXXXXX")
cp -R src moon.mod moon.work README.mbt.md "$probe/"
ln -s "$PWD/.deps" "$probe/.deps"
cp "$D/accept-variants.mbt" "$probe/src/app/accept_variants_wbtest.mbt"
for target in native js wasm-gc; do
    status=0
    (cd "$probe" && moon test ./src/app --target "$target" -v) > "$probe/$target.txt" 2>&1 || status=$?
    echo "$target exit=$status"
    grep -E 'refresh=|accept_variants|Total tests' "$probe/$target.txt"
done
out=_build/hosts/editor
clang -std=c11 -Wall -Wextra -Werror -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared -I_build/hosts "$D/accept-overlap.c" "$out"/{basis.o,editor.o,button_native.a} -lm -o "$probe/accept-overlap"
status=0
"$probe/accept-overlap" || status=$?
echo "C11 exit=$status"
