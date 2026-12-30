# Checklist de implementação — TUF Control (ASUS TUF FX507VV)

> **Documento de acompanhamento** das 8 frentes pedidas para o TUF Control
> (Qt6/QML + Kirigami, daemon D-Bus em Rust, helper root e scripts Linux).
> **Data da revisão:** 2026-12-29. **Alvo:** ASUS TUF Gaming F15 FX507VV
> (i7-13620H, 6 P-cores + 4 E-cores, RTX 4060 Laptop, painel interno
> 2560×1440 165/60 Hz, CachyOS/Arch, KDE Plasma 6.8.4 Wayland, asusctl/asusd
> 6.5.0, systemd 263, power-profiles-daemon ativo).
>
> **Regra deste documento:** este arquivo é o único artefato criado nesta
> etapa. As referências a scripts/arquivos fora dele descrevem o estado do
> repositório para planejamento; não alteram nem substituem o código.

## Legenda

| Status | Significado |
|---|---|
| `[x]` | Concluído e versionado no estado atual (base do commit `86fd69a`), com critério de aceite atendido. |
| `[ ]` | Pendente ou **parcial**: existe protótipo/trabalho não commitado no working tree, mas ainda faltam backend/D-Bus, UI, testes, documentação e/ou validação em hardware. |

| Prioridade | Significado |
|---|---|
| **P0** | Essencial para a entrega pedida; bloqueia a frente ou é pré-requisito de segurança/UX. |
| **P1** | Importante para completar a experiência e a robustez; pode vir logo após o P0. |
| **P2** | Refinamento, item opcional da referência visual ou conveniência; pode ser adiado. |

> **Importante sobre o estado do working tree:** no momento desta revisão há
> trabalho parcial **não commitado** (entre outros: `bin/asustuf-cpu-cores`,
> `bin/asustuf-display-mode`, `bin/asustuf-keyboard-rgb`,
> `daemon/src/processes.rs`, alterações em `daemon/src/lib.rs`,
> `daemon/src/bin/asustuf-helper.rs`, D-Bus/backend/UI em andamento). Esses
> arquivos **não** são contados como concluídos; os itens correspondentes
> continuam `[ ]` com a observação “parcial”. O commit base desta revisão é
> `86fd69a`
> (`UI: redesign âmbar baseado nos prints originais, ícones genéricos com
> fallback, monitores do Home e física do tema`).

---

## 1. Estado atual e visão geral

### 1.1 O que existe hoje no repositório

- **UI:** 9 páginas internas em `ui/qml/Main.qml` (índices preservados para
  ações e capturas): `0 Visão geral`, `1 GPU e MUX`, `2 Desempenho`,
  `3 GameVisual`, `4 Áudio`, `5 Bateria`, `6 Sistema`, `7 Atualizações`,
  `8 Tela e brilho`.
- **Sidebar atual:** `Visão geral` isolada; grupo `NOTEBOOK` com `GPU e MUX`,
  `Desempenho`, `Áudio`, `Bateria`, `Sistema`; grupo `EXIBIÇÃO` com
  `GameVisual`, `Tela e brilho`; grupo `UTILIDADES` com `Atualizações`.
- **Home:** ilustração vetorial própria do notebook, cartões de status,
  monitores 2×2 (CPU, GPU, ventoinha, memória), faixa de perfis
  Quiet/Balanced/Performance e atalhos rápidos. O notebook ilustrado ainda
  **não** é clicável e não existe página própria de notebook com abas.
- **Backend D-Bus (`org.asustuf.Control`, `/org/asustuf/Control`):**
  `Ping`, `GetStatus`, `GetMonitoring`, `CheckWake`, `GetAudio`,
  `LoadAudioPreset`, `SetAudioBypass`, `ListGameVisualModes`,
  `ApplyGameVisual`, `RevertGameVisual`, `CheckUpdates`.
- **Helper root (`asustuf-helper`):** `status`, `selftest`, `wake-check`,
  `mux preflight|status|switch`, `brightness status|record|set|apply`,
  `cardwire start|stop|status|set`, `eco status|enable|disable|apply-boot-profile`,
  `policy auto status|enable|disable`, `policy [--execute|--dry-run]`.
  No working tree já aparecem `keyboard-rgb ...` e `cpu-cores ...`
  (parciais, não commitados).
- **Scripts de controle existentes:** `asustuf-brightness` (brilho por modo
  de MUX em `/var/lib/asustuf-mux/brightness.json`), `asustuf-eco-boot`,
  `asustuf-policy-daemon`, `asustuf-gamevisual`, `asustuf-battery-test`,
  `asustuf-night-lab`, `asustuf-final-test`, `asustuf-final-hardware-test`,
  entre outros.
- **Integrações já sincronizadas no `GetStatus`:** cardwire
  (`Integrated/Hybrid`), asusctl/asusd (perfil ativo, AC/bateria,
  `platform_profile`, EPP, PPD, curvas de ventoinha, flags do `asusd.ron`),
  Easy Effects (saída/entrada, bypass, presets), brilho por modo, GameVisual,
  bateria, políticas opt-in, atualizações.
- **Redesign visual:** tema escuro/âmbar baseado em
  `docs/design-armoury-gpt-6-luna.md`, componentes QML próprios
  (`AppIcon`, `MonitorGroup`, `Motif`, `PresetRow`, `ProfileOption`,
  `SectionTitle`, `ModeTile` etc.) e ícones genéricos com fallback
  Breeze/Kirigami.

### 1.2 Navegação alvo (resumo)

| Área da sidebar | Página | Conteúdo |
|---|---|---|
| (topo) | **Início** | Dashboard atual (monitores 2×2, perfis, ilustração clicável), perfis Quiet/Balanced/Performance, **Modo manual** (exceção pedida: fica no Início). |
| **Notebook** | **Definições do sistema** (página do FX507VV com abas internas) | Abas: **Configuração do sistema**, **Memória**, **Desempenho da GPU**, **Iluminação**, **Áudio**, **Monitor de recursos**. Também acessível ao clicar no notebook do Início. |
| **Exibição** | **GameVisual** | Perfis de cor/LUTs já existentes. |
| **Exibição** | **Tela e brilho** | Brilho da tela (por modo de GPU) e atalho para GameVisual; **não** deve existir controle de brilho no Início nem na Bateria. |
| **Bateria** | **Bateria** | Extensão TUF: carga, política de energia, Eco no boot, política automática AC↔bateria, status da RTX. |
| **Utilidades** | **Sistema**, **Atualizações**, **Definições** (opcional) | Sistema com informações e Avançado recolhido; Atualizações do sistema; Definições (tema/início) se fizer sentido. |

**Movimentações obrigatórias:**

- `Áudio` sai da sidebar e vira a aba **Áudio** dentro de `Notebook`.
- `GPU e MUX` e `Desempenho` deixam de ser itens soltos da sidebar:
  - o controle de modos gráficos vira a aba **Desempenho da GPU** do
    `Notebook`;
  - a escolha de perfil térmico/energético fica na faixa de perfis do
    **Início** (e/ou no Modo manual);
  - leituras de sensores/ventoinhas ficam no **Monitor de recursos**;
  - curvas de ventoinha e ajustes finos ficam no **Modo manual** (Início).
- `Tela e brilho` permanece no grupo **Exibição**, fora do Início e da
  Bateria.
- Páginas/abas devem manter estado de carregamento, vazio, erro e
  indisponibilidade, sem expor termos crus (`D3cold`, `cardwire`,
  `igpu/dgpu`, `s2idle`, PIDs/JSON) em telas comuns.

---

## 2. Já concluído nesta etapa

### 2.1 Base versionada (commit `86fd69a`)

| ID | Status | Prio | Item | Critério de aceite | Notas |
|---|---|---|---|---|---|
| `UI-01` | `[x]` | P0 | Redesign visual âmbar/escuro seguindo `docs/design-armoury-gpt-6-luna.md` | Tema escuro com acento âmbar, componentes ajustados, build da UI sem erros e capturas atualizadas em `docs/img/` | Base visual já aplicada; alterações de UX pendentes estão nas frentes NAV/EXT. |
| `UI-02` | `[x]` | P0 | Sidebar agrupada atual (`NOTEBOOK`, `EXIBIÇÃO`, `UTILIDADES`) e cartões/ícones redesenhados | Navegação funcional entre as 9 páginas atuais; grupos visíveis e responsivos | Ainda há `Áudio`, `GPU e MUX` e `Desempenho` como itens soltos; correção em NAV-01/NAV-04/NAV-05. |
| `UI-03` | `[x]` | P0 | Ícones genéricos com fallback (`AppIcon.qml`) e sem assets proprietários versionados | `iconsOriginalAvailable` controla o uso de `ui/qml/icons-original/`; quando ausente ou falha, usa `Kirigami.Icon`; `.gitignore` cobre `ui/qml/icons-original/` e `docs/img-original-preview/` | **Não** versionar ícones, capturas ou fontes do Armoury Crate. Ver seção 9. |
| `UI-04` | `[x]` | P1 | Documentação visual de referência e capturas atualizadas | `docs/design-armoury-gpt-6-luna.md` atualizado; 6 capturas em `docs/img/` linkadas no README | Revisão lado a lado com prints e teste de interações reais continuam recomendados. |
| `HOME-01` | `[x]` | P0 | Home redesenhada com ilustração vetorial própria, cartões de status e monitores 2×2 | CPU, GPU, ventoinha e memória exibidas em grupos 2×2 com dados reais de `GetStatus`; sem imagem proprietária ASUS | O clique no notebook para abrir `Notebook` ainda falta (NAV-02). |
| `HOME-02` | `[x]` | P1 | Faixa de perfis na Home (Quiet/Balanced/Performance) | Ações chamam `runProfile` pelo helper e refletem o perfil ativo | Conteúdo de desempenho atual permanece na página 2; será absorvido/removido conforme NAV-05. |
| `HOME-03` | `[x]` | P1 | Destaques e atalhos da Home já funcionais (GPU, Desempenho, Bateria; estados de Eco/RTX) | Botões levam às páginas correspondentes e mostram estado real sem inventar dados | Após a reorganização, os destinos precisam ser atualizados (NAV-09). |
| `GPU-00` | `[x]` | P0 | Página `GPU e MUX` com 3 modos reais (Ultimate, Standard, Eco) e confirmações de risco | Modos disparam cardwire/MUX existentes; diálogos de confirmação para Ultimate e Eco; estado pendente/efetivo separado | A versão em aba com 4 cartões incluindo **Otimizado** está em GPU-01/GPU-02. |
| `AUD-00` | `[x]` | P0 | Funcionalidade de áudio (Easy Effects) na página atual | Snapshot mostra serviço, bypass e presets; carregar preset e alternar bypass funcionam | A página será movida para a aba `Áudio` dentro de `Notebook` (AUD-01/NAV-04). |
| `ECO-01` | `[x]` | P1 | Eco no boot persistente opt-in (`asustuf-helper eco enable/disable`) | Drop-ins e unit gerados com backup/restauração; UI e status expõem o estado | Continua opt-in; integração com 60 Hz em CFG-07. |
| `ECO-02` | `[x]` | P1 | Política automática AC↔bateria opt-in (`asustuf-policy.service`) | Serviço instalado e desabilitado por padrão; estado/log visíveis; dry-run disponível | Relaciona-se com **Otimizado** (GPU-02) e sync de energia (CFG-06). |
| `ECO-03` | `[x]` | P1 | Brilho da tela por modo de GPU em `Tela e brilho` (Exibição) | Slider acessível, lembrado por modo (`igpu`/`dgpu`), fora da Home/Bateria | Requisito “brilho fora de Home/Bateria” já atendido na estrutura atual; revisar após NAV-06. |
| `EXIB-01` | `[x]` | P1 | GameVisual com perfis próprios/LUTs reais e reversão | Página lista modos, aplica e restaura padrão; independente do brilho | Não copiar visual proprietário ASUS; extensão própria do TUF Control. |
| `SYS-01` | `[x]` | P1 | Página Sistema com informações básicas, self-test, wake-check, logs e seção Avançado recolhida | Dados técnicos crus ocultos por padrão; ações abrem logs/verificações | Manter técnico escondido nas novas abas (seção 4.4). |
| `UPD-01` | `[x]` | P1 | Página Atualizações (CachyOS/Arch/AUR/Flatpak) | Verificação real sem fingir instalação; avisos de BIOS/EC somente manuais | Permanece em Utilidades. |

### 2.2 Trabalho parcial no working tree (não commitado — não contar como concluído)

| Arquivo/área | O que já existe | O que falta para fechar o item |
|---|---|---|
| `bin/asustuf-cpu-cores` (untracked) | Script Python com descoberta dinâmica de topologia P/E via `thread_siblings_list`, `status` e `set --p N --e M`, escrita segura em `online`, proteção de CPU0, modo teste via `ASUSTUF_CPU_SYSFS`. | Testes/self-test, integração no build estático, comando helper/daemon (helper já iniciado), UI/aba e validação em hardware; commit. |
| `bin/asustuf-keyboard-rgb` (untracked) | Script Python com `status`, `set` (modo/cor/velocidade/brilho/energia), `apply-saved`, `brightness`; estado em `/var/lib/asustuf/keyboard-rgb.json`; modo teste via `ASUSTUF_KBD_RGB_SYSFS`. | Corrigir semântica de `kbd_rgb_state` (índice do kernel diz `keyboard`, script usa `shutdown`), validar modo estroboscópio, aplicar no boot, D-Bus/UI, testes, revisão de `--persist` (flash BIOS); commit. |
| `bin/asustuf-display-mode` (untracked) | Script Python com `status` e `set --refresh 60` ou `max` via `kscreen-doctor -j`; escolhe painel interno e modo de mesma resolução; já retornou `2560x1440@165` e modo 60 Hz disponível. | Integração com helper/daemon/UI, sessão do usuário (Wayland/DBus), política Eco (entrar/sair), estado/restauração e testes; commit. |
| `daemon/src/processes.rs` (untracked) | Módulo Rust em desenvolvimento com listagem de processos de memória do UID atual, proteção de nomes críticos, união de `nvidia-smi` com varredura de `/proc/<pid>/fd` para GPU e envio de SIGTERM. | Declarar `mod processes` em `lib.rs`, expor métodos D-Bus, testes unitários, revisão da lista de proteção/ancestrais, UI; commit. |
| Alterações em `daemon/src/lib.rs` e `daemon/src/bin/asustuf-helper.rs` | Snapshot inclui `keyboard_rgb`, `cpu_cores` e `display`; helper tem `keyboard-rgb` e `cpu-cores`. | Métodos D-Bus, UI, contracts/erros padronizados, testes; ainda não commitados. |

> Nenhum item desta tabela deve ser marcado `[x]` até estar **commitado, com
> testes passando, D-Bus/UI conectados e validação registrada**.

---

## 3. Pesquisa resumida (achados que orientam as decisões)

### 3.1 Assistente de Suspensão Moderno

- No Windows, o recurso da ASUS (Modern Standby Assistant) monitora o tempo em
  suspensão Modern Standby e força hibernação após um período para reduzir
  consumo na bateria.
- No Linux deste notebook, o estado atual é: `mem_sleep` = `[s2idle]`,
  `/sys/power/state` inclui `disk`, `/sys/power/disk` =
  `[platform] shutdown reboot suspend test_resume`, swapfile de 24 GiB +
  zram de 23 GiB, `resume=UUID=…` e `resume_offset=44358464` no
  `/proc/cmdline`, `/sys/power/resume` = `259:3` e
  `systemd-suspend-then-hibernate.service` presente (systemd 263).
