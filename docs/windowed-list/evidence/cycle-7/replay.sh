#!/usr/bin/env bash
set -eu
export PATH="$HOME/.moon/bin:$PATH" TMPDIR="$PWD/_build/tmp"
mkdir -p "$TMPDIR"
work=$(mktemp -d "$PWD/_build/window-s3-pixel.XXXXXXXX")
cp -R src moon.mod moon.work README.mbt.md "$work/"
ln -s "$PWD/.deps" "$work/.deps"
sed -n '141,172p' docs/windowed-list/evidence/cycle-5/accept.txt > "$work/src/app/pixel_probe_wbtest.mbt"
sed -n "/^cat >src.*END_MBT'/,/^END_MBT$/p" docs/windowed-list/evidence/cycle-6/review.txt | sed '1d;$d' > "$work/src/app/review_wbtest.mbt"
cd "$work"
rc=0
for target in native js wasm-gc; do
  for test in pixel_probe review; do
    echo "$target $test"
    moon test "src/app/${test}_wbtest.mbt" --target "$target" -v || rc=$?
  done
done
exit "$rc"
