import QtQuick
import QtQuick.Layouts

// Linha de preset no estilo de opção de rádio do Armoury Crate (Áudio).
Rectangle {
    id: row
    property string title: ""
    property string blurb: ""
    property bool selected: false
    property bool available: true
    signal activated()

    implicitHeight: 52
    radius: 2
    opacity: available ? 1.0 : 0.42
    color: selected ? "#221C15" : (mouse.containsMouse && available ? "#202020" : "transparent")
    border.color: selected ? "#A66A16" : (mouse.containsMouse && available ? "#444444" : "#242424")
    border.width: 1

    Rectangle {
        id: radio
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        width: 16; height: 16; radius: 8
        color: "transparent"
        border.color: row.selected ? "#FFB000" : "#7A7A7A"
        border.width: row.selected ? 2 : 1
        Rectangle {
            visible: row.selected
            anchors.centerIn: parent
            width: 8; height: 8; radius: 4
            color: "#FFB000"
        }
    }

    ColumnLayout {
        anchors.left: radio.right
        anchors.leftMargin: 12
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        Text {
            text: row.title
            color: row.selected ? "#F2F2F2" : "#DADADA"
            font.pixelSize: 13
            font.weight: row.selected ? Font.DemiBold : Font.Normal
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
        Text {
            visible: row.blurb.length > 0
            text: row.blurb
            color: "#9A9A9A"
            font.pixelSize: 11
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: row.available
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: row.activated()
    }
}
