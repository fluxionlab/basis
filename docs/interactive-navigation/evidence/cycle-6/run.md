# M-02 S2 原生手势与系统返回

## 复跑

在仓库根准备[普通图文入口和依赖](../../../adaptive-content/run.md)。[本轮工具探测](environment.txt)包括只读依赖、SDK、JDK 和模拟器。普通样例使用同一个 article 根。iOS 模拟器作业逐项串行。在已有 JDK 17 和 API 35 编译依赖旁，Java 测试补查还要 AndroidX monitor 1.7.2 的 classes.jar。它提供设备测试调用的 InstrumentationRegistry，是现有 AndroidX 测试运行器的传递依赖。主检出已准备该文件。干净克隆的 BASIS_JAVA_DEPS 使用主检出对应目录的绝对路径。

```bash
export PATH="$HOME/.moon/bin:$PATH"
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"
e=docs/interactive-navigation/evidence/cycle-6
c=docs/interactive-navigation/evidence/cycle-4
d="${BASIS_JAVA_DEPS:-$PWD/_build/android-source-check}"
# 仅当编译依赖尚缺 monitor 时
if [ ! -s "$d/monitor-1.7.2.jar" ]; then
    curl -fsSL https://dl.google.com/dl/android/maven2/androidx/test/monitor/1.7.2/monitor-1.7.2.aar -o "$d/monitor-1.7.2.aar"
    unzip -p "$d/monitor-1.7.2.aar" classes.jar > "$d/monitor-1.7.2.jar"
fi
bash scripts/ensure-deps.sh
bash scripts/update-mbti.sh
git diff --exit-code -- '*.mbti'
bash scripts/ci.sh > _build/c6-ci.log 2>&1
python3 "$c/audit.py" _build/c6-ci.log
bash "$e/java-check.sh"
bash "$e/dispatch.sh"
bash "$c/callbacks.sh"
bash "$c/jni-smoke.sh"
bash "$c/probes.sh" jni
bash "$c/probes.sh" focus
bash "$e/retained.sh"
bash "$e/regressions.sh"
```

## 方向、竞争和中断