- Equivalentes Linux candidatos:
  1. `systemd-suspend-then-hibernate` com drop-in em
     `/etc/systemd/sleep.conf.d/` (`AllowSuspendThenHibernate=yes`,
     `HibernateDelaySec=…`, opcionalmente `HibernateMode=platform shutdown`);
  2. `systemctl suspend-then-hibernate` como ação explícita;
  3. integração com o fechamento da tampa (hoje o PowerDevil tem
     `LidAction` configurado: AC=64, Battery=1; `logind.conf.d` não tem
     drop-ins) — é preciso coordenar quem dispara a suspensão para não
     continuar chamando apenas `suspend`.
- **Não é** “Modern Standby” do Windows: o ganho depende de s2idle, da
  hibernação funcionar (swap/resume/initramfs) e de não haver dGPU/Xid no
  caminho. Deve ser uma opção **opt-in**, com pré-requisitos, atraso
  configurável, aviso de risco e reversão.

### 3.2 Tecla AC / Tecla Windows / atalho

- Teclados ASUS TUF/ROG costumam emitir `KEY_PROG3` / `XF86Launch3`
  (código 202) na tecla dedicada do Armoury Crate; em TUF A16 (2025) o
  ArchWiki confirma `XF86Launch3` sem função padrão no Linux. **No FX507VV
  isso ainda precisa ser confirmado com `evtest`/`libinput debug-events`**,
  pois não há entrada específica de “Asus Keyboard” além de
  `Asus WMI hotkeys` e do teclado AT.
- O pedido é: o atalho “Tecla AC” — hoje associado a `asusctl`, segundo o
  relato do usuário — passe a abrir o **TUF Control**.
- “Tecla Windows” (print 02) corresponde a bloquear/desbloquear a tecla
  Super; no Linux/KDE Wayland não há controle de firmware equivalente ao
  Armoury Crate. Opções: atalho/mapeamento do KDE, ferramenta externa ou
  documentar indisponibilidade; **não** simular estado falso.
- A implementação deve mexer apenas na configuração do usuário (atalhos do
  KDE / `.desktop` do TUF Control), com backup e restauração; não requer
  helper root.

### 3.3 Touchpad Linux/KDE (Wayland)

- Touchpad identificado: `ASUP1205:00 093A:2008 Touchpad` em `/dev/input/event10`
  (`ID_INPUT_TOUCHPAD=1`), visível no KWin como
  `/org/kde/KWin/InputDevice/event10` (`org.kde.KWin.InputDevice`).
- No Plasma 6.8.4 existe o módulo D-Bus do KWin:
  - serviço `org.kde.KWin`, caminho `/modules/kded_touchpad`, interface
    `org.kde.touchpad`, métodos `enable`, `disable`, `toggle` (sem resposta);
  - leitura de estado: propriedade `enabled` do objeto do dispositivo em
    `/org/kde/KWin/InputDevice/<event>` (ex.: `event10`), filtrando por
    `name` contendo `Touchpad`; o manager fica em
    `/org/kde/KWin/InputDevice` (interface `org.kde.KWin.InputDeviceManager`,
    `devicesSysNames`, `ListPointers`/`ListTouch`);
  - alternativa: acionar os atalhos globais do componente
    `org_kde_touchpadshortcuts_desktop` (`Disable Touchpad`,
    `Enable Touchpad`, `Toggle Touchpad`).
- Isso funciona na **sessão do usuário** (Wayland/DBus); o helper root não
  deve ser usado para chama D-Bus de sessão. O estado é do KWin/sessão e não
  substitui o atalho físico de Fn do teclado.
- Fallback se a API não existir (X11/outro ambiente): exibir
  “indisponível neste ambiente” ou usar `kcminputrc` + notificação ao KWin,
  sempre documentando a limitação.

### 3.4 Núcleos P/E via online

- Topologia real observada: 16 CPUs lógicas (0–15), 10 núcleos:
  - P-cores com SMT (2 threads): grupos `(0,1)`, `(2,3)`, `(4,5)`, `(6,7)`,
    `(8,9)`, `(10,11)` → 6 P-cores;
  - E-cores (1 thread): `12`, `13`, `14`, `15` → 4 E-cores.
- `core_type` não existe nos caminhos testados; a descoberta confiável é por
  `topology/thread_siblings_list` (grupo de 2 = P com SMT; grupo de 1 = E).
  `cpu_capacity` retornou 1024 para todos, então não serve para distinguir.
- `/sys/devices/system/cpu/cpuN/online` é gravável por root; `cpu0` não tem
  arquivo `online` e nunca pode ser desligado. O script existente respeita
  mínimo de 1 P-core, ordem de escrita (desligar irmão maior primeiro;
  religar irmão menor primeiro) e só escreve quando o estado difere.
- Deve ser uma ação explícita “Aplicar” (não slider que grava a cada passo),
  com aviso de que reduz desempenho e pode alterar o comportamento térmico;
  não persistir no boot por padrão. Testes devem usar
  `ASUSTUF_CPU_SYSFS` com sysfs simulado.

### 3.5 Modo manual e asusctl/asus-armoury

- O `asusctl` 6.5.0 instalado oferece:
  - `asusctl fan-curve --mod-profile <perfil> [--fan cpu|gpu|mid]
    [--data "Tc:p%,..."] [--enable-fan-curve true|false]
    [--enable-fan-curves true|false] [--default] [--get-enabled]`;
  - `asusctl armoury list|get|set <atributo> <valor>`;
  - atributos disponíveis em `/sys/class/firmware-attributes/asus-armoury/attributes/`:
    `charge_mode`, `dgpu_disable`, `dgpu_power_state`, `gpu_mux_mode`,
    `nv_dynamic_boost` (5..25), `nv_temp_target` (75..87),
    `panel_overdrive`, `pending_reboot`, `ppt_pl1_spl` (28..135),
    `ppt_pl2_sppt` (28..135);
  - perfis atuais: Balanced ativo, AC Performance, bateria Quiet; curva CPU
    habilitada e GPU desabilitada no Balanced; `asusd.ron` com troca
    automática AC/bateria ligada e tuning ligado.
- **Não há** atributos `asus-armoury` para Base Clock Offset / Memory Clock
  Offset da GPU no FX507VV. Esses controles do print 10 só podem existir se
  houver suporte real via `nvidia-settings`/NV-CONTROL ou outro mecanismo
  validado; caso contrário, ocultar ou marcar indisponível — não criar
  sliders decorativos.
- Proposta segura: “Modo manual” é uma **sobreposição ao perfil ativo**:
  1. salvar snapshot do perfil atual (curvas de ventoinha, atributos,
     `platform_profile`/PPD/EPP e flags relevantes);
  2. aplicar limites validados via helper root (`asusctl armoury set`,
     `asusctl fan-curve ...`);
  3. impedir que `asusd`/política automática sobrescrevam o modo manual
     (desabilitar tuning/troca automática enquanto ativo ou reaplicar de
     forma coordenada);
  4. ao sair/restaurar (ou em falha), voltar exatamente ao snapshot salvo
     (inclusive `--default` de curva quando aplicável);
  5. validar temperaturas/ventoinhas em uso real e oferecer
     “Restaurar padrão”.
- Limites e validações: temperaturas da curva estritamente crescentes,
  PWM 0–100% coerente, não permitir 0% em temperaturas altas, faixas dos
  atributos, uma escrita por vez, rollback em erro; nada de gravação em
  firmware/BIOS.

### 3.6 RGB do teclado via sysfs

- Caminho real: `/sys/devices/platform/asus-nb-wmi/leds/asus::kbd_backlight/`
  (também acessível por `/sys/class/leds/asus::kbd_backlight/`).
- Arquivos:
  - `kbd_rgb_mode` (`--w------- root`), formato `"cmd mode red green blue speed"`;
    `cmd=0` aplica agora (`0xb3` no kernel), `cmd=1` salva na BIOS/flash
    (`0xb4`) — **evitar** no fluxo comum;
  - `kbd_rgb_state` (`--w------- root`), formato
    `"cmd boot awake sleep keyboard"` (o índice do kernel usa `keyboard`,
    não `shutdown`); `cmd=1` grava com bit de save; flags viram bits
    1/3/5/7;
  - `brightness` (`0644 root`, valor atual 0, `max_brightness=3`): níveis
    0–3 (desligado/baixo/médio/alto; o print mostra 33% como aproximação);
  - `kbd_rgb_mode_index` / `kbd_rgb_state_index` são somente leitura e
    documentam os campos.
- Fonte do kernel no repositório (`driver/reference/linux-v6.12-asus-wmi.c`,
  linhas ~927–1040):
  - `mode` aceito pelo driver para 0..11, exceto 9 que é convertido para 10;
    modos conhecidos documentados na comunidade: 0 estático, 1 respirar,
    2 ciclo de cor; o mapeamento de estroboscópio varia entre fontes
    (algumas citam 3, outras 9 → 10 no driver) e **precisa ser validado no
    teclado real**;
  - `speed`: 0 → `0xe1` (lento), 1 → `0xeb` (normal), 2 → `0xf5` (rápido);
  - não há leitura do modo/cor atuais no hardware: o estado da UI deve vir
    do JSON persistido, não de leitura do sysfs.
- `asusctl aura` não encontrou interface compatível com esse modelo
  (apenas `power`, `power-tuf`, `effect`; `asusctl leds` só controla
  brilho). Portanto, a escrita direta via helper root + estado persistido é
  o caminho viável.
- Aplicar no boot: unit systemd oneshot/udev após o módulo `asus-nb-wmi`
  estar carregado, chamando `apply-saved` (cmd 0, sem flash), opt-in; nunca
  depender de `--persist` para o boot.

### 3.7 Taxa de atualização via kscreen-doctor

- `kscreen-doctor -o`/`-j` no painel interno `eDP-1` lista
  `2560x1440@165.00*` (modo atual) e `2560x1440@60.00` (id 2); escala 1.2.
- O script parcial `bin/asustuf-display-mode` já escolhe o painel interno,
  localiza o modo de ~60 Hz na mesma resolução e o modo máximo, e aplica com
  `kscreen-doctor output.<nome>.mode.<id>`.
- Cuidados:
  - `kscreen-doctor` precisa da sessão gráfica do usuário
    (`WAYLAND_DISPLAY`, `XDG_RUNTIME_DIR`, `DBUS_SESSION_BUS_ADDRESS`);
    executado como root sem ambiente falha ou atinge o usuário errado —
    preferir o daemon de sessão ou `runuser` com ambiente da sessão;
  - troca de MUX muda o conector (`eDP-1` ↔ `eDP-2`) e reenumera modos;
    reconsultar por resolução/taxa e aguardar o KWin estabilizar;
  - guardar o modo anterior para restaurar exatamente ao sair do Eco (não
    apenas “max” se o usuário já estava em 60 Hz);
  - aplicar 60 Hz **somente** no modo Eco, restaurar ao sair/desativar
    Eco/política; não afetar monitores externos;
  - falha deve ser visível na UI/status, sem deixar o painel preso em 60 Hz
    fora do Eco.

### 3.8 Processos de memória e GPU

- **Memória:** o daemon roda como usuário; pode ler `/proc/<pid>/status`
  (`Name`, `Uid`, `VmRSS`) e `/proc/<pid>/stat`/cmdline para listar somente
  processos do **UID real atual**, excluindo threads de kernel e processos
  do sistema. O módulo parcial já usa lista de nomes críticos e limita a
  80 linhas; precisa revisão de ancestrais/sessão, testes e D-Bus.
- **GPU:** `nvidia-smi --query-compute-apps=pid,process_name,used_memory
  --format=csv,noheader` funciona (ex.: um processo Python de 94 MiB) e
  `--query-gpu=name,pstate,utilization.gpu,memory.used,memory.total,temperature.gpu,power.draw,display_active`
  retorna RTX 4060 em P8, 0%, 118/8188 MiB, ~51 °C, ~2,16 W. A lista de
  compute apps **não cobre todos** os processos gráficos; complementar com
  varredura de `/proc/<pid>/fd` por `/dev/nvidia*` (e, se necessário,
  `/proc/<pid>/maps` para bibliotecas NVIDIA), unindo por PID.
- **Risco crítico:** chamar `nvidia-smi` com a dGPU em D3cold/Eco pode
  acordá-la ou demorar; consultar GPU somente quando o estado indicar GPU
  ativa, com timeout e cache; em Eco/D3cold mostrar “GPU desligada/em
  economia” sem executar `nvidia-smi`.
- Encerramento: somente `SIGTERM`, após confirmação, apenas UID atual e
  nunca processos críticos (KWin/Plasmashell/systemd/DBus/PipeWire/
  WirePlumber/Xwayland/kded/polkit/portais/agentes de sessão/asustufd/
  asustuf-helper/shells/ancestrais). “Parar tudo” e “Selecionar todas”
  respeitam a mesma proteção; nunca `SIGKILL` automático.

### 3.9 Sincronização do modo de energia

- Hoje há três escritores potenciais: `asusd` (perfil AC/bateria +
  `platform_profile_linked_epp`), `power-profiles-daemon` (PPD ativo,
  `powerprofilesctl list` com performance/balanced/power-saver) e a
  política automática do TUF (`asustuf-policy.service`, opt-in).
- O `asusd.ron` atual tem `change_platform_profile_on_ac=true`,
  `change_platform_profile_on_battery=true`, AC=Performance, bateria=Quiet,
  `platform_profile_linked_epp=true`, tuning AC/DC habilitados; o perfil
  ativo do asusd está Balanced.
- Para “Sincronização do modo de energia” (opt-in) é obrigatório definir um
  **dono único** por transição: o TUF Control altera o perfil/modo e aplica
  PPD + `platform_profile`/EPP (ou delega ao asusd/PPD com flags coerentes),
  sem criar loop de escrita entre daemon, asusd e PPD. Deve integrar o Eco
  (Quiet/power-saver), ser reversível, registrar o que alterou e respeitar
  o Modo manual quando ativo.

### 3.10 Fontes e comandos de leitura usados

- `driver/reference/linux-v6.12-asus-wmi.c` (RGB, MUX, WMI) e
  `driver/reference/linux-v6.12-asus-wmi.h`.
- `ui/qml/Main.qml`, `ui/backend.*`, `daemon/src/lib.rs`,
  `daemon/src/bin/asustufd.rs`, `daemon/src/bin/asustuf-helper.rs`,
  `README.md`, `docs/design-armoury-gpt-6-luna.md`,
  `docs/pendencias-tecnicas.md`, `docs/verificacao-futura.md`.
- Sondagens locais somente leitura: `kscreen-doctor -o/-j`, `asusctl ...`,
  `nvidia-smi`, sysfs de CPU/leds/power, `qdbus6`/`busctl --user` do KWin,
  `/proc/cpuinfo`, `/proc/meminfo`, `/proc/cmdline`, `swapon --show`.
- Referências externas consultadas sobre Modern Standby Assistant (ASUS),
  tecla AC/Armoury Crate key, `kbd_rgb_mode` do asus-wmi e
  suspend-then-hibernate do systemd.

---

## 4. Arquitetura proposta

### 4.1 Camadas e fluxo

```text
QML (Main.qml + componentes)
  │  propriedades status/monitoring/audio...
  ▼
Backend Qt (backend.cpp/backend.h)
  │  D-Bus de sessão org.asustuf.Control (GetStatus/GetMonitoring/...)
  ▼
asustufd (Rust, sessão do usuário)
  ├─ leitura: /proc, /sys, hwmon, nvidia-smi, asusctl, cardwire, kscreen-doctor
  ├─ ações de sessão: KWin D-Bus (touchpad/atalhos), kscreen-doctor, atalhos KDE
  └─ pkexec / flatpak-spawn --host pkexec
        ▼
asustuf-helper (root, JSON)
  ├─ scripts validados: asustuf-cpu-cores, asustuf-keyboard-rgb,
  │  asustuf-display-mode (sessão), asustuf-brightness, mux, eco, policy
  ├─ asusctl/asusd, sysfs com validação, systemd drop-ins
  └─ estado/backups em /var/lib/asustuf/ e /etc/asustuf*
```

