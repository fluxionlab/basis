#ifndef BASIS_EDITOR_REPLAY_H
#define BASIS_EDITOR_REPLAY_H
#include <stdint.h>
// Replay-only ABI. Call after runtime initialization, outside submit.
int32_t basis_editor_fixture(int32_t instance, int32_t action);

// Split mixed source and native inputs into the same actions as the
// ordinary replay. A focus and scroll can occupy the same tick.
typedef struct {
    int duplicate, edit, scroll;
} WindowInput;

static inline WindowInput window_input(int action) {
    switch (action) {
    case -9: return (WindowInput){1, -8, -1};
    case -10: return (WindowInput){1, -6, -1};
    case -11: return (WindowInput){1, 0, 965};
    case -12: return (WindowInput){1, -4, 965};
    case -13: return (WindowInput){0, -4, -1};
    case -14: return (WindowInput){0, 0, 122};
    default:
        if (action <= -4 && action >= -8) return (WindowInput){0, action, -1};
        return (WindowInput){0, 0, action};
    }
}
#endif
