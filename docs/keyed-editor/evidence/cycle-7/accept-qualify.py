"""Qualify the UIKit comparator on the three memory runs and real iOS results."""
import importlib.util
from pathlib import Path
import sys
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("compare", "scripts/check-editor-platform.py")
compare = importlib.util.module_from_spec(spec)
spec.loader.exec_module(compare)
log = Path(__file__).with_name('accept-ci.txt').read_text()
rows = [row for row in log.splitlines() if row.startswith("BasisEditor ")]
assert len(rows) == 93, len(rows)
for prefix, count in (('E1',21), ('E2',21), ('E3',52)):
    results = [row for row in log.splitlines() if row.startswith(prefix)]
    assert len(results) == count*4, len(results)
    for i in range(3):
        assert results[i*count:(i+1)*count] == results[-count:]
    print(f'{prefix} all {count} memory and archive records match on native, js and wasm-gc')
archive = log.split('==> [7/7]')[1]
def reject(changed, why):
    try:
        compare.check(archive, '\n'.join(changed))
    except SystemExit as exc:
        assert why in str(exc), exc
        return
    raise AssertionError('corrupted record accepted')

compare.check(archive, '\n'.join(rows))
for i in range(len(rows)):
    reject(rows[:i] + rows[i+1:], 'unexpected record count')
print('93 individual row deletions rejected')
for i in range(1, len(rows)):
    reject(rows[:i-1]+[rows[i],rows[i-1]]+rows[i+1:], 'unexpected' if 'step=' not in rows[i-1]
           else ('platform disagreement' if 'step=' in rows[i] else 'missing or unknown'))
print('92 adjacent swaps rejected')
for prefix, old, new, reason in [
    ('E1 path=0 step=3', 'shown=65,66,67', 'shown=66,65,67','disagreement'),
    ('E1 path=0 step=2', 'decisions=1', 'decisions=0', 'unexpected native'),
    ('E1 path=1 step=4', '20320', '110,105','disagreement'),
    ('E1Close path=2', 'clean=1', 'clean=0','unexpected exit'),
    ('E2 path=0 step=15', ':2,2,2,0,2,1', ':2,2,2,-1,-1,1', 'disagreement'),
    ('E2 path=0 step=18', '66:10:', '66:2:', 'disagreement'),
    ('E3 path=0 step=4', 'setters=1', 'setters=0','unexpected selection'),
    ('E3 path=1 step=4', 'snapshots=3', 'snapshots=4','unexpected native'),
    ('E3 path=2 step=4', '3,0,0', '3,1,1','disagreement'),
    ('E3 path=3 step=4', '3,2,2', '2,2,2','disagreement'),
    ('E3 path=4 step=7', 'accepted=0', 'accepted=1','disagreement'),
    ('E3 path=5 step=3', 'layouts=', 'unknown=', 'missing or unknown'),
]:
    mutated = [row.replace(old, new, 1) if row.startswith('BasisEditor '+prefix+' ') else row for row in rows]
    reject(mutated, reason)
    print(f'{prefix} rejected {old} -> {new}')
reject(rows+['BasisEditor E9'], 'unexpected record count')
compare.check(archive, '\n'.join(rows))
