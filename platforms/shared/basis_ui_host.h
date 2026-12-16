#ifndef BASIS_UI_HOST_H
#define BASIS_UI_HOST_H

#include "abi.h"
#include "basis_text_pool.h"
#include "basis_ui_wire.h"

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
} basis_ui_text_obj_t;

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
  uint16_t *a11y_label;
  int32_t a11y_label_len;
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
  basis_text_pool_t pool;
  basis_ui_view_t **views;
  size_t view_count;
  size_t view_cap;
  int32_t *root_children;
  size_t root_child_count;
  size_t root_child_cap;
} basis_ui_host_t;

int32_t basis_ui_host_init(basis_ui_host_t *host, int32_t host_gen, int32_t pool_start_id);
void basis_ui_host_destroy_views(basis_ui_host_t *host);
size_t basis_ui_host_deinit(basis_ui_host_t *host);

BasisUiCallbacks basis_ui_host_callbacks(basis_ui_host_t *host);
int32_t basis_ui_host_submit(basis_ui_host_t *host, const uint8_t *frame, int32_t frame_len);

const basis_ui_view_t *basis_ui_host_find_view(const basis_ui_host_t *host, int32_t view_id);
const basis_ui_view_t *basis_ui_host_find_by_a11y_label(
    const basis_ui_host_t *host,
    const char *ascii_or_utf8_label);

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

int32_t basis_ui_host_tick(basis_ui_host_t *host, int32_t instance);

void basis_ui_host_write_step_json(
    FILE *fp,
    const char *step_name,
    const basis_ui_host_t *host,
    int32_t accepted,
    int32_t layout_solves_delta,
    int32_t text_measures_delta,
    int32_t frame_ops,
    int32_t stale_image_events_ignored);

#ifdef __cplusplus
}
#endif

#endif /* BASIS_UI_HOST_H */
