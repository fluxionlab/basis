#include "basis_ui_wire.h"

#include <math.h>
#include <string.h>

_Static_assert(sizeof(double) == 8, "IEEE-754 binary64 required");

uint16_t basis_ui_wire_read_u16_le(const uint8_t *p) {
  return (uint16_t)((uint16_t)p[0] | ((uint16_t)p[1] << 8));
}

uint32_t basis_ui_wire_read_u32_le(const uint8_t *p) {
  return (uint32_t)p[0] |
         ((uint32_t)p[1] << 8) |
         ((uint32_t)p[2] << 16) |
         ((uint32_t)p[3] << 24);
}

int32_t basis_ui_wire_read_i32_le(const uint8_t *p) {
  uint32_t u = basis_ui_wire_read_u32_le(p);
  int32_t v;
  memcpy(&v, &u, sizeof(v));
  return v;
}

double basis_ui_wire_read_f64_le(const uint8_t *p) {
  uint64_t lo = (uint64_t)basis_ui_wire_read_u32_le(p);
  uint64_t hi = (uint64_t)basis_ui_wire_read_u32_le(p + 4);
  uint64_t bits = lo | (hi << 32);
  double v;
  memcpy(&v, &bits, sizeof(v));
  return v;
}

static void write_u16_le(uint8_t *p, uint16_t v) {
  p[0] = (uint8_t)(v & 0xffU);
  p[1] = (uint8_t)((v >> 8) & 0xffU);
}

static void write_u32_le(uint8_t *p, uint32_t v) {
  p[0] = (uint8_t)(v & 0xffU);
  p[1] = (uint8_t)((v >> 8) & 0xffU);
  p[2] = (uint8_t)((v >> 16) & 0xffU);
  p[3] = (uint8_t)((v >> 24) & 0xffU);
}

static void write_i32_le(uint8_t *p, int32_t v) {
  uint32_t u;
  memcpy(&u, &v, sizeof(u));
  write_u32_le(p, u);
}

static void write_f64_le(uint8_t *p, double v) {
  uint64_t bits;
  memcpy(&bits, &v, sizeof(bits));
  write_u32_le(p, (uint32_t)(bits & 0xffffffffULL));
  write_u32_le(p + 4, (uint32_t)(bits >> 32));
}

static double normalize_zero(double v) {
  return v == 0.0 ? 0.0 : v;
}

static int is_finite_double(double v) {
  return isfinite(v) ? 1 : 0;
}

static int align8_u32(uint32_t n, uint32_t *out) {
  if (n > BASIS_UI_MAX_ALIGNED_LEN) {
    return 0;
  }
  uint32_t rem = n & 7U;
  *out = (rem == 0U) ? n : (n + (8U - rem));
  return 1;
}

static int32_t check_zero_pad(const uint8_t *bytes, size_t start, size_t end) {
  for (size_t i = start; i < end; i++) {
    if (bytes[i] != 0U) {
      return BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED;
    }
  }
  return BASIS_UI_WIRE_OK;
}

static int32_t validate_utf16le_units(
    const uint8_t *bytes,
    size_t start,
    int32_t units) {
  int32_t i = 0;
  while (i < units) {
    size_t off = start + (size_t)i * 2U;
    uint16_t u = basis_ui_wire_read_u16_le(bytes + off);
    if (u >= 0xd800U && u <= 0xdbffU) {
      if (i + 1 >= units) {
        return BASIS_UI_WIRE_ERR_INVALID_UTF16;
      }
      uint16_t next = basis_ui_wire_read_u16_le(bytes + off + 2U);
      if (next < 0xdc00U || next > 0xdfffU) {
        return BASIS_UI_WIRE_ERR_INVALID_UTF16;
      }
      i += 2;
    } else if (u >= 0xdc00U && u <= 0xdfffU) {
      return BASIS_UI_WIRE_ERR_INVALID_UTF16;
    } else {
      i += 1;
    }
  }
  return BASIS_UI_WIRE_OK;
}

static int32_t validate_utf16_host_units(const uint16_t *u16, int32_t units) {
  int32_t i = 0;
  while (i < units) {
    uint16_t u = u16[i];
    if (u >= 0xd800U && u <= 0xdbffU) {
      if (i + 1 >= units) {
        return BASIS_UI_WIRE_ERR_INVALID_UTF16;
      }
      uint16_t next = u16[i + 1];
      if (next < 0xdc00U || next > 0xdfffU) {
        return BASIS_UI_WIRE_ERR_INVALID_UTF16;
      }
      i += 2;
    } else if (u >= 0xdc00U && u <= 0xdfffU) {
      return BASIS_UI_WIRE_ERR_INVALID_UTF16;
    } else {
      i += 1;
    }
  }
  return BASIS_UI_WIRE_OK;
}

static int32_t validate_utf16le_slice(
    const uint8_t *bytes,
    size_t start,
    int32_t units,
    size_t rec_end) {
  if (units < 0) {
    return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
  }
  if (rec_end < start) {
    return BASIS_UI_WIRE_ERR_RECORD_TRUNCATED;
  }
  size_t avail = rec_end - start;
  if ((size_t)units > avail / 2U) {
    return BASIS_UI_WIRE_ERR_RECORD_TRUNCATED;
  }
  uint32_t byte_len = (uint32_t)units * 2U;
  uint32_t expected_avail = 0U;
  if (!align8_u32(byte_len, &expected_avail)) {
    return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
  }
  if ((size_t)expected_avail != avail) {
    return BASIS_UI_WIRE_ERR_LENGTH_MISMATCH;
  }
  int32_t pad_rc = check_zero_pad(bytes, start + (size_t)byte_len, rec_end);
  if (pad_rc != BASIS_UI_WIRE_OK) {
    return pad_rc;
  }
  return validate_utf16le_units(bytes, start, units);
}

