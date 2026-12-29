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

    implicitHeight: 184
    radius: 2
    color: checked ? theme.accentWash : theme.surfaceLow
    border.color: checked ? theme.accentBorder : (mouse.containsMouse && available ? theme.borderStrong : theme.borderSoft)
    border.width: 1
    opacity: available ? 1.0 : 0.45

    Rectangle {
        visible: card.checked
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 2
        color: theme.accent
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
                color: card.checked ? theme.accent : theme.border
                border.color: card.checked ? theme.accent : theme.borderBright
                border.width: 1
                Rectangle {
                    width: 16; height: 16; radius: 1
                    y: 3
                    x: card.checked ? 25 : 3
                    color: card.checked ? theme.onAccent : theme.text2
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
            color: card.checked ? theme.accent : theme.textNear
        }
        Text {
            Layout.fillWidth: true
            text: card.title
            color: theme.text
            font.pixelSize: 14
            font.weight: Font.DemiBold
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
        }
        Text {
            Layout.fillWidth: true
            Layout.fillHeight: true
            text: card.description
            color: theme.textSoft
            font.pixelSize: 11
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            lineHeight: 1.15
        }
        Text {
            Layout.fillWidth: true
            text: !card.available ? "Indisponível neste sistema" : (card.checked ? "Ativado" : "Desativado")
            color: !card.available ? theme.textFaint : (card.checked ? theme.accent : theme.textDim)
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
