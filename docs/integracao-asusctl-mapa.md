# Integração do TUF Control ao `asusctl`/`asusd` — mapa técnico (FX507VV)

**Data:** 30/12/2026 (coleta local somente leitura às 21:36–21:41 -03)  
**Branch/base:** `map-asusctl`, base v0.4.0 (`504af48`)  
**Máquina de referência:** ASUS TUF Gaming F15 **FX507VV** (i7-13620H + RTX 4060, BIOS `FX507VV.332`), CachyOS, kernel `7.4.0-6-cachyos`, KDE Plasma 6 / KWin Wayland  
**Stack instalado:** `asusctl 6.5.0-1`, `rog-control-center 6.5.0-1` (pacotes Arch, compilados em 13/09/2026, licença **MPL-2.0**), `asusd.service` ativo, `asus-shutdown.service` ativo, `power-profiles-daemon` ativo  
**Upstream consultado:** <https://github.com/OpenGamingCollective/asusctl> — release/tag `6.5.0` (`ec09e762`, 13/09/2026) e `main` em `32dea9ab01b43c1c050ccd3d2354e67696b8590c` (19/12/2026; 48 commits à frente da tag, sem release mais novo)

> **Escopo e método:** documento de leitura e mapeamento. Nenhum código foi alterado, nenhum `asusctl armoury set`, `fan-curve --data`, `battery limit/oneshot`, `profile set` ou escrita sysfs foi executado. As únicas operações foram leitura de sysfs/D-Bus/arquivos, `asusctl` de consulta (`info`, `armoury list/get`, `profile get/tuning`, `battery info`, `fan-curve`, `leds get`) e inspeção do código-fonte upstream. Escritas descritas aqui são proposta/fase futura e exigem validação em hardware.

---

## Resumo executivo

1. **`asusd` é o backend mais maduro para o que o TUF Control ainda não cobre:** limite de carga da bateria (`ChargeControlEndThreshold`/`asusctl battery`) e **Panel Overdrive** (`panel_overdrive` via `asusctl armoury`). O `asusd` já valida faixas, persiste em `/etc/asusd/asusd.ron`, faz readback e trata o atributo `panel_overdrive` como escrita imediata (não entra na fila de GPU).
2. **MUX do `asusctl` não é o MUX ao vivo do TUF Control.** `gpu_mux_mode`/`dgpu_disable` são atributos de firmware do tipo `Gpu`: o `asusd` só os coloca numa fila em memória e o `asus-shutdown.service` os grava no desligamento; só valem no próximo boot. O TUF Control continua dono do MUX ao vivo (`asustufmux.ko` + `mux_switch` + fallback WMI), experimental e separado. Os dois nunca devem ser misturados.
3. **Bateria: cuidado com a semântica de `asusctl battery oneshot <pct>`.** No código do `asusctl 6.5.0`, o argumento opcional vira o **novo limite-base** (o CLI chama `set_charge_control_end_threshold(pct)` e depois `one_shot_full_charge()`, que carrega até 100%). A UI da branch `ui-asusctl` (`0ab18de`) chama `battery oneshot 100` esperando manter o limite configurado; o helper deve chamar `asusctl battery oneshot` **sem argumento** para 100% e preservar o limite-base.
4. **`charge_mode` não é limite de carga.** É enumeração somente leitura do tipo de carregador (observado `1`; documentação do kernel/Arch Wiki: `1` barrel/AC, `2` USB-C, `0` não reportado). O limite real é `charge_control_end_threshold` em `/sys/class/power_supply/BAT0` (`85` nesta máquina), exposto também em `xyz.ljones.Platform.ChargeControlEndThreshold`.
5. **`asusctl 6.5.0` tem lacunas conhecidas no FX507VV:** `dgpu_power_state` aparece no D-Bus com `Name = "None"` e gera log `Invalid firmware attribute`; `pending_reboot` existe no sysfs mas não é exposto por D-Bus/CLI; `charge_mode` é somente leitura; PPT depende de `profile tuning` habilitado e de curva de CPU ativa (`EBUSY` sem curva); `nv_temp_target` em D3cold acorda a dGPU ~22 s e pode gerar `NVRM nvAssert`; `asusctl battery oneshot` usa 100% como alvo real e o argumento é o limite-base.
6. **RGB/Aura:** o `asusd` suporta nativamente o FX507VV (`aura_support.ron`: layout `fa506i`, 5 modos, 1 zona, `Keyboard`), mas o TUF Control v0.4 escreve direto em `kbd_rgb_mode`/`kbd_rgb_state` (sysfs) via helper. Há risco de **dono duplo** e de estado divergente; a migração para Aura via `asusd` deve ser uma fase própria, com fallback sysfs apenas quando `asusd` estiver ausente, e validação do bit de salvamento no EC/BIOS.
7. **Contrato do helper:** `battery info|limit <20..100>|oneshot [pct]` e `panel-overdrive status|set 0|1|true|false`, sempre JSON em stdout, com os campos exigidos pela UI (`ok`, `supported`, `min`, `max`, `limit`; `enabled`) e fallback seguro: `asusctl`/D-Bus quando `asusd` está ativo; sysfs direto somente quando `asusd` está ausente e o arquivo existe; nunca fallback direto se `asusd` está ativo mas a chamada falhou.

---

## 1. Componentes do ecossistema `asusctl`/`asusd`/`rog-control-center`

### 1.1 Visão geral (upstream e instalado)

| Componente | Binário/pacote | Tecnologia | Papel | Limitações relevantes |
|---|---|---|---|---|
| `asusd` | `/usr/bin/asusd` (`asusd.service`, estático, `BusName=xyz.ljones.Asusd`) | Rust (edition 2024), `zbus`, Tokio; MPL-2.0 | Daemon de sistema dono do hardware: perfis de plataforma/EPP, curvas de ventoinha, `asus-armoury`, bateria, Aura/AniMe/Slash/SCGI, XG Mobile, backlight ScreenPad | Depende de `asus-nb-wmi`/`asus-armoury`; escreve e persiste em `/etc/asusd/*.ron`; reage a mudanças externas (inotify/sysfs) e pode reaplicar tuning; sem API JSON; estado de GPU enfileirado em memória |
| `asusctl` | `/usr/bin/asusctl` (pacote `asusctl`) | Rust (`argh`), cliente D-Bus | CLI de consulta/controle via `xyz.ljones.Asusd` | Saída humana (sem `--json`); não coordena o par `dgpu_disable`/`gpu_mux_mode`; sem `--version` (usa `asusctl info`); mensagens de erro misturadas em stdout/stderr |
| `asus-shutdown` | `/usr/bin/asus-shutdown` (`asus-shutdown.service`) | Rust, `zbus`/logind | Recebe `PrepareForShutdown`, espera dGPU ficar ociosa e aplica escritas `Gpu` enfileiradas no `asusd` | Só roda no desligamento/reboot; espera até 15 s (estável por 2 s); fila é em memória (perde se `asusd` cair); não serve para troca ao vivo |
| `rog-control-center` | `/usr/bin/rog-control-center` (pacote separado) | Rust + **Slint 1.17** (Wayland; tray `ksni`, atalhos XDG; X11 só compilando feature) | GUI cliente do `asusd`; expõe GPU mode dropdown, fan curves, bateria/limite de carga, Aura, AniMe, Slash, sistema (Panel Overdrive etc.) | Não oferece API própria; é outro escritor concorrente do mesmo `asusd`; ocupa a tecla AC (`Launch (3)`) nesta sessão |
| `asusd-user` | `/usr/bin/asusd-user` | Rust, daemon de sessão | Aura/AniMe customizados por usuário (`~/.config/rog/`) | Não é necessário para o fluxo estável do FX507VV; não estava em uso na coleta |
| Bibliotecas internas | crates do workspace | Rust | `rog-platform` (sysfs/hardware), `rog-dbus` (proxies zbus), `rog-profiles` (curvas), `rog-aura`, `rog-anime`, `rog-slash`, `rog-scsi`, `dmi-id`, `config-traits` | Proxies gerados a partir de introspecção; não há ABI D-Bus formalmente versionada além de `Platform.Version` |

O upstream (`README.md`, `Cargo.toml`, `docs/usage/asusctl.md`, `MANUAL.md`) descreve ainda recursos que **não se aplicam** ao FX507VV: AniMe Matrix, Slash Lighting, SCSI LEDs, XG Mobile LED e ScreenPad.

### 1.2 D-Bus instalado nesta máquina (somente leitura)

Barramento de **sistema**, nome `xyz.ljones.Asusd` (dono `root`, PID do `asusd`). `/usr/share/dbus-1/system.d/asusd.conf` permite envio/recebimento aos grupos `adm`, `sudo`, `users` e `wheel` (o usuário local está em `wheel`); não há arquivo de serviço em `/usr/share/dbus-1/system-services` (ativação é via systemd/udev).

Árvore observada com `busctl --system tree xyz.ljones.Asusd`:

```text
/xyz/ljones
├── xyz.ljones.Platform
├── xyz.ljones.FanCurves
├── /xyz/ljones/aura/tuf                         → xyz.ljones.Aura
└── /xyz/ljones/asus_armoury/<atributo>          → xyz.ljones.AsusArmoury
    charge_mode, dgpu_disable, dgpu_power_state, gpu_mux_mode,
    nv_dynamic_boost, nv_temp_target, panel_overdrive,
    ppt_pl1_spl, ppt_pl2_sppt
```

