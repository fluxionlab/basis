# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-02 | MOON_CC 零成本垫片仅限作用于生成应用 .c 的 moon build 子壳，切勿透传给 scripts/basis-tool.sh 或 xcodebuild；--custom 模式每次热编译须同步覆写会话工作区中的 src/custom_root/root.mbt 且不修改原始调用方文件。 | note | |
| N-02 | d0 | note | D-03 | 热切并确认 ack.json/dlclose 完成后清理旧版 app_v<k>.dylib 与 assets_v<k>/ 目录以防长时 --watch 占用容器空间；staging 与宿主两端同步拦截不安全 asset:// 路径。 | note | |
| N-03 | d0 | note | D-01 | 在 BasisUI.xcodeproj (-Wall -Wextra -Werror -Wswitch-enum) 下确保 iphoneos (#if TARGET_OS_SIMULATOR == 0) 零未使用符号警告；动态库模式每次 dlopen 新库须独立调用该库自身的 moonbit_init() 一次，不可复用静态全局 dispatch_once。 | note | |
| N-04 | d0 | note | M-04 | 将 scripts/test-ios-preview.sh 接入 macOS 下的 scripts/test-native-hosts.sh 时须通过 scripts/basis-tool.sh 调用工具并确认 scripts/test-host-failures.sh 零回归。 | note | |

## d0 评审结论：通过

- **模型与强度**：Gemini Neon (High)
- **逐条核验四项评审条件**：
  1. **无未反驳阻塞问题（概念 6）**：核对 `D-01`–`D-05` 对应源码与基线实验。确认 `platforms/ios_ui/BasisUIHost.m` 仅调用 `D-01` 所列 16 个 C-ABI 符号；`src/ui_native/entry.mbt` 中 `basis_ui_dispose` 返回 `1` 严格等价于 `is_clean && is_strictly_clean && active_* == 0`；`src/ui/core.mbt` `ImageLoaded` 接受同 `request_id` 的更新尺寸回填（零改 `src/ui/`）；`platforms/shared/basis_text_pool.h` 提供 `basis_text_pool_get` 直接读取 `BasisUICoreTextParagraph`；`scripts/build-ios-ui.sh` 与 `scripts/basis-tool.sh` 零 `python3`/`npm` 依赖；`scripts/test-host-failures.sh` 所有负向用例均在 Phase 1 阶段即截断，与 macOS `scripts/test-native-hosts.sh` 末尾接入 `scripts/test-ios-preview.sh` 无冲突。记入 4 条非阻塞注意事项（`N-01`–`N-04`），无阻塞项。
  2. **验收契约与编号要求完备**：核心目标 1–3 对应契约 `C-01`–`C-03` 字段齐全（适用条件、应有结果、结束依据、人口权威来源、信任基、未知即失败、残余容忍均为 `0` 与 Task 一致、资格化方式与真实切片运行），编号要求 1–7 均写明确立方式。
  3. **切片运行、单位成本与估算/硬预算分离**：`C-01`–`C-03` 均附真实切片运行计数与单位成本（证据 `evidence/d0/exp1_dylib_build_and_sim_dlopen.txt` 与 `exp3_baseline_and_container.txt`，并经本轮独立运行 `check-ui-facade.py` 与四上游 git 锚点核验通过），未验证部分归入 `R-03`–`R-06`；第 7 节 `C=9` 明确区分实测成本与假设，并与 4 项用户硬预算分离。
  4. **风险消除方式与竖切片**：立项期义务风险 `R-01`、`R-02` 已由真实 Simulator 与编译器实验退休；`R-03`–`R-06` 均有明确消除里程碑与回退分支；`M-01` 为端到端竖切片（分 `M-01-S1`、`M-01-S2` 两步），优先退休最高残余风险 `R-03`、`R-04`。
- **结论**：**通过**。状态头更新为 `status: 实现中`，`next-step` 指向 `M-01-S1`，预期与预计投入已写入验收记录。
