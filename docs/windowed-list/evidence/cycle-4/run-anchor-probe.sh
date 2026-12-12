set -eu
mkdir -p _build/window-s3
root=$PWD
export PATH="$HOME/.moon/bin:$PATH" TMPDIR="$PWD/_build/tmp"
d=$(mktemp -d "$root/_build/window-s3/matrix.XXXXXX")
cp -R src moon.mod moon.work README.mbt.md "$d/"
cp docs/windowed-list/evidence/cycle-4/anchor-probe.mbt.txt "$d/src/app/anchor_probe_wbtest.mbt"
ln -s "$root/.deps" "$d/.deps"
cd "$d"
for target in native js wasm-gc; do
    moon test src/app/anchor_probe_wbtest.mbt --target "$target" -v
done
