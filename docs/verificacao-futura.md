# Verificação futura — Armoury recriado / TUF Control

Anotado em 2026-12-28 para revisarmos quando houver mais tempo. Complementa a
lista do driver em `driver/docs/verificacao-futura.md` (commit `d5558c1`).

## Estética — requisito explícito do usuário

A UI do Armoury recriado deve ter **estética extremamente próxima ao Armoury
Crate original** (não apenas funcional). Antes de considerar a etapa visual
pronta, revisar lado a lado com as telas/referências do Armoury Crate:

- layout/densidade, cards, agrupamento de informações, navegação lateral,
  hierarquia de títulos, ícones, paleta/acentos, tipografia, raios/cantos,
  bordas/sombras e espaçamentos muito próximos às referências;
- páginas GPU/MUX, Sistema/Energia, Bateria (Eco/Política), GameVisual, Aura,
  Áudio/Easy Effects e Atualizações com acabamento consistente e polido, sem
  aparência de protótipo ou componentes genéricos;
- conferir em 2560×1440 @ 1.2x (e resolução menor) sem cortes, sobreposições,
  textos truncados ou quebras de layout;
- só encerrar após revisão visual do usuário (comparação lado a lado).

## Hardware/software pendente de validação

1. **Eco no boot novo (`eco enable/disable`)** — validar em hardware com root:
   unit `asustuf-eco-profile.service` aplicando Quiet+EPP `power` (bateria) ou
   Performance+EPP `balance_performance` (AC) antes do cardwired/display
   manager (dGPU ainda em D0); patch opt-in de `/etc/asusd/asusd.ron`
   (`change_platform_profile_on_ac/on_battery=false`,
   `dc_profile_tunings.Quiet.enabled=false`); `eco status` com
   `asusd_guard.ok=true`; `eco disable` restaurando ron/unit e reiniciando o
   asusd. Ver `/var/log/asustuf-eco/eco-boot.log`.
2. **Política/Quiet em D3cold** — após o boot Eco em bateria:
   `policy --execute` já em Quiet/Integrated deve ser early-return (0 wake e 0
   `NVRM nvAssert`); com perfil diferente em D3cold deve retornar
   `skipped=d3cold_preservado` sem acordar; troca explícita de perfil em D3cold
   ainda acorda ~22 s (limitação ACPI/firmware), porém sem NVRM assert nem
   writes de atributos. Rodar o `./bin/asustuf-quiet-wake-test` atualizado
   (setup+reboot e verificação) e arquivar o relatório em `results/`.
3. **Teste final / battery-test** — reexecutar após o Eco novo; consumo com
   D3cold em todas as amostras, política sem wake quando o perfil já sobe
   Quiet; reavaliar `known_issue.politica_quiet_wake` e
   `_wait_d3cold_stable`.
4. **Política automática AC↔bateria** — validar `policy auto enable/disable`
   reais como root; confirmar que a guarda D3cold adia a troca de perfil em Eco
   e que a ida/volta de carregador não acorda a dGPU inesperadamente (cardwire
   hybrid/integrated + perfil de boot).
5. **Driver `asus-tuf-control`** — o submódulo `driver/` agora aponta para
   `d5558c1`: inclui hook de suspensão `asustuf-mux-suspend-guard` (Xid 31/154),
   **sem limite de trocas** (teste de estresse 20 ciclos/40 trocas no mesmo boot
   com 0 `Xid 13`, KWin preservado; evidência em
   `driver/data/linux/stress-20261229-023639-20ciclos.md`) e udev `change` único
   após `connected` (mitigação Xid 13). `/run/asustuf-mux/live-switch.state`
   guarda apenas contador/telemetria; o guard de suspensão bloqueia somente
   painel no MUX dGPU ou Xid/UVM fatal no dmesg (validado suspender após 42
   trocas com painel na iGPU: 0 Xid, ~34 s, RTC+1). Falta validar o bloqueio
   real com painel no MUX dGPU e o fallback WMI / `makepkg`/DKMS real.
6. **Testes estáticos** — manter `asustuf-final-test --static` e self-tests
   passando após as mudanças do outro agente.

## Verificado em 2026-12-29 (sem reboot, com sudo temporário)

- **Stress MUX ao vivo (20 ciclos / 40 trocas no mesmo boot): PASSOU** — 0 `NVRM: Xid` (0 Xid 13/31/154), KWin PID 2060 preservado, painel sempre válido, brilho por modo mantido (~11%); `nvidia-smi display_active` ocasionalmente defasado logo após a volta. O limite de trocas foi removido do driver (`a7fd2ad`). Evidência: `driver/data/linux/stress-20261229-023639-20ciclos.md`.

- **Build completo:** `bin/asustuf-build-all` OK (ferramentas C, daemon/helper
  Rust release, UI Qt6/QML+Kirigami). `make -C driver/kernel` OK no kernel
  `7.4.0-3-cachyos`; `modinfo` confirma `allow_switch` e vermagic.
- **Testes estáticos/self-tests:** `cargo test` 7/7; self-tests de
  `asustuf-brightness` (11), `eco-boot` (13), `battery-test` (8),
  `night-lab` (31), `quiet-wake-test` (10), `final-hardware-test` (30),
  `final-test` (22), `policy-daemon` (22); `final-test --static` 21 PASS.
