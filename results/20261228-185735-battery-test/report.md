# Teste na bateria — ASUS TUF FX507VV

- **Status:** `completed_with_failures`
- **Criado:** 2026-12-28T18:57:35-03:00  **Atualizado:** 2026-12-28T19:03:59-03:00
- **Boot armado:** `6190c6f2-d0f4-442a-bca7-9cc68b0ed884`  **Boot atual:** `c9f98268-79bc-447b-af38-737237901657`
- **Modelo / BIOS / kernel:** ASUS TUF Gaming F15 FX507VV_FX507VV / FX507VV.332 / 7.4.0-3-cachyos
- **Driver NVIDIA / cardwire:** NVRM version: NVIDIA UNIX Open Kernel Module for x86_64  620.85.02  Release Build  (notroot@)  Thu Dec 24 12:42:33 UTC 2026 / cardwire-cli 0.12.5
- **Display manager:** `plasmalogin.service`  **Perfil base:** `balanced`
- **Log dir:** `/var/log/asustuf-lab/battery-test-20261228-185735`
- **Resultados:** PASS=42  FAIL=1  SKIP=0
- **Limpeza/restauração:** OK

## Resumo

Foram registradas **1 falhas**:

- `battery.d3cold_pos_politica` — D3cold estável=False em 40.2s; transição fora do D3cold=True; amostras=[{'t': 0.0, 'power_state': 'D3cold'}, {'t': 2.0, 'power_state': 'D0'}, {'t': 24.1, 'power_state': 'D3cold'}]

## Destaques

- **`battery.fonte_bateria` — PASS:** on_ac=False status='Discharging' capacidade=91% energia=64.18Wh potência=0.00W
- **`battery.estado_inicial` — PASS:** BAT0 Discharging 91% energia=64.18/70.53Wh ciclos=None potência=0.00W
- **`battery.politica_plano` — PASS:** policy='optimized-battery' ac_online=False ações=[('cardwire', 'integrated'), ('asus_profile', 'Quiet')]
- **`battery.politica_executada` — PASS:** helper ok=True perfil_plataforma='quiet' cardwire='Integrated' dGPU_bloqueada=True
- **`battery.d3cold_pos_politica` — FAIL:** D3cold estável=False em 40.2s; transição fora do D3cold=True; amostras=[{'t': 0.0, 'power_state': 'D3cold'}, {'t': 2.0, 'power_state': 'D0'}, {'t': 24.1, 'power_state': 'D3cold'}]
- **`battery.consumo_medido` — PASS:** 13 amostras em 120.0s: potência média=12.44W (média só em D3cold=12.44W; min=10.2 max=20.6), energia Δ=0.0Wh, carga 90%->90%, autonomia estimada=5.1h (D3cold=5.1h), em_bateria_sempre=True, sem_carregar=True, D3cold_em_todas=True (fora=0), duração_ok=True
- **`battery.d3cold_apos_consumo` — PASS:** D3cold=True em 0.0s final=D3cold
- **`battery.estado_final` — PASS:** on_ac=False bateria=89% status='Discharging' perfil='quiet' cardwire='Integrated' bloqueada=True D3cold=True painel=igpu kwin=2064 renderer='Intel / Mesa Intel(R) Graphics (RPL-P)' erros_saida=0 dmesg_crit=0

### Suspensão na bateria

- `suspend.wake_rtc` **PASS** — rc=0 decorrido=32.9s (alarme 30s) rtc_acordou=True kwin_preservado=True painel=igpu->igpu brilho=11.0% wake_irq='9'
- `suspend.sessao_preservada` **PASS** — KWin pid=2064 renderer='Intel / Mesa Intel(R) Graphics (RPL-P)' outputs=['eDP-1'] erros_saida_pós_wake=0 avisos_no_entry=11
- `suspend.cardwire_e_d3cold` **PASS** — modo='Integrated' bloqueada=True D3cold=True em 18.1s final=D3cold
- `suspend.sem_anomalias_criticas` **PASS** — dmesg pós-wake: críticas=0 avisos=0
- `suspend.bateria_e_perfil_quiet` **PASS** — pós-wake: on_ac=False status='Discharging' capacidade=89% perfil='quiet'

## Resultados

