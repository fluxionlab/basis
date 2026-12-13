"""Byte-for-byte comparison of stable N1–N4 traces, including native work."""
from pathlib import Path

root = Path(__file__).parent.parent
for host in ('roundtrip','ios'):
    path = Path('_build/hosts/article') / (host+'.txt')
    inputs = [
        'cycle-1/n1-frames.txt' if host=='roundtrip' else 'cycle-3/ios-frames.txt',
        'cycle-4/memory-frames.txt' if host=='roundtrip' else 'cycle-4/ios-frames.txt',
        'cycle-7/frames.txt', 'cycle-8/frames.txt',
    ]
    for n, (count, baseline) in enumerate(zip((28,36,60,156),inputs), 1):
        prefix = tuple(f'N{n} {kind} ' for kind in ('frame','exit','detach'))
        expected = (root/baseline).read_text().splitlines()
        if n >= 3:
            begin = expected.index(str(path)) + 1
            expected = expected[begin:begin+count]
        expected = [line for line in expected if line.startswith(prefix)]
        observed = [line for line in path.read_text().splitlines() if line.startswith(prefix)]
        assert len(expected) == count and observed == expected, (host,n,baseline)
        print(host, 'N'+str(n), len(observed), 'unchanged from', baseline)
