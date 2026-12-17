# 验收记录：`native-image-typography-and-forms`

## 未闭合缺陷

无（`c2` 独立验收在干净克隆 `be113f5` 上完成 `M-02` 全量复验与对抗审查，实现缺陷 0、验证缺口 0；`M-02` 已验收通过，`G-08..G-12` 已闭合，`R-03` 已退休）。

## 根因与范围

无（本圈未发现阻塞性实现缺陷或验证缺口。注：对抗审查发现一处不阻塞的非目标边界观察——`BasisUIHost.m:579` 对 `file:///` 路径检查使用了 `![decodedPath containsString:@"\0"]`，Objective-C 字面量 `@"\0"` 为空串导致该句对 percent-decoded `%00` 为无操作；`asset://` 路径检查已正确逐 `unichar` 检验 NUL，未影响当前树成员或任何要求，仅作记录）。

## 下一步要达成的结果

**当前里程碑与步**：`M-03` / `M-03-S1`（Android Views / StaticLayout / BitmapFactory / Canvas / JNI 完整实现、本机 7/7 CI 与草稿 PR）

### 须成立的不变量与覆盖范围

1. **Android 内存图像表、三源 `BitmapFactory` 异步解码、尺寸回填与统一绘制语义（`REQ-01`、`REQ-02`、`D-01`、`D-02`、`N-01`、`G-13`）**：
   - `platforms/android_ui/app/src/main/assets/Article.png` 与 `platforms/shared/assets/Article.png` 字节一致就位。
   - `platforms/android_ui/` 完整处理 `BASIS_UI_OP_REGISTER_IMAGE`（RGBA8 与 PNG 解码入表）、`BASIS_UI_OP_UNREGISTER_IMAGE`（移除并释放 `Bitmap` 引用）及 `FLAG_FULL_SYNC` / 宿主销毁全量清空，确保注销及 200 轮压测下零 `Bitmap`/JNI 引用残留。
   - Android `ImageNodeView` / `BasisUIHost` 在 `autoLoadImages` 开启（默认 `!deterministicMeasure`）时，经有界后台线程异步解码三类无网络来源：`asset://<relative_path>`（严格拒绝空路径、前导 `/`、反斜杠、NUL 与 `.`/`..` 路径穿越）、`file:///<abs_path>` 与 `memory://<id>`；所有不支持 scheme（含 `avatar://`、`http://`、`https://`）零网络访问并同样在帧提交 Phase C 结束后经后台线程异步回主线程上发 `BASIS_UI_UPLINK_IMAGE_FAILED`（严禁在 `applyFrame`/`SET_IMAGE` 内同步入队，满足 `N-01`）。
   - 主线程回调严格校验 `hostGen`、宿主未销毁、视图存活且 `requestId`/`source` 一致后才应用图片；成功时真实上发 `BASIS_UI_UPLINK_IMAGE_LOADED`（真实逻辑宽高，若开启自动刷帧则立即触发重排使未显式定宽高的 `ctx.image(...)` 获得真实布局尺寸并触发 `on_loaded`），失败或切源失效时清除旧图并真实上发 `BASIS_UI_UPLINK_IMAGE_FAILED`（触发 `on_failed`）。
   - 统一未加载态与 `tint` 着色态绘制语义：未加载态绝不将 `tint` 误绘为实色方块；已加载态在 `tintRGBA != 0` 时按 `PorterDuff.Mode.SRC_IN` 着色绘制，离屏位图回读可客观区分未加载透明与已加载着色像素。
   - `deterministicMeasure == true` 黄金回放模式默认关闭 `autoLoadImages`，保证三套黄金轨迹零异步竞态污染。
