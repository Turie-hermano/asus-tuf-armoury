# Flatpak — TUF Control

[Português (Brasil)](README.md) | **English**

The Flatpak package includes the TUF Control **interface** (Qt6/QML +
Kirigami), the **software backend** (`asustufd` daemon, `asustuf-helper`
helper, scripts, polkit rules, systemd units, GameVisual, tools, driver
scripts) and the **audio presets** (`audio/easyeffects/`: output, microphone,
`.irs` and autoload). On first launch, the application installs this backend
on the **host system** at `/usr/local/lib/asustuf-armoury` (root-owned) via
`pkexec`, installs `asusctl`/`asusd` via `pacman` when missing **on ASUS
hardware**, starts the session service, installs **Easy Effects** from
Flathub if missing, copies the presets/IRS/autoload to the Easy Effects
directory (with backup of differing files) and starts the audio service.

The MUX driver (`asus-tuf-control`) and the other system packages (`cardwire`,
`power-profiles-daemon`, `kscreen`, `qt6-tools`, `python`, `polkit`,
`nvidia-smi`) remain host dependencies — a Flatpak sandbox does not install
kernel modules or most system packages.

> **Current scope (ASUS only):** support still depends on `asusctl`/`asusd`.
> On non-ASUS hardware the installer does not install `asusctl` and shows a
> warning. Future support for Acer Nitro V15 and other vendors will require a
> replacement/abstraction for `asusctl`; see `docs/software.md` and
> `docs/checklist-implementacao.md`.

## 1. Backend on the host

The recommended way is to let the Flatpak itself install the bundled backend:
when opened without a backend, the **“Host service unavailable”** bar appears
with the **“Install backend on the system”** button. The button asks for
administrator authorization via polkit/`pkexec` (once), copies the package
files to `/usr/local/lib/asustuf-armoury` as root, installs `asusctl`/`asusd`
via `pacman` when missing on ASUS hardware, installs the polkit rule and the
`asustufd.service` unit, starts the daemon and then installs Easy Effects from
Flathub + presets/IRS/autoload (backup in `~/.config/asustuf/backups/`) and
starts the audio service.

From the command line, the installers can be triggered separately with:

```bash
flatpak run io.github.Turie_hermano.TufControl --install-host   # backend + asusctl + daemon + audio
flatpak run io.github.Turie_hermano.TufControl --install-audio  # only Easy Effects + effects + service
```

The audio installer is a regular user script (never `sudo`), also installed at
`/usr/local/lib/asustuf-armoury/bin/asustuf-install-audio`. It installs
`com.github.wwmm.easyeffects` from Flathub if missing, copies
`audio/easyeffects/{output,input,irs,autoload}` to
`~/.var/app/com.github.wwmm.easyeffects/data/easyeffects/` (preserving equal
files and backing up differing ones) and starts Easy Effects in
`--service-mode` if stopped. In the **Audio** tab, when the service is not
available, the **Install Easy Effects and effects** button runs the same flow.

If you prefer to install/develop from the checkout:

```bash
./bin/asustuf-build-all
sudo ./bin/asustuf-install-host
```

The installer creates root-owned copies of the helper, daemon, scripts
(`asustuf-keyboard-rgb`, `asustuf-cpu-cores`, `asustuf-display-mode`,
`asustuf-brightness`, `asustuf-game-detect`, `asustuf-policy-daemon` etc.),
UI QML, `ui/asustuf-control.pro`, driver resources (when the `driver/`
submodule exists), the user unit `asustufd.service` and the polkit rule:

```
/usr/share/polkit-1/rules.d/50-asustuf-helper.rules
```

The rule allows **active local users in the `wheel` group** to run **only**
the installed root helper at
`/usr/local/lib/asustuf-armoury/daemon/target/release/asustuf-helper` (or the
`/usr/local/bin/asustuf-helper` symlink) via `pkexec` **without typing a
password on every action**. The allowed path is root-owned and not writable by
the user; for security the rule does NOT cover the development checkout (a
user-writable directory) — in that case `pkexec` asks for a password.

If you prefer the Arch/CachyOS package, `packaging/PKGBUILD` installs the same
files (including the polkit rule and scripts).

### Host dependencies

Installed automatically by the Flatpak package on ASUS hardware:
- `asusctl` + `asusd` (pacman; profiles, `armoury`, `fan-curve` for Manual mode);
- Easy Effects (`com.github.wwmm.easyeffects` via Flathub) + presets/IRS/autoload.

Still host dependencies:
- `asus-tuf-control` (MUX driver; separate package / `driver/` submodule);
- `cardwire`, `power-profiles-daemon`;
- `kscreen` (`kscreen-doctor`, for 60 Hz on Eco), `qt6-tools` (`qdbus6`, for
  touchpad via KWin), `python` (scripts), `polkit` (`pkexec`);
- `nvidia-smi` (GPU processes) and `asusctl`/RGB sysfs for Lighting;
- game detection on the host for the Games tab (Steam/Proton, Lutris, Heroic,
  Hytale/Flatpak, `.desktop` and recompilations). The daemon embeds local icons
  as `data:` URIs so the sandboxed UI can display them without host filesystem
  access.

Enable the session daemon on the host (the Flatpak installer does this
already):

```bash
systemctl --user enable --now asustufd.service
```

(The backend also tries to start `asustufd.service` on the host when opening,
via `flatpak-spawn --host systemctl --user start asustufd.service`.)

