#ifndef EDITOR_H
#define EDITOR_H
#include <stdint.h>
#include <string.h>

// Version 2 under the common event and frame headers. UI-thread calls only.
// Bounded active controls. All string lengths and ranges are UTF-16.
enum { EDITOR_ROWS = 64, EDITOR_UNITS = 256 };
typedef enum EditorEvent { EDITOR_SNAPSHOT = 1, EDITOR_MOVE, EDITOR_SCROLL,
    EDITOR_DOWN, EDITOR_CANCEL, EDITOR_RELEASE, EDITOR_BACKGROUND, EDITOR_FOREGROUND,
    EDITOR_ACCENT, EDITOR_DARK, EDITOR_LIGHT, EDITOR_ACTIVATE, EDITOR_FONTSCALE,
    EDITOR_REQUEST, EDITOR_DECODED } EditorEvent;
typedef enum EditorCommand { EDITOR_ORDER = 1, EDITOR_BOX, EDITOR_VALUE, EDITOR_WINDOW, EDITOR_TOOLBAR,
    EDITOR_ILLUSTRATION } EditorCommand;
typedef struct {
    int32_t version, start, end, marked_start, marked_end, focused, units;
    uint16_t text[EDITOR_UNITS];
} EditorValue;
typedef struct {
    int32_t key, tag;
} EditorIdentity;
typedef struct {
    int32_t count;
    EditorIdentity rows[EDITOR_ROWS];
} EditorOrder;
typedef struct {
    double x, y, width, height, content_width, content_height;
    int changed;
} EditorBox;
typedef struct {
    EditorBox box;
    int has_value;
    EditorValue value;
} EditorChange;
// The title and preview share a snapped edge. The foreground is coincident
// with the preview. A changed toolbar with flags == 0 removes all three.
enum { TOOLBAR_PRESENT = 1, TOOLBAR_PRESSED = 2, TOOLBAR_ACCENT = 4, TOOLBAR_DARK = 8 };
typedef struct {
    int changed, flags;
    int32_t paragraph, permille;
    double x, y, split, right, bottom;
} EditorToolbar;
typedef struct {
    int changed;
    // A zero size releases the slot. A zero tag retains its logical
    // resource off screen. A zero token denotes an explicit placeholder.
    int32_t tag, token;
    double y, width, height;
} EditorPicture;
typedef struct {
    EditorPicture picture;
    EditorToolbar toolbar;
    EditorOrder order;
    int reordered;
    EditorBox column;
    // Only present on installation or explicit anchor correction. Do not
    // set a system offset on ordinary scroll frames.
    int correct_offset;
    uint32_t offset_sequence;
    double offset;
    // Changes indexed by position in the resulting order. Identify the
    // control by order.rows[i].tag, never by the position itself.
    EditorChange changes[EDITOR_ROWS];
} EditorBatch;

static inline int editor_text_differs(const EditorValue *a, const EditorValue *b) {
    return a->units != b->units || memcmp(a->text, b->text, (size_t)a->units * sizeof(uint16_t));
}

static inline int editor_selection_differs(const EditorValue *a, const EditorValue *b) {
    return a->start != b->start || a->end != b->end;
}

// Recheck at the actual control write, after any callbacks inside submit.
// Pass NULL only for new controls. A newer native snapshot is already on
// screen and will reach the business state through the queued event.
static inline int editor_value_applies(const EditorChange *change, const EditorValue *live) {
    const EditorValue *v = &change->value;
    return change->has_value && (!live || (live->version == v->version && live->marked_start < 0 &&
        (editor_text_differs(live, v) || editor_selection_differs(live, v))));
}

struct BasisHost;
int editor_decode(const struct BasisHost *, const uint8_t *, int32_t, EditorBatch *);
int editor_valid(const EditorValue *);
int editor_scroll(struct BasisHost *, uint32_t generation, double offset);
// Capture the host identity and first article row at request time.
// Start uses EDITOR_REQUEST and 0,0. EDITOR_DECODED reports the pixel
// dimensions at logical scale 1 or the pair 0,0 for a failed decode.
// Run only on the UI thread outside the synchronous commit callback.
int editor_picture(struct BasisHost *, int32_t instance, uint32_t generation,
                   int32_t tag, EditorEvent kind, int32_t request, int32_t width, int32_t height);
// Pass the generation and incarnation captured by the native control.
// Use tag zero and no payload for document toolbar events.
// FontScale carries system scale in thousandths (500..4000) in destination.
// Snapshot accepts a value, move accepts a zero-based destination instead.
int editor_send(struct BasisHost *, uint32_t generation, int32_t tag, EditorEvent,
                const EditorValue *value, int32_t destination);

// Additional basis_stat fields. Per-row offsets are relative to the business
// order, which can differ from the last confirmed order after rejection.
enum {
    EDITOR_MOUNTS = 17, EDITOR_BATCHES, EDITOR_REORDERS, EDITOR_SUBSCRIBERS,
    EDITOR_COUNT, EDITOR_PENDING, EDITOR_RETRY,
    EDITOR_SPLICES, EDITOR_SETS, EDITOR_REPLACES, EDITOR_CLEARS, EDITOR_REFUSED,
    EDITOR_DISPOSALS, EDITOR_PARENT_EMPTY, EDITOR_FRAMES, EDITOR_SHOWN,
    EDITOR_PENDING_WRITES, EDITOR_STATS,
    EDITOR_INDEXED = EDITOR_STATS, EDITOR_PROBES, EDITOR_PROJECTED, EDITOR_PEAK_ROWS,
    EDITOR_PEAK_NODES, EDITOR_GAPS, EDITOR_FIRST,
    EDITOR_WIDTH_READS, EDITOR_WIDTH_UPDATES, EDITOR_WINDOW_STATS,
    EDITOR_ACTIONS = EDITOR_WINDOW_STATS, EDITOR_BACKGROUND_READS, EDITOR_PRESS_READS,
    EDITOR_PENDING_IMAGE, EDITOR_WANTED_IMAGE,
    EDITOR_ROW = 1000, EDITOR_STRIDE = 512
};
enum {
    EDITOR_KEY, EDITOR_TAG, EDITOR_SCOPE_INDEX, EDITOR_SCOPE_GEN, EDITOR_NODE_INDEX,
    EDITOR_NODE_GEN, EDITOR_VERSION, EDITOR_START, EDITOR_END, EDITOR_MARKED_START,
    EDITOR_MARKED_END, EDITOR_FOCUSED, EDITOR_LENGTH, EDITOR_TEXT
};
#endif
