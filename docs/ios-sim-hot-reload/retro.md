# 运行记录：ios-sim-hot-reload

<!-- generated-by: orchestrated-task | template-sha256: e585c1c01309 | generated-at: 2026-12-22 -->

## d0 · 主 agent（首次立项）
- **模型与强度**：Gemini Neon (High)
- **结论**：完成源码调研、立项期三项最小验证实验（退休 `R-01` 与 `R-02`）、七部分设计文档（`D-01`–`D-05`、`R-01`–`R-06`、`C-01`–`C-03`、`M-01`–`M-05`、`C=9`）与 runner 状态头初始化，提交首次立项评审。
- **上一轮预期核对**：无（首次进入）。
- **本轮预期与预计投入**：预期独立评审核验立项四条件（无阻塞问题、契约齐全且有真实切片运行、风险均有消除方式且立项期义务已退休、`M-01` 竖切），预计投入 1 轮独立评审（~3–5 分钟）。
- **偏离说明**：无。
- **证据位置**：
  - `docs/ios-sim-hot-reload/ios-sim-hot-reload.md`
  - `docs/ios-sim-hot-reload/evidence/d0/exp1_dylib_build_and_sim_dlopen.txt`
  - `docs/ios-sim-hot-reload/evidence/d0/exp3_baseline_and_container.txt`
- **本轮用量**：无（执行环境未报告 token/费用）。
- **活动墙钟**：~8 min（含 3 项真实编译器与 iOS Simulator 实验）。
- **下一步**：派发独立评审（首次立项的评审）。

## d0 · 独立评审（首次立项的评审）
- **模型与强度**：Gemini Neon (High)
- **结论**：**通过**（0 项阻塞，4 项非阻塞注意事项 `N-01`–`N-04`；状态头已置为 `status: 实现中`，`next-step` 指向 `M-01-S1`）。
- **上一轮预期核对**：
  - 主 agent d0 预期「独立评审核验立项四条件」：**命中**（证据：`docs/ios-sim-hot-reload/ios-sim-hot-reload-review.md`）。
- **本轮预期与预计投入**：见 `docs/ios-sim-hot-reload/ios-sim-hot-reload-acceptance.md`「下一步要达成的结果」（3 条针对 `M-01-S1` 的可二元判定预期；预计工作者 10–20 min + 验收者 5–10 min）。
- **偏离说明**：无。
- **证据位置**：
  - `docs/ios-sim-hot-reload/ios-sim-hot-reload-review.md`
  - `docs/ios-sim-hot-reload/ios-sim-hot-reload-acceptance.md`
  - `docs/ios-sim-hot-reload/ios-sim-hot-reload.md`（状态头）
  - 独立代码与门禁核验：`platforms/ios_ui/{BasisUIHost.{h,m},BasisUIViews.{h,m},BasisUITextParagraph.h,BasisUI.xcodeproj/project.pbxproj}`、`src/ui_native/{abi.h,stub.c,entry.mbt}`、`src/ui/core.mbt`、`platforms/shared/{basis_text_pool.h,basis_ui_wire.h}`、`scripts/{build-ios-ui.sh,test-ios-ui.sh,test-native-hosts.sh,test-host-failures.sh,basis-tool.sh}`、`python3 scripts/check-ui-facade.py` 与四上游 git 锚点零污染校验。
- **本轮用量**：无（执行环境未报告 token/费用）。
- **活动墙钟**：~4 min。
- **下一步**：主 agent 按 `status: 实现中` 派发 `M-01-S1` 工作者。

## c1 · 主 agent（派发 `M-01-S1` 工作者）
- **模型与强度**：Gemini Neon (High)
- **派发对象**：工作者（`M-01-S1`，模型 `Gemini Helium (High)`）
- **结论摘要**：立项评审 d0 `通过`，核对状态头与验收记录一致（均指向 `M-01-S1`），派发 `M-01-S1` 工作者。
- **本轮用量**：无。
- **活动墙钟**：<1 min。
- **下一步**：等待 `M-01-S1` 工作者提交检查点与提案，随后派发第 1 圈验收者。

## c1 · 工作者（`M-01-S1`）
- **模型与强度**：Gemini Helium (High)
- **结论**：完成 `M-01-S1` 代码、单测、双 SDK 门禁证据与检查点提交 `3e5c61a`（`M-01` 保持 `开放`，待 `M-01-S2` 完成），交由验收者判定。
- **上一轮预期核对**（`ios-sim-hot-reload-acceptance.md`「下一步要达成的结果」）：
  - 预期 1（`scripts/test-ios-ui.sh` 双 SDK 零警告、`_moonbit_init == 1`、黄金与新增单测全绿）：自查通过（37/37 Passed，Q-01/Q-02/Q-03 `exact_match=1`，200 轮长稳 `clean=1`）。
  - 预期 2（`check-ui-facade.py` 正负向全绿且 `git diff` 仅含 `platforms/ios_ui/`）：自查通过（17 项变异全拒，`df2e03b..3e5c61a` 仅 6 个 `platforms/ios_ui/` 文件，`.deps/*` 0 dirty）。
  - 预期 3（检查点提交与「工作者提案」落盘）：已完成（`3e5c61a`）。
- **本轮预期与预计投入**：待验收者独立核验 `M-01-S1`（预计 5–10 min）。
- **偏离说明**：无（首轮编译因 `BasisUIBackend` 同名 ivar 遮蔽 C 符号报错，改为 `fn_*` 前缀后零警告通过；`iphoneos` `BasisUIBackend.o`/`BasisUIHost.o` 确认 `0` `dl*` 符号）。
- **证据位置**：
  - 提交：`3e5c61a`
  - `docs/ios-sim-hot-reload/evidence/cycle-1/test-ios-ui.txt`
  - `docs/ios-sim-hot-reload/evidence/cycle-1/check-ui-facade.txt`
  - `docs/ios-sim-hot-reload/evidence/cycle-1/check-ui-facade-mutations.txt`
  - `docs/ios-sim-hot-reload/evidence/cycle-1/symbol-isolation.txt`
  - `docs/ios-sim-hot-reload/ios-sim-hot-reload-acceptance.md`（「工作者提案」）
- **本轮用量**：无（执行环境未报告 token/费用）。
- **活动墙钟**：~6 min。
- **下一步**：返回「工作者提案」位置交主 agent 派发第 1 圈验收者。

## c1 · 主 agent（派发第 1 圈验收者）
- **模型与强度**：Gemini Neon (High)
- **派发对象**：验收者（第 1 圈，模型 `Gemini Neon (High)`）
- **结论摘要**：核对 `M-01-S1` 工作者已留下检查点提交 `3e5c61a` 与「工作者提案」，派发第 1 圈验收者在干净克隆上独立复验。
- **本轮用量**：无。
- **活动墙钟**：<1 min。
- **下一步**：等待第 1 圈验收者结论。

## c1 · 验收者（第 1 圈：`M-01-S1`）
- **模型与强度**：Gemini Neon (High)
- **结论**：**接受**（`M-01` 保持 `开放`，进度量 `m01_checks_passed: 0 -> 1`，`cycle: 0/9 -> 1/9`，`next-step` 推进至 `M-01-S2`）。
- **上一轮预期核对**（`ios-sim-hot-reload-acceptance.md`「下一步要达成的结果」）：
  - 预期 1（`scripts/test-ios-ui.sh` 双 SDK 零警告、`_moonbit_init == 1`、3 套黄金与新增单测全绿）：**命中**（干净克隆 `3e5c61a` 实测 `sdks=2 moonbit_init=1 tests=37 golden_reconciled=3 failed=0 unknown=0`，200 轮长稳 `weak_remaining=0 clean=1`，`iphoneos` `BasisUIBackend.o`/`BasisUIHost.o` 均 `0` 个 `dl*` 与模拟器开发态符号；证据：`docs/ios-sim-hot-reload/evidence/cycle-1/verifier-clean-clone.txt`）。
  - 预期 2（`check-ui-facade.py` 正负向全绿且 `git diff` 仅含 `platforms/ios_ui/`）：**命中**（正向 `leaked=0 ignore_hits=0 unknown=0`，17 项负向变异全拒，`df2e03b..3e5c61a` 仅 6 个 `platforms/ios_ui/` 文件，`scripts/test-ui-native.sh --c11-only` 不退化全绿，`.deps/*` 均 `dirty=0`；证据：`docs/ios-sim-hot-reload/evidence/cycle-1/verifier-clean-clone.txt`）。
  - 预期 3（检查点提交与「工作者提案」落盘）：**命中**（提交 `3e5c61a` 与验收记录「工作者提案」齐全）。
