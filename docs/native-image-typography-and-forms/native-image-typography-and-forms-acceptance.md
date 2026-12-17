# 验收记录：`native-image-typography-and-forms`

## 未闭合缺陷

无（首次立项评审刚通过，尚未进入实现圈）。

## 根因与范围

无（首次立项评审刚通过，尚未出现实现缺陷或验证缺口）。

## 下一步要达成的结果

**当前里程碑与步**：`M-01` / `M-01-S1`（协议、核心层、内存图像/排版/表单/裁剪/避让与 C11 宿主端到端闭环）

### 须成立的不变量与覆盖范围

1. **内存图像注册/注销与下行生命周期（`REQ-01`、`D-01`）**：
   - `src/ui/` 公开 `ImageHandle`、`ImageData`（`Png`/`Rgba8`）及 `ViewCtx`/`UiApp` 的图像注册与注销接口（严禁 `_raw` 后缀或禁用词）；`ViewCtx` 侧注册在所属 `OwnerScope` 清理时自动注销，`UiApp` 侧注册在 `dispose()` 时全部回收，`active_registered_image_count()` 与 `UiCore::is_clean()` 归零。
   - `src/ui_wire/` 与 `platforms/shared/basis_ui_wire.{h,c}` 完整编解码并严格校验 `RegisterImage`（Phase 1）与 `UnregisterImage`（Phase 3），含 `FLAG_FULL_SYNC` 存活图像升序重发与正/负向边界校验。
2. **三类无网络图像加载与画布 `DrawImage`（`REQ-02`、`REQ-03`、`D-02`、`D-03`）**：
   - C11 宿主支持 `asset://<relative_path>`（拒绝路径穿越）、`file:///<abs_path>` 与 `memory://<id>`（含 PNG 与 RGBA8）解码，真实上发 `IMAGE_LOADED` 回填非零逻辑尺寸驱动重排，无效/不存在/非支持 scheme（含 `http://`/`https://`）真实上发 `IMAGE_FAILED` 且零网络访问；注销后释放底层资源并在 Release 与 ASan/UBSan 均保持 `clean=1`、`rss_stable=1`。
   - `src/ui/canvas_raster.mbt` 与 `platforms/shared/basis_ui_canvas.c` 完整支持 `@locus.RenderOp::DrawImage`（含 `image_id`、`dest_rect`、`source_rect`、`fit`、`radii`、当前变换/裁剪/透明度/脏区），四端对账中 `VirtualMobileHost` 与 C11 均能回读非空白预期像素且几何采样一致，`basis_ui_canvas.c` 保持纯 ISO C11 零外部库依赖。
3. **Day-1 文本排版与 `basis_ui_shape` 扩展（`REQ-05`、`D-05`、`R-02`）**：
   - `TextBuilder` 支持 `font_weight`、`bind_font_weight`（`on_cleanup` 释放）、`text_align`、`max_lines`、`ellipsis`；`basis_ui_shape`、`BasisUiCallbacks::measure`、`UiNative.onMeasure` 同步传入 `(font_weight, text_align, max_lines, ellipsis)`。
   - 切换任一排版属性均准确失效 `@layout.MeasureCache` 触发重测，默认参数下与基线测量结果 100% 比特一致，且粗体增宽与 `max_lines` 截断高度在三后端与 C11 生效。
4. **Day-1 表单输入、普通 `scroll_view` 键盘避让与容器圆角裁剪（`REQ-06`、`REQ-07`、`REQ-08`、`D-06`、`D-07`、`D-08`）**：
   - 保持单一 `TextFieldBuilder`；扩展 `AutofillKind`（补齐 `Username`/`Password`/`Email`）、`KeyboardType`、`ReturnKeyType`、`secure`、`autocorrect`（默认 `false`）与 `on_submit`（回调槽位在 `on_cleanup` 置空并计入 `active_callback_slot_count()` 与 `is_clean()`）；上行 `TEXT_INPUT_SUBMIT` 与向后兼容 `SetTextInputProps` 在三后端与 C11 完整闭环。
   - 普通 `scroll_view`（非 `virtual_list`）在内部输入框获焦且 `keyboard_inset` 抬起遮挡焦点框时自动滚动入可见安全区，并在键盘收起或失焦后恢复 `content_height` 与合法偏移（即使本帧无其它布局脏标记也生效），不干扰 `virtual_list`。
   - `ContainerBuilder::clips_to_bounds(Bool)` 默认 `false`（零黄金字节变化），显式 `true` 时在协议与 C11 宿主状态生效。
