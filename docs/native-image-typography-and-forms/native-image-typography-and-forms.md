```text
status: 已完成
design-round: 0/3
cycle: 4/6
current-milestone: M-04
milestones: 4/4
risks: 5/5
progress: remaining-gates(down): 18, 11, 6, 5, 0
reentries: 0
next-step: 全部里程碑与终验已完成
```

# 设计文档：`native-image-typography-and-forms`

## 1. 背景与基线

### 1.1 仓库与工具链基线

- **工作目录**：`/Users/draco/Work/fluxionlab/basis/native-image-typography-and-forms`（隔离 worktree，分支 `native-image-typography-and-forms`，自 `main` 切出）
- **基线 Git Revision**：`283ee357f113cc51e112f8f57b8be5c56eb46dc7`（工作树干净，不含未提交产品改动）
- **工具链版本**：`moon 0.1.20261207 (454d7df 2026-12-07)`、`node v26.13.0`、`Python 3.15.2`、`Xcode 27.2 (27B52)`
- **上游只读依赖**：`.deps/delta` -> `/Users/draco/Work/fluxionlab/delta`、`.deps/layout` -> `/Users/draco/Work/fluxionlab/layout/main`、`.deps/locus` -> `/Users/draco/Work/fluxionlab/locus/main`（全部干净只读，已核实 `@layout.TextStyle` 含 `font_weight()`/`max_lines()` 不含 `text_align`/`ellipsis`；`@locus.RenderOp::DrawImage` 已有完整 wire v1 152 字节定长编码）
- **基线切片实测证据（`docs/native-image-typography-and-forms/evidence/d0/`）**：
  - `slice_facade_jni.txt`（`<1s`）：`UI facade check passed: ui_values=17 ui_types=33 ui_methods=369 builders=10 blueprints=5 leaked=0 ignore_hits=0 unknown=0`；`--self-test-mutations` `mutations_rejected=17`；`check-ui-jni.py syntax=ok`。
  - `slice_moon_ui.txt`（`3s`）：`src/ui_wire`、`src/ui`、`src/ui_native` native 测试 `Total tests: 64, passed: 64, failed: 0`。
  - `slice_c11_and_ios.txt`（`67s`）：`ui_native ABI passed: moonbit_init=1 exports=10 callbacks=7`；C11 Release & ASan/UBSan 200 轮 `rss_stable=1 clean=1`；三套黄金（`spine_v1` 15 步、`list_editor_v1` 18 步、`nav_canvas_v1` 19 步）四端 C11/iOS `exact_match=1`；`UI JNI verified: methods=40 callbacks=5`；iOS `iphoneos` + `iphonesimulator` 25/25 XCTest `Passed`、`BASIS_UI_IOS_ENDURANCE rounds=200 weak_remaining=0 clean=1`。

### 1.2 现状缺口核实（源码证据）

1. **原生图片加载与画布 `DrawImage`**：`platforms/ios_ui/BasisUIViews.m:395-416` 与 `platforms/android_ui/.../BasisUIViews.java:666-687` 收到 `SET_IMAGE` 后从未启动后台解码，也未上发 `IMAGE_LOADED`/`IMAGE_FAILED`，且未加载态与 `tint` 语义不一致（iOS 未加载时画实色块、加载后未着色；Android 未加载时不画、加载后用 `SRC_IN` 着色）。`src/ui/canvas_raster.mbt:738`、`platforms/shared/basis_ui_canvas.c:2194`、`platforms/ios_ui/BasisUIViews.m:2960` 与 `platforms/android_ui/bridge_ui.c:1366` + `BasisUIViews.java:3206` 对 `DrawImage` 均为空实现。
2. **iOS CoreText 硬换行与代理对**：`platforms/ios_ui/BasisUITextParagraph.m:113-169` 未在 `CTTypesetter` 折行前按 `\n`/`\r\n`/`U+2028`/`U+2029` 分段，且极窄回退使用 `segLen = 1` 硬切单个 UTF-16 码元。
3. **Day-1 文本/表单/裁剪/键盘避让**：`TextBuilder` 缺 `font_weight`/`bind_font_weight`/`text_align`/`max_lines`/`ellipsis`，`basis_ui_shape` 仅传 `(text, font_size, has_max_width, max_width)`；`TextFieldBuilder` 缺 `secure`/`keyboard_type`/`return_key_type`/`on_submit`/`autocorrect`，`AutofillKind` 仅 `None`/`OneTimeCode`；`ContainerBuilder` 缺 `clips_to_bounds`；普通 `scroll_view` 遇 `keyboard_inset` 遮挡焦点输入框时不自动滚动。
4. **既有黄金 demos 无冲突核实**：`src/ui_demos/showcase.mbt:68` 与 `list_editor_demo.mbt:220` 使用 `avatar://...`；`nav_canvas_demo.mbt:284-292` 中 `text_field` 是 `scroll_view` 兄弟而非后代；`list_editor_demo.mbt` 中输入框位于 `virtual_list`（`has_custom_content_size == true`）。黄金回放均启用 `deterministicMeasure = YES`。

## 2. 目标与完成定义

### 2.1 核心目标与编号要求映射

| 要求 | 承重目标 | 确立方式 | 对应门禁 |
|---|---|---|---|
| `REQ-01` | 核心目标 1 | 三后端 MoonBit 测试 + `check-ui-facade.py` + C11/iOS/Android 内存图像注册/注销与 `is_clean()` 零泄漏验证 | `G-01`, `G-02`, `G-08`, `G-13` |
| `REQ-02` | 核心目标 1 | C11/iOS/Android 实测 `asset://`、`file://`、`memory://` 异步解码回填尺寸触发重排与 `on_loaded`、无效路径触发 `on_failed`、双端统一未加载态与 `tint` 绘制 | `G-02`, `G-08`, `G-13` |
| `REQ-03` | 核心目标 1 | `canvas_raster.mbt`、C11 `basis_ui_canvas.c`、iOS CoreGraphics、Android Canvas 四端实测 `DrawImage` 像素回读非空且符合预期 | `G-03`, `G-09`, `G-14` |
| `REQ-04` | 核心目标 2 | iOS XCTest 实测 `"A\nB\n"`（及 `\r\n`/`U+2028`/`U+2029`）在 `hasMaxWidth=YES/NO` 下 `lineCount==3` 与三行累加高度，以及极窄宽 Emoji 零代理对裂口 | `G-10` |
| `REQ-05` | 核心目标 3 | 三后端 + C11 + iOS XCTest + Android API 35 实测 `font_weight`/`bind_font_weight` 粗体宽度、`text_align` 居中/右对齐、`max_lines=2` 截断高度与 `ellipsis` | `G-04`, `G-11`, `G-15` |
| `REQ-06` | 核心目标 3 | 三后端 + C11 + iOS XCTest + Android API 35 实测单 `TextFieldBuilder` 的 `secure`/`keyboard_type`/`return_key_type`/`autocorrect`/`AutofillKind(Username/Password/Email)`/`on_submit` 及卸载零 RC 回调残留 | `G-05`, `G-12`, `G-16` |
| `REQ-07` | 核心目标 3 | 三后端 + C11 + iOS + Android 实测普通 `scroll_view` 内获焦输入框遇 `keyboard_inset` 遮挡自动滚入可见安全区（不干扰 `virtual_list`） | `G-05`, `G-12`, `G-16` |
| `REQ-08` | 核心目标 3 | 三后端 + C11 + iOS + Android 实测 `ContainerBuilder::clips_to_bounds(true)` 圆角裁剪子视图像素与默认 `false` 零退化 | `G-06`, `G-12`, `G-16` |
| `REQ-09` | 核心目标 3 | 三套黄金轨迹四端 `exact_match=1` + `check-ui-facade.py`（含负向变异）+ `check-ui-abi.py` + `check-ui-jni.py` + `update-mbti.sh` 零漂移 | `G-07`, `G-17` |
| `REQ-10` | 核心目标 3 | `git diff --name-only 283ee35...HEAD` 验证 Phase 1 锁定文件改动数为 `0`、`.deps/{delta,layout,locus}` `git status --porcelain` 均为空、未改动队列文档 | `G-17`, `G-18` |
| `REQ-11` | 核心目标 3 | 本机 7/7 `bash scripts/ci.sh` 全绿 + 合并最新 `origin/main` + GitHub Actions 三平台（含 API 35 模拟器）全绿 + `gh pr merge --merge` 合入 `main` + `origin/main` 干净克隆终验 | `G-17`, `G-18` |

