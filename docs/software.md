# Software Linux — arquitetura e uso

Além do módulo de MUX ao vivo (`kernel/asustufmux.c` + `bin/asustuf-mux-*`),
o repositório agora contém a base da central de controle para o ASUS TUF
Gaming F15 FX507VV: daemon D-Bus, helper privilegiado, GameVisual real,
controles de áudio, política AC/bateria, UI Qt6/QML + Kirigami e laboratório
noturno.

## Componentes

| Caminho | Função |
|---|---|
| `kernel/asustufmux.c` | Módulo do MUX ao vivo via RM da NVIDIA (já validado) |
| `bin/asustuf-mux-*` | Preflight, status, troca ao vivo opt-in e fallback WMI |
| `tools/drm-lut.c` → `build/drm-lut` | Lê o `GAMMA_LUT` do CRTC eDP ativo (KMS) e o gamma legado; somente leitura |
| `tools/mk-icc.c` → `build/mk-icc` | Gera ICC sRGB com tag `vcgt` 3×256 a partir de uma LUT 8 bits |
| `gamevisual/profiles/*.json` | 10 perfis (default + 9 modos) extraídos das capturas reais do Windows; hashes SHA-256 conferidos |
| `bin/asustuf-gamevisual` | Lista/aplica/verifica/restaura GameVisual via `kscreen-doctor` (KWin 6.8) |
| `daemon/` (Rust) | `asustufd` (daemon D-Bus de sessão `org.asustuf.Control`) e `asustuf-helper` (root) |
| `ui/` (Qt6/QML + Kirigami) | `TUF Control`, UI própria no estilo Armoury Crate (fundo escuro, acento vermelho) |
| `bin/asustuf-build-*` | Compilação local sem root (C, Rust, UI) |
| `bin/asustuf-control` | Inicia o daemon de sessão, se preciso, e abre a UI |
| `bin/asustuf-night-lab` / `asustuf-night-run` | Laboratório noturno com fases espaçadas, RTC wake e relatório |
| `bin/asustuf-policy-daemon` | Daemon opt-in da política automática AC↔bateria (poll + debounce + log) |
| `systemd/`, `packaging/` | Unidade de usuário (`asustufd`), unit de sistema opt-in (`asustuf-policy.service`, instalada mas não habilitada) e esqueleto de empacotamento Arch/CachyOS |

## Como compilar e abrir a UI

```bash
cd ~/Documentos/asus-tuf-armoury
./bin/asustuf-build-all        # ferramentas C + daemon/helper Rust + UI Qt6
./bin/asustuf-control          # sobe asustufd (sessão) se preciso e abre a UI
```

A UI se conecta ao daemon de sessão `org.asustuf.Control` em
`/org/asustuf/Control`. Ações que exigem root (MUX ao vivo, cardwire, perfil
ASUS, selftest completo) chamam `pkexec` com o `asustuf-helper`, então o agente
do polkit (KDE) pede a senha na hora. GameVisual e áudio não precisam de root.

## GameVisual no Linux

O GameVisual do Windows não usa o gamma GDI tradicional nem um ICC aplicado
como perfil WCS: o `AsusSplendid` programa o bloco `1D_LUT` (327428) do pipeline
de pixel transformation da Intel IGCL, e o driver espelha a mesma LUT em
`CUILut800050`. A captura final no Windows (772 arquivos, 772/772 hashes
SHA-256 conferidos) obteve a LUT 1D 3×256 de cada modo.

No Linux:

1. `gamevisual/profiles/<modo>.json` guarda os valores R/G/B 8 bits e o SHA-256;
2. `mk-icc` cria um ICC de display sRGB (lcms2) e grava a LUT como tag `vcgt`;
3. `bin/asustuf-gamevisual apply <modo>` chama `kscreen-doctor` e define no
   output interno `iccProfilePath`, `colorProfileSource=ICC` e
   `colorPowerTradeoff=preferEfficiency`;
4. O KWin 6.8 lê `vcgt` em `IccProfile` (`drm_output.cpp`) e, com
   `PreferEfficiency`, tenta descarregar o pipeline no KMS; observamos o
   `GAMMA_LUT` do CRTC com 1024 entradas e valores não-identidade em todos os
   9 modos no iGPU (`i915`), sem `shadow buffer` (`needsShadowBuffer=false`).
   Com `PreferAccuracy` o KWin usa shader/shadow buffer e o `GAMMA_LUT` fica
   vazio; use como fallback se o offload KMS não funcionar (ex.: MUX dGPU).
5. `default`/`revert` restauram a configuração original do output
   (EDID/preferAccuracy/sem ICC), confirmada por diff do `kwinoutputconfig.json`.

