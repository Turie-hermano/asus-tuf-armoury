# MUX ao vivo multi-kernel (`asustufmux`)

## Arquitetura

O software (`asus-tuf-armoury` v0.4.4+) e o driver (`asus-tuf-control`) são
separados por uma fronteira somente leitura: `driver/bin/asustuf-mux-compat`
decide se o MUX ao vivo pode ser usado no kernel atual, sem root, rede ou
efeitos colaterais. Ele nunca chama `insmod`/`modprobe`/`rmmod`.

- `asustuf-mux-compat status` — diagnóstico humano.
- `asustuf-mux-compat status --json` — JSON válido sem `jq`/Python; campos:
  `available`, `state`, `reasons`, `model`, `model_supported`,
  `display_mux_detected`, `kernel_release`, `module_path`, `module_vermagic`,
  `module_loaded`, `proc_exists`, `nvidia_driver`, `nvidia_abi_expected`,
  `nvidia_abi_ok`.
  - `model_supported`: `true` somente para DMI ASUS + modelo validado
    (atualmente `FX507VV`); é trava de validação de software.
  - `display_mux_detected`: detecção física independente do modelo — `true`
    se houver conector eDP na iGPU e na dGPU (por vendor PCI + sysfs DRM),
    ou se houver eDP em uma GPU + atributo `gpu_mux_mode` do asus-wmi
    (boot direto no MUX dGPU: o i915 pode desabilitar o conector eDP, mas o
    firmware continua expondo o MUX).
  - `available`: **somente** `true` com `model_supported=true` +
    `display_mux_detected=true` + kernel/vermagic + ABI NVIDIA + demais
    condições OK. Um FA607NUQ/ROG com mux físico fica
    `model_supported=false`, `display_mux_detected=true`, `available=false`;
    uma máquina sem eDP nas duas GPUs fica `display_mux_detected=false` e
    `available=false`.
- `asustuf-mux-compat assert` — rc=0 somente se o MUX ao vivo puder ser usado;
  rc=1 com explicação clara. `force=1` é rejeitado e nunca libera mutação.

Resolução do módulo: prefere o módulo instalado para o kernel em execução via
`modinfo -k "$(uname -r)" -n asustufmux`; se não houver um compatível, usa
`driver/kernel/asustufmux.ko`. O `vermagic` precisa casar com `uname -r`.

O gate também verifica:

- DMI: fabricante ASUS (sys/board) **e** modelo contendo `FX507VV` (trava de
  validação em hardware validado; não é usada para fixar EDID, `_DOD`/`_ADR`,
  GPU ou conector — esses continuam descobertos em runtime);
- `ASUSTUFMUX_ABI_VERSION` em `driver/kernel/asustufmux.c` (hoje `620.85.02`)
  contra `/proc/driver/nvidia/version`;
- presença/estado de `/proc/asustufmux` e do módulo carregado.

`driver/bin/asustuf-mux-preflight` chama o compat no início e recusa cedo,
antes de carregar módulo ou avaliar ACPI. Só em compatibilidade confirmada ele
segue read-only (`allow_switch=0`). `asustuf-mux-switch` roda o preflight e seu
`load_asustufmux` repete o `assert` antes de qualquer `insmod`/`modprobe`; em
falha não há fallback ACPI/EC/GPIO/MMIO inseguro. A unit systemd opt-in mantém
a superfície estreita (`igpu|dgpu`) e usa esse mesmo caminho.

## Matriz de estados e fallback

| `state` | Condição | `available` | `assert` | Fallback seguro |
|---|---|---|---|---|
| `ready` | DMI/modelo/kernel/módulo/NVIDIA OK, módulo não carregado | `true` | 0 | Preflight read-only pode carregar com `allow_switch=0` |
| `loaded` | Idem, módulo carregado e `/proc/asustufmux` presente | `true` | 0 | Consulta/uso somente após opt-in explícito do switch |
| `unsupported_model` | DMI não ASUS ou modelo sem `FX507VV` (ex.: FA607NUQ) | `false` | 1 | Nada de MUX ao vivo; demais funções do software seguem; WMI com reboot é opt-in separado |
| `missing_module` | Sem módulo instalado compatível e sem `.ko` local | `false` | 1 | Nada de `insmod`; compilar via DKMS/headers ou usar fallback WMI opt-in |
| `kernel_mismatch` | `.ko` de outro kernel (vermagic divergente/ilegível) | `false` | 1 | Nada de `insmod`; rebuild DKMS para o kernel atual |
| `nvidia_abi_mismatch` | Driver NVIDIA difere de `620.85.02` ou versão ilegível | `false` | 1 | Nada de `insmod`; revisar structs RM/ABI em nova versão do módulo |
| `no_display_mux` | Sem eDP nas duas GPUs/em uma GPU com `gpu_mux_mode` (sem mux físico detectado) | `false` | 1 | Nada de `insmod`/troca; modelo pode ser suportado, mas falta hardware |
| `proc_missing` | Módulo carregado mas `/proc/asustufmux` ausente | `false` | 1 | Recusar; não prosseguir para troca |

