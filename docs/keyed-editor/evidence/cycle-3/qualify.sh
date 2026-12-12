#!/usr/bin/env bash
# Run the current regression suite against only the pre-fix coordinator.
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH" TMPDIR="$PWD/_build/tmp"
root=$PWD
probe=$(mktemp -d "$root/_build/old-editor.XXXXXX")
cp -R scripts src platforms moon.mod moon.work README.mbt.md "$probe/"
ln -s "$root/.deps" "$probe/.deps"
git show 9aeaa0f:src/app/editor.mbt > "$probe/src/app/editor.mbt"
cd "$probe"
moon test ./src/app --target native --filter '*E*' > memory.txt
moon test ./src/app --target native --filter '*source value in flight*' >> memory.txt
bash scripts/build-button-root.sh editor replay
out=_build/hosts/editor
python3 scripts/editor-journey.py > _build/hosts/editor_journey.h
clang -std=c11 -Wall -Wextra -Werror -Wswitch-enum -I"$HOME/.moon/include" \
    -Isrc/button_native -Iplatforms/shared -I_build/hosts \
    platforms/shared/{basis,editor,editor_roundtrip}.c "$out/button_native.a" -lm -o "$out/roundtrip"
"$out/roundtrip" > archive.txt
for log in memory.txt archive.txt; do
    echo "$log"
    grep '^KE2 .*step=6 ' "$log"
    code=0
    python3 scripts/check-editor-coverage.py "$log" > rejected.txt 2>&1 || code=$?
    echo "checker exit=$code"
    test "$code" = 1
    grep 'unexpected KE2 record.*KE2 path=5 step=6' rejected.txt
done
