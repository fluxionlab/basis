"""Reopen the documented Xcode scheme after --install, with no selection flags."""
from pathlib import Path
from xml.etree import ElementTree as ET
import re
import subprocess
import sys


def require(ok, reason):
    if not ok:
        sys.exit(f'Scheme mismatch: {reason}')


def output(*cmd):
    return subprocess.check_output(cmd, text=True).strip()


def expected_callback(root):
    # The independent C11 application runs against the same business root.
    shared = Path('platforms/shared')
    caller = shared / f'{root}_roundtrip.c'
    if not caller.is_file():
        caller = shared / 'roundtrip.c'
    field, = set(re.findall(r'\.(apply\w*)\s*=', caller.read_text()))
    name = '_' + re.sub(r'_(\w)', lambda m: m[1].upper(), field)
    return caller, name


def callback(root, binary):
    caller, name = expected_callback(root)
    symbols = output('nm', '-j', binary).splitlines()
    found = [s for s in symbols if re.fullmatch(r'_apply(?:Canvas|Editors)?', s)]
    require(found == [name], f'{root} expected {caller.name} {name}, got {found}')
    require(symbols.count('_moonbit_init') == 1 and '_basis_editor_fixture' not in symbols, root)
    # Article and the two editor roots share applyEditors, but only the
    # image-loading branch owns the request tag.
    image = any(s.endswith('CounterController._requestedTag') for s in symbols)
    require(image == (root == 'article'), f'{root} image branch={image}')
    if image:
        def dimensions(path):
            return output('sips', '-g', 'pixelHeight', '-g', 'pixelWidth', path).splitlines()[1:]
        expected = dimensions('platforms/shared/assets/Article.png')
        require(len(expected) == 2 and dimensions(binary.parent / 'Article.png') == expected,
                f'{root} resource')
    return f'{name} image={image}'


def rebuild(root, device):
    project = Path('platforms/ios/Basis.xcodeproj')
    scheme, = project.glob('xcshareddata/xcschemes/*.xcscheme')
    action = ET.parse(scheme).find('LaunchAction')
    executable = action.find('.//BuildableReference').get('BlueprintName')
    configuration = action.get('buildConfiguration')
    path = Path('_build/reopen').resolve()
    for sdk, target, options in [
        ('iphoneos', 'generic/platform=iOS', ['CODE_SIGNING_ALLOWED=NO']),
        ('iphonesimulator', f'platform=iOS Simulator,id={device}', ['ONLY_ACTIVE_ARCH=YES'])
    ]:
        product = Path('Build/Products') / f'{configuration}-{sdk}' / f'{executable}.app'
        installed = callback(root, Path('_build/hosts/DerivedData') / product / executable)
        subprocess.run(['xcodebuild', '-quiet', '-project', project, '-scheme', scheme.stem,
                        '-configuration', configuration, '-derivedDataPath', path,
                        '-destination', target, *options, 'build'], check=True)
        app = path / product
        actual = callback(root, app / executable)
        require(installed == actual, f'{root} {installed} vs {actual}')
        print('Scheme', scheme.stem, root, sdk, actual, flush=True)
    app_id = output('plutil', '-extract', 'CFBundleIdentifier', 'raw', app / 'Info.plist')
    subprocess.run(['xcrun', 'simctl', 'install', device, app], check=True)
    pid = output('xcrun', 'simctl', 'launch', '--terminate-running-process', device, app_id)
    require(re.fullmatch(re.escape(app_id) + r': \d+', pid), pid)
    print('Scheme launch', root, pid)


if __name__ == '__main__':
    rebuild(*sys.argv[1:])
