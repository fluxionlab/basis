# KE-C3-01 拒绝混批之后修正无关项会回放旧文本

在 045b037 的干净克隆执行 G 后运行。E 指向主仓 docs/keyed-editor/evidence/cycle-3 的绝对路径。复现不改产品或仓库测试。accept-repro.txt 是在这个克隆中运行 bash "$E/repro.sh" 的结果，第二圈原例三端及 C11 均已成功。以下是新故障的复验命令。

```bash
export PATH="$HOME/.moon/bin:$PATH" TMPDIR="$PWD/_build/tmp"
probe=$(mktemp -d "$PWD/_build/repair.XXXXXX")
cp -R src moon.mod moon.work README.mbt.md "$probe/"
ln -s "$PWD/.deps" "$probe/.deps"
cp "$E/accept-repair.mbt" "$probe/src/app/accept_repair_wbtest.mbt"
for target in native js wasm-gc; do
  (cd "$probe" && moon test ./src/app --target "$target" -v) > "$probe/$target.txt" 2>&1
  echo "moon test exit=$?"
  grep -E 'kind=|accept_repair|Total tests' "$probe/$target.txt"
  python3 scripts/check-editor-coverage.py "$probe/$target.txt"
  echo "checker exit=$?"
done
out=_build/hosts/editor
clang -std=c11 -Wall -Wextra -Werror -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared -I_build/hosts "$E/accept-repair.c" "$out"/{basis.o,editor.o,button_native.a} -lm -o _build/accept-repair
_build/accept-repair
echo "C11 exit=$?"
```

- 内存轨迹只需首挂 A B C、聚焦、组合，kind 0–4 依次为 SetAt、ReplaceAll、Splice、条件行 Z、Clear 再插回。在同一批中给编辑行带入当前组合值 ni，再把 C 改为 A。提交“你”并 tick，重复 key 应拒且原生提交仍有效。只把末行改回 C 后 tick 两次，存续实例未换，编辑行未收到新的源值。原生与业务都应继续是“你”、光标 1、无组合、焦点保留、版本 3，控件额外写入 0 次。三后端各五种都退回 ni，多一次写。见 accept-repair.txt。若调整顺序，先拒，随后提交“你”再 tick，然后修正 C，仍全部失败，见 accept-after.txt。
- 归档只调用已有动作。E1 拒后重排重试到 B A C，动作 5 刷新 A，6 刷新 B，17 追加重复 B，提交 4 后首次 tick 明确拒绝，控件与业务仍一致为“你”。仅 11 弹出末尾重复 B 再 tick，原 B 保持身份和序号 3，文本首单元变成 006e、长度 2，额外写一次，见 accept-archive.txt。C11 两个时点都用 check_control 对照真实业务状态。
- 对照见 accept-compare.txt。三后端各 116 行与真实归档相等。对 6–9 路依次改变提交、合法刷新、焦点、其他行，再改变提交期写入数，已有判定器均拒绝。另在隔离副本的另一个生产文件 editor_memory.mbt 中添加 EditorRow 方法并用别名 extra 读写 self.value，check-editor-writer.py 拒绝，恢复后通过。故障出在单一写入者对被拒输入的时序判断，已有静态检查并未发现第二个写入者。
