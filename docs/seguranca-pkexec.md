# Segurança do helper privilegiado (pkexec) e escopo de hardware

Este documento registra as decisões de segurança tomadas após a issue **#1**
(incompatibilidade com ASUS TUF A16 FA607NUQ e riscos no uso de `pkexec`).
O objetivo é reduzir a superfície privilegiada, impedir chamadas de hardware
em modelos não validados e exigir consentimento explícito para operações
destrutivas.

## 1. Modelo validado: somente ASUS TUF FX507VV

O único modelo atualmente validado em hardware é o **ASUS TUF Gaming F15
FX507VV** (Intel + RTX 4060, NVIDIA 620.85.02). O identificador é lido de
`/sys/class/dmi/id/product_name` (`SUPPORTED_MODEL = "FX507VV"` no daemon).

- **Instalador (`asustuf-install-host`):** recusa instalar/atualizar o backend
  em qualquer outro modelo (`ERRO: modelo ... não validado`). Para
  desenvolvimento/experimental existe a variável explícita
  `ASUSTUF_ALLOW_UNSUPPORTED_MODEL=1`, que apenas libera a instalação e mantém
  as operações de hardware bloqueadas pelo helper.
- **Helper (`asustuf-helper`/`asustuf-admin`):** comandos de escrita em
  hardware/configuração (`mux switch`, `gpu-mode set|auto-mux`, `brightness
  set|apply|record`, `keyboard-rgb set|apply-saved|brightness`, `cpu-cores
  set`, `eco-refresh enable|disable`, `modern-standby enable|disable`,
  `power-sync enable|disable`, `manual apply|reset`, `cardwire start|stop|set`,
  `profile set`, `eco enable|disable|apply-boot-profile`, `policy auto
  enable|disable`, `policy --execute`) são bloqueados com
  `model_supported: false` fora do FX507VV. Leitura/status continua disponível
  para diagnóstico.
- **Daemon:** `GetStatus.system` expõe `model_supported` e
  `supported_model`; `ApplyGameVisual`/`RevertGameVisual` são bloqueados fora
  do modelo validado. A UI mostra uma faixa de aviso persistente quando o
  modelo não é suportado.
- **Não usar** o módulo/scripts de MUX em outros modelos (ex.: FA607NUQ,
  AMD + RTX 4050) antes de validação específica: a troca ao vivo pode deixar a
  tela apagada até reiniciar.

O mapa de pesquisa multi-modelo (TUF/ROG 2021+) fica em
[`docs/pesquisa-multimodelo/`](pesquisa-multimodelo/) e alimentará perfis de
capacidades no futuro. O suporte ainda é **somente FX507VV**; Acer Nitro V15 e
outros fabricantes exigirão substituto/abstração do `asusctl`.

## 2. Separação de privilégios: helper seguro x admin + sessão autenticada

A regra polkit `/usr/share/polkit-1/rules.d/50-asustuf-helper.rules` libera
**somente** o binário instalado `asustuf-helper` para usuários locais ativos do
grupo `wheel`, sem senha. Ele cobre leitura e operações rotineiras/reversíveis
(status, perfil térmico, brilho, RGB em runtime, curvas de núcleos, etc.).

Operações destrutivas ou de maior impacto usam o binário root-owned
`asustuf-admin`, que **não é coberto pela regra polkit**:

- `mux switch <dgpu|igpu>` e `gpu-mode set <ultimate|standard|eco|optimized>`
  (troca de painel/MUX e modo de GPU);
- `eco enable|disable` (drop-ins/ACPI/EC);
- `manual apply|reset` (limites de CPU/GPU e curvas de ventoinha);
- `modern-standby enable|disable` (configs systemd/logind);
- `policy auto enable|disable` e `policy --execute` (política automática);
- `power-sync enable|disable`, `cardwire start|stop|set`.

**Modelo de sessão (usabilidade diária sem senha a cada ação):** o primeiro
comando administrativo via `pkexec` pede a senha de administrador **uma vez**.
Depois de autenticado, o `asustuf-admin` inicia um daemon root transiente
(`asustuf-admin-session-<uid>.service`, via `systemd-run`) limitado àquele UID.
Os comandos seguintes da UI/CLI vão para o daemon por um socket Unix
`/run/asustuf-admin-<uid>.sock` (dono UID autenticado, modo `0600`) e são
executados sem pedir senha, até logout/reboot ou por no máximo 8 horas
(`BindsTo=user@<uid>.service`, `RuntimeMaxSec=28800`, ociosidade 8h).

### Isolamento e endurecimento da sessão administrativa

- **Allowlist estrita de comandos/argumentos:** o socket só aceita os comandos
  usados pela UI (equivalente CLI): `mux switch dgpu|igpu`, `gpu-mode set
  ultimate|standard|eco|optimized`, `eco enable|disable [--dry-run]`, `manual
  apply` (11 flags com faixas/CSV validados) / `manual reset`, `modern-standby
  enable|disable [--delay-min 5..720]`, `policy auto enable|disable [--dry-run]`,
  `policy --execute [--simulate-ac auto|1|0]`, `power-sync enable|disable`,
  `cardwire start|stop|set integrated|hybrid`. Qualquer outro comando/argumento
  é recusado pelo cliente e pelo daemon.
- **Fora da allowlist:** `keyboard-rgb ... --persist` (gravação na flash/BIOS)
  e outros comandos administrativos não passam pela sessão; exigem
  autenticação individual via `pkexec asustuf-admin ...` (a UI não expõe
  `--persist`).
- **Verificação de identidade dupla no socket:** modo `0600` pertencente ao UID
  autenticado + checagem `SO_PEERCRED` no daemon; outro usuário local não
  consegue conectar nem se passar pelo UID.
