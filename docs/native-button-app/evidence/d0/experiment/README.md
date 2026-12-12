# d0 立项实验

从工作区原有 readiness 实验仅复用 bridge 和 abi/include 源码副本。这里保留本次输入，moon.work 相对路径按下列新位置解析。仓库根运行，选未使用的目录。

```bash
p=$(mktemp -d "$PWD/_build/button-probe.XXXXXX")
cp -R docs/native-button-app/evidence/d0/experiment/{bridge,abi} "$p/"
cd "$p"
bash bridge/run.sh
bash bridge/cross.sh
python3 - <<'PY'
import subprocess,time,statistics
times=[]
for _ in range(5):
    start=time.monotonic_ns()
    subprocess.run(['bridge/_build/check'],check=True,capture_output=True)
    times.append((time.monotonic_ns()-start)/1e6)
print(times, statistics.median(times))
PY
ulimit -c 0
for case in unchanged retained; do
  mkdir "$case"
  cp -R bridge/{src,moon.*,run.sh,witness.c} "$case/"
done
sed -i '' 's/label.set("2/label.set("1/' unchanged/src/app_native/counter.mbt
sed -i '' 's/scope.dispose()/ignore(scope.is_alive())/' retained/src/app_native/counter.mbt
bash unchanged/run.sh || echo "exit=$?"
bash retained/run.sh || echo "exit=$?"
```

正例见上级 slice.txt、timing.txt 和 cross.txt。两个生成 C 原型为 `int32_t review_bridge(moonbit_bytes_t, int32_t)`、`int32_t check_measure(moonbit_string_t)`，均取自本次生成的 app_native.c。负例依次应命中候选变化记录数和退出诊断失败（trial 返回 -8，不等于测量次数），见 unchanged.txt、retained.txt。计时包括新进程开销。兼容头仅作 iOS 编译可行性实验。此处观察上游补丁与回调，测量数值是夹具，不能充当产品协议、宿主测量、UI 或交付门禁。
