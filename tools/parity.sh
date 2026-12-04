#!/usr/bin/env bash
# Compare the simulation state of the new renderer with the reference
# implementation (tools/reference/CMatrixReference.qml) after a fixed number of
# seeded ticks.
#
# Both sides are driven by the same deterministic RNG, so any difference in the
# glyph set, character, life or flash flag is a real behaviour change. The only
# expected difference is the one documented in the reference: the old model can
# hold two glyphs in one cell (a new drop overruns a fading one) while the new
# renderer keeps one glyph per cell. Those show up as "only in reference" rows.
#
# Usage: tools/parity.sh [--config NAME] [--frames N] [--size WxH] [--seed N]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG="user"
FRAMES=200
SIZE="1360x704"
SEED=7
WORK="${CMATRIX_BENCH_DIR:-${TMPDIR:-/tmp}/cmatrix-bench}"

while [ $# -gt 0 ]; do
    case "$1" in
        --config) CONFIG="$2"; shift 2 ;;
        --frames) FRAMES="$2"; shift 2 ;;
        --size) SIZE="$2"; shift 2 ;;
        --seed) SEED="$2"; shift 2 ;;
        -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
        *) echo "parity: unknown argument: $1" >&2; exit 2 ;;
    esac
done

mkdir -p "$WORK"
tmp="$WORK/parity.$$"
mkdir -p "$tmp"

run() {
    local target="$1" out="$2"
    "$ROOT/tools/bench.sh" --target "$target" --config "$CONFIG" --frames "$FRAMES" \
        --size "$SIZE" --seed "$SEED" --dump --hidden > "$out" 2>&1 || {
        echo "parity: bench failed for $target" >&2
        tail -5 "$out" >&2
        exit 1
    }
    grep -o 'STATE|[^ ]*' "$out" | sed 's/^STATE|//' | tr '|' '\n' | sort > "$out.state"
}

run new "$tmp/new.log"
run reference "$tmp/ref.log"

echo "config      : $CONFIG   size: $SIZE   frames: $FRAMES   seed: $SEED"
echo "glyphs new  : $(wc -l < "$tmp/new.log.state")"
echo "glyphs ref  : $(wc -l < "$tmp/ref.log.state")"
echo "only in ref : $(comm -23 "$tmp/ref.log.state" "$tmp/new.log.state" | wc -l)  (fading glyphs stacked in an overrun cell)"
echo "only in new : $(comm -13 "$tmp/ref.log.state" "$tmp/new.log.state" | wc -l)  (must be 0)"

diverged="$(comm -13 "$tmp/ref.log.state" "$tmp/new.log.state" | wc -l)"
if [ "$diverged" -ne 0 ]; then
    echo "--- diverging glyphs (first 10) ---"
    comm -13 "$tmp/ref.log.state" "$tmp/new.log.state" | head -10
    rm -rf "$tmp"
    exit 1
fi

rm -rf "$tmp"
echo "result      : simulation matches"
