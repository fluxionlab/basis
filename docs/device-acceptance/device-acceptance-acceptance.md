# 设备验收记录

## 未闭合缺陷

第 3 圈 **不接受 M-03 3.1**，M-03 恢复为 `开放`，R-04 保持 `开放`。画布本机配对实测为 `1`（独立 44 行通过），但独立独占三场景重采时 `article`（第 4 样本 `index=0, variant=basis`）崩溃退出 1，构成 1 项阻塞性未闭合缺陷。双端真机仍为 0，设备、系统能力、隔离认证和托管作业仍按 [R-05 移交](handoff.md) 保留阻塞。

- **DA-C3-03（未闭合 · 阻塞 M-03）**，`异步竞态·platforms/ios`。在干净克隆 `46eb371` 独占模拟器运行 `python3 scripts/button-benchmark.py collect ios simulator A1 _build/da-accept-c3-ag/article.jsonl --scene article` 时，第 4 条样本（`index=0, variant=basis`）于 11:44:44.0503 触发 `SIGABRT`（`-[ArticleBenchmark sample:] +5492`，退出码 1，`Invalid cohort: platform command failed`）。保留的 3 行残缺样本在 `_build/da-accept-c3-ag/article.jsonl`（`-1 basis`、`-1 native`、`0 native`）。合成事件、录屏帧与反汇编共同证明：首次左边缘取消侧拖未被识别，详情页静止未动，第二次确认侧拖直接关闭 `detail` 时 `_stage` 仍为 2，命中 `ArticleBenchmark.h:249`（`if (!detail.window || ...) abort();`）。详见下文「根因与范围」。

## 根因与范围

在仓内干净克隆 `46eb371` 独立核验（核实 `d588be0..46eb371` 在 `src`、`scripts`、`platforms`、`moon.mod`、`moon.work`、`README.mbt.md` 上无差异）。以下本地证据均在仓根 `_build/da-accept-c3-ag/`。未改变编号要求、契约或取样口径。

