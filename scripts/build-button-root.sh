#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.moon/bin:$PATH"
root=${1:?expected counter, pairs, editor, windowed, article or canvas}
case "$root" in counter|pairs|editor|windowed|article|canvas) ;; *) echo "Unknown root: $root" >&2; exit 1;; esac
if [[ $# -gt 1 && ( $# != 2 || $root != editor || $2 != replay ) ]]; then
    echo "Only editor supports the optional replay argument" >&2
    exit 1
fi
out="$PWD/_build/hosts/$root"
export TMPDIR="$out/tmp"
mkdir -p "$TMPDIR"
source_dir="$PWD"
if [[ $root != counter ]]; then
    # Compile the same final entry with a selected application root.
    # Never edit a developer's source tree or any of the upstream packages.
    source_dir=$(mktemp -d "$TMPDIR/build.XXXXXX")
    trap 'rm -rf "$source_dir"' EXIT
    cp -R src moon.mod moon.work README.mbt.md "$source_dir/"
    ln -s "$PWD/.deps" "$source_dir/.deps"
    sed "s/@app.mount(@app.counter,/@app.mount(@app.$root,/" \
        src/button_native/entry.mbt > "$source_dir/src/button_native/entry.mbt"
    grep -Fq "@app.mount(@app.$root," "$source_dir/src/button_native/entry.mbt"
    if [[ $root == editor && ${2:-} == replay ]]; then
        # Only the replay build exports the fixture. The same app and runtime
        # drive host callbacks, business writes, list subscriptions and frames.
        sed 's/^fn editor_fixture_/pub fn editor_fixture_/' src/app/editor_fixture_wbtest.mbt \
            > "$source_dir/src/app/editor_fixture.mbt"
        rm "$source_dir/src/app/editor_fixture_wbtest.mbt"
        cp scripts/editor-replay-entry.mbt "$source_dir/src/button_native/"
        sed 's/@app.mount(@app.counter,/@app.mount(rt => { let mode = editor_mode.val; editor_mode.val = 0; @app.editor_fixture_root(rt, mode) },/' \
            src/button_native/entry.mbt > "$source_dir/src/button_native/entry.mbt"
    fi
fi
(
    cd "$source_dir"
    moon build --target native --release --deny-warn ./src/button_native
    artifact=_build/native/release/build/fluxionlab/basis/button_native/button_native
    for file in "$artifact.a" "$artifact.c"; do
        if [[ ! -s $file ]]; then echo "Missing release artifact: $file" >&2; exit 1; fi
        cp "$file" "$out/"
    done
)
python3 scripts/check-button-abi.py "$out" --archive "${2:-ordinary}"
