import QtQuick
import QtQuick.Controls as C
import QtQuick.Layouts
import QtQuick.Dialogs

// Página Jogos: detector sob demanda + lista de jogos adicionados.
// A procura por jogos instalados só roda ao abrir esta aba ou ao clicar em
// Procurar novamente. Com o modo Otimizado ativo e o TUF Control aberto, a UI
// verifica apenas os jogos adicionados para alternar o painel para a RTX 4060.
Item {
    id: page
    property var app: null
    property string filterText: ""
    property string exePath: ""

    readonly property var caps: app ? (app.caps || ({})) : ({})
    readonly property bool autoMux: caps.live_mux === true
    readonly property var added: app ? (app.addedGames || []) : []
    readonly property var installed: app ? (app.installedGames || []) : []
    readonly property var running: app ? (app.runningAddedGames || []) : []
    readonly property var visibleInstalled: {
        var list = installed || [];
        var q = String(filterText || "").trim().toLowerCase();
        if (q.length === 0) return list;
        return list.filter(function(g) {
            var blob = (String(g.name || "") + " " + String(g.source || "") + " " +
                        String(g.kind || "") + " " + String(g.detail || "")).toLowerCase();
            return blob.indexOf(q) >= 0;
        });
    }

    function sourceLabel(source, kind) {
        var s = String(source || "");
        var k = String(kind || "");
        if (s === "steam") return k === "steam-native" ? "Steam (nativo Linux)" : "Steam (Proton/Wine)";
        if (s === "lutris") return k === "lutris-native" ? "Lutris (nativo)" : "Lutris (Wine/Proton)";
        if (s === "heroic") return k === "heroic-native" ? "Heroic (nativo)" : "Heroic (Proton/Wine)";
        if (s === "hytale") return "Hytale (Flatpak)";
        if (s === "desktop") return "Atalho .desktop (nativo)";
        if (s === "flatpak") return "Flatpak";
        if (s === "recompiled") return "Recompilado / porta";
        if (s === "custom") return "Executável personalizado";
        return s.length > 0 ? s : "Jogo";
    }
    function iconSource(path) {
        var p = String(path || "");
        if (p.length === 0) return "";
        if (p.indexOf("data:") === 0) return p;
        if (p.indexOf("file://") === 0) return p;
        var parts = p.split("/");
        for (var i = 0; i < parts.length; i++)
            parts[i] = encodeURIComponent(parts[i]);
        return "file://" + parts.join("/");
    }
    function gameIcon(game) {
        if (!game) return "";
        for (var i = 0; i < installed.length; i++) {
            if (installed[i].id === game.id && installed[i].icon)
                return String(installed[i].icon);
        }
        if (game.icon && String(game.icon).length > 0) return String(game.icon);
        return "";
    }
    function isAdded(id) { return app ? app.isGameAdded(id) : false; }
    function isRunning(id) {
        for (var i = 0; i < running.length; i++) {
            if (running[i].id === id) return true;
        }
        return false;
    }
    function runningNames() {
        var names = [];
        for (var i = 0; i < running.length; i++) {
            var n = String(running[i].name || running[i].id || "");
            if (n.length > 0 && names.indexOf(n) < 0) names.push(n);
        }
        return names.join(", ");
    }
    function fileUrlToPath(url) {
        var s = String(url || "");
        if (s.indexOf("file://") === 0) return decodeURIComponent(s.slice(7));
        return s;
    }
    function statusText() {
        var names = runningNames();
        if (!page.autoMux) {
            if (names.length > 0)
                return "Em execução: " + names + ". A troca automática do painel (MUX) não está disponível neste modelo.";
            return "Nenhum jogo adicionado em execução. A lista de jogos funciona neste aparelho; a troca automática de painel não é validada para este modelo.";
        }
        if (names.length > 0) {
            if (!app || !app.optimizedActive)
                return "Em execução: " + names + ". Ative o modo Otimizado em Notebook → Desempenho da GPU para a troca automática.";
            if (!app.power || app.power.on_ac !== true)
                return "Em execução: " + names + ". Na bateria o modo Otimizado age como Eco (GPU dedicada bloqueada).";
            if (app.muxState === "dgpu")
                return "Em execução: " + names + ". A GPU dedicada está conduzindo a tela interna.";
            return "Em execução: " + names + ". Preparando a troca da tela para a GPU dedicada…";
        }
        if (app && app.optimizedActive)
            return "Nenhum jogo adicionado em execução. Na tomada, ao abrir um jogo adicionado, a GPU dedicada assume a tela (com o TUF Control aberto). Na bateria, vale o modo Eco.";
        return "Nenhum jogo adicionado em execução. Ative o modo Otimizado em Notebook → Desempenho da GPU para usar a troca automática.";
    }
    function reloadStatus() {
        if (!app) return;
        app.loadAddedGames();
        app.checkAddedRunning(false);
    }

    Connections {
        target: app
        function onCurrentPageChanged() {
            if (app && app.currentPage === 8) {
                if (!app.gamesScannedOnce && !app.installedLoading)
                    app.scanInstalledGames();
                app.checkAddedRunning(false);
            }
        }
    }
    Component.onCompleted: {
        if (app) {
            app.loadAddedGames();
            if (app.currentPage === 8 && !app.gamesScannedOnce)
                app.scanInstalledGames();
        }
    }

    FileDialog {
        id: exeDialog
        title: "Escolher executável do jogo"
        fileMode: FileDialog.OpenFile
        nameFilters: ["Executáveis (*)"]
        onAccepted: page.exePath = page.fileUrlToPath(selectedFile)
    }

    C.ScrollView {
        anchors.fill: parent
        clip: true
        contentWidth: availableWidth
        C.ScrollBar.vertical.policy: C.ScrollBar.AsNeeded

        ColumnLayout {
            width: parent.width - 56
            x: 28; y: 20
            spacing: 14

            Card {
                Layout.fillWidth: true
                title: "Status agora"
                subtitle: "Jogos adicionados em execução"
                RowLayout {
                    Layout.fillWidth: true; spacing: 10
                    Rectangle {
                        width: 8; height: 8; radius: 4
                        color: page.running.length > 0 ? theme.accent : theme.borderStrong
                        Layout.alignment: Qt.AlignVCenter
                    }
                    Text {
                        Layout.fillWidth: true
                        text: page.statusText()
                        color: page.running.length > 0 ? theme.text : theme.text2
                        font.pixelSize: 12; wrapMode: Text.Wrap; lineHeight: 1.25
                    }
                    Pill {
                        visible: page.autoMux
                        label: app && app.optimizedActive ? "OTIMIZADO ATIVO" : "OTIMIZADO DESLIGADO"
                        tone: app && app.optimizedActive ? theme.accent : theme.muted
                        Layout.alignment: Qt.AlignVCenter
                    }
                    AppButton {
                        text: "Verificar agora"
                        variant: "ghost"
                        implicitHeight: 32
                        enabled: app && !app.gamesWatchBusy
                        onClicked: if (app) app.checkAddedRunning(true)
                    }
                    AppButton {
                        text: "Ajuda"
                        iconName: "info"; iconFallback: "dialog-information"
                        variant: "ghost"
                        implicitHeight: 32
                        onClicked: helpGames.open()
                    }
                }
            }

            Card {
                Layout.fillWidth: true
                title: "Meus jogos (" + page.added.length + ")"
                subtitle: page.autoMux
                    ? "Somente estes jogos disparam a troca para a GPU dedicada no modo Otimizado"
                    : "Jogos adicionados manualmente (sem troca automática de painel neste modelo)"
                Text {
                    visible: page.added.length === 0
                    Layout.fillWidth: true
                    text: "Nenhum jogo adicionado ainda. Use a lista de jogos instalados abaixo ou adicione um executável manualmente."
                    color: theme.muted; font.pixelSize: 12; wrapMode: Text.Wrap
                }
                Repeater {
                    model: page.added
                    delegate: Rectangle {
                        id: addedRow
                        readonly property var game: modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 62
                        radius: 2
                        color: theme.panel2
                        border.color: page.isRunning(game.id) ? theme.accentBorder : theme.lineSoft
                        border.width: 1
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 10
                            GameIcon {
                                implicitWidth: 42; implicitHeight: 42
                                source: page.iconSource(page.gameIcon(addedRow.game))
                                Layout.alignment: Qt.AlignVCenter
                            }
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 2
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 8
                                    Text {
                                        text: addedRow.game.name || addedRow.game.id
                                        color: theme.text; font.pixelSize: 13; font.weight: Font.DemiBold
                                        elide: Text.ElideRight; Layout.maximumWidth: 460
                                    }
                                    Pill { visible: page.isRunning(addedRow.game.id); label: "EM EXECUÇÃO"; tone: theme.accent }
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: page.sourceLabel(addedRow.game.source, addedRow.game.kind) +
                                          (addedRow.game.detail ? "  •  " + addedRow.game.detail : "")
                                    color: theme.muted; font.pixelSize: 10; elide: Text.ElideMiddle
                                }
                            }
                            AppButton {
                                text: "Remover"
                                variant: "ghost"
                                implicitHeight: 32
                                enabled: app && !app.busy
                                onClicked: if (app) app.removeGame(addedRow.game.id)
                            }
                        }
                    }
                }
            }

            Card {
                Layout.fillWidth: true
                title: "Jogos instalados"
                subtitle: "Steam/Proton, Lutris, Heroic, Hytale, atalhos .desktop, Flatpak e recompilados conhecidos"
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    AppButton {
                        text: app && app.installedLoading ? "Procurando…" : (app && app.gamesScannedOnce ? "Procurar novamente" : "Procurar jogos instalados")
                        iconName: "refresh"; iconFallback: "view-refresh"
                        variant: "ghost"
                        enabled: app && !app.installedLoading && !app.busy
                        onClicked: if (app) app.scanInstalledGames()
                    }
                    Rectangle {
                        Layout.preferredWidth: 230
                        Layout.preferredHeight: 34
                        radius: 2
                        color: theme.input
                        border.color: filterInput.activeFocus ? theme.accent : theme.borderHover
                        border.width: 1
                        TextInput {
                            id: filterInput
                            anchors.fill: parent
                            anchors.leftMargin: 8; anchors.rightMargin: 8
                            verticalAlignment: TextInput.AlignVCenter
                            color: theme.text; font.pixelSize: 12
                            selectByMouse: true
                            clip: true
                            onTextEdited: page.filterText = text
                        }
                        Text {
                            visible: filterInput.text.length === 0
                            anchors.left: parent.left; anchors.leftMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Filtrar jogos…"
                            color: theme.textDisabled; font.pixelSize: 12
                        }
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: app && app.installedLoading ? "Procurando…" :
                              (app && !app.gamesScannedOnce ? "Ainda não procurado" :
                              (page.visibleInstalled.length + " de " + page.installed.length + " jogo(s)"))
                        color: theme.muted; font.pixelSize: 11
                    }
                }
                Text {
                    visible: app && !app.installedLoading && app.gamesScannedOnce && page.installed.length === 0
                    Layout.fillWidth: true
                    text: "Nenhum jogo instalado foi encontrado pelos detectores. Você ainda pode adicionar um executável manualmente abaixo."
                    color: theme.muted; font.pixelSize: 12; wrapMode: Text.Wrap
                }
                Text {
                    visible: app && !app.installedLoading && app.gamesScannedOnce && page.installed.length > 0 && page.visibleInstalled.length === 0
                    Layout.fillWidth: true
                    text: "Nenhum jogo corresponde ao filtro."
                    color: theme.muted; font.pixelSize: 12; wrapMode: Text.Wrap
                }
                Repeater {
                    model: page.visibleInstalled
                    delegate: Rectangle {
                        id: installedRow
                        readonly property var game: modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 62
                        radius: 2
                        color: theme.panel2
                        border.color: theme.lineSoft
                        border.width: 1
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 10
                            GameIcon {
                                implicitWidth: 42; implicitHeight: 42
                                source: page.iconSource(page.gameIcon(installedRow.game))
                                Layout.alignment: Qt.AlignVCenter
                            }
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 2
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 8
                                    Text {
                                        text: installedRow.game.name || installedRow.game.id
                                        color: theme.text; font.pixelSize: 13; font.weight: Font.DemiBold
                                        elide: Text.ElideRight; Layout.maximumWidth: 460
                                    }
                                    Pill { visible: page.isAdded(installedRow.game.id); label: "ADICIONADO"; tone: theme.accent }
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: page.sourceLabel(installedRow.game.source, installedRow.game.kind) +
                                          (installedRow.game.detail ? "  •  " + installedRow.game.detail : "")
                                    color: theme.muted; font.pixelSize: 10; elide: Text.ElideMiddle
                                }
                            }
                            AppButton {
                                text: page.isAdded(installedRow.game.id) ? "Adicionado" : "Adicionar"
                                variant: page.isAdded(installedRow.game.id) ? "ghost" : "primary"
                                implicitHeight: 32
                                enabled: app && !app.busy && !page.isAdded(installedRow.game.id)
                                onClicked: if (app) app.addGame(installedRow.game)
                            }
                        }
                    }
                }
                Text {
                    Layout.fillWidth: true
                    text: "A lista é atualizada apenas quando você procura; nenhum processo é monitorado para montá-la."
                    color: theme.muted; font.pixelSize: 11; wrapMode: Text.Wrap
                }
            }

            Card {
                Layout.fillWidth: true
                title: "Adicionar por executável"
                subtitle: "Para jogos recompilados, portas ou títulos fora de Steam/Lutris/Hytale"
                Text {
                    Layout.fillWidth: true
                    text: "Escolha o executável do jogo (ou cole o caminho). O detector compara esse executável ao processo em execução; para jogos Windows via Proton, o nome do .exe também é considerado."
                    color: theme.text2; font.pixelSize: 12; wrapMode: Text.Wrap; lineHeight: 1.25
                }
                RowLayout {
                    Layout.fillWidth: true; spacing: 8
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 36
                        radius: 2
                        color: theme.input
                        border.color: exeInput.activeFocus ? theme.accent : theme.borderHover
                        border.width: 1
                        TextInput {
                            id: exeInput
                            anchors.fill: parent
                            anchors.leftMargin: 8; anchors.rightMargin: 8
                            verticalAlignment: TextInput.AlignVCenter
                            color: theme.text; font.pixelSize: 12
                            selectByMouse: true
                            clip: true
                            text: page.exePath
                            onTextEdited: page.exePath = text
                        }
                        Text {
                            visible: exeInput.text.length === 0
                            anchors.left: parent.left; anchors.leftMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: "/caminho/do/jogo (ou .exe)"
                            color: theme.textDisabled; font.pixelSize: 12
                        }
                    }
                    AppButton {
                        text: "Escolher…"
                        variant: "ghost"
                        enabled: app && !app.busy
                        onClicked: exeDialog.open()
                    }
                    AppButton {
                        text: "Adicionar"
                        variant: "primary"
                        enabled: app && !app.busy && page.exePath.trim().length > 0
                        onClicked: {
                            if (app && app.addCustomGame(page.exePath)) {
                                page.exePath = "";
                                exeInput.text = "";
                            }
                        }
                    }
                }
                Text {
                    Layout.fillWidth: true
                    text: "Dica: para um jogo recompilado, aponte para o executável principal (ex.: soh, 2ship, 2s2h.elf ou o .exe correspondente). Jogos adicionados manualmente também podem ser removidos na lista acima."
                    color: theme.muted; font.pixelSize: 11; wrapMode: Text.Wrap; lineHeight: 1.2
                }
            }
        }
    }

    HelpDialog {
        id: helpGames
        title: "Ajuda — Jogos"
        subtitle: page.autoMux
            ? "Jogos que ativam a troca da tela para a GPU dedicada no modo Otimizado"
            : "Lista de jogos adicionados (troca automática de painel indisponível neste modelo)"
        sections: [
            { title: "Como funciona", text: page.autoMux
                ? "A procura por jogos instalados roda somente ao abrir esta aba ou ao clicar em Procurar novamente — não há serviço em segundo plano varrendo processos. Com o modo Otimizado ativo e o TUF Control aberto, somente os jogos adicionados abaixo são verificados para trocar o painel."
                : "A procura por jogos instalados roda somente ao abrir esta aba ou ao clicar em Procurar novamente — não há serviço em segundo plano varrendo processos. Neste modelo a lista de jogos é apenas organizacional: a troca automática de painel (MUX) não é validada." },
            { title: "Adicionar e remover jogos", text: "Use a lista de jogos instalados ou adicione um executável manualmente. A lista é atualizada apenas quando você procura; nenhum processo é monitorado para montá-la." },
            { title: "Modo Otimizado", text: page.autoMux
                ? "Com o modo Otimizado ativo e o TUF Control aberto, os jogos adicionados disparam a troca da tela para a RTX 4060 na tomada. Na bateria, o modo Otimizado age como Eco (GPU dedicada bloqueada)."
                : "A troca automática de painel não está disponível neste modelo; a lista de jogos funciona apenas para organização." }
        ]
        safetyText: page.autoMux
            ? "A troca ao vivo do painel (MUX) é experimental e validada apenas no modelo FX507VV com consentimento e compatibilidade confirmada. Salve seu trabalho e prefira estar conectado à tomada; não suspenda o notebook enquanto o painel estiver na RTX 4060."
            : "A troca automática de painel não é validada para este modelo; os gates de segurança continuam bloqueando MUX, Ultimate, Otimizado e auto-MUX."
    }
}
