#ifndef EDITOR_H
#define EDITOR_H
#include <stdint.h>

// Version 2 under the common event and frame headers. UI-thread calls only.
// Bounded, fully mounted lists. All string lengths and ranges are UTF-16.
enum { EDITOR_ROWS = 64, EDITOR_UNITS = 256 };
typedef enum EditorEvent { EDITOR_SNAPSHOT = 1, EDITOR_MOVE } EditorEvent;
typedef enum EditorCommand { EDITOR_ORDER = 1, EDITOR_BOX, EDITOR_VALUE } EditorCommand;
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
typedef struct {
    EditorOrder order;
    int reordered;
    EditorBox column;
    // Changes indexed by position in the resulting order. Identify the
    // control by order.rows[i].tag, never by the position itself.
    EditorChange changes[EDITOR_ROWS];
} EditorBatch;

// Recheck at the actual control write, after any callbacks inside submit.
// Pass NULL only for new controls. A newer native snapshot is already on
// screen and will reach the business state through the queued event.
static inline int editor_value_applies(const EditorChange *change, const EditorValue *live) {
    return change->has_value && (!live || live->version == change->value.version);
}

struct BasisHost;
int editor_decode(const struct BasisHost *, const uint8_t *, int32_t, EditorBatch *);
int editor_valid(const EditorValue *);
// Pass the generation and incarnation captured by the native control.
// Snapshot accepts a value, move accepts a zero-based destination instead.
int editor_send(struct BasisHost *, uint32_t generation, int32_t tag, EditorEvent,
                const EditorValue *value, int32_t destination);

// Additional basis_stat fields. Per-row offsets are relative to the business
// order, which can differ from the last confirmed order after rejection.
enum {
    EDITOR_MOUNTS = 17, EDITOR_BATCHES, EDITOR_REORDERS, EDITOR_SUBSCRIBERS,
    EDITOR_COUNT, EDITOR_PENDING, EDITOR_RETRY,
    EDITOR_SPLICES, EDITOR_SETS, EDITOR_REPLACES, EDITOR_CLEARS, EDITOR_REFUSED,
    EDITOR_DISPOSALS, EDITOR_PARENT_EMPTY, EDITOR_FRAMES, EDITOR_SHOWN, EDITOR_STATS,
    EDITOR_ROW = 1000, EDITOR_STRIDE = 512
};
enum {
    EDITOR_KEY, EDITOR_TAG, EDITOR_SCOPE_INDEX, EDITOR_SCOPE_GEN, EDITOR_NODE_INDEX,
    EDITOR_NODE_GEN, EDITOR_VERSION, EDITOR_START, EDITOR_END, EDITOR_MARKED_START,
    EDITOR_MARKED_END, EDITOR_FOCUSED, EDITOR_LENGTH, EDITOR_TEXT
};
#endif
