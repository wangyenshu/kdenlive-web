# Kdenlive for WebAssembly

Kdenlive 26.12.0 compiled to WebAssembly. The application runs entirely in the browser and has no server component. Media files are processed locally and are not uploaded.

This is an unofficial port. It is not affiliated with or supported by the KDE project; please do not report issues with this build to KDE.

## Requirements

- Chrome or Edge 137 or later on a desktop computer. The application depends on JavaScript Promise Integration and WebAssembly threads. Firefox and Safari have not been tested.
- Python 3 for the included web server, or any other web server.

## Running locally

    python3 serve.py

On Windows, use `python serve.py`. Then open http://localhost:8000. An optional argument selects another port. Opening `index.html` from the file system is not supported.

## Hosting

Serve the contents of this directory over HTTPS. The initial download is about 55 MB.

| Requirement | Details |
|---|---|
| Cross-origin isolation | Send `Cross-Origin-Opener-Policy: same-origin` and `Cross-Origin-Embedder-Policy: require-corp` with every response. If the server cannot send these headers, `coi.js` adds them through a service worker, and the page reloads once on the first visit. |
| Compressed files | Serve `kdenlive.wasm.gz` and `kdenlive.data.gz` without a `Content-Encoding` header. The page decompresses them itself. |
| Source code | The program is licensed under the GPL. See [Licence](#licence). |

## Files and storage

| Data | Location | Kept between visits |
|---|---|---|
| Imported media | `~/Media` | Yes |
| Projects and rendered files | `~/Videos`, `~/Documents` | Yes |
| Settings | `~/.config`, `~/.local` | Yes |
| Proxy clips, previews and thumbnails | `~/.cache` | No |

These directories are part of a virtual file system in the browser's storage for the site. Clearing the site data deletes them.

- **Importing media.** Use *Add Clip or Folder* or drop files on the window. Files larger than 256 MB, and all files beyond a total of 1 GB, are read on demand instead of being loaded into memory.
- **Exporting projects.** *File > Save Project To Computer* downloads the project file. It refers to the media files but does not contain them.
- **Opening projects.** *File > Open Project From Computer* imports a project file. The media files it refers to must be imported separately.
- **Rendering.** Rendered files are downloaded automatically. A copy remains in `~/Videos` until it is deleted in a file dialog.
- **Concurrent use.** Only one browser tab can run the application at a time.

## Performance

Decoding, compositing and encoding run on the CPU. Rendering a short 1280x720 H.264 clip reached about 13 frames per second on a computer with two CPU cores. For large footage, reduce the preview resolution or use proxy clips.

## Limitations

- The application can use at most 4 GB of memory, the limit of 32-bit WebAssembly.
- The user interface is available in English only.
- 155 of the 519 effects known to Kdenlive are unavailable, mainly because the following components are not included: LADSPA, SoX, Movit, OpenCV, and the Cairo-based frei0r plugins.
- The following features are not available:
  - hardware-accelerated encoding
  - Glaxnimate and Lottie animations
  - speech recognition and object masks, which require Python
  - screen and camera capture
  - downloads from the KDE Store

## Test status

This release was tested with Chrome on Linux, using software rendering. The tests cover importing, editing, playback, effects, titles, subtitles, transcoding, timeline preview, MP4 rendering, and saving and reopening projects.

The following has not been tested: audible sound output, hardware graphics acceleration, proxy clips, clip stabilisation, audio recording, render formats other than MP4, and opening project files from the computer.

## Licence

The combined program is distributed under the GNU General Public License, version 3; see `COPYING.txt`. It includes Kdenlive, MLT, FFmpeg (GPL configuration), x264, frei0r, Rubber Band, vid.stab, Qt, KDE Frameworks and other libraries under licences compatible with the GPLv3.

Anyone who distributes or hosts this program must also provide the corresponding source code. The source package `kdenlive-web-source` contains the build scripts, all modifications and references to the exact upstream versions.

The bundled fonts are Noto (SIL Open Font License 1.1) and Hack (MIT and Bitstream Vera licences).
