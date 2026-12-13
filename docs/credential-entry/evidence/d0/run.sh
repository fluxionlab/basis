set -eu
d=$PWD/_build/credential-entry
export TMPDIR="$d/tmp" PATH="$PWD/_build/android-source-check/jdk/Contents/Home/bin:$PATH"
for sdk in iphoneos iphonesimulator; do
  target=arm64-apple-ios16.0
  if [[ $sdk == iphonesimulator ]]; then target=$target-simulator; fi
  clang -fobjc-arc -Werror -fblocks -isysroot "$(xcrun --sdk "$sdk" --show-sdk-path)" -target "$target" -Iplatforms/ios -Iplatforms/shared -Isrc/button_native -I"$HOME/.moon/include" -dynamiclib -framework AuthenticationServices -framework Foundation -framework UIKit "$d/Surface.m" -o "$d/$sdk.dylib"
done
javac -Xlint:deprecation -Werror -cp "_build/android-source-check/api35.jar:_build/android-source-check/annotation.jar:$d/credentials.jar" -d "$d/classes" "$d/BuildConfig.java" "$d/Surface.java" platforms/android/app/src/main/java/lab/fluxion/basis/*.java
