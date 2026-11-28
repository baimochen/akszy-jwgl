#!/bin/bash
# 编译成 .app（只用 Command Line Tools，不需要 Xcode）
# 注意：swiftc 在中文路径下会 SIGTRAP，所以编译放到临时目录做。
set -e
cd "$(dirname "$0")"
APP="阿克苏教务.app"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

export TMPDIR="$WORK/tmp"
mkdir -p "$TMPDIR" "$WORK/mc"
cp -R Sources "$WORK/"

echo "→ 编译"
swiftc -O -parse-as-library -module-cache-path "$WORK/mc" \
       "$WORK"/Sources/*.swift -o "$WORK/AkszyJW"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$WORK/AkszyJW" "$APP/Contents/MacOS/"
cp Info.plist "$APP/Contents/"
if [ -f AppIcon.icns ]; then
    cp AppIcon.icns "$APP/Contents/Resources/"
fi
chmod +x "$APP/Contents/MacOS/AkszyJW"
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true
touch "$APP"
echo "✓ 已生成 $APP"