O estado original de cada conector é salvo em
`~/.local/state/asustuf/gamevisual/state.json`; os ICCs gerados ficam em
`~/.cache/asustuf/gamevisual/icc/`. Os ICMs oficiais da ASUS e a coleta bruta
do Windows continuam locais em `data/` (fora do git).

Validação já feita neste boot: 9/9 modos aplicados no iGPU com KMS offload
(1024 entradas, blob ≠ 0, não-identidade), restauração exata do
`kwinoutputconfig.json`. A validação no MUX dGPU (NVIDIA DRM) é feita pelo
laboratório noturno, com fallback automático para `preferAccuracy`.

Limites conhecidos: a captura só expôs a LUT 1D; blocos 3D/degamma/matriz não
são legíveis via IGCL CURRENT, mas a LUT 1D explica todos os modos capturados.
E-Reading (CSC + `Asus_Monochrome.icm`) fica fora dos 8 modos da UI e não foi
recriado.

## Daemon D-Bus (`asustufd`)

Serviço de sessão `org.asustuf.Control`, objeto `/org/asustuf/Control`. Todos os
métodos retornam JSON em string:

- `Ping`, `GetStatus`, `GetMonitoring`, `CheckWake`;
- `ListGameVisualModes`, `ApplyGameVisual(mode, tradeoff)`, `RevertGameVisual`;
- `GetAudio`, `LoadAudioPreset(preset)`, `SetAudioBypass(enable)`;
- `CheckUpdates`.

`GetStatus` reúne: DMI/BIOS/kernel/boot_id, painel e conectores eDP, driver
NVIDIA e ABI do `asustufmux` (`abi_ok`), atributos `asus-armoury`, bateria/fonte,
perfis (plataforma, PPD, asusd), cardwire (modo, GPU bloqueada, energia PCI),
estado do GameVisual/KWin/KMS, presets de áudio, checagens de wake/DSDT (hash do
override, hook, s2idle, LID0, touchpad, RTC, hibernação), sensores (hwmon,
carga, memória), `eco_boot` (status do Eco no boot persistente) e `policy_auto`
(status do serviço opt-in de política automática). `GetAudio` consulta o Easy
Effects Flatpak (`-b 3`, `-s`, `-p`).

O daemon não faz operações privilegiadas; ele lê sysfs/proc e chama utilitários
do usuário. Ações root ficam no helper.

## Helper privilegiado (`asustuf-helper`)

Uso: `asustuf-helper [--root DIR] <comando>`; saída sempre JSON.

- `status`, `selftest`, `wake-check`;
- `mux preflight|status|switch <dgpu|igpu>` — o switch chama
  `bin/asustuf-mux-switch` dentro de `systemd-run --scope`, com opt-in e logs em
  `/var/log/asus-tuf-mux/`;
- `cardwire start|stop|status|set <integrated|hybrid>` — `set integrated` é
  recusado se o painel estiver no MUX dGPU; o helper nunca escreve
  `dgpu_disable`/`gpu_mux_mode` do firmware;
- `profile get|set <Quiet|Balanced|Performance>` — via asusd (`asusctl`); o
  `set` explícito é aplicado mesmo em D3cold (pode acordar a dGPU ~22 s por
  limitação ACPI/firmware); a política interna usa a guarda D3cold;
- `brightness status|record <igpu|dgpu>|set <igpu|dgpu> <pct> [--apply]|apply <pct>`
  — brilho por modo do MUX (dois níveis; ver [brilho-por-modo.md](brilho-por-modo.md));
- `eco status|enable [--dry-run]|disable [--dry-run]` — Eco no boot persistente
  opt-in (ver seção própria abaixo); `enable`/`disable` exigem root, `status` e
  `--dry-run` funcionam sem root; `eco apply-boot-profile` é o comando interno
  da unit de boot;
- `gpu-mode status|set <ultimate|standard|eco|optimized>|auto-mux <dgpu|igpu>` —
  aplica os modos de GPU mutuamente exclusivos (escolher Ultimate/Standard/Eco
  desliga o modo Otimizado; Otimizado ativa a política automática). `auto-mux` é
  uso interno do daemon (exige modo Otimizado ativo; `dgpu` só na tomada com
  cardwire Hybrid);
- `policy auto status|enable [--dry-run]|disable [--dry-run]` — ativa/desativa o
  serviço systemd opt-in da política automática AC↔bateria / modo Otimizado
  (ver seção própria);
