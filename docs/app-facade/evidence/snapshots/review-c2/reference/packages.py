"""Q-09 K2. Compare Moon's real compile graph, supported targets and shipped interfaces."""
from pathlib import Path
import json
import re
import shlex
import subprocess
import sys


def run(*args):
    return subprocess.run(args, text=True, capture_output=True, check=True).stdout


def require(ok, why):
    if not ok:
        sys.exit(f'Package mismatch: {why}')


def field(name):
    value, = re.findall(rf'^{name}\s*=\s*"([^"]+)"', Path('moon.mod').read_text(), re.M)
    return value


module = field('name')
src = Path(field('source'))
tracked = set(map(Path, run('git', 'ls-files', '-z', '--', str(src)).strip('\0').split('\0')))
dirs = {p.parent for p in src.rglob('moon.pkg')}
packages = {(module + '/' + p.relative_to(src).as_posix()).removesuffix('/.'): p for p in dirs}
interfaces = {d / 'pkg.generated.mbti' for d in dirs}
require(packages and src in dirs, 'empty source tree')
require({d / 'moon.pkg' for d in dirs} == {p for p in tracked if p.name == 'moon.pkg'}, 'manifests')
require(interfaces == {p for p in tracked if p.suffix == '.mbti'} == set(src.rglob('*.mbti')), 'interfaces')
require(field('version') == '0.1.0', 'unexpected module version')
run('git', 'diff', '--exit-code', 'HEAD', '--', '*.mbti')

native = set()
for name, folder in sorted(packages.items()):
    api = (folder / 'pkg.generated.mbti').read_text()
    require(re.findall(r'^package "([^"]+)"', api, re.M) == [name], f'interface {name}')
    manifest = (folder / 'moon.pkg').read_text()
    path = folder.relative_to(src).parts
    if path and (path[0] == 'ffi' or path[0].endswith('_native')):
        native.add(name)
        require(re.findall(r'supported_targets\s*=\s*"(.*?)"', manifest) == ['native'], f'target {name}')
        require(re.findall(r'pkgtype\(kind:\s*"(.*?)"\)', manifest) == ['foreign_library'], f'entry {name}')
    else:
        require(not re.search('foreign_library|native-stub|supported_targets', manifest), f'portable {name}')
        require(not re.search('editor_fixture|button_native|foreign_library', api), f'public boundary {name}')
    print('interface', name, len(re.findall(r'^pub', api, re.M)), 'public declarations')
require(len(native) == 1, f'final export packages {native}')
require('pub fn version() -> String' in (src / 'pkg.generated.mbti').read_text(), 'root version')

cells = 0
for target in ('native', 'js', 'wasm-gc'):
    args = ['moon', 'check', '--deny-warn', '--target', target]
    supported = set()
    for name, folder in sorted(packages.items()):
        result = subprocess.run([*args, './' + str(folder)], capture_output=True, text=True)
        if name in native and target != 'native':
            reason = f"Package '{name}' does not support target backend '{target}'. Supported backends: [native]"
            require(result.returncode != 0 and reason in result.stderr, result.stderr or reason)
            print('rejected', name, target, 'exit', result.returncode)
        else:
            require(result.returncode == 0, f'{name} {target}: {result.stderr}')
            supported.add(name)
        cells += 1
    meta = Path('_build', target, 'debug/check')
    discovered = [p['rel'] for p in json.loads((meta / 'all_pkgs.json').read_text())['packages']
                  if p['root'] == module]
    require(sorted(discovered) == sorted('' if d == src else str(d.relative_to(src)) for d in dirs),
            f'{target} Moon discovery {discovered}')
    plan = run(*args, '--dry-run', *('./' + str(packages[n]) for n in sorted(supported)))
    seen = set()
    for line in plan.splitlines():
        words = shlex.split(line)
        if '-pkg' not in words:
            continue
        name = words[words.index('-pkg') + 1]
        base = name.removesuffix('_blackbox_test')
        if base not in packages:
            require(not name.startswith(module + '/'), f'unknown package {name}')
            continue
        require(base in supported and words[words.index('-target') + 1] == target, name)
        refs = [Path(words[i + 1].split(':')[0]) for i, arg in enumerate(words) if arg == '-i']
        deps = {str(item.parent.relative_to(meta)) for item in refs if item.is_relative_to(meta / module)}
        require(deps <= supported and (base in native or not deps & native), f'{name} imports {deps}')
        require(('-pkg-type' in words and words[words.index('-pkg-type') + 1] == 'foreign_library')
                == (base in native), f'{name} export mode')
        if base == name and name not in seen:
            print('compiled', name, target, 'local imports', sorted(deps))
            seen.add(name)
    require(seen == supported, f'unknown or missing compile actions {seen ^ supported}')
run('git', 'diff', '--exit-code', 'HEAD', '--', '*.mbti')
print(f'Package targets passed={cells} failed=0 unknown=0')
