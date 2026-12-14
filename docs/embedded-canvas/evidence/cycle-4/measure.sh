#!/usr/bin/env bash
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH"
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"
scratch=$(mktemp -d "$TMPDIR/board-cost.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
cp -R src scripts platforms moon.mod moon.work README.mbt.md "$scratch/"
ln -s "$PWD/.deps" "$scratch/.deps"
cd "$scratch"
cat > src/app/board_cost_wbtest.mbt <<'MOON'
///|
test "physical chart and transparent board" {
  let host = Memory::new(mount(canvas,1,320,480,4).unwrap(),(_,_) => (0,0,0))
  assert_true(host.tick())
  assert_eq(host.board.unwrap().length(),655360)
  assert_eq(host.chart.unwrap().length(),655360)
  assert_true(host.close() && host.is_drained())
}
MOON
moon test --target native src/app/board_cost_wbtest.mbt -v
for i in 1 2 3 4 5; do
    /usr/bin/time -l _build/native/debug/test/fluxionlab/basis/app/app.whitebox_test.exe board_cost_wbtest.mbt:0-1 2>&1 |
        grep -E 'outcome|real |peak memory|resident set'
done
