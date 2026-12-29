# Pesquisa de recursos ASUS/Armoury Crate — ASUS TUF FX507VV

**Data:** 29/12/2026  
**Repositório:** `/home/turie/Documentos/asus-tuf-armoury`  
**Equipamento:** ASUS TUF Gaming F15 FX507VV — Intel Core i7-13620H (6 P-cores + 4 E-cores), NVIDIA GeForce RTX 4060 Laptop, painel interno de 2560×1440 a 165 Hz  
**Sistema:** CachyOS, kernel `7.4.0-3-cachyos`, `asusctl 6.5.0`, `asusd` ativo, KDE Plasma 6 / KWin Wayland  
**Escopo:** pesquisa documental e inspeção **somente leitura** do sistema e do repositório, com apoio de fontes oficiais da ASUS e do código do kernel Linux. Nenhum código foi implementado, nenhum asset proprietário da ASUS foi copiado e nenhum outro arquivo do repositório foi criado ou alterado por esta pesquisa.

> **Método e limites**
>
> - Todos os comandos de inspeção abaixo foram usados apenas para leitura. Comandos que alteram estado (`org.kde.touchpad.toggle`, escrita em `kbd_rgb_mode`/`kbd_rgb_state`, `kscreen-doctor output...mode...`, `asusctl fan-curve --data`, `asusctl armoury set`, `asusctl profile set`, escrita em `cpuN/online`, `systemctl hibernate`, etc.) **não foram executados**; quando aparecem neste documento, estão identificados como proposta ou comando futuro de validação.
> - `sudo -n` estava disponível na sessão, mas não foi usado para escrita.
> - As referências à interface do Armoury Crate vêm dos prints locais já analisados em [`design-armoury-gpt-6-luna.md`](design-armoury-gpt-6-luna.md) e dos FAQs oficiais da ASUS; servem como referência funcional, não como promessa de paridade Linux/Windows.
> - No momento da pesquisa havia trabalho concorrente de outros agentes no repositório (que continuou surgindo durante a redação). Entre os arquivos observados, sem edição nem validação por esta pesquisa, estavam: `M daemon/src/bin/asustuf-helper.rs`, `M daemon/src/bin/asustufd.rs`, `M daemon/src/lib.rs`, `?? bin/asustuf-cpu-cores`, `?? bin/asustuf-display-mode`, `?? bin/asustuf-keyboard-rgb` e `?? daemon/src/processes.rs`, além de alterações de UI e documentação de outros agentes. Os scripts não rastreados foram apenas lidos como contexto; não são tratados aqui como implementação aprovada.

---

## Resumo executivo

| # | Recurso | Referência ASUS/UI | Situação verificada no Linux | Risco dominante | Recomendação resumida |
|---|---|---|---|---|---|
| 1 | Assistente de Suspensão Moderno | Print 02; FAQ ASUS 1047107 / 1035447 | Não existe equivalente ao Modern Standby S0 do Windows. Há `s2idle`, `mem`/`disk` e `suspend-then-hibernate` via systemd/logind; hibernação não testada neste equipamento | Hibernação/retomada não validada; Xid após MUX; escrita de `platform_profile` em D3cold acorda a dGPU ~22 s | Opt-in de “suspensão assistida” via drop-in de `sleep.conf` + logind, default desligado; nunca escrever `/sys/power/state`; preservar guarda de MUX |
| 2 | Tecla AC / atalho de abertura | Print 02; atalho ROG existente `Launch (3)` | Tecla AC aparece como `KEY_PROG3` (`XF86Launch3`) no `Asus WMI hotkeys` (`event8`); já há atalho KDE do `rog-control-center` | Captura global via evdev exige root/`input`, conflita com o desktop e com o ROG Control Center | Usar KGlobalAccel na sessão, sem `keyd`/evdev; detectar conflito e oferecer troca reversível do atalho |
| 3 | Touchpad on/off no KDE Wayland | Print 02 | KWin expõe o touchpad via D-Bus (`InputDevice.enabled` somente leitura/escrita); `org.kde.touchpad` só tem `enable/disable/toggle` sem getter de estado | `toggle` não informa estado e pode alternar às cegas; interface depende da versão do KWin | Estado lido de `org.kde.KWin.InputDevice` (`touchpad=true`, `enabled`); escrita via `org.kde.touchpad.enable/disable`; proxy pelo `asustufd`, sem root |
| 4 | P-Core/E-Core no i7-13620H | Print 02 (“Configuração de núcleos de CPU”) | Topologia confirmada: 6 P-cores (2 threads cada) e 4 E-cores (1 thread cada); `cpuN/online` disponível; CPU0 sempre on-line; já existe script não rastreado de outro agente | Hotplug de CPU é root, pode falhar parcialmente, não persiste sozinho e não foi validado em hardware; CPU0 não pode ser off-line | Apenas em “Avançado”, opt-in e não persistente por padrão; helper root com escrita ordenada, leitura de volta e rollback; usar `cpu_core/cpus` e `cpu_atom/cpus` como fonte explícita |
| 5 | Modo manual no `asusctl` | Prints 09–11; FAQ 1043747 (Edit Manual Mode) | `asusctl` expõe `profile tuning`, `armoury list/get/set` e `fan-curve`; há limites e atributos que falham neste modelo (`EBUSY`, `EINVAL`, assert em D3cold); sysfs direto divergiu de `asusctl armoury get` | Escrita direta ou editor completo pode causar wake de 22 s, assert NVIDIA, sobrescrita pelo `asusd` e confusão de estado | **Não** criar editor Manual CPU/GPU/SYS no fluxo comum. Primeiro só diagnóstico/leitura; se houver controles, opt-in em Avançado, via helper, com snapshot, validação de faixa e restauração |
| 6 | RGB do teclado TUF | Print 05 | `asus::kbd_backlight` tem brilho 0–3 e atributos `kbd_rgb_mode`/`kbd_rgb_state` write-only root; `asusctl`/`asusd` já controlam Aura TUF; sem leitura de estado RGB no kernel local | Sem readback; risco de gravação repetida na flash (`cmd=1`); conflito entre asusd e escrita direta | Usar `asusctl`/`asusd` como dono preferencial; brilho via LED class; se usar sysfs direto, apenas helper root, `cmd=0` por padrão e “gravar no firmware” só com confirmação explícita |
| 7 | Sincronização do modo de energia | Print 02; FAQ 1043747 / 1044699 | PPD ativo mas `disabled` no boot; `asusd` também altera `platform_profile` em AC↔bateria; EPP e perfil atual observados; já existe política `policy auto` opt-in no projeto | PPD e `asusd` podem disputar `platform_profile`/EPP; escrita em D3cold acorda a GPU; `eco` altera `asusd.ron` e ordem de boot | Não criar terceiro escritor. Primeiro painel de leitura e detecção de divergência; opt-in só com um único dono declarado, guarda D3cold e exclusão mútua com `policy auto` |
| 8 | 60 Hz no modo Eco | Não há print de 60 Hz; é extensão proposta | `eDP-1` está em `2560x1440@165` e oferece `2560x1440@60` (modo `2`); `kscreen-doctor` altera modo, mas persiste em `kwinoutputconfig.json`; Flatpak não tem acesso ao KWin/kscreen | `kscreen-doctor` persiste a mudança; falha ao restaurar deixa o painel em 60 Hz; MUX dGPU pode mudar o nome do output | Primeiro controle manual “60 Hz no painel interno” no `asustufd` (sessão), com snapshot do modo original e restauração; só depois, opcionalmente, vincular ao Eco com opt-in |

---

## Princípios transversais recomendados

1. **UI Flatpak fala apenas com o daemon do host.** O manifesto atual (`io.github.Turie_hermano.TufControl.yml`) só tem `--talk-name=org.asustuf.Control` e `--talk-name=org.freedesktop.Flatpak`. Recursos que dependem de D-Bus de sessão (`org.kde.KWin`, `org.kde.touchpad`, `org.kde.kglobalaccel`), de D-Bus de sistema (`login1`, PPD, `asusd`) ou de `kscreen-doctor` devem ser intermediados pelo `asustufd`/helper no host, sem ampliar o sandbox.
2. **Separar sessão de root.** Tudo que depende da sessão gráfica ou do barramento do usuário (KWin, KGlobalAccel, `kscreen-doctor`, leitura de estado do PPD/logind) fica no daemon de sessão. Escritas em sysfs/root, drop-ins de systemd, `/etc/asusd` e hotplug de CPU ficam no helper privilegiado, acionado por polkit, com escopo mínimo.
3. **Um único dono por subsistema.** Evitar que o TUF Control dispute `platform_profile` com PPD/`asusd`, `kbd_rgb_mode` com o `asusd` ou `kwinoutputconfig.json` com o KWin. Onde houver mais de um escritor possível, a arquitetura deve detectar o conflito, apresentá-lo e exigir escolha explícita de dono.
4. **Opt-in, reversível e com marcadores.** Todo recurso que altera configuração do sistema deve começar desligado, mostrar uma prévia/dry-run quando possível, criar backup/snapshot e gravar apenas arquivos gerenciados com marcador próprio. O desligamento deve remover somente o que foi criado pelo TUF Control e nunca apagar drop-ins/configs de terceiros.
5. **Não prometer o que não foi validado.** Hibernação, STH, modos RGB não verificados, ajustes `nv_*`/PPT, hotplug de CPU e troca de modo de vídeo precisam de teste real no FX507VV antes de sair como recurso estável. Este documento aponta explicitamente o que é observado, o que é inferido de fonte externa e o que ainda não foi testado.

---

## 1. Assistente de Suspensão Moderno

### Referência funcional

- No print 02 (`02-dispositivos-fx507vv-configuracao-sistema.png`), o card “Assistente de Suspensão Moderno” aparece na página “Configuração do sistema”, sem interação registrada.
- O FAQ oficial 1047107 (Armoury Crate 5.0) descreve o recurso no Windows como um assistente que ajuda o sistema a entrar em hibernação para economizar bateria quando o período em Modern Standby ultrapassa o tempo configurado, com opção On/Off; o texto oficial observado diz que o recurso é suportado apenas em modelos gaming de 2023 em diante. O FAQ 1035447 explica o Modern Standby S0 do Windows.
- **No Linux não foi encontrado equivalente ao Modern Standby S0 nem ao “assistente” da ASUS.** O que existe é a infraestrutura do systemd/logind para suspender (`s2idle`/`mem`) e hibernar (`disk`), inclusive `suspend-then-hibernate`. Portanto, qualquer recurso do TUF Control deve ser nomeado como “Suspensão assistida (suspender e hibernar)” e não como reprodução do Modern Standby.

### Achados verificados no sistema (somente leitura)

