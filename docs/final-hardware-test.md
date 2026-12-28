# Teste final de hardware guiado (`asustuf-final-hardware-test`)

`bin/asustuf-final-hardware-test` é o teste de aceite **de ponta a ponta** do
ASUS TUF Gaming F15 FX507VV. Diferente do `asustuf-final-test` (que apenas
valida estaticamente, lê relatórios e imprime um roteiro manual), ele executa
as Etapas **A → B → reboot → C** de forma guiada, com estado persistente entre
reboots, restauração automática e relatório consolidado.

As conclusões da investigação de hardware de 2026-12-28 estão incorporadas
diretamente no desenho (ver também [`pendencias-tecnicas.md`](pendencias-tecnicas.md)):
máximo 1 ciclo de MUX por boot, suspensão Hybrid **antes** de qualquer MUX,
validação estrita da fonte de wake RTC, captura de known-issues (Xid 13,
EACCESS de entrada, wake transitório da política Quiet) e aborto imediato em
Xid 31/154/UVM fatal.

> **Aviso:** o modo de execução (sem `--plan`/`--self-test`/`--status`)
> **pede `sudo`**, altera temporariamente MUX/GameVisual/cardwire/perfil/brilho
> e **pode reiniciar a máquina** (`--reboot` ou quando solicitado). Ele não
> apaga logs de testes anteriores. `--self-test`, `--plan` e `--status` não
> tocam no hardware e não precisam de root.

## Arquivos e estado

- Estado persistente: `/var/lib/asustuf-final-hardware-test/state.json`
  (diretório `/var/lib/asustuf-final-hardware-test/`, arquivo 0644 para o
  `--status` funcionar sem root; o snapshot root-only fica no log dir).
- Logs e relatórios: `/var/log/asustuf-lab/final-hardware-<timestamp>/`
  com symlink `/var/log/asustuf-lab/final-hardware-latest`:
  - `final-hardware.log` — log detalhado;
  - `artifacts/` — evidências (preflight, status sysfs, logs de troca MUX,
    dmesg recortado, relatórios/logs do battery-test, resultados numerados);
  - `snapshot/` — snapshot root-only da Etapa B;
  - `REBOOT_REQUIRED` — criado se Xid 31/154 ou UVM fatal for detectado;
  - `report.md` e `report.json` — relatório consolidado (com `known_issues`,
    `reboot_required` e `references`).
- O teste de bateria reutilizado mantém o próprio estado em
  `/var/lib/asustuf-battery-test/state.json` e relatório em
  `/var/log/asustuf-lab/battery-test-latest/`; o relatório final referencia e
  copia esses arquivos para `artifacts/`.

## Comandos e opções

```sh
./bin/asustuf-final-hardware-test --self-test     # valida parser/estado/plano (sem root/hardware)
./bin/asustuf-final-hardware-test --plan          # imprime o roteiro sem executar (sem root)
./bin/asustuf-final-hardware-test --status        # estado/relatórios (sem root; não toca hardware)
./bin/asustuf-final-hardware-test                 # fluxo guiado A -> B -> (reboot) -> C
./bin/asustuf-final-hardware-test --reboot        # reinicia automaticamente ao final da Etapa B (ou em REBOOT_REQUIRED)
./bin/asustuf-final-hardware-test --no-suspend    # pula suspensão em B e passa --no-suspend ao battery-test
./bin/asustuf-final-hardware-test --suspend-method logind   # padrão: rtcwake -m no + systemctl suspend
./bin/asustuf-final-hardware-test --suspend-method rtcwake  # rtcwake -m mem direto
./bin/asustuf-final-hardware-test --wait-charger 300
./bin/asustuf-final-hardware-test --minutes 2     # minutos de consumo na Etapa C (padrão 2; 0 desliga)
./bin/asustuf-final-hardware-test --mux-cycles 1  # somente 1 por boot (Xid 13 em ciclos 2/3)
./bin/asustuf-final-hardware-test --suspend-alarm 25
./bin/asustuf-final-hardware-test --d3cold-wait 45
./bin/asustuf-final-hardware-test --abort         # desarma e restaura snapshot armado (sudo; não reinicia)
./bin/asustuf-final-hardware-test --reset         # aborta (se armado) e remove state.json; logs preservados (sudo)
```

