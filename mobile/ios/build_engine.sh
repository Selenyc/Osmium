#!/bin/sh
# Personal iPad build: separate macOS build tools from the arm64 device SDK.
set -eu

if [ -n "${OSMIUM_PREBUILT_IOS_ENGINE:-}" ]; then
    test "$PLATFORM_NAME" = iphoneos && test "$ARCHS" = arm64 || exit 1
    test "$(xcrun lipo -archs "$OSMIUM_PREBUILT_IOS_ENGINE")" = arm64
    cp "$OSMIUM_PREBUILT_IOS_ENGINE" "$SCRIPT_OUTPUT_FILE_0"
    exit 0
fi

# Xcode does not always inherit Homebrew's bin directories.
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
if ! command -v cmake >/dev/null 2>&1; then
    echo "error: CMake 3.22 or later is required to build the Osmium iOS engine."
    exit 1
fi

build="$TARGET_TEMP_DIR/osmium-engine"
archs=$(printf '%s' "$ARCHS" | tr ' ' ';')
sdk_path="$(xcrun --sdk "$PLATFORM_NAME" --show-sdk-path)"
set --
if [ "$PLATFORM_NAME" = iphoneos ] && [ "$ARCHS" = arm64 ]; then
    # Opus uses SYSTEM_PROCESSOR for its intrinsics, not OSX_ARCHITECTURES.
    target="arm64-apple-ios$IPHONEOS_DEPLOYMENT_TARGET"
    # /usr/bin/cc can inject the host sysroot when invoked outside Xcode.
    # Use the selected Xcode toolchain directly and set the device sysroot for
    # all three CMake languages, including the Objective-C++ video decoder.
    device_cc="$(xcrun --sdk iphoneos --find clang)"
    device_cxx="$(xcrun --sdk iphoneos --find clang++)"
    device_flags="-isysroot \"$sdk_path\" -Werror=incompatible-sysroot"
    unset CC CXX CFLAGS CXXFLAGS CPPFLAGS LDFLAGS
    export SDKROOT="$sdk_path"
    set -- -DCMAKE_SYSTEM_PROCESSOR=arm64 \
        "-DCMAKE_C_COMPILER=$device_cc" "-DCMAKE_CXX_COMPILER=$device_cxx" \
        "-DCMAKE_OBJCXX_COMPILER=$device_cxx" \
        "-DCMAKE_C_FLAGS:STRING=$device_flags" "-DCMAKE_CXX_FLAGS:STRING=$device_flags" \
        "-DCMAKE_OBJCXX_FLAGS:STRING=$device_flags" \
        "-DCMAKE_C_COMPILER_TARGET=$target" "-DCMAKE_CXX_COMPILER_TARGET=$target" \
        "-DCMAKE_OBJCXX_COMPILER_TARGET=$target"
fi
cmake -S "$SRCROOT/../native" -B "$build" -G "Unix Makefiles" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_SYSTEM_NAME=iOS \
    -DCMAKE_OSX_SYSROOT="$sdk_path" \
    -DCMAKE_OSX_ARCHITECTURES="$archs" \
    -DCMAKE_OSX_DEPLOYMENT_TARGET="$IPHONEOS_DEPLOYMENT_TARGET" "$@"
cmake --build "$build" --target osmium_ios_engine --parallel
if [ "$PLATFORM_NAME" = iphoneos ] && [ "$ARCHS" = arm64 ]; then
    # Cargo also compiles macOS host tools. Limit device flags to the iOS target.
    unset SDKROOT
    export CC_aarch64_apple_ios="$device_cc"
    export CFLAGS_aarch64_apple_ios="-target $target -isysroot $sdk_path"
    # Homebrew's standalone Cargo may precede rustup after Xcode adjusts PATH.
    if command -v rustup >/dev/null 2>&1; then
        rustc_path="$(rustup which rustc)"
        cargo_path="$(rustup which cargo)"
        export RUSTC="$rustc_path" PATH="$(dirname "$cargo_path"):$PATH"
    fi
fi
export CARGO_TARGET_DIR="$TARGET_TEMP_DIR/osmium-h3"
python3 "$SRCROOT/../../native/osmium-h3/build.py" "$PLATFORM_NAME" "$ARCHS" "$build/libosmium_h3.a"
xcrun libtool -static -o "$SCRIPT_OUTPUT_FILE_0" \
    "$build/libosmium_h3.a" "$build/lib/libosmium_ios_engine.a" "$build/lib/libmbedx509.a" "$build/lib/libmbedcrypto.a" "$build/lib/libopus.a"