- **Preflight read-only (root):** PASS no driver atualizado (`d5558c1`),
  `muxDisplayMask=0x00000800`, display eDP `DYNAMIC(switchable)`,
  `muxStatus=0x11` (INTEGRATED_GPU), módulo descarregado ao final.
- **Guard de suspensão (driver):** testado com estado temporário: bloqueia
  (`rc=1`) com `/run/asustuf-mux/live-switch.state` e permite (`rc=0`) sem ele;
  hook instalado pelo `PKGBUILD` (instalação real ainda pendente de teste em
  hardware/pacote).
- **Suspensão após ciclos (uso real): PASSOU** — após 42 trocas no mesmo boot, painel na iGPU, AC, cardwired Hybrid e apps abertos: `rtcwake -m no -s 30` + `systemctl suspend` (logind) retornou em ~34 s com RTC IRQ+1, **0 `NVRM: Xid`**, KWin 2060/painel/brilho preservados. O bloqueio de suspensão após qualquer MUX era escopo largo demais; guard refinado para bloquear somente painel no MUX dGPU ou Xid/UVM fatal no dmesg (`driver/data/linux/suspend-after-mux-20261229-024724.md`).
- **Eco no boot (root, sem reboot):** `asustuf-helper eco enable` real aplicou
  patch em `/etc/asusd/asusd.ron` (reload inotify confirmado no journal:
  `asusd.ron updated externally`), criou/habilitou
  `asustuf-eco-profile.service` e drop-ins; `eco status` mostrou
  `fully_applied=true` e `asusd_guard.ok=true`; `eco apply-boot-profile`
  executou (na ocasião com carregador conectado: aplicou `performance` +
  EPP `balance_performance` em 16 CPUs); `eco disable` removeu estado/unit/
  drop-ins, restaurou `cardwired` disabled/inactive, `eco status` voltou a
  `enabled=false`. Estado basal restaurado manualmente após o teste: bytes de
  `/etc/asusd/asusd.ron` iguais ao backup (sha256 `2e6943bf…`), perfil
  `balanced`, EPP `balance_power`, atributos `80/25/40/70/1`, `nvidia-powerd`
  ativo.
- **Ainda não validado (fica para o teste de uso real/reboot):** boot Eco real
  com `asustuf-eco-profile.service` antes do cardwired/display manager;
  `policy --execute` em D3cold (early-return/`d3cold_preservado` sem wake e sem
  NVRM assert); troca explícita Quiet sem assert; MUX ao vivo com udev único
  (Xid 13) — 20 ciclos/40 trocas validados; suspensão após MUX com painel na
  iGPU validada (0 Xid, 34 s, RTC+1); bloqueio com painel no MUX dGPU/Xid ainda
  a validar; fallback WMI; revisão visual da UI contra o Armoury Crate (a
  estética atual ainda não está suficientemente próxima).


## Redesign aplicado (2026-12-29, modelo alternativo `gpt-6-luna`)

- **Descrição do Armoury Crate:** como o `claude-haiku-5-5` estava
  indisponível neste workspace, o usuário autorizou o modelo alternativo
  `gpt-6-luna`; o subagente documentou telas, organização, ícones/imagens,
  paleta, UX e checklist em `docs/design-armoury-gpt-6-luna.md`.
- **UI refeita com base no documento:** `ui/qml/` reorganizada em tema escuro
  com acento vermelho, componentes `Card`, `AppButton`, `Pill`, `MetricRow`,
  `ModeTile` e `ColorPreview`; navegação lateral com Visão geral, GPU e MUX,
  Desempenho, GameVisual, Áudio, Bateria, Sistema, Atualizações e seção
  **EXIBIÇÃO** com **Tela e brilho**. Dados técnicos crus continuam só em
  **Avançado** (Sistema, recolhido por padrão).
- **Brilho movido:** removido da página Bateria e da Visão geral; fica no hub
  secundário **Tela e brilho** (slider customizado acessível, botões ±10%,
  lembrado por modo de GPU). Bateria mantém apenas um atalho para o hub.
- **Validação visual:** build da UI OK; 9 páginas renderizadas offscreen em
  1440×900 sem avisos QML, com dados reais do daemon; 6 capturas atualizadas em
  `docs/img/` (Visão geral, GPU e MUX, Desempenho, GameVisual, Áudio e Tela e
  brilho) e linkadas no README. Falta a revisão visual do usuário lado a lado
  com o Armoury Crate e o teste das interações em uso real.

## Atualizações de integração/UI/Flatpak (2026-12-29)

- Daemon sincroniza cardwire (sem erro cru quando parado), asusctl/asusd/EPD/
  fan curves e Easy Effects (runtime/bypass/presets ativos em paralelo).
- UI redesenhada no estilo Armoury Crate (paleta vermelho/preto, cartões
  angulares, página GPU e MUX com Ultimate/Standard/Eco, textos simplificados);
  dados técnicos crus ficam ocultos na seção Avançado da página Sistema.