O script se autoeleva com `sudo -E` apenas nos modos que precisam de root
(execução guiada, `--abort`, `--reset`), preservando `ASUSTUF_USER`/`ASUSTUF_ROOT`
como os demais testes. `--self-test`, `--plan` e `--status` rodam como usuário
normal.

Exit codes:

- `--self-test`: `0` se todos os checks internos passarem; `1` caso contrário.
- `--plan` e `--status`: sempre informativos (`0`, salvo erro de uso).
- Execução guiada:
  - `0` ao final da Etapa B quando o teste de bateria foi **armado com
    sucesso** (ainda não é o aceite final), ou `0` na Etapa C somente se
    **todas as etapas obrigatórias** (A+B+C) passarem, sem `FAIL`, sem
    `reboot_required` e com `cleanup_ok=true`;
  - `1` se houver `FAIL`/erro fatal/limpeza pendente/`REBOOT_REQUIRED` ou (na
    Etapa B) falha ao armar o battery-test;
  - `2` se já existe teste armado neste boot / execução incompleta pendente de
    `--abort`/`--reset`.
- `--abort`/`--reset`: `0` se a restauração foi confirmada; `1` se falhou (o
  estado é mantido para nova tentativa).

## Fluxo A/B/C

### Etapa A — verificações estáticas (sem root, sem hardware)

Executada automaticamente no início de um novo teste (também é possível rodar
à parte `./bin/asustuf-final-test --static` e `--self-test`). Registra:

- `final_test_static`: `./bin/asustuf-final-test --static --json` com `0 FAIL`
  (self-tests existentes — inclusive o self-test deste script —, `sh -n`,
  `py_compile`, binários, `.ko`/fontes do driver, helper brightness/policy);
- `final_test_self_test`: `./bin/asustuf-final-test --self-test`;
- `self_test_final_hardware`: `./bin/asustuf-final-hardware-test --self-test`;
- `driver_presente`: `driver/bin/asustuf-mux-{preflight,status,switch}`,
  `driver/kernel/asustufmux.c` e `Makefile`;
- `scripts_presentes`: `asustuf-brightness`, `asustuf-gamevisual`,
  `asustuf-battery-test`, `asustuf-eco-boot` e `asustuf-final-test`
  presentes/executáveis.

Se a Etapa A falhar, o teste para antes de tocar no hardware.

### Etapa B — na tomada (AC online; "tudo conectado à fonte")

Pré-condições (registradas; se falharem, nada é alterado): fonte AC online
(`on_ac=true`), modelo FX507VV, KWin do usuário ativo, painel no iGPU
(`eDP-1`), módulo `asustufmux` descarregado. Em seguida salva snapshot
root-only (cardwire, drop-ins, serviços, `nvidia-powerd`, brilho,
`brightness.json`, `platform_profile`, GameVisual e estado do serviço
`asustuf-policy.service`).

**Ordem segura em um único boot** (não suspender depois de MUX ao vivo):

1. **Serviço de política automática (`asustuf-policy.service`, opt-in):**
   `policy.servico_automatico` — se estiver ativo, é parado; se estiver
   habilitado, é desabilitado durante o teste para não interferir (emite
   alerta no relatório). O estado basal é restaurado ao final da Etapa C (ou
   em falha/abort antes do armamento); durante o reboot armado ele permanece
   inativo/desabilitado.
2. **Driver `asus-tuf-control`**
   - `driver.abi`: ABI esperada **`620.85.02`** tanto em
     `ASUSTUFMUX_ABI_VERSION` (`driver/kernel/asustufmux.c`) quanto no driver
     NVIDIA em execução (`/proc/driver/nvidia/version`).
   - `driver.modulo`: usa `driver/kernel/asustufmux.ko` local; se ausente,
     aceita módulo instalado via `modinfo`; senão tenta `make -C driver/kernel`
     (como usuário da sessão, se possível) e confere o `.ko`.
   - `driver.status_sysfs`: `sh driver/bin/asustuf-mux-status --sysfs-only`
     (somente leitura; confere ABI, `nvidia_get_rm_ops`, GPUs, sem `[FALHA]`).
   - `driver.preflight`: preflight **somente leitura** via
     `asustuf-helper mux preflight` (executa
     `driver/bin/asustuf-mux-preflight` como root; nunca troca o MUX) — exige
     `PASS` e ausência de `RECUSA`.
   - `driver.modulo_descarregado`: `asustufmux` descarregado após
     preflight/status (e de novo no cleanup).
