# M-02 2.1 · 本机编辑与导航复验

2026-12-14，采集源码 `952d1a5b1a9ff2f6b3dbd904f8b639d4a24785e9`，复算修订 `89a07aa7affd4664520647dfba5f874201695db6`。本地 macOS arm64、iPhone 18 Pro 模拟器 A1、iOS 27.2、402 × 874 点、3 倍、最大 60 Hz、Release。第二阶段本机配对 1 组，双端真机配对 0 组。采集和测试使用固定样例，未接入外部身份或消息服务。

## 重采与复算

在采集源码上按[图文指南](../../article.md)和[按钮指南](../../buttons.md)重采，使用新的空目录。只比较一组内两个变体。以下在仓库根用本次归档复算。K1 脚本使用 G 中构建的 editor 归档及生成对象，先按下文跑一次 macOS 门禁。

```bash
set -eo pipefail
export PATH="$HOME/.moon/bin:$PATH"
e=docs/device-acceptance/evidence/cycle-2
r=docs/device-acceptance/reference
sha=952d1a5b1a9ff2f6b3dbd904f8b639d4a24785e9
python3 scripts/button-benchmark.py check ios simulator A1 "$e/ios.jsonl" --scene article --revision "$sha" | diff - "$e/pair.txt"
python3 scripts/button-benchmark.py check ios simulator A1 "$e/counter.jsonl" --revision "$sha" | diff - "$e/counter-pair.txt"
python3 "$r/stage-two.py" "$e"
python3 "$r/qualify-article.py" "$e" "$sha"
python3 "$r/qualify-button.py" "$e/counter.jsonl" "$sha"
```

## K2 · 图文页真实手势

08:03:40 至 08:12:40 执行 `python3 scripts/button-benchmark.py collect ios simulator A1 docs/device-acceptance/evidence/cycle-2/ios.jsonl --scene article`，退出 0。[原始记录](ios.jsonl)共 44 条。每个变体各预热两次、交错正式冷启十次、再在单进程挂卸十次。26 个进程由 XCUITest 启动。两边均实际键入 7、点击预览、两次侧拖。32 行中第三行从「行3·5」变为「行3·57」，取消后详情文字保持，提交后焦点在原编辑行，选区折叠在 5。两个变体观察到的峰值范围均为屏宽的 46.52%–48.09% 和 81.67%–83.17%。反馈能力与请求均为零。完整分段、RSS 和堆序列见[复算输出](pair.txt)。

|正式 10 次|Basis|UIKit 对照|
|---|---:|---:|
|冷启 p50 / p95 / p99，µs|1385429 / 1522369 / 1522369|1376057 / 1426928 / 1426928|
|可操作 p50 / p95 / p99，µs|1717402 / 1899943 / 1899943|1724939 / 1781831 / 1781831|
|预览输入 p50 / p95 / p99，µs|33174 / 33212 / 33212|16592 / 16636 / 16636|
|超时间隔 / 显示间隔|7 / 931|0 / 883|
|控件测量、布局、标题绘制|0、250、10|30、420、10|
|指令、字节、提交|1297、83328、737|无桥|
|进程高水位 / 卸载端点最大值，字节|402554880 / 402538496|405372928 / 405274624|

Basis 固定框的两类 UIKit 测量回调未触发，另有每次 2 个段落测量。原生对照立即建立 32 个框并同步读图，Basis 窗口化并异步加载。可操作时间均等到图片和控件就位。使用系统时钟和显示回调，包含测试启动开销，采集期间主机也有小规模脚本和桌面验证。十个正式样本的 p95、p99 同为最大值，无法推断尾部总体分布、物理显示时延或真机刷新率。

卸载后约 333 ms 的堆在两边都首轮到第二轮抬升，之后均有回落也有上涨。第 2 至 10 轮 Basis 增加 82,240 字节，UIKit 增加 69,584 字节。逐条检查挂卸，受检引用均为零，Basis 关闭断言检查了注册、池、代数、编辑和调度。进程堆含系统和测试工具，不能从短序列断言长时间无增长。实体设备须重新核对趋势和持有。

### 采样反例

