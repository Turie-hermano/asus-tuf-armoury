# Verificação futura — Armoury recriado / TUF Control

Anotado em 2026-12-28 para revisarmos quando houver mais tempo. Complementa a
lista do driver em `driver/docs/verificacao-futura.md` (commit `d5558c1`).

## Estética — requisito explícito do usuário

A UI do Armoury recriado deve ter **estética extremamente próxima ao Armoury
Crate original** (não apenas funcional). Antes de considerar a etapa visual
pronta, revisar lado a lado com as telas/referências do Armoury Crate:

- layout/densidade, cards, agrupamento de informações, navegação lateral,
  hierarquia de títulos, ícones, paleta/acentos, tipografia, raios/cantos,
  bordas/sombras e espaçamentos muito próximos às referências;
- páginas GPU/MUX, Sistema/Energia, Bateria (Eco/Política), GameVisual, Aura,
  Áudio/Easy Effects e Atualizações com acabamento consistente e polido, sem
  aparência de protótipo ou componentes genéricos;
- conferir em 2560×1440 @ 1.2x (e resolução menor) sem cortes, sobreposições,
  textos truncados ou quebras de layout;
- só encerrar após revisão visual do usuário (comparação lado a lado).

## Hardware/software pendente de validação

1. **Eco no boot novo (`eco enable/disable`)** — validar em hardware com root:
   unit `asustuf-eco-profile.service` aplicando Quiet+EPP `power` (bateria) ou
   Performance+EPP `balance_performance` (AC) antes do cardwired/display
   manager (dGPU ainda em D0); patch opt-in de `/etc/asusd/asusd.ron`
   (`change_platform_profile_on_ac/on_battery=false`,
   `dc_profile_tunings.Quiet.enabled=false`); `eco status` com
   `asusd_guard.ok=true`; `eco disable` restaurando ron/unit e reiniciando o
   asusd. Ver `/var/log/asustuf-eco/eco-boot.log`.
2. **Política/Quiet em D3cold** — após o boot Eco em bateria:
   `policy --execute` já em Quiet/Integrated deve ser early-return (0 wake e 0
   `NVRM nvAssert`); com perfil diferente em D3cold deve retornar
   `skipped=d3cold_preservado` sem acordar; troca explícita de perfil em D3cold
   ainda acorda ~22 s (limitação ACPI/firmware), porém sem NVRM assert nem
   writes de atributos. Rodar o `./bin/asustuf-quiet-wake-test` atualizado
   (setup+reboot e verificação) e arquivar o relatório em `results/`.
3. **Teste final / battery-test** — reexecutar após o Eco novo; consumo com
   D3cold em todas as amostras, política sem wake quando o perfil já sobe
   Quiet; reavaliar `known_issue.politica_quiet_wake` e
   `_wait_d3cold_stable`.
4. **Política automática AC↔bateria** — validar `policy auto enable/disable`
   reais como root; confirmar que a guarda D3cold adia a troca de perfil em Eco
   e que a ida/volta de carregador não acorda a dGPU inesperadamente (cardwire
   hybrid/integrated + perfil de boot).
5. **Driver `asus-tuf-control`** — o submódulo `driver/` agora aponta para
   `d5558c1`: inclui hook de suspensão `asustuf-mux-suspend-guard` (Xid 31/154),
   limite de 1 ciclo por boot via `/run/asustuf-mux/live-switch.state`
   (override `ASUSTUF_MUX_ALLOW_MULTI=1` só para laboratório) e udev `change`
   único após `connected` (mitigação Xid 13). Validar em hardware: 1 ciclo sem
   Xid 13; 2º ciclo recusado; suspensão bloqueada após MUX ao vivo e liberada
   após reboot; fallback WMI; `makepkg`/DKMS real. O laboratório noturno que
   roda múltiplos ciclos precisa exportar/encaminhar `ASUSTUF_MUX_ALLOW_MULTI=1`
   (e o teste final deve continuar com 1 ciclo por boot).
6. **Testes estáticos** — manter `asustuf-final-test --static` e self-tests
   passando após as mudanças do outro agente.
