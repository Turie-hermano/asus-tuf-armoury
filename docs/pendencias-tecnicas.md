# Pendências técnicas — ASUS TUF FX507VV (`asus-tuf-armoury`)

Data da análise: 2026-12-28 (horários em `-03:00`).
Escopo: análise somente leitura dos runs de hardware já gravados em
`/var/log/asustuf-lab/` e `/var/log/asus-tuf-mux/`, do `journalctl` dos boots
disponíveis (`-1` = `6afcc1fa…`, `0` = `ee5fc261…`) e do código atual do
repositório. Nenhum arquivo existente foi alterado e nenhuma operação de
root/hardware foi executada nesta análise.

> Observação sobre o working tree: outros agentes estavam editando o repositório
> durante esta análise (ex.: `asustuf-helper.rs`, `Main.qml`, `software.md`).
> Números de linha abaixo são os observados no working tree no momento da
> leitura; os snippets indicam a função/trecho para não depender do número exato.

---

## Atualização pós-testes de MUX e suspensão (2026-12-29)

- **MUX ao vivo sem limite + Xid 13 mitigado:** `bin/asustuf-mux-stress --cycles 20`
  validou **20 ciclos/40 trocas** no mesmo boot com **0 `NVRM: Xid`** (KWin PID
  2060 preservado em todas, painel sempre válido, durações ~1,3–1,8 s). A trava
  de quantidade de trocas foi removida do driver (`a7fd2ad`); o estado
  `/run/asustuf-mux/live-switch.state` é só telemetria.
- **Escopo do Xid 31/154 corrigido (teste em uso real):** o bloqueio de
  suspensão após *qualquer* MUX ao vivo era amplo demais. Depois de 42 trocas no
  mesmo boot (20 ciclos + 1 ciclo normal via helper), painel de volta na iGPU,
  AC, `cardwired` Hybrid, KWin 2060 e apps abertos, `rtcwake -m no -s 30` +
  `systemctl suspend` (logind) **passou**: ~34 s, RTC IRQ +1, **0 Xid**, KWin/
  painel/brilho preservados. Evidência em
  `driver/data/linux/suspend-after-mux-20261229-024724.md`.
- **Guard de suspensão refinado:** `asustuf-mux-suspend-guard` bloqueia apenas
  (1) painel conectado na dGPU (cenário do 1º run noturno com Xid 31/154) ou
  (2) `NVRM: Xid`/UVM fatal no dmesg do boot (cenário do 2º run, que teve Xid 13
  antes do Xid 31/154). Não bloquear suspensão após ciclos saudáveis na iGPU.
  Permanece pendente validar o bloqueio real com painel no MUX dGPU e a
  instalação do hook pelo pacote.
- **Estética do Armoury recriado:** usuário reforçou que ainda não está
  suficientemente próxima do Armoury Crate; permanece pendência crítica de UI
  (ver `docs/verificacao-futura.md`).

## Atualização pós-teste direcionado do wake (2026-12-28 19:37)

- **Causa raiz confirmada** pelo `bin/asustuf-quiet-wake-test` (boot Eco, bateria,
  run `quiet-wake-20261228-192702`, **57 PASS / 3 FAIL / 0 SKIP**, limpeza OK;
  resultados arquivados em `results/20261228-192702-quiet-wake/`):
  - `cardwire` (helper early-return e `cardwire set integrated` direto) e baseline
    **não** acordam a dGPU;
  - **escrever `platform_profile` no sysfs/ACPI já acorda a dGPU em D3cold** por
    ~22 s, mesmo com o `asusd` parado (probe `platform_profile_direto_asusd_parado`:
    D0 em 2,07 s, 21,99 s fora de D3cold, 2 `NVRM nvAssert`);
  - `nv_temp_target` escrito diretamente também acorda e gera os 2 asserts;
    `panel_overdrive` não acorda; `ppt_pl1_spl`/`ppt_pl2_sppt` são rejeitados
    (`EBUSY`, exige fan curve ativa) e `nv_dynamic_boost` é inválido (`EINVAL`) neste modelo;
  - desabilitar `dc_profile_tunings.Quiet.enabled` (v1) e também esvaziar
    `armoury_settings` (v2) removeu **NVRM asserts e writes de atributos**
    (`attrs_delta={}`), mas a troca Balanced→Quiet **continua acordando ~21,7 s**
    porque a própria escrita de `platform_profile` é o gatilho ACPI/firmware.
  - Conclusão: o wake só é eliminado **não escrevendo `platform_profile` com a
    dGPU em D3cold**. No boot Eco em bateria o perfil já sobe `Quiet` (asusd/applied
    antes do D3cold); o helper agora faz early-return quando já está no alvo e a
    política **preserva D3cold** (skip `d3cold_preservado`) em vez de trocar o
    perfil; o `eco enable` desliga as trocas automáticas AC↔bateria do `asusd`,
    desabilita o tuning DC Quiet (`nv_temp_target`) e cria a unit
    `asustuf-eco-profile.service` que aplica Quiet/Performance no início do boot
    (dGPU ainda em D0).
- **Implementado em desenvolvimento:** patch opt-in do `asusd.ron` + unit
  `asustuf-eco-profile.service` gerenciados por `eco enable/disable`; helper
  `policy --execute` com guarda D3cold, ordem perfil→cardwire e `simulated`
  corrigido (`ac != actual_ac`); textos da UI atualizados; teste direcionado
  atualizado para separar escrita de `platform_profile` (limitação ACPI) de
  tuning/asserts e validar guarda/steady-state sem wake.
- **Pendência de validação:** rodar `eco enable` real + reboot e o teste
  direcionado/final atualizado para confirmar em hardware a unit de boot, o
  patch do `asusd.ron` e a guarda D3cold (self-tests e builds passam).

## Atualização pós-teste final (2026-12-28 19:05)

- O teste final guiado passou em **130 PASS / 1 FAIL / 4 SKIP** com limpeza OK; o único FAIL
  (`battery.d3cold_pos_politica`) era bug do próprio verificador `_wait_d3cold_stable`
  (comparava as duas últimas amostras em vez do início/fim da sequência contínua), corrigido
  com teste unitário — resultado funcional real: **131 PASS / 0 FAIL / 4 SKIP**. Resultados
  arquivados em `results/` e [resultados-finais.md](resultados-finais.md).
- **Mitigações curtas já aplicadas no helper:** `cardwire_set` faz early-return quando o
  serviço já está ativo no modo pedido com bloqueio/config coerentes; `asus_profile_set`
  faz early-return quando `platform_profile` já é o alvo; `simulated` do plano corrigido.
  Isso evita reaplicações redundantes (ex.: `policy auto` repetindo `Quiet`/cardwire).
- **O que continua pendente:** eliminar o wake transitório de ~24 s causado pelo tuning GPU
  do `asusd` ao aplicar `Quiet` (seção 4.3 opção A: isolar o atributo culpado e
  desabilitar/neutralizar o tuning GPU no perfil bateria/Eco); validar
  `eco enable/disable` e `policy auto enable/disable` reais como root; testar
  `makepkg`/DKMS em VM/chroot; fallback WMI; Xid 13 em ciclos repetidos e suspensão após
  MUX (política atual: 1 ciclo por boot / suspender antes do MUX ou em boot limpo).

## Resumo executivo

| ID | Prioridade | Pendência | Causa provável/confirmada | Ação imediata | Pode entrar no teste final? |
|---|---|---|---|---|---|
| 2 | **P0** | `NVRM Xid 31` + `Xid 154` (recuperação = OS Reboot) na entrada de suspensão após ciclos de MUX; depois `UVM fatal 0x60` | Falha do driver NVIDIA open 620.85.02 no caminho de suspensão (`nv_pm_notifier`/canal interno CE2) disparada/exposta após MUX ao vivo; não é cardwire nem `nvidia-powerd` | Bloquear suspensão após MUX ao vivo até reboot; abortar o lab imediatamente em `Xid 154`/UVM fatal; separar MUX e suspensão em boots distintos | **Não** testar suspensão após MUX (nem `--risky-dgpu-suspend`). Só testar suspensão em boot limpo, sem MUX anterior |
| 1 | **P0/P1** | `NVRM Xid 13` no `kwin_wayland` (`Shader Program Header 18`) no hotplug dGPU dos ciclos 2 e 3 | Exceção gráfica no contexto GL do KWin ao (re)criar/ativar a saída eDP-2 na NVIDIA ~0,46–0,58 s após o pós-RM, dentro da janela de re-probe udev/KWin; KWin recupera o contexto, saída e GameVisual seguem OK | Não fazer >1 ida/volta de MUX por boot até correção; testar patch do script (udev único após `connected` + settle); descartar corrida/stale GL context e `nvidia-drm.fbdev` | Só **1 ciclo** iGPU→dGPU→iGPU por boot, registrar `dmesg` e exigir 0 Xid 13; se falhar, considerar SKIP/limitação conhecida, não PASS silencioso |
| 4 | **P1** | Política `Quiet` acorda a dGPU de D3cold→D0 por ~22,5 s e gera `NVRM nvAssert PlatformRequestHandler/PshareStatus` | **Confirmado (teste direcionado 19:27–19:37):** escrever `platform_profile` (sysfs/ACPI) em D3cold acorda a dGPU ~22 s mesmo com asusd parado; o tuning DC Quiet do asusd (`nv_temp_target=85`) gera adicionalmente o `NVRM nvAssert`; `cardwire`/`panel_overdrive` não acordam; `ppt_*` são rejeitados (EBUSY) sem fan curve ativa | **Implementado:** early-return de `cardwire_set`/`asus_profile_set`; `policy` preserva D3cold (`d3cold_preservado`) e não escreve platform_profile em D3cold; `eco enable` aplica perfil no início do boot (`asustuf-eco-profile.service`), desliga trocas automáticas AC↔bateria e tuning DC Quiet no `asusd.ron` (restaurado no disable) | Sim: em Eco/bateria o perfil já sobe Quiet e a política não escreve nada; troca explícita de perfil em D3cold permanece como limitação ACPI (~22 s, sem NVRM assert) e é adiada pela política para o próximo boot |
| 3 | **P1 (teste/sintoma)** | `Atomic commit failed: EACCESS` no KWin + 10 apps “There are no outputs” no instante da entrada da suspensão com cardwire Integrated | **Confirmado:** perda de DRM master do KWin em troca de VT/console (handover de sessão ou suspensão via `/sys/power/state` direto); não é o eBPF do cardwire bloqueando iGPU/card1. Pós-wake recupera (mesmo PID, eDP-1, Intel) | Ajuste de teste: separar avisos de entrada dos erros pós-wake (já iniciado no código atual) e validar `rtc_acordou` de verdade; testar suspensão via `logind` (`rtcwake -m no` + `systemctl suspend`) | Sim: `suspend.sessao_preservada` deve olhar somente pós-wake; avisos de entrada são `WARN` documentado. Corrigir o falso positivo de RTC antes |
| 5 | **P2 (produto/UI)** | `cardwire Integrated` a quente não atinge D3cold (dGPU fica em D0 porque KWin/Xwayland/RDD/etc. mantêm fds) | **Confirmado:** eBPF só nega novas aberturas; não fecha descritores existentes. Só o boot com `cardwired` antes do display manager (Eco no boot) atingiu D3cold | Não prometer D3cold na troca a quente; UI deve mostrar o estado real e exigir logout/reboot/Eco no boot; alinhar texto da UI e documentar `dgpu_disable`+reboot como alternativa | Sim como documentação/limitação e verificação de que o Eco no boot atinge D3cold; **não** esperar D3cold em `cardwire set integrated` a quente |

