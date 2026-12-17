# 验收记录：`native-image-typography-and-forms`

## 未闭合缺陷

无（`c1` 独立验收在干净克隆 `b52f54a` 上完成 `M-01` 全量复验与对抗审查，实现缺陷 0、验证缺口 0；`M-01` 已验收通过，`G-01..G-07` 已闭合，`R-01`/`R-02` 已退休）。

## 根因与范围

无（本圈未发现阻塞性实现缺陷或验证缺口）。

## 下一步要达成的结果

**当前里程碑与步**：`M-02` / `M-02-S1`（iOS UIKit / CoreText / ImageIO / CoreGraphics 完整实现与 XCTest 实测）

### 须成立的不变量与覆盖范围

1. **iOS 内存图像表、三源异步解码、尺寸回填与统一绘制语义（`REQ-01`、`REQ-02`、`D-01`、`D-02`、`N-01`、`G-08`）**：
   - `platforms/ios_ui/` 完整处理 `BASIS_UI_OP_REGISTER_IMAGE`（RGBA8 与 PNG 解码入表）、`BASIS_UI_OP_UNREGISTER_IMAGE`（释放底层图像对象）及 `FLAG_FULL_SYNC` / 宿主销毁全量清空，确保注销后及 `dealloc` 后零内存/引用残留。
   - `platforms/shared/assets/Article.png` 正确打包进 `BasisUI.app` Bundle；iOS `ImageView` 在 `autoLoadImages` 开启（默认 `!deterministicMeasure`）时，经后台队列异步解码三类无网络来源：`asset://<relative_path>`（拒绝空路径、前导 `/` 与 `..` 路径穿越）、`file:///<abs_path>` 与 `memory://<id>`；所有不支持 scheme（含 `avatar://`、`http://`、`https://`）零网络访问并同样经后台队列异步派发至主线程上发 `BASIS_UI_UPLINK_IMAGE_FAILED`（严禁在 `applyFrame`/`SET_IMAGE` 内同步入队，满足 `N-01`）。
   - 主线程回调严格校验 `hostGen`、宿主存活、视图存活与最新 `requestId` 一致后才缓存并应用图片；成功时真实上发 `BASIS_UI_UPLINK_IMAGE_LOADED`（逻辑宽高，若开启自动刷帧则立即触发重排使未显式定宽高的 `ctx.image(...)` 获得真实布局尺寸并触发 `on_loaded`），失败或切源失效时清除旧图并真实上发 `BASIS_UI_UPLINK_IMAGE_FAILED`（触发 `on_failed`）。
   - 统一未加载态与 `tint` 着色态绘制语义：未加载态绝不将 `tint` 误绘为实色方块；已加载态在 `tintRGBA != 0` 时按 `tint` 着色绘制，在 XCTest 离屏位图回读中可客观区分未加载与已加载着色像素。
   - `deterministicMeasure == YES` 黄金回放模式默认关闭 `autoLoadImages`，保证既有三套黄金轨迹零异步竞态污染。
2. **iOS CoreGraphics 画布 `DrawImage` 真实渲染（`REQ-03`、`D-03`、`G-09`）**：
   - `BasisUICanvasView` 处理 `BASIS_LOCUS_OP_DRAW_IMAGE`，按 `image_id` 查询宿主图像表，在 CoreGraphics 持久化背板上正确应用 `dest_rect`、`source_rect`、`ImageFit`、圆角 `radii` 裁剪、当前变换/裁剪/透明度与 Y 轴朝向，XCTest 离屏像素回读可验证 RGBA8、PNG、圆角裁剪与 `source_rect` 裁切的精确非空白像素（含红/绿/蓝/黄象限与圆角透明角）。
3. **iOS CoreText 硬换行分段与字素簇安全窄宽折行（`REQ-04`、`D-04`、`R-03`、`G-10`）**：
   - `BasisUITextParagraph.m` 在 `CTTypesetter` 折行前按硬换行符（`\r\n` 视为单次换行，及 `\n`、`U+2028`、`U+2029`，保留末尾空段）分段生成多行 `CTLineRef`，在 `hasMaxWidth == YES` 与 `NO` 两种模式下均生效：`"A\nB\n"`（及等价 `\r\n`/`U+2028`/`U+2029`）实测 `lineCount == 3`、测量高度为三行累加高度且逐行基线偏移严格递增；`"\n"` 返回 `lineCount == 2`。
   - 极窄 `maxWidth` 折行回退与折行落点均按完整组合字符序列（字素簇）推进，整形含 Emoji（如 `"😀"`、`"😀😀"`、复合 Emoji）时零 UTF-16 代理对裂口、零非法代理对、可正常绘制且四方文本池 `clean=1`。
