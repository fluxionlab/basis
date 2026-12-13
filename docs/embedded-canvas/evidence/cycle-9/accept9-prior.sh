#!/bin/bash
# Reuse the earlier acceptance cases against the final product. Only
# injection sites change. The project sources and historical files stay intact.
set -euo pipefail
d=docs/embedded-canvas/evidence
tmp=$(mktemp -d "$PWD/_build/tmp/prior9.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
case "${1:?prior or ios}" in
prior)
    python3 - "$tmp/run.sh" <<'PY'
from pathlib import Path
import sys
base=Path('docs/embedded-canvas/evidence')
script=(base/'cycle-6/legacy.sh').read_text()
key="save('prior',prior)"
assert script.count(key)==1
old='app.base == 0 || app.dirty || self.retry'
present='app.base == 0 || self.retry'
assert Path('src/app/canvas.mbt').read_text().count(present)==1
assert (base/'cycle-2/qualify.sh').read_text().count(old)==1
needle='start = source.index("reject K1 canvas")'
assert (base/'cycle-4/prior.sh').read_text().count(needle)==1
updated='source = source.replace('+repr(old)+','+repr(present)+')\n'+needle
Path(sys.argv[1]).write_text(script.replace(key,f"save('prior',prior.replace({needle!r},{updated!r}))"))
PY
    bash "$tmp/run.sh" prior
    ;;
ios)
    # E4 added two close calls before E1. Locate the original E1 close
    # by its containing method, not by counting all close calls.
    python3 - "$tmp/scroll.sh" <<'PY'
from pathlib import Path
import sys
script=Path('docs/embedded-canvas/evidence/cycle-3/accept3-ios.sh').read_text()
key='assert s.count(at) == 1'
end='p.write_text(s)'
assert script.count(key)==1 and script.count(end)==1
script=script.replace(key,'''begin=s.index("- (void)testChartJourney {")
stop=s.index("- (void)checkBoard:", begin)
prefix, s, suffix = s[:begin],s[begin:stop],s[stop:]
assert s.count(at)==1''').replace(end,'p.write_text(prefix+s+suffix)')
Path(sys.argv[1]).write_text(script)
PY
    run_probe() { echo ">>> $*"; bash "$@"; echo "exit=0"; }
    run_probe "$tmp/scroll.sh"
    run_probe "$tmp/scroll.sh" --double-offset
    run_probe "$d/cycle-3/qualify-ios.sh"
    run_probe "$d/cycle-3/clip-ios.sh"
    run_probe "$d/cycle-4/accept4-ios.sh"
    run_probe "$d/cycle-4/qualify-ios.sh" board
    run_probe "$d/cycle-5/accept5-uikit.sh"
    run_probe "$d/cycle-6/negative-ios.sh"
    ;;
*) exit 2 ;;
esac
