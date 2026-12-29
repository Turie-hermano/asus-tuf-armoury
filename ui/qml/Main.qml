import QtQuick
import QtQuick.Controls as C
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.ApplicationWindow {
    id: root
    width: 1440
    height: 900
    minimumWidth: 1120
    minimumHeight: 720
    visible: true
    title: "TUF Control"
    color: "#111216"

    // Doc de direção visual: docs/design-armoury-gpt-6-luna.md
    readonly property color cBg: "#111216"
    readonly property color cNav: "#17191E"
    readonly property color cPanel: "#202228"
    readonly property color cPanel2: "#292C33"
    readonly property color cSunken: "#181A20"
    readonly property color cBorder: "#373A42"
    readonly property color cText: "#F2F3F5"
    readonly property color cText2: "#B6B9C1"
    readonly property color cMuted: "#858A94"
    readonly property color cAccent: "#E2231A"
    readonly property color cAccent2: "#F04438"
    readonly property color cCold: "#36B9D6"
    readonly property color cGreen: "#42C77A"
    readonly property color cGold: "#E5AE42"
    readonly property color cRed: "#F05A62"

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
    property bool showUpdateDetails: false
    property bool toastVisible: false
    property string toastTitle: ""
    property string toastText: ""
    property bool toastOk: true
    property real brightnessDraft: 50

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
    readonly property bool effectsEnabled: root.activeAudio().effects_enabled === true
    readonly property bool audioRunning: root.activeAudio().running === true
    readonly property bool ecoEnabled: root.ecoBoot.enabled === true
    readonly property bool ecoEffective: root.ecoBoot.fully_applied === true
    readonly property bool policyAutoEnabled: root.policyAuto.enabled === true
    readonly property bool driverCompatible: root.gpu.abi_ok === true
    readonly property string cwModeLower: String(cardwire.mode || "").toLowerCase()
    readonly property bool cwIntegrated: cwModeLower === "integrated"
    readonly property bool cwHybrid: cwModeLower === "hybrid"
    readonly property bool dgpuEco: String(gpu.nvidia ? gpu.nvidia.power_state : "").toLowerCase() === "d3cold"
    readonly property string profileNow: String(power.platform_profile || "").toLowerCase()

    // Ordem inspirada na navegação do Armoury Crate; "Tela e brilho" fica no
    // fim, como hub secundário, fora da Home e de Bateria.
    readonly property var pages: [
        { title: "Visão geral", icon: "utilities-system-monitor", sub: "Como está seu notebook e o que fazer agora" },
        { title: "GPU e MUX", icon: "video-display", sub: "Escolha entre desempenho gráfico e economia de energia" },
        { title: "Desempenho", icon: "speedometer", sub: "Perfis de energia, temperatura e ventoinhas" },
        { title: "GameVisual", icon: "preferences-desktop-display", sub: "Escolha uma aparência de cor para a tela" },
        { title: "Áudio", icon: "audio-volume-high", sub: "Efeitos de som para alto-falantes e microfone" },
        { title: "Bateria", icon: "battery-good", sub: "Energia, política de bateria e economia da RTX" },
        { title: "Sistema", icon: "computer", sub: "Informações do notebook e manutenção" },
        { title: "Atualizações", icon: "system-software-update", sub: "Pacotes do sistema e aplicativos" },
        { title: "Tela e brilho", icon: "brightness-high", sub: "Brilho da tela e atalho para perfis de cor" }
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
            "Mic-Noise-Cancellation": "Redução de ruído",
            "Mic-DeepFilterNet": "Redução de ruído avançada",
            "Mic-RNNoise": "Redução de ruído natural"
        };
        return map[n] || String(n || "").replace(/[-_]/g, " ");
    }
    function friendlyError(r) {
        if (!r) return "Não foi possível concluir a operação.";
        if (r.warning) return String(r.warning);
        if (r.error) return String(r.error);
        if (r.skipped === "d3cold_preservado") return "O perfil atual foi mantido para preservar a economia da RTX; ele será aplicado na próxima inicialização.";
        return "Não foi possível concluir a operação. Tente novamente.";
    }
    function showToast(title, ok, text) {
        toastTitle = title;
        toastText = text;
        toastOk = ok;
        toastVisible = true;
        toastTimer.restart();
    }
    function refresh() {
        if (refreshing || busy) return;
        refreshing = true;
        var s = parse(backend.status());
        status = s;
        if (s && s.audio && s.audio.output_presets !== undefined) audioData = s.audio;
        if (root.bCurrent() !== null) root.brightnessDraft = root.bCurrent();
        backendError = (s && s.ok === true) ? "" : (g(s, "error", "O serviço do TUF Control não está respondendo. Inicie o aplicativo pelo atalho ou reinstale o backend no sistema."));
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
            "eyecare-l4": "Proteção ocular forte para leitura noturna"
        };
        return map[id] || "Ajuste de cor pré-definido para a tela";
    }
    function modeGroupLabel(id) {
        if (id.indexOf("eyecare") === 0) return "Proteção ocular";
        if (id === "cinema" || id === "vivid") return "Filmes e cor";
        return "Jogos";
    }
    function groupModes(group) {
        var out = [];
        for (var i = 0; i < modes.length; i++) {
            var m = modes[i];
            if (m.id === "default") continue;
            if (modeGroupLabel(m.id) === group) out.push(m);
        }
        return out;
    }
    function modeDisplay() {
        if (muxState === "dgpu") return "Ultimate";
        if (cwIntegrated || dgpuEco) return "Eco";
        return "Standard";
    }
    function modeSummary() {
        if (muxState === "dgpu") return "Painel conectado à RTX 4060";
        if (cwIntegrated || dgpuEco) return "Painel conectado à Intel • RTX 4060 em economia";
        return "Painel conectado à Intel • RTX 4060 disponível";
    }
    function modeExplanation() {
        if (muxState === "dgpu") return "O painel interno está ligado direto na RTX 4060, para máximo desempenho gráfico.";
        if (cwIntegrated || dgpuEco) return "A RTX 4060 está bloqueada para novos usos e em economia máxima de energia.";
        return "O painel interno está na Intel e a RTX 4060 pode ser usada por jogos e aplicativos quando necessário.";
    }
    function gpuEconomyLabel() {
        if (root.dgpuEco) return "Economia máxima ativa";
        return "RTX 4060 disponível";
    }
    function profileExplanation() {
        if (root.profileNow === "performance") return "Mais desempenho para jogos e criação; ventoinhas mais fortes e maior consumo.";
        if (root.profileNow === "quiet") return "Menos ruído e consumo, ideal para bateria, leitura e escritório.";
        return "Equilíbrio entre ruído, temperatura e desempenho para o uso diário.";
    }
    function wakeTone(ok) { return ok === true ? cGreen : cRed; }
    function wakeSummary() {
        return root.wake.ok === true ? "Configuração verificada" : "Há algo para revisar";
    }
    function allFans() {
        var out = [];
        var hs = g(mon, "hwmon", []);
        for (var i = 0; i < hs.length; i++) {
            var fs = hs[i].fans || [];
            for (var j = 0; j < fs.length; j++) {
                var lbl = String(fs[j].label || "");
                var val = Number(fs[j].rpm || 0);
                if (val > 0 && (lbl.toLowerCase().indexOf("cpu") >= 0 || lbl.toLowerCase().indexOf("gpu") >= 0 || lbl.toLowerCase().indexOf("fan") >= 0))
                    out.push({ label: lbl.indexOf("cpu") >= 0 ? "Ventoinha CPU" : (lbl.indexOf("gpu") >= 0 ? "Ventoinha GPU" : "Ventoinha"), value: val + " RPM" });
            }
        }
        return out.slice(0, 4);
    }
    function tempFor(which) {
        var hs = g(mon, "hwmon", []);
        for (var i = 0; i < hs.length; i++) {
            var name = String(hs[i].name || "").toLowerCase();
            var ts = hs[i].temps || [];
            for (var j = 0; j < ts.length; j++) {
                var label = String(ts[j].label || "").toLowerCase();
                if (which === "cpu" && name === "coretemp" && label === "package id 0")
                    return Number(ts[j].celsius);
                if (which === "gpu" && ((name.indexOf("nvidia") >= 0 || name.indexOf("amdgpu") >= 0) || label.indexOf("gpu") >= 0))
                    return Number(ts[j].celsius);
            }
        }
        return null;
    }
    function tempText(which) {
        var t = root.tempFor(which);
        return t === null ? "Temperatura indisponível neste momento" : t + " °C";
    }
    function tempFractionValue(which) {
        var t = root.tempFor(which);
        if (t === null) return -1;
        return Math.max(0, Math.min(1, (t - 25) / 70));
    }
    function bMode() { return root.muxState === "dgpu" ? "dgpu" : "igpu"; }
    function bCurrent() {
        var v = g(root.brightness, "current_pct", null);
        return (v === null || v === undefined) ? null : Number(v);
    }
    function activeAudio() { return (audioData && audioData.output_presets !== undefined) ? audioData : audioState; }
    function activeOut() { return g(root.activeAudio(), "active_output_preset", ""); }
    function activeIn() { return g(root.activeAudio(), "active_input_preset", ""); }
    function updateLabel(n) {
        n = Number(n || 0);
        if (n === 0) return "Tudo atualizado";
        if (n === 1) return "1 atualização disponível";
        return n + " atualizações disponíveis";
    }

    // ---------- ações ----------
    function setLast(label, r) {
        var ok = r && r.ok === true;
        showToast(label, ok, ok ? (r.warning ? String(r.warning) : "Concluído.") : friendlyError(r));
    }
    function runHelper(label, args) {
        if (busy) return;
        busy = true; busyText = label + "…";
        var r = parse(backend.runHelper(args));
        setLast(label, r);
        busy = false; refresh();
    }
    function runProfile(p) {
        runHelper("Perfil " + profileLabel(p), ["profile", "set", p]);
    }
    function activateUltimate() {
        if (busy || muxState === "dgpu") return;
        if (root.cwIntegrated) { showToast("Ativar Ultimate", false, "Volte ao Standard e libere a RTX 4060 antes de ativar o Ultimate."); return; }
        muxTarget = "dgpu"; confirmMux.open();
    }
    function activateStandard() {
        if (busy) return;
        if (muxState === "dgpu") { muxTarget = "igpu"; confirmMux.open(); return; }
        if (cwIntegrated) { runHelper("Liberar RTX 4060", ["cardwire", "set", "hybrid"]); return; }
        refresh();
    }
    function activateEco() {
        if (busy) return;
        if (muxState === "dgpu") { showToast("Ativar Eco", false, "Volte ao Standard para escolher Eco."); return; }
        runHelper("Ativar Eco", ["cardwire", "set", "integrated"]);
    }
    function doMuxSwitch() {
        var t = root.muxTarget;
        runHelper(t === "dgpu" ? "Ativar Ultimate" : "Voltar ao Standard", ["mux", "switch", t]);
    }
    function runGameVisual(id) {
        if (busy) return;
        busy = true; busyText = "Aplicando " + modeLabel(id) + "…";
        var r = parse(backend.applyGameVisual(id, tradeoff));
        setLast("GameVisual — " + modeLabel(id), r);
        busy = false; refresh();
    }
    function runGameVisualRevert() {
        if (busy) return;
        busy = true; busyText = "Restaurando cores originais…";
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
        busy = true; busyText = "Aplicando " + friendlyPreset(p) + "…";
        var r = parse(backend.loadAudioPreset(p));
        setLast("Áudio — " + friendlyPreset(p), r);
        busy = false; refreshAudio(); refresh();
    }
    function toggleBypass() {
        if (busy || !root.audioRunning) return;
        var wantBypass = effectsEnabled;
        busy = true; busyText = wantBypass ? "Desativando efeitos temporariamente…" : "Reativando efeitos de áudio…";
        var r = parse(backend.setAudioBypass(wantBypass));
        setLast(wantBypass ? "Efeitos desativados temporariamente" : "Efeitos reativados", r);
        busy = false; refreshAudio(); refresh();
    }
    function setBrightness(pct) {
        var nxt = Math.max(1, Math.min(100, Math.round(Number(pct))));
        runHelper("Brilho da tela para " + nxt + "%", ["brightness", "set", bMode(), String(nxt), "--apply"]);
    }
    function brightnessStep(delta) {
        var cur = root.bCurrent();
        if (cur === null) return;
        setBrightness(cur + delta);
    }
    function openEcoConfirm(enable) {
        root.ecoAction = enable ? "enable" : "disable";
        confirmEco.open();
    }
    function runCheckUpdates() {
        if (busy) return;
        busy = true; busyText = "Verificando atualizações…";
        updates = parse(backend.checkUpdates());
        busy = false;
        if (updates && updates.ok === true) showToast("Atualizações", true, "Verificação concluída.");
        else showToast("Atualizações", false, "Não foi possível verificar atualizações agora. Tente novamente.");
    }
    function runSelftest() {
        if (busy) return;
        busy = true; busyText = "Executando verificação completa…";
        var r = parse(backend.runHelper(["selftest"]));
        advancedResult = JSON.stringify(r, null, 2);
        showToast("Verificação completa", r.ok === true, r.ok === true ? "Tudo certo; veja os detalhes em Avançado se precisar." : "A verificação encontrou itens para revisar. Veja em Avançado.");
        busy = false; refresh();
    }
    function runWakeCheck() {
        runHelper("Verificar suspensão e retorno", ["wake-check"]);
    }
    function openLogs() {
        var r = parse(backend.openLogs());
        setLast("Abrir logs", r);
    }
    function copyDeviceInfo() {
        var txt = root.deviceName() + " • " + g(root.systemInfo, "bios", "BIOS —") + " • CachyOS / Linux";
        showToast("Informações do notebook", true, txt);
    }

    Component.onCompleted: { loadModes(); refresh(); }
    onCurrentPageChanged: { if (root.bCurrent() !== null) brightnessDraft = root.bCurrent(); if (currentPage === 4) refreshAudio(); }

    Timer { id: refreshTimer; interval: 12000; running: true; repeat: true; onTriggered: if (!root.busy) root.refresh() }
    Timer { id: toastTimer; interval: 6500; running: false; repeat: false; onTriggered: root.toastVisible = false }

    // ---------- janela ----------
    RowLayout {
        anchors.fill: parent
        spacing: 0

        // ===== Barra lateral =====
        Rectangle {
            Layout.preferredWidth: 232
            Layout.fillHeight: true
            color: root.cNav
            Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: "#252830" }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    Layout.bottomMargin: 16
                    spacing: 11
                    Rectangle {
                        width: 42; height: 42; radius: 8; color: root.cAccent
                        Text { anchors.centerIn: parent; text: "T"; color: "#FFFFFF"; font.pixelSize: 26; font.weight: Font.Black }
                    }
                    ColumnLayout {
                        spacing: 0
                        Text { text: "TUF CONTROL"; color: root.cText; font.pixelSize: 15; font.weight: Font.Bold; font.letterSpacing: 1.2 }
                        Text { text: "ASUS TUF Gaming F15"; color: root.cMuted; font.pixelSize: 10 }
                    }
                }

                Repeater {
                    model: root.pages.slice(0, 8)
                    delegate: Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 42
                        radius: 6
                        color: root.currentPage === index ? "#292C33" : (navMouse.containsMouse ? "#1E2128" : "transparent")
                        Rectangle {
                            visible: root.currentPage === index
                            width: 3; height: 24; radius: 1.5; color: root.cAccent
                            anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                        }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 13; anchors.rightMargin: 8
                            spacing: 11
                            Kirigami.Icon {
                                source: modelData.icon
                                implicitWidth: 19; implicitHeight: 19
                                color: root.currentPage === index ? root.cText : "#A8ADB8"
                            }
                            Text {
                                text: modelData.title
                                color: root.currentPage === index ? root.cText : root.cText2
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

                Text {
                    Layout.fillWidth: true
                    Layout.topMargin: 14
                    Layout.leftMargin: 13
                    text: "EXIBIÇÃO"
                    color: "#6F7480"
                    font.pixelSize: 9
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1.2
                }

                Repeater {
                    model: root.pages.slice(8)
                    delegate: Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 42
                        radius: 6
                        color: root.currentPage === index + 8 ? "#292C33" : (navMouse2.containsMouse ? "#1E2128" : "transparent")
                        Rectangle {
                            visible: root.currentPage === index + 8
                            width: 3; height: 24; radius: 1.5; color: root.cAccent
                            anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                        }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 13; anchors.rightMargin: 8
                            spacing: 11
                            Kirigami.Icon {
                                source: modelData.icon
                                implicitWidth: 19; implicitHeight: 19
                                color: root.currentPage === index + 8 ? root.cText : "#A8ADB8"
                            }
                            Text {
                                text: modelData.title
                                color: root.currentPage === index + 8 ? root.cText : root.cText2
                                font.pixelSize: 13
                                font.weight: root.currentPage === index + 8 ? Font.DemiBold : Font.Normal
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                        }
                        MouseArea {
                            id: navMouse2
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.currentPage = index + 8
                        }
                    }
                }

                Item { Layout.fillHeight: true }

                Rectangle { Layout.fillWidth: true; height: 1; color: "#252830" }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Rectangle { width: 8; height: 8; radius: 4; color: root.backendError.length === 0 ? root.cGreen : root.cRed }
                    Text {
                        text: root.backendError.length === 0 ? "Serviço conectado" : "Serviço desconectado"
                        color: root.cMuted; font.pixelSize: 10; Layout.fillWidth: true
                    }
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
                Layout.preferredHeight: 74
                color: "#15171C"
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: "#252830" }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 28; anchors.rightMargin: 28
                    spacing: 12
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text { text: root.pages[root.currentPage].title; color: root.cText; font.pixelSize: 25; font.weight: Font.DemiBold }
                        Text { text: root.pages[root.currentPage].sub; color: root.cText2; font.pixelSize: 12; elide: Text.ElideRight; Layout.fillWidth: true }
                    }
                    Text { visible: root.busy; text: "⏳ " + root.busyText; color: root.cText2; font.pixelSize: 12; elide: Text.ElideRight; Layout.maximumWidth: 300 }
                    RowLayout {
                        spacing: 8
                        Pill { label: root.power.on_ac === true ? "NA TOMADA" : "BATERIA"; tone: root.power.on_ac === true ? root.cGreen : root.cGold }
                        Pill { label: root.profileLabel(root.profileNow); tone: root.cAccent2 }
                        AppButton { text: "Atualizar"; glyph: "↻"; variant: "ghost"; enabled: !root.busy; onClicked: root.refresh() }
                    }
                }
            }

            // Aviso persistente apenas quando o serviço está fora
            Rectangle {
                visible: root.backendError.length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: visible ? 36 : 0
                color: "#3A1C20"
                Text {
                    anchors.fill: parent; anchors.leftMargin: 28; anchors.rightMargin: 28
                    verticalAlignment: Text.AlignVCenter
                    text: root.backendError
                    color: "#FFD5D8"; font.pixelSize: 12; elide: Text.ElideRight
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
                        width: page0.availableWidth - 56; x: 28; y: 22; spacing: 16

                        // Hero com arte geométrica abstrata própria
                        Rectangle {
                            Layout.fillWidth: true; Layout.preferredHeight: 170; radius: 12
                            color: "#202228"; border.color: "#373A42"; border.width: 1
                            clip: true
                            Canvas {
                                anchors.fill: parent
                                opacity: 0.9
                                onWidthChanged: requestPaint()
                                onHeightChanged: requestPaint()
                                onPaint: {
                                    var ctx = getContext("2d");
                                    ctx.clearRect(0, 0, width, height);
                                    // faixa diagonal discreta
                                    ctx.fillStyle = "rgba(226,35,26,0.16)";
                                    ctx.beginPath(); ctx.moveTo(width * 0.62, 0); ctx.lineTo(width * 0.78, 0); ctx.lineTo(width * 0.50, height); ctx.lineTo(width * 0.34, height); ctx.closePath(); ctx.fill();
                                    ctx.fillStyle = "rgba(255,255,255,0.035)";
                                    ctx.beginPath(); ctx.moveTo(width * 0.84, 0); ctx.lineTo(width * 0.92, 0); ctx.lineTo(width * 0.64, height); ctx.lineTo(width * 0.56, height); ctx.closePath(); ctx.fill();
                                    ctx.strokeStyle = "rgba(255,255,255,0.05)"; ctx.lineWidth = 1;
                                    for (var i = 0; i < 12; i++) {
                                        ctx.beginPath(); ctx.moveTo(width * 0.45 + i * 34, -10); ctx.lineTo(width * 0.45 + i * 34 - 110, height + 10); ctx.stroke();
                                    }
                                    // contorno abstrato de notebook (silhueta própria, à esquerda do cartão de bateria)
                                    ctx.strokeStyle = "rgba(255,255,255,0.09)"; ctx.lineWidth = 2;
                                    ctx.strokeRect(width * 0.57, height * 0.34, width * 0.11, height * 0.30);
                                    ctx.beginPath(); ctx.moveTo(width * 0.54, height * 0.64); ctx.lineTo(width * 0.71, height * 0.64); ctx.stroke();
                                }
                            }
                            RowLayout {
                                anchors.fill: parent; anchors.margins: 24; spacing: 20
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 4
                                    Text { text: "ASUS TUF GAMING F15"; color: root.cAccent2; font.pixelSize: 11; font.weight: Font.Bold; font.letterSpacing: 1.5 }
                                    Text { text: root.deviceName(); color: root.cText; font.pixelSize: 27; font.weight: Font.Bold }
                                    Text {
                                        text: "Modo de GPU: " + root.modeDisplay() + "  •  Perfil: " + root.profileLabel(root.profileNow) +
                                              "  •  " + (root.power.on_ac === true ? "Na tomada" : "Na bateria (" + g(root.bat, "capacity", "—") + "%)")
                                        color: root.cText2; font.pixelSize: 13; wrapMode: Text.Wrap; Layout.fillWidth: true
                                    }
                                    RowLayout {
                                        spacing: 8; Layout.topMargin: 8
                                        AppButton { text: "GPU e MUX"; variant: "primary"; onClicked: root.currentPage = 1 }
                                        AppButton { text: "Desempenho"; variant: "ghost"; onClicked: root.currentPage = 2 }
                                        AppButton { text: "Ver bateria"; variant: "ghost"; onClicked: root.currentPage = 5 }
                                    }
                                }
                                Rectangle {
                                    Layout.preferredWidth: 144; Layout.preferredHeight: 104; radius: 10
                                    color: "#181A20"; border.color: "#3B3F49"; border.width: 1
                                    ColumnLayout {
                                        anchors.centerIn: parent; spacing: 2
                                        Text { text: g(root.bat, "capacity", "—") + "%"; color: root.cText; font.pixelSize: 34; font.weight: Font.Black; Layout.alignment: Qt.AlignHCenter }
                                        Text { text: root.power.on_ac === true ? "Na tomada" : g(root.bat, "status", "Na bateria"); color: root.cText2; font.pixelSize: 11; Layout.alignment: Qt.AlignHCenter }
                                    }
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true; spacing: 16
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Modo de GPU"; subtitle: "Painel e RTX 4060"; icon: "video-display"; highlight: root.muxState === "dgpu" || root.cwIntegrated
                                Text { text: root.modeDisplay(); color: root.cText; font.pixelSize: 24; font.weight: Font.Bold }
                                Text { text: root.modeExplanation(); color: root.cText2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true }
                                AppButton { text: "Gerenciar GPU"; variant: "ghost"; onClicked: root.currentPage = 1 }
                            }
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Perfil de energia"; subtitle: "Ruído, temperatura e desempenho"; icon: "speedometer"
                                Text { text: root.profileLabel(root.profileNow); color: root.cText; font.pixelSize: 24; font.weight: Font.Bold }
                                Text { text: root.profileExplanation(); color: root.cText2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true }
                                AppButton { text: "Alterar perfil"; variant: "ghost"; onClicked: root.currentPage = 2 }
                            }
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Bateria"; subtitle: root.power.on_ac === true ? "Usando energia da tomada" : "Usando a bateria"; icon: "battery-good"
                                Text { text: g(root.bat, "capacity", "—") + "%"; color: root.cText; font.pixelSize: 24; font.weight: Font.Bold }
                                Text {
                                    text: "Política otimizada: " + (root.policyAutoEnabled ? "automática ativada" : "manual (desligada)") + ". Eco ao iniciar: " + (root.ecoEnabled ? "ativado" : "desligado") + "."
                                    color: root.cText2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                                AppButton { text: "Ver bateria"; variant: "ghost"; onClicked: root.currentPage = 5 }
                            }
                        }

                        Card {
                            Layout.fillWidth: true
                            title: "Temperatura"; subtitle: "Leituras atuais do processador e da placa de vídeo"; icon: "speedometer"
                            RowLayout {
                                Layout.fillWidth: true; spacing: 28
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 6
                                    Text { text: "Processador (CPU)"; color: root.cText2; font.pixelSize: 12 }
                                    Text { text: root.tempText("cpu"); color: root.tempFor("cpu") === null ? root.cMuted : root.cText; font.pixelSize: root.tempFor("cpu") === null ? 13 : 26; font.weight: Font.Bold; wrapMode: Text.Wrap; Layout.fillWidth: true }
                                    Rectangle { visible: root.tempFor("cpu") !== null; Layout.fillWidth: true; height: 5; radius: 3; color: root.cSunken; Rectangle { width: parent.width * root.tempFractionValue("cpu"); height: parent.height; radius: 3; color: root.cCold } }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 6
                                    Text { text: "Placa de vídeo (GPU)"; color: root.cText2; font.pixelSize: 12 }
                                    Text { text: root.tempText("gpu"); color: root.tempFor("gpu") === null ? root.cMuted : root.cText; font.pixelSize: root.tempFor("gpu") === null ? 13 : 26; font.weight: Font.Bold; wrapMode: Text.Wrap; Layout.fillWidth: true }
                                    Rectangle { visible: root.tempFor("gpu") !== null; Layout.fillWidth: true; height: 5; radius: 3; color: root.cSunken; Rectangle { width: parent.width * root.tempFractionValue("gpu"); height: parent.height; radius: 3; color: root.cCold } }
                                }
                            }
                            Text { text: "Atualizado automaticamente" + (root.lastRefresh.length > 0 ? " • último ajuste " + root.lastRefresh : ""); color: root.cMuted; font.pixelSize: 11 }
                        }
                    }
                }

                // ================= 1: GPU E MUX =================
                C.ScrollView {
                    id: page1; clip: true; contentWidth: availableWidth
                    C.ScrollBar.vertical.policy: C.ScrollBar.AsNeeded
                    ColumnLayout {
                        width: page1.availableWidth - 56; x: 28; y: 22; spacing: 16

                        RowLayout {
                            Layout.fillWidth: true; spacing: 12
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 2
                                Text { text: "Modo atual: " + root.modeDisplay(); color: root.cText; font.pixelSize: 20; font.weight: Font.DemiBold }
                                Text { text: root.modeSummary(); color: root.cText2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true }
                            }
                            Pill { label: "Painel: " + (root.muxState === "dgpu" ? "RTX 4060" : "Intel"); tone: root.muxState === "dgpu" ? root.cAccent2 : root.cCold }
                        }

                        RowLayout {
                            Layout.fillWidth: true; spacing: 14
                            ModeTile {
                                Layout.fillWidth: true
                                title: "Ultimate"
                                subtitle: "Painel ligado direto na RTX 4060"
                                icon: "video-display"
                                accent: root.cAccent
                                diagramMode: "ultimate"
                                active: root.muxState === "dgpu"
                                bullets: ["Maior desempenho gráfico", "Compromisso: mais consumo de energia"]
                                buttonText: root.muxState === "dgpu" ? "Em uso" : "Ativar Ultimate"
                                buttonEnabled: !root.busy && root.muxState !== "dgpu" && !root.cwIntegrated
                                disabledReason: root.cwIntegrated ? "Volte ao Standard e libere a RTX 4060 antes de ativar o Ultimate." : ""
                                onClicked: root.activateUltimate()
                            }
                            ModeTile {
                                Layout.fillWidth: true
                                title: "Standard"
                                subtitle: "Painel na Intel; RTX 4060 sob demanda"
                                icon: "computer"
                                accent: root.cCold
                                diagramMode: "standard"
                                active: root.muxState !== "dgpu" && !root.cwIntegrated && !root.dgpuEco
                                bullets: ["Equilíbrio para o uso diário", "RTX disponível para jogos e aplicativos"]
                                buttonText: root.muxState === "dgpu" ? "Voltar ao Standard" : (root.cwIntegrated ? "Liberar RTX 4060" : "Em uso")
                                buttonEnabled: !root.busy && (root.muxState === "dgpu" || root.cwIntegrated || root.dgpuEco)
                                onClicked: root.activateStandard()
                            }
                            ModeTile {
                                Layout.fillWidth: true
                                title: "Eco"
                                subtitle: "RTX 4060 bloqueada para economizar bateria"
                                icon: "battery-good"
                                accent: root.cGreen
                                diagramMode: "eco"
                                active: root.muxState !== "dgpu" && root.cwIntegrated
                                bullets: ["Impede novos usos da RTX 4060", "Maior economia de bateria; máximo com Eco ao iniciar"]
                                buttonText: root.muxState === "dgpu" ? "Indisponível no Ultimate" : (root.cwIntegrated ? "Em uso" : "Ativar Eco")
                                buttonEnabled: !root.busy && root.muxState !== "dgpu" && !root.cwIntegrated
                                disabledReason: root.muxState === "dgpu" ? "Volte ao Standard para escolher Eco." : (root.cwIntegrated ? "" : "")
                                onClicked: root.activateEco()
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true; spacing: 16
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "O que acontece ao trocar o painel"; subtitle: "Troca ao vivo entre Intel e RTX 4060"; icon: "video-display"
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 12
                                    Rectangle {
                                        Layout.fillWidth: true; Layout.preferredHeight: 86; radius: 8
                                        color: root.muxState === "igpu" ? "#1D2826" : root.cSunken
                                        border.color: root.muxState === "igpu" ? root.cGreen : root.cBorder; border.width: root.muxState === "igpu" ? 1.5 : 1
                                        ColumnLayout {
                                            anchors.centerIn: parent; spacing: 2
                                            Kirigami.Icon { source: "computer"; implicitWidth: 22; implicitHeight: 22; color: root.muxState === "igpu" ? root.cGreen : "#A8ADB8"; Layout.alignment: Qt.AlignHCenter }
                                            Text { text: "Intel UHD"; color: root.cText; font.pixelSize: 14; font.weight: Font.DemiBold; Layout.alignment: Qt.AlignHCenter }
                                            Text { text: root.muxState === "igpu" ? "Conectada" : "Em espera"; color: root.cText2; font.pixelSize: 10; Layout.alignment: Qt.AlignHCenter }
                                        }
                                    }
                                    Text { text: "⇄"; color: root.cAccent2; font.pixelSize: 24 }
                                    Rectangle {
                                        Layout.fillWidth: true; Layout.preferredHeight: 86; radius: 8
                                        color: root.muxState === "dgpu" ? "#2D1C1F" : root.cSunken
                                        border.color: root.muxState === "dgpu" ? root.cAccent2 : root.cBorder; border.width: root.muxState === "dgpu" ? 1.5 : 1
                                        ColumnLayout {
                                            anchors.centerIn: parent; spacing: 2
                                            Kirigami.Icon { source: "video-display"; implicitWidth: 22; implicitHeight: 22; color: root.muxState === "dgpu" ? root.cAccent2 : "#A8ADB8"; Layout.alignment: Qt.AlignHCenter }
                                            Text { text: "RTX 4060"; color: root.cText; font.pixelSize: 14; font.weight: Font.DemiBold; Layout.alignment: Qt.AlignHCenter }
                                            Text { text: root.muxState === "dgpu" ? "Conectada" : "Em espera"; color: root.cText2; font.pixelSize: 10; Layout.alignment: Qt.AlignHCenter }
                                        }
                                    }
                                }
                                Text {
                                    text: "A tela pode piscar por alguns segundos. Salve seu trabalho antes. Não suspenda o notebook enquanto o painel estiver na RTX 4060; volte ao Standard ou reinicie antes de fechar a tampa."
                                    color: root.cText2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true; lineHeight: 1.25
                                }
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 8
                                    AppButton {
                                        text: "Ativar Ultimate ao vivo"
                                        variant: "danger"
                                        enabled: !root.busy && root.muxState !== "dgpu" && !root.cwIntegrated
                                        onClicked: root.activateUltimate()
                                    }
                                    AppButton {
                                        text: "Voltar painel para Intel"
                                        variant: "ghost"
                                        enabled: !root.busy && root.muxState === "dgpu"
                                        onClicked: root.activateStandard()
                                    }
                                }
                                Text {
                                    visible: root.cwIntegrated && root.muxState !== "dgpu"
                                    text: "A RTX 4060 está no modo Eco; libere-a no card Standard antes de mover o painel para ela."
                                    color: root.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                            }
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Economia da RTX 4060"; subtitle: "Estado da placa e Eco ao iniciar"; icon: "battery-good"
                                Text { text: root.gpuEconomyLabel(); color: root.dgpuEco || root.cwIntegrated ? root.cGreen : root.cText; font.pixelSize: 20; font.weight: Font.Bold }
                                Text {
                                    text: root.ecoEnabled
                                          ? (root.ecoEffective ? "O Eco ao iniciar está ativo e a RTX 4060 entra em economia máxima desde a inicialização." : "O Eco ao iniciar está ativado; é necessário reiniciar para entrar em vigor.")
                                          : "Para a RTX 4060 economizar ao máximo desde a inicialização, ative o Eco ao iniciar. É necessário reiniciar para aplicar."
                                    color: root.cText2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 8
                                    Pill { visible: root.ecoEnabled; label: root.ecoEffective ? "ECONOMIA MÁXIMA ATIVA" : "REQUER REINICIALIZAÇÃO"; tone: root.ecoEffective ? root.cGreen : root.cGold }
                                }
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 8
                                    AppButton {
                                        text: root.ecoEnabled ? "Desativar Eco ao iniciar" : "Ativar Eco ao iniciar"
                                        variant: root.ecoEnabled ? "ghost" : "primary"
                                        enabled: !root.busy
                                        onClicked: root.openEcoConfirm(!root.ecoEnabled)
                                    }
                                    AppButton { text: "Ver política de energia"; variant: "quiet"; enabled: !root.busy; onClicked: root.currentPage = 5 }
                                }
                            }
                        }
                    }
                }

                // ================= 2: DESEMPENHO =================
                C.ScrollView {
                    id: page2; clip: true; contentWidth: availableWidth
                    C.ScrollBar.vertical.policy: C.ScrollBar.AsNeeded
                    ColumnLayout {
                        width: page2.availableWidth - 56; x: 28; y: 22; spacing: 16

                        RowLayout {
                            Layout.fillWidth: true
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 2
                                Text { text: "Perfil ativo: " + root.profileLabel(root.profileNow); color: root.cText; font.pixelSize: 20; font.weight: Font.DemiBold }
                                Text { text: root.profileExplanation(); color: root.cText2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true }
                            }
                            Pill { label: root.power.on_ac === true ? "NA TOMADA" : "NA BATERIA"; tone: root.power.on_ac === true ? root.cGreen : root.cGold }
                        }

                        RowLayout {
                            Layout.fillWidth: true; spacing: 14
                            ModeTile {
                                Layout.fillWidth: true; implicitHeight: 236
                                title: "Silencioso"; subtitle: "Menos ruído e consumo"; icon: "audio-volume-low"; accent: root.cGreen
                                active: root.profileNow === "quiet"
                                buttonVariant: "ghost"
                                bullets: ["Ventoinhas mais suaves", "Ideal para bateria, leitura e escritório", "Compromisso: menos desempenho máximo"]
                                buttonText: root.profileNow === "quiet" ? "Em uso" : "Usar Silencioso"
                                buttonEnabled: !root.busy && root.profileNow !== "quiet"
                                onClicked: root.runProfile("Quiet")
                            }
                            ModeTile {
                                Layout.fillWidth: true; implicitHeight: 236
                                title: "Equilibrado"; subtitle: "Recomendado para o dia a dia"; icon: "speedometer"; accent: root.cCold
                                active: root.profileNow === "balanced"
                                badgeText: "RECOMENDADO"
                                bullets: ["Equilíbrio entre ruído e desempenho", "Bom para navegar, trabalhar e estudar", "Compromisso: desempenho moderado"]
                                buttonText: root.profileNow === "balanced" ? "Em uso" : "Usar Equilibrado"
                                buttonEnabled: !root.busy && root.profileNow !== "balanced"
                                onClicked: root.runProfile("Balanced")
                            }
                            ModeTile {
                                Layout.fillWidth: true; implicitHeight: 236
                                title: "Desempenho"; subtitle: "Para jogos e criação"; icon: "media-playback-start"; accent: root.cAccent2
                                active: root.profileNow === "performance"
                                buttonVariant: "ghost"
                                bullets: ["Ventoinhas mais fortes", "Mais desempenho em jogos e criação", "Compromisso: maior consumo de bateria"]
                                buttonText: root.profileNow === "performance" ? "Em uso" : "Usar Desempenho"
                                buttonEnabled: !root.busy && root.profileNow !== "performance"
                                onClicked: root.runProfile("Performance")
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true; spacing: 16
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Temperatura"; subtitle: "Processador e placa de vídeo"; icon: "speedometer"
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 24
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 4
                                        Text { text: "CPU"; color: root.cText2; font.pixelSize: 12 }
                                        Text { text: root.tempText("cpu"); color: root.tempFor("cpu") === null ? root.cMuted : root.cText; font.pixelSize: root.tempFor("cpu") === null ? 13 : 30; font.weight: Font.Bold; wrapMode: Text.Wrap; Layout.fillWidth: true }
                                        Rectangle { visible: root.tempFor("cpu") !== null; Layout.fillWidth: true; height: 5; radius: 3; color: root.cSunken; Rectangle { width: parent.width * root.tempFractionValue("cpu"); height: parent.height; radius: 3; color: root.cCold } }
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 4
                                        Text { text: "GPU"; color: root.cText2; font.pixelSize: 12 }
                                        Text { text: root.tempText("gpu"); color: root.tempFor("gpu") === null ? root.cMuted : root.cText; font.pixelSize: root.tempFor("gpu") === null ? 13 : 30; font.weight: Font.Bold; wrapMode: Text.Wrap; Layout.fillWidth: true }
                                        Rectangle { visible: root.tempFor("gpu") !== null; Layout.fillWidth: true; height: 5; radius: 3; color: root.cSunken; Rectangle { width: parent.width * root.tempFractionValue("gpu"); height: parent.height; radius: 3; color: root.cCold } }
                                    }
                                }
                                Text { text: "Leituras atualizadas automaticamente" + (root.lastRefresh.length > 0 ? " • " + root.lastRefresh : ""); color: root.cMuted; font.pixelSize: 11 }
                            }
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Ventoinhas"; subtitle: "Rotação atual quando disponível"; icon: "system-run"
                                Repeater {
                                    model: root.allFans()
                                    delegate: RowLayout {
                                        Layout.fillWidth: true
                                        Text { text: modelData.label; color: root.cText2; font.pixelSize: 12; Layout.fillWidth: true }
                                        Text { text: modelData.value; color: root.cText; font.pixelSize: 15; font.weight: Font.DemiBold }
                                    }
                                }
                                Text { visible: root.allFans().length === 0; text: "Leituras de ventoinha indisponíveis neste momento."; color: root.cMuted; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true }
                            }
                        }

                        Card {
                            Layout.fillWidth: true
                            title: "Automação da energia"; subtitle: "Perfil conforme a fonte de energia"; icon: "system-run"
                            RowLayout {
                                Layout.fillWidth: true; spacing: 12
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 4
                                    Text {
                                        text: "Na tomada: Desempenho. Na bateria: Silencioso e economia da RTX 4060."
                                        color: root.cText; font.pixelSize: 14; font.weight: Font.DemiBold; wrapMode: Text.Wrap; Layout.fillWidth: true
                                    }
                                    Text {
                                        text: "A automação observa o carregador e aplica o modo otimizado alguns segundos depois de conectar ou desconectar. Você também pode aplicar o modo uma vez manualmente na página Bateria."
                                        color: root.cText2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                                    }
                                }
                                Pill { label: root.policyAutoEnabled ? "AUTOMÁTICO ATIVADO" : "AUTOMÁTICO DESLIGADO"; tone: root.policyAutoEnabled ? root.cGreen : root.cMuted }
                            }
                            RowLayout {
                                Layout.fillWidth: true; spacing: 8
                                AppButton { text: "Ativar automático"; variant: "primary"; enabled: !root.busy && !root.policyAutoEnabled; onClicked: root.runHelper("Ativar modo automático", ["policy", "auto", "enable"]) }
                                AppButton { text: "Desativar automático"; variant: "ghost"; enabled: !root.busy && root.policyAutoEnabled; onClicked: root.runHelper("Desativar modo automático", ["policy", "auto", "disable"]) }
                                AppButton { text: "Abrir Bateria"; variant: "quiet"; onClicked: root.currentPage = 5 }
                            }
                        }
                    }
                }

                // ================= 3: GAMEVISUAL =================
                C.ScrollView {
                    id: page3; clip: true; contentWidth: availableWidth
                    C.ScrollBar.vertical.policy: C.ScrollBar.AsNeeded
                    ColumnLayout {
                        width: page3.availableWidth - 56; x: 28; y: 22; spacing: 16
                        Card {
                            Layout.fillWidth: true
                            title: "GameVisual"; subtitle: "Escolha uma aparência para a tela"; icon: "preferences-desktop-display"
                            RowLayout {
                                Layout.fillWidth: true; spacing: 10
                                Text { text: "Aparência atual: " + root.modeLabel(root.gvMode); color: root.cText; font.pixelSize: 19; font.weight: Font.DemiBold; Layout.fillWidth: true }
                                AppButton { text: "Restaurar padrão"; variant: "ghost"; enabled: !root.busy && root.gvMode !== "default"; onClicked: root.runGameVisualRevert() }
                            }
                            Text {
                                text: "Os perfis ajustam a cor da tela para jogos, filmes ou proteção ocular. Aplicar um perfil é reversível a qualquer momento."
                                color: root.cText2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                            }
                        }

                        Repeater {
                            model: ["Jogos", "Filmes e cor", "Proteção ocular"]
                            delegate: ColumnLayout {
                                Layout.fillWidth: true; spacing: 10
                                Text { text: modelData; color: root.cText; font.pixelSize: 17; font.weight: Font.DemiBold }
                                GridLayout {
                                    Layout.fillWidth: true; columns: 3; columnSpacing: 14; rowSpacing: 14
                                    Repeater {
                                        model: root.groupModes(modelData)
                                        delegate: Rectangle {
                                            Layout.fillWidth: true; implicitHeight: 228; radius: 8
                                            color: root.gvMode === modelData.id ? "#272A31" : root.cPanel
                                            border.color: root.gvMode === modelData.id ? root.cAccent : root.cBorder
                                            border.width: root.gvMode === modelData.id ? 1.5 : 1
                                            ColumnLayout {
                                                anchors.fill: parent; anchors.margins: 16; spacing: 8
                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    Text { text: modelData.label; color: root.cText; font.pixelSize: 16; font.weight: Font.DemiBold; Layout.fillWidth: true; elide: Text.ElideRight }
                                                    Pill { visible: root.gvMode === modelData.id; label: "EM USO"; tone: root.cAccent }
                                                }
                                                ColorPreview { id: preview; Layout.fillWidth: true; Layout.preferredHeight: 82; profileData: null }
                                                Text { text: root.modeBlurb(modelData.id); color: root.cText2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true; Layout.fillHeight: true; lineHeight: 1.2 }
                                                AppButton {
                                                    Layout.fillWidth: true
                                                    text: root.gvMode === modelData.id ? "Reaplicar" : "Aplicar"
                                                    variant: "ghost"
                                                    enabled: !root.busy
                                                    onClicked: root.runGameVisual(modelData.id)
                                                }
                                            }
                                            Component.onCompleted: {
                                                var p = root.parse(backend.gamevisualProfile(modelData.id));
                                                if (p && p.r) preview.profileData = p;
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // ================= 4: ÁUDIO =================
                C.ScrollView {
                    id: page4; clip: true; contentWidth: availableWidth
                    C.ScrollBar.vertical.policy: C.ScrollBar.AsNeeded
                    ColumnLayout {
                        width: page4.availableWidth - 56; x: 28; y: 22; spacing: 16

                        Card {
                            Layout.fillWidth: true
                            title: "Efeitos de áudio (Easy Effects)"; subtitle: "Som dos alto-falantes e do microfone"; icon: "audio-volume-high"
                            RowLayout {
                                Layout.fillWidth: true; spacing: 12
                                Text {
                                    text: !root.audioRunning ? "O serviço de efeitos de áudio não está disponível" :
                                          (root.effectsEnabled ? "Efeitos ativos" : "Efeitos desativados temporariamente")
                                    color: !root.audioRunning ? root.cGold : (root.effectsEnabled ? root.cGreen : root.cGold)
                                    font.pixelSize: 19; font.weight: Font.DemiBold; Layout.fillWidth: true; wrapMode: Text.Wrap
                                }
                                AppButton {
                                    text: root.effectsEnabled ? "Desativar efeitos temporariamente" : "Reativar efeitos"
                                    variant: root.effectsEnabled ? "ghost" : "primary"
                                    enabled: !root.busy && root.audioRunning
                                    onClicked: root.toggleBypass()
                                }
                                AppButton { text: "Atualizar"; variant: "quiet"; enabled: !root.busy; onClicked: root.refreshAudio() }
                            }
                            Text {
                                visible: root.audioRunning
                                text: "Saída: " + (root.activeOut() ? root.friendlyPreset(root.activeOut()) : "sem preset selecionado") +
                                      "  •  Microfone: " + (root.activeIn() ? root.friendlyPreset(root.activeIn()) : "sem preset selecionado")
                                color: root.cText2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                            }
                            Text {
                                visible: !root.audioRunning
                                text: "Abra o Easy Effects ou reinstale-o para usar os efeitos de áudio. Os controles ficam indisponíveis enquanto o serviço está parado."
                                color: root.cText2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true; spacing: 16
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Alto-falantes"; subtitle: "Escolha o som para músicas, filmes e jogos"; accent: root.cAccent
                                Flow {
                                    Layout.fillWidth: true; spacing: 8
                                    Repeater {
                                        model: g(root.activeAudio(), "output_presets", [])
                                        delegate: AppButton {
                                            text: root.friendlyPreset(modelData)
                                            variant: root.activeOut() === modelData ? "primary" : "ghost"
                                            enabled: !root.busy && root.audioRunning
                                            onClicked: root.loadAudioPreset(modelData)
                                        }
                                    }
                                }
                                Text {
                                    text: root.activeOut() ? "Preset selecionado: " + root.friendlyPreset(root.activeOut()) + "." : "Nenhum preset de saída selecionado."
                                    color: root.cText2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                            }
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Microfone"; subtitle: "Redução de ruído para chamadas e gravações"; accent: root.cCold
                                Flow {
                                    Layout.fillWidth: true; spacing: 8
                                    Repeater {
                                        model: g(root.activeAudio(), "input_presets", [])
                                        delegate: AppButton {
                                            text: root.friendlyPreset(modelData)
                                            variant: root.activeIn() === modelData ? "primary" : "ghost"
                                            enabled: !root.busy && root.audioRunning
                                            onClicked: root.loadAudioPreset(modelData)
                                        }
                                    }
                                }
                                Text {
                                    text: root.activeIn() ? "Preset selecionado: " + root.friendlyPreset(root.activeIn()) + "." : "Nenhum preset de microfone selecionado."
                                    color: root.cText2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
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
                        width: page5.availableWidth - 56; x: 28; y: 22; spacing: 16

                        RowLayout {
                            Layout.fillWidth: true; spacing: 16
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Bateria"; subtitle: "Carga e fonte de energia"; icon: "battery-good"; accent: root.cGreen
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: g(root.bat, "capacity", "—") + "%"; color: root.cText; font.pixelSize: 46; font.weight: Font.Black }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Pill { label: root.power.on_ac === true ? "CONECTADO À TOMADA" : "NA BATERIA"; tone: root.power.on_ac === true ? root.cGreen : root.cGold }
                                        Text {
                                            text: root.power.on_ac === true ? "O notebook está usando energia da tomada." :
                                                  (String(g(root.bat, "status", "")) === "Discharging" ? "O notebook está usando a bateria." : g(root.bat, "status", "Usando a bateria") + ".")
                                            color: root.cText2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                                        }
                                    }
                                }
                            }
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Economia da RTX 4060"; subtitle: "Consumo da placa de vídeo"; icon: "video-display"
                                Text { text: root.gpuEconomyLabel(); color: root.dgpuEco ? root.cGreen : root.cText; font.pixelSize: 21; font.weight: Font.Bold }
                                Text {
                                    text: root.dgpuEco ? "A RTX 4060 está em economia máxima neste momento." :
                                          "A RTX 4060 ainda pode estar consumindo energia. Para economizar ao máximo, ative o Eco ao iniciar e reinicie."
                                    color: root.cText2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                                Pill { label: root.cwIntegrated ? "MODO ECONÔMICO ATIVO" : "RTX DISPONÍVEL"; tone: root.cwIntegrated ? root.cGreen : root.cMuted }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true; spacing: 16
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Política de energia"; subtitle: "Escolha manual ou automática"; icon: "system-run"; accent: root.cAccent
                                Text {
                                    text: "Na bateria: perfil Silencioso e RTX 4060 bloqueada.\nNa tomada: perfil Desempenho e RTX 4060 liberada."
                                    color: root.cText2; font.pixelSize: 13; wrapMode: Text.Wrap; Layout.fillWidth: true; lineHeight: 1.35
                                }
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 8
                                    AppButton { text: "Aplicar agora"; variant: "primary"; enabled: !root.busy; onClicked: root.runHelper("Aplicar modo otimizado", ["policy", "--execute"]) }
                                    Pill { label: root.policyAutoEnabled ? "AUTOMÁTICO ATIVADO" : "AUTOMÁTICO DESLIGADO"; tone: root.policyAutoEnabled ? root.cGreen : root.cMuted }
                                }
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 8
                                    AppButton { text: "Ativar automático"; variant: "ghost"; enabled: !root.busy && !root.policyAutoEnabled; onClicked: root.runHelper("Ativar modo automático", ["policy", "auto", "enable"]) }
                                    AppButton { text: "Desativar automático"; variant: "quiet"; enabled: !root.busy && root.policyAutoEnabled; onClicked: root.runHelper("Desativar modo automático", ["policy", "auto", "disable"]) }
                                }
                                Text {
                                    text: "A automação aplica o modo otimizado alguns segundos depois de conectar ou desconectar o carregador."
                                    color: root.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                            }
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Eco ao iniciar"; subtitle: "Economia máxima desde a inicialização"; icon: "battery-good"; accent: root.cGreen
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 10
                                    Pill { label: root.ecoEnabled ? "ATIVADO" : "DESLIGADO"; tone: root.ecoEnabled ? root.cGreen : root.cMuted }
                                    Pill { visible: root.ecoEnabled && !root.ecoEffective; label: "REQUER REINICIALIZAÇÃO"; tone: root.cGold }
                                    Pill { visible: root.ecoEffective; label: "ATIVO AGORA"; tone: root.cGreen }
                                }
                                Text {
                                    text: "Com o Eco ao iniciar, o notebook começa com a RTX 4060 bloqueada e em economia máxima, ideal para usar na bateria. É necessário reiniciar para aplicar e a configuração atual será preservada para poder ser desfeita."
                                    color: root.cText2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 8
                                    AppButton {
                                        text: root.ecoEnabled ? "Desativar Eco ao iniciar" : "Ativar Eco ao iniciar"
                                        variant: root.ecoEnabled ? "ghost" : "primary"
                                        enabled: !root.busy
                                        onClicked: root.openEcoConfirm(!root.ecoEnabled)
                                    }
                                }
                            }
                        }

                        Card {
                            Layout.fillWidth: true
                            title: "Tela e brilho"; subtitle: "O controle de brilho fica em uma tela secundária"; icon: "brightness-high"
                            RowLayout {
                                Layout.fillWidth: true; spacing: 10
                                Text {
                                    text: "Ajuste o brilho da tela e acesse os perfis de cor no hub de exibição, separado das configurações de bateria."
                                    color: root.cText2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                                AppButton { text: "Abrir Tela e brilho"; variant: "ghost"; enabled: !root.busy; onClicked: root.currentPage = 8 }
                            }
                        }
                    }
                }

                // ================= 6: SISTEMA =================
                C.ScrollView {
                    id: page6; clip: true; contentWidth: availableWidth
                    C.ScrollBar.vertical.policy: C.ScrollBar.AsNeeded
                    ColumnLayout {
                        width: page6.availableWidth - 56; x: 28; y: 22; spacing: 16

                        RowLayout {
                            Layout.fillWidth: true; spacing: 16
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Sobre este notebook"; subtitle: "Informações básicas do dispositivo"; icon: "computer"
                                MetricRow { Layout.fillWidth: true; label: "Modelo"; value: root.deviceName() }
                                MetricRow { Layout.fillWidth: true; label: "BIOS"; value: g(root.systemInfo, "bios", "—") }
                                MetricRow { Layout.fillWidth: true; label: "Sistema"; value: "CachyOS / Linux" }
                                MetricRow { Layout.fillWidth: true; label: "Driver de vídeo"; value: root.driverCompatible ? "Compatível" : "Verificar" }
                                AppButton { text: "Copiar informações básicas"; variant: "quiet"; enabled: !root.busy; onClicked: root.copyDeviceInfo() }
                            }
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Suspensão e retorno"; subtitle: "Configuração para suspender e acordar"; icon: "system-run"; accent: root.wake.ok === true ? root.cGreen : root.cGold
                                Text { text: root.wakeSummary(); color: root.wake.ok === true ? root.cGreen : root.cGold; font.pixelSize: 20; font.weight: Font.Bold }
                                Text {
                                    text: root.wake.ok === true ? "As configurações de suspensão e retorno estão corretas para o uso diário." : "Há configurações de suspensão ou retorno que precisam ser revisadas. Use a verificação para saber o que ajustar."
                                    color: root.cText2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                                Text {
                                    text: "Dica: reinicie o notebook antes de suspender se tiver acabado de usar o painel na RTX 4060."
                                    color: root.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                                AppButton { text: "Verificar agora"; variant: "ghost"; enabled: !root.busy; onClicked: root.runWakeCheck() }
                            }
                        }

                        Card {
                            Layout.fillWidth: true
                            title: "Manutenção e suporte"; subtitle: "Verificação completa e ferramentas de diagnóstico"; icon: "system-run"
                            Text {
                                text: "A verificação completa confere driver, permissões, sensores, áudio e configurações do sistema. Leva alguns segundos e pode pedir sua senha de administrador."
                                color: root.cText2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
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
                            title: "Avançado"; subtitle: "Informações técnicas apenas para suporte"; accent: root.cMuted
                            Text {
                                text: "Use apenas se precisar de suporte técnico. Estas informações não são necessárias para o uso normal."
                                color: root.cText2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                            }
                            Flow {
                                Layout.fillWidth: true; spacing: 8
                                Pill { label: "Painel: " + root.muxState; tone: root.cMuted }
                                Pill { label: "Cardwire: " + (root.cardwire.available === true ? g(root.cardwire, "mode", "?") : "parado"); tone: root.cMuted }
                                Pill { label: "Módulo MUX: " + (g(root.gpu, "module_loaded", false) ? "carregado" : "descarregado"); tone: root.cMuted }
                                Pill { label: "PPD: " + cap(g(root.power, "ppd_profile", "—")); tone: root.cMuted }
                                Pill { label: "asusd: " + g(root.services, "asusd", "—"); tone: root.cMuted }
                                Pill { label: "cardwired: " + g(root.services, "cardwired", "—"); tone: root.cMuted }
                            }
                            Rectangle {
                                visible: root.advancedResult.length > 0
                                Layout.fillWidth: true
                                Layout.preferredHeight: Math.min(220, 28 + advText.implicitHeight)
                                color: root.cSunken; radius: 6; border.color: root.cBorder; border.width: 1
                                C.ScrollView {
                                    anchors.fill: parent; anchors.margins: 8; clip: true
                                    Text {
                                        id: advText
                                        width: Math.min(960, page6.availableWidth - 80)
                                        text: root.advancedResult
                                        color: root.cText2; font.family: "monospace"; font.pixelSize: 10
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
                        width: page7.availableWidth - 56; x: 28; y: 22; spacing: 16
                        Card {
                            Layout.fillWidth: true
                            title: "Atualizações"; subtitle: "Pacotes do sistema e aplicativos"; icon: "system-software-update"
                            RowLayout {
                                Layout.fillWidth: true
                                Text { text: "Verifique atualizações disponíveis com segurança."; color: root.cText; font.pixelSize: 16; font.weight: Font.DemiBold; Layout.fillWidth: true }
                                AppButton { text: "Verificar agora"; variant: "primary"; glyph: "↻"; enabled: !root.busy; onClicked: root.runCheckUpdates() }
                            }
                            Text {
                                text: "Atualizações de BIOS e EC (firmware) não são instaladas por este painel. Siga o procedimento oficial da ASUS (MyASUS ou EZ Flash em um ambiente Windows compatível), sempre com o carregador conectado."
                                color: root.cGold; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true; lineHeight: 1.3
                            }
                            Text {
                                text: "A instalação das atualizações do sistema é feita pelo gerenciador de atualizações do seu Linux (ou pelo terminal) e pode pedir sua senha de administrador e, em alguns casos, exigir reinicialização."
                                color: root.cText2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true; spacing: 16
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Sistema Linux"; subtitle: "Pacotes oficiais e AUR"; accent: root.cGreen
                                Text {
                                    text: root.updates.pacman ? (root.updates.pacman.available ? root.updateLabel(root.updates.pacman.count) : "Não foi possível verificar atualizações agora. Tente novamente.") : "Ainda não verificado"
                                    color: root.cText; font.pixelSize: 18; font.weight: Font.DemiBold; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                                Text {
                                    text: "AUR: " + (root.updates.aur ? (root.updates.aur.available ? root.updateLabel(root.updates.aur.count) : "AUR indisponível") : "ainda não verificado")
                                    color: root.cText2; font.pixelSize: 13; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                                Text {
                                    text: "Inclui pacotes oficiais e AUR. Para instalar, use o gerenciador de atualizações do sistema ou o terminal."
                                    color: root.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                            }
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Aplicativos Flatpak"; subtitle: "Programas instalados pelo Flatpak"; accent: root.cCold
                                Text {
                                    text: root.updates.flatpak ? (root.updates.flatpak.available ? root.updateLabel(root.updates.flatpak.count) : "Não foi possível verificar agora. Tente novamente.") : "Ainda não verificado"
                                    color: root.cText; font.pixelSize: 18; font.weight: Font.DemiBold; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                                Text {
                                    text: "Para instalar, use o gerenciador de aplicativos do Linux ou o comando de atualização do Flatpak no terminal."
                                    color: root.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                            }
                        }
                        Card {
                            Layout.fillWidth: true
                            title: "Detalhes da verificação"; subtitle: "Lista de pacotes encontrados"; icon: "system-software-update"
                            AppButton { text: root.showUpdateDetails ? "Ocultar detalhes" : "Ver detalhes"; variant: "quiet"; onClicked: root.showUpdateDetails = !root.showUpdateDetails }
                            Text {
                                visible: root.showUpdateDetails && root.updates.pacman && root.updates.pacman.lines
                                text: root.updates.pacman && root.updates.pacman.lines ? (root.updates.pacman.lines.slice(0, 40).join("\n") || "Nenhuma atualização pendente.") : ""
                                color: root.cText2; font.family: "monospace"; font.pixelSize: 10; wrapMode: Text.WrapAnywhere; Layout.fillWidth: true
                            }
                            Text {
                                visible: root.showUpdateDetails && root.updates.flatpak && root.updates.flatpak.apps
                                text: root.updates.flatpak && root.updates.flatpak.apps ? (root.updates.flatpak.apps.join("\n") || "Nenhum aplicativo Flatpak pendente.") : ""
                                color: root.cText2; font.family: "monospace"; font.pixelSize: 10; wrapMode: Text.WrapAnywhere; Layout.fillWidth: true
                            }
                        }
                    }
                }

                // ================= 8: TELA E BRILHO (SECUNDÁRIO) =================
                C.ScrollView {
                    id: page8; clip: true; contentWidth: availableWidth
                    C.ScrollBar.vertical.policy: C.ScrollBar.AsNeeded
                    ColumnLayout {
                        width: page8.availableWidth - 56; x: 28; y: 22; spacing: 16

                        Card {
                            Layout.fillWidth: true
                            title: "Brilho da tela"; subtitle: "Ajuste de exibição independente do GameVisual"; icon: "brightness-high"
                            RowLayout {
                                Layout.fillWidth: true; spacing: 14
                                AppButton { text: "−"; variant: "ghost"; visible: root.bCurrent() !== null; enabled: !root.busy; onClicked: root.brightnessStep(-10) }
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 8
                                    Item {
                                        id: brightnessSlider
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 30
                                        visible: root.bCurrent() !== null
                                        enabled: !root.busy
                                        activeFocusOnTab: true
                                        Accessible.name: "Brilho da tela"
                                        readonly property real ratio: Math.max(0, Math.min(1, (root.brightnessDraft - 1) / 99))
                                        function pctAt(x) {
                                            return Math.max(1, Math.min(100, Math.round(1 + Math.max(0, Math.min(1, x / width)) * 99)));
                                        }
                                        Rectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: parent.width; height: 6; radius: 3
                                            color: "#181A20"; border.color: "#30343D"; border.width: 1
                                        }
                                        Rectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: parent.width * brightnessSlider.ratio; height: 6; radius: 3
                                            color: brightnessSlider.enabled ? "#36B9D6" : "#3A4149"
                                        }
                                        Rectangle {
                                            x: Math.max(0, Math.min(brightnessSlider.width - width, brightnessSlider.width * brightnessSlider.ratio - width / 2))
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 18; height: 18; radius: 9
                                            color: brightnessSlider.enabled ? "#FFFFFF" : "#6B7079"
                                            border.color: brightnessSlider.activeFocus ? "#FFFFFF" : "#36B9D6"
                                            border.width: brightnessSlider.activeFocus ? 3 : 2
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            enabled: brightnessSlider.enabled
                                            cursorShape: Qt.PointingHandCursor
                                            onPressed: (mouse) => { brightnessSlider.forceActiveFocus(); root.brightnessDraft = brightnessSlider.pctAt(mouse.x); }
                                            onPositionChanged: (mouse) => { if (pressed) root.brightnessDraft = brightnessSlider.pctAt(mouse.x); }
                                            onReleased: (mouse) => { if (brightnessSlider.enabled) root.setBrightness(root.brightnessDraft); }
                                        }
                                        Keys.onLeftPressed: root.brightnessStep(-5)
                                        Keys.onRightPressed: root.brightnessStep(5)
                                    }
                                    Text {
                                        visible: root.bCurrent() !== null
                                        text: "Ajustado para o modo de GPU: " + root.modeDisplay() + "  •  " + Math.round(root.brightnessDraft) + "%"
                                        color: root.cText2; font.pixelSize: 12
                                    }
                                    Text {
                                        visible: root.bCurrent() === null
                                        text: "O sistema não disponibilizou o controle de brilho interno."
                                        color: root.cGold; font.pixelSize: 12; wrapMode: Text.Wrap
                                    }
                                }
                                AppButton { text: "+"; variant: "ghost"; visible: root.bCurrent() !== null; enabled: !root.busy; onClicked: root.brightnessStep(10) }
                            }
                            Text {
                                text: "O brilho é lembrado separadamente para cada modo de GPU. Ao mudar o modo do painel, o ajuste correspondente é aplicado automaticamente."
                                color: root.cText2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                            }
                            Text {
                                text: "Ajustes de cor (GameVisual) são separados do brilho e ficam no hub de perfis de cor abaixo."
                                color: root.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                            }
                        }

                        Card {
                            Layout.fillWidth: true
                            title: "Perfis de cor"; subtitle: "Aparência da tela para jogos, filmes e leitura"; icon: "preferences-desktop-display"
                            RowLayout {
                                Layout.fillWidth: true; spacing: 10
                                Text { text: "Aparência atual: " + root.modeLabel(root.gvMode); color: root.cText; font.pixelSize: 16; font.weight: Font.DemiBold; Layout.fillWidth: true }
                                AppButton { text: "Abrir GameVisual"; variant: "ghost"; enabled: !root.busy; onClicked: root.currentPage = 3 }
                            }
                        }
                    }
                }
            }
        }
    }

    // Toast contextual (não ocupa espaço fixo na tela)
    Rectangle {
        visible: root.toastVisible
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 26
        anchors.bottomMargin: 24
        width: Math.min(520, Math.max(280, toastLayout.implicitWidth + 28))
        height: toastLayout.implicitHeight + 22
        radius: 8
        color: root.toastOk ? "#1E3029" : "#3A1F23"
        border.color: root.toastOk ? "#2E6B52" : "#7A3B42"
        border.width: 1
        z: 100
        RowLayout {
            id: toastLayout
            anchors.fill: parent; anchors.margins: 11; spacing: 10
            Kirigami.Icon { source: root.toastOk ? "emblem-ok-symbolic" : "dialog-warning"; implicitWidth: 18; implicitHeight: 18; color: root.toastOk ? root.cGreen : root.cRed }
            ColumnLayout {
                Layout.fillWidth: true; spacing: 1
                Text { text: root.toastTitle; color: root.cText; font.pixelSize: 12; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                Text { text: root.toastText; color: root.cText2; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true }
            }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.toastVisible = false }
    }

    // Diálogos
    C.Dialog {
        id: confirmEco
        title: root.ecoAction === "enable" ? "Ativar Eco ao iniciar?" : "Desativar Eco ao iniciar?"
        modal: true; anchors.centerIn: parent; width: 560
        standardButtons: C.Dialog.Ok | C.Dialog.Cancel
        onAccepted: root.runHelper(root.ecoAction === "enable" ? "Ativar Eco ao iniciar" : "Desativar Eco ao iniciar", ["eco", root.ecoAction])
        contentItem: Text {
            text: root.ecoAction === "enable"
                ? "Após reiniciar, o notebook vai iniciar com a RTX 4060 bloqueada e em economia máxima, usando apenas a placa Intel. É necessário reiniciar para aplicar. As configurações atuais serão preservadas e poderão ser desfeitas ao desativar. Continuar?"
                : "O Eco ao iniciar será desativado e as configurações anteriores do sistema e da GPU serão restauradas. Reinicie para voltar ao comportamento normal. Continuar?"
            color: "#FFE2E4"; font.pixelSize: 13; wrapMode: Text.Wrap; lineHeight: 1.35
        }
        background: Rectangle { color: "#24262D"; radius: 10; border.color: "#5B3338"; border.width: 1 }
    }
    C.Dialog {
        id: confirmMux
        title: root.muxTarget === "dgpu" ? "Ativar Ultimate (painel na RTX 4060)?" : "Voltar o painel para a Intel?"
        modal: true; anchors.centerIn: parent; width: 580
        standardButtons: C.Dialog.Ok | C.Dialog.Cancel
        onAccepted: root.doMuxSwitch()
        contentItem: Text {
            text: root.muxTarget === "dgpu"
                ? "O painel será movido para a RTX 4060 com a sessão aberta. A tela pode piscar por alguns segundos. Salve seu trabalho e prefira estar conectado à tomada. Enquanto o painel estiver na RTX 4060, não suspenda o notebook: volte ao Standard ou reinicie antes de fechar a tampa. Continuar?"
                : "O painel voltará para a placa Intel com a sessão aberta. A tela pode piscar por alguns segundos. Continuar?"
            color: "#FFE2E4"; font.pixelSize: 13; wrapMode: Text.Wrap; lineHeight: 1.35
        }
        background: Rectangle { color: "#24262D"; radius: 10; border.color: "#5B3338"; border.width: 1 }
    }
}
