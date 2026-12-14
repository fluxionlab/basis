# M-03 3.1 · 画布回放与原生对照实测

2026-12-14，最终采集与 G 的源码为 `d588be0b5180405c1c9a483c1a1f7a315093db49`。本机 A1 为 iOS 27.2 模拟器，402 × 874 点，比例 3，屏幕上限 60 Hz，Release。画布本机配对 1 组，真机配对 0 组。仅下列动作和本次负载有证据。未取得设备阶段通过结论。

## K2 · 交付版三场景复采

[时间线](times.txt)从 10:10:00 到 10:28:21，按按钮、图文、画布顺序独占模拟器。三条采集命令均退出 0，之后用同一提交号重算，三份报告逐字相同。每场景各 44 行，分开预热和同进程挂卸，正式组每个变体十次进程冷启，交替先后。区间按上一次显示预算的 1.5 倍为超时界限。按正式样本升序第 5、10、10 项复算时间分布，全部阶段、内存、释放峰值和累计量见各场景报告。不同动作的输入起点不同，只比较同一行内的两个变体。

|原始数据和报告|输入 p50 / p95 / p99，µs，Basis 对 UIKit|超时 / 总区间，Basis 对 UIKit|Basis 指令 / 字节 / 批次|
|---|---|---|---|
|[按钮](counter.jsonl) · [点击](counter-pair.txt)|16446 / 16649 / 16649 对 16479 / 16752 / 16752|0/20 对 0/20|40 / 2560 / 20|
|[图文](article.jsonl) · [预览](article-pair.txt)|33158 / 33197 / 33197 对 16509 / 16576 / 16576|8/930 对 0/875|1216 / 78144 / 656|
|[画布](ios.jsonl) · [首次移动](pair.txt)|16672 / 16735 / 16735 对 16673 / 16722 / 16722|0/664 对 0/644|326 / 179888 / 306|

按钮由 0 到 1。图文 32 行中第 3 行输入 7 后实际打开、侧拖取消、再确认，焦点与选区保留。画布两边每次 P 同为 80 → 128 → 80，Q 为 80，松手两次，页面没有滚动。正式组两边 MOVE 分别为 296 和 300，Basis 的同步路由共 336 次，346 次 flush 中 306 次提交。图表尺寸测量均为 0，布局均为 10，发布或整绘分别 306、310。Basis 共享文字另有 10 次段落测量。两边进程 RSS 高水位分别 338,640,896 和 338,067,456 字节，卸载两端点最大值 338,608,128 和 338,034,688 字节，同步释放最长 556 和 355 µs。

