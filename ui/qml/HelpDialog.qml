import QtQuick
import QtQuick.Controls as C
import QtQuick.Layouts

// Diálogo simples e reutilizável de Ajuda. Recebe uma lista de seções
// ({ title, text }) e um aviso opcional de segurança em destaque.
C.Dialog {
    id: dlg
    property string subtitle: ""
    property var sections: []
    property string safetyText: ""

    modal: true
    anchors.centerIn: parent
    width: 620
    padding: 20
    closePolicy: C.Popup.CloseOnEscape | C.Popup.CloseOnPressOutside

    contentItem: ColumnLayout {
        spacing: 12

        Text {
            visible: dlg.subtitle.length > 0
            Layout.fillWidth: true
            text: dlg.subtitle
            color: theme.text2
            font.pixelSize: 12
            wrapMode: Text.Wrap
            lineHeight: 1.25
        }

        C.ScrollView {
            id: helpScroll
            visible: dlg.sections !== undefined && dlg.sections.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: visible ? Math.min(392, Math.max(64, helpSections.implicitHeight + 4)) : 0
            clip: true
            contentWidth: availableWidth
            C.ScrollBar.vertical.policy: C.ScrollBar.AsNeeded

            ColumnLayout {
                id: helpSections
                width: helpScroll.availableWidth
                spacing: 12

                Repeater {
                    model: dlg.sections
                    delegate: ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text {
                            visible: modelData && String(modelData.title || "").length > 0
                            Layout.fillWidth: true
                            text: modelData ? String(modelData.title || "") : ""
                            color: theme.text
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            wrapMode: Text.Wrap
                        }
                        Text {
                            Layout.fillWidth: true
                            text: modelData ? String(modelData.text || "") : ""
                            color: theme.text2
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                            lineHeight: 1.3
                        }
                    }
                }
            }
        }

        Rectangle {
            visible: dlg.safetyText.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: visible ? safetyBox.implicitHeight + 20 : 0
            radius: 2
            color: theme.accentWash
            border.color: theme.accentBorder
            border.width: 1

            ColumnLayout {
                id: safetyBox
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 4
                Text {
                    text: "Atenção"
                    color: theme.accent
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }
                Text {
                    Layout.fillWidth: true
                    text: dlg.safetyText
                    color: theme.text
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                    lineHeight: 1.3
                }
            }
        }
    }

    footer: RowLayout {
        spacing: 8
        Item { Layout.fillWidth: true }
        AppButton {
            text: "Fechar"
            variant: "primary"
            onClicked: dlg.close()
        }
    }

    background: Rectangle {
        color: theme.panel
        radius: 2
        border.color: theme.accentBorder
        border.width: 1
    }
}
