#!/bin/bash
# Builds and links Kdenlive. Later runs are incremental.
# LINK_EXTRA sets the link options. They are stored when the build directory is configured.
source "$(dirname "$0")/env.sh"; mkdir -p "$BUILD/kdenlive"; cd "$BUILD/kdenlive"; L="$PREFIX/lib"
K="$SRC/kdenlive-26.12.0"; export CFLAGS="$WASM_ABI_FLAGS" CXXFLAGS="$WASM_ABI_FLAGS"
libs="$(ls $L/libmlt*.a | grep -v 'libmlt-7\|libmlt++' | tr '\n' ';')$L/libmlt-7.a;$L/libwasm_programs.a;$L/libwasm_process.a;$L/libfrei0r_static.a;$L/libkio_file.a;$L/plugins/kiconthemes6/iconengines/libKIconEnginePlugin.a"
for l in avdevice avfilter avformat avcodec swresample swscale avutil x264 vpx opus vorbisenc vorbisfile vorbis ogg mp3lame dav1d webp webpmux sharpyuv vidstab rubberband samplerate fftw3 ass fontconfig fribidi xml2 z; do libs="$libs;$L/lib$l.a"; done
for a in $L/kdestyle/*.a; do libs="$libs;$a"; done; sobjs="$(ls $L/kdestyle/*.o | tr '\n' ';')"
# QML modules of KDE: plugin archives and the object files with their registration and resources
for a in $(find $L -name 'lib*irigami*.a' -o -name 'libKF6I18nQmlplugin.a' -o -name 'libnewstuffqmlplugin*.a' -o -name 'libknewstuff_qml_STATIC.a' -o -name 'libpurposequickplugin.a'); do libs="$libs;$a"; done
objs="$(find $L -path '*objects-Release*' -name '*.o' | grep -E 'objects-Release/(Kirigami|KF6I18nQmlplugin_init)' | grep -v autogen | tr '\n' ';')"
opts="-sFORCE_FILESYSTEM=1;-lidbfs.js;-sEXIT_RUNTIME=0;-sDEFAULT_PTHREAD_STACK_SIZE=2MB;${LINK_EXTRA:--O1;--profiling-funcs}"
pre="Qt6Gui;Qt6GuiPrivate;Qt6Widgets;Qt6Network;Qt6Svg;Qt6Xml;Qt6Qml;Qt6Quick;KF6Notifications;KF6BreezeIcons;KF6Archive;KF6JobWidgets;KF6Syndication;KF6Attica;KF6Package;KF6Kirigami"
[ -f build.ninja ] || cmake -DCMAKE_TOOLCHAIN_FILE="$PREFIX/lib/cmake/Qt6/qt.toolchain.cmake" -GNinja "$K" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$PREFIX" -DCMAKE_PREFIX_PATH="$PREFIX" \
  -DCMAKE_FIND_ROOT_PATH="$PREFIX;$HOST_PREFIX;$EMSDK/upstream/emscripten/cache/sysroot" -DECM_DIR="$HOST_PREFIX/share/ECM/cmake" -DKF6_HOST_TOOLING="$HOST_PREFIX/lib/cmake" -DQT_HOST_PATH="$QT_HOST" \
  -DBUILD_SHARED_LIBS=OFF -DBUILD_TESTING=OFF -DUSE_DBUS=OFF -DRELEASE_BUILD=ON -DKDE_INSTALL_LIBDIR=lib -DCMAKE_DISABLE_FIND_PACKAGE_KF6DocTools=ON -DCMAKE_DISABLE_FIND_PACKAGE_KF6Crash=ON \
  -DWASM_PREFIND="$pre" -DCMAKE_PROJECT_INCLUDE="$PORT_ROOT/compat/cmake/prefind.cmake" -DKDENLIVE_WASM_LIBRARIES="$sobjs$objs$libs" -DKDENLIVE_WASM_LINK_OPTIONS="$opts" > "$LOGS/kdenlive.log" 2>&1 \
  || { grep -A9 "CMake Error" "$LOGS/kdenlive.log" | head -${ERR:-40}; exit 1; }
[ "$1" = configure ] && exit 0
: > "$LOGS/kdenlive.log"
ninja -k 0 -j$JOBS ${1:-} >> "$LOGS/kdenlive.log" 2>&1 && echo "ok kdenlive" || { grep -E "error:|undefined symbol" "$LOGS/kdenlive.log" | sort -u | head -${ERR:-40} | cut -c1-230; exit 1; }
