#include "abi.h"
#include "basis_text_pool.h"
#include "basis_ui_host.h"
#include "basis_ui_wire.h"

#include <assert.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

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
  /* 1. Uplink roundtrip for all 7 kinds. */
  basis_ui_uplink_event_t samples[7];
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

  for (size_t i = 0; i < 7; i++) {
    uint8_t buf[96];
    size_t out_len = 0;
    assert(basis_ui_wire_encode_event(&samples[i], buf, sizeof(buf), &out_len) ==
           BASIS_UI_WIRE_OK);
    assert((out_len & 7U) == 0U);
    basis_ui_uplink_event_t dec;
    assert(basis_ui_wire_decode_event(buf, out_len, &dec) == BASIS_UI_WIRE_OK);
    assert(dec.kind == samples[i].kind && dec.host_gen == samples[i].host_gen &&
           dec.event_seq == samples[i].event_seq && dec.view_id == samples[i].view_id);
  }

  /* Uplink negative checks. */
  uint8_t ev_buf[88];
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

  /* 2. Downlink negative checks: header, alignment, DEF-01 overflow, reserved, UTF-16, phase. */
  uint8_t f[128];
  memset(f, 0, sizeof(f));
  init_downlink_header(f, 48, 1, 1, 0, 1, 0);
  put_u16_le(f + 32, BASIS_UI_OP_CREATE_VIEW);
  put_u16_le(f + 34, 0);
  put_i32_le(f + 36, 16);
  put_i32_le(f + 40, 1);
  put_i32_le(f + 44, BASIS_UI_VIEW_COLUMN);
  assert(basis_ui_wire_validate_frame(f, 48, NULL) == BASIS_UI_WIRE_OK);

  /* Bad alignment & too short. */
  assert(basis_ui_wire_validate_frame(f, 16, NULL) == BASIS_UI_WIRE_ERR_TOO_SHORT);
  assert(basis_ui_wire_validate_frame(f, 44, NULL) == BASIS_UI_WIRE_ERR_BAD_ALIGNMENT);

  /* DEF-01 signed overflow attack: rec_len = 0x7ffffff8. */
  put_i32_le(f + 36, 0x7ffffff8);
  assert(basis_ui_wire_validate_frame(f, 48, NULL) == BASIS_UI_WIRE_ERR_RECORD_TRUNCATED);
  put_i32_le(f + 36, 16);

  /* Unknown opcode. */
  put_u16_le(f + 32, 10);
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

  /* SetBoxStyle opacity > 1.0 and non-zero reserved rejected. */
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
  put_i32_le(f + 84, 1); /* reserved != 0 */
  assert(basis_ui_wire_validate_frame(f, 88, NULL) == BASIS_UI_WIRE_ERR_NON_ZERO_RESERVED);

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
    double max_width) {
  (void)utf16; (void)utf16_len; (void)font_size; (void)has_max_width; (void)max_width;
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

  int32_t inst = basis_ui_mount(1, 390.0, 844.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
  assert(inst > 0);
  basis_ui_host_t host;
  assert(basis_ui_host_init(&host, 1, 1) == BASIS_TEXT_POOL_OK);

  /* Step 1: initial_mount */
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

int main(int argc, char **argv) {
  const char *golden_out = NULL;
  if (argc == 3 && strcmp(argv[1], "--golden-json") == 0) {
    golden_out = argv[2];
  } else if (argc != 1) {
    fprintf(stderr, "Usage: %s [--golden-json <path>]\n", argv[0]);
    return 2;
  }

  moonbit_init();
  test_pool_wraparound_and_skip_live();
  test_pool_multi_view_staggered_delete();
  test_pool_same_frame_a_b_a_and_draw_flight();
  test_pool_negative_violations();
  test_wire_codec_positive_and_negative();
  test_host_shared_id_and_same_frame_aba();
  test_abi_borrow_and_direct_dispose();
  test_abi_invalid_measure_auto_releases();
  run_showcase_15_steps(golden_out);

  printf(
      "C11 ui_native roundtrip passed: pool_tests=4 wire_tests=1 host_tests=1 abi_tests=2 showcase_steps=15 clean=1\n");
  return 0;
}
