# Q-01 至 Q-09 移交核对

依[工作流](../../.github/workflows/ci.yml)固定三份上游源码和 MoonBit 版本。实际本机版本、当前平台条件及构建探测初见 [cycle-1](evidence/cycle-1/eligibility.txt)，交付版本 `cc7be6f` 的最终全量复核见 [cycle-5](evidence/cycle-5/eligibility.txt) 与[双平台三阶段支持范围矩阵](support-matrix.md)。既有日志只用于定位用例。当前本地代码未出现在远端跟踪分支及 origin 的引用头中，没有可匹配本次提交的托管作业记录。任务仅允许本地检查点，不触发推送或远端工作流。每阶段重新生成产物，从实际编译与报告对照。历史测试数仅作下限线索。

## 作业与设备准入

|待取证项|本次范围与阻塞|复验入口和恢复条件|
|---|---|---|
|Linux 托管作业|可在本地 Linux arm64 运行，不能从它推导 ubuntu-latest 托管结果|同一交付提交进入获授权的 CI 后，Node 22、指定 MoonBit 和三个固定 SHA 下执行 `bash scripts/ci.sh`。核对三后端发现清单、六根 C11 及负例|
|macOS 托管作业|本地 arm64 有 Xcode 和模拟器，设备目标仅无签名链接|macos-latest 同提交执行 `BASIS_IOS=required bash scripts/ci.sh`。逐项比对 XCTest 编译符号、实际执行记录、两类 SDK 产物、各阶段轨迹与退出|
|Android 专用作业|无已配置且接受许可的 SDK、NDK、Gradle、adb 或可运行的 Android 目标。仅桌面编译、JVM 与 JNI 可用|按[平台指南](../native-button-app/run.md#android)配置 JDK 17、Gradle 8.9、SDK 35、Build Tools 35.0.0、NDK 27.2.12479018、CMake 3.22.1。ubuntu-24.04 上在 API 35 Google APIs x86_64 模拟器运行 `BASIS_ANDROID=required bash scripts/ci.sh`，另在授权的 arm64-v8a 真机执行。检查 APK 中双 ABI、21 个 JNI 方法、7 个回调、单一运行时、实际加载、JUnit、每个源集的 XML 与发现清单、控件绘制和释放|
|iOS、Android 真机|iOS 仅有模拟器，未获双端物理设备、签名与测试授权|按各指南分别安装普通样例，记录匿名型号、系统、模式、刷新率与操作结果。先跑[按钮](buttons.md)，再按[阶段顺序](../mobile-architecture-overview.md#72-逐阶段提供运行证据)做编辑导航和画布。任何阶段缺实际证据均不能视为该阶段通过|
|自动填充与认证|仓库只提供合成夹具和示例配置。没有获准的测试身份、关联域、服务与双端隔离设备|按[认证移交](../credential-entry/run.md#q-10-追验)使用已获准环境。分别复验系统建议、平台选择器、服务确认、取消、超时或不可用、释放与迟到回复。不得使用生产身份或记录认证内容|

## 按阶段补查

|来源|跟随当前入口复跑的对象与判断|
|---|---|
|[Q-01 计数器](../native-button-app/run.md#q-10-追验清单)|counter 与 pairs 的首屏、单击、换色、连点、空闲、实际字形和几何、释放。两根各拒绝 14 个错误事件、60 个错误帧，挂卸 1000 次。补真实设备及独立原生对照|
|[Q-02 恢复](../frame-recovery/evidence/cycle-6/replay.md)|S1–S5 两种拒绝、双实例、重连、失效代数、换池、共享与延迟归还。每根 39 行恢复、FR02 的 176 个边界和 FR03 的 4 个标题。Android 补设备配置变化与旧回调，iOS 补物理旋转|
|[Q-03 编辑](../keyed-editor/run.md)|editor 93 条与 7 条交接。B 行输入 ni 保持真实候选，重排、拒后恢复、选“你”、光标 1、旧回写无效、切换或关根。分开记录系统输入法与控件 API 注入|
|[Q-04 窗口](../windowed-list/run.md)|千行与万行头插、变高、反向滚动、锚点、焦点离屏、拒绝重连和惯性。Android 两种密度 684 帧、54 次退出与实机密度 56 次边界。复查普通 windowed 可编辑、复用及不额外测量|
|[Q-05 图文](../adaptive-content/run.md)|A1–A6，键盘、旋转、安全区、图片异步及失败重试、字号、主题和前后台。实际图文行边界、读序、焦点和离屏不暴露|
|[Q-06 导航](../interactive-navigation/run.md#q-10-移交表)|N1–N4 和普通 article。按指南补 Android API 30–32、33、34+ 的系统返回、预测手势和覆盖层。双端详情与抽屉半程取消再确认，焦点、模态隔离、触觉及只卸载一次|
|[Q-08 认证](../credential-entry/run.md)|作为编辑阶段单独追验。合成建议仅填目标，选区与版本只变化一次。服务确认前不登录，确认一次，取消、卸载、交接后旧回复无效|
|[Q-07 画布](../embedded-canvas/evidence/cycle-9/README.md#q-10-待验)|E1–E4，同机完整重绘像素、双指与抢占、删除最后图元、缩放和背板恢复、共享文本、旧绘制晚释放、按住退出。补实际读屏操作和 Android 的 12 组表面丢失终结|
|[Q-09 门面](../app-facade/evidence/cycle-1/README.md#q-10-追验)|README 在三后端的两个用例、调用者替换业务根、六根安装与启动标识、签名后自选 Bundle ID、实际系统交互。全部平台结果要与当前提交匹配|

截至交付版 `cc7be6f`，M-01 至 M-03 全部三阶段本地工程验证、双端对照代码、采集/负控脚本及 iOS 模拟器配对均已完成（详见[双平台三阶段支持范围矩阵](support-matrix.md)）。上述外部托管作业、Android 工具链、授权双端真机与隔离认证缺口仍由 R-05 阻塞，保持未验收状态。
