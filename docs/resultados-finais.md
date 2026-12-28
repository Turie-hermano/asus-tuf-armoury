# Resultados do teste final de hardware — 2026-12-28

Este documento arquiva o resultado do **teste final guiado** (`bin/asustuf-final-hardware-test`,
Etapas A/B/C) executado em 2026-12-28. Os relatórios brutos estão versionados em:

- `results/20261228-185611-final-hardware/{report.md,report.json}`
- `results/20261228-185735-battery-test/{report.md,report.json}`

Logs completos (artefatos, snapshots, journals) permanecem em
`/var/log/asustuf-lab/final-hardware-20261228-185611/` e
`/var/log/asustuf-lab/battery-test-20261228-185735/`.

## Placar consolidado

| Etapa | PASS | FAIL | SKIP |
|---|---:|---:|---:|
| A — estática (sem root/hardware) | 5 | 0 | 0 |
| B — na tomada, AC (driver + suspensão Hybrid + GameVisual + 1 ciclo MUX + brilho por modo + cardwire + política simulada) | 67 | 0 | 2 |
| C — pós-reboot, na bateria (Eco/boot + D3cold + política Optimized real + consumo + suspensão + estado final + limpeza) | 58 | 1 | 2 |
| **Total** | **130** | **1** | **4** |

**Limpeza/restauração:** OK em todas as etapas.
**Boots:** B em `6190c6f2…`; C (boot armado com `cardwired` antes do display manager) em `c9f98268…`.
**Data/horário:** 2026-12-28 18:56–19:03 (-03:00).

## O que passou (evidência real de hardware)

- **Estática (A):** `asustuf-final-test --static` 21 PASS, self-tests do final-test/final-hardware,
  driver presente e scripts 5/5.
- **Driver `asus-tuf-control` (B):** ABI `620.85.02` igual entre fonte e kernel, `.ko` local
  presente, `asustuf-mux-status --sysfs-only` OK, `preflight` read-only PASS, módulo descarregado.
- **Suspensão Hybrid na tomada (B):** `rtcwake -m no -s 25` + `systemctl suspend` (logind);
  `PM: suspend exit` real em **28,0 s**, fonte RTC confirmada por `rtc_irq_delta=1`
  (`rtc_contagem`; o firmware reporta o alarme por ACPI SCI IRQ 9), `wakealarm` consumido,
  KWin PID preservado, eDP-1/Intel, brilho 11%, **0 erros pós-wake**; 11 avisos de entrada
  (EACCESS/placeholder = perda de DRM master em troca de VT) registrados como known-issue.
  Sem Xid 31/154/UVM.
- **GameVisual no iGPU:** 9/9 modos com `GAMMA_LUT` real (1024 entradas, não-identidade) e
  retorno a EDID.
- **MUX ao vivo — 1 ciclo controlado (B):** `iGPU→dGPU` em 1,33 s e `dGPU→iGPU` em 1,60 s,
  KWin PID preservado; saída validada em ambos os lados (`eDP-2` no KWin + `nvidia-smi
  display_active=Enabled`; retorno `eDP-1`/Intel); **zero Xid 13**.
- **Brilho por modo (dois níveis, como no Windows) — PASSOU nas duas direções:**
  - preparado `igpu=50%`, `dgpu=80%` via `asustuf-brightness`;
  - log do `asustuf-mux-switch`: `brightness: por modo -> igpu=50% guardado; dgpu=80%`
    e `bruto do EC após a troca`;
  - `mux1.brilho_dgpu`: persistidos `{igpu: 50, dgpu: 80}`, brilho atual **80,0%** (após o
    reapply pós-KWin/PowerDevil);
  - GameVisual no dGPU (cinema, fps, eyecare-l4) preservou o modo e não sobrescreveu o brilho;
  - retorno: `brightness: por modo -> dgpu=80% guardado; igpu=50%`, atual **50,0%**,
    persistidos `{igpu: 50, dgpu: 80}`.
- **cardwire (B):** bloqueio Integrated, acesso negado (`ENOENT` em `/dev/nvidiactl`,
  `/dev/nvidia0`, `card2`, `renderD129`; `nvidia-smi` rc 9), desbloqueio Hybrid com acesso
  restaurado e serviço parado no fim. D3cold a quente ficou SKIP (limitação conhecida).
- **Daemon/helper/política simulada (B):** status OK, ABI OK, daemon D-Bus respondeu,
  planos AC (`hybrid`+`Performance`) e bateria (`integrated`+`Quiet`) corretos.
- **Boot Eco na bateria (C):** `cardwired` ativo em **6,459 s** < `plasmalogin` em
  **6,478 s** < 1ª linha do KWin em **17,407 s**; `Integrated` sem fallback; KWin Intel/eDP-1;
  dGPU bloqueada e inacessível; `nvidia-powerd` inativo; D3cold em **22,1 s**; nenhum
  segurador da sessão no `lsof`.
