# Especificação de UI — TUF Control inspirado no Armoury Crate 6.7.6.0

> **Base observada:** Armoury Crate 6.7.6.0, pt-BR, ASUS TUF Gaming F15 FX507VV; prints de 2326×1299 px (capturados em ecrã 2560×1440, escala Windows 150%) em 27/12/2026. A referência primária são os 13 screenshots locais listados no fim deste documento. Os valores de cor e dimensão são estimativas visuais dos screenshots, não tokens oficiais da ASUS.
>
> O TUF Control deve adotar a linguagem e alguns padrões de organização vistos nesses prints, não copiar o software, seus logos, imagens, textos proprietários ou integrações Windows. Os prints registram **o que estava visível** nessa instalação; não provam que todos os recursos do Armoury Crate sejam universais ou que as opções observadas tenham sido acionadas. A captura foi somente leitura.

## 0. Decisões de produto e limites da referência

1. **A instalação observada não é o Armoury Crate genérico.** É AC 6.7.6.0 no FX507VV, com recursos ausentes e plug-ins específicos. Esta especificação chama isso de “referência local”.
2. **Não existe página de GameVisual acessível** nessa instalação: o plugin não foi carregado e não há item de menu. Ainda assim, GameVisual permanece no TUF Control porque o Linux tem 9 LUTs reais e padrão.
3. **Não existe página de Bateria/carregamento no Armoury Crate capturado.** A função Battery Health Charging é atribuída a MyASUS/AsusOptimization nessa instalação. A página Bateria do TUF Control é uma função própria do projeto.
4. No print de Iluminação, “BRILHO 33%” controla a **iluminação RGB do teclado TUF**, não o brilho do painel LCD. Não usar esse print como evidência de controle de brilho da tela. O controle de brilho da tela do TUF Control fica em **Tela e brilho**, item secundário da seção Exibição; não fica em Visão geral nem em Bateria.
5. O print de Definições mostra uma aba “Centro de atualizações”, mas o conteúdo dessa aba não está entre as capturas. `pages.md` não registra uma página funcional do Update Center. Portanto, não tratar a aba visível como evidência de uma experiência de atualização examinada. Atualizações de BIOS/EC do TUF Control continuam manuais e fora do atualizador Linux.
6. O TUF Control simplifica controles de risco. O editor manual CPU/GPU/SYS do Armoury Crate é apenas referência visual de outra página, **não** requisito funcional para o TUF Control; expor offsets, TDP e curva manual contraria o escopo para não especialistas.

---

## 1. Análise dos 13 prints originais, tela por tela

Todos os prints compartilham moldura de janela Windows (barra de título nativa “Armoury Crate”, ícone e controles de janela), coluna lateral persistente e área de trabalho à direita. Nos itens 2–8, a área do dispositivo usa título com seta de retorno, “Definições do sistema” e uma faixa de abas internas. Nas páginas de conteúdo, a captura não exibe uma barra global com badges de bateria/perfil/atualizar como a do TUF Control.

### 01 — `01-inicio-dashboard.png`: Início / Dashboard

- **Navegação:** Início ativo na sidebar. No topo da área principal, “Início”; no canto superior direito há três ícones de acesso rápido (registo/produto, promoção/aviso e ligação móvel), não uma linha de pills.
- **Composição:** página ampla em duas zonas assimétricas. À esquerda, imagem renderizada do notebook aberto com arte TUF na tela, nome “ASUS TUF Gaming F15”, CPU `13th Gen Intel(R) Core(TM) i7-13620H`, GPU `NVIDIA GeForce RTX 4060 Laptop GPU GDDR6 @ 8GB 128 bits` e grupo “Dispositivos (0)”. O grupo está vazio e mostra moldura com sinal de mais, “Nenhum dispositivo ligado”, texto explicativo e link ASUS oficial.
- **Telemetria à direita:** quatro painéis sem moldura/card pronunciado em grade 2×2: “CPU”, “GPU”, “Ventoinha”, “Memória”. Cada painel tem marca listrada âmbar ao lado do título e barras lineares horizontais finas, com a medida/rótulo de um lado e valor alinhado à direita.
- **Valores que a captura mostra:** CPU 2223 MHz, 5%, 4800 MT/s, 53 °C, 807 mV. A GPU está em “Poupança de energia” nos campos de frequência/utilização/memória/temperatura/tensão, com Max TGP 140 W. Ventoinhas: CPU 2500 RPM, GPU Fan 2800 RPM, acústica 24,9 dBA. Memória: armazenamento 114,1 / 178,3 GB e RAM 9,3 / 23,6 GB.
- **Rodapé de conteúdo:** “Modo de operação” com opções grandes ilustradas em sequência: Windows®, Silencioso, Desempenho, Turbo (selecionado), Manual (desabilitado no Home); à direita “Editar modo manual”.
- **Estados:** modo selecionado marcado com faixa/fundo âmbar. Valores GPU de economia aparecem como texto, não como zeros falsos. Dispositivos externos têm estado vazio explícito.
- **Implicação:** a home original é um painel funcional com render do produto, monitores e seletor de operação; não é uma grade de seis cards de resumo. O TUF Control deve preservar a hierarquia “notebook + leituras + modo”, reduzindo métricas menos úteis.

### 02 — `02-dispositivos-fx507vv-configuracao-sistema.png`: Definições do sistema / Configuração do sistema

- **Cabeçalho interno:** seta de voltar e título grande “Definições do sistema”; abas horizontais: “Configuração do sistema” (selecionada), “Memória”, “Desempenho da GPU”, “Iluminação”, “Áudio”, “Monitor de recursos”.
- **Primeira faixa:** linha “Configuração de núcleos de CPU”, escolhas P-Core `6` e E-Core `4`, botão “Aplicar” visualmente desativado.
- **Cards largos e angulares:** “Tecla Windows”, “Tecla AC”, “Touch Pad”, “Assistente de Suspensão Moderno” (com descrição) e “Sincronização do modo de energia” (com explicação). Ícones grandes, contorno de cantos chanfrados, base/linha âmbar. Conteúdo ocupa aproximadamente quatro colunas e uma segunda linha.
- **Estado visual:** nenhuma interação foi feita. Botão Aplicar desabilitado sugere que não há alteração pendente, não que toda a função seja indisponível.
- **Implicação:** agrupar controles específicos do dispositivo em uma página “Sistema” é uma correspondência de navegação útil. Não copiar botões CPU/Touch Pad sem suporte Linux real.

### 03 — `03-dispositivos-fx507vv-memoria.png`: aba Memória

- Mantém sidebar e abas internas de Definições do sistema; “Memória” está selecionada.
- Conteúdo principal é um painel expansível “Selecione os processos que deseja desativar enquanto joga.”, botão “Libertar” desabilitado e área preta em formato de tabela.
- A tabela tem a aba “Aplicação(ões)”, botão “Atualizar”, checkbox de seleção global e colunas “Processo”, “CPU”, “Memória”. Não há linhas de processo na captura. Assim, é um **estado vazio de lista de aplicações**, não um gráfico de RAM.
- **Implicação:** se o TUF Control algum dia adicionar lista de processos, deve usar vazio explicativo e não fazer “liberar memória” no escopo presente. Não adicionar esta função sem implementação segura e justificativa.

### 04 — `04-dispositivos-fx507vv-desempenho-gpu.png`: Desempenho da GPU / GPU Mode

- Faixa de abas internas idêntica à tela 02, com “Desempenho da GPU” ativo.
- Título de seção “Modo GPU” e **quatro tiles grandes lado a lado**, de geometria chanfrada:
  - **Ultimate:** uso intensivo/jogos, melhor desempenho e latência, maior uso de energia; ideal ligado à corrente.
  - **Standard:** selecionado, com contorno e fundo âmbar; descrito como predefinição do Windows/MSHybrid (GPU dedicada em aplicativos exigentes e integrada em tarefas comuns).
  - **Modo Eco:** GPU discreta completamente desativada para maior economia, temperaturas menores e menos ruído, com queda de desempenho gráfico.
  - **Otimizado:** muda automaticamente conforme app e fonte; tomada favorece GPU dedicada quando necessário, bateria desativa dGPU.
