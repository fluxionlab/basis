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
    # Compare in source order inside each group. The order in which different
    # tests execute may differ between the ordinary app and MoonBit.
    lines = path.read_text().splitlines()
    frames = [row for group in ('N1', 'N2', 'N3', 'N4') for row in lines
              if row.startswith((group+' frame ', group+' exit ', group+' detach '))]
    # Platform-native work counters differ. Compare the shared diagnostics
    # exactly, then qualify each host separately including native work.
    shared = [line.split(' native=')[0] for line in frames]
    if index == 4:
        reference = shared
    assert shared == reference and len(shared) == 280
    print(f'{backend} common observations={len(shared)} match native')
    samples = []
    for _ in range(5):
        output = subprocess.check_output(['python3', 'scripts/check-navigation.py', source, path], text=True)
        groups = re.findall(r'^K1/K2 (N[1234]) .* passed=(\d+) failed=0 unknown=0 ms/record=([\d.]+)$',
                            output, re.M)
        assert [(g, int(count)) for g, count, _ in groups] == [('N1', 28 if backend == 'ios' else 43), ('N2', 36), ('N3', 60), ('N4', 156)]
        samples.append(float(groups[0][2]))
    print(backend, output.rstrip(), sep='\n')
    print('ms/record', samples, 'median', statistics.median(samples))