- `policy (--dry-run|--execute) [--simulate-ac auto|1|0]` — política do modo
  Otimizado: AC → painel na iGPU (MUX ao vivo se necessário) + perfil
  Performance + cardwire Hybrid; bateria → painel na iGPU + perfil Quiet +
  cardwire Integrated (bloqueio eBPF). O PPD não é alterado para não disputar o
  `platform_profile` com o asusd. Com a dGPU em D3cold, a troca de
  `platform_profile` é **adiada** (`skipped=d3cold_preservado`) para não acordar
  a GPU; `simulated` só é marcado quando a fonte simulada difere da real; a ordem
  é mux (se necessário) → perfil → cardwire.

### Eco no boot persistente (opt-in)

Diferente de `bin/asustuf-eco-boot` (teste que arma snapshot temporário em
`/var/lib/asustuf-eco-boot/` e restaura ao final), o Eco persistente é uma
opção de produto controlada pelo helper e pela UI (página Bateria):

```sh
sudo asustuf-helper eco enable             # ativa (idempotente)
asustuf-helper eco status                  # JSON somente leitura (sem root)
sudo asustuf-helper eco disable            # restaura o estado anterior
asustuf-helper eco enable --dry-run        # prévia sem root, não altera nada
```

O `eco enable` (root):

1. recusa se o painel estiver no MUX dGPU (evita tela preta no boot);
2. inicia o `cardwired`, aplica `experimental-nvidia-block=true`,
   `battery-auto-switch=false` e `cardwire set integrated` persistido em
   `/var/lib/cardwire/mode.json`;
3. grava drop-ins em `/etc/systemd/system/cardwired.service.d/10-asustuf-eco-boot.conf`
   (`Before=<display-manager> display-manager.service`, `ExecStartPre=-/usr/bin/udevadm settle --timeout=10`,
   `TimeoutStartSec=25`) e `/etc/systemd/system/<display-manager>.d/10-asustuf-eco-boot.conf`
   (`Wants=cardwired.service`, `After=cardwired.service`);
4. grava a unit `/etc/systemd/system/asustuf-eco-profile.service`
   (`Before=cardwired.service display-manager.service`,
   `ConditionPathExists=/etc/asustuf-eco-boot.json`,
   `ExecStart=<helper> --root <root> eco apply-boot-profile`), que aplica
   `platform_profile` seguro no início do boot (Quiet + EPP `power` na bateria;
   Performance + EPP `balance_performance` na tomada) enquanto a dGPU ainda está
   em D0;
5. faz patch opt-in em `/etc/asusd/asusd.ron` (com reload a quente via inotify):
   `change_platform_profile_on_ac=false`, `change_platform_profile_on_battery=false`
   (o asusd não escreve `platform_profile` em AC↔bateria, o que acordaria a dGPU
   por ~22 s em D3cold) e `dc_profile_tunings.Quiet.enabled=false` (evita o
   write `nv_temp_target=85` que gerava `NVRM nvAssert PlatformRequestHandler`);
6. roda `systemctl daemon-reload`, habilita `cardwired.service` e
   `asustuf-eco-profile.service` e para o `cardwired` se ele não estava ativo
   antes (o bloqueio real vale no próximo boot, antes do display manager);
7. registra em `/etc/asustuf-eco-boot.json` o que foi ativado e o snapshot
   anterior (drop-ins, unit, `/etc/asusd/asusd.ron`, configs/modo do cardwire,
   enabled/active do cardwired). O estado é separado do snapshot de teste e tem
   marcador próprio nos arquivos gerenciados
   (`Gerenciado por asustuf-helper eco enable`).

`eco disable` restaura drop-ins/unit (ou remove os gerenciados), `/etc/asusd/asusd.ron`
(com restart do asusd), configs/modo do cardwire, enabled/active do cardwired e
remove o estado; é idempotente e nunca apaga drop-ins/unit de teste/estranhos.
`eco status` devolve JSON com `enabled`, `fully_applied`, `dropins`
(cardwired/display manager), `cardwired` (enabled/active), `mode_json`/`mode`,
`configs` (experimental-nvidia-block, battery-auto-switch), `asusd_guard`
(`ron_exists`, `quiet_dc_tuning_disabled`, `auto_platform_profile_off`,
`boot_profile_unit_managed`) e `state_file`.

**Riscos:** altera a ordem de boot (cardwired antes do display manager), bloqueia
a dGPU já no boot e modifica `/etc/asusd/asusd.ron` (tudo restaurado no disable);
um MUX dGPU posterior pode exigir logout/reboot (ver interação KWin/cardwire
acima). Trocar o perfil explicitamente enquanto a dGPU está em D3cold ainda
acorda a GPU por ~22 s (limitação ACPI/firmware — a escrita de `platform_profile`
em si acorda a dGPU); a política evita essa escrita e adia a troca para o próximo
boot. Desative (`sudo asustuf-helper eco disable`) antes de rodar
`asustuf-eco-boot`, `asustuf-battery-test`, `asustuf-quiet-wake-test` ou
`asustuf-night-lab`, pois os testes usam os mesmos caminhos de drop-in/serviço
e restauram snapshot próprio.

