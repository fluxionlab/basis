# M-03 S1 编辑、乱序回调与拒收重试

检查点 `c47fdae`。用[普通应用](../../../adaptive-content/run.md)的 article 根，按[冻结输入 N3](../d0/inputs.md)执行，未开启回放专用的业务导出。每个能力分支各冷启一次。N1、N2 的输入与断言保留，N3 每个分支 29 次驱动和一次无后续帧的正常退出。N4 的转屏、换代与未终结退出另计。

## 复跑

准备 [c6 所列 JDK 17 和 API 35 编译依赖](../cycle-6/run.md#复跑)，设置 `BASIS_JAVA_DEPS`。各模拟器命令串行运行。独立克隆在仓内创建，先设好三个只读依赖的绝对路径，见[克隆命令](../../../adaptive-content/run.md#从干净检出复验)。在仓库根依次执行以下命令。

```bash
export PATH="$HOME/.moon/bin:$PATH"
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"
c=docs/interactive-navigation/evidence/cycle-4
d=docs/interactive-navigation/evidence/cycle-6
e=docs/interactive-navigation/evidence/cycle-7
bash scripts/ensure-deps.sh
bash scripts/update-mbti.sh
git diff --exit-code -- '*.mbti'
bash scripts/ci.sh > _build/c7-ci.log 2>&1
python3 "$e/audit.py" _build/c7-ci.log
python3 "$e/mutations.py"
bash "$e/transactions.sh"
bash "$e/jni-n3.sh"
bash "$e/stale.sh"
bash "$c/callbacks.sh"
bash "$c/jni-smoke.sh"
bash "$c/probes.sh" jni
bash "$c/probes.sh" focus
bash "$d/java-check.sh"
bash "$d/dispatch.sh"
bash "$d/retained.sh"
bash "$d/regressions.sh"
```

[本机探测](environment.txt)与[接口更新](interfaces.txt)中三个依赖工作树干净，更新后没有接口差异和未跟踪接口。核对上游 delta 的 RxList.reposition、on_change、显式子作用域和释放、layout 的树诊断、L2 接缝的 UTF-16 与单批约定。本页未创建场景图和指针路由。

## 输入与观察

[MoonBit 输入表](../../../../src/app/navigation_wbtest.mbt)派生 C11、UIKit 和 Android 的步骤。普通点击和手势走各宿主的入口，重复与错序通过原来的事件路径带上捕获的页和事务号。C 的 `editor_back_at` 可以指定原序号，0 表示立即分配，已有 `editor_back` 保留。iOS 同步事件和 Android JNI 的 back 都可带序号，Android 的原 Java 调用方式仍可用。JNI 原生参数新增一个 Int32，Java 和库须同版构建。C 先核对当前页、代数及原序号，在提交回调里也须在保留队列位置前拒绝旧序号。内存宿主把旧序号直接编码到事件头。第一次正常进度 50% 后重送该序号，改带 25%，这样错误接收会在画面和输入计数上显露。

|步骤|独立预期与观测|
|---|---|
|0–4|聚焦 key 3，输入「中🙂文」，选中 UTF-16 [1,3)。两次原生快照不提交。移动到零基位置 3，只改两个框，key 3 的 y 从 96 到 144。滚动 48 后首可见 key 2，行内偏移为 0，新增一个预取行。|
|5–10|以当前输入作预览，再打开抽屉。未开始的进度和确认被消费但不变更视图。事务 1 进度 50%，抽屉下移 160。|
|11–16|旧序号、详情误收、错代、101% 和负进度均不推进输入和确认基准。取消后抽屉复位，保留两层和编辑身份。|
|17–21|迟到提交，以及事务 2 中的旧取消、旧确认均不终结当前页。进度 75% 后抽屉下移 240。|
|22–24|确认关闭时在 apply 内重送提交，并拒收本帧。重入 flush 被拒。输入 18，待处理 1，重试 1，确认基准为 10，作用域 70，零卸载、零反馈，栈与位移保持。下一次驱动排空回调并重试，基准 11，作用域 69，卸载抽屉一次，按能力反馈。再发旧抽屉确认无效。|
|25–29|详情同批开始和取消无下行。同批开始和进度后详情横移 195，下一帧确认，迟到进度无效。最终输入 23，基准 13，累计命令 53、3472 字节，活跃作用域回到开页前 68。两次挂载、两次正常关闭，反馈累计 0 或 2。关根后两次测量均已退役。|

[逐帧原始记录](frames.txt)中 `anchor` 是首可见 key 和行内偏移。`edit` 是未滚动 y、key、绑定 tag、作用域与布局节点各自的槽位和代数、版本、选区、组合范围、焦点、长度与全部 UTF-16 码元。平台在每步核对真实输入控件及其顺序、选择范围和文本与业务快照一致，另核对模态层级、目标和焦点请求。iOS 有选区时按绑定顺序核对实际输入框，保留 N1/N2 对全部子视图的检查。`row` 是原首行的 13 项诊断。`work` 为原有 0–58 号统计，含已尝试的命令、字节以及已确认的提交基准。拒帧会增加命令和字节，保留已显示栈的身份。`native` 依次记录题头测量、列表框写入、行值安装、返回仲裁。平台另列控件测量、排版、编辑仲裁和快照数。Android 输入经 InputConnection，iOS 经 UITextInput。N3 的系统触觉用两种能力下反馈入口的实测调用次数比较，物理反馈另行实测。

## 判定与反例

- [比较器](../../../../scripts/check-navigation.py)从协议解析结果核对实际事件、命令与测试发现，用冻结规则逐步断言显示、所有权和工作量。[五次计时](audit.txt)含协议发现，不含构建及宿主回放。native、js、wasm-gc、C11、UIKit 的每条中位数依次为 4.713、4.697、4.773、4.569、5.232 毫秒。各路 124 条共同观测按组、能力和步骤核对，除宿主计数外逐字相同，宿主计数独立断言。另有三后端和 C11 各 15 条换代回归。五路合计 680/0/0，其中 N3 300/0/0。
- 在统一门禁的新故障注入外，额外[单项扰动](mutations.txt)改变某一帧的 UTF-16 码元、身份、焦点、版本、事务、队列、作用域、排版或仲裁等 24 项，均在预期断言处失败，恢复后通过。
- [提交期交错](transactions.txt)将编辑、移动、滚动和打开合到同一批。详情和抽屉分别做首次接受或连续两次拒收，提交中直接回调或先复制再排入，分别插入重复的开始、进度、取消、确认。每后端 32 项，校验拒收前后的基准、作用域、原控件、锚点、卸载和清理。最初探针使用旧范围语法，改为 `0..<4` 后执行。另修正输出中多写的转义符，重新核对 32 项计数。[上圈提交期打开按钮](callbacks.txt)各后端另有 8 项。
- [桌面 JNI N3](jni-n3.txt)使用本次 article 归档、JDK 的 JNI 头和 `-Xcheck:jni`，包含旧序号、跳号、合法下一序号及拒收期间的重送。核对传给 Java 的真实数据和反馈，关根后会话为 0。[旧 JNI 回放](jni-smoke.txt)、[JNI 变异](jni-mutation.txt)、[Java 测试发现](java-discovery.txt)与[返回分支诊断](dispatch.txt)分别核验桥接、错误抽屉号和编译路径。
- [原生传输层反例](stale.txt)在独立副本中分别允许 C 把旧序号当下一条、让 JNI 忽略当前已消费的序号。两处均在重送时被拒，恢复后同一路径走到退出。首版 JNI 变异按固定序号注入，同数值也在更早的跳号检查中出现，提前被拒。改用「传入序号等于宿主最后序号」的关系重新定位到步骤 11。
- [普通界面上的旧反例](retained.txt)中，先排入打开抽屉再收到详情手势的六种情况都能恢复操作，两档键盘遮挡下关闭项可用，原编辑焦点保留。重新引入覆盖时不清除活动号、忽略键盘高度，分别在相应 XCTest 断言处退出 65。[改错焦点目标](focus-mutation.txt)在恢复详情的目标断言退出 65。[c6 变异复跑](regressions.txt)删除物理触觉入口在产物检查失败，错用识别器、恰好半程提交和去掉方向检查分别在原行为断言退出 65。

[统一门禁](gates.txt)执行于 13:28:06 至 13:41:34，退出 0，零警告。三后端各 98 项，iOS 29 + 3 + 9 + 9 项。ABI 和 JNI 声明、实际编译符号、事件与命令分类、测试发现均在本次运行检查。255 个故障注入被拒，含 N3 在内存、C11、iOS 三路各 7 个。

## Q-10 仍须实测

|环境|命令与预期|
|---|---|
|Linux 与远程 macOS 作业|按[固定工具链](../../../../.github/workflows/ci.yml)执行 Linux `bash scripts/ci.sh` 和 macOS `BASIS_IOS=required bash scripts/ci.sh`。三后端每路 98 项。C11 与三后端的 N3 各 60 条，macOS 另需实际运行 50 项 XCTest，包括 article 的 3 项和 124 条共同观测。|
|Android 平台|本机无 SDK、NDK、Gradle 和 adb。在 API 35 已连接模拟器或设备和指定工具链上执行 `BASIS_ANDROID=required bash scripts/ci.sh`。实际构建双 ABI 的库并运行设备对应版本，articleTest 3 项、editorTest 25 项，普通手势六组，N1/N2/N3 分别 28、36、60 条。N3 须在实际 EditText 经 InputConnection 输入，取消后保留原控件和 [1,3) 选区，重试只关闭一层，退出清理归零。桌面 JNI 和 javac 不覆盖 Views。|
|双端真机|按[c6 移交表](../cycle-6/run.md#门禁与分级移交)验证真实预测及常规返回、系统读屏、触觉和堆持有。另在普通 article 编辑第三行「中🙂文」，选中表情，预览并打开抽屉。两层各试半程取消和有效关闭，输入内容、焦点、选择范围不丢失，辅助焦点依次返回打开项和预览，物理触觉按设备能力与系统设置核对。拒收和重排由固定回放驱动。|
