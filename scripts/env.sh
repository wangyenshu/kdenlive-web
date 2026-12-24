# Common environment of all build steps.
export PORT_ROOT="${PORT_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
export SRC="$PORT_ROOT/src" BUILD="$PORT_ROOT/build" LOGS="$PORT_ROOT/logs"
export QT_VERSION=6.12.1 EMSDK_VERSION=5.0.5
export QT_HOST="$PORT_ROOT/qt/$QT_VERSION/gcc_64"
export HOST_PREFIX="$PORT_ROOT/host"         # host tools
export PREFIX="$PORT_ROOT/wasm"              # WebAssembly libraries
export EMSDK_QUIET=1
source "$PORT_ROOT/emsdk/emsdk_env.sh" >/dev/null 2>&1
export JOBS="${JOBS:-$(nproc)}"
# All objects of the final link must be compiled with the same ABI flags: threads, native exceptions, SIMD
export WASM_ABI_FLAGS="-pthread -fwasm-exceptions -sSUPPORT_LONGJMP=wasm -msimd128"
export PKG_CONFIG_LIBDIR="$PREFIX/lib/pkgconfig:$PREFIX/share/pkgconfig"
unset PKG_CONFIG_PATH
export EM_PKG_CONFIG_PATH="$PKG_CONFIG_LIBDIR"
mkdir -p "$BUILD" "$LOGS" "$PREFIX" "$HOST_PREFIX"
# KDE Frameworks require CMake 3.30 or later; use the pip package if installed
CMAKE_DIR="$(python3 -c 'import cmake; print(cmake.CMAKE_BIN_DIR)' 2>/dev/null)"; [ -z "$CMAKE_DIR" ] || export PATH="$CMAKE_DIR:$PATH"
