#ifndef BASIS_UI_HOST_H
#define BASIS_UI_HOST_H

#include "abi.h"
#include "basis_text_pool.h"
#include "basis_ui_canvas.h"
#include "basis_ui_wire.h"

#include <stdatomic.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct basis_ui_text_obj {
  uint16_t *utf16;
  int32_t utf16_len;
  double font_size;
  int32_t font_weight;
  int32_t text_align;
  int32_t max_lines;
  int32_t ellipsis;
} basis_ui_text_obj_t;

typedef struct basis_ui_registered_image {
  int32_t image_id;
  int32_t width;
  int32_t height;
  uint8_t *rgba8_pixels;
  size_t rgba8_len;
} basis_ui_registered_image_t;

typedef struct basis_ui_canvas_a11y_node {
  int32_t item_id;
  basis_ui_a11y_role_t role;
  int32_t actions_mask;
  double x;
  double y;
  double width;
  double height;
  uint16_t *label;
  int32_t label_len;
  uint16_t *value;
  int32_t value_len;
} basis_ui_canvas_a11y_node_t;

typedef struct basis_ui_view {
  int32_t view_id;
  basis_ui_view_kind_t kind;
  int32_t parent_id;
  int32_t *children;
  size_t child_count;
  size_t child_cap;
  double x;
  double y;
  double width;
  double height;
  uint32_t bg_rgba;
  uint32_t border_rgba;
  double border_width;
  double corner_radius;
  double opacity;
  basis_ui_a11y_role_t a11y_role;
  int32_t pointer_events;
  int32_t clips_to_bounds;
  int32_t blocks_pointer_events;
  int32_t disabled;
  int32_t hidden;
  double hit_slop_top;
  double hit_slop_left;
  double hit_slop_bottom;
  double hit_slop_right;
  double pressed_opacity;
  uint16_t *a11y_label;
  int32_t a11y_label_len;
  uint16_t *test_id;
  int32_t test_id_len;
  int has_shaped_text;
  int32_t shaped_text_id;
  uint32_t text_rgba;
  double font_size;
  uint16_t *text;
  int32_t text_len;
  int32_t image_request_id;
  uint32_t image_tint_rgba;
  uint16_t *image_source;
  int32_t image_source_len;
  int32_t image_loaded_request_id;
  int32_t image_load_state; /* 0=pending/unloaded, 1=loaded, -1=failed */
  int32_t image_decoded_width;
  int32_t image_decoded_height;
  uint8_t *image_decoded_rgba8;
  /* ScrollView state */
  int has_scroll_props;
  int32_t scroll_flags;
  double scroll_content_width;
  double scroll_content_height;
  double scroll_offset_x;
  double scroll_offset_y;
  int32_t scroll_offset_resets;
  /* TextField / MultilineTextField state */
  int has_text_input_props;
  int32_t text_input_version;
  uint16_t *text_input_text;
  int32_t text_input_text_len;
  uint16_t *text_input_placeholder;
  int32_t text_input_placeholder_len;
  int32_t text_input_sel_start;
  int32_t text_input_sel_end;
  int32_t text_input_marked_start;
  int32_t text_input_marked_end;
  int32_t text_input_focused;
  int32_t text_input_multiline;
  int32_t text_input_editable;
  int32_t text_input_secure;
  int32_t text_input_autocorrect;
  basis_ui_autofill_kind_t text_input_autofill;
  basis_ui_keyboard_type_t text_input_keyboard_type;
  basis_ui_return_key_type_t text_input_return_key_type;
  uint32_t text_input_rgba;
  double text_input_font_size;
  int32_t text_input_applied_writes;
  int32_t text_input_ignored_stale_writes;
  /* NavigationStack / BottomSheet overlay state */
  int32_t a11y_isolated;
  int has_nav_overlay_props;
  int32_t nav_active_page_view_id;
  int32_t nav_transaction_id;
  int32_t nav_flags;
  double nav_progress;
  int32_t focus_restore_count;
  /* CanvasView state */
  int has_canvas_frame;
  double canvas_logical_width;
  double canvas_logical_height;
  double canvas_scale;
  int32_t *canvas_held_text_ids;
  size_t canvas_held_text_count;
  basis_ui_canvas_a11y_node_t *canvas_a11y_nodes;
  size_t canvas_a11y_node_count;
  basis_ui_canvas_backing_t *canvas_backing;
  int32_t canvas_frame_count;
  int32_t canvas_redraw_count;
  int32_t canvas_full_redraw_count;
} basis_ui_view_t;

typedef struct basis_ui_host {
  int32_t host_gen;
  int32_t last_seq;
  int32_t next_event_seq;
  int reject_next;
  int32_t accepted_frames;
  int32_t rejected_frames;
  int32_t last_frame_ops;
  int32_t destroyed_text_objs;
  int32_t haptic_count;
  int32_t last_haptic_seq;
  basis_ui_haptic_kind_t last_haptic_kind;
  basis_text_pool_t pool;
  basis_ui_view_t **views;
  size_t view_count;
  size_t view_cap;
  int32_t *root_children;
  size_t root_child_count;
  size_t root_child_cap;
  basis_ui_registered_image_t *registered_images;
  size_t registered_image_count;
  size_t registered_image_cap;
  char *asset_root;
  int32_t image_load_success_count;
  int32_t image_load_fail_count;
  _Atomic int32_t wake_count;
  _Atomic int32_t wake_pending;
  int32_t bound_wake_instance;
} basis_ui_host_t;

