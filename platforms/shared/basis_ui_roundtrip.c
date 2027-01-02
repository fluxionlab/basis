#if defined(__APPLE__)
#ifndef _DARWIN_C_SOURCE
#define _DARWIN_C_SOURCE 1
#endif
#elif defined(__linux__)
#ifndef _POSIX_C_SOURCE
#define _POSIX_C_SOURCE 200809L
#endif
#endif

#include "abi.h"
#include "basis_text_pool.h"
#include "basis_ui_canvas.h"
#include "basis_ui_host.h"
#include "basis_ui_wire.h"

#include <assert.h>
#include <inttypes.h>
#include <math.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#if defined(__APPLE__)
#include <mach/mach.h>
#include <sys/resource.h>
#include <unistd.h>
#elif defined(__linux__)
#include <sys/resource.h>
#include <unistd.h>
#endif

#if defined(__SANITIZE_ADDRESS__)
#define BASIS_UNDER_ASAN 1
#elif defined(__has_feature)
#if __has_feature(address_sanitizer)
#define BASIS_UNDER_ASAN 1
#else
#define BASIS_UNDER_ASAN 0
#endif
#else
#define BASIS_UNDER_ASAN 0
#endif

static uint64_t sample_process_rss_bytes(void) {
#if defined(__APPLE__)
  struct mach_task_basic_info info;
  mach_msg_type_number_t count = MACH_TASK_BASIC_INFO_COUNT;
  if (task_info(
          mach_task_self(),
          MACH_TASK_BASIC_INFO,
          (task_info_t)&info,
          &count) == KERN_SUCCESS) {
    return (uint64_t)info.resident_size;
  }
  return 0ULL;
#elif defined(__linux__)
  FILE *fp = fopen("/proc/self/statm", "r");
  if (fp == NULL) {
    return 0ULL;
  }
  unsigned long total_pages = 0UL;
  unsigned long resident_pages = 0UL;
  int matched = fscanf(fp, "%lu %lu", &total_pages, &resident_pages);
  fclose(fp);
  (void)total_pages;
  if (matched != 2) {
    return 0ULL;
  }
  long page_size = sysconf(_SC_PAGESIZE);
  if (page_size <= 0L) {
    return 0ULL;
  }
  return (uint64_t)resident_pages * (uint64_t)page_size;
#else
  return 0ULL;
#endif
}

static uint64_t sample_process_peak_rss_bytes(void) {
#if defined(__APPLE__) || defined(__linux__)
  struct rusage ru;
  if (getrusage(RUSAGE_SELF, &ru) == 0 && ru.ru_maxrss > 0) {
#if defined(__APPLE__)
    return (uint64_t)ru.ru_maxrss;
#else
    return (uint64_t)ru.ru_maxrss * 1024ULL;
#endif
  }
#endif
  return 0ULL;
}

static void put_u16_le(uint8_t *p, uint16_t v) {
  p[0] = (uint8_t)(v & 0xffU);
  p[1] = (uint8_t)((v >> 8) & 0xffU);
}

static void put_u32_le(uint8_t *p, uint32_t v) {
  p[0] = (uint8_t)(v & 0xffU);
  p[1] = (uint8_t)((v >> 8) & 0xffU);
  p[2] = (uint8_t)((v >> 16) & 0xffU);
  p[3] = (uint8_t)((v >> 24) & 0xffU);
}

static void put_i32_le(uint8_t *p, int32_t v) {
  uint32_t u;
  memcpy(&u, &v, sizeof(u));
  put_u32_le(p, u);
}

static void put_f64_le(uint8_t *p, double v) {
  uint64_t bits;
  memcpy(&bits, &v, sizeof(bits));
  put_u32_le(p, (uint32_t)(bits & 0xffffffffULL));
  put_u32_le(p + 4, (uint32_t)(bits >> 32));
}

typedef struct destroy_tracker {
  int32_t count;
  int32_t last_id;
} destroy_tracker_t;

static void track_destroy(void *ctx, int32_t id, void *native_obj) {
  (void)native_obj;
  destroy_tracker_t *tr = (destroy_tracker_t *)ctx;
  tr->count += 1;
  tr->last_id = id;
}

static int dummy_objs[16];

static void test_pool_wraparound_and_skip_live(void) {
  destroy_tracker_t tr = {0, 0};
  basis_text_pool_t pool;
  assert(basis_text_pool_init(&pool, BASIS_SHAPED_TEXT_ID_MAX - 1, track_destroy, &tr) ==
         BASIS_TEXT_POOL_OK);

  int32_t id1 = basis_text_pool_alloc(&pool, &dummy_objs[1]);
  int32_t id2 = basis_text_pool_alloc(&pool, &dummy_objs[2]);
  int32_t id3 = basis_text_pool_alloc(&pool, &dummy_objs[3]);
  assert(id1 == BASIS_SHAPED_TEXT_ID_MAX - 1);
  assert(id2 == BASIS_SHAPED_TEXT_ID_MAX);
  assert(id3 == 1);
  assert(pool.active_count == 3);

  /* Force wraparound again while id3 == 1 is still live; must skip 1 and yield 2. */
  pool.next_id = BASIS_SHAPED_TEXT_ID_MAX;
  int32_t id4 = basis_text_pool_alloc(&pool, &dummy_objs[4]);
  assert(id4 == 2);
  assert(basis_text_pool_get(&pool, 1) == &dummy_objs[3]);
  assert(basis_text_pool_get(&pool, 2) == &dummy_objs[4]);

  assert(basis_text_pool_release_layout(&pool, id1) == BASIS_TEXT_POOL_OK);
  assert(basis_text_pool_release_layout(&pool, id2) == BASIS_TEXT_POOL_OK);
  assert(basis_text_pool_release_layout(&pool, id3) == BASIS_TEXT_POOL_OK);
  assert(basis_text_pool_release_layout(&pool, id4) == BASIS_TEXT_POOL_OK);
  assert(tr.count == 4);
  assert(basis_text_pool_is_clean(&pool));
  assert(basis_text_pool_deinit(&pool) == 0);
}

static void test_pool_multi_view_staggered_delete(void) {
  destroy_tracker_t tr = {0, 0};
  basis_text_pool_t pool;
  assert(basis_text_pool_init(&pool, 10, track_destroy, &tr) == BASIS_TEXT_POOL_OK);

  int32_t id = basis_text_pool_alloc(&pool, &dummy_objs[10]);
  assert(id == 10);
  assert(basis_text_pool_view_acquire(&pool, id) == BASIS_TEXT_POOL_OK);
  assert(basis_text_pool_view_acquire(&pool, id) == BASIS_TEXT_POOL_OK);
  assert(basis_text_pool_view_acquire(&pool, id) == BASIS_TEXT_POOL_OK);

  basis_text_holder_counts_t h;
  assert(basis_text_pool_get_holders(&pool, id, &h) == 1);
  assert(h.layout_held == 1 && h.view_or_scene_held == 3 &&
         h.candidate_held == 0 && h.draw_in_flight == 0);

  /* Layout retires first; 3 views still hold id. */
  assert(basis_text_pool_release_layout(&pool, id) == BASIS_TEXT_POOL_OK);
  assert(tr.count == 0 && basis_text_pool_is_live(&pool, id));

  /* Frame N: view 1 deleted. */
  assert(basis_text_pool_view_retire(&pool, id) == BASIS_TEXT_POOL_OK);
  assert(tr.count == 0 && basis_text_pool_is_live(&pool, id));

  /* Frame N+1: view 2 deleted. */
  assert(basis_text_pool_view_retire(&pool, id) == BASIS_TEXT_POOL_OK);
  assert(tr.count == 0 && basis_text_pool_is_live(&pool, id));

  /* Frame N+2: final view 3 deleted -> physical release now! */
  assert(basis_text_pool_view_retire(&pool, id) == BASIS_TEXT_POOL_OK);
  assert(tr.count == 1 && tr.last_id == id && !basis_text_pool_is_live(&pool, id));
  assert(basis_text_pool_is_clean(&pool));
  assert(basis_text_pool_deinit(&pool) == 0);
}

static void test_pool_same_frame_a_b_a_and_draw_flight(void) {
  destroy_tracker_t tr = {0, 0};
  basis_text_pool_t pool;
  assert(basis_text_pool_init(&pool, 100, track_destroy, &tr) == BASIS_TEXT_POOL_OK);

  int32_t a = basis_text_pool_alloc(&pool, &dummy_objs[11]);
  assert(basis_text_pool_view_acquire(&pool, a) == BASIS_TEXT_POOL_OK);
  assert(basis_text_pool_release_layout(&pool, a) == BASIS_TEXT_POOL_OK);
  assert(tr.count == 0);

  int32_t b = basis_text_pool_alloc(&pool, &dummy_objs[12]);
  /* Candidate frame stages B then A, applies acquire-before-retire for A -> B -> A. */
  assert(basis_text_pool_stage_candidate(&pool, b) == BASIS_TEXT_POOL_OK);
  assert(basis_text_pool_stage_candidate(&pool, a) == BASIS_TEXT_POOL_OK);
  assert(basis_text_pool_view_acquire(&pool, b) == BASIS_TEXT_POOL_OK);
  assert(basis_text_pool_view_acquire(&pool, a) == BASIS_TEXT_POOL_OK);
  assert(basis_text_pool_view_retire(&pool, a) == BASIS_TEXT_POOL_OK);
  assert(basis_text_pool_view_retire(&pool, b) == BASIS_TEXT_POOL_OK);
  assert(basis_text_pool_end_candidate(&pool, b) == BASIS_TEXT_POOL_OK);
  assert(basis_text_pool_end_candidate(&pool, a) == BASIS_TEXT_POOL_OK);

  /* A must remain alive with zero premature release! */
  assert(basis_text_pool_is_live(&pool, a));
  assert(tr.count == 0);
  assert(pool.premature_release_count == 0);

  /* Release B's layout hold -> B frees immediately. */
  assert(basis_text_pool_release_layout(&pool, b) == BASIS_TEXT_POOL_OK);
  assert(tr.count == 1 && tr.last_id == b && !basis_text_pool_is_live(&pool, b));

  /* Reject candidate frame referencing A: cancel_candidate preserves view_or_scene_held. */
  assert(basis_text_pool_stage_candidate(&pool, a) == BASIS_TEXT_POOL_OK);
  assert(basis_text_pool_cancel_candidate(&pool, a) == BASIS_TEXT_POOL_OK);
  basis_text_holder_counts_t h;
  assert(basis_text_pool_get_holders(&pool, a, &h) == 1);
  assert(h.view_or_scene_held == 1 && h.candidate_held == 0);

  /* In-flight async draw ticket delays physical free even after view retires. */
  int32_t drawn[1] = {a};
  basis_draw_flight_ticket_t ticket;
  assert(basis_text_pool_acquire_draw_ticket(&pool, drawn, 1, &ticket) == BASIS_TEXT_POOL_OK);
  assert(basis_text_pool_view_retire(&pool, a) == BASIS_TEXT_POOL_OK);
  assert(basis_text_pool_is_live(&pool, a));
  assert(tr.count == 1);

  assert(basis_text_pool_finish_draw_ticket(&pool, &ticket) == BASIS_TEXT_POOL_OK);
  assert(!basis_text_pool_is_live(&pool, a));
  assert(tr.count == 2 && tr.last_id == a);
  assert(basis_text_pool_is_clean(&pool));
  assert(basis_text_pool_deinit(&pool) == 0);
}

static void test_pool_negative_violations(void) {
  destroy_tracker_t tr = {0, 0};
  basis_text_pool_t pool;
  assert(basis_text_pool_init(&pool, 1, track_destroy, &tr) == BASIS_TEXT_POOL_OK);

  int32_t id = basis_text_pool_alloc(&pool, &dummy_objs[0]);
  /* Invalid IDs & cross-pool unknown ID. */
  assert(basis_text_pool_release_layout(&pool, 0) == BASIS_TEXT_POOL_ERR_VIOLATION);
  assert(basis_text_pool_release_layout(&pool, -5) == BASIS_TEXT_POOL_ERR_VIOLATION);
  assert(basis_text_pool_view_acquire(&pool, 9999) == BASIS_TEXT_POOL_ERR_VIOLATION);
  assert(basis_text_pool_view_retire(&pool, id) == BASIS_TEXT_POOL_ERR_VIOLATION);
  assert(basis_text_pool_end_candidate(&pool, id) == BASIS_TEXT_POOL_ERR_VIOLATION);
  assert(basis_text_pool_end_draw_flight(&pool, id) == BASIS_TEXT_POOL_ERR_VIOLATION);

  /* Free id, then attempt double-release and premature re-acquire. */
  assert(basis_text_pool_release_layout(&pool, id) == BASIS_TEXT_POOL_OK);
  assert(tr.count == 1);
  assert(basis_text_pool_release_layout(&pool, id) == BASIS_TEXT_POOL_ERR_VIOLATION);
  assert(basis_text_pool_view_acquire(&pool, id) == BASIS_TEXT_POOL_ERR_PREMATURE_RELEASE);
  assert(basis_text_pool_stage_candidate(&pool, id) == BASIS_TEXT_POOL_ERR_PREMATURE_RELEASE);
  assert(basis_text_pool_begin_draw_flight(&pool, id) == BASIS_TEXT_POOL_ERR_PREMATURE_RELEASE);
  assert(pool.violation_count == 10);
  assert(pool.premature_release_count == 3);
  assert(!basis_text_pool_is_clean(&pool));
  assert(basis_text_pool_deinit(&pool) == 0);
}

static void init_downlink_header(
    uint8_t *buf,
    uint32_t total_bytes,
    int32_t host_gen,
    int32_t frame_seq,
    int32_t base_seq,
    int32_t op_count,
    int32_t flags) {
  put_u32_le(buf + 0, BASIS_UI_DOWNLINK_MAGIC);
  put_i32_le(buf + 4, BASIS_UI_PROTOCOL_VERSION);
  put_u32_le(buf + 8, total_bytes);
  put_i32_le(buf + 12, host_gen);
  put_i32_le(buf + 16, frame_seq);
  put_i32_le(buf + 20, base_seq);
  put_i32_le(buf + 24, op_count);
  put_i32_le(buf + 28, flags);
}

