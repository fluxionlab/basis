#!/bin/bash
# The XML / converted UIKit lines in cycle-5/qualify are parser fixtures
# only. Add the new case, lines and faults without removing old probes.
set -euo pipefail
export BASIS_JAVA_DEPS="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
out="$PWD/_build/chart-java"
base=docs/embedded-canvas/evidence
tmp=$(mktemp -d "$PWD/_build/tmp/replay7.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
python3 - "$out" "$tmp" <<'PY'
from pathlib import Path
import sys
s=(Path(sys.argv[1])/'legacy.sh').read_text()
# Adapt the generated cycle-5 probe in a temporary directory.
start=s.index('for name in "$@";')
s=s[:start]+"""python3 - "$tmp" <<'ADAPT'
from pathlib import Path
import sys
p=Path(sys.argv[1])/'qualify.sh'
s=p.read_text().replace("'board','interaction'", "'board','interaction','sharedParagraph'")
s=s.replace("'ChartE3 ')", "'ChartE3 ','ChartE4 ','ChartPool ')")
s=s.replace('for rows in [methods[:2]', 'for rows in [methods[:-1],methods[:2]')
s=s.replace("    ('missing end',", '''
    ('missing shared case',base.replace('sharedParagraph','other'),'unknown android chart tests'),
    ('missing pool',base.replace('ChartPool 0','RemovedPool 0'),'missing or extra E4 records'),
    ('stale label',base.replace('ChartE4 frame 2 0','ChartE4 frame 2 1'),'unexpected CanvasE4 frame 2'),
    ('missing end',''')
p.write_text(s)
ADAPT
"""+s[start:]
(Path(sys.argv[2])/'replay.sh').write_text(s)
PY
bash "$tmp/replay.sh" loss contact accept5-id qualify qualify-jni
bash "$base/cycle-6/compare-touch.sh"
bash "$base/cycle-4/measure.sh"
bash "$base/cycle-4/qualify.sh"
