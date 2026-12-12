# S5 图文页插图与窗口锚点

产品检查点 d99ffc5，补齐同帧卸载 e40f6cf。以[固定 A5](../d1/inputs.md)对照 16 帧与关闭。A6 的完整交错和 S7 的普通入口仍待交验。

## 复跑

在仓库根执行。干净克隆及绝对依赖路径沿用[前圈说明](../cycle-4/run.md)，本机[工具和依赖](environment.txt)中无 Android 设备工具链。BASIS_JAVA_DEPS 指向已有 JDK 17 和 API 35 编译依赖目录。完整门禁后再串行使用模拟器。

```bash
export PATH="$HOME/.moon/bin:$PATH"
export BASIS_JAVA_DEPS="$PWD/_build/android-source-check"
D=docs/adaptive-content/evidence/cycle-7
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"
bash scripts/update-mbti.sh
git diff -- '*.mbti'
( date; bash scripts/ci.sh; rc=$?; date; echo "ci exit $rc"; exit "$rc" ) >_build/s5.log 2>&1
python3 "$D/cross.py" _build/s5.log
moon test --target native src/app/adaptive_wbtest.mbt -f 'A5 picture*' -v
bash docs/adaptive-content/evidence/cycle-6/c11.sh
bash "$D/jni.sh"
python3 "$D/reports.py"
python3 "$D/qualify.py"
bash "$D/ios-faults.sh"
```

[接口生成记录](mbti.txt)仅增加 EditorEvent.Request 和 Decoded。反射和 Clang AST 按 15 个编辑事件、6 个编辑命令对账，已有归档导出不变。图片像素归宿主持有。JNI 增加 Native.picture，提交末尾可附一个 14 单元的图片记录，共用一次确认，未携带图片时保留原格式。

## 样本、参照和观测

源序列是 src/app/adaptive_wbtest.mbt 的 a5，scripts/editor-journey.py 生成 C、XCTest、Android 回放和相同图片数据。坏数据只保留 PNG 前四字节，甲为红色 80×64、乙为蓝色 80×88，1 像素对应 1 个逻辑单位。两端分别复制独立 NSData 或 byte[]，在工作线程用 ImageIO 立即解码或 BitmapFactory 解码，经所属主队列或 Handler 回送。受控回放暂扣真实结果，按指定帧在 UI 线程交付。测试替身只控制交付与拒收，不替代解码。平台持有原图、拒收候选和展示视图的时段分别核对。UIKit 检查图层的实际 RGBA、图片对象、灰色占位、标题与实际字段、可访问元素数组和顺序。Android 设备用例检查 Canvas 上的像素、Bitmap 身份、TraversalAfter 和隐藏标记。

[五路帧记录](frames.txt)取自同一次 G。scripts/check-adaptive.py 的 picture_reference 用 32 行全量坐标构造参照，独立跟踪目标和已确认状态。每行 48，插图高度叠加在首行。窗口高 715，首屏 y=95，宽 390。候选位移按锚点前的高度差计算，限制在 0 到内容高减 715。逐帧对比已确认内容、行范围与保留、命令字节及累计工作，求解器命中和访问是该固定输入上的回归数。逐帧检查编辑文字和实际位置，关根后不送下一帧。

|帧|观测|
|---|---|
|0–3|初挂富标题和 16 行。请求 5 展示 80×40。截断失败后保持空图和固定尺寸，发 6 仍保持，后两次没有下行。|
|4–5|甲 6 出现，编辑框上沿移到 64。请求 7 恢复占位，旧图从展示撤下。|
|6–8|单独确认原生滚动 98，首行保留但插图隐藏。拒收时目标 7、展示 0、高 40、偏移 98、基准 5。重试后展示 7、高 88、偏移 146、基准 6。两次第一可见行均为 key 2，顶边 −10。重试不增加输入、读取与求解，候选只发布一次。|
|9–11|回顶查看乙。顶端发 8 回到 40 后再变 88，偏移一直为 0。读屏顺序为标题、预览、插图、可见编辑框。|
|12–14|滚至上界 909，首个 key 18、顶边 −5。行 1 和图片视图退出，继续持有已确认的乙。回顶行标记已变，复用编辑控件，与离屏前为同一张图。空闲无新下行与排版。|
|15、关闭|局部撤下后图片、编辑行、标题池均清，父作用域无子项。随后关根，并核对会话、弱引用或 is_drained。无场景或指针路由实例。|

