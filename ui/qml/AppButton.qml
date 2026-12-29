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
                color: btn.variant === "primary" ? theme.onAccent : theme.textStrong
                Layout.alignment: Qt.AlignVCenter
            }
            Text {
                id: contentText
                text: (btn.glyph.length > 0 ? btn.glyph + "  " : "") + btn.text
                color: {
                    if (!btn.enabled) return theme.textDisabled
                    if (btn.variant === "primary") return theme.onAccent
                    if (btn.variant === "danger") return theme.dangerText
                    return theme.textStrong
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
            if (!btn.enabled) return theme.panel
            if (btn.variant === "primary") return btn.down ? theme.accentDown : (btn.hovered ? theme.accentHover : theme.accent)
            if (btn.variant === "danger") return btn.down ? theme.accentWashDown : (btn.hovered ? theme.accentWashHover : theme.accentWashButton)
            if (btn.variant === "quiet") return btn.hovered ? theme.surfaceHover3 : "transparent"
            return btn.down ? theme.surfaceLow : (btn.hovered ? theme.surfaceHover3 : theme.surfaceHover)
        }
        border.width: btn.visualFocus ? 2 : ((btn.variant === "primary" || btn.variant === "quiet") && btn.enabled ? 0 : 1)
        border.color: btn.visualFocus ? theme.focus
            : (!btn.enabled ? theme.lineStrong
            : (btn.variant === "danger" ? (btn.hovered ? theme.accentBorder : theme.accentDeep)
            : (btn.variant === "ghost" ? (btn.hovered ? theme.borderHover2 : theme.borderStrong)
            : "transparent")))
    }
}
