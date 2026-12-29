import QtQuick
import QtQuick.Layouts

Item {
    id: metric
    property string label: ""
    property string value: ""
    property real fraction: -1   // 0..1; <0 oculta a barra
    property color tone: "#ff2e4c"
    implicitHeight: 36
    implicitWidth: 220

    ColumnLayout {
        anchors.fill: parent
        spacing: 4
        RowLayout {
            Layout.fillWidth: true
            Text {
                text: metric.label
                color: "#8d96a8"
                font.pixelSize: 11
                Layout.fillWidth: true
                elide: Text.ElideRight
            }
            Text {
                text: metric.value
                color: "#eef2f9"
                font.pixelSize: 12
                font.weight: Font.DemiBold
            }
        }
        Rectangle {
            visible: metric.fraction >= 0
            Layout.fillWidth: true
            Layout.preferredHeight: 4
            radius: 2
            color: "#202532"
            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, metric.fraction))
                height: parent.height
                radius: 2
                color: metric.tone
            }
        }
    }
}
