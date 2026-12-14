# 设备验收记录

## 未闭合缺陷

第 5 圈结论：**提请复评**（接受工作者对 M-04 4.1 本地收口与提请独立复评的提案）。**M-04 保持 `开放`**（`milestones: 3/4`），**R-05 保持 `开放`**（`risks: 4/5`），进度量 `真机已核实平台阶段对数(up)` 独立实测追加 `0`（序列 `0, 0`），`cycle` 进至 `5/8`。当前无未闭合的工程实现缺陷或验证缺口。

**R-05 外部准入阻塞（全部 5 类均经本圈独立复核确认缺失）**：
1. **已授权 iOS / Android 真机（`0/6`）**：`xcrun xcdevice list` 物理 iPhone `0`（仅 12 个模拟器），`xcrun devicectl list devices` 物理设备 `0`（2 条均为 `simulated`），`adb` 缺失。
2. **iOS 真机签名与安装**：`security find-identity -v -p codesigning` 有效签名身份 `0`，`platforms/ios/Basis.xcodeproj/project.pbxproj` 无 `DEVELOPMENT_TEAM`，`BASIS_BENCH_DEVICE` 未设置。
3. **Android SDK / NDK / Gradle / adb 与 API 35 模拟器**：`ANDROID_HOME`、`ANDROID_SDK_ROOT`、`ANDROID_NDK_HOME`、`JAVA_HOME` 均未设置，`adb`/`gradle`/`sdkmanager`/`avdmanager`/`emulator`/`ndk-build` 均缺失，`~/Library/Android/sdk` 与 `Android Studio.app` 不存在，`bash scripts/build-android.sh {counter,article,canvas}` 均在 `ANDROID_HOME` 前置检查退出 `1`。
4. **匹配交付提交 `cc7be6f` 的远端托管 CI 作业（Linux / macOS / Android）**：`git branch -r --contains HEAD` 与 `--contains cc7be6f` 均为空，`git ls-remote --refs origin` 仅含历史 `4b830816`/`26056112`（零匹配 `cc7be6f` 或 `HEAD`），`gh run list --commit` 均返回 `[]`。
5. **隔离自动填充与 Passkey 认证环境**：仓库内真实 `*.entitlements`、`assetlinks.json`、`apple-app-site-association` 数为 `0`，相关环境变量未设置，仅含离线合成夹具与 `login.invalid` 占位配置。

M-01 至 M-03 工程里程碑与 M-04 本地支持矩阵/缺口收口均已完结，**不代表 §7.2 任一阶段或项目真机验收通过**。在零新增付费与未经授权禁止推送、发布、修改外部配置或使用生产身份的硬约束下，本机循环已无进一步可执行下一步，移交独立评审按「复评与停止」裁定。

## 根因与范围

本步仅新增/更新 `docs/device-acceptance/` 下文档与证据（独立核实 `cc7be6faa26fc7f36d6ab09c46eec021a6bcc03f..HEAD` 在 `src/`、`platforms/`、`scripts/`、`moon.mod`、`moon.work`、`README.mbt.md`、`.github/workflows/ci.yml` 上零差异），未标 `待审`。按「验收的范围」不新建干净克隆重跑 24 分钟双 G（已由 c4 验收者在 `cc7be6f` 干净克隆独立跑通双 G 与独占三场景 44/44，且 c5 工作者已在同文件树重跑 `BASIS_IOS=required bash scripts/ci.sh` 退出 `0`），本圈独立核验交付锁、全部 5 类 R-05 探测、快速门禁/桌面编译检查、K2 原始数据逐字节复算、K1/K2 支持矩阵全量数值、复跑命令、脱敏与链接一致性。未改变编号要求、契约或取样口径。

