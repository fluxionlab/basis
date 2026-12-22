```text
status: 已完成
design-round: 0/3
cycle: 7/9
current-milestone: M-05
milestones: 5/5
risks: 6/6
progress: m05_ci_platforms_green(up): 0, 1, 6 || 0, 5 || 0, 5 || 0, 3, 4 || 0, 4
reentries: 0
next-step: 已完成：全部里程碑 M-01–M-05 已完成且 origin/main (bb2c229) 干净克隆最终核验通过，交由主 agent 补充运行记录总结并同步 docs/ios-sim-hot-reload/ 终态记录
```

# iOS 模拟器热重载、交互状态重放与原生样式调试工具 — 设计文档

## 1. 背景与基线

- **起始 Git revision**：`df2e03b`（分支 `ios-sim-hot-reload`，基于干净 `main` `e4dcc5b` 切出的隔离 worktree `/Users/draco/Work/fluxionlab/basis/ios-sim-hot-reload`）。
- **工具链与运行环境**：
  - `moon 0.1.20261207 (454d7df 2026-12-07)`、`moonc v1.0.0-rc2+ca74ebe6d (2026-12-04)`、`Xcode 27.2 (27B52)`、Node `v26.13.0`。
  - 本机已启动 iOS Simulator：`iPhone 18 Pro`（iOS 27.2，UDID `72082763-F9D0-4597-9569-6E702C6D3097`）。
  - 四个只读上游 `.deps/{delta,layout,locus,headless}` 均固定在 Wave 1 权威提交（`delta` `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`、`layout` `4639a577273d97fd9635fa73a875f631819d268f`、`locus` `51ecabf64e1aa16a222e028e22092f531191ebab`、`headless` `c0b970aba56d39059986fb3fc1bf9ca65e6ab001`）。
- **基线验证结果**（均在无产品改动基线 `df2e03b` 上实测）：
  - `python3 scripts/check-ui-facade.py` 与 `--self-test-mutations`：全绿（`ui_values=18 ui_types=39 ui_methods=436 builders=11 blueprints=7 leaked=0 ignore_hits=0 unknown=0`，17 项负向变异全拒）。
  - `scripts/test-ui-native.sh --c11-only`：全绿（`moonbit_init=1 exports=10 callbacks=7`，Q-01 15 步 / Q-02 18 步 / Q-03 19 步黄金 `exact_match=1`，Release 与 ASan/UBSan 200 轮长稳 `clean=1`），证据见 `docs/ios-sim-hot-reload/evidence/d0/exp3_baseline_and_container.txt`。
  - 现状全量重装反馈周期实测：`scripts/build-ios-ui.sh --smoke-test` 耗时 **`21.664s`**（`BASIS_UI_IOS_SMOKE_OK views=15 accepted_frames=1 instance=1 alive=1`），与 Task 背景所述 15–25 秒痛点吻合。
- **准入分类与价值判断核实**：本任务综合属 **A 类（已有外部判定器）**，残余容忍为 `0`，付费验证上限 `0 美元`，范围边界与降级分支在当前代码库上完全成立。

## 2. 目标与完成定义

| Task 条目 | 确立方式 | 状态 |
|---|---|---|
| **核心目标 1**（iOS 模拟器进程内快速热重载与外部多包工程零侵入接入） | 契约 `C-01`（`scripts/test-ios-preview.sh` + `scripts/test-ios-ui.sh` + `scripts/test-external-app.sh`） | 已完成（`origin/main` `bb2c229` 最终复验通过） |
| **核心目标 2**（热重载跨代确定性交互状态保持：上行事件录制与自动重放） | 契约 `C-02`（`scripts/test-ios-preview.sh` + `BasisUIHostTests`） | 已完成（`origin/main` `bb2c229` 最终复验通过） |
| **核心目标 3**（100% 原生 UIKit 实时样式调试浮层 Dev HUD & 几何/热区检查器） | 契约 `C-03`（`scripts/test-ios-preview.sh` + `BasisUIHostTests`） | 已完成（`origin/main` `bb2c229` 最终复验通过） |
| **编号要求 1**（Phase 1 锁定红线与 Phase 2 公开门面零漂移，承重：核心目标 1） | `git diff` 锁定清单零触碰 + `check-ui-facade.py`（正向 + 17 项负向变异）+ 3 套黄金 `exact_match=1` | 已完成（`origin/main` `bb2c229` 最终复验通过） |
| **编号要求 2**（真机 SDK 编译安全与生产静态构建零污染，承重：核心目标 1） | `#if TARGET_OS_SIMULATOR` 编译期隔离 + 运行期 `BASIS_DEV_MODE=1` 开关 + `scripts/test-ios-ui.sh` 双 SDK 编译与 `_moonbit_init == 1` | 已完成（`origin/main` `bb2c229` 最终复验通过） |
| **编号要求 3**（跨代动态库符号隔离与卸载排空洁净度，承重：核心目标 1） | `RTLD_NOW \| RTLD_LOCAL` + 缓存 runtime/stub `.o` + `basis_ui_unregister_wake_all` + `basis_ui_dispose`（`is_clean==1 && is_strictly_clean==1`）+ `basis_text_pool_is_clean` + `dlclose==0` 连续 10 轮 | 已完成（`origin/main` `bb2c229` 最终复验通过） |
| **编号要求 4**（零 Python / 零 `npm` 外部运行依赖与外部工程只读纪律，承重：核心目标 1） | `scripts/preview-ios-ui.sh` 在前置毒化 `python3`/`npm` 假命令的 `PATH` 下端到端运行 + `chmod -R a-w` 只读仓外工程/资产 + 默认 `<external-mod>/assets` 自动挂载 + `asset://` 非法路径拦截 | 已完成（`origin/main` `bb2c229` 最终复验通过） |
| **编号要求 5**（状态重放有界合并与结构变更容错，承重：核心目标 2） | `BasisUIDevReplay` 合并/上限单测 + `test-ios-preview.sh` 复合交互重放、异步图片衔接与删改节点容错零崩溃验证 | 已完成（`origin/main` `bb2c229` 最终复验通过） |
| **编号要求 6**（原生 Dev HUD 几何单一权威与命中隔离，承重：核心目标 3） | `businessContainerView` 视图树分离（`activeViewCount`/`root_children` 零变化）+ 折叠穿透 + 真实 UIKit/CoreText 读数 + `modalA11yIsolate` 活跃层 `< 44×44pt` 审计 | 已完成（`origin/main` `bb2c229` 最终复验通过） |
| **编号要求 7**（自动化回归套件、统一门禁接线、文档同步与三平台 CI 合入 `main`） | `scripts/test-ios-preview.sh`（含负向判别自检）接入 `scripts/test-native-hosts.sh`（macOS）+ `bash scripts/ci.sh` 全绿 + 文档更新 + PR 三平台 CI 全绿合入 `main` | 已完成（PR #17 三平台全绿合入 `origin/main` `bb2c229`） |

