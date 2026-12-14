# 设备验收记录

## 未闭合缺陷

第 4 圈 **接受 M-03 3.1**：**M-03** 标为 `已完成`（`milestones: 3/4`），**R-04** 标为 `已退休`（`risks: 4/5`），阻塞缺陷 **DA-C3-03** 经独立先红后绿回归、同类普查、双端门禁 G 与独占模拟器三场景 44/44 实采复核正式关闭。当前里程碑切换至 **M-04**，无未闭合工程实现缺陷。

外部准入缺口继续按 [R-05 移交](handoff.md) 保留阻塞：真机已核实平台阶段对数 `0/6`（仅见模拟 iPhone 18 Pro/Pro Max，无已授权 iOS/Android 真机、无 Android SDK/NDK/Gradle/adb、无匹配交付提交的远端托管作业与隔离认证环境），M-03 工程里程碑完成不代表 §7.2 阶段或项目真机验收通过。

## 根因与范围

在仓内干净克隆 `cc7be6faa26fc7f36d6ab09c46eec021a6bcc03f` 独立核验（核实 `cc7be6f..HEAD` 在 `src`、`scripts`、`platforms`、`moon.mod`、`moon.work`、`README.mbt.md` 上零差异，三上游工作树干净且与 `.github/workflows/ci.yml` 锁定 SHA 一致）。以下本地证据均在仓根 `_build/da-accept-c4/`。未改变编号要求、契约或取样口径。

1. **命中（预期 1 · DA-C3-03 先红后绿回归与同类普查）**。代码审查与全仓检索确认：`platforms/ios/Counter.m` `ArticleDetail`（`_edge`、`_drag`）是全仓唯一 `gestureRecognizerShouldBegin:` / `velocityInView:` 方向锁（Android `ArticleDetail.java` 已按 touch-down 原点位移锁定，`Chart.m`/`Chart.java` 无速度方向锁，全仓 `platforms/ios/` 29 处 `__weak` 均单行单指针）；iOS `ArticleBenchmark.h`/`CanvasBenchmark.h`/`WindowGestureTests.m` 已补齐 `benchReady -> benchOpen -> benchCancel -> benchCommit -> benchReport` 与 `benchReady -> benchReturn -> benchReport` 阶段握手与诊断，Android `ArticleBenchmark.java`/`CanvasBenchmark.java` 已补齐失页/错序诊断并通过 `scripts/check-button-java.sh`（`counter`/`article`/`canvas` 三模式 JDK 17 + API 35 `javac -Werror -Xlint:deprecation` 零警告）。在独立临时克隆 `_build/da-accept-c4/red-check` 中仅回退 `platforms/ios/Counter.m` 至 `9dd2978`：`bash scripts/test-ios.sh ... article` 退出 65，`ArticleTests/testArticle` 与 `WindowGestureTests/testArticleEdge`（真实 `UIScreenEdgePanGestureRecognizer` 1500 pt/s 左边缘拖动）均失败；同一未修复 `Counter.m` 配新阶段握手执行 1500 pt/s 基准首拖负控时在 Stage 2 显式失败（`First left-edge cancel drag did not complete (benchCommit missing)`，退出 65，零 `SIGABRT` 崩溃）；恢复 `Counter.m` 至 `cc7be6f` 后同一 1500 pt/s 样本退出 0（1/1 通过），全量 `article` XCTest 3/3 通过且 `check-navigation.py ios` 通过（N1=28、N2=36、N3=60、N4=156，0 失败、0 未知）。
2. **命中（预期 2 · 独占模拟器串行三场景 44/44 与复算负控）**。在干净克隆 `cc7be6f` 上独占模拟器按 `counter`（13:26:46–13:30:50）、`article`（13:30:50–13:40:39）、`canvas`（13:40:39–13:47:28）顺序一次完成三组 44/44 实采（0 崩溃、0 删样、全部 `refs=0`），A1 iOS 27.2 模拟器、402 × 874 点、3 倍、60 Hz、Release：
   - `counter`：Basis 输入 p50/p95/p99 `16398/16713/16713 µs`、`0/20` 超时、`40` 指令/`2560` 字节/`20` 批；UIKit `16409/16714/16714 µs`、`0/20` 超时；同进程挂卸 2→10 堆变化 `−23,760` 对 `−22,864 B`；`qualify-button.py` 通过。
   - `article`：Basis 输入 `33165/33222/33222 µs`、`9/922` 超时（`0.98%`）、`1045` 指令/`67200` 字节/`485` 批；UIKit `16473/16564/16564 µs`、`0/875` 超时；堆变化 `+77,568` 对 `−31,376 B`（均有回落，短序列不排除长期增长）；`qualify-article.py` 拒绝 155 项 K2 负控并复原通过。
   - `canvas`：Basis 输入 `16550/16564/16564 µs`、`0/696` 超时、`233` 指令/`127064` 字节/`213` 批；UIKit `16551/16666/16666 µs`、`0/663` 超时；堆变化 `+18,864` 对 `+12,800 B`（均有回落）；`qualify-canvas.py` 拒绝 85 项 K2 负控并复原通过。
   - 另独立用 `button-benchmark.py check --revision cc7be6f...` 复算归档 [evidence/cycle-4/](evidence/cycle-4/README.md) 三份原始记录（`counter.jsonl`、`article.jsonl`、`ios.jsonl`），与归档三份报告逐字节一致。
