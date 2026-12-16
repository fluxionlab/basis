#ifndef BASIS_TEXT_POOL_H
#define BASIS_TEXT_POOL_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define BASIS_SHAPED_TEXT_ID_MIN 1
#define BASIS_SHAPED_TEXT_ID_MAX 2147483647

typedef enum basis_text_pool_err {
  BASIS_TEXT_POOL_OK = 0,
  BASIS_TEXT_POOL_ERR_INVALID_ARG = -1,
  BASIS_TEXT_POOL_ERR_OOM = -2,
  BASIS_TEXT_POOL_ERR_VIOLATION = -3,
  BASIS_TEXT_POOL_ERR_PREMATURE_RELEASE = -4
} basis_text_pool_err_t;

/*
 * Physical destruction callback invoked ONLY when all four holders reach 0:
 * `layout_held == 0 && view_or_scene_held == 0 && candidate_held == 0 && draw_in_flight == 0`.
 * Platform hosts release CTLine/CTFramesetter (iOS) or StaticLayout slot (Android) here.
 */
typedef void (*basis_text_destroy_fn)(
    void *destroy_ctx,
    int32_t shaped_text_id,
    void *native_obj);

typedef struct basis_text_holder_counts {
  int32_t layout_held;
  int32_t view_or_scene_held;
  int32_t candidate_held;
  int32_t draw_in_flight;
} basis_text_holder_counts_t;

typedef struct basis_text_pool_entry {
  int32_t id;
  uint8_t state;             /* 0 = empty, 1 = occupied, 2 = tombstone */
  uint8_t layout_held;       /* 0 or 1 */
  uint16_t reserved;
  int32_t view_or_scene_held;/* integer refcount >= 0 (multi-view sharing) */
  int32_t candidate_held;    /* unconfirmed candidate frame holds >= 0 */
  int32_t draw_in_flight;    /* active in-flight draw holds >= 0 */
  void *native_obj;
} basis_text_pool_entry_t;

typedef struct basis_text_freed_slot {
  int32_t id;
  uint8_t state; /* 0 = empty, 1 = occupied, 2 = tombstone */
} basis_text_freed_slot_t;

typedef struct basis_text_pool {
  basis_text_pool_entry_t *slots;
  size_t capacity;
  size_t active_count;
  size_t tombstone_count;
  basis_text_freed_slot_t *freed_slots;
  size_t freed_capacity;
  size_t freed_count;
  size_t freed_tombstones;
  int32_t next_id;
  int32_t alloc_count;
  int32_t layout_release_count;
  int32_t physical_release_count;
  int32_t violation_count;
  int32_t premature_release_count;
  basis_text_destroy_fn destroy_fn;
  void *destroy_ctx;
} basis_text_pool_t;

/*
 * Asynchronous draw-flight ticket keeping `draw_in_flight > 0` on drawn IDs
 * until `basis_text_pool_finish_draw_ticket` is invoked.
 */
typedef struct basis_draw_flight_ticket {
  int32_t *drawn_ids;
  size_t drawn_count;
} basis_draw_flight_ticket_t;

/* Initializes a four-party ShapedTextId pool starting at `start_id` (clamped to 1..INT32_MAX). */
int32_t basis_text_pool_init(
    basis_text_pool_t *pool,
    int32_t start_id,
    basis_text_destroy_fn destroy_fn,
    void *destroy_ctx);

/*
 * Frees internal hash-table memory. Does NOT silently destroy leaked live
 * entries; returns the number of leaked active entries (0 when cleanly drained).
 */
size_t basis_text_pool_deinit(basis_text_pool_t *pool);

/*
 * Allocates a fresh positive 31-bit ShapedTextId (`1..2147483647`), skipping
 * live IDs on wraparound, binds `native_obj`, and marks `layout_held = 1`.
 * Returns positive ID on success, or negative BASIS_TEXT_POOL_ERR_* on failure.
 */
int32_t basis_text_pool_alloc(basis_text_pool_t *pool, void *native_obj);

/* Returns `native_obj` for a live `id`, or NULL if not live. */
void *basis_text_pool_get(const basis_text_pool_t *pool, int32_t id);

/* Returns 1 if `id` is live in the pool, 0 otherwise. */
int basis_text_pool_is_live(const basis_text_pool_t *pool, int32_t id);

/* Returns 1 if active_count == 0 && violation_count == 0 && premature_release_count == 0. */
int basis_text_pool_is_clean(const basis_text_pool_t *pool);

/* Populates `out_counts` and returns 1 if `id` is live, 0 otherwise. */
int basis_text_pool_get_holders(
    const basis_text_pool_t *pool,
    int32_t id,
    basis_text_holder_counts_t *out_counts);

/* Party 1 (layout): clears `layout_held` and reclaims iff all four holders == 0. */
int32_t basis_text_pool_release_layout(basis_text_pool_t *pool, int32_t id);

/* Party 2 (confirmed view/scene): increments/decrements integer `view_or_scene_held`. */
int32_t basis_text_pool_view_acquire(basis_text_pool_t *pool, int32_t id);
int32_t basis_text_pool_view_retire(basis_text_pool_t *pool, int32_t id);

/* Party 3 (unconfirmed candidate frame): increments/decrements `candidate_held`. */
int32_t basis_text_pool_stage_candidate(basis_text_pool_t *pool, int32_t id);
int32_t basis_text_pool_end_candidate(basis_text_pool_t *pool, int32_t id);
int32_t basis_text_pool_cancel_candidate(basis_text_pool_t *pool, int32_t id);

/* Party 4 (in-flight draw): increments/decrements `draw_in_flight`. */
int32_t basis_text_pool_begin_draw_flight(basis_text_pool_t *pool, int32_t id);
int32_t basis_text_pool_end_draw_flight(basis_text_pool_t *pool, int32_t id);

/* Batch async draw flight ticket helpers. */
int32_t basis_text_pool_acquire_draw_ticket(
    basis_text_pool_t *pool,
    const int32_t *ids,
    size_t count,
    basis_draw_flight_ticket_t *out_ticket);
int32_t basis_text_pool_finish_draw_ticket(
    basis_text_pool_t *pool,
    basis_draw_flight_ticket_t *ticket);

#ifdef __cplusplus
}
#endif

#endif /* BASIS_TEXT_POOL_H */