- Cada tile apresenta ícone grande com linguagem GPU/folha/pessoa, título e texto. Não há CTA de preenchimento vermelho; a seleção é indicada no próprio tile.
- Abaixo há checkbox habilitado para notificações pop-up sobre parar aplicações e poupar energia quando não se usa ecrã externo.
- Painel “Processo” com texto sobre aplicações usando a GPU, botões “Parar tudo” e “Atualizar”, tabela “CPU”/“Memória”; tabela sem itens visíveis.
- **Implicação:** três modos do TUF (Ultimate, Standard, Eco) podem herdar o padrão de tiles grandes, mas o original tem 4º modo “Otimizado”. No TUF, política AC/bateria existe fora do modo do MUX e deve ser apresentada como política separada para não confundir “modo de GPU” com “perfil de desempenho”.

### 05 — `05-dispositivos-fx507vv-iluminacao.png`: Iluminação do teclado

- Aba interna “Iluminação” selecionada. Seção “Efeitos básicos” no topo esquerdo; à direita, botões contornados “Definições” e “Repor predef.”.
- Quatro ícones de efeito grandes em linha: “Estático”, “Intermitente”, “Estroboscópio”, “Ciclo de cor” (selecionado em âmbar).
- Painel lateral direito, borda branca fina e cantos chanfrados, nome do efeito ativo, divisor e slider “Tempo”. Mais abaixo outro divisor e slider “BRILHO” com valor `33%`.
- **Distinção crítica:** esse brilho corresponde ao efeito Aura/teclado, não à tela. O print não mostra GameVisual nem controle de luminosidade LCD.
- **Implicação:** o TUF Control não precisa ter iluminação RGB, mas pode adotar ícone grande de modo/tiles e slider contínuo no hub de Tela e brilho. Manter linguagem rotulada para não confundir brilho de painel e cor GameVisual.

### 06 — `06-dispositivos-fx507vv-audio-1.png`: Áudio (parte superior)

- Aba “Áudio” selecionada. O conteúdo é uma página web embutida (WebView2, componente AC_DenoiseAI); o texto foi obtido do bundle instalado e conferido visualmente.
- Card/painel amplo escuro “Modos de microfone” com toggle **ON** no canto superior direito.
- Seção “Cancelamento de ruído geral” tem três escolhas de rádio dispostas verticalmente, cada qual com ilustração circular e explicação:
  1. “Modo de gravação direcional” — capta som à frente, minimiza traseira, para streaming/jogos.
  2. “Modo estéreo melhorado” — paisagem sonora mais ampla, canais esquerdo/direito.
  3. “Modo de gravação em 360°” — todas as direções, selecionado na captura.
- A seguir, “Cancelamento de ruído de IA para conferências” com ícone de informação e “Modo de apresentador único”; descrição e slider Baixo/Médio/Alto.
- **Implicação:** áudio original é uma lista explicativa, não uma grade de botões de preset. Replicar separação por microfone/saída e descrição, simplificando as escolhas do Easy Effects; não reivindicar AI Noise Canceling ASUS.

### 07 — `07-dispositivos-fx507vv-audio-2.png`: Áudio (parte inferior)

- Continuação rolada da página de áudio. Conclui a seção de conferências com “Modo de apresentador único” e “Modo de vários apresentadores”, ambos com sliders Baixo/Médio/Alto (marcador visual em Médio).
- Seção “Modos de alto-falantes” está **OFF**; todo o bloco abaixo aparece visualmente esmaecido/desativado.
- Opção “Alto-falante com cancelamento de ruído IA”, descrição “Filtra sons não humanos (por exemplo, instrumentos musicais, ruído ambiente, e latidos)” e slider Baixo/Médio/Alto também desabilitado.
- O inventário de áudio registra aviso de que AI noise cancellation pode aumentar consumo da bateria; este aviso é de tooltip/inventário, não um banner visível neste recorte.
- **Implicação:** estado desligado deve desabilitar controles dependentes visualmente e explicar que o toggle principal precisa ser ativado. Para TUF, Easy Effects oferece presets próprios, não aqueles modos ASUS.

### 08 — `08-dispositivos-fx507vv-monitor-recursos.png`: Monitor de recursos

- Aba interna “Monitor de recursos” selecionada.
- Grande gráfico vazio à esquerda, com linhas horizontais e pequeno traço vermelho no rodapé; botões “Gravar” e “Importar” acima. O valor exibido para FPS no painel é `0 FPS`.
- Painel de configuração encaixado à direita, fundo quase preto, borda cinza clara e seta para recolher. “Nível de monitor: Nível 1”, “Efeito de gradiente” ON, “Monitoramento em tempo real” OFF, botão para configurações temporais, período “1 minuto”, campo “local de armazenamento do registo” com caminho Windows e botão “Navegar”.
- **Implicação:** é uma tela de coleta/registro, não o dashboard. Não copiar armazenamento de logs/caminhos de Windows; TUF expõe logs pelo fluxo de Suporte e seus dados técnicos ficam em Avançado.

### 09 — `09-editar-modo-manual-cpu.png`: Editor manual / CPU

- Título “Editar modo manual”, seletor “Manual mode 1” e menu de opções. Banner âmbar informa que perfis manuais se associam à fonte atual (corrente ou bateria); estado presente “Ligado à corrente”.
- Subabas CPU selecionada, GPU, SYS.
- Coluna esquerda: sliders PL1 `115 W`, PL2 `135 W`, com ícones de informação. Coluna direita: gráfico “Fan”, eixo velocidade % e temperatura °C, curva branca de oito pontos; botão “Anular”.
- Rodapé: “Repor predefinições” e “Guardar” desabilitados na captura; “Aplicar” ativo.
- Nada foi aplicado. É um editor avançado e deliberadamente não se transfere para a experiência normal do TUF Control.

### 10 — `10-editar-modo-manual-gpu.png`: Editor manual / GPU

- Mesmo título/banner, selector do perfil e subabas; GPU selecionada.
- Sliders detalhados: Base Clock Offset `50 MHz`, Memory Clock Offset `100 MHz`, Dynamic Boost `25 W`, Thermal Target `87 °C`.
- Gráfico de curva da ventoinha à direita, oito pontos; “Anular”. Botões de rodapé como no print CPU.
- Nada foi aplicado. **Não implementar como tela para usuário comum.** No máximo referências de layout para uma futura área “Avançado” após validação técnica e confirmação específica.

### 11 — `11-editar-modo-manual-sys.png`: Editor manual / SYS

- Mesmo banner sobre fonte de energia, perfil manual e subabas; SYS selecionada.
- Conteúdo bem mais vazio: linha “Modo de energia”, descrição “Otimize o seu dispositivo com base na utilização e no desempenho de energia.” e seletor “Melhor desempenho”.
- Rodapé “Repor predefinições”, “Guardar” desabilitados e “Aplicar”.
- Mostra que a edição manual é dividida em CPU/GPU/SYS, não um único slider. No TUF, expor política de energia como escolhas amigáveis; não replicar editor nem “SYS” cru.

### 12 — `12-biblioteca-funcionalidades.png`: Biblioteca de funcionalidades

- Sidebar seleciona “Biblioteca de funcionalidades”. Título de página grande no topo; botão “Selecione funcionalidades” acima à direita; conteúdo rolável.
- Bloco “Ambiente de demonstração” com descrição promocional e banner de marketing Aura Sync composto por renders/logos ASUS e produtos compatíveis. Tabs/links internos de Iluminação, AniMe Vision e Padrão de fundo.
- Linhas de instalação para “Núcleo do ambiente de demonstração” e “Padrão de fundo Aura”, cada uma com botão “Instalar”; outra seção “Assistente” começa abaixo, também com “Instalar”.
- `pages.md` confirma: Ambiente de demonstração, Assistente e Conteúdos não estão instalados; itens da sidebar correspondentes aparecem esmaecidos/inativos. Nenhum pacote foi instalado.
- **Implicação:** não reproduzir loja/promoção/instalador nem itens falsamente desabilitados no TUF. Mostrar só páginas que funcionam; página sem backend deve informar indisponibilidade, não imitar recurso ASUS.

### 13 — `13-definicoes.png`: Definições

- Página com título “Definições”, sem subtexto. Abas “Definições gerais” (selecionada), “Centro de atualizações”, “Sobre”.
- “Iniciar com” é um seletor da página de destino. “Personalizar tema” é um painel expansível.
- Temas escuros em miniaturas: TUF GAMING (selecionado), ROG, ASUS PRIME, ProArt e Twentieth. Seções “Modo claro” e “Seguir o sistema” aparecem abaixo, parcialmente cortadas pelo scroll.
- Não há conteúdo da aba Centro de atualizações capturado; há apenas o rótulo visível da aba.
- **Implicação:** a área Configurações do TUF pode manter preferências pequenas e o hub Tela e brilho, mas deve usar marca/arte própria e não copiar os cinco temas ou logos.