Todos os objetos implementam também `org.freedesktop.DBus.Properties`, `org.freedesktop.DBus.Introspectable` e `org.freedesktop.DBus.Peer`. **Não há objetos extras** de `Backlight`, AniMe, Slash, SCSI, XG Mobile ou `Aura` multizona no FX507VV.

| Interface/objeto | Membros observados (valores no momento da leitura) | Observações/limitações |
|---|---|---|
| `xyz.ljones.Platform` em `/xyz/ljones` | `Version="6.5.0"`, `PlatformProfile=1` (Performance), `PlatformProfileChoices=[3,2,0,1]`, `PlatformProfileOnAc=1`, `PlatformProfileOnBattery=2`, `PlatformProfileLinkedEpp=true`, `ProfileQuietEpp=4`, `ProfileBalancedEpp=3`, `ProfilePerformanceEpp=2`, `ChangePlatformProfileOnAc=true`, `ChangePlatformProfileOnBattery=true`, `ChargeControlEndThreshold=85`, `DisableNvidiaPowerdOnBattery=true`, `EnablePptGroup=false`; métodos `NextPlatformProfile`, `OneShotFullCharge`, `SupportedProperties` | `SupportedProperties` lista `[ChargeControlEndThreshold, ThrottlePolicy]` em `asusctl info --show-supported`. Enums D-Bus: perfil `0=Balanced, 1=Performance, 2=Quiet, 3=LowPower, 4=Custom`; EPP `0=default, 1=performance, 2=balance_performance, 3=balance_power, 4=power`. O D-Bus expõe `3=LowPower` mesmo com o sysfs listando só `quiet balanced performance` (alias). Preferir nomes via CLI ou validar `choices`. |
| `xyz.ljones.FanCurves` em `/xyz/ljones` | `FanCurveData(u) -> a(s(yyyyyyyy)(yyyyyyyy)b)`, `SetFanCurve`, `SetFanCurvesEnabled`, `SetProfileFanCurveEnabled`, `SetCurvesToDefaults` | Curvas de 8 pontos (temp × PWM 0–255); `asusd` valida e, desde 6.5.0, reaplica curvas após todo `platform_profile` escrito; há caminho CLI com validação e `--enable-fan-curve` separado porque `--data` desabilita a curva ao gravar. |
| `xyz.ljones.Aura` em `/xyz/ljones/aura/tuf` | `Brightness=1` (Low), `DeviceType=2`, `LedMode=3`, `LedModeData=(...)`, `LedPower=(1,1,true,true,true,true)`, `SupportedBasicModes=[0,1,2,3,10]`, `SupportedBasicZones=[]`, `SupportedBrightness=[0,1,2,3]`, `SupportedPowerZones=[1]`; métodos `AllModeData`, `DirectAddressingRaw` | `SupportedBasicModes` + `asusctl info` mostram **Static, Breathe, RainbowCycle, RainbowWave, Pulse**; `SupportedBasicZones=[]` (uma zona só, tratada como `none`); única power zone `Keyboard`. Caminho difere do default do proxy upstream (`/xyz/ljones/Aura`): descobrir por objeto/interface, não fixar o caminho. |
| `xyz.ljones.AsusArmoury` em `/xyz/ljones/asus_armoury/<attr>` | Propriedades `Name`, `CurrentValue` (gravável em alguns), `DefaultValue`, `MinValue`, `MaxValue`, `ScalarIncrement`, `PossibleValues`, `AvailableAttrs`, `QueuedGpuValue`; métodos `RestoreDefault`, `ApplyQueuedGpuValue` | `ChargeMode` é readonly; `DgpuDisable`, `GpuMuxMode` são `Gpu` (enfileirados); `PanelOverdrive` é imediato e persistido em `asusd.ron`; `dgpu_power_state` está mapeado como `None` (bug/limitação); `pending_reboot` é ignorado pelo `asusd`. |

**Serviços `org.freedesktop.*`/padrão relacionados (não são interfaces do `asusd`):**
- `org.freedesktop.login1` (`systemd-logind`): sinais de suspensão/`PrepareForShutdown` consumidos pelo `asusd`/`asus-shutdown`.
- `org.freedesktop.UPower` (`upowerd`): lê `BAT0`. Nesta máquina o UPower reportou `charge-end-threshold: 80%` e `charge-start-threshold: 70%`, divergindo do sysfs/`asusd` (`85%`); **não usar UPower como fonte do limite de carga**. O UPower mostrou ainda `state: pending-charge`.
- `net.hadess.PowerProfiles` / `org.freedesktop.UPower.PowerProfiles` (`power-profiles-daemon`, ativo): concorre com o `asusd` por `platform_profile`/EPP se ambos estiverem escrevendo. O `asusd.ron` atual tem `change_platform_profile_on_ac/battery=true`; o `eco enable` do TUF Control desliga esses flags e o tuning DC `Quiet` por patch gerenciado.

### 1.3 CLI, arquivos e comportamento do `asusd`

Arquivos de configuração (todos root, lidos/escritos pelo `asusd`):
- `/etc/asusd/asusd.ron` — perfil AC/bateria, EPP por perfil, `platform_profile_linked_epp`, `charge_control_end_threshold`, `base_charge_control_end_threshold` (limite-base para restaurar após carga única), `ac_profile_tunings`/`dc_profile_tunings`, `armoury_settings: { PanelOverdrive: 1 }`, `disable_nvidia_powerd_on_battery`, `ac_command`/`bat_command` etc.
- `/etc/asusd/fan_curves.ron` — curvas por perfil (`balanced`, `performance`, `quiet`, `custom`); nesta máquina: Balanced/Quiet com CPU `enabled=true` e GPU `false`; Performance com CPU/GPU `false`; curva Balanced ativa lida pelo CLI: CPU `50..97 °C` / PWM `(2,17,30,48,76,104,130,255)`.
- `/etc/asusd/aura_tuf.ron` — estado Aura TUF: `brightness: Low`, `current_mode: RainbowWave`, 5 builtins (Static/Breathe/RainbowCycle/RainbowWave/Pulse), cor `(166,0,0)`, `Med`, `Right`; estados `boot/awake/sleep/shutdown=true` na zona Keyboard. `/usr/share/asusd/aura_support.ron` contém a entrada específica `FX507VV` (`layout_name: fa506i`, 5 modos, `power_zones: [Keyboard]`).

Comandos relevantes observados (`asusctl --help` e `--help` dos subcomandos):
- `profile list|get|set|next|tuning` — `profile get` nesta máquina: `Active profile: Performance`, `AC profile Performance`, `Battery profile Quiet`; `profile tuning`: `Profile tuning: false`.
- `fan-curve [--get-enabled] [--default] [--mod-profile <p>] [--enable-fan-curve ...] [--fan cpu|gpu|mid] [--data "30c:1%,..."]`.
- `armoury list|get|set <attr> <valor>`.
- `battery info|limit <20-100>|oneshot [pct]`.
- `leds set <off|low|med|high>|get|next|prev` (`leds get` → `Low`).
- `aura effect ...|power ...|power-tuf ...`.
- `info [--show-supported]`.
- `anime`, `slash`, `scsi`, `backlight --screenpad-*`, `xgmled` existem no CLI global, mas não têm interface/hardware no FX507VV.

**Persistência/reconciliação do `asusd` (fonte upstream 6.5.0/main):**
- Propriedades `Immediate` (ex.: `panel_overdrive`) são gravadas no sysfs e salvas em `armoury_settings`; em reload/startup o `asusd` reaplica o valor salvo.
- Propriedades `Ppt` (`ppt_*`, `nv_dynamic_boost`, `nv_temp_target`, `nv_tgp`) só são aceitas se o tuning estiver habilitado para o perfil/fonte atual (`EnablePptGroup`/`asusctl profile tuning true`); ficam em `ac_profile_tunings`/`dc_profile_tunings`. O `asusd` reaplica o grupo ao trocar perfil/AC, o que explica o wake de D3cold observado quando o tuning DC `Quiet`/`nv_temp_target` está ativo. Ao gravar `nv_*`, o `asusd` também faz `systemctl try-restart nvidia-powerd.service` (upstream main/6.5.0).
- Ao escrever `platform_profile` (mesmo o mesmo valor), o kernel desabilita curvas custom; o `asusd` 6.5.0 reaplica as curvas em seguida.
- O `asusd` observa `/etc/asusd/asusd.ron` por inotify e faz reload; edições concorrentes (ex.: `eco enable`) precisam de backup/restauração e coordenação.

### 1.4 MUX existente no `asusctl` 6.5.0 (firmware, adiado, reboot)

O `asusctl`/`rog-control-center` tratam o MUX como **configuração de firmware para o próximo boot**, não como troca ao vivo:

| Modo (rog-control-center) | `dgpu_disable` | `gpu_mux_mode` | Efeito |
|---|---:|---:|---|
| Integrated (Eco/GPU desligada) | 1 | 1 | Só iGPU; dGPU desabilitada |
| Hybrid (Optimus) | 0 | 1 | iGPU conduz painel; dGPU sob demanda |
| Ultimate (dGPU) | 0 | 0 | dGPU conduz o painel |

Observado no FX507VV: `dgpu_disable=0`, `gpu_mux_mode=1` (Hybrid), `pending_reboot=0`, `QueuedGpuValue=-1` nos atributos.

