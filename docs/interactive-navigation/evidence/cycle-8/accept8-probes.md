# c8 独立复验

干净克隆 `d4e8a2b`，产品检查点 `29d6fb6`。按[运行说明](../../run.md)准备环境、更新接口、执行统一门禁，用本次日志及构建产物运行[本圈命令](run.md)。附加检查都在同一份仓内克隆下执行。模拟器只计串行复验，故障注入与普通套件分别计数。

```bash
e=docs/interactive-navigation/evidence/cycle-8
bash "$e/accept8-handover.sh"
bash "$e/accept8-UIKit.sh"
bash "$e/accept8-dock.sh"
```

## Android 几何反例 IN-C8-01

[桌面探针](accept8-dock.sh)的最后断言应红。普通 article 归档、JNI、Native.java 均为此次构建。用 JVM 调用从当前应用源码原样取出的 Host.resize、ArticleDetail.place、present 和 onSizeChanged，记录参数。窗口尺寸与 Insets 是输入，接收 LayoutParams 的对象仅存值，不模拟触摸、布局或系统派发。Android 设备未运行。下表给出逻辑单位，密度 2，顶 10、底 20。窗口宽 430 时右侧安全区 40，宽 390 时为 0。

|已发布界面与变化|应观察到|实测|
|---|---|---|
|430×300 抽屉半程，改 430×320，键盘 0 → 40|抽屉高 270、底距 40、位移 135|290、0、145|
|同一起点改 430×560，键盘 0 → 280|270、280、135|290、0、145|
|390×300 详情半程改 430×300|右内距 56，横移 215|16，横移 215|
|390×300 抽屉半程改 430×300|右内距 56|16|

