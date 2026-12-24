#!/bin/bash
# Assembles the application in dist/. Usage: 60-package.sh [quick]   (quick: keep the existing file system image)
# GZ sets the gzip level of the program.
source "$(dirname "$0")/env.sh"; D="$PORT_ROOT/dist"; mkdir -p "$D"; B="$BUILD/kdenlive/bin"; V="$BUILD/vfs"
if [ "$1" != quick ]; then
rm -rf "$BUILD/stage" "$V"; (cd "$BUILD/kdenlive" && DESTDIR="$BUILD/stage" cmake --install . >/dev/null 2>&1); S="$BUILD/stage$PREFIX/share"
mkdir -p "$V"/usr/{bin,lib/mlt-7,lib/frei0r-1,share} "$V/etc/xdg"
for m in core avformat frei0r kdenlive normalize oldfilm plus plusgpl qt6 resample rubberband sdl2 vidstab vorbis xine xml; do : > "$V/usr/lib/mlt-7/libmlt$m.so"; done
while read -r p; do : > "$V/usr/lib/frei0r-1/$p.so"; done < "$BUILD/frei0r/plugins.txt"
for b in melt-7 ffmpeg kdenlive_render; do echo builtin > "$V/usr/bin/$b"; chmod 755 "$V/usr/bin/$b"; done
cp -r "$S"/{kdenlive,config.kcfg,knotifications6,knsrcfiles,mime} "$V/usr/share/" 2>/dev/null
mkdir -p "$V/usr/share/fonts" "$V/etc/fonts"; cp "$PORT_ROOT"/compat/fonts/* "$V/usr/share/fonts/"; cp "$PORT_ROOT/compat/fonts.conf" "$V/etc/fonts/"; cp -r "$PREFIX"/share/{color-schemes,kstyle} "$V/usr/share/"
cp -r "$PREFIX/share/mlt-7" "$V/usr/share/"; for d in kf6 kxmlgui5 knsrcfiles kpackage; do [ -d "$PREFIX/share/$d" ] && cp -rn "$PREFIX/share/$d" "$V/usr/share/"; done
fi
python3 - "$V" "$D/kdenlive.data.gz" <<'PY'
import gzip,json,os,struct,sys
root,out=sys.argv[1:]; dirs=[]; files=[]; blob=[]; off=0
for d,ds,fs in os.walk(root):
    ds.sort(); v='/'+os.path.relpath(d,root) if d!=root else '/'
    if v!='/': dirs.append(v)
    for f in sorted(fs):
        p=os.path.join(d,f); b=open(p,'rb').read(); files.append([os.path.join(v,f),off,len(b),0o755 if os.access(p,os.X_OK) else 0]); blob.append(b); off+=len(b)
i=json.dumps({'dirs':dirs,'files':files}).encode()
with gzip.open(out,'wb',6) as g: g.write(struct.pack('<I',len(i))+i+b''.join(blob))
print(f'{len(files)} files, {off/1e6:.0f} MB -> {os.path.getsize(out)/1e6:.0f} MB')
PY
gzip -${GZ:-6} -c "$B/kdenlive.wasm" > "$D/kdenlive.wasm.gz"; cp "$B/kdenlive.js" "$B/qtloader.js" "$PORT_ROOT"/web/* "$D/"; cp "$SRC/kdenlive-26.12.0/data/icons/sc-apps-kdenlive.svg" "$D/kdenlive.svg"; ls -la "$D" | awk '{print $5,$9}'
