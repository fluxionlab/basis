# AC-C2-01 续修复核

## 所有权与退出

在 27556e6 上运行 `bash docs/adaptive-content/evidence/cycle-2/accept2-owners.sh`，JDK 17 编译后反射到 15 个类，两个 `this$0` 均回持同一工具区，退出 1，见[原诊断](red.txt)。修正后[同命令](green.txt) 16 个类、0 对、退出 0。另在仓内临时目录解开 `git archive 27556e6 platforms/android/app/src/main/java`，复制本圈两个检查文件，执行 `bash scripts/check-android-owners.sh` 退出 1。[编译产物检查](owners-red.txt) 独立命中两个合成字段、工具区捕获和旧宿主监听。报告中的违反数包含一项注册的多项约束，不能解释为泄漏对象数。

- 标题和预览的累计测量与布局数各记在本控件的整数字段中，工具区按原口径相加。指示层是平台 View，无应用字段或业务监听。点击与触控共用一个静态内部类实例，只保存弱宿主与指针编号。局部摘除、换代和关根均在移除视图前主动清除弱引用、两个监听并停用预览。保留旧控件无应用路径能回到工具区、同组视图或宿主。保留旧监听也无法再投递动作。
- 检查其他应用注册时，原有屏幕布局、延迟挂载、边距和普通按钮闭包同样捕获视图、Activity 或宿主。统一改为捕获弱引用或基本值。Activity 持有活动宿主，窗口挂载屏幕，事件处理期间才取强局部变量。原有布局结束后挂载、按钮代际校验与取消条件不变。编辑列到宿主、标记观察器与输入连接到编辑框已有弱持有。静态失效代理无捕获。帧调度由系统持有，flush 与 detach 取消回调，设备释放用例检查 pending 清空。UIKit 的控制器回指和闭包已使用弱引用，沿用原有退出断言。
- [设备断言](../../../../platforms/android/app/src/editorTest/java/lab/fluxion/basis/EditorDevice.java) 经 WindowTest.documentToolbar 检查局部摘除，经 EditorTest.registration 检查换代和直接关根。在新一帧之前核对旧工具区全部父视图、点击响应、弱宿主和旧 Host 字段。换代后新监听属于新宿主，动作累计仍为 1。未在本机执行 Android 设备断言。

## 结构门禁与反例

仓根执行 `bash scripts/check-android-owners.sh`。在干净克隆中设置 `BASIS_JAVA_DEPS` 指向主仓的 `_build/android-source-check`，使用其 JDK 17 和 API 35。Android 专用 CI 通过 `BASIS_ANDROID=required` 强制使用系统 JDK 17 和 SDK 平台 35。其余本地环境有上述编译依赖时随 G 运行。

[检查器](../../../../scripts/AndroidOwners.java) 用 JDK 17 自带 ASM 读取 main 全部 javac 输出，包含编译器合成字段与匿名类。检查叶对象的引用字段、所有 lambda 捕获描述符及注册和解除指令。工具区要求构造与退出写入同一预览的同一监听或空值。清点 Listener、Runnable、帧回调、输入代理和 span 注册。声明持有控件的根 Activity、Host 与平台内部字段不作控件回指，编辑列、排版和文本快照按现有字段分类。检查限定为当前应用的已编译字段和注册机制，不推断 ART 堆增长、可达时长或平台内部结构。当前 [16 个类、28 个引用字段、11 个捕获值、12 处监听及 6 处其他回调入口](owners.txt) 退出 0。

G 的四项故障分别恢复 Title、Preview 的外部实例字段、点击强捕获和退出漏清触控。另以 `bash docs/adaptive-content/evidence/cycle-3/qualify.sh` 编译普通按钮两种根及 androidTest，在独立副本中逐个注入 Object 类型的同组视图字段、监听的宿主别名、工具区闭包捕获、清错控件、边距强捕获及额外监听。每项在目标断言退出 1，复原后退出 0，见[脚本](qualify.sh)与[结果](qualify.txt)。

## 回放及环境

接口更新 `bash scripts/update-mbti.sh` [退出 0](mbti.txt)，无新增或改动的 .mbti。沿用 [c2 环境移交与命令](../cycle-2/run.md)，本机执行 `bash docs/adaptive-content/evidence/cycle-2/jni.sh` [退出 0](java.txt)，main、editorTest、JUnit 编译，4 项单测通过，桌面 JNI 对 A1、A2 各跑 32 轮，结束零会话。该验证未加载 Android View。本机缺 SDK、NDK、Gradle、adb 及 Android 设备。Q-10 仍需 `BASIS_ANDROID=required bash scripts/ci.sh` 和真实设备、辅助功能、远程固定环境追验。设备 XML 应包含 EditorTest.registration 和 WindowTest.documentToolbar 并通过，A1、A2 各 12/0/0、19/0/0。