Incompatibilidade nunca é resolvida com `force=1` para mutação. O módulo só
aceita `force=1` para diagnóstico read-only e continua recusando comandos
mutantes quando a ABI diverge.

## DKMS vs módulo pré-compilado

- **DKMS (caminho multi-kernel):** `driver/kernel/dkms.conf` usa
  `AUTOINSTALL="yes"` para que o DKMS compile/instale o `.ko` em cada kernel
  novo usando `$kernelver`/headers e `gen-symvers.sh`, que gera
  `nvidia.symvers` com o CRC de `nvidia_get_rm_ops` do `nvidia.ko` daquele
  kernel. O `Makefile` regenera o symvers a cada build. Isso **não carrega** o
  módulo no boot e **não autoriza** troca de MUX: não há `modules-load.d` nem
  auto-probe, e o gate compat/preflight + opt-in continuam obrigatórios em toda
  tentativa. O diferencial em relação ao `predator-mux` (que usa
  `AUTOINSTALL="no"`) é justamente separar build/install de carregamento.
- **Módulo pré-compilado/local:** só serve para o kernel cujo `vermagic` ele
  tem. Após atualização de kernel, se não houver DKMS/headers, o compat retorna
  `kernel_mismatch` (ou `missing_module`) e recusa sem `insmod`. O software
  continua funcionando sem o MUX ao vivo.
- **Instalação manual (`bin/asustuf-install-host`)**: no host FX507VV, além do
  `.ko` local, o instalador copia `asustufmux.c`, `Makefile`, `dkms.conf` e
  `gen-symvers.sh` para `/usr/src/asustufmux-0.1.0` e, quando `dkms` está
  disponível, registra/compila/instala `asustufmux/0.1.0` de forma idempotente
  (sem carregar o módulo e sem `modules-load`). Sem DKMS/headers, avisa e mantém
  o fallback `missing_module` até a instalação; nenhum dos caminhos autoriza
  troca de MUX ou carregamento automático.
- **Limite importante:** DKMS resolve o rebuild por kernel e o CRC do símbolo,
  **não** uma mudança de ABI das structs RM da NVIDIA. As structs transcritas à
  mão em `asustufmux.c` são de `620.85.02`; se a NVIDIA mudar o layout, é
  preciso revisar os headers, atualizar `ASUSTUFMUX_ABI_VERSION` e o código. O
  gate de versão do driver no compat e no módulo não pode ser afrouxado.

Sem DKMS/headers, portanto, o fallback é seguro: recusar o MUX ao vivo em vez
de carregar um `.ko` de outro kernel ou de forçar ABI divergente.

## Segurança

- Compat é somente leitura; sem rede, sem root obrigatório, sem escrita em
  ACPI/EC/GPIO/MMIO e sem carregar módulo.
- Preflight e switch recusam antes de qualquer `insmod`/`modprobe`.
- `allow_switch=0` é padrão do módulo; troca exige opt-in explícito
  (`ASUSTUF_MUX_OPT_IN=1`).
- Validação experimental restrita ao ASUS TUF FX507VV; outros modelos são
  recusados pelo gate de modelo.
- Comandos Acer-only do predator (`probe-pre`, `seq`) não existem neste módulo
  e não devem ser reintroduzidos.

## Testes

Sem root, sem compilar/instalar/carregar módulo:

```bash
sh -n driver/bin/asustuf-mux-compat
sh -n driver/bin/asustuf-mux-preflight
sh -n driver/bin/asustuf-mux-switch
sh -n driver/bin/asustuf-mux-selftest
sh driver/bin/asustuf-mux-selftest
```

O selftest usa fixtures `ASUSTUF_MUX_TEST_*` (kernel, modelo/DMI, versão
NVIDIA, `modinfo` falso, `.ko` falso local/instalado, estado carregado/`/proc`,
raiz DRM fake para eDP nas duas GPUs) e cobre: FX507VV compatível com mux
físico, kernel incompatível, NVIDIA divergente, módulo ausente, outro modelo
com mux físico (FA607NUQ) sem suporte, fabricante não-ASUS, máquina sem mux
físico (`display_mux_detected=false`), módulo instalado compatível via
`modinfo` sem `.ko` local, estado carregado e rejeição de `force=1`.