**Regras de arquitetura:**

- Toda **leitura** deve funcionar sem root; toda **mutação** de hardware/
  sistema passa pelo helper root ou por API de sessão autorizada (KWin),
  nunca por shell construído com entrada do usuário.
- Operações que dependem da sessão gráfica (`kscreen-doctor`, KWin D-Bus,
  atalhos KDE) rodam no **daemon de sessão**, não no helper root; se
  precisarem de root, o helper deve delegar ao usuário da sessão com
  ambiente controlado.
- Cada ação mutante retorna JSON padronizado
  `{ok, changed, applied, warnings, errors, state}`, com `--dry-run`/prévia
  quando aplicável e backup/rollback.
- `GetStatus` continua sendo o snapshot agregado; para dados de alta
  frequência (histórico do monitor) usar `GetMonitoring`/método dedicado e
  cache leve para não sobrecarregar o daemon.
- Segurança do D-Bus: manter apenas o barramento de sessão; validar tipos,
  faixas (P/E, brilho 0–3, cor, PIDs, nomes de perfil) e UID nos métodos
  mutantes; limitar taxa de chamadas.

### 4.2 Métodos D-Bus propostos (novos)

| Método (proposto) | Tipo | Uso | Regras/segurança |
|---|---|---|---|
| `GetProcesses(kind)` ou `ListMemoryProcesses` / `ListGpuProcesses` | leitura | Abas Memória e Desempenho da GPU | `kind` restrito a `memory`/`gpu`; somente UID atual em memória; GPU ocultada em D3cold. |
| `TerminateProcesses(kind, pids)` | mutação de sessão | “Liberar” / “Parar selecionados” | Validar lista de inteiros; UID atual; negar protegidos/ancestrais/PID≤1; `SIGTERM`; devolver resultado por PID. |
| `SetCpuCores(p_cores, e_cores)` | root via helper | Aba Configuração do sistema | Faixas 1..6 / 0..4 (ou descobertas); chama `cpu-cores set`; idempotente. |
| `SetTouchpad(enabled)` | sessão (KWin D-Bus) | Aba Configuração do sistema | Chama `org.kde.touchpad.enable/disable`; se indisponível, retorna erro claro. |
| `SetPowerSync(enabled)` / `ApplyPowerSync(profile)` | root via helper | Configuração do sistema + Eco | Dono único; backup do `asusd.ron`/estado PPD; evita loop. |
| `SetModernStandbyAssistant(enabled, delay_min)` | root via helper | Configuração do sistema | Pré-requisitos de swap/resume; drop-in systemd; dry-run/rollback; bloqueia em MUX dGPU/Ultimate. |
| `SetRefreshPolicy(mode)` ou `SetEcoRefresh(enabled)` | sessão (kscreen) | 60 Hz no Eco | `mode` = `eco60`, `auto` ou `max`; lembra/restaura modo anterior; só painel interno. |
| `SetKeyboardRgb(params)` / `ApplySavedKeyboardRgb()` / `SetKeyboardBrightness(level)` | root via helper | Aba Iluminação | Validar modo/cor/velocidade/brilho; nunca `cmd=1` no fluxo comum; estado atômico. |
| `SetAcKeyBinding(mode)` | sessão (KDE) | Configuração do sistema | `mode` = `tuf-control`, `previous` ou `disable`; backup/restore de atalhos do usuário. |
| `GetManualMode()` / `ApplyManualMode(config)` / `ResetManualMode()` | root via helper | Início → Modo manual | Snapshot/rollback; validação de faixas; exclusão mútua com sync/política. |
| `GetDiagnostics()` / `ExportDiagnostics()` | leitura | Monitor de recursos | Logs resumidos e JSON, com redação de dados sensíveis; sem root. |

> Nomes finais podem ser ajustados, mas a separação entre leitura de sessão,
> mutação de sessão e mutação root deve ser mantida.

### 4.3 Helper, scripts e estado persistido

| Componente/estado | Caminho sugerido | Observações |
|---|---|---|
| Estado do RGB do teclado | `/var/lib/asustuf/keyboard-rgb.json` | Já usado no script parcial; escrita atômica, 0644; nunca gravar flash no boot. |
| Estado do brilho por MUX | `/var/lib/asustuf-mux/brightness.json` | Já existente (`asustuf-brightness`). |
| Snapshot do Modo manual | `/var/lib/asustuf/manual-mode.json` | Perfil, curvas, atributos, PPD/EPP, timestamp; restaurar em saída/falha/boot se órfão. |
| Estado de 60 Hz/Eco | `/var/lib/asustuf/display-mode.json` | Modo anterior por painel/GPU mode e flag de política aplicada. |
| Drop-in Modern Standby | `/etc/systemd/sleep.conf.d/10-asustuf-modern-standby.conf` | Marcador gerenciado pelo helper; backup/remoção no disable; `daemon-reload`. |
| Atalho Tecla AC | configuração do usuário (KDE) | Backup do valor anterior em `~/.config/asustuf/` ou estado do usuário; não usar root. |
| Estado de sincronização de energia | `/etc/asustuf-power-sync.json` ou similar | Guardar flags alteradas e perfis originais; reversível. |
| Logs | journal do usuário/sistema + `/var/log/asustuf-*` | Diagnóstico pelo Monitor de recursos; não expor em telas comuns. |

**Scripts existentes que devem entrar no build estático:**

- `bin/asustuf-cpu-cores`, `bin/asustuf-keyboard-rgb`,
  `bin/asustuf-display-mode` no `py_compile` de `bin/asustuf-build-all` e
  nos self-tests de `bin/asustuf-final-test --static`.
- Adicionar `--self-test` (ou testes unitários Python) com sysfs temporário
  e `ASUSTUF_*` de teste; nunca tocar no hardware real durante testes
  automáticos.
- Documentar instalação no `flatpak`/`packaging` e permissões do helper.

### 4.4 UI: regras de produto e UX

- **Título/abas:** página `Notebook` com cabeçalho/breadcrumb
  `Início > Notebook > FX507VV > Definições do sistema` (ou
  `Início > Dispositivos > FX507VV`, conforme decisão final) e abas
  internas na ordem: `Configuração do sistema`, `Memória`,
  `Desempenho da GPU`, `Iluminação`, `Áudio`, `Monitor de recursos`.
- **Clique no notebook:** a ilustração da Home deve ter área clicável
  (hover/foco/teclado) que leva a `Notebook`; não usar regiões invisíveis
  sem acessibilidade.
- **Sem duplicidade:** após a migração, não deve haver `Áudio`, `GPU e MUX`
  ou `Desempenho` como itens de sidebar; `Tela e brilho` continua em
  Exibição; `Bateria` permanece como página própria (extensão TUF).
- **Modo manual:** fica no Início (exceção explícita), com cartão/indicador
  “Modo manual ativo” e saída/restauração claros; não espalhar sliders
  manuais nas abas comuns.
- **Estados:** carregando (spinner/skeleton sem prender a tela), vazio
  explicativo, indisponível com motivo, erro com toast + “Ver detalhes” em
  Avançado; nunca transformar sensor ausente em zero.
- **Confirmações:** ações com perda de dados (Liberar memória, Parar GPU),
  risco térmico/energético (Eco, Ultimate, Modo manual) e alterações de
  sistema (Modern Standby, sync de energia) exigem confirmação específica,
  não genérica.
- **Linguagem:** pt-BR (“Liberar”, “tela”, “tomada”, “Configurações”),
  frases curtas com consequência; evitar `D3cold`, `cardwire`, `igpu`,
  `dgpu`, `s2idle`, `kbd_rgb_mode`, `ppt_pl1_spl` em telas comuns; termos
  técnicos só em Avançado/diagnóstico.
- **Acessibilidade:** foco visível (ciano), navegação por teclado em abas,
  listas, checkboxes e sliders, `Accessible.name`, contraste e alvos de
  toque; ícones com fallback e nunca dependentes de assets proprietários.
- **Dados ao vivo:** atualização periódica leve, pausa quando a página não
  está visível ou a janela está minimizada; botão Atualizar por aba; não
  executar `nvidia-smi` em D3cold.

---

## 5. Checklist detalhado por frente

> Todos os itens abaixo estão `[ ]` (pendentes ou parciais). Itens já
> concluídos estão na seção 2.

### 5.1 Frente 1 — Navegação, Notebook e Configuração do sistema

| ID | Status | Prio | Descrição | Critério de aceite | Notas/risco |
|---|---|---|---|---|---|
| `NAV-01` | `[ ]` | P0 | Reorganizar a sidebar para: **Início** (renomear “Visão geral” quando fizer sentido), **Notebook**, **Exibição** (GameVisual, Tela e brilho), **Bateria**, **Utilidades** (Sistema, Atualizações, Definições). | Sidebar contém apenas os destinos funcionais; nenhum item duplicado; títulos/ícones pt-BR consistentes; capturas atualizadas. | Ajustar arrays `pages`/`navGroups` de `Main.qml` e todos os atalhos `root.currentPage = N`; manter índices internos ou migrar de forma testada. |
| `NAV-02` | `[ ]` | P0 | Tornar a ilustração do notebook na Home clicável, abrindo `Notebook` na aba `Configuração do sistema`. | Clique, Enter/Espaço com foco e toque abrem a página; cursor/hover e `Accessible.name` claros; teclado não fica preso. | Usar `TapHandler`/`MouseArea` com foco e tooltip “Abrir configurações do notebook”; evitar bloquear cliques dos botões existentes. |
| `NAV-03` | `[ ]` | P0 | Criar a página `Notebook` do FX507VV com cabeçalho/breadcrumb e 6 abas internas: Configuração do sistema, Memória, Desempenho da GPU, Iluminação, Áudio, Monitor de recursos. | Abas trocam sem recarregar a página inteira; aba ativa visível em âmbar; estado preservado ao voltar; navegação por teclado; botão voltar/início. | Pode ser `StackLayout`/`TabBar` + `SwipeView`; evitar `TabBar` padrão que destoe do tema. |
| `NAV-04` | `[ ]` | P0 | Migrar **Áudio** da sidebar para a aba `Áudio` do Notebook, removendo o item solto. | Toda a funcionalidade atual (Easy Effects, bypass, presets de saída/entrada, autoload, estados) funciona dentro da aba; atualização ao entrar na aba; nenhum botão de áudio quebrado. | Reutilizar `refreshAudio`, `loadAudioPreset`, `setAudioBypass`; não duplicar polling; manter estados de serviço parado/bypass. |
| `NAV-05` | `[ ]` | P0 | Absorver `GPU e MUX` na aba `Desempenho da GPU` e `Desempenho` nas novas superfícies (perfis no Início, sensores no Monitor, curvas no Modo manual); remover itens soltos da sidebar. | Não existem mais entradas de sidebar “GPU e MUX”/“Desempenho”/“Áudio”; todos os controles continuam acessíveis por Início/Notebook/Bateria; nenhuma regressão funcional. | **Atenção:** funções de `page1` (MUX/cardwire) não podem sumir; mapear cada ação antiga para a nova aba/Início/Bateria. Manter confirmações de Ultimate/Eco. |
| `NAV-06` | `[ ]` | P1 | Revisar a seção `Exibição` e a `Bateria`: GameVisual + Tela e brilho em Exibição; brilho fora do Início e da Bateria; Bateria como extensão TUF. | Slider de brilho aparece apenas em Tela e brilho; Bateria não contém controle/atalho de brilho; links de GameVisual/brilho coerentes. | Já existe slider em `page8`; confirmar ausência de regressão após reorganização e atualizar capturas/textos. |
| `NAV-07` | `[ ]` | P1 | Manter/ajustar `Sistema` e `Atualizações` em Utilidades e avaliar página `Definições` (tema, página inicial, sobre) no escopo do print 13. | Sistema com Avançado recolhido; Atualizações funcional; Definições, se implementada, salva preferências do usuário sem root e não promete recursos inexistentes. | Print 13 mostra tema e “página de destino” (Início/Notebook). P2 para tema claro/escuro se não houver tempo; documentar se ficar fora. |
| `NAV-08` | `[ ]` | P1 | Garantir acessibilidade, responsividade e estados de UI nas novas páginas/abas (foco, teclado, carregamento, vazio, erro, indisponível). | Navegação completa por teclado; foco ciano visível; nenhuma aba mostra tela em branco; textos não estouram em 1280–2560 px/escala 1.2; QML sem avisos. | Atualizar componentes reutilizáveis (`AppButton`, `Card`, `PresetRow`, `SectionTitle`); testar capturas offscreen. |
| `NAV-09` | `[ ]` | P1 | Atualizar rotas, atalhos, ações de daemon e documentação/capturas/README após a reorganização. | Nenhum `currentPage` órfão; botões da Home/Bateria/Sistema levam à página correta; capturas e README refletem a nova navegação; smoke/screenshot passa. | `Main.qml` usa índices 0..8 em vários pontos; revisar com `grep currentPage`. Atualizar `docs/design-armoury-gpt-6-luna.md` se a navegação mudar. |
| `AUD-01` | `[ ]` | P1 | Validar a aba `Áudio` migrada com serviço Easy Effects ativo, parado e em bypass; testar presets de saída e microfone. | Ações continuam funcionando; estados de erro são claros; não há chamada duplicada a `GetAudio` que cause travamento; layout vertical acessível como nos prints 06–07. | Evitar copiar textos/diagramas proprietários; usar presets reais do Easy Effects. |
| `CFG-01` | `[ ]` | P0 | Implementar “Configuração de núcleos de CPU” (P-Core 6 / E-Core 4 + Aplicar) na aba Configuração do sistema, usando `asustuf-cpu-cores` via helper/daemon. | UI mostra totais/online descobertos (6 P, 4 E; 16 lógicos), valida faixas (P≥1, E≥0), aplica somente ao clicar Aplicar, mostra estado resultante e erros; CPU0 nunca é desligada; script em modo teste passa; hardware valida 6/4→4/2→6/4. | Parcial: script e comando helper existem no working tree, sem D-Bus/UI/testes. Avisar sobre perda de desempenho/calor; não persistir no boot por padrão; hotplug pode falhar (reportar motivo). |
| `CFG-02` | `[ ]` | P0 | Implementar switch “Touch Pad” on/off via KWin D-Bus (`org.kde.KWin /modules/kded_touchpad org.kde.touchpad.enable/disable`), lendo estado de `/org/kde/KWin/InputDevice/<event>` (`enabled`). | Alternar desliga/liga imediatamente o touchpad `ASUP1205:00 093A:2008 Touchpad`; estado refletido no switch; em ambiente sem KWin/objeto, exibe indisponível; não usa root. | Fallback: atalhos `org_kde_touchpadshortcuts_desktop` ou `kcminputrc`+notify. Confirmar persistência entre logins; Fn físico continua independente. |
| `CFG-03` | `[ ]` | P2 | Avaliar “Tecla Windows” (bloquear/desbloquear Super) conforme print 02. | Se suportado no KDE Wayland, botão alterna bloqueio de forma reversível e indica estado; se não houver mecanismo confiável, item mostra indisponível com explicação (sem simular). | Fora do escopo mínimo pedido; requer validação de KWin/hwdb/keyd. Não usar `xmodmap` em Wayland. |
| `CFG-04` | `[ ]` | P0 | Implementar “Tecla AC”: identificar a tecla física (`XF86Launch3`/código 202 ou outro no FX507VV), substituir o atalho atual (`asusctl`) por abrir o TUF Control, com opção de restaurar o anterior. | Teste com `evtest`/`libinput debug-events` documentado; tecla abre o TUF Control (host/Flatpak); estado “usando TUF Control” visível; backup/restauração funcionam; se a tecla não existir, controle desabilitado com motivo. | Atalho é configuração do usuário (KDE/KGlobalAccel/`.desktop`), sem root. Não afirmar que a tecla existe sem validar no hardware; não sobrescrever atalhos sem backup. |
| `CFG-05` | `[ ]` | P0 | Implementar “Assistente de Suspensão Moderno” opt-in: escolher atraso (ex.: 15/30/60 min) e configurar hibernação após suspensão via systemd (`suspend-then-hibernate`), com pré-requisitos e reversão. | Preflight verifica swap ≥ RAM, `resume=`/initramfs, `mem_sleep`, `disk`, supporte a unidade; só habilita se OK; drop-in em `/etc/systemd/sleep.conf.d/` com marcador; UI explica que é equivalente Linux (não Windows Modern Standby); teste com atraso curto (ex.: 2 min) em AC e bateria restaura a sessão; disable remove drop-in. | Atenção ao PowerDevil (`LidAction`); decidir se a tampa usará `suspend-then-hibernate` via logind/PowerDevil ou se o botão será explícito. Bloquear quando painel estiver em MUX dGPU/Ultimate e alertar sobre Xid/suspensão; nunca ativar por padrão. |
| `CFG-06` | `[ ]` | P0 | Implementar “Sincronização do modo de energia” opt-in: mapear perfil TUF (Quiet/Balanced/Performance/Eco) para PPD, `platform_profile` e EPP, com dono único e sem conflito com asusd/política automática. | Ativar grava backup das flags/estado; trocar perfil aplica PPD + platform_profile/EPP coerentes; estado efetivo visível; desativar restaura o comportamento anterior; não há loop de escritas nem briga com asusd; funciona com PPD ausente exibindo fallback; dry-run/rollback. | `asusd.ron` atual tem troca AC/bateria e EPP ligados; PPD ativo. Definir explicitamente quem escreve o quê (ex.: desabilitar troca do asusd enquanto sync ativo ou delegar ao PPD) e documentar. Eco deve usar Quiet/power-saver. |
| `CFG-07` | `[ ]` | P0 | Implementar “60 Hz apenas no modo Eco”: ao entrar em Eco aplicar 60 Hz no painel interno via `asustuf-display-mode`/`kscreen-doctor`; ao sair restaurar o modo anterior. | Em Eco o painel interno fica em 2560×1440@60; ao sair volta a 165 Hz (ou ao modo anterior salvo); monitores externos não são alterados; estado/erro visível; funciona com Eco manual, Eco no boot e política automática; restaura ao desabilitar política/sair do Eco. | Parcial: script existe (untracked) e `GetStatus.display` foi iniciado. Executar `kscreen-doctor` na sessão do usuário, reconsultar modos após MUX, aguardar KWin estabilizar e evitar corrida com GameVisual/brilho. |
| `CFG-08` | `[ ]` | P1 | Padronizar persistência, backup, dry-run e reversão das configurações da aba (núcleos, touchpad, atalho AC, Modern Standby, sync de energia, 60 Hz). | Cada ação mostra o que será alterado antes de confirmar (quando aplicável), grava estado/backup, oferece restaurar padrão e não deixa configuração órfã em erro; logs em Avançado. | Criar utilitário comum no helper/daemon para escrita atômica e marcadores; evitar segredos em logs. |
| `CFG-09` | `[ ]` | P1 | Testes e validação da frente de configuração. | Testes unitários/estáticos com sysfs/KWin simulados; roteiro de hardware para P/E, touchpad, tecla AC, Modern Standby e sync; `cargo test`, `--static` e smoke da UI passam. | Não desligar CPUs nem alterar sleep/atalhos em testes automáticos; usar dry-run e gates de confirmação. |

