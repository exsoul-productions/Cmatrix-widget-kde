#!/usr/bin/env bash
# Benchmark harness for the CMatrix renderer.
#
# Runs CMatrixItem.qml (or tools/reference/CMatrixReference.qml) inside a plain
# Qt Quick window on a deterministic tick schedule, so the new renderer can be
# compared with the original algorithm and measured without touching the live
# plasmashell session.
#
# Everything runs offscreen: it never opens a window on the desktop.
#
# Usage: tools/bench.sh [options]
#   --target new|reference   renderer under test (default: new)
#   --config user|default|rainbow|oldstyle|dense
#   --frames N               ticks to run (default 600)
#   --size WxH               widget size (default 1360x704, the live config)
#   --seed N                 deterministic RNG seed (default 7)
#   --out FILE.png           save the final frame
#   --interval MS            driver interval (default 1 = as fast as possible;
#                            Qt Quick timers with interval 0 never fire)
#   --backend software|opengl|vulkan
#   --debug-stats 1|0        per-second tick timing from the renderer
#   --renderer pool|canvas   force a renderer (default: whatever the file ships)
#   --canvas-strategy s      immediate|threaded for the canvas renderer
#   --dump                   print the final simulation state (parity checks)
#   --hidden                 keep the window hidden (skips rendering, faster)
#
# Examples:
#   tools/bench.sh --target new --config user --frames 400 --out /tmp/new.png
#   tools/bench.sh --target reference --config user --frames 400 --out /tmp/ref.png
#   tools/compare.sh /tmp/ref.png /tmp/new.png
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
QML_BIN="${QML_BIN:-/usr/bin/qml6}"
WORK="${CMATRIX_BENCH_DIR:-${TMPDIR:-/tmp}/cmatrix-bench}"
TARGET="$ROOT/org.kde.cmatrix/contents/ui/CMatrixItem.qml"
FRAMES=600
WIDTH=1360
HEIGHT=704
SEED=7
CONFIG="user"
BACKEND="software"
INTERVAL=1
OUT=""
DUMP=0
VISIBLE=true
DEBUG_STATS=1
# Renderer selection: "auto" leaves the file's own default in place.
CANVAS=true
CANVAS_SET=0
CANVAS_STRATEGY="Canvas.Immediate"
STRIDE=1

while [ $# -gt 0 ]; do
    case "$1" in
        --target)
            case "$2" in
                new) TARGET="$ROOT/org.kde.cmatrix/contents/ui/CMatrixItem.qml" ;;
                reference) TARGET="$ROOT/tools/reference/CMatrixReference.qml" ;;
                *) TARGET="$2" ;;
            esac
            shift 2 ;;
        --config) CONFIG="$2"; shift 2 ;;
        --frames) FRAMES="$2"; shift 2 ;;
        --size) WIDTH="${2%x*}"; HEIGHT="${2#*x}"; shift 2 ;;
        --seed) SEED="$2"; shift 2 ;;
        --out) OUT="$2"; shift 2 ;;
        --renderer)
            case "$2" in
                pool) CANVAS_SET=1; CANVAS="false" ;;
                canvas) CANVAS_SET=1; CANVAS="true" ;;
                *) CANVAS_SET=1; CANVAS="$2" ;;
            esac
            shift 2 ;;
        --canvas-strategy)
            case "$2" in
                immediate) CANVAS_STRATEGY="Canvas.Immediate"
STRIDE=1 ;;
                threaded) CANVAS_STRATEGY="Canvas.Threaded" ;;
                *) CANVAS_STRATEGY="$2" ;;
            esac
            shift 2 ;;
        --interval) INTERVAL="$2"; shift 2 ;;
        --stride) STRIDE="$2"; shift 2 ;;
        --backend) BACKEND="$2"; shift 2 ;;
        --debug-stats) DEBUG_STATS="$2"; shift 2 ;;
        --dump) DUMP=1; shift ;;
        --hidden) VISIBLE=false; shift ;;
        -h|--help) sed -n '2,30p' "$0"; exit 0 ;;
        *) echo "bench: unknown argument: $1" >&2; exit 2 ;;
    esac
done

