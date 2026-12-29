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
    readonly property var syscfg: status.system_config || ({})
    readonly property var tpCfg: syscfg.touchpad || ({})
    readonly property var shortcutCfg: syscfg.shortcut || ({})
    readonly property var modernCfg: syscfg.modern_standby || ({})
    readonly property var kbdCfg: app ? app.keyboardRgb : ({})
    readonly property var cpuCfg: app ? app.cpuCores : ({})
    readonly property var displayCfg: app ? app.display : ({})
    readonly property var ecoRefreshCfg: app ? app.ecoRefresh : ({})

    readonly property var tabs: [
        "Configuração do sistema", "Memória", "Desempenho da GPU",
        "Iluminação", "Áudio", "Monitor de recursos"
    ]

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
            app.showToast("Iluminação do teclado", false, "Cor inválida: use o formato #RRGGBB.");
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

    Component.onCompleted: { resetCpuDraft(); syncLighting(true); }
    onCurrentTabChanged: {
        if (currentTab === 0 && !nb.cpuDirty) resetCpuDraft();
        if (currentTab === 1) refreshMemory();
        if (currentTab === 2) refreshGpu();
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

        // Abas internas do notebook
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 52
            color: theme.bg
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: theme.lineSoft }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 28; anchors.rightMargin: 28
                spacing: 4
                Repeater {
                    model: nb.tabs
                    delegate: Rectangle {
                        Layout.fillHeight: true
                        implicitWidth: tabText.implicitWidth + 34
                        color: nb.currentTab === index ? theme.accentSelected : (tabMouse.containsMouse ? theme.surfaceHover : "transparent")
                        Rectangle {
                            visible: nb.currentTab === index
                            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                            height: 2; color: theme.accent
                        }
                        Text {
                            id: tabText
                            anchors.centerIn: parent
                            text: modelData
                            color: nb.currentTab === index ? theme.text : theme.text2
                            font.pixelSize: 13
                            font.weight: nb.currentTab === index ? Font.DemiBold : Font.Normal
                        }
                        MouseArea {
                            id: tabMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: nb.tabRequested(index)
                        }
                    }
                }
                Item { Layout.fillWidth: true }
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
                    width: tab0.availableWidth - 56; x: 28; y: 20; spacing: 14

                    Card {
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

                    GridLayout {
                        Layout.fillWidth: true
                        columns: 3
                        columnSpacing: 14
                        rowSpacing: 14

                        ToggleCard {
                            Layout.fillWidth: true
                            title: "Touchpad"
                            description: "Liga ou desliga o touchpad integrado nesta sessão."
                            iconName: "touchpad"; iconFallback: "input-touchpad"
                            checked: nb.tpCfg.enabled === true
                            available: nb.tpCfg.available === true
                            busy: nb.tpBusy || app.busy
                            onToggled: function(want) { nb.setTouchpad(want); }
                        }
                        ToggleCard {
                            Layout.fillWidth: true
                            title: "Atalho (Tecla AC)"
                            description: nb.shortcutCfg.owner === "rog-control-center"
                                ? "Tecla AC (Launch 3) está com o ROG Control Center. Troca exige recarregar o KWin."
                                : "Usa a Tecla AC (Launch 3) para abrir o TUF Control."
                            iconName: "ac_key"; iconFallback: "input-keyboard"
                            checked: nb.shortcutCfg.owner === "tuf-control"
                            available: true
                            busy: app.busy
                            onToggled: function(want) { app.runHelper("Atalho do TUF Control", ["shortcut", want ? "enable" : "disable"]); }
                        }
                        ToggleCard {
                            Layout.fillWidth: true
                            title: "Suspensão assistida"
                            description: "Equivalente Linux ao Assistente de Suspensão Moderno: após 60 min em suspensão, hiberna para economizar bateria."
                            iconName: "modern_standby"; iconFallback: "system-suspend"
                            checked: nb.modernCfg.enabled === true
                            available: nb.modernCfg.available !== false || nb.modernCfg.enabled === true
                            busy: app.busy
                            onToggled: function(want) {
                                app.runHelper(want ? "Ativar suspensão assistida" : "Desativar suspensão assistida",
                                              ["modern-standby", want ? "enable" : "disable", "--delay-min", "60"]);
                            }
                        }
                        ToggleCard {
                            Layout.fillWidth: true
                            title: "Sincronização do modo de energia"
                            description: "Na tomada: Desempenho e RTX liberada. Na bateria: Silencioso e RTX bloqueada (política automática)."
                            iconName: "power_sync"; iconFallback: "system-run"
                            checked: app.policyAutoEnabled === true
                            busy: app.busy
                            onToggled: function(want) { app.setPowerSync(want); }
                        }
                        ToggleCard {
                            Layout.fillWidth: true
                            title: "60 Hz no modo Eco"
                            description: "Usa 60 Hz no painel interno enquanto o modo Eco estiver ativo e restaura a maior taxa (165 Hz) fora dele."
                            iconName: "refresh_rate"; iconFallback: "video-display"
                            checked: nb.ecoRefreshCfg.enabled === true
                            busy: app.busy
                            onToggled: function(want) { app.setEcoRefresh(want); }
                        }
                    }

                    Card {
                        Layout.fillWidth: true
                        title: "Sobre a suspensão assistida"
                        subtitle: "O recurso original da ASUS não existe no Linux; este é o equivalente com systemd"
                        Text {
                            Layout.fillWidth: true
                            text: "No Windows, o Assistente de Suspensão Moderno coloca o notebook em hibernação quando ele passa tempo demais em espera moderna na bateria, evitando descarga excessiva. No Linux, ativamos o suspend-then-hibernate do systemd com atraso de 60 minutos e o ajuste correspondente na tampa/tecla de suspensão.\n\nPré-requisitos: swap em disco suficiente, parâmetros resume no kernel e hibernação suportada. Não é recomendado com o painel conectado à RTX no modo Ultimate. Ao desligar, os arquivos criados são removidos."
                            color: theme.textSoft
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                            lineHeight: 1.25
                        }
                        RowLayout {
                            Layout.fillWidth: true; spacing: 8
                            Pill { label: nb.modernCfg.preflight && nb.modernCfg.preflight.ok === true ? "PRÉ-REQUISITOS OK" : "PRÉ-REQUISITOS PENDENTES"; tone: nb.modernCfg.preflight && nb.modernCfg.preflight.ok === true ? theme.accent : theme.red }
                            Text {
                                visible: nb.modernCfg.enabled === true
                                text: "Ativo • hiberna após " + (nb.modernCfg.delay_min || 60) + " min"
                                color: theme.accent; font.pixelSize: 11
                            }
                        }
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
                            Text { text: "Processo"; color: theme.text2; font.pixelSize: 11; Layout.fillWidth: true }
                            Text { text: "PID"; color: theme.text2; font.pixelSize: 11; Layout.preferredWidth: 60; horizontalAlignment: Text.AlignRight }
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
                                Layout.preferredHeight: 34
                                color: nb.memSelected[modelData.pid] ? theme.accentWash : (rowMouse.containsMouse ? theme.surfaceHover2 : "transparent")
                                radius: 2
                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 2; anchors.rightMargin: 6; spacing: 10
                                    Rectangle {
                                        width: 16; height: 16; radius: 1
                                        color: nb.memSelected[modelData.pid] ? theme.accent : "transparent"
                                        border.color: nb.memSelected[modelData.pid] ? theme.accent : theme.textDisabled; border.width: 1
                                        Text { anchors.centerIn: parent; visible: nb.memSelected[modelData.pid] === true; text: "✓"; color: theme.onAccent; font.pixelSize: 11; font.weight: Font.Bold }
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 0
                                        Text { text: modelData.name || ("PID " + modelData.pid); color: theme.text; font.pixelSize: 12; elide: Text.ElideRight; Layout.fillWidth: true }
                                        Text { visible: modelData.cmd && modelData.cmd.length > 0; text: modelData.cmd || ""; color: theme.textFaint; font.pixelSize: 9; elide: Text.ElideRight; Layout.fillWidth: true }
                                    }
                                    Text { text: String(modelData.pid); color: theme.textSoft; font.pixelSize: 11; Layout.preferredWidth: 60; horizontalAlignment: Text.AlignRight }
                                    Text { text: mb(modelData.rss_mb); color: theme.text; font.pixelSize: 12; font.weight: Font.DemiBold; Layout.preferredWidth: 90; horizontalAlignment: Text.AlignRight }
                                }
                                MouseArea {
                                    id: rowMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: nb.toggleSel("mem", modelData.pid)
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

                    RowLayout {
                        Layout.fillWidth: true
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 2
                            Text { text: "Modo atual: " + app.modeDisplay(); color: theme.text; font.pixelSize: 19; font.weight: Font.DemiBold }
                            Text { text: app.modeSummary(); color: theme.text2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true }
                        }
                        Pill { label: "PAINEL: " + (app.muxState === "dgpu" ? "RTX 4060" : "INTEL"); tone: theme.accent }
                    }

                    RowLayout {
                        Layout.fillWidth: true; spacing: 10
                        ModeTile {
                            Layout.fillWidth: true
                            title: "Ultimate"
                            subtitle: "Tela ligada direto na RTX 4060"
                            icon: "gpu_ultimate"; iconOn: "gpu_ultimate_on"; iconFallback: "video-display"
                            diagramMode: "ultimate"
                            active: app.muxState === "dgpu"
                            bullets: ["Maior desempenho em jogos e criação", "Mais consumo de energia — ideal na tomada"]
                            buttonText: app.muxState === "dgpu" ? "Em uso" : "Ativar Ultimate"
                            buttonVariant: "danger"
                            buttonEnabled: !app.busy && app.muxState !== "dgpu" && !app.cwIntegrated
                            disabledReason: app.cwIntegrated ? "Volte ao Standard e libere a RTX 4060 antes de ativar o Ultimate." : ""
                            onClicked: app.activateUltimate()
                        }
                        ModeTile {
                            Layout.fillWidth: true
                            title: "Standard"
                            subtitle: "Tela na Intel; RTX 4060 sob demanda"
                            icon: "gpu_standard"; iconOn: "gpu_standard_on"; iconFallback: "computer"
                            diagramMode: "standard"
                            active: app.muxState !== "dgpu" && !app.cwIntegrated && !app.dgpuEco
                            bullets: ["Equilíbrio para o uso diário", "A RTX pode ser usada por jogos e aplicativos"]
                            buttonText: app.muxState === "dgpu" ? "Voltar ao Standard" : (app.cwIntegrated ? "Liberar RTX 4060" : "Em uso")
                            buttonEnabled: !app.busy && (app.muxState === "dgpu" || app.cwIntegrated || app.dgpuEco)
                            onClicked: app.activateStandard()
                        }
                        ModeTile {
                            Layout.fillWidth: true
                            title: "Eco"
                            subtitle: "RTX 4060 bloqueada para economizar"
                            icon: "gpu_eco"; iconOn: "gpu_eco_on"; iconFallback: "battery-good"
                            diagramMode: "eco"
                            active: app.muxState !== "dgpu" && app.cwIntegrated
                            bullets: ["Menor consumo, temperatura e ruído", "Desempenho gráfico reduzido"]
                            buttonText: app.muxState === "dgpu" ? "Indisponível no Ultimate" : (app.cwIntegrated ? "Em uso" : "Ativar Eco")
                            buttonEnabled: !app.busy && app.muxState !== "dgpu" && !app.cwIntegrated
                            disabledReason: app.muxState === "dgpu" ? "Volte ao Standard para escolher Eco." : ""
                            onClicked: app.activateEco()
                        }
                        ModeTile {
                            Layout.fillWidth: true
                            title: "Otimizado"
                            subtitle: "Muda conforme a fonte e o uso"
                            icon: "gpu_auto"; iconOn: "gpu_auto_on"; iconFallback: "emblem-system"
                            diagramMode: "eco"
                            active: app.policyAutoEnabled === true
                            bullets: ["Tomada: desempenho liberado", "Bateria: Silencioso e RTX bloqueada"]
                            buttonText: app.policyAutoEnabled ? "Em uso" : "Ativar Otimizado"
                            buttonEnabled: !app.busy && app.policyAutoEnabled !== true
                            onClicked: app.activateOptimized()
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true; spacing: 14
                        Card {
                            Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                            title: "Troca ao vivo do painel"
                            subtitle: "Troca entre Intel e RTX 4060 com a sessão aberta"
                            RowLayout {
                                Layout.fillWidth: true; spacing: 10
                                Rectangle {
                                    Layout.fillWidth: true; Layout.preferredHeight: 68; radius: 2
                                    color: app.muxState === "igpu" ? theme.accentSelected : theme.input
                                    border.color: app.muxState === "igpu" ? theme.accentBorder : theme.border; border.width: 1
                                    RowLayout { anchors.centerIn: parent; spacing: 8
                                        AppIcon { name: "laptop"; fallback: "computer"; active: app.muxState === "igpu"; implicitWidth: 20; implicitHeight: 20; color: theme.textIcon }
                                        ColumnLayout { spacing: 1
                                            Text { text: "Intel UHD"; color: theme.text; font.pixelSize: 13; font.weight: Font.DemiBold }
                                            Text { text: app.muxState === "igpu" ? "Conectada" : "Em espera"; color: theme.textSoft; font.pixelSize: 10 }
                                        }
                                    }
                                }
                                Text { text: "⇄"; color: theme.accent; font.pixelSize: 20 }
                                Rectangle {
                                    Layout.fillWidth: true; Layout.preferredHeight: 68; radius: 2
                                    color: app.muxState === "dgpu" ? theme.accentSelected : theme.input
                                    border.color: app.muxState === "dgpu" ? theme.accentBorder : theme.border; border.width: 1
                                    RowLayout { anchors.centerIn: parent; spacing: 8
                                        AppIcon { name: "gpu"; fallback: "video-display"; active: app.muxState === "dgpu"; implicitWidth: 20; implicitHeight: 20; color: theme.textIcon }
                                        ColumnLayout { spacing: 1
                                            Text { text: "RTX 4060"; color: theme.text; font.pixelSize: 13; font.weight: Font.DemiBold }
                                            Text { text: app.muxState === "dgpu" ? "Conectada" : "Em espera"; color: theme.textSoft; font.pixelSize: 10 }
                                        }
                                    }
                                }
                            }
                            Text {
                                text: "A tela pode piscar por alguns segundos. Salve seu trabalho. Não suspenda o notebook enquanto o painel estiver na RTX 4060; volte ao Standard ou reinicie antes de fechar a tampa."
                                color: theme.textSoft; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true; lineHeight: 1.25
                            }
                            RowLayout { Layout.fillWidth: true; spacing: 8
                                AppButton { text: "Ativar Ultimate ao vivo"; variant: "danger"; enabled: !app.busy && app.muxState !== "dgpu" && !app.cwIntegrated; onClicked: app.activateUltimate() }
                                AppButton { text: "Voltar painel para Intel"; variant: "ghost"; enabled: !app.busy && app.muxState === "dgpu"; onClicked: app.activateStandard() }
                            }
                        }
                        Card {
                            Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                            title: "Economia da RTX 4060"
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
                        Layout.fillWidth: true
                        title: "Processos usando a GPU"
                        subtitle: "Aplicativos usando a RTX 4060 neste momento. Feche-os para economizar energia."
                        RowLayout {
                            Layout.fillWidth: true; spacing: 8
                            Text {
                                Layout.fillWidth: true
                                text: nb.gpuError.length > 0 ? nb.gpuError :
                                      (nb.gpuLoading ? "Consultando processos da GPU…" :
                                      (!nb.gpuAvailable ? "A RTX 4060 está desligada ou em economia no momento." :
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
                        Text { visible: nb.visibleGpu.length === 0; Layout.fillWidth: true; text: "Nenhum processo para mostrar."; color: theme.muted; font.pixelSize: 11 }
                        Repeater {
                            model: nb.visibleGpu
                            delegate: Rectangle {
                                Layout.fillWidth: true; Layout.preferredHeight: 34; radius: 2
                                color: nb.gpuSelected[modelData.pid] ? theme.accentWash : (gpuMouse.containsMouse ? theme.surfaceHover2 : "transparent")
                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 2; anchors.rightMargin: 6; spacing: 10
                                    Rectangle {
                                        width: 16; height: 16; radius: 1
                                        color: nb.gpuSelected[modelData.pid] ? theme.accent : "transparent"
                                        border.color: nb.gpuSelected[modelData.pid] ? theme.accent : theme.textDisabled; border.width: 1
                                        Text { anchors.centerIn: parent; visible: nb.gpuSelected[modelData.pid] === true; text: "✓"; color: theme.onAccent; font.pixelSize: 11; font.weight: Font.Bold }
                                    }
                                    Text { text: modelData.name || ("PID " + modelData.pid); color: theme.text; font.pixelSize: 12; Layout.fillWidth: true; elide: Text.ElideRight }
                                    Text { text: String(modelData.pid); color: theme.textSoft; font.pixelSize: 11; Layout.preferredWidth: 60; horizontalAlignment: Text.AlignRight }
                                    Text { text: modelData.gpu_memory_mb !== null && modelData.gpu_memory_mb !== undefined ? (Number(modelData.gpu_memory_mb).toFixed(0) + " MB GPU") : "—"; color: theme.text2; font.pixelSize: 11; Layout.preferredWidth: 84; horizontalAlignment: Text.AlignRight }
                                    Text { text: mb(modelData.rss_mb); color: theme.text; font.pixelSize: 12; Layout.preferredWidth: 80; horizontalAlignment: Text.AlignRight }
                                }
                                MouseArea { id: gpuMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: nb.toggleSel("gpu", modelData.pid) }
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
                            Text { text: "Cor"; color: theme.text2; font.pixelSize: 12; visible: nb.lightMode !== "cycle" }
                            Flow {
                                Layout.fillWidth: true; spacing: 6; visible: nb.lightMode !== "cycle"
                                Repeater {
                                    model: ["#FFB000", "#FF3B30", "#34C759", "#00C7FF", "#5E5CE6", "#FF2D95", "#FFFFFF"]
                                    delegate: Rectangle {
                                        width: 28; height: 28; radius: 2
                                        color: modelData
                                        border.color: String(nb.lightColor).toUpperCase() === String(modelData).toUpperCase() ? "#FFFFFF" : theme.borderStrong
                                        border.width: String(nb.lightColor).toUpperCase() === String(modelData).toUpperCase() ? 2 : 1
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: nb.lightColor = modelData }
                                    }
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true; spacing: 8; visible: nb.lightMode !== "cycle"
                                Text { text: "Hex"; color: theme.text2; font.pixelSize: 12 }
                                Rectangle {
                                    Layout.preferredWidth: 110; Layout.preferredHeight: 32; color: theme.well; border.color: theme.borderHover; border.width: 1; radius: 2
                                    TextInput {
                                        id: hexInput
                                        anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                                        verticalAlignment: TextInput.AlignVCenter
                                        color: theme.text; font.pixelSize: 12
                                        text: String(nb.lightColor || "#FFB000").toUpperCase()
                                        maximumLength: 7
                                        onEditingFinished: {
                                            var t = text.trim();
                                            if (t.length > 0 && t.charAt(0) !== "#") t = "#" + t;
                                            nb.lightColor = t.toUpperCase();
                                        }
                                    }
                                }
                                Item { Layout.fillWidth: true }
                            }
                            Text { text: "Tempo"; color: theme.text2; font.pixelSize: 12; visible: nb.lightMode !== "static" }
                            RowLayout {
                                Layout.fillWidth: true; spacing: 8; visible: nb.lightMode !== "static"
                                AppButton { text: "Lento"; variant: nb.lightSpeed === "slow" ? "primary" : "ghost"; implicitHeight: 34; onClicked: nb.lightSpeed = "slow" }
                                AppButton { text: "Normal"; variant: nb.lightSpeed === "normal" ? "primary" : "ghost"; implicitHeight: 34; onClicked: nb.lightSpeed = "normal" }
                                AppButton { text: "Rápido"; variant: nb.lightSpeed === "fast" ? "primary" : "ghost"; implicitHeight: 34; onClicked: nb.lightSpeed = "fast" }
                            }
                            Text { text: "Brilho do teclado: " + nb.brightnessLabel(nb.lightBrightness); color: theme.text2; font.pixelSize: 12 }
                            RowLayout {
                                Layout.fillWidth: true; spacing: 6
                                Repeater {
                                    model: [0, 1, 2, 3]
                                    delegate: AppButton {
                                        text: index === 0 ? "Off" : (index === 1 ? "Baixo" : (index === 2 ? "Médio" : "Alto"))
                                        variant: nb.lightBrightness === index ? "primary" : "ghost"
                                        implicitHeight: 34
                                        Layout.fillWidth: true
                                        onClicked: nb.lightBrightness = index
                                    }
                                }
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
                        }
                        Text {
                            visible: app.audioRunning
                            text: "Saída: " + (app.activeOut() ? app.friendlyPreset(app.activeOut()) : "sem preset selecionado") +
                                  "  •  Microfone: " + (app.activeIn() ? app.friendlyPreset(app.activeIn()) : "sem preset selecionado")
                            color: theme.text2; font.pixelSize: 12; wrapMode: Text.Wrap; Layout.fillWidth: true
                        }
                        Text {
                            visible: !app.audioRunning
                            text: "Abra o Easy Effects ou reinstale-o para usar os efeitos de áudio. Os controles ficam indisponíveis enquanto o serviço está parado."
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
                            Text { text: "Histórico coletado enquanto o TUF Control está aberto (últimas ~60 amostras)."; color: theme.textSoft; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true }
                        }
                        AppButton { text: "Atualizar"; iconName: "refresh"; iconFallback: "view-refresh"; variant: "ghost"; enabled: !app.busy; onClicked: app.refresh() }
                    }

                    RowLayout {
                        Layout.fillWidth: true; spacing: 14
                        Card {
                            Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                            title: "CPU"; subtitle: "Carga e temperatura"
                            Sparkline { Layout.fillWidth: true; Layout.preferredHeight: 100; values: app.histCpuLoad || []; maxValue: 100; lineColor: theme.accent }
                            MetricRow { Layout.fillWidth: true; label: "Carga"; value: app.cpuLoadText(); fraction: app.cpuLoadFraction() }
                            MetricRow { Layout.fillWidth: true; label: "Temperatura"; value: app.tempValue("cpu"); fraction: app.tempFractionValue("cpu") }
                            MetricRow { Layout.fillWidth: true; label: "Frequência"; value: app.cpuFreqText() }
                            MetricRow { Layout.fillWidth: true; label: "Núcleos ativos (P/E)"; value: (nb.cpuCfg.ok === true ? (nb.cpuCfg.p_online + " / " + nb.cpuCfg.e_online) : "Indisponível") }
                        }
                        Card {
                            Layout.fillWidth: true; Layout.alignment: Qt.AlignTop
                            title: "GPU"; subtitle: "Estado da RTX 4060"
                            MetricRow { Layout.fillWidth: true; label: "Estado"; value: app.gpuStateText() }
                            MetricRow { Layout.fillWidth: true; label: "Temperatura"; value: app.tempValue("gpu") }
                            MetricRow { Layout.fillWidth: true; label: "Painel"; value: app.muxState === "dgpu" ? "RTX 4060" : "Intel" }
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

    // Diálogo de confirmação para liberar memória / parar processos da GPU
    C.Dialog {
        id: confirmRelease
        modal: true
        anchors.centerIn: parent
        width: 540
        title: nb.pendingKind === "mem" ? "Liberar memória?" : "Parar processos da GPU?"
        contentItem: Text {
            text: nb.pendingKind === "mem"
                  ? ("Os " + nb.pendingPids.length + " processo(s) selecionado(s) serão encerrados com SIGTERM para liberar aproximadamente " + nb.mb(nb.pendingMb) + " de RAM. Dados não salvos nesses aplicativos podem ser perdidos. Continuar?")
                  : ("Os " + nb.pendingPids.length + " processo(s) selecionado(s) usando a GPU serão encerrados com SIGTERM. Dados não salvos podem ser perdidos. Continuar?")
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
