#!/usr/bin/env bash
# Desktop JVM. Use the ordinary archive, bridge and Java methods. The value
# recorders below do not implement Android's hit testing or layout engine.
set -euo pipefail
deps="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
jdk="$deps/jdk/Contents/Home"
out=$(mktemp -d "$PWD/_build/overlay.XXXXXX")
export TMPDIR="$out" PATH="$jdk/bin:$PATH"
src=platforms/android/app/src/main/java/lab/fluxion/basis
for version in before lost-detail lost-drawer wrong-height stale-margin current; do
    echo "$version"
    python3 - "$out" "$version" "$src" <<'PY'
from pathlib import Path
import subprocess
import sys

out, version, src = sys.argv[1:]
def read(name):
    path = Path(src) / (name + '.java')
    if version == 'before':
        return subprocess.check_output(['git','show','bce64c1:'+str(path)], text=True)
    return path.read_text()

host, detail = read('CounterActivity'), read('ArticleDetail')
if version in ('lost-detail', 'lost-drawer'):
    target = version.split('-')[1]
    old = f'if ({target} != null) {target}.place(this);'
    assert host.count(old) == 1
    host = host.replace(old, '')
if version == 'wrong-height':
    assert detail.count('size.height = height;') == 1
    detail = detail.replace('size.height = height;', 'size.height = height + 2;')
if version == 'stale-margin':
    assert detail.count('size.bottomMargin = insets.bottom;') == 1
    detail = detail.replace('size.bottomMargin = insets.bottom;', 'size.bottomMargin = 0;')
def section(s, start, end):
    i = s.index(start)
    return s[i:s.index(end, i)]