### 5.2 Frente 2 — Memória

| ID | Status | Prio | Descrição | Critério de aceite | Notas/risco |
|---|---|---|---|---|---|
| `MEM-01` | `[ ]` | P0 | Backend de listagem de processos de memória: somente UID atual, não-sistema, com PID, nome, usuário, RSS, %CPU, comando curto; ordenação por memória/CPU; limite razoável (ex.: 80) e atualização. | `GetProcesses("memory")`/método equivalente retorna JSON consistente; exclui threads de kernel, daemon/UI atuais e nomes críticos; funciona sem root; não vaza processos de outros usuários; teste com `/proc` real e fixtures. | Parcial: `daemon/src/processes.rs` untracked; falta declarar módulo, D-Bus e testes. Incluir revisão de ancestrais e sessão (não só nome). `%CPU` requer delta de `/proc/<pid>/stat`. |
| `MEM-02` | `[ ]` | P0 | Aba **Memória** com tabela de processos, seleção individual, “Selecionar todas”, ordenação por CPU/Memória e botão Atualizar. | Lista carrega ao abrir a aba e ao clicar Atualizar; colunas ordenáveis; “Selecionar todas” marca apenas elegíveis; estado vazio explicativo e erro visível; acessível por teclado. | Seguir print 03, mas com texto pt-BR “Liberar” (não “Libertar”). Mostrar total selecionado (ex.: 3 processos, 1,2 GiB) antes de confirmar. |
| `MEM-03` | `[ ]` | P0 | Botão **Liberar**: diálogo de confirmação e envio de `SIGTERM` somente aos processos selecionados e elegíveis; informar resultado. | Confirmação lista quantidade/nomes e avisa que dados não salvos podem ser perdidos; envia `SIGTERM` apenas para PIDs do UID atual, não protegidos; mostra encerrados/falhas; não envia `SIGKILL` automático; nunca derruba sessão/compositor. | Parcial: `processes.rs` iniciado. Processos podem ignorar SIGTERM; não prometer liberação imediata de toda a RAM; página cache não é “vazada”. |
| `MEM-04` | `[ ]` | P0 | Proteções de segurança e auditoria: validar PIDs inteiros, UID real, ancestrais/session leader, PID≤1, nomes críticos (KWin, plasmashell, systemd, DBus, PipeWire/WirePlumber, Xwayland, kded, polkit, portais, agentes, asustufd/helper, shells); limitar taxa e registrar ação no journal. | Nenhum teste consegue encerrar processo protegido/de outro UID; PID inexistente/negado retorna erro claro sem quebrar a UI; ação registrada com timestamp/PIDs/resultado (sem dados sensíveis). | O módulo parcial já tem `CRITICAL_NAMES` e shells; revisar se `plasmashell`/`kwin` podem ser protegidos por nome truncado de 15 bytes e incluir `kworker`/threads. Flatpak usa daemon no host. |
| `MEM-05` | `[ ]` | P1 | Testes e validação de memória (unitários com fixtures, simulação de permissão, proteção e UI; teste manual com app descartável). | `cargo test` cobre parsing/proteção/ordenação; UI testada com lista vazia/cheia/erro; teste manual com processo `sleep` descartável mostra encerramento e falha controlada sem derrubar a sessão. | Nunca rodar encerramento real em CI; usar injeção/fake para testes. |

### 5.3 Frente 3 — Desempenho da GPU

| ID | Status | Prio | Descrição | Critério de aceite | Notas/risco |
|---|---|---|---|---|---|
| `GPU-01` | `[ ]` | P0 | Aba **Desempenho da GPU** com os 4 cartões do print: **Ultimate**, **Standard**, **Eco** e **Otimizado**, mapeando os 3 modos reais de MUX/cardwire e a política automática. | Ultimate/Standard/Eco acionam os mesmos fluxos já validados (com confirmações de risco); cartão ativo em âmbar; estado “agendado para reiniciar” separado de “ativo”; Falha de driver/ABI visível sem bloquear o restante. | Reaproveitar `activateUltimate/Standard/Eco` e avisos existentes; não criar um 4º modo de hardware. Otimizado é política, não MUX. |
| `GPU-02` | `[ ]` | P0 | Implementar **Otimizado** como política automática/assistida: usa `policy auto` (AC↔bateria, cardwire/perfil) + 60 Hz no Eco, com opção de ativar/desativar e transparência do que fará. | Selecionar Otimizado mostra o estado da política automática (ativo/inativo), permite ativar com confirmação ou explica como ativar; não duplica conflitos com Bateria; ao desligar, indica como reverter; não promete D3cold a quente. | `asustuf-policy.service` já existe opt-in; `cardwire Integrated` em sessão iniciada não entrega D3cold — texto preciso. Coordenar com `CFG-06`/`CFG-07`. |
| `GPU-03` | `[ ]` | P0 | Listar processos usando GPU na aba: união de `nvidia-smi --query-compute-apps` com varredura de `/proc/<pid>/fd` em `/dev/nvidia*`, com PID, nome, usuário, memória GPU (quando disponível), RSS e seleção. | Lista aparece quando a GPU está ativa; identifica processos de computação e os que seguram dispositivo NVIDIA; colunas ordenáveis; estado vazio/indisponível; não executa `nvidia-smi` em D3cold/Eco. | Parcial: lógica em `processes.rs` untracked; `nvidia-smi` não lista todos os apps gráficos — documentar cobertura. `nvidia-smi` pode acordar dGPU: cache/timeout/condição de estado. |
| `GPU-04` | `[ ]` | P0 | Ações **Atualizar**, parar selecionados e **Parar tudo** com confirmação e `SIGTERM` protegido. | Botões respeitam seleção; “Parar tudo” exclui protegidos; confirmação lista processos; nunca encerra KWin/Xwayland/Plasma/TUF Control/outros usuários; resultado por PID; não usa `SIGKILL` automático; não descarrega driver. | Especial atenção ao modo Ultimate: o compositor pode estar usando a dGPU — jamais incluir KWin/Xwayland na lista de parada; validar UID e ancestrais. Reaproveitar `MEM-04`. |
| `GPU-05` | `[ ]` | P1 | Exibir estado/política e integração com Eco: modos, painel/MUX, economia da RTX, 60 Hz e bloqueio de energia de forma compreensível. | Usuário entende diferença entre Ultimate/Standard/Eco/Otimizado; badges de estado real; texto não usa termos crus; após reiniciar, estado efetivo é reconciliado. | Não prometer D3cold em troca a quente; se `cardwire Integrated` sem reboot, explicar que o ganho é de bloqueio/isolamento; manter aviso de suspensão em Ultimate. |
| `GPU-06` | `[ ]` | P1 | Garantir que entrar/sair do Eco (manual, boot ou política) aplique/restaure 60 Hz sem corrida com MUX/KWin. | Transições Eco acionam `CFG-07` uma única vez; falha de `kscreen-doctor` não bloqueia a troca de GPU, mas aparece no status; painel nunca fica em 60 Hz fora do Eco por erro silencioso. | Idempotência e lock para não disparar múltiplas trocas durante hotplug do painel. |
| `GPU-07` | `[ ]` | P1 | Testes da frente GPU: unitários para parsing de `nvidia-smi`/`/proc`, proteção, e hardware para modos, 60 Hz, lista de processos e parada de app descartável. | Testes automáticos passam sem GPU/sem root; roteiro de hardware valida Ultimate/Standard/Eco, Otimizado, 60 Hz e lista/parada sem derrubar sessão; logs de falha úteis em Avançado. | Evitar executar `nvidia-smi` em bateria/Eco nos testes automáticos; documentar resultados em `docs/verificacao-futura.md`. |

### 5.4 Frente 4 — Iluminação (RGB do teclado)

| ID | Status | Prio | Descrição | Critério de aceite | Notas/risco |
|---|---|---|---|---|---|
| `LGT-01` | `[ ]` | P0 | Consolidar a base do RGB: script `asustuf-keyboard-rgb` + comando helper + estado no snapshot; revisar/corrigir semântica e commitar com testes. | Script/helper versionados, `py_compile`/self-test no `--static`, estado JSON atômico, comando status funciona sem root; nenhuma escrita real de teste. | Parcial (untracked). Corrigir `POWER_KEYS`/texto: o índice do kernel é `keyboard`, não `shutdown`; validar o efeito de `kbd_rgb_state` antes de expor. |
| `LGT-02` | `[ ]` | P0 | Expor métodos D-Bus/backend para aplicar RGB, brilho e `apply-saved`, com validação de parâmetros. | UI consegue aplicar modo/cor/velocidade/brilho via daemon→helper root com JSON `{ok, applied, state}`; entradas inválidas são rejeitadas; falha de permissão/sysfs vira mensagem amigável. | Não aceitar strings de sysfs prontas pela UI; montar a linha no helper/script com inteiros validados. |
| `LGT-03` | `[ ]` | P0 | Implementar a aba **Iluminação** (print 05): Efeitos básicos (Estático, Intermitente, Estroboscópio, Ciclo de cor), painel “Definições” (cor quando aplicável, Tempo=lento/normal/rápido), slider/controle BRILHO (0–3 níveis; exibir 0/33/66/100%), “Repor predefinições” e aplicar. | Todos os efeitos disparam a escrita correta; cor desabilitada quando o efeito ignora cor; brilho tem 4 níveis claros (não 33% contínuo); “Repor predefinições” restaura estado padrão salvo; estado aplicado refletido; layout acessível. | Print mostra 33% mas o hardware tem 0–3; mapear 0=desligado, 1=baixo(~33%), 2=médio(~66%), 3=alto(100%) ou apresentar 0–3 explicitamente. Não usar imagens/icons proprietários. |
| `LGT-04` | `[ ]` | P0 | Validar semântica no hardware: modos (0 estático, 1 respirar, 2 ciclo, estroboscópio), cor 0–255, velocidade 0/1/2 e `kbd_rgb_state`. | Teste manual documentado de cada efeito no FX507VV; modo estroboscópio só aparece se produzir efeito visível; se o modo 3/9 não funcionar, ajustar/ocultar com aviso; `kbd_rgb_state` validado antes de qualquer UI avançada. | Kernel aceita 0..11 exceto 9→10; fontes divergem sobre estroboscópio (3 vs 9); script atual usa 3 — confirmar. Não expor flags de energia no fluxo comum. |
| `LGT-05` | `[ ]` | P1 | Opção “Aplicar ao iniciar” (opt-in) para reaplicar o RGB salvo no boot via systemd/udev, sem gravar na flash da BIOS; comando `apply-saved` disponível para diagnóstico. | Após reboot com opção ativa, o teclado recebe modo/cor/brilho salvos depois que o `asus-nb-wmi` carrega; desativar remove a automação; status mostra se está ativo; falha não trava o boot. | Nunca usar `cmd=1` (`--persist`) como mecanismo de boot; `--persist` fica oculto/avançado com aviso de gravação na flash e não é padrão. Ordem: udev/serviço após LED class criada. |
| `LGT-06` | `[ ]` | P1 | Segurança e limites de escrita: brilho só 0..`max_brightness` (0..3), cor `RRGGBB` válida, velocidade 0..2, modo na lista validada, sem `cmd=1` no fluxo comum; estado restaurado se a escrita do brilho falhar. | Testes de validação cobrem entradas inválidas e modo teste; UI não permite valores fora da faixa; log de erro sem traceback; nenhuma escrita em sysfs real durante CI. | `kbd_rgb_mode`/`state` são `--w-------` root; leitura de estado real não existe; não prometer leitura do hardware. |
| `LGT-07` | `[ ]` | P1 | Testes e documentação da Iluminação: self-test com `ASUSTUF_KBD_RGB_SYSFS`/`ASUSTUF_STATE_DIR`, inclusão no `build-all`, roteiro de hardware e texto de ajuda. | Self-test cobre status/set/apply-saved/brightness/validações/estado atômico; `asustuf-final-test --static` inclui o script; validação manual no teclado registrada em `docs/verificacao-futura.md`. | Testar também queda de energia/JSON corrompido (estado inválido deve gerar erro claro, não crash). |

