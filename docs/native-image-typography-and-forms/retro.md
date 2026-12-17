# 运行记录：`native-image-typography-and-forms`

<!-- generated-by: orchestrated-task | template-sha256: e585c1c01309 | generated-at: 2026-12-17 -->

> **队列接力条款（原文）**：本任务属于队列 `/Users/draco/Work/fluxionlab/basis/main/docs/basis-v3/basis-v3.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/native-image-typography-and-forms/` 的终态记录提交落盘（执行 `git add -A docs/native-image-typography-and-forms && (git diff --cached --quiet || git commit -m "docs(native-image-typography-and-forms): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git pull --rebase origin main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin native-image-typography-and-forms` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/basis/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/basis/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/basis/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/basis/main/docs/basis-v3/basis-v3.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。

## d0 · 主 agent · 首次立项

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已完成任务文件生成（`template-sha256: e585c1c01309`）与 `d0` 首次立项设计（`D-01..D-09`、`R-01..R-05`、`K-01..K-03`、`M-01..M-04`、`G-01..G-18`、`C = 6`），在真实代码基线（`283ee35`）运行了全部 3 份契约的切片基线并留存证据；已用 `cycle.mjs` 核验初始化状态头，准备派发首次立项独立评审。
- **上一轮预期核对**：无（首次进入）。
- **本轮预期与预计投入**：
  1. 独立评审核验 `D-01..D-09`、`R-01..R-05`、`K-01..K-03` 与 `M-01..M-04` 满足全部四个评审条件，判 `通过` 或给出可立即闭环修订的具体阻塞项；
  2. 预计投入：独立评审约 `4–6 min`。
- **偏离说明**：无。
- **证据位置**：
  - `docs/native-image-typography-and-forms/native-image-typography-and-forms-task.md`
  - `docs/native-image-typography-and-forms/native-image-typography-and-forms.md`
  - `docs/native-image-typography-and-forms/evidence/d0/slice_facade_jni.txt`
  - `docs/native-image-typography-and-forms/evidence/d0/slice_moon_ui.txt`
  - `docs/native-image-typography-and-forms/evidence/d0/slice_c11_and_ios.txt`
- **本轮用量**：无（执行环境未上报 token/费用）。
- **活动墙钟**：约 `6 min`（含 `67s` 实测 `test-ui-native.sh` 切片）。
- **下一步**：派发独立评审（进入方式：首次立项的评审）。

## d0 · 独立评审 · 首次立项的评审

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`通过`（4 项评审条件全部满足；blocking=0，记入 4 条注意事项 `N-01..N-04` 至评审账本；状态头已置为 `status: 实现中`，`next-step: M-01-S1: 协议、核心层、内存图像/排版/表单/裁剪/避让与 C11 宿主端到端闭环`）。
- **上一轮预期核对**：
  1. 「独立评审核验 `D-01..D-09`、`R-01..R-05`、`K-01..K-03` 与 `M-01..M-04` 满足全部四个评审条件，判 `通过` 或给出可立即闭环修订的具体阻塞项」：**命中**（详见 `native-image-typography-and-forms-review.md` `d0` 评审结论与 `N-01..N-04`）。
  2. 「预计投入：独立评审约 `4–6 min`」：**命中**（本次活动墙钟约 `5 min`）。
- **本轮预期与预计投入**：
  1. `M-01-S1` 完成协议、核心层、共享业务根与 C11 宿主端到端闭环并退休 `R-01`/`R-02`：`update-mbti.sh` 零漂移、`check-ui-facade.py --self-test-mutations` 与三后端 `moon check --deny-warn`/`test-moon.sh` 全绿；
  2. `bash scripts/test-ui-native.sh` 退出 `0`（C11 Release + ASan/UBSan `clean=1`/`rss_stable=1`、3 套黄金 `exact_match=1`、`check-ui-abi.py`/`check-ui-jni.py` 与现有 25 项 iOS XCTest 零退化）；
  3. 闭合 `G-01..G-07`（`remaining-gates(down)` `18 -> 11`），`git diff` 零 Phase 1 越界，`.deps/*` 干净，检查点已推送且 `M-01` 标 `待审`。
  4. 预计投入：工作者单步 `25–40 min`，验收者增量核验 `5–8 min`。
- **偏离说明**：无。
- **证据位置**：
  - `docs/native-image-typography-and-forms/native-image-typography-and-forms-review.md`
  - `docs/native-image-typography-and-forms/native-image-typography-and-forms-acceptance.md`
  - `docs/native-image-typography-and-forms/native-image-typography-and-forms.md`
- **本轮用量**：无（执行环境未上报 token/费用）。
- **活动墙钟**：约 `5 min`。
- **下一步**：派发 `M-01-S1` 工作者（`status: 实现中`）。

## c1 · 主 agent · 派发工作者（`M-01-S1`）

- **模型与强度**：Gemini 4 Neon / High
- **派发对象**：工作者（步 `M-01-S1`）
- **结论**：首次立项独立评审（`d0`）结论 `通过`（`blocking=0`、`N-01..N-04` 已落账）；已核对状态头 `status: 实现中`、`current-milestone: M-01`、`next-step: M-01-S1: 协议、核心层、内存图像/排版/表单/裁剪/避让与 C11 宿主端到端闭环` 与验收记录一致，派发 `M-01-S1` 工作者（Gemini 4 Neon / High）。
- **上一轮预期核对**：`d0` 立项预期命中（独立评审首次通过）。
- **本轮预期与预计投入**：遵循验收记录「下一步要达成的结果」（工作者预计 `25–40 min`）。
- **偏离说明**：无。
- **证据位置**：`docs/native-image-typography-and-forms/native-image-typography-and-forms-review.md`、`docs/native-image-typography-and-forms/native-image-typography-and-forms-acceptance.md`。
- **本轮用量**：无。
- **活动墙钟**：`<1 min`（派发）。
- **下一步**：等待 `M-01-S1` 工作者完成实现、留检查点提交与「工作者提案」。

## c1 · 工作者 · M-01-S1

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已完成 `M-01-S1`（检查点提交 `b52f54a`），将 `M-01` 标为 `待审` 并在验收记录末尾提交「工作者提案」，等待 `c1` 验收者独立复验。
- **上一轮预期核对**：
  1. 「`update-mbti.sh` 零漂移、`check-ui-facade.py --self-test-mutations` 与三后端 `moon check --deny-warn`/`test-moon.sh` 全绿」：自测通过（`ui_values=17 ui_types=37 ui_methods=405 builders=10 blueprints=6 leaked=0 ignore_hits=0 unknown=0`，`native` 201/201、`js` 197/197、`wasm-gc` 197/197；证据：`evidence/cycle-1/facade-check.txt`、`evidence/cycle-1/moon-all-targets.txt`）。
  2. 「`bash scripts/test-ui-native.sh` 退出 `0`（C11 Release + ASan/UBSan `clean=1`/`rss_stable=1`、3 套黄金 `exact_match=1`、`check-ui-abi.py`/`check-ui-jni.py` 与现有 25 项 iOS XCTest 零退化）」：自测通过（证据：`evidence/cycle-1/test-ui-native.txt`）。
  3. 「闭合 `G-01..G-07`、零 Phase 1 越界、`.deps/*` 干净、检查点已推送且 `M-01` 标 `待审`」：自测通过（证据：`evidence/cycle-1/boundary-check.txt`）。
  4. 「预计投入：工作者单步 `25–40 min`」：命中（本次活动墙钟约 `35 min`）。
