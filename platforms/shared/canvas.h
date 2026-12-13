#ifndef BASIS_CANVAS_H
#define BASIS_CANVAS_H
#include <stdint.h>

struct BasisHost;
typedef enum CanvasInput { CANVAS_DOWN = 1, CANVAS_MOVE, CANVAS_UP, CANVAS_CANCEL,
    CANVAS_GREY, CANVAS_RED, CANVAS_BLUE, CANVAS_UNDO, CANVAS_LOST } CanvasInput;
enum { CANVAS_CONSUMED = 1, CANVAS_CAPTURED = 2, CANVAS_PREVENT_PARENT = 4 };
enum { CANVAS_CHART = 65538, CANVAS_BOARD = 65539, CANVAS_MAX_DAMAGE = 64, CANVAS_MAX_OPS = 192 };
enum {
    CANVAS_CALLS = 17, CANVAS_POINTERS, CANVAS_CAPTURES, CANVAS_LISTENERS,
    CANVAS_NODES, CANVAS_RETIRED, CANVAS_VALUE, CANVAS_DOWNS, CANVAS_MOVES,
    CANVAS_UPS, CANVAS_CANCELS, CANVAS_SHAPES, CANVAS_ENTERS, CANVAS_LEAVES, CANVAS_STAT_COUNT
};
typedef struct { double x, y, width, height; } CanvasRect;
typedef struct { CanvasRect rect; uint32_t rgba; } CanvasFill;
// Borrowed only during apply_canvas. Fills are in paint order with translations
// resolved. Clip to the union of damage and clear it before playing any fills.
typedef struct {
    int32_t tag, damage_count, op_count, fill_count;
    double content_width, content_height, scale;
    CanvasRect frame;
    CanvasRect damage[CANVAS_MAX_DAMAGE];
    CanvasFill fills[CANVAS_MAX_OPS];
} CanvasSurface;
typedef struct { int count; CanvasSurface items[2]; } CanvasBatch;
typedef struct { CanvasRect frame[2]; double width, height, scale; } CanvasGeometry;
int canvas_decode(const struct BasisHost *, const uint8_t *, int32_t, CanvasBatch *);
// Returns -1 for a stale/invalid callback, otherwise the three response bits.
// x and y are in each surface's 256 x 160 local reference space. Board actions
// GREY through LOST take pointer, x and y all zero.
int canvas_input(struct BasisHost *, uint32_t generation, int32_t tag, int32_t pointer,
                 CanvasInput kind, double x, double y);
#endif
