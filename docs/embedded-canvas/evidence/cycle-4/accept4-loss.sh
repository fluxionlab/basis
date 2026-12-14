#!/bin/bash
# macOS JVM branch test. The fake SDK supplies values only. Android device
# dispatch, bitmap drawing, scrolling, and system behavior are NOT measured.
set -euo pipefail
deps="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
export PATH="$deps/jdk/Contents/Home/bin:$PATH"
out="$PWD/_build/chart-java"
scratch=$(mktemp -d "$PWD/_build/lost.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
export TMPDIR="$scratch"
cd "$scratch"
mkdir -p android/{graphics,view,widget,util,content/res}
cat > android/util/SparseArray.java <<'JAVA'
package android.util;
public class SparseArray<T> {}
JAVA
cat > android/util/SparseBooleanArray.java <<'JAVA'
package android.util;
public class SparseBooleanArray {
    private final java.util.Set<Integer> values = new java.util.HashSet<>();
    public void put(int id, boolean on){ if (on) values.add(id); else values.remove(id); }
    public void delete(int id){ values.remove(id); }
    public boolean get(int id){ return values.contains(id); }
    public int size(){ return values.size(); }
    public void clear(){ values.clear(); }
}
JAVA
cat > android/util/DisplayMetrics.java <<'JAVA'
package android.util;
public class DisplayMetrics { public float density = 1; }
JAVA
cat > android/content/res/Resources.java <<'JAVA'
package android.content.res;
public class Resources {
    public android.util.DisplayMetrics getDisplayMetrics(){ return new android.util.DisplayMetrics(); }
}
JAVA
cat > android/graphics/Bitmap.java <<'JAVA'
package android.graphics;
public class Bitmap {}
JAVA
cat > android/view/ViewParent.java <<'JAVA'
package android.view;
public interface ViewParent {void requestDisallowInterceptTouchEvent(boolean enabled);}
JAVA
cat > android/view/View.java <<'JAVA'
package android.view;
public class View {
    public static boolean disallow;
    public View(android.content.Context ctx){}
    public android.content.Context getContext(){ return null; }
    public android.content.res.Resources getResources(){ return new android.content.res.Resources(); }
    public void setContentDescription(CharSequence s){}
    public ViewParent getParent(){return enabled -> disallow = enabled;}
    public int getWidth(){return 256;}
    public int getHeight(){return 160;}
}
JAVA
cat > android/view/ViewGroup.java <<'JAVA'
package android.view;
public class ViewGroup extends View implements ViewParent {
    public ViewGroup(android.content.Context ctx){super(ctx);}
    public void requestDisallowInterceptTouchEvent(boolean enabled){disallow = enabled;}
}
JAVA
cat > android/widget/FrameLayout.java <<'JAVA'
package android.widget;
public class FrameLayout extends android.view.ViewGroup {
    public FrameLayout(android.content.Context ctx){super(ctx);}
}
JAVA
cat > android/view/MotionEvent.java <<'JAVA'
package android.view;
public class MotionEvent {
    public static final int ACTION_DOWN=0, ACTION_UP=1, ACTION_CANCEL=3;
    final int kind; public static int x;
    public MotionEvent(int k){kind=k;}
    public int getActionMasked(){return kind;}
    public int getActionIndex(){return 0;}
    public int getPointerCount(){return 1;}
    public int getPointerId(int i){return 7;}
    public float getX(int i){return x;}
    public float getY(int i){return 64;}
}
JAVA
cat > Lost.java <<'JAVA'
package lab.fluxion.basis;
import android.view.View;
import android.view.MotionEvent;
import android.graphics.Bitmap;
import android.widget.FrameLayout;
final class Lost extends CounterActivity.Host {
    Lost(){ super(new FrameLayout(null)); }
    @Override void schedule(){} // ticks are driven below
    @Override boolean applyCanvas(int tag,int count,double[] frame,int boardTag,int boardCount,double[] sheet){
        if (board == null) board = new Chart(this, boardTag);
        if (sheet != null) board.image = new Bitmap();
        return true;
    }
    boolean run(int phase, int end, int x){
        MotionEvent.x = x;
        View.disallow = false;
        generation = open(320,480,1);
        assert generation > 0 && tick(generation);
        assert boardAction(6)==1 && tick(generation);
        assert board.onTouchEvent(new MotionEvent(MotionEvent.ACTION_DOWN));
        assert board.contacts()==1 && stat(generation,18)==1 && stat(generation,19)==(x==56?1:0) && View.disallow==(x==56);
        if (phase!=0) {
            assert boardAction(9)==1 && board.image==null;
            if (phase==2) assert tick(generation);
        }
        boolean result=board.onTouchEvent(new MotionEvent(end));
        int host=board.contacts(), active=stat(generation,18), held=stat(generation,19);
        boolean prevented=View.disallow;
        assert tick(generation) && board.image!=null;
        int retry=chartInput(generation,65539,7,1,56,64);
        System.out.printf("phase=%d end=%d x=%d result=%b contacts=%d pointers=%d captures=%d disallow=%b nextDown=%d%n",
                          phase,end,x,result,host,active,held,prevented,retry);
        assert close(generation) && sessions()==0;
        return host==0 && active==0 && held==0 && !prevented && retry==7;
    }
    public static void main(String[] args) {
        int failed=0;
        for(int phase=0;phase<3;phase++)
            for (int end : new int[]{MotionEvent.ACTION_UP,MotionEvent.ACTION_CANCEL})
                for (int x : new int[]{56,140}) if (!new Lost().run(phase,end,x)) failed++;
        if(failed!=0) throw new AssertionError("terminal dropped in "+failed+"/12 cases");
    }
}
JAVA
javac -Werror -cp "$out/main:$deps/api35.jar" -d . $(find android -name '*.java') Lost.java
java -ea -XX:-UsePerfData -Xcheck:jni -Djava.io.tmpdir="$scratch" -Djava.library.path="$out" -cp ".:$out/main:$deps/api35.jar" lab.fluxion.basis.Lost
