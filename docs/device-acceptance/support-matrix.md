# 双平台三阶段支持范围矩阵与 R-05 缺口收口

本报告在交付源码修订 `cc7be6faa26fc7f36d6ab09c46eec021a6bcc03f`（分支 `codex/basis-integration`）上锁定全部本地可运行证据，汇总按[架构指南 §7.2](../mobile-architecture-overview.md#72-逐阶段提供运行证据)推进的三阶段 K1/K2 支持范围、指定指标实测值，以及 R-05 全部 5 类外部准入缺口的阻塞证据、复跑入口、通过口径与恢复条件。

> **核心验收状态**：全部本地可执行工程与对照工作（M-01、M-02、M-03 及三阶段本机/模拟器门禁与对照）均已完成且零代码漂移；**但双端授权真机（`0/6` 真机平台阶段对）、iOS 真机签名、Android SDK/NDK/Gradle/adb 与模拟器、匹配交付提交的远端托管 CI 作业、以及隔离自动填充/Passkey 认证环境均不具备**。依据任务价值判断与 R-05，当前 **M-04 保持未完成**，不得由模拟器推算真机数据，不作任何无真机依据的 120 Hz 或跨平台性能承诺。

---

## 1. 交付版本、上游与工具链锁定

当轮脱敏探测见 [c5 外部准入探测](evidence/cycle-5/eligibility.txt)，本地一致性核验见 [c5 一致性检查](evidence/cycle-5/consistency.txt)，本轮完整门禁摘录见 [c5 macOS 门禁](evidence/cycle-5/mac-ci-summary.txt)。

| 锁定项 | 实际值 | 核验状态 |
|---|---|---|
| 交付源码提交 | `cc7be6faa26fc7f36d6ab09c46eec021a6bcc03f` | `cc7be6f..HEAD` 在 `src/`、`platforms/`、`scripts/`、`moon.mod`、`moon.work`、`README.mbt.md`、`.github/workflows/ci.yml` 上 **0 差异** |
| 工作分支 | `codex/basis-integration`（仅本地检查点） | 远端跟踪分支及 `origin` 引用头命中数均为 `0` |
| 上游 `fluxionlab/delta` | `fdbb1a366ce3d6f0c14a609d1eaed7fb3daeab03`（tree `9eacd48aa7e25069464c663fae9ccab18d4e636d`） | 与 [CI 工作流](../../.github/workflows/ci.yml) 锁定 SHA 完全一致，只读工作树干净 |
| 上游 `fluxionlab/layout` | `aa7a0a9256890d2c204b3a7a5b3a4c9bd69b9bea`（tree `b65a4da99c9354ab9258dcc4c7803987b611aeac`） | 与 [CI 工作流](../../.github/workflows/ci.yml) 锁定 SHA 完全一致，只读工作树干净 |
| 上游 `fluxionlab/locus` | `116f929ff7db6be05f254072a23500578aa8f9cd`（tree `87d98d96376bc893fdedf6ca51e1f2ffb6294426`） | 与 [CI 工作流](../../.github/workflows/ci.yml) 锁定 SHA 完全一致，只读工作树干净 |
| MoonBit 工具链 | `moonc v1.0.0-rc2+ca74ebe6d`（`moon 0.1.20261207`） | 对齐 CI `MOONBIT_INSTALL_VERSION`；`update-mbti.sh` 零差异 |
| Node / Clang / Xcode | Node `v22.24.0`（`_build/da1/darwin/bin` 对齐 CI Node 22）、Apple Clang `21.0.0`、Xcode `27.2`（`27B52`） | 本机 macOS arm64 + iOS 27.2 模拟器 |
| 桌面 Java / 本地 Linux 容器 | JDK `17.0.21.1` + API 35 类路径；Docker `29.8.2`（Debian 12 `linux/aarch64` Clang 14 容器） | 仅作桌面编译/JNI 与本地 arm64 Linux 回归，**不可替代 Android 专用作业或托管 `ubuntu-latest`** |
| 新增付费与外部修改 | 费用 `0`，无推送、无发布、无外部配置变更、无生产身份 | 严格遵守价值判断与权限边界 |

---

## 2. 双平台 × 三阶段支持范围总矩阵

下表严格区分**已在锁定版本实测通过的工程/模拟器范围**与**因 R-05 外部条件缺失而未核验的范围**。只有某阶段同时取得对应平台的 K1 与 K2 实测且全部通过，方可授予该平台的阶段支持结论。

| 运行平台 / 作业目标 | 阶段 1 · 入口与按钮（`counter`、`pairs`） | 阶段 2 · 编辑、窗口、图文、导航与认证（`editor`、`windowed`、`article`） | 阶段 3 · 画布与整机资源/关根（`canvas`） | 总体判定与边界说明 |
|---|---|---|---|---|
| **同构 3 后端 + C11 归档**（`native`/`js`/`wasm-gc` + ISO C11） | **已本机核验**：README 3 后端、6 根 ABI 单一初始化、两根 6 步 + 39 恢复 + 176 边界 + FR03 4 行、1000 次挂卸、14 错事件/60 错帧拒绝 | **已本机核验**：E1–E4（93+7）、W1–W4（32/1000/10000 行）、A1–A6（142 条）、N1–N4（295 条）、F=9/Passkey 25 路 86 快照；41 组 1,220 条三后端一致 | **已本机核验**：E1–E4 214 条共同记录、106 内存边界、90 C11 边界、单帧提交上限与严格清理诊断 | 仅证明同构逻辑与 C11 桥接；不证明系统控件、真实输入法或真机性能 |
| **本地 Linux arm64 容器**（Debian 12 Clang 14 + Node 22） | **已本机核验**：`linux.sh` 退出 0（121×3、6 根归档、232 注入、0 警告） | **已本机核验**：41 组 1,220 条编辑/图文/导航 C11 与三后端一致 | **已本机核验**：214 条画布共同记录与 90 边界一致 | [c4 Linux 门禁](evidence/cycle-4/linux-ci.txt)（7 分 7 秒）；不可替代托管 `ubuntu-latest` |
| **远端托管 Linux（`ubuntu-latest`）** | **未核验（R-05 阻塞）** | **未核验（R-05 阻塞）** | **未核验（R-05 阻塞）** | 缺同提交托管作业运行记录（`origin` 与 `gh run list` 命中 `0`） |
| **本机 macOS arm64 + iOS 27.2 模拟器（A1）** | **已模拟器核验**：K1 两根 9+9 XCTest / 39 恢复 / 4 FR03 + K2 44/44 配对与 `qualify-button.py` | **已模拟器核验**：K1 31+3 XCTest、E1–E4/W1–W4/A1–A6/N1–N4、DA-C3-03 回归 + K2 44/44 配对与 `qualify-article.py`（155 负控） | **已模拟器核验**：K1 5 XCTest、4 组全量像素对照与 1 像素负控、`negative-ios.sh` + K2 44/44 配对与 `qualify-canvas.py`（85 负控） | 57/57 XCTest、336 注入、0 警告；详见 [c4 证据](evidence/cycle-4/README.md) 与 [c5 门禁](evidence/cycle-5/mac-ci-summary.txt)。**不代表真机或托管 `macos-latest`** |
| **远端托管 macOS（`macos-latest`）** | **未核验（R-05 阻塞）** | **未核验（R-05 阻塞）** | **未核验（R-05 阻塞）** | 缺同提交托管作业运行记录 |
| **已授权 iOS 真机（B1）** | **未核验（R-05 阻塞）** | **未核验（R-05 阻塞）** | **未核验（R-05 阻塞）** | 缺已授权物理 iPhone（`devicectl physical=0`）与签名身份（`valid_codesigning_identities=0`）；设备目标仅完成无签名 arm64 链接 |
| **Android 桌面编译 / Clang JNI / JDK 17** | **已桌面核验**：Clang JNI 符号、21 方法/7 回调、`CounterTest` 6 项编译、4 JUnit、`desktop.sh` 真实 JNI 往返 | **已桌面核验**：`EditorTest`/`WindowTest`/`PasskeyTest` 27 项 + `ArticleTest`/`NavigationTest`/`SystemBackTest` 4 项编译、28 类所有权 0 违规、API 35 `View.java` 自动填充 ID 6 组、`editor-jni.sh` 13 调用端 | **已桌面核验**：`ChartTest` 6 项编译、`canvas-jni.sh`（E1/E2/E4 `-Xcheck:jni` 与 2 负控） | 仅验证源码编译、静态所有权、JNI 符号与 JVM 传输；**未构建 APK、未链接 NDK、未运行 ART/Views** |
| **Android API 35 x86_64 模拟器 / 托管作业（C1）** | **未核验（R-05 阻塞）** | **未核验（R-05 阻塞）** | **未核验（R-05 阻塞）** | 缺 Android SDK/NDK/Gradle/adb（`build-android.sh` 全部退出 1）及托管 `ubuntu-24.04` 作业 |
| **已授权 Android arm64-v8a 真机（D1）** | **未核验（R-05 阻塞）** | **未核验（R-05 阻塞）** | **未核验（R-05 阻塞）** | 缺授权物理 Android 设备、adb 与 SDK 工具链（含 API 30–32/33/34+ 系统返回分支实测） |
| **隔离自动填充与 Passkey 认证环境** | 不适用 | **未核验（R-05 阻塞）** | 不适用 | 仓库仅含离线合成夹具与 `login.invalid` 示例配置，无获准关联域、测试账号与验证服务 |

---

## 3. K1 功能、增量、生命周期与前项移交逐项核对

下表对应任务 Q-10 明列的全部操作、错误与退出路径及 [Q-01 至 Q-09 移交表](handoff.md)，区分已核验证据与未核验项。

| 阶段 / 来源 | 覆盖对象与操作路径 | 已在 `cc7be6f` 本机核验的证据 | 仍待外部环境追验（R-05） |
|---|---|---|---|
| **Q-09 门面** | `version()`、README 3 后端两用例、包边界（`button_native` 仅 native）、6 根单一初始化、调用方替换根 | [packages.py 9/9 通过](evidence/cycle-5/consistency.txt)；双 G 121×3 零警告；6 根 `moonbit_init=1 fixture=0` | 远端 Linux/macOS/Android 托管作业同版执行；Android 6 个普通 APK 安装启动；iOS 签名自选 Bundle ID 安装 |
| **阶段 1 · Q-01/Q-02 按钮与恢复** | `counter`（0→1→3）与 `pairs`（10→12→16）、单变色不布局、连点单次提交、空闲不提交、S1–S5（39 恢复、FR02 176 边界、FR03 4 标题）、14 错事件/60 错帧、1000 次挂卸、无下一帧关根 | [c4 双 G](evidence/cycle-4/README.md)（iOS 9+9 XCTest、`check-platform-replay.py` 0 失败 0 未知）；[c5 桌面编译与 JNI](evidence/cycle-5/consistency.txt) | 授权 iOS/Android 真机点击与物理旋转；Android `BoundsTest`/`CounterTest` 实际 `.so` 加载、配置重建与旧回调 |
| **阶段 2 · Q-03 稳定键编辑** | E1–E4 93 条 + 7 交接；中文 `ni` 组合中重排、拒帧后重试再选「你」、焦点与 UTF-16 选区保留、过期回写无效、组合态取消/关根 | [c4 stage2 回放](evidence/cycle-4/stage2.txt)（C11 与 UIKit 93+7 全通）；[c5 Android 编译](evidence/cycle-5/consistency.txt) | 双端授权真机开启真实中文拼音输入法候选窗口验证选词、取消、保留 `ni`、宿主交接与系统重建；Android `EditorTest` 设备运行 |
| **阶段 2 · Q-04 窗口化列表** | 32/1,000/10,000 行头插、变高、反向惯性滚动、焦点离屏保留、锚点恢复、拒帧重连；活跃行数/布局节点受窗口约束 | [c4 stage2 回放](evidence/cycle-4/stage2.txt)（iOS 2×/3× 各 342 帧 27 退出、15 像素边缘、70 发布时序、惯性滚动全通） | Android 2×/3× 共 684 帧 54 退出及实机密度 56 项边界；双端真机普通 `windowed` 惯性滑行与资源趋势 |
| **阶段 2 · Q-05 图文与环境** | A1–A6（12/19/8/11/17/75）；安全区、停靠键盘避让、288×96 插图异步回填与截断重试、字号、深浅色、前后台、旋转 | [c4 stage2 回放](evidence/cycle-4/stage2.txt)（A1–A6 及横屏键盘/图像焦点交错在内存、C11、UIKit 全通） | 双端真机物理旋转、系统键盘/字号/主题切换、真实 VoiceOver/TalkBack 读序与离屏不暴露；Android `WindowTest.articleFocus` 设备运行 |
| **阶段 2 · Q-06 交互导航** | N1–N4（内存/C11 295 条、iOS 280 条）；详情左边缘与抽屉下拖半程取消再确认、只卸载一次、触觉能力/请求分离、模态读屏隔离与焦点逐层恢复 | [c4 回归](evidence/cycle-4/regression.txt)（闭合 `DA-C3-03` 零速左边缘方向锁，先红后绿与 1500 pt/s 负控通过）；iOS `article` 3/3 XCTest 与 N1–N4 全通 | 双端真机真实触觉震感、VoiceOver/TalkBack 模态隔离与焦点返回；Android API 30–32、33、34+ `SystemBackTest`（含真实预测返回手势）与 `NavigationTest.overlayGeometry` 设备运行 |
| **阶段 2 · Q-08 验证码与 Passkey** | 合成 OTP 仅填目标 B（F=9 步 1 退出、W=8 步复用清提示）、API 35 `View.java` 自动填充 ID 重置；Passkey 25 路径/86 快照（服务确认一次、取消/不可用/错误/迟到无效） | [c4 双 G](evidence/cycle-4/README.md)（`check-code-entry.py`、`passkey-journey.py` 全通）；[c5 API 35 与示例校验](evidence/cycle-5/consistency.txt) | 隔离授权环境上的真实系统自动填充建议、真实 Associated Domains / Digital Asset Links、系统 Passkey 选择器与真实测试验证服务端到端核验 |
| **阶段 3 · Q-07 画布与关根** | E1–E4（214 共同、106/90 边界）；图表拖动、白板增删撤销、双指交错与滚动抢占、删除最后图元、倍率翻倍与背板丢失、共享段落「甲」晚释放、带捕获无后续帧关根、严格诊断 `is_strictly_clean()` | [c4 回放](evidence/cycle-4/replay.txt)、[单像素负控](evidence/cycle-4/pixels.txt)（4 组 80,732,160 像素对照、双画布 1 像素修改均退出 65）、[iOS 故障](evidence/cycle-4/negative-ios.txt)、[桌面 JNI](evidence/cycle-4/desktop.txt) | 双端真机真实多指、滚动抢占、VoiceOver/TalkBack 实机播报与自定义动作、物理旋转/前后台、反复挂卸与背板恢复；Android `ChartTest` 6 项及 12 组 `ChartLoss` 与同机 Bitmap 像素对照 |

---

## 4. K2 原生对照与全量指定指标表

### 4.1 固定采集协议与口径声明

- **样本结构**：每平台每阶段每变体（`basis` 对 `native`，原生独立持有系统控件与状态）均采 **44 行**：2 次预热（`index = -1, 0`）、10 次正式进程冷启（`index = 1..10`，奇数 `basis` 先、偶数 `native` 先）、1 组单进程连续 10 次挂卸（`index = 11, round = 1..10`）。预热与正式不混用，失败不删样。
- **统计复算口径**：正式 10 次样本分位数取升序第 $\lceil p \times 10 \rceil$ 项，因此 **p50 = 第 5 项、p95 = p99 = 第 10 项（最大值）**；小样本（$n = 10$）不能推断总体尾部或真机分布。显示超时判定为连续 `CADisplayLink` / `Choreographer` 回调间隔超过上次预算 1.5 倍，分母为活动窗口内观测间隔数，不等于 GPU/合成器帧统计。时间单位均为微秒（`µs`），iOS 用 `systemUptime`、Android 用 `elapsedRealtimeNanos` / `Process.getStartElapsedRealtime`，两端不横比。
- **数据来源与双次交叉核对**：下表精确数值引自锁定提交 `cc7be6faa26fc7f36d6ab09c46eec021a6bcc03f` 的归档原始数据（[cycle-4 原始记录](evidence/cycle-4/README.md)），并已于 c5 通过 `button-benchmark.py check --revision cc7be6f...` 逐字节复算一致（[c5 一致性检查](evidence/cycle-5/consistency.txt)）；另在 c4 独立验收的干净克隆中独立重采三组 44/44 全部一次通过（0 崩溃、0 删样、全部 `refs=0`，见 [验收记录](device-acceptance-acceptance.md#根因与范围)）。

### 4.2 本机 iOS 27.2 模拟器（A1）实测指标总表（402 × 874 pt，3×，60 Hz，Release）

> 警告：以下数据均来自 **macOS arm64 上的 iOS 27.2 模拟器 A1**，包含 XCUITest 启动与宿主虚拟化开销，**严禁用于推算真机延迟、内存、长帧比例或刷新率**。

#### 阶段 1 · 按钮（`counter`：0 → 点击一次 → 1；[原始数据](evidence/cycle-4/counter.jsonl) · [复算报告](evidence/cycle-4/counter-pair.txt) · [负控](evidence/cycle-4/counter-negative.txt)）

| 指标 | Basis（A1 模拟器） | UIKit 原生对照（A1 模拟器） | 口径与备注 |
|---|---|---|---|
| 冷启动 `cold_us`（p50 / p95 / p99，µs） | `1,376,477 / 1,399,995 / 1,399,995` | `1,375,266 / 1,387,593 / 1,387,593` | XCUITest `launch` 前至 `main` |
| 首个可操作帧 `ready_us`（p50 / p95 / p99，µs） | `1,629,697 / 1,653,003 / 1,653,003` | `1,623,400 / 1,652,692 / 1,652,692` | `launch` 前至首次可交互显示回调 |
| 挂载 `mount_us`（p50 / p95 / p99，µs） | `47,392 / 64,881 / 64,881` | `52,920 / 65,432 / 65,432` | 挂载开始至初绘后显示回调 |
| 输入延迟 `input_us`（p50 / p95 / p99，µs） | `16,442 / 16,491 / 16,491` | `16,209 / 16,685 / 16,685` | 按钮 action 至重绘完成后的显示回调 |
| 分阶段 `queue / update / paint`（p50 / p95=p99，µs） | `197/423` · `194/236` · `15,856/16,097` | `0/0` · `78/80` · `16,129/16,605` | UIKit 无事件队列（`queue_us = 0`） |
| 超时帧 / 总观测间隔（占比） | `0 / 20`（`0.00%`） | `0 / 20`（`0.00%`） | 60 Hz 预算 16,667 µs，1.5× 阈值 |
| 平台测量 / 排版 / 绘制（10 次合计） | `20 / 20 / 20`（CoreText 塑形） | `20 / 20 / 20`（`sizeThatFits`） | 两种测量口径不互换 |
| 提交指令 / 字节 / 批次（10 次合计） | `40 / 2,560 B / 20`（每轮 2 批，每帧 ≤1） | 不适用（纯原生无桥） | 统计向量 17 项逐项校验通过 |
| 进程峰值内存 `peak_rss`（字节） | `337,199,104` | `336,314,368` | `getrusage` 高水位 |
| 释放峰值 `max_release_rss` / `release_us` p50,max | `336,773,120 B` / `192, 219 µs` | `335,855,616 B` / `152, 229 µs` | 卸载两端点最大驻留与同步拆卸耗时 |
| 连续挂卸 2→10 轮堆变化与引用 `refs` | `8,538,704 → 8,523,872 B`（`−14,832 B`），`refs=0×10` | `8,539,072 → 8,468,832 B`（`−70,240 B`），`refs=0×10` | 有回落；短序列不排除长期增长 |

#### 阶段 2 · 图文导航（`article`：32 行第 3 行输入 `7` → 打开详情 → 半程取消 → 确认关闭；[原始数据](evidence/cycle-4/article.jsonl) · [复算报告](evidence/cycle-4/article-pair.txt) · [负控](evidence/cycle-4/article-negative.txt)）

| 指标 | Basis（A1 模拟器） | UIKit 原生对照（A1 模拟器） | 口径与备注 |
|---|---|---|---|
| 冷启动 `cold_us`（p50 / p95 / p99，µs） | `1,376,301 / 1,394,144 / 1,394,144` | `1,375,438 / 1,409,302 / 1,409,302` | 同条件 `UICTContentSizeCategoryL`、浅色、无触觉硬件 |
| 首个可操作帧 `ready_us`（p50 / p95 / p99，µs） | `1,692,828 / 1,754,162 / 1,754,162` | `1,726,957 / 1,776,890 / 1,776,890` | 含标题绘制、288×96 插图就位与控件可交互 |
| 挂载 `mount_us`（p50 / p95 / p99，µs） | `116,416 / 163,906 / 163,906` | `144,051 / 200,002 / 200,002` | Basis 窗口化+异步解码；UIKit 全量 32 行+同步读图 |
| 编辑 `edit_us`（p50 / p95 / p99，µs） | `27,533 / 27,870 / 27,870` | `11,210 / 11,419 / 11,419` | 原生编辑回调至目标文字可见且无待调度帧 |
| 预览输入延迟 `input_us`（p50 / p95 / p99，µs） | `33,141 / 33,217 / 33,217` | `16,476 / 16,541 / 16,541` | 预览松开至详情布局完成后的显示回调 |
| 分阶段 `queue / update / paint`（p50 / p95=p99，µs） | `201/267` · `783/852` · `32,147/32,249` | `0/0` · `531/576` · `15,947/15,995` | 含详情层首次展示与显示回调等待 |
| 半程取消 `cancel_us` / 确认关闭 `commit_us`（p50 / max，µs） | `549,849/566,549` · `866,528/899,855` | `533,432/550,214` · `836,901/869,922` | 含手势拖动时长；焦点与选区折叠于 5 均保留 |
| 超时帧 / 总观测间隔（占比） | `7 / 931`（`0.75%`） | `0 / 870`（`0.00%`） | 仅代表 A1 模拟器负载；真机须实测 |
| 平台测量 / 排版 / 标题绘制（10 次合计） | `0 / 250 / 10`（另 2 段落测量/轮） | `30 / 420 / 10` | Basis 固定框不触发 UIKit 尺寸测量 |
| 提交指令 / 字节 / 批次（10 次合计） | `1,063 / 68,352 B / 503` | 不适用（纯原生无桥） | 统计向量 55 项逐槽校验，每帧 ≤1 批 |
| 进程峰值内存 `peak_rss`（字节） | `402,735,104` | `405,585,920` | `getrusage` 高水位 |
| 释放峰值 `max_release_rss` / `release_us` p50,max | `402,718,720 B` / `24,200, 26,519 µs` | `405,471,232 B` / `36,816, 40,033 µs` | 同步拆卸端点最大驻留与耗时 |
| 连续挂卸 2→10 轮堆变化与引用 `refs` | `17,650,048 → 17,696,528 B`（`+46,480 B`），`refs=0×10` | `17,826,384 → 17,932,112 B`（`+105,728 B`），`refs=0×10` | 均有波动回落，短序列不排除长期增长 |

#### 阶段 3 · 画布（`canvas`：256 × 160 图表 P 从 80 → 128 → 80 往返拖动；[原始数据](evidence/cycle-4/ios.jsonl) · [复算报告](evidence/cycle-4/pair.txt) · [负控](evidence/cycle-4/negative.txt)）

| 指标 | Basis（A1 模拟器） | UIKit 原生对照（A1 模拟器） | 口径与备注 |
|---|---|---|---|
| 冷启动 `cold_us`（p50 / p95 / p99，µs） | `1,371,208 / 1,406,524 / 1,406,524` | `1,378,382 / 1,410,267 / 1,410,267` | 图表位置 `[73, 48, 256, 160]` |
| 首个可操作帧 `ready_us`（p50 / p95 / p99，µs） | `1,637,074 / 1,672,837 / 1,672,837` | `1,646,011 / 1,695,388 / 1,695,388` | 初帧可交互显示回调 |
| 挂载 `mount_us`（p50 / p95 / p99，µs） | `54,815 / 63,386 / 63,386` | `65,681 / 81,145 / 81,145` | 挂载至首帧绘制完成 |
| 首次移动输入延迟 `input_us`（p50 / p95 / p99，µs） | `16,544 / 16,563 / 16,563` | `16,552 / 16,682 / 16,682` | 首次 MOVE 至显示回调观察到绘制 |
| 分阶段 `queue / update / paint`（p50 / p95=p99，µs） | `37/52` · `196/213` · `16,303/16,346` | `57/61` · `231/239` · `16,262/16,386` | Basis 为持久背板增量 `flush`；UIKit 为整块 `drawRect` |
| 去程 `outbound_us` / 返程 `return_us`（p50 / max，µs） | `548,361/565,021` · `549,486/566,164` | `531,870/548,814` · `533,138/549,853` | 含手势拖动时长；Q=80、scroll=0 均严格保持 |
| 超时帧 / 总观测间隔（占比） | `0 / 681`（`0.00%`） | `0 / 656`（`0.00%`） | 60 Hz 模拟器，非真机刷新率结论 |
| 图表测量 / 布局 / 发布或整绘（10 次合计） | `0 / 10 / 226`（另 10 次共享文字测量） | `0 / 10 / 236`（整块重绘） | 固定框不触发尺寸测量；同步路由 256 次 |
| 提交指令 / 字节 / 批次（10 次合计） | `246 / 134,448 B / 226`（266 次 flush 中 226 次提交） | 不适用（纯原生无桥） | 统计向量 38 项逐槽校验，每帧 ≤1 批 |
| 进程峰值内存 `peak_rss`（字节） | `338,558,976` | `338,001,920` | `getrusage` 高水位 |
| 释放峰值 `max_release_rss` / `release_us` p50,max | `338,526,208 B` / `533, 559 µs` | `337,952,768 B` / `324, 355 µs` | 卸载端点最大驻留与同步拆卸耗时 |
| 连续挂卸 2→10 轮堆变化与引用 `refs` | `9,172,608 → 9,180,880 B`（`+8,272 B`），`refs=0×10` | `9,200,288 → 9,208,592 B`（`+8,304 B`），`refs=0×10` | 均有波动回落，短序列不排除长期增长 |

### 4.3 未核验目标的 K2 状态（禁止记零或外推）

| 采集目标 | 阶段 1 `counter` | 阶段 2 `article` | 阶段 3 `canvas` | 当前原因 |
|---|---|---|---|---|
| **已授权 iOS 真机（B1）** | 未测（阻塞） | 未测（阻塞） | 未测（阻塞） | R-05 项 1 & 2：无物理 iPhone、无有效代码签名身份 |
| **Android API 35 x86_64 模拟器（C1）** | 未测（阻塞） | 未测（阻塞） | 未测（阻塞） | R-05 项 3：无 Android SDK/NDK/Gradle/adb/模拟器 |
| **已授权 Android arm64-v8a 真机（D1）** | 未测（阻塞） | 未测（阻塞） | 未测（阻塞） | R-05 项 1 & 3：无授权 Android 真机与工具链 |

---

## 5. R-05 外部准入逐项缺口、复跑入口与恢复条件

所有 5 类缺口均已于本轮（c5）重新探测并留存脱敏证据（[c5 准入探测](evidence/cycle-5/eligibility.txt)，UUID 扫描命中 `0`）。

### 缺口 1：已授权 iOS 与 Android 真机（真机平台阶段对 `0/6`）

- **阻塞证据**（[c5 eligibility.txt §3](evidence/cycle-5/eligibility.txt)）：
  - `xcrun xcdevice list`：`physical_iphoneos_count = 0`，仅 12 个 `iphonesimulator` 目标。
  - `xcrun devicectl list devices`：`physical_count = 0`（2 条记录的 `hardwareProperties.reality` 均为 `simulated`）。
  - `adb` 缺失，`authorized_physical_ios = 0`、`authorized_physical_android = 0`。
- **恢复前置条件**：
  1. 准备至少一台已授权 iOS 真机（iOS 17+，开启开发者模式并完成配对）和至少一台已授权 Android arm64-v8a 真机（API 30+，开启 USB 调试并完成授权）。
  2. 锁定各设备方向、字号、主题、刷新率模式（如含可变刷新率则如实记录系统模式）、电源与后台负载；每次仅连接一台目标设备，分配匿名代号 `B1`（iOS）、`D1`（Android），严禁将 UDID/序列号/账号写入仓库或证据。
- **复跑入口**（按 §7.2 阶段 1 → 2 → 3 顺序执行，每阶段先验普通样例功能再采 K2）：
  ```bash
  # 交付提交检出（sha=cc7be6faa26fc7f36d6ab09c46eec021a6bcc03f）
  export PATH="$HOME/.moon/bin:$PATH"
  bash scripts/ensure-deps.sh
  mkdir -p _build/results

  # --- iOS 真机 B1（需完成缺口 2 签名并设置 BASIS_BENCH_DEVICE 为已配对目标，勿写入日志）---
  # 阶段 1：按钮普通安装验证 + 44 行配对采集与复算（详见 buttons.md）
  bash scripts/test-ios.sh --install counter
  python3 scripts/button-benchmark.py collect ios device B1 _build/results/b1-counter.jsonl --scene counter
  python3 scripts/button-benchmark.py check ios device B1 _build/results/b1-counter.jsonl --scene counter --revision "$(git rev-parse HEAD)"

  # 阶段 2：编辑/窗口/图文导航人工与手势复验（详见 keyed-editor/windowed-list/adaptive-content/interactive-navigation run.md 与 article.md）+ 44 行配对
  bash scripts/test-ios.sh --install article
  python3 scripts/button-benchmark.py collect ios device B1 _build/results/b1-article.jsonl --scene article
  python3 scripts/button-benchmark.py check ios device B1 _build/results/b1-article.jsonl --scene article --revision "$(git rev-parse HEAD)"

  # 阶段 3：画布多指/读屏/旋转/关根复验（详见 canvas.md）+ 44 行配对
  bash scripts/test-ios.sh --install canvas
  python3 scripts/button-benchmark.py collect ios device B1 _build/results/b1-canvas.jsonl --scene canvas
  python3 scripts/button-benchmark.py check ios device B1 _build/results/b1-canvas.jsonl --scene canvas --revision "$(git rev-parse HEAD)"

  # --- Android arm64-v8a 真机 D1（需完成缺口 3 工具链；三键导航下运行 article 基准）---
  BASIS_ANDROID=required bash scripts/ci.sh
  for scene in counter article canvas; do
    python3 scripts/button-benchmark.py collect android device D1 "_build/results/d1-${scene}.jsonl" --scene "$scene"
    python3 scripts/button-benchmark.py check android device D1 "_build/results/d1-${scene}.jsonl" --scene "$scene" --revision "$(git rev-parse HEAD)"
  done
  ```
- **通过标准**：双端三阶段 6 组（`6/6`）原始数据各含完整 44 行、0 崩溃、0 删样、`button-benchmark.py check` 退出 0 且 `failed=0 unknown=0`、`refs=0`、无持续增长泄漏，且三阶段对应指南所列真实系统输入法（中文 `ni`→「你」）、VoiceOver/TalkBack、触觉震感、物理旋转、多指与前后台逐项通过并留存脱敏证据。

### 缺口 2：iOS 真机签名与安装配置

- **阻塞证据**（[c5 eligibility.txt §4](evidence/cycle-5/eligibility.txt)）：
  - `security find-identity -v -p codesigning`：`valid_codesigning_identities = 0`，`apple_ios_identities = 0`。
  - `platforms/ios/Basis.xcodeproj/project.pbxproj` 无 `DEVELOPMENT_TEAM` / 真机签名配置；`BASIS_BENCH_DEVICE = unset`。
- **恢复前置条件**：
  1. 在本机钥匙串导入已授权的 Apple Development 签名证书与对应描述文件（不产生新增付费，使用已有团队授权）。
  2. 按 [iOS 真机签名步骤](../native-button-app/run.md#ios-真机签名) 为 `Basis` 应用目标与 UI 测试目标配置签名团队和可用 Bundle ID（勿将签名证书、Team ID 或私有描述文件提交进仓库）。
- **复跑入口**：完成签名后通过进程环境变量 `BASIS_BENCH_DEVICE` 传入授权设备目标，运行缺口 1 中的 iOS 真机 `--install`（分别验证 `counter`、`pairs`、`editor`、`windowed`、`article`、`canvas` 六根及自选 Bundle ID）和三阶段 `button-benchmark.py collect/check ios device B1`。
- **通过标准**：六根真机安装启动首屏与设计一致，无签名错误，且三阶段 UI 测试在真机完成 44/44 采集。

### 缺口 3：Android SDK / NDK / Gradle / adb 与 API 35 模拟器工具链

- **阻塞证据**（[c5 eligibility.txt §5](evidence/cycle-5/eligibility.txt)）：
  - `ANDROID_HOME`、`ANDROID_SDK_ROOT`、`ANDROID_NDK_HOME`、`JAVA_HOME` 均未设置。
  - `adb`、`gradle`、`sdkmanager`、`avdmanager`、`emulator`、`ndk-build` 均缺失；`~/Library/Android/sdk` 与 `Android Studio.app` 均不存在。
  - `bash scripts/build-android.sh {counter,article,canvas}` 均在 `line 14: ANDROID_HOME: Android SDK required` 处退出 1。
- **恢复前置条件**：
  1. 按 [CI 工作流](../../.github/workflows/ci.yml) 与 [Android 平台指南](../native-button-app/run.md#android) 安装并接受许可：JDK 17（CI 为 Temurin `17.0.12+7`）、Gradle `8.9`、SDK `platforms;android-35`、Build Tools `35.0.0`、NDK `27.2.12479018`、CMake `3.22.1`。
  2. 准备 API 35 Google APIs `x86_64` 模拟器（启用硬件加速、关闭系统动画）并另备授权 `arm64-v8a` 真机（以及 API 30–32、33、34+ 系统返回验证设备）。
- **复跑入口**：
  ```bash
  export PATH="$HOME/.moon/bin:$PATH"
  bash scripts/ensure-deps.sh
  # 1. API 35 x86_64 模拟器强制门禁与全量轨迹检查
  BASIS_ANDROID=required bash scripts/ci.sh
  for sample in counter pairs; do
    root=1; test "$sample" = pairs && root=2
    python3 scripts/check-platform-replay.py --android "_build/hosts/$sample/roundtrip.txt" "_build/hosts/$sample/android.txt" "$root"
  done
  python3 scripts/check-code-entry.py android _build/hosts/editor/android.txt
  python3 scripts/passkey-journey.py check _build/hosts/editor/android.txt
  python3 scripts/check-adaptive.py android _build/hosts/editor/android.txt
  python3 scripts/check-navigation.py android _build/hosts/article/android.txt
  python3 scripts/check-canvas.py android _build/hosts/canvas/android-run.txt _build/hosts/canvas/roundtrip.txt

  # 2. Android API 35 模拟器 C1 三阶段 K2 采集与复算
  mkdir -p _build/results
  for scene in counter article canvas; do
    python3 scripts/button-benchmark.py collect android simulator C1 "_build/results/c1-${scene}.jsonl" --scene "$scene"
    python3 scripts/button-benchmark.py check android simulator C1 "_build/results/c1-${scene}.jsonl" --scene "$scene" --revision "$(git rev-parse HEAD)"
  done

  # 3. 单独复查 Android 覆盖层与 API 30-32 / 33 / 34+ 系统返回（详见 interactive-navigation/run.md）
  bash scripts/build-android.sh article
  bash scripts/prepare-journeys.sh
  export GRADLE_USER_HOME="$PWD/_build/hosts/gradle" TMPDIR="$PWD/_build/hosts/tmp"
  gradle -p platforms/android --project-cache-dir "$PWD/_build/hosts/project-cache" \
    --no-daemon --no-build-cache --rerun-tasks -Psample=article \
    '-Pandroid.testInstrumentationRunnerArguments.class=lab.fluxion.basis.NavigationTest#overlayGeometry' \
    :app:connectedDebugAndroidTest
  gradle -p platforms/android --project-cache-dir "$PWD/_build/hosts/project-cache" \
    --no-daemon --no-build-cache --rerun-tasks -Psample=article \
    '-Pandroid.testInstrumentationRunnerArguments.class=lab.fluxion.basis.SystemBackTest' \
    :app:connectedDebugAndroidTest
  ```
- **通过标准**：`BASIS_ANDROID=required bash scripts/ci.sh` 退出 0；APK 含 `arm64-v8a` 与 `x86_64` 两份 `libbasis.so`、21 个 JNI 方法、7 个回调、单一运行时；JUnit 4 项及设备测试发现清单与 XML 逐项一致（`counter`/`pairs` 各 6 项、`editor` 27 项、`article` 4 项、`canvas` 6 项 + 12 次 `ChartLoss`）；上述全部 `check-*.py` 均为 `failed=0 unknown=0`；模拟器与 arm64-v8a 真机均完成三阶段 44/44 K2 复算；API 30–32/33/34+ 常规与预测返回均通过。

### 缺口 4：与交付提交匹配的远端托管 CI 作业（Linux / macOS / Android）

- **阻塞证据**（[c5 eligibility.txt §6](evidence/cycle-5/eligibility.txt)）：
  - `git branch -r --contains HEAD` = `0`，`git branch -r --contains cc7be6f...` = `0`。
  - `git ls-remote --refs origin` 退出 0，匹配 `HEAD` 与 `cc7be6f` 的远端引用均为 `0`。
  - `gh run list --commit cc7be6f...` 与 `gh run list --commit HEAD` 均返回空列表 `[]`。
  - 任务约束严禁未经授权推送、发布或修改远端配置。
- **恢复前置条件**：经项目负责人授权将最终交付提交推送至受保护分支或发起 Pull Request，触发 [`.github/workflows/ci.yml`](../../.github/workflows/ci.yml) 的全部 3 个矩阵作业（`ubuntu-latest`、`macos-latest`、`ubuntu-24.04` with `android: true`），且作业以工作流锁定的三个上游 SHA（`fdbb1a3` / `aa7a0a9` / `116f929`）、MoonBit `1.0.0-rc2+ca74ebe6d` 与 Node `22` 运行。
- **复跑入口**：
  ```bash
  # 经授权推送并触发 CI 后，核对三项托管作业状态与运行日志
  gh run list --commit "<DELIVERY_SHA>" --json databaseId,workflowName,status,conclusion,headSha
  gh run view "<RUN_ID>" --json jobs
  ```
- **通过标准**：`ubuntu-latest`（`bash scripts/ci.sh`）、`macos-latest`（`BASIS_IOS=required bash scripts/ci.sh`）与 `ubuntu-24.04`（`BASIS_ANDROID=required bash scripts/ci.sh`）三项托管作业在**同一交付 SHA** 上全部 `conclusion=success`，日志与实际测试发现清单、归档/APK 产物及加载记录逐项核对无缺失、无警告。

### 缺口 5：隔离自动填充与 Passkey 认证环境

- **阻塞证据**（[c5 eligibility.txt §7](evidence/cycle-5/eligibility.txt)）：
  - [认证指南](../credential-entry/run.md) 仅提供占位域名 `login.invalid` 与示例配置（`enabled: false`、`testAccountConfigured: false`）。
  - 仓库内 `*.entitlements` / `assetlinks.json` / `apple-app-site-association` 真实配置数为 `0`，相关环境变量均未设置，无获准隔离域名、测试身份、验证服务与隔离设备。
- **恢复前置条件**：
  1. 准备独立隔离的测试域名、已托管的 `/.well-known/apple-app-site-association`（iOS `webcredentials`）与 `/.well-known/assetlinks.json`（Android `delegate_permission/common.get_login_creds`）。
  2. 部署隔离测试 Passkey 验证服务并注册非生产测试账号，在授权双端隔离设备上配置系统自动填充合成建议。严禁使用生产身份、真实短信或记录认证材料/码值。
- **复跑入口**：按 [认证移交清单](../credential-entry/run.md#q-10-追验) 在双端隔离设备上：
  1. 启用 `configureCode` / `CodeField.configure`（业务 key 66），聚焦 B 并接受系统合成测试建议，验证仅填入 B、单次版本递增、光标到末尾、焦点保留、登录次数为 `0`，关闭提示后复查普通字段。
  2. 启用 Passkey 适配器，依次实测缺配置、系统选择器展示、用户取消、无可用凭据、服务拒绝、服务确认一次（确认前成功计数为 0、确认后恰为 1），以及等待挑战/选择器/验证期间取消、卸载、交接后迟到回复无效与关根资源清理。
- **通过标准**：上述全部正反分支与在途取消/迟到路径在双端隔离真机通过，仅记录脱敏后的阶段、错误类别与计数，零身份/凭据/码值泄漏。

---

## 6. 全部本地可执行工作完结确认

截至交付源码 `cc7be6faa26fc7f36d6ab09c46eec021a6bcc03f` 及本轮（c5）核验，所有在当前机器授权与免费本地资源下可执行的工程与验证工作已全部完成，无遗漏项：

| 本地可执行工作项 | 交付产物 / 验证脚本 | 最新验证结果与证据 |
|---|---|---|
| M-01 按钮对照、采集与资格负控 | `buttons.md`、`ButtonBenchmark.{h,java}`、`button-benchmark.py`、`check-platform-replay.py`、`qualify-button.py` | **通过**：`cc7be6f` 44/44 复算一致、负控全拒（[c4](evidence/cycle-4/README.md)、[c5](evidence/cycle-5/consistency.txt)） |
| M-02 编辑/图文导航对照、采集与资格负控 | `article.md`、`ArticleBenchmark.{h,java}`、`stage-two.py`、`qualify-article.py`、`editor-jni.sh` | **通过**：`cc7be6f` 44/44 复算一致、155+10+3 负控全拒、DA-C3-03 回归闭合（[c4](evidence/cycle-4/regression.txt)、[c5](evidence/cycle-5/consistency.txt)） |
| M-03 画布对照、采集、全量像素与资格负控 | `canvas.md`、`CanvasBenchmark.{h,java}`、`stage-three.py`、`qualify-canvas.py`、`pixels.sh`、`canvas-jni.sh` | **通过**：`cc7be6f` 44/44 复算一致、85+14+3 负控全拒、双画布 1 像素负控全拒（[c4](evidence/cycle-4/pixels.txt)、[c5](evidence/cycle-5/consistency.txt)） |
| 统一门禁 G（macOS + 本地 Linux arm64） | `scripts/ci.sh`、`reference/linux.sh`、`scripts/test-native-host-gate.sh`、`scripts/update-mbti.sh` | **通过**：c4 双 G 退出 0；c5 重跑 macOS 完整门禁退出 0、零警告、上游干净（[c5 门禁](evidence/cycle-5/mac-ci-summary.txt)） |
| Android 桌面静态/编译/JNI 最高分级检查 | `check-button-java.sh`（3 模式）、`check-editor-java.sh`、`check-android-owners.sh`、`verify-examples.sh`、`desktop.sh`、`editor-jni.sh`、`canvas-jni.sh` | **通过**：全部退出 0、零警告、28 类所有权 0 违规（[c5 一致性](evidence/cycle-5/consistency.txt)） |
| 脱敏与文档链接核验 | 全目录 UUID 扫描 + 相对链接与引用数值交叉核对 | **通过**：0 UUID 泄漏、0 断链、0 数值漂移（[c5 自查](evidence/cycle-5/self-check.txt)） |

因 R-05 的全部 5 类外部准入条件均不在本机当前授权范围内且无法在零新增付费与禁止擅自推送约束下自行取得，按设计文档 R-05 与任务编号要求 4，本轮在保持 **M-04 `开放`** 的前提下提交全部可得成果并提请**独立复评**。
