# 第二圈交错复验

9aeaa0f 干净克隆跑过 G 后，在克隆根执行，D 为本证据目录的绝对路径。三个后端各运行 app 包，原先的 27 项全过，额外三项中两项失败。0、1、2 分别为 SetAt、ReplaceAll、Splice。另一失败为持久条件分支。每份运行日志仍被旧的固定轨迹比较器判绿。首次夹具误用 splice 可选参数和文件过滤，随后修正。判定器在含平台头文件的克隆根执行。夹具编译错误、未发现用例、缺头文件都不计为复现。

```bash
export PATH="$HOME/.moon/bin:$PATH" TMPDIR="$PWD/_build/tmp"
probe=$PWD/_build/accept-probe
mkdir -p "$probe"
cp -R src moon.mod moon.work README.mbt.md "$probe/"
ln -s "$PWD/.deps" "$probe/.deps"
cp "$D/accept-variants.mbt" "$probe/src/app/accept_variants_wbtest.mbt"
for target in native js wasm-gc; do
    (cd "$probe" && moon test ./src/app --target "$target" -v) > "$probe/$target.txt" 2>&1
    echo "moon test exit=$?"
    grep -E 'refresh=|accept_variants|Total tests' "$probe/$target.txt"
    python3 scripts/check-editor-coverage.py "$probe/$target.txt"
    echo "checker exit=$?"
done
out=_build/hosts/editor
clang -std=c11 -Wall -Wextra -Werror -I"$HOME/.moon/include" -Isrc/button_native -Iplatforms/shared -I_build/hosts "$D/accept-overlap.c" "$out"/{basis.o,editor.o,button_native.a} -lm -o _build/accept-overlap
_build/accept-overlap
echo "C11 exit=$?"
```

C11 使用 G 真实编译的回放归档和宿主对象。原 E2 操作 6 之后、tick 之前提交 E1 操作 4。这个动作已经将控件更新到版本 3 的“你”，预期应用和控件保持“你”，没有 Value 写回。当前同一控件和业务状态一起回到 ni，归档探针退出 1。
