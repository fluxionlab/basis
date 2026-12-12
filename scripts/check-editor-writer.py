"""Check the ownership of the editor atom through compiler-resolved references."""
import json
from pathlib import Path
import re
import subprocess
import sys


def fail(why):
    sys.exit(f'Unknown editor writer or atom escape: {why}')


def ide(*args):
    return json.loads(subprocess.check_output(['moon', 'ide', *args, '--json']))


def line(ref):
    return int(ref['range'].split(':')[0])


source = Path('src/app/editor.mbt').resolve()
lines = source.read_text().splitlines()
blocks = {}
for query in ide('peek-def', 'EditorRow', 'EditorList::mount_row', 'EditorRow::resolve',
                 'EditorList::consume', '--loc', str(source)):
    definition, = query['result']
    if Path(definition['path']) != source:
        fail(definition)
    first = line(definition)
    last = next(i for i in range(first, len(lines)) if lines[i] == '}')
    blocks[query['query']] = range(first, last+2)


def location(block, pattern):
    matches = [(i, m.start(1)+1) for i in blocks[block] if (m := re.fullmatch(pattern, lines[i-1]))]
    if len(matches) != 1:
        fail((block, pattern, matches))
    return f'{source}:{matches[0][0]}:{matches[0][1]}'


def uses(symbol):
    refs = ide('find-references', '--loc', symbol)
    if not refs:
        fail(symbol)
    results = []
    for ref in refs:
        if ref['is_test']:
            continue
        i = line(ref)
        path = Path(ref['path'])
        block = next((name for name, span in blocks.items() if path == source and i in span), None)
        results.append((block, path.read_text().splitlines()[i-1].strip()))
    return results


# The compiler supplies all uses, including aliases, other files and local
# bindings. Only the known read, handoff and final write may hold the atom.
mount = 'EditorList::mount_row'
field = location('EditorRow', r'  (value) : @delta\.Atom\[Editing\]')
inner = location(mount, r'    let (value) = @delta\.atom\(rt, edit\)')
outer = location(mount, r'  let (value) = owner\.with_scope\(\(\) => \{')
resolver = location('EditorRow::resolve', r'fn EditorRow::(resolve)\(')
expected = [
    (resolver, [('EditorList::consume', 'row.resolve(snapshots.get(row.tag), app.base > 0)')]),
    (inner, [(mount, 'bound.val = value.get()'), (mount, 'value')]),
    (outer, [(mount, 'value,')]),
    (field, [(mount, 'value,'), ('EditorRow::resolve', 'let current = self.value.peek()'),
             ('EditorRow::resolve', 'self.value.set(next)')]),
]
for symbol, allowed in expected:
    actual = uses(symbol)
    if sorted(actual, key=str) != sorted(allowed, key=str):
        fail((symbol, actual))
print('Editor atom writes=1 unclassified=0 EditorRow::resolve')
