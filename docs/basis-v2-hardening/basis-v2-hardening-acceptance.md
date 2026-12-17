# 验收记录：basis-v2-hardening

## 未闭合缺陷

- 无未闭合缺陷。
- **本圈关闭的历史缺陷卡**：
  - `focusFailureAndFullSyncCorrectionUnpinsVirtualListRow`（`BasisUIHostInstrumentedTest.java:4297`，根因：`配置接线·platforms/android_ui`）：在提交 `00ab5059265ed35e023f98ff8701f3ae5e41d20b`（合入 `origin/main` `111855cfbb285dd13adc037d2c00d4c951c3a978`）对应的 GitHub Actions `check (ubuntu-24.04, true)` API 35 模拟器作业（run `49971485665` job `154042035185`）中经 `23/23` 全量实跑验证通过，正式闭合。
- **任务终验结论（`c6`）**：**已完成**（全部 `4/4` 里程碑 `已完成`，全部 `4/4` 风险 `已退休`，全部 `3` 条核心目标契约 `K-1` / `K-2` / `K-3` 与全部 `12` 条编号要求 `R-01..R-12` 在 `origin/main` `111855cfbb285dd13adc037d2c00d4c951c3a978` 独立干净克隆与三平台远端 CI 上全量核验通过）。

## 根因与范围

- `M-04` 及全任务终验无新增实现缺陷或验证缺口。
- **跨平台独立核验摘要（`c6`）**：
  1. **Git / PR #6 / 隔离红线（`R-01`、`R-12`）**：独立核实 `origin/main == 111855cfbb285dd13adc037d2c00d4c951c3a978`、`origin/basis-v2-hardening == 00ab5059265ed35e023f98ff8701f3ae5e41d20b`（分支保留未删）、`git merge-base --is-ancestor 00ab5059 origin/main` 返回 `0`；PR #6（`MERGED`, `isDraft: false`, `mergedAt: 2026-12-17T05:13:05Z`）在最终 head `00ab5059` 上三作业全部 `SUCCESS`；`git diff --name-only 8c3b317c..origin/main` 共 45 个文件，`0` 项触及 Phase 1 锁定路径，`.deps/{delta,layout,locus}` 工作树干净且位于基线预期提交；`origin/main:.github/workflows/ci.yml` L31 `@delta` 默认 `ref` 精确为 `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`。
  2. **远端三平台 CI 独立日志复核（run `49971485665` attempt 2，head `00ab5059`）**：
     - `check (ubuntu-24.04, true)`（job `154042035185`）：检出 `@delta` `7a803b7c`、双 ABI APK（`x86_64 + arm64-v8a, moonbit_init=1`）、Android API 35 模拟器 `BasisUIHostInstrumentedTest` `23/23` 全绿（含全部 8 项新增用例与 `endurance200RoundsRealViewsStaticLayoutJniAndZeroLeaks`）、`unit_tests=6`、`golden_reconciled=3`（`exact_match=1`）、`==> All basis CI gates passed.`；
     - `check (ubuntu-latest)`（job `154042032779`）：检出 `@delta` `7a803b7c`、`UI facade`（`ui_methods=366`, `mutations_rejected=17`）、`exports=10`、C11 200 轮 Release（`rss_stable=1 net_delta=45056 clean=1`）+ ASan/UBSan（`asan=1 clean=1`）、3/3 黄金 `exact_match=1`、`UI JNI` `methods=37`、`==> All basis CI gates passed.`；
     - `check (macos-latest)`（job `154042033063`）：检出 `@delta` `7a803b7c`、`UI facade`（`ui_methods=366`, `mutations_rejected=17`）、`exports=10`、C11 200 轮 Release（`rss_stable=1 net_delta=16384 clean=1`）+ ASan/UBSan（`asan=1 clean=1`）、`BasisUI XCTest` `23/23`、iOS 200 轮 `weak_remaining=0 clean=1`、iOS 3/3 黄金 `exact_match=1`、`==> All basis CI gates passed.`。
  3. **`origin/main` 独立干净克隆全量终验（`111855cfbb285dd13adc037d2c00d4c951c3a978`，`/tmp/basis-v2-hardening-c6-verify`，验后已删）**：
     - 完整 7/7 `bash scripts/ci.sh`（耗时 `18m35s`，退出码 `0`）：`moon fmt --check`、`.mbti` 零漂移、`check-ui-facade.py`（`ui_values=17 ui_types=33 ui_methods=366 builders=10 blueprints=5 leaked=0 ignore_hits=0 unknown=0`）+ `--self-test-mutations`（`mutations_rejected=17`）、三后端 `moon check --deny-warn` & `test-moon.sh`（native `194/194`、js `193/193`、wasm-gc `193/193`）、`test-ui-native.sh`（`exports=10 callbacks=5`、C11 Release 200 轮 `rss_stable=1 net_delta=65536 clean=1`、ASan/UBSan `asan=1 clean=1`、C11 3/3 黄金 `exact_match=1`、Android JNI Clang + `check-ui-jni.py` `methods=37`、本机 iOS Simulator `Passed 23 of 23`、iOS 200 轮 `weak_remaining=0 clean=1`、iOS 3/3 黄金 `exact_match=1`）、Phase 1 全套门禁与 `test-host-failures.sh`、`.deps/*` 零污染校验全部零警告通过；
     - 补充在干净克隆上运行 `bash scripts/build-ui-root.sh`：`ui_native ABI passed: moonbit_init=1 exports=10 callbacks=5 failed=0 unknown=0`，单归档构建通过且工作树/`.deps/*` 保持干净。
