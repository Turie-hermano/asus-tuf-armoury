import QtQuick
import QtQuick.Layouts

Item {
    id: root
    property string label: ""
    property string hint: ""
    property string unit: ""
    property int labelWidth: 82
    property int value: 0
    property int minimum: 0
    property int maximum: 6
    signal changed(int newValue)

    implicitWidth: 240
    implicitHeight: hint.length > 0 ? 50 : 44

    RowLayout {
        anchors.fill: parent
        spacing: 8
        ColumnLayout {
            Layout.preferredWidth: root.labelWidth
            Layout.fillHeight: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 1
            Text {
                Layout.fillWidth: true
                text: root.label
                color: theme.text2
                font.pixelSize: 12
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                lineHeight: 1.05
            }
            Text {
                visible: root.hint.length > 0
                Layout.fillWidth: true
                text: root.hint
                color: theme.muted
                font.pixelSize: 9
                elide: Text.ElideRight
            }
        }
        AppButton {
            text: "−"
            variant: "ghost"
            implicitHeight: 34
            implicitWidth: 38
            Layout.preferredWidth: 38
            Layout.preferredHeight: 34
            enabled: root.enabled && root.value > root.minimum
            onClicked: root.changed(root.value - 1)
        }
        Rectangle {
            Layout.preferredWidth: root.unit.length > 0 ? 64 : 48
            Layout.preferredHeight: 34
            color: theme.input
            border.color: theme.borderHover
            border.width: 1
            radius: 2
            RowLayout {
                anchors.centerIn: parent
                spacing: 2
                Text {
                    text: String(root.value)
                    color: theme.text
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                }
                Text {
                    visible: root.unit.length > 0
                    text: root.unit
                    color: theme.muted
                    font.pixelSize: 10
                }
            }
        }
        AppButton {
            text: "+"
            variant: "ghost"
            implicitHeight: 34
            implicitWidth: 38
            Layout.preferredWidth: 38
            Layout.preferredHeight: 34
            enabled: root.enabled && root.value < root.maximum
            onClicked: root.changed(root.value + 1)
        }
        Item { Layout.fillWidth: true }
    }
}