Fluxo real do `asusd`/`asus-shutdown`:
1. `asusctl armoury set dgpu_disable ...` ou `gpu_mux_mode ...` chama `Set CurrentValue` no D-Bus.
2. O `asusd` classifica ambos como `FirmwareAttributeType::Gpu`: compara com o valor atual; se diferente, guarda em `queued_gpu` (HashMap em memória, **não** grava sysfs, **não** persiste em `asusd.ron`). `CurrentValue` continua mostrando o valor de firmware; o valor pendente aparece em `QueuedGpuValue`.
3. `asus-shutdown.service` (ativo, `PartOf=asusd.service`) recebe `PrepareForShutdown` do logind, espera a dGPU ficar ociosa (até 15 s, estável por 2 s, verificando fds em `/proc/*/fd`), para serviços NVIDIA/`nvidia-powerd` e chama `ApplyQueuedGpuValue` nos atributos, em ordem segura (liga a dGPU antes de mover o MUX para dGPU; move o MUX antes de desabilitar a dGPU).
4. Só no próximo boot o firmware aplica a nova topologia; `pending_reboot` no sysfs (`/sys/class/firmware-attributes/asus-armoury/attributes/pending_reboot`) indica pendência de reboot após escrita de atributos como `gpu_mux_mode` (não `dgpu_disable`), mas **não é exposto pelo `asusd`/CLI**.