- **本轮预期与预计投入**：验收者在干净克隆复验 `M-01` 全部门禁与契约并判定是否接受及推进 `M-02-S1`（预计验收 `5–8 min`）。
- **偏离说明**：无（遵循 `N-02` 保持 `basis_ui_canvas.c` 纯 ISO C11、遵循 `N-03` 将 `max_lines` 定为 `Int32` 并将新枚举加入 `UI_ENUM_TYPES`、遵循 `N-04` 在 `!need_layout && plain_scroll_kb_dirty` 分支同步普通 `scroll_view` 键盘避让）。
- **证据位置**：
  - `docs/native-image-typography-and-forms/evidence/cycle-1/facade-check.txt`
  - `docs/native-image-typography-and-forms/evidence/cycle-1/moon-all-targets.txt`
  - `docs/native-image-typography-and-forms/evidence/cycle-1/test-ui-native.txt`
  - `docs/native-image-typography-and-forms/evidence/cycle-1/boundary-check.txt`
  - `docs/native-image-typography-and-forms/native-image-typography-and-forms-acceptance.md`
- **本轮用量**：无（执行环境未上报 token/费用）。
- **活动墙钟**：约 `35 min`。
- **下一步**：提交文档与证据、推送 `origin native-image-typography-and-forms`，交回主 agent 派发 `c1` 验收者。

## c1 · 主 agent · 派发验收者（c1）

- **模型与强度**：Gemini 4 Neon / High
- **派发对象**：验收者（圈编号 `1`）
- **结论**：已核对 `M-01-S1` 工作者检查点提交（`b52f54a`、`9fdd252`，已推送至 `origin native-image-typography-and-forms`，工作树干净）、`M-01` 标为 `待审` 且已留「工作者提案」；派发新起独立验收者（c1，Gemini 4 Neon / High）在干净克隆上独立复验。
- **上一轮预期核对**：无（由 c1 验收者独立核对）。
- **本轮预期与预计投入**：遵循验收记录预计投入（验收者增量干净克隆核验约 `5–8 min`）。
- **偏离说明**：无。
- **证据位置**：`docs/native-image-typography-and-forms/native-image-typography-and-forms-acceptance.md`、`docs/native-image-typography-and-forms/evidence/cycle-1/`。
- **本轮用量**：无。
- **活动墙钟**：`<1 min`（派发）。
- **下一步**：等待验收者（c1）完成独立复验并给出结论。

## c1 · 验收者 · M-01 独立复验

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（`M-01` 标为 `已完成`，`milestones: 1/4`，`risks: 3/5` 退休 `R-01`/`R-02`，`progress: remaining-gates(down): 18, 11` 闭合 `G-01..G-07`，`cycle: 1/6`，`current-milestone: M-02`，`next-step: M-02-S1: iOS UIKit / CoreText / ImageIO / CoreGraphics 完整实现与 XCTest 实测`；当前实测与 `C = 6` 估算完全吻合）。
- **上一轮预期核对**：
  1. 「`update-mbti.sh` 零漂移、`check-ui-facade.py --self-test-mutations` 与三后端 `moon check --deny-warn`/`test-moon.sh` 全绿（退休 `R-01`/`R-02`）」：**命中**（在 `b52f54a` 干净克隆上实测：`update-mbti.sh` 零未提交漂移、`moon fmt --check` 通过、`check-ui-facade.py` 正向+17 项负向变异全拒且 `ui_values=17 ui_types=37 ui_methods=405 builders=10 blueprints=6 leaked=0 ignore_hits=0 unknown=0`、`moon check --deny-warn` 三后端零警告、`scripts/test-moon.sh` 全仓三后端 `native` 201/201、`js` 199/199、`wasm-gc` 199/199 全部通过且 8 项覆盖检查器 0 失败 0 未知；证据：`evidence/cycle-1/acceptor-facade.txt`、`evidence/cycle-1/acceptor-moon-summary.txt`）。注：工作者提案误记 js/wasm-gc 为 `197/197`，干净克隆实测全仓同构包为 `199/199`（均 0 失败）。
  2. 「`bash scripts/test-ui-native.sh` 退出 `0`（C11 Release + ASan/UBSan `clean=1`/`rss_stable=1`、3 套黄金 `exact_match=1`、`check-ui-abi.py`/`check-ui-jni.py` 与现有 25 项 iOS XCTest 零退化）」：**命中**（干净克隆实测：`ui_native ABI passed: moonbit_init=1 exports=10 callbacks=7`、C11 Release 与 ASan/UBSan 均 `rss_stable=1 clean=1` 且 `test_m01_media_forms_end_to_end()` 全过、三套黄金 `spine_v1`/`list_editor_v1`/`nav_canvas_v1` C11 与 iOS 均 `exact_match=1`、`UI JNI verified: methods=41 callbacks=5`、iOS `iphoneos` + `iphonesimulator` 25/25 XCTest 全绿、`weak_remaining=0 clean=1`；证据：`evidence/cycle-1/acceptor-test-ui-native.txt`）。
  3. 「闭合 `G-01..G-07`（`remaining-gates(down)` 降至 `11`），退休 `R-01`/`R-02`，`git diff` 零 Phase 1 越界，`.deps/*` 干净，检查点已推送且 `M-01` 标 `待审`」：**命中**（已逐文件核对 `git diff --name-only 283ee35...b52f54a` 零 Phase 1 锁定文件与队列文档改动、`.deps/{delta,layout,locus}` `git status --porcelain` 全为空、`9fdd252` 与 `origin/native-image-typography-and-forms` 对齐；已做对抗性源码审查确认拒帧重发、`OwnerScope::on_cleanup` 排空、`LayoutTree::bind_text` 作用域归属、`DrawImage` 双端几何一致、`is_safe_relative_asset_path` 路径穿越拒绝及普通 `scroll_view` 失焦/收起键盘恢复）。
  4. 「预计投入：工作者 `25–40 min`，验收者 `5–8 min`」：**命中**（工作者 `~35 min`，验收者干净克隆复验与代码对抗审查 `~6 min`）。
- **本轮预期与预计投入**：
  1. `M-02-S1` 完成 iOS `ImageIO` 异步解码与统一未加载/`tint` 绘制、CoreGraphics `DrawImage`、`BasisUITextParagraph.m` 硬换行分段与极窄宽 Emoji 字素簇保护、CoreText 字重/对齐/`max_lines`/省略号、表单新属性/`on_submit`、圆角容器裁剪与普通 `scroll_view` 键盘避让，并在 `bash scripts/test-ui-native.sh` 双 SDK + 全部新增 XCTest（含 `Article.png` Bundle 与 200 轮 `weak_remaining=0 clean=1`）实测通过；
  2. 三套既有黄金在 C11/iOS 均保持 `exact_match=1`，`check-ui-facade.py`（含 `--self-test-mutations`）/`check-ui-abi.py`/`check-ui-jni.py` 全绿；
  3. 闭合 `G-08..G-12`（`remaining-gates(down)` `11 -> 6`），退休 `R-03`，零 Phase 1 越界与 `.deps/*` 污染，检查点推送并标 `M-02` `待审`。
  4. 预计投入：工作者单步 `25–40 min`，验收者干净克隆核验 `5–8 min`。
- **偏离说明**：无。
- **证据位置**：
  - `docs/native-image-typography-and-forms/evidence/cycle-1/acceptor-facade.txt`
  - `docs/native-image-typography-and-forms/evidence/cycle-1/acceptor-moon-summary.txt`
  - `docs/native-image-typography-and-forms/evidence/cycle-1/acceptor-test-ui-native.txt`
  - `docs/native-image-typography-and-forms/native-image-typography-and-forms-acceptance.md`
  - `docs/native-image-typography-and-forms/native-image-typography-and-forms.md`
- **本轮用量**：无（执行环境未上报 token/费用）。
- **活动墙钟**：约 `6 min`（含干净克隆全量三后端 MoonBit + `test-ui-native.sh` 实测 `1m53s`）。
- **下一步**：由主 agent 派发新工作者执行 `M-02-S1: iOS UIKit / CoreText / ImageIO / CoreGraphics 完整实现与 XCTest 实测`。

## c2 · 主 agent · 派发工作者（`M-02-S1`）

