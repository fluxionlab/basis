#!/bin/bash
# Run after the native gate, from a repository-local clone with TMPDIR set.
# 0 shown, 1 removed, 2 pending removal, 3 removal confirmed after refusal,
# 4 removed after rebind. Positive controls include a density change.
set -euo pipefail
root=$PWD
out="$root/_build/hosts"
tmp=$(mktemp -d "$root/_build/tmp/grid.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
cp -R src scripts platforms moon.mod moon.work README.mbt.md "$tmp/"
ln -s "$root/.deps" "$tmp/.deps"
cd "$tmp"
cat > src/app/grid_wbtest.mbt <<'MOON'
///|
test "accepted resize commits even without the label" {
  let mut failed = 0
  for mode in 0..<5 {
    for (w,s,next) in [
      (48.0,1.0,1.0),(47.5,1,1),(47.49,1,1),(32,1,1),(0.25,2,2),
      (0.25,1,2),(0.125,2,2),
    ] {
      let app = mount(canvas,1,320,480,s).unwrap()
      let h = Memory::new(app,(_,_) => (16,20,16))
      assert_eq(app.canvas_input(1,CHART_TAG,0,13,0,0),1)
      assert_true(h.tick())
      let done = h.begin_draw(4).unwrap()
      let a = h.pool[1]
      if mode == 4 {
        assert_eq(app.canvas_input(1,CAPTION_TAG,0,14,0,0),1)
        assert_true(h.tick())
      }
      if mode != 0 {
        let tag = if mode == 4 { 131076 } else { CAPTION_TAG }
        assert_eq(app.canvas_input(1,tag,0,15,0,0),1)
        if mode == 3 {
          assert_false(app.flush(h,b=>h.apply(b,accept=()=>false),canvas_lease=v=>h.chart_hold(v)))
        }
        if mode != 2 { assert_true(h.tick()) }
      }
      let resize = h.resize(w,480,next)
      assert_eq(resize,w*next >= 0.5)
      let ok = h.tick()
      let retry = h.tick()
      if !ok || !retry {
        failed += 1
        println("blocked mode=\{mode} w=\{w} s=\{s} new=\{next} resize=\{resize} tick=\{ok} retry=\{retry} base=\{h.base}")
      }
      assert_true(physical_equal(a,h.pool[1]) && a.draws==1)
      assert_true(h.close() && !h.is_drained() && done() && h.is_drained())
    }
  }
  println("Memory checked=35 failures=\{failed} drained=35")
  assert_eq(failed,0)
}
MOON
bad=0
for target in native js wasm-gc; do
  code=0
  moon test --target "$target" src/app/grid_wbtest.mbt -v >run 2>&1 || code=$?
  echo "$target exit=$code"
  grep -E 'blocked mode|Memory checked|Total tests:|FAILED' run || { cat run; exit 3; }
  if ((code)); then bad=1; fi
done
cat >check.c <<'C'
#define main nested_main
#include "canvas_roundtrip.c"
#undef main
static int probe(void *v, const uint8_t *bytes, int32_t len) {
    Paper *p=v;
    CanvasBatch b;
    if (!canvas_decode(&p->host,bytes,len,&b) && len>=144) {
        printf("decode refused: label=%u x=%g width=%g pageWidth=%g\n",
            word(bytes+40),number(bytes+48),number(bytes+64),number(bytes+88));
    }
    return basis_commit(v,bytes,len);
}
static int apply_grid(void *v,const CanvasBatch *batch) {
    Paper *p=v;
    TestLine *line=p->pool[batch->caption.paragraph];
    assert(line && line->graph && line->unit==0x7532);
    if (p->refused) return 0;
    TestLine *old=p->shown;
    p->shown=batch->caption.label ? line : NULL;
    collect_line(p,old);
    return 1;
}
int main(void) {
    const double sizes[][3]={{48,1,1},{47.5,1,1},{47.49,1,1},{32,1,1},{.25,2,2},{.25,1,2},{.125,2,2}};
    int failures=0;
    for(int mode=0;mode<5;mode++) for(size_t i=0;i<sizeof sizes/sizeof *sizes;i++) {
        const double w=sizes[i][0],s=sizes[i][1],next=sizes[i][2];
        Paper p={0};
        paper_init(&p);
        BasisHost *h=&p.host;
        h->submit=probe;
        h->apply_canvas=apply_grid;
        assert(basis_open(h,320,480,s));
        assert(canvas_input(h,h->generation,CANVAS_CHART,0,CANVAS_CAPTION,0,0)==1);
        assert(basis_tick(h));
        TestLine *a=p.shown;
        a->reading++;
        if(mode==4) {
            assert(canvas_input(h,h->generation,65540,0,CANVAS_REBIND,0,0)==1);
            assert(basis_tick(h));
        }
        if(mode!=0) {
            int tag=mode==4 ? 131076 : 65540;
            assert(canvas_input(h,h->generation,tag,0,CANVAS_DROP_LABEL,0,0)==1);
            if(mode==3) {
                p.refused=1;
                assert(!basis_tick(h));
                p.refused=0;
            }
            if(mode!=2) assert(basis_tick(h));
        }
        int resize=basis_viewport(h,w,480,next);
        assert(resize==(w*next>=.5));
        int ok=basis_tick(h);
        int retry=basis_tick(h);
        if(!ok || !retry) {
            failures++;
            printf("blocked mode=%d w=%g s=%g new=%g resize=%d tick=%d retry=%d base=%u\n",
                   mode,w,s,next,resize,ok,retry,h->base);
        }
        assert(basis_close(h));
        paper_detach(&p);
        assert(p.pool[1]==a && a->reading==1 && p.freed==p.measured-1);
        a->reading--;
        collect_line(&p,a);
        assert(p.freed==p.measured);
    }
    printf("C11 checked=35 failures=%d drained=35\n",failures);
    return failures!=0;
}
C
clang -std=c11 -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared -I"$out" \
    -fwrapv -fno-strict-aliasing -ffp-contract=off -Wall -Wextra -Werror -Wswitch-enum \
    -DBASIS_ROOT=5 check.c "$out"/canvas/{basis.o,editor.o,canvas.o,button_native.a} \
    -lm -o check
./check || bad=1
exit "$bad"