**Bugs de teste correlatos encontrados (corrigir antes do teste final):**

1. `suspend.wake_rtc` do `battery-test` deu **PASS falso**: alarme de 30 s, mas
   `rtcwake` retornou em **11,4 s**, com `wake_irq=14` (`INTC1055:00`, GPIO),
   não `rtc0` (IRQ 8); o alarme programado era 15:32:20 e o retorno ~15:32:00.
   O critério atual `5 <= elapsed <= alarm+300` aceita qualquer wake precoce.
2. `policy_plan` marca `"simulated": true` nos passos do ramo bateria quando
   `actual_ac=false`, mesmo em `policy --execute` real (artefato 027).
3. O lab continuou ~1,5 h após `Xid 154` (GPU marcada para OS Reboot) e só
   depois registrou `UVM fatal 0x60`; deveria abortar/reiniciar imediatamente.
4. O teste antigo do battery-test contou os avisos de entrada da suspensão no
   estado final; o código atual já separa `t0_iso`/`t_wake_iso` — manter isso e
   ajustar o critério de aceite.

---

## 1. NVRM Xid 13 no `kwin_wayland` no hotplug do MUX (ciclos 2 e 3)

### 1.1 Evidências

- Run noturno 2 (`/var/log/asustuf-lab/20261228-053440/`), KWin PID 2155,
  driver NVIDIA open `620.85.02`, KWin `6.8.4`, kernel `7.4.0-3-cachyos`.
- Ocorreu **somente nas idas iGPU→dGPU dos ciclos 2 e 3**; não no ciclo 1 nem
  nos retornos dGPU→iGPU:

| Ciclo | Log do switch (`/var/log/asus-tuf-mux/`) | Operações RM no dmesg | Xid 13 | Estado da saída depois |
|---|---|---|---|---|
| 1 (mux1.go) | `helper-switch-1798448277-dgpu.log`, início 05:57:59, janela escura 1,38 s, fim 05:58:01 | `SWITCH_DISP_MUX` 2879.586; `RUN_POST` 2879.694; sem Xid | **não** | `mux1.go` PASS; eDP-2 no KWin, `display_active=Enabled` |
| 2 (mux2.go) | `helper-switch-1798451279-dgpu.log`, início 06:48:01, janela escura 1,35 s, fim 06:48:03 | post-RM 5881.993235; `asustufmux: unloaded` 5882.741422 | **5882.448752** (+455 ms do pós-RM; +0,29 s antes do unload) | `mux2.go` PASS; saída e GameVisual dGPU seguem OK após KWin recriar contexto |
| 3 (mux3.go) | `helper-switch-1798454201-dgpu.log`, início 07:36:43, janela escura 1,34 s, fim 07:36:45 | post-RM 8803.654855; unload 8804.375966 | **8804.231204** (+577 ms do pós-RM; +0,145 s antes do unload) | `mux3.go` PASS; saída e GameVisual dGPU OK |

- Assinatura idêntica nos dois casos (só muda o canal):
  - `NVRM: Xid (PCI:0000:01:00): 13, pid=2155, name=kwin_wayland, Graphics
    Exception: Shader Program Header 18 Error`
  - `ESR 0x405840=0x82040000`, `ESR 0x405848=0x80000000`
  - `channel 0x0000001b` (ciclo 2) / `0x00000003` (ciclo 3), `Class 0000c997`,
    `Offset 00000000, Data 00000000`.
- Logs do KWin citados na documentação do run (o journal daquele boot não foi
  preservado; só restam os resumos em `docs/laboratorio-noturno.md` e
  `bin/asustuf-night-lab:1948`):
  `A graphics reset attributable to the current GL context occurred`,
  `EGL_BAD_CONTEXT`, `Rendering a layer failed`; o KWin recria o contexto GL e
  continua renderizando (`eDP-2` habilitado, `nvidia-smi display_active=Enabled`,
  GameVisual dGPU com `GAMMA_LUT` real nos dois ciclos).
- O health check só percebeu o Xid no fim da estabilização (06:49:07 e
  07:37:58), porque o `dmesg` anômalo só é relido nessas checagens; o timestamp
  do kernel mostra que o erro foi **no instante da troca**.
- O script `driver/bin/asustuf-mux-switch`:
  - etapa 2 (linhas ~344-353): escreve `off` em `FROM_CONN/status`, dispara
    `udevadm trigger --action=change "$FROM_CARD"`, `udevadm settle`, dorme
    0,4 s;
  - etapa 3 (linhas ~355-361): escreve `dgpu` em `/proc/asustufmux`; o módulo
    (`driver/kernel/asustufmux.c:797-850`) executa `RUN_PRE`, `SWITCH` (101 ms),
    `msleep(100)`, `GET_CONNECT_STATE` forçado, `RUN_POST`, novo `GET_CONNECT`;
  - etapa 4 (linhas ~363-375): loop de até 10 tentativas que escreve `detect`
    em `TO_CONN/status`, dispara **`udevadm trigger --action=change "$TO_CARD"`
    em toda tentativa** e só depois verifica `status == connected`; nos logs de
    todos os ciclos aparece `probe 1: card0-eDP-2=disconnected` e o painel só
    fica `connected` na tentativa seguinte (após o trigger já ter sido enviado
    com o conector ainda desconectado). O KWin recebe o evento udev/DRM e faz
    o re-probe assincronamente; o Xid ocorre ~0,45–0,58 s depois do pós-RM,
    exatamente na janela em que o KWin re-probe/começa a renderizar no novo
    output.
  - `helper.rs` (`mux_switch`) executa o script via `systemd-run --scope
    --quiet --collect` com `CHILD=1`, `ASUSTUF_MUX_OPT_IN=1`, `MUX_SELF`,
    `LOGF`; o helper espera o término. O scope é transitório e não inclui o
    KWin; não há correlação de freeze/cgroup com o KWin. Não parece ser causa.
- No primeiro switch dGPU→iGPU (`mux1.return`, 06:11:42) e nos demais retornos,
  o dmesg mostra `SWITCH_DISP_MUX -> 0x55` (NV_ERR_NOT_READY) nas duas
  tentativas (`dispcmnCtrlCmdDfpSwitchDispMux_IMPL: internal mux switch failed
  0x55`), embora o estado final fique `INTEGRATED_GPU` e o painel volte.
  No retorno do ciclo 3 há ainda:
  `WARNING: nvidia-drm/nvidia-drm-crtc.h:371 ... __nv_drm_handle_flip_event`
  / `Flip event timeout on head 0` em 9677.320636 — indício de estado de flip
  residual no `nvidia-drm` após o ciclo.
- No primeiro switch do ciclo 1 o `nvidia-drm` registra `fb1:
  nvidia-drmdrmfb` e `fbcon: Deferring console take-over` (2880.117); isso não
  volta a aparecer nos ciclos seguintes. É um fator adicional a testar
  (`nvidia_drm.fbdev=0`), não confirmado como causa.

### 1.2 Causa raiz provável/confirmada

- **Confirmado:** o Xid 13 é uma exceção gráfica real na GPU NVIDIA, no
  processo `kwin_wayland`, associada ao contexto GL do KWin no momento em que
  o hotplug do MUX torna `card0-eDP-2` disponível e o KWin passa a renderizar
  a saída nesse GPU. O switch RM em si já terminou com sucesso ~0,45–0,58 s
  antes; não é falha do `SWITCH_DISP_MUX`/`RUN_POST` (o painel fica
  `connected` e a saída funciona depois).
- **Provável:** bug/interação NVIDIA open 620.85.02 × KWin 6.8.4 no caminho de
  ativação dinâmica de saída mGPU (o KWin recria o contexto GL/EGL e recebe
  `EGL_BAD_CONTEXT`; o driver mata o contexto com Xid 13 `Shader Program Header
  18`). O fato de ocorrer só nos ciclos 2 e 3 (depois de já ter havido um ciclo
  completo iGPU→dGPU→iGPU e mudanças de saída/GameVisual) sugere estado
  remanescente do contexto/GL ou do `nvidia-drm` entre ciclos, e/ou uma corrida
  no re-probe udev enquanto o conector ainda estava `disconnected` na primeira
  tentativa. O `Shader Program Header` é um erro de execução de shader na GPU;
  não é o `cardwire` (não estava ativo neste run) nem o script RM isoladamente.
- **Incerteza:** não há log de KWin com debug de contexto/EGL preservado no
  boot do run (journal só mantém os boots -1/0 atuais), então não é possível
  distinguir sem novo teste entre: (a) corrida de re-probe udev/KWin,
  (b) contexto GL antigo do KWin reutilizado/ inválido após o retorno ao iGPU,
  (c) bug do driver no caminho de reativação da saída, (d) influência do
  `nvidia-drm.fbdev`/fbcon ou de `__EGL_VENDOR_LIBRARY_FILENAMES` (o sistema
  tem `/etc/profile.d/nvidia-rtd3-workaround.sh` e gerador systemd que forçam
  `50_mesa.json`; confirmar se o KWin herda essa variável).

### 1.3 Mitigações propostas (curto prazo × definitiva)

