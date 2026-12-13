#!/usr/bin/env bash
# Local source check for hosts with API/JDK jars but no emulator. Android
# CI verifies the declarations against compiled bytecode and device results.
set -euo pipefail
cd "$(dirname "$0")/.."
deps="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
export PATH="$deps/jdk/Contents/Home/bin:$PATH"
out=$(mktemp -d "$PWD/_build/editor-java.XXXXXX")
trap 'rm -rf -- "$out"' EXIT
export TMPDIR="$out"
libs=$(bash scripts/credential-classpath.sh)
classpath="$deps/api35.jar:$libs:$deps/core-1.6.1.jar:$deps/hamcrest.jar:$deps/junit-1.2.1.jar:$deps/junit.jar:$deps/runner-1.6.2.jar"
python3 scripts/editor-journey.py "$out/EditorJourney.java" > "$out/editor_journey.h"
python3 scripts/passkey-journey.py "$out/PasskeyJourney.java" > "$out/passkey_journey.h"
echo 'package lab.fluxion.basis; final class BuildConfig { static final int ROOT=3; }' > "$out/BuildConfig.java"
find platforms/android/app/src/{main,editorTest}/java -name '*.java' > "$out/sources"
javac -Werror -Xlint:deprecation -cp "$classpath" -d "$out/classes" "$out"/*.java @"$out/sources"
java --add-exports java.base/jdk.internal.org.objectweb.asm=ALL-UNNAMED \
     --add-exports java.base/jdk.internal.org.objectweb.asm.tree=ALL-UNNAMED \
     scripts/AndroidTests.java "$out/classes" | tee "$out/tests"
grep -Fxq 'lab.fluxion.basis.PasskeyTest login' "$out/tests"
grep -Fxq 'lab.fluxion.basis.EditorTest oneTimeCode' "$out/tests"
grep -Fxq 'lab.fluxion.basis.WindowTest windows' "$out/tests"
python3 scripts/check-editor-autofill.py
