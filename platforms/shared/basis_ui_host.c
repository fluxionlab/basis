#include "basis_ui_host.h"

#include <inttypes.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>

static void destroy_text_obj(void *ctx, int32_t shaped_text_id, void *native_obj) {
  (void)shaped_text_id;
  basis_ui_host_t *host = (basis_ui_host_t *)ctx;
  basis_ui_text_obj_t *obj = (basis_ui_text_obj_t *)native_obj;
  if (obj != NULL) {
    free(obj->utf16);
    free(obj);
  }
  if (host != NULL) {
    host->destroyed_text_objs += 1;
  }
}

static int push_i32(int32_t **arr, size_t *len, size_t *cap, int32_t val) {
  if (*len == *cap) {
    size_t next_cap = (*cap == 0) ? 8U : (*cap * 2U);
    int32_t *next = (int32_t *)malloc(next_cap * sizeof(int32_t));
    if (next == NULL) {
      return 0;
    }
    if (*len > 0 && *arr != NULL) {
      memcpy(next, *arr, (*len) * sizeof(int32_t));
    }
    free(*arr);
    *arr = next;
    *cap = next_cap;
  }
  (*arr)[(*len)++] = val;
  return 1;
}

static int insert_i32_at(int32_t **arr, size_t *len, size_t *cap, size_t idx, int32_t val) {
  if (idx > *len) {
    idx = *len;
  }
  if (!push_i32(arr, len, cap, val)) {
    return 0;
  }
  /* Move tail right by 1 to place val at idx. */
  for (size_t i = *len - 1U; i > idx; i--) {
    (*arr)[i] = (*arr)[i - 1U];
  }
  (*arr)[idx] = val;
  return 1;
}

static void remove_i32_first(int32_t *arr, size_t *len, int32_t target) {
  for (size_t i = 0; i < *len; i++) {
    if (arr[i] == target) {
      for (size_t j = i + 1U; j < *len; j++) {
        arr[j - 1U] = arr[j];
      }
      *len -= 1U;
      return;
    }
  }
}

static void free_canvas_a11y_nodes(basis_ui_canvas_a11y_node_t *nodes, size_t count) {
  if (nodes == NULL) {
    return;
  }
  for (size_t i = 0; i < count; i++) {
    free(nodes[i].label);
    free(nodes[i].value);
  }
  free(nodes);
}

static void free_view(basis_ui_view_t *v) {
  if (v == NULL) {
    return;
  }
  free(v->children);
  free(v->a11y_label);
  free(v->test_id);
  free(v->text);
  free(v->image_source);
  free(v->image_decoded_rgba8);
  free(v->text_input_text);
  free(v->text_input_placeholder);
  free(v->canvas_held_text_ids);
  free_canvas_a11y_nodes(v->canvas_a11y_nodes, v->canvas_a11y_node_count);
  basis_ui_canvas_backing_destroy(v->canvas_backing);
  free(v);
}

static double sanitize_non_neg_double(double v) {
  return (isfinite(v) && v > 0.0) ? v : 0.0;
}

static int utf16_equals_utf16le(
    const uint16_t *cur,
    int32_t cur_len,
    const uint8_t *le_bytes,
    int32_t le_units) {
  if (cur_len != le_units) {
    return 0;
  }
  for (int32_t i = 0; i < cur_len; i++) {
    if (cur[i] != basis_ui_wire_read_u16_le(le_bytes + (size_t)i * 2U)) {
      return 0;
    }
  }
  return 1;
}

static int copy_utf16_host_slice(
    const uint16_t *src,
    int32_t units,
    uint16_t **dst,
    int32_t *dst_len) {
  free(*dst);
  *dst = NULL;
  *dst_len = 0;
  if (units <= 0) {
    return 1;
  }
  uint16_t *buf = (uint16_t *)malloc((size_t)units * sizeof(uint16_t));
  if (buf == NULL) {
    return 0;
  }
  memcpy(buf, src, (size_t)units * sizeof(uint16_t));
  *dst = buf;
  *dst_len = units;
  return 1;
}

static int utf8_to_utf16_alloc(
    const char *utf8,
    uint16_t **out_u16,
    int32_t *out_len) {
  *out_u16 = NULL;
  *out_len = 0;
  if (utf8 == NULL) {
    return 0;
  }
  size_t byte_len = strlen(utf8);
  if (byte_len == 0U) {
    return 1;
  }
  /* UTF-16 code unit count is never greater than UTF-8 byte count. */
  uint16_t *buf = (uint16_t *)malloc(byte_len * sizeof(uint16_t));
  if (buf == NULL) {
    return 0;
  }
  size_t i = 0;
  int32_t n = 0;
  const unsigned char *s = (const unsigned char *)utf8;
  while (i < byte_len) {
    uint32_t cp = 0;
    unsigned char c0 = s[i];
    if (c0 < 0x80U) {
      cp = c0;
      i += 1U;
    } else if ((c0 & 0xe0U) == 0xc0U && i + 1U < byte_len) {
      unsigned char c1 = s[i + 1U];
      if ((c1 & 0xc0U) != 0x80U) {
        free(buf);
        return 0;
      }
      cp = ((uint32_t)(c0 & 0x1fU) << 6) | (uint32_t)(c1 & 0x3fU);
      if (cp < 0x80U) {
        free(buf);
        return 0;
      }
      i += 2U;
    } else if ((c0 & 0xf0U) == 0xe0U && i + 2U < byte_len) {
      unsigned char c1 = s[i + 1U];
      unsigned char c2 = s[i + 2U];
      if ((c1 & 0xc0U) != 0x80U || (c2 & 0xc0U) != 0x80U) {
        free(buf);
        return 0;
      }
      cp = ((uint32_t)(c0 & 0x0fU) << 12) |
           ((uint32_t)(c1 & 0x3fU) << 6) |
           (uint32_t)(c2 & 0x3fU);
      if (cp < 0x800U || (cp >= 0xd800U && cp <= 0xdfffU)) {
        free(buf);
        return 0;
      }
      i += 3U;
    } else if ((c0 & 0xf8U) == 0xf0U && i + 3U < byte_len) {
      unsigned char c1 = s[i + 1U];
      unsigned char c2 = s[i + 2U];
      unsigned char c3 = s[i + 3U];
      if ((c1 & 0xc0U) != 0x80U || (c2 & 0xc0U) != 0x80U || (c3 & 0xc0U) != 0x80U) {
        free(buf);
        return 0;
      }
      cp = ((uint32_t)(c0 & 0x07U) << 18) |
           ((uint32_t)(c1 & 0x3fU) << 12) |
           ((uint32_t)(c2 & 0x3fU) << 6) |
           (uint32_t)(c3 & 0x3fU);
      if (cp < 0x10000U || cp > 0x10ffffU) {
        free(buf);
        return 0;
      }
      i += 4U;
    } else {
      free(buf);
      return 0;
    }
    if (cp <= 0xffffU) {
      buf[n++] = (uint16_t)cp;
    } else {
      uint32_t v = cp - 0x10000U;
      buf[n++] = (uint16_t)(0xd800U + (v >> 10));
      buf[n++] = (uint16_t)(0xdc00U + (v & 0x3ffU));
    }
  }
  *out_u16 = buf;
  *out_len = n;
  return 1;
}

static int copy_utf16le_slice(
    const uint8_t *src_bytes,
    int32_t units,
    uint16_t **dst,
    int32_t *dst_len) {
  free(*dst);
  *dst = NULL;
  *dst_len = 0;
  if (units <= 0) {
    return 1;
  }
  uint16_t *buf = (uint16_t *)malloc((size_t)units * sizeof(uint16_t));
  if (buf == NULL) {
    return 0;
  }
  for (int32_t i = 0; i < units; i++) {
    buf[i] = basis_ui_wire_read_u16_le(src_bytes + (size_t)i * 2U);
  }
  *dst = buf;
  *dst_len = units;
  return 1;
}

static basis_ui_view_t *find_view_mut(basis_ui_host_t *host, int32_t view_id) {
  if (host == NULL || view_id <= 0) {
    return NULL;
  }
  for (size_t i = 0; i < host->view_count; i++) {
    if (host->views[i]->view_id == view_id) {
      return host->views[i];
    }
  }
  return NULL;
}

static int insert_view_entry(basis_ui_host_t *host, basis_ui_view_t *v) {
  for (size_t i = 0; i < host->view_count; i++) {
    if (host->views[i]->view_id == v->view_id) {
      free_view(host->views[i]);
      host->views[i] = v;
      return 1;
    }
  }
  if (host->view_count == host->view_cap) {
    size_t next_cap = (host->view_cap == 0) ? 16U : (host->view_cap * 2U);
    basis_ui_view_t **next =
        (basis_ui_view_t **)malloc(next_cap * sizeof(basis_ui_view_t *));
    if (next == NULL) {
      return 0;
    }
    if (host->view_count > 0 && host->views != NULL) {
      memcpy(next, host->views, host->view_count * sizeof(basis_ui_view_t *));
    }
    free(host->views);
    host->views = next;
    host->view_cap = next_cap;
  }
  host->views[host->view_count++] = v;
  return 1;
}

static void remove_view_entry(basis_ui_host_t *host, int32_t view_id) {
  for (size_t i = 0; i < host->view_count; i++) {
    if (host->views[i]->view_id == view_id) {
      free_view(host->views[i]);
      host->views[i] = host->views[host->view_count - 1U];
      host->view_count -= 1U;
      return;
    }
  }
}

static int is_actively_isolating_modal_dialog(const basis_ui_view_t *v) {
  if (v == NULL || v->kind != BASIS_UI_VIEW_MODAL_DIALOG || !v->has_nav_overlay_props) {
    return 0;
  }
  return (v->nav_active_page_view_id > 0) &&
         ((v->nav_flags & BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE) != 0);
}

static int is_actively_isolating_bottom_sheet(const basis_ui_view_t *v) {
  if (v == NULL || v->kind != BASIS_UI_VIEW_BOTTOM_SHEET || !v->has_nav_overlay_props) {
    return 0;
  }
  return ((v->nav_flags & BASIS_UI_NAV_FLAG_SHEET_OPEN) != 0) &&
         ((v->nav_flags & BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE) != 0);
}

static void sync_overlay_children_isolation(basis_ui_host_t *host, basis_ui_view_t *p) {
  if (host == NULL || p == NULL || !p->has_nav_overlay_props) {
    return;
  }
  int isolate = (p->nav_flags & BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE) != 0;
  for (size_t i = 0; i < p->child_count; i++) {
    basis_ui_view_t *child = find_view_mut(host, p->children[i]);
    if (child != NULL) {
      child->a11y_isolated =
          (isolate && p->children[i] != p->nav_active_page_view_id) ? 1 : 0;
    }
  }
}

static void sync_parent_bottom_sheet_isolation(basis_ui_host_t *host, int32_t parent_id) {
  if (host == NULL || parent_id < 0) {
    return;
  }
  const int32_t *children = NULL;
  size_t child_count = 0;
  if (parent_id == 0) {
    children = host->root_children;
    child_count = host->root_child_count;
  } else {
    basis_ui_view_t *p = find_view_mut(host, parent_id);
    if (p == NULL) {
      return;
    }
    if (p->kind == BASIS_UI_VIEW_NAVIGATION_STACK ||
        p->kind == BASIS_UI_VIEW_BOTTOM_SHEET ||
        p->kind == BASIS_UI_VIEW_MODAL_DIALOG) {
      sync_overlay_children_isolation(host, p);
      return;
    }
    children = p->children;
    child_count = p->child_count;
  }
  int32_t topmost_modal_id = 0;
  for (size_t i = 0; i < child_count; i++) {
    basis_ui_view_t *c = find_view_mut(host, children[i]);
    if (is_actively_isolating_modal_dialog(c)) {
      topmost_modal_id = c->view_id;
    }
  }
  if (topmost_modal_id > 0) {
    for (size_t i = 0; i < child_count; i++) {
      basis_ui_view_t *c = find_view_mut(host, children[i]);
      if (c != NULL) {
        c->a11y_isolated = (c->view_id != topmost_modal_id) ? 1 : 0;
      }
    }
    return;
  }
  int has_isolating_sheet = 0;
  for (size_t i = 0; i < child_count; i++) {
    basis_ui_view_t *c = find_view_mut(host, children[i]);
    if (is_actively_isolating_bottom_sheet(c)) {
      has_isolating_sheet = 1;
      break;
    }
  }
  for (size_t i = 0; i < child_count; i++) {
    basis_ui_view_t *c = find_view_mut(host, children[i]);
    if (c != NULL) {
      c->a11y_isolated =
          is_actively_isolating_bottom_sheet(c) ? 0 : (has_isolating_sheet ? 1 : 0);
    }
  }
}

/* Pure ISO C11 PNG + zlib/DEFLATE decoder (`D-02`, `D-03`, `N-02`). */
static uint32_t c11_read_u32_be(const uint8_t *p) {
  return ((uint32_t)p[0] << 24) | ((uint32_t)p[1] << 16) |
         ((uint32_t)p[2] << 8) | (uint32_t)p[3];
}

typedef struct c11_bit_reader {
  const uint8_t *data;
  size_t len;
  size_t byte_pos;
  uint32_t bit_buf;
  int32_t bit_cnt;
} c11_bit_reader_t;

static int c11_read_bits(c11_bit_reader_t *r, int32_t n, int32_t *out) {
  if (n == 0) {
    *out = 0;
    return 1;
  }
  while (r->bit_cnt < n) {
    if (r->byte_pos >= r->len) {
      return 0;
    }
    r->bit_buf |= ((uint32_t)r->data[r->byte_pos++]) << r->bit_cnt;
    r->bit_cnt += 8;
  }
  uint32_t mask = (1U << n) - 1U;
  *out = (int32_t)(r->bit_buf & mask);
  r->bit_buf >>= n;
  r->bit_cnt -= n;
  return 1;
}

static void c11_align_byte(c11_bit_reader_t *r) {
  int32_t drop = r->bit_cnt & 7;
  if (drop > 0) {
    r->bit_buf >>= drop;
    r->bit_cnt -= drop;
  }
}

static int c11_read_u16_le_aligned(c11_bit_reader_t *r, int32_t *out) {
  c11_align_byte(r);
  int32_t lo = 0, hi = 0;
  if (!c11_read_bits(r, 8, &lo) || !c11_read_bits(r, 8, &hi)) {
    return 0;
  }
  *out = lo | (hi << 8);
  return 1;
}

typedef struct c11_huff_table {
  int32_t counts[16];
  int32_t symbols[288];
  int32_t total_syms;
} c11_huff_table_t;

