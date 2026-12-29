import QtQuick
import QtQuick.Controls as C

C.Button {
    id: btn
    property string variant: "ghost"   // primary | ghost | danger | quiet
    property string glyph: ""
    implicitHeight: 34
    implicitWidth: Math.max(92, contentText.implicitWidth + 30)
    font.pixelSize: 12
    font.weight: Font.DemiBold
    font.letterSpacing: 0.2
    hoverEnabled: true
    opacity: enabled ? 1.0 : 0.42

    contentItem: Text {
        id: contentText
        text: (btn.glyph.length > 0 ? btn.glyph + "  " : "") + btn.text
        color: {
            if (btn.variant === "primary") return "#ffffff"
            if (btn.variant === "danger") return "#ffd9de"
            return "#dce4f0"
        }
        font: btn.font
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }

    background: Rectangle {
        radius: 4
        color: {
            if (!btn.enabled) return "#171a22"
            if (btn.variant === "primary") return btn.down ? "#c91434" : (btn.hovered ? "#ff4d68" : "#ff2e4c")
            if (btn.variant === "danger") return btn.down ? "#5a1520" : (btn.hovered ? "#4a121b" : "#341017")
            if (btn.variant === "quiet") return btn.hovered ? "#1b1f2a" : "transparent"
            return btn.down ? "#272d3b" : (btn.hovered ? "#222838" : "#1b202b")
        }
        border.width: btn.variant === "primary" ? 0 : 1
        border.color: btn.variant === "danger" ? "#7d2433" : (btn.hovered ? "#4a556d" : "#303748")
    }
}