| # | Mitigação | Prós | Contras / riscos | Como testar |
|---|---|---|---|---|
| A | **Não fazer >1 ida/volta de MUX por boot** (ou reiniciar após o primeiro retorno à iGPU) | Elimina os casos observados (Xid 13 só nos ciclos 2 e 3); simples de garantir no lab e na UI; reduz chance de acumular estado que precede Xid 31 | Limita UX (trocar duas vezes exigiria logout/reboot); não prova que 1 ciclo é seguro para suspender (ver item 2) | Em boot limpo: 1 ciclo iGPU→dGPU→iGPU, checar dmesg/journal do KWin; repetir em 5 boots independentes |
| B | **Ajustar etapa 4 do `asustuf-mux-switch`**: detectar até `connected` sem disparar udev; após conectar, esperar settle configurável (ex.: 0,3 s) e disparar **um único** `udevadm trigger --action=change` em `TO_CARD` | Remove a corrida de aviso udev com conector ainda desconectado e re-probes múltiplos; mudança pequena, sem tocar no RM; reversível por variável de ambiente | Aumenta a janela escura em ~0,2–0,5 s; se o KWin depender do evento DRM hotplug implícito, o trigger único pode ser insuficiente em algum caso; precisa validar que o KWin sempre enxerga eDP-2 | 5 ciclos consecutivos (ou 5 boots com 3 ciclos) medindo: Xid 13 em dmesg, logs EGL do KWin, saída eDP-2 validada, janela escura, `nvidia-smi display_active` |
| C | **Variantes de timing para diagnóstico**: settle 0,5 s/1,0 s antes do udev; ou omitir o `udevadm trigger` explícito e confiar no hotplug DRM gerado por `detect`; ou trigger no conector `card0-eDP-2` em vez do card inteiro | Identifica se a causa é a corrida de re-probe/duplo evento e qual o menor atraso necessário | Aumenta a tela apagada; omitir trigger pode deixar o KWin sem detectar a saída; trigger por conector pode não ser observado pelo KWin | Matriz em boot dedicado, 1 variável por vez; medir Xid 13 e tempo de saída |
| D | **Testar estado do KWin entre ciclos**: fazer logout/login (ou reiniciar só o KWin) entre o retorno e a próxima ida; se Xid 13 sumir, confirma contexto GL/ KWin stale | Diagnóstico direto de (b); não mexe no driver/script | Perde a sessão (não é mitigação de produto); logout/login pode alterar fds e mascarar D3cold | Boot limpo: ciclo 1 → logout/login → ciclo 2; comparar Xid 13 |
| E | **Flags/experimentos do KWin/NVIDIA**: `KWIN_DRM_NO_AMS=1`, `KWIN_DRM_NO_DIRECT_SCANOUT=1`, `KWIN_COMPOSE=O2ES`, `KWIN_GL_DEBUG=1`; limpar `~/.nv/GLCache`/`__GL_SHADER_DISK_CACHE=0`; testar `nvidia_drm.fbdev=0` (modprobe/kernel param) | Pode isolar se é caminho atomic/scanout, shader cache ou fbdev; `fbdev=0` também pode ajudar no item 3 | Exigem relogin/reboot; algumas flags alteram desempenho/comportamento de toda a sessão; `fbdev=0` afeta console/framebuffer de boot; não são correção definitiva sem entender | Um experimento por boot, sessão descartável; registrar `dmesg` + `journalctl` do KWin com `QT_LOGGING_RULES`/`KWIN_GL_DEBUG` |
| F | **Atualizar driver NVIDIA / KWin / kernel** e reportar upstream (Xid 13 `Shader Program Header 18` em hotplug/mudança de saída; há relatos semelhantes em 615–620) | Correção definitiva se for bug já corrigido; sem workaround de UX | Requer validação completa; mudança de driver pode afetar MUX/suspend; não há garantia de correção na próxima versão | Matriz de 3 ciclos + suspensão em boots separados com a nova versão; comparar dmesg/EGL |

### 1.4 Patch sugerido — etapa 4 do switch (baixo risco, testável)

Arquivo: `driver/bin/asustuf-mux-switch` (linhas ~363-375 no estado atual).
Substituir o loop que dispara udev a cada tentativa por: detectar até
conectar, aguardar settle e disparar um único `change`.

```sh
# --- 4. novo dono detecta o painel; um único udev change depois de connected
i=0
while [ "$i" -lt 20 ]; do
    printf 'detect\n' > "$TO_CONN/status" 2>/dev/null || true
    [ "$(cat "$TO_CONN/status" 2>/dev/null || true)" = connected ] && break
    i=$((i + 1))
    if [ "$i" -le 3 ]; then sleep 0.15; else sleep 0.5; fi
done

if [ "$(cat "$TO_CONN/status" 2>/dev/null || true)" = connected ]; then
    # dar tempo para AUX/link/DPCD/KMS assentarem antes de acordar o KWin
    sleep "${ASUSTUF_MUX_PROBE_SETTLE_S:-0.30}"
    udevadm trigger --action=change "$TO_CARD" 2>/dev/null || true
    udevadm settle --timeout=2 2>/dev/null || true
else
    log "AVISO: $(basename "$TO_CONN") não conectou após $i tentativas"
fi
```

- Medir `janela escura` antes/depois (o ideal é manter ≤ ~2,0 s; a variável
  permite testar 0, 0,3, 0,5, 1,0 s).
- Opcional para diagnóstico: `ASUSTUF_MUX_USE_UDEV=0` para não chamar
  `udevadm trigger` e verificar se o hotplug DRM nativo já é suficiente.

### 1.5 Teste direcionado de validação

1. Boot limpo em Hybrid/iGPU, sem cardwire; salvar `dmesg` baseline e PID do
   KWin; abrir sessão com logs do KWin acessíveis (`journalctl _COMM=kwin_wayland`).
2. Rodar **um** ciclo `mux switch dgpu` → validar saída (KWin `eDP-2`,
   `nvidia-smi display_active=Enabled`) → `mux switch igpu` → validar `eDP-1`.
3. Coletar: dmesg novo (`NVRM: Xid`, `nvidia-drm`), journal do KWin
   (`EGL_BAD_CONTEXT`, `graphics reset`, `Rendering a layer failed`, `Atomic
   commit failed`), tempo de janela escura, saída do `asustuf-gamevisual` dGPU.
4. Critério de PASS: 0 `NVRM: Xid`; 0 erros de contexto/layer no KWin;
   `eDP-2` conectado/habilitado e GameVisual dGPU OK; janela escura ≤ 2,0 s.
5. Para investigar os ciclos 2/3, usar boot descartável e repetir só até 3
   ciclos (sem suspender depois — ver item 2); se Xid 13 reaparecer, variar
   uma opção da tabela por boot (B → C → D → E/F). **Não** rodar esse teste
   no mesmo boot do teste de suspensão.

---

## 2. Xid 31/154 em suspensão Hybrid após 2+ ciclos de MUX

### 2.1 Evidências

- **2º run noturno** (`20261228-053440/artifacts/dmesg.log`, linhas 467-471):
  - Fase `wake_hybrid_2`: `rtcwake -m mem -s 75` iniciado 07:22:14; painel
    `igpu`, cardwire ausente (`cardwire_mode=Hybrid`, sem `cardwired`),
    `pci_power=D0/runtime=active/control=auto`.
  - Kernel (`[7933.491532] PM: suspend entry (s2idle)`):
    - `[7933.605234] NVRM: Xid (PCI:0000:01:00): 31, pid=183,
      name=systemd-modules, channel 0x0100000a, intr 00000000. MMU Fault:
      ENGINE CE2_PBDMA0 HUBCLIENT_ESC faulted @ 0x1_21010000. Fault is of
      type FAULT_PDE ACCESS_TYPE_VIRT_READ`
    - `[7933.634776] NVRM: Xid (PCI:0000:01:00): 154, GPU recovery action changed
      from 0x0 (None) to 0x2 (OS Reboot)`
    - `Freezing user space processes` só em 7934.044004; ou seja, o Xid
      ocorreu **113 ms após o início da suspensão, antes do freeze dos
      processos** — compatível com o notificador `PM_SUSPEND_PREPARE`
      (`UseKernelSuspendNotifiers=1` no `/proc/driver/nvidia/params`).
  - O `Xid 154` aconteceu depois de **2 ciclos completos de MUX** no mesmo
    boot: `mux1` (05:58→06:11, sem Xid 13) → `suspend.hybrid_1` (06:36, PASS)
    → `mux2` (06:48, **com Xid 13**) → retorno 07:00 → `policy_selftest` →
    `hybrid_2` (07:22, **Xid 31/154**).
  - No ciclo seguinte, `mux3` (07:36) teve **Xid 13** de novo; `hybrid_3`
    (08:33) e `blocked_3` (09:01) não registraram novo Xid 31/154, mas em
    `suspend.blocked_1` (08:19, cardwire Integrated) apareceu
    `[11344.195209] NVRM: nvGpuOpsReportFatalError: uvm encountered global
    fatal error 0x60, requiring os reboot to recover.` — consequência do
    estado de recuperação já marcado pelo Xid 154. O run continuou por ~1,5 h
    nesse estado, sem reboot.
- **1º run noturno, MUX dGPU** (`20261228-010044/artifacts/dmesg.log`,
  linhas 13406-13411; o log antigo repetia o boot inteiro, mas o timestamp é
  único):
  - `mux1.go` 02:52:38 (painel foi para dGPU mecanicamente, mas o KWin não
    tinha saída NVIDIA porque o cardwire tinha bloqueado a GPU antes; o teste
    antigo deixou o painel em dGPU e os GameVisual dGPU falharam).
  - `suspend.dgpu_1` iniciado 02:56:16; no dmesg:
    `[10853.727248] PM: suspend entry (s2idle)`, e imediatamente depois:
    `[10853.944250] Xid 31 ... pid=183, name=systemd-modules, channel
    0x0100000a ... ENGINE CE2_PBDMA0 ... @ 0x1_21010000 ... FAULT_PDE
    ACCESS_TYPE_VIRT_READ` e `[10854.000231] Xid 154 ... OS Reboot`.
  - O teste antigo só leu o dmesg no wake (02:57:51), por isso pareceu
    “Xid na suspensão/wake”; o timestamp mostra que foi **na entrada da
    suspensão** (217 ms após `PM: suspend entry`, antes de `Freezing` em
    10854.747).
- **Comparação entre os runs**: assinatura idêntica (mesmo canal interno
  `0x0100000a`, mesmo endereço `0x1_21010000`, mesmo `pid=183
  name=systemd-modules`, `CE2_PBDMA0`, `FAULT_PDE`) mesmo com estados de
  painel diferentes (dGPU no 1º run; iGPU/Hybrid no 2º). O 1º run **não tem
  Xid 13** (KWin não dirigia a NVIDIA), logo Xid 31 não depende de Xid 13.
  O 2º run **não usa cardwire** em `hybrid_2`; `nvidia-powerd` também não é
  fator comum obrigatório (o 1º run tinha cardwire Hybrid; o 2º run Hybrid
  com nvidia-powerd do boot). O que ambos têm em comum é **suspender no mesmo
  boot em que houve troca(s) de MUX ao vivo** (1 troca no 1º; 2 ciclos
  completos no 2º), com a dGPU em `D0` ativo (sem D3cold).