- Flatpak preparado: `io.github.Turie_hermano.TufControl.yml` +
  `flatpak/` (desktop/metainfo/ícone/README). **Falta testar o build real**:
  instalar `flatpak-builder` e `org.kde.Sdk//6.11`, gerar o bundle e validar
  no sandbox a comunicação com o daemon do host, o `flatpak-spawn --host
  pkexec` do helper e a abertura de logs; host precisa do backend/driver
  instalados. Testar também a UI em uso real (clicar modos GPU, áudio, perfis e
  confirmar que o estado externo alterado via cardwire/asusctl/easyeffects
  aparece sincronizado em até ~12 s).

## Rodada 2 de UI/recursos (2026-12-29, pós-`86fd69a`)

- **Navegação:** sidebar passou a Início / Dispositivos → Notebook FX507VV /
  Exibição / Energia / Utilidades; a página do notebook tem abas Configuração
  do sistema, Memória, Desempenho da GPU, Iluminação, Áudio e Monitor de
  recursos (baseadas nos prints originais 02–08).
- **Recursos novos:** núcleos P/E, touchpad (KWin D-Bus), suspensão assistida
  (systemd), sincronização de energia (policy auto), 60 Hz no Eco, memória
  (processos/SIGTERM), processos da GPU, RGB do teclado (sysfs), monitor de
  recursos e Modo manual no Início (atributos de energia/temperatura via
  asusctl).
- **Validações reais reversíveis executadas:** CPU cores 6/4 → 4/2 → 6/4;
  touchpad off/on; display 165 → 60 → 165 Hz; modern-standby enable/disable
  (drop-ins + reload logind, limpos); power-sync enable/disable (unit
  removida); eco-refresh enable/disable; Modo manual 45/75/20/82 → restaurado
  40/70/25/80; RGB estático âmbar brilho 2 → brilho 0.
- **Testes:** `asustuf-build-all` OK; `cargo test` 17/17; `asustuf-final-test
  --static` 21 PASS; 10 capturas offscreen sem avisos QML (com ícones
  genéricos em `docs/img/` e com ícones originais locais ignorados em
  `docs/img-original-preview/`).
- **Pendências desta rodada:** teste real de hibernação/retomada; transição
  Eco completa com MUX/cardwire + 60 Hz; troca do atalho da Tecla AC (KWin/
  KGlobalAccel); `apply-saved` do RGB no boot; logs/exportação no Monitor;
  testes de UI com daemon parado e cliques reais; coleta Windows fase 2
  (`PEDIDO-COLETA-WINDOWS-DADOS.md`); build real do Flatpak (`flatpak-builder`
  + SDK ausentes); troca de perfil feita fora do helper (`asusctl` direto) não
  dispara a reaplicação do manual do modo destino.

## Rodada 3 (2026-12-29): curvas de ventoinha no Modo manual, polkit e Flatpak

- **Modo manual por modo + curvas de ventoinha:** estado v2 por perfil em
  `/var/lib/asustuf/manual-mode.json`; cada modo (Silencioso/Equilibrado/
  Desempenho) tem seu próprio manual, com PL1/PL2/Dynamic Boost/Temp. alvo e
  par de curvas CPU/GPU de 8 pontos (diálogo com abas Energia/Ventoinha CPU/
  Ventoinha GPU, gráfico e controles). Trocar de modo mostra o manual daquele
  modo (desativado se não foi ativado); voltar a um modo com manual ativo
  reaplica valores/curvas e pausa o tuning do asusd; restaurar devolve attrs e
  curvas cruas anteriores. Testado em hardware: Quiet manual 35/65/25/80,
  ida para Balanced (manual off + defaults 40/70/25/80 + tuning on), volta
  para Quiet (manual reaplicado + tuning off), reset com curvas originais
  exatas e reaplicação.
- **Helper sem senha:** `sudo ./bin/asustuf-install-host` instala backend
  root-owned em `/usr/local/lib/asustuf-armoury` + regra
  `/usr/share/polkit-1/rules.d/50-asustuf-helper.rules` (somente helper
  instalado, usuários locais ativos do grupo `wheel`). Backend chama
  `pkexec <helper>` direto; testado sem autenticação em ~0,07 s.
- **Flatpak:** manifesto revisado (skip de `ui/qml/icons-original/` e fontes
  não usadas), chamada do helper corrigida para casar com a regra polkit,
  README atualizado com instalação do host, dependências e pendências. Ainda
  falta o build real (sem `flatpak-builder`/SDK neste ambiente).

## Rodada 4 (2026-12-29): página Aparência (fundo, texto e detalhes)

- **Nova página Utilidades → Aparência:** troca de fundo, texto e detalhes com
  paleta derivada automaticamente (`ui/theme.h`/`ui/theme.cpp`), 6 paletas
  prontas, cores sugeridas e seletor visual reutilizável
  (`ui/qml/ColorWheelPicker.qml`) com círculo de cores + barra de brilho, sem
  exigir código hexadecimal (mostra o hex só como leitura; grava ao soltar).
  O mesmo seletor foi aplicado à cor do RGB do teclado em Notebook →
  Iluminação (substituindo o campo hex), com o brilho do teclado 0–3 separado.
  Persistência em `~/.config/asustuf/asustuf-control.conf` (`[appearance]`).
  Tema padrão continua sendo o escuro âmbar original (valores derivados
  idênticos aos anteriores, conferido por teste unitário); Restaurar padrão
  volta a ele.
