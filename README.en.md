# asus-tuf-armoury

[Português (Brasil)](README.md) | **English**

Personal project developed with AI assistance, validated on my own hardware.

**Recreated Armoury / TUF Control** — Linux control center for the
**ASUS TUF Gaming F15 FX507VV** (Qt6/QML + Kirigami, Rust D-Bus daemon,
privileged helper, real GameVisual color profiles, audio, battery/power
policy, per-MUX-mode brightness, wake checks and updates).

This repository contains the **software**. The live MUX driver (`asustufmux`
kernel module + preflight/status/switch + WMI fallback) lives in the required
**[asus-tuf-control](https://github.com/Turie-hermano/asus-tuf-control)**
repository, included here as the `driver/` submodule.

> The technical documentation under [`docs/`](docs/README.md) is currently in
> Brazilian Portuguese; see the [bilingual index](docs/README.md) for an
> overview of each document.

## Interface screenshots

Screenshots with generic icons (no proprietary assets; the local
`ui/qml/icons-original/` directory is git-ignored).

| Overview | System settings (Notebook) |
|---|---|
| ![Overview](docs/img/tuf-control-visao-geral.png) | ![System settings](docs/img/tuf-control-notebook-config.png) |

| GPU performance | Keyboard lighting |
|---|---|
| ![GPU performance](docs/img/tuf-control-notebook-gpu.png) | ![Lighting](docs/img/tuf-control-notebook-iluminacao.png) |

| Memory | Audio |
|---|---|
| ![Memory](docs/img/tuf-control-notebook-memoria.png) | ![Audio](docs/img/tuf-control-notebook-audio.png) |

| Resource monitor | GameVisual |
|---|---|
| ![Resource monitor](docs/img/tuf-control-notebook-monitor.png) | ![GameVisual](docs/img/tuf-control-gamevisual.png) |

| Display and brightness (secondary screen) | Battery |
|---|---|
| ![Display and brightness](docs/img/tuf-control-tela-brilho.png) | ![Battery](docs/img/tuf-control-bateria.png) |

| Manual mode — power | Manual mode — fan curves |
|---|---|
| ![Manual mode — power](docs/img/tuf-control-modo-manual-energia.png) | ![Manual mode — curves](docs/img/tuf-control-modo-manual-curvas.png) |

| Appearance — default theme | Appearance — custom theme example |
|---|---|
| ![Appearance — default theme](docs/img/tuf-control-aparencia.png) | ![Appearance — Midnight theme](docs/img/tuf-control-aparencia-meia-noite.png) |

| Games — add games to Optimized mode |
|---|
| ![Games](docs/img/tuf-control-jogos.png) |

## Required dependency: the `asus-tuf-control` driver

- Git submodule: `driver/` points to `asus-tuf-control` (branch
  `asus-tuf-fx507vv`).
- Driver resolution in the software (helper/daemon/tests):
  `ASUSTUF_DRIVER_ROOT` → `<repo>/driver` → `<repo>` (monorepo layout) →
  `/usr/local/lib/asustuf-control` (package) → `/usr/local/lib/asustuf`.
- The driver provides `kernel/asustufmux.c`/`asustufmux.ko`,
  `bin/asustuf-mux-*` and the validated ABI `620.85.02`. Without the driver,
  the software runs in read-only mode for the MUX (everything else —
  GameVisual, audio, battery, brightness — remains available).
- To initialize the clone with the driver:

```bash
git clone --recurse-submodules https://github.com/Turie-hermano/asus-tuf-armoury.git
# or, if already cloned:
git submodule update --init --recursive
```

## Build and run (development)

Requirements: CachyOS/Arch with Qt6/QML + Kirigami, Rust/cargo, gcc, libdrm,
lcms2, `cardwire`, `asusctl`, `kscreen`, `power-profiles-daemon`, `flatpak`.
The driver must be built/installed for MUX features (`driver/` or
`asus-tuf-control`). In the Flatpak, the installer itself installs `asusctl`
via `pacman` on ASUS hardware and Easy Effects (Flathub) with the project's
audio presets; `cardwire`, `kscreen`, `power-profiles-daemon`,
`qt6-tools`/`python`/`polkit`, `nvidia-smi` and the driver still come from
system packages.

> **Current scope (ASUS only):** TUF Control still depends on
> `asusctl`/`asusd` and is supported only on ASUS laptops. On non-ASUS
> hardware the installer does **not** install `asusctl` automatically. Future
> support for **Acer Nitro V15** and other vendors will require a replacement
> or abstraction for `asusctl` (power profiles, fan curves, CPU/GPU limits and
> RGB per vendor); this is tracked in
> [docs/checklist-implementacao.md](docs/checklist-implementacao.md) and
> [docs/software.md](docs/software.md).

```bash
./bin/asustuf-build-all      # C tools + Rust daemon/helper + Qt6/QML UI
./bin/asustuf-control        # starts the session daemon and opens TUF Control
./bin/asustuf-final-test --static   # self-tests + static checks
./bin/asustuf-final-test --status   # latest hardware reports
./bin/asustuf-final-test --plan     # final test roadmap
./bin/asustuf-final-hardware-test --self-test  # validates the guided AC+battery test
./bin/asustuf-final-hardware-test --plan       # A/B/C roadmap (AC + battery)
./bin/asustuf-final-hardware-test             # runs the guided final test (sudo/reboot)
./bin/asustuf-quiet-wake-test --self-test     # validates the targeted Quiet wake test
./bin/asustuf-quiet-wake-test                 # arms Eco/battery (sudo/reboot); runs again after login
```

## System installation (helper without asking for a password on every action)

The privileged backend is installed as **root-owned** copies under
`/usr/local/lib/asustuf-armoury`; a polkit rule lets the installed helper run
through `pkexec` without authentication for active local users in the `wheel`
group. The user-writable checkout path is **not** allowed, for security
reasons.

```bash
./bin/asustuf-build-all
sudo ./bin/asustuf-install-host   # installs helper/daemon/scripts + polkit rule (+ daemon unit)
```

After changing the backend/scripts, repeat `build-all` + `install-host` to
update the installed copies. The rule lives at
`/usr/share/polkit-1/rules.d/50-asustuf-helper.rules`; the package in
`packaging/PKGBUILD` installs it too. The Flatpak depends on this host backend
(see [flatpak/README.en.md](flatpak/README.en.md)).

## Contents

- `ui/`: `TUF Control` UI (Qt6/QML + Kirigami) in the Armoury Crate style,
  with the **Utilities → Appearance** page to change background, text and
  accent colors (`ui/theme.*`, default palette = original dark amber theme)
  and the brightness control on the secondary **Display and brightness**
  screen (Display section), outside Overview and Battery.
- `daemon/`: `asustufd` (session D-Bus `org.asustuf.Control`) and
  `asustuf-helper` (root).
- `gamevisual/`: 10 profiles 3×256 (measured 1D LUTs) + ICC/vcgt + KMS
  application.
- `audio/easyeffects/`: output/microphone presets, `.irs` files and Easy
  Effects autoloads installed by the project (with backup of existing ones).
- `bin/`: software scripts (`asustuf-gamevisual`, `asustuf-brightness`,
  `asustuf-eco-boot`, `asustuf-battery-test`, `asustuf-night-lab`,
  `asustuf-final-test`, `asustuf-final-hardware-test`,
  `asustuf-quiet-wake-test`, `asustuf-policy-daemon`,
  `asustuf-build-*`, `asustuf-control`, `asustuf-install-audio`).
- `systemd/`: `asustufd.service` (user) and `asustuf-policy.service` (system,
  opt-in, installed but not enabled).
- `tools/`: `mk-icc.c`, `drm-lut.c`, LUT extractor.
- `docs/`: [bilingual index](docs/README.md), [software.md](docs/software.md),
  [integracao-asusctl-mapa.md](docs/integracao-asusctl-mapa.md),
  [integracao-asusctl-extensoes.md](docs/integracao-asusctl-extensoes.md),
  [design-armoury-gpt-6-luna.md](docs/design-armoury-gpt-6-luna.md),
  [checklist-implementacao.md](docs/checklist-implementacao.md),
  [pesquisa-recursos-asus.md](docs/pesquisa-recursos-asus.md),
  [PEDIDO-COLETA-WINDOWS-DADOS.md](PEDIDO-COLETA-WINDOWS-DADOS.md),
  [laboratorio-noturno.md](docs/laboratorio-noturno.md),
  [eco-boot.md](docs/eco-boot.md), [battery-test.md](docs/battery-test.md),
  [quiet-wake-test.md](docs/quiet-wake-test.md),
  [brilho-por-modo.md](docs/brilho-por-modo.md), [final-test.md](docs/final-test.md),
  [final-hardware-test.md](docs/final-hardware-test.md),
  [pendencias-tecnicas.md](docs/pendencias-tecnicas.md),
  [resultados-finais.md](docs/resultados-finais.md) and
  [verificacao-futura.md](docs/verificacao-futura.md).
- `driver/`: submodule with the required `asus-tuf-control` driver.

## Eco at boot and automatic policy (both opt-in)

Both automations start **disabled** and can be controlled through the helper
(`asustuf-helper`) and the **Battery** page in the UI:

```bash
sudo asustuf-helper eco enable       # persistent Eco at boot (opt-in)
asustuf-helper eco status            # JSON, no root
sudo asustuf-helper eco disable      # restores previous drop-ins/configs/state
sudo asustuf-helper policy auto enable   # Optimized mode / automatic policy (opt-in)
asustuf-helper policy auto status        # JSON, no root
sudo asustuf-helper policy auto disable  # disables/removes the generated unit
asustuf-helper gpu-mode status           # active GPU mode (JSON, no root)
sudo asustuf-helper gpu-mode set ultimate|standard|eco|optimized
```

- **Eco at boot** writes systemd drop-ins so `cardwired` starts before the
  display manager, persists `cardwire Integrated` in `mode.json`
  (`experimental-nvidia-block=true`, `battery-auto-switch=false`), enables
  `cardwired.service` and stores the previous state in
  `/etc/asustuf-eco-boot.json` (separate from the `asustuf-eco-boot` test
  snapshot). **Risk:** it changes boot ordering and blocks the dGPU from boot
  (requires a reboot to take effect; a later dGPU MUX may require logout/reboot).
  Disable it before running `asustuf-eco-boot`, `asustuf-battery-test` and
  `asustuf-night-lab`.
- **Optimized mode / automatic policy** is the system service
  `asustuf-policy.service` (`bin/asustuf-policy-daemon`), installed but not
  enabled. It watches AC↔battery every ~3 s and only applies the policy after
  ~5 s of stability (debounce), logging to
  `/var/log/asustuf-eco/policy.log`. On **battery** the mode becomes Eco
  (panel on iGPU, cardwire Integrated and Quiet profile). On **AC** the base is
  Standard (panel on iGPU, cardwire Hybrid and Performance profile). The
  service **does not scan processes or detect games**.
- **Added games (Games tab in the sidebar):** the `bin/asustuf-game-detect`
  detector runs **on demand** in the **Games** tab (Search installed games
  button), listing Steam/Proton (DMC5), Lutris (NFS), Heroic (Epic/legendary,
  GOG, Amazon/nile and sideload: Horizon Chase Turbo, Sonic Mania), Hytale,
  `.desktop` shortcuts and known recompilations. The user chooses what to add
  (a manual executable can also be added); the list lives at
  `~/.config/asustuf/armoury/games.json`. With Optimized mode active and
  **TUF Control open** on AC, the UI only checks those added games (no
  background service) and, when one runs, calls `gpu-mode auto-mux dgpu` so the
  RTX 4060 drives the internal display; when the game closes, it switches back
  to the iGPU. On battery the mode acts like Eco. The detector also recognizes
  `reaper SteamLaunch AppId=...`, `SteamAppId`/`STEAM_COMPAT_DATA_PATH`/
  `compatdata/<appid>/pfx`, Lutris (`pga.db`+YAML+`WINEPREFIX`/`LUTRIS_GAME_UUID`),
  Heroic (`legendaryConfig/legendary/installed.json`, `GamesConfig/*.json` with
  `winePrefix`, `HEROIC_APP_NAME`/`HEROIC_GAME_PREFIX`/prefix/exe), `HytaleClient`,
  `.desktop Categories=Game`, `RECOMPLAUNCHER`/`RECOMPLAUNCHER_DATA`
  and SoH/2Ship/SM64/DK64/Star Fox/Perfect Dark/re3/reVC/OpenGOAL signatures.
  Debug: `asustuf-game-detect --installed --human` or `--added --human`.
  **Risk:** automatic live MUX switching is experimental and may flicker the
  screen or require care with suspend; disable Optimized mode with
  `sudo asustuf-helper policy auto disable` or choose Standard/Eco — and do so
  before eco-boot/battery/night-lab tests.
Both have `--dry-run` on `enable`/`disable` for a preview without root. Details
and how to undo are in [docs/software.md](docs/software.md).

## Status

- Per-mode brightness (`igpu`/`dgpu`, two levels like on Windows) implemented
  in `bin/asustuf-brightness`, integrated with `asustuf-mux-switch` (driver),
  the helper and the UI.
- Persistent Eco at boot and automatic AC↔battery policy implemented as
  opt-in (helper + daemon/status + UI), with their own state/log and restore.
- Driver compatibility indicator (NVIDIA driver/ABI `asustufmux`) at the
  top/UI when `abi_ok` is false, without blocking the rest of the app.
- Eco-at-boot and battery tests validated (with recent classifier fixes); see
  reports in `/var/log/asustuf-lab/`.
- Known issues, likely causes and mitigations documented in
  [docs/pendencias-tecnicas.md](docs/pendencias-tecnicas.md): clean hardware
  rerun for Eco/battery, two-level brightness validation in a real MUX cycle,
  Xid 13 on hotplug, Xid 31/154 on suspend after MUX, transient wake of the
  Quiet policy and suspend-entry EACCESS (known issue of VT switch).
- The guided final hardware test (Stages A/B/C: everything on AC → asks to
  unplug → everything on battery, including driver/MUX/brightness/GameVisual/
  suspend/cardwire) is in `bin/asustuf-final-hardware-test` and
  [docs/final-hardware-test.md](docs/final-hardware-test.md).

## Notebook features (Notebook FX507VV)

The **System settings** page (reachable from the notebook on Overview or the
sidebar) groups 6 equal-width tabs (new features go in the sidebar, not here):

- **System configuration:** P-Core/E-Core online cores, touchpad (KWin D-Bus),
  AC key shortcut (integration in progress), opt-in assisted suspend
  (`systemd` `suspend-then-hibernate`), power mode synchronization (automatic
  AC↔battery policy) and 60 Hz only in Eco mode.
- **Memory:** user processes that are not system processes, with selection and
  a **Release** button (SIGTERM with confirmation and critical-process
  protection).
- **GPU performance:** four mutually exclusive modes, each with a simple text
  explanation: **Ultimate** (dGPU drives the display directly), **Standard**
  (iGPU drives the display all the time; dGPU renders on demand, including in
  games), **Eco** (dGPU blocked) and **Optimized** (on AC the RTX takes over
  the display when a game added in the Games tab runs; on battery it acts like
  Eco), plus processes using the RTX 4060. Official research/forums indicate
  that Armoury Crate's Optimized mode is Eco on battery + Standard on AC and
  per-game MUX switching is similar to Advanced Optimus; in this project it is
  done by the UI using the live MUX already supported on the FX507VV, only for
  added games and with TUF Control open.
- **Battery and panel (asusctl/asusd):** battery charge limit (20–100%) and
  full charge (oneshot) on the **Battery** page; **Panel Overdrive** under
  Notebook → GPU performance; calls through `asusctl battery`/`asusctl armoury`
  with sysfs fallback only when `asusd` is inactive. The reboot-based firmware
  MUX from asusctl remains separate from the project's own live MUX.
- **Lighting:** keyboard RGB effects (Static, Breathing, Strobing and Color
  Cycle), color picked from a color wheel + color brightness; keyboard timeout
  and brightness 0–3 now use point sliders (`StepSlider`) with labels below
  each tick, through the `asus-nb-wmi` sysfs interface; screen brightness
  remains separate under Display → Display and brightness.
- **Audio:** Easy Effects (speaker and microphone presets, `.irs`, autoload
  and bypass) moved into the notebook; the Flatpak installer installs Easy
  Effects from Flathub and copies the project presets (with backup in
  `~/.config/asustuf/backups/`), and the Audio tab gained the **Install Easy
  Effects and effects** button when the service is unavailable.
- **Resource monitor:** local CPU/RAM history, temperatures, fans, GPU state,
  memory/storage and diagnostic shortcuts.

**Manual mode** is on the Home screen and follows `asusctl` behavior: each
mode (Quiet, Balanced, Performance) has its **own manual profile**, with its
own power/temperature settings and **fan curve pair (CPU/GPU)**. Applying one
mode does not enable manual mode for the others; when switching modes TUF
Control shows that mode's manual profile and reapplies its settings when
active (`asusd` automatic tuning is paused only while the current mode's
manual profile is active). In the **Power** tab the four limits appear with
power-management names: **CPU sustained power limit** (PL1/SPL), **CPU turbo
limit** (PL2/SPPT), **GPU boost increment** (Dynamic Boost) and **GPU
temperature limit** (Thermal Target), with the technical acronym and `asusctl`
attribute as caption. It uses `asusctl armoury set` and `asusctl fan-curve`.
What is still pending/partial is in
[docs/checklist-implementacao.md](docs/checklist-implementacao.md) and the
Windows data collection in
[PEDIDO-COLETA-WINDOWS-DADOS.md](PEDIDO-COLETA-WINDOWS-DADOS.md).

## Application appearance

Under **Utilities → Appearance** you can change the three base colors of
TUF Control: **Background**, **Text** and **Accent** (buttons, selection, active
icons and indicators). The rest of the palette (panels, borders, secondary
texts and focus/error states) is derived automatically from those colors, with
adjustments for light and dark themes. There are ready-made palettes (Default,
Midnight, Forest, Wine, Sepia and Paper), suggested colors and a visual picker
with a **color wheel** (hue/saturation) + **brightness bar**, without requiring
hex codes, with immediate preview on every screen. The same picker is used for
keyboard RGB color in Notebook → Lighting.

The current theme (dark + amber) is the **default** and stays exactly the same
until something is changed; the **Restore defaults** button returns to it.
Choices are saved in `~/.config/asustuf/asustuf-control.conf` (`[appearance]`),
without root, and loaded when the program starts. In custom themes, KDE
symbolic theme icons replace the local original SVGs to follow the chosen
color.

## Synchronized integrations (cardwire, asusctl, Easy Effects)

The `asustufd` daemon (D-Bus method `GetStatus`) exposes a single synchronized
snapshot used by the UI:

- **cardwire:** service, current mode (`Ultra/Standard/Eco`), dGPU blocking,
  power state (`D3cold`/`D0`), safeties and configs; with `cardwired` stopped
  the status is treated as a normal state ("stopped"), without exposing the raw
  `Cannot communicate with cardwired` error; the helper starts the service
  when applying a mode;
- **asusctl/asusd:** active/AC/battery profile, `platform_profile`, EPP, PPD,
  fan curves and `asusd.ron` flags;
- **Easy Effects:** process, global bypass, active output/input presets
  (`Dolby Balanced`, `Noise cancellation` etc.), preset lists and autoload;
  `flatpak run --command=easyeffects` queries run in parallel in the daemon.
  The Flatpak installer and the `asustuf-install-audio` script keep Easy
  Effects and the presets in `audio/easyeffects/` installed.

The UI refreshes the snapshot periodically and after each action. The
interface was redesigned based on the Armoury Crate description in
[docs/design-armoury-gpt-6-luna.md](docs/design-armoury-gpt-6-luna.md)
(alternative model `gpt-6-luna`, since `claude-haiku-5-5` was unavailable):
sidebar navigation with **Overview**, **GPU and MUX** (Ultimate/Standard/Eco in
large cards), **Performance**, **GameVisual**, **Audio**, **Battery**, **System**,
**Updates** and the secondary **Display and brightness** screen (Display
section), where the brightness control lives — outside Overview and Battery.
Raw technical data (attributes, ABI, PIDs, JSON) are hidden by default in the
**Advanced** section of the System page (for support), keeping all features and
a simpler experience.

## Flatpak

The Flatpak manifest is at the repository root
(`io.github.Turie_hermano.TufControl.yml`) and metadata in `flatpak/`
(desktop file, metainfo, icon and instructions in
[flatpak/README.en.md](flatpak/README.en.md)). The Flatpak package includes the
**interface** and the **software backend** (`asustufd` daemon, root helper,
scripts, polkit rules/units, GameVisual and driver scripts). On first run
without a backend, the **“Host service unavailable”** bar appears with the
**“Install backend on the system”** button: it installs the backend bundled in
the package to `/usr/local/lib/asustuf-armoury` (root-owned) through `pkexec`
and starts `asustufd.service` on the host. The same can be done with
`flatpak run io.github.Turie_hermano.TufControl --install-host`. After that the
UI talks to the daemon over session D-Bus (`org.asustuf.Control`) and calls the
helper through `flatpak-spawn --host pkexec` (no password for `wheel` thanks to
the installed polkit rule). The MUX driver (`asus-tuf-control`) and system
packages (`asusctl`, `cardwire`, `power-profiles-daemon`, `kscreen`,
`qt6-tools`, Easy Effects, `python`, `polkit`, `nvidia-smi`) remain host
dependencies — a Flatpak does not install kernel modules or system packages.
The installable `io.github.Turie_hermano.TufControl.flatpak` is published in
GitHub releases:

```bash
flatpak install --user flathub org.kde.Platform//6.11
flatpak install --user ./io.github.Turie_hermano.TufControl.flatpak
flatpak run io.github.Turie_hermano.TufControl
```

In addition to the TUF Control backend, the Flatpak installer also: installs
`asusctl`/`asusd` via `pacman` when missing **on ASUS hardware** (on non-ASUS
it only warns — future support documented above), installs **Easy Effects** from
Flathub if missing and copies the presets/IRS/autoload from
`audio/easyeffects/` to `~/.var/app/com.github.wwmm.easyeffects/data/easyeffects/`
(backing up differing files in `~/.config/asustuf/backups/`) and starts the
Easy Effects service. The audio installer can also be called separately:

```bash
flatpak run io.github.Turie_hermano.TufControl --install-audio
```

The clean installation test (full removal of the previous
backend/configs/Flatpak and installation only from the bundle) and the Easy
Effects/presets reinstallation test from scratch are documented in
[flatpak/README.en.md](flatpak/README.en.md). Icons for games listed in the
Games tab are embedded by the daemon as `data:` URIs so they work inside the
sandbox without access to the host filesystem.