- [前置切片](slice.txt)第一组把图片回填后的累计索引工作量 64 当作行数。按 [index_items](../../../../src/app/editor_window.mbt) 和 [EDITOR_INDEXED](../../../../platforms/shared/editor.h) 核实后，两个 Basis 宿主都在首次 flush 记录行数，保留末尾全部计数。原生页读自身字段集合。复跑同一次旅程及同进程两次挂卸均得 32，另保留累计 64。UIKit 深色状态也由整数修正为布尔。切片与正式批次分开。
- [帧预算反例](budget.txt)在 c1 原始文件第二条替换 frames 为 `[[16667,1]]`。用 `git show b42ca6b:scripts/button-benchmark.py` 的旧版检查可通过，交付版拒绝，恢复后报告不变。iOS 两场景、两变体均按屏幕上限和 1 µs 取整差检查。Android 使用当前刷新率，不能用首次观察值限制后续动态刷新。绘制次数有下界，内部重绘没有固定上限，仍需对照实际回调复验。
- [逐槽负数对照](negative-counts.txt)用图文第 5 行的 55 个统计槽各替换一次 −111。初版 `952d1a5` 漏 32 个。按 [basis.h](../../../../platforms/shared/basis.h)、[editor.h](../../../../platforms/shared/editor.h) 和 [editor_decode](../../../../platforms/shared/editor.c)，`89a07aa7affd4664520647dfba5f874201695db6` 只收紧独立复算，所有槽均须为 Int32，结束时仅两个脱离的页面作用域字段为 −1。每批最多 134 条命令，32 字节头以外每条须有 8 至 552 字节且 8 字节对齐。两个宿主读取相同的 ABI。按钮使用完整 17 项精确向量，独立原生页没有桥统计。历史 c1 普通按钮计数缺查涉及另一套轨迹，已在本圈复验。
- [图文负控](negative.txt)将上述每槽负值和 Int32 越界、帧大小与命令数、条件变化、缺失、错序、文字、手势、计数、释放等逐项加入原始数据，155 组均拒绝。旧版文件可用 `git show 952d1a5:scripts/button-benchmark.py` 提取，对相同变异按开头的复算命令比对。恢复后两份报告逐字相同。
- [按钮复采](counter.jsonl)由同版命令去掉 `--scene article` 并改输出路径得到，08:12:48 至 08:16:51，退出 0。[44 条复算](counter-pair.txt)与[回放和负控](counter-negative.txt)分别检查两套页面与两根业务。Android 对照数字标签已显式使用包裹内容宽度，实际位置仍待设备核对。

## 环境与复跑

[准入记录](eligibility.txt)中的上游为主仓工作树，取样时全部干净。三个源树和下面的固定版本相同，依次为 `9eacd48a`、`b65a4da9`、`87d98d96`。两个版本均未命中远端引用头，未获得托管作业证据。[版本与缓存核对](cache.txt)还保留 macOS 初次获取 API 35 源码传输不全的错误。macOS 完整 G 包括嵌套的故障注入，直到 G 退出都应独占模拟器。复跑使用本仓已有三份原始文件，保留项目脚本的 SHA 校验。重建方法如下，需备好[本地工具](../cycle-1/README.md)和 Docker 镜像。

```bash
set -eo pipefail
base=$PWD
e=$base/docs/device-acceptance/evidence/cycle-2
r=$base/docs/device-acceptance/reference
export PATH="$base/_build/da1/darwin/bin:$HOME/.moon/bin:$PATH"
export BASIS_JAVA_DEPS="$base/_build/android-source-check"
export DELTA_DIR="$base/_build/da1/delta" LAYOUT_DIR="$base/_build/da1/layout" LOCUS_DIR="$base/_build/da1/locus"
out=$(mktemp -d "$base/_build/compare.XXXXXX")
git clone --no-local -q . "$out/checkout"
cd "$out/checkout"
git checkout -q --detach 89a07aa7affd4664520647dfba5f874201695db6
BASIS_LINUX_ROOT="$base/_build/da1" bash "$r/linux.sh" > "$out/linux.log" 2>&1
mkdir -p _build/credential-libs _build/tmp
cp "$base"/_build/credential-libs/{View-api35.source,credentials-1.5.0.aar,annotation-1.3.0.jar} _build/credential-libs/
export TMPDIR="$PWD/_build/tmp"
bash scripts/ensure-deps.sh
bash scripts/update-mbti.sh
git diff --exit-code -- '*.mbti'
bash scripts/test-native-host-gate.sh
BASIS_IOS=required bash scripts/ci.sh 2>&1 |
  sed -E 's/[a-fA-F0-9]{8}-[a-fA-F0-9-]{27,}/REDACTED/g' > "$out/mac.log"
python3 "$r/stage-two.py" "$out/mac.log" "$out/linux.log" "$out/current"
python3 "$r/qualify-article.py" "$e" 952d1a5b1a9ff2f6b3dbd904f8b639d4a24785e9 "$out/mac.log"
bash "$r/editor-jni.sh"
bash "$r/desktop.sh"
bash scripts/check-button-java.sh counter
bash scripts/check-button-java.sh article
bash scripts/check-editor-java.sh
bash docs/credential-entry/evidence/cycle-2/verify-examples.sh
```

## K1 · 可运行宿主

见[复验报告](replay.txt)。分别对 Linux 和 macOS 的六根 C11 输出及三个 MoonBit 后端复核。每个后端分组内顺序逐行对照 editor 与 article 的 41 组共 1,220 条记录。保留一份相同的[内存输出](memory.txt)。分组间测试调度顺序不同。A3 的单独基线与 C11 仅汇总的 A5、A6、Drawer、Standalone 按各自检查器另验。其余对照以[编辑归档](editor-c11.txt)、[普通图文归档](article-c11.txt)、[编辑 XCTest](editor-ios.txt)和[导航 XCTest](article-ios.txt)为准。原有检查器按各轨迹核对工作量、原生计数和资源。字段顺序见[编辑 ABI](../../../../platforms/shared/editor.h)、[图文计量](../../../adaptive-content/run.md)、[导航工作量](../../../interactive-navigation/run.md)和[认证序列](../../../credential-entry/run.md)。平台测量与可见像素按各平台自身几何判定。

