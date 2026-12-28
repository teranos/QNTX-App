#!/usr/bin/env bash
# "we just need to get it correct in test runs until the pixels line up"
#
# 「[Opus 5.6] The usage widget drawn and measured against drawings/, which were locked in: at least 97% of each,」
# 「[Opus 5.6] as an approval is. draw.sh draws it on this Mac, in seconds. draw.sh <simulated iPhone's id> draws it in that iPhone as well, once」
# 「[Opus 5.6] it is booted. What was drawn is left in seen/, and what is off in its off/.」
set -euo pipefail
cd "$(dirname "$0")"
widget=../../usage-widget/UsageDrawn.swift
phone=${1:-}
mkdir -p .cache agreed seen/mac seen/iphone
running=()
[ .cache/measure -nt measure.swift ] || { swiftc -O measure.swift -o .cache/measure & running+=($!); }
[ .cache/shot -nt shot.swift ] || { swiftc -O shot.swift -o .cache/shot & running+=($!); }
swiftc -Onone -parse-as-library -target "$(uname -m)-apple-macosx14.0" $widget Draw.swift -o .cache/draw & running+=($!)
if [ -n "$phone" ]; then
  xcrun --sdk iphonesimulator swiftc -Onone -parse-as-library -target "$(uname -m)-apple-ios17.0-simulator" \
    $widget Draw.swift -o .cache/draw-iphone & running+=($!)
fi
for one in "${running[@]}"; do wait "$one"; done
running=()
.cache/shot drawings/Main.dc.html agreed/medium.png 364 170 & running+=($!)
.cache/shot drawings/Open.dc.html agreed/medium-azure.png 364 170 & running+=($!)
.cache/shot drawings/OpenSentry.dc.html agreed/medium-sentry.png 364 170 & running+=($!)
.cache/shot drawings/Large.dc.html agreed/large.png 364 382 & running+=($!)
for one in "${running[@]}"; do wait "$one"; done
short=0
echo "on this Mac"
.cache/draw seen/mac
.cache/measure agreed seen/mac 97 || short=1
if [ -n "$phone" ]; then
  echo "on the iPhone"
  xcrun simctl spawn "$phone" "$PWD/.cache/draw-iphone" "$PWD/seen/iphone"
  .cache/measure agreed seen/iphone 97 || short=1
fi
exit $short
