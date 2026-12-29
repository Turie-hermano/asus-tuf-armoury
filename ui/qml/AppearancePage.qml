import QtQuick
import QtQuick.Controls as C
import QtQuick.Layouts

// Página Utilidades > Aparência: muda fundo, texto e detalhes do aplicativo.
// O seletor usa círculo de cores (matiz/saturação) + barra de brilho, sem exigir
// que o usuário saiba códigos hexadecimais. O tema original (escuro âmbar) é o
// padrão; as escolhas são salvas pelo objeto Theme (QSettings) e aplicadas na
// hora em toda a interface.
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
    function applyThemeHex(hex, commit) {
        var c = String(hex || "").toUpperCase();
        if (!/^#[0-9A-F]{6}$/.test(c)) return false;
        var b = String(theme.bg).toUpperCase();
        var t = String(theme.text).toUpperCase();
        var a = String(theme.accent).toUpperCase();
        if (editing === "bg") b = c;
        else if (editing === "text") t = c;
        else a = c;
        if (commit === true) theme.setColors(b, t, a);
        else theme.previewColors(b, t, a);
        return true;
    }
    function selectSlot(slot) {
        editing = slot;
    }
    function applyPreset(p) {
        theme.setColors(p.bg, p.text, p.accent);
    }
    function presetActive(p) {
        return String(theme.bg).toUpperCase() === p.bg
            && String(theme.text).toUpperCase() === p.text
            && String(theme.accent).toUpperCase() === p.accent;
    }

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
                        onClicked: theme.resetColors()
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
                        Layout.preferredHeight: 100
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
                                Layout.fillWidth: true; spacing: 3
                                Text { text: modelData.title; color: theme.text; font.pixelSize: 14; font.weight: Font.DemiBold }
                                Text { text: modelData.desc; color: theme.text2; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true; lineHeight: 1.15 }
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
                subtitle: "Arraste no círculo para escolher o tom e na barra para ajustar o brilho"
                ColorWheelPicker {
                    Layout.fillWidth: true
                    colorValue: page.colorFor(page.editing)
                    swatches: page.swatchesFor(page.editing)
                    wheelSize: 216
                    onEdited: function(hex) { page.applyThemeHex(hex, false); }
                    onCommitted: function(hex) { page.applyThemeHex(hex, true); }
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