static void test_wire_codec_positive_and_negative(void) {
  /* 1. Uplink roundtrip for all 10 kinds (including variable-length TextInputSnapshot). */
  basis_ui_uplink_event_t samples[10];
  memset(samples, 0, sizeof(samples));
  samples[0].host_gen = 1; samples[0].event_seq = 1; samples[0].view_id = 12;
  samples[0].kind = BASIS_UI_UPLINK_PRESS;
  samples[1].host_gen = 1; samples[1].event_seq = 2; samples[1].view_id = 12;
  samples[1].kind = BASIS_UI_UPLINK_POINTER_DOWN; samples[1].x = 10.5; samples[1].y = -2.25;
  samples[2].host_gen = 1; samples[2].event_seq = 3; samples[2].view_id = 12;
  samples[2].kind = BASIS_UI_UPLINK_POINTER_UP; samples[2].x = 12.0; samples[2].y = 4.0;
  samples[3].host_gen = 1; samples[3].event_seq = 4; samples[3].view_id = 12;
  samples[3].kind = BASIS_UI_UPLINK_POINTER_CANCEL; samples[3].x = 0.0; samples[3].y = 0.0;
  samples[4].host_gen = 1; samples[4].event_seq = 5; samples[4].view_id = 4;
  samples[4].kind = BASIS_UI_UPLINK_IMAGE_LOADED; samples[4].request_id = 1;
  samples[4].width = 48.0; samples[4].height = 48.0;
  samples[5].host_gen = 1; samples[5].event_seq = 6; samples[5].view_id = 4;
  samples[5].kind = BASIS_UI_UPLINK_IMAGE_FAILED; samples[5].request_id = 2;
  samples[6].host_gen = 1; samples[6].event_seq = 7; samples[6].view_id = 0;
  samples[6].kind = BASIS_UI_UPLINK_ENVIRONMENT_CHANGED; samples[6].dark_mode = 1;
  samples[6].width = 390.0; samples[6].height = 844.0; samples[6].scale = 2.0;
  samples[6].safe_top = 47.0; samples[6].safe_left = 0.0;
  samples[6].safe_bottom = 34.0; samples[6].safe_right = 0.0;
  samples[7].host_gen = 1; samples[7].event_seq = 8; samples[7].view_id = 8;
  samples[7].kind = BASIS_UI_UPLINK_SCROLL_CHANGED;
  samples[7].scroll_flags = BASIS_UI_SCROLL_EVENT_FLAG_DRAGGING;
  samples[7].offset_x = 0.0; samples[7].offset_y = 4000.5;
  samples[7].viewport_w = 366.0; samples[7].viewport_h = 494.5;
  /* UTF-16: "你"(0x4f60) "好"(0x597d) "🚀"(0xd83d, 0xde80) */
  uint16_t snap_u16[4] = {0x4f60U, 0x597dU, 0xd83dU, 0xde80U};
  samples[8].host_gen = 1; samples[8].event_seq = 9; samples[8].view_id = 17;
  samples[8].kind = BASIS_UI_UPLINK_TEXT_INPUT_SNAPSHOT;
  samples[8].input_version = 3;
  samples[8].sel_start = 4; samples[8].sel_end = 4;
  samples[8].marked_start = 2; samples[8].marked_end = 4;
  samples[8].input_flags = BASIS_UI_TEXT_INPUT_EVENT_FLAG_FOCUSED;
  samples[8].focused = 1;
  samples[8].text_utf16 = snap_u16;
  samples[8].text_utf16_units = 4;
  samples[9].host_gen = 1; samples[9].event_seq = 10; samples[9].view_id = 17;
  samples[9].kind = BASIS_UI_UPLINK_TEXT_INPUT_FOCUS;
  samples[9].focused = 1;

  for (size_t i = 0; i < 10; i++) {
    uint8_t buf[128];
    size_t need_len = 0;
    assert(basis_ui_wire_event_encoded_size(&samples[i], &need_len) == BASIS_UI_WIRE_OK);
    size_t out_len = 0;
    assert(basis_ui_wire_encode_event(&samples[i], buf, sizeof(buf), &out_len) ==
           BASIS_UI_WIRE_OK);
    assert(out_len == need_len && (out_len & 7U) == 0U);
    basis_ui_uplink_event_t dec;
    assert(basis_ui_wire_decode_event(buf, out_len, &dec) == BASIS_UI_WIRE_OK);
    assert(dec.kind == samples[i].kind && dec.host_gen == samples[i].host_gen &&
           dec.event_seq == samples[i].event_seq && dec.view_id == samples[i].view_id);
    if (dec.kind == BASIS_UI_UPLINK_TEXT_INPUT_SNAPSHOT) {
      assert(dec.input_version == 3 && dec.sel_start == 4 && dec.sel_end == 4 &&
             dec.marked_start == 2 && dec.marked_end == 4 && dec.focused == 1 &&
             dec.text_utf16_units == 4);
      /* Re-encode from decoded borrowed UTF-16LE slice must match byte-for-byte. */
      uint8_t buf2[128];
      size_t out_len2 = 0;
      assert(basis_ui_wire_encode_event(&dec, buf2, sizeof(buf2), &out_len2) ==
             BASIS_UI_WIRE_OK);
      assert(out_len2 == out_len && memcmp(buf, buf2, out_len) == 0);
    }
  }

  /* Variable-length TextInputSnapshot > 256 bytes (200 UTF-16 units = 464 bytes). */
  uint16_t long_u16[200];
  for (int i = 0; i < 200; i++) {
    long_u16[i] = (uint16_t)('A' + (i % 26));
  }
  basis_ui_uplink_event_t long_ev = samples[8];
  long_ev.text_utf16 = long_u16;
  long_ev.text_utf16_units = 200;
  long_ev.sel_start = 100;
  long_ev.sel_end = 200;
  long_ev.marked_start = -1;
  long_ev.marked_end = -1;
  uint8_t long_buf[512];
  size_t long_len = 0;
  assert(basis_ui_wire_encode_event(&long_ev, long_buf, 128, &long_len) ==
         BASIS_UI_WIRE_ERR_BUFFER_TOO_SMALL);
  assert(basis_ui_wire_encode_event(&long_ev, long_buf, sizeof(long_buf), &long_len) ==
         BASIS_UI_WIRE_OK);
  assert(long_len == 464U);
  basis_ui_uplink_event_t long_dec;
  assert(basis_ui_wire_decode_event(long_buf, long_len, &long_dec) == BASIS_UI_WIRE_OK);
  assert(long_dec.text_utf16_units == 200 && long_dec.sel_start == 100 && long_dec.sel_end == 200);

  /* Uplink negative checks (existing + Q-02 ScrollChanged / TextInputSnapshot / TextInputFocus). */
  uint8_t ev_buf[128];
  size_t ev_len = 0;
  assert(basis_ui_wire_encode_event(&samples[0], ev_buf, sizeof(ev_buf), &ev_len) ==
         BASIS_UI_WIRE_OK);
  basis_ui_uplink_event_t dummy_ev;
  assert(basis_ui_wire_decode_event(ev_buf, 24, &dummy_ev) == BASIS_UI_WIRE_ERR_TOO_SHORT);
  ev_buf[0] ^= 0xffU;
  assert(basis_ui_wire_decode_event(ev_buf, ev_len, &dummy_ev) == BASIS_UI_WIRE_ERR_BAD_MAGIC);
  ev_buf[0] ^= 0xffU;
  put_i32_le(ev_buf + 4, 2);
  assert(basis_ui_wire_decode_event(ev_buf, ev_len, &dummy_ev) ==
         BASIS_UI_WIRE_ERR_UNSUPPORTED_VERSION);
  put_i32_le(ev_buf + 4, 1);
  put_i32_le(ev_buf + 24, 99);
  assert(basis_ui_wire_decode_event(ev_buf, ev_len, &dummy_ev) ==
         BASIS_UI_WIRE_ERR_UNKNOWN_OPCODE);
  put_i32_le(ev_buf + 24, 1);
  put_i32_le(ev_buf + 28, 1); /* Press aux != 0 */
  assert(basis_ui_wire_decode_event(ev_buf, ev_len, &dummy_ev) ==
         BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);

  /* NaN on PointerDown rejected. */
  assert(basis_ui_wire_encode_event(&samples[1], ev_buf, sizeof(ev_buf), &ev_len) ==
         BASIS_UI_WIRE_OK);
  put_f64_le(ev_buf + 32, NAN);
  assert(basis_ui_wire_decode_event(ev_buf, ev_len, &dummy_ev) ==
         BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);

  /* ScrollChanged negative checks: unknown flag, negative/NaN geometry, wrong length. */
  assert(basis_ui_wire_encode_event(&samples[7], ev_buf, sizeof(ev_buf), &ev_len) ==
         BASIS_UI_WIRE_OK);
  put_i32_le(ev_buf + 28, 4); /* undefined bit 2 */
  assert(basis_ui_wire_decode_event(ev_buf, ev_len, &dummy_ev) ==
         BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED);
  put_i32_le(ev_buf + 28, 0);
  put_f64_le(ev_buf + 40, -0.5); /* negative offset_y */
  assert(basis_ui_wire_decode_event(ev_buf, ev_len, &dummy_ev) ==
         BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);
  put_f64_le(ev_buf + 40, NAN);
  assert(basis_ui_wire_decode_event(ev_buf, ev_len, &dummy_ev) ==
         BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);
  put_f64_le(ev_buf + 40, 0.0);
  put_f64_le(ev_buf + 56, INFINITY);
  assert(basis_ui_wire_decode_event(ev_buf, ev_len, &dummy_ev) ==
         BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);
  /* ScrollChanged wrong length rejected. */
  assert(basis_ui_wire_decode_event(ev_buf, 56, &dummy_ev) ==
         BASIS_UI_WIRE_ERR_LENGTH_MISMATCH);
  /* ScrollChanged encode-side rejects negative offset & unknown flag. */
  basis_ui_uplink_event_t bad_scroll = samples[7];
  bad_scroll.offset_y = -1.0;
  assert(basis_ui_wire_encode_event(&bad_scroll, ev_buf, sizeof(ev_buf), &ev_len) ==
         BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);
  bad_scroll.offset_y = 0.0;
  bad_scroll.scroll_flags = 4;
  assert(basis_ui_wire_encode_event(&bad_scroll, ev_buf, sizeof(ev_buf), &ev_len) ==
         BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED);

  /* TextInputSnapshot negative checks: truncated, version<=0, flags, reserved, selection/marked, UTF-16, pad, overflow. */
  assert(basis_ui_wire_encode_event(&samples[8], ev_buf, sizeof(ev_buf), &ev_len) ==
         BASIS_UI_WIRE_OK);
  assert(ev_len == 72U);
  /* Truncated TextInputSnapshot (< 64) rejected. */
  put_u32_le(ev_buf + 8, 56U);
  assert(basis_ui_wire_decode_event(ev_buf, 56U, &dummy_ev) ==
         BASIS_UI_WIRE_ERR_RECORD_TRUNCATED);
  put_u32_le(ev_buf + 8, 72U);
  /* Non-zero tail pad on odd-unit TextInputSnapshot rejected. */
  uint16_t one_u16[1] = {0x0041U};
  basis_ui_uplink_event_t one_snap = samples[8];
  one_snap.text_utf16 = one_u16;
  one_snap.text_utf16_units = 1;
  one_snap.sel_start = 1; one_snap.sel_end = 1;
  one_snap.marked_start = -1; one_snap.marked_end = -1;
  assert(basis_ui_wire_encode_event(&one_snap, ev_buf, sizeof(ev_buf), &ev_len) ==
         BASIS_UI_WIRE_OK);
  assert(ev_len == 72U);
  ev_buf[71] = 0x55U;
  assert(basis_ui_wire_decode_event(ev_buf, ev_len, &dummy_ev) ==
         BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED);
  assert(basis_ui_wire_encode_event(&samples[8], ev_buf, sizeof(ev_buf), &ev_len) ==
         BASIS_UI_WIRE_OK);
  put_i32_le(ev_buf + 28, 1); /* aux != 0 */
  assert(basis_ui_wire_decode_event(ev_buf, ev_len, &dummy_ev) ==
         BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED);
  put_i32_le(ev_buf + 28, 0);
  put_i32_le(ev_buf + 32, 0); /* version <= 0 */
  assert(basis_ui_wire_decode_event(ev_buf, ev_len, &dummy_ev) ==
         BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);
  put_i32_le(ev_buf + 32, 1);
  put_i32_le(ev_buf + 36, 5); /* sel_start > units */
  assert(basis_ui_wire_decode_event(ev_buf, ev_len, &dummy_ev) ==
         BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);
  put_i32_le(ev_buf + 36, 4);
  put_i32_le(ev_buf + 44, -1); /* mismatched marked=(-1, 4) */
  assert(basis_ui_wire_decode_event(ev_buf, ev_len, &dummy_ev) ==
         BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);
  put_i32_le(ev_buf + 44, 2);
  put_i32_le(ev_buf + 52, 2); /* undefined input_flags bit1 */
  assert(basis_ui_wire_decode_event(ev_buf, ev_len, &dummy_ev) ==
         BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED);
  put_i32_le(ev_buf + 52, 1);
  put_i32_le(ev_buf + 60, 1); /* reserved != 0 */
  assert(basis_ui_wire_decode_event(ev_buf, ev_len, &dummy_ev) ==
         BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED);
  put_i32_le(ev_buf + 60, 0);
  put_i32_le(ev_buf + 56, 0x40000001); /* overflow text_units */
  assert(basis_ui_wire_decode_event(ev_buf, ev_len, &dummy_ev) ==
         BASIS_UI_WIRE_ERR_RECORD_TRUNCATED);
  put_i32_le(ev_buf + 56, 4);
  put_u16_le(ev_buf + 68, 0xd800U); /* lone high surrogate before non-low */
  put_u16_le(ev_buf + 70, 0x0041U);
  assert(basis_ui_wire_decode_event(ev_buf, ev_len, &dummy_ev) ==
         BASIS_UI_WIRE_ERR_INVALID_UTF16);
  /* Encode-side rejects lone surrogate in TextInputSnapshot. */
  uint16_t bad_u16[1] = {0xdc00U};
  basis_ui_uplink_event_t bad_snap = samples[8];
  bad_snap.text_utf16 = bad_u16;
  bad_snap.text_utf16_units = 1;
  bad_snap.sel_start = 0; bad_snap.sel_end = 1;
  bad_snap.marked_start = -1; bad_snap.marked_end = -1;
  assert(basis_ui_wire_encode_event(&bad_snap, ev_buf, sizeof(ev_buf), &ev_len) ==
         BASIS_UI_WIRE_ERR_INVALID_UTF16);

  /* TextInputFocus negative checks. */
  assert(basis_ui_wire_encode_event(&samples[9], ev_buf, sizeof(ev_buf), &ev_len) ==
         BASIS_UI_WIRE_OK);
  assert(ev_len == 40U);
  put_i32_le(ev_buf + 32, 2); /* focused must be 0 or 1 */
  assert(basis_ui_wire_decode_event(ev_buf, ev_len, &dummy_ev) ==
         BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);
  put_i32_le(ev_buf + 32, 1);
  put_i32_le(ev_buf + 36, 7); /* reserved != 0 */
  assert(basis_ui_wire_decode_event(ev_buf, ev_len, &dummy_ev) ==
         BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED);

  /* 2. Downlink negative checks: header, alignment, DEF-01 overflow, reserved, UTF-16, phase, Q-02 ops. */
  uint8_t f[192];
  memset(f, 0, sizeof(f));
  init_downlink_header(f, 48, 1, 1, 0, 1, 0);
  put_u16_le(f + 32, BASIS_UI_OP_CREATE_VIEW);
  put_u16_le(f + 34, 0);
  put_i32_le(f + 36, 16);
  put_i32_le(f + 40, 1);
  put_i32_le(f + 44, BASIS_UI_VIEW_COLUMN);
  assert(basis_ui_wire_validate_frame(f, 48, NULL) == BASIS_UI_WIRE_OK);
  /* Q-02 view kinds 8..10, Q-03 view kinds 11..13, ModalDialog 14, and Pressable 15 valid; 16 invalid. */
  put_i32_le(f + 44, BASIS_UI_VIEW_SCROLL_VIEW);
  assert(basis_ui_wire_validate_frame(f, 48, NULL) == BASIS_UI_WIRE_OK);
  put_i32_le(f + 44, BASIS_UI_VIEW_TEXT_FIELD);
  assert(basis_ui_wire_validate_frame(f, 48, NULL) == BASIS_UI_WIRE_OK);
  put_i32_le(f + 44, BASIS_UI_VIEW_MULTILINE_TEXT_FIELD);
  assert(basis_ui_wire_validate_frame(f, 48, NULL) == BASIS_UI_WIRE_OK);
  put_i32_le(f + 44, BASIS_UI_VIEW_NAVIGATION_STACK);
  assert(basis_ui_wire_validate_frame(f, 48, NULL) == BASIS_UI_WIRE_OK);
  put_i32_le(f + 44, BASIS_UI_VIEW_BOTTOM_SHEET);
  assert(basis_ui_wire_validate_frame(f, 48, NULL) == BASIS_UI_WIRE_OK);
  put_i32_le(f + 44, BASIS_UI_VIEW_CANVAS_VIEW);
  assert(basis_ui_wire_validate_frame(f, 48, NULL) == BASIS_UI_WIRE_OK);
  put_i32_le(f + 44, BASIS_UI_VIEW_MODAL_DIALOG);
  assert(basis_ui_wire_validate_frame(f, 48, NULL) == BASIS_UI_WIRE_OK);
  assert(strcmp(basis_ui_view_kind_name(BASIS_UI_VIEW_MODAL_DIALOG), "ModalDialog") == 0);
  put_i32_le(f + 44, BASIS_UI_VIEW_PRESSABLE);
  assert(basis_ui_wire_validate_frame(f, 48, NULL) == BASIS_UI_WIRE_OK);
  assert(strcmp(basis_ui_view_kind_name(BASIS_UI_VIEW_PRESSABLE), "Pressable") == 0);
  put_i32_le(f + 44, 16);
  assert(basis_ui_wire_validate_frame(f, 48, NULL) == BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);
  put_i32_le(f + 44, BASIS_UI_VIEW_COLUMN);

  /* Bad alignment & too short. */
  assert(basis_ui_wire_validate_frame(f, 16, NULL) == BASIS_UI_WIRE_ERR_TOO_SHORT);
  assert(basis_ui_wire_validate_frame(f, 44, NULL) == BASIS_UI_WIRE_ERR_BAD_ALIGNMENT);

  /* DEF-01 signed overflow attack: rec_len = 0x7ffffff8. */
  put_i32_le(f + 36, 0x7ffffff8);
  assert(basis_ui_wire_validate_frame(f, 48, NULL) == BASIS_UI_WIRE_ERR_RECORD_TRUNCATED);
  put_i32_le(f + 36, 16);

  /* Unknown opcode (18). */
  put_u16_le(f + 32, 18);
  assert(basis_ui_wire_validate_frame(f, 48, NULL) == BASIS_UI_WIRE_ERR_UNKNOWN_OPCODE);
  put_u16_le(f + 32, BASIS_UI_OP_CREATE_VIEW);

  /* Non-zero record flags. */
  put_u16_le(f + 34, 1);
  assert(basis_ui_wire_validate_frame(f, 48, NULL) == BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED);
  put_u16_le(f + 34, 0);

  /* Op count mismatch. */
  put_i32_le(f + 24, 2);
  assert(basis_ui_wire_validate_frame(f, 48, NULL) == BASIS_UI_WIRE_ERR_OP_COUNT_MISMATCH);
  put_i32_le(f + 24, 1);

  /* Out-of-order phase: DestroyView (phase 3) followed by CreateView (phase 0). */
  memset(f, 0, sizeof(f));
  init_downlink_header(f, 64, 1, 1, 0, 2, 0);
  put_u16_le(f + 32, BASIS_UI_OP_DESTROY_VIEW);
  put_i32_le(f + 36, 16);
  put_i32_le(f + 40, 1);
  put_u16_le(f + 48, BASIS_UI_OP_CREATE_VIEW);
  put_i32_le(f + 52, 16);
  put_i32_le(f + 56, 2);
  put_i32_le(f + 60, BASIS_UI_VIEW_BOX);
  assert(basis_ui_wire_validate_frame(f, 64, NULL) == BASIS_UI_WIRE_ERR_INVALID_OP_ORDER);

  /* SetLayoutFrame NaN & negative width rejected. */
  memset(f, 0, sizeof(f));
  init_downlink_header(f, 80, 1, 1, 0, 1, 0);
  put_u16_le(f + 32, BASIS_UI_OP_SET_LAYOUT_FRAME);
  put_i32_le(f + 36, 48);
  put_i32_le(f + 40, 1);
  put_f64_le(f + 48, 0.0);
  put_f64_le(f + 56, 0.0);
  put_f64_le(f + 64, NAN);
  put_f64_le(f + 72, 10.0);
  assert(basis_ui_wire_validate_frame(f, 80, NULL) == BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);
  put_f64_le(f + 64, -1.0);
  assert(basis_ui_wire_validate_frame(f, 80, NULL) == BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);

  /* SetBoxStyle opacity > 1.0 rejected; valid flags (0, POINTER_EVENTS) accepted; unknown flag bits rejected. */
  memset(f, 0, sizeof(f));
  init_downlink_header(f, 88, 1, 1, 0, 1, 0);
  put_u16_le(f + 32, BASIS_UI_OP_SET_BOX_STYLE);
  put_i32_le(f + 36, 56);
  put_i32_le(f + 40, 1);
  put_f64_le(f + 56, 1.0);
  put_f64_le(f + 64, 4.0);
  put_f64_le(f + 72, 1.5);
  assert(basis_ui_wire_validate_frame(f, 88, NULL) == BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);
  put_f64_le(f + 72, 1.0);
  put_i32_le(f + 84, BASIS_UI_BOX_STYLE_FLAG_POINTER_EVENTS);
  assert(basis_ui_wire_validate_frame(f, 88, NULL) == BASIS_UI_WIRE_OK);
  {
    basis_ui_wire_cursor_t cur;
    basis_ui_downlink_op_t op;
    assert(basis_ui_wire_cursor_init(&cur, f, 88) == BASIS_UI_WIRE_OK);
    assert(basis_ui_wire_next_op(&cur, &op) == 1);
    assert(op.opcode == BASIS_UI_OP_SET_BOX_STYLE);
    assert(op.box_style_flags == BASIS_UI_BOX_STYLE_FLAG_POINTER_EVENTS);
    assert(op.pressed_opacity == 1.0);
    assert(op.hit_slop_top == 0.0);
    assert(op.test_id_utf16_units == 0);
    assert(op.test_id_utf16le_bytes == NULL);
    assert(basis_ui_wire_next_op(&cur, &op) == 0);
  }
  put_i32_le(f + 84, 64); /* unknown box_style flag bit 6 */
  assert(basis_ui_wire_validate_frame(f, 88, NULL) == BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED);
  put_i32_le(f + 84, 127); /* unknown bit 6 */
  assert(basis_ui_wire_validate_frame(f, 88, NULL) == BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED);
  put_i32_le(f + 84, -1); /* sign/high bits set */
  assert(basis_ui_wire_validate_frame(f, 88, NULL) == BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED);
  /* HAS_EXT set on base-only 56B record must fail as truncated. */
  put_i32_le(f + 84, BASIS_UI_BOX_STYLE_FLAG_HAS_EXT);
  assert(basis_ui_wire_validate_frame(f, 88, NULL) == BASIS_UI_WIRE_ERR_RECORD_TRUNCATED);

  /* SetBoxStyle HAS_EXT positive & negative checks (hit_slop, pressed_opacity, test_id, ext_reserved). */
  /* Header 32 + base 56 + a11y_label "OK"(2u=4B -> 8B) + ext 48 + test_id "id1"(3u=6B -> 8B) = 152B (rec_len = 120). */
  memset(f, 0, sizeof(f));
  init_downlink_header(f, 152, 1, 1, 0, 1, 0);
  put_u16_le(f + 32, BASIS_UI_OP_SET_BOX_STYLE);
  put_i32_le(f + 36, 120);
  put_i32_le(f + 40, 7);
  put_i32_le(f + 52, BASIS_UI_A11Y_BUTTON);
  put_f64_le(f + 72, 1.0);
  put_i32_le(f + 80, 2); /* a11y_label units */
  put_i32_le(
      f + 84,
      BASIS_UI_BOX_STYLE_FLAG_POINTER_EVENTS |
          BASIS_UI_BOX_STYLE_FLAG_BLOCKS_POINTER_EVENTS |
          BASIS_UI_BOX_STYLE_FLAG_DISABLED |
          BASIS_UI_BOX_STYLE_FLAG_HIDDEN |
          BASIS_UI_BOX_STYLE_FLAG_HAS_EXT);
  put_u16_le(f + 88, 0x004fU); /* 'O' */
  put_u16_le(f + 90, 0x004bU); /* 'K' */
  /* ext starts at offset 96 (= 32 + 56 + 8) */
  put_f64_le(f + 96, 6.0);    /* hit_slop_top */
  put_f64_le(f + 104, 8.0);   /* hit_slop_left */
  put_f64_le(f + 112, 10.0);  /* hit_slop_bottom */
  put_f64_le(f + 120, 12.0);  /* hit_slop_right */
  put_f64_le(f + 128, 0.7);   /* pressed_opacity */
  put_i32_le(f + 136, 3);     /* test_id_units */
  put_i32_le(f + 140, 0);     /* ext_reserved */
  put_u16_le(f + 144, 0x0069U); /* 'i' */
  put_u16_le(f + 146, 0x0064U); /* 'd' */
  put_u16_le(f + 148, 0x0031U); /* '1' */
  assert(basis_ui_wire_validate_frame(f, 152, NULL) == BASIS_UI_WIRE_OK);
  {
    basis_ui_wire_cursor_t cur;
    basis_ui_downlink_op_t op;
    assert(basis_ui_wire_cursor_init(&cur, f, 152) == BASIS_UI_WIRE_OK);
    assert(basis_ui_wire_next_op(&cur, &op) == 1);
    assert(op.opcode == BASIS_UI_OP_SET_BOX_STYLE);
    assert((op.box_style_flags & BASIS_UI_BOX_STYLE_FLAG_HAS_EXT) != 0);
    assert(op.hit_slop_top == 6.0 && op.hit_slop_left == 8.0);
    assert(op.hit_slop_bottom == 10.0 && op.hit_slop_right == 12.0);
    assert(op.pressed_opacity == 0.7);
    assert(op.test_id_utf16_units == 3 && op.test_id_utf16le_bytes == f + 144);
    assert(basis_ui_wire_next_op(&cur, &op) == 0);
  }
  /* ext_reserved != 0 rejected */
  put_i32_le(f + 140, 1);
  assert(basis_ui_wire_validate_frame(f, 152, NULL) == BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED);
  put_i32_le(f + 140, 0);
  /* negative / NaN hit_slop rejected */
  put_f64_le(f + 96, -1.0);
  assert(basis_ui_wire_validate_frame(f, 152, NULL) == BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);
  put_f64_le(f + 96, NAN);
  assert(basis_ui_wire_validate_frame(f, 152, NULL) == BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);
  put_f64_le(f + 96, 6.0);
  /* out-of-range / NaN pressed_opacity rejected */
  put_f64_le(f + 128, 1.25);
  assert(basis_ui_wire_validate_frame(f, 152, NULL) == BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);
  put_f64_le(f + 128, -0.1);
  assert(basis_ui_wire_validate_frame(f, 152, NULL) == BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);
  put_f64_le(f + 128, NAN);
  assert(basis_ui_wire_validate_frame(f, 152, NULL) == BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);
  put_f64_le(f + 128, 0.7);
  /* non-zero tail pad after test_id rejected */
  f[151] = 0x01U;
  assert(basis_ui_wire_validate_frame(f, 152, NULL) == BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED);
  f[151] = 0x00U;
  /* lone UTF-16 surrogate in test_id rejected */
  put_u16_le(f + 144, 0xd800U);
  assert(basis_ui_wire_validate_frame(f, 152, NULL) == BASIS_UI_WIRE_ERR_INVALID_UTF16);
  put_u16_le(f + 144, 0x0069U);
  /* host application & free(v->test_id) under ASan */
  {
    basis_ui_host_t ext_host;
    assert(basis_ui_host_init(&ext_host, 1, 1) == BASIS_TEXT_POOL_OK);
    uint8_t cf[64];
    memset(cf, 0, sizeof(cf));
    init_downlink_header(cf, 48, 1, 1, 0, 1, BASIS_UI_FLAG_FULL_SYNC);
    put_u16_le(cf + 32, BASIS_UI_OP_CREATE_VIEW);
    put_i32_le(cf + 36, 16);
    put_i32_le(cf + 40, 7);
    put_i32_le(cf + 44, BASIS_UI_VIEW_PRESSABLE);
    assert(basis_ui_host_submit(&ext_host, cf, 48) == 1);
    init_downlink_header(f, 152, 1, 2, 1, 1, 0);
    assert(basis_ui_host_submit(&ext_host, f, 152) == 1);
    const basis_ui_view_t *pv = basis_ui_host_find_by_test_id(&ext_host, "id1");
    assert(pv != NULL && pv->view_id == 7 && pv->kind == BASIS_UI_VIEW_PRESSABLE);
    assert(pv->pointer_events == 1 && pv->blocks_pointer_events == 1);
    assert(pv->disabled == 1 && pv->hidden == 1);
    assert(pv->hit_slop_top == 6.0 && pv->hit_slop_right == 12.0);
    assert(pv->pressed_opacity == 0.7);
    assert(basis_ui_host_find_by_test_id(&ext_host, "") == NULL);
    assert(basis_ui_host_find_by_a11y_label(&ext_host, "OK") == pv);
    assert(basis_ui_host_deinit(&ext_host) == 0);
  }

  /* SetShapedText UTF-16 validation: valid surrogate pair accepted, lone surrogate & bad pad rejected. */
  memset(f, 0, sizeof(f));
  init_downlink_header(f, 72, 1, 1, 0, 1, 0);
  put_u16_le(f + 32, BASIS_UI_OP_SET_SHAPED_TEXT);
  put_i32_le(f + 36, 40);
  put_i32_le(f + 40, 1);
  put_i32_le(f + 44, 1);
  put_u32_le(f + 48, 0xffffffffU);
  put_i32_le(f + 52, 2); /* 2 UTF-16 units = 4 bytes + 4 pad bytes */
  put_f64_le(f + 56, 16.0);
  put_u16_le(f + 64, 0xd83dU); /* 🚀 high surrogate */
  put_u16_le(f + 66, 0xde80U); /* 🚀 low surrogate */
  assert(basis_ui_wire_validate_frame(f, 72, NULL) == BASIS_UI_WIRE_OK);

  /* Non-zero tail pad byte rejected. */
  f[70] = 0x01U;
  assert(basis_ui_wire_validate_frame(f, 72, NULL) == BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED);
  f[70] = 0x00U;

  /* Lone low surrogate rejected. */
  put_u16_le(f + 64, 0xdc00U);
  put_u16_le(f + 66, 0x0041U);
  assert(basis_ui_wire_validate_frame(f, 72, NULL) == BASIS_UI_WIRE_ERR_INVALID_UTF16);

  /* Broken high surrogate + BMP rejected. */
  put_u16_le(f + 64, 0xd800U);
  put_u16_le(f + 66, 0x0041U);
  assert(basis_ui_wire_validate_frame(f, 72, NULL) == BASIS_UI_WIRE_ERR_INVALID_UTF16);

  /* Q-02 A11yRole 6..7, Q-03 A11yRole 8..10, and Dialog/Alert 11..12 valid; 13 invalid. */
  memset(f, 0, sizeof(f));
  init_downlink_header(f, 88, 1, 1, 0, 1, 0);
  put_u16_le(f + 32, BASIS_UI_OP_SET_BOX_STYLE);
  put_i32_le(f + 36, 56);
  put_i32_le(f + 40, 1);
  put_i32_le(f + 52, BASIS_UI_A11Y_TEXT_FIELD);
  put_f64_le(f + 72, 1.0);
  assert(basis_ui_wire_validate_frame(f, 88, NULL) == BASIS_UI_WIRE_OK);
  put_i32_le(f + 52, BASIS_UI_A11Y_SCROLL_AREA);
  assert(basis_ui_wire_validate_frame(f, 88, NULL) == BASIS_UI_WIRE_OK);
  put_i32_le(f + 52, BASIS_UI_A11Y_CANVAS);
  assert(basis_ui_wire_validate_frame(f, 88, NULL) == BASIS_UI_WIRE_OK);
  put_i32_le(f + 52, BASIS_UI_A11Y_ADJUSTABLE);
  assert(basis_ui_wire_validate_frame(f, 88, NULL) == BASIS_UI_WIRE_OK);
  put_i32_le(f + 52, BASIS_UI_A11Y_SHEET);
  assert(basis_ui_wire_validate_frame(f, 88, NULL) == BASIS_UI_WIRE_OK);
  put_i32_le(f + 52, BASIS_UI_A11Y_DIALOG);
  assert(basis_ui_wire_validate_frame(f, 88, NULL) == BASIS_UI_WIRE_OK);
  assert(strcmp(basis_ui_a11y_role_name(BASIS_UI_A11Y_DIALOG), "Dialog") == 0);
  put_i32_le(f + 52, BASIS_UI_A11Y_ALERT);
  assert(basis_ui_wire_validate_frame(f, 88, NULL) == BASIS_UI_WIRE_OK);
  assert(strcmp(basis_ui_a11y_role_name(BASIS_UI_A11Y_ALERT), "Alert") == 0);
  put_i32_le(f + 52, 13);
  assert(basis_ui_wire_validate_frame(f, 88, NULL) == BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);

  /* Q-02 SetScrollProps (10) positive & negative checks. */
  memset(f, 0, sizeof(f));
  init_downlink_header(f, 80, 1, 1, 0, 1, 0);
  put_u16_le(f + 32, BASIS_UI_OP_SET_SCROLL_PROPS);
  put_i32_le(f + 36, 48);
  put_i32_le(f + 40, 8);
  put_i32_le(f + 44, BASIS_UI_SCROLL_FLAG_APPLY_OFFSET_CORRECTION | BASIS_UI_SCROLL_FLAG_VERTICAL_ENABLED);
  put_f64_le(f + 48, 366.0);
  put_f64_le(f + 56, 129809.0);
  put_f64_le(f + 64, 0.0);
  put_f64_le(f + 72, 120.5);
  assert(basis_ui_wire_validate_frame(f, 80, NULL) == BASIS_UI_WIRE_OK);
  put_i32_le(f + 44, 8); /* undefined scroll_flags bit 3 */
  assert(basis_ui_wire_validate_frame(f, 80, NULL) == BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED);
  put_i32_le(f + 44, 4);
  put_f64_le(f + 56, -1.0); /* negative content_height */
  assert(basis_ui_wire_validate_frame(f, 80, NULL) == BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);
  put_f64_le(f + 56, NAN);
  assert(basis_ui_wire_validate_frame(f, 80, NULL) == BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);
  put_f64_le(f + 56, 100.0);
  put_f64_le(f + 72, -0.25); /* negative offset_y */
  assert(basis_ui_wire_validate_frame(f, 80, NULL) == BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);

  /* Q-02 SetTextInputProps (11) positive & negative checks (dual UTF-16LE + overflow + pad + surrogates). */
  memset(f, 0, sizeof(f));
  /* Header 32 + rec 64 + 3 units (text: "🚀a" = 3 units) + 2 units (placeholder: "OK") = 10 bytes -> aligned 16 -> rec_len = 80, total = 112 */
  init_downlink_header(f, 112, 1, 1, 0, 1, 0);
  put_u16_le(f + 32, BASIS_UI_OP_SET_TEXT_INPUT_PROPS);
  put_i32_le(f + 36, 80);
  put_i32_le(f + 40, 17); /* view_id */
  put_i32_le(f + 44, 2);  /* basis_version */
  put_i32_le(f + 48, 0);  /* sel_start */
  put_i32_le(f + 52, 3);  /* sel_end */
  put_i32_le(f + 56, 0);  /* marked_start */
  put_i32_le(f + 60, 2);  /* marked_end */
  put_i32_le(f + 64, BASIS_UI_TEXT_INPUT_FLAG_FOCUSED | BASIS_UI_TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION | BASIS_UI_TEXT_INPUT_FLAG_EDITABLE);
  put_i32_le(f + 68, BASIS_UI_AUTOFILL_ONE_TIME_CODE);
  put_u32_le(f + 72, 0x0f172affU);
  put_u32_le(f + 76, 0U); /* reserved0 */
  put_f64_le(f + 80, 15.0);
  put_i32_le(f + 88, 3); /* text_units */
  put_i32_le(f + 92, 2); /* placeholder_units */
  put_u16_le(f + 96, 0xd83dU);
  put_u16_le(f + 98, 0xde80U);
  put_u16_le(f + 100, 0x0061U);
  put_u16_le(f + 102, 0x004fU);
  put_u16_le(f + 104, 0x004bU);
  assert(basis_ui_wire_validate_frame(f, 112, NULL) == BASIS_UI_WIRE_OK);

  /* Non-zero tail pad rejected. */
  f[111] = 0x01U;
  assert(basis_ui_wire_validate_frame(f, 112, NULL) == BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED);
  f[111] = 0x00U;
  /* Undefined input_flags bit 6 rejected. */
  put_i32_le(f + 64, 64);
  assert(basis_ui_wire_validate_frame(f, 112, NULL) == BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED);
  put_i32_le(f + 64, 13);
  /* Invalid autofill_kind rejected. */
  put_i32_le(f + 68, 5);
  assert(basis_ui_wire_validate_frame(f, 112, NULL) == BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);
  put_i32_le(f + 68, 1);
  /* Non-zero upper reserved bits in keyboard/return_key word rejected. */
  put_u32_le(f + 76, 0x00010000U);
  assert(basis_ui_wire_validate_frame(f, 112, NULL) == BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED);
  /* Invalid keyboard_type=6 and return_key_type=6 rejected. */
  put_u32_le(f + 76, 6U);
  assert(basis_ui_wire_validate_frame(f, 112, NULL) == BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);
  put_u32_le(f + 76, 6U << 8U);
  assert(basis_ui_wire_validate_frame(f, 112, NULL) == BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);
  put_u32_le(f + 76, 0U);
  /* font_size <= 0 and NaN rejected. */
  put_f64_le(f + 80, 0.0);
  assert(basis_ui_wire_validate_frame(f, 112, NULL) == BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);
  put_f64_le(f + 80, NAN);
  assert(basis_ui_wire_validate_frame(f, 112, NULL) == BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);
  put_f64_le(f + 80, 15.0);
  /* Negative basis_version rejected. */
  put_i32_le(f + 44, -1);
  assert(basis_ui_wire_validate_frame(f, 112, NULL) == BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);
  put_i32_le(f + 44, 2);
  /* Selection out of range rejected. */
  put_i32_le(f + 52, 4);
  assert(basis_ui_wire_validate_frame(f, 112, NULL) == BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);
  put_i32_le(f + 52, 3);
  /* Marked range invalid rejected. */
  put_i32_le(f + 56, -1);
  assert(basis_ui_wire_validate_frame(f, 112, NULL) == BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);
  put_i32_le(f + 56, 0);
  /* 32-bit signed overflow attack on text_units + placeholder_units rejected. */
  put_i32_le(f + 88, 0x40000001);
  put_i32_le(f + 92, 0x40000001);
  assert(basis_ui_wire_validate_frame(f, 112, NULL) == BASIS_UI_WIRE_ERR_RECORD_TRUNCATED);
  put_i32_le(f + 88, 3);
  put_i32_le(f + 92, 2);
  /* Lone surrogate in placeholder rejected. */
  put_u16_le(f + 102, 0xd800U);
  assert(basis_ui_wire_validate_frame(f, 112, NULL) == BASIS_UI_WIRE_ERR_INVALID_UTF16);
  put_u16_le(f + 102, 0x004fU);
  /* Phase ordering: DestroyView (3) followed by SetScrollProps (2) or SetTextInputProps (2) rejected. */
  memset(f, 0, sizeof(f));
  init_downlink_header(f, 96, 1, 1, 0, 2, 0);
  put_u16_le(f + 32, BASIS_UI_OP_DESTROY_VIEW);
  put_i32_le(f + 36, 16);
  put_i32_le(f + 40, 1);
  put_u16_le(f + 48, BASIS_UI_OP_SET_SCROLL_PROPS);
  put_i32_le(f + 52, 48);
  put_i32_le(f + 56, 8);
  put_i32_le(f + 60, 4);
  assert(basis_ui_wire_validate_frame(f, 96, NULL) == BASIS_UI_WIRE_ERR_INVALID_OP_ORDER);
  /* SetScrollProps wrong record length rejected. */
  memset(f, 0, sizeof(f));
  init_downlink_header(f, 72, 1, 1, 0, 1, 0);
  put_u16_le(f + 32, BASIS_UI_OP_SET_SCROLL_PROPS);
  put_i32_le(f + 36, 40);
  put_i32_le(f + 40, 8);
  assert(basis_ui_wire_validate_frame(f, 72, NULL) == BASIS_UI_WIRE_ERR_LENGTH_MISMATCH);
  /* SetTextInputProps truncated (< 64) rejected. */
  memset(f, 0, sizeof(f));
  init_downlink_header(f, 88, 1, 1, 0, 1, 0);
  put_u16_le(f + 32, BASIS_UI_OP_SET_TEXT_INPUT_PROPS);
  put_i32_le(f + 36, 56);
  put_i32_le(f + 40, 17);
  assert(basis_ui_wire_validate_frame(f, 88, NULL) == BASIS_UI_WIRE_ERR_RECORD_TRUNCATED);
}

static size_t append_create_view(uint8_t *p, int32_t vid, basis_ui_view_kind_t kind) {
  memset(p, 0, 16);
  put_u16_le(p + 0, BASIS_UI_OP_CREATE_VIEW);
  put_i32_le(p + 4, 16);
  put_i32_le(p + 8, vid);
  put_i32_le(p + 12, (int32_t)kind);
  return 16;
}

static size_t append_set_shaped_text_ascii(
    uint8_t *p,
    int32_t vid,
    int32_t tid,
    const char *s) {
  int32_t units = (int32_t)strlen(s);
  uint32_t raw = 32U + (uint32_t)units * 2U;
  uint32_t rec_len = (raw + 7U) & ~7U;
  memset(p, 0, rec_len);
  put_u16_le(p + 0, BASIS_UI_OP_SET_SHAPED_TEXT);
  put_i32_le(p + 4, (int32_t)rec_len);
  put_i32_le(p + 8, vid);
  put_i32_le(p + 12, tid);
  put_u32_le(p + 16, 0xffffffffU);
  put_i32_le(p + 20, units);
  put_f64_le(p + 24, 16.0);
  for (int32_t i = 0; i < units; i++) {
    put_u16_le(p + 32 + (size_t)i * 2U, (uint16_t)(unsigned char)s[i]);
  }
  return rec_len;
}

static size_t append_destroy_view(uint8_t *p, int32_t vid) {
  memset(p, 0, 16);
  put_u16_le(p + 0, BASIS_UI_OP_DESTROY_VIEW);
  put_i32_le(p + 4, 16);
  put_i32_le(p + 8, vid);
  return 16;
}

static void test_host_shared_id_and_same_frame_aba(void) {
  basis_ui_host_t host;
  assert(basis_ui_host_init(&host, 1, 1) == BASIS_TEXT_POOL_OK);

  int32_t a = basis_text_pool_alloc(&host.pool, NULL);
  int32_t b = basis_text_pool_alloc(&host.pool, NULL);

  /* Frame 1: create views 1 & 2, both sharing shaped_text_id = a. */
  uint8_t f1[256];
  size_t off = 32;
  off += append_create_view(f1 + off, 1, BASIS_UI_VIEW_TEXT);
  off += append_create_view(f1 + off, 2, BASIS_UI_VIEW_TEXT);
  off += append_set_shaped_text_ascii(f1 + off, 1, a, "A");
  off += append_set_shaped_text_ascii(f1 + off, 2, a, "A");
  init_downlink_header(f1, (uint32_t)off, 1, 1, 0, 4, BASIS_UI_FLAG_FULL_SYNC);
  assert(basis_ui_host_submit(&host, f1, (int32_t)off) == 1);

  /* Release layout hold on A; 2 views still hold A. */
  assert(basis_text_pool_release_layout(&host.pool, a) == BASIS_TEXT_POOL_OK);
  basis_text_holder_counts_t h;
  assert(basis_text_pool_get_holders(&host.pool, a, &h) == 1);
  assert(h.layout_held == 0 && h.view_or_scene_held == 2);

  /* Frame 2: view 1 switches A -> B -> A within ONE frame; view 2 destroyed. */
  uint8_t f2[256];
  off = 32;
  off += append_set_shaped_text_ascii(f2 + off, 1, b, "B");
  off += append_set_shaped_text_ascii(f2 + off, 1, a, "A");
  off += append_destroy_view(f2 + off, 2);
  init_downlink_header(f2, (uint32_t)off, 1, 2, 1, 3, 0);
  assert(basis_ui_host_submit(&host, f2, (int32_t)off) == 1);

  /* A MUST still be live with view_or_scene_held == 1 and zero premature releases! */
  assert(basis_text_pool_get_holders(&host.pool, a, &h) == 1);
  assert(h.layout_held == 0 && h.view_or_scene_held == 1 && h.candidate_held == 0);
  assert(host.pool.premature_release_count == 0);

  /* Release layout hold on B -> B reclaims immediately. */
  assert(basis_text_pool_release_layout(&host.pool, b) == BASIS_TEXT_POOL_OK);
  assert(!basis_text_pool_is_live(&host.pool, b));

  /* Cross-pool / unknown shaped_text_id rejected atomically without mutating views. */
  uint8_t f_bad[128];
  off = 32;
  off += append_set_shaped_text_ascii(f_bad + off, 1, 99999, "Bad");
  init_downlink_header(f_bad, (uint32_t)off, 1, 3, 2, 1, 0);
  int32_t prev_viol = host.pool.violation_count;
  assert(basis_ui_host_submit(&host, f_bad, (int32_t)off) == 0);
  assert(host.pool.violation_count == prev_viol + 1);
  assert(host.view_count == 1 && basis_text_pool_is_live(&host.pool, a));
  host.pool.violation_count = prev_viol; /* reset after expected negative check */

  /* Reject Frame 3 destroying view 1: must leave view 1 and A intact. */
  uint8_t f3[64];
  off = 32;
  off += append_destroy_view(f3 + off, 1);
  init_downlink_header(f3, (uint32_t)off, 1, 3, 2, 1, 0);
  host.reject_next = 1;
  assert(basis_ui_host_submit(&host, f3, (int32_t)off) == 0);
  assert(host.view_count == 1 && basis_text_pool_is_live(&host.pool, a));

  /* Empty FLAG_FULL_SYNC frame clears all views and retires A cleanly (DEF-02). */
  uint8_t f_empty[32];
  init_downlink_header(f_empty, 32, 1, 4, 2, 0, BASIS_UI_FLAG_FULL_SYNC);
  assert(basis_ui_host_submit(&host, f_empty, 32) == 1);
  assert(host.view_count == 0 && host.root_child_count == 0);
  assert(!basis_text_pool_is_live(&host.pool, a));
  assert(basis_text_pool_is_clean(&host.pool));
  assert(basis_ui_host_deinit(&host) == 0);
}

static size_t append_set_scroll_props(
    uint8_t *p,
    int32_t vid,
    int32_t flags,
    double cw,
    double ch,
    double ox,
    double oy) {
  memset(p, 0, 48);
  put_u16_le(p + 0, BASIS_UI_OP_SET_SCROLL_PROPS);
  put_i32_le(p + 4, 48);
  put_i32_le(p + 8, vid);
  put_i32_le(p + 12, flags);
  put_f64_le(p + 16, cw);
  put_f64_le(p + 24, ch);
  put_f64_le(p + 32, ox);
  put_f64_le(p + 40, oy);
  return 48;
}

static size_t append_set_text_input_ascii(
    uint8_t *p,
    int32_t vid,
    int32_t basis_ver,
    int32_t sel_s,
    int32_t sel_e,
    int32_t marked_s,
    int32_t marked_e,
    int32_t flags,
    basis_ui_autofill_kind_t autofill,
    const char *text,
    const char *placeholder) {
  int32_t u1 = (int32_t)strlen(text);
  int32_t u2 = (int32_t)strlen(placeholder);
  uint32_t raw = 64U + (uint32_t)(u1 + u2) * 2U;
  uint32_t rec_len = (raw + 7U) & ~7U;
  memset(p, 0, rec_len);
  put_u16_le(p + 0, BASIS_UI_OP_SET_TEXT_INPUT_PROPS);
  put_i32_le(p + 4, (int32_t)rec_len);
  put_i32_le(p + 8, vid);
  put_i32_le(p + 12, basis_ver);
  put_i32_le(p + 16, sel_s);
  put_i32_le(p + 20, sel_e);
  put_i32_le(p + 24, marked_s);
  put_i32_le(p + 28, marked_e);
  put_i32_le(p + 32, flags);
  put_i32_le(p + 36, (int32_t)autofill);
  put_u32_le(p + 40, 0x0f172affU);
  put_u32_le(p + 44, 0U);
  put_f64_le(p + 48, 15.0);
  put_i32_le(p + 56, u1);
  put_i32_le(p + 60, u2);
  for (int32_t i = 0; i < u1; i++) {
    put_u16_le(p + 64U + (size_t)i * 2U, (uint16_t)(unsigned char)text[i]);
  }
  for (int32_t i = 0; i < u2; i++) {
    put_u16_le(p + 64U + (size_t)(u1 + i) * 2U, (uint16_t)(unsigned char)placeholder[i]);
  }
  return rec_len;
}

static void test_host_scroll_and_text_input_fencing(void) {
  basis_ui_host_t host;
  assert(basis_ui_host_init(&host, 1, 1) == BASIS_TEXT_POOL_OK);

  /* Frame 1: create ScrollView (1) + TextField (2). */
  uint8_t f[256];
  size_t off = 32;
  off += append_create_view(f + off, 1, BASIS_UI_VIEW_SCROLL_VIEW);
  off += append_create_view(f + off, 2, BASIS_UI_VIEW_TEXT_FIELD);
  off += append_set_scroll_props(
      f + off, 1, BASIS_UI_SCROLL_FLAG_VERTICAL_ENABLED, 360.0, 4000.0, 0.0, 0.0);
  off += append_set_text_input_ascii(
      f + off,
      2,
      0,
      5,
      5,
      -1,
      -1,
      BASIS_UI_TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION | BASIS_UI_TEXT_INPUT_FLAG_EDITABLE,
      BASIS_UI_AUTOFILL_ONE_TIME_CODE,
      "hello",
      "OTP");
  init_downlink_header(f, (uint32_t)off, 1, 1, 0, 4, BASIS_UI_FLAG_FULL_SYNC);
  assert(basis_ui_host_submit(&host, f, (int32_t)off) == 1);

  /* Simulate local host scroll offset = 320.0; Frame 2 without apply_offset_correction must NOT reset it. */
  basis_ui_view_t *sv_mut = (basis_ui_view_t *)basis_ui_host_find_view(&host, 1);
  assert(sv_mut != NULL);
  sv_mut->scroll_offset_y = 320.0;
  off = 32;
  off += append_set_scroll_props(
      f + off, 1, BASIS_UI_SCROLL_FLAG_VERTICAL_ENABLED, 360.0, 4500.0, 0.0, 0.0);
  init_downlink_header(f, (uint32_t)off, 1, 2, 1, 1, 0);
  assert(basis_ui_host_submit(&host, f, (int32_t)off) == 1);
  const basis_ui_view_t *sv = basis_ui_host_find_view(&host, 1);
  assert(sv->scroll_offset_y == 320.0 && sv->scroll_offset_resets == 0);

  /* Frame 3 WITH apply_offset_correction updates offset_y and increments scroll_offset_resets. */
  off = 32;
  off += append_set_scroll_props(
      f + off,
      1,
      BASIS_UI_SCROLL_FLAG_APPLY_OFFSET_CORRECTION | BASIS_UI_SCROLL_FLAG_VERTICAL_ENABLED,
      360.0,
      4600.0,
      0.0,
      420.0);
  init_downlink_header(f, (uint32_t)off, 1, 3, 2, 1, 0);
  assert(basis_ui_host_submit(&host, f, (int32_t)off) == 1);
  assert(sv->scroll_offset_y == 420.0 && sv->scroll_offset_resets == 1);

  /* Simulate local host typing v=2 + active composition marked=[1, 5]. */
  basis_ui_view_t *tf = (basis_ui_view_t *)basis_ui_host_find_view(&host, 2);
  assert(tf != NULL);
  int32_t prev_applied = tf->text_input_applied_writes;
  tf->text_input_version = 2;
  tf->text_input_focused = 1;
  tf->text_input_marked_start = 1;
  tf->text_input_marked_end = 5;

  /* Frame 4: stale basis_version=1 MUST be ignored (no text/focus/marked disruption). */
  off = 32;
  off += append_set_text_input_ascii(
      f + off,
      2,
      1,
      3,
      3,
      -1,
      -1,
      BASIS_UI_TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION | BASIS_UI_TEXT_INPUT_FLAG_EDITABLE,
      BASIS_UI_AUTOFILL_ONE_TIME_CODE,
      "old",
      "OTP");
  init_downlink_header(f, (uint32_t)off, 1, 4, 3, 1, 0);
  assert(basis_ui_host_submit(&host, f, (int32_t)off) == 1);
  assert(tf->text_input_ignored_stale_writes == 1);
  assert(tf->text_input_applied_writes == prev_applied);
  assert(tf->text_input_focused == 1 && tf->text_input_marked_start == 1);

  /* Frame 5: same basis_version=2 while composing MUST still protect marked range. */
  off = 32;
  off += append_set_text_input_ascii(
      f + off,
      2,
      2,
      3,
      3,
      -1,
      -1,
      BASIS_UI_TEXT_INPUT_FLAG_FOCUSED | BASIS_UI_TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION |
          BASIS_UI_TEXT_INPUT_FLAG_EDITABLE,
      BASIS_UI_AUTOFILL_ONE_TIME_CODE,
      "ext",
      "OTP");
  init_downlink_header(f, (uint32_t)off, 1, 5, 4, 1, 0);
  assert(basis_ui_host_submit(&host, f, (int32_t)off) == 1);
  assert(tf->text_input_ignored_stale_writes == 2);
  assert(tf->text_input_applied_writes == prev_applied);
  assert(tf->text_input_marked_start == 1 && tf->text_input_marked_end == 5);

  /* End composition; Frame 6 with identical text ("hello") skips text replacement (zero echo). */
  tf->text_input_marked_start = -1;
  tf->text_input_marked_end = -1;
  off = 32;
  off += append_set_text_input_ascii(
      f + off,
      2,
      2,
      2,
      4,
      -1,
      -1,
      BASIS_UI_TEXT_INPUT_FLAG_FOCUSED | BASIS_UI_TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION |
          BASIS_UI_TEXT_INPUT_FLAG_EDITABLE,
      BASIS_UI_AUTOFILL_ONE_TIME_CODE,
      "hello",
      "OTP");
  init_downlink_header(f, (uint32_t)off, 1, 6, 5, 1, 0);
  assert(basis_ui_host_submit(&host, f, (int32_t)off) == 1);
  assert(tf->text_input_applied_writes == prev_applied);
  assert(tf->text_input_sel_start == 2 && tf->text_input_sel_end == 4);

  assert(basis_ui_host_deinit(&host) == 0);
}