1. [iOS 普通场景](../../../../platforms/ios/WindowGestureTests.m)在列表滑动后记录首个可访问字段。激活预览，从窗口归一化位置 (0.005, 0.24) 拖至 (0.62, 0.78)。402 × 874 的模拟器中向右约 247 点，向下约 472 点。原来只看最终横向是否超过窗口宽的一半，[实测详情消失](diagonal-red.json)，[动作记录](diagonal-red.txt)中下一步找不到返回项。[修正](../../../../platforms/ios/Counter.m)后按识别器开始时主方向判定，边缘向右和抽屉向下分别要求主轴速度大于另一轴绝对值。斜拖后仍能从详情打开抽屉。抽屉横向斜拖、短拖、长拖、辅助按钮与左边缘关闭分别验证，最后返回核对列表锚点。
2. [普通场景的 XCTest](../../../../platforms/ios/EditorTests.m)覆盖详情边缘、抽屉边缘、抽屉下拖。每条入口驱动系统停用和恢复通知、取消、识别失败、半程减一点、恰好半程和半程加一点。每次先检查半程显示、事务身份、背景命中和编辑焦点，再检查终结、复位或单次移除、迟到终结与能力对应的反馈数。两种抽屉识别器共用一个事务号，原来未取得控制权的另一个入口也能写进度或取消，[原断言失败](routes-red.json)。用开始时的识别器身份关联后续输入，失效、覆盖、解绑和终结均清除。该交错由测试在真实应用上定向注入，并未观察到系统主动生成同一异常序列。见[两项修后通过](routes-green.json)与[独立恢复错误路径](regressions.txt)。
3. 对列表起拖时间做了[单独基线对照](scroll.sh)。运行 `bash "$e/scroll.sh" 29b21f5` 和 `bash "$e/scroll.sh" ac07469`，均取未打开详情时真实输入框高度处，从屏高 78% 向上拖到 32%。[任务基线](baseline-scroll.txt)和[修后](current-scroll.txt)均为直接滑动 0.01 秒在距左边 3% 和屏幕中央两处通过，按住 0.1 秒再拖的两处均超时，原来要求插图离开读屏列表的假设未成立。两次退出 65 均保留，未算通过。按住后拖动输入控件的现象在没有任一导航识别器的旧应用中也存在，单独记录。普通导航门禁用距左边 3% 的直接滑动并等待滚动结果，另测详情、抽屉本身和背景。没有改动原生列表的触摸和选区机制。
4. [Android](../../../../platforms/android/app/src/main/java/lab/fluxion/basis/ArticleDetail.java)保留 DOWN 当场决定与指针，过滤微小移动后锁定主方向，错误轴或反向立即取消。常规系统返回先取消尚未结束的本地触摸再发起自己的关闭。预测确认使用系统明确结果。原回调在取消后仍挂在系统上，迟到的无开始 invoke 会被当作常规返回，下一次开始后也可能终结新事务。现取消或中断时失效旧接收者并重新注册，覆盖和卸载仍各自失效，正常无进度调用只作用于当前接收者。
5. [本地 Java 诊断](dispatch.sh)从 ArticleDetail.java 原样提取事件处理方法，提供用于记录输出的最小视图和事件输入。详情、抽屉各跑轴向、错轴、取消后旧调用、取消并新开后旧调用、拖动中常规系统接管五项。两路修前各有四项错误，[修前输出](android-red.txt)中事件号 16–19 依次是开始、进度、取消、确认。首版方向判断在按下即终止，[正对照检出](first-direction.txt)。改为仅观察移动与当前指针抬起后[十项输出符合预期](android-green.txt)。仅用于定位分支。Android 平台分派、JNI 和真实窗口均另算。按相同命令在 f3dd498 的源码副本可复现原输出。
6. [Android 普通 Activity](../../../../platforms/android/app/src/articleTest/java/lab/fluxion/basis/ArticleTest.java)在同一编辑字段和非空选区上执行两层各三组。每组含错轴、取消、半程前一点与半程，再从半程继续到过半、预测接管或无进度接管。预测分支从左侧进度 0.75 取消，从右侧进度 0.25 确认，中间注入旧回调。另在[常规系统测试](../../../../platforms/android/app/src/articleTest/java/lab/fluxion/basis/SystemBackTest.java)中派发列表触摸，关闭 IME 后从测试线程注入三次 KEYCODE_BACK，依次要求退出独立详情、抽屉、详情。最后单测 Activity 兼容入口和禁用反馈。预测序列、真实按键与应用回调分开判断。

## 同类和独立对照

- 覆盖边界以实际控件和监听为准。iOS 在详情和抽屉各有一个边缘识别器，另有抽屉平移。列表是下层兄弟视图，三者均未装到列表。只在抽屉有同层双入口。开始和结束同时发出的关闭按钮没有跨帧位移来源。后台停用针对整层，必须中断当前持有者。Android 的详情左边缘、抽屉非按钮区域和系统返回共用顶层检查，旧覆盖层、退役层及取消后的接收者都不能重新获得事务。预览、可访问关闭、详情开抽屉走既有实际目标。列表原有滚动独立分派。
- 之前 IN-C4-01 在打开抽屉时详情局部事务不能恢复。这里的错轴、同层识别器和取消后旧系统回调均可在没有覆盖或换代时出现。IN-C1-01、02 和提交中复制回调分别涉及代际或序号。保留全量交接并在三后端执行[提交中输入](callbacks.txt)。[旧反例](retained.sh)复用 c4 两个独立探针和 c5 两个行为变异，仅将覆盖时清零的变异定位改到当前代码块。见[修正和恢复两项旧错误的结果](retained.txt)。
- [重放判定器](../../../../scripts/check-navigation.py)沿用[冻结组](../d0/inputs.md)与[计数说明](../cycle-4/run.md)，另按普通入口实测的开始决策与卸载增量核对各条手势路径。iOS 各路线分别 6/1、7/2、7/2。Android 设备测试另要求六组，其中下拖或边缘的五次开始之外，预测接管再开始两次，无进度接管再开始一次，顶层抽屉退出后再一次详情返回。禁止混计入同源轨迹。系统输入焦点和读屏目标分开，列表、预览、详情控件均按实际层级验证非顶层不能响应。取消和中断无脉冲。普通根按平台能力检查请求数，固定回放两种能力下核对适配器入口调用次数和请求焦点的目标。
- [iOS runner](../../../../scripts/test-ios.sh)还从设备和模拟器可执行文件[核对能力、触觉和读屏通知接口](ios-api.txt)。[Android 编译产物](../../../../scripts/AndroidOwners.java)核对手势开始与进度、取消和普通返回、焦点、触觉、监听器持有。扩展检查初次列举遗漏系统接管前的触摸取消，被实际编译产物拒绝，按触摸与系统竞争的双重输入补齐。另在独立副本排查新增变异时发现 sed 的点号能误中方法声明，已在统一门禁进入故障注入前转义。修正后单独执行 Android 变异集，所有变异都在预期的行为或注册断言处失败。

