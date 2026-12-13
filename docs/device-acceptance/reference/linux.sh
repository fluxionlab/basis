#!/usr/bin/env bash
# Optional reuse of the local ARM Linux toolchain prepared under _build/da1.
# No checkout, compiler output or test record is shared with an earlier run.
set -euo pipefail
tools=${BASIS_LINUX_ROOT:-$PWD/_build/da1}
test -x "$tools/home/.moon/bin/moon"
test -x "$tools/home/usr/lib/llvm-14/bin/clang"
for dep in delta layout locus; do
    ref=$(grep "repository: fluxionlab/$dep$" -A1 .github/workflows/ci.yml |
        sed -n "s/.*'\\([0-9a-f]\\{40\\}\\)'.*/\\1/p")
    test "$(git -C "$tools/$dep" rev-parse HEAD)" = "$ref"
    test -z "$(git -C "$tools/$dep" status --porcelain)"
    echo "$dep $ref"
done
mkdir -p _build
out=$(mktemp -d "$PWD/_build/linux.XXXXXX")
git clone -q --no-local . "$out/work"
mkdir "$out/tmp"
docker run --rm --read-only --network none --pull=never \
    -v "$tools/home:/local/home" -v "$out/work:/local/work" -v "$out/tmp:/tmp" \
    -v "$tools/delta:/local/delta:ro" -v "$tools/layout:/local/layout:ro" -v "$tools/locus:/local/locus:ro" \
    -w /local/work -e HOME=/local/home -e GIT_OPTIONAL_LOCKS=0 \
    6258907abe69 bash -euc '
export PATH="$HOME/.moon/bin:$HOME/bin:$HOME/usr/lib/llvm-14/bin:$PATH"
export LD_LIBRARY_PATH="$HOME/usr/lib/aarch64-linux-gnu"
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=safe.directory GIT_CONFIG_VALUE_0="*"
git rev-parse HEAD
node --version
clang --version
moon version --all
bash scripts/ci.sh
'
