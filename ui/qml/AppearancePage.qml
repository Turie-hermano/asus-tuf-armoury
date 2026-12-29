import QtQuick
import QtQuick.Controls as C
import QtQuick.Layouts

// Página Utilidades > Aparência: muda fundo, texto e detalhes do aplicativo.
// O tema original (escuro âmbar) é o padrão; as escolhas são salvas pelo
// objeto Theme (QSettings) e aplicadas na hora em toda a interface.
Item {
    id: page
    property var app: null

    readonly property var slots: [
        { key: "bg", title: "Fundo", desc: "Cor base das telas, painéis e barra lateral" },
        { key: "text", title: "Texto", desc: "Cor dos títulos, rótulos e textos secundários" },
        { key: "accent", title: "Detalhes", desc: "Botões, seleção, ícones ativos e indicadores" }
    ]
    readonly property var presets: [
        { id: "default", name: "Padrão", desc: "Escuro âmbar original", bg: "#101010", text: "#F2F2F2", accent: "#FFB000" },
        { id: "midnight", name: "Meia-noite", desc: "Azul profundo", bg: "#0B1220", text: "#E8EEF7", accent: "#5AA9FF" },
        { id: "forest", name: "Floresta", desc: "Verde escuro", bg: "#0C1511", text: "#E7F0EA", accent: "#5FD38D" },
        { id: "wine", name: "Vinho", desc: "Rosa quente", bg: "#160D13", text: "#F3E9EE", accent: "#FF6B8A" },
        { id: "sepia", name: "Sépia", desc: "Tons quentes", bg: "#17130D", text: "#F3EADB", accent: "#E0A84A" },
        { id: "paper", name: "Papel", desc: "Claro e suave", bg: "#F1EFE9", text: "#1E1E1E", accent: "#B86E00" }
    ]
    readonly property var bgSwatches: ["#101010", "#0B1220", "#0C1511", "#160D13", "#17130D", "#1C1C1E", "#20242C", "#241A12", "#F1EFE9", "#F5F2EA", "#EEF2F7", "#0E1B24"]
    readonly property var textSwatches: ["#F2F2F2", "#E8EEF7", "#E7F0EA", "#F3E9EE", "#F3EADB", "#D8D8D8", "#B8B8B8", "#FFE8C2", "#1E1E1E", "#2B2B2B", "#3A3A3A", "#FFFFFF"]
    readonly property var accentSwatches: ["#FFB000", "#5AA9FF", "#5FD38D", "#FF6B8A", "#B86E00", "#E0A84A", "#B388FF", "#4DD0E1", "#FF7A59", "#F05A62", "#C7D2FE", "#E6E6E6"]

    property string editing: "bg"
    property string hexDraft: theme.bg
    property bool hexError: false

    function colorFor(slot) {
        if (slot === "bg") return String(theme.bg).toUpperCase();
        if (slot === "text") return String(theme.text).toUpperCase();
        return String(theme.accent).toUpperCase();
    }
    function slotTitle(slot) {
        for (var i = 0; i < slots.length; i++) if (slots[i].key === slot) return slots[i].title;
        return "";
    }
    function swatchesFor(slot) {
        if (slot === "bg") return bgSwatches;
        if (slot === "text") return textSwatches;
        return accentSwatches;
    }
    function validHex(v) {
        var t = String(v || "").trim().toUpperCase();
        if (t.length > 0 && t.charAt(0) !== "#") t = "#" + t;
        return /^#[0-9A-F]{6}$/.test(t) ? t : "";
    }
    function applySlot(slot, hex) {
        var c = validHex(hex);
        if (c === "") return false;
        var b = String(theme.bg).toUpperCase();
        var t = String(theme.text).toUpperCase();
        var a = String(theme.accent).toUpperCase();
        if (slot === "bg") b = c; else if (slot === "text") t = c; else a = c;
        theme.setColors(b, t, a);
        if (slot === editing) {
            hexDraft = c;
            hexError = false;
            hexInput.text = c;
        }
        return true;
    }
    function channelValue(slot, channel) {
        var hex = colorFor(slot).replace("#", "");
        var idx = channel === "r" ? 0 : (channel === "g" ? 2 : 4);
        return parseInt(hex.substr(idx, 2), 16);
    }
    function applyChannel(slot, channel, value, commit) {
        var arr = colorFor(slot).replace("#", "").match(/../g);
        var byte = Math.max(0, Math.min(255, Math.round(value))).toString(16).toUpperCase();
        if (byte.length < 2) byte = "0" + byte;
        if (channel === "r") arr[0] = byte;
        else if (channel === "g") arr[1] = byte;
        else arr[2] = byte;
        var c = "#" + arr.join("");
        var b = String(theme.bg).toUpperCase();
        var t = String(theme.text).toUpperCase();
        var a = String(theme.accent).toUpperCase();
        if (slot === "bg") b = c; else if (slot === "text") t = c; else a = c;
        if (commit === true) theme.setColors(b, t, a);
        else theme.previewColors(b, t, a);
    }
    function selectSlot(slot) {
        editing = slot;
        hexDraft = colorFor(slot);
        hexError = false;
        hexInput.text = hexDraft;
    }
    function applyPreset(p) {
        theme.setColors(p.bg, p.text, p.accent);
        hexDraft = colorFor(editing);
        hexError = false;
        hexInput.text = hexDraft;
    }
    function labelOn(hex) {
        var h = String(hex || "").replace("#", "");
        if (h.length !== 6) return "#FFFFFF";
        var r = parseInt(h.substr(0, 2), 16), g = parseInt(h.substr(2, 2), 16), b = parseInt(h.substr(4, 2), 16);
        return (0.299 * r + 0.587 * g + 0.114 * b) > 145 ? "#141414" : "#FFFFFF";
    }
    function presetActive(p) {
        return String(theme.bg).toUpperCase() === p.bg
            && String(theme.text).toUpperCase() === p.text
            && String(theme.accent).toUpperCase() === p.accent;
    }

    Connections {
        target: theme
        function onChanged() {
            page.hexDraft = page.colorFor(page.editing);
            hexInput.text = page.hexDraft;
            page.hexError = false;
        }
    }
    Component.onCompleted: hexDraft = colorFor(editing)

    C.ScrollView {
        anchors.fill: parent
        clip: true
        contentWidth: availableWidth
        C.ScrollBar.vertical.policy: C.ScrollBar.AsNeeded

        ColumnLayout {
            width: parent.width - 56
            x: 28; y: 20
            spacing: 16

            Card {
                Layout.fillWidth: true
                title: "Estética do aplicativo"
                subtitle: "Personalize o fundo, o texto e os detalhes do TUF Control"
                icon: "settings"; iconFallback: "preferences-desktop-theme"
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Text {
                        Layout.fillWidth: true
                        text: "As cores são aplicadas na hora em todas as telas e ficam salvas para as próximas vezes que você abrir o programa. O tema original escuro âmbar continua sendo o padrão."
                        color: theme.text2; font.pixelSize: 12; wrapMode: Text.Wrap; lineHeight: 1.3
                    }
                    Pill { label: theme.isDefault ? "PADRÃO ORIGINAL" : "PERSONALIZADO"; tone: theme.isDefault ? theme.accent : theme.muted }
                    AppButton {
                        text: "Restaurar padrão"
                        variant: "ghost"
                        enabled: !theme.isDefault
                        onClicked: { theme.resetColors(); page.hexDraft = page.colorFor(page.editing); page.hexError = false; }
                    }
                }
            }

            Card {
                Layout.fillWidth: true
                title: "Paletas prontas"
                subtitle: "Combinações equilibradas de fundo, texto e detalhes"
                Flow {
                    Layout.fillWidth: true
                    spacing: 10
                    Repeater {
                        model: page.presets
                        delegate: Rectangle {
                            id: presetCard
                            readonly property bool active: page.presetActive(modelData)
                            width: 178; height: 92; radius: 2
                            color: active ? theme.accentSelected : (presetMouse.containsMouse ? theme.surfaceHover2 : theme.panel2)
                            border.color: active ? theme.accentBorder : theme.lineSoft
                            border.width: active ? 1.5 : 1
                            ColumnLayout {
                                anchors.fill: parent; anchors.margins: 12; spacing: 5
                                RowLayout {
                                    spacing: 6
                                    Rectangle { width: 18; height: 18; radius: 2; color: modelData.bg; border.color: theme.border; border.width: 1 }
                                    Rectangle { width: 18; height: 18; radius: 2; color: modelData.text; border.color: theme.border; border.width: 1 }
                                    Rectangle { width: 18; height: 18; radius: 2; color: modelData.accent; border.color: theme.border; border.width: 1 }
                                    Item { Layout.fillWidth: true }
                                    Text { visible: presetCard.active; text: "✓"; color: theme.accent; font.pixelSize: 13; font.weight: Font.Bold }
                                }
                                Text { text: modelData.name; color: theme.text; font.pixelSize: 13; font.weight: Font.DemiBold }
                                Text { text: modelData.desc; color: theme.muted; font.pixelSize: 10; elide: Text.ElideRight; Layout.fillWidth: true }
                            }
                            MouseArea {
                                id: presetMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: page.applyPreset(modelData)
                            }
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 16
                Repeater {
                    model: page.slots
                    delegate: Rectangle {
                        id: slotCard
                        readonly property bool active: page.editing === modelData.key
                        Layout.fillWidth: true
                        Layout.preferredHeight: 104
                        radius: 2
                        color: active ? theme.accentSelected : (slotMouse.containsMouse ? theme.surfaceHover2 : theme.panel)
                        border.color: active ? theme.accentBorder : theme.border
                        border.width: active ? 1.5 : 1
                        RowLayout {
                            anchors.fill: parent; anchors.margins: 14; spacing: 12
                            Rectangle {
                                width: 46; height: 46; radius: 2
                                color: page.colorFor(modelData.key)
                                border.color: theme.borderStrong; border.width: 1
                            }
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 2
                                Text { text: modelData.title; color: theme.text; font.pixelSize: 14; font.weight: Font.DemiBold }
                                Text { text: modelData.desc; color: theme.text2; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true; lineHeight: 1.15 }
                                Text { text: page.colorFor(modelData.key); color: theme.muted; font.family: "monospace"; font.pixelSize: 11 }
                            }
                            Text { text: active ? "EDITANDO" : "ALTERAR"; color: active ? theme.accent : theme.muted; font.pixelSize: 10; font.weight: Font.DemiBold; font.letterSpacing: 0.4 }
                        }
                        MouseArea {
                            id: slotMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: page.selectSlot(modelData.key)
                        }
                    }
                }
            }

            Card {
                Layout.fillWidth: true
                title: "Editar cor — " + page.slotTitle(page.editing)
                subtitle: "Escolha uma sugestão, use os controles R/G/B ou digite o código hexadecimal"
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 16
                    Rectangle {
                        Layout.preferredWidth: 92; Layout.preferredHeight: 92; radius: 2
                        color: page.colorFor(page.editing)
                        border.color: theme.borderStrong; border.width: 1
                        Text {
                            anchors.bottom: parent.bottom; anchors.right: parent.right; anchors.margins: 6
                            text: page.colorFor(page.editing)
                            color: page.labelOn(page.colorFor(page.editing)); font.family: "monospace"; font.pixelSize: 10; font.weight: Font.DemiBold
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 7
                        Text { text: "Cores sugeridas"; color: theme.text2; font.pixelSize: 11 }
                        Flow {
                            Layout.fillWidth: true; spacing: 6
                            Repeater {
                                model: page.swatchesFor(page.editing)
                                delegate: Rectangle {
                                    width: 26; height: 26; radius: 2
                                    color: modelData
                                    border.color: page.colorFor(page.editing) === String(modelData).toUpperCase() ? theme.accent : theme.borderStrong
                                    border.width: page.colorFor(page.editing) === String(modelData).toUpperCase() ? 2 : 1
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: page.applySlot(page.editing, modelData)
                                    }
                                }
                            }
                        }
                        RowLayout {
                            spacing: 8
                            Text { text: "Hex"; color: theme.text2; font.pixelSize: 12 }
                            Rectangle {
                                Layout.preferredWidth: 112; Layout.preferredHeight: 32; radius: 2
                                color: theme.input
                                border.color: page.hexError ? theme.red : (hexInput.activeFocus ? theme.accent : theme.borderHover)
                                border.width: 1
                                TextInput {
                                    id: hexInput
                                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: theme.text; font.pixelSize: 12; font.family: "monospace"
                                    text: page.hexDraft
                                    maximumLength: 7
                                    selectByMouse: true
                                    onTextEdited: { page.hexDraft = text; page.hexError = false; }
                                    onEditingFinished: {
                                        var c = page.validHex(text);
                                        if (c !== "") {
                                            page.applySlot(page.editing, c);
                                            page.hexDraft = page.colorFor(page.editing);
                                            hexInput.text = page.hexDraft;
                                            page.hexError = false;
                                        } else {
                                            page.hexError = true;
                                            page.hexDraft = page.colorFor(page.editing);
                                            hexInput.text = page.hexDraft;
                                        }
                                    }
                                }
                            }
                            Text {
                                visible: page.hexError
                                text: "Use #RRGGBB"; color: theme.red; font.pixelSize: 11
                            }
                        }
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 6
                    Repeater {
                        model: [{ key: "r", label: "Vermelho" }, { key: "g", label: "Verde" }, { key: "b", label: "Azul" }]
                        delegate: RowLayout {
                            Layout.fillWidth: true; spacing: 10
                            Text { text: modelData.label; color: theme.text2; font.pixelSize: 11; Layout.preferredWidth: 64 }
                            Item {
                                id: channelSlider
                                Layout.fillWidth: true; Layout.preferredHeight: 26
                                readonly property real ratio: page.channelValue(page.editing, modelData.key) / 255
                                function valAt(x) {
                                    return Math.max(0, Math.min(255, Math.round(Math.max(0, Math.min(1, x / width)) * 255)));
                                }
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width; height: 5; radius: 2
                                    color: theme.sunken; border.color: theme.lineStrong; border.width: 1
                                }
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width * channelSlider.ratio; height: 5; radius: 2
                                    color: theme.accent
                                }
                                Rectangle {
                                    x: Math.max(0, Math.min(channelSlider.width - width, channelSlider.width * channelSlider.ratio - width / 2))
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 14; height: 14; radius: 2
                                    color: theme.text
                                    border.color: theme.accent; border.width: 2
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onPressed: (mouse) => page.applyChannel(page.editing, modelData.key, channelSlider.valAt(mouse.x), false)
                                    onPositionChanged: (mouse) => { if (pressed) page.applyChannel(page.editing, modelData.key, channelSlider.valAt(mouse.x), false); }
                                    onReleased: theme.commitColors()
                                    onCanceled: theme.commitColors()
                                }
                            }
                            Text {
                                text: String(page.channelValue(page.editing, modelData.key))
                                color: theme.text; font.family: "monospace"; font.pixelSize: 11
                                horizontalAlignment: Text.AlignRight
                                Layout.preferredWidth: 30
                            }
                        }
                    }
                }
                Text {
                    Layout.fillWidth: true
                    text: "Dica: mantenha contraste confortável entre fundo e texto. Cores muito próximas dificultam a leitura; o botão Restaurar padrão volta ao visual original a qualquer momento."
                    color: theme.muted; font.pixelSize: 11; wrapMode: Text.Wrap; lineHeight: 1.2
                }
            }
        }
    }
}