3. **Suspensão/wake curto ANTES de qualquer MUX** (padrão 25 s,
   `--suspend-alarm`; `--suspend-method logind` usa
   `rtcwake -m no -s N` + `systemctl suspend`, `rtcwake` usa
   `rtcwake -m mem -s N`). Executada em Hybrid/iGPU com `cardwired` parado:
   - valida **tempo** compatível com o alarme (`elapsed >= alarme-5 s` e
     `<= alarme+120 s`) **e fonte de wake** RTC/rtc0/IRQ 8: lê
     `/sys/power/pm_wakeup_irq`, `/sys/class/rtc/rtc0/device/irq` e a linha do
     IRQ em `/proc/interrupts`; wake precoce ou por GPIO/outro IRQ **reprova**
     (`suspend.wake_rtc` FAIL — nunca há PASS falso);
   - valida KWin preservado (mesmo PID), painel iGPU, `kscreen-doctor` ativo,
     renderer Intel/eDP-1, brilho > 0 e dmesg pós-wake sem anomalia crítica;
   - avisos de entrada da suspensão (`Atomic commit failed: EACCESS` /
     `There are no outputs`) são confirmados como **perda de DRM master do
     KWin em troca de VT/console (não eBPF do cardwire)**, ficam registrados
     como `known_issue`/SKIP opcional (`suspend.eaccess_entry_conhecido`) e o
     critério de sessão preservada é o **pós-wake** (0 erros pós-wake);
   - **Xid 31/154 ou UVM fatal** no dmesg pós-suspensão: FAIL crítico
     (`suspend.sem_anomalias_criticas`, `suspend.reboot_obrigatorio`), aborta
     imediatamente o restante da Etapa B, grava `REBOOT_REQUIRED`, não arma o
     teste de bateria e pede reboot imediato (com `--reboot`, executa
     `systemctl reboot`).
   - `--no-suspend` registra SKIP opcional.
4. **GameVisual no iGPU**: testa os 9 modos
   (`racing`, `scenery`, `rtsrpg`, `fps`, `cinema`, `vivid`, `eyecare-l1`,
   `eyecare-l2`, `eyecare-l4`) com `asustuf-gamevisual apply --tradeoff
   preferEfficiency` (KMS `GAMMA_LUT` não-identidade, `blob_id != 0`, ≥256
   entradas) e sempre chama `revert`, exigindo retorno ao original/EDID sem
   ICC (`gamevisual.igpu.restore_edid`).
5. **MUX ao vivo — exatamente 1 ida/volta por boot**
   (`--mux-cycles` só aceita `1`; ciclos 2/3 no mesmo boot causam Xid 13)
   - Prepara dois níveis distintos via `asustuf-brightness`: `igpu=50%`
     (aplicado com `--apply`) e `dgpu=80%`; registra
     `muxN.brilho_preparado`.
   - **Ida para dGPU**: `asustuf-helper mux switch dgpu` (o helper chama
     `driver/bin/asustuf-mux-switch` com opt-in e grava log em
     `/var/log/asus-tuf-mux/helper-switch-*.log`). Exige painel em `dgpu`,
     `OK: painel em dgpu` no log, KWin preservado (mesmo PID,
     `SESSÃO PRESERVADA`).
   - **Saída real validada** (`muxN.saida_kwin_nvidia`): `kscreen-doctor -j`
     com output conectado/habilitado **e**
     `nvidia-smi --query-gpu=display_active --format=csv,noheader` contendo
     `Enabled` (com retentativas). Só depois prossegue.
   - **Brilho por modo**: o log de troca precisa conter
     `brightness: por modo` e `bruto do EC após a troca`; o estado
     `asustuf-brightness status --json` precisa manter `igpu=50` e `dgpu=80`,
     e o brilho atual do backlight precisa refletir o valor do modo destino
     (`muxN.log_brilho_*`, `muxN.brilho_dgpu`/`muxN.brilho_igpu`).
   - **GameVisual no dGPU**: `cinema`, `fps`, `eyecare-l4` com
     `preferEfficiency` e fallback automático para `preferAccuracy`; reverte
     sempre para EDID e revalida a saída dGPU antes de voltar.
   - **Retorno para iGPU**: `mux switch igpu`; valida painel iGPU, log
     (incluindo as duas linhas de brilho), KWin/kscreen no iGPU, renderer
     Intel com `eDP-1`, e os dois valores de brilho persistidos.
   - **Retorno emergencial imediato**: em qualquer falha de ida, saída
     inválida, perda de saída no GameVisual ou falha de retorno, o teste força
     `mux switch igpu` (helper e fallback direto no script) e confirma
     painel/kscreen antes de continuar; nunca deixa o sistema no MUX dGPU.
   - **Xid 13 no hotplug do MUX** (ocorre ~0,45–0,58 s após o pós-RM, quando
     o udev/KWin re-prova eDP-2 na NVIDIA): é registrado como **known-issue**
     (`kernel.xid13_known_issue`, SKIP opcional + seção de known issues do
     relatório) e **não reprova sozinho** se a saída KWin/NVIDIA e o
     GameVisual continuarem OK; o teste **não repete MUX neste boot** e
     recomenda reboot antes de qualquer suspensão.
