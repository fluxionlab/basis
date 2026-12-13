"""Q-09 K2. Enumerate all caller-facing documents, test entries and build selections.

Run from a checkout root. Structural checks are independent of the CI log.
Use --inventory to print every prose/table and inline entry for semantic review.
"""
from ast import literal_eval
from collections import Counter, defaultdict
from pathlib import Path
import json
import os
import re
import shlex
import subprocess
import sys
from urllib.parse import unquote, urlsplit
from xml.etree import ElementTree as ET
from markdown_tree import parse
from android_paths import SourceSets


def require(ok, reason):
    if not ok:
        sys.exit(f'Guide mismatch: {reason}')


def one(pattern, text):
    result, = re.findall(pattern, text, re.M)
    return result


def read(file):
    return Path(file).read_text()


def script(name):
    return read('scripts/' + name + '.sh')


def sample_case(name, variable):
    names = one(r'^case "\$' + variable + r'" in ([\w|]+)\)', script(name)).split('|')
    require(len(set(names)) == len(names), f'duplicate sample {name}')
    return set(names)


def slugs(file):
    for heading in parse(file).iter('heading'):
        title = ''.join(heading.itertext()).strip().lower()
        yield re.sub(r'[^\w -]', '', title).replace(' ', '-')


def link(file, dest):
    parts = urlsplit(dest)
    if parts.scheme == 'https':
        require(dest in reviewed, f'unreviewed URL {dest}')
        external.add(dest)
        return 'https'
    require(not (parts.scheme or parts.netloc or parts.query or parts.path.startswith('/')),
            f'unsupported link {file} {dest}')
    path = Path(os.path.normpath(file.parent / unquote(parts.path))) if parts.path else file
    require(path in tracked and path.is_file(), f'dead link {file} {dest}')
    if parts.fragment:
        require(list(slugs(path)).count(unquote(parts.fragment)) == 1, f'anchor {file} {dest}')
        return 'heading'
    return 'local'


def section(path, fragment):
    tree = parse(path)
    selected = None
    headings = iter(slugs(path))
    for node in tree:
        if node.tag == 'heading':
            level = int(node.get('level'))
            if selected and level <= selected:
                break
            if next(headings) == fragment:
                selected = level
        if selected:
            yield node


def linked_operations(source, target):
    parts = urlsplit(target)
    if parts.scheme or not parts.fragment:
        return
    path = (Path(os.path.normpath(source.parent / unquote(parts.path)))
            if parts.path else source)
    fragment = unquote(parts.fragment)
    for item in section(path, fragment):
        for node in item.iter():
            text = node.text or ''
            if node.tag == 'code' and text.endswith('.xcodeproj'):
                print('  signing route', source, sorted(routes[source]), 'via', target, text)
                require(Path(text).is_dir(), f'unknown signing target {text}')
            # Live guides are visited in full. Anchored steps in archived
            # notes inherit the caller's root and their own prerequisites.
            if (path not in docs and node.tag == 'code_block' and node.get('info') == 'bash'):
                pos = node.get('sourcepos').split(':')[0]
                print('  linked commands', source, 'via', path, pos)
                commands(path, pos, text, True, source)


