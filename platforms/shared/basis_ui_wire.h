#ifndef BASIS_UI_WIRE_H
#define BASIS_UI_WIRE_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define BASIS_UI_DOWNLINK_MAGIC 0x55534142U
#define BASIS_UI_UPLINK_MAGIC 0x45554142U
#define BASIS_UI_PROTOCOL_VERSION 1
#define BASIS_UI_HEADER_BYTES 32U
#define BASIS_UI_RECORD_HEADER_BYTES 8U
#define BASIS_UI_FLAG_FULL_SYNC 1
#define BASIS_UI_MAX_ALIGNED_LEN 0x7ffffff8U
#define BASIS_UI_MAX_SHAPED_TEXT_ID 2147483647

#define BASIS_UI_BOX_STYLE_FLAG_POINTER_EVENTS 1
#define BASIS_UI_BOX_STYLE_FLAG_CLIPS_TO_BOUNDS 2
#define BASIS_UI_BOX_STYLE_FLAG_BLOCKS_POINTER_EVENTS 4
#define BASIS_UI_BOX_STYLE_FLAG_DISABLED 8
#define BASIS_UI_BOX_STYLE_FLAG_HIDDEN 16
#define BASIS_UI_BOX_STYLE_FLAG_HAS_EXT 32
#define BASIS_UI_BOX_STYLE_FLAGS_VALID_MASK 63

#define BASIS_UI_SCROLL_FLAG_APPLY_OFFSET_CORRECTION 1
#define BASIS_UI_SCROLL_FLAG_HORIZONTAL_ENABLED 2
#define BASIS_UI_SCROLL_FLAG_VERTICAL_ENABLED 4
#define BASIS_UI_SCROLL_FLAGS_VALID_MASK 7

#define BASIS_UI_SCROLL_EVENT_FLAG_DRAGGING 1
#define BASIS_UI_SCROLL_EVENT_FLAG_DECELERATING 2
#define BASIS_UI_SCROLL_EVENT_FLAGS_VALID_MASK 3

#define BASIS_UI_TEXT_INPUT_FLAG_FOCUSED 1
#define BASIS_UI_TEXT_INPUT_FLAG_MULTILINE 2
#define BASIS_UI_TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION 4
#define BASIS_UI_TEXT_INPUT_FLAG_EDITABLE 8
#define BASIS_UI_TEXT_INPUT_FLAG_SECURE 16
#define BASIS_UI_TEXT_INPUT_FLAG_AUTOCORRECT 32
#define BASIS_UI_TEXT_INPUT_FLAGS_VALID_MASK 63

#define BASIS_UI_MAX_IMAGE_ID 2147483647
#define BASIS_UI_MAX_IMAGE_DIM 16384
#define BASIS_UI_IMAGE_FORMAT_RGBA8 1
#define BASIS_UI_IMAGE_FORMAT_PNG 2

#define BASIS_UI_TEXT_INPUT_EVENT_FLAG_FOCUSED 1
#define BASIS_UI_TEXT_INPUT_EVENT_FLAGS_VALID_MASK 1

#define BASIS_UI_MAX_FONT_SCALE 8.0

#define BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE 1
#define BASIS_UI_NAV_FLAG_RESTORE_FOCUS 2
#define BASIS_UI_NAV_FLAG_SHEET_OPEN 4
#define BASIS_UI_NAV_FLAGS_VALID_MASK 7

#define BASIS_UI_CANVAS_FLAG_FULL_REDRAW 1
#define BASIS_UI_CANVAS_FLAGS_VALID_MASK 1

#define BASIS_UI_CANVAS_A11Y_ACTION_ACTIVATE 1
#define BASIS_UI_CANVAS_A11Y_ACTION_INCREMENT 2
#define BASIS_UI_CANVAS_A11Y_ACTION_DECREMENT 4
#define BASIS_UI_CANVAS_A11Y_ACTION_DELETE 8
#define BASIS_UI_CANVAS_A11Y_ACTIONS_VALID_MASK 15

#define BASIS_UI_CANVAS_POINTER_DOWN 1
#define BASIS_UI_CANVAS_POINTER_MOVE 2
#define BASIS_UI_CANVAS_POINTER_UP 3
#define BASIS_UI_CANVAS_POINTER_CANCEL 4

#define BASIS_UI_CANVAS_ARBITRATION_CONSUMED 1
#define BASIS_UI_CANVAS_ARBITRATION_CAPTURED 2
#define BASIS_UI_CANVAS_ARBITRATION_PREVENT_PARENT 4

