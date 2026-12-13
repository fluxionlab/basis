"""K2: resolve the actual Gradle source sets before applying device-test filters."""
from ast import literal_eval
import os
from pathlib import Path
import re
import shutil
import subprocess
from tempfile import TemporaryDirectory


def require(ok, message):
    if not ok:
        raise ValueError(message)


def selection(expr, sample, editors):
    # Only the literal conditional grammar of this project's build.gradle.
    while '?' in expr:
        head, expr = expr.split(' : ', 1)
        condition, value = head.split(' ? ')
        if condition == 'editor':
            selected = sample in editors
        else:
            match = re.fullmatch(r"sample == '(\w+)'", condition)
            require(match, f'unknown Gradle predicate {condition}')
            selected = sample == match[1]
        if selected:
            return literal_eval(value)
    return literal_eval(expr)


class SourceSets:
    def __init__(self, gradle, samples, device_methods):
        def one(pattern):
            match, = re.findall(pattern, gradle, re.M)
            return match

        require(one(r'^def hosts = rootProject.file\((.+)\)$') == "'../../_build/hosts'", 'hosts')
        self.namespace = one(r"^    namespace '([\w.]+)'$")
        self.generated = one(r'^    sourceSets.androidTest.java.srcDirs = \[file\("src/\$suite/java"\), '
                             r"new File\(hosts, '(\w+)'\)\]$")
        require(gradle.count('sourceSets.androidTest') == 1, 'unexpected source set override')
        editors = literal_eval(one(r'^def editor = sample in (.+)$'))
        self.suite = {s: selection(one(r'^    def suite = (.*)$'), s, editors) for s in samples}
        self.root = {s: int(selection(one(r"^        buildConfigField 'int', 'ROOT', (.*)$"), s, editors))
                     for s in samples}
        self.methods = device_methods
        require(set(self.suite.values()) == set(device_methods) - {'test'}, f'unknown suites {self.suite}')
        for sample in sorted(samples):
            print('Android configuration', sample, self.root[sample], self.suite[sample], self.generated)

    def check_filter(self, sample, case):
        suite = self.suite[sample]
        selected = [name for name in self.methods[suite] if name == case or name.startswith(case + '#')]
        require(selected, f'unknown Android filter {case} in {suite}')
        return selected

    def compile(self, sample, prepare, case=None):
        # Execute exactly the generation requested on this path. Never copy
        # _build/hosts from a prior invocation, even one for the same root.
        deps = Path(os.environ['BASIS_JAVA_DEPS'])
        java = deps / 'jdk/Contents/Home/bin'
        with TemporaryDirectory(dir=Path('_build').resolve()) as scratch:
            directory = Path(scratch)
            env = dict(os.environ, TMPDIR=scratch)
            if prepare:
                shutil.copytree('scripts', directory / 'scripts')
                for name in ('src', 'platforms'):
                    (directory / name).symlink_to(Path(name).resolve())
                subprocess.run(prepare, cwd=directory, env=env, check=True)
            sources = Path('platforms/android/app/src')
            generated = directory / '_build/hosts' / self.generated
            suite = self.suite[sample]
            libs = subprocess.check_output(['bash', 'scripts/credential-classpath.sh'], text=True).strip()
            jars = ['api35', 'core-1.6.1', 'hamcrest', 'junit-1.2.1', 'junit', 'runner-1.6.2', 'monitor-1.7.2']
            cp = os.pathsep.join([libs] + [str(deps / (jar + '.jar')) for jar in jars])
            config = directory / 'BuildConfig.java'
            config.write_text(f'package {self.namespace}; final class BuildConfig {{ '
                              f'static final int ROOT={self.root[sample]}; }}\n')
            output = directory / 'classes'
            files = [p for folder in (sources/'main/java', sources/suite/'java', generated)
                     for p in folder.rglob('*.java')]
            print('Compiling', sample, suite, case or 'all', *sorted(p.name for p in generated.glob('*.java')),
                  flush=True)
            subprocess.run([java/'javac', '-Werror', '-Xlint:deprecation', '-cp', cp, '-d', output, config,
                            *files], env=env, check=True)
            result = subprocess.check_output([java/'java', '--add-exports',
                'java.base/jdk.internal.org.objectweb.asm=ALL-UNNAMED', '--add-exports',
                'java.base/jdk.internal.org.objectweb.asm.tree=ALL-UNNAMED', 'scripts/AndroidTests.java',
                output], env=env, text=True)
            compiled = [line.replace(' ', '#') for line in result.splitlines()]
            require(sorted(compiled) == sorted(self.methods[suite]), f'{suite} discovery {compiled}')
            print('Discovered', suite, len(compiled), *(self.check_filter(sample, case) if case else compiled))