def commands(file, position, text, block, caller=None):
    if block:
        subprocess.run(['bash', '-n'], input=text, text=True, check=True)
    chosen = prepare = None
    replay = False
    android_build = installed = False
    caller = caller or file
    for line in text.replace('\\\n', '').splitlines():
        line = line.strip()
        if not line or line.startswith('#'):
            continue
        words = shlex.split(line)
        if words[0].startswith('BASIS_'):
            require(words[0] in ('BASIS_IOS=required', 'BASIS_ANDROID=required'), line)
            words.pop(0)
        exe = words[0]
        if exe in ('python3', 'bash'):
            entry = Path(words[1])
            require(entry in tracked and entry.is_file(), f'missing script {file} {line}')
            if entry.name == 'prepare-journeys.sh':
                require(android_build and words == ['bash', 'scripts/prepare-journeys.sh'] and not prepare, line)
                prepare = words
            elif entry.name in ('build-android.sh', 'build-button-root.sh', 'test-ios.sh'):
                if entry.name == 'test-ios.sh':
                    if words[2] == '--install':
                        require(len(words) == 4 and words[3] in samples, line)
                        require(words[3] in routes[file], f'misrouted iOS guide {file} {line}')
                        ios.add(words[3])
                        ordinary.add((caller, words[3], 'ios'))
                    else:
                        require(replay and chosen == 'editor' and words[2:] == [
                            '$PWD/_build/hosts/editor/button_native.c', '3', '|', 'tee',
                            '_build/hosts/editor/ios.txt'], line)
                else:
                    chosen = words[2]
                    android_build = entry.name == 'build-android.sh'
                    installed = False
                    replay = words[3:] == ['replay']
                    require(chosen in samples and (len(words) == 3 or words[2:] == ['editor', 'replay']), line)
                    if entry.name == 'build-android.sh':
                        require(len(words) == 3, line)
                        prepare = None
                        require(chosen in routes[caller], f'misrouted Android guide {file} {line}')
            elif exe == 'python3':
                require(entry.name in runner and words[2] in ('ios', '--ios', 'android', 'c11', 'moon', 'check'),
                        f'unknown replay {line}')
                require(words[-1].startswith('_build/'), line)
            elif entry.name == 'ci.sh':
                require(words[2:] in ([], ['>', '_build/navigation-ci.log', '2>&1']), line)
            else:
                require(len(words) == 2 and entry.name in ('ensure-deps.sh', 'update-mbti.sh',
                        'check-android-owners.sh', 'check-editor-java.sh', 'test-native-host-gate.sh'), line)
        elif exe == 'moon':
            if words[1] == 'test':
                require(words[2:4] == ['--target', '$target'] and words[5] == '-v' and Path(words[4]).exists(), line)
            else:
                require(line in ('moon version --all', 'moon info', 'moon build --target native',
                                'moon build --target native --release'), line)
        elif exe in ('adb', '$adb', '$ANDROID_HOME/platform-tools/adb'):
            require(android_build and not prepare, f'no ordinary build {line}')
            if words[1] == 'install':
                installed = True
                require(words[2:] == ['-r', f'_build/hosts/{chosen}/android/outputs/apk/debug/app-debug.apk'], line)
            else:
                require(installed and words[1:] == ['shell', 'am', 'start', '-n', application + '/' + activity], line)
                android.add(chosen)
                ordinary.add((caller, chosen, 'android'))
        elif exe == 'sdkmanager':
            require(line in workflow, line)
        elif exe == 'gradle':
            require(android_build and '-Psample=' + str(chosen) in words and words[-1] == ':app:connectedDebugAndroidTest', line)
            case = one(r'-Pandroid.testInstrumentationRunnerArguments.class=([\w.#]+)', line)
            require(words == ['gradle', '-p', 'platforms/android', '--project-cache-dir',
                    '$PWD/_build/hosts/project-cache', '--no-daemon', '--no-build-cache',
                    '--rerun-tasks', '-Psample=' + chosen,
                    '-Pandroid.testInstrumentationRunnerArguments.class=' + case,
                    ':app:connectedDebugAndroidTest'], f'unsupported Gradle path {line}')
            selected = source_sets.check_filter(chosen, case)
            print('  standalone', file, position, chosen, prepare, selected)
            standalone.append((f'{file}:{position}', chosen, prepare, case))
        elif exe.startswith('_build/hosts/'):
            require(exe.removeprefix('_build/hosts/').split('/')[0] in samples and exe.endswith('/roundtrip'), line)
        elif exe not in ('for', 'done', 'export', 'git', 'mkdir', 'cd', 'if', 'fi', 'set') and not (
                exe.startswith('checkout=$(mktemp') or exe == 'adb=$ANDROID_HOME/platform-tools/adb'):
            sys.exit(f'Unknown command {file}:{position} {line}')
        print(f'  command {file}:{position} {line}')


tracked = set(map(Path, subprocess.check_output(['git', 'ls-files', '-z'], text=True).rstrip('\0').split('\0')))
readme = Path(one(r'^readme = "([^"]+)"', read('moon.mod')))
aliases = {p for p in tracked if p.name.startswith('README') and p.is_symlink() and p.samefile(readme)}
require({Path('README.md'), Path('src/README.mbt.md')} <= aliases, f'README aliases {aliases}')
docs = {p for p in tracked if p.match('docs/*/run.md') and len(p.parts) == 3 or
        p.match('docs/*.md') and len(p.parts) == 2 or p.name.startswith('README') and len(p.parts) == 1} - aliases
