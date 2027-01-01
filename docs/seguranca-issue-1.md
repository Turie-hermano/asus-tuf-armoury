# Segurança e suporte multimodelo — issue #1

Este documento registra o desenho aplicado para tornar o TUF Control seguro por
padrão no host e adaptativo a outros modelos, sem transformar o MUX experimental
em uma capacidade genérica. `driver/**` não foi alterado por este trabalho; o
agente foi integrado ao `driver/bin/asustuf-mux-compat` já existente e o
`docs/multi-kernel.md` recebeu apenas a nota operacional de instalação via
DKMS.

## 1. Princípios

- **Menor privilégio no polkit**: o usuário local ativo do grupo `wheel` só
  executa sem senha uma allowlist exata de leituras do helper e a entrada
  estreita `asustuf-mux-agent` com comandos fixos: `status`,
  `switch dgpu|igpu`, `gpu-mode set ultimate|standard|eco|optimized` e
  `auto-mux dgpu|igpu`.
- **Toda mutação do helper geral exige admin** (`AUTH_ADMIN_KEEP`): inclusive
  `mux consent enable|disable`, `mux switch`, `gpu-mode`, `cardwire`, `eco`,
  `modern-standby`, `policy --execute`, limites de bateria, RGB, etc. Nunca há
  `YES` para mutação.
- **Sem opt-in implícito**: `ASUSTUF_MUX_OPT_IN=1` não é mais aceito por
  variável de ambiente na entrada pública. O helper só o ativa internamente no
  filho do `asustuf-mux-switch`, depois de consentimento válido + gate. O
  `mux switch` do helper geral (admin) ainda exige `--confirm-live-mux`
  explícito quando não há consentimento persistido.
- **Consentimento MUX único**: `asustuf-helper mux consent enable` grava
  `/var/lib/asustuf/mux-consent.json` (root-owned, modo seguro, escrita
  atômica). Ele pode ser revogado por `mux consent disable` (admin). A UI só
  oferece o aviso experimental depois que o usuário confirma explicitamente e
  só então chama o comando admin uma vez; não há checkbox marcado
  automaticamente nem bypass.
- **Gate fail-closed**: o agente e o helper recusam a troca quando o DMI não é
  exatamente `FX507VV`, quando o consentimento root-owned está ausente/inválido,
  ou quando `asustuf-mux-compat assert` falha/está ausente (nesse caso
  `compat_assert` devolve `available:false, ok:false` e `gate_evaluate` exige
  `available=true`, `ok=true` e `rc=0`). O fallback de ABI módulo × NVIDIA é
  apenas diagnóstico: divergência registra o motivo, coincidência não libera
  nada. O gate revalida kernel/ABI a cada chamada. Variáveis de fixture
  `ASUSTUF_MUX_TEST_*` são removidas do ambiente das chamadas privilegiadas ao
  compat para impedir spoof.
- **Entrada dedicada**: o polkit libera apenas o caminho exato
  `/usr/local/lib/asustuf-armoury/daemon/target/release/asustuf-mux-agent`
  (e o alias instalado em `/usr/local/bin/asustuf-mux-agent`) para os command
  lines exatos `status`, `switch dgpu`, `switch igpu`,
  `gpu-mode set ultimate|standard|eco|optimized` e `auto-mux dgpu|igpu`. O
  agente não aceita `--root`, flags extras, scripts/caminhos de usuário ou
  outros subcomandos; deriva a raiz de seus próprios ancestrais, exige root em
  toda mutação e consentimento root-owned válido + DMI FX507VV; operações com
  MUX/Otimizado (`needs_mux`) também exigem `compat assert` rc=0. Depois do
  precheck ele delega ao helper geral como root apenas com argumentos fixos e
  ambiente sanitizado. O helper geral continua sem nenhuma mutação liberada
  sem senha.

## 2. O que foi resolvido

1. **Agente estreito e consentimento** (`daemon/src/mux.rs`,
   `daemon/src/bin/asustuf-mux-agent.rs`): parser estrito de argumentos, gate
   de modelo exato + compat/ABI, consentimento atômico, status e switch.