### Política automática AC↔bateria (opt-in, padrão desligado)

`bin/asustuf-policy-daemon` + `systemd/asustuf-policy.service` são o **modo
Otimizado** (também chamado de política automática AC↔bateria). Observam
`/sys/class/power_supply` a cada 3 s (`--interval`); quando a fonte muda e
permanece estável por 5 s (`--debounce`), executam `asustuf-helper --root
<root> policy --execute`: na bateria aplicam painel iGPU + Quiet + cardwire
Integrated (Eco); na tomada aplicam painel iGPU + Performance + cardwire Hybrid
(base Standard). Transições rápidas cancelam a pendência e falhas não entram em
loop; o log fica em `/var/log/asustuf-eco/policy.log` e o estado em
`/var/lib/asustuf-policy/state.json`.

O daemon **não detecta jogos**. A detecção roda sob demanda na aba **Jogos**
do TUF Control, via `asustuf-game-detect` chamado pelos métodos D-Bus
`GetInstalledGames` / `DetectAddedGames` do `asustufd`:
- **Hytale:** `HytaleClient` (Flatpak `com.hypixel.HytaleLauncher`), ignorando o launcher;
- **Steam/Proton:** sessão `reaper SteamLaunch AppId=<id>` válida por
  `appmanifest`, `SteamAppId`/`SteamGameId`/`STEAM_COMPAT_DATA_PATH`/`WINEPREFIX`
  e prefixos `compatdata/<appid>/pfx` (DMC5 `601150`), ignorando `steamwebhelper`,
  `pressure-vessel` e serviços Wine (`services.exe`, `winedevice.exe`, `wineserver`);
- **Lutris:** `pga.db` + `~/.config/lutris/games/*.yml` (exe/prefixo) e
  `LUTRIS_GAME_UUID`, casando prefixo Wine/executável do jogo;
- **Heroic Games Launcher:** `legendaryConfig/legendary/installed.json` (Epic),
  `gog_store`/`nile_store`/`sideload_apps`, `GamesConfig/<app>.json`
  (`winePrefix`), e em execução por `HEROIC_APP_NAME`/`HEROIC_GAME_APP_NAME`/
  `HEROIC_GAME_TITLE`/`HEROIC_GAME_PREFIX`/`WINEPREFIX`, caminho do
  `install_path` ou executável (`HorizonChase.exe`, `SonicMania.exe`);
- **nativos/portas:** `.desktop Categories=Game` cujo executável casa com o
  processo (emuladores com `Emulator` são ignorados), AppImage pelo `APPIMAGE`;
- **recompilados:** assinaturas conhecidas (SoH/`soh.elf`, 2Ship/`2s2h.elf`,
  Zelda64 Recompiled, SM64, DK64, Star Fox 64, Perfect Dark, re3/reVC/reLCS,
  OpenGOAL), Flatpaks `com.shipofharkinian.soh`/`.twoship` e
  `RECOMPLAUNCHER`/`RECOMPLAUNCHER_DATA`.

A aba **Jogos** (grupo JOGOS da barra lateral) lista os instalados quando o
usuário abre a aba ou clica em **Procurar novamente**; o usuário adiciona os
que quiser (ou escolhe um executável manualmente). Cada linha mostra o ícone
do jogo ao lado do nome (`icon` vindo do Steam `appcache/librarycache/<appid>`,
Heroic `icons/<app>.jpg`, Lutris `coverart/<slug>.jpg`, ícone exportado do
Flatpak ou campo `Icon` do `.desktop`; fallback é o ícone genérico do tema) e o
campo `icon` é preservado na lista de adicionados (`SaveAddedGames`). A lista fica em
`~/.config/asustuf/armoury/games.json` (métodos `GetAddedGames`,
`SaveAddedGames`). Com o **modo Otimizado ativo**, o **TUF Control aberto** e
na **tomada**, a UI verifica a cada ~5 s **somente** os jogos adicionados
(`DetectAddedGames`) e chama `gpu-mode auto-mux dgpu` quando um deles está em
execução, mantendo a RTX 4060 conduzindo o painel enquanto o jogo existir e
voltando para a iGPU após 2 verificações sem jogo (`auto-mux igpu`). Sem jogos
adicionados ou na bateria, o timer nem chama o detector. O fallback de uso de
GPU no daemon foi removido; só entram na automação os jogos adicionados pelo
usuário. O CLI `asustuf-game-detect --installed --human` lista instalados e
`--added --human` mostra os adicionados em execução; `--self-test` cobre
Hytale, Proton/DMC5, Lutris, desktop, recompilados, RecompLauncher e
launchers/emuladores, Heroic e ícones locais (19 PASS).
A unit é instalada pelo `packaging/PKGBUILD` em `/usr/lib/systemd/system/`, mas
**não é habilitada** (padrão desligado). Controle pelo helper (e pela UI na
página Bateria):

