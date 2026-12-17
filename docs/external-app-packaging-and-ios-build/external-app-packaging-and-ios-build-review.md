# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| B-01 | d0 | blocking | D-05（scripts/test-external-app.sh 仓外目录与 scripts/test-ui-native.sh 调用链） | scripts/ci.sh:15、scripts/test-native-hosts.sh:7 与 scripts/test-ui-native.sh:17 均已将 TMPDIR 覆写为 $PWD/_build/...（basis 仓内子目录）；按 D-05 从 scripts/test-ui-native.sh 末尾调用 scripts/test-external-app.sh 并执行 mktemp -d "${TMPDIR:-/tmp}/basis-ext-e2e.XXXXXX"，CI 下外部多包工程实际会落在 basis/_build/hosts/ui_native/tmp/ 仓内，与 REQ-07 及核心目标 1/3「完全位于 basis 仓库外」明文约束冲突，导致仓外验证不真实（或加仓外断言后在 CI 必败）。同类检查范围：ci.sh / test-native-hosts.sh / test-ui-native.sh / test-external-app.sh 的 TMPDIR 传递链。 | closed | d1: 修：已修订 D-05、M-03 与 K-3，在 ci.sh/test-native-hosts.sh/test-ui-native.sh 覆写 TMPDIR 前保留仓外 BASIS_EXTERNAL_TMPDIR，并在 test-external-app.sh 用 Path.resolve()+relative_to() 强制解析仓外目录与硬断言防重叠（已于 evidence/d1/exp-d1-b01-tmpdir.txt 实测污染 TMPDIR 回退 /private/tmp 及显式仓内目录非零拒止） |
| N-01 | d0 | note | D-01（证据归属与薄包装 #borrow 注解） | D-01 第 48 行将 check-ui-abi.py 与 basis_ui_roundtrip 输出归到 exp-e01c-readonly-wrapper.txt，实际位于 exp-e01-external-mod.txt（exp-e01c 验证了只读外仓 moon build 与 nm 20 符号全集；独立核验 R-01 仍成立）。独立实验验证 moonc v1.0.0-rc2 下薄包装转发 basis_ui_enqueue_event 有无 #borrow(event) 生成 C 代码一致，仍建议生成模板显式标注 #borrow(event) 以遵循项目 FFI 规范。 | note | |
| N-02 | d0 | note | M-03/M-04 风险退休归属与 D-02 参数列表 | R-05 同时列在 M-03（仅含本机命令）与 M-04 的退休风险中，建议统一如 M-01/R-03 模式在 M-03 仅推草稿 PR 早期验证、在 M-04 远端 API 35 全绿后退休；另 D-02 第 1 条参数列表可补齐正文已引用的 [--expect-asset <uri>]。 | note | |
| B-02 | d0 | blocking | 契约:K-1（命令清单与 REQ-02 确立方式） | REQ-02（承重：核心目标 1）明文要求同时保留 scripts/build-ui-root.sh --custom 与 scripts/test-ios-ui.sh --custom-root 向后兼容；但 scripts/test-ui-native.sh 仅以默认 Showcase 模式（custom_root=0）运行 scripts/test-ios-ui.sh，契约 K-1 与 M-01..M-04 验收命令均未覆盖 scripts/test-ios-ui.sh --custom-root 分支（BasisUICustomRootTests + TEST_RUNNER_BASIS_CUSTOM_EXPECT_*），导致承重需求 REQ-02 有一半无契约或里程碑验证命令，违反评审条件 2 与固定约束 1。 | closed | d1: 修：已修订 K-1 命令清单、G-02 与 M-01 验收命令，纳入 macOS scripts/test-ios-ui.sh --custom-root 回归校验并完成真实切片运行（evidence/d1/exp-d1-b02-ios-custom-root.txt，26s，sdks=2 moonbit_init=1 tests=1 failed=0 unknown=0） |
| B-03 | d1 | blocking | D-05（第 1 条要求修改 scripts/ci.sh 与 scripts/test-native-hosts.sh） | d1 修订在 D-05 第 1 条新增要求修改 scripts/ci.sh 与 scripts/test-native-hosts.sh 以保留 BASIS_EXTERNAL_TMPDIR，直接超出 Task 价值判断·范围判定（第 355 行：改动边界严格限定在所列 18 处，不含 scripts/ci.sh 与 scripts/test-native-hosts.sh）及队列文档 docs/basis-v3/basis-v3.md 第 192 行边界约束，与固定约束 1/5（用户明确的范围不放宽）冲突；若进入实现期，工作者要么越界改动两文件导致 M-03/M-04 验收拒收，要么偏离冻结决定 D-05 触发复评。同类检查范围：设计文档全部 D-01..D-05 与 M-01..M-04 拟改动文件清单（除 scripts/ci.sh 与 scripts/test-native-hosts.sh 外其余 18 项均在边界内）；且仅在边界内的 scripts/test-ui-native.sh 保留 BASIS_EXTERNAL_TMPDIR 并在 scripts/test-external-app.sh 中检测仓内 TMPDIR 时回退 RUNNER_TEMP 或系统 /tmp 加仓外硬断言即可在不改动两越界文件前提下完整满足 REQ-07 与 B-01。 | closed | d2: 修：已修订 D-05 移除对范围外 scripts/ci.sh 与 scripts/test-native-hosts.sh 的任何改动，仅在边界内 scripts/test-ui-native.sh 保留仓外 BASIS_EXTERNAL_TMPDIR，并在 scripts/test-external-app.sh 按序回退 TMPDIR -> RUNNER_TEMP -> /tmp 且硬断言仓外无重叠 |