- `/sys/power/mem_sleep` = `[s2idle] deep` — `s2idle` está selecionado; `deep` também aparece como suportado.
- `/sys/power/state` = `freeze mem disk` — o kernel anuncia `freeze` (s2idle), `mem` (suspender para RAM) e `disk` (hibernar).
- `/sys/power/disk` = `[platform] shutdown reboot suspend test_resume`.
- `/sys/power/resume` = `259:3`.
- `/proc/cmdline` contém `resume=UUID=917bc8cc-b22e-487b-ae5f-247f515c367f resume_offset=44358464`.
- Swap presente: `/swap/swapfile` com 24 GiB e `/dev/zram0` com cerca de 23,1 GiB (`swapon --show`).
- `/etc/systemd/sleep.conf` e `/etc/logind.conf` contêm apenas comentários; não existem `/etc/systemd/sleep.conf.d` nem `/etc/systemd/system-sleep`.
- `/usr/lib/systemd/system-sleep/nvidia` existe e trata `suspend-then-hibernate` usando `/proc/driver/nvidia/suspend`.
- `nvidia-suspend.service`, `nvidia-hibernate.service` e `nvidia-resume.service` foram observados como `disabled`.
- A propriedade `SleepOperation` do `org.freedesktop.login1` lista `"suspend-then-hibernate"`, `"suspend"` e `"hibernate"` (além de 3 operações não detalhadas aqui).
- Em `~/.config/powerdevilrc`, `[Battery][SuspendAndShutdown]` contém `LidAction=1` e `AutoSuspendAction=8`. Os valores são os observados; o mapeamento exato desses códigos para ações do PowerDevil precisa ser conferido na versão instalada antes de exibir ou alterar a configuração.
- As man pages `logind.conf(5)` e `sleep.conf(5)` documentam `HibernateDelaySec=` (padrão `2h`), `SuspendEstimationSec=`, `AllowSuspendThenHibernate=`, `HibernateOnACPower=`, `SuspendState=` e `HibernateMode=`. Não há configuração explícita local para esses parâmetros além dos comentários.
- O projeto já documenta riscos relevantes em [`pendencias-tecnicas.md`](pendencias-tecnicas.md):
  - Xid 31/154 em entrada de suspensão após ciclos de MUX; a guarda atual bloqueia apenas (a) painel conectado na dGPU ou (b) Xid fatal no dmesg do boot;
  - perda de DRM master/`EACCESS` no KWin quando a suspensão é disparada diretamente por `/sys/power/state` em vez de logind;
  - escrita de `platform_profile` com a dGPU em D3cold acorda a GPU por cerca de 22 s e pode gerar `NVRM nvAssert`;
  - **hibernação não foi testada** neste equipamento.

### Caminhos, arquivos e comandos verificados

```sh
cat /sys/power/mem_sleep /sys/power/state /sys/power/disk /sys/power/resume
cat /proc/cmdline
swapon --show
ls -la /etc/systemd/sleep.conf /etc/logind.conf /etc/systemd/sleep.conf.d /etc/systemd/system-sleep
cat /etc/systemd/sleep.conf
cat /etc/logind.conf
cat /usr/lib/systemd/system-sleep/nvidia
systemctl list-unit-files 'systemd-*sleep*.service'
systemctl cat nvidia-suspend.service nvidia-resume.service nvidia-hibernate.service
busctl get-property org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager SleepOperation
grep -n -A4 'SuspendAndShutdown' ~/.config/powerdevilrc
```

Comandos de alteração **não executados** (apenas para validação futura): `systemctl hibernate`, `systemctl suspend-then-hibernate`, `systemctl suspend`, edição de `sleep.conf`/`logind.conf`.

### Riscos

- **Hibernação não validada:** ter swapfile, `resume=` e `resume_offset=` no kernel não garante que a imagem de hibernação seja gravada e retomada com segurança neste hardware/driver NVIDIA. Um teste mal sucedido pode causar perda de dados ou sistema inconsistente.
- **Interação com MUX e NVIDIA:** o histórico do projeto tem Xid 31/154 em suspensão após MUX e `EACCESS` do KWin em suspensão direta. A guarda de suspensão existente não deve ser removida nem contornada por este recurso.
- **D3cold:** qualquer caminho que escreva `platform_profile` durante a suspensão/retomada em D3cold pode acordar a dGPU por ~22 s e gerar asserts. Este recurso não deve escrever `platform_profile`.
- **Configuração global:** editar `/etc/systemd/sleep.conf` ou `logind.conf` afeta todas as sessões e usuários. Além disso, o PowerDevil controla tampa/suspensão automática; duas políticas podem entrar em conflito.
- **Semântica diferente do Windows:** Modern Standby S0 e o assistente da ASUS são específicos do Windows/firmware. `suspend-then-hibernate` do systemd é um mecanismo diferente, baseado em tempo e em logind; não há promessa de “hibernar após X minutos em Modern Standby” idêntico.
- **Hooks e serviços NVIDIA:** o hook em `/usr/lib/systemd/system-sleep/nvidia` e os serviços `nvidia-*` precisam ser compreendidos no caminho real de STH; não criar hooks concorrentes em `/etc/systemd/system-sleep` sem necessidade.

### Arquitetura recomendada

- **Escopo do produto:** card opt-in em “Avançado”/“Suspensão e retorno” chamado “Suspensão assistida”, com estado resumido, seletor de atraso (por exemplo 30 min, 1 h, 2 h, 4 h) e botão de ativação/desativação. Default: desligado.
- **Diagnóstico somente leitura no `asustufd`:** expor em JSON o estado de `mem_sleep`, operações disponíveis no logind, presença dos hooks NVIDIA, swap/resume configurado, se há drop-in gerenciado pelo TUF Control e o resultado da última checagem. Exibir “Hibernação não testada neste equipamento” até existir validação explícita.
- **Escrita controlada pelo helper root:** gerenciar exclusivamente um drop-in marcado em `/etc/systemd/sleep.conf.d/` (por exemplo `90-asustuf-suspensao-assistida.conf`) com `AllowSuspendThenHibernate=yes` e `HibernateDelaySec=` escolhido, além de eventual chave necessária documentada; registrar snapshot em `/var/lib/asustuf/` com marcador de gerenciamento. O `disable` remove apenas o arquivo gerenciado e valida que não restaram configurações parciais.
- **Nunca chamar `/sys/power/state` diretamente.** Ações de suspensão devem usar os métodos do logind (por exemplo `SuspendThenHibernate`). A UI não deve oferecer botão que escreva direto em `/sys/power/state`.
- **Preservar as guardas existentes:** a lógica de bloqueio de suspensão por MUX/Xid deve continuar valendo antes de qualquer ação; o recurso de suspensão assistida não deve prometer contornar esse bloqueio. Se a guarda bloquear, mostrar o motivo e não suspender.
- **D3cold:** não incluir nenhuma escrita de `platform_profile`, EPP ou tuning NVIDIA no fluxo de suspensão/retomada. O helper já possui política de preservar D3cold; esse recurso deve reutilizar essa premissa.
- **Interação com PowerDevil:** o TUF Control não deve reescrever `powerdevilrc`; pode apenas ler o estado e explicar que tampa/suspensão automática continuam sob o PowerDevil. Para alterar `HibernateDelaySec`/`AllowSuspendThenHibernate`, o drop-in do systemd é o ponto de configuração, com aviso de que se aplica ao sistema todo.
- **Critério de validação antes de habilitar:** testar em boot limpo, sem MUX dGPU, hibernação pura via logind e `suspend-then-hibernate` em AC e bateria; confirmar retomada, NVIDIA hook, ausência de Xid e integridade dos dados; só então liberar a opção na UI. Até lá, oferecer apenas diagnóstico/leitura e, se muito, um dry-run que mostre o drop-in sem aplicá-lo.

---

## 2. Tecla AC / atalho de abertura

### Referência funcional

- O print 02 mostra o card “Tecla AC” na página “Configuração do sistema”. Nada foi acionado na captura.
- No Windows, o projeto de referência registra o uso da tecla AC/Armoury Crate com código proprietário 56 (discussão g-helper); no Linux o driver `asus-nb-wmi` mapeia o evento WMI `0x38` para `KEY_PROG3`.
- No sistema já existe um atalho KDE global do `rog-control-center` associado a `Launch (3)`; ele é o ocupante atual da tecla.

### Achados verificados no sistema (somente leitura)

- Dispositivo de entrada: `/sys/devices/platform/asus-nb-wmi/input/input11` (`name = Asus WMI hotkeys`), nó `/dev/input/event8`, com capacidades de teclado/rfkill.
- Códigos decodificados do mapa de capacidades/modalias:
  - `0xCA` = 202 = `KEY_PROG3` / `XF86Launch3`;
  - `0xCB` = 203 = `KEY_PROG4`;
  - `0xB7`, `0xB8`, `0xB9` = `KEY_F13`, `KEY_F14`, `KEY_F15`;
  - `0x212` = `KEY_TOUCHPAD_TOGGLE`; `0x213` = `KEY_TOUCHPAD_ON`;
  - `0x1D6` = `KEY_FN_F5`;
  - `0x1AF` = `KEY_DISPLAYTOGGLE`; `0x230` = `KEY_ALS_TOGGLE`; `0x27A` = `KEY_SELECTIVE_SCREENSHOT`;
  - além de teclas de volume/mídia/brilho.
- No fonte `drivers/platform/x86/asus-nb-wmi.c`:
  - `{ KE_KEY, 0x38, { KEY_PROG3 } } /* Armoury Crate */`;
  - `0x60` → `KEY_TOUCHPAD_ON`;
  - `0x6B` → `KEY_TOUCHPAD_TOGGLE`;
  - `0x5C` → `KEY_F15` (Power Gear);
  - `0xB3` → `KEY_PROG4` (AURA).
- Em `~/.config/kglobalshortcutsrc`, o componente `org.opengamingcollective.rog-control-center` contém `toggle_rog=Launch (3)`. O binário `rog-control-center` está instalado.
- Ferramentas presentes: `qdbus6`, `gdbus`, `busctl`, `udevadm`. Ausentes: `keyd`, `evtest`, `xinput`, `acpi_listen`. O usuário `turie` não pertence ao grupo `input`, portanto não consegue abrir/ler `/dev/input/event*` diretamente.
- O barramento de sessão expõe `org.kde.kglobalaccel`; o componente do ROG aparece como `/component/org_opengamingcollective_rog_control_center` na árvore do serviço, e a interface `org.kde.kglobalaccel.Component` oferece métodos de consulta como `allShortcutInfos` e `shortcutNames`.
- Não houve captura física da tecla com `evtest`/`libinput` (ferramentas ausentes ou sem permissão); o mapeamento vem do fonte do kernel e do mapa de capacidades do dispositivo.

### Caminhos, arquivos e comandos verificados

```sh
cat /sys/devices/platform/asus-nb-wmi/input/input11/name
udevadm info --query=all --name=/dev/input/event8
grep -n -B2 -A2 'rog-control-center\|toggle_rog' ~/.config/kglobalshortcutsrc
command -v rog-control-center asustuf-control qdbus6 gdbus busctl udevadm
command -v keyd evtest xinput acpi_listen
id
busctl --user tree org.kde.kglobalaccel
busctl --user introspect org.kde.kglobalaccel /component/org_opengamingcollective_rog_control_center
```

Fonte externa consultada: `drivers/platform/x86/asus-nb-wmi.c` no repositório do kernel Linux; discussão g-helper #4448 sobre o código proprietário 56.

### Riscos

- **Captura global por evdev:** ler ou “pegar” `/dev/input/event8` exige root ou grupo `input` e tende a suprimir a tecla para o restante do desktop. Não é adequado para um recurso de UI; também exigiria daemon privilegiado desnecessário.
- **Conflito com atalho existente:** o `rog-control-center` já está associado a `Launch (3)`. Alterar o atalho sem avisar pode quebrar o fluxo de quem usa o ROG Control Center.
- **Mapeamento dependente de firmware/driver:** o evento chega como `KEY_PROG3` no kernel atual; versões diferentes de firmware/kernel podem mudar o código ou a tecla física. O teste físico no FX507VV ainda precisa confirmar que a tecla AC gera exatamente `KEY_PROG3`/`event8`.
- **Limitações Wayland/Flatpak:** aplicativos Wayland comuns não capturam teclas globais; o sandbox Flatpak não pode registrar/gerenciar atalhos globais no KGlobalAccel do host sem integração adicional.
- **Instalação de `keyd`:** não está instalado e adicionaria um daemon de remapeamento global, mais superfície de risco e conflito com o mapa ABNT2/KDE. Não é necessário para este recurso.
- **Sem captura física validada:** não afirmar que “Fn + tecla” ou combinações específicas funcionam sem teste real.

### Arquitetura recomendada

- **Sem root e sem `keyd`/evdev.** O recurso deve viver na sessão do usuário e usar o KGlobalAccel/KDE como mecanismo de atalho global.
- **Fase 1 — diagnóstico/leitura:** o `asustufd` consulta `org.kde.kglobalaccel` e mostra:
  - se o dispositivo `Asus WMI hotkeys` está presente e qual mapeamento conhecido (`KEY_PROG3`/`Launch (3)`);
  - qual componente/ação está usando `Launch (3)` atualmente (ex.: `rog-control-center` ou o próprio TUF Control);
  - se o TUF Control tem um atalho configurado.
  A leitura deve usar D-Bus (ou, se necessário, leitura pontual de `kglobalshortcutsrc`), nunca escrever o arquivo bruto com o KWin em execução.
