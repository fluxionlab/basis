// C11 replay's deterministic two-glyph font. A token identifies an allocation
// in just one attachment. This test deliberately restarts numbering at one.
typedef struct {
    int id, tree, graph, reading;
    uint16_t unit;
    uint16_t rows[16];
} TestLine;
typedef struct {
    BasisHost host;
    int step, calls, refused, printed, measured, retired, acquired, dropped, freed;
    TestLine *pool[8], *shown, *candidate;
    uint32_t *pixels, *board;
} Paper;

static void collect_line(Paper *p, TestLine *line) {
    if (!line || line->tree || line->graph || line->reading || p->shown == line || p->candidate == line) return;
    assert(p->pool[line->id] == line);
    p->pool[line->id] = NULL;
    free(line);
    p->freed++;
}

static BasisShape shape_line(void *context, const uint16_t *units, int32_t count, double size) {
    Paper *p = context;
    assert(count == 1 && size == 16 && (*units == 0x7532 || *units == 0x4e59));
    TestLine *line = calloc(1,sizeof *line);
    assert(line && p->measured < 7);
    line->id = ++p->measured;
    line->tree = 1;
    line->unit = *units;
    for (int i = 0; i < 16; ++i) {
        if (*units == 0x7532) line->rows[i] = i >= 12 ? 0xc0 : (i%5<2 ? 0x3fff : 0x30c3);
        else line->rows[i] = i < 2 ? 0x3fff : i < 5 ? 0x700 : i < 8 ? 0xe0 :
            i < 11 ? 0x1c : i < 14 ? 0x6 : 0x3ffe;
    }
    p->pool[line->id] = line;
    return (BasisShape){line->id,16,20,16};
}

static void release_line(void *context, int32_t id) {
    Paper *p = context;
    assert(id > 0 && id <= p->measured && p->pool[id] && p->pool[id]->tree);
    p->pool[id]->tree = 0;
    ++p->retired;
    collect_line(p,p->pool[id]);
}

static void graph_line(void *context, int32_t change) {
    Paper *p = context;
    int id = abs(change);
    assert(id > 0 && id <= p->measured && p->pool[id] && p->pool[id]->graph == (change < 0));
    TestLine *line = p->pool[id];
    if (change > 0) {
        assert(line->tree);
        line->graph = 1;
        ++p->acquired;
    } else {
        line->graph = 0;
        ++p->dropped;
        collect_line(p,line);
    }
}

// Rasterize in canonical 256 x 160 scene coordinates. Each replay
// separately checks its page geometry and the full damage requirement.
static int publish_line(Paper *p, const CanvasBatch *batch) {
    CanvasCaption c = batch->caption;
    TestLine *old = p->shown;
    if (batch->board_only) {
        free(p->pixels);
        p->pixels = NULL;
    }
    for (int i = 0; i < batch->count; ++i) {
        const CanvasSurface *b = &batch->items[i];
        int board = b->tag == CANVAS_BOARD;
        uint32_t **image = board ? &p->board : &p->pixels;
        if (!*image) *image = calloc(256*160,sizeof **image);
        assert(*image);
        paint(b,*image,1);
        if (b->paragraph) {
            assert(p->candidate && p->candidate->id == b->paragraph);
            for (int y = 0; y < 16; ++y) for (int x = 0; x < 16; ++x) {
                if (!(p->candidate->rows[y] & (1<<x))) continue;
                int px = x+(int)b->ink.x, py = y+(int)b->ink.y;
                for (int j = 0; j < b->damage_count; ++j)
                    if (contains(b->damage[j],px+.5,py+.5)) (*image)[256*py+px] = 255;
            }
        }
    }
    p->shown = c.label ? p->candidate : NULL;
    p->candidate = NULL;
    collect_line(p,old);
    return 1;
}

static int apply_line(void *context, const CanvasBatch *batch) {
    Paper *p = context;
    CanvasCaption c = batch->caption;
    assert(!p->candidate && ++p->calls == 1);
    if (c.tag) {
        if (c.paragraph > p->measured || !p->pool[c.paragraph] ||
            !p->pool[c.paragraph]->graph || (c.label && !p->pool[c.label]->tree)) return 0;
        p->candidate = p->pool[c.paragraph];
        assert(c.frame.x == 16 && c.frame.y == 488 && c.frame.width == 32 && c.frame.height == 32);
    }
    if (p->refused) {
        assert(p->candidate && p->candidate->unit == 0x4e59 && p->shown && p->shown->unit == 0x7532);
        p->candidate = NULL;
        return 0;
    }
    for (int i = 0; i < batch->count; ++i) {
        const CanvasSurface *b = &batch->items[i];
        assert(b->frame.x == 32 && b->frame.y == (b->tag == CANVAS_BOARD ? 304 : 48));
        assert(b->frame.width == 256 && b->frame.height == 160);
    }
    return publish_line(p,batch);
}

