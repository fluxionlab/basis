#!/usr/bin/env bash
set -euo pipefail
d="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
out="$PWD/_build/s7-java"
mkdir -p "$out/tmp"
export PATH="$d/jdk/Contents/Home/bin:$PATH" TMPDIR="$out/tmp"
cp="$d/api35.jar:$d/core-1.6.1.jar:$d/annotation.jar:$d/junit.jar:$d/hamcrest.jar:$d/junit-1.2.1.jar:$d/runner-1.6.2.jar"
javac -version
python3 scripts/editor-journey.py "$out/EditorJourney.java" > "$out/editor_journey.h"
python3 scripts/journey.py "$out/Journey.java" > "$out/journey.h"
for suite in articleTest test editorTest androidTest; do
    root=4
    if [[ $suite == editorTest ]]; then root=3; fi
    if [[ $suite == androidTest ]]; then root=1; fi
    echo "package lab.fluxion.basis; final class BuildConfig { static final int ROOT=$root; }" > "$out/BuildConfig.java"
    javac -Werror -Xlint:deprecation -d "$out/$suite" -h "$out" -classpath "$cp" "$out"/{BuildConfig,EditorJourney,Journey}.java \
        platforms/android/app/src/{main,$suite}/java/lab/fluxion/basis/*.java
    java --add-exports java.base/jdk.internal.org.objectweb.asm=ALL-UNNAMED \
        --add-exports java.base/jdk.internal.org.objectweb.asm.tree=ALL-UNNAMED \
        scripts/AndroidTests.java "$out/$suite" | tee "$out/$suite.txt"
done
java -classpath "$out/test:$cp" org.junit.runner.JUnitCore lab.fluxion.basis.BoundsTest
bash scripts/check-android-owners.sh
clang -Wall -Wextra -Werror -std=c11 -DBASIS_EDITOR=1 -DBASIS_EDITOR_REPLAY=0 -I"$d/jdk/Contents/Home/include" \
    -I"$d/jdk/Contents/Home/include/darwin" -I"$out" -Isrc/button_native -Iplatforms/shared -I"$HOME/.moon/include" \
    -dynamiclib platforms/android/bridge.c platforms/shared/{basis,editor}.c \
    _build/hosts/article/button_native.a -o "$out/libbasis.dylib"
python3 scripts/check-jni.py nm "$out/libbasis.dylib"
cat > "$out/Ordinary.java" <<'JAVA'
package lab.fluxion.basis;
final class Ordinary extends Native {
    int g, tag, calls, measured, retired;
    double[] measure(String text, double size, double[] runs) {
        assert text.equals("A中文🙂") && size == 16 && runs.length == 12;
        return new double[]{++measured, 64, 24, 16};
    }
    void retire(int id) { retired++; }
    boolean apply(int a,int b,int c,double[] boxes,int d,int e) { throw new AssertionError(); }
    boolean applyEditors(boolean order, double[] changes, String[] texts, int paragraph, int permille) {
        int n = (texts.length+1)*Bounds.EDITOR_STRIDE;
        assert changes[14]==1;
        if (++calls==1) {
            tag = (int)changes[15];
            assert tag>0 && paragraph>0 && texts[0].equals("行1·5");
            assert changes.length == n && changes[10]==47 && changes[3]==95;
        } else {
            assert calls<=3 && changes[15]==tag && changes.length==n+14 && changes[n]==tag;
            assert changes[n+1]==(calls==2 ? 0 : tag);
            assert changes[n+4]==(calls==2 ? 80 : 288);
            assert changes[n+5]==(calls==2 ? 40 : 96);
            assert changes[17]==changes[n+5];
        }
        return true;
    }
    void exercise() {
        g = open(390,844,2);
        assert g>0 && sessions()==1;
        assert !fixture(g,19) && !nextWindow(g,7);
        assert editorViewport(g,390,844,2,0,47,0,34,0) && tick(g);
        assert picture(g,tag,tag,false,0,0) && tick(g);
        assert documentEvent(g,12) && snapshot(g,tag,1,"行1·5好",5,5,-1,-1,true);
        assert picture(g,tag,tag,true,288,96) && !picture(g,tag,tag,true,0,0);
        assert tick(g) && tick(g) && calls==3;
        assert stat(g,43)==1 && stat(g,1012)==5;
        assert close(g) && sessions()==0 && measured>0 && retired==measured;
    }
    public static void main(String[] args) {
        for (int i=0; i<32; i++) new Ordinary().exercise();
        System.out.println("JNI ordinary root rounds=32 fixture=0 snapshots=32 actions=32 deliveries=32 sessions=0");
    }
}
JAVA
javac -Werror -classpath "$out/articleTest:$cp" -d "$out/articleTest" "$out/Ordinary.java"
java -ea -Djava.library.path="$out" -classpath "$out/articleTest:$cp" lab.fluxion.basis.Ordinary
