"""Time the classifiers five times per observed host, excluding compilation/replay."""
from pathlib import Path
import re
import statistics
import subprocess
import sys

log = Path(sys.argv[1]).read_text()
for index, backend in enumerate(('native', 'js', 'wasm-gc', 'c11', 'ios'), 4):
    if index < 7:
        source = 'moon'
        path = Path('_build') / f'n3-{backend}.txt'
        part = log.split(f'==> [{index}/7]', 1)[1].split(f'==> [{index+1}/7]', 1)[0]
        path.write_text(part.split('MoonBit discovery passed=', 1)[0])
    else:
        source = backend
        path = Path('_build/hosts/article') / ('roundtrip.txt' if backend == 'c11' else 'ios.txt')
    frames = [line for line in path.read_text().splitlines() if line.startswith(('N1 frame ', 'N2 frame ', 'N3 frame ', 'N1 exit ', 'N2 exit ', 'N3 exit '))]
    # Platform-native work counters differ. Compare the shared diagnostics
    # exactly, then qualify each host separately including native work.
    shared = sorted(line.split(' native=')[0] for line in frames)
    if index == 4:
        reference = shared
    assert shared == reference and len(shared) == 124
    print(f'{backend} common observations={len(shared)} match native')
    samples = []
    for _ in range(5):
        output = subprocess.check_output(['python3', 'scripts/check-navigation.py', source, path], text=True)
        groups = re.findall(r'^K1/K2 (N[123]) .* passed=(\d+) failed=0 unknown=0 ms/record=([\d.]+)$',
                            output, re.M)
        assert [(g, int(count)) for g, count, _ in groups] == [('N1', 28 if backend == 'ios' else 43), ('N2', 36), ('N3', 60)]
        samples.append(float(groups[0][2]))
    print(backend, output.rstrip(), sep='\n')
    print('ms/record', samples, 'median', statistics.median(samples))
