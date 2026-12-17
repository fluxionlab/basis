#include "basis_ui_canvas.h"

#include <limits.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>

_Static_assert(sizeof(double) == 8, "IEEE-754 binary64 required");

static uint32_t read_u32_le(const uint8_t *p) {
  return (uint32_t)p[0] |
         ((uint32_t)p[1] << 8) |
         ((uint32_t)p[2] << 16) |
         ((uint32_t)p[3] << 24);
}

static int32_t read_i32_le(const uint8_t *p) {
  uint32_t u = read_u32_le(p);
  int32_t v;
  memcpy(&v, &u, sizeof(v));
  return v;
}

static double read_f64_le(const uint8_t *p) {
  uint64_t lo = (uint64_t)read_u32_le(p);
  uint64_t hi = (uint64_t)read_u32_le(p + 4);
  uint64_t bits = lo | (hi << 32);
  double v;
  memcpy(&v, &bits, sizeof(v));
  return v;
}

static int is_finite_f64(double v) {
  return isfinite(v) ? 1 : 0;
}

static int32_t clamp_i32(int32_t v, int32_t lo, int32_t hi) {
  if (v < lo) {
    return lo;
  }
  if (v > hi) {
    return hi;
  }
  return v;
}

static int32_t max_i32(int32_t a, int32_t b) {
  return a > b ? a : b;
}

static int32_t min_i32(int32_t a, int32_t b) {
  return a < b ? a : b;
}

static double min_f64(double a, double b) {
  return a < b ? a : b;
}

static double max_f64(double a, double b) {
  return a > b ? a : b;
}

/*
 * Saturation bounds for physical-pixel coordinate conversion:
 * Backing stores are capped at `BASIS_UI_CANVAS_MAX_DIM_PX` (16384).
 * Saturating coordinates to `[-100000, 100000]` and stroke width to `[1, 32768]`
 * keeps all off-screen edges strictly outside `[0, 16384]` even after `± sw`
 * arithmetic while eliminating all float-cast-overflow and signed-integer-overflow UB.
 */
#define BASIS_UI_CANVAS_COORD_CLAMP 100000
#define BASIS_UI_CANVAS_STROKE_CLAMP 32768

static int32_t clamp_double_to_i32(double v, int32_t lo, int32_t hi) {
  if (isnan(v) || v <= (double)lo) {
    return lo;
  }
  if (v >= (double)hi) {
    return hi;
  }
  return (int32_t)v;
}

static int32_t sat_floor_i32(double v, int32_t lo, int32_t hi) {
  if (isnan(v) || v <= (double)lo) {
    return lo;
  }
  if (v >= (double)hi) {
    return hi;
  }
  return clamp_double_to_i32(floor(v), lo, hi);
}

static int32_t sat_ceil_i32(double v, int32_t lo, int32_t hi) {
  if (isnan(v) || v <= (double)lo) {
    return lo;
  }
  if (v >= (double)hi) {
    return hi;
  }
  return clamp_double_to_i32(ceil(v), lo, hi);
}

static int32_t sat_round_i32(double v, int32_t lo, int32_t hi) {
  if (isnan(v) || v <= (double)lo) {
    return lo;
  }
  if (v >= (double)hi) {
    return hi;
  }
  return clamp_double_to_i32(round(v), lo, hi);
}

static double mul_zero_safe(double coef, double val) {
  if (isnan(coef) || isnan(val)) {
    return NAN;
  }
  if (coef == 0.0 || val == 0.0) {
    return 0.0;
  }
  return coef * val;
}

typedef struct locus_bounds {
  double min_x;
  double min_y;
  double max_x;
  double max_y;
  int has_bounds;
} locus_bounds_t;

static int binary_search_sorted_i32_le(
    const uint8_t *ids_le,
    int32_t count,
    int32_t target) {
  if (ids_le == NULL || count <= 0) {
    return 0;
  }
  int32_t lo = 0;
  int32_t hi = count - 1;
  while (lo <= hi) {
    int32_t mid = lo + (hi - lo) / 2;
    int32_t v = read_i32_le(ids_le + (size_t)mid * 4U);
    if (v == target) {
      return 1;
    }
    if (v < target) {
      lo = mid + 1;
    } else {
      hi = mid - 1;
    }
  }
  return 0;
}

static int parse_rect(
    const uint8_t *p,
    size_t remaining,
    basis_locus_rect_t *out,
    size_t *consumed) {
  if (remaining < 32U) {
    return 0;
  }
  double x = read_f64_le(p + 0);
  double y = read_f64_le(p + 8);
  double w = read_f64_le(p + 16);
  double h = read_f64_le(p + 24);
  if (!is_finite_f64(x) || !is_finite_f64(y) ||
      !is_finite_f64(w) || w < 0.0 ||
      !is_finite_f64(h) || h < 0.0 ||
      !is_finite_f64(x + w) || !is_finite_f64(y + h)) {
    return 0;
  }
  if (out != NULL) {
    out->x = x;
    out->y = y;
    out->width = w;
    out->height = h;
  }
  if (consumed != NULL) {
    *consumed = 32U;
  }
  return 1;
}

static int parse_corner_radii(
    const uint8_t *p,
    size_t remaining,
    basis_locus_radii_t *out,
    size_t *consumed) {
  if (remaining < 64U) {
    return 0;
  }
  double vals[8];
  for (int i = 0; i < 8; i++) {
    vals[i] = read_f64_le(p + (size_t)i * 8U);
    if (!is_finite_f64(vals[i]) || vals[i] < 0.0) {
      return 0;
    }
  }
  for (int i = 0; i < 4; i++) {
    double rx = vals[i * 2];
    double ry = vals[i * 2 + 1];
    if ((rx == 0.0) != (ry == 0.0)) {
      return 0;
    }
  }
  if (out != NULL) {
    out->tl_x = vals[0];
    out->tl_y = vals[1];
    out->tr_x = vals[2];
    out->tr_y = vals[3];
    out->br_x = vals[4];
    out->br_y = vals[5];
    out->bl_x = vals[6];
    out->bl_y = vals[7];
  }
  if (consumed != NULL) {
    *consumed = 64U;
  }
  return 1;
}

static int parse_rounded_rect(
    const uint8_t *p,
    size_t remaining,
    basis_locus_rect_t *out_rect,
    basis_locus_radii_t *out_radii,
    size_t *consumed) {
  basis_locus_rect_t r;
  basis_locus_radii_t rad;
  size_t c1 = 0, c2 = 0;
  if (!parse_rect(p, remaining, &r, &c1) ||
      !parse_corner_radii(p + c1, remaining - c1, &rad, &c2)) {
    return 0;
  }
  if (out_rect != NULL) {
    *out_rect = r;
  }
  if (out_radii != NULL) {
    *out_radii = rad;
  }
  if (consumed != NULL) {
    *consumed = c1 + c2;
  }
  return 1;
}

static int parse_color(
    const uint8_t *p,
    size_t remaining,
    basis_locus_color_t *out,
    size_t *consumed) {
  if (remaining < 32U) {
    return 0;
  }
  double r = read_f64_le(p + 0);
  double g = read_f64_le(p + 8);
  double b = read_f64_le(p + 16);
  double a = read_f64_le(p + 24);
  if (!is_finite_f64(r) || r < 0.0 || r > 1.0 ||
      !is_finite_f64(g) || g < 0.0 || g > 1.0 ||
      !is_finite_f64(b) || b < 0.0 || b > 1.0 ||
      !is_finite_f64(a) || a < 0.0 || a > 1.0) {
    return 0;
  }
  if (out != NULL) {
    out->r = r;
    out->g = g;
    out->b = b;
    out->a = a;
  }
  if (consumed != NULL) {
    *consumed = 32U;
  }
  return 1;
}

static int parse_paint(
    const uint8_t *p,
    size_t remaining,
    int *out_has_color,
    basis_locus_color_t *out_color,
    size_t *consumed) {
  if (remaining < 8U) {
    return 0;
  }
  int32_t kind = read_i32_le(p + 0);
  int32_t aux = read_i32_le(p + 4);
  size_t off = 8U;
  if (out_has_color != NULL) {
    *out_has_color = 0;
  }
  switch (kind) {
    case 0: /* Paint::None */
      if (aux != 0) {
        return 0;
      }
      break;
    case 1: { /* Paint::Solid */
      if (aux != 0) {
        return 0;
      }
      size_t cc = 0;
      basis_locus_color_t c;
      if (!parse_color(p + off, remaining - off, &c, &cc)) {
        return 0;
      }
      off += cc;
      if (out_has_color != NULL) {
        *out_has_color = 1;
      }
      if (out_color != NULL) {
        *out_color = c;
      }
      break;
    }
    case 2: { /* Paint::LinearGradient */
      if (aux < 0 || remaining - off < 32U) {
        return 0;
      }
      for (int i = 0; i < 4; i++) {
        if (!is_finite_f64(read_f64_le(p + off + (size_t)i * 8U))) {
          return 0;
        }
      }
      off += 32U;
      if ((size_t)aux > (remaining - off) / 40U) {
        return 0;
      }
      for (int32_t i = 0; i < aux; i++) {
        double stop_off = read_f64_le(p + off);
        if (!is_finite_f64(stop_off) || stop_off < 0.0 || stop_off > 1.0) {
          return 0;
        }
        off += 8U;
        size_t cc = 0;
        basis_locus_color_t c;
        if (!parse_color(p + off, remaining - off, &c, &cc)) {
          return 0;
        }
        off += cc;
        if (i == 0) {
          if (out_has_color != NULL) {
            *out_has_color = 1;
          }
          if (out_color != NULL) {
            *out_color = c;
          }
        }
      }
      break;
    }
    case 3: { /* Paint::RadialGradient */
      if (aux < 0 || remaining - off < 24U) {
        return 0;
      }
      double cx = read_f64_le(p + off + 0);
      double cy = read_f64_le(p + off + 8);
      double rad = read_f64_le(p + off + 16);
      if (!is_finite_f64(cx) || !is_finite_f64(cy) || !is_finite_f64(rad) || rad < 0.0) {
        return 0;
      }
      off += 24U;
      if ((size_t)aux > (remaining - off) / 40U) {
        return 0;
      }
      for (int32_t i = 0; i < aux; i++) {
        double stop_off = read_f64_le(p + off);
        if (!is_finite_f64(stop_off) || stop_off < 0.0 || stop_off > 1.0) {
          return 0;
        }
        off += 8U;
        size_t cc = 0;
        basis_locus_color_t c;
        if (!parse_color(p + off, remaining - off, &c, &cc)) {
          return 0;
        }
        off += cc;
        if (i == 0) {
          if (out_has_color != NULL) {
            *out_has_color = 1;
          }
          if (out_color != NULL) {
            *out_color = c;
          }
        }
      }
      break;
    }
    default:
      return 0;
  }
  if (consumed != NULL) {
    *consumed = off;
  }
  return 1;
}

static int parse_stroke(
    const uint8_t *p,
    size_t remaining,
    double *out_width,
    int *out_has_color,
    basis_locus_color_t *out_color,
    size_t *consumed) {
  if (remaining < 32U) {
    return 0;
  }
  double width = read_f64_le(p + 0);
  double miter = read_f64_le(p + 8);
  int32_t cap = read_i32_le(p + 16);
  int32_t join = read_i32_le(p + 20);
  int32_t align = read_i32_le(p + 24);
  int32_t pad = read_i32_le(p + 28);
  if (!is_finite_f64(width) || width < 0.0 ||
      !is_finite_f64(miter) || miter < 0.0 ||
      cap < 0 || cap > 2 ||
      join < 0 || join > 2 ||
      align < 0 || align > 2 ||
      pad != 0) {
    return 0;
  }
  size_t pc = 0;
  if (!parse_paint(p + 32U, remaining - 32U, out_has_color, out_color, &pc)) {
    return 0;
  }
  if (out_width != NULL) {
    *out_width = width;
  }
  if (consumed != NULL) {
    *consumed = 32U + pc;
  }
  return 1;
}

