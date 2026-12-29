import QtQuick

Rectangle {
    id: pill
    property string label: ""
    property color tone: "#E2231A"
    implicitHeight: 24
    implicitWidth: labelText.implicitWidth + 18
    radius: 4
    color: Qt.rgba(tone.r, tone.g, tone.b, 0.13)
    border.color: Qt.rgba(tone.r, tone.g, tone.b, 0.42)
    border.width: 1
    Text {
        id: labelText
        anchors.centerIn: parent
        text: pill.label
        color: pill.tone
        font.pixelSize: 10
        font.weight: Font.DemiBold
        font.letterSpacing: 0.3
    }
}