- **Fase 2 — opt-in “Abrir o TUF Control com a tecla AC”:** registrar uma ação global própria do TUF Control (por exemplo, um `.desktop` de serviço global ou integração equivalente do KGlobalAccel, com `Exec` chamando o launcher existente do TUF Control ou um método D-Bus `Show` a ser exposto pelo `asustufd`) e associá-la a `XF86Launch3`. Se o KGlobalAccel não oferecer API estável para criar a ação diretamente, a UI deve abrir a janela de Atalhos do KDE com instrução clara e apenas verificar o resultado por leitura; não escrever `kglobalshortcutsrc` por conta própria.
- **Conflito explícito:** ao detectar `Launch (3)` já atribuído ao `rog-control-center` (ou outro componente), mostrar “A tecla AC já está usando o ROG Control Center” e oferecer escolha explícita: manter, trocar para o TUF Control (com backup do atalho anterior em estado próprio) ou cancelar. Nunca roubar o atalho silenciosamente.
- **Reversão:** “Desativar atalho do TUF Control” remove apenas o atalho criado pelo TUF Control; se foi oferecida troca do atalho do ROG, restaurar o valor anterior ou orientar a reconfiguração no KDE. Estado próprio mínimo em `~/.config`/`~/.local/state` do usuário, sem root.
- **Fallback:** manter sempre um botão/atalho alternativo na UI; a tecla AC é um atalho de conveniência, não o único meio de abrir o TUF Control.
- **Flatpak:** a UI apenas chama o `asustufd` via `org.asustuf.Control`; a gestão do atalho ocorre no host, não no sandbox.
- **Validação física necessária:** pressionar a tecla AC com o `asustufd` em modo diagnóstico e confirmar o evento `KEY_PROG3`; testar com `rog-control-center` ativo, após logout/login e após reinício do KWin.

---

## 3. Touchpad on/off no KDE Wayland

### Referência funcional

- O print 02 mostra o card “Touch Pad” em “Configuração do sistema”. O KDE já possui controle nativo e atalho global para o touchpad; o TUF Control não deve criar um segundo mecanismo de baixo nível.

### Achados verificados no sistema (somente leitura)

- Touchpad HID I²C: `ASUP1205:00 093A:2008 Touchpad`, `input13`, `/dev/input/event10`, `mouse1`, barramento I²C, vendor `093a`, product `2008`, `ID_INPUT_TOUCHPAD=1`, integração interna, 125×73 mm.
- Não há atributo de touchpad em `/sys/devices/platform/asus-nb-wmi`; o controle não deve ser procurado no sysfs ASUS.
- `libinput list-devices` falhou por permissão em `/dev/input/event*`; não é necessário para o controle, pois o KWin já conhece o dispositivo.
- `~/.config/kcminputrc` tem a seção `[Libinput][2362][8200][ASUP1205:00 093A:2008 Touchpad]` (2362/8200 = 0x093A/0x2008).
- O KWin Wayland registra no barramento de sessão `org.kde.touchpad` (dono `kwin_wayland`, PID 2060), objeto `/modules/kded_touchpad`, interface `org.kde.touchpad`, com os métodos `enable`, `disable` e `toggle`, **sem método de leitura de estado**.
- `/usr/share/kglobalaccel/org.kde.touchpadshortcuts.desktop` usa:
  - `org.kde.touchpad.enable`;
  - `org.kde.touchpad.disable`;
  - `org.kde.touchpad.toggle`;
  - o atalho padrão de toggle é `Meta+Ctrl+Zenkaku/Hankaku`.
- O KWin também expõe o dispositivo em `/org/kde/KWin/InputDevice/event10`, interface `org.kde.KWin.InputDevice`:
  - propriedade `touchpad` = `true` (somente leitura);
  - propriedade `enabled` = `true` (leitura e escrita);
  - `enabledByDefault` = `true`; `supportsDisableEvents` = `true`;
  - `name` = `"ASUP1205:00 093A:2008 Touchpad"`.
- O gerenciador `/org/kde/KWin/InputDevice`, interface `org.kde.KWin.InputDeviceManager`, expõe `devicesSysNames` com 9 dispositivos (`event9`, `event10`, `event7`, `event0`, `event5`, `event2`, `event1`, `event8`, `event3`), além dos sinais `deviceAdded`/`deviceRemoved`.
- O XML da interface está em `/usr/share/dbus-1/interfaces/org.kde.kwin.InputDevice.xml` e confirma `touchpad` e `enabled` como propriedades tipadas; há também propriedades relacionadas a supressão temporária, como `disableEventsOnExternalMouse` e `disableWhileTyping`.
- `kcm_touchpad.so` e `TouchpadShortcutsPlugin.so` estão instalados; `kreadconfig6`/`kwriteconfig6` existem, mas não foram usados para escrita.
- O código do KWin (`src/plugins/touchpadshortcuts/touchpadshortcuts.cpp`) confirma que `toggle` verifica se todos os touchpads estão habilitados e então chama `enableOrDisableTouchpads(!enabled)`, mas esse estado não é exposto por `org.kde.touchpad`.

### Caminhos, arquivos e comandos verificados

```sh
udevadm info --query=all --name=/dev/input/event10
busctl --user tree org.kde.KWin
busctl --user get-property org.kde.KWin /org/kde/KWin/InputDevice org.kde.KWin.InputDeviceManager devicesSysNames
busctl --user get-property org.kde.KWin /org/kde/KWin/InputDevice/event10 org.kde.KWin.InputDevice touchpad
busctl --user get-property org.kde.KWin /org/kde/KWin/InputDevice/event10 org.kde.KWin.InputDevice enabled
busctl --user introspect org.kde.touchpad /modules/kded_touchpad org.kde.touchpad
cat /usr/share/dbus-1/interfaces/org.kde.kwin.InputDevice.xml
cat /usr/share/kglobalaccel/org.kde.touchpadshortcuts.desktop
grep -n -A2 'ASUP1205\|Touchpad' ~/.config/kcminputrc
```

Comandos de alteração **não executados**: `org.kde.touchpad.toggle`, `org.kde.touchpad.enable/disable`, escrita em `enabled` no D-Bus do KWin.

### Riscos

- **`toggle` não é observável:** `org.kde.touchpad` não tem getter; usar `toggle` para implementar um switch pode dessincronizar a UI se o estado mudar por atalho do KDE, `kcminputrc`, hotplug ou outro programa. Além disso, o método é no-reply (sem confirmação síncrona).
- **Interface dependente da versão do KWin:** os nomes de serviço/objeto/propriedades foram confirmados no KWin atual. Em outra versão, `touchpad` ou `enabled` podem mudar; o código deve degradar para “indisponível” em vez de chutar estado.
- **Vários dispositivos:** `devicesSysNames` contém 9 dispositivos; é obrigatório filtrar `touchpad == true`, agregar corretamente (por exemplo, todos habilitados = ligado) e reagir a `deviceAdded`/`deviceRemoved`.
- **Estado ≠ supressão temporária:** `enabled=true` não significa necessariamente que o touchpad esteja gerando eventos se “desabilitar enquanto digita” ou “desabilitar com mouse externo” estiverem ativos. A UI deve rotular como “Touchpad ativado/desativado” e não prometer que o cursor está sempre ativo.
- **Conflito com o atalho do KDE:** o atalho `Meta+Ctrl+Zenkaku` e o KCM podem alterar o mesmo estado. A UI deve refletir a mudança externa e nunca manter uma cópia local como verdade.
- **Flatpak:** o sandbox não fala diretamente com `org.kde.KWin`/`org.kde.touchpad` (o manifesto atual só permite `org.asustuf.Control`). Deve-se evitar adicionar `--socket=session-bus` ou expor D-Bus do KWin ao Flatpak; usar o `asustufd` do host.
- **Persistência:** o KDE/KWin persiste a preferência nos seus próprios arquivos. Não gravar `kcminputrc` diretamente nem criar um segundo estado persistente que possa divergir do KWin.

### Arquitetura recomendada

- **Tudo na sessão, sem root.** O `asustufd` (processo do usuário no host) acessa o D-Bus de sessão do KWin e expõe ao UI métodos JSON, por exemplo `GetTouchpadState` e `SetTouchpadEnabled(bool)`.
- **Leitura determinística:** listar `org.kde.KWin.InputDeviceManager.devicesSysNames`, consultar cada objeto `/org/kde/KWin/InputDevice/<sysname>`, filtrar `touchpad == true`, ler `enabled` e `name`; opcionalmente assinar `PropertiesChanged` e os sinais do gerenciador para atualizar a UI. Em caso de ausência do KWin ou de propriedade, responder `available=false`/`error` com motivo claro.
- **Escrita idempotente:** em vez de `toggle`, chamar `org.kde.touchpad.enable` ou `org.kde.touchpad.disable` conforme o alvo e depois reler o estado do KWin para confirmar. Se a chamada falhar, não cair para `toggle`. Alternativamente, avaliar o `Set` da propriedade `enabled` no KWin, mas a chamada `enable/disable` preserva o comportamento oficial dos atalhos do KDE e deve ser a primeira escolha; a confirmação vem sempre da leitura.
- **Sem arquivos de estado próprios:** a persistência é do KDE/KWin. O daemon apenas reflete o estado atual e trata mudanças externas. Não escrever em `/sys` nem em `libinput`; não exigir grupo `input`.
- **UI:** switch “Touchpad” com estado atual e indicador de operação em andamento; se houver mais de um touchpad, mostrar “Todos os touchpads” ou detalhar; incluir aviso de que o atalho do KDE continua funcionando e que supressões temporárias não são alteradas por esse switch.
- **Flatpak:** a UI chama somente o método do `asustufd`; nenhuma permissão nova no manifesto.
- **Validação necessária:** alternar pela UI, pelo atalho `Meta+Ctrl+Zenkaku` e pelo KCM; verificar estado após cada um, logout/login, reinício do KWin, hotplug de touchpad externo e coexistência com “desabilitar com mouse externo”.

---

## 4. P-Core/E-Core no i7-13620H

### Referência funcional

- O print 02 mostra a faixa “Configuração de núcleos de CPU”, com escolhas P-Core `6` e E-Core `4` e botão “Aplicar” visualmente desativado. Nenhuma interação foi feita.
- No Windows, esse controle é apresentado na configuração do sistema do Armoury Crate; no Linux a via disponível é o hotplug de CPU em `/sys/devices/system/cpu/cpuN/online`, que tem semântica diferente (runtime, root, sem persistência automática).

### Achados verificados no sistema (somente leitura)

- `lscpu` identifica Intel Core i7-13620H, 16 CPUs lógicas, 10 núcleos por soquete, 2 threads por núcleo.
- Topologia confirmada por `topology/thread_siblings_list`:
  - **6 P-cores**, cada um com 2 threads: grupos `(0,1)`, `(2,3)`, `(4,5)`, `(6,7)`, `(8,9)`, `(10,11)`; `core_id` 0, 4, …, 20;
  - **4 E-cores**, um thread cada: CPUs `12`, `13`, `14`, `15`.
