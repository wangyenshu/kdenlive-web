#!/bin/bash
# Runs all build steps in order. Completed parts are kept, so an interrupted build can be resumed.
set -e; D="$(cd "$(dirname "$0")" && pwd)"
for s in 00-fetch 10-qt 05-host-tools 12-process 20-media 30-frei0r 32-mlt 34-programs 40-frameworks 45-kddockwidgets; do echo "== $s"; "$D/$s.sh"; done
echo "== 50-kdenlive"; LINK_EXTRA="-O2" "$D/50-kdenlive.sh"
echo "== 60-package"; GZ=9 "$D/60-package.sh"
