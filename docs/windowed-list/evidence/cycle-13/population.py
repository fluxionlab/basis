"""Summarize an unmodified macOS G log. G itself checks the independent oracle."""
import ast
from collections import Counter, defaultdict
from pathlib import Path
import re
import sys

log = Path(sys.argv[1]).read_text()
source = Path('src/app/editor_wbtest.mbt').read_text()
tables = {k: ast.literal_eval(v) for k, v in re.findall(
    r'^let (w\w*) : Array\[Int32\] = (\[[^\]]*\])', source, re.M)}
sizes = tables.pop('window_sizes')
edges = tables.pop('window_edges')
actions = {k.replace('_', '').lower(): v for k, v in tables.items()}
print('sizes', sizes, 'edge inputs', edges)
for key, trace in actions.items():
    print(key, len(trace), trace)
expect = Counter((key, n, i, a) for key, steps in actions.items()
                 for n in sizes for i, a in enumerate(steps))
closes = Counter((key, n) for key in actions for n in sizes)
sections = re.split(r'^==> \[[4-7]/7\] ', log, flags=re.M)
assert len(sections) == 5
groups = dict(zip(('native', 'js', 'wasm-gc', 'C11'), sections[1:]))
groups['C11'] = Path('_build/hosts/editor/roundtrip.txt').read_text()
ios = defaultdict(list)
for line in Path('_build/hosts/editor/ios.txt').read_text().splitlines():
    if line.startswith('BasisWindow mode='):
        _, mode, scale, row = line.split(' ', 3)
        ios[f'UIKit {mode} {scale}'].append(row)
assert len(ios) == 2
groups.update({k: '\n'.join(v) for k, v in ios.items()})
for group, text in groups.items():
    frames, exits = Counter(), Counter()
    batches = controls = gaps = nodes = peak = node_peak = 0
    for line in text.splitlines():
        if not line.startswith('W'):
            continue
        name, values = line.split(' ', 1)
        fields = dict(kv.split('=', 1) for kv in values.split())
        n = int(fields['n'])
        if name.endswith('Close'):
            assert fields['clean'] == '1'
            exits[name[:-5].lower(), n] += 1
            continue
        frames[name.lower(), n, int(fields['step']), int(fields['action'])] += 1
        work = list(map(int, fields['work'].split(',')))
        stats = list(map(int, fields['stats'].split(',')))
        assert len(work) == 8 and len(stats) == 43
        assert work[0] in (0, 1) and work[1] == 0
        rows = fields['rows'].split('/') if fields['rows'] else []
        assert len(rows) == stats[21] and stats[39] <= 3
        assert stats[14] == 1 + len(rows) + stats[39]
        assert stats[15:17] == [0, 0]
        for row in rows:
            key, tag, y, height, width, screen = map(int, row.split(':')[:6])
            assert min(key, tag, height, width) > 0 and y - int(fields['offset']) == screen
        batches += work[0]
        controls += len(rows)
        gaps += stats[39]
        nodes += stats[14]
        peak = max(peak, stats[37], work[-1])
        node_peak = max(node_peak, stats[38])
    assert frames == expect and exits == closes, (group, expect - frames, frames - expect, closes - exits, exits - closes)
    print(group, f'frames={sum(frames.values())} closes={sum(exits.values())} attempts={batches}',
          f'row_frames={controls} gap_frames={gaps} node_frames={nodes} peak_rows={peak} peak_nodes={node_peak}')
