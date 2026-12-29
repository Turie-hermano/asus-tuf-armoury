import QtQuick

// Motivo geométrico próprio (três traços oblíquos), inspirado no ritmo visual
// das seções do Armoury Crate sem copiar assets oficiais.
Item {
    id: root
    property color color: theme.accent
    property int bars: 3
    implicitWidth: bars * 8
    implicitHeight: 12

    Canvas {
        id: canvas
        anchors.fill: parent
        onPaint: {
            var ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            ctx.fillStyle = root.color;
            var n = root.bars;
            var step = width / n;
            for (var i = 0; i < n; i++) {
                var x = i * step;
                ctx.beginPath();
                ctx.moveTo(x + step * 0.45, 0);
                ctx.lineTo(x + step * 0.85, 0);
                ctx.lineTo(x + step * 0.40, height);
                ctx.lineTo(x, height);
                ctx.closePath();
                ctx.fill();
            }
        }
        Connections {
            target: root
            function onColorChanged() { canvas.requestPaint(); }
            function onBarsChanged() { canvas.requestPaint(); }
        }
    }
}
