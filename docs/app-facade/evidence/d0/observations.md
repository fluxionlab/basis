# Q-09 立项实验

2026-12-14，检查点 4d8d9a990fc271ba9c9f3daa6d4ea56b2578d418。工作树起初干净。原仓按共同约定跑基线，另用 `git clone --no-local` 到本仓 `_build/q09/base`，导出三个上游绝对路径到对应的 DIR 变量，在新目录执行 `bash scripts/ensure-deps.sh`，初末 git status 均空。所有耗时只用于估算开发验证成本。

## 可复跑的切片

- [Moon](moon.txt) 逐个执行 `moon test --target "$target" ./src -v`，三次各 8/8，含 README 各 1 项，只有版本断言，业务示例覆盖 0/3。合计 2.175 秒。直接传 `./src/README.mbt.md` 时解析到模块根，三个目标都以 255 退出，见[命令记录](commands.txt)。CI 的 `scripts/test-moon.sh` 已经从 outline 核对实际执行。
- `moon.mod` 的 src 下递归发现三份 moon.pkg，逐包核对 pkg.generated.mbti 的 package 行、Git 跟踪与 `moon check --deny-warn --target "$target" "./$pkg"`。七个应支持组合成功，button_native 在 js 与 wasm-gc 两次准确报仅 native 可用，符合预期 9/9，失败和未知均 0，单格中位数 0.047 秒。随后 `git diff --exit-code -- src` 为 0。all_pkgs.json 在 js 也列出 button_native，不能把它单独当作实际编译的证据。
- [普通构建](commands.txt) 按每个根执行 `bash scripts/build-button-root.sh "$root"`，6/6，失败和未知均 0，单根中位数 5.777 秒。用 nm 检查 6 份归档的初始化和回放隔离，全部符合。invalid 返回 1。基线执行 `python3 scripts/check-button-abi.py _build/hosts/editor --editor-replay` 得到 11 个导出、7 个回调，去掉 --editor-replay 时原样归档以 unexpected replay fixture in ordinary archive 返回 1。该对照不代替普通 editor 实测。
- [交付文档切片](links.txt) 在 macOS 用 Python ctypes 调用系统 libcmark-gfm 的 cmark_parse_document、cmark_render_xml，遍历 XML 的 link、image、code_block 节点。README、画像、指南、docs 一级子目录 run.md 共 10 份，结构读取成功 10/10，单份含本地路径核对中位数 0.746 毫秒。解析到 133 个链接，其中 19 个 HTTPS，114 个本地。34 个围栏中 25 个 bash，其余为 mbt check、objc、java、json、xml。以 Git 跟踪集合和实际文件解析相对路径。[片段核对](anchors.txt) 13/13 找到目标和唯一同名标题。初次路径实验把只有片段的链接当成目录，改按原文档解析后命中。HTTPS 的语义与可用性、代码块的执行及版本口径留给 R-03。此处只证明可以派生人口。
- [README 切片](markup.txt) 中 9 个链接逐一用 `git ls-files --error-unmatch` 和文件存在性核查，9/9。临时移走克隆内 docs/embedded-canvas/run.md，原路径 `test -f` 退出 1，恢复后工作树干净。另以真实检查点的 keyed-editor/run.md 预期 8 项对照本轮 iOS editor 的 31 项，发现 1 个过时的当前计数。应从本次测试发现及编译结果核对，单有可打开的链接无法证明内容正确。
- 已读上游生成接口，包括 delta/core 的 try_create_child_scope、layout 的 invalidate_text_measurement、locus/scene 与 input 的严格诊断和退出，及 layout 的 L2 接缝契约。使用本地依赖的实际 SHA 见基线。三个 CI SHA 在本地依赖中均报 bad object，无法重新比树，不把建队时记录作为此次匹配证据。