### 5.5 Frente 5 — Monitor de recursos

| ID | Status | Prio | Descrição | Critério de aceite | Notas/risco |
|---|---|---|---|---|---|
| `MON-01` | `[ ]` | P0 | Evoluir o backend de monitoramento: histórico circular (ex.: 60–120 amostras a cada 1–2 s), uso real de CPU por delta de `/proc/stat` (total e por núcleo/grupo P/E), RAM/Swap de `/proc/meminfo`, carga, temperaturas, ventoinhas CPU/GPU (`hwmon` `asus`), GPU (uso, VRAM, potência, temperatura, estado) e disco. | `GetMonitoring`/método de histórico retorna séries consistentes sem root; CPU em % real (não só loadavg); GPU em D3cold não é consultada via `nvidia-smi`; amostras antigas descartadas; custo baixo. | Hoje `monitoring()` é snapshot e `cpu_load_pct` deriva de `loadavg/available_parallelism`; não é uso real de CPU. GPU já aparece em `GetStatus.gpu.nvidia`. |
| `MON-02` | `[ ]` | P0 | Implementar a aba **Monitor de recursos** (print 08): gráficos/uso de CPU, GPU, RAM e ventoinhas com valores atuais, escalas legíveis e estados vazios/indisponíveis. | Gráficos atualizam ao vivo com dados reais, sem inventar zero; CPU mostra online/total; GPU em economia mostra texto claro em vez de gráfico falso; ventoinhas mostram RPM/labels reais; layout caótico? não — responsivo e acessível; pausa quando oculta. | Implementar gráficos com QML `Canvas`/componentes próprios (sem bibliotecas proprietárias); eixo/legendas em pt-BR; evitar sobrecarga de repintura. |
| `MON-03` | `[ ]` | P1 | Adicionar logs/diagnóstico na aba: últimas linhas de serviços relevantes (asustufd, cardwired, asusd/política) em linguagem amigável, botão Atualizar, copiar/exportar diagnóstico e link para Avançado. | Usuário vê logs recentes sem root; exportação gera JSON/texto com dados úteis e sem segredos; erros de leitura são tratados; nada de terminal cru como única saída. | `openLogs` atual usa helper/portal; reutilizar abertura de logs e `copyDeviceInfo`; não expor caminhos internos em telas comuns. |
| `MON-04` | `[ ]` | P1 | Integrar o Monitor com a Home (monitores 2×2) e com o restante do app, evitando polling duplicado e mantendo o estado em Eco/D3cold coerente. | Home e aba usam a mesma fonte/histórico; ao abrir a aba os dados aparecem imediatamente; em Eco a GPU é mostrada como desligada/economia; sem chamadas `nvidia-smi` repetitivas. | Home já tem 2×2; atualizar componentes para consumir histórico se necessário, sem quebrar `GetMonitoring`. |
| `MON-05` | `[ ]` | P1 | Testes de desempenho e UI do Monitor: smoke/capturas offscreen, consumo de CPU do próprio app, vazamento de memória do histórico e renderização com dados ausentes. | UI renderiza em 1440×900/2560×1440 sem avisos QML; uso de CPU do daemon/UI em repouso baixo; lista vazia/erro não quebra; histórico limitado. | Evitar loop de timers no QML; centralizar amostragem no daemon. |

### 5.6 Frente 6 — Início: Modo manual (exceção)

| ID | Status | Prio | Descrição | Critério de aceite | Notas/risco |
|---|---|---|---|---|---|
| `MAN-01` | `[ ]` | P0 | Adicionar no **Início** a opção “Modo manual” (cartão/botão na área de perfis), com editor acessível por modal/página e indicador claro de “Modo manual ativo”, botão Aplicar/Sair e restaurar padrão. | A opção aparece apenas no Início (exceção pedida); abrir editor não altera nada; aplicar exige confirmação e mostra estado ativo; sair restaura o snapshot anterior; trocar de perfil/Eco avisa ou desativa o modo manual. | Prints 09–11 mostram editor Manual mode 1 ligado à tomada; simplificar para um perfil manual sobre o perfil atual sem copiar assets. |
| `MAN-02` | `[ ]` | P0 | Implementar aba **CPU** do editor manual: sliders PL1/PL2 (faixas reais do firmware `28..135` W; padrões atuais 40/70 em uso, defaults do armory 115/135) e curva de ventoinha de 8 pontos (curva CPU existente; GPU opcional se suportada). | Valores atuais carregados via asusctl/armoury; aplicar usa `asusctl armoury set` e `asusctl fan-curve` com validação; “Repor predefinições” restaura defaults/curva original; erro de escrita não deixa estado parcial silencioso. | A curva do Balanced atual é `50c:0%,65c:6%,69c:11%,73c:18%,77c:29%,81c:40%,96c:50%,97c:100%` (CPU habilitada; GPU desabilitada). Validar ponto a ponto, temperaturas crescentes e limites. |
| `MAN-03` | `[ ]` | P0 | Implementar aba **GPU** do editor: Dynamic Boost (`nv_dynamic_boost` 5..25), Thermal Target (`nv_temp_target` 75..87), curva de ventoinha GPU (se habilitável) e, somente se validado, offsets de clock via NV-CONTROL; caso não suportado, ocultar/marcar indisponível. | Controles reais existem apenas para atributos suportados; nenhum slider “decorativo”; aplicar lê limites atuais e faz rollback em erro; valores/testes correspondem ao sysfs/asusctl. | Base/Memory Clock Offset do print 10 **não** existe em asus-armoury no FX507VV; `nvidia-settings` pode exigir X/NV-CONTROL e tem risco. Consultar antes de prometer. |
| `MAN-04` | `[ ]` | P1 | Implementar aba **SYS** do editor: modo de energia (PPD/platform_profile/EPP) coordenado com `CFG-06`, e resumo do que será aplicado. | Aplicar SYS altera o modo de energia pelo mecanismo único escolhido; não briga com asusd/política; mostra estado atual/efetivo; reversível ao sair do modo manual. | Se `CFG-06` não estiver ativo, usar apenas leitura ou aplicar via helper de forma pontual; documentar. |
| `MAN-05` | `[ ]` | P0 | Motor de aplicar/restaurar o Modo manual: snapshot antes da primeira aplicação (perfil ativo, curvas CPU/GPU, atributos do armory, PPD/platform_profile/EPP), estado em `/var/lib/asustuf/manual-mode.json`, rollback em erro, restauração ao sair e detecção de snapshot órfão no boot. | Entrar em modo manual e sair restaura exatamente curvas/atributos/perfil anteriores; falha no meio reverte o que já foi escrito; reiniciar com modo ativo não deixa o sistema preso (restaura ou reaplica conforme opção explícita); log/auditoria. | Não persistir modo manual no boot por padrão; se persistir, ser opt-in e restaurar em troca de perfil/Eco. Interação com asusd que pode reaplicar tuning em AC/DC. |
| `MAN-06` | `[ ]` | P0 | Impedir conflitos: enquanto o Modo manual estiver ativo, bloquear/adiar trocas automáticas do asusd, `policy auto`, Eco no boot e sincronização de energia que sobrescreveriam curvas/atributos; avisar o usuário ao tentar sair/trocar perfil. | Nenhum serviço externo sobrescreve o modo manual sem aviso; trocar perfil/Eco mostra diálogo e restaura/desativa corretamente; backups de `asusd.ron`/estado preservados; testar com asusd ativo. | Pode ser necessário usar `asusctl profile tuning false` temporariamente ou coordenar via flags; restaurar flags originais ao sair. Cuidado para não deixar tuning desligado após crash — detectar snapshot órfão. |
| `MAN-07` | `[ ]` | P0 | Segurança térmica e limites: validar faixas de PL1/PL2/Dynamic Boost/Temp Target, temperatura mínima/máxima da curva, PWM coerente, não permitir curvas perigosas (ex.: 0% em 90+ °C), confirmar risco e exibir monitoramento durante teste. | Valores fora da faixa são rejeitados; aplicar mostra confirmação com resumo; se temperatura/ventoinha indicar risco, UI alerta; restaurar padrão sempre disponível; nenhum overclock/gravação de firmware não validado. | Faixas observadas: PL1/PL2 28–135 W, Dynamic Boost 5–25, Temp Target 75–87 °C; valores altos aumentam calor/ruído. Não copiar limites do print sem validar. |
| `MAN-08` | `[ ]` | P1 | Testes/documentação do Modo manual: testes de snapshot/rollback com mocks, roteiro de hardware (aplicar, medir ventoinhas/temperaturas, sair e restaurar), registro em `docs/` e atualização da UI. | Testes unitários/estáticos passam; roteiro manual valida restauração de curvas/atributos e ausência de conflito com asusd; documentação explica limites e como sair do modo manual com segurança. | Não executar testes destrutivos automaticamente; usar `--dry-run`/mocks para atributos. |

### 5.7 Frente 7 — Sidebar, Exibição, Bateria e Utilidades (acabamento)

| ID | Status | Prio | Descrição | Critério de aceite | Notas/risco |
|---|---|---|---|---|---|
| `EXT-01` | `[ ]` | P1 | Revisar textos, ícones e agrupamento final da sidebar conforme seção 1.2 (Início, Notebook, Exibição, Bateria, Utilidades). | Todos os itens levam a páginas funcionais; nenhum item “morto” ou duplicado; rótulos em pt-BR coerentes; ícones genéricos com fallback. | Depende de NAV-01/NAV-05; atualizar README, design doc e screenshots. |
| `EXT-02` | `[ ]` | P1 | Garantir que a Bateria continue sendo extensão TUF (carga, perfis, Eco no boot, política automática, RTX) e que o brilho permaneça apenas em Tela e brilho. | Nenhum controle de brilho na Bateria/Home; links para Notebook/Tela e brilho quando úteis; estados Eco/política continuam corretos. | `ECO-01/02/03` já existem; revisar copy de D3cold/Eco após GPU-05. |
| `EXT-03` | `[ ]` | P2 | Definir se a página `Definições` (tema claro/escuro/sistema, página inicial, sobre) entra no escopo. | Se implementada: preferências do usuário persistentes, sem root, acessíveis e testadas; se não, registrar decisão no doc de design. | Print 13 é simples; priorizar as 8 frentes antes deste refinamento. |
| `EXT-04` | `[ ]` | P1 | Atualizar README, `docs/design-armoury-gpt-6-luna.md`, `docs/software.md`, `docs/verificacao-futura.md` e capturas para a nova navegação/funcionalidades, sem assets proprietários. | Documentação descreve navegação real, comandos/arquivos de estado, riscos e como reverter; capturas novas não contêm ícones/imagens proprietárias; links quebrados? não. | Manter `icons-original/` e `img-original-preview/` fora do git; conferir `git status` antes de commitar. |
| `EXT-05` | `[ ]` | P1 | Ajustar empacotamento/instalação: incluir novos scripts, units systemd (RGB boot, Modern Standby), permissões do helper, Flatpak host (`flatpak-spawn --host pkexec`) e documento de desinstalação/reversão. | `asustuf-build-all` compila tudo e inclui validações dos novos scripts; instalação/Flatpak encontram scripts e units; helper executa comandos novos; `git status` limpo após build. | Flatpak ainda não teve build real validado (ver `docs/verificacao-futura.md`); testar comunicação com daemon do host e abertura de logs. |

### 5.8 Frente 8 — Qualidade, testes e documentação (transversal)

| ID | Status | Prio | Descrição | Critério de aceite | Notas/risco |
|---|---|---|---|---|---|
| `QA-01` | `[ ]` | P0 | Ampliar verificações estáticas: incluir `bin/asustuf-cpu-cores`, `bin/asustuf-keyboard-rgb`, `bin/asustuf-display-mode` no `py_compile`/self-tests de `asustuf-build-all` e `asustuf-final-test --static`; adicionar testes Rust de `processes.rs` e novos helpers. | `./bin/asustuf-build-all` e `./bin/asustuf-final-test --static` terminam sem FAIL; `cargo test --manifest-path daemon/Cargo.toml` passa; nenhum teste toca hardware real. | Hoje os 3 scripts untracked não estão no build; `processes.rs` não está declarado. |
| `QA-02` | `[ ]` | P0 | Criar/atualizar roteiro de validação em hardware por frente (com passos, comandos de leitura, resultado esperado e reversão) e registrar em `docs/verificacao-futura.md`/`docs/resultados-finais.md`. | Roteiro cobre P/E, touchpad, tecla AC, Modern Standby (AC e bateria), sync de energia, 60 Hz no Eco, RGB/boot, memória, GPU/processos, Modo manual e restauração; evidências registradas. | Testes de suspensão/MUX/CPU podem exigir reboot e confirmação; não rodar em lote sem supervisão; respeitar guardas de `docs/pendencias-tecnicas.md`. |
| `QA-03` | `[ ]` | P0 | Validar UI em uso real e offscreen: `--smoke-test`, capturas das novas abas, navegação por teclado, estados de erro/offline do daemon e sincronização após ações externas. | UI sem avisos QML; todas as abas renderizam com dados reais e com daemon parado; ações refletem em até ~12 s; nenhuma ação perigosa sem confirmação; screenshots revisadas. | Atualizar `bin/asustuf-control`/flags de screenshot se necessário; não incluir assets proprietários nas capturas versionadas. |
| `QA-04` | `[ ]` | P1 | Revisão de segurança do helper/daemon: validação de argumentos, caminhos fixos, sem shell injection, D-Bus de sessão com validação de tipos/UID, estado atômico, permissões de arquivos, backups e logs sem segredos. | Checklist de segurança revisado; testes negativos (faixas inválidas, PIDs protegidos, raiz ausente, sysfs ausente, JSON corrompido) retornam erro seguro; nenhum comando privilegiado aceita string arbitrária. | Especial atenção a `pkexec`/Flatpak e à execução de `kscreen-doctor`/KWin D-Bus com ambiente de usuário correto. |
| `QA-05` | `[ ]` | P1 | Revisão de desempenho e concorrência: polling do daemon/UI, chamadas `nvidia-smi`/`asusctl`/`kscreen-doctor`, locks de ações simultâneas (ex.: trocar GPU enquanto aplica RGB/Modo manual), histórico do monitor. | Sem loops de CPU em repouso; ações concorrentes retornam “ocupado”/fila coerente; timers pausam com janela oculta; sem vazamento de memória perceptível. | Usar debounce/locks no daemon; não segurar `busy` global indefinidamente. |

---

## 6. Riscos e mitigação

