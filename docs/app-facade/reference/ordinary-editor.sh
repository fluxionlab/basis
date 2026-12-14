#!/usr/bin/env bash
# Run immediately after building or installing the ordinary editor, before CI selects replay.
set -euo pipefail
out="$PWD/_build/hosts/editor"
mkdir -p "$out/tmp"
export TMPDIR="$out/tmp"
python3 scripts/check-button-abi.py "$out" --archive ordinary
cat > "$out/main.c" <<'C'
#include "basis.h"
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
static BasisShape unused(void *p, const uint16_t *text, int32_t n, double size) {
    (void)p; (void)text; (void)n; (void)size; abort();
}
static void release(void *p, int32_t id) { (void)p; (void)id; abort(); }
static int apply(void *p, const EditorBatch *batch) {
    (void)p;
    assert(batch->order.count == 3);
    if (batch->reordered) {
        for (int i=0; i<3; ++i) {
            assert(batch->order.rows[i].key == 65+i);
            assert(batch->changes[i].has_value && batch->changes[i].value.units == (i != 1));
            if (i != 1) assert(batch->changes[i].value.text[0] == 65+i);
        }
    }
    return 1;
}
int main(void) {
    BasisHost app = {.measure=unused, .release=release, .apply_editors=apply};
    assert(basis_open(&app, 320, 480, 2) && basis_tick(&app));
    assert(!app.windowed && app.editors.count == 3);
    EditorValue edit = {1, 1, 1, -1, -1, 1, 1, {'B'}};
    int32_t tag = app.editors.rows[1].tag;
    assert(editor_send(&app, app.generation, tag, EDITOR_SNAPSHOT, &edit, 0) && basis_tick(&app));
    assert(basis_stat(app.instance, EDITOR_ROW + EDITOR_STRIDE + EDITOR_TEXT) == 'B');
    assert(app.editors.rows[1].tag == tag && basis_stat(app.instance, EDITOR_MOUNTS) == 3);
    int32_t id = app.instance;
    assert(basis_close(&app) && basis_stat(id, BASIS_SCOPES) == -1);
    puts("Ordinary editor rows=3 edited=66 version=1 clean=1");
}
C
common=(-std=c11 -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared -fwrapv -fno-strict-aliasing -ffp-contract=off)
clang "${common[@]}" -Wno-unused-value -include src/button_native/abi.h -c "$out/button_native.c" -o "$out/generated.o"
for unit in basis editor canvas; do
    clang "${common[@]}" -Wall -Wextra -Werror -c "platforms/shared/$unit.c" -o "$out/$unit.o"
done
clang "${common[@]}" -Wall -Wextra -Werror -c "$out/main.c" -o "$out/roundtrip.o"
python3 scripts/check-button-abi.py "$out"
clang "$out"/{basis.o,editor.o,canvas.o,roundtrip.o,button_native.a} -lm -o "$out/ordinary"
"$out/ordinary"
