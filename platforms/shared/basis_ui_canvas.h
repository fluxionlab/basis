#ifndef BASIS_UI_CANVAS_H
#define BASIS_UI_CANVAS_H

#include "basis_text_pool.h"

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define BASIS_LOCUS_WIRE_MAGIC 0x5344434CU
#define BASIS_LOCUS_WIRE_VERSION 1
#define BASIS_LOCUS_WIRE_HEADER_BYTES 24U
#define BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED 1
#define BASIS_UI_CANVAS_MAX_DIM_PX 16384

typedef enum basis_locus_err {
  BASIS_LOCUS_OK = 0,
  BASIS_LOCUS_ERR_INVALID_ARG = -1,
  BASIS_LOCUS_ERR_BAD_ALIGNMENT = -2,
  BASIS_LOCUS_ERR_TRUNCATED = -3,
  BASIS_LOCUS_ERR_BAD_MAGIC = -4,
  BASIS_LOCUS_ERR_UNSUPPORTED_VERSION = -5,
  BASIS_LOCUS_ERR_LENGTH_MISMATCH = -6,
  BASIS_LOCUS_ERR_INVALID_FLAGS = -7,
  BASIS_LOCUS_ERR_INVALID_PAYLOAD = -8,
  BASIS_LOCUS_ERR_UNBALANCED_STACK = -9,
  BASIS_LOCUS_ERR_UNAUTHORIZED_TEXT = -10,
  BASIS_LOCUS_ERR_OOM = -11
} basis_locus_err_t;

typedef enum basis_locus_op_kind {
  BASIS_LOCUS_OP_PUSH_TRANSFORM = 1,
  BASIS_LOCUS_OP_POP_TRANSFORM = 2,
  BASIS_LOCUS_OP_PUSH_CLIP_RECT = 3,
  BASIS_LOCUS_OP_PUSH_CLIP_ROUNDED_RECT = 4,
  BASIS_LOCUS_OP_PUSH_CLIP_PATH = 5,
  BASIS_LOCUS_OP_POP_CLIP = 6,
  BASIS_LOCUS_OP_PUSH_OPACITY_LAYER = 7,
  BASIS_LOCUS_OP_POP_OPACITY_LAYER = 8,
  BASIS_LOCUS_OP_DRAW_RECT_FILL = 9,
  BASIS_LOCUS_OP_DRAW_RECT_STROKE = 10,
  BASIS_LOCUS_OP_DRAW_ROUNDED_RECT_FILL = 11,
  BASIS_LOCUS_OP_DRAW_ROUNDED_RECT_STROKE = 12,
  BASIS_LOCUS_OP_DRAW_BOX_SHADOW = 13,
  BASIS_LOCUS_OP_DRAW_PATH_FILL = 14,
  BASIS_LOCUS_OP_DRAW_PATH_STROKE = 15,
  BASIS_LOCUS_OP_DRAW_TEXT_RUN = 16,
  BASIS_LOCUS_OP_DRAW_IMAGE = 17
} basis_locus_op_kind_t;

typedef struct basis_locus_header {
  uint32_t magic;
  int32_t version;
  int32_t damage_count;
  int32_t command_count;
  int32_t byte_length;
  int32_t flags;
} basis_locus_header_t;

typedef struct basis_locus_rect {
  double x;
  double y;
  double width;
  double height;
} basis_locus_rect_t;

typedef struct basis_locus_radii {
  double tl_x;
  double tl_y;
  double tr_x;
  double tr_y;
  double br_x;
  double br_y;
  double bl_x;
  double bl_y;
} basis_locus_radii_t;

typedef struct basis_locus_transform {
  double a;
  double b;
  double c;
  double d;
  double e;
  double f;
} basis_locus_transform_t;

typedef struct basis_locus_color {
  double r;
  double g;
  double b;
  double a;
} basis_locus_color_t;

/*
 * Persistent straight-RGBA8 software backing store for deterministic `@locus`
 * wire v1 rendering and exact physical damage-set-union incremental replay (`D-04`).
 */
typedef struct basis_ui_canvas_backing {
  int32_t width;
  int32_t height;
  double scale;
  uint8_t *pixels;
  size_t byte_length;
} basis_ui_canvas_backing_t;

/*
 * Strictly validates an 8-byte aligned `@locus` wire v1 frame payload:
 * - magic/version/alignment/length/flags (0 or WIRE_FLAG_PIXEL_SNAPPED)
 * - finite damage rects, exact command record lengths & field ranges
 * - balanced transform/clip/opacity stacks and zero trailing bytes
 * - every DrawTextRun(shaped_text > 0) ID belongs to strictly ascending `active_text_ids_le`.
 * An empty payload (`wire_len == 0`) is valid (syncs active_text_ids without repainting).
 */
int32_t basis_locus_wire_validate(
    const uint8_t *wire,
    size_t wire_len,
    const uint8_t *active_text_ids_le,
    int32_t active_text_count,
    basis_locus_header_t *out_header);

/*
 * Streaming validated decoder cursor for `@locus` wire v1 frames.
 * Shared across C11, iOS (`CGBitmapContext`), and Android (`Bitmap`+`Canvas`)
 * hosts so no platform duplicates binary wire parsing (`D-04`).
 */
typedef struct basis_locus_wire_cursor {
  const uint8_t *wire;
  size_t wire_len;
  size_t offset;
  basis_locus_header_t header;
  int32_t damage_index;
  int32_t cmd_index;
} basis_locus_wire_cursor_t;

