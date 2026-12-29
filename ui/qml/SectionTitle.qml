import QtQuick
import QtQuick.Layouts

RowLayout {
    id: root
    property string title: ""
    property color tone: theme.accent
    property int barCount: 3
    spacing: 8

    Motif {
        color: root.tone
        bars: root.barCount
        Layout.alignment: Qt.AlignVCenter
    }
    Text {
        text: root.title
        color: theme.text
        font.pixelSize: 17
        font.weight: Font.DemiBold
        Layout.alignment: Qt.AlignVCenter
    }
}