### 2.2 完成定义

全部 3 份验收契约（`K-01`、`K-02`、`K-03`）通过、全部 18 项二元门禁（`G-01..G-18`）闭合（`remaining-gates(down) == 0`）、全部 5 项风险（`R-01..R-05`）退休、全部 4 个里程碑（`M-01..M-04`）状态为 `已完成`，且由独立验收者在 `origin/main` 干净克隆上完成最终核验。

## 3. 决定登记

### D-01：MoonBit 内存图像注册 API 与下行图像生命周期协议

- **结论**：
  - 在 `src/ui/` 新增公开值类型 `ImageHandle`（不透明结构体，`priv id : Int32`，提供 `invalid()`、`is_valid()`、`image_id()`、`uri()` 返回 `"memory://\{id}"`、`locus_image_id()` 返回 `@locus.ImageId::from_raw(id)`）与公开枚举 `ImageData`（`Png(Bytes)`、`Rgba8(width~ : Int32, height~ : Int32, pixels~ : Bytes)`），严禁任何 `_raw` 后缀。
  - 在 `ViewCtx` 与 `UiApp` 提供 `register_image(ImageData) -> ImageHandle`、`register_png_image(Bytes) -> ImageHandle`、`register_rgba8_image(Int32, Int32, Bytes) -> ImageHandle`、`unregister_image(ImageHandle) -> Bool`，并在 `UiApp` 提供 `active_registered_image_count() -> Int32`（`src/ui_native/abi.h` 新增 `BASIS_UI_STAT_ACTIVE_REGISTERED_IMAGES = 28`）。
  - `ctx.register_*` 绑定当前 `ctx.scope()` 的 `on_cleanup` 自动注销（显式 `unregister_image` 幂等提前释放）；`app.register_*` 绑定根生命周期并在 `app.dispose()` 清理；`UiCore::is_clean()` 校验 `dispose` 后 `registered_images.is_empty()`。
  - `src/ui_wire/` 与 `platforms/shared/basis_ui_wire.{h,c}` 新增两条向后兼容 DownlinkOp：`BASIS_UI_OP_REGISTER_IMAGE = 16`（Phase 1，在 `SetImage`/`SetCanvasFrame` 之前，8 字节对齐承载 `image_id`/`format(1=RGBA8,2=PNG)`/`width`/`height`/`byte_len`/`payload`）与 `BASIS_UI_OP_UNREGISTER_IMAGE = 17`（Phase 3，定长 16 字节，在 `DestroyView` 之后）；`FLAG_FULL_SYNC` 重连时按 `image_id` 升序重发所有存活图像。
- **理由**：经由下行帧流传递使四端宿主（`VirtualMobileHost`、C11、iOS、Android）共享同一确定性生命周期，无需新增跨线程/JNI 二进制推送回调，且对未调用注册 API 的既有三套黄金轨迹产生 `0` 额外字节。
- **证据位置**：`src/ui_wire/types.mbt`、`platforms/shared/basis_ui_wire.h`、`scripts/check-ui-facade.py:669-679`。
- **被否替代方案**：新增 `basis_ui_register_image` C-ABI 同步回调（会导致 `VirtualMobileHost` 与 C11/iOS/Android 分叉且 `reconnect` 需额外同步路径）。
- **返工后果**：若图像句柄或线协议格式有误，需同步改动 `src/ui_wire`、`src/ui` 与三个原生宿主解码器。

### D-02：三类无网络图片异步加载、上行事件与双端统一绘制语义

- **结论**：
  - 仅支持三类无网络耦合来源：① `asset://<relative_path>`（拒绝空路径、前导 `/` 或 `..` 路径穿越；iOS 查 `assetBundle` 默认 `NSBundle.mainBundle`，Android 查 `AssetManager`，C11 查可配置资产目录默认 `platforms/shared/assets`）；② `file://<abs_path>`（要求 `file:///` 绝对路径且文件存在）；③ `memory://<id>`（查宿主 `RegisterImage` 图像表）。其他 scheme（含 `http://`/`https://`）零网络访问直接触发 `IMAGE_FAILED`。
  - iOS（`dispatch_queue_t` + `ImageIO`/`CGImageSource`）与 Android（单/有界 `ExecutorService` + `BitmapFactory`）均在后台线程解码，回主线程校验 `hostGen`、宿主未销毁、视图仍存活且 `requestId` 一致后缓存并应用图片、上发 `BASIS_UI_UPLINK_IMAGE_LOADED`（逻辑宽高；若 `autoFlushInteractiveEvents` 开启则合并触发自动刷帧以立即回填尺寸重排）；失败时清除旧图并上发 `BASIS_UI_UPLINK_IMAGE_FAILED`（若 `autoFlushInteractiveEvents` 开启则自动刷帧）。
  - 保持既有 `ImageBuilder::on_loaded((Double, Double) -> Unit)` 与 `ImageBuilder::on_failed(() -> Unit)` 命名兼容（不破坏既有 API）；同时提供清晰语义说明。
  - **黄金确定性隔离**：宿主新增 `autoLoadImages` 开关，默认在 `!deterministicMeasure` 时开启、在 `deterministicMeasure == YES` 的黄金回放模式下关闭，杜绝后台异步事件污染三套确定性黄金轨迹。
  - **双端统一绘制语义**：未加载态（`loadedImage == nil` / `loadedBitmap == null`）绝不把 `tint` 误绘为实色方块（仅绘背景/边框）；已加载态当 `tintRGBA` 非零时，iOS 使用 `UIImageRenderingModeAlwaysTemplate` / `CGContextClipToMask` 着色绘制，Android 使用 `PorterDuff.Mode.SRC_IN` 着色绘制，双端语义完全一致。
  - 测试静态资源：`platforms/shared/assets/Article.png` 打包进 `BasisUI.app` Bundle（`platforms/ios_ui/BasisUI.xcodeproj/project.pbxproj`）并置于 `platforms/android_ui/app/src/main/assets/Article.png`，供双端真机测试直接验证 `asset://Article.png`。