---

## 2. Tokens visuais extraídos/estimados dos prints originais

### 2.1 Cor

Valores abaixo foram estimados visualmente de imagens exibidas, não obtidos por leitura de tokens do binário. O print possui escala 150%; valores CSS/QML devem ser testados em captura do app na mesma escala e não tratados como pixel-perfect.

| Token | Hex estimado | Evidência/uso no Armoury Crate observado | Uso sugerido no TUF |
|---|---|---|---|
| Fundo da página | `#0B0B0B`–`#101010` | Área principal quase preta | `#0D0E10` |
| Fundo da sidebar | `#171717`–`#1B1B1B` | Mais clara que a página | `#17191D` |
| Painel escuro | `#151515`–`#1A1A1A` | Tiles e painéis em várias telas | `#1B1D21` |
| Campo/área profunda | `#050505`–`#090909` | Listas vazias, gráfico e subpainéis | `#0A0B0D` |
| Linha/divisor | `#444444`–`#5B5B5B` | Separadores e contornos | `#41444A` |
| Texto principal | `#E6E6E6`–`#F2F2F2` | Títulos, valores e rótulos | `#F0F1F2` |
| Texto secundário | `#A4A4A4`–`#B7B7B7` | Descrições e rótulos | `#B6B9BF` |
| Texto desabilitado | `#505050`–`#686868` | Seções não instaladas, OFF | `#737780` |
| Âmbar ASUS UI | `#FFB000`–`#FFB51B` | Barras, modo selecionado, riscos/acentos | `#F2A900` / `#FFB000` |
| Fundo de seleção âmbar | `#241D10`–`#332712` | Tile do modo selecionado | `#292114` |
| Ciano de foco | `#00D7F2`–`#00E5FF` | Retângulo de foco teclado em itens/abas | `#00D8F0`, somente foco |
| Vermelho de gráfico | próximo a `#F21B24` | Traço do monitor de recursos | Não usar como CTA primário padrão |

O original não é simplesmente “preto + vermelho”. Nas telas capturadas a marca visual recorrente é **preto + âmbar/dourado**, linhas listradas âmbar e estados de seleção quentes. Ciano é o contorno de foco visível (acessibilidade/teclado), não a cor normal de seleção. Não confundir os vermelhos de uma linha de gráfico ou arte com cor primária de botão.

### 2.2 Formas, cards e densidade

- Painéis geralmente largos, baixos ou em grade de quatro; preenchimento escuro quase igual ao fundo, sem sombra pronunciada.
- Tiles de GPU e configuração do sistema usam **cantos chanfrados/notch geométrico**, em vez de cards arredondados suaves. Linha/base âmbar separa tile do fundo.
- Contornos finos em cinza claro/branco nos controles e alguns painéis; separadores horizontais longos.
- Sem sombra flutuante evidente. Profundidade é feita por diferença de preto e contorno.
- Densidade alta: a 2326 px de largura, seis abas de dispositivo cabem em uma única faixa; no Dashboard, quatro famílias de sensores ocupam simultaneamente a metade direita.
- Gráfico usa grade cinza discreta, linha clara, pontos quadrados e eixos/rótulos pequenos. Barras do Dashboard são linhas longas finas cinza com preenchimento âmbar.
- Painéis de áudio são áreas grandes, uma opção por linha, com descrição e affordance radio ao lado, em vez de pequenos chips de preset.

### 2.3 Tipografia

- Fonte observada é sem serifa, próxima de uma fonte UI Windows; os screenshots não identificam com segurança a família exata. Não declarar “ASUS font”.
- Em captura 2326×1299 (DPI 150%), título de página aparenta ~32 px da imagem, seção ~20–24, item/descrição ~16–18. Valores são escala da captura e devem ser ajustados para DPI Qt.
- Título branco em peso bold; título de painel/medida de peso regular a semibold; descrição cinza médio; valores claros alinhados ao final de linha.
- O Dashboard usa títulos de métricas grandes (“CPU”, “GPU”, “Ventoinha”, “Memória”), com o nome do dado/value em linha menor. Essa hierarquia é parte importante da referência.
- Em pt-BR, manter grafia do produto (Ultimate, Standard, GameVisual) e traduzir o resto para pt-BR natural; os screenshots têm mistura pt-PT localizada (“Definições”, “ecrã”, “corrente”, “Libertar”), não copiar esses regionalismos.

### 2.4 Ícones, ilustrações e indicadores

- Sidebar: ícones lineares monocromáticos claros (casa, dispositivos, Aura, perfil/ajustes, jogos, configurações); ícone e texto alinhados em uma linha. Itens de recursos não instalados são acinzentados.
- Telas internas: ilustrações em linha branca/cinza com geometria angular, chips GPU, monitor e símbolos simplificados. Seleção de modo usa ícone maior e tint âmbar.
- Início é exceção: render real de laptop TUF com screenshot/arte na tela. Não reutilizar essa imagem. Substituir por ilustração vetorial própria ou contorno simples de notebook sem logo/skin copiada.
- Marcadores de seção são três listras diagonais amarelo-âmbar, repetidas antes do título. TUF Control pode usar um motivo geométrico próprio, por exemplo dois traços oblíquos, sem clonar a assinatura gráfica oficial.
- Checkbox/radio e sliders são de alto contraste, simples e lineares; o thumb branco do slider fica destacado sobre trilho cinza com parte preenchida âmbar.
- Focus ring ciano forte nas capturas 01/02/03/04 etc. Preservar foco de teclado, mas separar claramente o estado de foco transitório da seleção persistente âmbar.

### 2.5 Substitutos originais para Qt/QML

- `Kirigami.Icon`/ícones Breeze para navegação e ação, todos monocromáticos; usar o mesmo conjunto e peso em toda a app.
- Criar uma ilustração de notebook original com `Canvas`/SVG próprio em 2–3 traços; nada de logo TUF na tela do notebook nem screenshot de marketing.
- Para MUX, diagrama próprio de tela → Intel/RTX em linha fina; para gráficos, Canvas com grade discreta e linha; para GameVisual, previews genéricos licenciados ou ilustração original modulada pela LUT.
- Usar `Shape`/SVG próprio para chanfro em ModeTile, evitar todos os cards arredondados com raio 8 se a meta é proximidade visual ao original. Manter raio pequeno (2–5 px) e chanfro leve no canto superior direito/inferior, sem excesso decorativo.
- Não incorporar logos, screenshots, renders, ícones GPU da ASUS, arte Aura, marca Dolby ou supostas certificações AI. Identificar Easy Effects e presets reais pelo nome correto.

---

## 3. Estrutura global recomendada

### 3.1 Janela e navegação

```text
┌─────────────────────────────────────────────────────────────────────────────┐
│ [ícone próprio] TUF Control                                  ─  □  ×       │
├───────────────────┬─────────────────────────────────────────────────────────┤
│ ☰                 │ Visão geral / nome da tela                               │
│ Início            │                                                         │
│ Notebook ▾        │ (em tela de notebook: breadcrumb ← FX507VV / título)     │
│  GPU e MUX        │ ─── abas internas quando fizer sentido ───              │
│  Desempenho       │                                                         │
│  Áudio            │ área de conteúdo rolável                                │
│  Bateria          │                                                         │
│ Exibição          │                                                         │
│  Tela e brilho    │                                                         │
│ GameVisual        │                                                         │
│ Sistema           │                                                         │
│ Atualizações      │                                                         │
│ Definições        │                                                         │
│                   │                                                         │
│ ● serviço pronto  │                                                         │
└───────────────────┴─────────────────────────────────────────────────────────┘
```