## 2. Build and install the Flatpak

Build requirements: `flatpak`, `flatpak-builder`, runtime/SDK
`org.kde.Platform//6.11` and `org.kde.Sdk//6.11`, plus `./bin/asustuf-build-all`
already run (the manifest packages the compiled daemon/helper binaries and the
`drm-lut`/`mk-icc` tools):

```bash
./bin/asustuf-build-all
flatpak install --user flathub org.kde.Platform//6.11 org.kde.Sdk//6.11
flatpak-builder --user --force-clean --state-dir=.flatpak-builder \
  --repo=repo build-flatpak io.github.Turie_hermano.TufControl.yml
flatpak build-bundle --runtime-repo=https://dl.flathub.org/repo/flathub.flatpakrepo \
  repo io.github.Turie_hermano.TufControl.flatpak io.github.Turie_hermano.TufControl
flatpak install --user io.github.Turie_hermano.TufControl.flatpak
flatpak run io.github.Turie_hermano.TufControl
```

Build validated on 2026-12-30 with `flatpak-builder` 1.4.12 and
`org.kde.Sdk//6.11` (Qt 6.11.3): the module uses the SDK's `qmake` (the KDE
6.11 SDK does not ship the `qmake6` symlink). The package includes:
`ui/`, `gamevisual/`, `bin/`, `tools/`, `docs/`, `driver/`, `packaging/`,
`systemd/`, `README.md`, `LICENSE`, `build/{asustuf-control,drm-lut,mk-icc}`
and `daemon/target/release/{asustufd,asustuf-helper}`, plus
`audio/easyeffects/`; `ui/qml/icons-original/` and
`docs/img-original-preview/` remain excluded. The ready bundle is published as
asset `io.github.Turie_hermano.TufControl.flatpak` in GitHub releases
(`v0.2` onward; v0.3 includes the backend in the package).

## 3. Sandbox permissions

- `--share=ipc`, `--socket=wayland`, `--socket=fallback-x11`, `--device=dri`:
  graphical interface;
- `--talk-name=org.asustuf.Control`: host session daemon (`GetStatus`,
  `SetTouchpad`, `SetDisplayRefresh`, `ApplyEcoRefresh`, processes etc.);
- `--talk-name=org.freedesktop.Flatpak`: `flatpak-spawn --host` for the root
  helper (via `pkexec`), backend installation from the package and opening
  logs;
- `--env=ASUSTUF_HOST_ROOT=/usr/local/lib/asustuf-armoury`: root-owned backend
  root on the host;
- No broad filesystem access: hardware, scripts, root and technical data stay
  on the host.

Without the local `ui/qml/icons-original/` directory (git-ignored and removed
from the Flatpak), the interface automatically uses generic theme icons
(Kirigami/Breeze).

## 4. Development and host update

- After changing backend/scripts in the checkout, run
  `./bin/asustuf-build-all && sudo ./bin/asustuf-install-host` to update the
  root-owned copies used by the helper and the Flatpak. A new Flatpak version
  can also reinstall the updated backend through the button or
  `flatpak run io.github.Turie_hermano.TufControl --install-host`.
- To point the Flatpak to another host root:
  ```bash
  flatpak override --user --env=ASUSTUF_HOST_ROOT=/path/to/backend \
    io.github.Turie_hermano.TufControl
  ```
  Remember that the polkit rule only covers the installed path; a
  user-writable path asks for a password in `pkexec` again.
- The host daemon can be started/checked with
  `systemctl --user status asustufd.service`.

## 5. Status validated in this environment

- clean installation test (run 14): removal of `/usr/local/lib/asustuf-armoury`,
  wrappers, polkit, units, states, configs/cache and previous Flatpaks;
  installation only from the `.flatpak` bundle; the interface opened with the
  warning and the **Install backend on the system** button; `--install-host`
  installed the package backend as root-owned via pkexec and started
  `asustufd.service`; helper via `flatpak-spawn --host pkexec`, D-Bus, 7 games
  with icons and all pages worked;
- installed backend (root-owned) self-tests run as a regular user without
  trying to write `__pycache__` to `/usr/local` (`policy-daemon` 22 PASS,
  `final-test --static` 22 PASS after the fix);
- bundle generated with `flatpak-builder --repo=...` and
  `flatpak build-bundle --runtime-repo=https://dl.flathub.org/repo/flathub.flatpakrepo`;
  installed with `flatpak install --user` and run offscreen
  (`QT_QPA_PLATFORM=offscreen --screenshot ...`), with D-Bus working against
  the host `asustufd` and the 7 real games listed with icons (via `icon` in
  `data:` URI returned by the daemon);
- Easy Effects installation from scratch validated: app uninstalled and preset
  data removed → `flatpak run io.github.Turie_hermano.TufControl --install-audio`
  reinstalled `com.github.wwmm.easyeffects` from Flathub, copied the 12 files
  from `audio/easyeffects/` (output, microphone, `.irs` and autoload), started
  the `easyeffects --service-mode` service and the backup of the modified
  preset was created in `~/.config/asustuf/backups/`;
- `asusctl` was already installed on this machine (the installer validated the
  “already installed” branch and keeps `asusd` active); on non-ASUS hardware
  the installer does not install `asusctl` and warns that support is ASUS only;
- still worth validating in a real graphical session: all Notebook tabs in
  interactive use, opening logs and actions that change hardware/MUX through
  the UI.
