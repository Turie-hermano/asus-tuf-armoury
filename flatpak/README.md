# Flatpak — TUF Control

O pacote Flatpak fornece a **interface** do TUF Control (Qt6/QML + Kirigami).
O driver `asus-tuf-control`, o helper privilegiado (`asustuf-helper`), o daemon
de sessão (`asustufd`), os scripts auxiliares e o Easy Effects continuam no
**sistema hospedeiro** — o Flatpak conversa com o daemon via D-Bus de sessão
(`org.asustuf.Control`) e chama o helper instalado no host via
`flatpak-spawn --host` + `pkexec`.

## 1. Backend no host (obrigatório)

O host precisa ter o backend instalado em `/usr/local/lib/asustuf-armoury`
(root-owned). A forma mais simples em um checkout/desenvolvimento é:

```bash
./bin/asustuf-build-all
sudo ./bin/asustuf-install-host
```

O script `asustuf-install-host` instala cópias root-owned do helper, daemon,
scripts (`asustuf-keyboard-rgb`, `asustuf-cpu-cores`, `asustuf-display-mode`,
`asustuf-brightness` etc.), QML da UI, project `ui/asustuf-control.pro`,
recursos do driver (quando o submódulo `driver/` existe), a unit de usuário
`asustufd.service` e a regra polkit:

```
/usr/share/polkit-1/rules.d/50-asustuf-helper.rules
```

A regra permite que usuários **locais e ativos do grupo `wheel`** executem
**somente** o helper root instalado em
`/usr/local/lib/asustuf-armoury/daemon/target/release/asustuf-helper` (ou o
symlink `/usr/local/bin/asustuf-helper`) via `pkexec` **sem digitar senha a
cada ação**. O caminho permitido é root-owned e não gravável pelo usuário;
por segurança a regra NÃO cobre o checkout de desenvolvimento (diretório
gravável pelo usuário) — nesse caso o `pkexec` pede senha.

Se preferir o pacote Arch/CachyOS, o `packaging/PKGBUILD` instala os mesmos
arquivos (incluindo a regra polkit e os novos scripts).

### Dependências do host

- `asus-tuf-control` (driver de MUX; pacote separado / submódulo `driver/`);
- `asusctl` + `asusd` (perfis, `armoury`, `fan-curve` para o Modo manual);
- `cardwire`, `power-profiles-daemon`;
- Easy Effects (Flatpak ou pacote) para a aba Áudio;
- `kscreen` (`kscreen-doctor`, para 60 Hz no Eco), `qt6-tools` (`qdbus6`,
  para touchpad via KWin), `python` (scripts), `polkit` (`pkexec`);
- `nvidia-smi` (processos da GPU) e `asusctl`/sysfs de RGB para a Iluminação.

Ative o daemon de sessão no host:

```bash
systemctl --user enable --now asustufd.service
```

(O backend do Flatpak também tenta iniciar `asustufd.service` no host ao
abrir, via `flatpak-spawn --host systemctl --user start asustufd.service`.)

## 2. Compilar e instalar o Flatpak

Requisitos de build: `flatpak`, `flatpak-builder`, runtime/SDK
`org.kde.Platform//6.11` e `org.kde.Sdk//6.11`:

```bash
flatpak install --user flathub org.kde.Platform//6.11 org.kde.Sdk//6.11
flatpak-builder --user --install --force-clean build-flatpak \
  io.github.Turie_hermano.TufControl.yml
flatpak run io.github.Turie_hermano.TufControl
```

`flatpak-builder` e o SDK não estavam instalados na máquina de
desenvolvimento durante esta revisão; o manifesto foi revisado estaticamente
e o ID `io.github.Turie_hermano.TufControl` foi validado com
`flatpak build-init`. Fontes: `ui/` + `gamevisual/` + `flatpak/`; o manifesto
ignora `driver/`, `daemon/`, `bin/`, `docs/`, `build/`, `ui/qml/icons-original/`
e `ui/qml/__pycache__/`.

Para gerar apenas o bundle:

```bash
flatpak-builder --repo=repo --force-clean build-flatpak io.github.Turie_hermano.TufControl.yml
flatpak build-bundle repo TufControl.flatpak io.github.Turie_hermano.TufControl
flatpak install --user TufControl.flatpak
```

## 3. Permissões do sandbox

- `--share=ipc`, `--socket=wayland`, `--socket=fallback-x11`, `--device=dri`:
  interface gráfica;
- `--talk-name=org.asustuf.Control`: daemon de sessão do host (`GetStatus`,
  `SetTouchpad`, `SetDisplayRefresh`, `ApplyEcoRefresh`, processos etc.);
- `--talk-name=org.freedesktop.Flatpak`: `flatpak-spawn --host` para o helper
  root (via `pkexec`) e para abrir logs no host;
- `--env=ASUSTUF_HOST_ROOT=/usr/local/lib/asustuf-armoury`: raiz do backend
  root-owned no host;
- Sem acesso amplo ao sistema de arquivos: hardware, scripts, root e dados
  técnicos ficam no host.

Sem a pasta local `ui/qml/icons-original/` (ignorada pelo git e removida do
Flatpak), a interface usa os ícones genéricos do tema (Kirigami/Breeze)
automaticamente.

## 4. Desenvolvimento e atualização do host

- Após alterar o backend/scripts no checkout, rode
  `./bin/asustuf-build-all && sudo ./bin/asustuf-install-host` para atualizar
  as cópias root-owned usadas pelo helper e pelo Flatpak.
- Para apontar o Flatpak para outra raiz no host:
  ```bash
  flatpak override --user --env=ASUSTUF_HOST_ROOT=/caminho/do/backend \
    io.github.Turie_hermano.TufControl
  ```
  Lembre que a regra polkit cobre apenas o caminho instalado; um caminho
  gravável pelo usuário volta a exigir senha no `pkexec`.
- O daemon do host pode ser iniciado/checado com
  `systemctl --user status asustufd.service`.

## 5. Teste real ainda pendente neste ambiente

- instalar `flatpak-builder` + `org.kde.Sdk//6.11` e compilar o bundle;
- validar no sandbox: D-Bus com `asustufd.service` do host, chamada ao helper
  via `flatpak-spawn --host pkexec` sem senha (com a regra polkit instalada),
  abertura de logs, fallback de ícones genéricos e todas as abas do Notebook.