5. **共享业务根与零退化红线（`REQ-09`、`REQ-10`、`D-09`、`R-01`）**：
   - 新增 `src/ui_demos/media_forms_demo.mbt`（零非注释 `ignore(`）并接入 `BASIS_UI_ROOT_MEDIA_FORMS = 5` 与 `check-ui-facade.py` 必查蓝图。
   - 双端 `onMeasure`/`basis_ui_shape`/新 opcode 枚举完成最小编译适配，使 `bash scripts/test-ui-native.sh`（含 C11 Release/ASan/UBSan、3 套黄金 `exact_match=1`、JNI 严格编译与校验、现有 25 项 iOS XCTest）全绿通过。
   - Phase 1 锁定文件与 `.deps/{delta,layout,locus}` 及队列文档改动数均为 `0`。

### 完成条件与下一圈预期（供 `c1` 验收者二元核对）

- **预期 1（核心与 C11 闭环 + 退休 `R-01`/`R-02`）**：`bash scripts/update-mbti.sh` 零漂移、`python3 scripts/check-ui-facade.py && python3 scripts/check-ui-facade.py --self-test-mutations` 退出 `0`（`leaked=0 ignore_hits=0 unknown=0`）、三后端（`native`/`js`/`wasm-gc`）`moon check --deny-warn` 与 `test-moon.sh` 全绿（含内存图像/排版/表单/避让/裁剪/DrawImage 回归测试）。
- **预期 2（原生 ABI/JNI/黄金/既有 iOS 零退化）**：`bash scripts/test-ui-native.sh` 退出 `0`，C11 Release 与 ASan/UBSan 均 `clean=1`、`rss_stable=1` 且包含 `media_forms` 端到端与 `DrawImage` 像素断言；三套既有黄金轨迹（`spine_v1`、`list_editor_v1`、`nav_canvas_v1`）在 C11 与 iOS 均 `exact_match=1`；`check-ui-abi.py`、`check-ui-jni.py` 与现有 25 项 iOS XCTest 全绿。
- **预期 3（进度与提交落盘）**：闭合 `G-01..G-07`（`remaining-gates(down)` 降至 `11`），退休 `R-01`、`R-02`，`git diff --name-only 283ee35...HEAD` 零 Phase 1 锁定文件改动，`.deps/*` 干净，检查点提交已推送至 `origin native-image-typography-and-forms` 且 `M-01` 标 `待审`。
- **预计投入**：工作者单步约 `25–40 min`（验收者干净克隆增量核验约 `5–8 min`）。

## 门禁

- **当前应红（尚未实现）**：`M-01` 新增功能断言（`G-01..G-06`：内存图像注册/注销、C11 三源加载与 `DrawImage` 像素回读、排版属性重测与测量生效、表单新属性/`on_submit`、普通 `scroll_view` 键盘避让、`clips_to_bounds`）。
- **本步完成应绿**：
  - `bash scripts/update-mbti.sh`（零未提交 `.mbti` 漂移）
  - `python3 scripts/check-ui-facade.py && python3 scripts/check-ui-facade.py --self-test-mutations`
  - `moon check --deny-warn --target native ./src/...` 及 `js`/`wasm-gc` 同构包
  - `bash scripts/test-moon.sh`（`native`/`js`/`wasm-gc` 覆盖 `./src/ui_wire ./src/ui ./src/ui_demos ./src/ui_native`）
  - `bash scripts/test-ui-native.sh`（含 `check-ui-abi.py`、C11 Release + ASan/UBSan、3 套黄金 `exact_match=1`、`check-ui-jni.py` + `bridge_ui.c` Clang strict 编译、iOS 既有 25 项 XCTest）
  - `git diff --name-only 283ee35...HEAD` 零 Phase 1 锁定文件改动、`.deps/{delta,layout,locus}` `git status --porcelain` 为空
