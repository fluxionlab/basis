#!/bin/bash
# From the clean clone with repository-local TMPDIR. Runs in private scratch.
set -euo pipefail
scratch=$(mktemp -d "$PWD/_build/tmp/chain.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
cp -R src scripts platforms moon.mod moon.work README.mbt.md "$scratch/"
ln -s "$PWD/.deps" "$scratch/.deps"
cd "$scratch"
cat >src/app/chain_wbtest.mbt <<'MOON'
///|
test "survivor can move while blank exits and a same-ID board capture survives" {
  let mut cases = 0
  for first in [0,31] {
    for terminal in [3,4] {
      for blank_end in [3,4] {
        for last in [3,4] {
          for refuse in [false, true] {
            let app = mount(canvas, 1, 320, 480, 1).unwrap()
            let host = Memory::new(app, (_, _) => (0, 0, 0))
            let other = 31-first
            let input = fn(tag : Int32, id : Int32, kind : Int32, x : Int32, y : Int32) {
              app.canvas_input(1, tag, id, kind, x.to_double(), y.to_double())
            }
            assert_true(host.tick())
            assert_eq(input(BOARD_TAG,0,6,0,0),1)
            assert_true(host.tick())
            assert_eq(input(CHART_TAG,0,1,64,80),7)
            assert_eq(input(CHART_TAG,31,1,192,80),7)
            assert_eq(input(CHART_TAG,17,1,128,144),4)
            assert_eq(app.stat(32),1)
            assert_eq(input(CHART_TAG,first,terminal,-1,-1),5)
            assert_eq(input(CHART_TAG,first,terminal,0,0),-1)
            assert_eq(input(CHART_TAG,17,blank_end,128,144),4)
            assert_eq(input(CHART_TAG,other,2,128,170),7,msg="survivor")
            assert_eq(app.stat(18),1)
            assert_eq(app.stat(19),1)
            assert_true(host.tick())
            let field = if other == 31 { 31 } else { 23 }
            let x = if other == 31 { 192 } else { 64 }
            assert_eq(app.stat(field),148)
            assert_eq(app.stat(54-field),80)
            assert_eq(host.chart.unwrap()[148*256+x],0x1768EAFFU)
            assert_eq(host.chart.unwrap()[80*256+x],0x93ABC9FFU)
            assert_eq(input(BOARD_TAG,other,1,56,64),7)
            assert_eq(input(CHART_TAG,0,12,0,0),1)
            assert_eq(input(BOARD_TAG,0,9,0,0),1)
            if refuse {
              assert_false(app.flush(host,data => host.apply(data, accept=() => false)))
              assert_eq(app.stat(19),2)
              assert_eq(input(CHART_TAG,other,2,0,64),7)
              assert_eq(host.chart.unwrap()[148*256+x],0x1768EAFFU)
            }
            assert_true(host.tick())
            assert_eq(host.order,[3])
            assert_eq(app.stat(18),1)
            assert_eq(app.stat(19),1)
            assert_eq(input(CHART_TAG,other,last,0,64),-1)
            assert_eq(input(BOARD_TAG,other,2,64,64),7)
            assert_eq(input(BOARD_TAG,other,last,64,64),1)
            assert_true(host.tick())
            assert_eq(app.stat(18),0)
            assert_eq(app.stat(19),0)
            assert_eq(app.stat(33),48)
            assert_eq(host.board.unwrap()[64*256+40],0U)
            assert_eq(host.board.unwrap()[64*256+95],0x80000080U)
            assert_true(host.close() && host.is_drained())
            cases += 1
          }
        }
      }
    }
  }
  assert_eq(cases,32)
  println("survivors=32 clean=32")
}
MOON
cp src/app/canvas.mbt before
sed 's/if chart.stat(19) > 0 {/if chart.stat(19) > 0 \&\& !(event == Move \&\& pointer == 31) {/' before >src/app/canvas.mbt
code=0
moon test --target native src/app/chain_wbtest.mbt -v >control 2>&1 || code=$?
echo "fault exit=$code"
test "$code" == 2
grep -m1 'failed: .*FAILED: survivor' control || { tail -20 control; exit 1; }
cp before src/app/canvas.mbt
for target in native js wasm-gc; do
  echo "$target"
  moon test --target "$target" src/app/chain_wbtest.mbt -v >check 2>&1 || { tail -20 check; exit 1; }
  grep -E 'survivors=32 clean=32|^Total tests' check
done