2. **Android `bridge_ui.c` + `CanvasNodeView` `DrawImage` 真实渲染（`REQ-03`、`D-03`、`G-14`）**：
   - `platforms/android_ui/bridge_ui.c` 的 `nativeDecodeLocusWire` 完整解包 `BASIS_LOCUS_OP_DRAW_IMAGE`（`image_id`、`image_fit`、`has_source_rect`、`dest_rect`、`radii`、`source_rect`），解包步进与 `BasisUIViews.java` 严格对齐（严禁错位污染后续绘制指令）。
   - `CanvasNodeView` 查询宿主图像表，使用 `Canvas.drawBitmap` 正确应用 `source_rect` 裁切、`ImageFit`（`Fill`/`Contain`/`Cover`/`ScaleDown`/`None`）、`dest_rect` 与圆角 `radii` 裁剪、当前变换/裁剪/透明度；仪器测试离屏像素回读可验证 RGBA8、PNG、圆角透明角与 `source_rect` 黄色裁切全部 10 个探针。
3. **Android `StaticLayout` Day-1 排版样式（`REQ-05`、`D-05`、`G-15`）**：
   - `BasisUIHost.onMeasure` 与 `TextNodeView` 完整生效 `(fontWeight, textAlign, maxLines, ellipsis)`：`Typeface.create(Typeface.DEFAULT, fontWeight, false)` 令 `Bold` 宽度严格大于 `Regular`；`StaticLayout.Builder` 设置 `setAlignment`、`setMaxLines`、`setEllipsize(END)` 使 `max_lines=2` 截断高度严格小于未截断高度且带省略号；`TextNodeView.onDraw` 在容器宽大于测量宽时按 `textAlign`（`Center`/`End`）正确偏移水平绘制位置。
4. **Android 表单全属性、`on_submit`、圆角容器裁剪、普通 `scroll_view` 键盘避让与仪器/单元测试（`REQ-06`、`REQ-07`、`REQ-08`、`D-06`、`D-07`、`D-08`、`G-16`）**：
   - `EditText` 完整映射 `secure`（密码掩码转换）、`keyboard_type`、`return_key_type`、`autocorrect`（默认关闭）与全量 `AutofillKind`（含 `Username`/`Password`/`Email`）；单行 `OnEditorActionListener` 同步脏快照后经 `nativeEnqueueTextInputSubmit` 上发 `BASIS_UI_UPLINK_TEXT_INPUT_SUBMIT` 触发 `on_submit`，动态卸载后回调与注册图像归零。
   - `NodeView` 仅对容器类型在 `clipsToBounds == true` 时同时开启硬件圆角裁剪（`setClipChildren`/`setClipToPadding` + 圆角 `ViewOutlineProvider` + `setClipToOutline(true)`）与软件 `dispatchDraw` `canvas.clipPath` 圆角裁剪（默认 `false` 零退化），离屏位图回读验证内部可见、溢出区域与圆角外区域均被裁剪。
   - `platforms/android_ui/` 同步覆盖 `BASIS_UI_ROOT_MEDIA_FORMS = 5` 与专项行为的完整 `BasisUIHostInstrumentedTest.java`（含上述全部行为及 200 轮 `jni_leaks=0 clean=1` 验证），同步更新 `scripts/check-ui-jni.py` 并通过 Clang `-std=c11 -Wall -Wextra -Werror -Wswitch-enum` 严格编译。
5. **本机 7/7 全量 CI、边界锁定与草稿 PR 触发远端三平台 CI（`REQ-09`、`REQ-10`、`R-04`、`G-17`）**：
   - 本机运行完整 7/7 `bash scripts/ci.sh` 零警告退出 `0`（含 `update-mbti.sh` 零漂移、`check-ui-facade.py --self-test-mutations`、`check-ui-abi.py`、`check-ui-jni.py`、全仓三后端 MoonBit 测试、C11 Release + ASan/UBSan、三套黄金 `exact_match=1` 与 iOS 29/29 XCTest）。
   - `git diff --name-only 283ee35...HEAD` 零 Phase 1 锁定文件与队列文档改动，`.deps/{delta,layout,locus}` 均干净。
   - 检查点提交推送至 `origin native-image-typography-and-forms`，并通过 `gh pr create --draft --base main --head native-image-typography-and-forms --fill` 开启草稿 PR 触发远端三平台 CI（含 `ubuntu-24.04` Android API 35 模拟器作业，开始收口 `R-04`）。

