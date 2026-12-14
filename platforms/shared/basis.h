#ifndef BASIS_H
#define BASIS_H
#include "abi.h"
#include "editor.h"
#include "canvas.h"

// Slot 1 owns slots 2 and 3. Only read slots whose bit is set in changed.
typedef enum BasisSlot { BASIS_COLUMN = 1, BASIS_LABEL = 2, BASIS_BUTTON = 3 } BasisSlot;
typedef enum BasisEvent { BASIS_PRESS = 1, BASIS_CANCEL, BASIS_TINT, BASIS_CAPTION,
    BASIS_REBIND, BASIS_HIDE, BASIS_SHOW, BASIS_REORDER, BASIS_REMOVEBUTTON, BASIS_SHARE,
    BASIS_REMOVELABEL } BasisEvent;
typedef enum BasisCommand { BASIS_VIEW = 1, BASIS_INK, BASIS_STRUCTURE } BasisCommand;
enum {
    BASIS_BUILDS, BASIS_INPUTS, BASIS_TEXT_READS, BASIS_COLOR_READS, BASIS_SOLVES,
    BASIS_HITS, BASIS_MISSES, BASIS_BOXES, BASIS_COMMANDS, BASIS_BYTES, BASIS_COMMITS,
    BASIS_SCOPES, BASIS_EFFECTS, BASIS_EDGES, BASIS_NODES, BASIS_PENDING, BASIS_QUEUED,
    BASIS_STAT_COUNT
};
typedef struct {
    double x, y, width, height;
    int32_t paragraph;
} BasisView;
typedef struct {
    // The resulting topology is valid even for a pure property update.
    uint32_t button_tag;
    int structure, label, hidden, reverse, shared;
    uint32_t changed;
    int ink_changed, tinted;
    BasisView views[4];
} BasisBatch;

typedef struct BasisHost {
    void *context;
    BasisShape (*measure)(void *, const uint16_t *, int32_t, double);
    BasisRichMeasure rich;
    void (*release)(void *, int32_t);
    // Verify all platform references before changing any UI. Copy retained data.
    // A failed apply must restore any partial writes before returning 0.
    int (*apply)(void *, const BasisBatch *);
    // Set exactly one apply callback for the selected application root.
    int (*apply_editors)(void *, const EditorBatch *);
    int (*apply_canvas)(void *, const CanvasBatch *);
    // Required to enable captions. Positive = graph acquires this ID.
    // Negative = the same graph drained its last reference to -ID.
    void (*canvas_hold)(void *, int32_t);
    // Optional. Called once after a successful interactive dismissal.
    void (*feedback)(void *);
    EditorNavigation navigation;
    EditorOrder editors;
    EditorPicture picture;
    CanvasGeometry canvases;
    int windowed, toolbar, rich_title;
    // Optional transport, defaults to basis_commit.
    int (*submit)(void *, const uint8_t *, int32_t);
    int32_t instance;
    uint32_t generation, sequence, base, last_scroll;
    uint32_t button_tag;
    int label, hidden, reverse, shared, button_framed;
    struct BasisHost *next;
} BasisHost;

// An intervening edit or move does not change the native viewport.
static inline int editor_offset_applies(const BasisHost *host, const EditorBatch *batch) {
    return batch->correct_offset && host->last_scroll <= batch->offset_sequence;
}

// All entries and callbacks execute serially on the UI thread.
// The host and context remain valid from open through close.
int basis_open(BasisHost *host, double width, double height, double scale);
// Replacement transfers logical ownership to a fresh, unregistered host.
// The caller detaches the previous views and releases their display holds.
int basis_replace(BasisHost *old, BasisHost *next, double width, double height, double scale);
int basis_viewport(BasisHost *host, double width, double height, double scale);
// Insets and docked keyboard overlap share the outer viewport's logical units.
int basis_editor_viewport(BasisHost *host, double width, double height, double scale,
                          double left, double top, double right, double bottom, double keyboard);
int basis_press(BasisHost *host);
// Delayed control callbacks must include the captured slot generation.
// basis_send_from is for an immediate event with a checked host and sequence.
int basis_send_tagged(BasisHost *host, uint32_t generation, uint32_t sequence,
                      uint32_t tag, BasisEvent kind, const uint16_t *text, int32_t units);
int basis_send_from(BasisHost *host, uint32_t generation, uint32_t sequence,
                    BasisEvent kind, const uint16_t *text, int32_t units);
int basis_send(BasisHost *host, BasisEvent kind, const uint16_t *text, int32_t units);
// Synchronous submit callback. May only be called from the installed table.
int basis_commit(void *context, const uint8_t *bytes, int32_t length);
int basis_tick(BasisHost *host);
int basis_close(BasisHost *host);
int basis_decode(const BasisHost *host, const uint8_t *bytes, int32_t length, BasisBatch *batch);
#endif
