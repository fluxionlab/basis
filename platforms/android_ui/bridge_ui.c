#include "abi.h"
#include "basis_text_pool.h"
#include "basis_ui_wire.h"

#include <jni.h>
#include <math.h>
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include "lab_fluxion_basis_ui_UiNative.h"

_Static_assert(sizeof(jint) == 4 && sizeof(jchar) == 2 && sizeof(jdouble) == 8 && sizeof(jbyte) == 1,
               "JNI ABI sizes");

typedef struct {
  int32_t ticket_id;
  basis_draw_flight_ticket_t ticket;
} AndroidDrawTicketSlot;

typedef struct AndroidUiHost {
  int32_t handle;
  int32_t host_gen;
  int32_t last_seq;
  int32_t next_event_seq;
  int32_t next_ticket_id;
  int reject_next;
  int pool_initialized;
  basis_text_pool_t pool;
  jweak owner;
  jmethodID mid_on_measure;
  jmethodID mid_on_physical_destroy;
  jmethodID mid_on_apply_frame;
  JNIEnv *active_env;
  jobject active_peer;
  AndroidDrawTicketSlot *tickets;
  size_t ticket_count;
  size_t ticket_cap;
  struct AndroidUiHost *next;
} AndroidUiHost;

typedef struct {
  AndroidUiHost *host;
  JNIEnv *prev_env;
  jobject prev_peer;
} JniScopeGuard;

static int g_moonbit_initialized = 0;
static int32_t g_next_host_handle = 1;
static AndroidUiHost *g_hosts = NULL;

static void ensure_moonbit_init(void) {
  if (!g_moonbit_initialized) {
    moonbit_init();
    g_moonbit_initialized = 1;
  }
}

static AndroidUiHost *find_host(JNIEnv *env, jobject peer, int32_t handle) {
  if (handle <= 0) {
    return NULL;
  }
  for (AndroidUiHost *h = g_hosts; h != NULL; h = h->next) {
    if (h->handle == handle && (*env)->IsSameObject(env, peer, h->owner)) {
      return h;
    }
  }
  return NULL;
}

static JniScopeGuard enter_scope(AndroidUiHost *h, JNIEnv *env, jobject peer) {
  JniScopeGuard guard;
  guard.host = h;
  guard.prev_env = h->active_env;
  guard.prev_peer = h->active_peer;
  h->active_env = env;
  h->active_peer = peer;
  return guard;
}

static void leave_scope(JniScopeGuard guard) {
  guard.host->active_env = guard.prev_env;
  guard.host->active_peer = guard.prev_peer;
}

static int push_i32(int32_t **arr, size_t *len, size_t *cap, int32_t value) {
  if (*len == *cap) {
    size_t next_cap = (*cap == 0U) ? 8U : (*cap * 2U);
    int32_t *next = (int32_t *)malloc(next_cap * sizeof(int32_t));
    if (next == NULL) {
      return 0;
    }
    if (*len > 0U && *arr != NULL) {
      memcpy(next, *arr, (*len) * sizeof(int32_t));
    }
    free(*arr);
    *arr = next;
    *cap = next_cap;
  }
  (*arr)[(*len)++] = value;
  return 1;
}

static void android_pool_destroy_fn(void *destroy_ctx, int32_t shaped_text_id, void *native_obj) {
  (void)native_obj;
  AndroidUiHost *h = (AndroidUiHost *)destroy_ctx;
  if (h == NULL || h->active_env == NULL || h->active_peer == NULL) {
    return;
  }
  JNIEnv *env = h->active_env;
  if ((*env)->ExceptionCheck(env)) {
    return;
  }
  (*env)->CallVoidMethod(env, h->active_peer, h->mid_on_physical_destroy, (jint)shaped_text_id);
}

