# asus-tuf-armoury

Projeto pessoal desenvolvido com assistência de IA, validado em hardware próprio.

**Armoury recriado / TUF Control** — central de controle Linux para o
**ASUS TUF Gaming F15 FX507VV** (Qt6/QML + Kirigami, daemon D-Bus em Rust,
helper privilegiado, GameVisual real, áudio, bateria/política, brilho por modo
do MUX, wake e atualizações).

Este repositório é o **software**. O driver de MUX ao vivo (módulo de kernel
`asustufmux` + preflight/status/switch + fallback WMI) vive no repositório
obrigatório **[asus-tuf-control](https://github.com/Turie-hermano/asus-tuf-control)**,
incluído aqui como submódulo em `driver/`.


## Capturas da interface

Capturas com ícones genéricos (sem assets proprietários; a pasta local `ui/qml/icons-original/` é ignorada pelo git).

| Visão geral | Definições do sistema (Notebook) |
|---|---|
| ![Visão geral](docs/img/tuf-control-visao-geral.png) | ![Definições do sistema](docs/img/tuf-control-notebook-config.png) |

| Desempenho da GPU | Iluminação do teclado |
|---|---|
| ![Desempenho da GPU](docs/img/tuf-control-notebook-gpu.png) | ![Iluminação](docs/img/tuf-control-notebook-iluminacao.png) |

| Memória | Áudio |
|---|---|
| ![Memória](docs/img/tuf-control-notebook-memoria.png) | ![Áudio](docs/img/tuf-control-notebook-audio.png) |

| Monitor de recursos | GameVisual |
|---|---|
| ![Monitor de recursos](docs/img/tuf-control-notebook-monitor.png) | ![GameVisual](docs/img/tuf-control-gamevisual.png) |

| Tela e brilho (tela secundária) | Bateria |
|---|---|
| ![Tela e brilho](docs/img/tuf-control-tela-brilho.png) | ![Bateria](docs/img/tuf-control-bateria.png) |

| Modo manual — energia | Modo manual — curvas de ventoinha |
|---|---|
| ![Modo manual — energia](docs/img/tuf-control-modo-manual-energia.png) | ![Modo manual — curvas](docs/img/tuf-control-modo-manual-curvas.png) |

| Aparência — tema padrão | Aparência — exemplo de tema personalizado |
|---|---|
| ![Aparência — tema padrão](docs/img/tuf-control-aparencia.png) | ![Aparência — tema Meia-noite](docs/img/tuf-control-aparencia-meia-noite.png) |

| Jogos — adicionar jogos ao modo Otimizado |
|---|
| ![Jogos](docs/img/tuf-control-jogos.png) |

## Dependência obrigatória: driver `asus-tuf-control`

- Submódulo git: `driver/` aponta para `asus-tuf-control` (branch
  `asus-tuf-fx507vv`).
- Resolução do driver no software (helper/daemon/testes): `ASUSTUF_DRIVER_ROOT`
  → `<repo>/driver` → `<repo>` (layout monorepo) → `/usr/local/lib/asustuf-control`
  (pacote) → `/usr/local/lib/asustuf`.
- O driver fornece `kernel/asustufmux.c`/`asustufmux.ko`, `bin/asustuf-mux-*`
  e a ABI validada `620.85.02`. Sem o driver, o software funciona em modo
  somente leitura para MUX (o restante — GameVisual, áudio, bateria, brilho —
  continua disponível).
- Para inicializar o clone com o driver:

```bash
git clone --recurse-submodules https://github.com/Turie-hermano/asus-tuf-armoury.git
# ou, se já clonou:
git submodule update --init --recursive
```

## Build e execução (desenvolvimento)

Requisitos: CachyOS/Arch com Qt6/QML + Kirigami, Rust/cargo, gcc, libdrm,
lcms2, `cardwire`, `asusctl`, `kscreen`, `power-profiles-daemon`, `flatpak`.
O driver precisa estar compilado/instalado para as funções de MUX
(`driver/` ou `asus-tuf-control`). No Flatpak, o próprio instalador instala
`asusctl` via `pacman` em hardware ASUS FX507VV e o Easy Effects (Flathub) com os
presets de áudio do projeto; `cardwire`, `kscreen`, `power-profiles-daemon`,
`qt6-tools`/`python`/`polkit`, `nvidia-smi` e o driver continuam vindo dos
pacotes do sistema.

> **Escopo atual (somente ASUS TUF FX507VV):** o TUF Control ainda depende de
> `asusctl`/`asusd` e o único modelo validado em hardware é o **FX507VV**. O
> instalador recusa outros modelos (issue #1) e o helper bloqueia operações de
> hardware fora dele para evitar chamadas incorretas (ex.: MUX/tela apagada em
> A16 FA607NUQ). O suporte futuro a outros TUF/ROG, **Acer Nitro V15** e demais
> fabricantes exigirá perfis de capacidade + substituto/abstração do `asusctl`
> (perfis de energia, ventoinhas, limites de CPU/GPU e RGB por fabricante). Ver
> [docs/seguranca-pkexec.md](docs/seguranca-pkexec.md),
> [docs/pesquisa-multimodelo/](docs/pesquisa-multimodelo/),
> [docs/checklist-implementacao.md](docs/checklist-implementacao.md) e
> [docs/software.md](docs/software.md).

```bash
./bin/asustuf-build-all      # ferramentas C + daemon/helper Rust + UI Qt6/QML
./bin/asustuf-control        # inicia daemon de sessão e abre o TUF Control
./bin/asustuf-final-test --static   # self-tests + checagens estáticas
./bin/asustuf-final-test --status   # últimos relatórios de hardware
./bin/asustuf-final-test --plan     # roteiro do teste final
./bin/asustuf-final-hardware-test --self-test  # valida o teste guiado AC+bateria
./bin/asustuf-final-hardware-test --plan       # roteiro A/B/C (tomada + bateria)
./bin/asustuf-final-hardware-test             # executa o teste final guiado (sudo/reboot)
./bin/asustuf-quiet-wake-test --self-test     # valida o teste direcionado do wake do Quiet
./bin/asustuf-quiet-wake-test                 # arma Eco/bateria (sudo/reboot); após o login roda de novo
```

## Instalação no sistema (helper sem pedir senha a cada ação)

O backend privilegiado é instalado como cópias **root-owned** em
`/usr/local/lib/asustuf-armoury`; uma regra polkit permite ao helper instalado
rodar via `pkexec` sem autenticação para usuários locais ativos do grupo
`wheel`. O caminho em checkout gravável pelo usuário **não** é liberado por
segurança.

```bash
./bin/asustuf-build-all
sudo ./bin/asustuf-install-host   # instala helper/daemon/scripts + regra polkit (+ unit do daemon)
```

Depois de alterar o backend/scripts, repita `build-all` + `install-host` para
atualizar as cópias instaladas. A regra fica em
`/usr/share/polkit-1/rules.d/50-asustuf-helper.rules`; o pacote em
`packaging/PKGBUILD` também a instala. O Flatpak depende desse backend no host
(veja [flatpak/README.md](flatpak/README.md)).

### Segurança do pkexec e escopo de modelo

- O helper seguro `asustuf-helper` é liberado sem senha apenas para operações
  de leitura/baixo risco. Operações destrutivas usam `asustuf-admin`, que
  **não** está na regra polkit: o **primeiro** comando administrativo do login
  pede senha via `pkexec` e abre uma **sessão root isolada** (socket `0600` do
  UID, checagem `SO_PEERCRED`, allowlist estrita, hardening systemd, até 8 h ou
  logout); os comandos seguintes da UI funcionam **sem pedir senha**. Comandos
  fora da allowlist (ex.: `keyboard-rgb --persist`) continuam exigindo
  autenticação individual.
- Após qualquer troca de MUX, o backend verifica se o KWin tem saída ativa via
  `kscreen-doctor -o`; se a tela ficar sem saída, reverte automaticamente para
  o MUX anterior (iGPU) e informa o erro, evitando tela preta.
- O instalador recusa modelos diferentes do FX507VV; o helper bloqueia
  escritas de hardware fora desse modelo e o daemon bloqueia GameVisual. A UI
  mostra aviso de modelo não validado.
- O botão de instalação da UI exibe uma confirmação explícita antes de instalar
  backend, `asusctl` (somente em ASUS FX507VV via pacman), Easy Effects e os
  presets/efeitos.
- `modern-standby enable` recusa sobrescrever arquivos de terceiros e faz backup
  dos arquivos gerenciados em `/var/lib/asustuf/backups/modern-standby/`.
- Detalhes, tabela de autenticação e limitações:
  [docs/seguranca-pkexec.md](docs/seguranca-pkexec.md).

## Conteúdo

- `ui/`: UI `TUF Control` (Qt6/QML + Kirigami) no estilo Armoury Crate,
  com a página **Utilidades → Aparência** para trocar fundo, texto e detalhes
  (`ui/theme.*`, paleta padrão = tema escuro âmbar original) e o controle de
  brilho na tela secundária **Tela e brilho** (seção Exibição), fora da Visão
  geral e de Bateria.
- `daemon/`: `asustufd` (D-Bus de sessão `org.asustuf.Control`) e
  `asustuf-helper` (root).
- `gamevisual/`: 10 perfis 3×256 (LUTs 1D medidas) + aplicação ICC/vcgt + KMS.
- `audio/easyeffects/`: presets de saída/microfone, `.irs` e autoloads do
  Easy Effects instalados pelo projeto (com backup dos existentes).
- `bin/`: scripts de software (`asustuf-gamevisual`, `asustuf-brightness`,
  `asustuf-eco-boot`, `asustuf-battery-test`, `asustuf-night-lab`,
  `asustuf-final-test`, `asustuf-final-hardware-test`,
  `asustuf-quiet-wake-test`, `asustuf-policy-daemon`,
  `asustuf-build-*`, `asustuf-control`, `asustuf-install-audio`).
- `systemd/`: `asustufd.service` (usuário) e `asustuf-policy.service` (sistema,
  opt-in, instalada mas não habilitada).
- `tools/`: `mk-icc.c`, `drm-lut.c`, extrator de LUTs.
- `docs/`: [software.md](docs/software.md),
  [seguranca-pkexec.md](docs/seguranca-pkexec.md),
  [pesquisa-multimodelo/](docs/pesquisa-multimodelo/),
  [design-armoury-gpt-6-luna.md](docs/design-armoury-gpt-6-luna.md),
  [checklist-implementacao.md](docs/checklist-implementacao.md),
  [pesquisa-recursos-asus.md](docs/pesquisa-recursos-asus.md),
  [PEDIDO-COLETA-WINDOWS-DADOS.md](PEDIDO-COLETA-WINDOWS-DADOS.md),
  [laboratorio-noturno.md](docs/laboratorio-noturno.md),
  [eco-boot.md](docs/eco-boot.md), [battery-test.md](docs/battery-test.md),
  [quiet-wake-test.md](docs/quiet-wake-test.md),
  [brilho-por-modo.md](docs/brilho-por-modo.md), [final-test.md](docs/final-test.md),
  [final-hardware-test.md](docs/final-hardware-test.md),
  [pendencias-tecnicas.md](docs/pendencias-tecnicas.md),
  [resultados-finais.md](docs/resultados-finais.md) e
  [verificacao-futura.md](docs/verificacao-futura.md).
- `driver/`: submódulo com o driver obrigatório `asus-tuf-control`.

## Eco no boot e política automática (ambos opt-in)

As duas automações novas começam **desligadas** e podem ser controladas pelo
helper (`asustuf-helper`) e pela página **Bateria** da UI:

```bash
sudo asustuf-helper eco enable       # Eco no boot persistente (opt-in)
asustuf-helper eco status            # JSON, sem root
sudo asustuf-helper eco disable      # restaura drop-ins/configs/estado anterior
sudo asustuf-helper policy auto enable   # modo Otimizado / política automática (opt-in)
asustuf-helper policy auto status        # JSON, sem root
sudo asustuf-helper policy auto disable  # desativa/remove a unit gerada
asustuf-helper gpu-mode status           # modo de GPU ativo (JSON, sem root)
sudo asustuf-helper gpu-mode set ultimate|standard|eco|optimized
```

- **Eco no boot** grava drop-ins de systemd para o `cardwired` iniciar antes do
  display manager, persiste `cardwire Integrated` em `mode.json`
  (`experimental-nvidia-block=true`, `battery-auto-switch=false`), habilita
  `cardwired.service` e guarda o estado anterior em `/etc/asustuf-eco-boot.json`
  (separado do snapshot de teste `asustuf-eco-boot`). **Risco:** altera a ordem
  de boot e bloqueia a dGPU desde o boot (exige reboot para valer; um MUX dGPU
  posterior pode exigir logout/reboot). Desative antes de rodar
  `asustuf-eco-boot`, `asustuf-battery-test` e `asustuf-night-lab`.
- **Modo Otimizado / política automática** é o serviço de sistema
  `asustuf-policy.service` (`bin/asustuf-policy-daemon`), instalado mas não
  habilitado. Ele observa AC↔bateria a cada ~3 s e só aplica a política após
  ~5 s de estabilidade (debounce), registrando em
  `/var/log/asustuf-eco/policy.log`. Na **bateria** o modo vira Eco (painel na
  iGPU, cardwire Integrated e perfil Quiet). Na **tomada** a base é Standard
  (painel na iGPU, cardwire Hybrid e perfil Performance). O serviço **não
  varre processos nem detecta jogos**.
- **Jogos adicionados (aba Jogos na barra lateral):** o detector
  `bin/asustuf-game-detect` roda **sob demanda** na aba **Jogos** (botão
  Procurar jogos instalados), listando Steam/Proton (DMC5), Lutris (NFS),
  Heroic (Epic/legendary, GOG, Amazon/nile e sideload: Horizon Chase Turbo, Sonic Mania), Hytale,
  atalhos `.desktop` e recompilados conhecidos. O usuário escolhe o que
  adicionar (também é possível adicionar um executável manualmente); a lista
  fica em `~/.config/asustuf/armoury/games.json`. Com o modo Otimizado ativo e
  o **TUF Control aberto** na tomada, a UI verifica somente esses jogos
  adicionados (sem serviço em segundo plano) e, quando um deles roda, chama
  `gpu-mode auto-mux dgpu` para a RTX 4060 conduzir a tela interna; ao fechar o
  jogo, volta para a iGPU. Na bateria o modo age como Eco. O detector também
  reconhece `reaper SteamLaunch AppId=...`, `SteamAppId`/`STEAM_COMPAT_DATA_PATH`/
  `compatdata/<appid>/pfx`, Lutris (`pga.db`+YAML+`WINEPREFIX`/`LUTRIS_GAME_UUID`),
  Heroic (`legendaryConfig/legendary/installed.json`, `GamesConfig/*.json` com
  `winePrefix`, `HEROIC_APP_NAME`/`HEROIC_GAME_PREFIX`/prefixo/exe), `HytaleClient`,
  `.desktop Categories=Game`, `RECOMPLAUNCHER`/`RECOMPLAUNCHER_DATA`
  e assinaturas de SoH/2Ship/SM64/DK64/Star Fox/Perfect Dark/re3/reVC/OpenGOAL.
  Depurar: `asustuf-game-detect --installed --human` ou `--added --human`.
  **Risco:** a troca automática do MUX ao vivo é experimental e pode piscar a
  tela ou exigir cuidado com suspensão; desative o modo Otimizado com
  `sudo asustuf-helper policy auto disable` ou escolha Standard/Eco — e antes
  dos testes de eco-boot/bateria/laboratório noturno.
Ambos têm `--dry-run` no `enable`/`disable` para prévia sem root. Detalhes e
como desfazer estão em [docs/software.md](docs/software.md).

## Estado

- Brilho por modo (`igpu`/`dgpu`, dois níveis como no Windows) implementado em
  `bin/asustuf-brightness`, integrado ao `asustuf-mux-switch` (driver), ao
  helper e à UI.
- Eco no boot persistente e política automática AC↔bateria implementados como
  opt-in (helper + daemon/status + UI), com estado/log próprios e restauração.
- Indicador de compatibilidade do driver (driver NVIDIA/ABI `asustufmux`) no
  topo/UI quando `abi_ok` é falso, sem bloquear o restante do app.
- Testes de Eco no boot e bateria validados (com correções recentes de
  classificador); veja os relatórios em `/var/log/asustuf-lab/`.
- Pendências conhecidas, causas prováveis e mitigações documentadas em
  [docs/pendencias-tecnicas.md](docs/pendencias-tecnicas.md): rerun limpo em
  hardware de Eco/bateria, validação do brilho de dois níveis num ciclo real de
  MUX, Xid 13 no hotplug, Xid 31/154 em suspensão após MUX, wake transitório da
  política Quiet e EACCESS de entrada da suspensão (known-issue de troca de VT).
- O teste final guiado em hardware (Etapas A/B/C: tudo na tomada → pede remover
  a fonte → tudo na bateria, incluindo driver/MUX/brilho/GameVisual/suspensão/
  cardwire) está em `bin/asustuf-final-hardware-test` e
  [docs/final-hardware-test.md](docs/final-hardware-test.md).

## Recursos do notebook (Notebook FX507VV)

A página **Definições do sistema** (acessível pelo notebook na Visão geral ou pela barra lateral) reúne 6 abas de largura igual (novos recursos entram na barra lateral, não aqui):

- **Configuração do sistema:** núcleos P-Core/E-Core online, touchpad (KWin D-Bus), atalho da Tecla AC (em integração), suspensão assistida opt-in (`suspend-then-hibernate` do systemd), sincronização do modo de energia (política automática AC↔bateria) e 60 Hz somente no modo Eco.
- **Memória:** processos do usuário que não são do sistema, com seleção e botão **Liberar** (SIGTERM com confirmação e proteção de processos críticos).
- **Desempenho da GPU:** quatro modos mutuamente exclusivos, cada um com explicação simples em texto: **Ultimate** (dGPU conduz a tela direto), **Standard** (iGPU conduz a tela o tempo todo; dGPU renderiza sob demanda, inclusive em jogos), **Eco** (dGPU bloqueada) e **Otimizado** (na tomada a RTX assume a tela quando um jogo adicionado na aba Jogos roda; na bateria age como Eco), além dos processos usando a RTX 4060. A pesquisa oficial/foruns indica que o Otimizado do Armoury Crate é Eco na bateria + Standard na tomada e a troca de MUX por jogo é semelhante ao Advanced Optimus; no projeto ela é feita pela UI com o MUX ao vivo já suportado no FX507VV, somente para os jogos adicionados e com o TUF Control aberto.
- **Iluminação:** efeitos do RGB do teclado (Estático, Intermitente, Estroboscópio e Ciclo de cor), cor escolhida em círculo de cores + brilho da cor; tempo e brilho do teclado 0–3 agora usam sliders de pontos (`StepSlider`) com os nomes abaixo de cada marcação, via interface sysfs do `asus-nb-wmi`; o brilho da tela continua separado em Exibição → Tela e brilho.
- **Áudio:** Easy Effects (presets de alto-falantes e microfone, `.irs`, autoload e bypass) migrado para dentro do notebook; o instalador do Flatpak instala o Easy Effects pelo Flathub e copia os presets do projeto (com backup em `~/.config/asustuf/backups/`), e a aba Áudio ganhou o botão **Instalar Easy Effects e efeitos** quando o serviço não está disponível.
- **Monitor de recursos:** histórico local de CPU/RAM, temperaturas, ventoinhas, estado da GPU, memória/armazenamento e atalhos de diagnóstico.

O **Modo manual** fica na tela Início e segue o comportamento do `asusctl`:
cada modo (Silencioso, Equilibrado, Desempenho) tem o **seu próprio manual**,
com seus ajustes de energia/temperatura e **par de curvas de ventoinha
(CPU/GPU)**. Aplicar em um modo não ativa o manual dos outros; ao trocar de
modo o TUF Control exibe o manual daquele modo e reaplica suas configurações
quando ativo (o tuning automático do `asusd` é pausado apenas enquanto o manual
do modo atual está ativo). Na aba **Energia** os quatro limites aparecem com os
nomes de gerenciamento de energia: **Limite de sustentação de energia da CPU**
(PL1/SPL), **Limite de turbo da CPU** (PL2/SPPT), **Incremento de força da GPU**
(Dynamic Boost) e **Limite de temperatura da GPU** (Thermal Target), com a sigla
técnica e o atributo do `asusctl` como legenda. Usa `asusctl armoury set` e
`asusctl fan-curve`.
O que ainda está pendente/parcial está em
[docs/checklist-implementacao.md](docs/checklist-implementacao.md) e a coleta
de dados do Windows em
[PEDIDO-COLETA-WINDOWS-DADOS.md](PEDIDO-COLETA-WINDOWS-DADOS.md).

## Aparência do aplicativo

Em **Utilidades → Aparência** é possível trocar as três cores-base do
TUF Control: **Fundo**, **Texto** e **Detalhes** (botões, seleção, ícones ativos
e indicadores). O restante da paleta (painéis, bordas, textos secundários e
estados de foco/erro) é derivado automaticamente dessas cores, com ajuste para
temas claros e escuros. Há paletas prontas (Padrão, Meia-noite, Floresta,
Vinho, Sépia e Papel), cores sugeridas e um seletor visual com **círculo de
cores** (tom/saturação) + **barra de brilho**, sem exigir códigos
hexadecimais, com pré-visualização imediata em todas as telas. O mesmo
seletor é usado na cor do RGB do teclado em Notebook → Iluminação.

O tema atual (escuro + âmbar) é o **padrão** e permanece exatamente igual até
que algo seja alterado; o botão **Restaurar padrão** volta a ele. As escolhas
ficam salvas em `~/.config/asustuf/asustuf-control.conf` (`[appearance]`), sem
root, e são carregadas ao abrir o programa. Em temas personalizados os ícones
simbólicos do tema KDE substituem os SVGs originais locais para acompanhar a
cor escolhida.

## Integrações sincronizadas (cardwire, asusctl, Easy Effects)

O daemon `asustufd` (método D-Bus `GetStatus`) expõe um snapshot único e
sincronizado usado pela UI:

- **cardwire:** serviço, modo atual (`Ultra/Standard/Eco`), bloqueio da dGPU,
  estado de energia (`D3cold`/`D0`), seguradores e configs; com o
  `cardwired` parado o status é tratado como estado normal ("parado"), sem
  expor o erro cru `Cannot communicate with cardwired`; o helper inicia o
  serviço ao aplicar um modo;
- **asusctl/asusd:** perfil ativo/AC/bateria, `platform_profile`, EPP, PPD,
  curvas de ventoinha e flags do `asusd.ron`;
- **Easy Effects:** processo, bypass global, presets ativos de saída/entrada
  (`Dolby Balanced`, `Cancelamento de ruído` etc.), listas de presets e
  autoload; as consultas `flatpak run --command=easyeffects` rodam em paralelo
  no daemon. O instalador do Flatpak e o script `asustuf-install-audio` mantêm
  o Easy Effects e os presets de `audio/easyeffects/` instalados.

A UI atualiza o snapshot periodicamente e após cada ação. A interface foi
refeita com base na descrição do Armoury Crate em
[docs/design-armoury-gpt-6-luna.md](docs/design-armoury-gpt-6-luna.md)
(modelo alternativo `gpt-6-luna`, já que o `claude-haiku-5-5` estava
indisponível): navegação lateral com **Visão geral**, **GPU e MUX**
(Ultimate/Standard/Eco em cartões grandes), **Desempenho**, **GameVisual**,
**Áudio**, **Bateria**, **Sistema**, **Atualizações** e a tela secundária
**Tela e brilho** (seção Exibição), onde ficou o controle de brilho — fora da
Visão geral e de Bateria. Dados técnicos crus (atributos, ABI, PIDs, JSON)
ficam ocultos por padrão na seção **Avançado** da página Sistema (para
suporte), mantendo todos os recursos e uma experiência mais simples.

## Flatpak

O manifesto Flatpak está na raiz (`io.github.Turie_hermano.TufControl.yml`)
e os metadados em `flatpak/` (desktop, metainfo, ícone e instruções em
[flatpak/README.md](flatpak/README.md)). O pacote Flatpak inclui a
**interface** e o **backend do software** (daemon `asustufd`, helper root,
scripts, regras polkit/units, GameVisual e scripts do driver). Na primeira
execução sem backend, aparece a barra **“Serviço hospedeiro indisponível”** com
o botão **“Instalar backend no sistema”**: ele instala o backend incluído no
pacote em `/usr/local/lib/asustuf-armoury` (root-owned) via `pkexec` e inicia
`asustufd.service` no host. O mesmo pode ser feito por
`flatpak run io.github.Turie_hermano.TufControl --install-host`. Depois a UI
fala com o daemon via D-Bus de sessão (`org.asustuf.Control`) e chama o helper
via `flatpak-spawn --host pkexec` (sem senha para `wheel` graças à regra
polkit instalada). O driver de MUX (`asus-tuf-control`) e os pacotes do
sistema (`asusctl`, `cardwire`, `power-profiles-daemon`, `kscreen`,
`qt6-tools`, Easy Effects, `python`, `polkit`, `nvidia-smi`) continuam sendo
dependências do host — um Flatpak não instala módulos de kernel nem pacotes
do sistema. O instalável `io.github.Turie_hermano.TufControl.flatpak` é
publicado nas releases do GitHub:

```bash
flatpak install --user flathub org.kde.Platform//6.11
flatpak install --user ./io.github.Turie_hermano.TufControl.flatpak
flatpak run io.github.Turie_hermano.TufControl
```

Além do backend do TUF Control, o instalador do Flatpak também: instala
`asusctl`/`asusd` via `pacman` quando ausente **em hardware ASUS** (em
não-ASUS apenas avisa — suporte futuro documentado acima), instala o **Easy
Effects** pelo Flathub se faltar e copia os presets/IRS/autoload de
`audio/easyeffects/` para `~/.var/app/com.github.wwmm.easyeffects/data/easyeffects/`
(fazendo backup dos arquivos diferentes em `~/.config/asustuf/backups/`) e
inicia o serviço do Easy Effects. O instalador de áudio também pode ser
chamado isoladamente:

```bash
flatpak run io.github.Turie_hermano.TufControl --install-audio
```

O teste de instalação limpa (remoção total do backend/configs/Flatpak anterior
e instalação só pelo bundle) e o teste de reinstalação do Easy Effects/presets
a partir do zero estão documentados em
[flatpak/README.md](flatpak/README.md). Os ícones dos jogos listados pela aba
Jogos são embutidos pelo daemon como `data:` URI para funcionar dentro do
sandbox sem acesso ao sistema de arquivos do host.