各场景每次受检引用均为 0。同进程第 2 到第 10 轮堆变化依上表顺序为 −36,624 对 −81,536、+15,136 对 +66,528、+4,768 对 +5,008 字节。各组均有回落，不能据此排除长期增长。按[口径](../../canvas.md#如何读数)区分显示回调、像素发布、系统工作和实际硬件行为。

[画布负控](negative.txt)逐一改变 38 个统计字段，并破坏观测条件、操作、阶段时间、提交大小、释放和样本序号等。K2 共 85 个负例按目标拒绝，复原后输出相同。K1 另有 14 处宿主记录及三个后端各一处拒帧基准变异。另复验[按钮](counter-negative.txt)和[图文](article-negative.txt)资格检查。早期开发脚本中的计数和重复样本夹具错误见[试采记录](pilot.txt)，不计入有效负控。

## K2 · 修订门禁前的独立画布采集

`c990925f0ae04580bb06b6e7cbb3f3b2a47e609d` 于 09:35:02 至 09:40:18 在库根执行 `python3 scripts/button-benchmark.py collect ios simulator A1 docs/device-acceptance/evidence/cycle-3/ios.jsonl --scene canvas`，退出 0。保留为[首批 44 行](first.jsonl)和[首批复算](first-pair.txt)。每组含两次预热、十次交错进程冷启及同进程连续十次挂卸。每次均从 (73,48) 开始的 256 × 160 图表拖 P，松手后从新中心返回再松手。两边全部 P 为 80 → 128 → 80，Q 和滚动偏移保持 80 和 0。动作由 XCUITest 送达系统控件。正式组每边各 20 次按下及 20 次抬起，实际 MOVE 数为 320、317。显示和触摸回调的采样数量随运行变化。Basis 同步路由 360 次，含初装共 370 次 flush，40 次未提交。每轮首帧共享文字测量一次，之后无需重复求解或换池。

|正式组各 10 次|Basis|UIKit 对照|
|---|---:|---:|
|进程冷启 p50 / p95 / p99，µs|1379456 / 1403900 / 1403900|1378712 / 1541020 / 1541020|
|可操作 p50 / p95 / p99，µs|1642106 / 1692091 / 1692091|1646433 / 1846522 / 1846522|
|首次移动到显示回调 p50 / p95 / p99，µs|16667 / 16731 / 16731|16666 / 16707 / 16707|
|超时间隔 / 观测间隔|0 / 666|0 / 646|
|图表测量、布局、发布或整绘次数|0、10、330|0、10、327|
|指令、字节、批次|350、193520、330|不经桥|
|进程高水位 / 卸载端点峰值，字节|338526208 / 338493440|337952768 / 337920000|
|同步释放最长，µs|551|363|

固定框没有触发图表的 UIKit 尺寸测量。两边每次关根后约 333 ms 观察的四个弱引用均消失。连续组从第 1 到第 2 轮堆有抬升，之后有回落。第 2 到第 10 轮分别下降 54,688 和 55,968 字节。未发现逐轮持续增加，短序列仍不能排除长期增长。卸载期间只采两个驻留端点，可能漏掉瞬间变化。首次输入以显示回调为界，未测屏幕光学延迟。采样期间另有轻量核对脚本。十次样本的 p95 和 p99 都是最大值。不能从模拟器外推设备性能、长帧比例或刷新率。

### 试采与故障辨别

[试采](pilot.txt)用独立仓内副本将 XCUITest 限为 index 11，每侧挂卸两轮。起初两边每轮 refs 均为 2，检查器按残留拒绝。将观测改为按位输出控制器 1、图表 2、白板 4、标签 8，实测均为 12。Clang `-x objective-c -fobjc-arc -Xclang -ast-dump -fsyntax-only` 验证同一行多个指针声明时只有首个为弱，采集器保留白板和标签。核对 platforms/ios 内弱引用声明，其他两场景均逐项声明，安卓检查宿主和容器，不用该声明。改为每项独立声明后同次试采全部为 0。正式采集重建并保留每一行。

[诊断中断](overlap.txt)仅发生在试采副本，未计入任何通过结果。两次诊断进程意外同时请求同一模拟器。两个 xcresult 均报告信号终止，退出 65。使用 `xcrun simctl spawn booted log show --info --style compact` 核对 09:33:00–09:33:14 的 runningboardd、installd 与 CoreSimulatorBridge。09:33:05.390 安装服务终止在运行的 69010，.400 报信号 9，.478 安装同一测试运行器，.670 主机请求终止 69157，也报信号 9。等待两边完全退出，串行执行两次诊断，分别于 09:33:54 与 09:34:22 以 0 退出。后续同一模拟器独占至每条外层命令结束。

## K1 · 逐层比对

[前置切片](slice.txt)按原生门禁限定 canvas 一根，确认内存、C11 和五项 UIKit 旅程可重跑。最终[复验](replay.txt)从当前交付版的两份完整 G 日志和 macOS 的 `_build/hosts/canvas/` 提取。Linux 与 macOS 各自三后端按旅程有序对照[归档](canvas-c11.txt)的 214 条。单列[内存](memory.txt) 106 条和 [C11](bounds.txt) 90 条边界。业务几何、统计向量、帧字节、损伤、迟到回调与末次释放按[检查器](../../../../scripts/check-canvas.py)验证。各端按自身物理边缘比较全量重绘像素。下列像素为 [UIKit 记录](canvas-ios.txt)中各帧受检面积累计，重复区域按帧计。

|轨迹|帧、像素|关键记录|
|---|---|---|
|E1|11、4,055,040|6 次同步回调。拒收帧 4 业务 P 为 48，界面仍 64，基准 2。帧 5 全量恢复至 48，基准 3。原生滚动只改变可见坐标。退出 clean=1|
|E2|13、25,067,520|6 次触摸及工具操作，含两块半透明图元移动。尺度加倍，单块背板丢失后重建。帧 10 删除最后图元，操作数为 0 仍清空损伤区。帧 11 不再提交，帧 12 可重新添加|
|E3|32、22,855,680|38 次输入，6 次关根。运行 1 帧 3 先松 7，另一指仍持有捕获和父级保护。运行 3 空白处被父级接管。运行 4 帧 4 局部拆卸，指针、捕获和监听从 2、2、13 回到 0，余白板 3 个场景节点、2 个布局节点、7 个作用域。运行 5、6 的触摸和辅助操作都把 P 调到 64、红块移到 (48,48)，再删除回到 PQB|
|E4|22、28,753,920|另有两次换池。帧 3 只剩迟到绘制，物理回收 1，帧 4 结束绘制后为 2。运行 0 的帧 1 拒收仍显示 1，帧 2 无输入重试显示 2。帧 7 重建，帧 8 旧代按下返回 −1，帧 9 P 可拖至 64。运行 1–3 各在仍有捕获时关根，结束绘制后 freed=1 clean=1|

根销毁断言见[运行时与布局](../../../../src/app/app.mbt)、[图表](../../../../src/app/canvas.mbt)、[白板](../../../../src/app/board.mbt)和 [UIKit 拆卸](../../../../platforms/ios/Counter.m)。真实模拟器输入另有 testChartGestures 的标记拖动、空白抢占、滚动和工具点击。多指交错、读屏等价操作、倍率、丢失、换池、拒收和延迟释放由测试驱动。语义顺序与辅助操作可验，实际播报及焦点转移待授权设备。

### 故障注入与桌面桥

[模拟器故障](negative-ios.txt)去掉 CTLineDraw，命中空字形。移除在途绘制保护，命中第 3 帧过早回收。两项各退出 65，恢复后五项 XCTest 和共享段落检查通过。[首次单像素变异](pixel-first.txt)同时修改图表和白板左上角。XCTest 按预期失败，但白板用例先比较了图表，验证脚本找不到白板断言，退出 1。保留该次和诊断同迹，不计作两项有效证明。[分别注入](pixels.txt)只改每块左上角一个不属于任何标记或白板填充的像素。先后命中白板第 0 帧和图表 P 为 80 的整块像素比较，各退出 65。还原后五项 XCTest 及检查器全部通过。

[Android 编译](android-source.txt)从当前 API 35 类路径发现六个 ChartTest 方法。[桌面 JNI](desktop.txt)重编 Native.java 和本次桥，核对 21 个 JNI 方法及 7 个回调，再链接本次归档用 JDK 17 和 -Xcheck:jni 重跑 E1、E2 和 E4 的传输与持有。11 帧 6 个回调、13 帧 14 个回调、图表与文字换池及三次带捕获退出，会话均回零。改错段落编号、吞掉退役通知，两者在 Lease.applyCanvas 触发断言，恢复后原轨再通过。以上未运行 Android Views、Bitmap、ART 或设备触摸。

## 环境和命令

[环境探测](eligibility.txt)核实 JDK 17.0.21.1、Xcode 27.2、Apple Clang 21、Node 22.24.0 和 MoonBit 1.0.0-rc2+ca74ebe6d。仓库工作区的三上游树与工作流锁定版本一致。实际运行 G 使用仓内 _build/da1 里工作流锁定的三个提交。见 [macOS 全量门禁摘录](mac-ci.txt)及 [Linux 本地 arm64](linux-ci.txt)，各自三个后端每端 121 项，前者另有 57 项 XCTest。macOS 09:51:28 至 10:08:33，Linux 09:51:32 至 09:58:38，退出码均为 0，零警告，分别检出 336、232 个故障。Linux 使用独立容器和克隆。macOS 模拟器从 G 启动到全部注入结束独占。

### 隔离门禁的网络中断

采集源码 c990925 的 Linux 完整 G 退出 0，macOS 首次执行通过 57 项 XCTest，随后[中断](cache.txt)，退出 1。外层已校验 API 35 源码，嵌套故障测试只复制项目文件，重复下载时 HTTP 503，未到达应拒绝的链接步骤。前圈另有网络传输不全记录。核对所有 credential-libs 输入位置，消费方为 scripts/check-editor-autofill.py 和 scripts/credential-classpath.sh。修订 d588be0 仅在嵌套 fixture 中带入存在的三份原始输入。仍使用原 SHA 校验、原编译和发现流程，不复制任何编译输出或测试报告。保留无缓存的原下载路径。[离线验证](fixture.txt)从脚本中执行真实建目录和复制步骤。首次缺源码，更新后可离线重编。分别损坏三份输入，全部因内容校验拒绝，还原后通过。复跑 G 命中预期的 _missing_link。门禁修订前的采集与修订后数据分开，不跨版本配对。

### 命令

在含本轮文档的仓库根运行。先按[第一阶段工具说明](../cycle-1/README.md)准备仓内工具、JDK 17、API 35 及三份校验输入。使用全新克隆、当前测试依赖、固定 SHA 和只读上游。输出仅提取相应行，保留未修改的测试逻辑。

```bash
set -eo pipefail
base=$PWD
e=$base/docs/device-acceptance/evidence/cycle-3
r=$base/docs/device-acceptance/reference
sha=d588be0b5180405c1c9a483c1a1f7a315093db49
export PATH="$base/_build/da1/darwin/bin:$HOME/.moon/bin:$PATH"
export BASIS_JAVA_DEPS="$base/_build/android-source-check"
export DELTA_DIR="$base/_build/da1/delta" LAYOUT_DIR="$base/_build/da1/layout" LOCUS_DIR="$base/_build/da1/locus"
out=$(mktemp -d "$base/_build/verify-canvas.XXXXXX")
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
python3 "$r/stage-three.py" "$e"
bash "$r/fixture-inputs.sh"
bash "$r/canvas-jni.sh"
bash docs/embedded-canvas/evidence/cycle-7/negative-ios.sh
```

交付版本分别复采三项。每个输出文件用新路径，保留任何失败批。命令中的 e 指向本次归档，核对新采样时把下文的归档路径换成对应采集路径。

```bash
for scene in counter article canvas; do
    file=$scene
    report=$scene-pair
    if test "$scene" = canvas; then file=ios; report=pair; fi
    python3 scripts/button-benchmark.py collect ios simulator A1 "$out/$file.jsonl" --scene "$scene"
    python3 scripts/button-benchmark.py check ios simulator A1 "$e/$file.jsonl" --scene "$scene" --revision "$sha" | diff - "$e/$report.txt"
done
bash "$r/pixels.sh"
python3 "$r/qualify-canvas.py" "$e" "$sha" "$out/mac.log"
python3 "$r/qualify-button.py" "$e/counter.jsonl" "$sha"
python3 -u "$r/stage-two.py" "$out/mac.log" "$out/linux.log" "$out/stage2"
cp "$e/article.jsonl" "$out/stage2/ios.jsonl"
python3 "$r/qualify-article.py" "$out/stage2" "$sha"
python3 scripts/button-benchmark.py check ios simulator A1 "$e/first.jsonl" --scene canvas --revision c990925f0ae04580bb06b6e7cbb3f3b2a47e609d | diff - "$e/first-pair.txt"
```

### 设备与作业未验项

按[授权与工具移交](../../handoff.md)恢复。实际检查只发现 iOS 模拟目标，未获得匹配提交的托管作业或授权双机。Linux、macOS 本地跑通仍需在工作流的 Linux 和 macos-latest 同版复验构建及测试报告。iOS 设备还需授权、应用及测试签名、实际安装与加载、真实手势抢占、多指、旋转、读屏、背板恢复、反复退出和同机基准。按[画布指南](../../canvas.md)用已配置的目标重跑。Android SDK、NDK、Gradle 和 adb 缺失，构建入口退出 1，未构建 APK 或验证双 ABI 动态装载。恢复 SDK 35、Build Tools 35.0.0、NDK 27.2.12479018、CMake 3.22.1、JDK 17 和 Gradle 8.9 后，按[工作流](../../../../.github/workflows/ci.yml)在 API 35 模拟器运行强制门禁，确认六个 ChartTest、12 次 ChartLoss、同机 Bitmap 对照与完整退出。另在授权 arm64-v8a 真机按相同设备步骤追验系统输入、TalkBack、堆和基准。前两阶段的中文候选、真实触觉、模态读屏、Android 系统返回、真实验证码与隔离认证环境仍按[阶段二移交](../../article.md)核实。