**完成定义**：全部核心目标契约（`C-01`–`C-03`）通过，全部风险（`R-01`–`R-06`）已退休，全部里程碑（`M-01`–`M-05`）状态为 `已完成`，`origin/main` 干净克隆最终核验通过。

## 3. 决定登记

### D-01：iOS 宿主双模 C-ABI 后端函数表（`BasisUIBackend`），零改动 `src/ui/` 与 `src/ui_native/`
- **结论**：在 `platforms/ios_ui/` 新增 `BasisUIBackend.{h,m}`，将 `BasisUIHost` / `BasisUIHostViewController` 对底层 MoonBit 运行时与 `basis_ui_*` 的 16 个 C-ABI 调用（`moonbit_init`、`moonbit_make_bytes_raw`、`moonbit_decref`、`basis_ui_install`、`basis_ui_register_wake`、`basis_ui_unregister_wake`、`basis_ui_unregister_wake_all`、`basis_ui_select_root`、`basis_ui_mount`、`basis_ui_enqueue_event`、`basis_ui_canvas_pointer`、`basis_ui_flush`、`basis_ui_reconnect`、`basis_ui_reconnect_ext`、`basis_ui_dispose`、`basis_ui_stat`）统一经 `BasisUIBackend` 分发。非开发态与 `iphoneos` 真机构建走静态符号表 `BasisUIBackendStatic()`（零 `dlopen` 引用、`_moonbit_init == 1` 不变）；仅在 `#if TARGET_OS_SIMULATOR` 且运行期环境变量 `BASIS_DEV_MODE=1` 时启用 `BasisUIBackendLoadDylib(path)`，以 `dlopen(path, RTLD_NOW | RTLD_LOCAL)` 加载独立 `app_vN.dylib`（内含 `entry_vN.o` 及预编译缓存的 `runtime.o`/`backtrace.o`/`utf.o`/`env.o`/`stub.o`），并校验解析符号地址严格不同于宿主静态符号。
- **理由**：`src/ui_native/` 现有 16 个符号已完全覆盖生命周期、唤醒与字节缓冲分配，零修改 `src/ui_native/` 与 `src/ui/` 即可天然保证编号要求 1（门面零漂移）和现有 C11/Android/iOS ABI 零变动；Darwin 双层命名空间 + `RTLD_LOCAL` 彻底隔离各代 MoonBit 运行时堆、全局静态状态与 `stub.c` 回调槽位。
- **证据位置**：`docs/ios-sim-hot-reload/evidence/d0/exp1_dylib_build_and_sim_dlopen.txt`（同进程静态链接 `libbasis_ui_static.a` 下连续 10 轮 `dlopen`/`dlsym`/`dispose`/`dlclose` 全绿，PID 恒定、`pool_clean=1`、`leaked=0`、`dlclose=0`）。
- **被否替代方案**：① 修改 `src/ui_native/stub.c` 导出单一结构指针表（会破坏 `check-ui-abi.sh` 精确符号集合且无必要）；② 宿主动态链接 `libbasis_ui.dylib` 替换静态链接（会破坏生产构建与 `iphoneos` 静态归档形态）。
- **若错了的返工后果**：需重构 `BasisUIHost` 全部 C-ABI 调用点及 `scripts/preview-ios-ui.sh` 产物格式（已在立项期由实验 1 & 2 实证排除）。

