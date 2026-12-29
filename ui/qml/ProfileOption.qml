import QtQuick
import QtQuick.Layouts

// Item horizontal de perfil na faixa "Modo de operação" da Visão geral.
Rectangle {
    id: chip
    property string title: ""
    property string iconName: ""
    property string iconOn: ""
    property string iconFallback: ""
    property bool active: false
    signal clicked()

    implicitHeight: 66
    radius: 2
    color: active ? theme.accentSelected : (mouse.containsMouse ? theme.surfaceHover2 : "transparent")
    border.color: active ? theme.accentSelectedBorder : (mouse.containsMouse ? theme.borderHover : theme.lineSoft)
    border.width: 1

    Rectangle {
        visible: chip.active
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 2
        color: theme.accent
    }

    ColumnLayout {
        anchors.centerIn: parent
        spacing: 4
        AppIcon {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 24
            implicitHeight: 24
            name: chip.iconName
            activeName: chip.iconOn
            active: chip.active
            fallback: chip.iconFallback
            color: chip.active ? theme.accent : theme.textNear
        }
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: chip.title
            color: chip.active ? theme.text : theme.text2
            font.pixelSize: 12
            font.weight: chip.active ? Font.DemiBold : Font.Normal
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: chip.clicked()
    }
}