- **本轮预期与预计投入**：见 `docs/ios-sim-hot-reload/ios-sim-hot-reload-acceptance.md`「下一步要达成的结果」（3 条针对 `M-01-S2` 的可二元判定预期，含 `hotSwap` 失败分支 `lastAppliedSeq` 一致性与 `BasisUIBackend` NUL 扫描两项非阻塞加固；预计工作者 12–20 min + 验收者 6–10 min）。
- **偏离说明**：无。
- **证据位置**：
  - `docs/ios-sim-hot-reload/evidence/cycle-1/verifier-clean-clone.txt`
  - `docs/ios-sim-hot-reload/ios-sim-hot-reload-acceptance.md`
  - `docs/ios-sim-hot-reload/ios-sim-hot-reload.md`（状态头）
- **本轮用量**：无（执行环境未报告 token/费用）。
- **活动墙钟**：~4 min（含提交 `3e5c61a` 干净克隆全量复验 `1m20s` 与对抗性源码审查）。
- **下一步**：主 agent 派发 `M-01-S2` 工作者。

## c2 · 主 agent（派发 `M-01-S2` 工作者）
- **模型与强度**：Gemini Neon (High)
- **派发对象**：工作者（`M-01-S2`，模型 `Gemini Helium (High)`）
- **结论摘要**：第 1 圈验收结论 `接受`（`cycle=1/9`，`progress: m01_checks_passed(up): 0, 1`），核对状态头与验收记录均已推进至 `M-01-S2`，派发新工作者执行 `M-01-S2`。
- **本轮用量**：无。
- **活动墙钟**：<1 min。
- **下一步**：等待 `M-01-S2` 工作者提交检查点与提案，随后派发第 2 圈验收者。

## c2 · 工作者（`M-01-S2`）
- **模型与强度**：Gemini Helium (High)
- **结论**：完成 `M-01-S2`（`tools/basis_tool/` 零 Python 监听/校验/staging 子命令、`scripts/preview-ios-ui.sh`、`scripts/test-ios-preview.sh --phase m01`、cycle 1 两项非阻塞加固及 `ui_nodes` 真实 UIKit 读回），全部验收门禁通过，检查点提交 `097f18f`，已将 `M-01` 标为 `待审`，交由第 2 圈验收者独立复验。
- **上一轮预期核对**（`ios-sim-hot-reload-acceptance.md`「下一步要达成的结果」）：
  - 预期 1（`test-ios-preview.sh --phase m01` 在毒化 `python3`/`npm` 与只读仓外多包工程下全绿并输出实测耗时）：自查通过（`pid=91162 rounds=10 hot_xcodebuild=0 hot_simctl_install=0 python_used=0 npm_used=0 min=1586ms median=1675ms max=1707ms`）。
  - 预期 2（`test-ios-ui.sh`、`test-external-app.sh`、`check-ui-facade.py` 正负向全绿，`_build/native/`/锁定路径/`.deps/*` 零污染）：自查通过（37/37 XCTest、3 套黄金 `exact_match=1`、`iphoneos` 0 `dl*`、17 项门面负向变异全拒、`.deps/*` 均 `dirty=0`）。
  - 预期 3（检查点提交、`M-01` 标 `待审`、「工作者提案」落盘）：已完成（`097f18f`）。
- **本轮预期与预计投入**：待第 2 圈验收者在干净克隆上独立复验 `M-01`（预计 6–10 min）。
- **偏离说明**：无。
- **证据位置**：
  - 提交：`097f18f`
  - `docs/ios-sim-hot-reload/evidence/cycle-2/test-ios-preview.txt`
  - `docs/ios-sim-hot-reload/evidence/cycle-2/test-ios-ui.txt`
  - `docs/ios-sim-hot-reload/evidence/cycle-2/test-external-app.txt`
  - `docs/ios-sim-hot-reload/evidence/cycle-2/check-ui-facade.txt`
  - `docs/ios-sim-hot-reload/evidence/cycle-2/check-ui-facade-mutations.txt`
  - `docs/ios-sim-hot-reload/evidence/cycle-2/symbol-isolation.txt`
  - `docs/ios-sim-hot-reload/ios-sim-hot-reload-acceptance.md`（「工作者提案」）
- **本轮用量**：无（执行环境未报告 token/费用）。
- **活动墙钟**：~10 min。
- **下一步**：返回「工作者提案」位置交主 agent 派发第 2 圈验收者。

## c2 · 主 agent（派发第 2 圈验收者）
- **模型与强度**：Gemini Neon (High)
- **派发对象**：验收者（第 2 圈，模型 `Gemini Neon (High)`）
- **结论摘要**：核对 `M-01-S2` 工作者已留下检查点提交 `097f18f`、`M-01` 已标 `待审` 且落盘「工作者提案」，派发第 2 圈验收者在干净克隆上执行 `M-01` 全量里程碑复验。
- **本轮用量**：无。
- **活动墙钟**：<1 min。
- **下一步**：等待第 2 圈验收者结论。

## c2 · 验收者（第 2 圈：`M-01-S2` / `M-01` 里程碑验收）
- **模型与强度**：Gemini Neon (High)
- **结论**：**接受**（`M-01` 标为 `已完成`，退休风险 `R-03`、`R-04`，进度量 `m01_checks_passed: 0, 1 -> 6` 后切换至 `m02_replay_scenarios_passed(up): 0`，`milestones: 1/5`，`risks: 4/6`，`cycle: 1/9 -> 2/9`，`current-milestone: M-02`，`next-step` 推进至 `M-02-S1`）。
- **上一轮预期核对**（`ios-sim-hot-reload-acceptance.md`「下一步要达成的结果」）：
  - 预期 1（`test-ios-preview.sh --phase m01` 在毒化 `python3`/`npm` 与只读仓外多包工程下通过，全程 `PID` 不变、热更新期 `xcodebuild`/`simctl install` 为 `0`、每轮 `clean_dispose=1 pool_clean=1 dlclose_ok=1`，输出实测耗时 `<= 3s`）：**命中**（干净克隆 `097f18f` 实测：`pid=965 rounds=10 hot_xcodebuild=0 hot_simctl_install=0 python_used=0 npm_used=0 min=1649ms median=1666ms max=1686ms failed=0 unknown=0`，4 项负向判别自检全拒，容器仅余 1 个活跃 `.dylib` 且 `assets_v1` 已清理；证据：`docs/ios-sim-hot-reload/evidence/cycle-2/verifier-clean-clone.txt`）。
  - 预期 2（`test-ios-ui.sh`、`test-external-app.sh`、`check-ui-facade.py` 正负向全绿，`_build/native/`、锁定路径与 `.deps/*` 零污染）：**命中**（`test-ios-ui.sh` 双 SDK、`_moonbit_init=1`、37/37 XCTest 含新增 NUL 扫描与 `hotSwap` 失败 `lastAppliedSeq` 回归单测、3 套黄金 `exact_match=1`、200 轮长稳 `weak_remaining=0 clean=1`；`iphoneos` `BasisUIBackend.o`/`BasisUIHost.o` 均 `0` 个 `dl*` 与开发态符号；`test-external-app.sh` 与 `test-ui-native.sh --c11-only` 零回归；`check-ui-facade.py` 正负向全绿；`tools/basis_tool` `moon check --deny-warn` 与严格 C11 零警告；`df2e03b..097f18f` 零触碰 Phase 1 锁定路径与 `src/`；`.deps/*` 均 `dirty=0`；另经对抗性实测默认内置根、`--custom --watch` 实时热切与初始编译错误冷启动降级/恢复全部通过；证据：`docs/ios-sim-hot-reload/evidence/cycle-2/verifier-clean-clone.txt`）。
  - 预期 3（检查点提交、`M-01` 标 `待审`、「工作者提案」落盘）：**命中**（检查点 `097f18f`、`M-01` 已标 `待审`、「工作者提案」齐全）。
- **估算核对点（M-01 完成）**：M-01 实测 2 圈完成（预算 3 圈）；单步工作者实测 `6–10 min`（原假设 `10–20 min`），单圈验收者实测 `4–5 min`（原假设 `5–10 min`），整体快于预期，维持 `C=9` 无需重估。
- **进度量换量理由**：`M-01` 已全部完成（`m01_checks_passed = 6/6`），按里程碑切换至 `M-02` 进度量 `m02_replay_scenarios_passed(up)`，当前未实现重放功能实测初值为 `0`。
- **本轮预期与预计投入**：见 `docs/ios-sim-hot-reload/ios-sim-hot-reload-acceptance.md`「下一步要达成的结果」（3 条针对 `M-02-S1` 的可二元判定预期；预计工作者 10–18 min + 验收者 5–8 min）。
- **偏离说明**：无。
- **证据位置**：
  - `docs/ios-sim-hot-reload/evidence/cycle-2/verifier-clean-clone.txt`
  - `docs/ios-sim-hot-reload/ios-sim-hot-reload-acceptance.md`
  - `docs/ios-sim-hot-reload/ios-sim-hot-reload.md`（状态头与里程碑/风险表）