6. **cardwire: bloqueio/desbloqueio e acesso negado** (sem exigir D3cold a
   quente): inicia `cardwired`, configura `experimental-nvidia-block=true` e
   `battery-auto-switch=false`, aplica `Hybrid` e depois `Integrated` (apenas
   com painel no iGPU), confere modo/dGPU `blocked=true` e acesso do usuário
   negado (`/dev/nvidiactl`, `/dev/nvidia0`, `/dev/dri/card*/renderD*`,
   `nvidia-smi`), desbloqueia em `Hybrid` conferindo acesso permitido e para o
   `cardwired`. **D3cold a quente não é exigido** (`cardwire.d3cold_a_quente`
   vira SKIP opcional/limitação conhecida): com KWin/Xwayland/RDD/systemd/
   logind já com fds abertos, o eBPF só nega novas aberturas e a dGPU fica em
   `D0`. O D3cold real só é exigido no boot Eco da Etapa C.
7. **Daemon/helper status e política simulada**:
   - `helper.status`: `asustuf-helper status` com `ok=true` e ABI ok;
   - `daemon.status`: `asustufd` D-Bus `Ping`/`GetStatus` (se não estiver
     rodando, sobe temporariamente como usuário e para no cleanup);
   - `policy.simulada_ac`: `helper policy --dry-run --simulate-ac 1` →
     `optimized-ac` com `cardwire hybrid` + `asus_profile Performance`;
   - `policy.simulada_bateria`: `--simulate-ac 0` → `optimized-battery` com
     `cardwire integrated` + `asus_profile Quiet`.
8. **Kernel**: `kernel.sem_anomalias_criticas` varre o dmesg desde o início da
   Etapa B. `ACPI Error` (fora o `SEN2` benigno), `BUG:`/`Oops:`, falha de
   hardware/MCE/AER fatal, UVM fatal, Xid 31/154 e demais Xid diferente de 13
   reprovam. Xid 13 é categorizado como known-issue (aviso) conforme acima;
   Xid 31/154/UVM fatal grava `REBOOT_REQUIRED` e reprova/aporta.

**Limpeza/restauração (sempre ao final, inclusive em falha):** painel iGPU
(com retorno emergencial se preciso), GameVisual revertido para EDID,
`/etc/cardwire` e `/var/lib/cardwire` restaurados do snapshot (com digest),
drop-ins temporários removidos/restaurados, `cardwired` (enabled/active) e
`nvidia-powerd` como antes, `brightness.json` restaurado byte a byte, brilho
basal, `platform_profile` basal (helper ou sysfs direto), `asustufmux`
descarregado, daemon próprio parado e sessão KWin/kscreen conferida. Em
falha/abort antes do armamento (ou ao final da C), `asustuf-policy.service` é
restaurado ao estado basal.

**Armamento do teste de bateria:** somente se A+B passarem sem `FAIL`, sem
SKIP não opcional, sem `reboot_required` e com `cleanup_ok=true`. O teste
final chama `./bin/asustuf-battery-test` **uma única vez** (sem `--reboot`):
ele salva o snapshot do estado já restaurado, configura `cardwired` em
`Integrated` persistido e cria os drop-ins systemd que iniciam o `cardwired`
antes do display manager. Em seguida o teste grava `status=armed_battery`,
mostra o relatório e pede para reiniciar (ou executa `systemctl reboot` com
`--reboot`).