| Teste | Status | Resumo |
|---|---|---|
| `setup.snapshot` | PASS | snapshot salvo em /var/log/asustuf-lab/battery-test-20261228-185735/snapshot: /etc/cardwire=sim /var/lib/cardwire=sim; cardwired enabled='disabled' active='inactive'; nvidia-powerd active='active'; painel=igpu; brilho=11.0% |
| `setup.cardwire_configurado` | PASS | cardwire set integrated rc=0 out='Mode has been set to Integrated'; configs={'experimental-nvidia-block': {'rc': 0, 'out': 'ExperimentalNvidiaBlock set to true', 'err': ''}, 'battery-auto-switch': {'rc': 0, 'out': 'BatteryAutoSwitch set to false', 'err': ''}} |
| `setup.mode_integrated_persistido` | PASS | cardwire get mode='Integrated'; mode.json='{\n  "mode": "integrated"\n}' |
| `setup.cardwired_parado_antes_do_reboot` | PASS | cardwired active='inactive' (aplica no próximo boot) |
| `setup.dropins_e_habilitacao` | PASS | daemon-reload rc=0; enable rc=0; cardwired enabled='enabled'; dropins carregados=True (cardwired=/etc/systemd/system/cardwired.service.d/10-asustuf-eco-boot.conf; plasmalogin.service=/etc/systemd/system/plasmalogin.service.d/10-asustuf-eco-boot.conf) |
| `setup.armado` | PASS | teste armado para o próximo boot (boot atual 6190c6f2…): cardwired iniciará antes de plasmalogin.service com modo Integrated persistido |
| `boot.reboot_confirmado` | PASS | boot armado=6190c6f2… → boot atual=c9f98268… |
| `battery.fonte_bateria` | PASS | on_ac=False status='Discharging' capacidade=91% energia=64.18Wh potência=0.00W |
| `battery.estado_inicial` | PASS | BAT0 Discharging 91% energia=64.18/70.53Wh ciclos=None potência=0.00W |
| `boot.cardwired_ativo` | PASS | cardwired=active/running dropins=/etc/systemd/system/cardwired.service.d/10-asustuf-eco-boot.conf |
| `boot.ordem_cardwired_antes_do_display_manager` | PASS | cardwired ActiveEnter=6.459s < plasmalogin.service start=6.478s < KWin pid 2064 1ª linha=17.407s |
| `boot.cardwired_aplicou_integrated` | PASS | journal cardwired: Switched to Integrated=True; fallback/erro=False |
| `cardwire.modo_integrated` | PASS | modo='Integrated' (rc=0); esperado Integrated |
| `cardwire.config_segura` | PASS | experimental-nvidia-block='ExperimentalNvidiaBlock: true' battery-auto-switch='BatteryAutoSwitch: false' |
| `cardwire.dgpu_bloqueada` | PASS | dGPU id=1 pci=0000:01:00.0 blocked=True discrete=True card=2 render=129 |
| `cardwire.acesso_negado` | PASS | processo do usuário: nvidia_smi_rc=9 /dev/nvidiactl=err:2:No such file or directory /dev/nvidia0=err:2:No such file or directory /dev/dri/card2=err:2:No such file or directory /dev/dri/renderD129=err:2:No such file or directory abertos=[] |
| `cardwire.nvidia_powerd_parado` | PASS | nvidia-powerd estado='inactive' (Integrated deve manter parado) |
| `session.kwin_no_igpu` | PASS | KWin pid=2064 renderer='Intel / Mesa Intel(R) Graphics (RPL-P)' outputs=['eDP-1'] |
| `session.saida_habilitada` | PASS | painel=igpu edp={'card1-eDP-1': 'connected'} igpu_conectado=True kscreen_ativos=['eDP-1'] connected=[{'name': 'eDP-1', 'connected': True, 'enabled': True, 'currentModeId': '1'}] |
| `session.sem_erros_de_saida` | PASS | KWin pid=2064 linhas=6 erros=0; erros de saída no usuário=0 |
| `session.brilho_ok` | PASS | brilho=11.0% (11/100) |
| `kernel.sem_anomalias_criticas` | PASS | dmesg desde o boot: críticas=0 Xid=0 avisos=0 benignas=11 |
| `cardwire.d3cold_boot` | PASS | D3cold=True em 22.1s; estado_final=D3cold; amostras=[{'t': 0.0, 'power_state': 'D0', 'rc': 0, 'error': ''}, {'t': 22.1, 'power_state': 'D3cold', 'rc': 0, 'error': ''}]; lsof_seguradores=['cardwired'] |
| `cardwire.sem_seguradores_da_sessao` | PASS | processos da sessão com dGPU aberta: nenhum; todos os seguradores=['cardwired'] |
| `session.estavel_apos_testes` | PASS | kwin=2064 (inicial 2064) painel=igpu kscreen_ok=True erros_saida=0 |
| `battery.politica_plano` | PASS | policy='optimized-battery' ac_online=False ações=[('cardwire', 'integrated'), ('asus_profile', 'Quiet')] |
| `battery.politica_executada` | PASS | helper ok=True perfil_plataforma='quiet' cardwire='Integrated' dGPU_bloqueada=True |
| `battery.d3cold_pos_politica` | FAIL | D3cold estável=False em 40.2s; transição fora do D3cold=True; amostras=[{'t': 0.0, 'power_state': 'D3cold'}, {'t': 2.0, 'power_state': 'D0'}, {'t': 24.1, 'power_state': 'D3cold'}] |
| `battery.consumo_medido` | PASS | 13 amostras em 120.0s: potência média=12.44W (média só em D3cold=12.44W; min=10.2 max=20.6), energia Δ=0.0Wh, carga 90%->90%, autonomia estimada=5.1h (D3cold=5.1h), em_bateria_sempre=True, sem_carregar=True, D3cold_em_todas=True (fora=0), duração_ok=True |
| `battery.d3cold_apos_consumo` | PASS | D3cold=True em 0.0s final=D3cold |
| `suspend.wake_rtc` | PASS | rc=0 decorrido=32.9s (alarme 30s) rtc_acordou=True kwin_preservado=True painel=igpu->igpu brilho=11.0% wake_irq='9' |
| `suspend.sessao_preservada` | PASS | KWin pid=2064 renderer='Intel / Mesa Intel(R) Graphics (RPL-P)' outputs=['eDP-1'] erros_saida_pós_wake=0 avisos_no_entry=11 |
| `suspend.cardwire_e_d3cold` | PASS | modo='Integrated' bloqueada=True D3cold=True em 18.1s final=D3cold |
| `suspend.sem_anomalias_criticas` | PASS | dmesg pós-wake: críticas=0 avisos=0 |
| `suspend.bateria_e_perfil_quiet` | PASS | pós-wake: on_ac=False status='Discharging' capacidade=89% perfil='quiet' |
| `battery.estado_final` | PASS | on_ac=False bateria=89% status='Discharging' perfil='quiet' cardwire='Integrated' bloqueada=True D3cold=True painel=igpu kwin=2064 renderer='Intel / Mesa Intel(R) Graphics (RPL-P)' erros_saida=0 dmesg_crit=0 |
| `cleanup.arquivos_cardwire` | PASS | /etc/cardwire e /var/lib/cardwire restaurados=True |
| `cleanup.dropins` | PASS | drop-ins temporários removidos/restaurados=True |
| `cleanup.cardwired_servico` | PASS | cardwired enabled/active restaurados=True (enabled_ok=True active_ok=True) |
| `cleanup.nvidia_powerd` | PASS | nvidia-powerd restaurado=True |
| `cleanup.brilho` | PASS | brilho restaurado=True |
| `cleanup.perfil_plataforma` | PASS | perfil de plataforma restaurado=True (atual='balanced') |
| `cleanup.sessao_intacta` | PASS | após restaurar: kwin=2064 painel=igpu brilho=11.0% |