static int32_t validate_utf16le_pair(
    const uint8_t *bytes,
    size_t start,
    int32_t units_a,
    int32_t units_b,
    size_t rec_end) {
  if (units_a < 0 || units_b < 0) {
    return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
  }
  if (rec_end < start) {
    return BASIS_UI_WIRE_ERR_RECORD_TRUNCATED;
  }
  size_t avail = rec_end - start;
  size_t avail_units = avail / 2U;
  if ((size_t)units_a > avail_units ||
      (size_t)units_b > avail_units - (size_t)units_a) {
    return BASIS_UI_WIRE_ERR_RECORD_TRUNCATED;
  }
  uint32_t bytes_a = (uint32_t)units_a * 2U;
  uint32_t bytes_b = (uint32_t)units_b * 2U;
  uint32_t total_bytes = bytes_a + bytes_b;
  uint32_t expected_avail = 0U;
  if (!align8_u32(total_bytes, &expected_avail)) {
    return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
  }
  if ((size_t)expected_avail != avail) {
    return BASIS_UI_WIRE_ERR_LENGTH_MISMATCH;
  }
  int32_t pad_rc = check_zero_pad(bytes, start + (size_t)total_bytes, rec_end);
  if (pad_rc != BASIS_UI_WIRE_OK) {
    return pad_rc;
  }
  int32_t rc_a = validate_utf16le_units(bytes, start, units_a);
  if (rc_a != BASIS_UI_WIRE_OK) {
    return rc_a;
  }
  return validate_utf16le_units(bytes, start + (size_t)bytes_a, units_b);
}

static int valid_selection_and_marked(
    int32_t text_units,
    int32_t sel_start,
    int32_t sel_end,
    int32_t marked_start,
    int32_t marked_end) {
  if (text_units < 0) {
    return 0;
  }
  if (sel_start < 0 || sel_end < sel_start || sel_end > text_units) {
    return 0;
  }
  int marked_none = (marked_start == -1 && marked_end == -1);
  int marked_valid =
      (marked_start >= 0 && marked_end >= marked_start && marked_end <= text_units);
  return marked_none || marked_valid;
}

static int32_t op_phase(basis_ui_downlink_opcode_t op) {
  switch (op) {
    case BASIS_UI_OP_CREATE_VIEW:
      return 0;
    case BASIS_UI_OP_INSERT_CHILD:
    case BASIS_UI_OP_REMOVE_CHILD:
    case BASIS_UI_OP_REORDER_CHILDREN:
      return 1;
    case BASIS_UI_OP_SET_LAYOUT_FRAME:
    case BASIS_UI_OP_SET_BOX_STYLE:
    case BASIS_UI_OP_SET_SHAPED_TEXT:
    case BASIS_UI_OP_SET_IMAGE:
    case BASIS_UI_OP_SET_SCROLL_PROPS:
    case BASIS_UI_OP_SET_TEXT_INPUT_PROPS:
      return 2;
    case BASIS_UI_OP_DESTROY_VIEW:
      return 3;
  }
  return -1;
}

int32_t basis_ui_wire_cursor_init(
    basis_ui_wire_cursor_t *cur,
    const uint8_t *bytes,
    size_t len) {
  if (cur == NULL || bytes == NULL) {
    return BASIS_UI_WIRE_ERR_INVALID_ARG;
  }
  memset(cur, 0, sizeof(*cur));
  if (len < BASIS_UI_HEADER_BYTES) {
    return BASIS_UI_WIRE_ERR_TOO_SHORT;
  }
  if ((len & 7U) != 0U) {
    return BASIS_UI_WIRE_ERR_BAD_ALIGNMENT;
  }
  if (len > BASIS_UI_MAX_ALIGNED_LEN) {
    return BASIS_UI_WIRE_ERR_LENGTH_MISMATCH;
  }
  if (len > BASIS_UI_MAX_ALIGNED_LEN) {
    return BASIS_UI_WIRE_ERR_LENGTH_MISMATCH;
  }
  uint32_t magic = basis_ui_wire_read_u32_le(bytes + 0);
  if (magic != BASIS_UI_DOWNLINK_MAGIC) {
    return BASIS_UI_WIRE_ERR_BAD_MAGIC;
  }
  int32_t version = basis_ui_wire_read_i32_le(bytes + 4);
  if (version != BASIS_UI_PROTOCOL_VERSION) {
    return BASIS_UI_WIRE_ERR_UNSUPPORTED_VERSION;
  }
  uint32_t total_bytes = basis_ui_wire_read_u32_le(bytes + 8);
  if ((size_t)total_bytes != len) {
    return BASIS_UI_WIRE_ERR_LENGTH_MISMATCH;
  }
  int32_t host_gen = basis_ui_wire_read_i32_le(bytes + 12);
  if (host_gen <= 0) {
    return BASIS_UI_WIRE_ERR_INVALID_HEADER;
  }
  int32_t frame_seq = basis_ui_wire_read_i32_le(bytes + 16);
  if (frame_seq <= 0) {
    return BASIS_UI_WIRE_ERR_INVALID_HEADER;
  }
  int32_t base_seq = basis_ui_wire_read_i32_le(bytes + 20);
  if (base_seq < 0 || frame_seq <= base_seq) {
    return BASIS_UI_WIRE_ERR_INVALID_HEADER;
  }
  int32_t op_count = basis_ui_wire_read_i32_le(bytes + 24);
  if (op_count < 0) {
    return BASIS_UI_WIRE_ERR_INVALID_HEADER;
  }
  int32_t flags = basis_ui_wire_read_i32_le(bytes + 28);
  if ((flags & ~BASIS_UI_FLAG_FULL_SYNC) != 0) {
    return BASIS_UI_WIRE_ERR_INVALID_HEADER;
  }

  cur->bytes = bytes;
  cur->len = len;
  cur->offset = BASIS_UI_HEADER_BYTES;
  cur->decoded_ops = 0;
  cur->last_phase = 0;
  cur->header.host_gen = host_gen;
  cur->header.frame_seq = frame_seq;
  cur->header.base_seq = base_seq;
  cur->header.op_count = op_count;
  cur->header.flags = flags;
  cur->header.total_bytes = total_bytes;
  return BASIS_UI_WIRE_OK;
}

