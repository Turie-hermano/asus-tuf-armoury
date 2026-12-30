# Pesquisa multi-modelo ASUS TUF/ROG (2021+) — índice e mapa de capacidades

**Data:** 30/12/2026  
**Modelo de referência (único validado hoje):** ASUS TUF Gaming F15 **FX507VV**  
**Escopo da pesquisa:** notebooks gamers ASUS **TUF** e **ROG** lançados a partir de 2021.  
**Agentes de pesquisa:** dois subagentes independentes usando exclusivamente o modelo
`opencode/deepseek-v4.1-flash-free`, um para ROG e outro para TUF, com instrução
adicional para mapear os dados/gates necessários no FX507VV e evitar chamadas
incorretas de hardware.

> **Aviso:** este material é pesquisa documental + sondagem somente leitura do
> FX507VV. Ele **não** habilita suporte a outros modelos nesta versão. O suporte
> continua **somente FX507VV**; o instalador recusa outros modelos e o helper
> bloqueia escritas de hardware fora dele (ver
> [`../seguranca-pkexec.md`](../seguranca-pkexec.md)). Nada aqui autoriza chamar
> MUX, `asusctl armoury`, curvas de ventoinha ou RGB em um SKU antes da leitura
> de capacidades/faixas no próprio aparelho.

## Arquivos

| Linha | Relatório legível | Dados estruturados | Conteúdo |
|---|---|---|---|
| **TUF 2021+** | [`tuf-2021+.md`](tuf-2021+.md) | [`tuf-2021+.json`](tuf-2021+.json) | 28 modelos/famílias, catálogo de 12 gates (G01–G12), 12 riscos, 47 fontes, seção do FX507VV |
| **ROG 2021+** | [`rog-2021+.md`](rog-2021+.md) | [`rog-2021+.json`](rog-2021+.json) | 45 modelos/famílias, 20 checks de capacidade (CHK-01..20), 14 gates (G-01..14), 14 riscos (R-01..14), seção do FX507VV |

Os dois JSONs foram validados com `python3 -m json.tool`. Campos sem confirmação
usam `null`, `[]` ou `"unknown"` e o nível de confiança (`alta`/`media`/`baixa`).

## Resumo comparativo

| Tema | TUF 2021+ | ROG 2021+ |
|---|---|---|
| MUX em 2021 | Só Optimus (sem MUX) | Quase toda a linha sem MUX; exceção confirmada: Zephyrus Duo 15 SE GX551 |
| MUX em 2022 | MUX Switch em FX517/FX507/FA507/FA707 | MUX Switch expandido para a linha (GA402, GA503R, GU603Z, GX650, Strix 2022 etc.) |
| MUX em 2023+ | MUX + Advanced Optimus (Windows) na maioria; exceções FA506NCR/NF, FA507NUR, FA617 | MUX + Advanced Optimus na maioria dos SKUs NVIDIA (2023+); all-AMD (G513QY, GA402RJ/RK) é fluxo separado |
| Advanced Optimus no Linux | Não existe troca automática; MUX é manual/adiado (`gpu_mux_mode`/`dgpu_disable`, reboot) | Idem; `supergfxctl` deprecado e `cardwire` experimental (D3cold só no boot antes do display manager) |
| Atributos de energia | `asus-armoury` por DMI/SKU; PPT depende de curva ativa (`EBUSY`); legado `asus-nb-wmi` pode divergir | `requires_fan_curve=true` comum em 2022+ (`-EBUSY` sem curva); all-AMD usa `ppt_apu_sppt`/`ppt_platform_sppt`, nunca `nv_*`/`nvidia-smi` |
| Ventoinhas | Curvas de 8 pontos; CPU/GPU; validar por SKU | 8 pontos; 2 ventoinhas vs 3 (`mid` em G614/G634/G814/G615/G835, GU605/GA605/GU606 etc.) |
| RGB/Aura | 1-Zone via asus-wmi na maioria (`cmd=1` grava BIOS); A14 2024/2025 é Single Light sem RGB; FA607NUG/NUQ exigem `aura_support.ron` específico | Layouts `aura_support.ron` por board DMI (ga401q, g513i, gx502, g634j-per-key, g814ji-per-key etc.); AniMe Matrix/Vision e Slash Lighting exigem validação |
| Tela/brilho | FX507VV só `nvidia_wmi_ec_backlight` (precisa `i915.enable_dpcd_backlight=1` no iGPU); variação por painel/SKU | Backlight pode ser `intel_backlight`, `amdgpu_bl*`, `acpi_video*` ou `nvidia_wmi_ec_backlight`; OLED 2024+ e MiniLED; `panel_overdrive` não se aplica a OLED sem confirmação |
| Bateria/carga | `charge_mode`/threshold variam (FX507VV tem 85%; FA506NCR sem limite de carga encontrado) | Limite de carga amplamente suportado (20–100%), mas ler por SKU |
| Riscos críticos | MUX pode apagar tela/travar reboot; D3cold/NVRM (`platform_profile`/`nv_*` acorda ~22s, `nvAssert`/Xid); PPT `EBUSY`; RGB `cmd=1` grava BIOS | Idem + all-AMD sem `nv_*`; Flow X13 2021/Flow Z13 2025 sem dGPU interna; XG Mobile; ABI NVIDIA/RTX 50 não validada universalmente |

