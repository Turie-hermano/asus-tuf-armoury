# Flatpak — TUF Control

O pacote Flatpak fornece a **interface** do TUF Control (Qt6/QML + Kirigami).
O driver `asus-tuf-control`, o helper privilegiado (`asustuf-helper`), o daemon
de sessão (`asustufd`) e o módulo de áudio/Easy Effects continuam no **sistema
hospedeiro** — o Flatpak conversa com o daemon via D-Bus de sessão
(`org.asustuf.Control`) e chama o helper do host via `flatpak-spawn --host` +
`pkexec`.

## Pré-requisitos no host

1. Driver `asus-tuf-control` (módulo DKMS, scripts e preflight).
2. Backend do TUF Control instalado no host em
   `/usr/local/lib/asustuf-armoury` (pacote `asus-tuf-armoury` ou checkout
   executando `./bin/asustuf-control` ao menos uma vez), com o binário
   `/usr/local/lib/asustuf-armoury/daemon/target/release/asustuf-helper`.
3. Serviço de sessão do daemon ativo:
   ```bash
   systemctl --user enable --now asustufd.service
   ```
   (ou rode `asustuf-control` no host; o wrapper inicia o daemon).
4. Para instalar o driver pelo pacote, use também o `asustuf-mux-suspend-guard`
   do pacote do driver; o helper root é chamado pelo `pkexec` do host.

## Compilar e instalar o Flatpak

Requisitos de build: `flatpak`, `flatpak-builder`, runtime/SDK
`org.kde.Platform//6.11` e `org.kde.Sdk//6.11`:

```bash
flatpak install --user flathub org.kde.Platform//6.11 org.kde.Sdk//6.11
flatpak-builder --user --install --force-clean build-flatpak \
  io.github.turiehermano24_tech.TufControl.yml
flatpak run io.github.turiehermano24_tech.TufControl
```

`flatpak-builder` não está instalado nesta máquina no momento; o manifesto foi
preparado e validado estaticamente. Para instalar apenas o bundle gerado:

```bash
flatpak-builder --repo=repo --force-clean build-flatpak io.github.turiehermano24_tech.TufControl.yml
flatpak build-bundle repo TufControl.flatpak io.github.turiehermano24_tech.TufControl
flatpak install --user TufControl.flatpak
```

## Desenvolvimento (host em checkout sem instalar pacote)

Se o backend estiver apenas no checkout (`~/Documentos/asus-tuf-armoury`), rode o
daemon no host e ajuste o caminho do helper no Flatpak:

```bash
systemctl --user enable --now asustufd.service   # se o pacote estiver instalado
# ou: nohup ~/Documentos/asus-tuf-armoury/daemon/target/release/asustufd --root ~/Documentos/asus-tuf-armoury &
flatpak override --user \
  --env=ASUSTUF_HOST_ROOT=$HOME/Documentos/asus-tuf-armoury \
  io.github.turiehermano24_tech.TufControl
```

O helper é chamado como root via `flatpak-spawn --host pkexec /usr/bin/env
ASUSTUF_ROOT=<host> ... asustuf-helper ...`; o `pkexec` mostra a autenticação
normal do sistema.

## Permissões

- `--share=ipc`, `--socket=wayland`, `--socket=fallback-x11`, `--device=dri`:
  interface gráfica.
- `--talk-name=org.asustuf.Control`: daemon de sessão do host.
- `--talk-name=org.freedesktop.Flatpak`: `flatpak-spawn --host` para o helper
  root e para abrir logs no host.
- Sem acesso amplo ao sistema de arquivos: dados técnicos e hardware ficam no
  daemon/helper do host.