- **本轮用量**：无（执行环境未报告 token/费用）。
- **活动墙钟**：~6 min（含提交 `097f18f` 独立干净克隆全量复验 + 3 项对抗性实测）。
- **下一步**：主 agent 派发 `M-02-S1` 工作者。

## c3 · 主 agent（派发 `M-02-S1` 工作者）
- **模型与强度**：Gemini Neon (High)
- **派发对象**：工作者（`M-02-S1`，模型 `Gemini Helium (High)`）
- **结论摘要**：第 2 圈验收结论 `接受`（`M-01` 标为 `已完成`，`milestones=1/5`，退休 `R-03`/`R-04`，`risks=4/6`，`cycle=2/9`），核对状态头与验收记录均已推进至 `M-02-S1`，派发新工作者执行 `M-02-S1`。
- **本轮用量**：无。
- **活动墙钟**：<1 min。
- **下一步**：等待 `M-02-S1` 工作者提交检查点与提案，随后派发第 3 圈验收者。

## c3 · 工作者（`M-02-S1`）
- **模型与强度**：Gemini Helium (High)
- **结论**：完成 `M-02-S1`（`BasisUIDevReplay.{h,m}`、`BasisUIHost`/`BasisUIViews` 录制/重放/原生同步、`cmd.txt`->`cmd_resp.json` 命令信箱与 `reset_state`、`basis_tool` `ack-node-get`/`ack-node-missing`、`BasisUIHostTests` 2 项新单测及 `scripts/test-ios-preview.sh` `--phase m01|m02|all` 端到端验证），全部适用门禁通过，检查点提交 `8348440`，已将 `M-02` 标为 `待审`，交第 3 圈验收者独立复验。
- **上一轮预期核对**（`ios-sim-hot-reload-acceptance.md`「下一步要达成的结果」）：
  - 预期 1（`scripts/test-ios-preview.sh` M-01+M-02 在毒化 `python3`/`npm` 与真实模拟器下全绿）：自查通过（`NEGATIVE_SELF_CHECK_OK rejected=7`、`M01_PASS median_ms=1682 max_ms=1728`、`M02_RELOAD_PRESERVE_OK replayed=4 skipped=0 fallback=4 scroll_y=180 asset_loads=4`、`M02_DELETED_NODE_TOLERANCE_OK replayed=3 skipped=1`、`M02_RESET_STATE_OK`、`hot_xcodebuild=0 hot_simctl_install=0`）。
  - 预期 2（`test-ios-ui.sh` 39/39、双 SDK、`_moonbit_init == 1`、`check-ui-facade.py` 正负向全绿、`iphoneos` 0 开发态/重放/`dl*` 符号、零触碰锁定路径与 `src/`、`.deps/*` 0 dirty）：自查通过（另有 `test-ui-native.sh --c11-only` Release + ASan/UBSan 200 轮 `clean=1`）。
  - 预期 3（检查点提交、`M-02` 标 `待审`、「工作者提案」落盘）：已完成（`8348440`）。
- **本轮预期与预计投入**：待第 3 圈验收者在干净克隆上独立复验 `M-02`（预计 5–8 min）。
- **偏离说明**：无（首轮 `test-ios-preview.sh` 因 M-02 夹具删减节点时残留未使用 `note_text` 被 `--deny-warn` 拒收，移除条件外声明后全量通过；`tools/basis_tool/src/pkg.generated.mbti` 同步纳入 `moon` 生成的 `type EntryStat`）。
- **证据位置**：
  - 提交：`8348440`
  - `docs/ios-sim-hot-reload/evidence/cycle-3/test-ios-preview.txt`
  - `docs/ios-sim-hot-reload/evidence/cycle-3/test-ios-ui.txt`
  - `docs/ios-sim-hot-reload/evidence/cycle-3/check-ui-facade.txt`
  - `docs/ios-sim-hot-reload/evidence/cycle-3/check-ui-facade-mutations.txt`
  - `docs/ios-sim-hot-reload/evidence/cycle-3/symbol-isolation.txt`
  - `docs/ios-sim-hot-reload/evidence/cycle-3/test-ui-native-c11.txt`
  - `docs/ios-sim-hot-reload/ios-sim-hot-reload-acceptance.md`（「工作者提案」）
- **本轮用量**：无（执行环境未报告 token/费用）。
- **活动墙钟**：~9 min。
- **下一步**：返回「工作者提案」位置交主 agent 派发第 3 圈验收者。

## c3 · 主 agent（派发第 3 圈验收者）
- **模型与强度**：Gemini Neon (High)
- **派发对象**：验收者（第 3 圈，模型 `Gemini Neon (High)`）
- **结论摘要**：核对 `M-02-S1` 工作者已留下检查点提交 `8348440`、`M-02` 已标 `待审` 且落盘「工作者提案」，派发第 3 圈验收者在干净克隆上执行 `M-02` 全量里程碑复验。
- **本轮用量**：无。
- **活动墙钟**：<1 min。
- **下一步**：等待第 3 圈验收者结论。

## c3 · 验收者（第 3 圈：`M-02-S1` / `M-02` 里程碑验收）
- **模型与强度**：Gemini Neon (High)
- **结论**：**接受**（`M-02` 标为 `已完成`，退休风险 `R-05`，进度量 `m02_replay_scenarios_passed: 0 -> 5` 后切换至 `m03_hud_checks_passed(up): 0`，`milestones: 2/5`，`risks: 5/6`，`cycle: 2/9 -> 3/9`，`current-milestone: M-03`，`next-step` 推进至 `M-03-S1`）。
- **上一轮预期核对**（`ios-sim-hot-reload-acceptance.md`「下一步要达成的结果」）：
  - 预期 1（`bash scripts/test-ios-preview.sh` 涵盖 M-01 与 M-02 全部用例含重放负向判别自检，在真实 iOS Simulator 与毒化 `python3`/`npm` 下通过）：**命中**（干净克隆 `8348440` 实测：`NEGATIVE_SELF_CHECK_OK rejected=7`，`M01_PASS pid=42397 rounds=10 hot_xcodebuild=0 hot_simctl_install=0 python_used=0 npm_used=0 median_ms=1653 max_ms=1682`，`M02_INTERACTION_OK recorded_events=4 scroll_y=180 text=DeepHello42`，`M02_RELOAD_PRESERVE_OK replayed=4 skipped=0 fallback=4 scroll_y=180 asset_loads=4`、`total_ms=1686`，`M02_DELETED_NODE_TOLERANCE_OK replayed=3 skipped=1`、`total_ms=1704`，`M02_RESET_STATE_OK`，`M02_PASS pid=49866`，且 `--phase m02` 独立运行亦全绿；证据：`docs/ios-sim-hot-reload/evidence/cycle-3/verifier-clean-clone.txt`）。
  - 预期 2（`test-ios-ui.sh`、`check-ui-facade.py` 正负向全绿，`iphoneos` 零开发态/动态库符号，零触碰 Phase 1 锁定路径与 `src/`，`.deps/*` 零污染）：**命中**（`test-ios-ui.sh` 双 SDK、`_moonbit_init=1`、39/39 XCTest 含新增 2 项重放单测、3 套黄金 `exact_match=1`、200 轮长稳 `weak_remaining=0 clean=1`；`iphoneos` `BasisUIBackend.o`/`BasisUIDevReplay.o`/`BasisUIHost.o`/`BasisUIViews.o` 严格 `-Wall -Wextra -Werror -Wswitch-enum` 均 `dl_syms=0 dev_syms=0`；`check-ui-facade.py` 正负向 17/17 变异全拒；`tools/basis_tool` `moon check --deny-warn` 与 C11 严格零警告；`test-external-app.sh` 与 `test-ui-native.sh --c11-only` 零回归；`df2e03b..8348440` 零触碰 Phase 1 锁定路径与 `src/`；`.deps/*` 均 `dirty=0`；证据：`docs/ios-sim-hot-reload/evidence/cycle-3/verifier-clean-clone.txt`）。
  - 预期 3（检查点提交、`M-02` 标 `待审`、「工作者提案」落盘）：**命中**（提交 `8348440`、`M-02` 已标 `待审`、「工作者提案」齐全）。
- **进度量换量理由**：`M-02` 已全部完成（`m02_replay_scenarios_passed = 5/5`），按里程碑切换至 `M-03` 进度量 `m03_hud_checks_passed(up)`，当前未实现 Dev HUD 实测初值为 `0`。
- **本轮预期与预计投入**：见 `docs/ios-sim-hot-reload/ios-sim-hot-reload-acceptance.md`「下一步要达成的结果」（3 条针对 `M-03-S1` 的可二元判定预期；预计工作者 10–18 min + 验收者 5–8 min）。
- **偏离说明**：无。
- **证据位置**：
  - `docs/ios-sim-hot-reload/evidence/cycle-3/verifier-clean-clone.txt`
  - `docs/ios-sim-hot-reload/ios-sim-hot-reload-acceptance.md`
  - `docs/ios-sim-hot-reload/ios-sim-hot-reload.md`（状态头与里程碑/风险表）
