# M-02 S2 多指、父级和辅助操作

产品与统一门禁检查点 `85e4b62`。本轮按 [E3 a–e](../../reference/replay.md#e3) 交验 R-04，同时保留 [E1、E2](../cycle-4/README.md) 和 [丢失窗口](../cycle-5/README.md) 的判别条件。

## 复验顺序

从 c4 [干净克隆准备](../cycle-4/README.md#复验) 取三个依赖的绝对路径、BASIS_JAVA_DEPS 和 TMPDIR。在本仓下新建的克隆根执行，e 指向包含本目录的绝对路径。要求退出 0，故障脚本内还须分别命中预期断言。统一门禁连同末尾故障注入全部退出后，串行运行模拟器验证。

```bash
export PATH="$HOME/.moon/bin:$PATH"
e="$PWD/docs/embedded-canvas/evidence/cycle-6"
c=docs/embedded-canvas/evidence/cycle-4
prev=docs/embedded-canvas/evidence/cycle-5
bash scripts/ensure-deps.sh
bash scripts/update-mbti.sh
git diff --exit-code -- '*.mbti'
bash scripts/test-native-host-gate.sh
bash scripts/ci.sh
bash docs/embedded-canvas/evidence/cycle-3/compile-android.sh
bash "$e/legacy.sh" coverage
bash "$e/ownership.sh"
bash "$e/qualify.sh"
bash "$e/registrations.sh"
bash "$prev/population.sh"
bash "$e/legacy.sh" desktop-jni loss contact accept5-id qualify qualify-jni
bash "$e/compare-touch.sh"
bash "$e/negative-android.sh"
bash "$prev/edge.sh"
bash "$c/measure.sh"
bash "$c/qualify.sh"
bash "$e/legacy.sh" prior
bash "$e/negative-ios.sh"
bash "$prev/accept5-uikit.sh"
bash "$c/accept4-ios.sh"
bash "$c/qualify-ios.sh" board
bash "$c/qualify-ios.sh" prior
```

[环境和起点](environment.txt)、[接口生成](mbti.txt)、[编译及成本](coverage.txt)和[完整门禁](gates.txt)。另在同检查点干净克隆执行依赖准备、接口核对、分派自测、[Memory 与 C11 单独回放](replay.sh)和 Android 编译，[输出](dispatch.txt)与工作目录的全部 CanvasE 行逐行相同。独立验收按以上顺序在干净克隆跑一次完整门禁即可。额外脚本只改临时副本。旧探针由 [legacy.sh](legacy.sh) 在副本中补入 Q 的独立冷绘、MotionEvent 旗标和实际新增的 E3 条目，旧版代码回切需要保留 Git 历史。

## 对照方法

[固定输入表](../../../../src/app/canvas_wbtest.mbt)生成两端和 C11 的输入。预期值由[判定器](../../../../scripts/check-canvas.py)按独立集合、预期几何和编码产生。先按上游绘制与指针声明、C 枚举与真实编译产物核对，再逐行查[结构帧](memory.txt)、[归档 wire](roundtrip.txt)与 [UIKit](ios.txt)。C11 核实实际代数后只对输出代数归一。E1 的 23 行和 E2 的 40 行之外，E3 增加 94 行。iOS 的 E3 没有重复输出二进制包，共 76 行。漏行、额外行、错误状态或顺序均失败。

| 段 | 帧 | 外部输入 | 批次 | 字节 | 末帧观察 |
|---|---:|---:|---:|---:|---|
| a | 5 | 6 | 2 | 1768 | P 64、Q 96。先 U7 再 C11 |
| b | 5 | 6 | 2 | 1768 | P 64、Q 96。先 C11 再 U7 |
| c | 6 | 5 | 2 | 1480 | P 12，Q 80。空白 Down 阻止场景冒泡，父级滚至 32 |
| d | 6 | 9 | 2 | 960 | 含两次失效输入，4 次取消、4 次离开。仅剩白板 |
| e 触摸 | 5 | 8 | 5 | 2192 | P 64，红块从 (40,48) 到 (48,48) 再透明 |
| e 辅助 | 5 | 4 | 5 | 2192 | 同上。原生子序列 PQB → PQBR → PQB |

- input 行依次为段号、帧号、动作、指针或目标、返回、活动指针、捕获、路由调用、停止冒泡、图表 Up、Cancel 和 Leave。平台再报父级抑制位。动作加 100 表示白板。[输入协议](../../../../platforms/shared/canvas.h)第 10 项按目标调节，第 11 项删除单个形状，第 12 项请求移除图表。返回位 1、2、4 分别为消费、该指捕获、整页抑制。a、b 依次返回 7、7、7、7、5、1，终结一指时仍保护另一指。c 的空白 Down 和 Cancel 均返回 0。
- frame 行为段号、帧号、本帧提交、确认基准、滚动偏移和 38 个计数。见 [App.stat](../../../../src/app/app.mbt) 和 [Chart.stat](../../../../src/app/canvas.mbt)。0–10 记录构建、接收的输入序号、文本与颜色读取、布局求解、命中及未命中、变化框、指令、字节、确认基准。11–16 为作用域、效果、边、布局节点、调度和排队。17–30 为路由调用、指针、捕获、监听、图节点、待退役、P、四种图表触摸投递、图文持有及 Enter、Leave。31–37 为 Q、停止冒泡、红蓝两块坐标和卸载状态。图形由同步路由直接修改，未订阅文本或颜色，未请求塑形。每帧最多一批，指令按画布记录计，纯移除也计一次。平台行另有像素、原生测量和排版、父级抑制、辅助子序列。P、Q、B、R 为两个标记、白板操作区、红块。E3 的 Memory、C11 各核对 2,539,520 个像素，iOS 22,855,680 个，含移除后的单块和删除后的透明像素。
- 首次确认两块画布共 3 个布局节点、8 个场景节点、13 个监听、23 个作用域，批次 928 字节。d 在确认前保留两个捕获，确认移除后仅剩页和白板，2 个布局节点、3 个场景节点、7 个作用域、0 个监听和捕获。图表关联、位图、辅助子节点和原生父子关系解除。再操作白板并在无后续帧时关闭。逐次根关闭检查严格清洁、调度和本地会话。E2 的第 0、6 帧也包含第二个标记，合计 14 条画布指令、6432 字节。E1、E2、E3 五次进程运行（含启动和输出）每行中位数分别按宿主统计，Memory 0.492 ms，C11 0.266 ms。
- [边界测试](../../../../src/app/canvas_boundary_wbtest.mbt)额外在 Up 或 Cancel 监听内改变捕获，要求终结后显式释放、离开、移除。局部移除拒收时保持两指和白板同号捕获，确认后图表终结依次为 7、−7、11、−11（Cancel、Leave）。[C11 额外探针](ownership.sh)同样拒收仅含移除的 32 字节批次，逐批拒绝非法标志，重试后只剩白板捕获。拖动后换宿主，[40,960 个像素相同](ownership.txt)，旧宿主和旧代均拒绝，在捕获中关闭。

## 原生观察与同类边界

iOS 的[响应方法测试](../../../../platforms/ios/ChartTests.m)将固定坐标对象交给 UIKit 的四个实际入口，核对同一对象在 Down 到终结期间映射为同一宿主 ID。日志以固定表的逻辑 ID 对齐。段 c 将实际 UIScrollView 偏移设至 32，查保护开关和取消。独立[普通入口 UI 测试](../../../../platforms/ios/WindowGestureTests.m)让系统从图表空白处拖动接管，验证实际滚动和返回。受保护的拖动只能改变 P，Q 在屏幕上不动。UI 测试还从真实辅助树查询标签、值、PQBR 顺序和移除。响应方法测试直接调用可调元素、激活和自定义动作，验证元素几何、拒收时旧值保留、删除焦点通知指向操作区、旧引用失效和重加可用。系统读屏的播报和通知送达后的焦点仍待设备验证。

[编译产物](population.txt)核对 Android Down、PointerDown、Move、Up、PointerUp、Cancel 六个分支，iOS 四个响应方法。两块画布共用各端对应的分派实现。前轮 EC-C4-01 关注背板丢失窗口，EC-C5-01 关注重复 Down。导航 IN-C6-04 是系统返回接管，未使用画布的触点表。本轮从同一终结规则检查单指、同画布双指、跨画布同号、两种终结顺序、丢失和拒收、解绑、过期代、无匹配 ID 和迟到回调。普通单指结束只影响对应指针，父级保护取两块画布仍持有的捕获。整组取消以该视图的活动触点为边界。iOS 的 touchesCancelled 针对给定的触点集合，解绑时另逐个结束残余触点。移动不隐式结束触点。上游 Enter、Leave 为路由合成，Wheel 不属于本任务的触摸回放。

- [可重复的新旧对照](compare-touch.sh)固定双标记归档和 JNI，切换 Java 分派代码。旧 `9a9b3d5` 仅补同位置的只读观察，不改触点或仲裁。[结果](compare-touch.txt)显示旧版通过 c5 的 12+60 组。那些组即使有对照触点，也分别属于两块画布，未要求在一个事件中分辨两指。带 FLAG_CANCELED 的 POINTER_UP 错发 Up (3)，应为 Cancel (4)。只带 7 号坐标的 ACTION_CANCEL 结束 7 后，11 仍占用捕获、父级仍被禁止。任务起点 `b883f56` 没有该画布分派。开发中先补单指取消映射，随后[部分坐标的整组取消仍红](multi-red.txt)。修正后先路由已知 ID，再逐一取消同视图仍活跃的其余指针，沿用路由上次位置。[同探针四组转绿](multi-green.txt)。不含任何有效 ID 的迟到输入仍按 c5 的 0、31 号反例拒绝。升级后的设备测试也发送部分坐标的取消。
- [Android 实际编译](android.txt)发现五项设备测试。实际 Java 类和 JNI 在桌面 JVM 上执行，框架替身只承载字段。验证六个输入分支、局部取消、辅助动作名和值、红蓝四向移动与删除、过期引用。见[原有传输及回归](desktop.txt)、[漏取消、漏删除和反向移动](negative-android.txt)。[字节码登记检查](registrations.txt)另删一个语义注册、少一个指针分支、多一个悬停事件或删一个回调，均被拒，恢复后 6 个输入和 8 处动作注册。合成 XML、logcat 仅用于检验结果解析器。未在 Android 上实际分派、滚动、绘制或浏览辅助树。
- [MoonBit 源码负例](qualify.txt)分别漏解除残余捕获、漏离开、过早恢复父级、漏停止冒泡或漏 Q 监听。真实边界断言或独立回放拒绝这些错误，恢复后 4 个回放和 8 个边界测试通过。[iOS 负例](negative-ios.txt)调换顺序、漏焦点通知和漏删除动作。附 [E1 历史回归](prior.txt)、[E2 漏清、交集和混合](baseline.txt)、[三后端扩展](edge.txt)、[内存用量](measure.txt)、[UIKit 恢复](accept4-ios.txt)、[重复和迟到](accept5-ios.txt)、[白板绘制](board-ios.txt)、[历史 UIKit 手势与裁剪](prior-ios.txt)。c5 已有的 UIKit 重复 Down [旧版失败](../cycle-5/ios-red.txt)仍有效，当前断言已与 E3 一起复跑。

## 统一门禁中断与基线

[首次运行](initial-gate.txt)的三个后端和五组 UIKit 测试都通过，300 个故障注入得到预期结果。随后注入损坏 C11 链接的检查重新执行嵌套 CI，旧文章应用的 `WindowGestureTests/testArticleEdge` 先退出 65，嵌套运行没有抵达预期的链接错误，外层退出 1。故障夹具退出时会删除其 xcresult，原日志只保留失败方法，无法断言它和下述基线是同一行失败。

在同一台 Mac、同一 iPhone 18 Pro 模拟器（iOS 27.2，UDID 72082763-F9D0-4597-9569-6E702C6D3097）、相同 Release 目标和依赖下执行 `bash "$e/article-baseline.sh" 3`。脚本从任务基线 `b883f56` 导出旧源码，按原脚本构建 article 并运行三项 XCTest，发现失败即保存摘要。[第一次即失败](article-baseline.txt)，两个应用测试通过，`testArticleEdge` 在最终返回后等预览按钮 5 秒失败。脚本本身的退出码仅表示采集了指定结果。没有与本轮画布的模拟器检查并发。

在[干净克隆重跑](retry-gate.txt)，同名检查又中断。与基线的[具体断言](retry-summary.txt)有区别，都是从左边缘横向拖至 85% 后 5 秒仍未退出顶层。基线停留在详情页，等不到预览。本次停留在抽屉，等不到返回。两个视图共用 [边缘识别和返回路径](../../../../platforms/ios/Counter.m)。从两次 xcresult 的 App UI hierarchy 附件提取[失败时可访问按钮](edge-views.txt)。基线另用同一脚本参数 2 [复跑两次](article-baseline-repeat.txt)，均通过。不能以此证明根因，也没有在这两次再次触发抽屉层断言。随后[重启同一模拟器](simulator.txt)，未抹除数据、改构建参数、跳用例或放宽断言。最终克隆的 Memory、C11 全部 CanvasE 行和 UIKit 全部 ChartE 行与初始检出[逐行一致](replay-compare.txt)。

按概念 8 提议登记范围外候选 EC-C6-ARTICLE。核心目标 2 和要求 4 涉及画布逐指输入与原生滚动，文章详情的边缘返回不在其内。要求 5 的既有门禁仍须跑完，首次中断不计通过。保留该测试及其失败判定，在干净克隆重跑统一门禁。建议由文章导航维护者在 Q-10 前独立追查最后一次边缘返回至列表预览的时序，保留模拟器和 xcresult，未创建外部 issue 或更改文章行为。

## Q-10 待验

1. 本机无完整 Android SDK、NDK、Gradle、设备或模拟器。在[专用作业](../../../../.github/workflows/ci.yml)指定工具链和 API 35 模拟器上执行 `BASIS_ANDROID=required bash scripts/ci.sh`。查两 ABI 产物、APK、单元测试，ChartTest 的 gestures、journey、board、surfaceLoss、interaction 各执行一次。要求 E1–3 帧、父级接管与逐指路由、丢失的 12 组终结、真实 Bitmap 冷绘、语义动作和无残留退出均匹配，缺失报告应失败。
2. Linux 普通作业运行 `bash scripts/ci.sh`，验证同构后端、C11 归档、ABI 及错误传播。macOS 数据不计为 Linux 实跑。
3. 两端真机按[运行说明](../../run.md)用可签名构建启动普通页面，重放多指、空白滚动、增删和重新添加，再分别开启 VoiceOver、TalkBack。要求按序读出标记、操作区和已添加形状，验证增减、激活、移动和删除结果，移除后焦点回到可操作位置，不能再激活旧元素。记录设备、系统、构建、输入及反复退出后的内存和调度。上述读屏与真机结果均未计入本轮。
