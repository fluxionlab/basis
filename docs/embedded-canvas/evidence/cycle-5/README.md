# M-02 S1 背板恢复窗口与触点寿命

检查点 `94aed36` 修正 Android，`1cd5724` 同时包含 UIKit 的重复按下修正。本轮沿用 [E1、E2 及独立冷绘参考](../cycle-4/README.md)，检查恢复前的终结、失效输入及恢复后同号重按。S2 的完整多指、接管、辅助操作另行验收。

## 复验顺序

在本仓按 [c4 的干净克隆步骤](../cycle-4/README.md#复验)设置依赖、BASIS_JAVA_DEPS 和临时目录，令 e 指向原仓本目录的绝对路径。下列命令在克隆根运行。历史探针只在临时副本写入测试。每套模拟器验证均等待上套完整退出。

```bash
c=docs/embedded-canvas/evidence/cycle-4
bash scripts/ensure-deps.sh
bash scripts/update-mbti.sh
git diff --exit-code -- '*.mbti'
bash scripts/test-native-host-gate.sh
bash scripts/ci.sh
bash docs/embedded-canvas/evidence/cycle-3/compile-android.sh
bash "$c/coverage.sh"
bash "$c/desktop-jni.sh"
bash "$c/accept4-loss.sh"
bash "$e/population.sh"
bash "$e/contact.sh"
bash "$e/qualify.sh"
bash "$e/edge.sh"
bash "$c/qualify-jni.sh"
bash "$c/qualify.sh"
bash "$c/prior.sh"
bash "$c/accept4-ios.sh"
bash "$c/qualify-ios.sh" board
bash "$c/qualify-ios.sh" prior
bash "$e/ios-duplicate.sh" 94aed36  # 预期 65 并命中 duplicate Down
bash "$e/ios-duplicate.sh" 1cd5724
```

除标注的负例外，命令均应返回 0。见[环境](environment.txt)、[生成接口](mbti.txt)、[宿主分派](dispatch.txt)、[完整门禁](gates.txt)、[产物与成本](coverage.txt)。先前中间检查点 `94aed36` 的普通运行结束后，因出现 UIKit 新修正，主动结束其故障注入，退出 143，未计作完整通过。最终从 `1cd5724` 新克隆重新运行。图表和白板的待测边界先在独立的 iPhone 18 Pro Max 模拟器运行一红一绿，测试结束后恢复该设备停机。完整门禁使用原有 iPhone 18 Pro。复验者只需按上面顺序串行使用一台。

## EC-C4-01

图表、白板各自有已确认的展示、正在重画的位图和在途触点。白板丢失操作只改变背板状态。安卓的 [Host.boardAction](../../../../platforms/android/app/src/main/java/lab/fluxion/basis/CounterActivity.java) 在原生接受 LOST 后置空 image 并请求下一帧。原 [Chart.onTouchEvent](../../../../platforms/android/app/src/main/java/lab/fluxion/basis/Chart.java) 在读取 action 之前因 image 为空拒绝了包括终结在内的所有回调。重新绘制不能补回已跳过的抬起或取消。

- 在 `b07a96e` 仍可通过固定 E2，它在两次 Up 之后才丢背板。使用相同的 [c4 探针](../cycle-4/accept4-loss.sh)、[原代码编译](red-setup.txt)和[原始运行](red.txt)，未丢失及已恢复的 8 例干净。待恢复的 4 例都遗留宿主和路由指针，红块另有捕获、父级抑制残留。同号重新按下返回 -1。门禁原已具备判断能力，缺少事件交错。
- 修改后，视图绑定及宿主代数决定回调是否有效，局部联系表区分新按下与后续事件，业务场景负责路由及聚合捕获。渲染的位图检查仍在。只有成功开始的触点能移动或结束，重复或迟到事件不改变原映射，解绑时清除宿主绑定。由同一个宿主统一计算两块画布对父级的抑制。
- [同一探针](green.txt)的 12 组在终结后、恢复 tick 前记录 contacts、pointers、captures 均为 0，disallow 为 false，恢复后 nextDown 均为 7。[资格化](qualify.txt)在同一套测试中只切回旧 Chart.java，重现 4 组失败。分别只跳过 Up 或 Cancel，各 2 组失败，还原后 12 组通过。
- 自动回归 [ChartTest.surfaceLoss](../../../../platforms/android/app/src/canvasTest/java/lab/fluxion/basis/ChartTest.java) 从真实页面分派 MotionEvent，确认一次 Down 和一次终结恰好构成两次路由调用。恢复后再次经页面分派重按。单一测试内交叉三个阶段、两种终结及两个落点。[判定器](../../../../scripts/check-canvas.py)逐项匹配日志和编译及实跑方法，Android CI 删除一条待恢复时的 Cancel 日志必须失败。[本机](green-setup.txt)实际编译发现 4 项，桌面只用显式合成的 XML 与 logcat 夹具资格化解析器，未将其作为设备结果。

## 同类范围

[分支与符号](population.txt)按 API 35 的 MotionEvent 常量与实际编译 switch 取出全部 6 个动作。两种 Down 共用一路，Up 和 POINTER_UP 共用一路，Move 与 Cancel 按事件中已登记的指针分派，未知 action 拒绝。Chart 与 Board 共用这一实现。安卓单块 LOST 只适用于白板，首次呈现前不挂视图，尺寸重建在同步呈现内完成，解绑后另有代数和宿主边界。UIKit 在存活时可因白板失效或暂存失败丢弃背板，已确认的 layer.contents 保留，解绑才清除。Memory 的丢失回放清白板缓存，仍按已确认页面和触点映射路由。C11 无 Java 位图，直接验证真实提交、输入和退出。

- [桌面扩展](contact.txt)使用 c4 同样的框架替身、当前 Java 类、JNI、真实归档。5 阶段为正常、已丢失、已恢复、按下前已丢失、丢失后恢复遭拒。交叉 Up、Cancel、POINTER_UP，红块或空白，另张画布有无同号捕获，共 60 例。每组检查重复按下、旧代及迟到事件、移动、终结、恢复后 POINTER_DOWN 和 POINTER_UP，关闭后无会话。另张画布仍捕获时父级仍受抑制，最后一个结束才解除。POINTER 分支在替身中按动作值和单个指针索引验证，系统多指分派留给 E3。
- [三后端独立扩展](edge.txt)复用 c4 的物理冷绘、不同叠放顺序和 12 组终结。每后端 360 帧，35,303,220 像素。另见[历史边界和实现扰动](prior.txt)及 [iOS 对应输入与历史回归](prior-ios.txt)。
- 查阅 EC-C1-01 的展示命中、IN-C6-04 的返回事件及 IN-C8-01 的覆盖层位置。它们不以背板存在性推导接触状态。基线 b883f56 没有画布触摸入口。

## UIKit 重复按下

排查失效输入时，向 [真实响应方法](../../../../platforms/ios/Chart.m)先后传入两次同一触点的 touchesBegan。第一次已有捕获，中间丢弃白板背板。原逻辑把重复输入再次交给路由，路由正确拒绝它，宿主却将拒绝当成删除原映射的理由。普通 E2 及原 12 个丢失组合不重复发送按下，仍能通过。新增[回归](../../../../platforms/ios/ChartTests.m)在旧版本首次重复时看到 0 个宿主触点，预期 1，[退出 65](ios-red.txt)。现在已登记的触点忽略第二次开始。图表和白板依次核对保留原触点、一次取消清空全部状态、迟到抬起不再触发路由和恢复后全图，原断言[通过](ios-green.txt)。这是向 UIKit 响应入口注入重复事件的结果，不宣称系统会自行产生这种重复。

## Q-10 待验

本机有 JDK 17 和 API 35 编译依赖，缺完整 Android SDK、NDK、Gradle 和设备。Android 专用作业按[运行说明](../../run.md)执行 `BASIS_ANDROID=required bash scripts/ci.sh`。要求两种 ABI 安装包、4 项画布测试 gestures、journey、board、surfaceLoss 均编译、发现且各通过一次，12 条 ChartLoss 完整有序，实际 MotionEvent、Bitmap、父级分派及退出实测。Linux 普通作业及双端真机仍按 [c4 待验项](../cycle-4/README.md#q-10-待验)执行，未记作本机通过。