require(docs == {readme, *Path('docs').glob('*.md'), *Path('docs').glob('*/run.md')}, 'untracked/missing guides')
require({p for p in docs if p.name == 'run.md'} <= {
    Path(item.get('destination')) for item in parse(readme).iter('link')}, 'unlinked usage guide')
reviewed = {line.split('\t')[0] for line in (
    Path(__file__).resolve().parents[1] / 'evidence/cycle-1/external.tsv').read_text().splitlines()}
external, ios, android = set(), set(), set()
runner = script('test-native-hosts')
workflow = read('.github/workflows/ci.yml')
gradle = read('platforms/android/app/build.gradle')
application = one(r"applicationId '([^']+)'", gradle)
activity, = [node.get('{http://schemas.android.com/apk/res/android}name') for node in
             ET.parse('platforms/android/app/src/main/AndroidManifest.xml').iter('activity')]
device_methods = defaultdict(set)
standalone, ordinary = [], set()
for path in sorted(Path('platforms/android/app/src').rglob('*.java')):
    text = path.read_text()
    methods = re.findall(r'@Test\s+public void (\w+)\(\)', text)
    require(len(methods) == text.count('@Test'), f'unknown Android method {path}')
    if methods:
        package = one(r'package ([\w.]+);', text)
        device_methods[path.parts[4]].update(package + '.' + path.stem + '#' + method for method in methods)
        print('Android source', path.parts[4], path.stem, len(methods), *methods)

samples = sample_case('build-button-root', 'root')
host_names = one(r'^for name in (.+); do$', runner).split()
app_roots = set(re.findall(r'^pub fn (\w+)\(@\w+\.Runtime\) -> Column$', read('src/app/pkg.generated.mbti'), re.M))
ios_names = {name for names in re.findall(r'^        ([\w|]+)\) root=', script('test-ios'), re.M)
             for name in names.split('|')}
require(samples and len(host_names) == len(samples) and
        samples == set(host_names) == sample_case('build-android', 'sample') == ios_names ==
        set(literal_eval(one(r'if \(!\(sample in (\[.*\])\)\)', gradle))), 'ordinary root coverage')
require(samples <= app_roots, f'unknown roots {samples - app_roots}')
require(one(r'@app\.mount\(@app\.(\w+),', read('src/button_native/entry.mbt')) in samples, 'default mount')
source_sets = SourceSets(gradle, samples, device_methods)
routes = {}
for row in parse(readme).iter('table_row'):
    selector, links = row
    choices = {name.strip() for name in ''.join(selector.itertext()).split(',')}
    for ref in links.iter('link'):
        path = Path(ref.get('destination'))
        require(path in docs and choices <= samples and path not in routes, f'unknown root route {path}')
        routes[path] = choices
require(set().union(*routes.values()) == samples, f'README sample list {routes}')
print('Ordinary roots', *host_names, 'other business functions', *sorted(app_roots - samples))
print('README aliases', *sorted(aliases))
versions = {
    'Android Gradle Plugin': one(r"id 'com.android.application' version '(.+)'", gradle),
    'Gradle': one(r"gradle-version: '(.+)'", workflow),
    'JDK': one(r"java-version: '(\d+).*'", workflow),
    'SDK': one(r'compileSdk (\d+)', gradle), 'Build Tools': one(r"buildToolsVersion '(.+)'", gradle),
    'NDK': one(r"ndkVersion '(.+)'", gradle), 'CMake': one(r"version '(3\..+)'", gradle),
    'moonc': one(r"MOONBIT_INSTALL_VERSION: '(.+)'", workflow), 'Node': one(r"node-version: '(.+)'", workflow)
}
for key in ('NDK', 'CMake', 'Build Tools'):
    require(versions[key] in workflow and versions[key] in script('build-android'), key)
print('Versions', versions)
all_nodes, links, blocks = Counter(), Counter(), Counter()
known = set('document heading paragraph list item strong emph table table_header table_row table_cell '
            'code text code_block link image softbreak linebreak'.split())