- **Toda a UI passou a usar tokens de tema** (QML e Canvas com repaint em
  `theme.changed`); em tema personalizado os ícones simbólicos do KDE (que
  seguem a cor escolhida) substituem os SVGs originais locais. Tema claro
  "Papel" e escuro "Meia-noite" validados visualmente offscreen, sem avisos
  QML, junto com as 8 páginas, o diálogo manual (3 abas) e Iluminação
  (Estático) com o seletor circular.
- **Validação:** Theme testado (defaults exatos, derivação, preview/commit,
  recarga e reset); `build-all` OK; `install-host` sincronizado (agora copia
  `ui/theme.cpp`/`theme.h`); `cargo test` 17/17; `asustuf-final-test --static`
  22 PASS; capturas genéricas novas em `docs/img/tuf-control-aparencia*.png`.
- **Pendências:** teste real de cliques/arrasto na janela Wayland (validado
  por lógica + screenshots offscreen e teste unitário do Theme); página
  Definições com página inicial escolhida; demais itens da rodada anterior
  seguem em aberto.


## Rodada 5 (2026-12-29): ajustes de layout, abas e textos

- **Início responsivo:** o cartão "Modo de operação" acompanha a altura da
  janela e fica fixo no rodapé da tela (testado offscreen em 1440×900 e
  1440×720); removido o indicador "Serviço conectado" da barra lateral.
- **Definições do sistema:** as 6 abas dividem a barra em largura igual (com
  ajuste automático de fonte em janelas estreitas), mais altura e texto com
  espaçamento superior; cards de Configuração do sistema em linhas 3 + 2
  equilibradas; Suspensão assistida com descrição curta e "Sobre a suspensão
  assistida" compacto (cabe em 1440×900); aba Desempenho da GPU com
  explicações textuais por modo (Ultimate/Standard/Eco/Otimizado) no lugar dos
  diagramas Tela–Intel–RTX e cartão "Painel atual" textual.
- **Textos:** removidos "ao vivo" e jargões de depuração, colunas PID e
  menções a SIGTERM; textos de Monitor e suspensão simplificados.
- **Validação:** screenshots offscreen sem avisos QML das 8 páginas/abas e dos
  tamanhos 1440×900, 1440×720 e 1120×720; `asustuf-build-all` OK.


## Rodada 6 (2026-12-30): modos de GPU separados, Otimizado com auto-MUX e sliders na iluminação

- **Separação dos modos:** `gpu-mode` no helper e flags exclusivas na UI corrigem
  o bug em que Otimizado e Standard apareciam "EM USO" ao mesmo tempo. Standard
  mantém a iGPU conduzindo a tela o tempo todo; Eco bloqueia a dGPU; Ultimate
  liga o painel direto na dGPU; Otimizado é a política automática (Eco na
  bateria, base Standard na tomada) e agora conta com vigia de uso de GPU no
  daemon: uso sustentado (≥15% ou ≥600 MiB com ≥3%) move o MUX para a dGPU e,
  após ociosidade (4 amostras), devolve para a iGPU; falhas entram em cooldown
  de 60s. Pesquisa em fóruns/DeepSeek confirma que o Otimizado oficial da ASUS
  é Eco na bateria + Standard na tomada e que auto-MUX por jogo é semelhante ao
  Advanced Optimus; no Linux a troca ao vivo é experimental (MUX já validado
  neste FX507VV, mas suspender com painel na dGPU segue proibido).
- **Helper/daemon:** `gpu-mode status|set|auto-mux`; plano AC agora inclui
  `mux_switch igpu` quando o painel estava na dGPU; `root_dir()` passou a
  preferir a raiz derivada do executável (evita helper instalado usar o checkout
  pelo diretório atual). Testes: `policy-daemon --self-test` 35 PASS; transição
  real reversível `gpu-mode set standard` (desligou a política, modo Standard) e
  reativação da política (modo Otimizado, perfil preservado em Balanced).
- **Iluminação:** `StepSlider.qml` com linha de pontos e nomes abaixo para Tempo
  (Lento/Médio/Rápido) e Brilho do teclado (Off/Baixo/Médio/Alto).
- **Pendências:** testar em jogo real a troca automática do MUX (entrada e
  saída) e o retorno na suspensão; afinar limiares se necessário
  (`--game-util-pct`, `--game-mem-mb`); capturas/README/software atualizados.


## Rodada 7 (2026-12-30): detector de jogos no modo Otimizado

