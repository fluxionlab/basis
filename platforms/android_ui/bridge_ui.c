#include "abi.h"
#include "basis_text_pool.h"
#include "basis_ui_canvas.h"
#include "basis_ui_wire.h"

#include <jni.h>
#include <limits.h>
#include <math.h>
#include <stdatomic.h>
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
  int32_t bound_wake_instance;
  int reject_next;
  int pool_initialized;
  basis_text_pool_t pool;
  jweak owner;
  jmethodID mid_on_measure;
  jmethodID mid_on_physical_destroy;
  jmethodID mid_on_apply_frame;
  jmethodID mid_on_decoded_locus_frame;
  jmethodID mid_on_wake;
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
static _Atomic(JavaVM *) g_jvm = NULL;
static int32_t g_next_host_handle = 1;
static AndroidUiHost *g_hosts = NULL;
static int32_t g_live_hosts = 0;
static int32_t g_live_weak_global_refs = 0;
static int32_t g_live_local_refs = 0;

static void tracked_delete_local_ref(JNIEnv *env, jobject obj) {
  if (obj != NULL) {
    (*env)->DeleteLocalRef(env, obj);
    g_live_local_refs -= 1;
  }
}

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

static int push_f64(double **arr, size_t *len, size_t *cap, double value) {
  if (*len == *cap) {
    size_t next_cap = (*cap == 0U) ? 16U : (*cap * 2U);
    double *next = (double *)malloc(next_cap * sizeof(double));
    if (next == NULL) {
      return 0;
    }
    if (*len > 0U && *arr != NULL) {
      memcpy(next, *arr, (*len) * sizeof(double));
    }
    free(*arr);
    *arr = next;
    *cap = next_cap;
  }
  (*arr)[(*len)++] = value;
  return 1;
}

static int32_t bridge_sat_floor_i32(double v, int32_t lo, int32_t hi) {
  if (isnan(v) || v <= (double)lo) {
    return lo;
  }
  if (v >= (double)hi) {
    return hi;
  }
  double f = floor(v);
  if (isnan(f) || f <= (double)lo) {
    return lo;
  }
  if (f >= (double)hi) {
    return hi;
  }
  return (int32_t)f;
}

static int32_t bridge_sat_ceil_i32(double v, int32_t lo, int32_t hi) {
  if (isnan(v) || v <= (double)lo) {
    return lo;
  }
  if (v >= (double)hi) {
    return hi;
  }
  double c = ceil(v);
  if (isnan(c) || c <= (double)lo) {
    return lo;
  }
  if (c >= (double)hi) {
    return hi;
  }
  return (int32_t)c;
}

