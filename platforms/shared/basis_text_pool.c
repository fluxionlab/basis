#include "basis_text_pool.h"

#include <limits.h>
#include <stdlib.h>
#include <string.h>

#define SLOT_EMPTY 0U
#define SLOT_OCCUPIED 1U
#define SLOT_TOMBSTONE 2U

static size_t hash_i32(int32_t id) {
  uint32_t x = (uint32_t)id;
  x ^= x >> 16;
  x *= 0x7feb352dU;
  x ^= x >> 15;
  x *= 0x846ca68bU;
  x ^= x >> 16;
  return (size_t)x;
}

static basis_text_pool_entry_t *find_slot(const basis_text_pool_t *pool, int32_t id) {
  if (pool == NULL || pool->slots == NULL || pool->capacity == 0 ||
      id < BASIS_SHAPED_TEXT_ID_MIN) {
    return NULL;
  }
  size_t mask = pool->capacity - 1;
  size_t idx = hash_i32(id) & mask;
  for (size_t step = 0; step < pool->capacity; step++) {
    basis_text_pool_entry_t *e = &pool->slots[idx];
    if (e->state == SLOT_EMPTY) {
      return NULL;
    }
    if (e->state == SLOT_OCCUPIED && e->id == id) {
      return e;
    }
    idx = (idx + 1) & mask;
  }
  return NULL;
}

static int freed_contains(const basis_text_pool_t *pool, int32_t id) {
  if (pool == NULL || pool->freed_slots == NULL || pool->freed_capacity == 0 ||
      id < BASIS_SHAPED_TEXT_ID_MIN) {
    return 0;
  }
  size_t mask = pool->freed_capacity - 1;
  size_t idx = hash_i32(id) & mask;
  for (size_t step = 0; step < pool->freed_capacity; step++) {
    const basis_text_freed_slot_t *s = &pool->freed_slots[idx];
    if (s->state == SLOT_EMPTY) {
      return 0;
    }
    if (s->state == SLOT_OCCUPIED && s->id == id) {
      return 1;
    }
    idx = (idx + 1) & mask;
  }
  return 0;
}

static void freed_remove(basis_text_pool_t *pool, int32_t id) {
  if (pool == NULL || pool->freed_slots == NULL || pool->freed_capacity == 0 ||
      id < BASIS_SHAPED_TEXT_ID_MIN) {
    return;
  }
  size_t mask = pool->freed_capacity - 1;
  size_t idx = hash_i32(id) & mask;
  for (size_t step = 0; step < pool->freed_capacity; step++) {
    basis_text_freed_slot_t *s = &pool->freed_slots[idx];
    if (s->state == SLOT_EMPTY) {
      return;
    }
    if (s->state == SLOT_OCCUPIED && s->id == id) {
      s->state = SLOT_TOMBSTONE;
      s->id = 0;
      pool->freed_count -= 1;
      pool->freed_tombstones += 1;
      return;
    }
    idx = (idx + 1) & mask;
  }
}

static void rehash_freed(basis_text_pool_t *pool, size_t new_cap) {
  basis_text_freed_slot_t *next =
      (basis_text_freed_slot_t *)calloc(new_cap, sizeof(basis_text_freed_slot_t));
  if (next == NULL) {
    return;
  }
  size_t mask = new_cap - 1;
  if (pool->freed_slots != NULL) {
    for (size_t i = 0; i < pool->freed_capacity; i++) {
      if (pool->freed_slots[i].state == SLOT_OCCUPIED) {
        size_t idx = hash_i32(pool->freed_slots[i].id) & mask;
        while (next[idx].state == SLOT_OCCUPIED) {
          idx = (idx + 1) & mask;
        }
        next[idx] = pool->freed_slots[i];
      }
    }
    free(pool->freed_slots);
  }
  pool->freed_slots = next;
  pool->freed_capacity = new_cap;
  pool->freed_tombstones = 0;
}

