# Flatpak — TUF Control

O pacote Flatpak inclui a **interface** do TUF Control (Qt6/QML + Kirigami) e
o **backend do software** (daemon `asustufd`, helper `asustuf-helper`, scripts,
regras polkit, units systemd, GameVisual, ferramentas e scripts do driver).
Na primeira execução, o aplicativo instala esse backend no **sistema
hospedeiro** em `/usr/local/lib/asustuf-armoury` (root-owned) via `pkexec` e
inicia o serviço de sessão; depois conversa com o daemon via D-Bus de sessão
(`org.asustuf.Control`) e chama o helper instalado via `flatpak-spawn --host
pkexec`.

O driver de MUX (`asus-tuf-control`) e os pacotes do sistema (por exemplo
`asusctl`, `cardwire`, `power-profiles-daemon`, `kscreen`, `qt6-tools`,
Easy Effects, `python`, `polkit`, `nvidia-smi`) continuam sendo dependências
do host — um sandbox Flatpak não instala pacotes do sistema nem módulos de
kernel.

## 1. Backend no host

O jeito recomendado é deixar o próprio Flatpak instalar o backend incluído:
ao abrir sem backend, aparece a barra **“Serviço hospedeiro indisponível”**
com o botão **“Instalar backend no sistema”**. O botão pede autorização do
administrador via polkit/`pkexec` (uma vez), copia os arquivos do pacote para
`/usr/local/lib/asustuf-armoury` como root, instala a regra polkit, a unit
`asustufd.service` e inicia o daemon.

Pela linha de comando, o mesmo instalador pode ser acionado com:

```bash
flatpak run io.github.Turie_hermano.TufControl --install-host
```

Se preferir instalar/desenvolver pelo checkout:

```bash
./bin/asustuf-build-all
sudo ./bin/asustuf-install-host
```

O instalador cria cópias root-owned do helper, daemon, scripts
(`asustuf-keyboard-rgb`, `asustuf-cpu-cores`, `asustuf-display-mode`,
`asustuf-brightness`, `asustuf-game-detect`, `asustuf-policy-daemon` etc.),
QML da UI, `ui/asustuf-control.pro`, recursos do driver (quando o submódulo
`driver/` existe), a unit de usuário `asustufd.service` e a regra polkit:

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
arquivos (incluindo a regra polkit e os scripts).

### Dependências do host

- `asus-tuf-control` (driver de MUX; pacote separado / submódulo `driver/`);
- `asusctl` + `asusd` (perfis, `armoury`, `fan-curve` para o Modo manual);
- `cardwire`, `power-profiles-daemon`;
- Easy Effects (Flatpak ou pacote) para a aba Áudio;
- `kscreen` (`kscreen-doctor`, para 60 Hz no Eco), `qt6-tools` (`qdbus6`,
  para touchpad via KWin), `python` (scripts), `polkit` (`pkexec`);
- `nvidia-smi` (processos da GPU) e `asusctl`/sysfs de RGB para a Iluminação;
- detecção de jogos no host para a aba Jogos (Steam/Proton, Lutris, Heroic,
  Hytale/Flatpak, `.desktop` e recompilados). O daemon embute os ícones locais
  como `data:` URI para a UI no sandbox exibi-los sem acesso ao filesystem do
  host.

Ative o daemon de sessão no host (o instalador do Flatpak já faz isso):

```bash
systemctl --user enable --now asustufd.service
```

(O backend também tenta iniciar `asustufd.service` no host ao abrir, via
`flatpak-spawn --host systemctl --user start asustufd.service`.)

## 2. Compilar e instalar o Flatpak

Requisitos de build: `flatpak`, `flatpak-builder`, runtime/SDK
`org.kde.Platform//6.11` e `org.kde.Sdk//6.11`, além de `./bin/asustuf-build-all`
já executado (o manifesto empacota os binários compilados do daemon/helper e
as ferramentas `drm-lut`/`mk-icc`):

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

Build validado em 30/12/2026 com `flatpak-builder` 1.4.12 e
`org.kde.Sdk//6.11` (Qt 6.11.3): o módulo usa `qmake` do SDK (o SDK KDE 6.11
não traz o symlink `qmake6`). O pacote leva:
`ui/`, `gamevisual/`, `bin/`, `tools/`, `docs/`, `driver/`, `packaging/`,
`systemd/`, `README.md`, `LICENSE`, `build/{asustuf-control,drm-lut,mk-icc}`
e `daemon/target/release/{asustufd,asustuf-helper}`; `ui/qml/icons-original/`
e `docs/img-original-preview/` continuam fora. O bundle pronto é publicado
como ativo `io.github.Turie_hermano.TufControl.flatpak` nas releases do
GitHub (`v0.2` em diante; a v0.3 inclui o backend no pacote).

## 3. Permissões do sandbox

- `--share=ipc`, `--socket=wayland`, `--socket=fallback-x11`, `--device=dri`:
  interface gráfica;
- `--talk-name=org.asustuf.Control`: daemon de sessão do host (`GetStatus`,
  `SetTouchpad`, `SetDisplayRefresh`, `ApplyEcoRefresh`, processos etc.);
- `--talk-name=org.freedesktop.Flatpak`: `flatpak-spawn --host` para o helper
  root (via `pkexec`), instalação do backend pelo pacote e abertura de logs;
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
  as cópias root-owned usadas pelo helper e pelo Flatpak. Uma nova versão do
  Flatpak também pode reinstalar o backend atualizado pelo botão ou por
  `flatpak run io.github.Turie_hermano.TufControl --install-host`.
- Para apontar o Flatpak para outra raiz no host:
  ```bash
  flatpak override --user --env=ASUSTUF_HOST_ROOT=/caminho/do/backend \
    io.github.Turie_hermano.TufControl
  ```
  Lembre que a regra polkit cobre apenas o caminho instalado; um caminho
  gravável pelo usuário volta a exigir senha no `pkexec`.
- O daemon do host pode ser iniciado/checado com
  `systemctl --user status asustufd.service`.

## 5. Estado validado neste ambiente

- teste de instalação limpa (rodada 14): remoção de `/usr/local/lib/asustuf-armoury`,
  wrappers, polkit, units, estados, configs/cache e Flatpak anteriores;
  instalação apenas do bundle `.flatpak`; a interface abriu com o aviso e o
  botão **Instalar backend no sistema**; `--install-host` instalou o backend
  do pacote root-owned via pkexec e iniciou `asustufd.service`; helper via
  `flatpak-spawn --host pkexec`, D-Bus, 7 jogos com ícones e todas as páginas
  funcionaram;
- self-tests do backend instalado (root-owned) rodam como usuário comum sem
  tentar gravar `__pycache__` em `/usr/local` (`policy-daemon` 22 PASS,
  `final-test --static` 22 PASS após a correção);
- bundle gerado com `flatpak-builder --repo=...` e
  `flatpak build-bundle --runtime-repo=https://dl.flathub.org/repo/flathub.flatpakrepo`;
  instalado com `flatpak install --user` e executado offscreen
  (`QT_QPA_PLATFORM=offscreen --screenshot ...`), com D-Bus funcionando contra
  o `asustufd` do host e os 7 jogos reais listados com ícones (via `icon` em
  `data:` URI retornado pelo daemon);
- ainda vale validar em sessão gráfica real: todas as abas do Notebook em uso
  interativo, abertura de logs e ações que alteram hardware/MUX pela UI.