- **本轮用量**：无（执行环境未报告 token/费用）。
- **活动墙钟**：~5 min（含提交 `8348440` 独立干净克隆全量复验 + 符号隔离与对抗性代码审查）。
- **下一步**：主 agent 派发 `M-03-S1` 工作者。

## c4 · 主 agent（派发 `M-03-S1` 工作者）
- **模型与强度**：Gemini Neon (High)
- **派发对象**：工作者（`M-03-S1`，模型 `Gemini Helium (High)`）
- **结论摘要**：第 3 圈验收结论 `接受`（`M-02` 标为 `已完成`，`milestones=2/5`，退休 `R-05`，`risks=5/6`，`cycle=3/9`），核对状态头与验收记录均已推进至 `M-03-S1`，派发新工作者执行 `M-03-S1`。
- **本轮用量**：无。
- **活动墙钟**：<1 min。
- **下一步**：等待 `M-03-S1` 工作者提交检查点与提案，随后派发第 4 圈验收者。

## c4 · 工作者（`M-03-S1`）
- **模型与强度**：Gemini Helium (High)
- **结论**：完成 `M-03-S1` 全部实现、单测、E2E 与隔离核验，检查点提交 `3ff0a84`，`M-03` 已标为 `待审`，提交第 4 圈验收。
- **关键结果**：
  - `moon check --target native --deny-warn`（`tools/basis_tool`）与 `python3 scripts/check-ui-facade.py`（正负向 17/17 变异全拒）通过；
  - `bash scripts/test-ios-ui.sh` 双 SDK 零警告通过，`_moonbit_init=1`，42/42 XCTest 全绿（含 3 项新增 Dev HUD 单测），3 套黄金 `exact_match=1`，200 轮长稳 `weak_remaining=0 clean=1`；
  - `bash scripts/test-ios-preview.sh`（默认 `all`：`m01`+`m02`+`m03` + `NEGATIVE_SELF_CHECK_OK rejected=10`，毒化 `python3`/`npm`）全绿：`M01_PASS median_ms=1661 max_ms=1678`、`M02_PASS replayed=4 fallback=4 skipped_on_delete=1`、`M03_PASS pid=1429 views=10 font_size=20->30 hot_xcodebuild=0 hot_simctl_install=0 python_used=0 npm_used=0`、`REPO_BUILD_UNPOLLUTED_OK`；
  - `iphoneos` 所有 ObjC `.o`（含 `BasisUIDevHUD.o`/`BasisUIDevReplay.o`/`BasisUIBackend.o`/`BasisUIHost.o`）零 Dev HUD/Replay/`dl*` 符号（`BasisUIDevHUD.o`/`BasisUIDevReplay.o` 仅含空 Mach-O 标签 `ltmp0`/`ltmp1`），`locked_path_hits=0`，四只读上游 `dirty=0`。
- **偏离说明**：无。
- **证据位置**：
  - `docs/ios-sim-hot-reload/evidence/cycle-4/test-ios-ui.txt`
  - `docs/ios-sim-hot-reload/evidence/cycle-4/test-ios-preview.txt`
  - `docs/ios-sim-hot-reload/evidence/cycle-4/isolation-and-locks.txt`
  - `docs/ios-sim-hot-reload/evidence/cycle-4/iphoneos-sym-detail.txt`
  - `docs/ios-sim-hot-reload/ios-sim-hot-reload-acceptance.md`（「工作者提案」）
- **本轮用量**：无（执行环境未报告 token/费用）。
- **活动墙钟**：~14 min。
- **下一步**：验收者独立复验检查点 `3ff0a84`（`M-03` 与 `R-06`）。

## c4 · 主 agent（派发第 4 圈验收者）
- **模型与强度**：Gemini Neon (High)
- **派发对象**：验收者（第 4 圈，模型 `Gemini Neon (High)`）
- **结论摘要**：核对 `M-03-S1` 工作者已留下检查点提交 `3ff0a84`、`M-03` 已标 `待审` 且落盘「工作者提案」，派发第 4 圈验收者在干净克隆上执行 `M-03` 全量里程碑复验。
- **本轮用量**：无。
- **活动墙钟**：<1 min。
- **下一步**：等待第 4 圈验收者结论。

## c4 · 验收者（第 4 圈：`M-03-S1` / `M-03` 里程碑验收）
- **模型与强度**：Gemini Neon (High)
- **结论**：**接受**（`M-03` 标为 `已完成`，退休最后一项开放风险 `R-06`，进度量 `m03_hud_checks_passed: 0 -> 5` 后切换至 `m04_gate_checks_passed(up): 0`，`milestones: 3/5`，`risks: 6/6`，`cycle: 3/9 -> 4/9`，`current-milestone: M-04`，`next-step` 推进至 `M-04-S1`）。
- **上一轮预期核对**（`ios-sim-hot-reload-acceptance.md`「下一步要达成的结果」）：
  - 预期 1（`bash scripts/test-ios-preview.sh` 涵盖 M-01、M-02、M-03 全部用例含 Dev HUD 负向判别自检，在真实 iOS Simulator 与毒化 `python3`/`npm` 下通过）：**命中**（干净克隆 `3ff0a84` 实测：`NEGATIVE_SELF_CHECK_OK rejected=10`，`M01_PASS pid=7437 rounds=10 hot_xcodebuild=0 hot_simctl_install=0 python_used=0 npm_used=0 median_ms=1671 max_ms=1708`，`M02_PASS pid=14849 replayed=4 fallback=4 skipped_on_delete=1`，`M03_INSPECT_OK views=10 id=4 card_border=#2563ebff(2) frame=8,8,244x48 lines=2 font_size=20 text_w=94.89`，`M03_AUDIT_ISOLATION_OK sheet=1 modal=1 closed_restore=1`，`M03_ENV_OVERRIDE_OK dark=#111827ff font_size=20->30 text_w=94.89->141.52`，`M03_PASS pid=17676 views=10 font_size=20->30 hot_xcodebuild=0 hot_simctl_install=0 python_used=0 npm_used=0`，`REPO_BUILD_UNPOLLUTED_OK`，且 `--phase m03` 独立运行亦全绿 `pid=20755`；证据：`docs/ios-sim-hot-reload/evidence/cycle-4/verifier-clean-clone.txt`）。
  - 预期 2（`test-ios-ui.sh`、`check-ui-facade.py` 正负向全绿，`iphoneos` 零 Dev HUD/Replay/`dl*` 符号，零触碰 Phase 1 锁定路径与 `src/`，`.deps/*` 零污染）：**命中**（`test-ios-ui.sh` 双 SDK、`_moonbit_init=1`、42/42 XCTest 含新增 3 项 Dev HUD 单测、3 套黄金 `exact_match=1`、200 轮长稳 `weak_remaining=0 clean=1`；`iphoneos` 5 个核心 ObjC 源经 `-Wall -Wextra -Werror -Wswitch-enum` 编译均 `dl_syms=0 dev_syms=0`，`iphoneos BasisUI.app` `dev_syms=0 dlopen_close_error_syms=0` 且 `libbasis_ui.a` 0 `dl_*` 引用；`check-ui-facade.py` 正负向 17/17 变异全拒；`tools/basis_tool` `moon check --deny-warn` 与严格 C11 零警告；`test-external-app.sh` 与 `test-ui-native.sh --c11-only` 零回归；`df2e03b..3ff0a84` 零触碰 Phase 1 锁定路径与 `src/`；`.deps/*` 均 `dirty=0`；另经对抗性实测静态与动态 `.dylib` 下各 3 连 `hud_reload` 均零崩溃且 `clean_dispose=1 pool_clean=1 dlclose_ok=1`；证据：`docs/ios-sim-hot-reload/evidence/cycle-4/verifier-clean-clone.txt`）。
  - 预期 3（检查点提交、`M-03` 标 `待审`、「工作者提案」落盘）：**命中**（提交 `3ff0a84`、`M-03` 已标 `待审`、「工作者提案」齐全）。
