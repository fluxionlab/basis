#!/usr/bin/env bash
# Requires cycle-11/java.sh output. Supply identical synthetic method
# inventories in source, bytecode and XML, with one required name altered.
set -euo pipefail
d="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
out="$PWD/_build/s7-java"
fixture=$(mktemp -d "$PWD/_build/focus-report.XXXXXX")
trap 'rm -rf "$fixture"' EXIT
export PATH="$d/jdk/Contents/Home/bin:$PATH" TMPDIR="$out/tmp"
cp="$d/api35.jar:$d/core-1.6.1.jar:$d/annotation.jar:$d/junit.jar:$d/hamcrest.jar:$d/junit-1.2.1.jar:$d/runner-1.6.2.jar"
src=platforms/android/app/src/editorTest
mkdir -p "$fixture/platforms/android/app/src" "$fixture/scripts"
cp -R "$src" "$fixture/platforms/android/app/src/"
cp scripts/{AndroidTests.java,check-android-results.py} "$fixture/scripts/"
cp -R "$out/editorTest" "$fixture/classes"
cd "$fixture"
file="$src/java/lab/fluxion/basis/WindowTest.java"
cp "$file" original
for method in articleUnknown articleFocus; do
    sed "s/public void articleFocus()/public void $method()/" original > "$file"
    javac -Werror -Xlint:deprecation -d classes -classpath "classes:$cp" "$file"
    python3 - "$method" "$out/editorTest.txt" <<'PY'
from pathlib import Path
import sys
from xml.etree import ElementTree as xml
data = xml.Element('testsuite')
for line in Path(sys.argv[2]).read_text().splitlines():
    cls, method = line.split()
    xml.SubElement(data, 'testcase', classname=cls, name=method.replace('articleFocus', sys.argv[1]))
xml.ElementTree(data).write('TEST-synthetic.xml')
PY
    rc=0
    python3 scripts/check-android-results.py editorTest . classes > output 2>&1 || rc=$?
    echo "Synthetic Android method $method exit $rc"
    if [[ $method == articleFocus ]]; then
        test "$rc" = 0
        grep -q 'WindowTest.*, .articleFocus' output
    else
        test "$rc" = 1
        grep 'missing adaptive test WindowTest.articleFocus' output
    fi
done