text = """
package lab.fluxion.basis;
import java.lang.ref.WeakReference;
import java.util.HashSet;

final class Host extends Native {
    int generation, commits, calls, mask, pulses, measured;
    final HashSet<Integer> held = new HashSet<>();
    final double scale = 2;
    FrameLayout screen = new FrameLayout();
    Toolbar toolbar = new Toolbar();
    ArticleDetail detail, drawer;
    WindowInsets insets;
    Insets overlayInsets = Insets.NONE;
    int dockedKeyboard;
    boolean scheduled, layoutSignal;
    void schedule() { scheduled = true; }
    void announceNavigation(Button b) {}
    @Override void feedback() { pulses++; }
    @Override double[] measure(String text, double size, double[] runs) {
        assert held.add(++measured);
        return new double[]{measured,64,24,16};
    }
    @Override void retire(int id) { assert held.remove(id); }
    @Override boolean apply(int a, int b, int c, double[] d, int e, int f) { throw new AssertionError(); }
"""
text += """
    final CounterActivity activity = new CounterActivity(this);
    void listen() {
        WeakReference<CounterActivity> owner = new WeakReference<>(activity);
        WeakReference<FrameLayout> target = new WeakReference<>(screen);
"""
text += section(host, '        screen.addOnLayoutChangeListener(', '    private void attachScreen(')
text += section(host, '        ArticleDetail top()', '        int lastBack')
text += section(host, '        void observeInsets()', '        private void attach(')
text += section(host, '        private void removeDetail()', '        void announceNavigation(')
text += """
    @Override boolean applyEditors(boolean reordered, double[] changes, String[] values, int paragraph,
            int permille, int mask, int page, int drawerId, int transaction, double progress, String excerpt) {
        assert ++calls == 1;
        this.mask = mask;
"""
text += section(host,'            if (mask == (1 << 7))','            StaticLayout next')
text += """
        int flags = (int)changes[0];
        if (flags > 0) {
            toolbar.title.params.leftMargin = (int)Math.round(changes[1]*scale);
            toolbar.title.params.topMargin = (int)Math.round(changes[10]*scale);
            toolbar.preview.params.leftMargin = (int)Math.round(changes[11]*scale);
            toolbar.preview.params.width = (int)Math.round(changes[12]*scale)-toolbar.preview.params.leftMargin;
        }
        int[][] frames = Bounds.editor(java.util.Arrays.copyOf(changes, (values.length+1)*14), values.length, scale);
        assert frames != null;
"""
text += section(host,'toolbar.apply(this, flags > 0 ?', '            // Before the first picture').split('\n            }\n',1)[1]
text += """
        commits++;
        return true;
    }
    void input(int width, int height, int left, int top, int right, int bottom, int ime, boolean sizeFirst) {
        int w = screen.width, h = screen.height;
        screen.width = 2*width;
        screen.height = 2*height;
        if (sizeFirst) changed(w,h);
        scheduled = false;
        screen.listener.apply(screen,new WindowInsets(2*left,2*top,2*right,2*bottom,2*ime));
        if (!sizeFirst) changed(w,h);
    }
    void changed(int w,int h) {
        if (w == screen.width && h == screen.height) return;
        for (ArticleDetail d : new ArticleDetail[]{detail,drawer}) if (d != null) {
            d.width = screen.width;
            d.height = screen.height;
            d.onSizeChanged(screen.width,screen.height,w,h);
        }
        // The ordinary root calls the Activity listener after child layout.
        if (layoutSignal && w > 0)
            screen.layout.changed(screen,0,0,screen.width,screen.height,0,0,w,h);
    }
    void frame() {
        mask = calls = 0;
        assert tick(generation);
        assert commits == stat(generation,10);
    }
    void back(int kind, int tx, double value) {
        assert back(generation,top().page,kind,tx,value);
    }
    boolean editing() {
        for (int j=0;j<4;j++) assert stat(generation,1013+j) == "中🙂文".charAt(j);
        return stat(generation,1000) == 1 && stat(generation,1006) == 2
            && stat(generation,1007) == 1 && stat(generation,1008) == 3 && stat(generation,1011) == 1;
    }
    static boolean check(boolean modal, int dock, boolean reverse, boolean sizeFirst, boolean layoutSignal) {
        boolean horizontal = dock == 0, ok = true;
        int width = horizontal && !reverse ? 390 : 430;
        int height = !horizontal && reverse ? 280 + dock : 300;
        Host h = new Host();
        h.generation = h.open(width,height,2);
        h.layoutSignal = layoutSignal;
        h.listen();
        h.observeInsets();
        h.input(width,height,0,10,width-390,20,reverse?dock:0,sizeFirst);
        assert h.scheduled;
        h.frame();
        assert h.snapshot(h.generation,1,1,"行1·5",0,0,-1,-1,true);
        h.frame();
        assert h.snapshot(h.generation,1,2,"中🙂文",1,3,-1,-1,true);
        h.frame();
        assert h.editing();
        assert h.documentEvent(h.generation,12);
        h.frame();
        if (modal) { h.back(20,0,0); h.frame(); }
        ArticleDetail detail = h.detail, top = h.top();
        h.back(16,1,0); h.back(17,1,0.5); h.frame();
        int commits = h.commits;
        for (int i=0;i<4;i++) {
            boolean changed = (i%2==1) != reverse;
            int w = horizontal && !changed ? 390 : 430;
            int ime = changed ? dock : 0;
            int heightNow = ime==0 ? 300 : 280+ime;
            if (i == 3) h.back(17,1,0.25);
            h.input(w,heightNow,0,10,w-390,20,ime,sizeFirst);
            assert h.scheduled;
            h.frame();
            assert h.calls == (i==3?1:0) && h.mask == (i==3?128:0) && h.commits == commits+h.calls;
            assert top == h.top() && detail == h.detail && h.editing() && h.pulses == 0;
            assert h.stat(h.generation,49) == 0 && top.transaction == 1;
            int padding = 2*(16+w-390), extent = ime==0 ? 580 : 540;
            double fraction = i==3 ? 0.25 : 0.5;
            FrameLayout sheet = top.sheet;
            ok &= sheet.rightPadding==padding && detail.sheet.rightPadding==padding;
            ok &= modal ? sheet.params.height==extent && sheet.params.bottomMargin==ime*2
                      && sheet.translationY==extent*fraction : sheet.translationX==2*w*fraction;
            if (i == 1 && !reverse && sizeFirst && layoutSignal)
                System.out.printf("modal=%s w=%d h=%d dock=%d calls=%d tx=%d pad=%d under=%d height=%d bottom=%d slide=%.1f%n",
                    modal,w,heightNow,ime,h.calls,top.transaction,sheet.rightPadding/2,detail.sheet.rightPadding/2,
                    modal?sheet.params.height/2:heightNow,sheet.params.bottomMargin/2,
                    (modal?sheet.translationY:sheet.translationX)/2);
        }
        h.back(18,1,0); h.frame();
        assert top.transaction == 0 && top.sheet.translationY==0 && top.sheet.translationX==0;
        assert h.editing() && h.pulses==0;
        // Invalid insets must not replace the accepted values.
        int oldHeight = top.sheet.params.height, oldBottom = top.sheet.params.bottomMargin;
        int oldRight = top.sheet.rightPadding;
        h.input(h.screen.width/2,h.screen.height/2,0,10,600,20,21,sizeFirst);
        assert !h.scheduled && oldHeight==top.sheet.params.height && oldBottom==top.sheet.params.bottomMargin
                && oldRight==top.sheet.rightPadding;
        // A list batch, then only inset changes at constant outer size.
        // Equal to the bottom safe inset is not a docked keyboard.
        for (int ime : new int[]{24,25,90,0}) {
            h.input(430,400,7,12,33,24,ime,sizeFirst);
            h.frame();
            assert h.calls==1 && h.mask!=128 && h.editing() && h.pulses==0;
            assert top==h.top() && detail==h.detail && top.transaction==0;
            int bottom = ime<=24 ? 0 : ime*2;
            ok &= detail.sheet.leftPadding==46 && detail.sheet.topPadding==24 && detail.sheet.rightPadding==98;
            ok &= top.sheet.leftPadding==46 && top.sheet.rightPadding==98;
            if (modal) ok &= top.sheet.params.height==(ime==90 ? 596 : 640)
                        && top.sheet.params.bottomMargin==bottom && top.sheet.topPadding==32;
        }
        if (modal) {
            h.back(16,2,0); h.back(19,2,0); h.frame();
            assert h.top()==detail && h.pulses==1;
            ok &= detail.sheet.rightPadding == 98;
        }
        h.back(16,3,0); h.back(19,3,0); h.frame();
        assert h.detail==null && h.drawer==null && h.pulses==(modal?2:1) && h.editing();
        assert h.close(h.generation) && h.sessions()==0 && h.held.isEmpty();
        return ok;
    }
    public static void main(String[] args) {
        int cases=0, failures=0;
        for (boolean layout : new boolean[]{false,true})
        for (boolean first : new boolean[]{true,false}) for (boolean reverse : new boolean[]{false,true})
            for (int dock : new int[]{-1,0,40,280}) {
                cases++;
                if (!check(dock>=0,Math.max(0,dock),reverse,first,layout)) failures++;
            }
        System.out.println("cases="+cases+" geometryFailures="+failures);
        assert failures == 0 : "stale overlay geometry";
    }
}

class Insets {
    static final Insets NONE = of(0,0,0,0);
    int left,top,right,bottom;
    static Insets of(int l,int t,int r,int b) {
        Insets v = new Insets(); v.left=l; v.top=t; v.right=r; v.bottom=b; return v;
    }
}
class WindowInsets {
    static class Type {static int systemBars(){return 1;} static int displayCutout(){return 2;} static int ime(){return 4;}}
    Insets safe, ime;
    WindowInsets(int l,int t,int r,int b,int k) {safe=Insets.of(l,t,r,b);ime=Insets.of(0,0,0,k);}
    Insets getInsets(int mask){return mask==4?ime:safe;}
}
class CounterActivity {
    final Host host;
    CounterActivity(Host h) {host=h;}
    boolean isFinishing(){return false;}
    boolean isDestroyed(){return false;}
    void attachScreen(FrameLayout v){throw new AssertionError();}
}
class FrameLayout {
    interface Layout { void changed(FrameLayout view,int left,int top,int right,int bottom,int l,int t,int r,int b); }
    Layout layout;
    void addOnLayoutChangeListener(Layout l){layout=l;}
    void post(Runnable action){throw new AssertionError();}
    interface Listener {WindowInsets apply(FrameLayout v,WindowInsets i);}
    Listener listener;
    void setOnApplyWindowInsetsListener(Listener l){listener=l;}
    WindowInsets getRootWindowInsets(){return null;}
    void requestApplyInsets(){}
    int width,height,leftPadding,topPadding,rightPadding;
    int getHeight(){return height;}
    int getWidth(){return width;}
    static class LayoutParams {int topMargin, leftMargin, width, height, bottomMargin;}
    LayoutParams params=new LayoutParams();
    LayoutParams getLayoutParams(){return params;}
    void setLayoutParams(LayoutParams p){params=p;}
    float translationY,translationX;
    void setTranslationY(float y){translationY=y;}
    void setTranslationX(float x){translationX=x;}
    void setPadding(int left,int top,int right,int bottom){leftPadding=left;topPadding=top;rightPadding=right;}
    protected void onSizeChanged(int w,int h,int oldW,int oldH){}
}
class Button extends FrameLayout {}
class Toolbar { FrameLayout title=new FrameLayout(); Button preview=new Button(); }
class ArticleDetail extends FrameLayout {
    int edge=32, transaction, page;
    boolean modal;
    double progress;
    FrameLayout sheet=new FrameLayout();
    Button back = new Button(), openDrawer = new Button();
    record Text(String getText){}
    Text excerpt;
    ArticleDetail(Host h,int id,String text,boolean m) {
        page=id; modal=m; excerpt=new Text(text); width=h.screen.width; height=h.screen.height;
        sheet.params.height=modal?640:-1;
    }
    void cover(boolean b){}
    void detach(Host h){}
"""
text += section(detail,'    void place(Host host)', '    private boolean send(')
(Path(out)/'Host.java').write_text(text + '}\n')
PY
    javac -Werror -h "$out" -d "$out" "$src"/{Native,Bounds}.java "$out/Host.java"
    clang -std=c11 -Wall -Wextra -Werror -Wswitch-enum -DBASIS_EDITOR=1 -dynamiclib \
        -I"$jdk/include" -I"$jdk/include/darwin" -I"$out" -Iplatforms/shared -Isrc/button_native -I"$HOME/.moon/include" \
        platforms/android/bridge.c platforms/shared/{basis,editor}.c _build/hosts/article/button_native.a -o "$out/libbasis.dylib"
    rc=0
    java -ea -Xcheck:jni -Djava.library.path="$out" -cp "$out" lab.fluxion.basis.Host > "$out/result" 2>&1 || rc=$?
    cat "$out/result"
    if [[ $version == current ]]; then
        test "$rc" = 0
        grep -q 'cases=32 geometryFailures=0' "$out/result"
    else
        test "$rc" = 1
        grep -q 'AssertionError: stale overlay geometry' "$out/result"
    fi
done
