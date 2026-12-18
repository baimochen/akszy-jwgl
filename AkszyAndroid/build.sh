#!/bin/bash
set -e
cd "$(dirname "$0")"

if [ -d "/opt/homebrew/Cellar/openjdk@17/17.0.19/libexec/openjdk.jdk/Contents/Home" ]; then
    export JAVA_HOME="/opt/homebrew/Cellar/openjdk@17/17.0.19/libexec/openjdk.jdk/Contents/Home"
elif [ -d "/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home" ]; then
    export JAVA_HOME="/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home"
fi

if [ -z "$ANDROID_HOME" ] && [ -d "$HOME/Library/Android/sdk" ]; then
    export ANDROID_HOME="$HOME/Library/Android/sdk"
fi
export ANDROID_SDK_ROOT="${ANDROID_SDK_ROOT:-$ANDROID_HOME}"

if [ -n "$ANDROID_HOME" ] && [ ! -f local.properties ]; then
    printf "sdk.dir=%s\n" "$ANDROID_HOME" > local.properties
fi

if nc -z 127.0.0.1 7897 >/dev/null 2>&1; then
    export http_proxy="${http_proxy:-http://127.0.0.1:7897}"
    export https_proxy="${https_proxy:-http://127.0.0.1:7897}"
fi

GRADLE_CMD="gradle"
if [ -x "./gradlew" ]; then
    GRADLE_CMD="./gradlew"
fi

echo "→ 使用 JAVA_HOME=$JAVA_HOME"
echo "→ 使用 ANDROID_HOME=$ANDROID_HOME"

$GRADLE_CMD testDebugUnitTest assembleRelease

APK_SRC="app/build/outputs/apk/release/app-release.apk"
APK_OUT="AkszyJW-Android-v1.5.14.apk"
cp -f "$APK_SRC" "$APK_OUT"
ls -lh "$APK_OUT"
echo "✓ 已生成 $(pwd)/$APK_OUT"

if command -v adb >/dev/null 2>&1 && adb devices | awk 'NR>1 && $2=="device" {found=1} END {exit !found}'; then
    echo "→ 检测到已连接的 Android 设备，开始 adb 安装..."
    adb install -r "$APK_OUT"
    echo "✓ 已通过 adb 安装到手机"
else
    echo "ℹ 未检测到已授权的 adb 在线设备，稍后可用: adb install -r $(pwd)/$APK_OUT"
fi
