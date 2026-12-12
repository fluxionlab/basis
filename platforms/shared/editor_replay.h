#ifndef BASIS_EDITOR_REPLAY_H
#define BASIS_EDITOR_REPLAY_H
#include <stdint.h>
// Replay-only ABI. Call after runtime initialization, outside submit.
int32_t basis_editor_fixture(int32_t instance, int32_t action);

// Split mixed source and native inputs into the same actions as the
// ordinary replay. A focus and scroll can occupy the same tick.
enum { DURING_REFUSAL, BEFORE_RETRY, DURING_RETRY, AFTER_RETRY, DIRECT_APPLY };
typedef struct {
    int moving, edit, to_front, scroll_before, scroll_after;
} PublicationInput;

static inline PublicationInput publication_input(const int pair[2]) {
    int path = pair[1];
    return (PublicationInput){pair[0] == 128, path != 2 && path != 3,
                              path == 2 || path == 5, path == 6, path == 3 || path == 4};
}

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