- **Novo detector `bin/asustuf-game-detect`:** lê `/proc` e fontes dos
  usuários; detecta Hytale (`HytaleClient`, não o launcher), Steam/Proton
  (`reaper SteamLaunch AppId=...`, `SteamAppId`/`SteamGameId`/
  `STEAM_COMPAT_DATA_PATH`, `compatdata/<appid>/pfx`, appmanifest/bibliotecas;
  DMC5 601150), Lutris (`pga.db` + `~/.config/lutris/games/*.yml` exe/prefixo +
  `LUTRIS_GAME_UUID`; NFS Carbon/Most Wanted/U2), nativos/AppImage com
  `.desktop Categories=Game` (emuladores ignorados), recompilados conhecidos
  (SoH/`soh`/`soh.elf`, 2Ship/`2s2h.elf`, Zelda64 Recompiled, SM64, DK64,
  Star Fox 64, Perfect Dark, re3/reVC/reLCS, OpenGOAL; Flatpaks
  `com.shipofharkinian.soh`/`.twoship`) e RecompLauncher
  (`RECOMPLAUNCHER`/`RECOMPLAUNCHER_DATA`). Launchers/steamwebhelper/
  pressure-vessel/serviços Wine/emuladores não contam.
- **Integração:** vigia do `asustuf-policy-daemon` combina detector (prioridade,
  troca na 1ª amostra, mantém painel na RTX enquanto o jogo existe, volta após
  4 amostras sem jogo/uso) com fallback de uso de GPU para jogos desconhecidos;
  cache de 30 s para configs (~20 ms/consulta). `install-host` instala o
  symlink `/usr/local/bin/asustuf-game-detect`.
- **Pesquisa (agente DeepSeek + fontes):** Lutris `LUTRIS_GAME_UUID`; Steam
  `reaper SteamLaunch AppId=`; Proton `wine64-preloader`/prefixo e helpers;
  Hytale launcher vs cliente; RecompLauncher/Flatpaks SoH/2Ship; riscos de
  `.desktop Categories=Game` e Wayland sem API global de janelas.
- **Validação:** `asustuf-game-detect --self-test` 13 PASS (inclui DMC5 via
  `wine64-preloader`, `reaper`, Hytale, Lutris, recompilados, RecompLauncher,
  flatpaks, launchers/emuladores ignorados); `policy-daemon --self-test` 41
  PASS; teste com processos sintéticos reais no `/proc` detectou os cenários e
  voltou a "nenhum jogo" após encerrar; `final-test --static` 22 PASS;
  `cargo test` 17/17; sem avisos QML.
- **Pendências:** abrir Hytale/DMC5/Lutris de verdade e conferir nos logs do
  `asustuf-policy.service` (`jogo detectado [...]`) a troca e o retorno do MUX;
  afinar limiares de fallback se necessário; recompilados sem `.desktop` fora
  das assinaturas conhecidas ainda dependem do fallback de GPU.


## Rodada 8 (2026-12-30): detector movido para a aba Jogos (sem serviço em segundo plano)

- **Arquitetura:** `asustuf-policy-daemon` voltou a fazer apenas a política
  AC↔bateria (sem leitura de `/proc`, `nvidia-smi` ou auto-MUX). O detector
  `asustuf-game-detect` roda sob demanda na nova página **JOGOS → Jogos** da
  barra lateral: lista jogos instalados, o usuário adiciona/remove (ou adiciona
  um executável manualmente) e a lista persiste em
  `~/.config/asustuf/armoury/games.json` via `asustufd`
  (`GetInstalledGames`/`GetAddedGames`/`SaveAddedGames`/`DetectAddedGames`).
- **Automação:** com modo Otimizado ativo, TUF Control aberto e na tomada, a UI
  consulta a cada 5 s apenas os jogos adicionados e chama `gpu-mode auto-mux
  dgpu/igpu`; sem jogos adicionados ou na bateria o timer não chama o detector.
  A volta para iGPU espera 2 verificações sem jogo.
- **Detector:** novos modos `--installed` e `--added --config`; lista real
  encontrou 5 jogos instalados (DMC5/Steam Proton, Hytale, NFS Carbon, Most
  Wanted e Underground 2/Lutris); confirmação de Hytale/cliente vs launcher,
  Proton via reaper/SteamAppId/compatdata, Lutris, desktop, recompilados,
  RecompLauncher e exclusão de emuladores/launchers.
- **Testes:** `game-detect --self-test` 16 PASS; `policy-daemon --self-test`
  22 PASS; `final-test --static` 22 PASS; `cargo test` 17/17; D-Bus de jogos
  testado (salvar 2, detectar 0, limpar); página Jogos capturada sem avisos QML.
- **Trade-off documentado:** a troca automática pelos jogos adicionados só
  ocorre com o TUF Control aberto (não há serviço de detecção em segundo
  plano); na bateria o Otimizado segue como Eco. Validar em jogo real (Hytale e
  DMC5) a troca/retorno do MUX pela UI.


## Rodada 9 (2026-12-30): suporte a jogos da Heroic no verificador

- **Instalados:** o detector lê a configuração do Heroic Flatpak/nativo
  (`legendaryConfig/legendary/installed.json`, `GamesConfig/<app>.json` com
  `winePrefix`, além de GOG/Amazon/sideload). Na máquina apareceram **Horizon
  Chase Turbo** e **Sonic Mania** (Epic/legendary); a lista da aba Jogos subiu
  para 7 jogos (DMC5, Hytale, NFS Carbon/Most Wanted/U2, Heroic 2).