static int parse_vector_path(
    const uint8_t *p,
    size_t remaining,
    locus_bounds_t *out_bounds,
    size_t *consumed) {
  if (remaining < 8U) {
    return 0;
  }
  int32_t fill_rule = read_i32_le(p + 0);
  int32_t cmd_count = read_i32_le(p + 4);
  if ((fill_rule != 0 && fill_rule != 1) || cmd_count < 0) {
    return 0;
  }
  size_t off = 8U;
  int have_pt = 0;
  double min_x = 0.0, min_y = 0.0, max_x = 0.0, max_y = 0.0;
  for (int32_t i = 0; i < cmd_count; i++) {
    if (remaining - off < 8U) {
      return 0;
    }
    int32_t tag = read_i32_le(p + off + 0);
    int32_t pad = read_i32_le(p + off + 4);
    if (pad != 0) {
      return 0;
    }
    off += 8U;
    int pts = 0;
    switch (tag) {
      case 0: /* MoveTo */
      case 1: /* LineTo */
        pts = 1;
        break;
      case 2: /* QuadTo */
        pts = 2;
        break;
      case 3: /* CubicTo */
        pts = 3;
        break;
      case 4: /* Close */
        pts = 0;
        break;
      default:
        return 0;
    }
    size_t need = (size_t)pts * 16U;
    if (remaining - off < need) {
      return 0;
    }
    for (int j = 0; j < pts; j++) {
      double px = read_f64_le(p + off + 0);
      double py = read_f64_le(p + off + 8);
      if (!is_finite_f64(px) || !is_finite_f64(py)) {
        return 0;
      }
      if (!have_pt) {
        min_x = max_x = px;
        min_y = max_y = py;
        have_pt = 1;
      } else {
        if (px < min_x) {
          min_x = px;
        }
        if (py < min_y) {
          min_y = py;
        }
        if (px > max_x) {
          max_x = px;
        }
        if (py > max_y) {
          max_y = py;
        }
      }
      off += 16U;
    }
  }
  if (out_bounds != NULL) {
    out_bounds->min_x = min_x;
    out_bounds->min_y = min_y;
    out_bounds->max_x = max_x;
    out_bounds->max_y = max_y;
    out_bounds->has_bounds = have_pt;
  }
  if (consumed != NULL) {
    *consumed = off;
  }
  return 1;
}

static int32_t validate_locus_wire_internal(
    const uint8_t *wire,
    size_t wire_len,
    const uint8_t *active_text_ids_le,
    int32_t active_text_count,
    int check_text_membership,
    basis_locus_header_t *out_header) {
  if (out_header != NULL) {
    memset(out_header, 0, sizeof(*out_header));
  }
  if (check_text_membership &&
      (active_text_count < 0 || (active_text_count > 0 && active_text_ids_le == NULL))) {
    return BASIS_LOCUS_ERR_INVALID_ARG;
  }
  if (wire_len == 0U) {
    return BASIS_LOCUS_OK;
  }
  if (wire == NULL) {
    return BASIS_LOCUS_ERR_INVALID_ARG;
  }
  if (wire_len < BASIS_LOCUS_WIRE_HEADER_BYTES || (wire_len & 7U) != 0U) {
    return BASIS_LOCUS_ERR_BAD_ALIGNMENT;
  }
  uint32_t magic = read_u32_le(wire + 0);
  if (magic != BASIS_LOCUS_WIRE_MAGIC) {
    return BASIS_LOCUS_ERR_BAD_MAGIC;
  }
  int32_t version = read_i32_le(wire + 4);
  if (version != BASIS_LOCUS_WIRE_VERSION) {
    return BASIS_LOCUS_ERR_UNSUPPORTED_VERSION;
  }
  int32_t damage_count = read_i32_le(wire + 8);
  int32_t command_count = read_i32_le(wire + 12);
  int32_t byte_length = read_i32_le(wire + 16);
  int32_t flags = read_i32_le(wire + 20);
  if (damage_count < 0 || command_count < 0) {
    return BASIS_LOCUS_ERR_INVALID_PAYLOAD;
  }
  if (byte_length < 0 || (size_t)byte_length != wire_len) {
    return BASIS_LOCUS_ERR_LENGTH_MISMATCH;
  }
  if ((flags & ~BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED) != 0) {
    return BASIS_LOCUS_ERR_INVALID_FLAGS;
  }

  size_t cursor = BASIS_LOCUS_WIRE_HEADER_BYTES;
  if ((size_t)damage_count > (wire_len - cursor) / 32U) {
    return BASIS_LOCUS_ERR_TRUNCATED;
  }
  for (int32_t i = 0; i < damage_count; i++) {
    size_t c = 0;
    if (!parse_rect(wire + cursor, wire_len - cursor, NULL, &c)) {
      return BASIS_LOCUS_ERR_INVALID_PAYLOAD;
    }
    cursor += c;
  }

  /* Stack kinds: 1 = Transform, 2 = Clip, 3 = OpacityLayer */
  uint8_t inline_stack[64];
  uint8_t *stack = inline_stack;
  size_t stack_len = 0;
  size_t stack_cap = sizeof(inline_stack);
  int32_t rc = BASIS_LOCUS_OK;

  for (int32_t i = 0; i < command_count; i++) {
    if (wire_len - cursor < 8U) {
      rc = BASIS_LOCUS_ERR_TRUNCATED;
      goto done;
    }
    int32_t op = read_i32_le(wire + cursor + 0);
    int32_t rec_bytes_i32 = read_i32_le(wire + cursor + 4);
    if (rec_bytes_i32 < 8 || (rec_bytes_i32 & 7) != 0 ||
        (size_t)rec_bytes_i32 > wire_len - cursor) {
      rc = BASIS_LOCUS_ERR_INVALID_PAYLOAD;
      goto done;
    }
    size_t rec_bytes = (size_t)rec_bytes_i32;
    const uint8_t *payload = wire + cursor + 8U;
    size_t payload_len = rec_bytes - 8U;
    uint8_t push_kind = 0;
    uint8_t pop_kind = 0;

    switch (op) {
      case BASIS_LOCUS_OP_PUSH_TRANSFORM: {
        if (rec_bytes != 56U) {
          rc = BASIS_LOCUS_ERR_LENGTH_MISMATCH;
          goto done;
        }
        for (int j = 0; j < 6; j++) {
          if (!is_finite_f64(read_f64_le(payload + (size_t)j * 8U))) {
            rc = BASIS_LOCUS_ERR_INVALID_PAYLOAD;
            goto done;
          }
        }
        push_kind = 1;
        break;
      }
      case BASIS_LOCUS_OP_POP_TRANSFORM:
        if (rec_bytes != 8U) {
          rc = BASIS_LOCUS_ERR_LENGTH_MISMATCH;
          goto done;
        }
        pop_kind = 1;
        break;
      case BASIS_LOCUS_OP_PUSH_CLIP_RECT: {
        size_t c = 0;
        if (rec_bytes != 40U || !parse_rect(payload, payload_len, NULL, &c) || c != payload_len) {
          rc = BASIS_LOCUS_ERR_INVALID_PAYLOAD;
          goto done;
        }
        push_kind = 2;
        break;
      }
      case BASIS_LOCUS_OP_PUSH_CLIP_ROUNDED_RECT: {
        size_t c = 0;
        if (rec_bytes != 104U ||
            !parse_rounded_rect(payload, payload_len, NULL, NULL, &c) ||
            c != payload_len) {
          rc = BASIS_LOCUS_ERR_INVALID_PAYLOAD;
          goto done;
        }
        push_kind = 2;
        break;
      }
      case BASIS_LOCUS_OP_PUSH_CLIP_PATH: {
        size_t c = 0;
        if (!parse_vector_path(payload, payload_len, NULL, &c) || c != payload_len) {
          rc = BASIS_LOCUS_ERR_INVALID_PAYLOAD;
          goto done;
        }
        push_kind = 2;
        break;
      }
      case BASIS_LOCUS_OP_POP_CLIP:
        if (rec_bytes != 8U) {
          rc = BASIS_LOCUS_ERR_LENGTH_MISMATCH;
          goto done;
        }
        pop_kind = 2;
        break;
      case BASIS_LOCUS_OP_PUSH_OPACITY_LAYER: {
        if (rec_bytes != 56U) {
          rc = BASIS_LOCUS_ERR_LENGTH_MISMATCH;
          goto done;
        }
        double opacity = read_f64_le(payload + 0);
        size_t c = 0;
        if (!is_finite_f64(opacity) || opacity < 0.0 || opacity > 1.0 ||
            !parse_rect(payload + 8U, payload_len - 8U, NULL, &c)) {
          rc = BASIS_LOCUS_ERR_INVALID_PAYLOAD;
          goto done;
        }
        int32_t blend = read_i32_le(payload + 40U);
        int32_t pad = read_i32_le(payload + 44U);
        if (blend < 0 || blend > 9 || pad != 0) {
          rc = BASIS_LOCUS_ERR_INVALID_PAYLOAD;
          goto done;
        }
        push_kind = 3;
        break;
      }
      case BASIS_LOCUS_OP_POP_OPACITY_LAYER:
        if (rec_bytes != 8U) {
          rc = BASIS_LOCUS_ERR_LENGTH_MISMATCH;
          goto done;
        }
        pop_kind = 3;
        break;
      case BASIS_LOCUS_OP_DRAW_RECT_FILL: {
        size_t c1 = 0, c2 = 0;
        if (!parse_rect(payload, payload_len, NULL, &c1) ||
            !parse_paint(payload + c1, payload_len - c1, NULL, NULL, &c2) ||
            c1 + c2 != payload_len) {
          rc = BASIS_LOCUS_ERR_INVALID_PAYLOAD;
          goto done;
        }
        break;
      }
      case BASIS_LOCUS_OP_DRAW_RECT_STROKE: {
        size_t c1 = 0, c2 = 0;
        if (!parse_rect(payload, payload_len, NULL, &c1) ||
            !parse_stroke(payload + c1, payload_len - c1, NULL, NULL, NULL, &c2) ||
            c1 + c2 != payload_len) {
          rc = BASIS_LOCUS_ERR_INVALID_PAYLOAD;
          goto done;
        }
        break;
      }
      case BASIS_LOCUS_OP_DRAW_ROUNDED_RECT_FILL: {
        size_t c1 = 0, c2 = 0;
        if (!parse_rounded_rect(payload, payload_len, NULL, NULL, &c1) ||
            !parse_paint(payload + c1, payload_len - c1, NULL, NULL, &c2) ||
            c1 + c2 != payload_len) {
          rc = BASIS_LOCUS_ERR_INVALID_PAYLOAD;
          goto done;
        }
        break;
      }
      case BASIS_LOCUS_OP_DRAW_ROUNDED_RECT_STROKE: {
        size_t c1 = 0, c2 = 0;
        if (!parse_rounded_rect(payload, payload_len, NULL, NULL, &c1) ||
            !parse_stroke(payload + c1, payload_len - c1, NULL, NULL, NULL, &c2) ||
            c1 + c2 != payload_len) {
          rc = BASIS_LOCUS_ERR_INVALID_PAYLOAD;
          goto done;
        }
        break;
      }
      case BASIS_LOCUS_OP_DRAW_BOX_SHADOW: {
        if (rec_bytes != 176U) {
          rc = BASIS_LOCUS_ERR_LENGTH_MISMATCH;
          goto done;
        }
        size_t c1 = 0, c2 = 0;
        if (!parse_rounded_rect(payload, payload_len, NULL, NULL, &c1)) {
          rc = BASIS_LOCUS_ERR_INVALID_PAYLOAD;
          goto done;
        }
        double ox = read_f64_le(payload + c1 + 0);
        double oy = read_f64_le(payload + c1 + 8);
        double blur = read_f64_le(payload + c1 + 16);
        double spread = read_f64_le(payload + c1 + 24);
        if (!is_finite_f64(ox) || !is_finite_f64(oy) ||
            !is_finite_f64(blur) || blur < 0.0 || !is_finite_f64(spread) ||
            !parse_color(payload + c1 + 32U, payload_len - c1 - 32U, NULL, &c2)) {
          rc = BASIS_LOCUS_ERR_INVALID_PAYLOAD;
          goto done;
        }
        int32_t inset = read_i32_le(payload + c1 + 64U);
        int32_t pad = read_i32_le(payload + c1 + 68U);
        if ((inset != 0 && inset != 1) || pad != 0) {
          rc = BASIS_LOCUS_ERR_INVALID_PAYLOAD;
          goto done;
        }
        break;
      }
      case BASIS_LOCUS_OP_DRAW_PATH_FILL: {
        size_t c1 = 0, c2 = 0;
        if (!parse_vector_path(payload, payload_len, NULL, &c1) ||
            !parse_paint(payload + c1, payload_len - c1, NULL, NULL, &c2) ||
            c1 + c2 != payload_len) {
          rc = BASIS_LOCUS_ERR_INVALID_PAYLOAD;
          goto done;
        }
        break;
      }
      case BASIS_LOCUS_OP_DRAW_PATH_STROKE: {
        size_t c1 = 0, c2 = 0;
        if (!parse_vector_path(payload, payload_len, NULL, &c1) ||
            !parse_stroke(payload + c1, payload_len - c1, NULL, NULL, NULL, &c2) ||
            c1 + c2 != payload_len) {
          rc = BASIS_LOCUS_ERR_INVALID_PAYLOAD;
          goto done;
        }
        break;
      }
      case BASIS_LOCUS_OP_DRAW_TEXT_RUN: {
        if (rec_bytes != 136U) {
          rc = BASIS_LOCUS_ERR_LENGTH_MISMATCH;
          goto done;
        }
        int32_t shaped_text = read_i32_le(payload + 0);
        int32_t has_baseline = read_i32_le(payload + 4);
        double baseline = read_f64_le(payload + 8);
        if (shaped_text < 0 || shaped_text > BASIS_SHAPED_TEXT_ID_MAX) {
          rc = BASIS_LOCUS_ERR_INVALID_PAYLOAD;
          goto done;
        }
        if (check_text_membership && shaped_text > 0 &&
            !binary_search_sorted_i32_le(active_text_ids_le, active_text_count, shaped_text)) {
          rc = BASIS_LOCUS_ERR_UNAUTHORIZED_TEXT;
          goto done;
        }
        if ((has_baseline != 0 && has_baseline != 1) || !is_finite_f64(baseline)) {
          rc = BASIS_LOCUS_ERR_INVALID_PAYLOAD;
          goto done;
        }
        size_t c1 = 0, c2 = 0, c3 = 0;
        if (!parse_rect(payload + 16U, payload_len - 16U, NULL, &c1) ||
            !parse_color(payload + 48U, payload_len - 48U, NULL, &c2)) {
          rc = BASIS_LOCUS_ERR_INVALID_PAYLOAD;
          goto done;
        }
        int32_t deco = read_i32_le(payload + 80U);
        int32_t has_deco_col = read_i32_le(payload + 84U);
        if (deco < 0 || deco > 3 || (has_deco_col != 0 && has_deco_col != 1) ||
            !parse_color(payload + 88U, payload_len - 88U, NULL, &c3)) {
          rc = BASIS_LOCUS_ERR_INVALID_PAYLOAD;
          goto done;
        }
        double thickness = read_f64_le(payload + 120U);
        if (!is_finite_f64(thickness) || thickness < 0.0) {
          rc = BASIS_LOCUS_ERR_INVALID_PAYLOAD;
          goto done;
        }
        break;
      }
      case BASIS_LOCUS_OP_DRAW_IMAGE: {
        if (rec_bytes != 152U) {
          rc = BASIS_LOCUS_ERR_LENGTH_MISMATCH;
          goto done;
        }
        int32_t image_id = read_i32_le(payload + 0);
        int32_t fit = read_i32_le(payload + 4);
        int32_t has_src = read_i32_le(payload + 8);
        int32_t pad = read_i32_le(payload + 12);
        size_t c1 = 0, c2 = 0, c3 = 0;
        if (image_id < 0 || fit < 0 || fit > 4 ||
            (has_src != 0 && has_src != 1) || pad != 0 ||
            !parse_rect(payload + 16U, payload_len - 16U, NULL, &c1) ||
            !parse_rect(payload + 48U, payload_len - 48U, NULL, &c2) ||
            !parse_corner_radii(payload + 80U, payload_len - 80U, NULL, &c3)) {
          rc = BASIS_LOCUS_ERR_INVALID_PAYLOAD;
          goto done;
        }
        break;
      }
      default:
        rc = BASIS_LOCUS_ERR_INVALID_PAYLOAD;
        goto done;
    }

    if (push_kind != 0) {
      if (stack_len == stack_cap) {
        size_t next_cap = stack_cap * 2U;
        uint8_t *next = (uint8_t *)malloc(next_cap);
        if (next == NULL) {
          rc = BASIS_LOCUS_ERR_OOM;
          goto done;
        }
        memcpy(next, stack, stack_len);
        if (stack != inline_stack) {
          free(stack);
        }
        stack = next;
        stack_cap = next_cap;
      }
      stack[stack_len++] = push_kind;
    } else if (pop_kind != 0) {
      if (stack_len == 0 || stack[stack_len - 1U] != pop_kind) {
        rc = BASIS_LOCUS_ERR_UNBALANCED_STACK;
        goto done;
      }
      stack_len -= 1U;
    }

    cursor += rec_bytes;
  }

  if (cursor != wire_len) {
    rc = BASIS_LOCUS_ERR_INVALID_PAYLOAD;
    goto done;
  }
  if (stack_len != 0) {
    rc = BASIS_LOCUS_ERR_UNBALANCED_STACK;
    goto done;
  }

  if (out_header != NULL) {
    out_header->magic = magic;
    out_header->version = version;
    out_header->damage_count = damage_count;
    out_header->command_count = command_count;
    out_header->byte_length = byte_length;
    out_header->flags = flags;
  }

done:
  if (stack != inline_stack) {
    free(stack);
  }
  return rc;
}

