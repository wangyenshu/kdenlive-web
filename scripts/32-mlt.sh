#!/bin/bash
# Builds MLT with static modules. Requires Qt, FFmpeg and frei0r.
source "$(dirname "$0")/env.sh"; mkdir -p "$BUILD/mlt"; cd "$BUILD/mlt"; C="$PORT_ROOT/compat"
F="$WASM_ABI_FLAGS -I$C/dl -I$C/sdl -I$C/sdl/SDL2 -I$PREFIX/include"
# Imported target for the SDL audio replacement
mkdir -p "$PREFIX/lib/cmake/SDL2"; cat > "$PREFIX/lib/cmake/SDL2/SDL2Config.cmake" <<PY
if(NOT TARGET SDL2::SDL2)
  add_library(SDL2::SDL2 INTERFACE IMPORTED)
endif()
set(SDL2_FOUND TRUE)
PY
cat > "$PREFIX/lib/pkgconfig/frei0r.pc" <<PY
prefix=$PREFIX
Name: frei0r
Description: static frei0r
Version: 2.5.0
Cflags: -I$PREFIX/include
PY
[ -f build.ninja ] || cmake -DCMAKE_TOOLCHAIN_FILE="$PREFIX/lib/cmake/Qt6/qt.toolchain.cmake" -GNinja "$SRC/mlt" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$PREFIX" -DCMAKE_PREFIX_PATH="$PREFIX" \
  -DCMAKE_FIND_ROOT_PATH="$PREFIX;$EMSDK/upstream/emscripten/cache/sysroot" -DQT_HOST_PATH="$QT_HOST" -DMLT_LIBRARY_TYPE=STATIC -DCMAKE_C_FLAGS="$F" -DCMAKE_CXX_FLAGS="$F" -DCLANG_FORMAT=OFF \
  -DMOD_AVFORMAT=ON -DUSE_AVDEVICE=ON -DMOD_FREI0R=ON -DMOD_KDENLIVE=ON -DMOD_NORMALIZE=ON -DMOD_OLDFILM=ON -DMOD_PLUS=ON -DMOD_PLUSGPL=ON -DMOD_QT6=ON -DMOD_RESAMPLE=ON -DMOD_RUBBERBAND=ON \
  -DMOD_SDL2=ON -DMOD_VIDSTAB=ON -DMOD_VORBIS=ON -DMOD_XINE=ON -DMOD_XML=ON \
  -DMOD_DECKLINK=OFF -DMOD_GDK=OFF -DMOD_GLAXNIMATE_QT6=OFF -DMOD_JACKRACK=OFF -DMOD_MOVIT=OFF -DMOD_NDI=OFF -DMOD_OPENCV=OFF -DMOD_OPENFX=OFF -DMOD_PLACEBO=OFF -DMOD_RTAUDIO=OFF -DMOD_RNNOISE=OFF -DMOD_SOX=OFF -DMOD_SPATIALAUDIO=OFF > "$LOGS/mlt.log" 2>&1 || { grep -A8 "CMake Error" "$LOGS/mlt.log" | head -30; exit 1; }
: > "$LOGS/mlt.log"; ninja -k 0 -j$JOBS >> "$LOGS/mlt.log" 2>&1 && ninja install >> "$LOGS/mlt.log" 2>&1 && echo "ok mlt" || { grep -E "error:|ninja: error" "$LOGS/mlt.log" | sort -u | head -${ERR:-25} | cut -c1-220; exit 1; }
