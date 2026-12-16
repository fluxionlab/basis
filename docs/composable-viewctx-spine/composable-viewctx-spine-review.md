# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| B-01 | d0 | blocking | D-04 | D-04 声称 reconnect 对活跃文本节点调用 engine.invalidate_text_measurement(id) 后执行 engine.release_retired_shaped_texts(old_measurer) 即可结清旧资源池。经核对 .deps/layout/src/tree/tree.mbt L378-399 与 docs/mobile-architecture-overview.md L88 及 src/app/rich_title.mbt L102-113，invalidate_text_measurement 仅清空探测缓存并标脏，明确保留已采纳的 adopted ShapedTextId 直到下一次 compute 或 remove_node。后果：reconnect 期间 old_measurer 收不到旧池已采纳句柄的释放（旧池永久泄漏），下一次 flush 传入 new_measurer 执行 compute 时会把旧池句柄交由新池 release（触发四方池 violation_count > 0 或误释新池同号句柄），直接违反核心目标 2 与项目权威规则，并导致 M-01/M-02 协调器与节点所有权返工。须修正 D-04 的换池结清机制（并保持 Run-Once 逻辑状态不断裂），并在真实 @layout.LayoutEngine 上通过最小实验实证旧池清零、新池收到 0 个旧句柄及 is_clean()。 | closed | d1: 已修订 D-04 与 R-03：为每个含文本节点设立专用子作用域 text_layout_scope，reconnect 先 dispose 旧 text_layout_scope 移除旧文本节点并调 release_retired_shaped_texts(old_measurer) 结清旧池，再按原下标重建文本布局节点并保留全部 @delta 逻辑状态；最小实验 E-02 (evidence/d1/exp-e02-reconnect.txt) 在真实 @delta+@layout 三后端连续 12 次换池实证旧池 0 残留 0 违例、新池 0 旧句柄、作用域恒定且 is_clean() |
| B-02 | d0 | blocking | 契约:K-1/K-2/K-3 | 违反评审条件 3 与设计文档要求 5（A 类契约要求）：(1) K-2 仅有 passed=9/passed=6 计数，完全缺失实测单位成本与实际样本数；(2) K-1、K-2 缺少 A 类契约必需的命令清单与预期结果，K-1 切片 2 仅估 <1s 而非不少于 5 个样本的实测中位数，且 E-01 证据文件 evidence/d0/exp-cascade-ok.txt 仅存三行编译完成提示、缺失可复核的实验源码与命令（另残留语法报错草稿 exp-cascade-dot.txt）；(3) 第 7 节估算 C=8 与 M-01..M-04 圈数（2/1/1/2）未显式基于各契约实测单位成本推导并标明假设。后果：验收者缺少可复现的 A 类契约对照基准与可校准的单位成本基线。须补全 K-1/K-2/K-3 命令清单、预期结果、实测样本数与单位成本中位数（及可复核的 E-01 实验记录），并据此校准第 7 节估算依据。 | closed | d1: 已修订第 5/7 节：补全 K-1/K-2/K-3 A 类命令清单与预期结果，完成 >=5 样本实测单位成本中位数（K-1: 97.8ms/5样本、K-2: 28.5ms/6样本、K-3: 23.2ms/5样本 + 1013s 全量 ci.sh，见 evidence/d1/unit-costs.txt），补写自包含 E-01 证据 evidence/d1/exp-e01-cascade.txt 并清理草稿 exp-cascade-dot.txt，第 7 节估算已显式由实测单位成本推导 |
| N-01 | d0 | note | D-01 | scripts/check-article.py L13-17 会扫描 test-native-hosts.sh 全部 stdout 中以 'XCTest discovered ' 开头的行并执行 ast.literal_eval。建议 scripts/test-ios-ui.sh 使用专用前缀（如 'BasisUI XCTest discovered '）以避免误触发 Phase 1 解析或重复计数。 | note | |
| N-02 | d0 | note | D-02 | 项目画像第 5 节要求索引/计数与 UTF-16 长度用 Int32、逻辑几何用 Double、带 Eq 结构禁存 NaN。建议 M-01 冻结 src/ui_wire 字节布局时将几何/字号/不透明度全部按 8 字节自然对齐小端 IEEE-754 Double 编排，避免 C11 未对齐读取。 | note | |
| N-03 | d0 | note | 基线:第1节 | 本地 .deps/layout 为 c36d709（.deps/locus 为 bb7d918），而 .github/workflows/ci.yml 锁定 layout 为 aa7a0a92（locus 为 116f929f）。本评审已通过 gh api 核对 layout 全部 5 份 pkg.generated.mbti 确认零接口差异；建议在背景基线中同时注明 CI 锁定的上游 SHA 便于排查远端差异。 | note | |
| N-04 | d1 | note | D-04 | 当同一父容器含多个活跃文本节点时，reconnect 销毁旧 text_layout_scope 后须按同父容器内原兄弟下标升序调用 insert_child_at 重建，避免先插大下标导致越界或兄弟错位。 | note | |


## 立项评审 d0 结论

