import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import org.kde.kquickcontrols
import org.kde.plasma.plasmoid

Item {
    id: root

    function colorPresets() {
        return {
            green:    ["#ccffcc", "#00e600"],
            red:      ["#ffcccc", "#e60000"],
            blue:     ["#ccccff", "#0000e6"],
            white:    ["#ffffff", "#e0e0e0"],
            yellow:   ["#ffffcc", "#e6e600"],
            cyan:     ["#ccffff", "#00e6e6"],
            magenta:  ["#ffccff", "#e600e6"],
            orange:   ["#ffe0b3", "#ff8000"]
        };
    }

    function pridePresets() {
        return {
            pride:    ["#ff5555", "#cc00cc"],
            lesbian:  ["#d52d00", "#a30262"],
            gay:      ["#078d70", "#27549b"],
            bisexual: ["#d60270", "#0038a8"],
            transgender: ["#5bcefa", "#f5a9b8"],
            questioning: ["#b57edc", "#ffffff"],
            asexual:  ["#6b3fa0", "#a3a3a3"],
            demisexual:["#333333", "#800080"]
        };
    }

    function presetForColors(head, trail) {
        var p = colorPresets();
        for (var key in p) {
            if (p[key][0] === head && p[key][1] === trail) {
                return key;
            }
        }
        return "custom";
    }

    function applyColorPreset(name) {
        var p = colorPresets()[name];
        if (!p) {
            return;
        }
        Plasmoid.configuration.headColor = p[0];
        Plasmoid.configuration.trailColor = p[1];
    }

    function applyPridePreset(name) {
        var p = pridePresets()[name];
        if (!p) {
            return;
        }
        Plasmoid.configuration.headColor = p[0];
        Plasmoid.configuration.trailColor = p[1];
    }

    function syncPrideCombo() {
        var p = pridePresets();
        var head = Plasmoid.configuration.headColor;
        var trail = Plasmoid.configuration.trailColor;
        var found = "select theme";
        for (var key in p) {
            if (p[key][0] === head && p[key][1] === trail) {
                found = key;
                break;
            }
        }
        for (var i = 0; i < prideCombo.model.length; ++i) {
            if (prideCombo.model[i].text === found) {
                prideCombo.currentIndex = i;
                break;
            }
        }
    }

    function syncColorCombo() {
        var name = presetForColors(Plasmoid.configuration.headColor, Plasmoid.configuration.trailColor);
        for (var i = 0; i < colorCombo.model.length; ++i) {
            if (colorCombo.model[i].text === name) {
                colorCombo.currentIndex = i;
                break;
            }
        }
        syncPrideCombo();
        updateSelectionState();
    }

    function updateSelectionState() {
        var prideActive = prideCombo.currentIndex > 0;
        colorCombo.enabled = !prideActive;
        headColorButton.enabled = !prideActive;
        trailColorButton.enabled = !prideActive;
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 10

        GridLayout {
            columns: 2
            columnSpacing: 12
            rowSpacing: 10
            Layout.fillWidth: true

            Label {
                text: "Speed"
                Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
            }
            SpinBox {
                id: speedSpin
                from: 15
                to: 300
                stepSize: 5
                Component.onCompleted: value = Plasmoid.configuration.effectSpeed
                onValueModified: Plasmoid.configuration.effectSpeed = value
                editable: true
                Layout.fillWidth: true
                Layout.minimumWidth: 120
            }

            Label {
                text: "Font size"
                Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
            }
            SpinBox {
                id: fontSizeSpin
                from: 6
                to: 48
                stepSize: 1
                Component.onCompleted: value = Plasmoid.configuration.fontSize
                onValueModified: Plasmoid.configuration.fontSize = value
                editable: true
                Layout.fillWidth: true
                Layout.minimumWidth: 120
            }

            Label {
                text: "Density"
                Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
            }
            SpinBox {
                id: densitySpin
                from: 5
                to: 100
                stepSize: 5
                Component.onCompleted: value = Plasmoid.configuration.density
                onValueModified: Plasmoid.configuration.density = value
                editable: true
                Layout.fillWidth: true
                Layout.minimumWidth: 120
            }

            Label {
                text: "Character set"
                Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
            }
            ComboBox {
                id: charsetCombo
                Layout.fillWidth: true
                Layout.minimumWidth: 120
                model: [
                    { text: "katakana" },
                    { text: "ascii" },
                    { text: "mixed" }
                ]
                textRole: "text"
                Component.onCompleted: {
                    var wanted = Plasmoid.configuration.charset;
                    for (var i = 0; i < model.length; ++i) {
                        if (model[i].text === wanted) {
                            currentIndex = i;
                            break;
                        }
                    }
                }
                onActivated: Plasmoid.configuration.charset = textAt(currentIndex)
            }

            Label {
                text: "Head color"
                Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
            }
            ColorButton {
                id: headColorButton
                color: Plasmoid.configuration.headColor
                onColorChanged: {
                    Plasmoid.configuration.headColor = color;
                    syncColorCombo();
                }
                Layout.fillWidth: true
                Layout.minimumWidth: 120
            }

            Label {
                text: "Trail color"
                Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
            }
            ColorButton {
                id: trailColorButton
                color: Plasmoid.configuration.trailColor
                onColorChanged: {
                    Plasmoid.configuration.trailColor = color;
                    syncColorCombo();
                }
                Layout.fillWidth: true
                Layout.minimumWidth: 120
            }

            Label {
                text: "Rainbow mode (cmatrix -r)"
                Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
            }
            CheckBox {
                id: rainbowCheck
                Component.onCompleted: checked = Plasmoid.configuration.rainbow
                onToggled: Plasmoid.configuration.rainbow = checked
                Layout.fillWidth: true
                Layout.minimumWidth: 120
            }

            Label {
                text: "Bold characters (cmatrix -b)"
                Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
            }
            CheckBox {
                id: boldCheck
                Component.onCompleted: checked = Plasmoid.configuration.bold
                onToggled: Plasmoid.configuration.bold = checked
                Layout.fillWidth: true
                Layout.minimumWidth: 120
            }

            Label {
                text: "Asynchronous scroll (cmatrix -a)"
                Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
            }
            CheckBox {
                id: asyncCheck
                Component.onCompleted: checked = Plasmoid.configuration.async
                onToggled: Plasmoid.configuration.async = checked
                Layout.fillWidth: true
                Layout.minimumWidth: 120
            }

            Label {
                text: "Old-style scroll (cmatrix -o)"
                Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
            }
            CheckBox {
                id: oldStyleCheck
                Component.onCompleted: checked = Plasmoid.configuration.oldStyle
                onToggled: Plasmoid.configuration.oldStyle = checked
                Layout.fillWidth: true
                Layout.minimumWidth: 120
            }

            Label {
                text: "All bold characters (cmatrix -B)"
                Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
            }
            CheckBox {
                id: allBoldCheck
                Component.onCompleted: checked = Plasmoid.configuration.allBold
                onToggled: Plasmoid.configuration.allBold = checked
                Layout.fillWidth: true
                Layout.minimumWidth: 120
            }

            Label {
                text: "Vivid rainbow (cmatrix -R)"
                Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
            }
            CheckBox {
                id: vividRainbowCheck
                Component.onCompleted: checked = Plasmoid.configuration.vividRainbow
                onToggled: Plasmoid.configuration.vividRainbow = checked
                Layout.fillWidth: true
                Layout.minimumWidth: 120
            }

            Label {
                text: "Matrix color (cmatrix -C)"
                Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
            }
            ComboBox {
                id: colorCombo
                Layout.fillWidth: true
                Layout.minimumWidth: 120
                model: [
                    { text: "green" },
                    { text: "red" },
                    { text: "blue" },
                    { text: "white" },
                    { text: "yellow" },
                    { text: "cyan" },
                    { text: "magenta" },
                    { text: "orange" },
                    { text: "custom" }
                ]
                textRole: "text"
                Component.onCompleted: {
                    var name = presetForColors(Plasmoid.configuration.headColor, Plasmoid.configuration.trailColor);
                    for (var i = 0; i < model.length; ++i) {
                        if (model[i].text === name) {
                            currentIndex = i;
                            break;
                        }
                    }
                }
                onActivated: {
                    prideCombo.currentIndex = 0;
                    applyColorPreset(textAt(currentIndex));
                    updateSelectionState();
                }
            }

            Label {
                text: "Pride theme"
                Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
            }
            ComboBox {
                id: prideCombo
                Layout.fillWidth: true
                Layout.minimumWidth: 120
                model: [
                    { text: "select theme" },
                    { text: "pride" },
                    { text: "lesbian" },
                    { text: "gay" },
                    { text: "bisexual" },
                    { text: "transgender" },
                    { text: "questioning" },
                    { text: "asexual" },
                    { text: "demisexual" }
                ]
                textRole: "text"
                Component.onCompleted: syncColorCombo()
                onActivated: {
                    var name = textAt(currentIndex);
                    if (name === "select theme") {
                        updateSelectionState();
                        return;
                    }
                    applyPridePreset(name);
                    syncColorCombo();
                    updateSelectionState();
                }
            }
        }

        Item {
            Layout.fillHeight: true
        }
    }
}