#ifndef BASIS_CANVAS_H
#define BASIS_CANVAS_H
#include <stdint.h>

struct BasisHost;
typedef enum CanvasInput { CANVAS_DOWN = 1, CANVAS_MOVE, CANVAS_UP, CANVAS_CANCEL,
    CANVAS_GREY, CANVAS_RED, CANVAS_BLUE, CANVAS_UNDO, CANVAS_LOST,
    CANVAS_ADJUST, CANVAS_ERASE, CANVAS_REMOVE_CHART } CanvasInput;
enum { CANVAS_CONSUMED = 1, CANVAS_CAPTURED = 2, CANVAS_PREVENT_PARENT = 4 };
enum { CANVAS_CHART = 65538, CANVAS_BOARD = 65539, CANVAS_MAX_DAMAGE = 64, CANVAS_MAX_OPS = 192 };
enum {
    CANVAS_CALLS = 17, CANVAS_POINTERS, CANVAS_CAPTURES, CANVAS_LISTENERS,
    CANVAS_NODES, CANVAS_RETIRED, CANVAS_VALUE, CANVAS_DOWNS, CANVAS_MOVES,
    CANVAS_UPS, CANVAS_CANCELS, CANVAS_SHAPES, CANVAS_ENTERS, CANVAS_LEAVES,
    CANVAS_Q, CANVAS_STOPS, CANVAS_RED_X, CANVAS_RED_Y, CANVAS_BLUE_X, CANVAS_BLUE_Y,
    CANVAS_REMOVED, CANVAS_STAT_COUNT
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
// Header word 6 carries flag 0x10000 for a board-only page. A change
// from both surfaces can be a removal alone (no display list).
typedef struct { int count, board_only; CanvasSurface items[2]; } CanvasBatch;
typedef struct { CanvasRect frame[2]; double width, height, scale; } CanvasGeometry;
int canvas_decode(const struct BasisHost *, const uint8_t *, int32_t, CanvasBatch *);
// Returns -1 for a stale/invalid callback, otherwise the three response bits.
// x and y are in each surface's 256 x 160 local reference space. Board actions
// GREY through LOST and REMOVE_CHART take pointer, x and y all zero.
// ADJUST/ERASE target 1 (P/red) or 2 (Q/blue) in the pointer field.
// ADJUST moves one axis by ±16 chart units (vertical) or ±8 board units.
// ERASE removes the specified visible board shape, with x = y = 0.
int canvas_input(struct BasisHost *, uint32_t generation, int32_t tag, int32_t pointer,
                 CanvasInput kind, double x, double y);
#endif