| Risco | Onde aparece | Mitigação obrigatória |
|---|---|---|
| **Derrubar a sessão ao liberar memória/parar GPU** | MEM-03/MEM-04/GPU-04 | Lista de proteção por nome + UID + ancestrais/session leader + PID≤1; nunca encerrar KWin/Xwayland/Plasma/DBus/systemd/pipewire/portais/TUF Control; confirmação explícita; somente `SIGTERM`; nunca “Parar tudo” inclui protegidos. |
| **Desligar CPU errada ou deixar CPU0 offline** | CFG-01 | Descoberta dinâmica por `thread_siblings_list`; nunca escrever em CPU sem arquivo `online`; mínimo 1 P-core; ordem de escrita; validar retorno; modo teste com sysfs falso; não persistir no boot por padrão. |
| **Hotplug de CPU falhar/instabilidade térmica** | CFG-01 | Exibir erro do kernel/helper; permitir reverter; aviso de desempenho/calor; testar 4/2 e 6/4 com carga; não usar em política automática/Eco sem validação. |
| **Touchpad não refletir no KDE** | CFG-02 | Usar D-Bus oficial do KWin 6.8.4 (`/modules/kded_touchpad`), ler `InputDevice.enabled`; fallback por atalhos; ambiente sem KWin mostra indisponível; nunca usar root para D-Bus de sessão. |
| **Tecla AC não existir/emitir outro código** | CFG-04 | Validar com `evtest`/`libinput debug-events`; se não houver evento, desabilitar o item com explicação; backup do atalho anterior; não simular toggle. |
| **Modern Standby não hibernar ou não retomar** | CFG-05 | Preflight de swap/resume/initramfs/`mem_sleep`; testar primeiro com atraso curto em AC; manter fallback `suspend`; nunca ativar por padrão; bloquear em MUX dGPU/Ultimate; documentar que é `suspend-then-hibernate`, não Windows Modern Standby. |
| **Conflito PowerDevil/logind na tampa** | CFG-05 | Inventariar `powerdevilrc`/`logind.conf.d`; escolher um caminho suportado (ação explícita, `HandleLidSwitch`, ou configuração do PowerDevil se suportar); testar tampa em AC e bateria; reversão remove apenas o que foi criado. |
| **Loop de escrita entre PPD, asusd e TUF Control** | CFG-06/MAN-06 | Dono único por transição; backup das flags; desabilitar troca automática do asusd ou usar apenas PPD enquanto sync ativo; locks/debounce; estado efetivo derivado de leitura após ação; testar AC↔bateria repetidas vezes. |
| **Suspensão/MUX dGPU causar Xid** | CFG-05/GPU-05 | Reutilizar guardas de `docs/pendencias-tecnicas.md`; bloquear/avisar suspensão em Ultimate/MUX dGPU; não oferecer D3cold a quente; validar em hardware com painel na iGPU. |
| **60 Hz preso fora do Eco ou aplicado no monitor errado** | CFG-07/GPU-06 | Escolher somente painel interno `eDP-1/eDP-2`; salvar modo anterior; restaurar em saída/erro/desligamento de política; reconsultar `kscreen-doctor -j` após MUX; lock contra concorrência; status de falha visível. |
| **`kscreen-doctor` via root não acessa a sessão** | CFG-07 | Executar no daemon de sessão (usuário) ou com `runuser` + ambiente Wayland/DBus; nunca no helper root sem ambiente; testar em sessão real e em Flatpak. |
| **RGB gravar na flash da BIOS sem querer** | LGT-01/05/06 | `cmd=1`/`--persist` fora do fluxo comum e oculto/avançado com aviso; aplicar no boot via `apply-saved` (cmd 0) + systemd/udev; confirmar que o script não usa persist por padrão. |
| **Efeito RGB não corresponder ao esperado** | LGT-04 | Validar cada modo no hardware; tratar estroboscópio conforme resultado real; estado da UI vem do JSON persistido, não de leitura do hardware; documentar limitações. |
| **`kbd_rgb_state` mal interpretado** | LGT-01/04 | Corrigir `shutdown`→`keyboard` conforme índice do kernel; validar bits/efeito antes de expor UI; manter flags fora do fluxo comum. |
| **RGB não reaplicar no boot** | LGT-05 | Ordem após `asus-nb-wmi`/LED class; unit oneshot/udev com condição e log; falha não bloqueia boot; opção opt-in e reversível. |
| **`nvidia-smi` acordar dGPU em Eco/D3cold** | GPU-03/MON-01/04 | Não chamar `nvidia-smi` quando estado indicar D3cold/Eco/bateria sem GPU ativa; timeout e cache; mostrar “GPU desligada/em economia”; monitorar sem quebrar Eco. |
| **Parar processo gráfico essencial em Ultimate** | MEM-04/GPU-04 | KWin/Xwayland/Plasma/TUF Control na lista de proteção; validar UID/ancestrais; confirmar e listar nomes; nunca “Parar tudo” cego; não descarregar driver. |
| **Lista de GPU incompleta** | GPU-03 | Combinar `nvidia-smi --query-compute-apps` + `/proc/<pid>/fd` (`/dev/nvidia*`) e documentar cobertura; mostrar “memória GPU indisponível” quando não vier do nvidia-smi. |
| **Modo manual sobrescrito pelo asusd/política ou travado após crash** | MAN-05/MAN-06 | Snapshot/estado atômico; detectar snapshot órfão no boot; bloquear tuning/auto enquanto ativo; restaurar flags/curvas originais; botão “Restaurar padrão” sempre acessível; rollback em erro. |
| **Modo manual causar superaquecimento/dano** | MAN-02/03/07 | Limites de faixa, validação de curva, proibir 0% em alta temperatura, confirmação, monitoramento visível, rollback; não prometer overclock de GPU sem validação; não gravar BIOS/flash. |
| **Snapshots/estados corrompidos** | CFG-08/LGT-01/MON-01 | JSON validado, escrita atômica (tmp + fsync + rename), backup, mensagens de erro sem traceback, restauração segura; não gravar estado parcial em erro. |
| **Conflito de atalhos do usuário** | CFG-04 | Backup do atalho anterior antes de alterar; restauração pelo botão; nunca alterar `kglobalshortcutsrc` sem notificar KGlobalAccel; não requer root. |
| **Exposição de termos/telas técnicas ou dados pessoais** | Seção 4.4/QA-04/MON-03 | Páginas comuns sem `D3cold`/`cardwire`/`s2idle`/PIDs/JSON; diagnóstico em Avançado; logs sem segredos; exportação revisada. |
| **Build/empacotamento esquecerem novos scripts/units** | EXT-05/QA-01 | Incluir no `build-all`, self-tests, instalação, Flatpak; testar `asustuf-final-test --static` e build real; conferir `git status`. |

---

## 7. Validação e testes

### 7.1 Automáticos (sem root / sem hardware real)

- `./bin/asustuf-build-all` — deve compilar ferramentas C, daemon/helper Rust
  e UI Qt6/QML, além de validar os novos scripts Python (`py_compile`).
- `./bin/asustuf-final-test --static` — self-tests existentes + novos
  self-tests; deve terminar com **0 FAIL**.
- `cargo test --manifest-path daemon/Cargo.toml` — testes unitários de
  `lib.rs`, `processes.rs` (parsing, proteção, UID), helpers de estado e
  validações.
- Self-tests dos novos scripts com ambiente isolado:
  - `ASUSTUF_CPU_SYSFS=<tmp>` para `asustuf-cpu-cores`;
  - `ASUSTUF_KBD_RGB_SYSFS=<tmp>` e `ASUSTUF_STATE_DIR=<tmp>` para
    `asustuf-keyboard-rgb`;
  - mocks de `kscreen-doctor -j`/ambiente para `asustuf-display-mode`
    (não aplicar modo real em CI).
- UI: `--smoke-test` e capturas offscreen (1440×900 e, se possível,
  2560×1440/escala 1.2) das novas abas e estados vazios/erro; nenhum aviso
  QML; verificar que `icons-original/` ausente usa fallback genérico.
- Testes de regressão: ações antigas (GPU/MUX, áudio, perfis, brilho,
  GameVisual) continuam funcionando após a reorganização da navegação.

### 7.2 Manuais / hardware (com supervisão e reversão)

| Frente | Roteiro mínimo | Critério de sucesso |
|---|---|---|
| CPU P/E | `asustuf-cpu-cores status`; aplicar 4 P / 2 E e voltar a 6/4; verificar `online`/`lscpu`. | Contagens corretas, CPU0 sempre online, sistema estável, reversão OK. |
| Touchpad | Alternar no KDE via TUF Control; ler `InputDevice.enabled`; testar toque. | Desliga/liga imediatamente e estado refletido; sem root. |
| Tecla AC | Capturar evento com `evtest`/`libinput debug-events`; mapear para TUF Control; restaurar anterior. | Tecla abre o TUF Control; restauração devolve o atalho anterior. |
| Assistente de Suspensão | Pré-requisitos OK; atraso curto (2 min) em AC e depois bateria; fechar tampa/suspender; acordar. | Hiberna após o tempo, retoma com sessão íntegra; disable remove drop-in. Testar somente fora de Ultimate/MUX dGPU. |
| Sync de energia | Alternar Quiet/Balanced/Performance com PPD/plataforma; conferir `powerprofilesctl get`, `platform_profile`, EPP; alternar AC↔bateria repetidas vezes. | Mudança coerente, sem loop, reversível ao desativar. |
| 60 Hz no Eco | Entrar no Eco e conferir `kscreen-doctor -o`; sair e conferir restauração (165 Hz ou anterior); testar com Eco no boot/política. | Painel interno em 60 no Eco e restaurado fora; externo intacto; erro visível se falhar. |
| Memória | Abrir aba, selecionar app descartável (ex.: `sleep`/navegador de teste), confirmar; tentar selecionar protegidos. | Lista correta, protegidos não elegíveis, SIGTERM encerra só o selecionado, resultado exibido. |
| GPU/processos | Abrir aba com GPU ativa e em Eco; alternar modos; parar app de teste. | Lista correta, modos e confirmações preservados, Eco não é acordado por polling, parada não derruba compositor. |
| Iluminação | Testar Estático/Intermitente/Ciclo/Estroboscópio (se validado), cores, velocidades, brilho 0–3; salvar, reiniciar com “Aplicar ao iniciar” e desativar; conferir que flash não foi usada. | Efeitos visíveis correspondem à UI; estado persiste; boot reaplica sem `cmd=1`; reset restaura padrão. |
| Monitor | Abrir aba, observar gráficos sob carga, memória, ventoinhas, GPU; desligar GPU em Eco; abrir logs/exportar. | Gráficos reais e suaves, sem inventar zero, sem acordar dGPU, exportação legível. |
| Modo manual | Aplicar curva/PL de teste segura; observar temperaturas/ventoinhas; sair e conferir curvas/atributos originais; simular falha. | Snapshot/rollback exatos, sem conflito com asusd/política, aviso térmico e restauração funcionando. |

### 7.3 Critério de conclusão por item

Um item só pode ser marcado `[x]` quando:

1. código está **commitado** (não apenas no working tree);
2. possui teste automatizado ou justificativa documentada de por que é
   somente hardware;
3. critério de aceite foi verificado (idealmente com registro em
   `docs/verificacao-futura.md` ou `docs/resultados-finais.md`);
4. não introduziu regressão nas páginas/funcionalidades existentes;
5. documentação do usuário (README/design/software) foi atualizada quando a
   mudança afeta navegação, comandos ou riscos.

---

## 8. Ícones proprietários, assets e licenciamento

- O repositório **não deve versionar** ícones, imagens, fontes ou capturas
  extraídas do Armoury Crate/ASUS. O `.gitignore` já ignora:
  - `ui/qml/icons-original/` — SVGs originais usados apenas para prévia local;
  - `docs/img-original-preview/` — capturas locais com esses ícones.
- `AppIcon.qml` deve continuar com fallback genérico do tema
  Breeze/Kirigami quando a pasta local não existir ou o arquivo falhar
  (`backend.iconsOriginalAvailable` + `Image.Ready`).
- Capturas versionadas em `docs/img/` e qualquer screenshot futuro devem ser
  gerados com os ícones genéricos/fallback; revisar visualmente antes de
  commitar e **nunca** usar `git add -f` nos caminhos ignorados.
- Ilustrações do notebook/Home, gráficos e ícones de novas abas devem ser
  desenhados no projeto (QML/Canvas/SVG próprio) ou usar ícones genéricos;
  não copiar arte do Armoury Crate nem logos ASUS.
- Textos de UI em pt-BR próprios, sem copiar textos literais do locale
  pt-PT do print (“Libertar”, “ecrã”, “Definições”, “corrente”); usar
  “Liberar”, “tela” etc., respeitando a nomenclatura pedida para a página
  “Definições do sistema”.

---

## 9. Ordem sugerida de implementação

1. **Base de navegação e contratos:** NAV-01..NAV-05, NAV-09; D-Bus
   `GetSystemSettings`/métodos de leitura e estados; corrigir rotas antigas.
2. **Fundações já iniciadas:** revisar/commitar scripts de CPU, RGB e display
   mode, `processes.rs`, helper; incluir em `build-all`/testes (`QA-01`).
3. **Configuração do sistema:** CFG-01 (CPU), CFG-02 (touchpad), CFG-04
   (tecla AC); em seguida CFG-06 (sync), CFG-07 (60 Hz no Eco), CFG-05
   (Modern Standby) com pré-requisitos/reversão; CFG-08/09.
4. **Memória e Desempenho da GPU:** MEM-01..MEM-05; GPU-01..GPU-07
   (incluindo **Otimizado** e processos), reutilizando proteções comuns.
5. **Iluminação:** LGT-01..LGT-07 (validar hardware antes de fechar UI).
6. **Monitor de recursos:** MON-01..MON-05 (histórico/CPU real/logs).
7. **Modo manual:** MAN-01..MAN-08 (por último entre as funcionalidades,
   pois depende de contratos de perfil/energia e proteção contra conflitos).
8. **Acabamento e documentação:** EXT-01..EXT-05, QA-02..QA-05, capturas e
   README.

## 10. Decisões abertas (confirmar antes de codar)

- Nome/título final da página do notebook: manter **“Definições do
  sistema”** (pedido/print) ou usar “Configurações do sistema” na UI?
- Comportamento do “Assistente de Suspensão Moderno” com a tampa: alterar
  o PowerDevil/logind para `suspend-then-hibernate` ou oferecer botão
  explícito no TUF Control?
- Dono único da sincronização de energia: TUF Control escreve PPD/EPP e
  desliga troca automática do asusd, ou delega ao PPD/asusd? Qual o padrão
  ao desativar?
- “Otimizado” deve ativar automaticamente a política automática (com
  confirmação) ou apenas explicar/levar à Bateria?
- Modo manual: apenas sessão (restaura ao sair/reboot) ou opção opt-in de
  persistir no boot?
- O “Tecla Windows” (bloquear Super) será implementado ou exibido como
  indisponível? Qual mecanismo no KDE Wayland 6.8.4?
- A página `Definições` (tema claro/escuro/página inicial) entra nesta
  entrega ou fica para depois?
- “Tecla AC”: confirmar no FX507VV qual evento físico a tecla emite e qual
  atalho exatamente está hoje associado a `asusctl`.

---

## 11. Status após a implementação (29/12/2026)

> Estado do working tree após a rodada de implementação que sucedeu o commit
> base `86fd69a`. Os itens abaixo foram validados com build, testes, capturas
> offscreen sem avisos QML e testes reais reversíveis em hardware; detalhes
> das decisões tomadas estão nas notas.

### Concluído `[x]`

