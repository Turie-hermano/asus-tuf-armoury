# Teste direcionado do wake da dGPU no perfil Quiet — ASUS TUF FX507VV

- **Status:** `completed_with_failures`
- **Criado:** 2026-12-28T19:27:02-03:00  **Atualizado:** 2026-12-28T19:37:29-03:00
- **Boot armado:** `24254f68-de4b-453a-a6de-177b426880f4`  **Boot atual:** `99d1c5cc-4871-499a-a42d-914642c3a4e1`
- **Modelo / BIOS / kernel:** ASUS TUF Gaming F15 FX507VV_FX507VV / FX507VV.332 / 7.4.0-3-cachyos
- **Driver NVIDIA / cardwire:** NVRM version: NVIDIA UNIX Open Kernel Module for x86_64  620.85.02  Release Build  (notroot@)  Thu Dec 24 12:42:33 UTC 2026 / cardwire-cli 0.12.5
- **Log dir:** `/var/log/asustuf-lab/quiet-wake-20261228-192702`
- **Resultados:** PASS=57  FAIL=3  SKIP=0
- **Limpeza/restauração:** OK

## Conclusão

- **Isolamento:** perfil Quiet original acordou=True; atributos que acordam=['nv_temp_target']; platform_profile direto (asusd ativo) acordou=True; platform_profile direto (asusd parado) acordou=True
- **Mitigação:** mitigação eficaz=None; atributos que acordam=['nv_temp_target']; perfil original acordou=True

## Sondas D3cold↔D0

| Sonda | Acordou | 1º fora D3cold | Retorno D3cold estável | Fora D3cold total | NVRM asserts | Ação |
|---|---:|---:|---:|---:|---:|---|
| `baseline_sem_acao` | não | Nones | não (Nones) | 0s | 0 | noop |
| `cardwire_helper_integrated` | não | Nones | não (Nones) | 0s | 0 | /home/turie/Documentos/asus-tuf-armoury/daemon/target/release/asustuf-helper --root /home/turie/Documentos/asus-tuf-armoury cardwire set integrated rc=0 |
| `cardwire_set_integrated_direto` | não | Nones | não (Nones) | 0s | 0 | cardwire set integrated rc=0 |
| `perfil_quiet_original` | sim | 1.14s | sim (23.07s) | 21.93s | 2 | asusctl profile set Quiet rc=0 |
| `platform_profile_direto_asusd_ativo` | sim | 1.04s | sim (22.74s) | 21.71s | 4 | write=6 ok=True |
| `platform_profile_direto_asusd_parado` | sim | 2.07s | sim (24.05s) | 21.99s | 2 | write=6 ok=True |
| `atributo_nv_temp_target` | sim | 1.03s | sim (22.74s) | 21.71s | 2 | write=87 ok=True |
| `atributo_nv_dynamic_boost` | não | Nones | não (Nones) | 0s | 0 | write=0 ok=False |
| `atributo_ppt_pl1_spl` | não | Nones | não (Nones) | 0s | 0 | write=45 ok=False |
| `atributo_ppt_pl2_sppt` | não | Nones | não (Nones) | 0s | 0 | write=35 ok=False |
| `atributo_panel_overdrive` | não | Nones | não (Nones) | 0s | 0 | write=0 ok=True |
| `v1_sem_tuning_quiet_profile_set_quiet` | sim | 2.22s | sim (23.96s) | 21.73s | 0 | /home/turie/Documentos/asus-tuf-armoury/daemon/target/release/asustuf-helper --root /home/turie/Documentos/asus-tuf-armoury profile set Quiet rc=0 |
| `v2_sem_tuning_e_sem_armoury_settings_profile_set_quiet` | sim | 2.22s | sim (23.93s) | 21.71s | 0 | /home/turie/Documentos/asus-tuf-armoury/daemon/target/release/asustuf-helper --root /home/turie/Documentos/asus-tuf-armoury profile set Quiet rc=0 |

