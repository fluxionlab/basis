# M-03 3.1（c4）· DA-C3-03 闭合与同版三场景复采实测

2026-12-14，最终采集与双 G 的交付源码为 `cc7be6faa26fc7f36d6ab09c46eec021a6bcc03f`（基于 `9dd2978` 闭合 `DA-C3-03`）。本机 A1 为 iOS 27.2 模拟器，402 × 874 点，比例 3，屏幕上限 60 Hz，Release。画布本机配对 1 组，按钮与图文导航本机配对各 1 组，真机配对 0 组。仅下列动作和本次负载有证据，未取得设备阶段通过结论。

## DA-C3-03 闭合与先红后绿回归

完整根因实证、全仓同类普查与先红后绿对照见 [regression.txt](regression.txt)。
- **根因**：`UIScreenEdgePanGestureRecognizer` 在 `touchesMoved:withEvent:` 中早于 `UIPanGestureRecognizer` 速度/质心更新调用 `gestureRecognizerShouldBegin:`；首帧单步跨越边缘迟滞时 `velocityInView:` 与 `translationInView:` 均为 `(0,0)`，旧实现 `v.x > fabs(v.y)` 返回 `NO` 将合法左边缘返回置为 `Failed`；加之 iOS `article` 基准在两拖间无阶段握手，第二拖关闭 `detail` 命中 `ArticleBenchmark.h:249`。
- **修复**（`cc7be6f`）：`platforms/ios/Counter.m` 通过 `gestureRecognizer:shouldReceiveTouch:` 以单行 `__weak UITouch` 捕获初始触点与起点，在 `gestureRecognizerShouldBegin:` 优先按实时触点位移锁定方向（回退 `translationInView:` 与 `velocityInView:`），并在 `setCovered:YES` 与 `detach` 清空弱引用；iOS `ArticleBenchmark.h`、`CanvasBenchmark.h` 与 `WindowGestureTests.m` 补齐 `benchCancel -> benchCommit`、`benchReady -> benchReturn` 阶段握手与诊断日志；Android `ArticleBenchmark.java` 与 `CanvasBenchmark.java` 补齐提前失页/错序诊断。
- **回归**：修复前 `testArticle` 与 `testArticleEdge` 均在目标断言失败（退出 65），阶段握手负控在 Stage 2 显式失败（`benchCommit missing`，0 崩溃）；修复后全部通过，且全量 macOS/Linux 双 G、三场景 44/44 实采及负控零退化。

## K2 · 交付版三场景同版独占复采

[时间线](times.txt)记录双 G 与三场景采集全过程：macOS G 12:15:07–12:32:05（退出 0），Linux G 12:15:17–12:22:24（退出 0）；随后按按钮（12:36:02–12:40:05）、图文（12:40:05–12:49:56）、画布（12:49:56–12:56:45）顺序独占模拟器完成三组 44 行采集，全部一次退出 0、0 崩溃、0 删样，并用同一提交号 `cc7be6faa26fc7f36d6ab09c46eec021a6bcc03f` 复算逐字一致。

|原始数据和报告|输入 p50 / p95 / p99，µs，Basis 对 UIKit|超时 / 总区间，Basis 对 UIKit|Basis 指令 / 字节 / 批次|
|---|---|---|---|
|[按钮](counter.jsonl) · [点击](counter-pair.txt)|16442 / 16491 / 16491 对 16209 / 16685 / 16685|0/20 对 0/20|40 / 2560 / 20|
|[图文](article.jsonl) · [预览](article-pair.txt)|33141 / 33217 / 33217 对 16476 / 16541 / 16541|7/931 对 0/870|1063 / 68352 / 503|
|[画布](ios.jsonl) · [首次移动](pair.txt)|16544 / 16563 / 16563 对 16552 / 16682 / 16682|0/681 对 0/656|246 / 134448 / 226|

按钮由 0 到 1。图文 32 行中第 3 行输入 7 后打开详情、经 `benchCancel -> benchCommit` 完成首拖取消再确认关闭，焦点与选区保留。画布两边每次 P 同为 80 → 128 → 80，Q 为 80，松手两次，页面没有滚动；正式组两边 MOVE 分别为 216 和 226，Basis 同步路由 256 次，266 次 flush 中 226 次提交，共享文字测量 10 次，图表测量均为 0、布局均为 10，RSS 高水位 338,558,976 对 338,001,920 字节，同步释放最长 559 对 355 µs。

各场景每次受检引用 `refs` 均为 0。同进程第 2 至第 10 轮堆变化依上表顺序为 −14,832 对 −70,240、+46,480 对 +105,728、+8,272 对 +8,304 字节，各组均有波动回落，短序列不能排除长期增长。

三份资格负控全部在本次新采数据上通过并复原一致：[按钮负控](counter-negative.txt)、[图文负控](article-negative.txt)（K1 10 项 + 3 后端 + K2 155 项）、[画布负控](negative.txt)（K1 宿主 14 项 + 3 后端 + K2 85 项）。

## K1 · 逐层比对、故障注入与桌面桥