2. **Regra polkit allowlist** (`packaging/50-asustuf-helper.rules`):
   o agente estreito cobre também `gpu-mode set ...` e `auto-mux ...` com
   comandos exatos;
   comparação por igualdade exata do caminho e `command_line`; leituras
   allowlisted do helper (`status`, `selftest`, `wake-check`, subcomandos
   `status` de brilho/RGB/CPU/eco-refresh/modern-standby/power-sync/manual/
   shortcut/cardwire/eco/gpu-mode/panel-overdrive, `battery info`,
   `policy auto status`, `mux consent status`, `policy --dry-run` seguro sem
   `--execute`); tudo o mais exige admin.
3. **Modern Standby com backup/restauração** (`daemon/src/modern_standby.rs`):
   backup root-owned com manifesto/hashes/timestamp em
   `/var/lib/asustuf/backups/modern-standby/`, preserva arquivo/config
   pré-existente do usuário, restaura no disable, aborta antes de escrever se
   o backup falhar e recusa sobrescrever arquivo alterado por terceiros.
4. **Instalação explícita e adaptativa** (`bin/asustuf-install-host` e
   `packaging/PKGBUILD`): `asusctl` só é instalado com `--install-asusctl`; sem
   a flag avisa e segue sem instalar. O agente/scripts de MUX só são copiados
   quando o DMI é ASUS e o último token de `product_name` é exatamente
   `FX507VV` (mesmo gate do runtime); em outros modelos nada de MUX é
   instalado, e o pacote trata `asus-tuf-control` como opcional (driver
   experimental validado apenas em FX507VV). No host FX507VV o instalador
   copia as fontes (`asustufmux.c`, `Makefile`, `dkms.conf`,
   `gen-symvers.sh`) para `/usr/src/asustufmux-0.1.0` e, se `dkms` existir,
   registra/compila/instala de forma idempotente via DKMS (sem carregar o
   módulo e sem `modules-load`); sem DKMS avisa que o fallback
   `missing_module` será usado.
5. **Build e CI**: `bin/asustuf-build-all` inclui
   `cargo test --manifest-path daemon/Cargo.toml --locked`; o workflow
   `.github/workflows/ci.yml` roda testes Rust locked, `sh -n`, `py_compile`,
   build das ferramentas C e da UI Qt6/Kirigami em Arch Linux.
6. **Precheck antes de mutações parciais**: `gpu-mode set` (helper e agente)
   usa a mesma regra `needs_mux`: gate de MUX só quando a troca de painel é
   realmente necessária (ou no Otimizado). O agente exige consentimento
   root-owned válido em toda mutação, inclusive `standard`/`eco` sem troca de
   painel, e delega `gpu-mode set` ao helper como root com args fixos. O
   `policy_execute` verifica consentimento + gate antes de aplicar cardwire/
   perfil quando o plano contém `mux_switch`.
7. **Capacidades adaptativas no backend** (`status_snapshot.capabilities`):
   derivadas de DMI (`product_name`/vendor como identidade primária, com
   `product_family`/`board_name`/`product_id` complementares),
   `gpu.edp_connectors`, `gpu.nvidia_driver`, `cardwire`, atributos reais
   `asus_attrs`/sysfs, `armoury_list` (saída somente leitura de
   `asusctl armoury list`), `aura_support` (parser somente leitura de
   `/usr/share/asusd/aura_support.ron`), `asus_info` (saída somente leitura de
   `asusctl info`), `asusd`, `battery_limit`, `keyboard_rgb`, `cpu_cores`,
   `display`, `gamevisual`, `manual_mode` e do JSON de
   `driver/bin/asustuf-mux-compat status --json`. O compat é consultado fresco
   a cada snapshot (sem cache), para que instalar/remover/recompilar o módulo
   no mesmo kernel atualize imediatamente `missing_module`/`ready`. O status
   completo é reavaliado a cada atualização da UI.
8. **Arquitetura multi-modelo sem suporte presumido**:
   - `asusd` ativo é backend preferencial quando realmente oferece o recurso
     (perfis/fan curves/armoury), mas sua presença não libera todos os campos;
   - `panel_overdrive` e atributos de PPT/boost/temp exigem o nome específico
     presente em sysfs real ou na lista somente leitura do asusd — nunca por
     nome comercial, e nunca com escrita de teste;
   - `aura`/RGB só prometem Aura quando o modelo casa exatamente (board/token
     DMI ou `product_id`) com uma entrada do `aura_support.ron` da versão
     instalada do asusd; fora do mapa, o fallback é apenas o backend sysfs real
     (`keyboard_rgb_sysfs`, com `ok`+`available`), sem alegar Aura;
   - `asusctl info` só complementa a identidade DMI (família/placa/versão) e
     nunca substitui o modelo DMI no gate de MUX.