- **模型与强度**：Gemini 4 Neon / High
- **派发对象**：工作者（步 `M-02-S1`）
- **结论**：`c1` 独立验收结论 `接受`（`M-01` 已完成、`G-01..G-07` 闭合、`R-01`/`R-02` 退休、`remaining-gates(down): 18, 11`）；已核对状态头与验收记录一致，派发新起 `M-02-S1` 工作者（Gemini 4 Neon / High）推进 iOS UIKit / CoreText / ImageIO / CoreGraphics 完整实现与 XCTest 实测。
- **上一轮预期核对**：无（由 c1 验收者完成并全部命中）。
- **本轮预期与预计投入**：遵循验收记录「下一步要达成的结果」（工作者预计 `25–40 min`）。
- **偏离说明**：无。
- **证据位置**：`docs/native-image-typography-and-forms/native-image-typography-and-forms-acceptance.md`。
- **本轮用量**：无。
- **活动墙钟**：`<1 min`（派发）。
- **下一步**：等待 `M-02-S1` 工作者完成实现、留检查点提交与「工作者提案」。

## c2 · 工作者 · M-02-S1

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已完成 `M-02-S1`（产品检查点提交 `4eae3fe`），将 `M-02` 标为 `待审` 并在验收记录末尾提交「工作者提案」，等待 `c2` 验收者独立复验。
- **上一轮预期核对**：
  1. 「iOS `ImageIO` 异步解码与统一未加载/`tint` 绘制、CoreGraphics `DrawImage`、`BasisUITextParagraph.m` 硬换行分段与极窄宽 Emoji 字素簇保护、CoreText 字重/对齐/`max_lines`/省略号、表单新属性/`on_submit`、圆角容器裁剪与普通 `scroll_view` 键盘避让，并在 `bash scripts/test-ui-native.sh` 双 SDK + 全部新增 XCTest（含 `Article.png` Bundle 与 200 轮 `weak_remaining=0 clean=1`）实测通过」：自测通过（先红 `red_exit_code=65` 复现硬换行失败，修复后 `iphoneos` + `iphonesimulator` 双 SDK 零警告、29/29 XCTest `Passed`、`BasisUI.app/Article.png` 就位、`weak_remaining=0 clean=1`；证据：`evidence/cycle-2/red-coretext.txt`、`evidence/cycle-2/test-ui-native.txt`）。
  2. 「三套既有黄金在 C11/iOS 均保持 `exact_match=1`，`check-ui-facade.py`（含 `--self-test-mutations`）/`check-ui-abi.py`/`check-ui-jni.py` 全绿」：自测通过（证据：`evidence/cycle-2/facade-check.txt`、`evidence/cycle-2/test-ui-native.txt`）。
  3. 「闭合 `G-08..G-12`、退休 `R-03`、零 Phase 1 越界与 `.deps/*` 污染、检查点推送并标 `M-02` `待审`」：自测通过（`phase1_locked_violations=0`，`.deps/{delta,layout,locus}` 全干净；证据：`evidence/cycle-2/boundary-check.txt`）。
  4. 「预计投入：工作者单步 `25–40 min`」：命中偏快（本次活动墙钟约 `16 min`）。
- **本轮预期与预计投入**：验收者在干净克隆复验 `M-02` 全部门禁与契约并判定是否接受及推进 `M-03-S1`（预计验收 `5–8 min`）。
- **偏离说明**：无（遵循 `N-01` 将全部图像加载及不支持 scheme 失败回调置入 Phase C 之后异步后台派发，严禁在 `applyFrame`/`SET_IMAGE` 内同步入队）。
- **证据位置**：
  - `docs/native-image-typography-and-forms/evidence/cycle-2/red-coretext.txt`
  - `docs/native-image-typography-and-forms/evidence/cycle-2/facade-check.txt`
  - `docs/native-image-typography-and-forms/evidence/cycle-2/test-ui-native.txt`
  - `docs/native-image-typography-and-forms/evidence/cycle-2/boundary-check.txt`
  - `docs/native-image-typography-and-forms/native-image-typography-and-forms-acceptance.md`
- **本轮用量**：无（执行环境未上报 token/费用）。
- **活动墙钟**：约 `16 min`。
- **下一步**：提交文档与证据、推送 `origin native-image-typography-and-forms`，交回主 agent 派发 `c2` 验收者。

## c2 · 主 agent · 派发验收者（c2）

- **模型与强度**：Gemini 4 Neon / High
- **派发对象**：验收者（圈编号 `2`）
- **结论**：已核对 `M-02-S1` 工作者检查点提交（`4eae3fe`、`be113f5`，已推送至 `origin native-image-typography-and-forms`，工作树干净）、`M-02` 标为 `待审` 且已留「工作者提案」；派发新起独立验收者（c2，Gemini 4 Neon / High）在干净克隆上独立复验。
- **上一轮预期核对**：无（由 c2 验收者独立核对）。
- **本轮预期与预计投入**：遵循验收记录预计投入（验收者干净克隆核验约 `5–8 min`）。
- **偏离说明**：无。
- **证据位置**：`docs/native-image-typography-and-forms/native-image-typography-and-forms-acceptance.md`、`docs/native-image-typography-and-forms/evidence/cycle-2/`。
- **本轮用量**：无。
- **活动墙钟**：`<1 min`（派发）。
- **下一步**：等待验收者（c2）完成独立复验并给出结论。

## c2 · 验收者 · M-02 独立复验

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（`M-02` 标为 `已完成`，`milestones: 2/4`，`risks: 4/5` 退休 `R-03`，`progress: remaining-gates(down): 18, 11, 6` 闭合 `G-08..G-12`，`cycle: 2/6`，`current-milestone: M-03`，`next-step: M-03-S1: Android Views / StaticLayout / BitmapFactory / Canvas / JNI 完整实现、本机 7/7 CI 与草稿 PR`）。
- **上一轮预期核对**：
  1. 「`bash scripts/test-ui-native.sh` 在干净克隆退出 `0`，`iphoneos` 与 `iphonesimulator` 双 SDK 零警告构建通过，`BasisUI.app` Bundle 内含 `Article.png`，原有 25 项及全部新增 iOS XCTest（覆盖 `G-08..G-12` 与 `K-02`）全部 `Passed`（`failed=0 unknown=0`），`BASIS_UI_IOS_ENDURANCE rounds=200 weak_remaining=0 clean=1`」：**命中**（在 `be113f5` 干净克隆实测 `bash scripts/test-ui-native.sh` 退出 `0`：`iphoneos` + `iphonesimulator` 双 SDK 零警告且 `moonbit_init=1`、`BasisUI.app/Article.png` 均经脚本与 `NSBundle.mainBundle` 双重核验、29/29 XCTest `Passed` 零 runtimeWarnings、`BASIS_UI_IOS_ENDURANCE rounds=200 normal=100 abrupt=100 weak_remaining=0 elapsed_ms=28341.0 clean=1`、200 轮异步 `ImageIO` 压测 `weakTracked.allObjects.count == 0`；先红证据 `evidence/cycle-2/red-coretext.txt` 实证修复前 `red_exit_code=65` 复现硬换行行数/高度缺陷；证据：`evidence/cycle-2/acceptor-test-ui-native.txt`）。
  2. 「三套既有黄金轨迹（`spine_v1` 15 步、`list_editor_v1` 18 步、`nav_canvas_v1` 19 步）在 C11 与 iOS 均 `exact_match=1`；`check-ui-facade.py`（含 `--self-test-mutations`）、`check-ui-abi.py`、`check-ui-jni.py` 全部退出 `0`」：**命中**（干净克隆实测三套黄金 C11/iOS 全部 `exact_match=1`、`check-ui-facade.py` 正向+17 项负向变异全拒且 `leaked=0 ignore_hits=0 unknown=0`、`ui_native ABI passed: moonbit_init=1 exports=10 callbacks=7`、`UI JNI verified: methods=41 callbacks=5`、C11 Release 与 ASan/UBSan 均 `rss_stable=1 clean=1`；证据：`evidence/cycle-2/acceptor-facade.txt`、`evidence/cycle-2/acceptor-test-ui-native.txt`）。
  3. 「闭合 `G-08..G-12`（`remaining-gates(down)` `11 -> 6`），退休 `R-03`，`git diff --name-only 283ee35...HEAD` 零 Phase 1 锁定文件与队列文档改动，`.deps/{delta,layout,locus}` 干净，检查点提交已推送至 `origin native-image-typography-and-forms` 且 `M-02` 标 `待审`」：**命中**（干净克隆核验 `total_changed=62 phase1_locked_violations=0`，`.deps/{delta,layout,locus}` 脏字节均为 `0`，`be113f5` 与 `origin/native-image-typography-and-forms` 一致；已对 `BasisUITextParagraph.{h,m}`、`BasisUIHost.{h,m}`、`BasisUIViews.{h,m}`、`project.pbxproj`、`BasisUIHostTests.m` 与 `scripts/test-ios-ui.sh` 做逐文件对抗审查，确认硬换行/字素簇防裂、Phase B 拒帧隔离、Phase C 后异步派发满足 `N-01`、`autoLoadImages` 黄金隔离、CoreGraphics `DrawImage` 与统一 `SRC_IN`/未加载绘制语义、表单属性与 `on_submit`、圆角容器裁剪及非绕过 RunLoop 异步 XCTest 全部严谨；另记一处不阻塞观察：`BasisUIHost.m:579` `![decodedPath containsString:@"\0"]` 因 ObjC 字面量空串为无操作，不影响任何要求与当前成员；证据：`evidence/cycle-2/acceptor-boundary.txt`）。
  4. 「预计投入：工作者单步 `25–40 min`，验收者干净克隆核验 `5–8 min`」：**命中**（工作者 `~16 min` 且主预期全部命中，验收者干净克隆复验与对抗审查 `~5 min`）。
