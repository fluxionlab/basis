#!/bin/bash
# Run with the working tree at the tested checkpoint. Mutate only a temporary
# copy. A compiler error never counts as a negative verdict.
set -euo pipefail
root=$PWD
tmp=$(mktemp -d "$root/_build/tmp/caption-check.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
export TMPDIR="$tmp"
cp -R src scripts platforms moon.mod moon.work README.mbt.md "$tmp/"
ln -s "$root/.deps" "$tmp/.deps"
cd "$tmp"
target=src/app/canvas_boundary_wbtest.mbt
reject() {
    local code=0
    moon test --target native "$target" -v --filter "$2" >log 2>&1 || code=$?
    echo "$1 exit=$code"
    test "$code" == 2 || { tail -8 log; exit 1; }
    grep 'failed: .*FAILED:' log
    grep -Fq "$3" log
}
git -C "$root" show d8fcdfa:src/app/canvas_caption.mbt >src/app/canvas_caption.mbt
reject prior-grid 'caption grid*' 'FAILED: grid mode=1 row=2'
reject prior-preview 'caption measurement owners*' '[] != [2147483648]'
cp "$root/src/app/canvas_caption.mbt" src/app/
sed -i '' '/defer measure.release(preview)/d' src/app/canvas_caption.mbt
reject skip-temporary 'caption measurement owners*' '[] != [1]'
cp "$root/src/app/canvas_caption.mbt" src/app/
# Isolate the tree owner in exactly the same measurement test.
sed -i '' 's/for preview in \[true, false\]/for preview in [false]/' "$target"
sed -i '' '/ignore(self.tree.release_retired_shaped_texts(measure))/d' src/app/app.mbt
reject skip-tree-drain 'caption measurement owners*' 'FAILED: `false` is not true'
# The strict tree diagnostic above observes an undrained queue first.
# Separately let it drain, sending retirement to the wrong owner.
cp "$root/src/app/app.mbt" src/app/
cat >>src/app/app.mbt <<'MOON'

///|
priv struct WrongOwner { unused : Bool }

///|
impl @layout.TextMeasurer for WrongOwner with fn measure(_, _, _, _, _) {
  abort("not measuring")
}

///|
impl @layout.TextMeasurer for WrongOwner with fn release(_, _) {
  ()
}
MOON
sed -i '' 's/self.tree.release_retired_shaped_texts(measure)/self.tree.release_retired_shaped_texts(WrongOwner::{unused:true,})/' src/app/app.mbt
reject wrong-tree-owner 'caption measurement owners*' '[] != [1]'
cp "$root/src/app/app.mbt" "$root/$target" src/app/
for backend in native js wasm-gc; do
    echo "restored $backend"
    moon test --target "$backend" "$target" -v --filter 'caption *' >log 2>&1
    grep 'caption .* ok$\|Total tests:' log
done
