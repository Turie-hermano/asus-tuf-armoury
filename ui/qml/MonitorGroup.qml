import QtQuick
import QtQuick.Layouts

// Grupo de monitor no estilo do dashboard do Armoury Crate: título grande,
// linhas com rótulo/valor alinhados e barras finas âmbar.
Rectangle {
    id: group
    property string title: ""
    default property alias content: rows.data

    implicitHeight: main.implicitHeight + 30
    radius: 2
    color: "#151515"
    border.color: "#212121"
    border.width: 1

    ColumnLayout {
        id: main
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 15
        spacing: 9

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Text {
                text: group.title
                color: "#F2F2F2"
                font.pixelSize: 20
                font.weight: Font.DemiBold
                Layout.fillWidth: true
            }
            Motif {
                color: "#4A463E"
                bars: 3
                Layout.alignment: Qt.AlignVCenter
            }
        }
        ColumnLayout {
            id: rows
            Layout.fillWidth: true
            spacing: 6
        }
    }
}
