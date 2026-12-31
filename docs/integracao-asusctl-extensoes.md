# Integração `asusctl`/`asusd` × extensões próprias (TUF Control)

Este documento define a fronteira entre o que o backend/helper do TUF Control
delega ao `asusctl`/`asusd` e o que continua sendo extensão própria do projeto.
O objetivo é ter um único dono para cada atributo de firmware, sem escrita
duplicada em sysfs e sem misturar o MUX ao vivo com atributos de firmware que só
valem após reboot.

## 1. Delegado ao `asusctl`/`asusd`

O `asusd` é o dono dos atributos `asus-armoury` e do gerenciamento de perfis,
curvas e bateria. O TUF Control chama o CLI (`asusctl`) ou, no futuro, a mesma
interface D-Bus do `asusd` — nunca escreve diretamente nesses arquivos sysfs.

| Área | Dono | Uso no TUF Control |
| --- | --- | --- |
| Perfis de plataforma (`Quiet`/`Balanced`/`Performance`), EPP e trocas AC↔bateria | `asusd` (`asusctl profile ...`) | `asustuf-helper profile get|set`, estado em `status_snapshot -> asusctl` |
| Fan curves por perfil | `asusd` (`asusctl fan-curve ...`) | leitura/estado e aplicação pelo modo manual via `asusctl` |
| Armoury / atributos de firmware (`ppt_pl1_spl`, `ppt_pl2_sppt`, `nv_dynamic_boost`, `nv_temp_target`, `panel_overdrive`, `gpu_mux_mode`, `dgpu_disable`, `charge_mode`, ...) | `asusd` (`asusctl armoury get|set|list`) | modo manual e os novos comandos de `panel_overdrive`; leitura de estado |
| Bateria (limite de carga e recarga única) | `asusd` (`asusctl battery info|limit|oneshot`) | `asustuf-helper battery info|limit|oneshot` (módulo `asusctl.rs`) |
| `panel_overdrive` | `asusd` (`asusctl armoury get|set panel_overdrive`) | `asustuf-helper panel-overdrive status|set` |
| RGB/Aura (teclado, luzes, perfis Aura) | `asusctl aura`/`leds`/`asusd` | alvo de delegação; o helper expõe apenas o contrato estável de estado/aplicação |

Leitura de status usa `asusctl`/`asusd` como fonte de verdade. O fallback
sysfs é permitido **somente quando o `asusd` está inativo/ausente**:

- bateria: `/sys/class/power_supply/BAT*/charge_control_end_threshold`;
- `panel_overdrive`: `/sys/class/firmware-attributes/asus-armoury/attributes/panel_overdrive/current_value`.

Se o `asusd` está ativo e a chamada ao `asusctl` falha, o helper devolve
`{ok:false,error:...}` em vez de cair silenciosamente no sysfs (evita leitura
divergente enquanto o daemon é dono do atributo). Escrita em sysfs para
atributos gerenciados pelo `asusd` é proibida: evita disputa entre escritores,
perda de tuning e reaplicação inesperada pelo daemon.

## 2. O que permanece extensão própria

Estas funções não são substituídas pelo `asusctl` e continuam no backend,
helper e scripts do projeto:

- **MUX ao vivo e driver próprio**: `driver/kernel/asustufmux.ko` e
  `mux_switch` (`asustuf-mux-switch`), com preflight/status e `ASUSTUF_MUX_OPT_IN`.
  O `gpu_mux_mode`/`dgpu_disable` do armoury são atributos de firmware com
  efeito após reboot e não substituem a troca ao vivo.
- **Otimizado / auto-MUX**: seleção de modo (`ultimate`, `standard`, `eco`,
  `optimized`) e troca automática de MUX conforme AC/bateria/perfil.
- **GameVisual**: perfis de cor/ICC/LUT e reversão.
- **cardwire / Eco**: bloqueio eBPF da dGPU, serviço `cardwired`, Eco no boot
  (`asustuf-eco-boot.json`, `asustuf-eco-profile.service`) e ajuste opt-in do
  `asusd.ron` para não acordar a dGPU em D3cold.
- **Política automática AC↔bateria**: `asustuf-policy.service` / comando
  `policy auto`, com preservação de D3cold.
- **Áudio / Easy Effects**: presets, autoload, bypass e estado do Flatpak.
- **Detecção de jogos e integrações de sessão**: detecção de processos/jogos,
  atalhos e automações de sessão.
- **Brilho, teclado/RGB legado e ferramentas de diagnóstico**: scripts e
  snapshots próprios; a meta é delegar somente o que o `asusd` já cobre, sem
  regredir os fluxos atuais.

## 3. Contrato do helper (backend)

Todos os comandos imprimem JSON. Em sucesso:

```json
{"ok": true, "supported": true, "limit": 85, "min": 20, "max": 100}
```

```json
{"ok": true, "supported": true, "enabled": true}
```

Em erro de validação, permissão ou falha do `asusctl`:

```json
{"ok": false, "error": "..."}
```

Comandos adicionados em `asustuf-helper`:

- `battery info` — leitura sem root; usa sysfs e/ou `asusctl battery info`.
  Sem bateria/atributo retorna `ok:true, supported:false, limit:null`.
- `battery limit <20..100>` — exige root (`need_root`); valida a faixa,
  executa `asusctl battery limit <n>` e relê o limite.
