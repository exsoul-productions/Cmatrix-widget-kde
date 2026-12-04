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

    // Configuration is read through bindings, so it is evaluated when the
    // plasmoid configuration changes instead of being polled by the animation
    // loop. CMatrixItem never touches Plasmoid.configuration itself.
    function configValue(key, def) {
        try {
            if (Plasmoid.configuration && Plasmoid.configuration[key] !== undefined) {
                return Plasmoid.configuration[key];
            }
        } catch (e) {
            // Not running inside a Plasmoid host: fall back to the default.
        }
        return def;
    }

    function configFlag(key, def) {
        return configValue(key, def) === true;
    }

    readonly property int cfgSpeed: Math.max(15, Math.round(configValue("effectSpeed", 55)))
    readonly property int cfgFontSize: Math.max(6, Math.round(configValue("fontSize", 14)))
    readonly property int cfgDensity: Math.max(1, Math.min(100, Math.round(configValue("density", 60))))
    readonly property string cfgCharset: configValue("charset", "katakana")
    readonly property color cfgHeadColor: configValue("headColor", "#ccffcc")
    readonly property color cfgTrailColor: configValue("trailColor", "#00e600")
    readonly property bool cfgRainbow: configFlag("rainbow", false)
    readonly property bool cfgVivid: configFlag("vividRainbow", false)
    readonly property bool cfgBold: configFlag("bold", false)
    readonly property bool cfgAllBold: configFlag("allBold", false)
    readonly property bool cfgOldStyle: configFlag("oldStyle", false)
    readonly property bool cfgAsync: configFlag("async", true)

    CMatrixItem {
        anchors.fill: parent

        effectSpeed: root.cfgSpeed
        fontSize: root.cfgFontSize
        density: root.cfgDensity
        charset: root.cfgCharset
        headColor: root.cfgHeadColor
        trailColor: root.cfgTrailColor
        rainbow: root.cfgRainbow
        vividRainbow: root.cfgVivid
        bold: root.cfgBold
        allBold: root.cfgAllBold
        oldStyle: root.cfgOldStyle
        asyncScroll: root.cfgAsync
    }
}
