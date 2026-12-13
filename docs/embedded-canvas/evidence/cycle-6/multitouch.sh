#!/bin/bash
# Run after real Java compilation and the c4 JNI harness. Desktop-only
# branch checks of Android's touch method. The SDK stubs supply event fields.
set -euo pipefail
tmp=$(mktemp -d "$PWD/_build/multi.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
base=docs/embedded-canvas/evidence/cycle-4/accept4-loss.sh
awk '/^cat > android\/view\/MotionEvent.java/{exit}1' "$base" | sed '/private final java.util.Set/a\
    public int keyAt(int i){return (Integer)values.toArray()[i];}
' >"$tmp/check.sh"
cat >>"$tmp/check.sh" <<'SOURCE'
cat > android/view/MotionEvent.java <<'JAVA'
package android.view;
public class MotionEvent {
    int[] ids; int kind,flags,index;
    public MotionEvent(int kind,int flags,int index,int[] ids){
        this.kind=kind; this.flags=flags; this.index=index; this.ids=ids;
    }
    public int getActionMasked(){return kind;}
    public int getActionIndex(){return index;}
    public int getFlags(){return flags;}
    public int getPointerCount(){return ids.length;}
    public int getPointerId(int i){return ids[i];}
    public float getX(int i){return ids[i]==7?64:192;}
    public float getY(int i){return kind==2?(ids[i]==7?64:96):80;}
}
JAVA
cat > Lost.java <<'JAVA'
package lab.fluxion.basis;
import android.graphics.Bitmap;
import android.view.MotionEvent;
import android.view.View;
import android.widget.FrameLayout;
public class Lost extends CounterActivity.Host {
    Lost(){super(new FrameLayout(null));}
    @Override void schedule() {}
    @Override boolean applyCanvas(int tag,int n,double[] frame,int paper,int k,double[] sheet) {
        if(chart==null) chart=new Chart(this,tag);
        if(n>0) chart.image=new Bitmap();
        return true;
    }
    String route="";
    @Override void didRoute(Chart target,int id,int kind) {
        assert View.disallow==(stat(generation,19)>0);
        assert target.contacts()==stat(generation,18);
        route+=" "+id+":"+kind+":"+target.lastFlags;
    }
    boolean send(int kind,int flags,int index,int... ids) {
        return chart.onTouchEvent(new MotionEvent(kind,flags,index,ids));
    }
    void run(int mode) {
        generation=open(320,480,1);
        assert generation>0 && tick(generation);
        assert send(0,0,0,7) && send(5,0,1,7,11) && send(2,0,0,7,11);
        assert tick(generation);
        assert stat(generation,23)==64 && stat(generation,31)==96;
        assert route.equals(" 7:1:7 11:1:7 7:2:7 11:2:7");
        if(mode==0) {
            assert send(6,0,0,7,11) && send(3,0,0,11);
            assert route.endsWith(" 7:3:5 11:4:1");
        } else if(mode==1) {
            assert send(6,32,1,7,11) && send(1,0,0,7);
            assert route.endsWith(" 11:4:5 7:3:1");
        } else if(mode==2) {
            assert send(3,0,0,7,11);
            assert route.endsWith(" 7:4:5 11:4:1");
        } else {
            assert send(3,0,0,7);
        }
        System.out.println("mode="+mode+" contacts="+chart.contacts()+" pointers="+stat(generation,18)+
            " captures="+stat(generation,19)+" disallow="+View.disallow+" trace="+route);
        assert chart.contacts()==0 && stat(generation,18)==0 && stat(generation,19)==0 && !View.disallow : "terminal state";
        assert !send(1,0,0,7) && !send(3,0,0,11);
        assert close(generation) && sessions()==0;
    }
    public static void main(String[] args) {for(int i=0;i<4;i++)new Lost().run(i);}
}
JAVA
SOURCE
tail -2 "$base" >>"$tmp/check.sh"
bash "$tmp/check.sh"
