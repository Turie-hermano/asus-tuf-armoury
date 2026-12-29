import QtQuick
import QtQuick.Controls as C
import QtQuick.Layouts

C.Button {
    id: btn
    property string variant: "ghost"   // primary | ghost | danger | quiet
    property string glyph: ""
    property string iconName: ""
    property string iconFallback: ""
    implicitHeight: 38
    implicitWidth: Math.max(92, contentRow.implicitWidth + 30)
    font.pixelSize: 13
    font.weight: Font.DemiBold
    hoverEnabled: true

    contentItem: Item {
        RowLayout {
            id: contentRow
            anchors.centerIn: parent
            spacing: 7
            AppIcon {
                visible: btn.iconName.length > 0
                implicitWidth: 16
                implicitHeight: 16
                name: btn.iconName
                fallback: btn.iconFallback
                color: btn.variant === "primary" ? "#141414" : "#E8E8E8"
                Layout.alignment: Qt.AlignVCenter
            }
            Text {
                id: contentText
                text: (btn.glyph.length > 0 ? btn.glyph + "  " : "") + btn.text
                color: {
                    if (!btn.enabled) return "#6F6F6F"
                    if (btn.variant === "primary") return "#141414"
                    if (btn.variant === "danger") return "#FFD08A"
                    return "#E8E8E8"
                }
                font: btn.font
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
                Layout.alignment: Qt.AlignVCenter
            }
        }
    }

    background: Rectangle {
        radius: 2
        color: {
            if (!btn.enabled) return "#181818"
            if (btn.variant === "primary") return btn.down ? "#D99400" : (btn.hovered ? "#FFC23A" : "#FFB000")
            if (btn.variant === "danger") return btn.down ? "#14110D" : (btn.hovered ? "#2A2013" : "#1F1912")
            if (btn.variant === "quiet") return btn.hovered ? "#222222" : "transparent"
            return btn.down ? "#151515" : (btn.hovered ? "#232323" : "#1B1B1B")
        }
        border.width: btn.visualFocus ? 2 : ((btn.variant === "primary" || btn.variant === "quiet") && btn.enabled ? 0 : 1)
        border.color: btn.visualFocus ? "#00D7F2"
            : (!btn.enabled ? "#2A2A2A"
            : (btn.variant === "danger" ? (btn.hovered ? "#C9861A" : "#A66A16")
            : (btn.variant === "ghost" ? (btn.hovered ? "#767676" : "#4A4A4A")
            : "transparent")))
    }
}
