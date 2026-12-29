import QtQuick
import QtQuick.Layouts

// Editor de curva de ventoinha (8 pontos) no estilo do modo manual do
// Armoury Crate: gráfico Temperatura × Ventoinha e ajuste ponto a ponto.
Rectangle {
    id: root
    property string title: "Ventoinha"
    property var draftTemps: [50, 65, 69, 73, 77, 81, 96, 97]
    property var draftPcts: [0, 6, 11, 18, 29, 40, 50, 100]
    property bool draftEnabled: false
    signal changed()

    color: theme.input
    radius: 2
    border.color: theme.lineStrong
    border.width: 1
    implicitWidth: 780
    implicitHeight: 372

    function load(temps, pcts, enabled) {
        draftTemps = (temps || []).slice(0, 8);
        draftPcts = (pcts || []).slice(0, 8);
        while (draftTemps.length < 8) draftTemps.push(50 + draftTemps.length * 5);
        while (draftPcts.length < 8) draftPcts.push(0);
        draftEnabled = enabled === true;
        graph.requestPaint();
        changed();
    }
    function setTemp(i, v) {
        var minV = i === 0 ? 30 : Number(draftTemps[i - 1]);
        var maxV = i === 7 ? 100 : Number(draftTemps[i + 1]);
        var nv = Math.max(minV, Math.min(maxV, Math.round(v)));
        var t = draftTemps.slice();
        t[i] = nv;
        draftTemps = t;
        graph.requestPaint();
        changed();
    }
    function setPct(i, v) {
        var minV = i === 0 ? 0 : Number(draftPcts[i - 1]);
        var maxV = i === 7 ? 100 : Number(draftPcts[i + 1]);
        var nv = Math.max(minV, Math.min(maxV, Math.round(v)));
        var p = draftPcts.slice();
        p[i] = nv;
        draftPcts = p;
        graph.requestPaint();
        changed();
    }
    function tempsCsv() { return draftTemps.join(","); }
    function pctsCsv() { return draftPcts.join(","); }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Text { text: root.title; color: theme.text; font.pixelSize: 15; font.weight: Font.DemiBold }
            Item { Layout.fillWidth: true }
            Text {
                text: root.draftEnabled ? "Curva personalizada ativada" : "Curva personalizada desativada"
                color: root.draftEnabled ? theme.accent : theme.textDim
                font.pixelSize: 11
            }
            Rectangle {
                width: 44; height: 22; radius: 2
                color: root.draftEnabled ? theme.accent : theme.border
                border.color: root.draftEnabled ? theme.accent : theme.borderBright
                border.width: 1
                Rectangle {
                    width: 16; height: 16; radius: 1
                    y: 3
                    x: root.draftEnabled ? 25 : 3
                    color: root.draftEnabled ? theme.onAccent : theme.text2
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { root.draftEnabled = !root.draftEnabled; root.changed(); }
                }
            }
        }

        Canvas {
            id: graph
            Layout.fillWidth: true
            Layout.preferredHeight: 118
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            Connections {
                target: theme
                function onChanged() { graph.requestPaint(); }
            }
            onPaint: {
                var ctx = getContext("2d");
                var w = width, h = height;
                ctx.clearRect(0, 0, w, h);
                ctx.fillStyle = theme.sunken;
                ctx.fillRect(0, 0, w, h);
                ctx.strokeStyle = theme.lineSoft;
                ctx.lineWidth = 1;
                for (var gx = 1; gx < 4; gx++) {
                    var x = Math.round(w * gx / 4) + 0.5;
                    ctx.beginPath(); ctx.moveTo(x, 0); ctx.lineTo(x, h); ctx.stroke();
                }
                for (var gy = 1; gy < 4; gy++) {
                    var y = Math.round(h * gy / 4) + 0.5;
                    ctx.beginPath(); ctx.moveTo(0, y); ctx.lineTo(w, y); ctx.stroke();
                }
                var ts = root.draftTemps || [];
                var ps = root.draftPcts || [];
                if (ts.length >= 2 && ps.length >= 2) {
                    var padX = 12, padY = 10;
                    var px = function(t) { return padX + Math.max(0, Math.min(1, (t - 30) / 70)) * (w - padX * 2); };
                    var py = function(p) { return h - padY - Math.max(0, Math.min(1, p / 100)) * (h - padY * 2); };
                    ctx.beginPath();
                    for (var i = 0; i < 8; i++) {
                        var xx = px(Number(ts[i]));
                        var yy = py(Number(ps[i]));
                        if (i === 0) ctx.moveTo(xx, yy); else ctx.lineTo(xx, yy);
                    }
                    ctx.strokeStyle = root.draftEnabled ? theme.accent : theme.textDisabled;
                    ctx.lineWidth = 2;
                    ctx.stroke();
                    for (var j = 0; j < 8; j++) {
                        var jx = px(Number(ts[j]));
                        var jy = py(Number(ps[j]));
                        ctx.fillStyle = root.draftEnabled ? theme.accent : theme.textDim;
                        ctx.fillRect(jx - 3.5, jy - 3.5, 7, 7);
                    }
                }
                ctx.fillStyle = theme.textFaint;
                ctx.font = "10px sans-serif";
                ctx.fillText("30 °C", 6, h - 5);
                ctx.fillText("100 °C", w - 52, h - 5);
                ctx.fillText("100%", 6, 14);
                ctx.strokeStyle = theme.border;
                ctx.strokeRect(0.5, 0.5, w - 1, h - 1);
            }
        }

        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 14
            rowSpacing: 6
            Repeater {
                model: 8
                delegate: RowLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text { text: "P" + (index + 1); color: theme.textDim; font.pixelSize: 10; Layout.preferredWidth: 22 }
                    AppButton {
                        text: "−"; variant: "ghost"
                        implicitWidth: 26; implicitHeight: 26
                        Layout.preferredWidth: 26; Layout.preferredHeight: 26
                        onClicked: root.setTemp(index, Number(root.draftTemps[index]) - 1)
                    }
                    Text { text: Number(root.draftTemps[index]) + " °C"; color: theme.text; font.pixelSize: 11; horizontalAlignment: Text.AlignHCenter; Layout.preferredWidth: 46 }
                    AppButton {
                        text: "+"; variant: "ghost"
                        implicitWidth: 26; implicitHeight: 26
                        Layout.preferredWidth: 26; Layout.preferredHeight: 26
                        onClicked: root.setTemp(index, Number(root.draftTemps[index]) + 1)
                    }
                    Item { Layout.preferredWidth: 4 }
                    AppButton {
                        text: "−"; variant: "ghost"
                        implicitWidth: 26; implicitHeight: 26
                        Layout.preferredWidth: 26; Layout.preferredHeight: 26
                        enabled: index !== 7
                        onClicked: root.setPct(index, Number(root.draftPcts[index]) - 5)
                    }
                    Text { text: Number(root.draftPcts[index]) + "%"; color: theme.text; font.pixelSize: 11; horizontalAlignment: Text.AlignHCenter; Layout.preferredWidth: 38 }
                    AppButton {
                        text: "+"; variant: "ghost"
                        implicitWidth: 26; implicitHeight: 26
                        Layout.preferredWidth: 26; Layout.preferredHeight: 26
                        enabled: index !== 7
                        onClicked: root.setPct(index, Number(root.draftPcts[index]) + 5)
                    }
                }
            }
        }
        Text {
            Layout.fillWidth: true
            text: "Temperaturas em ordem crescente (sem diminuir); ventoinha não pode diminuir quando a temperatura sobe. O último ponto fica sempre em 100%."
            color: theme.textFaint; font.pixelSize: 10; wrapMode: Text.Wrap
        }
    }
}
