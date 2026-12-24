# Kdenlive for WebAssembly: source package

This package contains the modifications and build scripts for Kdenlive 26.12.0 as a WebAssembly application. The upstream sources are not included; the build downloads them at pinned commits.

## Contents

| Path | Description |
|---|---|
| `scripts/` | Build scripts |
| `patches/` | Modifications to 20 upstream projects |
| `compat/` | Replacements for platform features that are unavailable in a browser |
| `web/` | Host page, service worker, local web server and user documentation |
| `test/` | Browser tests and test media |
| `docs/` | Developer documentation |

## Documentation

- [docs/BUILDING.md](docs/BUILDING.md): requirements, build steps and options
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md): design of the port and overview of the patches
- [docs/TESTING.md](docs/TESTING.md): browser tests and the function signature check
- [CHANGELOG.md](CHANGELOG.md): changes between revisions
- [web/README.md](web/README.md): user documentation, distributed with the application

## Quick start

    sudo apt install build-essential ninja-build git python3-pip pkg-config autoconf automake libtool \
        nasm gperf gettext bison flex libgl-dev libegl-dev libxml2-utils ccache
    pip install "cmake==3.31.*" lxml meson aqtinstall
    scripts/build-all.sh
    python3 dist/serve.py

See [docs/BUILDING.md](docs/BUILDING.md) before starting; the build needs about 20 GB of disk space.

## Main components

| Component | Version |
|---|---|
| Kdenlive | 26.12.0 |
| Qt | 6.12.1 |
| KDE Frameworks | 6.33.0 |
| MLT | 7.42.0 |
| FFmpeg | 8.1.4 |
| KDDockWidgets | 2.5.1 |
| Emscripten | 5.0.5 |

`scripts/00-fetch.sh` lists all components with their commits.

## Licence

New files are licensed under GPL-3.0-only unless a file states otherwise. Each patch is licensed under the terms of the project it modifies. The combined program is distributed under the GPLv3; see `COPYING.txt`.
