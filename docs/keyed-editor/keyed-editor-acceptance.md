# keyed-editor 验收记录

## 未闭合缺陷

第 9 圈已完成。M-03 三组通过，R-05 按 Q-03 本机工程口径退休。没有未闭合缺陷。以下证据默认在 [evidence/cycle-9/](evidence/cycle-9/)。

**KE-C7-01，跨边界丢字段·platforms/ios，逃逸 B，原阻塞已关闭。** 097eba2 从聚焦空 B 标记 ni 后交接，业务仍确认 [0,2)，新系统输入框无标记，当前版本写“拟”滞留。基线 5a4c760 无编辑根。原 G 和 testReplay 未交叉交接与活动组合。见 cycle-7/accept-repro.md。bb3318e 修复新宿主首帧恢复，cycle-8/accept-probe.json 已复验活动与结束两类交接、非零起点、不同选区、重复交接及销毁。c9 再核对 UIKit 七路与原回归通过。Android 的交接与边界用例已编译，设备执行待 Q-10。

## 根因与范围

1. 预期一命中。沿 App、最终入口、共享 editor_decode、JNI 的 apply_editors 和 snapshot、EditorColumn 的控件安装与采样、CounterActivity.Host 的提交和交接核对。业务键和行 tag 相互独立。存续控件原地重排，编辑时区分实际文本、选区、焦点和组合标记，提交期间重读，旧回调按宿主和行拒绝。逐项检查 EditorTest 的 E1–E4、交接、原连接、输入边界和提交中输入，以及同一列的局部摘除和直接退出。设备用例对照 DEX 的 EditText 子类和实际注册对象。未发现遗漏现有入口或前述缺陷复发。未改变决定或证明口径。
2. 以本次生成物独立重编 Java 生产和测试类、JNI 头和桌面动态库，BoundsTest 3/3、32 轮桌面往返通过。另用 AcceptReplay.java 沿真实 JNI 入口重放本次 C11 归档的 E1–E4 动作，逐步核对事件接受、拒帧、提交次数和 3051 个诊断值。96 步、14 次关闭及初始重复拒绝通过，最终会话为零。见 accept-portable.txt、accept-replay.txt。编译桩和桌面往返不证明设备行为。
3. 预期二命中。K1 的 E1 18、E2 19、E3 45 步及退出和重复拒绝与 UIKit 共 93 条一致。KE-C7-01 七路通过。K2 的五种 ListPatch、实际协议与 ABI、计数、E4 的 14 步、销毁、KE2 的 50 步、KE3 的 139 步及 E3 非法输入均通过。复核编译注解的 3、6、6 项测试发现，删减、重复、未知 XML 均拒绝。UIKit 及 Android 格式的漏行、错序、改字段、错误快照计数和未知行均被检出。Android 的 111 行和 XML 属判定器夹具。见 accept-ci.txt、accept-qualify.txt。已核对强制平台分派和 [运行与移交](run.md)。无新验证缺口，无取舍或方法偏离。

## 下一步要达成的结果

接受终验提案。核心目标 1、2 和编号要求 1–4 在约定本机口径全部成立。M-01 至 M-03 已完成，风险全部退休，无下一圈。主 agent 总结并按任务接力。Q-10 依 run.md 补实测，保留工程与阶段验收的区别。

## 门禁

干净克隆 _build/keyed-accept9 检出 7c1e2da，依赖与启动状态见 accept-env.txt。bash scripts/ensure-deps.sh、bash scripts/update-mbti.sh、git diff --exit-code、bash scripts/ci.sh 退出 0。G 217.52 秒，三后端各 43/43，三根 C11 与 ABI、三种 JNI 配置各 12 方法和 4 回调、iOS 设备目标链接、模拟器编辑器 8/8、按钮两根各 9/9 通过。故障注入按预期拒绝。上游干净。无应红正例。

本机缺 Android SDK、NDK、Gradle 和 adb。Linux、固定 CI 上游提交、远端作业、正式 Android 两个 ABI 与设备实跑、真机中文候选和性能仍待 Q-10。按 run.md 分别执行 bash scripts/ci.sh、BASIS_IOS=required bash scripts/ci.sh、BASIS_ANDROID=required bash scripts/ci.sh，核对 XML、逐点日志和候选操作。未宣称真实候选、整阶段或项目通过。

## 工作者提案

c9 M-03 步 5，产品检查点 `7c1e2da`，活动 20:37–20:55 约 18 分钟。提请 M-03 待审。按 UIKit 实跑、Android 工程和适用核验、跨端对照与分级移交三组，建议计 3/3。材料在 [evidence/cycle-9/](evidence/cycle-9/)。

1. Android editor 根采用共用 App、最终入口与 JNI 批次，按行实例保留 EditText。用 InputConnection、选区及组合标记通知采样，处理仅结束组合、换代恢复、拒帧、旧事件和提交中输入。E1–E4、七路交接与额外边界进入设备测试，覆盖控件注册、身份、物理边缘、计数与退出。Clang 通过三套配置的 12 个 JNI 方法、4 个回调。仓内临时 Java 17 与 API 35 编译桩补验了生产和测试类，JUnitCore 三项单测及本机真实 JNI 32 轮往返通过。详情、开发期编译错误与单测预期修正见 worker-notes.md 和 portable.txt。
2. G 207.43 秒退出 0，三后端各 43/43，三根真实 C11 与 ABI、K1/K2、E1–E4、KE2/KE3、KE-C7-01、iOS 设备链接及模拟器 8/8、9/9、9/9 通过。见 env.txt、ci.txt。UIKit 93 条和交接 7 条通过。独立按编译注解核验 Android 三个测试集，判定器可拦截缺项、错序、计数和未知记录，见 qualify.txt。Android 的 111 条平台格式及 XML 使用合成夹具验判定器，未算设备执行。Android 正式 SDK、NDK、Gradle 与设备实跑、Linux、远端 CI 和真机输入法候选等按 [run.md](run.md) 移交 Q-10。真机与阶段验收仍待独立实测。

建议按里程碑和终验契约在干净克隆独立复验，预计 4–8 分钟。无复评、换量或方法偏离提案，未向主 agent 提问。
