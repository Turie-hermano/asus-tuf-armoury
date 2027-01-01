import QtQuick
import QtQuick.Controls as C
import QtQuick.Layouts

// Página "Definições do sistema" do notebook (FX507VV), com as abas do
// Armoury Crate original: Configuração do sistema, Memória, Desempenho da GPU,
// Iluminação, Áudio e Monitor de recursos.
Item {
    id: nb
    property var app: null
    property int currentTab: 0
    signal tabRequested(int index)

    readonly property var status: app ? app.status : ({})
    readonly property var caps: (status && status.capabilities) ? status.capabilities : ({})
    readonly property var syscfg: status.system_config || ({})
    readonly property var tpCfg: syscfg.touchpad || ({})
    readonly property var shortcutCfg: syscfg.shortcut || ({})
    readonly property var modernCfg: syscfg.modern_standby || ({})
    readonly property var kbdCfg: app ? app.keyboardRgb : ({})
    readonly property var cpuCfg: app ? app.cpuCores : ({})
    readonly property var displayCfg: app ? app.display : ({})
    readonly property var ecoRefreshCfg: app ? app.ecoRefresh : ({})

    readonly property var allTabs: [
        "Configuração do sistema", "Memória", "Desempenho da GPU",
        "Iluminação", "Áudio", "Monitor de recursos"
    ]
    readonly property var visibleTabIndexes: {
        var out = [];
        for (var i = 0; i < allTabs.length; i++) {
            if (i === 3 && nb.caps.keyboard_rgb !== true) continue;
            out.push(i);
        }
        return out;
    }
    readonly property var tabs: visibleTabIndexes.map(function(i) { return allTabs[i]; })
    readonly property bool showExperimentalMultimodel: app ? app.exactFx507vv !== true : false
    function ensureValidTab() {
        if (visibleTabIndexes.indexOf(currentTab) < 0 && visibleTabIndexes.length > 0)
            tabRequested(visibleTabIndexes[0]);
    }

    // drafts de configuração
    property int draftP: -1
    property int draftE: -1
    property bool cpuDirty: false
    property bool tpBusy: false

    // iluminação
    property bool lightLoaded: false
    property string lightMode: "static"
    property string lightColor: "#FFB000"
    property string lightSpeed: "normal"
    property int lightBrightness: 2

    // memória / GPU
    property var memProcs: []
    property int memCount: 0
    property real memTotalMb: 0
    property string memError: ""
    property bool memLoading: false
    property var memSelected: ({})
    readonly property var visibleMem: nb.memProcs.filter(function(p) { return !p.critical; })

    property var gpuProcs: []
    property bool gpuAvailable: false
    property string gpuError: ""
    property bool gpuLoading: false
    property var gpuSelected: ({})
    readonly property var visibleGpu: nb.gpuProcs.filter(function(p) { return !p.critical; })

    // overdrive do painel
    property bool odSupported: false
    property bool odChecked: false
    property bool odEnabled: false
    property bool odLoading: false
    property bool odBusy: false
    property string odNote: ""
    property double odLastCheck: 0

    property var pendingPids: []
    property string pendingKind: ""
    property real pendingMb: 0

    function parse(s) {
        try { return JSON.parse(s); }
        catch (e) { return { ok: false, error: "Resposta inválida do serviço." }; }
    }
    function gb(v) { return Number(v || 0).toFixed(1).replace(".", ",") + " GB"; }
    function mb(v) { return Number(v || 0).toFixed(1).replace(".", ",") + " MB"; }
    function resetCpuDraft() {
        if (cpuCfg && cpuCfg.ok === true) {
            draftP = Number(cpuCfg.p_online !== undefined ? cpuCfg.p_online : 1);
            draftE = Number(cpuCfg.e_online !== undefined ? cpuCfg.e_online : 0);
            cpuDirty = false;
        }
    }
    function applyCpuCores() {
        if (!app || app.busy) return;
        var wantP = nb.draftP, wantE = nb.draftE;
        nb.cpuDirty = false;
        app.runHelper("Aplicar núcleos de CPU", ["cpu-cores", "set", "--p", String(wantP), "--e", String(wantE)]);
    }
    function setTouchpad(want) {
        if (nb.tpBusy) return;
        nb.tpBusy = true;
        var r = parse(backend.setTouchpad(want));
        nb.tpBusy = false;
        app.showToast("Touchpad", r.ok === true,
            r.ok === true ? (want ? "Touchpad ativado." : "Touchpad desativado.") :
                           (r.error ? String(r.error) : "Não foi possível alterar o touchpad."));
        app.refresh();
    }
    function copyMap(m) {
        var n = {};
        for (var k in m) if (m[k]) n[k] = true;
        return n;
    }
    function toggleSel(which, pid) {
        if (which === "mem") {
            var m = copyMap(nb.memSelected);
            if (m[pid]) delete m[pid]; else m[pid] = true;
            nb.memSelected = m;
        } else {
            var gm = copyMap(nb.gpuSelected);
            if (gm[pid]) delete gm[pid]; else gm[pid] = true;
            nb.gpuSelected = gm;
        }
    }
    function selectedList(which) {
        var src = which === "mem" ? nb.memSelected : nb.gpuSelected;
        var arr = [];
        for (var k in src) if (src[k]) arr.push(Number(k));
        return arr;
    }
    function selectedCount(which) { return selectedList(which).length; }
    function selectedMb(which) {
        var src = which === "mem" ? nb.visibleMem : nb.visibleGpu;
        var map = which === "mem" ? nb.memSelected : nb.gpuSelected;
        var total = 0;
        for (var i = 0; i < src.length; i++) if (map[src[i].pid]) total += Number(src[i].rss_mb || 0);
        return total;
    }
    function selectAll(which, on) {
        var src = which === "mem" ? nb.visibleMem : nb.visibleGpu;
        var m = {};
        if (on) for (var i = 0; i < src.length; i++) m[src[i].pid] = true;
        if (which === "mem") nb.memSelected = m; else nb.gpuSelected = m;
    }
    function askRelease(which) {
        var pids = selectedList(which);
        if (pids.length === 0) return;
        nb.pendingPids = pids;
        nb.pendingKind = which;
        nb.pendingMb = selectedMb(which);
        confirmRelease.open();
    }
    function doRelease() {
        var pids = nb.pendingPids;
        var kind = nb.pendingKind;
        confirmRelease.close();
        if (pids.length === 0) return;
        var r = parse(backend.releaseProcesses(pids.join(",")));
        app.showToast(kind === "mem" ? "Liberar memória" : "Parar processos da GPU", r.ok === true,
            r.ok === true ? ("Encerrado(s): " + (r.killed !== undefined ? r.killed : pids.length) + " processo(s).")
                          : (r.error ? String(r.error) : "Não foi possível encerrar os processos."));
        if (kind === "mem") { nb.memSelected = {}; nb.refreshMemory(); }
        else { nb.gpuSelected = {}; nb.refreshGpu(); }
    }

    function refreshMemory() {
        if (nb.memLoading) return;
        nb.memLoading = true;
        var r = parse(backend.memoryProcesses());
        nb.memProcs = (r && r.processes) ? r.processes : [];
        nb.memCount = (r && r.count !== undefined) ? r.count : nb.memProcs.length;
        nb.memTotalMb = (r && r.rss_total_mb !== undefined) ? r.rss_total_mb : 0;
        nb.memError = (r && r.ok === true) ? "" : (r && r.error ? String(r.error) : "Não foi possível listar os processos.");
        nb.memSelected = {};
        nb.memLoading = false;
    }
    function refreshGpu() {
        if (nb.gpuLoading) return;
        nb.gpuLoading = true;
        var r = parse(backend.gpuProcesses());
        nb.gpuProcs = (r && r.processes) ? r.processes : [];
        nb.gpuAvailable = !!(r && r.available === true);
        nb.gpuError = (r && r.ok === true) ? "" : (r && r.error ? String(r.error) : "");
        nb.gpuSelected = {};
        nb.gpuLoading = false;
    }
    function refreshPanelOverdrive(force) {
        if (nb.caps.panel_overdrive !== true) { nb.odSupported = false; return; }
        if (nb.odLoading) return;
        var now = Date.now();
        if (!force && nb.odChecked && (now - nb.odLastCheck) < 4000) return;
        nb.odLoading = true;
        var r = parse(backend.runHelper(["panel-overdrive", "status"]));
        nb.odLoading = false;
        nb.odChecked = true;
        nb.odLastCheck = Date.now();
        if (r && r.ok === true && r.supported === true) {
            nb.odSupported = true;
            nb.odEnabled = r.enabled === true;
            nb.odNote = "";
        } else {
            nb.odSupported = false;
            nb.odEnabled = false;
            nb.odNote = (r && r.supported === false)
                ? "Este painel não oferece controle de overdrive."
                : "Não foi possível consultar o overdrive do painel agora.";
        }
    }
    function setPanelOverdrive(want) {
        if (!app || app.busy || nb.odLoading || nb.odBusy || !nb.odSupported) return;
        nb.odBusy = true;
        var r = app.runHelper("Painel Overdrive", ["panel-overdrive", "set", want ? "1" : "0"]);
        nb.odBusy = false;
        if (r && r.ok === true) {
            nb.odSupported = true;
            nb.odEnabled = (r.enabled !== undefined && r.enabled !== null) ? r.enabled === true : want;
            nb.odNote = "";
        }
    }
    function syncLighting(force) {
        if (!force && nb.lightLoaded && nb.lightMode.length > 0) return;
        if (kbdCfg && kbdCfg.ok === true) {
            nb.lightMode = kbdCfg.mode || "static";
            nb.lightColor = kbdCfg.color || "#FFB000";
            nb.lightSpeed = kbdCfg.speed || "normal";
            var b = Number(kbdCfg.brightness);
            nb.lightBrightness = (b >= 0 && b <= 3) ? b : 2;
        }
        nb.lightLoaded = true;
    }
    function applyLighting(resetDefault) {
        if (!app || app.busy) return;
        if (resetDefault) { nb.lightMode = "static"; nb.lightColor = "#FFB000"; nb.lightSpeed = "normal"; nb.lightBrightness = 2; }
        var hex = String(nb.lightColor || "#FFB000").replace("#", "").toUpperCase();
        if (!/^[0-9A-F]{6}$/.test(hex)) {
            app.showToast("Iluminação do teclado", false, "Cor inválida. Escolha a cor novamente no seletor.");
            return;
        }
        app.runHelper("Iluminação do teclado", [
            "keyboard-rgb", "set",
            "--mode", nb.lightMode,
            "--color", hex,
            "--speed", nb.lightSpeed,
            "--brightness", String(nb.lightBrightness)
        ]);
        nb.lightLoaded = false;
    }
    function colorName(c) { return c.toUpperCase(); }
    function brightnessLabel(v) {
        if (v <= 0) return "Desligado";
        if (v === 1) return "Baixo (33%)";
        if (v === 2) return "Médio (67%)";
        return "Alto (100%)";
    }
    function modeLabel(m) {
        if (m === "static") return "Estático";
        if (m === "breathe") return "Intermitente";
        if (m === "strobe") return "Estroboscópio";
        if (m === "cycle") return "Ciclo de cor";
        return "Estático";
    }

    Component.onCompleted: { ensureValidTab(); resetCpuDraft(); syncLighting(true); }
    onVisibleTabIndexesChanged: ensureValidTab()
    onCurrentTabChanged: {
        if (visibleTabIndexes.indexOf(currentTab) < 0) { ensureValidTab(); return; }
        if (currentTab === 0 && !nb.cpuDirty) resetCpuDraft();
        if (currentTab === 1) refreshMemory();
        if (currentTab === 2) { refreshGpu(); refreshPanelOverdrive(false); }
        if (currentTab === 3) { nb.lightLoaded = false; syncLighting(true); }
        if (currentTab === 4 && app) app.refreshAudio();
        if (currentTab === 5) refreshGpu();
    }
    Connections {
        target: nb
        function onCpuCfgChanged() {
            if (nb.cpuCfg && nb.cpuCfg.ok === true && !nb.cpuDirty) nb.resetCpuDraft();
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Abas internas do notebook — 6 itens dividindo a largura igualmente
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 62
            color: theme.bg
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: theme.lineSoft }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 28; anchors.rightMargin: 28
                anchors.topMargin: 6; anchors.bottomMargin: 4
                spacing: 12
                Row {
                    id: tabsRow
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 4
                    Repeater {
                        model: nb.visibleTabIndexes
                        delegate: Rectangle {
                            readonly property int tabIndex: modelData
                            width: (tabsRow.width - Math.max(0, nb.visibleTabIndexes.length - 1) * tabsRow.spacing) / Math.max(1, nb.visibleTabIndexes.length)
                            height: tabsRow.height
                            radius: 2
                            color: nb.currentTab === tabIndex ? theme.accentSelected : (tabMouse.containsMouse ? theme.surfaceHover : "transparent")
                            Rectangle {
                                visible: nb.currentTab === tabIndex
                                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                height: 2; color: theme.accent
                            }
                            Text {
                                id: tabText
                                anchors.centerIn: parent
                                width: parent.width - 12
                                text: nb.allTabs[tabIndex]
                                color: nb.currentTab === tabIndex ? theme.text : theme.text2
                                font.pixelSize: 12
                                fontSizeMode: Text.HorizontalFit
                                minimumPixelSize: 9
                                font.weight: nb.currentTab === tabIndex ? Font.DemiBold : Font.Normal
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                verticalAlignment: Text.AlignVCenter
                            }
                            MouseArea {
                                id: tabMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: nb.tabRequested(tabIndex)
                            }
                        }
                    }
                }
                Pill {
                    visible: nb.showExperimentalMultimodel
                    label: "MULTIMODELO EXPERIMENTAL"
                    tone: theme.muted
                    Layout.alignment: Qt.AlignVCenter
                }
            }
        }

        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: nb.currentTab

            // ================= ABA 0: CONFIGURAÇÃO DO SISTEMA =================
            C.ScrollView {
                id: tab0; clip: true; contentWidth: availableWidth
                C.ScrollBar.vertical.policy: C.ScrollBar.AsNeeded
                ColumnLayout {
                    width: tab0.availableWidth - 56; x: 28; y: 14; spacing: 10

                    RowLayout {
                        Layout.fillWidth: true; spacing: 8
                        Text {
                            Layout.fillWidth: true
                            text: "Configuração do sistema"
                            color: theme.text; font.pixelSize: 17; font.weight: Font.DemiBold
                        }
                        AppButton {
                            text: "Ajuda"
                            iconName: "info"; iconFallback: "dialog-information"
                            variant: "ghost"
                            implicitHeight: 30
                            onClicked: helpSystem.open()
                        }
                    }

                    Card {
                        visible: nb.caps.cpu_p_e_cores === true
                        Layout.fillWidth: true
                        title: "Configuração de núcleos de CPU"
                        subtitle: "Escolha quantos núcleos P-Core e E-Core ficam ativos. Reduzir núcleos economiza energia e pode reduzir o desempenho máximo."
                        RowLayout {
                            Layout.fillWidth: true; spacing: 24
                            Stepper {
                                id: pStepper
                                label: "P-Core"
                                value: nb.draftP >= 0 ? nb.draftP : Number(nb.cpuCfg.p_online || 6)
                                minimum: 1
                                maximum: Number(nb.cpuCfg.p_total || 6)
                                enabled: !app.busy && nb.cpuCfg.ok === true
                                onChanged: function(v) { nb.draftP = v; nb.cpuDirty = true; }
                            }
                            Stepper {
                                id: eStepper
                                label: "E-Core"
                                value: nb.draftE >= 0 ? nb.draftE : Number(nb.cpuCfg.e_online || 4)
                                minimum: 0
                                maximum: Number(nb.cpuCfg.e_total || 4)
                                enabled: !app.busy && nb.cpuCfg.ok === true
                                onChanged: function(v) { nb.draftE = v; nb.cpuDirty = true; }
                            }
                            Item { Layout.fillWidth: true }
                            AppButton {
                                text: "Aplicar"
                                variant: "primary"
                                enabled: !app.busy && nb.cpuCfg.ok === true &&
                                         (pStepper.value !== Number(nb.cpuCfg.p_online) || eStepper.value !== Number(nb.cpuCfg.e_online))
                                onClicked: nb.applyCpuCores()
                            }
                        }
                        Text {
                            text: nb.cpuCfg.ok === true
                                  ? ("Ativos agora: " + nb.cpuCfg.p_online + " P-core(s) e " + nb.cpuCfg.e_online + " E-core(s) de " +
                                     (nb.cpuCfg.p_total || 6) + " P e " + (nb.cpuCfg.e_total || 4) + " E. A alteração não é salva para o próximo boot.")
                                  : "Não foi possível ler a topologia de CPU deste sistema."
                            color: nb.cpuCfg.ok === true ? theme.textSoft : theme.accent
                            font.pixelSize: 11
                            wrapMode: Text.Wrap
                            Layout.fillWidth: true
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 14

                        Row {
                            id: toggleRow1
                            Layout.fillWidth: true
                            spacing: 14
                            ToggleCard {
                                width: (toggleRow1.width - 2 * toggleRow1.spacing) / 3
                                title: "Touchpad"
                                description: "Liga ou desliga o touchpad integrado nesta sessão."
                                iconName: "touchpad"; iconFallback: "input-touchpad"
                                checked: nb.tpCfg.enabled === true
                                available: nb.tpCfg.available === true
                                busy: nb.tpBusy || app.busy
                                onToggled: function(want) { nb.setTouchpad(want); }
                            }
                            ToggleCard {
                                visible: nb.caps.is_asus === true
                                width: (toggleRow1.width - 2 * toggleRow1.spacing) / 3
                                title: "Atalho (Tecla AC)"
                                description: "Substitui o ROG Control Center na Tecla AC, com backup e restauração."
                                iconName: "ac_key"; iconFallback: "input-keyboard"
                                checked: nb.shortcutCfg.owner === "tuf-control"
                                available: nb.shortcutCfg.available !== false
                                busy: app.busy
                                onToggled: function(want) { app.runHelper("Atalho do TUF Control", ["shortcut", want ? "enable" : "disable"]); }
                            }
                            ToggleCard {
                                width: (toggleRow1.width - 2 * toggleRow1.spacing) / 3
                                title: "Suspensão assistida"
                                description: "Hiberna após 60 min em suspensão para economizar bateria."
                                iconName: "modern_standby"; iconFallback: "system-suspend"
                                checked: nb.modernCfg.enabled === true
                                available: nb.modernCfg.available !== false || nb.modernCfg.enabled === true
                                busy: app.busy
                                onToggled: function(want) {
                                    app.runHelper(want ? "Ativar suspensão assistida" : "Desativar suspensão assistida",
                                                  ["modern-standby", want ? "enable" : "disable", "--delay-min", "60"]);
                                }
                            }
                        }

                        RowLayout {
                            visible: nb.shortcutCfg.both_active === true || !!(nb.shortcutCfg.warning && String(nb.shortcutCfg.warning).length > 0)
                            Layout.fillWidth: true
                            spacing: 8
                            AppIcon {
                                implicitWidth: 16; implicitHeight: 16
                                name: "warning"; fallback: "dialog-warning"
                                color: theme.accent
                                Layout.alignment: Qt.AlignTop
                            }
                            Text {
                                Layout.fillWidth: true
                                text: nb.shortcutCfg.warning && String(nb.shortcutCfg.warning).length > 0
                                      ? String(nb.shortcutCfg.warning)
                                      : "Os atalhos do TUF Control e do ROG Control Center estão ativos ao mesmo tempo para a Tecla AC."
                                color: theme.accent
                                font.pixelSize: 11
                                wrapMode: Text.Wrap
                            }
                        }

                        Row {
                            id: toggleRow2
                            visible: nb.caps.live_mux === true || (nb.caps.display_refresh === true && nb.caps.cardwire === true)
                            Layout.fillWidth: true
                            spacing: 14
                            ToggleCard {
                                visible: nb.caps.live_mux === true
                                width: (toggleRow2.width - toggleRow2.spacing) / 2
                                title: "Sincronização do modo de energia"
                                description: "Ativa o modo Otimizado: na tomada a RTX assume a tela nos jogos adicionados; na bateria aplica Silencioso e bloqueia a RTX."
                                iconName: "power_sync"; iconFallback: "system-run"
                                checked: app.policyAutoEnabled === true
                                busy: app.busy
                                onToggled: function(want) { app.setPowerSync(want); }
                            }
                            ToggleCard {
                                visible: nb.caps.display_refresh === true && nb.caps.cardwire === true
                                width: (toggleRow2.width - toggleRow2.spacing) / 2
                                title: "60 Hz no modo Eco"
                                description: "Usa 60 Hz no painel interno enquanto o modo Eco estiver ativo e restaura a maior taxa (165 Hz) fora dele."
                                iconName: "refresh_rate"; iconFallback: "video-display"
                                checked: nb.ecoRefreshCfg.enabled === true
                                busy: app.busy
                                onToggled: function(want) { app.setEcoRefresh(want); }
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true; spacing: 10
                        Pill {
                            label: nb.modernCfg.preflight && nb.modernCfg.preflight.ok === true ? "SUSPENSÃO ASSISTIDA • PRÉ-REQUISITOS OK" : "SUSPENSÃO ASSISTIDA • PRÉ-REQUISITOS PENDENTES"
                            tone: nb.modernCfg.preflight && nb.modernCfg.preflight.ok === true ? theme.accent : theme.red
                        }
                        Text {
                            visible: nb.modernCfg.enabled === true
                            text: "Ativo • hiberna após " + (nb.modernCfg.delay_min || 60) + " min"
                            color: theme.accent; font.pixelSize: 11
                        }
                        Item { Layout.fillWidth: true }
                    }
                }
            }

            // ================= ABA 1: MEMÓRIA =================
            C.ScrollView {
                id: tab1; clip: true; contentWidth: availableWidth
                C.ScrollBar.vertical.policy: C.ScrollBar.AsNeeded
                ColumnLayout {
                    width: tab1.availableWidth - 56; x: 28; y: 20; spacing: 14
                    Card {
                        Layout.fillWidth: true
                        title: "Processos em segundo plano"
                        subtitle: "Selecione os processos que deseja desativar enquanto joga ou para liberar memória RAM. Apenas processos do seu usuário são listados."
                        RowLayout {
                            Layout.fillWidth: true; spacing: 8
                            Text {
                                Layout.fillWidth: true
                                text: nb.memError.length > 0 ? nb.memError :
                                      (nb.memLoading ? "Carregando processos…" :
                                      (nb.visibleMem.length === 0 ? "Nenhum processo de usuário elegível encontrado." :
                                       nb.memCount + " processos do usuário • " + mb(nb.memTotalMb)))
                                color: nb.memError.length > 0 ? theme.accent : theme.textSoft
                                font.pixelSize: 12
                                wrapMode: Text.Wrap
                            }
                            AppButton {
                                text: "Atualizar"; iconName: "refresh"; iconFallback: "view-refresh"; variant: "ghost"
                                enabled: !nb.memLoading
                                onClicked: nb.refreshMemory()
                            }
                            AppButton {
                                text: nb.selectedCount("mem") > 0 ? ("Liberar (" + nb.selectedCount("mem") + ")") : "Liberar"
                                variant: "primary"
                                enabled: nb.selectedCount("mem") > 0 && !nb.memLoading
                                onClicked: nb.askRelease("mem")
                            }
                        }
                    }
                    Card {
                        Layout.fillWidth: true
                        RowLayout {
                            Layout.fillWidth: true; spacing: 10
                            Rectangle {
                                width: 16; height: 16; radius: 1
                                color: nb.selectedCount("mem") > 0 && nb.selectedCount("mem") === nb.visibleMem.length ? theme.accent : "transparent"
                                border.color: theme.accent; border.width: 1
                                Text { anchors.centerIn: parent; visible: parent.color !== "transparent"; text: "✓"; color: theme.onAccent; font.pixelSize: 11; font.weight: Font.Bold }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: nb.selectAll("mem", nb.selectedCount("mem") !== nb.visibleMem.length) }
                            }
                            Text { text: "Processo e comando"; color: theme.text2; font.pixelSize: 11; Layout.fillWidth: true }
                            Text { text: "Memória"; color: theme.text2; font.pixelSize: 11; Layout.preferredWidth: 90; horizontalAlignment: Text.AlignRight }
                        }
                        Rectangle { Layout.fillWidth: true; height: 1; color: theme.lineStrong }
                        Text {
                            visible: nb.visibleMem.length === 0 && !nb.memLoading
                            Layout.fillWidth: true
                            text: "Nenhum processo de usuário para mostrar. Feche aplicativos abertos ou clique em Atualizar."
                            color: theme.muted; font.pixelSize: 12; wrapMode: Text.Wrap
                        }
                        Repeater {
                            model: nb.visibleMem
                            delegate: Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 54
                                color: nb.memSelected[modelData.pid] ? theme.accentWash : (rowMouse.containsMouse ? theme.surfaceHover2 : "transparent")
                                radius: 2
                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 2; anchors.rightMargin: 6; anchors.topMargin: 4; anchors.bottomMargin: 4; spacing: 10
                                    Rectangle {
                                        width: 16; height: 16; radius: 1
                                        color: nb.memSelected[modelData.pid] ? theme.accent : "transparent"
                                        border.color: nb.memSelected[modelData.pid] ? theme.accent : theme.textDisabled; border.width: 1
                                        Text { anchors.centerIn: parent; visible: nb.memSelected[modelData.pid] === true; text: "✓"; color: theme.onAccent; font.pixelSize: 11; font.weight: Font.Bold }
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 1
                                        Text { text: modelData.name || "Processo sem nome"; color: theme.text; font.pixelSize: 13; elide: Text.ElideRight; wrapMode: Text.NoWrap; Layout.fillWidth: true }
                                        Text { visible: modelData.cmd && modelData.cmd.length > 0; text: modelData.cmd || ""; color: theme.textSoft; font.pixelSize: 11; elide: Text.ElideMiddle; wrapMode: Text.NoWrap; Layout.fillWidth: true }
                                    }
                                    Text { text: mb(modelData.rss_mb); color: theme.text; font.pixelSize: 12; font.weight: Font.DemiBold; Layout.preferredWidth: 90; horizontalAlignment: Text.AlignRight }
                                }
                                MouseArea {
                                    id: rowMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: nb.toggleSel("mem", modelData.pid)
                                    C.ToolTip.delay: 500
                                    C.ToolTip.visible: containsMouse
                                    C.ToolTip.text: (modelData.name || "Processo sem nome") +
                                        (modelData.cmd && modelData.cmd.length > 0 ? "\n" + modelData.cmd : "") +
                                        "\nPID " + modelData.pid
                                }
                            }
                        }
                    }
                }
            }

            // ================= ABA 2: DESEMPENHO DA GPU =================
            C.ScrollView {
                id: tab2; clip: true; contentWidth: availableWidth
                C.ScrollBar.vertical.policy: C.ScrollBar.AsNeeded
                ColumnLayout {
                    width: tab2.availableWidth - 56; x: 28; y: 20; spacing: 14

                    Card {
                        visible: app.capLiveMux !== true
                            && (app.capDisplayMux === true || (app.capIsAsus === true && app.capModelSupported === true))
                        Layout.fillWidth: true
                        title: app.capDisplayMux !== true
                            ? "MUX indisponível"
                            : (app.capModelSupported !== true
                                ? "Painel com MUX físico detectado"
                                : "MUX indisponível no momento")
                        subtitle: app.capDisplayMux !== true
                            ? "Detecção do painel interno incompleta"
                            : (app.capModelSupported !== true
                                ? "Troca ao vivo não validada para este modelo"
                                : "Gate de compatibilidade: " + String(app.caps.compat_state || "indisponível"))
                        Text {
                            Layout.fillWidth: true
                            text: {
                                if (app.capDisplayMux !== true) {
                                    return "O hardware não expôs o painel interno como eDP nas duas GPUs e o atributo gpu_mux_mode do asus-wmi não está presente. Por segurança, os controles de MUX, Ultimate, Otimizado e auto-MUX ficam ocultos.";
                                }
                                if (app.capModelSupported !== true) {
                                    return "O hardware indica um MUX de display, mas o modelo " + app.deviceName() + " não está na lista de modelos validados para troca ao vivo. Por segurança, os controles de MUX, Ultimate, Otimizado e auto-MUX ficam ocultos.";
                                }
                                var rs = app.caps.compat_reasons || [];
                                var extra = rs.length > 0 ? " Motivo: " + rs.join("; ") + "." : "";
                                return "A troca ao vivo do MUX está bloqueada pelo gate de compatibilidade (" + String(app.caps.compat_state || "indisponível") + ")." + extra + " Os controles de MUX, Ultimate, Otimizado e auto-MUX ficam ocultos até a compatibilidade ser restaurada.";
                            }
                            color: theme.textSoft; font.pixelSize: 12; wrapMode: Text.Wrap
                        }
                    }

                    RowLayout {
                        visible: app.capLiveMux === true || app.capCardwire === true
                        Layout.fillWidth: true
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 2
                            Text { text: "Modo atual: " + app.modeDisplay(); color: theme.text; font.pixelSize: 19; font.weight: Font.DemiBold }
                            Text { text: app.modeSummary(); color: theme.text2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true }
                        }
                        Pill { visible: app.capLiveMux === true; label: "PAINEL: " + (app.muxState === "dgpu" ? "GPU DEDICADA" : "GPU INTEGRADA"); tone: theme.accent }
                    }

                    RowLayout {
                        visible: app.capLiveMux === true || app.capCardwire === true
                        Layout.fillWidth: true; spacing: 10
                        ModeTile {
                            visible: app.capLiveMux === true
                            Layout.fillWidth: true
                            title: "Ultimate"
                            subtitle: "Tela ligada direto na RTX 4060"
                            icon: "gpu_ultimate"; iconOn: "gpu_ultimate_on"; iconFallback: "video-display"
                            explanation: "A dGPU controla integralmente a tela interna, entregando o máximo de desempenho."
                            active: app.ultimateActive
                            bullets: ["Maior desempenho em jogos e criação", "Mais consumo de energia — ideal na tomada"]
                            buttonText: app.ultimateActive ? "Em uso" : "Ativar Ultimate"
                            buttonVariant: "danger"
                            buttonEnabled: !app.busy && !app.ultimateActive
                            onClicked: app.activateUltimate()
                        }
                        ModeTile {
                            visible: app.capLiveMux === true || app.capCardwire === true
                            Layout.fillWidth: true
                            title: "Standard"
                            subtitle: "Tela sempre na GPU integrada; GPU dedicada sob demanda"
                            icon: "gpu_standard"; iconOn: "gpu_standard_on"; iconFallback: "computer"
                            explanation: "A tela interna é gerenciada pela GPU integrada o tempo todo; a GPU dedicada renderiza sob demanda e envia a imagem pela iGPU."
                            active: app.standardActive
                            bullets: ["A GPU integrada conduz a tela interna, inclusive em jogos", "A GPU dedicada acelera jogos e aplicativos sob demanda"]
                            buttonText: app.standardActive ? "Em uso" : "Usar Standard"
                            buttonEnabled: !app.busy && !app.standardActive
                            onClicked: app.activateStandard()
                        }
                        ModeTile {
                            visible: app.capCardwire === true
                            Layout.fillWidth: true
                            title: "Eco"
                            subtitle: "GPU dedicada bloqueada para economizar"
                            icon: "gpu_eco"; iconOn: "gpu_eco_on"; iconFallback: "battery-good"
                            explanation: "A GPU dedicada fica bloqueada e desligada; a tela interna é controlada apenas pela GPU integrada, economizando bateria."
                            active: app.ecoActive
                            bullets: ["Menor consumo, temperatura e ruído", "Desempenho gráfico reduzido"]
                            buttonText: app.ecoActive ? "Em uso" : "Ativar Eco"
                            buttonEnabled: !app.busy && !app.ecoActive
                            onClicked: app.activateEco()
                        }
                        ModeTile {
                            visible: app.capLiveMux === true
                            Layout.fillWidth: true
                            title: "Otimizado"
                            subtitle: "Automático: RTX em jogos; Eco na bateria"
                            icon: "gpu_auto"; iconOn: "gpu_auto_on"; iconFallback: "emblem-system"
                            explanation: app.optimizedTileExplanation()
                            active: app.optimizedActive
                            bullets: ["Tomada: RTX assume a tela nos jogos adicionados", "Bateria: economia como no modo Eco"]
                            buttonText: app.optimizedActive ? "Em uso" : "Ativar Otimizado"
                            buttonEnabled: !app.busy && !app.optimizedActive
                            onClicked: app.activateOptimized()
                        }
                    }

                    RowLayout {
                        visible: app.capLiveMux === true || app.capCardwire === true
                        Layout.fillWidth: true; spacing: 14
                        Card {
                            visible: app.capLiveMux === true
                            Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                            title: "Painel atual"
                            subtitle: "Alternância entre a iGPU e a RTX 4060 com a sessão aberta"
                            RowLayout {
                                Layout.fillWidth: true; spacing: 10
                                Pill {
                                    label: app.muxState === "dgpu" ? "RTX 4060 (dGPU)" : "Intel (iGPU)"
                                    tone: theme.accent
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: app.muxState === "dgpu"
                                          ? (app.optimizedActive
                                              ? (app.gameNameRunning().length > 0
                                                  ? "Modo Otimizado: a RTX 4060 assumiu a tela para " + app.gameNameRunning() + "."
                                                  : "Modo Otimizado: a RTX 4060 está conduzindo a tela interna.")
                                              : "A RTX 4060 controla diretamente a tela interna, com máximo desempenho.")
                                          : (app.optimizedActive
                                              ? "Modo Otimizado: a tela fica na iGPU e passa para a RTX 4060 quando um jogo adicionado roda."
                                              : (app.cwIntegrated
                                                  ? "A RTX 4060 está bloqueada e a tela interna é controlada pela iGPU."
                                                  : "A tela interna é gerenciada pela iGPU; a RTX 4060 renderiza sob demanda."))
                                    color: theme.textSoft; font.pixelSize: 12; wrapMode: Text.Wrap; lineHeight: 1.2
                                }
                            }
                            Text {
                                text: "A tela pode piscar por alguns segundos. Salve seu trabalho. Não suspenda o notebook enquanto o painel estiver na RTX 4060; volte ao Standard ou reinicie antes de fechar a tampa."
                                color: theme.textSoft; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true; lineHeight: 1.25
                            }
                            RowLayout { Layout.fillWidth: true; spacing: 8
                                AppButton { text: "Ativar Ultimate"; variant: "danger"; enabled: !app.busy && !app.ultimateActive; onClicked: app.activateUltimate() }
                                AppButton { text: "Voltar para Standard"; variant: "ghost"; enabled: !app.busy && app.muxState === "dgpu" && !app.standardActive; onClicked: app.activateStandard() }
                                AppButton {
                                    visible: app.muxConsentValid
                                    text: "Revogar consentimento MUX"
                                    variant: "quiet"
                                    enabled: !app.busy
                                    onClicked: app.runHelper("Revogar consentimento MUX", ["mux", "consent", "disable"])
                                }
                            }
                        }
                        Card {
                            visible: app.capCardwire === true
                            Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                            title: "Economia da GPU dedicada"
                            subtitle: "Estado da placa e Eco ao iniciar"
                            Text { text: app.gpuEconomyLabel(); color: theme.text; font.pixelSize: 18; font.weight: Font.DemiBold }
                            Text {
                                text: app.ecoEnabled
                                      ? (app.ecoEffective ? "O Eco ao iniciar está ativo e a RTX 4060 entra em economia máxima desde a inicialização." : "O Eco ao iniciar está ativado; é necessário reiniciar para entrar em vigor.")
                                      : "Para a RTX 4060 economizar ao máximo desde a inicialização, ative o Eco ao iniciar. É necessário reiniciar para aplicar."
                                color: theme.textSoft; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                            }
                            RowLayout { Layout.fillWidth: true; spacing: 8
                                Pill { visible: app.ecoEnabled; label: app.ecoEffective ? "ECONOMIA MÁXIMA ATIVA" : "REQUER REINICIALIZAÇÃO"; tone: theme.accent }
                            }
                            RowLayout { Layout.fillWidth: true; spacing: 8
                                AppButton { text: app.ecoEnabled ? "Desativar Eco ao iniciar" : "Ativar Eco ao iniciar"; variant: app.ecoEnabled ? "ghost" : "primary"; enabled: !app.busy; onClicked: app.openEcoConfirm(!app.ecoEnabled) }
                            }
                        }
                    }

                    Card {
                        visible: app.capPanelOverdrive === true
                        Layout.fillWidth: true
                        title: "Overdrive do painel"
                        subtitle: "Brilho máximo e tempo de resposta do painel interno"
                        icon: "brightness"; iconFallback: "video-display"
                        RowLayout {
                            Layout.fillWidth: true; spacing: 12
                            Pill {
                                visible: nb.odSupported
                                label: nb.odEnabled ? "ATIVADO" : "DESATIVADO"
                                tone: nb.odEnabled ? theme.accent : theme.textDim
                            }
                            Text {
                                Layout.fillWidth: true
                                text: nb.odSupported
                                      ? (nb.odEnabled ? "O overdrive do painel está ativo." : "O overdrive do painel está desativado.")
                                      : (nb.odNote.length > 0 ? nb.odNote :
                                         (nb.odLoading ? "Consultando overdrive do painel…" : "Overdrive do painel indisponível neste sistema."))
                                color: nb.odSupported ? theme.textSoft : theme.muted
                                font.pixelSize: nb.odSupported ? 12 : 11
                                wrapMode: Text.Wrap
                            }
                            Rectangle {
                                visible: nb.odSupported
                                width: 44; height: 22; radius: 2
                                color: nb.odEnabled ? theme.accent : theme.border
                                border.color: nb.odEnabled ? theme.accent : theme.borderBright
                                border.width: 1
                                opacity: (nb.odBusy || app.busy) ? 0.5 : 1
                                Rectangle {
                                    width: 16; height: 16; radius: 1
                                    y: 3
                                    x: nb.odEnabled ? 25 : 3
                                    color: nb.odEnabled ? theme.onAccent : theme.text2
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    enabled: nb.odSupported && !nb.odBusy && !app.busy
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: nb.setPanelOverdrive(!nb.odEnabled)
                                }
                            }
                            AppButton {
                                text: "Atualizar"
                                iconName: "refresh"; iconFallback: "view-refresh"
                                variant: "ghost"
                                enabled: !nb.odLoading && !nb.odBusy && !app.busy
                                onClicked: nb.refreshPanelOverdrive(true)
                            }
                        }
                    }

                    Card {
                        Layout.fillWidth: true
                        title: "Processos usando a GPU dedicada"
                        subtitle: "Aplicativos usando a GPU dedicada neste momento. Feche-os para economizar energia."
                        RowLayout {
                            Layout.fillWidth: true; spacing: 8
                            Text {
                                Layout.fillWidth: true
                                text: nb.gpuError.length > 0 ? nb.gpuError :
                                      (nb.gpuLoading ? "Consultando processos da GPU…" :
                                      (!nb.gpuAvailable ? "A GPU dedicada está desligada ou em economia no momento." :
                                       (nb.visibleGpu.length === 0 ? "Nenhum processo do usuário usando a GPU agora." :
                                        nb.visibleGpu.length + " processo(s) usando a GPU")))
                                color: nb.gpuError.length > 0 ? theme.accent : theme.textSoft; font.pixelSize: 12; wrapMode: Text.Wrap
                            }
                            AppButton { text: "Atualizar"; iconName: "refresh"; iconFallback: "view-refresh"; variant: "ghost"; enabled: !nb.gpuLoading; onClicked: nb.refreshGpu() }
                            AppButton {
                                text: nb.selectedCount("gpu") > 0 ? ("Parar (" + nb.selectedCount("gpu") + ")") : "Parar selecionados"
                                variant: "primary"
                                enabled: nb.selectedCount("gpu") > 0
                                onClicked: nb.askRelease("gpu")
                            }
                            AppButton {
                                text: "Parar tudo"
                                variant: "ghost"
                                enabled: nb.visibleGpu.length > 0
                                onClicked: { nb.selectAll("gpu", true); nb.askRelease("gpu"); }
                            }
                        }
                        Rectangle { Layout.fillWidth: true; height: 1; color: theme.lineStrong }
                        RowLayout {
                            Layout.fillWidth: true; spacing: 10; Layout.leftMargin: 2; Layout.rightMargin: 6
                            Item { width: 16; height: 1 }
                            Text { text: "Processo e comando"; color: theme.text2; font.pixelSize: 11; Layout.fillWidth: true }
                            Text { text: "Memória GPU"; color: theme.text2; font.pixelSize: 11; Layout.preferredWidth: 84; horizontalAlignment: Text.AlignRight }
                            Text { text: "RAM"; color: theme.text2; font.pixelSize: 11; Layout.preferredWidth: 80; horizontalAlignment: Text.AlignRight }
                        }
                        Text { visible: nb.visibleGpu.length === 0; Layout.fillWidth: true; text: "Nenhum processo para mostrar."; color: theme.muted; font.pixelSize: 11 }
                        Repeater {
                            model: nb.visibleGpu
                            delegate: Rectangle {
                                Layout.fillWidth: true; Layout.preferredHeight: 54; radius: 2
                                color: nb.gpuSelected[modelData.pid] ? theme.accentWash : (gpuMouse.containsMouse ? theme.surfaceHover2 : "transparent")
                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 2; anchors.rightMargin: 6; anchors.topMargin: 4; anchors.bottomMargin: 4; spacing: 10
                                    Rectangle {
                                        width: 16; height: 16; radius: 1
                                        color: nb.gpuSelected[modelData.pid] ? theme.accent : "transparent"
                                        border.color: nb.gpuSelected[modelData.pid] ? theme.accent : theme.textDisabled; border.width: 1
                                        Text { anchors.centerIn: parent; visible: nb.gpuSelected[modelData.pid] === true; text: "✓"; color: theme.onAccent; font.pixelSize: 11; font.weight: Font.Bold }
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 1
                                        Text { text: modelData.name || "Processo sem nome"; color: theme.text; font.pixelSize: 13; Layout.fillWidth: true; elide: Text.ElideRight; wrapMode: Text.NoWrap }
                                        Text { visible: modelData.cmd && modelData.cmd.length > 0; text: modelData.cmd || ""; color: theme.textSoft; font.pixelSize: 11; Layout.fillWidth: true; elide: Text.ElideMiddle; wrapMode: Text.NoWrap }
                                    }
                                    Text { text: modelData.gpu_memory_mb !== null && modelData.gpu_memory_mb !== undefined ? (Number(modelData.gpu_memory_mb).toFixed(0) + " MB") : "—"; color: theme.text2; font.pixelSize: 11; Layout.preferredWidth: 84; horizontalAlignment: Text.AlignRight }
                                    Text { text: mb(modelData.rss_mb); color: theme.text; font.pixelSize: 12; Layout.preferredWidth: 80; horizontalAlignment: Text.AlignRight }
                                }
                                MouseArea {
                                    id: gpuMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: nb.toggleSel("gpu", modelData.pid)
                                    C.ToolTip.delay: 500
                                    C.ToolTip.visible: containsMouse
                                    C.ToolTip.text: (modelData.name || "Processo sem nome") +
                                        (modelData.cmd && modelData.cmd.length > 0 ? "\n" + modelData.cmd : "") +
                                        "\nPID " + modelData.pid
                                }
                            }
                        }
                    }
                }
            }

            // ================= ABA 3: ILUMINAÇÃO =================
            C.ScrollView {
                id: tab3; clip: true; contentWidth: availableWidth
                C.ScrollBar.vertical.policy: C.ScrollBar.AsNeeded
                ColumnLayout {
                    width: tab3.availableWidth - 56; x: 28; y: 20; spacing: 14

                    Card {
                        Layout.fillWidth: true
                        title: "Iluminação do teclado"
                        subtitle: "Escolha o efeito, a cor, o tempo e o brilho do RGB do teclado. Este brilho é do teclado, não da tela."
                        RowLayout {
                            Layout.fillWidth: true; spacing: 8
                            Pill { label: nb.kbdCfg.ok === true ? "RGB DISPONÍVEL" : "RGB INDISPONÍVEL"; tone: nb.kbdCfg.ok === true ? theme.accent : theme.red }
                            Text { Layout.fillWidth: true; text: nb.kbdCfg.ok === true ? ("Brilho atual: " + nb.brightnessLabel(Number(nb.kbdCfg.brightness || 0))) : "Não foi possível acessar o controle de RGB do teclado."; color: theme.textSoft; font.pixelSize: 11; wrapMode: Text.Wrap }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true; spacing: 14
                        ColumnLayout {
                            Layout.fillWidth: true; Layout.alignment: Qt.AlignTop; Layout.preferredWidth: 55
                            SectionTitle { title: "Efeitos básicos" }
                            GridLayout {
                                Layout.fillWidth: true; columns: 2; columnSpacing: 10; rowSpacing: 10
                                Repeater {
                                    model: [
                                        { id: "static", title: "Estático", icon: "light_static", on: "light_static_on", fallback: "media-record" },
                                        { id: "breathe", title: "Intermitente", icon: "light_breathe", on: "light_breathe_on", fallback: "media-playback-start" },
                                        { id: "strobe", title: "Estroboscópio", icon: "", on: "", fallback: "flash" },
                                        { id: "cycle", title: "Ciclo de cor", icon: "light_cycle", on: "light_cycle_on", fallback: "view-refresh" }
                                    ]
                                    delegate: Rectangle {
                                        Layout.fillWidth: true; implicitHeight: 108; radius: 2
                                        color: nb.lightMode === modelData.id ? theme.accentSelected : (lmMouse.containsMouse ? theme.surfaceHover2 : theme.surfaceLow)
                                        border.color: nb.lightMode === modelData.id ? theme.accentBorder : theme.lineStrong; border.width: 1
                                        Rectangle { visible: nb.lightMode === modelData.id; anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 2; color: theme.accent }
                                        ColumnLayout { anchors.centerIn: parent; spacing: 6
                                            AppIcon { Layout.alignment: Qt.AlignHCenter; implicitWidth: 34; implicitHeight: 34; name: modelData.icon; activeName: ""; active: nb.lightMode === modelData.id; fallback: modelData.fallback; color: nb.lightMode === modelData.id ? theme.accent : theme.textNear }
                                            Text { Layout.alignment: Qt.AlignHCenter; text: modelData.title; color: nb.lightMode === modelData.id ? theme.text : theme.text2; font.pixelSize: 12; font.weight: nb.lightMode === modelData.id ? Font.DemiBold : Font.Normal }
                                        }
                                        MouseArea { id: lmMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; enabled: nb.kbdCfg.ok === true && !app.busy; onClicked: { nb.lightMode = modelData.id; } }
                                    }
                                }
                            }
                            Text { text: "Escolha um efeito e ajuste ao lado. As alterações são aplicadas ao clicar em Aplicar iluminação; o brilho da tela continua separado em Exibição → Tela e brilho."; color: theme.muted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true }
                        }

                        Card {
                            Layout.fillWidth: true; Layout.alignment: Qt.AlignTop; Layout.preferredWidth: 45
                            title: nb.modeLabel(nb.lightMode)
                            subtitle: "Ajustes do efeito selecionado"
                            ColorWheelPicker {
                                Layout.fillWidth: true
                                visible: nb.lightMode !== "cycle"
                                colorValue: nb.lightColor
                                swatches: ["#FFB000", "#FF3B30", "#34C759", "#00C7FF", "#5E5CE6", "#FF2D95", "#FFFFFF"]
                                brightnessLabel: "Brilho da cor"
                                hintText: "Escolha o tom e o brilho da cor. O brilho geral do teclado fica na barra abaixo."
                                wheelSize: 176
                                onEdited: function(hex) { nb.lightColor = hex; }
                                onCommitted: function(hex) { nb.lightColor = hex; }
                            }
                            Text { text: "Tempo"; color: theme.text2; font.pixelSize: 12; visible: nb.lightMode !== "static" }
                            StepSlider {
                                Layout.fillWidth: true
                                visible: nb.lightMode !== "static"
                                labels: ["Lento", "Médio", "Rápido"]
                                currentIndex: nb.lightSpeed === "slow" ? 0 : (nb.lightSpeed === "fast" ? 2 : 1)
                                onSelected: function(index) {
                                    nb.lightSpeed = index === 0 ? "slow" : (index === 2 ? "fast" : "normal");
                                }
                            }
                            Text {
                                text: "Brilho do teclado: " + nb.brightnessLabel(nb.lightBrightness)
                                color: theme.text2; font.pixelSize: 12
                            }
                            StepSlider {
                                Layout.fillWidth: true
                                labels: ["Off", "Baixo", "Médio", "Alto"]
                                currentIndex: Math.max(0, Math.min(3, Number(nb.lightBrightness || 0)))
                                onSelected: function(index) { nb.lightBrightness = index; }
                            }
                            RowLayout {
                                Layout.fillWidth: true; spacing: 8; Layout.topMargin: 4
                                AppButton {
                                    text: "Aplicar iluminação"
                                    variant: "primary"
                                    enabled: !app.busy && nb.kbdCfg.ok === true
                                    onClicked: nb.applyLighting(false)
                                }
                                AppButton { text: "Repor padrão"; variant: "ghost"; enabled: !app.busy && nb.kbdCfg.ok === true; onClicked: nb.applyLighting(true) }
                            }
                        }
                    }
                }
            }

            // ================= ABA 4: ÁUDIO =================
            C.ScrollView {
                id: tab4; clip: true; contentWidth: availableWidth
                C.ScrollBar.vertical.policy: C.ScrollBar.AsNeeded
                ColumnLayout {
                    width: tab4.availableWidth - 56; x: 28; y: 20; spacing: 14

                    Card {
                        Layout.fillWidth: true
                        title: "Efeitos de áudio (Easy Effects)"
                        subtitle: "Som dos alto-falantes e do microfone"
                        icon: "speaker"; iconFallback: "audio-volume-high"
                        RowLayout {
                            Layout.fillWidth: true; spacing: 12
                            Text {
                                text: !app.audioRunning ? "O serviço de efeitos de áudio não está disponível" :
                                      (app.effectsEnabled ? "Efeitos ativos" : "Efeitos desativados temporariamente")
                                color: (!app.audioRunning || !app.effectsEnabled) ? theme.accent : theme.text
                                font.pixelSize: 19; font.weight: Font.DemiBold; Layout.fillWidth: true; wrapMode: Text.Wrap
                            }
                            AppButton {
                                text: app.effectsEnabled ? "Desativar efeitos temporariamente" : "Reativar efeitos"
                                variant: app.effectsEnabled ? "ghost" : "primary"
                                enabled: !app.busy && app.audioRunning
                                onClicked: app.toggleBypass()
                            }
                            AppButton { text: "Atualizar"; iconName: "refresh"; iconFallback: "view-refresh"; variant: "ghost"; enabled: !app.busy; onClicked: app.refreshAudio() }
                            AppButton {
                                visible: backend.isFlatpak === true && !app.audioRunning
                                text: "Instalar Easy Effects e efeitos"
                                iconName: "settings"; iconFallback: "preferences-system"
                                variant: "primary"
                                enabled: !app.busy
                                onClicked: app.installAudioEffects()
                            }
                        }
                        Text {
                            visible: app.audioRunning
                            text: "Saída: " + (app.activeOut() ? app.friendlyPreset(app.activeOut()) : "sem preset selecionado") +
                                  "  •  Microfone: " + (app.activeIn() ? app.friendlyPreset(app.activeIn()) : "sem preset selecionado")
                            color: theme.text2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                        }
                        Text {
                            visible: !app.audioRunning
                            text: (backend.isFlatpak === true
                                   ? "Use “Instalar Easy Effects e efeitos” para instalar o aplicativo e os presets do TUF Control, ou abra o Easy Effects manualmente."
                                   : "Abra o Easy Effects ou instale-o para usar os efeitos de áudio.") +
                                  " Os controles ficam indisponíveis enquanto o serviço está parado."
                            color: theme.text2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                        }
                        Text {
                            visible: app.audioRunning && !app.effectsEnabled
                            text: "Os efeitos estão desativados temporariamente. Reative-os para escolher um preset de som."
                            color: theme.accent; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true; spacing: 14
                        Card {
                            Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                            title: "Alto-falantes"; subtitle: "Escolha o som para músicas, filmes e jogos"
                            icon: "speaker"; iconFallback: "audio-volume-high"
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 6
                                Repeater {
                                    model: app.activeAudio() && app.activeAudio().output_presets ? app.activeAudio().output_presets : []
                                    delegate: PresetRow {
                                        Layout.fillWidth: true
                                        title: app.friendlyPreset(modelData)
                                        blurb: app.presetBlurb(modelData)
                                        selected: app.activeOut() === modelData
                                        available: !app.busy && app.audioRunning && app.effectsEnabled
                                        onActivated: app.loadAudioPreset(modelData)
                                    }
                                }
                            }
                            Text { visible: app.activeOut() === ""; text: "Nenhum preset de saída selecionado."; color: theme.muted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true }
                        }
                        Card {
                            Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                            title: "Microfone"; subtitle: "Redução de ruído para chamadas e gravações"
                            icon: "mic"; iconFallback: "audio-input-microphone"
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 6
                                Repeater {
                                    model: app.activeAudio() && app.activeAudio().input_presets ? app.activeAudio().input_presets : []
                                    delegate: PresetRow {
                                        Layout.fillWidth: true
                                        title: app.friendlyPreset(modelData)
                                        blurb: app.presetBlurb(modelData)
                                        selected: app.activeIn() === modelData
                                        available: !app.busy && app.audioRunning && app.effectsEnabled
                                        onActivated: app.loadAudioPreset(modelData)
                                    }
                                }
                            }
                            Text { visible: app.activeIn() === ""; text: "Nenhum preset de microfone selecionado."; color: theme.muted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true }
                        }
                    }
                }
            }

            // ================= ABA 5: MONITOR DE RECURSOS =================
            C.ScrollView {
                id: tab5; clip: true; contentWidth: availableWidth
                C.ScrollBar.vertical.policy: C.ScrollBar.AsNeeded
                ColumnLayout {
                    width: tab5.availableWidth - 56; x: 28; y: 20; spacing: 14

                    RowLayout {
                        Layout.fillWidth: true
                        ColumnLayout { Layout.fillWidth: true; spacing: 2
                            Text { text: "Atividade do sistema"; color: theme.text; font.pixelSize: 19; font.weight: Font.DemiBold }
                            Text { text: "Uso recente do notebook enquanto o TUF Control está aberto."; color: theme.textSoft; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true }
                        }
                        AppButton { text: "Atualizar"; iconName: "refresh"; iconFallback: "view-refresh"; variant: "ghost"; enabled: !app.busy; onClicked: app.refresh() }
                    }

                    RowLayout {
                        Layout.fillWidth: true; spacing: 14
                        Card {
                            Layout.fillWidth: true; Layout.fillHeight: true
                            title: "CPU"; subtitle: "Carga e temperatura"
                            Sparkline { Layout.fillWidth: true; Layout.preferredHeight: 100; values: app.histCpuLoad || []; maxValue: 100; lineColor: theme.accent }
                            MetricRow { Layout.fillWidth: true; label: "Carga"; value: app.cpuLoadText(); fraction: app.cpuLoadFraction() }
                            MetricRow { Layout.fillWidth: true; label: "Temperatura"; value: app.tempValue("cpu"); fraction: app.tempFractionValue("cpu") }
                            MetricRow { Layout.fillWidth: true; label: "Frequência"; value: app.cpuFreqText() }
                            MetricRow { Layout.fillWidth: true; visible: nb.caps.cpu_p_e_cores === true; label: "Núcleos ativos (P/E)"; value: (nb.cpuCfg.ok === true ? (nb.cpuCfg.p_online + " / " + nb.cpuCfg.e_online) : "Indisponível") }
                        }
                        Card {
                            Layout.fillWidth: true; Layout.fillHeight: true
                            title: "GPU"; subtitle: "Estado da GPU dedicada"
                            MetricRow { Layout.fillWidth: true; label: "Estado"; value: app.gpuStateText() }
                            MetricRow { Layout.fillWidth: true; label: "Temperatura"; value: app.tempValue("gpu") }
                            MetricRow { Layout.fillWidth: true; label: "Frequência"; value: app.gpuClockText() }
                            MetricRow { Layout.fillWidth: true; visible: app.gpuMemClockAvailable(); label: "Clock da memória"; value: app.gpuMemClockText() }
                            MetricRow { Layout.fillWidth: true; label: "VRAM"; value: app.gpuVramText() }
                            MetricRow { Layout.fillWidth: true; visible: app.capLiveMux === true; label: "Painel"; value: app.muxState === "dgpu" ? "GPU dedicada" : "GPU integrada" }
                            MetricRow { Layout.fillWidth: true; label: "Processos na GPU"; value: nb.gpuLoading ? "Consultando…" : (nb.visibleGpu.length + " agora") }
                            AppButton { text: "Atualizar processos"; variant: "ghost"; enabled: !nb.gpuLoading; onClicked: nb.refreshGpu() }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true; spacing: 14
                        Card {
                            Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                            title: "Memória e armazenamento"; subtitle: "Uso atual"
                            Sparkline { Layout.fillWidth: true; Layout.preferredHeight: 90; values: app.histMem || []; maxValue: 100; lineColor: theme.accent }
                            MetricRow { Layout.fillWidth: true; label: "RAM"; value: app.memUsedText(); fraction: app.memFraction() }
                            MetricRow { Layout.fillWidth: true; label: "Armazenamento"; value: app.storageText(); fraction: app.storageFraction() }
                        }
                        Card {
                            Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                            title: "Ventoinhas e sistema"; subtitle: "Leituras atuais"
                            MetricRow { Layout.fillWidth: true; label: "Ventoinha CPU"; value: app.fanText("cpu") }
                            MetricRow { Layout.fillWidth: true; label: "Ventoinha GPU"; value: app.fanText("gpu") }
                            MetricRow { Layout.fillWidth: true; label: "Perfil ativo"; value: app.profileLabel(app.profileNow) }
                            RowLayout { Layout.fillWidth: true; spacing: 8; Layout.topMargin: 4
                                AppButton { text: "Abrir logs"; variant: "ghost"; enabled: !app.busy; onClicked: app.openLogs() }
                                AppButton { text: "Verificação completa"; variant: "ghost"; enabled: !app.busy; onClicked: app.runSelftest() }
                            }
                        }
                    }
                }
            }
        }
    }

    HelpDialog {
        id: helpSystem
        title: "Ajuda — Configuração do sistema"
        subtitle: "Opções do notebook e como cada uma se comporta."
        sections: [
            { title: "Núcleos de CPU", text: "Quando o modelo expõe controle de núcleos P-Core e E-Core, reduzir núcleos economiza energia e pode reduzir o desempenho máximo. A alteração não é salva para o próximo boot." },
            { title: "Atalho (Tecla AC)", text: "Ativar o atalho faz o helper identificar o usuário gráfico real, guardar um backup completo do kglobalshortcutsrc em /var/lib/asustuf/backups/shortcut-<timestamp>/ e criar um comando local para abrir o TUF Control. A tecla Launch (3) deixa de abrir o ROG Control Center (o grupo original é preservado) e apenas o serviço plasma-kglobalaccel do usuário é reiniciado. Desativar restaura o atalho anterior do ROG e remove apenas o comando criado pelo helper." },
            { title: "Suspensão assistida", text: "Equivalente ao Assistente de Suspensão Moderno do Windows usando o systemd. No Linux, o TUF Control usa a suspensão seguida de hibernação (systemd) após 60 minutos e ajusta a tampa/tecla de suspensão. Requer swap em disco, retomada configurada no kernel e hibernação suportada. Ao desligar, tudo é revertido." },
            { title: "Sincronização do modo de energia", text: "Quando disponível, ativa o modo Otimizado: na tomada a RTX assume a tela nos jogos adicionados; na bateria aplica Silencioso e bloqueia a RTX." },
            { title: "60 Hz no modo Eco", text: "Quando disponível, usa 60 Hz no painel interno enquanto o modo Eco estiver ativo e restaura a maior taxa fora dele." }
        ]
        safetyText: "A suspensão assistida requer swap em disco, retomada configurada no kernel e hibernação suportada. Evite usá-la com o painel na RTX no modo Ultimate. A troca do atalho restaura o ROG Control Center ao ser desativada e preserva as demais customizações do arquivo."
    }

    // Diálogo de confirmação para liberar memória / parar processos da GPU
    C.Dialog {
        id: confirmRelease
        modal: true
        anchors.centerIn: parent
        width: 540
        title: nb.pendingKind === "mem" ? "Liberar memória?" : "Parar processos da GPU?"
        contentItem: Text {
            text: nb.pendingKind === "mem"
                  ? ("Os " + nb.pendingPids.length + " processo(s) selecionado(s) serão encerrados para liberar aproximadamente " + nb.mb(nb.pendingMb) + " de RAM. Dados não salvos nesses aplicativos podem ser perdidos. Continuar?")
                  : ("Os " + nb.pendingPids.length + " processo(s) selecionado(s) usando a GPU serão encerrados. Dados não salvos podem ser perdidos. Continuar?")
            color: theme.textStrong; font.pixelSize: 13; wrapMode: Text.Wrap; lineHeight: 1.35
        }
        footer: RowLayout {
            spacing: 8
            Item { Layout.fillWidth: true }
            AppButton { text: "Cancelar"; variant: "ghost"; onClicked: confirmRelease.reject() }
            AppButton { text: nb.pendingKind === "mem" ? "Liberar memória" : "Parar processos"; variant: "primary"; onClicked: nb.doRelease() }
        }
        background: Rectangle { color: theme.panel; radius: 2; border.color: theme.accentBorder; border.width: 1 }
    }
}