static size_t append_insert_child(
    uint8_t *p,
    int32_t parent_id,
    int32_t child_id,
    int32_t index) {
  memset(p, 0, 24);
  put_u16_le(p + 0, BASIS_UI_OP_INSERT_CHILD);
  put_i32_le(p + 4, 24);
  put_i32_le(p + 8, parent_id);
  put_i32_le(p + 12, child_id);
  put_i32_le(p + 16, index);
  return 24;
}

static size_t append_set_box_style_flags(
    uint8_t *p,
    int32_t vid,
    uint32_t bg_rgba,
    int32_t box_flags) {
  memset(p, 0, 56);
  put_u16_le(p + 0, BASIS_UI_OP_SET_BOX_STYLE);
  put_i32_le(p + 4, 56);
  put_i32_le(p + 8, vid);
  put_u32_le(p + 12, bg_rgba);
  put_u32_le(p + 16, 0U);
  put_i32_le(p + 20, BASIS_UI_A11Y_GROUP);
  put_f64_le(p + 24, 0.0);
  put_f64_le(p + 32, 0.0);
  put_f64_le(p + 40, 1.0);
  put_i32_le(p + 48, 0);
  put_i32_le(p + 52, box_flags);
  return 56;
}

static void test_host_box_style_pointer_events_flag(void) {
  basis_ui_host_t host;
  assert(basis_ui_host_init(&host, 1, 1) == BASIS_TEXT_POOL_OK);

  /* Frame 1: create two non-button Box views; view 1 has POINTER_EVENTS, view 2 does not. */
  uint8_t f[320];
  size_t off = 32;
  off += append_create_view(f + off, 1, BASIS_UI_VIEW_BOX);
  off += append_create_view(f + off, 2, BASIS_UI_VIEW_BOX);
  off += append_insert_child(f + off, 0, 1, 0);
  off += append_insert_child(f + off, 0, 2, 1);
  off += append_set_box_style_flags(
      f + off, 1, 0x112233ffU, BASIS_UI_BOX_STYLE_FLAG_POINTER_EVENTS);
  off += append_set_box_style_flags(f + off, 2, 0x445566ffU, 0);
  init_downlink_header(f, (uint32_t)off, 1, 1, 0, 6, BASIS_UI_FLAG_FULL_SYNC);
  assert(basis_ui_host_submit(&host, f, (int32_t)off) == 1);

  const basis_ui_view_t *v1 = basis_ui_host_find_view(&host, 1);
  const basis_ui_view_t *v2 = basis_ui_host_find_view(&host, 2);
  assert(v1 != NULL && v2 != NULL);
  assert(v1->pointer_events == 1);
  assert(v2->pointer_events == 0);

  /* Frame 2: toggle pointer_events and blocks_pointer_events flags on both views. */
  off = 32;
  off += append_set_box_style_flags(
      f + off, 1, 0x112233ffU, BASIS_UI_BOX_STYLE_FLAG_BLOCKS_POINTER_EVENTS);
  off += append_set_box_style_flags(
      f + off, 2, 0x445566ffU, BASIS_UI_BOX_STYLE_FLAG_POINTER_EVENTS);
  init_downlink_header(f, (uint32_t)off, 1, 2, 1, 2, 0);
  assert(basis_ui_host_submit(&host, f, (int32_t)off) == 1);
  assert(v1->pointer_events == 0);
  assert(v1->blocks_pointer_events == 1);
  assert(v2->pointer_events == 1);
  assert(v2->blocks_pointer_events == 0);

  /* Frame 3: unknown flag bit 6 (outside VALID_MASK=63) must reject entire frame and preserve previous state. */
  off = 32;
  off += append_set_box_style_flags(f + off, 1, 0xffffffffU, 64);
  init_downlink_header(f, (uint32_t)off, 1, 3, 2, 1, 0);
  assert(basis_ui_host_submit(&host, f, (int32_t)off) == 0);
  assert(v1->pointer_events == 0);
  assert(v1->blocks_pointer_events == 1);
  assert(v2->pointer_events == 1);

  assert(basis_ui_host_deinit(&host) == 0);
}

static size_t append_remove_child(uint8_t *p, int32_t parent_id, int32_t child_id) {
  memset(p, 0, 16);
  put_u16_le(p + 0, BASIS_UI_OP_REMOVE_CHILD);
  put_i32_le(p + 4, 16);
  put_i32_le(p + 8, parent_id);
  put_i32_le(p + 12, child_id);
  return 16;
}

static size_t append_reorder_children(
    uint8_t *p,
    int32_t parent_id,
    const int32_t *child_ids,
    int32_t count) {
  size_t raw = 16U + (size_t)count * 4U;
  size_t aligned = (raw + 7U) & ~(size_t)7U;
  memset(p, 0, aligned);
  put_u16_le(p + 0, BASIS_UI_OP_REORDER_CHILDREN);
  put_i32_le(p + 4, (int32_t)aligned);
  put_i32_le(p + 8, parent_id);
  put_i32_le(p + 12, count);
  for (int32_t i = 0; i < count; i++) {
    put_i32_le(p + 16U + (size_t)i * 4U, child_ids[i]);
  }
  return aligned;
}

static size_t append_set_nav_overlay_props(
    uint8_t *p,
    int32_t vid,
    int32_t active_page_view_id,
    int32_t nav_flags) {
  memset(p, 0, 32);
  put_u16_le(p + 0, BASIS_UI_OP_SET_NAV_OVERLAY_PROPS);
  put_i32_le(p + 4, 32);
  put_i32_le(p + 8, vid);
  put_i32_le(p + 12, active_page_view_id);
  put_i32_le(p + 16, 0);
  put_i32_le(p + 20, nav_flags);
  put_f64_le(p + 24, 0.0);
  return 32;
}

static void test_host_multi_bottom_sheet_aggregation(void) {
  basis_ui_host_t host;
  assert(basis_ui_host_init(&host, 1, 1) == BASIS_TEXT_POOL_OK);

  int32_t open_iso = BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE | BASIS_UI_NAV_FLAG_SHEET_OPEN;
  int32_t nav_iso = BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE;

  /* Frame 1: Stack(1) with Box(2), BottomSheet(3), BottomSheet(4) both open+isolating,
     plus sibling NavigationStack(20) with active page 21 and inactive page 22. */
  uint8_t f[1024];
  size_t off = 32;
  off += append_create_view(f + off, 1, BASIS_UI_VIEW_STACK);
  off += append_create_view(f + off, 2, BASIS_UI_VIEW_BOX);
  off += append_create_view(f + off, 3, BASIS_UI_VIEW_BOTTOM_SHEET);
  off += append_create_view(f + off, 4, BASIS_UI_VIEW_BOTTOM_SHEET);
  off += append_create_view(f + off, 20, BASIS_UI_VIEW_NAVIGATION_STACK);
  off += append_create_view(f + off, 21, BASIS_UI_VIEW_BOX);
  off += append_create_view(f + off, 22, BASIS_UI_VIEW_BOX);
  off += append_insert_child(f + off, 0, 1, 0);
  off += append_insert_child(f + off, 1, 2, 0);
  off += append_insert_child(f + off, 1, 3, 1);
  off += append_insert_child(f + off, 1, 4, 2);
  off += append_insert_child(f + off, 0, 20, 1);
  off += append_insert_child(f + off, 20, 21, 0);
  off += append_insert_child(f + off, 20, 22, 1);
  off += append_set_nav_overlay_props(f + off, 3, 0, open_iso);
  off += append_set_nav_overlay_props(f + off, 4, 0, open_iso);
  off += append_set_nav_overlay_props(f + off, 20, 21, nav_iso);
  init_downlink_header(f, (uint32_t)off, 1, 1, 0, 17, BASIS_UI_FLAG_FULL_SYNC);
  assert(basis_ui_host_submit(&host, f, (int32_t)off) == 1);

  assert(basis_ui_host_find_view(&host, 2)->a11y_isolated == 1);
  assert(basis_ui_host_find_view(&host, 3)->a11y_isolated == 0);
  assert(basis_ui_host_find_view(&host, 4)->a11y_isolated == 0);
  assert(basis_ui_host_find_view(&host, 21)->a11y_isolated == 0);
  assert(basis_ui_host_find_view(&host, 22)->a11y_isolated == 1);

  /* Frame 2: Close sheet 3 while sheet 4 stays open -> sibling 2 stays isolated, sheet 3 isolated, sheet 4 open. */
  off = 32;
  off += append_set_nav_overlay_props(f + off, 3, 0, 0);
  init_downlink_header(f, (uint32_t)off, 1, 2, 1, 1, 0);
  assert(basis_ui_host_submit(&host, f, (int32_t)off) == 1);
  assert(basis_ui_host_find_view(&host, 2)->a11y_isolated == 1);
  assert(basis_ui_host_find_view(&host, 3)->a11y_isolated == 1);
  assert(basis_ui_host_find_view(&host, 4)->a11y_isolated == 0);

  /* Frame 3: Reopen sheet 3 and dynamically InsertChild new Box(5) -> Box(5) immediately isolated! */
  off = 32;
  off += append_create_view(f + off, 5, BASIS_UI_VIEW_BOX);
  off += append_insert_child(f + off, 1, 5, 1);
  off += append_set_nav_overlay_props(f + off, 3, 0, open_iso);
  init_downlink_header(f, (uint32_t)off, 1, 3, 2, 3, 0);
  assert(basis_ui_host_submit(&host, f, (int32_t)off) == 1);
  assert(basis_ui_host_find_view(&host, 2)->a11y_isolated == 1);
  assert(basis_ui_host_find_view(&host, 5)->a11y_isolated == 1);
  assert(basis_ui_host_find_view(&host, 3)->a11y_isolated == 0);
  assert(basis_ui_host_find_view(&host, 4)->a11y_isolated == 0);

  /* Frame 4: ReorderChildren under Stack(1) preserves isolation invariant. */
  off = 32;
  const int32_t reordered[4] = {4, 5, 3, 2};
  off += append_reorder_children(f + off, 1, reordered, 4);
  init_downlink_header(f, (uint32_t)off, 1, 4, 3, 1, 0);
  assert(basis_ui_host_submit(&host, f, (int32_t)off) == 1);
  assert(basis_ui_host_find_view(&host, 2)->a11y_isolated == 1);
  assert(basis_ui_host_find_view(&host, 5)->a11y_isolated == 1);
  assert(basis_ui_host_find_view(&host, 3)->a11y_isolated == 0);
  assert(basis_ui_host_find_view(&host, 4)->a11y_isolated == 0);

  /* Frame 5: RemoveChild open sheet 3 -> sheet 4 still open so 2 & 5 stay isolated; detached 3 is un-isolated. */
  off = 32;
  off += append_remove_child(f + off, 1, 3);
  init_downlink_header(f, (uint32_t)off, 1, 5, 4, 1, 0);
  assert(basis_ui_host_submit(&host, f, (int32_t)off) == 1);
  assert(basis_ui_host_find_view(&host, 2)->a11y_isolated == 1);
  assert(basis_ui_host_find_view(&host, 5)->a11y_isolated == 1);
  assert(basis_ui_host_find_view(&host, 3)->a11y_isolated == 0);
  assert(basis_ui_host_find_view(&host, 4)->a11y_isolated == 0);

  /* Frame 6: Direct DestroyView of remaining open sheet 4 (without RemoveChild) -> 2 & 5 immediately un-isolated! */
  off = 32;
  off += append_destroy_view(f + off, 4);
  init_downlink_header(f, (uint32_t)off, 1, 6, 5, 1, 0);
  assert(basis_ui_host_submit(&host, f, (int32_t)off) == 1);
  assert(basis_ui_host_find_view(&host, 4) == NULL);
  assert(basis_ui_host_find_view(&host, 2)->a11y_isolated == 0);
  assert(basis_ui_host_find_view(&host, 5)->a11y_isolated == 0);
  /* NavigationStack isolation untouched throughout. */
  assert(basis_ui_host_find_view(&host, 21)->a11y_isolated == 0);
  assert(basis_ui_host_find_view(&host, 22)->a11y_isolated == 1);

  assert(basis_ui_host_deinit(&host) == 0);
}

static void test_host_modal_dialog_and_sheet_multipage_isolation(void) {
  basis_ui_host_t host;
  assert(basis_ui_host_init(&host, 1, 1) == BASIS_TEXT_POOL_OK);

  int32_t sheet_open_iso = BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE | BASIS_UI_NAV_FLAG_SHEET_OPEN;
  int32_t modal_iso = BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE;
  int32_t restore_flag = BASIS_UI_NAV_FLAG_RESTORE_FOCUS;

  /* Frame 1: Stack(1) with Box(2), BottomSheet(3) with 2 pages (31 inactive, 32 active),
     ModalDialog(4) with page 41 (closed initially). */
  uint8_t f[1024];
  size_t off = 32;
  off += append_create_view(f + off, 1, BASIS_UI_VIEW_STACK);
  off += append_create_view(f + off, 2, BASIS_UI_VIEW_BOX);
  off += append_create_view(f + off, 3, BASIS_UI_VIEW_BOTTOM_SHEET);
  off += append_create_view(f + off, 31, BASIS_UI_VIEW_COLUMN);
  off += append_create_view(f + off, 32, BASIS_UI_VIEW_COLUMN);
  off += append_create_view(f + off, 4, BASIS_UI_VIEW_MODAL_DIALOG);
  off += append_create_view(f + off, 5, BASIS_UI_VIEW_MODAL_DIALOG);
  off += append_create_view(f + off, 41, BASIS_UI_VIEW_STACK);
  off += append_create_view(f + off, 51, BASIS_UI_VIEW_STACK);
  off += append_insert_child(f + off, 0, 1, 0);
  off += append_insert_child(f + off, 1, 2, 0);
  off += append_insert_child(f + off, 1, 3, 1);
  off += append_insert_child(f + off, 3, 31, 0);
  off += append_insert_child(f + off, 3, 32, 1);
  off += append_insert_child(f + off, 1, 4, 2);
  off += append_insert_child(f + off, 1, 5, 3);
  off += append_insert_child(f + off, 4, 41, 0);
  off += append_insert_child(f + off, 5, 51, 0);
  off += append_set_nav_overlay_props(f + off, 3, 32, sheet_open_iso);
  off += append_set_nav_overlay_props(f + off, 4, 0, 0);
  off += append_set_nav_overlay_props(f + off, 5, 0, 0);
  init_downlink_header(f, (uint32_t)off, 1, 1, 0, 21, BASIS_UI_FLAG_FULL_SYNC);
  assert(basis_ui_host_submit(&host, f, (int32_t)off) == 1);

  /* Sheet level: Box(2) & closed modals isolated; sheet(3) open; sheet page 31 isolated, 32 active. */
  assert(basis_ui_host_find_view(&host, 2)->a11y_isolated == 1);
  assert(basis_ui_host_find_view(&host, 3)->a11y_isolated == 0);
  assert(basis_ui_host_find_view(&host, 4)->a11y_isolated == 1);
  assert(basis_ui_host_find_view(&host, 5)->a11y_isolated == 1);
  assert(basis_ui_host_find_view(&host, 31)->a11y_isolated == 1);
  assert(basis_ui_host_find_view(&host, 32)->a11y_isolated == 0);

  /* Frame 2: Open ModalDialog(4) -> isolates Box(2), open BottomSheet(3), and closed ModalDialog(5)! */
  off = 32;
  off += append_set_nav_overlay_props(f + off, 4, 41, modal_iso);
  init_downlink_header(f, (uint32_t)off, 1, 2, 1, 1, 0);
  assert(basis_ui_host_submit(&host, f, (int32_t)off) == 1);
  assert(basis_ui_host_find_view(&host, 2)->a11y_isolated == 1);
  assert(basis_ui_host_find_view(&host, 3)->a11y_isolated == 1);
  assert(basis_ui_host_find_view(&host, 4)->a11y_isolated == 0);
  assert(basis_ui_host_find_view(&host, 5)->a11y_isolated == 1);

  /* Frame 3: Open topmost ModalDialog(5) -> isolates lower ModalDialog(4) and BottomSheet(3)! */
  off = 32;
  off += append_set_nav_overlay_props(f + off, 5, 51, modal_iso);
  init_downlink_header(f, (uint32_t)off, 1, 3, 2, 1, 0);
  assert(basis_ui_host_submit(&host, f, (int32_t)off) == 1);
  assert(basis_ui_host_find_view(&host, 2)->a11y_isolated == 1);
  assert(basis_ui_host_find_view(&host, 3)->a11y_isolated == 1);
  assert(basis_ui_host_find_view(&host, 4)->a11y_isolated == 1);
  assert(basis_ui_host_find_view(&host, 5)->a11y_isolated == 0);

  /* Frame 4: Close ModalDialog(5) with restore_focus -> falls back to ModalDialog(4)! */
  off = 32;
  off += append_set_nav_overlay_props(f + off, 5, 0, restore_flag);
  init_downlink_header(f, (uint32_t)off, 1, 4, 3, 1, 0);
  assert(basis_ui_host_submit(&host, f, (int32_t)off) == 1);
  assert(basis_ui_host_find_view(&host, 5)->focus_restore_count == 1);
  assert(basis_ui_host_find_view(&host, 4)->a11y_isolated == 0);
  assert(basis_ui_host_find_view(&host, 3)->a11y_isolated == 1);

  /* Frame 5: Close ModalDialog(4) with restore_focus -> falls back to open BottomSheet(3)! */
  off = 32;
  off += append_set_nav_overlay_props(f + off, 4, 0, restore_flag);
  init_downlink_header(f, (uint32_t)off, 1, 5, 4, 1, 0);
  assert(basis_ui_host_submit(&host, f, (int32_t)off) == 1);
  assert(basis_ui_host_find_view(&host, 4)->focus_restore_count == 1);
  assert(basis_ui_host_find_view(&host, 3)->a11y_isolated == 0);
  assert(basis_ui_host_find_view(&host, 2)->a11y_isolated == 1);

  assert(basis_ui_host_deinit(&host) == 0);
}

static int rt_utf16_equals_ascii(const uint16_t *u16, int32_t len, const char *ascii) {
  size_t slen = strlen(ascii);
  if ((size_t)len != slen) {
    return 0;
  }
  for (size_t i = 0; i < slen; i++) {
    if (u16[i] != (uint16_t)(unsigned char)ascii[i]) {
      return 0;
    }
  }
  return 1;
}

static void test_abi_reconnect_ext(void) {
  assert(basis_ui_select_root(BASIS_UI_ROOT_NAV_CANVAS_GOLDEN) == 1);
  int32_t inst = basis_ui_mount(1, 390.0, 600.0, 2.0, 0, 20.0, 0.0, 16.0, 0.0);
  assert(inst > 0);
  basis_ui_host_t host1;
  assert(basis_ui_host_init(&host1, 1, 1) == BASIS_TEXT_POOL_OK);
  assert(basis_ui_host_tick(&host1, inst) == 1);

  const basis_ui_view_t *status1 = basis_ui_host_find_by_a11y_label(&host1, "Env Status Bar");
  assert(status1 != NULL);
  assert(rt_utf16_equals_ascii(status1->text, status1->text_len, "Env:Light FS:1.0 KB:0 SA:20/16 Q:"));
  assert(fabs(status1->font_size - 14.0) < 0.001);

  /* Invalid keyboard_inset / font_scale rejected without corrupting live instance or host1. */
  assert(basis_ui_reconnect_ext(inst, 2, 600.0, 390.0, 2.0, 1, 0.0, 44.0, 21.0, 44.0, -1.0, 1.5) == 0);
  assert(basis_ui_reconnect_ext(inst, 2, 600.0, 390.0, 2.0, 1, 0.0, 44.0, 21.0, 44.0, NAN, 1.5) == 0);
  assert(basis_ui_reconnect_ext(inst, 2, 600.0, 390.0, 2.0, 1, 0.0, 44.0, 21.0, 44.0, 140.0, 0.0) == 0);
  assert(basis_ui_reconnect_ext(inst, 2, 600.0, 390.0, 2.0, 1, 0.0, 44.0, 21.0, 44.0, 140.0, -1.0) == 0);
  assert(basis_ui_reconnect_ext(inst, 2, 600.0, 390.0, 2.0, 1, 0.0, 44.0, 21.0, 44.0, 140.0, NAN) == 0);
  assert(basis_ui_reconnect_ext(inst, 2, 600.0, 390.0, 2.0, 1, 0.0, 44.0, 21.0, 44.0, 140.0, 99.0) == 0);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_HOST_GEN) == 1);

  /* Valid extended reconnect with keyboard_inset=140.0 and font_scale=1.5 drains old pool cleanly. */
  assert(basis_ui_host_reconnect_ext(
             &host1, inst, 2, 600.0, 390.0, 2.0, 1, 0.0, 44.0, 21.0, 44.0, 140.0, 1.5) == 1);
  assert(basis_text_pool_is_clean(&host1.pool) && host1.view_count == 0U);
  assert(host1.destroyed_text_objs == host1.pool.alloc_count);
  assert(basis_ui_host_deinit(&host1) == 0);

  basis_ui_host_t host2;
  assert(basis_ui_host_init(&host2, 2, 5000) == BASIS_TEXT_POOL_OK);
  assert(basis_ui_host_tick(&host2, inst) == 1);
  const basis_ui_view_t *status2 = basis_ui_host_find_by_a11y_label(&host2, "Env Status Bar");
  assert(status2 != NULL);
  assert(rt_utf16_equals_ascii(status2->text, status2->text_len, "Env:Dark FS:1.5 KB:140 SA:0/21 Q:"));
  assert(fabs(status2->font_size - 21.0) < 0.001);
  for (size_t i = 0; i < host2.view_count; i++) {
    const basis_ui_view_t *v = host2.views[i];
    if (v->has_shaped_text && v->shaped_text_id > 0) {
      assert(v->shaped_text_id >= 5000);
      assert(basis_text_pool_is_live(&host2.pool, v->shaped_text_id));
    }
  }

  /* Strict clean teardown. */
  basis_ui_host_destroy_views(&host2);
  basis_ui_install(basis_ui_host_callbacks(&host2));
  assert(basis_ui_dispose(inst) == 1);
  basis_ui_install((BasisUiCallbacks){0});
  assert(basis_text_pool_is_clean(&host2.pool) && host2.view_count == 0U);
  assert(host2.destroyed_text_objs == host2.pool.alloc_count);
  assert(basis_ui_host_deinit(&host2) == 0);
  assert(basis_ui_select_root(BASIS_UI_ROOT_SHOWCASE) == 1);
}

typedef struct bad_measure_ctx {
  int32_t allocs;
  int32_t releases;
} bad_measure_ctx_t;

static BasisUiMeasureResult bad_measure_cb(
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
  (void)utf16; (void)utf16_len; (void)font_size; (void)has_max_width; (void)max_width;
  (void)font_weight; (void)text_align; (void)max_lines; (void)ellipsis;
  bad_measure_ctx_t *m = (bad_measure_ctx_t *)ctx;
  m->allocs += 1;
  BasisUiMeasureResult r;
  r.id = m->allocs;
  r.width = NAN; /* invalid NaN width must cause stub.c to release r.id immediately */
  r.height = 16.0;
  r.first_baseline = 12.0;
  r.last_baseline = 12.0;
  r.line_count = 1;
  return r;
}

static void bad_release_cb(void *ctx, int32_t id) {
  (void)id;
  bad_measure_ctx_t *m = (bad_measure_ctx_t *)ctx;
  m->releases += 1;
}

static int32_t bad_submit_cb(void *ctx, const uint8_t *frame, int32_t frame_len) {
  (void)ctx; (void)frame; (void)frame_len;
  return 1;
}

static void test_abi_invalid_measure_auto_releases(void) {
  bad_measure_ctx_t m = {0, 0};
  int32_t inst = basis_ui_mount(1, 390.0, 844.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
  assert(inst > 0);
  BasisUiCallbacks cb;
  cb.context = &m;
  cb.measure = bad_measure_cb;
  cb.release = bad_release_cb;
  cb.submit = bad_submit_cb;
  basis_ui_install(cb);
  assert(basis_ui_flush(inst) == 0);
  assert(m.allocs > 0 && m.releases == m.allocs);
  assert(basis_ui_dispose(inst) == 1);
  basis_ui_install((BasisUiCallbacks){0});
}

static void test_abi_borrow_and_direct_dispose(void) {
  basis_ui_host_t host;
  assert(basis_ui_host_init(&host, 1, 1) == BASIS_TEXT_POOL_OK);

  /* Invalid mount args rejected. */
  assert(basis_ui_mount(1, 0.0, 844.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0) == 0);
  assert(basis_ui_mount(1, 390.0, 844.0, 2.0, 2, 0.0, 0.0, 0.0, 0.0) == 0);
  assert(basis_ui_mount(1, 390.0, 844.0, 2.0, 0, -1.0, 0.0, 0.0, 0.0) == 0);
  assert(basis_ui_mount(1, NAN, 844.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0) == 0);

  int32_t inst = basis_ui_mount(1, 390.0, 844.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
  assert(inst > 0);
  assert(basis_ui_host_tick(&host, inst) == 1);

  /* Verify #borrow(event) RC stays 1 and caller can zero/free immediately before flush. */
  const basis_ui_view_t *btn = basis_ui_host_find_by_a11y_label(&host, "Increment");
  assert(btn != NULL);
  basis_ui_uplink_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.host_gen = 1;
  ev.event_seq = 1;
  ev.view_id = btn->view_id;
  ev.kind = BASIS_UI_UPLINK_PRESS;
  uint8_t wire[64];
  size_t wire_len = 0;
  assert(basis_ui_wire_encode_event(&ev, wire, sizeof(wire), &wire_len) == BASIS_UI_WIRE_OK);

  moonbit_bytes_t mb = moonbit_make_bytes_raw((int32_t)wire_len);
  memcpy(mb, wire, wire_len);
  /* Mismatched length rejected and RC unchanged. */
  assert(basis_ui_enqueue_event(inst, mb, (int32_t)wire_len - 1) == 0);
  assert(Moonbit_rc_count(Moonbit_object_header(mb)) == 1);
  /* Valid borrowed enqueue leaves RC == 1; zeroing + decref before flush must succeed. */
  assert(basis_ui_enqueue_event(inst, mb, (int32_t)wire_len) == 1);
  assert(Moonbit_rc_count(Moonbit_object_header(mb)) == 1);
  memset(mb, 0, wire_len);
  moonbit_decref(mb);

  assert(basis_ui_host_tick(&host, inst) == 1);
  const basis_ui_view_t *title = basis_ui_host_find_by_a11y_label(&host, "Counter Title");
  assert(title != NULL && title->text_len == 8); /* "Count: 1" */

  /* Direct teardown without next frame must cleanly drain both host and MoonBit runtime. */
  basis_ui_host_destroy_views(&host);
  basis_ui_install(basis_ui_host_callbacks(&host));
  assert(basis_ui_dispose(inst) == 1);
  basis_ui_install((BasisUiCallbacks){0});
  assert(basis_text_pool_is_clean(&host.pool));
  assert(host.destroyed_text_objs == host.pool.alloc_count);
  assert(basis_ui_host_deinit(&host) == 0);
}

static void write_golden_step(
    FILE *fp,
    int *first_step,
    const char *step_name,
    const basis_ui_host_t *host,
    int32_t inst,
    int32_t accepted) {
  if (!*first_step) {
    fputs(",\n", fp);
  }
  *first_step = 0;
  basis_ui_host_write_step_json(
      fp,
      step_name,
      host,
      accepted,
      basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_LAYOUT_SOLVES),
      basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_TEXT_MEASURES),
      basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_OPS),
      basis_ui_stat(inst, BASIS_UI_STAT_STALE_IMAGE_EVENTS_IGNORED));
}

static void run_showcase_15_steps(const char *golden_out_path) {
  FILE *fp = NULL;
  if (golden_out_path != NULL) {
    fp = fopen(golden_out_path, "wb");
    assert(fp != NULL);
  }

  /* Buffer steps into temporary stream so header booleans come first cleanly. */
  FILE *steps_fp = tmpfile();
  assert(steps_fp != NULL);
  int first_step = 1;

  /* Step 1: initial_mount */
  assert(basis_ui_select_root(BASIS_UI_ROOT_SHOWCASE) == 1);
  int32_t inst = basis_ui_mount(1, 390.0, 844.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
  assert(inst > 0);
  basis_ui_host_t host;
  assert(basis_ui_host_init(&host, 1, 1) == BASIS_TEXT_POOL_OK);

  int32_t ok1 = basis_ui_host_tick(&host, inst);
  assert(ok1 == 1);
  write_golden_step(steps_fp, &first_step, "initial_mount", &host, inst, ok1);

  /* Step 2: idle_frame (0 layout solves, 0 text measures, 0 ops) */
  int32_t ok2 = basis_ui_host_tick(&host, inst);
  assert(ok2 == 1);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_LAYOUT_SOLVES) == 0);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_TEXT_MEASURES) == 0);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_OPS) == 0);
  write_golden_step(steps_fp, &first_step, "idle_frame", &host, inst, ok2);

  /* Step 3: toggle_color (pure visual: 0 layout solves, 0 text measures, 1 op) */
  const basis_ui_view_t *btn_color = basis_ui_host_find_by_a11y_label(&host, "Toggle Color");
  assert(btn_color != NULL);
  assert(basis_ui_host_enqueue_press(&host, inst, btn_color->view_id) == 1);
  int32_t ok3 = basis_ui_host_tick(&host, inst);
  assert(ok3 == 1);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_LAYOUT_SOLVES) == 0);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_TEXT_MEASURES) == 0);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_OPS) == 1);
  write_golden_step(steps_fp, &first_step, "toggle_color", &host, inst, ok3);

  /* Step 4: increment_count */
  const basis_ui_view_t *btn_inc = basis_ui_host_find_by_a11y_label(&host, "Increment");
  assert(btn_inc != NULL);
  int32_t btn_inc_id = btn_inc->view_id;
  assert(basis_ui_host_enqueue_press(&host, inst, btn_inc_id) == 1);
  int32_t ok4 = basis_ui_host_tick(&host, inst);
  assert(ok4 == 1);
  write_golden_step(steps_fp, &first_step, "increment_count", &host, inst, ok4);

  /* Step 5: stale_image_ignored */
  const basis_ui_view_t *avatar = basis_ui_host_find_by_a11y_label(&host, "User Avatar");
  assert(avatar != NULL);
  int32_t avatar_id = avatar->view_id;
  int32_t avatar_req = avatar->image_request_id;
  assert(basis_ui_host_enqueue_image_loaded(&host, inst, avatar_id, avatar_req + 99, 500.0, 500.0) == 1);
  int32_t ok5 = basis_ui_host_tick(&host, inst);
  assert(ok5 == 1);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_STALE_IMAGE_EVENTS_IGNORED) == 1);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_OPS) == 0);
  write_golden_step(steps_fp, &first_step, "stale_image_ignored", &host, inst, ok5);

  /* Step 6: avatar_image_loaded (48x48 intrinsic size backfill) */
  assert(basis_ui_host_enqueue_image_loaded(&host, inst, avatar_id, avatar_req, 48.0, 48.0) == 1);
  int32_t ok6 = basis_ui_host_tick(&host, inst);
  assert(ok6 == 1);
  write_golden_step(steps_fp, &first_step, "avatar_image_loaded", &host, inst, ok6);

  /* Step 7: show_details */
  const basis_ui_view_t *btn_details = basis_ui_host_find_by_a11y_label(&host, "Toggle Details");
  assert(btn_details != NULL);
  int32_t btn_details_id = btn_details->view_id;
  assert(basis_ui_host_enqueue_press(&host, inst, btn_details_id) == 1);
  int32_t ok7 = basis_ui_host_tick(&host, inst);
  assert(ok7 == 1);
  write_golden_step(steps_fp, &first_step, "show_details", &host, inst, ok7);

  /* Step 8: ping_details */
  const basis_ui_view_t *btn_ping = basis_ui_host_find_by_a11y_label(&host, "Ping Details");
  assert(btn_ping != NULL);
  assert(basis_ui_host_enqueue_press(&host, inst, btn_ping->view_id) == 1);
  int32_t ok8 = basis_ui_host_tick(&host, inst);
  assert(ok8 == 1);
  write_golden_step(steps_fp, &first_step, "ping_details", &host, inst, ok8);

  /* Step 9: hide_details */
  assert(basis_ui_host_enqueue_press(&host, inst, btn_details_id) == 1);
  int32_t ok9 = basis_ui_host_tick(&host, inst);
  assert(ok9 == 1);
  write_golden_step(steps_fp, &first_step, "hide_details", &host, inst, ok9);

  /* Step 10: reshow_details */
  assert(basis_ui_host_enqueue_press(&host, inst, btn_details_id) == 1);
  int32_t ok10 = basis_ui_host_tick(&host, inst);
  assert(ok10 == 1);
  write_golden_step(steps_fp, &first_step, "reshow_details", &host, inst, ok10);

  /* Step 11: env_dark_safe_area */
  assert(basis_ui_host_enqueue_environment(
             &host, inst, 1, 390.0, 844.0, 2.0, 47.0, 0.0, 34.0, 0.0) == 1);
  int32_t ok11 = basis_ui_host_tick(&host, inst);
  assert(ok11 == 1);
  write_golden_step(steps_fp, &first_step, "env_dark_safe_area", &host, inst, ok11);

  /* Step 12: reject_increment */
  host.reject_next = 1;
  assert(basis_ui_host_enqueue_press(&host, inst, btn_inc_id) == 1);
  int32_t ok12 = basis_ui_host_tick(&host, inst);
  assert(ok12 == 0);
  write_golden_step(steps_fp, &first_step, "reject_increment", &host, inst, ok12);

  /* Step 13: resync_after_reject */
  int32_t ok13 = basis_ui_host_tick(&host, inst);
  assert(ok13 == 1);
  write_golden_step(steps_fp, &first_step, "resync_after_reject", &host, inst, ok13);

  /* Step 14: reconnect_host2 (drain old pool strictly before creating/touching host2) */
  basis_ui_host_destroy_views(&host);
  basis_ui_install(basis_ui_host_callbacks(&host));
  int32_t reconnected =
      basis_ui_reconnect(inst, 2, 430.0, 932.0, 3.0, 1, 59.0, 0.0, 34.0, 0.0);
  basis_ui_install((BasisUiCallbacks){0});
  assert(reconnected == 1);
  int old_pool_clean = basis_text_pool_is_clean(&host.pool) && host.view_count == 0;
  assert(old_pool_clean == 1);
  assert(host.destroyed_text_objs == host.pool.alloc_count);

  basis_ui_host_t host2;
  assert(basis_ui_host_init(&host2, 2, 5000) == BASIS_TEXT_POOL_OK);
  int32_t ok14 = basis_ui_host_tick(&host2, inst);
  assert(ok14 == 1);
  /* Verify every text view on host2 uses a fresh host2 pool ID >= 5000 (0 old handles). */
  for (size_t i = 0; i < host2.view_count; i++) {
    const basis_ui_view_t *v = host2.views[i];
    if (v->has_shaped_text) {
      assert(v->shaped_text_id >= 5000);
      assert(basis_text_pool_is_live(&host2.pool, v->shaped_text_id));
    }
  }
  write_golden_step(steps_fp, &first_step, "reconnect_host2", &host2, inst, ok14);

  /* Step 15: dispose_clean (direct teardown without next frame) */
  int32_t stale_final = basis_ui_stat(inst, BASIS_UI_STAT_STALE_IMAGE_EVENTS_IGNORED);
  basis_ui_host_destroy_views(&host2);
  basis_ui_install(basis_ui_host_callbacks(&host2));
  int32_t app_clean = basis_ui_dispose(inst);
  basis_ui_install((BasisUiCallbacks){0});
  assert(app_clean == 1);
  int new_pool_clean = basis_text_pool_is_clean(&host2.pool) && host2.view_count == 0;
  assert(new_pool_clean == 1);
  assert(host2.destroyed_text_objs == host2.pool.alloc_count);

  fputs(",\n", steps_fp);
  basis_ui_host_write_step_json(
      steps_fp, "dispose_clean", &host2, app_clean, 0, 0, 0, stale_final);

  if (fp != NULL) {
    fprintf(
        fp,
        "{\"final_app_clean\":%s,\"final_old_pool_clean\":%s,\"final_new_pool_clean\":%s,\"steps\":[\n",
        app_clean ? "true" : "false",
        old_pool_clean ? "true" : "false",
        new_pool_clean ? "true" : "false");
    rewind(steps_fp);
    char chunk[4096];
    size_t n;
    while ((n = fread(chunk, 1, sizeof(chunk), steps_fp)) > 0) {
      assert(fwrite(chunk, 1, n, fp) == n);
    }
    fputs("\n]}", fp);
    fclose(fp);
  }

  fclose(steps_fp);
  assert(basis_ui_host_deinit(&host) == 0);
  assert(basis_ui_host_deinit(&host2) == 0);
}