static BasisUiMeasureResult android_measure_cb(
    void *ctx,
    const uint16_t *utf16,
    int32_t utf16_len,
    double font_size,
    int32_t has_max_width,
    double max_width) {
  BasisUiMeasureResult empty = {0};
  AndroidUiHost *h = (AndroidUiHost *)ctx;
  if (h == NULL || !h->pool_initialized || h->active_env == NULL || h->active_peer == NULL) {
    return empty;
  }
  if (utf16_len < 0 || !isfinite(font_size) || font_size <= 0.0) {
    return empty;
  }
  if (has_max_width != 0 && (!isfinite(max_width) || max_width < 0.0)) {
    return empty;
  }
  JNIEnv *env = h->active_env;
  if ((*env)->ExceptionCheck(env)) {
    return empty;
  }

  int32_t shaped_id = basis_text_pool_alloc(&h->pool, (void *)(intptr_t)1);
  if (shaped_id <= 0) {
    return empty;
  }

  const jchar zero_char = 0;
  const jchar *chars = (utf16_len > 0 && utf16 != NULL) ? (const jchar *)utf16 : &zero_char;
  jstring jtext = (*env)->NewString(env, chars, (jsize)utf16_len);
  if (jtext == NULL || (*env)->ExceptionCheck(env)) {
    if (jtext != NULL) {
      (*env)->DeleteLocalRef(env, jtext);
    }
    (void)basis_text_pool_release_layout(&h->pool, shaped_id);
    return empty;
  }

  jdoubleArray metrics = (jdoubleArray)(*env)->CallObjectMethod(
      env,
      h->active_peer,
      h->mid_on_measure,
      (jint)shaped_id,
      jtext,
      (jdouble)font_size,
      (jboolean)(has_max_width != 0 ? 1 : 0),
      (jdouble)max_width);
  (*env)->DeleteLocalRef(env, jtext);

  if (metrics == NULL || (*env)->ExceptionCheck(env)) {
    if (metrics != NULL) {
      (*env)->DeleteLocalRef(env, metrics);
    }
    (void)basis_text_pool_release_layout(&h->pool, shaped_id);
    return empty;
  }

  jdouble vals[5] = {0.0, 0.0, 0.0, 0.0, 0.0};
  jsize len = (*env)->GetArrayLength(env, metrics);
  if (len == 5) {
    (*env)->GetDoubleArrayRegion(env, metrics, 0, 5, vals);
  }
  (*env)->DeleteLocalRef(env, metrics);

  if (len != 5 || (*env)->ExceptionCheck(env) || !isfinite(vals[0]) || !isfinite(vals[1]) ||
      !isfinite(vals[2]) || !isfinite(vals[3]) || !isfinite(vals[4]) || vals[0] < 0.0 ||
      vals[1] < 0.0 || vals[4] < 1.0) {
    (void)basis_text_pool_release_layout(&h->pool, shaped_id);
    return empty;
  }

  BasisUiMeasureResult res;
  res.id = shaped_id;
  res.width = vals[0];
  res.height = vals[1];
  res.first_baseline = vals[2];
  res.last_baseline = vals[3];
  res.line_count = (int32_t)vals[4];
  return res;
}

static void android_release_cb(void *ctx, int32_t shaped_text_id) {
  AndroidUiHost *h = (AndroidUiHost *)ctx;
  if (h == NULL || !h->pool_initialized) {
    return;
  }
  (void)basis_text_pool_release_layout(&h->pool, shaped_text_id);
}

