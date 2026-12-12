# 步 5 本机证据与复验

[运行与移交](../../run.md)给出正式命令。门禁记录在 env.txt 和 ci.txt。未安装 Android SDK、NDK、Gradle、adb，也无系统可用的 JDK。正式 Android CI 须按 run.md 在对应环境重跑。远端 CI、Linux、Android 设备与双端真机、真实中文候选均不在本机通过项内。

## 额外的本机核验

源码编译使用仓内 `_build/android-source-check` 临时工具。只使用公开免费包，未改系统设置。运行 `bash docs/keyed-editor/evidence/cycle-9/portable.sh` 及 `python3 docs/keyed-editor/evidence/cycle-9/qualify.py`。须先执行 G 生成本仓归档、两套 Java 输入和本机 UIKit 记录。在干净副本复核时可将本机临时工具目录链接到副本的同一路径，或按以下列表放置依赖。

- Corretto 17.0.21.1.2 macOS arm64 发行包在仓内解压至 `jdk/Contents/Home`，核对发布者校验和。使用 [Sable 的 API 35 公开编译桩](https://github.com/Sable/android-platforms/tree/master/android-35) 中的 android.jar 作为 api35.jar，不混充 NDK 或设备。首次通过 Gitiles 获取编译桩时传输中断，改用镜像。Java 编译器用的 BuildConfig 只提供原按钮测试的 ROOT 常量。
- Maven Central 的 JUnit 4.13.2 与 hamcrest-core 1.3 放入 junit.jar、hamcrest.jar。Google Maven 的 AndroidX Test core 1.6.1、ext.junit 1.2.1、runner 1.6.2 从 AAR 提取 classes.jar，分别放入 core-1.6.1.jar、junit-1.2.1.jar、runner-1.6.2.jar。annotation 1.3.0 放入 annotation.jar。首次独立编译的 Kotlin 注解缺项由完整 Java 注解依赖替代，Android Gradle 仍按工程声明解析。
- portable.txt 是 `javac -Werror` 编译、JUnitCore 实跑 3 个纯 Java 单测、javac -h 声明与 Clang 严格编译、`-Xcheck:jni` 装入本机动态库实跑 32 轮的结果。Portable.java 只检查 JNI 的真实上下行字段、提交、旧代拒绝与会话退出，不替代 Android 控件。
- compile-red.txt 中唯一的工程编译错误是 DexFile 无 AutoCloseable，已改为 finally 关闭。edge-oracle.txt 来自编写新用例时误判 48.01 × 2.51 的物理边缘，修正为 121，补查 48.001 × 2.51 与起点同舍入到 120 时拒绝，最终通过见 portable.txt。两处均属本步新增测试开发期问题。
- qualify.txt 使用 javap 从已编译测试的 JUnit 注解独立取得人口，用合成 XML 核验漏测、重复和未知项。平台日志判定使用本次 C11 和 UIKit 实跑记录，对 Android 的附加行和计数只生成判定器夹具，核验顺序、删除、错字段、计数与未知记录，未作为平台通过证据。

## 核对范围

- Android 常规 editor 构建与测试构建都沿原 App、C11 与唯一 JNI 库。已有 counter、pairs 两根保留原按钮回调。编辑器显式选择另一提交回调。C11 校验 Order、Box、Value 后一次回调传输本次确认顺序、行代数、变化框与可选 UTF-16 值。空字符串与无赋值分开。Snapshot、Move 使用控件捕获的代数与行 tag，旧宿主和已删除行各经固定反例检验。
- 仅当编辑器换代时需要回填已有焦点和组合。首帧未挂窗提前拒绝，安装失败撤下未发布的列。存续行不做重新聚焦，应用回写前重新读取控件。文本、选区、焦点和组合单独促发采样，以最后的快照去回声。覆盖原连接跨拒帧和重排继续输入、仅结束组合、提交时到达的新输入、延迟更新、256 个 UTF-16 单元与内部选区、多次换代及无下一帧退出。
- E1–E3、交接和 E4 由 EditorTest 读取生成输入并核对实际 View、状态、释放和分层计数。额外 KE2、KE3 仍在设计规定的内存和归档口径核验。设备上的控件类集合从应用 DEX 枚举，核对实际注册对象。执行结果按 Gradle XML 和逐行日志复验，未识别和遗漏须失败。专用平台实跑结果仍待 Q-10。
