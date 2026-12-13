#!/usr/bin/env bash
# Run in a clean checkout after building the ordinary article archive.
# Desktop-only diagnostic of the frame and Android Java branch, no claim of device execution.
set -euo pipefail
deps="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
jdk="$deps/jdk/Contents/Home"
out=$(mktemp -d "$PWD/_build/accept8-dock.XXXXXX")
export TMPDIR="$out" PATH="$jdk/bin:$PATH"
python3 - "$out" <<'PY'
from pathlib import Path
import sys
j=Path('platforms/android/app/src/main/java/lab/fluxion/basis')
host=(j/'CounterActivity.java').read_text()
detail=(j/'ArticleDetail.java').read_text()
jni=Path('docs/interactive-navigation/evidence/cycle-8/jni-n4.sh').read_text()
text=jni.split("<<'JAVA'\n",1)[1].split('    static void run(',1)[0]
text=text.replace('import static lab.fluxion.basis.NavigationJourney.*;', '')
text=text.replace('final class Recovery extends Native','final class Host extends Native')
text=text.replace('int gen,', 'int generation,').replace('tick(gen)', 'tick(generation)').replace('back(gen,','back(generation,').replace('stat(gen,','stat(generation,')
text=text.replace('assert ++calls == 1;', """
        assert ++calls == 1;
        if(changes[0]>0) {
            toolbar.title.params.topMargin=(int)Math.round(changes[10]*scale);
            toolbar.preview.params.leftMargin=(int)Math.round(changes[11]*scale);
            toolbar.preview.params.width=(int)Math.round(changes[12]*scale)-toolbar.preview.params.leftMargin;
        }
""")
text += """
    double scale=2.0;
    int dockedKeyboard;
    FrameLayout screen=new FrameLayout();
    WindowInsets insets=new WindowInsets();
    final Toolbar toolbar=new Toolbar();
    void schedule(){}
"""
text += host[host.index('        void resize() {'):host.index('        private void attach(')]
text += """
    void tickOnce(){
        calls=0;
        assert tick(generation);
    }
    static boolean checkWidth(boolean modal){
        Host h=new Host();
        h.screen.width=780;
        h.insets.safe.right=0;
        h.generation=h.open(390,300,2);
        h.resize(); h.tickOnce();
        assert h.documentEvent(h.generation,12);
        h.tickOnce();
        if(modal) {
            assert h.back(h.generation,1,20,0,0);
            h.tickOnce();
        }
        int current=modal?2:1;
        ArticleDetail d=new ArticleDetail();
        d.modal=modal;
        d.width=780;
        d.place(h);
        assert d.sheet.rightPadding==32;
        assert h.back(h.generation,current,16,1,0) && h.back(h.generation,current,17,1,0.5);
        h.tickOnce();
        d.present(h.transaction,h.progress);
        h.screen.width=d.width=860;
        h.insets.safe.right=80;
        h.resize();
        d.onSizeChanged(860,600,780,600);
        h.tickOnce();
        assert h.calls==0;
        System.out.printf("modal=%s windowWidth=430 safeRight=40 calls=%d tx=%d rightPadding=%d expected=56 translationX=%.1f%n",modal,h.calls,h.transaction,d.sheet.rightPadding/2,d.sheet.translationX/2);
        assert h.close(h.generation) && h.sessions()==0 && h.held.isEmpty();
        return d.sheet.rightPadding==112;
    }
    static boolean check(int height) {
        Host h=new Host();
        h.generation=h.open(430,300,2);
        h.resize(); h.tickOnce();
        assert h.documentEvent(h.generation,12);
        h.tickOnce();
        assert h.back(h.generation,1,20,0,0);
        h.tickOnce();
        assert h.drawer==2;
        ArticleDetail d=new ArticleDetail();
        d.place(h);
        assert h.back(h.generation,2,16,1,0) && h.back(h.generation,2,17,1,0.5);
        h.tickOnce();
        d.present(h.transaction,h.progress);
        assert d.sheet.translationY==290 && d.sheet.params.height==580;
        int base=h.stat(10);
        h.screen.height=height*2;
        h.insets.ime.bottom=(height-280)*2;
        h.resize();
        d.onSizeChanged(860,height*2,860,600);
        h.tickOnce();
        // No applyEditors means the branch in Host.applyEditors that calls
        // drawer.place cannot have executed. Do not simulate a new frame.
        assert h.calls==0 && h.stat(10)==base;
        LayoutParams size=d.sheet.params;
        System.out.printf("window=%d keyboard=%d calls=%d tx=%d progress=%.2f sheetHeight=%d bottomMargin=%d translation=%.1f expected=(270,%d,135)%n",
            height,h.dockedKeyboard/2,h.calls,h.transaction,h.progress,size.height/2,size.bottomMargin/2,d.sheet.translationY/2,h.dockedKeyboard/2);
        assert h.close(h.generation) && h.sessions()==0 && h.held.isEmpty();
        return size.height==540 && size.bottomMargin==h.dockedKeyboard && d.sheet.translationY==270;
    }
    public static void main(String[] args) {
        boolean small=check(320);
        boolean large=check(560);
        boolean detail=checkWidth(false);
        boolean drawer=checkWidth(true);
        assert small && large && detail && drawer : "stale safe area or docked keyboard";
    }
}
// Only record the values passed by the real Java methods. No system dispatch,
// OS insets computation or View layout is emulated here.
class Insets { int left,top,right,bottom; }
class WindowInsets {
    static class Type {static int systemBars(){return 1;} static int displayCutout(){return 2;} static int ime(){return 4;}}
    Insets safe=new Insets(), ime=new Insets();
    WindowInsets(){safe.top=20; safe.bottom=40; safe.right=80;}
    Insets getInsets(int mask){return mask==4?ime:safe;}
}
class FrameLayout {
    int height=600;
    int getHeight(){return height;}
    int width=860,rightPadding; float translationX; int getWidth(){return width;}
    static class LayoutParams {int topMargin, leftMargin, width, height, bottomMargin;}
    LayoutParams params=new LayoutParams();
    LayoutParams getLayoutParams(){return params;}
    void setLayoutParams(LayoutParams p){params=p;}
    float translationY;
    void setTranslationY(float y){translationY=y;}
    void setTranslationX(float x){translationX=x;}
    void setPadding(int left,int top,int right,int bottom){rightPadding=right;}
    protected void onSizeChanged(int w,int h,int oldW,int oldH){}
}
class Toolbar {
    FrameLayout title=new FrameLayout(),preview=new FrameLayout();
    Toolbar(){title.params.topMargin=20;}
}
class ArticleDetail extends FrameLayout {
    int edge=32, transaction;
    boolean modal=true;
    double progress;
    FrameLayout sheet=new FrameLayout();
"""
text=text.replace('        LayoutParams size=d.sheet.params;', '        FrameLayout.LayoutParams size=d.sheet.params;')
text += detail[detail.index('    void place(Host host)'):detail.index('    private boolean send(')]
text += '}'
(Path(sys.argv[1])/'Host.java').write_text(text)
PY
javac -Werror -h "$out" -d "$out" platforms/android/app/src/main/java/lab/fluxion/basis/Native.java "$out"/*.java
clang -std=c11 -Wall -Wextra -Werror -Wswitch-enum -DBASIS_EDITOR=1 -dynamiclib \
    -I"$jdk/include" -I"$jdk/include/darwin" -I"$out" -Iplatforms/shared -Isrc/button_native -I"$HOME/.moon/include" \
    platforms/android/bridge.c platforms/shared/{basis,editor}.c _build/hosts/article/button_native.a -o "$out/libbasis.dylib"
java -ea -Xcheck:jni -Djava.library.path="$out" -cp "$out" lab.fluxion.basis.Host