static void test_select_root_and_diagnostics(void) {
  /* Invalid root_kind rejected without clobbering the active root. */
  assert(basis_ui_select_root(BASIS_UI_ROOT_ENDURANCE_COMPOSITE) == 1);
  assert(basis_ui_select_root(BASIS_UI_ROOT_MEDIA_FORMS) == 1);
  assert(basis_ui_select_root(BASIS_UI_ROOT_MODAL_SHEET_INTERACTIVE) == 1);
  assert(basis_ui_select_root(BASIS_UI_ROOT_SHOWCASE) == 1);
  assert(basis_ui_select_root(-1) == 0);
  assert(basis_ui_select_root(7) == 0);
  assert(basis_ui_select_root(99) == 0);

  int32_t inst = basis_ui_mount(1, 390.0, 844.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
  assert(inst > 0);
  basis_ui_host_t host;
  assert(basis_ui_host_init(&host, 1, 1) == BASIS_TEXT_POOL_OK);
  assert(basis_ui_host_tick(&host, inst) == 1);
  /* Still showcase_card_root ("Counter Title" present). */
  assert(basis_ui_host_find_by_a11y_label(&host, "Counter Title") != NULL);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_SCOPES) > 0);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_LAYOUT_NODES) > 0);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_VL_MOUNTED_ROWS) == 0);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_VL_PINNED_ROWS) == 0);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_VL_DEPARTING_ROWS) == 0);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_STALE_TEXT_WRITES_IGNORED) == 0);
  assert(basis_ui_stat(inst, 999) == -1);
  assert(basis_ui_stat(999999, BASIS_UI_STAT_ACTIVE_SCOPES) == -1);

  basis_ui_host_destroy_views(&host);
  basis_ui_install(basis_ui_host_callbacks(&host));
  assert(basis_ui_dispose(inst) == 1);
  basis_ui_install((BasisUiCallbacks){0});
  assert(basis_text_pool_is_clean(&host.pool));
  assert(basis_ui_host_deinit(&host) == 0);
}

static void run_list_editor_18_steps(const char *golden_out_path) {
  FILE *fp = NULL;
  if (golden_out_path != NULL) {
    fp = fopen(golden_out_path, "wb");
    assert(fp != NULL);
  }
  FILE *steps_fp = tmpfile();
  assert(steps_fp != NULL);
  int first_step = 1;

  assert(basis_ui_select_root(BASIS_UI_ROOT_LIST_EDITOR_GOLDEN) == 1);
  int32_t inst = basis_ui_mount(1, 390.0, 600.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
  assert(inst > 0);
  basis_ui_host_t host1;
  assert(basis_ui_host_init(&host1, 1, 1) == BASIS_TEXT_POOL_OK);

  /* Step 1: initial_mount */
  int32_t ok1 = basis_ui_host_tick(&host1, inst);
  assert(ok1 == 1);
  assert(host1.view_count < 160U);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_VL_MOUNTED_ROWS) <= 14);
  write_golden_step(steps_fp, &first_step, "initial_mount", &host1, inst, ok1);

  /* Step 2: idle_frame */
  int32_t ok2 = basis_ui_host_tick(&host1, inst);
  assert(ok2 == 1);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_LAYOUT_SOLVES) == 0);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_TEXT_MEASURES) == 0);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_OPS) == 0);
  write_golden_step(steps_fp, &first_step, "idle_frame", &host1, inst, ok2);

  const basis_ui_view_t *vl = basis_ui_host_find_by_a11y_label(&host1, "Main Virtual List");
  const basis_ui_view_t *inp1 = basis_ui_host_find_by_a11y_label(&host1, "Input 1");
  const basis_ui_view_t *btn_swap = basis_ui_host_find_by_a11y_label(&host1, "Btn Reorder Top");
  const basis_ui_view_t *btn_grow = basis_ui_host_find_by_a11y_label(&host1, "Btn Grow Row 0");
  const basis_ui_view_t *btn_ext = basis_ui_host_find_by_a11y_label(&host1, "Btn External Write");
  const basis_ui_view_t *btn_head = basis_ui_host_find_by_a11y_label(&host1, "Btn Head Insert");
  assert(vl != NULL && inp1 != NULL && btn_swap != NULL &&
         btn_grow != NULL && btn_ext != NULL && btn_head != NULL);
  int32_t vl_id = vl->view_id;
  int32_t inp1_id = inp1->view_id;
  int32_t btn_swap_id = btn_swap->view_id;
  int32_t btn_grow_id = btn_grow->view_id;
  int32_t btn_ext_id = btn_ext->view_id;
  int32_t btn_head_id = btn_head->view_id;

  /* Step 3: pinyin_composing_start ("你好ni'hao", marked=[2, 8], v=1) */
  assert(basis_ui_host_enqueue_text_input_snapshot_utf8(
             &host1, inst, inp1_id, "\xe4\xbd\xa0\xe5\xa5\xbdni'hao", 8, 8, 2, 8, 1) == 1);
  int32_t ok3 = basis_ui_host_tick(&host1, inst);
  assert(ok3 == 1);
  write_golden_step(steps_fp, &first_step, "pinyin_composing_start", &host1, inst, ok3);

  /* Step 4: reorder_while_composing */
  assert(basis_ui_host_enqueue_press(&host1, inst, btn_swap_id) == 1);
  int32_t ok4 = basis_ui_host_tick(&host1, inst);
  assert(ok4 == 1);
  write_golden_step(steps_fp, &first_step, "reorder_while_composing", &host1, inst, ok4);

  /* Step 5: grow_row0_above_composing */
  assert(basis_ui_host_enqueue_press(&host1, inst, btn_grow_id) == 1);
  int32_t ok5 = basis_ui_host_tick(&host1, inst);
  assert(ok5 == 1);
  write_golden_step(steps_fp, &first_step, "grow_row0_above_composing", &host1, inst, ok5);

  /* Step 6: external_write_while_composing */
  assert(basis_ui_host_enqueue_press(&host1, inst, btn_ext_id) == 1);
  int32_t ok6 = basis_ui_host_tick(&host1, inst);
  assert(ok6 == 1);
  write_golden_step(steps_fp, &first_step, "external_write_while_composing", &host1, inst, ok6);

  /* Step 7: scroll_offscreen_pinned (y = 4000.0) */
  assert(basis_ui_host_enqueue_scroll(&host1, inst, vl_id, 0.0, 4000.0, 0.0, 0.0, 1, 0) == 1);
  int32_t ok7 = basis_ui_host_tick(&host1, inst);
  assert(ok7 == 1);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_VL_PINNED_ROWS) == 1);
  assert(basis_ui_host_find_view(&host1, inp1_id) != NULL);
  write_golden_step(steps_fp, &first_step, "scroll_offscreen_pinned", &host1, inst, ok7);

  /* Step 8: head_insert_anchor_compensate */
  assert(basis_ui_host_enqueue_press(&host1, inst, btn_head_id) == 1);
  int32_t ok8 = basis_ui_host_tick(&host1, inst);
  assert(ok8 == 1);
  const basis_ui_view_t *vl_after_head = basis_ui_host_find_view(&host1, vl_id);
  assert(vl_after_head != NULL && vl_after_head->scroll_offset_y > 4000.0);
  write_golden_step(steps_fp, &first_step, "head_insert_anchor_compensate", &host1, inst, ok8);

  /* Step 9: scroll_back_to_top (y = 0.0) */
  assert(basis_ui_host_enqueue_scroll(&host1, inst, vl_id, 0.0, 0.0, 0.0, 0.0, 0, 0) == 1);
  int32_t ok9 = basis_ui_host_tick(&host1, inst);
  assert(ok9 == 1);
  const basis_ui_view_t *inp1_back = basis_ui_host_find_view(&host1, inp1_id);
  assert(inp1_back != NULL && inp1_back->text_input_marked_start == 2 &&
         inp1_back->text_input_marked_end == 8 && inp1_back->text_input_focused == 1);
  write_golden_step(steps_fp, &first_step, "scroll_back_to_top", &host1, inst, ok9);

  /* Step 10: pinyin_commit_discard_stale ("你好世界", v=2) */
  assert(basis_ui_host_enqueue_text_input_snapshot_utf8(
             &host1, inst, inp1_id, "\xe4\xbd\xa0\xe5\xa5\xbd\xe4\xb8\x96\xe7\x95\x8c", 4, 4, -1, -1, 1) == 1);
  int32_t ok10 = basis_ui_host_tick(&host1, inst);
  assert(ok10 == 1);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_STALE_TEXT_WRITES_IGNORED) >= 1);
  write_golden_step(steps_fp, &first_step, "pinyin_commit_discard_stale", &host1, inst, ok10);

  /* Step 11: otp_input_verified */
  const basis_ui_view_t *inp2 = basis_ui_host_find_by_a11y_label(&host1, "Input 2");
  assert(inp2 != NULL);
  int32_t inp2_id = inp2->view_id;
  assert(basis_ui_host_enqueue_text_input_focus(&host1, inst, inp1_id, 0) == 1);
  assert(basis_ui_host_enqueue_text_input_snapshot_utf8(
             &host1, inst, inp2_id, "482910", 6, 6, -1, -1, 1) == 1);
  int32_t ok11 = basis_ui_host_tick(&host1, inst);
  assert(ok11 == 1);
  write_golden_step(steps_fp, &first_step, "otp_input_verified", &host1, inst, ok11);

  /* Step 12: scroll_to_mid (y = 1500.0) */
  assert(basis_ui_host_enqueue_scroll(&host1, inst, vl_id, 0.0, 1500.0, 0.0, 0.0, 0, 0) == 1);
  int32_t ok12 = basis_ui_host_tick(&host1, inst);
  assert(ok12 == 1);
  write_golden_step(steps_fp, &first_step, "scroll_to_mid", &host1, inst, ok12);

  /* Step 13: reject_head_insert */
  host1.reject_next = 1;
  assert(basis_ui_host_enqueue_press(&host1, inst, btn_head_id) == 1);
  int32_t ok13 = basis_ui_host_tick(&host1, inst);
  assert(ok13 == 0);
  write_golden_step(steps_fp, &first_step, "reject_head_insert", &host1, inst, ok13);

  /* Step 14: resync_after_reject */
  int32_t ok14 = basis_ui_host_tick(&host1, inst);
  assert(ok14 == 1);
  write_golden_step(steps_fp, &first_step, "resync_after_reject", &host1, inst, ok14);

  /* Step 15: edit_after_reject_same_host */
  assert(basis_ui_host_enqueue_text_input_snapshot_utf8(
             &host1, inst, inp2_id, "4829109", 7, 7, -1, -1, 1) == 1);
  int32_t ok15 = basis_ui_host_tick(&host1, inst);
  assert(ok15 == 1);
  write_golden_step(steps_fp, &first_step, "edit_after_reject_same_host", &host1, inst, ok15);

  /* Step 16: reconnect_host2 */
  basis_ui_host_destroy_views(&host1);
  basis_ui_install(basis_ui_host_callbacks(&host1));
  int32_t reconnected =
      basis_ui_reconnect(inst, 2, 430.0, 640.0, 3.0, 1, 47.0, 0.0, 34.0, 0.0);
  basis_ui_install((BasisUiCallbacks){0});
  assert(reconnected == 1);
  int old_pool_clean = basis_text_pool_is_clean(&host1.pool) && host1.view_count == 0;
  assert(old_pool_clean == 1);
  assert(host1.destroyed_text_objs == host1.pool.alloc_count);

  basis_ui_host_t host2;
  assert(basis_ui_host_init(&host2, 2, 5000) == BASIS_TEXT_POOL_OK);
  int32_t ok16 = basis_ui_host_tick(&host2, inst);
  assert(ok16 == 1);
  for (size_t i = 0; i < host2.view_count; i++) {
    const basis_ui_view_t *v = host2.views[i];
    if (v->has_shaped_text) {
      assert(v->shaped_text_id >= 5000);
      assert(basis_text_pool_is_live(&host2.pool, v->shaped_text_id));
    }
  }
  const basis_ui_view_t *inp2_h2 = basis_ui_host_find_view(&host2, inp2_id);
  assert(inp2_h2 != NULL && inp2_h2->text_input_version == 0 &&
         inp2_h2->text_input_autofill == BASIS_UI_AUTOFILL_ONE_TIME_CODE &&
         inp2_h2->text_input_focused == 1);
  write_golden_step(steps_fp, &first_step, "reconnect_host2", &host2, inst, ok16);

  /* Step 17: post_reconnect_input_v1 */
  assert(basis_ui_host_enqueue_text_input_snapshot_utf8(
             &host2, inst, inp2_id, "998877", 6, 6, -1, -1, 1) == 1);
  int32_t ok17 = basis_ui_host_tick(&host2, inst);
  assert(ok17 == 1);
  write_golden_step(steps_fp, &first_step, "post_reconnect_input_v1", &host2, inst, ok17);

  /* Step 18: dispose_clean */
  int32_t stale_final = basis_ui_stat(inst, BASIS_UI_STAT_STALE_IMAGE_EVENTS_IGNORED);
  basis_ui_host_destroy_views(&host2);
  basis_ui_install(basis_ui_host_callbacks(&host2));
  int32_t app_clean = basis_ui_dispose(inst);
  basis_ui_install((BasisUiCallbacks){0});
  assert(app_clean == 1);
  int new_pool_clean = basis_text_pool_is_clean(&host2.pool) && host2.view_count == 0;
  assert(new_pool_clean == 1);
  assert(host2.destroyed_text_objs == host2.pool.alloc_count);

  fputs(",\n", steps_fp);
  basis_ui_host_write_step_json(
      steps_fp, "dispose_clean", &host2, app_clean, 0, 0, 0, stale_final);

  if (fp != NULL) {
    fprintf(
        fp,
        "{\"final_app_clean\":%s,\"final_old_pool_clean\":%s,\"final_new_pool_clean\":%s,\"steps\":[\n",
        app_clean ? "true" : "false",
        old_pool_clean ? "true" : "false",
        new_pool_clean ? "true" : "false");
    rewind(steps_fp);
    char chunk[4096];
    size_t n;
    while ((n = fread(chunk, 1, sizeof(chunk), steps_fp)) > 0) {
      assert(fwrite(chunk, 1, n, fp) == n);
    }
    fputs("\n]}", fp);
    fclose(fp);
  }

  fclose(steps_fp);
  assert(basis_ui_host_deinit(&host1) == 0);
  assert(basis_ui_host_deinit(&host2) == 0);
  assert(basis_ui_select_root(BASIS_UI_ROOT_SHOWCASE) == 1);
}

static void assert_50k_bounds(const basis_ui_host_t *host, int32_t inst, int expect_no_departing) {
  int32_t scopes = basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_SCOPES);
  int32_t layout_nodes = basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_LAYOUT_NODES);
  int32_t mounted = basis_ui_stat(inst, BASIS_UI_STAT_VL_MOUNTED_ROWS);
  int32_t pinned = basis_ui_stat(inst, BASIS_UI_STAT_VL_PINNED_ROWS);
  int32_t departing = basis_ui_stat(inst, BASIS_UI_STAT_VL_DEPARTING_ROWS);
  int32_t peak_mounted = basis_ui_stat(inst, BASIS_UI_STAT_PEAK_VL_MOUNTED_ROWS);
  int32_t peak_layout = basis_ui_stat(inst, BASIS_UI_STAT_PEAK_VL_LAYOUT_NODES);
  int32_t max_scopes = expect_no_departing ? 400 : 600;
  int32_t max_nodes = expect_no_departing ? 200 : 320;
  assert(host->view_count > 0U && host->view_count < 160U);
  assert(scopes > 0 && scopes < max_scopes);
  assert(layout_nodes > 0 && layout_nodes < max_nodes);
  assert(mounted > 0 && mounted <= 16);
  assert(pinned >= 0 && pinned <= 2);
  assert(departing >= 0 && departing <= 16);
  if (expect_no_departing) {
    assert(departing == 0);
  }
  assert(peak_mounted > 0 && peak_mounted <= 24);
  /* Peak layout nodes includes transient mounted + departing rows before frame commit. */
  assert(peak_layout > 0 && peak_layout <= 320);
}

static void test_list_editor_scale_50k_roundtrip(void) {
  assert(basis_ui_select_root(BASIS_UI_ROOT_LIST_EDITOR_SCALE_50K) == 1);
  int32_t inst = basis_ui_mount(1, 390.0, 600.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
  assert(inst > 0);
  basis_ui_host_t host;
  assert(basis_ui_host_init(&host, 1, 1) == BASIS_TEXT_POOL_OK);

  /* Initial mount of 50,000 variable-height mixed-card rows. */
  assert(basis_ui_host_tick(&host, inst) == 1);
  assert_50k_bounds(&host, inst, 1);

  const basis_ui_view_t *vl = basis_ui_host_find_by_a11y_label(&host, "Main Virtual List");
  const basis_ui_view_t *inp1 = basis_ui_host_find_by_a11y_label(&host, "Input 1");
  const basis_ui_view_t *btn_head = basis_ui_host_find_by_a11y_label(&host, "Btn Head Insert");
  const basis_ui_view_t *btn_swap = basis_ui_host_find_by_a11y_label(&host, "Btn Reorder Top");
  const basis_ui_view_t *btn_grow = basis_ui_host_find_by_a11y_label(&host, "Btn Grow Row 0");
  assert(vl != NULL && inp1 != NULL && btn_head != NULL && btn_swap != NULL && btn_grow != NULL);
  assert(vl->scroll_content_height > 5000000.0);
  int32_t vl_id = vl->view_id;
  int32_t inp1_id = inp1->view_id;
  int32_t btn_head_id = btn_head->view_id;
  int32_t btn_swap_id = btn_swap->view_id;
  int32_t btn_grow_id = btn_grow->view_id;

  /* Start pinyin composition on Input 1, then reorder & grow row 0 above it. */
  assert(basis_ui_host_enqueue_text_input_snapshot_utf8(
             &host, inst, inp1_id, "\xe4\xbd\xa0\xe5\xa5\xbdni'hao", 8, 8, 2, 8, 1) == 1);
  assert(basis_ui_host_tick(&host, inst) == 1);
  assert_50k_bounds(&host, inst, 1);

  assert(basis_ui_host_enqueue_press(&host, inst, btn_swap_id) == 1);
  assert(basis_ui_host_tick(&host, inst) == 1);
  assert_50k_bounds(&host, inst, 1);

  assert(basis_ui_host_enqueue_press(&host, inst, btn_grow_id) == 1);
  assert(basis_ui_host_tick(&host, inst) == 1);
  assert_50k_bounds(&host, inst, 1);

  /* Jump deep into the 50,000-row list (y = 2,500,000.0 & y = 5,000,000.0); Input 1 stays pinned. */
  assert(basis_ui_host_enqueue_scroll(&host, inst, vl_id, 0.0, 2500000.0, 0.0, 0.0, 1, 0) == 1);
  assert(basis_ui_host_tick(&host, inst) == 1);
  assert_50k_bounds(&host, inst, 1);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_VL_PINNED_ROWS) == 1);
  assert(basis_ui_host_find_view(&host, inp1_id) != NULL);

  /* Head insert while scrolled deep compensates offset_y without losing pinned Input 1. */
  assert(basis_ui_host_enqueue_press(&host, inst, btn_head_id) == 1);
  assert(basis_ui_host_tick(&host, inst) == 1);
  assert_50k_bounds(&host, inst, 1);
  const basis_ui_view_t *vl_comp = basis_ui_host_find_view(&host, vl_id);
  assert(vl_comp != NULL && vl_comp->scroll_offset_y > 2500000.0);

  /* Scroll further to y = 5,000,000.0 and reject one frame, then resync. */
  host.reject_next = 1;
  assert(basis_ui_host_enqueue_scroll(&host, inst, vl_id, 0.0, 5000000.0, 0.0, 0.0, 0, 1) == 1);
  assert(basis_ui_host_tick(&host, inst) == 0);
  assert_50k_bounds(&host, inst, 0);

  assert(basis_ui_host_tick(&host, inst) == 1);
  assert_50k_bounds(&host, inst, 1);
  const basis_ui_view_t *inp1_still = basis_ui_host_find_view(&host, inp1_id);
  assert(inp1_still != NULL && inp1_still->text_input_marked_start == 2 &&
         inp1_still->text_input_marked_end == 8 && inp1_still->text_input_focused == 1);

  /* Scroll back to top and confirm Input 1 survived intact. */
  assert(basis_ui_host_enqueue_scroll(&host, inst, vl_id, 0.0, 0.0, 0.0, 0.0, 0, 0) == 1);
  assert(basis_ui_host_tick(&host, inst) == 1);
  assert_50k_bounds(&host, inst, 1);

  /* Also verify heap-allocated (> 256 bytes) TextInputSnapshot roundtrip through C11 -> MoonBit. */
  uint16_t big_u16[180];
  for (int i = 0; i < 180; i++) {
    big_u16[i] = (uint16_t)('a' + (i % 26));
  }
  assert(basis_ui_host_enqueue_text_input_snapshot(
             &host, inst, inp1_id, big_u16, 180, 180, 180, -1, -1, 1) == 1);
  assert(basis_ui_host_tick(&host, inst) == 1);
  const basis_ui_view_t *inp1_big = basis_ui_host_find_view(&host, inp1_id);
  assert(inp1_big != NULL && inp1_big->text_input_text_len == 180);
  assert_50k_bounds(&host, inst, 1);

  /* Direct teardown without next frame must leave 0 leaked views / scopes / layout / text pool entries. */
  basis_ui_host_destroy_views(&host);
  basis_ui_install(basis_ui_host_callbacks(&host));
  assert(basis_ui_dispose(inst) == 1);
  basis_ui_install((BasisUiCallbacks){0});
  assert(basis_text_pool_is_clean(&host.pool));
  assert(host.view_count == 0U);
  assert(host.destroyed_text_objs == host.pool.alloc_count);
  assert(basis_ui_host_deinit(&host) == 0);
  assert(basis_ui_select_root(BASIS_UI_ROOT_SHOWCASE) == 1);
}

/* ========================================================================= */
/* Q-03 C11 Wire / Exact Damage Union / 4-Party Canvas Pool / 19-Step Golden */
/* ========================================================================= */

static size_t write_locus_header(
    uint8_t *buf,
    int32_t damage_count,
    int32_t command_count,
    int32_t total_bytes,
    int32_t flags) {
  put_u32_le(buf + 0, BASIS_LOCUS_WIRE_MAGIC);
  put_i32_le(buf + 4, BASIS_LOCUS_WIRE_VERSION);
  put_i32_le(buf + 8, damage_count);
  put_i32_le(buf + 12, command_count);
  put_i32_le(buf + 16, total_bytes);
  put_i32_le(buf + 20, flags);
  return 24U;
}

static size_t write_locus_rect(uint8_t *buf, double x, double y, double w, double h) {
  put_f64_le(buf + 0, x);
  put_f64_le(buf + 8, y);
  put_f64_le(buf + 16, w);
  put_f64_le(buf + 24, h);
  return 32U;
}

static size_t write_locus_color(uint8_t *buf, double r, double g, double b, double a) {
  put_f64_le(buf + 0, r);
  put_f64_le(buf + 8, g);
  put_f64_le(buf + 16, b);
  put_f64_le(buf + 24, a);
  return 32U;
}

static size_t write_locus_draw_rect_fill(
    uint8_t *buf,
    double x,
    double y,
    double w,
    double h,
    double r,
    double g,
    double b,
    double a) {
  put_i32_le(buf + 0, BASIS_LOCUS_OP_DRAW_RECT_FILL);
  put_i32_le(buf + 4, 80);
  write_locus_rect(buf + 8, x, y, w, h);
  put_i32_le(buf + 40, 1); /* Paint::Solid */
  put_i32_le(buf + 44, 0);
  write_locus_color(buf + 48, r, g, b, a);
  return 80U;
}

static size_t write_locus_draw_rounded_rect_stroke(
    uint8_t *buf,
    double x,
    double y,
    double w,
    double h,
    double rad,
    double stroke_w,
    double r,
    double g,
    double b,
    double a) {
  /* 8 hdr + 96 rrect + 32 stroke hdr + 40 solid paint = 176 */
  put_i32_le(buf + 0, BASIS_LOCUS_OP_DRAW_ROUNDED_RECT_STROKE);
  put_i32_le(buf + 4, 176);
  write_locus_rect(buf + 8, x, y, w, h);
  for (int i = 0; i < 8; i++) {
    put_f64_le(buf + 40 + (size_t)i * 8U, rad);
  }
  put_f64_le(buf + 104, stroke_w);
  put_f64_le(buf + 112, 4.0);
  put_i32_le(buf + 120, 0);
  put_i32_le(buf + 124, 0);
  put_i32_le(buf + 128, 0);
  put_i32_le(buf + 132, 0);
  put_i32_le(buf + 136, 1);
  put_i32_le(buf + 140, 0);
  write_locus_color(buf + 144, r, g, b, a);
  return 176U;
}

static size_t write_locus_draw_text_run(
    uint8_t *buf,
    int32_t shaped_text_id,
    double x,
    double y,
    double w,
    double h,
    double r,
    double g,
    double b,
    double a) {
  memset(buf, 0, 136U);
  put_i32_le(buf + 0, BASIS_LOCUS_OP_DRAW_TEXT_RUN);
  put_i32_le(buf + 4, 136);
  put_i32_le(buf + 8, shaped_text_id);
  put_i32_le(buf + 12, 0);
  put_f64_le(buf + 16, 0.0);
  write_locus_rect(buf + 24, x, y, w, h);
  write_locus_color(buf + 56, r, g, b, a);
  put_i32_le(buf + 88, 0);
  put_i32_le(buf + 92, 0);
  write_locus_color(buf + 96, 0.0, 0.0, 0.0, 0.0);
  put_f64_le(buf + 128, 1.0);
  return 136U;
}

static void write_downlink_header(
    uint8_t *buf,
    uint32_t total_bytes,
    int32_t host_gen,
    int32_t frame_seq,
    int32_t base_seq,
    int32_t op_count,
    int32_t flags) {
  put_u32_le(buf + 0, BASIS_UI_DOWNLINK_MAGIC);
  put_i32_le(buf + 4, BASIS_UI_PROTOCOL_VERSION);
  put_u32_le(buf + 8, total_bytes);
  put_i32_le(buf + 12, host_gen);
  put_i32_le(buf + 16, frame_seq);
  put_i32_le(buf + 20, base_seq);
  put_i32_le(buf + 24, op_count);
  put_i32_le(buf + 28, flags);
}

