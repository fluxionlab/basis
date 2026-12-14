set -eu
deps="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
export PATH="$deps/jdk/Contents/Home/bin:$PATH"
out=$(mktemp -d "$PWD/_build/n1-classes.XXXXXX")
export TMPDIR="$out"
classpath="$deps/api35.jar:$deps/annotation.jar:$deps/core-1.6.1.jar:$deps/hamcrest.jar:$deps/junit-1.2.1.jar:$deps/junit.jar:$deps/runner-1.6.2.jar:$deps/monitor-1.7.2.jar"
python3 scripts/navigation-journey.py "$out/NavigationJourney.java" > "$out/navigation_journey.h"
python3 scripts/editor-journey.py "$out/EditorJourney.java" > "$out/editor_journey.h"
for suite in articleTest editorTest; do
    root=3
    if [[ "$suite" == articleTest ]]; then root=4; fi
    echo "package lab.fluxion.basis; final class BuildConfig { static final int ROOT=$root; }" > "$out/BuildConfig.java"
    find platforms/android/app/src/{main,"$suite"}/java -name '*.java' > "$out/sources"
    javac -Werror -Xlint:deprecation -cp "$classpath" -h "$out" -d "$out/classes-$root" "$out"/*.java @"$out/sources"
    java --add-exports java.base/jdk.internal.org.objectweb.asm=ALL-UNNAMED --add-exports java.base/jdk.internal.org.objectweb.asm.tree=ALL-UNNAMED scripts/AndroidTests.java "$out/classes-$root"
done
