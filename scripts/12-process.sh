#!/bin/bash
# Installs the QProcess and local socket replacements. Must run before anything that includes <QProcess> is built.
set -e; source "$(dirname "$0")/env.sh"; mkdir -p "$BUILD/process"; cd "$BUILD/process"
python3 - "$PREFIX/include/QtCore/qprocess.h" <<'PY'
import re,sys
p=sys.argv[1]; s=open(p).read()
if 'wasm_qprocess' not in s:
    # Replace Qt's stub class with the thread-based implementation
    s=re.sub(r'\nclass QProcess\n\{\npublic:\n    Q_CORE_EXPORT static.*?\n\};\n','\n',s,flags=re.S)
    k=s.rindex('#endif // QPROCESS_H')
    s=s[:k]+'#if !QT_CONFIG(process)\n#include <QtCore/wasm_qprocess.h>\n#endif\n\n'+s[k:]
    open(p,'w').write(s)
PY
cp "$PORT_ROOT"/compat/process/*.h "$PREFIX/include/QtCore/"
cmake -DCMAKE_TOOLCHAIN_FILE="$PREFIX/lib/cmake/Qt6/qt.toolchain.cmake" -GNinja "$PORT_ROOT/compat/process" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$PREFIX" >/dev/null
ninja; ninja install >/dev/null
# EGL is implemented in JavaScript by Emscripten. CMake still needs an archive to find.
[ -f "$PREFIX/lib/libEGL.a" ] || { echo 'typedef int wasm_egl_placeholder;' > "$BUILD/egl.c"; emcc $WASM_ABI_FLAGS -c "$BUILD/egl.c" -o "$BUILD/egl.o"; emar rcs "$PREFIX/lib/libEGL.a" "$BUILD/egl.o"; }
