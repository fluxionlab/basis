# 验收记录：`native-image-typography-and-forms`

## 未闭合缺陷

无未闭合的范围内阻塞缺陷（`DEF-M04-01` 已于提交 `105f527` 根治并在 PR #8 远端 Android API 35 模拟器 `run 50099493921` / `job 154487734727` 与 `origin/main` `e5ba4ca` 干净克隆独立复验闭合）。

### 1. 已闭合缺陷卡片（`M-04` 留存）

- **卡号与状态**：`DEF-M04-01`（**已闭合**，修复提交 `105f527`，随 PR #8 合入 `origin/main` `e5ba4ca`）
- **现象**：PR #8 首轮 `check (ubuntu-24.04, true)` 中 `BasisUIHostInstrumentedTest.mediaFormsEndToEndImagesCanvasDrawImageFormsClippingAndKeyboardAvoidance` 在第 4 节 `ClippedCard` 裁剪验证处抛出 `java.lang.OutOfMemoryError`（`Bitmap.nativeCreate`）。
- **证据**：
  - 修复前先红证据：`docs/native-image-typography-and-forms/evidence/cycle-3/acceptor-pr8-android-ci.txt`、`docs/native-image-typography-and-forms/evidence/cycle-4/def-m04-01-red.txt`（实测 `MediaFormsScroll` 宽度 `39,000.00`、`cardParent` 宽度 `3,900,000.00` 逻辑像素）。
  - 修复后后绿证据：`docs/native-image-typography-and-forms/evidence/cycle-4/def-m04-01-green.txt`、`docs/native-image-typography-and-forms/evidence/cycle-4/acceptor-remote-and-boundary.txt`（远端 `run 50099493921` / `job 154487734727` `unit_tests=7 android_tests=32 golden_reconciled=3 failed=0 unknown=0`、`BASIS_UI_ANDROID_ENDURANCE rounds=200 jni_leaks=0 clean=1`）、`docs/native-image-typography-and-forms/evidence/cycle-4/acceptor-origin-main-phase2-and-targets.txt`（`origin/main` `e5ba4ca` 干净克隆 C11 + ASan/UBSan + iOS 29/29 XCTest 全绿）。
- **根因机制与模块**：`性能放大`（`跨边界丢字段` 比例语义误用导致布局尺寸爆炸）· `src/ui_demos` + `platforms/android_ui`（`src/ui_demos/media_forms_demo.mbt:52,60` 将 `@layout.percent` 比例 `0.0..1.0` 误传为 `100.0`，两级嵌套后 `cardParent` 宽度膨胀 `10,000` 倍至 `3,900,000` 逻辑 px，Android 2x 下全列位图需 ~72 GB；修复为 `@layout.percent(1.0)`、三端新增有界尺寸断言、并将 Android 裁剪像素回读收敛至 `ClippedCard` 局部窗口 `<= 260×180` px + `finally recycle()`）。
- **能否在任务基线复现**：否（本任务新增 demo 与测试）。
- **阻塞判断**：原阻塞 `M-04`，现已根治闭合。

### 2. 非阻塞主干既有基线登记（概念 8，不阻塞终验）

- **现象**：本机 macOS iOS 27.2 Simulator（`iPhone 18 Pro`）运行 Phase 1 锁定 `BasisUITests/WindowGestureTests/testInertialScroll` 时复现 3 分钟 XCUITest 超时（exit 65）。
- **基线与远端实证（概念 8）**：`c3` 已在未改动基线 `283ee357f113cc51e112f8f57b8be5c56eb46dc7` 上同机同 Simulator 一次复现完全相同的 `WindowGestureTests/testInertialScroll` 超时（`BASELINE_IOS_EDITOR_RC=65`，见 `evidence/cycle-3/acceptor-ci.txt`）；`git diff --name-only 0bfe0fa...origin/main` 证实对 Phase 1 锁定文件改动数为 `0`；且远端 GitHub Actions `check (macos-latest)`（`run 50099493921` / `job 154487713400`）已全量通过 7/7 `bash scripts/ci.sh`（含 `WindowGestureTests/testInertialScroll` 与 `==> All basis CI gates passed.`）。
- **判定与登记**：按概念 8 判**不阻塞（范围外主干既有缺陷）**；核对要求：`REQ-10` 严禁修改 `platforms/ios/` 与 `scripts/test-host-failures.sh`；后续归属：Phase 1 iOS Simulator XCUITest 稳定性专项（本任务范围外）。

## 根因与范围

