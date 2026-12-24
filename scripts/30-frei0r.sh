#!/bin/bash
# Builds the frei0r plugins as one static archive.
set -e; source "$(dirname "$0")/env.sh"; mkdir -p "$BUILD/frei0r"; cd "$BUILD/frei0r"
emcmake cmake -GNinja "$SRC/frei0r" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$PREFIX" -DBUILD_TESTING=OFF -DWITHOUT_OPENCV=ON -DWITHOUT_CAIRO=ON -DWITHOUT_GAVL=ON -DWITHOUT_OPENGL=ON -DWITHOUT_FACERECOGNITION=ON -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
  -DCMAKE_C_FLAGS="$WASM_ABI_FLAGS" -DCMAKE_CXX_FLAGS="$WASM_ABI_FLAGS -Wno-everything" >/dev/null
ninja -j$JOBS > "$LOGS/frei0r.log" 2>&1 || { grep -E "error" "$LOGS/frei0r.log" | head; exit 1; }
rm -rf merged && mkdir merged; : > plugins.txt
for a in $(find src -name '*.a'); do n=$(basename "$a" .a); echo "$n" >> plugins.txt; mkdir -p merged/$n; (cd merged/$n; emar x "$OLDPWD/$a"; for o in *.o; do mv "$o" "../${n}__$o"; done); rmdir merged/$n; done
rm -f "$PREFIX/lib/libfrei0r_static.a"; emar rcs "$PREFIX/lib/libfrei0r_static.a" merged/*.o
cp "$SRC/frei0r/include/frei0r.h" "$SRC/frei0r/include/frei0r.hpp" "$PREFIX/include/" 2>/dev/null || cp $(find "$SRC/frei0r/include" -name 'frei0r*.h*') "$PREFIX/include/"
sort -o plugins.txt plugins.txt; echo "$(wc -l < plugins.txt) plugins"
# List symbols defined by more than one plugin
"$EMSDK/upstream/bin/llvm-nm" -A --defined-only --extern-only merged/*.o 2>/dev/null | awk '$(NF-1) ~ /[TDB]/ {split($1,f,"__"); sub(/.*\//,"",f[1]); print $NF, f[1]}' | sort -u | awk '{c[$1]++; p[$1]=p[$1]" "$2} END {for (s in c) if (c[s]>1) print s":"p[s]}' | sort > dup.txt; echo "duplicate symbols: $(wc -l < dup.txt)"; head -40 dup.txt | cut -c1-160