- **本轮预期与预计投入**：
  1. `M-03-S1` 完成 Android 宿主（`BitmapFactory` 异步解码/统一 `SRC_IN` 与未加载绘制、`Article.png` 资产、`bridge_ui.c` + `CanvasNodeView` `DrawImage`、`StaticLayout` 排版、`EditText` 表单/`on_submit`、`NodeView` 硬件+软件圆角裁剪、`BasisUIHostInstrumentedTest.java` 与 `check-ui-jni.py` 同步）；
  2. 干净克隆运行本机完整 7/7 `bash scripts/ci.sh` 零警告通过（`==> All basis CI gates passed.`），零 Phase 1 锁定文件与队列文档改动，`.deps/*` 干净；
  3. 闭合 `G-17`（`remaining-gates(down)` `6 -> 5`），分支推送至 `origin native-image-typography-and-forms` 并开启草稿 PR 触发远端三平台 CI（启动 `R-04` 收口），`M-03` 标 `待审`。
  4. 预计投入：工作者单步 `30–45 min`（含完整 7/7 CI `18–22 min`），验收者干净克隆完整 7/7 CI 复验 `20–25 min`。
- **偏离说明**：无。
- **证据位置**：
  - `docs/native-image-typography-and-forms/evidence/cycle-2/acceptor-facade.txt`
  - `docs/native-image-typography-and-forms/evidence/cycle-2/acceptor-test-ui-native.txt`
  - `docs/native-image-typography-and-forms/evidence/cycle-2/acceptor-boundary.txt`
  - `docs/native-image-typography-and-forms/native-image-typography-and-forms-acceptance.md`
  - `docs/native-image-typography-and-forms/native-image-typography-and-forms.md`
- **本轮用量**：无（执行环境未上报 token/费用）。
- **活动墙钟**：约 `5 min`（含干净克隆 `test-ui-native.sh` + facade + boundary 实测 `1m13s`）。
- **下一步**：由主 agent 派发新工作者执行 `M-03-S1: Android Views / StaticLayout / BitmapFactory / Canvas / JNI 完整实现、本机 7/7 CI 与草稿 PR`。

## c3 · 主 agent · 派发工作者（`M-03-S1`）

- **模型与强度**：Gemini 4 Neon / High
- **派发对象**：工作者（步 `M-03-S1`）
- **结论**：`c2` 独立验收结论 `接受`（`M-02` 已完成、`G-08..G-12` 闭合、`R-03` 退休、`remaining-gates(down): 18, 11, 6`）；已核对状态头与验收记录一致，派发新起 `M-03-S1` 工作者（Gemini 4 Neon / High）推进 Android Views / StaticLayout / BitmapFactory / Canvas / JNI 完整实现、本机 7/7 CI 与草稿 PR。
- **上一轮预期核对**：无（由 c2 验收者完成并全部命中）。
- **本轮预期与预计投入**：遵循验收记录「下一步要达成的结果」（工作者预计 `30–45 min`，含完整 7/7 `bash scripts/ci.sh`）。
- **偏离说明**：无。
- **证据位置**：`docs/native-image-typography-and-forms/native-image-typography-and-forms-acceptance.md`。
- **本轮用量**：无。
- **活动墙钟**：`<1 min`（派发）。
- **下一步**：等待 `M-03-S1` 工作者完成实现、留检查点提交、开启草稿 PR 并写「工作者提案」。

## c3 · 工作者 · M-03-S1

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已完成 `M-03-S1`（产品检查点提交 `143930c`），将 `M-03` 标为 `待审`，已开启草稿 PR #8（`https://github.com/fluxionlab/basis/pull/8`）触发三平台远端 CI，并在验收记录末尾提交「工作者提案」，等待 `c3` 验收者独立复验。
- **上一轮预期核对**：
  1. 「Android JNI/Java 全量实现与本地门禁」：自测通过（`Article.png` 逐字节一致、`bridge_ui.c` Clang strict C11 零警告与 `UI JNI verified: methods=41 callbacks=5`、Android `BitmapFactory` 异步解码与统一 `SRC_IN`/未加载绘制、`CanvasNodeView` `DrawImage`、`StaticLayout` 排版、`EditText` 表单/`on_submit`、`NodeView` 硬件+软件圆角裁剪、7 项单元 + 32 项仪器测试全部就位且符合 `@Test` 发现器格式；证据：`evidence/cycle-3/ci-summary.txt`、`evidence/cycle-3/boundary-check.txt`）。
  2. 「本机完整 7/7 `bash scripts/ci.sh` 全绿与零越界」：自测通过（耗时 `18m36s`，退出 `0`，输出 `==> All basis CI gates passed.`，三套黄金 C11/iOS `exact_match=1`，iOS 29/29 XCTest 全绿，`phase1_locked_violations=0`，`.deps/{delta,layout,locus}` 均干净；证据：`evidence/cycle-3/ci-summary.txt`、`evidence/cycle-3/boundary-check.txt`）。
  3. 「进度、推送与草稿 PR 触发远端 CI」：自测通过（产品检查点 `143930c` 已推送至 `origin native-image-typography-and-forms`，草稿 PR #8 已创建且 `ubuntu-latest`、`ubuntu-24.04` API 35、`macos-latest` 三项检查已注册，`M-03` 已标 `待审`；证据：`evidence/cycle-3/draft-pr.txt`）。
  4. 「预计投入：工作者单步 `30–45 min`」：命中（本次活动墙钟约 `33 min`，含 7/7 `ci.sh` `18m36s`）。
- **本轮预期与预计投入**：`c3` 验收者在干净克隆复验完整 7/7 `bash scripts/ci.sh`、代码对抗审查与草稿 PR 状态并判定是否接受及推进 `M-04-S1`（预计验收 `20–25 min`）。
- **偏离说明**：无（遵循 `N-01` 将全部图像加载与不支持 scheme 失败回调置入 `onApplyFrame` Phase D 之后经有界后台线程回主线程异步派发，并严格使用 `ApplicationContext` + `WeakReference` 防止 Activity/Host 泄漏）。
- **证据位置**：
  - `docs/native-image-typography-and-forms/evidence/cycle-3/ci-summary.txt`
  - `docs/native-image-typography-and-forms/evidence/cycle-3/boundary-check.txt`
  - `docs/native-image-typography-and-forms/evidence/cycle-3/draft-pr.txt`
  - `docs/native-image-typography-and-forms/native-image-typography-and-forms-acceptance.md`