- O `pid=183, name=systemd-modules` é o processo que carregou os módulos
  NVIDIA no boot (`systemd-modules-load`); relatos upstream do driver aberto
  mostram o mesmo Xid 31 CE2_PBDMA0 atribuído a `modprobe`/`systemd-modules`
  em falhas do caminho de suspensão/retomada do driver (canal CE2 interno do
  driver, não um app de usuário).
- `/proc/driver/nvidia/params` atual: `PreserveVideoMemoryAllocations: 0`,
  `UseKernelSuspendNotifiers: 1`, `EnableS0ixPowerManagement: 0`,
  `DynamicPowerManagement: 3`; `mem_sleep=[s2idle]`. Serviços
  `nvidia-suspend/resume/hibernate` estão disabled. Não houve hibernação.

### 2.2 Causa raiz provável/confirmada

- **Confirmado:** o evento é `NVRM Xid 31` (MMU fault `FAULT_PDE` no canal
  interno CE2 do driver, `ENGINE CE2_PBDMA0`) seguido de `Xid 154` com
  recuperação `0x2 (OS Reboot)`, disparado na **entrada** da suspensão s2idle
  (antes do freeze de userspace, no caminho de notificação/suspensão do
  driver NVIDIA). A GPU fica marcada para recuperação por reboot; o
  `UVM fatal 0x60` posterior é consequência.
- **Provável:** é um **bug do driver NVIDIA open 620.85.02** no caminho de
  suspend/GSP/RM (não é um erro de configuração do cardwire nem do painel).
  O histórico de MUX ao vivo no mesmo boot é o **estressor/condição
  necessária observada**: o 1º run teve Xid 31 com o painel no MUX dGPU após
  1 troca; o 2º teve após 2 ciclos (e após Xid 13 no ciclo 2). O `hybrid_1`
  passou após 1 ciclo, mas não há garantia estatística de que 1 ciclo seja
  seguro — o 1º run já mostrou Xid 31 após uma única ida ao dGPU. Não é
  causado por cardwire (ausente em `hybrid_2`), nem por `nvidia-powerd`, nem
  por runtime PM/D3cold (GPU estava em `D0/active` nos dois casos), nem
  exclusivamente pelo KWin (1º run sem Xid 13).
- **Incertezas:** não é possível provar pelo log se o mecanismo exato é
  corrupção de estado GSP/RM pelo `SWITCH_DISP_MUX`/`INIT_MUX_DATA`, ou
  interação com o Xid 13 anterior, ou apenas uma race do `nv_pm_notifier`
  agravada pela atividade de MUX; também não se explica por que `hybrid_3`
  não repetiu o Xid 31 depois do 154 (o driver já estava em estado de
  recuperação). Confirmar com versão de driver corrigida/teste upstream e,
  se possível, leitura de `nvidia-bug-report.sh` (não disponível neste boot).

### 2.3 Política de segurança recomendada

1. **Curto prazo (produto/lab):** considerar qualquer boot com troca de MUX
   ao vivo como “não seguro para suspender até reboot”. Gravar marcador em
   `/run/asustuf-mux/mux-used-since-boot` após sucesso de `mux_switch` e:
   - no **lab**: não executar fases de suspensão no mesmo boot de fases de
     MUX (separar em dois boots ou rodar todas as suspensões antes dos MUX);
   - na **UI/daemon**: mostrar aviso “MUX ao vivo usado neste boot — reinicie
     antes de suspender”; opcionalmente criar um inibidor de sleep
     (`systemd-inhibit --what=sleep --mode=block ...`) após MUX até reboot.
   - alternativamente, se o produto precisar simplificar: oferecer apenas
     **uma** ida/volta de MUX por boot e exigir reboot para nova troca.
2. **Após qualquer `Xid 13`:** marcar “reboot recomendado antes de suspender”
   (o Xid 31 pode ocorrer sem Xid 13, mas o Xid 13 indica estado gráfico
   alterado e antecede o caso do 2º run).
3. **Após `Xid 154` ou `UVM fatal 0x60`:** marcar “reboot obrigatório”,
   bloquear novas suspensões/testes e mostrar botão de reinício; não continuar
   a suíte. O driver já declarou recuperação = OS Reboot.
4. **Médio/longo prazo:** atualizar driver NVIDIA/KWin e testar; enquanto não
   houver correção, manter a política acima e documentar como limitação
   conhecida (não prometer suspensão após MUX). Não usar
   `--risky-dgpu-suspend` em teste final.

#### Patch sugerido — marcador no helper e aborto seguro no lab

`daemon/src/bin/asustuf-helper.rs` (`mux_switch`, após calcular `panel`
esperado com `ok`):

```rust
fn mux_used_marker_path() -> &'static str { "/run/asustuf-mux/mux-used-since-boot" }
// ... depois de rc == 0 && panel == expected:
if rc == 0 && panel == expected {
    let _ = fs::create_dir_all("/run/asustuf-mux");
    let _ = fs::write(
        mux_used_marker_path(),
        format!("epoch={} target={target} boot={}\n", now_epoch(), read_trim("/proc/sys/kernel/random/boot_id").unwrap_or_default()),
    );
}
```

`bin/asustuf-night-lab` (`do_suspend` ou `scan_new_dmesg`): transformar
`Xid 154`/UVM fatal em aborto imediato (e não apenas FAIL):

```python
# em do_suspend(), após obter new_dmesg/anomalies:
fatal = [l for l in new_dmesg
         if re.search(r"NVRM: Xid .*: 154,|uvm encountered global fatal error", l)]
if fatal:
    res["reboot_required"] = True
    self.reboot_required = True
    raise CriticalAbort(f"suspend:{name}",
        "Xid 154/UVM fatal: GPU marcada para OS Reboot; reiniciar antes de continuar", res)
```

> No lab, `CriticalAbort` executa a limpeza e encerra o run; a limpeza não
> consegue desfazer o estado da GPU — o relatório deve deixar explícito
> `REBOOT_REQUIRED`.

### 2.4 Como testar sem risco

- **Não** rodar o teste de reprodução no mesmo boot do teste final nem com
  trabalho aberto.
- Teste A (baseline): boot limpo, sem MUX, `suspend.hybrid_1`/Hybrid iGPU com
  alarme curto (ex.: 30 s) e `systemd`/logind; deve PASS e não gerar Xid.
- Teste B (reprodução controlada, boot descartável): boot limpo → 1 ciclo
  MUX iGPU→dGPU→iGPU (ou dGPU, conforme o cenário) → esperar estabilizar →
  suspender com alarme curto; **aceitar que pode exigir reboot**. Monitorar
  dmesg a cada segundo e abortar/reiniciar imediatamente ao primeiro
  `Xid 154`. Se possível, usar `pm_test=devices` (via
  `/sys/power/pm_test`) para exercitar o caminho de suspensão de dispositivos
  sem a dormência completa — ainda pode acionar o notificador e exigir
  reboot, portanto só em boot descartável.
- Teste C (isolamento Xid 13 × Xid 31): em boots separados, comparar (C1)
  1 ciclo sem Xid 13 + suspensão; (C2) 2 ciclos com Xid 13 + suspensão; (C3)
  boot limpo + MUX + reboot + suspensão (deve ser limpo) — confirma se o
  estressor é o estado do driver no boot, não o hardware.
- **Critério:** qualquer `NVRM: Xid 31`/`154` ou `uvm fatal 0x60` em suspensão
  = FAIL crítico + `REBOOT_REQUIRED`; não considerar PASS só porque RTC/KWin
  acordaram.

---

## 3. KWin `Atomic commit failed: EACCESS` + 10 apps “There are no outputs” na entrada da suspensão (cardwire Integrated)

### 3.1 Evidências

- Battery-test (`/var/log/asustuf-lab/battery-test-20261228-152739/`), boot
  `ee5fc261…`, cardwire Integrated antes do display manager. Suspensão
  `rtcwake -m mem -s 30` iniciada em 15:31:49:
  - kernel: `[ 227.003033] PM: suspend entry (s2idle)`; `Filesystems sync`
    em 227.009; `Freezing user space processes` em 231.726642; `PM: suspend
    exit` em 232.405028. (Os timestamps de journal para mensagens do kernel
    durante a suspensão ficam atrasados pelo journald; o relógio monotônico do
    kernel mostra ~4,7 s entre entry e freeze.)
  - `[ 227.014795] kwin_wayland[2083]: Atomic commit failed: EACCESS`
    (~12 ms após `PM: suspend entry`; artefato 032 usa linha `[227.014795]`).
  - 10 processos de usuário (kactivitymanagerd, DiscoverNotifier,
    polkit-kde-authentication-agent-1, kdeconnectd, plasmashell, flatpak,
    kded6, konsole, org_kde_powerdevil, xdg-desktop-portal-kde) em
    `[227.026–227.037]`: `There are no outputs - creating placeholder screen`.
  - Exatamente nesse instante `org_kde_powerdevil` registra um evento udev
    `change` de `i2c-dev` (`/dev/i2c-10`, `attr_name: i915 gmbus tc6`),
    reforçando mudança de estado de display/console do iGPU.
  - Logs do `cardwired` no mesmo intervalo: **nenhuma** negativa de acesso
    para `kwin_wayland`/`plasmashell`/`Xwayland`; o cardwire estava em
    Integrated e a GPU bloqueada. `kwin_wayland[2083] tried to access GPU 1`
    só aparece no início da sessão (15:28:21), não na suspensão. `cardwired`
    registra `NVIDIA ... Power state changed: D0` em 15:31:50.758 e
    D3Hot/D3Cold em 15:32:21.453/21.955 (transições do dispositivo durante o
    ciclo de suspensão/resume do driver NVIDIA).
  - Pós-wake: KWin PID 2083 preservado, renderer `Intel / Mesa Intel(R)
    Graphics (RPL-P)`, `eDP-1` ativo/habilitado, brilho 11%, cardwire
    Integrated/bloqueada, D3cold em 18,7 s, dmesg pós-wake sem anomalias
    críticas. O **único** defeito real é a mensagem transitória de entrada.
- O mesmo par `Atomic commit failed: EACCESS` + placeholders aparece **sem
  suspensão** no boot do eco-boot (journal do boot `-b -1`, boot `6afcc1fa…`):
  - 15:18:14.961 `plasmalogin-helper`: `Jumping to VT 2` (handover do
    greeter para a sessão do usuário);
  - 15:18:14.963772 `kwin_wayland[1176]` (KWin do greeter):
    `Atomic commit failed: EACCESS`;
  - 15:18:14.967 / 15:18:15.057 `plasma-login-wallpaper` e
    `plasma-login-greeter`: `There are no outputs - creating placeholder
    screen`.
  - Não há suspensão nesse momento e o cardwire está bloqueando a dGPU desde
    o boot; o KWin está no iGPU. É exatamente uma troca de VT/DRM master.