### 完成条件与下一圈预期（供 `c3` 验收者二元核对）

- **预期 1（Android JNI/Java 全量实现与本地门禁）**：`platforms/android_ui/app/src/main/assets/Article.png` 与 `platforms/shared/assets/Article.png` 一致；`scripts/check-ui-jni.py` 与 Clang strict C11 编译 `bridge_ui.c` 零警告通过；`BasisUIHost.java`、`BasisUIViews.java`、`UiNative.java`、`bridge_ui.c` 与 `BasisUIHostInstrumentedTest.java` 完整落地 `G-13..G-16` 要求（无空实现/绕过/同步违规 `N-01`）。
- **预期 2（本机完整 7/7 `bash scripts/ci.sh` 全绿与零越界）**：在干净克隆上执行完整 7/7 `bash scripts/ci.sh` 零警告退出 `0`（输出 `==> All basis CI gates passed.`），三套黄金在 C11/iOS 均 `exact_match=1`，29/29 iOS XCTest 全绿，零 Phase 1 锁定文件与队列文档改动，`.deps/{delta,layout,locus}` 全干净。
- **预期 3（进度、推送与草稿 PR 触发远端 CI）**：闭合 `G-17`（`remaining-gates(down)` `6 -> 5`；`G-13..G-16` 的 Android API 35 真机实测与 `G-18` 留待 `M-04` 远端 CI 收敛闭合），分支已推送至 `origin native-image-typography-and-forms`，草稿 PR 已创建且 GitHub Actions 检查已注册（`gh pr view native-image-typography-and-forms` 可核查），`M-03` 标 `待审`。
- **预计投入**：工作者单步约 `30–45 min`（含本机 7/7 `bash scripts/ci.sh` 约 `18–22 min`）；验收者干净克隆完整 7/7 `bash scripts/ci.sh` 复验约 `20–25 min`。

## 门禁

- **当前应红（尚未实现）**：`M-03` Android 宿主实现与本地全量 7/7 CI 收口（`G-17` 及 Android 端 `G-13..G-16` 的完整代码、JNI、资源与 API 35 仪器测试准备，以及草稿 PR 触发远端三平台 CI）。
- **本步完成应绿**：
  - `bash scripts/ci.sh`（7/7 全绿，输出 `==> All basis CI gates passed.`，含 `check-ui-facade.py --self-test-mutations`、`check-ui-abi.py`、`check-ui-jni.py`、三后端全仓 MoonBit 测试、C11 Release + ASan/UBSan、3 套黄金 `exact_match=1` 与 iOS 29/29 XCTest）
  - `git diff --name-only 283ee35...HEAD` 零 Phase 1 锁定文件与队列文档改动，`.deps/{delta,layout,locus}` `git status --porcelain` 为空
  - `gh pr view native-image-typography-and-forms --json number,isDraft,headRefName,baseRefName,url` 确认草稿 PR 已开启且远端 CI 已触发
- **不得退化**：`M-01` 与 `M-02` 全部已闭合门禁（`G-01..G-12`）、Phase 1 锁定文件零改动、3 套既有黄金轨迹 `exact_match=1`、`src/ui/` 门面零泄漏与 0 `ignore(`、iOS 29/29 XCTest 与 200 轮长稳 `weak_remaining=0 clean=1`。

## 工作者提案

