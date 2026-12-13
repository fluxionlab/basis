#!/usr/bin/env bash
# Run at the root of the checkout under test, using the same JDK/API as the native gate.
set -euo pipefail
deps="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
mkdir -p _build
out=$(mktemp -d "$PWD/_build/code-examples.XXXXXX")
trap 'rm -rf "$out"' EXIT
export TMPDIR="$out" PATH="$deps/jdk/Contents/Home/bin:$PATH"
python3 - "$out" <<'PY'
import json, re, sys, textwrap
from pathlib import Path
from xml.etree import ElementTree

out = Path(sys.argv[1])
source = Path('docs/credential-entry/run.md').read_text()
def snippets(language):
    return [textwrap.dedent(v) for v in re.findall(r'```' + language + r'\n(.*?)\n *```', source, re.S)]

for lang, ext in [('objc', 'm'), ('java', 'java')]:
    code, login = snippets(lang)
    (out / ('CodeField.' + ext)).write_text(code + '\n')
    (out / ('SignIn.' + ext)).write_text(login + '\n')
apple, android, service = map(json.loads, snippets('json'))
assert not service['enabled'] and not service['testAccountConfigured']
assert apple['webcredentials']['apps'][0].split('.', 1)[1] == service['application']
assert android[0]['target']['package_name'] == service['application']
xml, = snippets('xml')
root = ElementTree.fromstring('<root xmlns:android="http://schemas.android.com/apk/res/android">' + xml + '</root>')
statement, = json.loads(root.findtext('string').replace(r'\"', '"'))
assert statement['include'] == 'https://' + service['rpId'] + '/.well-known/assetlinks.json'
assert all(service[key].startswith('https://' + service['rpId'] + '/') for key in ['begin', 'verify'])
print('Config examples parsed, association and service names consistent, disabled by default')
PY
for sdk in iphoneos iphonesimulator; do
    target=arm64-apple-ios16.0
    if [[ $sdk == iphonesimulator ]]; then target="$(uname -m)-apple-ios16.0-simulator"; fi
    for example in CodeField SignIn; do
        xcrun --sdk "$sdk" clang -Werror -fobjc-arc -fblocks -isysroot "$(xcrun --sdk "$sdk" --show-sdk-path)" \
            -target "$target" -Iplatforms/ios -Iplatforms/shared -Isrc/button_native -I"$HOME/.moon/include" \
            -c "$out/$example.m" -o "$out/$example-$sdk.o"
        echo "Compiled $example $target"
    done
done
libs=$(bash scripts/credential-classpath.sh)
echo 'package lab.fluxion.basis; final class BuildConfig { static final int ROOT = 3; }' > "$out/BuildConfig.java"
javac -version
javac -Werror -Xlint:deprecation -cp "$deps/api35.jar:$libs" -d "$out/classes" \
    "$out/BuildConfig.java" platforms/android/app/src/main/java/lab/fluxion/basis/*.java
for example in CodeField SignIn; do
    javac -Werror -Xlint:deprecation -cp "$out/classes:$deps/api35.jar:$libs" -d "$out/classes" "$out/$example.java"
    echo "Compiled $example API 35"
done
javap -c -p -classpath "$out/classes" CodeField SignIn 'lab.fluxion.basis.EditorColumn$Field' > "$out/bytecode"
for symbol in CounterActivity.setOneTimeCodeKey CounterActivity.signInWithPasskey setAutofillHints setAutofillId smsOTPCode; do
    grep -Fq "$symbol" "$out/bytecode"
done
echo 'Both app entries and platform hint/reset references present'