static int c11_huff_build(const int32_t *lengths, int32_t num_syms, c11_huff_table_t *tbl) {
  if (num_syms < 0 || num_syms > 288) {
    return 0;
  }
  memset(tbl, 0, sizeof(*tbl));
  for (int32_t i = 0; i < num_syms; i++) {
    int32_t l = lengths[i];
    if (l < 0 || l > 15) {
      return 0;
    }
    tbl->counts[l] += 1;
  }
  int32_t offsets[16];
  memset(offsets, 0, sizeof(offsets));
  int32_t total = 0;
  int32_t left = 1;
  for (int32_t bits = 1; bits <= 15; bits++) {
    offsets[bits] = total;
    total += tbl->counts[bits];
    left = (left << 1) - tbl->counts[bits];
    if (left < 0) {
      return 0;
    }
  }
  tbl->total_syms = total;
  for (int32_t sym = 0; sym < num_syms; sym++) {
    int32_t l = lengths[sym];
    if (l > 0) {
      tbl->symbols[offsets[l]++] = sym;
    }
  }
  return 1;
}

static int c11_huff_decode(c11_bit_reader_t *r, const c11_huff_table_t *tbl, int32_t *out) {
  int32_t code = 0;
  int32_t first = 0;
  int32_t index = 0;
  for (int32_t bits = 1; bits <= 15; bits++) {
    int32_t bit = 0;
    if (!c11_read_bits(r, 1, &bit)) {
      return 0;
    }
    code = (code << 1) | bit;
    int32_t count = tbl->counts[bits];
    if (code - count < first) {
      int32_t pos = index + (code - first);
      if (pos < 0 || pos >= tbl->total_syms) {
        return 0;
      }
      *out = tbl->symbols[pos];
      return 1;
    }
    index += count;
    first = (first + count) << 1;
  }
  return 0;
}

static int c11_zlib_inflate(
    const uint8_t *data,
    size_t len,
    uint8_t *out,
    size_t expected_len) {
  if (data == NULL || len < 6U || out == NULL) {
    return 0;
  }
  int32_t cmf = (int32_t)data[0];
  int32_t flg = (int32_t)data[1];
  if ((cmf & 0x0f) != 8 || (cmf >> 4) > 7 || (((cmf << 8) | flg) % 31) != 0 ||
      (flg & 0x20) != 0) {
    return 0;
  }
  static const int32_t len_base[29] = {
      3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59,
      67, 83, 99, 115, 131, 163, 195, 227, 258};
  static const int32_t len_extra[29] = {
      0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3,
      4, 4, 4, 4, 5, 5, 5, 5, 0};
  static const int32_t dist_base[30] = {
      1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513,
      769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577};
  static const int32_t dist_extra[30] = {
      0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8,
      9, 9, 10, 10, 11, 11, 12, 12, 13, 13};
  static const int32_t cl_order[19] = {
      16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15};

  c11_bit_reader_t r = {data, len, 2U, 0U, 0};
  size_t out_pos = 0U;
  int done = 0;
  while (!done) {
    int32_t bfinal = 0, btype = 0;
    if (!c11_read_bits(&r, 1, &bfinal) || !c11_read_bits(&r, 2, &btype)) {
      return 0;
    }
    if (btype == 0) {
      int32_t block_len = 0, nlen = 0;
      if (!c11_read_u16_le_aligned(&r, &block_len) ||
          !c11_read_u16_le_aligned(&r, &nlen)) {
        return 0;
      }
      if (((block_len ^ 0xffff) & 0xffff) != nlen) {
        return 0;
      }
      if ((size_t)block_len > expected_len - out_pos) {
        return 0;
      }
      for (int32_t i = 0; i < block_len; i++) {
        int32_t b = 0;
        if (!c11_read_bits(&r, 8, &b)) {
          return 0;
        }
        out[out_pos++] = (uint8_t)b;
      }
    } else if (btype == 1 || btype == 2) {
      c11_huff_table_t lit_tbl;
      c11_huff_table_t dist_tbl;
      if (btype == 1) {
        int32_t lit_lens[288];
        int32_t dist_lens[32];
        for (int32_t i = 0; i <= 143; i++) lit_lens[i] = 8;
        for (int32_t i = 144; i <= 255; i++) lit_lens[i] = 9;
        for (int32_t i = 256; i <= 279; i++) lit_lens[i] = 7;
        for (int32_t i = 280; i <= 287; i++) lit_lens[i] = 8;
        for (int32_t i = 0; i < 32; i++) dist_lens[i] = 5;
        if (!c11_huff_build(lit_lens, 288, &lit_tbl) ||
            !c11_huff_build(dist_lens, 32, &dist_tbl)) {
          return 0;
        }
      } else {
        int32_t hlit = 0, hdist = 0, hclen = 0;
        if (!c11_read_bits(&r, 5, &hlit) ||
            !c11_read_bits(&r, 5, &hdist) ||
            !c11_read_bits(&r, 4, &hclen)) {
          return 0;
        }
        hlit += 257;
        hdist += 1;
        hclen += 4;
        if (hlit > 286 || hdist > 30) {
          return 0;
        }
        int32_t cl_lens[19];
        memset(cl_lens, 0, sizeof(cl_lens));
        for (int32_t i = 0; i < hclen; i++) {
          int32_t v = 0;
          if (!c11_read_bits(&r, 3, &v)) {
            return 0;
          }
          cl_lens[cl_order[i]] = v;
        }
        c11_huff_table_t cl_tbl;
        if (!c11_huff_build(cl_lens, 19, &cl_tbl)) {
          return 0;
        }
        int32_t total_codes = hlit + hdist;
        int32_t all_lens[320];
        memset(all_lens, 0, sizeof(all_lens));
        int32_t idx = 0;
        while (idx < total_codes) {
          int32_t sym = 0;
          if (!c11_huff_decode(&r, &cl_tbl, &sym)) {
            return 0;
          }
          if (sym < 16) {
            all_lens[idx++] = sym;
          } else if (sym == 16) {
            int32_t rep = 0;
            if (idx == 0 || !c11_read_bits(&r, 2, &rep)) {
              return 0;
            }
            rep += 3;
            int32_t prev = all_lens[idx - 1];
            if (idx + rep > total_codes) {
              return 0;
            }
            for (int32_t k = 0; k < rep; k++) all_lens[idx++] = prev;
          } else if (sym == 17) {
            int32_t rep = 0;
            if (!c11_read_bits(&r, 3, &rep)) {
              return 0;
            }
            rep += 3;
            if (idx + rep > total_codes) {
              return 0;
            }
            for (int32_t k = 0; k < rep; k++) all_lens[idx++] = 0;
          } else if (sym == 18) {
            int32_t rep = 0;
            if (!c11_read_bits(&r, 7, &rep)) {
              return 0;
            }
            rep += 11;
            if (idx + rep > total_codes) {
              return 0;
            }
            for (int32_t k = 0; k < rep; k++) all_lens[idx++] = 0;
          } else {
            return 0;
          }
        }
        if (!c11_huff_build(all_lens, hlit, &lit_tbl) ||
            !c11_huff_build(all_lens + hlit, hdist, &dist_tbl)) {
          return 0;
        }
      }
      for (;;) {
        int32_t sym = 0;
        if (!c11_huff_decode(&r, &lit_tbl, &sym)) {
          return 0;
        }
        if (sym < 256) {
          if (out_pos >= expected_len) {
            return 0;
          }
          out[out_pos++] = (uint8_t)sym;
        } else if (sym == 256) {
          break;
        } else {
          int32_t lidx = sym - 257;
          int32_t lex = 0, dsym = 0, dex = 0;
          if (lidx < 0 || lidx >= 29 || !c11_read_bits(&r, len_extra[lidx], &lex)) {
            return 0;
          }
          int32_t match_len = len_base[lidx] + lex;
          if (!c11_huff_decode(&r, &dist_tbl, &dsym) || dsym < 0 || dsym >= 30 ||
              !c11_read_bits(&r, dist_extra[dsym], &dex)) {
            return 0;
          }
          int32_t dist = dist_base[dsym] + dex;
          if (dist <= 0 || (size_t)dist > out_pos ||
              (size_t)match_len > expected_len - out_pos) {
            return 0;
          }
          for (int32_t k = 0; k < match_len; k++) {
            uint8_t b = out[out_pos - (size_t)dist];
            out[out_pos++] = b;
          }
        }
      }
    } else {
      return 0;
    }
    if (bfinal != 0) {
      done = 1;
    }
  }
  if (out_pos != expected_len) {
    return 0;
  }
  c11_align_byte(&r);
  uint32_t a32_stored = 0U;
  for (int32_t i = 0; i < 4; i++) {
    int32_t b = 0;
    if (!c11_read_bits(&r, 8, &b)) {
      return 0;
    }
    a32_stored = (a32_stored << 8) | (uint32_t)b;
  }
  uint32_t s1 = 1U;
  uint32_t s2 = 0U;
  for (size_t i = 0; i < expected_len; i++) {
    s1 = (s1 + (uint32_t)out[i]) % 65521U;
    s2 = (s2 + s1) % 65521U;
  }
  return (((s2 << 16) | s1) == a32_stored) ? 1 : 0;
}

static int32_t c11_png_paeth(int32_t a, int32_t b, int32_t c) {
  int32_t p = a + b - c;
  int32_t pa = p - a;
  if (pa < 0) pa = -pa;
  int32_t pb = p - b;
  if (pb < 0) pb = -pb;
  int32_t pc = p - c;
  if (pc < 0) pc = -pc;
  if (pa <= pb && pa <= pc) return a;
  if (pb <= pc) return b;
  return c;
}

static int png_decode_rgba8_c11(
    const uint8_t *bytes,
    size_t len,
    int32_t *out_w,
    int32_t *out_h,
    uint8_t **out_rgba,
    size_t *out_rgba_len) {
  *out_w = 0;
  *out_h = 0;
  *out_rgba = NULL;
  *out_rgba_len = 0U;
  if (bytes == NULL || len < 33U) {
    return 0;
  }
  static const uint8_t sig[8] = {0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a};
  if (memcmp(bytes, sig, 8U) != 0) {
    return 0;
  }
  size_t pos = 8U;
  int32_t width = 0, height = 0, color_type = -1;
  int got_ihdr = 0, got_iend = 0;
  uint8_t *idat = NULL;
  size_t idat_len = 0U;
  size_t idat_cap = 0U;
  uint8_t palette[768];
  size_t palette_len = 0U;
  uint8_t trns[256];
  size_t trns_len = 0U;

  while (pos + 12U <= len) {
    uint32_t clen = c11_read_u32_be(bytes + pos);
    if (clen > 0x7fff0000U || (size_t)clen > len - pos - 12U) {
      free(idat);
      return 0;
    }
    uint32_t ctype = c11_read_u32_be(bytes + pos + 4U);
    const uint8_t *cdata = bytes + pos + 8U;
    if (ctype == 0x49484452U) {
      if (got_ihdr || clen != 13U) {
        free(idat);
        return 0;
      }
      uint32_t w_u = c11_read_u32_be(cdata + 0);
      uint32_t h_u = c11_read_u32_be(cdata + 4);
      int32_t bit_depth = (int32_t)cdata[8];
      int32_t ctype_b = (int32_t)cdata[9];
      int32_t comp = (int32_t)cdata[10];
      int32_t filt = (int32_t)cdata[11];
      int32_t interlace = (int32_t)cdata[12];
      if (w_u == 0U || w_u > (uint32_t)BASIS_UI_MAX_IMAGE_DIM ||
          h_u == 0U || h_u > (uint32_t)BASIS_UI_MAX_IMAGE_DIM ||
          bit_depth != 8 || comp != 0 || filt != 0 || interlace != 0 ||
          (ctype_b != 0 && ctype_b != 2 && ctype_b != 3 && ctype_b != 4 && ctype_b != 6)) {
        free(idat);
        return 0;
      }
      width = (int32_t)w_u;
      height = (int32_t)h_u;
      color_type = ctype_b;
      got_ihdr = 1;
    } else if (ctype == 0x504c5445U) {
      if ((clen % 3U) != 0U || clen > 768U) {
        free(idat);
        return 0;
      }
      memcpy(palette, cdata, clen);
      palette_len = clen;
    } else if (ctype == 0x74524e53U) {
      if (clen > 256U) {
        trns_len = 256U;
      } else {
        trns_len = clen;
      }
      memcpy(trns, cdata, trns_len);
    } else if (ctype == 0x49444154U) {
      if (!got_ihdr) {
        free(idat);
        return 0;
      }
      if (clen > 0U) {
        if (idat_len + (size_t)clen > idat_cap) {
          size_t next_cap = (idat_cap == 0U) ? 256U : idat_cap;
          while (next_cap < idat_len + (size_t)clen) {
            next_cap *= 2U;
          }
          uint8_t *next = (uint8_t *)realloc(idat, next_cap);
          if (next == NULL) {
            free(idat);
            return 0;
          }
          idat = next;
          idat_cap = next_cap;
        }
        memcpy(idat + idat_len, cdata, clen);
        idat_len += (size_t)clen;
      }
    } else if (ctype == 0x49454e44U) {
      got_iend = 1;
      break;
    }
    pos += 12U + (size_t)clen;
  }
  if (!got_ihdr || !got_iend || idat_len == 0U) {
    free(idat);
    return 0;
  }
  int32_t bpp = (color_type == 0 || color_type == 3) ? 1
              : (color_type == 4) ? 2
              : (color_type == 2) ? 3
              : 4;
  uint64_t row_bytes64 = (uint64_t)width * (uint64_t)bpp;
  uint64_t expected64 = (row_bytes64 + 1ULL) * (uint64_t)height;
  uint64_t rgba_len64 = (uint64_t)width * (uint64_t)height * 4ULL;
  if (expected64 == 0ULL || expected64 > 67108864ULL ||
      rgba_len64 == 0ULL || rgba_len64 > 67108864ULL) {
    free(idat);
    return 0;
  }
  size_t row_bytes = (size_t)row_bytes64;
  size_t expected_len = (size_t)expected64;
  uint8_t *raw = (uint8_t *)malloc(expected_len);
  uint8_t *recon = (uint8_t *)malloc(row_bytes * (size_t)height);
  uint8_t *rgba = (uint8_t *)malloc((size_t)rgba_len64);
  if (raw == NULL || recon == NULL || rgba == NULL) {
    free(idat);
    free(raw);
    free(recon);
    free(rgba);
    return 0;
  }
  int ok = c11_zlib_inflate(idat, idat_len, raw, expected_len);
  free(idat);
  if (!ok) {
    free(raw);
    free(recon);
    free(rgba);
    return 0;
  }
  for (int32_t y = 0; y < height; y++) {
    size_t src_row = (size_t)y * (row_bytes + 1U);
    int32_t ftype = (int32_t)raw[src_row];
    size_t dst_row = (size_t)y * row_bytes;
    for (size_t x = 0; x < row_bytes; x++) {
      int32_t cur = (int32_t)raw[src_row + 1U + x];
      int32_t left = (x >= (size_t)bpp) ? (int32_t)recon[dst_row + x - (size_t)bpp] : 0;
      int32_t up = (y > 0) ? (int32_t)recon[dst_row - row_bytes + x] : 0;
      int32_t ul = (x >= (size_t)bpp && y > 0)
          ? (int32_t)recon[dst_row - row_bytes + x - (size_t)bpp]
          : 0;
      int32_t val = 0;
      if (ftype == 0) val = cur;
      else if (ftype == 1) val = (cur + left) & 0xff;
      else if (ftype == 2) val = (cur + up) & 0xff;
      else if (ftype == 3) val = (cur + ((left + up) >> 1)) & 0xff;
      else if (ftype == 4) val = (cur + c11_png_paeth(left, up, ul)) & 0xff;
      else {
        free(raw);
        free(recon);
        free(rgba);
        return 0;
      }
      recon[dst_row + x] = (uint8_t)val;
    }
  }
  free(raw);
  for (int32_t y = 0; y < height; y++) {
    size_t src_row = (size_t)y * row_bytes;
    size_t dst_row = (size_t)y * (size_t)width * 4U;
    for (int32_t x = 0; x < width; x++) {
      size_t d = dst_row + (size_t)x * 4U;
      if (color_type == 0) {
        uint8_t g = recon[src_row + (size_t)x];
        rgba[d] = g;
        rgba[d + 1U] = g;
        rgba[d + 2U] = g;
        rgba[d + 3U] = 0xff;
      } else if (color_type == 2) {
        size_t s = src_row + (size_t)x * 3U;
        rgba[d] = recon[s];
        rgba[d + 1U] = recon[s + 1U];
        rgba[d + 2U] = recon[s + 2U];
        rgba[d + 3U] = 0xff;
      } else if (color_type == 3) {
        size_t pidx = (size_t)recon[src_row + (size_t)x];
        if (pidx * 3U + 2U >= palette_len) {
          free(recon);
          free(rgba);
          return 0;
        }
        rgba[d] = palette[pidx * 3U];
        rgba[d + 1U] = palette[pidx * 3U + 1U];
        rgba[d + 2U] = palette[pidx * 3U + 2U];
        rgba[d + 3U] = (pidx < trns_len) ? trns[pidx] : 0xff;
      } else if (color_type == 4) {
        size_t s = src_row + (size_t)x * 2U;
        uint8_t g = recon[s];
        rgba[d] = g;
        rgba[d + 1U] = g;
        rgba[d + 2U] = g;
        rgba[d + 3U] = recon[s + 1U];
      } else {
        size_t s = src_row + (size_t)x * 4U;
        rgba[d] = recon[s];
        rgba[d + 1U] = recon[s + 1U];
        rgba[d + 2U] = recon[s + 2U];
        rgba[d + 3U] = recon[s + 3U];
      }
    }
  }
  free(recon);
  *out_w = width;
  *out_h = height;
  *out_rgba = rgba;
  *out_rgba_len = (size_t)rgba_len64;
  return 1;
}