## Snapshot / estado original

- `/etc/cardwire` existia: True; `/var/lib/cardwire` existia: True
- cardwired: enabled='disabled' active='inactive'
- nvidia-powerd active='active'; painel=igpu; brilho basal=11.0%
- perfil de plataforma basal='balanced'; fonte no setup=AC

## Consumo medido

- Amostras: 13 em 120.0s; potência média=12.44W (média só em D3cold=12.44W; min=10.2W, max=20.6W); Δenergia=0.0Wh; carga 90%→90%; autonomia estimada=5.1h (D3cold=5.1h); D3cold em todas as amostras=True (fora=0)

| t (s) | fonte | status | carga | energia (Wh) | potência (W) | dGPU |
|---|---|---|---|---|---|---|
| 0.0 | bateria | Discharging | 90% | 63.477 | 10.911 | D3cold |
| 10.0 | bateria | Discharging | 90% | 63.477 | 11.736 | D3cold |
| 20.0 | bateria | Discharging | 90% | 63.477 | 11.054 | D3cold |
| 30.0 | bateria | Discharging | 90% | 63.477 | 10.927 | D3cold |
| 40.0 | bateria | Discharging | 90% | 63.477 | 10.99 | D3cold |
| 50.0 | bateria | Discharging | 90% | 63.477 | 10.895 | D3cold |
| 60.0 | bateria | Discharging | 90% | 63.477 | 10.832 | D3cold |
| 70.0 | bateria | Discharging | 90% | 63.477 | 10.911 | D3cold |
| 80.0 | bateria | Discharging | 90% | 63.477 | 10.864 | D3cold |
| 90.0 | bateria | Discharging | 90% | 63.477 | 10.197 | D3cold |
| 100.0 | bateria | Discharging | 90% | 63.477 | 12.259 | D3cold |
| 110.0 | bateria | Discharging | 90% | 63.477 | 19.555 | D3cold |
| 120.0 | bateria | Discharging | 90% | 63.477 | 20.602 | D3cold |

## Arquivos

- Log: `/var/log/asustuf-lab/battery-test-20261228-185735/eco.log`
- Relatório: `/var/log/asustuf-lab/battery-test-20261228-185735/report.md` e `/var/log/asustuf-lab/battery-test-20261228-185735/report.json`
- Artefatos: `/var/log/asustuf-lab/battery-test-20261228-185735/artifacts/`
- Snapshot: `/var/log/asustuf-lab/battery-test-20261228-185735/snapshot/` (root-only)

## Observações

- O teste restaura ao final o estado anterior (cardwire, drop-ins, serviço, nvidia-powerd, brilho e perfil de plataforma). A sessão atual permanece no iGPU até logout/reboot.
- A transição física AC↔bateria é feita por você (desconectar o carregador). Este teste cobre a ida para a bateria, a política Optimized real, o consumo e (por padrão) uma suspensão RTC; a volta para AC não é testada aqui.

