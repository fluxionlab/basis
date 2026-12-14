#!/usr/bin/env bash
# Run at the root of the clean macOS clone after compile-android and desktop-jni.
# Java SDK objects feed values only, as in c4. This does not exercise Android OS.
set -euo pipefail
deps="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
export BASIS_JAVA_DEPS="$deps" PATH="$deps/jdk/Contents/Home/bin:$PATH"
scratch=$(mktemp -d "$PWD/_build/id.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$scratch/_build"
cp -R _build/chart-java "$scratch/_build/"
base=docs/embedded-canvas/evidence/cycle-4/accept4-loss.sh
awk '/^cat > Lost.java/{exit}1' "$base" | sed 's/public static int x;/public static int x, id;/;s/getPointerId(int i){return 7;}/getPointerId(int i){return id;}/' >"$scratch/check.sh"
cat >>"$scratch/check.sh" <<'SOURCE'
cat > Lost.java <<'JAVA'
package lab.fluxion.basis;
import android.view.View;
import android.view.MotionEvent;
import android.graphics.Bitmap;
import android.widget.FrameLayout;
final class Lost extends CounterActivity.Host {
    Lost() { super(new FrameLayout(null)); }
    @Override void schedule() {}
    @Override boolean applyCanvas(int tag,int count,double[] frame,int boardTag,int n,double[] sheet) {
        if (board == null) board = new Chart(this,boardTag);
        if (sheet != null) board.image = new Bitmap();
        return true;
    }
    boolean send(int action,int id,int x) {
        MotionEvent.id=id;
        MotionEvent.x=x;
        return board.onTouchEvent(new MotionEvent(action));
    }
    void run(int id,int end,int x,int out) {
        View.disallow=false;
        generation=open(320,480,1);
        assert generation>0 && tick(generation);
        assert boardAction(6)==1 && tick(generation);
        assert send(0,id,x);
        int held=x==56 ? 1 : 0;
        assert board.lastFlags==held*7 && View.disallow==(held==1);
        assert boardAction(9)==1 && board.image==null;
        assert !send(0,id,x) && !send(end,31-id,x);
        assert boardAction(9)==1 && board.image==null;
        assert send(2,id,out) && board.lastFlags==held*7;
        assert board.contacts()==1 && stat(generation,17)==2;
        assert stat(generation,18)==1 && stat(generation,19)==held;
        assert send(end,id,out) && board.lastFlags==held;
        assert !View.disallow : "parent still blocked after last terminal";
        assert board.contacts()==0 && stat(generation,18)==0 && stat(generation,19)==0;
        assert !send(1,id,x) && !send(3,id,x) && stat(generation,17)==3;
        assert tick(generation) && board.image!=null;
        int next = held==0?56:out<0?16:224;
        assert send(0,id,next) && board.lastFlags==7;
        assert send(1,id,next) && board.lastFlags==1 && !View.disallow;
        assert stat(generation,17)==5 && close(generation) && sessions()==0;
        System.out.printf("id=%d end=%d x=%d out=%d rehit=%d clean=1%n",id,end,x,out,next);
    }
    public static void main(String[] args) {
        for(int id : new int[]{0,31})
            for(int end : new int[]{1,3})
                for(int x : new int[]{56,140})
                    for(int out : new int[]{-8,264}) new Lost().run(id,end,x,out);
    }
}
JAVA
SOURCE
tail -2 "$base" >>"$scratch/check.sh"
target=platforms/android/app/src/main/java/lab/fluxion/basis/Chart.java
sed 's/(lastFlags \& 4) != 0/(lastFlags \& 4) != 0 || (image == null \&\& pointer == 0 \&\& kind >= 3)/' "$target" >"$scratch/Chart.java"
javac -Werror -cp "_build/chart-java/main:$deps/api35.jar" -d "$scratch/_build/chart-java/main" "$scratch/Chart.java"
code=0
(cd "$scratch" && bash check.sh) >"$scratch/failure" 2>&1 || code=$?
test "$code" == 1
echo "control exit=$code"
grep 'AssertionError: parent still blocked after last terminal' "$scratch/failure"
bash "$scratch/check.sh" | tee "$scratch/pass"
test "$(grep -c ' clean=1' "$scratch/pass")" == 16