static void clear_registered_images(basis_ui_host_t *host) {
  if (host == NULL) {
    return;
  }
  for (size_t i = 0; i < host->registered_image_count; i++) {
    free(host->registered_images[i].rgba8_pixels);
  }
  host->registered_image_count = 0U;
}

static void register_image_entry(
    basis_ui_host_t *host,
    int32_t image_id,
    basis_ui_image_format_t format,
    int32_t width,
    int32_t height,
    const uint8_t *payload,
    int32_t payload_len) {
  if (host == NULL || image_id <= 0 || payload == NULL || payload_len <= 0) {
    return;
  }
  int32_t dec_w = 0;
  int32_t dec_h = 0;
  uint8_t *rgba = NULL;
  size_t rgba_len = 0U;
  if (format == BASIS_UI_IMAGE_FMT_RGBA8) {
    if (width > 0 && height > 0 &&
        (uint64_t)width * (uint64_t)height * 4ULL == (uint64_t)payload_len) {
      rgba = (uint8_t *)malloc((size_t)payload_len);
      if (rgba != NULL) {
        memcpy(rgba, payload, (size_t)payload_len);
        dec_w = width;
        dec_h = height;
        rgba_len = (size_t)payload_len;
      }
    }
  } else if (format == BASIS_UI_IMAGE_FMT_PNG) {
    (void)png_decode_rgba8_c11(payload, (size_t)payload_len, &dec_w, &dec_h, &rgba, &rgba_len);
  }
  for (size_t i = 0; i < host->registered_image_count; i++) {
    if (host->registered_images[i].image_id == image_id) {
      free(host->registered_images[i].rgba8_pixels);
      host->registered_images[i].width = dec_w;
      host->registered_images[i].height = dec_h;
      host->registered_images[i].rgba8_pixels = rgba;
      host->registered_images[i].rgba8_len = rgba_len;
      return;
    }
  }
  if (host->registered_image_count == host->registered_image_cap) {
    size_t next_cap = (host->registered_image_cap == 0U) ? 8U : (host->registered_image_cap * 2U);
    basis_ui_registered_image_t *next = (basis_ui_registered_image_t *)realloc(
        host->registered_images, next_cap * sizeof(basis_ui_registered_image_t));
    if (next == NULL) {
      free(rgba);
      return;
    }
    host->registered_images = next;
    host->registered_image_cap = next_cap;
  }
  host->registered_images[host->registered_image_count++] =
      (basis_ui_registered_image_t){image_id, dec_w, dec_h, rgba, rgba_len};
}

static void unregister_image_entry(basis_ui_host_t *host, int32_t image_id) {
  if (host == NULL || image_id <= 0) {
    return;
  }
  for (size_t i = 0; i < host->registered_image_count; i++) {
    if (host->registered_images[i].image_id == image_id) {
      free(host->registered_images[i].rgba8_pixels);
      host->registered_images[i] =
          host->registered_images[host->registered_image_count - 1U];
      host->registered_image_count -= 1U;
      return;
    }
  }
}

void basis_ui_host_set_asset_root(basis_ui_host_t *host, const char *asset_root) {
  if (host == NULL) {
    return;
  }
  free(host->asset_root);
  host->asset_root = NULL;
  if (asset_root != NULL && asset_root[0] != '\0') {
    size_t n = strlen(asset_root);
    host->asset_root = (char *)malloc(n + 1U);
    if (host->asset_root != NULL) {
      memcpy(host->asset_root, asset_root, n + 1U);
    }
  }
}

size_t basis_ui_host_active_registered_image_count(const basis_ui_host_t *host) {
  return (host != NULL) ? host->registered_image_count : 0U;
}

int32_t basis_ui_host_resolve_image(
    void *context,
    int32_t image_id,
    basis_ui_rgba8_image_view_t *out_image) {
  const basis_ui_host_t *host = (const basis_ui_host_t *)context;
  if (host == NULL || image_id <= 0 || out_image == NULL) {
    return 0;
  }
  for (size_t i = 0; i < host->registered_image_count; i++) {
    const basis_ui_registered_image_t *img = &host->registered_images[i];
    if (img->image_id == image_id && img->rgba8_pixels != NULL &&
        img->width > 0 && img->height > 0) {
      out_image->width = img->width;
      out_image->height = img->height;
      out_image->pixels = img->rgba8_pixels;
      return 1;
    }
  }
  return 0;
}

static BasisUiMeasureResult host_measure_cb(
    void *ctx,
    const uint16_t *utf16,
    int32_t utf16_len,
    double font_size,
    int32_t has_max_width,
    double max_width,
    int32_t font_weight,
    int32_t text_align,
    int32_t max_lines,
    int32_t ellipsis) {
  basis_ui_host_t *host = (basis_ui_host_t *)ctx;
  BasisUiMeasureResult res = {0};
  if (host == NULL || utf16_len < 0 || !isfinite(font_size) || font_size <= 0.0) {
    return res;
  }
  basis_ui_text_obj_t *obj = (basis_ui_text_obj_t *)calloc(1, sizeof(basis_ui_text_obj_t));
  if (obj == NULL) {
    return res;
  }
  if (utf16_len > 0) {
    obj->utf16 = (uint16_t *)malloc((size_t)utf16_len * sizeof(uint16_t));
    if (obj->utf16 == NULL) {
      free(obj);
      return res;
    }
    memcpy(obj->utf16, utf16, (size_t)utf16_len * sizeof(uint16_t));
  }
  obj->utf16_len = utf16_len;
  obj->font_size = font_size;
  obj->font_weight = font_weight;
  obj->text_align = text_align;
  obj->max_lines = max_lines;
  obj->ellipsis = ellipsis;

  int32_t id = basis_text_pool_alloc(&host->pool, obj);
  if (id <= 0) {
    free(obj->utf16);
    free(obj);
    return res;
  }

  /* Match `FourPartyTextPool::measure` in `src/ui/virtual_host.mbt` bit-for-bit. */
  double weight_factor = 1.0;
  if (font_weight >= 700) {
    weight_factor = 1.08;
  } else if (font_weight >= 600) {
    weight_factor = 1.05;
  } else if (font_weight >= 500) {
    weight_factor = 1.025;
  }
  double raw_w = (double)utf16_len * font_size * 0.5 * weight_factor;
  double line_h = font_size * 1.25;
  double w = raw_w;
  int32_t lines = 1;
  if (has_max_width != 0 && max_width > 0.0 && raw_w > max_width) {
    double raw_lines = ceil(raw_w / max_width);
    int32_t n = 1;
    if (!isfinite(raw_lines) || raw_lines >= (double)INT32_MAX) {
      n = INT32_MAX;
    } else if (raw_lines > 1.0) {
      n = (int32_t)raw_lines;
    }
    w = max_width;
    lines = n;
  }
  if (max_lines > 0 && lines > max_lines) {
    lines = max_lines;
  }
  res.id = id;
  res.width = w;
  res.height = line_h * (double)lines;
  res.first_baseline = font_size;
  res.last_baseline = font_size + line_h * (double)(lines - 1);
  res.line_count = lines;
  return res;
}

static void host_release_cb(void *ctx, int32_t shaped_text_id) {
  basis_ui_host_t *host = (basis_ui_host_t *)ctx;
  if (host == NULL) {
    return;
  }
  (void)basis_text_pool_release_layout(&host->pool, shaped_text_id);
}

static int32_t host_submit_cb(void *ctx, const uint8_t *frame, int32_t frame_len) {
  basis_ui_host_t *host = (basis_ui_host_t *)ctx;
  return basis_ui_host_submit(host, frame, frame_len);
}

static void host_wake_cb(void *ctx, int32_t instance) {
  basis_ui_host_t *host = (basis_ui_host_t *)ctx;
  if (host == NULL || instance <= 0) {
    return;
  }
  atomic_fetch_add_explicit(&host->wake_count, 1, memory_order_relaxed);
  atomic_store_explicit(&host->wake_pending, 1, memory_order_release);
}

int32_t basis_ui_host_init(basis_ui_host_t *host, int32_t host_gen, int32_t pool_start_id) {
  if (host == NULL || host_gen <= 0) {
    return BASIS_TEXT_POOL_ERR_INVALID_ARG;
  }
  memset(host, 0, sizeof(*host));
  host->host_gen = host_gen;
  host->next_event_seq = 1;
  atomic_init(&host->wake_count, 0);
  atomic_init(&host->wake_pending, 0);
  host->bound_wake_instance = 0;
  return basis_text_pool_init(&host->pool, pool_start_id, destroy_text_obj, host);
}

void basis_ui_host_bind_wake(basis_ui_host_t *host, int32_t instance) {
  if (host == NULL || instance <= 0) {
    return;
  }
  if (host->bound_wake_instance > 0 && host->bound_wake_instance != instance) {
    basis_ui_unregister_wake(host->bound_wake_instance, host);
  }
  host->bound_wake_instance = instance;
  basis_ui_register_wake(instance, host_wake_cb, host);
}

void basis_ui_host_unbind_wake(basis_ui_host_t *host, int32_t instance) {
  if (host == NULL) {
    return;
  }
  int32_t target = (instance > 0) ? instance : host->bound_wake_instance;
  if (target > 0) {
    basis_ui_unregister_wake(target, host);
  }
  if (host->bound_wake_instance == target) {
    host->bound_wake_instance = 0;
  }
}

int32_t basis_ui_host_drain_wake(basis_ui_host_t *host, int32_t instance) {
  if (host == NULL || instance <= 0) {
    return 0;
  }
  if (atomic_exchange_explicit(&host->wake_pending, 0, memory_order_acq_rel) == 0) {
    return 0;
  }
  return basis_ui_host_tick(host, instance);
}

void basis_ui_host_destroy_views(basis_ui_host_t *host) {
  if (host == NULL) {
    return;
  }
  int32_t *to_retire = NULL;
  size_t retire_count = 0;
  size_t retire_cap = 0;
  for (size_t i = 0; i < host->view_count; i++) {
    basis_ui_view_t *v = host->views[i];
    if (v->has_shaped_text && v->shaped_text_id > 0) {
      (void)push_i32(&to_retire, &retire_count, &retire_cap, v->shaped_text_id);
    }
    for (size_t j = 0; j < v->canvas_held_text_count; j++) {
      if (v->canvas_held_text_ids[j] > 0) {
        (void)push_i32(&to_retire, &retire_count, &retire_cap, v->canvas_held_text_ids[j]);
      }
    }
    free_view(v);
  }
  host->view_count = 0;
  host->root_child_count = 0;
  for (size_t i = 0; i < retire_count; i++) {
    (void)basis_text_pool_view_retire(&host->pool, to_retire[i]);
  }
  free(to_retire);
}

size_t basis_ui_host_deinit(basis_ui_host_t *host) {
  if (host == NULL) {
    return 0;
  }
  if (host->bound_wake_instance > 0) {
    basis_ui_unregister_wake(host->bound_wake_instance, host);
    host->bound_wake_instance = 0;
  }
  basis_ui_host_destroy_views(host);
  clear_registered_images(host);
  free(host->registered_images);
  host->registered_images = NULL;
  host->registered_image_cap = 0U;
  free(host->asset_root);
  host->asset_root = NULL;
  free(host->views);
  free(host->root_children);
  host->views = NULL;
  host->view_cap = 0;
  host->root_children = NULL;
  host->root_child_cap = 0;
  return basis_text_pool_deinit(&host->pool);
}