**Limitações dessa interface para o TUF Control:**
- Não troca ao vivo; exige desligar/reiniciar; não combina com o MUX ao vivo (`asustufmux.ko`) nem com a troca por jogo do modo Otimizado.
- O CLI não coordena o par: scripts/usuários podem gravar só um atributo e deixar combinação inválida ou parcial (issues upstream #318/#399/#408 tratam de falhas/reboot hang/limpeza de fila).
- A fila é em memória: queda/crash do `asusd` antes do shutdown perde a pendência; se a GPU ficar ocupada além de 15 s, o `asus-shutdown` pode não aplicar.
- `pending_reboot` não aparece no CLI/D-Bus; para detectar pendência é preciso ler o sysfs (ou `QueuedGpuValue` via D-Bus) diretamente.
- O TUF Control já decidiu, por arquitetura, **não escrever** `dgpu_disable`/`gpu_mux_mode` do firmware; mantém o MUX ao vivo no driver próprio. Esta interface serve apenas para diagnóstico/alerta de conflito.

---

## 2. Inventário de recursos do `asusctl` no FX507VV × TUF Control v0.4

### 2.1 Perfis, curvas e tuning

| Recurso | Comando/D-Bus | Observado no FX507VV | TUF Control v0.4 | Lacuna/decisão |
|---|---|---|---|---|
| Perfis de plataforma | `asusctl profile list/get/set/next`; `Platform.PlatformProfile*` | `Quiet`, `Balanced`, `Performance`; ativo `Performance`; AC `Performance`; bateria `Quiet`; `platform_profile=performance`; EPP atual `performance` | Sim: tiles Silencioso/Equilibrado/Desempenho na tela Início via helper `profile set` → `asusctl profile set`; status lê perfil/PPD/EPP | Falta UI explícita para perfis AC/bateria e estado de tuning; não criar terceiro escritor com PPD (já ativo) e `asusd` (flags automáticas). Manter `asusd`/helper como ponte única. |
| Tuning de perfil | `asusctl profile tuning [true|false]`; `Platform.EnablePptGroup` | `Profile tuning: false` no momento da leitura; `asusd.ron` tem grupos AC/DC configurados | Sim: modo manual ativa tuning temporariamente para escrever PPT, depois desativa; `eco enable` desliga tuning DC Quiet | Documentar que `false` faz `asusctl armoury set ppt_*` falhar ("Enable tuning first") e que `true` pode reaplicar tuning do `asusd` em troca de perfil/fonte (risco D3cold). O modo manual precisa continuar sendo o único orquestrador de snapshot/rollback. |
| Curvas de ventoinha | `asusctl fan-curve`; `FanCurves.FanCurveData/SetFanCurve/...` | 8 pontos, CPU/GPU; Balanced/Quiet CPU habilitada e GPU desabilitada; Performance CPU/GPU desabilitadas; BIOS/EC default por trás | Sim: abas Ventoinha CPU/GPU no Modo manual (8 pontos, 30–100 °C, 0–100%, PWM 0–255, monotônica, 100% no último ponto), snapshot por perfil em `/var/lib/asustuf/manual-mode.json` | `asusd` 6.5.0 reaplica curvas a cada escrita de `platform_profile` e valida no D-Bus; manter escrita via `asusctl fan-curve` (data → enable) e nunca hwmon direto. GPU desabilitada por padrão; não prometer curva GPU ativa sem validar. |
| `profile set` direto | CLI/D-Bus | Funciona; `asusd` reage e reaplica curvas/tuning | Helper usa `asusctl profile set`; troca feita por fora (ex.: `asusctl` direto) não dispara reaplicação do manual | Conflito conhecido; detectar divergência e avisar/reaplicar; não rodar `rog-control-center` e TUF Control modificando o mesmo perfil ao mesmo tempo. |

### 2.2 Atributos `asus-armoury` no FX507VV

Fonte principal: `/sys/class/firmware-attributes/asus-armoury/attributes/` + `asusctl armoury list/get` + D-Bus `xyz.ljones.AsusArmoury`. O sysfs legado `/sys/devices/platform/asus-nb-wmi/` **divergiu** (ex.: `ppt_pl1_spl=5`, `ppt_pl2_sppt=5`, `nv_temp_target=75`, `nv_dynamic_boost=5`, `panel_od=1` vs. 40/70/80/25 e `panel_overdrive=1` no `asusctl`). **Não usar o legado como fonte de verdade**; apenas diagnóstico/comparação.

| Atributo | Tipo `asusd` | `current` / faixa / default observados | Comportamento/riscos no FX507VV | TUF Control v0.4 | Lacuna/decisão |
|---|---|---|---|---|---|
| `ppt_pl1_spl` | Ppt | `40` / `28..135` / default `115` | Escrita exige tuning habilitado e curva de CPU ativa; sem curva retorna `EBUSY` (documentado/testado antes). Persistido em `ac/dc_profile_tunings`. | Sim: Modo manual “Limite de sustentação de energia da CPU” (28–135 W) via `asusctl armoury set`, snapshot/rollback | Manter. Validar pré-condição de curva ativa e tuning; não escrever em D3cold sem guarda. |
| `ppt_pl2_sppt` | Ppt | `70` / `28..135` / default `135` | Idem PL1 | Sim: “Limite de turbo da CPU” (28–135 W) | Idem. |
| `nv_dynamic_boost` | Ppt | `25` / `5..25` / default `25` | Já retornou `EINVAL`/`max=0` em contexto anterior; hoje expõe faixa 5–25, depende de tuning e exige readback (há registro de `Failed to set PPT nv_dynamic_boost` no `asusd`). | Sim: “Incremento de força da GPU” (5–25 W) | Manter com validação de `min/max` dinâmica e erro claro; não tratar valor exibido como garantia de aplicação sem readback. |
| `nv_temp_target` | Ppt | `80` / `75..87` / default `87` | Escrita via `asusd`/tuning acorda dGPU de D3cold (~22 s) e pode gerar `NVRM nvAssert PlatformRequestHandler/PshareStatus`; também é o gatilho do tuning DC `Quiet` quando `dc_profile_tunings.Quiet` está ativo. | Sim: “Limite de temperatura da GPU” (75–87 °C) | Manter guarda D3cold e coordenação com `eco enable`/tuning; não sugerir como ajuste em telas comuns. |
| `panel_overdrive` | Immediate | `1` / `0;1` / sem default (enum) | Escrita imediata no sysfs pelo `asusd`, persistida em `armoury_settings: { PanelOverdrive: 1 }`; restaurada no reload/startup do `asusd`. **Não acorda a dGPU** (teste quiet-wake: `1→0` não acordou); não exige reboot. | **Não**: v0.4 não tem card nem helper; status bruto existe em `status.asus_attrs.panel_overdrive`; branch `ui-asusctl` `0ab18de` adiciona card Overdrive do painel | **Implementar via helper** (`panel-overdrive status|set`), como primeira integração estável. Não usar `panel_od` legado como fonte; se `asusd` ausente, fallback sysfs `panel_overdrive/current_value`. |
| `gpu_mux_mode` | Gpu | `1` / `0;1` | `Gpu`: enfileirado em memória; aplicado só pelo `asus-shutdown` no desligamento; reboot necessário; `pending_reboot` pode indicar pendência. | **Não**: TUF Control usa MUX ao vivo próprio (`asustufmux.ko`/`mux_switch`/fallback WMI), nunca escreve este atributo | **Não usar** para o MUX do TUF Control. Apenas detectar `QueuedGpuValue != -1`/`pending_reboot=1` e avisar/bloquear troca ao vivo até reboot. |
| `dgpu_disable` | Gpu | `0` / `0;1` | `Gpu`: enfileirado; `1` desabilita dGPU no próximo boot (Integrated); não é troca imediata; interage com `gpu_mux_mode` em par | **Não**: Eco usa `cardwire`/cardwired (eBPF) e `tar`/`dgpu_disable` só como plano de fundo documentado em testes antigos, não no fluxo comum | **Não usar** como backend do Eco; se o usuário usar `rog-control-center` para Integrated/Ultimate firmware, alertar que é necessário reboot e que o TUF Control não controla essa fila. |
| `dgpu_power_state` | (não mapeado; `Name="None"`) | `0` / `0;1` (`0=D3cold`, `1=D0`) | O kernel expõe, mas `asusctl 6.5.0` não conhece o nome: `asusctl armoury get dgpu_power_state` falha; `asusd` loga `Invalid firmware attribute: dgpu_power_state`; aparece como `none:` no `armoury list` e objeto D-Bus `/xyz/ljones/asus_armoury/dgpu_power_state` com `Name="None"`. | TUF Control lê `power_state` do PCI (`/sys/bus/pci/devices/0000:01:00.0/power_state`) e runtime status | Não depender de `asusctl` para D3cold; ler sysfs PCI diretamente (já feito) e nunca escrever esse atributo. |
| `charge_mode` | ReadOnly | `1` / `0;1;2` (enum) | **Tipo de carregador**, não limite de carga: `1=barrel/AC`, `2=USB-C`, `0=não reportado` (documentação kernel/Arch Wiki); `asusd` rejeita escrita; não confundir com `charge_control_end_threshold`. | Não exibido/controlado | Apenas diagnóstico se necessário; nunca usar para limite de carga. |
| `pending_reboot` | (fora do `FirmwareAttributes`; arquivo especial) | `0` no sysfs | Arquivo no nível de `attributes/`, não é atributo com `current_value`; `asusd` ignora explicitamente (`if name == "pending_reboot" { continue; }`); não há objeto D-Bus nem comando `asusctl`; `asusctl armoury get pending_reboot` falha. | Não lido no v0.4 | Ler direto `/sys/class/firmware-attributes/asus-armoury/attributes/pending_reboot` (se existir) para avisos de reboot pendente; não requer root. |

Atributos de `asus-armoury` citados no upstream mas **ausentes** no FX507VV (não expor): `nv_tgp`, `nv_base_tgp`, `nv_tgp`, `ppt_pl3_fppt`, `ppt_fppt`, `ppt_apu_sppt`, `ppt_platform_sppt`, `egpu_connected`, `egpu_enable`, `apu_mem`, `cores_performance`, `cores_efficiency`, `panel_hd_mode`, `screen_auto_brightness`, `mini_led_mode`, `boot_sound`, `mcu_powersave`, `kbd_leds_*`.

### 2.3 Bateria (limite, carga única, informações)

| Recurso | Comando/D-Bus/sysfs | Observado no FX507VV | TUF Control v0.4 | Lacuna/decisão |
|---|---|---|---|---|
| Limite de carga | `asusctl battery info` (lê `Platform.ChargeControlEndThreshold`); `asusctl battery limit <20..100>`; `Platform.ChargeControlEndThreshold` (u8, gravável, valida 20..100); `/sys/class/power_supply/BAT0/charge_control_end_threshold`; `/etc/asusd/asusd.ron` | `asusctl battery info` → `85%`; D-Bus `85`; sysfs `85`; `charge_mode=1` (não é limite); UPower diverge (`80%`); `energy_full≈70,35 Wh`, `capacity=85%`, `status=Not charging`, `ADP0/online=1` | **Não** há controle; a página Bateria mostra só `capacity%`, `status`, fonte, economia da RTX, política e Eco; `status.power.battery` não inclui `charge_control_end_threshold`; branch `ui-asusctl` adiciona card + slider 20–100 | **Implementar** via helper `battery info|limit`; preferir `asusd`; retornar `min=20`, `max=100`, `limit` configurado; se `asusd` ausente, fallback sysfs somente se arquivo existir. |
| Carga única até 100% | `asusctl battery oneshot [pct]`; `Platform.OneShotFullCharge` + `ChargeControlEndThreshold`; `asusd.ron.charge_control_end_threshold/base_charge_control_end_threshold` | Limite 85%; `base_charge_control_end_threshold=0` no arquivo (config antiga/upgrade); o `asusd` salva `base` e restaura em `shutdown` (se `base>0`) e ao **desconectar o carregador**; `reload` reaplica `charge_control_end_threshold` (não `base`). | **Não** existe no v0.4; branch `ui-asusctl` botão “Carga completa (100%)” chama `battery oneshot 100` e depois relê `info` | **Atenção à semântica:** no CLI 6.5.0, `oneshot <pct>` primeiro faz `limit <pct>` (muda o base) e depois `one_shot_full_charge()` (que vai a 100%); logo `oneshot 100` permanente viraria limite 100. O helper deve chamar `asusctl battery oneshot` **sem argumento** para alvo 100% e manter o base atual; opcional `pct` na fase 1 aceita só 100/ausente. |
| Informações da bateria | `power_supply` (capacidade, status, energia, ciclos); página Battery do `rog-control-center` (saúde, status, potência, tempo, limite) | `BAT0`: capacity 85, status Not charging, energy_full 70.354 mWh, energy_full_design 90.005 mWh | Parcial: capacidade e status na página Bateria; monitor de energia; sem saúde/ciclos/tempo restante explícitos | Opcional: expor saúde/ciclos/tempo no daemon (já lê UPower/sysfs? `asustufd` lê `energy_full`/`cycle_count`; `cycle_count` ausente no BAT0). Não é bloqueante para a integração. |

**Mapeamento de `asusctl battery oneshot` (confirmado no código 6.5.0 `asusctl/src/main.rs` e `asusd/src/ctrl_platform.rs`):**
- `battery limit N` → `set_charge_control_end_threshold(N)` → grava sysfs, ajusta `charge_control_end_threshold=N` e `base_charge_control_end_threshold=N`, persiste `asusd.ron`.
- `battery oneshot` (sem arg) → `Charged=100` no sysfs, guarda `base = limite atual` (ex.: 85) e persiste; restaura `base` quando o carregador é desconectado ou no shutdown.
- `battery oneshot P` → primeiro `set_charge_control_end_threshold(P)` (base vira `P`) e em seguida `one_shot_full_charge()` (carrega até 100%, base=`P`). Ou seja, `P` é o **limite persistido após a carga única**, não o alvo da carga.
- Se `asusd` estiver ausente, não há mecanismo de restauração confiável da carga única; o helper deve responder `ok:false`/`supported:false` para `oneshot` em vez de gravar 100% direto no sysfs.

### 2.4 Aura/LEDs/backlight e recursos não aplicáveis

| Recurso | Interface/observação no FX507VV | TUF Control v0.4 | Lacuna/conflito |
|---|---|---|---|
| Brilho do teclado | `asusctl leds get` → `Low`; `/sys/class/leds/asus::kbd_backlight/brightness=1`, `max_brightness=3`; níveis `off/low/med/high` | Sim: slider 0–3 na aba Iluminação via `asustuf-keyboard-rgb` (escreve sysfs) | `asusd`/Aura também controla `Brightness`; escolher dono único (Aura D-Bus) ou manter sysfs e desabilitar concorrência. |
| Aura TUF (modos básicos) | `asusctl aura effect static|breathe|rainbow-cycle|rainbow-wave|pulse ...`; D-Bus `xyz.ljones.Aura` em `/xyz/ljones/aura/tuf`; modos suportados Static, Breathe, RainbowCycle, RainbowWave, Pulse; 1 zona; power zone Keyboard; `/etc/asusd/aura_tuf.ron`; `aura_support.ron` tem `FX507VV` | Sim, mas por **sysfs direto**: `asustuf-keyboard-rgb` grava `kbd_rgb_mode`/`kbd_rgb_state` (`cmd=0`), modos static/breathe/cycle/strobe, cor, velocidade, brilho; estado em `/var/lib/asustuf/keyboard-rgb.json`; sem power states nem `pulse/rainbow`; sem chamada de `apply-saved` no boot no repositório v0.4 | **Dono duplo** (`asusd`/Aura e TUF sysfs) e divergência de estado (não há readback em sysfs). Upstream main corrigiu bit de shutdown do TUF (6.5.0 tinha bug que reabilitava LED no shutdown); escrita Aura pode carregar bit de save no EC. Migrar para D-Bus Aura como backend estável em fase própria, mantendo fallback sysfs só sem `asusd`; validar `cmd=1`/desgaste e modos. |
| Aura power zones/logo/lightbar/lid/rear-glow/ally | `SupportedBasicZones=[]`, `SupportedPowerZones=[1]` (`Keyboard`); sem logo/lightbar/lid | Não há UI para zonas extras | **Não aplicável** ao FX507VV; usar apenas `Keyboard`/`aura power-tuf` se migrar. |
| AniMe Matrix | Sem objeto/interface AniMe; nenhum dispositivo AniMe no FX507VV; assets `/usr/share/asusd/anime/*` existem no pacote | Não | **Não aplicável**; ocultar. |
| Slash Lighting | Sem interface/objeto Slash | Não | **Não aplicável** (Zenbook). |
| SCSI LEDs | Sem interface/objeto SCSI | Não | **Não aplicável**. |
| XG Mobile LED | Sem objeto `xyz.ljones.XgmLed`; sem eGPU | Não | **Não aplicável**. |
| ScreenPad/backlight | `asusctl backlight` não tem objeto `xyz.ljones.Backlight`; brilho da tela é `nvidia_wmi_ec_backlight` (31/100), tratado pelo TUF Control em `asustuf-brightness`/GameVisual | Sim, controle próprio de brilho por modo | **Não usar `asusctl backlight`** para o painel do FX507VV; é ScreenPad de Zenbook. |
| Offsets de GPU (Base/Memory Clock) | Não existem atributos `asus-armoury` nem no `asusctl` para isso | Não (Modo manual cobre PL1/PL2/boost/temp/curvas) | **Não aplicável** via asusctl; `nvidia-settings`/NV-CONTROL seria outro mecanismo, fora de escopo e não validado. |
| `info` | `asusctl info --show-supported`: versão 6.5.0, Product family ASUS TUF Gaming F15, Board FX507VV; Core Functions `[AsusArmoury, Aura, FanCurves, Platform]`; Platform Properties `[ChargeControlEndThreshold, ThrottlePolicy]`; Keyboard Brightness Off/Low/Med/High; Aura modes 5; Zones `[]`; Power Zones `[Keyboard]` | Parcial: Sistema mostra modelo/BIOS/kernel, Avançado mostra `asusd` ativo e PPD; não mostra versão do `asusctl`/capacidades | Adicionar leitura de capacidades/versão no status do daemon (cacheada), sem parar em `asusctl info` como única fonte. |

### 2.5 O que o TUF Control v0.4 já tem na UI (relevante para a integração)

- **Início:** perfis Silencioso/Equilibrado/Desempenho (`profile set` → `asusctl profile set`); **Modo manual** por perfil (`/var/lib/asustuf/manual-mode.json`, versão 2) com PL1/PL2 (28–135 W), Dynamic Boost (5–25 W), Temp. alvo (75–87 °C), curvas CPU/GPU de 8 pontos; snapshot/rollback e pausa do tuning do `asusd`.
- **Notebook FX507VV:** abas Configuração do sistema (P/E-cores, touchpad, tecla AC, suspensão assistida, sincronização de energia, 60 Hz no Eco), Memória, Desempenho da GPU (Ultimate/Standard/Eco/Otimizado via MUX próprio/cardwire; sem Panel Overdrive), Iluminação (RGB sysfs), Áudio (Easy Effects), Monitor de recursos.
- **Bateria:** capacidade/status/fonte, economia da RTX, política Otimizado/Eco, Eco ao iniciar, “Aplicar agora”; **sem** limite de carga/oneshot.
- **GameVisual/Tela e brilho:** LUTs/ICC/KMS próprios, brilho por modo; não é asusctl.
- **Sistema:** modelo/BIOS/driver, wake check, avançado com `asusd: active` etc.; logs/selftest.
- **Jogos/Otimizado:** detector sob demanda, auto-MUX por jogo, política AC↔bateria (extensões próprias).
- **Aparência, Atualizações:** próprias.

### 2.6 Lacunas do v0.4 frente ao `asusctl` (priorizadas)

1. **Limite de carga + carga única** — ausente no backend/UI do v0.4 (UI pronta na branch `ui-asusctl` `0ab18de`); implementar helper + status.
2. **Panel Overdrive** — ausente no backend/UI do v0.4 (card pronto na branch `ui-asusctl`); implementar helper + status; é o de menor risco.
3. **Estado de `pending_reboot`/fila GPU do `asusd`** — ausente; ler sysfs `pending_reboot` e/ou `QueuedGpuValue` para avisar antes de MUX ao vivo/Eco; não escrever atributos de GPU.
4. **Coordenação com `asusd`/PPD** — status lê `asusd`/PPD, mas não alerta quando `rog-control-center`/`asusctl` externo alterou perfil/curva/limite; considerar aviso e re-leitura sob demanda.
5. **Aura/RGB** — dono duplo; migração para D-Bus Aura (fase posterior), validando bit de save no EC/BIOS e suporte a `pulse/rainbow` vs. `strobe` (não suportado pelo Aura do FX507VV).
6. **Capacidades/versão** — `asusctl info --show-supported` e `Platform.Version` não aparecem no status/UI; expor para diagnóstico e feature detection.
7. **Opcional:** saúde/ciclos da bateria e detalhes de AC/bateria já disponíveis na página Battery do `rog-control-center`; não é pré-requisito do contrato.

---

## 3. Fronteira de arquitetura

### 3.1 Desenho alvo (separação de donos)

```text
UI Flatpak/Qt6 (TUF Control)
   │  D-Bus de sessão org.asustuf.Control (somente JSON do asustufd)
   ▼
asustufd (sessão, usuário)  ── lê sysfs/D-Bus/UPower/PPD, cacheia capacidades
   │  pkexec / helper (asustuf-helper; JSON; root só para escrita)
   ▼
asustuf-helper
   ├─(backend estável)──► asusctl CLI / D-Bus xyz.ljones.Asusd (asusd/systemd)
   │                         perfis, fan curves, PPT/nv_*/panel_overdrive,
   │                         battery limit/oneshot, Aura (fase 3)
   │                         [D-Bus de sistema; asusd é dono de /etc/asusd/*.ron]
   ├─(fallback controlado)► sysfs direto somente se asusd ausente:
   │                         /sys/class/power_supply/BAT*/charge_control_end_threshold
   │                         /sys/class/firmware-attributes/asus-armoury/attributes/panel_overdrive
   └─(extensões próprias)─► MUX ao vivo (asustufmux.ko/mux_switch), cardwire/Eco,
                            GameVisual KMS/ICC, política AC/bateria, áudio/Easy Effects,
                            detector de jogos, brilho por modo, 60 Hz, P/C cores
```

**Regra de ouro:** um único dono por subsistema. Para o que o `asusd` gerencia, o TUF Control **pede** via `asusctl`/D-Bus e **lê de volta**; não mantém uma segunda cópia como verdade nem escreve no mesmo sysfs por fora.

### 3.2 O que vai para cada lado

| Domínio | Dono recomendado | Interface | Observações |
|---|---|---|---|
| Perfis Quiet/Balanced/Performance, EPP | `asusd` (com coordenação do helper/PPD) | `asusctl profile ...` / `Platform` | Não introduzir terceiro escritor; `eco enable` já desliga troca automática do `asusd`; `policy` não escreve PPD. |
| Curvas de ventoinha e tuning/PPT/nv_* | `asusd` via `asusctl`, orquestrado pelo helper no Modo manual | `FanCurves`, `AsusArmoury` | Tuning precisa estar ativo para escrita PPT; snapshot/rollback do helper; guarda D3cold para `nv_temp_target` e `platform_profile`. |
| `panel_overdrive` | `asusd` (imediato, persistido) | `asusctl armoury get/set panel_overdrive` / D-Bus | Sem reboot, não acorda D3cold; fallback sysfs se `asusd` ausente. |
| Bateria: limite/carga única | `asusd` | `Platform.ChargeControlEndThreshold`/`OneShotFullCharge` / `asusctl battery` | Fallback sysfs só para `limit` sem `asusd`; `oneshot` exige `asusd`. |
| Aura/RGB do teclado | `asusd` (fase 3) ou sysfs exclusivo (v0.4) | `xyz.ljones.Aura` vs `kbd_rgb_mode`/`kbd_rgb_state` | Nunca os dois ao mesmo tempo; validar bit de save/EC. |
| MUX ao vivo, Ultimate/Standard/Eco/Otimizado | **TUF Control** (`asustufmux.ko` + `mux_switch` + `cardwire`) | helper `gpu-mode`, `mux`, `cardwire` | **Nunca** usar `dgpu_disable`/`gpu_mux_mode` do `asusd`; separado e experimental. |
| MUX firmware/reboot (`gpu_mux_mode`/`dgpu_disable`) | `asusd`/`asus-shutdown` (se usuário usar `rog-control-center`) | D-Bus `AsusArmoury` | TUF Control só lê `QueuedGpuValue`/`pending_reboot` para alertar; não escreve. |
| GameVisual, áudio/Easy Effects, brilho, 60 Hz, P/C cores, jogos, política AC/bateria | **TUF Control** | daemon/helper próprios | Pontos de contato: `platform_profile`/EPP, `nvidia-powerd`, ordem de boot/cardwire, GameVisual x KWin, áudio x PipeWire/Easy Effects. |
| AniMe, Slash, SCSI, XG Mobile, ScreenPad | N/A no FX507VV | — | Não expor; `asusctl` não tem objetos no FX507VV. |

### 3.3 Riscos de conflito e mitigação

1. **Dupla escrita sysfs (`asus-armoury`, `platform_profile`, `kbd_rgb_mode`, `charge_control_end_threshold`).**  
   O `asusd` observa sysfs (inotify) e reage; por exemplo, escrever `platform_profile` direto com `asusd` ativo ainda dispara o perfil completo/tuning (wake D3cold), e `asuftuf-helper`/UI lendo o legado `asus-nb-wmi` veem valores divergentes.  
   **Mitigação:** helper usa `asusctl`/D-Bus quando `asusd` está ativo; fallback sysfs só após checar que `asusd` está inativo/ausente e apenas para `charge_control_end_threshold` e `panel_overdrive`; nunca ler o legado como verdade; readback sempre.

2. **Tuning do `asusd` sobrescrevendo/derrubando escritas.**  
   PPT exige `profile tuning=true` (e curva CPU ativa no kernel); `asusd` reaplica `ac/dc_profile_tunings` ao trocar perfil/AC e reaplica curvas após escrever `platform_profile`; ao recarregar `asusd.ron` restaura `panel_overdrive` e limites. O estado local tem `profile tuning: false` e `dc_profile_tunings.Quiet.enabled=true` com `NvTempTarget=85`; se `eco enable` não tiver desligado esse tuning, uma troca para Quiet pode escrever `nv_temp_target` em D3cold.  
   **Mitigação:** manter o workflow do helper (tuning true → escrever → tuning false) e o snapshot/rollback; preservar o patch `eco enable` em `asusd.ron` com backup/restauração; não fazer escrita direta concorrente; considerar bloquear/adiar troca de perfil em D3cold (já existente em `asus_profile_set`).

3. **Reboot pendente / fila GPU do `asusd`.**  
   `gpu_mux_mode`/`dgpu_disable` ficam em `queued_gpu` no `asusd` e só são gravados pelo `asus-shutdown` no desligamento; `pending_reboot` no sysfs não é exposto por CLI/D-Bus. Se o usuário usar `rog-control-center` para Ultimate/Integrated e depois o TUF Control fizer MUX ao vivo/Eco no mesmo boot, há conflito de topologia (tela/reconhecimento de conectores) e risco de reboot hang (issues #318/#399/#408).  
   **Mitigação:** antes de `gpu-mode set`/`auto-mux`/Eco, ler `pending_reboot` e `QueuedGpuValue` de `dgpu_disable`/`gpu_mux_mode` (D-Bus/Properties.Get ou introspecção); se houver pendência, mostrar aviso e bloquear a troca ao vivo até reboot; nunca escrever esses atributos no backend estável.

4. **Polkit/helper e privilégio.**  
   A UI e o Flatpak só falam `org.asustuf.Control`; `asustuf-helper` é chamado por `pkexec` (na v0.4 a regra polkit libera o helper instalado para o grupo `wheel` sem senha; a v0.6 introduz `asustuf-admin`/sessão autenticada e allowlist). O `backend.runHelper` da v0.4 usa `pkexec` até para leitura (`battery info`/`panel-overdrive status` na branch UI), o que gera processos repetidos se chamado em polling.  
   **Mitigação:** manter `asustuf-helper` com JSON em stdout e `ok:false`/exit 1 em erro; comandos de leitura funcionam sem root (quando chamados direto) e também via pkexec; mover a leitura de status para o `asustufd` (GetStatus/cache) e reservar o helper para escritas; se o código for portado para a v0.6, incluir os novos comandos na allowlist/`asustuf-admin` apenas para escrita e com validação de argumentos.

5. **Ausência/queda do `asusd`.**  
   Sem `asusd`, `asusctl` falha; `oneshot` não tem restauração confiável; `panel_overdrive` e limite podem ser escritos direto no sysfs, mas sem persistência/reaplicação e com risco de conflito se o `asusd` voltar com outro valor em `asusd.ron`. Perfis/curvas/PPT/Aura não devem ser escritos direto em fallback.  
   **Mitigação:** detectar dono D-Bus (`xyz.ljones.Asusd`) e `systemctl is-active asusd`; matriz de fallback da seção 4.1; devolver `supported:false` com motivo em vez de chutar; não chamar fallback sysfs quando `asusd` está ativo mas a chamada `asusctl` falhou.

6. **PPD × `asusd` × `helper` em `platform_profile`/EPP.**  
   PPD está ativo nesta máquina; `asusd` tem troca automática AC↔bateria e EPP ligados por padrão; o TUF Control tem política própria (`policy`/Otimizado) que evita PPD, mas o helper ainda chama `asusctl profile set` no modo manual/troca de perfil. Escritas diretas em `platform_profile` com `asusd` ativo não evitam o tuning do `asusd`.  
   **Mitigação:** manter a política e o patch `eco` como estão; não adicionar escrita PPD; em D3cold, não escrever `platform_profile` (wake ~22 s) e adiar; considerar exibir estado `ppd_profile`/`platform_profile`/`epp` e divergências.

7. **D3cold / NVRM asserts.**  
   `platform_profile` e `nv_temp_target` em D3cold acordam a dGPU ~22 s e podem gerar `NVRM nvAssert PlatformRequestHandler/PshareStatus`; `ppt_*` podem retornar `EBUSY` sem curva ativa; `panel_overdrive` e `cardwire` não acordam.  
   **Mitigação:** guardas existentes (`asus_profile_set`/política) devem cobrir também qualquer novo comando; `battery`/`panel-overdrive` não tocam `platform_profile`/`nv_temp_target`; validar ausência de NVRM assert em teste de hardware.

8. **Dono duplo de RGB/Aura e gravação no EC/BIOS.**  
   O `asusd` restaura `/etc/asusd/aura_tuf.ron` e pode gravar `kbd_rgb_state`/`kbd_rgb_mode` com bit de save no EC (upstream main corrigiu o estado `shutdown` no TUF depois da 6.5.0; a nota do commit afirma que a escrita carrega bit de save e sobrescreve estado não volátil do EC). O TUF Control v0.4 grava `cmd=0` em runtime por sysfs, mas mantém estado próprio em JSON sem readback; os dois podem se sobrescrever no boot, suspensão e troca de perfil.  
   **Mitigação:** na fase atual, não ligar os dois escritores ao mesmo tempo; na migração, escolher Aura D-Bus como dono estável e deixar sysfs direto só como fallback sem `asusd`; testar o efeito do bit de save/desgaste e mapear `strobe` (não suportado pelo Aura do FX507VV) para ocultar/fallback; nunca passar `cmd=1` no fluxo comum.

9. **`rog-control-center` concorrente e atalho da tecla AC.**  
   O `rog-control-center` está rodando na sessão (PID de usuário) e tem controles sobrepostos (GPU mode, limite de carga, Panel Overdrive, fan curves, Aura). Ele ocupa `Launch (3)`/Tecla AC (o card do TUF Control já detecta e não troca automaticamente). Alterações feitas nele não notificam o TUF Control em tempo real; o TUF Control deve reler o estado após ações e ao abrir cada página.  
   **Mitigação:** aceitar que o estado é do `asusd` (readback); não matar/desabilitar o `rog-control-center` sem consentimento; mostrar aviso quando o processo estiver ativo ou quando o perfil/limite divergir do esperado; manter política de não roubar a tecla AC.

10. **Evolução/instabilidade da API.**  
    O `main` está 48 commits à frente da 6.5.0 (sem release novo em 30/12/2026); não há XML versionado formal; caminhos/objetos como `/xyz/ljones/aura/tuf` variam por modelo; `dgpu_power_state` já quebra por nome.  
    **Mitigação:** fixar mínimo `asusd >= 6.5.0`, detectar capacidades por introspecção/propriedades/arquivos em vez de modelo/versão apenas; tolerar falhas de objeto ausente; usar D-Bus ou parsing robusto com fallback e testes contra a versão instalada.

---

## 4. Plano de integração em fases e contrato do helper

### 4.1 Detecção de capacidades e matriz de fallback

**Checagens (somente leitura, baratas, cacheáveis no `asustufd`):**
- **`asusd` ativo/versão:** dono do nome D-Bus `xyz.ljones.Asusd` (system bus) e/ou `systemctl is-active asusd.service`; versão via propriedade `xyz.ljones.Platform.Version` (observado `"6.5.0"`) ou `asusctl info` (primeira linha `asusctl v6.5.0`). Requerer `>= 6.5.0`.
- **Bateria:** localizar `BAT*` com `type=Battery` em `/sys/class/power_supply`; se `asusd` ativo, verificar `SupportedProperties` (inclui `ChargeControlEndThreshold`) **e** leitura bem-sucedida de `Platform.ChargeControlEndThreshold` (u8) **e** presença de `charge_control_end_threshold`; usar faixa fixa validada pelo `asusd` (`20..100`). Se `asusd` inativo: só suportado se `charge_control_end_threshold` existir/for legível; `min=20`, `max=100` (validar escrita/leitura no sysfs; não testar escrita em detecção). `charge_mode` **não** entra na detecção.
- **Panel Overdrive:** com `asusd` ativo, procurar atributo `panel_overdrive`/`Name=PanelOverdrive` entre os objetos `xyz.ljones.AsusArmoury` (ou `asusctl armoury get panel_overdrive` com sucesso e `possible_values` contendo 0 e 1). Com `asusd` inativo, verificar `/sys/class/firmware-attributes/asus-armoury/attributes/panel_overdrive/current_value` e `possible_values` (`0;1`). Não usar `/sys/devices/platform/asus-nb-wmi/panel_od` como fonte primária.
- **Pendência de reboot/fila GPU:** ler `/sys/class/firmware-attributes/asus-armoury/attributes/pending_reboot` (0/1) e, se `asusd` ativo, `QueuedGpuValue` dos objetos `dgpu_disable` e `gpu_mux_mode` (`-1` = sem fila). Expor no status do daemon para avisos (não bloquear Battery/Panel, bloquear MUX ao vivo).
- **Sem inferência por nome comercial:** o mapa multi-modelo (`v0.6:docs/pesquisa-multimodelo`) mostra variação por SKU; mesmo no escopo atual FX507VV, ler capacidades reais.

**Matriz de fallback seguro:**

| Estado | `battery` | `panel-overdrive` | Perfis/fan/PPT/Aura |
|---|---|---|---|
| `asusd` ativo, capacidade presente | `asusctl`/D-Bus (preferido) | `asusctl`/D-Bus; imediato e persistido | `asusctl`/D-Bus |
| `asusd` ativo, capacidade ausente | `ok:true, supported:false` (motivo) | `ok:true, supported:false` (motivo) | `supported:false` |
| `asusd` ativo, chamada falha | `ok:false` com stderr/erro; **não** cair para sysfs | `ok:false`; **não** cair para sysfs | `ok:false` |
| `asusd` inativo/ausente, sysfs presente | `limit`: sysfs direto com readback e `warning` de não persistência; `oneshot`: `supported:false`/`ok:false` | sysfs direto `current_value` com readback e aviso; `source:"sysfs"` | não escrever; `supported:false`/`ok:false` |
| `asusd` inativo, sysfs ausente | `supported:false` | `supported:false` | `supported:false` |
| Corrida (asusd sobe/desce entre detectar e escrever) | reler dono/estado e readback; preferir retornar erro a fallback cego | idem | idem |

### 4.2 Contrato de comandos do helper (JSON)

Convenções alinhadas ao helper/UI existentes (`ui/backend.cpp`, `Main.qml` da branch `ui-asusctl` `0ab18de`, `packaging/50-asustuf-helper.rules`):
- Invocação: `asustuf-helper [--root DIR] battery info|limit <20..100>|oneshot [pct]` e `asustuf-helper [--root DIR] panel-overdrive status|set 0|1|true|false`.
- Saída: **um único objeto JSON** em stdout; exit `0` se `ok:true`, exit `1` se `ok:false` (o `backend.runHelper` devolve o JSON mesmo em exit 1); erros de validação/uso em JSON, nunca texto solto.
- `info`/`status`: funciona sem root; `limit`, `oneshot` e `set`: exigem root (`need_root`), via pkexec/regra polkit (v0.4) ou `asustuf-admin` (se portado para v0.6).
- Validação de argumentos estrita (inteiro 20–100, booleanos 0/1/true/false), sem shell/argumentos arbitrários; escrita sempre seguida de readback; idempotente quando o valor já é o alvo.
- **Campos obrigatórios para a UI da branch `ui-asusctl`:** `battery info` → `ok`, `supported`, `min`, `max`, `limit`; `panel-overdrive status` → `ok`, `supported`, `enabled`; `panel-overdrive set` → `ok`, `enabled`.

#### `battery info`

```json
{
  "ok": true,
  "supported": true,
  "min": 20,
  "max": 100,
  "limit": 85,
  "base_limit": 85,
  "effective_limit": 85,
  "oneshot_active": false,
  "capacity": 85,
  "status": "Not charging",
  "on_ac": true,
  "battery": "BAT0",
  "source": "asusd",
  "asusd": "active",
  "error": ""
}
```

- `limit` = **limite configurado/persistido** (o que o slider edita e o que será restaurado); `effective_limit` = valor atual em `charge_control_end_threshold` (`100` durante carga única); `base_limit` = mesmo valor de `limit` (mantido por clareza). Se `asusd` ativo e `charge_control_end_threshold == 100` com `base_charge_control_end_threshold > 0` em `asusd.ron`, retornar `limit=base`, `effective_limit=100`, `oneshot_active=true`. Se `asusd` inativo: `source:"sysfs"`, `asusd:"inactive"`, `limit=effective_limit=<sysfs>`, `base_limit:null`, `oneshot_active:false`, `warning:"asusd ausente; valor lido direto do sysfs"`.
- Capacidade ausente (sem `asusd` e sem arquivo, ou `asusd` ativo sem `ChargeControlEndThreshold`/arquivo): `{"ok": true, "supported": false, "min": null, "max": null, "limit": null, "reason": "charge_control_end_threshold ausente"}`. Erro de leitura: `{"ok": false, "supported": false, "error": "..."}`.
- Campos extras (`capacity`, `status`, `on_ac`, `battery`) são informativos e podem ser omitidos/`null` se indisponíveis; não quebrar os obrigatórios.

#### `battery limit <20..100>`

```json
{
  "ok": true,
  "supported": true,
  "action": "limit",
  "min": 20,
  "max": 100,
  "requested": 80,
  "limit": 80,
  "base_limit": 80,
  "effective_limit": 80,
  "oneshot_active": false,
  "previous_limit": 85,
  "changed": true,
  "verified": true,
  "source": "asusd",
  "asusd": "active",
  "warning": ""
}
```

- Preferir `asusctl battery limit <N>` (ou D-Bus `Platform.ChargeControlEndThreshold = N`); readback por `asusctl battery info`/sysfs/PowerSupply; falha → `{"ok": false, "error": "...", "stderr": "...", "requested": ...}` sem fallback se `asusd` ativo.
- Fora da faixa: não escrever; `{"ok": false, "error": "limite fora da faixa 20..100", "requested": 19, "min": 20, "max": 100}`.
- Fallback sysfs (somente `asusd` inativo e arquivo presente): gravar `charge_control_end_threshold`, ler de volta e retornar `source:"sysfs"`, `asusd:"inactive"`, `warning:"asusd ausente: aplicado direto no sysfs, sem persistência/restauração"`. Esse caminho também encerra um eventual estado de carga única do `asusd`? Não há como garantir sem `asusd`; informar `oneshot_active:null`.

#### `battery oneshot [pct]`

```json
{
  "ok": true,
  "supported": true,
  "action": "oneshot",
  "target": 100,
  "min": 20,
  "max": 100,
  "limit": 85,
  "base_limit": 85,
  "effective_limit": 100,
  "oneshot_active": true,
  "requested": 100,
  "verified": true,
  "restore_on": ["unplug_ac", "shutdown"],
  "source": "asusd",
  "asusd": "active",
  "warning": ""
}
```

- **Semântica do contrato:** `pct` opcional é o alvo da carga única (padrão `100`), e o limite configurado (`base_limit`) é preservado. Na fase 1, aceitar apenas `pct` ausente ou `100`; para `20..99` responder `{"ok": false, "error": "carga única com alvo diferente de 100% não é suportada pelo asusd 6.5.0", "requested": 90, "supported_targets": [100]}` (o CLI do `asusd` não faz alvo arbitrário sem alterar o limite-base).
- **Implementação obrigatória:** chamar `asusctl battery oneshot` **sem argumento** (ou método D-Bus `OneShotFullCharge`) quando o alvo for 100/ausente. **Nunca** repassar `100` como argumento para `asusctl battery oneshot 100`, pois isso grava o base como 100 e deixa de restaurar o limite anterior (ver §2.3). Readback: `effective_limit=100`, `limit/base_limit` = limite anterior (ex.: 85), `oneshot_active=true`.
- Com `asusd` ausente: `{"ok": false, "supported": false, "error": "carga única requer asusd ativo (restauração depende do asusd)"}`; não gravar 100 direto no sysfs.
- Alvo fora de 20–100: erro de validação sem escrita.

#### `panel-overdrive status`

```json
{
  "ok": true,
  "supported": true,
  "attr": "panel_overdrive",
  "value": 1,
  "enabled": true,
  "source": "asusd",
  "asusd": "active",
  "reboot_required": false,
  "pending_reboot": false,
  "error": ""
}
```

- `value` é inteiro `0|1`; `enabled` booleano (`value == 1`). `pending_reboot` é informativo (lido do sysfs; não bloqueia overdrive). `source` é `"asusd"` ou `"sysfs"`.
- Sem atributo (ausente no D-Bus/CLI e no sysfs): `{"ok": true, "supported": false, "value": null, "enabled": null, "reason": "atributo panel_overdrive ausente"}`. Erro de leitura: `{"ok": false, "supported": false, "error": "..."}`.

#### `panel-overdrive set 0|1|true|false`

```json
{
  "ok": true,
  "supported": true,
  "action": "set",
  "attr": "panel_overdrive",
  "requested": false,
  "value": 0,
  "enabled": false,
  "previous": 1,
  "changed": true,
  "verified": true,
  "source": "asusd",
  "asusd": "active",
  "reboot_required": false,
  "pending_reboot": false,
  "warning": ""
}
```

- Aceitar exatamente `0`, `1`, `true`, `false` (rejeitar outros com `ok:false` e `error`). Normalizar `requested: false`, `value: 0`, `enabled: false`.
- Preferir `asusctl armoury set panel_overdrive 0|1` (ou `CurrentValue` via D-Bus) com `asusd` ativo; é `Immediate`, não entra em `QueuedGpuValue`, não exige reboot, não acorda D3cold e é persistido em `asusd.ron` (readback obrigatório). Se o valor já for o alvo, retornar `ok:true, changed:false` sem escrita.
- Fallback sysfs somente se `asusd` inativo e `panel_overdrive/current_value` existir (não usar `panel_od` legado); `source:"sysfs"`, `warning:"asusd ausente: aplicado direto no sysfs, sem persistência"`. Nunca usar fallback se `asusd` ativo e o comando falhou.

### 4.3 Fases de implementação

| Fase | Objetivo/entregáveis | Dependências/riscos | Critério de saída |
|---|---|---|---|
| **F0 — Base de leitura e capacidades** | Este documento; no `asustufd` expor leitura cacheada de capacidades (`asusd` ativo/versão, `battery` limite/efetivo/oneshot, `panel_overdrive`, `pending_reboot`/`QueuedGpuValue`), sem escrita; UI pode exibir somente leitura/indisponível. | Nenhuma escrita; não chamar `pkexec` em polling; usar sysfs/D-Bus read-only. | `GetStatus`/diagnóstico mostram os campos; testes com asusd ativo e simulado ausente; nenhuma regressão no modo somente leitura. |
| **F1 — Bateria + Panel Overdrive (backend estável)** | Implementar no `asustuf-helper` os comandos/JSON da §4.2 (`battery info/limit/oneshot`, `panel-overdrive status/set`); preferir `asusctl`/D-Bus; fallback sysfs controlado; readback; validação 20–100; corrigir a chamada de `oneshot` (sem arg para 100); integrar com a UI da branch `ui-asusctl` (`0ab18de`). | Baixo/médio: escrita de limite altera comportamento de carga; `oneshot` tem quirk de base; `panel_overdrive` mexe no painel (visual). Testar em hardware com autorização/supervisão; não testar escrita nesta fase de mapeamento. | Testes unitários/mocks para JSON, validação, fallback e asusd ausente; teste real de `limit` com readback e restauração; `oneshot` restaura base ao desconectar/shutdown; `panel_overdrive` alterna e persiste no `asusd.ron` sem reboot/D3cold; UI lê `supported/min/max/limit/enabled` corretamente. |
| **F2 — Consolidação de perfis/curvas/armoury no `asusd`** | Trocar leituras diretas de sysfs (`asus_attrs`, `manual_current_attrs`, status) por D-Bus/`asusctl` onde houver `asusd`; expor versão/capacidades; reforçar coordenação do Modo manual (tuning/snapshot/rollback), detecção de divergência com `asusctl` externo/`rog-control-center`; bloquear MUX ao vivo se `pending_reboot`/`QueuedGpuValue`; manter PPD/`eco` como estão. | Médio: `asusd` reaplica tuning/curvas; D3cold/PPT/EBUSY; leitura de `CurrentValue` de PPT pode refletir config vs. hardware; não criar segundo escritor. | Nenhum valor divergente entre UI e `asusctl`; modo manual continua com rollback; guardas D3cold e reboot testadas; status mostra pendência de reboot; nenhum write direto em `arquivo` do `asusd` fora do `eco` marcado. |
| **F3 — Aura/RGB com dono único** | Avaliar migração da aba Iluminação para `xyz.ljones.Aura` (`/xyz/ljones/aura/tuf`): modos suportados (Static/Breathe/RainbowCycle/RainbowWave/Pulse), cor, velocidade, brilho, power states; mapear `strobe` (ocultar ou manter como fallback explícito); validar bit de save no EC/BIOS e efeito de `cmd=1`; desativar escrita sysfs quando `asusd` for dono; fallback sysfs somente sem `asusd`. | Médio/alto: risco de gravação não volátil no EC, bug de shutdown da 6.5.0 (corrigido no main), perda de modos/estado se migração incompleta; concorrência com `rog-control-center`. | Um único escritor ativo; estado lido de volta do `asusd`/`aura_tuf.ron`; teste em hardware de modos/boot/suspend/shutdown; fallback testado com `asusd` parado; documentação de desgaste/restauração. |
| **F4 — Endurecimento e operação** | Alertas de conflito (`rog-control-center` ativo, fila GPU, divergência de perfil/limite), testes de integração com `asusctl` real e cenários de erro/timeout, revisão de allowlist/polkit (incluindo compatibilidade com v0.6), telemetria de falhas (sem segredos), documentação de suporte/rollback. | Baixo; mudanças de privilégio exigem revisão de segurança; não expandir Flatpak para falar `asusd` direto. | Matriz de riscos coberta por testes/roteiros; UI nunca fica com estado falso se `asusctl` falhar; logs diagnósticos; sem regressões de polkit/sandbox. |

**Ordem recomendada de execução:** F0 (já parcialmente contemplada por este mapa) → F1 (ganho imediato e baixo risco: bateria e overdrive) → F2 → F3 → F4. O MUX ao vivo permanece no fluxo próprio/experimental em todas as fases.

---

## 5. Referências consultadas e lacunas

### 5.1 Locais (somente leitura, 30/12/2026)

- Comandos: `asusctl --help`, `asusctl info --show-supported`, `asusctl profile list/get/tuning`, `asusctl armoury list/get <attr>`, `asusctl battery info`, `asusctl fan-curve --get-enabled/--mod-profile`, `asusctl leds get`; `busctl --system tree/introspect/get-property` em `xyz.ljones.Asusd`; `systemctl status/cat asusd asus-shutdown`; `upower -i .../battery_BAT0`; leitura de `/sys/class/firmware-attributes/asus-armoury/attributes/*` (incl. `pending_reboot`), `/sys/devices/platform/asus-nb-wmi/*` (legado), `/sys/class/power_supply/BAT0/*`, `/sys/class/leds/asus::kbd_backlight/*`, `/sys/class/backlight/nvidia_wmi_ec_backlight/*`, `/sys/firmware/acpi/platform_profile*`, `/sys/devices/system/cpu/cpu0/cpufreq/energy_performance_preference`.
- Configs: `/etc/asusd/asusd.ron`, `/etc/asusd/fan_curves.ron`, `/etc/asusd/aura_tuf.ron`, `/usr/share/asusd/aura_support.ron`, `/usr/share/dbus-1/system.d/asusd.conf`, `/usr/lib/systemd/system/asusd.service`, `/usr/lib/systemd/system/asus-shutdown.service`.
- Repositório: `README.md`, `docs/pesquisa-recursos-asus.md`, `docs/pendencias-tecnicas.md`, `docs/checklist-implementacao.md`, `docs/software.md`, `docs/eco-boot.md`, `docs/final-hardware-test.md`, `docs/quiet-wake-test.md`, branch `ui-asusctl` commit `0ab18de` (“UI: limite de carga da bateria e overdrive do painel”), e documentos em `v0.6:docs/pesquisa-multimodelo/{README.md,tuf-2021+.md,rog-2021+.md}` (pesquisa multi-modelo TUF/ROG 2021+, 30/12/2026).

### 5.2 Upstream `OpenGamingCollective/asusctl` (acessado em 30/12/2026)

- Repositório e metadados: <https://github.com/OpenGamingCollective/asusctl> (MPL-2.0, default `main`, HEAD `32dea9ab01b43c1c050ccd3d2354e67696b8590c`, 19/12/2026); release/tag `6.5.0` (`ec09e762`, 13/09/2026) e `Cargo.toml` (Slint 1.17, Rust edition 2024, workspace `asusctl`/`asusd`/`asus-shutdown`/`asusd-user`/`rog-control-center`/`rog-platform`/`rog-dbus`/etc.).
- Documentação: `README.md`, `MANUAL.md`, `docs/usage/asusctl.md`, `docs/faq/gpu-switching.md`, `GPU_MODE_SWITCHING_SUMMARY.md`.
- Código-fonte (tag `6.5.0` e `main`): `rog-platform/src/asus_armoury.rs`, `rog-platform/src/power.rs`, `rog-platform/src/platform.rs`, `rog-platform/src/cpu.rs`; `asusd/src/asus_armoury.rs`, `asusd/src/ctrl_platform.rs`, `asusd/src/config.rs`, `asusd/src/daemon.rs`; `asusctl/src/main.rs`, `asusctl/src/cli_opts.rs`; `asus-shutdown/src/main.rs`; `rog-control-center/Cargo.toml`, `rog-control-center/src/ui/setup_gpu.rs`, `rog-control-center/src/ui/setup_system.rs`, `rog-control-center/ui/pages/battery.slint`, `system.slint`; `rog-dbus/src/asus_armoury.rs`, `zbus_platform.rs`, `zbus_aura.rs`, `zbus_fan_curves.rs`.
- Referências de apoio (kernel/Arch Wiki): `Documentation/ABI/testing/sysfs-platform-asus-wmi` (valores de `charge_mode`: 1 barrel, 2 USB-C, 3 ambos), Wiki Arch “ASUS Linux” / “Asusctl” / rascunho `User:Voidvore/ASUS Linux Draft` (tabela de atributos `asus-armoury`, `pending_reboot`, `charge_mode` como tipo de porta), LKML/patch v8/v9 de `asus-armoury` e `kernelthread.org` sobre PPT exigindo fan curve ativa (`EBUSY` sem curva).

### 5.3 Lacunas e pontos a validar em hardware (não executados aqui)

- **Sem escritas nesta coleta:** o comportamento de `battery limit/oneshot`, `panel_overdrive set`, `aura effect`, `profile set` e `armoury set` vem do código upstream 6.5.0, documentação e testes anteriores do projeto; falta validação de campo controlada.
- **`oneshot`:** validar restauração do limite-base ao desconectar o AC e ao desligar; testar cenário de reinício com AC conectado, queda/crash do `asusd` e `reload` (o reload aplica `charge_control_end_threshold`, não `base`); confirmar o valor inicial `base_charge_control_end_threshold: 0` no `asusd.ron` desta máquina e o comportamento do primeiro `oneshot`.
- **Panel Overdrive:** confirmar no painel 2560×1440 165 Hz o efeito real de `0`/`1`, persistência após reboot/`asusd` restart e ausência de wake de D3cold/assert (teste quiet-wake já indicou que não acorda).
- **Aura/RGB:** validar no FX507VV o bit de save no EC/BIOS e a correção de `shutdown` do upstream main (6.5.0 tinha bug); comparar estado sysfs vs. `aura_tuf.ron`; definir o que fazer com `strobe` (não listado entre os 5 modos Aura do FX507VV).
- **D3cold/PPT/nv_*:** reverificar `nv_dynamic_boost` (`EINVAL`/`max=0` em contexto anterior vs. faixa 5..25 atual) e `ppt_*` (`EBUSY` sem curva ativa); garantir que novas rotinas de bateria/overdrive não acordem a dGPU.
- **`dgpu_power_state`/`pending_reboot`:** confirmar se versões futuras do `asusctl` passam a mapear `dgpu_power_state` e expor `pending_reboot`; por ora, ler sysfs PCI e `pending_reboot` diretamente.
- **`asusd` ausente:** cenário não testado parando o serviço (seria necessário ambiente controlado); a matriz de fallback precisa de teste com mock/serviço parado.
- **Concorrência:** `rog-control-center` estava rodando na sessão; não foi testado alterar limite/overdrive/perfil nele e observar a reação do TUF Control. Também não foi lido `/var/lib/asustuf/manual-mode.json` (pode conter estado de modo manual ativo; `profile tuning: false` observado pode estar relacionado).
- **UPower:** divergência 80% (UPower) vs. 85% (sysfs/asusd) não explicada; não usar UPower para limite.
- **Escopo multi-modelo:** fora do FX507VV, o mapa v0.6 indica que atributos como `charge_mode`, `panel_overdrive`, limite de carga, MUX e Aura variam por SKU; qualquer generalização exige gates de capacidade por leitura (não assumir).
