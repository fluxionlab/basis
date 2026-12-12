# M-02 S3 · 动态字号和多样式标题

产品检查点 `b254dda`，故障夹具检查点 `0ef442d`，本地 `codex/basis-integration`。版本与 delta、layout、locus 实际提交顺序见[环境](environment.txt)。本机使用 Xcode 27.2、iPhone 18 Pro 模拟器和 JDK 17。以下为复跑命令。桌面 JNI 与额外故障检查使用产品检查点的编辑器归档及日志，之后只补齐了隔离夹具。

```bash
export PATH="$HOME/.moon/bin:$PATH"
export TMPDIR="$PWD/_build/tmp" BASIS_JAVA_DEPS="$PWD/_build/android-source-check"
bash scripts/update-mbti.sh
git diff -- 'src/**/*.mbti'
# 记录产品检查点后
bash scripts/ci.sh
bash docs/adaptive-content/evidence/cycle-5/jni.sh
python3 docs/adaptive-content/evidence/cycle-5/qualify.py
bash docs/adaptive-content/evidence/cycle-3/qualify.sh
sed -e 's/== 17/== 18/' -e 's|17/17|18/18|' docs/adaptive-content/evidence/cycle-4/check-order.py | python3 -u -
```

独立复验在主仓 `_build` 内新克隆，沿用[上圈环境](../cycle-4/run.md)将三个上游与 Java 目录都设为主仓的绝对路径。在新克隆内建 `_build/tmp`，以此处作为 TMPDIR，运行 `bash scripts/ensure-deps.sh`。复验直接运行 CI 和本圈后四条命令，避免把 BASIS_JAVA_DEPS 改指空目录。

[接口生成](mbti.txt)仅变更 app。新增 `article`、`RichTitle`、`TitleRun`、`App::title_runs`、`FontScale(Int32)`，`document_toolbar` 增加可选标题。旧纯文本模式 6 与图文模式 7 使用同一 `adaptive` 业务根、布局树、窗口、编辑器、提交路径和原生控件。模式由测试入口选择，普通样例安装按 S7 计划。检查全部导出、借用和源声明。新增 `basis_rich_shape` 为归档内的同步回调，两个引用均显式借用。C11 和 JNI 将紧凑样式数据逐字段解出，Java 数组与 NSString 都是宿主副本，无指针留存。

## 样本与计数

- [输入表和冷解](../../../../src/app/adaptive_wbtest.mbt)中的 a3 经 `editor-journey.py` 编译为 C11、XCTest、Android 设备同源输入。首次 1 倍，1.25 倍拒收，下一帧无输入重试，回到 1 倍，重复输入，空闲，业务 129 摘除工具区并清空编辑列。逐帧比较可见位置、行数、展示字号、基准、提交、工作量和池持有。拒收保留 16 点及旧标题，重试才采用 20 点。输入重复时只有输入序号变化。根销毁不送下一帧。本页未创建场景、指针路由、图片任务。
- 每次标题塑形传递从第 0 个 UTF-16 单元连续覆盖全文的半开区间。单行支持 1 至 255 个单元和至多 32 个区间。每段为起、止、字号、粗体四个无符号字节，扩展到 C 时使用 Int32。无效区间、长度、越界、代理对中间断开、重叠、空洞、换行与字号在 MoonBit 测试中被拒。C11 另用真实运行时分配的 String 与 Bytes 直接调用同一个桩，逐字段损坏以及断对、坏字号和 1..132 字节非本例长度均在进宿主前被拒，复原后有且仅有一次测量与释放。空或非法测量不发布，重新失效后可恢复。
- A3 以序号 13 传递千分比（500..4000），拓扑仍为已有的 Toolbar。无标题为 16 字节，A2 为 56 字节，A3 为 64 字节，末两字是当前布局采纳 ID 和千分比。App 按最终输入使测量失效，重试直接使用候选。原生先验池内引用与字号再应用。沿用编译器定义和 Clang AST 检查 13 个事件与 5 个命令。A2 覆盖九个原有工具事件，A3 单独核对新增位 8192 的正常和非法事件、旧代、错误 tag、无效负载及越界，损坏命令与错过重试均为负例。XCTest 继续对编译方法和报告，注册测试核对当前标题、预览及编辑控件类。Android 继续用强制作业核对设备报告和 DEX 注册，增加 `WindowTest.articleTitle`、`WindowTest.systemFontScale`。所有权按实际 javac 字段和调用点检查，新增标题到 StaticLayout 的单向引用，只认直接构造且参数为标量的 RelativeSizeSpan 和 StyleSpan。把后者换成宿主本身会失败。
- [三后端、C11 和 UIKit 原始观测](frames.txt)中 `work` 沿用 A2 的输入序号、文本/标题色/背景/按压订阅、求解、缓存命中、visited_nodes、确认变化框、尝试提交指令数与字节、Clear 次数、活跃作用域/效果/边/布局节点、待调度与排队事件。`pool` 为实际测量计数、布局树退役计数、仍有持有者的对象数。拒收时为 4、2、3，含两份新测量和旧展示。重试后为 4、2、2。局部退出为 6、6、0。`native` 为平台测量、排版、同步编辑输入长度判断。内存和 C11 按应用列与行框的次数计中项。UIKit 统计尺寸查询、layoutSubviews，Android 统计 onMeasure/onLayout。字号确认时 16 个编辑框内部排版，拒收、重复和空闲不变。S4 另分列采纳、绘制和编辑排版并验证在途使用。
- 固定 24×24 树使用实际 layout 的根、包装、文本和同尺寸对齐兄弟。每轮在新建树求同输入，逐个比较全部 LayoutFrame，包括基线和框。两个变更各只复测目标一次，三次纵差为 4、−4、4。每轮再空求解要求全部 SolverStats 为零且没有补丁。图文页每帧另与 32 行非窗口化冷解对照。
- UIKit 用 HelveticaNeue 和 HelveticaNeue-Bold 请求字体。检查 NSAttributedString 实际区间与字号，再逐个读 CTLine 的 CTRun、字形及 UTF-16 范围。实际为 HelveticaNeue、PingFangSC-Semibold、AppleColorEmoji。末两单元一枚字形。核对真实图层像素在拒收、重试与恢复时的相等关系，以及读序与字段的文字、可见性和行高。独立切换 UIKit 的字号 trait，按 UIFontMetrics 的 body 倍率取千分比。XXXL 对应 21.008 点，L 对应 16 点，最大辅助字号另查增高和边界。Android 沿用 Activity 配置通知，取 Configuration.fontScale 乘千，乘屏幕密度转物理像素，标题区间做相对字号与字重。设备测试以采纳 StaticLayout 的同一文字、区间和有效画笔经 TextRunShaper 对照同字重拉丁字体，查实际字形、行尾、标题和系统编辑字号、布局与读序。

