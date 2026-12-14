#!/usr/bin/env bash
set -eu
export PATH="$HOME/.moon/bin:$PATH" TMPDIR="$PWD/_build/tmp"
mkdir -p "$TMPDIR"
work=$(mktemp -d "$PWD/_build/window-s3-mixed.XXXXXXXX")
cp -R src moon.mod moon.work README.mbt.md "$work/"
ln -s "$PWD/.deps" "$work/.deps"
cd "$work"
cat > src/app/mixed_wbtest.mbt <<'MBT'
///|
test "independent mixed-size prefix and tail across scales" {
  let mut frames = 0
  let mut failures = 0
  for k in 1..<=32 {
    let app = mount(rt => {
      let col = editor_fixture_root(rt,32)
      let f = window_fixtures.last().unwrap().1
      for i in 1..<=32 {
        if (i+k)%5 < 2 {
          f.sizes[i] = (0.01, 0.01)
        } else {
          f.sizes[i] = (0.125, 48.5)
        }
      }
      col
    },17,320,120,2).unwrap()
    let host = Memory::new(app, (_,_) => abort("measure"))
    assert_true(host.tick())
    for s in [2,3,2] {
      let scale = s.to_double()
      assert_true(host.resize(320,120,scale) && host.tick())
      let mut total = 0
      let edges = [0]
      for i in 1..<=32 {
        total += if (i+k)%5 < 2 { 2 } else { 97*s }
        edges.push((total+1)/2)
      }
      for px in [0,1,48*s,300*s,edges[32]-120*s,61*s] {
        assert_true(host.edit(Scroll(px.to_double()/scale)) && host.tick())
        let content = host.column.unwrap().content
        assert_eq((content.width()*scale).round().to_int(),1)
        assert_eq((content.height()*scale).round().to_int(),edges[32])
        let mut first = 1
        while edges[first] <= px { first+=1 }
        let mut last = first
        while last<32 && edges[last] < px+120*s { last+=1 }
        let a = (first-1).max(1)
        let b = (last+1).min(32)
        assert_eq(app.stat(40),first)
        assert_eq(host.order.length(),b-a+1)
        for i in a..<=b {
          let view = host.editor_at(i-a).unwrap()
          let rect = view.rect()
          assert_eq(view.key,i)
          assert_eq((rect.width()*scale).round().to_int(),1)
          assert_eq((rect.y()*scale).round().to_int(),edges[i-1])
          assert_eq((rect.height()*scale).round().to_int(),edges[i]-edges[i-1])
        }
        if !editor_fixture_action(app,90) {
          if failures < 3 { println("cold mismatch k=\{k} scale=\{s} px=\{px} total=\{total}") }
          failures+=1
        }
        frames+=1
      }
    }
    assert_true(host.close() && host.is_drained())
  }
  println("mixed frames=\{frames} cold failures=\{failures}")
  assert_eq(failures,0)
}
MBT
for target in native js wasm-gc; do
    moon test src/app/mixed_wbtest.mbt --target "$target" -v
done