BasisUiCallbacks basis_ui_host_callbacks(basis_ui_host_t *host) {
  BasisUiCallbacks cb;
  cb.context = host;
  cb.measure = host_measure_cb;
  cb.release = host_release_cb;
  cb.submit = host_submit_cb;
  return cb;
}

int32_t basis_ui_host_submit(basis_ui_host_t *host, const uint8_t *frame, int32_t frame_len) {
  if (host == NULL || frame == NULL || frame_len < 0) {
    return 0;
  }
  basis_ui_frame_header_t hdr;
  if (basis_ui_wire_validate_frame(frame, (size_t)frame_len, &hdr) != BASIS_UI_WIRE_OK) {
    return 0;
  }
  if (hdr.host_gen != host->host_gen || hdr.frame_seq <= host->last_seq) {
    return 0;
  }
  int is_full_sync = (hdr.flags & BASIS_UI_FLAG_FULL_SYNC) != 0;
  if (!is_full_sync && hdr.base_seq != host->last_seq) {
    return 0;
  }

  /* Phase A: Stage all candidate ShapedTextIds before rejection/mutation. */
  int32_t *staged = NULL;
  size_t staged_count = 0;
  size_t staged_cap = 0;
  basis_ui_wire_cursor_t cur;
  if (basis_ui_wire_cursor_init(&cur, frame, (size_t)frame_len) != BASIS_UI_WIRE_OK) {
    return 0;
  }
  basis_ui_downlink_op_t op;
  int32_t step;
  while ((step = basis_ui_wire_next_op(&cur, &op)) == 1) {
    if (op.opcode == BASIS_UI_OP_SET_SHAPED_TEXT && op.shaped_text_id > 0) {
      if (basis_text_pool_stage_candidate(&host->pool, op.shaped_text_id) !=
          BASIS_TEXT_POOL_OK) {
        for (size_t i = 0; i < staged_count; i++) {
          (void)basis_text_pool_cancel_candidate(&host->pool, staged[i]);
        }
        free(staged);
        return 0;
      }
      if (!push_i32(&staged, &staged_count, &staged_cap, op.shaped_text_id)) {
        (void)basis_text_pool_cancel_candidate(&host->pool, op.shaped_text_id);
        for (size_t i = 0; i < staged_count; i++) {
          (void)basis_text_pool_cancel_candidate(&host->pool, staged[i]);
        }
        free(staged);
        return 0;
      }
    } else if (op.opcode == BASIS_UI_OP_SET_CANVAS_FRAME) {
      for (int32_t k = 0; k < op.canvas_active_text_count; k++) {
        int32_t tid = basis_ui_wire_read_i32_le(op.canvas_active_text_ids_le + (size_t)k * 4U);
        if (basis_text_pool_stage_candidate(&host->pool, tid) != BASIS_TEXT_POOL_OK) {
          for (size_t i = 0; i < staged_count; i++) {
            (void)basis_text_pool_cancel_candidate(&host->pool, staged[i]);
          }
          free(staged);
          return 0;
        }
        if (!push_i32(&staged, &staged_count, &staged_cap, tid)) {
          (void)basis_text_pool_cancel_candidate(&host->pool, tid);
          for (size_t i = 0; i < staged_count; i++) {
            (void)basis_text_pool_cancel_candidate(&host->pool, staged[i]);
          }
          free(staged);
          return 0;
        }
      }
    }
  }
  if (step != 0) {
    for (size_t i = 0; i < staged_count; i++) {
      (void)basis_text_pool_cancel_candidate(&host->pool, staged[i]);
    }
    free(staged);
    return 0;
  }

  /* Phase B: Host rejection point — cancels candidate_held, leaves view_or_scene_held intact. */
  if (host->reject_next) {
    host->reject_next = 0;
    host->rejected_frames += 1;
    for (size_t i = 0; i < staged_count; i++) {
      (void)basis_text_pool_cancel_candidate(&host->pool, staged[i]);
    }
    free(staged);
    return 0;
  }

  /* Phase C: Apply mutations in strict acquire-before-retire order. */
  int32_t *retired = NULL;
  size_t retired_count = 0;
  size_t retired_cap = 0;

  if (is_full_sync) {
    for (size_t i = 0; i < host->view_count; i++) {
      basis_ui_view_t *v = host->views[i];
      if (v->has_shaped_text && v->shaped_text_id > 0) {
        (void)push_i32(&retired, &retired_count, &retired_cap, v->shaped_text_id);
      }
      for (size_t j = 0; j < v->canvas_held_text_count; j++) {
        if (v->canvas_held_text_ids[j] > 0) {
          (void)push_i32(&retired, &retired_count, &retired_cap, v->canvas_held_text_ids[j]);
        }
      }
      free_view(v);
    }
    host->view_count = 0;
    host->root_child_count = 0;
    clear_registered_images(host);
  }

  (void)basis_ui_wire_cursor_init(&cur, frame, (size_t)frame_len);
  while (basis_ui_wire_next_op(&cur, &op) == 1) {
    switch (op.opcode) {
      case BASIS_UI_OP_CREATE_VIEW: {
        basis_ui_view_t *v = (basis_ui_view_t *)calloc(1, sizeof(basis_ui_view_t));
        if (v != NULL) {
          v->view_id = op.view_id;
          v->kind = op.view_kind;
          v->parent_id = -1;
          v->opacity = 1.0;
          v->pressed_opacity = 1.0;
          v->a11y_role = BASIS_UI_A11Y_NONE;
          v->pointer_events = 0;
          v->text_input_marked_start = -1;
          v->text_input_marked_end = -1;
          v->text_input_multiline =
              (op.view_kind == BASIS_UI_VIEW_MULTILINE_TEXT_FIELD) ? 1 : 0;
          v->text_input_editable = 1;
          v->text_input_autofill = BASIS_UI_AUTOFILL_NONE;
          (void)insert_view_entry(host, v);
        }
        break;
      }
      case BASIS_UI_OP_INSERT_CHILD: {
        if (op.parent_id == 0) {
          (void)insert_i32_at(
              &host->root_children,
              &host->root_child_count,
              &host->root_child_cap,
              (size_t)op.index,
              op.child_id);
        } else {
          basis_ui_view_t *p = find_view_mut(host, op.parent_id);
          if (p != NULL) {
            (void)insert_i32_at(
                &p->children,
                &p->child_count,
                &p->child_cap,
                (size_t)op.index,
                op.child_id);
          }
        }
        basis_ui_view_t *c = find_view_mut(host, op.child_id);
        if (c != NULL) {
          c->parent_id = op.parent_id;
        }
        sync_parent_bottom_sheet_isolation(host, op.parent_id);
        break;
      }
      case BASIS_UI_OP_REMOVE_CHILD: {
        if (op.parent_id == 0) {
          remove_i32_first(host->root_children, &host->root_child_count, op.child_id);
        } else {
          basis_ui_view_t *p = find_view_mut(host, op.parent_id);
          if (p != NULL) {
            remove_i32_first(p->children, &p->child_count, op.child_id);
          }
        }
        basis_ui_view_t *c = find_view_mut(host, op.child_id);
        if (c != NULL && c->parent_id == op.parent_id) {
          c->parent_id = -1;
          c->a11y_isolated = 0;
        }
        sync_parent_bottom_sheet_isolation(host, op.parent_id);
        break;
      }
      case BASIS_UI_OP_REORDER_CHILDREN: {
        int32_t **target_arr = NULL;
        size_t *target_len = NULL;
        size_t *target_cap = NULL;
        if (op.parent_id == 0) {
          target_arr = &host->root_children;
          target_len = &host->root_child_count;
          target_cap = &host->root_child_cap;
        } else {
          basis_ui_view_t *p = find_view_mut(host, op.parent_id);
          if (p != NULL) {
            target_arr = &p->children;
            target_len = &p->child_count;
            target_cap = &p->child_cap;
          }
        }
        if (target_len != NULL) {
          *target_len = 0;
          for (int32_t i = 0; i < op.child_count; i++) {
            int32_t cid = basis_ui_wire_read_i32_le(op.child_ids_le + (size_t)i * 4U);
            (void)push_i32(target_arr, target_len, target_cap, cid);
            basis_ui_view_t *c = find_view_mut(host, cid);
            if (c != NULL) {
              c->parent_id = op.parent_id;
            }
          }
        }
        sync_parent_bottom_sheet_isolation(host, op.parent_id);
        break;
      }
      case BASIS_UI_OP_SET_LAYOUT_FRAME: {
        basis_ui_view_t *v = find_view_mut(host, op.view_id);
        if (v != NULL) {
          v->x = op.x;
          v->y = op.y;
          v->width = op.width;
          v->height = op.height;
        }
        break;
      }
      case BASIS_UI_OP_SET_BOX_STYLE: {
        basis_ui_view_t *v = find_view_mut(host, op.view_id);
        if (v != NULL) {
          v->bg_rgba = op.bg_rgba;
          v->border_rgba = op.border_rgba;
          v->border_width = op.border_width;
          v->corner_radius = op.corner_radius;
          v->opacity = op.opacity;
          v->a11y_role = op.a11y_role;
          v->pointer_events =
              (op.box_style_flags & BASIS_UI_BOX_STYLE_FLAG_POINTER_EVENTS) != 0 ? 1 : 0;
          v->clips_to_bounds =
              (op.box_style_flags & BASIS_UI_BOX_STYLE_FLAG_CLIPS_TO_BOUNDS) != 0 ? 1 : 0;
          v->blocks_pointer_events =
              (op.box_style_flags & BASIS_UI_BOX_STYLE_FLAG_BLOCKS_POINTER_EVENTS) != 0 ? 1 : 0;
          v->disabled =
              (op.box_style_flags & BASIS_UI_BOX_STYLE_FLAG_DISABLED) != 0 ? 1 : 0;
          v->hidden =
              (op.box_style_flags & BASIS_UI_BOX_STYLE_FLAG_HIDDEN) != 0 ? 1 : 0;
          v->hit_slop_top = op.hit_slop_top;
          v->hit_slop_left = op.hit_slop_left;
          v->hit_slop_bottom = op.hit_slop_bottom;
          v->hit_slop_right = op.hit_slop_right;
          v->pressed_opacity = op.pressed_opacity;
          (void)copy_utf16le_slice(
              op.utf16le_bytes, op.utf16_units, &v->a11y_label, &v->a11y_label_len);
          (void)copy_utf16le_slice(
              op.test_id_utf16le_bytes, op.test_id_utf16_units, &v->test_id, &v->test_id_len);
        }
        break;
      }
      case BASIS_UI_OP_SET_SHAPED_TEXT: {
        basis_ui_view_t *v = find_view_mut(host, op.view_id);
        if (v != NULL) {
          /* Acquire new ID BEFORE queuing old ID for retirement (A -> B -> A safety). */
          if (op.shaped_text_id > 0) {
            (void)basis_text_pool_view_acquire(&host->pool, op.shaped_text_id);
          }
          if (v->has_shaped_text && v->shaped_text_id > 0) {
            (void)push_i32(&retired, &retired_count, &retired_cap, v->shaped_text_id);
          }
          v->has_shaped_text = 1;
          v->shaped_text_id = op.shaped_text_id;
          v->text_rgba = op.text_rgba;
          v->font_size = op.font_size;
          (void)copy_utf16le_slice(op.utf16le_bytes, op.utf16_units, &v->text, &v->text_len);
        }
        break;
      }
      case BASIS_UI_OP_SET_IMAGE: {
        basis_ui_view_t *v = find_view_mut(host, op.view_id);
        if (v != NULL) {
          v->image_request_id = op.request_id;
          v->image_tint_rgba = op.tint_rgba;
          (void)copy_utf16le_slice(
              op.utf16le_bytes, op.utf16_units, &v->image_source, &v->image_source_len);
        }
        break;
      }
      case BASIS_UI_OP_SET_SCROLL_PROPS: {
        basis_ui_view_t *v = find_view_mut(host, op.view_id);
        if (v != NULL) {
          v->has_scroll_props = 1;
          v->scroll_flags = op.scroll_flags;
          v->scroll_content_width = op.content_width;
          v->scroll_content_height = op.content_height;
          if ((op.scroll_flags & BASIS_UI_SCROLL_FLAG_APPLY_OFFSET_CORRECTION) != 0) {
            if (fabs(v->scroll_offset_x - op.offset_x) > 0.001 ||
                fabs(v->scroll_offset_y - op.offset_y) > 0.001) {
              v->scroll_offset_resets += 1;
            }
            v->scroll_offset_x = op.offset_x;
            v->scroll_offset_y = op.offset_y;
          }
        }
        break;
      }
      case BASIS_UI_OP_SET_TEXT_INPUT_PROPS: {
        basis_ui_view_t *v = find_view_mut(host, op.view_id);
        if (v != NULL) {
          v->has_text_input_props = 1;
          v->text_input_autofill = op.autofill_kind;
          v->text_input_keyboard_type = op.keyboard_type;
          v->text_input_return_key_type = op.return_key_type;
          v->text_input_multiline =
              (op.input_flags & BASIS_UI_TEXT_INPUT_FLAG_MULTILINE) != 0 ? 1 : 0;
          v->text_input_editable =
              (op.input_flags & BASIS_UI_TEXT_INPUT_FLAG_EDITABLE) != 0 ? 1 : 0;
          v->text_input_secure =
              (op.input_flags & BASIS_UI_TEXT_INPUT_FLAG_SECURE) != 0 ? 1 : 0;
          v->text_input_autocorrect =
              (op.input_flags & BASIS_UI_TEXT_INPUT_FLAG_AUTOCORRECT) != 0 ? 1 : 0;
          v->text_input_rgba = op.text_rgba;
          v->text_input_font_size = op.font_size;
          (void)copy_utf16le_slice(
              op.placeholder_utf16le_bytes,
              op.placeholder_utf16_units,
              &v->text_input_placeholder,
              &v->text_input_placeholder_len);
          if (is_full_sync) {
            v->text_input_version = op.basis_version;
          }
          if (is_full_sync || op.basis_version >= v->text_input_version) {
            v->text_input_focused =
                (op.input_flags & BASIS_UI_TEXT_INPUT_FLAG_FOCUSED) != 0 ? 1 : 0;
          }
          if ((op.input_flags & BASIS_UI_TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION) != 0) {
            if (is_full_sync ||
                (op.basis_version >= v->text_input_version &&
                 v->text_input_marked_start < 0)) {
              if (!utf16_equals_utf16le(
                      v->text_input_text,
                      v->text_input_text_len,
                      op.utf16le_bytes,
                      op.utf16_units)) {
                (void)copy_utf16le_slice(
                    op.utf16le_bytes,
                    op.utf16_units,
                    &v->text_input_text,
                    &v->text_input_text_len);
                v->text_input_applied_writes += 1;
              }
              v->text_input_sel_start = op.sel_start;
              v->text_input_sel_end = op.sel_end;
              v->text_input_marked_start = op.marked_start;
              v->text_input_marked_end = op.marked_end;
            } else {
              v->text_input_ignored_stale_writes += 1;
            }
          }
        }
        break;
      }
      case BASIS_UI_OP_SET_NAV_OVERLAY_PROPS: {
        basis_ui_view_t *v = find_view_mut(host, op.view_id);
        if (v != NULL) {
          v->has_nav_overlay_props = 1;
          v->nav_active_page_view_id = op.nav_active_page_view_id;
          v->nav_transaction_id = op.nav_transaction_id;
          v->nav_flags = op.nav_flags;
          v->nav_progress = op.nav_progress;
          if ((op.nav_flags & BASIS_UI_NAV_FLAG_RESTORE_FOCUS) != 0) {
            v->focus_restore_count += 1;
          }
          if (v->kind == BASIS_UI_VIEW_NAVIGATION_STACK) {
            sync_overlay_children_isolation(host, v);
          } else if (v->kind == BASIS_UI_VIEW_BOTTOM_SHEET ||
                     v->kind == BASIS_UI_VIEW_MODAL_DIALOG) {
            sync_overlay_children_isolation(host, v);
            if (v->parent_id >= 0) {
              sync_parent_bottom_sheet_isolation(host, v->parent_id);
            } else {
              v->a11y_isolated = 0;
            }
          }
        }
        break;
      }
      case BASIS_UI_OP_SET_CANVAS_FRAME: {
        basis_ui_view_t *v = find_view_mut(host, op.view_id);
        if (v != NULL) {
          /* Phase B (D-01 / B-01): acquire ALL new active_text_ids FIRST, then retire ALL old held IDs. */
          int32_t *next_ids = NULL;
          size_t next_count = (size_t)op.canvas_active_text_count;
          if (next_count > 0U) {
            next_ids = (int32_t *)malloc(next_count * sizeof(int32_t));
            if (next_ids != NULL) {
              for (size_t i = 0; i < next_count; i++) {
                int32_t tid = basis_ui_wire_read_i32_le(op.canvas_active_text_ids_le + i * 4U);
                next_ids[i] = tid;
                (void)basis_text_pool_view_acquire(&host->pool, tid);
              }
            } else {
              next_count = 0U;
            }
          }
          for (size_t i = 0; i < v->canvas_held_text_count; i++) {
            if (v->canvas_held_text_ids[i] > 0) {
              (void)push_i32(&retired, &retired_count, &retired_cap, v->canvas_held_text_ids[i]);
            }
          }
          free(v->canvas_held_text_ids);
          v->canvas_held_text_ids = next_ids;
          v->canvas_held_text_count = next_count;

          v->has_canvas_frame = 1;
          v->canvas_logical_width = op.canvas_logical_width;
          v->canvas_logical_height = op.canvas_logical_height;
          v->canvas_scale = op.canvas_scale;
          v->canvas_frame_count += 1;

          if (op.canvas_wire_len > 0) {
            int32_t target_w = 0;
            int32_t target_h = 0;
            double target_scale = 1.0;
            if (!basis_ui_canvas_compute_backing_size(
                    op.canvas_logical_width,
                    op.canvas_logical_height,
                    op.canvas_scale,
                    &target_w,
                    &target_h,
                    &target_scale)) {
              basis_ui_canvas_backing_destroy(v->canvas_backing);
              v->canvas_backing = NULL;
            } else {
              int need_new_backing = (op.canvas_flags & BASIS_UI_CANVAS_FLAG_FULL_REDRAW) != 0;
              if (v->canvas_backing == NULL ||
                  v->canvas_backing->width != target_w ||
                  v->canvas_backing->height != target_h ||
                  v->canvas_backing->scale != target_scale) {
                need_new_backing = 1;
                basis_ui_canvas_backing_destroy(v->canvas_backing);
                v->canvas_backing = basis_ui_canvas_backing_create(
                    op.canvas_logical_width, op.canvas_logical_height, op.canvas_scale);
              }
              if (v->canvas_backing != NULL) {
                (void)basis_ui_canvas_backing_apply_wire_with_images(
                    v->canvas_backing,
                    op.canvas_wire_bytes,
                    (size_t)op.canvas_wire_len,
                    need_new_backing,
                    &host->pool,
                    basis_ui_host_resolve_image,
                    host);
                v->canvas_redraw_count += 1;
                if (need_new_backing) {
                  v->canvas_full_redraw_count += 1;
                }
              }
            }
          }
        }
        break;
      }
      case BASIS_UI_OP_SET_CANVAS_A11Y_NODES: {
        basis_ui_view_t *v = find_view_mut(host, op.view_id);
        if (v != NULL) {
          free_canvas_a11y_nodes(v->canvas_a11y_nodes, v->canvas_a11y_node_count);
          v->canvas_a11y_nodes = NULL;
          v->canvas_a11y_node_count = 0U;
          if (op.canvas_a11y_node_count > 0) {
            basis_ui_canvas_a11y_node_t *arr = (basis_ui_canvas_a11y_node_t *)calloc(
                (size_t)op.canvas_a11y_node_count, sizeof(basis_ui_canvas_a11y_node_t));
            if (arr != NULL) {
              size_t off = 0U;
              size_t filled = 0U;
              for (int32_t i = 0; i < op.canvas_a11y_node_count; i++) {
                basis_ui_canvas_a11y_node_view_t nv;
                if (basis_ui_wire_next_canvas_a11y_node(
                        op.canvas_a11y_nodes_bytes,
                        op.canvas_a11y_nodes_bytes_len,
                        &off,
                        &nv) != 1) {
                  break;
                }
                arr[filled].item_id = nv.item_id;
                arr[filled].role = nv.role;
                arr[filled].actions_mask = nv.actions_mask;
                arr[filled].x = nv.x;
                arr[filled].y = nv.y;
                arr[filled].width = nv.width;
                arr[filled].height = nv.height;
                (void)copy_utf16le_slice(
                    nv.label_utf16le_bytes,
                    nv.label_utf16_units,
                    &arr[filled].label,
                    &arr[filled].label_len);
                (void)copy_utf16le_slice(
                    nv.value_utf16le_bytes,
                    nv.value_utf16_units,
                    &arr[filled].value,
                    &arr[filled].value_len);
                filled += 1U;
              }
              v->canvas_a11y_nodes = arr;
              v->canvas_a11y_node_count = filled;
            }
          }
        }
        break;
      }
      case BASIS_UI_OP_TRIGGER_HAPTIC: {
        if (op.haptic_seq > host->last_haptic_seq) {
          host->last_haptic_seq = op.haptic_seq;
          host->last_haptic_kind = op.haptic_kind;
          host->haptic_count += 1;
        }
        break;
      }
      case BASIS_UI_OP_REGISTER_IMAGE: {
        register_image_entry(
            host,
            op.image_id,
            op.image_format,
            op.image_width,
            op.image_height,
            op.image_payload_bytes,
            op.image_payload_len);
        break;
      }
      case BASIS_UI_OP_UNREGISTER_IMAGE: {
        unregister_image_entry(host, op.image_id);
        break;
      }
      case BASIS_UI_OP_DESTROY_VIEW: {
        basis_ui_view_t *v = find_view_mut(host, op.view_id);
        if (v != NULL) {
          int32_t old_parent_id = v->parent_id;
          if (v->has_shaped_text && v->shaped_text_id > 0) {
            (void)push_i32(&retired, &retired_count, &retired_cap, v->shaped_text_id);
          }
          for (size_t j = 0; j < v->canvas_held_text_count; j++) {
            if (v->canvas_held_text_ids[j] > 0) {
              (void)push_i32(&retired, &retired_count, &retired_cap, v->canvas_held_text_ids[j]);
            }
          }
          if (old_parent_id == 0) {
            remove_i32_first(host->root_children, &host->root_child_count, op.view_id);
          } else if (old_parent_id > 0) {
            basis_ui_view_t *p = find_view_mut(host, old_parent_id);
            if (p != NULL) {
              remove_i32_first(p->children, &p->child_count, op.view_id);
            }
          }
          remove_view_entry(host, op.view_id);
          if (old_parent_id >= 0) {
            sync_parent_bottom_sheet_isolation(host, old_parent_id);
          }
        }
        break;
      }
    }
  }

  /* Phase D: Retire old view handles, then release candidate_held. */
  for (size_t i = 0; i < retired_count; i++) {
    (void)basis_text_pool_view_retire(&host->pool, retired[i]);
  }
  free(retired);

  for (size_t i = 0; i < staged_count; i++) {
    (void)basis_text_pool_end_candidate(&host->pool, staged[i]);
  }
  free(staged);

  host->last_seq = hdr.frame_seq;
  host->accepted_frames += 1;
  host->last_frame_ops = hdr.op_count;
  return 1;
}