static void test_nav_canvas_wire_negative_and_positive(void) {
  uint8_t buf[512];
  size_t out_len = 0;

  /* 1. EnvironmentChanged 88B (default kb=0, fs=1) and 104B (extended) */
  basis_ui_uplink_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.host_gen = 1;
  ev.event_seq = 1;
  ev.view_id = 0;
  ev.kind = BASIS_UI_UPLINK_ENVIRONMENT_CHANGED;
  ev.dark_mode = 1;
  ev.width = 600.0;
  ev.height = 390.0;
  ev.scale = 2.0;
  ev.safe_left = 44.0;
  ev.safe_bottom = 21.0;
  ev.safe_right = 44.0;
  assert(basis_ui_wire_encode_event(&ev, buf, sizeof(buf), &out_len) == BASIS_UI_WIRE_OK);
  assert(out_len == 88U);
  basis_ui_uplink_event_t dec;
  assert(basis_ui_wire_decode_event(buf, out_len, &dec) == BASIS_UI_WIRE_OK);
  assert(dec.has_env_ext == 0 && dec.keyboard_inset == 0.0 && dec.font_scale == 1.0);

  ev.has_env_ext = 1;
  ev.keyboard_inset = 120.0;
  ev.font_scale = 1.5;
  assert(basis_ui_wire_encode_event(&ev, buf, sizeof(buf), &out_len) == BASIS_UI_WIRE_OK);
  assert(out_len == 104U);
  assert(basis_ui_wire_decode_event(buf, out_len, &dec) == BASIS_UI_WIRE_OK);
  assert(dec.has_env_ext == 1 && dec.keyboard_inset == 120.0 && dec.font_scale == 1.5);

  /* Invalid EnvironmentChanged: bad font_scale, negative keyboard_inset, NaN, bad length 96 */
  ev.font_scale = 0.0;
  assert(basis_ui_wire_encode_event(&ev, buf, sizeof(buf), &out_len) < 0);
  ev.font_scale = 8.5;
  assert(basis_ui_wire_encode_event(&ev, buf, sizeof(buf), &out_len) < 0);
  ev.font_scale = 1.5;
  ev.keyboard_inset = -1.0;
  assert(basis_ui_wire_encode_event(&ev, buf, sizeof(buf), &out_len) < 0);
  ev.keyboard_inset = NAN;
  assert(basis_ui_wire_encode_event(&ev, buf, sizeof(buf), &out_len) < 0);
  put_u32_le(buf + 8, 96U);
  assert(basis_ui_wire_decode_event(buf, 96U, &dec) == BASIS_UI_WIRE_ERR_LENGTH_MISMATCH);

  /* 2. NavTransaction, CanvasA11yAction, CanvasBackingLost positive + negative */
  memset(&ev, 0, sizeof(ev));
  ev.host_gen = 1;
  ev.event_seq = 2;
  ev.view_id = 7;
  ev.kind = BASIS_UI_UPLINK_NAV_TRANSACTION;
  ev.nav_tx_phase = BASIS_UI_NAV_TX_PROGRESS;
  ev.nav_tx_id = 3;
  ev.nav_tx_progress = 0.45;
  assert(basis_ui_wire_encode_event(&ev, buf, sizeof(buf), &out_len) == BASIS_UI_WIRE_OK);
  assert(out_len == 48U);
  assert(basis_ui_wire_decode_event(buf, out_len, &dec) == BASIS_UI_WIRE_OK);
  assert(dec.nav_tx_phase == BASIS_UI_NAV_TX_PROGRESS && dec.nav_tx_id == 3 &&
         fabs(dec.nav_tx_progress - 0.45) < 1e-9);
  ev.nav_tx_progress = NAN;
  assert(basis_ui_wire_encode_event(&ev, buf, sizeof(buf), &out_len) < 0);
  ev.nav_tx_progress = 1.2;
  assert(basis_ui_wire_encode_event(&ev, buf, sizeof(buf), &out_len) < 0);
  /* Tamper reserved word in NavTransaction */
  put_i32_le(buf + 36, 1);
  assert(basis_ui_wire_decode_event(buf, 48U, &dec) == BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED);

  memset(&ev, 0, sizeof(ev));
  ev.host_gen = 1;
  ev.event_seq = 3;
  ev.view_id = 12;
  ev.kind = BASIS_UI_UPLINK_CANVAS_A11Y_ACTION;
  ev.canvas_a11y_action = BASIS_UI_CANVAS_ACTION_INCREMENT;
  ev.canvas_a11y_item_id = 1;
  assert(basis_ui_wire_encode_event(&ev, buf, sizeof(buf), &out_len) == BASIS_UI_WIRE_OK);
  assert(out_len == 40U);
  assert(basis_ui_wire_decode_event(buf, out_len, &dec) == BASIS_UI_WIRE_OK);
  assert(dec.canvas_a11y_action == BASIS_UI_CANVAS_ACTION_INCREMENT &&
         dec.canvas_a11y_item_id == 1);
  ev.canvas_a11y_item_id = 0;
  assert(basis_ui_wire_encode_event(&ev, buf, sizeof(buf), &out_len) < 0);

  memset(&ev, 0, sizeof(ev));
  ev.host_gen = 1;
  ev.event_seq = 4;
  ev.view_id = 12;
  ev.kind = BASIS_UI_UPLINK_CANVAS_BACKING_LOST;
  assert(basis_ui_wire_encode_event(&ev, buf, sizeof(buf), &out_len) == BASIS_UI_WIRE_OK);
  assert(out_len == 32U);
  assert(basis_ui_wire_decode_event(buf, out_len, &dec) == BASIS_UI_WIRE_OK);
  put_i32_le(buf + 28, 1); /* non-zero aux */
  assert(basis_ui_wire_decode_event(buf, 32U, &dec) == BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED);

  /* 3. Downlink SetCanvasFrame negative checks: non-ascending IDs, bad pad, unauthorized text, bad locus flags */
  uint8_t locus[256];
  size_t l_off = 24U;
  l_off += write_locus_rect(locus + l_off, 0.0, 0.0, 100.0, 100.0);
  l_off += write_locus_draw_text_run(locus + l_off, 9, 10.0, 10.0, 40.0, 20.0, 0.0, 0.0, 0.0, 1.0);
  write_locus_header(locus, 1, 1, (int32_t)l_off, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);

  /* Build valid frame with active_text_ids = [9] (odd count -> 4B zero pad) */
  uint8_t frame[512];
  memset(frame, 0, sizeof(frame));
  size_t rec_len = 56U + l_off;
  size_t total = 32U + rec_len;
  write_downlink_header(frame, (uint32_t)total, 1, 1, 0, 1, 0);
  uint8_t *rec = frame + 32U;
  put_u16_le(rec + 0, BASIS_UI_OP_SET_CANVAS_FRAME);
  put_u16_le(rec + 2, 0);
  put_i32_le(rec + 4, (int32_t)rec_len);
  put_i32_le(rec + 8, 10);
  put_i32_le(rec + 12, BASIS_UI_CANVAS_FLAG_FULL_REDRAW);
  put_f64_le(rec + 16, 100.0);
  put_f64_le(rec + 24, 100.0);
  put_f64_le(rec + 32, 2.0);
  put_i32_le(rec + 40, 1);
  put_i32_le(rec + 44, (int32_t)l_off);
  put_i32_le(rec + 48, 9);
  put_i32_le(rec + 52, 0); /* 4B zero pad */
  memcpy(rec + 56U, locus, l_off);
  assert(basis_ui_wire_validate_frame(frame, total, NULL) == BASIS_UI_WIRE_OK);

  /* Negative: non-zero padding after odd active_text_ids */
  rec[52] = 1;
  assert(basis_ui_wire_validate_frame(frame, total, NULL) == BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED);
  rec[52] = 0;

  /* Negative: unknown canvas flags bit */
  put_i32_le(rec + 12, 2);
  assert(basis_ui_wire_validate_frame(frame, total, NULL) == BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED);
  put_i32_le(rec + 12, BASIS_UI_CANVAS_FLAG_FULL_REDRAW);

  /* Negative: unauthorized DrawTextRun ID (active_text_ids = [7], DrawTextRun uses 9) */
  put_i32_le(rec + 48, 7);
  assert(basis_ui_wire_validate_frame(frame, total, NULL) < 0);
  put_i32_le(rec + 48, 9);

  /* Negative: unknown @locus wire flags (flags = 2) */
  put_i32_le(rec + 56U + 20U, 2);
  assert(basis_ui_wire_validate_frame(frame, total, NULL) < 0);
  put_i32_le(rec + 56U + 20U, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);

  /* Negative: bad @locus magic */
  put_u32_le(rec + 56U + 0U, 0x12345678U);
  assert(basis_ui_wire_validate_frame(frame, total, NULL) < 0);
  put_u32_le(rec + 56U + 0U, BASIS_LOCUS_WIRE_MAGIC);

  /* Negative: duplicate / non-ascending active_text_ids [9, 9] and [9, 5] */
  uint8_t frame2[512];
  memset(frame2, 0, sizeof(frame2));
  size_t rec2_len = 56U; /* 48 + 2*4 = 56, wire_len = 0 */
  write_downlink_header(frame2, (uint32_t)(32U + rec2_len), 1, 1, 0, 1, 0);
  uint8_t *r2 = frame2 + 32U;
  put_u16_le(r2 + 0, BASIS_UI_OP_SET_CANVAS_FRAME);
  put_u16_le(r2 + 2, 0);
  put_i32_le(r2 + 4, (int32_t)rec2_len);
  put_i32_le(r2 + 8, 10);
  put_i32_le(r2 + 12, 0);
  put_f64_le(r2 + 16, 100.0);
  put_f64_le(r2 + 24, 100.0);
  put_f64_le(r2 + 32, 2.0);
  put_i32_le(r2 + 40, 2);
  put_i32_le(r2 + 44, 0);
  put_i32_le(r2 + 48, 5);
  put_i32_le(r2 + 52, 9);
  assert(basis_ui_wire_validate_frame(frame2, 32U + rec2_len, NULL) == BASIS_UI_WIRE_OK);
  put_i32_le(r2 + 48, 9);
  put_i32_le(r2 + 52, 9);
  assert(basis_ui_wire_validate_frame(frame2, 32U + rec2_len, NULL) < 0);
  put_i32_le(r2 + 48, 9);
  put_i32_le(r2 + 52, 5);
  assert(basis_ui_wire_validate_frame(frame2, 32U + rec2_len, NULL) < 0);

  /* Negative: unbalanced @locus Transform stack */
  uint8_t bad_stack[128];
  memset(bad_stack, 0, sizeof(bad_stack));
  write_locus_header(bad_stack, 0, 1, 24 + 56, 0);
  put_i32_le(bad_stack + 24, BASIS_LOCUS_OP_PUSH_TRANSFORM);
  put_i32_le(bad_stack + 28, 56);
  put_f64_le(bad_stack + 32, 1.0);
  put_f64_le(bad_stack + 56, 1.0);
  assert(basis_locus_wire_validate(bad_stack, 80U, NULL, 0, NULL) ==
         BASIS_LOCUS_ERR_UNBALANCED_STACK);

  /* Negative: SetNavOverlayProps NaN progress & TriggerHaptic bad kind/seq */
  uint8_t fnav[64];
  memset(fnav, 0, sizeof(fnav));
  write_downlink_header(fnav, 64U, 1, 1, 0, 1, 0);
  put_u16_le(fnav + 32, BASIS_UI_OP_SET_NAV_OVERLAY_PROPS);
  put_u16_le(fnav + 34, 0);
  put_i32_le(fnav + 36, 32);
  put_i32_le(fnav + 40, 1);
  put_i32_le(fnav + 44, 2);
  put_i32_le(fnav + 48, 1);
  put_i32_le(fnav + 52, BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE);
  put_f64_le(fnav + 56, 0.5);
  assert(basis_ui_wire_validate_frame(fnav, 64U, NULL) == BASIS_UI_WIRE_OK);
  put_f64_le(fnav + 56, NAN);
  assert(basis_ui_wire_validate_frame(fnav, 64U, NULL) < 0);
  put_f64_le(fnav + 56, 0.5);
  put_i32_le(fnav + 52, 8);
  assert(basis_ui_wire_validate_frame(fnav, 64U, NULL) == BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED);

  uint8_t fhap[56];
  memset(fhap, 0, sizeof(fhap));
  write_downlink_header(fhap, 56U, 1, 1, 0, 1, 0);
  put_u16_le(fhap + 32, BASIS_UI_OP_TRIGGER_HAPTIC);
  put_u16_le(fhap + 34, 0);
  put_i32_le(fhap + 36, 24);
  put_i32_le(fhap + 40, 0);
  put_i32_le(fhap + 44, BASIS_UI_HAPTIC_LIGHT);
  put_i32_le(fhap + 48, 1);
  put_i32_le(fhap + 52, 0);
  assert(basis_ui_wire_validate_frame(fhap, 56U, NULL) == BASIS_UI_WIRE_OK);
  put_i32_le(fhap + 44, 8);
  assert(basis_ui_wire_validate_frame(fhap, 56U, NULL) < 0);
  put_i32_le(fhap + 44, BASIS_UI_HAPTIC_LIGHT);
  put_i32_le(fhap + 48, 0);
  assert(basis_ui_wire_validate_frame(fhap, 56U, NULL) < 0);

  /* 4. SetCanvasA11yNodes positive & negative checks (duplicate item_id, pad, UTF-16, overflow) */
  uint8_t fa11y[256];
  memset(fa11y, 0, sizeof(fa11y));
  /* Entry 1: 56B + 2 units ("A", "1") = 60 -> aligned 64B. Entry 2: 56B + 2 units = 64B.
   * Record = 16 + 64 + 64 = 144B; total frame = 32 + 144 = 176B. */
  write_downlink_header(fa11y, 176U, 1, 1, 0, 1, 0);
  put_u16_le(fa11y + 32, BASIS_UI_OP_SET_CANVAS_A11Y_NODES);
  put_u16_le(fa11y + 34, 0);
  put_i32_le(fa11y + 36, 144);
  put_i32_le(fa11y + 40, 10); /* view_id */
  put_i32_le(fa11y + 44, 2);  /* node_count */
  /* Entry 1 at offset 48 */
  put_i32_le(fa11y + 48, 1);
  put_i32_le(fa11y + 52, BASIS_UI_A11Y_ADJUSTABLE);
  put_i32_le(fa11y + 56, BASIS_UI_CANVAS_A11Y_ACTION_INCREMENT | BASIS_UI_CANVAS_A11Y_ACTION_DELETE);
  put_i32_le(fa11y + 60, 0);
  put_f64_le(fa11y + 64, 20.0);
  put_f64_le(fa11y + 72, 40.0);
  put_f64_le(fa11y + 80, 40.0);
  put_f64_le(fa11y + 88, 60.0);
  put_i32_le(fa11y + 96, 1);  /* label_units */
  put_i32_le(fa11y + 100, 1); /* value_units */
  put_u16_le(fa11y + 104, 'A');
  put_u16_le(fa11y + 106, '1');
  /* Entry 2 at offset 112 */
  put_i32_le(fa11y + 112, 2);
  put_i32_le(fa11y + 116, BASIS_UI_A11Y_TEXT);
  put_i32_le(fa11y + 120, BASIS_UI_CANVAS_A11Y_ACTION_ACTIVATE);
  put_i32_le(fa11y + 124, 0);
  put_f64_le(fa11y + 128, 180.0);
  put_f64_le(fa11y + 136, 40.0);
  put_f64_le(fa11y + 144, 40.0);
  put_f64_le(fa11y + 152, 60.0);
  put_i32_le(fa11y + 160, 1);
  put_i32_le(fa11y + 164, 1);
  put_u16_le(fa11y + 168, 'B');
  put_u16_le(fa11y + 170, '2');
  assert(basis_ui_wire_validate_frame(fa11y, 176U, NULL) == BASIS_UI_WIRE_OK);

  /* Duplicate item_id rejected */
  put_i32_le(fa11y + 112, 1);
  assert(basis_ui_wire_validate_frame(fa11y, 176U, NULL) == BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);
  put_i32_le(fa11y + 112, 2);
  /* Invalid actions_mask bit rejected */
  put_i32_le(fa11y + 56, 16);
  assert(basis_ui_wire_validate_frame(fa11y, 176U, NULL) == BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED);
  put_i32_le(fa11y + 56, 1);
  /* Non-zero entry tail padding rejected */
  fa11y[108] = 1;
  assert(basis_ui_wire_validate_frame(fa11y, 176U, NULL) == BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED);
  fa11y[108] = 0;
  /* Lone surrogate in label rejected */
  put_u16_le(fa11y + 104, 0xd800U);
  assert(basis_ui_wire_validate_frame(fa11y, 176U, NULL) == BASIS_UI_WIRE_ERR_INVALID_UTF16);
  put_u16_le(fa11y + 104, 'A');
  /* Signed overflow attack on label_units + value_units rejected */
  put_i32_le(fa11y + 96, 0x40000001);
  put_i32_le(fa11y + 100, 0x40000001);
  assert(basis_ui_wire_validate_frame(fa11y, 176U, NULL) == BASIS_UI_WIRE_ERR_RECORD_TRUNCATED);
  put_i32_le(fa11y + 96, 1);
  put_i32_le(fa11y + 100, 1);
  /* Trailing bytes after node_count entries rejected */
  put_i32_le(fa11y + 44, 1);
  assert(basis_ui_wire_validate_frame(fa11y, 176U, NULL) == BASIS_UI_WIRE_ERR_LENGTH_MISMATCH);
  put_i32_le(fa11y + 44, 2);
}

