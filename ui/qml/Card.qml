import QtQuick
import QtQuick.Controls as C
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Rectangle {
    id: card
    property string title: ""
    property string subtitle: ""
    property color accent: "#E2231A"
    property string icon: ""
    property bool highlight: false
    default property alias content: body.data
    color: "#202228"
    radius: 8
    border.color: highlight ? Qt.rgba(accent.r, accent.g, accent.b, 0.7) : "#373A42"
    border.width: highlight ? 1.5 : 1
    implicitHeight: body.implicitHeight + 36
    clip: false

    ColumnLayout {
        id: body
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 18
        spacing: 10

        RowLayout {
            visible: card.title.length > 0
            Layout.fillWidth: true
            spacing: 10
            Rectangle {
                visible: card.icon.length > 0
                width: 32; height: 32; radius: 6
                color: card.highlight ? Qt.rgba(card.accent.r, card.accent.g, card.accent.b, 0.18) : "#292C33"
                border.color: card.highlight ? Qt.rgba(card.accent.r, card.accent.g, card.accent.b, 0.45) : "#3B3F49"
                border.width: 1
                Kirigami.Icon {
                    anchors.centerIn: parent
                    source: card.icon
                    implicitWidth: 18; implicitHeight: 18
                    color: card.highlight ? card.accent : "#D7DBE3"
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text {
                    text: card.title
                    color: "#F2F3F5"
                    font.pixelSize: 16
                    font.weight: Font.DemiBold
                }
                Text {
                    visible: card.subtitle.length > 0
                    text: card.subtitle
                    color: "#B6B9C1"
                    font.pixelSize: 12
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
            }
        }
    }
}