const basis_ui_view_t *basis_ui_host_find_view(const basis_ui_host_t *host, int32_t view_id) {
  if (host == NULL || view_id <= 0) {
    return NULL;
  }
  for (size_t i = 0; i < host->view_count; i++) {
    if (host->views[i]->view_id == view_id) {
      return host->views[i];
    }
  }
  return NULL;
}

static int utf16_equals_ascii(const uint16_t *u16, int32_t len, const char *s) {
  if (s == NULL) {
    return 0;
  }
  size_t slen = strlen(s);
  if ((size_t)len != slen) {
    return 0;
  }
  for (size_t i = 0; i < slen; i++) {
    if (u16[i] != (uint16_t)(unsigned char)s[i]) {
      return 0;
    }
  }
  return 1;
}

const basis_ui_view_t *basis_ui_host_find_by_a11y_label(
    const basis_ui_host_t *host,
    const char *ascii_or_utf8_label) {
  if (host == NULL || ascii_or_utf8_label == NULL) {
    return NULL;
  }
  const basis_ui_view_t *best = NULL;
  for (size_t i = 0; i < host->view_count; i++) {
    const basis_ui_view_t *v = host->views[i];
    if (utf16_equals_ascii(v->a11y_label, v->a11y_label_len, ascii_or_utf8_label)) {
      if (best == NULL || v->view_id < best->view_id) {
        best = v;
      }
    }
  }
  return best;
}

const basis_ui_view_t *basis_ui_host_find_by_test_id(
    const basis_ui_host_t *host,
    const char *ascii_or_utf8_test_id) {
  if (host == NULL || ascii_or_utf8_test_id == NULL || ascii_or_utf8_test_id[0] == '\0') {
    return NULL;
  }
  const basis_ui_view_t *best = NULL;
  for (size_t i = 0; i < host->view_count; i++) {
    const basis_ui_view_t *v = host->views[i];
    if (v->test_id_len > 0 &&
        utf16_equals_ascii(v->test_id, v->test_id_len, ascii_or_utf8_test_id)) {
      if (best == NULL || v->view_id < best->view_id) {
        best = v;
      }
    }
  }
  return best;
}

int32_t basis_ui_host_enqueue_event(
    basis_ui_host_t *host,
    int32_t instance,
    const basis_ui_uplink_event_t *ev) {
  if (host == NULL || ev == NULL) {
    return 0;
  }
  size_t need_len = 0;
  if (basis_ui_wire_event_encoded_size(ev, &need_len) != BASIS_UI_WIRE_OK ||
      need_len == 0U || need_len > BASIS_UI_MAX_ALIGNED_LEN) {
    return 0;
  }
  uint8_t stack_buf[256];
  uint8_t *wire = stack_buf;
  uint8_t *heap_buf = NULL;
  if (need_len > sizeof(stack_buf)) {
    heap_buf = (uint8_t *)malloc(need_len);
    if (heap_buf == NULL) {
      return 0;
    }
    wire = heap_buf;
  }
  size_t wire_len = 0;
  if (basis_ui_wire_encode_event(ev, wire, need_len, &wire_len) != BASIS_UI_WIRE_OK) {
    free(heap_buf);
    return 0;
  }
  moonbit_bytes_t bytes = moonbit_make_bytes_raw((int32_t)wire_len);
  memcpy(bytes, wire, wire_len);
  free(heap_buf);
  int32_t ok = basis_ui_enqueue_event(instance, bytes, (int32_t)wire_len);
  moonbit_decref(bytes);
  return ok;
}

int32_t basis_ui_host_enqueue_press(basis_ui_host_t *host, int32_t instance, int32_t view_id) {
  basis_ui_uplink_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.host_gen = host->host_gen;
  ev.event_seq = basis_ui_next_event_seq(&host->next_event_seq);
  ev.view_id = view_id;
  ev.kind = BASIS_UI_UPLINK_PRESS;
  return basis_ui_host_enqueue_event(host, instance, &ev);
}

int32_t basis_ui_host_enqueue_pointer(
    basis_ui_host_t *host,
    int32_t instance,
    int32_t view_id,
    basis_ui_uplink_kind_t kind,
    double x,
    double y) {
  basis_ui_uplink_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.host_gen = host->host_gen;
  ev.event_seq = basis_ui_next_event_seq(&host->next_event_seq);
  ev.view_id = view_id;
  ev.kind = kind;
  ev.x = x;
  ev.y = y;
  return basis_ui_host_enqueue_event(host, instance, &ev);
}

int32_t basis_ui_host_enqueue_image_loaded(
    basis_ui_host_t *host,
    int32_t instance,
    int32_t view_id,
    int32_t request_id,
    double width,
    double height) {
  basis_ui_uplink_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.host_gen = host->host_gen;
  ev.event_seq = basis_ui_next_event_seq(&host->next_event_seq);
  ev.view_id = view_id;
  ev.kind = BASIS_UI_UPLINK_IMAGE_LOADED;
  ev.request_id = request_id;
  ev.width = width;
  ev.height = height;
  return basis_ui_host_enqueue_event(host, instance, &ev);
}

int32_t basis_ui_host_enqueue_image_failed(
    basis_ui_host_t *host,
    int32_t instance,
    int32_t view_id,
    int32_t request_id) {
  basis_ui_uplink_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.host_gen = host->host_gen;
  ev.event_seq = basis_ui_next_event_seq(&host->next_event_seq);
  ev.view_id = view_id;
  ev.kind = BASIS_UI_UPLINK_IMAGE_FAILED;
  ev.request_id = request_id;
  return basis_ui_host_enqueue_event(host, instance, &ev);
}

