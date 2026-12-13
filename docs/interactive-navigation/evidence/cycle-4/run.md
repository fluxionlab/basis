# M-02 S1 抽屉、模态与返回

从 [Q-05 的安装方式和干净检出](../../../adaptive-content/run.md)进入普通 article。点「预览」后点「文章信息」，在抽屉的非按钮区域向下拖。未过半松手应复位，过半松手只关闭抽屉。再点「文章信息」，可通过「关闭抽屉」回到详情，再点「返回列表」。关闭抽屉和详情分别向原来的「文章信息」和「预览」请求辅助焦点。系统输入焦点单独保留。双端真机上的读屏结果、系统手势与触觉仍待验。

## 复跑

在仓库根运行。产物与自定缓存保留在仓内。干净检出时按 Q-05 指向当前依赖和可用的 JDK 17、API 35 编译依赖。

```bash
export PATH="$HOME/.moon/bin:$PATH"
mkdir -p _build/tmp
export TMPDIR="$PWD/_build/tmp"
e=docs/interactive-navigation/evidence/cycle-4
bash scripts/ensure-deps.sh
bash scripts/update-mbti.sh
git diff --exit-code -- '*.mbti'
bash scripts/ci.sh > _build/n2-ci.log 2>&1
python3 "$e/audit.py" _build/n2-ci.log
bash "$e/callbacks.sh"
bash docs/interactive-navigation/evidence/cycle-3/java-check.sh
bash "$e/jni-smoke.sh"
bash "$e/probes.sh" jni
bash "$e/probes.sh" focus
```

最后两项使用仓内独立副本注入行为错误，分别要求桌面 JVM 断言失败和模拟器焦点检查失败。模拟器串行运行。Java 补查和桌面 JNI 需仓内 JDK 17 与 API 35 等依赖，JNI 脚本基于 macOS。新 JNI 参数见 [Native.java](../../../../platforms/android/app/src/main/java/lab/fluxion/basis/Native.java)，本轮 JNI 脚本覆盖 N1、N2，取代 c3 只支持旧签名的同名探针。门禁和计时取最后一次完整运行，见[环境](environment.txt)、[生成接口](interfaces.txt)、[门禁摘录](gates.txt)与[计时](audit.txt)。初次从合并日志取记录时错误地带入了判定器自身的一行类型统计，检查器报告 29 条与预期 28 条不符。现在截取测试发现汇总之前的原始输出，实际输入检查不变。

## 输入、工作量和生命周期

- [同源轨迹](../../../../src/app/navigation_wbtest.mbt)由 [生成器](../../../../scripts/navigation-journey.py)派生 C11、Objective-C 和 Java 数据。N2 中 3 的末列是滚动量，20 表示本页打开抽屉，−3 是一次辅助激活，同批开始和确认。1、2 为下拖，3 为系统返回，4、5 为辅助关闭。抽屉作为详情子作用域拥有新代号。导航命令第 28 字节起的 32 位字段携带抽屉代号，0 表示无抽屉，页字段始终标识底下的详情。下行只有实际安装或恢复详情时携带摘录。活动顶层唯一拥有当前进度和事务，事务归零且抽屉从有到无表示确认退回详情。拒帧保留原持有，应用确认后才释放本次关闭层。
- [内存与 C11](memory-frames.txt)四路 N2 一致。[模拟器](ios-frames.txt)实际读取两层的 frame，观察系统滚动、层级、控件注册、命中、读屏顺序、焦点请求目标、存续实例和清理。沿用 [c1 的字段](../cycle-1/run.md)与 [c3 的平台物理调用计数](../cycle-3/run.md)。N2 增加 drawer 的代号和垂直位移，work 的 57、58 为抽屉作用域槽位与代数。page 的代号与水平位移取详情，事务和百分比取可操作顶层。固定视口下抽屉高 320，半程下移 160，四分之三下移 240。
- 首屏 16 行。向下滚动 48 时首可见变为 key 2，保留 key 1，多预取一行。首屏 36 条命令 2168 字节，滚动增加顺序、单框与单值三条，含头共 296 字节。辅助预览增加 72 字节，其余导航每次 64 字节。17 条输入共 16 次确认，末次空闲调用 0。每次纯进度与取消的列表写入、原生测排、读取、求解和缓存均保持，实际原生增量计数见逐帧记录。滚动后活跃作用域 68，详情 69，抽屉 70，依次返回至 68。两次抽屉代号 2、3，槽位复用但代数不同。正常关闭 3 次，反馈启用 3 次，禁用 0 次。退出释放段落 2 个，运行时、布局、定时帧、控件、监听与回调逐项核对，无场景图与指针路由。
- [独立预期](../../../../scripts/check-navigation.py)对照 [N2 冻结表](../d0/inputs.md)。类型由 MoonBit 与 Clang 解析，20 个事件、7 个指令。按能力各 17 帧和一次退出，N2 每路 36 条，N1 每路 28 条，三后端和 C11 另有交接 15 条。五路合计 380 条，计时含协议发现，不含构建和回放。每路五次取中位，按 native、js、wasm-gc、C11、iOS 分别为 8.452、8.347、8.425、8.414、10.229 毫秒每条。另行检查同一次运行的普通应用启动、C11 复制回调、JNI 和控件发现。

