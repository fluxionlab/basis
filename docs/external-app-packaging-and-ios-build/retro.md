# 运行记录：external-app-packaging-and-ios-build

> 本任务属于队列 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v3/basis-v3.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/external-app-packaging-and-ios-build/` 的终态记录提交落盘（执行 `git add -A docs/external-app-packaging-and-ios-build && (git diff --cached --quiet || git commit -m "docs(external-app-packaging-and-ios-build): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git pull --rebase origin main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin external-app-packaging-and-ios-build` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/basis/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/basis/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/basis/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/basis/main/docs/basis-v3/basis-v3.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。

- **生成印记**：`generated-by: orchestrated-task | template-sha256: e585c1c01309 | generated-at: 2026-12-18`
- **执行环境说明**：Antigravity 原生子 agent（`invoke_subagent` `TypeName: "self"`, `Model: "inherit"`；同一步续用与双工问答使用 `send_message`；执行目录 `/Users/draco/Work/fluxionlab/basis/external-app-packaging-and-ios-build`）。执行环境未上报 token/费用，用量字段记「无」。

## d0 · 主 agent · 任务生成、首次立项与派发独立评审

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已生成 `docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-task.md`（准入分类 A 类，残余容忍 0，付费硬预算 0 美元）并完成首次立项设计 `docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build.md`（七部分齐全，实测退休 `R-01`，初始化状态头 `status: 立项中`、`design-round: 0/3`、`cycle: 0/6`、`milestones: 0/4`、`risks: 1/6`、`progress: remaining-gates(down): 14`、`next-step: 待评审`）；立即派发独立评审（进入方式：首次立项的评审）。
- **上一轮预期核对**：无（首轮）。
- **本轮预期与预计投入**：
  1. 独立评审核验 `D-01..D-05`、`R-01..R-06`、`K-1..K-3` 与 `M-01..M-04` 四个通过条件，若通过则推进 `status: 实现中`、`next-step: M-01-S1` 并写入验收记录首圈预期。
  - 预计投入：独立评审约 `5 min`。
- **偏离说明**：无。
- **证据位置**：
  - `docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-task.md`
  - `docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build.md`
  - `docs/external-app-packaging-and-ios-build/evidence/d0/exp-e01-external-mod.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/d0/exp-e01c-readonly-wrapper.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/d0/exp-e02-ios-standalone.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/d0/exp-e03-baseline-slice.txt`
- **本轮用量**：无。
- **活动墙钟**：约 `8 min`（调研 + 3 组最小验证实验 + 生成任务文件与设计文档）。
- **下一步**：等待独立评审（首次立项的评审）返回结论。

## d0 · 独立评审 · 首次立项的评审

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`需要修订`（发现 2 项阻塞问题 `B-01`、`B-02` 与 2 项注意事项 `N-01`、`N-02`；`design-round` 已推进至 `1/3`，保持 `status: 立项中`）。
- **上一轮预期核对**：
  1. 独立评审核验 `D-01..D-05`、`R-01..R-06`、`K-1..K-3`、`M-01..M-04` 四个通过条件并在通过时推进 `status: 实现中`：**未命中**（因源码核查检出 `B-01` 与 `B-02` 两项阻塞问题，未通过，进入 `d1` 修订；证据见 `external-app-packaging-and-ios-build-review.md`）。
- **本轮预期与预计投入**：
  1. 主 agent 在 `d1` 存快照 `design-d1`，修正 `B-01`（解决 `ci.sh`/`test-native-hosts.sh`/`test-ui-native.sh` 覆写 `TMPDIR` 导致 `D-05` 外部工程落入仓内的冲突并增加仓外路径断言）与 `B-02`（在 `K-1` 及对应里程碑补齐 `scripts/test-ios-ui.sh --custom-root` 验证命令），并重提评审。
  - 预计投入：主 agent `d1` 修订约 `3–5 min`，下一次独立评审约 `3 min`。
- **偏离说明**：无。
- **证据位置**：
  - `docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-review.md`（`B-01`、`B-02`、`N-01`、`N-02` 与 d0 结论）
  - 源码核查：`scripts/ci.sh:15`、`scripts/test-native-hosts.sh:7`、`scripts/test-ui-native.sh:17,110-112`、`scripts/test-ios-ui.sh:142-267`、`platforms/ios_ui/BasisUIHost.m`、`platforms/android_ui/app/src/main/java/lab/fluxion/basis/ui/BasisUIActivity.java`、`scripts/check-ui-jni.py`
  - 独立实验验证：`/tmp` 下用 `moonc v1.0.0-rc2` 验证薄转发 `basis_ui_enqueue_event` 有无 `#borrow(event)` 的生成 C 代码一致（确认 `N-01` 非阻塞）
- **本轮用量**：无。
- **活动墙钟**：约 `4 min`。
- **下一步**：交回主 agent 进入 `d1` 再设计，关闭 `B-01`、`B-02` 后重提首次立项评审。

## d1 · 主 agent · 修订设计关闭 B-01 / B-02 并派发二次独立评审

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已存快照 `design-d1`，逐项修复并关闭账本阻塞项 `B-01`（在 `D-05`、`M-03` 明确 `ci.sh`/`test-native-hosts.sh`/`test-ui-native.sh` 覆写 `TMPDIR` 前保留仓外 `BASIS_EXTERNAL_TMPDIR`，`test-external-app.sh` 用 `Path.resolve()` + `relative_to()` 强制解析仓外目录并防重叠拒止，实测 `evidence/d1/exp-d1-b01-tmpdir.txt` 全通）与 `B-02`（在 `K-1`、`G-02`、`M-01` 补齐 macOS `scripts/test-ios-ui.sh --custom-root` 回归校验并跑通真实切片 `evidence/d1/exp-d1-b02-ios-custom-root.txt`，`26s`）；注意事项 `N-01`/`N-02` 保持账本 `note` 不写入设计。派发新起独立评审（进入方式：首次立项的评审）。
- **上一轮预期核对**：`d0` 预期「一次通过」未命中（独立评审发现 2 项真实阻塞 `B-01`/`B-02`，已在 `d1` 实测闭合）。
- **本轮预期与预计投入**：
  1. 独立评审复核 `diff design-d1` 与两项新实验后确认四个通过条件全部满足，推进 `status: 实现中`、`next-step: M-01-S1`。
  - 预计投入：独立评审约 `3–5 min`。
- **偏离说明**：无。
- **证据位置**：
  - `docs/external-app-packaging-and-ios-build/evidence/snapshots/design-d1/`
  - `docs/external-app-packaging-and-ios-build/evidence/d1/exp-d1-b01-tmpdir.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/d1/exp-d1-b02-ios-custom-root.txt`
  - `docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-review.md`
- **本轮用量**：无。
- **活动墙钟**：约 `2 min`。
- **下一步**：等待独立评审（`d1` 首次立项的评审）返回结论。


## d1 · 独立评审 · 首次立项的评审

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`需要修订`（`d0` 两项阻塞 `B-01`、`B-02` 的核心修复已核验成立，但 `d1` 修订在 `D-05` 第 1 条新引入越界修改 `scripts/ci.sh` 与 `scripts/test-native-hosts.sh`，登记为阻塞项 `B-03`；`design-round` 已推进至 `2/3`，保持 `status: 立项中`）。
- **上一轮预期核对**：
  1. 独立评审复核 `diff design-d1` 与两项新实验后确认四个通过条件全部满足，推进 `status: 实现中`、`next-step: M-01-S1`：**未命中**（`B-01` 仓外回退/硬断言与 `B-02` iOS `--custom-root` 回归切片均核验成立，但 `D-05` 第 1 条新增修改 `scripts/ci.sh` 与 `scripts/test-native-hosts.sh` 违反 Task 第 355 行及队列文档第 192 行明文改动边界，构成新阻塞 `B-03`；证据见 `external-app-packaging-and-ios-build-review.md`）。
- **本轮预期与预计投入**：
  1. 主 agent 存 `snapshot design-d2`，修订 `D-05` 第 1 条移除对 `scripts/ci.sh` 与 `scripts/test-native-hosts.sh` 的修改（仅保留边界内 `scripts/test-ui-native.sh` 保留 `BASIS_EXTERNAL_TMPDIR` + `scripts/test-external-app.sh` 仓外回退解析与硬断言）并关闭 `B-03`，随后独立评审一次性通过进入 `M-01-S1`。
  - 预计投入：主 agent `d2` 修订约 `1–2 min`，下一次独立评审约 `2 min`。
- **偏离说明**：无。
- **证据位置**：
  - `docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-review.md`（`B-03` 与 d1 结论）
  - `docs/external-app-packaging-and-ios-build/evidence/snapshots/design-d1/` 与 `diff design-d1`
  - `docs/external-app-packaging-and-ios-build/evidence/d1/exp-d1-b01-tmpdir.txt`、`exp-d1-b02-ios-custom-root.txt`
  - 源码与范围边界核查：`external-app-packaging-and-ios-build-task.md:355`、`docs/basis-v3/basis-v3.md:192`、`scripts/ci.sh`、`scripts/test-native-hosts.sh`、`scripts/test-ui-native.sh`、`scripts/test-host-failures.sh`、`scripts/check-ui-abi.py`、`scripts/check-ui-facade.py`、`scripts/check-ui-jni.py`、`platforms/ios_ui/{main.m,Info.plist,BasisUIHost.m}`、`platforms/android_ui/app/build.gradle`、`platforms/android_ui/app/src/main/java/lab/fluxion/basis/ui/BasisUIActivity.java`、`src/ui_native/entry.mbt`
- **本轮用量**：无。
- **活动墙钟**：约 `3 min`。
- **下一步**：交回主 agent 进入 `d2` 再设计，关闭 `B-03` 后重提首次立项评审。

## d2 · 主 agent · 修订 D-05 关闭 B-03 并派发第三次独立评审

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已存快照 `design-d2`，修订 `D-05` 移除对范围外 `scripts/ci.sh` 与 `scripts/test-native-hosts.sh` 的任何改动，仅在边界内 `scripts/test-ui-native.sh` 覆写 `TMPDIR` 前保留仓外 `BASIS_EXTERNAL_TMPDIR`，并在 `scripts/test-external-app.sh` 按序回退 `$TMPDIR -> $RUNNER_TEMP -> /tmp` 且以 `Path.resolve()` + `relative_to()` 硬断言仓外无重叠，在账本关闭 `B-03`。派发新起独立评审（进入方式：首次立项的评审）。
- **上一轮预期核对**：`d1` 预期「通过」未命中（独立评审捕获 `d1` 修订引入的范围越界项 `B-03`，其余 `B-01`/`B-02` 与条件 2/3/4 均已确认满足）。
- **本轮预期与预计投入**：
  1. 独立评审复核 `diff design-d2` 确认 `B-03` 闭合且全部四个通过条件成立，推进 `status: 实现中`、`next-step: M-01-S1` 并写入首圈验收预期。
  - 预计投入：独立评审约 `2–3 min`。
- **偏离说明**：无。
- **证据位置**：
  - `docs/external-app-packaging-and-ios-build/evidence/snapshots/design-d2/`
  - `docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-review.md`
- **本轮用量**：无。
- **活动墙钟**：`<1 min`。
- **下一步**：等待独立评审（`d2` 首次立项的评审）返回结论。


## d2 · 独立评审 · 首次立项的评审

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`通过`（`diff design-d2` 核验 `B-03` 有效闭合，账本零 `open` 阻塞项，四个评审通过条件全部满足；已更新状态头为 `status: 实现中`、`next-step: M-01-S1`，并在 `external-app-packaging-and-ios-build-acceptance.md` 写入 `M-01-S1` 完成条件、预期与预计投入）。
- **上一轮预期核对**：
  1. 独立评审复核 `diff design-d2` 确认 `B-03` 闭合且全部四个通过条件成立，推进 `status: 实现中`、`next-step: M-01-S1` 并写入首圈验收预期：**命中**（`D-05` 已明确严禁修改范围外的 `scripts/ci.sh` 与 `scripts/test-native-hosts.sh`，全设计拟改动文件清单全部在 Task 第 355 行范围边界内，账本 `ledger list open` 为空；证据见 `external-app-packaging-and-ios-build-review.md` 与 `diff design-d2`）。
- **本轮预期与预计投入**：
  1. `M-01-S1` 完成检查点提交并开启草稿 PR，闭合 `G-01..G-05`（`remaining-gates(down)` 实测从 `14` 降至 `9`），退休 `R-02`，`M-01` 标为 `待审`。
  2. 只读仓外多包 `moon.mod` 工程经 `scripts/build-ui-root.sh --external-mod` 通过 `scripts/check-ui-abi.py`（`moonbit_init=1 exports=10 callbacks=7 failed=0 unknown=0`）与 C11 `basis_ui_roundtrip --verify-default-root`（`clean=1`），且 `--custom` C11 与 macOS `scripts/test-ios-ui.sh --custom-root` 回归均通过。
  3. Xcode 编译标志、三端 `event_seq` 饱和保护、Android API 33 返回兼容与静态 `requestFrameForInstance(int)`（42 JNI 方法）全部落地，`bash scripts/test-ui-native.sh` 全绿，Phase 1 锁定文件与 `.deps/*` 零改动。
  - 预计投入：工作者主动墙钟约 `25–35 min`；验收者增量干净克隆验收约 `6–10 min`。
- **偏离说明**：无。
- **证据位置**：
  - `docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-review.md`（`d2 首次立项评审结论：通过`）
  - `docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build.md`（状态头 `status: 实现中`、`next-step: M-01-S1`）
  - `docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-acceptance.md`（`M-01-S1` 下一步要达成的结果与门禁）
  - `diff design-d2` 与 `evidence/d1/exp-d1-b01-tmpdir.txt`、`evidence/d1/exp-d1-b02-ios-custom-root.txt`
- **本轮用量**：无。
- **活动墙钟**：约 `2 min`。
- **下一步**：主 agent 派发工作者执行 `M-01-S1`。

## c1 · 主 agent · 派发工作者（M-01-S1）

- **模型与强度**：Gemini 4 Neon / High
- **派发对象**：工作者（步编号 `M-01-S1`）
- **结论**：已核对状态头（`status: 实现中`、`current-milestone: M-01`、`next-step: M-01-S1`）与验收记录「下一步要达成的结果」完全一致；派发工作者（Gemini 4 Neon / High）执行 `M-01-S1`。
- **上一轮预期核对**：`d2` 预期「独立评审确认 `B-03` 闭合且四个通过条件成立，推进 `status: 实现中`、`next-step: M-01-S1`」：**命中**（证据：`external-app-packaging-and-ios-build-review.md`、`external-app-packaging-and-ios-build-acceptance.md`）。
- **本轮预期与预计投入**：遵循验收记录预计投入（工作者主动墙钟约 `25–35 min`）。
- **偏离说明**：无。
- **证据位置**：`docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-acceptance.md`。
- **本轮用量**：无。
- **活动墙钟**：`<1 min`（派发）。
- **下一步**：等待 `M-01-S1` 工作者完成实现、提交检查点与填写「工作者提案」。

## c1 · 工作者 · M-01-S1（公开注册 API、仓外多包桥接构建与双端宿主底层加固）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已完成 `M-01-S1` 全部实现、本地全量验收命令与负向自查，提交检查点 `9fd316bcd9d2b3d917a452b95ff9b9ab799d21ea`，推送分支并创建草稿 PR `https://github.com/fluxionlab/basis/pull/9`，已将 `M-01` 标为 `待审` 并在验收记录末尾填写「工作者提案」。
- **上一轮预期核对**：本角色为工作者，提交自检结果交由验收者独立核对（本地全量命令 `update-mbti`、`check-ui-facade` + 17 项变异、`moon test ./src/ui_native`、`build-ui-root.sh --custom` + C11 + `test-ios-ui.sh --custom-root`、`build-ui-root.sh --external-mod` 只读双子包 + `check-ui-abi.py` + C11 + 3 项负向拒止、`test-ui-native.sh` 含 Release/ASan/3 黄金/200 轮长稳/42 JNI 方法/iOS 30 项 XCTest、`moon fmt --check ./src README.mbt.md` 及 `.deps/*` 0 污染均退出 0）。
- **本轮预期与预计投入**：
  1. 验收者在提交 `9fd316b` 的干净克隆上独立复验 `M-01` 全部验收命令与边界约束，闭合 `G-01..G-05`（`remaining-gates(down)` `14 -> 9`）、退休 `R-02`、将 `M-01` 标为 `已完成` 并推进 `next-step: M-02-S1`。
  - 预计投入：验收者增量干净克隆约 `6–10 min`。
- **偏离说明**：`event_seq` 饱和保护采用单一权威共享内联函数 `basis_ui_next_event_seq`（位于 `platforms/shared/basis_ui_wire.h`）替代在三个 C/Obj-C 文件中各复制一份静态函数，同一目的（消除三端全部 37 处有符号溢出）更彻底满足无多副本漂移原则。
- **证据位置**：
  - 代码检查点提交：`9fd316bcd9d2b3d917a452b95ff9b9ab799d21ea`
  - 草稿 PR：`https://github.com/fluxionlab/basis/pull/9`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-1/01-mbti-facade-ui-native.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-1/02-custom-c11.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-1/03-external-mod-c11.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-1/04-custom-ios.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-1/05-test-ui-native.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-1/06-self-check-and-boundary.txt`
  - `docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-acceptance.md`（工作者提案）
- **本轮用量**：无。
- **活动墙钟**：约 `11 min`。
- **下一步**：交回主 agent 派发 `c1` 验收者独立复验 `M-01`。

## c1 · 主 agent · 派发验收者（c1）

- **模型与强度**：Gemini 4 Neon / High
- **派发对象**：验收者（圈编号 `1`）
- **结论**：已核对 `M-01-S1` 工作者留下检查点提交 `9fd316b`（已推送至 `origin/external-app-packaging-and-ios-build` 并开启草稿 PR `#9`）、在 `external-app-packaging-and-ios-build-acceptance.md` 填写「工作者提案」并将 `M-01` 标为 `待审`；派发新起独立验收者（c1，Gemini 4 Neon / High）在 `9fd316b` 干净克隆上独立复验。
- **上一轮预期核对**：无（由 c1 验收者独立核对）。
- **本轮预期与预计投入**：遵循验收记录预计投入（验收者增量干净克隆验收约 `6–10 min`）。
- **偏离说明**：无。
- **证据位置**：`docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-acceptance.md`、`docs/external-app-packaging-and-ios-build/evidence/cycle-1/`。
- **本轮用量**：无。
- **活动墙钟**：`<1 min`（派发）。
- **下一步**：等待验收者（c1）完成独立复验并给出结论。

## c1 · 验收者 · M-01 独立干净克隆验收

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（在提交 `9fd316bcd9d2b3d917a452b95ff9b9ab799d21ea` 的干净克隆 `/tmp/basis-verify-c1` 上独立复验全部 `M-01` 门禁与对抗性测试通过，无阻塞缺陷；`M-01` 标为 `已完成`，`milestones: 0/4 -> 1/4`，`R-02` 退休 `risks: 1/6 -> 2/6`，`remaining-gates(down): 14 -> 9`，`cycle: 0/6 -> 1/6`，`current-milestone: M-02`，`next-step: M-02-S1`）。
- **上一轮预期核对**：
  1. `M-01-S1` 完成检查点提交并开启草稿 PR，闭合 `G-01..G-05`（`remaining-gates(down)` 实测降至 `9`），退休 `R-02`，`M-01` 标为 `待审`：**命中**（代码提交 `9fd316b`，草稿 PR `#9` 已开启并触发三平台 CI，5 项门禁独立复验全部闭合）。
  2. 只读仓外多包 `moon.mod` 工程经 `scripts/build-ui-root.sh --external-mod` 通过 `scripts/check-ui-abi.py`（`moonbit_init=1 exports=10 callbacks=7 failed=0 unknown=0`）与 C11 `basis_ui_roundtrip --verify-default-root`（`clean=1`），且 `--custom` C11 与 macOS `scripts/test-ios-ui.sh --custom-root` 回归均通过：**命中**（干净克隆独立实测：含外部 `moon.work` 兄弟模块 `verify/shared_kit` + 只读双子包 `models`/`pages` + 简写与全限定 `--entry-pkg` 均 `clean=1`，5 项负向输入全拒；`--custom` C11 `clean=1` 与 `test-ios-ui.sh --custom-root` 双 SDK `moonbit_init=1 tests=1 failed=0 unknown=0` 均通过）。
  3. Xcode 编译标志、三端 `event_seq` 饱和保护、Android API 33 返回兼容与静态 `requestFrameForInstance(int)`（42 JNI 方法）全部落地，`bash scripts/test-ui-native.sh` 全绿，Phase 1 锁定文件与 `.deps/*` 零改动：**命中**（`xcodebuild -showBuildSettings` 实测 `BasisUI` 与 `BasisUIHostTests` 均为 `OTHER_CFLAGS = -fwrapv -fno-strict-aliasing -ffp-contract=off`；`test-ui-native.sh` 全绿：C11 Release/ASan/UBSan、3 套黄金 `exact_match=1`、200 轮长稳 `rss_stable=1 clean=1`、`UI JNI verified: methods=42 callbacks=5 failed=0 unknown=0`、iOS 30/30 XCTest 含 `testEventSeqSaturationAtInt32Max` 与 3 套黄金 + 200 轮长稳 `weak_remaining=0 clean=1`；改动 19 文件全在 Task 第 355 行边界内，`.deps/*` 零污染）。
- **本轮预期与预计投入**：
  1. `scripts/build-ios-ui.sh` 独立构建带自定义 `--assets-dir`、Bundle ID/应用名的 Simulator `.app`（无 `BasisUIHostTests.xctest`、`_moonbit_init=1`）并在本机 Simulator 通过 `--smoke-test`（`BASIS_UI_IOS_SMOKE mounted=1`、`BASIS_UI_IOS_ASSET_LOADED` 非零尺寸、零崩溃退出）及负向拒止校验。
  2. `scripts/build-android-ui.sh`、`platforms/android_ui/app/build.gradle`、`BasisUIActivity.java`、`BasisUIHost.java` 落地 `--assets-dir`、`--expect-asset` 与 `smoke` 模式，通过语法/负向校验与 JNI 42 方法检查，且 `platforms/android_ui/app/src/main/assets/` 零污染；同时核查草稿 PR `#9` 远端 API 35 作业结果。
  3. `bash scripts/test-ui-native.sh` 零退化全绿，`remaining-gates(down)` 降至 `6`，退休 `R-04`，推送草稿 PR 并标 `M-02` `待审`。
  - 预计投入：工作者主动墙钟约 `20–30 min`；验收者增量干净克隆约 `6–10 min`。
- **偏离说明**：
  - 核对工作者偏离：`event_seq` 饱和保护统一收敛至 `platforms/shared/basis_ui_wire.h` 的 `basis_ui_next_event_seq`，全量检索确认三端全部 37 处递增点（12+12+13）无遗漏，满足目的且消除多副本漂移。
  - 概念 4 取舍：因三端共用同一 `basis_ui_next_event_seq` 函数体并经 C11（Release + ASan/UBSan）与 iOS XCTest 双重验证，接受不在 Android 额外暴露测试专用 JNI setter（保持 42 个 JNI 方法纯净边界）。
- **证据位置**：
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-1/verifier-c1-clean-clone.txt`
  - `docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-acceptance.md`
  - 代码提交 `9fd316bcd9d2b3d917a452b95ff9b9ab799d21ea` 与草稿 PR `https://github.com/fluxionlab/basis/pull/9`（验收结束时远端三平台 CI 运行中，交由 `M-02-S1` 前置核查）
- **本轮用量**：无。
- **活动墙钟**：约 `6 min`（独立代码审查、干净克隆复验、对抗性仓外多包测试、iOS `--custom-root` 与完整 `test-ui-native.sh`）。
- **下一步**：主 agent 派发新工作者执行 `M-02-S1`。

## c2 · 主 agent · 派发工作者（M-02-S1）

- **模型与强度**：Gemini 4 Neon / High
- **派发对象**：工作者（步编号 `M-02-S1`）
- **结论**：`c1` 验收者判「接受」（`M-01` 标为 `已完成`，`milestones: 1/4`，`risks: 2/6` 退休 `R-02`，`remaining-gates(down): 14, 9`）；已核对状态头（`status: 实现中`、`current-milestone: M-02`、`next-step: M-02-S1`）与验收记录一致，派发新起工作者（Gemini 4 Neon / High）执行 `M-02-S1`。
- **上一轮预期核对**：无（`c1` 预期已由 c1 验收者全部核对命中）。
- **本轮预期与预计投入**：遵循验收记录预计投入（工作者主动墙钟约 `20–30 min`）。
- **偏离说明**：无。
- **证据位置**：`docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-acceptance.md`。
- **本轮用量**：无。
- **活动墙钟**：`<1 min`（派发）。
- **下一步**：等待 `M-02-S1` 工作者完成实现、提交检查点与填写「工作者提案」。

## c2 · 工作者 · M-02-S1（独立 iOS 应用构建与烟测脚本 + Android 外部资产打包与烟测增强）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已完成 `M-02-S1` 全部实现、本地 Simulator 独立打包与烟测验证、17 项正负向对照与全量回归，提交检查点 `daa3e290ac4ab3912f8ac2e1b7a7dd0ef7449f60` 并推送至 `origin/external-app-packaging-and-ios-build`（更新草稿 PR `#9`），已将 `M-02` 标为 `待审` 并在验收记录末尾填写「工作者提案」。
- **上一轮预期核对**：本角色为工作者，提交自检证据交由 `c2` 验收者独立复验（`build-ios-ui.sh` 独立 `.app` 无 `BasisUIHostTests.xctest`、`_moonbit_init=1`、`assets/icon.png` + `assets/icons/badge.png` 打包与 Simulator `--smoke-test` `BASIS_UI_IOS_SMOKE mounted=1 views=6` + `BASIS_UI_IOS_ASSET_LOADED` 2/2 命中及损坏 PNG 实时拒止、17 项 iOS/Android 负向检查全拒、`test-ui-native.sh` 全绿、`test-ios-ui.sh --custom-root` 零退化、`platforms/android_ui/app/src/main/assets/` 零污染；PR `#9` 前序运行 `ubuntu-latest` 已过、`ubuntu-24.04` API 35 仍在运行中，本次推送将同步验证 `M-01` + `M-02` Android 改动）。
- **本轮预期与预计投入**：
  1. 验收者在提交 `daa3e29` 的干净克隆上独立复验 `M-02` 全部验收命令、独立 iOS `.app` 构建/烟测、负向拒止与全量回归，闭合 `G-06..G-08`（`remaining-gates(down)` `9 -> 6`）、退休 `R-04`、将 `M-02` 标为 `已完成` 并推进 `next-step: M-03-S1`。
  - 预计投入：验收者增量干净克隆验收约 `6–10 min`。
- **偏离说明**：
  - 在 `BasisUIHost.m` 调整 `asset://` 加载顺序为优先查 `<App>.app/assets/<rel>` 再回退 `<App>.app/<rel>`，并在 iOS/Android `asset://` 解码失败回调补充 `BASIS_UI_{IOS,ANDROID}_ASSET_FAILED` 轻量日志以支持损坏资产 1s 内实时失败（不改变任何既有成功路径与黄金轨迹，目的更强地满足 `REQ-03`/`REQ-04` 外部资产覆盖与可观测性）。
- **证据位置**：
  - 代码检查点提交：`daa3e290ac4ab3912f8ac2e1b7a7dd0ef7449f60`
  - 草稿 PR：`https://github.com/fluxionlab/basis/pull/9`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-2/00-pr9-r03-check.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-2/01-ios-standalone-smoke.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-2/02-negatives.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-2/03-mbti-facade.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-2/04-test-ui-native.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-2/05-boundary-and-compat.txt`
  - `docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-acceptance.md`（工作者提案）
- **本轮用量**：无。
- **活动墙钟**：约 `12 min`。
- **下一步**：交回主 agent 派发 `c2` 验收者独立复验 `M-02`。

## c2 · 主 agent · 派发验收者（c2）

- **模型与强度**：Gemini 4 Neon / High
- **派发对象**：验收者（圈编号 `2`）
- **结论**：已核对 `M-02-S1` 工作者留下检查点提交 `daa3e29`（已推送至 `origin/external-app-packaging-and-ios-build` 更新草稿 PR `#9`）、在 `external-app-packaging-and-ios-build-acceptance.md` 填写「工作者提案」并将 `M-02` 标为 `待审`；派发新起独立验收者（c2，Gemini 4 Neon / High）在 `daa3e29` 干净克隆上独立复验。
- **上一轮预期核对**：无（由 c2 验收者独立核对）。
- **本轮预期与预计投入**：遵循验收记录预计投入（验收者增量干净克隆验收约 `6–10 min`）。
- **偏离说明**：无。
- **证据位置**：`docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-acceptance.md`、`docs/external-app-packaging-and-ios-build/evidence/cycle-2/`。
- **本轮用量**：无。
- **活动墙钟**：`<1 min`（派发）。
- **下一步**：等待验收者（c2）完成独立复验并给出结论。

## c2 · 验收者 · M-02 独立干净克隆验收

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`不接受`（在提交 `daa3e290ac4ab3912f8ac2e1b7a7dd0ef7449f60` 的干净克隆 `/tmp/basis-verify-c2` 上独立复验检出 1 项阻塞实现缺陷 `DEF-01`：`scripts/build-ios-ui.sh --smoke-test` 在 `--out` 或仓库路径位于 `/tmp` / `/private/tmp` 时因 CoreSimulator 对 `/tmp` 命名空间隔离导致 `--stdout="$out/smoke.stdout"` 恒为 0 字节并在 30s 后超时退出；`G-06` 与 `G-08` 已验证通过，`G-07` 仍未闭合，`remaining-gates(down): 9 -> 7`，`M-02` 恢复为 `开放`，`R-04` 保持开放，`cycle: 1/6 -> 2/6`，`next-step` 保持 `M-02-S1`）。
- **上一轮预期核对**：
  1. `scripts/build-ios-ui.sh` 独立构建 Simulator `.app` 并在本机 Simulator 安装启动输出 `BASIS_UI_IOS_SMOKE mounted=1` 与 `BASIS_UI_IOS_ASSET_LOADED` 且零崩溃退出：**未命中**（独立 `.app` 构建 `G-06`、无 `BasisUIHostTests.xctest`、`_moonbit_init=1`、含空格 `--app-name`、同 `--out` 切换根增量重链均通过；但 `--smoke-test` 在干净克隆 `/tmp/basis-verify-c2` 及 `--out /tmp/...` / `--out /private/tmp/...` 下因 `DEF-01` 确定性超时失败，证据见 `evidence/cycle-2/verifier-c2-clean-clone.txt`）。
  2. `scripts/build-android-ui.sh`、`build.gradle`、`BasisUIActivity.java`、`BasisUIHost.java` 完成 `--assets-dir`/`--expect-asset`/`smoke` 并通过 `bash -n`、负向校验、42 JNI 方法检查且 `src/main/assets/` 零污染：**命中**（10 项 Android 负向检查全拒、`UI JNI verified: methods=42 callbacks=5 failed=0 unknown=0`、`src/main/assets/` 仅存 `Article.png`；远端 PR `#9` 前序 `M-01` run `50135582539` 的 `ubuntu-24.04` API 35 与 `ubuntu-latest` 均已 `success`，`M-02` run `50139573654` 运行中）。
  3. `bash scripts/test-ui-native.sh` 全绿、`remaining-gates(down)` 降至 `6`、`R-04` 退休、`M-02` 标为 `待审`：**未命中**（`bash scripts/test-ui-native.sh` 全绿：C11 Release/ASan/UBSan + 3 黄金 + 200 轮长稳 + 42 JNI + iOS 30/30 XCTest + 3 黄金 + 200 轮长稳 `weak_remaining=0 clean=1`，边界与 `.deps/*` 零污染；但因 `DEF-01` 阻塞 `G-07`，进度量实测仅降至 `7`，`R-04` 未退休，`M-02` 退回 `开放`）。
- **缺陷检索行**：
  - `缺陷 | REQ-03 / G-07 / M-02 预期 1 | 上游契约不符·scripts/build-ios-ui.sh | --out 或仓库根位于 /tmp 或 /private/tmp 时 simctl launch --stdout=<path> 被 Simulator 命名空间隔离导致 0 字节超时 | DEF-01（阻塞，类别 B 用例不足，首次出现） | evidence/cycle-2/verifier-c2-clean-clone.txt`
- **本轮预期与预计投入**：
  1. 在 `/tmp` 干净克隆上，以 `--out /tmp/...`、默认 `--out`（`/tmp/.../_build/...`）及 `/private/tmp/...` 执行 `scripts/build-ios-ui.sh --smoke-test`（含外部多包只读产物 + 多资产 + 自定义 Bundle ID/应用名，以及默认根）全部通过并输出 `BASIS_UI_IOS_SMOKE_OK ... alive=1`，退出后无残留模拟器应用与后台 `simctl` 进程。
  2. 损坏 PNG 资产在 `/tmp` `--out` 下触发 `BASIS_UI_IOS_ASSET_FAILED` 快速非零拒止，所有 iOS/Android 负向参数/路径校验均返回非零。
  3. `bash scripts/test-ui-native.sh` 与边界检查全绿，`remaining-gates(down)` 降至 `6`，退休 `R-04`，`M-02` 标为 `已完成`。
  - 预计投入：工作者续用定向修复约 `5–10 min`；验收者增量干净克隆复验约 `5–8 min`。
- **偏离说明**：
  - 核对工作者偏离：`BasisUIHost.m` 优先查 `<App>.app/assets/<rel>` 再回退 `<App>.app/<rel>` 与 `BASIS_UI_{IOS,ANDROID}_ASSET_FAILED` 轻量日志满足 `REQ-03`/`REQ-04` 目的，予以接受。
- **证据位置**：
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-2/verifier-c2-clean-clone.txt`
  - `docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-acceptance.md`
  - 代码提交 `daa3e290ac4ab3912f8ac2e1b7a7dd0ef7449f60`
- **本轮用量**：无。
- **活动墙钟**：约 `10 min`（独立代码审查、干净克隆全量复验、DEF-01 复现与 A/B 根因证实、增量重链对抗测试、`test-ui-native.sh` 全量回归）。
- **下一步**：主 agent 续用同一步 `M-02-S1` 工作者，按验收记录「未闭合缺陷」与「下一步要达成的结果」修复 `DEF-01` 并补全 `/tmp` 路径回归后重新提交验收。

## c3 · 主 agent · 续用工作者（M-02-S1，修复 DEF-01）

- **模型与强度**：Gemini 4 Neon / High
- **派发对象**：工作者（续用同一 `M-02-S1` 会话 `241ba4d5-bb35-47a3-a470-e83052e2a3ef`，同一步第 1 次续用）
- **结论**：`c2` 验收者判「不接受」（`M-02` 恢复为 `开放`，`cycle: 2/6`，`remaining-gates(down): 14, 9, 7`，`next-step: M-02-S1`），发现阻塞缺陷 `DEF-01`（`scripts/build-ios-ui.sh --smoke-test` 在 `--out` 或仓库根位于 `/tmp` / `/private/tmp` 时 `xcrun simctl launch --stdout` 恒写 0 字节导致 30s 超时）；按主 agent 协议续用同一工作者并转述验收记录「未闭合缺陷」与「下一步要达成的结果」。
- **上一轮预期核对**：`c2` 验收已独立完成核对（`G-06`、`G-08` 与 `test-ui-native.sh` 命中，`G-07` 因 `DEF-01` 未命中）。
- **本轮预期与预计投入**：遵循验收记录预计投入（工作者主动墙钟约 `5–10 min`）。
- **偏离说明**：无。
- **证据位置**：`docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-acceptance.md`、`docs/external-app-packaging-and-ios-build/evidence/cycle-2/verifier-c2-clean-clone.txt`。
- **本轮用量**：无。
- **活动墙钟**：`<1 min`（派发）。
- **下一步**：等待续用后的 `M-02-S1` 工作者修复 `DEF-01`、提交检查点、更新「工作者提案」并将 `M-02` 重标为 `待审`。

## c3 · 工作者 · M-02-S1（修复 DEF-01 路径无关 iOS 烟测采集与 Android Gradle Groovy 解析缺陷）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已完成 `DEF-01`（`scripts/build-ios-ui.sh --smoke-test` 在 `/tmp` 与 `/private/tmp` 路径下 `simctl --stdout` 0 字节超时）的根治修复，并同步修复远端 PR `#9` run `50139573654` 暴露的 `platforms/android_ui/app/build.gradle:18` Groovy 三元运算符解析错误及 `BasisUIHost.m` 外部资产存在性判断；完成先红后绿全矩阵验证与完整 `scripts/test-ui-native.sh` 回归，提交检查点 `16e572179acffd1f7abcd662878b3a3b87b30c5f` 并推送至 `origin/external-app-packaging-and-ios-build`，已将 `M-02` 重新标为 `待审` 并更新「工作者提案」。
- **上一轮预期核对**：本角色为工作者，提交先红后绿自检证据交由 `c3` 验收者在 `/tmp` 干净克隆独立复验（`01-def01-before-red.txt` 复现修复前 `/private/tmp` 30s 超时 0 字节失败；`02-def01-after-green.txt` 验证同一命令及 `/tmp` `0700`、`/private/tmp` `0755`、`$HOME` 四路径全通、损坏 PNG 在 `/tmp` 快速非零拒止、零残留 `simctl launch` 进程；`03-test-ui-native.txt` 全量回归全绿）。
- **本轮预期与预计投入**：
  1. 验收者在 `16e5721` 的 `/tmp` 干净克隆上复验 `M-02` 全部验收命令（含默认 `--out`、`/tmp` 与 `/private/tmp` `--smoke-test`、损坏 PNG 负向与完整 `test-ui-native.sh`），闭合 `DEF-01` 与 `G-07`（`remaining-gates(down)` `7 -> 6`），退休 `R-04`，将 `M-02` 标为 `已完成` 并推进 `next-step: M-03-S1`。
  - 预计投入：验收者增量干净克隆验收约 `5–8 min`。
- **偏离说明**：无（采用宿主机重定向 `xcrun simctl launch --console` 直接满足 `D-02` 与 `c2` 补救要求，并顺带修复远端 API 35 暴露的 `build.gradle` 缺陷）。
- **证据位置**：
  - 代码检查点提交：`16e572179acffd1f7abcd662878b3a3b87b30c5f`
  - 草稿 PR：`https://github.com/fluxionlab/basis/pull/9`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-3/00-pr9-ci-check.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-3/01-def01-before-red.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-3/02-def01-after-green.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-3/03-test-ui-native.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-3/04-mbti-facade-boundary.txt`
  - `docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-acceptance.md`（工作者提案）
- **本轮用量**：无。
- **活动墙钟**：约 `9 min`。
- **下一步**：交回主 agent 派发 `c3` 验收者在 `/tmp` 干净克隆复验 `M-02`。

## c3 · 主 agent · 派发验收者（c3）

- **模型与强度**：Gemini 4 Neon / High
- **派发对象**：验收者（圈编号 `3`）
- **结论**：已核对续用 `M-02-S1` 工作者留下检查点提交 `16e5721`（修复 `DEF-01` 并同步修复 PR `#9` 远端 `build.gradle` Groovy 语法问题，已推送至 `origin/external-app-packaging-and-ios-build` 更新草稿 PR `#9`）、更新「工作者提案」并将 `M-02` 重标为 `待审`；派发新起独立验收者（c3，Gemini 4 Neon / High）在 `16e5721` 的干净克隆上独立复验。
- **上一轮预期核对**：无（由 c3 验收者独立核对）。
- **本轮预期与预计投入**：遵循验收记录预计投入（验收者增量干净克隆复验约 `5–8 min`）。
- **偏离说明**：无。
- **证据位置**：`docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-acceptance.md`、`docs/external-app-packaging-and-ios-build/evidence/cycle-3/`。
- **本轮用量**：无。
- **活动墙钟**：`<1 min`（派发）。
- **下一步**：等待验收者（c3）完成独立复验并给出结论。

## c3 · 验收者 · M-02 独立干净克隆复验（DEF-01 关闭）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（在提交 `16e572179acffd1f7abcd662878b3a3b87b30c5f` 的干净克隆 `/tmp/basis-verify-c3` 上独立复验全部 `M-02` 验收命令、跨路径 `/tmp` / `/private/tmp` / `$HOME` 独立 iOS 烟测、对抗性覆盖与启动崩溃负向用例及完整 `scripts/test-ui-native.sh` 全部通过，无未闭合阻塞缺陷；关闭 `DEF-01`，闭合 `G-07`，`remaining-gates(down): 7 -> 6`，退休 `R-04`（`risks: 2/6 -> 3/6`），`M-02` 标为 `已完成`（`milestones: 1/4 -> 2/4`），`cycle: 2/6 -> 3/6`，`current-milestone: M-03`，`next-step: M-03-S1`）。
- **上一轮预期核对**：
  1. 在 `/tmp` 干净克隆上，以 `--out /tmp/...`、默认 `--out`（`/tmp/.../_build/...`）及 `/private/tmp/...` 执行 `scripts/build-ios-ui.sh --smoke-test`（含外部多包只读产物 + 多资产 + 自定义 Bundle ID/应用名，以及默认根）全部通过并输出 `BASIS_UI_IOS_SMOKE_OK ... alive=1`，退出后无残留模拟器应用与后台 `simctl` 进程：**命中**（证据：`evidence/cycle-3/verifier-c3-clean-clone.txt` Cases 5A/5C/5D/5E；默认根、只读多包 + 3 资产含外部 `Article.png` 16x16 覆盖 + 含空格应用名 `"C3 Standalone App"`、`0700` `/tmp`、`0755` `/private/tmp`、`$HOME` 四路径均 `alive=1`，均无 `BasisUIHostTests.xctest`，退出后 `simctl get_app_container` 均不存在且 `pgrep -fl "simctl launch"` 为空）。
  2. 损坏 PNG 资产在 `/tmp` `--out` 下触发 `BASIS_UI_IOS_ASSET_FAILED` 快速非零拒止，所有 iOS/Android 负向参数/路径校验均返回非零：**命中**（证据：`verifier-c3-clean-clone.txt` Cases 5F/5G/5H/6；损坏 `icon.png` 11s 非零拒止、损坏外部覆盖 `Article.png` 12s 非零拒止未回退内置资源、启动期 MoonBit `abort()` 崩溃 12s 捕获 `exited prematurely` 非零退出、12/12 iOS/Android CLI 负向全拒，退出后零残留）。
  3. `bash scripts/test-ui-native.sh` 与边界检查全绿，`remaining-gates(down)` 降至 `6`，退休 `R-04`，`M-02` 标为 `已完成`：**命中**（证据：`verifier-c3-clean-clone.txt` Sections 1–4 & 7：`test-ui-native.sh` 全绿含 C11 Release/ASan/UBSan + 3 黄金 `exact_match=1` + 200 轮长稳 `clean=1` + 42 JNI + iOS 30/30 XCTest + 3 黄金 + 200 轮长稳 `weak_remaining=0 clean=1`；22 个改动文件全在 Task 第 355 行边界内、0 Phase 1 改动、`.deps/*` `dirty=0`、`update-mbti.sh` 零漂移、`check-ui-facade.py` + 17 项变异全拒；远端 PR `#9` run `50144111072` 的 `ubuntu-24.04` API 35 已越过 `build.gradle` 配置阶段正在执行中）。
- **缺陷检索行**：
  - `缺陷 | REQ-03 / G-07 / M-02 预期 1 | 上游契约不符·scripts/build-ios-ui.sh | --out 或仓库根位于 /tmp 或 /private/tmp 时 simctl launch --stdout=<path> 被 Simulator 命名空间隔离导致 0 字节超时 | DEF-01（已关闭） | 16e572179acffd1f7abcd662878b3a3b87b30c5f / evidence/cycle-3/verifier-c3-clean-clone.txt`
- **本轮预期与预计投入**：
  1. 在 `/tmp` 干净克隆上执行 `TMPDIR="$PWD/_build/hosts/ui_native/tmp" bash scripts/test-external-app.sh` 退出 `0`（外部多包工程严格落于 `$BASIS_ROOT` 之外、只读构建通过 `check-ui-abi.py`、C11 往返 `clean=1`、macOS iOS `.app` `--smoke-test` 命中 `BASIS_UI_IOS_SMOKE_OK ... alive=1` 与 `asset://` PNG 非零尺寸），且传入仓内 `BASIS_EXTERNAL_TMPDIR="$PWD/_build/in_repo"` 时立即非零拒止。
  2. `README.mbt.md`（`src/README.mbt.md -ef README.mbt.md`）、`docs/mobile-architecture-overview.md`、`docs/ui-v2/run.md` 均包含外部多包 `moon.mod`、`register_app_root`、资产放置与双端打包命令；`native`/`js`/`wasm-gc` 三后端 `./src` doctest 与 `check-ui-facade.py`（+ `--self-test-mutations`）全部零警告通过。
  3. 完整 `bash scripts/test-ui-native.sh`（现已包含 `test-external-app.sh`）与边界检查全绿，`remaining-gates(down)` 降至 `4`，`M-03` 标为 `已完成`。
  - 预计投入：工作者主动墙钟约 `20–30 min`；验收者增量干净克隆复验约 `6–10 min`。
- **偏离说明**：无（工作者采用宿主机重定向 `xcrun simctl launch --console` 直接满足 `D-02` 与 `c2` 补救要求，并同步修复远端 `build.gradle` Groovy 解析缺陷与 `BasisUIHost.m` 外部资产存在性判断）。
- **证据位置**：
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-3/verifier-c3-clean-clone.txt`
  - `docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-acceptance.md`
  - 代码提交 `16e572179acffd1f7abcd662878b3a3b87b30c5f` 与草稿 PR `https://github.com/fluxionlab/basis/pull/9`（run `50144111072` 执行中，交由 `M-03-S1` 核查结果）
- **本轮用量**：无。
- **活动墙钟**：约 `8 min`（代码审查、`/tmp/basis-verify-c3` 干净克隆全矩阵烟测与 3 项对抗测试、12 项 CLI 负向、完整 `test-ui-native.sh` 与远端 CI 状态核查）。
- **下一步**：主 agent 派发新工作者执行 `M-03-S1`。

## c4 · 主 agent · 派发工作者（M-03-S1）

- **模型与强度**：Gemini 4 Neon / High
- **派发对象**：工作者（步编号 `M-03-S1`）
- **结论**：`c3` 验收者判「接受」（关闭 `DEF-01`，闭合 `G-07`，`M-02` 标为 `已完成`，`milestones: 2/4`，`risks: 3/6` 退休 `R-04`，`remaining-gates(down): 14, 9, 7, 6`）；已核对状态头（`status: 实现中`、`current-milestone: M-03`、`next-step: M-03-S1`）与验收记录一致，派发新起工作者（Gemini 4 Neon / High）执行 `M-03-S1`。
- **上一轮预期核对**：无（`c3` 预期已由 c3 验收者全部核对命中）。
- **本轮预期与预计投入**：遵循验收记录预计投入（工作者主动墙钟约 `20–30 min`）。
- **偏离说明**：无。
- **证据位置**：`docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-acceptance.md`。
- **本轮用量**：无。
- **活动墙钟**：`<1 min`（派发）。
- **下一步**：等待 `M-03-S1` 工作者完成外部多包综合业务端到端 CI 脚本与文档更新、提交推送检查点与填写「工作者提案」。

## c4 · 工作者 · M-03-S1（仓库外多包综合业务端到端 CI 门禁与开发者文档）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已完成 `M-03-S1` 全部实现、文档更新与本地全量验收命令自查（新增 `scripts/test-external-app.sh` 并接入 `scripts/test-ui-native.sh`，更新 `README.mbt.md`、`docs/mobile-architecture-overview.md` 与 `docs/ui-v2/run.md`），提交检查点 `0902d3efd3497acdeed5adfdd24d046a3df5cfc7` 并推送至 `origin/external-app-packaging-and-ios-build`（更新草稿 PR `#9`，触发三平台 CI run `50148576611`），已将 `M-03` 标为 `待审` 并在验收记录末尾填写「工作者提案」。
- **上一轮预期核对**：本角色为工作者，提交自检证据交由 `c4` 验收者在 `/tmp` 干净克隆独立复验（污染 `TMPDIR="$PWD/_build/hosts/ui_native/tmp"` 下 `scripts/test-external-app.sh` 严格落于 `/private/tmp/basis-ext-e2e.*`、只读双子包构建 0 `ignore(`、C11 往返 `clean=1` + C11 6 项特性探针全通 + macOS iOS `.app` `--smoke-test` `BASIS_UI_IOS_SMOKE_OK ... assets=asset://icons/badge.png(24x24) alive=1`；3 项负向仓内/仓库根/祖先 `BASIS_EXTERNAL_TMPDIR` 全部非零拒止；三后端 `./src` 10/10 含 3 个 README doctest、`check-ui-facade.py` + 17 项变异、完整 `scripts/test-ui-native.sh`、`--custom` + `test-ios-ui.sh --custom-root` 向后兼容及边界检查全绿）。
- **本轮预期与预计投入**：
  1. 验收者在提交 `0902d3e` 的 `/tmp` 干净克隆上独立复验 `M-03` 全部验收命令、仓外路径防重叠正负向与三后端 README doctest，闭合 `G-09`、`G-10`（`remaining-gates(down)` `6 -> 4`），将 `M-03` 标为 `已完成` 并推进 `next-step: M-04-S1`。
  - 预计投入：验收者增量干净克隆复验约 `6–10 min`。
- **偏离说明**：无（在 `D-05` 规定的 C11 `basis_ui_roundtrip --verify-default-root` 基础上，于 `scripts/test-external-app.sh` 额外增加严格 `-std=c11` 综合特性探针直接动态验证粗体、密码 `on_submit`、外部 PNG 解码、画布指针、`NavStack`+`BottomSheet` 与异步 `wake`，更强地满足 `REQ-07` 目的）。
- **证据位置**：
  - 代码检查点提交：`0902d3efd3497acdeed5adfdd24d046a3df5cfc7`
  - 草稿 PR：`https://github.com/fluxionlab/basis/pull/9`（run `50148576611` 执行中；前序 run `50144111072` `ubuntu-latest` 已绿，`ubuntu-24.04` API 35 与 `macos-latest` 执行中）
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-4/worker-m03-s1-checks.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-4/worker-m03-s1-test-ui-native.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-4/worker-m03-s1-custom-compat.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-4/worker-m03-s1-boundary-and-pr9.txt`
  - `docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-acceptance.md`（工作者提案）
- **本轮用量**：无。
- **活动墙钟**：约 `14 min`。
- **下一步**：交回主 agent 派发 `c4` 验收者独立复验 `M-03`。

## c4 · 主 agent · 派发验收者（c4）

- **模型与强度**：Gemini 4 Neon / High
- **派发对象**：验收者（圈编号 `4`）
- **结论**：已核对 `M-03-S1` 工作者留下检查点提交 `0902d3e`（已推送至 `origin/external-app-packaging-and-ios-build` 更新草稿 PR `#9`）、在 `external-app-packaging-and-ios-build-acceptance.md` 填写「工作者提案」并将 `M-03` 标为 `待审`；派发新起独立验收者（c4，Gemini 4 Neon / High）在 `0902d3e` 干净克隆上独立复验。
- **上一轮预期核对**：无（由 c4 验收者独立核对）。
- **本轮预期与预计投入**：遵循验收记录预计投入（验收者增量干净克隆验收约 `6–10 min`）。
- **偏离说明**：无。
- **证据位置**：`docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-acceptance.md`、`docs/external-app-packaging-and-ios-build/evidence/cycle-4/`。
- **本轮用量**：无。
- **活动墙钟**：`<1 min`（派发）。
- **下一步**：等待验收者（c4）完成独立复验并给出结论。

## c4 · 验收者 · M-03 独立干净克隆验收

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`不接受`（在提交 `0902d3efd3497acdeed5adfdd24d046a3df5cfc7` 的干净克隆 `/tmp/basis-verify-c4` 上独立复验检出 1 项阻塞实现缺陷 `DEF-02`：当 `basis` 仓库位于 `/tmp` 下且 `TMPDIR` 为仓内污染路径、`/tmp` 或未设置时，`scripts/test-external-app.sh` 将系统 `/tmp` 视为 `basis_root` 祖先而跳过导致回退链耗尽以 `rc=1` 失败，直接使预期 1 与 `ci.sh` 风格污染调用失败；`G-10` 已独立验证闭合，`G-09` 仍未闭合，`remaining-gates(down): 6 -> 5`，`M-03` 恢复为 `开放`，`cycle: 3/6 -> 4/6`，`next-step` 保持 `M-03-S1`）。
- **上一轮预期核对**：
  1. 在 `/tmp` 干净克隆上执行 `TMPDIR="$PWD/_build/hosts/ui_native/tmp" bash scripts/test-external-app.sh` 退出 `0`，且传入仓内 `BASIS_EXTERNAL_TMPDIR="$PWD/_build/in_repo"` 时立即非零拒止：**未命中**（负向 `BASIS_EXTERNAL_TMPDIR` 的 `_build/in_repo`、`basis_root`、`$PWD/..` 均非零拒止且未创建目录，默认 macOS `TMPDIR` 下 `test-external-app.sh` 全通；但在 `/tmp/basis-verify-c4` 上执行 `TMPDIR="$PWD/_build/hosts/ui_native/tmp" bash scripts/test-external-app.sh`、以及 `TMPDIR="$PWD/_build/tmp"`、`TMPDIR=/tmp`、`env -u TMPDIR` 均因 `DEF-02` 退出 `1`，证据见 `evidence/cycle-4/verifier-c4-clean-clone.txt`）。
  2. `README.mbt.md`（`src/README.mbt.md -ef README.mbt.md`）、`docs/mobile-architecture-overview.md`、`docs/ui-v2/run.md` 均包含外部多包 `moon.mod`、`register_app_root`、资产放置与双端打包命令；`native`/`js`/`wasm-gc` 三后端 `./src` doctest 与 `check-ui-facade.py`（+ `--self-test-mutations`）全部零警告通过：**命中**（证据：`evidence/cycle-4/verifier-c4-clean-clone.txt` Section D；`G-10` 闭合，三后端 10/10 含全部 3 个 README doctest、17/17 负向变异全拒、所有相对文档链接有效、`moon fmt` 与 `update-mbti.sh` 零漂移）。
  3. 完整 `bash scripts/test-ui-native.sh`（现已包含 `test-external-app.sh`）与边界检查全绿，`remaining-gates(down)` 降至 `4`，`M-03` 标为 `已完成`：**未命中**（默认 macOS `TMPDIR` 下 `bash scripts/test-ui-native.sh` 及 `--custom` / `test-ios-ui.sh --custom-root` 回归与 27 文件边界/Phase 1/依赖干净性均通过；但因 `DEF-02` 阻塞 `G-09` 且在 `ci.sh` 的 `TMPDIR="$PWD/_build/tmp"` 环境下必败，进度量实测仅降至 `5`，`M-03` 恢复为 `开放`）。
- **缺陷检索行**：
  - `缺陷 | REQ-07 / G-09 / M-03 预期 1 | 状态模型缺维度·scripts/test-external-app.sh | 仓库位于 /tmp 下且 TMPDIR 被污染为仓内路径、设为 /tmp 或未设置时，回退链因 /private/tmp 在 basis_root.parents 内将其跳过导致找不到仓外临时目录退出 1 | DEF-02（阻塞，类别 B 用例不足，首次出现） | evidence/cycle-4/verifier-c4-clean-clone.txt`
- **本轮预期与预计投入**：
  1. 在 `/tmp` 干净克隆上，`TMPDIR="$PWD/_build/hosts/ui_native/tmp" bash scripts/test-external-app.sh`、`TMPDIR="$PWD/_build/tmp" bash scripts/test-external-app.sh`、`TMPDIR=/tmp bash scripts/test-external-app.sh` 与 `env -u TMPDIR bash scripts/test-external-app.sh` 全部退出 `0`（外部工作区与 `$BASIS_ROOT` 双向互不包含、只读构建通过 `check-ui-abi.py`、C11 往返与 6 项特性探针 `clean=1`、macOS iOS `.app` `--smoke-test` `BASIS_UI_IOS_SMOKE_OK ... assets=asset://icons/badge.png(24x24) alive=1` 且零残留）。
  2. 在同一 `/tmp` 干净克隆上，显式负向 `BASIS_EXTERNAL_TMPDIR="$PWD/_build/in_repo"`、`"$PWD"`、`"$PWD/.."` 仍全部非零拒止且未创建 `_build/in_repo`。
  3. 在同一 `/tmp` 干净克隆上，`TMPDIR="$PWD/_build/tmp" bash scripts/test-ui-native.sh` 全绿通过，边界与 `.deps/*` 零污染，`DEF-02` 关闭、`remaining-gates(down)` 降至 `4`、`M-03` 标为 `已完成`。
  - 预计投入：工作者续用定向修复与验证约 `5–10 min`；验收者增量 `/tmp` 干净克隆复验约 `5–8 min`。
- **偏离说明**：
  - 核对工作者偏离：在 `scripts/test-external-app.sh` 额外增加严格 `-std=c11` 6 项特性探针直接动态验证粗体、`secure` + `on_submit`、`asset://` PNG 解码、画布指针、`NavStack` + `BottomSheet` 与异步 `wake`，更强满足 `REQ-07` 目的，予以接受。
- **证据位置**：
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-4/verifier-c4-clean-clone.txt`
  - `docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-acceptance.md`
  - 代码提交 `0902d3efd3497acdeed5adfdd24d046a3df5cfc7` 与草稿 PR `https://github.com/fluxionlab/basis/pull/9`（run `50144111072` `ubuntu-latest` 已绿，API 35 与 `macos-latest` 及 run `50148576611` 执行中）
- **本轮用量**：无。
- **活动墙钟**：约 `6 min`（代码审查、`/tmp/basis-verify-c4` 干净克隆复验、`DEF-02` 4 组复现、三后端 doctest、facade、完整 `test-ui-native.sh`、`--custom` / `test-ios-ui.sh --custom-root` 回归、边界与文档链接核查）。
- **下一步**：主 agent 续用同一步 `M-03-S1` 工作者，按验收记录「未闭合缺陷」与「下一步要达成的结果」修复 `DEF-02` 并在 `/tmp` 克隆目录完成先红后绿回归后重新提交验收。

## c5 · 主 agent · 续用工作者（M-03-S1，修复 DEF-02）

- **模型与强度**：Gemini 4 Neon / High
- **派发对象**：工作者（续用同一 `M-03-S1` 会话 `d7064862-e136-4538-b2bd-be5a5dfbaf58`，同一步第 1 次续用）
- **结论**：`c4` 验收者判「不接受」（`G-10` 已闭合，`remaining-gates(down): 14, 9, 7, 6, 5`，`cycle: 4/6`，`M-03` 恢复为 `开放`，`next-step: M-03-S1`），发现阻塞缺陷 `DEF-02`（当仓库位于 `/tmp/...` 干净克隆且 `TMPDIR` 指向仓内/`/tmp`/未设置时，`scripts/test-external-app.sh` 排斥祖先父目录导致全部回退候选失效）；按主 agent 协议续用同一工作者并转述验收记录「未闭合缺陷」与「下一步要达成的结果」。
- **上一轮预期核对**：`c4` 验收已独立核对（`G-10` 与常规路径命中，`DEF-02` 路径维度未命中）。
- **本轮预期与预计投入**：遵循验收记录预计投入（工作者续用约 `5–10 min`）。
- **偏离说明**：无。
- **证据位置**：`docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-acceptance.md`、`docs/external-app-packaging-and-ios-build/evidence/cycle-4/verifier-c4-clean-clone.txt`。
- **本轮用量**：无。
- **活动墙钟**：`<1 min`（派发）。
- **下一步**：等待续用后的 `M-03-S1` 工作者修复 `DEF-02`、提交推送检查点、更新「工作者提案」并将 `M-03` 重标为 `待审`。

## c5 · 工作者 · M-03-S1（修复 DEF-02 `/tmp` 克隆下仓外临时目录解析与同类协同加固）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已完成阻塞缺陷 `DEF-02` 的根治修复（`scripts/test-external-app.sh` 仓外候选基目录两遍选择 + 严格双向 `relative_to` 硬断言，`scripts/test-ui-native.sh` 协同校验可写与非重叠），在 `/tmp` 与 `/var/tmp` 临时克隆完成先红后绿全矩阵验证与 `TMPDIR="$PWD/_build/tmp" bash scripts/test-ui-native.sh` 全绿回归；核查 PR `#9` 确认 run `50144111072` 的远端 `check (ubuntu-24.04, true)`（Android API 35）已在 `34m25s` 全绿通过；提交检查点 `b2587bd1de7326130387567763180c741ee5d8b5` 并推送至 `origin/external-app-packaging-and-ios-build`，已将 `M-03` 重新标为 `待审` 并更新「工作者提案」。
- **上一轮预期核对**：本角色为工作者，提交先红后绿自查证据交由 `c5` 验收者在 `/tmp` 干净克隆独立复验（`01-def02-before-red.txt` 复现修复前 4/4 `rc=1`；`02-def02-after-green-tmp-clone.txt` 确认 `/tmp` 克隆 5/5 正向全部通过与 3/3 负向 `BASIS_EXTERNAL_TMPDIR` 立即拒止；`03-def02-tmp-clone-test-ui-native.txt` 确认 `/tmp` 克隆下 `TMPDIR="$PWD/_build/tmp" bash scripts/test-ui-native.sh` 全绿；`04-def02-vartmp-clone.txt` 确认 `/var/tmp` 克隆交叉通过且模拟器零残留）。
- **本轮预期与预计投入**：
  1. 验收者在 `b2587bd` 的 `/tmp` 干净克隆上复验 `DEF-02` 全部 4 组环境输入、3 组显式负向及 `TMPDIR="$PWD/_build/tmp" bash scripts/test-ui-native.sh`，关闭 `DEF-02`、闭合 `G-09`（`remaining-gates(down)` `5 -> 4`），将 `M-03` 标为 `已完成` 并推进 `next-step: M-04-S1`。
  - 预计投入：验收者增量 `/tmp` 干净克隆复验约 `5–8 min`。
- **偏离说明**：无。
- **证据位置**：
  - 代码检查点提交：`b2587bd1de7326130387567763180c741ee5d8b5`
  - 草稿 PR：`https://github.com/fluxionlab/basis/pull/9`（前序 run `50144111072` 的 `ubuntu-24.04` Android API 35 已 `34m25s` 全绿通过）
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-5/01-def02-before-red.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-5/02-def02-after-green-tmp-clone.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-5/03-def02-tmp-clone-test-ui-native.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-5/04-def02-vartmp-clone.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-5/05-pr9-ci-check.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-5/06-boundary-and-push.txt`
  - `docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-acceptance.md`（工作者提案）
- **本轮用量**：无。
- **活动墙钟**：约 `6 min`。
- **下一步**：交回主 agent 派发 `c5` 验收者在 `/tmp` 干净克隆复验 `M-03` 并关闭 `DEF-02`。

## c5 · 主 agent · 派发验收者（c5）

- **模型与强度**：Gemini 4 Neon / High
- **派发对象**：验收者（圈编号 `5`）
- **结论**：已核对续用 `M-03-S1` 工作者留下检查点提交 `b2587bd`（修复 `DEF-02` 并完成 `/tmp` 与 `/var/tmp` 克隆先红后绿全矩阵验证，已推送至 `origin/external-app-packaging-and-ios-build` 更新草稿 PR `#9`；另前序 `16e5721` 远端 `ubuntu-24.04` API 35 作业已绿）、更新「工作者提案」并将 `M-03` 重标为 `待审`；派发新起独立验收者（c5，Gemini 4 Neon / High）在 `b2587bd` 干净克隆上独立复验。
- **上一轮预期核对**：无（由 c5 验收者独立核对）。
- **本轮预期与预计投入**：遵循验收记录预计投入（验收者增量 `/tmp` 干净克隆复验约 `5–8 min`）。
- **偏离说明**：无。
- **证据位置**：`docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-acceptance.md`、`docs/external-app-packaging-and-ios-build/evidence/cycle-5/`。
- **本轮用量**：无。
- **活动墙钟**：`<1 min`（派发）。
- **下一步**：等待验收者（c5）完成独立复验并给出结论。


## c5 · 验收者 · M-03 独立干净克隆复验（DEF-02 关闭，检出 DEF-03）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`不接受`（在提交 `b2587bd1de7326130387567763180c741ee5d8b5` 的全新干净克隆 `/tmp/basis-verify-c5`、`/tmp/basis-verify-c5-p2` 与 `/var/tmp/basis-verify-c5-vt` 上独立复验：确认 `DEF-02` 的仓外候选父目录解析已修复关闭，`TMPDIR=/tmp`、`env -u TMPDIR`、预建目录 `TMPDIR="$PWD/_build/tmp"` 与完整 `TMPDIR="$PWD/_build/tmp" bash scripts/test-ui-native.sh`、5 项显式负向与 `G-10`/边界/`.deps/*` 检查全部通过；但检出 1 项阻塞实现缺陷 `DEF-03`：`scripts/test-external-app.sh` 创建仓外 `$ext_root` 后未将当前进程 `TMPDIR` 切换至 `$ext_root` 下的仓外临时目录，导致在无预建 `_build/` 的全新干净克隆上直接执行预期 1 命令 `TMPDIR="$PWD/_build/hosts/ui_native/tmp" bash scripts/test-external-app.sh` 与 `TMPDIR="$PWD/_build/tmp" bash scripts/test-external-app.sh` 时，第 813 行 `clang` 报错 `unable to make temporary file: No such file or directory` 退出 `1`；`remaining-gates(down)` 保持 `5`，`M-03` 恢复为 `开放`，`cycle: 4/6 -> 5/6`，`next-step` 保持 `M-03-S1`）。
- **上一轮预期核对**：
  1. 在 `/tmp` 干净克隆上，`TMPDIR="$PWD/_build/hosts/ui_native/tmp" bash scripts/test-external-app.sh`、`TMPDIR="$PWD/_build/tmp" bash scripts/test-external-app.sh`、`TMPDIR=/tmp bash scripts/test-external-app.sh` 与 `env -u TMPDIR bash scripts/test-external-app.sh` 全部退出 `0`：**未命中**（`TMPDIR=/tmp` 与 `env -u TMPDIR` 均通过，预建 `_build/tmp` 后 `TMPDIR="$PWD/_build/tmp"` 亦通过，证实 `DEF-02` 已关闭；但在无预建 `_build/` 的全新干净克隆上，`TMPDIR="$PWD/_build/hosts/ui_native/tmp"`、`TMPDIR="$PWD/_build/tmp"`、指向仓内的符号链接 `TMPDIR` 与 `/var/tmp` 克隆 `TMPDIR="$PWD/_build/tmp"` 均因 `DEF-03` 在第 813 行 `clang` 处退出 `1`，证据见 `evidence/cycle-5/verifier-c5-clean-clone.txt`、`verifier-c5-part2.txt`）。
  2. 在同一 `/tmp` 干净克隆上，显式负向 `BASIS_EXTERNAL_TMPDIR="$PWD/_build/in_repo"`、`"$PWD"`、`"$PWD/.."` 仍全部非零拒止且未创建 `_build/in_repo`：**命中**（3 项及对抗用例指向仓内符号链接、常规文件共 5/5 全部退出 `1` 且 `IN_REPO_NOT_CREATED=1`，证据见 `evidence/cycle-5/verifier-c5-clean-clone.txt` Section `[3]`）。
  3. 在同一 `/tmp` 干净克隆上，`TMPDIR="$PWD/_build/tmp" bash scripts/test-ui-native.sh` 全绿通过，边界与 `.deps/*` 零污染，`DEF-02` 关闭、`remaining-gates(down)` 降至 `4`、`M-03` 标为 `已完成`：**未命中**（`TMPDIR="$PWD/_build/tmp" bash scripts/test-ui-native.sh` 全绿、全部 `G-10`/三后端 doctest/`check-ui-facade.py` + 17 项变异、27 文件边界/0 Phase 1 改动/`.deps/*` `dirty=0`/模拟器零残留均通过，且 `DEF-02` 关闭；但因 `DEF-03` 阻塞 `G-09`，进度量保持 `5`，`M-03` 恢复为 `开放`）。
- **缺陷检索行**：
  - `缺陷 | REQ-07 / G-09 / M-03 预期 1 | 状态模型缺维度·scripts/test-external-app.sh | 仓库位于 /tmp 下且 TMPDIR 被污染为仓内路径、设为 /tmp 或未设置时，回退链因 /private/tmp 在 basis_root.parents 内将其跳过导致找不到仓外临时目录退出 1 | DEF-02（已关闭） | b2587bd1de7326130387567763180c741ee5d8b5 / evidence/cycle-5/verifier-c5-clean-clone.txt`
  - `缺陷 | REQ-07 / G-09 / M-03 预期 1 | 配置接线·scripts/test-external-app.sh | 创建仓外工作区后未切换进程 TMPDIR 至仓外已创建目录，导致全新干净克隆在 TMPDIR 指向不存在的 _build/.../tmp 时 clang 报 unable to make temporary file 退出 1 | DEF-03（阻塞，类别 B 用例不足，首次出现） | evidence/cycle-5/verifier-c5-clean-clone.txt, evidence/cycle-5/verifier-c5-part2.txt`
- **本轮预期与预计投入**：
  1. 在不预建 `_build/` 的全新 `/tmp` 干净克隆上，`TMPDIR="$PWD/_build/hosts/ui_native/tmp" bash scripts/test-external-app.sh`、`TMPDIR="$PWD/_build/tmp" bash scripts/test-external-app.sh`、`TMPDIR=/nonexistent-basis-tmp-dir bash scripts/test-external-app.sh`、`TMPDIR=/tmp bash scripts/test-external-app.sh`、`env -u TMPDIR bash scripts/test-external-app.sh` 与 `/var/tmp` 干净克隆 `TMPDIR="$PWD/_build/tmp" bash scripts/test-external-app.sh` 全部退出 `0`，且执行后未在克隆内创建 `_build/tmp` 或 `_build/hosts/ui_native/tmp`。
  2. 在同一 `/tmp` 干净克隆上，显式负向 `BASIS_EXTERNAL_TMPDIR`（`$PWD/_build/in_repo`、`$PWD`、`$PWD/..`、指向仓内的符号链接）仍全部非零拒止且未创建 `_build/in_repo`。
  3. 在同一 `/tmp` 干净克隆上，`TMPDIR="$PWD/_build/tmp" bash scripts/test-ui-native.sh` 全绿通过，边界与 `.deps/*` 零污染，`DEF-03` 关闭、`remaining-gates(down)` 降至 `4`、`M-03` 标为 `已完成`。
  - 预计投入：工作者定点修复与全新克隆验证约 `3–5 min`；验收者增量干净克隆复验约 `5–7 min`。
- **偏离说明**：无。
- **证据位置**：
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-5/verifier-c5-clean-clone.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-5/verifier-c5-part2.txt`
  - `docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-acceptance.md`
  - 代码提交 `b2587bd1de7326130387567763180c741ee5d8b5` 与草稿 PR `https://github.com/fluxionlab/basis/pull/9`（`run 50144111072` `ubuntu-latest` 与 `ubuntu-24.04` API 35 已绿；`run 50148576611` `ubuntu-latest` 已绿、API 35 与 `macos-latest` 运行中；`run 50151736747` 运行/排队中）
- **本轮用量**：无。
- **活动墙钟**：约 `6 min`（代码审查、`/tmp/basis-verify-c5` 与 `/tmp/basis-verify-c5-p2` 与 `/var/tmp/basis-verify-c5-vt` 全新干净克隆复验、`DEF-02` 闭环确认、`DEF-03` 4 组独立复现与同类普查、`M-03` 全量门禁与完整 `test-ui-native.sh` 复验及 PR `#9` 远端核查）。
- **下一步**：主 agent 第 2 次续用同一步 `M-03-S1` 工作者，按验收记录「未闭合缺陷」与「下一步要达成的结果」修复 `DEF-03` 并在无预建 `_build/` 的全新干净克隆完成先红后绿验证后重新提交验收。

## c6 · 主 agent · 第 2 次续用工作者（M-03-S1，修复 DEF-03）

- **模型与强度**：Gemini 4 Neon / High
- **派发对象**：工作者（续用同一 `M-03-S1` 会话 `d7064862-e136-4538-b2bd-be5a5dfbaf58`，同一步第 2 次续用）
- **结论**：`c5` 验收者确认 `DEF-02` 已关闭，但在未预建 `_build/` 的全新 `/tmp` 与 `/var/tmp` 干净克隆检出阻塞缺陷 `DEF-03`（`scripts/test-external-app.sh` 解析创建 `$ext_root` 后未将自身进程 `TMPDIR` 切换至仓外已创建可写目录，导致第 813 行 `clang` 继承不存在的 `TMPDIR` 报错退出 `1`），判「不接受」（`cycle: 5/6`，`remaining-gates(down): 14, 9, 7, 6, 5, 5`，`M-03` 恢复 `开放`，`next-step: M-03-S1`）；按主 agent 协议第 2 次续用同一工作者并转述验收记录「未闭合缺陷」与「下一步要达成的结果」。
- **上一轮预期核对**：`c5` 验收已独立完成核对（`DEF-02` 关闭、显式负向与 `test-ui-native.sh` 命中，无预建 `_build/` 的独立 `test-external-app.sh` 调用因 `DEF-03` 未命中）。
- **本轮预期与预计投入**：遵循验收记录预计投入（工作者定点修复与全新克隆验证约 `3–5 min`）。
- **偏离说明**：无。
- **证据位置**：`docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-acceptance.md`、`docs/external-app-packaging-and-ios-build/evidence/cycle-5/verifier-c5-part2.txt`。
- **本轮用量**：无。
- **活动墙钟**：`<1 min`（派发）。
- **下一步**：等待续用后的 `M-03-S1` 工作者修复 `DEF-03`、核查 PR `#9` 远端 API 35 进展、提交推送检查点、更新「工作者提案」并将 `M-03` 重标为 `待审`。

## c6 · 工作者 · M-03-S1（修复 DEF-03 切换仓外 TMPDIR 消除无预建 `_build/` 下 clang 临时文件失败）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已完成阻塞缺陷 `DEF-03` 的定点修复（`scripts/test-external-app.sh` 在创建并校验 `$ext_root` 后立即 `mkdir -p "$ext_root/tmp"` 并 `export TMPDIR="$ext_root/tmp"`），在未预建 `_build/` 的全新 `/tmp` 与 `/var/tmp` 克隆上完成先红后绿全矩阵验证（6/6 正向 + 4/4 显式负向 + `/var/tmp` 交叉验证 + 执行前后 `_build/` 零创建 + `TMPDIR="$PWD/_build/tmp" bash scripts/test-ui-native.sh` 全绿 + `NO_LEFTOVER_APPS=1`），核查 PR `#9` 无远端失败（`run 50148576611` `ubuntu-latest` 已绿，`ubuntu-24.04` API 35 与 `run 50151736747` 运行中），提交检查点 `84b4e62cf62a7f7d5a934fc3ba184a36f808e2a8` 并推送至 `origin/external-app-packaging-and-ios-build`，已将 `M-03` 重新标为 `待审` 并更新「工作者提案」。
- **上一轮预期核对**：本角色为工作者，提交先红后绿自查证据交由 `c6` 验收者在无预建 `_build/` 的全新 `/tmp` 与 `/var/tmp` 干净克隆独立复验（`01-def03-before-red.txt` 复现修复前 `clang: error: unable to make temporary file` `rc=1`；`02-def03-after-green-tmp-clone.txt` 验证无 `_build/` 全新 `/tmp` 克隆 6/6 正向与 4/4 负向全通且 `_build/` 零创建；`03-def03-after-green-vartmp-clone.txt` 验证无 `_build/` `/var/tmp` 克隆通过且 `_build/` 零创建；`04-def03-tmp-clone-test-ui-native.txt` 验证 `/tmp` 克隆全量 `test-ui-native.sh` 全绿）。
- **本轮预期与预计投入**：
  1. 验收者在提交 `84b4e62` 的无预建 `_build/` 全新 `/tmp` 与 `/var/tmp` 干净克隆上独立复验全部 6 组正向、4 组负向与完整 `TMPDIR="$PWD/_build/tmp" bash scripts/test-ui-native.sh`，关闭 `DEF-03`、闭合 `G-09`（`remaining-gates(down)` `5 -> 4`），将 `M-03` 标为 `已完成` 并推进 `next-step: M-04-S1`。
  - 预计投入：验收者增量干净克隆复验约 `5–7 min`。
- **偏离说明**：无。
- **证据位置**：
  - 代码检查点提交：`84b4e62cf62a7f7d5a934fc3ba184a36f808e2a8`
  - 草稿 PR：`https://github.com/fluxionlab/basis/pull/9`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-6/01-def03-before-red.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-6/02-def03-after-green-tmp-clone.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-6/03-def03-after-green-vartmp-clone.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-6/04-def03-tmp-clone-test-ui-native.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-6/05-pr9-ci-check.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-6/06-boundary-and-push.txt`
  - `docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-acceptance.md`（工作者提案）
- **本轮用量**：无。
- **活动墙钟**：约 `6 min`。
- **下一步**：交回主 agent 派发 `c6` 验收者在无预建 `_build/` 的全新干净克隆复验 `M-03` 并关闭 `DEF-03`。

## c6 · 主 agent · 派发验收者（c6）

- **模型与强度**：Gemini 4 Neon / High
- **派发对象**：验收者（圈编号 `6`）
- **结论**：已核对第 2 次续用的 `M-03-S1` 工作者留下检查点提交 `84b4e62`（修复 `DEF-03` 并在无预建 `_build/` 的全新 `/tmp` 与 `/var/tmp` 干净克隆完成先红后绿 6/6 正向 + 4/4 负向 + `test-ui-native.sh` 验证，已推送至 `origin/external-app-packaging-and-ios-build` 更新草稿 PR `#9`）、更新「工作者提案」并将 `M-03` 重标为 `待审`；派发新起独立验收者（c6，Gemini 4 Neon / High）在 `84b4e62` 干净克隆上独立复验。
- **上一轮预期核对**：无（由 c6 验收者独立核对）。
- **本轮预期与预计投入**：遵循验收记录预计投入（验收者增量干净克隆复验约 `5–7 min`）。
- **偏离说明**：无。
- **证据位置**：`docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-acceptance.md`、`docs/external-app-packaging-and-ios-build/evidence/cycle-6/`。
- **本轮用量**：无。
- **活动墙钟**：`<1 min`（派发）。
- **下一步**：等待验收者（c6）完成独立复验并给出结论。


## c6 · 验收者 · M-03 独立干净克隆复验（DEF-03 关闭，R-05 退休，M-03 已完成）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（在提交 `84b4e62cf62a7f7d5a934fc3ba184a36f808e2a8` 的全新无预建 `_build/` 干净克隆 `/tmp/basis-verify-c6`、`/var/tmp/basis-verify-c6-vt` 与 `/tmp/basis-verify-c6-p2` 上独立复验：`DEF-03` 全部 10/10 正向/对抗场景与 5/5 显式负向全部通过且执行前后 `NO_BUILD_DIR=1`，`G-10` 全部不退化门禁与 `TMPDIR="$PWD/_build/tmp" bash scripts/test-ui-native.sh` 全绿通过，27 文件边界与 `.deps/*` 零污染，模拟器零残留；另核查远端 PR `#9` `run 50148576611` 确认 `check (ubuntu-24.04, true)` API 35 外部多包 APK 烟测 `BASIS_UI_ANDROID_SMOKE_OK ... assets=asset://icons/badge.png(24x24) alive=1` 全绿；关闭 `DEF-03`，闭合 `G-09`，`remaining-gates(down): 5 -> 4`，退休 `R-05`（`risks: 3/6 -> 4/6`），`M-03` 标为 `已完成`（`milestones: 2/4 -> 3/4`），`cycle: 5/6 -> 6/6`，`current-milestone: M-04`，`next-step: M-04-S1`）。
- **上一轮预期核对**：
  1. 在不预建 `_build/` 的全新 `/tmp` 干净克隆上，`TMPDIR="$PWD/_build/hosts/ui_native/tmp"`、`TMPDIR="$PWD/_build/tmp"`、`TMPDIR=/nonexistent-basis-tmp-dir`、`TMPDIR=/tmp`、`env -u TMPDIR` 与 `/var/tmp` 干净克隆 `TMPDIR="$PWD/_build/tmp"` 全部退出 `0`，且执行后未在克隆内创建 `_build/tmp` 或 `_build/hosts/ui_native/tmp`：**命中**（证据：`evidence/cycle-6/verifier-c6-part1-fresh-clones.txt`；上述全部场景及指向仓内符号链接、`TMPDIR=""`、常规文件、只读目录 `0555` 共 10/10 均退出 `0` 且 `NO_BUILD_DIR=1`，C11 6 项特性探针与 iOS `.app` `--smoke-test` `alive=1` 全通，退出后模拟器零残留）。
  2. 在同一 `/tmp` 干净克隆上，显式负向 `BASIS_EXTERNAL_TMPDIR`（`$PWD/_build/in_repo`、`$PWD`、`$PWD/..`、指向仓内的符号链接）仍全部非零拒止且未创建 `_build/in_repo`：**命中**（证据：`evidence/cycle-6/verifier-c6-part1-fresh-clones.txt` Section `[3]`；含常规文件共 5/5 全部退出 `1` 且 `NO_BUILD_DIR=1`）。
  3. 在同一 `/tmp` 干净克隆上，`TMPDIR="$PWD/_build/tmp" bash scripts/test-ui-native.sh` 全绿通过，边界与 `.deps/*` 零污染，`DEF-03` 关闭、`remaining-gates(down)` 降至 `4`、`M-03` 标为 `已完成`：**命中**（证据：`evidence/cycle-6/verifier-c6-part2-full-m03.txt` 与 `verifier-c6-remote-api35.txt`；`G-10` 三后端 `./src` 10/10 含 3 个 README doctest、`check-ui-facade.py` + 17 项变异、`update-mbti.sh` 零漂移、`test-ui-native.sh` 含 C11 Release/ASan/UBSan + 3 黄金 + 200 轮长稳 + 42 JNI + iOS 30/30 XCTest + `test-external-app.sh` 全绿；27 文件 `OUT_OF_BOUNDARY=0`，`.deps/*` `dirty=0`，`android_assets=Article.png`）。
- **缺陷检索行**：
  - `缺陷 | REQ-07 / G-09 / M-03 预期 1 | 配置接线·scripts/test-external-app.sh | 创建仓外工作区后未切换进程 TMPDIR 至仓外已创建目录，导致全新干净克隆在 TMPDIR 指向不存在的 _build/.../tmp 时 clang 报 unable to make temporary file 退出 1 | DEF-03（已关闭） | 84b4e62cf62a7f7d5a934fc3ba184a36f808e2a8 / evidence/cycle-6/verifier-c6-part1-fresh-clones.txt`
- **本轮预期与预计投入**：
  1. `git fetch origin` 后 `git merge-base --is-ancestor external-app-packaging-and-ios-build origin/main` 返回 `0`，远端与本地分支 `external-app-packaging-and-ios-build` 均保留存在，且 `origin/main` 合并提交对应 PR `#9` 的 `check (ubuntu-latest)`、`check (macos-latest)` 与 `check (ubuntu-24.04, true)` 三平台作业全部 `SUCCESS`。
  2. 验收者在 `origin/main` 的干净克隆上执行完整 7/7 `bash scripts/ci.sh` 与全量核心目标契约（`K-1`、`K-2`、`K-3`）全部零警告通过。
  3. 全分支改动严格位于 Task 第 355 行允许范围内、Phase 1 锁定文件 `0` 改动、`.deps/*` `0` 污染、`remaining-gates(down)` 降至 `0`、`R-03`/`R-06` 退休（`risks: 6/6`）、`M-04` 标为 `已完成`（`milestones: 4/4`）、`status: 已完成`。
  - 预计投入：工作者主动投入约 `15–25 min`（不含远端三平台 CI 等待约 `25–60 min`）；验收者 `origin/main` 干净克隆终验约 `15–22 min`。
- **偏离说明**：无（`cycle` 已达估算 `C = 6`，因仅剩最终合入与终验里程碑 `M-04` 且无阻塞或停滞，按固定约束「超过 `C` 不是停止的理由」直接推进 `M-04-S1`，无需复评）。
- **证据位置**：
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-6/verifier-c6-part1-fresh-clones.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-6/verifier-c6-part2-full-m03.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-6/verifier-c6-remote-api35.txt`
  - `docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-acceptance.md`
  - 代码提交 `84b4e62cf62a7f7d5a934fc3ba184a36f808e2a8` 与草稿 PR `https://github.com/fluxionlab/basis/pull/9`（`run 50148576611` `ubuntu-latest` + `ubuntu-24.04` API 35 已全绿；`run 50151736747` `ubuntu-latest` 已全绿；`run 50154725412` 运行中）
- **本轮用量**：无。
- **活动墙钟**：约 `7 min`（源码审查、PR `#9` API 35 远端日志核查、无预建 `_build/` 全新 `/tmp` 与 `/var/tmp` 干净克隆 10 组正向/对抗 + 5 组显式负向矩阵、完整 `M-03` 门禁与 `test-ui-native.sh` 复验、状态与记录落盘）。
- **下一步**：主 agent 派发新工作者执行 `M-04-S1`。

## c7 · 主 agent · 派发工作者（M-04-S1）

- **模型与强度**：Gemini 4 Neon / High
- **派发对象**：工作者（步编号 `M-04-S1`）
- **结论**：`c6` 验收者判「接受」（关闭 `DEF-03`，闭合 `G-09`，结合 PR `#9` `run 50148576611` 远端 API 35 外部多包 APK 烟测 `alive=1` 实证退休 `R-05`，`M-03` 标为 `已完成`，`milestones: 3/4`，`risks: 4/6`，`remaining-gates(down): 14, 9, 7, 6, 5, 5, 4`）；已核对状态头（`status: 实现中`、`current-milestone: M-04`、`next-step: M-04-S1`）与验收记录一致，派发新起工作者（Gemini 4 Neon / High）执行 `M-04-S1`。
- **上一轮预期核对**：无（`c6` 预期已由 c6 验收者全部核对命中）。
- **本轮预期与预计投入**：遵循验收记录预计投入（工作者主动投入约 `15–25 min`，不含远端三平台 CI 等待约 `25–60 min`）。
- **偏离说明**：无。
- **证据位置**：`docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-acceptance.md`。
- **本轮用量**：无。
- **活动墙钟**：`<1 min`（派发）。
- **下一步**：等待 `M-04-S1` 工作者完成最新 `origin/main` 合入、本机 7/7 `bash scripts/ci.sh`、PR `#9` 转正与三平台全绿 `--merge` 合入 `origin/main`，并提交记录与「工作者提案」。

## c7 · 工作者 · M-04-S1（origin/main 同步、本地门禁与基线复证、PR #9 转正三平台全绿与 --merge 合入 main）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已完成 `M-04-S1` 全部执行与核验——确认 `origin/main`（`2cff934`）无超前提交，完成本地全量三后端（`202/199/199`）、完整 `bash scripts/test-ui-native.sh`（含仓外多包 C11 + iOS `.app` `--smoke-test`）、`K-1` `--custom-root` 兼容、27 文件范围边界与 `.deps/*` 零污染校验以及未改动 `origin/main` 基线 Concept 8 复证（`BASELINE_ORIGIN_MAIN_REV=2cff934` `BASELINE_IOS_EDITOR_RC=65`）；将 PR `#9` 转正（`isDraft=false`），在 `run 50154725412`（`84b4e62`）收敛 `ubuntu-latest`（`15m51s`）、`ubuntu-24.04` API 35（`24m46s`）与重跑后的 `macos-latest`（`1h32m17s`）三平台 100% `pass`；执行 `gh pr merge external-app-packaging-and-ios-build --merge`（保留分支）合入 `origin/main`（合并提交 `88c846eee4e3451ff4bafb5f2007de24d8e694e1`，`is-ancestor` 均返回 `0`），已将 `M-04` 标为 `待审` 并在验收记录末尾填写「工作者提案」。
- **上一轮预期核对**：本角色为工作者，提交全部本地与远端三平台实测证据交由 `c7` 验收者在 `origin/main` 干净克隆独立终验。
- **本轮预期与预计投入**：
  1. `c7` 验收者在 `origin/main`（`88c846e`）干净克隆上复验全量门禁、契约 `K-1..K-3`、27 文件范围边界、`.deps/*` 干净性、分支保留与远端 `run 50154725412` 三平台日志，闭合 `G-11..G-14`（`remaining-gates(down)` `4 -> 0`）、退休 `R-03` 与 `R-06`（`risks: 6/6`）、将 `M-04` 标为 `已完成`（`milestones: 4/4`）并将任务状态置为 `已完成`。
  - 预计投入：验收者 `origin/main` 干净克隆终验约 `15–22 min`。
- **偏离说明**：无（`run 50154725412` attempt 1 的 `macos-latest` 偶发 `R-06` 已登记的 Phase 1 `WindowGestureTests/testInertialScroll` 失败，保留原始日志后执行 `gh run rerun 50154725412 --failed` 收敛三平台同提交全绿；本机 iOS 27.2 Simulator 复现的同项 Phase 1 超时已在未改动基线 `2cff934` 同机复证为范围外既有问题，未触碰 Phase 1 锁定文件；`docs/external-app-packaging-and-ios-build/` 按本任务既有约定保留未提交状态，以确保 `external-app-packaging-and-ios-build` 与 `origin/external-app-packaging-and-ios-build` 均为 `origin/main` 祖先，待终态由主 agent 统一提交并同步）。
- **证据位置**：
  - PR `#9`：`https://github.com/fluxionlab/basis/pull/9`（`MERGED`，分支代码提交 `84b4e62cf62a7f7d5a934fc3ba184a36f808e2a8`，`origin/main` 合并提交 `88c846eee4e3451ff4bafb5f2007de24d8e694e1`）
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-7/01-local-ci-attempt1-r06-sim-flake.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-7/01-local-ci-attempt2-r06-sim-flake.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-7/01-local-ci-attempt3-iphone17-r06.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-7/02-local-test-ui-native.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-7/03-local-compat-and-boundary.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-7/04-pr9-macos-attempt1-failed.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-7/05-pr9-ubuntu-latest-pass.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-7/06-pr9-android-api35-pass.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-7/07-moon-all-and-baseline-r06.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-7/08-pr9-checks-final.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-7/09-pr9-macos-latest-pass.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-7/10-pr9-merge-and-verify.txt`
  - `docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-acceptance.md`（工作者提案）
- **本轮用量**：无。
- **活动墙钟**：约 `2h05m`（主动验证与操作约 `22 min`，远端 `macos-latest` CI 重跑等待约 `1h42m`）。
- **下一步**：交回主 agent 派发 `c7` 独立验收者在 `origin/main` 干净克隆上执行最终核验。

## c7 · 主 agent · 派发验收者（c7，终验）

- **模型与强度**：Gemini 4 Neon / High
- **派发对象**：验收者（圈编号 `7`）
- **结论**：已核对 `M-04-S1` 工作者完成 PR `#9` 转正、三平台 GitHub Actions（`ubuntu-latest`、`ubuntu-24.04` API 35、`macos-latest`）全绿、`gh pr merge external-app-packaging-and-ios-build --merge` 合入 `origin/main`（`88c846e`，分支保留且 `is-ancestor` 成立）、填写「工作者提案」并将 `M-04` 标为 `待审`；派发新起独立验收者（c7，Gemini 4 Neon / High）在 `origin/main` 干净克隆上执行终验。
- **上一轮预期核对**：无（由 c7 验收者独立核对）。
- **本轮预期与预计投入**：遵循验收记录预计投入（验收者 `origin/main` 干净克隆终验约 `15–22 min`）。
- **偏离说明**：无。
- **证据位置**：`docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-acceptance.md`、`docs/external-app-packaging-and-ios-build/evidence/cycle-7/`。
- **本轮用量**：无。
- **活动墙钟**：`<1 min`（派发）。
- **下一步**：等待验收者（c7）在 `origin/main` 干净克隆上完成最终核验并给出结论。

## c7 · 验收者 · M-04 与全任务 origin/main 干净克隆独立终验（已完成）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`已完成`（在 `origin/main` 合并提交 `88c846eee4e3451ff4bafb5f2007de24d8e694e1` 的干净克隆 `/tmp/basis-verify-c7` 上独立复验全部核心目标契约 `K-1`、`K-2`、`K-3`、全量 Phase 2 `scripts/test-ui-native.sh`、无 `_build/` 仓外多包端到端与负向拒止、27 文件范围边界与 `.deps/*` 干净性，并直接经 `gh` 复核 PR `#9` 远端 `run 50154725412` 三平台 `ubuntu-latest` / `ubuntu-24.04` API 35 / `macos-latest` 全绿日志与分支保留；本机 iOS 27.2 Simulator 命中 Phase 1 锁定用例 `WindowGestureTests/testInertialScroll` 3 分钟超时已在未改动基线 `2cff934` 独立复现并按概念 8 登记为范围外非阻塞既有问题；闭合 `G-11..G-14`，`remaining-gates(down): 4 -> 0`，退休 `R-03` 与 `R-06`（`risks: 4/6 -> 6/6`），`M-04` 标为 `已完成`（`milestones: 3/4 -> 4/4`），`cycle: 6/6 -> 7/6`，`status: 已完成`）。
- **上一轮预期核对**：
  1. `git fetch origin` 后 `git merge-base --is-ancestor external-app-packaging-and-ios-build origin/main` 返回 `0`，远端与本地分支均未被删除，且 `origin/main` 合并提交对应 PR `#9` 的三平台作业均已 `SUCCESS`（含 33 项 Android 仪器测试、42 JNI 方法及外部多包 APK/iOS `.app` 烟测 `alive=1`）：**命中**（独立核实 `origin/main=88c846e`、树与 `84b4e62` 字节级一致 `IDENTICAL_TREE_CONFIRMED=1`、本地与远端分支均保留、`LOCAL_IS_ANCESTOR=0`、`REMOTE_IS_ANCESTOR=0`、`run 50154725412` 三作业均 `success`，证据见 `evidence/cycle-7/verifier-c7-remote-ci.txt` 与 `verifier-c7-part1-clone-and-contracts.txt`）。
  2. 验收者在 `origin/main` 的干净克隆上执行完整 7/7 `bash scripts/ci.sh` 与全量核心目标契约（`K-1`、`K-2`、`K-3`）全部零警告通过：**命中（按概念 8 判定本机 Phase 1 既有基线项非阻塞）**（`/tmp/basis-verify-c7` 上 `K-1`、`K-2`、`K-3`、`scripts/ci.sh` `[0/7]..[6/7]` + `[7/7]` `test-native-host-gate.sh` + Phase 1 C11 + 完整 `scripts/test-ui-native.sh` + 无 `_build/` `scripts/test-external-app.sh` 全绿零警告；本机 iOS 27.2 Simulator Phase 1 锁定用例 `WindowGestureTests/testInertialScroll` 3 分钟超时经 `/tmp/basis-verify-c7-baseline` 未改动基线 `2cff934` 独立复现 `VERIFIER_BASELINE_IOS_EDITOR_RC=65`，按概念 8 与 Task 第 356 行判为范围外非阻塞既有问题并已登记，且远端 `macos-latest` `job 154682662657` 已完整通过全量 `bash scripts/ci.sh`；证据见 `verifier-c7-part{1,2,3}-*.txt`）。
  3. 全分支合并改动严格位于 Task 第 355 行允许范围内、Phase 1 锁定文件 `0` 改动、`.deps/*` `0` 污染、`remaining-gates(down)` 降至 `0`、`R-03` 与 `R-06` 退休（`risks: 6/6`）、`M-04` 标为 `已完成`（`milestones: 4/4`）、`status: 已完成`：**命中**（`CHANGED_FILES_COUNT=27`、`OUT_OF_BOUNDARY=0`、`PHASE1_OR_OUTOFSCOPE_LOCK_HITS=0`、`.deps/{delta,layout,locus}` `dirty=0`，状态头已通过 `cycle.mjs` 落盘）。
- **本轮预期与预计投入**：无（任务已达终态 `已完成`，交由主 agent 完成终态总结、向用户报告、提交同步 `docs/external-app-packaging-and-ios-build/` 及执行队列接力）。
- **偏离说明**：无（核对工作者 `c7` 偏离说明——保留 `docs/external-app-packaging-and-ios-build/` 待主 agent 终态提交、未触碰 Phase 1 锁定文件、对偶发 `macos-latest` Phase 1 用例保留日志后 `gh run rerun --failed` 收敛三平台同提交全绿——均符合任务协议与概念 8）。
- **证据位置**：
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-7/verifier-c7-remote-ci.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-7/verifier-c7-part1-clone-and-contracts.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-7/verifier-c7-part2-ci-on-origin-main.txt`
  - `docs/external-app-packaging-and-ios-build/evidence/cycle-7/verifier-c7-part3-ui-native-and-baseline.txt`
  - `docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build-acceptance.md`
  - `docs/external-app-packaging-and-ios-build/external-app-packaging-and-ios-build.md`（终态状态头：`status: 已完成`、`milestones: 4/4`、`risks: 6/6`、`progress: remaining-gates(down): 14, 9, 7, 6, 5, 5, 4, 0`）
  - PR `#9`：`https://github.com/fluxionlab/basis/pull/9`（`MERGED`，`origin/main` 合并提交 `88c846eee4e3451ff4bafb5f2007de24d8e694e1`）
- **本轮用量**：无。
- **活动墙钟**：约 `14 min`（Git/PR/远端三平台日志独立核查、`/tmp/basis-verify-c7` `origin/main` 干净克隆全量 `K-1`/`K-2`/`K-3`/`ci.sh`/`test-ui-native.sh` 复验、`/tmp/basis-verify-c7-baseline` 概念 8 未改动基线独立复证、文档与状态终态落盘）。
- **下一步**：交回主 agent 写入终态总结、向用户报告、按任务协议提交并同步 `docs/external-app-packaging-and-ios-build/` 至 `main` 后启动队列接力会话。

## 终态总结

- **终止状态与原因**：`status: 已完成`。全部 3 条核心目标契约（`K-1`、`K-2`、`K-3`）与 10 条承重编号要求（`REQ-01..REQ-10`）均经独立复验成立；PR `#9`（`https://github.com/fluxionlab/basis/pull/9`，代码提交 `84b4e62cf62a7f7d5a934fc3ba184a36f808e2a8`）在 GitHub Actions 三平台（`ubuntu-latest`、`ubuntu-24.04` API 35、`macos-latest`）同提交全绿后以 `--merge` 合入 `origin/main`（合并提交 `88c846eee4e3451ff4bafb5f2007de24d8e694e1`，保留分支且 `is-ancestor` 成立），并经 `c7` 独立验收者在 `origin/main` 干净克隆上终验通过。
- **立项轮数、圈数与里程碑最终状态**：
  - 立项轮数：`design-round: 2/3`（`d0` 检出 `B-01`/`B-02`，`d1` 闭合 `B-01`/`B-02` 并检出范围越界 `B-03`，`d2` 闭合 `B-03` 一次通过）。
  - 实现与验收圈数：`cycle: 7/6`（较初始估算 `C = 6` 多 1 圈，全部用于闭合 `M-02` `DEF-01` 与 `M-03` `DEF-02`/`DEF-03` 三处真实环境路径缺陷）。
  - 里程碑最终状态：`4/4` 全部 `已完成`（`M-01` `c1` 完成、`M-02` `c3` 完成、`M-03` `c6` 完成、`M-04` `c7` 完成）。
  - 风险最终状态：`6/6` 全部 `已退休`（`R-01` `d0`、`R-02` `c1`、`R-04` `c3`、`R-05` `c6`、`R-03` 与 `R-06` `c7`）。
- **预期核对的命中情况**：
  - 立项期：`d0`/`d1`「通过」预期未命中（分别检出 `B-01`/`B-02` 与 `B-03`），`d2` 命中通过。
  - 实现与验收期：`c1`、`c3`、`c6`、`c7` 全部 4 圈核心交付与门禁预期 100% 命中；`c2` 命中 `G-06`/`G-08` 与 `test-ui-native.sh`，因 `DEF-01` 未命中 `G-07`；`c4` 命中 `G-10` 与常规路径，因 `DEF-02` 未命中 `/tmp` 克隆污染路径；`c5` 命中 `DEF-02` 闭合与 `test-ui-native.sh`，因 `DEF-03` 未命中无预建 `_build/` 独立调用。投入估算方面，`c1..c6` 本地墙钟均落于或低于预期，`c7` 工作者因远端 `macos-latest` CI 重跑耗时 `1h42m` 总墙钟 `2h05m`（本地主动投入 `22 min` 命中预计 `15–25 min`）。
- **评审账本统计**：阻塞问题 `3` 项（`B-01`、`B-02`、`B-03`，全部 `closed`）；注意事项 `2` 项（`N-01`、`N-02`，保持 `note`）；驳回 `0` 项；转换为风险 `0` 项；范围外项 `0` 项。
- **再入次数与原因**：`reentries: 0`（运行期零复评、零再设计）。
- **实现缺陷与验证缺口**：
  - 范围内实现缺陷：`3` 项（全部在当圈内通过先红后绿回归关闭，零跨圈复发），另在 `c3` 草稿 PR 早期验证中主动发现并顺手修复 1 处 `platforms/android_ui/app/build.gradle:18` Groovy 解析问题：
    1. `DEF-01`（`c2` 检出、`c3` 提交 `16e5721` 关闭）：机制·模块 `上游契约不符 · scripts/build-ios-ui.sh`；逃逸类别 `B 用例不足`（仅测 `$HOME` 路径未测 `/tmp` 路径）；修复：`xcrun simctl launch --console` 宿主机重定向采集替代受 CoreSimulator `/tmp` 命名空间隔离影响的 `--stdout=`。
    2. `DEF-02`（`c4` 检出、`c5` 提交 `b2587bd` 关闭）：机制·模块 `状态模型缺维度 · scripts/test-external-app.sh`；逃逸类别 `B 用例不足`（未测仓库本身位于 `/tmp/...` 且 `TMPDIR` 指向仓内/`/tmp`/未设置）；修复：保留显式 `BASIS_EXTERNAL_TMPDIR` 严格重叠拒止，自动回退采用两遍选择（含 `/var/tmp`）加创建后双向 `relative_to` 硬断言。
    3. `DEF-03`（`c5` 检出、`c6` 提交 `84b4e62` 关闭）：机制·模块 `配置接线 · scripts/test-external-app.sh`；逃逸类别 `B 用例不足`（未测未预建 `_build/` 的全新干净克隆）；修复：创建 `$ext_root` 后立即 `mkdir -p "$ext_root/tmp" && export TMPDIR="$ext_root/tmp"`，与同类脚本 `build-ui-root.sh`/`build-ios-ui.sh`/`build-android-ui.sh`/`test-ui-native.sh` 统一。
  - 逃逸类别分布：`A 类 0`、`B 类 3`、`C 类 0`；阻塞验证缺口：`0` 项；跨圈同机制复发：`0` 项。
- **进度量完整序列**：`remaining-gates(down): 14, 9, 7, 6, 5, 5, 4, 0`（零换量）。
- **主干既有缺陷及登记**：
  - Phase 1 锁定用例 `BasisUITests/WindowGestureTests/testInertialScroll` 在本机 Simulator（`iPhone 18 Pro` / iOS 27.2 / Xcode 27.2）运行 `scripts/test-ios.sh` / `scripts/ci.sh` 时偶发 3 分钟 XCUITest 超时（`exit 65`）；已在未改动 `origin/main` 基线 `2cff934` 干净克隆上同机同 Simulator 经工作者（`BASELINE_IOS_EDITOR_RC=65`，`evidence/cycle-7/`）与 `c7` 验收者（`VERIFIER_BASELINE_IOS_EDITOR_RC=65`，`evidence/cycle-7/verifier-c7-part3-ui-native-and-baseline.txt`）双重独立复证，且远端 `macos-latest`（`run 50154725412` `job 154682662657`）已全量通过 `bash scripts/ci.sh`；因 `REQ-09` 严禁修改 Phase 1 锁定文件，按概念 8 与 Task 第 356 行登记为范围外非阻塞既有基线缺陷，归属后续 Phase 1 iOS XCUITest 稳定性专项（与 Q-02 登记一致）。
- **对编号要求的全部取舍**：
  - `REQ-01..REQ-10` 全部核心结果与质量要求零放宽；
  - 唯一概念 4 证明方法局部取舍（`c1` 验收者批准，见 `evidence/cycle-1/verifier-c1-clean-clone.txt` 与 `c1` `retro.md`）：针对 `REQ-05` 三端事件序列号饱和验证，因 C11/iOS/Android 三端已统一收敛至单一权威内联函数 `platforms/shared/basis_ui_wire.h::basis_ui_next_event_seq` 且 C11（Release+ASan/UBSan）与 iOS XCTest 已实测覆盖 `INT32_MAX - 1 -> INT32_MAX -> INT32_MAX`，为不向 Android 扩大测试专用 JNI 导出面（维持精确 42 个 JNI 方法），接受以单一权威函数 + C11/iOS 双端实测 + Android `bridge_ui.c` 严格 Clang 编译共同确立 `REQ-05`。
- **各角色用量合计与实测单位成本**：
  - 用量（token/费用）：执行环境未上报（记「无」）；付费验证硬预算已用量：`0 美元`（限额 `0 美元`）。
  - 主 agent（Gemini 4 Neon / High）：约 `15 min` 活动墙钟（生成任务文件 + `d0..d2` 立项/修订与实验 + 14 次派发 + 终态总结与同步）。
  - 独立评审（Gemini 4 Neon / High，3 次 `d0`/`d1`/`d2`）：累计约 `9 min`（单次均值 `3 min`）；运行期复评次数与圈数之比：`0/7 = 0`。
  - 工作者（Gemini 4 Neon / High，7 次执行：`M-01-S1` `11 min`、`M-02-S1` `12 min` + 续用 `9 min`、`M-03-S1` `14 min` + 续用 `6 min` + 续用 `6 min`、`M-04-S1` 主动 `22 min` / 含远端 CI 等待 `2h05m`）：不含远端等待单次平均主动墙钟约 `11.4 min`（按里程碑计 4 步均耗约 `20 min`）。
  - 验收者（Gemini 4 Neon / High，7 圈：`c1` `6 min`、`c2` `10 min`、`c3` `8 min`、`c4` `6 min`、`c5` `6 min`、`c6` `7 min`、`c7` `14 min`）：单圈平均约 `8.1 min`（增量干净克隆验收约 `6–10 min`，`origin/main` 干净克隆终验约 `14 min`）。
- **人工介入次数**：`0`（全程无人值守闭环）。
- **对协议的改进建议**：
  1. 针对涉及脚本/构建工具/临时目录的步，建议在「交给验收前先自查」提醒工作者对新增 CLI 至少在 `/tmp` 下未预建 `_build/` 的全新干净克隆跑一次，可直接前置拦截本任务全部 3 项 B 类逃逸缺陷（`DEF-01`、`DEF-02`、`DEF-03` 均在 `/tmp` 无 `_build/` 干净克隆复现，合计增加 3 圈验收）。
  2. 在 `M-01` 首个里程碑即推送分支开启草稿 PR 的策略在本任务收益显著（在 `M-02`/`M-03` 阶段即提前暴露并修复 `build.gradle:18` Groovy 解析问题并提前实证 API 35 外部 APK 烟测），建议在隔离 worktree 项目画像中保留为跨平台原生任务默认实践。
