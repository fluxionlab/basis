"""Enumerate compiler-resolved geometry uses, including per-projection call sites."""
import json
from pathlib import Path
import subprocess

for unit, names in {
    'editor_window': ['mut offset : Double', 'mut pending_scroll : Bool', 'mut viewport : Double',
                      'picture_height : Double', 'fn EditorList::fully_visible(', 'fn EditorList::slide(',
                      'fn EditorWindow::select(', 'fn EditorWindow::index_items('],
    'picture': ['mut changed : Bool', 'fn Picture::extra('],
    'editor': ['fn EditorList::consume(', 'fn EditorList::project('],
    'app': ['fn App::editor_viewport('],
}.items():
    file = Path('src/app') / (unit + '.mbt')
    lines = file.read_text().splitlines()
    for declaration in names:
        n, = [i for i, line in enumerate(lines, 1) if declaration in line]
        name = declaration.split('::')[-1].rstrip('(') if '::' in declaration else declaration.split(' : ')[0].split()[-1]
        column = lines[n-1].index(name) + 1
        location = f'{file}:{n}:{column}'
        refs = json.loads(subprocess.check_output(['moon','ide','find-references','--loc',location,'--json']))
        assert refs
        print(declaration, location)
        for ref in refs:
            if ref['is_test']:
                continue
            path = Path(ref['path']).resolve().relative_to(Path.cwd())
            row = int(ref['range'].partition(':')[0])
            print(' ', path, row, path.read_text().splitlines()[row-1].strip())