## 门禁与分级移交

[接口更新](interfaces.txt)后没有差异或未跟踪的接口。[统一门禁](gates.txt)在 12:42:18–12:55:22 运行，退出 0，零警告。三后端各 97 项，iOS 29 + 3 + 9 + 9 项，234 个故障注入均被拒。[五次对照](audit.txt)按原契约计时，包含协议发现，不含编译和设备回放。三后端和真实 C11 每路 79 条，iOS 64 条，共 380/0/0。每条中位值按 native、js、wasm-gc、C11、iOS 顺序为 8.363、8.262、8.289、8.407、10.215 毫秒。iOS 和 C11 的 N1 主轨迹各 28 条分别对照 c3 和 c1，N2 各 36 条对照 c4，均[逐字一致](frames.txt)。[Java 测试发现](java-discovery.txt)、[桌面 JNI](jni-smoke.txt)、[JNI 错误抽屉号](jni-mutation.txt)仅计为各自路径的证据。[iOS 错误焦点请求](focus-mutation.txt)仍在目标断言失败。没有引入场景图或指针路由。

|Q-10 待实测项|命令与预期|
|---|---|
|Linux 和远端作业|Linux `bash scripts/ci.sh` 完整跑三后端和 C11。远端 macOS `BASIS_IOS=required bash scripts/ci.sh`，普通图文 3 项，三条竞争路径与 64 条记录均须严格通过。|
|Android SDK、NDK、Gradle 和 API 35 模拟器或设备|按[指定工作流](../../../../.github/workflows/ci.yml)运行 `BASIS_ANDROID=required bash scripts/ci.sh`。加载 arm64-v8a 或 x86_64 的真实 .so，宿主单测、editorTest 25 项、articleTest 3 项均须执行，通过六组普通手势、真实按键、N1 28 条与 N2 36 条。不允许用较低 API 绕过预测取消。|
|Android 非预测系统及真实预测手势|按下文单测 API 30–32 Activity 返回、33 dispatcher 返回和 34+ 无动画返回。列表正常滚动，独立详情退出一次，重开抽屉后再按两次各退一层。API 34+ 开启系统预测交互的已有测试设备另按[样例安装说明](../../../adaptive-content/run.md)验证双侧返回，进度未确认时取消须复位，可见列表不能响应，确认只退顶层。|
|双端真机、系统读屏和触觉|安装普通 article。输入「行1·5好」，选中 UTF-16 [1, 4)。启用 VoiceOver 或 TalkBack，预览后仅详情可达，打开文章信息后仅抽屉可达。下拖未过半和恰好半程均回原处，过半才关闭。通过读屏操作关闭，辅助焦点先回文章信息，再回预览，输入框焦点、文本和选区保留。核对物理触觉开关、系统回调时序、后台和双端真机反复挂卸的引用与堆增长。|

在具备上述工具链并只连接目标设备的环境中，兼容分支独立运行。其它两个图文测试仍由 API 35 完整门禁执行。

```bash
bash scripts/build-android.sh article
export GRADLE_USER_HOME="$PWD/_build/hosts/gradle" TMPDIR="$PWD/_build/hosts/tmp"
gradle -p platforms/android --project-cache-dir "$PWD/_build/hosts/project-cache" \
  --no-daemon --no-build-cache --rerun-tasks -Psample=article \
  -Pandroid.testInstrumentationRunnerArguments.class=lab.fluxion.basis.SystemBackTest \
  :app:connectedDebugAndroidTest
```