- **Política Optimized real (C):** `policy --execute` → `platform_profile='quiet'`,
  cardwire Integrated/bloqueado, dGPU bloqueada.
- **Consumo (C):** 13 amostras em 120 s, 100% em D3cold, fonte em bateria; potência média
  **12,44 W** (min 10,2 / max 20,6 W), autonomia estimada **~5,1 h**.
- **Suspensão na bateria (C):** `rtcwake -m mem -s 30`, retorno em **32,9 s**, RTC confirmado
  (revalidação `rtc_contagem`), KWin/eDP-1/Intel, brilho 11%, perfil `quiet`, D3cold de volta
  em 18,1 s, 0 erros pós-wake; sem Xid crítico.
- **Estado final e limpeza (C):** `platform_profile` restaurado para `balanced`, brilho 11%,
  cardwired `disabled/inactive`, `/etc/cardwire` e `/var/lib/cardwire` restaurados, drop-ins
  removidos, `nvidia-powerd` ativo, módulo descarregado, KWin 2064 no iGPU, `dmesg` sem
  críticas.

## As 4 pendências registradas (SKIP/known-issue)

1. **`suspend.eaccess_entry_conhecido` (B) / `known_issue.eaccess_entry_bateria` (C):**
   no instante da entrada da suspensão o KWin registra `Atomic commit failed: EACCESS` e ~11
   apps criam placeholder (`There are no outputs`). Causa confirmada: perda de DRM master em
   troca de VT/console (não é o eBPF do cardwire); pós-wake recupera com o mesmo PID e saída
   normal. Aviso documentado, critério de sessão é o pós-wake.
2. **`cardwire.d3cold_a_quente`: SKIP** — `cardwire Integrated` a quente não atinge D3cold
   porque KWin/Xwayland/RDD/systemd/logind mantêm fds abertos; o eBPF só bloqueia novas
   aberturas. D3cold real só no boot Eco (validado na Etapa C).
3. **`known_issue.politica_quiet_wake`: SKIP** — ao aplicar `Quiet` via `asusctl`/`asusd` a
   dGPU acorda de D3cold→D0 por ~24 s (escritas do `asusd` em atributos do `asus-armoury`,
   como `nv_temp_target`/PPT/`panel_overdrive`) e volta a D3cold; o consumo foi medido depois
   de estabilizar (12,44 W). Continua como pendência real de produto (ver
   [pendencias-tecnicas.md](pendencias-tecnicas.md), seção 4).
4. **`battery.d3cold_pos_politica` (FAIL no relatório bruto):** **falso negativo do próprio
   teste** — `_wait_d3cold_stable` comparava sempre as duas últimas amostras (espaçadas por
   ~2 s) e por isso nunca aceitava a sequência estável de 4 s; a dGPU voltou a D3cold em
   **24,1 s** e permaneceu em D3cold nas 15 leituras seguintes/consumo. Corrigido em
   `bin/asustuf-battery-test` (compara o início e o fim da sequência contínua; teste unitário
   adicionado). Com a correção, o resultado funcional deste run é **131 PASS / 0 FAIL / 4
   SKIP**; o relatório bruto foi preservado sem alteração em `results/`.

## O que continua faltando (foco)

- **Política Quiet → wake transitório da dGPU (~22 s):** investigação concluída
  em 2026-12-28 com `bin/asustuf-quiet-wake-test` (resultado em
  `results/20261228-192702-quiet-wake/`): a escrita de `platform_profile` em
  D3cold acorda a dGPU ~22 s mesmo sem `asusd`/tuning; `nv_temp_target` gera o
  `NVRM nvAssert`. Mitigação implementada no helper/eco/UI: early-return quando
  o perfil já é o alvo, guarda D3cold na política (`skipped=d3cold_preservado`),
  unit `asustuf-eco-profile.service` + patch opt-in em `/etc/asusd/asusd.ron`
  para aplicar o perfil no início do boot (antes do D3cold) e desligar trocas
  automáticas/tuning DC Quiet. **Falta validar em hardware** com `eco enable`
  real + reboot (teste direcionado/final atualizados).
- `Xid 13` em ciclos repetidos de MUX (política atual: 1 ciclo por boot; validado sem Xid 13).
- `Xid 31/154` ao suspender depois de MUX ao vivo no mesmo boot (política atual: suspender
  antes do MUX ou em boot limpo; o teste recusa boot com MUX/Xid prévio).
- Fallback WMI (`asustuf-mux-reboot-wmi`) e instalação real via `makepkg`/`dkms` ainda não
  exercitados em hardware/VM.
- `asustuf-helper eco enable/disable` e `policy auto enable/disable` reais como root (validados
  por dry-run/self-tests; falta teste real em hardware).
