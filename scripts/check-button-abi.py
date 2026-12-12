"""Check the complete compiled entry against the archive and linked C callers."""
from collections import Counter
from pathlib import Path
import re
import subprocess
import sys

out = Path(sys.argv[1])


def symbols(path, kind):
    entries = []
    for line in subprocess.check_output(['nm', '-g', path], text=True).splitlines():
        parts = line.split()
        if len(parts) >= 2 and parts[-2] == kind:
            name = parts[-1]
            entries.append(name[1:] if sys.platform == 'darwin' else name)
    return entries


generated = out / 'generated.o'
exports = set(symbols(generated, 'T'))
callbacks = {name for name in symbols(generated, 'U') if name.startswith('basis_')}
called = set(symbols(out / 'basis.o', 'U') + symbols(out / 'roundtrip.o', 'U'))
archive = Counter(symbols(out / 'button_native.a', 'T'))
if sys.argv[2:] != ['--editor-replay'] and archive['basis_editor_fixture']:
    sys.exit('unexpected replay fixture in ordinary archive')
if 'moonbit_init' not in exports or exports - called:
    sys.exit(f'missing initialization or uncalled generated exports: {exports - called}')
for name in sorted(exports | callbacks):
    if archive[name] != 1:
        sys.exit(f'expected one archive definition of {name}, got {archive[name]}')
    print(f'ABI {name} x1')

# The C compiler already checked the generated ABI with abi.h. Require a
# matching, explicit borrow for every reference crossing that boundary.
seen = set()
sources = list(Path('src/button_native').glob('*.mbt'))
if sys.argv[2:] == ['--editor-replay']:
    sources.append(Path('scripts/editor-replay-entry.mbt'))
for path in sources:
    for block in path.read_text().split('///|'):
        if '#export_name' not in block and 'extern "C"' not in block:
            continue
        name = re.search(r'#export_name\("(\w+)"\)|=\s*"(\w+)"', block)
        signature = re.search(r'\bfn\s+\w+\(([^)]*)\)\s*->\s*(\w+)', block)
        if not name or not signature or signature[2] not in ('Unit', 'Int32', 'Double'):
            sys.exit(f'unknown ABI in {path}: {block}')
        symbol = name[1] or name[2]
        if symbol in seen or symbol not in (exports if name[1] else callbacks):
            sys.exit(f'unexpected ABI declaration {symbol}')
        seen.add(symbol)
        for field in signature[1].split(','):
            if not field.strip():
                continue
            param, ty = (x.strip() for x in field.split(':'))
            if ty in ('Int32', 'Double'):
                continue
            borrowed = [name.strip() for group in re.findall(r'^#borrow\(([^)]+)\)$', block.split('fn ')[0], re.M)
                        for name in group.split(',')]
            if ty not in ('String', 'Bytes') or borrowed.count(param) != 1:
                sys.exit(f'unknown ownership: {symbol} {field}')
            print(f'{symbol} borrows {param}: {ty}')
if seen | {'moonbit_init'} != exports | callbacks:
    sys.exit('generated ABI and source boundaries disagree')
print(f'ABI exports={len(exports)} callbacks={len(callbacks)} failed=0 unknown=0')
