import QtQuick
import QtQuick.Layouts
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid

PlasmoidItem {
    id: root

    Layout.minimumWidth: 160
    Layout.minimumHeight: 120
    Layout.preferredWidth: 240
    Layout.preferredHeight: 200

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground

    // Fallback defaults when not running inside a Plasmoid host.
    function configValue(key, def) {
        try {
            if (Plasmoid.configuration && Plasmoid.configuration[key] !== undefined) {
                return Plasmoid.configuration[key];
            }
        } catch (e) {
            // ignore
        }
        return def;
    }

    // ------------------------------------------------------------------
    // Matrix rain engine
    // ------------------------------------------------------------------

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
            return src.charAt(Math.floor(Math.random() * src.length));
        }

        function cooldownFor() {
            var d = Math.max(1, engine.density);
            var base = (60 / d) * 9;
            return 3 + Math.floor(base + Math.random() * base);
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
                        : (Math.random() * 100) < engine.density;
                var speed = engine.oldStyle
                        ? (0.5 + Math.random() * 0.2)
                        : (engine.asyncScroll ? (0.35 + Math.random() * 0.9) : (0.5 + Math.random() * 0.2));
                var head = activates
                        ? (engine.oldStyle ? -(2 + Math.random() * 2)
                           : (engine.asyncScroll ? (Math.random() * 5) : -(2 + Math.random() * 2)))
                        : 0;
                columns.push({
                    x: c * cw,
                    active: activates,
                    head: head,
                    speed: speed,
                    cooldown: activates ? 0 : Math.floor(2 + Math.random() * 12)
                });
            }
            initialized = true;
        }

        // Called once per tick. Reads configuration, re-initializes the
        // grid when sizing/style changed, then advances the simulation.
        function tick(w, h) {
            if (w < 1 || h < 1) {
                return;
            }

            var speed    = configValue("effectSpeed", 55);
            var fontSize = configValue("fontSize", 14);
            var density  = configValue("density", 60);
            var charset  = configValue("charset", "katakana");
            var hColor   = configValue("headColor", "#ccffcc");
            var tColor   = configValue("trailColor", "#00e600");
            var rainbow  = configValue("rainbow", false) === true;
            var vividRainbow = configValue("vividRainbow", false) === true;
            var bold     = configValue("bold", false) === true;
            var allBold  = configValue("allBold", false) === true;
            var oldStyle = configValue("oldStyle", false) === true;
            var asyncScroll = configValue("async", true);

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

            // Advance drops and spawn new heads.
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
                                flash: Math.random() < 0.12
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
                        col.head = -(2 + Math.random() * 6);
                        col.speed = engine.oldStyle ? (0.5 + Math.random() * 0.2) : (0.35 + Math.random() * 0.9);
                        actives++;
                    }
                } else {
                    col.cooldown = 1;
                }
            }

            // Fade the existing glyphs.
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

    // ------------------------------------------------------------------
    // Rendering layer
    // ------------------------------------------------------------------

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

    // ------------------------------------------------------------------
    // Animation loop
    // ------------------------------------------------------------------

    Timer {
        id: timer
        interval: 55
        running: root.visible
        repeat: true
        onTriggered: engine.tick(root.width, root.height)
    }

    onWidthChanged: engine.invalidate()
    onHeightChanged: engine.invalidate()
}