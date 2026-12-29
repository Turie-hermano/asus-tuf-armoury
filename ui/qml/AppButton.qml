import QtQuick
import QtQuick.Controls as C

C.Button {
    id: btn
    property string variant: "ghost"   // primary | ghost | danger | quiet
    property string glyph: ""
    implicitHeight: 38
    implicitWidth: Math.max(96, contentText.implicitWidth + 30)
    font.pixelSize: 13
    font.weight: Font.DemiBold
    hoverEnabled: true
    opacity: enabled ? 1.0 : 0.42

    contentItem: Text {
        id: contentText
        text: (btn.glyph.length > 0 ? btn.glyph + "  " : "") + btn.text
        color: {
            if (btn.variant === "primary") return "#FFFFFF"
            if (btn.variant === "danger") return "#FFD5D8"
            return "#E4E7ED"
        }
        font: btn.font
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }

    background: Rectangle {
        radius: 5
        color: {
            if (!btn.enabled) return "#1B1D23"
            if (btn.variant === "primary") return btn.down ? "#B71C13" : (btn.hovered ? "#F04438" : "#E2231A")
            if (btn.variant === "danger") return btn.down ? "#5C1B1B" : (btn.hovered ? "#4A2020" : "#3A1B1D")
            if (btn.variant === "quiet") return btn.hovered ? "#292C33" : "transparent"
            return btn.down ? "#333742" : (btn.hovered ? "#30333C" : "#292C33")
        }
        border.width: btn.visualFocus ? 2 : (btn.variant === "primary" ? 0 : 1)
        border.color: btn.visualFocus ? "#FFFFFF" : (btn.variant === "danger" ? "#7E2A2D" : (btn.hovered ? "#555B69" : "#3B3F49"))
    }
}