int32_t basis_locus_wire_validate(
    const uint8_t *wire,
    size_t wire_len,
    const uint8_t *active_text_ids_le,
    int32_t active_text_count,
    basis_locus_header_t *out_header) {
  return validate_locus_wire_internal(
      wire, wire_len, active_text_ids_le, active_text_count, 1, out_header);
}

int32_t basis_locus_wire_cursor_init(
    basis_locus_wire_cursor_t *cur,
    const uint8_t *wire,
    size_t wire_len) {
  if (cur == NULL) {
    return BASIS_LOCUS_ERR_INVALID_ARG;
  }
  memset(cur, 0, sizeof(*cur));
  int32_t rc = validate_locus_wire_internal(wire, wire_len, NULL, 0, 0, &cur->header);
  if (rc != BASIS_LOCUS_OK) {
    return rc;
  }
  cur->wire = wire;
  cur->wire_len = wire_len;
  cur->offset = (wire_len == 0U) ? 0U : BASIS_LOCUS_WIRE_HEADER_BYTES;
  cur->damage_index = 0;
  cur->cmd_index = 0;
  return BASIS_LOCUS_OK;
}

int32_t basis_locus_wire_next_damage(
    basis_locus_wire_cursor_t *cur,
    basis_locus_rect_t *out_rect) {
  if (cur == NULL || out_rect == NULL) {
    return BASIS_LOCUS_ERR_INVALID_ARG;
  }
  if (cur->damage_index >= cur->header.damage_count) {
    return 0;
  }
  size_t consumed = 0U;
  if (!parse_rect(cur->wire + cur->offset, cur->wire_len - cur->offset, out_rect, &consumed)) {
    return BASIS_LOCUS_ERR_INVALID_PAYLOAD;
  }
  cur->offset += consumed;
  cur->damage_index += 1;
  return 1;
}

