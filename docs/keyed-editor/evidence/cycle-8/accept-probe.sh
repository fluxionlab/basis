#!/bin/bash
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH"
export DELTA_DIR="$PWD/.deps/delta" LAYOUT_DIR="$PWD/.deps/layout" LOCUS_DIR="$PWD/.deps/locus"
E="$PWD/docs/keyed-editor/evidence/cycle-8"
git clone --no-local . _build/keyed-probe8
cd _build/keyed-probe8
git checkout --detach bb3318e
bash scripts/ensure-deps.sh
python3 - "$E" <<'PY'
from pathlib import Path
import sys
p = Path('platforms/ios/EditorTests.m')
e = Path(sys.argv[1])
parts = [e.parent/'cycle-7'/'accept-extra.m', e.parent/'cycle-7'/'accept-variants.m', e/'accept-boundary.m']
p.write_text(p.read_text().replace('- (void)testReplay', '\n'.join(x.read_text() for x in parts)+'\n- (void)testReplay'))
PY
bash scripts/build-button-root.sh editor replay
result=0
bash scripts/test-ios.sh _build/hosts/editor/button_native.c 3 > "$E/accept-probe.txt" 2>&1 || result=$?
bundle="$(find _build/hosts -name '*.xcresult' | head -1)"
xcrun xcresulttool get test-results tests --path "$bundle" > "$E/accept-probe.json"
echo "XCTest status $result"
exit "$result"