- [第三阶段回放](replay.txt)：macOS 与 Linux 各三后端 214 条共同记录与 [C11](canvas-c11.txt) 按组有序一致；[内存](memory.txt) 106 条与 [C11 边界](bounds.txt) 90 条通过；[UIKit 画布记录](canvas-ios.txt) E1 11 帧（4,055,040 像素）、E2 13 帧（25,067,520 像素）、E3 32 帧 38 输入 6 关根（22,855,680 像素）、E4 22 帧 2 换池 3 带捕获无后续帧关根（28,753,920 像素）全通。
- [第二阶段回放](stage2.txt)：6 根 C11 与 41 组 1,220 条记录在 macOS/Linux 三后端零退化；`article` iOS N1=28、N2=36、N3=60、N4=156 全通。
- [离线夹具](fixture.txt)：原始缺源码退出 1、离线复编通过、三份损坏输入均被校验拒绝并复原通过。
- [桌面 JNI](desktop.txt)：JDK 17 + API 35 编译 `CanvasBenchmark.java` 与 `canvasTest`（发现 6 个 `ChartTest` 方法），校验 21 个 JNI 方法与 7 个回调，`-Xcheck:jni` 跑通 E1/E2/E4 及 2 项负控；另用 `javac -Werror -Xlint:deprecation` 编译全部 Android `main` 与 `benchmark` 源码零警告通过。
- [iOS 故障注入](negative-ios.txt)与[单像素控制](pixels.txt)：缺字形与早释放各退出 65；`CANVAS_BOARD` 与 `CANVAS_CHART` 左上角各改 1 像素均在整块像素比较处退出 65，复原 5/5 XCTest 与检查器全通。

## 环境、双 G 与复跑命令

工作区三上游提交与 `.github/workflows/ci.yml` 锁定版本一致；[macOS 门禁](mac-ci.txt)（16 分 58 秒、121×3、57/57 XCTest、336 注入、零警告）与 [Linux 门禁](linux-ci.txt)（7 分 7 秒、121×3、232 注入、零警告）均退出 0，`update-mbti.sh` 零差异，`test-native-host-gate.sh` 通过。

```bash
set -eo pipefail
base=$PWD
e=$base/docs/device-acceptance/evidence/cycle-4
r=$base/docs/device-acceptance/reference
sha=cc7be6faa26fc7f36d6ab09c46eec021a6bcc03f
export PATH="$base/_build/da1/darwin/bin:$HOME/.moon/bin:$PATH"
export BASIS_JAVA_DEPS="$base/_build/android-source-check"
export DELTA_DIR="$base/_build/da1/delta" LAYOUT_DIR="$base/_build/da1/layout" LOCUS_DIR="$base/_build/da1/locus"
out=$(mktemp -d "$base/_build/verify-c4.XXXXXX")
git clone -q --no-local . "$out/checkout"
cd "$out/checkout"
git checkout -q --detach "$sha"
mkdir -p _build/tmp _build/credential-libs
export TMPDIR="$PWD/_build/tmp"
cp "$base"/_build/credential-libs/{View-api35.source,credentials-1.5.0.aar,annotation-1.3.0.jar} _build/credential-libs/
bash scripts/ensure-deps.sh
bash scripts/update-mbti.sh
git diff --exit-code -- '*.mbti'
bash scripts/test-native-host-gate.sh
BASIS_LINUX_ROOT="$base/_build/da1" bash "$r/linux.sh" > "$out/linux.log" 2>&1
BASIS_IOS=required bash scripts/ci.sh 2>&1 |
  sed -E 's/[a-fA-F0-9]{8}-[a-fA-F0-9-]{27,}/REDACTED/g' > "$out/mac.log"
python3 -u "$r/stage-three.py" "$out/current" "$out/mac.log" "$out/linux.log"
python3 -u "$r/stage-two.py" "$out/mac.log" "$out/linux.log" "$out/stage2"
bash "$r/fixture-inputs.sh"
bash "$r/canvas-jni.sh"
bash docs/embedded-canvas/evidence/cycle-7/negative-ios.sh
bash "$r/pixels.sh"
for scene in counter article canvas; do
    file=$scene
    report=$scene-pair
    if test "$scene" = canvas; then file=ios; report=pair; fi
    python3 scripts/button-benchmark.py collect ios simulator A1 "$out/$file.jsonl" --scene "$scene"
    python3 scripts/button-benchmark.py check ios simulator A1 "$e/$file.jsonl" --scene "$scene" --revision "$sha" | diff - "$e/$report.txt"
done
cp "$out/ios.jsonl" "$out/current/ios.jsonl"
python3 "$r/qualify-canvas.py" "$out/current" "$sha" "$out/mac.log"
python3 "$r/qualify-button.py" "$out/counter.jsonl" "$sha"
cp "$out/article.jsonl" "$out/stage2/ios.jsonl"
python3 "$r/qualify-article.py" "$out/stage2" "$sha" "$out/mac.log"
```

## 设备与作业未验项

仍按 [R-05 移交](../../handoff.md) 与 [画布指南](../../canvas.md) 如实保留全部外部缺口：本机仅具备 iOS 模拟器，无已授权 iOS/Android 真机、无 Android SDK/NDK/Gradle/adb、无匹配提交的远端托管作业与隔离认证环境。不从模拟器结果外推任何真机性能或支持结论。