static double bridge_clamp_canvas_coord(double v) {
  if (!isfinite(v)) {
    return 0.0;
  }
  if (v < -100000.0) {
    return -100000.0;
  }
  if (v > 100000.0) {
    return 100000.0;
  }
  return v;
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

static void android_wake_cb(void *ctx, int32_t instance) {
  AndroidUiHost *h = (AndroidUiHost *)ctx;
  if (h == NULL || instance <= 0) {
    return;
  }
  JavaVM *jvm = atomic_load_explicit(&g_jvm, memory_order_acquire);
  if (jvm == NULL || h->owner == NULL || h->mid_on_wake == NULL) {
    return;
  }
  JNIEnv *env = NULL;
  int attached = 0;
  void *raw_env = NULL;
  jint env_rc = (*jvm)->GetEnv(jvm, &raw_env, JNI_VERSION_1_6);
  if (env_rc == JNI_OK && raw_env != NULL) {
    env = (JNIEnv *)raw_env;
  } else if (env_rc == JNI_EDETACHED) {
    if ((*jvm)->AttachCurrentThread(jvm, &env, NULL) != JNI_OK || env == NULL) {
      return;
    }
    attached = 1;
  } else {
    return;
  }

  /*
   * Promote weak global ref directly without touching the non-atomic UI-thread
   * g_live_local_refs counter; balanced DeleteLocalRef guarantees 0 JNI ref leaks.
   */
  jobject peer = (*env)->NewLocalRef(env, h->owner);
  if (peer != NULL && !(*env)->ExceptionCheck(env)) {
    (*env)->CallVoidMethod(env, peer, h->mid_on_wake, (jint)instance);
    if ((*env)->ExceptionCheck(env)) {
      (*env)->ExceptionClear(env);
    }
  } else if ((*env)->ExceptionCheck(env)) {
    (*env)->ExceptionClear(env);
  }
  if (peer != NULL) {
    (*env)->DeleteLocalRef(env, peer);
  }
  if (attached) {
    (void)(*jvm)->DetachCurrentThread(jvm);
  }
}

static BasisUiMeasureResult android_measure_cb(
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
  if (jtext != NULL) {
    g_live_local_refs += 1;
  }
  if (jtext == NULL || (*env)->ExceptionCheck(env)) {
    tracked_delete_local_ref(env, jtext);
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
      (jdouble)max_width,
      (jint)font_weight,
      (jint)text_align,
      (jint)max_lines,
      (jint)ellipsis);
  if (metrics != NULL) {
    g_live_local_refs += 1;
  }
  tracked_delete_local_ref(env, jtext);

  if (metrics == NULL || (*env)->ExceptionCheck(env)) {
    tracked_delete_local_ref(env, metrics);
    (void)basis_text_pool_release_layout(&h->pool, shaped_id);
    return empty;
  }

  jdouble vals[5] = {0.0, 0.0, 0.0, 0.0, 0.0};
  jsize len = (*env)->GetArrayLength(env, metrics);
  if (len == 5) {
    (*env)->GetDoubleArrayRegion(env, metrics, 0, 5, vals);
  }
  tracked_delete_local_ref(env, metrics);

  if (len != 5 || (*env)->ExceptionCheck(env) || !isfinite(vals[0]) || !isfinite(vals[1]) ||
      !isfinite(vals[2]) || !isfinite(vals[3]) || !isfinite(vals[4]) || vals[0] < 0.0 ||
      vals[1] < 0.0 || vals[4] < 1.0 || vals[4] > (double)INT32_MAX) {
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

  /* Phase A: Stage candidate_held for every SetShapedText and SetCanvasFrame active text ID. */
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
      if (basis_text_pool_stage_candidate(&h->pool, op.shaped_text_id) != BASIS_TEXT_POOL_OK) {
        for (size_t i = 0U; i < staged_count; i++) {
          (void)basis_text_pool_cancel_candidate(&h->pool, staged[i]);
        }
        free(staged);
        return 0;
      }
      if (!push_i32(&staged, &staged_count, &staged_cap, op.shaped_text_id)) {
        (void)basis_text_pool_cancel_candidate(&h->pool, op.shaped_text_id);
        for (size_t i = 0U; i < staged_count; i++) {
          (void)basis_text_pool_cancel_candidate(&h->pool, staged[i]);
        }
        free(staged);
        return 0;
      }
    } else if (op.opcode == BASIS_UI_OP_SET_CANVAS_FRAME && op.canvas_active_text_count > 0) {
      for (int32_t i = 0; i < op.canvas_active_text_count; i++) {
        int32_t tid = basis_ui_wire_read_i32_le(op.canvas_active_text_ids_le + (size_t)i * 4U);
        if (basis_text_pool_stage_candidate(&h->pool, tid) != BASIS_TEXT_POOL_OK) {
          for (size_t j = 0U; j < staged_count; j++) {
            (void)basis_text_pool_cancel_candidate(&h->pool, staged[j]);
          }
          free(staged);
          return 0;
        }
        if (!push_i32(&staged, &staged_count, &staged_cap, tid)) {
          (void)basis_text_pool_cancel_candidate(&h->pool, tid);
          for (size_t j = 0U; j < staged_count; j++) {
            (void)basis_text_pool_cancel_candidate(&h->pool, staged[j]);
          }
          free(staged);
          return 0;
        }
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
  if (jframe != NULL) {
    g_live_local_refs += 1;
  }
  if (jframe == NULL || (*env)->ExceptionCheck(env)) {
    tracked_delete_local_ref(env, jframe);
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
  tracked_delete_local_ref(env, jframe);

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
  JavaVM *jvm = NULL;
  if ((*env)->GetJavaVM(env, &jvm) == JNI_OK && jvm != NULL) {
    atomic_store_explicit(&g_jvm, jvm, memory_order_release);
  }
  jclass cls = (*env)->GetObjectClass(env, peer);
  if (cls != NULL) {
    g_live_local_refs += 1;
  }
  if (cls == NULL || (*env)->ExceptionCheck(env)) {
    tracked_delete_local_ref(env, cls);
    return 0;
  }
  jmethodID mid_measure = (*env)->GetMethodID(env, cls, "onMeasure", "(ILjava/lang/String;DZDIIII)[D");
  jmethodID mid_destroy = (*env)->GetMethodID(env, cls, "onPhysicalDestroy", "(I)V");
  jmethodID mid_apply = (*env)->GetMethodID(env, cls, "onApplyFrame", "([B)Z");
  jmethodID mid_decoded_locus =
      (*env)->GetMethodID(env, cls, "onDecodedLocusFrame", "(I[I[I[D)V");
  jmethodID mid_wake = (*env)->GetMethodID(env, cls, "onWake", "(I)V");
  tracked_delete_local_ref(env, cls);
  if (mid_measure == NULL || mid_destroy == NULL || mid_apply == NULL ||
      mid_decoded_locus == NULL || mid_wake == NULL || (*env)->ExceptionCheck(env)) {
    return 0;
  }

  AndroidUiHost *h = (AndroidUiHost *)calloc(1U, sizeof(AndroidUiHost));
  if (h == NULL) {
    return 0;
  }
  h->owner = (*env)->NewWeakGlobalRef(env, peer);
  if (h->owner != NULL) {
    g_live_weak_global_refs += 1;
  }
  if (h->owner == NULL || (*env)->ExceptionCheck(env)) {
    if (h->owner != NULL) {
      (*env)->DeleteWeakGlobalRef(env, h->owner);
      g_live_weak_global_refs -= 1;
    }
    free(h);
    return 0;
  }
  if (basis_text_pool_init(&h->pool, (int32_t)pool_start_id, android_pool_destroy_fn, h) !=
      BASIS_TEXT_POOL_OK) {
    (*env)->DeleteWeakGlobalRef(env, h->owner);
    g_live_weak_global_refs -= 1;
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
  h->mid_on_decoded_locus_frame = mid_decoded_locus;
  h->mid_on_wake = mid_wake;
  h->bound_wake_instance = 0;
  h->next = g_hosts;
  g_hosts = h;
  g_live_hosts += 1;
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
      if (h->bound_wake_instance > 0) {
        int32_t bound = h->bound_wake_instance;
        h->bound_wake_instance = 0;
        basis_ui_unregister_wake(bound, h);
      }
      *link = h->next;
      g_live_hosts -= 1;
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
      g_live_weak_global_refs -= 1;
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
  if (h->bound_wake_instance == (int32_t)instance) {
    h->bound_wake_instance = 0;
    basis_ui_unregister_wake((int32_t)instance, h);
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

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeReconnectExt(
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
    jdouble safe_right,
    jdouble keyboard_inset,
    jdouble font_scale) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  if (h == NULL || instance <= 0) {
    return 0;
  }
  if (h->bound_wake_instance == (int32_t)instance) {
    h->bound_wake_instance = 0;
    basis_ui_unregister_wake((int32_t)instance, h);
  }
  JniScopeGuard guard = enter_scope(h, env, peer);
  basis_ui_install(make_callbacks(h));
  int32_t ok = basis_ui_reconnect_ext(
      (int32_t)instance,
      (int32_t)new_host_gen,
      (double)width,
      (double)height,
      (double)scale,
      (int32_t)dark_mode,
      (double)safe_top,
      (double)safe_left,
      (double)safe_bottom,
      (double)safe_right,
      (double)keyboard_inset,
      (double)font_scale);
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
  if (h->bound_wake_instance == (int32_t)instance) {
    h->bound_wake_instance = 0;
    basis_ui_unregister_wake((int32_t)instance, h);
  }
  JniScopeGuard guard = enter_scope(h, env, peer);
  basis_ui_install(make_callbacks(h));
  int32_t ok = basis_ui_dispose((int32_t)instance);
  BasisUiCallbacks empty = {0};
  basis_ui_install(empty);
  leave_scope(guard);
  return (jint)ok;
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeBindWake(
    JNIEnv *env,
    jobject peer,
    jint host_handle,
    jint instance) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  if (h == NULL) {
    return 0;
  }
  int32_t target = (instance > 0) ? (int32_t)instance : 0;
  if (h->bound_wake_instance > 0 && h->bound_wake_instance != target) {
    int32_t prev = h->bound_wake_instance;
    h->bound_wake_instance = 0;
    basis_ui_unregister_wake(prev, h);
  }
  if (target > 0) {
    h->bound_wake_instance = target;
    basis_ui_register_wake(target, android_wake_cb, h);
  }
  return 1;
}

JNIEXPORT void JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeUnbindWake(
    JNIEnv *env,
    jobject peer,
    jint host_handle,
    jint instance) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  if (h == NULL) {
    return;
  }
  int32_t target = (instance > 0) ? (int32_t)instance : h->bound_wake_instance;
  if (target <= 0) {
    return;
  }
  if (h->bound_wake_instance == target) {
    h->bound_wake_instance = 0;
  }
  basis_ui_unregister_wake(target, h);
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeRequestFrame(
    JNIEnv *env,
    jobject peer,
    jint instance) {
  (void)env;
  (void)peer;
  return (jint)basis_ui_request_frame((int32_t)instance);
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeRequestFrameForInstance(
    JNIEnv *env,
    jclass cls,
    jint instance) {
  (void)env;
  (void)cls;
  if (instance <= 0) {
    return 0;
  }
  return (jint)basis_ui_request_frame((int32_t)instance);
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
  ev.event_seq = basis_ui_next_event_seq(&h->next_event_seq);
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
  ev.event_seq = basis_ui_next_event_seq(&h->next_event_seq);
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
  ev.event_seq = basis_ui_next_event_seq(&h->next_event_seq);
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
  ev.event_seq = basis_ui_next_event_seq(&h->next_event_seq);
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
    jdouble safe_right,
    jdouble keyboard_inset,
    jdouble font_scale) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  if (h == NULL) {
    return 0;
  }
  basis_ui_uplink_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.host_gen = h->host_gen;
  ev.event_seq = basis_ui_next_event_seq(&h->next_event_seq);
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
  ev.has_env_ext = 1;
  ev.keyboard_inset = (double)keyboard_inset;
  ev.font_scale = (double)font_scale;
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
  ev.event_seq = basis_ui_next_event_seq(&h->next_event_seq);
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
  ev.event_seq = basis_ui_next_event_seq(&h->next_event_seq);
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
  ev.event_seq = basis_ui_next_event_seq(&h->next_event_seq);
  ev.view_id = (int32_t)view_id;
  ev.kind = BASIS_UI_UPLINK_TEXT_INPUT_FOCUS;
  ev.focused = focused ? 1 : 0;
  return (jint)enqueue_encoded_event((int32_t)instance, &ev);
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeEnqueueTextInputSubmit(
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
  ev.event_seq = basis_ui_next_event_seq(&h->next_event_seq);
  ev.view_id = (int32_t)view_id;
  ev.kind = BASIS_UI_UPLINK_TEXT_INPUT_SUBMIT;
  return (jint)enqueue_encoded_event((int32_t)instance, &ev);
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeEnqueueNavTransaction(
    JNIEnv *env,
    jobject peer,
    jint host_handle,
    jint instance,
    jint view_id,
    jint phase,
    jint transaction_id,
    jdouble progress) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  if (h == NULL) {
    return 0;
  }
  basis_ui_uplink_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.host_gen = h->host_gen;
  ev.event_seq = basis_ui_next_event_seq(&h->next_event_seq);
  ev.view_id = (int32_t)view_id;
  ev.kind = BASIS_UI_UPLINK_NAV_TRANSACTION;
  ev.nav_tx_phase = (basis_ui_nav_tx_phase_t)phase;
  ev.nav_tx_id = (int32_t)transaction_id;
  ev.nav_tx_progress = (double)progress;
  return (jint)enqueue_encoded_event((int32_t)instance, &ev);
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeEnqueueCanvasA11yAction(
    JNIEnv *env,
    jobject peer,
    jint host_handle,
    jint instance,
    jint view_id,
    jint action,
    jint item_id) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  if (h == NULL) {
    return 0;
  }
  basis_ui_uplink_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.host_gen = h->host_gen;
  ev.event_seq = basis_ui_next_event_seq(&h->next_event_seq);
  ev.view_id = (int32_t)view_id;
  ev.kind = BASIS_UI_UPLINK_CANVAS_A11Y_ACTION;
  ev.canvas_a11y_action = (basis_ui_canvas_a11y_action_t)action;
  ev.canvas_a11y_item_id = (int32_t)item_id;
  return (jint)enqueue_encoded_event((int32_t)instance, &ev);
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeEnqueueCanvasBackingLost(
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
  ev.event_seq = basis_ui_next_event_seq(&h->next_event_seq);
  ev.view_id = (int32_t)view_id;
  ev.kind = BASIS_UI_UPLINK_CANVAS_BACKING_LOST;
  return (jint)enqueue_encoded_event((int32_t)instance, &ev);
}

JNIEXPORT jint JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeCanvasPointer(
    JNIEnv *env,
    jobject peer,
    jint host_handle,
    jint instance,
    jint view_id,
    jint pointer_id,
    jint kind,
    jdouble x,
    jdouble y) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  if (h == NULL || instance <= 0) {
    return -1;
  }
  return (jint)basis_ui_canvas_pointer(
      (int32_t)instance,
      h->host_gen,
      (int32_t)view_id,
      (int32_t)pointer_id,
      (int32_t)kind,
      (double)x,
      (double)y);
}

JNIEXPORT jintArray JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeComputeCanvasBackingSize(
    JNIEnv *env,
    jobject peer,
    jdouble logical_width,
    jdouble logical_height,
    jdouble scale) {
  (void)peer;
  int32_t target_w = 0;
  int32_t target_h = 0;
  double target_scale = 1.0;
  if (!basis_ui_canvas_compute_backing_size(
          (double)logical_width,
          (double)logical_height,
          (double)scale,
          &target_w,
          &target_h,
          &target_scale)) {
    return NULL;
  }
  jintArray out = (*env)->NewIntArray(env, 2);
  if (out == NULL || (*env)->ExceptionCheck(env)) {
    if (out != NULL) {
      (*env)->DeleteLocalRef(env, out);
    }
    return NULL;
  }
  jint vals[2] = {(jint)target_w, (jint)target_h};
  (*env)->SetIntArrayRegion(env, out, 0, 2, vals);
  return out;
}

static int pack_locus_rect(double **dbls, size_t *len, size_t *cap, const basis_locus_rect_t *r) {
  double x0 = bridge_clamp_canvas_coord(r->x);
  double y0 = bridge_clamp_canvas_coord(r->y);
  double x1 = bridge_clamp_canvas_coord(r->x + r->width);
  double y1 = bridge_clamp_canvas_coord(r->y + r->height);
  if (x1 < x0) {
    x1 = x0;
  }
  if (y1 < y0) {
    y1 = y0;
  }
  return push_f64(dbls, len, cap, x0) && push_f64(dbls, len, cap, y0) &&
         push_f64(dbls, len, cap, x1 - x0) && push_f64(dbls, len, cap, y1 - y0);
}

static int pack_locus_radii(
    double **dbls, size_t *len, size_t *cap, const basis_locus_radii_t *rad) {
  return push_f64(dbls, len, cap, rad->tl_x) && push_f64(dbls, len, cap, rad->tl_y) &&
         push_f64(dbls, len, cap, rad->tr_x) && push_f64(dbls, len, cap, rad->tr_y) &&
         push_f64(dbls, len, cap, rad->br_x) && push_f64(dbls, len, cap, rad->br_y) &&
         push_f64(dbls, len, cap, rad->bl_x) && push_f64(dbls, len, cap, rad->bl_y);
}

static int pack_locus_color(
    double **dbls, size_t *len, size_t *cap, const basis_locus_color_t *c) {
  return push_f64(dbls, len, cap, c->r) && push_f64(dbls, len, cap, c->g) &&
         push_f64(dbls, len, cap, c->b) && push_f64(dbls, len, cap, c->a);
}

static int pack_locus_path(
    int32_t **ints,
    size_t *ilen,
    size_t *icap,
    double **dbls,
    size_t *dlen,
    size_t *dcap,
    const basis_locus_cmd_t *cmd) {
  if (!push_i32(ints, ilen, icap, cmd->path_cmd_count)) {
    return 0;
  }
  size_t off = 0U;
  basis_locus_path_cmd_t pc;
  int32_t decoded = 0;
  while (basis_locus_path_next_cmd(
             cmd->path_cmds_bytes, cmd->path_cmds_bytes_len, &off, &pc) == 1) {
    decoded += 1;
    if (!push_i32(ints, ilen, icap, pc.tag)) {
      return 0;
    }
    int pts = 0;
    if (pc.tag == 0 || pc.tag == 1) {
      pts = 2;
    } else if (pc.tag == 2) {
      pts = 4;
    } else if (pc.tag == 3) {
      pts = 6;
    }
    for (int i = 0; i < pts; i++) {
      if (!push_f64(dbls, dlen, dcap, bridge_clamp_canvas_coord(pc.pts[i]))) {
        return 0;
      }
    }
  }
  return decoded == cmd->path_cmd_count;
}

JNIEXPORT jboolean JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeDecodeLocusWire(
    JNIEnv *env,
    jobject peer,
    jint host_handle,
    jint view_id,
    jbyteArray wire,
    jint offset,
    jint length,
    jdouble scale,
    jint backing_w,
    jint backing_h) {
  AndroidUiHost *h = find_host(env, peer, (int32_t)host_handle);
  if (h == NULL || wire == NULL || offset < 0 || length <= 0 ||
      !isfinite((double)scale) || (double)scale <= 0.0 ||
      backing_w <= 0 || backing_h <= 0 || backing_w > BASIS_UI_CANVAS_MAX_DIM_PX ||
      backing_h > BASIS_UI_CANVAS_MAX_DIM_PX) {
    return 0;
  }
  jsize total_len = (*env)->GetArrayLength(env, wire);
  if (offset > total_len || length > total_len - offset) {
    return 0;
  }
  uint8_t *buf = (uint8_t *)malloc((size_t)length);
  if (buf == NULL) {
    return 0;
  }
  (*env)->GetByteArrayRegion(env, wire, (jsize)offset, (jsize)length, (jbyte *)buf);
  if ((*env)->ExceptionCheck(env)) {
    free(buf);
    return 0;
  }

  basis_locus_wire_cursor_t cur;
  if (basis_locus_wire_cursor_init(&cur, buf, (size_t)length) != BASIS_LOCUS_OK) {
    free(buf);
    return 0;
  }

  int32_t *damage_px = NULL;
  size_t damage_len = 0U;
  size_t damage_cap = 0U;
  int32_t *cmd_ints = NULL;
  size_t ints_len = 0U;
  size_t ints_cap = 0U;
  double *cmd_dbls = NULL;
  size_t dbls_len = 0U;
  size_t dbls_cap = 0U;
  int ok = 1;

  double sc = (double)scale;
  basis_locus_rect_t dr;
  int32_t drc = 0;
  while ((drc = basis_locus_wire_next_damage(&cur, &dr)) == 1) {
    int32_t rx0 = bridge_sat_floor_i32(dr.x * sc, 0, (int32_t)backing_w);
    int32_t ry0 = bridge_sat_floor_i32(dr.y * sc, 0, (int32_t)backing_h);
    int32_t rx1 = bridge_sat_ceil_i32((dr.x + dr.width) * sc, 0, (int32_t)backing_w);
    int32_t ry1 = bridge_sat_ceil_i32((dr.y + dr.height) * sc, 0, (int32_t)backing_h);
    if (rx0 < rx1 && ry0 < ry1) {
      if (!push_i32(&damage_px, &damage_len, &damage_cap, rx0) ||
          !push_i32(&damage_px, &damage_len, &damage_cap, ry0) ||
          !push_i32(&damage_px, &damage_len, &damage_cap, rx1) ||
          !push_i32(&damage_px, &damage_len, &damage_cap, ry1)) {
        ok = 0;
        break;
      }
    }
  }
  if (drc < 0) {
    ok = 0;
  }

  if (ok && damage_len > 0U && cur.header.command_count > 0) {
    basis_locus_cmd_t cmd;
    int32_t crc = 0;
    while ((crc = basis_locus_wire_next_cmd(&cur, &cmd)) == 1) {
      if (!push_i32(&cmd_ints, &ints_len, &ints_cap, (int32_t)cmd.op)) {
        ok = 0;
        break;
      }
      switch (cmd.op) {
        case BASIS_LOCUS_OP_PUSH_TRANSFORM:
          ok = push_f64(&cmd_dbls, &dbls_len, &dbls_cap, cmd.transform.a) &&
               push_f64(&cmd_dbls, &dbls_len, &dbls_cap, cmd.transform.b) &&
               push_f64(&cmd_dbls, &dbls_len, &dbls_cap, cmd.transform.c) &&
               push_f64(&cmd_dbls, &dbls_len, &dbls_cap, cmd.transform.d) &&
               push_f64(&cmd_dbls, &dbls_len, &dbls_cap, cmd.transform.e) &&
               push_f64(&cmd_dbls, &dbls_len, &dbls_cap, cmd.transform.f);
          break;
        case BASIS_LOCUS_OP_POP_TRANSFORM:
        case BASIS_LOCUS_OP_POP_CLIP:
        case BASIS_LOCUS_OP_POP_OPACITY_LAYER:
        case BASIS_LOCUS_OP_DRAW_BOX_SHADOW:
          break;
        case BASIS_LOCUS_OP_DRAW_IMAGE:
          ok = push_i32(&cmd_ints, &ints_len, &ints_cap, cmd.image_id) &&
               push_i32(&cmd_ints, &ints_len, &ints_cap, cmd.image_fit) &&
               push_i32(&cmd_ints, &ints_len, &ints_cap, cmd.has_source_rect) &&
               pack_locus_rect(&cmd_dbls, &dbls_len, &dbls_cap, &cmd.rect) &&
               pack_locus_radii(&cmd_dbls, &dbls_len, &dbls_cap, &cmd.radii) &&
               pack_locus_rect(&cmd_dbls, &dbls_len, &dbls_cap, &cmd.source_rect);
          break;
        case BASIS_LOCUS_OP_PUSH_CLIP_RECT:
          ok = pack_locus_rect(&cmd_dbls, &dbls_len, &dbls_cap, &cmd.rect);
          break;
        case BASIS_LOCUS_OP_PUSH_CLIP_ROUNDED_RECT:
          ok = pack_locus_rect(&cmd_dbls, &dbls_len, &dbls_cap, &cmd.rect) &&
               pack_locus_radii(&cmd_dbls, &dbls_len, &dbls_cap, &cmd.radii);
          break;
        case BASIS_LOCUS_OP_PUSH_CLIP_PATH:
          ok = push_i32(&cmd_ints, &ints_len, &ints_cap, cmd.path_fill_rule) &&
               pack_locus_path(
                   &cmd_ints, &ints_len, &ints_cap, &cmd_dbls, &dbls_len, &dbls_cap, &cmd);
          break;
        case BASIS_LOCUS_OP_PUSH_OPACITY_LAYER:
          ok = push_f64(&cmd_dbls, &dbls_len, &dbls_cap, cmd.opacity);
          break;
        case BASIS_LOCUS_OP_DRAW_RECT_FILL:
          ok = push_i32(&cmd_ints, &ints_len, &ints_cap, cmd.has_color) &&
               pack_locus_rect(&cmd_dbls, &dbls_len, &dbls_cap, &cmd.rect) &&
               pack_locus_color(&cmd_dbls, &dbls_len, &dbls_cap, &cmd.color);
          break;
        case BASIS_LOCUS_OP_DRAW_RECT_STROKE:
          ok = push_i32(&cmd_ints, &ints_len, &ints_cap, cmd.has_color) &&
               push_i32(&cmd_ints, &ints_len, &ints_cap, cmd.stroke_cap) &&
               push_i32(&cmd_ints, &ints_len, &ints_cap, cmd.stroke_join) &&
               push_i32(&cmd_ints, &ints_len, &ints_cap, cmd.stroke_align) &&
               pack_locus_rect(&cmd_dbls, &dbls_len, &dbls_cap, &cmd.rect) &&
               pack_locus_color(&cmd_dbls, &dbls_len, &dbls_cap, &cmd.color) &&
               push_f64(&cmd_dbls, &dbls_len, &dbls_cap, cmd.stroke_width) &&
               push_f64(&cmd_dbls, &dbls_len, &dbls_cap, cmd.stroke_miter);
          break;
        case BASIS_LOCUS_OP_DRAW_ROUNDED_RECT_FILL:
          ok = push_i32(&cmd_ints, &ints_len, &ints_cap, cmd.has_color) &&
               pack_locus_rect(&cmd_dbls, &dbls_len, &dbls_cap, &cmd.rect) &&
               pack_locus_radii(&cmd_dbls, &dbls_len, &dbls_cap, &cmd.radii) &&
               pack_locus_color(&cmd_dbls, &dbls_len, &dbls_cap, &cmd.color);
          break;
        case BASIS_LOCUS_OP_DRAW_ROUNDED_RECT_STROKE:
          ok = push_i32(&cmd_ints, &ints_len, &ints_cap, cmd.has_color) &&
               push_i32(&cmd_ints, &ints_len, &ints_cap, cmd.stroke_cap) &&
               push_i32(&cmd_ints, &ints_len, &ints_cap, cmd.stroke_join) &&
               push_i32(&cmd_ints, &ints_len, &ints_cap, cmd.stroke_align) &&
               pack_locus_rect(&cmd_dbls, &dbls_len, &dbls_cap, &cmd.rect) &&
               pack_locus_radii(&cmd_dbls, &dbls_len, &dbls_cap, &cmd.radii) &&
               pack_locus_color(&cmd_dbls, &dbls_len, &dbls_cap, &cmd.color) &&
               push_f64(&cmd_dbls, &dbls_len, &dbls_cap, cmd.stroke_width) &&
               push_f64(&cmd_dbls, &dbls_len, &dbls_cap, cmd.stroke_miter);
          break;
        case BASIS_LOCUS_OP_DRAW_PATH_FILL:
          ok = push_i32(&cmd_ints, &ints_len, &ints_cap, cmd.has_color) &&
               push_i32(&cmd_ints, &ints_len, &ints_cap, cmd.path_fill_rule) &&
               pack_locus_color(&cmd_dbls, &dbls_len, &dbls_cap, &cmd.color) &&
               pack_locus_path(
                   &cmd_ints, &ints_len, &ints_cap, &cmd_dbls, &dbls_len, &dbls_cap, &cmd);
          break;
        case BASIS_LOCUS_OP_DRAW_PATH_STROKE:
          ok = push_i32(&cmd_ints, &ints_len, &ints_cap, cmd.has_color) &&
               push_i32(&cmd_ints, &ints_len, &ints_cap, cmd.stroke_cap) &&
               push_i32(&cmd_ints, &ints_len, &ints_cap, cmd.stroke_join) &&
               push_i32(&cmd_ints, &ints_len, &ints_cap, cmd.stroke_align) &&
               pack_locus_color(&cmd_dbls, &dbls_len, &dbls_cap, &cmd.color) &&
               push_f64(&cmd_dbls, &dbls_len, &dbls_cap, cmd.stroke_width) &&
               push_f64(&cmd_dbls, &dbls_len, &dbls_cap, cmd.stroke_miter) &&
               pack_locus_path(
                   &cmd_ints, &ints_len, &ints_cap, &cmd_dbls, &dbls_len, &dbls_cap, &cmd);
          break;
        case BASIS_LOCUS_OP_DRAW_TEXT_RUN:
          ok = push_i32(&cmd_ints, &ints_len, &ints_cap, cmd.shaped_text_id) &&
               pack_locus_rect(&cmd_dbls, &dbls_len, &dbls_cap, &cmd.rect) &&
               pack_locus_color(&cmd_dbls, &dbls_len, &dbls_cap, &cmd.color);
          break;
      }
      if (!ok) {
        break;
      }
    }
    if (crc < 0) {
      ok = 0;
    }
  }
  free(buf);

  if (!ok || damage_len > (size_t)INT32_MAX || ints_len > (size_t)INT32_MAX ||
      dbls_len > (size_t)INT32_MAX) {
    free(damage_px);
    free(cmd_ints);
    free(cmd_dbls);
    return 0;
  }

  jintArray jdamage = (*env)->NewIntArray(env, (jsize)damage_len);
  if (jdamage != NULL) {
    g_live_local_refs += 1;
  }
  jintArray jints = (*env)->NewIntArray(env, (jsize)ints_len);
  if (jints != NULL) {
    g_live_local_refs += 1;
  }
  jdoubleArray jdbls = (*env)->NewDoubleArray(env, (jsize)dbls_len);
  if (jdbls != NULL) {
    g_live_local_refs += 1;
  }
  if (jdamage == NULL || jints == NULL || jdbls == NULL || (*env)->ExceptionCheck(env)) {
    tracked_delete_local_ref(env, jdamage);
    tracked_delete_local_ref(env, jints);
    tracked_delete_local_ref(env, jdbls);
    free(damage_px);
    free(cmd_ints);
    free(cmd_dbls);
    return 0;
  }
  if (damage_len > 0U) {
    (*env)->SetIntArrayRegion(env, jdamage, 0, (jsize)damage_len, (const jint *)damage_px);
  }
  if (ints_len > 0U) {
    (*env)->SetIntArrayRegion(env, jints, 0, (jsize)ints_len, (const jint *)cmd_ints);
  }
  if (dbls_len > 0U) {
    (*env)->SetDoubleArrayRegion(env, jdbls, 0, (jsize)dbls_len, (const jdouble *)cmd_dbls);
  }
  free(damage_px);
  free(cmd_ints);
  free(cmd_dbls);

  if (!(*env)->ExceptionCheck(env)) {
    JniScopeGuard guard = enter_scope(h, env, peer);
    (*env)->CallVoidMethod(
        env, peer, h->mid_on_decoded_locus_frame, (jint)view_id, jdamage, jints, jdbls);
    leave_scope(guard);
  }
  jboolean success = (*env)->ExceptionCheck(env) ? 0 : 1;
  tracked_delete_local_ref(env, jdamage);
  tracked_delete_local_ref(env, jints);
  tracked_delete_local_ref(env, jdbls);
  return success;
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
      h, buf, (int32_t)len, (double)font_size, has_max_width ? 1 : 0, (double)max_width, 400, 0, 0, 0);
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

JNIEXPORT jintArray JNICALL Java_lab_fluxion_basis_ui_UiNative_nativeJniDiagnostics(
    JNIEnv *env,
    jobject peer) {
  (void)peer;
  jintArray out = (*env)->NewIntArray(env, 3);
  if (out == NULL) {
    return NULL;
  }
  jint vals[3] = {
      (jint)g_live_hosts,
      (jint)g_live_weak_global_refs,
      (jint)g_live_local_refs,
  };
  (*env)->SetIntArrayRegion(env, out, 0, 3, vals);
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
  ev.event_seq = basis_ui_next_event_seq(&h->next_event_seq);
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