- **理由**：彻底消除双端 `ImageView` 未加载态与 `tint` 语义漂移，避免网络依赖与黄金回放竞态，并保障 200 轮高频销毁压测下迟到后台回调零崩溃、零泄漏。
- **证据位置**：`platforms/ios_ui/BasisUIViews.m:395-416`、`platforms/android_ui/.../BasisUIViews.java:666-687`、`src/ui_demos/showcase.mbt:68`。
- **被否替代方案**：主线程同步解码（阻塞 UI 线程）；在 `deterministicMeasure == YES` 时仍启动后台线程（破坏三套黄金确定性）。
- **返工后果**：若生命周期取消守卫不严，200 轮销毁压测会出现野指针、弱引用残留或 JNI 泄漏。

### D-03：`@locus.RenderOp::DrawImage` 四端真实渲染

- **结论**：
  - 扩展 `basis_locus_cmd_t`（`platforms/shared/basis_ui_canvas.h`）增加 `image_id`、`image_fit`、`has_source_rect`、`source_rect`，在 `basis_locus_wire_next_cmd` 完整解码 152 字节 `BASIS_LOCUS_OP_DRAW_IMAGE`。
  - `src/ui/canvas_raster.mbt` 与 `platforms/shared/basis_ui_canvas.c` 使用相同几何映射（处理 `source_rect` 裁剪、`ImageFit` `Fill`/`Contain`/`Cover`/`ScaleDown`/`None`、`dest_rect` 与圆角 `radii` 裁剪、当前 `Transform2D`、`clip`、`dmg_rects`、`opacity`）与最近邻像素中心采样，实现 `SoftwareCanvasBacking` 与 C11 0 像素误差一致；为 `VirtualMobileHost` 的 PNG 内存图像提供最小无依赖 RGBA8 解码支持或在光栅测试中覆盖 RGBA8（C11/iOS/Android 同时覆盖 RGBA8 与 PNG）。
  - iOS `BasisUICanvasView` 通过 `hostSink` 查询 `CGImageRef` 在 CoreGraphics `_backingContext` 翻转 Y 轴正确绘制；Android `bridge_ui.c` 在 `nativeDecodeLocusWire` 打包 `DrawImage` 参数（3 ints + 16 doubles），`CanvasNodeView` 查询 `Bitmap` 用 `Canvas.drawBitmap` 绘制（支持圆角裁剪与 `opacity`）。
- **理由**：复用单一 C11 wire 解码器（`basis_ui_canvas.c`），避免 iOS/Android 重复手写 `@locus` 二进制解析。
- **证据位置**：`platforms/shared/basis_ui_canvas.c:821-839`、`platforms/ios_ui/BasisUIViews.m:2960`、`platforms/android_ui/bridge_ui.c:1366`。
- **被否替代方案**：仅在 iOS/Android 渲染而留空 `canvas_raster.mbt` / `basis_ui_canvas.c`（违反四端一致与 Q-02 明文要求）。
- **返工后果**：`bridge_ui.c` 与 `BasisUIViews.java` 解包步进不一致会导致后续绘制指令错位。

### D-04：iOS CoreText 硬换行分段与字素簇安全窄宽折行

- **结论**：
  - 重构 `platforms/ios_ui/BasisUITextParagraph.m`：在创建 `CTTypesetter` 前按硬换行符（`\r\n` 视为单个 2 码元换行，以及 `\n`、`U+2028`、`U+2029`）切分为硬段落列表，保留末尾空段（例：`"A\nB\n"` -> `["A", "B", ""]`，`lineCount == 3`；`"\n"` -> `["", ""]`，`lineCount == 2`；`""` -> `[""]`，`lineCount == 1`），在 `hasMaxWidth == YES` 与 `NO` 两种模式下均生效。
  - 每个非空硬段在 `hasMaxWidth && maxWidth > 0` 折行时：若 `CTTypesetterSuggestLineBreak` 返回 `<= 0`，调用 `[seg rangeOfComposedCharacterSequenceAtIndex:pos]` 按完整组合字符序列推进；即使返回 `suggested > 0`，亦检查 `pos + suggested` 是否落于组合字符序列内部，若落在内部则扩展至该序列末尾，彻底杜绝代理对/Emoji 簇裂口。
  - 同步支持 `fontWeight`、`textAlign`、`maxLines`、`ellipsis`（见 `D-05`）。
- **理由**：CoreText `CTTypesetter` 不自动按 `\n` 断行且硬切 `1` 个 UTF-16 码元必裂代理对；按硬段预切分 + `rangeOfComposedCharacterSequenceAtIndex:` 与 Android `StaticLayout` 语义精确对齐。
- **证据位置**：`platforms/ios_ui/BasisUITextParagraph.m:113-169`。
- **被否替代方案**：改用 `CTFramesetter`（`CTFramesetter` 在无 `maxWidth` 时难以精确表达单行/多行紧凑测量且末尾空行行为与 `StaticLayout` 有差异）。
- **返工后果**：局部限于 `BasisUITextParagraph.{h,m}` 及调用方。

### D-05：Day-1 文本排版（`font_weight`/`bind_font_weight`/`text_align`/`max_lines`/`ellipsis`）与 `basis_ui_shape` 扩展

- **结论**：
  - 在 `src/ui/` 新增公开枚举 `FontWeight`（`Regular(400)`、`Medium(500)`、`Semibold(600)`、`Bold(700)`）与 `TextAlign`（`Start(0)`、`Center(1)`、`End(2)`）；在 `TextBuilder` 新增 `font_weight(FontWeight)`、`bind_font_weight(() -> FontWeight)`（`EffectHandle` 纳入 `register_view_cleanup` 释放）、`text_align(TextAlign)`、`max_lines(Int)`（`<= 0` 视为不限）、`ellipsis(Bool)`。
  - 在只读 `.deps/layout` 约束下，`font_weight` 与 `max_lines` 直接写入 `@layout.TextStyle` 原生字段；`text_align` 与 `ellipsis` 在非默认（`text_align != Start || ellipsis == true`）时通过 `src/ui_wire/` 共享编码器写入 `TextStyle.font_family` 内部前缀标记（默认 `Start` + `false` 时 `font_family` 保持原始值不变），从而自动纳入 `@layout.MeasureCache` 键值且无需任何全局侧信道状态。
  - 扩展 `basis_ui_shape`、`BasisUiCallbacks::measure`、`UiNative.onMeasure` 与 `BasisUICoreTextParagraphCreate` 传入 4 个新增 `int32_t` 参数：`(font_weight, text_align, max_lines, ellipsis)`。
  - iOS：`[UIFont systemFontOfSize:weight:]`、行上限 `maxLines`、`CTLineCreateTruncatedLine` 尾部 `"\u2026"` 截断、`BasisUICoreTextParagraphDraw` 按视图 `bounds.size.width` 与 `textAlign` 偏移每行 `origin.x`。
  - Android：`Typeface.create(Typeface.DEFAULT, fontWeight, false)`、`StaticLayout.Builder` 设置 `setAlignment` + `setMaxLines` + `setEllipsize(END)`，且 `TextNodeView.onDraw` 在 `layout.getWidth() < getWidth()` 时按 `textAlign` 水平偏移以支持定宽容器居中/右对齐。
  - C11 与 `FourPartyTextPool`：当 `font_weight == 400 && max_lines == 0 && ellipsis == 0` 时测量公式与基线 100% 比特一致（零黄金漂移）；粗体按确定性权重系数增宽、`max_lines > 0` 按行上限截断高度。
