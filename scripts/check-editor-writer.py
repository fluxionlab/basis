"""Check editor atom and window edge ownership through compiler-resolved references."""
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


def definitions(path, *names):
    source = Path(path).resolve()
    lines = source.read_text().splitlines()
    blocks = {}
    for query in ide('peek-def', *names, '--loc', str(source)):
        definition, = query['result']
        if Path(definition['path']) != source:
            fail(definition)
        first = line(definition)
        last = next(i for i in range(first, len(lines)) if lines[i] == '}')
        blocks[query['query']] = range(first, last+2)
    return source, lines, blocks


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
source, lines, blocks = definitions('src/app/editor.mbt', 'EditorRow', 'EditorList::mount_row',
                                    'EditorRow::resolve', 'EditorList::consume')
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

# Raw cumulative distances feed the layout gaps and clamp. The only projection
# to a visible interval uses the same snapped boundary for both comparisons.
select = 'EditorWindow::select'
edge = 'EditorWindow::edge'
gaps = 'EditorWindow::children'
source, lines, blocks = definitions('src/app/editor_window.mbt', 'IndexedEditor',
                                    'EditorWindow::index_items', edge, select, gaps)
bottom = location('IndexedEditor', r'  (bottom) : Double')
distance = location(edge, r'fn EditorWindow::(edge)\(.*')
boundary = location(select, r'  fn (boundary)\(.*')
update = 'EditorWindow::index_items'
expected_edges = [
    (bottom, [('EditorWindow::index_items', 'index.push(IndexedEditor::{ supply, width, height, bottom, })'),
              (edge, 'self.index[i - 1].bottom')]),
    (distance, [(update, 'let mut bottom = self.edge(start)'),
                (update, 'if i >= end && bottom == self.edge(i) {'),
                (update, 'editor_pixels(self.edge(self.first), scale)'),
                (update, 'let top = editor_pixels(self.edge(j), scale)'),
                (update, 'let last = editor_pixels(self.edge(j + 1), scale) - 1'),
                (select, 'let extent = editor_pixels(self.edge(n), scale) / scale'),
                (select, 'editor_pixels(self.edge(i), scale)'),
                (gaps, 'if self.start > 0 && !gap(self.edge(self.start)) {'),
                (gaps, '!gap(self.edge(self.index.length()) - self.edge(self.limit)) {'),
                (gaps, '!gap(self.edge(self.index.length()) - self.edge(self.limit)) {')]),
    (boundary, [(select, 'if boundary(mid + 1) <= top {'),
                (select, 'while end < n && boundary(end) < bottom {')]),
]
for symbol, allowed in expected_edges:
    actual = uses(symbol)
    if sorted(actual, key=str) != sorted(allowed, key=str):
        sys.exit(f'Unknown window edge use: {symbol} {actual}')
print('Window edge readers checked, both viewport comparisons use the shared boundary')
