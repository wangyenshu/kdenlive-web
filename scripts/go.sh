#!/bin/bash
# Development helper: rebuilds, packages and runs one test scenario.
cd "$(dirname "$0")/.."; ERR=20 ./scripts/50-kdenlive.sh && GZ=1 ./scripts/60-package.sh quick >/dev/null && cd test && WAITFOR=loaded timeout ${T:-280} node run.mjs ${1:-start.mjs}; grep -v "old IID\|ReadPixels\|^$\|Checking path\|Found m\|Found M" console.log | cut -c1-${W:-240} | tail -n +${FROM:-1} | head -${N:-40}