- **理由**：严格遵循 `.deps/layout` 只读红线，同时保证 `@layout.MeasureCache` 在任何排版属性变化时自动失效重测，且三套既有黄金测量结果零变化。
- **证据位置**：`.deps/layout/src/text/pkg.generated.mbti:109-130`、`src/ui_native/entry.mbt:1-63`、`platforms/android_ui/.../BasisUIHost.java:960-1012`。
- **被否替代方案**：仅在 `SetShapedText` 下行带样式而不传入 `basis_ui_shape`（违背 Q-02 要求，且会导致粗体宽度与 `max_lines` 截断高度无法参与布局计算）。
- **返工后果**：`basis_ui_shape` 签名变动影响 `entry.mbt`、`abi.h`、`stub.c`、C11、iOS、Android 6 处，需在 `M-01` 一次性同步对齐。

### D-06：Day-1 表单输入属性（单一 `TextFieldBuilder`）与向后兼容协议

- **结论**：
  - 保持单一 `TextFieldBuilder` 类型（覆盖 `text_field` 与 `multiline_text_field`），不新增 Builder 类型。
  - `src/ui_wire/` 扩展 `AutofillKind`（补齐 `Username(2)`、`Password(3)`、`Email(4)`），新增 `KeyboardType`（`Default(0)`、`Email(1)`、`Number(2)`、`Decimal(3)`、`Phone(4)`、`Url(5)`）与 `ReturnKeyType`（`Default(0)`、`Done(1)`、`Go(2)`、`Next(3)`、`Search(4)`、`Send(5)`）。
  - `TextFieldBuilder` 新增 `secure(Bool)`、`keyboard_type(@ui_wire.KeyboardType)`、`return_key_type(@ui_wire.ReturnKeyType)`、`autocorrect(Bool)`（默认 `false`）、`on_submit(() -> Unit)`（回调槽位 `ti.on_submit_slot` 与 `core.text_input_submit_handlers` 必须在 `register_view_cleanup` 置 `None` 移除，并计入 `active_callback_slot_count()` 与 `is_clean()`）。
  - 协议向后兼容：`BASIS_UI_OP_SET_TEXT_INPUT_PROPS` 在 `input_flags` 增加 `SECURE=16`、`AUTOCORRECT=32`（valid mask `63`），将 `keyboard_type | (return_key_type << 8)` 写入原 `reserved0`（offset 44，高 16 位保持 0 校验），默认值产生与基线 100% 相同的 64 字节头部；新增上行事件 `BASIS_UI_UPLINK_TEXT_INPUT_SUBMIT = 14`（定长 32 字节），Android JNI 同步新增 `nativeEnqueueTextInputSubmit` 并更新 `scripts/check-ui-jni.py`。
  - iOS 映射至 `UITextField`/`UITextView` 原生属性并在单行 `textFieldShouldReturn:` 同步快照后上发 `TEXT_INPUT_SUBMIT`；Android 映射至 `EditText` 的 `InputType` + `PasswordTransformationMethod` + `imeOptions` + `autofillHints` 并在单行 `OnEditorActionListener` 同步快照后上发 `TEXT_INPUT_SUBMIT`。
- **理由**：复用既有 `reserved0` 与空闲标志位零开销扩展，保持三套黄金帧字节 100% 不变，并确保 `on_submit` 闭包在 Perceus RC 下零泄漏。
- **证据位置**：`platforms/shared/basis_ui_wire.c:608-663`、`src/ui/text_input.mbt`、`src/ui/core.mbt:644-662`。
- **被否替代方案**：新建 `PasswordFieldBuilder` 或扩大 `SetTextInputProps` 头部字节数（违背单一构建器要求或改动既有帧长度）。
- **返工后果**：需确保 `check-ui-jni.py` 与 `bridge_ui.c` + `UiNative.java` 精确同步。

### D-07：容器圆角裁剪（`ContainerBuilder::clips_to_bounds`）

- **结论**：
  - `BoxVisualState` 新增 `clips_to_bounds : Bool`（默认 `false`）；`ContainerBuilder` 新增 `clips_to_bounds(Bool)`；`BASIS_UI_BOX_STYLE_FLAG_CLIPS_TO_BOUNDS = 2`（valid mask `3`）。默认值 `false` 时标志位为 `0`，三套黄金字节 100% 不变。
  - iOS `BasisUINodeView` 仅对容器类型（`Column`/`Row`/`Stack`/`Box`）同步 `self.clipsToBounds` 与 `self.layer.masksToBounds`（不影响 `ScrollView`/`NavOverlay`/`CanvasView` 既有 `YES`）。
  - Android `NodeView` 对容器类型在 `clipsToBounds == true` 时同时启用 `setClipChildren(true)`、`setClipToPadding(true)`、圆角 `ViewOutlineProvider` + `setClipToOutline(true)`，以及 `dispatchDraw` 中 `canvas.clipPath` 圆角裁剪（确保硬件渲染与软件 `Bitmap` 像素回读测试均严格裁剪）。
- **理由**：双端真实 GPU 裁剪与离屏像素读回一致，且不影响默认阴影外溢。
- **证据位置**：`platforms/shared/basis_ui_wire.c:483-486`、`platforms/ios_ui/BasisUIViews.m:206-214`、`platforms/android_ui/.../BasisUIViews.java:221-228`。
- **被否替代方案**：Android 仅设 `setClipToOutline(true)` 不在 `dispatchDraw` 裁剪（软件 `View.draw(Canvas)` 像素回读会漏裁）。
- **返工后果**：仅限 `NodeView` 样式与绘制路径。

### D-08：普通 `scroll_view` 聚焦输入框键盘自动避让