> **Por que reiniciar?** O teste de bateria precisa que o `cardwired` esteja
> ativo em `Integrated` **antes** do display manager/KWin. Fazer
> `cardwire set integrated` a quente não coloca a dGPU em D3cold porque
> KWin/Xwayland/RDD/systemd/logind já mantêm os nós/fds abertos. O boot com os
> drop-ins é o que valida o Eco real.

### Etapa C — após o reboot, na bateria

Após o login no KDE, rode novamente `./bin/asustuf-final-hardware-test`. O
script detecta `status=armed_battery` com boot diferente e:

1. Espera o KWin do usuário e confirma o reboot (`reboot_confirmado`).
2. Garante `asustuf-policy.service` inativo antes da verificação
   (`policy.servico_automatico`).
3. **Pedido de fonte:** se o carregador ainda estiver conectado (ou bateria
   `Charging`/`Full`), imprime e loga
   `AGUARDANDO DESCONECTAR O CARREGADOR — fonte ainda online ...` a cada 5 s
   (com destaque no terminal a cada 15 s) até desconectar ou estourar
   `--wait-charger` (padrão 300 s). Em timeout registra `FAIL`
   (`fonte_bateria`/`excecao`) e restaura o snapshot armado via
   `battery-test --abort`.
4. **Reuso do `asustuf-battery-test`:** com a fonte em bateria, executa
   `./bin/asustuf-battery-test --minutes N --wait-battery ... --d3cold-wait ...`
   (e `--no-suspend` se pedido) como **subprocesso**, transmitindo a saída para
   o terminal e `artifacts/battery-test-verify.log`. Não há segundo
   armamento nem segundo reboot: o estado do battery-test já foi armado na
   Etapa B e é verificado uma única vez neste boot. Se você tiver rodado o
   battery-test manualmente neste boot, o relatório existente é reutilizado.
   O battery-test cobre:
   - fonte em bateria/descarga e estado inicial;
   - checks de Eco/boot: `cardwired` antes do display manager/KWin
     (`boot.ordem_cardwired_antes_do_display_manager`), `Switched to
     Integrated`, modo `Integrated`, dGPU bloqueada, acesso negado,
     `nvidia-powerd` parado, KWin no iGPU/eDP-1, D3cold no boot, dmesg sem
     anomalias;
   - política Optimized real (`policy --execute` → `cardwire Integrated` +
     `perfil Quiet` + `platform_profile` quiet + D3cold estável pós-política).
     O wake transitório de ~22,5 s da dGPU causado provavelmente pelas
     escritas do `asusd` em atributos `asus-armoury` (`nv_temp_target`/PPT/
     `panel_overdrive`) é estabilizado antes do consumo e registrado como
     `known_issue.politica_quiet_wake` (achado), **não** como falha se o
     D3cold estabilizar;
   - consumo (padrão 2 min, amostras com D3cold em todas, média geral e média
     só em D3cold, Δenergia e autonomia);
   - suspensão RTC na bateria (30 s; `--no-suspend` pula) e validação pós-wake
     (sessão, perfil Quiet, bateria, D3cold, dmesg);
   - estado final e limpeza/restauração do battery-test.
5. **Importação, revalidação de RTC e known-issues:** todos os resultados do
   `report.json` do battery-test entram no relatório consolidado (etapa `C`);
   o teste final **revalida `suspend.wake_rtc`** do battery-test com a mesma
   regra estrita (tempo >= alarme-5 s e fonte RTC/rtc0/IRQ 8): um PASS antigo
   com wake precoce/GPIO (`wake_irq=14` etc.) é rebaixado para **FAIL**
   (`battery_test.wake_rtc_revalidado`, sem PASS falso); registra também
   known-issues de avisos de entrada EACCESS (`known_issue.eaccess_entry_bateria`)
   e do wake transitório da política Quiet. Confere presença dos checks
   obrigatórios (`battery_test.cobertura`) e limpeza (`battery_test.limpeza`).
   Em falha/limpeza pendente/relatório ausente chama `battery-test --abort`
   para restaurar o snapshot (`battery_test.restauracao_emergencial`).
