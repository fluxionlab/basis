# M-01 S1 同源详情回放

安装与干净检出按 [Q-05 说明](../../../adaptive-content/run.md) 操作。仓库根运行以下命令。完整门禁生成普通 article 归档，强制检查编译器解析的协议、实际归档符号、JNI 对象、测试发现、执行结果和负对照。单文件的 MoonBit 命令可用于定位轨迹。

```bash
export PATH="$HOME/.moon/bin:$PATH"
bash scripts/ensure-deps.sh
bash scripts/update-mbti.sh
git diff --exit-code -- '*.mbti'
bash scripts/ci.sh
for target in native js wasm-gc; do
    moon test --target "$target" ./src/app/navigation_wbtest.mbt -v > "_build/n1-$target.log"
    python3 scripts/check-navigation.py moon "_build/n1-$target.log"
done
python3 scripts/check-button-abi.py _build/hosts/article
_build/hosts/article/roundtrip > _build/n1-c11.log
python3 scripts/check-navigation.py c11 _build/n1-c11.log
```

[输入表](../../../../src/app/navigation_wbtest.mbt)由 [生成器](../../../../scripts/navigation-journey.py) 转为 C11 和 Java 的同序数组。表中 0 初次安装，−1 空闲，−2 退出，正数为事件码，后两列是事务和百分比。N1 先取消预览，再释放打开详情。两次返回均到半程，首次取消，第二次明确提交。两种触觉能力各 13 次帧观察加 1 次退出。无系统回调的内存与 C11 以能力开关或可选回调观测请求次数。没有实际发出物理触觉。

[判定器](../../../../scripts/check-navigation.py)按冻结预期和视口尺寸核对每条记录。390×844，安全区上 47 下 34，工具栏 48，滚动高度 715，初始 15 行加 1 行预取。前 9 个字符串各 4 个 UTF-16 单元，后 7 个各 5 个，值命令按 8 字节补齐。开页携带首行文本，若有焦点则取焦点行。列表保持原实例，后续交互只提交 32 字节头和单条 32 字节导航命令。取消归零，明确关闭确认前保持详情持有。无下一帧退出时由 App.dispose 检查作用域、订阅、布局与运行时清理，宿主检查平台映射和段落退役。未创建场景图和指针路由。

[逐帧记录](n1-frames.txt)中各字段顺序如下。

- `page` 为当前顶页代号、关联返回事务、进度百分比、水平位移和摘录长度。顶页 0 表示仅列表，1 表示列表加详情。初次提交、进度和终结的协议见 [editor.h](../../../../platforms/shared/editor.h)。
- `calls` 取提交函数调用数，`mask` 为实际下行命令位集。 `row` 从 EDITOR_ROW 的业务 key 至 EDITOR_LENGTH。逐步断言首行身份与编辑快照。内存对控件和详情实例还做引用相等检查。
- `work` 依 [basis.h](../../../../platforms/shared/basis.h) 与 editor.h 的 stat 0–56。包含输入序号、订阅读取、求解、缓存、变化框、命令数和字节、确认序号、活跃资源、补丁和队列、详情挂卸与有效关闭、详情与列表作用域的槽位和代数。 `native` 为实调测量、已应用列表框和行值、同步手势仲裁。内存和 C11 没有系统手势，最后一项为零。
- [基线](baseline.txt)记录无导航时预览后的作用域未新增。[A5 回归](a5-regression.txt)记录原测试在详情打开时继续点击被遮挡预览的失败及补充返回步骤后的结果。已核对同类预览入口。普通 article 的 UIKit 与 Android 测试在原预览后仍操作底层输入框，平台真正接线时需先由详情正常返回。A2 和普通 document 仍使用自定义回调。

本步只核对三后端内存与 C11 的 N1。平台 N1 接线与回放属于 M-01 S2。当前 macOS 跑既有 iOS 模拟器回归，未运行 Linux、Android SDK/NDK 构建、宿主单测、模拟器或设备及真机。待在 Linux 执行 `bash scripts/ci.sh` 核对 C11 和同构回放。在 Android 专用环境执行 `BASIS_ANDROID=required bash scripts/ci.sh`，要求目标 ABI 共享库、Gradle 单测、设备运行与测试发现、应用操作、清理和同源回放全部符合各步契约。Q-10 汇总实际缺项，桌面 Clang、Java 编译和 API 声明核对不能抵扣设备验证。