- Janela própria Qt com min 1120×720; manter sidebar fixa e conteúdo rolável. O print original é 2326×1299 a 150%; dimensionar controles QML por device-independent pixels e testar em 100/150%.
- Referência: sidebar original mede aproximadamente **320 px** dos 2326 px de screenshot (~13,8%); a sidebar atual do TUF mede **232 px** dos 1440 px (~16,1%). A largura física muda com escala, portanto perseguir proporção e respiro, não número bruto. Recomenda-se 230–270 dp na escala normal, com colapso em janela estreita.
- Organização em grupos aproxima a sidebar longa original: “Início”, grupo “Notebook”, grupo secundário “Exibição” e utilidades. Não mostrar seções “Ambiente de demonstração/Assistente/Conteúdos” sem recurso real. Não manter itens cinza que parecem instaláveis mas não funcionam.
- Ações persistentes só as essenciais: atualizar/estado de serviço em área discreta. No original, a sidebar permanece, mas não há cabeçalho universal com bateria/perfil. TUF pode manter um resumo compacto na barra de título do conteúdo, sem badges grandes em todas as telas.
- Página de notebook deve usar navegação contextual semelhante às seis abas horizontais do original: em GPU/Sistema pode haver subabas “Visão geral”, “GPU e MUX”, “Desempenho”, “Áudio”; não forçar subaba se a hierarquia lateral já for suficiente. Em resolução estreita, transformar faixa em scroll horizontal com foco visível.
- Ativo no original: faixa vertical âmbar à esquerda e preenchimento preto/âmbar discreto; foco: contorno ciano fino. No TUF, item selecionado deve usar fundo pouco elevado + rail âmbar (não vermelho) e foco separado em ciano acessível.
- Rodapé da sidebar pode mostrar serviço conectado/desconectado com texto e ponto, padrão já útil do TUF atual. Não mostrar relógio de último refresh ali; data/hora de leitura pertence aos sensores.

### 3.2 Cabeçalho e área de conteúdo

- Em Home, título “Visão geral” e subtítulo curto; sem fileira de chips de status repetidos.
- Em telas do dispositivo, breadcrumb/retorno “FX507VV” + título de página, tabs internas finas abaixo (como original). Manter a altura do título entre 44–56 dp; evitar cabeçalho fixo de 74 dp em todas as páginas se isso reduzir área útil.
- Conteúdo usa grid largo e espaços amplos, mas não exagerar em cards. O Armoury Crate dá muita área a telemetria e painéis pretos; TUF simplifica para tarefas frequentes.
- Seções podem ser painéis com linha de seção e um detalhe âmbar. Usar agrupamento visual semelhante às abas do dispositivo, não coleção de cartões cada um com borda grossa colorida.
- Toast para resultado de ação funciona melhor que a faixa fixa atual: feedback temporário na base/direita; erro persistente apenas quando o backend está indisponível.

### 3.3 Mapa de páginas

| Grupo/navegação | Páginas TUF Control | Correspondência com o original |
|---|---|---|
| Início | Visão geral | Home/Dashboard original |
| Notebook / FX507VV | GPU e MUX; Desempenho; Áudio; Bateria; Sistema | Dispositivos > FX507VV > abas “Definições do sistema” |
| Exibição | Tela e brilho; GameVisual | Nova tela secundária; GameVisual não acessível no AC capturado |
| Utilidades | Atualizações; Definições | Definições original; atualizações só aba visível, conteúdo não observado |

GameVisual, Bateria, Tela e brilho e Atualizações são **extensões do TUF Control**, não cópias de páginas visíveis nos 13 prints. Marcar essa distinção na documentação e não inventar equivalência ASUS.

---

## 4. Especificação tela por tela do TUF Control

### 4.1 Visão geral

Objetivo: em uma olhada, saber que máquina é, qual modo/perfil está ativo e se as leituras básicas estão disponíveis. Aproximar a composição original de laptop à esquerda, telemetria organizada à direita e modo na base.

```text
Visão geral
┌───────────────────────────────┐  ┌─────────────────┐ ┌──────────────────┐
│ ilustração vetorial própria   │  │ CPU             │ │ GPU              │
│ ASUS TUF Gaming F15 FX507VV   │  │ uso/temperatura │ │ estado/temperat. │
│ i7-13620H • RTX 4060          │  │ freq opcional   │ │ “em economia”    │
│ [Ver GPU] [Ver desempenho]    │  └─────────────────┘ └──────────────────┘
│ Estado da carga: 85% tomada   │  ┌─────────────────┐ ┌──────────────────┐
└───────────────────────────────┘  │ Ventoinhas      │ │ Memória          │
                                   │ CPU/GPU RPM     │ │ RAM / disco*     │
                                   └─────────────────┘ └──────────────────┘
┌───────────────────────────────────────────────────────────────────────────┐
│ Modo de operação: [Silencioso] [Equilibrado] [Desempenho] [Política auto]│
└───────────────────────────────────────────────────────────────────────────┘
```

- No original, os monitores reais de CPU/GPU/Ventoinha/Memória ocupam a metade direita e mostram valor atual; há leituras de frequência, utilização, memória, temperatura/tensão, RPM/acústica e RAM/armazenamento. O TUF atual substitui quase tudo por cartões resumo e um painel de temperatura.
- Para proximidade sem excesso: uma coluna esquerda de identidade (modelo, CPU/GPU em texto simples e ilustração vetorial própria); direita com 2×2 grupos de monitor. Mostrar somente leituras que o backend entrega com confiabilidade. Memória e armazenamento podem entrar como sublinhas discretas; evitar tensão, acústica ou frequências se não disponíveis.
- Cada leitura: rótulo, valor alinhado à direita, unidade e linha/barra fina. GPU desligada em Standard/Eco deve mostrar “RTX em economia” ou “dados indisponíveis enquanto economiza”, nunca zero.
- Na parte inferior, modo de operação como seletor de tiles horizontais inspirado no rodapé original. TUF oferece Silencioso, Equilibrado, Desempenho (não oferece Turbo/Windows/manual do AC); estado ativo âmbar. “Automático” é política separada, não quarta posição do perfil se seu backend a representa como toggle.
- Expor fonte de energia e bateria como estado sucinto. Não incluir controle de brilho nesta página. Não resumir wake/MUX em quatro pills coloridas.
- Estado vazio: notebook identificado mesmo quando sensores indisponíveis; cada grupo diz “Leitura indisponível” com timestamp, sem tabela vazia ou `—` sem contexto.

### 4.2 GPU e MUX

O AC captura quatro modos, TUF tem três modos de MUX + política do sistema. Use o arranjo visual dos tiles GPU originais, mas troque os pictogramas proprietários por diagramas próprios.

```text
FX507VV / Desempenho da GPU
GPU e MUX                              Painel interno conectado à Intel
┌──────────────────┐ ┌──────────────────┐ ┌────────────────────────┐
│ Ultimate         │ │ Standard         │ │ Eco                    │
│ Tela → RTX       │ │ Tela → Intel     │ │ Tela → Intel; RTX off  │
│ maior desempenho │ │ RTX sob demanda  │ │ maior economia         │
│ [Ativar]         │ │ [EM USO]         │ │ [Ativar Eco]           │
└──────────────────┘ └──────────────────┘ └────────────────────────┘
┌─────────────────────────────────┐ ┌───────────────────────────────────┐
│ Troca ao vivo do painel          │ │ Economia da RTX / Eco ao iniciar   │
│ diagrama Intel ⇄ RTX              │ │ estado atual • [Ativar]             │
│ aviso de tela piscar/suspensão    │ │ requer reinicialização              │
└─────────────────────────────────┘ └───────────────────────────────────┘
```

- Referência AC: tiles “Ultimate”, “Standard”, “Modo Eco”, “Otimizado”. TUF deve usar “Ultimate”, “Standard” e “Eco”; não mostrar “Otimizado” como modo MUX se for uma política Linux independente.
- Descrições curtas pt-BR:
  - Ultimate: “Liga a tela interna diretamente à RTX 4060. Mais desempenho; maior consumo.”
  - Standard: “A tela fica na Intel. A RTX 4060 pode ser usada por jogos e aplicativos.”
  - Eco: “Bloqueia a RTX 4060 para economizar energia. Desempenho gráfico reduzido.”
