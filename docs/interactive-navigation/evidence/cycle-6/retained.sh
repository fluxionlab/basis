#!/usr/bin/env bash
# Re-run the original C4 probes and C5 mutations after grouping invalidation
# of the active id and recognizer in one block.
set -euo pipefail
c=docs/interactive-navigation/evidence/cycle-5
bash "$c/accept-probes.sh"
run=$(mktemp -d "$PWD/_build/retained-edge.XXXXXX")
python3 - "$c/regressions.sh" "$run/regressions.sh" <<'PY'
from pathlib import Path
import sys
p=Path(sys.argv[1]).read_text()
before='"if (covered) _active = 0;", ""'
assert p.count(before)==1
Path(sys.argv[2]).write_text(p.replace(before, r'"if (covered) {\n        _active = 0;", "if (covered) {"'))
PY
bash "$run/regressions.sh"
