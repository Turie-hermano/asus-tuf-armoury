# Flatpak — TUF Control

O pacote Flatpak inclui a **interface** do TUF Control (Qt6/QML + Kirigami), o
**backend do software** (daemon `asustufd`, helper `asustuf-helper`, scripts,
regras polkit, units systemd, GameVisual, ferramentas, scripts do driver) e os
**presets de áudio** (`audio/easyeffects/`: saída, microfone, `.irs` e
autoload). Na primeira execução, o aplicativo instala esse backend no
**sistema hospedeiro** em `/usr/local/lib/asustuf-armoury` (root-owned) via
`pkexec`, instala `asusctl`/`asusd` via `pacman` quando faltar **em hardware
ASUS**, inicia o serviço de sessão, instala o **Easy Effects** pelo Flathub se
faltar, copia os presets/IRS/autoload para o diretório do Easy Effects (com
backup dos arquivos diferentes) e inicia o serviço de áudio.

O driver de MUX (`asus-tuf-control`) e os demais pacotes do sistema
(`cardwire`, `power-profiles-daemon`, `kscreen`, `qt6-tools`, `python`,
`polkit`, `nvidia-smi`) continuam sendo dependências do host — um sandbox
Flatpak não instala módulos de kernel nem todos os pacotes do sistema.