- **不得退化**：Phase 1 锁定文件零改动、3 套既有黄金轨迹 `exact_match=1`、`src/ui/` 门面零泄漏与 0 `ignore(`、既有 64 项 MoonBit 测试与 25 项 iOS XCTest 全绿、200 轮长稳 `clean=1`。

## 工作者提案

- **检查点提交**：`b52f54ad9268cb0d86308979e2cc076c8349f439`（分支 `native-image-typography-and-forms`，已推送至 `origin`）。
- **本步完成了什么**：
  1. **协议与门面层（`src/ui_wire/`、`src/ui/`、`scripts/check-ui-facade.py`、`.mbti`）**：
     - 在 `src/ui_wire/` 落地 `BOX_STYLE_FLAG_CLIPS_TO_BOUNDS = 2`（`MASK = 3`）、`TEXT_INPUT_FLAG_SECURE = 16`、`TEXT_INPUT_FLAG_AUTOCORRECT = 32`（`MASK = 63`）、`AutofillKind::{Username, Password, Email}`、`KeyboardType`（`0..5`）、`ReturnKeyType`（`0..5`）、`WireImageFormat::{Rgba8=1, Png=2}`、`DownlinkOp::RegisterImage`（opcode `16`，Phase 1）、`DownlinkOp::UnregisterImage`（opcode `17`，Phase 3）、`UplinkKind::TextInputSubmit`（code `14`，32B）与文本排版元数据编解码，并补全正/负向边界单元测试（`src/ui_wire/wire_test.mbt`）。
     - 在 `src/ui/` 公开 `ImageHandle`（私有字段，零 `_raw`）、`ImageData::{Png, Rgba8}`、`FontWeight`、`TextAlign`，新增 `ViewCtx`/`UiApp` 图像注册与注销 API（`OwnerScope` 自动清理、`dispose()` 全回收、`FLAG_FULL_SYNC` 存活图像升序重发）、纯 MoonBit 私有 PNG+zlib/DEFLATE 解码器（`src/ui/png_decode.mbt`）、`ContainerBuilder::clips_to_bounds(Bool)`（默认 `false`）、`TextBuilder::{font_weight, bind_font_weight, text_align, max_lines(Int32), ellipsis}`（`N-03`）、单一 `TextFieldBuilder::{secure, keyboard_type, return_key_type, autocorrect, on_submit}`（`on_cleanup` 置空计入 `active_callback_slot_count`/`is_clean`）及普通 `scroll_view` 聚焦输入框键盘避让（含 `!need_layout && plain_scroll_kb_dirty` 快路径，`D-08`/`N-04`）。
     - 在 `src/ui/canvas_raster.mbt` 与 `src/ui/virtual_host.mbt` 实现 `@locus.RenderOp::DrawImage` 光栅化（`Fill`/`Contain`/`Cover`/`ScaleDown`/`None`、`source_rect`、圆角半径、当前变换/裁剪/透明度/脏区）与内存图像解码表，并新增 `src/ui/media_forms_test.mbt` 完整覆盖 `G-01..G-07`。
     - 运行 `bash scripts/update-mbti.sh` 更新 `.mbti`，按 `N-03` 同步更新 `scripts/check-ui-facade.py`（`FontWeight`/`ImageData`/`TextAlign` 纳入 `UI_ENUM_TYPES`，`src/ui_demos/media_forms_demo.mbt` 纳入必查蓝图）。
  2. **共享业务根与 C-ABI 导出（`src/ui_demos/media_forms_demo.mbt`、`src/ui_native/`）**：
     - 新增零非注释 `ignore(` 的共享业务根 `media_forms_root`（`BASIS_UI_ROOT_MEDIA_FORMS = 5`）及统计项 `BASIS_UI_STAT_ACTIVE_REGISTERED_IMAGES = 28`。
     - 扩展 `basis_ui_shape` 与 `BasisUiCallbacks::measure` 传入 `(font_weight, text_align, max_lines, ellipsis)`，保持 `moonbit_init=1 exports=10 callbacks=7` 与全量 `#borrow` 边界。
  3. **C11 共享层与双端最小编译适配（`platforms/shared/`、`platforms/ios_ui/`、`platforms/android_ui/`、`scripts/check-ui-jni.py`）**：
     - `platforms/shared/basis_ui_wire.{h,c}` 与 `platforms/shared/basis_ui_canvas.{h,c}` 保持纯 ISO C11 零外部依赖（`N-02`），以 `basis_ui_image_resolver_fn` 回调支持 `BASIS_LOCUS_OP_DRAW_IMAGE` 光栅化与 `VirtualMobileHost` 像素对齐。
     - `platforms/shared/basis_ui_host.{h,c}` 实现纯 ISO C11 PNG/DEFLATE 解码器、内存图像表、`asset://`（拒绝路径穿越）/`file:///`/`memory://` 图像加载与无效/`https://` 零网络 `IMAGE_FAILED`、`basis_ui_host_enqueue_text_input_submit` 及排版测量对账；`platforms/shared/basis_ui_roundtrip.c` 新增 `test_m01_media_forms_end_to_end()` 端到端验证内存/资源/文件/非法图像、真实 `Article.png`（`288x96`）回填重排、`DrawImage` 像素回读、排版、表单 `on_submit` 与动态卸载 RC 清零、普通 `scroll_view` 键盘避让、圆角裁剪及重连恢复。
     - 完成 `platforms/ios_ui/{BasisUIHost.m,BasisUIHostTests.m}`、`platforms/android_ui/{UiNative.java,BasisUIHost.java,bridge_ui.c,BasisUIHostInstrumentedTest.java}` 与 `scripts/check-ui-jni.py` 最小编译与负向边界适配（`SetBoxStyle` 未知位由 `2` 更新为 `4`）。
