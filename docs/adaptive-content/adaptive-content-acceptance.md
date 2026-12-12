# 图文编辑页验收记录

## 未闭合缺陷

c3 **不接受** M-01 S2。AC-C2-01 关闭。K1 两组回放通过，新增门禁冲突阻塞 S2，M-01 恢复开放。A1 保留，A2 尚缺 G，进度 1/2。R-03 保持开放，暂缓 S3。

**AC-C3-01 · 阻塞 · 配置接线 · scripts**。按工作者[干净克隆说明](evidence/cycle-3/run.md)设置绝对路径 `BASIS_JAVA_DEPS`。在 adfb78d 执行 `bash scripts/ci.sh`，已拒绝 111 个预设故障，随后 [JNI return mismatch 退出 1](evidence/cycle-3/accept3.txt)。`Native.open` 的返回值故意从 int 改成 double，`CounterActivity.java:152` 的赋值先被 javac 拒绝，未触发要求的 C 与 JNI 原型冲突。CI 因未命中预期断言而退出 1，剩余用例未跑。违反要求 4 的既有门禁与新增门禁共存，属本步引入的门禁实现缺陷，符合概念 5、8。

## 根因与范围

- **AC-C3-01 逃逸 A，首次发现**。[隔离脚本](evidence/cycle-3/accept3-jni.sh)在相同 JDK 17、API 35 和 Clang 下，按[现有反例](../../scripts/test-host-failures.sh#L431)调用原生 runner。[对照](evidence/cycle-3/accept3-jni.txt)显示 e7e3d0a 和 27556e6 有无显式依赖均命中 C 原型冲突，adfb78d 只在嵌套环境不继承依赖时命中。原仓默认依赖位于根目录的 _build，隔离目录未复制它，工作者的默认跑法未覆盖同一个子进程同时启用两项检查。显式依赖会继承，Android 专用 CI 也通过 `BASIS_ANDROID=required` 强制执行[同一前置检查](../../scripts/test-native-hosts.sh#L15)，后者仅核对接线，本机未实跑。普查 [7 处嵌套 CI](../../scripts/test-host-failures.sh)，只有此处通过变更 Java 主源码要求特定 C 层失败，另四个 Java 反例直接检查编译后的所有权。此前 FR-01 为 README 发现遗漏，AC-C2-01 为控件回指，不属同根因。问题局限于本步门禁接线，完成条件有界，无须改变设计或复评。
- **预期 1 命中，AC-C2-01 关闭**。生命周期未闭合 · platforms/android，逃逸 A。旧 G 与点击和移除用例看不到两个控件各自保留的外部实例，[c2 诊断](evidence/cycle-2/accept2-owners.txt)在任务基线无此对，工具区加入后出现两对，违反项目画像 §3 与要求 4。对 27556e6 重做字段检查仍为 15 类、2 对，新检查也拒绝。修复 dac4b26 在 16 个类中为 0 对。沿编译产物查 28 个引用字段、11 个捕获值、12 处监听与 6 处其他回调。标题与预览仅持各自整数计数，指示层无业务引用。触控与点击只能经弱引用触达宿主。局部摘除、换代和直接关根均进入解除路径，清除该引用和两项监听，撤下控件并清除宿主的工具区字段。另查延迟挂载、屏幕布局、边距、普通按钮及编辑观察器。未发现本项应用字段或业务监听仍回持。四个门禁反例、六个工作者变体与[独立八个变体](evidence/cycle-3/accept3.py)均被拒，包括显式回持、数组、匿名监听器及错位解除。[编译结果与反例](evidence/cycle-3/accept3-owners.txt)。系统 View 内部引用和 ART 堆增长不在这一检查的结论内。
- **预期 2 的回放部分命中，完整 G 未命中**。干净克隆 adfb78d 与产品提交 dac4b26 的非文档内容一致。[复验日志](evidence/cycle-3/accept3.txt)显示三后端、C11、UIKit 的 A1 各 12/0/0、A2 各 19/0/0。A1 安全区与键盘同变拒收未推进基准，重试偏移 175，横屏为 462，保留 key 14。A2 取消、有效释放和后台切换共一次动作，强调色拒收基准仍为 9，重试到 10，深浅色切换期间累计求解 3、UIKit 排版 47。末端与回顶读序仅含可见行，局部摘除和关根均通过。保留 [c2 系统样式与聚焦对照](evidence/cycle-2/accept2-ui.txt)。页面未创建场景或指针路由。无方法偏离及编号要求取舍。
- **WL-03 保持关闭**。基线状态模型缺少安全区，首行进入状态栏，逃逸 C。[S1](evidence/cycle-1/accept.txt) 与本圈 A1 均已覆盖。
- 编译 Android 主源码、普通按钮及编辑设备测试。JUnit 4 项、桌面 JNI A1 和 A2 各 32 轮，退出无会话。缺 Android SDK、NDK、Gradle、adb 和设备，未执行 Android Views、设备释放断言、真机读屏及远程作业。无设备实测结论。

## 下一步要达成的结果

继续 M-01 S2。预计工作约 12–18 分钟，独立验收约 8 分钟。

1. 关闭 AC-C3-01。启用或缺少本机 Java 依赖时，既有 JNI 签名错配均由真实 C/JNI 原型不一致拒绝，不能被前置 Java 编译失败代替。专用 Android 作业仍须同时执行所有权、ABI、构建及设备检查。核对所有受影响的故障传播入口，保留空套件、缺产物、未知和编译失败拒绝。
2. 使用显式绝对路径 `BASIS_JAVA_DEPS` 的干净环境，G 全部适用项零警告通过。AC-C2-01 两处反例、监听捕获及退出清理的拒绝保持。A1、A2 在三后端、C11、UIKit 保持 12/0/0、19/0/0。达标后重新提交 M-01 待审及 R-03。

## 门禁

本圈红例为从干净克隆用 `BASIS_JAVA_DEPS=<主仓绝对路径>/_build/android-source-check bash scripts/ci.sh`，复现细节见[日志](evidence/cycle-3/accept3.txt)。修正后同命令须退出 0。原有 117 项故障及新增项均须命中各自预期，禁止跳过任一门禁。保留 `bash scripts/update-mbti.sh` 与生成接口核对、Java 单测及桌面 JNI，按[环境分级](evidence/cycle-2/run.md)移交专用 Android 作业、真机及远程复验。隔离脚本按本圈历史结果断言，修正后按上述目标核对当前提交。

## 工作者提案

M-01 S2 第一次续用，产品检查点 `dac4b26`，gpt-6.3-astra High。活动约 15 分钟，新增付费 0。M-01 标为待审，提请独立验收者核对 AC-C2-01、R-03 和 A1–2 进度 2/2。没有复评、换量或编号要求取舍提案，未向主 agent 提问。

1. 预期 1 的本机验证命中。JDK 17 上原诊断由 [15 类、2 对](evidence/cycle-3/red.txt) 变为 [16 类、0 对](evidence/cycle-3/green.txt)。标题和预览只保存基本类型计数，预览的点击与触控共用弱宿主监听。沿注册入口消除同类屏幕和普通按钮强捕获。对 [原编译结果](evidence/cycle-3/owners-red.txt) 和 [修复后的编译结果](evidence/cycle-3/owners.txt) 检查应用字段、捕获和注册，覆盖 28 个引用字段、11 个捕获值、18 处监听与回调调用。恢复任一控件持有、强闭包或漏清监听均在 G 被拒，另 [六种变体](evidence/cycle-3/qualify.txt) 均被拒。局部摘除、换代、直接关根的设备断言已补齐。[范围和排除依据](evidence/cycle-3/run.md) 说明系统 View 内部关系及未执行项。
2. 预期 2 命中。接口无改动，[完整 G](evidence/cycle-3/gates.txt) 退出 0、零警告，三个后端各 75 项、XCTest 19、9、9 项，117 个故障均被拒。三后端、C11、UIKit 均 A1 12/0/0、A2 19/0/0，保留动作、读序、拒收重试、纯色零额外布局与退出。Android 主源码与两套设备测试已编译，JUnit 4 项和[桌面 JNI](evidence/cycle-3/java.txt) A1、A2 各 32 轮通过。SDK、NDK、Gradle、adb 与 Android 设备缺失，未执行 Android 设备、真机和远程作业，沿用 [Q-10 移交](evidence/cycle-2/run.md)。

M-01 独立验收通过后建议执行 M-02 S3，复用同一工具区和编辑列，对照 A3 的多样式、字体回退、字号失效与同尺寸冷解。预计工作约 35 分钟、独立验收约 8 分钟。
