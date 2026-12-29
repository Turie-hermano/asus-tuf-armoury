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

    implicitHeight: 72
    radius: 2
    color: active ? "#221C15" : (mouse.containsMouse ? "#1E1E1E" : "transparent")
    border.color: active ? "#3A2C17" : (mouse.containsMouse ? "#3A3A3A" : "#252525")
    border.width: 1

    Rectangle {
        visible: chip.active
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 2
        color: "#FFB000"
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
            color: chip.active ? "#FFB000" : "#D8D8D8"
        }
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: chip.title
            color: chip.active ? "#F2F2F2" : "#B8B8B8"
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