- No 1º run noturno (`20261228-010044/`), o KWin estava em Hybrid com a
  NVIDIA aberta quando o cardwire bloqueou novas aberturas e a suspensão
  ocorreu; depois disso o KWin não conseguiu reabrir a GPU NVIDIA para o MUX
  dGPU (saída preta). Isso explica o agravamento do 1º run, mas **não** a
  causa do `EACCESS` em si: no battery-test/eco-boot o KWin só usava Intel e
  recuperou a sessão; o `EACCESS` é perda de master do DRM, não negação do
  eBPF.
- No night-lab Hybrid (`suspend.hybrid_1..3`) o teste **não coleta** o
  journal do KWin no entry (só valida `kwin_output_ok` depois); portanto não
  é possível afirmar pelos artefatos se o mesmo `EACCESS` apareceu nesses
  wakes. O comportamento de troca de VT/master é do kernel/compositor e
  provavelmente ocorre em qualquer suspensão iniciada por
  `/sys/power/state` direto; confirmar no próximo teste com coleta de
  journal.

### 3.2 Causa raiz provável/confirmada

- **Confirmado para `EACCESS` + placeholders:** o KWin perde o DRM master
  quando o console/VT é trocado — no login, `plasmalogin` salta para o VT 2
  (2,6 ms antes do EACCESS); na suspensão, o kernel faz o preparo de
  console/VT (`pm_prepare_console`/troca de console) antes de congelar
  usuários, e o `rtcwake -m mem` direto em `/sys/power/state` **não** passa
  pelo `systemd-logind` (`PrepareForSleep`), então o KWin não é avisado para
  parar de compor antes de perder o master. O `Atomic commit failed:
  EACCESS` é o `drmModeAtomicCommit` retornando `EACCES` por falta de DRM
  master; em seguida o KWin remove/descarta as saídas, e os clientes Wayland
  veem zero outputs e criam “placeholder screen”. Depois do wake/VT de volta,
  o KWin readquire o master, recria/habilita `eDP-1` e a sessão continua no
  mesmo PID.
- **Não é o cardwire eBPF:** (a) o KWin está no iGPU/card1, que o cardwire
  não bloqueia; (b) não há log de bloqueio do cardwire para o KWin no
  instante; (c) o mesmo sintoma ocorre no login sem suspensão; (d) o KWin
  nem abriu a dGPU nesse boot. O papel do cardwire no 1º run foi impedir o
  KWin de **reabrir** a NVIDIA após a suspensão, causando perda permanente
  da GPU NVIDIA naquela sessão.
- **Incerteza:** por que o intervalo entry→freeze foi 4,7 s no battery-test
  e ~0,55 s no `hybrid_2` noturno; pode ser espera da troca de console/KWin
  ou outro bloqueio no `suspend_prepare`. Também não está confirmado se
  `systemctl suspend` (via logind) elimina o EACCESS no KWin 6.8.4 ou apenas
  o torna menos provável; e se `nvidia_drm.fbdev=0` (o i915drmfb é o fb0/
  primary) evita a troca de console.

### 3.3 Mitigação e ajuste de teste

1. **Critério de sessão preservada (já parcialmente aplicado no código
   atual):** `bin/asustuf-eco-boot` (`_run_suspend`, ~1387-1442) separa
   `jerr_entry` (desde `t0_iso`) de `jerr_post` (desde `t_wake_iso`) e usa
   `jerr_post` em `suspend.sessao_preservada`; `entry_warnings_count` fica
   como aviso. Manter isso no battery-test/eco-boot e no `final-test`:
   - PASS se: KWin PID igual, `eDP-1` ativo, renderer Intel, kscreen OK,
     **0** erros pós-wake; avisos de entrada (`Atomic commit failed:
     EACCESS`, placeholders) são registrados como `WARN` esperado do
     `rtcwake` direto (ou PASS com ressalva documentada).
   - Não usar `battery.estado_final` para reprovar por eventos de entrada do
     boot inteiro (o código atual já usa `since_iso=_post_suspend_iso`; o
     artefato antigo 036 ainda contava 13 eventos).
2. **Validar o RTC de verdade (bug atual):** em
   `bin/asustuf-eco-boot:_run_suspend` (linha ~1404), `rtc_woke = rc == 0 and
   5 <= elapsed <= (SUSPEND_ALARM_S + 300)` aceita wake precoce. No run do
   battery-test: alarme `30 s`, `elapsed=11.4 s`, `wake_irq=14`
   (`INTC1055:00`, GPIO, não `rtc0` IRQ 8), `rtcwake` stdout dizia alarme
   `18:32:20 UTC` e retornou ~`18:32:00 UTC`. Corrigir para exigir tempo
   compatível com o alarme e registrar a fonte:
   ```python
   RTC_IRQ = read_text("/sys/class/rtc/rtc0/device/irq").strip()  # "8"
   wake_irq = read_text("/sys/power/pm_wakeup_irq").strip()
   # aceitar RTC (8) ou ACPI (9) como caminho de wake do alarme; rejeitar
   # GPIO/outros se o tempo for muito menor que o alarme
   rtc_woke = (rc == 0 and elapsed >= SUSPEND_ALARM_S - 5
               and elapsed <= SUSPEND_ALARM_S + 60)
   early_wake = elapsed < SUSPEND_ALARM_S - 5
   # registrar wake_irq/epoch e falhar suspend.wake_rtc se early_wake
   ```
   Se o ambiente tiver wake por touchpad/lid/GPIO, isolar isso no teste
   (desabilitar wake sources durante o teste ou documentar como FAIL de
   infraestrutura, não PASS).
3. **Testar suspensão mediada pelo logind (mitigação curta, sem reiniciar o
   KWin):**
   ```sh
   # 1. arma SOMENTE o alarme RTC (não escreve /sys/power/state)
   rtcwake -m no -s 30
   # 2. pede ao logind (PrepareForSleep -> KWin/Plasma; inibidores contam)
   systemctl suspend
   # se algum inibidor bloquear no teste: systemctl suspend -i (verificar suporte)
   ```
   Isso dá ao KWin chance de parar a composição antes da troca de console;
   validar se EACCESS/placeholder desaparecem na entrada. Se continuarem,
   são artefato de troca de console e devem ficar como WARN de entrada (o
   pós-wake continua sendo o critério). Risco: inibidores (ex.: PowerDevil,
   screen lock) podem impedir a suspensão no teste — checar
   `systemd-inhibit --list` e, se necessário, usar `-i`/desabilitar inibidor
   de sleep temporariamente; não confundir inibidor de tela do lab
   (`ChangeScreenSettings`) com inibidor de sleep.
4. **Diagnóstico opcional (não definitivo):** testar `nvidia_drm.fbdev=0`
   ou uma sessão sem o `nvidia-drm` carregado? (não recomendado em produção,
   pois o MUX dGPU usa `nvidia-drm`); testar KWin com
   `KWIN_DRM_NO_AMS=1`/logs de EGL para ver se o EACCESS é evitado. Se o
   objetivo for apenas o teste, `systemctl suspend` + logind é o caminho
   mais representativo do uso real (usuário suspendendo pelo menu).

### 3.4 Teste direcionado de validação

- Em boot com cardwired Integrated antes do display manager (eco-boot):
  1. Suspender via `rtcwake -m mem -s 30` (baseline) e capturar journal do
     KWin/UID separando `entry` e `post_wake`; verificar wake IRQ/tempo.
  2. Suspender via `rtcwake -m no -s 30` + `systemctl suspend` (logind) e
     comparar se há EACCESS/placeholder na entrada.
  3. Critério: pós-wake 0 erros, mesmo KWin PID, `eDP-1` ativo, brilho > 0;
     entrada pode ter `WARN` documentado no baseline `rtcwake` direto; no
     logind espera-se menos/nenhum aviso. `wake_rtc` só PASS com tempo
     ≥ alarme-5 s e `wake_irq` compatível com RTC/ACPI.

---

## 4. Política `Quiet` acorda a dGPU transitoriamente (~22,5 s)

> **Conclusão do teste direcionado (2026-12-28 19:27–19:37, run
> `quiet-wake-20261228-192702`, arquivado em
> `results/20261228-192702-quiet-wake/`):** há dois gatilhos independentes:
> (1) **escrita de `platform_profile` (sysfs/ACPI) com a dGPU em D3cold** acorda
> a dGPU por ~22 s mesmo com o `asusd` parado e sem qualquer tuning (v1/v2
> desabilitando `dc_profile_tunings.Quiet` e `armoury_settings` mantiveram
> `attrs_delta={}` e 0 NVRM asserts, mas D0 em 2,22 s por 21,7 s);
> (2) **escrita de `nv_temp_target`** pelo tuning DC Quiet do `asusd` gera os
> 2 `NVRM nvAssert PlatformRequestHandler/PshareStatus` (e por si só também
> acorda). `cardwire set integrated` (helper/direto), baseline e
> `panel_overdrive` não acordam; `ppt_pl1_spl`/`ppt_pl2_sppt` retornam `EBUSY`
> sem fan curve ativa e `nv_dynamic_boost` é `EINVAL` (max=0) neste modelo.
> Mitigação de produto implementada: `eco enable` aplica Quiet/Performance no
> início do boot (antes do D3cold) via `asustuf-eco-profile.service`, desliga
> trocas automáticas de `platform_profile` em AC↔bateria e o tuning DC Quiet
> em `/etc/asusd/asusd.ron`; o helper preserva D3cold na política
> (`skipped=d3cold_preservado`) e faz early-return quando o perfil já é o alvo.
> Trocar `platform_profile` explicitamente com a dGPU em D3cold continua sendo
> limitação do firmware/ACPI (~22 s) e é evitada pela política (adiada para o
> próximo boot). Detalhes nas seções 4.1–4.6.

### 4.1 Evidências (battery-test 2026-12-28, boot `ee5fc261…`)

