#!/bin/bash
# Builds Qt for WebAssembly: static, with threads, native exceptions and JSPI.
set -e; source "$(dirname "$0")/env.sh"
mkdir -p "$BUILD/qtbase"; cd "$BUILD/qtbase"
[ -f build.ninja ] || "$SRC/qtbase/configure" -qt-host-path "$QT_HOST" -platform wasm-emscripten -prefix "$PREFIX" \
  -release -static -nomake tests -nomake examples \
  -feature-thread -feature-wasm-exceptions -feature-wasm-jspi -feature-wasm-simd128 \
  -no-feature-sql -no-feature-testlib -no-warnings-are-errors \
  -- -GNinja -DQT_BUILD_TOOLS_BY_DEFAULT=OFF
[ -f "$PREFIX/lib/libQt6Widgets.a" ] || { cmake --build . --parallel $JOBS; cmake --install . >/dev/null; }
# Qt's WebP plugin has to use the libwebp that FFmpeg uses. Its bundled copy would define the same symbols again.
ONLY=webp bash "$PORT_ROOT/scripts/20-media.sh"
for m in ${QT_MODULES:-qtsvg qtimageformats qtshadertools qtdeclarative qtmultimedia qtnetworkauth}; do
  mkdir -p "$BUILD/$m"; cd "$BUILD/$m"
  extra=""; [ $m != qtimageformats ] || extra="-DFEATURE_system_webp=ON"
  [ $m != qtdeclarative ] || extra="-DQT_FEATURE_qml_debug=OFF -DQT_FEATURE_qml_profiler=OFF -DQT_FEATURE_qml_preview=OFF -DQT_FEATURE_quick_designer=OFF -DFEATURE_quick_pixmap_cache_threaded_download=ON"
  [ -f build.ninja ] || cmake -DCMAKE_TOOLCHAIN_FILE="$PREFIX/lib/cmake/Qt6/qt.toolchain.cmake" -GNinja "$SRC/$m" -DCMAKE_BUILD_TYPE=Release -DQT_BUILD_TESTS=OFF -DQT_BUILD_EXAMPLES=OFF $extra
  cmake --build . --parallel $JOBS; cmake --install . >/dev/null; echo "=== $m done $(date +%T)"
done