static void test_canvas_backing_exact_damage_union_and_primitives(void) {
  /*
   * 1. DEF-05 invariant: disjoint multi-damage rects at 2x HiDPI must NOT wipe
   *    static primitives lying in the bounding-box hole between damage rects.
   */
  basis_ui_canvas_backing_t *inc = basis_ui_canvas_backing_create(120.0, 60.0, 2.0);
  basis_ui_canvas_backing_t *ref = basis_ui_canvas_backing_create(120.0, 60.0, 2.0);
  assert(inc != NULL && ref != NULL);
  assert(inc->width == 240 && inc->height == 120);

  uint8_t w[1024];
  size_t off = 24U;
  off += write_locus_rect(w + off, 0.0, 0.0, 120.0, 60.0);
  off += write_locus_draw_rect_fill(w + off, 10.0, 10.0, 20.0, 20.0, 1.0, 0.0, 0.0, 1.0);
  off += write_locus_draw_rect_fill(w + off, 50.0, 10.0, 20.0, 20.0, 0.0, 1.0, 0.0, 1.0);
  off += write_locus_draw_rect_fill(w + off, 90.0, 10.0, 20.0, 20.0, 0.0, 0.0, 1.0, 1.0);
  write_locus_header(w, 1, 3, (int32_t)off, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
  assert(basis_ui_canvas_backing_apply_wire(inc, w, off, 1, NULL) == 1);

  /* Incremental update: 2 disjoint damage rects (left & right), hole (green at x=50..70) culled! */
  off = 24U;
  off += write_locus_rect(w + off, 10.0, 10.0, 20.0, 20.0);
  off += write_locus_rect(w + off, 90.0, 10.0, 20.0, 20.0);
  off += write_locus_draw_rect_fill(w + off, 10.0, 10.0, 20.0, 20.0, 0.0, 0.0, 1.0, 1.0);
  off += write_locus_draw_rect_fill(w + off, 90.0, 10.0, 20.0, 20.0, 1.0, 0.0, 0.0, 1.0);
  write_locus_header(w, 2, 2, (int32_t)off, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
  assert(basis_ui_canvas_backing_apply_wire(inc, w, off, 0, NULL) == 1);

  /* Reference full repaint of final 3-box state */
  off = 24U;
  off += write_locus_rect(w + off, 0.0, 0.0, 120.0, 60.0);
  off += write_locus_draw_rect_fill(w + off, 10.0, 10.0, 20.0, 20.0, 0.0, 0.0, 1.0, 1.0);
  off += write_locus_draw_rect_fill(w + off, 50.0, 10.0, 20.0, 20.0, 0.0, 1.0, 0.0, 1.0);
  off += write_locus_draw_rect_fill(w + off, 90.0, 10.0, 20.0, 20.0, 1.0, 0.0, 0.0, 1.0);
  write_locus_header(w, 1, 3, (int32_t)off, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
  assert(basis_ui_canvas_backing_apply_wire(ref, w, off, 1, NULL) == 1);

  assert(basis_ui_canvas_backing_sample_logical_rgba(inc, 60.0, 20.0) == 0x00ff00ffU);
  assert(basis_ui_canvas_backing_diff_pixels(inc, ref) == 0);

  /*
   * 2. Overlapping damage rects + translucent fill + DrawRoundedRectStroke (all 4 sides, DEF-04)
   *    must NOT double-blend translucent pixels in the overlap region.
   */
  off = 24U;
  off += write_locus_rect(w + off, 0.0, 0.0, 80.0, 60.0);
  off += write_locus_rect(w + off, 40.0, 0.0, 80.0, 60.0);
  off += write_locus_draw_rect_fill(w + off, 20.0, 10.0, 80.0, 40.0, 1.0, 0.0, 0.0, 0.5);
  off += write_locus_draw_rounded_rect_stroke(
      w + off, 20.0, 10.0, 80.0, 40.0, 4.0, 2.0, 0.0, 0.0, 1.0, 0.5);
  write_locus_header(w, 2, 2, (int32_t)off, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
  assert(basis_ui_canvas_backing_apply_wire(inc, w, off, 1, NULL) == 1);

  off = 24U;
  off += write_locus_rect(w + off, 0.0, 0.0, 120.0, 60.0);
  off += write_locus_draw_rect_fill(w + off, 20.0, 10.0, 80.0, 40.0, 1.0, 0.0, 0.0, 0.5);
  off += write_locus_draw_rounded_rect_stroke(
      w + off, 20.0, 10.0, 80.0, 40.0, 4.0, 2.0, 0.0, 0.0, 1.0, 0.5);
  write_locus_header(w, 1, 2, (int32_t)off, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
  assert(basis_ui_canvas_backing_apply_wire(ref, w, off, 1, NULL) == 1);

  /* Verify left & right edges of DrawRoundedRectStroke are painted (non-zero blue channel) */
  uint32_t left_edge = basis_ui_canvas_backing_sample_logical_rgba(inc, 21.0, 30.0);
  uint32_t right_edge = basis_ui_canvas_backing_sample_logical_rgba(inc, 99.0, 30.0);
  assert((left_edge & 0x0000ff00U) != 0U && (right_edge & 0x0000ff00U) != 0U);
  assert(basis_ui_canvas_backing_diff_pixels(inc, ref) == 0);

  /* 3. has_damage() && !has_ops() last-primitive erase clears damage region to 0 */
  off = 24U;
  off += write_locus_rect(w + off, 0.0, 0.0, 120.0, 60.0);
  write_locus_header(w, 1, 0, (int32_t)off, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
  assert(basis_ui_canvas_backing_apply_wire(inc, w, off, 0, NULL) == 1);
  assert(basis_ui_canvas_backing_sample_logical_rgba(inc, 60.0, 30.0) == 0U);
  basis_ui_canvas_backing_clear_all(ref);
  assert(basis_ui_canvas_backing_diff_pixels(inc, ref) == 0);

  /* 3b. Transform + ClipRect + OpacityLayer stack replay matches direct full repaint,
   *     and malformed wire payload is rejected with 0 mutation of existing pixels. */
  off = 24U;
  off += write_locus_rect(w + off, 0.0, 0.0, 120.0, 60.0);
  /* PushTransform translate(10, 5) */
  put_i32_le(w + off + 0, BASIS_LOCUS_OP_PUSH_TRANSFORM);
  put_i32_le(w + off + 4, 56);
  put_f64_le(w + off + 8, 1.0);
  put_f64_le(w + off + 16, 0.0);
  put_f64_le(w + off + 24, 0.0);
  put_f64_le(w + off + 32, 1.0);
  put_f64_le(w + off + 40, 10.0);
  put_f64_le(w + off + 48, 5.0);
  off += 56U;
  /* PushClipRect(0, 0, 20, 20) -> world (10..30, 5..25) */
  put_i32_le(w + off + 0, BASIS_LOCUS_OP_PUSH_CLIP_RECT);
  put_i32_le(w + off + 4, 40);
  write_locus_rect(w + off + 8, 0.0, 0.0, 20.0, 20.0);
  off += 40U;
  /* PushOpacityLayer(0.5) */
  put_i32_le(w + off + 0, BASIS_LOCUS_OP_PUSH_OPACITY_LAYER);
  put_i32_le(w + off + 4, 56);
  put_f64_le(w + off + 8, 0.5);
  write_locus_rect(w + off + 16, 0.0, 0.0, 20.0, 20.0);
  put_i32_le(w + off + 48, 0);
  put_i32_le(w + off + 52, 0);
  off += 56U;
  /* DrawRectFill(0, 0, 40, 40, opaque green) -> clipped to (10..30, 5..25) with alpha=0.5 */
  off += write_locus_draw_rect_fill(w + off, 0.0, 0.0, 40.0, 40.0, 0.0, 1.0, 0.0, 1.0);
  put_i32_le(w + off + 0, BASIS_LOCUS_OP_POP_OPACITY_LAYER);
  put_i32_le(w + off + 4, 8);
  off += 8U;
  put_i32_le(w + off + 0, BASIS_LOCUS_OP_POP_CLIP);
  put_i32_le(w + off + 4, 8);
  off += 8U;
  put_i32_le(w + off + 0, BASIS_LOCUS_OP_POP_TRANSFORM);
  put_i32_le(w + off + 4, 8);
  off += 8U;
  write_locus_header(w, 1, 7, (int32_t)off, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
  assert(basis_ui_canvas_backing_apply_wire(inc, w, off, 1, NULL) == 1);
  assert(basis_ui_canvas_backing_sample_logical_rgba(inc, 15.0, 10.0) == 0x00ff0080U);
  assert(basis_ui_canvas_backing_sample_logical_rgba(inc, 35.0, 10.0) == 0U);
  uint64_t hash_before_bad = basis_ui_canvas_backing_hash_fnv1a(inc);
  /* Corrupt command_count to leave unclosed stack -> must fail & leave backing untouched */
  put_i32_le(w + 12, 6);
  assert(basis_ui_canvas_backing_apply_wire(inc, w, off, 1, NULL) == 0);
  assert(basis_ui_canvas_backing_hash_fnv1a(inc) == hash_before_bad);

  basis_ui_canvas_backing_destroy(inc);
  basis_ui_canvas_backing_destroy(ref);

  /*
   * 4. Host Phase A/B/C four-party text pool + haptic_seq dedup across SetCanvasFrame & reject.
   */
  basis_ui_host_t host;
  assert(basis_ui_host_init(&host, 1, 1) == BASIS_TEXT_POOL_OK);
  int32_t t1 = basis_text_pool_alloc(&host.pool, NULL);
  int32_t t2 = basis_text_pool_alloc(&host.pool, NULL);
  assert(t1 == 1 && t2 == 2);

  /* Frame 1: CreateView(1, CanvasView) + SetCanvasFrame(active=[1, 2], DrawTextRun(1)) + TriggerHaptic(seq=1) */
  uint8_t locus1[256];
  size_t l1 = 24U;
  l1 += write_locus_rect(locus1 + l1, 0.0, 0.0, 80.0, 40.0);
  l1 += write_locus_draw_text_run(locus1 + l1, t1, 4.0, 4.0, 20.0, 12.0, 0.0, 0.0, 0.0, 1.0);
  write_locus_header(locus1, 1, 1, (int32_t)l1, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);

  uint8_t fbuf[1024];
  memset(fbuf, 0, sizeof(fbuf));
  size_t pos = 32U;
  put_u16_le(fbuf + pos, BASIS_UI_OP_CREATE_VIEW);
  put_i32_le(fbuf + pos + 4, 16);
  put_i32_le(fbuf + pos + 8, 1);
  put_i32_le(fbuf + pos + 12, BASIS_UI_VIEW_CANVAS_VIEW);
  pos += 16U;

  size_t cf_len = 56U + l1; /* 48 + 2*4 = 56 */
  put_u16_le(fbuf + pos, BASIS_UI_OP_SET_CANVAS_FRAME);
  put_i32_le(fbuf + pos + 4, (int32_t)cf_len);
  put_i32_le(fbuf + pos + 8, 1);
  put_i32_le(fbuf + pos + 12, BASIS_UI_CANVAS_FLAG_FULL_REDRAW);
  put_f64_le(fbuf + pos + 16, 80.0);
  put_f64_le(fbuf + pos + 24, 40.0);
  put_f64_le(fbuf + pos + 32, 1.0);
  put_i32_le(fbuf + pos + 40, 2);
  put_i32_le(fbuf + pos + 44, (int32_t)l1);
  put_i32_le(fbuf + pos + 48, t1);
  put_i32_le(fbuf + pos + 52, t2);
  memcpy(fbuf + pos + 56U, locus1, l1);
  pos += cf_len;

  put_u16_le(fbuf + pos, BASIS_UI_OP_TRIGGER_HAPTIC);
  put_i32_le(fbuf + pos + 4, 24);
  put_i32_le(fbuf + pos + 8, 0);
  put_i32_le(fbuf + pos + 12, BASIS_UI_HAPTIC_SELECTION);
  put_i32_le(fbuf + pos + 16, 1);
  put_i32_le(fbuf + pos + 20, 0);
  pos += 24U;
  write_downlink_header(fbuf, (uint32_t)pos, 1, 1, 0, 3, BASIS_UI_FLAG_FULL_SYNC);
  assert(basis_ui_host_submit(&host, fbuf, (int32_t)pos) == 1);
  assert(host.haptic_count == 1 && host.last_haptic_seq == 1);

  /* Layout releases Party 1 for both t1 and t2; both must STAY LIVE via Party 2 canvas_held_text_ids! */
  assert(basis_text_pool_release_layout(&host.pool, t1) == BASIS_TEXT_POOL_OK);
  assert(basis_text_pool_release_layout(&host.pool, t2) == BASIS_TEXT_POOL_OK);
  assert(basis_text_pool_is_live(&host.pool, t1) && basis_text_pool_is_live(&host.pool, t2));

  /* Frame 2 (rejected): wire_len=0 syncing active=[t2] + duplicate haptic_seq=1; rejected -> t1 stays live! */
  memset(fbuf, 0, sizeof(fbuf));
  pos = 32U;
  put_u16_le(fbuf + pos, BASIS_UI_OP_SET_CANVAS_FRAME);
  put_i32_le(fbuf + pos + 4, 56);
  put_i32_le(fbuf + pos + 8, 1);
  put_i32_le(fbuf + pos + 12, 0);
  put_f64_le(fbuf + pos + 16, 80.0);
  put_f64_le(fbuf + pos + 24, 40.0);
  put_f64_le(fbuf + pos + 32, 1.0);
  put_i32_le(fbuf + pos + 40, 1);
  put_i32_le(fbuf + pos + 44, 0);
  put_i32_le(fbuf + pos + 48, t2);
  put_i32_le(fbuf + pos + 52, 0);
  pos += 56U;
  put_u16_le(fbuf + pos, BASIS_UI_OP_TRIGGER_HAPTIC);
  put_i32_le(fbuf + pos + 4, 24);
  put_i32_le(fbuf + pos + 8, 0);
  put_i32_le(fbuf + pos + 12, BASIS_UI_HAPTIC_SELECTION);
  put_i32_le(fbuf + pos + 16, 1); /* duplicate seq=1 must be deduped */
  put_i32_le(fbuf + pos + 20, 0);
  pos += 24U;
  write_downlink_header(fbuf, (uint32_t)pos, 1, 2, 1, 2, 0);
  host.reject_next = 1;
  assert(basis_ui_host_submit(&host, fbuf, (int32_t)pos) == 0);
  assert(basis_text_pool_is_live(&host.pool, t1) && basis_text_pool_is_live(&host.pool, t2));

  /* Accept Frame 2 now -> t1 physically freed, t2 stays live, haptic_count stays 1 (deduped)! */
  assert(basis_ui_host_submit(&host, fbuf, (int32_t)pos) == 1);
  assert(!basis_text_pool_is_live(&host.pool, t1) && basis_text_pool_is_live(&host.pool, t2));
  assert(host.haptic_count == 1 && host.last_haptic_seq == 1);

  /* Destroy views -> t2 physically freed, pool 100% clean! */
  basis_ui_host_destroy_views(&host);
  assert(basis_text_pool_is_clean(&host.pool));
  assert(basis_ui_host_deinit(&host) == 0);
}

static size_t write_locus_draw_rect_stroke(
    uint8_t *buf,
    double x,
    double y,
    double w,
    double h,
    double stroke_w,
    double r,
    double g,
    double b,
    double a) {
  /* 8 hdr + 32 rect + 32 stroke hdr + 40 solid paint = 112 */
  put_i32_le(buf + 0, BASIS_LOCUS_OP_DRAW_RECT_STROKE);
  put_i32_le(buf + 4, 112);
  write_locus_rect(buf + 8, x, y, w, h);
  put_f64_le(buf + 40, stroke_w);
  put_f64_le(buf + 48, 4.0);
  put_i32_le(buf + 56, 0);
  put_i32_le(buf + 60, 0);
  put_i32_le(buf + 64, 0);
  put_i32_le(buf + 68, 0);
  put_i32_le(buf + 72, 1);
  put_i32_le(buf + 76, 0);
  write_locus_color(buf + 80, r, g, b, a);
  return 112U;
}

static size_t write_locus_draw_rounded_rect_fill(
    uint8_t *buf,
    double x,
    double y,
    double w,
    double h,
    double rad,
    double r,
    double g,
    double b,
    double a) {
  /* 8 hdr + 96 rrect + 40 solid paint = 144 */
  put_i32_le(buf + 0, BASIS_LOCUS_OP_DRAW_ROUNDED_RECT_FILL);
  put_i32_le(buf + 4, 144);
  write_locus_rect(buf + 8, x, y, w, h);
  for (int i = 0; i < 8; i++) {
    put_f64_le(buf + 40 + (size_t)i * 8U, rad);
  }
  put_i32_le(buf + 104, 1);
  put_i32_le(buf + 108, 0);
  write_locus_color(buf + 112, r, g, b, a);
  return 144U;
}

static size_t write_locus_draw_path_rect_fill(
    uint8_t *buf,
    double x0,
    double y0,
    double x1,
    double y1,
    double r,
    double g,
    double b,
    double a) {
  /* Path: 8 hdr + MoveTo(24) + LineTo(24) + Close(8) = 64B. Paint: 40B. Total: 8+64+40=112B. */
  put_i32_le(buf + 0, BASIS_LOCUS_OP_DRAW_PATH_FILL);
  put_i32_le(buf + 4, 112);
  put_i32_le(buf + 8, 0);  /* NonZero */
  put_i32_le(buf + 12, 3); /* 3 commands */
  put_i32_le(buf + 16, 0); /* MoveTo */
  put_i32_le(buf + 20, 0);
  put_f64_le(buf + 24, x0);
  put_f64_le(buf + 32, y0);
  put_i32_le(buf + 40, 1); /* LineTo */
  put_i32_le(buf + 44, 0);
  put_f64_le(buf + 48, x1);
  put_f64_le(buf + 56, y1);
  put_i32_le(buf + 64, 4); /* Close */
  put_i32_le(buf + 68, 0);
  put_i32_le(buf + 72, 1); /* Paint::Solid */
  put_i32_le(buf + 76, 0);
  write_locus_color(buf + 80, r, g, b, a);
  return 112U;
}

static size_t write_locus_draw_path_rect_stroke(
    uint8_t *buf,
    double x0,
    double y0,
    double x1,
    double y1,
    double stroke_w,
    double r,
    double g,
    double b,
    double a) {
  /* Path: 64B. Stroke: 32 + 40 = 72B. Total: 8 + 64 + 72 = 144B. */
  put_i32_le(buf + 0, BASIS_LOCUS_OP_DRAW_PATH_STROKE);
  put_i32_le(buf + 4, 144);
  put_i32_le(buf + 8, 0);
  put_i32_le(buf + 12, 3);
  put_i32_le(buf + 16, 0);
  put_i32_le(buf + 20, 0);
  put_f64_le(buf + 24, x0);
  put_f64_le(buf + 32, y0);
  put_i32_le(buf + 40, 1);
  put_i32_le(buf + 44, 0);
  put_f64_le(buf + 48, x1);
  put_f64_le(buf + 56, y1);
  put_i32_le(buf + 64, 4);
  put_i32_le(buf + 68, 0);
  put_f64_le(buf + 72, stroke_w);
  put_f64_le(buf + 80, 4.0);
  put_i32_le(buf + 88, 0);
  put_i32_le(buf + 92, 0);
  put_i32_le(buf + 96, 0);
  put_i32_le(buf + 100, 0);
  put_i32_le(buf + 104, 1);
  put_i32_le(buf + 108, 0);
  write_locus_color(buf + 112, r, g, b, a);
  return 144U;
}

static void test_def06_large_finite_coords_and_oversized_canvas(void) {
  basis_ui_canvas_backing_t *big = basis_ui_canvas_backing_create(120.0, 60.0, 2.0);
  basis_ui_canvas_backing_t *ref = basis_ui_canvas_backing_create(120.0, 60.0, 2.0);
  assert(big != NULL && ref != NULL);

  /* 1. Out-of-range sample_logical_rgba coordinates must safely return 0 with zero UB. */
  assert(basis_ui_canvas_backing_sample_logical_rgba(big, -1e12, -1e12) == 0U);
  assert(basis_ui_canvas_backing_sample_logical_rgba(big, 1e12, 1e12) == 0U);
  assert(basis_ui_canvas_backing_sample_logical_rgba(big, -1e308, 1e308) == 0U);

  /* 2. Cross-viewport large finite damage + PushClipRect + PushClipRoundedRect + DrawRectFill */
  uint8_t w[1024];
  size_t off = 24U;
  off += write_locus_rect(w + off, -1e12, -1e12, 2e12, 2e12);
  put_i32_le(w + off + 0, BASIS_LOCUS_OP_PUSH_CLIP_RECT);
  put_i32_le(w + off + 4, 40);
  write_locus_rect(w + off + 8, -1e12, 5.0, 2e12, 50.0);
  off += 40U;
  put_i32_le(w + off + 0, BASIS_LOCUS_OP_PUSH_CLIP_ROUNDED_RECT);
  put_i32_le(w + off + 4, 104);
  write_locus_rect(w + off + 8, -1e12, 5.0, 2e12, 50.0);
  memset(w + off + 40, 0, 64U);
  off += 104U;
  off += write_locus_draw_rect_fill(w + off, -1e12, 10.0, 2e12, 20.0, 0.2, 0.4, 0.8, 1.0);
  put_i32_le(w + off + 0, BASIS_LOCUS_OP_POP_CLIP);
  put_i32_le(w + off + 4, 8);
  off += 8U;
  put_i32_le(w + off + 0, BASIS_LOCUS_OP_POP_CLIP);
  put_i32_le(w + off + 4, 8);
  off += 8U;
  write_locus_header(w, 1, 5, (int32_t)off, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
  assert(basis_locus_wire_validate(w, off, NULL, 0, NULL) == BASIS_LOCUS_OK);
  assert(basis_ui_canvas_backing_apply_wire(big, w, off, 1, NULL) == 1);

  off = 24U;
  off += write_locus_rect(w + off, 0.0, 0.0, 120.0, 60.0);
  off += write_locus_draw_rect_fill(w + off, 0.0, 10.0, 120.0, 20.0, 0.2, 0.4, 0.8, 1.0);
  write_locus_header(w, 1, 1, (int32_t)off, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
  assert(basis_ui_canvas_backing_apply_wire(ref, w, off, 1, NULL) == 1);
  assert(basis_ui_canvas_backing_diff_pixels(big, ref) == 0);
  assert(basis_ui_canvas_backing_sample_logical_rgba(big, 60.0, 20.0) != 0U);

  /* 3. Cross-viewport DrawRectStroke: top & bottom visible, off-screen left/right NOT drawn */
  off = 24U;
  off += write_locus_rect(w + off, 0.0, 0.0, 120.0, 60.0);
  off += write_locus_draw_rect_stroke(w + off, -1e12, 10.0, 2e12, 20.0, 2.0, 1.0, 0.0, 0.0, 1.0);
  write_locus_header(w, 1, 1, (int32_t)off, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
  assert(basis_ui_canvas_backing_apply_wire(big, w, off, 1, NULL) == 1);

  off = 24U;
  off += write_locus_rect(w + off, 0.0, 0.0, 120.0, 60.0);
  off += write_locus_draw_rect_fill(w + off, 0.0, 10.0, 120.0, 2.0, 1.0, 0.0, 0.0, 1.0);
  off += write_locus_draw_rect_fill(w + off, 0.0, 28.0, 120.0, 2.0, 1.0, 0.0, 0.0, 1.0);
  write_locus_header(w, 1, 2, (int32_t)off, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
  assert(basis_ui_canvas_backing_apply_wire(ref, w, off, 1, NULL) == 1);
  assert(basis_ui_canvas_backing_diff_pixels(big, ref) == 0);
  assert(basis_ui_canvas_backing_sample_logical_rgba(big, 0.5, 20.0) == 0U);
  assert(basis_ui_canvas_backing_sample_logical_rgba(big, 119.5, 20.0) == 0U);

  /* 3b. Oversized stroke_w (1e12) on in-viewport DrawRectStroke fills entire rect cleanly */
  off = 24U;
  off += write_locus_rect(w + off, 0.0, 0.0, 120.0, 60.0);
  off += write_locus_draw_rect_stroke(w + off, 10.0, 10.0, 30.0, 20.0, 1e12, 0.0, 1.0, 0.0, 0.5);
  write_locus_header(w, 1, 1, (int32_t)off, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
  assert(basis_ui_canvas_backing_apply_wire(big, w, off, 1, NULL) == 1);

  off = 24U;
  off += write_locus_rect(w + off, 0.0, 0.0, 120.0, 60.0);
  off += write_locus_draw_rect_fill(w + off, 10.0, 10.0, 30.0, 20.0, 0.0, 1.0, 0.0, 0.5);
  write_locus_header(w, 1, 1, (int32_t)off, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
  assert(basis_ui_canvas_backing_apply_wire(ref, w, off, 1, NULL) == 1);
  assert(basis_ui_canvas_backing_diff_pixels(big, ref) == 0);

  /* 4. Cross-viewport DrawRoundedRectFill, DrawRoundedRectStroke, DrawTextRun */
  off = 24U;
  off += write_locus_rect(w + off, 0.0, 0.0, 120.0, 60.0);
  off += write_locus_draw_rounded_rect_fill(w + off, -1e12, 10.0, 2e12, 20.0, 4.0, 0.0, 0.0, 1.0, 1.0);
  write_locus_header(w, 1, 1, (int32_t)off, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
  assert(basis_ui_canvas_backing_apply_wire(big, w, off, 1, NULL) == 1);
  off = 24U;
  off += write_locus_rect(w + off, 0.0, 0.0, 120.0, 60.0);
  off += write_locus_draw_rect_fill(w + off, 0.0, 10.0, 120.0, 20.0, 0.0, 0.0, 1.0, 1.0);
  write_locus_header(w, 1, 1, (int32_t)off, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
  assert(basis_ui_canvas_backing_apply_wire(ref, w, off, 1, NULL) == 1);
  assert(basis_ui_canvas_backing_diff_pixels(big, ref) == 0);

  off = 24U;
  off += write_locus_rect(w + off, 0.0, 0.0, 120.0, 60.0);
  off += write_locus_draw_rounded_rect_stroke(w + off, -1e12, 10.0, 2e12, 20.0, 4.0, 2.0, 1.0, 0.5, 0.0, 1.0);
  write_locus_header(w, 1, 1, (int32_t)off, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
  assert(basis_ui_canvas_backing_apply_wire(big, w, off, 1, NULL) == 1);
  assert(basis_ui_canvas_backing_sample_logical_rgba(big, 60.0, 11.0) != 0U);
  assert(basis_ui_canvas_backing_sample_logical_rgba(big, 60.0, 20.0) == 0U);

  off = 24U;
  off += write_locus_rect(w + off, 0.0, 0.0, 120.0, 60.0);
  off += write_locus_draw_text_run(w + off, 0, -1e12, 10.0, 2e12, 20.0, 0.5, 0.5, 0.5, 1.0);
  write_locus_header(w, 1, 1, (int32_t)off, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
  assert(basis_ui_canvas_backing_apply_wire(big, w, off, 1, NULL) == 1);
  off = 24U;
  off += write_locus_rect(w + off, 0.0, 0.0, 120.0, 60.0);
  off += write_locus_draw_rect_fill(w + off, 0.0, 10.0, 120.0, 20.0, 0.5, 0.5, 0.5, 1.0);
  write_locus_header(w, 1, 1, (int32_t)off, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
  assert(basis_ui_canvas_backing_apply_wire(ref, w, off, 1, NULL) == 1);
  assert(basis_ui_canvas_backing_diff_pixels(big, ref) == 0);

  /* 5. DrawPathFill & DrawPathStroke with extreme finite vertices (-1e308 .. +1e308 -> max-min=+Inf) */
  off = 24U;
  off += write_locus_rect(w + off, 0.0, 0.0, 120.0, 60.0);
  off += write_locus_draw_path_rect_fill(w + off, -1e308, 10.0, 1e308, 30.0, 0.1, 0.9, 0.2, 1.0);
  write_locus_header(w, 1, 1, (int32_t)off, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
  assert(basis_ui_canvas_backing_apply_wire(big, w, off, 1, NULL) == 1);
  off = 24U;
  off += write_locus_rect(w + off, 0.0, 0.0, 120.0, 60.0);
  off += write_locus_draw_rect_fill(w + off, 0.0, 10.0, 120.0, 20.0, 0.1, 0.9, 0.2, 1.0);
  write_locus_header(w, 1, 1, (int32_t)off, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
  assert(basis_ui_canvas_backing_apply_wire(ref, w, off, 1, NULL) == 1);
  assert(basis_ui_canvas_backing_diff_pixels(big, ref) == 0);

  off = 24U;
  off += write_locus_rect(w + off, 0.0, 0.0, 120.0, 60.0);
  off += write_locus_draw_path_rect_stroke(w + off, -1e308, 10.0, 1e308, 30.0, 1e12, 0.1, 0.9, 0.2, 1.0);
  write_locus_header(w, 1, 1, (int32_t)off, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
  assert(basis_ui_canvas_backing_apply_wire(big, w, off, 1, NULL) == 1);
  assert(basis_ui_canvas_backing_diff_pixels(big, ref) == 0);

  /* 6. Extreme finite PushTransform overflowing coordinates to +-Inf/NaN -> zero UB */
  off = 24U;
  off += write_locus_rect(w + off, 0.0, 0.0, 120.0, 60.0);
  put_i32_le(w + off + 0, BASIS_LOCUS_OP_PUSH_TRANSFORM);
  put_i32_le(w + off + 4, 56);
  put_f64_le(w + off + 8, 1e300);
  put_f64_le(w + off + 16, 0.0);
  put_f64_le(w + off + 24, 0.0);
  put_f64_le(w + off + 32, 1e300);
  put_f64_le(w + off + 40, -1e300);
  put_f64_le(w + off + 48, 0.0);
  off += 56U;
  off += write_locus_draw_rect_fill(w + off, -1e10, 10.0, 2e10, 20.0, 1.0, 0.0, 0.0, 1.0);
  put_i32_le(w + off + 0, BASIS_LOCUS_OP_POP_TRANSFORM);
  put_i32_le(w + off + 4, 8);
  off += 8U;
  write_locus_header(w, 1, 3, (int32_t)off, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
  assert(basis_ui_canvas_backing_apply_wire(big, w, off, 1, NULL) == 1);

  basis_ui_canvas_backing_destroy(big);
  basis_ui_canvas_backing_destroy(ref);

  /* 7. Oversized SetCanvasFrame (logical_width=1e12, scale=2.0 and 1e308*2=+Inf) -> zero UB, safe decline */
  basis_ui_host_t host;
  assert(basis_ui_host_init(&host, 1, 1) == BASIS_TEXT_POOL_OK);
  uint8_t locus_empty[64];
  size_t le = 24U;
  le += write_locus_rect(locus_empty + le, 0.0, 0.0, 10.0, 10.0);
  write_locus_header(locus_empty, 1, 0, (int32_t)le, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);

  uint8_t fbuf[256];
  memset(fbuf, 0, sizeof(fbuf));
  size_t pos = 32U;
  pos += append_create_view(fbuf + pos, 1, BASIS_UI_VIEW_CANVAS_VIEW);
  size_t cf_len = 48U + le;
  put_u16_le(fbuf + pos, BASIS_UI_OP_SET_CANVAS_FRAME);
  put_i32_le(fbuf + pos + 4, (int32_t)cf_len);
  put_i32_le(fbuf + pos + 8, 1);
  put_i32_le(fbuf + pos + 12, BASIS_UI_CANVAS_FLAG_FULL_REDRAW);
  put_f64_le(fbuf + pos + 16, 1e12);
  put_f64_le(fbuf + pos + 24, 100.0);
  put_f64_le(fbuf + pos + 32, 2.0);
  put_i32_le(fbuf + pos + 40, 0);
  put_i32_le(fbuf + pos + 44, (int32_t)le);
  memcpy(fbuf + pos + 48U, locus_empty, le);
  pos += cf_len;
  write_downlink_header(fbuf, (uint32_t)pos, 1, 1, 0, 2, BASIS_UI_FLAG_FULL_SYNC);
  assert(basis_ui_host_submit(&host, fbuf, (int32_t)pos) == 1);
  const basis_ui_view_t *cv = basis_ui_host_find_view(&host, 1);
  assert(cv != NULL && cv->canvas_backing == NULL);

  /* Also test logical_width * scale -> +Inf */
  put_f64_le(fbuf + 32U + 16U + 16U, 1e308);
  write_downlink_header(fbuf, (uint32_t)pos, 1, 2, 1, 2, BASIS_UI_FLAG_FULL_SYNC);
  assert(basis_ui_host_submit(&host, fbuf, (int32_t)pos) == 1);
  cv = basis_ui_host_find_view(&host, 1);
  assert(cv != NULL && cv->canvas_backing == NULL);

  basis_ui_host_destroy_views(&host);
  assert(basis_text_pool_is_clean(&host.pool));
  assert(basis_ui_host_deinit(&host) == 0);
}

static void ref_force_full_redraw_all_canvases(basis_ui_host_t *ref_host, int32_t ref_inst) {
  int32_t ids[16];
  size_t n = 0;
  for (size_t i = 0; i < ref_host->view_count && n < 16U; i++) {
    if (ref_host->views[i]->kind == BASIS_UI_VIEW_CANVAS_VIEW) {
      ids[n++] = ref_host->views[i]->view_id;
    }
  }
  for (size_t i = 0; i < n; i++) {
    assert(basis_ui_host_enqueue_canvas_backing_lost(ref_host, ref_inst, ids[i]) == 1);
  }
}

static int32_t ref_tick_full_redraw(basis_ui_host_t *ref_host, int32_t ref_inst) {
  ref_force_full_redraw_all_canvases(ref_host, ref_inst);
  return basis_ui_host_tick(ref_host, ref_inst);
}

static void write_nav_canvas_step(
    FILE *steps_fp,
    int *first_step,
    const char *step_name,
    const basis_ui_host_t *host,
    const basis_ui_host_t *ref_host,
    int32_t inst,
    int32_t accepted,
    const int32_t *pointer_arbs,
    size_t pointer_arb_count) {
  if (!*first_step) {
    fputs(",\n", steps_fp);
  }
  *first_step = 0;
  basis_ui_host_write_nav_canvas_step_json(
      steps_fp,
      step_name,
      host,
      ref_host,
      accepted,
      basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_LAYOUT_SOLVES),
      basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_TEXT_MEASURES),
      basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_OPS),
      pointer_arbs,
      pointer_arb_count);
}

static void run_nav_canvas_19_steps(const char *nav_canvas_golden_out) {
  FILE *fp = NULL;
  if (nav_canvas_golden_out != NULL) {
    fp = fopen(nav_canvas_golden_out, "wb");
    assert(fp != NULL);
  }
  FILE *steps_fp = tmpfile();
  assert(steps_fp != NULL);
  int first_step = 1;

  assert(basis_ui_select_root(BASIS_UI_ROOT_NAV_CANVAS_GOLDEN) == 1);
  int32_t inst = basis_ui_mount(1, 390.0, 600.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
  int32_t ref_inst = basis_ui_mount(1, 390.0, 600.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
  assert(inst > 0 && ref_inst > 0 && inst != ref_inst);

  basis_ui_host_t host1;
  basis_ui_host_t ref_host1;
  assert(basis_ui_host_init(&host1, 1, 1) == BASIS_TEXT_POOL_OK);
  assert(basis_ui_host_init(&ref_host1, 1, 1) == BASIS_TEXT_POOL_OK);

  /* Step 1: initial_mount */
  int32_t ok1 = basis_ui_host_tick(&host1, inst);
  assert(ok1 == 1);
  assert(ref_tick_full_redraw(&ref_host1, ref_inst) == 1);
  write_nav_canvas_step(steps_fp, &first_step, "initial_mount", &host1, &ref_host1, inst, ok1, NULL, 0);

  const basis_ui_view_t *nav_v = basis_ui_host_find_by_a11y_label(&host1, "Main NavStack");
  const basis_ui_view_t *search_v = basis_ui_host_find_by_a11y_label(&host1, "Search Input");
  const basis_ui_view_t *list_v = basis_ui_host_find_by_a11y_label(&host1, "Main Card List");
  assert(nav_v != NULL && search_v != NULL && list_v != NULL);
  int32_t nav_id = nav_v->view_id;
  int32_t search_id = search_v->view_id;
  int32_t list_id = list_v->view_id;

  /* Step 2: search_edit */
  assert(basis_ui_host_enqueue_text_input_snapshot_utf8(&host1, inst, search_id, "Chart", 5, 5, -1, -1, 1) == 1);
  assert(basis_ui_host_enqueue_text_input_snapshot_utf8(&ref_host1, ref_inst, search_id, "Chart", 5, 5, -1, -1, 1) == 1);
  int32_t ok2 = basis_ui_host_tick(&host1, inst);
  assert(ok2 == 1 && ref_tick_full_redraw(&ref_host1, ref_inst) == 1);
  write_nav_canvas_step(steps_fp, &first_step, "search_edit", &host1, &ref_host1, inst, ok2, NULL, 0);

  /* Step 3: scroll_main_list */
  assert(basis_ui_host_enqueue_scroll(&host1, inst, list_id, 0.0, 240.0, 0.0, 0.0, 1, 0) == 1);
  assert(basis_ui_host_enqueue_scroll(&ref_host1, ref_inst, list_id, 0.0, 240.0, 0.0, 0.0, 1, 0) == 1);
  int32_t ok3 = basis_ui_host_tick(&host1, inst);
  assert(ok3 == 1 && ref_tick_full_redraw(&ref_host1, ref_inst) == 1);
  write_nav_canvas_step(steps_fp, &first_step, "scroll_main_list", &host1, &ref_host1, inst, ok3, NULL, 0);

  /* Step 4: push_detail_page */
  const basis_ui_view_t *open4_v = basis_ui_host_find_by_a11y_label(&host1, "Open Item 4");
  assert(open4_v != NULL);
  int32_t open4_id = open4_v->view_id;
  assert(basis_ui_host_enqueue_press(&host1, inst, open4_id) == 1);
  assert(basis_ui_host_enqueue_press(&ref_host1, ref_inst, open4_id) == 1);
  int32_t ok4 = basis_ui_host_tick(&host1, inst);
  assert(ok4 == 1 && ref_tick_full_redraw(&ref_host1, ref_inst) == 1);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_CANVASES) == 2);
  write_nav_canvas_step(steps_fp, &first_step, "push_detail_page", &host1, &ref_host1, inst, ok4, NULL, 0);

  const basis_ui_view_t *note_v = basis_ui_host_find_by_a11y_label(&host1, "Detail Note Input");
  const basis_ui_view_t *open_sheet_v = basis_ui_host_find_by_a11y_label(&host1, "Open Sheet");
  const basis_ui_view_t *sheet_v = basis_ui_host_find_by_a11y_label(&host1, "Detail Action Sheet");
  const basis_ui_view_t *dscroll_v = basis_ui_host_find_by_a11y_label(&host1, "Detail Scroll View");
  const basis_ui_view_t *chart_v = basis_ui_host_find_by_a11y_label(&host1, "Chart Canvas");
  const basis_ui_view_t *spark_v = basis_ui_host_find_by_a11y_label(&host1, "Mini Sparkline Canvas");
  assert(note_v != NULL && open_sheet_v != NULL && sheet_v != NULL &&
         dscroll_v != NULL && chart_v != NULL && spark_v != NULL);
  int32_t note_id = note_v->view_id;
  int32_t open_sheet_id = open_sheet_v->view_id;
  int32_t sheet_id = sheet_v->view_id;
  int32_t detail_scroll_id = dscroll_v->view_id;
  int32_t chart_id = chart_v->view_id;
  int32_t spark_id = spark_v->view_id;

  /* Step 5: detail_note_edit */
  assert(basis_ui_host_enqueue_text_input_snapshot_utf8(&host1, inst, note_id, "Keep draft 42", 13, 13, -1, -1, 1) == 1);
  assert(basis_ui_host_enqueue_text_input_snapshot_utf8(&ref_host1, ref_inst, note_id, "Keep draft 42", 13, 13, -1, -1, 1) == 1);
  int32_t ok5 = basis_ui_host_tick(&host1, inst);
  assert(ok5 == 1 && ref_tick_full_redraw(&ref_host1, ref_inst) == 1);
  write_nav_canvas_step(steps_fp, &first_step, "detail_note_edit", &host1, &ref_host1, inst, ok5, NULL, 0);

  /* Step 6: sheet_open */
  assert(basis_ui_host_enqueue_press(&host1, inst, open_sheet_id) == 1);
  assert(basis_ui_host_enqueue_press(&ref_host1, ref_inst, open_sheet_id) == 1);
  int32_t ok6a = basis_ui_host_tick(&host1, inst);
  assert(ok6a == 1 && ref_tick_full_redraw(&ref_host1, ref_inst) == 1);
  const basis_ui_view_t *bump_v = basis_ui_host_find_by_a11y_label(&host1, "Sheet Bump");
  assert(bump_v != NULL);
  int32_t bump_id = bump_v->view_id;
  assert(basis_ui_host_enqueue_press(&host1, inst, bump_id) == 1);
  assert(basis_ui_host_enqueue_press(&ref_host1, ref_inst, bump_id) == 1);
  int32_t ok6 = ok6a && basis_ui_host_tick(&host1, inst);
  assert(ok6 == 1 && ref_tick_full_redraw(&ref_host1, ref_inst) == 1);
  write_nav_canvas_step(steps_fp, &first_step, "sheet_open", &host1, &ref_host1, inst, ok6, NULL, 0);

  /* Step 7: sheet_drag_cancel (Start -> Progress [0 layout/text] -> Cancel) */
  assert(basis_ui_host_enqueue_nav_transaction(&host1, inst, sheet_id, BASIS_UI_NAV_TX_START, 1, 0.0) == 1);
  assert(basis_ui_host_enqueue_nav_transaction(&host1, inst, sheet_id, BASIS_UI_NAV_TX_PROGRESS, 1, 0.45) == 1);
  assert(basis_ui_host_enqueue_nav_transaction(&ref_host1, ref_inst, sheet_id, BASIS_UI_NAV_TX_START, 1, 0.0) == 1);
  assert(basis_ui_host_enqueue_nav_transaction(&ref_host1, ref_inst, sheet_id, BASIS_UI_NAV_TX_PROGRESS, 1, 0.45) == 1);
  int32_t ok7a = basis_ui_host_tick(&host1, inst);
  assert(ok7a == 1 && ref_tick_full_redraw(&ref_host1, ref_inst) == 1);
  int32_t ok7_prog_zero =
      (basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_LAYOUT_SOLVES) == 0 &&
       basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_TEXT_MEASURES) == 0);
  assert(ok7_prog_zero == 1);
  assert(basis_ui_host_enqueue_nav_transaction(&host1, inst, sheet_id, BASIS_UI_NAV_TX_CANCEL, 1, 0.0) == 1);
  assert(basis_ui_host_enqueue_nav_transaction(&ref_host1, ref_inst, sheet_id, BASIS_UI_NAV_TX_CANCEL, 1, 0.0) == 1);
  int32_t ok7 = ok7a && ok7_prog_zero && basis_ui_host_tick(&host1, inst);
  assert(ok7 == 1 && ref_tick_full_redraw(&ref_host1, ref_inst) == 1);
  write_nav_canvas_step(steps_fp, &first_step, "sheet_drag_cancel", &host1, &ref_host1, inst, ok7, NULL, 0);

  /* Duplicate finalized Cancel(tx=1) queued ahead of Step 8 must be silently discarded. */
  assert(basis_ui_host_enqueue_nav_transaction(&host1, inst, sheet_id, BASIS_UI_NAV_TX_CANCEL, 1, 0.0) == 1);

  /* Step 8: sheet_drag_commit */
  assert(basis_ui_host_enqueue_nav_transaction(&host1, inst, sheet_id, BASIS_UI_NAV_TX_START, 2, 0.0) == 1);
  assert(basis_ui_host_enqueue_nav_transaction(&host1, inst, sheet_id, BASIS_UI_NAV_TX_PROGRESS, 2, 0.85) == 1);
  assert(basis_ui_host_enqueue_nav_transaction(&host1, inst, sheet_id, BASIS_UI_NAV_TX_COMMIT, 2, 0.0) == 1);
  assert(basis_ui_host_enqueue_nav_transaction(&ref_host1, ref_inst, sheet_id, BASIS_UI_NAV_TX_START, 2, 0.0) == 1);
  assert(basis_ui_host_enqueue_nav_transaction(&ref_host1, ref_inst, sheet_id, BASIS_UI_NAV_TX_PROGRESS, 2, 0.85) == 1);
  assert(basis_ui_host_enqueue_nav_transaction(&ref_host1, ref_inst, sheet_id, BASIS_UI_NAV_TX_COMMIT, 2, 0.0) == 1);
  int32_t ok8 = basis_ui_host_tick(&host1, inst);
  assert(ok8 == 1 && ref_tick_full_redraw(&ref_host1, ref_inst) == 1);
  write_nav_canvas_step(steps_fp, &first_step, "sheet_drag_commit", &host1, &ref_host1, inst, ok8, NULL, 0);

  /* Step 9: nav_swipe_cancel (Start -> Progress [0 layout/text] -> Cancel) */
  assert(basis_ui_host_enqueue_nav_transaction(&host1, inst, nav_id, BASIS_UI_NAV_TX_START, 1, 0.0) == 1);
  assert(basis_ui_host_enqueue_nav_transaction(&host1, inst, nav_id, BASIS_UI_NAV_TX_PROGRESS, 1, 0.40) == 1);
  assert(basis_ui_host_enqueue_nav_transaction(&ref_host1, ref_inst, nav_id, BASIS_UI_NAV_TX_START, 1, 0.0) == 1);
  assert(basis_ui_host_enqueue_nav_transaction(&ref_host1, ref_inst, nav_id, BASIS_UI_NAV_TX_PROGRESS, 1, 0.40) == 1);
  int32_t ok9a = basis_ui_host_tick(&host1, inst);
  assert(ok9a == 1 && ref_tick_full_redraw(&ref_host1, ref_inst) == 1);
  int32_t ok9_prog_zero =
      (basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_LAYOUT_SOLVES) == 0 &&
       basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_TEXT_MEASURES) == 0);
  assert(ok9_prog_zero == 1);
  assert(basis_ui_host_enqueue_nav_transaction(&host1, inst, nav_id, BASIS_UI_NAV_TX_CANCEL, 1, 0.0) == 1);
  assert(basis_ui_host_enqueue_nav_transaction(&ref_host1, ref_inst, nav_id, BASIS_UI_NAV_TX_CANCEL, 1, 0.0) == 1);
  int32_t ok9 = ok9a && ok9_prog_zero && basis_ui_host_tick(&host1, inst);
  assert(ok9 == 1 && ref_tick_full_redraw(&ref_host1, ref_inst) == 1);
  write_nav_canvas_step(steps_fp, &first_step, "nav_swipe_cancel", &host1, &ref_host1, inst, ok9, NULL, 0);

  /* Stale finalized Commit(tx=1) queued ahead of Step 10 must be silently discarded. */
  assert(basis_ui_host_enqueue_nav_transaction(&host1, inst, nav_id, BASIS_UI_NAV_TX_COMMIT, 1, 0.0) == 1);

  /* Step 10: canvas_multitouch_drag (sync 3-bit arbitration: 7, 7, 5, 5, 1) */
  int32_t arb10[5] = {
      basis_ui_host_canvas_pointer(&host1, inst, chart_id, 1, BASIS_UI_CANVAS_POINTER_DOWN, 40.0, 70.0),
      basis_ui_host_canvas_pointer(&host1, inst, chart_id, 1, BASIS_UI_CANVAS_POINTER_MOVE, 88.0, 70.0),
      basis_ui_host_canvas_pointer(&host1, inst, chart_id, 2, BASIS_UI_CANVAS_POINTER_DOWN, 120.0, 70.0),
      basis_ui_host_canvas_pointer(&host1, inst, chart_id, 1, BASIS_UI_CANVAS_POINTER_UP, 88.0, 70.0),
      basis_ui_host_canvas_pointer(&host1, inst, chart_id, 2, BASIS_UI_CANVAS_POINTER_UP, 120.0, 70.0)};
  assert(arb10[0] == 7 && arb10[1] == 7 && arb10[2] == 5 && arb10[3] == 5 && arb10[4] == 1);
  assert(basis_ui_host_canvas_pointer(&ref_host1, ref_inst, chart_id, 1, BASIS_UI_CANVAS_POINTER_DOWN, 40.0, 70.0) == 7);
  assert(basis_ui_host_canvas_pointer(&ref_host1, ref_inst, chart_id, 1, BASIS_UI_CANVAS_POINTER_MOVE, 88.0, 70.0) == 7);
  assert(basis_ui_host_canvas_pointer(&ref_host1, ref_inst, chart_id, 2, BASIS_UI_CANVAS_POINTER_DOWN, 120.0, 70.0) == 5);
  assert(basis_ui_host_canvas_pointer(&ref_host1, ref_inst, chart_id, 1, BASIS_UI_CANVAS_POINTER_UP, 88.0, 70.0) == 5);
  assert(basis_ui_host_canvas_pointer(&ref_host1, ref_inst, chart_id, 2, BASIS_UI_CANVAS_POINTER_UP, 120.0, 70.0) == 1);
  int32_t ok10 = basis_ui_host_tick(&host1, inst);
  assert(ok10 == 1 && ref_tick_full_redraw(&ref_host1, ref_inst) == 1);
  write_nav_canvas_step(steps_fp, &first_step, "canvas_multitouch_drag", &host1, &ref_host1, inst, ok10, arb10, 5);

  /* Step 11: canvas_blank_parent_scroll */
  int32_t arb11[2] = {
      basis_ui_host_canvas_pointer(&host1, inst, chart_id, 3, BASIS_UI_CANVAS_POINTER_DOWN, 280.0, 110.0),
      basis_ui_host_canvas_pointer(&host1, inst, chart_id, 3, BASIS_UI_CANVAS_POINTER_UP, 280.0, 110.0)};
  assert(arb11[0] == 0 && arb11[1] == 0);
  assert(basis_ui_host_canvas_pointer(&ref_host1, ref_inst, chart_id, 3, BASIS_UI_CANVAS_POINTER_DOWN, 280.0, 110.0) == 0);
  assert(basis_ui_host_canvas_pointer(&ref_host1, ref_inst, chart_id, 3, BASIS_UI_CANVAS_POINTER_UP, 280.0, 110.0) == 0);
  assert(basis_ui_host_enqueue_scroll(&host1, inst, detail_scroll_id, 0.0, 64.0, 0.0, 0.0, 1, 0) == 1);
  assert(basis_ui_host_enqueue_scroll(&ref_host1, ref_inst, detail_scroll_id, 0.0, 64.0, 0.0, 0.0, 1, 0) == 1);
  int32_t ok11 = basis_ui_host_tick(&host1, inst);
  assert(ok11 == 1 && ref_tick_full_redraw(&ref_host1, ref_inst) == 1);
  write_nav_canvas_step(steps_fp, &first_step, "canvas_blank_parent_scroll", &host1, &ref_host1, inst, ok11, arb11, 2);

  /* Step 12: canvas_a11y_increment */
  assert(basis_ui_host_enqueue_canvas_a11y_action(&host1, inst, chart_id, BASIS_UI_CANVAS_ACTION_INCREMENT, 1) == 1);
  assert(basis_ui_host_enqueue_canvas_a11y_action(&ref_host1, ref_inst, chart_id, BASIS_UI_CANVAS_ACTION_INCREMENT, 1) == 1);
  int32_t ok12 = basis_ui_host_tick(&host1, inst);
  assert(ok12 == 1 && ref_tick_full_redraw(&ref_host1, ref_inst) == 1);
  write_nav_canvas_step(steps_fp, &first_step, "canvas_a11y_increment", &host1, &ref_host1, inst, ok12, NULL, 0);

  /* Step 13: canvas_idle_noop */
  int32_t ok13 = basis_ui_host_tick(&host1, inst);
  assert(ok13 == 1 && ref_tick_full_redraw(&ref_host1, ref_inst) == 1);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_OPS) == 0);
  write_nav_canvas_step(steps_fp, &first_step, "canvas_idle_noop", &host1, &ref_host1, inst, ok13, NULL, 0);

  /* Step 14: canvas_delete_last_clear */
  assert(basis_ui_host_enqueue_canvas_a11y_action(&host1, inst, chart_id, BASIS_UI_CANVAS_ACTION_DELETE, 1) == 1);
  assert(basis_ui_host_enqueue_canvas_a11y_action(&ref_host1, ref_inst, chart_id, BASIS_UI_CANVAS_ACTION_DELETE, 1) == 1);
  int32_t ok14 = basis_ui_host_tick(&host1, inst);
  assert(ok14 == 1 && ref_tick_full_redraw(&ref_host1, ref_inst) == 1);
  write_nav_canvas_step(steps_fp, &first_step, "canvas_delete_last_clear", &host1, &ref_host1, inst, ok14, NULL, 0);

  /* Step 15: env_rotate_keyboard_font_scale */
  assert(basis_ui_host_enqueue_environment_ext(
             &host1, inst, 1, 600.0, 390.0, 2.0, 0.0, 44.0, 21.0, 44.0, 120.0, 1.5) == 1);
  assert(basis_ui_host_enqueue_environment_ext(
             &ref_host1, ref_inst, 1, 600.0, 390.0, 2.0, 0.0, 44.0, 21.0, 44.0, 120.0, 1.5) == 1);
  int32_t ok15 = basis_ui_host_tick(&host1, inst);
  assert(ok15 == 1 && ref_tick_full_redraw(&ref_host1, ref_inst) == 1);
  write_nav_canvas_step(steps_fp, &first_step, "env_rotate_keyboard_font_scale", &host1, &ref_host1, inst, ok15, NULL, 0);

  /* Step 16: canvas_backing_lost_recover */
  assert(basis_ui_host_enqueue_canvas_backing_lost(&host1, inst, spark_id) == 1);
  int32_t ok16 = basis_ui_host_tick(&host1, inst);
  assert(ok16 == 1 && ref_tick_full_redraw(&ref_host1, ref_inst) == 1);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_LAYOUT_SOLVES) == 0);
  write_nav_canvas_step(steps_fp, &first_step, "canvas_backing_lost_recover", &host1, &ref_host1, inst, ok16, NULL, 0);

  /* Step 17: nav_commit_reject_resync */
  assert(basis_ui_host_enqueue_nav_transaction(&host1, inst, nav_id, BASIS_UI_NAV_TX_START, 2, 0.0) == 1);
  assert(basis_ui_host_enqueue_nav_transaction(&host1, inst, nav_id, BASIS_UI_NAV_TX_PROGRESS, 2, 0.90) == 1);
  assert(basis_ui_host_enqueue_nav_transaction(&host1, inst, nav_id, BASIS_UI_NAV_TX_COMMIT, 2, 0.0) == 1);
  assert(basis_ui_host_enqueue_nav_transaction(&ref_host1, ref_inst, nav_id, BASIS_UI_NAV_TX_START, 2, 0.0) == 1);
  assert(basis_ui_host_enqueue_nav_transaction(&ref_host1, ref_inst, nav_id, BASIS_UI_NAV_TX_PROGRESS, 2, 0.90) == 1);
  assert(basis_ui_host_enqueue_nav_transaction(&ref_host1, ref_inst, nav_id, BASIS_UI_NAV_TX_COMMIT, 2, 0.0) == 1);
  host1.reject_next = 1;
  int32_t ok17_rej = basis_ui_host_tick(&host1, inst);
  assert(ok17_rej == 0);
  /* Departing detail page stays live while rejected: 2 canvases & 2 nav overlays still active! */
  assert(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_CANVASES) == 2);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_NAV_OVERLAYS) == 2);
  int32_t ok17_resync = basis_ui_host_tick(&host1, inst);
  assert(ok17_resync == 1 && ref_tick_full_redraw(&ref_host1, ref_inst) == 1);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_CANVASES) == 0);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_NAV_OVERLAYS) == 1);
  int32_t ok17 = (!ok17_rej && ok17_resync) ? 1 : 0;
  write_nav_canvas_step(steps_fp, &first_step, "nav_commit_reject_resync", &host1, &ref_host1, inst, ok17, NULL, 0);

  /* Step 18: repush_and_reconnect_host2 */
  const basis_ui_view_t *open4_again_v = basis_ui_host_find_by_a11y_label(&host1, "Open Item 4");
  assert(open4_again_v != NULL);
  int32_t open4_again_id = open4_again_v->view_id;
  assert(basis_ui_host_enqueue_press(&host1, inst, open4_again_id) == 1);
  assert(basis_ui_host_enqueue_press(&ref_host1, ref_inst, open4_again_id) == 1);
  int32_t ok18a = basis_ui_host_tick(&host1, inst);
  assert(ok18a == 1 && ref_tick_full_redraw(&ref_host1, ref_inst) == 1);

  basis_ui_host_destroy_views(&host1);
  basis_ui_install(basis_ui_host_callbacks(&host1));
  int32_t reconnected =
      basis_ui_reconnect(inst, 2, 390.0, 600.0, 2.0, 0, 20.0, 0.0, 16.0, 0.0);
  basis_ui_install((BasisUiCallbacks){0});
  assert(reconnected == 1);
  int old_pool_clean = basis_text_pool_is_clean(&host1.pool) && host1.view_count == 0U;
  assert(old_pool_clean == 1);
  assert(host1.destroyed_text_objs == host1.pool.alloc_count);

  basis_ui_host_destroy_views(&ref_host1);
  basis_ui_install(basis_ui_host_callbacks(&ref_host1));
  assert(basis_ui_reconnect(ref_inst, 2, 390.0, 600.0, 2.0, 0, 20.0, 0.0, 16.0, 0.0) == 1);
  basis_ui_install((BasisUiCallbacks){0});
  assert(basis_text_pool_is_clean(&ref_host1.pool) && ref_host1.view_count == 0U);

  basis_ui_host_t host2;
  basis_ui_host_t ref_host2;
  assert(basis_ui_host_init(&host2, 2, 5000) == BASIS_TEXT_POOL_OK);
  assert(basis_ui_host_init(&ref_host2, 2, 5000) == BASIS_TEXT_POOL_OK);
  int32_t ok18_tick = basis_ui_host_tick(&host2, inst);
  assert(ok18_tick == 1 && ref_tick_full_redraw(&ref_host2, ref_inst) == 1);

  int host2_ids_fresh = 1;
  for (size_t i = 0; i < host2.view_count; i++) {
    const basis_ui_view_t *v = host2.views[i];
    if (v->has_shaped_text && v->shaped_text_id > 0 && v->shaped_text_id < 5000) {
      host2_ids_fresh = 0;
    }
    for (size_t j = 0; j < v->canvas_held_text_count; j++) {
      if (v->canvas_held_text_ids[j] < 5000) {
        host2_ids_fresh = 0;
      }
      assert(basis_text_pool_is_live(&host2.pool, v->canvas_held_text_ids[j]));
    }
  }
  assert(host2_ids_fresh == 1);
  int32_t ok18 = (ok18a && reconnected && ok18_tick && host2_ids_fresh) ? 1 : 0;
  write_nav_canvas_step(steps_fp, &first_step, "repush_and_reconnect_host2", &host2, &ref_host2, inst, ok18, NULL, 0);

  /* Step 19: dispose_active_multitouch_and_sheet (open sheet + 2 active canvas pointers -> direct dispose strictly clean!) */
  const basis_ui_view_t *open_sheet2_v = basis_ui_host_find_by_a11y_label(&host2, "Open Sheet");
  assert(open_sheet2_v != NULL);
  int32_t open_sheet2_id = open_sheet2_v->view_id;
  assert(basis_ui_host_enqueue_press(&host2, inst, open_sheet2_id) == 1);
  int32_t ok19a = basis_ui_host_tick(&host2, inst);
  assert(ok19a == 1);

  const basis_ui_view_t *chart2_v = basis_ui_host_find_by_a11y_label(&host2, "Chart Canvas");
  assert(chart2_v != NULL);
  int32_t chart2_id = chart2_v->view_id;
  int32_t arb19[2] = {
      basis_ui_host_canvas_pointer(&host2, inst, chart2_id, 1, BASIS_UI_CANVAS_POINTER_DOWN, 40.0, 70.0),
      basis_ui_host_canvas_pointer(&host2, inst, chart2_id, 2, BASIS_UI_CANVAS_POINTER_DOWN, 120.0, 70.0)};
  assert(arb19[0] == 7 && arb19[1] == 5);

  basis_ui_host_destroy_views(&host2);
  basis_ui_install(basis_ui_host_callbacks(&host2));
  int32_t disposed_strict_clean = basis_ui_dispose(inst);
  basis_ui_install((BasisUiCallbacks){0});
  assert(disposed_strict_clean == 1);
  int new_pool_clean = basis_text_pool_is_clean(&host2.pool) && host2.view_count == 0U;
  assert(new_pool_clean == 1);
  assert(host2.destroyed_text_objs == host2.pool.alloc_count);

  basis_ui_host_destroy_views(&ref_host2);
  basis_ui_install(basis_ui_host_callbacks(&ref_host2));
  assert(basis_ui_dispose(ref_inst) == 1);
  basis_ui_install((BasisUiCallbacks){0});
  assert(basis_text_pool_is_clean(&ref_host2.pool) && ref_host2.view_count == 0U);

  fputs(",\n", steps_fp);
  basis_ui_host_write_nav_canvas_step_json(
      steps_fp,
      "dispose_active_multitouch_and_sheet",
      &host2,
      NULL,
      (ok19a && disposed_strict_clean) ? 1 : 0,
      0,
      0,
      0,
      arb19,
      2);

  if (fp != NULL) {
    fprintf(
        fp,
        "{\"final_app_clean\":%s,\"final_strictly_clean\":%s,"
        "\"final_old_pool_clean\":%s,\"final_new_pool_clean\":%s,\"steps\":[\n",
        disposed_strict_clean ? "true" : "false",
        disposed_strict_clean ? "true" : "false",
        old_pool_clean ? "true" : "false",
        new_pool_clean ? "true" : "false");
    rewind(steps_fp);
    char chunk[4096];
    size_t n;
    while ((n = fread(chunk, 1, sizeof(chunk), steps_fp)) > 0) {
      assert(fwrite(chunk, 1, n, fp) == n);
    }
    fputs("\n]}", fp);
    fclose(fp);
  }

  fclose(steps_fp);
  assert(basis_ui_host_deinit(&host1) == 0);
  assert(basis_ui_host_deinit(&host2) == 0);
  assert(basis_ui_host_deinit(&ref_host1) == 0);
  assert(basis_ui_host_deinit(&ref_host2) == 0);
  assert(basis_ui_select_root(BASIS_UI_ROOT_SHOWCASE) == 1);
}

static void test_endurance_200_rounds_and_rss(void) {
  assert(basis_ui_select_root(BASIS_UI_ROOT_ENDURANCE_COMPOSITE) == 1);

  uint64_t rss_checkpoints[5] = {0ULL, 0ULL, 0ULL, 0ULL, 0ULL};
  int32_t normal_teardowns = 0;
  int32_t abrupt_teardowns = 0;

  for (int32_t round = 0; round < 200; round++) {
    basis_ui_host_t host;
    assert(basis_ui_host_init(&host, 1, 1) == BASIS_TEXT_POOL_OK);
    int32_t dark = round & 1;
    int32_t inst = basis_ui_mount(1, 390.0, 700.0, 2.0, dark, 20.0, 0.0, 16.0, 0.0);
    assert(inst > 0);
    assert(basis_ui_host_tick(&host, inst) == 1);

    assert(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_CALLBACKS) > 0);
    assert(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_NAV_OVERLAYS) == 1);
    assert(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_CANVASES) == 0);
    assert(basis_ui_stat(inst, BASIS_UI_STAT_VL_MOUNTED_ROWS) <= 14);

    const basis_ui_view_t *vl = basis_ui_host_find_by_a11y_label(&host, "Endurance Virtual List");
    const basis_ui_view_t *card_btn = basis_ui_host_find_by_a11y_label(&host, "Endurance Card Action");
    const basis_ui_view_t *row1_in = basis_ui_host_find_by_a11y_label(&host, "Endurance Row Input 1");
    assert(vl != NULL && card_btn != NULL && row1_in != NULL);
    int32_t vl_id = vl->view_id;
    int32_t card_btn_id = card_btn->view_id;
    int32_t row1_in_id = row1_in->view_id;

    char edit_buf[32];
    int edit_len = snprintf(edit_buf, sizeof(edit_buf), "R%" PRId32, round);
    assert(edit_len > 0 && (size_t)edit_len < sizeof(edit_buf));

    assert(basis_ui_host_enqueue_press(&host, inst, card_btn_id) == 1);
    assert(basis_ui_host_enqueue_text_input_snapshot_utf8(
               &host, inst, row1_in_id, edit_buf, edit_len, edit_len, -1, -1, 1) == 1);
    double scroll_y = 600.0 + (double)(round % 20) * 120.0;
    assert(basis_ui_host_enqueue_scroll(&host, inst, vl_id, 0.0, scroll_y, 366.0, 560.0, 1, 0) == 1);
    assert(basis_ui_host_tick(&host, inst) == 1);
    assert(basis_ui_stat(inst, BASIS_UI_STAT_VL_MOUNTED_ROWS) <= 14);
    int32_t home_callbacks = basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_CALLBACKS);
    assert(home_callbacks > 0);

    /* Reject-next-frame + push detail page -> reject fails, recovery tick mounts detail + canvas. */
    const basis_ui_view_t *push_btn = basis_ui_host_find_by_a11y_label(&host, "Endurance Push Detail");
    assert(push_btn != NULL);
    host.reject_next = 1;
    assert(basis_ui_host_enqueue_press(&host, inst, push_btn->view_id) == 1);
    assert(basis_ui_host_tick(&host, inst) == 0);
    assert(host.rejected_frames == 1);
    assert(basis_ui_host_tick(&host, inst) == 1);
    assert(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_CANVASES) == 1);
    assert(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_NAV_OVERLAYS) == 2);

    /* Open bottom sheet and invoke sheet button callback. */
    const basis_ui_view_t *open_sheet = basis_ui_host_find_by_a11y_label(&host, "Endurance Open Sheet");
    assert(open_sheet != NULL);
    assert(basis_ui_host_enqueue_press(&host, inst, open_sheet->view_id) == 1);
    assert(basis_ui_host_tick(&host, inst) == 1);

    const basis_ui_view_t *sheet_act = basis_ui_host_find_by_a11y_label(&host, "Endurance Sheet Action");
    assert(sheet_act != NULL);
    assert(basis_ui_host_enqueue_press(&host, inst, sheet_act->view_id) == 1);
    assert(basis_ui_host_tick(&host, inst) == 1);

    /* Synchronous @locus canvas pointer capture + drag + dirty-rect redraw. */
    const basis_ui_view_t *canvas_v = basis_ui_host_find_by_a11y_label(&host, "Endurance Canvas");
    assert(canvas_v != NULL);
    int32_t canvas_id = canvas_v->view_id;
    assert(basis_ui_host_canvas_pointer(&host, inst, canvas_id, 1, BASIS_UI_CANVAS_POINTER_DOWN, 40.0, 60.0) == 7);
    assert(basis_ui_host_canvas_pointer(&host, inst, canvas_id, 1, BASIS_UI_CANVAS_POINTER_MOVE, 96.0, 60.0) == 7);
    assert(basis_ui_host_tick(&host, inst) == 1);

    /* Alternate teardown paths across even/odd rounds. */
    if ((round % 2) == 0) {
      assert(basis_ui_host_canvas_pointer(&host, inst, canvas_id, 1, BASIS_UI_CANVAS_POINTER_UP, 96.0, 60.0) >= 1);
      const basis_ui_view_t *close_btn = basis_ui_host_find_by_a11y_label(&host, "Endurance Sheet Close");
      assert(close_btn != NULL);
      assert(basis_ui_host_enqueue_press(&host, inst, close_btn->view_id) == 1);
      assert(basis_ui_host_tick(&host, inst) == 1);
      const basis_ui_view_t *pop_btn = basis_ui_host_find_by_a11y_label(&host, "Endurance Pop Detail");
      assert(pop_btn != NULL);
      assert(basis_ui_host_enqueue_press(&host, inst, pop_btn->view_id) == 1);
      assert(basis_ui_host_tick(&host, inst) == 1);
      assert(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_CANVASES) == 0);
      assert(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_NAV_OVERLAYS) == 1);
      assert(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_CALLBACKS) == home_callbacks);
      normal_teardowns += 1;
    } else {
      assert(basis_ui_host_canvas_pointer(&host, inst, canvas_id, 1, BASIS_UI_CANVAS_POINTER_MOVE, 116.0, 60.0) == 7);
      abrupt_teardowns += 1;
    }

    basis_ui_host_destroy_views(&host);
    basis_ui_install(basis_ui_host_callbacks(&host));
    int32_t disposed = basis_ui_dispose(inst);
    basis_ui_install((BasisUiCallbacks){0});
    if (disposed != 1) {
      fprintf(stderr, "FAIL: endurance round %" PRId32 " basis_ui_dispose returned %" PRId32 " (not strictly clean)\n", round, disposed);
      exit(1);
    }
    if (host.view_count != 0U ||
        !basis_text_pool_is_clean(&host.pool) ||
        host.pool.active_count != 0 ||
        host.pool.violation_count != 0 ||
        host.pool.premature_release_count != 0 ||
        host.destroyed_text_objs != host.pool.alloc_count) {
      fprintf(
          stderr,
          "FAIL: endurance round %" PRId32 " host leak: views=%zu pool_active=%zu violations=%" PRId32 "\n",
          round,
          host.view_count,
          host.pool.active_count,
          host.pool.violation_count);
      exit(1);
    }
    assert(basis_ui_host_deinit(&host) == 0);

    if (round == 39) {
      rss_checkpoints[0] = sample_process_rss_bytes();
    } else if (round == 79) {
      rss_checkpoints[1] = sample_process_rss_bytes();
    } else if (round == 119) {
      rss_checkpoints[2] = sample_process_rss_bytes();
    } else if (round == 159) {
      rss_checkpoints[3] = sample_process_rss_bytes();
    } else if (round == 199) {
      rss_checkpoints[4] = sample_process_rss_bytes();
    }
  }

  assert(normal_teardowns == 100 && abrupt_teardowns == 100);
  uint64_t peak_rss = sample_process_peak_rss_bytes();
  for (int i = 0; i < 5; i++) {
    if (rss_checkpoints[i] == 0ULL) {
      fprintf(stderr, "FAIL: RSS checkpoint %d returned 0 bytes\n", i);
      exit(1);
    }
  }

  uint64_t r40 = rss_checkpoints[0];
  uint64_t r80 = rss_checkpoints[1];
  uint64_t r120 = rss_checkpoints[2];
  uint64_t r160 = rss_checkpoints[3];
  uint64_t r200 = rss_checkpoints[4];
  int64_t net_delta = (int64_t)r200 - (int64_t)r40;

  int rss_stable = 1;