# Configuration presets. "user" is the desktop configuration measured on this
# machine (fontSize 25, density 100, async off), "default" is the plasmoid
# default, "rainbow" and "oldstyle" exercise the other colour/scroll paths.
SPEED=55
case "$CONFIG" in
    user)
        FONT=25; DENSITY=100; CHARSET=katakana; HEAD="#5e0404"; TRAIL="#b10000"
        RAINBOW=false; VIVID=false; BOLD=false; ALLBOLD=false; OLDSTYLE=false; ASYNC=false ;;
    default)
        FONT=14; DENSITY=60; CHARSET=katakana; HEAD="#ccffcc"; TRAIL="#00e600"
        RAINBOW=false; VIVID=false; BOLD=false; ALLBOLD=false; OLDSTYLE=false; ASYNC=true ;;
    rainbow)
        FONT=14; DENSITY=60; CHARSET=katakana; HEAD="#ccffcc"; TRAIL="#00e600"
        RAINBOW=true; VIVID=false; BOLD=false; ALLBOLD=false; OLDSTYLE=false; ASYNC=true ;;
    oldstyle)
        FONT=14; DENSITY=60; CHARSET=mixed; HEAD="#ccffcc"; TRAIL="#00e600"
        RAINBOW=false; VIVID=false; BOLD=true; ALLBOLD=false; OLDSTYLE=true; ASYNC=false ;;
    dense)
        FONT=14; DENSITY=100; CHARSET=katakana; HEAD="#ccffcc"; TRAIL="#00e600"
        RAINBOW=false; VIVID=false; BOLD=false; ALLBOLD=true; OLDSTYLE=false; ASYNC=false ;;
    *) echo "bench: unknown --config: $CONFIG" >&2; exit 2 ;;
esac

if [ "$INTERVAL" -lt 1 ]; then
    INTERVAL=1
fi

mkdir -p "$WORK"

if [ "$DUMP" -eq 1 ]; then
    FINISH="console.log(\"STATE|\" + loader.item.dumpState());
            console.log(\"HARNESS frames=\" + win.frame + \" wall_ms=\" + (Date.now() - win.tStart));
            Qt.quit();"
elif [ -n "$OUT" ]; then
    mkdir -p "$(dirname "$OUT")"
    abs_out="$(cd "$(dirname "$OUT")" && pwd)/$(basename "$OUT")"
    out_url="file://$abs_out"
    FINISH="loader.item.grabToImage(function (res) {
                var ok = res.saveToFile(\"$out_url\");
                console.log(\"HARNESS frames=\" + win.frame + \" wall_ms=\" + (Date.now() - win.tStart) + \" saved=\" + ok);
                Qt.quit();
            });"
    rm -f "$abs_out"
else
    FINISH="console.log(\"HARNESS frames=\" + win.frame + \" wall_ms=\" + (Date.now() - win.tStart));
            Qt.quit();"
fi

# The loader's onLoaded handler cannot resolve the window id in this runtime,
# so the target is configured from the driver's first tick instead.
cat > "$WORK/bench.qml" <<EOF
import QtQuick
import QtQuick.Window

Window {
    id: win
    width: $WIDTH
    height: $HEIGHT
    visible: $VISIBLE
    color: "#000000"

    property int frame: 0
    property bool configured: false
    property double tStart: 0

    Loader {
        id: loader
        anchors.fill: parent
        source: "file://$TARGET"
    }

    Timer {
        id: driver
        interval: $INTERVAL
        repeat: true
        running: true
        onTriggered: win.step()
    }

    function configure(it) {
        it.effectSpeed = $SPEED;
        it.fontSize = $FONT;
        it.density = $DENSITY;
        it.charset = "$CHARSET";
        it.headColor = "$HEAD";
        it.trailColor = "$TRAIL";
        it.rainbow = $RAINBOW;
        it.vividRainbow = $VIVID;
        it.bold = $BOLD;
        it.allBold = $ALLBOLD;
        it.oldStyle = $OLDSTYLE;
        it.asyncScroll = $ASYNC;
        it.autoTick = false;
        it.debugStats = $DEBUG_STATS;
        if (it.drawStride !== undefined) {
            it.drawStride = $STRIDE;
        }
        if (it.canvasRenderer !== undefined && $CANVAS_SET === 1) {
            it.canvasRenderer = $CANVAS;
            it.canvasStrategy = $CANVAS_STRATEGY;
        }
        it.seed($SEED);
    }

    function step() {
        var it = loader.item;
        if (!it) {
            return;
        }
        if (!win.configured) {
            win.configure(it);
            win.configured = true;
            win.tStart = Date.now();
            return;
        }
        it.stepForTest(win.width, win.height, 1);
        win.frame += 1;
        if (win.frame >= $FRAMES) {
            driver.stop();
            win.finish();
        }
    }

    function finish() {
        $FINISH
    }
}
EOF

QT_ASSUME_STDERR_HAS_CONSOLE=1 \
QT_QPA_PLATFORM=offscreen \
QSG_RHI_BACKEND="$BACKEND" \
    "$QML_BIN" -f "$WORK/bench.qml"