int32_t basis_ui_host_init(basis_ui_host_t *host, int32_t host_gen, int32_t pool_start_id);
void basis_ui_host_destroy_views(basis_ui_host_t *host);
size_t basis_ui_host_deinit(basis_ui_host_t *host);
void basis_ui_host_set_asset_root(basis_ui_host_t *host, const char *asset_root);
size_t basis_ui_host_active_registered_image_count(const basis_ui_host_t *host);
int32_t basis_ui_host_resolve_image(
    void *context,
    int32_t image_id,
    basis_ui_rgba8_image_view_t *out_image);
int32_t basis_ui_host_process_pending_images(basis_ui_host_t *host, int32_t instance);

void basis_ui_host_bind_wake(basis_ui_host_t *host, int32_t instance);
void basis_ui_host_unbind_wake(basis_ui_host_t *host, int32_t instance);
int32_t basis_ui_host_drain_wake(basis_ui_host_t *host, int32_t instance);

BasisUiCallbacks basis_ui_host_callbacks(basis_ui_host_t *host);
int32_t basis_ui_host_submit(basis_ui_host_t *host, const uint8_t *frame, int32_t frame_len);

const basis_ui_view_t *basis_ui_host_find_view(const basis_ui_host_t *host, int32_t view_id);
const basis_ui_view_t *basis_ui_host_find_by_a11y_label(
    const basis_ui_host_t *host,
    const char *ascii_or_utf8_label);
const basis_ui_view_t *basis_ui_host_find_by_test_id(
    const basis_ui_host_t *host,
    const char *ascii_or_utf8_test_id);

int32_t basis_ui_host_enqueue_event(
    basis_ui_host_t *host,
    int32_t instance,
    const basis_ui_uplink_event_t *ev);
int32_t basis_ui_host_enqueue_press(basis_ui_host_t *host, int32_t instance, int32_t view_id);
int32_t basis_ui_host_enqueue_pointer(
    basis_ui_host_t *host,
    int32_t instance,
    int32_t view_id,
    basis_ui_uplink_kind_t kind,
    double x,
    double y);
int32_t basis_ui_host_enqueue_image_loaded(
    basis_ui_host_t *host,
    int32_t instance,
    int32_t view_id,
    int32_t request_id,
    double width,
    double height);
int32_t basis_ui_host_enqueue_image_failed(
    basis_ui_host_t *host,
    int32_t instance,
    int32_t view_id,
    int32_t request_id);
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
    double safe_right);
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
    double font_scale);
int32_t basis_ui_host_enqueue_nav_transaction(
    basis_ui_host_t *host,
    int32_t instance,
    int32_t view_id,
    basis_ui_nav_tx_phase_t phase,
    int32_t transaction_id,
    double progress);
int32_t basis_ui_host_enqueue_canvas_a11y_action(
    basis_ui_host_t *host,
    int32_t instance,
    int32_t view_id,
    basis_ui_canvas_a11y_action_t action,
    int32_t item_id);
int32_t basis_ui_host_enqueue_canvas_backing_lost(
    basis_ui_host_t *host,
    int32_t instance,
    int32_t view_id);
int32_t basis_ui_host_canvas_pointer(
    basis_ui_host_t *host,
    int32_t instance,
    int32_t view_id,
    int32_t pointer_id,
    int32_t kind,
    double x,
    double y);
int32_t basis_ui_host_enqueue_scroll(
    basis_ui_host_t *host,
    int32_t instance,
    int32_t view_id,
    double offset_x,
    double offset_y,
    double viewport_w,
    double viewport_h,
    int32_t dragging,
    int32_t decelerating);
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
    int32_t focused);
int32_t basis_ui_host_enqueue_text_input_snapshot_utf8(
    basis_ui_host_t *host,
    int32_t instance,
    int32_t view_id,
    const char *text_utf8,
    int32_t sel_start,
    int32_t sel_end,
    int32_t marked_start,
    int32_t marked_end,
    int32_t focused);
int32_t basis_ui_host_enqueue_text_input_focus(
    basis_ui_host_t *host,
    int32_t instance,
    int32_t view_id,
    int32_t focused);
int32_t basis_ui_host_enqueue_text_input_submit(
    basis_ui_host_t *host,
    int32_t instance,
    int32_t view_id);

int32_t basis_ui_host_tick(basis_ui_host_t *host, int32_t instance);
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
    double font_scale);

void basis_ui_host_write_step_json(
    FILE *fp,
    const char *step_name,
    const basis_ui_host_t *host,
    int32_t accepted,
    int32_t layout_solves_delta,
    int32_t text_measures_delta,
    int32_t frame_ops,
    int32_t stale_image_events_ignored);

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
    size_t pointer_arb_count);

#ifdef __cplusplus
}
#endif

#endif /* BASIS_UI_HOST_H */
