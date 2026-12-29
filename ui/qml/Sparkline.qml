import QtQuick

// Gráfico de linha simples (histórico local) no tema escuro/âmbar.
Canvas {
    id: canvas
    property var values: []
    property real maxValue: 100
    property color lineColor: theme.accent
    implicitHeight: 110
    implicitWidth: 280

    onValuesChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onMaxValueChanged: requestPaint()
    Connections {
        target: theme
        function onChanged() { requestPaint(); }
    }

    onPaint: {
        var ctx = getContext("2d");
        var w = width, h = height;
        ctx.clearRect(0, 0, w, h);
        ctx.fillStyle = theme.well;
        ctx.fillRect(0, 0, w, h);

        ctx.strokeStyle = theme.lineSoft;
        ctx.lineWidth = 1;
        for (var g = 1; g < 4; g++) {
            var gy = Math.round(h * g / 4) + 0.5;
            ctx.beginPath();
            ctx.moveTo(0, gy);
            ctx.lineTo(w, gy);
            ctx.stroke();
        }

        var vals = values || [];
        if (vals.length < 1) {
            ctx.fillStyle = theme.textDisabled;
            ctx.font = "11px sans-serif";
            ctx.fillText("Coletando dados…", 10, h / 2 + 4);
            return;
        }
        var maxV = Math.max(1, maxValue);
        var stepX = w / Math.max(1, vals.length - 1);
        ctx.beginPath();
        for (var i = 0; i < vals.length; i++) {
            var v = Math.max(0, Math.min(maxV, Number(vals[i])));
            var x = vals.length === 1 ? w / 2 : i * stepX;
            var y = h - 6 - (v / maxV) * (h - 14);
            if (i === 0) ctx.moveTo(x, y);
            else ctx.lineTo(x, y);
        }
        ctx.strokeStyle = lineColor;
        ctx.lineWidth = 1.8;
        ctx.stroke();
        if (vals.length === 1) {
            ctx.fillStyle = lineColor;
            ctx.beginPath();
            ctx.arc(w / 2, h - 6 - (Math.max(0, Math.min(maxV, Number(vals[0]))) / maxV) * (h - 14), 3, 0, Math.PI * 2);
            ctx.fill();
            return;
        }

        // preenchimento discreto sob a linha
        ctx.lineTo(w, h);
        ctx.lineTo(0, h);
        ctx.closePath();
        ctx.fillStyle = theme.accentAlpha10;
        ctx.fill();

        ctx.strokeStyle = theme.border;
        ctx.lineWidth = 1;
        ctx.strokeRect(0.5, 0.5, w - 1, h - 1);
    }
}