6. **Verificação independente:** sessão KWin/kscreen/painel iGPU
   (`cleanup.sessao_kwin`), brilho basal e `brightness.json`
   (`cleanup.brilho_basal`), `platform_profile` basal
   (`cleanup.perfil_plataforma`), `asustufmux` descarregado
   (`cleanup.modulo_descarregado`), `cardwired`/drop-ins/arquivos restaurados
   e `mode.json` seguro (`cleanup.cardwire_restaurado`), dmesg crítico do boot
   (`kernel.dmesg_boot_sem_criticos`, com Xid 13 como known-issue e Xid
   31/154/UVM fatal como falha + `REBOOT_REQUIRED`) e `estado_final`.
7. **Restauração do serviço de política** e **relatório consolidado:**
   `asustuf-policy.service` volta ao estado basal
   (`cleanup.servico_politica_auto`); grava `report.md`/`report.json` no log
   dir da Etapa B, com contagens por etapa, tabelas de resultados A/B/C,
   integração com o battery-test (incluindo resumo do consumo), snapshot
   basal, known issues, `reboot_required`, referência a
   `docs/pendencias-tecnicas.md` e caminhos de arquivos. Atualiza
   `state.json` e retorna o exit code coerente.

## SKIPs permitidos

Um `SKIP` só é aceito no exit code final quando marcado como **opcional**:

- `suspend.wake_rtc` (Etapa B) e testes `suspend.*` do battery-test (Etapa C)
  quando `--no-suspend` foi usado explicitamente;
- `cardwire.d3cold_a_quente` na Etapa B (limitação conhecida; exigência é
  D3cold no boot Eco da C);
- `gamevisual.dgpu` na Etapa B se nenhum ciclo MUX dGPU ficou disponível (a
  falha do MUX em si já reprova);
- `battery.consumo_medido` se `--minutes 0` foi usado explicitamente;
- registros de known-issue (`kernel.xid13_known_issue`,
  `suspend.eaccess_entry_conhecido`, `known_issue.politica_quiet_wake`,
  `known_issue.eaccess_entry_bateria`) quando aplicáveis.

Qualquer outro SKIP conta como pendência e reprova o teste. Em particular,
qualquer `FAIL` em `suspend.wake_rtc` (incluindo fonte de wake não-RTC ou
wake precoce) reprova.

## Como interpretar o relatório

- `report.json` traz `status` (`passed`, `completed_with_failures`, `failed`,
  `armed_battery`, `aborted`), `counts` totais e `stage_counts` (A/B/C),
  `results` (cada item com `stage`, `test`, `status`, `optional`, `summary`,
  `data`), `baseline`, `cleanup_ok`, `cleanup`, `cleanup_stage_c`,
  `known_issues` (lista com `kind`, `stage`, `summary`, `data`),
  `reboot_required`/`reboot_required_reason`, `battery_test` (log dir armado),
  `battery_report` (status/contagens/limpeza do battery-test),
  `battery_summary` (resumo do consumo) e `references`.
- `report.md` apresenta o mesmo conteúdo em tabelas por etapa, seção
  **Known issues / avisos registrados**, seção **REBOOT OBRIGATÓRIO** (quando
  aplicável) e resumo automático das falhas.
- **Aceite completo:** `status=passed`, `FAIL=0`, `cleanup_ok=true`, nenhum
  SKIP não opcional, `reboot_required=false`, e as evidências da Etapa C
  (battery-test) com `cleanup_ok=true`. `status=armed_battery` significa que
  A+B passaram e o sistema está aguardando o reboot para a Etapa C — **não é
  o aceite final**.