4. **iOS CoreText 排版样式（`REQ-05`、`D-05`、`R-03`、`G-11`）**：
   - `BasisUITextParagraphCreate` 与 `BasisUICoreTextParagraphDraw` 完整生效 `(fontWeight, textAlign, maxLines, ellipsis)`：XCTest 真实测量（`deterministicMeasure == NO`）实证 `Bold` 宽度严格大于 `Regular`、`max_lines=2` 高度严格小于未截断高度且绘制带尾部省略号、`textAlign`（`Center`/`End`）在视图宽大于行宽时按对齐方式正确偏移每行绘制水平像素位置。
5. **iOS 表单输入、圆角容器裁剪、普通 `scroll_view` 键盘避让与 200 轮零泄漏（`REQ-06`、`REQ-07`、`REQ-08`、`D-06`、`D-07`、`D-08`、`R-03`、`G-12`）**：
   - `UITextField`/`UITextView` 完整映射 `secure`（`secureTextEntry`）、`keyboard_type`、`return_key_type`、`autocorrect`（默认关闭）、`AutofillKind`（补齐 `Username`/`Password`/`Email`），单行 `textFieldShouldReturn:` 同步快照后真实上发 `BASIS_UI_UPLINK_TEXT_INPUT_SUBMIT` 触发 `on_submit`，且动态卸载后回调槽位与弱引用均归零。
   - `ContainerBuilder::clips_to_bounds(true)` 仅在容器视图同步 `clipsToBounds = YES` / `layer.masksToBounds = YES`（默认 `false` 零退化），XCTest 离屏像素回读验证溢出子视图在圆角容器外被裁剪且内部可见。
   - 普通 `scroll_view` 获焦输入框遇 `keyboard_inset` 抬起遮挡时真实滚入可见安全区并在键盘收起后恢复；200 轮真实 UIKit/CoreText/图像长稳保持 `weak_remaining=0 clean=1`。
   - 新增 XCTest 在 `BASIS_UI_ROOT_MEDIA_FORMS = 5` 与专项 CoreText 测试上完整覆盖上述行为，不靠手动 `tickInstance` 绕过真实异步图像回调验证，并留存先红后绿回归证据（特别是 CoreText 硬换行与窄宽代理对）。

### 完成条件与下一圈预期（供 `c2` 验收者二元核对）

- **预期 1（iOS 全量 XCTest 与 `R-03` 退休）**：`bash scripts/test-ui-native.sh` 在干净克隆退出 `0`，`iphoneos` 与 `iphonesimulator` 双 SDK 零警告构建通过，`BasisUI.app` Bundle 内含 `Article.png`，原有 25 项及全部新增 iOS XCTest（覆盖 `G-08..G-12` 与 `K-02`）全部 `Passed`（`failed=0 unknown=0`），`BASIS_UI_IOS_ENDURANCE rounds=200 weak_remaining=0 clean=1`。
- **预期 2（黄金与既有门禁零退化）**：三套既有黄金轨迹（`spine_v1` 15 步、`list_editor_v1` 18 步、`nav_canvas_v1` 19 步）在 C11 与 iOS 均 `exact_match=1`；`check-ui-facade.py`（含 `--self-test-mutations`）、`check-ui-abi.py`、`check-ui-jni.py` 全部退出 `0`。
- **预期 3（进度、边界与提交落盘）**：闭合 `G-08..G-12`（`remaining-gates(down)` `11 -> 6`），退休 `R-03`，`git diff --name-only 283ee35...HEAD` 零 Phase 1 锁定文件与队列文档改动，`.deps/{delta,layout,locus}` 干净，检查点提交已推送至 `origin native-image-typography-and-forms` 且 `M-02` 标 `待审`。
- **预计投入**：工作者单步约 `25–40 min`（验收者干净克隆核验约 `5–8 min`）。

