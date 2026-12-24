# Building

## Requirements

- Debian or Ubuntu on x86-64
- 20 GB of free disk space
- 16 GB of memory, or 8 GB with at least 8 GB of swap space. The final link has the highest memory use.
- The packages listed in the [README](../README.md#quick-start). CMake must be version 3.30 or later.

The build takes several hours on a computer with two CPU cores.

## Running the build

    scripts/build-all.sh

The script runs the steps below in order. The application is written to `dist/`, and log files to `logs/`. If a step fails, correct the cause and run the script again; completed components are not rebuilt.

| Step | Purpose |
|---|---|
| `00-fetch.sh` | Download the sources, apply the patches, install Emscripten and Qt for the build host |
| `10-qt.sh` | Qt for WebAssembly |
| `05-host-tools.sh` | Code generators of KDE Frameworks for the build host. Uses files installed by `10-qt.sh`. |
| `12-process.sh` | Replacements for `QProcess` and local sockets |
| `20-media.sh` | Codecs, FFmpeg and support libraries |
| `30-frei0r.sh` | frei0r plugins |
| `32-mlt.sh` | MLT and its modules |
| `34-programs.sh` | `melt`, `ffmpeg`, the module registry and the audio output |
| `40-frameworks.sh` | KDE Frameworks and the Breeze style |
| `45-kddockwidgets.sh` | KDDockWidgets |
| `50-kdenlive.sh` | Kdenlive and the final link |
| `60-package.sh` | Compression and assembly of `dist/` |

## Directories

| Directory | Contents |
|---|---|
| `src/` | Upstream sources with patches applied |
| `build/` | Build directories; `.done-*` files mark completed components |
| `wasm/` | Installed WebAssembly libraries |
| `host/`, `qt/`, `emsdk/` | Tools for the build host |
| `dist/` | Packaged application |

## Options

Options are passed as environment variables.

| Variable | Used by | Meaning |
|---|---|---|
| `JOBS` | all | Number of parallel compiler processes. Default: number of CPU cores |
| `PORT_ROOT` | all | Root directory of the build. Default: parent of `scripts/` |
| `ONLY` | `20-media.sh` | Space-separated list of libraries to build |
| `QT_MODULES` | `10-qt.sh` | Qt modules to build in addition to Qt Base |
| `LINK_EXTRA` | `50-kdenlive.sh` | Semicolon-separated link options. Default: `-O1;--profiling-funcs` for development. `build-all.sh` uses `-O2`. |
| `GZ` | `60-package.sh` | Compression level of the program, 1 to 9 |

`00-fetch.sh sources` downloads and patches the sources without installing Emscripten and Qt. `40-frameworks.sh` accepts the names of individual frameworks as arguments. `60-package.sh quick` reuses the existing file system image.

## Rebuilding a component

Delete the marker file of the component, for example `build/.done-x264` or `build/.done-kf-kio`, run its script, and then run `50-kdenlive.sh` and `60-package.sh`. Qt, MLT and Kdenlive have no marker files; run `ninja` in the build directory or the corresponding script.

`LINK_EXTRA` is stored when the build directory of Kdenlive is configured. To change it, delete `build/kdenlive/build.ninja` and `build/kdenlive/CMakeCache.txt` first.

After changing a library, run the signature check described in [TESTING.md](TESTING.md#function-signature-check).

## Verification status

All steps have been run individually, and the patched sources of the main components have been verified against a fresh download. The complete sequence has not been run on a clean system, so the list of required packages may be incomplete.
