"""Require the same host-transfer outcomes from memory, UIKit and Android Views."""
from pathlib import Path
import sys

# Prior action, subsequent action, native state on arrival and final native
# text before the valid write. In particular, unmark keeps ni but advances
# the native revision. A missing mark at revision 2 is always a failure.
paths = [
    (74, 4, 2, '你'), (3, 62, 2, ''), (2, 63, 2, 'ni'),
    (63, 0, 3, 'ni'), (62, 0, 3, ''), (4, 0, 3, '你'), (0, 4, 2, '你'),
]
actual = [r for r in Path(sys.argv[1]).read_text().splitlines() if r.startswith('Handover ')]
if len(actual) != len(paths):
    sys.exit(f'unknown or missing handover rows {len(actual)} expected {len(paths)}')
for path, (before, after, version, ended) in enumerate(paths):
    mark = '0,2' if version == 2 else '-1,-1'
    expected = (f'Handover path={path} before={before} after={after} version={version} '
                f'mark={mark} ended={ended} write=好 clean=1')
    if actual[path] != expected:
        sys.exit(f'wrong handover result {actual[path]!r} expected {expected!r}')
print(f'KE-C7-01 handover passed={len(paths)} failed=0 unknown=0')