- **Execução:** reconhece processos por `HEROIC_APP_NAME`/`HEROIC_GAME_APP_NAME`/
  `HEROIC_GAME_TITLE`/`HEROIC_GAME_PREFIX`, `WINEPREFIX`/prefixo do
  `GamesConfig`, caminho de instalação ou nome do executável
  (`HorizonChase.exe`, `SonicMania.exe`), ignorando o launcher `heroic`/helpers
  e serviços Wine. Funciona com o fluxo de "jogos adicionados" na aba Jogos.
- **Testes:** `asustuf-game-detect --self-test` 18 PASS (Heroic instalado,
  detecção por env/prefixo e launcher ignorado); `policy-daemon --self-test`
  22 PASS; `final-test --static` 22 PASS; `cargo test` 17/17; captura da aba
  Jogos atualizada sem avisos QML; backend/scripts reinstalados.


## Rodada 10 (2026-12-30): ícones dos jogos ao lado do nome

- **Detector:** campo `icon` nos instalados — Steam (`librarycache/<appid>/library_600x900.jpg`),
  Heroic (`icons/<app>.jpg`), Lutris (`coverart/<slug>.jpg`/banners), Flatpak
  (Hytale 256×256) e `Icon=` do `.desktop`; fallback vazio quando não há arte
  local (Need For Speed Underground 2).
- **UI:** `GameIcon.qml` 42×42 com `PreserveAspectCrop` e ícone genérico de
  fallback, aplicado em **Meus jogos** e **Jogos instalados**; `icon` persistido
  no `games.json` e mesclado da lista instalada para adicionados antigos.
- **Validação:** `asustuf-game-detect --self-test` 19 PASS; D-Bus
  `SaveAddedGames`/`GetAddedGames` preservaram o caminho do ícone; captura da
  aba Jogos mostrando os 7 jogos com ícones (6 com arte local + fallback no U2);
  `final-test --static` 22 PASS; `cargo test` 17/17; sem avisos QML.


## Rodada 11 (2026-12-30): build Flatpak real, ícones no sandbox e release v0.2

- **Build real:** instalados `flatpak-builder` 1.4.12 e `org.kde.Sdk//6.11`;
  o SDK KDE 6.11 fornece `qmake` (Qt 6.11.3) e não `qmake6`, então o manifesto
  passou a usar `qmake`. Gerados repo e bundle
  `io.github.Turie_hermano.TufControl.flatpak` (instalável de arquivo único),
  instalado com `flatpak install --user` e executado offscreen com captura de
  tela dentro do sandbox.
- **Ícones no Flatpak:** caminhos do host (`~/.local/share/Steam`,
  `~/.var/app/com.heroicgameslauncher.hgl`, Lutris, Flatpak export) não são
  acessíveis ao sandbox; o daemon agora embute o ícone como `data:` URI
  (base64, limite 4 MB) em `GetInstalledGames`/`GetAddedGames` e devolve o
  caminho em `icon_path`, usado pela UI ao salvar no `games.json` (o arquivo
  continua guardando só o caminho, não base64). Captura no Flatpak confirmou
  os 7 jogos com ícones.
- **Testes:** `cargo test` 18/18 (novo teste base64/data URI); D-Bus
  SaveAddedGames/GetAddedGames com data URI; bundle instalado e executado;
  `asustuf-game-detect --self-test` 19 PASS; `asustuf-policy-daemon --self-test`
  22 PASS; `asustuf-final-test --static` 22 PASS.
- **Release:** versão 0.2.0 (metainfo/PKGBUILD/Cargo), tag `v0.2` e release no
  GitHub com o asset `io.github.Turie_hermano.TufControl.flatpak` + `SHA256SUMS`.


## Rodada 12 (2026-12-30): nomes de gerenciamento de energia no Modo manual

- A aba **Energia** do Modo manual já gravava os quatro atributos corretos,
  mas usava rótulos abreviados (PL1, PL2, Dynamic Boost, Temp. alvo). Passou a
  exibir **Limite de sustentação de energia da CPU** (PL1/SPL), **Limite de
  turbo da CPU** (PL2/SPPT), **Incremento de força da GPU** (Dynamic Boost) e
  **Limite de temperatura da GPU** (Thermal Target), com sigla/atributo técnico
  como legenda e unidade (W/°C) no valor. `Stepper.qml` ganhou `hint`, `unit` e
  `labelWidth`; faixas e chamadas `asusctl armoury set` permanecem iguais.
- Captura `docs/img/tuf-control-modo-manual-energia.png` regenerada sem avisos
  QML.


## Rodada 13 (2026-12-30): ícones 35% maiores na seleção de modos do Início

- `ui/qml/ProfileOption.qml` (caixas Silencioso/Equilibrado/Desempenho da faixa
  **Modo de operação** na Visão geral) teve o ícone aumentado de 24×24 para
  32×32 px (~35%), sem alterar o tamanho das caixas nem o seletor.
- Captura `docs/img/tuf-control-visao-geral.png` regenerada sem avisos QML.


## Rodada 14 (2026-12-30): teste de instalação limpa com Flatpak e backend incluído

