# 第二阶段 · 编辑与图文导航

先按[移交表](handoff.md)和[按钮步骤](buttons.md)核对交付版本、工具链、系统环境和第一阶段证据。缺作业或物理设备时仍可验证本地工程，阶段结论保持待验。普通样例与专用采集包分开运行。每次只连接一个获准的测试目标。下文命令从库根执行。

## 复验编辑与平台能力

在 Linux 和 macOS 以及 Android 指定环境分别运行统一门禁，保留退出码、完整提交、工具链与各自脱敏结果。macOS 从当次 CI 日志和本次构建的 `_build/hosts` 取证。先创建新的目录，再执行以下命令。

```bash
set -eo pipefail
export PATH="$HOME/.moon/bin:$PATH"
bash scripts/ensure-deps.sh
out=$(mktemp -d "$PWD/_build/article.XXXXXX")
BASIS_IOS=required bash scripts/ci.sh 2>&1 |
  sed -E 's/[a-fA-F0-9]{8}-[a-fA-F0-9-]{27,}/REDACTED/g' > "$out/mac.txt"
python3 docs/device-acceptance/reference/stage-two.py "$out/mac.txt" "$out/records"
# JDK 17 和 API 35 本地依赖具备时再执行
bash scripts/check-button-java.sh article
bash docs/device-acceptance/reference/editor-jni.sh
bash docs/credential-entry/evidence/cycle-2/verify-examples.sh
```

