# M-02 S4 · 拒收、采纳和延后绘制

产品检查点 `ea12ef7`。用[冻结输入](../d1/inputs.md)和[原始记录](frames.txt)检查同一图文编辑页。工具链、模拟器和三个只读上游版本见[环境](environment.txt)。脚本均在仓根运行。[接口生成](mbti.txt)退出 0，无 mbti 差异。没有新增线协议类型、导出、JNI 方法、控件或所有权字段。UIKit 的 Paragraph 暴露只读的池内编号、在途数量和实际标题绘制数。

```bash
export PATH="$HOME/.moon/bin:$PATH"
export TMPDIR="$PWD/_build/tmp" BASIS_JAVA_DEPS="$PWD/_build/android-source-check"
bash scripts/update-mbti.sh
git diff -- 'src/**/*.mbti'
bash scripts/ci.sh
bash docs/adaptive-content/evidence/cycle-6/c11.sh
bash docs/adaptive-content/evidence/cycle-6/jni.sh
python3 docs/adaptive-content/evidence/cycle-6/qualify.py
bash docs/adaptive-content/evidence/cycle-6/ios-faults.sh
```

独立复验按[隔离步骤](../cycle-4/run.md)将三处上游、BASIS_JAVA_DEPS 指向主仓的绝对路径，在新克隆内准备 _build/tmp 和依赖。请保留已设的 Java 路径。模拟器串行用，最后一条在运行完整 G 后使用同一台已启动的模拟器。

## 输入、计数与结果

[MoonBit 输入表](../../../../src/app/adaptive_wbtest.mbt)经 editor-journey.py 生成 C、XCTest 和 Android 共用的 a4。check-adaptive.py 独立核对冻结输入、命令、事件、测试发现与每行的计数关系。内存、C11 以当前展示对象的一次读取作为一次逻辑绘制，实际绘制只在原生宿主观测。UIKit 在调用 CTLineDraw 的段落上计数，直接校验呈现图层的像素。Android 设备测试要求标题的 StaticLayout 与确认对象相同，通过 View.draw 在位图中比较像素。计数含一次延后结束的 P 和一次延后结束的 R，结束本身不重复绘制。

|步|实际输入或操作|候选、展示与资源|
|---|---|---|
|0、1、2|挂载并开始 P，重绘，切换标题强调色|旧池 P 编号 2，采纳 1 次、绘制 3 次，只有颜色切换改变像素。未增加求解、测量与排版|
|3|字号 1250，拒收|候选 Q 为 4，旧池已退役两份树引用，展示 P 和延后绘制仍持有 2。P 与 Q 分开检查。编辑仍 16 点，基准仍 2|
|4|无输入重试|同一 Q 被采纳并绘制，编辑变为 20 点，基准 3，求解和测量未增加。P 只靠在途绘制存活|
|5、6|同内容换池并绘制 R，结束 P|新池编号也为 2，但 R 与 P 的对象及 CTLine 不同，显示与 Q 逐像素相同。Q 已释放，旧池只剩 P，拒绝在新池结束 P。旧池最后使用后归零|
|7、8、9、10|开始延后绘制 R，空闲，局部摘除，关根后结束 R|累计采纳 3 次、绘制 6 次。局部卸载无系统字段、无标题，父作用域为空，R 是唯一的在途对象。关根不再送帧。末次使用后宿主清零，重复完成被拒|

- epoch 为宿主池的相对顺序。candidate 取自提交回调，0 表示没有候选标题。shown 为确认后的实际展示编号。内存逐次对照 LayoutEngine.committed_frame 的采纳 ID，按相同窗口约束与完整冷树比较，逐行检查框、key 和编辑内容。保留 A3 对 24×24 文本及祖先基线的逐框冷解。scene 和 pointer router 在本页没有实例。
- work 沿用 [A3 的 18 列](../cycle-5/run.md)，依次为输入、文本读取、标题色、背景、按压、求解、命中、访问、变化框、指令、字节、清空、作用域、效果、依赖边、布局节点、待调度与排队。帧计数 calls 和确认基准 base 分开记录。每帧至多一次突变提交。纯色不动布局，拒收后重试只增加下行，重连后仅重建宿主展示和文本节点。
- pool 依次记录当前池的测量、树退役、活跃对象、已释放、在途使用和已退出池的存活对象。paint 为跨池累计的采纳和绘制。当前每次字号的采纳为最后一次探测，但探测次数按各平台观察。native 依次是原生测量、排版、同步判断、其中编辑控件内部排版。内存和 C11 第 2 项为应用框数，其余为 0。UIKit 用控件尺寸查询和 layoutSubviews，Android 设备用 onMeasure 和 onLayout。编辑内部排版取系统字段覆盖方法在 super 返回后的计数，独立于只读标题和按钮。UIKit 旧池 16 → 16 → 16 → 16 → 32，新池为 16。拒收、纯色和空闲均不增加。各字段另核对字号、位置与实际文本。
- 以旧池和新池计数核对布局和宿主释放。UIKit 对 P、Q、R 均用弱引用实测对象消失。Android 设备核对池、绘制集合、离开窗口、监听解绑和会话。内存逐次检查根退出与 is_drained。C11 通过同一批量提交回调跟踪独立的在途、展示和树持有。