static void freed_insert(basis_text_pool_t *pool, int32_t id) {
  if (pool == NULL || id < BASIS_SHAPED_TEXT_ID_MIN) {
    return;
  }
  if (pool->freed_capacity == 0) {
    rehash_freed(pool, 64);
  } else if ((pool->freed_count + pool->freed_tombstones + 1) * 10 >=
             pool->freed_capacity * 7) {
    size_t target = (pool->freed_count * 2 >= pool->freed_capacity)
                        ? (pool->freed_capacity * 2)
                        : pool->freed_capacity;
    if (target < 64) {
      target = 64;
    }
    rehash_freed(pool, target);
  }
  if (pool->freed_slots == NULL || pool->freed_capacity == 0) {
    return;
  }
  size_t mask = pool->freed_capacity - 1;
  size_t idx = hash_i32(id) & mask;
  basis_text_freed_slot_t *insert_at = NULL;
  for (size_t step = 0; step < pool->freed_capacity; step++) {
    basis_text_freed_slot_t *s = &pool->freed_slots[idx];
    if (s->state == SLOT_OCCUPIED && s->id == id) {
      return;
    }
    if (s->state == SLOT_EMPTY) {
      if (insert_at == NULL) {
        insert_at = s;
      }
      break;
    }
    if (s->state == SLOT_TOMBSTONE && insert_at == NULL) {
      insert_at = s;
    }
    idx = (idx + 1) & mask;
  }
  if (insert_at != NULL) {
    if (insert_at->state == SLOT_TOMBSTONE) {
      pool->freed_tombstones -= 1;
    }
    insert_at->id = id;
    insert_at->state = SLOT_OCCUPIED;
    pool->freed_count += 1;
  }
}

static int32_t rehash_pool(basis_text_pool_t *pool, size_t new_cap) {
  basis_text_pool_entry_t *new_slots =
      (basis_text_pool_entry_t *)calloc(new_cap, sizeof(basis_text_pool_entry_t));
  if (new_slots == NULL) {
    return BASIS_TEXT_POOL_ERR_OOM;
  }
  size_t mask = new_cap - 1;
  if (pool->slots != NULL) {
    for (size_t i = 0; i < pool->capacity; i++) {
      if (pool->slots[i].state == SLOT_OCCUPIED) {
        size_t idx = hash_i32(pool->slots[i].id) & mask;
        while (new_slots[idx].state == SLOT_OCCUPIED) {
          idx = (idx + 1) & mask;
        }
        new_slots[idx] = pool->slots[i];
      }
    }
    free(pool->slots);
  }
  pool->slots = new_slots;
  pool->capacity = new_cap;
  pool->tombstone_count = 0;
  return BASIS_TEXT_POOL_OK;
}

static int32_t ensure_capacity(basis_text_pool_t *pool) {
  if (pool->capacity == 0) {
    return rehash_pool(pool, 32);
  }
  if ((pool->active_count + pool->tombstone_count + 1) * 10 >= pool->capacity * 7) {
    size_t target = (pool->active_count * 2 >= pool->capacity)
                        ? (pool->capacity * 2)
                        : pool->capacity;
    if (target < 32) {
      target = 32;
    }
    return rehash_pool(pool, target);
  }
  return BASIS_TEXT_POOL_OK;
}

static void try_reclaim(basis_text_pool_t *pool, basis_text_pool_entry_t *e) {
  if (e->layout_held == 0 &&
      e->view_or_scene_held == 0 &&
      e->candidate_held == 0 &&
      e->draw_in_flight == 0) {
    int32_t id = e->id;
    void *obj = e->native_obj;
    e->state = SLOT_TOMBSTONE;
    e->id = 0;
    e->native_obj = NULL;
    pool->active_count -= 1;
    pool->tombstone_count += 1;
    pool->physical_release_count += 1;
    freed_insert(pool, id);
    if (pool->destroy_fn != NULL) {
      pool->destroy_fn(pool->destroy_ctx, id, obj);
    }
  }
}

