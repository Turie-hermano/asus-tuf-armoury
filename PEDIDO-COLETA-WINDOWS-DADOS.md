# Pedido de coleta — Fase 2: dados de configuração do Windows

## Cabeçalho

- **Objetivo:** coletar, **somente em modo leitura**, configurações, registros, valores, tabelas e arquivos de configuração do Windows/Armoury Crate/AsusOptimization/MyASUS que ainda faltam para implementar e sincronizar no **TUF Control (Linux)** os recursos de paridade funcional (não visual) do **ASUS TUF Gaming F15 FX507VV**.
- **Dispositivo:** ASUS TUF Gaming F15 FX507VV, BIOS FX507VV.332, i7-13620H (P-Core/E-Core), RTX 4060 Laptop, painel interno BOE0B68 / 2560×1440@165 Hz, Windows 11 Pro 10.0.26300 (26H2, build 26300.10253), Armoury Crate 6.7.6.0 / Serviço 6.7.4.0.
- **Data da coleta:** ______________________ (preencher no Windows; AAAA-MM-DD).
- **Pasta de saída no Windows:** `C:\Users\turie\Downloads\asus-tuf-mux\data\windows\fase2\`
  - Se o projeto estiver em outro caminho, manter a mesma estrutura `...\data\windows\fase2\`.
- **Entrega ao Linux:** compactar em `asus-tuf-fase2-AAAAMMDD-HHMM.zip` (ao lado de `fase2\`), calcular SHA-256 do zip e trazer para `/home/turie/Documentos/asus-tuf-mux/data/windows/fase2/` (extrair mantendo `README.txt` e `manifest.json` na raiz de `fase2/`).
- **O que NÃO se pede:** interface gráfica, navegação em telas, cliques para “testar” funções, screenshots, assets/logos/ícones/imagens, executáveis, DLLs, drivers, instaladores ou binários do Armoury Crate.

---

## 1. Regras de segurança e privacidade (obrigatórias)

- **Somente leitura.** Não alterar hardware, firmware, BIOS/EC, drivers, serviços, boot, registro, planos de energia, brilho, áudio ou configurações do Windows.
- **NÃO alterar** modo de GPU/MUX (`Ultimate`/`Standard`/`Eco`/`Otimizado`), perfil de operação, PL1/PL2, offsets, Dynamic Boost, Thermal Target, curvas de ventoinha, iluminação RGB, estado do teclado, touchpad, teclas de atalho, Assistente de Suspensão Moderno ou qualquer opção do Armoury Crate/MyASUS. Não é necessário abrir o Armoury Crate.
- **NÃO instalar, baixar, desinstalar, atualizar ou executar** instaladores, ferramentas de terceiros, scripts desconhecidos, atualizações do Windows, BIOS/EC ou drivers. Usar apenas PowerShell 5.1, CMD, `reg.exe`, `powercfg.exe`, `pnputil.exe` e cmdlets nativos de leitura.
- **NÃO invocar métodos WMI/ACPI/AsIO3** que escrevam no EC/firmware (ex.: `AsusAtkWmi_WMNB`). Listar classes/métodos apenas como metadados (`Get-CimClass`); não chamar métodos.
- **NÃO copiar binários:** excluir `.exe`, `.dll`, `.sys`, `.winmd`, `.msi`, `.cab`, `.pri`, `.pak`, `.zip` de pacotes, fontes, imagens, SVGs, ícones, GIFs, vídeos e screenshots. De executáveis/DLLs, apenas nome, versão e SHA-256 em CSV, se pedido.
- **Só copiar arquivos pequenos de configuração/estado:** `.ini`, `.json`, `.xml`, `.cfg`, `.conf`, `.ron`, `.txt`, `.yaml`, `.yml` e `.log` pequeno (≤256 KB) quando for claramente log de configuração/estado. Limite padrão: ≤2 MB por arquivo. Ignorar pastas `Assets`, `img`, `images`, `Cache`, `Logs` e similares.
- **Privacidade:** não coletar senhas, tokens, chaves de produto/serial, dados de conta ASUS/Windows, e-mails, histórico, arquivos pessoais, `Documents`, `Downloads`, `Desktop` ou perfis de navegador. Se um arquivo de configuração contiver caminho de usuário (`C:\Users\turie`), anotar ou substituir por `<USER>` no resumo/README; não há necessidade de apagar o valor original se ele for indispensável à configuração, mas avisar no README.
- **Registro:** exportar **somente chaves específicas** listadas neste pedido. **NÃO** executar `reg export HKLM\SOFTWARE\ASUS ...` na raiz nem exportar árvores amplas: a coleta inicial mostrou subárvores sensíveis/de conta sob `HKLM\SOFTWARE\ASUS` (ex.: `Redemption`, `UserCenter`, `Survey`, `Feedback`). Nunca incluir essas árvores no zip.
- **Logs/reports:** não copiar logs de sessão/telemetria nem `powercfg /sleepstudy` bruto se contiverem nomes de aplicativos, processos ou caminhos pessoais sem revisão; usar a versão resumida/anonimizada descrita em PWR-03.
- **Se algo exigir escrita ou mudança de estado:** **PARE**, não faça e registre em `README.txt` como “não coletado” com o motivo.
- **NÃO editar** o repositório Linux nem outros arquivos do projeto; no Windows, trabalhar apenas dentro de `...\data\windows\fase2\`.

---

## 2. O que já foi coletado (NÃO pedir de novo)

Já está no repositório do driver (`/home/turie/Documentos/asus-tuf-mux`):

- `data/windows/gamevisual/` — **GameVisual final**: 10 modos/LUTs medidas (`final/modes-lut.json`, perfis, ICC/ICM), `modes.json`, `mechanism-analysis.txt`, `manual-settings.json`, `official-asus-cdn/` (zip oficial + ICMs), `original/`, `restored/`, `final/README.txt`, `final/manifest.json`; 267/772 arquivos conferidos com SHA-256. **Não repetir captura de LUT/gamma/ICC do GameVisual.**
- `data/windows/audio/` — **inventário de áudio e microfone** (`audio-inventory.json`, `denoise-ai-ui-strings-ptbr.json`, `README.md`): modos Realtek `rtkgenf`, estados, DenoiseAIPlugin `Config.ini`, flags de registro, endpoints, presets Dolby. **Não repetir inventário de áudio.**
- `data/windows/system/system-info.json` — versões de BIOS, Windows, Armoury Crate/serviço/plugins, drivers Intel/NVIDIA, IGCL, serviços e processos ASUS.
- `data/windows/ui-reference/` — `pages.md`, `ui-texts-ptbr.json` e screenshots (apenas referência local; **não recapturar** nem copiar assets).
- `armoury-crate/` — extração do Armoury Crate 6.7.6.0, serviço, one-package, ArmouryDevice/AC_DenoiseAI, ROG Live Service, `data/windows` **e** `programdata-config/` com `Data/` e `Manual/` de `C:\ProgramData\ASUS\ARMOURY CRATE Config` (arquivos `AC_Config.FanAcoustic.FX507VV.cfg`, `AC_Config.PowerMode.FX507VV.enc`, `AC_Config.TGP.FX507VV.enc`, `ConfigInstaller.xml`, `FX507VV_{BA,HP,PS}PowerScheme.pwcfg`, `InitialSetting.ini`, `ThrottleGear_FX507VV.xml`, `ThrottlePlugin.{AC,DC}ManualConfig.bin`). **Conferir hash/estado atual, mas não é preciso recopiar se idêntico.**
- `data/registry/asus-software.reg` (export inicial de 26/12/2026, inclui parte de `HKLM\SOFTWARE\ASUS`, `AsusOptimization`, `Armoury Crate Service`, `AuraPlugin`, `AacNBDTHal\AuraDeviceInfo`), `acpi-ASUS2018.reg`, `acpi-ASUS9001.reg`, `acpi-NVDA0820.reg`, `acpi-PNP0C14.reg`; `data/system/` (`dxdiag.txt`, `machine.json`, `drivers*.json`, `services.json`, `installed-apps.json`, `display.json`, `pnp-all-present.json`, `powercfg-a.txt` — só `/a`); `data/nvidia/` (registry/DSM/nvidia-smi/dds-status); `data/wmi/` (classes, eventos, chamadas WMI, tentativa NVDS); `data/acpi/`, `data/edid/`, `data/hardware/`.

> A coleta inicial de registro **não** tem `HKCU\Software\ASUS`, `HKLM\SOFTWARE\WOW6432Node\ASUS`, estado `LocalState` do pacote UWP, `powercfg /query`, configurações atuais de `AsusOptimization`/`Customization.ini` completas nem arquivos de configuração de RGB/fan/bateria/hotkeys. É isso que a Fase 2 complementa.

---

## 3. Estrutura de entrega no Windows

Criar `C:\Users\turie\Downloads\asus-tuf-mux\data\windows\fase2\` com:

```
fase2/
  README.txt              resumo do que foi obtido/não obtido, data, versões, limitações, anonimizações
  manifest.json           {generated_at, base, files:[{path,size,sha256}], ...}
  inventory/              cabeçalho, listas de arquivos/chaves, CSV de metadados
  registry/               exports .reg de chaves específicas (sem árvores sensíveis)
  files/                  cópias pequenas de configuração (preservando caminho relativo)
  rgb/                    resumo e achados de iluminação RGB
  manual/                 resumo e achados de Manual/Throttle/perfis
  system/                 resumo de sistema, CPU cores, hotkeys, touchpad, MS Assistant
  eco-refresh/            dados de refresh/Eco/modos do painel
  battery/                dados de Battery Health Charging/Eco/MyASUS
  fan/                    tabelas/curvas/estados de ventoinha
  gpu/                    modos GPU/MUX/Otimizado/notificações
  power/                  powercfg, planos, suspensão/modern standby