```sh
sudo asustuf-helper policy auto enable     # instala unit em /etc, enable --now
asustuf-helper policy auto status          # JSON: enabled/active/installed/log
sudo asustuf-helper policy auto disable    # disable --now, remove unit gerada
```

`policy auto enable` gera a unit para o root atual (funciona tanto no checkout
quanto em `/usr/local/lib/asustuf-armoury`), registra `/etc/asustuf-policy-auto.json`
e usa `systemctl`; nunca usa `pkexec` (a unit roda como root).
`policy auto status` lê `systemctl is-enabled/is-active`, o estado do último
apply e o final do log.

**Riscos e como desfazer:** a política automática muda cardwire (Hybrid ↔
Integrated) e perfil ASUS (Performance ↔ Quiet) ao conectar/desconectar o
carregador, podendo trocar o MUX ao vivo para iGPU em bateria; use
`sudo asustuf-helper policy auto disable` para parar e removê-la. Os testes
`asustuf-eco-boot`, `asustuf-battery-test` e `asustuf-night-lab` assumem que
não há política autônoma mexendo em perfil/cardwire: mantenha o serviço
desligado (padrão) ou desative-o antes de rodá-los. O helper também suporta
`policy auto enable|disable --dry-run` para prévia sem root.

### Indicador de compatibilidade do driver

`GetStatus` já expunha `gpu.abi_ok`, `module_loaded` e `nvidia_driver`. A UI
agora mostra um aviso no topo (todas as páginas) e na página GPU e MUX quando
`abi_ok` é falso ou o driver NVIDIA está ausente, informando a ABI esperada do
`asustufmux`; o aviso não bloqueia GameVisual, áudio, bateria ou o restante do
app.

`cardwire` (pacote CachyOS 0.12.5-1, GPL-3.0) usa eBPF LSM para esconder os
dispositivos da dGPU de processos não autorizados e colocá-la em D3cold. O
laboratório noturno mede o `power_state` pelo daemon (o processo do lab também
é bloqueado pelo eBPF), salva o `lsof` do cardwire e restaura `/etc/cardwire` e
`/var/lib/cardwire`.

**Interação conhecida com o KWin (1º run, 2026-12-28):** o KWin abre as duas
GPUs no boot e não está na whitelist do cardwire. Em `Integrated`, ele não
consegue reabrir os nós NVIDIA; se isso coincide com uma suspensão, o KWin
registra `Atomic commit failed: EACCESS` e perde a GPU NVIDIA (“There are no
outputs”), e um MUX dGPU posterior fica sem saída (tela preta). Por isso o
laboratório agora roda **MUX/GameVisual primeiro** em uma sessão recém-iniciada
e deixa o **cardwire por último**. A suspensão no MUX dGPU também foi
desativada por padrão: no 1º run ela gerou `NVRM Xid 31`/`Xid 154` (recuperação
= OS Reboot). A política Eco/Integrated em produção precisa considerar que,
após um ciclo Integrated + suspensão, pode ser necessário reabrir a sessão para
o KWin voltar a enxergar a GPU NVIDIA antes de usar o MUX dGPU.

**D3cold a quente (2º run, 2026-12-28):** bloqueio/desbloqueio eBPF e negação
de acesso funcionam, mas **D3cold não é atingido** com `cardwire set integrated`
em uma sessão já iniciada: `kwin_wayland`, `Xwayland`, `RDD Process`, `systemd`,
`systemd-logind` e `cardwired` já mantêm `/dev/nvidia0`, `/dev/nvidiactl`,
`/dev/dri/card0`/`renderD129` abertos, e o eBPF só bloqueia novas aberturas
(não fecha descritores existentes); a dGPU permanece em `D0`. Para Eco real, o
cardwire precisa estar em `Integrated` antes do login/boot (modo persistido)
ou usar `dgpu_disable=1` + reboot. O relatório do laboratório lista os
processos seguradores a partir do `lsof`.