int32_t basis_ui_host_enqueue_environment(
    basis_ui_host_t *host,
    int32_t instance,
    int32_t dark_mode,
    double width,
    double height,
    double scale,
    double safe_top,
    double safe_left,
    double safe_bottom,
    double safe_right) {
  return basis_ui_host_enqueue_environment_ext(
      host,
      instance,
      dark_mode,
      width,
      height,
      scale,
      safe_top,
      safe_left,
      safe_bottom,
      safe_right,
      0.0,
      1.0);
}

int32_t basis_ui_host_enqueue_environment_ext(
    basis_ui_host_t *host,
    int32_t instance,
    int32_t dark_mode,
    double width,
    double height,
    double scale,
    double safe_top,
    double safe_left,
    double safe_bottom,
    double safe_right,
    double keyboard_inset,
    double font_scale) {
  basis_ui_uplink_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.host_gen = host->host_gen;
  ev.event_seq = basis_ui_next_event_seq(&host->next_event_seq);
  ev.view_id = 0;
  ev.kind = BASIS_UI_UPLINK_ENVIRONMENT_CHANGED;
  ev.dark_mode = dark_mode;
  ev.width = width;
  ev.height = height;
  ev.scale = scale;
  ev.safe_top = safe_top;
  ev.safe_left = safe_left;
  ev.safe_bottom = safe_bottom;
  ev.safe_right = safe_right;
  ev.has_env_ext = 1;
  ev.keyboard_inset = keyboard_inset;
  ev.font_scale = font_scale;
  return basis_ui_host_enqueue_event(host, instance, &ev);
}

int32_t basis_ui_host_enqueue_nav_transaction(
    basis_ui_host_t *host,
    int32_t instance,
    int32_t view_id,
    basis_ui_nav_tx_phase_t phase,
    int32_t transaction_id,
    double progress) {
  basis_ui_uplink_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.host_gen = host->host_gen;
  ev.event_seq = basis_ui_next_event_seq(&host->next_event_seq);
  ev.view_id = view_id;
  ev.kind = BASIS_UI_UPLINK_NAV_TRANSACTION;
  ev.nav_tx_phase = phase;
  ev.nav_tx_id = transaction_id;
  ev.nav_tx_progress = progress;
  return basis_ui_host_enqueue_event(host, instance, &ev);
}

int32_t basis_ui_host_enqueue_canvas_a11y_action(
    basis_ui_host_t *host,
    int32_t instance,
    int32_t view_id,
    basis_ui_canvas_a11y_action_t action,
    int32_t item_id) {
  basis_ui_uplink_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.host_gen = host->host_gen;
  ev.event_seq = basis_ui_next_event_seq(&host->next_event_seq);
  ev.view_id = view_id;
  ev.kind = BASIS_UI_UPLINK_CANVAS_A11Y_ACTION;
  ev.canvas_a11y_action = action;
  ev.canvas_a11y_item_id = item_id;
  return basis_ui_host_enqueue_event(host, instance, &ev);
}

int32_t basis_ui_host_enqueue_canvas_backing_lost(
    basis_ui_host_t *host,
    int32_t instance,
    int32_t view_id) {
  if (host == NULL) {
    return 0;
  }
  basis_ui_view_t *v = find_view_mut(host, view_id);
  if (v != NULL) {
    basis_ui_canvas_backing_destroy(v->canvas_backing);
    v->canvas_backing = NULL;
  }
  basis_ui_uplink_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.host_gen = host->host_gen;
  ev.event_seq = basis_ui_next_event_seq(&host->next_event_seq);
  ev.view_id = view_id;
  ev.kind = BASIS_UI_UPLINK_CANVAS_BACKING_LOST;
  return basis_ui_host_enqueue_event(host, instance, &ev);
}

int32_t basis_ui_host_canvas_pointer(
    basis_ui_host_t *host,
    int32_t instance,
    int32_t view_id,
    int32_t pointer_id,
    int32_t kind,
    double x,
    double y) {
  if (host == NULL) {
    return -1;
  }
  return basis_ui_canvas_pointer(instance, host->host_gen, view_id, pointer_id, kind, x, y);
}

int32_t basis_ui_host_enqueue_scroll(
    basis_ui_host_t *host,
    int32_t instance,
    int32_t view_id,
    double offset_x,
    double offset_y,
    double viewport_w,
    double viewport_h,
    int32_t dragging,
    int32_t decelerating) {
  if (host == NULL) {
    return 0;
  }
  double ox = sanitize_non_neg_double(offset_x);
  double oy = sanitize_non_neg_double(offset_y);
  double vw = sanitize_non_neg_double(viewport_w);
  double vh = sanitize_non_neg_double(viewport_h);
  basis_ui_view_t *v = find_view_mut(host, view_id);
  if (v != NULL) {
    v->scroll_offset_x = ox;
    v->scroll_offset_y = oy;
    if (vw == 0.0) {
      vw = v->width;
    }
    if (vh == 0.0) {
      vh = v->height;
    }
  }
  basis_ui_uplink_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.host_gen = host->host_gen;
  ev.event_seq = basis_ui_next_event_seq(&host->next_event_seq);
  ev.view_id = view_id;
  ev.kind = BASIS_UI_UPLINK_SCROLL_CHANGED;
  ev.scroll_flags =
      (dragging ? BASIS_UI_SCROLL_EVENT_FLAG_DRAGGING : 0) |
      (decelerating ? BASIS_UI_SCROLL_EVENT_FLAG_DECELERATING : 0);
  ev.offset_x = ox;
  ev.offset_y = oy;
  ev.viewport_w = vw;
  ev.viewport_h = vh;
  return basis_ui_host_enqueue_event(host, instance, &ev);
}

int32_t basis_ui_host_enqueue_text_input_snapshot(
    basis_ui_host_t *host,
    int32_t instance,
    int32_t view_id,
    const uint16_t *text_utf16,
    int32_t text_utf16_len,
    int32_t sel_start,
    int32_t sel_end,
    int32_t marked_start,
    int32_t marked_end,
    int32_t focused) {
  if (host == NULL || text_utf16_len < 0) {
    return 0;
  }
  int32_t next_ver = 1;
  basis_ui_view_t *v = find_view_mut(host, view_id);
  if (v != NULL) {
    v->text_input_version += 1;
    next_ver = v->text_input_version;
    if (!copy_utf16_host_slice(
            text_utf16, text_utf16_len, &v->text_input_text, &v->text_input_text_len)) {
      return 0;
    }
    v->text_input_sel_start = sel_start;
    v->text_input_sel_end = sel_end;
    v->text_input_marked_start = marked_start;
    v->text_input_marked_end = marked_end;
    v->text_input_focused = focused ? 1 : 0;
  }
  basis_ui_uplink_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.host_gen = host->host_gen;
  ev.event_seq = basis_ui_next_event_seq(&host->next_event_seq);
  ev.view_id = view_id;
  ev.kind = BASIS_UI_UPLINK_TEXT_INPUT_SNAPSHOT;
  ev.input_version = next_ver;
  ev.sel_start = sel_start;
  ev.sel_end = sel_end;
  ev.marked_start = marked_start;
  ev.marked_end = marked_end;
  ev.input_flags = focused ? BASIS_UI_TEXT_INPUT_EVENT_FLAG_FOCUSED : 0;
  ev.focused = focused ? 1 : 0;
  ev.text_utf16 = text_utf16;
  ev.text_utf16_units = text_utf16_len;
  return basis_ui_host_enqueue_event(host, instance, &ev);
}

int32_t basis_ui_host_enqueue_text_input_snapshot_utf8(
    basis_ui_host_t *host,
    int32_t instance,
    int32_t view_id,
    const char *text_utf8,
    int32_t sel_start,
    int32_t sel_end,
    int32_t marked_start,
    int32_t marked_end,
    int32_t focused) {
  uint16_t *u16 = NULL;
  int32_t u16_len = 0;
  if (!utf8_to_utf16_alloc(text_utf8, &u16, &u16_len)) {
    return 0;
  }
  int32_t ok = basis_ui_host_enqueue_text_input_snapshot(
      host,
      instance,
      view_id,
      u16,
      u16_len,
      sel_start,
      sel_end,
      marked_start,
      marked_end,
      focused);
  free(u16);
  return ok;
}

int32_t basis_ui_host_enqueue_text_input_focus(
    basis_ui_host_t *host,
    int32_t instance,
    int32_t view_id,
    int32_t focused) {
  if (host == NULL) {
    return 0;
  }
  basis_ui_view_t *v = find_view_mut(host, view_id);
  if (v != NULL) {
    v->text_input_focused = focused ? 1 : 0;
  }
  basis_ui_uplink_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.host_gen = host->host_gen;
  ev.event_seq = basis_ui_next_event_seq(&host->next_event_seq);
  ev.view_id = view_id;
  ev.kind = BASIS_UI_UPLINK_TEXT_INPUT_FOCUS;
  ev.focused = focused ? 1 : 0;
  return basis_ui_host_enqueue_event(host, instance, &ev);
}

int32_t basis_ui_host_enqueue_text_input_submit(
    basis_ui_host_t *host,
    int32_t instance,
    int32_t view_id) {
  if (host == NULL) {
    return 0;
  }
  basis_ui_uplink_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.host_gen = host->host_gen;
  ev.event_seq = basis_ui_next_event_seq(&host->next_event_seq);
  ev.view_id = view_id;
  ev.kind = BASIS_UI_UPLINK_TEXT_INPUT_SUBMIT;
  return basis_ui_host_enqueue_event(host, instance, &ev);
}

static int read_entire_file_bytes(const char *path, uint8_t **out_buf, size_t *out_len) {
  *out_buf = NULL;
  *out_len = 0U;
  if (path == NULL || path[0] == '\0') {
    return 0;
  }
  FILE *fp = fopen(path, "rb");
  if (fp == NULL) {
    return 0;
  }
  if (fseek(fp, 0, SEEK_END) != 0) {
    fclose(fp);
    return 0;
  }
  long sz = ftell(fp);
  if (sz <= 0 || sz > 67108864L || fseek(fp, 0, SEEK_SET) != 0) {
    fclose(fp);
    return 0;
  }
  uint8_t *buf = (uint8_t *)malloc((size_t)sz);
  if (buf == NULL) {
    fclose(fp);
    return 0;
  }
  size_t n = fread(buf, 1U, (size_t)sz, fp);
  fclose(fp);
  if (n != (size_t)sz) {
    free(buf);
    return 0;
  }
  *out_buf = buf;
  *out_len = n;
  return 1;
}

static int is_safe_relative_asset_path(const char *rel) {
  if (rel == NULL || rel[0] == '\0' || rel[0] == '/' || rel[0] == '\\') {
    return 0;
  }
  const char *p = rel;
  while (*p != '\0') {
    if (*p == '\\') {
      return 0;
    }
    const char *seg_start = p;
    while (*p != '\0' && *p != '/') {
      p++;
    }
    size_t seg_len = (size_t)(p - seg_start);
    if (seg_len == 0U || (seg_len == 2U && seg_start[0] == '.' && seg_start[1] == '.')) {
      return 0;
    }
    if (*p == '/') {
      p++;
      if (*p == '\0') {
        return 0;
      }
    }
  }
  return 1;
}

static int hex_digit_value(char ch) {
  if (ch >= '0' && ch <= '9') {
    return ch - '0';
  }
  if (ch >= 'a' && ch <= 'f') {
    return 10 + (ch - 'a');
  }
  if (ch >= 'A' && ch <= 'F') {
    return 10 + (ch - 'A');
  }
  return -1;
}

static int decode_file_uri_path_alloc(const char *uri, char **out_path) {
  *out_path = NULL;
  if (uri == NULL || strncmp(uri, "file:///", 8U) != 0) {
    return 0;
  }
  const char *raw = uri + 7U; /* preserves leading '/' */
  if (raw[0] != '/' || raw[1] == '\0') {
    return 0;
  }
  size_t raw_len = strlen(raw);
  char *buf = (char *)malloc(raw_len + 1U);
  if (buf == NULL) {
    return 0;
  }
  size_t pos = 0U;
  for (size_t i = 0U; i < raw_len; i++) {
    char ch = raw[i];
    if (ch == '%') {
      if (i + 2U >= raw_len) {
        free(buf);
        return 0;
      }
      int hi = hex_digit_value(raw[i + 1U]);
      int lo = hex_digit_value(raw[i + 2U]);
      if (hi < 0 || lo < 0) {
        free(buf);
        return 0;
      }
      unsigned int byte = (((unsigned int)hi) << 4) | (unsigned int)lo;
      if (byte == 0U) {
        free(buf);
        return 0;
      }
      buf[pos++] = (char)byte;
      i += 2U;
    } else {
      buf[pos++] = ch;
    }
  }
  buf[pos] = '\0';
  if (pos <= 1U || buf[0] != '/') {
    free(buf);
    return 0;
  }
  *out_path = buf;
  return 1;
}

static int utf16_to_ascii_or_utf8_alloc(
    const uint16_t *u16,
    int32_t len,
    char **out_str) {
  *out_str = NULL;
  if (len < 0 || (len > 0 && u16 == NULL)) {
    return 0;
  }
  size_t cap = (size_t)len * 3U + 1U;
  char *buf = (char *)malloc(cap);
  if (buf == NULL) {
    return 0;
  }
  size_t pos = 0U;
  for (int32_t i = 0; i < len; i++) {
    uint32_t cp = u16[i];
    if (cp == 0U) {
      free(buf);
      return 0;
    }
    if (cp >= 0xd800U && cp <= 0xdbffU) {
      if (i + 1 >= len) {
        free(buf);
        return 0;
      }
      uint32_t low = u16[i + 1];
      if (low < 0xdc00U || low > 0xdfffU) {
        free(buf);
        return 0;
      }
      i += 1;
      uint32_t scalar = 0x10000U + (((cp - 0xd800U) << 10) | (low - 0xdc00U));
      buf[pos++] = (char)(0xf0U | (scalar >> 18));
      buf[pos++] = (char)(0x80U | ((scalar >> 12) & 0x3fU));
      buf[pos++] = (char)(0x80U | ((scalar >> 6) & 0x3fU));
      buf[pos++] = (char)(0x80U | (scalar & 0x3fU));
    } else if (cp >= 0xdc00U && cp <= 0xdfffU) {
      free(buf);
      return 0;
    } else if (cp < 0x80U) {
      buf[pos++] = (char)cp;
    } else if (cp < 0x800U) {
      buf[pos++] = (char)(0xc0U | (cp >> 6));
      buf[pos++] = (char)(0x80U | (cp & 0x3fU));
    } else {
      buf[pos++] = (char)(0xe0U | (cp >> 12));
      buf[pos++] = (char)(0x80U | ((cp >> 6) & 0x3fU));
      buf[pos++] = (char)(0x80U | (cp & 0x3fU));
    }
  }
  buf[pos] = '\0';
  *out_str = buf;
  return 1;
}

