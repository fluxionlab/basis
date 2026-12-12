# 帧恢复验收记录

## 未闭合缺陷

第 6 圈已完成。无未闭合阻塞项。M-03 实测 3/3，R-05 已退休。两项核心目标、要求 1–4 均按原口径验收。结论限 Q-02 本机工程范围。以下本圈证据均位于 [evidence/cycle-6/](evidence/cycle-6/)。

## 根因与范围

**FR-03，跨边界丢字段·跨模块，逃逸 B，已关闭。** 有效 Caption 的测量宽度可以是 0，正的亚像素尺寸对齐后也可能变为 0，而提交要求正框。第 5 圈在已通过原 G 的 f9b297e 上复现。先拒绝 Press + Tint 再发 U+200B，输入 3 后两次 flush 都停在基准 1，仍显示旧内容。基线 e58a334 无该 UIKit 输入入口和重试，旧测试仅用可见字形。见 [原反例](evidence/cycle-5/accept-ios.txt) 及 red.txt。该缺陷阻塞目标 1 和要求 1、2。检查各任务运行记录，与 FR-01 发现缺项、FR-02 回调来源不同，非复发。

- 预期一命中。重用第 5 圈原反例，两个归档、内存三端的两根在 @2 宽 0、0.125、1 均恢复至基准 2，空闲不再写。pairs 原两项补充 XCTest 通过，A、U+200B、U+200D、换行均序号 3，无遗留调度。见 accept-c11.txt、accept-memory.txt、accept-ios.txt。两根实际 UIKit 均比较无故障控件的几何、拓扑和内容。空白图层逐像素检查不透明白并核对墨色属性，普通 A 核对字形，满足原绘制判据。
- 预期二命中。K2 三槽中只有标签取测量，标题可共享，11 类事件只有 Caption 可提供任意合法短文本。44ce1c5 将创建、改比例和换池的最小尺寸集中到 label_style，保留原始测量和坏帧拒绝边界。另将 [补充测试](evidence/cycle-6/accept-density.inc) 接在上一圈 accept-memory.inc 后作为 src/app/accept_extra_wbtest.mbt，实测两根各 5 个比例、三后端共 30 次。共享后重排、换绑、隐藏、连发双零宽字符与着色，原宿主拒绝再换池，新宿主首帧再拒，最终确认后显示、归还旧绘制、增量点击及关闭均成功。单独破坏 2.625 比例、在换池沿用旧比例、两个归档各用 U+200B 覆盖 U+200D 行均被拦下。还原后通过，见 accept-probes.txt。
- 预期三按本机分级命中。S1–S5 和原 Q-01、FR-02/03 验证拒后收事件、多实例中断、旋转重建、映射迁移、共享与最后使用者退出。K2 检查 11 事件、3 命令、3 槽、17 项统计和两根各 8 导出、5 回调。两归档各拒 14 个坏事件和 60 个坏帧，176 次 FR-02、1000 次挂卸通过。Android 工程含 2 个单元测试和 6 个仪器测试，含 N-01 连拒后恢复、重建与窄字符。Clang 本机检查 9 个 JNI 方法、3 个回调。对照和清理符合 K1/K2、D-01 至 03。无编号要求取舍或未补的方法偏离。

## 下一步要达成的结果

本任务无下一圈。主 agent 总结并接力。Linux、远端 CI、Android SDK/NDK/JDK/Gradle 与设备运行、双端真机依 [移交](evidence/cycle-6/replay.md) 交 Q-10，真实画布与背板留 Q-07。未作阶段、项目或真机性能验收。

## 门禁

两次冷启动因模拟器系统进程中断，分别在 counter、pairs 的 8 项 XCTest 报错，退出 65，均未算通过。两份 xcresult 的系统日志均记录 SpringBoard 在系统 MercuryPoster 快照时 RBSAssertion 断言触发 SIGABRT，重启后 Basis 留在后台，测试取不到窗口。见 accept.txt、accept-summary.json、accept-recovered.txt 和 [第一次日志](evidence/cycle-6/accept-interruption.txt)、[第二次日志](evidence/cycle-6/accept-interruption2.txt)。同机基线单独运行通过，见 accept-baseline.txt。判为环境中断的依据是上述系统进程退出和后台时序。按资源恢复规则，在同圈先对同一设备运行 `xcrun simctl bootstatus 72082763-F9D0-4597-9569-6E702C6D3097 -b`，恢复后按原标准重验。源码、断言和环境配置未变。

在仓内新干净克隆 01e800b，依次执行 `bash scripts/ensure-deps.sh`、`bash scripts/update-mbti.sh`、接口差异检查和 `bash scripts/ci.sh`，完整 G 退出 0，用时 1:52.15，见 [accept-booted.txt](evidence/cycle-6/accept-booted.txt)。三后端各 30/30，含 README 和跨仓回归。双根设备链接成功，模拟器各 9/9、39 行恢复及 4 行 FR-03。故障注入和失败传播均通过。无接口漂移、无上游污染。

## 工作者提案

M-03 步 4 首次续做，产品检查点 `44ce1c5`，提请待审。按 UIKit 实跑、Android 工程及适用验证、全链对照与清理移交三组建议计 3/3。活动墙钟约 10 分钟，用量无。命令、同类普查、原反例与 Q-10 移交见 [evidence/cycle-6/replay.md](evidence/cycle-6/replay.md)。

1. FR-03 原反例先红后绿。两根各一份归档在宽 0 和 0.125 @2 各错 2 处，内存三后端各错 4 处，宽 1 成功。修后全部归零，见 red.txt、green.txt。上一圈 accept-ios.txt 的 pairs 补充测试原样复跑，U+200B、U+200D、换行和 A 均恢复到基准 2、序号 3，无遗留调度，见 green-ios.txt。新回归比对无故障实例的文本、颜色、拓扑与显示，检查空闲无写。UIKit 空白列初用 PNG 编码对比不可靠，改为逐像素要求不透明白，独立验墨色和内容，A 另核字形，见 renderer.txt 与 ci.txt。
2. 三槽中仅标签取文字测量，按钮可共享同一段落，11 个事件中仅 Caption 直接接收任意合法短文本。标签在创建、变更比例、换池时按一物理像素设置最小布局尺寸。保留段落、度量及原始几何拒绝规则，内存测量与原生桩同样拒绝负宽、非正高、非有限与越界数据。两根四行均查共享、换池、旧绘制归还、局部变色不求解、再按到 2/14 及无后续帧清理。内存和归档另验 @2 → @1 → @4，内存含小数比例与薄行。移除最小宽或高、漏更新、冻结比例、放过坏宽和缺平台行均被拦下，见 probes.txt。
3. 接口无变化，G 123.79 秒退出 0，见 interfaces.txt 和 ci.txt。三后端各 30/30，K2 覆盖 11 个事件、3 命令、3 槽。两份归档各拒 14 个坏事件和 60 个坏帧，1000 次挂卸和 176 次 FR-02 通过。两根 iOS 设备链接成功，模拟器各 9/9，S1–S5 各 39 行，FR-03 各 4 行。Android 工程含两项单测和六项仪器测试，本机 Clang 实编核对 JNI 9 方法及 3 回调，未运行 Android 工程。SDK、NDK、Gradle、可用 JDK、adb 与设备缺失，连同 Linux、远端 CI 和两端真机交 Q-10。

无主 agent 问答、复评或换量提案。建议独立验收在干净克隆复跑原反例和全部适用契约，核对新增几何边界及移交后判定 FR-03 与 R-05。