O teste `bin/asustuf-eco-boot` valida esse caminho de boot: cria drop-ins
temporários de systemd para o `cardwired` iniciar antes do display manager
(`Before=` no `cardwired`, `Wants=`/`After=` no display manager), persiste o
modo `Integrated` em `mode.json`, reinicia, confere D3cold e a sessão no iGPU,
e restaura snapshot/serviço/drop-ins ao final. No 1º run (2026-12-28) a dGPU
atingiu D3cold já na primeira leitura após o login, com o `cardwired` ativo
antes do `plasmalogin` e do KWin. Detalhes e resultado em
[eco-boot.md](eco-boot.md).

## Áudio

O daemon lista os presets instalados no Easy Effects 8.3.3 Flatpak
(`Dolby-Balanced`, `Dolby-Detailed`, `Dolby-Warm`, `Nothing`, e no microfone
`Mic-Noise-Cancellation`, `Mic-RNNoise`, `Nothing`), carrega preset com
`easyeffects -l <nome>`, consulta o último preset carregado (`-s`) e o bypass
global (`-b 1/2/3`). O autoload por dispositivo existente é exibido na UI.

Os presets, respostas de impulso (`.irs`) e autoloads ficam versionados em
`audio/easyeffects/` e são instalados pelo script de usuário
`bin/asustuf-install-audio` (também em `/usr/local/lib/asustuf-armoury/bin/` e
chamado pelo instalador do Flatpak): ele instala o
`com.github.wwmm.easyeffects` pelo Flathub se faltar, copia os arquivos para
`~/.var/app/com.github.wwmm.easyeffects/data/easyeffects/` (arquivos iguais
são mantidos; diferentes são salvos antes em `~/.config/asustuf/backups/`) e
inicia o serviço do Easy Effects se estiver parado. O instalador do Flatpak
também instala `asusctl`/`asusd` via `pacman` quando faltarem em hardware ASUS
e a aba **Áudio** oferece o botão **Instalar Easy Effects e efeitos** quando o
serviço não está disponível.

Limite aceito: o AI Noise Canceling do Windows/Realtek (360°, direcional,
apresentador) não é reproduzido bit a bit; DeepFilterNet/RNNoise cobrem a
função de redução de ruído.

## UI (`TUF Control`)

Original, escrita em Qt6/QML com componentes Kirigami, sem assets ou código do
Armoury Crate. A interface segue `docs/design-armoury-gpt-6-luna.md` (tema
escuro + âmbar) e organiza a navegação em **Início**, **Dispositivos → Notebook
FX507VV → Definições do sistema** (abas Configuração do sistema, Memória,
Desempenho da GPU, Iluminação, Áudio e Monitor de recursos), **Exibição**
(GameVisual e Tela e brilho), **Energia → Bateria** e **Utilidades** (Aparência, Sistema,
Atualizações). A página **Aparência** permite trocar fundo, texto e detalhes do
aplicativo (tema escuro âmbar original como padrão, paletas prontas e seletor
visual com círculo de cores + barra de brilho, com pré-visualização imediata e
persistência em `~/.config/asustuf/asustuf-control.conf` via `ui/theme.*`). O
mesmo seletor (`ui/qml/ColorWheelPicker.qml`) é usado na cor do RGB do teclado
em Notebook → Iluminação. A Visão geral tem ilustração vetorial própria clicável, monitores
2×2 (CPU, GPU, Ventoinhas, Memória), faixa de perfis e botão **Modo manual**
(um manual por modo — Silencioso/Equilibrado/Desempenho — com **Limite de
sustentação de energia da CPU** (PL1/SPL), **Limite de turbo da CPU**
(PL2/SPPT), **Incremento de força da GPU** (Dynamic Boost) e **Limite de
temperatura da GPU** (Thermal Target), além de curvas de ventoinha CPU/GPU de
8 pontos via `asusctl armoury set` e `asusctl fan-curve`, com snapshot/restauração e
re aplicação ao trocar de volta para um modo com manual ativo; o tuning
automático do asusd fica pausado enquanto o manual do modo atual está ativo). O **brilho da tela** fica
apenas em **Tela e brilho** (lembrado por modo do MUX). A aba Configuração do
sistema cobre núcleos P/E online (`asustuf-cpu-cores`), touchpad (KWin D-Bus),
suspensão assistida opt-in (`suspend-then-hibernate` via drop-ins systemd),
sincronização do modo de energia (política automática AC↔bateria) e 60 Hz no
modo Eco (`asustuf-display-mode`). A aba Memória lista processos do usuário e
permite encerrar selecionados (SIGTERM com confirmação e proteção de críticos).
A aba Desempenho da GPU traz Ultimate/Standard/Eco/Otimizado (mutuamente
exclusivos) com uma explicação simples em texto de como cada modo controla a
tela interna (sem diagramas de ícones), alternância do painel com a sessão
aberta, Eco no boot e processos usando a GPU; Otimizado é a política automática
com auto-MUX em jogos na tomada e Eco na bateria. As 6 abas dividem a barra em partes iguais; a tela
Início fixa o seletor de modos no rodapé acompanhando a altura da janela e a
barra lateral não exibe mais o indicador "Serviço conectado". A aba Iluminação controla RGB do teclado
via `kbd_rgb_mode`/`kbd_rgb_state` (Estático/Intermitente/Estroboscópio/Ciclo
de cor, cor no círculo + brilho da cor, tempo e brilho do teclado 0–3 em
sliders de pontos `StepSlider` com os nomes abaixo). O modo Otimizado usa o
detector `bin/asustuf-game-detect` sob demanda na aba **Jogos** (Steam/Proton
via reaper/SteamAppId/compatdata, Lutris via pga.db/YAML, Hytale via
HytaleClient, `.desktop` Game, recompilados e RecompLauncher); a UI monitora
somente os jogos adicionados enquanto o Otimizado está ativo e o TUF Control
está aberto. A aba Áudio integra o Easy Effects e a aba
Monitor de recursos mostra histórico local de CPU/RAM, temperaturas,
ventoinhas, GPU e memória/armazenamento. Página Sistema mantém resumo,
suspensão/retorno, verificação, logs e seção **Avançado** recolhida; Atualizações
consulta pacotes/AUR/Flatpak sem instalar BIOS/EC. Pendências e itens parciais
ficam em `docs/checklist-implementacao.md`; os dados que ainda faltam extrair do
Windows estão em `PEDIDO-COLETA-WINDOWS-DADOS.md`.

