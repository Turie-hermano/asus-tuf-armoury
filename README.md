# asus-tuf-armoury

**Armoury recriado / TUF Control** — central de controle Linux para o
**ASUS TUF Gaming F15 FX507VV** (Qt6/QML + Kirigami, daemon D-Bus em Rust,
helper privilegiado, GameVisual real, áudio, bateria/política, brilho por modo
do MUX, wake e atualizações).

Este repositório é o **software**. O driver de MUX ao vivo (módulo de kernel
`asustufmux` + preflight/status/switch + fallback WMI) vive no repositório
obrigatório **[asus-tuf-control](https://github.com/turiehermano24-tech/asus-tuf-control)**,
incluído aqui como submódulo em `driver/`.

## Dependência obrigatória: driver `asus-tuf-control`

- Submódulo git: `driver/` aponta para `asus-tuf-control` (branch
  `asus-tuf-fx507vv`).
- Resolução do driver no software (helper/daemon/testes): `ASUSTUF_DRIVER_ROOT`
  → `<repo>/driver` → `<repo>` (layout monorepo) → `/usr/local/lib/asustuf-control`
  (pacote) → `/usr/local/lib/asustuf`.
- O driver fornece `kernel/asustufmux.c`/`asustufmux.ko`, `bin/asustuf-mux-*`
  e a ABI validada `620.85.02`. Sem o driver, o software funciona em modo
  somente leitura para MUX (o restante — GameVisual, áudio, bateria, brilho —
  continua disponível).
- Para inicializar o clone com o driver:

```bash
git clone --recurse-submodules https://github.com/turiehermano24-tech/asus-tuf-armoury.git
# ou, se já clonou:
git submodule update --init --recursive
```

## Build e execução (desenvolvimento)

Requisitos: CachyOS/Arch com Qt6/QML + Kirigami, Rust/cargo, gcc, libdrm,
lcms2, `cardwire`, `asusctl`, `kscreen`, `power-profiles-daemon`, `flatpak`.
O driver precisa estar compilado/instalado para as funções de MUX
(`driver/` ou `asus-tuf-control`).

```bash
./bin/asustuf-build-all      # ferramentas C + daemon/helper Rust + UI Qt6/QML
./bin/asustuf-control        # inicia daemon de sessão e abre o TUF Control
./bin/asustuf-final-test --static   # self-tests + checagens estáticas
./bin/asustuf-final-test --status   # últimos relatórios de hardware
./bin/asustuf-final-test --plan     # roteiro do teste final
```

## Conteúdo

- `ui/`: UI `TUF Control` (Qt6/QML + Kirigami), incluindo o card de brilho
  por modo do MUX na página Bateria.
- `daemon/`: `asustufd` (D-Bus de sessão `org.asustuf.Control`) e
  `asustuf-helper` (root).
- `gamevisual/`: 10 perfis 3×256 (LUTs 1D medidas) + aplicação ICC/vcgt + KMS.
- `bin/`: scripts de software (`asustuf-gamevisual`, `asustuf-brightness`,
  `asustuf-eco-boot`, `asustuf-battery-test`, `asustuf-night-lab`,
  `asustuf-final-test`, `asustuf-build-*`, `asustuf-control`).
- `tools/`: `mk-icc.c`, `drm-lut.c`, extrator de LUTs.
- `docs/`: [software.md](docs/software.md),
  [laboratorio-noturno.md](docs/laboratorio-noturno.md),
  [eco-boot.md](docs/eco-boot.md), [battery-test.md](docs/battery-test.md),
  [brilho-por-modo.md](docs/brilho-por-modo.md), [final-test.md](docs/final-test.md).
- `driver/`: submódulo com o driver obrigatório `asus-tuf-control`.

## Estado

- Brilho por modo (`igpu`/`dgpu`, dois níveis como no Windows) implementado em
  `bin/asustuf-brightness`, integrado ao `asustuf-mux-switch` (driver), ao
  helper e à UI.
- Testes de Eco no boot e bateria validados (com correções recentes de
  classificador); veja os relatórios em `/var/log/asustuf-lab/`.
- Pendências conhecidas: rerun limpo em hardware de Eco/bateria, validação do
  brilho de dois níveis num ciclo real de MUX e investigação de Xid 13 no
  hotplug / EACCESS na entrada da suspensão com cardwire Integrated.