- **进度量换量理由**：`M-03` 已全部完成（`m03_hud_checks_passed = 5/5`），按里程碑切换至 `M-04` 进度量 `m04_gate_checks_passed(up)`，当前尚未接入 `test-native-hosts.sh` / 覆盖内置根 / 同步四份文档 / 运行全量 `ci.sh`，实测初值为 `0`。
- **本轮预期与预计投入**：见 `docs/ios-sim-hot-reload/ios-sim-hot-reload-acceptance.md`「下一步要达成的结果」（3 条针对 `M-04-S1` 的可二元判定预期；预计工作者 12–18 min + 验收者 8–12 min）。
- **偏离说明**：无。
- **证据位置**：
  - `docs/ios-sim-hot-reload/evidence/cycle-4/verifier-clean-clone.txt`
  - `docs/ios-sim-hot-reload/ios-sim-hot-reload-acceptance.md`
  - `docs/ios-sim-hot-reload/ios-sim-hot-reload.md`（状态头与里程碑/风险表）
- **本轮用量**：无（执行环境未报告 token/费用）。
- **活动墙钟**：~14 min（含提交 `3ff0a84` 独立干净克隆全量复验、符号隔离检查与动态 `.dylib` `hud_reload` 对抗性实测）。
- **下一步**：主 agent 派发 `M-04-S1` 工作者。

## c5 · 主 agent（派发 `M-04-S1` 工作者）
- **模型与强度**：Gemini Neon (High)
- **派发对象**：工作者（`M-04-S1`，模型 `Gemini Helium (High)`）
- **结论摘要**：第 4 圈验收结论 `接受`（`M-03` 标为 `已完成`，`milestones=3/5`，退休最后一项风险 `R-06`，`risks=6/6`，`cycle=4/9`），核对状态头与验收记录均已推进至 `M-04-S1`，派发新工作者执行 `M-04-S1`。
- **本轮用量**：无。
- **活动墙钟**：<1 min。
- **下一步**：等待 `M-04-S1` 工作者提交检查点与提案，随后派发第 5 圈验收者。

## c5 · 工作者（`M-04-S1`）
- **模型与强度**：Gemini Helium (High)
- **结论**：完成 `M-04-S1` 全部接线、默认内置根端到端校验、第 4 圈非阻塞观察 1 收口、四份文档同步与全量 `bash scripts/ci.sh` 零警告通过，检查点提交 `9e93809`，`M-04` 已标为 `待审`，提交第 5 圈验收。
- **关键结果**：
  - `scripts/test-ios-preview.sh` 补齐默认内置根端到端校验（`DEFAULT_MODE_OK pid=49696 views=15 hud_reload_preserve=1`）并覆盖 `M-01`/`M-02`/`M-03` + 10 项负向判别自检；
  - `platforms/ios_ui/BasisUIHost.m` 收口非阻塞观察 1（`oldHost.devReplayRecorder = nil`、`remountSameBackendKeepingReplay:`、`devHUDDidRequestReload:` 避免重复 `dlopen` 与二次切换）；`iphoneos BasisUI.app` `iphoneos_dev_syms=0 iphoneos_dl_syms=0 iphoneos_moonbit_init=1`；
  - `scripts/test-native-hosts.sh` 在 macOS 下接入 `scripts/test-ios-preview.sh`；
  - 四份文档（`docs/ui-v2/run.md`、`docs/mobile-architecture-overview.md`、`docs/agent-project-profile.md`、`README.mbt.md`）同步完成，`NO_PRIVATE_PATHS=1`；
  - 全量 `bash scripts/ci.sh`（耗时 `20m59s`）零警告全绿（`ci_all_gates_passed=1`、`host_failures_rejected=311`、17/17 门面变异全拒、三后端及 3 个 README doctest 全绿、42/42 XCTest、3 套黄金 `exact_match=1`、200 轮长稳 `weak_remaining=0 clean=1`、`M01_PASS median_ms=1657 max_ms=1675`、`M02_PASS replayed=4 fallback=4 skipped_on_delete=1`、`M03_PASS views=10 font_size=20->30`、`REPO_BUILD_UNPOLLUTED_OK`）；
  - `git diff --name-only df2e03b` 零触碰 Phase 1 锁定路径与 `src/`，四只读上游 `.deps/*` 均 `dirty=0`；清理了 `ci.sh` 期间产生的 0 字节未跟踪文件 `-c`（已记入「工作者提案」供留意）。
- **偏离说明**：无。
- **证据位置**：
  - `docs/ios-sim-hot-reload/evidence/cycle-5/ci.txt`
  - `docs/ios-sim-hot-reload/evidence/cycle-5/summary.txt`
  - `docs/ios-sim-hot-reload/evidence/cycle-5/checks.txt`
  - `docs/ios-sim-hot-reload/ios-sim-hot-reload-acceptance.md`（「工作者提案」）
- **本轮用量**：无（执行环境未报告 token/费用）。
- **活动墙钟**：~24 min（含全量 `bash scripts/ci.sh` `20m59s`）。
- **下一步**：验收者独立复验检查点 `9e93809`（`M-04`）。

## c5 · 主 agent（派发第 5 圈验收者）
- **模型与强度**：Gemini Neon (High)
- **派发对象**：验收者（第 5 圈，模型 `Gemini Neon (High)`）
- **结论摘要**：核对 `M-04-S1` 工作者已留下检查点提交 `9e93809`、`M-04` 已标 `待审` 且落盘「工作者提案」，派发第 5 圈验收者在干净克隆上执行 `M-04` 完整里程碑验收。
- **本轮用量**：无。
- **活动墙钟**：<1 min。
- **下一步**：等待第 5 圈验收者结论。

## c5 · 验收者（第 5 圈：`M-04-S1` / `M-04` 里程碑验收）
- **模型与强度**：Gemini Neon (High)
- **结论**：**不接受**（发现阻塞实现缺陷 `D-C5-01` 与 A 类验证体系缺口：`M-04` 恢复为 `开放`，进度量 `m04_gate_checks_passed: 0 -> 3`，`cycle: 4/9 -> 5/9`，`next-step` 保持指向 `M-04-S1` 续用修复）。
- **上一轮预期核对**（`ios-sim-hot-reload-acceptance.md`「下一步要达成的结果」）：
  - 预期 1（`bash scripts/ci.sh` 全量门禁零警告通过）：**命中但暴露阻塞缺陷 `D-C5-01`**——干净克隆 `9e93809` 上 `BASIS_IOS=required bash scripts/ci.sh` 退出码 `0`（`1272s`），全量 7/7 阶段通过，但 `test-ios-preview.sh` 默认内置根模式触发 `preview-ios-ui.sh` 缺陷，在仓库根目录制造未跟踪 0 字节文件 `-c`（`git status --porcelain` 输出 `?? -c`，`FOUND_STRAY_DASH_C=1`），且 `test-ios-preview.sh` 误报 `REPO_BUILD_UNPOLLUTED_OK`（证据：`docs/ios-sim-hot-reload/evidence/cycle-5/verifier-clean-clone.txt`）。
  - 预期 2（四份文档同步且 `grep '/Users/'` 为 0；`git diff` 零触碰 Phase 1 锁定路径与 `src/`；`.deps/*` 零污染）：**命中**（`priv_hits_count=0`、`locked_hits_count=0`、四只读上游均 `dirty=0`、`iphoneos` 5 个核心 ObjC 源严格编译均 `dl_syms=0 dev_syms=0`、`tools/basis_tool` `moon check --deny-warn` 与 C11 严格零警告通过）。
  - 预期 3（检查点提交、`M-04` 标 `待审`、「工作者提案」落盘）：**命中**（提交 `9e93809`、`M-04` 标 `待审`、「工作者提案」齐全，但工作者将根目录出现的 `-c` 手工删除当作非阻塞现象未修复）。
- **缺陷检索行**：
  - `缺陷 | Task 价值判断(残余容忍=0)与编号要求 7(零污染统一门禁) | 上游契约不符·scripts | moon 以分离短标志 ar -r -c -s <out.a> 调用 MOON_AR，preview-ios-ui.sh 硬编码 : > "$2" 在 $BASIS_ROOT 制造 -c 且 test-ios-preview.sh 仅检查 _build/native 未检查工作树 | D-C5-01 阻塞(不接受) | docs/ios-sim-hot-reload/evidence/cycle-5/verifier-clean-clone.txt`
- **本轮预期与预计投入**：见 `docs/ios-sim-hot-reload/ios-sim-hot-reload-acceptance.md`「下一步要达成的结果」（3 条针对 `M-04-S1` 修复 `D-C5-01` 与工作树零污染门禁的可二元判定预期；预计工作者续用 22–25 min + 验收者 22–25 min）。
- **偏离说明**：无。
- **证据位置**：
  - `docs/ios-sim-hot-reload/evidence/cycle-5/verifier-clean-clone.txt`
  - `docs/ios-sim-hot-reload/ios-sim-hot-reload-acceptance.md`
  - `docs/ios-sim-hot-reload/ios-sim-hot-reload.md`（状态头与里程碑表）