## Atualizações e empacotamento

O Update Center da ASUS foi substituído por `checkupdates`, `paru -Qua` e
`flatpak remote-ls --updates`. BIOS/EC não são atualizados pelo app.

`packaging/PKGBUILD` é um esqueleto experimental para Arch/CachyOS; a via
suportada nesta fase é `./bin/asustuf-build-all` + `./bin/asustuf-control`.
Para instalar o backend root-owned no sistema (necessário ao Flatpak e para o
helper rodar via `pkexec` sem senha para o grupo `wheel`), use
`sudo ./bin/asustuf-install-host`; a regra polkit fica em
`/usr/share/polkit-1/rules.d/50-asustuf-helper.rules` e cobre apenas o caminho
instalado `/usr/local/lib/asustuf-armoury/daemon/target/release/asustuf-helper`.


## Integrações sincronizadas e UI (2026-12-29)

- `GetStatus` inclui `cardwire` detalhado (serviço/modo/bloqueio/energia/lsof,
  sem erro cru quando `cardwired` está parado), `asusctl` (perfil ativo/AC/
  bateria, `platform_profile`, EPP, PPD, fan curves, flags do `asusd.ron`) e
  `audio` com runtime do Easy Effects (bypass/efeitos, presets ativos de
  saída/entrada; consultas em paralelo). A UI sincroniza no timer e após cada
  ação.
- A interface foi refeita a partir de
  [`design-armoury-gpt-6-luna.md`](design-armoury-gpt-6-luna.md): navegação
  lateral com seção **EXIBIÇÃO** para **Tela e brilho**, cartões de GPU/MUX
  (Ultimate/Standard/Eco) com diagrama Intel ⇄ RTX 4060, GameVisual com
  previews abstratos, Desempenho com perfis e telemetria, Áudio com saída e
  microfone, Bateria sem brilho e hub secundário de brilho. Dados técnicos
  crus ficam na seção **Avançado** (oculta por padrão) na página Sistema.
  Layout validado por screenshots offscreen em `docs/img/`; falta a revisão
  visual do usuário lado a lado com o Armoury Crate em uso real.