- `battery oneshot [percent]` — exige root; sem percentual (ou `100`) executa
  `asusctl battery oneshot` **sem argumento**, garantindo carga única até 100%
  e preservando o limite-base. Percentuais diferentes de 100 são recusados na
  fase 1: no `asusctl 6.5.0` o argumento de `oneshot` vira o novo limite-base
  (comportamento confirmado no mapa `docs/integracao-asusctl-mapa.md`), então o
  fluxo correto é ajustar o limite com `battery limit` e depois chamar
  `battery oneshot` sem argumento.
- `panel-overdrive status` — leitura sem root via
  `asusctl armoury get panel_overdrive` com fallback de leitura sysfs;
  ausente retorna `ok:true, supported:false, enabled:null`.
- `panel-overdrive set <0|1|true|false>` — exige root; executa
  `asusctl armoury set panel_overdrive <0|1>` e relê o estado.

Os parsers e validações ficam em `daemon/src/asusctl.rs` e têm testes unitários
com fixtures, sem tocar em hardware.

## 4. Ordem da migração futura de CLI para D-Bus do `asusd`

O `zbus` já é dependência do daemon. A troca deve ser incremental, mantendo o
contrato JSON do helper/UI e um fallback seguro:

1. **Detecção de capacidades**: verificar serviço `xyz.ljones.Asusd` no barramento
   de sistema e o objeto `/xyz/ljones`; manter `asusctl` como fallback quando o
   serviço estiver ausente ou a versão não expuser a propriedade.
2. **Leituras primeiro**: migrar leituras de bateria/perfil/atributos para
   propriedades D-Bus (`xyz.ljones.Platform`, `xyz.ljones.FanCurves`,
   `xyz.ljones.AsusArmoury` em `/xyz/ljones/asus_armoury/<atributo>`), usando
   sysfs apenas como leitura de emergência. Validar que o JSON retornado é
   idêntico ao do CLI.
3. **Escritas de bateria e `panel_overdrive`**: usar os métodos/propriedades do
   `xyz.ljones.Platform` (`ChargeControlEndThreshold`, `OneShotFullCharge`) e do
   `xyz.ljones.AsusArmoury` (`CurrentValue` em `panel_overdrive`) via D-Bus,
   preservando a validação local `20..100` e o fallback para `asusctl` em caso
   de erro de versão. Atenção: `OneShotFullCharge` não recebe percentual; o
   percentual opcional do CLI precisa ser mapeado com cuidado ou mantido no CLI.
4. **Perfis, fan curves e demais atributos armoury**: migrar depois de bateria e
   `panel_overdrive`, reutilizando os parsers/validações e mantendo o modo
   manual atual funcionando.
5. **RGB/Aura**: por último, pois envolve mais interfaces e possível gravação
   em flash/EC; manter o caminho atual até haver equivalente D-Bus validado.
6. **Remover o CLI** apenas quando todos os fluxos acima tiverem fallback
   testado e nenhuma escrita sysfs duplicada existir no código.

Regra de ouro: cada atributo tem **um único escritor**. Se o `asusd` está
gerenciando o atributo, o TUF Control escreve via D-Bus/CLI do `asusd`; se o
`asusd` estiver ausente, a escrita falha com erro claro em vez de cair para
sysfs direto.

## 5. Riscos e mitigações

- **`asusd` ausente ou parado**: leituras continuam por fallback sysfs;
  escritas (`battery limit/oneshot`, `panel-overdrive set`, armoury) retornam
  `{ok:false, error}`. Não tentar contornar com escrita sysfs direta.
- **Tuning desabilitado**: o `asusd` pode rejeitar `asusctl armoury set`
  enquanto o tuning do perfil estiver desligado (`asusctl profile tuning`). O
  erro deve ser propagado; habilitar tuning só de forma explícita e compatível
  com as travas do Eco/D3cold.
- **`ASUSTUF_MUX_OPT_IN`**: a troca de MUX ao vivo continua exclusivamente no
  driver/módulo próprio e exige o opt-in. Nenhum comando desta integração
  (`battery`, `panel-overdrive`, `armoury`) deve acionar MUX ou remover esse
  gate.
- **Reboots pendentes**: atributos de firmware como `gpu_mux_mode` e
  `dgpu_disable` podem ficar pendentes até o próximo boot. A UI deve distinguir
  “aplicado no próximo boot” de falha; o estado ao vivo do painel vem do MUX
  próprio/DRM, não do atributo de firmware.
- **Polkit e root**: `asusctl` pode solicitar autorização via polkit em
  escritas; o helper já exige root via `need_root` (sudo/pkexec), evitando
  prompts interativos inesperados. Leituras devem seguir sem root.
- **D3cold/Eco**: trocas de perfil/tuning do `asusd` podem acordar a dGPU em
  D3cold; o `eco enable` desliga as trocas automáticas e o tuning DC Quiet no
  `asusd.ron`. A integração não deve reativar esses campos nem escrever
  `platform_profile` quando a dGPU estiver suspensa.
- **`panel_overdrive` e perfis**: o `asusd` pode reaplicar `panel_overdrive`
  ao trocar de perfil; o valor lido após `set` é a fonte de verdade e pode
  voltar ao padrão do perfil se outro fluxo o reescrever.
