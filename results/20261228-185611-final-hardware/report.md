# Teste final de hardware — ASUS TUF FX507VV

- **Status:** `completed_with_failures`
- **Criado:** 2026-12-28T18:56:11-03:00  **Atualizado:** 2026-12-28T19:03:59-03:00
- **Finalizado:** 2026-12-28T19:03:59-03:00
- **Boot armado:** `6190c6f2-d0f4-442a-bca7-9cc68b0ed884`  **Boot atual:** `c9f98268-79bc-447b-af38-737237901657`
- **Modelo / BIOS / kernel:** ASUS TUF Gaming F15 FX507VV_FX507VV / FX507VV.332 / 7.4.0-3-cachyos
- **Driver NVIDIA / ABI esperada:** NVRM version: NVIDIA UNIX Open Kernel Module for x86_64  620.85.02  Release Build  (notroot@)  Thu Dec 24 12:42:33 UTC 2026 / 620.85.02
- **Log dir:** `/var/log/asustuf-lab/final-hardware-20261228-185611`
- **Resultados totais:** PASS=130  FAIL=1  SKIP=4
- **Por etapa:** A: PASS=5 FAIL=0 SKIP=0  B: PASS=67 FAIL=0 SKIP=2  C: PASS=58 FAIL=1 SKIP=2
- **Limpeza/restauração:** OK

## Resumo

Foram registradas **1 falha(s)** e 0 SKIP(s) não opcional(is).

- `C.battery.d3cold_pos_politica` — D3cold estável=False em 40.2s; transição fora do D3cold=True; amostras=[{'t': 0.0, 'power_state': 'D3cold'}, {'t': 2.0, 'power_state': 'D0'}, {'t': 24.1, 'power_state': 'D3cold'}]

## Visão por etapa

- **Etapa A — estática (sem root/hardware):** PASS=5 FAIL=0 SKIP=0
- **Etapa B — na tomada (AC):** PASS=67 FAIL=0 SKIP=2
- **Etapa C — pós-reboot, na bateria:** PASS=58 FAIL=1 SKIP=2

## Etapa C — integração com asustuf-battery-test

- Relatório battery-test: `/var/log/asustuf-lab/battery-test-20261228-185735/report.json` / `/var/log/asustuf-lab/battery-test-20261228-185735/report.md` (log dir `/var/log/asustuf-lab/battery-test-20261228-185735`)
- Status battery-test: `completed_with_failures` counts={'PASS': 42, 'FAIL': 1, 'SKIP': 0} cleanup_ok=True
- Consumo: 13 amostras em 120.0s; média=12.44W (só D3cold=12.44W); Δenergia=0.0Wh; autonomia=5.1h (D3cold=5.1h); D3cold em todas=True

## Etapa A — verificações estáticas

| Teste | Status | Opcional | Resumo |
|---|---|---|---|
| `final_test_static` | PASS | não | rc=0 counts={'PASS': 21, 'FAIL': 0, 'SKIP': 0} FAIL=nenhum |
| `final_test_self_test` | PASS | não | rc=0; SELF-TEST: 22 PASS, 0 FAIL |
| `self_test_final_hardware` | PASS | não | rc=0; SELF-TEST: 30 PASS, 0 FAIL |
| `driver_presente` | PASS | não | driver=/home/turie/Documentos/asus-tuf-armoury/driver; presentes=5/5; faltando=nenhum |
| `scripts_presentes` | PASS | não | scripts=5/5 presentes e executáveis; problemas=nenhum |

## Etapa B — na tomada (AC)

