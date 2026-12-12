#!/usr/bin/env bash
set -euo pipefail
e="$PWD/docs/keyed-editor/evidence/cycle-8"
probe="$PWD/_build/editor-c8-${PROBE_ID:-recheck}"
export DELTA_DIR="$PWD/.deps/delta" LAYOUT_DIR="$PWD/.deps/layout" LOCUS_DIR="$PWD/.deps/locus"
phase=${1:?red or green}
if [[ $phase == red ]]; then
    git clone -q --no-local . "$probe"
    cd "$probe"
    git checkout -q --detach 097eba2
    bash scripts/ensure-deps.sh
    bash scripts/build-button-root.sh editor replay
    python3 - "$e/../cycle-7" <<'PY'
from pathlib import Path
import sys
p = Path("platforms/ios/EditorTests.m")
parts = [Path(sys.argv[1], "accept-"+name+".m").read_text() for name in ("extra", "variants")]
p.write_text(p.read_text().replace("- (void)testReplay", "\n".join(parts)+"\n- (void)testReplay"))
PY
elif [[ $phase == green ]]; then
    cp platforms/ios/{Editor.m,Editor.h,Counter.m} "$probe/platforms/ios/"
    cd "$probe"
else
    exit 1
fi
code=0
bash scripts/test-ios.sh _build/hosts/editor/button_native.c 3 > "$e/probe-$phase.txt" 2>&1 || code=$?
result=$(awk '/Writing result bundle at path/ {getline; print $1}' "$e/probe-$phase.txt")
xcrun xcresulttool get test-results tests --path "$result" > "$e/probe-$phase.json"
tail -15 "$e/probe-$phase.txt"
echo "exit $code"
exit "$code"
