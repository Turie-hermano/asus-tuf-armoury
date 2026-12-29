import QtQuick
import QtQuick.Controls as C
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Cartão de modo no estilo Armoury Crate (GPU Ultimate/Standard/Eco e perfis).
Rectangle {
    id: tile
    property string title: ""
    property string subtitle: ""
    property string icon: "video-display"
    property color accent: "#E2231A"
    property var bullets: []
    property bool active: false
    property string buttonText: ""
    property string buttonVariant: "primary"   // primary | ghost | danger | quiet
    property bool buttonEnabled: true
    property string badgeText: ""
    property string disabledReason: ""
    property string diagramMode: ""   // "" | ultimate | standard | eco
    signal clicked()

    implicitHeight: diagramMode.length > 0 ? 330 : 250
    radius: 8
    color: active ? "#272A31" : "#202228"
    border.color: active ? accent : "#373A42"
    border.width: active ? 1.5 : 1

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 18
        spacing: 9

        RowLayout {
            Layout.fillWidth: true
            spacing: 11
            Rectangle {
                width: 44; height: 44; radius: 7
                color: tile.active ? Qt.rgba(tile.accent.r, tile.accent.g, tile.accent.b, 0.18) : "#292C33"
                border.color: tile.active ? Qt.rgba(tile.accent.r, tile.accent.g, tile.accent.b, 0.6) : "#3B3F49"
                border.width: 1
                Kirigami.Icon {
                    anchors.centerIn: parent
                    source: tile.icon
                    implicitWidth: 24; implicitHeight: 24
                    color: tile.active ? tile.accent : "#D7DBE3"
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text { text: tile.title; color: "#F2F3F5"; font.pixelSize: 19; font.weight: Font.Bold }
                Text { text: tile.subtitle; color: "#B6B9C1"; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true }
            }
            Pill {
                visible: tile.active || tile.badgeText.length > 0
                label: tile.active ? "EM USO" : tile.badgeText
                tone: tile.accent
            }
        }

        // Diagrama simples de roteamento (Intel ⇄ RTX) para os modos de GPU
        Rectangle {
            visible: tile.diagramMode.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: 64
            radius: 6
            color: "#181A20"
            border.color: "#30343D"
            border.width: 1
            RowLayout {
                anchors.fill: parent
                anchors.margins: 9
                spacing: 7
                Rectangle {
                    Layout.preferredWidth: 66; Layout.fillHeight: true; radius: 4
                    color: "#202228"; border.color: "#3B3F49"; border.width: 1
                    ColumnLayout {
                        anchors.centerIn: parent; spacing: 1
                        Kirigami.Icon { source: "computer"; implicitWidth: 17; implicitHeight: 17; color: "#D7DBE3"; Layout.alignment: Qt.AlignHCenter }
                        Text { text: "Tela"; color: "#B6B9C1"; font.pixelSize: 9; Layout.alignment: Qt.AlignHCenter }
                    }
                }
                Rectangle { Layout.fillWidth: true; height: 2; radius: 1; color: tile.diagramMode === "ultimate" ? tile.accent : "#3B3F49" }
                Rectangle {
                    Layout.preferredWidth: 76; Layout.fillHeight: true; radius: 4
                    color: tile.diagramMode === "standard" || tile.diagramMode === "eco" ? "#232B2A" : "#1B1D23"
                    border.color: tile.diagramMode === "standard" || tile.diagramMode === "eco" ? "#42C77A" : "#30343D"
                    border.width: 1
                    ColumnLayout {
                        anchors.centerIn: parent; spacing: 1
                        Text { text: "Intel"; color: tile.diagramMode === "standard" || tile.diagramMode === "eco" ? "#EAF7EF" : "#858A94"; font.pixelSize: 11; font.weight: Font.DemiBold; Layout.alignment: Qt.AlignHCenter }
                        Text { text: "painel"; color: "#858A94"; font.pixelSize: 8; Layout.alignment: Qt.AlignHCenter }
                    }
                }
                Rectangle { width: 1; height: 34; color: "#30343D" }
                Rectangle {
                    Layout.preferredWidth: 84; Layout.fillHeight: true; radius: 4
                    color: tile.diagramMode === "ultimate" ? "#2B1B1D" : (tile.diagramMode === "standard" ? "#1E242B" : "#181A20")
                    border.color: tile.diagramMode === "ultimate" ? tile.accent : (tile.diagramMode === "standard" ? "#36B9D6" : "#30343D")
                    border.width: 1
                    ColumnLayout {
                        anchors.centerIn: parent; spacing: 1
                        Text { text: "RTX 4060"; color: tile.diagramMode === "eco" ? "#858A94" : "#F2F3F5"; font.pixelSize: 10; font.weight: Font.DemiBold; Layout.alignment: Qt.AlignHCenter }
                        Text {
                            text: tile.diagramMode === "eco" ? "bloqueada" : (tile.diagramMode === "ultimate" ? "painel" : "sob demanda")
                            color: tile.diagramMode === "eco" ? "#858A94" : "#B6B9C1"
                            font.pixelSize: 8; Layout.alignment: Qt.AlignHCenter
                        }
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 5
            Repeater {
                model: tile.bullets
                delegate: RowLayout {
                    Layout.fillWidth: true
                    spacing: 7
                    Rectangle { width: 4; height: 4; radius: 2; color: "#858A94"; Layout.alignment: Qt.AlignTop; Layout.topMargin: 5 }
                    Text { text: modelData; color: "#B6B9C1"; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true; lineHeight: 1.2 }
                }
            }
        }

        Item { Layout.fillHeight: true }
        AppButton {
            id: actBtn
            Layout.fillWidth: true
            text: tile.active ? (tile.buttonText.length > 0 ? tile.buttonText : "Em uso") : (tile.buttonText.length > 0 ? tile.buttonText : "Usar")
            variant: tile.active ? "ghost" : tile.buttonVariant
            enabled: tile.buttonEnabled
            onClicked: tile.clicked()
            C.ToolTip.visible: hovered && !tile.buttonEnabled && tile.disabledReason.length > 0
            C.ToolTip.text: tile.disabledReason
        }
        Text {
            visible: !tile.buttonEnabled && tile.disabledReason.length > 0
            text: tile.disabledReason
            color: "#858A94"
            font.pixelSize: 10
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
    }
}
