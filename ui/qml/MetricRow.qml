import QtQuick
import QtQuick.Layouts

Item {
    id: metric
    property string label: ""
    property string value: ""
    property real fraction: -1
    property color tone: "#36B9D6"
    implicitHeight: 38
    implicitWidth: 220

    ColumnLayout {
        anchors.fill: parent
        spacing: 5
        RowLayout {
            Layout.fillWidth: true
            Text {
                text: metric.label
                color: "#B6B9C1"
                font.pixelSize: 12
                Layout.fillWidth: true
                elide: Text.ElideRight
            }
            Text {
                text: metric.value
                color: "#F2F3F5"
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }
        }
        Rectangle {
            visible: metric.fraction >= 0
            Layout.fillWidth: true
            Layout.preferredHeight: 5
            radius: 3
            color: "#181A20"
            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, metric.fraction))
                height: parent.height
                radius: 3
                color: metric.tone
            }
        }
    }
}