- **本轮用量**：无（执行环境未上报 token/费用）。
- **活动墙钟**：约 `33 min`（含 7/7 `bash scripts/ci.sh` `18m36s`）。
- **下一步**：提交文档与证据并推送 `origin native-image-typography-and-forms`，交回主 agent 派发 `c3` 验收者。

## c3 · 主 agent · 派发验收者（c3）

- **模型与强度**：Gemini 4 Neon / High
- **派发对象**：验收者（圈编号 `3`）
- **结论**：已核对 `M-03-S1` 工作者检查点提交（`143930c`、`364b52c`，已推送至 `origin native-image-typography-and-forms`，工作树干净）、草稿 PR `#8` 已创建、`M-03` 标为 `待审` 且已留「工作者提案」；派发新起独立验收者（c3，Gemini 4 Neon / High）在干净克隆上执行完整 7/7 CI 复验与代码对抗审查。
- **上一轮预期核对**：无（由 c3 验收者独立核对）。
- **本轮预期与预计投入**：遵循验收记录预计投入（验收者干净克隆完整 7/7 `bash scripts/ci.sh` 复验约 `20–25 min`）。
- **偏离说明**：无。
- **证据位置**：`docs/native-image-typography-and-forms/native-image-typography-and-forms-acceptance.md`、`docs/native-image-typography-and-forms/evidence/cycle-3/`。
- **本轮用量**：无。
- **活动墙钟**：`<1 min`（派发）。
- **下一步**：等待验收者（c3）完成独立复验并给出结论。

## c3 · 验收者 · M-03 独立复验

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（`M-03` 标为 `已完成`，`milestones: 3/4`，`risks: 4/5` 保持 `R-04` 待 `M-04` 退休，`progress: remaining-gates(down): 18, 11, 6, 5` 闭合 `G-17`，`cycle: 3/6`，`current-milestone: M-04`，`next-step: M-04-S1: 修复 Android API 35 仪器测试 OOM、收敛远端三平台 CI、合并 origin/main 并合入 main`）。
- **上一轮预期核对**：
  1. 「Android JNI/Java 全量实现与本地门禁（`Article.png` 一致、`check-ui-jni.py` 与 Clang strict C11 零警告、完整落地 `G-13..G-16` 无空实现/绕过/同步违规 `N-01`）」：**命中**（核验 `Article.png` SHA-256 `74106aa7...c6391a` 逐字节一致、`UI JNI verified: methods=41 callbacks=5`、Clang strict C11 零警告、Java 26/26 `HostSink` 接口与 9 参 `onMeasure` 及 `OP_REGISTER_IMAGE`/`OP_DRAW_IMAGE` 线协议逐字节对齐、`N-01` Phase D 后后台异步派发与 `autoLoadImages` 黄金隔离严谨；远端 `ubuntu-24.04` API 35 首轮实测已证实零编译错误、7/7 单元测试全绿、31/32 仪器测试全绿含 200 轮 `jni_leaks=0`，暴露 1 处测试内全列离屏 `Bitmap` 分配 OOM `DEF-M04-01`，按 `d0` 批准的 `R-04`/`M-04` 分工与概念 8 分配给 `M-04-S1` 修复；证据：`evidence/cycle-3/acceptor-boundary.txt`、`evidence/cycle-3/acceptor-pr8-android-ci.txt`）。
  2. 「本机完整 7/7 `bash scripts/ci.sh` 全绿与零越界」：**命中（附主干基线既有非阻塞项登记）**（干净克隆 `364b52c` 上真实仓 1/7..7/7 门禁全绿——`moon fmt`、`update-mbti.sh` 零漂移、`check-ui-facade.py` 正向+17 项负向变异、`moon check --deny-warn` 与 `moon test` 三后端、Phase 1 全部 C11 + iOS XCTest（含 `WindowGestureTests/testInertialScroll` 首次通过）、Phase 2 `test-ui-native.sh`（C11 Release + ASan/UBSan 200 轮 `rss_stable=1 clean=1`、三套黄金 C11/iOS `exact_match=1`、iOS 29/29 XCTest `weak_remaining=0 clean=1`）、`check-article.py`、`check-canvas.py report`；仅末尾 Phase 1 锁定脚本 `scripts/test-host-failures.sh` 嵌套调用 Phase 1 `WindowGestureTests/testInertialScroll` 命中 3 分钟超时，已在未改动基线 `283ee35` 上同机同 Simulator 复现 `BASELINE_IOS_EDITOR_RC=65`，按概念 8 判非阻塞主干既有缺陷并登记；`total_changed=72 phase1_locked_violations=0`，`.deps/{delta,layout,locus}` 脏字节均为 `0`；证据：`evidence/cycle-3/acceptor-ci.txt`、`evidence/cycle-3/acceptor-boundary.txt`）。
  3. 「进度、推送与草稿 PR 触发远端 CI（闭合 `G-17`，`remaining-gates(down)` `6 -> 5`，`M-03` 标 `待审`）」：**命中**（`364b52c` 与 `origin/native-image-typography-and-forms` 一致；草稿 PR #8 `https://github.com/fluxionlab/basis/pull/8` 已创建并完成首轮 CI 触发：`check (ubuntu-latest)` `pass`（`13m18s`），`check (ubuntu-24.04, true)` 运行完 32 项仪器测试并产出 `DEF-M04-01` 精确堆栈，`check (macos-latest)` 因 fail-fast 取消；证据：`evidence/cycle-3/acceptor-pr8-android-ci.txt`）。
  4. 「预计投入：工作者单步 `30–45 min`，验收者干净克隆完整 7/7 CI 复验 `20–25 min`」：**部分命中**（工作者 `~33 min` 命中；验收者因诊断 `test-host-failures.sh` 超时、重启 Simulator 复测及在未改动基线 `283ee35` 执行概念 8 基线对照，总活动墙钟约 `45 min`）。
- **缺陷检索行**：
  - `缺陷 | REQ-08/G-16/R-04 (Android API 35 离屏像素裁剪验证) | 性能放大·platforms/android_ui | 对整棵可滚动 ColumnView 分配全尺寸 ARGB_8888 离屏 Bitmap，未限定裁剪局部窗口与尺寸上限 | DEF-M04-01（分配至 M-04 阻塞） | evidence/cycle-3/acceptor-pr8-android-ci.txt (run 50085718635, BasisUIHostInstrumentedTest.java:6472)`
  - `缺陷 | REQ-10 (Phase 1 锁定范围外主干既有缺陷) | 异步竞态·platforms/ios | Phase 1 XCUITest WindowGestureTests/testInertialScroll 在本机 iOS 27.2 Simulator 重复运行时命中 3 分钟超时 | 非阻塞基线登记（概念 8，未改动基线 283ee35 实测复现） | evidence/cycle-3/acceptor-ci.txt (BASELINE_IOS_EDITOR_RC=65)`
- **本轮预期与预计投入**：
  1. `M-04-S1` 诊断并根治 `DEF-M04-01`，使远端 `check (ubuntu-24.04, true)` API 35 模拟器 7/7 单元测试与 32/32 仪器测试全绿（含 `mediaFormsEndToEndImagesCanvasDrawImageFormsClippingAndKeyboardAvoidance` 全部 7 节、三套黄金 `exact_match=1` 与 200 轮 `jni_leaks=0`），闭合 `G-13..G-16` 并退休 `R-04`；
  2. 合并最新 `origin/main`（`--no-edit`），PR #8 转正后 GitHub Actions 三项作业（`ubuntu-latest`、`macos-latest`、`ubuntu-24.04`）100% `pass`，并执行 `gh pr merge native-image-typography-and-forms --merge` 合入 `main`（保留分支）；
  3. 零 Phase 1 锁定文件与队列文档改动、`.deps/*` 干净，`M-04` 标 `待审`，交付 `c4` 验收者在 `origin/main` 干净克隆终验并将 `remaining-gates(down)` 归零（`5 -> 0`）。
  4. 预计投入：工作者 `M-04-S1` 约 `45–80 min`（含等待远端 `macos-latest` CI）；验收者 `c4` `origin/main` 干净克隆终验约 `20–25 min`。