#if !BASIS_UNDER_ASAN
  uint64_t max_growth = 16ULL * 1024ULL * 1024ULL;
  uint64_t quarter_r40 = r40 / 4ULL;
  if (quarter_r40 > max_growth) {
    max_growth = quarter_r40;
  }
  const uint64_t one_mib = 1024ULL * 1024ULL;
  int net_ok = (net_delta <= (int64_t)max_growth);
  int monotonic_linear_leak =
      (r80 > r40 && (r80 - r40) > one_mib) &&
      (r120 > r80 && (r120 - r80) > one_mib) &&
      (r160 > r120 && (r160 - r120) > one_mib) &&
      (r200 > r160 && (r200 - r160) > one_mib);
  rss_stable = (net_ok && !monotonic_linear_leak) ? 1 : 0;
#endif

  printf(
      "C11 endurance 200-round summary: endurance_rounds=200 "
      "rss_40=%" PRIu64 " rss_80=%" PRIu64 " rss_120=%" PRIu64
      " rss_160=%" PRIu64 " rss_200=%" PRIu64 " peak_rss=%" PRIu64
      " net_delta=%" PRId64 " rss_stable=%d asan=%d clean=1\n",
      r40,
      r80,
      r120,
      r160,
      r200,
      peak_rss,
      net_delta,
      rss_stable,
      BASIS_UNDER_ASAN);

  if (!rss_stable) {
    fprintf(
        stderr,
        "FAIL: C11 endurance RSS instability detected (rss_40=%" PRIu64
        ", rss_80=%" PRIu64 ", rss_120=%" PRIu64 ", rss_160=%" PRIu64
        ", rss_200=%" PRIu64 ", net_delta=%" PRId64 ")\n",
        r40,
        r80,
        r120,
        r160,
        r200,
        net_delta);
    exit(1);
  }

  assert(basis_ui_select_root(BASIS_UI_ROOT_SHOWCASE) == 1);
}

static int decode_next_utf8_cp(const char **p, uint32_t *out_cp) {
  const unsigned char *s = (const unsigned char *)(*p);
  if (s[0] == 0U) {
    return 0;
  }
  if (s[0] < 0x80U) {
    *out_cp = (uint32_t)s[0];
    *p += 1;
    return 1;
  }
  if ((s[0] & 0xE0U) == 0xC0U && (s[1] & 0xC0U) == 0x80U) {
    *out_cp = ((uint32_t)(s[0] & 0x1FU) << 6) | (uint32_t)(s[1] & 0x3FU);
    *p += 2;
    return 1;
  }
  if ((s[0] & 0xF0U) == 0xE0U && (s[1] & 0xC0U) == 0x80U && (s[2] & 0xC0U) == 0x80U) {
    *out_cp = ((uint32_t)(s[0] & 0x0FU) << 12) |
              ((uint32_t)(s[1] & 0x3FU) << 6) |
              (uint32_t)(s[2] & 0x3FU);
    *p += 3;
    return 1;
  }
  if ((s[0] & 0xF8U) == 0xF0U && (s[1] & 0xC0U) == 0x80U &&
      (s[2] & 0xC0U) == 0x80U && (s[3] & 0xC0U) == 0x80U) {
    *out_cp = ((uint32_t)(s[0] & 0x07U) << 18) |
              ((uint32_t)(s[1] & 0x3FU) << 12) |
              ((uint32_t)(s[2] & 0x3FU) << 6) |
              (uint32_t)(s[3] & 0x3FU);
    *p += 4;
    return 1;
  }
  return -1;
}

static int utf16_equals_utf8(const uint16_t *u16, int32_t u16_len, const char *utf8) {
  if (utf8 == NULL || u16_len < 0) {
    return 0;
  }
  int32_t idx = 0;
  const char *p = utf8;
  uint32_t cp = 0U;
  int st = 0;
  while ((st = decode_next_utf8_cp(&p, &cp)) == 1) {
    if (cp <= 0xFFFFU) {
      if (idx >= u16_len || u16[idx] != (uint16_t)cp) {
        return 0;
      }
      idx += 1;
    } else if (cp <= 0x10FFFFU) {
      uint32_t v = cp - 0x10000U;
      uint16_t hi = (uint16_t)(0xD800U + (v >> 10));
      uint16_t lo = (uint16_t)(0xDC00U + (v & 0x3FFU));
      if (idx + 1 >= u16_len || u16[idx] != hi || u16[idx + 1] != lo) {
        return 0;
      }
      idx += 2;
    } else {
      return 0;
    }
  }
  if (st < 0) {
    return 0;
  }
  return idx == u16_len;
}

typedef struct default_root_scan {
  int max_depth;
  int text_count;
  int button_count;
  int32_t first_button_id;
} default_root_scan_t;

static void scan_default_root_subtree(
    const basis_ui_host_t *host,
    int32_t view_id,
    int depth,
    default_root_scan_t *out) {
  if (depth > 64) {
    return;
  }
  const basis_ui_view_t *v = basis_ui_host_find_view(host, view_id);
  if (v == NULL) {
    return;
  }
  if (depth > out->max_depth) {
    out->max_depth = depth;
  }
  if (v->kind == BASIS_UI_VIEW_TEXT) {
    out->text_count += 1;
  } else if (v->kind == BASIS_UI_VIEW_BUTTON) {
    out->button_count += 1;
    if (out->first_button_id <= 0) {
      out->first_button_id = v->view_id;
    }
  }
  for (size_t i = 0; i < v->child_count; i++) {
    scan_default_root_subtree(host, v->children[i], depth + 1, out);
  }
}

static void run_verify_default_root(
    const char *expect_button,
    const char *expect_label,
    const char *expect_before,
    const char *expect_after) {
  /* Do NOT call basis_ui_select_root: directly mount the active default root. */
  int32_t inst = basis_ui_mount(1, 390.0, 844.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
  if (inst <= 0) {
    fprintf(stderr, "FAIL: default root basis_ui_mount returned %" PRId32 "\n", inst);
    exit(1);
  }
  basis_ui_host_t host1;
  assert(basis_ui_host_init(&host1, 1, 1) == BASIS_TEXT_POOL_OK);

  if (basis_ui_host_tick(&host1, inst) != 1) {
    fprintf(stderr, "FAIL: default root initial tick failed\n");
    exit(1);
  }

  default_root_scan_t scan = {0, 0, 0, 0};
  for (size_t i = 0; i < host1.root_child_count; i++) {
    scan_default_root_subtree(&host1, host1.root_children[i], 1, &scan);
  }
  if (scan.max_depth < 2 || scan.text_count < 1 || scan.button_count < 1) {
    fprintf(
        stderr,
        "FAIL: default root tree requirements not met (depth=%d texts=%d buttons=%d views=%zu)\n",
        scan.max_depth,
        scan.text_count,
        scan.button_count,
        host1.view_count);
    exit(1);
  }
  for (size_t i = 0; i < host1.view_count; i++) {
    const basis_ui_view_t *v = host1.views[i];
    if (v->has_shaped_text) {
      assert(basis_text_pool_is_live(&host1.pool, v->shaped_text_id));
    }
  }

  /* Idle frame: 0 ops, 0 layout solves, 0 text measures. */
  assert(basis_ui_host_tick(&host1, inst) == 1);
  if (basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_OPS) != 0 ||
      basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_LAYOUT_SOLVES) != 0 ||
      basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_TEXT_MEASURES) != 0) {
    fprintf(
        stderr,
        "FAIL: default root idle frame was not noop (ops=%" PRId32 " layout=%" PRId32
        " measures=%" PRId32 ")\n",
        basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_OPS),
        basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_LAYOUT_SOLVES),
        basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_TEXT_MEASURES));
    exit(1);
  }

  int32_t target_btn_id = scan.first_button_id;
  if (expect_button != NULL) {
    const basis_ui_view_t *btn = basis_ui_host_find_by_a11y_label(&host1, expect_button);
    if (btn == NULL || btn->kind != BASIS_UI_VIEW_BUTTON) {
      fprintf(stderr, "FAIL: expected button '%s' not found in default root\n", expect_button);
      exit(1);
    }
    target_btn_id = btn->view_id;
  }

  if (expect_label != NULL) {
    const basis_ui_view_t *lbl = basis_ui_host_find_by_a11y_label(&host1, expect_label);
    if (lbl == NULL) {
      fprintf(stderr, "FAIL: expected label '%s' not found before press\n", expect_label);
      exit(1);
    }
    if (expect_before != NULL && !utf16_equals_utf8(lbl->text, lbl->text_len, expect_before)) {
      fprintf(
          stderr,
          "FAIL: label '%s' before press did not match expected '%s'\n",
          expect_label,
          expect_before);
      exit(1);
    }
  }

  /* Trigger real Press event on discovered button and verify committed mutation. */
  assert(basis_ui_host_enqueue_press(&host1, inst, target_btn_id) == 1);
  assert(basis_ui_host_tick(&host1, inst) == 1);
  int32_t press_ops = basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_OPS);
  if (press_ops <= 0) {
    fprintf(stderr, "FAIL: default root button press emitted %" PRId32 " ops\n", press_ops);
    exit(1);
  }

  int label_matched = 0;
  if (expect_label != NULL && expect_after != NULL) {
    const basis_ui_view_t *lbl_after = basis_ui_host_find_by_a11y_label(&host1, expect_label);
    if (lbl_after == NULL || !utf16_equals_utf8(lbl_after->text, lbl_after->text_len, expect_after)) {
      fprintf(
          stderr,
          "FAIL: label '%s' after press did not match expected '%s'\n",
          expect_label,
          expect_after);
      exit(1);
    }
    label_matched = 1;
  }

  size_t initial_views = host1.view_count;

  /* Reconnect to host_gen=2 with fresh text pool >= 5000 and verify state & pool drain. */
  basis_ui_host_destroy_views(&host1);
  basis_ui_install(basis_ui_host_callbacks(&host1));
  int32_t reconnected =
      basis_ui_reconnect(inst, 2, 430.0, 932.0, 3.0, 1, 47.0, 0.0, 34.0, 0.0);
  basis_ui_install((BasisUiCallbacks){0});
  assert(reconnected == 1);
  assert(basis_text_pool_is_clean(&host1.pool) && host1.view_count == 0U);
  assert(host1.destroyed_text_objs == host1.pool.alloc_count);
  assert(basis_ui_host_deinit(&host1) == 0);

  basis_ui_host_t host2;
  assert(basis_ui_host_init(&host2, 2, 5000) == BASIS_TEXT_POOL_OK);
  assert(basis_ui_host_tick(&host2, inst) == 1);
  assert(host2.view_count > 0U);
  for (size_t i = 0; i < host2.view_count; i++) {
    const basis_ui_view_t *v = host2.views[i];
    if (v->has_shaped_text) {
      assert(v->shaped_text_id >= 5000);
      assert(basis_text_pool_is_live(&host2.pool, v->shaped_text_id));
    }
  }
  if (expect_label != NULL && expect_after != NULL) {
    const basis_ui_view_t *lbl_h2 = basis_ui_host_find_by_a11y_label(&host2, expect_label);
    if (lbl_h2 == NULL || !utf16_equals_utf8(lbl_h2->text, lbl_h2->text_len, expect_after)) {
      fprintf(
          stderr,
          "FAIL: label '%s' after reconnect did not preserve expected '%s'\n",
          expect_label,
          expect_after);
      exit(1);
    }
  }

  /* Strict teardown without next frame. */
  basis_ui_host_destroy_views(&host2);
  basis_ui_install(basis_ui_host_callbacks(&host2));
  int32_t disposed = basis_ui_dispose(inst);
  basis_ui_install((BasisUiCallbacks){0});
  if (disposed != 1 || !basis_text_pool_is_clean(&host2.pool) || host2.view_count != 0U ||
      host2.destroyed_text_objs != host2.pool.alloc_count) {
    fprintf(
        stderr,
        "FAIL: default root dispose not strictly clean (disposed=%" PRId32
        " views=%zu pool_active=%zu violations=%" PRId32 ")\n",
        disposed,
        host2.view_count,
        host2.pool.active_count,
        host2.pool.violation_count);
    exit(1);
  }
  assert(basis_ui_host_deinit(&host2) == 0);

  printf(
      "C11 default root verification passed: depth=%d views=%zu texts=%d buttons=%d "
      "press_ops=%" PRId32 " reconnect=1 label_matched=%d clean=1\n",
      scan.max_depth,
      initial_views,
      scan.text_count,
      scan.button_count,
      press_ops,
      label_matched);
}

typedef struct {
  int32_t instance;
  int32_t iterations;
  _Atomic int32_t *dispatched;
} wake_worker_arg_t;

static void *wake_worker_thread(void *raw) {
  wake_worker_arg_t *arg = (wake_worker_arg_t *)raw;
  for (int32_t i = 0; i < arg->iterations; i++) {
    int32_t ok = basis_ui_request_frame(arg->instance);
    if (ok == 1) {
      atomic_fetch_add_explicit(arg->dispatched, 1, memory_order_relaxed);
    }
  }
  return NULL;
}

typedef struct {
  pthread_mutex_t mu;
  pthread_cond_t cv;
  int entered;
  int release;
  int exited;
  _Atomic int32_t calls;
} wake_inflight_probe_t;

static void wake_inflight_probe_cb(void *ctx, int32_t instance) {
  (void)instance;
  wake_inflight_probe_t *p = (wake_inflight_probe_t *)ctx;
  atomic_fetch_add_explicit(&p->calls, 1, memory_order_relaxed);
  pthread_mutex_lock(&p->mu);
  p->entered = 1;
  pthread_cond_broadcast(&p->cv);
  while (!p->release) {
    pthread_cond_wait(&p->cv, &p->mu);
  }
  p->exited = 1;
  pthread_cond_broadcast(&p->cv);
  pthread_mutex_unlock(&p->mu);
}

typedef struct {
  int32_t instance;
  wake_inflight_probe_t *probe;
  _Atomic int32_t *unregister_done;
} wake_unreg_thread_arg_t;

static void *wake_unreg_thread(void *raw) {
  wake_unreg_thread_arg_t *arg = (wake_unreg_thread_arg_t *)raw;
  basis_ui_unregister_wake(arg->instance, arg->probe);
  atomic_store_explicit(arg->unregister_done, 1, memory_order_release);
  return NULL;
}

static void *wake_single_call_thread(void *raw) {
  int32_t inst = *(int32_t *)raw;
  int32_t res = basis_ui_request_frame(inst);
  assert(res == 1);
  return NULL;
}

static void test_abi_wake_multithreaded_and_ownership(void) {
  /* Invalid/unregistered instances return 0 safely. */
  assert(basis_ui_request_frame(0) == 0);
  assert(basis_ui_request_frame(-1) == 0);
  assert(basis_ui_request_frame(999999) == 0);

  assert(basis_ui_select_root(BASIS_UI_ROOT_SHOWCASE) == 1);
  int32_t inst = basis_ui_mount(1, 390.0, 844.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
  assert(inst > 0);
  /* Before registering a host wake callback, request_frame returns 0 cleanly. */
  assert(basis_ui_request_frame(inst) == 0);

  basis_ui_host_t host1;
  assert(basis_ui_host_init(&host1, 1, 1) == BASIS_TEXT_POOL_OK);
  basis_ui_host_bind_wake(&host1, inst);

  /* 4 background threads fire 100 concurrent wakes each (400 total). */
  pthread_t workers[4];
  _Atomic int32_t dispatched = 0;
  wake_worker_arg_t arg = {
      .instance = inst,
      .iterations = 100,
      .dispatched = &dispatched,
  };
  for (int i = 0; i < 4; i++) {
    assert(pthread_create(&workers[i], NULL, wake_worker_thread, &arg) == 0);
  }
  for (int i = 0; i < 4; i++) {
    assert(pthread_join(workers[i], NULL) == 0);
  }
  assert(atomic_load_explicit(&dispatched, memory_order_acquire) == 400);
  assert(atomic_load_explicit(&host1.wake_count, memory_order_acquire) == 400);
  assert(atomic_load_explicit(&host1.wake_pending, memory_order_acquire) == 1);

  /* 400 concurrent wakes coalesce into exactly 1 host tick/flush; second drain is a no-op (0 polling). */
  int32_t frames_before = basis_ui_stat(inst, BASIS_UI_STAT_SUBMITTED_FRAMES);
  assert(basis_ui_host_drain_wake(&host1, inst) == 1);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_SUBMITTED_FRAMES) == frames_before + 1);
  assert(basis_ui_host_drain_wake(&host1, inst) == 0);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_SUBMITTED_FRAMES) == frames_before + 1);

  /* Ownership-checked unregister during reconnect: host2 takes over wake, stale host1 unregister MUST NOT clear host2. */
  basis_ui_host_t host2;
  assert(basis_ui_host_init(&host2, 2, 5000) == BASIS_TEXT_POOL_OK);
  basis_ui_host_bind_wake(&host2, inst);
  basis_ui_host_unbind_wake(&host1, inst);
  assert(basis_ui_request_frame(inst) == 1);
  assert(atomic_load_explicit(&host1.wake_count, memory_order_acquire) == 400);
  assert(atomic_load_explicit(&host2.wake_count, memory_order_acquire) == 1);

  /* In-flight callback drain safety: unregister MUST block until active callback exits. */
  wake_inflight_probe_t probe;
  memset(&probe, 0, sizeof(probe));
  assert(pthread_mutex_init(&probe.mu, NULL) == 0);
  assert(pthread_cond_init(&probe.cv, NULL) == 0);
  atomic_init(&probe.calls, 0);
  basis_ui_register_wake(inst, wake_inflight_probe_cb, &probe);

  pthread_t caller_tid;
  assert(pthread_create(&caller_tid, NULL, wake_single_call_thread, &inst) == 0);
  pthread_mutex_lock(&probe.mu);
  while (!probe.entered) {
    pthread_cond_wait(&probe.cv, &probe.mu);
  }
  pthread_mutex_unlock(&probe.mu);

  _Atomic int32_t unreg_done = 0;
  wake_unreg_thread_arg_t unreg_arg = {
      .instance = inst,
      .probe = &probe,
      .unregister_done = &unreg_done,
  };
  pthread_t unreg_tid;
  assert(pthread_create(&unreg_tid, NULL, wake_unreg_thread, &unreg_arg) == 0);

  /* Give unregister thread time to enter cond_wait; it MUST NOT complete while callback is in-flight. */
  struct timespec pause = {.tv_sec = 0, .tv_nsec = 20000000L};
  (void)nanosleep(&pause, NULL);
  assert(atomic_load_explicit(&unreg_done, memory_order_acquire) == 0);
  /* New request_frame while draining returns 0 immediately (never enters callback again). */
  assert(basis_ui_request_frame(inst) == 0);

  pthread_mutex_lock(&probe.mu);
  probe.release = 1;
  pthread_cond_broadcast(&probe.cv);
  pthread_mutex_unlock(&probe.mu);

  assert(pthread_join(caller_tid, NULL) == 0);
  assert(pthread_join(unreg_tid, NULL) == 0);
  assert(atomic_load_explicit(&unreg_done, memory_order_acquire) == 1);
  assert(probe.exited == 1);
  assert(atomic_load_explicit(&probe.calls, memory_order_acquire) == 1);
  assert(basis_ui_request_frame(inst) == 0);
  pthread_cond_destroy(&probe.cv);
  pthread_mutex_destroy(&probe.mu);

  /* Re-bind host2, then dispose instance -> basis_ui_dispose unregisters wake and late calls return 0. */
  basis_ui_host_bind_wake(&host2, inst);
  assert(basis_ui_request_frame(inst) == 1);
  assert(atomic_load_explicit(&host2.wake_count, memory_order_acquire) == 2);

  basis_ui_host_destroy_views(&host1);
  basis_ui_install(basis_ui_host_callbacks(&host1));
  assert(basis_ui_dispose(inst) == 1);
  basis_ui_install((BasisUiCallbacks){0});

  assert(basis_ui_request_frame(inst) == 0);
  assert(atomic_load_explicit(&host2.wake_count, memory_order_acquire) == 2);
  assert(basis_text_pool_is_clean(&host1.pool));
  assert(basis_ui_host_deinit(&host1) == 0);
  assert(basis_ui_host_deinit(&host2) == 0);
}