### D-02：基于 `MOON_CC` 零成本垫片与隔离 `--target-dir` 的亚 2 秒增量 `.dylib` 构建流水线
- **结论**：`scripts/preview-ios-ui.sh` 为每个预览会话创建独立工作目录（默认 `_build/preview/<key>/`），包含：① 一次性预编译缓存的 `iphonesimulator` `runtime.o`/`backtrace.o`/`utf.o`/`env.o`/`stub.o`；② 独立 `--target-dir` 与 `ccbin/{cc,ar}` 零成本垫片（设置 `MOON_CC=<ccbin>/cc` 执行 `moon build --target native --release --deny-warn --target-dir <session_target>`，仅触发 `moonc` 增量生成 `.c` 而跳过多余的 7.5 秒宿主机 `clang -O2` 编译，且绝不污染主仓 `_build/native/`）；③ 以 `clang -O0 -target <arch>-apple-ios16.0-simulator` 编译生成 `.c`、链接缓存 `.o` 输出 `-dynamiclib -install_name @rpath/app_v<N>.dylib` 并 `codesign --force --sign -`。文件监听由 `tools/basis_tool` 新增的原生 MoonBit 子命令 `watch-snapshot` 驱动（纯 POSIX `opendir`/`stat` 遍历），全程零 `python3`、零 `npm`。
- **理由**：立项期实测发现 `moon build --debug` 不发射 `.c` 文件（仅输出宿主 LLVM `.o`），而直接 `moon build --release` 会耗时 7.9s 在无用的 macOS 宿主 `-O2` 编译上；通过 `MOON_CC` 垫片 + `--target-dir` + 缓存 `.o` + `clang -O0`，增量构建总耗时由 8.9s 降至 **1.47s 中位数**（远低于 `<= 3s` 目标，较 21.7s 全量重装提速 14.7×）。
- **证据位置**：`docs/ios-sim-hot-reload/evidence/d0/exp1_dylib_build_and_sim_dlopen.txt`（5 次增量实测 `1.471s / 1.480s / 1.463s / 1.478s / 1.465s`）与 `docs/ios-sim-hot-reload/evidence/d0/exp3_baseline_and_container.txt`（`repo_build_unpolluted=1`）。
- **被否替代方案**：① 使用 `moon build --debug`（实测不生成 `.c`，无法交叉编译到 `iphonesimulator`）；② 每次重建调用 `scripts/build-ui-root.sh`（每次新建 `mktemp -d` 导致全量重编与宿主 `-O2`，耗时 >10s）。
- **若错了的返工后果**：增量热更新延迟超标（>3s）或污染主仓 `_build/` 导致 CI 失败（已在实验 1 & 3 排除）。

### D-03：基于模拟器应用数据容器的原子文件信箱通道与热资产覆盖机制
- **结论**：宿主机 `preview-ios-ui.sh` 通过 `xcrun simctl get_app_container <udid> <bundle_id> data` 定位运行中应用的数据容器目录 `<data>/Library/Caches/BasisPreview/`，将签名后的 `app_v<N>.dylib` 与过滤复制后的外部资产目录 `assets_v<M>/` 写入该容器，并通过临时文件 + POSIX `mv` 原子更新 `manifest.txt`（含 `seq`、`dylib`、`assets_seq`、`assets_dir`、`build_error`）。模拟器端仅在 `#if TARGET_OS_SIMULATOR` 且 `BASIS_DEV_MODE=1` 时以轻量 `dispatch_source_t` 定时器（50ms 间隔 `stat` 检测 `manifest.txt` 与可选自动化命令信箱 `cmd.txt`）响应热重载、资产刷新、错误横幅展示及测试自动化命令，并原子回写 `ack.json` / `cmd_resp.json`。`BasisUIHost` 在开发态支持 `devAssetsDir` 覆盖路径：解码 `asset://` 时严格校验安全相对路径后优先读取 `devAssetsDir/<relPath>`；资产版本变更时清空旧请求缓存并重新触发活跃 `BasisUIImageView` 异步解码，零重编即可实时更新图片。
- **理由**：严格在应用自身沙盒数据容器内读写，100% 兼容 iOS Simulator 沙盒与 GitHub Actions `macos-latest` 无头 runner，无 TCP 端口冲突与 macOS 防火墙弹窗，且外部 `--external-mod` 与 `--assets-dir` 严格只读零写入。
- **证据位置**：`docs/ios-sim-hot-reload/evidence/d0/exp3_baseline_and_container.txt`（`app_data_container` 定位成功且 `container_writable_from_host=1`）。
- **被否替代方案**：① 在模拟器进程内监听 `127.0.0.1` HTTP 端口（需额外 socket 解析、存在端口争用与防火墙提示风险）；② 让模拟器直接读取宿主机任意路径（受未来 Simulator 沙盒收紧影响，且不符合 Task 降级分支首选沙盒容器的建议）。
- **若错了的返工后果**：需更换宿主-模拟器 IPC 传输层，但不影响 `.dylib` 加载、重放与 Dev HUD 核心逻辑。

### D-04：热重载严格卸载排空顺序与有界确定性交互重放（`BasisUIDevReplay`）
- **结论**：在 `platforms/ios_ui/BasisUIDevReplay.{h,m}` 实现仅开发态启用的事件录制与重放器。
  - **严格热切换排空顺序**：停用旧 `wakeBox` -> `oldBackend.basis_ui_unregister_wake_all(oldInst)` -> `[oldHost destroyAllViews]` -> `oldBackend.basis_ui_dispose(oldInst)`（核验返回 `1`，即 `is_clean==1 && is_strictly_clean==1`）-> 核验 `[oldHost isPoolClean]` 且 `[oldHost deinitPool] == 0` -> `dlclose(oldBackend.dlHandle) == 0` -> 装载新 `BasisUIBackend` -> 以当前环境（含 Dev HUD Dark Mode / `fontScale` 覆盖）挂载首帧 -> 按序重放事件 -> 刷帧。
  - **录制范围与有界合并**：在 `BasisUIHost` 处于 `devMode && !replaying` 时拦截用户驱动事件：`PRESS`、`POINTER_DOWN/UP/CANCEL`、`TEXT_INPUT_SNAPSHOT/FOCUS/SUBMIT`、`SCROLL_CHANGED`、`NAV_TRANSACTION`、`CANVAS_A11Y_ACTION` 及同步 `canvas_pointer`（不录制 `IMAGE_LOADED`/`IMAGE_FAILED`/`ENVIRONMENT_CHANGED`，由新代自动重新解码图片并套用当前环境）。每条记录保存 `(viewId, viewKind, a11yLabel, payload)`。对同一目标连续的 `TEXT_INPUT_SNAPSHOT`、`SCROLL_CHANGED`、`NAV_TRANSACTION(PROGRESS)`、画布 `POINTER_MOVE` 原地合并；已取消的 `NAV_TRANSACTION(START..CANCEL)` 抵消移除；录制队列上限 `512` 条防止线性恶化。
  - **跨代容错解析与分步刷帧**：重放每条事件时先按 `(viewId, viewKind, a11yLabel)` 精确匹配，若节点因代码删改发生 ID 漂移则按 `(a11yLabel, viewKind)` 回退匹配；仍不存在则安全跳过并累计 `skippedReplayEvents`（绝不崩溃/死锁）。每重放一条事件即重签当前 `hostGen`、递增 `event_seq`（文本快照重签 `input_version = localVersion + 1`）并同步 `tickInstance`，确保推入深层路由/抽屉后新挂载的子节点可供后续事件解析。
