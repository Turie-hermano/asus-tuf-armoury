import QtQuick

// Slider discreto com linha pontilhada (".--.--.") e o nome de cada nível
// embaixo do respectivo ponto. Usado em Iluminação do teclado (tempo e
// brilho do teclado) para escolher níveis sem depender de botões.
Item {
    id: root
    property var labels: []
    property int currentIndex: 0
    property bool available: true
    signal selected(int index)

    readonly property int count: labels ? labels.length : 0
    readonly property real pad: 14
    readonly property real trackY: 13

    implicitHeight: 50
    implicitWidth: 240
    opacity: available ? 1.0 : 0.45

    function xFor(i) {
        if (count <= 1) return width / 2;
        var n = Math.max(0, Math.min(count - 1, i));
        return pad + (Math.max(1, width - pad * 2)) * (n / (count - 1));
    }
    function indexAt(x) {
        if (count <= 1) return 0;
        var usable = Math.max(1, width - pad * 2);
        var t = Math.max(0, Math.min(1, (x - pad) / usable));
        return Math.round(t * (count - 1));
    }

    Canvas {
        id: track
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: 26
        onWidthChanged: requestPaint()
        onPaint: {
            var ctx = getContext("2d");
            var w = width;
            ctx.clearRect(0, 0, w, height);
            if (root.count <= 0) return;
            var y = root.trackY;
            var x0 = root.xFor(0);
            var x1 = root.xFor(root.count - 1);
            var cur = root.xFor(root.currentIndex);

            // linha pontilhada de base
            ctx.fillStyle = theme.borderStrong;
            for (var x = x0; x <= x1 + 0.1; x += 7) {
                ctx.beginPath();
                ctx.arc(x, y, 1.4, 0, Math.PI * 2);
                ctx.fill();
            }
            // trecho ativo até o ponto atual
            ctx.strokeStyle = root.available ? theme.accent : theme.accentTrack;
            ctx.lineWidth = 3;
            ctx.lineCap = "round";
            ctx.beginPath();
            ctx.moveTo(x0, y);
            ctx.lineTo(cur, y);
            ctx.stroke();

            // pontos de cada nível
            for (var i = 0; i < root.count; i++) {
                var xi = root.xFor(i);
                ctx.beginPath();
                ctx.arc(xi, y, i === root.currentIndex ? 4.2 : 3.0, 0, Math.PI * 2);
                ctx.fillStyle = i <= root.currentIndex
                    ? (root.available ? theme.accent : theme.accentTrack)
                    : theme.borderStrong;
                ctx.fill();
            }
            // marcador deslizante
            ctx.beginPath();
            ctx.arc(cur, y, 7.5, 0, Math.PI * 2);
            ctx.fillStyle = theme.panel;
            ctx.fill();
            ctx.strokeStyle = root.available ? theme.accent : theme.accentTrack;
            ctx.lineWidth = 3;
            ctx.stroke();
        }
        Connections {
            target: theme
            function onChanged() { track.requestPaint(); }
        }
        Connections {
            target: root
            function onCurrentIndexChanged() { track.requestPaint(); }
            function onLabelsChanged() { track.requestPaint(); }
            function onAvailableChanged() { track.requestPaint(); }
            function onWidthChanged() { track.requestPaint(); }
        }
    }

    Repeater {
        model: root.labels
        delegate: Text {
            x: Math.max(0, Math.min(root.width - width, root.xFor(index) - width / 2))
            y: 29
            width: implicitWidth
            text: modelData
            color: index === root.currentIndex ? theme.text : theme.text2
            font.pixelSize: 11
            font.weight: index === root.currentIndex ? Font.DemiBold : Font.Normal
            horizontalAlignment: Text.AlignHCenter
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.available
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onPressed: (mouse) => {
            var i = root.indexAt(mouse.x);
            if (i !== root.currentIndex) root.selected(i);
        }
        onPositionChanged: (mouse) => {
            if (!pressed) return;
            var i = root.indexAt(mouse.x);
            if (i !== root.currentIndex) root.selected(i);
        }
    }
}
