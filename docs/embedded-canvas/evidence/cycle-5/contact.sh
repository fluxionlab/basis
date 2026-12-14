#!/usr/bin/env bash
# Reuse the c4 SDK stand-ins only. The host, view, JNI and archive come
# from the current checkout. No system dispatch or Android bitmap rendering.
set -euo pipefail
scratch=$(mktemp -d "$PWD/_build/terminal.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
source=docs/embedded-canvas/evidence/cycle-4/accept4-loss.sh
awk '/^cat > Lost.java/{exit}1' "$source" > "$scratch/run.sh"
cat >> "$scratch/run.sh" <<'JAVA_SOURCE'
cat > Lost.java <<'JAVA'
package lab.fluxion.basis;
import android.view.View;
import android.view.MotionEvent;
import android.graphics.Bitmap;
import android.widget.FrameLayout;
final class Lost extends CounterActivity.Host {
    boolean reject;
    Lost(){ super(new FrameLayout(null)); }
    @Override void schedule(){}
    @Override boolean applyCanvas(int tag,int count,double[] frame,int boardTag,int boardCount,double[] sheet) {
        if (reject) return false;
        if (chart == null) chart = new Chart(this,tag);
        if (board == null) board = new Chart(this,boardTag);
        if (sheet != null) board.image = new Bitmap();
        if (frame != null) chart.image = new Bitmap();
        return true;
    }
    static boolean event(Chart target,int action,int x) {
        MotionEvent.x=x;
        return target.onTouchEvent(new MotionEvent(action));
    }
    void absent(Chart target) {
        for(int kind : new int[]{1,2,3,6,42}) assert !event(target,kind,56);
    }
    void check(int contacts, int captures, int calls) {
        assert chart.contacts()+board.contacts()==contacts;
        assert stat(generation,18)==contacts && stat(generation,19)==captures;
        assert View.disallow==(captures>0);
        assert stat(generation,17)==calls;
    }
    void run(int phase,int end,int x,boolean peer) {
        generation=open(320,480,1);
        assert generation>0 && tick(generation);
        assert boardAction(6)==1 && tick(generation);
        View.disallow=false;
        int extra=peer?1:0, held=x==56?1:0;
        absent(board);
        if(peer) assert event(chart,0,64); // y=64 is blank; use moved P below instead
        if(peer) {
            assert event(chart,1,64);
            assert chartInput(generation,65538,11,1,64,80)==7;
            assert chartInput(generation,65538,11,2,64,64)==7 && tick(generation);
            assert chartInput(generation,65538,11,3,64,64)==1;
            assert event(chart,0,64) && chart.lastFlags==7;
        }
        int base=stat(generation,17);
        if(phase==3) assert boardAction(9)==1 && board.image==null;
        assert event(board,0,x);
        assert !event(board,0,x) && !event(board,5,x);
        check(1+extra,held+extra,base+1);
        if(phase!=0 && phase!=3) {
            assert boardAction(9)==1 && board.image==null;
            if(phase==2) assert tick(generation) && board.image!=null;
            if(phase==4){
                reject=true;
                assert !tick(generation);
                reject=false;
                assert board.image==null;
            }
        }
        assert !event(board,0,x);
        generation++;
        assert !event(board,end,x);
        generation--;
        assert chartInput(generation+1,65539,7,4,x,64)==-1;
        check(1+extra,held+extra,base+1);
        assert event(board,2,x);
        check(1+extra,held+extra,base+2);
        assert event(board,end,x);
        assert board.lastFlags==(held | (peer ? 4 : 0));
        absent(board);
        check(extra,extra,base+3);
        if(peer){
            assert event(chart,3,64);
            absent(chart);
            check(0,0,base+4);
        }
        assert tick(generation) && board.image!=null;
        assert event(board,5,56) && board.lastFlags==7;
        assert event(board,6,56) && board.lastFlags==1;
        check(0,0,base+5+extra);
        assert close(generation) && sessions()==0;
        assert !event(board,0,56);
        assert chartInput(generation,65539,7,4,56,64)==-1;
        System.out.printf("phase=%d end=%d x=%d peer=%b clean=1%n",phase,end,x,peer);
    }
    public static void main(String[] args) {
        for (int phase=0; phase<5; phase++)
            for (int end : new int[]{1,3,6})
                for (int x : new int[]{56,140})
                    for (boolean peer : new boolean[]{false,true}) new Lost().run(phase,end,x,peer);
    }
}
JAVA
JAVA_SOURCE
tail -2 "$source" >> "$scratch/run.sh"
bash "$scratch/run.sh"