static int32_t record_missing_access(basis_text_pool_t *pool, int32_t id) {
  pool->violation_count += 1;
  if (freed_contains(pool, id)) {
    pool->premature_release_count += 1;
    return BASIS_TEXT_POOL_ERR_PREMATURE_RELEASE;
  }
  return BASIS_TEXT_POOL_ERR_VIOLATION;
}

int32_t basis_text_pool_init(
    basis_text_pool_t *pool,
    int32_t start_id,
    basis_text_destroy_fn destroy_fn,
    void *destroy_ctx) {
  if (pool == NULL) {
    return BASIS_TEXT_POOL_ERR_INVALID_ARG;
  }
  memset(pool, 0, sizeof(*pool));
  pool->next_id =
      (start_id < BASIS_SHAPED_TEXT_ID_MIN) ? BASIS_SHAPED_TEXT_ID_MIN : start_id;
  pool->destroy_fn = destroy_fn;
  pool->destroy_ctx = destroy_ctx;
  return rehash_pool(pool, 32);
}

size_t basis_text_pool_deinit(basis_text_pool_t *pool) {
  if (pool == NULL) {
    return 0;
  }
  size_t leaked = pool->active_count;
  free(pool->slots);
  free(pool->freed_slots);
  pool->slots = NULL;
  pool->capacity = 0;
  pool->active_count = 0;
  pool->tombstone_count = 0;
  pool->freed_slots = NULL;
  pool->freed_capacity = 0;
  pool->freed_count = 0;
  pool->freed_tombstones = 0;
  return leaked;
}

int32_t basis_text_pool_alloc(basis_text_pool_t *pool, void *native_obj) {
  if (pool == NULL) {
    return BASIS_TEXT_POOL_ERR_INVALID_ARG;
  }
  int32_t rc = ensure_capacity(pool);
  if (rc != BASIS_TEXT_POOL_OK) {
    return rc;
  }
  int32_t candidate = pool->next_id;
  if (candidate < BASIS_SHAPED_TEXT_ID_MIN) {
    candidate = BASIS_SHAPED_TEXT_ID_MIN;
  }
  int32_t start = candidate;
  while (find_slot(pool, candidate) != NULL) {
    candidate = (candidate == BASIS_SHAPED_TEXT_ID_MAX)
                    ? BASIS_SHAPED_TEXT_ID_MIN
                    : (candidate + 1);
    if (candidate == start) {
      return BASIS_TEXT_POOL_ERR_OOM;
    }
  }
  pool->next_id = (candidate == BASIS_SHAPED_TEXT_ID_MAX)
                      ? BASIS_SHAPED_TEXT_ID_MIN
                      : (candidate + 1);

  size_t mask = pool->capacity - 1;
  size_t idx = hash_i32(candidate) & mask;
  basis_text_pool_entry_t *insert_at = NULL;
  for (size_t step = 0; step < pool->capacity; step++) {
    basis_text_pool_entry_t *e = &pool->slots[idx];
    if (e->state == SLOT_EMPTY) {
      if (insert_at == NULL) {
        insert_at = e;
      }
      break;
    }
    if (e->state == SLOT_TOMBSTONE && insert_at == NULL) {
      insert_at = e;
    }
    idx = (idx + 1) & mask;
  }
  if (insert_at == NULL) {
    return BASIS_TEXT_POOL_ERR_OOM;
  }
  if (insert_at->state == SLOT_TOMBSTONE) {
    pool->tombstone_count -= 1;
  }
  freed_remove(pool, candidate);
  insert_at->id = candidate;
  insert_at->state = SLOT_OCCUPIED;
  insert_at->layout_held = 1;
  insert_at->reserved = 0;
  insert_at->view_or_scene_held = 0;
  insert_at->candidate_held = 0;
  insert_at->draw_in_flight = 0;
  insert_at->native_obj = native_obj;
  pool->active_count += 1;
  pool->alloc_count += 1;
  return candidate;
}