- CPUs 0–15 estavam online no momento da leitura.
- `/sys/devices/system/cpu/cpuN/online` existe para as CPUs desligáveis; **CPU0 não tem arquivo `online`** (é o boot CPU, sempre on-line). As permissões são `root:root`, escrita apenas para root.
- Existem também os atributos explícitos do kernel `/sys/devices/cpu_core/cpus` e `/sys/devices/cpu_atom/cpus`, que podem ser usados como fonte direta de classificação P/E.
- `/sys/devices/system/cpu/intel_pstate/status` está ativo (`active`); `no_turbo` e `max_perf_pct` foram lidos apenas como diagnóstico.
- Já existe no working tree, **não rastreado e não validado por esta pesquisa**, o script `bin/asustuf-cpu-cores` (de outro agente):
  - subcomandos `status` e `set --p N --e M`;
  - descoberta dinâmica por `thread_siblings_list`: grupo de 2 CPUs = P-core, grupo de 1 CPU = E-core;
  - valida `P >= 1` e `E >= 0`;
  - escreve apenas o mínimo necessário, nunca escreve em CPUs sem arquivo `online` (CPU0), desliga o irmão de maior número antes do de menor e religa o de menor antes do de maior;
  - aceita `ASUSTUF_CPU_SYSFS` para testes sem root.
- `daemon/src/lib.rs` também foi modificado por outro agente com `cpu_cores_state()`. Nada foi executado no modo `set` durante esta pesquisa.

### Caminhos, arquivos e comandos verificados

```sh
lscpu
for c in /sys/devices/system/cpu/cpu[0-9]*; do
  printf '%s ' "$c"; cat "$c/topology/thread_siblings_list"
done
for c in /sys/devices/system/cpu/cpu[0-9]*; do
  printf '%s:%s\n' "$c" "$(cat "$c/online" 2>/dev/null || echo RO)"
done
cat /sys/devices/cpu_core/cpus /sys/devices/cpu_atom/cpus
ls -l /sys/devices/system/cpu/cpu0/online \
      /sys/devices/system/cpu/cpu1/online \
      /sys/devices/system/cpu/cpu12/online
cat /sys/devices/system/cpu/intel_pstate/status
cat /sys/devices/system/cpu/intel_pstate/no_turbo
cat /sys/devices/system/cpu/intel_pstate/max_perf_pct
sed -n '1,140p' bin/asustuf-cpu-cores
```

Comandos de alteração **não executados**: `sudo bin/asustuf-cpu-cores set ...`, escrita manual em qualquer `cpuN/online`.

### Riscos

- **Hotplug de CPU é root e pode falhar parcialmente:** o kernel pode recusar off-line de uma CPU por IRQ fixa, kthread ou outros motivos; uma sequência sem rollback pode deixar o sistema em um estado intermediário inesperado. É obrigatório reler todas as CPUs e reportar o estado real, não apenas o código de saída.
- **CPU0 é inviolável:** não existe `cpu0/online`; qualquer implementação que tente escrever em CPU0 falha. O mínimo `P=1` precisa ser explicado como “1 P-core com seus 2 threads” e não como “0 P-cores”.
- **Heurística de topologia:** usar apenas “2 threads = P-core, 1 thread = E-core” funciona neste i7-13620H, mas é uma inferência; os arquivos explícitos `/sys/devices/cpu_core/cpus` e `/sys/devices/cpu_atom/cpus` reduzem o risco de classificação errada em outro modelo/VM.
- **Persistência e expectativa do usuário:** o hotplug em sysfs é runtime; um reboot restaura todas as CPUs. Se o TUF Control persistir a escolha em um serviço de boot, um erro pode deixar a máquina com menos núcleos desde o início, dificultando o diagnóstico. Persistência automática não é recomendada na primeira versão.
- **Desempenho/bateria não comprovados:** reduzir P/E-cores pode diminuir consumo em ociosidade, mas não há medição neste projeto que comprove ganho de bateria; jogos e cargas multithread certamente perdem desempenho. Não vender como economia garantida.
- **Interação com perfis e escalonamento:** `intel_pstate`, governor, IRQ affinity, EC/ventoinhas e perfis do `asusd` continuam atuando; a combinação com Eco/Quiet pode ter efeitos não previstos. O recurso deve ficar isolado em Avançado.
- **Trabalho concorrente:** `bin/asustuf-cpu-cores` e as funções em `daemon/src/lib.rs` existem no working tree, mas não foram avaliadas como prontas; chamar o script não rastreado diretamente pela UI criaria acoplamento frágil e possível divergência de contrato JSON.

### Arquitetura recomendada

- **Posicionamento:** somente em “Avançado”, com confirmação explícita; nunca no fluxo comum nem como parte do seletor de perfil. Default: todos os núcleos on-line (6 P + 4 E), sem persistência entre boots.
- **Leitura sem root:** o `asustufd` lê `online`, `thread_siblings_list` e, quando disponíveis, `cpu_core/cpus` e `cpu_atom/cpus`, e apresenta contagem atual de P/E ativos. Deve mostrar também se há divergência entre a contagem configurada e o estado real lido.
- **Escrita via helper root:** adicionar/validar um subcomando no `asustuf-helper` (por exemplo `cpu-cores status|set --p N --e M`) em vez de a UI chamar `sudo bin/asustuf-cpu-cores`. Se o script existente for aproveitado, ele deve ser revisado, versionado e testado; não depender de script não rastreado.
- **Descoberta robusta:** preferir `cpu_core/cpus` e `cpu_atom/cpus` quando legíveis; usar `thread_siblings_list` como fallback e verificação cruzada. Excluir CPUs sem `online` da escrita; calcular os limites (6 P/4 E no FX507VV) dinamicamente, sem fixar números para outros modelos.
- **Transação e rollback:** antes de escrever, capturar snapshot `{cpu: online}`; aplicar a ordem segura (off-line: irmão de maior número antes do de menor; on-line: menor antes do maior); reler cada CPU; se o estado final divergir do alvo, tentar restaurar o snapshot e retornar `ok=false` com estado atual, erros por CPU e aviso. Se o usuário quiser reverter manualmente, oferecer “Restaurar todos os núcleos” (6/4).
- **Persistência opcional só depois:** se um dia houver opção de aplicar no boot, usar unit própria com marcador, snapshot, condição de existência de estado explicitamente opt-in e fallback para todos os núcleos on-line em erro. Não fazer isso no primeiro ciclo.
- **Testes:** unitários com `ASUSTUF_CPU_SYSFS` para topologias simuladas (incluindo CPU0 sem `online`, falha parcial e contagens inválidas); teste real de escrita no FX507VV em boot descartável, incluindo P=1/E=0, P=6/E=4 e rollback; confirmar que nenhuma escrita foi feita em CPU0 e que o sistema permanece estável.
- **Flatpak:** UI chama apenas o daemon; o helper é acionado por polkit no host.

---

## 5. Modo manual no `asusctl`

### Referência funcional

- Os prints 09–11 (`09-editar-modo-manual-cpu.png`, `10-editar-modo-manual-gpu.png`, `11-editar-modo-manual-sys.png`) mostram o editor “Editar modo manual” do Armoury Crate, com CPU (PL1/PL2 e curva de ventoinha), GPU (offsets, Dynamic Boost, Thermal Target e curva) e SYS (modo de energia). Nada foi aplicado nas capturas.
- O FAQ oficial 1043747 (Armoury Crate 6.0) descreve “Edit Manual Mode” para ajustar manualmente frequências de CPU/GPU e velocidade de ventoinha.
- A especificação local (`design-armoury-gpt-6-luna.md`) é explícita: o editor manual CPU/GPU/SYS é referência visual de outra página, **não requisito funcional do TUF Control**; se algum dia houver ação suportada, deve ser opt-in em “Avançado”, com risco explícito. Não replicar o editor nem o “SYS” cru.

### Achados verificados no sistema (somente leitura)

- `asusctl profile get`: `Active profile: Balanced`, `AC profile Performance`, `Battery profile Quiet`.
- `asusctl profile tuning`: `Profile tuning: true`.
- Documentação oficial do `asusctl`: `profile tuning [true|false]` liga/desliga o grupo de tuning de PPT; quando desligado, a configuração de PPT é armazenada, mas só é aplicada novamente quando o tuning for religado.
- `asusctl armoury list/get` (saída de leitura) no FX507VV:

| Atributo | Faixa e valor atual observados | Observação |
|---|---|---|
| `ppt_pl1_spl` | `28..[40]..135` (padrão citado: 115) | Limite PL1/SPL |
| `ppt_pl2_sppt` | `28..[70]..135` (padrão citado: 135) | Limite PL2/SPPT |
| `nv_temp_target` | `75..[80]..87` (padrão citado: 87) | Alvo térmico da GPU |
| `nv_dynamic_boost` | `5..[25]..25` | Dynamic Boost |
| `panel_overdrive` | `0 choices 1` (binário) | Fora do escopo de “modo manual” |
| `dgpu_disable` | `0 choices 1` (binário) | Fluxo de GPU/Eco próprio; não misturar |
| `gpu_mux_mode` | `0 choices 1` (binário) | MUX tem fluxo próprio e risco associado |

- **Divergência de leitura observada:** no `sysfs` direto de `/sys/devices/platform/asus-nb-wmi`, os valores lidos foram `ppt_pl1_spl=5`, `ppt_pl2_sppt=5`, `nv_temp_target=75`, `nv_dynamic_boost=5` e `panel_od=1`. Isso difere dos valores mostrados por `asusctl armoury get` (40/70/80/25). A causa não foi determinada nesta pesquisa; **não usar o sysfs direto como fonte de verdade para a UI** e reconferir antes de qualquer escrita.
- Fan curves:
  - `asusctl fan-curve --get-enabled`: CPU `enabled=true`; GPU `enabled=false`.
  - `asusctl fan-curve --mod-profile balanced`: CPU com `pwm=(2,17,30,48,76,104,130,255)` e `temp=(50,65,69,73,77,81,96,97)`; GPU desativada.
  - Opções documentadas/observadas: `--enable-fan-curves true|false`, `--enable-fan-curve`, `--fan cpu|gpu|mid`, `--data "30c:1%,..."`, `--default`, `--mod-profile`. A documentação oficial exige 8 pontos, temperaturas e velocidades não decrescentes; `--data` aceita 0–255 sem `%`.
- `/etc/asusd/asusd.ron` observado:
  - `charge_control_end_threshold: 85`; `platform_profile_linked_epp: true`;
  - perfis atuais: AC `Performance`, bateria `Quiet`;
  - `change_platform_profile_on_ac: true`, `change_platform_profile_on_battery: true`;
  - EPP: Quiet `Power`, Balanced `BalancePower`, Performance `BalancePerformance`, Custom `Performance`;
  - `ac_profile_tunings`: `Balanced` habilitado (PPT2 70, PPT1 40, Dynamic Boost 25, Temp 80), `Quiet` habilitado (Dynamic Boost 18, PPT1 45, Temp 85, PPT2 95), `Performance` desabilitado;
  - `dc_profile_tunings`: `Quiet` habilitado (PPT2 60, PPT1 40, Temp 85, Dynamic Boost 0), `Balanced`/`Performance` desabilitados;
  - `armoury_settings: { PanelOverdrive: 1 }`.
- `/etc/asusd/fan_curves.ron` contém curvas `balanced`, `performance`, `quiet` e `custom: []`; nas três curvas padrão a ventoinha CPU está `enabled: true` e a GPU `enabled: false`. A curva CPU de `balanced` é a mesma lida por `asusctl fan-curve`.
- Constatações de hardware já registradas em [`pendencias-tecnicas.md`](pendencias-tecnicas.md):
  - escrever `ppt_pl1_spl`/`ppt_pl2_sppt` pode ser rejeitado com `EBUSY` quando não há fan curve ativa (o kernel `asus-armoury.c` tem a regra `requires_fan_curve`);
  - neste modelo/contexto, `nv_dynamic_boost` retornou `EINVAL` (`max=0`);
  - escrever `nv_temp_target` com a dGPU em D3cold acorda a GPU e gera `NVRM nvAssert`;
  - `panel_overdrive` não acordou a dGPU;
  - o `asusd` aplica o perfil completo ao detectar mudança externa, podendo sobrescrever ajustes manuais inesperadamente;
  - o tuning DC `Quiet` (que inclui `nv_temp_target=85`) também gera asserts quando aplicado em D3cold.
- `asusctl armoury help/get/set` e `asusctl fan-curve --help` foram consultados apenas para leitura; nenhum `set`/`--data` foi executado.