typedef enum basis_ui_wire_err {
  BASIS_UI_WIRE_OK = 0,
  BASIS_UI_WIRE_ERR_INVALID_ARG = -1,
  BASIS_UI_WIRE_ERR_TOO_SHORT = -2,
  BASIS_UI_WIRE_ERR_BAD_ALIGNMENT = -3,
  BASIS_UI_WIRE_ERR_BAD_MAGIC = -4,
  BASIS_UI_WIRE_ERR_UNSUPPORTED_VERSION = -5,
  BASIS_UI_WIRE_ERR_LENGTH_MISMATCH = -6,
  BASIS_UI_WIRE_ERR_INVALID_HEADER = -7,
  BASIS_UI_WIRE_ERR_UNKNOWN_OPCODE = -8,
  BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED = -9,
  BASIS_UI_WIRE_ERR_RECORD_TRUNCATED = -10,
  BASIS_UI_WIRE_ERR_INVALID_PAYLOAD = -11,
  BASIS_UI_WIRE_ERR_INVALID_UTF16 = -12,
  BASIS_UI_WIRE_ERR_OP_COUNT_MISMATCH = -13,
  BASIS_UI_WIRE_ERR_INVALID_OP_ORDER = -14,
  BASIS_UI_WIRE_ERR_BUFFER_TOO_SMALL = -15
} basis_ui_wire_err_t;

typedef enum basis_ui_view_kind {
  BASIS_UI_VIEW_COLUMN = 1,
  BASIS_UI_VIEW_ROW = 2,
  BASIS_UI_VIEW_STACK = 3,
  BASIS_UI_VIEW_BOX = 4,
  BASIS_UI_VIEW_TEXT = 5,
  BASIS_UI_VIEW_BUTTON = 6,
  BASIS_UI_VIEW_IMAGE = 7,
  BASIS_UI_VIEW_SCROLL_VIEW = 8,
  BASIS_UI_VIEW_TEXT_FIELD = 9,
  BASIS_UI_VIEW_MULTILINE_TEXT_FIELD = 10,
  BASIS_UI_VIEW_NAVIGATION_STACK = 11,
  BASIS_UI_VIEW_BOTTOM_SHEET = 12,
  BASIS_UI_VIEW_CANVAS_VIEW = 13,
  BASIS_UI_VIEW_MODAL_DIALOG = 14,
  BASIS_UI_VIEW_PRESSABLE = 15
} basis_ui_view_kind_t;

typedef enum basis_ui_a11y_role {
  BASIS_UI_A11Y_NONE = 0,
  BASIS_UI_A11Y_GROUP = 1,
  BASIS_UI_A11Y_TEXT = 2,
  BASIS_UI_A11Y_BUTTON = 3,
  BASIS_UI_A11Y_IMAGE = 4,
  BASIS_UI_A11Y_HEADER = 5,
  BASIS_UI_A11Y_TEXT_FIELD = 6,
  BASIS_UI_A11Y_SCROLL_AREA = 7,
  BASIS_UI_A11Y_CANVAS = 8,
  BASIS_UI_A11Y_ADJUSTABLE = 9,
  BASIS_UI_A11Y_SHEET = 10,
  BASIS_UI_A11Y_DIALOG = 11,
  BASIS_UI_A11Y_ALERT = 12
} basis_ui_a11y_role_t;

typedef enum basis_ui_autofill_kind {
  BASIS_UI_AUTOFILL_NONE = 0,
  BASIS_UI_AUTOFILL_ONE_TIME_CODE = 1,
  BASIS_UI_AUTOFILL_USERNAME = 2,
  BASIS_UI_AUTOFILL_PASSWORD = 3,
  BASIS_UI_AUTOFILL_EMAIL = 4
} basis_ui_autofill_kind_t;

typedef enum basis_ui_keyboard_type {
  BASIS_UI_KEYBOARD_DEFAULT = 0,
  BASIS_UI_KEYBOARD_EMAIL = 1,
  BASIS_UI_KEYBOARD_NUMBER = 2,
  BASIS_UI_KEYBOARD_DECIMAL = 3,
  BASIS_UI_KEYBOARD_PHONE = 4,
  BASIS_UI_KEYBOARD_URL = 5
} basis_ui_keyboard_type_t;

