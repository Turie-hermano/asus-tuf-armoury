import QtQuick
import QtQuick.Layouts

// Painel angular (canto superior direito chanfrado), inspirado nos cards do
// Armoury Crate, com superfícies quase pretas e acento âmbar.
Rectangle {
    id: card
    property string title: ""
    property string subtitle: ""
    property string icon: ""
    property string iconFallback: ""
    property bool highlight: false
    property real iconScale: 1.0
    property int cutSize: 10
    property int padding: 18
    default property alias content: body.data

    color: "transparent"
    implicitHeight: body.implicitHeight + padding * 2

    Canvas {
        id: bg
        anchors.fill: parent
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        Connections {
            target: card
            function onHighlightChanged() { bg.requestPaint(); }
        }
        Connections {
            target: theme
            function onChanged() { bg.requestPaint(); }
        }
        onPaint: {
            var ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            var cut = Math.min(card.cutSize, Math.min(width, height) * 0.25);
            ctx.beginPath();
            ctx.moveTo(0.5, 0.5);
            ctx.lineTo(width - cut - 0.5, 0.5);
            ctx.lineTo(width - 0.5, cut + 0.5);
            ctx.lineTo(width - 0.5, height - 0.5);
            ctx.lineTo(0.5, height - 0.5);
            ctx.closePath();
            ctx.fillStyle = card.highlight ? theme.accentWashStrong : theme.panel;
            ctx.fill();
            ctx.strokeStyle = card.highlight ? theme.accentDeep : theme.cardBorder;
            ctx.lineWidth = 1;
            ctx.stroke();
        }
    }

    ColumnLayout {
        id: body
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.margins: card.padding
        spacing: 10

        RowLayout {
            visible: card.title.length > 0
            Layout.fillWidth: true
            spacing: 10
            AppIcon {
                visible: card.icon.length > 0
                implicitWidth: 20 * card.iconScale
                implicitHeight: 20 * card.iconScale
                name: card.icon
                fallback: card.iconFallback
                color: card.highlight ? theme.accent : theme.textIcon
                Layout.alignment: Qt.AlignVCenter
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text {
                    text: card.title
                    color: theme.text
                    font.pixelSize: 16
                    font.weight: Font.DemiBold
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }
                Text {
                    visible: card.subtitle.length > 0
                    text: card.subtitle
                    color: theme.textSoft
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }
            }
        }
    }
}