9. **UI orientada a capacidades**: esconde cards e ações sem backend real,
   usa o modelo real em títulos/sidebar, não exibe consentimento/Ultimate/
   Otimizado/auto-MUX fora de `FX507VV` validado, mostra apenas o aviso
   informativo quando há MUX físico detectado em modelo não suportado, usa o
   agente estreito em `mux switch`, `gpu-mode set` (inclusive `doMuxSwitch` e
   Otimizado/Standard/Eco após consentimento) e no auto-mux de jogos, com
   fallback admin apenas quando o live MUX não está disponível; oferece o
   diálogo de consentimento explícito antes do primeiro uso, avisando que ele
   cobre também os ajustes fixos de modo GPU/cardwire/política feitos pelo
   agente. **A interface multi-modelo é experimental**: quando o modelo não é
   o `FX507VV` validado, o cabeçalho do Notebook exibe apenas o indicador
   “MULTIMODELO EXPERIMENTAL”; isso não promete suporte nem altera qualquer
   gate de segurança (MUX/Ultimate/Otimizado/auto-MUX continuam bloqueados
   fora do `FX507VV` com consentimento e compat).

## 3. Matriz de capacidades

Os campos abaixo vêm de `capabilities` (backend) e são consumidos pela UI:

`live_mux`, `display_mux_detected`, `cardwire`, `asusd`, `fan_curves`,
`battery_limit`, `panel_overdrive`, `keyboard_rgb`, `keyboard_rgb_sysfs`,
`aura`, `cpu_p_e_cores`, `gamevisual`, `display_refresh`, `manual_mode`
(além de `model`, `vendor`, `is_asus`, `model_supported`, `compat_available`,
`compat_state`, `compat_reasons`, `mux_consent`).

| Capacidade | FX507VV (modelo validado) | FA607NUQ (A16) | Não-ASUS |
|---|---|---|---|
| `live_mux` | Somente com DMI FX507VV exato, compat `available=true` e estado `ready`/`loaded`, MUX de display detectado. O consentimento válido (`mux_consent`) é exigido separadamente pelo agente/helper e pela UI antes de trocar | Sempre `false` (mesmo com `display_mux_detected=true`) | Sempre `false` |
| `display_mux_detected` | Derivado dos conectores eDP iGPU+dGPU (ou eDP em uma GPU + `gpu_mux_mode`) e do compat | Pode ser `true` como fato de hardware; não habilita troca | `false` |
| `cardwire` | Binário/serviço/estado real | `false` quando ausente (esconde Eco) | `false` |
| `asusd` / `fan_curves` | Serviço/unidade e `asusctl fan-curve --get-enabled` reais | Só se realmente presentes | `false` |
| `manual_mode` | Exige `asusd`, fan curves e atributos `ppt_pl1_spl`, `ppt_pl2_sppt`, `nv_dynamic_boost`, `nv_temp_target` presentes em sysfs real ou `armoury list` somente leitura | Só se todos existirem | `false` |
| `battery_limit` | Atributo sysfs real ou `battery info supported=true` | Só se real | `false` |
| `panel_overdrive` | Atributo `panel_overdrive` em `asus_attrs`/sysfs real ou na lista somente leitura do asusd (`armoury list`) | Só se real | `false` |
| `keyboard_rgb` | `aura` (modelo casa exatamente no `aura_support.ron` da versão instalada e `asusd` ativo) ou fallback `keyboard_rgb_sysfs` real (`ok`+`available`); não promete Aura fora do mapa | Só se real | `false` |
| `cpu_p_e_cores` | Topologia híbrida real (`p_total>0` e `e_total>0`) | Só se real | Pode ser `true` (fato genérico de CPU) |
| `gamevisual` | Backend `ok` + KWin ativo + ferramentas KScreen | Só com backend real | `false` |
| `display_refresh` | Backend `ok` + suporte a 60 Hz + KWin/KScreen | Só se real | Pode ser `true` (fato genérico de display) |

A UI mantém itens genéricos (áudio, lista de jogos, brilho, bateria básica,
monitoramento) e esconde os específicos ASUS quando `is_asus=false`. Em
FA607NUQ os textos não alegam validação: a página de GPU informa apenas que há
MUX físico detectado, sem oferecer troca/consentimento; cards sem backend
(Eco, overdrive, RGB, limite de bateria, P/E, GameVisual, 60 Hz, manual) são
ocultados.

