# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-03 | 区分 SetCanvasA11yNodes.actionsMask 位掩码(1/2/4/8)与 UplinkKind::CanvasA11yAction 动作码(1=Activate,2=Increment,3=Decrement,4=Delete)：src/ui_wire/types.mbt:475-501、wire.js:1155、replay.js:370 严格限定上行 action 为 1..4，实现 host.triggerCanvasA11yAction、键盘语义与 Inspector 按钮时须完成位掩码到动作码的映射，避免 Delete 误发 8 被拒绝。 | note | |
| N-02 | d0 | note | D-02 | CanvasView 默认 pointer_events 命中与目标坐标：src/ui/canvas.mbt 默认 pointer_events=false 且 host.js:170 defaultPointerEventsForKind 暂不含 ViewKind.CanvasView；实现同步仲裁时须允许非隔离态 CanvasView 接收指针、兼容子 <canvas> 作为 ev.target 时消除 visualScale 的坐标换算，并同步更新 test-web-ui.sh:2025 旧占位断言。 | note | |
| N-03 | d0 | note | D-01 | 避免 ES Module 顶层循环初始化 TDZ 并覆盖内置 DrawImageCanvas：若 wire.js 校验 SetCanvasFrame 调用 locus_canvas.js，建议由 locus_canvas.js 自包含 LCDS 常量供 wire.js 单向导入；此外 src/ui_demos/media_forms_demo.mbt:115 已有内置 DrawImageCanvas（RGBA8/PNG/source_rect/radii），M-01 可一并纳入验证。 | note | |
| N-04 | d0 | note | D-05 | M-02 仓外全特性工程的只读构建与 --watch HMR 解耦：先在 chmod -R a-w 锁定状态下完成零写入构建与像素/交互验收，再按需解锁目标 .mbt 或使用可写副本执行 --watch 热编辑与 HMR 重放，避免只读权限阻断测试脚本写入 V2 源码。 | note | |

## d=0 首次立项评审结论

- **结论**：**`通过`**（`design-round: 0/3`，状态头已推进至 `status: 实现中`、`next-step: M-01.S1`）。
- **四项评审条件核验**：
  1. **无未反驳阻塞问题（概念 6）**：逐条核验 `D-01..D-06`、`R-01..R-06`、`C-01..C-03`、`R1..R9` 与 `M-01..M-03`，并亲自对照 `platforms/shared/basis_ui_canvas.{h,c}`、`.deps/locus/src/display_list/wire_encode.mbt`、`src/ui/canvas.mbt`、`src/ui_wire/types.mbt`、`platforms/web_ui/{wire,host,text_measurer,replay,inspector,main}.js`、`tools/basis_tool/src/{web_preview.mbt,web_server_stub.c}`、`scripts/{ci,test-ui-native,test-native-hosts,test-host-failures,test-external-app,test-web-ui}.sh` 与 `.github/workflows/ci.yml`，确认 `tools/basis_tool` 动态服务 `platforms/web_ui/*.js`、`test-host-failures.sh` 在 Phase 1 边界提前失败不影响 `test-ui-native.sh` 尾部接线、GitHub Actions 三平台作业均预装 Node 22、`src/README.mbt.md -> ../README.mbt.md` 相对软链完好、基线 `check-ui-facade.py` 与四只读上游 SHA 全部一致。阻塞问题 `0` 项；登记 `N-01..N-04` 四项非阻塞注意事项供实现与验收参考。
  2. **契约与全称要求完备**：全部 3 条核心目标对应 `C-01`、`C-02`、`C-03`，字段齐全，`残余容忍 = 0` 与 Task 价值判断一致；全称阻塞要求 `R1`、`R2`、`R8` 均具备可执行外部判定器。
  3. **真实切片运行与估算分离**：`C-01`（8 帧真实 `"LCDS"` v1 载荷与 17/17 权威 opcode 人口，中位 `0.0022ms`）、`C-02`（`--c11-only` `14s` + 模拟 `ui_native` 环境 `test-web-ui.sh` `25/25` `27s`）、`C-03`（三后端 `33/33` + `check-ui-facade.py` 正负向 `17/17` `~6s`）均有真实运行输出（`evidence/d0/*`）；未验证项入风险 `R-03..R-06`；`C = 5` 引用 `docs/web-preview-devtools-and-replay/retro.md` 实测单位成本并与 `$0` 硬预算分开列明。
  4. **风险与首里程碑竖切**：`R-01..R-06` 均有明确消除方式与分支，立项期返工义务风险 `R-01`、`R-02` 已以最小实验退休；`M-01` 为覆盖持久背板、17/17 `"LCDS"` 指令、同步指针仲裁、虚拟无障碍、Inspector、`Backing Lost` 与真实 Chrome CDP 对抗验收的端到端竖切片，并首先退休最高风险 `R-03`、`R-04`。