- **结论**：
  - 仅作用于普通 `scroll_view`（`!ss.has_custom_content_size && ss.vertical_enabled`），严禁干扰 `virtual_list`。
  - 当 `keyboard_inset > 0` 且输入框获焦（焦点新获或 `keyboard_inset` 变化）时，在 `UiApp::flush` 布局完成后通过单次前序遍历计算焦点输入框相对于最近祖先普通 `scroll_view` 内容原点的纵坐标 `tf_rel_y` 与窗口纵坐标 `sv_abs_y`。
  - 计算键盘上方可见底边 `visible_bottom = min(sv_abs_y + sv_h, viewport_h - keyboard_inset)` 与重叠量 `overlap = max(0.0, (sv_abs_y + sv_h) - (viewport_h - keyboard_inset))`：若该普通 `scroll_view` 内存在获焦输入框且 `overlap > 0`，临时将有效 `content_height` 扩展 `+ overlap`（键盘收起或失焦后自动恢复并回夹）；当输入框底边 `sv_abs_y + tf_rel_y - ss.offset_y + tf_h > visible_bottom` 时自动更新 `ss.offset_y` 与 `ss.pending_offset_correction = true` 使其完整进入可见安全区（且不把输入框顶边推出 `sv_abs_y` 之上）。
- **理由**：解决全屏高度 `scroll_view` 底部输入框被软键盘遮挡时普通 `content_height - sv_h` 上限不足的问题，且键盘未弹起或无内部焦点输入时零行为变化。
- **证据位置**：`src/ui/core.mbt:1554-1590`、`src/ui_demos/nav_canvas_demo.mbt:284-292`。
- **被否替代方案**：仅在某单一原生宿主中做私有滚动（导致 MoonBit `ScrollState`、四端行为与 `VirtualMobileHost` 失步）。
- **返工后果**：局部限于 `src/ui/core.mbt` 滚动同步逻辑。

### D-09：共享端到端业务验证根 `BASIS_UI_ROOT_MEDIA_FORMS = 5`

- **结论**：在 `src/ui_demos/media_forms_demo.mbt` 新增零 `ignore(` 的端到端验证根 `media_forms_root` 并接入 `src/ui_native/entry.mbt` 的 `select_root(5)`（`BASIS_UI_ROOT_MEDIA_FORMS = 5`）与 `scripts/check-ui-facade.py` 必查蓝图列表，统一覆盖 `asset://`/`file://`/`memory://` 图像、失效源、画布 `DrawImage`、硬换行/窄宽 Emoji/字重/对齐/`max_lines`/`ellipsis`、登录表单与 `on_submit` 动态卸载、普通 `scroll_view` 键盘避让与圆角容器裁剪，使 `VirtualMobileHost`、C11、iOS、Android 四端共享同一权威入口测试。
- **理由**：避免为 C11/iOS/Android 各自维护割裂的桩根，彻底验证真实 MoonBit -> Wire -> 原生宿主全链路。
- **证据位置**：`src/ui_native/entry.mbt:95-126`、`scripts/check-ui-facade.py:987-993`。
- **被否替代方案**：仅在单侧写纯单元桩测试（无法验证跨 ABI 端到端链路）。
- **返工后果**：零风险，隔离在 `src/ui_demos/`。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 消除方式与分支 | 状态 |
|---|---|---|---|---|
| `R-01` | 协议扩展（`RegisterImage`/`UnregisterImage`、文本排版参数、`SetTextInputProps` 标志位、`clips_to_bounds`、`scroll_view` 避让）是否对既有三套黄金轨迹产生任何字节或计数漂移 | `D-01`, `D-05`, `D-06`, `D-07`, `D-08` | **M-01 已消除（c1 干净克隆实证）**：三套黄金（`spine_v1` 15 步、`list_editor_v1` 18 步、`nav_canvas_v1` 19 步）在 C11 与 iOS 均 `exact_match=1`，详见 `evidence/cycle-1/acceptor-test-ui-native.txt` | 已退休 |
| `R-02` | `@layout.TextStyle.font_family` 内部标记编码 `text_align`/`ellipsis` 能否被 `@layout.MeasureCache` 正确区分并在 `NativeTextMeasurer` 与 `FourPartyTextPool` 零副作用解包 | `D-05` | **M-01 已消除（c1 干净克隆实证）**：`wire_test.mbt`、`media_forms_test.mbt`、`basis_ui_roundtrip.c` 三后端与 C11 均证实默认态零修改、自定义 `font_family` 无损保留且排版变化精准触发重测，详见 `evidence/cycle-1/acceptor-moon-summary.txt` | 已退休 |
| `R-03` | iOS CoreText 硬换行（含末尾空行）与 `CTLineCreateTruncatedLine` + 极窄 Emoji 代理对保护在 Xcode 27.2 / iOS 模拟器上是否与 `StaticLayout` 语义一致，且 `ImageIO` 后台解码在 200 轮高频销毁压测下零强引用/泄漏 | `D-02`, `D-04`, `D-05` | **M-02 已消除（c2 干净克隆实证）**：真实 iOS Simulator XCTest 29/29 全绿（含先红后绿 `red_exit_code=65` 回归、`"A\nB\n"`/`\r\n`/`U+2028`/`U+2029` `lineCount==3` 与三行累加高度、极窄宽单/双/ZWJ 复合 Emoji 零代理对裂口、粗体/居中/右对齐/`max_lines=2` 省略号、PNG/RGBA8 异步解码自动刷帧回填尺寸、CoreGraphics `DrawImage` 10 探针、`BASIS_UI_IOS_ENDURANCE rounds=200 weak_remaining=0 clean=1` 与 200 轮异步 `ImageIO` 零弱引用泄漏），详见 `evidence/cycle-2/acceptor-test-ui-native.txt` | 已退休 |
| `R-04` | 本机缺少 Android SDK/NDK，`BitmapFactory` 后台解码、`Canvas.drawBitmap`、`StaticLayout` 字重/对齐/截断、`EditText` 掩码/`on_submit`、`ClipToOutline` 与 200 轮 JNI 归零需在远端 `ubuntu-24.04` API 35 模拟器实测通过 | `D-02`, `D-03`, `D-05`, `D-06`, `D-07` | **M-04 已消除（c4 远端 API 35 实证）**：根治 `DEF-M04-01`（`105f527`）后，PR #8 远端 `check (ubuntu-24.04, true)`（`run 50099493921` / `job 154487734727`）实测 `Android UI host verification passed: abis=2 moonbit_init=1 unit_tests=7 android_tests=32 golden_reconciled=3 failed=0 unknown=0`、`BASIS_UI_ANDROID_ENDURANCE rounds=200 normal=100 abrupt=100 jni_leaks=0 elapsed_ms=17149 clean=1`、`==> All basis CI gates passed.`，详见 `evidence/cycle-4/acceptor-remote-and-boundary.txt` 与 `evidence/cycle-4/pr8-android-api35-pass.txt` | 已退休 |
| `R-05` | `scripts/check-ui-facade.py` 新增公开类型/方法白名单是否会破坏现有 17 项负向变异资格化测试或引入 `_raw` 命名冲突 | `D-01`, `D-05`, `D-06`, `D-07` | **立项期已退休**：已在 `d0` 逐行核验 `scripts/check-ui-facade.py:669-679, 880-958` 规则（见 `evidence/d0/slice_facade_jni.txt`），所有新增命名（`ImageHandle`、`ImageData::Png/Rgba8`、`register_rgba8_image`、`FontWeight`、`TextAlign` 等）均无 `_raw`/`golden`/`fixture`/`debug_hook`，将在 M-01 同步更新白名单并运行 `--self-test-mutations` | 已退休 |

