"""After G, mutate the submission count of each real frame, one at a time."""
from pathlib import Path
from contextlib import redirect_stdout
from io import StringIO
import runpy, sys, re

sys.dont_write_bytecode = True
sys.path.insert(0, 'scripts')
classifier = runpy.run_path('scripts/check-adaptive.py')
check = classifier['check']
gates = Path(sys.argv[1]).read_text()
for source, label in [('moon', 'native'), ('moon', 'js'), ('moon', 'wasm-gc'),
                      ('c11', 'roundtrip'), ('ios', 'ios')]:
    if source == 'moon':
        block = gates.split(f'Running {"test" if label=="native" else "isomorphic test"} suite on {label} backend')[1]
        block = block.split('MoonBit discovery')[0]
    else:
        block = Path(f'_build/hosts/editor/{label}.txt').read_text()
    counts = []
    with redirect_stdout(StringIO()):
        check(source, block)
    for n, fn in enumerate(['check','check_document','check_article','check_draws','check_pictures','check_races'], 1):
        cases = list(re.finditer(f'^Adaptive A{n} step=[0-9]+ .* calls=([01]) ', block, re.M))
        for case in cases:
            fault = block[:case.start(1)] + '2' + block[case.end(1):]
            try:
                with redirect_stdout(StringIO()):
                    classifier[fn](source, fault)
            except SystemExit as exc:
                assert f'A{n} passed=0 failed=1 unknown=0' in str(exc), exc
            else:
                raise AssertionError((source, case[0]))
        counts.append(len(cases))
    assert counts == [11,18,7,10,16,65], counts
    print(f'{label}: A1-A6 rejected {counts} frames with two submissions, {sum(counts)} total', flush=True)
    with redirect_stdout(StringIO()):
        check(source, block)
    print('Restored: all six groups pass', flush=True)