static int32_t submit_frame_bytes(AndroidUiHost *h, const uint8_t *frame, int32_t frame_len) {
  if (h == NULL || !h->pool_initialized || h->active_env == NULL || h->active_peer == NULL ||
      frame == NULL || frame_len < 0) {
    return 0;
  }
  JNIEnv *env = h->active_env;
  if ((*env)->ExceptionCheck(env)) {
    return 0;
  }

  basis_ui_frame_header_t hdr;
  if (basis_ui_wire_validate_frame(frame, (size_t)frame_len, &hdr) != BASIS_UI_WIRE_OK) {
    return 0;
  }
  if (hdr.host_gen != h->host_gen || hdr.frame_seq <= h->last_seq) {
    return 0;
  }
  int is_full_sync = ((hdr.flags & BASIS_UI_FLAG_FULL_SYNC) != 0);
  if (!is_full_sync && hdr.base_seq != h->last_seq) {
    return 0;
  }

  /* Phase A: Stage candidate_held for every SetShapedText op with shaped_text_id > 0. */
  int32_t *staged = NULL;
  size_t staged_count = 0U;
  size_t staged_cap = 0U;

  basis_ui_wire_cursor_t cur;
  if (basis_ui_wire_cursor_init(&cur, frame, (size_t)frame_len) != BASIS_UI_WIRE_OK) {
    return 0;
  }
  basis_ui_downlink_op_t op;
  int32_t rc = 0;
  while ((rc = basis_ui_wire_next_op(&cur, &op)) == 1) {
    if (op.opcode == BASIS_UI_OP_SET_SHAPED_TEXT && op.shaped_text_id > 0) {
      if (basis_text_pool_stage_candidate(&h->pool, op.shaped_text_id) != BASIS_TEXT_POOL_OK ||
          !push_i32(&staged, &staged_count, &staged_cap, op.shaped_text_id)) {
        for (size_t i = 0U; i < staged_count; i++) {
          (void)basis_text_pool_cancel_candidate(&h->pool, staged[i]);
        }
        free(staged);
        return 0;
      }
    }
  }
  if (rc < 0) {
    for (size_t i = 0U; i < staged_count; i++) {
      (void)basis_text_pool_cancel_candidate(&h->pool, staged[i]);
    }
    free(staged);
    return 0;
  }

  /* Phase B: Forced rejection cancels candidate holds without mutating confirmed views. */
  if (h->reject_next) {
    h->reject_next = 0;
    for (size_t i = 0U; i < staged_count; i++) {
      (void)basis_text_pool_cancel_candidate(&h->pool, staged[i]);
    }
    free(staged);
    return 0;
  }

  /* Phase C: Copy validated frame to Java byte[] and apply to real Android View hierarchy. */
  jbyteArray jframe = (*env)->NewByteArray(env, (jsize)frame_len);
  if (jframe == NULL || (*env)->ExceptionCheck(env)) {
    if (jframe != NULL) {
      (*env)->DeleteLocalRef(env, jframe);
    }
    for (size_t i = 0U; i < staged_count; i++) {
      (void)basis_text_pool_cancel_candidate(&h->pool, staged[i]);
    }
    free(staged);
    return 0;
  }
  if (frame_len > 0) {
    (*env)->SetByteArrayRegion(env, jframe, 0, (jsize)frame_len, (const jbyte *)frame);
  }
  jboolean applied = 0;
  if (!(*env)->ExceptionCheck(env)) {
    applied = (*env)->CallBooleanMethod(env, h->active_peer, h->mid_on_apply_frame, jframe);
  }
  (*env)->DeleteLocalRef(env, jframe);

  if (!applied || (*env)->ExceptionCheck(env)) {
    for (size_t i = 0U; i < staged_count; i++) {
      (void)basis_text_pool_cancel_candidate(&h->pool, staged[i]);
    }
    free(staged);
    return 0;
  }

  /* Phase D: Release candidate holds now that confirmed views acquired their handles. */
  for (size_t i = 0U; i < staged_count; i++) {
    (void)basis_text_pool_end_candidate(&h->pool, staged[i]);
  }
  free(staged);

  h->last_seq = hdr.frame_seq;
  return 1;
}

static int32_t android_submit_cb(void *ctx, const uint8_t *frame, int32_t frame_len) {
  return submit_frame_bytes((AndroidUiHost *)ctx, frame, frame_len);
}

static BasisUiCallbacks make_callbacks(AndroidUiHost *h) {
  BasisUiCallbacks cb;
  cb.context = h;
  cb.measure = android_measure_cb;
  cb.release = android_release_cb;
  cb.submit = android_submit_cb;
  return cb;
}

static double sanitize_non_neg_double(double value) {
  return (isfinite(value) && value > 0.0) ? value : 0.0;
}