1. **命中（K1）**。独立复跑 macOS/Linux 双 G 与 [K1 第三阶段](evidence/cycle-3/README.md#k1--逐层比对)。两系统三后端 214 条共同记录均与 C11 按组有序一致，MoonBit 106 条与 C11 90 条边界、5/5 XCTest（E1 11 帧、E2 13 帧、E3 32 帧 38 输入 6 关根、E4 22 帧 2 换池 3 带捕获无后续帧关根）及提取的四份文件（`canvas-c11.txt`、`canvas-ios.txt`、`bounds.txt`、`memory.txt`）与归档逐字节一致，见 `current/`、`replay.txt`。`stage-two.py` 复验 6 根 C11 与 41 组 1,220 条记录无退化，见 `stage2.log`。`negative-ios.sh` 注入缺字形与早释放均退出 65，复原通过；`pixels.sh` 分别在 `CANVAS_BOARD` 与 `CANVAS_CHART` 左上角改 1 像素，均在整块像素比较处退出 65，复原 5/5 通过，见 `negative-ios.log`、`pixels.log`。`canvas-jni.sh` 以 `javac -Werror -Xlint:deprecation` 编译 `CanvasBenchmark.java` 与 `canvasTest`，发现 6 个 `ChartTest` 方法，校验 21 个 JNI 方法与 7 个回调，`-Xcheck:jni` 跑通 E1/E2/E4 及 2 项负控，见 `desktop.log`。`fixture-inputs.sh` 证明 `c990925` 离线失败而 `HEAD` 离线通过且损坏三份原始输入均因校验退出 1，见 `fixture.txt`。
2. **命中（K2 画布）**。核对 [画布对照与步骤](canvas.md) 与 `platforms/ios/CanvasBenchmark.h`、`platforms/android/.../CanvasBenchmark.java`、`scripts/button-benchmark.py`。独立独占模拟器重采 `canvas` 44 行（`canvas.jsonl`、`canvas-pair.txt`），A1 iOS 27.2 模拟器、402 × 874 点、3 倍、60 Hz、Release，两变体均 P `80 → 128 → 80`、`Q=80`、`ups=2`、`scroll=0`、`refs=0`。正式组首次移动输入 p50/p95/p99：Basis 16559/16691/16691 µs、UIKit 16656/16677/16677 µs；超时间隔 0/674 与 0/650；Basis 269 次移动、299 指令、164,552 字节、279 批；同进程挂卸第 2 至 10 轮堆变化 +1,120 与 +11,648 字节（均有回落，不能排除长期增长）。`qualify-canvas.py` 在新采数据上拒绝 14 项 K1 宿主 + 3 项 K1 排序 + 85 项 K2 负控并复原通过；另对归档 `ios.jsonl` 逐行做 470 项独立对抗变异（含条件漂移、单帧双提交、持续堆增长、Android ±2 允许/±3 拒绝）全部拒绝。
3. **未命中（三场景重采与回归边界）**。归档四份原始记录（`counter.jsonl`、`article.jsonl`、`ios.jsonl`、`first.jsonl`）独立复算均与归档报告逐字一致，三份 `qualify-*.py` 在归档数据上通过，且全部链接与脱敏核查零泄漏。设备与工具链复核仍仅见 iOS 模拟器，无授权真机、无 Android SDK/NDK/Gradle/adb（`build-android.sh canvas` 退出 1）、无匹配交付的远端作业与隔离认证，缺口边界保留。但在干净克隆独占模拟器独立重采三场景时，`counter` 44/44 通过（Basis 16215/16723/16723 µs、0/20 超时、40 指令/2560 字节/20 批，UIKit 16435/16698/16698 µs、0/20 超时，均 `refs=0`，`qualify-button.py` 通过），而 `article` 在第 4 样本（`index=0, variant=basis`）崩溃（**DA-C3-03**），违反「三阶段均可重跑」与「旧两阶段不得退化」。

**试采中断核查**。工作者试采诊断重叠（[overlap.txt](evidence/cycle-3/overlap.txt)，09:33:05 `runningboardd`/`installd` 终止竞态）未计入任何通过结果，且后续串行复跑正常。

当前里程碑卡片明细（保留全部卡片）：

- **DA-C3-01（已关闭 · 复发 DA-C1-02）**。现象：试采画布基准时两边拆卸后 `refs=2`（掩码 12，`_board` 与 `_label`）。证据：[pilot.txt](evidence/cycle-3/pilot.txt) 与 Clang AST 输出证实 `__weak UIView *_chart, *_board, *_label;` 仅首个为弱引用；`c990925` 改为逐项声明后试采与独立 44 行实采均为 0。根因机制与模块：`生命周期未闭合·platforms/ios`。基线不可复现（基线无 `CanvasBenchmark.h`）。复发与普查：与 M-01 `DA-C1-02` 同规则同机制，c1 普查仅人工查既有文件、无静态防复发规则致新文件重犯，但本次在提交前即被 K2 `refs==0` 拦下；已全量核查 `platforms/ios/` 全部 27 处 `__weak` 声明，无同行多指针写法，Android 以宿主/容器计数不涉此语法。逃逸类别：A（采集器/验证体系缺陷）。结论：已关闭，不阻塞。
- **DA-C3-02（已关闭）**。现象：`c990925` macOS 完整 G 在嵌套 C11 链接故障注入时联网下载 `View.java` 遇 HTTP 503 退出 1，未达 `_missing_link`。证据：[cache.txt](evidence/cycle-3/cache.txt)、[fixture.txt](evidence/cycle-3/fixture.txt) 及独立 `_build/da-accept-c3-ag/fixture.txt`。根因机制与模块：`配置接线·scripts`。基线存在同结构缺口。逃逸证明：正常联网时未触发离线路径且缺离线夹具测试。逃逸类别：A（验证体系缺陷）。同类普查：全仓 `credential-libs` 消费方仅 `scripts/check-editor-autofill.py` 与 `scripts/credential-classpath.sh`。补救：`d588be0` 在 `scripts/test-host-failures.sh` 仅带入三份已校验原始输入并保留原校验、编译与下载回退；离线与三份损坏输入均按预期拒绝。结论：已关闭，不阻塞。
- **DA-C3-03（未闭合 · 阻塞 M-03）**。现象：干净克隆 `46eb371` 独占模拟器重采 `article` 在第 4 样本（`index=0, variant=basis`）崩溃退出 1。证据：`_build/da-accept-c3-ag/article.jsonl`（保留 3 行）、`_build/da-accept-c3-ag/attach/` 合成事件 plist（`0 basis` 首次侧拖与 `-1 basis`/`0 native` 通过的首次侧拖 4 点坐标与时间逐位一致：`(2.010,262.200)` 按住 50 ms → 拖至 `(201.000,262.200)` 保持 120 ms → 抬起）、录屏帧 `_build/da-accept-c3-ag/frames/f12..f21.png`（首次侧拖期间详情页未移动 1 像素，第二次侧拖移页并关闭 `detail`）、崩溃报告 `Basis-2026-12-14-114446.ips` 与反汇编（`0x10000708c..0x1000070bc -> 0x100007c38 bl _abort`，`x28=0`、`x23=0`、`x24=0`、`x17=-[CounterController detail]`，命中 `ArticleBenchmark.h:249`）。根因机制与模块：`异步竞态·platforms/ios`（需实验区分 `Counter.m:274-279` `gestureRecognizerShouldBegin:` 以瞬时 `velocityInView:` 判 `v.x > fabs(v.y)` 在静止按住后首帧速度为零时拒绝对手势的识别，与边缘手势起手/基准 `WindowGestureTests.m:187-193` 两阶段无同步握手的各自贡献）。基线复现：任务基线 `93286e0` 无 `ArticleBenchmark.h` 与基准驱动，无法复现；`Counter.m:274-279` 属项目产品代码。逃逸证明：单次 44 行未撞上该交错，`EditorTests`/`CounterTests` 以直接调用 `routeEdge:`/`pan:` 测 `N1–N4` 未覆盖真实 `UIScreenEdgePanGestureRecognizer` 经 `gestureRecognizerShouldBegin:` 的静止按住横拖路径，且基准驱动未在第二拖前校验首拖取消完成。逃逸类别：B + A（缺真实手势边界用例及多阶段观测同步）。同类普查须覆盖：iOS `ArticleDetail` 详情与抽屉的 `_edge`/`_drag` 方向锁定、iOS/Android 三场景基准多阶段输入同步与失效诊断。阻塞依据（概念 8）：直接破坏核心目标 2（三阶段可重跑）与门禁「旧两阶段不得退化」，属项目内代码无基线复现的范围内缺陷；不重开已完成的 M-02，作为 M-03 当前完成条件。

**供复评参考**。对画布 K2 检查器做探索性探针：将单行 `frames` 缩为两条 `[[16667,16667],[16667,16667]]` 时检查器仍接受（退出 0）。真实归档与本次独立新采的画布样本每行均保留 60 余帧原始显示间隔（正式 10 次共 644–674 帧），该变体未掩盖当前树中任何成员，不据此退回。

## 下一步要达成的结果

否决工作者进入 M-04 4.1 的提案；继续 **M-03 3.1**，优先闭合 **DA-C3-03** 并完成交付版三场景可重跑核验。预计工作者 40–60 分钟（含根因实验、修复、回归与三场景独占复采及 G），独立验收 35–45 分钟。

1. **DA-C3-03 根因实证与结构性闭合**：在真实 `UIScreenEdgePanGestureRecognizer` / `ArticleDetail`（详情与抽屉）与 `ArticleBenchmark` 路径上复现并明确首次左边缘取消侧拖被丢弃的根因，普查 iOS/Android 两端同类的手势方向锁定与多阶段基准同步。成立以下不变量：
   - 合法的左边缘水平返回手势（包括短暂按住后水平拖动）不得因瞬时速度采样为零或缺少位移回退而被静默丢弃；详情页与抽屉各自的方向隔离与非法/垂直手势拒绝仍保持成立；
   - 多阶段基准动作不得在上一阶段未确认完成时无诊断地直接进入下一阶段，任何动作未送达或错序须在对应阶段明确失败并保留诊断证据。
   - 提供先红后绿的最小回归证明：修复前在目标路径稳定复现失败，修复后通过。
2. **交付版三场景同版可重跑复采与复算**：修复并提交后，在同一交付版本下独占模拟器串行完成 `counter`、`article`、`canvas` 三个场景各 44 行实采与复算（保留任何失败批，不得删样），全部满足 K2 校验与各自 `qualify-*.py` 负控，且 `canvas` K1（E1–E4、单像素、桌面 JNI、离线夹具）与 `stage-two` 无退化。
3. **完整门禁与边界保留**：交付提交上 macOS（`BASIS_IOS=required`）与 Linux 统一门禁 G 均退出 0、零警告，`update-mbti.sh` 零差异，`test-native-host-gate.sh` 通过；设备、托管作业、Android 工具链与隔离认证缺口继续逐项如实保留，不外推设备结论。

下一圈可二元判定的预期：
1. 修复提交具备可独立复跑的 DA-C3-03 先红后绿回归证据，且不破坏既有 `N1–N4` / 抽屉方向仲裁及三场景现有负控。
2. 独立验收在最终提交干净克隆上串行独占模拟器重采 `counter`、`article`、`canvas` 均一次取得 44/44 通过（0 崩溃、0 删样、`refs=0`），三份报告与 `qualify-*.py` 全部通过。
3. 最终提交的 macOS G、Linux G、`stage-three.py`、`stage-two.py`、`pixels.sh`、`negative-ios.sh`、`canvas-jni.sh` 与 `fixture-inputs.sh` 全部退出 0、零警告、零脱敏泄漏。

## 门禁

本圈在干净克隆 `46eb371` 按 [复跑步骤](evidence/cycle-3/README.md#命令) 独立执行（Node 22.24.0、moonc 1.0.0-rc2+ca74ebe6d、Xcode 27.2、三上游为工作流固定 SHA）：

- **已绿（不得退化）**：`update-mbti.sh` 零差异、`test-native-host-gate.sh` 通过；macOS `BASIS_IOS=required bash scripts/ci.sh` 退出 0（16 分 58 秒，121×3、57/57 XCTest、336 注入、零警告）；Linux `linux.sh` 退出 0（7 分 7 秒，121×3、232 注入、零警告）；`stage-three.py`、`stage-two.py`、`fixture-inputs.sh`、`canvas-jni.sh`、`negative-ios.sh`、`pixels.sh` 全部退出 0；独立采集 `canvas`（44/44）与 `counter`（44/44）及对应 `qualify-canvas.py`、`qualify-button.py` 全部退出 0。
- **当前应红（须闭合变绿）**：`python3 scripts/button-benchmark.py collect ios simulator A1 <new.jsonl> --scene article` 暴露的 DA-C3-03 及其针对性先红后绿回归（修复前目标手势/阶段失败，修复后三场景串行重采全绿）。
- **完成应绿**：上述全部门禁 + 交付版三场景同版 44/44 实采、复算与 `qualify-{button,article,canvas}.py`。

## 工作者提案

本步（c4 `M-03 3.1`）在交付代码提交 `cc7be6faa26fc7f36d6ab09c46eec021a6bcc03f` 上闭合了阻塞缺陷 `DA-C3-03`，完成同类普查、先红后绿回归、双端门禁 G 与交付版三场景独占模拟器重采复算，已将 M-03 标为 `待审`，证据与复跑命令见 [evidence/cycle-4/README.md](evidence/cycle-4/README.md) 与 [regression.txt](evidence/cycle-4/regression.txt)。

- **根因、同类普查与修复**：结合 11:44:42 模拟器统一日志与 `UIScreenEdgePanGestureRecognizer` 诊断探针实证：`UIScreenEdgePanGestureRecognizer` 在 `touchesMoved:withEvent:` 中早于 `UIPanGestureRecognizer` 速度/质心更新回调 `gestureRecognizerShouldBegin:`；首帧单步跨越边缘迟滞时 `velocityInView:` 与 `translationInView:` 均为 `(0,0)`，旧实现 `v.x > fabs(v.y)` 返回 `NO` 将合法左边缘返回置为 `Failed`；且 iOS `article` 基准两拖间缺少阶段握手，导致第二拖在 `_stage == 2` 关闭 `detail` 触发 `ArticleBenchmark.h:249` `SIGABRT`。同类普查覆盖两端全仓：iOS `ArticleDetail`（`_edge`、`_drag`）为唯一速度方向锁，Android `ArticleDetail.java` 已按触点原点位移锁定，`Chart.m`/`Chart.java` 直连同步路由无方向锁；全仓 29 处 `__weak` 均单行单指针；基准侧发现 iOS `article` 与 `canvas` 均缺多阶段完成握手，Android 已逐阶段 `prompt` 握手但 `ArticleBenchmark.java` `stage==3` 失页会 NPE。修复 `platforms/ios/Counter.m`（`shouldReceiveTouch:` 单行弱引用捕获触点与起点，`gestureRecognizerShouldBegin:` 优先实时位移并回退 `translationInView:`/`velocityInView:`，`setCovered:YES` 与 `detach` 清零）、补齐 iOS `ArticleBenchmark.h`/`CanvasBenchmark.h`/`WindowGestureTests.m` 阶段握手（`benchCancel -> benchCommit`、`benchReady -> benchReturn`）与诊断、补齐 Android `ArticleBenchmark.java`/`CanvasBenchmark.java` 失页/错序诊断并增补 `EditorTests.m`/`WindowGestureTests.m` 回归。
- **先红后绿证据**：基线 `9dd2978` 上仅注入目标断言即稳定失败（`testArticle` 零速度横拖与 `testArticleEdge` `1500 pt/s` 左边缘提交均退出 65）；未修复 `Counter.m` 配新阶段握手负控在 Stage 2 显式失败（`benchCommit missing`，0 崩溃），切入修复后同例退出 0；交付提交 `cc7be6f` 上 `article` 3/3 XCTest + `check-navigation.py` 全绿，Android 全部 `main` + `benchmark` Java 源码通过 JDK 17 + API 35 `javac -Werror -Xlint:deprecation`。
- **预期对照与自查**：① 命中，DA-C3-03 先红后绿回归成立，不破坏 `N1–N4`、抽屉/详情方向隔离及既有负控；② 命中，独占模拟器串行一次完成 `counter`、`article`、`canvas` 各 44/44（0 崩溃、0 删样、`refs=0`），三份复算与 `qualify-{button,article,canvas}.py` 全通；③ 命中，macOS G（16 分 58 秒、121×3、57/57 XCTest、336 注入、零警告）、Linux G（7 分 7 秒、121×3、232 注入、零警告）、`stage-three.py`、`stage-two.py`、`fixture-inputs.sh`、`canvas-jni.sh`、`negative-ios.sh`、`pixels.sh`、`update-mbti.sh` 与 `test-native-host-gate.sh` 均退出 0；外部设备、托管作业、Android 工具链与隔离认证缺口保持原状不外推。
- **进度量、投入与下一步提案**：画布本机配对数保持实测 `1`（来源 [evidence/cycle-4/pair.txt](evidence/cycle-4/pair.txt)），三场景同版均 `1`。本步活动墙钟约 65 分钟（含根因探针、先红后绿、双 G 17 分钟与三场景独占复采 21 分钟），无主 agent 问答，无换量或复评提案。提请独立验收核验 `cc7be6f` 与交付证据；若验收通过并关闭 M-03 与 R-04，建议下一步进入 **M-04 4.1**（锁定交付版本核实外部作业/设备条件、产出最终支持表与缺口并按 R-05 决定是否提请复评）。