1. **命中（预期 1 · 交付版本锁定、三上游、代码边界与 5 类 R-05 脱敏探测）**。独立核实 `cc7be6f..HEAD` 零代码漂移；三上游 `delta`（`fdbb1a366ce3d6f0c14a609d1eaed7fb3daeab03`）、`layout`（`aa7a0a9256890d2c204b3a7a5b3a4c9bd69b9bea`）、`locus`（`116f929ff7db6be05f254072a23500578aa8f9cd`）与 `.github/workflows/ci.yml` 锁定 SHA 一致且只读干净。独立运行 `bash scripts/update-mbti.sh`（零差异）、`bash scripts/test-native-host-gate.sh`（通过）、`python3 docs/app-facade/reference/packages.py`（9/9 通过）、`bash docs/credential-entry/evidence/cycle-2/verify-examples.sh`（通过）、`bash scripts/check-android-owners.sh`（28 类 0 违规）、`bash scripts/check-button-java.sh {counter,article,canvas}`（三模式零警告通过）与 `bash scripts/check-editor-java.sh`（27 项 + API 35 `View.java` 自动填充 ID 6 组通过）。独立复测全部 5 类 R-05 外部准入项，结论与 [c5 eligibility.txt](evidence/cycle-5/eligibility.txt) 一致。独立扫描 `docs/device-acceptance/` 全部 134 个文件，UUID 与 Apple 24 位 UDID 命中均 `0`；c5 新增 7 份文档/证据邮件、令牌、Team ID 扫描命中 `0`。
2. **命中（预期 2 · 双平台三阶段支持范围矩阵、指标一致性、复跑命令与无外推）**。独立审查[双平台三阶段支持范围矩阵](support-matrix.md)及更新后的[前项移交核对](handoff.md)：完整覆盖 §7.2 三阶段、双端及托管作业矩阵、Q-10 全部操作/错误/退出路径与全部指定性能/内存/资源指标，明确警示 A1 为模拟器且严禁外推真机或承诺 120 Hz。独立以 `python3 scripts/button-benchmark.py check ios simulator A1 ... --revision cc7be6faa26fc7f36d6ab09c46eec021a6bcc03f` 复算 `cycle-4` 三组原始记录（`counter.jsonl`、`article.jsonl`、`ios.jsonl`），均退出 `0` 且与归档报告逐字节一致；脚本逐项比对 `support-matrix.md` §4.2 全部 213 项指标与 JSONL 附加统计（stats 向量长 17/55/38、段落测量、`266/246/134448/226/256`、`refs=0×10`）零差异；核对 K1 关键数字（A1–A6 142、N1–N4 295/280、画布 80,732,160 像素、214/106/90、41 组 1,220 条）均与 `evidence/cycle-4/` 一致。逐条对照 `scripts/test-ios.sh`、`scripts/test-native-hosts.sh`、`scripts/button-benchmark.py` 与各阶段 `run.md` 核验 `support-matrix.md` §5 全部复跑命令，路径、参数与通过口径准确。独立扫描 `docs/device-acceptance/` 全部 14 份编写文档（排除按原文解析的 task 嵌入与历史快照），文件相对链接断链 `0`，c5 文档锚点断链 `0`（仅 c2 历史 `retro.md` 第 60 行保留旧锚 `#工作者提案-1`，非本步新增）。
3. **命中（预期 3 · 依据 R-05 实测给出无歧义处置）**。独立确认全部本地可执行工程与对照项已 100% 完结（M-01 至 M-03 `已完成`，M-04 本地矩阵/缺口/复跑文档完结），5 类 R-05 外部条件全缺；工作者保持 M-04 `开放`、不宣称验收完成并提请独立复评，处置无歧义。

**供独立评审参考**：
- 本任务 M-01 至 M-03 共闭合 8 项缺陷（c1 2 项、c2 3 项、c3/c4 3 项，均已独立先红后绿或正反复验关闭），交付源码 `cc7be6f` 在双 G、三场景 K1 与独占模拟器三场景 44/44 K2 上均无未闭合问题。
- 沿用 c3/c4 探索性记录：画布 K2 检查器在将单行 `frames` 缩为 2 条时仍接受；归档与 c3/c4 独立实采每行均保留 60 余帧原始显示间隔，未掩盖当前树中任何成员。

## 下一步要达成的结果

**进入运行期独立复评**（由主 agent 派发独立评审，进入方式「运行期复评」）。