typedef enum basis_ui_return_key_type {
  BASIS_UI_RETURN_KEY_DEFAULT = 0,
  BASIS_UI_RETURN_KEY_DONE = 1,
  BASIS_UI_RETURN_KEY_GO = 2,
  BASIS_UI_RETURN_KEY_NEXT = 3,
  BASIS_UI_RETURN_KEY_SEARCH = 4,
  BASIS_UI_RETURN_KEY_SEND = 5
} basis_ui_return_key_type_t;

typedef enum basis_ui_image_format {
  BASIS_UI_IMAGE_FMT_RGBA8 = 1,
  BASIS_UI_IMAGE_FMT_PNG = 2
} basis_ui_image_format_t;

typedef enum basis_ui_haptic_kind {
  BASIS_UI_HAPTIC_NONE = 0,
  BASIS_UI_HAPTIC_LIGHT = 1,
  BASIS_UI_HAPTIC_MEDIUM = 2,
  BASIS_UI_HAPTIC_HEAVY = 3,
  BASIS_UI_HAPTIC_SELECTION = 4,
  BASIS_UI_HAPTIC_SUCCESS = 5,
  BASIS_UI_HAPTIC_WARNING = 6,
  BASIS_UI_HAPTIC_ERROR = 7
} basis_ui_haptic_kind_t;

typedef enum basis_ui_nav_tx_phase {
  BASIS_UI_NAV_TX_START = 1,
  BASIS_UI_NAV_TX_PROGRESS = 2,
  BASIS_UI_NAV_TX_CANCEL = 3,
  BASIS_UI_NAV_TX_COMMIT = 4
} basis_ui_nav_tx_phase_t;

typedef enum basis_ui_canvas_a11y_action {
  BASIS_UI_CANVAS_ACTION_ACTIVATE = 1,
  BASIS_UI_CANVAS_ACTION_INCREMENT = 2,
  BASIS_UI_CANVAS_ACTION_DECREMENT = 3,
  BASIS_UI_CANVAS_ACTION_DELETE = 4
} basis_ui_canvas_a11y_action_t;

typedef enum basis_ui_downlink_opcode {
  BASIS_UI_OP_CREATE_VIEW = 1,
  BASIS_UI_OP_INSERT_CHILD = 2,
  BASIS_UI_OP_REMOVE_CHILD = 3,
  BASIS_UI_OP_REORDER_CHILDREN = 4,
  BASIS_UI_OP_SET_LAYOUT_FRAME = 5,
  BASIS_UI_OP_SET_BOX_STYLE = 6,
  BASIS_UI_OP_SET_SHAPED_TEXT = 7,
  BASIS_UI_OP_SET_IMAGE = 8,
  BASIS_UI_OP_DESTROY_VIEW = 9,
  BASIS_UI_OP_SET_SCROLL_PROPS = 10,
  BASIS_UI_OP_SET_TEXT_INPUT_PROPS = 11,
  BASIS_UI_OP_SET_NAV_OVERLAY_PROPS = 12,
  BASIS_UI_OP_SET_CANVAS_FRAME = 13,
  BASIS_UI_OP_SET_CANVAS_A11Y_NODES = 14,
  BASIS_UI_OP_TRIGGER_HAPTIC = 15,
  BASIS_UI_OP_REGISTER_IMAGE = 16,
  BASIS_UI_OP_UNREGISTER_IMAGE = 17
} basis_ui_downlink_opcode_t;

typedef enum basis_ui_uplink_kind {
  BASIS_UI_UPLINK_PRESS = 1,
  BASIS_UI_UPLINK_POINTER_DOWN = 2,
  BASIS_UI_UPLINK_POINTER_UP = 3,
  BASIS_UI_UPLINK_POINTER_CANCEL = 4,
  BASIS_UI_UPLINK_IMAGE_LOADED = 5,
  BASIS_UI_UPLINK_IMAGE_FAILED = 6,
  BASIS_UI_UPLINK_ENVIRONMENT_CHANGED = 7,
  BASIS_UI_UPLINK_SCROLL_CHANGED = 8,
  BASIS_UI_UPLINK_TEXT_INPUT_SNAPSHOT = 9,
  BASIS_UI_UPLINK_TEXT_INPUT_FOCUS = 10,
  BASIS_UI_UPLINK_NAV_TRANSACTION = 11,
  BASIS_UI_UPLINK_CANVAS_A11Y_ACTION = 12,
  BASIS_UI_UPLINK_CANVAS_BACKING_LOST = 13,
  BASIS_UI_UPLINK_TEXT_INPUT_SUBMIT = 14
} basis_ui_uplink_kind_t;