### Caminhos, arquivos e comandos verificados

```sh
asusctl profile get
asusctl profile tuning
asusctl profile set --help
asusctl armoury help
asusctl armoury list
asusctl armoury get
asusctl fan-curve --help
asusctl fan-curve --get-enabled
asusctl fan-curve --mod-profile balanced
cat /etc/asusd/asusd.ron
cat /etc/asusd/fan_curves.ron
cat /sys/devices/platform/asus-nb-wmi/ppt_pl1_spl \
    /sys/devices/platform/asus-nb-wmi/ppt_pl2_sppt \
    /sys/devices/platform/asus-nb-wmi/nv_temp_target \
    /sys/devices/platform/asus-nb-wmi/nv_dynamic_boost \
    /sys/devices/platform/asus-nb-wmi/panel_od
```

Comandos de alteração **não executados**: `asusctl armoury set ...`, `asusctl profile set ...`, `asusctl profile tuning true|false`, `asusctl fan-curve --enable-fan-curves ...`, `--enable-fan-curve`, `--data ...`, `--default`, `asusctl fan-curve ... --fan ...`.

### Riscos

- **Risco térmico/elétrico e de firmware:** alterar PPT, Dynamic Boost, alvo térmico ou curva de ventoinha afeta temperatura, ruído, estabilidade e limites de energia. Um valor inválido/negado pode deixar o estado parcial ou gerar assert de driver; a GPU pode acordar de D3cold por ~22 s.
- **Atributos que não funcionam neste modelo/contexto:** `nv_dynamic_boost` retornou `EINVAL`; PPT exige fan curve ativa; `nv_temp_target` e tuning DC `Quiet` causam assert/wake em D3cold. Não adianta expor sliders “bonitos” que falham ou têm efeito colateral grave.
- **Fonte de verdade ambígua:** `asusctl armoury get` e sysfs direto divergiram (40/70/80/25 vs. 5/5/75/5). Se a UI ler sysfs e o helper escrever via `asusctl`, ou vice-versa, o usuário verá valores diferentes e poderá tomar decisões erradas. É necessário descobrir a causa e unificar a leitura antes de qualquer controle de escrita.
- **Conflito com o `asusd`:** o `asusd` relê/reaplica perfis quando detecta mudanças externas e possui tuning por perfil/fonte; um ajuste manual pode ser sobrescrito em troca de AC/bateria, troca de perfil ou reload. O `asusd` deve continuar sendo o único escritor de `/etc/asusd` e do hardware, ou o recurso precisa declarar explicitamente que assumiu o controle.
- **Curvas de ventoinha:** a GPU está desabilitada; habilitar a curva GPU ou enviar `--data` fora do formato de 8 pontos pode ser rejeitado ou causar comportamento inesperado. A curva personalizada (`custom: []`) não está em uso atualmente.
- **Editor completo é armadilha de escopo:** reproduzir CPU/GPU/SYS, offsets de clock/memória e curvas do print 09–11 exigiria suporte que o `asusctl`/kernel atual não demonstraram (nem offsets de GPU foram encontrados nesta pesquisa); prometer paridade seria incorreto.
- **Persistência não esclarecida:** não foi verificado nesta pesquisa se cada `asusctl armoury set`/`fan-curve --data` persiste em `/etc/asusd/*.ron` ou apenas em runtime, nem como o `asusd` reconcilia na próxima inicialização. Qualquer implementação precisa capturar esse comportamento antes de oferecer “salvar”.

### Arquitetura recomendada

- **Não implementar o editor Manual CPU/GPU/SYS agora.** A recomendação é manter o fluxo comum apenas com os perfis Quiet/Balanced/Performance já existentes e expor, no máximo, diagnóstico somente leitura em “Avançado”:
  - perfil ativo, perfis AC/bateria, estado de `profile tuning`;
  - atributos de `asusctl armoury get` e curvas habilitadas, com aviso de que alguns não são suportados ou seguros neste modelo;
  - botão de copiar JSON/log e link para a documentação de riscos;
  - nenhuma escrita direta em sysfs.
- **Se e somente se houver necessidade real de controles manuais:** tratá-los como recurso experimental separado, opt-in em “Avançado”, com confirmação de risco e escopo reduzido:
  1. **Helper root com API fechada:** subcomandos específicos (por exemplo `energy tuning get` / `energy tuning set --attr ... --value ...`) que chamam `asusctl`/D-Bus do `asusd`; nunca executar shell arbitrário a partir da UI. Validar contra a lista e as faixas lidas dinamicamente de `asusctl armoury get`, nunca hardcode cego.
  2. **Pré-condições obrigatórias por atributo:** para PPT, verificar fan curve ativa; se não houver, recusar com mensagem explicando `EBUSY`; para `nv_dynamic_boost`, detectar `max=0`/`EINVAL` e desabilitar o controle; para `nv_temp_target`/qualquer tuning NVIDIA, recusar ou adiar enquanto a dGPU estiver em D3cold; para MUX/`dgpu_disable`/`gpu_mux_mode`, não oferecer neste módulo (usar o fluxo dedicado de GPU/Eco).
  3. **Snapshot e rollback:** antes da primeira alteração, copiar `/etc/asusd/asusd.ron` e `/etc/asusd/fan_curves.ron` (e registrar estado de perfis/tuning) em snapshot gerenciado em `/var/lib/asustuf/` com marcador; após cada escrita, reler via `asusctl` e comparar com o alvo; em erro, restaurar o snapshot e recarregar o `asusd` conforme procedimento validado; oferecer “Restaurar padrões do asusd”.
  4. **Persistência explícita:** separar aplicação em runtime de salvamento persistente; só permitir alteração persistente em `/etc/asusd` depois de validar como o `asusd` grava/reconcilia os arquivos. Avisar que troca de perfil/fonte pode reaplicar configurações do `asusd`.
  5. **Curvas de ventoinha:** expor somente se o backend validar 8 pontos, monotonicidade e limites; começar por CPU (já habilitada) e manter GPU oculta/desabilitada enquanto `enabled=false`; “Restaurar padrão” deve usar o próprio `asusctl fan-curve --default` ou snapshot validado.
  6. **Toggle de `profile tuning`:** só em Avançado, com texto explicando que desligar o tuning mantém o PPT armazenado, mas não aplicado; evitar que o usuário pense que o slider de PPT está ativo quando não está.
- **Um único dono:** manter o `asusd` como dono do hardware e de `/etc/asusd`; o helper apenas solicita operações suportadas e verifica o resultado. Não ler sysfs direto para exibir valores que possam divergir de `asusctl armoury get`; se a divergência for investigada e resolvida, documentar a fonte única.
- **Flatpak:** UI → `asustufd` → helper via polkit; nada de sysfs/`asusctl` dentro do sandbox.
- **Validação antes de liberar:** em boot limpo, com fan curve CPU ativa, testar cada atributo isoladamente e em rollback; verificar ausência de Xid/assert, temperatura/ruído, aplicação após troca de perfil, persistência após reinício do `asusd` e após reboot; testar que `nv_dynamic_boost`/PPT em D3cold e `nv_temp_target` são bloqueados corretamente. Sem esses testes, manter o recurso apenas como leitura.

---

## 6. RGB do teclado TUF

### Referência funcional

- O print 05 (`05-dispositivos-fx507vv-iluminacao.png`) mostra a aba “Iluminação” do Armoury Crate com efeitos básicos (Estático, Intermitente, Estroboscópio e Ciclo de cor), slider “Tempo” e slider “BRILHO” em 33%. O brilho do print é o **brilho da iluminação do teclado**, não o brilho do painel LCD; a especificação local alerta para não confundir os dois.
- O print não permite concluir que todos os efeitos vistos no `asusctl` (`stars`, `rain`, `laser`, etc.) existam/sintam no TUF FX507VV, nem que o “Estroboscópio” do Windows corresponda ao modo 3 do kernel. O recurso Linux deve ser validado por hardware antes de prometer paridade.

### Achados verificados no sistema (somente leitura)

- LED class: `/sys/class/leds/asus::kbd_backlight/` aponta para o dispositivo `asus-nb-wmi` (`.../asus-nb-wmi/leds/asus::kbd_backlight`).
- Arquivos observados:
  - `brightness` (valor lido `0`), `max_brightness` (`3`);
  - `brightness_hw_changed`, `trigger`;
  - `kbd_rgb_mode` e `kbd_rgb_state`: permissões `--w-------` (somente escrita, root); a leitura como usuário comum falha;
  - `kbd_rgb_mode_index` = `cmd mode red green blue speed`;
  - `kbd_rgb_state_index` = `cmd boot awake sleep shutdown`.
- `systemd-backlight@leds:asus::kbd_backlight.service` é a unidade que gerencia o brilho do LED class no boot/shutdown; não duplicar essa persistência sem necessidade.
- `/etc/asusd/aura_tuf.ron` observado:
  - `brightness: Low`;
  - `current_mode: RainbowWave`;
  - `builtins` com `Static`, `Breathe`, `RainbowCycle`, `RainbowWave`, `Pulse` (cor 166,0,0; velocidade `Med`);
  - estados de energia `boot`, `awake`, `sleep`, `shutdown` habilitados (`true`).
- `asusctl aura effect` lista: `static`, `breathe`, `rainbow-cycle`, `rainbow-wave`, `stars`, `rain`, `highlight`, `laser`, `ripple`, `pulse`, `comet`, `flash`. Essa lista é maior que os `builtins` do `aura_tuf.ron`; efeitos fora do conjunto builtins precisam ser testados no TUF.
- `asusctl aura power-tuf` oferece opções `--awake`, `--keyboard`, `--lightbar`, `--boot`, `--sleep` (conforme ajuda/observação).
- `asusctl leds set off|low|med|high|next|prev|get` também está disponível; `off/low/med/high` correspondem ao brilho 0–3 observado.
- ABI do kernel (`drivers/platform/x86/asus-wmi.c`):
  - `kbd_rgb_mode_store` lê 6 inteiros posicionais `cmd mode red green blue speed`;
  - `cmd 0` usa o comando `0xb3` (aplicação volátil); `cmd 1` usa `0xb4` (salva na flash/BIOS);
  - o driver normaliza `mode >= 12` ou `mode == 9` para `10`;
  - velocidades `0/1/2` mapeiam para `0xe1/0xeb/0xf5`;
  - `kbd_rgb_state_store` lê `cmd boot awake sleep shutdown`; os flags de estado usam `boot=BIT(1)`, `awake=BIT(3)`, `sleep=BIT(5)`, `shutdown=BIT(7)` e `cmd != 0` é codificado como `BIT(2)` no fonte observado.
- Modos conhecidos em fontes e código do kernel/documentação de terceiros para TUF/ROG: `0` Static, `1` Breathe, `2` Rainbow Cycle; relatos indicam `3` como Strobe/efeito adicional, mas há casos em outros modelos (ex.: FX505GE) em que o modo 3 foi aceito e ignorado. **O modo 3 não foi validado no FX507VV.** Modos 4–8 não têm significado confirmado neste projeto; 9 e `>=12` são tratados pelo driver como 10.
- Documentação de terceiros (rogtui, `asusctl-architecture-and-effects.md`) afirma que o `asusd` grava `kbd_rgb_mode` com `cmd=1`, salvando na flash a cada invocação. Isso **não foi verificado de forma independente** nesta pesquisa (o fonte/rotina interna do asusd não foi rastreado), mas é um alerta de desgaste de flash que deve ser tratado como risco.
- O kernel atual desta máquina mantém os atributos como write-only; o patch upstream recente de documentação/leitura de ABI (`Documentation/ABI: asus-wmi: document TUF keyboard RGB attributes`, outubro/2026) não se traduz em readback disponível aqui. O status RGB só pode ser inferido de estado persistido pelo userspace (`aura_tuf.ron`/estado próprio), não lido do hardware.
- Já existe no working tree, **não rastreado e não validado por esta pesquisa**, o script `bin/asustuf-keyboard-rgb`:
  - `status`, `set`, `apply-saved`, `brightness 0..3`;
  - estado em `/var/lib/asustuf/keyboard-rgb.json` (ou `ASUSTUF_STATE_DIR`);
  - mapeia `static/breathe/cycle/strobe` para `0/1/2/3`, velocidade `slow/normal/fast` para `0/1/2`, flags de energia e `--persist`;
  - suporta `ASUSTUF_KBD_RGB_SYSFS` para teste simulado sem root;
  - `daemon/src/bin/asustuf-helper.rs` modificado por outro agente tem subcomando `keyboard-rgb`.
  O script mapeia `strobe` para modo 3 sem evidência de suporte no FX507VV e escreve direto em sysfs, podendo conflitar com o `asusd`; não deve ser promovido a backend estável sem validação.