void *basis_text_pool_get(const basis_text_pool_t *pool, int32_t id) {
  basis_text_pool_entry_t *e = find_slot(pool, id);
  return (e != NULL) ? e->native_obj : NULL;
}

int basis_text_pool_is_live(const basis_text_pool_t *pool, int32_t id) {
  return find_slot(pool, id) != NULL;
}

int basis_text_pool_is_clean(const basis_text_pool_t *pool) {
  if (pool == NULL) {
    return 0;
  }
  return pool->active_count == 0 &&
         pool->violation_count == 0 &&
         pool->premature_release_count == 0;
}

int basis_text_pool_get_holders(
    const basis_text_pool_t *pool,
    int32_t id,
    basis_text_holder_counts_t *out_counts) {
  basis_text_pool_entry_t *e = find_slot(pool, id);
  if (e == NULL) {
    if (out_counts != NULL) {
      memset(out_counts, 0, sizeof(*out_counts));
    }
    return 0;
  }
  if (out_counts != NULL) {
    out_counts->layout_held = (int32_t)e->layout_held;
    out_counts->view_or_scene_held = e->view_or_scene_held;
    out_counts->candidate_held = e->candidate_held;
    out_counts->draw_in_flight = e->draw_in_flight;
  }
  return 1;
}

int32_t basis_text_pool_release_layout(basis_text_pool_t *pool, int32_t id) {
  if (pool == NULL) {
    return BASIS_TEXT_POOL_ERR_INVALID_ARG;
  }
  pool->layout_release_count += 1;
  if (id < BASIS_SHAPED_TEXT_ID_MIN) {
    pool->violation_count += 1;
    return BASIS_TEXT_POOL_ERR_VIOLATION;
  }
  basis_text_pool_entry_t *e = find_slot(pool, id);
  if (e == NULL || e->layout_held == 0) {
    pool->violation_count += 1;
    return BASIS_TEXT_POOL_ERR_VIOLATION;
  }
  e->layout_held = 0;
  try_reclaim(pool, e);
  return BASIS_TEXT_POOL_OK;
}

int32_t basis_text_pool_view_acquire(basis_text_pool_t *pool, int32_t id) {
  if (pool == NULL) {
    return BASIS_TEXT_POOL_ERR_INVALID_ARG;
  }
  basis_text_pool_entry_t *e = find_slot(pool, id);
  if (e == NULL) {
    return record_missing_access(pool, id);
  }
  if (e->view_or_scene_held == INT32_MAX) {
    pool->violation_count += 1;
    return BASIS_TEXT_POOL_ERR_VIOLATION;
  }
  e->view_or_scene_held += 1;
  return BASIS_TEXT_POOL_OK;
}

int32_t basis_text_pool_view_retire(basis_text_pool_t *pool, int32_t id) {
  if (pool == NULL) {
    return BASIS_TEXT_POOL_ERR_INVALID_ARG;
  }
  basis_text_pool_entry_t *e = find_slot(pool, id);
  if (e == NULL || e->view_or_scene_held <= 0) {
    pool->violation_count += 1;
    return BASIS_TEXT_POOL_ERR_VIOLATION;
  }
  e->view_or_scene_held -= 1;
  try_reclaim(pool, e);
  return BASIS_TEXT_POOL_OK;
}

int32_t basis_text_pool_stage_candidate(basis_text_pool_t *pool, int32_t id) {
  if (pool == NULL) {
    return BASIS_TEXT_POOL_ERR_INVALID_ARG;
  }
  basis_text_pool_entry_t *e = find_slot(pool, id);
  if (e == NULL) {
    return record_missing_access(pool, id);
  }
  if (e->candidate_held == INT32_MAX) {
    pool->violation_count += 1;
    return BASIS_TEXT_POOL_ERR_VIOLATION;
  }
  e->candidate_held += 1;
  return BASIS_TEXT_POOL_OK;
}