static int32_t enqueue_encoded_event(int32_t instance, const basis_ui_uplink_event_t *ev) {
  if (instance <= 0 || ev == NULL) {
    return 0;
  }
  size_t need_len = 0U;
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
  size_t wire_len = 0U;
  if (basis_ui_wire_encode_event(ev, wire, need_len, &wire_len) != BASIS_UI_WIRE_OK) {
    free(heap_buf);
    return 0;
  }
  moonbit_bytes_t mb = moonbit_make_bytes_raw((int32_t)wire_len);
  memcpy(mb, wire, wire_len);
  free(heap_buf);
  int32_t ok = basis_ui_enqueue_event(instance, mb, (int32_t)wire_len);
  moonbit_decref(mb);
  return ok;
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeCreateHost(
    JNIEnv *env,
    jobject peer,
    jint host_gen,
    jint pool_start_id) {
  ensure_moonbit_init();
  jclass cls = (*env)->GetObjectClass(env, peer);
  if (cls == NULL || (*env)->ExceptionCheck(env)) {
    return 0;
  }
  jmethodID mid_measure = (*env)->GetMethodID(env, cls, "onMeasure", "(ILjava/lang/String;DZD)[D");
  jmethodID mid_destroy = (*env)->GetMethodID(env, cls, "onPhysicalDestroy", "(I)V");
  jmethodID mid_apply = (*env)->GetMethodID(env, cls, "onApplyFrame", "([B)Z");
  (*env)->DeleteLocalRef(env, cls);
  if (mid_measure == NULL || mid_destroy == NULL || mid_apply == NULL ||
      (*env)->ExceptionCheck(env)) {
    return 0;
  }

  AndroidUiHost *h = (AndroidUiHost *)calloc(1U, sizeof(AndroidUiHost));
  if (h == NULL) {
    return 0;
  }
  h->owner = (*env)->NewWeakGlobalRef(env, peer);
  if (h->owner == NULL || (*env)->ExceptionCheck(env)) {
    free(h);
    return 0;
  }
  if (basis_text_pool_init(&h->pool, (int32_t)pool_start_id, android_pool_destroy_fn, h) !=
      BASIS_TEXT_POOL_OK) {
    (*env)->DeleteWeakGlobalRef(env, h->owner);
    free(h);
    return 0;
  }

  h->handle = g_next_host_handle++;
  h->host_gen = (int32_t)host_gen;
  h->last_seq = 0;
  h->next_event_seq = 1;
  h->next_ticket_id = 1;
  h->reject_next = 0;
  h->pool_initialized = 1;
  h->mid_on_measure = mid_measure;
  h->mid_on_physical_destroy = mid_destroy;
  h->mid_on_apply_frame = mid_apply;
  h->next = g_hosts;
  g_hosts = h;
  return (jint)h->handle;
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeDestroyHost(
    JNIEnv *env,
    jobject peer,
    jint host_handle) {
  AndroidUiHost **link = &g_hosts;
  while (*link != NULL) {
    AndroidUiHost *h = *link;
    if (h->handle == (int32_t)host_handle && (*env)->IsSameObject(env, peer, h->owner)) {
      *link = h->next;
      size_t leaked = 0U;
      if (h->pool_initialized) {
        h->pool_initialized = 0;
        leaked = basis_text_pool_deinit(&h->pool);
      }
      for (size_t i = 0U; i < h->ticket_count; i++) {
        free(h->tickets[i].ticket.drawn_ids);
      }
      free(h->tickets);
      (*env)->DeleteWeakGlobalRef(env, h->owner);
      free(h);
      return (jint)leaked;
    }
    link = &h->next;
  }
  return -1;
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeSelectRoot(
    JNIEnv *env,
    jobject peer,
    jint root_kind) {
  (void)env;
  (void)peer;
  ensure_moonbit_init();
  return (jint)basis_ui_select_root((int32_t)root_kind);
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeMount(
    JNIEnv *env,
    jobject peer,
    jint host_gen,
    jdouble width,
    jdouble height,
    jdouble scale,
    jint dark_mode,
    jdouble safe_top,
    jdouble safe_left,
    jdouble safe_bottom,
    jdouble safe_right) {
  (void)env;
  (void)peer;
  ensure_moonbit_init();
  return (jint)basis_ui_mount(
      (int32_t)host_gen,
      (double)width,
      (double)height,
      (double)scale,
      (int32_t)dark_mode,
      (double)safe_top,
      (double)safe_left,
      (double)safe_bottom,
      (double)safe_right);
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeTick(
    JNIEnv *env,
    jobject peer,
    jint host_handle,
    jint instance) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  if (h == NULL || instance <= 0) {
    return 0;
  }
  JniScopeGuard guard = enter_scope(h, env, peer);
  basis_ui_install(make_callbacks(h));
  int32_t ok = basis_ui_flush((int32_t)instance);
  BasisUiCallbacks empty = {0};
  basis_ui_install(empty);
  leave_scope(guard);
  return (jint)ok;
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeReconnect(
    JNIEnv *env,
    jobject peer,
    jint host_handle,
    jint instance,
    jint new_host_gen,
    jdouble width,
    jdouble height,
    jdouble scale,
    jint dark_mode,
    jdouble safe_top,
    jdouble safe_left,
    jdouble safe_bottom,
    jdouble safe_right) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  if (h == NULL || instance <= 0) {
    return 0;
  }
  JniScopeGuard guard = enter_scope(h, env, peer);
  basis_ui_install(make_callbacks(h));
  int32_t ok = basis_ui_reconnect(
      (int32_t)instance,
      (int32_t)new_host_gen,
      (double)width,
      (double)height,
      (double)scale,
      (int32_t)dark_mode,
      (double)safe_top,
      (double)safe_left,
      (double)safe_bottom,
      (double)safe_right);
  BasisUiCallbacks empty = {0};
  basis_ui_install(empty);
  leave_scope(guard);
  return (jint)ok;
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeDispose(
    JNIEnv *env,
    jobject peer,
    jint host_handle,
    jint instance) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  if (h == NULL || instance <= 0) {
    return 0;
  }
  JniScopeGuard guard = enter_scope(h, env, peer);
  basis_ui_install(make_callbacks(h));
  int32_t ok = basis_ui_dispose((int32_t)instance);
  BasisUiCallbacks empty = {0};
  basis_ui_install(empty);
  leave_scope(guard);
  return (jint)ok;
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeStat(
    JNIEnv *env,
    jobject peer,
    jint instance,
    jint field) {
  (void)env;
  (void)peer;
  ensure_moonbit_init();
  return (jint)basis_ui_stat((int32_t)instance, (int32_t)field);
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeEnqueuePress(
    JNIEnv *env,
    jobject peer,
    jint host_handle,
    jint instance,
    jint view_id) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  if (h == NULL) {
    return 0;
  }
  basis_ui_uplink_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.host_gen = h->host_gen;
  ev.event_seq = h->next_event_seq++;
  ev.view_id = (int32_t)view_id;
  ev.kind = BASIS_UI_UPLINK_PRESS;
  return (jint)enqueue_encoded_event((int32_t)instance, &ev);
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeEnqueuePointer(
    JNIEnv *env,
    jobject peer,
    jint host_handle,
    jint instance,
    jint view_id,
    jint kind,
    jdouble x,
    jdouble y) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  if (h == NULL) {
    return 0;
  }
  if (kind != (jint)BASIS_UI_UPLINK_POINTER_DOWN && kind != (jint)BASIS_UI_UPLINK_POINTER_UP &&
      kind != (jint)BASIS_UI_UPLINK_POINTER_CANCEL) {
    return 0;
  }
  basis_ui_uplink_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.host_gen = h->host_gen;
  ev.event_seq = h->next_event_seq++;
  ev.view_id = (int32_t)view_id;
  ev.kind = (basis_ui_uplink_kind_t)kind;
  ev.x = (double)x;
  ev.y = (double)y;
  return (jint)enqueue_encoded_event((int32_t)instance, &ev);
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeEnqueueImageLoaded(
    JNIEnv *env,
    jobject peer,
    jint host_handle,
    jint instance,
    jint view_id,
    jint request_id,
    jdouble width,
    jdouble height) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  if (h == NULL) {
    return 0;
  }
  basis_ui_uplink_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.host_gen = h->host_gen;
  ev.event_seq = h->next_event_seq++;
  ev.view_id = (int32_t)view_id;
  ev.kind = BASIS_UI_UPLINK_IMAGE_LOADED;
  ev.request_id = (int32_t)request_id;
  ev.width = (double)width;
  ev.height = (double)height;
  return (jint)enqueue_encoded_event((int32_t)instance, &ev);
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeEnqueueImageFailed(
    JNIEnv *env,
    jobject peer,
    jint host_handle,
    jint instance,
    jint view_id,
    jint request_id) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  if (h == NULL) {
    return 0;
  }
  basis_ui_uplink_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.host_gen = h->host_gen;
  ev.event_seq = h->next_event_seq++;
  ev.view_id = (int32_t)view_id;
  ev.kind = BASIS_UI_UPLINK_IMAGE_FAILED;
  ev.request_id = (int32_t)request_id;
  return (jint)enqueue_encoded_event((int32_t)instance, &ev);
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeEnqueueEnvironment(
    JNIEnv *env,
    jobject peer,
    jint host_handle,
    jint instance,
    jint dark_mode,
    jdouble width,
    jdouble height,
    jdouble scale,
    jdouble safe_top,
    jdouble safe_left,
    jdouble safe_bottom,
    jdouble safe_right) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  if (h == NULL) {
    return 0;
  }
  basis_ui_uplink_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.host_gen = h->host_gen;
  ev.event_seq = h->next_event_seq++;
  ev.view_id = 0;
  ev.kind = BASIS_UI_UPLINK_ENVIRONMENT_CHANGED;
  ev.dark_mode = (int32_t)dark_mode;
  ev.width = (double)width;
  ev.height = (double)height;
  ev.scale = (double)scale;
  ev.safe_top = (double)safe_top;
  ev.safe_left = (double)safe_left;
  ev.safe_bottom = (double)safe_bottom;
  ev.safe_right = (double)safe_right;
  return (jint)enqueue_encoded_event((int32_t)instance, &ev);
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeEnqueueScroll(
    JNIEnv *env,
    jobject peer,
    jint host_handle,
    jint instance,
    jint view_id,
    jdouble offset_x,
    jdouble offset_y,
    jdouble viewport_w,
    jdouble viewport_h,
    jint scroll_flags) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  if (h == NULL) {
    return 0;
  }
  basis_ui_uplink_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.host_gen = h->host_gen;
  ev.event_seq = h->next_event_seq++;
  ev.view_id = (int32_t)view_id;
  ev.kind = BASIS_UI_UPLINK_SCROLL_CHANGED;
  ev.scroll_flags = (int32_t)scroll_flags & BASIS_UI_SCROLL_EVENT_FLAGS_VALID_MASK;
  ev.offset_x = sanitize_non_neg_double((double)offset_x);
  ev.offset_y = sanitize_non_neg_double((double)offset_y);
  ev.viewport_w = sanitize_non_neg_double((double)viewport_w);
  ev.viewport_h = sanitize_non_neg_double((double)viewport_h);
  return (jint)enqueue_encoded_event((int32_t)instance, &ev);
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeEnqueueTextInputSnapshot(
    JNIEnv *env,
    jobject peer,
    jint host_handle,
    jint instance,
    jint view_id,
    jint version,
    jstring text,
    jint sel_start,
    jint sel_end,
    jint marked_start,
    jint marked_end,
    jboolean focused) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  if (h == NULL || text == NULL) {
    return 0;
  }
  jsize len = (*env)->GetStringLength(env, text);
  if (len < 0) {
    return 0;
  }
  uint16_t stack_u16[128];
  uint16_t *u16 = stack_u16;
  uint16_t *heap_u16 = NULL;
  if (len > 128) {
    heap_u16 = (uint16_t *)malloc((size_t)len * sizeof(uint16_t));
    if (heap_u16 == NULL) {
      return 0;
    }
    u16 = heap_u16;
  }
  if (len > 0) {
    (*env)->GetStringRegion(env, text, 0, len, (jchar *)u16);
    if ((*env)->ExceptionCheck(env)) {
      free(heap_u16);
      return 0;
    }
  }
  basis_ui_uplink_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.host_gen = h->host_gen;
  ev.event_seq = h->next_event_seq++;
  ev.view_id = (int32_t)view_id;
  ev.kind = BASIS_UI_UPLINK_TEXT_INPUT_SNAPSHOT;
  ev.input_version = (int32_t)version;
  ev.sel_start = (int32_t)sel_start;
  ev.sel_end = (int32_t)sel_end;
  ev.marked_start = (int32_t)marked_start;
  ev.marked_end = (int32_t)marked_end;
  ev.input_flags = focused ? BASIS_UI_TEXT_INPUT_EVENT_FLAG_FOCUSED : 0;
  ev.focused = focused ? 1 : 0;
  ev.text_utf16 = (len > 0) ? u16 : NULL;
  ev.text_utf16_units = (int32_t)len;
  int32_t ok = enqueue_encoded_event((int32_t)instance, &ev);
  free(heap_u16);
  return (jint)ok;
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeEnqueueTextInputFocus(
    JNIEnv *env,
    jobject peer,
    jint host_handle,
    jint instance,
    jint view_id,
    jboolean focused) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  if (h == NULL) {
    return 0;
  }
  basis_ui_uplink_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.host_gen = h->host_gen;
  ev.event_seq = h->next_event_seq++;
  ev.view_id = (int32_t)view_id;
  ev.kind = BASIS_UI_UPLINK_TEXT_INPUT_FOCUS;
  ev.focused = focused ? 1 : 0;
  return (jint)enqueue_encoded_event((int32_t)instance, &ev);
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeSubmitFrame(
    JNIEnv *env,
    jobject peer,
    jint host_handle,
    jbyteArray frame) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  if (h == NULL || frame == NULL) {
    return 0;
  }
  jsize len = (*env)->GetArrayLength(env, frame);
  if (len <= 0) {
    return 0;
  }
  uint8_t *buf = (uint8_t *)malloc((size_t)len);
  if (buf == NULL) {
    return 0;
  }
  (*env)->GetByteArrayRegion(env, frame, 0, len, (jbyte *)buf);
  if ((*env)->ExceptionCheck(env)) {
    free(buf);
    return 0;
  }
  JniScopeGuard guard = enter_scope(h, env, peer);
  int32_t ok = submit_frame_bytes(h, buf, (int32_t)len);
  leave_scope(guard);
  free(buf);
  return (jint)ok;
}

JNIEXPORT void JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeSetRejectNext(
    JNIEnv *env,
    jobject peer,
    jint host_handle,
    jboolean reject) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  if (h != NULL) {
    h->reject_next = reject ? 1 : 0;
  }
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeMeasureDirect(
    JNIEnv *env,
    jobject peer,
    jint host_handle,
    jstring text,
    jdouble font_size,
    jboolean has_max_width,
    jdouble max_width) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  if (h == NULL || text == NULL) {
    return 0;
  }
  jsize len = (*env)->GetStringLength(env, text);
  if (len < 0) {
    return 0;
  }
  uint16_t stack_buf[128];
  uint16_t *buf = (len <= 128) ? stack_buf : (uint16_t *)malloc((size_t)len * sizeof(uint16_t));
  if (buf == NULL) {
    return 0;
  }
  if (len > 0) {
    (*env)->GetStringRegion(env, text, 0, len, (jchar *)buf);
    if ((*env)->ExceptionCheck(env)) {
      if (buf != stack_buf) {
        free(buf);
      }
      return 0;
    }
  }
  JniScopeGuard guard = enter_scope(h, env, peer);
  BasisUiMeasureResult res = android_measure_cb(
      h, buf, (int32_t)len, (double)font_size, has_max_width ? 1 : 0, (double)max_width);
  leave_scope(guard);
  if (buf != stack_buf) {
    free(buf);
  }
  return (jint)res.id;
}

JNIEXPORT void JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeReleaseLayout(
    JNIEnv *env,
    jobject peer,
    jint host_handle,
    jint shaped_text_id) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  if (h == NULL || !h->pool_initialized) {
    return;
  }
  JniScopeGuard guard = enter_scope(h, env, peer);
  (void)basis_text_pool_release_layout(&h->pool, (int32_t)shaped_text_id);
  leave_scope(guard);
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeViewAcquire(
    JNIEnv *env,
    jobject peer,
    jint host_handle,
    jint shaped_text_id) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  if (h == NULL || !h->pool_initialized) {
    return BASIS_TEXT_POOL_ERR_INVALID_ARG;
  }
  JniScopeGuard guard = enter_scope(h, env, peer);
  int32_t rc = basis_text_pool_view_acquire(&h->pool, (int32_t)shaped_text_id);
  leave_scope(guard);
  return (jint)rc;
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeViewRetire(
    JNIEnv *env,
    jobject peer,
    jint host_handle,
    jint shaped_text_id) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  if (h == NULL || !h->pool_initialized) {
    return BASIS_TEXT_POOL_ERR_INVALID_ARG;
  }
  JniScopeGuard guard = enter_scope(h, env, peer);
  int32_t rc = basis_text_pool_view_retire(&h->pool, (int32_t)shaped_text_id);
  leave_scope(guard);
  return (jint)rc;
}

JNIEXPORT jboolean JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeBeginDrawFlight(
    JNIEnv *env,
    jobject peer,
    jint host_handle,
    jint shaped_text_id) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  if (h == NULL || !h->pool_initialized) {
    return 0;
  }
  return (basis_text_pool_begin_draw_flight(&h->pool, (int32_t)shaped_text_id) ==
          BASIS_TEXT_POOL_OK)
             ? 1
             : 0;
}

JNIEXPORT void JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeEndDrawFlight(
    JNIEnv *env,
    jobject peer,
    jint host_handle,
    jint shaped_text_id) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  if (h == NULL || !h->pool_initialized) {
    return;
  }
  JniScopeGuard guard = enter_scope(h, env, peer);
  (void)basis_text_pool_end_draw_flight(&h->pool, (int32_t)shaped_text_id);
  leave_scope(guard);
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeAcquireDrawTicket(
    JNIEnv *env,
    jobject peer,
    jint host_handle,
    jintArray shaped_text_ids) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  if (h == NULL || !h->pool_initialized || shaped_text_ids == NULL) {
    return 0;
  }
  jsize count = (*env)->GetArrayLength(env, shaped_text_ids);
  if (count <= 0) {
    return 0;
  }
  int32_t *ids = (int32_t *)malloc((size_t)count * sizeof(int32_t));
  if (ids == NULL) {
    return 0;
  }
  (*env)->GetIntArrayRegion(env, shaped_text_ids, 0, count, (jint *)ids);
  if ((*env)->ExceptionCheck(env)) {
    free(ids);
    return 0;
  }

  basis_draw_flight_ticket_t ticket = {0};
  int32_t rc = basis_text_pool_acquire_draw_ticket(&h->pool, ids, (size_t)count, &ticket);
  free(ids);
  if (rc != BASIS_TEXT_POOL_OK) {
    return 0;
  }

  if (h->ticket_count == h->ticket_cap) {
    size_t next_cap = (h->ticket_cap == 0U) ? 4U : (h->ticket_cap * 2U);
    AndroidDrawTicketSlot *next =
        (AndroidDrawTicketSlot *)malloc(next_cap * sizeof(AndroidDrawTicketSlot));
    if (next == NULL) {
      JniScopeGuard guard = enter_scope(h, env, peer);
      (void)basis_text_pool_finish_draw_ticket(&h->pool, &ticket);
      leave_scope(guard);
      return 0;
    }
    if (h->ticket_count > 0U && h->tickets != NULL) {
      memcpy(next, h->tickets, h->ticket_count * sizeof(AndroidDrawTicketSlot));
    }
    free(h->tickets);
    h->tickets = next;
    h->ticket_cap = next_cap;
  }
  int32_t tid = h->next_ticket_id++;
  h->tickets[h->ticket_count].ticket_id = tid;
  h->tickets[h->ticket_count].ticket = ticket;
  h->ticket_count += 1U;
  return (jint)tid;
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeFinishDrawTicket(
    JNIEnv *env,
    jobject peer,
    jint host_handle,
    jint ticket_id) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  if (h == NULL || !h->pool_initialized || ticket_id <= 0) {
    return BASIS_TEXT_POOL_ERR_INVALID_ARG;
  }
  for (size_t i = 0U; i < h->ticket_count; i++) {
    if (h->tickets[i].ticket_id == (int32_t)ticket_id) {
      basis_draw_flight_ticket_t ticket = h->tickets[i].ticket;
      h->tickets[i] = h->tickets[h->ticket_count - 1U];
      h->ticket_count -= 1U;
      JniScopeGuard guard = enter_scope(h, env, peer);
      int32_t rc = basis_text_pool_finish_draw_ticket(&h->pool, &ticket);
      leave_scope(guard);
      return (jint)rc;
    }
  }
  return BASIS_TEXT_POOL_ERR_INVALID_ARG;
}

JNIEXPORT jintArray JNICALL Java_lab_fluxion_basis_ui_UiNative_nativePoolStats(
    JNIEnv *env,
    jobject peer,
    jint host_handle) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  jintArray out = (*env)->NewIntArray(env, 7);
  if (out == NULL) {
    return NULL;
  }
  jint vals[7] = {0, 0, 0, 0, 0, 0, 0};
  if (h != NULL && h->pool_initialized) {
    vals[0] = (jint)basis_text_pool_is_clean(&h->pool);
    vals[1] = (jint)h->pool.active_count;
    vals[2] = (jint)h->pool.alloc_count;
    vals[3] = (jint)h->pool.layout_release_count;
    vals[4] = (jint)h->pool.physical_release_count;
    vals[5] = (jint)h->pool.violation_count;
    vals[6] = (jint)h->pool.premature_release_count;
  }
  (*env)->SetIntArrayRegion(env, out, 0, 7, vals);
  return out;
}

