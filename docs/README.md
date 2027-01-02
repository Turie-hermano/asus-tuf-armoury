# Documentação / Documentation

Este diretório reúne a documentação técnica do **asus-tuf-armoury**,
majoritariamente em português do Brasil. Esta página funciona como índice
bilíngue (PT/EN) para orientar quem lê em inglês.

This directory contains the technical documentation for **asus-tuf-armoury**,
mostly in Brazilian Portuguese. This page is a bilingual (PT/EN) index to help
English readers find each document.

> Documentos de validação e pesquisas registram o estado histórico da máquina
> de teste (FX507VV) nas datas indicadas; comandos mutantes citados nesses
> documentos não devem ser executados sem ler os avisos de segurança.
>
> Validation and research documents record the historical state of the test
> machine (FX507VV) on the dates shown; mutating commands mentioned there must
> not be run without reading the safety notices.

| Documento | Português | English |
|---|---|---|
| [software.md](software.md) | Arquitetura e uso do software Linux (daemon, helper, UI, GameVisual, Eco, política, Flatpak). | Linux software architecture and usage (daemon, helper, UI, GameVisual, Eco, policy, Flatpak). |
| [multi-kernel.md](multi-kernel.md) | Gate `asustuf-mux-compat`, resolução de módulo/vermagic, DKMS e fallback seguro. | `asustuf-mux-compat` gate, module/vermagic resolution, DKMS and safe fallback. |
| [seguranca-issue-1.md](seguranca-issue-1.md) | Segurança por padrão, allowlist polkit, agente estreito de MUX e suporte multimodelo. | Secure-by-default design, polkit allowlist, narrow MUX agent and multi-model support. |
| [pendencias-tecnicas.md](pendencias-tecnicas.md) | Pendências técnicas conhecidas, causas prováveis e mitigações. | Known technical issues, likely causes and mitigations. |
| [verificacao-futura.md](verificacao-futura.md) | Plano de verificação futura e limitações conhecidas. | Future verification plan and known limitations. |
| [resultados-finais.md](resultados-finais.md) | Resultados do teste final guiado de hardware em 2026-12-28. | Results of the guided final hardware test on 2026-12-28. |
| [final-test.md](final-test.md) | Harness `asustuf-final-test`: verificações estáticas e roteiro manual. | `asustuf-final-test` harness: static checks and manual roadmap. |
| [final-hardware-test.md](final-hardware-test.md) | Teste de aceite guiado de ponta a ponta (Etapas A/B/C). | Guided end-to-end hardware acceptance test (Stages A/B/C). |
| [battery-test.md](battery-test.md) | Teste real na bateria após Eco no boot (política Optimized, consumo, suspensão). | Real battery test after Eco at boot (Optimized policy, consumption, suspend). |
| [eco-boot.md](eco-boot.md) | Eco persistente desde o boot com `cardwired` Integrated antes do display manager. | Persistent Eco from boot with `cardwired` Integrated before the display manager. |
| [quiet-wake-test.md](quiet-wake-test.md) | Teste direcionado do wake transitório da dGPU no perfil Quiet. | Targeted test of transient dGPU wake on the Quiet profile. |
| [brilho-por-modo.md](brilho-por-modo.md) | Brilho por modo do MUX (`igpu`/`dgpu`, dois níveis como no Windows). | Per-MUX-mode brightness (`igpu`/`dgpu`, two levels like on Windows). |
| [laboratorio-noturno.md](laboratorio-noturno.md) | Orquestrador e entrada única do laboratório de validação noturno. | Orchestrator and single entry point for the nightly validation lab. |
| [integracao-asusctl-mapa.md](integracao-asusctl-mapa.md) | Mapa técnico da integração com `asusctl`/`asusd` e atributos de firmware. | Technical map of the `asusctl`/`asusd` integration and firmware attributes. |
| [integracao-asusctl-extensoes.md](integracao-asusctl-extensoes.md) | Fronteira entre o que é delegado ao `asusctl`/`asusd` e as extensões próprias. | Boundary between `asusctl`/`asusd` delegation and project-specific extensions. |
| [design-armoury-gpt-6-luna.md](design-armoury-gpt-6-luna.md) | Especificação de UI inspirada no Armoury Crate 6.7.6.0. | UI specification inspired by Armoury Crate 6.7.6.0. |
| [checklist-implementacao.md](checklist-implementacao.md) | Checklist de implementação e itens pendentes de UI/backend. | Implementation checklist and pending UI/backend items. |
| [pesquisa-recursos-asus.md](pesquisa-recursos-asus.md) | Pesquisa documental sobre recursos ASUS/Armoury Crate no FX507VV. | Documentary research on ASUS/Armoury Crate features on the FX507VV. |

Documentos auxiliares fora de `docs/` / Auxiliary documents outside `docs/`:

- [../PEDIDO-COLETA-WINDOWS-DADOS.md](../PEDIDO-COLETA-WINDOWS-DADOS.md) — pedido de coleta de dados do Windows / Windows data collection request.
- [../flatpak/README.md](../flatpak/README.md) — Flatpak (PT) / [English](../flatpak/README.en.md).
- [../driver/README.md](../driver/README.md) — driver `asus-tuf-control` (PT) / [English](../driver/README.en.md).
- `img/` — capturas usadas no README / screenshots used in the README.
