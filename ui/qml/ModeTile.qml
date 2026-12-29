import QtQuick
import QtQuick.Controls as C
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Cartão de modo grande no estilo Armoury Crate (GPU Ultimate/Standard/Eco etc.)
Rectangle {
    id: tile
    property string title: ""
    property string subtitle: ""
    property string icon: "video-display"
    property color accent: "#ff2e4c"
    property var bullets: []
    property bool active: false
    property string buttonText: ""
    property bool buttonEnabled: true
    property string badgeText: ""
    signal clicked()

    implicitHeight: 268
    radius: 6
    color: active ? "#1b1d27" : "#14161d"
    border.color: active ? accent : "#2a2f3d"
    border.width: active ? 2 : 1

    Rectangle {
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
        height: 3; radius: 1
        color: active ? accent : Qt.rgba(accent.r, accent.g, accent.b, 0.35)
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Rectangle {
                width: 42; height: 42; radius: 5
                color: Qt.rgba(tile.accent.r, tile.accent.g, tile.accent.b, tile.active ? 0.24 : 0.13)
                border.color: Qt.rgba(tile.accent.r, tile.accent.g, tile.accent.b, tile.active ? 0.8 : 0.3)
                border.width: 1
                Kirigami.Icon {
                    anchors.centerIn: parent
                    source: tile.icon
                    implicitWidth: 24; implicitHeight: 24
                    color: tile.active ? tile.accent : "#c9d2e3"
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Text { text: tile.title; color: "#f4f7fd"; font.pixelSize: 18; font.weight: Font.Bold; font.letterSpacing: 0.3 }
                Text { text: tile.subtitle; color: "#8d96a8"; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true }
            }
            Pill {
                visible: tile.active || tile.badgeText.length > 0
                label: tile.active ? "ATIVO" : tile.badgeText
                tone: tile.accent
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.topMargin: 2
            spacing: 5
            Repeater {
                model: tile.bullets
                delegate: RowLayout {
                    Layout.fillWidth: true
                    spacing: 7
                    Rectangle { width: 5; height: 5; radius: 1; color: tile.accent; Layout.alignment: Qt.AlignTop; Layout.topMargin: 5 }
                    Text { text: modelData; color: "#b9c3d4"; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true; lineHeight: 1.25 }
                }
            }
        }

        Item { Layout.fillHeight: true }
        AppButton {
            Layout.fillWidth: true
            text: tile.active ? (tile.buttonText.length > 0 ? tile.buttonText : "Modo ativo") : (tile.buttonText.length > 0 ? tile.buttonText : "Selecionar")
            variant: tile.active ? "ghost" : "primary"
            enabled: tile.buttonEnabled
            onClicked: tile.clicked()
        }
    }
}
