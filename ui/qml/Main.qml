import QtQuick
import QtQuick.Controls as C
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.ApplicationWindow {
    id: root
    width: 1420
    height: 900
    minimumWidth: 1120
    minimumHeight: 720
    visible: true
    title: "TUF Control"
    color: "#08090c"

    readonly property color cBg: "#08090c"
    readonly property color cPanel: "#14161d"
    readonly property color cPanel2: "#0f1117"
    readonly property color cBorder: "#2a2f3d"
    readonly property color cAccent: "#ff2e4c"
    readonly property color cAccent2: "#ff5d73"
    readonly property color cText: "#f2f5fb"
    readonly property color cMuted: "#8d96a8"
    readonly property color cGreen: "#3ddc84"
    readonly property color cRed: "#ff4d5f"
    readonly property color cBlue: "#4cc9f0"
    readonly property color cGold: "#f5b942"
    readonly property color cPurple: "#b48cff"

    property var status: ({})
    property var modes: []
    property var audioData: ({})
    property var updates: ({})
    property var lastAction: ({ title: "", ok: true, text: "" })
    property bool busy: false
    property bool refreshing: false
    property string busyText: ""
    property string backendError: ""
    property string lastRefresh: ""
    property int currentPage: 0
    property string tradeoff: "preferEfficiency"
    property string muxTarget: ""
    property string ecoAction: "enable"
    property bool showAdvanced: false
    property string advancedResult: ""

    readonly property var gpu: status.gpu || ({})
    readonly property var mon: status.monitoring || ({})
    readonly property var wake: status.wake || ({})
    readonly property var power: status.power || ({})
    readonly property var attrs: status.asus_attrs || ({})
    readonly property var cardwire: status.cardwire || ({})
    readonly property var ecoBoot: status.eco_boot || ({})
    readonly property var policyAuto: status.policy_auto || ({})
    readonly property var brightness: status.brightness || ({})
    readonly property var gamevisual: status.gamevisual || ({})
    readonly property var audioState: status.audio || ({})
    readonly property var services: status.services || ({})
    readonly property var systemInfo: status.system || ({})
    readonly property var asusctl: status.asusctl || ({})
    readonly property var edp: gpu.edp_connectors || []
    readonly property var bat: (power.battery && power.battery.batteries && power.battery.batteries.length > 0) ? power.battery.batteries[0] : ({})
    readonly property string muxState: gpu.panel_mux || "unknown"
    readonly property string gvMode: gamevisual.gamevisual_mode || "default"
    readonly property bool effectsEnabled: audioData.effects_enabled === true
    readonly property bool ecoEnabled: root.ecoBoot.enabled === true
    readonly property bool ecoEffective: root.ecoBoot.fully_applied === true
    readonly property bool policyAutoEnabled: root.policyAuto.enabled === true
    readonly property bool driverCompatible: root.gpu.abi_ok === true
    readonly property string cwModeLower: String(cardwire.mode || "").toLowerCase()
    readonly property bool cwIntegrated: cwModeLower === "integrated"
    readonly property bool cwHybrid: cwModeLower === "hybrid"
    readonly property bool dgpuEco: String(gpu.nvidia ? gpu.nvidia.power_state : "").toLowerCase() === "d3cold"
    readonly property string profileNow: String(power.platform_profile || "").toLowerCase()

    readonly property var pages: [
        { title: "Visão geral", icon: "utilities-system-monitor", sub: "Resumo da máquina e atalhos principais" },
        { title: "GPU e MUX", icon: "video-display", sub: "Modos de GPU: Ultimate, Standard e Eco" },
        { title: "GameVisual", icon: "preferences-desktop-display", sub: "Ajustes de cor da tela para jogos e filmes" },
        { title: "Desempenho", icon: "speedometer", sub: "Perfis de energia, temperaturas e ventoinhas" },
        { title: "Áudio", icon: "audio-volume-high", sub: "Efeitos de som e microfone" },
        { title: "Bateria", icon: "battery-good", sub: "Energia, economia da GPU e brilho" },
        { title: "Sistema", icon: "computer", sub: "Informações do dispositivo e manutenção" },
        { title: "Atualizações", icon: "system-software-update", sub: "CachyOS/Arch, AUR e Flatpak" }
    ]

    // ---------- utilidades ----------
    function parse(s) {
        try { return JSON.parse(s); }
        catch (e) { return { ok: false, error: "Resposta inválida do serviço." }; }
    }
    function g(o, k, d) {
        return (o && o[k] !== undefined && o[k] !== null) ? o[k] : d;
    }
    function cap(s) {
        s = String(s || "");
        return s.length > 0 ? s.charAt(0).toUpperCase() + s.slice(1) : "";
    }
    function deviceName() {
        var m = String(g(root.systemInfo, "model", "ASUS TUF Gaming F15"));
        return m.replace(/_FX507VV$/i, "").replace(/_/g, " ");
    }
    function gpuPowerFriendly() {
        if (root.dgpuEco) return "Economia máxima (D3cold)";
        return "Ligada / disponível";
    }
    function profileLabel(p) {
        var k = String(p || "").toLowerCase();
        if (k === "quiet") return "Silencioso";
        if (k === "balanced") return "Equilibrado";
        if (k === "performance") return "Desempenho";
        return cap(p || "—");
    }
    function friendlyPreset(n) {
        var map = {
            "Dolby-Balanced": "Dolby Balanced",
            "Dolby-Detailed": "Dolby Detailed",
            "Dolby-Warm": "Dolby Warm",
            "Nothing": "Sem efeitos",
            "Mic-Noise-Cancellation": "Cancelamento de ruído",
            "Mic-DeepFilterNet": "DeepFilterNet",
            "Mic-RNNoise": "RNNoise"
        };
        return map[n] || String(n || "").replace(/[-_]/g, " ");
    }
    function friendlyError(r) {
        if (!r) return "Não foi possível concluir a operação.";
        if (r.warning) return String(r.warning);
        if (r.error) return String(r.error);
        if (r.skipped === "d3cold_preservado") return "Perfil mantido para preservar a economia da GPU; será aplicado no próximo boot.";
        return "Não foi possível concluir a operação.";
    }
    function refresh() {
        if (refreshing || busy) return;
        refreshing = true;
        var s = parse(backend.status());
        status = s;
        if (s && s.audio && s.audio.output_presets !== undefined) audioData = s.audio;
        backendError = (s && s.ok === true) ? "" : (g(s, "error", "Serviço indisponível. Inicie o TUF Control pelo atalho do aplicativo."));
        lastRefresh = new Date().toTimeString().slice(0, 5);
        refreshing = false;
    }
    function loadModes() {
        var m = parse(backend.gamevisualModes());
        if (m && m.modes) modes = m.modes;
    }
    function modeLabel(id) {
        for (var i = 0; i < modes.length; i++) if (modes[i].id === id) return modes[i].label;
        return id === "default" ? "Padrão" : id;
    }
    function modeList() {
        var out = [];
        for (var i = 0; i < modes.length; i++) if (modes[i].id !== "default") out.push(modes[i]);
        return out;
    }
    function modeBlurb(id) {
        var map = {
            "racing": "Mais contraste e cores vivas para jogos de corrida",
            "scenery": "Cores naturais e equilibradas para paisagens",
            "paisagem": "Cores naturais e equilibradas para paisagens",
            "rtsrpg": "Realça detalhes em jogos de estratégia e RPG",
            "fps": "Mais destaque em áreas escuras para jogos de tiro",
            "cinema": "Imagem mais suave e cinematográfica para filmes",
            "vivid": "Cores mais intensas e vivas",
            "eyecare-l1": "Proteção ocular suave para uso prolongado",
            "eyecare-l2": "Proteção ocular média, com menos luz azul",
            "eyecare-l4": "Proteção ocular forte para leitura noturna",
            "default": "Cores originais da tela"
        };
        return map[id] || "Ajuste de cor pré-definido para a tela";
    }
    function modeDisplay() {
        if (muxState === "dgpu") return "Ultimate";
        if (cwIntegrated || dgpuEco) return "Eco";
        return "Standard";
    }
    function gpuPowerLabel() {
        if (dgpuEco) return "Economia (D3cold)";
        if (String(gpu.nvidia ? gpu.nvidia.power_state : "") === "D0") return "Ligada";
        return g(gpu.nvidia, "power_state", "—");
    }
    function wakeTone(ok) { return ok === true ? cGreen : cRed; }
    function boolText(v) { return v === true ? "sim" : (v === false ? "não" : "—"); }
    function allFans() {
        var out = [];
        var hs = g(mon, "hwmon", []);
        for (var i = 0; i < hs.length; i++) {
            var fs = hs[i].fans || [];
            for (var j = 0; j < fs.length; j++) {
                if (String(fs[j].label || "").toLowerCase().indexOf("fan") >= 0 || fs[j].rpm > 0)
                    out.push({ label: String(fs[j].label || "Ventoinha").replace("_", " "), value: fs[j].rpm + " RPM" });
            }
        }
        return out.slice(0, 4);
    }
    function summaryTemps() {
        var out = [];
        var hs = g(mon, "hwmon", []);
        for (var i = 0; i < hs.length; i++) {
            var name = hs[i].name;
            var ts = hs[i].temps || [];
            for (var j = 0; j < ts.length; j++) {
                if (name === "coretemp" && ts[j].label === "Package id 0")
                    out.push({ label: "CPU", value: ts[j].celsius + " °C" });
                else if (name === "acpitz" && j === 0)
                    out.push({ label: "Placa", value: ts[j].celsius + " °C" });
                else if (name === "asus" && ts[j].label && ts[j].label.toLowerCase().indexOf("gpu") >= 0)
                    out.push({ label: "GPU", value: ts[j].celsius + " °C" });
            }
        }
        return out;
    }
    function tempFraction(t) {
        var m = String(t.value).match(/-?[0-9.]+/);
        if (!m) return -1;
        return Math.max(0, Math.min(1, (parseFloat(m[0]) - 30) / 65));
    }
    function bMode() { return root.muxState === "dgpu" ? "dgpu" : "igpu"; }
    function bCurrent() {
        var v = g(root.brightness, "current_pct", null);
        return (v === null || v === undefined) ? null : Number(v);
    }
    function activeAudio() { return (audioData && audioData.output_presets !== undefined) ? audioData : audioState; }
    function activeOut() { return g(root.activeAudio(), "active_output_preset", ""); }
    function activeIn() { return g(root.activeAudio(), "active_input_preset", ""); }

    // ---------- ações ----------
    function setLast(label, r) {
        var ok = r && r.ok === true;
        lastAction = { title: label, ok: ok, text: ok ? (r.warning ? String(r.warning) : "Concluído.") : friendlyError(r) };
    }
    function runHelper(label, args) {
        if (busy) return;
        busy = true; busyText = label + "...";
        var r = parse(backend.runHelper(args));
        setLast(label, r);
        busy = false; refresh();
    }
    function runProfile(p) {
        runHelper("Perfil " + profileLabel(p), ["profile", "set", p]);
    }
    function activateUltimate() {
        if (busy || muxState === "dgpu") return;
        muxTarget = "dgpu"; confirmMux.open();
    }
    function activateStandard() {
        if (busy) return;
        if (muxState === "dgpu") { muxTarget = "igpu"; confirmMux.open(); return; }
        if (cwIntegrated) { runHelper("Modo Standard", ["cardwire", "set", "hybrid"]); return; }
        refresh();
    }
    function activateEco() {
        if (busy || muxState === "dgpu") return;
        runHelper("Modo Eco", ["cardwire", "set", "integrated"]);
    }
    function doMuxSwitch() {
        var t = root.muxTarget;
        runHelper(t === "dgpu" ? "Ativar Ultimate" : "Voltar para Standard", ["mux", "switch", t]);
    }
    function runGameVisual(id) {
        if (busy) return;
        busy = true; busyText = "Aplicando " + modeLabel(id) + "...";
        var r = parse(backend.applyGameVisual(id, tradeoff));
        setLast("GameVisual — " + modeLabel(id), r);
        busy = false; refresh();
    }
    function runGameVisualRevert() {
        if (busy) return;
        busy = true; busyText = "Restaurando cores originais...";
        var r = parse(backend.revertGameVisual());
        setLast("Restaurar cores originais", r);
        busy = false; refresh();
    }
    function refreshAudio() {
        if (busy) return;
        var a = parse(backend.audio());
        if (a && a.output_presets !== undefined) audioData = a;
    }
    function loadAudioPreset(p) {
        if (busy) return;
        busy = true; busyText = "Aplicando " + friendlyPreset(p) + "...";
        var r = parse(backend.loadAudioPreset(p));
        setLast("Áudio — " + friendlyPreset(p), r);
        busy = false; refreshAudio(); refresh();
    }
    function toggleBypass() {
        if (busy) return;
        var wantBypass = effectsEnabled;
        busy = true; busyText = wantBypass ? "Ativando bypass..." : "Reativando efeitos...";
        var r = parse(backend.setAudioBypass(wantBypass));
        setLast(wantBypass ? "Bypass ativado" : "Efeitos reativados", r);
        busy = false; refreshAudio(); refresh();
    }
    function brightnessStep(delta) {
        var cur = bCurrent();
        if (cur === null) cur = 50;
        var nxt = Math.max(1, Math.min(100, Math.round(cur + delta)));
        runHelper("Brilho para " + nxt + "%", ["brightness", "set", bMode(), String(nxt), "--apply"]);
    }
    function openEcoConfirm(enable) {
        root.ecoAction = enable ? "enable" : "disable";
        confirmEco.open();
    }
    function runCheckUpdates() {
        if (busy) return;
        busy = true; busyText = "Consultando atualizações...";
        updates = parse(backend.checkUpdates());
        busy = false;
    }
    function runSelftest() {
        if (busy) return;
        busy = true; busyText = "Executando verificação completa...";
        var r = parse(backend.runHelper(["selftest"]));
        advancedResult = JSON.stringify(r, null, 2);
        setLast("Verificação completa", { ok: r.ok === true, error: r.error || "" });
        busy = false; refresh();
    }
    function openLogs() {
        var r = parse(backend.openLogs());
        setLast("Abrir logs", r);
    }

    Component.onCompleted: { loadModes(); refresh(); }

    Timer {
        interval: 12000; running: true; repeat: true
        onTriggered: if (!busy) refresh()
    }
    onCurrentPageChanged: { if (currentPage === 4) refreshAudio(); }

    // ---------- janela ----------
    RowLayout {
        anchors.fill: parent
        spacing: 0

        // ===== Barra lateral =====
        Rectangle {
            Layout.preferredWidth: 236
            Layout.fillHeight: true
            color: "#0b0c10"
            Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: "#1e222d" }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 6

                // Logo
                RowLayout {
                    Layout.fillWidth: true
                    Layout.bottomMargin: 14
                    spacing: 10
                    Rectangle {
                        width: 42; height: 42; radius: 5; color: root.cAccent
                        Text { anchors.centerIn: parent; text: "T"; color: "#ffffff"; font.pixelSize: 26; font.weight: Font.Black }
                    }
                    ColumnLayout {
                        spacing: 0
                        Text { text: "TUF CONTROL"; color: root.cText; font.pixelSize: 15; font.weight: Font.Bold; font.letterSpacing: 1.4 }
                        Text { text: "ASUS TUF Gaming F15"; color: root.cMuted; font.pixelSize: 10 }
                    }
                }

                Repeater {
                    model: root.pages
                    delegate: Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 42
                        radius: 4
                        color: root.currentPage === index ? "#1c1e28" : (navMouse.containsMouse ? "#14161d" : "transparent")
                        Rectangle {
                            visible: root.currentPage === index
                            width: 3; height: 24; radius: 1; color: root.cAccent
                            anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                        }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 13; anchors.rightMargin: 8
                            spacing: 11
                            Kirigami.Icon {
                                source: modelData.icon
                                implicitWidth: 18; implicitHeight: 18
                                color: root.currentPage === index ? root.cAccent : "#8791a6"
                            }
                            Text {
                                text: modelData.title
                                color: root.currentPage === index ? root.cText : "#aab4c6"
                                font.pixelSize: 13
                                font.weight: root.currentPage === index ? Font.DemiBold : Font.Normal
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                        }
                        MouseArea {
                            id: navMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.currentPage = index
                        }
                    }
                }

                Item { Layout.fillHeight: true }

                Rectangle { Layout.fillWidth: true; height: 1; color: "#1e222d" }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Rectangle { width: 8; height: 8; radius: 4; color: root.backendError.length === 0 ? root.cGreen : root.cRed }
                    Text {
                        text: root.backendError.length === 0 ? "Serviço conectado" : "Serviço desconectado"
                        color: root.cMuted; font.pixelSize: 10; Layout.fillWidth: true
                    }
                    Text { text: root.lastRefresh; color: "#697286"; font.pixelSize: 10 }
                }
            }
        }

        // ===== Área principal =====
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            // Cabeçalho
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 70
                color: "#0d0e13"
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: "#202430" }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 26; anchors.rightMargin: 26
                    spacing: 12
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text { text: root.pages[root.currentPage].title; color: root.cText; font.pixelSize: 21; font.weight: Font.Bold; font.letterSpacing: 0.2 }
                        Text { text: root.pages[root.currentPage].sub; color: root.cMuted; font.pixelSize: 11; elide: Text.ElideRight; Layout.fillWidth: true }
                    }
                    RowLayout {
                        spacing: 8
                        Pill { label: root.power.on_ac === true ? "NA TOMADA" : "BATERIA"; tone: root.power.on_ac === true ? root.cGreen : root.cGold }
                        Pill { label: "PERFIL: " + root.profileLabel(root.profileNow); tone: root.cAccent2 }
                        Pill { label: "GPU: " + root.modeDisplay(); tone: root.cBlue }
                        AppButton { text: "Atualizar"; glyph: "↻"; variant: "ghost"; enabled: !root.busy; onClicked: root.refresh() }
                    }
                }
            }

            // Faixa de erro
            Rectangle {
                visible: root.backendError.length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: visible ? 36 : 0
                color: "#3a1219"
                Text {
                    anchors.fill: parent; anchors.leftMargin: 26; anchors.rightMargin: 26
                    verticalAlignment: Text.AlignVCenter
                    text: "⚠ " + root.backendError
                    color: "#ffb8c1"; font.pixelSize: 12; elide: Text.ElideRight
                }
            }

            // Faixa de operação
            Rectangle {
                visible: root.busy || root.lastAction.title.length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: visible ? 32 : 0
                color: root.busy ? "#161c2a" : (root.lastAction.ok ? "#10231b" : "#2a1217")
                Text {
                    anchors.fill: parent; anchors.leftMargin: 26; anchors.rightMargin: 26
                    verticalAlignment: Text.AlignVCenter
                    text: root.busy ? ("⏳ " + root.busyText) : (root.lastAction.title + " — " + root.lastAction.text)
                    color: root.busy ? "#cfe0ff" : (root.lastAction.ok ? "#9ff0c8" : "#ffc2ca")
                    font.pixelSize: 12; elide: Text.ElideRight
                }
            }

            // Conteúdo
            StackLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                currentIndex: root.currentPage

                // ================= 0: VISÃO GERAL =================
                C.ScrollView {
                    id: page0; clip: true; contentWidth: availableWidth
                    C.ScrollBar.vertical.policy: C.ScrollBar.AsNeeded
                    ColumnLayout {
                        width: page0.availableWidth - 52; x: 26; y: 20; spacing: 16

                        // Hero
                        Rectangle {
                            Layout.fillWidth: true; Layout.preferredHeight: 152; radius: 6
                            color: "#151720"; border.color: "#2a2f3d"; border.width: 1
                            Rectangle { anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom; width: 4; color: root.cAccent }
                            RowLayout {
                                anchors.fill: parent; anchors.margins: 22; spacing: 20
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 4
                                    Text { text: "ASUS TUF GAMING F15"; color: root.cAccent2; font.pixelSize: 11; font.weight: Font.Bold; font.letterSpacing: 1.6 }
                                    Text { text: root.deviceName(); color: root.cText; font.pixelSize: 25; font.weight: Font.Bold }
                                    Text {
                                        text: "Modo de GPU: " + root.modeDisplay() + "   •   Perfil: " + root.profileLabel(root.profileNow) +
                                              "   •   " + (root.power.on_ac === true ? "Conectado à tomada" : "Na bateria (" + g(root.bat, "capacity", "—") + "%)")
                                        color: root.cMuted; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                                    }
                                    RowLayout {
                                        spacing: 8; Layout.topMargin: 6
                                        AppButton { text: "GPU e MUX"; variant: "primary"; onClicked: root.currentPage = 1 }
                                        AppButton { text: "GameVisual"; variant: "ghost"; onClicked: root.currentPage = 2 }
                                        AppButton { text: "Bateria"; variant: "ghost"; onClicked: root.currentPage = 5 }
                                    }
                                }
                                Rectangle {
                                    Layout.preferredWidth: 150; Layout.preferredHeight: 100; radius: 6
                                    color: "#10121a"; border.color: "#303649"; border.width: 1
                                    ColumnLayout {
                                        anchors.centerIn: parent; spacing: 2
                                        Text { text: g(root.bat, "capacity", "—") + "%"; color: root.cText; font.pixelSize: 28; font.weight: Font.Black; Layout.alignment: Qt.AlignHCenter }
                                        Text { text: root.power.on_ac === true ? "Carregando / tomada" : "Bateria"; color: root.cMuted; font.pixelSize: 10; Layout.alignment: Qt.AlignHCenter }
                                    }
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true; spacing: 16
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Modo de GPU"; subtitle: "Painel e RTX 4060"; icon: "video-display"; accent: root.cAccent
                                Text { text: root.modeDisplay(); color: root.cText; font.pixelSize: 23; font.weight: Font.Bold }
                                Text {
                                    text: root.muxState === "dgpu" ? "Painel conectado direto na RTX 4060 (máximo desempenho)." :
                                          root.cwIntegrated ? "RTX 4060 bloqueada para economizar energia." :
                                          "Painel na Intel com a RTX 4060 disponível sob demanda."
                                    color: root.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                                AppButton { text: "Gerenciar GPU"; variant: "ghost"; onClicked: root.currentPage = 1 }
                            }
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "GameVisual"; subtitle: "Cores da tela"; icon: "preferences-desktop-display"; accent: root.cGold
                                Text { text: root.modeLabel(root.gvMode); color: root.cText; font.pixelSize: 23; font.weight: Font.Bold }
                                Text { text: "Perfil de cor aplicado à tela. Escolha jogos, filmes ou proteção ocular."; color: root.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true }
                                AppButton { text: "Abrir GameVisual"; variant: "ghost"; onClicked: root.currentPage = 2 }
                            }
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Áudio"; subtitle: "Alto-falantes e microfone"; icon: "audio-volume-high"; accent: root.cPurple
                                Text { text: g(root.activeAudio(), "running", false) ? (root.effectsEnabled ? "Efeitos ativos" : "Bypass ativo") : "Easy Effects parado"; color: root.cText; font.pixelSize: 19; font.weight: Font.Bold }
                                Text {
                                    text: "Saída: " + (root.activeOut() ? root.friendlyPreset(root.activeOut()) : "—") + "\nMicrofone: " + (root.activeIn() ? root.friendlyPreset(root.activeIn()) : "—")
                                    color: root.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                                AppButton { text: "Abrir áudio"; variant: "ghost"; onClicked: root.currentPage = 4 }
                            }
                        }

                        Card {
                            Layout.fillWidth: true
                            title: "Temperaturas e ventoinhas"; subtitle: "Leituras em tempo real"; icon: "speedometer"; accent: root.cBlue
                            RowLayout {
                                Layout.fillWidth: true; spacing: 28
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 6
                                    Repeater {
                                        model: root.summaryTemps()
                                        delegate: MetricRow { Layout.fillWidth: true; label: modelData.label; value: modelData.value; fraction: root.tempFraction(modelData); tone: root.cBlue }
                                    }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 8
                                    Repeater {
                                        model: root.allFans()
                                        delegate: RowLayout {
                                            Layout.fillWidth: true
                                            Text { text: modelData.label; color: root.cMuted; font.pixelSize: 12; Layout.fillWidth: true }
                                            Text { text: modelData.value; color: root.cText; font.pixelSize: 14; font.weight: Font.DemiBold }
                                        }
                                    }
                                    MetricRow { Layout.fillWidth: true; label: "Memória"; value: g(root.mon, "mem_used_pct", 0) + "%"; fraction: g(root.mon, "mem_used_pct", 0) / 100; tone: root.cPurple }
                                }
                            }
                        }

                        Card {
                            Layout.fillWidth: true
                            title: "Suspensão e economia"; subtitle: "Resumo de bateria e suspensão"; icon: "battery-good"; accent: root.cGreen
                            RowLayout {
                                Layout.fillWidth: true; spacing: 10
                                Pill { label: "RTX 4060: " + root.gpuPowerLabel(); tone: root.dgpuEco ? root.cGreen : root.cGold }
                                Pill { label: "Eco no boot: " + (root.ecoEnabled ? "ativado" : "desligado"); tone: root.ecoEnabled ? root.cGreen : "#7d879b" }
                                Pill { label: "Política automática: " + (root.policyAutoEnabled ? "ativada" : "desligada"); tone: root.policyAutoEnabled ? root.cGreen : "#7d879b" }
                                Pill { label: "Suspensão/wake: " + (root.wake.ok === true ? "OK" : "verificar"); tone: root.wake.ok === true ? root.cGreen : root.cGold }
                            }
                        }
                    }
                }

                // ================= 1: GPU E MUX =================
                C.ScrollView {
                    id: page1; clip: true; contentWidth: availableWidth
                    C.ScrollBar.vertical.policy: C.ScrollBar.AsNeeded
                    ColumnLayout {
                        width: page1.availableWidth - 52; x: 26; y: 20; spacing: 16

                        RowLayout {
                            Layout.fillWidth: true
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 2
                                Text { text: "Modos de GPU"; color: root.cText; font.pixelSize: 20; font.weight: Font.Bold }
                                Text { text: "Escolha como o painel e a placa de vídeo RTX 4060 trabalham. O modo ativo fica destacado."; color: root.cMuted; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true }
                            }
                            Pill { label: "Painel: " + (root.muxState === "dgpu" ? "RTX 4060" : "Intel"); tone: root.muxState === "dgpu" ? root.cAccent : root.cBlue }
                            Pill { label: "RTX 4060: " + root.gpuPowerLabel(); tone: root.dgpuEco ? root.cGreen : root.cGold }
                        }

                        RowLayout {
                            Layout.fillWidth: true; spacing: 14
                            ModeTile {
                                Layout.fillWidth: true
                                title: "Ultimate"
                                subtitle: "Painel ligado direto na RTX 4060"
                                icon: "video-display"
                                accent: root.cAccent
                                active: root.muxState === "dgpu"
                                bullets: ["Máximo desempenho gráfico", "Painel controlado pela NVIDIA", "Troca ao vivo com a sessão aberta"]
                                buttonText: root.muxState === "dgpu" ? "Modo ativo" : "Ativar Ultimate"
                                buttonEnabled: !root.busy && root.muxState !== "dgpu"
                                onClicked: root.activateUltimate()
                            }
                            ModeTile {
                                Layout.fillWidth: true
                                title: "Standard"
                                subtitle: "Painel na Intel; RTX 4060 sob demanda"
                                icon: "computer"
                                accent: root.cBlue
                                active: root.muxState !== "dgpu" && !root.cwIntegrated && !root.dgpuEco
                                bullets: ["Equilíbrio para o uso diário", "RTX disponível para jogos e apps", "Painel de volta para a Intel"]
                                buttonText: root.muxState === "dgpu" ? "Voltar para Standard" : (root.cwIntegrated ? "Liberar RTX 4060" : "Modo ativo")
                                buttonEnabled: !root.busy && (root.muxState === "dgpu" || root.cwIntegrated)
                                onClicked: root.activateStandard()
                            }
                            ModeTile {
                                Layout.fillWidth: true
                                title: "Eco"
                                subtitle: "Bloqueia a RTX 4060 para poupar bateria"
                                icon: "battery-good"
                                accent: root.cGreen
                                active: root.muxState !== "dgpu" && (root.cwIntegrated || root.dgpuEco)
                                bullets: ["Impede novos usos da RTX 4060", "Economia máxima com Eco no boot", "Ideal para usar na bateria"]
                                buttonText: root.muxState === "dgpu" ? "Indisponível no Ultimate" : (root.cwIntegrated ? "Modo ativo" : "Ativar Eco")
                                buttonEnabled: !root.busy && root.muxState !== "dgpu" && !root.cwIntegrated
                                onClicked: root.activateEco()
                            }
                        }

                        // Estado atual + troca ao vivo
                        RowLayout {
                            Layout.fillWidth: true; spacing: 16
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Painel interno"; subtitle: "Onde a tela está conectada agora"; icon: "video-display"; accent: root.cBlue
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 12
                                    Rectangle {
                                        Layout.fillWidth: true; Layout.preferredHeight: 92; radius: 5
                                        color: root.muxState === "igpu" ? "#12251c" : "#10121a"
                                        border.color: root.muxState === "igpu" ? root.cGreen : "#2a2f3d"; border.width: root.muxState === "igpu" ? 2 : 1
                                        ColumnLayout {
                                            anchors.centerIn: parent; spacing: 2
                                            Kirigami.Icon { source: "computer"; implicitWidth: 22; implicitHeight: 22; color: root.muxState === "igpu" ? root.cGreen : "#8d96a8"; Layout.alignment: Qt.AlignHCenter }
                                            Text { text: "Intel UHD"; color: root.cText; font.pixelSize: 14; font.weight: Font.DemiBold; Layout.alignment: Qt.AlignHCenter }
                                            Text { text: root.muxState === "igpu" ? "Conectada" : "Em espera"; color: root.cMuted; font.pixelSize: 10; Layout.alignment: Qt.AlignHCenter }
                                        }
                                    }
                                    Text { text: "⇄"; color: root.cAccent; font.pixelSize: 24 }
                                    Rectangle {
                                        Layout.fillWidth: true; Layout.preferredHeight: 92; radius: 5
                                        color: root.muxState === "dgpu" ? "#2a1219" : "#10121a"
                                        border.color: root.muxState === "dgpu" ? root.cAccent : "#2a2f3d"; border.width: root.muxState === "dgpu" ? 2 : 1
                                        ColumnLayout {
                                            anchors.centerIn: parent; spacing: 2
                                            Kirigami.Icon { source: "video-display"; implicitWidth: 22; implicitHeight: 22; color: root.muxState === "dgpu" ? root.cAccent : "#8d96a8"; Layout.alignment: Qt.AlignHCenter }
                                            Text { text: "RTX 4060"; color: root.cText; font.pixelSize: 14; font.weight: Font.DemiBold; Layout.alignment: Qt.AlignHCenter }
                                            Text { text: root.muxState === "dgpu" ? "Conectada" : "Em espera"; color: root.cMuted; font.pixelSize: 10; Layout.alignment: Qt.AlignHCenter }
                                        }
                                    }
                                }
                                Text {
                                    text: "A troca ao vivo move o painel sem fechar a sessão; a tela pisca por 1 a 2 segundos. Salve seu trabalho antes. Não suspenda o notebook com o painel na RTX 4060."
                                    color: root.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 8
                                    AppButton { text: "Mover painel para RTX 4060"; variant: "danger"; enabled: !root.busy && root.muxState !== "dgpu"; onClicked: root.activateUltimate() }
                                    AppButton { text: "Mover painel para Intel"; variant: "ghost"; enabled: !root.busy && root.muxState === "dgpu"; onClicked: root.activateStandard() }
                                }
                            }
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Economia da RTX 4060"; subtitle: "Consumo e bloqueio"; icon: "battery-good"; accent: root.cGreen
                                MetricRow { Layout.fillWidth: true; label: "Estado da placa"; value: root.gpuPowerLabel(); tone: root.dgpuEco ? root.cGreen : root.cGold }
                                MetricRow { Layout.fillWidth: true; label: "Bloqueio de novos usos"; value: root.cwIntegrated ? "Ativado (Eco)" : (root.cwHybrid ? "Desativado (Standard)" : "Cardwire parado"); tone: root.cwIntegrated ? root.cGreen : "#8791a6" }
                                MetricRow { Layout.fillWidth: true; label: "Consumo"; value: root.gpuPowerFriendly(); tone: root.dgpuEco ? root.cGreen : root.cGold }
                                Text {
                                    text: "Para a RTX 4060 economizar de verdade, ative o Eco no boot e reinicie. Sem reiniciar, o bloqueio evita novos usos, mas a placa pode continuar ligada."
                                    color: root.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 8
                                    AppButton {
                                        text: root.ecoEnabled ? "Desativar Eco no boot" : "Ativar Eco no boot"
                                        variant: root.ecoEnabled ? "ghost" : "primary"
                                        enabled: !root.busy
                                        onClicked: root.openEcoConfirm(!root.ecoEnabled)
                                    }
                                }
                            }
                        }

                        // Ações rápidas
                        Card {
                            Layout.fillWidth: true
                            title: "Ações rápidas"; subtitle: "Aplicar perfil de energia ou sincronizar estado"; icon: "system-run"; accent: root.cAccent
                            RowLayout {
                                Layout.fillWidth: true; spacing: 8
                                AppButton { text: "Aplicar modo otimizado"; variant: "primary"; enabled: !root.busy; onClicked: root.runHelper("Modo otimizado", ["policy", "--execute"]) }
                                AppButton { text: "Perfil Silencioso"; variant: "ghost"; enabled: !root.busy; onClicked: root.runProfile("Quiet") }
                                AppButton { text: "Perfil Equilibrado"; variant: "ghost"; enabled: !root.busy; onClicked: root.runProfile("Balanced") }
                                AppButton { text: "Perfil Desempenho"; variant: "ghost"; enabled: !root.busy; onClicked: root.runProfile("Performance") }
                                AppButton { text: "Sincronizar"; glyph: "↻"; variant: "quiet"; enabled: !root.busy; onClicked: root.refresh() }
                            }
                            Text {
                                text: "O modo otimizado usa o perfil Silencioso e bloqueia a RTX 4060 na bateria; na tomada usa Desempenho e libera a placa."
                                color: root.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                            }
                        }
                    }
                }

                // ================= 2: GAMEVISUAL =================
                C.ScrollView {
                    id: page2; clip: true; contentWidth: availableWidth
                    C.ScrollBar.vertical.policy: C.ScrollBar.AsNeeded
                    ColumnLayout {
                        width: page2.availableWidth - 52; x: 26; y: 20; spacing: 16
                        Card {
                            Layout.fillWidth: true
                            title: "GameVisual"; subtitle: "Perfis de cor prontos para jogos, filmes e leitura"; icon: "preferences-desktop-display"; accent: root.cGold
                            RowLayout {
                                Layout.fillWidth: true; spacing: 10
                                Text { text: "Modo atual: " + root.modeLabel(root.gvMode); color: root.cText; font.pixelSize: 19; font.weight: Font.Bold; Layout.fillWidth: true }
                                AppButton { text: "Restaurar cores originais"; variant: "ghost"; enabled: !root.busy && root.gvMode !== "default"; onClicked: root.runGameVisualRevert() }
                            }
                            Text {
                                text: "Os perfis ajustam a cor da tela sem alterar a configuração do Windows ou do firmware. Aplicar um modo é reversível a qualquer momento."
                                color: root.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                            }
                        }
                        GridLayout {
                            Layout.fillWidth: true; columns: 3; columnSpacing: 14; rowSpacing: 14
                            Repeater {
                                model: root.modeList()
                                delegate: Rectangle {
                                    Layout.fillWidth: true; implicitHeight: 214; radius: 6
                                    color: root.gvMode === modelData.id ? "#1b1d27" : "#14161d"
                                    border.color: root.gvMode === modelData.id ? root.cAccent : "#2a2f3d"
                                    border.width: root.gvMode === modelData.id ? 2 : 1
                                    ColumnLayout {
                                        anchors.fill: parent; anchors.margins: 14; spacing: 7
                                        RowLayout {
                                            Layout.fillWidth: true
                                            Text { text: modelData.label; color: root.cText; font.pixelSize: 16; font.weight: Font.Bold; Layout.fillWidth: true }
                                            Pill { visible: root.gvMode === modelData.id; label: "ATIVO"; tone: root.cAccent }
                                        }
                                        Text { text: root.modeBlurb(modelData.id); color: "#aab4c6"; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true; lineHeight: 1.25; Layout.fillHeight: true }
                                        Curve { id: cv; Layout.fillWidth: true; Layout.preferredHeight: 64; profileData: null }
                                        AppButton {
                                            Layout.fillWidth: true
                                            text: root.gvMode === modelData.id ? "Reaplicar" : "Aplicar"
                                            variant: root.gvMode === modelData.id ? "ghost" : "primary"
                                            enabled: !root.busy
                                            onClicked: root.runGameVisual(modelData.id)
                                        }
                                    }
                                    Component.onCompleted: {
                                        var p = root.parse(backend.gamevisualProfile(modelData.id));
                                        if (p && p.r) cv.profileData = p;
                                    }
                                }
                            }
                        }
                    }
                }

                // ================= 3: DESEMPENHO =================
                C.ScrollView {
                    id: page3; clip: true; contentWidth: availableWidth
                    C.ScrollBar.vertical.policy: C.ScrollBar.AsNeeded
                    ColumnLayout {
                        width: page3.availableWidth - 52; x: 26; y: 20; spacing: 16

                        Card {
                            Layout.fillWidth: true
                            title: "Perfis de energia"; subtitle: "Escolha o equilíbrio entre silêncio, desempenho e consumo"; icon: "speedometer"; accent: root.cAccent
                            RowLayout {
                                Layout.fillWidth: true; spacing: 8
                                Pill { label: "Perfil ativo: " + root.profileLabel(root.profileNow); tone: root.cAccent2 }
                                Pill { label: root.power.on_ac === true ? "Na tomada" : "Na bateria"; tone: root.power.on_ac === true ? root.cGreen : root.cGold }
                            }
                            RowLayout {
                                Layout.fillWidth: true; spacing: 14
                                ModeTile {
                                    Layout.fillWidth: true; implicitHeight: 230
                                    title: "Silencioso"; subtitle: "Menos ruído e consumo"; icon: "audio-volume-low"; accent: root.cGreen
                                    active: root.profileNow === "quiet"
                                    bullets: ["Ventoinhas mais suaves", "Ideal para bateria e escritório", "Limita o consumo de energia"]
                                    buttonText: "Usar Silencioso"; buttonEnabled: !root.busy && root.profileNow !== "quiet"
                                    onClicked: root.runProfile("Quiet")
                                }
                                ModeTile {
                                    Layout.fillWidth: true; implicitHeight: 230
                                    title: "Equilibrado"; subtitle: "Uso diário"; icon: "speedometer"; accent: root.cBlue
                                    active: root.profileNow === "balanced"
                                    bullets: ["Equilíbrio entre ruído e desempenho", "Bom para navegar e trabalhar", "Perfil padrão recomendado"]
                                    buttonText: "Usar Equilibrado"; buttonEnabled: !root.busy && root.profileNow !== "balanced"
                                    onClicked: root.runProfile("Balanced")
                                }
                                ModeTile {
                                    Layout.fillWidth: true; implicitHeight: 230
                                    title: "Desempenho"; subtitle: "Máxima potência"; icon: "media-playback-start"; accent: root.cAccent
                                    active: root.profileNow === "performance"
                                    bullets: ["Ventoinhas mais fortes", "Melhor para jogos e criação", "Maior consumo de bateria"]
                                    buttonText: "Usar Desempenho"; buttonEnabled: !root.busy && root.profileNow !== "performance"
                                    onClicked: root.runProfile("Performance")
                                }
                            }
                            Text {
                                text: "Os perfis são aplicados pelo sistema ASUS (asusd). Alterar o perfil também ajusta o comportamento das ventoinhas e da energia."
                                color: root.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true; spacing: 16
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Temperaturas"; subtitle: "Leituras atuais"; icon: "speedometer"; accent: root.cBlue
                                Repeater {
                                    model: root.summaryTemps()
                                    delegate: MetricRow { Layout.fillWidth: true; label: modelData.label; value: modelData.value; fraction: root.tempFraction(modelData); tone: root.cBlue }
                                }
                            }
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Ventoinhas"; subtitle: "Rotação atual"; icon: "system-run"; accent: root.cGold
                                Repeater {
                                    model: root.allFans()
                                    delegate: RowLayout {
                                        Layout.fillWidth: true
                                        Text { text: modelData.label; color: root.cMuted; font.pixelSize: 12; Layout.fillWidth: true }
                                        Text { text: modelData.value; color: root.cText; font.pixelSize: 14; font.weight: Font.DemiBold }
                                    }
                                }
                                Text { visible: root.allFans().length === 0; text: "Nenhuma ventoinha detectada."; color: root.cMuted; font.pixelSize: 11 }
                            }
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Modo automático"; subtitle: "Perfil conforme a fonte de energia"; icon: "system-run"; accent: root.cGreen
                                Pill { label: "Na tomada: Desempenho"; tone: root.cAccent2 }
                                Pill { label: "Na bateria: Silencioso"; tone: root.cGreen }
                                Text {
                                    text: "A política otimizada ajusta automaticamente o perfil de energia e o uso da GPU quando você conecta ou desconecta o carregador."
                                    color: root.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                                AppButton { text: "Abrir Bateria"; variant: "ghost"; onClicked: root.currentPage = 5 }
                            }
                        }
                    }
                }

                // ================= 4: ÁUDIO =================
                C.ScrollView {
                    id: page4; clip: true; contentWidth: availableWidth
                    C.ScrollBar.vertical.policy: C.ScrollBar.AsNeeded
                    ColumnLayout {
                        width: page4.availableWidth - 52; x: 26; y: 20; spacing: 16

                        Card {
                            Layout.fillWidth: true
                            title: "Easy Effects"; subtitle: "Efeitos de som do notebook"; icon: "audio-volume-high"; accent: root.cPurple
                            RowLayout {
                                Layout.fillWidth: true; spacing: 12
                                Text {
                                    text: !g(root.activeAudio(), "running", false) ? "Easy Effects está parado" : (root.effectsEnabled ? "Efeitos ativos" : "Bypass ativado")
                                    color: root.effectsEnabled ? root.cGreen : (g(root.activeAudio(), "running", false) ? root.cGold : root.cMuted)
                                    font.pixelSize: 19; font.weight: Font.Bold; Layout.fillWidth: true
                                }
                                Pill { label: g(root.activeAudio(), "running", false) ? "ATIVO" : "PARADO"; tone: g(root.activeAudio(), "running", false) ? root.cGreen : "#7d879b" }
                                AppButton {
                                    text: root.effectsEnabled ? "Ativar bypass" : "Reativar efeitos"
                                    variant: root.effectsEnabled ? "ghost" : "primary"
                                    enabled: !root.busy && g(root.activeAudio(), "running", false)
                                    onClicked: root.toggleBypass()
                                }
                                AppButton { text: "Atualizar"; variant: "quiet"; enabled: !root.busy; onClicked: root.refreshAudio() }
                            }
                            Text {
                                text: "Alto-falantes: " + (root.activeOut() ? root.friendlyPreset(root.activeOut()) : "—") +
                                      "   •   Microfone: " + (root.activeIn() ? root.friendlyPreset(root.activeIn()) : "—")
                                color: root.cMuted; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true; spacing: 16
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Alto-falantes"; subtitle: "Presets de som para músicas, filmes e jogos"; accent: root.cPurple
                                Flow {
                                    Layout.fillWidth: true; spacing: 8
                                    Repeater {
                                        model: g(root.activeAudio(), "output_presets", [])
                                        delegate: AppButton {
                                            text: root.friendlyPreset(modelData)
                                            variant: root.activeOut() === modelData ? "primary" : "ghost"
                                            enabled: !root.busy && root.activeAudio().output_presets !== undefined
                                            onClicked: root.loadAudioPreset(modelData)
                                        }
                                    }
                                }
                                Text {
                                    text: "O preset escolhido é aplicado aos alto-falantes internos e fica salvo para o próximo uso."
                                    color: root.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                            }
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Microfone"; subtitle: "Redução de ruído para chamadas e gravações"; accent: root.cBlue
                                Flow {
                                    Layout.fillWidth: true; spacing: 8
                                    Repeater {
                                        model: g(root.activeAudio(), "input_presets", [])
                                        delegate: AppButton {
                                            text: root.friendlyPreset(modelData)
                                            variant: root.activeIn() === modelData ? "primary" : "ghost"
                                            enabled: !root.busy && root.activeAudio().output_presets !== undefined
                                            onClicked: root.loadAudioPreset(modelData)
                                        }
                                    }
                                }
                                Text {
                                    text: "Escolha um preset para reduzir ruídos do ambiente durante chamadas, reuniões e gravações."
                                    color: root.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                            }
                        }
                    }
                }

                // ================= 5: BATERIA =================
                C.ScrollView {
                    id: page5; clip: true; contentWidth: availableWidth
                    C.ScrollBar.vertical.policy: C.ScrollBar.AsNeeded
                    ColumnLayout {
                        width: page5.availableWidth - 52; x: 26; y: 20; spacing: 16

                        RowLayout {
                            Layout.fillWidth: true; spacing: 16
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Bateria"; subtitle: g(root.bat, "name", "BAT0") + " • " + g(root.bat, "status", ""); icon: "battery-good"; accent: root.cGreen
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: g(root.bat, "capacity", "—") + "%"; color: root.cText; font.pixelSize: 46; font.weight: Font.Black }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Pill { label: root.power.on_ac === true ? "CONECTADO À TOMADA" : "NA BATERIA"; tone: root.power.on_ac === true ? root.cGreen : root.cGold }
                                        Text {
                                            text: root.power.on_ac === true ? "O notebook está usando energia da tomada." : "O notebook está usando a bateria."
                                            color: root.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                                        }
                                    }
                                }
                            }
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Economia da RTX 4060"; subtitle: "Consumo da placa de vídeo"; icon: "video-display"; accent: root.cBlue
                                Text { text: root.gpuPowerLabel(); color: root.dgpuEco ? root.cGreen : root.cGold; font.pixelSize: 22; font.weight: Font.Bold }
                                Text {
                                    text: root.dgpuEco ? "A RTX 4060 está em modo de economia máxima." :
                                          "A RTX 4060 ainda pode estar consumindo energia. Para economizar ao máximo, ative o Eco no boot e reinicie."
                                    color: root.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                                Pill { label: root.cwIntegrated ? "MODO ECONÔMICO ATIVO" : "RTX LIBERADA"; tone: root.cwIntegrated ? root.cGreen : "#7d879b" }
                            }
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Brilho da tela"; subtitle: "Ajuste rápido"; icon: "brightness-high"; accent: root.cGold
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 10
                                    AppButton { text: "−"; variant: "ghost"; enabled: !root.busy; onClicked: root.brightnessStep(-10) }
                                    Text { text: (root.bCurrent() !== null ? root.bCurrent() : "—") + "%"; color: root.cText; font.pixelSize: 26; font.weight: Font.Bold; Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter }
                                    AppButton { text: "+"; variant: "ghost"; enabled: !root.busy; onClicked: root.brightnessStep(10) }
                                }
                                Text { text: "O brilho é salvo separadamente para cada modo de GPU."; color: root.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true; spacing: 16
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Modo otimizado"; subtitle: "Equilibra desempenho e bateria automaticamente"; icon: "system-run"; accent: root.cAccent
                                Text {
                                    text: "Na bateria: perfil Silencioso e RTX 4060 bloqueada.\nNa tomada: perfil Desempenho e RTX 4060 liberada."
                                    color: root.cMuted; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true; lineHeight: 1.3
                                }
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 8
                                    AppButton { text: "Aplicar modo otimizado"; variant: "primary"; enabled: !root.busy; onClicked: root.runHelper("Modo otimizado", ["policy", "--execute"]) }
                                    Pill { label: "Automático: " + (root.policyAutoEnabled ? "ativado" : "desligado"); tone: root.policyAutoEnabled ? root.cGreen : "#7d879b" }
                                }
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 8
                                    AppButton { text: "Ativar automático"; variant: "ghost"; enabled: !root.busy && !root.policyAutoEnabled; onClicked: root.runHelper("Ativar modo automático", ["policy", "auto", "enable"]) }
                                    AppButton { text: "Desativar automático"; variant: "quiet"; enabled: !root.busy && root.policyAutoEnabled; onClicked: root.runHelper("Desativar modo automático", ["policy", "auto", "disable"]) }
                                }
                                Text {
                                    text: "O modo automático observa a entrada do carregador e aplica o modo otimizado alguns segundos depois de conectar ou desconectar."
                                    color: root.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                            }
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Eco no boot"; subtitle: "Economia máxima desde o início"; icon: "battery-good"; accent: root.cGreen
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 10
                                    Pill { label: root.ecoEnabled ? "ECONÔMICO: ATIVO" : "ECONÔMICO: DESLIGADO"; tone: root.ecoEnabled ? root.cGreen : "#7d879b" }
                                    Pill { label: "Aplicado: " + (root.ecoEffective ? "sim" : "não"); tone: root.ecoEffective ? root.cGreen : root.cGold }
                                }
                                Text {
                                    text: "Com o Eco no boot, o notebook inicia já com a RTX 4060 bloqueada e em economia máxima, ideal para usar somente na bateria. É necessário reiniciar para aplicar."
                                    color: root.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 8
                                    AppButton {
                                        text: root.ecoEnabled ? "Desativar Eco no boot" : "Ativar Eco no boot"
                                        variant: root.ecoEnabled ? "ghost" : "primary"
                                        enabled: !root.busy
                                        onClicked: root.openEcoConfirm(!root.ecoEnabled)
                                    }
                                }
                            }
                        }
                    }
                }

                // ================= 6: SISTEMA =================
                C.ScrollView {
                    id: page6; clip: true; contentWidth: availableWidth
                    C.ScrollBar.vertical.policy: C.ScrollBar.AsNeeded
                    ColumnLayout {
                        width: page6.availableWidth - 52; x: 26; y: 20; spacing: 16

                        RowLayout {
                            Layout.fillWidth: true; spacing: 16
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Dispositivo"; subtitle: "Informações do notebook"; icon: "computer"; accent: root.cBlue
                                MetricRow { Layout.fillWidth: true; label: "Modelo"; value: root.deviceName() }
                                MetricRow { Layout.fillWidth: true; label: "BIOS"; value: g(root.systemInfo, "bios", "—") }
                                MetricRow { Layout.fillWidth: true; label: "Sistema"; value: "CachyOS / Linux" }
                                MetricRow { Layout.fillWidth: true; label: "Driver de vídeo"; value: root.driverCompatible ? "Compatível" : "Verificar" }
                            }
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Suspensão e retorno"; subtitle: "Configuração de economia e despertar"; icon: "system-run"; accent: root.cGreen
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 8
                                    Pill { label: "Suspensão: " + (g(root.wake.checks, "s2idle_selected", false) ? "OK" : "verificar"); tone: root.wakeTone(g(root.wake.checks, "s2idle_selected", false)) }
                                    Pill { label: "Tampa: " + (g(root.wake.checks, "lid0_wakeup_enabled", false) ? "OK" : "verificar"); tone: root.wakeTone(g(root.wake.checks, "lid0_wakeup_enabled", false)) }
                                    Pill { label: "RTC: " + (g(root.wake.checks, "rtc_wakeup_enabled", false) ? "OK" : "verificar"); tone: root.wakeTone(g(root.wake.checks, "rtc_wakeup_enabled", false)) }
                                }
                                Text {
                                    text: "As configurações de suspensão e despertar estão " + (root.wake.ok === true ? "corretas para o uso diário." : "com pendências; use a verificação completa abaixo.")
                                    color: root.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                                Text {
                                    text: "Dica: reinicie o notebook antes de suspender se tiver acabado de usar o painel na RTX 4060."
                                    color: root.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                            }
                        }

                        Card {
                            Layout.fillWidth: true
                            title: "Manutenção e suporte"; subtitle: "Verificação completa e ferramentas de diagnóstico"; icon: "system-run"; accent: root.cAccent
                            Text {
                                text: "A verificação completa confere driver, permissões, sensores, áudio e configurações do sistema. Pode levar alguns segundos e pedirá sua senha de administrador."
                                color: root.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                            }
                            RowLayout {
                                Layout.fillWidth: true; spacing: 8
                                AppButton { text: "Verificação completa"; variant: "primary"; enabled: !root.busy; onClicked: root.runSelftest() }
                                AppButton { text: "Abrir logs"; variant: "ghost"; enabled: !root.busy; onClicked: root.openLogs() }
                                AppButton { text: root.showAdvanced ? "Ocultar avançado" : "Mostrar avançado"; variant: "quiet"; onClicked: root.showAdvanced = !root.showAdvanced }
                            }
                        }

                        Card {
                            visible: root.showAdvanced
                            Layout.fillWidth: true
                            title: "Avançado"; subtitle: "Informações técnicas e diagnóstico"; accent: "#7d879b"
                            Text {
                                text: "Use apenas se precisar de suporte técnico. Estas informações não são necessárias para o uso normal."
                                color: root.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                            }
                            RowLayout {
                                Layout.fillWidth: true; spacing: 10
                                Pill { label: "Painel: " + root.muxState; tone: root.cBlue }
                                Pill { label: "Cardwire: " + (root.cardwire.available === true ? g(root.cardwire, "mode", "?") : "parado"); tone: root.cardwire.available === true ? root.cGreen : "#7d879b" }
                                Pill { label: "Módulo MUX: " + (g(root.gpu, "module_loaded", false) ? "carregado" : "descarregado"); tone: "#7d879b" }
                                Pill { label: "Atributos: ppt " + g(root.attrs, "ppt_pl1_spl", "?") + "/" + g(root.attrs, "ppt_pl2_sppt", "?") + " W"; tone: "#7d879b" }
                                Pill { label: "PPD: " + cap(g(root.power, "ppd_profile", "—")); tone: "#7d879b" }
                                Pill { label: "asusd: " + g(root.services, "asusd", "—"); tone: "#7d879b" }
                                Pill { label: "cardwired: " + g(root.services, "cardwired", "—"); tone: "#7d879b" }
                            }
                            Rectangle {
                                visible: root.advancedResult.length > 0
                                Layout.fillWidth: true
                                Layout.preferredHeight: Math.min(260, 28 + advText.implicitHeight)
                                color: "#0c0e13"; radius: 4; border.color: root.cBorder; border.width: 1
                                C.ScrollView {
                                    anchors.fill: parent; anchors.margins: 8; clip: true
                                    Text {
                                        id: advText
                                        width: 980
                                        text: root.advancedResult
                                        color: "#aab4c6"; font.family: "monospace"; font.pixelSize: 10
                                        wrapMode: Text.WrapAnywhere
                                    }
                                }
                            }
                        }
                    }
                }

                // ================= 7: ATUALIZAÇÕES =================
                C.ScrollView {
                    id: page7; clip: true; contentWidth: availableWidth
                    C.ScrollBar.vertical.policy: C.ScrollBar.AsNeeded
                    ColumnLayout {
                        width: page7.availableWidth - 52; x: 26; y: 20; spacing: 16
                        Card {
                            Layout.fillWidth: true
                            title: "Atualizações"; subtitle: "Pacotes do sistema, AUR e aplicativos Flatpak"; icon: "system-software-update"; accent: root.cBlue
                            RowLayout {
                                Layout.fillWidth: true
                                Text { text: "Mantenha o sistema e seus aplicativos atualizados."; color: root.cText; font.pixelSize: 16; font.weight: Font.DemiBold; Layout.fillWidth: true }
                                AppButton { text: "Verificar atualizações"; variant: "primary"; glyph: "↻"; enabled: !root.busy; onClicked: root.runCheckUpdates() }
                            }
                            Text {
                                text: "Atualizações de BIOS e EC (firmware) não são feitas por aqui: use o ASUS EZ Flash/MyASUS no Windows ou o procedimento oficial da ASUS, sempre com o carregador conectado."
                                color: root.cGold; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true; lineHeight: 1.3
                            }
                            Text {
                                visible: root.updates.note !== undefined
                                text: g(root.updates, "note", "Clique em Verificar atualizações para consultar pacotes do sistema, AUR e Flatpak.")
                                color: root.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true; spacing: 16
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Sistema (CachyOS / Arch)"; subtitle: "Pacotes oficiais"; accent: root.cGreen
                                Text {
                                    text: root.updates.pacman ? (root.updates.pacman.available ? (g(root.updates.pacman, "count", "?") + " atualização(ões) disponível(is)") : "Não foi possível verificar") : "Ainda não verificado"
                                    color: root.cText; font.pixelSize: 17; font.weight: Font.DemiBold; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                                Text {
                                    text: root.updates.pacman && root.updates.pacman.lines ? (root.updates.pacman.lines.slice(0, 30).join("\n") || "Tudo atualizado.") : ""
                                    color: "#aab4c6"; font.pixelSize: 10; wrapMode: Text.WrapAnywhere; Layout.fillWidth: true
                                }
                            }
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "AUR e Flatpak"; subtitle: "Aplicativos adicionais"; accent: root.cPurple
                                Text {
                                    text: "AUR: " + (root.updates.aur ? (root.updates.aur.available ? (g(root.updates.aur, "count", "—") + " pacote(s)") : "indisponível") : "—") +
                                          "\nFlatpak: " + (root.updates.flatpak ? (root.updates.flatpak.available ? (g(root.updates.flatpak, "count", 0) + " aplicativo(s)") : "indisponível") : "—")
                                    color: root.cText; font.pixelSize: 15; font.weight: Font.DemiBold; wrapMode: Text.Wrap; Layout.fillWidth: true; lineHeight: 1.4
                                }
                                Text {
                                    text: root.updates.flatpak && root.updates.flatpak.apps ? (root.updates.flatpak.apps.join("\n") || "Nenhum aplicativo Flatpak pendente.") : "Para atualizar manualmente: sudo pacman -Syu • paru -Sua • flatpak update"
                                    color: "#aab4c6"; font.pixelSize: 10; wrapMode: Text.WrapAnywhere; Layout.fillWidth: true
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Diálogos
    C.Dialog {
        id: confirmEco
        title: root.ecoAction === "enable" ? "Ativar Eco no boot?" : "Desativar Eco no boot?"
        modal: true; anchors.centerIn: parent; width: 520
        standardButtons: C.Dialog.Ok | C.Dialog.Cancel
        onAccepted: root.runHelper(root.ecoAction === "enable" ? "Ativar Eco no boot" : "Desativar Eco no boot", ["eco", root.ecoAction])
        contentItem: Text {
            text: root.ecoAction === "enable"
                ? "O notebook passará a iniciar com a RTX 4060 bloqueada e em economia máxima, usando apenas a Intel. É necessário reiniciar para aplicar. O perfil e os ajustes atuais do sistema serão preservados e poderão ser restaurados ao desativar. Continuar?"
                : "O Eco no boot será desativado e as configurações anteriores do sistema e da GPU serão restauradas. Reinicie para voltar ao comportamento normal. Continuar?"
            color: "#ffd7dd"; font.pixelSize: 12; wrapMode: Text.Wrap; lineHeight: 1.3
        }
        background: Rectangle { color: "#1a1c25"; radius: 6; border.color: "#5a2230"; border.width: 1 }
    }
    C.Dialog {
        id: confirmMux
        title: root.muxTarget === "dgpu" ? "Ativar Ultimate (painel na RTX 4060)?" : "Voltar o painel para a Intel?"
        modal: true; anchors.centerIn: parent; width: 540
        standardButtons: C.Dialog.Ok | C.Dialog.Cancel
        onAccepted: root.doMuxSwitch()
        contentItem: Text {
            text: root.muxTarget === "dgpu"
                ? "O painel será movido para a RTX 4060 com a sessão aberta. A tela pode piscar por 1 a 2 segundos. Salve seu trabalho e prefira ter o carregador conectado. Depois de usar a RTX 4060 no painel, não suspenda o notebook; reinicie antes de fechar a tampa. Continuar?"
                : "O painel voltará para a placa Intel com a sessão aberta. A tela pode piscar por 1 a 2 segundos. Continuar?"
            color: "#ffd7dd"; font.pixelSize: 12; wrapMode: Text.Wrap; lineHeight: 1.3
        }
        background: Rectangle { color: "#1a1c25"; radius: 6; border.color: "#5a2230"; border.width: 1 }
    }
}
