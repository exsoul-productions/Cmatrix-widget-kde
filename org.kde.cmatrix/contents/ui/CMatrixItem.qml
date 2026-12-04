// CMatrix-style digital rain renderer.
//
// The simulation state lives in flat typed arrays that are mutated in place,
// so a tick never creates, destroys or re-binds a delegate and never writes to
// a model: it updates a few numbers per column and a few per live glyph. The
// frame is painted into a single Canvas item, one glyph per atlas blit, which
// keeps the scene graph at one node instead of one item per cell. All
// animation constants (speeds, cooldowns, fade rate, colour thresholds) are
// identical to the original implementation, so the rain looks exactly the
// same.

import QtQuick

Item {
    id: root

    // ------------------------------------------------------------------
    // Configuration. main.qml binds these to the plasmoid configuration;
    // tools/bench.sh sets them directly. Nothing here touches
    // Plasmoid.configuration.
    // ------------------------------------------------------------------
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

    // Hooks for tools/bench.sh only. They have no configuration UI and are
    // never persisted.
    property bool autoTick: true
    property bool debugStats: false

    function seed(value) {
        engine.seed(value);
    }

    function stepForTest(w, h, count) {
        for (let i = 0; i < count; ++i) {
            engine.tick(w, h);
        }
    }

    // Debug hook for tools/bench.sh: one "col,row,glyph,life,flash" record per
    // live cell, so two implementations can be compared exactly.
    function dumpState() {
        const s = engine.sim;
        const out = [];
        for (let c = 0; c < s.cols; ++c) {
            for (let r = 0; r < s.rows; ++r) {
                const i = c * s.rows + r;
                if (s.life[i] > 0) {
                    out.push(c + "," + r + "," + s.glyph[i] + ","
                             + s.life[i].toFixed(6) + "," + s.flash[i]);
                }
            }
        }
        return out.join("|");
    }

    readonly property int fontPx: Math.max(7, Math.round(fontSize))
    readonly property double fadeRate: oldStyle ? 0.012 : 0.025
    readonly property bool rainbowActive: rainbow || vividRainbow
    readonly property color activeHeadColor: rainbowActive ? rainbowHead : headColor
    readonly property color activeTrailColor: rainbowActive ? rainbowTrail : trailColor

    readonly property string charsetChars: {
        if (charset === "ascii") {
            return "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789";
        }
        if (charset === "mixed") {
            return "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789$+-*/=%\"'#&_(),.;:?!\\|{}<>[]^~";
        }
        return "アイウエオカキクケコサシスセソタチツテトナニヌネノハヒフヘホマミムメモヤユヨラリルレロワヲンABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789";
    }

    property color rainbowHead: "#ff1a1a"
    property color rainbowTrail: "#8c0f0f"
    property int glyphW: 10
    property int glyphH: 20

    FontMetrics {
        id: fm
        font.family: "monospace"
    }

    // ------------------------------------------------------------------
    // Matrix rain engine
    // ------------------------------------------------------------------

    QtObject {
        id: engine

        property var sim: ({
            cols: 0,
            rows: 0,
            cells: 0,
            head: null,
            speed: null,
            active: null,
            cooldown: null,
            life: null,
            glyph: null,
            flash: null
        })

        property int tickCount: 0
        property int rngState: 0
        property bool gridValid: false
        property var stat: ({ ticks: 0, ms: 0, maxMs: 0, since: 0, live: 0 })

        // Deterministic xorshift32 so frames can be compared between
        // implementations; 0 means "use Math.random()" like the widget always
        // did.
        function seed(value) {
            const v = value | 0;
            engine.rngState = v === 0 ? 1 : v;
        }

        function rnd() {
            if (engine.rngState === 0) {
                return Math.random();
            }
            let x = engine.rngState;
            x ^= x << 13;
            x ^= x >>> 17;
            x ^= x << 5;
            engine.rngState = x | 0;
            return (x >>> 0) / 4294967296;
        }

        function fill(arr, value) {
            for (let i = 0; i < arr.length; ++i) {
                arr[i] = value;
            }
        }

        function hsvToColor(h, s, v) {
            const i = Math.floor(h * 6);
            const f = h * 6 - i;
            const p = v * (1 - s);
            const q = v * (1 - f * s);
            const t = v * (1 - (1 - f) * s);
            let r, g, b;
            switch (i % 6) {
                case 0: r = v; g = t; b = p; break;
                case 1: r = q; g = v; b = p; break;
                case 2: r = p; g = v; b = t; break;
                case 3: r = p; g = q; b = v; break;
                case 4: r = t; g = p; b = v; break;
                default: r = v; g = p; b = q; break;
            }
            // Round the same way the old "#rrggbb" strings did.
            return Qt.rgba(Math.round(r * 255) / 255,
                           Math.round(g * 255) / 255,
                           Math.round(b * 255) / 255,
                           1.0);
        }

        function cooldownFor(d) {
            const base = (60 / Math.max(1, d)) * 9;
            return 3 + Math.floor(base + engine.rnd() * base);
        }

        function applyRainbow() {
            const step = root.vividRainbow ? 0.3 : 0.08;
            const hue = (engine.tickCount * step) % 360;
            root.rainbowHead = engine.hsvToColor(hue / 360, 0.9, 1.0);
            root.rainbowTrail = engine.hsvToColor(hue / 360, 0.9, 0.55);
        }

        // Build (or rebuild) the grid. The random draws happen in exactly the
        // same order as the original initMatrix().
        function resetGrid(cols, rows) {
            const s = engine.sim;
            const cells = cols * rows;
            s.cols = cols;
            s.rows = rows;
            s.cells = cells;
            s.head = new Float64Array(cols);
            s.speed = new Float64Array(cols);
            s.active = new Uint8Array(cols);
            s.cooldown = new Float64Array(cols);
            s.life = new Float64Array(cells);
            s.glyph = new Int32Array(cells);
            s.flash = new Uint8Array(cells);

            const density = root.density;
            const oldStyle = root.oldStyle;
            const asyncScroll = root.asyncScroll;
            for (let c = 0; c < cols; ++c) {
                const activates = (oldStyle || !asyncScroll)
                        ? true
                        : (engine.rnd() * 100) < density;
                const speed = oldStyle
                        ? (0.5 + engine.rnd() * 0.2)
                        : (asyncScroll ? (0.35 + engine.rnd() * 0.9)
                                       : (0.5 + engine.rnd() * 0.2));
                const head = activates
                        ? (oldStyle ? -(2 + engine.rnd() * 2)
                                    : (asyncScroll ? (engine.rnd() * 5)
                                                   : -(2 + engine.rnd() * 2)))
                        : 0;
                s.active[c] = activates ? 1 : 0;
                s.head[c] = head;
                s.speed[c] = speed;
                s.cooldown[c] = activates ? 0 : Math.floor(2 + engine.rnd() * 12);
            }

            engine.tickCount = 0;
            engine.gridValid = true;
            engine.stat.live = 0;
            rainCanvas.requestPaint();
        }

        // One animation step. Same arithmetic, same random draw order and the
        // same branch structure as the original model-based tick().
        function tick(w, h) {
            if (w < 1 || h < 1) {
                return;
            }

            const t0 = root.debugStats ? Date.now() : 0;

            const cw = Math.max(4, root.glyphW);
            const ch = Math.max(4, root.glyphH);
            const cols = Math.max(1, Math.floor(w / cw));
            const rows = Math.max(1, Math.ceil(h / ch));
            let s = engine.sim;

            if (!engine.gridValid) {
                engine.resetGrid(cols, rows);
            } else if ((s.cols !== cols || s.rows !== rows) && !relayoutTimer.running) {
                // Debounced while the widget is being resized.
                engine.resetGrid(cols, rows);
            }

            s = engine.sim;
            const columns = s.cols;
            const rowCount = s.rows;

            engine.tickCount++;

            if (root.rainbowActive && (engine.tickCount & 3) === 0) {
                engine.applyRainbow();
            }

            const density = root.density;
            const oldStyle = root.oldStyle;
            const fade = root.fadeRate;
            const chars = root.charsetChars;
            const charLen = chars.length;
            const targetCount = oldStyle
                    ? columns
                    : Math.max(1, Math.round(columns * density / 100));
            let actives = 0;
            for (let c = 0; c < columns; ++c) {
                if (s.active[c]) {
                    actives++;
                }
            }

            // Advance drops and spawn new heads.
            for (let c = 0; c < columns; ++c) {
                if (s.active[c]) {
                    let prev = Math.floor(s.head[c]);
                    s.head[c] += s.speed[c];
                    const curr = Math.floor(s.head[c]);
                    for (; prev < curr; ++prev) {
                        if (prev >= 0 && prev < rowCount) {
                            const idx = c * rowCount + prev;
                            s.life[idx] = 1.0;
                            s.glyph[idx] = Math.floor(engine.rnd() * charLen);
                            s.flash[idx] = engine.rnd() < 0.12 ? 1 : 0;
                        }
                    }
                    if (s.head[c] >= rowCount + 4) {
                        s.active[c] = 0;
                        s.cooldown[c] = engine.cooldownFor(density);
                    }
                } else if (actives < targetCount) {
                    s.cooldown[c] -= 1;
                    if (s.cooldown[c] <= 0) {
                        s.active[c] = 1;
                        s.head[c] = -(2 + engine.rnd() * 6);
                        s.speed[c] = oldStyle
                                ? (0.5 + engine.rnd() * 0.2)
                                : (0.35 + engine.rnd() * 0.9);
                        actives++;
                    }
                } else {
                    s.cooldown[c] = 1;
                }
            }

            // Fade every live glyph.
            const cells = s.cells;
            const life = s.life;
            let live = 0;
            for (let i = 0; i < cells; ++i) {
                let l = life[i];
                if (l > 0) {
                    l -= fade;
                    life[i] = l <= 0.04 ? 0 : l;
                    if (l > 0) {
                        live++;
                    }
                }
            }
            engine.stat.live = live;

            engine.syncAtlases();
            rainCanvas.requestPaint();

            if (root.debugStats) {
                const now = Date.now();
                const st = engine.stat;
                const dt = now - t0;
                st.ticks++;
                st.ms += dt;
                if (dt > st.maxMs) {
                    st.maxMs = dt;
                }
                if (st.since === 0) {
                    st.since = now;
                }
                if (now - st.since >= 1000) {
                    console.log("[cmatrix] ticks=" + st.ticks
                                + " avg=" + (st.ms / st.ticks).toFixed(2) + "ms"
                                + " max=" + st.maxMs + "ms"
                                + " live=" + st.live);
                    st.ticks = 0;
                    st.ms = 0;
                    st.maxMs = 0;
                    st.since = now;
                }
            }
        }

        // Draw the current state into a 2D canvas context. Every glyph is a
        // blit from a pre-rasterised atlas: laying out text per glyph is far
        // too slow, a source-rect drawImage is a plain texture copy.
        function paint(ctx) {
            const s = engine.sim;
            if (s.cells === 0) {
                return;
            }

            const cw = root.glyphW;
            const chh = root.glyphH;
            const cols = s.cols;
            const rows = s.rows;
            const glyph = s.glyph;
            const life = s.life;
            const flash = s.flash;
            const n = root.charsetChars.length;
            const perRow = engine.atlasPerRow;
            const trail = atlasTrail.status === Image.Ready ? atlasTrail : null;
            const head = atlasHead.status === Image.Ready ? atlasHead : null;
            const white = atlasFlash.status === Image.Ready ? atlasFlash : null;

            ctx.clearRect(0, 0, root.width, root.height);

            let c = 0;
            let r = 0;
            let i = 0;
            let g = 0;
            let sx = 0;
            let sy = 0;

            // Trails: one atlas, per-glyph alpha.
            if (trail !== null) {
                for (c = 0; c < cols; ++c) {
                    const base = c * rows;
                    for (r = 0; r < rows; ++r) {
                        i = base + r;
                        const l = life[i];
                        if (l <= 0 || l > 0.8) {
                            continue;
                        }
                        g = glyph[i];
                        if (g < 0 || g >= n) {
                            continue;
                        }
                        sx = (g % perRow) * cw;
                        sy = Math.floor(g / perRow) * chh;
                        ctx.globalAlpha = 0.2 + 0.8 * l;
                        ctx.drawImage(trail, sx, sy, cw, chh, c * cw, r * chh, cw, chh);
                    }
                }
            }

            // Heads, drawn last so they sit on top of the trail.
            ctx.globalAlpha = 1.0;
            for (c = 0; c < cols; ++c) {
                const base = c * rows;
                for (r = 0; r < rows; ++r) {
                    i = base + r;
                    if (life[i] <= 0.8) {
                        continue;
                    }
                    g = glyph[i];
                    if (g < 0 || g >= n) {
                        continue;
                    }
                    const img = flash[i] ? white : head;
                    if (img === null) {
                        continue;
                    }
                    sx = (g % perRow) * cw;
                    sy = Math.floor(g / perRow) * chh;
                    ctx.drawImage(img, sx, sy, cw, chh, c * cw, r * chh, cw, chh);
                }
            }
        }

        // Rebuild the glyph atlases when the charset, font or colours change.
        // In rainbow mode the colours move every few ticks; the atlas is then
        // throttled, which is invisible in a hue cycle that lasts minutes.
        function syncAtlases() {
            const px = root.fontPx;
            const cw = Math.max(4, root.glyphW);
            const ch = Math.max(4, root.glyphH);
            const chars = root.charsetChars;
            const trailBold = root.allBold;
            const headBold = root.allBold || root.bold;
            const key = px + "|" + cw + "|" + ch + "|" + chars.length
                    + "|" + trailBold + "|" + headBold
                    + "|" + String(root.activeTrailColor)
                    + "|" + String(root.activeHeadColor);
            if (key === engine.atlasKey) {
                return;
            }
            if (root.rainbowActive) {
                const now = Date.now();
                if (now - engine.atlasStamp < 400) {
                    return;
                }
                engine.atlasStamp = now;
            }
            engine.atlasKey = key;
            atlasTrail.source = engine.atlasUrl(px, trailBold, root.activeTrailColor);
            atlasHead.source = engine.atlasUrl(px, headBold, root.activeHeadColor);
            atlasFlash.source = engine.atlasUrl(px, headBold, "#ffffff");
        }

        property int atlasPerRow: 16
        property string atlasKey: ""
        property int atlasStamp: 0

        function colorHex(c) {
            const r = Math.round(Math.max(0, Math.min(1, c.r)) * 255);
            const g = Math.round(Math.max(0, Math.min(1, c.g)) * 255);
            const b = Math.round(Math.max(0, Math.min(1, c.b)) * 255);
            const hex = "0123456789abcdef";
            return "#" + hex.charAt((r >> 4) & 15) + hex.charAt(r & 15)
                     + hex.charAt((g >> 4) & 15) + hex.charAt(g & 15)
                     + hex.charAt((b >> 4) & 15) + hex.charAt(b & 15);
        }

        function xmlEscape(ch) {
            if (ch === "&") {
                return "&amp;";
            }
            if (ch === "<") {
                return "&lt;";
            }
            if (ch === ">") {
                return "&gt;";
            }
            if (ch === "\"") {
                return "&quot;";
            }
            if (ch === "'") {
                return "&apos;";
            }
            return ch;
        }

        // One SVG holding every glyph of the charset in a fixed grid, at the
        // same cell size and baseline the old Text items used, so a blit of
        // the right cell lands exactly where a Text item would have drawn.
        function atlasUrl(px, bold, color) {
            const chars = root.charsetChars;
            const n = chars.length;
            const cw = Math.max(4, root.glyphW);
            const ch = Math.max(4, root.glyphH);
            const perRow = engine.atlasPerRow;
            const rowsCount = Math.ceil(n / perRow);
            const w = perRow * cw;
            const h = rowsCount * ch;
            const ascent = fm.ascent;
            let svg = '<svg xmlns="http://www.w3.org/2000/svg" width="' + w + '" height="' + h + '">'
                    + '<g font-family="monospace" font-size="' + px + '"'
                    + (bold ? ' font-weight="bold"' : '')
                    + ' fill="' + engine.colorHex(color) + '">';
            for (let i = 0; i < n; ++i) {
                const col = i % perRow;
                const row = Math.floor(i / perRow);
                svg += '<text x="' + (col * cw) + '" y="' + (row * ch + ascent) + '">'
                     + engine.xmlEscape(chars.charAt(i)) + '</text>';
            }
            svg += '</g></svg>';
            return "data:image/svg+xml," + encodeURIComponent(svg);
        }
    }

    // ------------------------------------------------------------------
    // Rendering layer: one Canvas for the whole grid instead of one Text item
    // per cell. Glyphs come from these atlases.
    // ------------------------------------------------------------------

    Image {
        id: atlasTrail
        visible: false
        asynchronous: false
        cache: true
        source: ""
        onStatusChanged: if (status === Image.Ready) rainCanvas.requestPaint()
    }
    Image {
        id: atlasHead
        visible: false
        asynchronous: false
        cache: true
        source: ""
        onStatusChanged: if (status === Image.Ready) rainCanvas.requestPaint()
    }
    Image {
        id: atlasFlash
        visible: false
        asynchronous: false
        cache: true
        source: ""
        onStatusChanged: if (status === Image.Ready) rainCanvas.requestPaint()
    }

    Canvas {
        id: rainCanvas
        anchors.fill: parent
        renderStrategy: Canvas.Immediate
        onPaint: {
            const ctx = rainCanvas.getContext("2d");
            engine.paint(ctx);
        }
    }

    function updateMetrics() {
        fm.font.pixelSize = root.fontPx;
        root.glyphW = Math.max(8, Math.round(fm.advanceWidth("W")) + 4);
        root.glyphH = Math.round(Math.max(10, root.fontSize * 1.6));
        engine.gridValid = false;
        relayoutTimer.restart();
    }

    // ------------------------------------------------------------------
    // Animation loop
    // ------------------------------------------------------------------

    Timer {
        id: timer
        interval: Math.max(15, root.effectSpeed)
        running: root.visible && root.autoTick
        repeat: true
        onTriggered: engine.tick(root.width, root.height)
    }

    // Only used to defer grid rebuilds while the widget is being resized, so
    // an interactive drag does not tear the pool down on every pixel step.
    Timer {
        id: relayoutTimer
        interval: 150
        repeat: false
    }

    Component.onCompleted: {
        updateMetrics();
        if (root.rainbowActive) {
            engine.applyRainbow();
        }
    }

    onFontPxChanged: updateMetrics()
    onWidthChanged: relayoutTimer.restart()
    onHeightChanged: relayoutTimer.restart()
    onActiveHeadColorChanged: rainCanvas.requestPaint()
    onActiveTrailColorChanged: rainCanvas.requestPaint()
    onBoldChanged: rainCanvas.requestPaint()
    onAllBoldChanged: rainCanvas.requestPaint()
    onRainbowActiveChanged: {
        if (root.rainbowActive) {
            engine.applyRainbow();
        }
    }
}
