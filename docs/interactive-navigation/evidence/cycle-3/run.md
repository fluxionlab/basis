# M-01 S2 普通图文入口和平台 N1

在仓库内按 [Q-05 工具链与干净检出](../../../adaptive-content/run.md) 准备，再按 [S1 命令](../cycle-1/run.md) 生成本轮三后端、普通 article 归档和原生宿主记录。全套门禁在仓库根执行，证据见[本机环境](environment.txt)、[门禁摘录](gates.txt)。macOS 可以用下列命令单独重跑。模拟器作业串行，编译后的同名应用会被下一种根替换。

```bash
export PATH="$HOME/.moon/bin:$PATH"
bash scripts/ensure-deps.sh
bash scripts/update-mbti.sh
git diff --exit-code -- '*.mbti'
bash scripts/ci.sh
bash scripts/build-button-root.sh article
bash scripts/test-ios.sh "$PWD/_build/hosts/article/button_native.c" article > _build/n1-ios.log
python3 scripts/check-navigation.py ios _build/n1-ios.log
```

打开普通 article 的「预览」，详情显示第一行或当前编辑行的文本快照。从左边缘向右拖到不足一半松手应回到详情，超过一半松手应返回原列表。可直接点「返回列表」。平台明确给出取消或确认时以平台决定为准。普通安装命令同 Q-05。旧说明中预览不跳转的描述仅适用于 Q-05。

## 输入、视图与确认

- 普通 iOS 启动保留图位、真实图片解码、编辑和外观测试。接线前普通入口逻辑页号已为 1，首个可访问元素仍为标题，见[原失败](red-ios.txt)。同一断言现在应看到「返回列表」。检查详情命中、按钮返回、原字段继续编辑，以及再次打开后带未消费进度关根。XCUITest 另在普通应用上实际点击、短拖和长拖。独立副本将已注册的边缘手势禁用，注册及真实长拖均失败，见[行为变异](edge-mutation.txt)。初始化副本时缺少 journey 输入的准备错误已修正，未作为行为反例。
- Android 普通 Activity 在真实图片到达后通过预览打开，以屏幕派发的 MotionEvent 走左边缘接管、半程、取消、重试和确认。继续用同一 EditText 输入，随后带在途手势销毁 Activity。API 34 及以上通过 OnBackAnimationCallback 接受系统返回。API 33 使用 OnBackInvokedCallback，较低版本由 onBackPressed 处理。详情摘除后解除系统和按钮注册。手势控件、回调和系统分派器到宿主或接收对象的反向引用使用弱引用。既往 AC-C2-01 的隐式外部引用与监听器捕获检查继续执行，扩展至详情。对注册、注销和接收对象及 manifest 分别做故障注入。
- [输入表](../../../../src/app/navigation_wbtest.mbt) 同时派生 C/Objective-C 和 Java 数组。固定回放按 [N1 冻结预期](../d0/inputs.md) 在普通 article 业务根上控制安全区、字体、浅色和图片发起时机。两端真实宿主都安装在原生窗口中。iOS 向边缘手势的实际状态分支送入开始、水平位移和取消，第二次半程另送明确确认。Android API 35 对实际注册的预测返回对象传入 BackEvent。普通入口与固定回放分别覆盖未经归一化的用户操作、精确半程及显式取消和确认。脚本比对实际类型、符号、编译测试清单和执行记录。每端的应用测试另核对真实视图顺序、编辑行和详情引用、手势和按钮注册、遮挡、内容与清理。
- [平台帧记录](ios-frames.txt) 沿用 S1 字段。mask 来自 C 解码实际接受的命令，calls 来自原生 apply 回调，纯导航时不向 Java 传送列表行、不重新应用编辑列。native 依次为段落测量、列表框写入、编辑值安装、同步接管、编辑字段与工具栏的测量和布局累计数。UIKit 以控件大小查询和 layoutSubviews 计，Android 以 onMeasure 和 onLayout 计。页位移实际读取 UIKit 的 frame.origin.x 或 Android 的 getX 后按密度折算。底页可见区的触摸也由固定遮挡层接收。退出断言真实解绑、退役、业务清理和无待执行帧。本次未用场景图或指针路由。
- 仅收到成功关闭的反馈回调才按能力请求触觉。普通入口查询系统能力，固定回放控制有无能力并统计请求。未测物理震动。关闭、根销毁和迟到回调分别核对。纯取消和进度不触发反馈。

