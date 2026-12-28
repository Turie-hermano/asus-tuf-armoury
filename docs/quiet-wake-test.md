# Teste direcionado do wake da dGPU no perfil `Quiet`

`bin/asustuf-quiet-wake-test` investiga e valida a mitigação da pendência P1
descrita na seção 4 de [`pendencias-tecnicas.md`](pendencias-tecnicas.md):
aplicar o perfil `Quiet` (ou a política `optimized-battery`) acorda a dGPU de
`D3cold` para `D0` por ~22 s, mesmo com a dGPU bloqueada pelo cardwire, e gera
`NVRM nvAssert PlatformRequestHandler/PshareStatus`.

O teste roda em **boot Eco** (o `cardwired` inicia em `Integrated` antes do
display manager, então a dGPU realmente atinge `D3cold`) e **na bateria** (os
valores de tuning do `Quiet` em DC são diferentes dos de AC). Ele exige root
para escrever atributos do `asus-armoury` e `/etc/asusd/asusd.ron`, mede o
estado de energia pelo daemon do cardwire (`cardwire gpu <id> --power`) e
restaura tudo ao final, mesmo em falha.

## Uso

```sh
./bin/asustuf-quiet-wake-test              # 1) arma o Eco/bateria (snapshot + drop-ins + cardwired Integrated) e pede reboot
./bin/asustuf-quiet-wake-test --reboot     # igual, reiniciando automaticamente
# após o login no KDE, na bateria:
./bin/asustuf-quiet-wake-test              # 2) mede, isola atributos, valida mitigação e restaura
./bin/asustuf-quiet-wake-test --abort      # desarma/restaura sem verificar (sudo)
./bin/asustuf-quiet-wake-test --status     # estado atual (sudo)
./bin/asustuf-quiet-wake-test --self-test  # testes internos (não precisa root)
```

Opções da verificação: `--wait-battery 300` (espera desconectar o carregador),
`--d3cold-wait 45` (espera o D3cold inicial no boot),
`--window 12` (janela sem wake após cada ação), `--return-timeout 35` (tempo
máximo para voltar a `D3cold` estável após um wake), `--no-direct-cardwire`
(pula o diagnóstico `cardwire set integrated` direto).

Estado: `/var/lib/asustuf-quiet-wake-test/state.json`.
Relatórios: `/var/log/asustuf-lab/quiet-wake-<timestamp>/` (symlink
`quiet-wake-latest`), com `report.md`, `report.json` e, por sonda, o dmesg novo
e o journal do `asusd` (`artifacts/probe-*-dmesg.txt` / `-asusd.log`).

## Fases da verificação

1. **Baseline sem ação** (`probe.baseline_sem_acao`): `D3cold` deve permanecer
   estável por alguns segundos (controle).
2. **Helper cardwire já no modo** (`probe.cardwire_helper_early_return`):
   `asustuf-helper cardwire set integrated` deve retornar
   `skipped=already_in_mode` e **não** acordar a dGPU.
3. **Diagnóstico opcional** (`diagnostico.cardwire_set_direto`): chamada
   direta `cardwire set integrated` (sem early-return) sobre `D3cold`, para
   separar um eventual efeito do próprio cardwire.
4. **Perfil Quiet original** (`probe.perfil_quiet_original`):
   `asusctl profile set Quiet` a partir de `balanced` com o
   `/etc/asusd/asusd.ron` original. Mede o wake conhecido (onset, duração em
   `D0`, retorno a `D3cold` estável, `NVRM nvAssert`) e captura o journal do
   `asusd` com os atributos escritos.
5. **Escrita direta de `platform_profile`** com `asusd` ativo
   (`probe.platform_profile_direto_asusd_ativo`) e depois com `asusd` parado
   (`probe.platform_profile_direto_asusd_parado`): separa o efeito do
   kernel/ACPI do efeito do tuning do `asusd`.
6. **Isolamento dos atributos `asus-armoury`** com `asusd` parado
   (`probe.atributo_<nome>`): para cada um de `nv_temp_target`,
   `nv_dynamic_boost`, `ppt_pl1_spl`, `ppt_pl2_sppt` e `panel_overdrive`,
   escreve um valor alternativo válido diferente do atual (quando há faixa),
   monitora `D3cold`→`D0`/NVRM assert e restaura o valor anterior. O relatório
   lista quais atributos acordam a dGPU (`analise.isolamento_atributos`).
7. **Mitigação por `/etc/asusd/asusd.ron`** (reload a quente via inotify; o
   arquivo é restaurado no fim):
   - `v1_sem_tuning_quiet`: `dc_profile_tunings.Quiet.enabled = false`
     (mantém `armoury_settings`/`PanelOverdrive`);
   - se ainda acordar, `v2_sem_tuning_e_sem_armoury_settings`: além de
     desabilitar o tuning DC do `Quiet`, esvazia `armoury_settings` para o
     `asusd` não reescrever `panel_overdrive` em cada troca de perfil.

   Para a variante que passar, o teste valida com a dGPU em `D3cold`:
   - **guarda D3cold**: `policy --execute` a partir de `balanced` deve retornar
     `skipped=d3cold_preservado`, manter o perfil e **não** acordar a dGPU;
   - **troca explícita Balanced→Quiet** (`helper profile set Quiet`): o wake de
     ~22 s causado pela escrita de `platform_profile` (limitação ACPI/firmware) é
     registrado, mas exige **0 NVRM asserts e 0 writes de atributos**;
   - **steady-state Eco**: `policy --execute` já em `Quiet/Integrated` e a
     repetição idempotente devem ter **0 wake / 0 NVRM assert** (`already_current`
     + `already_in_mode`).