- **理由**：与 `BasisUIHost` 既有 `"BAUE"` 上行协议和 `basis_ui_dispose` 严洁净门禁完全对齐，无需在 MoonBit 侧增加序列化状态钩子即可实现 100% 业务零侵入状态保持。
- **证据位置**：`platforms/ios_ui/BasisUIHost.m`（全部上行事件均经统一方法入队）与 `docs/ios-sim-hot-reload/evidence/d0/exp1_dylib_build_and_sim_dlopen.txt`（跨代 `PRESS` 重放后状态与文本准确推进）。
- **被否替代方案**：要求业务在 MoonBit 侧手工实现 `Serialize/Deserialize` 状态快照（违背外部业务工程零侵入目标）。
- **若错了的返工后果**：仅局限于 `BasisUIDevReplay.{h,m}` 与 `BasisUIHost` 录制钩子，不波及 `.dylib` 机制或 Dev HUD。

### D-05：独立容器隔离的 100% 原生 UIKit Dev HUD（`BasisUIDevHUD`）与活跃交互层 `< 44×44pt` 审计
- **结论**：在 `platforms/ios_ui/BasisUIDevHUD.{h,m}`（`#if TARGET_OS_SIMULATOR` 编译隔离）实现原生 UIKit 调试浮层。开发态下 `BasisUIHostViewController` 在 `self.view` 下创建独立全屏子视图 `businessContainerView` 作为 `BasisUIHost.rootContainerView`，并将 `BasisUIDevHUDView` 作为兄弟视图叠放于其上（非开发态维持原状零额外视图，零 HUD 挂载）。
  - **视图树与命中隔离**：`BasisUIHost` 全量清理或 `FULL_SYNC` 仅作用于 `businessContainerView`，绝不销毁 HUD，且 `activeViewCount` 与 `root_children` 100% 不受 HUD 影响。`BasisUIDevHUDView` 覆写 `hitTest:withEvent:`：折叠态仅边缘悬浮胶囊命中，其余区域返回 `nil` 100% 穿透业务视图。
  - **单一权威检查器**：线框叠加与点选检查直接读取真实 `BasisUINodeView`（`frame`、父容器四向间距标尺、`viewId`、`viewKind`、`accessibilityLabel`、背景/描边 RGBA、圆角、不透明度），对 `BasisUITextView`/`BasisUIButtonView` 直接借 `basis_text_pool_get` 读取 `BasisUICoreTextParagraph` 实测 `fontSize`/`lineCount`/`width`/`height`/`fontWeight`。
  - **`< 44×44pt` 热区审计**：前序遍历业务树，严格跳过 `a11yIsolated == YES`、`hidden == YES`、`alpha <= 0.01`、关闭态 `BottomSheet`/`ModalDialog` 及 `NavStack` 非活跃页子树，仅审计当前活跃交互层内的可交互控件（`Button`、`TextField`、`MultilineTextField`、`CanvasView` 及开启 `pointerEventsEnabled` 的非纯模态容器节点），标红所有 `w < 44pt || h < 44pt` 控件。
  - **实时环境覆盖**：Dark Mode（`Auto`/`Light`/`Dark`）与 `fontScale`（`System`/`0.85`/`1.0`/`1.25`/`1.5`/`2.0`）状态持久化在 `BasisUIHostViewController`，切换时立即驱动 `syncEnvironmentNow` 触发响应式重排，并在后续热重载后自动保持。