typedef struct basis_ui_frame_header {
  int32_t host_gen;
  int32_t frame_seq;
  int32_t base_seq;
  int32_t op_count;
  int32_t flags;
  uint32_t total_bytes;
} basis_ui_frame_header_t;

typedef struct basis_ui_downlink_op {
  basis_ui_downlink_opcode_t opcode;
  int32_t view_id;
  int32_t parent_id;
  int32_t child_id;
  int32_t index;
  basis_ui_view_kind_t view_kind;
  /* ReorderChildren slice (little-endian int32 array in frame buffer). */
  const uint8_t *child_ids_le;
  int32_t child_count;
  /* SetLayoutFrame */
  double x;
  double y;
  double width;
  double height;
  /* SetBoxStyle */
  uint32_t bg_rgba;
  uint32_t border_rgba;
  basis_ui_a11y_role_t a11y_role;
  int32_t box_style_flags;
  double border_width;
  double corner_radius;
  double opacity;
  double hit_slop_top;
  double hit_slop_left;
  double hit_slop_bottom;
  double hit_slop_right;
  double pressed_opacity;
  const uint8_t *test_id_utf16le_bytes;
  int32_t test_id_utf16_units;
  /* SetShapedText */
  int32_t shaped_text_id;
  uint32_t text_rgba;
  double font_size;
  /* SetImage */
  int32_t request_id;
  uint32_t tint_rgba;
  /* SetScrollProps */
  int32_t scroll_flags;
  double content_width;
  double content_height;
  double offset_x;
  double offset_y;
  /* SetTextInputProps */
  int32_t basis_version;
  int32_t sel_start;
  int32_t sel_end;
  int32_t marked_start;
  int32_t marked_end;
  int32_t input_flags;
  basis_ui_autofill_kind_t autofill_kind;
  basis_ui_keyboard_type_t keyboard_type;
  basis_ui_return_key_type_t return_key_type;
  /* UTF-16LE string slice in frame buffer (for a11y_label, text, or image source). */
  const uint8_t *utf16le_bytes;
  int32_t utf16_units;
  /* Secondary UTF-16LE string slice in frame buffer (placeholder for SetTextInputProps). */
  const uint8_t *placeholder_utf16le_bytes;
  int32_t placeholder_utf16_units;
  /* SetNavOverlayProps */
  int32_t nav_active_page_view_id;
  int32_t nav_transaction_id;
  int32_t nav_flags;
  double nav_progress;
  /* SetCanvasFrame */
  int32_t canvas_flags;
  double canvas_logical_width;
  double canvas_logical_height;
  double canvas_scale;
  const uint8_t *canvas_active_text_ids_le;
  int32_t canvas_active_text_count;
  const uint8_t *canvas_wire_bytes;
  int32_t canvas_wire_len;
  /* SetCanvasA11yNodes (borrowed validated slice inside frame buffer) */
  const uint8_t *canvas_a11y_nodes_bytes;
  size_t canvas_a11y_nodes_bytes_len;
  int32_t canvas_a11y_node_count;
  /* TriggerHaptic */
  basis_ui_haptic_kind_t haptic_kind;
  int32_t haptic_seq;
  /* RegisterImage / UnregisterImage */
  int32_t image_id;
  basis_ui_image_format_t image_format;
  int32_t image_width;
  int32_t image_height;
  const uint8_t *image_payload_bytes;
  int32_t image_payload_len;
} basis_ui_downlink_op_t;

typedef struct basis_ui_canvas_a11y_node_view {
  int32_t item_id;
  basis_ui_a11y_role_t role;
  int32_t actions_mask;
  double x;
  double y;
  double width;
  double height;
  const uint8_t *label_utf16le_bytes;
  int32_t label_utf16_units;
  const uint8_t *value_utf16le_bytes;
  int32_t value_utf16_units;
} basis_ui_canvas_a11y_node_view_t;

typedef struct basis_ui_wire_cursor {
  const uint8_t *bytes;
  size_t len;
  size_t offset;
  int32_t decoded_ops;
  int32_t last_phase;
  basis_ui_frame_header_t header;
} basis_ui_wire_cursor_t;