> **Escopo atual (somente ASUS TUF FX507VV):** o suporte ainda depende do
> `asusctl`/`asusd`. O instalador recusa modelos diferentes do FX507VV (issue
> #1) e o helper bloqueia escritas de hardware fora dele; a UI mostra aviso e o
> GameVisual é bloqueado no daemon. O suporte futuro a outros TUF/ROG, Acer
> Nitro V15 e outros fabricantes exigirá perfis de capacidade + um
> substituto/abstração do `asusctl`; veja `docs/seguranca-pkexec.md`,
> `docs/pesquisa-multimodelo/`, `docs/software.md` e
> `docs/checklist-implementacao.md`.

## 1. Backend no host

O jeito recomendado é deixar o próprio Flatpak instalar o backend incluído:
ao abrir sem backend, aparece a barra **“Serviço hospedeiro indisponível”**
com o botão **“Instalar backend no sistema”**. O botão abre uma confirmação
explícita listando o que será instalado e então pede autorização do
administrador via polkit/`pkexec` (uma vez), copia os arquivos do pacote para
`/usr/local/lib/asustuf-armoury` como root, instala `asusctl`/`asusd` via
`pacman` quando faltar em hardware ASUS FX507VV, instala a regra polkit e a
unit `asustufd.service`, inicia o daemon e então instala o Easy Effects pelo
Flathub + presets/IRS/autoload (backup em `~/.config/asustuf/backups/`) e
inicia o serviço de áudio. Em modelos diferentes do FX507VV o instalador
recusa a instalação.

Pela linha de comando, os instaladores podem ser acionados separadamente com:

```bash
flatpak run io.github.Turie_hermano.TufControl --install-host   # backend + asusctl + daemon + áudio
flatpak run io.github.Turie_hermano.TufControl --install-audio  # só Easy Effects + efeitos + serviço
```

O instalador de áudio é um script de usuário comum (nunca `sudo`), instalado
também em `/usr/local/lib/asustuf-armoury/bin/asustuf-install-audio`. Ele
instala `com.github.wwmm.easyeffects` pelo Flathub se faltar, copia
`audio/easyeffects/{output,input,irs,autoload}` para
`~/.var/app/com.github.wwmm.easyeffects/data/easyeffects/` (preservando os
arquivos iguais e fazendo backup dos diferentes) e inicia o Easy Effects em
`--service-mode` se estiver parado. Na aba **Áudio**, quando o serviço não está
disponível, o botão **Instalar Easy Effects e efeitos** executa o mesmo fluxo.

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

Instalados automaticamente pelo pacote Flatpak em hardware ASUS:
- `asusctl` + `asusd` (pacman; perfis, `armoury`, `fan-curve` para o Modo manual);
- Easy Effects (`com.github.wwmm.easyeffects` via Flathub) + presets/IRS/autoload.

Continuam dependências do host:
- `asus-tuf-control` (driver de MUX; pacote separado / submódulo `driver/`);
- `cardwire`, `power-profiles-daemon`;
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

## 1.1 Segurança do pkexec, MUX e privacidade de operações

- `asustuf-helper` (seguro) é o único binário coberto pela regra polkit sem
  senha; comandos destrutivos são recusados quando chamados via `pkexec`
  (`PKEXEC_UID`).
- Operações destrutivas (`mux switch`, `gpu-mode set`, `eco enable/disable`,
  `manual apply/reset`, `modern-standby enable/disable`, `policy auto
  enable/disable`, `policy --execute`, `power-sync`, `cardwire start/stop/set`)
  usam `asustuf-admin`, fora da regra polkit: o primeiro comando administrativo
  do login pede senha via `pkexec` e abre um **daemon root de sessão** com
  socket `0600` do UID, `SO_PEERCRED`, allowlist estrita e hardening systemd
  (`NoNewPrivileges`, `ProtectHome`, `ProtectSystem=strict` com
  `ReadWritePaths=/etc /var/lib /var/log /run`, `RestrictAddressFamilies`,
  `RestrictSUIDSGID`, `LockPersonality`, `BindsTo=user@UID.service`, 8 h/logout).
  Os comandos seguintes da UI são executados sem pedir senha.
- `keyboard-rgb --persist` (e outros comandos fora da allowlist da sessão)
  sempre exigem autenticação individual via `pkexec asustuf-admin`.
- O `gpu-mode auto-mux` da UI continua sem senha somente com o modo Otimizado
  habilitado e na tomada; a troca de MUX em si tem defesa adicional no helper.
- Depois de qualquer troca de MUX, o backend confere `kscreen-doctor -o`; se o
  KWin ficar sem saída ativa, reverte automaticamente para o MUX anterior
  (`rolled_back: true`/`display_recovered`) e mostra o erro, evitando tela preta.
- O `modern-standby` recusa sobrescrever arquivos de terceiros e guarda backup
  dos arquivos gerenciados em `/var/lib/asustuf/backups/modern-standby/`.
- Detalhes completos: `docs/seguranca-pkexec.md`.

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
e `daemon/target/release/{asustufd,asustuf-helper}`, além de `audio/easyeffects/`;
`ui/qml/icons-original/` e `docs/img-original-preview/` continuam fora. O bundle pronto é publicado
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
- separação de privilégios validada em 30/12/2026: `pkexec asustuf-helper eco
  enable --dry-run` retorna `requires_auth: true`; o primeiro comando
  administrativo via `pkexec asustuf-admin` abre a sessão e o seguinte funciona
  pelo socket `0600` sem senha; `keyboard-rgb --persist` é recusado na sessão
  (exige auth individual); hardening do daemon confirmado via `systemctl show`;
- troca real Ultimate→Standard validada no FX507VV com verificação de saúde
  do KWin; simulação de `There are no outputs` no `kscreen-doctor` disparou
  `rolled_back: true`, `display_recovered: true` e reversão automática para
  iGPU; QML das 9 páginas + Modo manual sem avisos;
- bundle gerado com `flatpak-builder --repo=...` e
  `flatpak build-bundle --runtime-repo=https://dl.flathub.org/repo/flathub.flatpakrepo`;
  instalado com `flatpak install --user` e executado offscreen
  (`QT_QPA_PLATFORM=offscreen --screenshot ...`), com D-Bus funcionando contra
  o `asustufd` do host e os 7 jogos reais listados com ícones (via `icon` em
  `data:` URI retornado pelo daemon);
- instalação do Easy Effects do zero validada: app desinstalado e dados de
  presets removidos → `flatpak run io.github.Turie_hermano.TufControl
  --install-audio` reinstalou `com.github.wwmm.easyeffects` pelo Flathub, copiou
  os 12 arquivos de `audio/easyeffects/` (saída, microfone, `.irs` e autoload),
  iniciou o serviço `easyeffects --service-mode` e o backup de preset alterado
  foi criado em `~/.config/asustuf/backups/`;
- `asusctl` já estava instalado nesta máquina (o instalador validou o ramo
  “já instalado” e mantém `asusd` ativo); em hardware não-ASUS o instalador não
  instala `asusctl` e avisa que o suporte é apenas ASUS;
- ainda vale validar em sessão gráfica real: todas as abas do Notebook em uso
  interativo, abertura de logs e ações que alteram hardware/MUX pela UI.