## 反例与同类核对

1. 提交时打开抽屉的详情还在屏幕上。旧实现按分配中的抽屉作用域校验复制来的打开事件，导致 C 已分配的第 3 个序号无法入队。[修前断言](callback-red.txt)来自本步首版的 C11 普通归档。现按提交前发布的整份导航帧校验，统一用于打开和四种返回事件。消费时再核对当前已确认栈与候选，重复打开不再分配。原 C11 路径能继续消费第 4、5 个输入，见[回归和同类矩阵](callback-green.txt)。[补查](callbacks.sh)涵盖详情被覆盖或关闭、候选接受或拒绝、回调当场入队或提交后复制，共 8 种交错，三后端均验证后续关闭、挂载、反馈与退出。顶层已是抽屉时新打开无权分配序号。已有 IN-C1-01 的未消费换代、IN-C1-02 的连续换代及 A6 的图片接收者各有单独门禁。此处没有换代和图片回调，冲突在同一次提交中的序号预留与入队之间。
2. 首次全量门禁中，iOS 注册检测从应用镜像发现 NavigationButton，原测试只打开到文档列表，见[原失败](registration-red.txt)。保留原有根与全量集合比较，新增打开真实图文详情和抽屉，从三个按钮取得实际类型，再带两层关根。Android 使用系统 Button 和 TextView，应用自定义控件仍按 DEX 登记。新增两种监听目标与清理、系统回调的安装和卸载调用点均通过编译产物核对，移除其中任一项需失败。另在 Android 回放检查到原有背景触摸探针会在进行中的下拖中再次派发 DOWN，分开完整触摸流后再检查背景。见[编译前后指令](touch-review.txt)，该项未在 Android 设备运行。
3. [负例](../../../../scripts/test-host-failures.sh)逐路扰动半程位移、卸载次数、辅助确认反馈和系统取消记录。独立副本将抽屉关闭后的焦点请求改为详情返回按钮，[模拟器断言](focus-mutation.txt)必须命中。将 JNI 下传的抽屉号固定为 0，[探针](jni-mutation.txt)必须在打开抽屉时失败。正常 [JNI](jni-smoke.txt)通过 20 个方法、5 个回调的符号核验，两组均回到 0 会话。

## 分级与后续

已运行 macOS 本机三后端、C11、Clang C/JNI、iOS 无头模拟器、桌面 JVM JNI、JDK 17/API 35 [源码编译和测试发现](java-discovery.txt)。本机无 Android SDK、NDK、Gradle 和设备。M-02 S2 继续核对真实系统分派、预测与常规返回、竞争及阈值边界。Q-10 在 Android 专用环境运行 `BASIS_ANDROID=required bash scripts/ci.sh`，按[工作流](../../../../.github/workflows/ci.yml)构建 arm64-v8a 和 x86_64 库、APK、宿主单测及 API 35 设备测试。articleTest 2 项、editorTest 25 项应全部执行，普通图文系统控件实测 N1 28 条、N2 36 条均须零失败零未知。Linux 运行 `bash scripts/ci.sh`，要求三后端和普通 C11 归档同口径通过。远程 macOS 运行 `BASIS_IOS=required bash scripts/ci.sh`，要求 iOS 图文 3 项及回放 64 条通过。物理触觉、VoiceOver、TalkBack、双端真机与设备堆增长未在本机验证。