## 5. 验收契约

所有契约均为 **A 类**，残余容忍严格抄录自 Task「价值判断」：**`0`**；抽样策略：**100% 全量执行**；付费上限：**`0 美元`**。

### K-01（核心目标 1：端到端原生图片解码与画布 `DrawImage`）

- **适用条件与结束依据**：覆盖 `asset://`、`file://`、`memory://`（PNG 与 RGBA8）三类来源及无效路径、`tint` 与未加载态、注销释放与 `is_clean()`、以及 `@locus.RenderOp::DrawImage` 在四端宿主的真实像素输出；全部命令退出 `0` 且无未知项即结束。
- **人口权威来源**：`src/ui/`、`src/ui_wire/`、`src/ui_native/`、`platforms/shared/basis_ui_{wire,canvas,host,roundtrip}.c`、`platforms/ios_ui/`、`platforms/android_ui/` 对应测试集合。
- **信任基**：MoonBit 1.0 编译器与三后端测试运行器、Clang C11 + ASan/UBSan、Xcode iOS Simulator XCTest、GitHub Actions `ubuntu-24.04` Android API 35 模拟器。
- **未知即失败**：`check-ui-facade.py`、`check-ui-abi.py`、`check-ui-jni.py`、XCTest 与 Android 仪器测试发现器均对未识别符号/测试判失败。
- **残余容忍**：`0`。
- **资格化方式**：既有门禁含正/负向断言（含无效路径触发 `IMAGE_FAILED`、注销后加载失败、`--self-test-mutations` 17 项负向变异全拒）。
- **命令清单与预期**：
  1. `bash scripts/test-moon.sh --target native ./src/ui_wire ./src/ui ./src/ui_native`（及 `js`/`wasm-gc` 同构包）：退出 `0`，0 失败。
  2. `bash scripts/test-ui-native.sh --c11-only`：退出 `0`，C11 Release + ASan/UBSan 均 `clean=1`、`rss_stable=1`，含 `DrawImage` 与图片加载断言。
  3. `bash scripts/test-ui-native.sh`（macOS）：退出 `0`，iOS XCTest 全部 `Passed`，含真实 PNG/RGBA8 解码回填尺寸、无效源 `on_failed`、统一 `tint`/未加载态、CoreGraphics `DrawImage` 像素回读与 200 轮 `weak_remaining=0 clean=1`。
  4. 远端 CI `ubuntu-24.04`（`BASIS_ANDROID=required bash scripts/ci.sh`）：退出 `0`，Android API 35 仪器测试含 `BitmapFactory` 真实解码、无效源 `on_failed`、Canvas `DrawImage` 像素回读与 200 轮 `jni_leaks=0 clean=1`。
- **d0 真实切片实测**：`slice_moon_ui.txt`（`64/64 passed`, `0 failed`, `0 unknown`, 耗时 `3s`）；`slice_c11_and_ios.txt`（C11 + ASan/UBSan + JNI + iOS 25/25 XCTest 全部通过, `0 failed`, `0 unknown`, 总耗时 `67s`）。

### K-02（核心目标 2：iOS CoreText 硬换行分段与代理对安全整形）

- **适用条件与结束依据**：覆盖 `platforms/ios_ui/BasisUITextParagraph.m` 在 `hasMaxWidth = YES` 与 `NO` 下对 `\n`、`\r\n`、`U+2028`、`U+2029`（含尾空行）及极窄宽 Emoji 代理对的测量与绘制；命令退出 `0` 且新增测试全部 `Passed` 即结束。
- **人口权威来源**：`platforms/ios_ui/BasisUITextParagraph.m` 及 `platforms/ios_ui/BasisUIHostTests.m` 中对应 XCTest 方法全集。
- **信任基**：Xcode 27.2 CoreText / UIKit 框架与 iOS Simulator XCTest 运行器。
- **未知即失败**：`scripts/test-ios-ui.sh` 核验编译测试列表与运行发现列表完全一致，任一未运行或失败即退出非 `0`。
- **残余容忍**：`0`。
- **资格化方式**：先红后绿回归用例验证修复前 `"A\nB\n"` `lineCount != 3` / 极窄宽 Emoji 代理对裂口失败，修复后全过。
- **命令清单与预期**：
  1. `bash scripts/test-ios-ui.sh`（经 `bash scripts/test-ui-native.sh` 调用）：退出 `0`，所有 CoreText 硬换行与窄宽 Emoji 测试 `Passed`，四方文本池 `clean=1`。
- **d0 真实切片实测**：`slice_c11_and_ios.txt`（iOS 25/25 XCTest `Passed`, `failed=0`, `unknown=0`, iOS 部分耗时约 `40s`）。

### K-03（核心目标 3：Day-1 文本/表单/裁剪/滚动避让、门面/黄金零退化与三平台 CI 合入 `main`）

- **适用条件与结束依据**：覆盖 `TextBuilder`、`TextFieldBuilder`、`ContainerBuilder`、普通 `scroll_view` 键盘避让、三套黄金 `exact_match=1`、门面/ABI/JNI 校验、Phase 1 与 `.deps/*` 零改动及 PR 三平台全绿合入 `main` 后干净克隆终验；全部退出 `0` 即结束。
- **人口权威来源**：仓库全部 `src/**/pkg.generated.mbti`、`src/ui_demos/*.mbt`、`README.mbt.md`、`src/ui_native/ui_native.a`、`platforms/android_ui/{UiNative.java,bridge_ui.c}`、`git diff` 变更文件全集、GitHub Actions 3 个矩阵作业。
- **信任基**：`scripts/ci.sh` 7/7 门禁、`scripts/check-ui-facade.py`（17 项负向变异自检）、`scripts/check-ui-abi.py`、`scripts/check-ui-jni.py`、GitHub Actions 三平台 CI。
- **未知即失败**：三大结构门禁对未白名单符号、未知操作码/事件或未识别测试一律判未知并失败。
- **残余容忍**：`0`。
- **资格化方式**：`python3 scripts/check-ui-facade.py --self-test-mutations` 与三套黄金逐字节对账（含 `check-ui-nav-canvas-golden.py --self-test-mutations`）。
- **命令清单与预期**：
  1. `python3 scripts/check-ui-facade.py && python3 scripts/check-ui-facade.py --self-test-mutations`：退出 `0`，`leaked=0 ignore_hits=0 unknown=0`。
  2. `bash scripts/ci.sh`：退出 `0`，7/7 全绿，`==> All basis CI gates passed.`。
  3. `git diff --name-only 283ee35...HEAD`：0 个 Phase 1 锁定文件改动，`.deps/{delta,layout,locus}` 全干净。
  4. `gh pr checks native-image-typography-and-forms --watch`：`ubuntu-latest`、`macos-latest`、`ubuntu-24.04`（Android API 35）全部 `pass`；合入 `main` 后在 `origin/main` 干净克隆运行 `ensure-deps.sh && bash scripts/ci.sh` 退出 `0`。