- **NAV-01/03/04/05/06/09:** sidebar reorganizada em **Início**, **Dispositivos → Notebook FX507VV**, **Exibição** (GameVisual, Tela e brilho), **Energia → Bateria** e **Utilidades** (Aparência, Sistema, Atualizações). A página do notebook tem as 6 abas internas do print (Configuração do sistema, Memória, Desempenho da GPU, Iluminação, Áudio, Monitor de recursos); Áudio/GPU saíram da sidebar; Desempenho virou perfis no Início + automação em Configuração + monitor; rotas antigas atualizadas. Decisão: mantido o título **“Definições do sistema”**.
- **Aparência do aplicativo (nova):** página **Utilidades → Aparência** com troca de **Fundo**, **Texto** e **Detalhes**; paleta derivada automaticamente (painéis, bordas, textos secundários, estados e foco, com adaptação para fundo claro/escuro) em `ui/theme.h`/`ui/theme.cpp`; 6 paletas prontas (Padrão, Meia-noite, Floresta, Vinho, Sépia, Papel), cores sugeridas e seletor visual reutilizável `ui/qml/ColorWheelPicker.qml` com **círculo de cores** (matiz/saturação) + **barra de brilho (valor)**, pré-visualização ao vivo (grava só ao soltar) e sem exigir código hexadecimal (mostra o hex apenas como leitura). O mesmo seletor substituiu o campo hex/swatches na **cor do RGB do teclado** (aba Iluminação), mantendo o brilho do teclado 0–3 separado do brilho da cor. Tema original escuro âmbar é o padrão exato (`#101010`/`#F2F2F2`/`#FFB000`, derivados idênticos aos anteriores) e **Restaurar padrão** volta a ele. Persistência em `~/.config/asustuf/asustuf-control.conf` (`[appearance]`, QSettings). Em tema personalizado os ícones simbólicos do KDE substituem os SVGs originais locais (mantém contraste; no padrão nada muda). Testado: Theme unitário (padrões exatos, derivação, preview/commit, recarga e reset), capturas offscreen sem avisos QML de todas as 8 páginas, do diálogo manual nas 3 abas, de Aparência (padrão/Meia-noite) e de Iluminação no modo Estático, temas padrão/Meia-noite/Papel; UI/daemon reiniciados com o backend reinstalado (`install-host` agora copia `theme.cpp/h`).
- **NAV-02:** ilustração do notebook e botão **Definições** na Home abrem a aba Configuração do sistema.
- **CFG-01:** núcleos P/E via `bin/asustuf-cpu-cores` + helper `cpu-cores` + card/Stepper na aba; testado em hardware ida e volta **6/4 → 4/2 → 6/4** (`online` conferido, CPU0 preservada). Cache de topologia em `/var/lib/asustuf/cpu-topology.json` evita regressão quando CPUs estão offline.
- **CFG-02:** touchpad via KWin D-Bus (`org.kde.touchpad.enable/disable`, leitura em `org.kde.KWin.InputDevice.enabled`), D-Bus `SetTouchpad` + card; testado desligar/ligar e estado refletido.
- **CFG-05 (parcial funcional):** “Suspensão assistida” opt-in via helper `modern-standby`: preflight (disk/resume/cmdline/swap), drop-in em `/etc/systemd/sleep.conf.d/10-asustuf-modern-standby.conf` (`AllowSuspendThenHibernate=yes`, `HibernateDelaySec=60min`) + `/etc/systemd/logind.conf.d/10-asustuf-modern-standby.conf` (tampa/tecla), reload do logind e reversão. Testado enable/disable e limpeza; **hibernação real (suspender e retomar) ainda não testada**.
- **CFG-06:** “Sincronização do modo de energia” = política automática AC↔bateria existente, exposta em Configuração; helper `power-sync enable` ativa a policy e aplica agora; testado enable/disable com remoção da unit.
- **CFG-07:** `bin/asustuf-display-mode` + D-Bus `SetDisplayRefresh`/`ApplyEcoRefresh` + helper `eco-refresh` + card “60 Hz no modo Eco”; testado 165 → 60 → 165 em hardware; a regra entra no snapshot e é aplicada após ações de cardwire/eco/policy. **Transição Eco real completa (com MUX/cardwire e reboot) ainda recomendada para validação**.
- **MEM-01..05:** `daemon/src/processes.rs` (10 testes) + D-Bus `GetMemoryProcesses`/`ReleaseProcesses` + aba Memória com tabela, seleção, selecionar todos, confirmação e SIGTERM protegido; `asustuf-control` incluído na lista de críticos. Testes `cargo test` 17/17.
- **GPU-01..06:** aba Desempenho da GPU com 4 cartões (Ultimate/Standard/Eco/Otimizado), avisos/roteamento e Eco no boot; “Otimizado” mapeia para a política automática (`power-sync`) sem criar 4º modo de hardware; processos via `GetGpuProcesses` (nvidia-smi + `/proc` fd), com guarda D3cold, atualizar, parar selecionados e **Parar tudo** com confirmação; `nvidia-smi` retornou o Python/Comfy e varredura `/proc` complementou processos gráficos. (Atualizado na rodada 6: modos mutuamente exclusivos, gpu-mode, auto-MUX em jogos no Otimizado e Eco na bateria.)
- **LGT-01..03/06:** `bin/asustuf-keyboard-rgb` + helper `keyboard-rgb` + snapshot/status + aba Iluminação (Estático/Intermitente/Estroboscópio/Ciclo de cor, cor escolhida em círculo de cores + brilho da cor via `ColorWheelPicker`, tempo, brilho do teclado 0–3). Testado em hardware estático âmbar/brilho 2 e restauração para brilho 0; nenhuma gravação em flash (`cmd=0`). O índice real do kernel nesta máquina é `cmd boot awake sleep shutdown` (conferido em `kbd_rgb_state_index`).
- **AUD-01:** aba Áudio migrada com Easy Effects, bypass e presets de saída/microfone; layout verificado offscreen.
- **MON-02:** aba Monitor de recursos com gráficos de histórico local (CPU/RAM), temperaturas, ventoinhas, estado da GPU, processos e atalhos de logs/verificação.
- **MAN-01/02/03/05/07 (implementado):** botão **Modo manual** apenas no Início, com **um manual por modo** (Silencioso/Equilibrado/Desempenho): estado em `/var/lib/asustuf/manual-mode.json` (`version: 2`, `profiles.<Modo>`), cada modo com seus valores (PL1/PL2 28–135 W, Dynamic Boost 5–25 W, Temp. alvo 75–87 °C) e **par de curvas de ventoinha CPU/GPU de 8 pontos** (temperatura × % via `asusctl fan-curve`, toggle de curva personalizada por ventoinha, gráfico e validação de ordem/100% no fim; temperaturas não decrescentes aceitas como nos padrões do asusd). Aplicar em um modo não ativa o manual dos outros; trocar de modo via helper `profile set` reaplica o manual do modo destino se ativo e restaura os padrões do asusd (tuning) se inativo; o tuning do asusd fica pausado somente enquanto o manual do modo atual está ativo. Testado em hardware: Quiet manual 35/65/25/80 com curvas, troca para Balanced (manual desativado, attrs padrão 40/70/25/80, tuning ativo), volta para Quiet (reaplica manual, tuning pausado), reset restaurando 40/70/25/80 e curvas originais exatas do Quiet, e reaplicação do manual. Observação: troca de perfil feita por fora do helper (asusctl direto) não passa pela reaplicação automática.
- **Senha a cada ação (polkit):** `sudo ./bin/asustuf-install-host` instala backend root-owned em `/usr/local/lib/asustuf-armoury`, unit de usuário e regra `/usr/share/polkit-1/rules.d/50-asustuf-helper.rules` que libera **apenas** o helper instalado para usuários locais ativos do grupo `wheel`; `backend.cpp` passa a executar o helper diretamente via `pkexec` (sem `/usr/bin/env` na frente, para a regra reconhecer o programa; sem `--root` vindo da UI) e prefere a raiz instalada. Testado: `pkexec /usr/local/lib/asustuf-armoury/daemon/target/release/asustuf-helper manual status` respondeu em ~0,07–0,1 s sem autenticação; o checkout gravável continua exigindo senha (proteção contra escalonamento). Instalado também com `ASUSTUF_HOST_ROOT` para o Flatpak.
- **Freeze de ~0,7 s por ação corrigido:** além da senha, a UI bloqueava a thread gráfica em `backend.status()`/`backend.runHelper()` (GetStatus levava ~1,9 s com subprocessos sequenciais) e o helper tinha sleeps longos. O `GetStatus` agora roda as leituras independentes em paralelo (~0,6 s), e `backend.cpp` usa `QDBusPendingCallWatcher`/`QEventLoop` e `QProcess` com `QEventLoop` para não congelar a janela enquanto espera o daemon/helper (o texto de progresso aparece e a janela continua repintando); o guard `busy` evita ações concorrentes.
- **Ajustes de layout e textos (rodada 5):** barra de abas das Definições do sistema com os 6 itens dividindo a largura igualmente (fonte reduz automaticamente se necessário), altura maior e texto com respiro; cards de Configuração do sistema reorganizados em 3 + 2 larguras iguais (sem buraco à direita), "Suspensão assistida" com texto curto sem sobreposição e bloco "Sobre a suspensão assistida" compacto que cabe na tela de 1440×900; no Início o cartão "Modo de operação" estica/fixa no rodapé seguindo a altura da janela (testado em 1440×900 e 1440×720); indicador "Serviço conectado" removido da barra lateral (o aviso de erro do topo continua); na aba Desempenho da GPU os diagramas Tela→Intel→RTX foram substituídos por explicações em texto simples por modo e o cartão "Painel atual" ficou textual; removidos termos "ao vivo"/jargão de depuração (inclui colunas PID e menções a SIGTERM), textos do Monitor e da suspensão simplificados. Capturas genéricas e README/software atualizados; 8 páginas + abas sem avisos QML.
- **Modos de GPU separados + modo Otimizado (rodada 6):** `gpu-mode status|set <ultimate|standard|eco|optimized>|auto-mux <dgpu|igpu>` no helper; escolher Ultimate/Standard/Eco desliga a política automática antes de aplicar o modo, e Otimizado ativa a política. UI derivada com flags exclusivas (`optimizedActive/ultimateActive/ecoActive/standardActive`) — só um cartão fica "EM USO" (corrigido: Otimizado não marca mais Standard). Semântica: Ultimate = dGPU conduz o painel; Standard = iGPU conduz o painel o tempo todo (dGPU renderiza sob demanda, inclusive em jogos); Eco = dGPU bloqueada; Otimizado = na bateria age como Eco (iGPU + Quiet + cardwire Integrated) e na tomada fica na base Standard, com o vigia do daemon movendo o MUX para a dGPU quando há uso sustentado de GPU (≥15% ou ≥600 MiB com ≥3%) e devolvendo à iGPU após ociosidade (4 amostras; cooldown 60s em falha). Núcleo de detecção `OptimizedGameWatcher` testado (10 novos casos; `policy-daemon --self-test` 35 PASS); helper testado em transição real reversível Otimizado → Standard → reativar política (perfil preservado). Pesquisa em fóruns (DeepSeek): Otimizado oficial = Eco na bateria + Standard na tomada; auto-MUX por jogo é comportamento estilo Advanced Optimus, implementado aqui com o MUX ao vivo experimental do FX507VV — validação com jogo real e suspensão ainda pendente.
- **Iluminação do teclado com sliders de pontos (rodada 6):** novo `ui/qml/StepSlider.qml` (linha pontilhada, marcador arrastável e nomes abaixo de cada ponto) substituiu os botões de Tempo (Lento/Médio/Rápido) e Brilho do teclado (Off/Baixo/Médio/Alto); cor segue no `ColorWheelPicker` (círculo + brilho da cor). Captura da aba Iluminação atualizada sem avisos QML.
- **Detector de jogos no modo Otimizado (rodada 7):** novo `bin/asustuf-game-detect` (instalado também em `/usr/local/bin/asustuf-game-detect`) na rodada 8 foi movido para a aba Jogos; na rodada 7 ficou inicialmente no vigia do daemon (depois removido). Reconhece Hytale (`HytaleClient` no Flatpak, sem contar o launcher), Steam/Proton (sessão `reaper SteamLaunch AppId=...`, `SteamAppId`/`SteamGameId`/`STEAM_COMPAT_DATA_PATH`, prefixo `compatdata/<appid>/pfx`, appmanifest/bibliotecas; DMC5 601150), Lutris (`pga.db` + YAML com exe/prefixo + `LUTRIS_GAME_UUID`; NFS Carbon/Most Wanted/U2), jogos nativos/AppImage com `.desktop Categories=Game` (emuladores ignorados), recompilados conhecidos (SoH/`soh`/`soh.elf`, 2Ship/`2s2h.elf`, Zelda64 Recompiled, SM64, DK64, Star Fox 64, Perfect Dark, re3/reVC/reLCS, OpenGOAL; Flatpaks `com.shipofharkinian.soh`/`.twoship`) e RecompLauncher (`RECOMPLAUNCHER`/`RECOMPLAUNCHER_DATA`, ignorando launcher/updater/crash). Serviços Wine/`steamwebhelper`/`pressure-vessel`/launchers abertos não contam; fallback de uso de GPU permanece para jogos desconhecidos. Jogo reconhecido move para dGPU na 1ª amostra, mantém enquanto existir e volta após histerese de 4 amostras. Testes: `asustuf-game-detect --self-test` 13 PASS (Hytale launcher/cliente, DMC5 serviços Wine vs jogo real/loader/reaper, Lutris, desktop/emulador, recompilados, RecompLauncher, flatpaks), `asustuf-policy-daemon --self-test` 41 PASS, teste com processos sintéticos reais em `/proc` detectou Hytale, DMC5, NFS U2, 2Ship, RecompLauncher e ignorou launchers; tempo ~20 ms/consulta no daemon após cache. Pesquisa complementar (agente DeepSeek): `reaper`/Steam, `LUTRIS_GAME_UUID`, `RECOMPLAUNCHER`, flatpaks SoH/2Ship e armadilhas de `wineserver`/helpers.
- **Detector na aba Jogos (rodada 8 — substitui o vigia no daemon):** o `asustuf-policy-daemon` voltou a cuidar somente de AC↔bateria (sem varredura de processos em segundo plano; self-test 22 PASS). O detector `bin/asustuf-game-detect` ganhou `--installed`, `--added --config` e config `~/.config/asustuf/armoury/games.json`; `asustufd` expõe `GetInstalledGames`, `GetAddedGames`, `SaveAddedGames`, `DetectAddedGames` (Rust + backend C++). Nova página **JOGOS → Jogos** na barra lateral: procura instalados sob demanda (Steam/Proton DMC5, Lutris NFS Carbon/Most Wanted/U2, Hytale, `.desktop`, Flatpaks/recompilados), permite adicionar/remover e adicionar por executável (`FileDialog` + caminho manual), mostra status dos adicionados em execução e explica que não há serviço em segundo plano. Com Otimizado ativo, TUF Control aberto e na tomada, a UI verifica somente os adicionados a cada 5 s e chama `gpu-mode auto-mux dgpu/igpu` (histerese 2 verificações; sem adicionados/na bateria o timer nem chama o detector). Testes: `asustuf-game-detect --self-test` 16 PASS (inclui lista de instalados e filtro de adicionados/executável custom), `policy-daemon --self-test` 22 PASS, D-Bus Save/Get/Detect validados (2 adicionados, 0 em execução), captura da nova aba com os 5 instalados reais; `final-test --static` 22 PASS; `cargo test` 17/17.
- **Heroic Games Launcher no verificador (rodada 9):** `asustuf-game-detect` lê `~/.var/app/com.heroicgameslauncher.hgl/config/heroic` (e `~/.config/heroic`): Epic/`legendaryConfig/legendary/installed.json`, GOG/Amazon (`gog_store`/`nile_store`/`store_cache`), `sideload_apps/*.json` e `GamesConfig/<app>.json` (`winePrefix`). Detecta execução por `HEROIC_APP_NAME`/`HEROIC_GAME_APP_NAME`/`HEROIC_GAME_TITLE`/`HEROIC_GAME_PREFIX`, prefixo Wine, `install_path` ou executável (`HorizonChase.exe`, `SonicMania.exe`), ignorando o launcher Heroic. Lista real passou a mostrar 7 jogos: DMC5, Hytale, 3 NFS (Lutris), **Horizon Chase Turbo** e **Sonic Mania** (Heroic); novo rótulo "Heroic (Proton/Wine)" na aba Jogos. Testes: `game-detect --self-test` 18 PASS (Heroic instalado/detecção/launcher ignorado); captura da aba Jogos e README/software atualizados.
- **Ícones dos jogos na aba Jogos (rodada 10):** `asustuf-game-detect` passou a retornar `icon` por jogo instalado: capa do Steam (`appcache/librarycache/<appid>/library_600x900.jpg`), ícone da Heroic (`config/heroic/icons/<app>.jpg`), capa do Lutris (`coverart/<slug>.jpg`), ícone exportado do Flatpak (Hytale 256×256) e `Icon=` de `.desktop`; fallback genérico quando não há arte (ex.: Need For Speed Underground 2). Novo `ui/qml/GameIcon.qml` (42×42, cover crop, fallback `applications-games`) usado nas linhas de **Meus jogos** e **Jogos instalados**; `SaveAddedGames`/`GetAddedGames` preservam `icon`; `addGame` salva o ícone e a UI busca o ícone na lista instalada para jogos antigos sem esse campo. Self-test do detector 19 PASS (inclui ícones de Steam/Heroic/Lutris existentes); D-Bus Save/Get testado com `icon`.
- **Flatpak instalável e release v0.2 (rodada 11):** instalados `flatpak-builder` 1.4.12 e `org.kde.Sdk//6.11`; corrigido o manifesto para usar `qmake` do SDK (não há symlink `qmake6`); build real, exportação de repo e bundle `io.github.Turie_hermano.TufControl.flatpak` gerados, instalados com `flatpak install --user` e executados offscreen (`--screenshot`) contra o `asustufd` do host. Os ícones locais dos jogos não são legíveis dentro do sandbox; o daemon (`installed_games_list`/`added_games_read`/`added_games_save`) passou a embutir o ícone como `data:` URI (base64, até 4 MB) preservando `icon_path` para persistir o caminho no `games.json`; `GamesPage.qml`/`Main.qml` aceitam `data:` URI e salvam só o caminho. Testes: `cargo test` 18/18 (novo teste base64/data URI), D-Bus Save/Get com ícone data URI, screenshot dentro do Flatpak com os 7 jogos e ícones visíveis. Metainfo/PKGBUILD/Cargo atualizados para 0.2.0; captura e docs atualizadas; release `v0.2` publicada com o bundle Flatpak e `SHA256SUMS`.
- **Nomes corretos no Modo manual (rodada 12):** os quatro controles da aba **Energia** do Modo manual foram renomeados de rótulos técnicos abreviados para os nomes de gerenciamento de energia: **Limite de sustentação de energia da CPU** (`PL1/SPL • ppt_pl1_spl`, 28–135 W), **Limite de turbo da CPU** (`PL2/SPPT • ppt_pl2_sppt`, 28–135 W), **Incremento de força da GPU** (`Dynamic Boost • nv_dynamic_boost`, 5–25 W) e **Limite de temperatura da GPU** (`Thermal Target • nv_temp_target`, 75–87 °C). `Stepper.qml` ganhou `hint`, `unit` e `labelWidth` (valor com unidade W/°C e legenda técnica abaixo do nome); os atributos gravados e as faixas não mudaram. Texto explicativo atualizado e captura do Modo manual regenerada.
- **Ícones maiores na seleção de modos do Início (rodada 13):** os ícones dentro das caixas **Silencioso / Equilibrado / Desempenho** (`ui/qml/ProfileOption.qml`) passaram de 24×24 para 32×32 px (~35% maiores), mantendo o layout da faixa fixa do rodapé da Visão geral. Captura `docs/img/tuf-control-visao-geral.png` regenerada sem avisos QML.
- **Flatpak autossuficiente + teste de instalação limpa (rodada 14):** backup completo do estado anterior em `/home/turie/Backups/asustuf-armoury-backup-20261230-020714/` (host, wrappers, polkit, units, estados, configs/cache, dados do Flatpak e `RESTORE.sh`). O manifesto Flatpak passou a empacotar o backend do software (daemon/helper compilados, `bin/`, `driver/`, `packaging/`, `systemd/`, `tools/`, `docs/`, `gamevisual/`, `drm-lut`/`mk-icc`); `Backend::installHostBackend()` + botão **Instalar backend no sistema** + CLI `--install-host` executam o instalador incluído via `flatpak-spawn --host pkexec`, instalam root-owned em `/usr/local/lib/asustuf-armoury` e iniciam `asustufd.service` (com `daemon-reload`). Teste real: tudo removido (`/usr/local/lib/asustuf-armoury`, wrappers, polkit, units, `/var/lib/asustuf*`, configs/cache, Flatpak anterior) → `flatpak install --user` do bundle → app abriu mostrando aviso/botão → `--install-host` instalou e ativou o daemon → helper via pkexec, D-Bus, 7 jogos com ícones e 9 páginas + Modo manual sem avisos QML. O teste achou e corrigiu self-tests que falhavam no backend root-owned por tentarem escrever `__pycache__` em `/usr/local` (agora `PYTHONPYCACHEPREFIX` temporário em `policy-daemon`, `eco-boot`, `battery-test`, `night-lab`, `final-hardware-test`, `final-test` e `build-all`), virando 22/22 no `policy-daemon` e 22/22 no `final-test --static` instalado. Versão 0.3.0; novo bundle com `--runtime-repo` do Flathub e release `v0.3`.
- **Instalador de dependências: asusctl + Easy Effects + efeitos (rodada 15):** o instalador do Flatpak (`asustuf-install-host` via pkexec) passou a instalar `asusctl`/`asusd` via `pacman -S --needed --noconfirm asusctl` quando ausente **em hardware ASUS** (detecção por DMI; em não-ASUS emite aviso e não instala); o script de usuário `bin/asustuf-install-audio` instala `com.github.wwmm.easyeffects` pelo Flathub se faltar, copia os presets/IRS/autoload versionados em `audio/easyeffects/` para `~/.var/app/com.github.wwmm.easyeffects/data/easyeffects/` (backup dos diferentes em `~/.config/asustuf/backups/easyeffects-<data>/`) e inicia o serviço Easy Effects se estiver parado. `Backend::installAudioEffects()` + CLI `--install-audio` + botão **Instalar Easy Effects e efeitos** na aba Áudio; `--install-host` chama o instalador root e depois o de áudio, agregando warnings. Testes: backup dos presets em `/home/turie/Backups/asustuf-easyeffects-backup-20261230-022011/`; Easy Effects desinstalado e dados removidos → `--install-audio` reinstalou 8.3.3 pelo Flathub, copiou 12 arquivos, iniciou o serviço; teste de backup com preset alterado restaurou o original e guardou o antigo; `--install-host` atualizou o backend v0.4 com `audio/` e `asustuf-install-audio`, daemon ativo, self-tests 19/22/22 e `cargo test` 18/18.
- **Escopo não-ASUS / substituto do asusctl (nota de futuro):** o instalador não instala `asusctl` em hardware de outros fabricantes; o suporte atual é somente ASUS. Para o planejado **Acer Nitro V15** e outros, será necessário substituir o `asusctl`/`asusd` por uma camada de abstração por fabricante (perfis, ventoinhas, limites de CPU/GPU, RGB) e adaptar driver/MUX/detecção de hardware. Registrado em README, `docs/software.md` e `flatpak/README.md`.
- **Sessão administrativa isolada + fallback de MUX (rodada 17):** para manter usabilidade sem senha a cada ação, o primeiro comando administrativo via `pkexec asustuf-admin` inicia `asustuf-admin-session-<uid>.service` (systemd-run transiente) com `NoNewPrivileges`, `PrivateTmp`, `ProtectHome`, `ProtectSystem=strict` + `ReadWritePaths=/etc /var/lib /var/log /run`, `RestrictAddressFamilies=AF_UNIX AF_NETLINK`, `ProtectClock`, `RestrictRealtime`, `LockPersonality`, `RestrictSUIDSGID`, `SystemCallArchitectures=native`, `BindsTo=user@<uid>.service`, `RuntimeMaxSec=28800`; socket `/run/asustuf-admin-<uid>.sock` `0600` chown UID/GID + `SO_PEERCRED`; allowlist estrita (mux switch, gpu-mode set, eco enable/disable, manual apply/reset com 10 flags validadas, modern-standby, policy auto/execute, power-sync, cardwire start/stop/set); `keyboard-rgb --persist` fica fora da sessão e exige auth individual. No backend, após comandos que mudam MUX, `kscreen-doctor -o` é consultado até ~1,6 s; sem saída ativa, há reversão automática para o MUX anterior com `rolled_back/display_recovered` e erro na UI. CLI de diagnóstico `asustuf-control --run-helper`. Testes: primeiro comando via pkexec abriu sessão; segundo `eco disable --dry-run` funcionou sem regra/sem senha; `keyboard-rgb --persist` recusado na sessão; hardening confirmado via `systemctl show`; troca real Ultimate→Standard funcionou e voltou para iGPU; simulação de `There are no outputs` disparou `rolled_back: true`, `display_recovered: true` e rollback para igpu; `cargo test` 19/19, `final-test --static` 22 PASS, QML 9 páginas + manual sem avisos.
- **Correções de segurança da issue #1 (rodada 16):** (1) gate de modelo `SUPPORTED_MODEL = "FX507VV"`: `asustuf-install-host` recusa modelos diferentes (override experimental `ASUSTUF_ALLOW_UNSUPPORTED_MODEL=1`), helper bloqueia comandos de escrita de hardware fora do FX507VV, daemon bloqueia `ApplyGameVisual`/`RevertGameVisual` e expõe `system.model_supported`/`supported_model`; UI mostra faixa de aviso de modelo não validado; (2) separação de privilégios: `asustuf-helper` seguro continua coberto pela regra polkit, enquanto `asustuf-admin` (cópia root-owned fora da regra) exige autenticação para `mux switch`, `gpu-mode set`, `eco enable/disable/apply-boot-profile`, `manual apply/reset`, `modern-standby enable/disable`, `policy auto enable/disable`, `policy --execute`, `power-sync`, `cardwire start/stop/set` e `keyboard-rgb --persist`; helper rejeita esses comandos via pkexec usando `PKEXEC_UID`/argv[0]; `mux_switch` tem defesa adicional (admin/root direto ou Otimizado habilitado); (3) `modern-standby enable` recusa sobrescrever arquivos de terceiros e guarda backup em `/var/lib/asustuf/backups/modern-standby/`; (4) UI abre diálogo de confirmação explícita antes de instalar backend + asusctl + Easy Effects + presets; (5) documentação em `docs/seguranca-pkexec.md`, README, `flatpak/README.md` e `docs/software.md`. Testes: `cargo test` 19/19 (novo teste `modelo_suportado_apenas_fx507vv`), `final-test --static` 22 PASS, `policy-daemon` 22 PASS; `pkexec .../asustuf-helper eco enable --dry-run` retorna `requires_auth: true`; `sudo .../asustuf-admin eco enable --dry-run` e root direto retornam `ok: true`; 9 páginas + Modo manual sem avisos QML.
- **Pesquisa multi-modelo TUF/ROG 2021+ (concluída):** dois agentes de pesquisa (modelo `opencode/deepseek-v4.1-flash-free`) mapearam famílias TUF e ROG lançadas a partir de 2021: `docs/pesquisa-multimodelo/tuf-2021+.md/.json` (28 modelos/famílias, 12 gates G01–G12, 12 riscos, 47 fontes) e `docs/pesquisa-multimodelo/rog-2021+.md/.json` (45 modelos/famílias, 20 checks CHK-01..20, 14 gates G-01..14, 14 riscos R-01..14). Índice comparativo e resumo do FX507VV em `docs/pesquisa-multimodelo/README.md`; os relatórios incluem a seção de dados/checks do FX507VV e os riscos de chamadas incorretas de hardware (MUX, D3cold/NVRM, PPT `EBUSY`, RGB BIOS, all-AMD sem `nv_*`, etc.).
- **Flatpak revisado:** manifesto sem ícones proprietários (skip/remoção de `ui/qml/icons-original`), fontes reduzidas para `ui/` + `gamevisual/` + `flatpak/`, README reescrito com instalação do host, regra polkit, dependências, permissões e pendências reais de build; metainfo atualizado; PKGBUILD instala a regra polkit; YAML validado estaticamente (build real concluído na rodada 11). Corrigido também o caminho de chamada do helper pelo Flatpak (`flatpak-spawn --host pkexec helper` direto, casando com a regra polkit).
- **Curvas de ventoinha no Modo manual (adicional):** abas **Ventoinha CPU** e **Ventoinha GPU** no diálogo do Modo manual, com gráfico, 8 pontos (temperatura/ventoinha %), toggle de ativação, validação e restauração; `asusctl fan-curve` aplicado por perfil (Quiet/Balanced/Performance) com `--data` em PWM bruto (0–255) e `--enable-fan-curve true/false` em seguida (o `asusctl` desabilita a curva ao gravar `--data`, por isso a ordem é data → enable); snapshot por modo guarda as curvas cruas para restauração exata.
- **EXT-01/02/04/05 e QA-01 (base):** README e capturas atualizados com ícones genéricos; scripts novos no `py_compile`/`asustuf-final-test --static`; `build-all` OK; `cargo test` 17/17; `final-test --static` 22 PASS; Flatpak/PKGBUILD excluem `ui/qml/icons-original/`; 10 páginas/abas capturadas offscreen sem avisos QML (com fallback e com ícones locais).