### Caminhos, arquivos e comandos verificados

```sh
ls -l /sys/class/leds/asus::kbd_backlight/
cat /sys/class/leds/asus::kbd_backlight/brightness \
    /sys/class/leds/asus::kbd_backlight/max_brightness \
    /sys/class/leds/asus::kbd_backlight/kbd_rgb_mode_index \
    /sys/class/leds/asus::kbd_backlight/kbd_rgb_state_index
cat /etc/asusd/aura_tuf.ron
asusctl aura effect
asusctl aura power-tuf --help
asusctl leds set --help
asusctl aura --help
sed -n '1,140p' bin/asustuf-keyboard-rgb
```

Leitura direta de `kbd_rgb_mode`/`kbd_rgb_state` falhou por permissão (arquivos são `--w-------` root), como esperado. Nenhuma escrita foi executada.

Comandos de alteração **não executados**: `asusctl aura effect ...`, `asusctl aura power-tuf ...`, `asusctl leds set ...`, `echo ... > kbd_rgb_mode`, `echo ... > kbd_rgb_state`, `bin/asustuf-keyboard-rgb set ...`.

### Riscos

- **Sem readback no kernel local:** não é possível confirmar pelo sysfs qual modo/cor/velocidade está realmente ativo. O estado salvo em `/var/lib/asustuf/keyboard-rgb.json` ou em `aura_tuf.ron` pode divergir do hardware após hotkey, suspensão, reinício ou ação do `asusd`. A UI deve rotular como “último estado aplicado” quando não houver leitura.
- **Desgaste de flash:** `cmd=1` grava na flash/BIOS; repetir isso a cada ajuste de slider ou a cada boot é indesejado. Fontes de terceiros dizem que o `asusd` pode fazer isso — risco a confirmar. Por padrão, alterações interativas devem usar `cmd=0` (volátil) e só persistir no firmware mediante ação explícita e rara.
- **Dois escritores:** o `asusd` possui `aura_tuf.ron` e já gerencia Aura/brilho; escrever direto em `kbd_rgb_mode`/`kbd_rgb_state` pode ser sobrescrito pelo `asusd` ou criar estado inconsistente entre `aura_tuf.ron` e hardware. O `systemd-backlight` também gerencia o brilho do LED class.
- **Modos/efeitos não suportados:** a lista do `asusctl` é genérica; `aura_tuf.ron` declara apenas cinco builtins. Modo 3/“strobe” e outros efeitos (stars, rain, laser etc.) podem ser aceitos e ignorados, ter efeito diferente ou causar comportamento inesperado no FX507VV; o driver normaliza alguns valores.
- **Permissões e sandbox:** atributos RGB são root write-only; o Flatpak não tem sysfs e não deve receber acesso amplo. O helper root precisa validar entrada numérica estrita (sem shell, sem interpolação) para evitar escrita arbitrária.
- **Estados de energia:** flags `boot/awake/sleep/shutdown` podem deixar o teclado apagado em suspensão/boot se configuradas de forma incorreta; a reversão precisa restaurar os valores anteriores.
- **Sem assets proprietários:** não incorporar animações, ícones ou nomes proprietários da ASUS; usar os nomes funcionais genéricos do `asusctl` ou rótulos próprios em pt-BR, sem copiar capturas/efeitos do Armoury Crate.
- **Brilho não é LCD:** o brilho 0–3 controla o LED do teclado; a UI não deve exibi-lo como brilho da tela nem misturar com GameVisual.

### Arquitetura recomendada

- **Dono preferencial: `asusd`/`asusctl`.** O backend deve usar a via suportada de Aura do `asusctl`/D-Bus do `asusd` para efeitos, energia e brilho (`leds`), deixando o `asusd` persistir em `/etc/asusd/aura_tuf.ron`. Isso evita dois escritores, evita acesso direto à ABI write-only e respeita o modelo de persistência já existente. A UI oferece apenas o que for confirmado no TUF: brilho `off/low/med/high` (0–3) e os efeitos presentes em `aura_tuf.ron`/validados (`static`, `breathe`, `rainbow-cycle`, `rainbow-wave`, `pulse`); efeitos extras do `asusctl` ficam ocultos ou marcados como experimentais até teste visual.
- **Brilho:** ler `brightness`/`max_brightness` (leitura permitida) via daemon; escrever pelo helper/`asusctl leds` com validação 0–3. Não criar persistência paralela para brilho que dispute com `systemd-backlight`; se o `asusd` já restaura a configuração, usar apenas o estado dele. Se a gravação direta no LED class for necessária, o helper deve gravar somente o valor validado e nunca replicar a lógica de save/restore do `systemd-backlight`.
- **Se o `asusctl` não cobrir cor/velocidade ou flags necessárias:** oferecer uma via avançada separada e experimental:
  - subcomando de helper root com argumentos tipados (modo enumerado, RGB 0–255, velocidade 0–2, flags booleanas);
  - por padrão, escrever `kbd_rgb_mode` com `cmd=0` (volátil) e **nunca** `cmd=1` automaticamente;
  - “Salvar no firmware/BIOS” seria uma ação separada, com confirmação explícita e aviso de desgaste; como o `asusd` pode usar `cmd=1`, avaliar primeiro se essa ação é realmente necessária;
  - manter `/var/lib/asustuf/keyboard-rgb.json` apenas como registro do último estado aplicado pela UI, nunca como prova de leitura do hardware; antes de habilitar, decidir se o `asusd` será pausado/coordenado ou se o helper apenas usará a interface dele;
  - não expor o modo 3/“strobe” sem teste visual no FX507VV; validar primeiro `static`, `breathe`, `cycle`, cores primárias, velocidades e flags em gravação volátil;
  - preservar snapshot de `/etc/asusd/aura_tuf.ron` e restaurar por ação explícita.
- **Estado e diagnóstico:** `GetKeyboardRgb` deve retornar `brightness` real do LED class, efeitos disponíveis, estado persistido (origem `aura_tuf.ron`/estado próprio), se há suporte a leitura (hoje não) e eventuais avisos. Não inventar “cor atual” sem readback.
- **Flatpak:** UI → `asustufd` → helper root via polkit; sem acesso direto a `/sys` no sandbox.
- **Validação necessária:** testar em hardware, com brilho baixo e modo estático, cada efeito/cor/velocidade e as flags de energia; observar suspensão/retomada, reboot, `systemctl restart asusd`, se o `asusd` sobrescreve o estado e se há indício de gravação repetida em flash; confirmar reversão para `aura_tuf.ron` original.

---

## 7. Sincronização do modo de energia

### Referência funcional

- O print 02 mostra o card “Sincronização do modo de energia” na página “Configuração do sistema”, com texto explicativo; nada foi alterado na captura.
- O FAQ oficial 1043747 (Armoury Crate 6.0) descreve “Power mode synchronization”: selecionar “Yes” para sincronizar o modo de energia do Windows com o modo de operação do Armoury Crate, podendo alterar depois em Devices → System Configuration → Power mode synchronization. O FAQ 1044699 também menciona que a sincronização habilitada em MyASUS/Armoury Crate faz com que o modo de energia selecionado mude.
- No Linux **não existe um “modo de energia do Windows”**; o equivalente mais próximo é o conjunto `power-profiles-daemon` (PPD) + `platform_profile`/EPP do kernel + perfis do `asusd`. O recurso deve ser definido como uma política de coerência entre esses elementos, não como cópia literal do mecanismo Windows.

### Achados verificados no sistema (somente leitura)

- `powerprofilesctl get` → `balanced`.
- `powerprofilesctl list` mostrou perfis `performance`, `balanced*` e `power-saver`, com `performance` associado a `intel_pstate` e `platform_profile`; `Degraded` = no.
- `power-profiles-daemon` estava **ativo**, mas `systemctl is-enabled power-profiles-daemon` retornou `disabled`. Ou seja, o estado de boot não é simplesmente “habilitado”; a origem da ativação (dependência, D-Bus activation ou início manual) deve ser confirmada antes de assumir quem inicia o serviço.
- `/sys/firmware/acpi/platform_profile` = `balanced`; escolhas disponíveis: `quiet`, `balanced`, `performance`.
- EPP atual observado: `balance_performance`; valores disponíveis: `default`, `performance`, `balance_performance`, `balance_power`, `power`. No `/etc/asusd/asusd.ron`, `profile_balanced_epp` está como `BalancePower`; a diferença entre o EPP lido e o configurado não foi investigada nesta pesquisa e não deve ser atribuída automaticamente a um dos serviços.
- `asusctl profile tuning` = `true`; `asusctl profile get` = ativo `Balanced`, AC `Performance`, bateria `Quiet`.
- `/etc/asusd/asusd.ron` tem `change_platform_profile_on_ac: true` e `change_platform_profile_on_battery: true`, além de `platform_profile_linked_epp: true` e tunings por perfil/fonte descritos no item 5. Portanto, o `asusd` já é um escritor automático de `platform_profile`/EPP em mudança de fonte.
- O projeto já contém automação opt-in distinta:
  - `bin/asustuf-policy-daemon` + `/etc/systemd/system/asustuf-policy.service` (instalada, não habilitada por padrão);
  - observa `/sys/class/power_supply` a cada 3 s, com debounce de 5 s, e executa `asustuf-helper --root <root> policy --execute`;
  - AC → perfil Performance + cardwire Hybrid; bateria → painel iGPU (MUX ao vivo se necessário) + perfil Quiet + cardwire Integrated;
  - a política usa guarda D3cold: se a dGPU estiver em D3cold, a troca de `platform_profile` é adiada (`skipped=d3cold_preservado`) para não acordar a GPU; a ordem é perfil antes do cardwire;
  - estado em `/etc/asustuf-policy-auto.json` e `/var/lib/asustuf-policy/state.json`; log em `/var/log/asustuf-eco/policy.log`.
- O helper também possui `eco enable|disable|status` (opt-in de Eco no boot persistente):
  - o `eco enable` faz patch em `/etc/asusd/asusd.ron` (desliga `change_platform_profile_on_ac/on_battery` e `dc_profile_tunings.Quiet.enabled`), cria drop-ins de `cardwired`/display manager, cria `/etc/systemd/system/asustuf-eco-profile.service`, altera a ordem de boot e salva snapshot em `/etc/asustuf-eco-boot.json`;
  - `eco enable/disable` exige root e mexe em arquivos de sistema; `status`/`--dry-run` são de leitura.
- O `help` do daemon/helper e [`software.md`](software.md) deixam claro que o PPD não é alterado pela política justamente para não disputar `platform_profile` com o `asusd`. Ainda assim, o PPD está ativo e pode ser alterado por outras interfaces (por exemplo, a página de energia do KDE ou `powerprofilesctl`), o que mantém o risco de dois escritores.
- Não foi executada nenhuma mudança de perfil, de PPD, de EPP ou de `platform_profile`.

### Caminhos, arquivos e comandos verificados

