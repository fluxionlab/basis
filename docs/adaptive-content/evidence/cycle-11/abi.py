"""Change each compiled Basis ABI type independently, then check the original."""
from pathlib import Path
import re
import subprocess
import tempfile

directory = Path('_build/hosts/article')
symbols = subprocess.check_output(['nm', '-g', directory/'generated.o'], text=True)
names = re.findall(r'\b[TU] _?(basis_\w+)$', symbols, re.M)
assert len(names) == len(set(names)) == 14 and 'basis_editor_fixture' not in names
original = Path('src/button_native/abi.h').read_text()
with tempfile.TemporaryDirectory(dir='_build') as tmp:
    include = Path(tmp)/'test.h'
    for name in names + [None]:
        if name:
            pattern = r'^(int32_t|void|double) ' + name + r'\('
            source, count = re.subn(pattern, lambda m: ('int32_t' if m[1]=='double' else 'double')
                                      + ' ' + name + '(', original, flags=re.M)
            assert count == 1
        else:
            source = original
        include.write_text(source)
        command = ['clang', '-std=c11', '-I'+str(Path.home()/'.moon/include'), '-Isrc/button_native',
                   '-Wno-unused-value', '-include', include, '-fsyntax-only', directory/'button_native.c']
        check = subprocess.run(command, capture_output=True, text=True)
        if name:
            assert check.returncode == 1 and "conflicting types for '"+name+"'" in check.stderr, check.stderr
        else:
            assert check.returncode == 0 and not check.stderr, check.stderr
        print(name or 'restored', 'exit', check.returncode)
