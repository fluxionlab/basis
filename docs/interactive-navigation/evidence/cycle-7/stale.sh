#!/usr/bin/env bash
# Change the actual transport, then require the captured stale callback
# to reach the N3 assertion in both C and Java tests.
set -euo pipefail
src="$PWD"
dir=$(mktemp -d "$src/_build/n3-stale.XXXXXX")
export TMPDIR="$dir"
export BASIS_JAVA_DEPS="${BASIS_JAVA_DEPS:-$src/_build/android-source-check}"
git archive HEAD scripts platforms/shared platforms/android src/button_native src/app | tar -xf - -C "$dir"
cd "$dir"
mkdir -p _build/hosts/article
cp "$src/_build/hosts/article/button_native.a" _build/hosts/article/
python3 scripts/navigation-journey.py > navigation_journey.h
runtest() {
    clang -std=c11 -Wall -Wextra -Werror -Wswitch-enum -DBASIS_ROOT=3 \
        -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared -I. \
        -fwrapv -fno-strict-aliasing -ffp-contract=off \
        platforms/shared/{basis,editor,article_roundtrip}.c _build/hosts/article/button_native.a -lm -o probe
    ./probe > output.log
}
cp platforms/shared/basis.c basis.c
# Replace only the guard, keeping the captured number referenced and all
# ordinary auto-numbered callbacks valid, even under -Werror.
sed 's/sequence \&\& sequence != host->sequence + 1/sequence \&\& sequence > host->sequence + 1/' basis.c > platforms/shared/basis.c
code=0
runtest 2>rejection.txt || code=$?
test "$code" != 0
grep 'Assertion failed: .*editor_back_at.*target' rejection.txt
mv basis.c platforms/shared/basis.c
runtest
grep 'N3 exit cap=1' output.log
cp platforms/android/bridge.c bridge.c
sed 's/progress, (uint32_t)sequence);/progress, (uint32_t)sequence == s->host.sequence ? 0 : (uint32_t)sequence);/' bridge.c > platforms/android/bridge.c
code=0
bash "$src/docs/interactive-navigation/evidence/cycle-7/jni-n3.sh" > mutation.txt 2>&1 || code=$?
test "$code" = 1
grep -q 'step=10 op=17 calls=1' mutation.txt
grep 'AssertionError' mutation.txt
mv bridge.c platforms/android/bridge.c
bash "$src/docs/interactive-navigation/evidence/cycle-7/jni-n3.sh" > restored.txt
grep 'exit sessions=0 retired=2 feedback=2' restored.txt