JNIEXPORT jintArray JNICALL Java_lab_fluxion_basis_ui_UiNative_nativePoolHolders(
    JNIEnv *env,
    jobject peer,
    jint host_handle,
    jint shaped_text_id) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  jintArray out = (*env)->NewIntArray(env, 5);
  if (out == NULL) {
    return NULL;
  }
  jint vals[5] = {0, 0, 0, 0, 0};
  if (h != NULL && h->pool_initialized) {
    basis_text_holder_counts_t counts = {0, 0, 0, 0};
    if (basis_text_pool_get_holders(&h->pool, (int32_t)shaped_text_id, &counts) == 1) {
      vals[0] = 1;
      vals[1] = (jint)counts.layout_held;
      vals[2] = (jint)counts.view_or_scene_held;
      vals[3] = (jint)counts.candidate_held;
      vals[4] = (jint)counts.draw_in_flight;
    }
  }
  (*env)->SetIntArrayRegion(env, out, 0, 5, vals);
  return out;
}

JNIEXPORT jboolean JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeVerifyBorrowEnqueue(
    JNIEnv *env,
    jobject peer,
    jint host_handle,
    jint instance,
    jint view_id) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  if (h == NULL || instance <= 0) {
    return 0;
  }
  basis_ui_uplink_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.host_gen = h->host_gen;
  ev.event_seq = h->next_event_seq++;
  ev.view_id = (int32_t)view_id;
  ev.kind = BASIS_UI_UPLINK_PRESS;
  uint8_t wire[96];
  size_t wire_len = 0U;
  if (basis_ui_wire_encode_event(&ev, wire, sizeof(wire), &wire_len) != BASIS_UI_WIRE_OK) {
    return 0;
  }
  moonbit_bytes_t mb = moonbit_make_bytes_raw((int32_t)wire_len);
  memcpy(mb, wire, wire_len);
  int32_t ok = basis_ui_enqueue_event((int32_t)instance, mb, (int32_t)wire_len);
  int rc_ok = (Moonbit_rc_count(Moonbit_object_header(mb)) == 1);
  memset(mb, 0, wire_len);
  moonbit_decref(mb);
  return (ok == 1 && rc_ok) ? 1 : 0;
}
