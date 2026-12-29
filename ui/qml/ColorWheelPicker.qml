import QtQuick
import QtQuick.Layouts

// Seletor de cor visual reutilizável: círculo de cores (matiz pelo ângulo,
// saturação pela distância do centro) + barra de brilho (valor). Não exige
// conhecer códigos hexadecimais; `colorValue` é a cor exibida e os sinais
// `edited` (durante o arrasto) e `committed` (ao soltar) devolvem o hex.
RowLayout {
    id: root
    property string colorValue: "#FFB000"
    property var swatches: []
    property string brightnessLabel: "Brilho"
    property string hintText: "Escolha o tom no círculo e ajuste o brilho ao lado."
    property real wheelSize: 216
    signal edited(string hex)
    signal committed(string hex)

    property real pickerHue: 0
    property real pickerSat: 0
    property real pickerVal: 1
    readonly property string currentHex: hsvToHex(pickerHue, pickerSat, pickerVal)

    spacing: 20

    function rgbToHsv(hex) {
        var h0 = String(hex || "#000000").replace("#", "");
        if (!/^[0-9A-Fa-f]{6}$/.test(h0)) h0 = "000000";
        var r = parseInt(h0.substr(0, 2), 16) / 255;
        var g = parseInt(h0.substr(2, 2), 16) / 255;
        var b = parseInt(h0.substr(4, 2), 16) / 255;
        var max = Math.max(r, g, b), min = Math.min(r, g, b), d = max - min;
        var h = 0;
        if (d > 0.0001) {
            if (max === r) h = ((g - b) / d + (g < b ? 6 : 0));
            else if (max === g) h = ((b - r) / d + 2);
            else h = ((r - g) / d + 4);
            h *= 60;
        }
        return { h: h, s: max > 0.0001 ? d / max : 0, v: max };
    }
    function hsvToRgb(h, s, v) {
        h = ((h % 360) + 360) % 360;
        s = Math.max(0, Math.min(1, s));
        v = Math.max(0, Math.min(1, v));
        var c = v * s;
        var x = c * (1 - Math.abs((h / 60) % 2 - 1));
        var m = v - c;
        var r = 0, g = 0, b = 0;
        if (h < 60) { r = c; g = x; }
        else if (h < 120) { r = x; g = c; }
        else if (h < 180) { g = c; b = x; }
        else if (h < 240) { g = x; b = c; }
        else if (h < 300) { r = x; b = c; }
        else { r = c; b = x; }
        return { r: Math.round((r + m) * 255), g: Math.round((g + m) * 255), b: Math.round((b + m) * 255) };
    }
    function hex2(n) {
        var s = Math.max(0, Math.min(255, Math.round(n))).toString(16).toUpperCase();
        return s.length < 2 ? "0" + s : s;
    }
    function hsvToHex(h, s, v) {
        var c = hsvToRgb(h, s, v);
        return "#" + hex2(c.r) + hex2(c.g) + hex2(c.b);
    }
    function repaint() {
        wheelCanvas.requestPaint();
        brightnessBar.requestPaint();
    }
    function syncFromValue() {
        var hsv = rgbToHsv(colorValue);
        pickerHue = hsv.h;
        pickerSat = hsv.s;
        pickerVal = hsv.v;
        repaint();
    }
    function emitEdited() {
        var hex = hsvToHex(pickerHue, pickerSat, pickerVal);
        root.edited(hex);
    }
    function applyAtWheel(mx, my) {
        var cx = wheelCanvas.width / 2;
        var cy = wheelCanvas.height / 2;
        var r = Math.max(1, Math.min(cx, cy) - 10);
        var dx = mx - cx, dy = my - cy;
        var dist = Math.sqrt(dx * dx + dy * dy);
        var hue = Math.atan2(dy, dx) * 180 / Math.PI;
        if (hue < 0) hue += 360;
        var sat = Math.max(0, Math.min(1, dist / r));
        if (dist < 3) sat = 0;
        pickerHue = hue;
        pickerSat = sat;
        // Em cores quase pretas (ex.: fundo padrão #101010), sobe um pouco o
        // brilho ao escolher um tom para o resultado ficar visível na hora.
        if (pickerVal < 0.12 && sat > 0.05) pickerVal = 0.30;
        repaint();
        emitEdited();
    }
    function applyAtBrightness(x, width) {
        pickerVal = Math.max(0, Math.min(1, x / Math.max(1, width)));
        repaint();
        emitEdited();
    }
    function commit() {
        root.committed(hsvToHex(pickerHue, pickerSat, pickerVal));
    }

    onColorValueChanged: {
        if (String(colorValue).toUpperCase() !== currentHex)
            syncFromValue();
    }
    Component.onCompleted: syncFromValue()

    Connections {
        target: theme
        function onChanged() { root.repaint(); }
    }

    // Círculo de cores
    Item {
        Layout.preferredWidth: root.wheelSize
        Layout.preferredHeight: root.wheelSize
        Layout.alignment: Qt.AlignTop

        Canvas {
            id: wheelCanvas
            anchors.fill: parent
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                var ctx = getContext("2d");
                var w = width, h = height;
                ctx.clearRect(0, 0, w, h);
                var cx = w / 2, cy = h / 2;
                var r = Math.max(1, Math.min(cx, cy) - 10);
                for (var i = 0; i < 360; i++) {
                    var a0 = (i - 0.5) * Math.PI / 180;
                    var a1 = (i + 0.5) * Math.PI / 180 + 0.006;
                    var rgb = root.hsvToRgb(i, 1, 1);
                    ctx.beginPath();
                    ctx.moveTo(cx, cy);
                    ctx.arc(cx, cy, r, a0, a1);
                    ctx.closePath();
                    ctx.fillStyle = "rgb(" + rgb.r + "," + rgb.g + "," + rgb.b + ")";
                    ctx.fill();
                }
                // saturação: centro branco → borda com a cor pura
                var grad = ctx.createRadialGradient(cx, cy, 0, cx, cy, r);
                grad.addColorStop(0, "rgba(255,255,255,1)");
                grad.addColorStop(1, "rgba(255,255,255,0)");
                ctx.beginPath();
                ctx.arc(cx, cy, r, 0, Math.PI * 2);
                ctx.fillStyle = grad;
                ctx.fill();
                ctx.beginPath();
                ctx.arc(cx, cy, r - 0.5, 0, Math.PI * 2);
                ctx.lineWidth = 1;
                ctx.strokeStyle = theme.borderStrong;
                ctx.stroke();
                // marcador da cor atual
                var ang = root.pickerHue * Math.PI / 180;
                var mx = cx + Math.cos(ang) * r * root.pickerSat;
                var my = cy + Math.sin(ang) * r * root.pickerSat;
                ctx.beginPath();
                ctx.arc(mx, my, 8, 0, Math.PI * 2);
                ctx.lineWidth = 3;
                ctx.strokeStyle = "rgba(0,0,0,0.75)";
                ctx.stroke();
                ctx.beginPath();
                ctx.arc(mx, my, 8, 0, Math.PI * 2);
                ctx.lineWidth = 2;
                ctx.strokeStyle = "#FFFFFF";
                ctx.stroke();
            }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onPressed: (mouse) => root.applyAtWheel(mouse.x, mouse.y)
            onPositionChanged: (mouse) => { if (pressed) root.applyAtWheel(mouse.x, mouse.y); }
            onReleased: root.commit()
            onCanceled: root.commit()
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignTop
        spacing: 11

        RowLayout {
            Layout.fillWidth: true
            spacing: 14
            Rectangle {
                width: 58; height: 58; radius: 2
                color: root.currentHex
                border.color: theme.borderStrong; border.width: 1
            }
            ColumnLayout {
                Layout.fillWidth: true; spacing: 2
                Text { text: "Cor selecionada"; color: theme.text2; font.pixelSize: 11 }
                Text { text: root.currentHex; color: theme.muted; font.family: "monospace"; font.pixelSize: 11 }
                Text { text: root.hintText; color: theme.text2; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true; lineHeight: 1.15 }
            }
        }

        // Barra de brilho: de preto até a cor viva selecionada
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Text {
                text: root.brightnessLabel
                color: theme.text2; font.pixelSize: 12
                Layout.preferredWidth: 88
            }
            Item {
                id: brightnessSlider
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                Canvas {
                    id: brightnessBar
                    anchors.fill: parent
                    onWidthChanged: requestPaint()
                    onHeightChanged: requestPaint()
                    onPaint: {
                        var ctx = getContext("2d");
                        var w = width, h = height;
                        ctx.clearRect(0, 0, w, h);
                        var g = ctx.createLinearGradient(0, 0, w, 0);
                        for (var i = 0; i <= 10; i++) {
                            var t = i / 10;
                            var rgb = root.hsvToRgb(root.pickerHue, root.pickerSat, t);
                            g.addColorStop(t, "rgb(" + rgb.r + "," + rgb.g + "," + rgb.b + ")");
                        }
                        ctx.fillStyle = g;
                        ctx.fillRect(0.5, 6, w - 1, h - 12);
                        ctx.strokeStyle = theme.border;
                        ctx.lineWidth = 1;
                        ctx.strokeRect(0.5, 6.5, w - 1, h - 13);
                    }
                }
                Rectangle {
                    x: Math.max(0, Math.min(brightnessSlider.width - width, brightnessSlider.width * root.pickerVal - width / 2))
                    anchors.verticalCenter: parent.verticalCenter
                    width: 14; height: 26; radius: 2
                    color: root.currentHex
                    border.color: theme.text; border.width: 2
                    Rectangle { anchors.fill: parent; anchors.margins: 2; radius: 1; color: "transparent"; border.color: Qt.rgba(0, 0, 0, 0.45); border.width: 1 }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onPressed: (mouse) => root.applyAtBrightness(mouse.x, brightnessSlider.width)
                    onPositionChanged: (mouse) => { if (pressed) root.applyAtBrightness(mouse.x, brightnessSlider.width); }
                    onReleased: root.commit()
                    onCanceled: root.commit()
                }
            }
            Text {
                text: Math.round(root.pickerVal * 100) + "%"
                color: theme.text; font.family: "monospace"; font.pixelSize: 11
                horizontalAlignment: Text.AlignRight
                Layout.preferredWidth: 36
            }
        }

        Flow {
            Layout.fillWidth: true
            spacing: 6
            visible: root.swatches && root.swatches.length > 0
            Repeater {
                model: root.swatches
                delegate: Rectangle {
                    width: 26; height: 26; radius: 2
                    color: modelData
                    border.color: root.currentHex === String(modelData).toUpperCase() ? theme.accent : theme.borderStrong
                    border.width: root.currentHex === String(modelData).toUpperCase() ? 2 : 1
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.committed(String(modelData).toUpperCase())
                    }
                }
            }
        }
    }
}