- Falhas comuns e leitura:
  - `driver.preflight`/`driver.abi`/`driver.modulo`: driver ausente, `.ko` não
    compilado/instalado, versão NVIDIA diferente de `620.85.02` ou `make -C
    driver/kernel` falhou;
  - `muxN.*`: falha mecânica/saída dGPU (KWin sem output ou `display_active`
    diferente de `Enabled`), brilho por modo não persistido/divergente ou log
    sem as linhas de brilho; em qualquer caso o retorno emergencial foi
    acionado;
  - `suspend.wake_rtc`: reprova se acordou antes do alarme (`early_wake`), se
    `wake_irq` não é RTC/rtc0/IRQ 8 (ex.: GPIO/INTC1055), ou se KWin/painel
    não sobreviveram; `suspend.reboot_obrigatorio`/`REBOOT_REQUIRED`: Xid
    31/154 ou UVM fatal — reiniciar imediatamente;
  - `kernel.sem_anomalias_criticas` / `kernel.dmesg_boot_sem_criticos`:
    ACPI/BUG/Oops/UVM/Xid != 13 no dmesg; Xid 13 aparece como
    `known_issue`/SKIP opcional;
  - `battery_test.*` e checks importados da Etapa C: fonte não removida,
    cardwired fora de ordem, D3cold não atingido, política Quiet não efetiva,
    consumo com D3cold intermitente, suspensão sem wake/RTC válido ou com
    erros pós-wake, ou limpeza pendente;
  - `cleanup.*`: restauração incompleta — verifique `cleanup_ok=false` e use
    `--abort`/`--reset` ou repita o teste; o relatório não apaga logs antigos.

## Riscos conhecidos (conclusões de `docs/pendencias-tecnicas.md`)

- **Xid 13 no hotplug do MUX** (`kwin_wayland`, `Graphics Exception: Shader
  Program Header 18`): ocorre ~0,45–0,58 s após o pós-RM quando o udev/KWin
  re-prova eDP-2 na NVIDIA, tipicamente em ciclos 2/3 do mesmo boot. O KWin
  recria o contexto GL e saída/GameVisual continuam OK. Mitigação do teste:
  **no máximo 1 ida/volta de MUX por boot** (`--mux-cycles` só aceita 1);
  se aparecer, registrar como **known-issue/aviso** (não reprova sozinho se a
  saída/GameVisual estiverem OK), **não repetir MUX** e recomendar reboot
  antes de suspender.
- **Xid 31/154 na suspensão** (MMU fault CE2, `recovery=OS Reboot`; bug do
  driver NVIDIA open 620.85.02 no caminho de suspend, exposto após MUX ao
  vivo; não é cardwire nem `nvidia-powerd`): a suspensão Hybrid é feita
  **antes de qualquer troca de MUX** no mesmo boot; **nunca** suspender no
  MUX dGPU nem depois de MUX ao vivo no mesmo boot. Após Xid 154/UVM fatal o
  teste **aborta o restante**, grava `REBOOT_REQUIRED`, não arma o teste de
  bateria e pede reboot imediato (com `--reboot`, reinicia). A Etapa C
  (bateria, após reboot armado com cardwired Integrated) não faz MUX, então
  pode suspender com segurança.
- **EACCESS + “There are no outputs” na entrada da suspensão**: confirmado
  como perda de DRM master do KWin em troca de VT/console (não é bloqueio do
  eBPF no iGPU); pós-wake recupera (mesmo PID, eDP-1, Intel). Os eventos de
  entrada ficam registrados como avisos/known-issue separados dos erros
  pós-wake; o critério de sessão preservada é o pós-wake (KWin mesmo PID,
  painel iGPU, renderer Intel, kscreen/kscreen-doctor ok, dmesg sem crítico
  fatal). O método padrão `logind` (`rtcwake -m no` + `systemctl suspend`)
  dá ao KWin a chance de parar antes da troca de console; `rtcwake` direto
  continua disponível via `--suspend-method rtcwake`.
- **RTC/falso PASS na suspensão**: no battery-test anterior o alarme era 30 s
  mas retornou em 11,4 s com `wake_irq=14` (GPIO/INTC1055), não RTC (IRQ 8).
  O teste final **não aceita** rc/tempo isoladamente: exige
  `elapsed >= alarme-5 s` **e** indício de RTC/rtc0/IRQ 8, registra
  `wake_irq`/`rtc_irq`/linha de `/proc/interrupts` e revalida
  `suspend.wake_rtc` importado do battery-test na Etapa C; se a fonte não for
  RTC ou o wake for precoce, o resultado é **FAIL** (sem PASS falso).