- **d0 真实切片实测**：`slice_facade_jni.txt`（`facade_jni_sec=0s`, `mutations_rejected=17`, `leaked=0`, `unknown=0`）；`slice_c11_and_ios.txt`（三套黄金 C11/iOS 均 `exact_match=1`, 总耗时 `67s`）；完整 7/7 `bash scripts/ci.sh` 单位成本引用本仓前置任务 `Q-01` 实测值 `18–22 min`（见 `docs/mobile-interactive-wake-back-and-ci/retro.md:395`）。

## 6. 圈计划

进度量：`remaining-gates(down)`，初值 `18`（18 项二元门禁 `G-01..G-18`），全部闭合即 `0`：
- `G-01`（`M-01`）：`src/ui/` + `src/ui_wire/` 内存图像注册/注销 API（无 `_raw` 命名）与三后端测试通过
- `G-02`（`M-01`）：C11 宿主 `asset://`/`file://`/`memory://` 加载、无效源 `IMAGE_FAILED`、注销释放与 ASan/UBSan `clean=1`
- `G-03`（`M-01`）：`canvas_raster.mbt` 与 C11 `basis_ui_canvas.c` `DrawImage` 像素回读与 0 误差对账通过
- `G-04`（`M-01`）：`TextBuilder`（`font_weight`/`bind_font_weight`/`text_align`/`max_lines`/`ellipsis`）与 `basis_ui_shape` 扩展在三后端 + C11 通过
- `G-05`（`M-01`）：单一 `TextFieldBuilder` 新表单属性/`on_submit` 零 RC 泄漏 + 普通 `scroll_view` 键盘自动避让在三后端 + C11 通过
- `G-06`（`M-01`）：`ContainerBuilder::clips_to_bounds` 在三后端 + C11 通过
- `G-07`（`M-01`）：`check-ui-facade.py`（含负向变异）、`check-ui-abi.py`、`check-ui-jni.py`、`update-mbti.sh` 零漂移且三套黄金 `exact_match=1`
- `G-08`（`M-02`）：iOS `ImageIO`/`UIImage` 异步解码（`asset://`/`file://`/`memory://`）、尺寸回填重排、无效源 `on_failed` 与统一未加载/`tint` 绘制通过 XCTest
- `G-09`（`M-02`）：iOS CoreGraphics `BasisUICanvasView` `DrawImage` 像素回读通过 XCTest
- `G-10`（`M-02`）：iOS `BasisUITextParagraph.m` 硬换行（`\n`/`\r\n`/`U+2028`/`U+2029` 含尾空行，`hasMaxWidth=YES/NO`）与极窄宽 Emoji 零代理对裂口通过 XCTest
- `G-11`（`M-02`）：iOS CoreText 粗体宽度、居中/右对齐、`max_lines=2` 高度截断与省略号通过 XCTest
- `G-12`（`M-02`）：iOS 密码掩码/`keyboardType`/`returnKeyType`/`autofill`/`autocorrect`/`on_submit` 零 RC 残留 + 普通 `scroll_view` 键盘避让 + 圆角容器裁剪像素回读 + 200 轮 `weak_remaining=0 clean=1` 通过 XCTest
- `G-13`（`M-03` + `M-04`）：Android `BitmapFactory` 异步解码（`asset://`/`file://`/`memory://`）、尺寸回填、无效源 `on_failed` 与统一未加载/`tint` 绘制实现并通过 API 35 仪器测试
- `G-14`（`M-03` + `M-04`）：Android `bridge_ui.c` + `CanvasNodeView` `DrawImage` 像素回读实现并通过 API 35 仪器测试
- `G-15`（`M-03` + `M-04`）：Android `StaticLayout` 字重、居中/右对齐、`max_lines=2` 高度截断与省略号实现并通过 API 35 仪器测试
- `G-16`（`M-03` + `M-04`）：Android 密码掩码/`keyboardType`/`returnKeyType`/`autofill`/`autocorrect`/`on_submit` 零 RC 残留 + 普通 `scroll_view` 键盘避让 + 圆角容器裁剪像素回读 + 200 轮 `jni_leaks=0 clean=1` 实现并通过 API 35 仪器测试
- `G-17`（`M-03`）：本机完整 7/7 `bash scripts/ci.sh` 全绿、零 Phase 1/越界修改、草稿 PR 已开启触发远端三平台 CI
- `G-18`（`M-04`）：远端三平台 CI（`ubuntu-latest`、`macos-latest`、`ubuntu-24.04` API 35）全绿、PR 合入 `main`（保留分支）且 `origin/main` 干净克隆 7/7 `bash scripts/ci.sh` 终验通过

### M-01（状态：`已完成`）：竖切协议、核心层、内存图像/排版/表单/裁剪/避让与 C11 宿主端到端闭环

- **可观察结果**：MoonBit 三后端、C-ABI 导出、`canvas_raster.mbt` 与 C11 宿主（Release + ASan/UBSan）完整实现并验证内存图像注册/注销、三源加载、`DrawImage`、文本排版、表单输入与 `on_submit` 零 RC 残留、圆角裁剪、普通 `scroll_view` 键盘避让与共享根 `BASIS_UI_ROOT_MEDIA_FORMS = 5`，既有三套黄金与 25 项 iOS XCTest 保持 100% 绿灯。
- **覆盖要求**：`REQ-01`, `REQ-02`（核心/C11）, `REQ-03`（核心/C11）, `REQ-05`（核心/C11）, `REQ-06`（核心/C11）, `REQ-07`（核心/C11）, `REQ-08`（核心/C11）, `REQ-09`, `REQ-10`。
- **前置里程碑**：无。
- **退休风险**：`R-01`, `R-02`。
- **验收命令**：`bash scripts/update-mbti.sh`（零漂移）、`python3 scripts/check-ui-facade.py --self-test-mutations`、`moon check --deny-warn` 三后端、`bash scripts/test-moon.sh` 三后端（`./src/ui_wire ./src/ui ./src/ui_demos ./src/ui_native`）、`bash scripts/test-ui-native.sh`。
- **进度量与估算圈数**：`remaining-gates(down)` `18 -> 11`（闭合 `G-01..G-07`）；预计 `1–2` 圈。
- **量反映不了的完成条件**：`src/ui_demos/media_forms_demo.mbt` 零 `ignore(`；`git diff` 零 Phase 1 改动；`.deps/*` 干净。
- **初始步划分**：
  - `M-01-S1`：一次性落地 `src/ui_wire/`、`src/ui/`、`src/ui_native/`、`src/ui_demos/media_forms_demo.mbt`、`platforms/shared/basis_ui_{wire,canvas,host,roundtrip}.{h,c}`、双端 `onMeasure`/`basis_ui_shape` 最小编译适配及 `check-ui-{facade,abi,jni}.py` 更新，跑通三后端测试与 `bash scripts/test-ui-native.sh`，推送检查点至 `origin native-image-typography-and-forms`。

### M-02（状态：`已完成`）：iOS UIKit / CoreText / ImageIO / CoreGraphics 完整实现与 XCTest 实测

