"""Challenge the common decision rule with each actual macOS G reporting path."""
from pathlib import Path
import re
import subprocess
import sys
from tempfile import TemporaryDirectory

sections = re.split(r'^==> \[[4-7]/7\] ', Path(sys.argv[1]).read_text(), flags=re.M)
assert len(sections) == 5
runs = dict(zip(('native', 'js', 'wasm-gc'), sections[1:4]))
runs['C11'] = Path('_build/hosts/editor/roundtrip.txt').read_text()
runs['UIKit'] = Path('_build/hosts/editor/ios.txt').read_text()
for backend, raw in runs.items():
    ios = backend == 'UIKit'
    # Exclude checker summaries. Restore the record stream seen by G.
    if not ios:
        raw = raw.split('Total tests:')[0]
    flags = ['--ios'] if ios else []
    with TemporaryDirectory(dir='_build') as folder:
        path = Path(folder) / 'copy'
        def run(content, error=None):
            path.write_text(content)
            process = subprocess.run(['python3', 'scripts/check-editor-coverage.py', *flags, str(path)],
                                     capture_output=True, text=True)
            if process.returncode != int(bool(error)) or error and error not in process.stderr:
                raise RuntimeError((backend, error, process.returncode, process.stderr))
            print(backend, 'exit', process.returncode, error or 'intact')
        run(raw)
        for name, step, field, expected in (
                ('W2', 2, 'offset', 'failed=1 unknown=0 unexpected W2 record'),
                ('W3Commit', 10, 'rows', 'failed=1 unknown=0 unexpected W3Commit record'),
                ('W4Head', 3, 'work', 'failed=1 unknown=0 unexpected W4Head record'),
                ('W4Batch', 6, 'name', 'failed=0 unknown=1 unknown')):
            pattern = re.compile(fr'{name} n=10000 step={step} [^\n]+')
            originals = pattern.findall(raw)
            assert len(originals) == (2 if ios else 1)
            for original in originals:
                if field == 'name':
                    replacement = original.replace(name, 'W99', 1)
                elif field == 'offset':
                    replacement = re.sub('offset=(\\d+)', lambda m: 'offset='+str(int(m[1])*2), original)
                elif field == 'rows':
                    replacement = re.sub('([=/])2:(\\d+):', lambda m: m[1]+'2:2:', original)
                else:
                    replacement = original.replace('work=1,', 'work=2,')
                assert original != replacement
                run(raw.replace(original, replacement, 1), expected)
