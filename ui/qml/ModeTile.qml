import QtQuick
import QtQuick.Controls as C
import QtQuick.Layouts

// Cartão de modo no estilo Armoury Crate: painel quase preto com canto
// chanfrado, ícone grande no topo, título/descrição e seleção em âmbar.
Rectangle {
    id: tile
    property string title: ""
    property string subtitle: ""
    property string icon: ""
    property string iconOn: ""
    property string iconFallback: "video-display"
    property color accent: "#FFB000"
    property var bullets: []
    property bool active: false
    property string buttonText: ""
    property string buttonVariant: "primary"
    property bool buttonEnabled: true
    property string badgeText: ""
    property string disabledReason: ""
    property string diagramMode: ""   // "" | ultimate | standard | eco
    signal clicked()

    implicitHeight: diagramMode.length > 0 ? 338 : 262
    color: "transparent"

    Canvas {
        id: bg
        anchors.fill: parent
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        Connections {
            target: tile
            function onActiveChanged() { bg.requestPaint(); }
        }
        onPaint: {
            var ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            var cut = Math.min(16, Math.min(width, height) * 0.2);
            ctx.beginPath();
            ctx.moveTo(0.5, 0.5);
            ctx.lineTo(width - cut - 0.5, 0.5);
            ctx.lineTo(width - 0.5, cut + 0.5);
            ctx.lineTo(width - 0.5, height - 0.5);
            ctx.lineTo(0.5, height - 0.5);
            ctx.closePath();
            ctx.fillStyle = tile.active ? "#221C15" : "#181818";
            ctx.fill();
            ctx.strokeStyle = tile.active ? "#C9861A" : "#2E2E2E";
            ctx.lineWidth = tile.active ? 1.5 : 1;
            ctx.stroke();
            if (tile.active) {
                ctx.fillStyle = "#FFB000";
                ctx.fillRect(0, height - 2, width, 2);
            }
        }
    }

    Pill {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: 12
        anchors.rightMargin: 16
        visible: tile.active || tile.badgeText.length > 0
        label: tile.active ? "EM USO" : tile.badgeText
        tone: "#FFB000"
        z: 2
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 7

        AppIcon {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 48
            implicitHeight: 48
            name: tile.icon
            activeName: tile.iconOn
            active: tile.active
            fallback: tile.iconFallback
            color: tile.active ? "#FFB000" : "#E0E0E0"
        }

        Text {
            text: tile.title
            color: "#F2F2F2"
            font.pixelSize: 18
            font.weight: Font.DemiBold
            horizontalAlignment: Text.AlignHCenter
            Layout.fillWidth: true
        }
        Text {
            text: tile.subtitle
            color: "#A8A8A8"
            font.pixelSize: 12
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }

        // Diagrama simples de roteamento (Tela → Intel → RTX) para modos de GPU
        Rectangle {
            visible: tile.diagramMode.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: 58
            radius: 2
            color: "#0D0D0D"
            border.color: "#262626"
            border.width: 1
            RowLayout {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 6
                Rectangle {
                    Layout.preferredWidth: 58; Layout.fillHeight: true; radius: 2
                    color: "#161616"; border.color: "#2E2E2E"; border.width: 1
                    ColumnLayout {
                        anchors.centerIn: parent; spacing: 1
                        AppIcon { name: "laptop"; fallback: "computer"; implicitWidth: 15; implicitHeight: 15; color: "#C8C8C8"; Layout.alignment: Qt.AlignHCenter }
                        Text { text: "Tela"; color: "#A8A8A8"; font.pixelSize: 9; Layout.alignment: Qt.AlignHCenter }
                    }
                }
                Rectangle {
                    Layout.fillWidth: true; height: 2
                    color: tile.diagramMode !== "ultimate" ? "#FFB000" : "#3A3A3A"
                }
                Rectangle {
                    Layout.preferredWidth: 68; Layout.fillHeight: true; radius: 2
                    color: tile.diagramMode !== "ultimate" ? "#221C15" : "#161616"
                    border.color: tile.diagramMode !== "ultimate" ? "#C9861A" : "#2E2E2E"
                    border.width: 1
                    ColumnLayout {
                        anchors.centerIn: parent; spacing: 1
                        Text { text: "Intel"; color: tile.diagramMode !== "ultimate" ? "#F2F2F2" : "#858585"; font.pixelSize: 11; font.weight: Font.DemiBold; Layout.alignment: Qt.AlignHCenter }
                        Text { text: "painel"; color: "#858585"; font.pixelSize: 8; Layout.alignment: Qt.AlignHCenter }
                    }
                }
                Rectangle { width: 1; height: 30; color: "#2E2E2E" }
                Rectangle {
                    Layout.preferredWidth: 76; Layout.fillHeight: true; radius: 2
                    color: tile.diagramMode === "ultimate" ? "#221C15" : "#161616"
                    border.color: tile.diagramMode === "ultimate" ? "#C9861A" : "#2E2E2E"
                    border.width: 1
                    ColumnLayout {
                        anchors.centerIn: parent; spacing: 1
                        Text { text: "RTX 4060"; color: tile.diagramMode === "eco" ? "#858585" : "#F2F2F2"; font.pixelSize: 10; font.weight: Font.DemiBold; Layout.alignment: Qt.AlignHCenter }
                        Text {
                            text: tile.diagramMode === "eco" ? "bloqueada" : (tile.diagramMode === "ultimate" ? "painel" : "sob demanda")
                            color: tile.diagramMode === "eco" ? "#858585" : "#A8A8A8"
                            font.pixelSize: 8; Layout.alignment: Qt.AlignHCenter
                        }
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            Repeater {
                model: tile.bullets
                delegate: RowLayout {
                    Layout.fillWidth: true
                    spacing: 7
                    Rectangle { width: 4; height: 4; radius: 0; color: "#C9861A"; Layout.alignment: Qt.AlignTop; Layout.topMargin: 5 }
                    Text {
                        text: modelData
                        color: "#A8A8A8"
                        font.pixelSize: 12
                        wrapMode: Text.Wrap
                        Layout.fillWidth: true
                        lineHeight: 1.15
                    }
                }
            }
        }

        Item { Layout.fillHeight: true }
        AppButton {
            id: actBtn
            Layout.fillWidth: true
            text: tile.active ? (tile.buttonText.length > 0 ? tile.buttonText : "Em uso") : (tile.buttonText.length > 0 ? tile.buttonText : "Usar")
            variant: tile.active ? "ghost" : tile.buttonVariant
            enabled: tile.buttonEnabled
            onClicked: tile.clicked()
            C.ToolTip.visible: hovered && !tile.buttonEnabled && tile.disabledReason.length > 0
            C.ToolTip.text: tile.disabledReason
        }
        Text {
            visible: !tile.buttonEnabled && tile.disabledReason.length > 0
            text: tile.disabledReason
            color: "#858585"
            font.pixelSize: 10
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
    }
}