- **本轮用量**：无（执行环境未报告 token/费用）。
- **活动墙钟**：~25 min（含提交 `9e93809` 干净克隆全量 `BASIS_IOS=required bash scripts/ci.sh` `21m12s`、`MOON_AR` 参数探针复现及 `iphoneos` 符号检查）。
- **下一步**：主 agent 续用 `M-04-S1` 工作者修复 `D-C5-01` 并补齐工作树零污染门禁后重新交验。

## c6 · 主 agent（续用 `M-04-S1` 工作者，第 1 次续用）
- **模型与强度**：Gemini Neon (High)
- **派发对象**：续用同一 `M-04-S1` 工作者（`dcd89a63-ed55-4ed1-aa3d-d21b1ba7cbd7`，模型 `Gemini Helium (High)`）
- **结论摘要**：第 5 圈验收结论 `不接受`（阻塞实现缺陷 `D-C5-01`：`scripts/preview-ios-ui.sh` `MOON_AR` 垫片误写 `-c` 至工作树根及 `scripts/test-ios-preview.sh` 漏检工作树污染与仓内 `$TMPDIR`），`M-04` 恢复为 `开放`，`cycle=5/9`。按「派发一步」规则续用同一工作者并转述验收记录「未闭合缺陷」与「下一步要达成的结果」。
- **本轮用量**：无。
- **活动墙钟**：<1 min。
- **下一步**：等待续用后的 `M-04-S1` 工作者提交新检查点与提案，随后派发第 6 圈验收者。

## c6 · 工作者（`M-04-S1` 续用修复 `D-C5-01`）
- **模型与强度**：Gemini Helium (High)
- **结论**：闭合阻塞缺陷 `D-C5-01` 与 A 类验证体系缺口，完成先红后绿回归与全量 `BASIS_IOS=required bash scripts/ci.sh`（7/7 零警告、工作树零污染），检查点提交 `796d4e4`，`M-04` 已重新标为 `待审`，提交第 6 圈验收。
- **关键结果**：
  - 修复 `scripts/preview-ios-ui.sh` `MOON_AR` 垫片（兼容分离短标志 `-r -c -s <archive.a>`、合并 `-rcs`、传统 POSIX 键 `rcs`、`--`、无 `.a` 后缀及纯标志无写入，严禁写入任何 `-*` 文件）；先红（`9e93809` 真实 `moon build` 传入 `[$1]=-r [$2]=-c [$3]=-s [$4]=.../ui_native.a`，制造 `?? -c`、`out_exists=0`，被 `verify_worktree_clean` 捕获）后绿（7/7 用例全绿，含真实 `moon build` 生成 `ui_native.a` 且 `stray_dash_c=0`）；
  - 加固 `scripts/test-ios-preview.sh`（`verify_worktree_clean` 断言 `git status --porcelain -uall` 零变化且无 `-c`、`verify_no_stray_and_archive` 核验三模式 `*.a` 生成与无 `-c`、`NEGATIVE_SELF_CHECK_OK rejected=12`、`$TMPDIR` 落仓内时自动回退 `/tmp` 且 `EXTERNAL_TMP_ROOT_OK`）；
  - 全量 `BASIS_IOS=required bash scripts/ci.sh`（`20m55s`）退出码 `0`：`CI_GIT_STATUS_UNCHANGED=1 FOUND_STRAY_DASH_C=0`、`WORKTREE_UNPOLLUTED_OK`、`REPO_BUILD_UNPOLLUTED_OK`、`DEFAULT_MODE_OK pid=15727 views=15 hud_reload_preserve=1`、`M01_PASS median_ms=1679 max_ms=1727`、`M02_PASS replayed=4 fallback=4 skipped_on_delete=1`、`M03_PASS views=10 font_size=20->30`、`tests=42 golden_reconciled=3`、`mutations_rejected=17`、`host_failures_rejected=311`；
  - `git diff --name-only df2e03b` 零触碰 Phase 1 锁定路径与 `src/`，`NO_PRIVATE_PATHS=1`，四只读上游 `.deps/*` 均 `dirty=0`。
- **偏离说明**：无。
- **证据位置**：
  - `docs/ios-sim-hot-reload/evidence/cycle-6/red-before-fix.txt`
  - `docs/ios-sim-hot-reload/evidence/cycle-6/green-after-fix.txt`
  - `docs/ios-sim-hot-reload/evidence/cycle-6/ci.txt`
  - `docs/ios-sim-hot-reload/evidence/cycle-6/status-check.txt`
  - `docs/ios-sim-hot-reload/evidence/cycle-6/summary.txt`
  - `docs/ios-sim-hot-reload/ios-sim-hot-reload-acceptance.md`（「工作者提案」）
- **本轮用量**：无（执行环境未报告 token/费用）。
- **活动墙钟**：~24 min（含全量 `BASIS_IOS=required bash scripts/ci.sh` `20m55s`）。
- **下一步**：验收者独立复验检查点 `796d4e4`（`M-04` 与 `D-C5-01` 闭合）。

## c6 · 主 agent（派发第 6 圈验收者）
- **模型与强度**：Gemini Neon (High)
- **派发对象**：验收者（第 6 圈，模型 `Gemini Neon (High)`）
- **结论摘要**：核对续用的 `M-04-S1` 工作者已留下检查点提交 `796d4e4`（闭合 `D-C5-01` 并留存先红后绿证据与全量 `ci.sh` 实测）、`M-04` 已重新标 `待审` 且落盘「工作者提案」，派发第 6 圈验收者在干净克隆上执行 `M-04` 完整里程碑验收。
- **本轮用量**：无。
- **活动墙钟**：<1 min。
- **下一步**：等待第 6 圈验收者结论。

## c6 · 验收者（第 6 圈：`M-04-S1` 续用修复 / `M-04` 里程碑验收）
- **模型与强度**：Gemini Neon (High)
- **结论**：**接受**（闭合阻塞缺陷 `D-C5-01` 与对应 A 类验证体系缺口；`M-04` 标为 `已完成`，进度量 `m04_gate_checks_passed: 0, 3 -> 4` 后切换至 `m05_ci_platforms_green(up): 0`，`milestones: 4/5`，`risks: 6/6`，`cycle: 5/9 -> 6/9`，`current-milestone: M-05`，`next-step` 推进至 `M-05-S1`）。
- **上一轮预期核对**（`ios-sim-hot-reload-acceptance.md`「下一步要达成的结果」）：
  - 预期 1（新检查点干净克隆上 `BASIS_IOS=required bash scripts/ci.sh` 全量 7/7 零警告通过、运行后 `git status --porcelain` 为空、`FOUND_STRAY_DASH_C=0`、`test-ios-preview.sh` 显式断言工作树零污染且 `tmp_root` 位于仓库外）：**命中**（提交 `796d4e4` 干净克隆 `/tmp/basis-verify-c6.MNfUit` 实测 `BASIS_IOS=required bash scripts/ci.sh` 耗时 `1287s` 退出码 `0`，`GIT_STATUS_BEFORE=<clean>`、`GIT_STATUS_AFTER=<clean>`、`FOUND_STRAY_DASH_C=0`、`CI_WORKTREE_CLEAN_OK=1`、`EXTERNAL_TMP_ROOT_OK`、`WORKTREE_UNPOLLUTED_OK`、`REPO_BUILD_UNPOLLUTED_OK`、`NEGATIVE_SELF_CHECK_OK rejected=12`、`DEFAULT_MODE_OK pid=49860 views=15 hud_reload_preserve=1`、`M01_PASS pid=42832 rounds=10 hot_xcodebuild=0 hot_simctl_install=0 python_used=0 npm_used=0 median_ms=1669 max_ms=1706`、`M02_PASS pid=50964 replayed=4 fallback=4 skipped_on_delete=1`、`M03_PASS pid=53524 views=10 font_size=20->30`、`tests=42 golden_reconciled=3`、`mutations_rejected=17`、`host_failures_rejected=311`、3×3 后端 9 次 README doctest 全绿；证据：`docs/ios-sim-hot-reload/evidence/cycle-6/verifier-clean-clone.txt`）。
  - 预期 2（对 `preview-ios-ui.sh` 的 `MOON_AR` 垫片用分离标志与合并标志独立测试，均精确创建目标归档且零杂散 `-*` 文件）：**命中**（从 `796d4e4` 提取的新垫片 8 组变体测试 `AR_SEP_OK`、`AR_COMB_OK`、`AR_DASHCOMB_OK`、`AR_DD_OK`、`AR_NOEXT_SLASH_OK`、`AR_NOEXT_UNDER_OK`、`AR_FLAGS_ONLY_OK`、`AR_DASH_AFTER_DD_OK` 及真实 `moon build --target native --release --deny-warn --target-dir <tmp> ./src/ui_native` 生成 `ui_native.a` 且零 `-c` 全部通过，并独立复现旧版 `9e93809` 垫片 `OLD_SHIM_CREATED_DASH_C=1 OLD_SHIM_CREATED_ARCHIVE=0`；证据：`docs/ios-sim-hot-reload/evidence/cycle-6/verifier-clean-clone.txt`）。
  - 预期 3（检查点提交、先红后绿证据、`M-04` 标 `待审`、「工作者提案」更新、`git diff` 零触碰 Phase 1 锁定路径与 `src/`、`.deps/*` 均 `dirty=0`）：**命中**（提交 `796d4e4`、`red-before-fix.txt`/`green-after-fix.txt`/`ci.txt`/`summary.txt` 齐全、`M-04` 已标 `待审`、「工作者提案」完整、`locked_hits_count=0`、`priv_hits_count=0`、`BASIS_TOOL_OK`、四只读上游 `.deps/*` 均 `dirty=0`）。