| Hora | Fonte | Evento |
|---|---|---|
| 15:29:46.4 | `artifacts/023-cardwire.d3cold_boot.json` | dGPU em `D3cold`; `lsof` só `cardwired`; perfil `balanced` |
| 15:29:46–48.6 | `eco.log`, journal | `asustuf-helper policy --execute` em `optimized-battery` (bateria real; `steps` mostrados como `simulated:true` por bug) |
| 15:29:47.135548 | `cardwired[819]` | `Switched to Integrated` — **já estava Integrated** (reaplicação) |
| 15:29:47.163165 | `cardwired[819]` | `successfully sent stop on nvidia-powerd.service` — `nvidia-powerd` já estava `inactive` desde o boot |
| 15:29:48.182–48.407 | `asusd[1046]` | reação ao `asusctl profile set Quiet`: EPP `Power`, curvas de ventoinha `quiet`, `Failed to set PPT nv_dynamic_boost`, `nv_temp_target changed`, `panel_overdrive = 1`, `ppt_pl1_spl changed`, `ppt_pl2_sppt changed`; erros `Invalid firmware attribute: dgpu_power_state` |
| 15:29:48.639 | artefato 027 | helper retorna `ok=True`, `platform_profile='quiet'` |
| 15:29:48.651 | artefato 028 | leitura D3cold logo após a política: `D3cold` |
| **15:29:49.493** | `cardwired[819]` | **`Power state changed: D0`** |
| 15:29:50.370 | kernel | `NVRM: nvAssertOkFailedNoLog ... PlatformRequestHandler failed to get platform power mode from SBIOS` + `PshareStatus` (`platform_request_handler_ctrl.c:2118/1505`) |
| 15:30:12.041 | `cardwired[819]` | **`Power state changed: D3Cold`** (22,55 s em D0) |
| 15:29:55 / 15:30:22 | `kwin_wayland[2083]` | dois `Atomic commit failed: EBUSY` durante as transições de energia (ruído secundário) |
| 15:29:58 / 15:30:14 | journal/cardwire | `studio-ia-comfy` tenta CUDA e falha; `python[...] tried to access GPU 1 (blocked by cardwire)` — não gerou novo D0 |

- O mesmo intervalo D0→D3cold de ~22 s aparece no boot:
  - battery-test boot: D0 15:28:08.755 → D3Cold 15:28:31.305 = **22,55 s**;
  - eco-boot boot (`journal -b -1`): D0 15:18:06.034 → D3Cold 15:18:28.087
    = **22,05 s**.
- No eco-boot (`journal -b -1`), a correlação com `asus-armoury` é direta:
  - 15:18:05.627 `asusd` aplica `nv_dynamic_boost=25` (sem assert); 15:18:05.6285
    aplica `nv_temp_target=80`; 15:18:05.6309 `NVRM nvAssert
    PlatformRequestHandler/PshareStatus` (2,4 ms depois); 15:18:05.631 aplica
    `panel_overdrive=1`; 15:18:06.034 `cardwired` registra D0; 15:18:28.087
    D3Cold.
  - 15:18:17.717 `asusd` reaplica `panel_overdrive=1` → 15:18:17.720 NVRM
    assert (3 ms), GPU já em D0.
  - `cardwire set integrated` e `nvidia-powerd` stop ocorreram em
    15:18:05.532–05.586, mas o `nvAssert` veio junto das escritas do `asusd`.
- `/etc/asusd/asusd.ron` (configuração local do teste) tem:
  - `dc_profile_tunings.Quiet.enabled: true` com `NvDynamicBoost: 0`,
    `NvTempTarget: 85`, `PptPl1Spl: 40`, `PptPl2Sppt: 60`;
  - `ac_profile_tunings` ativos para Balanced/Quiet;
  - `armoury_settings: { PanelOverdrive: 1 }`.
  Ou seja, `asusctl profile set Quiet` faz o `asusd` escrever atributos
  GPU/térmicos do `asus-armoury` via WMI/ACPI; o `NVRM` `PlatformRequestHandler`
  é invocado e a GPU sai de D3cold.
- Comfy/CUDA não é a causa: tentativas anteriores (15:29:42.913) e
  posteriores (15:29:57.986, 15:30:14.446) foram negadas pelo cardwire e
  ocorreram com a GPU em D3cold (ou já em D0 no meio do burst), sem novo D0
  depois de 15:30:12.
- O teste antigo falhou `battery.consumo_medido` porque mediu os primeiros
  10–20 s (t=10/20 s em D0; pico 48 W; média 27,22 W vs ~23–25 W estável em
  D3cold). O código atual em `bin/asustuf-battery-test` já adiciona
  `_wait_d3cold_stable` (linhas ~261-295) e aguarda 40 s antes de medir; isso
  evita o falso FAIL de consumo, mas **não elimina** o wake real nem o
  `nvAssert`.
- O `helper.rs` atual (`policy_execute`, ~1376-1410) continua iterando os
  passos e chamando `cardwire_set("integrated")` e `asus_profile_set("Quiet")`
  sem verificar se o estado já é o desejado; `cardwire_set` (~206-236) chama
  `cardwire_start`, `cardwire set`, dorme 800 ms, e chama `cardwire_state` +
  `lsof` mesmo quando o modo já está correto. Na política de bateria, a
  ordem atual é `cardwire` → `asus_profile`; o perfil só é aplicado depois de
  já estar bloqueado.

### 4.2 Causa raiz provável/confirmada

- **Confirmado:** existe um wake real de ~22,5 s (D0→D3cold) disparado no
  contexto de `policy --execute`/`Quiet`; o cardwire já estava em Integrated e
  `nvidia-powerd` já estava inativo; tentativas CUDA bloqueadas pelo eBPF não
  acordam a dGPU; `cardwire_set` reaplicou modo já aplicado (desperdício
  confirmado).
- **Provável (forte):** a causa do D0 é a escrita dos atributos
  GPU/térmicos do `asus-armoury` pelo `asusd` ao aplicar o perfil `Quiet`
  (`nv_temp_target`/`nv_dynamic_boost`/`ppt_*`/`panel_overdrive`). Os
  timestamps de `nv_temp_target`+`NVRM PlatformRequestHandler/PshareStatus`
  no boot eco-boot e a sequência no policy sustentam isso. O `nvAssert`
  `PlatformRequestHandler/PshareStatus` é sintoma do despertar/consulta de
  plataforma da GPU (SBIOS retorna `NV_ERR_INVALID_DATA`), não a causa
  primária.
- **Incerteza:** falta o teste de isolamento de cada atributo para saber
  exatamente qual(is) write(s) acordam a GPU. Também não está 100% excluído
  um efeito retardado do próprio `cardwire set integrated` (o D0 veio 2,36 s
  depois dele, mas 1,13 s depois das escritas do `asusd`; no boot os dois
  ficam próximos). O teste abaixo resolve essa dúvida.
- `asusctl profile set Quiet` via `asusd` vs escrever
  `/sys/firmware/acpi/platform_profile` diretamente: no journal o `asusd`
  reage a mudanças externas de `platform_profile` (`Platform:
  watch_platform_profile changed` em 15:28:23) e aplica o perfil completo;
  portanto, com `asusd` ativo, escrever o sysfs direto **não** evita os
  writes do `asus-armoury`.

### 4.3 Mitigações propostas

**Curto prazo (baixo risco, não elimina o wake sozinho no eco-boot, mas
corrige redundância/ordem e evita wakes em troca AC→bateria a quente):**

1. **`cardwire_set`: early-return se já está no modo pedido** (serviço
   ativo, modo correto; para `integrated`, config `experimental-nvidia-block`
   true/GPU bloqueada). Elimina `Switched to Integrated`/stop redundante,
   800 ms de sleep e dezenas de chamadas D-Bus.
2. **`asus_profile_set`: early-return se `platform_profile` já é o alvo**
   (case-insensitive). Evita reaplicação/idempotência em chamadas repetidas
   do `policy auto`/UI/teste.
3. **Reordenar passos da bateria para `asus_profile (Quiet)` antes de
   `cardwire integrated`**: em troca AC→bateria a quente (cardwire Hybrid,
   dGPU já ativa) o perfil é aplicado antes do bloqueio; não há D3cold para
   perder nesse cenário. No eco-boot (cardwire já Integrated) a ordem não
   evita o wake do asusd, por isso os itens 4–5 são necessários.
4. **Corrigir `simulated` no `policy_plan`:** usar `let sim = ac !=
   actual_ac;` para marcar `simulated` apenas quando a fonte efetiva difere
   da real (o ramo bateria estava invertido).
5. **Registrar/medir o wake como diagnóstico próprio** (ex.:
   `policy.wake_transitorio_dgpu`) para separar “política falhou” de “wake
   transitório conhecido”; não esconder o pico de 48 W da medição de consumo
   (medir depois de D3cold estável, como já feito no código atual).

**Definitiva (eliminar o D0):**

- **Opção A (recomendada após isolamento):** evitar que o `asusd` escreva
  atributos GPU/térmicos do `asus-armoury` quando a dGPU está bloqueada em
  D3cold/Integrated. Caminhos possíveis:
  - ajustar `/etc/asusd/asusd.ron` para desabilitar/neutralizar o grupo de
    tuning GPU no modo bateria (`dc_profile_tunings.Quiet.enabled=false` ou
    valores iguais aos atuais para não gerar write) e revisar
    `armoury_settings.PanelOverdrive`; manter EPP/curvas de ventoinha se não
    acordarem a GPU (testar);
  - ou fazer o helper aplicar `platform_profile=quiet` (+ EPP) sem passar
    pelo tuning do asusd, por exemplo com o asusd pausado temporariamente ou
    configuração dedicada (mais invasivo; preferir config do asusd se o
    produto puder gerenciá-la).
  - Se o atributo culpado for apenas `nv_temp_target`, alinhar o valor de
    `Quiet` com o valor atual (ex.: mesmo `NvTempTarget` do perfil base)
    evita o write e preserva o resto do perfil.
- **Opção B (Eco no boot):** aplicar o perfil `Quiet` antes de a dGPU entrar
  em D3cold (ex.: no boot, antes do `cardwired`/display manager, ou aceitar
  que o primeiro wake de boot já ocorre naturalmente até o D3cold assentar).
  Para o `policy auto` em sessão Eco já em D3cold, isso não resolve a troca
  AC→bateria posterior; a Opção A é necessária para esse caso.
- **Opção C (curto prazo de teste):** manter `_wait_d3cold_stable` antes da
  medição e considerar falha apenas se a dGPU não voltar a D3cold em 40 s ou
  se o consumo em D3cold estiver acima do esperado; documentar o wake de
  ~22 s como pendência conhecida. Não é correção de produto.

### 4.4 Patch sugerido — `daemon/src/bin/asustuf-helper.rs`

`cardwire_set` (linhas ~206-236):

```rust
    // NOVO: se já está no modo pedido, não reaplica nem para nvidia-powerd de novo
    let cur = cardwire_state();
    let already = cur["available"] == true
        && cur["service"].as_str() == Some("active")
        && cur["mode"].as_str().map(|m| m.eq_ignore_ascii_case(mode)).unwrap_or(false)
        && (mode != "integrated"
            || cur["nvidia_block_config"].as_str()
                .map(|s| s.to_ascii_lowercase().ends_with("true")).unwrap_or(false));
    if already {
        let lsof = cardwire_lsof_dgpu(&cur);
        return json!({
            "ok": true, "rc": 0, "requested": mode, "skipped": "already_in_mode",
            "panel_mux": panel_mux_state(), "state": cur, "dgpu_lsof": lsof,
        });
    }
```

