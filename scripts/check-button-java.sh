#!/usr/bin/env bash
# SDK-free compile/discovery only. Instrumentation requires the Android job.
set -euo pipefail
deps="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
export PATH="$deps/jdk/Contents/Home/bin:$PATH"
out=$(mktemp -d "$PWD/_build/button-java.XXXXXX")
trap 'rm -rf -- "$out"' EXIT
export TMPDIR="$out"
libs=$(bash scripts/credential-classpath.sh)
classpath="$deps/api35.jar:$libs:$deps/core-1.6.1.jar:$deps/hamcrest.jar:$deps/junit-1.2.1.jar:$deps/junit.jar:$deps/runner-1.6.2.jar:$deps/monitor-1.7.2.jar"
case ${1:-counter} in
    counter) root=1; suite=androidTest; python3 scripts/journey.py "$out/Journey.java" > "$out/journey.h" ;;
    article) root=4; suite=articleTest; python3 scripts/navigation-journey.py "$out/NavigationJourney.java" > "$out/navigation_journey.h" ;;
    canvas) root=5; suite=canvasTest; python3 scripts/canvas-journey.py "$out/CanvasJourney.java" > "$out/canvas_journey.h" ;;
    *) exit 1 ;;
esac
echo "package lab.fluxion.basis; final class BuildConfig { static final int ROOT=$root; }" > "$out/BuildConfig.java"
find platforms/android/app/src/{main,"$suite",benchmark}/java -name '*.java' > "$out/sources"
javac -Werror -Xlint:deprecation -cp "$classpath" -d "$out/classes" "$out"/*.java @"$out/sources"
java --add-exports java.base/jdk.internal.org.objectweb.asm=ALL-UNNAMED \
     --add-exports java.base/jdk.internal.org.objectweb.asm.tree=ALL-UNNAMED \
     scripts/AndroidTests.java "$out/classes"
