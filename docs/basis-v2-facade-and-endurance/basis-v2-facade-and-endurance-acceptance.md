# 验收记录：basis-v2-facade-and-endurance

本文件每圈覆盖，保留四个常设段落；末尾「工作者提案」供下一步工作者写入。

## 未闭合缺陷

无（`c5` 独立最终验收全部通过，无阻塞或非阻塞实现缺陷；全部 4 个里程碑 `M-01..M-04` 均标为 `已完成`，全部 5 项风险 `R-01..R-05` 均标为 `已退休`，状态头已推进至 `status: 已完成`）。

- **主干既有范围外现象登记（不阻塞）**：远端 `macos-latest` GitHub Actions Run `49925745079` 在 `attempt=1`（Phase 1 锁定路径 `BasisUITests/WindowGestureTests/testArticleEdge` 退出码 65）、`attempt=2`（Phase 1 iOS 26.5 Simulator `[CandidateGeneration] Result accumulator timeout` OSLog 串入 `Editor` stdout）与 `attempt=3`（GitHub arm64 runner 排队取消，`steps=0`）均发生于进入 Phase 2 `test-ui-native.sh` 之前（`reached_phase2_ui_native=False`），与基线既有 Phase 1 / 平台瞬态抖动同源；零产品代码改动经 `gh run rerun --failed` 后 `attempt=4` 全部 3 个平台作业 100% `SUCCESS`。

## 根因与范围

