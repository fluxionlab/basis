#!/usr/bin/env bash
# Disable only the source revision comparison in an isolated copy.
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH" TMPDIR="$PWD/_build/tmp"
root=$PWD
probe=$(mktemp -d "$root/_build/old-editor.XXXXXX")
cp -R scripts src platforms moon.mod moon.work README.mbt.md "$probe/"
ln -s "$root/.deps" "$probe/.deps"
sed 's/self.refresh_basis == Some(current.version)/self.refresh_basis is Some(_)/' src/app/editor.mbt > "$probe/src/app/editor.mbt"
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
    grep -E '^KE3 path=(10 step=4|13 step=4|30 step=7) ' "$log"
    code=0
    python3 scripts/check-editor-coverage.py "$log" > rejected.txt 2>&1 || code=$?
    echo "checker exit=$code"
    test "$code" = 1
    grep 'unexpected KE3 records paths=.*path=30' rejected.txt
done