- image 的六列依次为未完成请求、目标图片编号、已展示编号、已确认高度、有无挂接、是否可见。编号 0 表示无图。anchor 为已确认偏移、第一可见 key、顶边相对位置。rows 含预取行。base 为确认基准，calls 为当帧下行次数。
- work 沿用[前圈 18 列](../cycle-6/run.md)，依次为输入、文本读取、标题色、背景、按压、求解、命中、访问、变化框、指令、字节、清空、作用域、效果、依赖边、布局节点、待调度与排队。native 为测量、排版和同步判定，UIKit 在系统字段的尺寸测量与布局入口累计，Android 设备统计 onMeasure 和 onLayout，内存和 C11 只有第二列累计已应用框。宿主实际编辑计数与本文档逻辑工作分开对照。

## 边界、复现与同类

1. [独立摘头和直接关根](header-red.txt)。新增 A5 picture releases 回归中，仅撤标题后下一 tick 失败，直接关根后目标编号仍为 5。窗口原来只按行解绑，未覆盖标题先离开及关根不再求解。现明确清理逻辑插图并释放相关布局节点。带行卸载、仅撤标题、直接关根均覆盖，离屏时保留已确认业务图片，不能一概清空。相同测试[复跑](header-green.txt)。
2. [视图弱引用](ios-weak-red.txt)。UIKit 旧图片视图已清图，但同一自动释放池内弱引用仍非空。现在摘除当帧查 superview 和 image 均为空，离开该池后原有弱引用消失断言仍须成立，随后重绑的业务图片身份不变。实际 XCTest 与[恢复重跑](ios-faults.txt)均保留此条件。
3. [同帧完成与卸载](coalesced-red.txt)。在 d99ffc5 隔离工程加入 testArticleCoalescedClear，真实解码早于第一张插图帧，同帧移除，目标编号已为 0，仍持有 80×64 的 stagedImage。两端原先只在安装插图指令时释放候选，合并后没有相应指令。e40f6cf 在成功 flush 后清候选，保留拒收重试需要的对象。[同一用例复跑](coalesced-green.txt)和完整 G 核对，Android 也有对应设备回归。核对了新请求撤销候选、拒收、确认、离屏保留、解绑与销毁路径。内存和 C11 只持编号，平台两端才持像素，未找到另一组异步图像服务。历史 FR-02 的首次挂接来源和 A4 的提交候选登记均有独立测试，未涉及无图片指令时残留独立像素的路径。

## 自查与交接

[初次执行](before.txt)从 d99ffc5 起跑，当时的编辑器 23 项通过，不能检测未曾发布的候选在同帧卸载后残留。加入独立回归并改动两端代码后重跑 G。以下交验以 e40f6cf 的门禁为准。


- [判定器反例](qualify.txt)用 [qualify.py](qualify.py) 修改实际回放副本，内存、C11、UIKit 各 22 次。错尺寸、过早展示、丢失锚点、误计排版、错误读序可见性、线程计数或缺少退出均应被拒，每路还原后跑五次取中位。另用[隔离 UIKit 代码变体](ios-faults.sh)在模拟器清空图层或重复插入读屏元素，分别在像素和顺序断言失败。把实际解码移到主队列时，图片用例仍通过，K3 读取真实回放的 worker=0、ui=4 并拒绝。恢复后 worker=4、ui=4，XCTest 与判定器都通过，见[结果](ios-faults.txt)。
- [C11 插桩](c11.txt)用 ASan、UBSan 核对宿主与回放，链接的 MoonBit 归档内部未插桩。[桌面 JNI](java.txt)用 javac 编译平台与测试，四项 JUnit，A1–A5 各 32 轮，A5 共 512 次 tick，核对末尾记录、拒收、偏移、绑定和关根。[XML 反例](reports.txt)用 javap 的 20 个测试签名合成报告，分别删除、重复、改名、跳过或失败两个新测试，再恢复。只验证判定器。
- 本机缺 Android SDK、NDK、Gradle、adb 和设备。Q-10 依 .github/workflows/ci.yml 用 JDK 17、API 35、NDK 27.2.12479018、Gradle 8.9 及设备执行 `BASIS_ANDROID=required bash scripts/ci.sh`。核对两种 ABI 的构建与所用 ABI 实际装载、WindowTest.articlePictures 及 articleCoalescedClear 的真实图像、交付、顺序、锚点与释放，A1–5 分别 12、19、8、11、17 项无失败与未知。远程 Linux、macOS 门禁及双端真机的系统字号、转屏与读屏另验，均未计入本机实测。

[本轮完整门禁](gates.txt)于 2026-12-13 05:51:16 至 05:59:42 CST 执行，退出 0，零警告。三后端各 84 项，XCTest 为 24、9、9 项。按名称与频次比较，原有 140 项与新增 10 项故障均被拒。[横向对账](cross.txt)逐组比较 Native、JS、Wasm-GC、C11 和 UIKit 的每一步，在 native= 前各字段相同，分别 11、18、7、10、16 帧。关闭与各平台特有工作量由各组判定器另查。
