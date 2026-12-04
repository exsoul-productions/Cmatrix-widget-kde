// Reference implementation for parity testing (tools/bench.sh).
//
// This is the *original* model-based renderer (ListModel + Repeater + per
// delegate bindings), mechanically adapted so it can be hosted outside
// plasmashell next to the new CMatrixItem:
//   * root is a plain Item instead of a PlasmoidItem
//   * the 12 configuration reads are plain properties instead of
//     Plasmoid.configuration lookups
//   * Math.random() is replaced by engine.rnd(), a seeded xorshift32, so both
//     implementations can be fed the same random sequence
// Nothing else about the simulation or rendering was changed. It exists only
// so the new renderer can be compared against the old one frame by frame.

import QtQuick

Item {
    id: root

    property int effectSpeed: 55
    property int fontSize: 14
    property int density: 60
    property string charset: "katakana"
    property color headColor: "#ccffcc"
    property color trailColor: "#00e600"
    property bool rainbow: false
    property bool vividRainbow: false
    property bool bold: false
    property bool allBold: false
    property bool oldStyle: false
    property bool asyncScroll: true

    property bool autoTick: true
    property bool debugStats: false

    function seed(value) {
        var v = value | 0;
        engine.rngState = v === 0 ? 1 : v;
    }

    function stepForTest(w, h, count) {
        for (var i = 0; i < count; ++i) {
            engine.tick(w, h);
        }
    }

    // Debug hook for tools/bench.sh: one "col,row,glyph,life,flash" record per
    // live glyph, so two implementations can be compared exactly. The reference
    // model can hold more than one glyph per cell (a new drop can overrun a
    // fading one), which shows up as duplicate col,row pairs.
    function dumpState() {
        var out = [];
        var chars = engine.fountainCharset();
        for (var i = 0; i < cellModel.count; ++i) {
            var o = cellModel.get(i);
            out.push(o.col + "," + o.row + "," + chars.indexOf(o.ch) + ","
                     + o.life.toFixed(6) + "," + (o.flash ? 1 : 0));
        }
        return out.join("|");
    }

    FontMetrics {
        id: fm
        font.family: "monospace"
    }

    ListModel {
        id: cellModel
    }

    QtObject {
        id: engine

        property var columns: []
        property int columnCount: 0
        property int rowCount: 0
        property double cellWidth: 16
        property double cellHeight: 20
        property int density: 60
        property string charset: "katakana"
        property string headColor: "#ccffcc"
        property string trailColor: "#00e600"
        property double fontPx: 14
        property bool rainbow: false
        property bool vividRainbow: false
        property bool bold: false
        property bool allBold: false
        property bool oldStyle: false
        property bool asyncScroll: true
        property double trailFade: 0.025
        property int tickCount: 0
        property string configKey: ""
        property bool initialized: false
        property int rngState: 0

        function rnd() {
            if (engine.rngState === 0) {
                return Math.random();
            }
            var x = engine.rngState;
            x ^= x << 13;
            x ^= x >>> 17;
            x ^= x << 5;
            engine.rngState = x | 0;
            return (x >>> 0) / 4294967296;
        }

        function hsvToHex(h, s, v) {
            var i = Math.floor(h * 6);
            var f = h * 6 - i;
            var p = v * (1 - s);
            var q = v * (1 - f * s);
            var t = v * (1 - (1 - f) * s);
            var r, g, b;
            switch (i % 6) {
                case 0: r = v; g = t; b = p; break;
                case 1: r = q; g = v; b = p; break;
                case 2: r = p; g = v; b = t; break;
                case 3: r = p; g = q; b = v; break;
                case 4: r = t; g = p; b = v; break;
                default: r = v; g = p; b = q; break;
            }
            var hex = function (x) {
                return ("0" + Math.round(x * 255).toString(16)).slice(-2);
            };
            return "#" + hex(r) + hex(g) + hex(b);
        }

        function fountainCharset() {
            if (engine.charset === "ascii") {
                return "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789";
            }
            if (engine.charset === "mixed") {
                return "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789$+-*/=%\"'#&_(),.;:?!\\|{}<>[]^~";
            }
            return "アイウエオカキクケコサシスセソタチツテトナニヌネノハヒフヘホマミムメモヤユヨラリルレロワヲンABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789";
        }

        function randomChar() {
            var src = fountainCharset();
            return src.charAt(Math.floor(engine.rnd() * src.length));
        }

        function cooldownFor() {
            var d = Math.max(1, engine.density);
            var base = (60 / d) * 9;
            return 3 + Math.floor(base + engine.rnd() * base);
        }

        function initMatrix(w, h) {
            var cw = Math.max(4, engine.cellWidth);
            var ch = Math.max(4, engine.cellHeight);
            columnCount = Math.max(1, Math.floor(w / cw));
            rowCount = Math.max(1, Math.ceil(h / ch));
            columns = [];
            cellModel.clear();
            for (var c = 0; c < columnCount; c++) {
                var activates = engine.oldStyle || !engine.asyncScroll
                        ? true
                        : (engine.rnd() * 100) < engine.density;
                var speed = engine.oldStyle
                        ? (0.5 + engine.rnd() * 0.2)
                        : (engine.asyncScroll ? (0.35 + engine.rnd() * 0.9) : (0.5 + engine.rnd() * 0.2));
                var head = activates
                        ? (engine.oldStyle ? -(2 + engine.rnd() * 2)
                           : (engine.asyncScroll ? (engine.rnd() * 5) : -(2 + engine.rnd() * 2)))
                        : 0;
                columns.push({
                    x: c * cw,
                    active: activates,
                    head: head,
                    speed: speed,
                    cooldown: activates ? 0 : Math.floor(2 + engine.rnd() * 12)
                });
            }
            initialized = true;
        }

        function tick(w, h) {
            if (w < 1 || h < 1) {
                return;
            }

            var speed    = root.effectSpeed;
            var fontSize = root.fontSize;
            var density  = root.density;
            var charset  = root.charset;
            var hColor   = root.headColor;
            var tColor   = root.trailColor;
            var rainbow  = root.rainbow === true;
            var vividRainbow = root.vividRainbow === true;
            var bold     = root.bold === true;
            var allBold  = root.allBold === true;
            var oldStyle = root.oldStyle === true;
            var asyncScroll = root.asyncScroll;

            timer.interval = Math.max(15, speed);
            engine.density = density;
            engine.charset = charset;
            engine.bold = bold;
            engine.allBold = allBold;
            engine.oldStyle = oldStyle;
            engine.vividRainbow = vividRainbow;
            engine.asyncScroll = asyncScroll;
            engine.trailFade = oldStyle ? 0.012 : 0.025;
            engine.tickCount++;
            if (rainbow || vividRainbow) {
                engine.rainbow = true;
                var hueStep = vividRainbow ? 0.3 : 0.08;
                var hue = (engine.tickCount * hueStep) % 360;
                engine.headColor = engine.hsvToHex(hue / 360, 0.9, 1.0);
                engine.trailColor = engine.hsvToHex(hue / 360, 0.9, 0.55);
            } else {
                engine.rainbow = false;
                engine.headColor = hColor;
                engine.trailColor = tColor;
            }

            var nH = Math.max(10, fontSize * 1.6);
            var fontPx = Math.max(7, Math.round(fontSize));
            engine.fontPx = fontPx;

            fm.font.pixelSize = fontPx;
            cellWidth = Math.max(8, Math.round(fm.advanceWidth("W")) + 4);
            cellHeight = Math.round(nH);
            var key = fontSize + "x" + cellWidth + "x" + cellHeight;

            if (!initialized || configKey !== key) {
                configKey = key;
                initMatrix(w, h);
            } else if (columnCount !== Math.max(1, Math.floor(w / cellWidth)) ||
                       rowCount   !== Math.max(1, Math.ceil(h / cellHeight))) {
                initMatrix(w, h);
            }

            var targetCount = engine.oldStyle ? columnCount : Math.max(1, Math.round(columnCount * engine.density / 100));
            var actives = 0;
            var len = columns.length;
            var c;
            for (c = 0; c < len; c++) {
                if (columns[c].active) {
                    actives++;
                }
            }

            for (c = 0; c < len; c++) {
                var col = columns[c];
                if (col.active) {
                    var prev = Math.floor(col.head);
                    col.head += col.speed;
                    var curr = Math.floor(col.head);
                    for (; prev < curr; prev++) {
                        if (prev >= 0 && prev < rowCount) {
                            cellModel.append({
                                col: c,
                                row: prev,
                                ch: randomChar(),
                                life: 1.0,
                                flash: engine.rnd() < 0.12
                            });
                        }
                    }
                    if (col.head >= rowCount + 4) {
                        col.active = false;
                        col.cooldown = cooldownFor();
                    }
                } else if (actives < targetCount) {
                    col.cooldown -= 1;
                    if (col.cooldown <= 0) {
                        col.active = true;
                        col.head = -(2 + engine.rnd() * 6);
                        col.speed = engine.oldStyle ? (0.5 + engine.rnd() * 0.2) : (0.35 + engine.rnd() * 0.9);
                        actives++;
                    }
                } else {
                    col.cooldown = 1;
                }
            }

            for (c = cellModel.count - 1; c >= 0; c--) {
                var life = cellModel.get(c).life - engine.trailFade;
                if (life <= 0.04) {
                    cellModel.remove(c);
                } else {
                    cellModel.setProperty(c, "life", life);
                }
            }
        }

        function invalidate() {
            initialized = false;
        }
    }

    Rectangle {
        anchors.fill: parent
        clip: true
        color: "transparent"

        Repeater {
            model: cellModel

            delegate: Text {
                x: model.col * engine.cellWidth
                y: model.row * engine.cellHeight
                text: model.ch
                font.family: "monospace"
                font.pixelSize: engine.fontPx
                font.bold: engine.allBold || (model.life > 0.8 && engine.bold)
                color: model.life > 0.8 ? (model.flash ? "#ffffff" : engine.headColor) : engine.trailColor
                opacity: model.life > 0.8 ? 1.0 : 0.2 + 0.8 * model.life
            }
        }
    }

    Timer {
        id: timer
        interval: 55
        running: root.visible && root.autoTick
        repeat: true
        onTriggered: engine.tick(root.width, root.height)
    }

    onWidthChanged: engine.invalidate()
    onHeightChanged: engine.invalidate()
}
