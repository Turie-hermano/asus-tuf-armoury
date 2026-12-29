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
    color: "#101010"

    // Direção visual documentada em docs/design-armoury-gpt-6-luna.md
    // (base: prints originais do Armoury Crate 6.7.6.0, tema escuro + âmbar).
    readonly property color cBg: "#101010"
    readonly property color cNav: "#181818"
    readonly property color cPanel: "#181818"
    readonly property color cPanel2: "#202020"
    readonly property color cSunken: "#0A0A0A"
    readonly property color cBorder: "#2E2E2E"
    readonly property color cBorderStrong: "#4A4A4A"
    readonly property color cText: "#F2F2F2"
    readonly property color cText2: "#B8B8B8"
    readonly property color cMuted: "#858585"
    readonly property color cAmber: "#FFB000"
    readonly property color cAmberOn: "#FF9E1B"
    readonly property color cAmberBorder: "#C9861A"
    readonly property color cSelected: "#221C15"
    readonly property color cFocus: "#00D7F2"
    readonly property color cRed: "#F05A62"
    readonly property color cGreen: "#42C77A"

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

    // Ordem interna preservada (0..8) para ações e screenshots.
    readonly property var pages: [
        { title: "Visão geral", sub: "Como está seu notebook e o que fazer agora", eyebrow: "INÍCIO" },
        { title: "GPU e MUX", sub: "Escolha entre desempenho gráfico e economia de energia", eyebrow: "FX507VV  /  DESEMPENHO DA GPU" },
        { title: "Desempenho", sub: "Perfis de energia, temperatura e ventoinhas", eyebrow: "FX507VV  /  MODO DE OPERAÇÃO" },
        { title: "GameVisual", sub: "Perfis de cor próprios do TUF Control (LUTs reais)", eyebrow: "EXIBIÇÃO  /  GAMEVISUAL" },
        { title: "Áudio", sub: "Efeitos de som para alto-falantes e microfone", eyebrow: "FX507VV  /  EFEITOS DE ÁUDIO" },
        { title: "Bateria", sub: "Energia, política de bateria e economia da RTX", eyebrow: "FX507VV  /  BATERIA" },
        { title: "Sistema", sub: "Informações do notebook e manutenção", eyebrow: "FX507VV  /  DEFINIÇÕES DO SISTEMA" },
        { title: "Atualizações", sub: "Pacotes do sistema e aplicativos", eyebrow: "UTILIDADES  /  ATUALIZAÇÕES" },
        { title: "Tela e brilho", sub: "Brilho da tela e atalho para perfis de cor", eyebrow: "EXIBIÇÃO  /  TELA E BRILHO" }
    ]

    // Navegação agrupada no espírito da sidebar original (Início, Notebook,
    // Exibição, Utilidades), sem itens de recursos inexistentes.
    readonly property var navGroups: [
        { label: "", items: [
            { page: 0, title: "Visão geral", iconName: "", iconOn: "", fallback: "go-home" }
        ] },
        { label: "NOTEBOOK", items: [
            { page: 1, title: "GPU e MUX", iconName: "gpu", iconOn: "gpu_on", fallback: "video-display" },
            { page: 2, title: "Desempenho", iconName: "perf", iconOn: "perf_on", fallback: "speedometer" },
            { page: 4, title: "Áudio", iconName: "speaker", iconOn: "speaker_on", fallback: "audio-volume-high" },
            { page: 5, title: "Bateria", iconName: "battery", iconOn: "battery_on", fallback: "battery-good" },
            { page: 6, title: "Sistema", iconName: "laptop", iconOn: "laptop_on", fallback: "computer" }
        ] },
        { label: "EXIBIÇÃO", items: [
            { page: 3, title: "GameVisual", iconName: "gamevisual", iconOn: "gamevisual_on", fallback: "preferences-desktop-display" },
            { page: 8, title: "Tela e brilho", iconName: "brightness", iconOn: "brightness_on", fallback: "brightness-high" }
        ] },
        { label: "UTILIDADES", items: [
            { page: 7, title: "Atualizações", iconName: "update", iconOn: "update_on", fallback: "system-software-update" }
        ] }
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
    function numComma(v, digits) {
        return Number(v || 0).toFixed(digits).replace(".", ",");
    }
    function deviceName() {
        var m = String(g(root.systemInfo, "model", "ASUS TUF Gaming F15 FX507VV"));
        return m.replace(/_FX507VV$/i, "").replace(/_/g, " ").trim();
    }
    function cpuModelText() {
        var s = String(g(root.mon, "cpu_model", "Intel Core i7-13620H"));
        s = s.replace(/\(R\)/g, "").replace(/\(TM\)/g, "").replace(/\s+/g, " ").trim();
        return s.length > 0 ? s : "Intel Core i7-13620H";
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
    function presetBlurb(n) {
        var map = {
            "Dolby-Balanced": "Equilíbrio entre voz, música e efeitos",
            "Dolby-Detailed": "Mais detalhes em vozes e sons agudos",
            "Dolby-Warm": "Som mais suave e encorpado",
            "Nothing": "Sem processamento de áudio",
            "Mic-Noise-Cancellation": "Reduz ruído de fundo em chamadas e gravações",
            "Mic-DeepFilterNet": "Redução de ruído avançada para vozes",
            "Mic-RNNoise": "Redução de ruído natural para chamadas"
        };
        return map[n] || "Preset de áudio do Easy Effects";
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
        if (root.cwIntegrated) return "RTX 4060 em economia";
        return "RTX 4060 disponível";
    }
    function gpuStateText() {
        if (root.dgpuEco) return "Em economia";
        if (root.muxState === "dgpu") return "Ativa no painel";
        if (root.cwIntegrated) return "Bloqueada";
        return "Disponível";
    }
    function profileExplanation() {
        if (root.profileNow === "performance") return "Mais desempenho para jogos e criação; ventoinhas mais fortes e maior consumo.";
        if (root.profileNow === "quiet") return "Menos ruído e consumo, ideal para bateria, leitura e escritório.";
        return "Equilíbrio entre ruído, temperatura e desempenho para o uso diário.";
    }
    function wakeTone(ok) { return ok === true ? root.cGreen : root.cAmber; }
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
    function fanRpm(which) {
        var hs = g(mon, "hwmon", []);
        for (var i = 0; i < hs.length; i++) {
            var name = String(hs[i].name || "").toLowerCase();
            if (name !== "asus") continue;
            var fs = hs[i].fans || [];
            for (var j = 0; j < fs.length; j++) {
                var lbl = String(fs[j].label || "").toLowerCase();
                if (lbl.indexOf(which) >= 0) {
                    var v = Number(fs[j].rpm || 0);
                    return v > 0 ? v : null;
                }
            }
        }
        return null;
    }
    function fanText(which) {
        var v = root.fanRpm(which);
        return v === null ? "Indisponível" : v + " RPM";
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
    function tempValue(which) {
        var t = root.tempFor(which);
        if (t !== null) return t + " °C";
        if (which === "gpu") {
            if (root.dgpuEco || root.cwIntegrated) return "Em economia";
            return "Indisponível";
        }
        return "Indisponível";
    }
    function tempLongText(which) {
        var t = root.tempFor(which);
        return t === null ? "Temperatura indisponível neste momento" : t + " °C";
    }
    function tempFractionValue(which) {
        var t = root.tempFor(which);
        if (t === null) return -1;
        return Math.max(0, Math.min(1, (t - 25) / 70));
    }
    function cpuFreqText() {
        var f = Number(g(root.mon, "cpu_freq_mhz", 0));
        return f > 0 ? f + " MHz" : "Indisponível";
    }
    function cpuLoadFraction() {
        var v = g(root.mon, "cpu_load_pct", null);
        return v === null ? -1 : Math.max(0, Math.min(1, Number(v) / 100));
    }
    function cpuLoadText() {
        var v = g(root.mon, "cpu_load_pct", null);
        return v === null ? "Indisponível" : numComma(v, 1) + "%";
    }
    function memUsedText() {
        var total = Number(g(root.mon, "mem_total_kb", 0));
        var avail = Number(g(root.mon, "mem_available_kb", 0));
        if (total <= 0) return "Indisponível";
        var used = Math.max(0, total - avail);
        return numComma(used / 1048576, 1) + " / " + numComma(total / 1048576, 1) + " GB";
    }
    function memUsedPctText() {
        return numComma(g(root.mon, "mem_used_pct", 0), 1) + "%";
    }
    function memFraction() {
        return Math.max(0, Math.min(1, Number(g(root.mon, "mem_used_pct", 0)) / 100));
    }
    function storageText() {
        var total = Number(g(root.mon, "storage_total_gb", 0));
        if (total <= 0) return "Indisponível";
        return numComma(g(root.mon, "storage_used_gb", 0), 1) + " / " + numComma(total, 1) + " GB";
    }
    function storageFraction() {
        var total = Number(g(root.mon, "storage_total_gb", 0));
        if (total <= 0) return -1;
        return Math.max(0, Math.min(1, Number(g(root.mon, "storage_used_pct", 0)) / 100));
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
        if (busy || !root.audioRunning || !root.effectsEnabled) return;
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
            Layout.preferredWidth: 224
            Layout.fillHeight: true
            color: root.cNav
            Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: "#232323" }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 3

                RowLayout {
                    Layout.fillWidth: true
                    Layout.bottomMargin: 12
                    spacing: 10
                    Rectangle {
                        width: 40; height: 40; radius: 2
                        color: root.cSelected
                        border.color: root.cAmberBorder
                        border.width: 1
                        Text { anchors.centerIn: parent; text: "T"; color: root.cAmber; font.pixelSize: 24; font.weight: Font.Black }
                    }
                    ColumnLayout {
                        spacing: 0
                        Text { text: "TUF CONTROL"; color: root.cText; font.pixelSize: 14; font.weight: Font.Bold; font.letterSpacing: 1.1 }
                        Text { text: "ASUS TUF Gaming F15"; color: root.cMuted; font.pixelSize: 10 }
                    }
                }

                Repeater {
                    model: root.navGroups
                    delegate: ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3
                        Layout.topMargin: modelData.label.length > 0 ? 9 : 0
                        Text {
                            visible: modelData.label.length > 0
                            Layout.fillWidth: true
                            Layout.leftMargin: 10
                            text: modelData.label
                            color: "#757575"
                            font.pixelSize: 9
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.1
                        }
                        Repeater {
                            model: root.navGroups[index].items
                            delegate: Rectangle {
                                id: navItem
                                readonly property bool activeItem: root.currentPage === modelData.page
                                Layout.fillWidth: true
                                Layout.preferredHeight: 36
                                radius: 2
                                color: activeItem ? root.cSelected : (navMouse.containsMouse ? "#202020" : "transparent")
                                border.color: activeItem ? "#3A2C17" : "transparent"
                                border.width: activeItem ? 1 : 0
                                Rectangle {
                                    visible: navItem.activeItem
                                    width: 3; height: parent.height
                                    anchors.left: parent.left
                                    color: root.cAmber
                                }
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12; anchors.rightMargin: 6
                                    spacing: 10
                                    AppIcon {
                                        implicitWidth: 19; implicitHeight: 19
                                        name: modelData.iconName
                                        activeName: modelData.iconOn
                                        active: navItem.activeItem
                                        fallback: modelData.fallback
                                        color: navItem.activeItem ? root.cAmber : "#C8C8C8"
                                    }
                                    Text {
                                        text: modelData.title
                                        color: navItem.activeItem ? root.cText : "#BEBEBE"
                                        font.pixelSize: 13
                                        font.weight: navItem.activeItem ? Font.DemiBold : Font.Normal
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                    }
                                }
                                MouseArea {
                                    id: navMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.currentPage = modelData.page
                                }
                            }
                        }
                    }
                }

                Item { Layout.fillHeight: true }

                Rectangle { Layout.fillWidth: true; height: 1; color: "#252525" }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Rectangle { width: 7; height: 7; radius: 3.5; color: root.backendError.length === 0 ? root.cGreen : root.cRed }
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
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 68
                color: root.cBg
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: "#1F1F1F" }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 28; anchors.rightMargin: 28
                    spacing: 12
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            text: root.pages[root.currentPage].eyebrow
                            color: root.cAmber
                            font.pixelSize: 9
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.2
                        }
                        Text {
                            text: root.pages[root.currentPage].title
                            color: root.cText
                            font.pixelSize: 24
                            font.weight: Font.Bold
                        }
                        Text {
                            text: root.pages[root.currentPage].sub
                            color: root.cText2
                            font.pixelSize: 11
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }
                    Text {
                        visible: root.busy
                        text: root.busyText
                        color: root.cAmber
                        font.pixelSize: 11
                        elide: Text.ElideRight
                        Layout.maximumWidth: 240
                    }
                    RowLayout {
                        spacing: 12
                        Text {
                            text: (root.power.on_ac === true ? "Na tomada" : "Na bateria") + "  •  " + root.profileLabel(root.profileNow)
                            color: root.cText2
                            font.pixelSize: 12
                        }
                        AppButton {
                            text: "Atualizar"
                            iconName: "refresh"
                            iconFallback: "view-refresh"
                            variant: "ghost"
                            enabled: !root.busy
                            onClicked: root.refresh()
                        }
                    }
                }
            }

            // Aviso persistente apenas quando o serviço está fora
            Rectangle {
                visible: root.backendError.length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: visible ? 34 : 0
                color: "#2A1616"
                Text {
                    anchors.fill: parent; anchors.leftMargin: 28; anchors.rightMargin: 28
                    verticalAlignment: Text.AlignVCenter
                    text: root.backendError
                    color: "#FFD1D1"; font.pixelSize: 12; elide: Text.ElideRight
                }
            }

            StackLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                currentIndex: root.currentPage

                // ================= 0: VISÃO GERAL =================
                C.ScrollView {
                    id: page0; clip: true; contentWidth: availableWidth
                    C.ScrollBar.vertical.policy: C.ScrollBar.AsNeeded
                    ColumnLayout {
                        width: page0.availableWidth - 56; x: 28; y: 20; spacing: 16

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 22

                            // Identidade do notebook + ilustração vetorial própria
                            ColumnLayout {
                                Layout.preferredWidth: 360
                                Layout.alignment: Qt.AlignTop
                                spacing: 6

                                Canvas {
                                    id: heroArt
                                    Layout.preferredWidth: 330
                                    Layout.preferredHeight: 188
                                    Layout.alignment: Qt.AlignHCenter
                                    onWidthChanged: requestPaint()
                                    onHeightChanged: requestPaint()
                                    onPaint: {
                                        var ctx = getContext("2d");
                                        var w = width, h = height;
                                        ctx.clearRect(0, 0, w, h);

                                        // base do notebook
                                        ctx.beginPath();
                                        ctx.moveTo(w * 0.22, h * 0.72);
                                        ctx.lineTo(w * 0.78, h * 0.72);
                                        ctx.lineTo(w * 0.87, h * 0.83);
                                        ctx.lineTo(w * 0.13, h * 0.83);
                                        ctx.closePath();
                                        ctx.fillStyle = "#1A1A1A";
                                        ctx.fill();
                                        ctx.strokeStyle = "#5C5C5C";
                                        ctx.lineWidth = 1.5;
                                        ctx.stroke();

                                        // tela
                                        ctx.fillStyle = "#141414";
                                        ctx.strokeStyle = "#6E6E6E";
                                        ctx.lineWidth = 1.5;
                                        ctx.beginPath();
                                        ctx.rect(w * 0.21, h * 0.09, w * 0.58, h * 0.60);
                                        ctx.fill();
                                        ctx.stroke();
                                        ctx.fillStyle = "#0B0B0B";
                                        ctx.fillRect(w * 0.235, h * 0.12, w * 0.53, h * 0.54);

                                        // painéis geométricos abstratos (arte própria, sem logos)
                                        ctx.fillStyle = "rgba(255,176,0,0.16)";
                                        ctx.beginPath();
                                        ctx.moveTo(w * 0.34, h * 0.18);
                                        ctx.lineTo(w * 0.46, h * 0.18);
                                        ctx.lineTo(w * 0.36, h * 0.52);
                                        ctx.lineTo(w * 0.24, h * 0.52);
                                        ctx.closePath();
                                        ctx.fill();
                                        ctx.fillStyle = "rgba(255,255,255,0.07)";
                                        ctx.beginPath();
                                        ctx.moveTo(w * 0.50, h * 0.18);
                                        ctx.lineTo(w * 0.64, h * 0.18);
                                        ctx.lineTo(w * 0.58, h * 0.48);
                                        ctx.lineTo(w * 0.44, h * 0.48);
                                        ctx.closePath();
                                        ctx.fill();
                                        ctx.fillStyle = "rgba(255,255,255,0.035)";
                                        ctx.beginPath();
                                        ctx.moveTo(w * 0.67, h * 0.18);
                                        ctx.lineTo(w * 0.76, h * 0.18);
                                        ctx.lineTo(w * 0.76, h * 0.44);
                                        ctx.lineTo(w * 0.63, h * 0.44);
                                        ctx.closePath();
                                        ctx.fill();

                                        // três traços oblíquos âmbar na base da tela
                                        ctx.strokeStyle = "#C9861A";
                                        ctx.lineWidth = 2;
                                        for (var k = 0; k < 3; k++) {
                                            ctx.beginPath();
                                            ctx.moveTo(w * (0.28 + k * 0.035), h * 0.59);
                                            ctx.lineTo(w * (0.31 + k * 0.035), h * 0.53);
                                            ctx.stroke();
                                        }

                                        // teclado simplificado
                                        ctx.strokeStyle = "rgba(255,176,0,0.30)";
                                        ctx.lineWidth = 1;
                                        for (var r = 0; r < 3; r++) {
                                            var yy = h * (0.745 + r * 0.022);
                                            ctx.beginPath();
                                            ctx.moveTo(w * 0.25, yy);
                                            ctx.lineTo(w * 0.75, yy);
                                            ctx.stroke();
                                        }
                                        for (var c = 0; c < 12; c++) {
                                            var xx = w * (0.25 + c * 0.045);
                                            ctx.beginPath();
                                            ctx.moveTo(xx, h * 0.735);
                                            ctx.lineTo(xx - w * 0.02, h * 0.795);
                                            ctx.stroke();
                                        }
                                        ctx.strokeStyle = "rgba(255,255,255,0.12)";
                                        ctx.lineWidth = 1.5;
                                        ctx.beginPath();
                                        ctx.moveTo(w * 0.56, h * 0.87);
                                        ctx.lineTo(w * 0.72, h * 0.87);
                                        ctx.stroke();
                                    }
                                }

                                Text {
                                    text: "ASUS TUF GAMING F15"
                                    color: root.cAmber
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                    font.letterSpacing: 1.4
                                    Layout.alignment: Qt.AlignHCenter
                                }
                                Text {
                                    text: root.deviceName()
                                    color: root.cText
                                    font.pixelSize: 21
                                    font.weight: Font.Bold
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.Wrap
                                    Layout.fillWidth: true
                                }
                                Text {
                                    text: root.cpuModelText() + "  •  RTX 4060 Laptop GPU"
                                    color: root.cText2
                                    font.pixelSize: 11
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.Wrap
                                    Layout.fillWidth: true
                                }
                                RowLayout {
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.topMargin: 4
                                    spacing: 10
                                    Pill {
                                        label: root.power.on_ac === true ? "NA TOMADA" : "NA BATERIA"
                                        tone: root.cAmber
                                    }
                                    Text {
                                        text: "Bateria: " + g(root.bat, "capacity", "—") + "%"
                                        color: root.cText
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                    }
                                }
                                RowLayout {
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.topMargin: 4
                                    spacing: 8
                                    AppButton { text: "GPU e MUX"; iconName: "gpu"; iconFallback: "video-display"; variant: "ghost"; onClicked: root.currentPage = 1 }
                                    AppButton { text: "Desempenho"; iconName: "perf"; iconFallback: "speedometer"; variant: "ghost"; onClicked: root.currentPage = 2 }
                                    AppButton { text: "Bateria"; iconName: "battery"; iconFallback: "battery-good"; variant: "ghost"; onClicked: root.currentPage = 5 }
                                }
                            }

                            // Monitores 2×2 no estilo do dashboard original
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignTop
                                spacing: 10
                                RowLayout {
                                    Layout.fillWidth: true
                                    SectionTitle { title: "Utilização do sistema" }
                                    Item { Layout.fillWidth: true }
                                    Text {
                                        visible: root.lastRefresh.length > 0
                                        text: "Atualizado " + root.lastRefresh
                                        color: root.cMuted
                                        font.pixelSize: 10
                                    }
                                }
                                GridLayout {
                                    Layout.fillWidth: true
                                    columns: 2
                                    columnSpacing: 14
                                    rowSpacing: 14

                                    MonitorGroup {
                                        Layout.fillWidth: true
                                        title: "CPU"
                                        MetricRow {
                                            Layout.fillWidth: true
                                            label: "Temperatura"
                                            value: root.tempValue("cpu")
                                            fraction: root.tempFractionValue("cpu")
                                        }
                                        MetricRow { Layout.fillWidth: true; label: "Frequência"; value: root.cpuFreqText() }
                                        MetricRow {
                                            Layout.fillWidth: true
                                            label: "Carga do sistema"
                                            value: root.cpuLoadText()
                                            fraction: root.cpuLoadFraction()
                                        }
                                        MetricRow { Layout.fillWidth: true; label: "Núcleos"; value: String(g(root.mon, "cpu_count", "—")) }
                                    }
                                    MonitorGroup {
                                        Layout.fillWidth: true
                                        title: "GPU"
                                        MetricRow { Layout.fillWidth: true; label: "Estado"; value: root.gpuStateText() }
                                        MetricRow { Layout.fillWidth: true; label: "Temperatura"; value: root.tempValue("gpu") }
                                        MetricRow { Layout.fillWidth: true; label: "Placa"; value: "RTX 4060 • 8 GB" }
                                        MetricRow { Layout.fillWidth: true; label: "Painel"; value: root.muxState === "dgpu" ? "RTX 4060" : "Intel" }
                                    }
                                    MonitorGroup {
                                        Layout.fillWidth: true
                                        title: "Ventoinhas"
                                        MetricRow { Layout.fillWidth: true; label: "Ventoinha CPU"; value: root.fanText("cpu") }
                                        MetricRow { Layout.fillWidth: true; label: "Ventoinha GPU"; value: root.fanText("gpu") }
                                        MetricRow { Layout.fillWidth: true; label: "Perfil ativo"; value: root.profileLabel(root.profileNow) }
                                    }
                                    MonitorGroup {
                                        Layout.fillWidth: true
                                        title: "Memória"
                                        MetricRow {
                                            Layout.fillWidth: true
                                            label: "RAM"
                                            value: root.memUsedText()
                                            fraction: root.memFraction()
                                        }
                                        MetricRow {
                                            Layout.fillWidth: true
                                            label: "Armazenamento"
                                            value: root.storageText()
                                            fraction: root.storageFraction()
                                        }
                                        MetricRow { Layout.fillWidth: true; label: "Uso de RAM"; value: root.memUsedPctText() }
                                    }
                                }
                            }
                        }

                        // Faixa de modo de operação (perfis) como no rodapé do Home original
                        Card {
                            Layout.fillWidth: true
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                SectionTitle { title: "Modo de operação" }
                                Item { Layout.fillWidth: true }
                                Text {
                                    text: "Política automática: " + (root.policyAutoEnabled ? "ativada" : "desligada")
                                    color: root.cMuted
                                    font.pixelSize: 11
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.topMargin: 4
                                spacing: 10
                                ProfileOption {
                                    Layout.fillWidth: true
                                    title: "Silencioso"
                                    iconName: "silence"; iconOn: "silence_on"; iconFallback: "audio-volume-low"
                                    active: root.profileNow === "quiet"
                                    onClicked: root.runProfile("Quiet")
                                }
                                ProfileOption {
                                    Layout.fillWidth: true
                                    title: "Equilibrado"
                                    iconName: "balanced"; iconOn: "balanced_on"; iconFallback: "speedometer"
                                    active: root.profileNow === "balanced"
                                    onClicked: root.runProfile("Balanced")
                                }
                                ProfileOption {
                                    Layout.fillWidth: true
                                    title: "Desempenho"
                                    iconName: "perf"; iconOn: "perf_on"; iconFallback: "media-playback-start"
                                    active: root.profileNow === "performance"
                                    onClicked: root.runProfile("Performance")
                                }
                            }
                        }
                    }
                }

                // ================= 1: GPU E MUX =================
                C.ScrollView {
                    id: page1; clip: true; contentWidth: availableWidth
                    C.ScrollBar.vertical.policy: C.ScrollBar.AsNeeded
                    ColumnLayout {
                        width: page1.availableWidth - 56; x: 28; y: 20; spacing: 16

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                Text { text: "Modo atual: " + root.modeDisplay(); color: root.cText; font.pixelSize: 20; font.weight: Font.DemiBold }
                                Text { text: root.modeSummary(); color: root.cText2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true }
                            }
                            Pill { label: "PAINEL: " + (root.muxState === "dgpu" ? "RTX 4060" : "INTEL"); tone: root.cAmber }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 14
                            ModeTile {
                                Layout.fillWidth: true
                                title: "Ultimate"
                                subtitle: "Tela ligada direto na RTX 4060"
                                icon: "gpu_ultimate"; iconOn: "gpu_ultimate_on"; iconFallback: "video-display"
                                diagramMode: "ultimate"
                                active: root.muxState === "dgpu"
                                bullets: ["Maior desempenho em jogos e criação", "Mais consumo de energia — ideal na tomada"]
                                buttonText: root.muxState === "dgpu" ? "Em uso" : "Ativar Ultimate"
                                buttonVariant: "danger"
                                buttonEnabled: !root.busy && root.muxState !== "dgpu" && !root.cwIntegrated
                                disabledReason: root.cwIntegrated ? "Volte ao Standard e libere a RTX 4060 antes de ativar o Ultimate." : ""
                                onClicked: root.activateUltimate()
                            }
                            ModeTile {
                                Layout.fillWidth: true
                                title: "Standard"
                                subtitle: "Tela na Intel; RTX 4060 sob demanda"
                                icon: "gpu_standard"; iconOn: "gpu_standard_on"; iconFallback: "computer"
                                diagramMode: "standard"
                                active: root.muxState !== "dgpu" && !root.cwIntegrated && !root.dgpuEco
                                bullets: ["Equilíbrio para o uso diário", "A RTX pode ser usada por jogos e aplicativos"]
                                buttonText: root.muxState === "dgpu" ? "Voltar ao Standard" : (root.cwIntegrated ? "Liberar RTX 4060" : "Em uso")
                                buttonEnabled: !root.busy && (root.muxState === "dgpu" || root.cwIntegrated || root.dgpuEco)
                                onClicked: root.activateStandard()
                            }
                            ModeTile {
                                Layout.fillWidth: true
                                title: "Eco"
                                subtitle: "RTX 4060 bloqueada para economizar"
                                icon: "gpu_eco"; iconOn: "gpu_eco_on"; iconFallback: "battery-good"
                                diagramMode: "eco"
                                active: root.muxState !== "dgpu" && root.cwIntegrated
                                bullets: ["Menor consumo, temperatura e ruído", "Desempenho gráfico reduzido"]
                                buttonText: root.muxState === "dgpu" ? "Indisponível no Ultimate" : (root.cwIntegrated ? "Em uso" : "Ativar Eco")
                                buttonEnabled: !root.busy && root.muxState !== "dgpu" && !root.cwIntegrated
                                disabledReason: root.muxState === "dgpu" ? "Volte ao Standard para escolher Eco." : ""
                                onClicked: root.activateEco()
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 16
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "O que acontece ao trocar o painel"
                                subtitle: "Troca ao vivo entre Intel e RTX 4060"
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 12
                                    Rectangle {
                                        Layout.fillWidth: true; Layout.preferredHeight: 76; radius: 2
                                        color: root.muxState === "igpu" ? root.cSelected : "#111111"
                                        border.color: root.muxState === "igpu" ? root.cAmberBorder : root.cBorder
                                        border.width: 1
                                        RowLayout {
                                            anchors.centerIn: parent; spacing: 8
                                            AppIcon { name: "laptop"; fallback: "computer"; active: root.muxState === "igpu"; implicitWidth: 22; implicitHeight: 22; color: "#C8C8C8" }
                                            ColumnLayout { spacing: 1
                                                Text { text: "Intel UHD"; color: root.cText; font.pixelSize: 14; font.weight: Font.DemiBold }
                                                Text { text: root.muxState === "igpu" ? "Conectada" : "Em espera"; color: root.cText2; font.pixelSize: 10 }
                                            }
                                        }
                                    }
                                    Text { text: "⇄"; color: root.cAmber; font.pixelSize: 22 }
                                    Rectangle {
                                        Layout.fillWidth: true; Layout.preferredHeight: 76; radius: 2
                                        color: root.muxState === "dgpu" ? root.cSelected : "#111111"
                                        border.color: root.muxState === "dgpu" ? root.cAmberBorder : root.cBorder
                                        border.width: 1
                                        RowLayout {
                                            anchors.centerIn: parent; spacing: 8
                                            AppIcon { name: "gpu"; fallback: "video-display"; active: root.muxState === "dgpu"; implicitWidth: 22; implicitHeight: 22; color: "#C8C8C8" }
                                            ColumnLayout { spacing: 1
                                                Text { text: "RTX 4060"; color: root.cText; font.pixelSize: 14; font.weight: Font.DemiBold }
                                                Text { text: root.muxState === "dgpu" ? "Conectada" : "Em espera"; color: root.cText2; font.pixelSize: 10 }
                                            }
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
                                    text: "A RTX 4060 está no modo Eco; libere-a no cartão Standard antes de mover o painel para ela."
                                    color: root.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                            }
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Economia da RTX 4060"
                                subtitle: "Estado da placa e Eco ao iniciar"
                                Text { text: root.gpuEconomyLabel(); color: root.cText; font.pixelSize: 20; font.weight: Font.DemiBold }
                                Text {
                                    text: root.ecoEnabled
                                          ? (root.ecoEffective ? "O Eco ao iniciar está ativo e a RTX 4060 entra em economia máxima desde a inicialização." : "O Eco ao iniciar está ativado; é necessário reiniciar para entrar em vigor.")
                                          : "Para a RTX 4060 economizar ao máximo desde a inicialização, ative o Eco ao iniciar. É necessário reiniciar para aplicar."
                                    color: root.cText2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 8
                                    Pill { visible: root.ecoEnabled; label: root.ecoEffective ? "ECONOMIA MÁXIMA ATIVA" : "REQUER REINICIALIZAÇÃO"; tone: root.cAmber }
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
                        width: page2.availableWidth - 56; x: 28; y: 20; spacing: 16

                        RowLayout {
                            Layout.fillWidth: true
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                Text { text: "Perfil ativo: " + root.profileLabel(root.profileNow); color: root.cText; font.pixelSize: 20; font.weight: Font.DemiBold }
                                Text { text: root.profileExplanation(); color: root.cText2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true }
                            }
                            Pill { label: root.power.on_ac === true ? "NA TOMADA" : "NA BATERIA"; tone: root.cAmber }
                        }

                        RowLayout {
                            Layout.fillWidth: true; spacing: 14
                            ModeTile {
                                Layout.fillWidth: true
                                title: "Silencioso"; subtitle: "Menos ruído e consumo"
                                icon: "silence"; iconOn: "silence_on"; iconFallback: "audio-volume-low"
                                active: root.profileNow === "quiet"
                                buttonVariant: "ghost"
                                bullets: ["Ventoinhas mais suaves", "Ideal para bateria, leitura e escritório", "Compromisso: menos desempenho máximo"]
                                buttonText: root.profileNow === "quiet" ? "Em uso" : "Usar Silencioso"
                                buttonEnabled: !root.busy && root.profileNow !== "quiet"
                                onClicked: root.runProfile("Quiet")
                            }
                            ModeTile {
                                Layout.fillWidth: true
                                title: "Equilibrado"; subtitle: "Recomendado para o dia a dia"
                                icon: "balanced"; iconOn: "balanced_on"; iconFallback: "speedometer"
                                active: root.profileNow === "balanced"
                                badgeText: "RECOMENDADO"
                                bullets: ["Equilíbrio entre ruído e desempenho", "Bom para navegar, trabalhar e estudar", "Compromisso: desempenho moderado"]
                                buttonText: root.profileNow === "balanced" ? "Em uso" : "Usar Equilibrado"
                                buttonEnabled: !root.busy && root.profileNow !== "balanced"
                                onClicked: root.runProfile("Balanced")
                            }
                            ModeTile {
                                Layout.fillWidth: true
                                title: "Desempenho"; subtitle: "Para jogos e criação"
                                icon: "perf"; iconOn: "perf_on"; iconFallback: "media-playback-start"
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
                                title: "Temperatura"; subtitle: "Processador e placa de vídeo"
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 24
                                    MetricRow {
                                        Layout.fillWidth: true
                                        label: "CPU"
                                        value: root.tempValue("cpu")
                                        fraction: root.tempFractionValue("cpu")
                                    }
                                    MetricRow {
                                        Layout.fillWidth: true
                                        label: "GPU"
                                        value: root.tempValue("gpu")
                                        fraction: root.tempFractionValue("gpu")
                                    }
                                }
                                Text { text: "Leituras atualizadas automaticamente" + (root.lastRefresh.length > 0 ? " • " + root.lastRefresh : ""); color: root.cMuted; font.pixelSize: 11 }
                            }
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Ventoinhas"; subtitle: "Rotação atual quando disponível"
                                MetricRow { Layout.fillWidth: true; label: "Ventoinha CPU"; value: root.fanText("cpu") }
                                MetricRow { Layout.fillWidth: true; label: "Ventoinha GPU"; value: root.fanText("gpu") }
                                Text { visible: root.fanRpm("cpu") === null && root.fanRpm("gpu") === null; text: "Leituras de ventoinha indisponíveis neste momento."; color: root.cMuted; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true }
                            }
                        }

                        Card {
                            Layout.fillWidth: true
                            title: "Automação da energia"; subtitle: "Perfil conforme a fonte de energia"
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
                                Pill { label: root.policyAutoEnabled ? "AUTOMÁTICO ATIVADO" : "AUTOMÁTICO DESLIGADO"; tone: root.policyAutoEnabled ? root.cAmber : root.cMuted }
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
                        width: page3.availableWidth - 56; x: 28; y: 20; spacing: 16
                        Card {
                            Layout.fillWidth: true
                            title: "GameVisual"; subtitle: "Perfis de cor próprios do TUF Control (LUTs reais)"
                            icon: "gamevisual"; iconFallback: "preferences-desktop-display"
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
                                SectionTitle { title: modelData }
                                GridLayout {
                                    Layout.fillWidth: true; columns: 3; columnSpacing: 14; rowSpacing: 14
                                    Repeater {
                                        model: root.groupModes(modelData)
                                        delegate: Rectangle {
                                            Layout.fillWidth: true; implicitHeight: 232; radius: 2
                                            color: root.gvMode === modelData.id ? root.cSelected : root.cPanel
                                            border.color: root.gvMode === modelData.id ? root.cAmberBorder : root.cBorder
                                            border.width: 1
                                            ColumnLayout {
                                                anchors.fill: parent; anchors.margins: 15; spacing: 8
                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    Text { text: modelData.label; color: root.cText; font.pixelSize: 16; font.weight: Font.DemiBold; Layout.fillWidth: true; elide: Text.ElideRight }
                                                    Pill { visible: root.gvMode === modelData.id; label: "EM USO"; tone: root.cAmber }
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
                        width: page4.availableWidth - 56; x: 28; y: 20; spacing: 16

                        Card {
                            Layout.fillWidth: true
                            title: "Efeitos de áudio (Easy Effects)"; subtitle: "Som dos alto-falantes e do microfone"
                            icon: "speaker"; iconFallback: "audio-volume-high"
                            RowLayout {
                                Layout.fillWidth: true; spacing: 12
                                Text {
                                    text: !root.audioRunning ? "O serviço de efeitos de áudio não está disponível" :
                                          (root.effectsEnabled ? "Efeitos ativos" : "Efeitos desativados temporariamente")
                                    color: (!root.audioRunning || !root.effectsEnabled) ? root.cAmber : root.cText
                                    font.pixelSize: 19; font.weight: Font.DemiBold; Layout.fillWidth: true; wrapMode: Text.Wrap
                                }
                                AppButton {
                                    text: root.effectsEnabled ? "Desativar efeitos temporariamente" : "Reativar efeitos"
                                    variant: root.effectsEnabled ? "ghost" : "primary"
                                    enabled: !root.busy && root.audioRunning
                                    onClicked: root.toggleBypass()
                                }
                                AppButton { text: "Atualizar"; iconName: "refresh"; iconFallback: "view-refresh"; variant: "ghost"; enabled: !root.busy; onClicked: root.refreshAudio() }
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
                            Text {
                                visible: root.audioRunning && !root.effectsEnabled
                                text: "Os efeitos estão desativados temporariamente. Reative-os para escolher um preset de som."
                                color: root.cAmber; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true; spacing: 16
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Alto-falantes"; subtitle: "Escolha o som para músicas, filmes e jogos"
                                icon: "speaker"; iconFallback: "audio-volume-high"
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 6
                                    Repeater {
                                        model: g(root.activeAudio(), "output_presets", [])
                                        delegate: PresetRow {
                                            Layout.fillWidth: true
                                            title: root.friendlyPreset(modelData)
                                            blurb: root.presetBlurb(modelData)
                                            selected: root.activeOut() === modelData
                                            available: !root.busy && root.audioRunning && root.effectsEnabled
                                            onActivated: root.loadAudioPreset(modelData)
                                        }
                                    }
                                }
                                Text {
                                    visible: !root.activeOut()
                                    text: "Nenhum preset de saída selecionado."
                                    color: root.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                            }
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Microfone"; subtitle: "Redução de ruído para chamadas e gravações"
                                icon: "mic"; iconFallback: "audio-input-microphone"
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 6
                                    Repeater {
                                        model: g(root.activeAudio(), "input_presets", [])
                                        delegate: PresetRow {
                                            Layout.fillWidth: true
                                            title: root.friendlyPreset(modelData)
                                            blurb: root.presetBlurb(modelData)
                                            selected: root.activeIn() === modelData
                                            available: !root.busy && root.audioRunning && root.effectsEnabled
                                            onActivated: root.loadAudioPreset(modelData)
                                        }
                                    }
                                }
                                Text {
                                    visible: !root.activeIn()
                                    text: "Nenhum preset de microfone selecionado."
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
                        width: page5.availableWidth - 56; x: 28; y: 20; spacing: 16

                        RowLayout {
                            Layout.fillWidth: true; spacing: 16
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Bateria"; subtitle: "Carga e fonte de energia"
                                icon: "battery"; iconFallback: "battery-good"
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 14
                                    Text { text: g(root.bat, "capacity", "—") + "%"; color: root.cText; font.pixelSize: 46; font.weight: Font.Black }
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 5
                                        Pill { label: root.power.on_ac === true ? "CONECTADO À TOMADA" : "NA BATERIA"; tone: root.cAmber }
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
                                title: "Economia da RTX 4060"; subtitle: "Consumo da placa de vídeo"
                                icon: "gpu"; iconFallback: "video-display"
                                Text { text: root.gpuEconomyLabel(); color: root.cText; font.pixelSize: 20; font.weight: Font.DemiBold }
                                Text {
                                    text: root.dgpuEco ? "A RTX 4060 está em economia máxima neste momento." :
                                          (root.cwIntegrated ? "A RTX 4060 está bloqueada para novos usos e economiza energia." :
                                          "A RTX 4060 ainda pode estar consumindo energia. Para economizar ao máximo, ative o Eco ao iniciar e reinicie.")
                                    color: root.cText2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                                Pill { label: root.cwIntegrated ? "MODO ECONÔMICO ATIVO" : "RTX DISPONÍVEL"; tone: root.cwIntegrated ? root.cAmber : root.cMuted }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true; spacing: 16
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Política de energia"; subtitle: "Escolha manual ou automática"
                                Text {
                                    text: "Na bateria: perfil Silencioso e RTX 4060 bloqueada.\nNa tomada: perfil Desempenho e RTX 4060 liberada."
                                    color: root.cText2; font.pixelSize: 13; wrapMode: Text.Wrap; Layout.fillWidth: true; lineHeight: 1.35
                                }
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 8
                                    AppButton { text: "Aplicar agora"; variant: "primary"; enabled: !root.busy; onClicked: root.runHelper("Aplicar modo otimizado", ["policy", "--execute"]) }
                                    Pill { label: root.policyAutoEnabled ? "AUTOMÁTICO ATIVADO" : "AUTOMÁTICO DESLIGADO"; tone: root.policyAutoEnabled ? root.cAmber : root.cMuted }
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
                                title: "Eco ao iniciar"; subtitle: "Economia máxima desde a inicialização"
                                icon: "power_saving"; iconFallback: "battery-good"
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 8
                                    Pill { label: root.ecoEnabled ? "ATIVADO" : "DESLIGADO"; tone: root.ecoEnabled ? root.cAmber : root.cMuted }
                                    Pill { visible: root.ecoEnabled && !root.ecoEffective; label: "REQUER REINICIALIZAÇÃO"; tone: root.cAmber }
                                    Pill { visible: root.ecoEffective; label: "ATIVO AGORA"; tone: root.cAmber }
                                }
                                Text {
                                    text: "Com o Eco ao iniciar, o notebook começa com a RTX 4060 bloqueada e em economia máxima, ideal para usar na bateria. É necessário reiniciar para aplicar e a configuração atual será preservada para poder ser desfeita."
                                    color: root.cText2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                                }
                                AppButton {
                                    text: root.ecoEnabled ? "Desativar Eco ao iniciar" : "Ativar Eco ao iniciar"
                                    variant: root.ecoEnabled ? "ghost" : "primary"
                                    enabled: !root.busy
                                    onClicked: root.openEcoConfirm(!root.ecoEnabled)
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
                        width: page6.availableWidth - 56; x: 28; y: 20; spacing: 16

                        RowLayout {
                            Layout.fillWidth: true; spacing: 16
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Sobre este notebook"; subtitle: "Informações básicas do dispositivo"
                                icon: "laptop"; iconFallback: "computer"
                                MetricRow { Layout.fillWidth: true; label: "Modelo"; value: root.deviceName() }
                                MetricRow { Layout.fillWidth: true; label: "BIOS"; value: g(root.systemInfo, "bios", "—") }
                                MetricRow { Layout.fillWidth: true; label: "Sistema"; value: "CachyOS / Linux" }
                                MetricRow { Layout.fillWidth: true; label: "Driver de vídeo"; value: root.driverCompatible ? "Compatível" : "Verificar" }
                                AppButton { text: "Copiar informações básicas"; variant: "ghost"; enabled: !root.busy; onClicked: root.copyDeviceInfo() }
                            }
                            Card {
                                Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                                title: "Suspensão e retorno"; subtitle: "Configuração para suspender e acordar"
                                icon: "refresh"; iconFallback: "system-run"
                                highlight: root.wake.ok !== true
                                Text { text: root.wakeSummary(); color: root.wake.ok === true ? root.cText : root.cAmber; font.pixelSize: 20; font.weight: Font.DemiBold }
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
                            title: "Manutenção e suporte"; subtitle: "Verificação completa e ferramentas de diagnóstico"
                            icon: "settings"; iconFallback: "system-run"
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
                            title: "Avançado"; subtitle: "Informações técnicas apenas para suporte"
                            icon: "info"; iconFallback: "dialog-information"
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
                                color: root.cSunken; radius: 2; border.color: root.cBorder; border.width: 1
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
                        width: page7.availableWidth - 56; x: 28; y: 20; spacing: 16
                        Card {
                            Layout.fillWidth: true
                            title: "Atualizações"; subtitle: "Pacotes do sistema e aplicativos"
                            icon: "update"; iconFallback: "system-software-update"
                            RowLayout {
                                Layout.fillWidth: true
                                Text { text: "Verifique atualizações disponíveis com segurança."; color: root.cText; font.pixelSize: 16; font.weight: Font.DemiBold; Layout.fillWidth: true; wrapMode: Text.Wrap }
                                AppButton { text: "Verificar agora"; iconName: "refresh"; iconFallback: "view-refresh"; variant: "primary"; enabled: !root.busy; onClicked: root.runCheckUpdates() }
                            }
                            Text {
                                text: "Atualizações de BIOS e EC (firmware) não são instaladas por este painel. Siga o procedimento oficial da ASUS (MyASUS ou EZ Flash em um ambiente Windows compatível), sempre com o carregador conectado."
                                color: root.cAmber; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true; lineHeight: 1.3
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
                                title: "Sistema Linux"; subtitle: "Pacotes oficiais e AUR"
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
                                title: "Aplicativos Flatpak"; subtitle: "Programas instalados pelo Flatpak"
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
                            title: "Detalhes da verificação"; subtitle: "Lista de pacotes encontrados"
                            AppButton { text: root.showUpdateDetails ? "Ocultar detalhes" : "Ver detalhes"; variant: "quiet"; onClicked: root.showUpdateDetails = !root.showUpdateDetails }
                            Text {
                                visible: root.showUpdateDetails && root.updates.pacman && root.updates.pacman.lines
                                text: root.updates.pacman && root.updates.pacman.lines ? (root.updates.pacman.lines.slice(0, 40).join("\n") || "Nenhuma atualização pendente.") : ""
                                color: root.cText2; font.pixelSize: 11; wrapMode: Text.WrapAnywhere; Layout.fillWidth: true; lineHeight: 1.3
                            }
                            Text {
                                visible: root.showUpdateDetails && root.updates.flatpak && root.updates.flatpak.apps
                                text: root.updates.flatpak && root.updates.flatpak.apps ? (root.updates.flatpak.apps.join("\n") || "Nenhum aplicativo Flatpak pendente.") : ""
                                color: root.cText2; font.pixelSize: 11; wrapMode: Text.WrapAnywhere; Layout.fillWidth: true; lineHeight: 1.3
                            }
                        }
                    }
                }

                // ================= 8: TELA E BRILHO (SECUNDÁRIO) =================
                C.ScrollView {
                    id: page8; clip: true; contentWidth: availableWidth
                    C.ScrollBar.vertical.policy: C.ScrollBar.AsNeeded
                    ColumnLayout {
                        width: page8.availableWidth - 56; x: 28; y: 20; spacing: 16

                        Card {
                            Layout.fillWidth: true
                            title: "Brilho da tela"; subtitle: "Ajuste de exibição independente do GameVisual"
                            icon: "brightness"; iconFallback: "brightness-high"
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
                                            width: parent.width; height: 5
                                            color: "#0A0A0A"; border.color: "#2A2A2A"; border.width: 1
                                        }
                                        Rectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: parent.width * brightnessSlider.ratio; height: 5
                                            color: brightnessSlider.enabled ? root.cAmber : "#4A463E"
                                        }
                                        Rectangle {
                                            x: Math.max(0, Math.min(brightnessSlider.width - width, brightnessSlider.width * brightnessSlider.ratio - width / 2))
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 16; height: 16; radius: 2
                                            color: brightnessSlider.enabled ? "#F2F2F2" : "#6A6A6A"
                                            border.color: brightnessSlider.activeFocus ? root.cFocus : root.cAmber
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
                                        color: root.cAmber; font.pixelSize: 12; wrapMode: Text.Wrap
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
                            title: "Perfis de cor"; subtitle: "Aparência da tela para jogos, filmes e leitura"
                            icon: "gamevisual"; iconFallback: "preferences-desktop-display"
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

    // Toast contextual
    Rectangle {
        visible: root.toastVisible
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 26
        anchors.bottomMargin: 24
        width: Math.min(540, Math.max(280, toastLayout.implicitWidth + 28))
        height: toastLayout.implicitHeight + 22
        radius: 2
        color: root.toastOk ? "#1D1911" : "#2A1616"
        border.color: root.toastOk ? root.cAmberBorder : "#7A3B42"
        border.width: 1
        z: 100
        RowLayout {
            id: toastLayout
            anchors.fill: parent; anchors.margins: 11; spacing: 10
            AppIcon {
                implicitWidth: 18; implicitHeight: 18
                name: root.toastOk ? "check" : "warning"
                fallback: root.toastOk ? "emblem-ok-symbolic" : "dialog-warning"
                color: root.toastOk ? root.cAmber : root.cRed
                Layout.alignment: Qt.AlignTop
            }
            ColumnLayout {
                Layout.fillWidth: true; spacing: 1
                Text { text: root.toastTitle; color: root.cText; font.pixelSize: 12; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                Text { text: root.toastText; color: root.cText2; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true }
            }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.toastVisible = false }
    }

    // Diálogos de confirmação
    C.Dialog {
        id: confirmEco
        title: root.ecoAction === "enable" ? "Ativar Eco ao iniciar?" : "Desativar Eco ao iniciar?"
        modal: true; anchors.centerIn: parent; width: 560
        onAccepted: root.runHelper(root.ecoAction === "enable" ? "Ativar Eco ao iniciar" : "Desativar Eco ao iniciar", ["eco", root.ecoAction])
        contentItem: Text {
            text: root.ecoAction === "enable"
                ? "Após reiniciar, o notebook vai iniciar com a RTX 4060 bloqueada e em economia máxima, usando apenas a placa Intel. É necessário reiniciar para aplicar. As configurações atuais serão preservadas e poderão ser desfeitas ao desativar. Continuar?"
                : "O Eco ao iniciar será desativado e as configurações anteriores do sistema e da GPU serão restauradas. Reinicie para voltar ao comportamento normal. Continuar?"
            color: "#E8E8E8"; font.pixelSize: 13; wrapMode: Text.Wrap; lineHeight: 1.35
        }
        footer: RowLayout {
            spacing: 8
            Item { Layout.fillWidth: true }
            AppButton { text: "Agora não"; variant: "ghost"; onClicked: confirmEco.reject() }
            AppButton {
                text: root.ecoAction === "enable" ? "Ativar Eco ao iniciar" : "Desativar Eco ao iniciar"
                variant: "primary"
                onClicked: confirmEco.accept()
            }
        }
        background: Rectangle { color: "#181818"; radius: 2; border.color: root.cAmberBorder; border.width: 1 }
    }
    C.Dialog {
        id: confirmMux
        title: root.muxTarget === "dgpu" ? "Ativar Ultimate (painel na RTX 4060)?" : "Voltar o painel para a Intel?"
        modal: true; anchors.centerIn: parent; width: 580
        onAccepted: root.doMuxSwitch()
        contentItem: Text {
            text: root.muxTarget === "dgpu"
                ? "A tela será movida para a RTX 4060 com a sessão aberta. Ela pode piscar por alguns segundos. Salve seu trabalho e prefira estar conectado à tomada. Enquanto o painel estiver na RTX 4060, não suspenda o notebook: volte ao Standard ou reinicie antes de fechar a tampa. Continuar?"
                : "O painel voltará para a placa Intel com a sessão aberta. A tela pode piscar por alguns segundos. Continuar?"
            color: "#E8E8E8"; font.pixelSize: 13; wrapMode: Text.Wrap; lineHeight: 1.35
        }
        footer: RowLayout {
            spacing: 8
            Item { Layout.fillWidth: true }
            AppButton { text: "Cancelar"; variant: "ghost"; onClicked: confirmMux.reject() }
            AppButton {
                text: root.muxTarget === "dgpu" ? "Ativar Ultimate" : "Voltar ao Standard"
                variant: root.muxTarget === "dgpu" ? "danger" : "primary"
                onClicked: confirmMux.accept()
            }
        }
        background: Rectangle { color: "#181818"; radius: 2; border.color: root.cAmberBorder; border.width: 1 }
    }
}
