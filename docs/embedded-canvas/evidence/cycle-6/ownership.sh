#!/bin/bash
# E3 d with a live board pointer using the same ID, refusal and replacement.
set -euo pipefail
tmp=$(mktemp -d "$PWD/_build/ownership.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
export TMPDIR="$tmp"
cat >"$tmp/probe.c" <<'PROBE'
#define main previous_main
#include "canvas_roundtrip.c"
#undef main
static int batches;
static int transport(void *ctx, const uint8_t *bytes, int32_t n) {
    Screen *s=ctx;
    CanvasBatch batch;
    assert(canvas_decode(&s->host, bytes, n, &batch));
    assert(n>=32 && n<=4096);
    uint8_t damaged[4096];
    memcpy(damaged, bytes, n);
    // Unknown high flag. Also try to remove while submitting the chart.
    damaged[26]|=2;
    assert(!canvas_decode(&s->host,damaged,n,&batch));
    if (!s->host.base && word(bytes+24)==2) {
        damaged[26]=1;
        assert(!canvas_decode(&s->host,damaged,n,&batch));
    }
    if (n==32) {
        assert(word(bytes+24)==65536 && s->host.canvases.frame[0].width==256);
        damaged[26]=0;
        assert(!canvas_decode(&s->host,damaged,n,&batch));
    }
    printf("batch=%d words=%d count-and-flags=%u reject=%d\n",++batches,n/4,word(bytes+24),s->reject);
    return basis_commit(ctx,bytes,n);
}
int main(void) {
    Screen s={.host={.context=&s, .measure=measure, .release=release,
                    .apply_canvas=apply, .submit=transport}};
    Screen t={.host={.context=&t, .measure=measure, .release=release,
                    .apply_canvas=apply, .submit=transport}};
    BasisHost *h=&s.host;
    assert(basis_open(h,320,480,1) && basis_tick(h));
    uint32_t generation=h->generation;
    int instance=h->instance;
    assert(canvas_input(h,generation,CANVAS_BOARD,0,CANVAS_RED,0,0)==1 && basis_tick(h));
    assert(canvas_input(h,generation,CANVAS_BOARD,7,CANVAS_DOWN,56,64)==7);
    assert(canvas_input(h,generation,CANVAS_CHART,7,CANVAS_DOWN,64,80)==7);
    assert(canvas_input(h,generation,CANVAS_CHART,11,CANVAS_DOWN,192,80)==7);
    assert(canvas_input(h,generation,CANVAS_CHART,0,CANVAS_REMOVE_CHART,0,0)==1);
    s.reject=1;
    assert(!basis_tick(h) && h->base==2 && s.pixels && s.board);
    assert(basis_stat(instance,CANVAS_CAPTURES)==3 && basis_stat(instance,CANVAS_CANCELS)==0);
    puts("refusal kept chart and board, captures=3 cancels=0");
    s.reject=0;
    assert(basis_tick(h) && h->base==3 && !s.pixels && s.board);
    assert(basis_stat(instance,CANVAS_CAPTURES)==1 && basis_stat(instance,CANVAS_CANCELS)==2);
    assert(basis_stat(instance,CANVAS_LEAVES)==2 && basis_stat(instance,CANVAS_POINTERS)==1);
    uint32_t sequence=h->sequence;
    assert(canvas_input(h,generation,CANVAS_CHART,11,CANVAS_DOWN,192,80)==-1);
    assert(canvas_input(h,generation,CANVAS_CHART,1,CANVAS_ADJUST,0,16)==-1);
    assert(canvas_input(h,generation,CANVAS_CHART,0,CANVAS_REMOVE_CHART,0,0)==-1);
    assert(sequence==h->sequence);
    assert(canvas_input(h,generation,CANVAS_BOARD,7,CANVAS_MOVE,64,64)==7);
    assert(canvas_input(h,generation,CANVAS_BOARD,7,CANVAS_UP,64,64)==1);
    assert(basis_tick(h) && !s.pixels && basis_stat(instance,CANVAS_RED_X)==48);
    assert(!s.board[256*64+40] && s.board[256*64+95]==0x80000080);
    puts("retry left board capture=1, chart cancels=2 leaves=2, stale chart callbacks rejected, board moved");
    assert(basis_replace(h,&t.host,320,480,1) && basis_tick(&t.host));
    assert(t.host.generation!=generation && !t.pixels && t.board && !memcmp(s.board,t.board,256*160*sizeof *s.board));
    assert(canvas_input(h,generation,CANVAS_BOARD,7,CANVAS_DOWN,56,64)==-1);
    assert(canvas_input(&t.host,generation,CANVAS_BOARD,7,CANVAS_DOWN,56,64)==-1);
    assert(canvas_input(&t.host,t.host.generation,CANVAS_BOARD,7,CANVAS_DOWN,56,64)==7);
    assert(!s.measured && !t.measured && basis_close(&t.host) && basis_stat(instance,CANVAS_NODES)==-1);
    free(s.board);
    free(t.board);
    puts("new host board=40960 identical pixels, stale generation rejected, close during capture clean");
}
PROBE
clang -std=c11 -Wall -Wextra -Werror -Wswitch-enum -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared -I_build/hosts platforms/shared/{basis,editor,canvas}.c "$tmp/probe.c" _build/hosts/canvas/button_native.a -lm -o "$tmp/probe"
"$tmp/probe"
