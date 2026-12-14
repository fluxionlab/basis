#!/usr/bin/env bash
# Run at the repository root after scripts/ci.sh. The private copy does not affect project discovery.
set -eu
export PATH="$HOME/.moon/bin:$PATH" TMPDIR="$PWD/_build/tmp"
mkdir -p "$TMPDIR"
ev=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d "$PWD/_build/accept-c11.XXXXXXXX")
cp -R src moon.mod moon.work README.mbt.md "$work/"
ln -s "$PWD/.deps" "$work/.deps"
cp "$ev/accept11.mbt" "$work/src/app/accept11_wbtest.mbt"
if [[ ${1:-} == before ]]; then
  for file in editor.mbt editor_window.mbt editor_memory.mbt memory.mbt; do
    git show "c980ba5:src/app/$file" > "$work/src/app/$file"
  done
  cd "$work"
  moon test ./src/app/accept11_wbtest.mbt --target native -v
  exit
fi
if [[ ${1:-} == forget-scroll ]]; then
  out=_build/hosts/editor
  sed 's/host->last_scroll = host->sequence;/host->last_scroll = 0;/' platforms/shared/basis.c > "$work/lost-scroll.c"
  clang -std=c11 -Wall -Wextra -Werror -Wswitch-enum -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared -I_build/hosts \
    "$ev/../cycle-10/accept10.c" "$work/lost-scroll.c" "$out"/{editor.o,button_native.a} -lm -o "$work/lost-scroll"
  "$work/lost-scroll"
  exit
fi
cd "$work"
for target in native js wasm-gc; do
  moon test ./src/app/accept11_wbtest.mbt --target "$target" -v
done