int32_t basis_ui_host_process_pending_images(basis_ui_host_t *host, int32_t instance) {
  if (host == NULL || instance <= 0) {
    return 0;
  }
  int32_t processed = 0;
  for (size_t i = 0; i < host->view_count; i++) {
    basis_ui_view_t *v = host->views[i];
    if (v == NULL || v->kind != BASIS_UI_VIEW_IMAGE ||
        v->image_request_id <= 0 || v->image_loaded_request_id == v->image_request_id) {
      continue;
    }
    char *uri = NULL;
    int ok = 0;
    int32_t w = 0;
    int32_t h = 0;
    uint8_t *rgba = NULL;
    size_t rgba_len = 0U;

    if (utf16_to_ascii_or_utf8_alloc(v->image_source, v->image_source_len, &uri) && uri != NULL) {
      if (strncmp(uri, "memory://", 9U) == 0) {
        const char *id_str = uri + 9U;
        int64_t parsed = 0;
        int valid_id = (id_str[0] != '\0');
        for (const char *p = id_str; *p != '\0'; p++) {
          if (*p < '0' || *p > '9') {
            valid_id = 0;
            break;
          }
          parsed = parsed * 10 + (*p - '0');
          if (parsed > (int64_t)BASIS_UI_MAX_IMAGE_ID) {
            valid_id = 0;
            break;
          }
        }
        if (valid_id && parsed > 0) {
          basis_ui_rgba8_image_view_t img = {0};
          if (basis_ui_host_resolve_image(host, (int32_t)parsed, &img)) {
            rgba_len = (size_t)img.width * (size_t)img.height * 4U;
            rgba = (uint8_t *)malloc(rgba_len);
            if (rgba != NULL) {
              memcpy(rgba, img.pixels, rgba_len);
              w = img.width;
              h = img.height;
              ok = 1;
            }
          }
        }
      } else if (strncmp(uri, "asset://", 8U) == 0) {
        const char *rel = uri + 8U;
        if (is_safe_relative_asset_path(rel)) {
          const char *root = (host->asset_root != NULL && host->asset_root[0] != '\0')
              ? host->asset_root
              : "platforms/shared/assets";
          size_t full_len = strlen(root) + 1U + strlen(rel) + 1U;
          char *full_path = (char *)malloc(full_len);
          if (full_path != NULL) {
            snprintf(full_path, full_len, "%s/%s", root, rel);
            uint8_t *file_bytes = NULL;
            size_t file_len = 0U;
            if (read_entire_file_bytes(full_path, &file_bytes, &file_len)) {
              ok = png_decode_rgba8_c11(file_bytes, file_len, &w, &h, &rgba, &rgba_len);
              free(file_bytes);
            }
            free(full_path);
          }
        }
      } else if (strncmp(uri, "file:///", 8U) == 0) {
        char *abs_path = NULL;
        if (decode_file_uri_path_alloc(uri, &abs_path)) {
          uint8_t *file_bytes = NULL;
          size_t file_len = 0U;
          if (read_entire_file_bytes(abs_path, &file_bytes, &file_len)) {
            ok = png_decode_rgba8_c11(file_bytes, file_len, &w, &h, &rgba, &rgba_len);
            free(file_bytes);
          }
          free(abs_path);
        }
      }
      /* All other schemes (including http:// and https://) perform zero network access and fail. */
    }

    free(uri);
    v->image_loaded_request_id = v->image_request_id;
    free(v->image_decoded_rgba8);
    if (ok && w > 0 && h > 0 && rgba != NULL) {
      v->image_decoded_rgba8 = rgba;
      v->image_decoded_width = w;
      v->image_decoded_height = h;
      v->image_load_state = 1;
      host->image_load_success_count += 1;
      (void)basis_ui_host_enqueue_image_loaded(
          host, instance, v->view_id, v->image_request_id, (double)w, (double)h);
    } else {
      free(rgba);
      v->image_decoded_rgba8 = NULL;
      v->image_decoded_width = 0;
      v->image_decoded_height = 0;
      v->image_load_state = -1;
      host->image_load_fail_count += 1;
      (void)basis_ui_host_enqueue_image_failed(
          host, instance, v->view_id, v->image_request_id);
    }
    processed += 1;
  }
  return processed;
}

int32_t basis_ui_host_tick(basis_ui_host_t *host, int32_t instance) {
  basis_ui_install(basis_ui_host_callbacks(host));
  int32_t ok = basis_ui_flush(instance);
  basis_ui_install((BasisUiCallbacks){0});
  return ok;
}

int32_t basis_ui_host_reconnect_ext(
    basis_ui_host_t *old_host,
    int32_t instance,
    int32_t new_host_gen,
    double width,
    double height,
    double scale,
    int32_t dark_mode,
    double safe_top,
    double safe_left,
    double safe_bottom,
    double safe_right,
    double keyboard_inset,
    double font_scale) {
  if (old_host == NULL) {
    return 0;
  }
  basis_ui_host_destroy_views(old_host);
  basis_ui_install(basis_ui_host_callbacks(old_host));
  int32_t ok = basis_ui_reconnect_ext(
      instance,
      new_host_gen,
      width,
      height,
      scale,
      dark_mode,
      safe_top,
      safe_left,
      safe_bottom,
      safe_right,
      keyboard_inset,
      font_scale);
  basis_ui_install((BasisUiCallbacks){0});
  return ok;
}

static void write_fixed2(FILE *fp, double value) {
  double safe = isfinite(value) ? value : 0.0;
  long long scaled = llround(safe * 100.0);
  int neg = scaled < 0;
  unsigned long long abs_val = neg ? (unsigned long long)(-scaled) : (unsigned long long)scaled;
  unsigned long long whole = abs_val / 100ULL;
  unsigned int frac = (unsigned int)(abs_val % 100ULL);
  if (neg) {
    fputc('-', fp);
  }
  fprintf(fp, "%llu.%02u", whole, frac);
}

static void write_rgba_json(FILE *fp, uint32_t rgba) {
  fprintf(fp, "\"#%08" PRIx32 "\"", rgba);
}

static void write_utf8_json_str(FILE *fp, const char *s) {
  fputc('"', fp);
  for (const unsigned char *p = (const unsigned char *)s; *p != 0; p++) {
    switch (*p) {
      case '"':
        fputs("\\\"", fp);
        break;
      case '\\':
        fputs("\\\\", fp);
        break;
      case '\n':
        fputs("\\n", fp);
        break;
      case '\r':
        fputs("\\r", fp);
        break;
      case '\t':
        fputs("\\t", fp);
        break;
      default:
        if (*p < 0x20U) {
          fprintf(fp, "\\u%04x", (unsigned int)*p);
        } else {
          fputc((int)*p, fp);
        }
        break;
    }
  }
  fputc('"', fp);
}

static void write_utf16_json_str(FILE *fp, const uint16_t *u16, int32_t len) {
  fputc('"', fp);
  int32_t i = 0;
  while (i < len) {
    uint32_t cp = (uint32_t)u16[i];
    if (cp >= 0xd800U && cp <= 0xdbffU && i + 1 < len) {
      uint32_t lo = (uint32_t)u16[i + 1];
      if (lo >= 0xdc00U && lo <= 0xdfffU) {
        cp = 0x10000U + (((cp - 0xd800U) << 10) | (lo - 0xdc00U));
        i += 2;
      } else {
        i += 1;
      }
    } else {
      i += 1;
    }
    if (cp == '"') {
      fputs("\\\"", fp);
    } else if (cp == '\\') {
      fputs("\\\\", fp);
    } else if (cp == '\n') {
      fputs("\\n", fp);
    } else if (cp == '\r') {
      fputs("\\r", fp);
    } else if (cp == '\t') {
      fputs("\\t", fp);
    } else if (cp < 0x20U) {
      fprintf(fp, "\\u%04x", (unsigned int)cp);
    } else if (cp < 0x80U) {
      fputc((int)cp, fp);
    } else if (cp < 0x800U) {
      fputc((int)(0xc0U | (cp >> 6)), fp);
      fputc((int)(0x80U | (cp & 0x3fU)), fp);
    } else if (cp < 0x10000U) {
      fputc((int)(0xe0U | (cp >> 12)), fp);
      fputc((int)(0x80U | ((cp >> 6) & 0x3fU)), fp);
      fputc((int)(0x80U | (cp & 0x3fU)), fp);
    } else {
      fputc((int)(0xf0U | (cp >> 18)), fp);
      fputc((int)(0x80U | ((cp >> 12) & 0x3fU)), fp);
      fputc((int)(0x80U | ((cp >> 6) & 0x3fU)), fp);
      fputc((int)(0x80U | (cp & 0x3fU)), fp);
    }
  }
  fputc('"', fp);
}

static void write_i32_array(FILE *fp, const int32_t *arr, size_t count) {
  fputc('[', fp);
  for (size_t i = 0; i < count; i++) {
    if (i > 0) {
      fputc(',', fp);
    }
    fprintf(fp, "%" PRId32, arr[i]);
  }
  fputc(']', fp);
}

static void write_view_preorder(
    FILE *fp,
    const basis_ui_host_t *host,
    const int32_t *ids,
    size_t count,
    int *first) {
  for (size_t i = 0; i < count; i++) {
    const basis_ui_view_t *v = basis_ui_host_find_view(host, ids[i]);
    if (v == NULL) {
      continue;
    }
    if (!*first) {
      fputc(',', fp);
    }
    *first = 0;
    fprintf(fp, "{\"view_id\":%" PRId32 ",\"kind\":", v->view_id);
    write_utf8_json_str(fp, basis_ui_view_kind_name(v->kind));
    fprintf(fp, ",\"parent_id\":%" PRId32 ",\"children\":", v->parent_id);
    write_i32_array(fp, v->children, v->child_count);
    fputs(",\"frame\":{\"x\":", fp);
    write_fixed2(fp, v->x);
    fputs(",\"y\":", fp);
    write_fixed2(fp, v->y);
    fputs(",\"w\":", fp);
    write_fixed2(fp, v->width);
    fputs(",\"h\":", fp);
    write_fixed2(fp, v->height);
    fputs("},\"bg\":", fp);
    write_rgba_json(fp, v->bg_rgba);
    fputs(",\"border\":", fp);
    write_rgba_json(fp, v->border_rgba);
    fputs(",\"border_w\":", fp);
    write_fixed2(fp, v->border_width);
    fputs(",\"radius\":", fp);
    write_fixed2(fp, v->corner_radius);
    fputs(",\"opacity\":", fp);
    write_fixed2(fp, v->opacity);
    fputs(",\"a11y_role\":", fp);
    write_utf8_json_str(fp, basis_ui_a11y_role_name(v->a11y_role));
    fputs(",\"a11y_label\":", fp);
    write_utf16_json_str(fp, v->a11y_label, v->a11y_label_len);
    if (v->has_shaped_text) {
      fprintf(fp, ",\"has_shaped_text_id\":%s,\"text\":",
              v->shaped_text_id > 0 ? "true" : "false");
      write_utf16_json_str(fp, v->text, v->text_len);
      fputs(",\"text_rgba\":", fp);
      write_rgba_json(fp, v->text_rgba);
      fputs(",\"font_size\":", fp);
      write_fixed2(fp, v->font_size);
    }
    if (v->kind == BASIS_UI_VIEW_IMAGE) {
      fputs(",\"image_source\":", fp);
      write_utf16_json_str(fp, v->image_source, v->image_source_len);
      fprintf(fp, ",\"image_request_id\":%" PRId32 ",\"image_tint\":", v->image_request_id);
      write_rgba_json(fp, v->image_tint_rgba);
    }
    if (v->kind == BASIS_UI_VIEW_SCROLL_VIEW) {
      fputs(",\"scroll_content_w\":", fp);
      write_fixed2(fp, v->has_scroll_props ? v->scroll_content_width : 0.0);
      fputs(",\"scroll_content_h\":", fp);
      write_fixed2(fp, v->has_scroll_props ? v->scroll_content_height : 0.0);
      fputs(",\"scroll_offset_x\":", fp);
      write_fixed2(fp, v->scroll_offset_x);
      fputs(",\"scroll_offset_y\":", fp);
      write_fixed2(fp, v->scroll_offset_y);
    }
    if (v->kind == BASIS_UI_VIEW_TEXT_FIELD ||
        v->kind == BASIS_UI_VIEW_MULTILINE_TEXT_FIELD) {
      fputs(",\"input_text\":", fp);
      write_utf16_json_str(fp, v->text_input_text, v->text_input_text_len);
      fputs(",\"input_placeholder\":", fp);
      write_utf16_json_str(fp, v->text_input_placeholder, v->text_input_placeholder_len);
      fprintf(
          fp,
          ",\"input_sel_start\":%" PRId32
          ",\"input_sel_end\":%" PRId32
          ",\"input_marked_start\":%" PRId32
          ",\"input_marked_end\":%" PRId32
          ",\"input_focused\":%s"
          ",\"input_multiline\":%s"
          ",\"input_autofill\":",
          v->text_input_sel_start,
          v->text_input_sel_end,
          v->text_input_marked_start,
          v->text_input_marked_end,
          v->text_input_focused ? "true" : "false",
          v->kind == BASIS_UI_VIEW_MULTILINE_TEXT_FIELD ? "true" : "false");
      write_utf8_json_str(fp, basis_ui_autofill_kind_name(v->text_input_autofill));
      fprintf(fp, ",\"input_version\":%" PRId32, v->text_input_version);
    }
    fputc('}', fp);
    write_view_preorder(fp, host, v->children, v->child_count, first);
  }
}