## 门禁

- **当前应红（尚未实现）**：`M-02` iOS 新增功能验证（`G-08..G-12`：iOS `ImageIO` 三源异步解码/尺寸回填/统一 `tint` 与未加载态、CoreGraphics `DrawImage` 像素回读、`BasisUITextParagraph.m` 硬换行三行测量与极窄宽 Emoji 零代理对裂口、CoreText 粗体/对齐/`max_lines`/省略号、表单新属性/`on_submit`、圆角容器裁剪像素回读）。
- **本步完成应绿**：
  - `bash scripts/test-ui-native.sh`（含 `check-ui-facade.py`、`check-ui-abi.py`、C11 Release + ASan/UBSan、3 套黄金 `exact_match=1`、`check-ui-jni.py`、iOS `iphoneos` + `iphonesimulator` 全部 XCTest 含新增 `G-08..G-12` 用例与 200 轮 `weak_remaining=0 clean=1`）
  - `git diff --name-only 283ee35...HEAD` 零 Phase 1 锁定文件改动、`.deps/{delta,layout,locus}` `git status --porcelain` 为空
- **不得退化**：`M-01` 全部已闭合门禁（`G-01..G-07`）、Phase 1 锁定文件零改动、3 套既有黄金轨迹 `exact_match=1`、`src/ui/` 门面零泄漏与 0 `ignore(`、既有 25 项 iOS XCTest（含 `N-01` 同步 `event_seq=1` 测试）全绿、200 轮长稳 `clean=1`。

## 工作者提案