[五轮计时](audit.txt)在每条路径的当次回放日志上各运行五次 `python3 scripts/check-navigation.py <来源> <日志>`，包括类型发现，不含构建和回放。三后端与 C11 每路 43 条，iOS 28 条。每条中位数分别为 14.995、15.110、15.205、15.151、23.221 毫秒。实测 200 条通过，失败和未知均为零。平台仅计已实际运行的 iOS。

## 手势进度的验证边界

[变异与修复](edge-progress.txt)覆盖事件从原生坐标转入事务进度的边界。最初直接给宿主送归一化进度，普通 XCUITest 只在拖动结束后观察。禁用 Changed 分支时，两条路径都能通过。现在使用 UIKit 的实际状态分支、未归一化坐标和当前视图宽度，逐帧核实 UIKit 呈现位置与确认状态。XCUITest 另检查普通应用的手势入口与拖动终点。尝试在空闲识别器上调用 setTranslation 时没有活动触摸，位移读回为零，检查器拒绝了第 6 步。固定回放从状态和坐标边界注入，未使用 UIKit 私有触摸接口。Android 的实际 MotionEvent 路径在 MOVE 后已核对半程位置，预测返回按已注册对象的 onBackProgressed 进入。两端的物理触觉和 Android 设备行为遵循下列追验范围。

## Android 本机与追验

本机提供仓内 JDK 17、API 35 和测试依赖时可运行以下补查。干净检出可将 BASIS_JAVA_DEPS 指向原仓的 `_build/android-source-check` 绝对路径，产物写在本检出的 `_build`。先生成普通 article 归档。

```bash
bash scripts/check-android-owners.sh
bash docs/interactive-navigation/evidence/cycle-3/java-check.sh
bash docs/interactive-navigation/evidence/cycle-3/jni-smoke.sh
```

[编译后发现](java-discovery.txt)覆盖 articleTest 和 editorTest。最后一个探针用 javac -h 的真实头、桌面 JVM -Xcheck:jni、Android bridge.c 和普通 article 归档验证请求和回调，核实 UTF-16、错误代数、错误目标、非法进度、无行进度批次、反馈与解除会话，见[桌面 JNI](jni-smoke.txt)。在仓内独立副本移除 JNI 反馈注册后，第 11 步关闭的反馈断言失败，恢复后输出完全一致，见[反馈变异](jni-mutation.txt)。这些检查均不抵扣 Android 设备测试。

本机缺 Android SDK、NDK、Gradle 和设备。Q-10 需追验 [Android 专用作业](../../../../.github/workflows/ci.yml) 的 `BASIS_ANDROID=required bash scripts/ci.sh`，按脚本指定版本产出 arm64-v8a、x86_64 两份 .so，要求 APK、Gradle 单测、API 35 设备的普通入口和 N1 各执行一次，`python3 scripts/check-navigation.py android _build/hosts/article/android.txt` 应得到 28/0/0。Linux 运行 `bash scripts/ci.sh` 核实普通 C11 归档与三后端。远程 macOS 运行 `BASIS_IOS=required bash scripts/ci.sh`，普通 article 应发现并通过三个 XCTest、N1 28/0/0。双端真机、实际系统返回与触觉体验、设备堆增长仍待追验。后续 N2–N4 按设计继续，S1 的 15 个交接场景仍只在三后端与普通 C11 单列。