- Estado atual em âmbar + contorno e rótulo “EM USO”. Estado de GPU e roteamento do painel são conceitos distintos; explicar em duas linhas somente quando diferirem. Nada de `D3cold`, `igpu/dgpu`, `cardwire`.
- Adicionar painel de roteamento Intel ⇄ RTX baseado no desenho esquemático do original; seleção ativa marcada em âmbar, não semáforo vermelho/verde. Não pintar cada tile com uma cor diferente.
- Ultimate ao vivo requer diálogo antes da ação: pode piscar por alguns segundos, salvar trabalho, preferir tomada; não suspender com painel na RTX e retornar ao Standard/reiniciar antes de fechar a tampa. Botões “Cancelar” e “Continuar” claros.
- Eco no boot precisa confirmação separada: “Após reiniciar, a RTX será bloqueada desde a inicialização. Os ajustes poderão ser restaurados ao desativar.” Distinguir “ativado para o próximo boot” de “ativo agora”.
- Se ação impossível, manter tile visível desativado com motivo e passo seguinte. Ex.: “Volte ao Standard para ativar Ultimate”.
- Não replicar lista de processos do print 04 nem botão “Parar tudo”: risco e função não fazem parte do requisito.

### 4.3 Desempenho

Corresponde parcialmente a “Modo de operação” no Início; o modo manual detalhado do original não deve aparecer no uso comum.

```text
Desempenho                    Perfil ativo: Equilibrado
┌────────────────┐ ┌────────────────┐ ┌────────────────┐
│ Silencioso     │ │ Equilibrado    │ │ Desempenho     │
│ menos ruído    │ │ uso diário     │ │ jogos/criação  │
│ [Usar]         │ │ [EM USO]       │ │ [Usar]         │
└────────────────┘ └────────────────┘ └────────────────┘
┌────────────────────────────┐ ┌───────────────────────────────────────────┐
│ Temperatura CPU / GPU      │ │ Ventoinhas CPU / GPU — rotação atual       │
│ valor e barra fina         │ │ Auto; valores RPM se disponíveis           │
└────────────────────────────┘ └───────────────────────────────────────────┘
┌───────────────────────────────────────────────────────────────────────────┐
│ Automação: na tomada Desempenho; na bateria Silencioso + economia RTX     │
│ [Ativar automático] / [Desativar automático]                             │
└───────────────────────────────────────────────────────────────────────────┘
```

- O AC original tem Windows®, Silencioso, Desempenho, Turbo selecionado e Manual desabilitado no dashboard. O TUF usa Silencioso/Equilibrado/Desempenho; não inventar Turbo, Windows®, nem “Manual” que não seja suportado pelo backend.
- No topo: estado ativo e uma descrição simples; tiles grandes. Equilibrado recomendado pode ter selo discreto “RECOMENDADO”; em uso âmbar. Um CTA por tile.
- Temperaturas e ventoinhas abaixo, em painéis lineares com leitura e hora de atualização, lembrando monitores Home originais. Ventoinha sem sensor: “Leituras indisponíveis neste momento”.
- Automação AC/bateria separada de seleção manual e perfil corrente; descrever o comportamento real em frase completa e dizer quando entra em vigor.
- O editor original de modo Manual CPU/GPU/SYS, PL1/PL2, offsets, Dynamic Boost, Thermal Target, curvas e “Aplicar” **não é para implementar no perfil comum**. Se um dia houver ação suportada, deve ser opt-in em Avançado, sob risco explicitado, não neste escopo.

### 4.4 GameVisual (extensão sem página correspondente observada)

O GameVisual está ausente no Armoury Crate capturado, mas o projeto possui 9 LUTs reais + padrão. Manter a página como extensão TUF, sem atribuir seu layout ao original.

```text
GameVisual                           Aparência atual: Padrão
                                      [Restaurar padrão]
Jogos
┌───────────────┐ ┌───────────────┐ ┌───────────────┐
│ Corrida       │ │ Paisagem      │ │ RTS/RPG       │
│ preview LUT   │ │ preview LUT   │ │ preview LUT   │
│ descrição     │ │ descrição     │ │ descrição     │
│ [Aplicar]     │ │ [Aplicar]     │ │ [Aplicar]     │
└───────────────┘ └───────────────┘ └───────────────┘
Filmes e cor: Cinema, Vívido
Proteção ocular: níveis disponíveis
```

- Preservar agrupamento do print atual (Jogos / Filmes e cor / Proteção ocular), que melhora a longa grade 3× de perfis.
- O print atual usa a mesma paisagem genérica em todas as cartas; ideal é que o preview reaja a cada LUT (ver `ColorPreview.qml`) ou use variações originais com diferença visual discernível. Não chamar preview de calibração/colorímetro.
- Mostrar perfil ativo em tile como “EM USO” âmbar; “Aplicar” sem confirmação pois é reversível; “Restaurar padrão” secundário.
- Não mostrar matemática de curva RGB/LUT como controle do utilizador. Curvas só em diagnóstico/Avançado caso suporte necessite.
- Quando LUT não carregar: perfil permanece identificável e opção desabilitada com mensagem; não aplicar preview que pareça efeito real sem ser.

### 4.5 Áudio / Easy Effects (extensão Linux)

O print original de Áudio usa conteúdo WebView2 e controles Realtek/AC_DenoiseAI; inventário local também identifica presets Dolby Balanced/Detailed/Warm. O TUF não deve fingir que Easy Effects implementa DenoiseAI ou o mesmo algoritmo ASUS.

```text
Áudio                                     Efeitos ativos   [Bypass]
┌────────────────────────────────────────┐
│ Alto-falantes — escolha um perfil      │
│ [Dolby Balanced] [Detailed] [Warm] [Sem efeitos]
└────────────────────────────────────────┘
┌────────────────────────────────────────┐
│ Microfone — chamadas/gravações         │
│ [Redução de ruído] [Natural] [Sem efeitos]
└────────────────────────────────────────┘
```

- O visual original sugere cartões longos com opção de rádio, ilustração e explicação ao longo da coluna. Adaptar: saída e entrada em dois blocos, um preset selecionável por grupo, descrição curta abaixo. Evitar lista de presets crua com nomes técnicos.
- Presets de saída existentes podem continuar apresentados como “Dolby Balanced”, “Dolby Detailed”, “Dolby Warm” se estes são realmente os presets carregados pelo TUF; isso descreve o arquivo/perfil local, não uma tela igual ao AC.
- Presets de microfone: “Redução de ruído avançada” (DeepFilterNet), “Redução de ruído natural” (RNNoise), “Sem efeitos”; não alegar “AI” ou cancelamento ASUS.
- Bypass deve ficar ao nível do estado geral Easy Effects. Quando serviço estiver parado, controles de preset desabilitados com frase amigável e ação/indicação para iniciar. Toggle desligado esmaece a área dependente, imitando o feedback visual de `Modos de alto-falantes OFF` no print 07.
- Mostrar “Efeitos ativos/desativados temporariamente” e presets atuais. O print original explica modo e benefício; seguir o padrão e limitar a descrição a uma linha expansível para não aumentar muito a página.
- `audio-inventory.json` identifica Realtek rtkgenf no Windows, mas isso não transfere licenças/recursos para Linux. Não usar as opções “modo apresentador único/vários”, níveis Baixo/Médio/Alto ou claim bateria do ASUS, salvo se forem de fato implementados no Easy Effects.

### 4.6 Bateria (página própria do TUF, não existe no AC observado)

```text
Bateria                         85% • Na tomada / carregando
┌─────────────────────────┐ ┌─────────────────────────────────────────────┐
│ Carga e estado          │ │ Política de energia                          │
│ nível grande            │ │ Manual / Automática                           │
│ na tomada ou bateria    │ │ tomada: Desempenho / bateria: Silencioso     │
└─────────────────────────┘ └─────────────────────────────────────────────┘
┌─────────────────────────┐ ┌─────────────────────────────────────────────┐
│ RTX 4060                │ │ Eco ao iniciar                               │
│ Disponível/economia     │ │ ativado / requer reinício / [Configurar]      │
└─────────────────────────┘ └─────────────────────────────────────────────┘
```

- É página própria do TUF Control. O Armoury Crate observado não tem página de bateria; não usar título “Armoury Battery Health” nem afirmar equivalência com MyASUS.
- Mostrar porcentagem, condição (conectado à tomada/na bateria), carregando/descarregando se detectado. Não mostrar nome bruto `BAT0`.
- Política otimizada manual/aplicar agora e automática precisam estados independentes. Frase real e curta antes do toggle: “Na tomada: Desempenho. Na bateria: Silencioso e economia da RTX 4060.”
- Estado da RTX em termos simples: “Economia máxima ativa”, “RTX disponível” ou “Verificando”.
- Eco no boot usa os mesmos dados/ação de GPU e MUX, sem criar um segundo controle conflitante. Pode haver leitura e link para administrar na página GPU.
- **Sem slider de brilho.** Somente link discreto “Tela e brilho” caso necessário, não controle inline.

