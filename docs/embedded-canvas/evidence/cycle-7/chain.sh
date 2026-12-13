#!/bin/bash
# Two unfinished draws, caption enabled before or after an existing chart
# frame, and an incompatible host presented for replacement.
set -euo pipefail
out=$PWD/_build/hosts
scratch=$(mktemp -d "$PWD/_build/tmp/old-pool.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
export TMPDIR="$scratch"
cat >"$scratch/check.c" <<'C'
#define main nested_main
#include "canvas_roundtrip.c"
#undef main

static int input(BasisHost *h,int tag,CanvasInput k) {
    return canvas_input(h,h->generation,tag,0,k,0,0);
}
static void drain_draw(Paper *p, TestLine *a) {
    assert(p->pool[1] == a && a->reading>0 && a->unit==0x7532);
    a->reading--;
    collect_line(p,a);
}

int main(void) {
    Paper naked = {0};
    paper_init(&naked);
    naked.host.canvas_hold = NULL;
    assert(basis_open(&naked.host,320,480,1));
    assert(input(&naked.host,CANVAS_CHART,CANVAS_CAPTION)==-1);
    assert(basis_tick(&naked.host));
    assert(input(&naked.host,CANVAS_CHART,CANVAS_CAPTION)==-1);
    assert(!naked.acquired && !naked.measured && !naked.host.sequence);
    assert(basis_close(&naked.host));
    paper_detach(&naked);
    puts("no graph callback: before / after first commit rejected");
    for (int late=0; late<2; ++late) for (int until=0; until<6; ++until) {
        Paper p={0}, q={0};
        paper_init(&p);
        paper_init(&q);
        q.host.canvas_hold = NULL;
        BasisHost *h = &p.host;
        assert(basis_open(h,320,480,1));
        if (late) {assert(basis_tick(h) && !p.measured);p.calls=0;}
        assert(input(h,CANVAS_CHART,CANVAS_CAPTION)==1 && basis_tick(h));
        assert(input(h,CANVAS_CHART,CANVAS_CAPTION)==-1);
        assert(!basis_replace(h,&q.host,320,480,1));
        verify_line(&p,0);
        TestLine *a=p.shown;
        assert(a && a==p.pool[1]);
        a->reading+=2;
        for(int k=CANVAS_CAPTION;k<=CANVAS_SWITCH;k++) {
            assert(canvas_input(h,h->generation,65540,1,(CanvasInput)k,0,0)==-1);
            assert(canvas_input(h,h->generation,65540,0,(CanvasInput)k,10,0)==-1);
            assert(canvas_input(h,h->generation,65540,0,(CanvasInput)k,0,10)==-1);
            assert(input(h,131076,(CanvasInput)k)==-1);
        }
        if(until>=1) assert(input(h,65540,CANVAS_REBIND)==1);
        if(until>=2) {
            p.calls=0;
            assert(basis_tick(h) && p.shown==a && p.freed==1 && p.acquired==2 && p.dropped==1);
            verify_line(&p,1);
            drain_draw(&p,a);
            assert(input(h,65540,CANVAS_SWITCH)==-1 && input(h,65540,CANVAS_DROP_LABEL)==-1);
        }
        if(until>=3) assert(input(h,131076,CANVAS_DROP_LABEL)==1);
        if(until>=4) {
            p.calls=0;
            assert(basis_tick(h) && !p.shown && !a->tree && a->graph);
            verify_line(&p,2);
        }
        if(until>=5) assert(input(h,CANVAS_CHART,CANVAS_REMOVE_CHART)==1);
        assert(basis_close(h));
        paper_detach(&p);
        assert(p.pool[1]==a && !a->tree && !a->graph);
        if(until<2) drain_draw(&p,a);
        assert(a->reading==1 && p.freed==p.measured-1);
        drain_draw(&p,a);
        assert(p.freed==p.measured && !p.pool[1] && !p.pool[2]);
        printf("late=%d cut=%d acquired=%d dropped=%d measured=%d retired=%d freed=%d\n",
                late,until,p.acquired,p.dropped,p.measured,p.retired,p.freed);
    }
}
C
clang -std=c11 -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared -I"$out" \
    -fwrapv -fno-strict-aliasing -ffp-contract=off -Wall -Wextra -Werror -Wswitch-enum \
    -DBASIS_ROOT=5 "$scratch/check.c" "$out"/canvas/{basis.o,editor.o,canvas.o,button_native.a} \
    -lm -o "$scratch/check"
"$scratch/check"