```sh
powerprofilesctl get
powerprofilesctl list
systemctl is-active power-profiles-daemon
systemctl is-enabled power-profiles-daemon
busctl --system tree net.hadess.PowerProfiles
busctl --system introspect net.hadess.PowerProfiles /net/hadess/PowerProfiles net.hadess.PowerProfiles
busctl --system get-property net.hadess.PowerProfiles /net/hadess/PowerProfiles net.hadess.PowerProfiles ActiveProfile
cat /sys/firmware/acpi/platform_profile
cat /sys/firmware/acpi/platform_profile_choices
cat /sys/devices/system/cpu/cpu0/cpufreq/energy_performance_preference
cat /sys/devices/system/cpu/cpu0/cpufreq/energy_performance_available_preferences
asusctl profile get
asusctl profile tuning
cat /etc/asusd/asusd.ron
systemctl cat power-profiles-daemon
systemctl cat asustuf-policy.service
cat /etc/asustuf-policy-auto.json
sed -n '1,220p' bin/asustuf-policy-daemon
```

Comandos de alteração **não executados**: `powerprofilesctl set ...`, `asusctl profile set ...`, escrita em `/sys/firmware/acpi/platform_profile`, `asusctl-helper policy auto enable|disable`, `asustuf-helper eco enable|disable`, `systemctl enable/disable power-profiles-daemon`.

### Riscos

- **Múltiplos escritores de `platform_profile`/EPP:** PPD e `asusd` podem escrever o mesmo perfil e EPP; o `asusd` também relê mudanças externas e aplica o perfil completo (incluindo tunings NVIDIA), o que já causou assert/wake em D3cold. Um terceiro “sincronizador” agravaria o problema.
- **Ponto único de verdade ausente:** PPD pode estar ativo sem estar habilitado; o perfil atual (`balanced`) e o EPP lido (`balance_performance`) não correspondem de forma óbvia ao `asusd.ron`; é preciso decidir explicitamente quem manda em quê.
- **D3cold:** qualquer sincronização que escreva `platform_profile` com a dGPU em D3cold acorda a GPU por ~22 s; a política existente já evita isso, e qualquer sincronização precisa da mesma guarda ou de adiamento explícito.
- **Conflito com `policy auto` e `eco`:** `policy auto` já reage a AC↔bateria; `eco enable` altera flags do `asusd.ron`, drop-ins de boot, cardwire e tunings DC. Ativar sincronização de modo de energia junto com essas automações pode gerar disputa, loop de reaplicação ou mudança de perfil inesperada. `eco enable/disable` altera ordem de boot e arquivos do sistema; qualquer integração precisa respeitar o snapshot e não sobrescrever estado não gerenciado.
- **Mapeamento não equivalente:** “power-saver/balanced/performance” do PPD não é garantidamente igual a “Quiet/Balanced/Performance” do `asusd`/`platform_profile`; EPP e limites de potência (tunings) podem divergir. Não afirmar que o Windows “Power mode” foi replicado.
- **Persistência e boot:** mudanças de perfil em runtime podem não sobreviver a reboot se `asusd`/PPD reaplicarem outro estado; o serviço PPD está `disabled`, então contar com ele após reinício sem política explícita pode falhar.
- **MUX/Eco e suspensão:** trocar perfil durante transição de MUX/cardwire ou em D3cold pode acordar a GPU, gerar Xid/assert ou atrasar a operação. A guarda existente deve ser preservada; não executar sincronização durante operações de MUX.
- **Escopo enganoso:** chamar o recurso de “sincronização com o Windows” seria incorreto; o usuário Linux espera que o perfil do sistema e o perfil ASUS concordem, não que exista integração com Windows.

### Arquitetura recomendada

- **Não criar um sincronizador bidirecional cego.** A primeira entrega deve ser um **painel de coerência somente leitura** no `asustufd`: mostrar PPD ativo, `platform_profile`, EPP, perfis do `asusd` (ativo/AC/bateria), estado de `policy auto` e de `eco`, e sinalizar “Em sincronia” ou “Fora de sincronia” com o motivo. Nenhuma escrita automática nessa fase.
- **Definir o conceito de “sincronizado”:** na UI, explicar em linguagem simples que no Linux a sincronização significa manter o perfil de energia do sistema (PPD) e o perfil ASUS (`asusd`) coerentes; oferecer, no máximo, um mapeamento explícito e configurável, por exemplo `power-saver ↔ Quiet`, `balanced ↔ Balanced`, `performance ↔ Performance`, marcado como proposta até validação de que PPD, EPP e `asusd` se comportam como esperado neste modelo.
- **Escolha de um único dono (decisão obrigatória antes de implementar escrita):**
  - **Opção A — PPD como dono de `platform_profile`/EPP:** usar o D-Bus do PPD para ler e alterar o perfil ativo; o helper, com opt-in e snapshot, desligaria as trocas automáticas do `asusd` (`change_platform_profile_on_ac/on_battery`) e validaria se os tunings do `asusd` deixam de ser aplicados ou se precisam ser neutralizados. Antes, verificar se o PPD altera `platform_profile` e EPP exatamente conforme o esperado no FX507VV, se o serviço deve ser habilitado no boot (hoje `disabled`) e se a página de energia do KDE continua funcional. O `eco` existente precisaria ser reconciliado com esse snapshot para não haver dois mecanismos de patch do `asusd.ron`.
  - **Opção B — `asusd`/helper como dono:** manter a arquitetura atual de `policy auto`/`eco`, e não permitir que o PPD seja usado para trocar perfil enquanto a sincronização estiver ativa; se o PPD estiver ativo, a UI deve avisar do conflito e oferecer apenas leitura ou ação explícita via `asusctl`. Só considerar parar/desabilitar o PPD se for validado que o KDE e o restante do sistema continuam funcionando sem ele; não fazer isso silenciosamente.
  - Em qualquer opção, **um terceiro escritor é proibido**: o TUF Control não deve escrever `platform_profile` diretamente no sysfs.
- **Exclusão mútua entre automações:** “Sincronizar pelo perfil de energia do sistema” e “Política automática AC/bateria” não devem rodar ao mesmo tempo; a UI deve mostrar qual automação está ativa, bloquear a ativação simultânea e registrar o dono em estado próprio (por exemplo `/etc/asustuf-policy-auto.json` ou novo arquivo marcado). `policy auto` continua sendo a opção para quem quer AC→Performance/bateria→Quiet; a sincronização por PPD é uma alternativa, não um complemento.
- **Guarda D3cold e ordem de operações:** toda ação de troca de perfil passa pelo helper, respeita a guarda D3cold existente (adiar quando a dGPU estiver em D3cold), não escreve `nv_temp_target`/tunings GPU em D3cold, não roda durante transição de MUX/cardwire e registra o motivo de adiamento. Se o alvo não puder ser aplicado agora, mostrar “será aplicado quando a dGPU sair de D3cold/na próxima transição” em vez de acordar a GPU.
- **Snapshot e reversão:** antes de habilitar qualquer modo com escrita, salvar `/etc/asusd/asusd.ron` (e estado do PPD/unit, se alterado) com marcador próprio e snapshot em `/var/lib/asustuf/`; `disable` restaura os arquivos e o estado de habilitação/atividade anteriores, sem apagar configs de terceiros. Se `eco` já tiver alterado o `asusd.ron`, recusar ativação concorrente ou compor os patches de forma explícita e reversível.
- **Implementação e validação:** ler PPD via D-Bus (`net.hadess.PowerProfiles.ActiveProfile`) e/ou `powerprofilesctl`; ler `asusd` via D-Bus `xyz.ljones.Asusd`/`asusctl`; não parsear saídas instáveis quando houver D-Bus. Testar em hardware: troca pelo PPD, troca pelo `asusctl`, AC↔bateria, `policy auto` ligado/desligado, `eco` ligado/desligado, suspensão/retomada, D3cold sem wake, reboot, falha de um serviço e rollback. Só então liberar o modo opt-in na UI.

---

## 8. 60 Hz no modo Eco

### Referência funcional e limite de evidência

- **Não há evidência nos prints 02/05/09–11 nem nos FAQ oficiais consultados de um controle de 60 Hz vinculado ao modo Eco no Armoury Crate.** O print 05 trata da iluminação do teclado; o design local também não especifica essa função. Portanto, “60 Hz no modo Eco” deve ser tratado como **extensão própria do TUF Control para Linux**, não como paridade comprovada com o Armoury Crate.
- O que existe e foi verificado é que o painel interno oferece um modo de 2560×1440 a 60 Hz e que o KWin pode ser comandado por `kscreen-doctor`. O vínculo com o Eco (GPU desligada/economia) é uma decisão de produto a validar.

### Achados verificados no sistema (somente leitura)

- `kscreen-doctor -j` / `kscreen-doctor -o`:
  - painel interno `eDP-1`, id de saída `1`, habilitado e conectado;
  - modo atual `2560x1440@165.00*` (`currentModeId: "1"`, `refreshRate: 165`);
  - modo disponível `2560x1440@60.00` (id `"2"`, `refreshRate: 60`);
  - escala `1.2`; rotação observada no JSON `1`;
  - o painel está em 165 Hz no momento da inspeção.
- `kscreen-doctor --help` confirma a sintaxe de troca de modo por saída, incluindo `output.<nome>.mode.<id>` e `output.eDP-1.mode.2560x1440@60`.
- Existe `~/.config/kwinoutputconfig.json` (5.862 bytes), que o KWin usa para persistir a configuração de saídas/modos. **A mudança via `kscreen-doctor` altera essa configuração persistida**, não é apenas um ajuste volátil de sessão.
- O manifesto Flatpak atual (`io.github.Turie_hermano.TufControl.yml`) só concede `--talk-name=org.asustuf.Control` e `--talk-name=org.freedesktop.Flatpak`; não há acesso ao D-Bus do KWin nem `kscreen-doctor` dentro do sandbox.
- Já existe no working tree, **não rastreado e não validado por esta pesquisa**, o script `bin/asustuf-display-mode` (de outro agente):
  - `status` e `set --refresh 60|max`, com saída JSON;
  - consulta `kscreen-doctor -j`, escolhe o painel interno (`eDP*`), compara mesma resolução, detecta 55–65 Hz como 60 Hz e escolhe a maior taxa para `max`;
  - usa `kscreen-doctor` para aplicar;
  - há também funções `display_mode_state`/`display_set_refresh` adicionadas em `daemon/src/lib.rs`, mas o helper ainda não tem subcomando de display.
- Nenhuma troca de modo foi executada durante a pesquisa; o estado real permanece 165 Hz.

### Caminhos, arquivos e comandos verificados

```sh
kscreen-doctor -j
kscreen-doctor -o
kscreen-doctor --help
ls -la ~/.config/kwinoutputconfig.json
python3 -m json.tool ~/.config/kwinoutputconfig.json | head -160
cat io.github.Turie_hermano.TufControl.yml
sed -n '1,140p' bin/asustuf-display-mode
```

Comandos de alteração **não executados**: `kscreen-doctor output.eDP-1.mode.2`, `kscreen-doctor output.eDP-1.mode.2560x1440@60`, `bin/asustuf-display-mode set --refresh 60|max`.

### Riscos

