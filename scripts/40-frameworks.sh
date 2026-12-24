#!/bin/bash
# Builds KDE Frameworks as static libraries without D-Bus, X11 and Wayland, and the Breeze style.
# Usage: 40-frameworks.sh [framework ...]
source "$(dirname "$0")/env.sh"
export CFLAGS="$WASM_ABI_FLAGS" CXXFLAGS="$WASM_ABI_FLAGS"
declare -A OPT=(
 [ki18n]="-DBUILD_WITH_QML=${I18N_QML:-ON}" [kguiaddons]="-DWITH_WAYLAND=OFF -DWITH_X11=OFF -DBUILD_GEO_SCHEME_HANDLER=OFF"
 [kcoreaddons]="-DENABLE_INOTIFY=OFF -DENABLE_PROCSTAT=OFF -DENABLE_PCH=OFF -DKCOREADDONS_USE_QML=OFF" [kconfig]="-DKCONFIG_USE_QML=OFF"
 [karchive]="-DWITH_BZIP2=OFF -DWITH_LIBLZMA=OFF -DWITH_OPENSSL=OFF -DWITH_LIBZSTD=OFF"
 [kwindowsystem]="-DKWINDOWSYSTEM_X11=OFF -DKWINDOWSYSTEM_WAYLAND=OFF -DKWINDOWSYSTEM_QML=OFF" [kjobwidgets]="-DWITH_X11=OFF"
 [breeze]="-DBUILD_QT5=OFF -DWITH_DECORATIONS=OFF -DWITH_WALLPAPERS=OFF -DBUILD_CURSOR=OFF" [breeze-icons]="-DWITH_ICONS_LIBRARY=ON -DSKIP_INSTALL_ICONS=ON" [kiconthemes]="-DKICONTHEMES_USE_QTQUICK=OFF -DUSE_BreezeIcons=ON"
 [sonnet]="-DSONNET_USE_QML=ON -DSONNET_NO_BACKENDS=ON" [solid]="-DUDEV_DISABLED=ON" [ktextwidgets]="-DWITH_TEXT_TO_SPEECH=OFF" [kio]="-DWITH_X11=OFF -DWITH_WAYLAND=OFF -DENABLE_PCH=OFF -DBUILD_DESIGNERPLUGIN=OFF"
 [kxmlgui]="-DFORCE_DISABLE_KGLOBALACCEL=ON" [attica]="-DATTICA_STATIC_BUILD=ON" [kcrash]="-DWITH_X11=OFF" [kauth]="-DKAUTH_BACKEND_NAME=FAKE -DKAUTH_HELPER_BACKEND_NAME=FAKE" )
Q="Qt6Gui;Qt6GuiPrivate;Qt6Widgets;Qt6Network;Qt6Svg;Qt6Xml"
declare -A PRE=( [sonnet]="$Q;Qt6Qml;Qt6Quick" [kxmlgui]="$Q" [breeze]="$Q;Qt6Qml;Qt6Quick;KF6BreezeIcons;KF6Archive" [kio]="$Q;KF6Notifications;KF6BreezeIcons;KF6Archive" [ktextwidgets]="$Q" [knotifyconfig]="$Q;KF6Notifications;KF6BreezeIcons;KF6Archive;KF6JobWidgets"
 [qqc2-desktop-style]="$Q;Qt6Qml;Qt6Quick;KF6BreezeIcons;KF6Archive;KF6Kirigami" [knewstuff]="$Q;Qt6Qml;Qt6Quick;KF6Notifications;KF6BreezeIcons;KF6Archive;KF6JobWidgets" [purpose]="$Q;Qt6Qml;Qt6Quick;KF6Notifications;KF6BreezeIcons;KF6Archive;KF6JobWidgets" [kirigami]="$Q;Qt6Qml;Qt6Quick" [kpackage]="$Q" [kfilemetadata]="$Q" )
