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
    queries = ide('peek-def', *names, '--loc', str(source))
    if len(names) == 1:
        queries = [{'query': names[0], 'result': queries}]
    for query in queries:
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


def uses(symbol, *others):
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
        for other in others:
            if path == other[0]:
                block = next((name for name, span in other[2].items() if i in span), None)
        results.append((block, path.read_text().splitlines()[i-1].strip()))
    return results


# The compiler supplies all uses, including aliases, other files and local
# bindings. Only the known read, handoff and final write may hold the atom.
window = definitions('src/app/editor_window.mbt', 'EditorList::slide', 'IndexedEditor',
                     'EditorWindow::index_items', 'EditorWindow::edge', 'EditorWindow::select',
                     'EditorWindow::children', 'EditorWindow', 'EditorWindow::new',
                     'EditorWindow::span_width', 'EditorWindow::style', 'EditorWindow::departing_focus',
                     'EditorList::fully_visible')
source, lines, blocks = definitions('src/app/editor.mbt', 'EditorRow', 'EditorList', 'EditorList::mount_row',
                                    'EditorRow::resolve', 'EditorList::consume', 'EditorList::flush',
                                    'EditorList::enqueue')
editor = source, lines, blocks
mount = 'EditorList::mount_row'
field = location('EditorRow', r'  (value) : @delta\.Atom\[Editing\]')
inner = location(mount, r'    let (value) = @delta\.atom\(rt, edit\)')
outer = location(mount, r'  let (value) = owner\.with_scope\(\(\) => \{')
resolver = location('EditorRow::resolve', r'fn EditorRow::(resolve)\(')
expected = [
    (resolver, [('EditorList::consume', 'ignore(row.resolve(snapshots.get(row.tag), app.base > 0))'),
                ('EditorList::slide', 'let edit = row.resolve(snapshots.get(row.tag), app.base > 0)')]),
    (inner, [(mount, 'bound.val = value.get()'), (mount, 'value')]),
    (outer, [(mount, 'value,')]),
    (field, [(mount, 'value,'), ('EditorRow::resolve', 'let current = self.value.peek()'),
             ('EditorRow::resolve', 'self.value.set(next)')]),
]
for symbol, allowed in expected:
    actual = uses(symbol, window)
    if sorted(actual, key=str) != sorted(allowed, key=str):
        fail((symbol, actual))
print('Editor atom writes=1 unclassified=0 EditorRow::resolve')

# The density baseline advances with the same successful publication as
# the editor boxes. Reject a second writer, including a mutation by alias.
scale = location('EditorList', r'  mut (shown_scale) : Double')
actual = uses(scale, definitions('src/app/app.mbt', 'mount'))
allowed = [('mount', 'shown_scale: 0,'),
           ('EditorList::flush', 'let rescale = self.shown_scale != app.scale'),
           ('EditorList::flush', 'self.shown_scale = app.scale')]
if sorted(actual, key=str) != sorted(allowed, key=str):
    sys.exit(f'Unknown editor density use: {actual}')
print('Editor density projection checked against the published frame')

# Raw cumulative distances feed the layout gaps and clamp. The only projection
# to a visible interval uses the same snapped boundary for both comparisons.
select = 'EditorWindow::select'
edge = 'EditorWindow::edge'
gaps = 'EditorWindow::children'
source, lines, blocks = window
bottom = location('IndexedEditor', r'  (bottom) : Double')
distance = location(edge, r'fn EditorWindow::(edge)\(.*')
boundary = location(select, r'  fn (boundary)\(.*')
update = 'EditorWindow::index_items'
store = 'bottom,'
expected_edges = [
    (bottom, [(update, store),
              (edge, 'self.index[i - 1].bottom')]),
    (distance, [(update, 'let mut bottom = self.edge(start)'),
                (update, 'if i >= end && bottom == self.edge(i) {'),
                (update, 'let old_top = self.edge(self.first)'),
                (update, 'self.edge(self.first) != old_top ||'),
                (update, 'let top = editor_pixels(self.edge(j), scale)'),
                (update, 'let last = editor_pixels(self.edge(j + 1), scale) - 1'),
                ('EditorList::slide', 'let top = editor_pixels(window.edge(i) + image, app.scale)'),
                ('EditorList::slide', 'let bottom = editor_pixels(window.edge(i + 1), app.scale)'),
                (select, 'let extent = editor_pixels(self.edge(n), scale) / scale'),
                (select, 'editor_pixels(self.edge(i), scale)'),
                (gaps, 'let height = self.edge(end) - self.edge(start)'),
                (gaps, 'let height = self.edge(end) - self.edge(start)')]),
    (boundary, [(select, 'if boundary(mid + 1) <= top {'),
                (select, 'while end < n && boundary(end) < bottom {')]),
]
for symbol, allowed in expected_edges:
    actual = uses(symbol)
    if sorted(actual, key=str) != sorted(allowed, key=str):
        sys.exit(f'Unknown window edge use: {symbol} {actual}')
print('Window edge readers checked, both viewport comparisons use the shared boundary')