- **缺陷检索行**：
  - `缺陷 | Task 价值判断(残余容忍=0)与编号要求 7(零污染统一门禁) | 上游契约不符·scripts | moon 以分离短标志 ar -r -c -s <out.a> 调用 MOON_AR，preview-ios-ui.sh 硬编码 : > "$2" 在 $BASIS_ROOT 制造 -c 且 test-ios-preview.sh 漏检工作树与仓内 TMPDIR | D-C5-01 已关闭(接受) | 修复提交 796d4e4，复验 docs/ios-sim-hot-reload/evidence/cycle-6/verifier-clean-clone.txt`
- **进度量换量理由**：`M-04` 全部 4 项门禁均已通过（`m04_gate_checks_passed = 4/4`）并标为 `已完成`，按里程碑切换至 `M-05` 进度量 `m05_ci_platforms_green(up)`（`0→4`），当前 PR 尚未创建及合入，实测初值为 `0`。
- **本轮预期与预计投入**：见 `docs/ios-sim-hot-reload/ios-sim-hot-reload-acceptance.md`「下一步要达成的结果」（3 条针对 `M-05-S1` PR/三平台 CI/合入 `main` 的可二元判定预期；预计工作者 25–45 min + 验收者 22–25 min）。
- **偏离说明**：无。
- **证据位置**：
  - `docs/ios-sim-hot-reload/evidence/cycle-6/verifier-clean-clone.txt`
  - `docs/ios-sim-hot-reload/ios-sim-hot-reload-acceptance.md`
  - `docs/ios-sim-hot-reload/ios-sim-hot-reload.md`（状态头与里程碑表）
- **本轮用量**：无（执行环境未报告 token/费用）。
- **活动墙钟**：~23 min（含提交 `796d4e4` 干净克隆全量 `BASIS_IOS=required bash scripts/ci.sh` `21m27s`、8 组 `MOON_AR` 变体对抗测试与工作树/红线核验）。
- **下一步**：主 agent 派发 `M-05-S1` 新工作者（创建 PR、等待三平台 CI 全绿并合入 `main`）。

## c7 · 主 agent（派发 `M-05-S1` 工作者）
- **模型与强度**：Gemini Neon (High)
- **派发对象**：工作者（`M-05-S1`，模型 `Gemini Helium (High)`）
- **结论摘要**：第 6 圈验收结论 `接受`（`D-C5-01` 闭合，`M-04` 标为 `已完成`，`milestones=4/5`，`risks=6/6`，`cycle=6/9`），核对状态头与验收记录均已推进至 `M-05-S1`，派发新工作者执行 `M-05-S1`（同步 `origin/main`、推送分支、创建 PR、监控三平台 GitHub Actions 全绿并合入 `main`）。
- **本轮用量**：无。
- **活动墙钟**：<1 min。
- **下一步**：等待 `M-05-S1` 工作者完成三平台 CI 绿灯合并与提案，随后派发第 7 圈最终验收者。