- **本步完成内容（检查点产品提交 `4eae3fe`）**：
  1. **iOS 内存图像注册表、三源异步 ImageIO 解码与统一未加载/`tint` 绘制（`REQ-01`、`REQ-02`、`D-01`、`D-02`、`N-01`、`G-08`）**：
     - 在 [BasisUI.xcodeproj/project.pbxproj](file:///Users/draco/Work/fluxionlab/basis/native-image-typography-and-forms/platforms/ios_ui/BasisUI.xcodeproj/project.pbxproj) 链接 `ImageIO` 框架并新增 `PBXResourcesBuildPhase`，将 `platforms/shared/assets/Article.png` 打包进 `BasisUI.app` Bundle（`iphoneos` 与 `iphonesimulator` 双 SDK 产物均含 `Article.png`）。
     - 在 [BasisUIHost.h](file:///Users/draco/Work/fluxionlab/basis/native-image-typography-and-forms/platforms/ios_ui/BasisUIHost.h) / [BasisUIHost.m](file:///Users/draco/Work/fluxionlab/basis/native-image-typography-and-forms/platforms/ios_ui/BasisUIHost.m) 落地线程安全内存图像注册表（处理 `BASIS_UI_OP_REGISTER_IMAGE` RGBA8/PNG 解码入表、`BASIS_UI_OP_UNREGISTER_IMAGE` 移除及 `FLAG_FULL_SYNC`/`destroyAllViews`/`deinitPool` 清空），新增 `autoLoadImages`（默认 `!deterministicMeasure`）与 `assetBundle` 属性；所有图像加载（`asset://` 严格拒绝对路径/空段/`..`、`file:///` 绝对路径、`memory://<id>` 及全部不支持 scheme 如 `avatar://`/`http://`/`https://`）均在帧提交 Phase C 结束后派发至共享并发后台队列解码，仅弱引用宿主（经 `BasisUIWakeBox` 的 `disposed` 与 `weak host`），回主线程严格校验 `hostGen`、宿主/视图存活与最新 `requestId`/`source` 后更新 `loadedImage`、上发 `IMAGE_LOADED` / `IMAGE_FAILED` 并经 `scheduleAutoFlushIfNeeded` 自动刷帧（严禁在 `applyFrame`/`SET_IMAGE` 内同步入队，满足 `N-01`）。
     - 在 [BasisUIViews.m](file:///Users/draco/Work/fluxionlab/basis/native-image-typography-and-forms/platforms/ios_ui/BasisUIViews.m) 统一 `BasisUIImageView` 绘制语义：未加载态绝不将 `tintRGBA` 绘成实色块；已加载态在 `tintRGBA != 0` 时使用透明度隔离层 + `kCGBlendModeSourceIn` 着色绘制（与 Android `PorterDuff.Mode.SRC_IN` 严格对齐），切源或失败清除旧图并在 `detachFromHost` 释放 `loadedImage`。
  2. **iOS CoreGraphics 画布 `DrawImage` 真实渲染（`REQ-03`、`D-03`、`G-09`）**：
     - 在 [BasisUIViews.h](file:///Users/draco/Work/fluxionlab/basis/native-image-typography-and-forms/platforms/ios_ui/BasisUIViews.h) / [BasisUIViews.m](file:///Users/draco/Work/fluxionlab/basis/native-image-typography-and-forms/platforms/ios_ui/BasisUIViews.m) 为 `BasisUIHostSink` 新增 `registeredImageForId:`，在 `BasisUICanvasView` 实现 `BASIS_LOCUS_OP_DRAW_IMAGE`：处理 `source_rect` 裁切、`ImageFit`（`Fill`/`Contain`/`Cover`/`ScaleDown`/`None`）、圆角 `radii`/目标框裁剪、`kCGInterpolationNone` 及 Y 轴翻转，与 C11/`VirtualMobileHost` 10 个像素探针（含 RGBA8/PNG 四象限、圆角透明角、`source_rect` 黄色裁切）100% 一致。
  3. **iOS CoreText 硬换行分段、字素簇安全窄宽折行与 Day-1 排版样式（`REQ-04`、`REQ-05`、`D-04`、`D-05`、`R-03`、`G-10`、`G-11`）**：
     - 重构 [BasisUITextParagraph.h](file:///Users/draco/Work/fluxionlab/basis/native-image-typography-and-forms/platforms/ios_ui/BasisUITextParagraph.h) / [BasisUITextParagraph.m](file:///Users/draco/Work/fluxionlab/basis/native-image-typography-and-forms/platforms/ios_ui/BasisUITextParagraph.m)：在 `CTTypesetter` 折行前按 `\r\n`、`\n`、`U+2028`、`U+2029` 分段并保留末尾空段（`hasMaxWidth=YES/NO` 均生效）；窄宽回退与折行落点均通过 `rangeOfComposedCharacterSequenceAtIndex:` 按完整组合字符序列推进；完整支持 `fontWeight`（`Regular`/`Medium`/`Semibold`/`Bold`）、`textAlign`（`Start`/`Center`/`End` 按视图宽度逐行水平偏移）、`maxLines` 与 `ellipsis`（`CTLineCreateTruncatedLine` + 极窄手动字素簇回退），并接入 `BasisUIHost::handleMeasureUTF16` 与 `drawShapedTextId`。
  4. **iOS 表单全属性、`on_submit`、圆角容器裁剪与普通 `scroll_view` 键盘避让（`REQ-06`、`REQ-07`、`REQ-08`、`D-06`、`D-07`、`D-08`、`G-12`）**：
     - `BasisUITextFieldView` / `BasisUIMultilineTextFieldView` 完整映射 `secure`（`secureTextEntry`）、`keyboardType`、`returnKeyType`、`autocorrect`（默认关）及全量 `AutofillKind`（含 `Username`/`Password`/`Email`）；单行 `textFieldShouldReturn:` 同步脏快照后经 `dispatchTextInputSubmitForViewId:` 上发 `BASIS_UI_UPLINK_TEXT_INPUT_SUBMIT`。
     - `BasisUINodeView::applyBoxStyleWithBgRGBA:` 仅对容器视图（`Column`/`Row`/`Stack`/`Box`）同步 `BASIS_UI_BOX_STYLE_FLAG_CLIPS_TO_BOUNDS` 至 `clipsToBounds`/`layer.masksToBounds`，不影响既有 `ScrollView`/`NavOverlay`/`CanvasView`。
  5. **新增 4 项 iOS Simulator XCTest 与先红后绿证据（`K-02`、`R-03`）**：
     - 在 [BasisUIHostTests.m](file:///Users/draco/Work/fluxionlab/basis/native-image-typography-and-forms/platforms/ios_ui/BasisUIHostTests.m) 新增 `testCoreTextHardNewlinesAndNarrowEmojiSurrogateSafety`、`testCoreTextTypographyWeightAlignMaxLinesAndEllipsis`、`testMediaFormsEndToEndImagesCanvasDrawImageFormsClippingAndKeyboardAvoidance`、`testMediaFormsFileUriTraversalUnregisterAnd200RoundImageIOZeroLeaks`（总计 29 项测试全绿，同步在 [scripts/test-ios-ui.sh](file:///Users/draco/Work/fluxionlab/basis/native-image-typography-and-forms/scripts/test-ios-ui.sh) 校验 `min_cases=29` 与 `BasisUI.app/Article.png` 存在）。
     - **先红后绿证据**：修复前在未改动 `BasisUITextParagraph.m` 上运行 `testCoreTextHardNewlinesAndNarrowEmojiSurrogateSafety` 实测失败（`red_exit_code=65`：`"A\nB\n"` 与 `\r\n`/`U+2028`/`U+2029` 返回 `lineCount=1`（无限制）或 `2`（有限宽）且高度不足，`"\n"` 返回 `lineCount=1`，见 `evidence/cycle-2/red-coretext.txt`）；修复后同一测试与全部 29 项 XCTest 全绿（`evidence/cycle-2/test-ui-native.txt`）。同类排查覆盖全部 4 种硬换行符（`\n`/`\r\n`/`U+2028`/`U+2029`）、双 `hasMaxWidth` 模式、单/双/ZWJ 复合 Emoji 及极窄 `1.0`/`0.0001` 宽度。
- **实际投入**：约 `16 min`（低于预计 `25–40 min`）。
- **对照预期的完成情况**：
  1. 预期 1（iOS 全量 XCTest 与 `R-03` 退休）：自测通过——`bash scripts/test-ui-native.sh` 退出 `0`，`iphoneos` + `iphonesimulator` 双 SDK 零警告，`BasisUI.app/Article.png` 实测就位，29/29 XCTest `Passed`（`failed=0 unknown=0`），`BASIS_UI_IOS_ENDURANCE rounds=200 normal=100 abrupt=100 weak_remaining=0 clean=1`，且 `BASIS_UI_ROOT_MEDIA_FORMS = 5` 200 轮异步 `ImageIO` 压测零弱引用/池/背板残留（证据：`evidence/cycle-2/test-ui-native.txt`）。
  2. 预期 2（黄金与既有门禁零退化）：自测通过——三套黄金（`spine_v1`、`list_editor_v1`、`nav_canvas_v1`）在 C11 与 iOS 均 `exact_match=1`；`check-ui-facade.py`（正向 + 17 项负向变异全拒）、`check-ui-abi.py`、`check-ui-jni.py` 全绿（证据：`evidence/cycle-2/facade-check.txt`、`evidence/cycle-2/test-ui-native.txt`）。
  3. 预期 3（边界与提交落盘）：自测通过——`git diff --name-only 283ee35` 零 Phase 1 锁定文件与队列文档改动（`phase1_locked_violations=0`），`.deps/{delta,layout,locus}` 均干净，`M-02` 已标 `待审`，提交已推送至 `origin native-image-typography-and-forms`（证据：`evidence/cycle-2/boundary-check.txt`）。
- **进度量本步值及来源**：建议由 `c2` 验收者在干净克隆独立复验 `M-02` 闭合 `G-08..G-12` 并退休 `R-03` 后，将 `remaining-gates(down)` 由 `11` 推进至 `6`（来源：`evidence/cycle-2/test-ui-native.txt`、`evidence/cycle-2/red-coretext.txt`、`evidence/cycle-2/boundary-check.txt`）。
- **下一步提案及理由**：`M-02` 验收通过后推进至 `M-03-S1`（Android Views / StaticLayout / BitmapFactory / Canvas / JNI 完整实现、本机 7/7 `bash scripts/ci.sh` 全绿并开启草稿 PR 触发远端 `ubuntu-24.04` API 35 模拟器 CI），按原定圈计划收口 `G-17` 并启动 `R-04` 远端验证。
- **复评或换量提案**：无（当前计划与估算完全符合实际进展）。
- **向主 agent 提过的问题及回答**：无。