- **理由**：利用 `BasisUIHost.m` 已有的 `destroyAllViews` 容器语义与 `BasisUISyncParentBottomSheetIsolation` 的 `a11yIsolated` 权威状态，确保零重复推导、零计数污染。
- **证据位置**：`platforms/ios_ui/BasisUIHost.m` L1065/L1532/L2369、`platforms/ios_ui/BasisUIViews.m` L124–L133/L2337–L2410。
- **被否替代方案**：将 HUD 视图直接挂在 `BasisUIHost.rootContainerView` 中（会被 `FULL_SYNC`/`destroyAllViews` 误删）；或靠 MoonBit 侧输出调试 JSON（非真实 UIKit/CoreText 几何权威）。
- **若错了的返工后果**：局限于 `BasisUIDevHUD.{h,m}` 与 `BasisUIHostViewController` 少量装配代码。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 消除方式与分支 | 归属里程碑 | 状态 |
|---|---|---|---|---|---|
| `R-01` | iOS 27.2 Simulator 进程内同静态宿主共存时 `dlopen(RTLD_NOW\|RTLD_LOCAL)` 双层命名空间隔离、10 轮 `dlclose` 稳定性与增量 `.dylib` 编译延迟是否 `<= 3s` | `D-01`、`D-02` | 立项期实测 5 次增量构建中位 `1.471s`，真实 Simulator 10 轮静态+动态共存 `dlopen`/`dispose`/`dlclose` 全绿、PID 恒定、0 泄漏（`evidence/d0/exp1_dylib_build_and_sim_dlopen.txt`） | 立项期 | **已退休** |
| `R-02` | iOS 27.2 Simulator 应用数据容器宿主机读写权限及 `MOON_CC` + `--target-dir` 是否污染主仓 `_build/native/` | `D-02`、`D-03` | 立项期实测 `simctl get_app_container ... data` 可直接读写（`container_writable_from_host=1`），`--target-dir` 隔离 `repo_build_unpolluted=1`（`evidence/d0/exp3_baseline_and_container.txt`） | 立项期 | **已退休** |
| `R-03` | 完整 UIKit/CoreText `BasisUIHostViewController` 进程内连续 10 轮热切 `app_vN.dylib`、异步 `asset://` 替换重解码及编译失败横幅恢复的端到端稳定性 | `D-01`、`D-03` | 在 `M-01` 真实 Simulator 上通过 `scripts/test-ios-preview.sh` 实测 10 轮热切、编译错误注入/修复与 `badge.png` 尺寸变更热刷新（`evidence/cycle-2/verifier-clean-clone.txt`：`pid=965` 恒定、`median=1666ms`、`clean_dispose=1 pool_clean=1 dlclose_ok=1`、容器残留 `.dylib=1`、`assets_v1` 已清理） | `M-01` | **已退休** |
| `R-04` | 零 `python3`/零 `npm` 的 `basis_tool watch-snapshot` 在只读锁定（`chmod -R a-w`）仓外多包工程上的变更检出准确度与防抖稳定性 | `D-02` | 在 `M-01` 用前置毒化 `python3`/`npm`（退出码 `99`）的 `PATH` 驱动 `scripts/preview-ios-ui.sh --external-mod ... --watch`（`evidence/cycle-2/verifier-clean-clone.txt`：`lstat` 纳秒级 `st_mtimespec` + `st_size` + `st_ino` 指纹检出 100% 准确，`python_used=0 npm_used=0`） | `M-01` | **已退休** |
| `R-05` | 跨代重放时 `TextField` `localVersion` 同步、`ScrollView` 原生偏移还原与深层 `NavigationStack` + `BottomSheet` 复合事件顺序稳定性 | `D-04` | 在 `M-02` 真实 Simulator 上通过 `scripts/test-ios-preview.sh`（复合深层 `NavStack` + `ScrollView` + `BottomSheet` + `TextField` + `asset://` 热重载保态、ID 漂移回退、删节点容错与重置回首屏）及 `BasisUIHostTests` 复验通过（`evidence/cycle-3/verifier-clean-clone.txt`：`replayed=4 skipped=0 fallback=4 scroll_y=180 text=DeepHello42 asset_loads=4`、`M02_DELETED_NODE_TOLERANCE_OK replayed=3 skipped=1`、`M02_RESET_STATE_OK`） | `M-02` | **已退休** |
| `R-06` | Dev HUD 折叠态命中穿透、`BasisUIHost.activeViewCount` 零污染、以及 `< 44×44pt` 审计在 `NavigationStack`/`BottomSheet`/`ModalDialog` `modalA11yIsolate` 下的正反例精确度 | `D-05` | 在 `M-03` 通过 `BasisUIHostTests`（3 项新增 HUD 单测：非开发态零挂载/容器与命中穿透、单一权威几何/CoreText、`BottomSheet`/`ModalDialog`/`NavStack`/祖先链隔离审计与持久环境覆盖）与 `scripts/test-ios-preview.sh --phase m03`（`evidence/cycle-4/verifier-clean-clone.txt`：`M03_INSPECT_OK views=10 id=4 card_border=#2563ebff(2) frame=8,8,244x48 lines=2 font_size=20 text_w=94.89`、`M03_AUDIT_ISOLATION_OK sheet=1 modal=1 closed_restore=1`、`M03_ENV_OVERRIDE_OK dark=#111827ff font_size=20->30 text_w=94.89->141.52`、`M03_PASS pid=17676 views=10 font_size=20->30`）独立复验通过 | `M-03` | **已退休** |

## 5. 验收契约

### 契约 C-01：iOS 模拟器进程内快速热重载与外部多包工程零侵入接入（对应核心目标 1、编号要求 1–4）
- **适用条件与应有结果**：在 macOS + 可用 iOS Simulator 环境下，对内置根、`--custom` 单文件根与只读锁定（`chmod -R a-w`）的仓外多包工程执行 `scripts/preview-ios-ui.sh`（无 `python3`/`npm`），首次安装启动后，连续执行源码修改、编译错误注入/修复、`assets/` PNG 替换及 10 轮连续热重载；全程模拟器进程 `PID` 恒定，热更新阶段 `xcodebuild` 与 `simctl install` 调用次数为 `0`，真实 UIKit 属性与图片尺寸更新生效，每轮 `clean_dispose=1`/`pool_clean=1`/`dlclose_ok=1`，单次增量编译+热切换耗时显著快于全量重装（目标 `<= 3s`）；同时 `scripts/test-ios-ui.sh`（含 `iphoneos` SDK 与 `_moonbit_init == 1`）、`scripts/check-ui-facade.py` 与 `scripts/test-external-app.sh` 零回归。
- **结束依据**：`scripts/test-ios-preview.sh` 核心目标 1 用例与既有 iOS/门面/外部工程门禁全绿且无阻塞缺陷。
- **人口的权威来源**：`scripts/preview-ios-ui.sh` 入口模式集合（内置根、`--custom`、`--external-mod` 含自动/显式 `--assets-dir`）、`scripts/test-ios-ui.sh` 双 SDK 目标集合（`iphoneos`、`iphonesimulator`）及 `scripts/check-ui-facade.py` 定义的公开符号与锁定文件集合。
- **信任基**：macOS `clang`/`codesign`/`xcodebuild`/`xcrun simctl`、`moonc v1.0.0-rc2` 及仓库既有 CI 门禁。
- **未知即失败**：任何无法解析的 `ack.json` 字段、缺失的 `PID`/清理标记、非法 `asset://` 路径或未识别的门面符号均直接判失败退出非零。
- **残余容忍**：`0`（抄录自 Task 价值判断）。
- **资格化方式**：`scripts/test-ios-preview.sh` 含负向判别自检（向校验器注入伪造 `PID` 变化、非零 `xcodebuild` 热更新计数或 `pool_clean=0`，确认校验器非零失败），以及 `python3 scripts/check-ui-facade.py --self-test-mutations`（17 项负向变异全拒）。
- **立项期真实切片运行**：
  - 切片 1（`docs/ios-sim-hot-reload/evidence/d0/exp1_dylib_build_and_sim_dlopen.txt`）：仓外 2 包工程 5 次增量构建 + 10 轮真实 iOS Simulator 静态+动态共存 `dlopen`/`dlsym`/`dispose`/`dlclose` -> **通过 10、失败 0、未知 0**；实际处理成员数 10 轮（增量构建样本 5 次），单位成本：**增量构建中位 `1.471s`**，单轮 Simulator `dlopen`+`flush`+`dispose`+`dlclose` **`< 0.05s`**。
  - 切片 2（`docs/ios-sim-hot-reload/evidence/d0/exp3_baseline_and_container.txt`）：基线 `scripts/build-ios-ui.sh --smoke-test` + `simctl get_app_container` + `scripts/test-ui-native.sh --c11-only` -> **通过 3、失败 0、未知 0**；单位成本：全量构建+烟测 `21.664s`，C11 套件 `~8s`。

