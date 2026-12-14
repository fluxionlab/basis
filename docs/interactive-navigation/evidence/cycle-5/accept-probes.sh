#!/usr/bin/env bash
# Reuse c4's independent inputs and runner verbatim on the current HEAD.
set -eu
export PATH="$HOME/.moon/bin:$PATH" TMPDIR="$PWD/_build/tmp"
probe_dir=$(mktemp -d "$PWD/_build/nav-probes.XXXXXX")
python3 - "$probe_dir" <<'PY'
from pathlib import Path
import re, sys
doc=Path('docs/interactive-navigation/evidence/cycle-4/accept4-probes.md').read_text()
run,=re.findall(r'```bash\n(.*?)```',doc,re.S)
inputs=re.findall(r'```objc\n(.*?)```',doc,re.S)
assert len(inputs)==2
out=Path(sys.argv[1])
for i, body in enumerate(inputs, 1):
    extra=out/f'case-{i}.m'
    extra.write_text(body)
    (out/f'run-{i}.sh').write_text(run.replace('cp _build/extra.m "$probe/"',f'cp "{extra}" "$probe/extra.m"'))
PY
failed=0
for i in 1 2; do
    rc=0
    bash "$probe_dir/run-$i.sh" > "$probe_dir/out-$i.txt" 2>&1 || rc=$?
    echo "IN-C4-0$i exit=$rc"
    grep -E 'N2 (extra variant|docked view)|: error: -\[ArticleTests|^Passed XCTest|^Failing tests:' "$probe_dir/out-$i.txt" || tail -12 "$probe_dir/out-$i.txt"
    if [[ "$rc" != 0 ]]; then failed=1; fi
done
exit "$failed"
