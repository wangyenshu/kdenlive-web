#!/bin/bash
# Builds the native code generators required to cross-compile KDE Frameworks.
source "$(dirname "$0")/env.sh"
h(){ local n=$1; shift; [ -f "$BUILD/.done-host-$n" ] && return; mkdir -p "$BUILD/host-$n"; cd "$BUILD/host-$n"
  env -u CFLAGS -u CXXFLAGS cmake -GNinja "$SRC/kf/$n" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$HOST_PREFIX" -DCMAKE_PREFIX_PATH="$HOST_PREFIX;$QT_HOST" -DBUILD_TESTING=OFF -DBUILD_PYTHON_BINDINGS=OFF -DKDE_INSTALL_LIBDIR=lib -DBUILD_QCH=OFF "$@" > "$LOGS/host-$n.log" 2>&1 \
  && ninja >> "$LOGS/host-$n.log" 2>&1 && ninja install >> "$LOGS/host-$n.log" 2>&1 && touch "$BUILD/.done-host-$n" && echo "ok   host $n" || { echo "FAIL host $n"; grep -nE "rror" "$LOGS/host-$n.log" | head -5; }; }
h extra-cmake-modules
h kconfig -DKCONFIG_USE_GUI=OFF -DKCONFIG_USE_QML=OFF -DUSE_DBUS=OFF
h kcoreaddons -DKCOREADDONS_USE_QML=OFF -DUSE_DBUS=OFF -DENABLE_PCH=OFF
h sonnet -DSONNET_USE_WIDGETS=OFF -DSONNET_USE_QML=OFF -DSONNET_NO_BACKENDS=ON
h breeze-icons -DWITH_ICONS_LIBRARY=OFF -DSKIP_INSTALL_ICONS=OFF
# Use Qt's FindEGL module: the one in extra-cmake-modules does not support Emscripten
cp "$PREFIX/lib/cmake/Qt6/3rdparty/extra-cmake-modules/find-modules/FindEGL.cmake" "$HOST_PREFIX/share/ECM/find-modules/" 2>/dev/null || true
cp "$BUILD"/host-breeze-icons/bin/{generate-symbolic-dark,qrcAlias} "$HOST_PREFIX/lib/cmake/"
# KF6Package expects an exported target file for its host tools, although kpackagetool is not used
mkdir -p "$HOST_PREFIX/lib/cmake/KF6Package"
T="$HOST_PREFIX/lib/cmake/KF6Package/KF6PackageToolsTargets.cmake"; [ -f "$T" ] || echo '# intentionally empty' > "$T"