- **本步（`M-03-S1`）完成内容**：
  1. **静态资产与几何/协议校验层（`REQ-01`、`REQ-02`、`G-13`）**：将 `platforms/shared/assets/Article.png` 逐字节拷贝至 `platforms/android_ui/app/src/main/assets/Article.png`（SHA-256 `74106aa7...c6391a` 严格一致）；在 `BasisUIGeometry.java` 补齐 `ROOT_MEDIA_FORMS=5`、`OP_REGISTER_IMAGE=16`、`OP_UNREGISTER_IMAGE=17`、`UPLINK_TEXT_INPUT_SUBMIT=14`、`STAT_ACTIVE_REGISTERED_IMAGES=28`、`BOX_STYLE_FLAG_CLIPS_TO_BOUNDS=2`（`MASK=3`）、`TEXT_INPUT_FLAG_SECURE=16`/`AUTOCORRECT=32`（`MASK=63`）、`AUTOFILL_{USERNAME,PASSWORD,EMAIL}`、`KEYBOARD_*`、`RETURN_KEY_*`、`TEXT_ALIGN_*`、`IMAGE_FIT_*`、`IMAGE_FORMAT_*` 与 `autofillKindName`，并新增纯 Java 路径安全校验（`isSafeRelativeAssetPath`、`parseStrictMemoryImageId`、`decodeSafeFileUriPath` 含 percent-decoded `%00` 拒绝与代理对安全 UTF-8 解码）及 `BasisUIGeometryUnitTest` 单元测试（共 7 项）。
  2. **Android 内存图像表、`BitmapFactory` 三源异步解码与统一绘制（`REQ-01`、`REQ-02`、`D-01`、`D-02`、`N-01`、`G-13`）**：在 `BasisUIHost.java` 与 `BasisUIViews.java` 实现线程安全 `registeredImages` 注册表（`OP_REGISTER_IMAGE` RGBA8/PNG 解码入表且 `inScaled=false`、`OP_UNREGISTER_IMAGE` 移除、`FLAG_FULL_SYNC`/`destroyAllViews`/`destroyHost` 清空）、`isAutoLoadImages()`（默认 `!deterministicMeasure` 隔离黄金回放）、有界守护线程池 `IMAGE_DECODE_EXECUTOR` + `WeakReference<BasisUIHost>` + `ApplicationContext` 异步解码三类无网络来源（`memory://<id>`、`asset://<rel>`、`file:///<abs>`），其余 scheme 零网络访问经后台线程回主线程异步上发 `IMAGE_FAILED`（全部加载在 `onApplyFrame` Phase D 之后派发，严格满足 `N-01`）；主线程校验 `hostDestroyed`/`hostGen`/视图存活/`requestId`/`source` 后更新 `loadedBitmap` 并上发 `IMAGE_LOADED`/`IMAGE_FAILED` 与合并自动刷帧；`ImageNodeView` 切源与卸载即清 `loadedBitmap`，未加载态不画实色 `tint`、已加载态按 `PorterDuff.Mode.SRC_IN` 着色。
  3. **Android `bridge_ui.c` + `CanvasNodeView` `DrawImage` 渲染（`REQ-03`、`D-03`、`G-14`）**：在 `platforms/android_ui/bridge_ui.c` 的 `nativeDecodeLocusWire` 完整打包 `BASIS_LOCUS_OP_DRAW_IMAGE`（3 ints + 16 doubles），通过 Clang `-std=c11 -Wall -Wextra -Werror -Wswitch-enum` 零警告编译及 `check-ui-jni.py`（`methods=41 callbacks=5`）；在 `CanvasNodeView` 实现精确步进解包、宿主 `getRegisteredImageBitmap` 查询、`source_rect` 裁切、`ImageFit`（`Fill`/`Contain`/`Cover`/`ScaleDown`/`None`）、圆角 `radii` 裁剪与最近邻 `Canvas.drawBitmap`。
  4. **Android `StaticLayout` 排版（`REQ-05`、`D-05`、`G-15`）**：在 `BasisUIHost.onMeasure` 与 `drawShapedText` 完整生效 `Typeface.create(Typeface.DEFAULT, fontWeight, false)`、`Layout.Alignment`（`Start`/`Center`/`End`）、`setMaxLines`、`setEllipsize(TextUtils.TruncateAt.END)` + `setEllipsizedWidth(outerWidthPx)` 及 `widthPx > layout.getWidth()` 时的水平对齐偏移。
  5. **Android 表单全属性、`on_submit`、圆角容器裁剪与仪器测试（`REQ-06`–`REQ-08`、`D-06`–`D-08`、`G-16`）**：在 `EditTextNodeView` 映射 `secure`（`PasswordTransformationMethod` + 密码 `InputType`）、`keyboard_type`、`return_key_type`（`imeOptions`）、`autocorrect`（默认关闭）及全部 5 种 `AutofillKind`，仅属性变化时更新以保持 K-1 零多余布局/测量；单行 `OnEditorActionListener` 同步脏快照后经 `dispatchTextInputSubmit` 上发 `TEXT_INPUT_SUBMIT`；在 `NodeView` 仅对容器类型启用硬件 `ViewOutlineProvider`/`setClipToOutline(true)` + 软件 `dispatchDraw` `canvas.clipPath` 圆角裁剪；在 `BasisUIHostInstrumentedTest.java` 新增 3 项完整仪器测试（共 32 项，覆盖 `StaticLayout` 排版、`ROOT_MEDIA_FORMS` 端到端全量像素与交互、以及 `file:///`/穿越拒绝/注销与 200 轮异步 `BitmapFactory` 零 JNI 泄漏）。
  6. **本机 7/7 全量 CI、边界锁定与草稿 PR（`REQ-09`、`REQ-10`、`G-17`）**：完整运行 7/7 `bash scripts/ci.sh` 零警告通过（`==> All basis CI gates passed.`）；零 Phase 1 锁定文件与队列文档改动，`.deps/{delta,layout,locus}` 均干净；产品检查点提交 `143930c` 已推送至 `origin native-image-typography-and-forms`，并已创建草稿 PR #8（`https://github.com/fluxionlab/basis/pull/8`）触发 `ubuntu-latest`、`ubuntu-24.04`（Android API 35）与 `macos-latest` 三平台 CI。
