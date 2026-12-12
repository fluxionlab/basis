# keyed-editor 验收记录

## 未闭合缺陷

第 8 圈接受 M-03 步 4。当前无未闭合缺陷。iOS 实跑取得 1/3，Android 交付与跨端核对待步 5。M-03 和 R-05 仍开放。下文证据默认位于 evidence/cycle-8/。

**KE-C7-01，跨边界丢字段·platforms/ios，逃逸 B，原阻塞已关闭。** 097eba2 从聚焦空 B 标记 ni 后交接，业务仍确认 [0,2)，新系统输入框无标记，当前版本写“拟”滞留。见上圈 accept-repro.md。5a4c760 无编辑根。上圈 G 和原 testReplay 通过，交接与活动组合未交叉。此前首帧只装文本、选区和焦点，记录了未落实的组合。修复 bb3318e 后，原样测试与七路回归均通过。原输入长度上限和释放观察问题已在步内闭合，本次 testInputLimit 和 testRelease 再验通过。

## 根因与范围

1. 预期一命中。对照 App::reconnect、editor_decode、EditorColumn 和 BasisEditorField 的安装、同步及撤回路径。普通首挂为空组合，存续控件由实际输入状态决定是否接受回写，唯有换代首帧需还原存续行的活动组合。此处与 FR-03 退化标题框、KE-C2-01 和 KE-C3-01 业务刷新时序根因不同。旧回调、旧暂存和实际组合状态分别核验，未见复发。无方法偏离或冻结项变化。
2. 同例证据为 cycle-7/accept-probe.json、accept-variants-tests.json 及本圈 probe-red.json。前三路实测 (-1,-1) 与业务 (0,2) 不一致。独立在 bb3318e 隔离副本重放 c7 两个原片段，加入 256 单元边界，13/13 通过。用尾部 n😀i 组合分别选起点、代理对和末尾，各连续换两次宿主，核对每次交接后焦点、版本、文本、选区、标记、旧事件无效及暂存作废。再提交“你”、写“好”并无下一帧退出。见 accept-probe.sh、accept-boundary.m、accept-probe.json 和 accept-probe.txt。
3. 预期二命中。G 的三后端与 UIKit 七路结果一致。活动组合四路为 v2 [0,2)，已结束三路 v3 无标记，分别验证保留、取消、提交与有效回写。未就绪窗口重试、内部选区、局部释放和直接退出通过。独立核对 E1–E3 三后端与归档、93 条 UIKit 记录和真实注册与测试发现。原删行、错序、状态、计数和未知负例仍拒绝。交接判定另拒绝 7 处删行、6 对交换、56 处改单字段及未知行。见 accept-qualify.py 和 accept-qualify.txt。

## 下一步要达成的结果

M-03 步 5。接受工作者的后续提案。共用协调器和 UIKit 证据成立，剩余两组有明确的平台交付和分级复核口径。预计工作 15–35 分钟，验收 4–8 分钟。

1. Android Views 与 JNI 沿相同应用入口、真实编辑控件和同输入逐点核验 K1/K2。覆盖 E1–E3 的组合、焦点、身份、选区、回写版本、重排拒帧与恢复，以及 E4 对应的卸载、资源及无下一帧退出。实际命令、符号、控件和测试注册与执行相符，缺漏和错误可检出。
2. 完成跨端核对与分级移交。原有 K1/K2、E1–E4、KE2/KE3、KE-C7-01 及 G 不退化。保留 Android 强制作业及真实工程测试，列明缺项、命令和预期，真输入法与可重复注入分列。满足 M-03 及全部契约后交待审。

## 门禁

干净克隆 _build/keyed-accept8 的 bb3318e 执行 bash scripts/ensure-deps.sh、bash scripts/update-mbti.sh、git diff --exit-code、bash scripts/ci.sh 均退出 0。G 用时 220.36 秒，三后端各 43/43，模拟器编辑器 8/8，原两根各 9/9。见 accept-env.txt、accept-ci.txt。无应红的正例。错误与缺失输入仍须被拒。缺 SDK、NDK、JDK、Gradle、adb，Android 本机按 Clang/JNI 及 ABI 检查，专用环境以 BASIS_ANDROID=required bash scripts/ci.sh 实跑。Linux、Android 设备、双端真机及真实候选行为按约定移交 Q-10。

## 工作者提案

c9 M-03 步 5，产品检查点 `7c1e2da`，活动 20:37–20:55 约 18 分钟。提请 M-03 待审。按 UIKit 实跑、Android 工程和适用核验、跨端对照与分级移交三组，建议计 3/3。材料在 [evidence/cycle-9/](evidence/cycle-9/)。

1. Android editor 根采用共用 App、最终入口与 JNI 批次，按行实例保留 EditText。用 InputConnection、选区及组合标记通知采样，处理仅结束组合、换代恢复、拒帧、旧事件和提交中输入。E1–E4、七路交接与额外边界进入设备测试，覆盖控件注册、身份、物理边缘、计数与退出。Clang 通过三套配置的 12 个 JNI 方法、4 个回调。仓内临时 Java 17 与 API 35 编译桩补验了生产和测试类，JUnitCore 三项单测及本机真实 JNI 32 轮往返通过。详情、开发期编译错误与单测预期修正见 worker-notes.md 和 portable.txt。
2. G 207.43 秒退出 0，三后端各 43/43，三根真实 C11 与 ABI、K1/K2、E1–E4、KE2/KE3、KE-C7-01、iOS 设备链接及模拟器 8/8、9/9、9/9 通过。见 env.txt、ci.txt。UIKit 93 条和交接 7 条通过。独立按编译注解核验 Android 三个测试集，判定器可拦截缺项、错序、计数和未知记录，见 qualify.txt。Android 的 111 条平台格式及 XML 使用合成夹具验判定器，未算设备执行。Android 正式 SDK、NDK、Gradle 与设备实跑、Linux、远端 CI 和真机输入法候选等按 [run.md](run.md) 移交 Q-10。真机与阶段验收仍待独立实测。

建议按里程碑和终验契约在干净克隆独立复验，预计 4–8 分钟。无复评、换量或方法偏离提案，未向主 agent 提问。