- **结论**：`需要修订`（`design-round` 推进为 `1/3`，`status` 保持 `立项中`）。
- **四条件核验**：
  1. **无未反驳阻塞问题**：**未通过**——新增 2 项阻塞问题 `B-01`（`D-04` `reconnect` 换池机制被 `.deps/layout` 源码与 `src/app/rich_title.mbt` 直接证伪）、`B-02`（契约 `K-1`/`K-2`/`K-3` 缺实测单位成本与 A 类命令清单/预期结果、第 7 节估算脱节）；另记 3 项不阻塞的注意事项 `N-01`..`N-03`。
  2. **核心目标契约齐全且残余容忍一致**：**部分通过**——3 条核心目标与 `R-01..R-07` 覆盖完整、残余容忍 `0` 与 Task 一致，但 `K-1`/`K-2` 缺 A 类契约必需的命令清单与预期结果（见 `B-02`）。
  3. **每份契约真实切片运行、单位成本与估算**：**未通过**——`K-2` 缺失单位成本与样本数，`K-1` 切片 2 未按不少于 5 个样本取中位数且 `E-01` 证据不可自证，第 7 节圈数估算未显式引用各契约实测单位成本（见 `B-02`）。
  4. **风险消除方式、立项期义务退休与首里程碑竖切**：**部分通过**——`R-01`（已由本评审独立复测 `moonc` 三后端 `..style()..children(...).mount()`/`.handle()` 确认技术成立）、`R-02` 已退休，M-01 为竖切片；但 `D-04` 的 `reconnect` 换池结清主张属立项期关键决定，需修正并用最小实验在真实 `@layout.LayoutEngine` 上验证后关闭（见 `B-01`）。
- **独立复核事实**：
  - 实测 MoonBit `moonc v1.0.0-rc2` 三后端（native/js/wasm-gc）`column()..style("a")..children(() => { column()..style("b").mount() }).mount()` 与 `.handle()` 均零警告通过，确认 D-03 级联语法成立。
  - 核对 `.deps/layout/src/tree/tree.mbt` L378-399 与 `src/app/rich_title.mbt` L102-113，证实 `invalidate_text_measurement` 保留已采纳 `ShapedTextId` 直到下一次 `compute` 或 `remove_node`，`D-04` 现行 `reconnect` 步骤会导致旧池泄漏与新池违例。
  - 通过 `gh api` 比对 `.github/workflows/ci.yml` 锁定 `layout` 提交 `aa7a0a92` 与本地 `c36d709` 的全部 5 份 `.mbti`，确认接口零差异。
  - 审计 `scripts/ci.sh`、`scripts/test-moon.sh`、`scripts/test-native-hosts.sh`、`scripts/test-host-failures.sh`、`scripts/check-article.py`、`scripts/check-canvas.py`、`scripts/check-jni.py`、`scripts/test-ios.sh`、`platforms/android/CMakeLists.txt`，确认 `D-01` 物理隔离边界可行。


## 立项评审 d1 结论

- **结论**：`通过`（`status` 推进为 `实现中`，`next-step` 设为 `M-01 / Step 1`）。
- **上一轮 `open` 项核验（`diff design-d1`）**：
  - `B-01`（`D-04` `reconnect` 换池结清）：**确认关闭**。核对 `.deps/layout/src/tree/tree.mbt#L166-L240` 确认 `remove_node` 通过 `cache.clear_all()` 同步释放探测与已采纳 `ShapedTextId` 至退休队列；本评审独立在隔离临时工作区复跑 `evidence/d1/exp-e02-reconnect.txt` 完整源码，于 `native`/`js`/`wasm-gc` 三后端均 `passed=1, failed=0`，证实通过专用 `text_layout_scope` 子作用域在 `reconnect` 时先销毁旧布局文本节点并 `release_retired_shaped_texts(old_measurer)` 可实现 12 次连续换池旧池 0 残留 0 违例、新池 0 旧句柄、活跃作用域/效应恒定、`@delta` 逻辑状态完好且无下一帧销毁后 `is_clean()`。
  - `B-02`（`契约:K-1/K-2/K-3` 与第 7 节估算）：**确认关闭**。`K-1`/`K-2`/`K-3` 均已补齐 A 类命令清单与预期结果、`>= 5` 样本实测单位成本中位数（`K-1: 97.8 ms / 5 样本`、`K-2: 28.5 ms / 6 样本`、`K-3: 23.2 ms / 5 样本 + 1013 s 全量 ci.sh`，见 `evidence/d1/unit-costs.txt`）、自包含 `E-01` 证据（`evidence/d1/exp-e01-cascade.txt`）并清理草稿 `exp-cascade-dot.txt`；第 7 节估算 `C = 8` 与各里程碑步划分已显式由上述实测单位成本推导并标明假设与下一次核对点，硬预算与估算清晰分离。
- **四条件核验**：
  1. **无未反驳阻塞问题**：**通过**——`B-01`、`B-02` 均经实证关闭，无新增阻塞问题（新增 1 条实现提醒 `N-04` 不阻塞）。
  2. **核心目标契约齐全且残余容忍一致**：**通过**——核心目标 1–3 分别由 `K-1`–`K-3` 覆盖，字段齐全，残余容忍 `0` 与 Task「价值判断」一致；`R-01..R-07` 均写明确立方式。
  3. **每份契约真实切片运行、单位成本与估算**：**通过**——三份契约均有真实切片计数与 `>= 5` 样本实测中位单位成本；未验证项列为 `R-03..R-05`；第 7 节估算引用实测数字并标明假设，与硬预算分开。
  4. **风险消除方式、立项期义务退休与首里程碑竖切**：**通过**——`R-01`、`R-02` 及 `D-04` 换池机制已以实证退休/验证，`R-03..R-05` 写明消除里程碑与分支，M-01 为端到端同构竖切片。
- **补充核验**：核对 `.github/workflows/ci.yml#L92` 与 `scripts/test-native-hosts.sh`，确认远端 Android API 35 作业执行 `BASIS_ANDROID=required bash scripts/ci.sh` 会贯通执行 `scripts/test-native-hosts.sh` 末尾追加的 `scripts/test-ui-native.sh`；`git status --porcelain` 确认仓库源码与 `.deps/*` 零污染。
