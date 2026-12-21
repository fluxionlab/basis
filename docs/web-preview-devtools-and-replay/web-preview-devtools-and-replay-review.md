# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-01 | main.js 既有 loadBundleScript 在 __BASIS_UI_BRIDGE__ 已存在时会短路返回旧桥接，HMR 热替换前须清除/绕过旧桥接并移除旧 script；同时 Q-01 test-web-ui.sh:2379 对空载荷 reload({}) 断言调用 location.reload()，需对无 ev.data 载荷保持回退或按 shell 语义兼容，确保 Q-01 13/13 与新 HMR 两全。 | note | |
| N-02 | d0 | note | D-02 | wire.js 权威 UplinkKind 共 14 项（11 类可录制 + 3 类排除：ImageLoaded、ImageFailed、CanvasBackingLost；C-01 处「10 类」为笔误），replay.js 须对全部 14 类显式归类以免未知分支失败；若重构截断尾部跳过后续 EnvironmentChanged，截断后应同步当前工具栏模拟环境回 @ui 防状态失步。 | note | |
| N-03 | d0 | note | D-03 | M-02 接入 toolbar.js 后，main.js 既有 window.resize 监听须改为仅重算 fitScale 视觉变换而不覆盖已选机型预设/主题/环境；host.js 缩放坐标还原须同时覆盖 computeLocalPoint 与 NavigationStack/BottomSheet 拖拽使用的 readEventClientPoint/速度计算（offsetX/Y 保持局部坐标不二次缩放）。 | note | |
| N-04 | d0 | note | D-04 | 已核实 src/ui/pkg.generated.mbti 中 Color::rgb/rgba 均为 Int32 参数与 D-04 一致；text_measurer.js:319 将 shaped.width 钳位至 maxWidth，UX Audit 文本溢出检测建议结合 shaped.truncated、Math.max(shaped.width, ...shaped.lineWidths) 与 shaped.height，并覆盖所有含 hasShapedText 或文本输入色彩的活跃节点。 | note | |

---

## d=0 首次立项评审结论

- **评审结论**：**`通过`**（0 项阻塞问题，4 项非阻塞注意事项 `N-01..N-04`）。
- **四项评审条件核验结果**：
  1. **无未反驳阻塞问题（概念 6）**：通过。亲自核对 `tools/basis_tool/src/{web_preview.mbt,web_server_stub.c}`、`platforms/web_ui/{main.js,host.js,wire.js,text_measurer.js,index.html,styles.css}`、`src/ui/pkg.generated.mbti`（确认 `Color::rgb`/`Color::rgba` 均为 `Int32` 签名）及 `scripts/test-web-ui.sh`，`D-01..D-05` 架构边界清晰、无跨里程碑返工冲突、不触碰 Phase 1 锁定文件与 `.mbti`/`.deps/*` 红线。4 项边界提醒已记为 `N-01..N-04`（不阻塞通过）。
  2. **验收契约与编号要求确立方式完整**：通过。三条核心目标分别具备完整的 A 类验收契约（`C-01..C-03`），字段齐全且残余容忍均为 `0`（与 Task 价值判断一致）；全部编号要求 `R1..R9` 均明确确立方式、零取舍。
  3. **真实切片运行、单位成本与估算/硬预算分离**：通过。独立复跑验证基线提交 `d91933e9cf3933e18a303a2b6861616d47db51d6`、四只读上游零脏改动、`python3 scripts/check-ui-facade.py --self-test-mutations`（17/17 负向变异全拒）、`tools/basis_tool` `moon check --target native --deny-warn`、`bash scripts/test-web-ui.sh`（13/13，耗时 22s），以及实时编译 `bundle.js`（无 `import`/`export`、原始二次求值报 `SyntaxError: Identifier '$PanicError' has already been declared`、IIFE 3 次同作用域求值全通过）；`C-01..C-03` 均在 `n=5` 真实切片测得中位单位成本；`C=6` 估算直接引用 `docs/web-preview-vertical-spine/retro.md` 实测单位成本并与硬预算（`$0`）分列。
  4. **风险清单、立项期义务退休与首里程碑竖切**：通过。`R-01..R-05` 均有明确消除方式与分支，属于立项期义务的 `R-01`、`R-02` 已由真实实验退休；`M-01` 为真实竖切片，优先消除最高剩余风险 `R-03`。
- **状态更新**：已通过 `prompt/skill/cycle.mjs` 将状态头置为 `status: 实现中`，`next-step` 置为 `M-01.S1（IIFE bundle 封装、分类 SSE reload、replay.js 录制/折叠/HMR 重放/降级/JSON 轨迹与 M-01 5 项回归）`，并初始化验收记录 `web-preview-devtools-and-replay-acceptance.md`。
