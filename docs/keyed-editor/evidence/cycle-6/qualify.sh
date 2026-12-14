#!/usr/bin/env bash
# Suppress storage on composition in an isolated checkout. The control still
# looks correct, so both replays must catch the missing deferred request.
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH" TMPDIR="$PWD/_build/tmp"
probe=$(mktemp -d "$PWD/_build/e3-qualification.XXXXXX")
cp -R scripts src platforms moon.mod moon.work README.mbt.md "$probe/"
ln -s "$PWD/.deps" "$probe/.deps"
sed 's/if native.marked_start >= 0 {/if native.marked_start >= 0 { self.pending = None;/' \
    src/app/editor.mbt > "$probe/src/app/editor.mbt"
if cmp -s src/app/editor.mbt "$probe/src/app/editor.mbt"; then exit 1; fi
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
    grep '^E3 path=1 step=3 ' "$log"
    code=0
    python3 scripts/check-editor-coverage.py "$log" > rejected.txt 2>&1 || code=$?
    echo "checker exit=$code"
    test "$code" = 1
    grep "unexpected E3 record 'E3 path=1 step=3 " rejected.txt
done
