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

static void free_view(basis_ui_view_t *v) {
  if (v == NULL) {
    return;
  }
  free(v->children);
  free(v->a11y_label);
  free(v->text);
  free(v->image_source);
  free(v);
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

static BasisUiMeasureResult host_measure_cb(
    void *ctx,
    const uint16_t *utf16,
    int32_t utf16_len,
    double font_size,
    int32_t has_max_width,
    double max_width) {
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

  int32_t id = basis_text_pool_alloc(&host->pool, obj);
  if (id <= 0) {
    free(obj->utf16);
    free(obj);
    return res;
  }

  /* Match `FourPartyTextPool::measure` in `src/ui/virtual_host.mbt` bit-for-bit. */
  double raw_w = (double)utf16_len * font_size * 0.5;
  double line_h = font_size * 1.25;
  double w = raw_w;
  int32_t lines = 1;
  if (has_max_width != 0 && max_width > 0.0 && raw_w > max_width) {
    int32_t n = (int32_t)ceil(raw_w / max_width);
    if (n < 1) {
      n = 1;
    }
    w = max_width;
    lines = n;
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

int32_t basis_ui_host_init(basis_ui_host_t *host, int32_t host_gen, int32_t pool_start_id) {
  if (host == NULL || host_gen <= 0) {
    return BASIS_TEXT_POOL_ERR_INVALID_ARG;
  }
  memset(host, 0, sizeof(*host));
  host->host_gen = host_gen;
  host->next_event_seq = 1;
  return basis_text_pool_init(&host->pool, pool_start_id, destroy_text_obj, host);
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
  basis_ui_host_destroy_views(host);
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
      free_view(v);
    }
    host->view_count = 0;
    host->root_child_count = 0;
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
          v->a11y_role = BASIS_UI_A11Y_NONE;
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
        }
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
          }
        }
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
          (void)copy_utf16le_slice(
              op.utf16le_bytes, op.utf16_units, &v->a11y_label, &v->a11y_label_len);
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
      case BASIS_UI_OP_DESTROY_VIEW: {
        basis_ui_view_t *v = find_view_mut(host, op.view_id);
        if (v != NULL) {
          if (v->has_shaped_text && v->shaped_text_id > 0) {
            (void)push_i32(&retired, &retired_count, &retired_cap, v->shaped_text_id);
          }
          remove_view_entry(host, op.view_id);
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

int32_t basis_ui_host_enqueue_event(
    basis_ui_host_t *host,
    int32_t instance,
    const basis_ui_uplink_event_t *ev) {
  if (host == NULL || ev == NULL) {
    return 0;
  }
  uint8_t wire[96];
  size_t wire_len = 0;
  if (basis_ui_wire_encode_event(ev, wire, sizeof(wire), &wire_len) != BASIS_UI_WIRE_OK) {
    return 0;
  }
  moonbit_bytes_t bytes = moonbit_make_bytes_raw((int32_t)wire_len);
  memcpy(bytes, wire, wire_len);
  int32_t ok = basis_ui_enqueue_event(instance, bytes, (int32_t)wire_len);
  moonbit_decref(bytes);
  return ok;
}

int32_t basis_ui_host_enqueue_press(basis_ui_host_t *host, int32_t instance, int32_t view_id) {
  basis_ui_uplink_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.host_gen = host->host_gen;
  ev.event_seq = host->next_event_seq++;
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
  ev.event_seq = host->next_event_seq++;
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
  ev.event_seq = host->next_event_seq++;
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
  ev.event_seq = host->next_event_seq++;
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
  basis_ui_uplink_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.host_gen = host->host_gen;
  ev.event_seq = host->next_event_seq++;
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
  return basis_ui_host_enqueue_event(host, instance, &ev);
}

int32_t basis_ui_host_tick(basis_ui_host_t *host, int32_t instance) {
  basis_ui_install(basis_ui_host_callbacks(host));
  int32_t ok = basis_ui_flush(instance);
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
