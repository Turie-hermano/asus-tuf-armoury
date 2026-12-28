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

   Para a variante que passar, o teste ainda valida com a dGPU em `D3cold`:
   `asustuf-helper profile set Quiet`, `asustuf-helper policy --execute`
   (bateria, com cardwire em early-return) e a repetição idempotente de
   `policy --execute` já em `Quiet/Integrated`. Critério: `platform_profile`
   final `quiet`, **0** transições `D3cold`→fora de `D3cold`, **0** novos
   `NVRM nvAssert` em cada janela, `D3cold` mantido.
8. **Limpeza/restauração**: `/etc/asusd/asusd.ron` original, atributos
   `asus-armoury` basais, perfil de plataforma, cardwire/drop-ins/serviço,
   `nvidia-powerd`, brilho e sessão KWin.

## Critérios de aceite

- `analise.isolamento_atributos`: identifica o(s) atributo(s) que acordam ou
  mostra que a escrita direta de `platform_profile` (sem `asusd`) é a causa.
- `resultado.mitigacao`: PASS quando ao menos uma variante de configuração
  elimina o wake em `profile set Quiet`, em `policy --execute` e na repetição,
  mantendo `Quiet` e `D3cold`.
- `cleanup.*`: todos os estados restaurados; `boot.cardwired_ativo`,
  `cardwire.d3cold_boot`, `session.estavel_apos_probes` e
  `kernel.sem_anomalias_apos_testes` devem passar.

## Relação com o teste final

O `bin/asustuf-final-hardware-test` (Etapa C) e o `bin/asustuf-battery-test`
continuam aceitando o wake transitório como known-issue e medindo o consumo
depois de `_wait_d3cold_stable`. Depois deste teste direcionado, a correção de
produto (aplicar a configuração do `asusd` que elimina o wake, de forma
opt-in/gerenciada) deve ser integrada ao helper/UI e o teste final pode passar
a exigir **0 wake** na política `Quiet`.