## 同类回归和判错能力

1. [大字号红例](large-red.txt)从 4 倍字号和 96 点高的测量复现 48 点框遮挡。实际字号变动同时影响工具区与列表，二者使用同一最小高度。超过 1.5 倍时将每行和工具区最低高度调至两倍基础字号，原生视口限高仍生效。沿用窗口原有尺寸供给、锚定和共边，不对未变的供给重新调用尺寸回调。新增重连和恢复检查，另在 UIKit 测最大辅助字号。A1、A2 和普通无样式窗口不启用此最低值。
2. [换池红例](retirement-red.txt)从局部摘除后直接重连复现旧池未清。核对活跃标题、已摘除但未计算、已确认摘除和根直接销毁。重连时只重建已有文本节点，统一在退出旧池前排空待退役。纯按钮路径原先已排空，常规编辑不持有段落。根销毁沿已有 `App::dispose` 清理。旧池引用和绘制交错仍由 A4 复验。
3. [提交期红例](callback-red.txt)在真实 C11 apply 回调里投递尚在屏幕上的标题字号，原先因逻辑节点已经摘除而无法排空。字号现在和原有九个工具事件共用确认前来源，已摘除的事件仍能结清序号，消费时无目标就不写入。增加摘除期间发送、下一次空闲无提交以及摘除后拒绝的新回归。以上三项均是本次新增富文本路径开发中的问题，任务基线没有这些事件和标题。绿例见[本步观测](frames.txt)与 [G](gates.txt)。
4. [额外故障检查](qualify.py)改动真实输出，内存 7 项、C11 6 项、UIKit 8 项，均命中预期拒绝，复原后各运行 5 次取中位，见[日志](qualify.txt)。与 CI 中的故障注入分开统计。
5. [首次 G 失败](fixture-red.txt)是在 C11 判定器读取归档对应的目标文件时发现隔离目录缺失该文件，尚未检验损坏的日志。检查所有调用点，正式 runner 先编译同一份 generated.o 再核对归档，只有本圈新加的两处 C11 负例在隔离目录调用同一判定器。两处都随日志带入该目标文件，结束即移除，未放宽 nm 和内容断言。[隔离复跑](isolated.txt)核对 3 条内存、2 条 C11 和 3 条 UIKit 损坏日志全部命中目标，详见 scripts/test-host-failures.sh 第 67–87、417–425 行。完整 G 另有 1 条样式区间持有宿主的 Java 负例。
6. 在上圈 JNI 复核脚本的内存副本中将入口总数 17 改为 18，覆盖这次新添的 fontScale 以及签名改变的 measure、applyEditors。按 javac 头、javap 声明及符号名派生，缺依赖、绝对路径、强制缺 SDK、默认路径四种配置各 23 项，共 [92 项](order.txt) 均在原型、回调或符号检查处被拒。原声明恢复后仍会查 SDK 和宿主引用。[普通根和所有权复查](owners.txt)覆盖 6 个额外变体，正常编译的 16 个类、29 个引用字段和 11 个捕获无违规。

## 本步门禁

[完整 G 摘录](gates.txt)取自 0ef442d 上的 `bash scripts/ci.sh`，继承主仓绝对路径 BASIS_JAVA_DEPS，退出 0，零警告。对照 [c4 故障名称和出现次数](../cycle-4/gates.txt) 核对 121 项保留、9 项新增，合计 130 项命中预期目标。三个后端各 80 项，XCTest 21、9、9 项。[逐帧日志](frames.txt)按 native、js、wasm-gc、C11、UIKit 的顺序摘录，五份 A1、A2、A3 各有 12、19、8 条，含关根。三组均无失败或未知。

## 分级移交

[桌面 JNI](jni.sh)按两个修改过的回调签名调整旧探针的编译副本，运行实际编辑器导出库，使用 javac 头和 `-Xcheck:jni`，见[结果](java.txt)。额外编译 ROOT=1、2 下的 androidTest 与应用。没有实例化 Android Views。本机缺 Android SDK、NDK、Gradle、adb 和设备。Q-10 在 API 35 模拟器、NDK 27.2.12479018、JDK 17、Gradle 8.9 运行 `BASIS_ANDROID=required bash scripts/ci.sh`，预期双 ABI 构建、加载、完整设备测试，A1、A2、A3 分别 12、19、8 条通过，未知与失败为零。按 .github/workflows/ci.yml 补远程 Linux 和 macOS。双端真机还需改系统字号、检查无截断和实际 VoiceOver、TalkBack 朗读与焦点。真机、Android 设备与远程作业未计入本机已测。
