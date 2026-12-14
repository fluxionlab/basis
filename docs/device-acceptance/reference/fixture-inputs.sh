#!/usr/bin/env bash
# Reproduce only the isolated input staging and checks. Run after G with
# JDK 17 and the three verified artifacts present under _build/credential-libs.
set -euo pipefail
root=$PWD
export PATH="${BASIS_JAVA_DEPS:-$root/_build/android-source-check}/jdk/Contents/Home/bin:$PATH"
scratch=$(mktemp -d "$root/_build/stage-inputs.XXXXXX")
trap 'rm -rf -- "$scratch"' EXIT
export TMPDIR="$scratch" PATH="$scratch:$PATH"
printf '#!/bin/sh\necho "offline fixture" >&2\nexit 78\n' > "$scratch/curl"
chmod +x "$scratch/curl"
# Use the actual prefix, through the working-directory switch. Leave
# independent script and compilation output under the new fixture.
for revision in c990925f0ae04580bb06b6e7cbb3f3b2a47e609d HEAD; do
    git show "$revision:scripts/test-host-failures.sh" |
        sed -n '1,/^cd "\$fixture"$/p' > "$scratch/prefix.sh"
    # Execute from scripts/ so $0 resolves to the checkout without modifying it.
    bash -c '
        source "$1"
        test "$PWD" = "$fixture"
        test ! -e _build/credential-libs/credentials.jar
        code=0
        python3 scripts/check-editor-autofill.py > view.log 2>&1 || code=$?
        if [[ "$2" != HEAD ]]; then
            test "$code" = 1
            grep -m1 "^offline fixture" view.log
            echo "original missing API source exit=$code"
            exit 0
        fi
        test "$code" = 0
        cat view.log
        bash scripts/credential-classpath.sh >/dev/null
        for name in View-api35.source credentials-1.5.0.aar annotation-1.3.0.jar; do
            file=_build/credential-libs/$name
            cp "$file" original
            printf x >> "$file"
            code=0
            if [[ "$name" = View-api35.source ]]; then
                python3 scripts/check-editor-autofill.py > check.log 2>&1 || code=$?
                grep -q "Unexpected cached API 35 View source" check.log
            else
                bash scripts/credential-classpath.sh > check.log 2>&1 || code=$?
                grep -q "$name: FAILED" check.log
            fi
            test "$code" = 1
            echo "rejected damaged $name exit=$code"
            mv original "$file"
        done
        bash scripts/credential-classpath.sh >/dev/null
        python3 scripts/check-editor-autofill.py
        echo "offline restored exit=0"
    ' "$root/scripts/test-host-failures.sh" "$scratch/prefix.sh" "$revision"
done