k(){ local n=$1; [ -f "$BUILD/.done-kf-$n" ] && return; mkdir -p "$BUILD/kf-$n"; cd "$BUILD/kf-$n"
  { [ -f build.ninja ] || cmake -DCMAKE_TOOLCHAIN_FILE="$PREFIX/lib/cmake/Qt6/qt.toolchain.cmake" -GNinja "${KSRC:-$SRC/kf}/$n" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$PREFIX" -DCMAKE_PREFIX_PATH="$PREFIX" \
    -DCMAKE_FIND_ROOT_PATH="$PREFIX;$HOST_PREFIX;$EMSDK/upstream/emscripten/cache/sysroot" -DHAVE_DLADDR=OFF -DECM_DIR="$HOST_PREFIX/share/ECM/cmake" -DKF6_HOST_TOOLING="$HOST_PREFIX/lib/cmake" -DQT_HOST_PATH="$QT_HOST" \
    -DBUILD_SHARED_LIBS=OFF -DBUILD_TESTING=OFF -DBUILD_PYTHON_BINDINGS=OFF -DBUILD_DESIGNERPLUGIN=OFF -DUSE_DBUS=OFF -DKF_IGNORE_PLATFORM_CHECK=ON -DCMAKE_PROJECT_INCLUDE="$PORT_ROOT/compat/cmake/no-tools.cmake" -DBUILD_QCH=OFF -DKDE_INSTALL_LIBDIR=lib -DKF_SKIP_PO_PROCESSING=${SKIP_PO:-ON} \
    -DCMAKE_DISABLE_FIND_PACKAGE_KF6DocTools=ON -DWASM_PREFIND="${PRE[$n]}" ${OPT[$n]} ; } > "$LOGS/kf-$n.log" 2>&1 || { echo "CONF $n"; grep -A6 "CMake Error" "$LOGS/kf-$n.log" | head -${ERR:-12}; return 1; }
  ninja -j$JOBS -k ${KEEP:-20} >> "$LOGS/kf-$n.log" 2>&1 && ninja install >> "$LOGS/kf-$n.log" 2>&1 && touch "$BUILD/.done-kf-$n" && echo "ok   $n" || { echo "FAIL $n"; grep -E "error:|undefined symbol" "$LOGS/kf-$n.log" | sort -u | head -${ERR:-12} | cut -c1-230; return 1; }; }
for f in ${@:-kconfig kcoreaddons kcodecs karchive kwidgetsaddons kguiaddons kitemviews kwindowsystem solid sonnet attica syndication ki18n kcolorscheme breeze-icons kiconthemes kcompletion kconfigwidgets kservice kauth kbookmarks knotifications kjobwidgets kxmlgui kio ktextwidgets kpackage knotifyconfig kfilemetadata knewstuff kirigami purpose qqc2-desktop-style}; do k $f; done
[ -f "$BUILD/kf-kio/lib/libkio_file.a" ] && cp "$BUILD/kf-kio/lib/libkio_file.a" "$PREFIX/lib/"
[ -f "$BUILD/kf-knewstuff/lib/libknewstuff_qml_STATIC.a" ] && cp "$BUILD/kf-knewstuff/lib/libknewstuff_qml_STATIC.a" "$PREFIX/lib/"
[ -n "$1" ] || KSRC="$SRC" k breeze
# Collect the style plugins, which are linked into the application
B="$BUILD/kf-qqc2-desktop-style"; if [ -d "$B/bin" ]; then mkdir -p "$PREFIX/lib/kdestyle"
  cp "$B/lib/liborg.kde.desktop.a" "$B/bin/org/kde/desktop/liborg_kde_desktop.a" "$B/bin/org/kde/qqc2desktopstyle/private/libqqc2desktopstyleplugin.a" "$B/bin/org/kde/desktop/private/liborg_kde_desktop_private.a" "$PREFIX/lib/plugins/styles/libbreeze6.a" "$PREFIX/lib/kdestyle/" 2>/dev/null
  for o in $(find "$B" -name '*.o' | grep -E '_resources_[0-9]'); do cp "$o" "$PREFIX/lib/kdestyle/$(echo "${o#$B/}" | tr '/' '_')"; done; fi
S="$BUILD/kf-sonnet"; [ -d "$S/bin/org" ] && mkdir -p "$PREFIX/lib/kdestyle" && cp "$S/bin/org/kde/sonnet/libsonnetquickplugin.a" "$PREFIX/lib/kdestyle/" && cp "$S"/src/quick/CMakeFiles/sonnetquickplugin_resources_1.dir/.qt/rcc/*.o "$PREFIX/lib/kdestyle/"
true
