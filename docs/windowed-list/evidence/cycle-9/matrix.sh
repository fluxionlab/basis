#!/usr/bin/env bash
set -eu
export PATH="$HOME/.moon/bin:$PATH" TMPDIR="$PWD/_build/tmp"
mkdir -p "$TMPDIR"
work=$(mktemp -d "$PWD/_build/c9-test.XXXXXXXX")
cp -R src moon.mod moon.work README.mbt.md "$work/"
ln -s "$PWD/.deps" "$work/.deps"
cp "$(dirname "$0")/accept9.mbt" "$work/src/app/accept9_wbtest.mbt"
if [ "${1:-}" = before ]; then
  for file in editor.mbt editor_window.mbt; do
    git show "2db2b47:src/app/$file" > "$work/src/app/$file"
  done
fi
cd "$work"
for target in native js wasm-gc; do
  echo "$target"
  moon test src/app/accept9_wbtest.mbt --target "$target" -v
done