### 契约 C-02：热重载跨代确定性交互状态保持（对应核心目标 2、编号要求 5）
- **适用条件与应有结果**：在开发态 iOS Simulator 宿主上执行复合交互（推入深层 `NavigationStack` 页面、打开 `BottomSheet`、在 `TextField` 输入文本并滚动 `ScrollView`）后修改源码样式与按钮文案触发热重载，断言无需二次点击即停留在同一深层页面与打开的 `BottomSheet`、输入框文本与滚动偏移保留且新样式/新文案生效；修改源码删除已交互节点再热重载，断言 `skipped_events >= 1` 且零崩溃正常渲染；触发「重置状态」后清空录制并回到初始首屏；高频同类事件录制满足有界合并与 `512` 上限。
- **结束依据**：`BasisUIHostTests` 重放合并单测与 `scripts/test-ios-preview.sh` 复合重放/删节点容错/重置全绿。
- **人口的权威来源**：`platforms/shared/basis_ui_wire.h` 中全部用户交互类 `basis_ui_uplink_kind_t`（`PRESS`、`POINTER_*`、`SCROLL_CHANGED`、`TEXT_INPUT_SNAPSHOT/FOCUS/SUBMIT`、`NAV_TRANSACTION`、`CANVAS_A11Y_ACTION`）与同步 `basis_ui_canvas_pointer`。
- **信任基**：既有 `basis_ui_wire` C11 编解码与 `BasisUIHost` 既有 `"BAUE"` 上行处理语义。
- **未知即失败**：未归类的新增上行事件类型或重放目标状态缺失判失败。
- **残余容忍**：`0`（抄录自 Task 价值判断）。
- **资格化方式**：对比热重载前后深层路由/抽屉/文本/滚动快照，并做负向判别自检（向快照校验器注入状态丢失或崩溃标记确认拒收）。
- **立项期真实切片运行**：
  - 切片（`docs/ios-sim-hot-reload/evidence/d0/exp1_dylib_build_and_sim_dlopen.txt` & `exp3_baseline_and_container.txt`）：跨 10 个独立 `.dylib` 代重放 `BASIS_UI_UPLINK_PRESS` 事件（`10/10` 命中计数推进）+ Q-01/Q-02/Q-03 既有 52 步上行交互黄金对账 -> **通过 62、失败 0、未知 0**；单位成本：单步事件编码+重放+刷帧 `< 0.01s`。完整 `NavStack`+`BottomSheet`+`TextField`+`ScrollView` 热重载重放将在 `M-02`（`R-05`）验收。

### 契约 C-03：100% 原生 UIKit 实时样式调试浮层（对应核心目标 3、编号要求 6）
- **适用条件与应有结果**：① 默认非开发模式下 `BasisUI.app` 中无任何 Dev HUD 视图存在；② 开发模式下折叠态 HUD 不改变 `activeViewCount` 与 `root_children`，悬浮胶囊外 100% 穿透业务视图；③ 点选检查返回的节点 `frame`、`viewId`、`viewKind`、`a11yLabel`、色值与 CoreText `fontSize`/`lineCount`/尺寸与真实 `BasisUINodeView` / `BasisUICoreTextParagraph` 逐字段一致；④ `< 44×44pt` 热区审计精确检出活跃交互层违规控件并排除被 `modalA11yIsolate` 遮挡的背景层控件；⑤ 切换 Dark Mode 与 `fontScale` 立即触发业务树响应式重排且在热重载后保持覆盖设置。
- **结束依据**：`BasisUIHostTests`（非开发零挂载 + HUD 单测）与 `scripts/test-ios-preview.sh`（实时点选/热区正反例/环境覆盖持久性）全绿。
- **人口的权威来源**：`platforms/shared/basis_ui_wire.h` 全部 14 种 `basis_ui_view_kind_t` 及 `platforms/ios_ui/BasisUIViews.m` 中 `a11yIsolated` / `wantsDirectTouchHits` 可交互控件判定规则。
- **信任基**：UIKit 视图层级、`BasisUISyncParentBottomSheetIsolation` 既有模态隔离逻辑与 `BasisUITextParagraph` CoreText 测量结果。
- **未知即失败**：任何未覆盖的 `basis_ui_view_kind_t`（编译期 `-Wswitch-enum` + `-Werror` 强制）或无法核对的几何/审计字段均判失败。
- **残余容忍**：`0`（抄录自 Task 价值判断）。
- **资格化方式**：正反例对比（同一 `< 44pt` 背景按钮在模态打开前须被检出、模态打开后须被排除），及负向自检（向审计校验器注入含背景隔离节点的违规结果确认拒收）。
- **立项期真实切片运行**：
  - 基线切片（`docs/ios-sim-hot-reload/evidence/d0/exp3_baseline_and_container.txt`）：非开发态 `BasisUI.app` 真机模拟器挂载（`views=15`、`0` 个 HUD 视图）+ 既有 `check-ui-facade.py`（17 项负向变异全拒） -> **通过 2、失败 0、未知 0**；单位成本：单次模拟器安装+挂载烟测 `~4s`（不含首次编译）。开发态 HUD 实测将在 `M-03`（`R-06`）验收。