3. **命中（预期 3 · 双 G、K1、负控、脱敏与链接）**。`update-mbti.sh` 零差异、`test-native-host-gate.sh` 通过；macOS G（`BASIS_IOS=required bash scripts/ci.sh`，17 分 8 秒，121×3、57/57 XCTest、336 注入、0 警告）与 Linux G（`linux.sh`，7 分 8 秒，121×3、232 注入、0 警告）均退出 0；`stage-three.py`（双端三后端 214 条、边界 106/90、E1–E4 四份提取文件与 `evidence/cycle-4/` 逐字节一致）、`stage-two.py`、`fixture-inputs.sh`、`canvas-jni.sh`、`negative-ios.sh`（缺字形与早释放各退出 65）与 `pixels.sh`（双画布左上角改 1 像素各退出 65、复原 5/5 通过）均退出 0。全目录 UUID 扫描零泄漏，交付文档全部相对链接有效。环境探测复核仅见模拟 iPhone，无 Android SDK/NDK/Gradle/adb（`build-android.sh canvas` 退出 1）。

M-03 全部缺陷卡片归档（均已关闭，保留备查）：

- **DA-C3-01（已关闭 · 复发 DA-C1-02）**。`生命周期未闭合·platforms/ios`，逃逸类别 A。`CanvasBenchmark.h` 同行多指针 `__weak` 致 `refs=2`，`c990925` 改为逐行声明；全仓 29 处 `__weak` 零同类，c3/c4 实采均 `refs=0`。
- **DA-C3-02（已关闭）**。`配置接线·scripts`，逃逸类别 A。离线嵌套故障夹具缺三份校验源输入致 HTTP 503，`d588be0` 复用校验源并保留损坏拒绝，`fixture-inputs.sh` 与双 G 均通过。
- **DA-C3-03（已关闭）**。`异步竞态·platforms/ios`，逃逸类别 B + A。根因：`UIScreenEdgePanGestureRecognizer` 在 `touchesMoved:withEvent:` 中早于 `UIPanGestureRecognizer` 更新速度/质心即回调 `gestureRecognizerShouldBegin:`，单步越迟滞时 `v=(0,0)` 拒绝合法左边缘返回，叠加 iOS `article` 基准两拖间无阶段握手触发 `ArticleBenchmark.h:249` `SIGABRT`。修复（`cc7be6f`）：`Counter.m` `shouldReceiveTouch:` 单行弱引用捕获触点起点、优先实时位移并回退 `translationInView:`/`velocityInView:`，`ArticleBenchmark.h`/`CanvasBenchmark.h`/`WindowGestureTests.m` 补齐阶段握手与诊断，`ArticleBenchmark.java`/`CanvasBenchmark.java` 补齐诊断。独立先红后绿回归、1500 pt/s 阶段握手负控与独占三场景 44/44 均通过，不阻塞。

**供复评参考**。沿用 c3 探索性记录：画布 K2 检查器在将单行 `frames` 缩为 2 条时仍接受；归档与 c3/c4 独立实采每行均保留 60 余帧原始显示间隔，未掩盖当前树中任何成员，不据此退回。

## 下一步要达成的结果

接受工作者进入 **M-04 4.1** 的提案，推进 **R-05** 收口核查。预计工作者 35–55 分钟，独立验收 25–35 分钟。

