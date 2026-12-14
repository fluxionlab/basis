#!/usr/bin/env bash
# Build the caller's README root in its own package in a disposable local checkout.
set -euo pipefail
mkdir -p _build
export DELTA_DIR="$PWD/.deps/delta" LAYOUT_DIR="$PWD/.deps/layout" LOCUS_DIR="$PWD/.deps/locus"
temp=$(mktemp -d "$PWD/_build/customer.XXXXXX")
trap 'rm -rf "$temp"' EXIT
git clone --local -q "$PWD" "$temp"
cd "$temp"
mkdir -p _build/tmp src/business
export TMPDIR="$PWD/_build/tmp"
bash scripts/ensure-deps.sh
python3 - <<'PY'
from pathlib import Path
body, = [block for block in Path('README.mbt.md').read_text().split('///|') if block.startswith('\nfn by_fives')]
Path('src/business/moon.pkg').write_text('import { "fluxionlab/basis/app", "fluxionlab/delta" }\n')
Path('src/business/my_root.mbt').write_text('///|' + body.replace('fn by_fives', 'pub fn by_fives'))
native = Path('src/button_native')
manifest = native / 'moon.pkg'
manifest.write_text(manifest.read_text().replace('import {', 'import {\n  "fluxionlab/basis/business",'))
entry = native / 'entry.mbt'
entry.write_text(entry.read_text().replace('@app.mount(@app.counter,', '@app.mount(@business.by_fives,'))
PY
bash scripts/update-mbti.sh
bash scripts/build-button-root.sh counter
git diff --exit-code -- platforms
cat > _build/customer.c <<'C'
#include "basis.h"
#include <assert.h>
#include <stdio.h>

static int value[4], measured, retired, label, commits;
static BasisShape measure(void *unused, const uint16_t *text, int32_t units, double size) {
    (void)unused;
    assert(units == 2 && measured < 3);
    value[++measured] = 10 * (text[0] - '0') + text[1] - '0';
    return (BasisShape){measured, 40, size, size * 0.8};
}
static void release(void *unused, int32_t id) {
    (void)unused;
    assert(id == ++retired);
}
static int apply(void *unused, const BasisBatch *batch) {
    (void)unused;
    if (batch->changed & (1u << BASIS_LABEL)) label = batch->views[BASIS_LABEL].paragraph;
    ++commits;
    return 1;
}
int main(void) {
    BasisHost host = {.measure=measure, .release=release, .apply=apply};
    assert(basis_open(&host, 320, 480, 2));
    assert(basis_tick(&host) && value[label] == 20 && commits == 1);
    assert(basis_tick(&host) && commits == 1);
    assert(basis_press(&host) && basis_tick(&host) && value[label] == 25 && commits == 2);
    assert(basis_press(&host) && basis_press(&host) && basis_tick(&host));
    assert(value[label] == 35 && commits == 3 && basis_stat(host.instance, BASIS_BUILDS) == 1);
    assert(basis_close(&host) && measured == 3 && retired == measured);
    puts("by_fives: 20,20,25,35 builds=1 commits=3 measured=3 retired=3 clean=1");
    return 0;
}
C
clang -std=c11 -Wall -Wextra -Werror -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared \
    _build/customer.c platforms/shared/{basis,editor,canvas}.c _build/hosts/counter/button_native.a -lm -o _build/customer
_build/customer