- **风险全量退休**：`R-02`（`d0`）、`R-01`（`c6`）、`R-03`（`c6`）、`R-04`（`c6`），`risks: 4/4`。

## 下一步要达成的结果

- **归属**：无（全部里程碑 `M-01..M-04` 已完成，`status: 已完成`，任务进入终态）。
- **主 agent 收尾动作**（按任务文档终态与队列接力条款）：
  1. 在 `retro.md` 补充任务终止总结；
  2. 提交 `docs/basis-v2-hardening/` 终态记录，合并 `origin/main` 并推送至 `main`；
  3. 向用户报告终态总结，并按队列接力条款启动下一队列会话。

## 门禁

- **当前应红**：无。
- **完成应绿（全量已通过）**：
  - `origin/main`（`111855cfbb285dd13adc037d2c00d4c951c3a978`）独立干净克隆完整 7/7 `bash scripts/ci.sh`（实测 `18m35s`，退出码 `0`）
  - `origin/main` 独立干净克隆 `bash scripts/build-ui-root.sh`（退出码 `0`，`moonbit_init=1 exports=10`）
  - PR #6（`https://github.com/fluxionlab/basis/pull/6`）三平台远端 CI（run `49971485665`：`check (ubuntu-latest)`、`check (macos-latest)`、`check (ubuntu-24.04, true)` 全部 `SUCCESS`）并合入 `origin/main`
  - `git fetch origin && git merge-base --is-ancestor 00ab5059265ed35e023f98ff8701f3ae5e41d20b origin/main`（退出码 `0`）
  - 隔离红线校验：`8c3b317c..origin/main` `total_changed=45 locked_violations=0`，`.deps/{delta,layout,locus}` 工作树干净
- **不得退化**：
  - `M-01`–`M-04` 全部 12 条编号要求（`R-01..R-12`）与 3 条核心目标契约（`K-1`–`K-3`）；
  - Phase 1 锁定路径与 `.deps/{delta,layout,locus}` 零改动；
  - Q-01（15 步）/ Q-02（18 步）/ Q-03（19 步）三份黄金轨迹在同构、C11、iOS、Android 全端 `exact_match=1`；
  - `src/` 仅导出 `version()`、`src/app/` 8 根零漂移、`src/ui/` 17 值 / 33 类型 / 366 方法零泄漏且 17 项负向变异全拒。

## 工作者提案

（任务已于 `c6` 终验完成，无后续工作者提案。）