|入口|可复查观察|边界及待补项|
|---|---|---|
|E1–E4 和交接|C11 对 UIKit 共 93 条，交接另计 7 条。E1 路径 0 第 3 步业务顺序改为 BAC，界面仍 ABC，基准 1。第 4 步重试后基准 2、累计提交 2、840 字节，组合区间 0–2 和焦点保持。第 5 步换成「你」，版本 3、选区 1、无组合。路径另含提交、取消、保留与旧写入|真实控件调用组合与写入 API，真实中文候选窗口、系统级选词及物理重建待验|
|W1–W4|32、1,000、10,000 行。UIKit 的固定 2 倍及模拟器 3 倍各 342 帧、27 次关闭，另有 PixelEdge 15、Publication 70 和真实拖动。W4Head 一万行的固定 2 倍第 3 步偏移 240，首行 2，保持 5 个活跃编辑框|实际 UIKit 几何和复用。Android 密度、系统惯性与实机退出待验|
|A1–A6|按顺序各 12、19、8、11、17、75 条。A5 第 8 步图片更新后偏移 146，key 2 顶边仍 −10，单批下行。A6 第 74 步关闭干净。覆盖拒收、图像失效、在途工作与重建|真实图片与宿主，部分环境量、前后台、键盘和完成顺序为注入。物理旋转、读屏次序与离屏访问待验|
|N1–N4|内存和 C11 各 43、36、60、156 条。UIKit 各 28、36、60、156 条，前者 N1 含 15 次单独交接。反馈能力为 1 时 N1 第 7 步取消仍保留页面，反馈 0。第 11 步关闭，反馈 1。N2 核对模态隔离和恢复焦点，N3 核对编辑，N4 含中断、拒绝换代、迟到、局部排空与两种无后续帧退出|普通 article 另有三条返回路线。实际侧拖见 K2。测试能力、读屏属性和辅助动作只验证请求，VoiceOver、TalkBack、真实震感和 Android 系统返回待验|
|验证码、Passkey|内存和 UIKit 的 F 均 9 步与 1 次退出，UIKit 另有 W 8 步。Passkey 25 条路径、86 个计数快照，含成功、取消、缺配置、不可用、离线或拒绝、换代和迟到。路径 14 的 oldAccept 仍为 222101C|仅合成建议和请求构造，选择器与服务由测试回调驱动。系统建议、真实选择器和关联域验证须有已授权的隔离环境|

[桌面 JNI](desktop.txt)用 JDK 17 链接当次两份归档和桥，检查 21 个 JNI 方法及 7 个回调，在 `-Xcheck:jni` 下运行 13 个历史测试调用端。[按钮 JVM](buttons-jvm.txt)另验两根。[Android 编译发现](android-source.txt)包括两个对照、计数 6 项、图文导航 4 项、编辑与认证 27 项设备方法，另编译双端的配置示例并核实默认禁用。未取得 APK、设备 ABI 装载或 Views 执行证据。

[负控](negative.txt)对三个后端分别把拒帧改为推进基准，另破坏编辑、组合、窗口、锚点、关根、目标、旧回复、取消、反馈与退出各一次。要求因目标条件拒绝，恢复后通过。系统项与作业的受阻原因、复跑命令及恢复条件分别见[环境](eligibility.txt)、[移交表](../../handoff.md)和[阶段二操作](../../article.md)。这些本机结果不授予设备支持结论。

## G · 两次源码检查点

|版本|macOS arm64，Xcode 27.2|Linux arm64，Debian Clang 14|
|---|---|---|
|采集版 952d1a5|[17 分 38 秒](mac-capture-ci.txt)|[7 分 3 秒](linux-capture-ci.txt)|
|复算修订 89a07aa|[16 分 35 秒](mac-ci.txt)|[7 分 26 秒](linux-ci.txt)|

四次完整运行均退出 0，零警告，Node 22.24.0、MoonBit 1.0.0-rc2+ca74ebe6d、工作流三个固定提交。每次三后端各 121 项，Linux 注入 232 项，macOS 另有 UIKit 等 57 项 XCTest，注入合计 336 项。分派自测和生成接口无差异检查通过。[采集版复验](replay-capture.txt)与[复算版复验](replay.txt)六份归档轨迹摘要相同。这里的主机作业均为本地执行，未接入托管 CI。

除[首次下载中断](cache.txt)外，[一次重叠运行](overlap.txt)在已通过 57 项 XCTest 后，第 323 个故障注入的嵌套 CI 提前在 testInertialScroll 退出，未触发预期链接错误。两个克隆的嵌套模拟器运行时段有重叠，未能从失败摘要确定具体原因。保留失败，未修改测试或采样规则。相同提交独占模拟器重跑完整门禁，惯性滚动记录为一次拖动、141 个采样、23 次批次与 7 次复用，故障注入命中缺链接符号。独立复验请串行使用模拟器。
