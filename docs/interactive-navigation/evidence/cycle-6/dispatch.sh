#!/usr/bin/env bash
# Local diagnosis only. Run the unmodified Java handlers in isolation to see
# which events they emit, without claiming Android, JNI or OS dispatch coverage.
set -eu
deps="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
export PATH="$deps/jdk/Contents/Home/bin:$PATH"
out=$(mktemp -d "$PWD/_build/dispatch.XXXXXX")
export TMPDIR="$out"
python3 - "$out/Probe.java" <<'PY'
from pathlib import Path
import sys
source = Path("platforms/android/app/src/main/java/lab/fluxion/basis/ArticleDetail.java").read_text()
pre = """
import java.lang.ref.WeakReference;
class MotionEvent {
    static final int ACTION_DOWN=0,ACTION_UP=1,ACTION_MOVE=2,ACTION_CANCEL=3,ACTION_POINTER_UP=6;
    int action; float x,y;
    MotionEvent(int a, float x, float y){action=a;this.x=x;this.y=y;}
    int getActionMasked(){return action;}
    int getActionIndex(){return 0;}
    int findPointerIndex(int i){return i;}
    int getPointerId(int i){return i;}
    float getX(){return x;} float getX(int i){return x;}
    float getY(){return y;} float getY(int i){return y;}
}
interface OnBackInvokedCallback { void onBackInvoked(); }
interface OnBackAnimationCallback extends OnBackInvokedCallback {
    void onBackStarted(BackEvent e); void onBackProgressed(BackEvent e); void onBackCancelled();
}
record BackEvent(float getProgress) {}
class OnBackInvokedDispatcher {
    static final int PRIORITY_DEFAULT=0;
    void registerOnBackInvokedCallback(int priority, OnBackInvokedCallback r){}
    void unregisterOnBackInvokedCallback(OnBackInvokedCallback r){}
}
class View {
    float getY(){return 524;}
    int getHeight(){return 320;} int getWidth(){return 390;}
    int getLeft(){return 16;} int getRight(){return 112;}
    int getTop(){return 16;} int getBottom(){return 64;}
    public boolean dispatchTouchEvent(MotionEvent e){return false;}
}
class Host {
    int backDecisions,lastBack,commits;
    ArticleDetail top;
    ArticleDetail top(){return top;}
    boolean back(int gen,int page,int event,int id,double value){
        System.out.print(" "+event+"/"+id);
        if(event==19)commits++;
        return true;
    }
    void schedule(){}
}
class ArticleDetail extends View {
    final int generation=1,page=1,edge=16;
    final boolean modal;
    final View sheet=new View(),back=new View();
    final OnBackInvokedDispatcher dispatcher=new OnBackInvokedDispatcher();
    OnBackInvokedDispatcher findOnBackInvokedDispatcher(){return dispatcher;}
    SystemBack newSystemBack(){return new PredictiveBack(this);}
    WeakReference<Host> owner;
    ArticleDetail(Host h, boolean m){
        modal=m;owner=new WeakReference<>(h);h.top=this;system=newSystemBack();system.register();
    }
"""
tests = """
}
class Probe {
    public static void main(String[] args){
        int failures=0;
        for(boolean drawer:new boolean[]{false,true}){
            for(String name:new String[]{"axial","diagonal","cancel-invoke","cancel-then-new","touch-then-system"}){
                Host h=new Host();
                ArticleDetail d=new ArticleDetail(h,drawer);
                var old=(ArticleDetail.PredictiveBack)d.system;
                System.out.print("drawer="+drawer+" "+name);
                if(name.startsWith("cancel")){
                    old.onBackStarted(new BackEvent(0));
                    old.onBackProgressed(new BackEvent(0.5f));
                    old.onBackCancelled();
                    if(name.equals("cancel-then-new")) {
                        var next=(ArticleDetail.PredictiveBack)d.system;
                        next.onBackStarted(new BackEvent(0));
                        old.onBackInvoked();
                        next.onBackCancelled();
                    } else old.onBackInvoked();
                } else {
                    float x=drawer?130:2,y=drawer?560:200;
                    float dx=drawer?0:220,dy=drawer?180:0;
                    if(name.equals("diagonal")) { if(drawer) dx=240; else dy=440; }
                    d.dispatchTouchEvent(new MotionEvent(0,x,y));
                    d.dispatchTouchEvent(new MotionEvent(2,x+dx,y+dy));
                    if(name.equals("touch-then-system")) old.onBackInvoked();
                    d.dispatchTouchEvent(new MotionEvent(name.equals("touch-then-system")?3:1,x+dx,y+dy));
                }
                int expected=name.equals("axial") || name.equals("touch-then-system") ? 1 : 0;
                if(h.commits!=expected) failures++;
                System.out.println(" commits="+h.commits+" expected="+expected);
            }
        }
        if(failures>0)throw new AssertionError(failures+" invalid outcomes");
    }
}
"""
pre += source[source.index("    static final int START"):source.index("    final WeakReference<Host>")]
pre += source[source.index("    private int active"):source.index("    private final int edge;")]
if "private final int slop;" in pre: pre=pre.replace("private final int slop;", "private final int slop=8;")
pre += "    SystemBack system;\n"
Path(sys.argv[1]).write_text(pre + source[source.index("    private boolean send("):source.index("    void detach(")] + tests)
PY
javac -d "$out" "$out/Probe.java"
java -cp "$out" Probe
