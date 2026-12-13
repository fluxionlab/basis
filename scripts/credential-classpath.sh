#!/usr/bin/env bash
# Reproduce the compile classpath outside Gradle for javac/ASM owner checks.
set -euo pipefail
cd "$(dirname "$0")/.."
dest="$PWD/_build/credential-libs"
mkdir -p "$dest"
artifact() {
    local file="$dest/${1##*/}"
    if [[ ! -s "$file" ]]; then
        curl -fsSL --retry 3 "https://dl.google.com/dl/android/maven2/androidx/$1" -o "$file.part"
        mv "$file.part" "$file"
    fi
    echo "$2  $file" | shasum -a 256 -c - >&2
}
artifact credentials/credentials/1.5.0/credentials-1.5.0.aar 00162f3d0244a42a8b9527f3cc6fb3bf36d655960c65b979bef250e5116f1453
artifact annotation/annotation/1.3.0/annotation-1.3.0.jar 97dc45afefe3a1e421da42b8b6e9f90491477c45fc6178203e3a5e8a05ee8553
unzip -p "$dest/credentials-1.5.0.aar" classes.jar > "$dest/credentials.jar"
echo "$dest/credentials.jar:$dest/annotation-1.3.0.jar"