int32_t basis_locus_wire_next_cmd(
    basis_locus_wire_cursor_t *cur,
    basis_locus_cmd_t *out_cmd) {
  if (cur == NULL || out_cmd == NULL) {
    return BASIS_LOCUS_ERR_INVALID_ARG;
  }
  while (cur->damage_index < cur->header.damage_count) {
    basis_locus_rect_t skip;
    int32_t drc = basis_locus_wire_next_damage(cur, &skip);
    if (drc != 1) {
      return drc < 0 ? drc : BASIS_LOCUS_ERR_INVALID_PAYLOAD;
    }
  }
  if (cur->cmd_index >= cur->header.command_count) {
    return 0;
  }
  if (cur->wire_len - cur->offset < 8U) {
    return BASIS_LOCUS_ERR_TRUNCATED;
  }
  int32_t op_i32 = read_i32_le(cur->wire + cur->offset + 0);
  int32_t rec_i32 = read_i32_le(cur->wire + cur->offset + 4);
  if (rec_i32 < 8 || (rec_i32 & 7) != 0 || (size_t)rec_i32 > cur->wire_len - cur->offset) {
    return BASIS_LOCUS_ERR_LENGTH_MISMATCH;
  }
  size_t rec_bytes = (size_t)rec_i32;
  const uint8_t *payload = cur->wire + cur->offset + 8U;
  size_t payload_len = rec_bytes - 8U;

  memset(out_cmd, 0, sizeof(*out_cmd));
  if (op_i32 < BASIS_LOCUS_OP_PUSH_TRANSFORM || op_i32 > BASIS_LOCUS_OP_DRAW_IMAGE) {
    return BASIS_LOCUS_ERR_INVALID_PAYLOAD;
  }
  basis_locus_op_kind_t op = (basis_locus_op_kind_t)op_i32;
  out_cmd->op = op;

  switch (op) {
    case BASIS_LOCUS_OP_PUSH_TRANSFORM:
      if (rec_bytes != 56U) {
        return BASIS_LOCUS_ERR_LENGTH_MISMATCH;
      }
      out_cmd->transform.a = read_f64_le(payload + 0);
      out_cmd->transform.b = read_f64_le(payload + 8);
      out_cmd->transform.c = read_f64_le(payload + 16);
      out_cmd->transform.d = read_f64_le(payload + 24);
      out_cmd->transform.e = read_f64_le(payload + 32);
      out_cmd->transform.f = read_f64_le(payload + 40);
      break;
    case BASIS_LOCUS_OP_POP_TRANSFORM:
    case BASIS_LOCUS_OP_POP_CLIP:
    case BASIS_LOCUS_OP_POP_OPACITY_LAYER:
      break;
    case BASIS_LOCUS_OP_PUSH_CLIP_RECT: {
      size_t c = 0U;
      if (!parse_rect(payload, payload_len, &out_cmd->rect, &c)) {
        return BASIS_LOCUS_ERR_INVALID_PAYLOAD;
      }
      break;
    }
    case BASIS_LOCUS_OP_PUSH_CLIP_ROUNDED_RECT: {
      size_t c = 0U;
      if (!parse_rounded_rect(payload, payload_len, &out_cmd->rect, &out_cmd->radii, &c)) {
        return BASIS_LOCUS_ERR_INVALID_PAYLOAD;
      }
      break;
    }
    case BASIS_LOCUS_OP_PUSH_CLIP_PATH: {
      size_t c = 0U;
      if (!parse_vector_path(payload, payload_len, NULL, &c)) {
        return BASIS_LOCUS_ERR_INVALID_PAYLOAD;
      }
      out_cmd->path_fill_rule = read_i32_le(payload + 0);
      out_cmd->path_cmd_count = read_i32_le(payload + 4);
      out_cmd->path_cmds_bytes = payload + 8U;
      out_cmd->path_cmds_bytes_len = c - 8U;
      break;
    }
    case BASIS_LOCUS_OP_PUSH_OPACITY_LAYER:
      if (rec_bytes != 56U) {
        return BASIS_LOCUS_ERR_LENGTH_MISMATCH;
      }
      out_cmd->opacity = read_f64_le(payload + 0);
      break;
    case BASIS_LOCUS_OP_DRAW_RECT_FILL: {
      size_t c1 = 0U, c2 = 0U;
      int has_col = 0;
      if (!parse_rect(payload, payload_len, &out_cmd->rect, &c1) ||
          !parse_paint(payload + c1, payload_len - c1, &has_col, &out_cmd->color, &c2)) {
        return BASIS_LOCUS_ERR_INVALID_PAYLOAD;
      }
      out_cmd->has_color = has_col;
      break;
    }
    case BASIS_LOCUS_OP_DRAW_RECT_STROKE: {
      size_t c1 = 0U, c2 = 0U;
      int has_col = 0;
      if (!parse_rect(payload, payload_len, &out_cmd->rect, &c1) ||
          !parse_stroke(
              payload + c1,
              payload_len - c1,
              &out_cmd->stroke_width,
              &has_col,
              &out_cmd->color,
              &c2)) {
        return BASIS_LOCUS_ERR_INVALID_PAYLOAD;
      }
      out_cmd->stroke_miter = read_f64_le(payload + c1 + 8U);
      out_cmd->stroke_cap = read_i32_le(payload + c1 + 16U);
      out_cmd->stroke_join = read_i32_le(payload + c1 + 20U);
      out_cmd->stroke_align = read_i32_le(payload + c1 + 24U);
      out_cmd->has_color = has_col;
      break;
    }
    case BASIS_LOCUS_OP_DRAW_ROUNDED_RECT_FILL: {
      size_t c1 = 0U, c2 = 0U;
      int has_col = 0;
      if (!parse_rounded_rect(payload, payload_len, &out_cmd->rect, &out_cmd->radii, &c1) ||
          !parse_paint(payload + c1, payload_len - c1, &has_col, &out_cmd->color, &c2)) {
        return BASIS_LOCUS_ERR_INVALID_PAYLOAD;
      }
      out_cmd->has_color = has_col;
      break;
    }
    case BASIS_LOCUS_OP_DRAW_ROUNDED_RECT_STROKE: {
      size_t c1 = 0U, c2 = 0U;
      int has_col = 0;
      if (!parse_rounded_rect(payload, payload_len, &out_cmd->rect, &out_cmd->radii, &c1) ||
          !parse_stroke(
              payload + c1,
              payload_len - c1,
              &out_cmd->stroke_width,
              &has_col,
              &out_cmd->color,
              &c2)) {
        return BASIS_LOCUS_ERR_INVALID_PAYLOAD;
      }
      out_cmd->stroke_miter = read_f64_le(payload + c1 + 8U);
      out_cmd->stroke_cap = read_i32_le(payload + c1 + 16U);
      out_cmd->stroke_join = read_i32_le(payload + c1 + 20U);
      out_cmd->stroke_align = read_i32_le(payload + c1 + 24U);
      out_cmd->has_color = has_col;
      break;
    }
    case BASIS_LOCUS_OP_DRAW_PATH_FILL: {
      size_t c1 = 0U, c2 = 0U;
      int has_col = 0;
      if (!parse_vector_path(payload, payload_len, NULL, &c1) ||
          !parse_paint(payload + c1, payload_len - c1, &has_col, &out_cmd->color, &c2)) {
        return BASIS_LOCUS_ERR_INVALID_PAYLOAD;
      }
      out_cmd->path_fill_rule = read_i32_le(payload + 0);
      out_cmd->path_cmd_count = read_i32_le(payload + 4);
      out_cmd->path_cmds_bytes = payload + 8U;
      out_cmd->path_cmds_bytes_len = c1 - 8U;
      out_cmd->has_color = has_col;
      break;
    }
    case BASIS_LOCUS_OP_DRAW_PATH_STROKE: {
      size_t c1 = 0U, c2 = 0U;
      int has_col = 0;
      if (!parse_vector_path(payload, payload_len, NULL, &c1) ||
          !parse_stroke(
              payload + c1,
              payload_len - c1,
              &out_cmd->stroke_width,
              &has_col,
              &out_cmd->color,
              &c2)) {
        return BASIS_LOCUS_ERR_INVALID_PAYLOAD;
      }
      out_cmd->path_fill_rule = read_i32_le(payload + 0);
      out_cmd->path_cmd_count = read_i32_le(payload + 4);
      out_cmd->path_cmds_bytes = payload + 8U;
      out_cmd->path_cmds_bytes_len = c1 - 8U;
      out_cmd->stroke_miter = read_f64_le(payload + c1 + 8U);
      out_cmd->stroke_cap = read_i32_le(payload + c1 + 16U);
      out_cmd->stroke_join = read_i32_le(payload + c1 + 20U);
      out_cmd->stroke_align = read_i32_le(payload + c1 + 24U);
      out_cmd->has_color = has_col;
      break;
    }
    case BASIS_LOCUS_OP_DRAW_TEXT_RUN: {
      if (rec_bytes != 136U) {
        return BASIS_LOCUS_ERR_LENGTH_MISMATCH;
      }
      size_t c1 = 0U, c2 = 0U;
      out_cmd->shaped_text_id = read_i32_le(payload + 0);
      if (!parse_rect(payload + 16U, payload_len - 16U, &out_cmd->rect, &c1) ||
          !parse_color(payload + 48U, payload_len - 48U, &out_cmd->color, &c2)) {
        return BASIS_LOCUS_ERR_INVALID_PAYLOAD;
      }
      out_cmd->has_color = 1;
      break;
    }
    case BASIS_LOCUS_OP_DRAW_BOX_SHADOW:
      break;
    case BASIS_LOCUS_OP_DRAW_IMAGE: {
      if (rec_bytes != 152U) {
        return BASIS_LOCUS_ERR_LENGTH_MISMATCH;
      }
      int32_t image_id = read_i32_le(payload + 0);
      int32_t fit = read_i32_le(payload + 4);
      int32_t has_src = read_i32_le(payload + 8);
      int32_t pad = read_i32_le(payload + 12);
      size_t c1 = 0U, c2 = 0U, c3 = 0U;
      if (image_id < 0 || fit < 0 || fit > 4 ||
          (has_src != 0 && has_src != 1) || pad != 0 ||
          !parse_rect(payload + 16U, payload_len - 16U, &out_cmd->rect, &c1) ||
          !parse_rect(payload + 48U, payload_len - 48U, &out_cmd->source_rect, &c2) ||
          !parse_corner_radii(payload + 80U, payload_len - 80U, &out_cmd->radii, &c3)) {
        return BASIS_LOCUS_ERR_INVALID_PAYLOAD;
      }
      out_cmd->image_id = image_id;
      out_cmd->image_fit = fit;
      out_cmd->has_source_rect = has_src;
      break;
    }
  }

  cur->offset += rec_bytes;
  cur->cmd_index += 1;
  return 1;
}

int32_t basis_locus_path_next_cmd(
    const uint8_t *path_cmds_bytes,
    size_t path_cmds_bytes_len,
    size_t *offset,
    basis_locus_path_cmd_t *out_cmd) {
  if (offset == NULL || out_cmd == NULL) {
    return BASIS_LOCUS_ERR_INVALID_ARG;
  }
  if (*offset >= path_cmds_bytes_len) {
    return 0;
  }
  if (path_cmds_bytes == NULL || path_cmds_bytes_len - *offset < 8U) {
    return BASIS_LOCUS_ERR_TRUNCATED;
  }
  size_t off = *offset;
  int32_t tag = read_i32_le(path_cmds_bytes + off + 0);
  int32_t pad = read_i32_le(path_cmds_bytes + off + 4);
  if (pad != 0) {
    return BASIS_LOCUS_ERR_INVALID_PAYLOAD;
  }
  off += 8U;
  int pts = 0;
  switch (tag) {
    case 0:
    case 1:
      pts = 1;
      break;
    case 2:
      pts = 2;
      break;
    case 3:
      pts = 3;
      break;
    case 4:
      pts = 0;
      break;
    default:
      return BASIS_LOCUS_ERR_INVALID_PAYLOAD;
  }
  size_t need = (size_t)pts * 16U;
  if (path_cmds_bytes_len - off < need) {
    return BASIS_LOCUS_ERR_TRUNCATED;
  }
  memset(out_cmd, 0, sizeof(*out_cmd));
  out_cmd->tag = tag;
  for (int i = 0; i < pts; i++) {
    out_cmd->pts[i * 2 + 0] = read_f64_le(path_cmds_bytes + off + 0);
    out_cmd->pts[i * 2 + 1] = read_f64_le(path_cmds_bytes + off + 8);
    off += 16U;
  }
  *offset = off;
  return 1;
}

/* ========================================================================= */
/* Persistent RGBA8 Software Backing Store (exact parity with canvas_raster) */
/* ========================================================================= */

int32_t basis_ui_canvas_compute_backing_size(
    double logical_width,
    double logical_height,
    double scale,
    int32_t *out_w,
    int32_t *out_h,
    double *out_scale) {
  double s = (is_finite_f64(scale) && scale > 0.0) ? scale : 1.0;
  int32_t pw = 1;
  int32_t ph = 1;
  if (is_finite_f64(logical_width) && logical_width > 0.0) {
    double raw = round(logical_width * s);
    if (!is_finite_f64(raw) || raw > (double)BASIS_UI_CANVAS_MAX_DIM_PX) {
      return 0;
    }
    if (raw >= 1.0) {
      pw = (int32_t)raw;
    }
  }
  if (is_finite_f64(logical_height) && logical_height > 0.0) {
    double raw = round(logical_height * s);
    if (!is_finite_f64(raw) || raw > (double)BASIS_UI_CANVAS_MAX_DIM_PX) {
      return 0;
    }
    if (raw >= 1.0) {
      ph = (int32_t)raw;
    }
  }
  if (out_w != NULL) {
    *out_w = pw;
  }
  if (out_h != NULL) {
    *out_h = ph;
  }
  if (out_scale != NULL) {
    *out_scale = s;
  }
  return 1;
}

basis_ui_canvas_backing_t *basis_ui_canvas_backing_create(
    double logical_width,
    double logical_height,
    double scale) {
  int32_t pw = 1;
  int32_t ph = 1;
  double s = 1.0;
  if (!basis_ui_canvas_compute_backing_size(
          logical_width, logical_height, scale, &pw, &ph, &s)) {
    return NULL;
  }
  basis_ui_canvas_backing_t *b =
      (basis_ui_canvas_backing_t *)calloc(1, sizeof(basis_ui_canvas_backing_t));
  if (b == NULL) {
    return NULL;
  }
  size_t bytes = (size_t)pw * (size_t)ph * 4U;
  b->pixels = (uint8_t *)calloc(1, bytes);
  if (b->pixels == NULL) {
    free(b);
    return NULL;
  }
  b->width = pw;
  b->height = ph;
  b->scale = s;
  b->byte_length = bytes;
  return b;
}

void basis_ui_canvas_backing_destroy(basis_ui_canvas_backing_t *backing) {
  if (backing == NULL) {
    return;
  }
  free(backing->pixels);
  free(backing);
}

void basis_ui_canvas_backing_clear_all(basis_ui_canvas_backing_t *backing) {
  if (backing == NULL || backing->pixels == NULL) {
    return;
  }
  memset(backing->pixels, 0, backing->byte_length);
}