## Dados do modelo de referência FX507VV (resumo)

- **DMI/PCI:** `product_name` contém `FX507VV`; validar também vendor ASUS, PCI IDs de iGPU Intel e dGPU NVIDIA, BIOS/kernel.
- **Energia:** `ppt_pl1_spl` 40 (28–135), `ppt_pl2_sppt` 70 (28–135), `nv_dynamic_boost` 25 (5–25), `nv_temp_target` 80 (75–87); curvas de 8 pontos em `pwm1`/`pwm2` (CPU habilitada, GPU desabilitada). A cópia legada `asus-nb-wmi` divergiu do `asusctl armoury get` (5/5/75/5 vs 40/70/80/25).
- **MUX:** `gpu_mux_mode` + `dgpu_disable` (Integrated/Hybrid/Ultimate); conector interno `card1-eDP-1` (iGPU) em Hybrid; eDP-2 na dGPU em Ultimate.
- **Brilho/GameVisual:** apenas `/sys/class/backlight/nvidia_wmi_ec_backlight` (max 100) e necessidade de `i915.enable_dpcd_backlight=1` no iGPU; GameVisual KMS validado no i915.
- **Riscos:** não escrever `platform_profile`/`nv_temp_target` em D3cold sem checar energia da dGPU; não chamar MUX sem autorização; não usar `cmd=1` de RGB como teste.

As seções `Dados necessários no modelo de referência FX507VV para evitar chamadas
incorretas de hardware` dos dois JSONs detalham os checks somente leitura, as
chamadas de risco e as regras de decisão. Cada modelo/família nos relatórios
traz os gates aplicáveis.

## Como usar na implementação futura

1. **Camada de capacidades:** ler DMI/PCI/kernel/`asus-armoury`/hwmon/backlight antes de qualquer escrita; nunca assumir atributo por nome comercial.
2. **Perfis por família/SKU:** usar os gates e faixas lidos no aparelho; manter modelos não validados em modo somente leitura + aviso (como já ocorre hoje fora do FX507VV).
3. **Fluxos separados:** all-AMD (sem `nv_*`/`nvidia-smi`), sem dGPU interna, sem MUX (2021) e com MUX/Advanced Optimus exigem caminhos distintos.
4. **Validação real:** cada modelo precisa ser validado em hardware/BIOS antes de sair de "não suportado"; dados públicos têm lacunas explícitas (faixas de PPT/TGP, curvas, MUX 2021 inferido, AniMe/Slash, ABI NVIDIA).
5. **Substituto do `asusctl`:** para outros fabricantes (ex.: Acer Nitro V15), planejar uma abstração por fabricante; a pesquisa cobre apenas ASUS TUF/ROG.

## Limitações da pesquisa

- Sem validação em hardware de cada SKU; o snapshot detalhado é apenas do FX507VV.
- Faixas de PL/TGP, curvas de ventoinha, RGB e MUX podem variar por BIOS/região/SKU e não são públicas de forma confiável.
- Foram excluídos do escopo ROG/TUF não-notebook (ex.: handhelds/desktops) e não há promessa de cobertura completa de todos os SKUs.
- O relatório ROG registra 4 exclusões explícitas e o TUF registra lacunas globais; consulte os JSONs/MDs antes de usar um dado como certo.
