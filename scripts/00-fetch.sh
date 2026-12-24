#!/bin/bash
# Fetches the upstream sources at pinned commits, applies the patches and installs Emscripten and the host Qt.
# Usage: 00-fetch.sh [sources]   (sources: skip Emscripten and Qt)
source "$(dirname "$0")/env.sh"; set -e; cd "$PORT_ROOT"
get(){ [ -d "$1/.git" ] && return; mkdir -p "$1"; git -C "$1" init -q; git -C "$1" remote add origin "$2"; git -C "$1" fetch -q --depth 1 origin "$3"; git -C "$1" checkout -q FETCH_HEAD; git -C "$1" submodule update -q --init --depth 1; local p="patches/$(basename "$1").patch"; [ ! -f "$p" ] || git -C "$1" apply "$PORT_ROOT/$p"; echo "ok $1"; }
get src/breeze https://invent.kde.org/plasma/breeze.git 82a80257d6b756844bcd103827ba253652d172c5
get src/frei0r https://github.com/dyne/frei0r.git ae2957025c235481fe251ed7e4c1414d180bbfa0
get src/kdenlive-26.12.0 https://invent.kde.org/multimedia/kdenlive.git 21698b5ea67adb8276dc8223ed6d448bcde3750e
get src/mlt https://github.com/mltframework/mlt.git 11e84ecf42e1a7bc885953afa58ba35d228a76ad
get src/qtbase https://github.com/qt/qtbase.git 5af1a37e31a869cd6eb8a73d82e2c71a450e6634
get src/qtdeclarative https://github.com/qt/qtdeclarative.git 935c3c01bc74fee3b8725ae502cd67bb99e3b7e2
get src/qtimageformats https://github.com/qt/qtimageformats.git 032f617fbb10c3116e1cf23b630974f9f729efd1
get src/qtmultimedia https://github.com/qt/qtmultimedia.git 1469cb18a238c2f3c442cc1a66e75a1dbf55e717
get src/qtnetworkauth https://github.com/qt/qtnetworkauth.git d915ebf035e735dab51752ca77f099a556185413
get src/qtshadertools https://github.com/qt/qtshadertools.git e727b6e7e5f0f3b33f6472d8fb66dff637ac2cb1
get src/qtsvg https://github.com/qt/qtsvg.git ce2d9787bf7c6e4d9ab79b33b99ebbcfec7aef00
get src/kf/attica https://invent.kde.org/frameworks/attica.git 12c93830737d3ff0e79723f78ce1f044c84cf017
get src/kf/breeze-icons https://invent.kde.org/frameworks/breeze-icons.git cbb75eec9c120d9c9e97128c6ec29c2a26e3d184
get src/kf/extra-cmake-modules https://invent.kde.org/frameworks/extra-cmake-modules.git 5e732414679bf7c0ce0fc2b6be62b8791d5895db
get src/kf/karchive https://invent.kde.org/frameworks/karchive.git 8250e3267d3379386f62e94467bb87b3d4f4d0a5
get src/kf/kauth https://invent.kde.org/frameworks/kauth.git a8f1a694f492f36e60b2fc79e8b259d377445bbf
get src/kf/kbookmarks https://invent.kde.org/frameworks/kbookmarks.git 70c538f3d8d0e3e6829d983a497faad003239e6d
get src/kf/kcodecs https://invent.kde.org/frameworks/kcodecs.git 17b77651e26360f68a530669d850be9d8977a2b2
get src/kf/kcolorscheme https://invent.kde.org/frameworks/kcolorscheme.git 794a7db40a9e5de3d7cbaca7859ed258aa1fca7d
get src/kf/kcompletion https://invent.kde.org/frameworks/kcompletion.git 6656b55960971c05e2b045589a6c607fd08d2a86
get src/kf/kconfig https://invent.kde.org/frameworks/kconfig.git 085a778bd4d29d1d9b059bef3c99b865e48475b3
get src/kf/kconfigwidgets https://invent.kde.org/frameworks/kconfigwidgets.git e2d2f6be967b9ca5979f153e311f8666a06cef9c
get src/kf/kcoreaddons https://invent.kde.org/frameworks/kcoreaddons.git c3e18bda3bbb7a67f06963183019bf182f9039e1
get src/kf/kfilemetadata https://invent.kde.org/frameworks/kfilemetadata.git 68db4da6864009ad269e7046931fde9c1df7d957
get src/kf/kguiaddons https://invent.kde.org/frameworks/kguiaddons.git b9621a6c2901647be483142b7e09a3bb501e7441
get src/kf/ki18n https://invent.kde.org/frameworks/ki18n.git 5b6e9f727adc4e70ee6110e52d3b7785c7427cee
get src/kf/kiconthemes https://invent.kde.org/frameworks/kiconthemes.git 7e5d41348b4e0489730124440893898b4afa8d45
get src/kf/kio https://invent.kde.org/frameworks/kio.git 304b4fb216224dd645704b80b861c6813fcd1d84
get src/kf/kirigami https://invent.kde.org/frameworks/kirigami.git b395f7a6761a6eaf86d71365c6ea8ba19c97cd2e
get src/kf/kitemviews https://invent.kde.org/frameworks/kitemviews.git b5ca256abb60aaead75e70bb4e653d46ce376b23
get src/kf/kjobwidgets https://invent.kde.org/frameworks/kjobwidgets.git 29270c2de57d9066b007a5b3cc6cf286be1f9036
get src/kf/knewstuff https://invent.kde.org/frameworks/knewstuff.git 67d1325eb9924b06b643920d049bc1028aff000f
get src/kf/knotifications https://invent.kde.org/frameworks/knotifications.git f1ad1be410b6088136472b967c5456663a440410
get src/kf/knotifyconfig https://invent.kde.org/frameworks/knotifyconfig.git 4e08e39488986a092cbbe16947500ba9e5d073c2
get src/kf/kpackage https://invent.kde.org/frameworks/kpackage.git 78dabc5ce7dd20940454b1dd3ac2bc2e95851d1c
get src/kf/kservice https://invent.kde.org/frameworks/kservice.git b6380e8512a86daa182fea58f3240f703a48f211
get src/kf/ktextwidgets https://invent.kde.org/frameworks/ktextwidgets.git 683443bb8c7c1fb0058974dbc7d432d46c2ac0df
get src/kf/kwidgetsaddons https://invent.kde.org/frameworks/kwidgetsaddons.git a75627e7372e343f13d9744a6fb05428f79fec1b
get src/kf/kwindowsystem https://invent.kde.org/frameworks/kwindowsystem.git 09bbe2936791b436ddd4615640da47ac8a87f71e
get src/kf/kxmlgui https://invent.kde.org/frameworks/kxmlgui.git 0408999b2924cde9956c317418ce8ec632a0d375
get src/kf/purpose https://invent.kde.org/frameworks/purpose.git 67b28c2e2707d8fc0ba0fcae4c0f9f94dc8b560e
get src/kf/qqc2-desktop-style https://invent.kde.org/frameworks/qqc2-desktop-style.git 36af17d7332adf081b8fa7667f3ce1e9249cbc1a
get src/kf/solid https://invent.kde.org/frameworks/solid.git a43678427b134ccb6b6a012a9f9278abdea60125
get src/kf/sonnet https://invent.kde.org/frameworks/sonnet.git d7fa8d4c9fddc6dbab3a749ac37b6f25c9e2ed02
get src/kf/syndication https://invent.kde.org/frameworks/syndication.git 7a6000611b14b7c90b540153ee7f43527077f9e6
get src/media/dav1d https://github.com/videolan/dav1d.git 42b2b24fb8819f1ed3643aa9cf2a62f03868e3aa
get src/media/ffmpeg https://github.com/FFmpeg/FFmpeg.git b591b1fc0f69af869a2462963b96ef8aeeb456b6
get src/media/fontconfig https://gitlab.freedesktop.org/fontconfig/fontconfig.git c1bdf4f542f56d3b5035ec2806ed7a685f831c1b
get src/media/fribidi https://github.com/fribidi/fribidi.git 68162babff4f39c4e2dc164a5e825af93bda9983
get src/media/imath https://github.com/AcademySoftwareFoundation/Imath.git c0396a055a01bc537d32f435aee11a9b7ed6f0b5
get src/media/kddw https://github.com/KDAB/KDDockWidgets.git 674f28453219dddedafd4b8f33cf094e8e546be3
get src/media/lame https://github.com/rbrito/lame.git af984672a95bb0eedc9f3193604e269c97cca162
get src/media/libass https://github.com/libass/libass.git bbb3c7f1570a4a021e52683f3fbdf74fe492ae84
get src/media/libsamplerate https://github.com/libsndfile/libsamplerate.git c96f5e3de9c4488f4e6c97f59f5245f22fda22f7
get src/media/libvpx https://github.com/webmproject/libvpx.git d168454ecd099805c675d4a98c66f4891373302a
get src/media/libwebp https://github.com/webmproject/libwebp.git a4d7a715337ded4451fec90ff8ce79728e04126c
get src/media/libxml2 https://github.com/GNOME/libxml2.git eb0a2f2b91566384f378d870ffcd69c0a24162cc
get src/media/ogg https://github.com/xiph/ogg.git be05b13e98b048f0b5a0f5fa8ce514d56db5f822
get src/media/opus https://github.com/xiph/opus.git ddbe48383984d56acd9e1ab6a090c54ca6b735a6
get src/media/otio https://github.com/AcademySoftwareFoundation/OpenTimelineIO.git 44236713c1db295a6ffc66189ae98dbdfd0cb9c4
get src/media/rubberband https://github.com/breakfastquay/rubberband.git da48b9ac0961c3ce31b85ee3f51473e1300a86fa
get src/media/vidstab https://github.com/georgmartius/vid.stab.git e2445c4081658318223762a696eb1c645c2d7168
get src/media/vorbis https://github.com/xiph/vorbis.git 0657aee69dec8508a0011f47f3b69d7538e9d262
get src/media/x264 https://github.com/mirror/x264.git 31e19f92f00c7003fa115047ce50978bc98c3a0d
get src/media/zlib https://github.com/madler/zlib.git 51b7f2abdade71cd9bb0e7a373ef2610ec6f9daf
[ -d src/media/fftw-3.3.10 ] || curl -sSL https://www.fftw.org/fftw-3.3.10.tar.gz | tar xz -C src/media
[ -d emsdk ] || { git clone -q https://github.com/emscripten-core/emsdk.git; ./emsdk/emsdk install $EMSDK_VERSION; ./emsdk/emsdk activate $EMSDK_VERSION; }
[ -d "$QT_HOST" ] || (mkdir -p qt; cd qt; python3 -m aqt install-qt linux desktop $QT_VERSION linux_gcc_64 -m qtshadertools qtmultimedia qtnetworkauth)