四次均仍是原事务、半程、下行 0 批。第二项即使取消，旧高度和底距仍使抽屉顶边为 560 − 290 = 270。按应用的 16 边距，关闭按钮始于 286，键盘顶边是 280。水平变体取 [ArticleDetail.place](../../../../platforms/android/app/src/main/java/lab/fluxion/basis/ArticleDetail.java#L124) 的安全区加 16 的既定规则。最小输入来自 [N4 outer](../../../../src/app/navigation_wbtest.mbt#L209) 与旧 IN-C4-02 的交集，去掉重排等不影响尺寸的动作。实际应用每次窗口重排和系统 Insets 通知都可以进入 [Host.resize](../../../../platforms/android/app/src/main/java/lab/fluxion/basis/CounterActivity.java#L228)，未要求键盘和窗口必须在不同帧生效。列表有效区域始终为 390×270，故没有改变基准。即使先后有两次通知，最终输入可在同一帧生效。

### 调用路径

对本次 API 35 编译结果运行以下命令。检查主类与内部类全部调用位置，并与源码交叉核对。

```bash
export PATH="$BASIS_JAVA_DEPS/jdk/Contents/Home/bin:$PATH"
classes=$(find _build -path '*/n1-classes.*/classes-4' -type d | head -1)
javap -c -p -classpath "$classes" 'lab.fluxion.basis.CounterActivity$Host' lab.fluxion.basis.ArticleDetail
```

- Host.resize 写 dockedKeyboard 并调度。对已存在的页面，只有 [applyEditors](../../../../platforms/android/app/src/main/java/lab/fluxion/basis/CounterActivity.java#L755) 中的工具栏或列表框变化能调用 place。其余两个调用来自 [applyNavigation](../../../../platforms/android/app/src/main/java/lab/fluxion/basis/CounterActivity.java#L645) 创建。纯导航提交同样不重排已存在的抽屉。
- [onSizeChanged](../../../../platforms/android/app/src/main/java/lab/fluxion/basis/ArticleDetail.java#L146) 只更新位移。详情读取当前宽度，抽屉仍读取旧 LayoutParams.height，安全区与底边也未更新。按真实 JNI 提交次数和两类视图方法可以确定此错误，未把桌面测量当作实际 Android Views 验收。
- [现有 Android 用例](../../../../platforms/android/app/src/articleTest/java/lab/fluxion/basis/ArticleTest.java#L169)的键盘顺序改变了列表框。N4 横竖屏改变了列表布局。两种既有输入都掩盖了无布局批次时的错误。固定 N1–N4 中 C11 的抽屉高度为 320，不能借该固定记录外推到短窗。内存宿主独立核对了变化后 135 的位移。
- Q-06 基线 `29b21f5` 尚无 ArticleDetail 及导航事件，不能触发本问题。C4 的原因是在计算时完全忽略键盘。C5 补入了键盘来源，原三档高度均有布局帧。此次是已经收到正确尺寸而没有按窗口独立更新，与 C4 可达性后果相同，直接原因不同。Q-05 的编辑行焦点校正也不能替代覆盖层自己的尺寸检查。

## 连续换代

[三后端每端 48 例](accept8-handover.sh)覆盖两种顶层、四种尾事件（半程、待处理取消、待处理确认、拒收确认）、三种中间宿主状态（未提交、拒绝首批、已展示并发起关闭）与两种退出。横屏键盘 120 时抽屉半程为 135，详情为 422。再次换代后，逻辑页与编辑行身份、文本、选区、焦点和滚动 48 保留。旧两代同号确认无效，选择关闭的分支只卸载一次。无后续帧销毁各代清零，验证范围限于上述组合。

## UIKit 相同输入

[独立 XCTest](accept8-UIKit.sh)挂接本次普通归档，在隔离的 NavigationTests 中控制实际视图尺寸和安全区。两组各从 390×300 半程开始，宽度改 430，右边距从 0 改为 40。实际位移 215，打开抽屉按钮右边界为 374。取消并打开抽屉，再半程时将高度改 320 或 560，停靠高度分别为 40、280。两例均无新增列表批次，抽屉高度从 290 改为 270，半程位移 145 → 135，取消后底边位置 280，点 (48,42) 命中关闭按钮。仅替换测试中的环境输入，模拟器没有实际弹起系统键盘。两组均通过。

## 复核输出

[桌面 JNI、Java 字节码与连续换代](accept8-branch.txt)和[统一门禁、回归与 UIKit 同输入](accept8-gates.txt)。Android 诊断依赖本提交的 Java 方法位置。后续如调用路径变化，须按实际调用范围复核同输入，不把提取失败或漏掉新增回调视作原错误仍在。实际设备仍按 [Q-10 移交](../../run.md#q-10-移交表)。

## 资源冲突与续跑

统一门禁的常规测试和最初 269 项故障注入通过后，`broken C11 link` 负例会再次运行嵌套 CI，在到达被破坏的链接前先跑模拟器。我误以为该步骤仅进行桌面编译，提前启动独立 UIKit 对照。14:34:06 系统安装同一标识的应用，模拟器日志明确记录 `installcoordinationd` 终止原应用进程 61704。该次嵌套 `WindowGestureTests/testInertialScroll` 退出 65，主 CI 退出 1。两项重叠结果均作废，未以重叠的 XCTest 或首次整条 CI 计通过。无产品改动。

按资源等待要求从本次中断的故障注入项接续。以下命令只取项目脚本的夹具、判错函数和从中断项开始的完整原文。之前的 269 个已核实项目不重复执行。重叠的补充 UIKit 探针也单独重跑。下一次完整验收须先等待整条统一门禁结束，再运行任何单独的模拟器测试。

```bash
awk '/^mv scripts\/test-native-hosts.sh runner/{skip=1} /^cp platforms\/shared\/roundtrip.c original.c/{skip=0} !skip' scripts/test-host-failures.sh > _build/accept8-resume.sh
bash _build/accept8-resume.sh
bash docs/interactive-navigation/evidence/cycle-8/accept8-UIKit.sh
for dep in delta layout locus; do test -z "$(git -C ".deps/$dep" status --short)"; done
git status --short
```