- **可观察结果**：iOS 真实宿主完整支持 `ImageIO` 异步解码与统一 `tint`/未加载绘制、CoreGraphics `DrawImage`、`BasisUITextParagraph.m` 硬换行分段与极窄宽 Emoji 字素簇保护、CoreText 字重/对齐/`max_lines`/省略号、表单输入全属性与 `on_submit`、圆角容器裁剪及普通 `scroll_view` 键盘避让，并经 iOS Simulator XCTest 像素与 200 轮零泄漏实测通过。
- **覆盖要求**：`REQ-01`（iOS）, `REQ-02`（iOS）, `REQ-03`（iOS）, `REQ-04`, `REQ-05`（iOS）, `REQ-06`（iOS）, `REQ-07`（iOS）, `REQ-08`（iOS）, `REQ-09`, `REQ-10`。
- **前置里程碑**：`M-01`。
- **退休风险**：`R-03`。
- **验收命令**：`bash scripts/test-ui-native.sh`（含 `iphoneos` + `iphonesimulator` + 全部新增 XCTest + 3 套黄金 `exact_match=1` + 200 轮 `weak_remaining=0 clean=1`）。
- **进度量与估算圈数**：`remaining-gates(down)` `11 -> 6`（闭合 `G-08..G-12`）；预计 `1` 圈。
- **量反映不了的完成条件**：`Article.png` 正确打入 `BasisUI.app` Bundle；所有新增 XCTest 不依赖手动 `tickInstance` 绕过异步回调验证且覆盖先红后绿。
- **初始步划分**：
  - `M-02-S1`：实现 `BasisUITextParagraph.{h,m}`、`BasisUIHost.{h,m}`、`BasisUIViews.{h,m}`、`BasisUI.xcodeproj/project.pbxproj` 与 `BasisUIHostTests.m` 全部新增测试，跑通 `bash scripts/test-ui-native.sh` 并推送检查点。

### M-03（状态：`已完成`）：Android Views / StaticLayout / BitmapFactory / Canvas / JNI 完整实现、本地 7/7 CI 与草稿 PR

- **可观察结果**：Android 宿主与 JNI 完整实现三源 `BitmapFactory` 异步解码与统一绘制、Canvas `DrawImage`、`StaticLayout` 排版属性、`EditText` 表单与 `on_submit`、圆角容器裁剪（硬件 `ClipToOutline` + 软件 `dispatchDraw`）及全量 API 35 仪器测试与单元测试；本机完整 7/7 `bash scripts/ci.sh` 全绿并开启草稿 PR 启动远端三平台 CI。
- **覆盖要求**：`REQ-01`–`REQ-10`（Android 端全部代码与测试 + 本地全量 CI）。
- **前置里程碑**：`M-02`。
- **退休风险**：无（开始收口 `R-04`）。
- **验收命令**：`bash scripts/ci.sh`（7/7 全绿，含 `check-ui-jni.py` 与 Clang strict `bridge_ui.c`）、`gh pr view native-image-typography-and-forms`（确认草稿 PR 已创建且 CI 已触发）。
- **进度量与估算圈数**：`remaining-gates(down)` `6 -> 5`（闭合 `G-17`；`G-13..G-16` 的 Android 真机执行留待 `M-04` 远端 API 35 模拟器作业闭合）；预计 `1–2` 圈。
- **量反映不了的完成条件**：`platforms/android_ui/app/src/main/assets/Article.png` 就位；`git diff` 零 Phase 1 越界。
- **初始步划分**：
  - `M-03-S1`：实现 `platforms/android_ui/` 全部 C JNI / Java 宿主代码、资源文件、单元测试与 `BasisUIHostInstrumentedTest.java` 新增测试，更新 `scripts/check-ui-jni.py`，跑通本机 7/7 `bash scripts/ci.sh`，推送分支并开启草稿 PR 触发远端 API 35 模拟器 CI。

### M-04（状态：`已完成`）：远端三平台 CI 收敛、PR 合入 `main` 与 `origin/main` 干净克隆终验

- **可观察结果**：最新 `origin/main` 合入分支无冲突，PR 转正且 GitHub Actions 三作业（`ubuntu-latest`、`macos-latest`、`ubuntu-24.04` API 35 模拟器含全部新增仪器测试与 3 套黄金 `exact_match=1`）全绿，PR 通过 `--merge` 合入 `main`（保留分支），并在 `origin/main` 干净克隆上通过完整 7/7 `bash scripts/ci.sh`。
- **覆盖要求**：`REQ-09`, `REQ-10`, `REQ-11` 及 `REQ-01`–`REQ-08` Android API 35 真机终验。
- **前置里程碑**：`M-03`。
- **退休风险**：`R-04`。
- **验收命令**：`gh pr checks native-image-typography-and-forms --watch`、`gh pr merge native-image-typography-and-forms --merge`、干净克隆 `DELTA_DIR=... LAYOUT_DIR=... LOCUS_DIR=... bash scripts/ensure-deps.sh && bash scripts/ci.sh`。
- **进度量与估算圈数**：`remaining-gates(down)` `5 -> 0`（闭合 `G-13..G-16`, `G-18`）；预计 `1` 圈。
- **量反映不了的完成条件**：`git merge-base --is-ancestor native-image-typography-and-forms origin/main` 返回 `0` 且分支未删除。
- **初始步划分**：
  - `M-04-S1`：合并最新 `origin/main`（如有）、观察并收敛远端三平台 CI（如有 Android API 35 编译/测试问题在分支内修绿并重跑本地 CI）、转正 PR、确认三作业全绿后 `gh pr merge native-image-typography-and-forms --merge` 合入 `main`。

## 7. 估算与硬预算

- **单位成本来源（同仓前置任务 `Q-01` 实测值 + 本任务 `d0` 实测值）**：
  - 独立评审：约 `4 min`/次（Q-01 实测均值）。
  - 工作者单步：本地实现约 `18–35 min`/步（Q-01 不含远端等待均值 `18 min`，本任务横跨图像解码/画布/CoreText/排版/表单，M-01/M-02/M-03 预计 `25–40 min`/步）；M-04 含等待远端 `macos-latest` CI 约 `65–80 min`。
  - 验收者单圈：增量验证（`test-ui-native.sh` 实测 `67s` + MoonBit 三后端 `~10s` + 干净克隆建树）约 `5–8 min`/圈；完整 7/7 `bash scripts/ci.sh` 在干净克隆上实测 `18–22 min`/圈（Q-01 c1/c3/c4 实测）。
- **预计总圈数 `C = 6`**（假设：`M-01` `1–2` 圈、`M-02` `1` 圈、`M-03` `1–2` 圈、`M-04` `1` 圈，含 1–2 圈面向 Android API 35 远端 CI 调优的缓冲；下一次核对点：`M-01` 验收完成时）。
- **硬预算**：
  - 付费验证上限：**`0 美元`**（来源：Task「价值判断」；已用量：`0 美元`；不随估算上调）。
  - 无额外时间或圈数硬上限（超过 `C` 不触发停止）。
