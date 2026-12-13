#!/usr/bin/env bash
# Run after the ordinary archive and docs/adaptive-content/evidence/cycle-11/java.sh.
set -eu
out="$PWD/_build/s7-java"
export PATH="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}/jdk/Contents/Home/bin:$PATH" TMPDIR="$out/tmp"
cat > "$out/Focus.java" <<'JAVA'
package lab.fluxion.basis;
final class Focus extends Native {
    int g, first, second, measured, retired;
    double top, bottom, start, end, offset;
    double[] measure(String text, double size, double[] runs) {
        assert text.equals("A中文🙂") && size == 16 && runs.length == 12;
        return new double[]{++measured, 64, 24, 16};
    }
    void retire(int id) { retired++; }
    boolean apply(int a,int b,int c,double[] boxes,int d,int e) { throw new AssertionError(); }
    boolean applyEditors(boolean order, double[] delta, String[] texts, int paragraph, int permille) {
        assert delta[14]==1 && delta[28]==2;
        if(first == 0) {
            first = (int)delta[15];
            second = (int)delta[29];
        }
        assert first == delta[15] && second == delta[29];
        if (delta[4] > delta[2]) { top = delta[3]; bottom = delta[5]; }
        if (delta[32] > delta[30]) { start = delta[31]; end = delta[33]; }
        if (delta[8]==1 && offsetCurrent(g)) offset = delta[9];
        return true;
    }
    boolean verify(boolean late) {
        g = open(390,844,2);
        assert editorViewport(g,390,844,2,0,47,0,34,0) && tick(g);
        assert picture(g,first,first,false,0,0) && tick(g);
        if (!late) assert picture(g,first,first,true,288,96) && tick(g);
        assert snapshot(g,second,1,"行2·5好",5,5,-1,-1,true) && tick(g);
        assert editorViewport(g,844,390,2,47,0,47,21,180) && tick(g);
        if (late) assert picture(g,first,first,true,288,96) && tick(g);
        assert tick(g) && stat(g,1523)==1 && stat(g,1524)==5;
        System.out.printf("late=%s key=2 focus=1 viewport=%.1f..%.1f offset=%.1f field=%.1f..%.1f%n",
                late,top,bottom,offset,start+top-offset,end+top-offset);
        assert close(g) && sessions()==0 && measured == retired;
        return start>=offset && end+top-offset<=bottom;
    }
    public static void main(String[] args) {
        assert new Focus().verify(false);
        assert new Focus().verify(true) : "focused field obscured after image";
    }
}
JAVA
javac -Werror -classpath "$out/articleTest" -d "$out/articleTest" "$out/Focus.java"
java -ea -Djava.library.path="$out" -classpath "$out/articleTest" lab.fluxion.basis.Focus