### 4.7 Sistema

```text
FX507VV / Sistema
┌──────────────────────────────┐ ┌─────────────────────────────────────────┐
│ Sobre o notebook             │ │ Suspensão e retorno                      │
│ Modelo • BIOS • Linux        │ │ Verificada / Há algo para revisar       │
│ [Copiar resumo]              │ │ [Verificar agora]                        │
└──────────────────────────────┘ └─────────────────────────────────────────┘
┌───────────────────────────────────────────────────────────────────────────┐
│ Manutenção: [Verificação completa] [Abrir logs]                           │
└───────────────────────────────────────────────────────────────────────────┘
▸ Avançado (recolhido)
```

- Aproximar a organização em subabas da página “Definições do sistema”, mas não levar ao TUF a página de “Memória” que libera processos, configuração de P/E cores, tecla Windows, touchpad ou recursos não implementados.
- Mostrar dados básicos somente: modelo, BIOS, Linux/CachyOS e estado de compatibilidade do driver. “Copiar resumo” é dado legível; não inclui caminhos/IDs por padrão.
- Suspensão e retorno: estado resumido, texto objetivo e botão de verificação. Se Ultimate foi usado, manter aviso coerente: voltar painel à Intel ou reiniciar antes de suspender/fechar tampa de acordo com o comportamento validado.
- Verificação completa: progresso e resultado em linguagem normal. Se pedir senha, explicar antes. Erros apresentam “o que foi encontrado” e ação sugerida; JSON não é resultado principal.
- “Avançado” sanfonado e recolhido: `panel_mux`, `cardwire`, valores de energia, serviços `asusd/cardwired`, estado de módulo, logs técnicos e JSON de selftest. Cada dado com copiar opcional; não espalhar nos cards normais.
- Logs abrem o visualizador do sistema ou arquivo por botão, sem imprimir path bruto na tela.

### 4.8 Atualizações (função Linux própria)

```text
Atualizações                           [Verificar agora]
┌───────────────────────────────────────────────────────────────────────────┐
│ Sistema Linux / AUR        Tudo atualizado / N atualizações              │
│ [Ver detalhes]                                                             │
├───────────────────────────────────────────────────────────────────────────┤
│ Aplicativos Flatpak        Tudo atualizado / N atualizações              │
│ [Ver detalhes]                                                             │
└───────────────────────────────────────────────────────────────────────────┘
ℹ BIOS e EC não são atualizados por este painel. Siga procedimento ASUS.
```

- Não há página funcional de atualização demonstrada nos 13 prints (apenas tab “Centro de atualizações” visível em Definições, sem conteúdo capturado). No TUF separar atualizações de pacote Linux/AUR e Flatpak, com fonte e resultado.
- Mostrar contagem, “Ainda não verificado”, “Tudo atualizado”, ou erro com tentar novamente. Detalhes de pacote em lista tipográfica legível, não bloco de saída de terminal por padrão.
- Dizer que a instalação ocorre pelo gerenciador Linux e pode exigir autenticação/reinício. Não expor comando `sudo` como instrução primária.
- BIOS/EC: aviso simples “Não atualizamos BIOS ou EC por aqui. Use o procedimento oficial ASUS em ambiente compatível, com carregador conectado.” Evitar prometer operação Windows disponível no Linux.

### 4.9 Tela e brilho (hub secundário em Exibição)

No original observado, há “Definições de visualização” como item **desativado** da família Assistente, pois o pacote não está instalado; a aba Iluminação mexe no teclado. Nenhum dos prints é um controle de brilho de painel. Esta tela é extensão necessária no TUF, não reprodução literal.

```text
Exibição / Tela e brilho
┌───────────────────────────────────────────────────────────────────────────┐
│ Brilho da tela     [──────●──────────] 65%                                │
│ Ajustado para o modo de GPU: Standard         [−] [+]                     │
│ O brilho é lembrado separadamente por modo, se o backend der suporte.    │
└───────────────────────────────────────────────────────────────────────────┘
┌───────────────────────────────────────────────────────────────────────────┐
│ Perfis de cor / GameVisual     Padrão       [Abrir GameVisual]             │
└───────────────────────────────────────────────────────────────────────────┘
```

- Link por item de sidebar agrupado “Exibição” ou “Definições > Exibição”; não colocar slider na Home/Bateria. Print atual já mostra a página e categoria EXIBIÇÃO.
- Slider horizontal grande com valor explícito, keyboard left/right, foco claro, acessibilidade e atualização na liberação/step sem spam de backend.
- Explicar distinção: brilho controla intensidade do painel; GameVisual altera aparência/cor. Valores por modo de GPU somente se o backend confirma que são separados.
- Sem suporte do painel: estado de indisponibilidade visível, sem slider fantasma.

---

## 5. Estados, texto e regras de UX

### 5.1 Linguagem e interação

- Português do Brasil, frases curtas, verbos diretos: “Ativar Ultimate”, “Usar Silencioso”, “Verificar agora”, “Requer reinicialização”.
- Não copiar “Libertar”, “ecrã”, “Definições”, “corrente” do locale pt-PT do print. Usar “Liberar”, “tela”, “Configurações”, “tomada”.
- Explicar a consequência junto do controle. Uma linha de benefício e uma de compromisso por perfil basta.
- Seleção de tile pode aplicar imediatamente para ações reversíveis; ações arriscadas (Ultimate ao vivo e Eco no boot) exigem diálogo específico. Não pedir confirmação para aplicar GameVisual ou mudar perfil comum.
- Não usar `D3cold`, MUX state, `cardwire`, `igpu/dgpu`, `s2idle`, `RTC`, atributos de potência ou ids de presets em página comum.
- Separar “modo ativo”, “programado para próximo boot” e “resultado efetivo”. Evitar badge verde “ativo” antes do reinício.
- Sem numerais inventados: sensor indisponível nunca vira 0. Sem autonomia confiável, não exibir estimativa.

### 5.2 Confirmação de risco

- **Ultimate ao vivo:** “A tela interna será conectada à RTX 4060. Ela pode piscar por alguns segundos. Salve seu trabalho. Enquanto estiver na RTX, não suspenda o notebook; volte ao Standard ou reinicie antes de fechar a tampa. Continuar?” Botões “Cancelar” e “Ativar Ultimate”.
- **Eco ao iniciar:** “Depois de reiniciar, o sistema iniciará com a RTX 4060 bloqueada para economizar energia. Jogos usarão os gráficos Intel e terão menor desempenho. Você poderá desativar esta opção depois.” Botões “Agora não” e “Ativar Eco ao iniciar”.
- **Atualização de sistema** não pode fingir que instalou se apenas verificou. Sinalizar autenticação/reinício e encaminhar ao atualizador do Linux.

### 5.3 Indisponível, erro e vazio

- Recurso não disponível: dizer “O sistema não disponibilizou o controle de brilho interno” / “Leituras de temperatura indisponíveis neste momento”.
- Backend indisponível: banner persistente curto com “O serviço do TUF Control não está respondendo” e ação de tentar novamente; não mostrar exceção crua.
- Lista sem dados: ilustrar vazia com frase de estado. O AC mostra listas vazias de processos em Memória, GPU e gráfico de Monitor; não copiar o vazio silencioso.
- Serviço de áudio parado: texto no card superior, presets desabilitados com razão, sem apresentar “Efeitos ativos”.
- Falha de ação: toast “Não foi possível aplicar o modo. Tente novamente.” e “Ver detalhes” em Avançado. Manter estado anterior até backend confirmar.
- Busy: desabilitar só controle em ação, fornecer estado textual/spinner; sem prender a tela inteira.

---

## 6. Gaps priorizados — UI/QML atual × referência real × ação

`Main.qml` já incorporou parte da direção anterior, mas algumas recomendações não foram derivadas dos prints reais. Esta tabela corrige a origem e prioriza o que ainda deve ser avaliado/ajustado.