- **Persistência inesperada:** `kscreen-doctor` grava a escolha no `kwinoutputconfig.json`. Se o TUF Control aplicar 60 Hz e falhar/crashar antes de restaurar, o painel pode permanecer em 60 Hz após logout/login/reboot, mesmo fora do Eco. É obrigatório salvar o modo original (ID/nome e resolução) e oferecer restauração explícita.
- **Não sobrescrever escolha do usuário:** se o usuário já estava em 60 Hz por vontade própria, ou mudou manualmente para outro modo/resolução durante o Eco, a restauração cega para “maior taxa” pode desfazer a escolha dele. Só restaurar se o modo atual ainda for o modo que o TUF Control aplicou (ou oferecer confirmação).
- **Mudança de resolução/MUX:** durante o Eco/MUX, o painel pode aparecer como `eDP-2` na dGPU ou temporariamente sem saída; escolher apenas `eDP-1` ou fixar IDs pode falhar. É preciso identificar o output interno dinamicamente, verificar `connected`/`enabled` e não trocar modo durante transição de MUX/`kscreen-doctor` concorrente.
- **Heurística de 60 Hz:** detectar 55–65 Hz pode classificar errado uma taxa de 59,94 Hz ou um modo de painel diferente; no entanto, selecionar pelo `refreshRate` mais próximo de 60 e pela mesma resolução é razoável, desde que a UI mostre o modo exato antes de aplicar e valide após.
- **KWin/Flatpak:** o script `kscreen-doctor` depende do ambiente gráfico do usuário (D-Bus de sessão, `WAYLAND_DISPLAY`); executá-lo como root pelo helper provavelmente falha ou atinge a sessão errada. Tem que ser executado na sessão do usuário; portanto `kscreen-doctor` e o estado da tela ficam no `asustufd`, não no helper root.
- **Efeitos colaterais gráficos:** trocar 165→60 Hz pode causar piscada preta, reconfiguração de saídas, notificação do KDE, mudança de escala/perfil de cor/GameVisual e impacto em jogos/apps; não há teste real desta pesquisa. Em MUX dGPU, `kscreen-doctor` pode listar outro output; validar nos dois modos de GPU.
- **Eco e boot:** se o Eco for aplicado no boot antes de o KWin iniciar, não existe `kscreen-doctor`/sessão para baixar a taxa; seria necessário um serviço de sessão pós-login que observe o estado do Eco e aplique/restaure, adicionando complexidade e riscos de corrida com o KWin.
- **Sem evidência ASUS:** não prometer que o modo Eco do Armoury Crate no Windows realmente force 60 Hz; o recurso deve ser descrito como escolha do TUF Control.

### Arquitetura recomendada

- **Primeiro entregar um controle manual seguro de taxa no painel interno**, separado do Eco:
  - no `asustufd` (sessão do usuário), ler `kscreen-doctor -j` e expor `GetDisplayMode` com saída interna, modo atual, modo de 60 Hz da mesma resolução e modo máximo;
  - ação “Aplicar 60 Hz” / “Restaurar taxa máxima” no daemon, executando `kscreen-doctor` com validação de saída, resolução e modo; nunca chamar `kscreen-doctor` a partir do sandbox Flatpak;
  - antes de aplicar, salvar em estado do usuário (por exemplo `~/.local/state/asustuf/display-mode.json` ou estado próprio do daemon) o snapshot: nome do output, `currentModeId`, nome do modo, resolução, taxa, escala e timestamp, além do estado anterior de `kwinoutputconfig.json` se necessário para diagnóstico;
  - aplicar somente se o output interno estiver conectado/habilitado e o modo de destino existir com a mesma resolução; depois reler `kscreen-doctor -j` e confirmar;
  - restaurar somente se o modo atual ainda corresponder ao modo aplicado pelo TUF Control e o output continuar sendo o painel interno; caso o usuário tenha mudado, não sobrescrever e mostrar “modo alterado por fora”;
  - oferecer sempre um botão “Restaurar” e documentar o comando manual de recuperação (`kscreen-doctor output.eDP-1.mode.<id>`), sem depender do estado do daemon.
- **Vínculo opt-in com o Eco, depois da validação do controle manual:** na UI, caixa “Ao ativar o Eco, reduzir o painel interno para 60 Hz” com default desligado e texto explicando que isso altera a configuração persistida do KWin. Quando ativado:
  - o `asustufd` observa a mudança de estado do Eco (via D-Bus/estado do helper) e aplica 60 Hz após a operação de GPU/Eco terminar, nunca durante a transição de MUX/cardwire;
  - ao sair do Eco/restaurar a dGPU, tenta restaurar o modo anterior usando o snapshot; se o modo mudou ou o output sumiu, apenas limpa/avisa e não força;
  - em boot com Eco persistente, um serviço de sessão do usuário (acionado após o KWin iniciar) aplica 60 Hz se a preferência estiver ativa, com timeout e fallback; não tentar rodar `kscreen-doctor` em `asustuf-eco-profile.service` (root, antes do display manager);
  - se o usuário desligar a preferência ou o Eco, restaurar e remover o snapshot aplicado.
- **Sem persistência duplicada de output:** não editar `kwinoutputconfig.json` diretamente nem copiá-lo por cima; usar `kscreen-doctor` como interface suportada e manter apenas metadados do snapshot do TUF Control para saber se a mudança foi feita por ele. Se for necessário snapshot integral para rollback, guardá-lo separado e só restaurar em falha explícita validada, nunca em condição de corrida com o KWin.
- **Sem root:** este recurso é inteiramente de sessão; o helper root não deve executar `kscreen-doctor`. A UI Flatpak continua falando apenas com o daemon via `org.asustuf.Control`.
- **Critério de validação:** testar em hardware a troca 165↔60 no painel `eDP-1` (iGPU e, se aplicável, MUX dGPU), verificar escala/rotação/GameVisual, logout/login, reboot, falha simulada no meio da operação, mudança manual do usuário no KDE e restauração; só depois avaliar o vínculo com o Eco e o comportamento no boot.

---

## Resumo dos achados principais

1. **O que já existe e é seguro integrar:** o KDE Wayland expõe estado e controle do touchpad por D-Bus; o `asusd`/`asusctl` já gerenciam perfis, Aura do teclado e curvas de ventoinha; o logind expõe operações de suspensão; `kscreen-doctor` oferece o modo de 60 Hz do painel; o KWin/KGlobalAccel já trata atalhos globais. Esses são os melhores pontos de partida para o TUF Control.
2. **O que não existe como no Windows:** não há Modern Standby S0/“Assistente de Suspensão Moderno” equivalente; a tecla AC no Linux é `KEY_PROG3`/`XF86Launch3`, não o código proprietário 56 do Windows; o RGB TUF não tem leitura de estado no kernel local; e “sincronizar modo de energia” precisa ser reinterpretado como coerência entre PPD, `platform_profile`/EPP e `asusd`, não como integração com o Windows.
3. **Riscos de hardware já comprovados pelo projeto:** suspensão após MUX tem histórico de Xid 31/154; escrita de `platform_profile` em D3cold acorda a dGPU ~22 s e pode gerar assert NVIDIA; `nv_temp_target` e o tuning DC `Quiet` também acordam/geram assert; `ppt_*` exigem fan curve ativa (`EBUSY`); `nv_dynamic_boost` pode retornar `EINVAL`; `kscreen-doctor` persiste em `kwinoutputconfig.json`; `asusctl aura`/sysfs pode gravar na flash com `cmd=1`. Esses riscos precisam aparecer na UI e nos testes, não apenas no código.
4. **Conflitos de autoria de estado:** há vários escritores potenciais — `asusd` × PPD para `platform_profile`/EPP, `asusd` × escrita direta para RGB, KWin × `kscreen-doctor` para modos de saída, KDE × TUF Control para touchpad/atalhos, e `policy auto` × `eco` × sincronização. A arquitetura recomendada é declarar um único dono por subsistema e detectar/rejeitar conflitos em vez de disputar o estado.
5. **Divergência ainda não explicada:** `asusctl armoury get` mostrou 40/70/80/25 para `ppt_pl1_spl`/`ppt_pl2_sppt`/`nv_temp_target`/`nv_dynamic_boost`, enquanto o sysfs direto de `asus-nb-wmi` mostrou 5/5/75/5 (e `panel_od=1`). A causa não foi determinada; até esclarecer, a UI não deve ler sysfs direto como verdade nem oferecer escrita manual baseada nele.
6. **Trabalho concorrente não incorporado:** os scripts `bin/asustuf-cpu-cores`, `bin/asustuf-keyboard-rgb` e `bin/asustuf-display-mode`, além das funções/subcomandos adicionados em `daemon/src/lib.rs` e `daemon/src/bin/asustuf-helper.rs`, são trabalho de outros agentes observado no working tree. Foram tratados apenas como contexto; nenhum deles deve ser considerado pronto, seguro ou validado por esta pesquisa.
7. **Ordem sugerida de implementação (por risco/benefício):**
   - **Baixo risco, alto valor:** touchpad on/off (item 3) e controle manual de 60 Hz no painel (parte do item 8), ambos no daemon de sessão;
   - **Baixo/médio risco, com decisão de UX:** tecla AC via KGlobalAccel (item 2) e RGB pela via `asusctl`/`asusd` (item 6), depois de validar efeitos no hardware;
   - **Médio risco, requer helper e snapshot:** P/E cores em Avançado (item 4), sincronização de modo de energia com dono único (item 7) e, por último, suspensão assistida com testes de hibernação (item 1);
   - **Escopo reduzido/experimental:** modo manual do `asusctl` (item 5) apenas como diagnóstico e, se realmente necessário, controles pontuais em Avançado — não reproduzir o editor CPU/GPU/SYS do Armoury Crate.

---

## Fontes consultadas

### Locais (somente leitura)

- `/home/turie/Documentos/asus-tuf-armoury/docs/design-armoury-gpt-6-luna.md`
- `/home/turie/Documentos/asus-tuf-armoury/docs/software.md`
- `/home/turie/Documentos/asus-tuf-armoury/docs/pendencias-tecnicas.md`
- `/home/turie/Documentos/asus-tuf-armoury/bin/asustuf-policy-daemon`
- `/home/turie/Documentos/asus-tuf-armoury/bin/asustuf-cpu-cores` (não rastreado; apenas leitura)
- `/home/turie/Documentos/asus-tuf-armoury/bin/asustuf-keyboard-rgb` (não rastreado; apenas leitura)
- `/home/turie/Documentos/asus-tuf-armoury/bin/asustuf-display-mode` (não rastreado; apenas leitura)
- `/home/turie/Documentos/asus-tuf-armoury/io.github.Turie_hermano.TufControl.yml`
- `/etc/asusd/asusd.ron`, `/etc/asusd/fan_curves.ron`, `/etc/asusd/aura_tuf.ron`
- `/sys/power/*`, `/proc/cmdline`, `/sys/devices/system/cpu/*`, `/sys/devices/platform/asus-nb-wmi/*`, `/sys/class/leds/asus::kbd_backlight/*`, `/sys/firmware/acpi/platform_profile*`
- `/usr/share/dbus-1/interfaces/org.kde.kwin.InputDevice.xml`, `/usr/share/kglobalaccel/org.kde.touchpadshortcuts.desktop`, `/usr/lib/systemd/system-sleep/nvidia`
- `~/.config/powerdevilrc`, `~/.config/kglobalshortcutsrc`, `~/.config/kcminputrc`, `~/.config/kwinoutputconfig.json`

### Oficiais ASUS (referência funcional, sem cópia de assets)

- FAQ 1047107 — Armoury Crate 5.0 / Assistente de Suspensão Moderno: `https://www.asus.com/support/faq/1047107`
- FAQ 1035447 — Modern Standby (S0): `https://www.asus.com/support/faq/1035447`
- FAQ 1043747 — Armoury Crate Introduction (Ver 6.0): `https://www.asus.com/support/faq/1043747`
- FAQ 1044699 — Power Mode Synchronization: `https://www.asus.com/support/faq/1044699`

### Kernel Linux e documentação de terceiros

- `drivers/platform/x86/asus-nb-wmi.c`
- `drivers/platform/x86/asus-wmi.c`
- `drivers/platform/x86/asus-armoury.c`
- Patch/LKML “Documentation/ABI: asus-wmi: document TUF keyboard RGB attributes” (Bartu Alev, outubro/2026) e patch “asus-wmi: Add support for TUF laptop keyboard RGB” (LWN)
- Documentação do `asusctl`: `https://opengamingcollective.github.io/asusctl/usage/asusctl.html`
- KWin: `src/plugins/touchpadshortcuts/touchpadshortcuts.cpp` e interfaces D-Bus locais do KWin
- ArchWiki TUF Gaming; discussão g-helper #4448; documento de terceiros rogtui `asusctl-architecture-and-effects.md` (usado apenas como pista; afirmações não confirmadas no aparelho estão marcadas no texto)
