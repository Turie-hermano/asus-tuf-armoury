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

## 2. Separação de privilégios: helper seguro x admin

A regra polkit `/usr/share/polkit-1/rules.d/50-asustuf-helper.rules` libera
**somente** o binário instalado `asustuf-helper` para usuários locais ativos do
grupo `wheel`, sem senha. Ele cobre leitura e operações rotineiras/reversíveis
(status, perfil térmico, brilho, RGB em runtime, curvas de núcleos, etc.).

Operações destrutivas ou de maior impacto usam o binário root-owned
`asustuf-admin`, que **não é coberto pela regra polkit**; chamadas via
`pkexec .../asustuf-admin ...` pedem autenticação de administrador:

- `mux switch <dgpu|igpu>` e `gpu-mode set <modo>` (troca de painel/MUX);
- `eco enable|disable|apply-boot-profile` (drop-ins/ACPI/EC);
- `manual apply|reset` (limites de CPU/GPU e curvas de ventoinha);
- `modern-standby enable|disable` (configs systemd/logind);
- `policy auto enable|disable` e `policy --execute` (política automática);
- `power-sync enable|disable`, `cardwire start|stop|set`;
- `keyboard-rgb ... --persist` (gravação na flash/BIOS do firmware).

Camadas adicionais:

- `asustuf-helper` identifica chamadas via `pkexec` (`PKEXEC_UID`) e rejeita
  comandos administrativos com `requires_auth: true`; só `asustuf-admin` (ou
  root direto via systemd/sudo, sem `PKEXEC_UID`) executa esses comandos.
- `mux_switch` tem defesa em profundidade: só executa com
  `asustuf-admin`/root direto ou com o modo Otimizado (`policy auto`) já
  habilitado pelo usuário; o helper seguro via pkexec nunca troca o MUX.
- O `ASUSTUF_MUX_OPT_IN=1` exigido pelo script do driver só é repassado
  internamente pelo helper **depois** dessas verificações de autorização/modelo
  e da confirmação da UI; não é mais um opt-in disponível a qualquer chamada.
- O `asustuf-admin` é uma cópia root-owned do binário em
  `/usr/local/lib/asustuf-armoury/daemon/target/release/asustuf-admin`
  (symlink `/usr/local/bin/asustuf-admin`); a regra polkit referencia apenas os
  caminhos de `asustuf-helper`.

### Tabela de autenticação

| Operação | Binário | Senha via pkexec? |
|---|---|---|
| `status`, `selftest`, `wake-check`, consultas `*/status` | `asustuf-helper` | Não |
| `profile set`, `brightness set/apply`, RGB runtime, `cpu-cores set` | `asustuf-helper` | Não (bloqueado fora do FX507VV) |
| `mux switch`, `gpu-mode set`, `eco enable/disable`, `manual apply/reset`, `modern-standby enable/disable`, `policy auto enable/disable`, `policy --execute`, `power-sync enable/disable`, `cardwire start/stop/set`, `keyboard-rgb --persist` | `asustuf-admin` | **Sim** |
| `gpu-mode auto-mux` (UI com Otimizado habilitado) | `asustuf-helper` | Não (exige `policy auto` ativo e na tomada) |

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
- Parsing de saídas de `asusctl`/NVIDIA ainda é frágil (issue #1, item 4);
  adicionar testes de regressão com saídas capturadas.
- CI (issue #1, item 3) ainda pendente.
- Flatpak ainda empacota binários pré-compilados do host (issue #1, item 9).
- Suporte a outros modelos/fabricantes: ver `docs/pesquisa-multimodelo/`.