## 6. 圈计划

| 里程碑 | 覆盖要求 | 前置 | 退休风险 | 进度量 | 预计圈数及依据 | 状态 |
|---|---|---|---|---|---|---|
| `M-01` 进程内 `.dylib` 热重载竖切片与 `preview-ios-ui.sh` | 核心目标 1，要求 1–4 | 无 | `R-03`, `R-04` | `m01_checks_passed(up)`（0→6） | 3 圈（2 步实现 + 1 圈修复缓冲；实测 2 圈完成） | 已完成 |
| `M-02` 跨代确定性交互状态录制与容错重放 | 核心目标 2，要求 5 | `M-01` | `R-05` | `m02_replay_scenarios_passed(up)`（0→5） | 2 圈（1 步实现 + 1 圈缓冲；实测 1 圈完成） | 已完成 |
| `M-03` 100% 原生 UIKit Dev HUD & 几何/热区检查器 | 核心目标 3，要求 6 | `M-02` | `R-06` | `m03_hud_checks_passed(up)`（0→5） | 2 圈（1 步实现 + 1 圈缓冲；实测 1 圈完成） | 已完成 |
| `M-04` 完整回归套件、负向自检、统一门禁接线与文档同步 | 要求 1、7 | `M-03` | 无 | `m04_gate_checks_passed(up)`（0→4） | 1 圈（1 步收口 + 本机全量 `ci.sh`；实测 2 圈完成） | 已完成 |
| `M-05` PR 创建、三平台 GitHub Actions 全绿与合入 `main` | 要求 7，任务特定说明 | `M-04` | 无 | `m05_ci_platforms_green(up)`（0→4） | 1 圈（PR + 3 平台 CI + merge；实测 1 圈完成） | 已完成 |

### M-01 详述（首期竖切片）
- **可观察结果**：`scripts/preview-ios-ui.sh`（支持默认根、`--custom`、只读 `--external-mod` + 自动/显式 `--assets-dir`、零 `python3`/`npm`）一次安装拉起模拟器后，`--watch` 修改 `.mbt` 在目标 `<= 3s` 内完成进程内 `.dylib` 热重载且 `PID` 不变、热更新阶段 `xcodebuild`/`simctl install` 为 `0`；注入编译错误不崩溃、修复后自动恢复；替换 `assets/` 图片实时刷新解码尺寸；连续 10 轮热重载 `clean_dispose=1`/`pool_clean=1`/`dlclose_ok=1`；`scripts/test-ios-ui.sh`（双 SDK + `_moonbit_init == 1`）零回归。
- **验收命令**：`bash scripts/test-ios-preview.sh --phase m01`（或全量当前已实现用例）、`bash scripts/test-ios-ui.sh`、`python3 scripts/check-ui-facade.py`。
- **量反映不了的完成条件**：`git diff` 零触碰 Phase 1 锁定清单与 `src/ui/`、`src/ui_native/`；`.deps/*` 零污染；增量热重载实测耗时记录在证据中。
- **初始步划分**：
  - `M-01-S1`：在 `platforms/ios_ui/` 落地 `BasisUIBackend.{h,m}`、`BasisUIHost` 双模后端与 `devAssetsDir` 资产覆盖重解码、`BasisUIHostViewController` 开发态信箱监听/安全排空热切/编译错误横幅、`BasisUI.xcodeproj` 接线，并确保 `scripts/test-ios-ui.sh`（含 `iphoneos` 真机 SDK 与 `_moonbit_init == 1`）全绿。
  - `M-01-S2`：在 `tools/basis_tool/` 新增零 Python 监听/校验子命令（`watch-snapshot` 等），实现 `scripts/preview-ios-ui.sh`（`MOON_CC` 垫片 + `--target-dir` + 缓存 `.o` + `--watch`/`--no-open` + 只读 `--external-mod` + 默认 `<external-mod>/assets` 自动挂载 + `asset://` 路径校验），编写 `scripts/test-ios-preview.sh` M-01 端到端验收（含前置 `python3`/`npm` 毒化检验、只读外部工程、错误注入恢复、资产热刷、10 轮热切洁净度）并跑通。