- **实际投入**：约 `35 min`（实现、联调与全量门禁验证）。
- **对照预期的完成情况**：
  - **预期 1（核心与 C11 闭环 + 退休 `R-01`/`R-02`）**：已自测通过 —— `bash scripts/update-mbti.sh` 零漂移，`moon fmt --check ./src README.mbt.md` 通过，`python3 scripts/check-ui-facade.py && python3 scripts/check-ui-facade.py --self-test-mutations` 退出 `0`（`mutations_rejected=17 ui_values=17 ui_types=37 ui_methods=405 builders=10 blueprints=6 leaked=0 ignore_hits=0 unknown=0`），`moon check --deny-warn` 与 `bash scripts/test-moon.sh` 三后端全绿（`native` 201/201、`js` 197/197、`wasm-gc` 197/197）。证据：`evidence/cycle-1/facade-check.txt`、`evidence/cycle-1/moon-all-targets.txt`。
  - **预期 2（原生 ABI/JNI/黄金/既有 iOS 零退化）**：已自测通过 —— `bash scripts/test-ui-native.sh` 退出 `0`：`ui_native ABI passed: moonbit_init=1 exports=10 callbacks=7`、C11 Release 与 ASan/UBSan 均 `clean=1 rss_stable=1`、三套黄金（`spine_v1`/`list_editor_v1`/`nav_canvas_v1`）在 C11 与 iOS 均 `exact_match=1`、`UI JNI verified: methods=41 callbacks=5`、iOS `iphoneos` + `iphonesimulator` 25/25 XCTest 全绿（`weak_remaining=0 clean=1`）。证据：`evidence/cycle-1/test-ui-native.txt`。
  - **预期 3（进度与提交落盘）**：`M-01` 已标 `待审`（未标 `已完成`）；`git diff --name-only 283ee35...HEAD` 零 Phase 1 锁定文件改动，`.deps/{delta,layout,locus}` 均 0 dirty，检查点已推送。证据：`evidence/cycle-1/boundary-check.txt`。
- **进度量的本步值及来源**：提请验收者独立核验 `G-01..G-07` 闭合与 `R-01`/`R-02` 退休；按当前门禁清单自测 `remaining-gates(down)` 为 `11`（自 `18` 闭合 `G-01..G-07`）。
- **下一步提案及理由**：待 `c1` 验收者独立复验通过 `M-01` 后，推进至 `M-02` / `M-02-S1`（iOS UIKit / CoreText / ImageIO / CoreGraphics 完整实现与 XCTest 实测，闭合 `G-08..G-12` 并退休 `R-03`，同时遵守 `N-01` 异步派发不支持 scheme 的 `IMAGE_FAILED`）。
- **复评或换量提案**：无。当前决定、契约、进度量与估算 `C = 6` 均与实测吻合。
- **向主 agent 提过的问题及得到的回答**：无。
