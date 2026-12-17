#if defined(__linux__) && !defined(_POSIX_C_SOURCE)
#define _POSIX_C_SOURCE 200809L
#endif

#include "abi.h"

#include <limits.h>
#include <math.h>
#include <pthread.h>
#include <stddef.h>
#include <stdlib.h>
#include <string.h>

/* Installed for one non-reentrant UI-thread call only. No MoonBit object survives a callback. */
static BasisUiCallbacks ui_host;
static BasisUiMeasureResult ui_last_measure;

typedef struct {
  int32_t instance;
  int32_t active;
  uint64_t generation;
  BasisUiWakeFn wake;
  void *context;
  void *draining_context;
  int32_t in_flight;
} BasisUiWakeSlot;

static pthread_mutex_t wake_mutex = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t wake_cond = PTHREAD_COND_INITIALIZER;
static BasisUiWakeSlot *wake_slots = NULL;
static size_t wake_slot_cap = 0;
static uint64_t wake_next_gen = 0;

static size_t find_wake_slot_locked(int32_t instance) {
  for (size_t i = 0; i < wake_slot_cap; i++) {
    if (wake_slots[i].instance == instance) {
      return i;
    }
  }
  return wake_slot_cap;
}

static size_t alloc_wake_slot_locked(void) {
  for (size_t i = 0; i < wake_slot_cap; i++) {
    if (wake_slots[i].instance == 0 && wake_slots[i].in_flight == 0) {
      return i;
    }
  }
  size_t next_cap = (wake_slot_cap == 0) ? 8U : (wake_slot_cap * 2U);
  BasisUiWakeSlot *next =
      (BasisUiWakeSlot *)realloc(wake_slots, next_cap * sizeof(BasisUiWakeSlot));
  if (next == NULL) {
    return wake_slot_cap;
  }
  memset(next + wake_slot_cap, 0, (next_cap - wake_slot_cap) * sizeof(BasisUiWakeSlot));
  size_t idx = wake_slot_cap;
  wake_slots = next;
  wake_slot_cap = next_cap;
  return idx;
}

void basis_ui_register_wake(int32_t instance, BasisUiWakeFn wake, void *context) {
  if (instance <= 0) {
    return;
  }
  if (wake == NULL) {
    basis_ui_unregister_wake(instance, context);
    return;
  }
  pthread_mutex_lock(&wake_mutex);
  for (;;) {
    size_t idx = find_wake_slot_locked(instance);
    if (idx < wake_slot_cap) {
      if (wake_slots[idx].in_flight > 0) {
        if (wake_slots[idx].active) {
          wake_slots[idx].draining_context = wake_slots[idx].context;
        }
        wake_slots[idx].active = 0;
        wake_slots[idx].wake = NULL;
        wake_slots[idx].context = NULL;
        pthread_cond_wait(&wake_cond, &wake_mutex);
        continue;
      }
      wake_slots[idx].active = 1;
      wake_slots[idx].generation = ++wake_next_gen;
      wake_slots[idx].wake = wake;
      wake_slots[idx].context = context;
      wake_slots[idx].draining_context = NULL;
      break;
    }
    idx = alloc_wake_slot_locked();
    if (idx < wake_slot_cap) {
      wake_slots[idx].instance = instance;
      wake_slots[idx].active = 1;
      wake_slots[idx].generation = ++wake_next_gen;
      wake_slots[idx].wake = wake;
      wake_slots[idx].context = context;
      wake_slots[idx].draining_context = NULL;
      wake_slots[idx].in_flight = 0;
    }
    break;
  }
  pthread_mutex_unlock(&wake_mutex);
}

void basis_ui_unregister_wake(int32_t instance, void *expected_context) {
  if (instance <= 0) {
    return;
  }
  pthread_mutex_lock(&wake_mutex);
  size_t idx = find_wake_slot_locked(instance);
  if (idx < wake_slot_cap) {
    int matches_active =
        (expected_context == NULL) ||
        (wake_slots[idx].active && wake_slots[idx].context == expected_context);
    int matches_draining =
        (expected_context != NULL) &&
        (!wake_slots[idx].active && wake_slots[idx].in_flight > 0 &&
         wake_slots[idx].draining_context == expected_context);
    if (matches_active) {
      uint64_t target_gen = wake_slots[idx].generation;
      if (wake_slots[idx].active) {
        wake_slots[idx].draining_context = wake_slots[idx].context;
      }
      wake_slots[idx].active = 0;
      wake_slots[idx].wake = NULL;
      wake_slots[idx].context = NULL;
      while (wake_slots[idx].generation == target_gen && wake_slots[idx].in_flight > 0) {
        pthread_cond_wait(&wake_cond, &wake_mutex);
      }
      if (wake_slots[idx].generation == target_gen && !wake_slots[idx].active &&
          wake_slots[idx].in_flight == 0) {
        wake_slots[idx].instance = 0;
        wake_slots[idx].draining_context = NULL;
      }
    } else if (matches_draining) {
      uint64_t target_gen = wake_slots[idx].generation;
      while (wake_slots[idx].generation == target_gen && wake_slots[idx].in_flight > 0) {
        pthread_cond_wait(&wake_cond, &wake_mutex);
      }
    }
  }
  pthread_mutex_unlock(&wake_mutex);
}

void basis_ui_unregister_wake_all(int32_t instance) {
  basis_ui_unregister_wake(instance, NULL);
}

int32_t basis_ui_request_frame(int32_t instance) {
  if (instance <= 0) {
    return 0;
  }
  pthread_mutex_lock(&wake_mutex);
  size_t idx = find_wake_slot_locked(instance);
  if (idx >= wake_slot_cap || !wake_slots[idx].active || wake_slots[idx].wake == NULL) {
    pthread_mutex_unlock(&wake_mutex);
    return 0;
  }
  BasisUiWakeFn fn = wake_slots[idx].wake;
  void *ctx = wake_slots[idx].context;
  wake_slots[idx].in_flight += 1;
  pthread_mutex_unlock(&wake_mutex);

  /* Invoke external wake callback strictly outside wake_mutex to avoid deadlocks. */
  fn(ctx, instance);

  pthread_mutex_lock(&wake_mutex);
  wake_slots[idx].in_flight -= 1;
  if (wake_slots[idx].in_flight == 0) {
    wake_slots[idx].draining_context = NULL;
    pthread_cond_broadcast(&wake_cond);
  }
  pthread_mutex_unlock(&wake_mutex);
  return 1;
}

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
    double max_width,
    int32_t font_weight,
    int32_t text_align,
    int32_t max_lines,
    int32_t ellipsis) {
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
  if (font_weight <= 0) {
    font_weight = 400;
  }
  if (text_align < 0 || text_align > 2) {
    text_align = 0;
  }
  if (max_lines < 0) {
    max_lines = 0;
  }
  int32_t ell = ellipsis != 0 ? 1 : 0;
  return validate_measure(ui_host.measure(
      ui_host.context,
      text,
      utf16_len,
      font_size,
      has_max_width,
      max_width,
      font_weight,
      text_align,
      max_lines,
      ell));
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
