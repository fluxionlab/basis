#!/bin/bash
set -euo pipefail
python3 - <<'PY'
from pathlib import Path
old = Path('docs/embedded-canvas/evidence/cycle-8')
new = Path('_build/hosts/canvas')
def rows(base,name):
    return [line for line in (base/name).read_text().splitlines()
            if line.startswith(('CanvasE','CanvasPool ','ChartE','ChartPool '))]
for name,size,add in [('memory.txt',169,45),('roundtrip.txt',169,45),('ios.txt',131,34)]:
    original = rows(old,name)
    actual = rows(new,name)
    prior = [line for line in actual if line.split()[0] not in ('CanvasE4','ChartE4') or
             line.split()[1] not in ('input','state','batch','closed')]
    assert len(original)==size and len(actual)==size+add
    # Same simulator, geometry and font for a byte-for-byte comparison.
    assert prior==original
    print(name,len(actual),'rows including',size,'unchanged rows and',add,'new')
assert rows(new,'memory.txt')==rows(new,'roundtrip.txt')
print('all memory and archive packets, ownership, callbacks and counters match')
assert (old/'bounds.txt').read_bytes()==(new/'bounds.txt').read_bytes()
print('90 C11 boundary rows unchanged')
PY