## 4. Limitações conhecidas

- **Flatpak acoplado ao build do host**: o aplicativo Flatpak não contém o
  helper, o agente nem as ferramentas C/daemon; ele depende do backend
  instalado no host (`/usr/local/lib/asustuf-armoury`) e do `flatpak-spawn`
  para chamar `pkexec`/`systemctl`. O manifesto e o `install-host` instalam o
  agente, mas a atualização do Flatpak e do backend no host não é atômica.
- **Parser de terceiros para versão do driver NVIDIA**: a versão é extraída de
  `/proc/driver/nvidia/version` por parser textual (`parse_nvidia_driver_version`)
  e o compat também interpreta saídas de `modinfo`/`nvidia-smi`. Mudanças de
  formato do fornecedor podem fazer a versão ser desconhecida; nesse caso o
  gate falha fechado (bloqueia MUX ao vivo) em vez de assumir compatibilidade.
- **Validação restrita a FX507VV**: o MUX ao vivo é liberado apenas no DMI
  exato `FX507VV` (com consentimento e compat). Outros modelos ASUS, mesmo com
  MUX físico detectado, não têm troca ao vivo, Ultimate, Otimizado nem
  auto-MUX habilitados na UI; o suporte a eles exige validação de hardware
  própria e futura.
- **Aura depende da versão instalada do asusd**: o parser lê o
  `/usr/share/asusd/aura_support.ron` apenas para leitura. Modelos fora desse
  mapa não recebem a capacidade `aura`; o fallback sysfs só vale se o backend
  real (`asustuf-keyboard-rgb`) reportar atributo seguro. A escrita de RGB
  continua pelo backend sysfs existente; se um modelo tiver entrada no mapa
  Aura mas não expuser o atributo sysfs, a UI poderá mostrar o controle e a
  operação retornará erro honesto em vez de simular sucesso.
- **`asusctl` não é suporte universal**: `asusd`/`asusctl` são backend
  preferencial quando detectados e usados somente em leitura para detecção
  (`info`, `armoury list`, `aura_support.ron`, status de fan curves/bateria);
  a ausência de um atributo específico mantém o recurso oculto. Nada é
  inferido pela frase “funciona na maioria dos ASUS”.
- **Instalação × runtime**: o instalador/`PKGBUILD` decide instalar o
  agente/scripts de MUX apenas com DMI FX507VV; no runtime, cada snapshot de
  status reavalia modelo/kernel/driver/serviços/atributos e a UI esconde ou
  atualiza os controles, sem chamadas de escrita para descobrir suporte.
- **Ações administrativas continuam pedindo senha**: ativar/desativar o
  consentimento e demais mutações do helper geral seguem exigindo admin por
  desenho. Depois do consentimento válido em host FX507VV com live MUX
  disponível, as trocas de painel, `gpu-mode set` (Ultimate/Standard/Eco/
  Otimizado, incluindo cardwire/política associados) e o auto-mux de jogos
  usam o agente estreito sem senha; `standard`/`eco` sem troca de painel ainda
  exigem consentimento válido no agente e revalidam modelo, mas não rodam
  compat assert por não tocarem o MUX. Antes do consentimento, ou em modelos
  sem live MUX, o fallback é o helper geral com senha admin.
- **UI sem diálogo QML nativo separado para todos os fluxos**: o consentimento
  usa diálogo QML explícito com aviso de risco; não há marcador “automático” nem
  tentativa de contornar o polkit. Casos de backend ausente são ocultados em vez
  de simular sucesso.
- **Prefill de curvas/modos do asusd**: o snapshot lê somente `asusctl profile
  list`, `asusctl profile get`, `asusctl fan-curve --get-enabled`,
  `/etc/asusd/fan_curves.ron` e `/etc/asusd/asusd.ron`; `asusctl fan-curve
  --default` (e qualquer outro comando de escrita/reset) **não** é executado.
  O editor distingue personalização do usuário, valores atuais do asusd e
  padrão de fábrica desconhecido, preserva rascunho não aplicado e só recarrega
  do asusd após confirmação explícita. Em modelo sem backend de curvas o
  controle continua oculto.
- **Interface multi-modelo experimental**: a UI adapta-se por capacidades e
  mostra “MULTIMODELO EXPERIMENTAL” fora do `FX507VV` validado, mas isso é
  apenas um aviso visual; não há promessa de suporte a outros modelos nem
  liberação de recursos específicos. Os gates de modelo continuam fail-closed.