### Parcial / pendente `[ ]`

- **CFG-04 (Tecla AC):** `shortcut_state()` detecta que `Launch (3)` está com o `rog-control-center`; a troca automática exigiria recarregar o KWin/sessão e não foi aplicada (card explica e não finge toggle). Validar a tecla física com `evtest`/`libinput debug-events` e decidir mecanismo KGlobalAccel/serviço.
- **CFG-03 (Tecla Windows):** não implementado (P2; sem mecanismo Wayland confiável).
- **CFG-08/09:** backups/dry-run consistentes e testes de hardware para todas as opções (hibernação real, ciclo Eco completo, atalho) pendentes.
- **CFG-05 real:** teste de hibernação com atraso curto e retomada (tampa/botão) ainda não executado.
- **LGT-04/05/07:** validar todos os modos no teclado real (principalmente estroboscópio) e criar serviço opt-in de `apply-saved` no boot; self-test formal dos scripts Python.
- **MON-01/03/04/05:** histórico/CPU real ainda é calculado na UI (loadavg/amostras locais); logs/exportação e pausa com janela oculta pendentes.
- **MAN-04/06/08:** aba SYS/PPD no modo manual e aviso/desativação automática em troca de perfil externa (fora do helper) ainda parciais; conflito com asusd mitigado por pausar tuning no modo manual ativo e reaplicar no helper `profile set`; testes automatizados dedicados e documentação de uso pendentes.
- **NAV-07/08 / EXT-03:** cores do aplicativo (fundo/texto/detalhes) implementadas em Aparência; página Definições inicial (página inicial escolhida), revisão completa de acessibilidade/teclado nas novas abas e restante da página de preferências pendentes.
- **QA-02/03/04/05:** roteiro de hardware documentado em `verificacao-futura`, smoke `--smoke-test`, revisão de segurança/concorrência e teste em daemon parado.
- **Coleta Windows:** `PEDIDO-COLETA-WINDOWS-DADOS.md` pronto para execução no Windows (dados de RGB/manual/energia/refresh/bateria/fan/GPU/Modern Standby).
- **Suporte multi-modelo/não-ASUS (futuro — TUF/ROG 2021+, Acer Nitro V15 e outros):** hoje o único modelo validado é o ASUS TUF FX507VV e o instalador/helper bloqueiam outros modelos. Usar o mapa de `docs/pesquisa-multimodelo/` para criar detecção de capacidades + perfis (MUX/Optimus, perfis, atributos `asus-armoury`, fan curves, RGB, tela, áudio) e um substituto/abstração do `asusctl` (perfis de energia, curvas de ventoinha, limites de CPU/GPU e iluminação por fabricante), adaptando driver/MUX/detecção de hardware antes de habilitar cada modelo; manter suporte somente FX507VV até validação real.