void basis_ui_host_write_step_json(
    FILE *fp,
    const char *step_name,
    const basis_ui_host_t *host,
    int32_t accepted,
    int32_t layout_solves_delta,
    int32_t text_measures_delta,
    int32_t frame_ops,
    int32_t stale_image_events_ignored) {
  fputs("{\"step_name\":", fp);
  write_utf8_json_str(fp, step_name);
  fprintf(
      fp,
      ",\"host_gen\":%" PRId32
      ",\"accepted\":%s"
      ",\"layout_solves_delta\":%" PRId32
      ",\"text_measures_delta\":%" PRId32
      ",\"frame_ops\":%" PRId32
      ",\"active_views\":%zu"
      ",\"active_text_pool_entries\":%zu"
      ",\"pool_violations\":%" PRId32
      ",\"stale_image_events_ignored\":%" PRId32
      ",\"root_children\":",
      host->host_gen,
      accepted ? "true" : "false",
      layout_solves_delta,
      text_measures_delta,
      frame_ops,
      host->view_count,
      host->pool.active_count,
      host->pool.violation_count,
      stale_image_events_ignored);
  write_i32_array(fp, host->root_children, host->root_child_count);
  fputs(",\"views\":[", fp);
  int first = 1;
  write_view_preorder(fp, host, host->root_children, host->root_child_count, &first);
  fputs("]}", fp);
}

typedef struct nav_canvas_probe_spec {
  const char *name;
  double x;
  double y;
} nav_canvas_probe_spec_t;

static const nav_canvas_probe_spec_t CHART_CANVAS_PROBES[] = {
    {"bar1_init", 40.0, 70.0},
    {"bar1_drag", 88.0, 70.0},
    {"bar1_inc", 124.0, 70.0},
    {"bar2", 200.0, 70.0},
    {"blank", 280.0, 110.0},
};

static const nav_canvas_probe_spec_t SPARKLINE_CANVAS_PROBES[] = {
    {"spark_bar", 36.0, 28.0},
    {"spark_bar2", 96.0, 30.0},
    {"spark_blank", 280.0, 28.0},
};

static const basis_ui_view_t *find_matching_ref_canvas(
    const basis_ui_host_t *ref_host,
    const basis_ui_view_t *v) {
  if (ref_host == NULL || v == NULL) {
    return NULL;
  }
  const basis_ui_view_t *by_id = basis_ui_host_find_view(ref_host, v->view_id);
  if (by_id != NULL && by_id->kind == BASIS_UI_VIEW_CANVAS_VIEW &&
      by_id->a11y_label_len == v->a11y_label_len &&
      (v->a11y_label_len == 0 ||
       memcmp(by_id->a11y_label, v->a11y_label, (size_t)v->a11y_label_len * sizeof(uint16_t)) == 0)) {
    return by_id;
  }
  for (size_t i = 0; i < ref_host->view_count; i++) {
    const basis_ui_view_t *cand = ref_host->views[i];
    if (cand->kind == BASIS_UI_VIEW_CANVAS_VIEW &&
        cand->a11y_label_len == v->a11y_label_len &&
        (v->a11y_label_len == 0 ||
         memcmp(cand->a11y_label, v->a11y_label, (size_t)v->a11y_label_len * sizeof(uint16_t)) == 0)) {
      return cand;
    }
  }
  return NULL;
}

static void write_nav_canvas_view_preorder(
    FILE *fp,
    const basis_ui_host_t *host,
    const basis_ui_host_t *ref_host,
    const int32_t *ids,
    size_t count,
    int *first) {
  for (size_t i = 0; i < count; i++) {
    const basis_ui_view_t *v = basis_ui_host_find_view(host, ids[i]);
    if (v == NULL) {
      continue;
    }
    if (!*first) {
      fputc(',', fp);
    }
    *first = 0;
    fprintf(fp, "{\"view_id\":%" PRId32 ",\"kind\":", v->view_id);
    write_utf8_json_str(fp, basis_ui_view_kind_name(v->kind));
    fprintf(fp, ",\"parent_id\":%" PRId32 ",\"children\":", v->parent_id);
    write_i32_array(fp, v->children, v->child_count);
    fputs(",\"frame\":{\"x\":", fp);
    write_fixed2(fp, v->x);
    fputs(",\"y\":", fp);
    write_fixed2(fp, v->y);
    fputs(",\"w\":", fp);
    write_fixed2(fp, v->width);
    fputs(",\"h\":", fp);
    write_fixed2(fp, v->height);
    fputs("},\"bg\":", fp);
    write_rgba_json(fp, v->bg_rgba);
    fputs(",\"border\":", fp);
    write_rgba_json(fp, v->border_rgba);
    fputs(",\"border_w\":", fp);
    write_fixed2(fp, v->border_width);
    fputs(",\"radius\":", fp);
    write_fixed2(fp, v->corner_radius);
    fputs(",\"opacity\":", fp);
    write_fixed2(fp, v->opacity);
    fputs(",\"a11y_role\":", fp);
    write_utf8_json_str(fp, basis_ui_a11y_role_name(v->a11y_role));
    fputs(",\"a11y_label\":", fp);
    write_utf16_json_str(fp, v->a11y_label, v->a11y_label_len);
    fprintf(fp, ",\"a11y_isolated\":%s", v->a11y_isolated ? "true" : "false");
    if (v->has_shaped_text) {
      fprintf(fp, ",\"has_shaped_text_id\":%s,\"text\":",
              v->shaped_text_id > 0 ? "true" : "false");
      write_utf16_json_str(fp, v->text, v->text_len);
      fputs(",\"text_rgba\":", fp);
      write_rgba_json(fp, v->text_rgba);
      fputs(",\"font_size\":", fp);
      write_fixed2(fp, v->font_size);
    }
    if (v->kind == BASIS_UI_VIEW_IMAGE) {
      fputs(",\"image_source\":", fp);
      write_utf16_json_str(fp, v->image_source, v->image_source_len);
      fprintf(fp, ",\"image_request_id\":%" PRId32 ",\"image_tint\":", v->image_request_id);
      write_rgba_json(fp, v->image_tint_rgba);
    }
    if (v->kind == BASIS_UI_VIEW_SCROLL_VIEW) {
      fputs(",\"scroll_content_w\":", fp);
      write_fixed2(fp, v->has_scroll_props ? v->scroll_content_width : 0.0);
      fputs(",\"scroll_content_h\":", fp);
      write_fixed2(fp, v->has_scroll_props ? v->scroll_content_height : 0.0);
      fputs(",\"scroll_offset_x\":", fp);
      write_fixed2(fp, v->scroll_offset_x);
      fputs(",\"scroll_offset_y\":", fp);
      write_fixed2(fp, v->scroll_offset_y);
    }
    if (v->kind == BASIS_UI_VIEW_TEXT_FIELD ||
        v->kind == BASIS_UI_VIEW_MULTILINE_TEXT_FIELD) {
      fputs(",\"input_text\":", fp);
      write_utf16_json_str(fp, v->text_input_text, v->text_input_text_len);
      fputs(",\"input_placeholder\":", fp);
      write_utf16_json_str(fp, v->text_input_placeholder, v->text_input_placeholder_len);
      fprintf(
          fp,
          ",\"input_sel_start\":%" PRId32
          ",\"input_sel_end\":%" PRId32
          ",\"input_marked_start\":%" PRId32
          ",\"input_marked_end\":%" PRId32
          ",\"input_focused\":%s"
          ",\"input_multiline\":%s"
          ",\"input_autofill\":",
          v->text_input_sel_start,
          v->text_input_sel_end,
          v->text_input_marked_start,
          v->text_input_marked_end,
          v->text_input_focused ? "true" : "false",
          v->kind == BASIS_UI_VIEW_MULTILINE_TEXT_FIELD ? "true" : "false");
      write_utf8_json_str(fp, basis_ui_autofill_kind_name(v->text_input_autofill));
      fprintf(fp, ",\"input_version\":%" PRId32, v->text_input_version);
    }
    if (v->kind == BASIS_UI_VIEW_NAVIGATION_STACK ||
        v->kind == BASIS_UI_VIEW_BOTTOM_SHEET ||
        v->kind == BASIS_UI_VIEW_MODAL_DIALOG) {
      int32_t active_page = v->has_nav_overlay_props ? v->nav_active_page_view_id : 0;
      int32_t tx_id = v->has_nav_overlay_props ? v->nav_transaction_id : 0;
      int32_t nf = v->has_nav_overlay_props ? v->nav_flags : 0;
      double prog = v->has_nav_overlay_props ? v->nav_progress : 0.0;
      fprintf(
          fp,
          ",\"nav_active_page_view_id\":%" PRId32
          ",\"nav_tx_id\":%" PRId32
          ",\"nav_modal_a11y_isolate\":%s"
          ",\"nav_restore_focus\":%s"
          ",\"nav_sheet_open\":%s"
          ",\"nav_progress\":",
          active_page,
          tx_id,
          (nf & BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE) != 0 ? "true" : "false",
          (nf & BASIS_UI_NAV_FLAG_RESTORE_FOCUS) != 0 ? "true" : "false",
          (nf & BASIS_UI_NAV_FLAG_SHEET_OPEN) != 0 ? "true" : "false");
      write_fixed2(fp, prog);
      fprintf(fp, ",\"nav_focus_restore_count\":%" PRId32, v->focus_restore_count);
    }
    if (v->kind == BASIS_UI_VIEW_CANVAS_VIEW) {
      int32_t w_px = (v->canvas_backing != NULL) ? v->canvas_backing->width : 0;
      int32_t h_px = (v->canvas_backing != NULL) ? v->canvas_backing->height : 0;
      int32_t diff_px = -1;
      if (v->canvas_backing != NULL) {
        const basis_ui_view_t *ref_v = find_matching_ref_canvas(ref_host, v);
        if (ref_v != NULL && ref_v->canvas_backing != NULL) {
          diff_px = basis_ui_canvas_backing_diff_pixels(v->canvas_backing, ref_v->canvas_backing);
        }
      }
      fprintf(
          fp,
          ",\"canvas_width_px\":%" PRId32
          ",\"canvas_height_px\":%" PRId32
          ",\"canvas_active_text_count\":%zu"
          ",\"canvas_frame_count\":%" PRId32
          ",\"canvas_full_redraw_count\":%" PRId32
          ",\"canvas_ref_diff_pixels\":%" PRId32
          ",\"canvas_a11y_nodes\":[",
          w_px,
          h_px,
          v->canvas_held_text_count,
          v->canvas_frame_count,
          v->canvas_full_redraw_count,
          diff_px);
      for (size_t j = 0; j < v->canvas_a11y_node_count; j++) {
        const basis_ui_canvas_a11y_node_t *n = &v->canvas_a11y_nodes[j];
        if (j > 0U) {
          fputc(',', fp);
        }
        fprintf(fp, "{\"item_id\":%" PRId32 ",\"role\":", n->item_id);
        write_utf8_json_str(fp, basis_ui_a11y_role_name(n->role));
        fprintf(fp, ",\"actions_mask\":%" PRId32 ",\"frame\":{\"x\":", n->actions_mask);
        write_fixed2(fp, n->x);
        fputs(",\"y\":", fp);
        write_fixed2(fp, n->y);
        fputs(",\"w\":", fp);
        write_fixed2(fp, n->width);
        fputs(",\"h\":", fp);
        write_fixed2(fp, n->height);
        fputs("},\"label\":", fp);
        write_utf16_json_str(fp, n->label, n->label_len);
        fputs(",\"value\":", fp);
        write_utf16_json_str(fp, n->value, n->value_len);
        fputc('}', fp);
      }
      fputs("],\"canvas_probes\":[", fp);
      if (v->canvas_backing != NULL) {
        const nav_canvas_probe_spec_t *specs = NULL;
        size_t spec_count = 0U;
        if (utf16_equals_ascii(v->a11y_label, v->a11y_label_len, "Chart Canvas")) {
          specs = CHART_CANVAS_PROBES;
          spec_count = sizeof(CHART_CANVAS_PROBES) / sizeof(CHART_CANVAS_PROBES[0]);
        } else if (utf16_equals_ascii(v->a11y_label, v->a11y_label_len, "Mini Sparkline Canvas")) {
          specs = SPARKLINE_CANVAS_PROBES;
          spec_count = sizeof(SPARKLINE_CANVAS_PROBES) / sizeof(SPARKLINE_CANVAS_PROBES[0]);
        }
        for (size_t j = 0; j < spec_count; j++) {
          if (j > 0U) {
            fputc(',', fp);
          }
          uint32_t rgba = basis_ui_canvas_backing_sample_logical_rgba(
              v->canvas_backing, specs[j].x, specs[j].y);
          fputs("{\"name\":", fp);
          write_utf8_json_str(fp, specs[j].name);
          fputs(",\"x\":", fp);
          write_fixed2(fp, specs[j].x);
          fputs(",\"y\":", fp);
          write_fixed2(fp, specs[j].y);
          fputs(",\"rgba\":", fp);
          write_rgba_json(fp, rgba);
          fputc('}', fp);
        }
      }
      fputc(']', fp);
    }
    fputc('}', fp);
    write_nav_canvas_view_preorder(fp, host, ref_host, v->children, v->child_count, first);
  }
}

void basis_ui_host_write_nav_canvas_step_json(
    FILE *fp,
    const char *step_name,
    const basis_ui_host_t *host,
    const basis_ui_host_t *ref_host,
    int32_t accepted,
    int32_t layout_solves_delta,
    int32_t text_measures_delta,
    int32_t frame_ops,
    const int32_t *pointer_arbitrations,
    size_t pointer_arb_count) {
  int32_t violations = host->pool.violation_count + host->pool.premature_release_count;
  fputs("{\"step_name\":", fp);
  write_utf8_json_str(fp, step_name);
  fprintf(
      fp,
      ",\"host_gen\":%" PRId32
      ",\"accepted\":%s"
      ",\"layout_solves_delta\":%" PRId32
      ",\"text_measures_delta\":%" PRId32
      ",\"frame_ops\":%" PRId32
      ",\"active_views\":%zu"
      ",\"active_text_pool_entries\":%zu"
      ",\"pool_violations\":%" PRId32
      ",\"pointer_arbitrations\":",
      host->host_gen,
      accepted ? "true" : "false",
      layout_solves_delta,
      text_measures_delta,
      frame_ops,
      host->view_count,
      host->pool.active_count,
      violations);
  write_i32_array(fp, pointer_arbitrations, pointer_arb_count);
  fprintf(
      fp,
      ",\"haptic_count\":%" PRId32
      ",\"last_haptic_seq\":%" PRId32
      ",\"last_haptic_kind\":",
      host->haptic_count,
      host->last_haptic_seq);
  write_utf8_json_str(
      fp,
      host->haptic_count > 0 ? basis_ui_haptic_kind_name(host->last_haptic_kind) : "None");
  fputs(",\"root_children\":", fp);
  write_i32_array(fp, host->root_children, host->root_child_count);
  fputs(",\"views\":[", fp);
  int first = 1;
  write_nav_canvas_view_preorder(fp, host, ref_host, host->root_children, host->root_child_count, &first);
  fputs("]}", fp);
}