for path in sorted(docs):
    text = path.read_text()
    require('/Users/' not in text and '/home/' not in text, f'private path {path}')
    for key, value in re.findall(r'(' + '|'.join(versions) + r') (\d+(?:\.\d+)*(?:[-+][.\w]+)*)', text):
        if key == 'SDK' and value == '27.2' and path.name == 'mobile-architecture-overview.md':
            continue  # Identified historical SDK, separate from Android compileSdk.
        require(versions[key] == value, f'{path} {key} {value} vs {versions[key]}')
    tree = parse(path)
    counts = Counter(x.tag for x in tree.iter())
    require(counts['heading'] and not (counts.keys() - known), f'unknown nodes {path} {counts.keys()-known}')
    all_nodes.update(counts)
    print(path, ' '.join(f'{tag}={count}' for tag, count in sorted(counts.items())))
    # Compare declared device filters with the test reference in their own
    # instruction section, independent of matching names in other suites.
    tests = []
    for node in tree.iter():
        tag, body = node.tag, node.text or ''
        line = node.get('sourcepos', '?').split(':')[0]
        if tag in ('link', 'image'):
            dest = node.get('destination')
            links[link(path, dest)] += 1
            linked_operations(path, dest)
            source = Path(urlsplit(dest).path)
            if source.suffix == '.java' and source.stem.endswith('Test'):
                label = ''.join(node.itertext()).strip()
                if label.startswith(source.stem):
                    tests.append(label.replace('.', '#'))
            print(f'  {tag} {line} {dest}')
        if tag == 'heading':
            tests = []
        if tag == 'code_block':
            language = node.get('info')
            blocks[language] += 1
            if language == 'bash':
                before = len(standalone)
                commands(path, line, body, True)
                for _, _, _, case in standalone[before:]:
                    require([case.rsplit('.', 1)[-1]] == tests, f'test reference {path}:{line} {tests} vs {case}')
            elif language == 'json':
                json.loads(body)
            elif language == 'xml':
                ET.fromstring('<root xmlns:android="http://schemas.android.com/apk/res/android">' + body + '</root>')
            else:
                require(language in ('java', 'objc', 'mbt check'), f'{path}:{line} {language}')
            print(f'  block {line} {language}')
        if tag == 'code' and re.match(r'^(bash |python3 |BASIS_\w+=\S+ bash |moon |git |xcrun |gradle |adb )', body):
            commands(path, line, body, False)
        if '--inventory' in sys.argv and tag in ('paragraph', 'heading', 'table_cell', 'code'):
            print(' ', line, tag, ''.join(node.itertext()).strip())
require(standalone, 'missing standalone device commands')
ios_paths = {(path, root) for path, root, os_name in ordinary if os_name == 'ios'}
android_paths = {(path, root) for path, root, os_name in ordinary if os_name == 'android'}
require(ios_paths == android_paths, f'unpaired ordinary routes {ios_paths ^ android_paths}')
print('Ordinary install routes', len(ordinary), sorted(ordinary))
if '--compile' in sys.argv:
    failures = []
    for location, root, prepare, case in standalone:
        try:
            source_sets.compile(root, prepare, case)
        except (subprocess.CalledProcessError, ValueError) as error:
            failures.append(location)
            reason = f'{Path(error.cmd[0]).name} exit={error.returncode}' if isinstance(
                error, subprocess.CalledProcessError) else str(error)
            print('Standalone failed', location, case, reason)
    require(not failures, f'standalone compilation failed {failures}')
    generation = one(r'^if \[\[ "\$mode" == test \]\]; then\n    (bash scripts/\S+)\nfi$', script('build-android'))
    require(generation in runner.splitlines() and shlex.split(generation) == ['bash', 'scripts/prepare-journeys.sh'],
            f'unmatched native and Android preparation {generation}')
    for suite in sorted(set(source_sets.suite.values())):
        # Compile all device suites, once per distinct source set.
        root = next(name for name in host_names if source_sets.suite[name] == suite)
        source_sets.compile(root, shlex.split(generation))
for location, root, prepare, case in standalone:
    require(prepare, f'missing test inputs before {location} {case}')
print(f'Standalone device paths={len(standalone)}')
require(external == reviewed, f'URL set {external ^ reviewed}')
require(samples == ios == android, f'install coverage {samples}, {ios}, {android}')
print('Link targets', links, 'code blocks', blocks)
print('All nodes', all_nodes)
print(f'Guide structure passed={len(docs)} failed=0 unknown=0')
