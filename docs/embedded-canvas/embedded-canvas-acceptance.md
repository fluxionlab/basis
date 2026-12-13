# embedded-canvas 验收记录

## 未闭合缺陷

c4 **不接受** M-02 S1。固定 E1、E2 及原有门禁通过。白板丢失背板时，Android 已开始的触摸流可能没有终结。违反核心目标 2、要求 1、2、4 的恢复与输入约束和「捕获残留」零容忍，属本步新增的阻塞问题。M-02 保持开放，进度 0/2，R-03 待复验。没有编号取舍。本机缺失的环境和设备按 [Q-10 待验](evidence/cycle-4/README.md#q-10-待验)移交，不能据此豁免已复现的失败。

## 根因与范围

**EC-C4-01，状态模型缺维度·platforms/android，B 类新增，阻塞。** 在白板添加红块并确认，D7(56,64) 后发 LOST，在恢复 tick 前发 Up 或 Cancel。触摸返回 false，Java 触点记录、路由指针与捕获各剩 1，抑制父级的最后请求仍为 true。重新呈现后同号 Down 返回 -1，预期为 7。空白 D7(140,64) 无捕获，也残留指针且不能重按。最小轨迹、字节码和实测见[独立探针](evidence/cycle-4/accept4-probes.txt)。

- [Host.boardAction](../../platforms/android/app/src/main/java/lab/fluxion/basis/CounterActivity.java#L492) 接受 LOST 并置空 image。[Chart.onTouchEvent](../../platforms/android/app/src/main/java/lab/fluxion/basis/Chart.java#L147) 以位图存在为处理任何事件的前提，在读取 action 前已返回。帧恢复只补图，不重发终结。两条触摸终结路径都经过这一判断，ACTION_POINTER_UP 与 ACTION_UP 同分支。图表无单独 LOST，解绑与失效代数另有关闭和迟到输入规则，不能当作存活画布的表面丢失。此处只涉及已接入的单指。直接发送 LOST 与 E2 一样通过受支持的宿主动作，未假定系统自动触发。
- 基线 b883f56 无画布入口。c1 的旧展示命中和 IN-C6-04 的返回事件都不涉及背板持有，无同因复发。原门禁及最接近的 E2 在两次 Up 之后才丢失，桌面传输脚本直接调用 chartInput。回放判定器能检查指针和捕获，原输入缺少终结与丢失交错。将未丢失、已丢失待恢复、已恢复与触及红块或空白、Up 或 Cancel 交叉。用[桌面分支探针](evidence/cycle-4/accept4-loss.sh)执行未改的 Java 触摸与丢失方法、JNI 及真实归档。框架替身提供输入与位图状态，替代帧调度、呈现并记录拦截请求，未实跑 Android 系统分派、滚动或绘制。4/12 组失败，集中在待恢复窗口，其余 8 组均可重按。字节码也直接证明该窗口跳过全部事件。三后端 [Memory](evidence/cycle-4/accept4-edge.mbt.txt) 与 [UIKit](evidence/cycle-4/accept4-ios.sh) 对应输入各 12/12 成功。补救须覆盖表面状态与输入寿命的组合，验证回调当场清理及恢复后可操作。

c3 所定预期的核对见[独立门禁](evidence/cycle-4/accept4-gates.txt)和[探针](evidence/cycle-4/accept4-probes.txt)。

1. **命中。** 普通根的双画布同页操作与两段连续 E2 对齐，P 保持 80，R 和 B 左边分别到 48、176。独立增加六种叠放次序、重复添加、边界拖动、撤销重加和四种密度，三后端各 360 帧、35,303,220 个像素一致。临时改用工具号决定层叠顺序时，固定 E2 仍通过，新增探针在 G、B、R 的 (64,64) 像素拒绝，恢复即通过。没有发现当前树的排序错误。
2. **未命中。固定旅程通过，恢复时出现指针残留。** Memory、C11 的 40 条记录及各 2,785,280 像素与参考相符。iOS 两块背板共 25,067,520 个像素通过，13 帧 12 批，图表只更新两次。相交与分离裁剪、缩放和丢失恢复均正确。第 10 帧零指令清除呈现，第 11 帧零提交。固定退出无残留。EC-C4-01 中终结后仍有指针和捕获，不能放行。
3. **原门禁及资格化命中。** 同一产品检查点 41f807b 在仓内独立克隆，三后端各 108 项，iOS 五组 53 项。8 个根、17 种操作、7 种指针事件、五个白板动作、归档 10 个导出与 6 个回调及 JNI 的 21 个方法与 6 个回调均能核对。E1、尺度 64、历史命中与滚动边界无退化。取消恢复的变体被实际缺行拒绝，漏清、重复混合、交集漏写均被拒，模拟器串行复验。Android 三项编译发现通过。Android 设备、Linux、双端真机无法判断，未计通过。

## 下一步要达成的结果

M-02 S1 同一步修订，暂不进入 S2。预计工作者 25 分钟，验收 18 分钟。原因限于新增白板路径的可复现交错，冻结方案与进度口径仍成立。

1. 已开始的触摸无论背板是否可用，Up 和 Cancel 都有唯一终结。触及图元和空白均核对未丢失、丢失待恢复、已恢复。回调结束时该指的宿主记录、路由和捕获清零，最后一指解除父级抑制，不等 tick。恢复后同号可重新按下，旧代、重复和迟到输入无效。
2. 按已注册的输入与表面失效入口核对同类范围。保留 EC-C4-01 的红绿对照和自动回归，覆盖实际 Android 触摸入口和可用宿主。在本机区分 JVM 分支证据和设备行为，缺项交 Q-10。可检出跳过终结，未知或缺项失败。
3. 原 E1、E2 的同页独立操作、损伤与全绘像素、恢复与清理保持成立，统一门禁无退化。

## 门禁

按[复验命令](evidence/cycle-4/README.md)设原仓 e、三个依赖和 BASIS_JAVA_DEPS。执行 ensure-deps、update-mbti、接口差异核对和 `bash scripts/ci.sh`。在 compile-android、desktop-jni 之后运行 `bash "$e/accept4-loss.sh"`，当前退出 1 并报 4/12，修订后应绿。三后端的扩展检查在临时副本将 `$e/accept4-edge.mbt.txt` 放为 `src/app/edge_wbtest.mbt`，分别执行 `moon test --target <后端> ./src/app/edge_wbtest.mbt -v`。在统一门禁及其它模拟器验证结束后单独执行 `bash "$e/accept4-ios.sh"`。保留既有有效证据，复跑受影响的判定和失败传播路径。

## 工作者提案

M-02 S1，产品检查点 `41f807b`，投入约 36 分钟。按 c3 的验收结果，M-02 的通过步数仍为 0/2。本轮提交 S1 及 R-03 的[复验材料](evidence/cycle-4/README.md)，由验收者判定。S2 的多指、接管和语义动作尚待实现，里程碑保持开放。

1. 图表和白板共用[普通应用](run.md)的滚动页，独立持有场景、路由和背板。每次确认同批提交一张或两张画布，任一拒收保持原展示。两段 E2 在一次挂载连续回放。P 固定在 80，R 从 40 拖到 48，B 从 64 拖到 176。翻倍尺度后丢弃单张背板，只对白板全绘恢复。三次撤销后静止，再加 R 回到 40。另有[双捕获和拒收边界](../../src/app/canvas_boundary_wbtest.mbt)检查同号指针分流、旧展示命中、整批恢复和带捕获退出。
2. [Memory](evidence/cycle-4/memory.txt) 与 [C11](evidence/cycle-4/roundtrip.txt) 各核对 E2 的 40 条记录及 2,785,280 像素。[iOS](evidence/cycle-4/ios.txt) 在 3 倍与 6 倍尺度逐帧对照 25,067,520 像素。13 帧共 12 批，图表只参与首挂和缩放。第 4 帧合并损伤及相交子矩形等价，第 5 帧有两块分离损伤。第 10 帧无指令仍清空呈现，下一帧零提交。关根后清洁。漏清、重复混合、交集漏写等[实现负例](evidence/cycle-4/negative.txt)与 [iOS 实测](evidence/cycle-4/negative-ios.txt)命中目标断言后还原通过。
3. [统一门禁](evidence/cycle-4/gates.txt)及[产物普查](evidence/cycle-4/coverage.txt)核对 8 个业务根、17 种图形操作、指针事件、五个白板操作、双端注册、归档与 JNI 符号、声明与发现、缺项拒绝和失败传播。三后端各 108/108，iOS 五组共 53 项，306 个故障受拒。E1 及旧边界用例见[回归](evidence/cycle-4/prior.txt)和[滚动、重按、终结、裁剪](evidence/cycle-4/prior-ios.txt)。[Android 编译发现](evidence/cycle-4/android.txt)三项，另实跑 macOS JVM 的[桥接与退出](evidence/cycle-4/desktop-jni.txt)及[负例](evidence/cycle-4/negative-jni.txt)。缺 Android SDK、NDK、Gradle 及设备。Android 设备、Linux 和双端真机均未实测，按[分级约定](evidence/cycle-4/README.md#q-10-待验)交 Q-10。

自查复跑 c2 尺度 64 时，整张物理位图在 JS 触发[数组越界](evidence/cycle-4/size-red.txt)。查两块画布及其重建、调整、恢复的内存分配，统一用不可变像素行共享和按需复制，保持物理分辨率。同一[极限与行隔离测试](evidence/cycle-4/size-green.txt)在三后端转绿。原生位图不走 JS 数组分配，C11 固定旅程只按实际使用的尺度分配。历史 K1 故障仍要求独立检查拒绝丢失的恢复记录。首次平台负例与嵌套 CI 共用模拟器导致两组中断，[运行日志](evidence/cycle-4/simulator-retry.txt)实证窗口测试载入了画布页面，中断不计通过，分开复跑。

无向主 agent 提问、决定修订、编号取舍、复评或换量提案。若 S1 获接受，建议按计划进入 M-02 S2，按固定 E3 的不同终结次序、父级接管、局部卸载、迟到输入和触摸与辅助操作等价性验证 R-04，回归 E1、E2。预计工作者 65 分钟、验收 22 分钟。