static int submit_line(void *context, const uint8_t *bytes, int32_t length) {
    Paper *p = context;
    if (p->printed) {
        printf("CanvasE4 packet %d ",p->step);
        for (int i=0; i<length; i+=4) {
            int pool = i == 12 || (i == 44 && (word(bytes+24)&0x20000u));
            if (pool) assert(word(bytes+i) == p->host.generation);
            printf("%s%d",i ? "," : "",pool ? 1 : (int32_t)word(bytes+i));
        }
        puts("");
    }
    if (!p->host.base && length == 1176) {
        CanvasBatch out;
        uint8_t fault[1176];
        assert(canvas_decode(&p->host,bytes,length,&out));
        for (size_t i=0; i<sizeof caption_faults/sizeof *caption_faults; ++i) {
            memcpy(fault,bytes,length);
            fault[caption_faults[i]] ^= 1;
            assert(!canvas_decode(&p->host,fault,length,&out));
        }
    }
    return basis_commit(context,bytes,length);
}

static void paper_init(Paper *p) {
    p->host = (BasisHost){.context=p, .measure=shape_line, .release=release_line,
        .canvas_hold=graph_line, .submit=submit_line, .apply_canvas=apply_line};
}

static void paper_detach(Paper *p) {
    TestLine *prior = p->shown;
    p->shown = NULL;
    collect_line(p,prior);
    assert(!p->candidate && p->acquired == p->dropped && p->measured == p->retired);
    free(p->pixels);
    free(p->board);
}

static void verify_line(Paper *p, int step) {
    assert(!!p->pixels == (step < 3));
    for (int i = 0; i < 256*160; ++i) {
        assert(!p->board[i]);
        if (!p->pixels) continue;
        int x=i%256,y=i/256;
        uint32_t ink = 0xeaf1faff;
        if (abs(64-x) <= 12 || abs(192-x) <= 12) {
            int left = x < 128 ? 52 : 180;
            if (x-left >= 10 && x-left < 14 && y >= 8 && y < 152) ink = 0x93abc9ff;
            if (x < left+24 && y >= 68 && y < 92) ink = 0x1768eaff;
        }
        if (x>=112 && x<126 && y>=16 && y<32 &&
            ((x>=118 && x<120) || (y<28 && (x<114 || x>=124 || (y-16)%5 < 2)))) ink = 255;
        assert(p->pixels[i] == ink);
    }
}

static void shared_journey(void) {
    Paper p = {.printed=1};
    paper_init(&p);
    BasisHost *h = &p.host;
    assert(basis_open(h,320,480,1));
    TestLine *a = NULL;
    for (size_t i=0; i<sizeof canvas_e4a/sizeof *canvas_e4a; ++i) {
        const int *row = canvas_e4a[i];
        if (row[2] == 1) {
            assert(a == p.shown);
            a->reading++;
        } else if (row[2] == -1) {
            assert(p.pool[1] == a && a->reading == 1 && a->rows[0] == 0x3fff);
            a->reading--;
            collect_line(&p,a);
            a = NULL;
        }
        if (row[0]) assert(canvas_input(h,h->generation,row[1],0,(CanvasInput)row[0],0,0) == row[3]);
        if (!row[4]) continue;
        p.calls = 0;
        assert(basis_tick(h));
        int k = p.step++;
        if (!k) a = p.pool[1];
        assert(p.calls == (k<4) && !p.candidate && !p.pool[2] && p.pool[1] == a);
        assert((k < 2 ? a : NULL) == p.shown);
        if (a) assert(a->tree == (k<2) && a->graph == (k<3) && a->reading == (k>=2));
        verify_line(&p,k);
        printf("CanvasE4 frame %d %d %d %d %d %d %d ",k,p.shown?p.shown->id:0,
               p.acquired,p.dropped,p.measured,p.retired,p.freed);
        for (int j=0;j<CANVAS_STAT_COUNT;++j) printf("%s%d",j?",":"",basis_stat(h->instance,j));
        puts("");
    }
    assert(basis_close(h));
    paper_detach(&p);
    assert(p.freed == 2);
    puts("CanvasE4 exit 5 clean=1");
}