`asus_profile_set` (linhas ~1293-1307):

```rust
fn asus_profile_set(profile: &str) -> Value {
    if !["Quiet", "Balanced", "Performance"].contains(&profile) {
        return json!({"ok": false, "error": format!("perfil invalido: {profile}")});
    }
    let current = read_trim("/sys/firmware/acpi/platform_profile").unwrap_or_default();
    if current.eq_ignore_ascii_case(profile) {
        return json!({
            "ok": true, "rc": 0, "profile": profile,
            "skipped": "already_current", "platform_profile": current,
        });
    }
    let (rc, out, err) = cmd_output("asusctl", &["profile", "set", profile]);
    thread::sleep(Duration::from_millis(300));
    json!({ "ok": rc == 0, "rc": rc, "profile": profile,
            "stdout": out.trim(), "stderr": err.trim(),
            "platform_profile": read_trim("/sys/firmware/acpi/platform_profile") })
}
```

`policy_plan` (linhas ~1309-1374) — corrigir `simulated` e ordem do ramo
bateria:

```rust
let sim = ac != actual_ac; // true só quando a fonte efetiva difere da real
let mut push_step = |steps: &mut Vec<Value>, mut step: Value| {
    if sim { step["simulated"] = Value::Bool(true); }
    steps.push(step);
};
// ... ramo bateria (exemplo):
if panel == "dgpu" {
    push_step(&mut steps, json!({"action": "mux_switch", "target": "igpu"}));
}
// perfil ANTES do bloqueio (troca a quente)
push_step(&mut steps, json!({"action": "asus_profile", "profile": "Quiet"}));
push_step(&mut steps, json!({"action": "cardwire", "mode": "integrated"}));
```

> Ajustar também o ramo AC para usar `push_step` (o `simulated` passa a ser
> `ac != actual_ac` nos dois ramos, em vez de testar só `actual_ac`); o
> importante é não inverter o ramo bateria e não mandar `cardwire` antes do
> perfil.

### 4.5 Teste de isolamento e validação

Automatizado em `bin/asustuf-quiet-wake-test` (ver
[quiet-wake-test.md](quiet-wake-test.md)): arma o boot Eco, mede o baseline,
o helper cardwire (early-return), o `cardwire set integrated` direto,
`asusctl profile set Quiet` original, a escrita direta de `platform_profile`
(com `asusd` ativo e parado) e cada atributo `asus-armoury` um a um; depois
testa as variantes de `/etc/asusd/asusd.ron` (desabilitar
`dc_profile_tunings.Quiet.enabled` e, se preciso, esvaziar
`armoury_settings`), valida `profile set Quiet`/`policy --execute`/repetição
sem nenhum wake e restaura tudo.

Roteiro manual equivalente (o script segue esta ordem): executar em boot Eco
(cardwired Integrated antes do DM) com dGPU em D3cold, coletando
`cardwire gpu 1 --power` a cada 0,5 s + `journalctl -k` + `journalctl -u asusd`;
restaurar atributos/perfil ao final.

1. **Baseline:** `cardwire gpu 1 --power` = D3cold; aguardar 30 s → deve
   permanecer D3cold.
2. **Isolar cardwire:** `asustuf-helper cardwire set integrated` (já
   Integrated); aguardar 30 s. Esperado após patch: `skipped` e **0** D0.
   Antes do patch, medir se ocorre D0 (e em quanto tempo).
3. **Isolar perfil:** `asusctl profile set Quiet` estando em `balanced`;
   aguardar 45 s. Esperado (baseline sem correção): D0 ~1 s depois + NVRM
   assert + retorno D3cold ~22 s.
4. **Isolar escrita direta:** com `asusd` ativo, escrever
   `/sys/firmware/acpi/platform_profile` = `quiet`; comparar com item 3
   (esperado: asusd reage e ocorre o mesmo wake). Com `asusd` parado
   temporariamente (só no teste), verificar se o write direto sozinho não
   acorda (ou se o write em si já acorda).
5. **Isolar atributos `asus-armoury`:** com dGPU em D3cold, escrever um a um
   os valores do perfil Quiet em
   `/sys/class/firmware-attributes/asus-armoury/attributes/<attr>/current_value`
   (`nv_temp_target`, `nv_dynamic_boost`, `ppt_pl1_spl`, `ppt_pl2_sppt`,
   `panel_overdrive`), monitorando D0/NVRM assert 30 s após cada um, e
   restaurando o valor anterior. Identificar o(s) atributo(s) que acordam.
6. **Validar correção:** após escolher a opção (ex.: desabilitar tuning GPU
   do asusd ou helper sem asusd tuning), repetir `policy --execute` em
   bateria a partir de `balanced` e de `quiet`; **critério:** 0 transições
   D3cold→D0 em 60 s, 0 `NVRM nvAssert` nesse intervalo, `platform_profile`
   `quiet`, cardwire Integrated/bloqueada, D3cold mantido; no teste de
   consumo de 2 min, `D3cold_em_todas=True` e média ~23–25 W.

### 4.6 Resultado do teste direcionado (2026-12-28 19:27–19:37)

Run `quiet-wake-20261228-192702` (boot Eco, bateria, `cardwire` ativo/bloqueado,
D3cold desde o login; relatório e evidências em
`results/20261228-192702-quiet-wake/`):

| Sonda | Acordou? | 1º fora D3cold | Fora D3cold | NVRM asserts | Leitura |
|---|---:|---:|---:|---:|---|
| baseline sem ação | não | — | 0 s | 0 | D3cold estável |
| `asustuf-helper cardwire set integrated` (early-return) | não | — | 0 s | 0 | `skipped=already_in_mode` |
| `cardwire set integrated` direto | não | — | 0 s | 0 | cardwire não acorda |
| `asusctl profile set Quiet` (original) | **sim** | 1,14 s | 21,93 s | 2 | write platform_profile + nv_temp_target |
| escrita direta `platform_profile=quiet` (asusd ativo) | **sim** | 1,04 s | 21,71 s | 4 | asusd reage e escreve atributos |
| escrita direta `platform_profile=quiet` (asusd **parado**) | **sim** | 2,07 s | 21,99 s | 2 | **platform_profile sozinho acorda** |
| escrita direta `nv_temp_target` 85→87 (asusd parado) | **sim** | 1,03 s | 21,71 s | 2 | atributo GPU acorda + assert |
| `nv_dynamic_boost` 0→0 | não | — | 0 s | 0 | `EINVAL` (max=0; não suportado) |
| `ppt_pl1_spl` 40→45 / `ppt_pl2_sppt` 60→35 | não | — | 0 s | 0 | `EBUSY`: exige fan curve ativa (escrita rejeitada) |
| `panel_overdrive` 1→0 | não | — | 0 s | 0 | não acorda |
| v1 (`dc_profile_tunings.Quiet.enabled=false`) Balanced→Quiet | **sim** | 2,22 s | 21,73 s | **0** | sem tuning/attrs, mas platform_profile ainda acorda |
| v2 (v1 + `armoury_settings={}`) Balanced→Quiet | **sim** | 2,22 s | 21,71 s | **0** | idem: limpar armoury_settings não elimina o wake |

- No run de 19:27, as mitigations v1/v2 foram marcadas FAIL porque o critério
  antigo do teste exigia 0 D3cold→D0 numa **troca Balanced→Quiet**; isso é
  impossível sem evitar a escrita de `platform_profile` (limitação
  ACPI/firmware). O teste foi atualizado para separar:
  1. troca explícita Balanced→Quiet: exige **0 NVRM asserts e 0 writes de
     atributos** (o wake de ~22 s do platform_profile é registrado como
     limitação);
  2. política em Eco já com perfil Quiet: exige **0 wake** (early-return);
  3. política com perfil diferente em D3cold: exige `skipped=d3cold_preservado`
     com **0 wake** (guarda do helper), adiando a troca para o próximo boot.
- Implementação de produto correspondente:
  - `eco enable/disable` gerencia `asustuf-eco-profile.service` (oneshot
    `Before=cardwired.service display-manager.service`, executa
    `asustuf-helper eco apply-boot-profile`: Quiet+EPP power na bateria,
    Performance+EPP balance_performance no AC, com a dGPU ainda em D0) e faz
    patch opt-in em `/etc/asusd/asusd.ron` (`change_platform_profile_on_ac/
    on_battery=false`, `dc_profile_tunings.Quiet.enabled=false`), restaurando
    ambos no disable;
  - `policy_plan/execute`: ordem perfil→cardwire, `simulated = ac != actual_ac`
    e guarda D3cold em `asus_profile_set(..., guard=true)`;
  - UI/documentação atualizadas com a causa real e a limitação de troca
    explícita em D3cold.

---

## 5. D3cold a quente com `cardwire Integrated` não ocorre

### 5.1 Evidências

- 2º run noturno: `cardwire.d3cold_1/2/3` FAIL em todos os ciclos
  (`184,4 s`, `120,2 s`, `120,3 s`), `cardwire gpu 1 --power` sempre `D0`;
  `lsof` do cardwire:
  - `/dev/nvidiactl`, `/dev/nvidia0`: `["python", "kwin_wayland", "RDD
    Process", "cardwired"]`;
  - `/dev/dri/renderD129`: `["kwin_wayland", "RDD Process", "cardwired"]`;
  - `/dev/dri/card0`: `["systemd", "systemd-logind", "kwin_wayland",
    "Xwayland"]` (mais `python` no primeiro ciclo).
  - `cardwire.block_2.dwell_60s` também FAIL (D0 após 60 s).
- O eBPF do cardwire nega novas aberturas (confirmado por
  `cardwire.block_*.acesso_negado`: `nvidia-smi` rc 9, `/dev/nvidiactl` e
  `card0` ENOENT) mas **não fecha** os descritores já existentes de
  KWin/Xwayland/RDD/systemd/logind.
- Eco-boot (`/var/log/asustuf-lab/eco-boot-20261228-151737/`): com o
  `cardwired` iniciado antes do `plasmalogin`, KWin nunca abriu a GPU 1
  (tentativa bloqueada registrada no journal) e a dGPU atingiu **D3cold já na
  primeira leitura** (`cardwire.d3cold_boot` PASS, `lsof` só `cardwired`).
  Mesmo resultado no boot do battery-test (D3cold em 0,0 s, `lsof` só
  `cardwired`).