typedef struct basis_ui_uplink_event {
  int32_t host_gen;
  int32_t event_seq;
  int32_t view_id;
  basis_ui_uplink_kind_t kind;
  int32_t request_id;
  int32_t dark_mode;
  double x;
  double y;
  double width;
  double height;
  double scale;
  double safe_top;
  double safe_left;
  double safe_bottom;
  double safe_right;
  /* ScrollChanged */
  int32_t scroll_flags;
  double offset_x;
  double offset_y;
  double viewport_w;
  double viewport_h;
  /* TextInputSnapshot / TextInputFocus */
  int32_t input_version;
  int32_t sel_start;
  int32_t sel_end;
  int32_t marked_start;
  int32_t marked_end;
  int32_t input_flags;
  int32_t focused;
  /* Borrowed UTF-16 host-endian slice (for encode) or UTF-16LE byte slice (from decode). */
  const uint16_t *text_utf16;
  const uint8_t *text_utf16le_bytes;
  int32_t text_utf16_units;
  /* EnvironmentChanged extended fields (keyboard_inset >= 0, 0 < font_scale <= 8.0). */
  int32_t has_env_ext;
  double keyboard_inset;
  double font_scale;
  /* NavTransaction */
  basis_ui_nav_tx_phase_t nav_tx_phase;
  int32_t nav_tx_id;
  double nav_tx_progress;
  /* CanvasA11yAction */
  basis_ui_canvas_a11y_action_t canvas_a11y_action;
  int32_t canvas_a11y_item_id;
} basis_ui_uplink_event_t;

/* Little-endian portable readers for validated payload slices. */
uint16_t basis_ui_wire_read_u16_le(const uint8_t *p);
int32_t basis_ui_wire_read_i32_le(const uint8_t *p);
uint32_t basis_ui_wire_read_u32_le(const uint8_t *p);
double basis_ui_wire_read_f64_le(const uint8_t *p);

/* Validates an entire downlink frame (header + every record + phase ordering + op_count). */
int32_t basis_ui_wire_validate_frame(
    const uint8_t *bytes,
    size_t len,
    basis_ui_frame_header_t *out_header);

/* Initializes a streaming cursor over a downlink frame (validates header). */
int32_t basis_ui_wire_cursor_init(
    basis_ui_wire_cursor_t *cur,
    const uint8_t *bytes,
    size_t len);

/*
 * Decodes the next downlink op from `cur`.
 * Returns:
 *   1  if an op was decoded into `out_op`
 *   0  if end-of-frame reached and decoded_ops == header.op_count
 *  <0  basis_ui_wire_err_t on any format/alignment/ordering/UTF-16/range violation
 */
int32_t basis_ui_wire_next_op(
    basis_ui_wire_cursor_t *cur,
    basis_ui_downlink_op_t *out_op);

/*
 * Iterates validated virtual accessibility nodes from a decoded
 * `BASIS_UI_OP_SET_CANVAS_A11Y_NODES` record (`*offset` starts at 0).
 * Returns 1 if a node was decoded, 0 at end, <0 on error.
 */
int32_t basis_ui_wire_next_canvas_a11y_node(
    const uint8_t *bytes,
    size_t len,
    size_t *offset,
    basis_ui_canvas_a11y_node_view_t *out_node);

/* Computes the exact 8-byte aligned encoded size for an uplink event (including variable-length TextInputSnapshot). */
int32_t basis_ui_wire_event_encoded_size(
    const basis_ui_uplink_event_t *ev,
    size_t *out_len);

/* Encodes an uplink event into `buf` (variable length for TextInputSnapshot, 8-byte aligned). */
int32_t basis_ui_wire_encode_event(
    const basis_ui_uplink_event_t *ev,
    uint8_t *buf,
    size_t buf_cap,
    size_t *out_len);

/* Decodes and strictly validates an uplink event packet. */
int32_t basis_ui_wire_decode_event(
    const uint8_t *bytes,
    size_t len,
    basis_ui_uplink_event_t *out_ev);

const char *basis_ui_view_kind_name(basis_ui_view_kind_t kind);
const char *basis_ui_a11y_role_name(basis_ui_a11y_role_t role);
const char *basis_ui_autofill_kind_name(basis_ui_autofill_kind_t kind);
const char *basis_ui_haptic_kind_name(basis_ui_haptic_kind_t kind);

/* Saturating uplink event sequence allocator: increments up to INT32_MAX without signed overflow. */
static inline int32_t basis_ui_next_event_seq(int32_t *counter) {
  int32_t seq = *counter;
  if (*counter < INT32_MAX) {
    *counter += 1;
  }
  return seq;
}

#ifdef __cplusplus
}
#endif

#endif /* BASIS_UI_WIRE_H */