## Isolamento dos atributos `asus-armoury` (asusd parado)

| Atributo | Antes | Escrito | Depois | Acordou | 1º D0 | Fora D3cold | NVRM asserts |
|---|---|---|---|---:|---:|---:|---:|
| `nv_temp_target` | 85 | 87 | 87 | sim | 1.03 | 21.71s | 2 |
| `nv_dynamic_boost` | 0 | 0 | 0 | não | None | 0s | 0 |
| `ppt_pl1_spl` | 40 | 45 | 40 | não | None | 0s | 0 |
| `ppt_pl2_sppt` | 60 | 35 | 60 | não | None | 0s | 0 |
| `panel_overdrive` | 1 | 0 | 0 | não | None | 0s | 0 |

## Mitigações testadas (`/etc/asusd/asusd.ron`)

- **`v1_sem_tuning_quiet`** — ok=False; disable_tuning=True; clear_armoury=False; profile_set={'clean': False, 'profile_after': 'quiet', 'woke': True, 'first_non_d3cold_t': 2.22, 'd0_total_s': 21.73, 'nvrm_asserts': 0, 'attrs_changed': {}}; policy=None; policy_repetida=None
- **`v2_sem_tuning_e_sem_armoury_settings`** — ok=False; disable_tuning=True; clear_armoury=True; profile_set={'clean': False, 'profile_after': 'quiet', 'woke': True, 'first_non_d3cold_t': 2.22, 'd0_total_s': 21.71, 'nvrm_asserts': 0, 'attrs_changed': {}}; policy=None; policy_repetida=None

## Resumo

Foram registradas **3 falhas**:

- `mitigacao.v1_sem_tuning_quiet.quiet_sem_wake` — acordou=True (1º fora D3cold=2.22s; retorno D3cold estável=True em 23.96s; fora D3cold total=21.73s; NVRM asserts=0; ação=0.41s profile='quiet' action_ok=True); perfil_final='quiet'; attrs_delta={}
- `mitigacao.v2_sem_tuning_e_sem_armoury_settings.quiet_sem_wake` — acordou=True (1º fora D3cold=2.22s; retorno D3cold estável=True em 23.93s; fora D3cold total=21.71s; NVRM asserts=0; ação=0.4s profile='quiet' action_ok=True); perfil_final='quiet'; attrs_delta={}
- `resultado.mitigacao` — mitigação eficaz=None; atributos que acordam=['nv_temp_target']; perfil original acordou=True

## Resultados

