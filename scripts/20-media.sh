#!/bin/bash
# Builds the codecs and support libraries as static archives.
# ONLY="lib ..." restricts the build to the given libraries.
source "$(dirname "$0")/env.sh"; M="$SRC/media"
export CFLAGS="$WASM_ABI_FLAGS -O3" CXXFLAGS="$WASM_ABI_FLAGS -O3" LDFLAGS="$WASM_ABI_FLAGS"
stamp(){ [ -f "$BUILD/.done-$1" ]; }
run(){ local n=$1; shift; if stamp $n; then return; fi; mkdir -p "$BUILD/$n"; ( cd "$BUILD/$n"; set -e; "$@" ) > "$LOGS/$n.log" 2>&1 && { touch "$BUILD/.done-$n"; echo "ok   $n"; } || { echo "FAIL $n"; grep -nE "error|Error|ERROR" "$LOGS/$n.log" | head -${ERR:-6}; }; }
cm(){ local s=$1; shift; emcmake cmake -GNinja "$s" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$PREFIX" -DCMAKE_FIND_ROOT_PATH="$PREFIX" -DCMAKE_PREFIX_PATH="$PREFIX" -DBUILD_SHARED_LIBS=OFF -DCMAKE_POLICY_VERSION_MINIMUM=3.5 "$@"; ninja -j$JOBS; ninja install; }
ac(){ local s=$1; shift; emconfigure "$s/configure" --host=wasm32-unknown-emscripten --prefix="$PREFIX" --disable-shared --enable-static "$@"; emmake make -j$JOBS; emmake make install; }
b_zlib(){ cp -r $M/zlib/. .; emconfigure ./configure --static --prefix=$PREFIX; emmake make -j$JOBS libz.a; emmake make install; }
b_xml2(){ cm $M/libxml2 -DLIBXML2_WITH_PYTHON=OFF -DLIBXML2_WITH_ICONV=OFF -DLIBXML2_WITH_LZMA=OFF -DLIBXML2_WITH_ZLIB=OFF -DLIBXML2_WITH_TESTS=OFF -DLIBXML2_WITH_PROGRAMS=OFF -DLIBXML2_WITH_HTTP=OFF; }
b_x264(){ sed 's/-Wl,-soname[^ ]*//' $M/x264/configure > /dev/null; emconfigure $M/x264/configure --host=i686-gnu --prefix=$PREFIX --enable-static --disable-cli --disable-asm --disable-opencl --extra-cflags="$CFLAGS" --extra-ldflags="$LDFLAGS"; emmake make -j$JOBS; emmake make install; }
b_opus(){ cm $M/opus -DOPUS_BUILD_PROGRAMS=OFF -DOPUS_BUILD_TESTING=OFF -DOPUS_DISABLE_INTRINSICS=ON; }
b_ogg(){ cm $M/ogg -DBUILD_TESTING=OFF -DINSTALL_DOCS=OFF; }
b_vorbis(){ cm $M/vorbis -DOGG_ROOT=$PREFIX; }
b_lame(){ emconfigure $M/lame/configure --host=i686-linux --prefix=$PREFIX --disable-shared --enable-static --disable-frontend --disable-gtktest --disable-decoder; emmake make -j$JOBS; emmake make install; }
b_vpx(){ emconfigure $M/libvpx/configure --prefix=$PREFIX --target=generic-gnu --disable-examples --disable-tools --disable-docs --disable-unit-tests --enable-vp8 --enable-vp9 --enable-multithread --disable-runtime-cpu-detect --extra-cflags="$CFLAGS" --extra-cxxflags="$CXXFLAGS"; emmake make -j$JOBS; emmake make install; }
b_webp(){ cm $M/libwebp -DWEBP_BUILD_CWEBP=OFF -DWEBP_BUILD_DWEBP=OFF -DWEBP_BUILD_GIF2WEBP=OFF -DWEBP_BUILD_IMG2WEBP=OFF -DWEBP_BUILD_VWEBP=OFF -DWEBP_BUILD_WEBPINFO=OFF -DWEBP_BUILD_WEBPMUX=OFF -DWEBP_BUILD_EXTRAS=OFF -DWEBP_BUILD_ANIM_UTILS=OFF -DWEBP_USE_THREAD=ON; }
cross(){ python3 - "$BUILD/cross.txt" <<PY
import os,sys
f=os.environ["WASM_ABI_FLAGS"].split(); a=repr(f+["-O3"]); l=repr(f)
open(sys.argv[1],"w").write(f"""[binaries]
c='emcc'
cpp='em++'
ar='emar'
ranlib='emranlib'
pkg-config='pkg-config'
[built-in options]
c_args={a}
cpp_args={a}
c_link_args={l}
cpp_link_args={l}
[host_machine]
system='emscripten'
cpu_family='wasm32'
cpu='wasm32'
endian='little'
""")
PY
}
b_dav1d(){ cross; meson setup --cross-file $BUILD/cross.txt --prefix=$PREFIX --libdir=lib --default-library=static --buildtype=release -Denable_asm=false -Denable_tools=false -Denable_tests=false . $M/dav1d; ninja -j$JOBS; ninja install; }
b_samplerate(){ cm $M/libsamplerate -DBUILD_TESTING=OFF -DLIBSAMPLERATE_EXAMPLES=OFF; }
b_fftw(){ emconfigure $SRC/media/fftw-3.3.10/configure --host=i686-linux --prefix=$PREFIX --disable-shared --enable-static --disable-fortran --disable-doc; emmake make -j$JOBS; emmake make install; }
b_vidstab(){ cm $M/vidstab -DUSE_OMP=OFF -DSSE2_FOUND=OFF -DSSE3_FOUND=OFF; }
b_rubberband(){ cross; meson setup --cross-file $BUILD/cross.txt --prefix=$PREFIX --libdir=lib --default-library=static --buildtype=release -Dfft=builtin -Dresampler=builtin -Djni=disabled -Dladspa=disabled -Dlv2=disabled -Dvamp=disabled -Dcmdline=disabled -Dtests=disabled . $M/rubberband; ninja -j$JOBS; ninja install; }
b_imath(){ cm $M/imath -DBUILD_TESTING=OFF -DIMATH_INSTALL_PKG_CONFIG=OFF; }
b_otio(){ cm $M/otio -DOTIO_PYTHON_INSTALL=OFF -DOTIO_CXX_EXAMPLES=OFF -DBUILD_TESTING=OFF -DOTIO_SHARED_LIBS=OFF -DOTIO_FIND_IMATH=ON -DOTIO_DEPENDENCIES_INSTALL=ON; }
# Text libraries use the FreeType and HarfBuzz bundled with Qt to avoid duplicate symbols
b_textpc(){ local Q=$SRC/qtbase/src/3rdparty; mkdir -p $PREFIX/lib/pkgconfig
  printf 'Name: freetype2\nDescription: bundled with Qt\nVersion: 26.2.20\nCflags: -I%s/freetype/include\nLibs: %s/lib/libQt6BundledFreetype.a %s/lib/libQt6BundledLibpng.a %s/lib/libQt6BundledZLIB.a %s/lib/libQt6BundledHarfbuzz.a\n' $Q $PREFIX $PREFIX $PREFIX $PREFIX > $PREFIX/lib/pkgconfig/freetype2.pc
  printf 'Name: harfbuzz\nDescription: bundled with Qt\nVersion: 11.0.0\nCflags: -I%s/harfbuzz-ng/include/harfbuzz -I%s/harfbuzz-ng/src\nLibs: %s/lib/libQt6BundledHarfbuzz.a\n' $Q $Q $PREFIX > $PREFIX/lib/pkgconfig/harfbuzz.pc; }
b_fribidi(){ cross; meson setup --cross-file $BUILD/cross.txt --prefix=$PREFIX --libdir=lib --default-library=static --buildtype=release -Dbin=false -Ddocs=false -Dtests=false . $M/fribidi; ninja -j$JOBS; ninja install; }
b_fontconfig(){ cross; EM_PKG=1 meson setup --cross-file $BUILD/cross.txt --prefix=/usr --libdir=lib --sysconfdir=/etc --localstatedir=/var --default-library=static --buildtype=release -Dxml-backend=libxml2 -Dtests=disabled -Dtools=disabled -Ddoc=disabled -Dcache-build=disabled -Dnls=disabled . $M/fontconfig; ninja -j$JOBS; DESTDIR=$BUILD/fontconfig-stage ninja install; cp $BUILD/fontconfig-stage/usr/lib/libfontconfig.a $PREFIX/lib/; cp -r $BUILD/fontconfig-stage/usr/include/fontconfig $PREFIX/include/; sed "s|^prefix=.*|prefix=$PREFIX|" $BUILD/fontconfig-stage/usr/lib/pkgconfig/fontconfig.pc > $PREFIX/lib/pkgconfig/fontconfig.pc; }
b_libass(){ cross; meson setup --cross-file $BUILD/cross.txt --prefix=$PREFIX --libdir=lib --default-library=static --buildtype=release -Dasm=disabled -Dtest=disabled -Dfontconfig=enabled -Dlibunibreak=disabled . $M/libass; ninja -j$JOBS; ninja install; }
b_ffmpeg(){ emconfigure $M/ffmpeg/configure --prefix=$PREFIX --target-os=none --arch=wasm32 --enable-cross-compile --cc=emcc --cxx=em++ --ar=emar --ranlib=emranlib --nm="$EMSDK/upstream/bin/llvm-nm" --pkg-config=pkg-config --pkg-config-flags=--static \
  --disable-asm --disable-stripping --disable-doc --disable-programs --disable-debug --disable-network --disable-devices --disable-hwaccels --disable-autodetect \
  --enable-indev=lavfi --enable-gpl --enable-version3 --enable-static --disable-shared --enable-pthreads \
  --enable-zlib --enable-libx264 --enable-libvpx --enable-libopus --enable-libvorbis --enable-libmp3lame --enable-libdav1d --enable-libwebp --enable-libvidstab --enable-libass --enable-libfreetype --enable-libharfbuzz --enable-libfontconfig --enable-libfribidi \
  --extra-cflags="$WASM_ABI_FLAGS -I$PREFIX/include" --extra-cxxflags="$WASM_ABI_FLAGS" --extra-ldflags="$WASM_ABI_FLAGS -L$PREFIX/lib" --optflags="-O3"
  emmake make -j$JOBS; emmake make install; }
[ -d $M/fftw-3.3.10 ] || tar xf $M/fftw-3.3.10.tar.gz -C $M
for l in ${ONLY:-zlib xml2 ogg vorbis opus lame x264 webp samplerate vidstab rubberband dav1d vpx imath otio fftw textpc fribidi fontconfig libass ffmpeg}; do run $l b_$l; done