void basis_ui_canvas_backing_clear_rect_px(
    basis_ui_canvas_backing_t *backing,
    int32_t x0,
    int32_t y0,
    int32_t x1,
    int32_t y1) {
  if (backing == NULL || backing->pixels == NULL) {
    return;
  }
  int32_t cx0 = clamp_i32(x0, 0, backing->width);
  int32_t cy0 = clamp_i32(y0, 0, backing->height);
  int32_t cx1 = clamp_i32(x1, 0, backing->width);
  int32_t cy1 = clamp_i32(y1, 0, backing->height);
  if (cx0 >= cx1 || cy0 >= cy1) {
    return;
  }
  size_t row_clear_bytes = (size_t)(cx1 - cx0) * 4U;
  for (int32_t y = cy0; y < cy1; y++) {
    size_t idx = ((size_t)y * (size_t)backing->width + (size_t)cx0) * 4U;
    memset(backing->pixels + idx, 0, row_clear_bytes);
  }
}

uint32_t basis_ui_canvas_backing_pixel_rgba(
    const basis_ui_canvas_backing_t *backing,
    int32_t px,
    int32_t py) {
  if (backing == NULL || backing->pixels == NULL ||
      px < 0 || px >= backing->width || py < 0 || py >= backing->height) {
    return 0U;
  }
  size_t idx = ((size_t)py * (size_t)backing->width + (size_t)px) * 4U;
  uint32_t r = (uint32_t)backing->pixels[idx + 0];
  uint32_t g = (uint32_t)backing->pixels[idx + 1];
  uint32_t b = (uint32_t)backing->pixels[idx + 2];
  uint32_t a = (uint32_t)backing->pixels[idx + 3];
  return (r << 24) | (g << 16) | (b << 8) | a;
}

uint32_t basis_ui_canvas_backing_sample_logical_rgba(
    const basis_ui_canvas_backing_t *backing,
    double lx,
    double ly) {
  if (backing == NULL || !is_finite_f64(lx) || !is_finite_f64(ly)) {
    return 0U;
  }
  double px_d = floor(lx * backing->scale);
  double py_d = floor(ly * backing->scale);
  if (!is_finite_f64(px_d) || !is_finite_f64(py_d) ||
      px_d < 0.0 || px_d >= (double)backing->width ||
      py_d < 0.0 || py_d >= (double)backing->height) {
    return 0U;
  }
  return basis_ui_canvas_backing_pixel_rgba(backing, (int32_t)px_d, (int32_t)py_d);
}

int32_t basis_ui_canvas_backing_diff_pixels(
    const basis_ui_canvas_backing_t *a,
    const basis_ui_canvas_backing_t *b) {
  if (a == NULL || b == NULL) {
    return -1;
  }
  if (a->width != b->width || a->height != b->height) {
    int32_t pa = a->width * a->height;
    int32_t pb = b->width * b->height;
    return pa > pb ? pa : pb;
  }
  int32_t diffs = 0;
  int32_t total = a->width * a->height;
  for (int32_t p = 0; p < total; p++) {
    size_t idx = (size_t)p * 4U;
    if (a->pixels[idx + 0] != b->pixels[idx + 0] ||
        a->pixels[idx + 1] != b->pixels[idx + 1] ||
        a->pixels[idx + 2] != b->pixels[idx + 2] ||
        a->pixels[idx + 3] != b->pixels[idx + 3]) {
      diffs += 1;
    }
  }
  return diffs;
}

uint64_t basis_ui_canvas_backing_hash_fnv1a(const basis_ui_canvas_backing_t *backing) {
  uint64_t h = 14695981039346656037ULL;
  const uint64_t prime = 1099511628211ULL;
  if (backing == NULL || backing->pixels == NULL) {
    return h;
  }
  for (size_t i = 0; i < backing->byte_length; i++) {
    h ^= (uint64_t)backing->pixels[i];
    h *= prime;
  }
  return h;
}

typedef struct px_rect {
  int32_t x0;
  int32_t y0;
  int32_t x1;
  int32_t y1;
} px_rect_t;

static int32_t raster_clamp_u8_double(double v) {
  if (!is_finite_f64(v) || v <= 0.0) {
    return 0;
  }
  if (v >= 1.0) {
    return 255;
  }
  int32_t x = (int32_t)floor(v * 255.0 + 0.5);
  return clamp_i32(x, 0, 255);
}

static double sanitize_opacity(double v) {
  if (!is_finite_f64(v) || v <= 0.0) {
    return 0.0;
  }
  if (v >= 1.0) {
    return 1.0;
  }
  return v;
}

static void blend_pixel(
    basis_ui_canvas_backing_t *backing,
    int32_t px,
    int32_t py,
    int32_t sr,
    int32_t sg,
    int32_t sb,
    int32_t sa) {
  if (sa <= 0 || px < 0 || px >= backing->width || py < 0 || py >= backing->height) {
    return;
  }
  size_t idx = ((size_t)py * (size_t)backing->width + (size_t)px) * 4U;
  if (sa >= 255) {
    backing->pixels[idx + 0] = (uint8_t)sr;
    backing->pixels[idx + 1] = (uint8_t)sg;
    backing->pixels[idx + 2] = (uint8_t)sb;
    backing->pixels[idx + 3] = 255U;
    return;
  }
  int32_t dr = (int32_t)backing->pixels[idx + 0];
  int32_t dg = (int32_t)backing->pixels[idx + 1];
  int32_t db = (int32_t)backing->pixels[idx + 2];
  int32_t da = (int32_t)backing->pixels[idx + 3];
  int32_t inv_sa = 255 - sa;
  int32_t out_a_255 = sa * 255 + da * inv_sa;
  int32_t out_a = (out_a_255 + 127) / 255;
  if (out_a <= 0) {
    backing->pixels[idx + 0] = 0U;
    backing->pixels[idx + 1] = 0U;
    backing->pixels[idx + 2] = 0U;
    backing->pixels[idx + 3] = 0U;
    return;
  }
  int32_t out_r = ((sr * sa * 255 + dr * da * inv_sa) + out_a_255 / 2) / out_a_255;
  int32_t out_g = ((sg * sa * 255 + dg * da * inv_sa) + out_a_255 / 2) / out_a_255;
  int32_t out_b = ((sb * sa * 255 + db * da * inv_sa) + out_a_255 / 2) / out_a_255;
  backing->pixels[idx + 0] = (uint8_t)clamp_i32(out_r, 0, 255);
  backing->pixels[idx + 1] = (uint8_t)clamp_i32(out_g, 0, 255);
  backing->pixels[idx + 2] = (uint8_t)clamp_i32(out_b, 0, 255);
  backing->pixels[idx + 3] = (uint8_t)clamp_i32(out_a, 0, 255);
}

static int pixel_in_damage_union(
    const px_rect_t *dmg_rects,
    size_t dmg_count,
    int32_t px,
    int32_t py) {
  for (size_t i = 0; i < dmg_count; i++) {
    if (px >= dmg_rects[i].x0 && px < dmg_rects[i].x1 &&
        py >= dmg_rects[i].y0 && py < dmg_rects[i].y1) {
      return 1;
    }
  }
  return 0;
}

static void blend_pixel_in_damage(
    basis_ui_canvas_backing_t *backing,
    int32_t px,
    int32_t py,
    const px_rect_t *dmg_rects,
    size_t dmg_count,
    int32_t sr,
    int32_t sg,
    int32_t sb,
    int32_t sa) {
  if (dmg_count > 1U && !pixel_in_damage_union(dmg_rects, dmg_count, px, py)) {
    return;
  }
  blend_pixel(backing, px, py, sr, sg, sb, sa);
}

static void fill_rect_px(
    basis_ui_canvas_backing_t *backing,
    int32_t x0,
    int32_t y0,
    int32_t x1,
    int32_t y1,
    px_rect_t clip,
    const px_rect_t *dmg_rects,
    size_t dmg_count,
    int32_t sr,
    int32_t sg,
    int32_t sb,
    int32_t sa) {
  if (sa <= 0) {
    return;
  }
  int32_t rx0 = max_i32(max_i32(x0, clip.x0), 0);
  int32_t ry0 = max_i32(max_i32(y0, clip.y0), 0);
  int32_t rx1 = min_i32(min_i32(x1, clip.x1), backing->width);
  int32_t ry1 = min_i32(min_i32(y1, clip.y1), backing->height);
  if (rx0 >= rx1 || ry0 >= ry1) {
    return;
  }
  for (int32_t y = ry0; y < ry1; y++) {
    for (int32_t x = rx0; x < rx1; x++) {
      blend_pixel_in_damage(backing, x, y, dmg_rects, dmg_count, sr, sg, sb, sa);
    }
  }
}

static basis_locus_transform_t transform_mul(
    basis_locus_transform_t lhs,
    basis_locus_transform_t rhs) {
  basis_locus_transform_t out;
  out.a = mul_zero_safe(lhs.a, rhs.a) + mul_zero_safe(lhs.c, rhs.b);
  out.b = mul_zero_safe(lhs.b, rhs.a) + mul_zero_safe(lhs.d, rhs.b);
  out.c = mul_zero_safe(lhs.a, rhs.c) + mul_zero_safe(lhs.c, rhs.d);
  out.d = mul_zero_safe(lhs.b, rhs.c) + mul_zero_safe(lhs.d, rhs.d);
  out.e = mul_zero_safe(lhs.a, rhs.e) + mul_zero_safe(lhs.c, rhs.f) + lhs.e;
  out.f = mul_zero_safe(lhs.b, rhs.e) + mul_zero_safe(lhs.d, rhs.f) + lhs.f;
  return out;
}

static int transform_box_bounds(
    basis_locus_transform_t t,
    double bx0,
    double by0,
    double bx1,
    double by1,
    double *out_min_x,
    double *out_min_y,
    double *out_max_x,
    double *out_max_y) {
  double xs[4] = {bx0, bx1, bx0, bx1};
  double ys[4] = {by0, by0, by1, by1};
  double min_x = 0.0, min_y = 0.0, max_x = 0.0, max_y = 0.0;
  for (int i = 0; i < 4; i++) {
    double px = mul_zero_safe(t.a, xs[i]) + mul_zero_safe(t.c, ys[i]) + t.e;
    double py = mul_zero_safe(t.b, xs[i]) + mul_zero_safe(t.d, ys[i]) + t.f;
    if (isnan(px) || isnan(py)) {
      return 0;
    }
    if (i == 0) {
      min_x = max_x = px;
      min_y = max_y = py;
    } else {
      min_x = min_f64(min_x, px);
      min_y = min_f64(min_y, py);
      max_x = max_f64(max_x, px);
      max_y = max_f64(max_y, py);
    }
  }
  *out_min_x = min_x;
  *out_min_y = min_y;
  *out_max_x = max_x;
  *out_max_y = max_y;
  return 1;
}

static int transform_rect_bounds(
    basis_locus_transform_t t,
    basis_locus_rect_t r,
    double *out_min_x,
    double *out_min_y,
    double *out_max_x,
    double *out_max_y) {
  return transform_box_bounds(
      t, r.x, r.y, r.x + r.width, r.y + r.height,
      out_min_x, out_min_y, out_max_x, out_max_y);
}

static int point_in_rounded_rect(
    double px,
    double py,
    double x0,
    double y0,
    double x1,
    double y1,
    double tl,
    double tr,
    double br,
    double bl) {
  if (isnan(x0) || isnan(y0) || isnan(x1) || isnan(y1) ||
      px < x0 || px > x1 || py < y0 || py > y1) {
    return 0;
  }
  if (is_finite_f64(tl) && tl > 0.0 && is_finite_f64(x0) && is_finite_f64(y0) &&
      px < x0 + tl && py < y0 + tl) {
    double dx = px - (x0 + tl);
    double dy = py - (y0 + tl);
    return dx * dx + dy * dy <= tl * tl;
  }
  if (is_finite_f64(tr) && tr > 0.0 && is_finite_f64(x1) && is_finite_f64(y0) &&
      px > x1 - tr && py < y0 + tr) {
    double dx = px - (x1 - tr);
    double dy = py - (y0 + tr);
    return dx * dx + dy * dy <= tr * tr;
  }
  if (is_finite_f64(br) && br > 0.0 && is_finite_f64(x1) && is_finite_f64(y1) &&
      px > x1 - br && py > y1 - br) {
    double dx = px - (x1 - br);
    double dy = py - (y1 - br);
    return dx * dx + dy * dy <= br * br;
  }
  if (is_finite_f64(bl) && bl > 0.0 && is_finite_f64(x0) && is_finite_f64(y1) &&
      px < x0 + bl && py > y1 - bl) {
    double dx = px - (x0 + bl);
    double dy = py - (y1 - bl);
    return dx * dx + dy * dy <= bl * bl;
  }
  return 1;
}

