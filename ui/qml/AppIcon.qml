import QtQuick
import org.kde.kirigami as Kirigami

// Ícone lógico: usa o SVG original extraído do Armoury Crate quando presente
// em ui/qml/icons-original/ (pasta local ignorada pelo git); caso contrário,
// cai no ícone simbólico do tema KDE (Kirigami/Breeze).
Item {
    id: root
    property string name: ""
    property string activeName: ""
    property bool active: false
    property string fallback: ""
    property color color: theme.text
    implicitWidth: 20
    implicitHeight: 20

    // Os SVGs originais (extraídos localmente, fora do git) têm cores fixas;
    // em temas personalizados usamos os ícones simbólicos do tema KDE, que
    // acompanham a cor escolhida. No tema padrão nada muda.
    readonly property bool localAvailable: typeof backend !== "undefined" && backend.iconsOriginalAvailable === true && theme.isDefault
    readonly property string chosen: active && activeName.length > 0 ? activeName : name
    readonly property string localSource: (localAvailable && chosen.length > 0)
        ? Qt.resolvedUrl("icons-original/" + chosen + ".svg")
        : ""

    Image {
        id: localImg
        anchors.fill: parent
        source: root.localSource
        sourceSize.width: 72
        sourceSize.height: 72
        fillMode: Image.PreserveAspectFit
        smooth: true
        visible: root.localAvailable && status === Image.Ready
    }

    Kirigami.Icon {
        anchors.fill: parent
        visible: !root.localAvailable || localImg.status !== Image.Ready
        source: root.fallback
        color: root.active ? theme.accent : root.color
    }
}
