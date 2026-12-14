#!/usr/bin/env bash
# Rerun W2, with only the c5 width substitution. Leave W2Width unchanged.
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH"
work=$(mktemp -d "$PWD/_build/window-s3-action.XXXXXXXX")
cp -R src moon.mod moon.work README.mbt.md scripts platforms "$work/"
ln -s "$PWD/.deps" "$work/.deps"
cd "$work"
echo "$PWD"
export TMPDIR="$PWD/_build/tmp"
mkdir -p "$TMPDIR"
python3 - <<'PY'
from pathlib import Path
for file, before, after in [
    ('src/app/editor_fixture_wbtest.mbt', '103 => (n, n, (299, 48.5))',
     '103 => (n, n, (if fixture.base_width == 320 { 0.125 } else { 299 }, 48.5))'),
    ('scripts/check-editor-coverage.py', '299 if action == -103 else 298',
     '(0.125 if name == "W2" else 299) if action == -103 else 298')
]:
    path = Path(file)
    source = path.read_text()
    assert source.count(before) == 1
    path.write_text(source.replace(before, after))
PY
moon test src/app --target native > _build/memory.log
python3 scripts/check-editor-coverage.py _build/memory.log | grep '^K1/K2 W2 n='
bash scripts/build-button-root.sh editor replay
python3 scripts/editor-journey.py > _build/hosts/editor_journey.h
clang -std=c11 -Wall -Wextra -Werror -Wswitch-enum -I"$HOME/.moon/include" -Isrc/button_native \
    -Iplatforms/shared -I_build/hosts -fwrapv -fno-strict-aliasing -ffp-contract=off -DBASIS_ROOT=1 \
    platforms/shared/basis.c platforms/shared/editor.c platforms/shared/editor_roundtrip.c \
    _build/hosts/editor/button_native.a -lm -o _build/hosts/probe
_build/hosts/probe > _build/roundtrip.log
grep '^W2 n=32 step=5 ' _build/roundtrip.log
python3 scripts/check-editor-coverage.py _build/roundtrip.log | grep '^K1/K2 W2 n='
bash scripts/test-ios.sh "$PWD/_build/hosts/editor/button_native.c" 3 > _build/ios.log
grep -E '^Passed XCTest|^BasisWindow .* W2 n=32 step=5 ' _build/ios.log
python3 scripts/check-editor-coverage.py --ios _build/ios.log | grep ' W2 n='