1. **锁定交付版本与全量环境准入复核（R-05）**：锁定当前最终交付源码版本，重新探测本机与可用远端全部外部条件（已授权 iOS/Android 真机、签名与安装能力、Android SDK/NDK/Gradle/adb 与模拟器、与交付提交匹配的 Linux/macOS/Android 远端托管 CI 作业、隔离自动填充与 Passkey 认证环境），记录脱敏探测命令与原始输出；严禁擅自推送、发布、修改外部配置或使用生产身份与新增付费资源。
2. **完整可执行工作与统一支持矩阵**：在锁定交付版本上核对三阶段 K1、K2 全部交付入口、对照指南、脚本、负控与最新证据的一致性（若改动任何代码或构建脚本须重跑完整双 G、K1 与独占三场景 K2；若仅补充 M-04 汇总、矩阵与探测证据且代码提交与 `cc7be6f` 一致，须核实代码无漂移并运行受影响检查与脱敏/链接核验），产出逐平台、逐阶段、逐指标的最终支持范围表与可复核证据索引（明确区分已实测本机/模拟器结论与未核验的真机/托管作业/系统能力项，不设无依据的 120 Hz 承诺，不用模拟器推算真机数据）。
3. **逐项缺口、复跑入口、恢复条件与 R-05 处置**：若外部设备、Android 工具链、托管作业或隔离认证仍不具备，逐项给出缺口条目、阻塞证据、精确复跑命令、预期通过标准与恢复前置条件，确认全部本地可做工作已完结后，按 R-05 与编号要求 4 **在工作者提案中明确提请独立复评**（不得宣称 M-04 或项目验收完成）。若任一外部条件新近具备，按 §7.2 与 K1/K2 顺序实际采集并纳入复算。

下一圈可二元判定的预期：
1. 锁定交付版本的三上游、工作树、`update-mbti.sh` 与代码边界核验通过，本机及远端全部 5 类 R-05 外部准入项均有当轮脱敏实测探测证据（零 UUID/身份/秘密泄漏）。
2. 交付一份完整的双平台三阶段支持范围与逐项缺口汇总文档，逐条关联可复核证据、精确复跑命令、通过口径与恢复条件，且所有引用文件、链接、提交号及关键指标均与原始实测一致、无模拟器外推真机结论。
3. 依据当轮 R-05 实测结果给出无歧义处置：若外部条件齐全则给出对应真机/作业的完整实测与 K1/K2 复算；若外部条件仍缺失则确认无遗漏本地可做项并提请独立复评。

## 门禁

本圈在干净克隆 `cc7be6f` 独立核验（Node 22.24.0、moonc 1.0.0-rc2+ca74ebe6d、Xcode 27.2、JDK 17.0.21.1、三上游匹配工作流固定 SHA）：

- **已绿（不得退化）**：`update-mbti.sh` 零差异、`test-native-host-gate.sh` 通过；macOS `BASIS_IOS=required bash scripts/ci.sh` 退出 0（17 分 8 秒，121×3、57/57 XCTest、336 注入、0 警告）；Linux `linux.sh` 退出 0（7 分 8 秒，121×3、232 注入、0 警告）；`stage-three.py`（4 份提取与归档逐字节一致）、`stage-two.py`、`fixture-inputs.sh`、`canvas-jni.sh`、`negative-ios.sh`、`pixels.sh`、`check-button-java.sh`（`counter`/`article`/`canvas`）全部退出 0；DA-C3-03 先红后绿回归与 1500 pt/s 阶段握手负控验证通过；独占模拟器串行 `counter`（44/44）、`article`（44/44）、`canvas`（44/44）及 `qualify-{button,article,canvas}.py` 全部退出 0。
- **当前应红 / 外部阻塞（R-05）**：授权 iOS/Android 真机三阶段实测（`0/6`）、Android 专用作业与设备加载（本机 `build-android.sh canvas` 因缺 `ANDROID_HOME` 退出 1）、匹配交付提交的 Linux/macOS/Android 托管 CI 作业、隔离自动填充/Passkey 认证实测。
- **完成应绿**：上述全部本地门禁 + R-05 全部外部托管作业、真机三阶段 K1/K2 配对实测与隔离系统能力核验（缺任一项均保持未完成并按 R-05 走独立复评）。

## 工作者提案