- **Flatpak:** manifesto na raiz + metadados em `flatpak/`; o bundle inclui a
  UI e o backend do software (`bin/`, daemon/helper compilados, `driver/`,
  `packaging/`, `systemd/`, `tools/`, `docs/`, `gamevisual/`,
  `audio/easyeffects/`). Na primeira execução sem backend,
  `Backend::installHostBackend()` localiza a implantação do Flatpak no host,
  executa o instalador incluído via `flatpak-spawn --host pkexec` (botão
  **Instalar backend no sistema** ou
  `flatpak run io.github.Turie_hermano.TufControl --install-host`), instala os
  arquivos root-owned em `/usr/local/lib/asustuf-armoury`, instala
  `asusctl`/`asusd` via `pacman` em hardware ASUS, inicia `asustufd.service` e
  chama `Backend::installAudioEffects()` (CLI `--install-audio` / botão
  **Instalar Easy Effects e efeitos** / script `asustuf-install-audio`), que
  instala o Easy Effects pelo Flathub, copia os presets do projeto com backup
  e inicia o serviço de áudio. `backend.cpp` detecta Flatpak (`/.flatpak-info`), usa
  `/app/share/asustuf-armoury` como raiz, fala com o daemon via D-Bus e chama
  o helper com `flatpak-spawn --host pkexec`; os ícones dos jogos são
  embutidos pelo daemon como `data:` URI para atravessar o sandbox. O driver
  de MUX e os pacotes do sistema continuam dependências do host. Build validado
  com `flatpak-builder` 1.4.12 + `org.kde.Sdk//6.11` e teste de instalação
  limpa completo em 30/12/2026 (bundle → instalação do backend via pkexec →
  daemon/helper/UI funcionando).


## Segurança, escopo de hardware e suporte futuro (não-ASUS)

O único modelo atualmente validado em hardware é o **ASUS TUF Gaming F15
FX507VV** (issue #1). O instalador recusa instalar o backend em outros modelos
(`asustuf-install-host` verifica `/sys/class/dmi/id/product_name`; a variável
experimental `ASUSTUF_ALLOW_UNSUPPORTED_MODEL=1` só libera a instalação de
desenvolvimento). O helper bloqueia escritas de hardware fora do FX507VV
(`model_supported: false`), o daemon bloqueia GameVisual e a UI exibe aviso.

A segurança do `pkexec` foi dividida em duas vias, detalhadas em
[`seguranca-pkexec.md`](seguranca-pkexec.md):

- **`asustuf-helper`** — coberto pela regra polkit sem senha para `wheel`:
  leitura/status e operações rotineiras/reversíveis; recusa comandos
  administrativos quando chamado via `pkexec` (`PKEXEC_UID`).
- **`asustuf-admin`** — binário root-owned fora da regra polkit, exige
  autenticação no primeiro comando administrativo do login e então mantém um
  daemon root de sessão isolado (socket `0600` do UID + `SO_PEERCRED`,
  allowlist estrita de comandos/argumentos, hardening systemd, `BindsTo` no
  `user@UID.service`, até 8 h/logout) para os comandos da UI funcionarem sem
  senha no dia a dia. `keyboard-rgb --persist` e comandos fora da allowlist
  exigem autenticação individual. O `mux_switch` tem defesa em profundidade e
  só roda com autorização explícita ou modo Otimizado já habilitado.
- **Fallback de MUX:** depois de qualquer comando que possa trocar o painel
  (`gpu-mode set`, `gpu-mode auto-mux`, `mux switch`), o backend consulta
  `kscreen-doctor -o` como usuário; se o KWin ficar sem saída ativa, reverte
  automaticamente para o MUX anterior (iGPU por padrão) e devolve `ok: false`,
  `rolled_back: true`, `rollback_target` e `display_recovered`, evitando tela
  preta. Detalhes e allowlist em [`seguranca-pkexec.md`](seguranca-pkexec.md).
- O instalador de dependências (`asusctl` via pacman em ASUS FX507VV, Easy
  Effects + presets via Flathub) só roda após confirmação explícita na UI; o
  `modern-standby enable` recusa sobrescrever arquivos de terceiros e faz backup
  dos gerenciados em `/var/lib/asustuf/backups/modern-standby/`.

**Pesquisa multi-modelo concluída:** os dados públicos de TUF (**28 modelos/
famílias**) e ROG (**45 modelos/famílias**) lançados a partir de 2021, incluindo
diferenças de MUX/Optimus, perfis de desempenho, atributos `asus-armoury`, fan
curves, RGB, tela e riscos Linux, estão consolidados em
[`docs/pesquisa-multimodelo/`](pesquisa-multimodelo/), com o modelo de
referência FX507VV e os gates de capacidade necessários para evitar chamadas
incorretas de hardware.

**Planejado (ainda não implementado):** suporte a outros modelos TUF/ROG e ao
**Acer Nitro V15**/outros fabricantes exigirá perfis de capacidade + um
substituto/abstração do `asusctl`/`asusd` (perfis de energia, ventoinhas,
limites de CPU/GPU e RGB por fabricante), além de adaptar driver/MUX e
detecção de hardware. Até que essa camada exista, o software deve ser tratado
como **somente FX507VV**. Pendência registrada em
[checklist-implementacao.md](checklist-implementacao.md).