| Teste | Status | Opcional | Resumo |
|---|---|---|---|
| `pre.fonte_ac` | PASS | não | on_ac=True mains=[{'name': 'ADP0', 'online': True}] bateria=BAT0 status='Not charging' capacidade=91% potência=0.00W |
| `pre.modelo` | PASS | não | modelo='ASUS TUF Gaming F15 FX507VV_FX507VV' (esperado FX507VV) |
| `pre.kwin` | PASS | não | KWin pids=[2070] usuário=turie uid=1000 |
| `pre.painel_igpu` | PASS | não | painel=igpu edp={'card0-eDP-2': 'disconnected', 'card1-eDP-1': 'connected'}; pré-condição: painel no iGPU |
| `pre.modulo_descarregado` | PASS | não | asustufmux carregado=False |
| `pre.boot_sem_mux_ou_xid_previo` | PASS | não | boot atual sem troca de MUX ao vivo/Xid 31/154/154 no dmesg |
| `setup.snapshot` | PASS | não | snapshot salvo em /var/log/asustuf-lab/final-hardware-20261228-185611/snapshot: painel=igpu brilho=11.0% perfil='balanced' cardwired_active='inactive' brightness.json_existed=False |
| `policy.servico_automatico` | PASS | não | unit=asustuf-policy.service: antes active='inactive' enabled='not-found'; depois active='inactive' enabled='not-found'; ações=nenhuma |
| `driver.arquivos` | PASS | não | driver=/home/turie/Documentos/asus-tuf-armoury/driver; faltando=nenhum |
| `driver.abi` | PASS | não | esperada=620.85.02; fonte='620.85.02'; driver em execução='620.85.02' (NVRM version: NVIDIA UNIX Open Kernel Module for x86_64 620.85.02 Release Build (notroot@…) |
| `driver.modulo` | PASS | não | ko local presente (420808 bytes): /home/turie/Documentos/asus-tuf-armoury/driver/kernel/asustufmux.ko |
| `driver.status_sysfs` | PASS | não | rc=0; ABI_casa=True; [NOTA] pulado por --sysfs-only |
| `driver.preflight` | PASS | não | via=helper rc=0; PASS: pré-requisitos verificados. Isto não comprova que a troca ao vivo funcionará nesta máquina. |
| `driver.modulo_descarregado` | PASS | não | asustufmux carregado=False (após preflight/status read-only) |
| `suspend.wake_rtc` | PASS | não | método=logind rc=0 decorrido=28.0s (alarme 25s) tempo_ok=True early=False fonte=rtc_contagem (ok=True, RTC) wake_irq='9' rtc_irq='' irq='9: 26 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 IR-IO-APIC 9-fasteoi acpi' wakealarm_após='' rtc_irq_delta=1 kwin_preservado=True painel=igpu->igpu brilho=11.0% |
| `suspend.sessao_kwin` | PASS | não | kwin=2070 renderer='Intel / Mesa Intel(R) Graphics (RPL-P)' outputs=['eDP-1'] kscreen_ativos=['eDP-1'] erros_pós_wake=0 avisos_no_entry=11 |
| `suspend.eaccess_entry_conhecido` | SKIP | sim | known-issue: 11 avisos de entrada (EACCESS/There are no outputs = perda de DRM master em troca de VT, não cardwire); o critério é o pós-wake (validado) |
| `suspend.sem_anomalias_criticas` | PASS | não | dmesg pós-wake: críticas_fatais=0 Xid13_known_issue=0 avisos=0 |
| `gamevisual.igpu.racing` | PASS | não | modo=racing tradeoff=preferEfficiency efetivo=kms_offload fonte=gamma_lut blob=711 identidade=False entradas=1024 |
| `gamevisual.igpu.scenery` | PASS | não | modo=scenery tradeoff=preferEfficiency efetivo=kms_offload fonte=gamma_lut blob=715 identidade=False entradas=1024 |
| `gamevisual.igpu.rtsrpg` | PASS | não | modo=rtsrpg tradeoff=preferEfficiency efetivo=kms_offload fonte=gamma_lut blob=677 identidade=False entradas=1024 |
| `gamevisual.igpu.fps` | PASS | não | modo=fps tradeoff=preferEfficiency efetivo=kms_offload fonte=gamma_lut blob=709 identidade=False entradas=1024 |
| `gamevisual.igpu.cinema` | PASS | não | modo=cinema tradeoff=preferEfficiency efetivo=kms_offload fonte=gamma_lut blob=677 identidade=False entradas=1024 |
| `gamevisual.igpu.vivid` | PASS | não | modo=vivid tradeoff=preferEfficiency efetivo=kms_offload fonte=gamma_lut blob=709 identidade=False entradas=1024 |
| `gamevisual.igpu.eyecare-l1` | PASS | não | modo=eyecare-l1 tradeoff=preferEfficiency efetivo=kms_offload fonte=gamma_lut blob=677 identidade=False entradas=1024 |
| `gamevisual.igpu.eyecare-l2` | PASS | não | modo=eyecare-l2 tradeoff=preferEfficiency efetivo=kms_offload fonte=gamma_lut blob=709 identidade=False entradas=1024 |
| `gamevisual.igpu.eyecare-l4` | PASS | não | modo=eyecare-l4 tradeoff=preferEfficiency efetivo=kms_offload fonte=gamma_lut blob=677 identidade=False entradas=1024 |
| `gamevisual.igpu.restore_edid` | PASS | não | revert=True origem=EDID icc='' KMS_fonte=legacy blob=0 identidade=True |
| `mux1.brilho_preparado` | PASS | não | definidos igpu=50% (aplicado) e dgpu=80% via asustuf-brightness; estado={'igpu': 50, 'dgpu': 80} atual=50% |
| `mux1.go_dgpu` | PASS | não | iGPU->dGPU helper_ok=True painel=dgpu janela_escura=1.34s log=/var/log/asus-tuf-mux/helper-switch-1798495019-dgpu.log |
| `mux1.sessao_kwin_preservada` | PASS | não | kwin 2070->2070; SESSÃO PRESERVADA no log=True |
| `mux1.saida_kwin_nvidia` | PASS | não | painel=dgpu KWin outputs=['eDP-2'] NVIDIA display_active='Enabled' |
| `mux1.log_brilho_dgpu` | PASS | não | modo=dgpu: 'brightness: por modo'=True 'bruto do EC após a troca'=True; brightness: por modo -> igpu=50% guardado; dgpu=80% (saved) |
| `mux1.brilho_dgpu` | PASS | não | modo destino=dgpu; persistidos={'igpu': 50, 'dgpu': 80}; esperado igpu=50% dgpu=80%; atual=80.0% (alvo 80%) |
| `gamevisual.dgpu.c1.cinema` | PASS | não | modo=cinema tradeoff=preferEfficiency efetivo=kms_offload fonte=gamma_lut blob=793 identidade=False entradas=1024 |
| `gamevisual.dgpu.c1.fps` | PASS | não | modo=fps tradeoff=preferEfficiency efetivo=kms_offload fonte=gamma_lut blob=787 identidade=False entradas=1024 |
| `gamevisual.dgpu.c1.eyecare-l4` | PASS | não | modo=eyecare-l4 tradeoff=preferEfficiency efetivo=kms_offload fonte=gamma_lut blob=791 identidade=False entradas=1024 |
| `gamevisual.dgpu.c1.restore_edid` | PASS | não | revert=True origem=EDID icc='' KMS_fonte=legacy blob=0 identidade=False |
| `mux1.saida_pos_gamevisual` | PASS | não | após GameVisual dGPU: painel=dgpu KWin=['eDP-2'] display_active='Enabled' |
| `mux1.return_igpu` | PASS | não | dGPU->iGPU helper_ok=True painel=igpu janela_escura=1.62s log=/var/log/asus-tuf-mux/helper-switch-1798495031-igpu.log |
| `mux1.log_brilho_igpu` | PASS | não | modo=igpu: 'brightness: por modo'=True 'bruto do EC após a troca'=True; brightness: por modo -> dgpu=80% guardado; igpu=50% (saved) |
| `mux1.brilho_igpu` | PASS | não | modo destino=igpu; persistidos={'igpu': 50, 'dgpu': 80}; esperado igpu=50% dgpu=80%; atual=50.0% (alvo 50%) |
| `mux1.retorno_sessao` | PASS | não | kwin 2070->2070; KWin outputs=['eDP-1'] renderer='Intel / Mesa Intel(R) Graphics (RPL-P)' outputs_info=['eDP-1'] |
| `gamevisual.mux1_retorno.restore_edid` | PASS | não | revert=True origem=EDID icc='' KMS_fonte=legacy blob=0 identidade=True |
| `cardwire.start` | PASS | não | serviço=active erro=None |
| `cardwire.config` | PASS | não | experimental-nvidia-block='ExperimentalNvidiaBlock set to true' battery-auto-switch='BatteryAutoSwitch set to false' |
| `cardwire.bloqueio` | PASS | não | modo='Integrated' dGPU id=1 bloqueada=True painel=igpu |
| `cardwire.acesso_negado` | PASS | não | nvidia_smi_rc=9 abertos=[] paths={'/dev/nvidiactl': 'err:2:No such file or directory', '/dev/nvidia0': 'err:2:No such file or directory', '/dev/dri/card0': 'err:2:No such file or directory', '/dev/dri/renderD129': 'err:2:No such file or directory'} |
| `cardwire.d3cold_a_quente` | SKIP | sim | SKIP opcional/limitação conhecida: D3cold a quente não ocorre com fds abertos de KWin/Xwayland/RDD/systemd/logind (medido=D0); o eBPF só nega novas aberturas. D3cold real só é exigido no boot Eco da Etapa C |
| `cardwire.desbloqueio` | PASS | não | modo='Hybrid' bloqueada=False nvidia_smi_rc=0 acesso_permitido=True painel=igpu |
| `cardwire.servico_parado` | PASS | não | cardwired='inactive' |
| `helper.status` | PASS | não | ok=True abi_ok=True driver=620.85.02 abi=620.85.02 painel=igpu |
| `daemon.status` | PASS | não | asustufd ativo (iniciado pelo teste); ping={'ok': True, 'value': 'pong'} GetStatus.ok=True |
| `policy.simulada_ac` | PASS | não | AC: policy=optimized-ac ac_online=True ações=[('cardwire', 'hybrid'), ('asus_profile', 'Performance')] |
| `policy.simulada_bateria` | PASS | não | bateria: policy=optimized-battery ac_online=False ações=[('cardwire', 'integrated'), ('asus_profile', 'Quiet')] |
| `kernel.sem_anomalias_criticas` | PASS | não | dmesg desde o início da Etapa B: críticas_fatais=0 Xid13_known_issue=0 Xid_total=0 avisos=0 benignas=19 |
| `cleanup.mux_igpu` | PASS | não | painel iGPU=True/True painel=igpu |
| `cleanup.gamevisual` | PASS | não | GameVisual original/EDID restaurado=True |
| `cleanup.arquivos_cardwire` | PASS | não | /etc/cardwire e /var/lib/cardwire restaurados=True |
| `cleanup.dropins` | PASS | não | drop-ins temporários removidos/restaurados=True |
| `cleanup.cardwired_servico` | PASS | não | cardwired enabled/active restaurados=True (enabled_ok=True active_ok=True) |
| `cleanup.nvidia_powerd` | PASS | não | nvidia-powerd restaurado=True |
| `cleanup.brilho` | PASS | não | brilho basal restaurado=True (atual=11.0%) |
| `cleanup.brilho_estado` | PASS | não | brightness.json restaurado=True |
| `cleanup.perfil_plataforma` | PASS | não | platform_profile basal restaurado=True (atual='balanced') |
| `cleanup.modulo_descarregado` | PASS | não | asustufmux descarregado=True |
| `cleanup.sessao_kwin` | PASS | não | sessão KWin/kscreen OK=True (kwin=[2070]) |
| `cleanup.sessao_intacta` | PASS | não | após restaurar: kwin=2070 painel=igpu brilho=11.0% |
| `arm.battery_test` | PASS | não | rc=0 timeout=False battery_test.status='armed' log_dir=/var/log/asustuf-lab/battery-test-20261228-185735 armed_boot=6190c6f2… report=True |

## Etapa C — pós-reboot na bateria

| Teste | Status | Opcional | Resumo |
|---|---|---|---|
| `reboot_confirmado` | PASS | não | boot armado=6190c6f2… -> boot atual=c9f98268…; KWin pid=2064 |
| `policy.servico_automatico` | PASS | não | unit=asustuf-policy.service: antes active='inactive' enabled='not-found'; depois active='inactive' enabled='not-found'; ações=nenhuma |
| `fonte_bateria` | PASS | não | on_ac=False status='Discharging' capacidade=91% energia=64.18Wh potência=0.00W |
| `battery_test.estado` | PASS | não | battery-test armado em 6190c6f2… log_dir=/var/log/asustuf-lab/battery-test-20261228-185735; executando verificação completa na bateria... |
| `battery_test.execucao` | PASS | não | rc=1 timeout=False status='completed_with_failures' counts={'PASS': 42, 'FAIL': 1, 'SKIP': 0} fatal=None log_dir=/var/log/asustuf-lab/battery-test-20261228-185735 |
| `setup.snapshot` | PASS | não | snapshot salvo em /var/log/asustuf-lab/battery-test-20261228-185735/snapshot: /etc/cardwire=sim /var/lib/cardwire=sim; cardwired enabled='disabled' active='inactive'; nvidia-powerd active='active'; painel=igpu; brilho=11.0% |
| `setup.cardwire_configurado` | PASS | não | cardwire set integrated rc=0 out='Mode has been set to Integrated'; configs={'experimental-nvidia-block': {'rc': 0, 'out': 'ExperimentalNvidiaBlock set to true', 'err': ''}, 'battery-auto-switch': {'rc': 0, 'out': 'BatteryAutoSwitch set to false', 'err': ''}} |
| `setup.mode_integrated_persistido` | PASS | não | cardwire get mode='Integrated'; mode.json='{\n "mode": "integrated"\n}' |
| `setup.cardwired_parado_antes_do_reboot` | PASS | não | cardwired active='inactive' (aplica no próximo boot) |
| `setup.dropins_e_habilitacao` | PASS | não | daemon-reload rc=0; enable rc=0; cardwired enabled='enabled'; dropins carregados=True (cardwired=/etc/systemd/system/cardwired.service.d/10-asustuf-eco-boot.conf; plasmalogin.service=/etc/systemd/system/plasmalogin.service.d/10-asustuf-eco-boot.conf) |
| `setup.armado` | PASS | não | teste armado para o próximo boot (boot atual 6190c6f2…): cardwired iniciará antes de plasmalogin.service com modo Integrated persistido |
| `boot.reboot_confirmado` | PASS | não | boot armado=6190c6f2… → boot atual=c9f98268… |
| `battery.fonte_bateria` | PASS | não | on_ac=False status='Discharging' capacidade=91% energia=64.18Wh potência=0.00W |
| `battery.estado_inicial` | PASS | não | BAT0 Discharging 91% energia=64.18/70.53Wh ciclos=None potência=0.00W |
| `boot.cardwired_ativo` | PASS | não | cardwired=active/running dropins=/etc/systemd/system/cardwired.service.d/10-asustuf-eco-boot.conf |
| `boot.ordem_cardwired_antes_do_display_manager` | PASS | não | cardwired ActiveEnter=6.459s < plasmalogin.service start=6.478s < KWin pid 2064 1ª linha=17.407s |
| `boot.cardwired_aplicou_integrated` | PASS | não | journal cardwired: Switched to Integrated=True; fallback/erro=False |
| `cardwire.modo_integrated` | PASS | não | modo='Integrated' (rc=0); esperado Integrated |
| `cardwire.config_segura` | PASS | não | experimental-nvidia-block='ExperimentalNvidiaBlock: true' battery-auto-switch='BatteryAutoSwitch: false' |
| `cardwire.dgpu_bloqueada` | PASS | não | dGPU id=1 pci=0000:01:00.0 blocked=True discrete=True card=2 render=129 |
| `cardwire.acesso_negado` | PASS | não | processo do usuário: nvidia_smi_rc=9 /dev/nvidiactl=err:2:No such file or directory /dev/nvidia0=err:2:No such file or directory /dev/dri/card2=err:2:No such file or directory /dev/dri/renderD129=err:2:No such file or directory abertos=[] |
| `cardwire.nvidia_powerd_parado` | PASS | não | nvidia-powerd estado='inactive' (Integrated deve manter parado) |
| `session.kwin_no_igpu` | PASS | não | KWin pid=2064 renderer='Intel / Mesa Intel(R) Graphics (RPL-P)' outputs=['eDP-1'] |
| `session.saida_habilitada` | PASS | não | painel=igpu edp={'card1-eDP-1': 'connected'} igpu_conectado=True kscreen_ativos=['eDP-1'] connected=[{'name': 'eDP-1', 'connected': True, 'enabled': True, 'currentModeId': '1'}] |
| `session.sem_erros_de_saida` | PASS | não | KWin pid=2064 linhas=6 erros=0; erros de saída no usuário=0 |
| `session.brilho_ok` | PASS | não | brilho=11.0% (11/100) |
| `kernel.sem_anomalias_criticas` | PASS | não | dmesg desde o boot: críticas=0 Xid=0 avisos=0 benignas=11 |
| `cardwire.d3cold_boot` | PASS | não | D3cold=True em 22.1s; estado_final=D3cold; amostras=[{'t': 0.0, 'power_state': 'D0', 'rc': 0, 'error': ''}, {'t': 22.1, 'power_state': 'D3cold', 'rc': 0, 'error': ''}]; lsof_seguradores=['cardwired'] |
| `cardwire.sem_seguradores_da_sessao` | PASS | não | processos da sessão com dGPU aberta: nenhum; todos os seguradores=['cardwired'] |
| `session.estavel_apos_testes` | PASS | não | kwin=2064 (inicial 2064) painel=igpu kscreen_ok=True erros_saida=0 |
| `battery.politica_plano` | PASS | não | policy='optimized-battery' ac_online=False ações=[('cardwire', 'integrated'), ('asus_profile', 'Quiet')] |
| `battery.politica_executada` | PASS | não | helper ok=True perfil_plataforma='quiet' cardwire='Integrated' dGPU_bloqueada=True |
| `battery.d3cold_pos_politica` | FAIL | não | D3cold estável=False em 40.2s; transição fora do D3cold=True; amostras=[{'t': 0.0, 'power_state': 'D3cold'}, {'t': 2.0, 'power_state': 'D0'}, {'t': 24.1, 'power_state': 'D3cold'}] |
| `battery.consumo_medido` | PASS | não | 13 amostras em 120.0s: potência média=12.44W (média só em D3cold=12.44W; min=10.2 max=20.6), energia Δ=0.0Wh, carga 90%->90%, autonomia estimada=5.1h (D3cold=5.1h), em_bateria_sempre=True, sem_carregar=True, D3cold_em_todas=True (fora=0), duração_ok=True |
| `battery.d3cold_apos_consumo` | PASS | não | D3cold=True em 0.0s final=D3cold |
| `suspend.wake_rtc` | PASS | não | rc=0 decorrido=32.9s (alarme 30s) rtc_acordou=True kwin_preservado=True painel=igpu->igpu brilho=11.0% wake_irq='9' |
| `suspend.sessao_preservada` | PASS | não | KWin pid=2064 renderer='Intel / Mesa Intel(R) Graphics (RPL-P)' outputs=['eDP-1'] erros_saida_pós_wake=0 avisos_no_entry=11 |
| `suspend.cardwire_e_d3cold` | PASS | não | modo='Integrated' bloqueada=True D3cold=True em 18.1s final=D3cold |
| `suspend.sem_anomalias_criticas` | PASS | não | dmesg pós-wake: críticas=0 avisos=0 |
| `suspend.bateria_e_perfil_quiet` | PASS | não | pós-wake: on_ac=False status='Discharging' capacidade=89% perfil='quiet' |
| `battery.estado_final` | PASS | não | on_ac=False bateria=89% status='Discharging' perfil='quiet' cardwire='Integrated' bloqueada=True D3cold=True painel=igpu kwin=2064 renderer='Intel / Mesa Intel(R) Graphics (RPL-P)' erros_saida=0 dmesg_crit=0 |
| `cleanup.arquivos_cardwire` | PASS | não | /etc/cardwire e /var/lib/cardwire restaurados=True |
| `cleanup.dropins` | PASS | não | drop-ins temporários removidos/restaurados=True |
| `cleanup.cardwired_servico` | PASS | não | cardwired enabled/active restaurados=True (enabled_ok=True active_ok=True) |
| `cleanup.nvidia_powerd` | PASS | não | nvidia-powerd restaurado=True |
| `cleanup.brilho` | PASS | não | brilho restaurado=True |
| `cleanup.perfil_plataforma` | PASS | não | perfil de plataforma restaurado=True (atual='balanced') |
| `cleanup.sessao_intacta` | PASS | não | após restaurar: kwin=2064 painel=igpu brilho=11.0% |
| `battery_test.wake_rtc_revalidado` | PASS | não | revalidação RTC do battery-test: ok=True tempo_ok=True early=False elapsed=32.9s alarme=30.0s wake_irq='9' rtc_irq='' fonte=rtc_contagem source_ok=True; status battery-test PASS->PASS |
| `known_issue.politica_quiet_wake` | SKIP | sim | known-issue: wake transitório da dGPU pela política Quiet (estabilizou em 40.2s; transições=[{'t': 0.0, 'power_state': 'D3cold'}, {'t': 2.0, 'power_state': 'D0'}, {'t': 24.1, 'power_state': 'D3cold'}]); D3cold estável =FAIL; consumo medido depois |
| `known_issue.eaccess_entry_bateria` | SKIP | sim | known-issue: 11 avisos de entrada na suspensão da bateria (DRM master/VT, não cardwire); pós-wake validado |
| `battery_test.limpeza` | PASS | não | battery-test cleanup_ok=True cleanup={'dropins_ok': True, 'files_ok': True, 'cardwired_active_ok': True, 'cardwired_enabled_ok': True, 'cardwired_state_ok': True, 'nvidia_powerd_ok': True, 'bright… |
| `battery_test.cobertura` | PASS | não | checks obrigatórios do battery-test presentes: faltando=nenhum (total=43) |
| `cleanup.sessao_kwin` | PASS | não | kwin=2064 painel=igpu kscreen_ativos=['eDP-1'] renderer='Intel / Mesa Intel(R) Graphics (RPL-P)' outputs=['eDP-1'] |
| `cleanup.brilho_basal` | PASS | não | brilho=11.0% (basal=11.0%) brightness.json_restaurado=True |
| `cleanup.perfil_plataforma` | PASS | não | platform_profile='balanced' (basal='balanced') |
| `cleanup.modulo_descarregado` | PASS | não | asustufmux carregado=False |
| `cleanup.cardwire_restaurado` | PASS | não | cardwired active='inactive' (basal='inactive') enabled='disabled' (basal='disabled') dropins_ok=True arquivos_existem_ok=True mode_seguro=True painel=igpu |
| `kernel.dmesg_boot_sem_criticos` | PASS | não | dmesg do boot da Etapa C: críticas_fatais=0 Xid13_known_issue=0 Xid_total=0 avisos=0 benignas=20 |
| `estado_final` | PASS | não | checks={'sessao_kwin': True, 'brilho_basal': True, 'perfil_plataforma': True, 'modulo_descarregado': True, 'cardwire_restaurado': True, 'dmesg_sem_criticos': True, 'estado_final': True} |
| `cleanup.servico_politica_auto` | PASS | não | asustuf-policy.service restaurado ao basal: antes active='inactive' enabled='not-found'; agora active='inactive' enabled='not-found'; ações=nenhuma |

## Snapshot / estado basal

- Painel=igpu; brilho basal=11.0% (11/100); platform_profile basal='balanced'
- cardwired basal: active='inactive' enabled='disabled'; nvidia-powerd active='active'
- brightness.json basal existia=False

## Arquivos

- Log: `/var/log/asustuf-lab/final-hardware-20261228-185611/final-hardware.log`
- Relatório: `/var/log/asustuf-lab/final-hardware-20261228-185611/report.md` e `/var/log/asustuf-lab/final-hardware-20261228-185611/report.json`
- Artefatos: `/var/log/asustuf-lab/final-hardware-20261228-185611/artifacts/`
- Snapshot Etapa B: `/var/log/asustuf-lab/final-hardware-20261228-185611/snapshot` (root-only)
- Estado: `/var/lib/asustuf-final-hardware-test/state.json`

## Known issues / avisos registrados

- **`eaccess_suspend_entry`** (B, 2026-12-28T18:56:47-03:00): 11 aviso(s) de KWin/apps no instante da entrada da suspensão (Atomic commit failed: EACCESS / There are no outputs): perda de DRM master em troca de VT/console, não bloqueio do eBPF do cardwire; pós-wake recuperou (mesmo PID/eDP-1/Intel).
- **`politica_quiet_wake`** (C, 2026-12-28T19:03:59-03:00): Política Quiet/Optimized acordou a dGPU transitoriamente (provável escrita do asusd em atributos asus-armoury: nv_temp_target/PPT/panel_overdrive); o D3cold estabilizou em 40.2s e o consumo foi medido só depois. Known-issue: não falha se estabilizar em D3cold.
- **`eaccess_suspend_entry`** (C, 2026-12-28T19:03:59-03:00): 11 aviso(s) de KWin/apps no instante da entrada da suspensão na bateria (EACCESS/There are no outputs = perda de DRM master em troca de VT/console, não eBPF do cardwire); pós-wake recuperou (mesmo PID/eDP-1/Intel).

## Observações e riscos conhecidos

- **Xid 13** no hotplug do MUX (~0,45–0,58 s após pós-RM, KWin re-prova eDP-2) é known-issue: o KWin recria o contexto GL e saída/GameVisual continuam. Máximo 1 ida/volta de MUX por boot; se aparecer, registrado como aviso/known-issue e não repetir MUX (recomendar reboot antes de suspender).
- **Xid 31/154** (MMU fault CE2/recovery=OS Reboot) ocorre na suspensão após MUX ao vivo: a suspensão Hybrid é feita ANTES de qualquer MUX no mesmo boot; NUNCA suspender no MUX dGPU nem depois de MUX ao vivo. Após Xid 154/UVM fatal o teste aborta e exige reboot imediato (REBOOT_REQUIRED).
- **EACCESS / There are no outputs** na entrada da suspensão é perda de DRM master do KWin em troca de VT/console (confirmado; não é eBPF do cardwire). Avisos de entrada ficam separados (known-issue); o critério é o pós-wake sem erros (mesmo PID, eDP-1, renderer Intel, kscreen).
- **RTC/wake**: `suspend.wake_rtc` exige tempo compatível com o alarme (>= alarme-5 s) E fonte RTC/rtc0/IRQ 8 (wake_irq/rtc_irq em /sys/power/pm_wakeup_irq, /sys/class/rtc/rtc0/device/irq e /proc/interrupts); wake precoce/GPIO/outro IRQ reprova (inclusive na revalidação do battery-test na Etapa C).
- **Política Quiet** pode acordar a dGPU ~22,5 s (provável escrita do asusd em atributos asus-armoury: nv_temp_target/PPT/panel_overdrive); o battery-test estabiliza o D3cold antes de medir o consumo e o wake transitório fica como known-issue/achado. `asustuf-policy.service` (política automática opt-in) é mantido inativo/desabilitado durante o teste e restaurado ao final.
- **D3cold a quente** com cardwire Integrated não ocorre (KWin/Xwayland/RDD/systemd/logind mantêm fds; o eBPF não fecha fds existentes): não é exigido na Etapa B; só o boot Eco com cardwired antes do display manager na Etapa C.
- SKIPs só são aceitos quando marcados como opcionais (ex.: `--no-suspend`, D3cold a quente opcional, GameVisual dGPU sem ciclo MUX, gamevisual/known-issue).
- Análise de evidências e causas: `docs/pendencias-tecnicas.md`.