- **Hardening systemd do daemon:** `NoNewPrivileges=yes`, `PrivateTmp=yes`,
  `ProtectHome=yes`, `ProtectSystem=strict`, `ReadWritePaths=/etc /var/lib
  /var/log /run`, `RestrictAddressFamilies=AF_UNIX AF_NETLINK`,
  `ProtectClock=yes`, `RestrictRealtime=yes`, `LockPersonality=yes`,
  `RestrictSUIDSGID=yes`, `SystemCallArchitectures=native` e `BindsTo`/`After=`
  em `user@<uid>.service`. (`ProtectKernelLogs` não é usado porque o preflight
  do MUX precisa ler o `dmesg` para validar o módulo.)
- **`asustuf-helper` seguro:** identifica chamadas via `pkexec` (`PKEXEC_UID`)
  e rejeita comandos administrativos com `requires_auth: true`; só
  `asustuf-admin` (ou root direto via systemd/sudo, sem `PKEXEC_UID`) executa
  esses comandos.
- **`mux_switch`:** defesa em profundidade — só executa com `asustuf-admin`/
  root direto ou com o modo Otimizado (`policy auto`) já habilitado; o
  `ASUSTUF_MUX_OPT_IN=1` exigido pelo script do driver só é repassado depois
  dessas verificações de autorização/modelo e da confirmação da UI.
- O `asustuf-admin` é uma cópia root-owned do binário em
  `/usr/local/lib/asustuf-armoury/daemon/target/release/asustuf-admin`
  (symlink `/usr/local/bin/asustuf-admin`); a regra polkit referencia apenas os
  caminhos de `asustuf-helper`.

### Tabela de autenticação

| Operação | Via | Senha? |
|---|---|---|
| `status`, `selftest`, `wake-check`, consultas `*/status` | `asustuf-helper` (pkexec) | Não |
| `profile set`, `brightness set/apply`, RGB runtime, `cpu-cores set` | `asustuf-helper` (pkexec) | Não (bloqueado fora do FX507VV) |
| Primeiro comando administrativo da sessão (`mux switch`, `gpu-mode set`, Eco, Modo manual, modern-standby, policy, power-sync, cardwire) | `pkexec asustuf-admin ...` | **Sim (uma vez)** |
| Comandos administrativos seguintes da allowlist | socket da sessão `asustuf-admin-<uid>.sock` | **Não** (até logout/8h) |
| `keyboard-rgb ... --persist` e comandos fora da allowlist | `pkexec asustuf-admin ...` | **Sim (sempre)** |
| `gpu-mode auto-mux` (UI com Otimizado habilitado) | `asustuf-helper` (pkexec) | Não (exige `policy auto` ativo e na tomada) |

### Segurança da troca de MUX: verificação e reversão automática

Depois de qualquer comando que possa trocar o MUX (`gpu-mode set`, `gpu-mode
auto-mux`, `mux switch`), o backend consulta `kscreen-doctor -o` (como usuário,
inclusive via `flatpak-spawn --host` no Flatpak) por até ~1,6 s. Se o KWin
ficar sem saída ativa (`There are no outputs` ou nenhum `Output:`), o backend
reverte automaticamente para o MUX anterior (iGPU por padrão; via sessão
administrativa ou `gpu-mode auto-mux` no fluxo Otimizado) e devolve
`ok: false`, `rolled_back: true`, `rollback_target`, `display_recovered` e o
diagnóstico em `display_check`, em vez de deixar a tela preta. O comando
`asustuf-control --run-helper <args>` foi adicionado para diagnóstico/testes
desse fluxo.

## 3. Consentimento explícito para instalar dependências

Na UI, o botão **Instalar backend no sistema** abre uma confirmação que lista
o que será feito antes de chamar `pkexec`: backend root-owned em
`/usr/local/lib/asustuf-armoury`, `asusctl`/`asusd` via `pacman` se faltar
(somente em ASUS FX507VV), Easy Effects pelo Flathub e presets/IRS/autoload
(com backup dos diferentes em `~/.config/asustuf/backups/`). O CLI
`flatpak run io.github.Turie_hermano.TufControl --install-host` é considerado
consentimento explícito.

## 4. Configurações de sistema e backups

- `modern-standby enable` recusa sobrescrever
  `/etc/systemd/sleep.conf.d/10-asustuf-modern-standby.conf` ou
  `/etc/systemd/logind.conf.d/10-asustuf-modern-standby.conf` que não tenham o
  marcador do helper. Arquivos já gerenciados são copiados para
  `/var/lib/asustuf/backups/modern-standby/` antes de serem regravados
  (permissão `0600`), e os caminhos aparecem no JSON de resposta.
- `policy auto enable` já recusava sobrescrever unidade de terceiros; a mesma
  filosofia foi aplicada ao modern-standby.

## 5. Limitações restantes / próximos passos

- A regra polkit ainda confia no grupo `wheel` para operações de baixo risco;
  revisar allowlist de subcomandos conforme novos recursos forem adicionados.
- A sessão administrativa fica ativa por até 8 h (ou logout) após uma
  autenticação bem-sucedida; para encerrá-la manualmente:
  `sudo systemctl stop asustuf-admin-session-$(id -u).service`.
- `--persist` (gravação na flash do firmware) permanece sempre fora da sessão
  e exige autenticação individual.
- Parsing de saídas de `asusctl`/NVIDIA ainda é frágil (issue #1, item 4);
  adicionar testes de regressão com saídas capturadas.
- CI (issue #1, item 3) ainda pendente.
- Flatpak ainda empacota binários pré-compilados do host (issue #1, item 9).
- Suporte a outros modelos/fabricantes: ver `docs/pesquisa-multimodelo/`.