typedef struct basis_locus_cmd {
  basis_locus_op_kind_t op;
  basis_locus_rect_t rect;
  basis_locus_radii_t radii;
  basis_locus_transform_t transform;
  double opacity;
  int32_t has_color;
  basis_locus_color_t color;
  double stroke_width;
  double stroke_miter;
  int32_t stroke_cap;
  int32_t stroke_join;
  int32_t stroke_align;
  int32_t shaped_text_id;
  int32_t image_id;
  int32_t image_fit;
  int32_t has_source_rect;
  basis_locus_rect_t source_rect;
  int32_t path_fill_rule;
  const uint8_t *path_cmds_bytes;
  size_t path_cmds_bytes_len;
  int32_t path_cmd_count;
} basis_locus_cmd_t;

typedef struct basis_locus_path_cmd {
  int32_t tag; /* 0=MoveTo, 1=LineTo, 2=QuadTo, 3=CubicTo, 4=Close */
  double pts[6];
} basis_locus_path_cmd_t;

/* Initializes a validated streaming cursor over `@locus` wire v1 bytes. */
int32_t basis_locus_wire_cursor_init(
    basis_locus_wire_cursor_t *cur,
    const uint8_t *wire,
    size_t wire_len);

/* Reads next damage rect. Returns 1 if decoded, 0 when all damage rects read, <0 on error. */
int32_t basis_locus_wire_next_damage(
    basis_locus_wire_cursor_t *cur,
    basis_locus_rect_t *out_rect);

/* Reads next drawing command. Returns 1 if decoded, 0 at end, <0 on error. */
int32_t basis_locus_wire_next_cmd(
    basis_locus_wire_cursor_t *cur,
    basis_locus_cmd_t *out_cmd);

/* Reads next vector path command from a decoded `basis_locus_cmd_t`. */
int32_t basis_locus_path_next_cmd(
    const uint8_t *path_cmds_bytes,
    size_t path_cmds_bytes_len,
    size_t *offset,
    basis_locus_path_cmd_t *out_cmd);

/*
 * Single authoritative physical backing dimension computation (`[1, BASIS_UI_CANVAS_MAX_DIM_PX]`).
 * Returns 1 and writes `*out_w`, `*out_h`, and optional `*out_scale` on success.
 * Returns 0 if the scaled physical width/height overflows to non-finite or exceeds
 * `BASIS_UI_CANVAS_MAX_DIM_PX` (zero undefined float-to-int conversions).
 */
int32_t basis_ui_canvas_compute_backing_size(
    double logical_width,
    double logical_height,
    double scale,
    int32_t *out_w,
    int32_t *out_h,
    double *out_scale);

/* Backing store lifecycle and pixel operations (matching `src/ui/canvas_raster.mbt`). */
basis_ui_canvas_backing_t *basis_ui_canvas_backing_create(
    double logical_width,
    double logical_height,
    double scale);
void basis_ui_canvas_backing_destroy(basis_ui_canvas_backing_t *backing);
void basis_ui_canvas_backing_clear_all(basis_ui_canvas_backing_t *backing);
void basis_ui_canvas_backing_clear_rect_px(
    basis_ui_canvas_backing_t *backing,
    int32_t x0,
    int32_t y0,
    int32_t x1,
    int32_t y1);

typedef struct basis_ui_rgba8_image_view {
  int32_t width;
  int32_t height;
  const uint8_t *pixels; /* straight RGBA8, byte_len == width * height * 4 */
} basis_ui_rgba8_image_view_t;

typedef int32_t (*basis_ui_image_resolver_fn)(
    void *context,
    int32_t image_id,
    basis_ui_rgba8_image_view_t *out_image);

/*
 * Decodes and replays a validated `@locus` wire v1 frame onto `backing` using
 * exact physical damage-rect set-union clear and single-pass masked replay.
 * When `pool != NULL`, exercises Party 4 `begin_draw_flight`/`end_draw_flight`
 * around every `DrawTextRun(shaped_text > 0)`.
 * When `resolve_image != NULL`, renders `DrawImage` commands by resolving
 * `image_id` to straight RGBA8 pixel buffers.
 * Returns 1 on success, 0 on malformed wire payload.
 */
int32_t basis_ui_canvas_backing_apply_wire_with_images(
    basis_ui_canvas_backing_t *backing,
    const uint8_t *wire,
    size_t wire_len,
    int32_t full_redraw,
    basis_text_pool_t *pool,
    basis_ui_image_resolver_fn resolve_image,
    void *resolve_context);

int32_t basis_ui_canvas_backing_apply_wire(
    basis_ui_canvas_backing_t *backing,
    const uint8_t *wire,
    size_t wire_len,
    int32_t full_redraw,
    basis_text_pool_t *pool);

/* Reads packed RGBA8 (`0xRRGGBBAA`) at physical pixel `(px, py)` (0 if out of bounds). */
uint32_t basis_ui_canvas_backing_pixel_rgba(
    const basis_ui_canvas_backing_t *backing,
    int32_t px,
    int32_t py);

/* Samples packed RGBA8 (`0xRRGGBBAA`) at logical coordinates `(lx, ly)`. */
uint32_t basis_ui_canvas_backing_sample_logical_rgba(
    const basis_ui_canvas_backing_t *backing,
    double lx,
    double ly);

/* Counts mismatched RGBA pixels between two backing stores (0 == bit-exact match). */
int32_t basis_ui_canvas_backing_diff_pixels(
    const basis_ui_canvas_backing_t *a,
    const basis_ui_canvas_backing_t *b);

/* Deterministic 64-bit FNV-1a hash of the backing pixel buffer. */
uint64_t basis_ui_canvas_backing_hash_fnv1a(const basis_ui_canvas_backing_t *backing);

#ifdef __cplusplus
}
#endif

#endif /* BASIS_UI_CANVAS_H */