### M-02 详述
- **可观察结果**：开发态自动录制全部交互上行事件并执行有界合并与 `512` 上限控制；热重载后自动按序重放至深层 `NavigationStack` + 打开的 `BottomSheet` + `TextField` 文本 + `ScrollView` 偏移且新样式/文案生效；删减旧节点容错零崩溃；触发重置准确回到初始首屏。
- **验收命令**：`bash scripts/test-ios-ui.sh`（含新增重放单测）、`bash scripts/test-ios-preview.sh`（含 M-01 + M-02 用例）、`python3 scripts/check-ui-facade.py`。
- **量反映不了的完成条件**：热重载后异步 `asset://` 图片正常重解码无陈旧 `requestId` 泄漏；非开发态零录制开销。
- **初始步划分**：
  - `M-02-S1`：实现 `platforms/ios_ui/BasisUIDevReplay.{h,m}` 并接入 `BasisUIHost` / `BasisUIHostViewController`（含开发态命令信箱 `press`/`text_input`/`scroll`/`nav_tx`/`reset_state`/`snapshot`），在 `BasisUIHostTests.m` 补齐合并/上限/回退单测，在 `scripts/test-ios-preview.sh` 补齐深层复合交互热重载重放、删节点容错与重置回首屏端到端断言。

### M-03 详述
- **可观察结果**：非开发态零 HUD 视图；开发态 `businessContainerView` 与 `BasisUIDevHUD` 严格分离（`activeViewCount`/`root_children` 不变、折叠态胶囊外 100% 穿透）；展开后支持线框叠加、点选检查（与真实 `BasisUINodeView.frame` 与 `BasisUICoreTextParagraph` 逐字段一致）、`< 44×44pt` 模态隔离感知热区审计、以及即时生效且跨热重载保持的 Dark Mode / `fontScale` 环境覆盖与重载/重置按钮。
- **验收命令**：`bash scripts/test-ios-ui.sh`（含非开发零挂载与 HUD 几何/热区单测）、`bash scripts/test-ios-preview.sh`（含 M-01 + M-02 + M-03 全套用例）、`python3 scripts/check-ui-facade.py`。
- **量反映不了的完成条件**：编译期 `-Wall -Wextra -Werror -Wswitch-enum` 零警告；`iphoneos` 真机 SDK 零引用模拟器专用 HUD/dlopen 代码。
- **初始步划分**：
  - `M-03-S1`：实现 `platforms/ios_ui/BasisUIDevHUD.{h,m}` 并接入 `BasisUIHostViewController`（容器分离 + 持久环境覆盖 + HUD 控制命令），在 `BasisUIHostTests.m` 新增非开发零 HUD 与开发态 HUD 单测，在 `scripts/test-ios-preview.sh` 补齐点选几何一致、`< 44×44pt` 模态正反例审计、Dark Mode/`fontScale` 实时重排及跨热重载持久性断言。

### M-04 详述
- **可观察结果**：`scripts/test-ios-preview.sh` 覆盖内置根与只读外部多包工程、全部三大核心目标与至少 1 项负向判别自检，在 macOS 下接入 `scripts/test-native-hosts.sh` 并兼容 `scripts/test-host-failures.sh`；本机 `bash scripts/ci.sh` 零警告全绿；四份文档同步完成且无私有绝对路径。
- **验收命令**：`bash scripts/ci.sh`（全量 7/7 阶段，含 `test-ios-preview.sh`、`test-ios-ui.sh`、`test-external-app.sh`、`test-host-failures.sh`、`check-ui-facade.py`）。
- **量反映不了的完成条件**：`grep` 检查文档中不含本机 `/Users/` 私有路径；`.deps/*` 全部干净。
- **初始步划分**：
  - `M-04-S1`：补齐 `scripts/test-ios-preview.sh` 内置根检查与负向判别自检，接线 `scripts/test-native-hosts.sh`（macOS），同步更新 `docs/ui-v2/run.md`、`docs/mobile-architecture-overview.md`、`docs/agent-project-profile.md`、`README.mbt.md`，运行完整 `bash scripts/ci.sh` 全绿。

### M-05 详述
- **可观察结果**：分支合并最新 `origin/main` 并推送，创建正式 PR，GitHub Actions `ubuntu-latest`、`macos-latest` 与 `ubuntu-24.04`（Android API 35）三平台全绿，合入 `main` 且不删除分支，验收者在 `origin/main` 干净克隆上最终复验通过。
- **验收命令**：`gh pr checks ios-sim-hot-reload --watch` 全绿、`gh pr view ios-sim-hot-reload --json state,mergeCommit` 为 `MERGED`、干净克隆 `origin/main` 核验。
- **量反映不了的完成条件**：严格遵循任务特定说明中的 PR 合并与终态记录同步纪律。
- **初始步划分**：
  - `M-05-S1`：合并 `origin/main`、推送 `ios-sim-hot-reload`、创建 PR、等待三平台 CI 全绿并执行 `gh pr merge ios-sim-hot-reload --merge`。

## 7. 估算与硬预算

- **预计总圈数 `C = 9`**（6 个计划步 + 3 圈缓冲）：
  - 实测单位成本参考（立项期实测，非假设）：单次增量 `.dylib` 构建 `1.471s`、单次独立 iOS `.app` 构建+烟测 `21.664s`、C11 门禁 `~8s`；估算参考（假设，将在 M-01 验收后按实测校准）：单步工作者墙钟 `10–20 min`、单圈验收者墙钟（含干净克隆 + Simulator XCTest/preview）`5–10 min`、复评频率 `<= 1 次/任务`。
  - 下一次估算核对点：`M-01` 完成验收后核对实际每步/每圈耗时。
- **用户硬预算（独立于估算，不可上调）**：
  - 付费验证上限：`0 美元`（来源：Task 价值判断；当前已用：`0 美元`）。
  - 残余容忍：`0`（来源：Task 价值判断）。
  - 外部运行依赖硬约束：`scripts/preview-ios-ui.sh` 与 `tools/basis_tool` 运行期零 `python3` / 零 `npm`（来源：Task 核心目标 1 与编号要求 4）。
  - 立项修订上限：`3` 轮（协议固定计数终止）。