static int view_text_contains_ascii(const basis_ui_view_t *v, const char *needle) {
  if (v == NULL || v->text == NULL || needle == NULL) {
    return 0;
  }
  size_t nlen = strlen(needle);
  if (nlen == 0U || (size_t)v->text_len < nlen) {
    return 0;
  }
  for (size_t i = 0; i + nlen <= (size_t)v->text_len; i++) {
    int match = 1;
    for (size_t j = 0; j < nlen; j++) {
      if (v->text[i + j] != (uint16_t)(unsigned char)needle[j]) {
        match = 0;
        break;
      }
    }
    if (match) {
      return 1;
    }
  }
  return 0;
}

static void test_m01_media_forms_end_to_end(void) {
  /* 1. Wire roundtrip + negative checks for RegisterImage / UnregisterImage / TextInputSubmit. */
  {
    uint8_t ev_buf[64];
    size_t ev_len = 0U;
    basis_ui_uplink_event_t ev;
    memset(&ev, 0, sizeof(ev));
    ev.host_gen = 1;
    ev.event_seq = 1;
    ev.view_id = 9;
    ev.kind = BASIS_UI_UPLINK_TEXT_INPUT_SUBMIT;
    assert(basis_ui_wire_encode_event(&ev, ev_buf, sizeof(ev_buf), &ev_len) == BASIS_UI_WIRE_OK);
    assert(ev_len == 32U);
    basis_ui_uplink_event_t dec;
    assert(basis_ui_wire_decode_event(ev_buf, ev_len, &dec) == BASIS_UI_WIRE_OK);
    assert(dec.kind == BASIS_UI_UPLINK_TEXT_INPUT_SUBMIT && dec.view_id == 9);
    put_i32_le(ev_buf + 28, 1); /* non-zero aux */
    assert(basis_ui_wire_decode_event(ev_buf, ev_len, &dec) == BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED);

    /* RegisterImage (16) RGBA8 positive + bad byte_len negative + UnregisterImage (17). */
    uint8_t f[128];
    memset(f, 0, sizeof(f));
    /* Header 32 + RegisterImage (32 + 16 = 48) + UnregisterImage (16) = 96 */
    init_downlink_header(f, 96, 1, 1, 0, 2, 0);
    put_u16_le(f + 32, BASIS_UI_OP_REGISTER_IMAGE);
    put_i32_le(f + 36, 48);
    put_i32_le(f + 40, 7); /* image_id */
    put_i32_le(f + 44, BASIS_UI_IMAGE_FORMAT_RGBA8);
    put_i32_le(f + 48, 2);
    put_i32_le(f + 52, 2);
    put_i32_le(f + 56, 16);
    put_i32_le(f + 60, 0);
    put_u16_le(f + 80, BASIS_UI_OP_UNREGISTER_IMAGE);
    put_i32_le(f + 84, 16);
    put_i32_le(f + 88, 7);
    put_i32_le(f + 92, 0);
    assert(basis_ui_wire_validate_frame(f, 96, NULL) == BASIS_UI_WIRE_OK);
    /* Wrong RGBA8 byte_len (width=3, height=2 != 16) rejected. */
    put_i32_le(f + 48, 3);
    assert(basis_ui_wire_validate_frame(f, 96, NULL) == BASIS_UI_WIRE_ERR_INVALID_PAYLOAD);
    put_i32_le(f + 48, 2);
    /* Non-zero reserved in UnregisterImage rejected. */
    put_i32_le(f + 92, 1);
    assert(basis_ui_wire_validate_frame(f, 96, NULL) == BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED);
  }

  /* 2. Full end-to-end verification on BASIS_UI_ROOT_MEDIA_FORMS = 5. */
  assert(basis_ui_select_root(BASIS_UI_ROOT_MEDIA_FORMS) == 1);
  basis_ui_host_t host;
  assert(basis_ui_host_init(&host, 1, 1) == BASIS_TEXT_POOL_OK);
  int32_t inst = basis_ui_mount(1, 390.0, 800.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
  assert(inst > 0);
  assert(basis_ui_host_tick(&host, inst) == 1);

  assert(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_REGISTERED_IMAGES) == 3);
  assert(basis_ui_host_active_registered_image_count(&host) == 3U);

  /* Process all pending image loads (memory RGBA8, memory PNG, asset://Article.png, invalid asset, https://). */
  int32_t img_processed = basis_ui_host_process_pending_images(&host, inst);
  assert(img_processed >= 6);
  assert(basis_ui_host_tick(&host, inst) == 1);

  /* Verify real asset://Article.png (288x96) backfilled intrinsic layout size! */
  const basis_ui_view_t *asset_v = basis_ui_host_find_by_a11y_label(&host, "AssetImage");
  assert(asset_v != NULL);
  assert(asset_v->image_load_state == 1);
  assert(asset_v->image_decoded_width == 288 && asset_v->image_decoded_height == 96);
  assert(fabs(asset_v->width - 288.0) < 0.01 && fabs(asset_v->height - 96.0) < 0.01);

  /* Verify memory RGBA8 & PNG views loaded with 2x2 intrinsic backfill. */
  const basis_ui_view_t *mem_rgba_v = basis_ui_host_find_by_a11y_label(&host, "MemoryRgbaImage");
  const basis_ui_view_t *mem_png_v = basis_ui_host_find_by_a11y_label(&host, "MemoryPngImage");
  assert(mem_rgba_v != NULL && mem_rgba_v->image_load_state == 1);
  assert(mem_png_v != NULL && mem_png_v->image_load_state == 1);
  assert(fabs(mem_rgba_v->width - 2.0) < 0.01 && fabs(mem_rgba_v->height - 2.0) < 0.01);
  assert(fabs(mem_png_v->width - 2.0) < 0.01 && fabs(mem_png_v->height - 2.0) < 0.01);

  /* Verify invalid asset & blocked https:// emitted IMAGE_FAILED and failed cleanly. */
  const basis_ui_view_t *inv_v = basis_ui_host_find_by_a11y_label(&host, "InvalidAssetImage");
  const basis_ui_view_t *http_v = basis_ui_host_find_by_a11y_label(&host, "BlockedHttpImage");
  assert(inv_v != NULL && inv_v->image_load_state == -1);
  assert(http_v != NULL && http_v->image_load_state == -1);

  const basis_ui_view_t *status_v = basis_ui_host_find_by_a11y_label(&host, "MediaFormsStatus");
  assert(status_v != NULL);
  assert(view_text_contains_ascii(status_v, "loaded=3"));
  assert(view_text_contains_ascii(status_v, "failed=2"));
  assert(view_text_contains_ascii(status_v, "asset=288x96"));

  /* Verify file:///<abs_path> load and path-traversal rejection directly on C11 host. */
  {
    const char *cwd = getenv("PWD");
    assert(cwd != NULL && cwd[0] == '/');
    char file_uri[1024];
    snprintf(file_uri, sizeof(file_uri), "file://%s/platforms/shared/assets/Article.png", cwd);
    /* Inject a synthetic SetImage frame on a standalone C11 host to verify file:/// and traversal. */
    basis_ui_host_t fhost;
    assert(basis_ui_host_init(&fhost, 9, 1) == BASIS_TEXT_POOL_OK);
    uint8_t frame[2048];
    memset(frame, 0, sizeof(frame));
    size_t off = 32U;
    /* CreateView(1, Image) + CreateView(2, Image) */
    put_u16_le(frame + off + 0, BASIS_UI_OP_CREATE_VIEW);
    put_i32_le(frame + off + 4, 16);
    put_i32_le(frame + off + 8, 1);
    put_i32_le(frame + off + 12, BASIS_UI_VIEW_IMAGE);
    off += 16U;
    put_u16_le(frame + off + 0, BASIS_UI_OP_CREATE_VIEW);
    put_i32_le(frame + off + 4, 16);
    put_i32_le(frame + off + 8, 2);
    put_i32_le(frame + off + 12, BASIS_UI_VIEW_IMAGE);
    off += 16U;
    /* SetImage(1, file:///.../Article.png) */
    size_t ulen1 = strlen(file_uri);
    size_t rlen1 = (24U + ulen1 * 2U + 7U) & ~(size_t)7U;
    put_u16_le(frame + off + 0, BASIS_UI_OP_SET_IMAGE);
    put_i32_le(frame + off + 4, (int32_t)rlen1);
    put_i32_le(frame + off + 8, 1);
    put_i32_le(frame + off + 12, 1);
    put_u32_le(frame + off + 16, 0U);
    put_i32_le(frame + off + 20, (int32_t)ulen1);
    for (size_t k = 0; k < ulen1; k++) {
      put_u16_le(frame + off + 24U + k * 2U, (uint16_t)(unsigned char)file_uri[k]);
    }
    off += rlen1;
    /* SetImage(2, asset://../shared/assets/Article.png) — traversal MUST fail! */
    const char *trav_uri = "asset://../assets/Article.png";
    size_t ulen2 = strlen(trav_uri);
    size_t rlen2 = (24U + ulen2 * 2U + 7U) & ~(size_t)7U;
    put_u16_le(frame + off + 0, BASIS_UI_OP_SET_IMAGE);
    put_i32_le(frame + off + 4, (int32_t)rlen2);
    put_i32_le(frame + off + 8, 2);
    put_i32_le(frame + off + 12, 2);
    put_u32_le(frame + off + 16, 0U);
    put_i32_le(frame + off + 20, (int32_t)ulen2);
    for (size_t k = 0; k < ulen2; k++) {
      put_u16_le(frame + off + 24U + k * 2U, (uint16_t)(unsigned char)trav_uri[k]);
    }
    off += rlen2;
    init_downlink_header(frame, (uint32_t)off, 9, 1, 0, 4, BASIS_UI_FLAG_FULL_SYNC);
    assert(basis_ui_host_submit(&fhost, frame, (int32_t)off) == 1);
    assert(basis_ui_host_process_pending_images(&fhost, inst) == 2);
    const basis_ui_view_t *fv1 = basis_ui_host_find_view(&fhost, 1);
    const basis_ui_view_t *fv2 = basis_ui_host_find_view(&fhost, 2);
    assert(fv1 != NULL && fv1->image_load_state == 1 &&
           fv1->image_decoded_width == 288 && fv1->image_decoded_height == 96);
    assert(fv2 != NULL && fv2->image_load_state == -1);
    assert(basis_ui_host_deinit(&fhost) == 0);
  }

  /* Verify [Q02-P2-2]: UTF-16 surrogate pairs -> 4-byte UTF-8, lone surrogate -> IMAGE_FAILED (L-03),
   * and file:/// %XX decoding with %00 / malformed % rejection. */
  {
    static const uint8_t kPng2x2[77] = {
      0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d, 0x49, 0x48,
      0x44, 0x52, 0x00, 0x00, 0x00, 0x02, 0x00, 0x00, 0x00, 0x02, 0x08, 0x06, 0x00, 0x00,
      0x00, 0x72, 0xb6, 0x0d, 0x24, 0x00, 0x00, 0x00, 0x14, 0x49, 0x44, 0x41, 0x54, 0x78,
      0x9c, 0x63, 0xf8, 0xcf, 0xc0, 0xf0, 0x1f, 0x0c, 0x81, 0x34, 0x10, 0x30, 0xfc, 0x07,
      0x00, 0x47, 0xca, 0x08, 0xf8, 0x8b, 0x4e, 0x43, 0x85, 0x00, 0x00, 0x00, 0x00, 0x49,
      0x45, 0x4e, 0x44, 0xae, 0x42, 0x60, 0x82
    };
    long pid = (long)getpid();
    char path_emoji_space[256];
    char path_pct00[256];
    char path_pct_badhex[256];
    char path_pct_trunc[256];
    snprintf(path_emoji_space, sizeof(path_emoji_space),
             "/tmp/basis_c11_%ld_\xf0\x9f\x98\x80 space.png", pid);
    snprintf(path_pct00, sizeof(path_pct00), "/tmp/basis_c11_%ld_bad%%00.png", pid);
    snprintf(path_pct_badhex, sizeof(path_pct_badhex), "/tmp/basis_c11_%ld_bad%%ZZ.png", pid);
    snprintf(path_pct_trunc, sizeof(path_pct_trunc), "/tmp/basis_c11_%ld_bad%%2", pid);

    const char *tmp_paths[4] = {
      path_emoji_space, path_pct00, path_pct_badhex, path_pct_trunc
    };
    for (int t = 0; t < 4; t++) {
      FILE *tfp = fopen(tmp_paths[t], "wb");
      assert(tfp != NULL);
      assert(fwrite(kPng2x2, 1U, sizeof(kPng2x2), tfp) == sizeof(kPng2x2));
      assert(fclose(tfp) == 0);
    }

    /* Build UTF-16 URIs for the 6 test views. */
    uint16_t u1[256];
    size_t n1 = 0U;
    char prefix1[128];
    snprintf(prefix1, sizeof(prefix1), "file:///tmp/basis_c11_%ld_", pid);
    for (size_t k = 0; prefix1[k] != '\0'; k++) {
      u1[n1++] = (uint16_t)(unsigned char)prefix1[k];
    }
    u1[n1++] = 0xD83DU; /* U+1F600 high surrogate */
    u1[n1++] = 0xDE00U; /* U+1F600 low surrogate */
    const char *suffix1 = "%20space.png";
    for (size_t k = 0; suffix1[k] != '\0'; k++) {
      u1[n1++] = (uint16_t)(unsigned char)suffix1[k];
    }

    char uri2[320], uri3[320], uri4[320];
    snprintf(uri2, sizeof(uri2), "file://%s", path_pct00);
    snprintf(uri3, sizeof(uri3), "file://%s", path_pct_badhex);
    snprintf(uri4, sizeof(uri4), "file://%s", path_pct_trunc);

    uint16_t u5[64], u6[64];
    size_t n5 = 0U, n6 = 0U;
    const char *lone_pre = "file:///tmp/lone_";
    const char *lone_suf = ".png";
    for (size_t k = 0; lone_pre[k] != '\0'; k++) {
      u5[n5++] = (uint16_t)(unsigned char)lone_pre[k];
      u6[n6++] = (uint16_t)(unsigned char)lone_pre[k];
    }
    size_t lone_idx = n5;
    u5[n5++] = (uint16_t)'X'; /* replaced with lone high surrogate 0xD83D after wire decode */
    u6[n6++] = (uint16_t)'Y'; /* replaced with lone low surrogate 0xDE00 after wire decode */
    for (size_t k = 0; lone_suf[k] != '\0'; k++) {
      u5[n5++] = (uint16_t)(unsigned char)lone_suf[k];
      u6[n6++] = (uint16_t)(unsigned char)lone_suf[k];
    }

    basis_ui_host_t uhost;
    assert(basis_ui_host_init(&uhost, 10, 1) == BASIS_TEXT_POOL_OK);
    uint8_t uframe[4096];
    memset(uframe, 0, sizeof(uframe));
    size_t uoff = 32U;
    for (int32_t vid = 1; vid <= 6; vid++) {
      put_u16_le(uframe + uoff + 0, BASIS_UI_OP_CREATE_VIEW);
      put_i32_le(uframe + uoff + 4, 16);
      put_i32_le(uframe + uoff + 8, vid);
      put_i32_le(uframe + uoff + 12, BASIS_UI_VIEW_IMAGE);
      uoff += 16U;
    }

    uint16_t u2[320], u3[320], u4[320];
    size_t n2 = strlen(uri2), n3 = strlen(uri3), n4 = strlen(uri4);
    for (size_t k = 0; k < n2; k++) u2[k] = (uint16_t)(unsigned char)uri2[k];
    for (size_t k = 0; k < n3; k++) u3[k] = (uint16_t)(unsigned char)uri3[k];
    for (size_t k = 0; k < n4; k++) u4[k] = (uint16_t)(unsigned char)uri4[k];

    const uint16_t *uris[6] = { u1, u2, u3, u4, u5, u6 };
    const size_t ulens[6] = { n1, n2, n3, n4, n5, n6 };
    for (int32_t idx = 0; idx < 6; idx++) {
      size_t rlen = (24U + ulens[idx] * 2U + 7U) & ~(size_t)7U;
      put_u16_le(uframe + uoff + 0, BASIS_UI_OP_SET_IMAGE);
      put_i32_le(uframe + uoff + 4, (int32_t)rlen);
      put_i32_le(uframe + uoff + 8, idx + 1);
      put_i32_le(uframe + uoff + 12, idx + 1);
      put_u32_le(uframe + uoff + 16, 0U);
      put_i32_le(uframe + uoff + 20, (int32_t)ulens[idx]);
      for (size_t k = 0; k < ulens[idx]; k++) {
        put_u16_le(uframe + uoff + 24U + k * 2U, uris[idx][k]);
      }
      uoff += rlen;
    }

    init_downlink_header(uframe, (uint32_t)uoff, 10, 1, 0, 12, BASIS_UI_FLAG_FULL_SYNC);
    assert(basis_ui_host_submit(&uhost, uframe, (int32_t)uoff) == 1);
    /* Inject lone surrogates directly into view image_source buffers to exercise host-level
     * utf16_to_ascii_or_utf8_alloc rejection and L-03 IMAGE_FAILED non-hanging behavior. */
    assert(uhost.view_count == 6U);
    assert(uhost.views[4]->view_id == 5 && (size_t)uhost.views[4]->image_source_len > lone_idx);
    assert(uhost.views[5]->view_id == 6 && (size_t)uhost.views[5]->image_source_len > lone_idx);
    uhost.views[4]->image_source[lone_idx] = 0xD83DU;
    uhost.views[5]->image_source[lone_idx] = 0xDE00U;

    int32_t seq_before = uhost.next_event_seq;
    assert(basis_ui_host_process_pending_images(&uhost, inst) == 6);

    const basis_ui_view_t *uv1 = basis_ui_host_find_view(&uhost, 1);
    const basis_ui_view_t *uv2 = basis_ui_host_find_view(&uhost, 2);
    const basis_ui_view_t *uv3 = basis_ui_host_find_view(&uhost, 3);
    const basis_ui_view_t *uv4 = basis_ui_host_find_view(&uhost, 4);
    const basis_ui_view_t *uv5 = basis_ui_host_find_view(&uhost, 5);
    const basis_ui_view_t *uv6 = basis_ui_host_find_view(&uhost, 6);

    assert(uv1 != NULL && uv1->image_loaded_request_id == 1 && uv1->image_load_state == 1 &&
           uv1->image_decoded_width == 2 && uv1->image_decoded_height == 2);
    assert(uv2 != NULL && uv2->image_loaded_request_id == 2 && uv2->image_load_state == -1);
    assert(uv3 != NULL && uv3->image_loaded_request_id == 3 && uv3->image_load_state == -1);
    assert(uv4 != NULL && uv4->image_loaded_request_id == 4 && uv4->image_load_state == -1);
    assert(uv5 != NULL && uv5->image_loaded_request_id == 5 && uv5->image_load_state == -1);
    assert(uv6 != NULL && uv6->image_loaded_request_id == 6 && uv6->image_load_state == -1);
    assert(uhost.image_load_success_count == 1);
    assert(uhost.image_load_fail_count == 5);
    assert(uhost.next_event_seq == seq_before + 6);
    assert(basis_ui_host_process_pending_images(&uhost, inst) == 0);
    assert(basis_ui_host_deinit(&uhost) == 0);

    for (int t = 0; t < 4; t++) {
      (void)remove(tmp_paths[t]);
    }
  }

  /* Verify @locus.RenderOp::DrawImage pixel readback on DrawImageCanvas matches VirtualMobileHost 100%. */
  const basis_ui_view_t *canvas_v = basis_ui_host_find_by_a11y_label(&host, "DrawImageCanvas");
  assert(canvas_v != NULL && canvas_v->canvas_backing != NULL);
  assert(basis_ui_canvas_backing_sample_logical_rgba(canvas_v->canvas_backing, 10.0, 10.0) == 0xff0000ffU);
  assert(basis_ui_canvas_backing_sample_logical_rgba(canvas_v->canvas_backing, 30.0, 10.0) == 0x00ff00ffU);
  assert(basis_ui_canvas_backing_sample_logical_rgba(canvas_v->canvas_backing, 10.0, 30.0) == 0x0000ffffU);
  assert(basis_ui_canvas_backing_sample_logical_rgba(canvas_v->canvas_backing, 30.0, 30.0) == 0xffff00ffU);
  assert(basis_ui_canvas_backing_sample_logical_rgba(canvas_v->canvas_backing, 50.0, 10.0) == 0xff0000ffU);
  assert(basis_ui_canvas_backing_sample_logical_rgba(canvas_v->canvas_backing, 70.0, 10.0) == 0x00ff00ffU);
  assert(basis_ui_canvas_backing_sample_logical_rgba(canvas_v->canvas_backing, 50.0, 30.0) == 0x0000ffffU);
  assert(basis_ui_canvas_backing_sample_logical_rgba(canvas_v->canvas_backing, 70.0, 30.0) == 0xffff00ffU);
  assert(basis_ui_canvas_backing_sample_logical_rgba(canvas_v->canvas_backing, 40.5, 0.5) == 0x00000000U);
  assert(basis_ui_canvas_backing_sample_logical_rgba(canvas_v->canvas_backing, 100.0, 20.0) == 0xffff00ffU);

  /* Verify Typography (Bold > Regular, max_lines=2 height clamp, reactive bind_font_weight). */
  const basis_ui_view_t *reg_t = basis_ui_host_find_by_a11y_label(&host, "RegularText");
  const basis_ui_view_t *bold_t = basis_ui_host_find_by_a11y_label(&host, "BoldText");
  const basis_ui_view_t *unclamped_t = basis_ui_host_find_by_a11y_label(&host, "UnclampedText");
  const basis_ui_view_t *clamped_t = basis_ui_host_find_by_a11y_label(&host, "ClampedText");
  const basis_ui_view_t *react_t = basis_ui_host_find_by_a11y_label(&host, "ReactiveWeightText");
  const basis_ui_view_t *wbtn_v = basis_ui_host_find_by_a11y_label(&host, "ToggleWeightBtn");
  assert(reg_t != NULL && bold_t != NULL && unclamped_t != NULL && clamped_t != NULL && react_t != NULL && wbtn_v != NULL);
  assert(bold_t->width > reg_t->width);
  assert(clamped_t->height < unclamped_t->height);
  assert(fabs(clamped_t->height - 40.0) < 0.01);
  double react_w_before = react_t->width;
  assert(basis_ui_host_enqueue_press(&host, inst, wbtn_v->view_id) == 1);
  assert(basis_ui_host_tick(&host, inst) == 1);
  react_t = basis_ui_host_find_by_a11y_label(&host, "ReactiveWeightText");
  assert(react_t != NULL && react_t->width > react_w_before);

  /* Verify ContainerBuilder::clips_to_bounds and bounded parent/scroll layout dimensions. */
  const basis_ui_view_t *clipped_v = basis_ui_host_find_by_a11y_label(&host, "ClippedCard");
  assert(clipped_v != NULL && clipped_v->clips_to_bounds == 1);
  const basis_ui_view_t *card_parent_v = basis_ui_host_find_view(&host, clipped_v->parent_id);
  assert(card_parent_v != NULL);
  assert(fabs(card_parent_v->width - 390.0) < 0.5);
  assert(card_parent_v->height > 0.0 && card_parent_v->height < 4000.0);

  /* Verify Form inputs & on_submit + dynamic unmount cleanup (image & callback). */
  const basis_ui_view_t *email_v = basis_ui_host_find_by_a11y_label(&host, "EmailField");
  const basis_ui_view_t *pw_v = basis_ui_host_find_by_a11y_label(&host, "PasswordField");
  assert(email_v != NULL && pw_v != NULL);
  assert(email_v->text_input_autofill == BASIS_UI_AUTOFILL_EMAIL);
  assert(email_v->text_input_keyboard_type == BASIS_UI_KEYBOARD_EMAIL);
  assert(email_v->text_input_return_key_type == BASIS_UI_RETURN_KEY_NEXT);
  assert(email_v->text_input_autocorrect == 1 && email_v->text_input_secure == 0);
  assert(pw_v->text_input_secure == 1 && pw_v->text_input_autocorrect == 0);
  assert(pw_v->text_input_autofill == BASIS_UI_AUTOFILL_PASSWORD);
  assert(pw_v->text_input_return_key_type == BASIS_UI_RETURN_KEY_DONE);

  assert(basis_ui_host_enqueue_text_input_submit(&host, inst, pw_v->view_id) == 1);
  assert(basis_ui_host_tick(&host, inst) == 1);
  status_v = basis_ui_host_find_by_a11y_label(&host, "MediaFormsStatus");
  assert(view_text_contains_ascii(status_v, "submits=1"));

  /* Plain scroll_view keyboard avoidance (D-08, N-04). */
  const basis_ui_view_t *sv_v = basis_ui_host_find_by_a11y_label(&host, "MediaFormsScroll");
  assert(sv_v != NULL);
  assert(fabs(sv_v->width - 390.0) < 0.5);
  assert(fabs(sv_v->scroll_content_width - 390.0) < 0.5);
  double base_ch = sv_v->scroll_content_height;
  assert(basis_ui_host_enqueue_text_input_focus(&host, inst, pw_v->view_id, 1) == 1);
  assert(basis_ui_host_tick(&host, inst) == 1);
  assert(basis_ui_host_enqueue_environment_ext(
      &host, inst, 0, 390.0, 800.0, 2.0, 0.0, 0.0, 0.0, 0.0, 300.0, 1.0) == 1);
  assert(basis_ui_host_tick(&host, inst) == 1);
  sv_v = basis_ui_host_find_by_a11y_label(&host, "MediaFormsScroll");
  assert(sv_v->scroll_content_height >= base_ch + 299.0);
  assert(sv_v->scroll_offset_y > 0.0);
  /* Dismiss keyboard -> content_height and offset restore cleanly. */
  assert(basis_ui_host_enqueue_environment_ext(
      &host, inst, 0, 390.0, 800.0, 2.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0) == 1);
  assert(basis_ui_host_tick(&host, inst) == 1);
  sv_v = basis_ui_host_find_by_a11y_label(&host, "MediaFormsScroll");
  assert(fabs(sv_v->scroll_content_height - base_ch) < 0.01);

  /* ToggleDynamicBtn unmounts dynamic memory image & dynamic on_submit field. */
  int32_t cbs_before = basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_CALLBACKS);
  const basis_ui_view_t *dyn_btn = basis_ui_host_find_by_a11y_label(&host, "ToggleDynamicBtn");
  assert(dyn_btn != NULL);
  assert(basis_ui_host_enqueue_press(&host, inst, dyn_btn->view_id) == 1);
  assert(basis_ui_host_tick(&host, inst) == 1);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_REGISTERED_IMAGES) == 2);
  assert(basis_ui_host_active_registered_image_count(&host) == 2U);
  assert(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_CALLBACKS) == cbs_before - 1);

  /* Dispose and verify strict cleanliness. */
  basis_ui_host_destroy_views(&host);
  basis_ui_install(basis_ui_host_callbacks(&host));
  assert(basis_ui_dispose(inst) == 1);
  basis_ui_install((BasisUiCallbacks){0});
  assert(basis_text_pool_is_clean(&host.pool));
  assert(basis_ui_host_deinit(&host) == 0);

  /* 3. 20-round media_forms mount/load/toggle/dispose ASan/UBSan leak stress. */
  for (int round = 0; round < 20; round++) {
    basis_ui_host_t rh;
    assert(basis_ui_host_init(&rh, round + 1, 1) == BASIS_TEXT_POOL_OK);
    int32_t rinst = basis_ui_mount(round + 1, 390.0, 800.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
    assert(rinst > 0);
    assert(basis_ui_host_tick(&rh, rinst) == 1);
    (void)basis_ui_host_process_pending_images(&rh, rinst);
    assert(basis_ui_host_tick(&rh, rinst) == 1);
    basis_ui_host_destroy_views(&rh);
    basis_ui_install(basis_ui_host_callbacks(&rh));
    assert(basis_ui_dispose(rinst) == 1);
    basis_ui_install((BasisUiCallbacks){0});
    assert(basis_text_pool_is_clean(&rh.pool));
    assert(basis_ui_host_deinit(&rh) == 0);
  }
  assert(basis_ui_select_root(BASIS_UI_ROOT_SHOWCASE) == 1);
}

static void test_event_seq_saturation_at_int32_max(void) {
  int32_t seq = INT32_MAX - 1;
  assert(basis_ui_next_event_seq(&seq) == INT32_MAX - 1);
  assert(seq == INT32_MAX);
  assert(basis_ui_next_event_seq(&seq) == INT32_MAX);
  assert(seq == INT32_MAX);
  assert(basis_ui_next_event_seq(&seq) == INT32_MAX);
  assert(seq == INT32_MAX);

  assert(basis_ui_select_root(BASIS_UI_ROOT_SHOWCASE) == 1);
  basis_ui_host_t host;
  assert(basis_ui_host_init(&host, 1, 1) == BASIS_TEXT_POOL_OK);
  int32_t inst = basis_ui_mount(1, 390.0, 600.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
  assert(inst > 0);
  assert(basis_ui_host_tick(&host, inst) == 1);

  const basis_ui_view_t *btn = basis_ui_host_find_by_a11y_label(&host, "Increment");
  assert(btn != NULL);
  host.next_event_seq = INT32_MAX - 1;
  assert(basis_ui_host_enqueue_press(&host, inst, btn->view_id) == 1);
  assert(host.next_event_seq == INT32_MAX);
  assert(basis_ui_host_enqueue_press(&host, inst, btn->view_id) == 1);
  assert(host.next_event_seq == INT32_MAX);
  assert(basis_ui_host_enqueue_press(&host, inst, btn->view_id) == 1);
  assert(host.next_event_seq == INT32_MAX);
  assert(basis_ui_host_tick(&host, inst) == 1);

  basis_ui_host_destroy_views(&host);
  basis_ui_install(basis_ui_host_callbacks(&host));
  assert(basis_ui_dispose(inst) == 1);
  basis_ui_install((BasisUiCallbacks){0});
  assert(basis_text_pool_is_clean(&host.pool));
  assert(basis_ui_host_deinit(&host) == 0);
}

int main(int argc, char **argv) {
  const char *golden_out = NULL;
  const char *list_editor_golden_out = NULL;
  const char *nav_canvas_golden_out = NULL;
  int verify_default_root = 0;
  const char *expect_button = NULL;
  const char *expect_label = NULL;
  const char *expect_before = NULL;
  const char *expect_after = NULL;
  for (int i = 1; i < argc; i++) {
    if (strcmp(argv[i], "--golden-json") == 0 && i + 1 < argc) {
      golden_out = argv[++i];
    } else if (strcmp(argv[i], "--list-editor-golden-json") == 0 && i + 1 < argc) {
      list_editor_golden_out = argv[++i];
    } else if (strcmp(argv[i], "--nav-canvas-golden-json") == 0 && i + 1 < argc) {
      nav_canvas_golden_out = argv[++i];
    } else if (strcmp(argv[i], "--verify-default-root") == 0) {
      verify_default_root = 1;
    } else if (strcmp(argv[i], "--expect-button") == 0 && i + 1 < argc) {
      expect_button = argv[++i];
    } else if (strcmp(argv[i], "--expect-label") == 0 && i + 1 < argc) {
      expect_label = argv[++i];
    } else if (strcmp(argv[i], "--expect-before") == 0 && i + 1 < argc) {
      expect_before = argv[++i];
    } else if (strcmp(argv[i], "--expect-after") == 0 && i + 1 < argc) {
      expect_after = argv[++i];
    } else {
      fprintf(
          stderr,
          "Usage: %s [--golden-json <path>] [--list-editor-golden-json <path>] "
          "[--nav-canvas-golden-json <path>] | --verify-default-root "
          "[--expect-button <a11y>] [--expect-label <a11y>] "
          "[--expect-before <utf8>] [--expect-after <utf8>]\n",
          argv[0]);
      return 2;
    }
  }

  moonbit_init();
  if (verify_default_root) {
    run_verify_default_root(expect_button, expect_label, expect_before, expect_after);
    return 0;
  }

  test_pool_wraparound_and_skip_live();
  test_pool_multi_view_staggered_delete();
  test_pool_same_frame_a_b_a_and_draw_flight();
  test_pool_negative_violations();
  test_wire_codec_positive_and_negative();
  test_host_shared_id_and_same_frame_aba();
  test_host_scroll_and_text_input_fencing();
  test_host_box_style_pointer_events_flag();
  test_host_multi_bottom_sheet_aggregation();
  test_host_modal_dialog_and_sheet_multipage_isolation();
  test_event_seq_saturation_at_int32_max();
  test_abi_borrow_and_direct_dispose();
  test_abi_invalid_measure_auto_releases();
  test_abi_reconnect_ext();
  test_abi_wake_multithreaded_and_ownership();
  test_select_root_and_diagnostics();
  test_m01_media_forms_end_to_end();
  test_nav_canvas_wire_negative_and_positive();
  test_canvas_backing_exact_damage_union_and_primitives();
  test_def06_large_finite_coords_and_oversized_canvas();
  run_showcase_15_steps(golden_out);
  run_list_editor_18_steps(list_editor_golden_out);
  test_list_editor_scale_50k_roundtrip();
  run_nav_canvas_19_steps(nav_canvas_golden_out);
  test_endurance_200_rounds_and_rss();

  printf(
      "C11 ui_native roundtrip passed: pool_tests=4 wire_tests=2 canvas_tests=2 host_tests=2 abi_tests=3 showcase_steps=15 list_editor_steps=18 scale_50k=1 nav_canvas_steps=19 endurance_rounds=200 rss_stable=1 clean=1\n");
  return 0;
}
