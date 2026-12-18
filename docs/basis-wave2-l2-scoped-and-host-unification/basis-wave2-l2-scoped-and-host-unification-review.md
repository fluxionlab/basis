# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| L-01 | d0 | note | D-02 | scripts/build-ios-ui.sh 复制 --assets-dir 时若 item.is_dir()，对以 _ 开头的目录段需检查全部路径段（含末段），避免在 BasisUI.app/assets/ 内创建空的被忽略目录。 | note | |
| L-02 | d0 | note | D-03 | src/ui/virtual_list.mbt 迁移 update_ops/queries 至 VirtualListState 时，需核对既有单测在全量 rebuild（原 FenwickIndex::from_heights/MaxWidthTree::from_widths 清零计数器）后的计数断言；且通用路径混合批次遇到非法 Reorder 时应保持 accepted 未被部分修改并置 cursor_in_sync=false。 | note | |
| L-03 | d0 | note | D-06 | platforms/shared/basis_ui_host.c:2311-2314 中 utf16_to_ascii_or_utf8_alloc 返回 0 时目前执行 continue；若孤立 UTF-16 代理项返回 0，应转入失败分支（更新 image_loaded_request_id、置 image_load_state=-1、递增 image_load_fail_count 并上行 IMAGE_FAILED），避免请求永久挂起。 | note | |
| L-04 | d0 | note | M-01 | 风险 R-02（仓外多包在 src/ui/ 引入 @headless 后无缝构建）需在 M-02 引入 @headless 并重跑 scripts/test-external-app.sh 后才算彻底退休；M-01 仅验证四上游桥接通路，M-01 验收时建议保留 R-02 开放至 M-02 退休。 | note | |

## d0 独立评审结论（首次立项的评审）：通过

### 评审四条件核验结果

1. **阻塞问题（概念 6）**：**满足**（0 条 `blocking` 项；登记 4 条 `note` 项 `L-01..L-04` 供工作者与验收者关注，不阻塞立项通过）。
   - 已独立源码核验全部 6 条核心决定（`D-01..D-06`）与四上游权威提交（`delta` `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`、`layout` `4639a577273d97fd9635fa73a875f631819d268f`、`locus` `51ecabf64e1aa16a222e028e22092f531191ebab`、`headless` `c0b970aba56d39059986fb3fc1bf9ca65e6ab001`）：
     - `D-01`：`scripts/test-host-failures.sh:6-22` 确仅导出 `DELTA_DIR`/`LAYOUT_DIR`/`LOCUS_DIR`；`ensure-deps.sh` 前端探测 `dirname "$DELTA_DIR"` 与 `../../.deps/$name` 加 `ci.sh` 导出 `HEADLESS_DIR` 可在本地 hub 与 GitHub Actions 下零改动兼容锁定脚本。
     - `D-02`：核对 `scripts/build-ui-root.sh`、`scripts/build-android-ui.sh:289-301`、`scripts/build-ios-ui.sh:275-286` 与 `scripts/test-external-app.sh`，相对路径解析与隐藏/元数据过滤规则一致（见 `L-01`）。
     - `D-03`：核对 `headless/src/fenwick/fenwick.mbt:187-213,557-580` 与 `src/ui/virtual_list.mbt`，`index_at_offset` 与原 `lower_bound(off).min(n - 1)` 等价、`set_size -> Bool` 与 `validate_reorder_info` 签名一致（见 `L-02`）。
     - `D-04`：核对 `.deps/locus/src/pkg.generated.mbti:63,202` 与 `display_list/wire_decode.mbt:1181-1185`，`validate_frame_view` 导出及 `WireError::LengthMismatch(expected~, actual~)` 反转映射准确。
     - `D-05`：核对 `.deps/layout/src/geom/ids.mbt:197-222`、`src/ui/{canvas,core,virtual_host}.mbt` 及 `.deps/delta/src/core/scoped.mbt:80-160`，`from_pool_index`/`to_pool_index` 与按需 `ScopedAction`/`ScopedCallback`/`ScopedCell` 设计可保门面零泄漏与计数语义不变。
     - `D-06`：核对 Android `BasisUIHost.java`/`BasisUIViews.java`、iOS `BasisUITextParagraph.m`/`BasisUIHost.m`/`BasisUIViews.m` 及 C11 `basis_ui_host.c`，5 项宿主缺陷定位与方案准确，Android 测试正则规则（`scripts/build-android-ui.sh:448,491`）已纳入约束（见 `L-03`）。
2. **契约齐全与阻塞性全称要求确立方式**：**满足**。核心目标 1、2、3 分别对应 A 类契约 `K-01`、`K-02`、`K-03`，字段齐全，残余容忍均为 0 与 Task「价值判断」一致；12 条编号要求（含全称红线 `R-12`）均有明确立方式与「量反映不了的完成条件」。
3. **切片运行、单位成本与估算/硬预算分离**：**满足**。`K-01` 已在真实切片上运行（`check-ui-facade.py` + `--self-test-mutations` 0.09s 17 变异全拒，`moon test` 76/76 3.14s）；`K-02` 已独立复核私有路径扫描 0 命中，Android SDK 缺失部分列为风险 `R-05`；`K-03` 已核验 `gh auth status`，PR 触发按硬资源约束推迟至 `M-04`；`C=6` 估算与假设和并发槽位硬约束分离清晰。
4. **风险清单与首个竖切里程碑**：**满足**。`R-01..R-06` 均有消除方式与分支，立项期义务 `R-06` 已用上游源码核验退休；`M-01` 为端到端四上游竖切片，通过完整 `bash scripts/ci.sh`（含锁定 `test-host-failures.sh` 与 `test-external-app.sh`）验证基础接线与打包闭环（`R-02` 最终退休时机见 `L-04`）。

- **结论**：`通过`。更新状态头 `status: 实现中`、`next-step: M-01-S1`，并写入验收记录初始「下一步要达成的结果」。