| Prioridade | UI atual (prints/QML) | Print original correspondente | Gap concreto e ação recomendada |
|---|---|---|---|
| **P0** | Home atual (`tuf-control-visao-geral.png`, `Main.qml` 584–697): hero horizontal, 3 cards resumo (GPU/perfil/bateria) e um card temperatura CPU/GPU. Não mostra grupos completos de memória nem ventoinhas. | 01: identidade/render de notebook à esquerda; 2×2 grupos CPU/GPU/Ventoinha/Memória à direita; seletor modo operação no rodapé; GPU apresenta “Poupança de energia”. | Aproximar estrutura do Home original: manter ilustração própria + grupo de sensores 2×2 + seletor de perfil em faixa inferior. Não adicionar dados que backend não fornece. Estado RTX economizando deve permanecer texto, não zero. |
| **P0** | Sidebar atual tem **232 px** fixos (`Main.qml` 401), usa grupo EXIBIÇÃO para Tela e brilho e oito páginas principais. Na screenshot 1440 px ocupa ~16,1%; ícones Breeze são alguns coloridos/azuis. | Sidebar original ~**320/2326 px** (~13,8%); menu ☰ no topo; ícones de linha brancos; grupos de funcionalidades (muitos cinza/desativados); ativo marrom/âmbar + rail âmbar; foco ciano. | Manter sidebar simples, mas aplicar active âmbar (não rail vermelho/fundo cinza como atual), padronizar ícones monocromáticos. Manter grupos legíveis; não reproduzir seções desinstaladas. Ajustar proporção em escala/width, não copiar 320 px crus. |
| **P0** | Paleta QML atual: fundo `#111216`, cards `#202228`, borda `#373A42`, acento primário vermelho `#E2231A`; headers `#15171C`. Todos cards radius 8. | Screenshots: fundo quase preto `#0B0B0B–#101010`, painel `#151515`, selecionado âmbar `#FFB000`, focus ring ciano; linhas finas; tiles chanfrados, listras amarelas; sem CTA vermelho forte. | Ajustar cor/forma: aproximar fundos de preto e âmbar para selection/CTA de identidade; reservar ciano a foco; reduzir bordas visuais e raio dos tiles; criar shape chanfrado em GPU/perfis. Vermelho pode continuar como cor TUF de marca, mas não dominar seleção se o objetivo é a referência vista. |
| **P0** | GPU atual (`Main.qml` 700–845; print `tuf-control-gpu-mux.png`) tem três ModeTile com diagramas próprios e estado Standard; um card de roteamento e um card economia. Eco/Ultimate avisos já presentes. | 04: quatro tiles Ultimate/Standard/Eco/Otimizado, Standard selecionado âmbar; checkbox popup; lista de processo GPU vazia com parar tudo/atualizar. | Sem copiar processos nem otimizado como modo GPU: manter três modos reais do TUF e distinguir política de energia. Atualizar estado ativo para âmbar (atual Standard é ciano), simplificar diagrama e aplicar chanfro/traço de seção no estilo original. P0 é semântica correta + aviso risco. |
| **P0** | `Main.qml` coloca brilho em page 8, menu EXIBIÇÃO; Bateria também tem card/link “Tela e brilho” (lines 1199–1209). O print atual de Tela e brilho é um hub separado. | 05 só tem slider “BRILHO 33%” no painel **Iluminação do teclado**, não brilho do LCD. Nenhum dos 13 prints mostra slider de painel. 01 não tem brilho. | Manter o slider somente no hub Tela e brilho; remover o card/link “Tela e brilho” da página Bateria para não trazer o controle de volta ao fluxo de bateria. Acesso pelo grupo Exibição. Documentar que “brilho” do print 05 é Aura teclado. |
| **P0** | GameVisual no QML apresenta 9 tiles em 3 grupos e previews paisagem (`Main.qml` 963–1024). | `pages.md`: GameVisual **não acessível**; plugin filtrado, sem item e sem pacote autônomo. Print não existe. | Tratar como função própria do TUF com LUTs reais, não como imitação de screenshot AC. Não afirmar equivalência visual ASUS. Manter agrupamento e confirmar que preview aplica LUT; se não, identificar como ilustração ilustrativa. |
| **P0** | Bateria QML contém porcentagem, política, RTX, Eco ao iniciar e um link para Tela e brilho; não há screenshot de Bateria entre as seis capturas atuais listadas, portanto a comparação desta página é baseada no código. | Nenhum print original de bateria; `pages.md` confirma não há página Armoury Crate de bateria/carregamento nesta instalação. | Rotular no design como extensão Linux. Não comparar com AC nem usar nomenclatura MyASUS/Battery Health Charging. Unificar Eco ao iniciar com o estado/ação GPU e política manual/automática; remover link de brilho da página. |
| **P0** | QML já exige confirmação Ultimate/Eco (dialogs 1493–1521), com alerta tela piscar/suspensão e reinício. | Prints 04/09 não acionaram modos; não há evidência de comportamento/diálogo AC em capturas. | Manter confirmação por necessidade do hardware/UX validada pelo projeto; não descrever como cópia AC. Validar estado pós-ação, cancelamento e acessibilidade do diálogo. |
| **P1** | TUF atual tem header universal 74 px com título/subtítulo, pills tomada/perfil e Atualizar. | AC 01 tem título de página e pequenos ícones à direita; páginas dispositivo 02–08 usam cabeçalho “Definições do sistema” + abas, sem pills universais. | Manter no máximo resumo compacto do estado global. Em páginas de notebook, usar breadcrumb/back + subtabs internas; não repetir header alto e status badges em cada página. |
| **P1** | Cards de TUF usam radius 8, borda `#373A42`, padding 18, ícone dentro de quadrado 32–44 px (`Card.qml`, `ModeTile.qml`). | AC usa muitos painéis largos em preto, cantos chanfrados, base âmbar, ícones grandes fora de quadrado; dashboard tem monitores sem card. | Usar cards apenas onde agrupam informação; imitar superfícies simples e angulares em modos GPU/tiles. Remover decoração de ícone em caixa quando não agrega. |
| **P1** | Botões `AppButton.qml`: primary vermelho sólido `#E2231A`; altura 38, raio 5. Disabled opacity .42. Pills semânticas coloridas em várias páginas. | Botões AC majoritariamente preto com contorno branco/cinza; seleção amber gradient/fill; estado disabled cinza; foco cyan. | Ajustar para outline/filled subtle como secundários e âmbar de ação/seleção. Foco ciano visível. Motivo de desabilitado já existe em ModeTile; manter e revisar contraste. |
| **P1** | Home do TUF usa arte geométrica própria e contorno simples do laptop, mas a imagem screenshot mostra faixa angular vermelha e contorno quase invisível (`Main.qml` 591–617). | 01 usa render de laptop TUF com imagem TUF na tela. | Preservar ilustração própria (sem logo/assets ASUS), mas torná-la mais legível e com proporção/ancoragem comparável ao produto na coluna esquerda; não usar captura ou render do original. |
| **P1** | `tuf-control-gamevisual.png`: previews coloridos de paisagem com Sun/hills e três colunas; primeira fileira deixa espaços vazios pela distribuição agrupada. | Não há referência GameVisual original; GPU original usa tiles de 4 colunas, ativos em âmbar. | Ajustar coluna responsiva e fill de grupos; expor estado ativo com âmbar, não só border red. Anotar GameVisual como extensão do produto. |
| **P1** | `tuf-control-desempenho.png`: cards mode muito explicativos com bullets, sensores separados e automação; 3 columns; active border red. | 01 apresenta perfis em faixa de ícones no rodapé e quatro conjuntos de sensores; editor manual detalhado em 09–11. | Aproximar modo de faixa de operação horizontal; manter sensores simples. Não adicionar manual advanced por associação visual ao editor ASUS. |
| **P1** | `tuf-control-audio.png`: linha de status Easy Effects + botões presets alinhados em 2 cards. | 06–07: página vertical extensa, toggles, opção selecionada por radio e explicações; speakers OFF com controls esmaecidos. | Adotar hierarquia vertical explicativa em cada grupo e disabled state real do bypass. Mapear só presets Easy Effects existentes; claims AI/Dolby apenas onde correspondam ao recurso real. |
| **P1** | Sistema atual exibe seção Avançado colapsada por estado booleano, mas conteúdo contém nomes técnicos e JSON; atualizações também podem mostrar listas monoespaçadas após “Ver detalhes”. | Print 08 tem path Windows no painel de monitor; prints 02–11 têm termos técnicos porque são configuração avançada específica; fluxo comum não é dump JSON. | Manter técnico recolhido; resumo selftest em linguagem comum. Paths/JSON somente em diagnóstico explicitamente solicitado, com copiar e contexto. Atualizações: lista amigável de nome/versão/ação em vez de terminal. |
| **P1** | Tela e brilho atual é página separada; slider próprio, valor e acessibilidade; screenshot `tuf-control-tela-brilho.png` exibe page secundária. | Original não mostra brilho LCD; screenshot de Iluminação é teclado, “Definições de visualização” está desinstalado. | Manter separação; colocar sob grupo “Exibição”, sem atalho em Bateria e sem aparecer na Home. Texto já distingue GameVisual/brilho. Não afirmar que o layout vem de uma página AC existente. |
| **P2** | Sidebar atual possui item GameVisual e Bateria de primeira classe e label EXIBIÇÃO; TUF possui páginas reais que original não tem. | AC sidebar tem grupos longos com muitas funcionalidades inativas; GameVisual plugin ausente e bateria ausente. | Não copiar o catálogo inteiro; manter só páginas funcionais. Considerar reduzir a competição visual agrupando GameVisual/Tela e brilho sob Exibição e Sistema/Atualizações em Utilidades. |
| **P2** | Estado de serviço no rodapé é ponto verde/vermelho; feedback atual usa toast e banner de backend, e botões refresh globais. | Prints não mostram estado de backend equivalente; AC tem ícones de produto/promoção e abas, não status daemon. | É affordance própria TUF válida; manter discreta e acessível, sem tentar imitar ícone promocional. |
| **P2** | Ícones de alguns temas no screenshot atual aparecem azul/cor, apesar de códigos de tema declararem cores. | Original usa ícones lineares predominantemente cinza/branco; estado ativo muda para âmbar. | Fixar uma coleção e verificar o resultado no tema KDE efetivamente instalado; se `Kirigami.Icon` mostra glyph colorido, selecionar versão symbolic/monocromática. |

