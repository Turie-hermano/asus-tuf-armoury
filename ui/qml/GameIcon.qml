import QtQuick

// Ícone de jogo da aba Jogos: usa a arte local (Steam/Heroic/Lutris/Flatpak)
// quando disponível e cai no ícone genérico do tema KDE caso contrário.
Item {
    id: root
    property string source: ""
    property string fallback: "applications-games"
    implicitWidth: 42
    implicitHeight: 42

    Rectangle {
        anchors.fill: parent
        radius: 2
        color: theme.surfaceLow
        border.color: theme.lineSoft
        border.width: 1
        clip: true

        AppIcon {
            anchors.centerIn: parent
            implicitWidth: 22
            implicitHeight: 22
            name: ""
            fallback: root.fallback
            color: theme.textNear
        }
        Image {
            anchors.fill: parent
            anchors.margins: 1
            source: root.source
            sourceSize.width: 96
            sourceSize.height: 96
            fillMode: Image.PreserveAspectCrop
            smooth: true
            asynchronous: true
            visible: status === Image.Ready
        }
    }
}