```

Nos arquivos de resumo por área, basta texto curto em pt-BR com: **o que foi encontrado**, **caminho/chave exato**, **valor observado**, **o que não existia/não foi coletado**. Não é necessário interpretar tudo; o agente Linux fará a análise.

---

## 4. Checklist por área

Formato: cada item tem **dado necessário**, **onde/como extrair** (comandos prontos na seção 5), **saída**, **prioridade**, **conferência** e **o que NÃO fazer**.

### 4.1 Iluminação RGB do teclado TUF (Aura/Armoury Crate/AsusOptimization)

#### RGB-01 — Inventário de arquivos e chaves de iluminação
- **Dado necessário:** localizar onde Windows/AC/Aura/AsusOptimization persistem efeito, cor, brilho, tempo/velocidade e presets do teclado TUF.
- **Onde/como:** copiar configs pequenos (blocos 5.2/5.4) de `C:\ProgramData\ASUS\ASUS System Control Interface\AsusOptimization\`, `C:\ProgramData\ASUS\ARMOURY CRATE Config\`, `C:\ProgramData\ASUS\AuraPlugin\` (se existir), `C:\Program Files\ASUS\Armoury Crate Service\` (pastas de Aura/plugins), `C:\Program Files (x86)\ASUS\ArmouryDevice\`, DriverStore `asussci2*\ASUSOptimization\` e `%LOCALAPPDATA%\Packages\B9ECED6F.ArmouryCrate_*\LocalState\`, filtrando nomes por `aura|rgb|kbd|keyboard|kblight|light|led`. Exportar (bloco 5.3): `HKLM\SOFTWARE\ASUS\AuraPlugin`, `HKLM\SOFTWARE\ASUS\AURA Plugin Socket Server`, `HKLM\SOFTWARE\ASUS\AsRogAuraServiceSDK`, `HKLM\SOFTWARE\ASUS\AacNBDTHal\AuraDeviceInfo`, `HKLM\SOFTWARE\ASUS\ASUS System Control Interface\AsusOptimization\ASUS Keyboard Hotkeys`.
- **Saída:** `rgb\inventario-arquivos.csv`, `rgb\resumo.txt`, `files\...`, `registry\hklm-*.reg`.
- **Prioridade:** essencial.
- **Conferência:** pelo menos um arquivo/chave de estado de iluminação listado com caminho, tamanho e SHA-256; nenhum `.exe/.dll/.sys`/imagem copiado.
- **NÃO fazer:** abrir/clicar em Iluminação, mudar cor/efeito/brilho, copiar `AuraPlugin` binário/assets, rodar instalador do “Aura Sync”.

#### RGB-02 — Efeitos suportados, parâmetros e defaults
- **Dado necessário:** quais efeitos existem no Windows (Estático/Intermitente/Estroboscópio/Ciclo de cor), parâmetros de tempo/velocidade, brilho (níveis 0–3? 0–100%?), cores/presets, valores mínimos/máximos/default e nomes internos dos modos.
- **Onde/como:** todos os arquivos/chaves do RGB-01; em especial valores em `HKLM\SOFTWARE\ASUS\ASUS System Control Interface\AsusOptimization\ASUS Keyboard Hotkeys` (ex.: `AutoKeybdLight`, `AutoKeybdLightEx`, `KeybdLightLevel`, `HidKeybdLightLevel`, `PriorKeybdLightLevel`, `KeybdBatteryAutoLight`, `TurnOffKeybdLight*`) e arquivos de Aura/AC; usar busca textual (bloco 5.5) por `static|breathe|strobe|cycle|effect|speed|brightness|color|RGB|Aura|kbd` nos configs copiados.
- **Saída:** `rgb\efeitos-e-defaults.json` (ou `.txt`) com chave/arquivo, valor bruto, faixa aparente, default; `rgb\resumo.txt`.
- **Prioridade:** essencial.
- **Conferência:** cada efeito citado tem ao menos um caminho/valor que o comprova, ou é marcado “não encontrado”; brilho/velocidade têm faixa/default documentados.
- **NÃO fazer:** alterar iluminação para “ver o valor”; deduzir valores sem registrar ausência; copiar binários do Aura.

#### RGB-03 — Estado atual e persistência (AC/Aura/AsusOptimization)
- **Dado necessário:** estado atual salvo (efeito, cor, brilho, tempo/velocidade), onde o AC grava suas preferências e se há arquivos `LocalState`/JSON/INI/XML/registro.
- **Onde/como:** exportar `HKLM\...\AsusOptimization` e `ASUS Keyboard Hotkeys`; copiar configs/estado de `%LOCALAPPDATA%\Packages\B9ECED6F.ArmouryCrate_*\LocalState` com nome relacionado a Aura/RGB/Keyboard (bloco 5.4); listar chaves `HKCU\Software\ASUS` (bloco 5.3) e exportar as relacionadas a Aura/Keyboard/AC.
- **Saída:** `rgb\estado-atual.json`, `registry\...`, `files\...LocalState...`.
- **Prioridade:** essencial.
- **Conferência:** valores atuais vêm de arquivo/chave datada, sem ter alterado nada; se só existir estado padrão, registrar isso.
- **NÃO fazer:** modificar o registro (`reg add`/`Set-ItemProperty`), clicar em “Aplicar”/“Repor predef.”.

#### RGB-04 — Estado de energia do teclado (boot/awake/sleep/shutdown)
- **Dado necessário:** flags que ligam/desligam a iluminação em boot, acordado, suspensão e desligamento; tempo de desligamento automático; relação com bateria/AC.
- **Onde/como:** arquivos/chaves de Aura e `ASUS Keyboard Hotkeys`; procurar por `boot|awake|sleep|shutdown|off|timeout|TurnOffKeybdLight|AutoKeybdLight|BatteryAutoLight` nos configs e exports (bloco 5.5). Se existir, exportar também `HKCU\Software\ASUS\...` relacionado.
- **Saída:** `rgb\estado-energia.json`/`.txt` com nome, valor e origem; `rgb\resumo.txt`.
- **Prioridade:** essencial.
- **Conferência:** quatro estados (boot/awake/sleep/shutdown) respondidos ou explicitamente “não encontrado”; nenhum valor inventado.
- **NÃO fazer:** mudar brilho do teclado, suspender/desligar o notebook para testar, alterar plano de energia.

#### RGB-05 — Mecanismo de aplicação e limites (sem binários)
- **Dado necessário:** qual serviço/plugin/arquivo aplica a iluminação, versões e nomes de componentes, se há WMI/ACPI/HID envolvido (apenas evidências de configuração/metadados).
- **Onde/como:** nomes/versões/hash (sem copiar) dos arquivos de `C:\Program Files\ASUS\Armoury Crate Service\AuraPlugin` e DriverStore `asussci2*\ASUSOptimization` (bloco 5.6); metadados WMI ASUS (bloco 5.7); listar serviços ASUS (`Get-Service | Where-Object {$_.DisplayName -match 'ASUS|Armoury|Aura'}`) e salvar em `rgb\servicos.txt`.
- **Saída:** `rgb\mecanismo.txt`, `inventory\componentes-ASUS-hashes.csv`, `system\wmi-asus-metadata.json`.
- **Prioridade:** desejável.
- **Conferência:** nenhum binário foi copiado; existe lista de serviço/arquivo/versão/hash e hipótese de mecanismo com evidência.
- **NÃO fazer:** executar `AsusSplendid.exe`/serviços/instaladores, chamar métodos WMI, copiar DLLs/EXEs.

### 4.2 Modo Manual / perfis / Throttle (PL1/PL2, GPU, curvas, SYS)

#### MAN-01 — Tabelas e defaults dos perfis (Quiet/Balanced/Performance/Turbo/Manual, AC/DC)
- **Dado necessário:** tabelas/arquivos que definem cada perfil e o modo manual no Windows, incluindo defaults de PL1, PL2, Dynamic Boost, Thermal Target, offsets de GPU, curvas de ventoinha, modo de energia SYS e associação AC/DC.
- **Onde/como:** exportar `HKLM\SOFTWARE\ASUS\Armoury Crate Service\ThrottlePlugin` e `...\SystemFeature` (bloco 5.3); copiar/atualizar `C:\ProgramData\ASUS\ARMOURY CRATE Config\Data\` e `...\Manual\` (bloco 5.2); procurar arquivos em `C:\ProgramData\ASUS\ASUS System Control Interface\AsusOptimization\` e `%LOCALAPPDATA%\Packages\B9ECED6F.ArmouryCrate_*\LocalState\` com nomes `throttle|manual|profile|power|fan|mode|tgp|pl1|pl2|ac|dc` (blocos 5.4/5.5).
- **Saída:** `manual\tabelas-defaults.txt` (ou JSON) com arquivo/chave/valor; `files\...`; `registry\hklm-ACService-ThrottlePlugin.reg`.
- **Prioridade:** essencial.
- **Conferência:** PL1/PL2 e limites de GPU vêm de arquivo/chave (ou constam como “não presente”); comparar hash dos arquivos de `ARMOURY CRATE Config` com os já extraídos.
- **NÃO fazer:** clicar em “Editar modo manual”/“Aplicar”, alterar PL/curvas/offsets, rodar `powercfg /set*`.

#### MAN-02 — Estado atual dos perfis e seleção AC/DC
- **Dado necessário:** perfil selecionado atualmente, perfis associados a AC e bateria, flags `EnabledModes`/`DisplayModes`/`SelectedMode`/`IsLocked`, `ThrottleModeOnAC`/`ThrottleModeOnDC`/`ThrottlePower`, modo manual ativo/uso de manual.
- **Onde/como:** exportar `HKLM\SOFTWARE\ASUS\Armoury Crate Service\ThrottlePlugin\External`, `...\ThrottlePlugin\ROG ATKStatus`, `...\Armoury Crate Service\SystemFeature`, `HKLM\SOFTWARE\ASUS\ASUS System Control Interface\AsusOptimization` (bloco 5.3). Complementar com configs de `LocalState`/`AsusOptimization` relativos a throttle/profile (bloco 5.4).
- **Saída:** `manual\estado-atual.json` + `registry\...` + `files\...`.
- **Prioridade:** essencial.
- **Conferência:** valores hexadecimais/decimais e origem anotados; data/hora; nada alterado.
- **NÃO fazer:** trocar perfil no AC/Windows, apertar Fn+F5, alterar plano de energia, suspender para testar.

#### MAN-03 — Limites, faixas e curvas de ventoinha do modo Manual
- **Dado necessário:** valores mín/máx/passo/default de PL1/PL2, Base/Memory Clock Offset, Dynamic Boost, Thermal Target, 8 pontos da curva de ventoinha CPU/GPU (%, °C) por perfil e por AC/DC, opções de SYS (ex.: “Melhor desempenho”).
- **Onde/como:** `ARMOURY CRATE Config\Manual\ThrottlePlugin.*ManualConfig.bin` e `Data\ThrottleGear_FX507VV.xml`, `AC_Config.PowerMode.*.enc`, `AC_Config.TGP.*.enc` (já extraídos; conferir hashes e copiar versão live), arquivos de `AsusOptimization`/`LocalState` de fan/throttle/manual (blocos 5.2/5.4/5.5), chaves de fan/throttle (bloco 5.3). Anotar se algum arquivo for binário/criptografado apenas com nome/tamanho/hash (não copiar executáveis; configs pequenas podem ser copiadas).
- **Saída:** `manual\limites-curvas.txt`/`.json`, `fan\tabelas-curvas.txt`, `files\...`, `inventory\hashes-config-AC.csv`.
- **Prioridade:** essencial (para paridade de dados; implementação Linux decide depois).
- **Conferência:** cada curva tem número de pontos, eixos e perfil/fonte; se houver binário criptografado, documentar que é `.enc`/`.bin` e o hash.
- **NÃO fazer:** aplicar manualmente, editar XML/config, chamar métodos ACPI/WMI de escrita, copiar executáveis.

#### MAN-04 — Mecanismo de aplicação e valores efetivos de perfis
- **Dado necessário:** como AC/AsusOptimization aplicam perfis (serviço/arquivo/ACPI/WMI), nomes de métodos apenas como metadados, e se há valores efetivos legíveis em arquivo/registro (ex.: último perfil aplicado).
- **Onde/como:** bloco 5.6 (versões/hash de `AsusOptimization`/serviços), bloco 5.7 (metadados WMI ASUS), configs/estado de `AsusOptimization`; `Get-Service`/`Get-Process` apenas nomes/versões dos serviços ASUS.
- **Saída:** `manual\mecanismo.txt`, `system\wmi-asus-metadata.json`, `system\servicos-ASUS.txt`.
- **Prioridade:** desejável.
- **Conferência:** evidências sem binários copiados; se não houver dados legíveis, registrar ausência.
- **NÃO fazer:** invocar métodos WMI/ACPI, executar ferramentas ASUS, alterar perfis.

### 4.3 Configuração do sistema (núcleos, teclas, touchpad, MS Assistant, sincronização de energia)

#### CFG-01 — Núcleos de CPU P-Core/E-Core
- **Dado necessário:** mecanismo/valores/limites da configuração de núcleos P-Core/E-Core (ex.: P-Core 6 / E-Core 4), chaves/arquivos responsáveis e valores atuais/default.
- **Onde/como:** buscar em configs copiados (`AsusOptimization`, `Armoury Crate Service`, `LocalState`) por `P-?Core|E-?Core|CoreConfig|CPU.?Core|NumberOfCores|ActiveCores|Processor` (bloco 5.5); exportar `HKLM\SOFTWARE\ASUS\Armoury Crate Service\SystemFeature`, `...\AsusOptimization` e `HKLM\SYSTEM\CurrentControlSet\Control\Power\PowerSettings\54533251-82be-4824-96c1-47b60b740d00` (subchave de gerenciamento de processador); incluir metadados WMI ASUS (bloco 5.7) e leitura da topologia atual (`Get-CimInstance Win32_Processor | Select-Object Name,NumberOfCores,NumberOfLogicalProcessors` e `Get-CimInstance Win32_ComputerSystem | Select-Object NumberOfProcessors,NumberOfLogicalProcessors`) em `system\cpu-topologia.txt`.
- **Saída:** `system\cpu-cores.txt`/`.json`, `registry\...`, `system\wmi-asus-metadata.json`.
- **Prioridade:** essencial.
- **Conferência:** faixas/limites e valores atuais documentados com origem; não confundir topologia de hardware com configuração do AC.
- **NÃO fazer:** desligar/religar núcleos, usar `bcdedit /set`, mexer em `msconfig`, alterar plano de energia.

#### CFG-02 — Tecla Windows e Tecla AC (atalho)
- **Dado necessário:** como “Tecla Windows” e “Tecla AC” são configuradas (função/comportamento, estado atual, default) e onde ficam arquivos/chaves.
- **Onde/como:** exportar `HKLM\SOFTWARE\ASUS\ASUS System Control Interface\AsusOptimization` e `...\ASUS Keyboard Hotkeys`; copiar configs de `C:\Program Files (x86)\ASUS\ASUS Keyboard Hotkeys` (ou pasta equivalente encontrada em Program Files/ProgramData) filtrando `.ini/.json/.xml/.cfg/.conf/.txt`; exportar `HKLM\SYSTEM\CurrentControlSet\Control\Keyboard Layout` (Scancode Map, se existir). Buscar por `WinKey|WindowsKey|ACKey|Hotkey|MyASUSKey|Scancode|Keyboard` nos arquivos/chaves.
- **Saída:** `system\teclas-windows-ac.txt`, `files\...`, `registry\hklm-AsusOptimization.reg` e `hklm-Keyboard-Layout.reg`.
- **Prioridade:** essencial.
- **Conferência:** identifica a chave/arquivo de cada tecla e valores/defaults; se ausente, anotar explicitamente.
- **NÃO fazer:** trocar função das teclas, pressionar combinações para testar, editar Scancode Map/registro.

#### CFG-03 — Touch Pad
- **Dado necessário:** configuração do touchpad (liga/desliga, estado atual/default, bloqueio durante digitação, gestos) e onde o AC/AsusOptimization/Windows guardam.
- **Onde/como:** exportar `HKLM\SOFTWARE\ASUS\Armoury Crate Service\SystemFeature` (ex.: `TouchPadStatus`), `HKLM\...\AsusOptimization`; exportar `HKCU\Software\Microsoft\Windows\CurrentVersion\PrecisionTouchPad`; buscar `TouchPad|Touchpad|PrecisionTouchPad|Tapping|Gestures` em configs/registro (blocos 5.3/5.5); ler `Get-CimInstance Win32_PointingDevice` (nome/status, sem serial) para `system\touchpad-dispositivo.txt`.
- **Saída:** `system\touchpad.txt`, `registry\hklm-ACService-SystemFeature.reg`, `registry\hkcu-PrecisionTouchPad.reg`.
- **Prioridade:** essencial.
- **Conferência:** valores atuais e chaves documentados; não confundir “habilitado no Windows” com “tecla de bloqueio do AC”.
- **NÃO fazer:** desativar touchpad, alterar configurações de precisão/gestos.

#### CFG-04 — Assistente de Suspensão Moderno (Modern Standby Assistant)
- **Dado necessário:** estado (ligado/desligado), tempos/limites/timeouts, textos de configuração e chaves/arquivos que o AC/AsusOptimization usa.
- **Onde/como:** exportar `HKLM\SOFTWARE\ASUS\Armoury Crate Service\SystemFeature` (`EnableMSAssistant` etc.) e `...\AsusOptimization`; buscar em configs/registro `MSAssistant|ModernStandby|Modern Sleep|S0|Lid|Sleep|Hibernate` (blocos 5.3/5.5); registrar `powercfg /a` e `powercfg /query SCHEME_CURRENT SUB_SLEEP` (bloco 5.8).
- **Saída:** `system\ms-assistant.txt`, `power\powercfg-a.txt`, `power\powercfg-query-sleep.txt`, `registry\...`.
- **Prioridade:** essencial.
- **Conferência:** estado e timeouts com origem; se só existir o flag no registro, registrar que os demais vêm do Windows/plano de energia.
- **NÃO fazer:** ativar/desativar o assistente, suspender, alterar `powercfg`/registro, fechar a tampa.

#### CFG-05 — Sincronização do modo de energia (perfil → plano de energia)
- **Dado necessário:** mapeamento dos perfis do AC (`Silencioso/Equilibrado/Desempenho/Turbo/Manual/Windows`) para planos de energia do Windows e “Modo de energia” (ex.: Melhor desempenho/Melhor eficiência); plano ativo atual e GUIDs.
- **Onde/como:** `powercfg /list`, `/getactivescheme`, `/query` (bloco 5.8); exportar `HKLM\SYSTEM\CurrentControlSet\Control\Power\User\PowerSchemes` e `HKLM\SYSTEM\CurrentControlSet\Control\Power`; conferir/copy dos `.pwcfg` em `C:\ProgramData\ASUS\ARMOURY CRATE Config\Data\` (já extraídos, comparar hash) e configs `PowerMode`/`PowerScheme` do AC/AsusOptimization (blocos 5.2/5.4). Opcional: `powercfg /export` de cada GUID para `power\schemes\` (não altera o sistema).
- **Saída:** `system\sincronizacao-energia.txt`, `power\powercfg-list.txt`, `power\powercfg-query-all.txt`, `power\powercfg-active-scheme.txt`, `registry\hklm-PowerSchemes.reg`, `files\...`.
- **Prioridade:** essencial.
- **Conferência:** tabela perfil → plano/GUID/modo de energia com evidência; plano ativo registrado.
- **NÃO fazer:** `powercfg /setactive`, alterar plano/esquema, mudar modo de energia.

### 4.4 Taxa de atualização no modo Eco (60 Hz)

#### ECO-REFRESH-01 — Regra Eco = 60 Hz vs outros = máxima
- **Dado necessário:** arquivos/chaves/valores que indiquem a regra “modo Eco = 60 Hz, outros modos = taxa máxima”, incluindo nomes internos dos modos do painel e o valor `AutoRefreshRate` (observado em `ASUS Keyboard Hotkeys`).
- **Onde/como:** exportar `HKLM\...\AsusOptimization\ASUS Keyboard Hotkeys` (comparar `AutoRefreshRate`, `AutoRefreshRate*`); buscar `Refresh|RefreshRate|60Hz|60 Hz|Hz|Panel|Eco|Optimized|Ultimate|MUX` em configs de `AsusOptimization`, `ARMOURY CRATE Config`, `LocalState` e chaves `ASUS` (blocos 5.3/5.5).
- **Saída:** `eco-refresh\regra-eco-60hz.json`/`.txt` com arquivo/chave, valor, interpretação; `eco-refresh\resumo.txt`.
- **Prioridade:** essencial.
- **Conferência:** pelo menos uma evidência direta por valor/modo; se a regra vier do serviço e não houver arquivo legível, registrar isso claramente (não inventar).
- **NÃO fazer:** trocar modo GPU/MUX/Eco, mudar resolução/refresh no Windows, entrar em modo Eco para “ver”.

#### ECO-REFRESH-02 — Modos/IDs do painel e configuração atual do Windows
- **Dado necessário:** resolução/taxa atuais, taxas suportadas do painel e IDs/entradas de modo do Windows para o display interno.
- **Onde/como:** bloco 5.9 (`Win32_VideoController`, `WmiMonitorListedSupportedSourceModes`); exportar `HKLM\SYSTEM\CurrentControlSet\Control\GraphicsDrivers\Configuration` e `...\Connectivity`; opcional `pnputil /enum-devices /class Display` (somente saída texto). EDID bruto já existe em `data/edid/`; não precisa recapturar.
- **Saída:** `eco-refresh\display-atual.json`, `eco-refresh\monitor-source-modes.json`, `registry\hklm-GraphicsDrivers-*.reg`, `eco-refresh\pnputil-display.txt`.
- **Prioridade:** essencial.
- **Conferência:** resolução/taxa atual e lista de modos suportados presentes; IDs/valores do registro salvos.
- **NÃO fazer:** alterar resolução, taxa de atualização, escala, HDR, Night Light ou drivers.

#### ECO-REFRESH-03 — Como o AC aplica a mudança de taxa
- **Dado necessário:** evidência de configuração/serviço/arquivo que liga o modo Eco à taxa de 60 Hz e como restaura a máxima ao sair (sem executar).
- **Onde/como:** configs de `ARMOURY CRATE Config\Data\` (ex.: `FX507VV_*PowerScheme.pwcfg`), `AsusOptimization`, `GPUMode`/`SystemFeature`/`PowerMode` e `LocalState`; buscar `refresh|panel|eco|60|display|video` nos arquivos/chaves copiados (bloco 5.5); registrar valores relevantes de `powercfg /query SCHEME_CURRENT SUB_VIDEO` (bloco 5.8).
- **Saída:** `eco-refresh\aplicacao.txt`, `power\powercfg-query-video.txt`.
- **Prioridade:** desejável.
- **Conferência:** hipótese ligada a arquivo/chave/valor; ausência documentada.
- **NÃO fazer:** alterar planos de energia, modo GPU ou taxa de atualização.

### 4.5 Bateria / Eco / Battery Health Charging

#### BAT-01 — Battery Health Charging: valor atual, faixas e defaults
- **Dado necessário:** valor atual e limites/opções de carga saudável (ex.: 60/80/100 ou 100%), default, estado “Eco/Otimizado”, e confirmação do `Customization.ini`.
- **Onde/como:** copiar **arquivo completo** `C:\ProgramData\ASUS\ASUS System Control Interface\AsusOptimization\Customization.ini` (e demais `.ini/.json/.xml/.cfg` dessa pasta) para `files\...`; exportar `HKLM\SOFTWARE\ASUS\ASUS System Control Interface\AsusOptimization` e subchaves (buscar `BatteryHealth|BatteryCare|Charge|Charging|Battery`); buscar nos configs de `AsusOptimization`, `MyASUS` e `LocalState` por `BatteryHealthCharging|BatteryCare|charging|chargeLimit|80|100` (blocos 5.2/5.4/5.5).
- **Saída:** `battery\battery-health-charging.txt`, `files\ProgramData-ASUS-ASUS-System-Control-Interface\...Customization.ini`, `registry\hklm-AsusOptimization.reg`.
- **Prioridade:** essencial.
- **Conferência:** seção `[BatteryHealthCharging]` transcrita (chave/valor) e opções/faixas documentadas; `value=100` confirmado ou corrigido.
- **NÃO fazer:** alterar limite de carga, clicar no MyASUS/AC, remover carregador para testar.

#### BAT-02 — Políticas de bateria/Eco/MyASUS/Otimizado
- **Dado necessário:** arquivos/registro/valores que definem Economia de bateria, modo Eco no boot, Otimizado, aviso de bateria e políticas do Armoury Crate/MyASUS/AsusOptimization.
- **Onde/como:** copiar configs pequenos de `C:\ProgramData\ASUS\ASUS System Control Interface\AsusOptimization\`, `C:\ProgramData\ASUS\MyASUS\` (se existir; **não copiar contas/login/dados pessoais**; se arquivo contiver conta, anotar e copiar apenas a seção relevante), `C:\ProgramData\ASUS\ARMOURY CRATE Config\` e `LocalState` com nomes `battery|charge|eco|power|batterycare|optimized` (blocos 5.2/5.4/5.5); exportar chaves ASUS relacionadas (bloco 5.3).
- **Saída:** `battery\politicas-eco.txt`/`.json`, `files\...`, `registry\...`.
- **Prioridade:** essencial.
- **Conferência:** cada política com arquivo/chave/valor; dados privados de conta ausentes e anotados no README.
- **NÃO fazer:** mudar modo Eco/carregamento/plano, abrir MyASUS e clicar, copiar pasta de usuário/contas inteira.

#### BAT-03 — Estado atual da bateria (leitura, sem dados sensíveis)
- **Dado necessário:** percentual, status (carregando/descarregando/AC), tensão de projeto e capacidades (para contexto das políticas).
- **Onde/como:** bloco 5.10 (seleciona só campos seguros; não serial, não histórico, não `powercfg /batteryreport`). Opcional: `powercfg /query SCHEME_CURRENT SUB_BATTERY` (bloco 5.8).
- **Saída:** `battery\estado-bateria.json`, `power\powercfg-query-battery.txt`.
- **Prioridade:** desejável.
- **Conferência:** somente campos permitidos; sem número de série/identificador pessoal; sem relatório de uso.
- **NÃO fazer:** gerar `batteryreport` com histórico/serial, descarregar/carregar a bateria, alterar política.

#### BAT-04 — Configurações de energia/bateria do Windows relacionadas
- **Dado necessário:** opções de bateria do Windows que interagem com o modo Eco (economia de bateria, ação ao fechar tampa, suspensão, brilho adaptativo), em `powercfg`.
- **Onde/como:** bloco 5.8 (`/query SCHEME_CURRENT SUB_BATTERY`, `/query SCHEME_CURRENT SUB_SLEEP`, `/query` completo); exportar `HKLM\SYSTEM\CurrentControlSet\Control\Power` (bloco 5.3).
- **Saída:** `power\powercfg-query-battery.txt`, `power\powercfg-query-sleep.txt`, `registry\hklm-Control-Power.reg`.
- **Prioridade:** desejável.
- **Conferência:** valores de bateria/suspensão presentes com GUID/nome; nada alterado.
- **NÃO fazer:** `powercfg /set*`, alterar ação da tampa/botão, ativar/desativar hibernação.

### 4.6 Ventoinhas e curvas por perfil

#### FAN-01 — Tabelas/limites/curvas de ventoinha (arquivos e registro)
- **Dado necessário:** curvas e tabelas de ventoinha CPU/GPU (8 pontos, %/°C) por perfil e por AC/DC, limites (mín/máx/RPM/%/0–255), `AC_Config.FanAcoustic.FX507VV.cfg`, `ThrottleGear_FX507VV.xml`, manual configs.
- **Onde/como:** conferir/copy dos arquivos live em `C:\ProgramData\ASUS\ARMOURY CRATE Config\Data\` e `Manual\` (comparar hashes com `armoury-crate/programdata-config`); copiar configs de `AsusOptimization`/`LocalState` com `fan|thermal|curve|acoustic|throttle`; exportar `HKLM\SOFTWARE\ASUS\Armoury Crate Service\FanControlPlugin`, `...\ThrottlePlugin` e chaves `ASUS` com `Fan` (blocos 5.2/5.3/5.5).
- **Saída:** `fan\tabelas-e-curvas.txt` (ou JSON), `files\...`, `registry\...`.
- **Prioridade:** essencial.
- **Conferência:** tabela/curva por perfil/fonte com origem e hash; se algum arquivo for binário/criptografado, registrar nome/hash/sem cópia de executável.
- **NÃO fazer:** alterar curvas/perfis, rodar `asusctl` no Windows, copiar binários.

#### FAN-02 — Estado atual das ventoinhas por perfil
- **Dado necessário:** estado atual persistido (curva ativa, perfil, valores atuais 0–255/%/RPM, limite máximo de RPM/ação de resfriamento) e se existe telemetria/registro de estado legível.
- **Onde/como:** exports/chaves do FAN-01; configs `LocalState`/`AsusOptimization` de `fan|throttle|monitor`; se houver, `HKLM\SOFTWARE\ASUS\Armoury Crate Service\FanControlPlugin` (pode estar vazio em repouso) e `MonitorPlugin` (apenas configs, não logs). Buscar `FanCurve|FanMode|FanSpeed|RPM|Acoustic` nos arquivos/chaves copiados (bloco 5.5).
- **Saída:** `fan\estado-atual.txt`, `fan\resumo.txt`.
- **Prioridade:** essencial.
- **Conferência:** estado atual com caminho/valor/data; se não houver valor persistido, registrar “não presente” e listar onde foi procurado.
- **NÃO fazer:** mudar perfil/curva, acionar testes de ventoinha, abrir Monitor de Recursos para “zerar” algo.

#### FAN-03 — Defaults por perfil (Quiet/Balanced/Performance/Turbo/Manual; AC e DC)
- **Dado necessário:** valores padrão de cada perfil, incluindo limites e curva, para comparar com o backend Linux (asusd/asus-armoury).
- **Onde/como:** `ThrottleGear_FX507VV.xml`, `AC_Config.FanAcoustic.FX507VV.cfg`, `AC_Config.PowerMode.FX507VV.enc`, `ThrottlePlugin.*ManualConfig.bin`, `InitialSetting.ini` (já extraídos; conferir versão live/hash) + configs/estado atuais coletados em FAN-01/02.
- **Saída:** `fan\defaults-por-perfil.json`/`.txt` com perfil, fonte, curva/limites, origem.
- **Prioridade:** essencial.
- **Conferência:** todos os perfis existentes no Windows cobertos ou marcados “não definido neste arquivo”; sem valores inventados.
- **NÃO fazer:** aplicar perfis, alterar XML/registro, copiar executáveis.

#### FAN-04 — Mecanismo de leitura/controle (metadados)
- **Dado necessário:** serviços/arquivos/versões e classes WMI/ACPI envolvidas em ventoinha (apenas metadados; não copiar binário).
- **Onde/como:** bloco 5.6 (versões/hash), bloco 5.7 (metadados WMI; não invocar métodos), `Get-Service`/`Get-Process` ASUS; arquivos de configuração de fan.
- **Saída:** `fan\mecanismo.txt`, `system\wmi-asus-metadata.json`.
- **Prioridade:** desejável.
- **Conferência:** hipótese com evidência de arquivo/serviço/registro; nenhum binário copiado.
- **NÃO fazer:** chamar métodos WMI/ACPI, executar serviços/ferramentas ASUS, alterar curvas.

### 4.7 GPU / MUX / Otimizado

#### GPU-01 — Configurações dos modos Standard/Ultimate/Eco/Otimizado
- **Dado necessário:** arquivos/chaves/valores que descrevem os quatro modos do AC, regras do Otimizado (AC/bateria/por app), nomes internos e defaults, política de energia/AC associada.
- **Onde/como:** exportar `HKLM\SOFTWARE\ASUS\Armoury Crate Service\GPUMode`, `...\SystemFeature`, `...\Config`, `...\ThrottlePlugin` (bloco 5.3); copiar configs de `C:\ProgramData\ASUS\ARMOURY CRATE Config\Data\` (`AC_Config.PowerMode.*`, `AC_Config.TGP.*`, `*.pwcfg`) e `LocalState`/`AsusOptimization` com `gpu|mux|eco|optimized|power|dds|dgpu` (blocos 5.2/5.4/5.5). Exportar `HKLM\SYSTEM\CurrentControlSet\Control\GraphicsDrivers\Configuration` e `...\Connectivity` (bloco 5.3) se útil.
- **Saída:** `gpu\modos-e-regras.txt`/`.json`, `files\...`, `registry\...`.
- **Prioridade:** essencial.
- **Conferência:** cada modo com evidência (arquivo/chave/valor) e regra do Otimizado documentada ou marcada “não legível”.
- **NÃO fazer:** clicar nos tiles de GPU/MUX, alterar modo GPU/biOS, rodar `nvidia-smi` de escrita, instalar/desinstalar driver.

#### GPU-02 — Estado atual e defaults de GPU/MUX
- **Dado necessário:** modo GPU atual (se legível em arquivo/registro), `ShowToast`, `DGPUVender`, flags de MUX/Eco/Otimizado, notificações e valores padrão.
- **Onde/como:** exports `GPUMode`/`SystemFeature`; configs `LocalState`/`ARMOURY CRATE Config`; registry NVIDIA/Intel já existentes não precisam ser repetidos (mas valores ASUS atuais sim). Salvar `Get-CimInstance Win32_VideoController | Select-Object Name,DriverVersion,Status,CurrentHorizontalResolution,CurrentVerticalResolution,CurrentRefreshRate` em `gpu\video-atual.json` (leitura).
- **Saída:** `gpu\estado-atual.json`, `gpu\video-atual.json`, `registry\...`.
- **Prioridade:** essencial.
- **Conferência:** valores atuais com origem/data; se modo GPU não estiver legível sem acionar serviço, registrar “não coletado”.
- **NÃO fazer:** trocar GPU/MUX/Eco, desativar dGPU, alterar BIOS, rodar ferramentas que acordem a dGPU.

#### GPU-03 — Notificações de processos GPU e “parar tudo/economizar”
- **Dado necessário:** chave/valor do checkbox de notificações pop-up sobre processos GPU e “poupar energia quando não usar monitor externo”, textos/config de processos.
- **Onde/como:** exportar `HKLM\SOFTWARE\ASUS\Armoury Crate Service\GPUMode` (`ShowToast` etc.) e `...\SystemFeature`; buscar em `LocalState`/configs `ShowToast|Notify|Notification|Process|ExternalDisplay|DGPU|PowerSaving` (blocos 5.3/5.5).
- **Saída:** `gpu\notificacoes-processos.txt`, `registry\...`, `files\...`.
- **Prioridade:** essencial.
- **Conferência:** chave/valor de notificação e política de monitor externo/localizados; se só houver default, anotar.
- **NÃO fazer:** clicar em “Parar tudo”, Atualizar processos, ou alterar checkbox/notificações.

#### GPU-04 — Preferências de GPU por aplicativo do Windows (opcional, privacidade)
- **Dado necessário:** se existir regra do AC/Otimizado baseada em apps e preferências de GPU por app do Windows (`UserGpuPreferences`), apenas para entender a política (não é para reproduzir lista de apps pessoais).
- **Onde/como:** se existir, exportar `HKLM\SOFTWARE\Microsoft\DirectX\UserGpuPreferences` **apenas se** você revisar e anonimizar nomes de caminhos de usuário/apps pessoais; caso contrário, salvar apenas contagem de entradas e valores `GpuPreference=` sem caminhos completos em `gpu\preferencias-apps-resumo.txt`. Chaves NVIDIA/DDS já existem em `data/nvidia/` e `data/registry/acpi-NVDA0820.reg`; não repetir.
- **Saída:** `gpu\preferencias-apps-resumo.txt` (ou `.reg` sanitizado).
- **Prioridade:** desejável.
- **Conferência:** nenhum caminho pessoal não anonimizado; resumo indica se a política é por app ou global.
- **NÃO fazer:** alterar preferências gráficas, instalar apps, copiar lista bruta de programas pessoais.

### 4.8 Energia / Suspensão / Modern Standby

#### PWR-01 — Saídas essenciais do `powercfg` (leitura)
- **Dado necessário:** estados de suspensão/hibernação disponíveis, esquemas de energia, configurações atuais completas, modo ativo e dispositivos de wake.
- **Onde/como:** bloco 5.8 — `/a`, `/list`, `/getactivescheme`, `/query`, `/query SCHEME_CURRENT`, subchaves `SUB_VIDEO`, `SUB_BATTERY`, `SUB_PROCESSOR`, `SUB_SLEEP`, `/devicequery wake_armed`, `/devicequery wake_programmable`.
- **Saída:** `power\powercfg-a.txt`, `powercfg-list.txt`, `powercfg-active-scheme.txt`, `powercfg-query-all.txt`, `powercfg-query-current.txt`, `powercfg-query-{video,battery,processor,sleep}.txt`, `powercfg-wake-armed.txt`, `powercfg-wake-programmable.txt`.
- **Prioridade:** essencial.
- **Conferência:** todos os arquivos presentes e não vazios; plano ativo e estados de suspensão legíveis.
- **NÃO fazer:** usar `powercfg /setactive`, `/change`, `/hibernate`, `/set*` ou qualquer comando mutante; não alterar plano de energia.

#### PWR-02 — Registro de energia do Windows/Modern Standby/hibernação
- **Dado necessário:** chaves do Windows que controlam Modern Standby/S0, hibernação, Fast Startup, ações de tampa/botão e políticas de energia.
- **Onde/como:** bloco 5.3 — exportar `HKLM\SYSTEM\CurrentControlSet\Control\Power`, `HKLM\SYSTEM\CurrentControlSet\Control\Power\User\PowerSchemes`, `HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Power`, `HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Power`.
- **Saída:** `registry\hklm-Control-Power.reg`, `hklm-PowerSchemes.reg`, `hklm-SessionManager-Power.reg`, `hklm-MS-Power.reg`; resumo em `power\registro-energia.txt`.
- **Prioridade:** essencial.
- **Conferência:** arquivos `.reg` exportados com sucesso; nenhuma escrita no registro; tamanho razoável (sem logs).
- **NÃO fazer:** editar/importar `.reg`, alterar `PlatformAoAcOverride`/`CsEnabled`/hibernação.

#### PWR-03 — Sleepstudy/requests resumidos (opcional; privacidade)
- **Dado necessário:** se houver, resumo de bloqueadores/uso de Modern Standby e pedidos de energia que expliquem o comportamento do Windows. **Não é essencial** e não deve expor dados pessoais.
- **Onde/como:** bloco 5.8 (opcional). Executar `powercfg /sleepstudy /output ...` e `powercfg /requests`; **revisar** o HTML/txt e salvar apenas um resumo manual em `power\sleepstudy-resumo.txt` com linhas de estado/tempos/componentes ASUS, removendo nomes de apps pessoais e caminhos de usuário; se não der para sanear, **não incluir** o bruto e registrar no README.
- **Saída:** `power\sleepstudy-resumo.txt` (opcional).
- **Prioridade:** desejável.
- **Conferência:** nenhum caminho/nome pessoal no resumo; bruto não vai para o zip se tiver dados privados.
- **NÃO fazer:** anexar `sleepstudy.html` ou `powercfg-requests.txt` bruto sem revisão; alterar energia/suspensão.

#### PWR-04 — Configurações ASUS de suspensão/economia/Modern Standby
- **Dado necessário:** timeouts/flags ASUS relacionados a suspensão, tampa, economia, Assistant e notificações; arquivos/chaves onde ficam.
- **Onde/como:** configs/chaves já coletados em `AsusOptimization`, `SystemFeature` (`EnableMSAssistant`), `LocalState`/`ARMOURY CRATE Config`, arquivos `*.pwcfg` (hash); busca textual por `Sleep|Hibernate|Lid|Modern|Assistant|Standby|Eco|Battery|Timeout` nos configs copiados (bloco 5.5; sem logs grandes).
- **Saída:** `power\asus-suspensao-economia.txt`/`.json`, `files\...`, `registry\...`.
- **Prioridade:** essencial.
- **Conferência:** valores ASUS e do Windows separados por origem; ausências anotadas.
- **NÃO fazer:** alterar planos, log de suspensão, registro, tampa ou botão de energia.

### 4.9 Sistema/infraestrutura da coleta

#### SYS-01 — Cabeçalho/versões atuais e serviços ASUS
- **Dado necessário:** confirmar data, máquina, BIOS, Windows, Armoury Crate/serviço e serviços/arquivos ASUS atuais (para correlacionar com `system-info.json` de 27/12).
- **Onde/como:** bloco 5.1 (cabeçalho), bloco 5.6 (serviços/componentes com versão/hash, sem copiar binários).
- **Saída:** `inventory\cabecalho.txt`, `inventory\componentes-ASUS-hashes.csv`, `system\servicos-ASUS.txt`.
- **Prioridade:** desejável.
- **Conferência:** dados atuais presentes e coerentes com o cabeçalho; nenhum binário copiado.
- **NÃO fazer:** atualizar Windows/AC/drivers, instalar pacotes, coletar dxdiag/nvidia-smi/ACPI/EDID de novo.

#### SYS-02 — Metadados WMI ASUS (sem invocar métodos)
- **Dado necessário:** nomes de classes, propriedades e métodos ASUS WMI disponíveis (`root\wmi`, `root\cimv2`), apenas para mapear o mecanismo; não executar métodos.
- **Onde/como:** bloco 5.7 (`Get-CimClass`). Salvar também nomes de classes do namespace `root\wmi` que contenham `ASUS|ATK|Fan|Battery|Thermal` (somente metadados).
- **Saída:** `system\wmi-asus-metadata.json`.
- **Prioridade:** desejável.
- **Conferência:** JSON com nomes de métodos/propriedades; nenhuma chamada a `Invoke-CimMethod`/`AsIO3`/ACPI.
- **NÃO fazer:** invocar métodos WMI/ACPI (`wmimb`/`AsIO3`), ler memória/EC, copiar DLLs.

#### INV-01 — Manifesto, README e zip
- **Dado necessário:** entrega íntegra e conferível.
- **Onde/como:** escrever `README.txt` (modelo abaixo), rodar bloco 5.11 (manifest.json com SHA-256 de todos os arquivos), zip (bloco 5.12) e calcular SHA-256 do zip.
- **Saída:** `fase2\README.txt`, `fase2\manifest.json`, `asus-tuf-fase2-AAAAMMDD-HHMM.zip` + hash do zip.
- **Prioridade:** essencial.
- **Conferência:** `manifest.json` lista todos os arquivos exceto ele mesmo; sha256 do zip registrado; README informa obtidos/não obtidos; nenhuma árvore sensível (Redemption/UserCenter/contas/logs pessoais) no zip.
- **NÃO fazer:** zipar pasta sem revisar privacidade; editar arquivos do repositório Linux; incluir binários/assets.

#### INV-02 — Revisão de privacidade e sanitização final
- **Dado necessário:** garantir que nenhum dado pessoal/sensível ou binário entrou no pacote.
- **Onde/como:** antes de zipar, listar arquivos do `fase2\` (README/manifest) e revisar: (a) nenhum `.reg` de `Redemption`/`UserCenter`/conta/token; (b) configs de `MyASUS`/`LocalState` sem login/conta/e-mail/serial; (c) sem logs pessoais/sleepstudy bruto; (d) sem `.exe/.dll/.sys/.winmd`/imagens; (e) caminhos de usuário anonimizados nos resumos. Registrar decisões no README.
- **Saída:** `inventory\revisao-privacidade.txt` + `README.txt`.
- **Prioridade:** essencial.
- **Conferência:** revisão assinada/data e nenhum item proibido no manifest.
- **NÃO fazer:** “corrigir” o sistema; apagar dados do Windows; incluir arquivos fora de `fase2\`.

---

## 5. Comandos prontos (Windows PowerShell 5.1 / CMD)

> Executar os blocos em sequência em um PowerShell **normal** (sem necessidade de admin para a maior parte; se alguma pasta der “Acesso negado”, pule e anote no README — não force permissões nem altere ACLs). Todos os comandos abaixo são de leitura/exportação para `fase2\`.

### 5.1 Preparação e cabeçalho

```powershell
$ErrorActionPreference = 'Continue'
$base = 'C:\Users\turie\Downloads\asus-tuf-mux\data\windows\fase2'
foreach ($d in 'rgb','manual','system','eco-refresh','battery','fan','gpu','power','inventory','registry','files') {
  New-Item -ItemType Directory -Force -Path (Join-Path $base $d) | Out-Null
}
$stamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'
$os = Get-CimInstance Win32_OperatingSystem | Select-Object Caption,Version,BuildNumber,OSArchitecture
$cs = Get-CimInstance Win32_ComputerSystem | Select-Object Manufacturer,Model,NumberOfLogicalProcessors
$bios = Get-CimInstance Win32_BIOS | Select-Object SMBIOSBIOSVersion,ReleaseDate
$ac = Get-AppxPackage -Name 'B9ECED6F.ArmouryCrate' | Select-Object Name,Version,PackageFullName
@"
Coleta Fase 2 — TUF Control (dados Windows)
Data: $stamp
Máquina: $($cs.Manufacturer) $($cs.Model)
BIOS: $($bios.SMBIOSBIOSVersion) ($($bios.ReleaseDate))
Windows: $($os.Caption) $($os.Version) build $($os.BuildNumber) $($os.OSArchitecture)
Armoury Crate: $($ac.Name) $($ac.Version) [$($ac.PackageFullName)]
"@ | Set-Content -Encoding UTF8 (Join-Path $base 'inventory\cabecalho.txt')
```

### 5.2 Copiar árvores de configuração pequenas (sem binários)

```powershell
$exts = @('.ini','.json','.xml','.cfg','.conf','.ron','.txt','.yaml','.yml','.log')
function Copy-ConfigTree([string]$root, [string]$destName) {
  if (-not (Test-Path -LiteralPath $root)) { return }
  $dest = Join-Path $base (Join-Path 'files' $destName)
  Get-ChildItem -LiteralPath $root -Recurse -File -ErrorAction SilentlyContinue |
    Where-Object {
      $ext = $_.Extension.ToLower()
      $allowed = ($exts -contains $ext) -and (($ext -ne '.log') -or ($_.Length -le 262144 -and $_.Name -match 'config|setting|aura|kbd|keyboard|fan|throttle|gpu|battery|power|hotkey|touchpad|msassistant|refresh'))
      $allowed -and $_.Length -le 2097152 -and
      ($_.FullName -notmatch '\\(Assets|assets|Img|img|Images|images|Cache|cache|Logs|logs|NodeModules|node_modules)\\')
    } | ForEach-Object {
      $rel = $_.FullName.Substring($root.Length).TrimStart('\')
      $out = Join-Path $dest $rel
      New-Item -ItemType Directory -Force -Path (Split-Path -LiteralPath $out) | Out-Null
      Copy-Item -LiteralPath $_.FullName -Destination $out -Force
    }
}
Copy-ConfigTree 'C:\ProgramData\ASUS\ASUS System Control Interface' 'ProgramData-ASUS-ASUS-System-Control-Interface'
Copy-ConfigTree 'C:\ProgramData\ASUS\ARMOURY CRATE Config' 'ProgramData-ASUS-ARMOURY-CRATE-Config-live'
Copy-ConfigTree 'C:\ProgramData\ASUS\MyASUS' 'ProgramData-ASUS-MyASUS'
Copy-ConfigTree 'C:\ProgramData\ASUS\AuraPlugin' 'ProgramData-ASUS-AuraPlugin'
Copy-ConfigTree 'C:\ProgramData\ASUS\ASUS Keyboard Hotkeys' 'ProgramData-ASUS-ASUS-Keyboard-Hotkeys'
Copy-ConfigTree 'C:\Program Files\ASUS\Armoury Crate Service' 'ProgramFiles-ASUS-Armoury-Crate-Service'
Copy-ConfigTree 'C:\Program Files (x86)\ASUS\ASUS Keyboard Hotkeys' 'ProgramFilesX86-ASUS-ASUS-Keyboard-Hotkeys'
Copy-ConfigTree 'C:\Program Files (x86)\ASUS\ArmouryDevice' 'ProgramFilesX86-ASUS-ArmouryDevice'
Get-ChildItem 'C:\Windows\System32\DriverStore\FileRepository' -Directory -Filter 'asussci2*' -ErrorAction SilentlyContinue | ForEach-Object {
  Copy-ConfigTree (Join-Path $_.FullName 'ASUSOptimization') ('DriverStore-' + $_.Name + '-ASUSOptimization')
}
# Inventário de pastas ASUS (só nomes) para não perder caminhos não previstos
Get-ChildItem 'C:\ProgramData\ASUS','C:\Program Files\ASUS','C:\Program Files (x86)\ASUS' -Directory -ErrorAction SilentlyContinue |
  Select-Object FullName | Sort-Object FullName | Export-Csv -NoTypeInformation -Encoding UTF8 (Join-Path $base 'inventory\pastas-ASUS.csv')
```

### 5.3 Exportar chaves de registro específicas (sem árvores sensíveis)

```powershell
$regDir = Join-Path $base 'registry'
$explicit = [ordered]@{
  'HKLM\SOFTWARE\ASUS\AacNBDTHal'                                      = 'hklm-AacNBDTHal.reg'
  'HKLM\SOFTWARE\ASUS\AuraPlugin'                                       = 'hklm-AuraPlugin.reg'
  'HKLM\SOFTWARE\ASUS\AURA Plugin Socket Server'                        = 'hklm-AURA-Plugin-Socket-Server.reg'
  'HKLM\SOFTWARE\ASUS\AsRogAuraServiceSDK'                              = 'hklm-AsRogAuraServiceSDK.reg'
  'HKLM\SOFTWARE\ASUS\ASUS System Control Interface\AsusOptimization'   = 'hklm-AsusOptimization.reg'
  'HKLM\SOFTWARE\ASUS\Armoury Crate Service\Config'                     = 'hklm-ACService-Config.reg'
  'HKLM\SOFTWARE\ASUS\Armoury Crate Service\FanControlPlugin'           = 'hklm-ACService-FanControlPlugin.reg'
  'HKLM\SOFTWARE\ASUS\Armoury Crate Service\GPUMode'                    = 'hklm-ACService-GPUMode.reg'
  'HKLM\SOFTWARE\ASUS\Armoury Crate Service\MonitorPlugin'              = 'hklm-ACService-MonitorPlugin.reg'
  'HKLM\SOFTWARE\ASUS\Armoury Crate Service\SystemFeature'              = 'hklm-ACService-SystemFeature.reg'
  'HKLM\SOFTWARE\ASUS\Armoury Crate Service\ThrottlePlugin'             = 'hklm-ACService-ThrottlePlugin.reg'
  'HKLM\SYSTEM\CurrentControlSet\Control\Power'                         = 'hklm-Control-Power.reg'
  'HKLM\SYSTEM\CurrentControlSet\Control\Power\User\PowerSchemes'       = 'hklm-PowerSchemes.reg'
  'HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Power'         = 'hklm-SessionManager-Power.reg'
  'HKLM\SYSTEM\CurrentControlSet\Control\Keyboard Layout'               = 'hklm-Keyboard-Layout.reg'
  'HKLM\SYSTEM\CurrentControlSet\Control\GraphicsDrivers\Configuration' = 'hklm-GraphicsDrivers-Configuration.reg'
  'HKLM\SYSTEM\CurrentControlSet\Control\GraphicsDrivers\Connectivity'  = 'hklm-GraphicsDrivers-Connectivity.reg'
  'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Power'                = 'hklm-MS-Power.reg'
  'HKCU\Software\Microsoft\Windows\CurrentVersion\PrecisionTouchPad'    = 'hkcu-PrecisionTouchPad.reg'
}
foreach ($k in $explicit.Keys) {
  & reg.exe export $k (Join-Path $regDir $explicit[$k]) /y 2>$null | Out-Null
}
# Listar (sem exportar) todas as subchaves ASUS para descoberta
foreach ($root in 'HKLM:\SOFTWARE\ASUS','HKLM:\SOFTWARE\WOW6432Node\ASUS','HKCU:\Software\ASUS') {
  if (Test-Path $root) {
    $tag = ($root -replace '[:\\]','-').Trim('-')
    Get-ChildItem $root -Recurse -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Name |
      Set-Content -Encoding UTF8 (Join-Path $base "inventory\chaves-$tag.txt")
  }
}
# HKCU\Software\ASUS e WOW6432Node: exportar somente chaves com valores e nomes seguros (sem conta/token)
$safePattern = 'Aura|AacNBDTHal|Keyboard|Hotkey|Fan|Throttle|GPUMode|SystemFeature|AsusOptimization|PowerMode|Battery|Eco|Mux|Modern|MSAssistant|Refresh|Splendid|TouchPad|Denoise'
$blockPattern = 'Redemption|UserCenter|Account|Login|Token|Survey|Feedback|UpdateHistory|CycleReport|ProductKey|Auth'
foreach ($root in 'HKCU:\Software\ASUS','HKLM:\SOFTWARE\WOW6432Node\ASUS') {
  if (-not (Test-Path $root)) { continue }
  Get-ChildItem $root -Recurse -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -match $safePattern -and $_.Name -notmatch $blockPattern -and $_.ValueCount -gt 0 } |
    ForEach-Object {
      $regPath = $_.Name.Replace('HKEY_CURRENT_USER','HKCU').Replace('HKEY_LOCAL_MACHINE','HKLM')
      $safe = ($regPath -replace '[\\/:*?"<>| ]','_')
      if ($safe.Length -gt 140) { $safe = $safe.Substring($safe.Length - 140) }
      & reg.exe export $regPath (Join-Path $regDir ($safe + '.reg')) /y 2>$null | Out-Null
    }
}
```

### 5.4 Copiar configs/estado de LocalState/AppData (filtrado por palavra-chave)

```powershell
function Copy-KeywordConfigs([string]$root, [string]$destName) {
  if (-not (Test-Path -LiteralPath $root)) { return }
  $dest = Join-Path $base (Join-Path 'files' $destName)
  $kw = 'aura|rgb|kbd|keyboard|kblight|light|fan|throttle|manual|eco|battery|charge|gpu|mux|hotkey|touchpad|msassistant|modern|refresh|splendid|power'
  Get-ChildItem -LiteralPath $root -Recurse -File -ErrorAction SilentlyContinue |
    Where-Object {
      $_.Length -le 1048576 -and
      @('.ini','.json','.xml','.cfg','.conf','.ron','.txt') -contains $_.Extension.ToLower() -and
      $_.Name -match $kw -and
      ($_.FullName -notmatch '\\(Assets|assets|Img|img|Images|images|Cache|cache|Logs|logs)\\')
    } | ForEach-Object {
      $rel = $_.FullName.Substring($root.Length).TrimStart('\')
      $out = Join-Path $dest $rel
      New-Item -ItemType Directory -Force -Path (Split-Path -LiteralPath $out) | Out-Null
      Copy-Item -LiteralPath $_.FullName -Destination $out -Force
    }
}
Get-ChildItem "$env:LOCALAPPDATA\Packages" -Directory -Filter 'B9ECED6F.ArmouryCrate*' -ErrorAction SilentlyContinue | ForEach-Object {
  $pkg = $_.Name
  Copy-KeywordConfigs (Join-Path $_.FullName 'LocalState') ("LocalState-" + $pkg)
  Copy-KeywordConfigs (Join-Path $_.FullName 'Settings')   ("Settings-" + $pkg)
}
Copy-KeywordConfigs (Join-Path $env:LOCALAPPDATA 'ASUS') 'LocalAppData-ASUS'
Copy-KeywordConfigs (Join-Path $env:APPDATA 'ASUS')      'RoamingAppData-ASUS'
```

### 5.5 Listar/buscar arquivos de configuração ASUS por palavra-chave

```powershell
$kw = 'Aura|RGB|Kbd|Keyboard|Light|Fan|Throttle|Manual|Eco|Battery|Charge|GPU|Mux|Hotkey|TouchPad|MSAssistant|ModernStandby|Refresh|Splendid'
$roots = 'C:\ProgramData\ASUS','C:\Program Files\ASUS','C:\Program Files (x86)\ASUS'
Get-ChildItem $roots -Recurse -File -ErrorAction SilentlyContinue |
  Where-Object {
    $_.Length -le 2097152 -and
    @('.ini','.json','.xml','.cfg','.conf','.ron','.txt','.yaml','.yml') -contains $_.Extension.ToLower() -and
    ($_.Name -match $kw -or $_.DirectoryName -match $kw)
  } | Select-Object FullName,Length,LastWriteTime | Sort-Object FullName |
  Export-Csv -NoTypeInformation -Encoding UTF8 (Join-Path $base 'inventory\arquivos-config-ASUS-por-palavra-chave.csv')
# Busca textual somente nos arquivos já copiados (não altera nada)
Get-ChildItem (Join-Path $base 'files') -Recurse -File -ErrorAction SilentlyContinue |
  Where-Object { @('.ini','.json','.xml','.cfg','.conf','.ron','.txt') -contains $_.Extension.ToLower() } |
  Select-String -Pattern 'Aura|RGB|Kbd|Keyboard|FanCurve|PL1|PL2|Dynamic Boost|Thermal|BatteryHealth|BatteryCare|Eco|RefreshRate|60Hz|MSAssistant|TouchPad|Hotkey|GPUMode|MUX|Optimized' -ErrorAction SilentlyContinue |
  Select-Object Path,LineNumber,Line | Export-Csv -NoTypeInformation -Encoding UTF8 (Join-Path $base 'inventory\ocorrencias-config-ASUS.csv')
```

### 5.6 Serviços/componentes ASUS: nomes, versões e hashes (NÃO copiar binários)

```powershell
$csv = Join-Path $base 'inventory\componentes-ASUS-hashes.csv'
$rows = @()
$rows += Get-Service -ErrorAction SilentlyContinue | Where-Object { $_.Name -match 'Asus|ATK|Aura|Armoury|MyASUS' -or $_.DisplayName -match 'ASUS|Armoury|Aura|MyASUS' } |
  Select-Object @{n='Tipo';e={'Servico'}}, @{n='Caminho';e={$_.Name}}, @{n='Nome';e={$_.DisplayName}}, @{n='Status';e={$_.Status}}, @{n='Versao';e={'-'}}, @{n='SHA256';e={'-'}}
$binRoots = @('C:\Program Files\ASUS\Armoury Crate Service','C:\Program Files (x86)\ASUS\ASUS Keyboard Hotkeys')
$binRoots += (Get-ChildItem 'C:\Windows\System32\DriverStore\FileRepository' -Directory -Filter 'asussci2*' -ErrorAction SilentlyContinue | ForEach-Object { Join-Path $_.FullName 'ASUSOptimization' })
foreach ($r in ($binRoots | Where-Object { Test-Path -LiteralPath $_ })) {
  Get-ChildItem -LiteralPath $r -Recurse -File -Include *.exe,*.dll -ErrorAction SilentlyContinue | ForEach-Object {
    $rows += [pscustomobject]@{
      Tipo = 'Binario'; Caminho = $_.FullName; Nome = $_.Name; Status = '-'
      Versao = $_.VersionInfo.FileVersion; SHA256 = (Get-FileHash -Algorithm SHA256 -LiteralPath $_.FullName).Hash.ToLower()
    }
  }
}
$rows | Export-Csv -NoTypeInformation -Encoding UTF8 $csv
Get-Service -ErrorAction SilentlyContinue | Where-Object { $_.Name -match 'Asus|ATK|Aura|Armoury|MyASUS' -or $_.DisplayName -match 'ASUS|Armoury|Aura|MyASUS' } |
  Format-Table -AutoSize Name,DisplayName,Status,StartType | Out-File -Encoding utf8 (Join-Path $base 'system\servicos-ASUS.txt')
```

### 5.7 Metadados WMI ASUS (somente listar classes/propriedades/métodos; NÃO invocar)

```powershell
$out = @()
foreach ($ns in 'root\wmi','root\cimv2') {
  Get-CimClass -Namespace $ns -ClassName '*ASUS*' -ErrorAction SilentlyContinue | ForEach-Object {
    $out += [pscustomobject]@{
      Namespace  = $ns
      Class      = $_.CimClassName
      Properties = @($_.CimClassProperties | ForEach-Object { $_.Name })
      Methods    = @($_.CimClassMethods  | ForEach-Object { $_.Name })
    }
  }
}
$out | ConvertTo-Json -Depth 6 | Set-Content -Encoding UTF8 (Join-Path $base 'system\wmi-asus-metadata.json')
# Apenas nomes de classes relacionadas a ventoinha/bateria/térmico em root\wmi
Get-CimClass -Namespace 'root\wmi' -ClassName '*Fan*' -ErrorAction SilentlyContinue | Select-Object CimClassName |
  Out-File -Encoding utf8 (Join-Path $base 'system\wmi-classes-fan.txt')
```

### 5.8 `powercfg` (somente consultas)

```powershell
$pwr = Join-Path $base 'power'
& powercfg.exe /a 2>$null | Out-File -Encoding oem (Join-Path $pwr 'powercfg-a.txt')
& powercfg.exe /list 2>$null | Out-File -Encoding oem (Join-Path $pwr 'powercfg-list.txt')
& powercfg.exe /getactivescheme 2>$null | Out-File -Encoding oem (Join-Path $pwr 'powercfg-active-scheme.txt')
& powercfg.exe /query 2>$null | Out-File -Encoding oem (Join-Path $pwr 'powercfg-query-all.txt')
& powercfg.exe /query SCHEME_CURRENT 2>$null | Out-File -Encoding oem (Join-Path $pwr 'powercfg-query-current.txt')
& powercfg.exe /query SCHEME_CURRENT SUB_VIDEO 2>$null | Out-File -Encoding oem (Join-Path $pwr 'powercfg-query-video.txt')
& powercfg.exe /query SCHEME_CURRENT SUB_BATTERY 2>$null | Out-File -Encoding oem (Join-Path $pwr 'powercfg-query-battery.txt')
& powercfg.exe /query SCHEME_CURRENT SUB_PROCESSOR 2>$null | Out-File -Encoding oem (Join-Path $pwr 'powercfg-query-processor.txt')
& powercfg.exe /query SCHEME_CURRENT SUB_SLEEP 2>$null | Out-File -Encoding oem (Join-Path $pwr 'powercfg-query-sleep.txt')
& powercfg.exe /devicequery wake_armed 2>$null | Out-File -Encoding oem (Join-Path $pwr 'powercfg-wake-armed.txt')
& powercfg.exe /devicequery wake_programmable 2>$null | Out-File -Encoding oem (Join-Path $pwr 'powercfg-wake-programmable.txt')
# Opcional (PWR-03): revisar antes de incluir; não zipar bruto com dados pessoais
& powercfg.exe /requests 2>$null | Out-File -Encoding oem (Join-Path $pwr 'powercfg-requests-revisar.txt')
# & powercfg.exe /sleepstudy /output (Join-Path $pwr 'sleepstudy-revisar.html')
```

### 5.9 Display / taxa de atualização (leitura)

```powershell
Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue |
  Select-Object Name,DriverVersion,Status,CurrentHorizontalResolution,CurrentVerticalResolution,CurrentRefreshRate,VideoModeDescription |
  ConvertTo-Json -Depth 4 | Set-Content -Encoding UTF8 (Join-Path $base 'eco-refresh\display-atual.json')
Get-CimInstance -Namespace root\wmi -ClassName WmiMonitorListedSupportedSourceModes -ErrorAction SilentlyContinue |
  ForEach-Object {
    [pscustomobject]@{
      InstanceName = $_.InstanceName
      Modes = @($_.MonitorSourceModes | ForEach-Object {
        '{0}x{1}@{2}Hz' -f $_.HorizontalActivePixels, $_.VerticalActivePixels, ($_.VerticalRefreshRateNumerator / $_.VerticalRefreshRateDenominator)
      })
    }
  } | ConvertTo-Json -Depth 5 | Set-Content -Encoding UTF8 (Join-Path $base 'eco-refresh\monitor-source-modes.json')
& pnputil.exe /enum-devices /class Display 2>$null | Out-File -Encoding oem (Join-Path $base 'eco-refresh\pnputil-display.txt')
```

### 5.10 Bateria / CPU / touchpad (campos seguros; sem serial)

```powershell
Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue |
  Select-Object Name,DeviceID,BatteryStatus,EstimatedChargeRemaining,DesignVoltage,Status |
  ConvertTo-Json -Depth 3 | Set-Content -Encoding UTF8 (Join-Path $base 'battery\estado-bateria.json')
foreach ($c in 'BatteryStaticData','BatteryFullChargedCapacity','BatteryCycleCount') {
  Get-CimInstance -Namespace root\wmi -ClassName $c -ErrorAction SilentlyContinue |
    Select-Object * -ExcludeProperty SerialNumber,Serialnumber,InstanceName |
    ConvertTo-Json -Depth 3 | Set-Content -Encoding UTF8 (Join-Path $base ("battery\wmi-$c.json"))
}
Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object Name,NumberOfCores,NumberOfLogicalProcessors |
  Format-List | Out-File -Encoding utf8 (Join-Path $base 'system\cpu-topologia.txt')
Get-CimInstance Win32_PointingDevice -ErrorAction SilentlyContinue | Select-Object Name,Manufacturer,Status,PNPDeviceID |
  Format-List | Out-File -Encoding utf8 (Join-Path $base 'system\touchpad-dispositivo.txt')
```

### 5.11 Gerar `manifest.json` (SHA-256 de todos os arquivos)

```powershell
# Antes: criar/editar $base\README.txt com resumo, data, obtidos/não obtidos e anonimizações
$files = Get-ChildItem -LiteralPath $base -Recurse -File |
  Where-Object { $_.FullName -ne (Join-Path $base 'manifest.json') } | Sort-Object FullName
$entries = foreach ($f in $files) {
  $h = Get-FileHash -Algorithm SHA256 -LiteralPath $f.FullName
  [ordered]@{
    path   = $f.FullName.Substring($base.Length).TrimStart('\').Replace('\','/')
    size   = $f.Length
    sha256 = $h.Hash.ToLowerInvariant()
  }
}
$manifest = [ordered]@{
  generated_at = (Get-Date).ToString('o')
  base         = 'data/windows/fase2/'
  machine      = 'ASUS TUF Gaming F15 FX507VV'
  files        = @($entries)
}
$json = $manifest | ConvertTo-Json -Depth 4
[IO.File]::WriteAllText((Join-Path $base 'manifest.json'), $json, (New-Object Text.UTF8Encoding($false)))
```

### 5.12 Compactar e calcular hash do zip

```powershell
$zip = 'C:\Users\turie\Downloads\asus-tuf-mux\data\windows\asus-tuf-fase2-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.zip'
Compress-Archive -Path (Join-Path $base '*') -DestinationPath $zip -CompressionLevel Optimal
Get-FileHash -Algorithm SHA256 -LiteralPath $zip | Format-List
```

> No Linux: copiar o zip para `/home/turie/Documentos/asus-tuf-mux/data/windows/fase2/`, conferir `sha256sum`, extrair mantendo `README.txt` e `manifest.json` na raiz de `data/windows/fase2/`.

---

## 6. Modelo de `README.txt` no Windows

```
COLETA FASE 2 — TUF CONTROL — ASUS TUF GAMING F15 FX507VV
Data/hora local:
Máquina/BIOS/Windows/Armoury Crate:
Método: somente leitura (PowerShell 5.1/CMD/reg export/powercfg consultas); nada foi alterado/instalado.

O QUE FOI OBTIDO
- RGB: ...
- Manual/Throttle: ...
- Sistema (CPU cores, teclas, touchpad, MS Assistant, sync energia): ...
- Eco/refresh: ...
- Bateria/Eco: ...
- Fan: ...
- GPU/MUX/Otimizado: ...
- Energia/Modern Standby: ...

NÃO OBTIDO / NÃO ENCONTRADO (com motivo)
- ...

PRIVACIDADE / ANONIMIZAÇÃO
- (ex.: caminhos C:\Users\turie substituídos por <USER> nos resumos; nenhum arquivo de conta/token incluído)

LIMITAÇÕES
- (ex.: pasta X deu acesso negado; arquivo Y é binário/criptografado, apenas hash registrado)
```

## 7. Critérios de pronto

- Todos os itens **essenciais** têm arquivo/valor coletado ou registro explícito “não encontrado/não legível” com o local procurado.
- Nenhum arquivo proibido (executável, DLL, driver, asset, imagem, screenshot, árvore de conta/Redemption, log pessoal bruto) no zip.
- `README.txt` e `manifest.json` na raiz de `fase2\`; manifest com SHA-256 de todos os arquivos exceto ele mesmo; zip com SHA-256 anotado na resposta.
- Nada foi alterado no Windows (GPU/MUX, perfis, energia, brilho, iluminação, áudio, registro, BIOS/EC).
