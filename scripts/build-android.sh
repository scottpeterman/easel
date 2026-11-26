#!/usr/bin/env bash
# Build a signed Easeletch APK for Android (arm64-v8a) on Linux.
#
#   scripts/build-android.sh --setup      install Qt for Android, the SDK and NDK
#   scripts/build-android.sh              configure, build and sign
#
# Signing: set EASELETCH_KEYSTORE (path to a .jks) and EASELETCH_KEYSTORE_PASS.
# Every update must be signed with the same key or Android refuses to install
# it over the old one. Without a keystore the unsigned APK is left in place.
#
# Install on the tablet: adb install -r dist/easeletch-<version>-android-arm64.apk

set -euo pipefail

QT_VERSION="6.10.3"
NDK_VERSION="27.2.12479018"   # r27c, what Qt 6.10 for Android is built with
PLATFORM="android-36"
BUILD_TOOLS="36.0.0"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
QT_BASE="${QT_BASE:-/opt/qt-android}"
ANDROID_SDK_ROOT="${ANDROID_SDK_ROOT:-/opt/android-sdk}"
ANDROID_NDK_ROOT="$ANDROID_SDK_ROOT/ndk/$NDK_VERSION"
QT_ANDROID="$QT_BASE/$QT_VERSION/android_arm64_v8a"
QT_HOST="$QT_BASE/$QT_VERSION/gcc_64"
BUILD_DIR="$ROOT/build-android"
export ANDROID_SDK_ROOT ANDROID_NDK_ROOT

setup() {
    command -v java >/dev/null || { echo "Install a JDK (17 or 21) first." >&2; exit 1; }
    python3 -m pip install --user --break-system-packages -q aqtinstall || python3 -m pip install --user -q aqtinstall
    python3 -m aqt install-qt linux desktop "$QT_VERSION" linux_gcc_64 -m qtshadertools -O "$QT_BASE"
    python3 -m aqt install-qt all_os android "$QT_VERSION" android_arm64_v8a -m qtshadertools -O "$QT_BASE"

    if [[ ! -x "$ANDROID_SDK_ROOT/cmdline-tools/latest/bin/sdkmanager" ]]; then
        local tmp zip
        tmp="$(mktemp -d)"
        zip="$(curl -fsSL https://dl.google.com/android/repository/repository2-3.xml | grep -oE 'commandlinetools-linux-[0-9]+_latest\.zip' | sort -u | tail -1)"
        curl -fsSL -o "$tmp/ct.zip" "https://dl.google.com/android/repository/$zip"
        mkdir -p "$ANDROID_SDK_ROOT/cmdline-tools"
        unzip -q -o "$tmp/ct.zip" -d "$tmp"
        rm -rf "$ANDROID_SDK_ROOT/cmdline-tools/latest"
        mv "$tmp/cmdline-tools" "$ANDROID_SDK_ROOT/cmdline-tools/latest"
        rm -rf "$tmp"
    fi
    local sdkmanager="$ANDROID_SDK_ROOT/cmdline-tools/latest/bin/sdkmanager"
    yes | "$sdkmanager" --sdk_root="$ANDROID_SDK_ROOT" --licenses >/dev/null || true
    "$sdkmanager" --sdk_root="$ANDROID_SDK_ROOT" "platform-tools" "platforms;$PLATFORM" "build-tools;$BUILD_TOOLS" "ndk;$NDK_VERSION"
    echo "Toolchain ready. Build with: scripts/build-android.sh"
}

build() {
    [[ -x "$QT_ANDROID/bin/qt-cmake" ]] || { echo "Qt for Android not found in $QT_BASE; run with --setup." >&2; exit 1; }
    [[ -d "$ANDROID_NDK_ROOT" ]] || { echo "NDK $NDK_VERSION not found; run with --setup." >&2; exit 1; }

    "$QT_ANDROID/bin/qt-cmake" -S "$ROOT" -B "$BUILD_DIR" -G Ninja -DCMAKE_BUILD_TYPE=Release -DEASELETCH_BUILD_TESTS=OFF -DQT_HOST_PATH="$QT_HOST" -DANDROID_SDK_ROOT="$ANDROID_SDK_ROOT" -DANDROID_NDK_ROOT="$ANDROID_NDK_ROOT"

    # Gradle pulls from Maven Central, which sometimes answers 429; retry a couple of times.
    local attempt
    for attempt in 1 2 3; do
        if cmake --build "$BUILD_DIR" -j"$(nproc)"; then
            break
        fi
        [[ $attempt -eq 3 ]] && exit 1
        echo "Build failed (attempt $attempt); retrying in 20 s..." >&2
        sleep 20
    done

    local version unsigned out bt
    version="$(sed -nE 's/^project\(Easeletch VERSION ([0-9.]+).*/\1/p' "$ROOT/CMakeLists.txt")"
    unsigned="$BUILD_DIR/src/app/android-build/build/outputs/apk/release/android-build-release-unsigned.apk"
    mkdir -p "$ROOT/dist"
    out="$ROOT/dist/easeletch-$version-android-arm64.apk"
    bt="$ANDROID_SDK_ROOT/build-tools/$BUILD_TOOLS"

    if [[ -z "${EASELETCH_KEYSTORE:-}" ]]; then
        echo "EASELETCH_KEYSTORE not set; unsigned APK left at $unsigned" >&2
        exit 0
    fi
    "$bt/zipalign" -f -p 4 "$unsigned" "$BUILD_DIR/aligned.apk"
    "$bt/apksigner" sign --ks "$EASELETCH_KEYSTORE" --ks-key-alias "${EASELETCH_KEY_ALIAS:-easeletch}" --ks-pass env:EASELETCH_KEYSTORE_PASS --out "$out" "$BUILD_DIR/aligned.apk"
    rm -f "$out.idsig" "$BUILD_DIR/aligned.apk"
    "$bt/apksigner" verify "$out"
    echo "Signed APK: $out"
}

case "${1:-}" in
    --setup) setup ;;
    "") build ;;
    *) echo "usage: $0 [--setup]" >&2; exit 2 ;;
esac