- **Backup:** estado anterior completo salvo em
  `/home/turie/Backups/asustuf-armoury-backup-20261230-020714/` (tar.gz de
  `/usr/local` backend/wrappers, polkit, units, `/etc/asustuf-policy-auto.json`,
  `/var/lib/asustuf*`, configs/cache do usuário e dados do Flatpak, metadados e
  `RESTORE.sh`).
- **Problema encontrado:** o Flatpak levava somente a UI; removendo o backend
  do host o aplicativo não funcionava. O manifesto passou a incluir o backend
  do software (daemon/helper compilados, `bin/`, `driver/`, `packaging/`,
  `systemd/`, `tools/`, `docs/`, GameVisual, `drm-lut`/`mk-icc`) e o
  `Backend` ganhou `installHostBackend()`: localiza a implantação do Flatpak no
  host, executa o instalador do pacote via `flatpak-spawn --host pkexec`,
  instala root-owned em `/usr/local/lib/asustuf-armoury` e inicia
  `asustufd.service`. A barra de erro da UI mostra o botão **Instalar backend
  no sistema**; CLI equivalente: `flatpak run io.github.Turie_hermano.TufControl
  --install-host`.
- **Segundo problema encontrado:** após a instalação limpa, os self-tests
  executados do backend root-owned falhavam ao tentar criar `__pycache__` em
  `/usr/local/lib/asustuf-armoury/bin` (`policy-daemon` 21/22 e
  `final-test --static` 17/22). Corrigido usando `PYTHONPYCACHEPREFIX` em
  diretório temporário em todos os `py_compile` de self-test (e no
  `build-all`); backend instalado passou a 22/22 e 22/22.
- **Validação do teste limpo:** remoção total de backend, wrappers, regra
  polkit, units, `/var/lib/asustuf*`, configs/cache e Flatpak; instalação
  apenas do bundle; UI abriu com aviso e botão; `--install-host` instalou o
  backend e iniciou `asustufd.service`; helper via pkexec sem regra temporária,
  D-Bus, 7 jogos com ícones, 9 páginas + Modo manual sem avisos QML; bundle
  gerado com `--runtime-repo=https://dl.flathub.org/repo/flathub.flatpakrepo`.
- **Release:** versão 0.3.0 (Cargo/PKGBUILD/metainfo), tag `v0.3` e release
  GitHub com bundle + `SHA256SUMS`.


## Rodada 15 (2026-12-30): dependências no Flatpak — asusctl, Easy Effects e efeitos

- **Instalador root:** `asustuf-install-host` (chamado pelo botão/`--install-host`)
  detecta fabricante ASUS via DMI e instala `asusctl` via
  `pacman -S --needed --noconfirm asusctl` (que inclui `asusd`) se faltar,
  iniciando `asusd.service`; em hardware não-ASUS não instala e emite aviso
  (suporte atual somente ASUS). Também copia `audio/` e `asustuf-install-audio`
  para o backend instalado.
- **Easy Effects + efeitos:** novos presets versionados em `audio/easyeffects/`
  (saída `Dolby-Balanced/Detailed/Warm` + `Nothing`, microfone
  `Mic-Noise-Cancellation`/`Mic-RNNoise`/`Nothing`, `.irs` e autoload). O
  script `bin/asustuf-install-audio` instala `com.github.wwmm.easyeffects` pelo
  Flathub se faltar, copia os arquivos para
  `~/.var/app/com.github.wwmm.easyeffects/data/easyeffects/` com backup dos
  diferentes em `~/.config/asustuf/backups/easyeffects-<data>/` e inicia o
  serviço Easy Effects em `--service-mode` se parado.
- **UI/CLI:** `Backend::installAudioEffects()`, CLI `--install-audio` e botão
  **Instalar Easy Effects e efeitos** na aba Áudio quando o serviço não está
  disponível; `--install-host` executa backend root + áudio e agrega warnings.
- **Testes:** backup dos presets/dados do Easy Effects em
  `/home/turie/Backups/asustuf-easyeffects-backup-20261230-022011/`; Easy Effects
  desinstalado e dados removidos → `--install-audio` reinstalou 8.3.3 do
  Flathub, copiou 12 arquivos, iniciou o serviço; preset `Nothing.json`
  alterado foi restaurado com backup do antigo em
  `~/.config/asustuf/backups/easyeffects-20261230-022238/`; `--install-host`
  atualizou o backend 0.4.0 com `audio/` e `asustuf-install-audio`, daemon
  ativo, self-tests 19/22/22 e `cargo test` 18/18. `asusctl` já estava
  instalado nesta máquina (ramo “já instalado” validado; pacman confirmado);
- **Documentação de futuro:** README, `flatpak/README.md`, `docs/software.md` e
  checklist registram que o suporte é somente ASUS e que Acer Nitro V15/outros
  exigirão substituto/abstração do `asusctl` (perfis, ventoinhas, limites,
  RGB) e adaptação do driver/MUX.


## Rodada 16 (2026-12-30): correções de segurança da issue #1 e documentação