int32_t basis_ui_canvas_backing_apply_wire(
    basis_ui_canvas_backing_t *backing,
    const uint8_t *wire,
    size_t wire_len,
    int32_t full_redraw,
    basis_text_pool_t *pool) {
  return basis_ui_canvas_backing_apply_wire_with_images(
      backing, wire, wire_len, full_redraw, pool, NULL, NULL);
}

int32_t basis_ui_canvas_backing_apply_wire_with_images(
    basis_ui_canvas_backing_t *backing,
    const uint8_t *wire,
    size_t wire_len,
    int32_t full_redraw,
    basis_text_pool_t *pool,
    basis_ui_image_resolver_fn resolve_image,
    void *resolve_context) {
  if (backing == NULL || backing->pixels == NULL) {
    return 0;
  }
  if (wire_len == 0U) {
    if (full_redraw) {
      basis_ui_canvas_backing_clear_all(backing);
    }
    return 1;
  }
  basis_locus_header_t hdr;
  if (validate_locus_wire_internal(wire, wire_len, NULL, 0, 0, &hdr) != BASIS_LOCUS_OK) {
    return 0;
  }
  int32_t damage_count = hdr.damage_count;
  int32_t command_count = hdr.command_count;
  if (full_redraw) {
    basis_ui_canvas_backing_clear_all(backing);
  }
  if (damage_count == 0) {
    return 1;
  }

  size_t cursor = BASIS_LOCUS_WIRE_HEADER_BYTES;
  if ((size_t)damage_count > (wire_len - cursor) / 32U) {
    return 0;
  }

  px_rect_t inline_dmg[32];
  px_rect_t *dmg_rects = inline_dmg;
  if ((size_t)damage_count > 32U) {
    dmg_rects = (px_rect_t *)malloc((size_t)damage_count * sizeof(px_rect_t));
    if (dmg_rects == NULL) {
      return 0;
    }
  }
  size_t dmg_len = 0;
  int32_t bbox_x0 = backing->width;
  int32_t bbox_y0 = backing->height;
  int32_t bbox_x1 = 0;
  int32_t bbox_y1 = 0;

  for (int32_t i = 0; i < damage_count; i++) {
    basis_locus_rect_t dr;
    size_t c = 0;
    if (!parse_rect(wire + cursor, wire_len - cursor, &dr, &c)) {
      if (dmg_rects != inline_dmg) {
        free(dmg_rects);
      }
      return 0;
    }
    cursor += c;
    int32_t rx0 = sat_floor_i32(dr.x * backing->scale, 0, backing->width);
    int32_t ry0 = sat_floor_i32(dr.y * backing->scale, 0, backing->height);
    int32_t rx1 = sat_ceil_i32((dr.x + dr.width) * backing->scale, 0, backing->width);
    int32_t ry1 = sat_ceil_i32((dr.y + dr.height) * backing->scale, 0, backing->height);
    if (rx0 < rx1 && ry0 < ry1) {
      dmg_rects[dmg_len++] = (px_rect_t){rx0, ry0, rx1, ry1};
      if (rx0 < bbox_x0) {
        bbox_x0 = rx0;
      }
      if (ry0 < bbox_y0) {
        bbox_y0 = ry0;
      }
      if (rx1 > bbox_x1) {
        bbox_x1 = rx1;
      }
      if (ry1 > bbox_y1) {
        bbox_y1 = ry1;
      }
    }
  }

  if (dmg_len == 0U || bbox_x0 >= bbox_x1 || bbox_y0 >= bbox_y1) {
    if (dmg_rects != inline_dmg) {
      free(dmg_rects);
    }
    return 1;
  }

  /* Clear ONLY the exact physical damage set union (never wiping holes between disjoint rects). */
  for (size_t i = 0; i < dmg_len; i++) {
    basis_ui_canvas_backing_clear_rect_px(
        backing, dmg_rects[i].x0, dmg_rects[i].y0, dmg_rects[i].x1, dmg_rects[i].y1);
  }
  if (command_count == 0) {
    if (dmg_rects != inline_dmg) {
      free(dmg_rects);
    }
    return 1;
  }

  basis_locus_transform_t inline_tstack[32];
  basis_locus_transform_t *tstack = inline_tstack;
  size_t t_len = 1;
  size_t t_cap = 32;
  tstack[0] = (basis_locus_transform_t){1.0, 0.0, 0.0, 1.0, 0.0, 0.0};

  px_rect_t inline_cstack[32];
  px_rect_t *cstack = inline_cstack;
  size_t c_len = 1;
  size_t c_cap = 32;
  cstack[0] = (px_rect_t){bbox_x0, bbox_y0, bbox_x1, bbox_y1};

  double inline_ostack[32];
  double *ostack = inline_ostack;
  size_t o_len = 1;
  size_t o_cap = 32;
  ostack[0] = 1.0;

  int32_t ok = 1;
  for (int32_t i = 0; i < command_count; i++) {
    if (wire_len - cursor < 8U) {
      ok = 0;
      break;
    }
    int32_t op = read_i32_le(wire + cursor + 0);
    int32_t rec_bytes_i32 = read_i32_le(wire + cursor + 4);
    if (rec_bytes_i32 < 8 || (rec_bytes_i32 & 7) != 0 ||
        (size_t)rec_bytes_i32 > wire_len - cursor) {
      ok = 0;
      break;
    }
    size_t rec_bytes = (size_t)rec_bytes_i32;
    const uint8_t *payload = wire + cursor + 8U;
    size_t payload_len = rec_bytes - 8U;

    basis_locus_transform_t cur_t = tstack[t_len - 1U];
    px_rect_t cur_clip = cstack[c_len - 1U];
    double cur_opacity = ostack[o_len - 1U];

    switch (op) {
      case BASIS_LOCUS_OP_PUSH_TRANSFORM: {
        if (rec_bytes != 56U) {
          ok = 0;
          break;
        }
        basis_locus_transform_t t = {
            read_f64_le(payload + 0),
            read_f64_le(payload + 8),
            read_f64_le(payload + 16),
            read_f64_le(payload + 24),
            read_f64_le(payload + 32),
            read_f64_le(payload + 40)};
        if (t_len == t_cap) {
          size_t next_cap = t_cap * 2U;
          basis_locus_transform_t *next =
              (basis_locus_transform_t *)malloc(next_cap * sizeof(basis_locus_transform_t));
          if (next == NULL) {
            ok = 0;
            break;
          }
          memcpy(next, tstack, t_len * sizeof(basis_locus_transform_t));
          if (tstack != inline_tstack) {
            free(tstack);
          }
          tstack = next;
          t_cap = next_cap;
        }
        tstack[t_len++] = transform_mul(cur_t, t);
        break;
      }
      case BASIS_LOCUS_OP_POP_TRANSFORM:
        if (t_len > 1U) {
          t_len -= 1U;
        }
        break;
      case BASIS_LOCUS_OP_PUSH_CLIP_RECT: {
        basis_locus_rect_t r;
        size_t c = 0;
        if (!parse_rect(payload, payload_len, &r, &c)) {
          ok = 0;
          break;
        }
        double rx0, ry0, rx1, ry1;
        px_rect_t next_clip = {0, 0, 0, 0};
        if (transform_rect_bounds(cur_t, r, &rx0, &ry0, &rx1, &ry1)) {
          next_clip.x0 = max_i32(sat_floor_i32(rx0 * backing->scale, 0, backing->width), cur_clip.x0);
          next_clip.y0 = max_i32(sat_floor_i32(ry0 * backing->scale, 0, backing->height), cur_clip.y0);
          next_clip.x1 = min_i32(sat_ceil_i32(rx1 * backing->scale, 0, backing->width), cur_clip.x1);
          next_clip.y1 = min_i32(sat_ceil_i32(ry1 * backing->scale, 0, backing->height), cur_clip.y1);
        }
        if (c_len == c_cap) {
          size_t next_cap = c_cap * 2U;
          px_rect_t *next = (px_rect_t *)malloc(next_cap * sizeof(px_rect_t));
          if (next == NULL) {
            ok = 0;
            break;
          }
          memcpy(next, cstack, c_len * sizeof(px_rect_t));
          if (cstack != inline_cstack) {
            free(cstack);
          }
          cstack = next;
          c_cap = next_cap;
        }
        cstack[c_len++] = next_clip;
        break;
      }
      case BASIS_LOCUS_OP_PUSH_CLIP_ROUNDED_RECT: {
        basis_locus_rect_t r;
        size_t c = 0;
        if (!parse_rounded_rect(payload, payload_len, &r, NULL, &c)) {
          ok = 0;
          break;
        }
        double rx0, ry0, rx1, ry1;
        px_rect_t next_clip = {0, 0, 0, 0};
        if (transform_rect_bounds(cur_t, r, &rx0, &ry0, &rx1, &ry1)) {
          next_clip.x0 = max_i32(sat_floor_i32(rx0 * backing->scale, 0, backing->width), cur_clip.x0);
          next_clip.y0 = max_i32(sat_floor_i32(ry0 * backing->scale, 0, backing->height), cur_clip.y0);
          next_clip.x1 = min_i32(sat_ceil_i32(rx1 * backing->scale, 0, backing->width), cur_clip.x1);
          next_clip.y1 = min_i32(sat_ceil_i32(ry1 * backing->scale, 0, backing->height), cur_clip.y1);
        }
        if (c_len == c_cap) {
          size_t next_cap = c_cap * 2U;
          px_rect_t *next = (px_rect_t *)malloc(next_cap * sizeof(px_rect_t));
          if (next == NULL) {
            ok = 0;
            break;
          }
          memcpy(next, cstack, c_len * sizeof(px_rect_t));
          if (cstack != inline_cstack) {
            free(cstack);
          }
          cstack = next;
          c_cap = next_cap;
        }
        cstack[c_len++] = next_clip;
        break;
      }
      case BASIS_LOCUS_OP_PUSH_CLIP_PATH: {
        if (c_len == c_cap) {
          size_t next_cap = c_cap * 2U;
          px_rect_t *next = (px_rect_t *)malloc(next_cap * sizeof(px_rect_t));
          if (next == NULL) {
            ok = 0;
            break;
          }
          memcpy(next, cstack, c_len * sizeof(px_rect_t));
          if (cstack != inline_cstack) {
            free(cstack);
          }
          cstack = next;
          c_cap = next_cap;
        }
        cstack[c_len++] = cur_clip;
        break;
      }
      case BASIS_LOCUS_OP_POP_CLIP:
        if (c_len > 1U) {
          c_len -= 1U;
        }
        break;
      case BASIS_LOCUS_OP_PUSH_OPACITY_LAYER: {
        if (rec_bytes != 56U) {
          ok = 0;
          break;
        }
        double op_val = read_f64_le(payload + 0);
        if (o_len == o_cap) {
          size_t next_cap = o_cap * 2U;
          double *next = (double *)malloc(next_cap * sizeof(double));
          if (next == NULL) {
            ok = 0;
            break;
          }
          memcpy(next, ostack, o_len * sizeof(double));
          if (ostack != inline_ostack) {
            free(ostack);
          }
          ostack = next;
          o_cap = next_cap;
        }
        ostack[o_len++] = cur_opacity * sanitize_opacity(op_val);
        break;
      }
      case BASIS_LOCUS_OP_POP_OPACITY_LAYER:
        if (o_len > 1U) {
          o_len -= 1U;
        }
        break;
      case BASIS_LOCUS_OP_DRAW_RECT_FILL: {
        basis_locus_rect_t r;
        int has_col = 0;
        basis_locus_color_t col;
        size_t c1 = 0, c2 = 0;
        if (!parse_rect(payload, payload_len, &r, &c1) ||
            !parse_paint(payload + c1, payload_len - c1, &has_col, &col, &c2)) {
          ok = 0;
          break;
        }
        if (has_col) {
          double rx0, ry0, rx1, ry1;
          if (transform_rect_bounds(cur_t, r, &rx0, &ry0, &rx1, &ry1)) {
            int32_t sr = raster_clamp_u8_double(col.r);
            int32_t sg = raster_clamp_u8_double(col.g);
            int32_t sb = raster_clamp_u8_double(col.b);
            int32_t sa = raster_clamp_u8_double(col.a * cur_opacity);
            fill_rect_px(
                backing,
                sat_round_i32(rx0 * backing->scale, -BASIS_UI_CANVAS_COORD_CLAMP, BASIS_UI_CANVAS_COORD_CLAMP),
                sat_round_i32(ry0 * backing->scale, -BASIS_UI_CANVAS_COORD_CLAMP, BASIS_UI_CANVAS_COORD_CLAMP),
                sat_round_i32(rx1 * backing->scale, -BASIS_UI_CANVAS_COORD_CLAMP, BASIS_UI_CANVAS_COORD_CLAMP),
                sat_round_i32(ry1 * backing->scale, -BASIS_UI_CANVAS_COORD_CLAMP, BASIS_UI_CANVAS_COORD_CLAMP),
                cur_clip,
                dmg_rects,
                dmg_len,
                sr,
                sg,
                sb,
                sa);
          }
        }
        break;
      }
      case BASIS_LOCUS_OP_DRAW_RECT_STROKE: {
        basis_locus_rect_t r;
        double stroke_w = 0.0;
        int has_col = 0;
        basis_locus_color_t col;
        size_t c1 = 0, c2 = 0;
        if (!parse_rect(payload, payload_len, &r, &c1) ||
            !parse_stroke(payload + c1, payload_len - c1, &stroke_w, &has_col, &col, &c2)) {
          ok = 0;
          break;
        }
        if (has_col) {
          double rx0, ry0, rx1, ry1;
          if (transform_rect_bounds(cur_t, r, &rx0, &ry0, &rx1, &ry1)) {
            int32_t sr = raster_clamp_u8_double(col.r);
            int32_t sg = raster_clamp_u8_double(col.g);
            int32_t sb = raster_clamp_u8_double(col.b);
            int32_t sa = raster_clamp_u8_double(col.a * cur_opacity);
            int32_t sw = sat_round_i32(stroke_w * backing->scale, 1, BASIS_UI_CANVAS_STROKE_CLAMP);
            int32_t px0 = sat_round_i32(rx0 * backing->scale, -BASIS_UI_CANVAS_COORD_CLAMP, BASIS_UI_CANVAS_COORD_CLAMP);
            int32_t py0 = sat_round_i32(ry0 * backing->scale, -BASIS_UI_CANVAS_COORD_CLAMP, BASIS_UI_CANVAS_COORD_CLAMP);
            int32_t px1 = sat_round_i32(rx1 * backing->scale, -BASIS_UI_CANVAS_COORD_CLAMP, BASIS_UI_CANVAS_COORD_CLAMP);
            int32_t py1 = sat_round_i32(ry1 * backing->scale, -BASIS_UI_CANVAS_COORD_CLAMP, BASIS_UI_CANVAS_COORD_CLAMP);
            fill_rect_px(
                backing, px0, py0, px1, min_i32(py0 + sw, py1),
                cur_clip, dmg_rects, dmg_len, sr, sg, sb, sa);
            fill_rect_px(
                backing, px0, max_i32(py1 - sw, py0 + sw), px1, py1,
                cur_clip, dmg_rects, dmg_len, sr, sg, sb, sa);
            fill_rect_px(
                backing, px0, py0 + sw, min_i32(px0 + sw, px1), max_i32(py1 - sw, py0 + sw),
                cur_clip, dmg_rects, dmg_len, sr, sg, sb, sa);
            fill_rect_px(
                backing, max_i32(px1 - sw, px0 + sw), py0 + sw, px1, max_i32(py1 - sw, py0 + sw),
                cur_clip, dmg_rects, dmg_len, sr, sg, sb, sa);
          }
        }
        break;
      }
      case BASIS_LOCUS_OP_DRAW_ROUNDED_RECT_FILL: {
        basis_locus_rect_t r;
        basis_locus_radii_t rad;
        int has_col = 0;
        basis_locus_color_t col;
        size_t c1 = 0, c2 = 0;
        if (!parse_rounded_rect(payload, payload_len, &r, &rad, &c1) ||
            !parse_paint(payload + c1, payload_len - c1, &has_col, &col, &c2)) {
          ok = 0;
          break;
        }
        if (has_col) {
          double rx0, ry0, rx1, ry1;
          if (transform_rect_bounds(cur_t, r, &rx0, &ry0, &rx1, &ry1)) {
            int32_t sr = raster_clamp_u8_double(col.r);
            int32_t sg = raster_clamp_u8_double(col.g);
            int32_t sb = raster_clamp_u8_double(col.b);
            int32_t sa = raster_clamp_u8_double(col.a * cur_opacity);
            double fx0 = rx0 * backing->scale;
            double fy0 = ry0 * backing->scale;
            double fx1 = rx1 * backing->scale;
            double fy1 = ry1 * backing->scale;
            double tl = min_f64(rad.tl_x, rad.tl_y) * backing->scale;
            double tr = min_f64(rad.tr_x, rad.tr_y) * backing->scale;
            double br = min_f64(rad.br_x, rad.br_y) * backing->scale;
            double bl = min_f64(rad.bl_x, rad.bl_y) * backing->scale;
            int32_t bx0 = max_i32(sat_round_i32(fx0, 0, backing->width), cur_clip.x0);
            int32_t by0 = max_i32(sat_round_i32(fy0, 0, backing->height), cur_clip.y0);
            int32_t bx1 = min_i32(sat_round_i32(fx1, 0, backing->width), cur_clip.x1);
            int32_t by1 = min_i32(sat_round_i32(fy1, 0, backing->height), cur_clip.y1);
            for (int32_t y = by0; y < by1; y++) {
              double py = (double)y + 0.5;
              for (int32_t x = bx0; x < bx1; x++) {
                double px = (double)x + 0.5;
                if (point_in_rounded_rect(px, py, fx0, fy0, fx1, fy1, tl, tr, br, bl)) {
                  blend_pixel_in_damage(backing, x, y, dmg_rects, dmg_len, sr, sg, sb, sa);
                }
              }
            }
          }
        }
        break;
      }
      case BASIS_LOCUS_OP_DRAW_ROUNDED_RECT_STROKE: {
        basis_locus_rect_t r;
        basis_locus_radii_t rad;
        double stroke_w = 0.0;
        int has_col = 0;
        basis_locus_color_t col;
        size_t c1 = 0, c2 = 0;
        if (!parse_rounded_rect(payload, payload_len, &r, &rad, &c1) ||
            !parse_stroke(payload + c1, payload_len - c1, &stroke_w, &has_col, &col, &c2)) {
          ok = 0;
          break;
        }
        if (has_col) {
          double rx0, ry0, rx1, ry1;
          if (transform_rect_bounds(cur_t, r, &rx0, &ry0, &rx1, &ry1)) {
            int32_t sr = raster_clamp_u8_double(col.r);
            int32_t sg = raster_clamp_u8_double(col.g);
            int32_t sb = raster_clamp_u8_double(col.b);
            int32_t sa = raster_clamp_u8_double(col.a * cur_opacity);
            double sw = max_f64(stroke_w * backing->scale, 1.0);
            double fx0 = rx0 * backing->scale;
            double fy0 = ry0 * backing->scale;
            double fx1 = rx1 * backing->scale;
            double fy1 = ry1 * backing->scale;
            double tl = min_f64(rad.tl_x, rad.tl_y) * backing->scale;
            double tr = min_f64(rad.tr_x, rad.tr_y) * backing->scale;
            double br = min_f64(rad.br_x, rad.br_y) * backing->scale;
            double bl = min_f64(rad.bl_x, rad.bl_y) * backing->scale;
            double ix0 = fx0 + sw;
            double iy0 = fy0 + sw;
            double ix1 = fx1 - sw;
            double iy1 = fy1 - sw;
            int has_inner = (is_finite_f64(sw) && !isnan(ix0) && !isnan(iy0) &&
                             !isnan(ix1) && !isnan(iy1) && ix0 < ix1 && iy0 < iy1) ? 1 : 0;
            double itl = max_f64(tl - sw, 0.0);
            double itr = max_f64(tr - sw, 0.0);
            double ibr = max_f64(br - sw, 0.0);
            double ibl = max_f64(bl - sw, 0.0);
            int32_t bx0 = max_i32(sat_round_i32(fx0, 0, backing->width), cur_clip.x0);
            int32_t by0 = max_i32(sat_round_i32(fy0, 0, backing->height), cur_clip.y0);
            int32_t bx1 = min_i32(sat_round_i32(fx1, 0, backing->width), cur_clip.x1);
            int32_t by1 = min_i32(sat_round_i32(fy1, 0, backing->height), cur_clip.y1);
            for (int32_t y = by0; y < by1; y++) {
              double py = (double)y + 0.5;
              for (int32_t x = bx0; x < bx1; x++) {
                double px = (double)x + 0.5;
                if (point_in_rounded_rect(px, py, fx0, fy0, fx1, fy1, tl, tr, br, bl)) {
                  int in_inner = has_inner &&
                      point_in_rounded_rect(px, py, ix0, iy0, ix1, iy1, itl, itr, ibr, ibl);
                  if (!in_inner) {
                    blend_pixel_in_damage(backing, x, y, dmg_rects, dmg_len, sr, sg, sb, sa);
                  }
                }
              }
            }
          }
        }
        break;
      }
      case BASIS_LOCUS_OP_DRAW_TEXT_RUN: {
        if (rec_bytes != 136U) {
          ok = 0;
          break;
        }
        int32_t tid = read_i32_le(payload + 0);
        basis_locus_rect_t bounds;
        basis_locus_color_t col;
        size_t c1 = 0, c2 = 0;
        if (!parse_rect(payload + 16U, payload_len - 16U, &bounds, &c1) ||
            !parse_color(payload + 48U, payload_len - 48U, &col, &c2)) {
          ok = 0;
          break;
        }
        int flight_ok = 0;
        if (tid > 0 && pool != NULL) {
          flight_ok = (basis_text_pool_begin_draw_flight(pool, tid) == BASIS_TEXT_POOL_OK);
        }
        double rx0, ry0, rx1, ry1;
        if (transform_rect_bounds(cur_t, bounds, &rx0, &ry0, &rx1, &ry1)) {
          int32_t sr = raster_clamp_u8_double(col.r);
          int32_t sg = raster_clamp_u8_double(col.g);
          int32_t sb = raster_clamp_u8_double(col.b);
          int32_t sa = raster_clamp_u8_double(col.a * cur_opacity);
          fill_rect_px(
              backing,
              sat_round_i32(rx0 * backing->scale, -BASIS_UI_CANVAS_COORD_CLAMP, BASIS_UI_CANVAS_COORD_CLAMP),
              sat_round_i32(ry0 * backing->scale, -BASIS_UI_CANVAS_COORD_CLAMP, BASIS_UI_CANVAS_COORD_CLAMP),
              sat_round_i32(rx1 * backing->scale, -BASIS_UI_CANVAS_COORD_CLAMP, BASIS_UI_CANVAS_COORD_CLAMP),
              sat_round_i32(ry1 * backing->scale, -BASIS_UI_CANVAS_COORD_CLAMP, BASIS_UI_CANVAS_COORD_CLAMP),
              cur_clip,
              dmg_rects,
              dmg_len,
              sr,
              sg,
              sb,
              sa);
        }
        if (tid > 0 && pool != NULL && flight_ok) {
          (void)basis_text_pool_end_draw_flight(pool, tid);
        }
        break;
      }
      case BASIS_LOCUS_OP_DRAW_PATH_FILL: {
        locus_bounds_t b;
        int has_col = 0;
        basis_locus_color_t col;
        size_t c1 = 0, c2 = 0;
        if (!parse_vector_path(payload, payload_len, &b, &c1) ||
            !parse_paint(payload + c1, payload_len - c1, &has_col, &col, &c2)) {
          ok = 0;
          break;
        }
        if (has_col && b.has_bounds) {
          double rx0, ry0, rx1, ry1;
          if (transform_box_bounds(cur_t, b.min_x, b.min_y, b.max_x, b.max_y, &rx0, &ry0, &rx1, &ry1)) {
            int32_t sr = raster_clamp_u8_double(col.r);
            int32_t sg = raster_clamp_u8_double(col.g);
            int32_t sb = raster_clamp_u8_double(col.b);
            int32_t sa = raster_clamp_u8_double(col.a * cur_opacity);
            fill_rect_px(
                backing,
                sat_round_i32(rx0 * backing->scale, -BASIS_UI_CANVAS_COORD_CLAMP, BASIS_UI_CANVAS_COORD_CLAMP),
                sat_round_i32(ry0 * backing->scale, -BASIS_UI_CANVAS_COORD_CLAMP, BASIS_UI_CANVAS_COORD_CLAMP),
                sat_round_i32(rx1 * backing->scale, -BASIS_UI_CANVAS_COORD_CLAMP, BASIS_UI_CANVAS_COORD_CLAMP),
                sat_round_i32(ry1 * backing->scale, -BASIS_UI_CANVAS_COORD_CLAMP, BASIS_UI_CANVAS_COORD_CLAMP),
                cur_clip,
                dmg_rects,
                dmg_len,
                sr,
                sg,
                sb,
                sa);
          }
        }
        break;
      }
      case BASIS_LOCUS_OP_DRAW_PATH_STROKE: {
        locus_bounds_t b;
        double sw = 0.0;
        int has_col = 0;
        basis_locus_color_t col;
        size_t c1 = 0, c2 = 0;
        if (!parse_vector_path(payload, payload_len, &b, &c1) ||
            !parse_stroke(payload + c1, payload_len - c1, &sw, &has_col, &col, &c2)) {
          ok = 0;
          break;
        }
        (void)sw;
        if (has_col && b.has_bounds) {
          double rx0, ry0, rx1, ry1;
          if (transform_box_bounds(cur_t, b.min_x, b.min_y, b.max_x, b.max_y, &rx0, &ry0, &rx1, &ry1)) {
            int32_t sr = raster_clamp_u8_double(col.r);
            int32_t sg = raster_clamp_u8_double(col.g);
            int32_t sb = raster_clamp_u8_double(col.b);
            int32_t sa = raster_clamp_u8_double(col.a * cur_opacity);
            fill_rect_px(
                backing,
                sat_round_i32(rx0 * backing->scale, -BASIS_UI_CANVAS_COORD_CLAMP, BASIS_UI_CANVAS_COORD_CLAMP),
                sat_round_i32(ry0 * backing->scale, -BASIS_UI_CANVAS_COORD_CLAMP, BASIS_UI_CANVAS_COORD_CLAMP),
                sat_round_i32(rx1 * backing->scale, -BASIS_UI_CANVAS_COORD_CLAMP, BASIS_UI_CANVAS_COORD_CLAMP),
                sat_round_i32(ry1 * backing->scale, -BASIS_UI_CANVAS_COORD_CLAMP, BASIS_UI_CANVAS_COORD_CLAMP),
                cur_clip,
                dmg_rects,
                dmg_len,
                sr,
                sg,
                sb,
                sa);
          }
        }
        break;
      }
      case BASIS_LOCUS_OP_DRAW_BOX_SHADOW:
        break;
      case BASIS_LOCUS_OP_DRAW_IMAGE: {
        int32_t image_id = read_i32_le(payload + 0);
        int32_t fit = read_i32_le(payload + 4);
        int32_t has_src = read_i32_le(payload + 8);
        basis_locus_rect_t dest_rect;
        basis_locus_rect_t src_rect;
        basis_locus_radii_t radii;
        size_t c1 = 0U, c2 = 0U, c3 = 0U;
        if (!parse_rect(payload + 16U, payload_len - 16U, &dest_rect, &c1) ||
            !parse_rect(payload + 48U, payload_len - 48U, &src_rect, &c2) ||
            !parse_corner_radii(payload + 80U, payload_len - 80U, &radii, &c3)) {
          ok = 0;
          break;
        }
        if (resolve_image != NULL && image_id > 0) {
          basis_ui_rgba8_image_view_t img = {0};
          if (resolve_image(resolve_context, image_id, &img) &&
              img.pixels != NULL && img.width > 0 && img.height > 0) {
            double iw = (double)img.width;
            double ih = (double)img.height;
            double sx0 = 0.0;
            double sy0 = 0.0;
            double sw = iw;
            double sh = ih;
            if (has_src) {
              sx0 = src_rect.x;
              if (sx0 < 0.0) sx0 = 0.0;
              if (sx0 > iw) sx0 = iw;
              sy0 = src_rect.y;
              if (sy0 < 0.0) sy0 = 0.0;
              if (sy0 > ih) sy0 = ih;
              double sx1 = src_rect.x + src_rect.width;
              if (sx1 < sx0) sx1 = sx0;
              if (sx1 > iw) sx1 = iw;
              double sy1 = src_rect.y + src_rect.height;
              if (sy1 < sy0) sy1 = sy0;
              if (sy1 > ih) sy1 = ih;
              sw = sx1 - sx0;
              sh = sy1 - sy0;
            }
            double rx0 = 0.0, ry0 = 0.0, rx1 = 0.0, ry1 = 0.0;
            transform_rect_bounds(cur_t, dest_rect, &rx0, &ry0, &rx1, &ry1);
            double dx0 = rx0 * backing->scale;
            double dy0 = ry0 * backing->scale;
            double dx1 = rx1 * backing->scale;
            double dy1 = ry1 * backing->scale;
            double dw = dx1 - dx0;
            double dh = dy1 - dy0;
            if (sw > 0.0 && sh > 0.0 && dw > 0.0 && dh > 0.0) {
              double draw_x0 = dx0;
              double draw_y0 = dy0;
              double draw_w = dw;
              double draw_h = dh;
              if (fit == 1) {
                /* Contain */
                double s = (dw / sw < dh / sh) ? (dw / sw) : (dh / sh);
                double fw = sw * s;
                double fh = sh * s;
                draw_x0 = dx0 + (dw - fw) * 0.5;
                draw_y0 = dy0 + (dh - fh) * 0.5;
                draw_w = fw;
                draw_h = fh;
              } else if (fit == 2) {
                /* Cover */
                double s = (dw / sw > dh / sh) ? (dw / sw) : (dh / sh);
                double fw = sw * s;
                double fh = sh * s;
                draw_x0 = dx0 + (dw - fw) * 0.5;
                draw_y0 = dy0 + (dh - fh) * 0.5;
                draw_w = fw;
                draw_h = fh;
              } else if (fit == 3) {
                /* ScaleDown */
                double log_w = rx1 - rx0;
                double log_h = ry1 - ry0;
                double s_min = (log_w / sw < log_h / sh) ? (log_w / sw) : (log_h / sh);
                double s_log = (1.0 < s_min) ? 1.0 : s_min;
                double fw = sw * s_log * backing->scale;
                double fh = sh * s_log * backing->scale;
                draw_x0 = dx0 + (dw - fw) * 0.5;
                draw_y0 = dy0 + (dh - fh) * 0.5;
                draw_w = fw;
                draw_h = fh;
              } else if (fit == 4) {
                /* None */
                double fw = sw * backing->scale;
                double fh = sh * backing->scale;
                draw_x0 = dx0 + (dw - fw) * 0.5;
                draw_y0 = dy0 + (dh - fh) * 0.5;
                draw_w = fw;
                draw_h = fh;
              }
              if (draw_w > 0.0 && draw_h > 0.0) {
                double tl = ((radii.tl_x < radii.tl_y) ? radii.tl_x : radii.tl_y) * backing->scale;
                double tr = ((radii.tr_x < radii.tr_y) ? radii.tr_x : radii.tr_y) * backing->scale;
                double br = ((radii.br_x < radii.br_y) ? radii.br_x : radii.br_y) * backing->scale;
                double bl = ((radii.bl_x < radii.bl_y) ? radii.bl_x : radii.bl_y) * backing->scale;
                int has_radii = (tl > 0.0 || tr > 0.0 || br > 0.0 || bl > 0.0);
                int32_t bx0 = sat_round_i32(dx0, 0, backing->width);
                int32_t by0 = sat_round_i32(dy0, 0, backing->height);
                int32_t bx1 = sat_round_i32(dx1, 0, backing->width);
                int32_t by1 = sat_round_i32(dy1, 0, backing->height);
                if (bx0 < cur_clip.x0) bx0 = cur_clip.x0;
                if (by0 < cur_clip.y0) by0 = cur_clip.y0;
                if (bx1 > cur_clip.x1) bx1 = cur_clip.x1;
                if (by1 > cur_clip.y1) by1 = cur_clip.y1;
                if (bx0 < 0) bx0 = 0;
                if (by0 < 0) by0 = 0;
                if (bx1 > backing->width) bx1 = backing->width;
                if (by1 > backing->height) by1 = backing->height;
                for (int32_t y = by0; y < by1; y++) {
                  double py = (double)y + 0.5;
                  double v = (py - draw_y0) / draw_h;
                  if (v < 0.0 || v >= 1.0) {
                    continue;
                  }
                  int32_t src_y = sat_floor_i32(sy0 + v * sh, 0, img.height - 1);
                  size_t row_off = (size_t)src_y * (size_t)img.width * 4U;
                  for (int32_t x = bx0; x < bx1; x++) {
                    double px = (double)x + 0.5;
                    double u = (px - draw_x0) / draw_w;
                    if (u < 0.0 || u >= 1.0) {
                      continue;
                    }
                    if (has_radii &&
                        !point_in_rounded_rect(px, py, dx0, dy0, dx1, dy1, tl, tr, br, bl)) {
                      continue;
                    }
                    int32_t src_x = sat_floor_i32(sx0 + u * sw, 0, img.width - 1);
                    size_t p_off = row_off + (size_t)src_x * 4U;
                    int32_t sr = (int32_t)img.pixels[p_off + 0U];
                    int32_t sg = (int32_t)img.pixels[p_off + 1U];
                    int32_t sb = (int32_t)img.pixels[p_off + 2U];
                    int32_t sa_raw = (int32_t)img.pixels[p_off + 3U];
                    int32_t sa = (cur_opacity >= 1.0)
                        ? sa_raw
                        : raster_clamp_u8_double(((double)sa_raw / 255.0) * cur_opacity);
                    blend_pixel_in_damage(backing, x, y, dmg_rects, dmg_len, sr, sg, sb, sa);
                  }
                }
              }
            }
          }
        }
        break;
      }
      default:
        ok = 0;
        break;
    }

    if (!ok) {
      break;
    }
    cursor += rec_bytes;
  }

  if (dmg_rects != inline_dmg) {
    free(dmg_rects);
  }
  if (tstack != inline_tstack) {
    free(tstack);
  }
  if (cstack != inline_cstack) {
    free(cstack);
  }
  if (ostack != inline_ostack) {
    free(ostack);
  }
  return ok;
}