# The size callback and stored source dimensions may feed only the index
# update. Use compiler references for every consumer, including local aliases.
# A raw width must never reach a style or a range maximum, and a raw height
# must never contribute to a cumulative edge.
style = 'EditorWindow::style'
sizes = [
    (location('EditorWindow', r'  (size) : .*'),
     [('EditorWindow::new', 'size: config.0,'), (update, '(self.size)(key)')]),
    (location('IndexedEditor', r'  (supplied) : .*'),
     [(update, 'self.index[j].supplied'), (update, 'supplied,')]),
    (location(update, r'    let (supplied) = .*'),
     [(update, use) for use in ('guard supplied.0 > 0 &&', 'supplied.0.is_finite() &&',
                                'supplied.1 > 0 &&', 'supplied.1.is_finite() else {',
                                'let width = supplied.0.max(pixel)',
                                'let height = supplied.1.max(pixel).max(self.font_height) + picture_height', 'supplied,')]),
    (location('IndexedEditor', r'  (width) : Double'),
     [(update, 'width,'), ('EditorWindow::span_width', 'self.index[i].width'),
      (style, '@layout.px(if self.fill_width { self.width } else { item.width }),')]),
    (location('IndexedEditor', r'  (height) : Double'),
     [(update, 'height,'), (update, 'self.index[self.first].height'),
      (update, 'self.index[self.first].height != old_height'), (style, '@layout.px(item.height - item.picture_height),')]),
]
# Only the indexed picture height may split a composite row. Resolve both
# the original computation and its consumers, including aliases in new files.
slide = 'EditorList::slide'
source, lines, blocks = definitions('src/app/picture.mbt', 'Picture::extra')
extra = location('Picture::extra', r'fn Picture::(extra)\(.*')
source, lines, blocks = window
sizes.extend([
    (extra, [(update, 'let picture_height = self.picture.extra(key, scale)')]),
    (location(update, r'    let (picture_height) = .*'),
     [(update, 'let height = supplied.1.max(pixel).max(self.font_height) + picture_height'),
      (update, 'picture_height,')]),
    (location('IndexedEditor', r'  (picture_height) : Double'),
     [(update, 'picture_height,'), (style, '@layout.px(item.height - item.picture_height),'),
      (gaps, '@layout.px(self.index[i].picture_height),'),
      (slide, 'let image = window.index[i].picture_height')]),
    (location(slide, r'        let (image) = .*'),
     [(slide, 'let top = editor_pixels(window.edge(i) + image, app.scale)')]),
])
for symbol, allowed in sizes:
    actual = uses(symbol)
    if sorted(actual, key=str) != sorted(allowed, key=str):
        sys.exit(f'Unknown editor size use: {symbol} {actual}')
print('Window size callback, supplied dimensions, both effective axes and picture split checked')

# The anchor, focus correction and extent clamp precede one publication.
offset = location('EditorWindow', r'  mut (offset) : Double')
actual = uses(offset, editor)
allowed = [
    ('EditorWindow::new', 'offset: 0,'),
    ('EditorList::consume', 'window.offset = offset'),
    (update, 'let within = editor_pixels(self.offset, previous) -'),
    (update, 'self.offset = match anchor {'),
    ('EditorList::fully_visible', 'editor_pixels(window.offset, scale)'),
    (slide, 'let offset = editor_pixels(window.offset, app.scale)'),
    (slide, 'window.offset = offset.max(bottom - height).min(top) / app.scale'),
    (select, 'self.offset = self.offset.min((extent - height).max(0.0))'),
    (select, 'self.offset = self.offset.min((extent - height).max(0.0))'),
    (select, 'let top = editor_pixels(self.offset, scale)'),
    ('EditorList::flush', '(app.base == 0 || rescale || window.reported != window.offset) {'),
    ('EditorList::flush', 'commands.push(Window(app.sequence, window.offset))'),
]
if sorted(actual, key=str) != sorted(allowed, key=str):
    sys.exit(f'Unknown editor offset use: {actual}')
print('Window offset readers, anchor, focus correction, native drag and clamp checked')

# Unacknowledged departures can be reached only by confirmed control
# callbacks. A second writer, a leaked alias or early release invalidates
# the relation between this host and the sparse projection.
departing = location('EditorWindow', r'  (departing) : .*')
focus = 'EditorWindow::departing_focus'
routes = [
    ('EditorWindow::new', 'departing: {},'),
    ('EditorList::slide', 'window.departing[row.key] = {'),
    (focus, 'for key in self.departing.keys().to_array() {'),
    (focus, 'self.departing.remove(key)'),
    (focus, 'self.departing.remove(key)'),
    (focus, 'let old = self.departing[key]'),
    (focus, 'self.departing[key] = { ..old, shown: Some(edit), }'),
    (mount, 'let previous = window.departing.get(item.key)'),
    (mount, 'window.departing.remove(item.key)'),
    ('EditorList::enqueue', 'window.departing.get(1) is Some(old) &&'),
    ('EditorList::consume', 'window.departing.get(item.key) is Some(old) &&'),
    ('EditorList::flush', 'window.departing.clear()'),
    ('EditorList::flush', 'for key, old in window.departing {'),
    ('EditorList::flush', 'window.departing[key] = { ..old, detached: true, }'),
    ('App::dispose', 'window.departing.clear()'),
]
actual = uses(departing, editor, definitions('src/app/app.mbt', 'App::dispose'))
if sorted(actual, key=str) != sorted(routes, key=str):
    sys.exit(f'Unknown departing editor use: {actual}')
print('Confirmed control routing checked across window projection, acknowledgment and disposal')