- **偏离说明**：无。
- **证据位置**：
  - `docs/native-image-typography-and-forms/evidence/cycle-3/acceptor-ci.txt`
  - `docs/native-image-typography-and-forms/evidence/cycle-3/acceptor-boundary.txt`
  - `docs/native-image-typography-and-forms/evidence/cycle-3/acceptor-pr8-android-ci.txt`
  - `docs/native-image-typography-and-forms/native-image-typography-and-forms-acceptance.md`
  - `docs/native-image-typography-and-forms/native-image-typography-and-forms.md`
- **本轮用量**：无（执行环境未上报 token/费用）。
- **活动墙钟**：约 `45 min`（含干净克隆全量 7/7 CI `15m52s`、`test-host-failures.sh` 复测 `9m49s`、未改动基线 `283ee35` 概念 8 复现验证 `4m10s` 与 PR #8 Android API 35 日志/代码对抗审查）。
- **下一步**：由主 agent 派发新工作者执行 `M-04-S1: 修复 Android API 35 仪器测试 OOM、收敛远端三平台 CI、合并 origin/main 并合入 main`。

## c4 · 主 agent · 派发工作者（`M-04-S1`）

- **模型与强度**：Gemini 4 Neon / High
- **派发对象**：工作者（步 `M-04-S1`）
- **结论**：`c3` 独立验收结论 `接受`（`M-03` 已完成、`G-17` 闭合、`remaining-gates(down): 18, 11, 6, 5`；PR `#8` 首轮远端 CI 捕获 `DEF-M04-01` 已按 `R-04`/`M-04` 分工分配至 `M-04-S1`）；已核对状态头与验收记录一致，派发新起 `M-04-S1` 工作者（Gemini 4 Neon / High）修复 `DEF-M04-01`、合并 `origin/main`、收敛远端三平台 CI 全绿并合入 `main`。
- **上一轮预期核对**：无（由 c3 验收者完成核对）。
- **本轮预期与预计投入**：遵循验收记录「下一步要达成的结果」（工作者预计 `45–80 min`，含等待远端三平台 CI）。
- **偏离说明**：无。
- **证据位置**：`docs/native-image-typography-and-forms/native-image-typography-and-forms-acceptance.md`、`docs/native-image-typography-and-forms/evidence/cycle-3/acceptor-pr8-android-ci.txt`。
- **本轮用量**：无。
- **活动墙钟**：`<1 min`（派发）。
- **下一步**：等待 `M-04-S1` 工作者修复 `DEF-M04-01`、收敛远端三平台 CI 全绿、合入 `main` 并写「工作者提案」。

## c4 · 工作者 · M-04-S1

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已完成 `M-04-S1`（修复 `DEF-M04-01` 提交 `105f527`、合并 `origin/main` `0bfe0fa` 提交 `d1b0115`、PR #8 三平台远端 CI `run 50099493921` 100% 全绿并 `--merge` 合入 `origin/main` 提交 `e5ba4ca`，分支 `origin/native-image-typography-and-forms` 保留），已将 `M-04` 标为 `待审` 并在验收记录末尾提交「工作者提案」，等待 `c4` 验收者在 `origin/main` 干净克隆终验。
- **上一轮预期核对**：
  1. 「根治 `DEF-M04-01` 并实证 Android API 35 7/7 单元测试与 32/32 仪器测试全绿」：自测与远端实证通过（定位根因为 `media_forms_demo.mbt:52,60` 误用 `@layout.percent(100.0)` 导致 `cardParent` 宽度爆炸至 `3,900,000` 逻辑 px，修正为 `@layout.percent(1.0)` 并三端加固尺寸断言与 Android 局部窗口裁剪绘制；远端 `check (ubuntu-24.04, true)` `job 154467006687` 实测 `Android UI host verification passed: abis=2 moonbit_init=1 unit_tests=7 android_tests=32 golden_reconciled=3 failed=0 unknown=0` 与 `==> All basis CI gates passed.`；证据：`evidence/cycle-4/def-m04-01-red.txt`、`evidence/cycle-4/def-m04-01-green.txt`、`evidence/cycle-4/pr8-android-api35-pass.txt`）。
  2. 「合并最新 `origin/main`、PR #8 转正、远端三平台 CI 100% `pass` 并 `--merge` 合入 `main`（保留分支）、零 Phase 1 越界与 `.deps/*` 干净」：自测与远端实证通过（`run 50099493921` `ubuntu-latest` `16m47s`、`ubuntu-24.04` API 35 `26m13s`、`macos-latest` `job 154487713400` 重跑后 `1h26m29s` 三作业全绿；PR #8 已合入 `origin/main` `e5ba4ca`，`merge_base_is_ancestor_d1b0115=0`，分支未删除，`phase1_or_queue_violations=0`，`.deps/*` `dirty_bytes=0`；本地 `bash scripts/ci.sh` 在 `[0/7]..[4/7]` 及 Phase 1 C11 全绿后复现已登记的 Phase 1 锁定 `WindowGestureTests/testInertialScroll` Simulator 超时并已留存原始日志，同时三后端 `moon check`/`test-moon.sh` 与 `bash scripts/test-ui-native.sh` 全部通过；证据：`evidence/cycle-4/pr8-checks-final.txt`、`evidence/cycle-4/pr8-macos-pass.txt`、`evidence/cycle-4/merge-and-boundary-check.txt`、`evidence/cycle-4/local-ci.txt`、`evidence/cycle-4/moon-all-targets.txt`、`evidence/cycle-4/test-ui-native.txt`）。
  3. 「预计投入：工作者 `M-04-S1` 约 `45–80 min`」：因 `macos-latest` 首跑命中 Phase 1 锁定 `WindowGestureTests/testInertialScroll` 既有抖动并重跑一次，总等待墙钟约 `2h18m`（主动编码与本地验证约 `20 min`）。
- **本轮预期与预计投入**：`c4` 独立验收者在 `origin/main`（`e5ba4ca`）干净克隆执行最终核验，闭合 `G-13..G-16` 与 `G-18`、退休 `R-04`、`remaining-gates(down)` 归零并将 `M-04` 与任务状态置为 `已完成`（预计验收 `20–25 min`）。
- **偏离说明**：无（`M-04-S1` 流程文档与证据提交保留在本地分支检查点，不推送覆盖已合入 `origin/main` 的远端 `origin/native-image-typography-and-forms` 尖端 `d1b0115`，以确保 `origin/native-image-typography-and-forms` 严格为 `origin/main` 祖先并按协议在终态由主 agent 统一提交并同步终态文档）。
- **证据位置**：
  - `docs/native-image-typography-and-forms/evidence/cycle-4/def-m04-01-red.txt`
  - `docs/native-image-typography-and-forms/evidence/cycle-4/def-m04-01-green.txt`
  - `docs/native-image-typography-and-forms/evidence/cycle-4/test-ui-native.txt`
  - `docs/native-image-typography-and-forms/evidence/cycle-4/moon-all-targets.txt`
  - `docs/native-image-typography-and-forms/evidence/cycle-4/local-ci.txt`
  - `docs/native-image-typography-and-forms/evidence/cycle-4/pr8-android-api35-pass.txt`
  - `docs/native-image-typography-and-forms/evidence/cycle-4/pr8-macos-pass.txt`
  - `docs/native-image-typography-and-forms/evidence/cycle-4/pr8-checks-final.txt`
  - `docs/native-image-typography-and-forms/evidence/cycle-4/merge-and-boundary-check.txt`
  - `docs/native-image-typography-and-forms/native-image-typography-and-forms-acceptance.md`