| Teste | Status | Resumo |
|---|---|---|
| `setup.snapshot` | PASS | snapshot salvo em /var/log/asustuf-lab/quiet-wake-20261228-192702/snapshot: /etc/cardwire=sim /var/lib/cardwire=sim; cardwired enabled='disabled' active='inactive'; nvidia-powerd active='inactive'; painel=igpu; brilho=11.0% |
| `setup.cardwire_configurado` | PASS | cardwire set integrated rc=0 out='Mode has been set to Integrated'; configs={'experimental-nvidia-block': {'rc': 0, 'out': 'ExperimentalNvidiaBlock set to true', 'err': ''}, 'battery-auto-switch': {'rc': 0, 'out': 'BatteryAutoSwitch set to false', 'err': ''}} |
| `setup.mode_integrated_persistido` | PASS | cardwire get mode='Integrated'; mode.json='{\n  "mode": "integrated"\n}' |
| `setup.cardwired_parado_antes_do_reboot` | PASS | cardwired active='inactive' (aplica no próximo boot) |
| `setup.dropins_e_habilitacao` | PASS | daemon-reload rc=0; enable rc=0; cardwired enabled='enabled'; dropins carregados=True (cardwired=/etc/systemd/system/cardwired.service.d/10-asustuf-eco-boot.conf; plasmalogin.service=/etc/systemd/system/plasmalogin.service.d/10-asustuf-eco-boot.conf) |
| `setup.armado` | PASS | teste armado para o próximo boot (boot atual 24254f68…): cardwired iniciará antes de plasmalogin.service com modo Integrated persistido |
| `boot.reboot_confirmado` | PASS | boot armado=24254f68… → boot atual=99d1c5cc… |
| `battery.fonte_bateria` | PASS | on_ac=False status='Discharging' capacidade=79% potência=17.92W |
| `pre.asusd_ativo` | PASS | asusd.service='active'; /etc/asusd/asusd.ron existe=True |
| `boot.cardwired_ativo` | PASS | cardwired=active/running dropins=/etc/systemd/system/cardwired.service.d/10-asustuf-eco-boot.conf |
| `boot.ordem_cardwired_antes_do_display_manager` | PASS | cardwired ActiveEnter=5.534s < plasmalogin.service start=5.550s < KWin pid 2060 1ª linha=15.886s |
| `boot.cardwired_aplicou_integrated` | PASS | journal cardwired: Switched to Integrated=True; fallback/erro=False |
| `cardwire.modo_integrated` | PASS | modo='Integrated' (rc=0); esperado Integrated |
| `cardwire.config_segura` | PASS | experimental-nvidia-block='ExperimentalNvidiaBlock: true' battery-auto-switch='BatteryAutoSwitch: false' |
| `cardwire.dgpu_bloqueada` | PASS | dGPU id=1 pci=0000:01:00.0 blocked=True discrete=True card=0 render=129 |
| `cardwire.acesso_negado` | PASS | processo do usuário: nvidia_smi_rc=9 /dev/nvidiactl=err:2:No such file or directory /dev/nvidia0=err:2:No such file or directory /dev/dri/card0=err:2:No such file or directory /dev/dri/renderD129=err:2:No such file or directory abertos=[] |
| `cardwire.nvidia_powerd_parado` | PASS | nvidia-powerd estado='inactive' (Integrated deve manter parado) |
| `session.kwin_no_igpu` | PASS | KWin pid=2060 renderer='Intel / Mesa Intel(R) Graphics (RPL-P)' outputs=['eDP-1'] |
| `session.saida_habilitada` | PASS | painel=igpu edp={'card1-eDP-1': 'connected'} igpu_conectado=True kscreen_ativos=['eDP-1'] connected=[{'name': 'eDP-1', 'connected': True, 'enabled': True, 'currentModeId': '1'}] |
| `session.sem_erros_de_saida` | PASS | KWin pid=2060 linhas=6 erros=0; erros de saída no usuário=0 |
| `session.brilho_ok` | PASS | brilho=11.0% (11/100) |
| `kernel.sem_anomalias_criticas` | PASS | dmesg desde o boot: críticas=0 Xid=0 avisos=0 benignas=7 |
| `cardwire.d3cold_boot` | PASS | D3cold=True em 0.0s; estado_final=D3cold; amostras=[{'t': 0.0, 'power_state': 'D3cold', 'rc': 0, 'error': ''}]; lsof_seguradores=['cardwired'] |
| `cardwire.sem_seguradores_da_sessao` | PASS | processos da sessão com dGPU aberta: nenhum; todos os seguradores=['cardwired'] |
| `session.estavel_apos_testes` | PASS | kwin=2060 (inicial 2060) painel=igpu kscreen_ok=True erros_saida=0 |
| `baseline.atributos_iniciais` | PASS | nv_temp_target=87; nv_dynamic_boost=0; ppt_pl1_spl=45; ppt_pl2_sppt=60; panel_overdrive=1 |
| `baseline.perfil_trabalho_balanced` | PASS | platform_profile='balanced'; ação={'ok': True, 'skipped': None, 'before': 'quiet', 'after': 'balanced', 'steps': [{'cmd': ['asusctl', 'profile', 'set', 'balanced'], 'rc': 0, 'stdout': '', 'stderr': ''}]}; D3cold estável=True |
| `probe.baseline_sem_acao` | PASS | acordou=False (1º fora D3cold=Nones; retorno D3cold estável=False em Nones; fora D3cold total=0s; NVRM asserts=0; ação=0.0s) |
| `probe.cardwire_helper_early_return` | PASS | acordou=False (1º fora D3cold=Nones; retorno D3cold estável=False em Nones; fora D3cold total=0s; NVRM asserts=0; ação=0.08s skipped='already_in_mode' action_ok=True) |
| `diagnostico.cardwire_set_direto` | PASS | acordou=False (1º fora D3cold=Nones; retorno D3cold estável=False em Nones; fora D3cold total=0s; NVRM asserts=0; ação=0.01s) |
| `probe.perfil_quiet_original` | PASS | acordou=True (1º fora D3cold=1.14s; retorno D3cold estável=True em 23.07s; fora D3cold total=21.93s; NVRM asserts=2; ação=0.11s) |
| `probe.platform_profile_direto_asusd_ativo` | PASS | acordou=True (1º fora D3cold=1.04s; retorno D3cold estável=True em 22.74s; fora D3cold total=21.71s; NVRM asserts=4; ação=0.0s) |
| `pre.asusd_parado_para_isolamento` | PASS | systemctl stop asusd rc=0 active='inactive' |
| `probe.platform_profile_direto_asusd_parado` | PASS | acordou=True (1º fora D3cold=2.07s; retorno D3cold estável=True em 24.05s; fora D3cold total=21.99s; NVRM asserts=2; ação=0.0s) |
| `probe.atributo_nv_temp_target` | PASS | nv_temp_target: '85'→'87' (após='87'); acordou=True (1º fora D3cold=1.03s; retorno D3cold estável=True em 22.74s; fora D3cold total=21.71s; NVRM asserts=2; ação=0.01s) |
| `probe.atributo_nv_dynamic_boost` | PASS | nv_dynamic_boost: '0'→'0' (após='0'); acordou=False (1º fora D3cold=Nones; retorno D3cold estável=False em Nones; fora D3cold total=0s; NVRM asserts=0; ação=0.0s) |
| `probe.atributo_ppt_pl1_spl` | PASS | ppt_pl1_spl: '40'→'45' (após='40'); acordou=False (1º fora D3cold=Nones; retorno D3cold estável=False em Nones; fora D3cold total=0s; NVRM asserts=0; ação=0.0s) |
| `probe.atributo_ppt_pl2_sppt` | PASS | ppt_pl2_sppt: '60'→'35' (após='60'); acordou=False (1º fora D3cold=Nones; retorno D3cold estável=False em Nones; fora D3cold total=0s; NVRM asserts=0; ação=0.0s) |
| `probe.atributo_panel_overdrive` | PASS | panel_overdrive: '1'→'0' (após='0'); acordou=False (1º fora D3cold=Nones; retorno D3cold estável=False em Nones; fora D3cold total=0s; NVRM asserts=0; ação=0.01s) |
| `pre.asusd_religado` | PASS | systemctl start asusd rc=0 active='active' |
| `analise.isolamento_atributos` | PASS | perfil Quiet original acordou=True; atributos que acordam=['nv_temp_target']; platform_profile direto (asusd ativo) acordou=True; platform_profile direto (asusd parado) acordou=True |
| `mitigacao.v1_sem_tuning_quiet.config_aplicada` | PASS | patch=['dc_profile_tunings.Quiet.enabled: true → false']; reload='inotify' ok=True; erro= |
| `mitigacao.v1_sem_tuning_quiet.preparacao` | PASS | perfil='balanced'; atributos=nv_temp_target=87, nv_dynamic_boost=0, ppt_pl1_spl=45, ppt_pl2_sppt=60, panel_overdrive=1; escritas_default={'nv_temp_target': ('87', None), 'nv_dynamic_boost': (False, None), 'ppt_pl1_spl': ('45', None), 'ppt_pl2_sppt': (False, None), 'panel_overdrive': (False, None)} |
| `mitigacao.v1_sem_tuning_quiet.quiet_sem_wake` | FAIL | acordou=True (1º fora D3cold=2.22s; retorno D3cold estável=True em 23.96s; fora D3cold total=21.73s; NVRM asserts=0; ação=0.41s profile='quiet' action_ok=True); perfil_final='quiet'; attrs_delta={} |
| `mitigacao.v2_sem_tuning_e_sem_armoury_settings.config_aplicada` | PASS | patch=['dc_profile_tunings.Quiet.enabled: true → false', 'armoury_settings esvaziado (remove restore de PanelOverdrive)']; reload='inotify' ok=True; erro= |
| `mitigacao.v2_sem_tuning_e_sem_armoury_settings.preparacao` | PASS | perfil='balanced'; atributos=nv_temp_target=87, nv_dynamic_boost=0, ppt_pl1_spl=45, ppt_pl2_sppt=60, panel_overdrive=1; escritas_default={'nv_temp_target': (False, None), 'nv_dynamic_boost': (False, None), 'ppt_pl1_spl': (False, None), 'ppt_pl2_sppt': (False, None), 'panel_overdrive': (False, None)} |
| `mitigacao.v2_sem_tuning_e_sem_armoury_settings.quiet_sem_wake` | FAIL | acordou=True (1º fora D3cold=2.22s; retorno D3cold estável=True em 23.93s; fora D3cold total=21.71s; NVRM asserts=0; ação=0.4s profile='quiet' action_ok=True); perfil_final='quiet'; attrs_delta={} |
| `resultado.mitigacao` | FAIL | mitigação eficaz=None; atributos que acordam=['nv_temp_target']; perfil original acordou=True |
| `kernel.sem_anomalias_apos_testes` | PASS | dmesg completo: críticas=0 avisos=0 benignas=21 |
| `session.estavel_apos_probes` | PASS | kwin=2060 painel=igpu renderer='Intel / Mesa Intel(R) Graphics (RPL-P)' outputs=['eDP-1'] kscreen_ok=True erros_saida=0 |
| `cleanup.arquivos_cardwire` | PASS | /etc/cardwire e /var/lib/cardwire restaurados=True |
| `cleanup.dropins` | PASS | drop-ins temporários removidos/restaurados=True |
| `cleanup.cardwired_servico` | PASS | cardwired enabled/active restaurados=True (enabled_ok=True active_ok=True) |
| `cleanup.nvidia_powerd` | PASS | nvidia-powerd restaurado=True |
| `cleanup.brilho` | PASS | brilho restaurado=True |
| `cleanup.perfil_plataforma` | PASS | perfil de plataforma restaurado=True (atual='quiet') |
| `cleanup.asusd_ron` | PASS | /etc/asusd/asusd.ron restaurado=True |
| `cleanup.asusd_servico` | PASS | asusd ativo/estado basal restaurado=True |
| `cleanup.atributos_asus_armoury` | PASS | atributos restaurados=True; nv_temp_target=85, nv_dynamic_boost=0, ppt_pl1_spl=40, ppt_pl2_sppt=60, panel_overdrive=1 |
| `cleanup.sessao_intacta` | PASS | após restaurar: kwin=2060 painel=igpu brilho=11.0% |

## Snapshot / estado original

- `/etc/cardwire` existia: True; `/var/lib/cardwire` existia: True
- cardwired: enabled='disabled' active='inactive'
- asusd active='active'; nvidia-powerd active='inactive'; painel=igpu; brilho basal=11.0%
- perfil de plataforma basal='quiet'
- atributos asus-armoury basais: `nv_temp_target`=85, `nv_dynamic_boost`=0, `ppt_pl1_spl`=40, `ppt_pl2_sppt`=60, `panel_overdrive`=1