独立评审须依据「复评与停止」和设计文档 R-05、编号要求 4，结合 [support-matrix.md](support-matrix.md)、[eligibility.txt](evidence/cycle-5/eligibility.txt)、本验收记录与 `retro.md` 历次预期核对结果（d0/d1、c1–c5），独立裁定：
1. 在当前授权边界与零新增付费、禁止擅自推送硬约束下，M-04 是否仍存在有依据、值得在本机继续执行的下一步；若不存在，是否按概念 7 判 **`停止尝试`**（非 `不可实现`，因核心目标未见技术不可达证据，系外部设备/签名/工具链/托管作业/隔离认证准入缺失），保存已完结的 M-01 至 M-03 工程交付、交付源码 `cc7be6f`、完整[支持范围矩阵与 5 类 R-05 缺口/复跑入口/恢复条件](support-matrix.md)交回负责人。
2. 如独立评审发现任一可在本机合法完成且被遗漏的阻塞项，则写明具体下一步、可二元判定预期与预计投入继续推进。

预计独立复评投入：10–20 分钟。下一轮可二元判定的预期：
1. 独立评审复核 c1–c5 预期核对历史、交付源码 `cc7be6f` 零漂移状态与 5 类 R-05 外部阻塞证据，并在账本给出明确裁定（`停止尝试` 或指出被遗漏且本机可合法执行的具体下一步）。
2. 若裁定 `停止尝试`，设计文档状态头更新为 `status: 停止尝试`、`cycle` 推进至 `6/8`，完整保留 M-01–M-03 成果、M-04 未完成状态、5 类 R-05 缺口与恢复条件，不虚报真机或项目验收通过。

## 门禁

交付源码 `cc7be6faa26fc7f36d6ab09c46eec021a6bcc03f`（Node 22.24.0、moonc 1.0.0-rc2+ca74ebe6d、Xcode 27.2、JDK 17.0.21.1、三上游与 `.github/workflows/ci.yml` 锁定 SHA 一致）：

- **已绿（不得退化）**：
  - c5 独立复验通过：`update-mbti.sh` 零差异、`test-native-host-gate.sh`、`packages.py`（9/9）、`verify-examples.sh`、`check-android-owners.sh`（28 类 0 违规）、`check-button-java.sh`（`counter`/`article`/`canvas` 三模式）、`check-editor-java.sh`（27 项 + API 35 `View.java` 自动填充 ID 6 组）、三场景 `button-benchmark.py check --revision cc7be6f...` 逐字节一致、134 文件 0 UUID/UDID、c5 链接/锚点 0 断链与 213 项指标 0 差异。
  - 沿用同源码 `cc7be6f`（零代码漂移）既有全量门禁：c4 干净克隆独立核验的 macOS `BASIS_IOS=required bash scripts/ci.sh`（17 分 8 秒，121×3、57/57 XCTest、336 注入、0 警告）、Linux `linux.sh`（7 分 8 秒，121×3、232 注入、0 警告）、`stage-three.py`、`stage-two.py`、`fixture-inputs.sh`、`canvas-jni.sh`、`negative-ios.sh`、`pixels.sh`、独占模拟器串行三场景 44/44 与 `qualify-{button,article,canvas}.py`；以及 c5 工作者同树重跑 macOS G 退出 `0`（16 分 36 秒，[mac-ci-summary.txt](evidence/cycle-5/mac-ci-summary.txt)）。
- **当前应红 / 外部阻塞（R-05）**：授权 iOS/Android 真机三阶段实测（`0/6`）、iOS 真机签名与安装、Android SDK/NDK/Gradle/adb 与 API 35 模拟器作业（本机 `build-android.sh {counter,article,canvas}` 均退出 `1`）、匹配 `cc7be6f` 的 Linux/macOS/Android 托管 CI 作业、隔离自动填充与 Passkey 认证实测。
- **完成应绿**：上述全部本地门禁 + R-05 全部 5 类外部准入项按 [support-matrix.md §5](support-matrix.md#5-r-05-外部准入逐项缺口复跑入口与恢复条件) 逐项实测通过。

## 工作者提案

（本圈已提请运行期独立复评；待独立评审裁定后再按需由后续工作者填写。）