### Prioridade prática de implementação

- **P0 imediato:** alinhar paleta/seleção âmbar, ajustar hierarquia Home ao original sem perder simplicidade, garantir GPU/MUX corretamente diferenciado, manter brilho fora de Home/Bateria, declarar GameVisual/Bateria como extensões e preservar confirmações.
- **P1 seguinte:** navegação contextual/breadcrumb e tabs internas, reduzir card-heavy/rounding, aprimorar telemetria e states vazios, aprimorar áudio acessível, manter técnico realmente escondido.
- **P2 depois:** ícones/tipografia em escala, refinamento da ilustração, microinterações e composição responsiva.

---

## 7. Checklist de fidelidade lado a lado baseado nos prints

Capturar TUF e AC em janelas de mesma proporção; para o original manter 2326×1299/150% documentado, e para o Linux registrar escala Qt. Comparar por função, não por copiar pixels ou assets.

### Estrutura global

- [ ] Sidebar fica fixa enquanto conteúdo muda?
- [ ] Hierarquia de título, grupo de dispositivo e subabas está clara sem imitar a lista de recursos não instalados?
- [ ] Item ativo usa faixa/fill âmbar; foco teclado tem anel ciano independente?
- [ ] O conteúdo ganha área e não sofre com header universal alto em todas as páginas?
- [ ] Ícones de navegação são lineares, monocromáticos e consistentes?

### Identidade visual

- [ ] Fundo quase preto, cards e painéis se distinguem sutilmente sem uma rede de bordas pesadas?
- [ ] Âmbar aparece como destaque principal/seleção, enquanto vermelho não domina controles?
- [ ] Painéis de modo têm geometria mais angular/chanfrada que cards genéricos arredondados?
- [ ] Há listras/traços de seção próprios inspirados no ritmo visual, sem copiar o motivo exato ASUS?
- [ ] Texto principal, auxiliar e disabled são legíveis nas escalas 100% e 150%?

### Home — print 01

- [ ] Identidade do modelo ocupa uma região própria e usa ilustração original?
- [ ] CPU/GPU/Ventoinhas/Memória estão agrupados e alinhados como monitores, não cartões de resumo redundantes?
- [ ] Barras de monitor são lineares e valores alinham à direita?
- [ ] GPU em economia é apresentada por texto, sem zero falso?
- [ ] Seletor de perfil fica como faixa visível e separa perfil de política automática?
- [ ] Nenhum controle de brilho de tela está na Home?

### Dispositivo / GPU / desempenho

- [ ] Páginas do dispositivo têm breadcrumb e subtabs sem excesso de navegação duplicada?
- [ ] GPU usa tiles grandes de modos com nome, explicação e seleção âmbar?
- [ ] “Otimizado” não é confundido com Standard/Eco se no TUF ele é política AC/bateria?
- [ ] Sem lista de processos “Parar tudo” não implementada?
- [ ] Perfis Silencioso/Equilibrado/Desempenho não inventam Turbo/Manual?
- [ ] Manual CPU/GPU/SYS não aparece no fluxo normal?

### Recursos adicionais

- [ ] GameVisual é identificado como extensão TUF, já que nenhum print original o mostra?
- [ ] Áudio não afirma oferecer AI Noise Canceling ASUS e seus controles distinguem estado ON/OFF?
- [ ] Bateria não é apresentada como página Armoury Crate: a referência local não tem uma?
- [ ] “BRILHO” do screenshot de iluminação está identificado como iluminação do teclado?
- [ ] Tela e brilho é secundário, separado de GameVisual, sem atalho em Home/Bateria?
- [ ] Atualizações informa que BIOS/EC são manuais e aba original Update Center não foi analisada?
- [ ] Sistema exibe resumo e oculta JSON/path/atributos até abrir Avançado?

### Estados e acessibilidade

- [ ] Vazio, indisponível, carregando, sucesso e erro têm texto e próximo passo?
- [ ] Disabled state aparenta desabilitado e diz por quê?
- [ ] Confirmações MUX/Eco são compreensíveis, específicas e teclado-acessíveis?
- [ ] O ativo é reconhecível sem depender só de cor?
- [ ] Sem logos, renders, screenshots, assets, códigos e claims proprietários ASUS?

---

## 8. Referências locais usadas

### Armoury Crate 6.7.6.0 — fonte primária

Diretório original (13 screenshots, 2326×1299, pt-BR):

`/home/turie/Documentos/asus-tuf-mux/data/windows/ui-reference/screenshots/`

1. `01-inicio-dashboard.png`
2. `02-dispositivos-fx507vv-configuracao-sistema.png`
3. `03-dispositivos-fx507vv-memoria.png`
4. `04-dispositivos-fx507vv-desempenho-gpu.png`
5. `05-dispositivos-fx507vv-iluminacao.png`
6. `06-dispositivos-fx507vv-audio-1.png`
7. `07-dispositivos-fx507vv-audio-2.png`
8. `08-dispositivos-fx507vv-monitor-recursos.png`
9. `09-editar-modo-manual-cpu.png`
10. `10-editar-modo-manual-gpu.png`
11. `11-editar-modo-manual-sys.png`
12. `12-biblioteca-funcionalidades.png`
13. `13-definicoes.png`

Inventários/texto da referência:

- `/home/turie/Documentos/asus-tuf-mux/data/windows/ui-reference/pages.md`
- `/home/turie/Documentos/asus-tuf-mux/data/windows/ui-reference/ui-texts-ptbr.json`
- `/home/turie/Documentos/asus-tuf-mux/data/windows/audio/audio-inventory.json`

### TUF Control — comparação atual lida

Prints atuais (com ícones genéricos):

- `docs/img/tuf-control-visao-geral.png`
- `docs/img/tuf-control-notebook-config.png`
- `docs/img/tuf-control-notebook-memoria.png`
- `docs/img/tuf-control-notebook-gpu.png`
- `docs/img/tuf-control-notebook-iluminacao.png`
- `docs/img/tuf-control-notebook-audio.png`
- `docs/img/tuf-control-notebook-monitor.png`
- `docs/img/tuf-control-gamevisual.png`
- `docs/img/tuf-control-tela-brilho.png`
- `docs/img/tuf-control-bateria.png`

QML:

- `ui/qml/Main.qml`, `ui/qml/NotebookPage.qml` e demais componentes em `ui/qml/`

As capturas de TUF são estado atual da UI para auditoria visual. O documento é especificação de direção e gaps; não afirma que as telas propostas já foram implementadas nem que os prints TUF atuais representam um novo estado após esta revisão.
