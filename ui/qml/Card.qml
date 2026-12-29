import QtQuick
import QtQuick.Controls as C
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Rectangle {
    id: card
    property string title: ""
    property string subtitle: ""
    property color accent: "#ff2e4c"
    property string icon: ""
    property bool highlight: false
    default property alias content: body.data
    color: "#14161d"
    radius: 6
    border.color: highlight ? Qt.rgba(accent.r, accent.g, accent.b, 0.65) : "#2a2f3d"
    border.width: 1
    implicitHeight: body.implicitHeight + 34
    clip: false

    // linha de acento superior (estilo Armoury Crate)
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: 2
        radius: 1
        color: Qt.rgba(card.accent.r, card.accent.g, card.accent.b, card.highlight ? 0.95 : 0.45)
        visible: card.title.length > 0
    }

    ColumnLayout {
        id: body
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 16
        anchors.topMargin: 15
        spacing: 10

        RowLayout {
            visible: card.title.length > 0
            Layout.fillWidth: true
            spacing: 10
            Rectangle {
                visible: card.icon.length > 0
                width: 30; height: 30; radius: 4
                color: Qt.rgba(card.accent.r, card.accent.g, card.accent.b, 0.15)
                border.color: Qt.rgba(card.accent.r, card.accent.g, card.accent.b, 0.35)
                border.width: 1
                Kirigami.Icon {
                    anchors.centerIn: parent
                    source: card.icon
                    implicitWidth: 17; implicitHeight: 17
                    color: card.accent
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Kirigami.Heading {
                    text: card.title
                    level: 4
                    color: "#f2f5fb"
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.3
                }
                C.Label {
                    visible: card.subtitle.length > 0
                    text: card.subtitle
                    color: "#8a93a6"
                    font.pixelSize: 11
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
            }
        }
    }
}