8. **Limpeza/restauração**: `/etc/asusd/asusd.ron` original, atributos
   `asus-armoury` basais, perfil de plataforma, cardwire/drop-ins/serviço,
   `nvidia-powerd`, brilho e sessão KWin.

## Critérios de aceite

- `analise.isolamento_atributos`: identifica os atributos com escrita efetiva
  que acordam, as escritas rejeitadas (`EBUSY`/`EINVAL`) e se a escrita direta
  de `platform_profile` (mesmo com `asusd` parado) acorda a dGPU.
- `resultado.mitigacao`: PASS quando ao menos uma variante passa na guarda
  D3cold (0 wake), na troca explícita (0 NVRM assert/attrs) e no steady-state
  Quiet/Integrated (0 wake), mantendo `Quiet` e `D3cold`.
- `cleanup.*`: todos os estados restaurados; `boot.cardwired_ativo`,
  `cardwire.d3cold_boot`, `session.estavel_apos_probes` e
  `kernel.sem_anomalias_apos_testes` devem passar.

## Resultado do 1º run (2026-12-28 19:27–19:37, boot `99d1c5cc`)

Relatório bruto e evidências: `results/20261228-192702-quiet-wake/`.

**57 PASS / 3 FAIL / 0 SKIP, limpeza OK** — os 3 FAIL eram do critério antigo
que exigia 0 wake numa troca Balanced→Quiet; os dados provaram a causa:

- **platform_profile é gatilho de wake por si só:** escrita direta
  `platform_profile=quiet` com `asusd` parado → D0 em **2,07 s**, **21,99 s**
  fora de D3cold, 2 `NVRM nvAssert`; com `asusd` ativo → D0 em 1,04 s, 21,71 s,
  4 asserts.
- **`nv_temp_target` também acorda e gera assert:** 85→87 com `asusd` parado →
  D0 em 1,03 s, 21,71 s, 2 asserts. `panel_overdrive` não acorda (1→0);
  `nv_dynamic_boost` retorna `EINVAL` (max=0); `ppt_pl1_spl`/`ppt_pl2_sppt`
  retornam `EBUSY` (exigem fan curve ativa) e não acordam.
- **`cardwire` e baseline não acordam:** early-return do helper
  (`skipped=already_in_mode`), `cardwire set integrated` direto e baseline
  ficaram em D3cold (0 s fora).
- **Perfil Quiet original:** D0 em 1,14 s, 21,93 s fora de D3cold, 2 asserts;
  attrs alterados `nv_temp_target 87→85` e `ppt_pl1_spl 45→40` (escrita PPT
  falha/reverte com `EBUSY` sem fan curve).
- **v1 (`dc_profile_tunings.Quiet.enabled=false`) e v2 (+`armoury_settings={}`):**
  `attrs_delta={}` e **0 NVRM asserts**, mas Balanced→Quiet ainda acorda
  21,7 s (D0 em 2,22 s) porque a própria escrita de `platform_profile` é o
  gatilho ACPI/firmware. Desabilitar tuning é necessário para eliminar o
  assert, mas não elimina o wake da troca de perfil.

**Conclusão:** o wake só é eliminado **não escrevendo `platform_profile` com a
dGPU em D3cold**. No boot Eco em bateria o perfil já sobe `Quiet` antes do
D3cold; a política faz early-return e, se o perfil estiver diferente, preserva
D3cold (`skipped=d3cold_preservado`) adiando a troca para o próximo boot. O
`eco enable/disable` do helper agora gerencia a unit `asustuf-eco-profile.service`
(aplica Quiet/Performance no início do boot) e o patch em
`/etc/asusd/asusd.ron` (sem trocas automáticas AC↔bateria e sem tuning DC
Quiet), restaurando ambos no disable. O teste foi atualizado para validar
guarda D3cold, troca explícita sem assert e steady-state sem wake; falta a
validação em hardware com `eco enable` real + reboot.

## Relação com o teste final

O `bin/asustuf-final-hardware-test` (Etapa C) e o `bin/asustuf-battery-test`
continuam aceitando o wake transitório como known-issue e medindo o consumo
depois de `_wait_d3cold_stable`. Com o `eco enable` atualizado, o boot Eco em
bateria já sobe Quiet antes do D3cold e a política em steady-state não escreve
`platform_profile`; o teste final pode evoluir para exigir 0 wake quando o
perfil já está Quiet (fail se houver write/assert).
