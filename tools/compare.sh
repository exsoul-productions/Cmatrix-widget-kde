#!/usr/bin/env bash
# Compare two frames grabbed by tools/bench.sh.
#
# Reports the number of differing pixels, the largest per-channel difference
# and the mean absolute error, so a refactor can be checked for visual parity
# instead of "looks the same to me". It also refuses to declare parity when
# either frame is blank, so two empty images cannot pass as a match.
#
# Usage: tools/compare.sh REFERENCE.png CANDIDATE.png
set -euo pipefail

if [ $# -ne 2 ]; then
    sed -n '2,11p' "$0" >&2
    exit 2
fi

A="$1"
B="$2"

for f in "$A" "$B"; do
    if [ ! -f "$f" ]; then
        echo "compare: missing file: $f" >&2
        exit 1
    fi
done

sizeA="$(identify -format '%wx%h' "$A")"
sizeB="$(identify -format '%wx%h' "$B")"
echo "size        : $sizeA vs $sizeB"
if [ "$sizeA" != "$sizeB" ]; then
    echo "compare: sizes differ, images were not produced at the same geometry" >&2
    exit 1
fi

# Count pixels with any non-zero alpha so a blank frame is never treated as a
# successful match.
drawnA="$(magick "$A" -alpha extract -threshold 0 -format '%[fx:mean*w*h]' info:)"
drawnB="$(magick "$B" -alpha extract -threshold 0 -format '%[fx:mean*w*h]' info:)"
echo "drawn px    : ${drawnA%.*} vs ${drawnB%.*}"

if [ "${drawnA%.*}" -lt 50 ] || [ "${drawnB%.*}" -lt 50 ]; then
    echo "compare: at least one frame is essentially blank, refusing to report parity" >&2
    exit 3
fi

ae="$(compare -metric AE "$A" "$B" null: 2>&1 || true)"
max="$(magick "$A" "$B" -compose difference -composite -format '%[fx:maxima]' info:)"
mae="$(magick "$A" "$B" -compose difference -composite -format '%[fx:mean]' info:)"
total="$(identify -format '%[fx:w*h]' "$A")"

echo "pixels      : $total"
echo "differing   : $ae"
echo "max channel : $max (0..1)"
echo "mean abs    : $mae (0..1)"