## d0 首次立项评审结论：需要修订

### 评审条件逐条核验
1. **无未反驳的阻塞问题**：**未满足**——发现 2 项阻塞问题（`B-01`、`B-02`）与 2 项注意事项（`N-01`、`N-02`）：
   - `B-01`（`D-05`）：亲自核查源码确认 `scripts/ci.sh:15`、`scripts/test-native-hosts.sh:7` 与 `scripts/test-ui-native.sh:17` 均将 `TMPDIR` 覆写为 `$PWD/_build/...`（`basis` 仓内子目录）。按 `D-05` 从 `scripts/test-ui-native.sh` 末尾调用 `scripts/test-external-app.sh` 并使用 `mktemp -d "${TMPDIR:-/tmp}/basis-ext-e2e.XXXXXX"`，CI 下外部工程实际落在仓内，违反 `REQ-07` 与核心目标 1/3「完全位于 `basis` 仓库外」的明文约束。
   - `B-02`（`契约:K-1` / `REQ-02`）：`REQ-02`（承重：核心目标 1）明文要求保留 `scripts/build-ui-root.sh --custom` 与 `scripts/test-ios-ui.sh --custom-root` 两者的向后兼容；但 `scripts/test-ui-native.sh` 仅以默认 Showcase 模式（`custom_root=0`）调用 `scripts/test-ios-ui.sh`，`K-1` 及 `M-01..M-04` 验收命令均遗漏 `scripts/test-ios-ui.sh --custom-root` 分支。
2. **核心目标契约与承重/全称编号要求确立**：**部分未满足**（因 `B-02` 遗漏 `REQ-02` 的 `scripts/test-ios-ui.sh --custom-root` 校验命令；其余契约字段齐全，残余容忍均为 `0` 与 Task 一致，全称要求 `REQ-09` 已在 `K-3` 写明确立方式）。
3. **真实切片运行、单位成本、估算与硬预算分离**：**已满足**（核验 `exp-e01`、`exp-e01c`、`exp-e02`、`exp-e03` 实测切片输出与基线源码一致；单位成本与 Q-02 实测一致，估算 `C=6` 与硬预算 `0 美元` 分列）。
4. **风险清单、立项期义务退休与首里程碑竖切**：**已满足**（`R-01` 经负向 DCE 与只读仓外薄包装实验有效退休，`R-02..R-06` 均有消除方式，独立验证 `moonc v1.0.0-rc2` 薄转发 `basis_ui_enqueue_event` C 代码生成与 `src/ui_native` 一致，`M-01` 为真实端到端竖切片）。

### 结论与状态头更新
- **结论**：`需要修订`（已将 `design-round` 推进为 `1/3`，保持 `status: 立项中`）。
- **要求**：主 agent 存 `snapshot design-d1` 后，关闭 `B-01`（明确 `ci.sh`/`test-native-hosts.sh`/`test-ui-native.sh` 保留仓外临时目录或在 `scripts/test-external-app.sh` 强制解析并断言外部工程真实路径严格位于 `basis` 仓外）与 `B-02`（在 `K-1` 及 `M-01`/`M-02` 补齐 `scripts/test-ios-ui.sh --custom-root` 回归校验），再重新提交独立评审。


## d1 首次立项评审结论：需要修订

### 上一轮 `open` 项核验（`diff design-d1`）
- **`B-01`（`closed` 成立）**：已核验 `D-05` 第 2 条与实测输出 `evidence/d1/exp-d1-b01-tmpdir.txt`——在污染 `TMPDIR="$PWD/_build/hosts/ui_native/tmp"` 下回退至 `/private/tmp/basis-ext-e2e.*`，显式仓内 `BASIS_EXTERNAL_TMPDIR` 立即非零拒止，仓外创建与防重叠硬断言本身成立。**但** `d1` 修订同时在 `D-05` 第 1 条新增要求修改 `scripts/ci.sh` 与 `scripts/test-native-hosts.sh`，引入新的范围越界阻塞项 `B-03`。
- **`B-02`（`closed` 成立）**：已核验 `K-1` 命令清单第 3 条、`G-02`、`M-01` 验收命令及真实切片输出 `evidence/d1/exp-d1-b02-ios-custom-root.txt`（26s，`sdks=2 moonbit_init=1 tests=1 failed=0 unknown=0`，`BASIS_UI_IOS_CUSTOM_ROOT ... reconnect=1 label_matched=1 clean=1`），`REQ-02` 双路径（`--custom` C11 与 `test-ios-ui.sh --custom-root`）已完整覆盖。