- **`c5` 最终独立验收核验范围**：在最后代码提交 `e2b6cab1e5b4ff09aebcb3e15fa628ab3f1ac310` 上执行完整双轨独立复验（完整证据：[verifier-c5.txt](file:///Users/draco/Work/fluxionlab/basis/main/docs/basis-v2-facade-and-endurance/evidence/cycle-5/verifier-c5.txt)）：
  1. **独立干净克隆完整 7/7 `bash scripts/ci.sh` 复验**：在 `/tmp/basis-c5-verify`（检出 `e2b6cab1e5b4ff09aebcb3e15fa628ab3f1ac310`，挂载只读 `.deps/{delta,layout,locus}`）一次性完整执行 `bash scripts/ci.sh`（耗时 `18m44s`，退出码 `0`，`==> All basis CI gates passed.`），随后验证 `python3 scripts/check-ui-nav-canvas-golden.py --self-test-mutations`（`8/8` 变异全拒）及清理临时克隆。关键实测指标：
     - `[1/7]–[2/7]`：`moon fmt --check ./src README.mbt.md` 与 `update-mbti.sh` 零漂移；`check-ui-facade.py` 报告 `ui_values=17 ui_types=33 ui_methods=359 builders=10 blueprints=5 leaked=0 ignore_hits=0 unknown=0` 且 `mutations_rejected=10`；`src/pkg.generated.mbti` 严格仅含 `pub fn version() -> String`，`src/app/pkg.generated.mbti` 8 根零变动。
     - `[3/7]–[6/7]`：三后端 `moon check --deny-warn` 零警告；`test-moon.sh` 全绿（`native 186/186`、`js 185/185`、`wasm-gc 185/185`），三端均发现并执行全部 3 个 README doctest（`'readme: workspace baseline'`、`'readme: press and close three business roots'`、`'readme: composable ui card with zero ignore'`）与 200 轮复合长稳测试 `ui_demos/endurance_test.mbt`。
     - `[7/7]`：Phase 1 全部 XCTest（`31/31`、`3/3`、`9/9`、`9/9`、`5/5`）与 `test-host-failures.sh` 全绿；Phase 2 `test-ui-native.sh` 全绿：`ui_native ABI passed: moonbit_init=1 exports=9 callbacks=5 failed=0 unknown=0`、C11 Release 200 轮 RSS `net_delta=32768 B rss_stable=1 asan=0 clean=1`、C11 ASan/UBSan `asan=1 clean=1`、Q-01/Q-02/Q-03 黄金 `exact_match=1`、Android UI JNI `methods=36 callbacks=4 failed=0 unknown=0`、本机 iOS Simulator `BASIS_UI_IOS_ENDURANCE rounds=200 normal=100 abrupt=100 weak_remaining=0 elapsed_ms=27651.4 clean=1` + `BASIS_UI_IOS_CUSTOM_ROOT depth=5 views=15 texts=3 buttons=3 press_ops=1 reconnect=1 clean=1` + `iOS UI host verification passed: sdks=2 moonbit_init=1 tests=16 golden_reconciled=3 failed=0 unknown=0`。
  2. **实时 GitHub Actions `gh` CLI 独立直查**：
     - 核对 `git rev-parse HEAD == git rev-parse origin/main == e2b6cab1e5b4ff09aebcb3e15fa628ab3f1ac310`，且 `gh run list --branch main --commit e2b6cab1...` 返回唯一匹配 `RUN_ID=49925745079`（`attempt=4`、`conclusion=success`），`gh run watch 49925745079 --exit-status` 退出 `0`；
     - 通过 `gh api repos/fluxionlab/basis/actions/jobs/<id>/logs` 直接核验全部 3 个平台作业实时日志：
       - `check (ubuntu-latest)`（Job `153910246504`，`success`）：Linux `/proc/self/statm` 200 轮 RSS `rss_40=32665600 rss_80=32710656 rss_120=32710656 rss_160=32710656 rss_200=32710656 peak_rss=33988608 net_delta=45056 rss_stable=1 asan=0 clean=1` + ASan/UBSan `clean=1` + 三后端 `186/185/185` + JNI `methods=36 callbacks=4`（**退休 `R-03`**）；
       - `check (ubuntu-24.04, true)`（Job `153910190258`，`success`）：Android API 35 模拟器 15 个编译/发现用例全通过（含 `endurance200RoundsRealViewsStaticLayoutJniAndZeroLeaks`），`BASIS_UI_ANDROID_ENDURANCE rounds=200 normal=100 abrupt=100 jni_leaks=0 elapsed_ms=17012 clean=1`、`Android UI host verification passed: abis=2 moonbit_init=1 unit_tests=6 android_tests=15 golden_reconciled=3 failed=0 unknown=0`（**退休 `R-04`**）；
       - `check (macos-latest)`（Job `153910188353`，`success`）：macOS C11 Release `net_delta=32768 rss_stable=1 clean=1` + ASan/UBSan `clean=1` + iOS Simulator 16/16 用例全通过、`BASIS_UI_IOS_ENDURANCE rounds=200 normal=100 abrupt=100 weak_remaining=0 elapsed_ms=71996.5 clean=1`、`BASIS_UI_IOS_CUSTOM_ROOT ... clean=1`、`iOS UI host verification passed: sdks=2 moonbit_init=1 tests=16 golden_reconciled=3 failed=0 unknown=0`（**退休 `R-05`**）。
  3. **全任务契约与边界总核查**：`K-1` / `K-2` / `K-3` 三份契约残余均为 `0`、`R-01..R-08` 编号要求零放宽全达标、Phase 1 锁定路径自基线 `3d9cc3c7` 至今 `git diff` 严格为空、主仓 `.deps/{delta,layout,locus}` 均处于锁定提交且 `0` 脏文件、非流程文档工作树完全干净。

## 下一步要达成的结果

- **任务状态**：`已完成`（全部 4 个里程碑 `M-01..M-04` 已关闭，全部 5 项风险 `R-01..R-05` 已退休）。
- **交回主 agent**：按「运行记录」补充终态总结并向用户报告；依据任务特定说明第 6 条（队列接力条款），将 `docs/basis-v2-facade-and-endurance/` 纯文档终态记录提交落盘并同步推送 `origin main`，随后启动新的队列接力会话。

## 门禁

- **当前应红**：无（全部里程碑与契约均已收口通过）。
- **完成应绿（全部已独立实测通过）**：
  - `bash scripts/ci.sh`（干净克隆 7/7 全绿，`18m44s`）
  - `python3 scripts/check-ui-facade.py` + `--self-test-mutations`（`10/10` 拒绝）
  - `python3 scripts/check-ui-nav-canvas-golden.py --self-test-mutations`（`8/8` 拒绝）
  - `gh run watch 49925745079 --exit-status`（对应 `origin/main == e2b6cab1e5b4ff09aebcb3e15fa628ab3f1ac310`，`ubuntu-latest` / `macos-latest` / `ubuntu-24.04` 三作业全部 `SUCCESS`）
  - Phase 1 锁定路径与 `.deps/{delta,layout,locus}` 零污染核验
- **不得退化**：
  - `K-1` 公开门面与三份黄金、`K-2` 四端 200 轮高压长稳零泄漏、`K-3` 文档/可替换业务根/三平台远端 CI、Phase 1 既有回归与 `.deps/*` 只读边界。

## 工作者提案

（任务已达终态 `已完成`，无后续工作者步骤。）
