#!/bin/bash
# Builds KDDockWidgets, the docking framework of Kdenlive's main window.
set -e; source "$(dirname "$0")/env.sh"; mkdir -p "$BUILD/kddw"; cd "$BUILD/kddw"
export CFLAGS="$WASM_ABI_FLAGS" CXXFLAGS="$WASM_ABI_FLAGS"
[ -f build.ninja ] || cmake -DCMAKE_TOOLCHAIN_FILE="$PREFIX/lib/cmake/Qt6/qt.toolchain.cmake" -GNinja "$SRC/media/kddw" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$PREFIX" -DQT_HOST_PATH="$QT_HOST" \
  -DKDDockWidgets_QT6=ON -DKDDockWidgets_STATIC=ON -DKDDockWidgets_FRONTENDS=qtwidgets -DKDDockWidgets_EXAMPLES=OFF -DKDDockWidgets_TESTS=OFF -DKDDockWidgets_NO_SPDLOG=ON -DKDDockWidgets_X11EXTRAS=OFF > "$LOGS/kddw.log" 2>&1 || { grep -A8 "CMake Error" "$LOGS/kddw.log" | head -20; exit 1; }
ninja -k 0 -j$JOBS >> "$LOGS/kddw.log" 2>&1 && ninja install >> "$LOGS/kddw.log" 2>&1 && echo "ok kddockwidgets" || { grep -E "error:" "$LOGS/kddw.log" | sort -u | head -20 | cut -c1-200; exit 1; }
