import QtQuick
import QtQuick.Layouts

// Linha de métrica com rótulo à esquerda, valor à direita e barra fina âmbar
// (opcional), como os monitores do dashboard do Armoury Crate.
Item {
    id: metric
    property string label: ""
    property string value: ""
    property real fraction: -1
    property color tone: theme.accent
    implicitHeight: fraction >= 0 ? 40 : 27
    implicitWidth: 220

    ColumnLayout {
        anchors.fill: parent
        spacing: 5
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Text {
                text: metric.label
                color: theme.text2
                font.pixelSize: 12
                Layout.fillWidth: true
                elide: Text.ElideRight
            }
            Text {
                text: metric.value
                color: theme.text
                font.pixelSize: 13
                font.weight: Font.DemiBold
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideRight
                Layout.maximumWidth: Math.max(80, metric.width * 0.66)
            }
        }
        Rectangle {
            visible: metric.fraction >= 0
            Layout.fillWidth: true
            Layout.preferredHeight: 4
            color: theme.sunken
            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, metric.fraction))
                height: parent.height
                color: metric.tone
            }
        }
    }
}