- **Gate de modelo:** `SUPPORTED_MODEL = "FX507VV"` em `daemon/src/lib.rs`;
  `asustuf-install-host` recusa modelos não validados (override experimental
  `ASUSTUF_ALLOW_UNSUPPORTED_MODEL=1`); helper bloqueia escritas de hardware
  fora do FX507VV; `ApplyGameVisual`/`RevertGameVisual` bloqueados; status expõe
  `system.model_supported`/`supported_model`; UI exibe faixa de aviso. Teste
  unitário novo em `cargo test` (19/19).
- **Separação helper seguro x admin:** `asustuf-helper` permanece na regra
  polkit (leitura/baixo risco); `asustuf-admin` root-owned fica fora da regra e
  exige autenticação (`pkexec`) para MUX, `gpu-mode set`, Eco, Modo manual,
  modern-standby, policy auto/execute, power-sync, cardwire e RGB `--persist`.
  O helper detecta chamadas via pkexec (`PKEXEC_UID`) e recusa comandos
  administrativos; `mux_switch` tem defesa adicional e só roda com autorização
  ou Otimizado já habilitado.
- **Backups/consentimento:** `modern-standby enable` recusa sobrescrever
  arquivos sem marcador e guarda backup em
  `/var/lib/asustuf/backups/modern-standby/`; a UI mostra diálogo de
  confirmação explícita antes de instalar backend/asusctl/Easy Effects/efeitos.
- **Validação:** `pkexec /usr/local/lib/asustuf-armoury/daemon/target/release/asustuf-helper
  eco enable --dry-run` retornou `requires_auth: true` (sem tocar hardware);
  `sudo .../asustuf-admin eco enable --dry-run` e `sudo .../asustuf-helper eco
  enable --dry-run` retornaram `ok: true, dry_run: true`; `asustuf-admin` não
  está na regra polkit; 9 páginas + Modo manual sem avisos QML; `final-test
  --static` 22 PASS; `policy-daemon` 22 PASS; `cargo test` 19/19.
- **Documentação:** novo `docs/seguranca-pkexec.md` + atualizações em README,
  `flatpak/README.md`, `docs/software.md`, `docs/checklist-implementacao.md` e
  `docs/pendencias-tecnicas.md`.
- **Pesquisa multi-modelo concluída:** dois agentes com
  `opencode/deepseek-v4.1-flash-free` (ROG 2021+ e TUF 2021+) entregaram
  `docs/pesquisa-multimodelo/tuf-2021+.md/.json` (28 modelos/famílias, 12
  gates, 47 fontes) e `rog-2021+.md/.json` (45 modelos/famílias, 20 checks,
  14 gates, 14 riscos), mais o índice `docs/pesquisa-multimodelo/README.md`.
  Os relatórios incluem os dados/checks do FX507VV e os gates para evitar
  chamadas incorretas de hardware; o suporte continua somente FX507VV.


## Rodada 17 (2026-12-30): sessão administrativa isolada e fallback automático de MUX

- **Sessão administrativa sem senha repetida:** o primeiro comando
  administrativo via `pkexec asustuf-admin` inicia o daemon root transiente
  `asustuf-admin-session-<uid>.service`; os próximos comandos da UI vão pelo
  socket `/run/asustuf-admin-<uid>.sock` (`0600`, dono UID/GID, checagem
  `SO_PEERCRED`) e não pedem senha. A sessão é limitada por
  `BindsTo=user@<uid>.service`, `RuntimeMaxSec=28800` e ociosidade de 8 h.
- **Isolamento/allowlist:** hardening systemd confirmado (`NoNewPrivileges`,
  `PrivateTmp`, `ProtectHome`, `ProtectSystem=strict` +
  `ReadWritePaths=/etc /var/lib /var/log /run`, `RestrictAddressFamilies=AF_UNIX
  AF_NETLINK`, `ProtectClock`, `RestrictRealtime`, `LockPersonality`,
  `RestrictSUIDSGID`, `SystemCallArchitectures=native`; `ProtectKernelLogs`
  removido porque o preflight do MUX precisa ler dmesg). Allowlist estrita de
  comandos/argumentos; `keyboard-rgb --persist` fica fora da sessão e exige
  autenticação individual (testado: cliente retorna `session_unavailable` e
  socket recusa o comando).
- **Fallback de MUX:** `Backend::runHelper` verifica `kscreen-doctor -o` após
  comandos que podem trocar o painel; se o KWin ficar sem saída ativa, reverte
  automaticamente para o MUX anterior e devolve `ok:false`, `rolled_back:true`,
  `rollback_target`, `display_recovered` e `display_check`.
- **Validação:** primeiro comando via pkexec abriu a sessão; segundo comando
  (`eco disable --dry-run`) passou pelo socket sem pkexec/regra temporária;
  `mux switch igpu` e `gpu-mode set standard` funcionaram pela sessão
  endurecida; troca real Ultimate→Standard validada no FX507VV (KWin reconheceu
  eDP-2/eDP-1); simulação de `There are no outputs` no `kscreen-doctor`
  produziu `rolled_back: true`, `display_recovered: true` e retorno a igpu;
  `cargo test` 19/19; `final-test --static` 22 PASS; `policy-daemon` 22 PASS.
