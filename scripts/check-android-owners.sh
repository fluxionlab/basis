#!/usr/bin/env bash
# Android CI uses the SDK. The same check also runs with the local API 35 classpath.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ ${BASIS_ANDROID:-} == required ]]; then
    api="${ANDROID_HOME:?Android SDK required}/platforms/android-35/android.jar"
else
    deps="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
    export PATH="$deps/jdk/Contents/Home/bin:$PATH"
    api="$deps/api35.jar"
fi
javac -version 2>&1 | grep -E '^javac 17[.]'
mkdir -p _build
out=$(mktemp -d "$PWD/_build/android-owners.XXXXXX")
trap 'rm -rf -- "$out"' EXIT
export TMPDIR="$out"
python3 - <<'PYTHON'
from xml.etree import ElementTree
manifest = ElementTree.parse('platforms/android/app/src/main/AndroidManifest.xml')
flag = '{http://schemas.android.com/apk/res/android}enableOnBackInvokedCallback'
app = manifest.find('application')
activity, = app.findall("activity[@{http://schemas.android.com/apk/res/android}name='.CounterActivity']")
if activity.get(flag, app.get(flag)) != 'true':
    raise SystemExit('Predictive back disabled on ordinary activity')
PYTHON
find platforms/android/app/src/main/java -name '*.java' > "$out/sources"
credentials=$(bash scripts/credential-classpath.sh)
for root in 3 4 5; do
    echo "package lab.fluxion.basis; final class BuildConfig { static final int ROOT=$root; }" > "$out/BuildConfig.java"
    javac -Werror -Xlint:deprecation -cp "$api:$credentials" -d "$out/classes-$root" "$out/BuildConfig.java" @"$out/sources"
    java --add-exports java.base/jdk.internal.org.objectweb.asm=ALL-UNNAMED \
         --add-exports java.base/jdk.internal.org.objectweb.asm.tree=ALL-UNNAMED \
         scripts/AndroidOwners.java "$out/classes-$root"
done