## c7 · 工作者（`M-05-S1`）
- **模型与强度**：Gemini Helium (High)
- **结论**：完成 `M-05-S1`——`ios-sim-hot-reload`（`796d4e4`）推送并创建 PR [#17](https://github.com/fluxionlab/basis/pull/17)，GitHub Actions 三平台（run `50998266055`：`ubuntu-latest` `18m56s`、`ubuntu-24.04` Android API 35 `24m53s`、`macos-latest` `1h13m14s`）零失败零跳过全绿后以 `--merge` 合入 `main`（合并提交 `bb2c229efc8ffff47ea854516905efb4ee42c025`，保留 `origin/ios-sim-hot-reload`），红线与 `.deps/*` 核验零异常，已将 `M-05` 标为 `待审`，提交第 7 圈最终验收。
- **上一轮预期核对**（`ios-sim-hot-reload-acceptance.md`「下一步要达成的结果」）：
  - 预期 1（PR `MERGED`、三平台 `gh pr checks` 全绿且 `origin/ios-sim-hot-reload` 未删）：自查通过（PR #17 `MERGED`，3/3 pass，分支指向 `796d4e436759d99c9ff2d0690ca9b28ecc0f7d73`）。
  - 预期 2（`origin/main` 干净克隆最终核验）：待第 7 圈验收者独立执行。
  - 预期 3（`M-05` 标 `待审`、留存证据于 `evidence/cycle-7/`、更新「工作者提案」）：已完成。
- **本轮预期与预计投入**：待第 7 圈验收者在 `origin/main`（`bb2c229`）干净克隆上完成最终核验（预计 `22–25 min`）。
- **偏离说明**：无（`main` 无新增上游提交，`git merge --no-edit origin/main` 为 `Already up to date.`；三平台 CI 一次性全绿无须修复提交；`docs/ios-sim-hot-reload/` 流程文件按规定未纳入产品 PR，保持未跟踪待终态同步）。
- **证据位置**：
  - `docs/ios-sim-hot-reload/evidence/cycle-7/pr-checks.json`
  - `docs/ios-sim-hot-reload/evidence/cycle-7/pr-checks.txt`
  - `docs/ios-sim-hot-reload/evidence/cycle-7/pr-view.json`
  - `docs/ios-sim-hot-reload/evidence/cycle-7/summary.txt`
  - `docs/ios-sim-hot-reload/ios-sim-hot-reload-acceptance.md`（「工作者提案」）
- **本轮用量**：无（执行环境未报告 token/费用）。
- **活动墙钟**：~75 min（主要为等待 `macos-latest` CI `1h13m14s`）。
- **下一步**：返回「工作者提案」位置交主 agent 派发第 7 圈最终验收者（`origin/main` `bb2c229` 干净克隆核验）。

## c7 · 主 agent（派发第 7 圈最终验收者）
- **模型与强度**：Gemini Neon (High)
- **派发对象**：验收者（第 7 圈，模型 `Gemini Neon (High)`）
- **结论摘要**：核对 `M-05-S1` 工作者已完成 PR #17 三平台 GitHub Actions CI 全绿（`ubuntu-latest` 18m56s、`ubuntu-24.04` 24m53s、`macos-latest` 1h13m14s）并合入 `origin/main`（`bb2c229`、保留 `ios-sim-hot-reload` 分支），`M-05` 已标 `待审` 且落盘「工作者提案」，派发第 7 圈最终验收者在最新 `origin/main` 干净克隆上执行最终全量核验。
- **本轮用量**：无。
- **活动墙钟**：<1 min。
- **下一步**：等待第 7 圈最终验收者结论。

## c7 · 验收者（第 7 圈：`M-05-S1` / 最终里程碑验收与终态核验）
- **模型与强度**：Gemini Neon (High)
- **结论**：**已完成**（`M-05` 标为 `已完成`，进度量 `m05_ci_platforms_green: 0 -> 4`，`milestones: 5/5`，`risks: 6/6`，`cycle: 6/9 -> 7/9`，`status: 已完成`）。
- **上一轮预期核对**（`ios-sim-hot-reload-acceptance.md`「下一步要达成的结果」）：
  - 预期 1（`gh pr view ios-sim-hot-reload` 报告 `state == "MERGED"`，对应 PR `gh pr checks` 显示 `ubuntu-latest`、`macos-latest`、`ubuntu-24.04` 三平台全绿且 `origin/ios-sim-hot-reload` 未被删除）：**命中**（独立核验 PR #17 `state="MERGED"`、`mergeCommit=bb2c229efc8ffff47ea854516905efb4ee42c025`、双亲为 `e4dcc5b` 与 `796d4e4`；run `50998266055` 三平台 3/3 pass 且远端 `macos-latest` 日志实证 `test-ios-ui.sh`/`test-ios-preview.sh`/`All basis CI gates passed` 全部通过；`git ls-remote --heads origin ios-sim-hot-reload` 确认工作分支保留指向 `796d4e4`）。
  - 预期 2（验收者在最新 `origin/main` 干净克隆上完成最终全量核验，含锁定路径与 `src/` 零触碰、四份文档零 `/Users/`、`check-ui-facade.py` 正负向、`test-ios-preview.sh` 与 `BASIS_IOS=required bash scripts/ci.sh` 全量 7/7 零警告且工作树零污染、`.deps/*` 零污染）：**命中**（在 `origin/main` `bb2c229` 干净克隆 `/tmp/basis-verify-c7.iHlDtc` 实测 `locked_hits_count=0`、`process_doc_hits=0`、`priv_hits_count=0`、`BASIS_TOOL_OK=1`、`IPHONEOS_ISOLATION_OK=1`（5 源全 `dl_syms=0 dev_syms=0`）、`BASIS_IOS=required bash scripts/ci.sh` 耗时 `1269s` 退出码 `0`、`GIT_STATUS_BEFORE=<clean>`、`GIT_STATUS_AFTER=<clean>`、`FOUND_STRAY_DASH_C=0`、`CI_WORKTREE_CLEAN_OK=1`、`mutations_rejected=17`、`tests=42 golden_reconciled=3 moonbit_init=1 sdks=2`、`NEGATIVE_SELF_CHECK_OK rejected=12`、`EXTERNAL_TMP_ROOT_OK`、`CUSTOM_MODE_OK caller_untouched=1`、`DEFAULT_MODE_OK pid=96052 views=15 hud_reload_preserve=1`、`M01_PASS pid=88987 rounds=10 hot_xcodebuild=0 hot_simctl_install=0 python_used=0 npm_used=0 median_ms=1644 max_ms=1658`、`M02_PASS pid=97154 replayed=4 fallback=4 skipped_on_delete=1`、`M03_PASS pid=99792 views=10 font_size=20->30`、`REPO_BUILD_UNPOLLUTED_OK`、`WORKTREE_UNPOLLUTED_OK`、`host_failures_rejected=311`、四上游 `.deps/*` 均 `dirty=0`、`FINAL_CLEAN_CLONE_VERIFICATION_OK=1`；证据：`docs/ios-sim-hot-reload/evidence/cycle-7/verifier-clean-clone.txt`）。
  - 预期 3（工作者将 `M-05` 标为 `待审`，留存证据于 `docs/ios-sim-hot-reload/evidence/cycle-7/`，并更新「工作者提案」）：**命中**（`M-05` 已标 `待审`，`pr-checks.{json,txt}`/`pr-view.json`/`summary.txt` 与「工作者提案」齐全）。
- **本轮预期与预计投入**：任务已达终态 `已完成`，无下一圈；预计主 agent 收尾总结与终态文档同步 `< 5 min`。
- **偏离说明**：无。
- **证据位置**：
  - `docs/ios-sim-hot-reload/evidence/cycle-7/verifier-clean-clone.txt`
  - `docs/ios-sim-hot-reload/ios-sim-hot-reload-acceptance.md`
  - `docs/ios-sim-hot-reload/ios-sim-hot-reload.md`（状态头、目标与完成定义、里程碑表）
- **本轮用量**：无（执行环境未报告 token/费用）。
- **活动墙钟**：~23 min（含 PR/CI 独立查验与 `origin/main` `bb2c229` 干净克隆全量 `BASIS_IOS=required bash scripts/ci.sh` `21m09s`）。
- **下一步**：交回主 agent 补充运行记录总结、按任务特定说明提交并同步 `docs/ios-sim-hot-reload/` 终态记录至 `origin/main` 并在主仓执行 `git pull --ff-only origin main`，向用户报告完成。

## 终态总结（主 agent）
- **终止状态与原因**：`已完成`。全部 5 个里程碑（`M-01`–`M-05`）状态为 `已完成`，全部 6 项风险（`R-01`–`R-06`）已退休，三大核心目标契约（`C-01`–`C-03`）与 7 项编号要求全部达成；PR [#17](https://github.com/fluxionlab/basis/pull/17) 一次性通过 GitHub Actions 三平台（`ubuntu-latest`、`macos-latest`、`ubuntu-24.04` Android API 35）全绿并合入 `origin/main`（`bb2c229`），第 7 圈独立验收者在 `origin/main` 干净克隆上全量复验通过，零残留缺陷。
- **立项轮数、圈数与里程碑最终状态**：
  - 立项轮数：`0/3`（首次立项 `d0` 一次通过）。
  - 总圈数：`7/9`（低于预计 `C = 9`）。
  - 各里程碑最终状态：`M-01` 已完成（c1–c2，2 圈）、`M-02` 已完成（c3，1 圈）、`M-03` 已完成（c4，1 圈）、`M-04` 已完成（c5–c6，2 圈）、`M-05` 已完成（c7，1 圈）。
- **预期核对命中情况**：总计 22/22 条预期命中（d0 1/1、c1 3/3、c2 3/3、c3 3/3、c4 3/3、c5 3/3 命中但预期 1 暴露阻塞实现缺陷 `D-C5-01` 判不接受、c6 3/3、c7 3/3）。
- **账本统计**：阻塞问题 `0`、注意事项 `4`（`N-01`–`N-04`，均在实现中落实）、驳回 `0`、转换为风险 `0`、范围外 `0`。
- **再入次数与原因**：`0`（无运行期复评或再设计）。
- **实现缺陷、验证缺口、逃逸分布与结构性修改**：
  - 实现缺陷 `1`（`D-C5-01`），验证缺口 `1`（A 类，伴随 `D-C5-01`）；逃逸类别分布：A 类 `1`、B 类 `0`、C 类 `0`。
  - 「机制·模块」分布：`上游契约不符 · scripts`（`D-C5-01`，已于提交 `796d4e4` 闭合）。
  - 结构性修改：① 重写 `scripts/preview-ios-ui.sh` `MOON_AR` 垫片参数解析，兼容分离短标志（`-r -c -s <out.a>`）、合并 POSIX 键（`rcs`/`-rcs`）与 `--` 并严禁写入 `-*` 标志名；② 在 `scripts/test-ios-preview.sh` 补齐 `verify_worktree_clean`（前后 `git status --porcelain -uall` 零变化与零 `-c` 断言）、三模式 `verify_no_stray_and_archive`、2 项工作树污染负向自检（总计 12 项）及仓内 `$TMPDIR` 自动回退 `/tmp`。
- **进度量完整序列**：`m05_ci_platforms_green(up): 0, 1, 6 || 0, 5 || 0, 5 || 0, 3, 4 || 0, 4`（对应 `m01_checks_passed` 0→1→6、`m02_replay_scenarios_passed` 0→5、`m03_hud_checks_passed` 0→5、`m04_gate_checks_passed` 0→3→4、`m05_ci_platforms_green` 0→4）。
- **主干既有缺陷及登记**：`0`。
- **对编号要求的取舍**：`0`（全部核心目标与编号要求 1–7 均按原口径 100% 达成，无放宽或取舍）。
- **各角色用量合计与实测单位成本**：
  - Token / 费用用量：执行环境未报告，记「无」；付费验证已用 `$0`（硬预算 `$0`）。
  - 主 agent（`Gemini Neon (High)`）：立项 ~8 min + 编排收尾 ~4 min，合计 ~12 min。
  - 独立评审（`Gemini Neon (High)`）：1 次（d0），合计 ~4 min；复评次数与圈数之比：`0/7 = 0.00`。
  - 工作者（`Gemini Helium (High)`）：7 步墙钟分别为 `6 / 10 / 9 / 14 / 24 / 24 / 75 min`，合计 ~162 min；本地开发步（c1–c6）中位 `12 min/步`（不含全量 `ci.sh` 的 c1–c4 中位 `9.5 min/步`）。
  - 验收者（`Gemini Neon (High)`）：7 圈墙钟分别为 `4 / 6 / 5 / 14 / 25 / 23 / 23 min`，合计 ~100 min；局部里程碑验收圈（c1–c4）中位 `5.5 min/圈`，全量 `ci.sh` 验收圈（c5–c7）中位 `23 min/圈`。
- **人工介入次数**：`0`（期间仅回答 3 次用户进度/耗时咨询，零方案、代码或流程人工介入）。
- **对协议的改进建议（2 项）**：
  1. 立项期最小实验已暴露的工具链调用契约细节（如 `moon` 以分离短标志 `-r -c -s` 调用 `MOON_AR`），应直接写入对应设计决定 `D-n` 的明文约束，避免后续工作者重新踩坑（证据：`evidence/d0/exp1_dylib_build_and_sim_dlopen.txt` 与 `evidence/cycle-5/verifier-clean-clone.txt`）。
  2. 涉及生成或预览脚手架的门禁脚本应默认内建「运行前后 `git status --porcelain` 一致」断言，防止工作树杂散文件逃逸（证据：`D-C5-01` 在 `evidence/cycle-5/verifier-clean-clone.txt` 暴露并在 `796d4e4` 通过 `verify_worktree_clean` 结构性根除）。
