#!/usr/bin/env bash
# Run in a checkout after bash scripts/ci.sh. A nonzero exit reports a failed probe.
set -eu
export PATH="$HOME/.moon/bin:$PATH" TMPDIR="$PWD/_build/tmp"
ev=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$TMPDIR"
work=$(mktemp -d "$PWD/_build/accept-c8.XXXXXXXX")
cp -R src moon.mod moon.work README.mbt.md "$work/"
ln -s "$PWD/.deps" "$work/.deps"
cp "$ev/accept-w3.mbt" "$work/src/app/accept_w3_wbtest.mbt"
fail=0
for target in native js wasm-gc; do
  rc=0
  (cd "$work" && moon test src/app/accept_w3_wbtest.mbt --target "$target" -v) || rc=$?
  echo "$target exit=$rc"
  if [ "$rc" != 0 ]; then fail=1; fi
done
out=_build/hosts/editor
clang -std=c11 -Wall -Wextra -Werror -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared -I_build/hosts "$ev/accept-w3.c" "$out"/{basis.o,editor.o,button_native.a} -lm -o "$work/probe"
rc=0
"$work/probe" || rc=$?
echo "C11 exit=$rc"
if [ "$rc" != 0 ]; then fail=1; fi
exit "$fail"
