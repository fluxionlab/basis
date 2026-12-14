# S6 完整核对与复跑

产品提交 `d3ac844`。从[运行说明](../../run.md)的干净检出步骤起，使用[本机环境](environment.txt)。以下各命令串行。普通项目门禁只跑一次。平台要求详见[追验清单](../../run.md#q-10-追验)。

```bash
e=docs/windowed-list/evidence/cycle-13
BASIS_IOS=required bash scripts/ci.sh > ci.log 2>&1 || { tail -40 ci.log; exit 1; }
bash "$e/summaries.sh" ci.log
python3 "$e/population.py" ci.log
python3 "$e/qualify.py" ci.log
bash "$e/regressions.sh"
```

需要额外复核桌面 JNI 时，将原仓 `_build/android-source-check` 作为只读输入链接到检出目录 `_build`，再执行 `bash "$e/jni.sh"`。依赖见 [c12 说明](../cycle-12/README.md)，JDK 和平台声明仅用于当前源码的本地重编。这个辅助脚本还会跑两类预期失败，漏发保留行时在 key 2 断言退出 1，原小表密度切换时在 0/4 框断言退出 2。完整 Android 强制作业使用自己的 SDK、NDK 和设备。

## 来源和结果

1. **G、要求 1。** [生成接口](interfaces.txt)只增加 `app.windowed`，在独立检出再次生成无差异。[门禁](ci.txt)将 `moon test --outline`、编译出的 XCTest 方法分别与运行结果对账。三目标均执行公共 API 的独立样例测试、白盒回放及 README。检查 JNI Java 声明、方法原型、4 个宿主回调和 Clang 编译器生成的 15 个符号。按[实际符号](abi.txt)、编译出的 C、头文件和调用目标对照，每个最终归档有 1 个初始化、7 个应用导出、5 个反向调用，另有 1 个仅在 editor 回放构建中存在的测试导出。归档中的引用参数均核对借用声明。普通 windowed 独立链接、非回放构建和三帧往返均过，错误的行高会使黑盒测试实际到达 Row 9948。
2. **输入、协议和控件。** 共同输入为 [editor_wbtest.mbt](../../../../src/app/editor_wbtest.mbt)，[生成器](../../../../scripts/editor-journey.py)分类全部输入表。同构与共享 C 的事件 Snapshot、Move、Scroll，命令 Order、Box、Value、Window 逐项比对并由有效和被拒的掩码验证。小表事件与命令分别为 6、14，窗口按轨迹为 8 或 10、30。还对账上游 ListPatch 的 Clear、Reorder、ReplaceAll、SetAt、Splice 和按钮的 11 个事件、3 条命令及 3 个槽位。UIKit 在加载的镜像中枚举 UITextInput，检查 BasisEditorField 的实际类型、委托、事件和状态。窗口另查真实 UIScrollView 的委托、父子关系和手势。Android 对应的 DEX 与已挂载控件核对在设备测试中。无设备，未把声明或桌面数据记为 Android 成功。
3. **K1、要求 2–3。** [程序内检查](../../../../src/app/editor_fixture_wbtest.mbt)把根和每个行框映回引擎已提交节点，32 行另建独立全量布局。拒帧时原展示和候选几何分别核对。外部参考按输入全扫描，统一在物理边缘上判交，计算宽度最大值、行内偏移、后继或前驱回退、屏幕平移和应发命令。UIView 实际转换与 bounds.origin 一并验证。[分层计数及原始片段](metrics.txt)可见两档密度相差的 3 次提交，均为 W2Pixel 第 8 步。三种规模中宽高从 0.125 改为 0.5，2 倍都取 1 像素，3 倍从 1 到 2 像素，偏移从 370 到 371。后续行几何变化符合预期。
4. **K2、要求 3–4。** [按输入回数](population.txt)保留三后端、C11、UIKit 两档的每条轨迹。每档 342 帧覆盖 1,599 个展示行次、525 个空隔次、含根 2,466 个节点次。峰值 6 行和 10 节点，每帧最多一次提交尝试。每条帧记录以 `rows` 回读 key、tag、父坐标 y、高、宽、屏幕 y 和适用的编辑状态。以 `work` 核对本次下行、测量、累计框写入、值写入、分配、复用、本帧复用和宿主峰值。以 `stats` 核对应用 43 项实际诊断，索引定义在 [basis.h](../../../../platforms/shared/basis.h) 与 [editor.h](../../../../platforms/shared/editor.h)。平台计数另列，含排版、测量、原生快照、同步决策、滚动、校正，Android 另有请求、列测量和列排版。清空后只剩根，直接销毁后检查调度、退役、映射、平台持有、布局与运行时清理。列表未创建画布或路由。保留既有跨仓清理回归。
5. **增量与全量。** W1 在 1,000 和 10,000 行均只有首挂索引 1,000 和 10,000 条，宽度树更新分别 1,001 和 10,005 次。含首挂整条轨迹投影均 28 行次，查询分别 60、84 次，实际宿主都分配 5 个控件，复用 10 次。UIKit 这两种规模在两个密度分别都是 15 次排版、0 次测量。W2 的插入、移动和删除允许后缀工作，连同首挂累计索引 5,001 和 50,001 次。W4Batch 含整表替换，累计索引 2,006 和 20,006 次。各自的投影分别为 56 和 23 行次，与规模无关。

## 自查、已关闭缺陷和适用边界

- [负例对照](qualify.txt)对三份内存输出、C11 和 UIKit 的两个密度，分别把 W2 头插偏移写成两倍、把 W3 重入 tag 改回旧代、把 W4 拒帧当作两次提交、把重连记录更名为未知轨迹。应命中错误或未知并退出 1，保留的原输出均应退出 0。另见 [G 中的隔离故障](ci.txt)覆盖漏行、多挂行、错误输入与命令、聚焦、退役、未执行、ABI 与失败传递。
- WL-C1-01、WL-C2-01、WL-C2-02 由视口变化、物理边缘、UIKit 替换前失焦的实际回调复验。WL-C4-01/02、WL-C5-01 由同档全量冷布局、最大宽度、末边、两轴最小尺寸及原 36 和 12 组复验。WL-C8-01、WL-C10-01/02 覆盖错误来源、重复拒绝和修复、发布前后回调、新旧滚动与确认。复跑见 [历史探针](regressions.txt)及 G。WL-C12-01 另由 [JNI 和密度回归](jni.txt)检查选择性漏发保留行、两种入口与 108 种交错，合成计数只验证 Android 记录判定格式。
- [普通构建启动](standalone-ios.txt)后，[修前画面](before.png)首行 Row 1 被模糊。在同一 iPhone 18 Pro 模拟器上用 [d7507e9 基线脚本](baseline.sh)实际构建、安装、启动 Q-03 普通编辑器，[输出](baseline.txt)和[基线截图](q03.png)显示首行 A 也与状态栏同区域，文字清晰。新引入的视觉差异来自唯一窗口容器 `EditorColumn.containerForWindow` 的默认滚动边缘效果。本机 Xcode SDK 的 UIKit/UIScrollView.h 定义了 iOS 26 起按方向控制的 `UIScrollEdgeEffect.hidden`，默认不隐藏边缘效果。垂直滚动的上下边缘均适用。水平未滚动，普通小表无 UIScrollView，Android 使用不同控件，无该属性。历史缺陷集中在布局边缘与发布顺序，没有相同的视觉效果问题。
- `bash "$e/check-edge.sh" before` 在支持此属性的 SDK 和系统上，以当前测试换回 e38024a 的原容器，[修前 testWindow](edge-red.txt)退出 65，xcresult 确认命中新断言。当前版本在 G 的 15 项编辑器 XCTest 中通过该断言和实际手势，另可独立执行 `bash "$e/check-edge.sh"`。相同[构建与启动](standalone-after.txt)后，[修后画面](after.png)首行可读。用运行说明的普通构建和安装命令启动，等三秒后执行 `xcrun simctl io "$device" screenshot "$PWD/_build/current.png"` 即可比较。旧 SDK 和系统保留兼容路径。状态栏与首行同区的基线限制仍归队列 Q-05 的安全区适配，保持 Q-04 未滚动父框、原物理视口和单次平移。
