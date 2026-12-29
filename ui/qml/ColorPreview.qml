import QtQuick

// Prévia abstrata de cor do GameVisual (paisagem genérica modulada pela LUT RGB).
Canvas {
    id: canvas
    property var profileData: null
    implicitHeight: 84
    implicitWidth: 220
    onProfileDataChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    Connections {
        target: theme
        function onChanged() { requestPaint(); }
    }

    function mapChannel(v, ch) {
        if (!profileData || !profileData[ch] || !profileData[ch].length) return v;
        var i = Math.max(0, Math.min(255, Math.round(v)));
        return profileData[ch][i];
    }
    function paintColor(r, g, b) {
        return "rgb(" + Math.round(mapChannel(r, "r")) + "," + Math.round(mapChannel(g, "g")) + "," + Math.round(mapChannel(b, "b")) + ")";
    }

    onPaint: {
        var ctx = getContext("2d");
        ctx.clearRect(0, 0, width, height);
        // céu em faixas
        var bands = 16;
        for (var i = 0; i < bands; i++) {
            var t = i / (bands - 1);
            var r = 42 + t * 120, g = 74 + t * 95, b = 128 - t * 32;
            ctx.fillStyle = paintColor(r, g, b);
            ctx.fillRect(0, i * (height * 0.62) / bands, width, (height * 0.62) / bands + 1);
        }
        // sol
        ctx.fillStyle = paintColor(236, 196, 132);
        ctx.beginPath();
        ctx.arc(width * 0.72, height * 0.30, height * 0.16, 0, Math.PI * 2);
        ctx.fill();
        // morros
        ctx.fillStyle = paintColor(48, 96, 72);
        ctx.beginPath();
        ctx.moveTo(0, height);
        ctx.lineTo(0, height * 0.68);
        ctx.quadraticCurveTo(width * 0.22, height * 0.44, width * 0.48, height * 0.66);
        ctx.quadraticCurveTo(width * 0.72, height * 0.86, width, height * 0.56);
        ctx.lineTo(width, height);
        ctx.closePath();
        ctx.fill();
        // primeiro plano
        ctx.fillStyle = paintColor(24, 48, 40);
        ctx.beginPath();
        ctx.moveTo(0, height);
        ctx.lineTo(0, height * 0.82);
        ctx.quadraticCurveTo(width * 0.35, height * 0.68, width * 0.62, height * 0.84);
        ctx.quadraticCurveTo(width * 0.82, height * 0.94, width, height * 0.78);
        ctx.lineTo(width, height);
        ctx.closePath();
        ctx.fill();
        // moldura
        ctx.strokeStyle = theme.border;
        ctx.lineWidth = 1;
        ctx.strokeRect(0.5, 0.5, width - 1, height - 1);
    }
}
