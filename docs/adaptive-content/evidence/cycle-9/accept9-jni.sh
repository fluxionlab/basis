#!/usr/bin/env bash
# Supplement the desktop peer built by cycle-9/jni.sh. No Android Views.
set -eu
out="$PWD/_build/a1-jdk"
export TMPDIR="$out/tmp"
jdk="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}/jdk/Contents/Home"
sed -e 's/RaceProbe/OldControl/g' -e '/if (op==12) {/,/^        }/c\
        if (op==12) return false;
' -e '/    void replay(int repeat)/,$d' "$out/RaceProbe.java" > "$out/OldControl.java"
cat >> "$out/OldControl.java" <<'JAVA'
    boolean frame(boolean refusal) {
        calls=0;
        op=refusal?12:0;
        boolean result=tick(g);
        assert !refusal || calls==1;
        return result;
    }
    public static void main(String[] args) {
        OldControl owner=new OldControl();
        owner.g=owner.open(390,844,2);
        int fails=0;
        for(int phase=0;phase<=2;phase++) {
            OldControl h=owner.start();
            int g=h.g;
            assert h.editorViewport(g,390,844,2,0,47,0,34,0) && h.frame(false);
            int old=h.tag;
            assert old!=0 && h.fixture(g,19) && !h.frame(true);
            boolean admitted=h.picture(g,old,6,false,0,0);
            assert h.fixture(g,130);
            boolean early=phase==0 && h.picture(g,old,6,true,80,88);
            assert h.frame(false) && old!=h.tag;
            boolean late=phase!=0 && h.picture(g,phase==1?old:h.tag,6,true,80,88);
            assert h.frame(false);
            int pending=h.stat(g,46), wanted=h.stat(g,47);
            System.out.printf("phase=%d admitted=%b tag=%d->%d early=%b late=%b pending=%d wanted=%d token=%d height=%d%n",
                phase,admitted,old,h.tag,early,late,pending,wanted,h.token,h.height);
            if (pending!=0 || wanted==6 || h.token==6 || late) fails++;
            assert h.close(g) && h.measured==h.retired && owner.sessions()==1;
        }
        assert owner.close(owner.g) && owner.sessions()==0;
        assert fails==0 : "failed="+fails;
    }
}
JAVA
"$jdk/bin/javac" -Werror -cp "$out" -d "$out" "$out/OldControl.java"
"$jdk/bin/java" -ea -Xcheck:jni -Djava.library.path="$out" -cp "$out" lab.fluxion.basis.OldControl