- **`DEF-M04-01` 逃逸证明与类别**：本机缺 Android SDK/NDK，iOS 64 位虚拟内存惰性提交掩盖了 `cardParent` 3,900,000 px 宽度爆炸，远端 API 35 模拟器首次捕获该 OOM；属于 **B 类（用例与布局边界断言不足，缺对父容器/滚动区实际宽高的显式上界断言）**，已在 C11（`basis_ui_roundtrip.c`）、iOS（`BasisUIHostTests.m`）与 Android（`BasisUIHostInstrumentedTest.java`）三端补齐显式有界宽高断言。
- **同类普查**：验收者已在 `origin/main`（`e5ba4ca`）独立执行 `git grep -n "percent(" origin/main -- src/`，全仓 38 处 `@layout.percent(...)` 调用 100% 为 `1.0`（零 `> 1.0` 误用）；同时复核 `105f527` 移出 `AssetImage` 至 `sc` 仍保持无显式尺寸以真实验证固有 `288×96` 回填重排，Android `localBmp`（`260×180` px）+ `localCanvas.translate(-cx, -cy); cardParent.draw(localCanvas)` 真实覆盖内部绿像素、右侧溢出裁剪与圆角外 arc 裁剪并确保 `finally recycle()`（证据：`evidence/cycle-4/acceptor-remote-and-boundary.txt`）。
- **复现判断**：首次出现并已彻底根治，无复发。
- **终验全口径核对结果**：
  - 全部 3 条核心目标与 3 份验收契约（`K-01`、`K-02`、`K-03`）：**通过**（残余 `0`）。
  - 全部 11 项编号要求（`REQ-01`–`REQ-11`）：**全部满足**（`0bfe0fa...origin/main` `total_changed=72 violations=0`，`.deps/{delta,layout,locus}` 全 `0` 脏字节）。
  - 全部 18 项二元门禁（`G-01`–`G-18`）：**全部闭合**（`remaining-gates(down): 18 -> 11 -> 6 -> 5 -> 0`）。
  - 全部 5 项风险（`R-01`–`R-05`）：**全部退休**（`risks: 5/5`）。
  - 全部 4 个里程碑（`M-01`–`M-04`）：**全部 `已完成`**（`milestones: 4/4`）。
  - 硬预算：付费验证上限 `0 美元`，已用量 `0 美元`。

## 下一步要达成的结果

**当前状态**：`已完成`（`M-01`–`M-04` 全部 `已完成`，`R-01`–`R-05` 全部 `已退休`，`remaining-gates(down) = 0`，`cycle: 4/6`）。

- 无需再派发工作者或复评。
- 交回主 agent 按任务协议「运行记录」与「任务特定说明」第 5–6 条完成终态总结、向用户报告、提交并推送 `docs/native-image-typography-and-forms/` 终态记录至 `main`，并触发队列 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v3/basis-v3.md` 的下一棒接力会话。

## 门禁

- **当前应红**：无（全部 18 项门禁 `G-01..G-18` 均已闭合）。
- **终验已绿（`origin/main` `e5ba4ca` 干净克隆 + PR #8 远端 `run 50099493921` 三平台全绿）**：
  - `origin/main` 干净克隆：`[0/7]` `ensure-deps.sh`、`[1/7]` `moon fmt --check`、`[2/7]` `.mbti` 零漂移 + `check-ui-facade.py` 正向与 17 项负向变异（`ui_values=17 ui_types=37 ui_methods=405 builders=10 blueprints=6 leaked=0 ignore_hits=0 unknown=0`）、`[3/7]` 三后端 `moon check --deny-warn` + `check-editor-writer.py`、`[4/7]` native `201/201`（含 3 个 README doctest）、`[5/7]` js `199/199`（含 3 个 README doctest）、`[6/7]` wasm-gc `199/199`（含 3 个 README doctest）、`[7/7]` `test-native-host-gate.sh` + Phase 1 C11 + Phase 2 `bash scripts/test-ui-native.sh`（`ui_native ABI passed: moonbit_init=1 exports=10 callbacks=7`、C11 Release & ASan/UBSan 200 轮 `rss_stable=1 clean=1`、3 套黄金 C11/iOS `exact_match=1`、`UI JNI verified: methods=41 callbacks=5`、iOS `iphoneos` + `iphonesimulator` 29/29 XCTest `Passed`、`BASIS_UI_IOS_ENDURANCE rounds=200 weak_remaining=0 clean=1`）、`.deps/{delta,layout,locus}` `dirty_bytes=0`。
  - 远端 GitHub Actions `run 50099493921`（PR #8，`headSha=d1b0115`，合并提交 `e5ba4ca`）：
    - `check (ubuntu-latest)`（`job 154487718694`）：`SUCCESS`，`==> All basis CI gates passed.`
    - `check (ubuntu-24.04, true)` API 35 模拟器（`job 154487734727`）：`SUCCESS`，`Android UI host verification passed: abis=2 moonbit_init=1 unit_tests=7 android_tests=32 golden_reconciled=3 failed=0 unknown=0`，`BASIS_UI_ANDROID_ENDURANCE rounds=200 jni_leaks=0 clean=1`，`==> All basis CI gates passed.`
    - `check (macos-latest)`（`job 154487713400`）：`SUCCESS`，29/29 iOS XCTest、200 轮 `weak_remaining=0 clean=1`、3 套黄金 `exact_match=1`、`==> All basis CI gates passed.`
  - 合并与边界锁：PR #8 `state=MERGED`、`isDraft=false`、`mergeCommit=e5ba4ca`、`git merge-base --is-ancestor origin/native-image-typography-and-forms origin/main` 返回 `0`、远端分支保留、`git diff --name-only 0bfe0fa...origin/main` `total_changed=72 violations=0`。
- **不得退化**：全部 `G-01..G-18`、`K-01..K-03` 与 `REQ-01..REQ-11`。

## 工作者提案

（任务已终验完成，无待处理提案。）
