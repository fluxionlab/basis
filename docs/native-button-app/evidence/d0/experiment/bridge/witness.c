#include "moonbit.h"
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

extern int32_t review_bridge(moonbit_bytes_t, int32_t);
static int measures, attempts, retired, shown, old_live, new_live;
static uint8_t rejected[168];

int32_t check_measure(moonbit_string_t text) {
  assert(Moonbit_array_length(text) == 4);
  assert(text[1] == 0 && text[2] == 0xd83e && text[3] == 0xdd8a);
  assert(text[0] == '1' || text[0] == '2');
  measures++;
  if (text[0] == '1') { old_live = 1; return 41; }
  new_live = 1;
  return 42;
}

void check_retire(int32_t id) {
  if (retired == 0) {
    assert(id == 41 && attempts == 1 && shown == 41 && old_live);
  } else {
    assert(retired == 1 && id == 42 && attempts == 3 && shown == 42 && new_live);
  }
  retired++;
}

static uint64_t le(const uint8_t *p, unsigned bytes) {
  uint64_t n = 0;
  for (unsigned i = 0; i < bytes; ++i) n |= (uint64_t)p[i] << (8 * i);
  return n;
}

int32_t check_candidate(moonbit_bytes_t data, int32_t length) {
  assert(length >= 16 && Moonbit_array_length(data) == length);
  assert(memcmp(data, "FXLW", 4) == 0 && le(data+4, 4) == 1 && le(data+8, 4) == 0);
  const unsigned count = attempts ? 1 : 2;
  assert(le(data+12, 4) == count && length == (int32_t)(16 + 152 * count));
  unsigned found = 0;
  for (unsigned i=0; i<count; ++i) {
    const uint8_t *rec = data + 16 + i * 152;
    if (le(rec, 8) != 7) continue;
    assert(le(rec+16, 8) == (attempts ? 42 : 41));
    ++found;
  }
  assert(found == 1);
  ++attempts;
  if (attempts == 1) {
    assert(old_live && !retired);
    shown = 41;
    return 1;
  }
  assert(shown == 41 && old_live && new_live && retired == 1);
  if (attempts == 2) {
    memcpy(rejected, data, sizeof rejected);
    return 0;
  }
  assert(attempts == 3 && !memcmp(rejected, data, sizeof rejected));
  shown = 42;
  old_live = 0;
  return 1;
}

int main(void) {
  moonbit_init();
  int total = 0;
  for (int i = 0; i < 1000; ++i) {
    measures = attempts = retired = 0;
    assert(!old_live && !new_live && !shown);
    moonbit_bytes_t msg = moonbit_make_bytes_raw(1);
    msg[0] = 1;
    assert(review_bridge(msg, 2) == -1);
    assert(!attempts && !retired && !measures);
    const int32_t calls = review_bridge(msg, 1);
    assert(calls == measures && measures >= 2);
    assert(attempts == 3 && retired == 2);
    assert(!old_live && new_live && shown == 42);
    shown = new_live = 0;
    assert(Moonbit_array_length(msg) == 1 && msg[0] == 1);
    assert(Moonbit_rc_count(Moonbit_object_header(msg)) == 1);
    moonbit_decref(msg);
    total += measures;
  }
  printf("1000 cycles OK. 1000 rejected lengths, 1000 accepted input events, %d measure callbacks, 1000 pre-apply rejections, 1000 accepted retries, 2000 retirements.\n", total);
  return 0;
}