- **Atalho da Tecla AC (Launch 3)**: `asustuf-helper shortcut enable|disable`
  exige admin (a regra polkit só libera `shortcut status` sem senha). O helper
  identifica o usuário gráfico real pela sessão (`kwin_wayland`/`kwin_x11` ou,
  como fallback, `plasmashell`/`ksmserver`, via UID do processo e
  `/etc/passwd`) — nunca usa `$HOME` cego como root nem escreve em `/root`.
  Em fixtures, `ASUSTUF_HOME` injeta um home temporário e a fixture rejeita
  `/root`. O backup completo do `kglobalshortcutsrc` e o manifesto ficam
  root-owned em `/var/lib/asustuf/backups/shortcut-<timestamp>/`; os arquivos
  em `~/.config/kglobalshortcutsrc` e
  `~/.local/share/applications/asustuf-control.desktop` são escritos
  atomicamente com o UID/GID do usuário gráfico e preservando modo/permissões
  existentes. O enable desativa somente `toggle_rog` (primeiro campo `none`,
  preservando default/friendly do grupo ROG e as demais customizações), cria
  o comando `.desktop` com `X-KDE-GlobalAccel-CommandShortcut=true` e grava
  `_launch=Launch (3)` no grupo de serviços
  `[services][asustuf-control.desktop]` (formato do kglobalacceld 6.8+; o
  grupo legado `[asustuf-control.desktop]` é removido para não deixar resíduo
  que a migração do KDE apagaria). O reload ao vivo usa o D-Bus do
  `org.kde.kglobalaccel` em execução: `kbuildsycoca6 --noincremental` para
  atualizar o KService, `doRegister` com o actionId
  `asustuf-control.desktop/_launch/TUF Control/Abrir TUF Control`,
  `setForeignShortcut` para limpar o `toggle_rog` do ROG e atribuir
  `Launch (3)` ao componente TUF (D-Bus em
  `/component/asustuf_control_desktop`). No Plasma 6.8+ o
  `org.kde.kglobalaccel` é hospedado pelo KWin e
  `plasma-kglobalaccel.service` não existe; nesse caso o D-Bus é o caminho
  principal e o `restart_kglobalaccel` detecta a ausência da unit e retorna
  `skipped` em vez de erro fatal (o restart do systemd fica apenas como
  fallback para instalações antigas com o serviço). O disable restaura o
  valor anterior de `toggle_rog` salvo no backup (ou o padrão
  `Launch (3),Launch (3),Open/Close ROG Control Center` somente quando o
  grupo ROG já existia sem `toggle_rog`), define `_launch=none`, restaura um
  `.desktop` pré-existente ou remove apenas o comando criado pelo helper e
  limpa o `_launch` no registro vivo via D-Bus, restaurando o atalho ROG no
  mesmo registro quando aplicável; é idempotente. Se o grupo/atalho ROG não
  existia originalmente, o disable não o cria nem o ativa (se uma seção ROG
  preexistente existir, ela fica inativa com `toggle_rog=none`). O
  estado (`shortcut_state`) detecta o `_launch` ativo e o `toggle_rog` do ROG,
  retorna `owner` `tuf-control`/`rog-control-center`/`nenhum` e inclui
  `warning`/`both_active` quando ambos estão ativos. Se não houver sessão
  gráfica identificável, as mutações retornam erro seguro sem escrever nada.
  A UI conecta a ToggleCard “Atalho (Tecla AC)” em
  `NotebookPage.qml` a `shortcut enable|disable`, avisa que ela substitui o
  ROG Control Center com backup/restauração e explica o mecanismo no diálogo
  de Ajuda. Nenhum teste do repositório executa `pkexec`, `runuser`,
  `systemctl`, `kwriteconfig6` nem toca no atalho real do host; a ativação
  real é manual e posterior à revisão.
- **Testes de ABI reais fora do CI**: o CI em Arch Linux não tem kernel do
  usuário, `nvidia-open` carregado nem `/proc/asustufmux`; os testes cobrem
  mapeamento de capacidades, consentimento, gate, parser, backup/restauração,
  atalho em fake home e regra polkit com dados sintéticos/tempdirs. A
  validação real de ABI/kernel continua sendo feita no host com o módulo
  compilado.