- **本轮用量**：无（执行环境未上报 token/费用）。
- **活动墙钟**：约 `2h18m`（主动实现与验证约 `20 min`，其余为远端三平台 CI 排队与运行等待）。
- **下一步**：提交本地文档与证据检查点，返回「工作者提案」位置交主 agent 派发 `c4` 验收者于 `origin/main` 干净克隆终验。

## c4 · 主 agent · 派发验收者（c4）

- **模型与强度**：Gemini 4 Neon / High
- **派发对象**：验收者（圈编号 `4`）
- **结论**：已核对 `M-04-S1` 工作者已根治 `DEF-M04-01`（`105f527`）、无冲突合并 `origin/main`（`d1b0115`）、推动 PR `#8` 在 GitHub Actions 三平台（`ubuntu-latest`、`ubuntu-24.04` API 35、`macos-latest`）全绿后以 `--merge` 合入 `origin/main`（`e5ba4ca`，分支保留且 `is-ancestor` 成立）、提交本地记录（`fba331c`）并将 `M-04` 标为 `待审`；派发新起独立验收者（c4，Gemini 4 Neon / High）在 `origin/main` 干净克隆上执行最终核验。
- **上一轮预期核对**：无（由 c4 验收者独立核对）。
- **本轮预期与预计投入**：遵循验收记录预计投入（验收者 `origin/main` 干净克隆终验约 `20–25 min`）。
- **偏离说明**：无。
- **证据位置**：`docs/native-image-typography-and-forms/native-image-typography-and-forms-acceptance.md`、`docs/native-image-typography-and-forms/evidence/cycle-4/`。
- **本轮用量**：无。
- **活动墙钟**：`<1 min`（派发）。
- **下一步**：等待验收者（c4）完成 `origin/main` 干净克隆终验并给出结论。

## c4 · 验收者 · M-04 与终验独立复验

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`已完成`（`M-04` 标为 `已完成`，`milestones: 4/4`，`risks: 5/5` 退休 `R-04`，`progress: remaining-gates(down): 18, 11, 6, 5, 0` 闭合 `G-13..G-16` 与 `G-18`，`cycle: 4/6`，`next-step: 全部里程碑与终验已完成`，`status: 已完成`）。
- **上一轮预期核对**：
  1. 「`DEF-M04-01` 根治与 Android API 35 32/32 + 7/7 全绿，闭合 `G-13..G-16` 并退休 `R-04`」：**命中**（独立复核 `105f527` 确认 `media_forms_demo.mbt:52,60` `@layout.percent(100.0) -> 1.0` 根因修复、`git grep -n "percent(" origin/main -- src/` 全仓 38 处 100% 为 `1.0`、三端新增有界宽高断言与 Android `260×180` 局部窗口裁剪绘制 + `finally recycle()`；直接经 `gh run view 50099493921 --job 154487734727 --log` 核验 `check (ubuntu-24.04, true)` 实测 `unit_tests=7 android_tests=32` 全部编译=发现=通过、`BASIS_UI_ANDROID_ENDURANCE rounds=200 normal=100 abrupt=100 jni_leaks=0 elapsed_ms=17149 clean=1`、3 套黄金 `exact_match=1`、`==> All basis CI gates passed.`；证据：`evidence/cycle-4/acceptor-remote-and-boundary.txt`）。
  2. 「远端三平台全绿、PR #8 转正并 `--merge` 合入 `main`（保留分支），零 Phase 1 与队列文档越界，`.deps/*` 干净」：**命中**（直接经 `gh pr view 8` 与 `gh run view 50099493921` 核验 PR #8 `state=MERGED`、`isDraft=false`、`headRefOid=d1b0115`、`mergeCommit=e5ba4ca`；`check (ubuntu-latest)` `job 154487718694`、`check (ubuntu-24.04, true)` `job 154487734727`、`check (macos-latest)` `job 154487713400` 三作业均 `SUCCESS` 且输出 `==> All basis CI gates passed.`；`git merge-base --is-ancestor origin/native-image-typography-and-forms origin/main` 返回 `0` 且分支保留于 `d1b0115`；`git diff --name-only 0bfe0fa...origin/main` `total_changed=72 violations=0`；`.deps/{delta,layout,locus}` `dirty_bytes=0`；证据：`evidence/cycle-4/acceptor-remote-and-boundary.txt`）。
  3. 「`c4` 验收者在 `origin/main` 干净克隆终验，`remaining-gates(down)` 归零（`5 -> 0`），`M-04` 标 `已完成`（`4/4`、`5/5`），状态头置 `已完成`」：**命中**（在独立临时目录 `/tmp/basis-accept-c4-main` 检出 `origin/main` `e5ba4ca` 并 `ensure-deps.sh` 后实测：`[0/7]..[6/7]` 全绿——`moon fmt`、`update-mbti.sh` 零漂移、`check-ui-facade.py` 正向 + 17 项负向变异 `leaked=0 ignore_hits=0 unknown=0`、`moon check --deny-warn` 三后端 + `check-editor-writer.py`、`native` 201/201、`js` 199/199、`wasm-gc` 199/199 含全部 3 个 README doctest；`[7/7]` `test-native-host-gate.sh` + Phase 1 C11 全绿；同干净克隆上 `bash scripts/test-ui-native.sh` 退出 `0`——`ui_native ABI passed: moonbit_init=1 exports=10 callbacks=7`、C11 Release & ASan/UBSan 200 轮 `rss_stable=1 clean=1`、3 套黄金 C11/iOS `exact_match=1`、`UI JNI verified: methods=41 callbacks=5`、iOS `iphoneos` + `iphonesimulator` 29/29 XCTest `Passed`、`BASIS_UI_IOS_ENDURANCE rounds=200 weak_remaining=0 clean=1`；`.deps/*` 全干净。本机 Phase 1 锁定 `BasisUITests/WindowGestureTests/testInertialScroll` 复现已于 `c3` 在未改动基线 `283ee35` 实证登记的 iOS 27.2 Simulator 3 分钟超时非阻塞项，且该项已在远端 `macos-latest` `job 154487713400` 通过；证据：`evidence/cycle-4/acceptor-origin-main-ci-retry.txt`、`evidence/cycle-4/acceptor-origin-main-phase2-and-targets.txt`）。
  4. 「预计投入：工作者 `45–80 min`，验收者 `20–25 min`」：**部分命中**（工作者因 `macos-latest` 首跑命中 Phase 1 锁定 `WindowGestureTests/testInertialScroll` 抖动重跑一次，总墙钟 `2h18m`，主动编码/验证 `~20 min`；验收者干净克隆终验与远端/代码核对约 `14 min` 命中）。
- **缺陷检索行**：
  - `缺陷 | REQ-08/G-16/R-04 (Android API 35 离屏像素裁剪验证) | 性能放大·src/ui_demos+platforms/android_ui | media_forms_demo.mbt:52,60 误传 @layout.percent(100.0) 致 cardParent 宽度膨胀至 3,900,000 px 且三端缺父容器尺寸上界断言 | DEF-M04-01（已闭合） | 修复提交 105f527 / 合并提交 e5ba4ca / run 50099493921 job 154487734727`
