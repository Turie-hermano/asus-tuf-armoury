import QtQuick
import QtQuick.Layouts

// Cartão de opção liga/desliga no estilo dos cards de Configuração do sistema
// do Armoury Crate (ícone grande, título, descrição, base âmbar quando ativo).
Rectangle {
    id: card
    property string title: ""
    property string description: ""
    property string iconName: ""
    property string iconFallback: ""
    property bool checked: false
    property bool busy: false
    property bool available: true
    signal toggled(bool want)

    implicitHeight: 204
    radius: 2
    color: checked ? "#1E1912" : "#151515"
    border.color: checked ? "#C9861A" : (mouse.containsMouse && available ? "#4A4A4A" : "#262626")
    border.width: 1
    opacity: available ? 1.0 : 0.45

    Rectangle {
        visible: card.checked
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 2
        color: "#FFB000"
    }

    ColumnLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.margins: 15
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Item { Layout.fillWidth: true }
            Rectangle {
                width: 44; height: 22; radius: 2
                color: card.checked ? "#FFB000" : "#2E2E2E"
                border.color: card.checked ? "#FFB000" : "#555555"
                border.width: 1
                Rectangle {
                    width: 16; height: 16; radius: 1
                    y: 3
                    x: card.checked ? 25 : 3
                    color: card.checked ? "#141414" : "#B8B8B8"
                }
            }
        }

        AppIcon {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 36
            implicitHeight: 36
            name: card.iconName
            active: card.checked
            fallback: card.iconFallback
            color: card.checked ? "#FFB000" : "#D0D0D0"
        }
        Text {
            Layout.fillWidth: true
            text: card.title
            color: "#F2F2F2"
            font.pixelSize: 14
            font.weight: Font.DemiBold
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
        }
        Text {
            Layout.fillWidth: true
            Layout.fillHeight: true
            text: card.description
            color: "#A8A8A8"
            font.pixelSize: 11
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            lineHeight: 1.15
        }
        Text {
            Layout.fillWidth: true
            text: !card.available ? "Indisponível neste sistema" : (card.checked ? "Ativado" : "Desativado")
            color: !card.available ? "#777777" : (card.checked ? "#FFB000" : "#8A8A8A")
            font.pixelSize: 10
            font.weight: Font.DemiBold
            horizontalAlignment: Text.AlignHCenter
            font.letterSpacing: 0.5
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: card.available && !card.busy
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: card.toggled(!card.checked)
    }
}
