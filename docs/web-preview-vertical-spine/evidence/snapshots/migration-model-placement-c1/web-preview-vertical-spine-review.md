# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-01 / D-02 | --custom <mbt-file> <fn-name> 模式在 --watch 热重编时，须在检测到原单文件指纹变化后先同步更新临时包装目录内的 src/custom_root/（含重跑 validate-custom-root 0 非注释 ignore( 校验与 gen-custom-root-pkg 自动导入生成）再执行增量 moon build，防止编译旧副本或绕过单文件门面约束。 | note | |
| N-02 | d0 | note | D-03 / C-02 | ① wire.js 与 host.js 首版即须完整解码并接纳 src/ui_wire/pkg.generated.mbti 全部 17 个 DownlinkOp（含 Q-03 才完整渲染无障碍节点的 SetCanvasA11yNodes 与 TriggerHaptic），确保内置 selectRoot(0..6) 全部 7 个根（含 nav_canvas_golden_root 与 endurance_composite_root）不因未识别 opcode 拒帧；② SetShapedText 同时作用于 Text 与 Button 两类视图（对齐 basis_ui_host.c:1494），且帧提交须严格遵守先 viewAcquire 新 ID、再 viewRetire 旧 ID、最后 endCandidate；③ ReorderChildren 重排 DOM 子节点时应原地最小移动非聚焦兄弟，避免拆卸含当前聚焦输入框的子树触发意外 blur。 | note | |
| N-03 | d0 | note | C-02 / M-03 | 内置 4 套代表性根（showcase_card_root、list_editor_scale_50k_root、media_forms_root、modal_sheet_interactive_root）不含 ViewKind::NavigationStack；在 M-03 对 src/ui_wire/pkg.generated.mbti 全部 14 类 ViewKind 做结构性人口零未知核验时，须确保仓外只读多包综合工程（及/或内置 selectRoot(3) nav_canvas_golden_root）覆盖并实测断言 NavigationStack 的非栈顶页隔离与左缘返回手势事务。 | note | |

## `d=0` 首次立项评审结论

- **结论**：`通过`
- **独立核验事实与四项评审条件逐条判定**：
  1. **条件 1（设计中没有未反驳的阻塞问题）——成立**：亲自核对了基线提交 `6f549e857ae5c0d97c64eb28f2d52880798d3391`、四个只读上游固定提交（`delta` `7a803b7c`、`layout` `4639a577`、`locus` `51ecabf6`、`headless` `c0b970ab`）、`scripts/basis-tool.sh`、`scripts/check-native-hosts.sh`、`scripts/test-host-failures.sh`、`scripts/build-ios-ui.sh:259-290`、`scripts/check-ui-facade.py`（实跑通过）、`tools/basis_tool/src/*`、`src/ui_wire/pkg.generated.mbti`、`src/ui_native/entry.mbt`、`.deps/layout/src/geom/pkg.generated.mbti`（确认 `ShapedTextId::{from_pool_index, to_pool_index}` 签名）与 `platforms/shared/basis_ui_host.c` / `platforms/ios_ui/BasisUIHost.m` 帧提交及两级隔离状态机。`D-01..D-07` 与 Task 明文约束、Phase 1 锁定红线及 Phase 2 门面规则完全一致，无概念 6 定义的阻塞问题；发现的 3 项实现期边界提醒已记为 `note`（`N-01..N-03`）。
  2. **条件 2（每条核心目标有字段齐全的验收契约，残余容忍一致，阻塞性全称要求写明确立方式）——成立**：核心目标 `1..3` 分别由契约 `C-01..C-03` 覆盖，适用条件/结束依据、结构性人口权威来源、信任基、未知即失败、残余容忍（均为 `0`，与 Task「价值判断」一致）、正负向资格化方式及真实切片运行字段齐全；`R1..R11`（含 `R11` 全称零改动/零漂移/零私有路径/零上游污染要求）均写明了结构性机检确立方式。
  3. **条件 3（每份契约在真实切片上运行过一次，有计数与测得单位成本，圈数估算引用实测并区分硬预算）——成立**：核对 `evidence/d0/e1..e3` 真实实验输出，`C-01` 实测 15 个桥接+HTTP/SSE 探针样本（`passed=15, failed=0, unknown=0`，冷构建 `622–730ms`、增量 `46ms`、7 探针中位 `1.50ms`），`C-02` 实测 8 个根生命周期切片（`passed=8, failed=0, unknown=0`，8 样本中位 `19.51ms`/根），`C-03` 实测 6 项同构与结构子门禁（`passed=6, failed=0, unknown=0`，6 样本中位 `63.5ms`，JS 全量测试 `8511ms`），且记录了交付前基线预期先红计数；跨平台/运行期未验证项已列入 `R-03..R-05`；`C = 7` 估算引用上述数字并标明假设与 `M-01` 核对点，硬预算（`0 美元`、`design-round <= 3`）与估算严格分开。
  4. **条件 4（每条风险有消除方式，立项期义务已退休，首个里程碑为竖切片）——成立**：属于立项期返工检验义务的 `R-01`、`R-02` 已在 `d=0` 经真实代码路径实验 `E1`、`E2` 退休；`R-03..R-05` 分别排入 `M-01..M-03` 并写明消除方式；`M-01`（分 `M-01.S1` 与 `M-01.S2` 两步）打通从只读多包/单文件/内置根 `--target js` 包装构建、`serve-web` HTTP+SSE 热重编到浏览器 ES Module 宿主物化、交互上行与 `dispose` 严格归零的完整端到端竖切片。
