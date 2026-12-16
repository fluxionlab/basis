#include "abi.h"

#include <limits.h>
#include <math.h>
#include <stddef.h>

/* Installed for one non-reentrant UI-thread call only. No MoonBit object survives a callback. */
static BasisUiCallbacks ui_host;
static BasisUiMeasureResult ui_last_measure;

void basis_ui_install(BasisUiCallbacks callbacks) {
  ui_host = callbacks;
  ui_last_measure = (BasisUiMeasureResult){0};
}

static int32_t validate_measure(BasisUiMeasureResult value) {
  ui_last_measure = value;
  if (ui_last_measure.id <= 0 ||
      !isfinite(ui_last_measure.width) || ui_last_measure.width < 0.0 ||
      !isfinite(ui_last_measure.height) || ui_last_measure.height <= 0.0 ||
      !isfinite(ui_last_measure.first_baseline) || ui_last_measure.first_baseline < 0.0 ||
      !isfinite(ui_last_measure.last_baseline) || ui_last_measure.last_baseline < 0.0 ||
      ui_last_measure.line_count < 1) {
    if (ui_last_measure.id > 0 && ui_host.release != NULL) {
      ui_host.release(ui_host.context, ui_last_measure.id);
    }
    ui_last_measure = (BasisUiMeasureResult){0};
  }
  return ui_last_measure.id;
}

int32_t basis_ui_shape(
    moonbit_string_t text,
    double font_size,
    int32_t has_max_width,
    double max_width) {
  ui_last_measure = (BasisUiMeasureResult){0};
  if (ui_host.measure == NULL || !isfinite(font_size) || font_size <= 0.0) {
    return 0;
  }
  if (has_max_width != 0 && (!isfinite(max_width) || max_width < 0.0)) {
    return 0;
  }
  int32_t utf16_len = (int32_t)Moonbit_array_length(text);
  if (utf16_len < 0) {
    return 0;
  }
  return validate_measure(
      ui_host.measure(ui_host.context, text, utf16_len, font_size, has_max_width, max_width));
}

double basis_ui_metric(int32_t field) {
  switch (field) {
    case 0:
      return ui_last_measure.width;
    case 1:
      return ui_last_measure.height;
    case 2:
      return ui_last_measure.first_baseline;
    default:
      return ui_last_measure.last_baseline;
  }
}

int32_t basis_ui_line_count(void) {
  return ui_last_measure.line_count > 0 ? ui_last_measure.line_count : 1;
}

void basis_ui_retire(int32_t shaped_text_id) {
  if (ui_host.release != NULL) {
    ui_host.release(ui_host.context, shaped_text_id);
  }
}

int32_t basis_ui_submit(moonbit_bytes_t frame, int32_t length) {
  if (ui_host.submit == NULL || length < 0 ||
      (int32_t)Moonbit_array_length(frame) != length) {
    return 0;
  }
  return ui_host.submit(ui_host.context, frame, length) ? 1 : 0;
}