static void shared_boundaries(void) {
    for (int recover=0; recover<=1; ++recover) {
        Paper p = {0}, q = {0};
        paper_init(&p);
        paper_init(&q);
        BasisHost *h = &p.host;
        assert(basis_open(h,320,480,1));
        uint32_t gen = h->generation;
        assert(canvas_input(h,gen,CANVAS_CHART,0,CANVAS_CAPTION,0,0)==1 && basis_tick(h));
        TestLine *a = p.shown;
        a->reading++;
        assert(canvas_input(h,gen,65540,0,CANVAS_SWITCH,0,0)==1);
        p.refused = 1;
        p.calls = 0;
        assert(!basis_tick(h) && h->base == 1 && p.shown == a && !p.freed && !p.candidate);
        assert(!a->tree && !a->graph && p.pool[2]->tree && p.pool[2]->graph);
        verify_line(&p,0);
        if (recover) {
            p.refused = p.calls = 0;
            assert(basis_tick(h) && p.shown == p.pool[2] && !p.freed && !a->tree && !a->graph);
            assert(basis_replace(h,&q.host,320,480,1));
            paper_detach(&p);
            assert(p.freed == 1 && p.pool[1] == a && !p.pool[2]);
            assert(basis_tick(&q.host) && q.shown->id == 1 && q.shown != a && q.shown->unit == 0x4e59);
            assert(canvas_input(&q.host,gen,65540,0,CANVAS_SWITCH,0,0)==-1);
            assert(basis_close(&q.host));
            paper_detach(&q);
            assert(q.freed == 1);
        } else {
            assert(basis_close(h));
            paper_detach(&p);
        }
        assert(p.freed == 1 && p.pool[1] == a && a->reading && a->unit == 0x7532);
        a->reading--;
        collect_line(&p,a);
        assert(p.freed == 2);
        printf("CanvasPool %d rejected=1 old=2 new=%d clean=1\n",recover,q.freed);
    }
}

typedef struct {
    Paper paper;
    double width, scale;
    int resizing;
} CaptionGrid;

static int apply_caption_grid(void *context, const CanvasBatch *batch) {
    CaptionGrid *grid = context;
    Paper *p = &grid->paper;
    CanvasCaption c = batch->caption;
    assert(!p->candidate && c.paragraph > 0 && c.paragraph <= p->measured);
    p->candidate = p->pool[c.paragraph];
    assert(p->candidate && p->candidate->graph && p->candidate->unit == 0x7532);
    if (c.label) assert(c.label == c.paragraph && p->candidate->tree);
    double s = grid->scale, w = round(grid->width*s)/s;
    double x = fmin(16,fmax(0,w-32));
    assert(c.frame.x == x && c.frame.width == fmin(w,32));
    assert(c.frame.y == 488 && c.frame.height == 32);
    if (grid->resizing) {
        assert(batch->count == 2);
        for (int i = 0; i < 2; ++i) {
            const CanvasSurface *b = &batch->items[i];
            assert(b->content_width == w && b->scale == s);
            assert(b->frame.x == 0 && b->frame.width == w && b->frame.height == 160);
            assert(b->frame.y == (i ? 304 : 48));
            assert(b->damage_count == 1 && b->damage[0].width == 256 && b->damage[0].height == 160);
            assert(b->paragraph == (i ? 0 : c.paragraph));
        }
    }
    if (p->refused) {
        p->candidate = NULL;
        return 0;
    }
    return publish_line(p,batch);
}

static void caption_resize_boundaries(void) {
    for (int mode=0; mode<5; ++mode) for (size_t j=0; j<sizeof caption_grids/sizeof *caption_grids; ++j) {
        const double *row = caption_grids[j];
        CaptionGrid grid = {.width=320, .scale=row[1]};
        Paper *p = &grid.paper;
        paper_init(p);
        BasisHost *h = &p->host;
        h->context = &grid;
        h->apply_canvas = apply_caption_grid;
        assert(basis_open(h,320,480,grid.scale));
        assert(canvas_input(h,h->generation,CANVAS_CHART,0,CANVAS_CAPTION,0,0)==1 && basis_tick(h));
        TestLine *a = p->shown;
        a->reading++;
        if (mode == 4) {
            assert(canvas_input(h,h->generation,65540,0,CANVAS_REBIND,0,0)==1 && basis_tick(h));
        }
        if (mode != 0) {
            int tag = mode == 4 ? 131076 : 65540;
            assert(canvas_input(h,h->generation,tag,0,CANVAS_DROP_LABEL,0,0)==1);
            if (mode == 3) {
                p->refused = 1;
                assert(!basis_tick(h) && p->shown == a);
                p->refused = 0;
            }
            if (mode != 2) assert(basis_tick(h));
        }
        uint32_t base = h->base;
        grid.resizing = basis_viewport(h,row[0],480,row[2]);
        assert(grid.resizing == (row[0]*row[2] >= .5) && h->base == base);
        if (grid.resizing) {
            grid.width = row[0];
            grid.scale = row[2];
        }
        assert(basis_tick(h) && basis_tick(h));
        assert(h->base == base + (grid.resizing || mode == 2));
        assert((p->shown != NULL) == (mode == 0));
        verify_line(p,0);
        printf("ChartBounds caption %d %zu %u\n", mode,j,h->base);
        assert(basis_close(h));
        paper_detach(p);
        assert(p->pool[1] == a && a->reading == 1 && p->freed == p->measured-1);
        a->reading--;
        collect_line(p,a);
        assert(p->freed == p->measured);
    }
}