- O journal do battery-test/eco-boot mostra `kwin_wayland[2083] tried to
  access GPU 1 (blocked by cardwire)` no boot Integrated, confirmando que a
  sessão sobe sem a dGPU quando o bloqueio existe antes do display manager.

### 5.2 Causa raiz (confirmada)

- D3cold exige que **todos** os clientes liberem os nós `/dev/nvidia*` e
  `/dev/dri/card0`/`renderD129` e que o runtime PM suspenda o PCI device.
  Numa sessão KDE já iniciada em Hybrid, KWin/Xwayland/RDD (e
  systemd/logind) já abriram esses nós; o LSM eBPF do cardwire não revoga
  fds existentes. Logo `cardwire set integrated` a quente é apenas bloqueio
  de novas aberturas/isolamento, **não** economia de energia da dGPU (ela
  permanece em D0). O único caminho validado para D3cold é iniciar a sessão
  com o `cardwired` já em Integrated (Eco no boot) — ou desabilitar a dGPU no
  firmware (`dgpu_disable=1`) e reiniciar.

### 5.3 Implicações para política, produto e UI

1. **Política `optimized-battery`:** ao mudar para bateria com sessão já
   aberta, `cardwire Integrated` não entrega D3cold; o ganho de bateria
   prometido não ocorre. A política deve deixar claro se está fazendo
   “bloqueio/isolamento” ou “Eco real”; para D3cold precisa de logout/reboot
   ou Eco no boot persistente. `dgpu_disable=1` + reboot é alternativa mais
   forte (desliga a dGPU no firmware), mas é intrusiva e não é escrita pela
   política atual (manter fora do automático; no máximo oferecer como opção
   manual documentada).
2. **Eco no boot persistente:** o repositório já ganhou (`asustuf-helper eco
   enable/disable`, status/e drop-ins) e a UI tem card “Eco no boot
   (persistente) — opt-in”; isso é o caminho correto para D3cold. Manter o
   aviso de que **é preciso reiniciar** para aplicar e que, em sessão iniciada
   em Eco, a dGPU fica indisponível para CUDA/MUX dGPU até logout/reboot (ou
   até desativar o Eco e reiniciar).
3. **UI:** no estado atual, `ui/qml/Main.qml` (~linha 972) ainda diz na
   política Optimized: “cardwire em Integrated (dGPU bloqueada por eBPF,
   **tende a D3cold**)”. Trocar por texto preciso, ex.:
   - “Na bateria: cardwire Integrated (bloqueia novas aberturas/CUDA). D3cold
     real só com **Eco no boot** ou após logout/reboot; em sessão já iniciada
     a dGPU permanece em D0.”
   - mostrar o estado real (`cardwire gpu 1 --power` / status) e um selo
     “D3cold: sim/não — reinicie para aplicar Eco”.
   - explicar que alternar para Hybrid depois de uma sessão Eco pode exigir
     logout/reboot para o KWin voltar a enxergar a NVIDIA (evidência do 1º
     run).
4. **`policy auto` × Eco:** a unidade `asustuf-policy.service` roda
   `policy --execute` após mudança AC↔bateria (quando opt-in). Em sessão Eco
   com dGPU em D3cold, a troca para bateria chama `asusctl profile set Quiet`
   e pode causar o wake do item 4 (e gravar atributos do asusd). Coordenar:
   não reaplicar perfil/tuning se já `quiet` (patch item 4) e, se o perfil
   precisar mudar, avaliar a Opção A (sem tuning GPU) para não acordar a dGPU
   à toa. Desativar `policy auto` durante `eco-boot`/`battery-test`/
   `night-lab` (já documentado em `docs/software.md`).
5. **Consumo:** o teste de bateria deve medir consumo apenas após D3cold
   estável (já implementado em `_wait_d3cold_stable`) e separar a média em
   D3cold da média com burst de wake; não usar o resultado de 2 min com D0
   como se fosse consumo de Eco. O valor estável observado foi ~23–25 W
   (pico de 48 W no wake do Quiet).

### 5.4 Teste de validação

- Já validado por leitura: (a) sessão Hybrid + `cardwire set integrated` a
  quente → D0 e `lsof` com KWin/Xwayland/RDD/systemd/logind; (b) boot com
  `cardwired` antes do display manager → D3cold e `lsof` só `cardwired`.
- Verificação de produto/UI: em Eco no boot, `aplicar política Optimized`
  não deve prometer D3cold adicional; se `eco enable` estiver ativo, testar
  AC→bateria com `policy auto` desligado e depois ligado, registrando D0/D3cold
  e se houve wake do `asusd`; validar texto/estado da UI e o requisito de
  reboot/logout ao sair do Eco.

---

## 6. Achados transversais de teste (correções objetivas)

1. **`rtc_acordou` falso positivo (`bin/asustuf-eco-boot:1404` e
   `bin/asustuf-battery-test` via `_run_battery_suspend`)**:
   - Evidência: battery-test alarme 30 s, retorno 11,4 s, `wake_irq=14`
     (`INTC1055:00`) vs `/sys/class/rtc/rtc0/device/irq` = `8`; kernel
     `PM: suspend exit` em ~15:32:00 enquanto o alarme era 15:32:20.
   - Correção: exigir `elapsed >= alarm - 5` (e registrar `early_wake` como
     FAIL), validar `wake_irq` contra IRQ do RTC/ACPI e salvar o valor em
     `wake_rtc`; no `night-lab` (`do_suspend`) também registrar `wake_irq`
     coerente (hoje `rtc_woke` usa `alarm-10 <= elapsed`, melhor que o
     eco/battery, mas ainda não olha IRQ).
2. **`policy_plan` `simulated` invertido (`daemon/src/bin/asustuf-helper.rs`
   ~1335-1361)**: em `policy --execute` real na bateria, o artefato 027
   listou `"simulated": true` nos dois passos. Usar `sim = ac != actual_ac`
   para os dois ramos (detalhe no item 4).
3. **Abortar em Xid 154/UVM fatal (`bin/asustuf-night-lab`)**: após o Xid
   154 em `hybrid_2` o run continuou 1,5 h e executou `blocked_1` com UVM
   fatal 0x60; deve levantar `CriticalAbort`/marcar `REBOOT_REQUIRED` e
   encerrar (ver snippet no item 2).
4. **Ordem/fases do night-lab**: hoje `build_phases` coloca `wake_hybrid_1`
   após `mux1` e `wake_hybrid_2` após `mux2`; isso continua expondo suspensão
   após MUX. Para teste seguro: separar em **dois boots** (boot A: MUX +
   GameVisual sem nenhuma suspensão; boot B: suspensões Hybrid/cardwire sem
   MUX) ou, no mínimo, rodar todas as suspensões antes do primeiro MUX e
   abortar se houver Xid 13/31/154. O teste final não deve usar
   `--risky-dgpu-suspend`.
5. **Documentação/aceite**: `docs/software.md` e `bin/asustuf-final-test`
   ainda falam que o cardwire “tende a D3cold”/D3cold na política; alinhar
   com o item 5 (Eco no boot necessário) e com o critério de entrada da
   suspensão (item 3). `docs/battery-test.md` deve refletir que
   `_wait_d3cold_stable` é mitigação de medição, não eliminação do wake do
   Quiet (item 4).

---

## Anexo — Arquivos e comandos de reprodução (somente leitura)

- Run noturno 2: `/var/log/asustuf-lab/20261228-053440/{report.md,lab.log,events.jsonl,artifacts/dmesg.log}`;
  artefatos 025/046 (Xid 13), 043/044 (Xid 31/154), 065/076/084 (D3cold FAIL).
- Run noturno 1: `/var/log/asustuf-lab/20261228-010044/artifacts/dmesg.log`
  (buscar `[10853.727248]` e `[10853.944250]`), `lab.log`.
- Battery-test: `/var/log/asustuf-lab/battery-test-20261228-152739/{eco.log,report.md,artifacts/027,028,029,032,036}`.
- Eco-boot: `/var/log/asustuf-lab/eco-boot-20261228-151737/{eco.log,report.md,artifacts/021,022}`.
- Logs de switch: `/var/log/asus-tuf-mux/helper-switch-1798448277-dgpu.log`,
  `helper-switch-1798451279-dgpu.log`, `helper-switch-1798454201-dgpu.log`,
  `helper-switch-1798452030-igpu.log`, `helper-switch-1798455072-igpu.log`.
- Journals atuais: `journalctl -b 0` (battery-test) e `journalctl -b -1`
  (eco-boot); o journal do run noturno não está mais retido (boots antigos
  rotacionados), por isso as evidências do run noturno vêm de `dmesg.log`,
  `lab.log` e artefatos.
- Leituras feitas para esta análise (sem root): `cardwire`/`journalctl -b`/
  `dmesg` dos logs gravados, `/proc/driver/nvidia/params`,
  `/sys/class/rtc/rtc0/device/irq`, `/proc/interrupts`,
  `/sys/firmware/acpi/platform_profile`, `/etc/asusd/asusd.ron`,
  `/sys/module/nvidia_drm/parameters/*`.

---

## Nota de escopo futuro — suporte a outros fabricantes (não-ASUS)

O TUF Control é hoje **somente para notebooks ASUS** (validado no FX507VV) e
depende de `asusctl`/`asusd` para perfis, `armoury` e curvas de ventoinha. O
instalador do Flatpak só instala `asusctl` automaticamente quando detecta
fabricante ASUS. Para o futuro suporte ao **Acer Nitro V15** e a outros
fabricantes será necessário criar um substituto/abstração do `asusctl`
(perfis de energia, ventoinhas, limites de CPU/GPU e RGB por fabricante) e
adaptar driver/MUX/detecção de hardware; até lá, não prometer suporte
não-ASUS. Registrado também em `README.md`, `docs/software.md` e
`docs/checklist-implementacao.md`.

---

## Correções de segurança aplicadas (issue #1)

O modelo de privilégios foi endurecido: `asustuf-helper` (seguro, na regra
polkit) e `asustuf-admin` (fora da regra, exige autenticação para MUX, Eco,
Modo manual, modern-standby, política automática, power-sync, cardwire e RGB
persistente); `mux_switch` tem defesa adicional; o instalador/helper/daemon
bloqueiam modelos diferentes do FX507VV; o instalador de dependências exige
confirmação explícita; e `modern-standby` recusa sobrescrever configs de
terceiros, com backup dos arquivos gerenciados. Detalhes em
`docs/seguranca-pkexec.md`. Ainda pendentes da issue #1: CI (item 3), testes
de regressão de parsing (item 4), aviso de `preferAccuracy` na UI (item 5) e
build do Rust dentro do Flatpak (item 9). O mapa de pesquisa TUF/ROG 2021+ está
em `docs/pesquisa-multimodelo/`.
