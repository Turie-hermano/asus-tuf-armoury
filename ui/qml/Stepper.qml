import QtQuick
import QtQuick.Layouts

Item {
    id: root
    property string label: ""
    property int value: 0
    property int minimum: 0
    property int maximum: 6
    signal changed(int newValue)

    implicitWidth: 240
    implicitHeight: 44

    RowLayout {
        anchors.fill: parent
        spacing: 8
        Text {
            text: root.label
            color: theme.text2
            font.pixelSize: 12
            Layout.preferredWidth: 82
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
            Layout.preferredWidth: 48
            Layout.preferredHeight: 34
            color: theme.input
            border.color: theme.borderHover
            border.width: 1
            radius: 2
            Text {
                anchors.centerIn: parent
                text: String(root.value)
                color: theme.text
                font.pixelSize: 17
                font.weight: Font.DemiBold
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
