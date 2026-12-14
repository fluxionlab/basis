#!/bin/bash
# The same initial, resize and replacement bounds as E1, with a shared line.
set -euo pipefail
out=$PWD/_build/hosts
scratch=$(mktemp -d "$PWD/_build/tmp/old-pool.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
export TMPDIR="$scratch"
cat >"$scratch/check.c" <<'C'
#define main nested_main
#include "canvas_roundtrip.c"
#undef main

static int check(void *v, const CanvasBatch *b) {
    Paper *p=v;
    CanvasCaption c=b->caption;
    double s=b->items[0].scale;
    assert(b->count==2 && c.tag==65540 && c.paragraph==c.label && c.paragraph>0);
    assert(p->pool[c.label] && p->pool[c.label]->tree && p->pool[c.label]->graph);
    assert(c.frame.width*s>=.999999 && c.frame.height*s>=.999999);
    TestLine *old=p->shown;
    p->shown=p->pool[c.label];
    collect_line(p,old);
    return 1;
}
int main(void) {
    for(int mode=0;mode<3;mode++) for(size_t j=0;j<sizeof chart_sizes/sizeof *chart_sizes;j++) {
        Paper p={0}, q={0};
        paper_init(&p);
        paper_init(&q);
        p.host.apply_canvas=q.host.apply_canvas=check;
        BasisHost *h=&p.host;
        const double *dims=chart_sizes[j];
        int open=mode?basis_open(h,320,480,1):basis_open(h,dims[0],dims[1],dims[2]);
        assert(!mode || open);
        if(open) {
            assert(canvas_input(h,h->generation,CANVAS_CHART,0,CANVAS_CAPTION,0,0)==1);
            assert(basis_tick(h));
        }
        int accepted=open;
        if(mode==1) accepted=basis_viewport(h,dims[0],dims[1],dims[2]);
        if(mode==2 && (accepted=basis_replace(h,&q.host,dims[0],dims[1],dims[2]))) {
            paper_detach(&p);
            assert(p.freed==p.measured);
            h=&q.host;
        }
        if(open) {
            assert(basis_tick(h) && basis_tick(h));
            assert(basis_close(h));
            paper_detach(h->context);
        }
        printf("ChartBounds size %d %zu %d\n",mode,j,accepted);
        assert(p.freed==p.measured && q.freed==q.measured);
    }
}

C
clang -std=c11 -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared -I"$out" \
    -fwrapv -fno-strict-aliasing -ffp-contract=off -Wall -Wextra -Werror -Wswitch-enum \
    -DBASIS_ROOT=5 "$scratch/check.c" "$out"/canvas/{basis.o,editor.o,canvas.o,button_native.a} \
    -lm -o "$scratch/check"
"$scratch/check" >"$scratch/actual"
awk '/^ChartBounds size /{print $1,$2,$3,$4,$5}' "$out/canvas/bounds.txt" >"$scratch/expected"
diff "$scratch/expected" "$scratch/actual"
cat "$scratch/actual"