- **本轮预期与预计投入**：无（任务终验通过，状态已置 `已完成`）。
- **偏离说明**：无（工作者将 `M-04-S1` 纯文档/证据检查点留在本地而不覆盖已合入 `origin/main` 的远端分支尖端 `d1b0115`，满足「保留分支为 `origin/main` 祖先、终态由主 agent 统一同步终态文档」的目的）。
- **证据位置**：
  - `docs/native-image-typography-and-forms/evidence/cycle-4/acceptor-remote-and-boundary.txt`
  - `docs/native-image-typography-and-forms/evidence/cycle-4/acceptor-origin-main-ci.txt`
  - `docs/native-image-typography-and-forms/evidence/cycle-4/acceptor-origin-main-ci-retry.txt`
  - `docs/native-image-typography-and-forms/evidence/cycle-4/acceptor-origin-main-phase2-and-targets.txt`
  - `docs/native-image-typography-and-forms/native-image-typography-and-forms-acceptance.md`
  - `docs/native-image-typography-and-forms/native-image-typography-and-forms.md`
- **本轮用量**：无（执行环境未上报 token/费用）。
- **活动墙钟**：约 `14 min`（含干净克隆 `origin/main` `e5ba4ca` 两次 `ci.sh` + 模拟器重启后 `test-ui-native.sh` 与三后端全量复验、GitHub 远端日志直接校验与代码对抗审查）。
- **下一步**：交回主 agent 写入终态总结、向用户报告、提交并同步 `docs/native-image-typography-and-forms/` 终态记录至 `main`，并按队列接力条款启动下一棒会话。

## 终态总结（主 agent）

- **终止状态与原因**：`已完成`——全部 3 条核心目标（契约 `K-01`、`K-02`、`K-03`）、11 项编号要求（`REQ-01..REQ-11`）、18 项二元门禁（`G-01..G-18`）及 5 项风险（`R-01..R-05`）均由独立验收者实测关闭；PR `#8`（`https://github.com/fluxionlab/basis/pull/8`，Run `50099493921`）在 GitHub Actions 三平台（`ubuntu-latest`、`ubuntu-24.04` Android API 35 模拟器 7/7 单元 + 32/32 仪器测试 + 200 轮 `jni_leaks=0 clean=1`、`macos-latest` 29/29 iOS XCTest + 200 轮 `weak_remaining=0 clean=1`，三套黄金四端 `exact_match=1`）全绿后以 `--merge` 合入 `origin/main`（合并提交 `e5ba4ca`，分支保留），并经 `c4` 验收者在 `origin/main`（`e5ba4ca`）独立干净克隆上完成终验。
- **立项轮数、圈数与里程碑最终状态**：
  - 立项轮数：`design-round: 0/3`（`d0` 一次通过）
  - 实现与验收圈数：`cycle: 4/6`（低于初始估算 `C = 6`）
  - 里程碑最终状态：`4/4` 全部 `已完成`（`M-01` c1 完成、`M-02` c2 完成、`M-03` c3 完成、`M-04` c4 完成）
  - 风险最终状态：`5/5` 全部 `已退休`（`R-05` d0 退休、`R-01`/`R-02` c1 退休、`R-03` c2 退休、`R-04` c4 退休）
- **预期核对的命中情况**：
  - 立项期：`d0` 预期与投入估算全部命中。
  - 实现期：`c1`、`c2`、`c3`、`c4` 全部 4 圈核心交付与门禁预期 100% 命中（投入估算：`c1`/`c2` 全命中，`c3` 验收者因排查并复现主干既有 Phase 1 `WindowGestureTests/testInertialScroll` 超时超出预计墙钟，`c4` 工作者因远端 `macos-latest` 重跑耗时 `1h26m29s` 总墙钟 `2h18m` 高于初估，实际本地主动投入约 `20 min`）。
- **评审账本统计**：阻塞问题 `0` 项；注意事项 `4` 项（`N-01..N-04`，全部在实现期妥善吸收）；驳回 `0` 项；转换为风险 `0` 项；范围外项 `0` 项。
- **再入次数与原因**：`reentries: 0`（运行期零复评、零再设计）。
- **实现缺陷与验证缺口**：
  - 范围内实现缺陷：`1` 项（`DEF-M04-01`，`src/ui_demos/media_forms_demo.mbt:52,60` 误传 `@layout.percent(100.0)` 导致 `cardParent` 布局宽度放大至 `3,900,000` 逻辑 px，于 API 35 仪器测试离屏 `Bitmap` 分配触发 OOM；根因机制·模块：`上游契约不符` / `性能放大` · `src/ui_demos` & `platforms/android_ui`；逃逸类别：`B 类`（缺少真实受限内存及父容器布局宽高边界断言）；结构性修复：提交 `105f527` 修正为 `@layout.percent(1.0)`、全仓普查 `src/` 38 处 `percent(` 用法确认无同类错用，并在 C11/iOS/Android 三端同时补齐容器宽高边界断言与 Android 局部有界 `260×180` 裁剪位图 + `recycle()`，经 `c4` 验证闭合）。
  - 阻塞验证缺口：`0` 项；跨圈复发：`0` 项。
- **进度量完整序列**：`remaining-gates(down): 18, 11, 6, 5, 0`（零换量）。
- **主干既有缺陷及登记**：
  - Phase 1 锁定测试 `BasisUITests/WindowGestureTests/testInertialScroll` 在本机 Simulator（`iPhone 18 Pro` / iOS 27.2 / Xcode 27.2）嵌套/连续运行时偶发 3 分钟 XCUITest 超时（`exit 65`）；已在未改动基线 `283ee35` 上同机复现（`BASELINE_IOS_EDITOR_RC=65`，见 `evidence/cycle-3/acceptor-ci.txt`），且远端 `macos-latest` 已通过；因 `REQ-10` 严禁修改 Phase 1 锁定文件，按概念 8 登记为范围外非阻塞主干既有缺陷，归属后续 Phase 1 iOS XCUITest 稳定性专项。
- **对编号要求的取舍**：`REQ-01..REQ-11` 零放宽、零取舍，全部按原口径 100% 实测闭合。
- **各角色用量合计与实测单位成本**：
  - 用量（token/费用）：执行环境未上报（记「无」）；付费验证硬预算已用量：`0 美元`（限额 `0 美元`）。
  - 主 agent（Gemini 4 Neon / High）：约 `12 min` 活动墙钟（生成任务文件 + `d0` 首次立项 + 8 次派发 + 终态总结与同步）。
  - 独立评审（Gemini 4 Neon / High，1 次 `d0`）：约 `5 min`；运行期复评次数与圈数之比 `0/4 = 0`。
  - 工作者（Gemini 4 Neon / High，4 步：`M-01-S1` `~35 min`、`M-02-S1` `~16 min`、`M-03-S1` `~33 min`、`M-04-S1` `~2h18m` 含远端 CI 等待，本地主动投入 `~20 min`）：不含远端等待的单步平均主动墙钟约 `26 min`。
  - 验收者（Gemini 4 Neon / High，4 圈：`c1` `~6 min`、`c2` `~5 min`、`c3` `~45 min`、`c4` `~14 min`）：单圈平均约 `17.5 min`（增量干净克隆 `test-ui-native.sh` 约 `5–6 min`，完整干净克隆终验约 `14–22 min`）。
- **人工介入次数**：`0`（全程无人值守闭环）。
- **对协议的改进建议**：
  1. 在隔离 worktree 验收阶段，若本机连续跑多个 XCTest 目标（如 `scripts/test-host-failures.sh` 嵌套调用 Phase 1 XCUITest）触发 Simulator 3 分钟卡死，建议在 `docs/agent-project-profile.md` 第 7 节记录 `xcrun simctl shutdown` / 重启诊断步骤与「先跑独立 `test-ui-native.sh`」排查指引（证据：`c3`/`c4` 本机复现基线 `283ee35` `WindowGestureTests/testInertialScroll` 超时而远端 `macos-latest` 通过）。
  2. 对依赖 `@layout.percent` 等无量纲比例 API 的新演示根，建议在 `M-01` 首个 C11 往返测试即对根/滚动容器布局宽高设有限上界断言，可在本地秒级捕获而非留到远端受限内存模拟器暴露（证据：`DEF-M04-01` 在 `M-04` 远端 API 35 暴露 `@layout.percent(100.0)` 导致 `3,900,000` 宽）。