- **实际投入**：约 `33 min`（含完整 7/7 `bash scripts/ci.sh` 耗时 `18m36s`，处于预计 `30–45 min` 区间内）。
- **对照预期的完成情况**：
  - 预期 1（Android JNI/Java 全量实现与本地门禁）：自测全部达成（`Article.png` 逐字节一致、`UI JNI verified: methods=41 callbacks=5`、Clang strict C11 零警告、Java 静态括号/接口 1:1/`@Test` 发现 7 单元 + 32 仪器全部通过）。
  - 预期 2（本机完整 7/7 `bash scripts/ci.sh` 全绿与零越界）：自测全部达成（`moon fmt --check`、`update-mbti.sh` 零漂移、`check-ui-facade.py` 正向+17 项负向变异全拒、三后端 `native` 201/201 + `js` 199/199 + `wasm-gc` 199/199、`ui_native ABI`、C11 Release + ASan/UBSan 200 轮 `rss_stable=1 clean=1`、三套黄金 C11/iOS `exact_match=1`、iOS 29/29 XCTest `weak_remaining=0 clean=1`、`phase1_locked_violations=0`、`.deps/*` 脏字节 0）。
  - 预期 3（进度、推送与草稿 PR 触发远端 CI）：自测全部达成（`M-03` 已标 `待审`，产品提交 `143930c` 已推送，草稿 PR #8 已开启且三平台 CI 检查已注册）。
- **进度量本步值及来源**：建议由 `c3` 验收者复验后将 `remaining-gates(down)` 由 `6` 推进至 `5`（闭合 `G-17`；`G-13..G-16` 的 Android API 35 真机实测与 `G-18` 留待 `M-04` 远端三平台 CI 收敛闭合）；证据位置：`docs/native-image-typography-and-forms/evidence/cycle-3/{ci-summary.txt,boundary-check.txt,draft-pr.txt}`。
- **下一步提案及理由**：提案由 `c3` 独立验收者在干净克隆上复验 `M-03` 并验收通过后，推进 `M-04-S1`（观察并收敛 PR #8 远端三平台 CI，含 `ubuntu-24.04` API 35 模拟器作业；若有 Android API 35 编译或实测问题在分支内修绿；合并最新 `origin/main`、转正 PR 并待三平台全绿后 `--merge` 合入 `main` 退休 `R-04`）。
- **复评或换量提案**：无。
- **向主 agent 提问与回答**：无。
- **检查点提交**：产品检查点 `143930c`（随后补充本步文档与证据提交并推送至 `origin native-image-typography-and-forms`）。