### 评审条件逐条核验
1. **无未反驳的阻塞问题**：**未满足**——存在 1 项新增阻塞问题 `B-03`：
   - `B-03`（`D-05` 第 1 条）：逐项对照设计文档全量拟改动文件清单与 Task「价值判断 · 范围判定」（第 355 行）及队列文档 `docs/basis-v3/basis-v3.md` 第 192 行，发现 `scripts/ci.sh` 与 `scripts/test-native-hosts.sh` 不在用户明文限定的改动边界内（其余 18 项均在边界内），与固定约束 1/5（用户明确的范围不放宽）直接冲突。仅在边界内的 `scripts/test-ui-native.sh` 覆写 `TMPDIR` 前保留仓外 `BASIS_EXTERNAL_TMPDIR`，并由 `scripts/test-external-app.sh` 按 `BASIS_EXTERNAL_TMPDIR` → 非仓内 `TMPDIR` → 非仓内 `RUNNER_TEMP` → 系统 `/tmp` 优先级解析加 `Path.resolve()` + `relative_to()` 仓外硬断言，即可在不修改 `scripts/ci.sh` 与 `scripts/test-native-hosts.sh` 的前提下完整满足 `REQ-07` 与 `B-01`。
2. **核心目标契约与承重/全称编号要求确立**：**已满足**（`B-02` 已闭合；`K-1..K-3` 字段齐全、残余容忍均为 `0`、`REQ-01..REQ-10` 均有确立方式）。
3. **真实切片运行、单位成本、估算与硬预算分离**：**已满足**（4 组切片 + `d1` 2 组新实验均已核验；单位成本、估算 `C=6` 与硬预算 `0 美元` 清晰分列）。
4. **风险清单、立项期义务退休与首里程碑竖切**：**已满足**（`R-01` 已退休，`R-02..R-06` 均有消除方式，`M-01` 为真实竖切片）。

### 结论与状态头更新
- **结论**：`需要修订`（已将 `design-round` 推进为 `2/3`，保持 `status: 立项中`）。
- **要求**：主 agent 存 `snapshot design-d2` 后，修订 `D-05` 第 1 条移除对范围外文件 `scripts/ci.sh` 与 `scripts/test-native-hosts.sh` 的修改要求（仅保留边界内 `scripts/test-ui-native.sh` 与 `scripts/test-external-app.sh` 的仓外路径解析与硬断言），关闭 `B-03` 后重提首次立项评审。


## d2 首次立项评审结论：通过

### 上一轮 `open` 项核验（`diff design-d2`）
- **`B-03`（`closed` 成立）**：已核验 `diff design-d2`——`D-05` 已明确严禁修改范围外的 `scripts/ci.sh` 与 `scripts/test-native-hosts.sh`，仅在范围边界内的 `scripts/test-ui-native.sh` 覆写 `TMPDIR` 前保留仓外 `BASIS_EXTERNAL_TMPDIR`，并在 `scripts/test-external-app.sh` 中按仓外优先级（有效仓外 `BASIS_EXTERNAL_TMPDIR` / `$TMPDIR` / `$RUNNER_TEMP` / 系统 `/tmp`）解析并执行 `Path.resolve()` + `relative_to()` 仓外防重叠硬断言。逐项对照全设计拟改动文件清单与 Task 第 355 行范围判定，全部在边界内，无越界改动。

### 评审条件逐条核验
1. **无未反驳的阻塞问题**：**已满足**（`B-01`、`B-02`、`B-03` 全部已核验闭合，`ledger list open` 为空；`N-01`、`N-02` 为注意事项，不阻塞通过）。
2. **核心目标契约与承重/全称编号要求确立**：**已满足**（`K-1..K-3` 字段齐全、残余容忍均为 `0` 与 Task 一致，承重及全称要求 `REQ-01..REQ-10` 均有可执行确立方式）。
3. **真实切片运行、单位成本、估算与硬预算分离**：**已满足**（`d0` 4 组切片 + `d1` 2 组实验均已核验；估算 `C=6` 使用实测单位成本并标明假设，硬预算 `0 美元` 单列）。
4. **风险清单、立项期义务退休与首里程碑竖切**：**已满足**（`R-01` 已实测退休，`R-02..R-06` 均有消除方式与归属里程碑，`M-01` 为真实端到端竖切片）。

### 结论与状态头更新
- **结论**：`通过`（四个通过条件全部成立）。
- **状态头更新**：已通过 `cycle.mjs` 设置 `status: 实现中`、`next-step: M-01-S1`，并在 `external-app-packaging-and-ios-build-acceptance.md` 写入 `M-01-S1` 的完成条件、可二元判定预期与预计投入。
