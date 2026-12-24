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
mkdir -p "$WORK/Vendor"
cp -R Vendor/amrnb "$WORK/Vendor/"

SDK_ARGS=()
CLANG_SDK_ARGS=()
if [ ! -e "/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/libSwiftUIMacros.dylib" ] && [ ! -d "/Applications/Xcode.app" ]; then
    for cand in /Library/Developer/CommandLineTools/SDKs/MacOSX26*.sdk /Library/Developer/CommandLineTools/SDKs/MacOSX15*.sdk; do
        if [ -d "$cand" ] && [ ! -L "$cand" ]; then
            SDK_ARGS=(-sdk "$cand")
            CLANG_SDK_ARGS=(-isysroot "$cand")
            break
        fi
    done
fi

echo "→ 编译 libamrnb.a"
AMRV="$WORK/Vendor/amrnb"
mkdir -p "$WORK/amr_obj"
obj_idx=0
for f in $(find "$AMRV" -name "*.cpp"); do
    clang++ "${CLANG_SDK_ARGS[@]}" -O2 -Wno-everything \
        -I"$AMRV" -I"$AMRV/oscl" -I"$AMRV/common_dec_include" \
        -I"$AMRV/common_include" -I"$AMRV/common_src" \
        -I"$AMRV/enc_include" -I"$AMRV/enc_src" \
        -I"$AMRV/dec_include" -I"$AMRV/dec_src" \
        -c "$f" -o "$WORK/amr_obj/${obj_idx}_$(basename "$f" .cpp).o"
    obj_idx=$((obj_idx + 1))
done
ar rcs "$WORK/libamrnb.a" "$WORK"/amr_obj/*.o

echo "→ 编译 ${SDK_ARGS[*]}"
swiftc "${SDK_ARGS[@]}" -O -parse-as-library -module-cache-path "$WORK/mc" \
       -import-objc-header "$AMRV/akszy_amr_helper.h" \
       "$WORK"/Sources/*.swift "$WORK/libamrnb.a" -lc++ -o "$WORK/AkszyJW"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$WORK/AkszyJW" "$APP/Contents/MacOS/"
cp Info.plist "$APP/Contents/"
if [ -f AppIcon.icns ]; then
    cp AppIcon.icns "$APP/Contents/Resources/"
fi
if [ -x "Vendor/dws/dws" ]; then
    echo "→ 内置钉钉 dws CLI 到 Resources/dws"
    cp "Vendor/dws/dws" "$APP/Contents/Resources/dws"
    chmod +x "$APP/Contents/Resources/dws"
    codesign --force --sign - "$APP/Contents/Resources/dws" >/dev/null 2>&1 || true
else
    echo "⚠ 未找到 Vendor/dws/dws，跳过内置（可下载 dws-darwin-arm64.tar.gz 解压至此）"
fi
chmod +x "$APP/Contents/MacOS/AkszyJW"
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true
touch "$APP"
echo "✓ 已生成 $APP"
