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
    color: theme.bg

    // Direção visual documentada em docs/design-armoury-gpt-6-luna.md
    // (base: prints originais do Armoury Crate 6.7.6.0, tema escuro + âmbar).
    readonly property color cBg: theme.bg
    readonly property color cNav: theme.panel
    readonly property color cPanel: theme.panel
    readonly property color cPanel2: theme.panel2
    readonly property color cSunken: theme.sunken
    readonly property color cBorder: theme.border
    readonly property color cBorderStrong: theme.borderStrong
    readonly property color cText: theme.text
    readonly property color cText2: theme.text2
    readonly property color cMuted: theme.muted
    readonly property color cAmber: theme.accent
    readonly property color cAmberOn: theme.accentOn
    readonly property color cAmberBorder: theme.accentBorder
    readonly property color cSelected: theme.accentSelected
    readonly property color cFocus: theme.focus
    readonly property color cRed: theme.red
    readonly property color cGreen: theme.green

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
    property string pendingGpuMode: "standard"
    property string ecoAction: "enable"
    property bool showAdvanced: false
    property string advancedResult: ""
    property bool showUpdateDetails: false
    property bool toastVisible: false
    property string toastTitle: ""
    property string toastText: ""
    property bool toastOk: true
    property real brightnessDraft: 50
    property bool batteryLoading: false
    property bool batteryChecked: false
    property bool batterySupported: false
    property int batteryMin: 20
    property int batteryMax: 100
    property int batteryLimit: 100
    property int batteryDraft: 100
    property string batteryNote: ""
    property double batteryLastCheck: 0
    property int notebookTab: 0
    property var histCpuLoad: []
    property var histCpuTemp: []
    property var histMem: []
    property int manualPl1: 40
    property int manualPl2: 70
    property int manualBoost: 25
    property int manualTemp: 80
    property int manualTab: 0
    property var addedGames: []
    property var installedGames: []
    property var runningAddedGames: []
    property bool installedLoading: false
    property bool gamesScannedOnce: false
    property bool gamesWatchBusy: false
    property int gameMissingTicks: 0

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
    readonly property var keyboardRgb: status.keyboard_rgb || ({})
    readonly property var cpuCores: status.cpu_cores || ({})
    readonly property var displayState: status.display || ({})
    readonly property var ecoRefresh: status.eco_refresh || ({})
    readonly property var systemConfig: status.system_config || ({})
    readonly property var manualMode: status.manual_mode || ({})
    readonly property var nvidiaTelemetry: status.nvidia_telemetry || ({})
    readonly property var edp: gpu.edp_connectors || []
    readonly property var bat: (power.battery && power.battery.batteries && power.battery.batteries.length > 0) ? power.battery.batteries[0] : ({})
    readonly property string muxState: gpu.panel_mux || "unknown"
    readonly property string gvMode: gamevisual.gamevisual_mode || "default"
    readonly property bool effectsEnabled: root.activeAudio().effects_enabled === true
    readonly property bool audioRunning: root.activeAudio().running === true
    readonly property bool ecoEnabled: root.ecoBoot.enabled === true
    readonly property bool ecoEffective: root.ecoBoot.fully_applied === true
    readonly property bool policyAutoEnabled: root.policyAuto.enabled === true
    // Modos de GPU mutuamente exclusivos. Em Otimizado, o comportamento do
    // Eco na bateria e o painel na RTX durante jogos fazem parte do próprio
    // modo (não marcam Eco/Ultimate/Standard como ativos).
    readonly property bool optimizedActive: policyAutoEnabled
    readonly property bool ultimateActive: !optimizedActive && muxState === "dgpu"
    readonly property bool ecoActive: !optimizedActive && muxState !== "dgpu" && cwIntegrated
    readonly property bool standardActive: !optimizedActive && !ultimateActive && !ecoActive
    readonly property bool driverCompatible: root.gpu.abi_ok === true
    readonly property string cwModeLower: String(cardwire.mode || "").toLowerCase()
    readonly property bool cwIntegrated: cwModeLower === "integrated"
    readonly property bool cwHybrid: cwModeLower === "hybrid"
    readonly property bool dgpuEco: String(gpu.nvidia ? gpu.nvidia.power_state : "").toLowerCase() === "d3cold"
    readonly property string profileNow: String(power.platform_profile || "").toLowerCase()

    // Páginas internas (0..6), inspiradas na navegação do Armoury Crate:
    // Início, Dispositivos > Notebook FX507VV (com abas), Exibição, Bateria e Utilidades.
    readonly property var pages: [
        { title: "Visão geral", sub: "Como está seu notebook e o que fazer agora", eyebrow: "INÍCIO" },
        { title: "Definições do sistema", sub: "Configuração, memória, GPU, iluminação, áudio e monitor", eyebrow: "DISPOSITIVOS  /  FX507VV" },
        { title: "GameVisual", sub: "Perfis de cor próprios do TUF Control (LUTs reais)", eyebrow: "EXIBIÇÃO  /  GAMEVISUAL" },
        { title: "Tela e brilho", sub: "Brilho da tela e atalho para perfis de cor", eyebrow: "EXIBIÇÃO  /  TELA E BRILHO" },
        { title: "Bateria", sub: "Energia, política de bateria e economia da RTX", eyebrow: "ENERGIA  /  BATERIA" },
        { title: "Aparência", sub: "Cores do aplicativo: fundo, texto e detalhes", eyebrow: "UTILIDADES  /  APARÊNCIA" },
        { title: "Sistema", sub: "Informações do notebook e manutenção", eyebrow: "UTILIDADES  /  SISTEMA" },
        { title: "Atualizações", sub: "Pacotes do sistema e aplicativos", eyebrow: "UTILIDADES  /  ATUALIZAÇÕES" },
        { title: "Jogos", sub: "Jogos adicionados para o modo Otimizado", eyebrow: "JOGOS" }
    ]

    // Navegação agrupada no espírito da sidebar original (Início, Dispositivos,
    // Exibição, Utilidades), sem itens de recursos inexistentes.
    readonly property var navGroups: [
        { label: "", items: [
            { page: 0, title: "Início", iconName: "", iconOn: "", fallback: "go-home" }
        ] },
        { label: "DISPOSITIVOS", items: [
            { page: 1, title: "Notebook FX507VV", iconName: "laptop", iconOn: "laptop_on", fallback: "computer" }
        ] },
        { label: "EXIBIÇÃO", items: [
            { page: 2, title: "GameVisual", iconName: "gamevisual", iconOn: "gamevisual_on", fallback: "preferences-desktop-display" },
            { page: 3, title: "Tela e brilho", iconName: "brightness", iconOn: "brightness_on", fallback: "brightness-high" }
        ] },
        { label: "ENERGIA", items: [
            { page: 4, title: "Bateria", iconName: "battery", iconOn: "battery_on", fallback: "battery-good" }
        ] },
        { label: "JOGOS", items: [
            { page: 8, title: "Jogos", iconName: "", iconOn: "", fallback: "applications-games" }
        ] },
        { label: "UTILIDADES", items: [
            { page: 5, title: "Aparência", iconName: "", iconOn: "", fallback: "preferences-desktop-theme" },
            { page: 6, title: "Sistema", iconName: "settings", iconOn: "settings_on", fallback: "preferences-system" },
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
        if (s && s.ok === true) {
            var sm = s.monitoring || {};
            var ld = Number(g(sm, "cpu_load_pct", 0));
            var tp = null;
            var hs = g(sm, "hwmon", []);
            for (var i = 0; i < hs.length && tp === null; i++) {
                if (String(hs[i].name || "").toLowerCase() === "coretemp") {
                    var ts = hs[i].temps || [];
                    for (var j = 0; j < ts.length; j++) {
                        if (String(ts[j].label || "").toLowerCase() === "package id 0") { tp = Number(ts[j].celsius); break; }
                    }
                }
            }
            root.histCpuLoad = root.histCpuLoad.concat([Math.max(0, Math.min(100, ld))]).slice(-60);
            root.histCpuTemp = root.histCpuTemp.concat([tp === null ? 0 : tp]).slice(-60);
            root.histMem = root.histMem.concat([Number(g(sm, "mem_used_pct", 0))]).slice(-60);
        }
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
        if (root.optimizedActive) return "Otimizado";
        if (root.ultimateActive) return "Ultimate";
        if (root.ecoActive) return "Eco";
        return "Standard";
    }
    function gameNameRunning() {
        return root.runningAddedGames && root.runningAddedGames.length > 0
            ? String(root.runningAddedGames[0].name || "Jogo") : "";
    }
    function optimizedTileExplanation() {
        if (!root.optimizedActive)
            return "Na tomada, a RTX 4060 assume a tela quando um jogo adicionado na aba Jogos roda. Na bateria, funciona como o modo Eco.";
        if (root.power.on_ac !== true)
            return "Em uso na bateria: modo Eco (RTX 4060 bloqueada para economizar).";
        if (root.muxState === "dgpu") {
            var n = root.gameNameRunning();
            return n.length > 0
                ? ("Em uso: " + n + " em execução — a RTX 4060 está conduzindo a tela.")
                : "Em uso na tomada: a RTX 4060 está conduzindo a tela interna.";
        }
        return "Em uso na tomada: aguardando um jogo adicionado na aba Jogos (verificação com o TUF Control aberto).";
    }
    function modeSummary() {
        if (root.optimizedActive) {
            if (root.power.on_ac !== true) return "Na bateria • economia como Eco (RTX 4060 bloqueada)";
            if (root.muxState === "dgpu") {
                var gn = root.gameNameRunning();
                return gn.length > 0 ? ("Na tomada • RTX 4060 na tela (" + gn + ")")
                                     : "Na tomada • RTX 4060 controlando a tela interna";
            }
            return "Na tomada • RTX 4060 assume a tela quando um jogo adicionado roda (aba Jogos)";
        }
        if (root.ultimateActive) return "Painel conectado à RTX 4060";
        if (root.ecoActive) return "Painel conectado à Intel • RTX 4060 bloqueada";
        return "Painel conectado à Intel • RTX 4060 disponível";
    }
    function modeExplanation() {
        if (root.optimizedActive) return "No modo Otimizado, a RTX 4060 assume a tela interna quando um jogo roda na tomada; na bateria o notebook funciona como no modo Eco.";
        if (root.ultimateActive) return "O painel interno está ligado direto na RTX 4060, para máximo desempenho gráfico.";
        if (root.ecoActive) return "A RTX 4060 está bloqueada e a tela interna é controlada apenas pela iGPU.";
        return "A tela interna é gerenciada pela iGPU o tempo todo; a RTX 4060 renderiza jogos e aplicativos sob demanda.";
    }
    function gpuEconomyLabel() {
        if (root.muxState === "dgpu") return "RTX 4060 ativa no painel";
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
        if (which === "gpu") {
            var nt = g(root.nvidiaTelemetry, "temperature_c", null);
            if (nt !== null && root.nvidiaTelemetry.available === true) return Number(nt);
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
        if (busy) return null;
        busy = true; busyText = label + "…";
        var r = parse(backend.runHelper(args));
        setLast(label, r);
        busy = false; refresh();
        var a0 = String(args && args.length > 0 ? args[0] : "");
        if (a0 === "cardwire" || a0 === "eco" || a0 === "policy" || a0 === "power-sync" || a0 === "mux" || a0 === "gpu-mode") {
            applyEcoRefreshAfterChange();
        }
        return r;
    }
    function loadBatteryLimit(force) {
        if (root.batteryLoading) return;
        var now = Date.now();
        if (!force && root.batteryChecked && (now - root.batteryLastCheck) < 4000) return;
        root.batteryLoading = true;
        var r = parse(backend.runHelper(["battery", "info"]));
        root.batteryLoading = false;
        root.batteryChecked = true;
        root.batteryLastCheck = Date.now();
        if (r && r.ok === true && r.supported === true) {
            var mn = Number(r.min !== undefined && r.min !== null ? r.min : 20);
            var mx = Number(r.max !== undefined && r.max !== null ? r.max : 100);
            var lim = Number(r.limit !== undefined && r.limit !== null ? r.limit : mx);
            if (!isFinite(mn)) mn = 20;
            if (!isFinite(mx)) mx = 100;
            if (!isFinite(lim)) lim = mx;
            mn = Math.max(1, Math.min(100, Math.round(mn)));
            mx = Math.max(mn, Math.min(100, Math.round(mx)));
            root.batteryMin = mn;
            root.batteryMax = mx;
            root.batteryLimit = Math.max(mn, Math.min(mx, Math.round(lim)));
            root.batteryDraft = root.batteryLimit;
            root.batterySupported = true;
            root.batteryNote = "";
        } else {
            root.batterySupported = false;
            root.batteryNote = (r && r.supported === false)
                ? "Este notebook não oferece controle de limite de carga."
                : "Não foi possível consultar o limite de carga agora.";
        }
    }
    function applyBatteryLimit() {
        if (root.busy || !root.batterySupported) return;
        var n = Math.max(root.batteryMin, Math.min(root.batteryMax, Math.round(root.batteryDraft)));
        var r = root.runHelper("Limite de carga", ["battery", "limit", String(n)]);
        if (r && r.ok === true) root.loadBatteryLimit(true);
    }
    function applyBatteryFullCharge() {
        if (root.busy || !root.batterySupported) return;
        var r = root.runHelper("Carga completa", ["battery", "oneshot"]);
        if (r && r.ok === true) root.loadBatteryLimit(true);
    }
    function installHostBackend() {
        if (root.busy) return;
        root.busy = true;
        root.busyText = "Instalando backend no sistema…";
        var r = parse(backend.installHostBackend());
        root.busy = false;
        if (r && r.ok === true) {
            showToast("Backend instalado", true, r.warning ? String(r.warning) : "Backend, dependências e efeitos de áudio instalados.");
            root.refresh();
            root.loadModes();
            root.loadAddedGames();
            root.refreshAudio();
        } else {
            showToast("Instalar backend", false, friendlyError(r));
        }
    }
    function installAudioEffects() {
        if (root.busy) return;
        root.busy = true;
        root.busyText = "Instalando Easy Effects e efeitos…";
        var r = parse(backend.installAudioEffects());
        root.busy = false;
        if (r && r.ok === true) {
            showToast("Easy Effects", true, r.message ? String(r.message) : "Easy Effects e efeitos de áudio instalados.");
            root.refreshAudio();
        } else {
            showToast("Instalar Easy Effects", false, friendlyError(r));
        }
    }
    function applyEcoRefreshAfterChange() {
        if (root.ecoRefresh.enabled !== true || root.busy) return;
        var a = parse(backend.applyEcoRefresh());
        if (a.ok === true) refresh();
    }
    function setEcoRefresh(want) {
        if (busy) return;
        busy = true; busyText = want ? "Ativando 60 Hz no modo Eco…" : "Desativando 60 Hz no modo Eco…";
        var r = parse(backend.runHelper(["eco-refresh", want ? "enable" : "disable"]));
        if (r.ok === true) {
            if (want) {
                var a = parse(backend.applyEcoRefresh());
                if (a.ok !== true && a.error) r.warning = String(a.error);
                else r.warning = "Regra ativada: 60 Hz apenas no modo Eco.";
            } else {
                var a2 = parse(backend.setDisplayRefresh("max"));
                r.warning = a2.ok === true ? "Regra desativada; taxa máxima restaurada."
                                           : "Regra desativada.";
            }
        }
        setLast("60 Hz no modo Eco", r);
        busy = false; refresh();
    }
    function setPowerSync(want) {
        runHelper("Sincronização do modo de energia", ["power-sync", want ? "enable" : "disable"]);
    }
    function activateOptimized() {
        if (busy) return;
        if (root.optimizedActive) { showToast("Modo Otimizado", true, "O modo Otimizado já está ativo."); return; }
        if (root.muxState === "dgpu") {
            root.pendingGpuMode = "optimized";
            root.muxTarget = "igpu";
            confirmMux.open();
            return;
        }
        runHelper("Ativar Otimizado", ["gpu-mode", "set", "optimized"]);
    }
    function loadAddedGames() {
        var r = parse(backend.addedGames());
        if (r && r.ok === true) root.addedGames = r.games || [];
        return root.addedGames;
    }
    function saveAddedGamesList(list) {
        var r = parse(backend.saveAddedGames(JSON.stringify({ games: list })));
        if (r && r.ok === true) {
            root.addedGames = r.games || [];
            showToast("Jogos", true, root.addedGames.length === 0 ? "Nenhum jogo adicionado." : "Lista de jogos salva.");
            root.checkAddedRunning(true);
        } else {
            showToast("Jogos", false, friendlyError(r));
        }
    }
    function isGameAdded(id) {
        for (var i = 0; i < root.addedGames.length; i++) {
            if (root.addedGames[i].id === id) return true;
        }
        return false;
    }
    function addGame(g) {
        if (!g || !g.id) return;
        if (root.isGameAdded(g.id)) return;
        var arr = root.addedGames.slice();
        var iconToSave = String(g.icon_path || "");
        if (iconToSave.length === 0 && g.icon && String(g.icon).indexOf("data:") !== 0)
            iconToSave = String(g.icon);
        arr.push({
            id: String(g.id), name: String(g.name || g.id),
            source: String(g.source || ""), kind: String(g.kind || ""),
            exe: String(g.exe || ""), detail: String(g.detail || ""),
            icon: iconToSave
        });
        root.saveAddedGamesList(arr);
    }
    function removeGame(id) {
        var arr = [];
        for (var i = 0; i < root.addedGames.length; i++) {
            if (root.addedGames[i].id !== id) arr.push(root.addedGames[i]);
        }
        root.saveAddedGamesList(arr);
        var run = [];
        for (var j = 0; j < root.runningAddedGames.length; j++) {
            if (root.runningAddedGames[j].id !== id) run.push(root.runningAddedGames[j]);
        }
        root.runningAddedGames = run;
    }
    function addCustomGame(path) {
        var p = String(path || "").trim();
        if (p.indexOf("file://") === 0) p = decodeURIComponent(p.slice(7));
        if (p.length === 0) return false;
        var parts = p.replace(/\\/g, "/").split("/");
        var base = parts[parts.length - 1] || p;
        var name = base.replace(/\.(exe|appimage|sh|bin)$/i, "").replace(/[_-]+/g, " ").trim();
        if (name.length === 0) name = base;
        name = name.charAt(0).toUpperCase() + name.slice(1);
        var slug = base.toLowerCase().replace(/[^a-z0-9]+/g, "-");
        var id = "custom:" + slug + "-" + Date.now().toString(36);
        root.addGame({ id: id, name: name, source: "custom", kind: "custom", exe: p, detail: p });
        return true;
    }
    function scanInstalledGames() {
        if (root.installedLoading) return;
        root.installedLoading = true;
        var r = parse(backend.installedGames());
        root.installedLoading = false;
        root.gamesScannedOnce = true;
        if (r && r.ok === true) root.installedGames = r.games || [];
        else {
            root.installedGames = [];
            showToast("Jogos", false, friendlyError(r));
        }
    }
    // Detecta somente os jogos adicionados (não varre a lista de instalados).
    // applyMux=true aplica a troca do MUX quando o modo Otimizado está ativo.
    function checkAddedRunning(applyMux) {
        if (root.gamesWatchBusy || root.busy) return;
        if (root.addedGames.length === 0) {
            root.runningAddedGames = [];
            root.gameMissingTicks = 0;
            if (applyMux === true && root.optimizedActive && root.power.on_ac === true
                    && root.muxState === "dgpu" && !root.busy) {
                root.autoMuxForGame(false);
            }
            return;
        }
        root.gamesWatchBusy = true;
        var r = parse(backend.detectAddedGames());
        root.gamesWatchBusy = false;
        if (!(r && r.ok === true)) return;
        var running = r.games || [];
        root.runningAddedGames = running;
        if (applyMux !== true || !root.optimizedActive) { root.gameMissingTicks = 0; return; }
        if (root.power.on_ac !== true) { root.gameMissingTicks = 0; return; }
        if (running.length > 0) {
            root.gameMissingTicks = 0;
            if (root.muxState !== "dgpu") root.autoMuxForGame(true);
        } else if (root.muxState === "dgpu") {
            root.gameMissingTicks += 1;
            if (root.gameMissingTicks >= 2) root.autoMuxForGame(false);
        } else {
            root.gameMissingTicks = 0;
        }
    }
    function autoMuxForGame(wantDgpu) {
        if (root.busy) return;
        root.busy = true;
        root.busyText = wantDgpu ? "Ativando a RTX 4060 para o jogo…" : "Voltando a tela para a Intel…";
        var r = parse(backend.runHelper(["gpu-mode", "auto-mux", wantDgpu ? "dgpu" : "igpu"]));
        root.gameMissingTicks = 0;
        if (r && r.ok === true) {
            showToast("Modo Otimizado", true, wantDgpu
                ? (root.gameNameRunning().length > 0 ? root.gameNameRunning() + " em execução: RTX 4060 conduzindo a tela." : "Jogo adicionado em execução: RTX 4060 conduzindo a tela.")
                : "Jogo encerrado: tela de volta para a Intel.");
        } else {
            showToast("Modo Otimizado", false, friendlyError(r));
        }
        root.busy = false;
        root.refresh();
    }
    function openNotebook(tab) {
        root.notebookTab = tab;
        root.currentPage = 1;
    }
    function manualProfileKey() {
        var k = String(root.profileNow || "").toLowerCase();
        if (k === "quiet") return "Quiet";
        if (k === "performance") return "Performance";
        return "Balanced";
    }
    function manualProfileBlock() {
        var profs = (root.manualMode && root.manualMode.profiles) ? root.manualMode.profiles : ({});
        return profs[root.manualProfileKey()] || ({});
    }
    function manualApplyConfig() {
        var args = [
            "manual", "apply",
            "--pl1", String(root.manualPl1),
            "--pl2", String(root.manualPl2),
            "--boost", String(root.manualBoost),
            "--temp", String(root.manualTemp),
            "--cpu-temps", manualCpuEditor.tempsCsv(),
            "--cpu-pwm", manualCpuEditor.pctsCsv(),
            "--cpu-enabled", manualCpuEditor.draftEnabled ? "true" : "false",
            "--gpu-temps", manualGpuEditor.tempsCsv(),
            "--gpu-pwm", manualGpuEditor.pctsCsv(),
            "--gpu-enabled", manualGpuEditor.draftEnabled ? "true" : "false"
        ];
        runHelper("Aplicar modo manual (" + profileLabel(root.profileNow) + ")", args);
    }
    function manualReset() {
        runHelper("Restaurar modo manual (" + profileLabel(root.profileNow) + ")", ["manual", "reset"]);
    }
    function prepareManualDialog() {
        var block = root.manualProfileBlock();
        var active = block.active === true;
        var vals = (active && block.values) ? block.values : ({});
        root.manualTab = 0;
        root.manualPl1 = Math.round(Number(active && vals.pl1 !== undefined ? vals.pl1 : g(root.attrs, "ppt_pl1_spl", 40)));
        root.manualPl2 = Math.round(Number(active && vals.pl2 !== undefined ? vals.pl2 : g(root.attrs, "ppt_pl2_sppt", 70)));
        root.manualBoost = Math.round(Number(active && vals.boost !== undefined ? vals.boost : g(root.attrs, "nv_dynamic_boost", 25)));
        root.manualTemp = Math.round(Number(active && vals.temp !== undefined ? vals.temp : g(root.attrs, "nv_temp_target", 80)));
        var raw = g(root.asusctl, "fan_curves_profile", {});
        var rawCurves = raw.curves || {};
        var curveFor = function(fan) {
            if (active && block.curves && block.curves[fan] && block.curves[fan].temps && block.curves[fan].temps.length === 8) {
                return block.curves[fan];
            }
            var rc = rawCurves[fan] || {};
            var temps = (rc.temp && rc.temp.length === 8) ? rc.temp.slice() : [50, 65, 69, 73, 77, 81, 96, 97];
            var srcPwm = (rc.pwm && rc.pwm.length === 8) ? rc.pwm : [2, 17, 30, 48, 76, 104, 130, 255];
            var pcts = srcPwm.map(function(p) { return Math.round(Number(p) * 100 / 255); });
            return { enabled: rc.enabled === true, temps: temps, pcts: pcts };
        };
        var cpu = curveFor("cpu");
        var gpu = curveFor("gpu");
        manualCpuEditor.load(cpu.temps, cpu.pcts, cpu.enabled);
        manualGpuEditor.load(gpu.temps, gpu.pcts, gpu.enabled);
        manualDialog.open();
    }
    function runProfile(p) {
        runHelper("Perfil " + profileLabel(p), ["profile", "set", p]);
    }
    function activateUltimate() {
        if (busy || root.ultimateActive) return;
        if (root.muxState === "dgpu") {
            // Otimizado com o painel já na RTX (jogo em andamento): assume o
            // Ultimate manual sem trocar o MUX.
            runHelper("Ativar Ultimate", ["gpu-mode", "set", "ultimate"]);
            return;
        }
        root.pendingGpuMode = "ultimate";
        root.muxTarget = "dgpu";
        confirmMux.open();
    }
    function activateStandard() {
        if (busy || root.standardActive) return;
        if (root.muxState === "dgpu") {
            root.pendingGpuMode = "standard";
            root.muxTarget = "igpu";
            confirmMux.open();
            return;
        }
        runHelper("Usar Standard", ["gpu-mode", "set", "standard"]);
    }
    function activateEco() {
        if (busy || root.ecoActive) return;
        if (root.muxState === "dgpu") {
            root.pendingGpuMode = "eco";
            root.muxTarget = "igpu";
            confirmMux.open();
            return;
        }
        runHelper("Ativar Eco", ["gpu-mode", "set", "eco"]);
    }
    function doMuxSwitch() {
        var mode = root.pendingGpuMode || (root.muxTarget === "dgpu" ? "ultimate" : "standard");
        var labels = { ultimate: "Ativar Ultimate", standard: "Usar Standard", eco: "Ativar Eco", optimized: "Ativar Otimizado" };
        runHelper(labels[mode] || "Modo de GPU", ["gpu-mode", "set", mode]);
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

    Component.onCompleted: { loadModes(); loadAddedGames(); refresh(); applyEcoRefreshAfterChange(); if (root.currentPage === 8) scanInstalledGames(); if (root.currentPage === 4) loadBatteryLimit(false); }
    onCurrentPageChanged: {
        if (root.bCurrent() !== null) brightnessDraft = root.bCurrent();
        if (root.currentPage === 4) root.loadBatteryLimit(false);
    }
    onOptimizedActiveChanged: {
        if (root.optimizedActive) {
            gameStartTimer.restart();
        } else {
            root.runningAddedGames = [];
            root.gameMissingTicks = 0;
        }
    }

    Timer { id: refreshTimer; interval: 12000; running: true; repeat: true; onTriggered: if (!root.busy) root.refresh() }
    Timer { id: gameStartTimer; interval: 500; running: false; repeat: false; onTriggered: { root.loadAddedGames(); root.checkAddedRunning(true); } }
    // Só verifica os jogos adicionados enquanto o modo Otimizado estiver ativo,
    // houver jogos adicionados, estiver na tomada e o TUF Control estiver aberto.
    // Sem jogos adicionados não há nenhuma chamada ao detector.
    Timer { id: gameWatchTimer; interval: 5000; running: root.optimizedActive && root.addedGames.length > 0 && root.power.on_ac === true; repeat: true; onTriggered: root.checkAddedRunning(true) }
    Timer { interval: 900; running: true; repeat: false; onTriggered: if (!root.busy) root.refresh() }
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
            Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: theme.surfaceHover3 }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 3

                Item {
                    id: brandRow
                    Layout.fillWidth: true
                    Layout.preferredHeight: 40
                    Layout.bottomMargin: 12
                    RowLayout {
                        anchors.fill: parent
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
                        Item { Layout.fillWidth: true }
                    }
                    // Arraste da janela pela área do logo (Wayland/X11)
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton
                        hoverEnabled: true
                        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                        onPressed: root.startSystemMove()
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
                            color: theme.textFaint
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
                                color: activeItem ? root.cSelected : (navMouse.containsMouse ? theme.panel2 : "transparent")
                                border.color: activeItem ? theme.accentSelectedBorder : "transparent"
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
                                        color: navItem.activeItem ? root.cAmber : theme.textIcon
                                    }
                                    Text {
                                        text: modelData.title
                                        color: navItem.activeItem ? root.cText : theme.textIcon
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
            }
        }

        // ===== Área principal =====
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0
            Rectangle {
                id: topBar
                Layout.fillWidth: true
                Layout.preferredHeight: 76
                color: root.cBg
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: theme.line }
                // Permite arrastar a janela pelo cabeçalho (o MouseArea dos botões
                // fica acima e continua recebendo cliques normalmente).
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton
                    hoverEnabled: true
                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    onPressed: root.startSystemMove()
                }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 28; anchors.rightMargin: 28
                    anchors.topMargin: 8; anchors.bottomMargin: 8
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
                            onClicked: {
                                root.refresh();
                                if (root.currentPage === 4) root.loadBatteryLimit(true);
                            }
                        }
                    }
                }
            }

            // Aviso persistente apenas quando o serviço está fora
            Rectangle {
                visible: root.backendError.length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: visible ? 42 : 0
                color: theme.errorBg
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 28; anchors.rightMargin: 20; spacing: 12
                    Text {
                        Layout.fillWidth: true
                        verticalAlignment: Text.AlignVCenter
                        text: root.backendError
                        color: theme.errorText; font.pixelSize: 12; elide: Text.ElideRight
                    }
                    AppButton {
                        visible: backend.isFlatpak === true
                        text: root.busy ? "Instalando…" : "Instalar backend no sistema"
                        iconName: "settings"; iconFallback: "preferences-system"
                        variant: "primary"
                        implicitHeight: 30
                        enabled: !root.busy
                        onClicked: root.installHostBackend()
                    }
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
                    Item {
                        width: page0.availableWidth
                        height: Math.max(page0.availableHeight, homeColumn.implicitHeight + 20)
                        ColumnLayout {
                            id: homeColumn
                            anchors.fill: parent
                            anchors.leftMargin: 28; anchors.rightMargin: 28
                            anchors.topMargin: 10; anchors.bottomMargin: 10
                            spacing: 10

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
                                        ctx.fillStyle = theme.surfaceHover;
                                        ctx.fill();
                                        ctx.strokeStyle = theme.textPlaceholder;
                                        ctx.lineWidth = 1.5;
                                        ctx.stroke();

                                        // tela
                                        ctx.fillStyle = theme.screenFrame;
                                        ctx.strokeStyle = theme.textDisabled;
                                        ctx.lineWidth = 1.5;
                                        ctx.beginPath();
                                        ctx.rect(w * 0.21, h * 0.09, w * 0.58, h * 0.60);
                                        ctx.fill();
                                        ctx.stroke();
                                        ctx.fillStyle = theme.screen;
                                        ctx.fillRect(w * 0.235, h * 0.12, w * 0.53, h * 0.54);

                                        // painéis geométricos abstratos (arte própria, sem logos)
                                        ctx.fillStyle = theme.accentAlpha16;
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
                                        ctx.strokeStyle = theme.accentBorder;
                                        ctx.lineWidth = 2;
                                        for (var k = 0; k < 3; k++) {
                                            ctx.beginPath();
                                            ctx.moveTo(w * (0.28 + k * 0.035), h * 0.59);
                                            ctx.lineTo(w * (0.31 + k * 0.035), h * 0.53);
                                            ctx.stroke();
                                        }

                                        // teclado simplificado
                                        ctx.strokeStyle = theme.accentAlpha30;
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
                                    Connections {
                                        target: theme
                                        function onChanged() { heroArt.requestPaint(); }
                                    }
                                    MouseArea {
                                        id: heroMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.openNotebook(0)
                                        C.ToolTip.visible: heroMouse.containsMouse
                                        C.ToolTip.text: "Abrir definições do notebook"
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
                                    AppButton { text: "Definições"; iconName: "laptop"; iconFallback: "computer"; variant: "ghost"; onClicked: root.openNotebook(0) }
                                    AppButton { text: "GPU e MUX"; iconName: "gpu"; iconFallback: "video-display"; variant: "ghost"; onClicked: root.openNotebook(2) }
                                    AppButton { text: "Bateria"; iconName: "battery"; iconFallback: "battery-good"; variant: "ghost"; onClicked: root.currentPage = 4 }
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

                        // Faixa de modo de operação (perfis) fixa no rodapé da tela,
                        // acompanhando o redimensionamento vertical da janela.
                        Card {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.minimumHeight: 142
                            padding: 14
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                SectionTitle { title: "Modo de operação" }
                                Pill { visible: root.manualMode.active === true; label: "MODO MANUAL ATIVO • " + root.profileLabel(root.profileNow).toUpperCase(); tone: root.cAmber }
                                Item { Layout.fillWidth: true }
                                Text {
                                    text: "Otimizado: " + (root.policyAutoEnabled ? "ativado" : "desligado")
                                    color: root.cMuted
                                    font.pixelSize: 11
                                }
                                AppButton {
                                    text: "Modo manual"
                                    iconName: "settings"; iconFallback: "preferences-system"
                                    variant: root.manualMode.active === true ? "primary" : "ghost"
                                    enabled: !root.busy
                                    onClicked: root.prepareManualDialog()
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.topMargin: 4
                                spacing: 10
                                ProfileOption {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    title: "Silencioso"
                                    iconName: "silence"; iconOn: "silence_on"; iconFallback: "audio-volume-low"
                                    active: root.profileNow === "quiet"
                                    onClicked: root.runProfile("Quiet")
                                }
                                ProfileOption {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    title: "Equilibrado"
                                    iconName: "balanced"; iconOn: "balanced_on"; iconFallback: "speedometer"
                                    active: root.profileNow === "balanced"
                                    onClicked: root.runProfile("Balanced")
                                }
                                ProfileOption {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    title: "Desempenho"
                                    iconName: "perf"; iconOn: "perf_on"; iconFallback: "media-playback-start"
                                    active: root.profileNow === "performance"
                                    onClicked: root.runProfile("Performance")
                                }
                            }
                        }
                        }
                    }
                }

                // ================= 1: NOTEBOOK (ABAS INTERNAS) =================
                NotebookPage {
                    app: root
                    currentTab: root.notebookTab
                    onTabRequested: function(i) { root.notebookTab = i; }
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
                                            color: theme.sunken; border.color: theme.lineStrong; border.width: 1
                                        }
                                        Rectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: parent.width * brightnessSlider.ratio; height: 5
                                            color: brightnessSlider.enabled ? root.cAmber : theme.accentTrack
                                        }
                                        Rectangle {
                                            x: Math.max(0, Math.min(brightnessSlider.width - width, brightnessSlider.width * brightnessSlider.ratio - width / 2))
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 16; height: 16; radius: 2
                                            color: brightnessSlider.enabled ? theme.text : theme.textDisabled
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
                                AppButton { text: "Abrir GameVisual"; variant: "ghost"; enabled: !root.busy; onClicked: root.currentPage = 2 }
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
                                    Pill { label: root.policyAutoEnabled ? "OTIMIZADO ATIVADO" : "OTIMIZADO DESLIGADO"; tone: root.policyAutoEnabled ? root.cAmber : root.cMuted }
                                }
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 8
                                    AppButton { text: "Ativar Otimizado"; variant: "ghost"; enabled: !root.busy && !root.policyAutoEnabled; onClicked: root.activateOptimized() }
                                    AppButton { text: "Desativar Otimizado"; variant: "quiet"; enabled: !root.busy && root.policyAutoEnabled; onClicked: root.runHelper("Desativar Otimizado", ["policy", "auto", "disable"]) }
                                }
                                Text {
                                    text: "O modo Otimizado é aplicado alguns segundos depois de conectar ou desconectar o carregador; na bateria ele age como o modo Eco."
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

                        Card {
                            Layout.fillWidth: true
                            title: "Limite de carga da bateria"
                            subtitle: "Limite máximo de carga para preservar a saúde da bateria"
                            icon: "battery"; iconFallback: "battery-good"
                            RowLayout {
                                visible: root.batterySupported
                                Layout.fillWidth: true; spacing: 14
                                ColumnLayout {
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 0
                                    Text { text: root.batteryLimit + "%"; color: root.cText; font.pixelSize: 30; font.weight: Font.Black }
                                    Text { text: "Limite atual"; color: root.cMuted; font.pixelSize: 10 }
                                }
                                Stepper {
                                    Layout.fillWidth: true
                                    label: "Novo limite"
                                    hint: root.batteryMin + "% a " + root.batteryMax + "%"
                                    unit: "%"; labelWidth: 140
                                    value: root.batteryDraft
                                    minimum: root.batteryMin
                                    maximum: root.batteryMax
                                    enabled: !root.busy
                                    onChanged: function(v) { root.batteryDraft = v; }
                                }
                                AppButton {
                                    text: "Aplicar"
                                    variant: "primary"
                                    enabled: !root.busy && root.batteryDraft !== root.batteryLimit
                                    onClicked: root.applyBatteryLimit()
                                }
                                AppButton {
                                    text: "Carga completa (100%)"
                                    variant: "ghost"
                                    enabled: !root.busy
                                    onClicked: root.applyBatteryFullCharge()
                                }
                            }
                            Text {
                                visible: root.batterySupported
                                text: "A carga completa libera uma carga única até 100% e depois retorna ao limite configurado. O limite pode ser ajustado entre " + root.batteryMin + "% e " + root.batteryMax + "%."
                                color: root.cText2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                            }
                            Text {
                                visible: !root.batterySupported
                                text: root.batteryNote.length > 0 ? root.batteryNote :
                                      (root.batteryLoading ? "Consultando limite de carga…" : "Controle de limite de carga indisponível neste sistema.")
                                color: root.cMuted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                            }
                        }
                    }
                }

                // ================= 5: APARÊNCIA =================
                AppearancePage {
                    app: root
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

                // ================= 8: JOGOS =================
                GamesPage {
                    app: root
                }

            }
        }
    }

    // Modo manual (aplicado sobre o perfil ativo; um manual por modo) — fica no Início
    C.Dialog {
        id: manualDialog
        title: "Modo manual — " + root.profileLabel(root.profileNow)
        modal: true
        anchors.centerIn: parent
        width: 920
        contentItem: ColumnLayout {
            width: 860
            spacing: 8
            Text {
                Layout.fillWidth: true
                text: "Cada modo tem o seu próprio manual: estes ajustes valem para o modo " + root.profileLabel(root.profileNow) +
                      " e ficam salvos separadamente dos demais (Silencioso, Equilibrado, Desempenho). Trocar de modo muda o manual exibido."
                color: theme.text2; font.pixelSize: 12; wrapMode: Text.Wrap; lineHeight: 1.25
            }
            RowLayout {
                Layout.fillWidth: true; spacing: 8
                Text {
                    Layout.fillWidth: true
                    text: root.manualMode.active === true
                          ? "Modo manual ATIVO neste modo. Ao restaurar, valores e curvas anteriores deste modo são reaplicados."
                          : "Modo manual DESATIVADO neste modo. Aplicar ativa o manual apenas para " + root.profileLabel(root.profileNow) + "."
                    color: root.manualMode.active === true ? theme.accent : theme.textDim
                    font.pixelSize: 11; wrapMode: Text.Wrap
                }
                AppButton { text: "Energia"; variant: root.manualTab === 0 ? "primary" : "ghost"; implicitHeight: 32; onClicked: root.manualTab = 0 }
                AppButton { text: "Ventoinha CPU"; variant: root.manualTab === 1 ? "primary" : "ghost"; implicitHeight: 32; onClicked: root.manualTab = 1 }
                AppButton { text: "Ventoinha GPU"; variant: root.manualTab === 2 ? "primary" : "ghost"; implicitHeight: 32; onClicked: root.manualTab = 2 }
            }
            StackLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 380
                currentIndex: root.manualTab

                ColumnLayout {
                    spacing: 8
                    Text {
                        Layout.fillWidth: true
                        text: "Limites de energia e temperatura aplicados via asusctl armoury set. O limite de sustentação controla o consumo contínuo da CPU; o limite de turbo permite picos curtos; o incremento de força dá watts extras à GPU (Dynamic Boost); o limite de temperatura define o teto térmico da GPU. Use com moderação: valores maiores esquentam mais e podem reduzir a duração da bateria."
                        color: theme.muted; font.pixelSize: 11; wrapMode: Text.Wrap; lineHeight: 1.2
                    }
                    GridLayout {
                        Layout.fillWidth: true; columns: 2; columnSpacing: 24; rowSpacing: 12
                        Stepper {
                            label: "Limite de sustentação de energia da CPU"
                            hint: "PL1 / SPL  •  ppt_pl1_spl"
                            unit: "W"; labelWidth: 210
                            value: root.manualPl1; minimum: 28; maximum: 135
                            onChanged: function(v) { root.manualPl1 = v; } Layout.fillWidth: true
                        }
                        Stepper {
                            label: "Limite de turbo da CPU"
                            hint: "PL2 / SPPT  •  ppt_pl2_sppt"
                            unit: "W"; labelWidth: 210
                            value: root.manualPl2; minimum: 28; maximum: 135
                            onChanged: function(v) { root.manualPl2 = v; } Layout.fillWidth: true
                        }
                        Stepper {
                            label: "Incremento de força da GPU"
                            hint: "Dynamic Boost  •  nv_dynamic_boost"
                            unit: "W"; labelWidth: 210
                            value: root.manualBoost; minimum: 5; maximum: 25
                            onChanged: function(v) { root.manualBoost = v; } Layout.fillWidth: true
                        }
                        Stepper {
                            label: "Limite de temperatura da GPU"
                            hint: "Thermal Target  •  nv_temp_target"
                            unit: "°C"; labelWidth: 210
                            value: root.manualTemp; minimum: 75; maximum: 87
                            onChanged: function(v) { root.manualTemp = v; } Layout.fillWidth: true
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: "As curvas de ventoinha ficam nas abas Ventoinha CPU e Ventoinha GPU. O asusd tem o tuning automático pausado enquanto o manual estiver ativo neste modo."
                        color: theme.muted; font.pixelSize: 10; wrapMode: Text.Wrap
                    }
                }
                FanCurveEditor { id: manualCpuEditor; title: "Ventoinha CPU — " + root.profileLabel(root.profileNow) }
                FanCurveEditor { id: manualGpuEditor; title: "Ventoinha GPU — " + root.profileLabel(root.profileNow) }
            }
        }
        footer: RowLayout {
            spacing: 8
            AppButton { text: "Restaurar padrão"; variant: "ghost"; enabled: !root.busy && root.manualMode.active === true; onClicked: { root.manualReset(); manualDialog.close(); } }
            Item { Layout.fillWidth: true }
            AppButton { text: "Fechar"; variant: "ghost"; onClicked: manualDialog.close() }
            AppButton { text: "Aplicar (" + root.profileLabel(root.profileNow) + ")"; variant: "primary"; enabled: !root.busy; onClicked: { root.manualApplyConfig(); manualDialog.close(); } }
        }
        background: Rectangle { color: theme.panel; radius: 2; border.color: theme.accentBorder; border.width: 1 }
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
        color: root.toastOk ? theme.accentWashToast : theme.errorBg
        border.color: root.toastOk ? root.cAmberBorder : theme.errorBorder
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
            color: theme.textStrong; font.pixelSize: 13; wrapMode: Text.Wrap; lineHeight: 1.35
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
        background: Rectangle { color: theme.panel; radius: 2; border.color: root.cAmberBorder; border.width: 1 }
    }
    C.Dialog {
        id: confirmMux
        title: root.pendingGpuMode === "ultimate" ? "Ativar Ultimate (painel na RTX 4060)?"
             : root.pendingGpuMode === "optimized" ? "Ativar Otimizado (painel volta para a Intel)?"
             : root.pendingGpuMode === "eco" ? "Ativar Eco (painel volta para a Intel)?"
             : "Usar Standard (painel volta para a Intel)?"
        modal: true; anchors.centerIn: parent; width: 580
        onAccepted: root.doMuxSwitch()
        contentItem: Text {
            text: root.muxTarget === "dgpu"
                ? "A tela será movida para a RTX 4060 com a sessão aberta. Ela pode piscar por alguns segundos. Salve seu trabalho e prefira estar conectado à tomada. Enquanto o painel estiver na RTX 4060, não suspenda o notebook: use o modo Standard ou reinicie antes de fechar a tampa. Continuar?"
                : (root.pendingGpuMode === "eco"
                    ? "O painel voltará para a placa Intel com a sessão aberta. A tela pode piscar por alguns segundos. Depois a RTX 4060 será bloqueada para economia. Continuar?"
                    : (root.pendingGpuMode === "optimized"
                        ? "O painel voltará para a placa Intel com a sessão aberta. A tela pode piscar por alguns segundos. No modo Otimizado, a RTX 4060 assume a tela interna quando um jogo roda e, na bateria, o notebook passa a funcionar como no modo Eco. Continuar?"
                        : "O painel voltará para a placa Intel com a sessão aberta. A tela pode piscar por alguns segundos. A RTX 4060 fica disponível sob demanda e a Intel conduz a tela interna o tempo todo. Continuar?"))
            color: theme.textStrong; font.pixelSize: 13; wrapMode: Text.Wrap; lineHeight: 1.35
        }
        footer: RowLayout {
            spacing: 8
            Item { Layout.fillWidth: true }
            AppButton { text: "Cancelar"; variant: "ghost"; onClicked: confirmMux.reject() }
            AppButton {
                text: root.pendingGpuMode === "ultimate" ? "Ativar Ultimate"
                    : root.pendingGpuMode === "optimized" ? "Ativar Otimizado"
                    : root.pendingGpuMode === "eco" ? "Ativar Eco"
                    : "Usar Standard"
                variant: root.muxTarget === "dgpu" ? "danger" : "primary"
                onClicked: confirmMux.accept()
            }
        }
        background: Rectangle { color: theme.panel; radius: 2; border.color: root.cAmberBorder; border.width: 1 }
    }
}