int32_t basis_ui_wire_next_op(
    basis_ui_wire_cursor_t *cur,
    basis_ui_downlink_op_t *out_op) {
  if (cur == NULL || out_op == NULL || cur->bytes == NULL) {
    return BASIS_UI_WIRE_ERR_INVALID_ARG;
  }
  memset(out_op, 0, sizeof(*out_op));
  if (cur->offset >= cur->len) {
    if (cur->decoded_ops != cur->header.op_count) {
      return BASIS_UI_WIRE_ERR_OP_COUNT_MISMATCH;
    }
    return 0;
  }
  if (cur->decoded_ops >= cur->header.op_count) {
    return BASIS_UI_WIRE_ERR_OP_COUNT_MISMATCH;
  }
  size_t remaining = cur->len - cur->offset;
  if (remaining < BASIS_UI_RECORD_HEADER_BYTES) {
    return BASIS_UI_WIRE_ERR_RECORD_TRUNCATED;
  }
  const uint8_t *rec = cur->bytes + cur->offset;
  uint16_t raw_opcode = basis_ui_wire_read_u16_le(rec + 0);
  uint16_t rec_flags = basis_ui_wire_read_u16_le(rec + 2);
  if (rec_flags != 0U) {
    return BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED;
  }
  int32_t rec_len_i32 = basis_ui_wire_read_i32_le(rec + 4);
  if (rec_len_i32 < (int32_t)BASIS_UI_RECORD_HEADER_BYTES || (rec_len_i32 & 7) != 0) {
    return BASIS_UI_WIRE_ERR_BAD_ALIGNMENT;
  }
  size_t rec_len = (size_t)rec_len_i32;
  if (rec_len > remaining) {
    return BASIS_UI_WIRE_ERR_RECORD_TRUNCATED;
  }
  size_t rec_end = cur->offset + rec_len;

  switch (raw_opcode) {
    case BASIS_UI_OP_CREATE_VIEW: {
      if (rec_len != 16U) {
        return BASIS_UI_WIRE_ERR_LENGTH_MISMATCH;
      }
      int32_t view_id = basis_ui_wire_read_i32_le(rec + 8);
      int32_t kind_code = basis_ui_wire_read_i32_le(rec + 12);
      if (view_id <= 0 || kind_code < 1 || kind_code > 10) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      out_op->opcode = BASIS_UI_OP_CREATE_VIEW;
      out_op->view_id = view_id;
      out_op->view_kind = (basis_ui_view_kind_t)kind_code;
      break;
    }
    case BASIS_UI_OP_INSERT_CHILD: {
      if (rec_len != 24U) {
        return BASIS_UI_WIRE_ERR_LENGTH_MISMATCH;
      }
      int32_t parent_id = basis_ui_wire_read_i32_le(rec + 8);
      int32_t child_id = basis_ui_wire_read_i32_le(rec + 12);
      int32_t index = basis_ui_wire_read_i32_le(rec + 16);
      int32_t reserved = basis_ui_wire_read_i32_le(rec + 20);
      if (reserved != 0) {
        return BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED;
      }
      if (parent_id < 0 || child_id <= 0 || index < 0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      out_op->opcode = BASIS_UI_OP_INSERT_CHILD;
      out_op->parent_id = parent_id;
      out_op->child_id = child_id;
      out_op->index = index;
      break;
    }
    case BASIS_UI_OP_REMOVE_CHILD: {
      if (rec_len != 16U) {
        return BASIS_UI_WIRE_ERR_LENGTH_MISMATCH;
      }
      int32_t parent_id = basis_ui_wire_read_i32_le(rec + 8);
      int32_t child_id = basis_ui_wire_read_i32_le(rec + 12);
      if (parent_id < 0 || child_id <= 0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      out_op->opcode = BASIS_UI_OP_REMOVE_CHILD;
      out_op->parent_id = parent_id;
      out_op->child_id = child_id;
      break;
    }
    case BASIS_UI_OP_REORDER_CHILDREN: {
      if (rec_len < 16U) {
        return BASIS_UI_WIRE_ERR_RECORD_TRUNCATED;
      }
      int32_t parent_id = basis_ui_wire_read_i32_le(rec + 8);
      int32_t count = basis_ui_wire_read_i32_le(rec + 12);
      if (parent_id < 0 || count < 0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      if ((size_t)count > (rec_len - 16U) / 4U) {
        return BASIS_UI_WIRE_ERR_RECORD_TRUNCATED;
      }
      uint32_t raw_len = 16U + (uint32_t)count * 4U;
      uint32_t expected_len = 0U;
      if (!align8_u32(raw_len, &expected_len)) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      if ((size_t)expected_len != rec_len) {
        return BASIS_UI_WIRE_ERR_LENGTH_MISMATCH;
      }
      for (int32_t i = 0; i < count; i++) {
        int32_t cid = basis_ui_wire_read_i32_le(rec + 16U + (size_t)i * 4U);
        if (cid <= 0) {
          return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
        }
      }
      int32_t pad_rc = check_zero_pad(cur->bytes, cur->offset + (size_t)raw_len, rec_end);
      if (pad_rc != BASIS_UI_WIRE_OK) {
        return pad_rc;
      }
      out_op->opcode = BASIS_UI_OP_REORDER_CHILDREN;
      out_op->parent_id = parent_id;
      out_op->child_ids_le = rec + 16U;
      out_op->child_count = count;
      break;
    }
    case BASIS_UI_OP_SET_LAYOUT_FRAME: {
      if (rec_len != 48U) {
        return BASIS_UI_WIRE_ERR_LENGTH_MISMATCH;
      }
      int32_t view_id = basis_ui_wire_read_i32_le(rec + 8);
      int32_t reserved = basis_ui_wire_read_i32_le(rec + 12);
      if (reserved != 0) {
        return BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED;
      }
      if (view_id <= 0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      double x = basis_ui_wire_read_f64_le(rec + 16);
      double y = basis_ui_wire_read_f64_le(rec + 24);
      double w = basis_ui_wire_read_f64_le(rec + 32);
      double h = basis_ui_wire_read_f64_le(rec + 40);
      if (!is_finite_double(x) || !is_finite_double(y) ||
          !is_finite_double(w) || w < 0.0 ||
          !is_finite_double(h) || h < 0.0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      out_op->opcode = BASIS_UI_OP_SET_LAYOUT_FRAME;
      out_op->view_id = view_id;
      out_op->x = normalize_zero(x);
      out_op->y = normalize_zero(y);
      out_op->width = normalize_zero(w);
      out_op->height = normalize_zero(h);
      break;
    }
    case BASIS_UI_OP_SET_BOX_STYLE: {
      if (rec_len < 56U) {
        return BASIS_UI_WIRE_ERR_RECORD_TRUNCATED;
      }
      int32_t view_id = basis_ui_wire_read_i32_le(rec + 8);
      if (view_id <= 0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      uint32_t bg_rgba = basis_ui_wire_read_u32_le(rec + 12);
      uint32_t border_rgba = basis_ui_wire_read_u32_le(rec + 16);
      int32_t role_code = basis_ui_wire_read_i32_le(rec + 20);
      if (role_code < 0 || role_code > 7) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      double border_width = basis_ui_wire_read_f64_le(rec + 24);
      double corner_radius = basis_ui_wire_read_f64_le(rec + 32);
      double opacity = basis_ui_wire_read_f64_le(rec + 40);
      int32_t units = basis_ui_wire_read_i32_le(rec + 48);
      int32_t reserved = basis_ui_wire_read_i32_le(rec + 52);
      if (reserved != 0) {
        return BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED;
      }
      int32_t str_rc = validate_utf16le_slice(cur->bytes, cur->offset + 56U, units, rec_end);
      if (str_rc != BASIS_UI_WIRE_OK) {
        return str_rc;
      }
      if (!is_finite_double(border_width) || border_width < 0.0 ||
          !is_finite_double(corner_radius) || corner_radius < 0.0 ||
          !is_finite_double(opacity) || opacity < 0.0 || opacity > 1.0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      out_op->opcode = BASIS_UI_OP_SET_BOX_STYLE;
      out_op->view_id = view_id;
      out_op->bg_rgba = bg_rgba;
      out_op->border_rgba = border_rgba;
      out_op->a11y_role = (basis_ui_a11y_role_t)role_code;
      out_op->border_width = normalize_zero(border_width);
      out_op->corner_radius = normalize_zero(corner_radius);
      out_op->opacity = normalize_zero(opacity);
      out_op->utf16le_bytes = rec + 56U;
      out_op->utf16_units = units;
      break;
    }
    case BASIS_UI_OP_SET_SHAPED_TEXT: {
      if (rec_len < 32U) {
        return BASIS_UI_WIRE_ERR_RECORD_TRUNCATED;
      }
      int32_t view_id = basis_ui_wire_read_i32_le(rec + 8);
      if (view_id <= 0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      int32_t shaped_text_id = basis_ui_wire_read_i32_le(rec + 12);
      uint32_t text_rgba = basis_ui_wire_read_u32_le(rec + 16);
      int32_t units = basis_ui_wire_read_i32_le(rec + 20);
      double font_size = basis_ui_wire_read_f64_le(rec + 24);
      int32_t str_rc = validate_utf16le_slice(cur->bytes, cur->offset + 32U, units, rec_end);
      if (str_rc != BASIS_UI_WIRE_OK) {
        return str_rc;
      }
      if (shaped_text_id < 0 || shaped_text_id > BASIS_UI_MAX_SHAPED_TEXT_ID ||
          !is_finite_double(font_size) || font_size <= 0.0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      out_op->opcode = BASIS_UI_OP_SET_SHAPED_TEXT;
      out_op->view_id = view_id;
      out_op->shaped_text_id = shaped_text_id;
      out_op->text_rgba = text_rgba;
      out_op->font_size = font_size;
      out_op->utf16le_bytes = rec + 32U;
      out_op->utf16_units = units;
      break;
    }
    case BASIS_UI_OP_SET_IMAGE: {
      if (rec_len < 24U) {
        return BASIS_UI_WIRE_ERR_RECORD_TRUNCATED;
      }
      int32_t view_id = basis_ui_wire_read_i32_le(rec + 8);
      int32_t request_id = basis_ui_wire_read_i32_le(rec + 12);
      if (view_id <= 0 || request_id < 0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      uint32_t tint_rgba = basis_ui_wire_read_u32_le(rec + 16);
      int32_t units = basis_ui_wire_read_i32_le(rec + 20);
      int32_t str_rc = validate_utf16le_slice(cur->bytes, cur->offset + 24U, units, rec_end);
      if (str_rc != BASIS_UI_WIRE_OK) {
        return str_rc;
      }
      out_op->opcode = BASIS_UI_OP_SET_IMAGE;
      out_op->view_id = view_id;
      out_op->request_id = request_id;
      out_op->tint_rgba = tint_rgba;
      out_op->utf16le_bytes = rec + 24U;
      out_op->utf16_units = units;
      break;
    }
    case BASIS_UI_OP_DESTROY_VIEW: {
      if (rec_len != 16U) {
        return BASIS_UI_WIRE_ERR_LENGTH_MISMATCH;
      }
      int32_t view_id = basis_ui_wire_read_i32_le(rec + 8);
      int32_t reserved = basis_ui_wire_read_i32_le(rec + 12);
      if (reserved != 0) {
        return BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED;
      }
      if (view_id <= 0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      out_op->opcode = BASIS_UI_OP_DESTROY_VIEW;
      out_op->view_id = view_id;
      break;
    }
    case BASIS_UI_OP_SET_SCROLL_PROPS: {
      if (rec_len != 48U) {
        return BASIS_UI_WIRE_ERR_LENGTH_MISMATCH;
      }
      int32_t view_id = basis_ui_wire_read_i32_le(rec + 8);
      if (view_id <= 0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      int32_t scroll_flags = basis_ui_wire_read_i32_le(rec + 12);
      if ((scroll_flags & ~BASIS_UI_SCROLL_FLAGS_VALID_MASK) != 0) {
        return BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED;
      }
      double cw = basis_ui_wire_read_f64_le(rec + 16);
      double ch = basis_ui_wire_read_f64_le(rec + 24);
      double ox = basis_ui_wire_read_f64_le(rec + 32);
      double oy = basis_ui_wire_read_f64_le(rec + 40);
      if (!is_finite_double(cw) || cw < 0.0 ||
          !is_finite_double(ch) || ch < 0.0 ||
          !is_finite_double(ox) || ox < 0.0 ||
          !is_finite_double(oy) || oy < 0.0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      out_op->opcode = BASIS_UI_OP_SET_SCROLL_PROPS;
      out_op->view_id = view_id;
      out_op->scroll_flags = scroll_flags;
      out_op->content_width = normalize_zero(cw);
      out_op->content_height = normalize_zero(ch);
      out_op->offset_x = normalize_zero(ox);
      out_op->offset_y = normalize_zero(oy);
      break;
    }
    case BASIS_UI_OP_SET_TEXT_INPUT_PROPS: {
      if (rec_len < 64U) {
        return BASIS_UI_WIRE_ERR_RECORD_TRUNCATED;
      }
      int32_t view_id = basis_ui_wire_read_i32_le(rec + 8);
      if (view_id <= 0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      int32_t basis_version = basis_ui_wire_read_i32_le(rec + 12);
      int32_t sel_start = basis_ui_wire_read_i32_le(rec + 16);
      int32_t sel_end = basis_ui_wire_read_i32_le(rec + 20);
      int32_t marked_start = basis_ui_wire_read_i32_le(rec + 24);
      int32_t marked_end = basis_ui_wire_read_i32_le(rec + 28);
      int32_t input_flags = basis_ui_wire_read_i32_le(rec + 32);
      if ((input_flags & ~BASIS_UI_TEXT_INPUT_FLAGS_VALID_MASK) != 0) {
        return BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED;
      }
      int32_t autofill_code = basis_ui_wire_read_i32_le(rec + 36);
      if (autofill_code < 0 || autofill_code > 1) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      uint32_t text_rgba = basis_ui_wire_read_u32_le(rec + 40);
      uint32_t reserved0 = basis_ui_wire_read_u32_le(rec + 44);
      if (reserved0 != 0U) {
        return BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED;
      }
      double font_size = basis_ui_wire_read_f64_le(rec + 48);
      int32_t text_units = basis_ui_wire_read_i32_le(rec + 56);
      int32_t placeholder_units = basis_ui_wire_read_i32_le(rec + 60);
      int32_t str_rc = validate_utf16le_pair(
          cur->bytes, cur->offset + 64U, text_units, placeholder_units, rec_end);
      if (str_rc != BASIS_UI_WIRE_OK) {
        return str_rc;
      }
      if (basis_version < 0 || !is_finite_double(font_size) || font_size <= 0.0 ||
          !valid_selection_and_marked(
              text_units, sel_start, sel_end, marked_start, marked_end)) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      out_op->opcode = BASIS_UI_OP_SET_TEXT_INPUT_PROPS;
      out_op->view_id = view_id;
      out_op->basis_version = basis_version;
      out_op->sel_start = sel_start;
      out_op->sel_end = sel_end;
      out_op->marked_start = marked_start;
      out_op->marked_end = marked_end;
      out_op->input_flags = input_flags;
      out_op->autofill_kind = (basis_ui_autofill_kind_t)autofill_code;
      out_op->text_rgba = text_rgba;
      out_op->font_size = font_size;
      out_op->utf16le_bytes = rec + 64U;
      out_op->utf16_units = text_units;
      out_op->placeholder_utf16le_bytes = rec + 64U + (size_t)text_units * 2U;
      out_op->placeholder_utf16_units = placeholder_units;
      break;
    }
    default:
      return BASIS_UI_WIRE_ERR_UNKNOWN_OPCODE;
  }

  int32_t phase = op_phase(out_op->opcode);
  if (phase < cur->last_phase) {
    return BASIS_UI_WIRE_ERR_INVALID_OP_ORDER;
  }
  cur->last_phase = phase;
  cur->decoded_ops += 1;
  cur->offset = rec_end;
  return 1;
}

int32_t basis_ui_wire_validate_frame(
    const uint8_t *bytes,
    size_t len,
    basis_ui_frame_header_t *out_header) {
  basis_ui_wire_cursor_t cur;
  int32_t rc = basis_ui_wire_cursor_init(&cur, bytes, len);
  if (rc != BASIS_UI_WIRE_OK) {
    return rc;
  }
  basis_ui_downlink_op_t op;
  while ((rc = basis_ui_wire_next_op(&cur, &op)) == 1) {
    /* validate all records */
  }
  if (rc < 0) {
    return rc;
  }
  if (out_header != NULL) {
    *out_header = cur.header;
  }
  return BASIS_UI_WIRE_OK;
}

static int32_t validate_and_size_event(
    const basis_ui_uplink_event_t *ev,
    size_t *out_len,
    int32_t *out_aux) {
  if (ev == NULL || out_len == NULL || out_aux == NULL) {
    return BASIS_UI_WIRE_ERR_INVALID_ARG;
  }
  *out_len = 0;
  *out_aux = 0;
  if (ev->host_gen <= 0 || ev->event_seq <= 0) {
    return BASIS_UI_WIRE_ERR_INVALID_HEADER;
  }
  switch (ev->kind) {
    case BASIS_UI_UPLINK_PRESS:
      if (ev->view_id <= 0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      *out_len = 32U;
      *out_aux = 0;
      return BASIS_UI_WIRE_OK;
    case BASIS_UI_UPLINK_POINTER_DOWN:
    case BASIS_UI_UPLINK_POINTER_UP:
    case BASIS_UI_UPLINK_POINTER_CANCEL:
      if (ev->view_id <= 0 || !is_finite_double(ev->x) || !is_finite_double(ev->y)) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      *out_len = 48U;
      *out_aux = 0;
      return BASIS_UI_WIRE_OK;
    case BASIS_UI_UPLINK_IMAGE_LOADED:
      if (ev->view_id <= 0 || ev->request_id <= 0 ||
          !is_finite_double(ev->width) || ev->width < 0.0 ||
          !is_finite_double(ev->height) || ev->height < 0.0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      *out_len = 48U;
      *out_aux = ev->request_id;
      return BASIS_UI_WIRE_OK;
    case BASIS_UI_UPLINK_IMAGE_FAILED:
      if (ev->view_id <= 0 || ev->request_id <= 0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      *out_len = 32U;
      *out_aux = ev->request_id;
      return BASIS_UI_WIRE_OK;
    case BASIS_UI_UPLINK_ENVIRONMENT_CHANGED:
      if (ev->view_id != 0 || (ev->dark_mode != 0 && ev->dark_mode != 1) ||
          !is_finite_double(ev->width) || ev->width <= 0.0 ||
          !is_finite_double(ev->height) || ev->height <= 0.0 ||
          !is_finite_double(ev->scale) || ev->scale <= 0.0 ||
          !is_finite_double(ev->safe_top) || ev->safe_top < 0.0 ||
          !is_finite_double(ev->safe_left) || ev->safe_left < 0.0 ||
          !is_finite_double(ev->safe_bottom) || ev->safe_bottom < 0.0 ||
          !is_finite_double(ev->safe_right) || ev->safe_right < 0.0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      *out_len = 88U;
      *out_aux = ev->dark_mode;
      return BASIS_UI_WIRE_OK;
    case BASIS_UI_UPLINK_SCROLL_CHANGED:
      if (ev->view_id <= 0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      if ((ev->scroll_flags & ~BASIS_UI_SCROLL_EVENT_FLAGS_VALID_MASK) != 0) {
        return BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED;
      }
      if (!is_finite_double(ev->offset_x) || ev->offset_x < 0.0 ||
          !is_finite_double(ev->offset_y) || ev->offset_y < 0.0 ||
          !is_finite_double(ev->viewport_w) || ev->viewport_w < 0.0 ||
          !is_finite_double(ev->viewport_h) || ev->viewport_h < 0.0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      *out_len = 64U;
      *out_aux = ev->scroll_flags;
      return BASIS_UI_WIRE_OK;
    case BASIS_UI_UPLINK_TEXT_INPUT_SNAPSHOT: {
      if (ev->view_id <= 0 || ev->input_version <= 0 || ev->text_utf16_units < 0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      if ((ev->input_flags & ~BASIS_UI_TEXT_INPUT_EVENT_FLAGS_VALID_MASK) != 0) {
        return BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED;
      }
      if (!valid_selection_and_marked(
              ev->text_utf16_units,
              ev->sel_start,
              ev->sel_end,
              ev->marked_start,
              ev->marked_end)) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      if (ev->text_utf16_units > 0 &&
          ev->text_utf16 == NULL &&
          ev->text_utf16le_bytes == NULL) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      if ((uint32_t)ev->text_utf16_units > (BASIS_UI_MAX_ALIGNED_LEN - 64U) / 2U) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      if (ev->text_utf16_units > 0) {
        int32_t utf_rc = (ev->text_utf16 != NULL)
            ? validate_utf16_host_units(ev->text_utf16, ev->text_utf16_units)
            : validate_utf16le_units(ev->text_utf16le_bytes, 0U, ev->text_utf16_units);
        if (utf_rc != BASIS_UI_WIRE_OK) {
          return utf_rc;
        }
      }
      uint32_t aligned = 0U;
      if (!align8_u32(64U + (uint32_t)ev->text_utf16_units * 2U, &aligned)) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      *out_len = (size_t)aligned;
      *out_aux = 0;
      return BASIS_UI_WIRE_OK;
    }
    case BASIS_UI_UPLINK_TEXT_INPUT_FOCUS:
      if (ev->view_id <= 0 || (ev->focused != 0 && ev->focused != 1)) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      *out_len = 40U;
      *out_aux = 0;
      return BASIS_UI_WIRE_OK;
  }
  return BASIS_UI_WIRE_ERR_UNKNOWN_OPCODE;
}

int32_t basis_ui_wire_event_encoded_size(
    const basis_ui_uplink_event_t *ev,
    size_t *out_len) {
  int32_t aux = 0;
  return validate_and_size_event(ev, out_len, &aux);
}

int32_t basis_ui_wire_encode_event(
    const basis_ui_uplink_event_t *ev,
    uint8_t *buf,
    size_t buf_cap,
    size_t *out_len) {
  if (ev == NULL || buf == NULL || out_len == NULL) {
    return BASIS_UI_WIRE_ERR_INVALID_ARG;
  }
  size_t total_bytes = 0;
  int32_t aux = 0;
  int32_t rc = validate_and_size_event(ev, &total_bytes, &aux);
  if (rc != BASIS_UI_WIRE_OK) {
    *out_len = 0;
    return rc;
  }
  if (buf_cap < total_bytes) {
    *out_len = 0;
    return BASIS_UI_WIRE_ERR_BUFFER_TOO_SMALL;
  }
  write_u32_le(buf + 0, BASIS_UI_UPLINK_MAGIC);
  write_i32_le(buf + 4, BASIS_UI_PROTOCOL_VERSION);
  write_u32_le(buf + 8, (uint32_t)total_bytes);
  write_i32_le(buf + 12, ev->host_gen);
  write_i32_le(buf + 16, ev->event_seq);
  write_i32_le(buf + 20, ev->view_id);
  write_i32_le(buf + 24, (int32_t)ev->kind);
  write_i32_le(buf + 28, aux);

  switch (ev->kind) {
    case BASIS_UI_UPLINK_PRESS:
    case BASIS_UI_UPLINK_IMAGE_FAILED:
      break;
    case BASIS_UI_UPLINK_POINTER_DOWN:
    case BASIS_UI_UPLINK_POINTER_UP:
    case BASIS_UI_UPLINK_POINTER_CANCEL:
      write_f64_le(buf + 32, normalize_zero(ev->x));
      write_f64_le(buf + 40, normalize_zero(ev->y));
      break;
    case BASIS_UI_UPLINK_IMAGE_LOADED:
      write_f64_le(buf + 32, normalize_zero(ev->width));
      write_f64_le(buf + 40, normalize_zero(ev->height));
      break;
    case BASIS_UI_UPLINK_ENVIRONMENT_CHANGED:
      write_f64_le(buf + 32, ev->width);
      write_f64_le(buf + 40, ev->height);
      write_f64_le(buf + 48, ev->scale);
      write_f64_le(buf + 56, normalize_zero(ev->safe_top));
      write_f64_le(buf + 64, normalize_zero(ev->safe_left));
      write_f64_le(buf + 72, normalize_zero(ev->safe_bottom));
      write_f64_le(buf + 80, normalize_zero(ev->safe_right));
      break;
    case BASIS_UI_UPLINK_SCROLL_CHANGED:
      write_f64_le(buf + 32, normalize_zero(ev->offset_x));
      write_f64_le(buf + 40, normalize_zero(ev->offset_y));
      write_f64_le(buf + 48, normalize_zero(ev->viewport_w));
      write_f64_le(buf + 56, normalize_zero(ev->viewport_h));
      break;
    case BASIS_UI_UPLINK_TEXT_INPUT_SNAPSHOT: {
      write_i32_le(buf + 32, ev->input_version);
      write_i32_le(buf + 36, ev->sel_start);
      write_i32_le(buf + 40, ev->sel_end);
      write_i32_le(buf + 44, ev->marked_start);
      write_i32_le(buf + 48, ev->marked_end);
      write_i32_le(buf + 52, ev->input_flags);
      write_i32_le(buf + 56, ev->text_utf16_units);
      write_i32_le(buf + 60, 0);
      size_t str_bytes = (size_t)ev->text_utf16_units * 2U;
      if (ev->text_utf16_units > 0) {
        if (ev->text_utf16 != NULL) {
          for (int32_t i = 0; i < ev->text_utf16_units; i++) {
            write_u16_le(buf + 64U + (size_t)i * 2U, ev->text_utf16[i]);
          }
        } else {
          memcpy(buf + 64U, ev->text_utf16le_bytes, str_bytes);
        }
      }
      if (64U + str_bytes < total_bytes) {
        memset(buf + 64U + str_bytes, 0, total_bytes - (64U + str_bytes));
      }
      break;
    }
    case BASIS_UI_UPLINK_TEXT_INPUT_FOCUS:
      write_i32_le(buf + 32, ev->focused);
      write_i32_le(buf + 36, 0);
      break;
  }

  *out_len = total_bytes;
  return BASIS_UI_WIRE_OK;
}

int32_t basis_ui_wire_decode_event(
    const uint8_t *bytes,
    size_t len,
    basis_ui_uplink_event_t *out_ev) {
  if (bytes == NULL || out_ev == NULL) {
    return BASIS_UI_WIRE_ERR_INVALID_ARG;
  }
  memset(out_ev, 0, sizeof(*out_ev));
  if (len < BASIS_UI_HEADER_BYTES) {
    return BASIS_UI_WIRE_ERR_TOO_SHORT;
  }
  if ((len & 7U) != 0U) {
    return BASIS_UI_WIRE_ERR_BAD_ALIGNMENT;
  }
  if (len > BASIS_UI_MAX_ALIGNED_LEN) {
    return BASIS_UI_WIRE_ERR_LENGTH_MISMATCH;
  }
  uint32_t magic = basis_ui_wire_read_u32_le(bytes + 0);
  if (magic != BASIS_UI_UPLINK_MAGIC) {
    return BASIS_UI_WIRE_ERR_BAD_MAGIC;
  }
  int32_t version = basis_ui_wire_read_i32_le(bytes + 4);
  if (version != BASIS_UI_PROTOCOL_VERSION) {
    return BASIS_UI_WIRE_ERR_UNSUPPORTED_VERSION;
  }
  uint32_t total_bytes = basis_ui_wire_read_u32_le(bytes + 8);
  if ((size_t)total_bytes != len) {
    return BASIS_UI_WIRE_ERR_LENGTH_MISMATCH;
  }
  int32_t host_gen = basis_ui_wire_read_i32_le(bytes + 12);
  if (host_gen <= 0) {
    return BASIS_UI_WIRE_ERR_INVALID_HEADER;
  }
  int32_t event_seq = basis_ui_wire_read_i32_le(bytes + 16);
  if (event_seq <= 0) {
    return BASIS_UI_WIRE_ERR_INVALID_HEADER;
  }
  int32_t view_id = basis_ui_wire_read_i32_le(bytes + 20);
  int32_t kind_code = basis_ui_wire_read_i32_le(bytes + 24);
  int32_t aux = basis_ui_wire_read_i32_le(bytes + 28);

  out_ev->host_gen = host_gen;
  out_ev->event_seq = event_seq;
  out_ev->view_id = view_id;

  switch (kind_code) {
    case BASIS_UI_UPLINK_PRESS:
      if (len != 32U) {
        return BASIS_UI_WIRE_ERR_LENGTH_MISMATCH;
      }
      if (view_id <= 0 || aux != 0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      out_ev->kind = BASIS_UI_UPLINK_PRESS;
      return BASIS_UI_WIRE_OK;
    case BASIS_UI_UPLINK_POINTER_DOWN:
    case BASIS_UI_UPLINK_POINTER_UP:
    case BASIS_UI_UPLINK_POINTER_CANCEL: {
      if (len != 48U) {
        return BASIS_UI_WIRE_ERR_LENGTH_MISMATCH;
      }
      if (view_id <= 0 || aux != 0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      double x = basis_ui_wire_read_f64_le(bytes + 32);
      double y = basis_ui_wire_read_f64_le(bytes + 40);
      if (!is_finite_double(x) || !is_finite_double(y)) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      out_ev->kind = (basis_ui_uplink_kind_t)kind_code;
      out_ev->x = normalize_zero(x);
      out_ev->y = normalize_zero(y);
      return BASIS_UI_WIRE_OK;
    }
    case BASIS_UI_UPLINK_IMAGE_LOADED: {
      if (len != 48U) {
        return BASIS_UI_WIRE_ERR_LENGTH_MISMATCH;
      }
      if (view_id <= 0 || aux <= 0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      double w = basis_ui_wire_read_f64_le(bytes + 32);
      double h = basis_ui_wire_read_f64_le(bytes + 40);
      if (!is_finite_double(w) || w < 0.0 || !is_finite_double(h) || h < 0.0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      out_ev->kind = BASIS_UI_UPLINK_IMAGE_LOADED;
      out_ev->request_id = aux;
      out_ev->width = normalize_zero(w);
      out_ev->height = normalize_zero(h);
      return BASIS_UI_WIRE_OK;
    }
    case BASIS_UI_UPLINK_IMAGE_FAILED:
      if (len != 32U) {
        return BASIS_UI_WIRE_ERR_LENGTH_MISMATCH;
      }
      if (view_id <= 0 || aux <= 0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      out_ev->kind = BASIS_UI_UPLINK_IMAGE_FAILED;
      out_ev->request_id = aux;
      return BASIS_UI_WIRE_OK;
    case BASIS_UI_UPLINK_ENVIRONMENT_CHANGED: {
      if (len != 88U) {
        return BASIS_UI_WIRE_ERR_LENGTH_MISMATCH;
      }
      if (view_id != 0 || (aux != 0 && aux != 1)) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      double w = basis_ui_wire_read_f64_le(bytes + 32);
      double h = basis_ui_wire_read_f64_le(bytes + 40);
      double scale = basis_ui_wire_read_f64_le(bytes + 48);
      double st = basis_ui_wire_read_f64_le(bytes + 56);
      double sl = basis_ui_wire_read_f64_le(bytes + 64);
      double sb = basis_ui_wire_read_f64_le(bytes + 72);
      double sr = basis_ui_wire_read_f64_le(bytes + 80);
      if (!is_finite_double(w) || w <= 0.0 ||
          !is_finite_double(h) || h <= 0.0 ||
          !is_finite_double(scale) || scale <= 0.0 ||
          !is_finite_double(st) || st < 0.0 ||
          !is_finite_double(sl) || sl < 0.0 ||
          !is_finite_double(sb) || sb < 0.0 ||
          !is_finite_double(sr) || sr < 0.0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      out_ev->kind = BASIS_UI_UPLINK_ENVIRONMENT_CHANGED;
      out_ev->dark_mode = aux;
      out_ev->width = w;
      out_ev->height = h;
      out_ev->scale = scale;
      out_ev->safe_top = normalize_zero(st);
      out_ev->safe_left = normalize_zero(sl);
      out_ev->safe_bottom = normalize_zero(sb);
      out_ev->safe_right = normalize_zero(sr);
      return BASIS_UI_WIRE_OK;
    }
    case BASIS_UI_UPLINK_SCROLL_CHANGED: {
      if (len != 64U) {
        return BASIS_UI_WIRE_ERR_LENGTH_MISMATCH;
      }
      if (view_id <= 0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      if ((aux & ~BASIS_UI_SCROLL_EVENT_FLAGS_VALID_MASK) != 0) {
        return BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED;
      }
      double ox = basis_ui_wire_read_f64_le(bytes + 32);
      double oy = basis_ui_wire_read_f64_le(bytes + 40);
      double vw = basis_ui_wire_read_f64_le(bytes + 48);
      double vh = basis_ui_wire_read_f64_le(bytes + 56);
      if (!is_finite_double(ox) || ox < 0.0 ||
          !is_finite_double(oy) || oy < 0.0 ||
          !is_finite_double(vw) || vw < 0.0 ||
          !is_finite_double(vh) || vh < 0.0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      out_ev->kind = BASIS_UI_UPLINK_SCROLL_CHANGED;
      out_ev->scroll_flags = aux;
      out_ev->offset_x = normalize_zero(ox);
      out_ev->offset_y = normalize_zero(oy);
      out_ev->viewport_w = normalize_zero(vw);
      out_ev->viewport_h = normalize_zero(vh);
      return BASIS_UI_WIRE_OK;
    }
    case BASIS_UI_UPLINK_TEXT_INPUT_SNAPSHOT: {
      if (len < 64U) {
        return BASIS_UI_WIRE_ERR_RECORD_TRUNCATED;
      }
      if (view_id <= 0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      if (aux != 0) {
        return BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED;
      }
      int32_t ver = basis_ui_wire_read_i32_le(bytes + 32);
      int32_t sel_start = basis_ui_wire_read_i32_le(bytes + 36);
      int32_t sel_end = basis_ui_wire_read_i32_le(bytes + 40);
      int32_t marked_start = basis_ui_wire_read_i32_le(bytes + 44);
      int32_t marked_end = basis_ui_wire_read_i32_le(bytes + 48);
      int32_t input_flags = basis_ui_wire_read_i32_le(bytes + 52);
      if ((input_flags & ~BASIS_UI_TEXT_INPUT_EVENT_FLAGS_VALID_MASK) != 0) {
        return BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED;
      }
      int32_t text_units = basis_ui_wire_read_i32_le(bytes + 56);
      int32_t reserved = basis_ui_wire_read_i32_le(bytes + 60);
      if (reserved != 0) {
        return BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED;
      }
      int32_t str_rc = validate_utf16le_slice(bytes, 64U, text_units, len);
      if (str_rc != BASIS_UI_WIRE_OK) {
        return str_rc;
      }
      if (ver <= 0 ||
          !valid_selection_and_marked(
              text_units, sel_start, sel_end, marked_start, marked_end)) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      out_ev->kind = BASIS_UI_UPLINK_TEXT_INPUT_SNAPSHOT;
      out_ev->input_version = ver;
      out_ev->sel_start = sel_start;
      out_ev->sel_end = sel_end;
      out_ev->marked_start = marked_start;
      out_ev->marked_end = marked_end;
      out_ev->input_flags = input_flags;
      out_ev->focused = (input_flags & BASIS_UI_TEXT_INPUT_EVENT_FLAG_FOCUSED) != 0 ? 1 : 0;
      out_ev->text_utf16le_bytes = bytes + 64U;
      out_ev->text_utf16_units = text_units;
      return BASIS_UI_WIRE_OK;
    }
    case BASIS_UI_UPLINK_TEXT_INPUT_FOCUS: {
      if (len != 40U) {
        return BASIS_UI_WIRE_ERR_LENGTH_MISMATCH;
      }
      if (view_id <= 0) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      if (aux != 0) {
        return BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED;
      }
      int32_t focused = basis_ui_wire_read_i32_le(bytes + 32);
      int32_t reserved = basis_ui_wire_read_i32_le(bytes + 36);
      if (focused != 0 && focused != 1) {
        return BASIS_UI_WIRE_ERR_INVALID_PAYLOAD;
      }
      if (reserved != 0) {
        return BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED;
      }
      out_ev->kind = BASIS_UI_UPLINK_TEXT_INPUT_FOCUS;
      out_ev->focused = focused;
      return BASIS_UI_WIRE_OK;
    }
    default:
      return BASIS_UI_WIRE_ERR_UNKNOWN_OPCODE;
  }
}

const char *basis_ui_view_kind_name(basis_ui_view_kind_t kind) {
  switch (kind) {
    case BASIS_UI_VIEW_COLUMN:
      return "Column";
    case BASIS_UI_VIEW_ROW:
      return "Row";
    case BASIS_UI_VIEW_STACK:
      return "Stack";
    case BASIS_UI_VIEW_BOX:
      return "Box";
    case BASIS_UI_VIEW_TEXT:
      return "Text";
    case BASIS_UI_VIEW_BUTTON:
      return "Button";
    case BASIS_UI_VIEW_IMAGE:
      return "Image";
    case BASIS_UI_VIEW_SCROLL_VIEW:
      return "ScrollView";
    case BASIS_UI_VIEW_TEXT_FIELD:
      return "TextField";
    case BASIS_UI_VIEW_MULTILINE_TEXT_FIELD:
      return "MultilineTextField";
  }
  return "Unknown";
}

const char *basis_ui_a11y_role_name(basis_ui_a11y_role_t role) {
  switch (role) {
    case BASIS_UI_A11Y_NONE:
      return "None";
    case BASIS_UI_A11Y_GROUP:
      return "Group";
    case BASIS_UI_A11Y_TEXT:
      return "Text";
    case BASIS_UI_A11Y_BUTTON:
      return "Button";
    case BASIS_UI_A11Y_IMAGE:
      return "Image";
    case BASIS_UI_A11Y_HEADER:
      return "Header";
    case BASIS_UI_A11Y_TEXT_FIELD:
      return "TextField";
    case BASIS_UI_A11Y_SCROLL_AREA:
      return "ScrollArea";
  }
  return "Unknown";
}

const char *basis_ui_autofill_kind_name(basis_ui_autofill_kind_t kind) {
  switch (kind) {
    case BASIS_UI_AUTOFILL_NONE:
      return "None";
    case BASIS_UI_AUTOFILL_ONE_TIME_CODE:
      return "OneTimeCode";
  }
  return "Unknown";
}
