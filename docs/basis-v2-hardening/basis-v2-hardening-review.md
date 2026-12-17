# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-03 | M-02 落地 R-06 焦点修正上发时，注意 BasisUIHost.m/BasisUIHost.java 中 dispatchTextInputFocus 仅入队且依赖 activeInstance > 0、未触发 autoFlushInteractiveEvents 自动调度；工作者应确认 onApplyFrame 内 activeInstance 有效及实时宿主刷新时机。 | note | |
| N-02 | d0 | note | M-01 | BasisUIHostInstrumentedTest 既有切根测试均在 finally 恢复 ROOT_SHOWCASE；R-02 新增 mountDefaultRoot 仪器测试须同样在 finally 恢复 ROOT_SHOWCASE，防止同进程 JUnit 乱序污染后续测试。 | note | |
| N-03 | d0 | note | D-05 | docs/ui-v2/run.md L120 仍记录先 cp ui_native.c 再跑 build-android-ui.sh；R-03 改为默认重建并新增 --custom-root 后，该手工 cp 步骤不再有效，建议顺带更新文档说明（范围外/非阻塞）。 | note | |

## 立项 d0 评审结论：通过

- **核验对象**：[basis-v2-hardening-task.md](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/basis-v2-hardening-task.md)、[basis-v2-hardening.md](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/basis-v2-hardening.md)、[retro.md](file:///Users/draco/Work/fluxionlab/basis/basis-v2-hardening/docs/basis-v2-hardening/retro.md) 及 `evidence/d0/` 三份证据文件。
- **独立源码与命令核验**：
  - 核实 `.github/workflows/ci.yml` L31 当前锁定 `@delta` 为 `fdbb1a366ce3d6f0c14a609d1eaed7fb3daeab03`，且 `.deps/delta` 目标提交 `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e` 已在 `origin/main` 可公开检出。
  - 独立复跑 `python3 scripts/check-ui-facade.py`（`ui_values=17 ui_types=33 ui_methods=359 builders=10 blueprints=5 leaked=0 ignore_hits=0 unknown=0`）、`python3 scripts/check-ui-facade.py --self-test-mutations`（`mutations_rejected=10`）与 `python3 scripts/check-ui-jni.py` + `clang -std=c11 -Wall -Wextra -Werror -Wswitch-enum`（`methods=36 callbacks=4 failed=0 unknown=0`），与 `evidence/d0/baseline-slice.txt` 一致。
  - 核实 `D-01`：`attach_pointer_handler` 是全部非画布指针监听入口（`Container`/`Button`/`ScrollView`/`TextField`/`VirtualList`），三份黄金蓝图无非画布 `on_pointer` 调用，复用 `SetBoxStyle` offset `+52` 为 `flags`（`BOX_STYLE_FLAG_POINTER_EVENTS=1`）对既有黄金零破坏。
  - 核实 `D-02`、`D-03`、`D-04`、`D-05`、`D-06` 所引源码位置与技术主张均真实存在且自洽：`UiApp::reconnect` 已原生接收 `keyboard_inset?` 与 `font_scale?`；`dispatchTextInputFocus` 不受 `_applyingDownlinkFrame` 门控且 `UiApp::flush` 在调用 `submit` 前已拷贝清空 `queued_events`；双端 `captureLiveSnapshot` 在隔离子树返回 `_lastFocused`/`lastFocused` 保证 Q-03 19 步黄金兼容；`src/ui/builders.mbt` 与 `src/ui/canvas.mbt` 确缺 `R-07` 所列 7 个 `bind_*` 方法（`359 -> 366`）；`BasisUIHostInstrumentedTest` 既有切根用例均在 `finally` 恢复 `ROOT_SHOWCASE`。
- **评审条件逐条判定**：
  1. 阻塞问题：`0` 项（记入 `3` 项非阻塞 `note`：`N-01..N-03`）。
  2. 验收契约与编号要求：`K-1`、`K-2`、`K-3` 逐一覆盖核心目标 1–3，字段齐全，残余容忍均为 `0`（与 Task 价值判断一致），`R-01..R-12` 均已写明确立方式。
  3. 真实切片与估算：三份契约均在真实切片上运行过并给出计数与实测单位成本（含 `check-ui-facade.py` 5 样本中位 `0.032s` 与同仓 Q-04 历史实测），`C = 6` 标明依据与下一次核对点（`M-02` 结束 / `c3`），硬预算（`0 美元`、无外部真机/付费签名）与估算分开。
  4. 风险与竖切：`R-02`（立项期义务）已在 `d0` 实证退休；`R-01`、`R-03`、`R-04` 均写明消除方式与预决分支；`M-01` 为真实竖切片且开启草稿 PR 尽早验证远端 Android API 35 CI。
- **结论**：**通过**。状态头更新为 `status: 实现中`、`next-step: M-01 / Step 1`，已初始化验收记录 `basis-v2-hardening-acceptance.md`。
