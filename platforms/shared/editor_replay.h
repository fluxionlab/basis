#ifndef BASIS_EDITOR_REPLAY_H
#define BASIS_EDITOR_REPLAY_H
#include <stdint.h>
// Replay-only ABI. Call after runtime initialization, outside submit.
int32_t basis_editor_fixture(int32_t instance, int32_t action);
#endif