Linux 使用 `bash scripts/ci.sh`。Android 按[指定工具链](../native-button-app/run.md#android)运行 `BASIS_ANDROID=required bash scripts/ci.sh`。要实查两种 ABI，另在获准的 arm64-v8a 真机复跑设备套件。核实同一次构建的二进制、装载、实际发现与报告。桌面 JDK 依赖布局见[按钮](buttons.md#先复验功能)。[补充 JNI](reference/editor-jni.sh)用当前桥和归档编译前项 Java 测试，旧签名补上新增参数，无关回调立即报错。编译与桌面回放只能说明各自测试的范围。

|对象|在授权设备上的补充步骤及判据|
|---|---|
|[稳定键编辑器](../keyed-editor/run.md#q-10-追验)|使用 editor 测试根的 E1–E4，真实拼音输入法在 B 输入 ni，保留候选并重排，拒帧后重试，分别试重试前后选「你」。确认原控件继续持有焦点，选区到 1，组合已结束，旧回写无效。另做取消、保留拼音、宿主交接、关根。单独记录系统候选和 API 注入|
|[窗口化列表](../windowed-list/run.md#q-10-追验)|普通 windowed 从 Row 1 开始。测试根比较 32、1000、10000 行，往返甩动、头插、变高、组合态焦点离屏、拒收与换代，核对首行和偏移、存续身份、原生测量与无关分支。Android 核对 2 倍及 3 倍共 684 帧与 54 次退出、物理密度 56 项|
|[图文环境](../adaptive-content/run.md#平台移交)|article 打开键盘，旋转、调大文字、切换主题、退后台再返回。核对 A1–A6，尤其安全区与停靠键盘不重复扣除，存在延迟图片时焦点仍可见，拒收、旧请求和卸载后迟到结果不能改视图。使用 VoiceOver 或 TalkBack 依次访问标题、预览、插图和可见编辑行，滑出或复用后不暴露旧内容|
|[导航](../interactive-navigation/run.md#试用)|编辑第三行，打开预览与文章信息。详情边缘、抽屉下拖均半程取消后再确认。读屏仅访问顶层，关闭后焦点依次回到文章信息、预览，原输入、选区与锚点仍在。确认只卸载一层，取消不得请求触觉。区分硬件能力、反馈请求、实际震感。Android 另按[系统返回](../interactive-navigation/run.md#单独核对-android-系统返回)在 API 30–32、33、34+ 检查常规和预测返回，及[覆盖层](../interactive-navigation/run.md#单独核对-android-覆盖层)键盘变化|
|[独立认证](../credential-entry/run.md#q-10-追验)|仅限已有授权的隔离身份、设备、关联域与服务。合成测试建议仅填 B 一次、版本加一、光标到末尾、未登录。Passkey 覆盖配置缺失、选择器取消、不可用、失败、拒绝、服务确认一次。等待挑战、选择器或服务时各做取消、卸载及交接，迟到回复无效。只记阶段、类别和计数，不记录输入内容、身份或凭据材料|

在上述固定回放中逐一核对作用域、下行调用、指令和字节、布局、原生工作和持有。局部卸载回到基线。关根后不驱动下一帧，核对队列、在途工作和各池归零。若手势、系统提示或真机条件缺失，逐项列为未测。

## 采集图文导航

使用 [iOS 专用控制器](../../platforms/ios/ArticleBenchmark.h)、[Android 专用 Activity](../../platforms/android/app/src/benchmark/java/lab/fluxion/basis/ArticleBenchmark.java) 与共同的[命令入口](../../scripts/button-benchmark.py)。Basis 变体挂载普通 article 根。原生对照独立创建带多样式标题、预览按钮、同一 288 × 96 插图和 32 个系统编辑框的滚动页，自行持有文字、详情层和手势状态。原生对照一次物化全部 32 个输入框并在挂载时读图。Basis 采用现有窗口化和异步解码。两边的挂载数字包括各自策略的成本。专用页只比较规定的详情往返，抽屉、系统返回与辅助操作按上表另测。

锁定竖屏、默认字号、主题、键盘、显示刷新策略、设备负载与电源模式。Android 选三键导航以免系统接管本地边缘滑动。两个变体都从第三行「行3·5」开始，实际点击输入框，在末尾键入 7，再点预览。详情文字必须是「行3·57」。从屏幕宽度约 0.5% 处拖至 50% 后松开，观察原详情复位，再拖至 85% 确认。系统识别起点和显示回调采样会使实际峰值低于目标，要求两次可见横移峰值分别落在宽度的 40%–50% 和 70%–86%。严格等于 50% 时取消另由固定轨迹 N1 检查。确认后列表保持第三行焦点和文本、选区折叠于 5，两次仲裁、一次打开、一次关闭，有触觉能力时请求一次。XCUITest 用 450 点每秒并在终点保持 120 毫秒，Android 输入命令两次用时 650 与 900 毫秒。各自只在同一平台配对。

保留两个预热、十个正式冷启和十个单进程连续挂卸样本。顺序、匿名别名、构建、签名、设备选择与原始字段见[按钮采集](buttons.md#采集独立页面)。模拟器取消 `BASIS_BENCH_DEVICE` 并保留一台已启动的 iPhone。已签名的 iOS 真机使用该环境变量选择获准目标。Android 只连一台对应设备。采集前确认 git 工作树中产品源码和脚本均已提交。输出必须为新文件，失败保留原文件后整组重采。

```bash
export PATH="$HOME/.moon/bin:$PATH"
mkdir -p _build/results
python3 scripts/button-benchmark.py collect ios simulator A1 _build/results/article-sim.jsonl --scene article
python3 scripts/button-benchmark.py collect ios device B1 _build/results/article-ios.jsonl --scene article
python3 scripts/button-benchmark.py collect android simulator C1 _build/results/article-emulator.jsonl --scene article
python3 scripts/button-benchmark.py collect android device D1 _build/results/article-android.jsonl --scene article
# 同一交付提交上复算，按实际平台、类别、别名和路径逐个替换
python3 scripts/button-benchmark.py check ios simulator A1 _build/results/article-sim.jsonl --scene article --revision "$(git rev-parse HEAD)"
```

## 图文页字段与复算

时间以微秒计。冷热边界、采样时钟、显示间隔、驻留高水位、端点释放峰值和约 333 毫秒后的堆观察沿用[按钮字段](buttons.md#读原始记录)。以下为本场景的区别。

|字段|实际观测范围|
|---|---|
|rows、font、dark、capable|首次索引的行数或原生数据行数、系统字号类别或缩放、深色标志、反馈能力。图片回填后累计索引次数可能高于数据行数|
|mount_us、ready_us|等到标题已绘且同一图片已挂接、第三行与预览可以操作。冷启包含测试工具启动成本|
|edit_us|从原生编辑变化回调到读到目标文字且 Basis 当前无待调度帧的显示回调。未计键盘启动或选词|
|queue_us、update_us、paint_us、input_us|预览松开事件到处理开始、创建详情或本次 flush 返回、观察到布局后再跨一次显示回调。前三段之和约等于输入到显示回调的间隔，非光学时延|
|cancel_us、commit_us、cancel_peak、commit_peak|从边缘识别开始或 Android 按下到显示回调观测复位或移除。包含拖动时间。峰值取显示回调中实际平移与屏宽之比|
|frames|挂载、编辑变化、预览和两次拖动期间的显示回调间隔及前次预算。排除等待测试工具的空闲段。超过预算 1.5 倍计超时。以区间为分母，与 GPU 帧统计分开|
|measures、layouts、draws、paragraphs|标题、预览与编辑框的测量及布局回调，另计标题绘制。iOS 固定框可不触发 intrinsicContentSize 或 sizeThatFits，实测零与漏采分开。Basis 另记段落测量。详情内部、键盘和系统合成工作未包括在内|
|stats、batches|仅 Basis。按 [basis.h](../../platforms/shared/basis.h) 和 [editor.h](../../platforms/shared/editor.h) 的 0–54 字段读取。每次 flush 后记录累计指令、字节和确认基准。两个相邻采样差必须为一次提交或全零，最后一组与统计向量对齐。原生对照不经桥|
|refs|iOS 控制器、第三行、预览按钮及详情内容弱引用。Android 看移除后子视图数，另断言会话、调度、文本、图片、工具栏和编辑器不再持有。无强制 GC|

每个变体按正式十条升序第 5、10、10 项报 p50、p95、p99。预热、正式与连续挂卸三组不混用。连续组逐轮查看堆与保留引用，若持续增长先调查。只允许在同设备与同一采集条件内解释，不据此作跨平台或刷新率承诺。