- **检查点与里程碑状态**：交付产物与证据检查点 `b3a60fb0ebd4169c596a4ed7ae5cab00ded9a07e`（锁定交付源码 `cc7be6faa26fc7f36d6ab09c46eec021a6bcc03f`，`cc7be6f..HEAD` 在产品源码、平台宿主、脚本与工作流上 **0 差异**）。因 **R-05** 全部 5 类外部准入条件均不具备，**M-04 保持 `开放`**（不标 `待审`，不宣称 M-04 或项目验收完成）。
- **本步完成了什么**：
  1. 锁定交付源码 `cc7be6f` 与三上游（`delta` `fdbb1a3`、`layout` `aa7a0a9`、`locus` `116f929`，与 `.github/workflows/ci.yml` 锁定 SHA 完全一致且只读干净），完成全部 5 类 R-05 外部准入条件的当轮脱敏实测探测，见 [c5 外部准入探测](evidence/cycle-5/eligibility.txt)（`xcdevice`/`devicectl` 物理 iPhone `0`、`security find-identity` 签名身份 `0`、`ANDROID_HOME`/`adb`/`gradle`/`sdkmanager` 缺失且 `build-android.sh {counter,article,canvas}` 均退出 `1`、`origin` 与 `gh run list` 匹配交付提交的托管 CI 作业 `0`、隔离自动填充/Passkey 环境 `0`）。
  2. 产出统一的[双平台三阶段支持范围矩阵与 R-05 缺口收口](support-matrix.md)并同步更新[前项移交核对](handoff.md)，逐平台、逐阶段、逐指标汇总 K1 与 K2（基于 `cc7be6f` 同版三场景 44/44 原始数据与 c4 独立验收交叉复核，无模拟器外推真机结论、无无依据 120 Hz 承诺），并逐项给出 5 类 R-05 缺口的阻塞证据、精确复跑命令、二元通过标准与恢复前置条件。
  3. 在最终文件树上完成本轮全量一致性与门禁复验：`BASIS_IOS=required bash scripts/ci.sh`（Node `v22.24.0`、MoonBit `1.0.0-rc2+ca74ebe6d`、Xcode `27.2`，16 分 36 秒，退出 `0`、零警告、121×3、57/57 XCTest、全量故障注入通过，见 [c5 macOS 门禁](evidence/cycle-5/mac-ci-summary.txt)）；`update-mbti.sh` 零差异、`test-native-host-gate.sh`、`button-benchmark.py check` 三场景逐字节复算、`check-button-java.sh`（3 模式）、`check-editor-java.sh`（27 项 + API 35 `View.java` 自动填充 ID）、`check-android-owners.sh`（28 类 0 违规）、`verify-examples.sh`、`packages.py`（9/9）及基于新鲜归档的 `desktop.sh`、`editor-jni.sh`、`canvas-jni.sh` 全绿（见 [c5 一致性检查](evidence/cycle-5/consistency.txt)）；自动化脱敏与链接/数值自查全清（134 文件 0 UUID、14 文档 306 相对链接 0 断链、207 项 K2 指标交叉核对 0 失败，见 [c5 自查](evidence/cycle-5/self-check.txt)）。
- **实际投入**：活动墙钟约 26 分钟（含独占模拟器运行 `BASIS_IOS=required bash scripts/ci.sh` 16 分 36 秒），用量无，新增费用 `0`；未推送、未发布、未改外部配置、未使用生产身份。
- **对照上一圈预期的自查**：
  1. 预期 1（锁定版本、三上游、`update-mbti.sh`、代码边界与 5 类 R-05 脱敏探测）：自查命中，见 [eligibility.txt](evidence/cycle-5/eligibility.txt) 与 [consistency.txt](evidence/cycle-5/consistency.txt)。
  2. 预期 2（双平台三阶段支持范围与逐项缺口文档、链接与数值一致、无外推）：自查命中，见 [support-matrix.md](support-matrix.md) 与 [self-check.txt](evidence/cycle-5/self-check.txt)。
  3. 预期 3（依据 R-05 实测给出无歧义处置）：自查命中，已确认全部本地可做工作完结且 5 类外部准入条件均缺失，明确保持 M-04 `开放` 并提请独立复评。
- **进度量本步值及来源**：`真机已核实平台阶段对数(up)` = `0`（来源：[c5 eligibility.txt](evidence/cycle-5/eligibility.txt)，已授权物理 iOS/Android 真机均为 `0`）。
- **复评与下一步提案**：**提请独立复评**（不建议换量）。理由：M-01 至 M-03 全部工程与本地对照工作以及 M-04 本地支持矩阵/缺口收口均已 100% 完结并通过完整门禁，零未闭合工程缺陷；剩余阻塞全部属于 R-05 外部准入条件（物理真机、iOS 真机签名、Android SDK/NDK/Gradle/模拟器、匹配提交的托管 CI 作业与隔离认证环境），在零新增付费与禁止擅自推送的硬约束下无法由本机循环继续推进。建议 c5 验收者按文档核验范围复查本轮探测、门禁摘录、支持矩阵与脱敏/链接一致性（预计 15–25 分钟），随后由独立评审依据「复评与停止」决定是否以 `停止尝试` 保存全部成果、缺口与恢复条件交回负责人（或若负责人补充外部准入条件则按 [support-matrix.md §5](support-matrix.md#5-r-05-外部准入逐项缺口复跑入口与恢复条件) 恢复执行）。
- **向主 agent 提过的问题及回答**：无。本步无代码修改与方法偏离。