## 先红后绿和反例

1. [候选缺失](candidate-red.txt)由新增 A4 首挂复现。用 `moon test --target native src/app/adaptive_wbtest.mbt -f 'A4*' -v`，编辑事务提交中读到 0，实际树采纳为 2。此前没有证据证明发生了物理早释，树仍持有候选。检索历史 FR-02 和 S5 及两个 Memory 应用入口，按钮路径已单独登记候选。编辑器只有 64 字节 Toolbar 携带只读段落，纯编辑、无样式和移除没有新段落。现于完整校验后登记，回调接受或拒绝时均撤销。另用第二个 A4 用例验证拒收后不重试，改为摘除、直接关根或换池，两个重叠读者分别完成且重复完成被拒。两用例在三后端均通过。
2. [UIKit 测试自身留住对象](weak-red.txt)在首轮 21/22 中复现。Clang 语法树显示同一行只修饰 p 为弱，q 和 r 是强引用。同写法在 platforms/ios 仅这处。分行声明后原释放断言通过，完整跑 22/22。
3. [独立日志变体](qualify.py)在内存、C11、UIKit 各 18 个，校验错候选、重复下行、漏读者、迟退、虚假绘制、错排版、缺出口或未知字段等。各变体都命中目标，恢复各跑五次，见[54 项结果](qualify.txt)。
4. [隔离 UIKit 反例](ios-faults.sh)在仓内复制实际 UIKit 工程，用 G 生成的编辑器导出库源码和同一运行时重新链接。首轮单独探针漏用既有兼容头，[编译未进测试](ios-faults-setup.txt)，已按 test-ios.sh 补齐。分别去掉在途持有保护、去掉 CTLineDraw 但保留计数，前者被旧池存量断言拒绝，后者被颜色像素断言拒绝。两者均为真实 XCTest 失败，恢复产品后同一方法通过，见[结果](ios-faults.txt)。
5. [桌面 JNI](jni.sh)以 JDK 17 的 javac 与 API 35 classpath 编译主工程、设备测试和单测。JUnit 4 项，四份回放分别跑 32 轮。A4 调用实际归档和桥的替换入口，旧会话和跨代输入被拒，192 次测量全部退役，关根会话为零。见[桌面结果](java.txt)。没有在 JVM 上实例化 Android Views。
6. 对共享 C11 宿主和编辑器回放用例[单独启用 ASan、UBSan](c11.sh)，链接原 MoonBit 编辑归档。进程退出 0，[四组结果](c11.txt)均无失败和未知。归档内部不在这次插桩范围内。

## 交叉核对

[完整 G 摘录](gates.txt)从 05:13:06 至 05:21:27，退出 0，零警告。三后端各 82 项。iOS 设备目标构建及模拟器 XCTest 分别检查编辑器 22 项、两个原有入口各 9 项。按故障名称和次数与上圈对照，保留 130 项，新增 10 项，均在指定失败点被拒。

[逐帧对照](cross.txt)以三后端中的 Native 作为参照，比较本轮 G 输出中每条 Adaptive A1–4 step 的 ` native=` 之前的全部字段。每路 11、18、7、10 帧一致。关闭记录及额外观察另由判定器核对。跨端对照是这次样本实测，不要求不同字体环境的测量次数相同。门禁仍由类型反射与 Clang AST 核对 13 类编辑事件和 5 类命令，检查四套归档、JNI 声明与回调、平台注册、实际 XCTest 方法与 Android 用例报告。设备用例发现新增 WindowTest.articleDraws，在 18 个 editorTest 方法中单独要求存在，设备证据留后续实测。

## 分级移交

本机缺 Android SDK、NDK、Gradle、adb 和设备。Q-10 按 .github/workflows/ci.yml 在 JDK 17、API 35、NDK 27.2.12479018、Gradle 8.9、Android 模拟器或设备运行 `BASIS_ANDROID=required bash scripts/ci.sh`，要求构建并核对两种 ABI，实际加载所用设备对应的库，核对设备报告、WindowTest.articleDraws 的原生绘制与系统编辑排版、A1–4 的 12/19/8/11 项全部通过且无未知，及既有门禁。另在远程 Linux 和 macOS 补对应门禁，双端真机补实际系统字号、转屏和读屏。设备、真机与远程结果未计入本机实测。
