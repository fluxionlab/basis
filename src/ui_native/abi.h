#ifndef BASIS_UI_ABI_H
#define BASIS_UI_ABI_H

#include "moonbit.h"
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
  int32_t id;
  double width;
  double height;
  double first_baseline;
  double last_baseline;
  int32_t line_count;
} BasisUiMeasureResult;

/*
 * Installed for synchronous non-reentrant UI-thread calls only.
 * All pointer parameters passed to callbacks are borrowed only for the
 * duration of the synchronous callback invocation and must never be retained
 * across calls or frames.
 */
typedef struct {
  void *context;
  BasisUiMeasureResult (*measure)(
      void *context,
      const uint16_t *utf16,
      int32_t utf16_len,
      double font_size,
      int32_t has_max_width,
      double max_width,
      int32_t font_weight,
      int32_t text_align,
      int32_t max_lines,
      int32_t ellipsis);
  void (*release)(void *context, int32_t shaped_text_id);
  int32_t (*submit)(void *context, const uint8_t *frame, int32_t frame_len);
} BasisUiCallbacks;

/*
 * Thread-safe persistent wake callback invoked OUTSIDE internal mutexes from
 * any thread when `basis_ui_request_frame(instance)` is triggered.
 */
typedef void (*BasisUiWakeFn)(void *context, int32_t instance);

enum {
  BASIS_UI_ROOT_SHOWCASE = 0,
  BASIS_UI_ROOT_LIST_EDITOR_GOLDEN = 1,
  BASIS_UI_ROOT_LIST_EDITOR_SCALE_50K = 2,
  BASIS_UI_ROOT_NAV_CANVAS_GOLDEN = 3,
  BASIS_UI_ROOT_ENDURANCE_COMPOSITE = 4,
  BASIS_UI_ROOT_MEDIA_FORMS = 5,
  BASIS_UI_ROOT_MODAL_SHEET_INTERACTIVE = 6
};

enum {
  BASIS_UI_STAT_LAYOUT_SOLVES = 0,
  BASIS_UI_STAT_TEXT_MEASURES = 1,
  BASIS_UI_STAT_LAYOUT_CACHE_HITS = 2,
  BASIS_UI_STAT_SUBMITTED_FRAMES = 3,
  BASIS_UI_STAT_REJECTED_FRAMES = 4,
  BASIS_UI_STAT_EMITTED_OPS = 5,
  BASIS_UI_STAT_EMITTED_BYTES = 6,
  BASIS_UI_STAT_LAST_FRAME_OPS = 7,
  BASIS_UI_STAT_LAST_FRAME_LAYOUT_SOLVES = 8,
  BASIS_UI_STAT_LAST_FRAME_TEXT_MEASURES = 9,
  BASIS_UI_STAT_STALE_IMAGE_EVENTS_IGNORED = 10,
  BASIS_UI_STAT_RECONNECT_COUNT = 11,
  BASIS_UI_STAT_ACTIVE_VIEWS = 12,
  BASIS_UI_STAT_ACTIVE_CALLBACKS = 13,
  BASIS_UI_STAT_HOST_GEN = 14,
  BASIS_UI_STAT_CONFIRMED_BASE_SEQ = 15,
  BASIS_UI_STAT_IS_CLEAN = 16,
  BASIS_UI_STAT_ACTIVE_SCOPES = 17,
  BASIS_UI_STAT_ACTIVE_LAYOUT_NODES = 18,
  BASIS_UI_STAT_VL_MOUNTED_ROWS = 19,
  BASIS_UI_STAT_VL_PINNED_ROWS = 20,
  BASIS_UI_STAT_VL_DEPARTING_ROWS = 21,
  BASIS_UI_STAT_PEAK_VL_MOUNTED_ROWS = 22,
  BASIS_UI_STAT_PEAK_VL_LAYOUT_NODES = 23,
  BASIS_UI_STAT_STALE_TEXT_WRITES_IGNORED = 24,
  BASIS_UI_STAT_IS_STRICTLY_CLEAN = 25,
  BASIS_UI_STAT_ACTIVE_CANVASES = 26,
  BASIS_UI_STAT_ACTIVE_NAV_OVERLAYS = 27,
  BASIS_UI_STAT_ACTIVE_REGISTERED_IMAGES = 28
};

/* C stub functions called by MoonBit (`src/ui_native/entry.mbt`). */
void basis_ui_install(BasisUiCallbacks callbacks);
/*
 * Persistent thread-safe wake registry (safe across frames and background threads).
 * `basis_ui_register_wake` waits for any in-flight callback on the same instance before
 * replacing the handler. `basis_ui_unregister_wake` verifies `expected_context` ownership
 * when non-NULL and drains all in-flight callbacks on that slot before returning.
 * `basis_ui_request_frame` invokes the registered callback outside the mutex and returns
 * 1 if dispatched, or 0 if unregistered/invalid/disposed.
 */
void basis_ui_register_wake(int32_t instance, BasisUiWakeFn wake, void *context);
void basis_ui_unregister_wake(int32_t instance, void *expected_context);
void basis_ui_unregister_wake_all(int32_t instance);
int32_t basis_ui_request_frame(int32_t instance);
int32_t basis_ui_shape(
    moonbit_string_t text,
    double font_size,
    int32_t has_max_width,
    double max_width,
    int32_t font_weight,
    int32_t text_align,
    int32_t max_lines,
    int32_t ellipsis);
double basis_ui_metric(int32_t field);
int32_t basis_ui_line_count(void);
void basis_ui_retire(int32_t shaped_text_id);
int32_t basis_ui_submit(moonbit_bytes_t frame, int32_t length);

/* Exported MoonBit C-ABI entry points. */
/* Selects built-in root (BASIS_UI_ROOT_*); returns 1 on success, 0 on unknown kind. */
int32_t basis_ui_select_root(int32_t root_kind);
int32_t basis_ui_mount(
    int32_t host_gen,
    double width,
    double height,
    double scale,
    int32_t dark_mode,
    double safe_top,
    double safe_left,
    double safe_bottom,
    double safe_right);
int32_t basis_ui_enqueue_event(
    int32_t instance,
    moonbit_bytes_t event,
    int32_t length);
/*
 * Synchronous canvas pointer arbitration invoked before native touch callback returns.
 * Returns -1 on stale/invalid arguments, or bitmask CONSUMED(1)|CAPTURED(2)|PREVENT_PARENT(4).
 */
int32_t basis_ui_canvas_pointer(
    int32_t instance,
    int32_t host_gen,
    int32_t view_id,
    int32_t pointer_id,
    int32_t kind,
    double x,
    double y);
int32_t basis_ui_flush(int32_t instance);
int32_t basis_ui_reconnect(
    int32_t instance,
    int32_t new_host_gen,
    double width,
    double height,
    double scale,
    int32_t dark_mode,
    double safe_top,
    double safe_left,
    double safe_bottom,
    double safe_right);
int32_t basis_ui_reconnect_ext(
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
    double font_scale);
int32_t basis_ui_dispose(int32_t instance);
int32_t basis_ui_stat(int32_t instance, int32_t field);

#ifdef __cplusplus
}
#endif

#endif /* BASIS_UI_ABI_H */