int32_t basis_text_pool_end_candidate(basis_text_pool_t *pool, int32_t id) {
  if (pool == NULL) {
    return BASIS_TEXT_POOL_ERR_INVALID_ARG;
  }
  basis_text_pool_entry_t *e = find_slot(pool, id);
  if (e == NULL || e->candidate_held <= 0) {
    pool->violation_count += 1;
    return BASIS_TEXT_POOL_ERR_VIOLATION;
  }
  e->candidate_held -= 1;
  try_reclaim(pool, e);
  return BASIS_TEXT_POOL_OK;
}

int32_t basis_text_pool_cancel_candidate(basis_text_pool_t *pool, int32_t id) {
  return basis_text_pool_end_candidate(pool, id);
}

int32_t basis_text_pool_begin_draw_flight(basis_text_pool_t *pool, int32_t id) {
  if (pool == NULL) {
    return BASIS_TEXT_POOL_ERR_INVALID_ARG;
  }
  basis_text_pool_entry_t *e = find_slot(pool, id);
  if (e == NULL) {
    return record_missing_access(pool, id);
  }
  if (e->draw_in_flight == INT32_MAX) {
    pool->violation_count += 1;
    return BASIS_TEXT_POOL_ERR_VIOLATION;
  }
  e->draw_in_flight += 1;
  return BASIS_TEXT_POOL_OK;
}

int32_t basis_text_pool_end_draw_flight(basis_text_pool_t *pool, int32_t id) {
  if (pool == NULL) {
    return BASIS_TEXT_POOL_ERR_INVALID_ARG;
  }
  basis_text_pool_entry_t *e = find_slot(pool, id);
  if (e == NULL || e->draw_in_flight <= 0) {
    pool->violation_count += 1;
    return BASIS_TEXT_POOL_ERR_VIOLATION;
  }
  e->draw_in_flight -= 1;
  try_reclaim(pool, e);
  return BASIS_TEXT_POOL_OK;
}

int32_t basis_text_pool_acquire_draw_ticket(
    basis_text_pool_t *pool,
    const int32_t *ids,
    size_t count,
    basis_draw_flight_ticket_t *out_ticket) {
  if (pool == NULL || out_ticket == NULL || (count > 0 && ids == NULL)) {
    return BASIS_TEXT_POOL_ERR_INVALID_ARG;
  }
  memset(out_ticket, 0, sizeof(*out_ticket));
  if (count == 0) {
    return BASIS_TEXT_POOL_OK;
  }
  int32_t *held = (int32_t *)malloc(count * sizeof(int32_t));
  if (held == NULL) {
    return BASIS_TEXT_POOL_ERR_OOM;
  }
  size_t held_count = 0;
  for (size_t i = 0; i < count; i++) {
    int32_t rc = basis_text_pool_begin_draw_flight(pool, ids[i]);
    if (rc != BASIS_TEXT_POOL_OK) {
      for (size_t j = 0; j < held_count; j++) {
        (void)basis_text_pool_end_draw_flight(pool, held[j]);
      }
      free(held);
      return rc;
    }
    held[held_count++] = ids[i];
  }
  out_ticket->drawn_ids = held;
  out_ticket->drawn_count = held_count;
  return BASIS_TEXT_POOL_OK;
}

int32_t basis_text_pool_finish_draw_ticket(
    basis_text_pool_t *pool,
    basis_draw_flight_ticket_t *ticket) {
  if (pool == NULL || ticket == NULL) {
    return BASIS_TEXT_POOL_ERR_INVALID_ARG;
  }
  int32_t first_err = BASIS_TEXT_POOL_OK;
  for (size_t i = 0; i < ticket->drawn_count; i++) {
    int32_t rc = basis_text_pool_end_draw_flight(pool, ticket->drawn_ids[i]);
    if (rc != BASIS_TEXT_POOL_OK && first_err == BASIS_TEXT_POOL_OK) {
      first_err = rc;
    }
  }
  free(ticket->drawn_ids);
  ticket->drawn_ids = NULL;
  ticket->drawn_count = 0;
  return first_err;
}
