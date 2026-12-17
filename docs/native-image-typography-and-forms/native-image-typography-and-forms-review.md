# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-02（autoLoadImages 与不支持 scheme 的 IMAGE_FAILED 上发时机） | BasisUIHostTests.m:1416-1474 与 1047-1132 在 deterministicMeasure=NO 下挂载含 avatar://user-1 的 SHOWCASE 且硬编码 ev.event_seq=1；双端宿主对不支持的 scheme（含 avatar://、http://）必须走后台队列异步派发至主线程（受 hostGen/销毁/最新 requestId 保护），严禁在 applyFrame/SET_IMAGE 内同步入队 IMAGE_FAILED，避免与既有同步测试的 event_seq 冲突。 | note | |
| N-02 | d0 | note | D-03（C11 共享编译边界与 PNG 解码归属） | platforms/shared/basis_ui_canvas.c 同时编入 C11（仅链 -pthread -lm）、iOS libbasis_ui.a 与 Android libbasis_ui.so（仅链 m），须保持纯 ISO C11 零外部依赖；basis_ui_canvas.c 应通过 RGBA8 图像解析回调访问像素，最小纯 ISO C11 PNG/DEFLATE 解码放在仅 C11 链接的 basis_ui_host.c，并在 M-01 对 VirtualMobileHost 落定单一实现（不做二选一留白）。 | note | |
| N-03 | d0 | note | D-05（TextBuilder::max_lines 类型与 check-ui-facade.py 枚举白名单） | 项目编码原则 2 规定索引与计数用 Int32，src/ui/pkg.generated.mbti 与 @layout.TextStyle::with_max_lines(Int32?) 全量使用 Int32（零 Int）；实现 TextBuilder::max_lines 时应使用 Int32，并在 scripts/check-ui-facade.py 中将 ImageData、FontWeight、TextAlign 同时加入 UI_ALLOWED_TYPES 与 UI_ENUM_TYPES。 | note | |
| N-04 | d0 | note | D-08（普通 scroll_view 键盘避让触发时机） | src/ui/core.mbt:1631-1684 仅在 need_layout 为真时调用 sync_plain_scroll_views()，而 apply_environment（core.mbt:953-996）仅 keyboard_inset 变化或 TextInputFocus 到达时不置 viewport_dirty；实现 D-08 时须在 need_layout 为假时同样响应 keyboard_inset/焦点变化（含键盘收起与失焦恢复 content_height 与回夹 offset_y），并保持对 virtual_list 零干扰。 | note | |

## d0 评审结论：`通过`

- **核验范围与独立实证**：已对照 Task 正文、项目规则与实际源码逐项核验 `D-01..D-09`、`R-01..R-05`、`K-01..K-03`、`M-01..M-04` 及 `evidence/d0/` 三份基线切片输出（`slice_facade_jni.txt`、`slice_moon_ui.txt`、`slice_c11_and_ios.txt`）；直接核查了 `git rev-parse HEAD`（`283ee35`）、`platforms/shared/assets/Article.png`（`288x96` RGB8 DEFLATE PNG）、`.deps/layout/src/text/{pkg.generated.mbti,measure_cache.mbt}`（确认 `TextStyle` 含 `Eq`/`Hash` 且 `MeasureCache` 比较 `last_style`）、`.deps/locus/src/{pkg.generated.mbti,primitive/pkg.generated.mbti}`（确认 `@locus.ImageId::from_raw(Int32)` 导出）、`src/ui/pkg.generated.mbti`、`src/ui/core.mbt`、`src/ui_native/{entry.mbt,abi.h}`、`platforms/shared/basis_ui_{wire,canvas,host}.c`、`platforms/ios_ui/{BasisUITextParagraph.m,BasisUIViews.m,BasisUIHostTests.m}`、`platforms/android_ui/{CMakeLists.txt,app/build.gradle,bridge_ui.c,BasisUIHost.java,BasisUIViews.java,BasisUIHostInstrumentedTest.java}`（确认 `minSdk 30` 支持 `Typeface.create(..., weight, false)`）、`scripts/{check-ui-facade.py,check-ui-abi.py,check-ui-jni.py,test-ui-native.sh,ci.sh}`。
- **评审条件核对**：
  1. **无未反驳阻塞问题**：通过（blocking=0；记入 4 条注意事项 `N-01..N-04` 供实现期防踩坑，均不阻塞立项）。
  2. **契约与编号要求确立方式完整**：通过（3 条核心目标对应 `K-01..K-03`，字段齐全，残余容忍均为 `0` 且与 Task 价值判断一致；全称/阻塞要求 `REQ-09`/`REQ-10` 均明确机检判定器）。
  3. **真实切片运行与估算/硬预算**：通过（3 份契约均有 `d0` 真实切片计数与实测单位成本，未验证项已纳入 `R-01..R-04`；`C = 6` 引用 `d0` 与 `Q-01` 实测并标明假设，硬预算 `0 美元` 与估算分列）。
  4. **风险清单与首个竖切里程碑**：通过（`R-01..R-05` 均有消除方式与分支，`R-05` 立项期已退休；`M-01` 为端到端协议+核心+C11 竖切片，退休最高风险 `R-01`/`R-02`）。
- **结论**：`通过`。已将状态头置为 `status: 实现中`、`next-step: M-01-S1: 协议、核心层、内存图像/排版/表单/裁剪/避让与 C11 宿主端到端闭环`，并在验收记录中写明 `M-01-S1` 的完成条件、预期与预计投入。