- **Política Quiet acorda a dGPU ~22,5 s**: causa provável confirmada é o
  `asusd` escrevendo atributos `asus-armoury` (`nv_temp_target`/PPT/
  `panel_overdrive`) ao aplicar Quiet (não é cardwire/comfy/CUDA). Na Etapa C
  o battery-test estabiliza o D3cold após `policy --execute` antes de medir o
  consumo; o wake transitório é registrado como **known-issue/achado**
  (`known_issue.politica_quiet_wake`) e não falha se o D3cold estabilizar.
  `asustuf-policy.service` (política automática opt-in) é mantido
  inativo/desabilitado durante o teste e restaurado ao final.
- **D3cold a quente não ocorre**: KWin/Xwayland/RDD/systemd/logind mantêm fds
  abertos; o eBPF só nega novas aberturas. Na Etapa B (tomada) não se exige
  D3cold com cardwire a quente — valida-se bloqueio/desbloqueio/acesso negado
  e registra-se SKIP/limitação conhecida; o D3cold real é exigido na Etapa C
  (boot Eco com cardwired antes do display manager).
- **Tela apagada em troca de MUX**: aguarde a reversão automática; se
  persistir, reinicie pelo botão de energia (o boot volta ao Hybrid/iGPU). O
  teste tenta retorno emergencial pelo helper e fallback direto, mas um erro
  de firmware/driver pode exigir reboot.
- **Ordem importa**: suspensão Hybrid antes de MUX, 1 único ciclo MUX,
  GameVisual, cardwire por último; nunca `cardwire Integrated` com painel no
  MUX dGPU; o armamento do battery-test só acontece após a restauração
  completa da Etapa B. Não remova manualmente os drop-ins nem rode outro
  teste de cardwire/MUX entre B e o reboot; use `--abort`/`--reset` para
  desarmar e restaurar.
- **Requisitos de ambiente**: `cardwire`/`cardwired`, `asusctl`/`asusd`,
  `python3-dbus` (para daemon/inibição), `kscreen-doctor`, `qdbus6`,
  `nvidia-smi`, `rtcwake`, KDE Plasma/KWin em Wayland e o helper/daemon
  compilados. Sem o driver `driver/` ou sem `.ko` compilável, a Etapa B
  reprova no preflight.

## Limitações

- A transição física AC↔bateria é manual: o teste pede para desconectar o
  carregador na Etapa C e aguarda; a volta para AC não é testada.
- O teste não valida o caminho de fallback WMI com reboot
  (`asustuf-mux-reboot-wmi`), nem faz soak longo; para soak use
  `asustuf-night-run --hours 4/8`. Para um roteiro manual equivalente, veja
  `docs/final-test.md`.
- A suspensão da Etapa C é executada pelo `asustuf-battery-test` (30 s) e
  revalidada pelo teste final; o `battery-test` não foi modificado (fora do
  escopo), por isso a correção de RTC é aplicada na importação/revalidação.
  Se o battery-test abortar ou não gerar relatório, o teste final chama
  `--abort` para restaurar o snapshot.
- A Etapa B altera temporariamente brilho por modo (`igpu=50%`, `dgpu=80%`);
  o estado `brightness.json` original e o brilho basal são restaurados no
  cleanup. Se a sessão ficar em MUX dGPU por falha extrema, o teste tenta
  voltar ao iGPU e registra a falha de cleanup; reinicie se necessário.
- A restauração de arquivos/digests do cardwire na Etapa C é feita pelo
  battery-test (checks importados); o teste final verifica de forma
  independente existência dos diretórios/drop-ins, serviço `cardwired`,
  `mode.json` seguro, `platform_profile`, brilho e `brightness.json`.
- A detecção de Xid 31/154/UVM fatal na suspensão da Etapa C ocorre após o
  retorno do subprocesso do battery-test (não é possível interrompê-lo no
  meio sem modificar o arquivo original); na Etapa B o aborto é imediato.
- O `--self-test` valida parser, estado, importação/revalidação de resultados
  do battery-test, categorização de Xid e regra de wake RTC, sem simular
  hardware nem executar `systemctl reboot`.

## Verificações sem hardware

```sh
chmod +x bin/asustuf-final-hardware-test
python3 -m py_compile bin/asustuf-final-hardware-test
./bin/asustuf-final-hardware-test --self-test
./bin/asustuf-final-hardware-test --plan
./bin/asustuf-final-hardware-test --status
./bin/asustuf-final-test --static
./bin/asustuf-final-test --self-test     # 22 checks atuais passam
./bin/asustuf-night-lab --self-test
```
