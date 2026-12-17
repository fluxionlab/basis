#!/usr/bin/env python3
"""Verify src/ui_native/ foreign_library archive ABI, single moonbit_init, and #borrow annotations."""
from collections import Counter
from pathlib import Path
import re
import subprocess
import sys

out = Path(sys.argv[1])


def symbols(path: Path, kind: str) -> list[str]:
    entries = []
    for line in subprocess.check_output(['nm', '-g', str(path)], text=True).splitlines():
        parts = line.split()
        if len(parts) >= 2 and parts[-2] == kind:
            name = parts[-1]
            entries.append(name[1:] if sys.platform == 'darwin' else name)
    return entries


def declarations():
    for path in sorted(Path('src/ui_native').glob('*.mbt')):
        for block in path.read_text().split('///|'):
            if '#export_name' not in block and 'extern "C"' not in block:
                continue
            m = re.search(r'#export_name\("(\w+)"\)|=\s*"(\w+)"', block)
            if not m:
                sys.exit(f'unknown ABI declaration in {path}: {block}')
            yield path, block, m


archive = Counter(symbols(out / 'ui_native.a', 'T'))
expected = Counter([
    'moonbit_init',
    'basis_ui_install',
    'basis_ui_register_wake',
    'basis_ui_unregister_wake',
])
expected.update(m[1] or m[2] for _, _, m in declarations())
actual = Counter({
    name: count
    for name, count in archive.items()
    if name.startswith('basis_ui_') or name == 'moonbit_init'
})

if actual != expected or set(actual.values()) != {1}:
    sys.exit(
        f'ui_native.a symbol mismatch: missing={expected - actual}, extra={actual - expected}, '
        f'counts={dict(actual)}'
    )
if actual['moonbit_init'] != 1:
    sys.exit(f'expected exactly 1 moonbit_init, got {actual["moonbit_init"]}')

generated = out / 'generated.o'
exports = set(symbols(generated, 'T'))
callbacks = {name for name in symbols(generated, 'U') if name.startswith('basis_ui_')}
called = set(symbols(out / 'basis_ui_host.o', 'U') + symbols(out / 'basis_ui_roundtrip.o', 'U'))

if 'moonbit_init' not in exports:
    sys.exit('generated.o missing moonbit_init')
required_exports = {
    'moonbit_init',
    'basis_ui_select_root',
    'basis_ui_mount',
    'basis_ui_enqueue_event',
    'basis_ui_canvas_pointer',
    'basis_ui_flush',
    'basis_ui_reconnect',
    'basis_ui_reconnect_ext',
    'basis_ui_dispose',
    'basis_ui_stat',
}
if required_exports - exports:
    sys.exit(f'generated.o missing required exports: {sorted(required_exports - exports)}')
if exports - called:
    sys.exit(f'uncalled generated exports: {sorted(exports - called)}')
required_wake_calls = {
    'basis_ui_register_wake',
    'basis_ui_unregister_wake',
    'basis_ui_request_frame',
}
if required_wake_calls - called:
    sys.exit(f'uncalled wake C-ABI symbols: {sorted(required_wake_calls - called)}')

seen = set()
for path, block, m in declarations():
    sig = re.search(r'\bfn\s+\w+\(([^)]*)\)\s*->\s*(\w+)', block, re.S)
    if not sig or sig[2] not in ('Unit', 'Int32', 'Double'):
        sys.exit(f'unexpected ABI return type in {path}: {block}')
    symbol = m[1] or m[2]
    if symbol in seen or symbol not in (exports if m[1] else callbacks):
        sys.exit(f'unexpected ABI declaration {symbol}')
    seen.add(symbol)
    header_part = block.split('fn ')[0]
    borrowed = [
        name.strip()
        for group in re.findall(r'^#borrow\(([^)]+)\)$', header_part, re.M)
        for name in group.split(',')
    ]
    for field in sig[1].split(','):
        field = field.strip()
        if not field:
            continue
        param, ty = (x.strip() for x in field.split(':'))
        if ty in ('Int32', 'Double'):
            continue
        if ty not in ('String', 'Bytes') or borrowed.count(param) != 1:
            sys.exit(f'missing or duplicate #borrow for {symbol} ({field})')
        print(f'UI ABI {symbol} borrows {param}: {ty}')

if seen | {'moonbit_init'} != exports | callbacks:
    sys.exit(f'generated ABI and source boundaries disagree: {seen} vs {exports | callbacks}')

print(
    f'ui_native ABI passed: moonbit_init=1 exports={len(exports)} callbacks={len(callbacks)} '
    f'failed=0 unknown=0'
)
