#!/bin/bash
# Builds libwasm_programs.a: melt, ffmpeg, the module registry and the audio output.
source "$(dirname "$0")/env.sh"; O="$BUILD/programs"; mkdir -p "$O"; rm -f "$O"/*.o; C="$PORT_ROOT/compat"; FF="$SRC/media/ffmpeg"
set -e; I="-include $PREFIX/include/QtCore/wasm_proc_stdio.h"; cd "$O"
emcc $WASM_ABI_FLAGS -O2 -c "$C/dl/wasm_dl.c" -o wasm_dl.o
emcc $WASM_ABI_FLAGS -O2 -c "$C/programs/sysv_shm.c" -o sysv_shm.o
emcc $WASM_ABI_FLAGS -O3 -c "$C/sdl/wasm_audio.c" -o wasm_audio.o
M="-I$PREFIX/include/mlt-7 -DVERSION=\"7.42.0\" -DMELT_NOSDL -Dmain=melt_main -Dterm_init=melt_term_init -Dterm_exit=melt_term_exit -Dterm_read=melt_term_read -include sys/select.h"
for f in melt io; do emcc $WASM_ABI_FLAGS -O2 $I $M -c "$SRC/mlt/src/melt/$f.c" -o melt_$f.o; done
rename=""; for s in program_name program_birth_year show_help_default; do rename="$rename -D$s=ffmpeg_$s"; done
ffc(){ emcc $WASM_ABI_FLAGS -O2 $I -Dmain=ffmpeg_main $rename -DHAVE_AV_CONFIG_H=0 -I"$BUILD/ffmpeg" -I"$FF" -I"$FF/fftools" -I"$FF/compat/stdbit" -Wno-everything -include libavcodec/codec_desc.h -include libavcodec/version.h -include libavformat/version.h -include libavfilter/version.h -c "$1" -o "$2"; }
for f in "$FF"/fftools/ffmpeg*.c "$FF"/fftools/{cmdutils,opt_common,sync_queue,thread_queue}.c "$FF"/fftools/graph/graphprint.c "$FF"/fftools/textformat/*.c "$C/programs/resman_stub.c"; do ffc "$f" "ff_$(basename "$f" .c).o"; done
# HarfBuzz's FreeType integration, which Qt omits and FFmpeg's drawtext filter requires
Q3="$SRC/qtbase/src/3rdparty"; em++ $WASM_ABI_FLAGS -O2 -Wno-everything -DHAVE_FREETYPE=1 -DHAVE_FT_GET_VAR_BLEND_COORDINATES=1 -DHAVE_FT_SET_VAR_BLEND_COORDINATES=1 -DHAVE_FT_DONE_MM_VAR=1 -DHAVE_FT_GET_TRANSFORM=1 -DHB_EXTERN= -DHB_NDEBUG -DHAVE_PTHREAD=1 -I"$Q3/harfbuzz-ng/src" -I"$Q3/harfbuzz-ng/include/harfbuzz" -I"$Q3/freetype/include" -c "$Q3/harfbuzz-ng/src/hb-ft.cc" -o hb_ft.o
# Registry of the statically linked modules, used by wasm_dl.c
python3 - "$BUILD/frei0r/plugins.txt" "$PREFIX/lib/libfrei0r_static.a" "$EMSDK/upstream/bin/llvm-nm" > registry.c <<'PY'
import re,subprocess,sys
plugins=open(sys.argv[1]).read().split(); syms=set(re.findall(r'\bfr_\w+',subprocess.run([sys.argv[3],'--defined-only',sys.argv[2]],capture_output=True,text=True).stdout))
mods='core avformat frei0r kdenlive normalize oldfilm plus plusgpl qt6 resample rubberband sdl2 vidstab vorbis xine xml'.split()
f0r='init deinit get_plugin_info get_param_info construct destruct set_param_value get_param_value update update2'.split()
print('#include "wasm_dl.h"')
for m in mods: print(f'extern void mlt{m}_mlt_register(void); static const wasm_dl_symbol s_mlt{m}[]={{{{"mlt_register",(void*)mlt{m}_mlt_register}},{{0,0}}}};')
for p in plugins:
    c=re.sub(r'\W','_',p); have=[f for f in f0r if f'fr_{c}_f0r_{f}' in syms]
    print(''.join(f'extern void fr_{c}_f0r_{f}(void);' for f in have)+f'static const wasm_dl_symbol s_fr_{c}[]={{'+''.join(f'{{"f0r_{f}",(void*)fr_{c}_f0r_{f}}},' for f in have)+'{0,0}};')
print('const wasm_dl_module wasm_dl_modules[]={')
for m in mods: print(f'{{"libmlt{m}",s_mlt{m}}},')
for p in plugins: c=re.sub(r'\W','_',p); print(f'{{"{p}",s_fr_{c}}},')
print('{0,0}};')
PY
emcc $WASM_ABI_FLAGS -O2 -DWASM_DL_IMPL -I"$C/dl" -c registry.c -o registry.o
rm -f "$PREFIX/lib/libwasm_programs.a"; emar rcs "$PREFIX/lib/libwasm_programs.a" *.o; echo "ok programs ($(ls *.o | wc -l) objects)"
