# Direção visual: TUF Control inspirado no ASUS Armoury Crate

## Escopo e nível de fidelidade

Este documento propõe uma recriação **inspirada** na linguagem visual e na hierarquia do Armoury Crate para desktop Windows, adaptada ao TUF Control em Qt 6/QML/Kirigami e a pessoas que não querem lidar com opções técnicas. Não é uma especificação oficial da ASUS nem uma reprodução pixel a pixel. O Armoury Crate muda de acordo com versão, modelo, componentes instalados e família do notebook; nomes de páginas, controles e até a navegação podem variar. Os hexadecimais e medidas abaixo são estimativas de direção de arte, não tokens oficiais.

As imagens em `docs/img/` retratam a UI do TUF Control após aplicar este documento (as capturas antigas foram substituídas) e servem para conferência visual, não como screenshots do Armoury Crate. O objetivo é aproximar a sensação de produto gamer escuro, o uso de grandes áreas visuais, estados claros e controles orientados a tarefas, sem copiar logos, ilustrações ou assets proprietários.

Regra principal: preservar as funções existentes, mas mostrar primeiro **o que a pessoa precisa decidir**. Valores crus, serviços, caminhos, nomes de módulos e logs ficam em “Avançado” ou em uma visualização diagnóstica explícita. O brilho não entra na página Visão geral: fica no hub secundário **Tela e brilho**.

---

## 1. Princípios visuais

### Paleta proposta

O Armoury Crate costuma usar superfícies muito escuras, contraste forte e um acento saturado; a apresentação TUF tende a parecer mais sóbria e industrial que uma tela RGB cheia de efeitos. Aplicar estes valores como ponto inicial e validar em screenshots:

| Papel | Hex aproximado | Uso recomendado |
|---|---:|---|
| Fundo da janela | `#111216` | Fundo geral, sem preto absoluto |
| Navegação lateral | `#17191E` | Sidebar e áreas fixas |
| Superfície/card | `#202228` | Cards principais, tiles e popovers |
| Superfície elevada | `#292C33` | Hover, submenu aberto, painel secundário |
| Campo/área interna | `#181A20` | Gráficos, previews, linhas internas |
| Borda discreta | `#373A42` | Delimitadores de card e campos |
| Texto principal | `#F2F3F5` | Títulos, estados e valores |
| Texto secundário | `#B6B9C1` | Descrições e rótulos |
| Texto auxiliar | `#858A94` | Dicas e metadados; nunca para instrução essencial |
| Acento TUF | `#E2231A` a `#F04438` | CTA, item ativo e detalhe selecionado |
| Acento frio | `#36B9D6` | Telemetria, informação, segundo estado |
| Sucesso | `#42C77A` | Estado confirmado / economia efetiva |
| Atenção | `#E5AE42` | Aviso, bateria ou ação que exige cautela |
| Erro | `#F05A62` | Falha ou bloqueio; não usar apenas como decoração |

Use **um vermelho de marca** com moderação. No estado atual, vermelho, azul, verde, dourado e roxo aparecem simultaneamente como acentos de vários cards; isso comunica categorias, mas enfraquece uma identidade única. No novo acabamento: vermelho para seleção/ação primária; tons semânticos apenas para estados (verde = ativo/ok, amarelo = atenção, vermelho = falha/ação arriscada, azul = informação). Não colorir a borda superior de todo card com uma cor diferente.

### Superfícies, formas e profundidade

- Fundo quase uniforme; variações sutis de valor separam navegação, cabeçalho e conteúdo.
- Cards sólidos, sem glassmorphism. Borda de 1 px de baixo contraste; sombra curta e macia só em popovers ou elementos sobrepostos.
- Raio de canto de aproximadamente **6–10 px** em card, **4–6 px** em botão, **12–16 px** em modal/hero. Evitar o aspecto de cartões arredondados de app móvel.
- Uma barra de acento, uma linha ou um pequeno brilho pode marcar seleção; não usar glow extenso em todos os elementos.
- Textura opcional em hero: linhas diagonais, trama técnica ou polígono abstrato com opacidade muito baixa. Não usar textura atrás de texto pequeno.
- Reservar espaço negativo ao redor dos grupos. Densidade de painel de controle, não de dashboard financeiro lotado: normalmente 2–3 cards por linha em 1440 px, 1–2 em janela estreita.

### Tipografia

- Preferir **Segoe UI Variable** quando disponível para aproximar Windows; em Linux usar `Inter`, `Noto Sans` ou a fonte de sistema do KDE com métricas equivalentes. Não depender de fontes ASUS proprietárias.
- Título de página: 24–28 px / semibold ou bold.
- Cabeçalho de seção: 17–20 px / semibold.
- Valor de estado: 22–32 px / bold; grande valor de bateria pode chegar a 40–48 px.
- Texto comum: 13–14 px; descrição: 12–13 px; metadados: 11–12 px.
- Evitar texto corrido em maiúsculas. Usar caixa alta só para um pequeno eyebrow/identificador e para badges curtos.
- Hierarquia por tamanho e peso primeiro, cor depois. Contraste mínimo confortável; não reduzir textos explicativos importantes para metadados.

### Grade e espaçamento

- Margem de conteúdo: 24–32 px; distância entre cards: 14–18 px; padding interno do card: 16–22 px.
- Usar uma grade responsiva: breakpoint largo = 3 colunas para tiles; médio = 2; estreito = 1. Em QML, `GridLayout` com colunas derivadas da largura útil, sem largura mínima que provoque corte.
- Alinhar títulos, ícones, badges e ações dentro de um mesmo eixo. Manter altura equivalente em tiles que compõem a mesma fileira.
- Páginas com muito conteúdo usam rolagem da área central, mantendo sidebar e cabeçalho fixos.

### Botões, chips e estados

- **Primário:** preenchimento vermelho, texto claro, ação principal da seção. Um por grupo de decisão.
- **Secundário:** superfície elevada ou contorno cinza, útil para “Ver detalhes”, “Restaurar” e ações reversíveis.
- **Quiet/terciário:** sem caixa permanente; hover cria superfície elevada.
- **Perigo:** usar vermelho escuro/contorno e confirmação contextual. Evitar que todo botão vermelho pareça destrutivo.
- Altura de 36–42 px, rótulo curto e verbo claro (“Ativar Eco”, “Usar perfil”). Ícone à esquerda só quando ajuda a reconhecer ação.
- Hover: superfície ligeiramente mais clara e contorno visível; foco de teclado: anel de 2 px de alto contraste; pressionado: escurecer/afundar levemente.
- Desabilitado: contraste reduzido, cursor/tooltip com motivo (“Volte ao Standard para ativar Eco”), não simplesmente sumir.
- Badge/pill: cápsula curta ou retângulo com raio pequeno, preenchimento escuro tingido da cor semântica, ponto/ícone e texto. Distinguir “ATIVO” de “RECOMENDADO”; não colocar em todo rótulo.
- Seleção persistente deve ter mais de uma pista: borda + badge ou marca de seleção + texto, nunca somente cor.

---

## 2. Estrutura global e hierarquia

### Janela recomendada

```text
┌──────────────────────┬────────────────────────────────────────────────────────┐
│ marca/nome do app    │ título da página       estado global   atualizar (?) │
│                      ├────────────────────────────────────────────────────────┤
│ Visão geral          │ breadcrumb opcional / descrição curta                  │
│ GPU e MUX            │                                                        │
│ Desempenho           │ conteúdo em grade, alinhado a uma largura máxima       │
│ GameVisual           │                                                        │
│ Áudio                │                                                        │
│ Bateria              │                                                        │
│ Tela e brilho        │                                                        │
│ Sistema              │                                                        │
│ Atualizações         │                                                        │
│ ⚙ Configurações      │                                                        │
│                      ├────────────────────────────────────────────────────────┤
│ estado do serviço    │ feedback/toast contextual (temporário, não fixo)       │
└──────────────────────┴────────────────────────────────────────────────────────┘
```

- Manter uma **sidebar persistente à esquerda** (aprox. 220–250 px em janela ampla), com ícone linear de 18–20 px e rótulo. Em janela pequena, permitir colapsar para ícones com tooltip ou abrir como drawer.
- Marca e modelo no topo da sidebar; destacar a página ativa com fundo elevado e um traço/acento vermelho discreto. Hover deve ser neutro, sem competir com seleção.
- Rodapé da sidebar pode conter conexão do serviço e botão de ajuda/“Sobre”, mas não repetir relógio de atualização em todas as telas. Estado de conexão deve abrir explicação acionável em caso de falha.
- Cabeçalho de conteúdo de 64–76 px: título grande à esquerda; à direita, no máximo dois estados globais (alimentação e perfil) e atualizar. O estado GPU pode aparecer como resumo compacto, mas sem virar uma fileira de três badges gritantes em todas as páginas.
- Feedback de operação em snackbar/toast acessível, com resultado, ação de tentar novamente quando útil e timeout generoso. Erro persistente vira banner na página afetada, não uma faixa global vermelha ocupando altura continuamente.
- Preferir nomes amigáveis e escopo claro; “Tela e brilho” é uma página filha/secundária descoberta via Configurações ou item lateral, não atalho na Home. O brilho **não aparece na Home**.

### Como interpretar as variantes do Armoury Crate

O produto ASUS não é um painel único idêntico em todos os computadores. A navegação pode apresentar áreas como Home, Device/System, GPU Power Saving, Fan & Power, GameVisual, Aura, Scenario Profiles, Updates e Settings; algumas ficam dentro da página do dispositivo, outras dependem de recurso instalado.

| Área do Armoury Crate | Padrão útil para o TUF Control |
|---|---|
| Home | Resumo do dispositivo + estado atual + atalhos; não repetir todos os controles |
| Device/System | Agrupar controles e informação específicos do notebook por tema |
| GPU Power Saving / GPU Mode | Escolha visual de modo + consequências e estado atual |
| Fan & Power | Modos de operação em tiles, telemetria logo abaixo |
| GameVisual | Predefinições selecionáveis com preview e ação explícita |
| Aura | Área visual isolada de iluminação/RGB; não criar item falso se o hardware não oferecer função |
| Scenario Profiles | Perfis contextualizados por app/jogo; não é necessário no escopo atual |
| Updates | Separar atualização do app/firmware do sistema operacional |
| Settings | Preferências globais, suporte e informações técnicas secundárias |

Reproduzir os **padrões**, não a árvore completa: Home simples; página própria para as escolhas críticas; cards grandes para modos; estado persistente; ações secundárias em página ou seção contextual. Não criar Aura/Scenario Profiles sem funcionalidade real. Não misturar o gerenciador Linux de pacotes com uma promessa de atualização de BIOS da ASUS.

---

## 3. Páginas e wireframes de referência

### 3.1 Visão geral / Home

Prioridade: “Como está meu notebook?” e “O que posso fazer agora?”. Não é necessário mostrar todos os serviços, números de kernel ou opções de ajuste fino.

```text
Visão geral                                             [Na tomada] [Equilibrado]
┌──────────────────────────────────────────────────────────────────────────────┐
│ hero: nome/modelo do notebook | resumo curto de GPU e perfil                │
│ imagem/ilustração abstrata do produto             bateria 85% / carregando  │
│ [GPU e MUX] [Desempenho] [Ver bateria]                                     │
└──────────────────────────────────────────────────────────────────────────────┘
┌───────────────────┐ ┌───────────────────┐ ┌───────────────────────────────┐
│ GPU: Standard     │ │ Perfil: Equilibrado│ │ Bateria: 85%                 │
│ explicação curta  │ │ descrição breve   │ │ política / estado de carga    │
│ [Gerenciar]       │ │ [Alterar]         │ │ [Ver detalhes]                │
└───────────────────┘ └───────────────────┘ └───────────────────────────────┘
┌──────────────────────────────────────────────────────────────────────────────┐
│ Temperatura / atividade recente: CPU e GPU, se disponíveis, sem telemetria  │
│ ruidosa. “Atualizado há 5 s” e estado indisponível explicável.              │
└──────────────────────────────────────────────────────────────────────────────┘
```

- Hero pode combinar modelo, silhueta original simples do notebook e um brilho/gradiente angular muito discreto. Se não há imagem confiável do modelo, mostrar geometria abstrata, não uma foto falsa de outro SKU.
- Mostrar no máximo três status dominantes: fonte de energia, perfil de desempenho, modo de GPU. Bateria pode entrar no hero quando estiver na bateria.
- Atalhos apontam às páginas relevantes, não executam ações de risco sem confirmação.
- Sensores: temperatura CPU/GPU, talvez rotação apenas se disponível e atualizada. Preferir número + rótulo + barra pequena opcional; não exibir memória, RPM e placa-mãe por padrão se não forem necessários.
- Estados sem sensor: “Temperatura indisponível neste momento”, em vez de `—` solto ou card vazio. Nunca interpretar falta de leitura como 0 °C.
- Não incluir controle de brilho, botões de três perfis em massa, nem dumps de suspensão nesta tela.

### 3.2 GPU e MUX / GPU Power Saving

Esta é uma página de decisão de alto impacto. O bloco inicial apresenta o modo atual, em linguagem comum, e os três tiles ocupam a primeira dobra quando a janela é ampla.

```text
GPU e MUX                         Painel conectado à Intel • RTX disponível
Escolha entre desempenho gráfico e economia.
┌───────────────────┐ ┌───────────────────┐ ┌────────────────────┐
│ Ultimate          │ │ Standard          │ │ Eco                │
│ painél → RTX      │ │ painel → Intel    │ │ RTX bloqueada      │
│ maior desempenho  │ │ RTX sob demanda   │ │ maior economia      │
│ diagrama simples  │ │ diagrama simples  │ │ diagrama simples    │
│ [Ativo] / [Usar]  │ │ [Ativo] / [Usar] │ │ [Ativo] / [Usar]    │
└───────────────────┘ └───────────────────┘ └────────────────────┘
┌──────────────────────────────┐ ┌────────────────────────────────────────────┐
│ O que acontece ao trocar     │ │ Economia da RTX                            │
│ visual do painel Intel ⇄ RTX │ │ Estado resumido / Eco no boot [Configurar] │
│ aviso de tela piscar         │ │ explicação de quando reiniciar             │
└──────────────────────────────┘ └────────────────────────────────────────────┘
```

- Descrever corretamente a diferença entre **Ultimate** (painel interno ligado à RTX), **Standard** (painel Intel, RTX pode ser usada por apps) e **Eco** (RTX bloqueada para economia). O estado escolhido e o estado efetivo da placa podem diferir; indicar essa diferença com texto curto.
- Cada tile: nome, diagrama de roteamento simplificado, uma frase sobre benefício, uma frase sobre compromisso e ação única. Tile ativo tem borda/acento e badge “Em uso”; não repetir “ativo” em três lugares.
- Diagrama: notebook/tela + duas representações de GPU com linha de conexão. Cor acompanha seleção; nomes “Intel” e “RTX 4060” ajudam. Não simular uma placa física detalhada nem usar logo NVIDIA sem necessidade.
- “Troca ao vivo” deve ser uma linha informativa e não uma promessa genérica: “A tela pode piscar por alguns segundos. Salve o trabalho.” Ao selecionar Ultimate, diálogo confirma; lembrar “não suspenda enquanto o painel estiver na RTX; volte ao Standard ou reinicie antes de fechar a tampa”, se essa restrição vale para o hardware.
- Eco no boot é uma opção separada e persistente, apresentada como “Ativar economia máxima ao iniciar” com “Requer reinicialização”. Confirmação explica o efeito e dá “Agora não” como escolha igualmente visível.
- Eco indisponível durante Ultimate deve aparecer desabilitado com causa e próximo passo (“Volte para Standard para escolher Eco”), não como botão que falha.
- Não mostrar state técnico como `D3cold`, `cardwire`, `igpu/dgpu` fora de Avançado.

### 3.3 Desempenho / Fan & Power

```text
Desempenho                              [Perfil ativo: Equilibrado]
┌────────────────────┐ ┌────────────────────┐ ┌────────────────────┐
│ Silencioso         │ │ Equilibrado        │ │ Desempenho         │
│ menos ruído        │ │ recomendado        │ │ jogos/criação      │
│ [Usar]             │ │ [Em uso]           │ │ [Usar]             │
└────────────────────┘ └────────────────────┘ └────────────────────┘
┌──────────────────────────────┐ ┌────────────────────────────────────────────┐
│ Temperatura CPU / GPU        │ │ Ventoinhas: Automático                     │
│ leituras grandes e horário   │ │ rotações, quando disponíveis              │
└──────────────────────────────┘ └────────────────────────────────────────────┘
┌──────────────────────────────────────────────────────────────────────────────┐
│ Automação da energia: [Ver política]                                          │
└──────────────────────────────────────────────────────────────────────────────┘
```

- Tratar Silencioso, Equilibrado e Desempenho como perfis de sistema. Por tile, dizer benefício e trade-off (ruído/consumo), não prometer temperatura específica.
- Estado ativo evidente; “Equilibrado — recomendado para o dia a dia” é orientação, não escolha automática escondida.
- Temperaturas vêm abaixo dos modos, com atualização explícita. Barra térmica é auxiliar, não diagnóstico médico; não usar verde constante como garantia de segurança.
- Exibir RPM somente se sensores confiáveis e úteis. Não oferecer controle manual de curva/ventoinha no modo simplificado, já que a função requerida é seleção de perfil e modo automático.
- O modo automático tem explicação direta: “Na tomada: Desempenho. Na bateria: Silencioso e economia da RTX”, se essa for de fato a política configurada. Ação de ligar/desligar clara, independente de “Aplicar agora”.

### 3.4 GameVisual

```text
GameVisual                         Atual: Paisagem            [Restaurar padrão]
Escolha uma aparência para a tela.
┌─────────────────────┐ ┌─────────────────────┐ ┌─────────────────────┐
│ Jogo / Corrida      │ │ Paisagem            │ │ FPS                 │
│ preview colorido    │ │ preview colorido   │ │ preview escuro      │
│ descrição 1 linha   │ │ descrição 1 linha  │ │ descrição 1 linha  │
│ [Aplicar]           │ │ [Em uso]            │ │ [Aplicar]           │
└─────────────────────┘ └─────────────────────┘ └─────────────────────┘
... Filmes / Vívido / Proteção ocular ...
```

- Agrupar visualmente em **Jogos**, **Filmes e cor**, **Proteção ocular**, podendo ser seções/abas simples em vez de uma grade longa.
- Preview pode ser um recorte de paisagem genérica feito pelo projeto ou um cartão abstrato em miniatura. Mostrar diferença de cor entre predefinições, sem alegar que é uma medição calibrada.
- Descrição em português (“Realça detalhes em jogos de tiro”, “Imagem mais suave para filmes”, “Reduz a intensidade de luz azul”). Evitar nomes internos como `eyecare-l2`.
- Seleção não deve aplicar ao tocar acidentalmente em card: botão “Aplicar” explícito, confirmação dispensável porque reversível e feedback “Perfil aplicado”.
- “Restaurar padrão” fica visível, mas secundário, com desabilitado quando já está no padrão. Se há configuração de trade-off interna, ocultar no fluxo comum e oferecer opções simples apenas em Avançado.

### 3.5 Áudio

Armoury Crate pode expor ferramentas ASUS/Dolby/AI Noise Canceling dependendo do modelo e software. No Linux, Easy Effects e os presets existentes são equivalentes funcionais aproximados, não os mesmos algoritmos ou certificações. Nomear o recurso real: **Efeitos de áudio (Easy Effects)**, sem insinuar Dolby/AI se não houver essa implementação.

```text
Áudio                  Efeitos [Ativos]      [Desativar efeitos temporariamente]
┌──────────────────────────────────────┐ ┌───────────────────────────────────┐
│ Alto-falantes                        │ │ Microfone                          │
│ Música / Filme / Voz / Sem efeitos   │ │ Redução de ruído / Natural / Off   │
│ cartão selecionado com preview       │ │ explicação curta                   │
│ [Aplicar]                            │ │ [Aplicar]                          │
└──────────────────────────────────────┘ └───────────────────────────────────┘
```

- Um card de saída e outro de microfone. Preset ativo aparece como selecionado, com nome amigável e descrição.
- Bypass deve ser um toggle com estado textual claro: “Efeitos ativos” / “Efeitos desativados temporariamente”. Não chamar bypass de preset e não ocultar se o serviço está parado.
- Se Easy Effects não estiver rodando, mostrar “O serviço de efeitos não está disponível” e botão apropriado de iniciar/ajuda, se suportado; controles indisponíveis com motivo.
- Não listar identificadores `Dolby-Warm`, `Mic-RNNoise` nem rotular RNNoise como AI. “Redução de ruído” basta para o usuário.

### 3.6 Bateria

```text
Bateria                          85%   Conectado à tomada / carregando
┌───────────────────────────┐ ┌───────────────────────────────────────────────┐
│ Estado e autonomia*       │ │ Política de energia                           │
│ carga grande, status      │ │ [Automática]                                  │
└───────────────────────────┘ │ tomada: Desempenho | bateria: Silencioso     │
┌───────────────────────────┐ │ [Aplicar] [Ativar/desativar automático]       │
│ Economia da RTX           │ └───────────────────────────────────────────────┘
│ RTX liberada / economizando│ ┌─────────────────────────────────────────────┐
└───────────────────────────┘ │ Eco ao iniciar: [Ativado] [Requer reinício] │
                              └─────────────────────────────────────────────┘
```

- Mostrar porcentagem, condição de energia (na tomada/na bateria), carregando ou descarregando e estimativa de autonomia somente se o sistema fornecer dado confiável.
- A “política otimizada” explica o comportamento antes de ativar. Separar aplicar uma vez de automação contínua.
- Estado de economia da RTX usa termos compreensíveis: “Economia máxima ativa”, “RTX disponível” ou “Verificando”, não estados PCI.
- Eco no boot permanece configurável daqui ou em GPU; evitar duplicar dois controles independentes. Se houver atalho em ambas páginas, ambos apontam ao mesmo estado/configuração.
- Sem slider de brilho nesta página. Link “Tela e brilho” abre o hub secundário.

### 3.7 Sistema

```text
Sistema
┌──────────────────────────────┐ ┌────────────────────────────────────────────┐
│ Sobre este notebook          │ │ Suspensão e retorno                        │
│ modelo • sistema • BIOS      │ │ Pronto para suspender / Precisa verificar  │
│ [Copiar informações básicas] │ │ explicação simples e ação de verificar     │
└──────────────────────────────┘ └────────────────────────────────────────────┘
┌──────────────────────────────────────────────────────────────────────────────┐
│ Manutenção: [Verificação completa] [Abrir logs]                              │
│ “Se houver um problema, a verificação ajuda a encontrar a causa.”             │
└──────────────────────────────────────────────────────────────────────────────┘
▸ Avançado (recolhido por padrão)
```

- “Sobre este notebook”: fabricante/modelo, versão do sistema, BIOS (se legível) e estado do driver em linguagem amigável.
- “Suspensão e retorno”: resultado resumido (“Configuração verificada” / “Há algo para revisar”), botão para verificar e aviso pertinente ao uso do MUX. Não transformar a página normal num checklist de sinais `s2idle`, RTC e wakeup.
- Verificação completa explica duração aproximada e se pode pedir senha; status de progresso; conclusão em resumo (itens OK e itens que precisam de atenção), sem despejar JSON.
- Logs abrem o visualizador apropriado. Não mostrar caminhos de arquivo por padrão.
- “Avançado” em seção sanfonada, recolhida inicialmente: estado detalhado de GPU/MUX, serviços ASUS, atributos de potência, valores de suspensão e log técnico. `JSON`, caminhos e nomes de atributos só entram em visualizador diagnóstico, com opção copiar e aviso de que é para suporte.

### 3.8 Atualizações

```text
Atualizações                      [Verificar agora]
┌──────────────────────────────────────────────────────────────────────────────┐
│ Sistema Linux       3 atualizações          [Ver detalhes] [Atualizar sistema]│
├──────────────────────────────────────────────────────────────────────────────┤
│ Aplicativos         2 atualizações          [Ver detalhes] [Atualizar apps]   │
└──────────────────────────────────────────────────────────────────────────────┘
ℹ Atualizações de BIOS/firmware não são instaladas por este painel.
```

- Dividir pacote do sistema e Flatpak (e AUR se suportado) em grupos com número, estado, última checagem e ação explícita. Uma linha legível por pacote só em detalhes, não saída bruta do gerenciador no card principal.
- Esclarecer que atualizar sistema pode exigir autenticação/reinício e que TUF Control não controla os repositórios por conta própria.
- O texto de BIOS/firmware deve ser cauteloso: indicar procedimento oficial ASUS e não dar a entender que “MyASUS/EZ Flash no Windows” é acessível pelo app Linux.
- Estados: “Tudo atualizado”, “Verificação não concluída — tente novamente”, “AUR indisponível” com motivo simples. Nunca exibir uma lista vazia sem dizer se já houve checagem.

### 3.9 Configurações e hub secundário “Tela e brilho”

No Armoury Crate, os controles de brilho podem não estar na Home e variam com o modelo/versão; **no TUF Control o requisito é explícito**: não mostrar brilho na página principal nem na página Bateria. Incluir `Tela e brilho` como item de nível secundário:

```text
Configurações
  Preferências do TUF Control
  Tela e brilho  → hub de exibição
  Ajuda e diagnóstico

Tela e brilho
┌──────────────────────────────────────────────────────────────────────────────┐
│ Brilho da tela                 [──────●────────] 65%                          │
│ Ajustado para o modo de GPU: Standard                                         │
│ [−] [ + ] (acessibilidade/teclado)   [Restaurar brilho anterior]              │
└──────────────────────────────────────────────────────────────────────────────┘
┌──────────────────────────────────────────────────────────────────────────────┐
│ Perfis de cor: atalho para GameVisual             [Abrir GameVisual]          │
└──────────────────────────────────────────────────────────────────────────────┘
```

- Slider com valor legível, teclas de seta e faixa acessível. Não usar apenas botões “+/-”.
- Explicar se o valor é lembrado separadamente por modo de GPU. Ao mudar modo, mostrar qual ajuste está ativo.
- Se controle de brilho indisponível, dizer “O sistema não disponibilizou o controle de brilho interno” e oferecer dica, não slider falso.
- Separar “brilho da tela” de GameVisual (cor) visualmente. Não chamar ajustes de cor de brilho.

---

## 4. Ícones, diagramas e assets

- Preferir ícones lineares monocromáticos consistentes do tema KDE/Breeze ou uma coleção única como Material Symbols, com desenhos simples e peso homogêneo. Em QML, `Kirigami.Icon` permite usar ícones de sistema; validar que todos existem no tema de destino.
- Ícone de navegação sem placa colorida permanente dentro de um quadrado. Pequenos fundos de ícone podem aparecer em cards de função, com baixo contraste. Não alternar emoji, pictograma colorido e ícone de linha.
- Ícones sugeridos: monitor para tela, GPU/chip ou gráfico para GPU, velocímetro para desempenho, alto-falante/microfone, bateria, laptop, atualização e engrenagem. Não inventar ícone oficial ASUS.
- Substitutos de arte: silhueta vetorial própria de notebook, fluxo Intel ⇄ RTX em diagrama, ondas/curvas abstratas, gradients radiais discretos e polígonos diagonais de baixa opacidade.
- Evitar copiar imagens de marketing, logos ASUS/TUF/RoG, textura proprietária, renders, badges oficiais e nomes/logos Dolby/NVIDIA quando não correspondem à integração real.
- Previews GameVisual podem ser imagem original simples incluída pelo projeto, gerada/licenciada, ou ilustração abstrata. Para dashboard vazio, usar placeholders funcionais, nunca tela de demonstração que pareça dado real.
- Motion: transições de 120–180 ms para hover/seleção e animação curta de progresso. Não animar brilho ou pulsar continuamente; respeitar preferência de movimento reduzido.

---

## 5. Mapeamento de páginas do TUF Control

| Página atual | Organização recomendada | Ocultar/reduzir |
|---|---|---|
| Visão geral | Hero do notebook; estado de bateria, GPU e perfil; atalhos; sensores resumidos | Brilho, lista extensa de RPM, chips técnicos e controle de ações de risco |
| GPU e MUX | Três tiles Ultimate/Standard/Eco; diagrama de painel; Eco no boot; política vinculada | `D3cold`, `cardwire`, `igpu/dgpu`, texto técnico repetido, vários botões duplicados |
| GameVisual | Perfis agrupados por finalidade; preview; estado atual e restaurar | Curvas/valores internos de cor em primeiro plano |
| Desempenho | Perfis em tiles; temperatura e ventoinhas abaixo; automático com explicação | RPM cru sem sensor válido, descrição repetida em cards |
| Áudio | Saída e microfone separados; presets amigáveis; toggle de bypass | Nomes internos do preset; marca de processamento inexistente |
| Bateria | Carga; política automática; estado da RTX; Eco no boot | Brilho; identificação `BAT0`; estados PCI crus |
| Sistema | Sobre; suspensão e wake em resumo; verificação e logs; “Avançado” recolhido | JSON sempre visível, nomes de serviços e atributos no uso comum |
| Atualizações | Grupos do sistema e apps; checagem, resultado e ação segura | Saída de terminal, comandos `sudo`, linhas brutas como conteúdo principal |
| Tela e brilho (nova) | Acesso por Configurações/Exibição; slider e valor; relação com modo GPU; link GameVisual | Não criar controle duplicado em Home/Bateria |

### Textos amigáveis recomendados

- “Painel conectado à RTX” em vez de “MUX em dGPU”.
- “RTX disponível para jogos” em vez de “modo híbrido/cardwire”.
- “Economia máxima da RTX” em vez de “D3cold”.
- “Requer reinicialização para entrar em vigor” em vez de “Eco no boot não totalmente aplicado”.
- “Não foi possível ler a temperatura” em vez de `0 °C`, `null` ou campo vazio.
- “O serviço de áudio não está respondendo” em vez de nome de daemon.
- “Não foi possível verificar atualizações agora” com botão “Tentar novamente”, em vez de saída de comando.
- Usar concordância natural: “1 atualização disponível” / “3 atualizações disponíveis”; evitar `atualização(ões)`.

---

## 6. Regras de UX para não especialistas

1. **Explique antes de aplicar.** Para cada modo, uma frase de benefício e uma de consequência.
2. **Só confirme ações relevantes.** Ultimate ao vivo e Eco no boot pedem confirmação; GameVisual não precisa; perfil normal pode aplicar diretamente.
3. **Confirmação específica, não genérica.** Para MUX, dizer que a tela pode piscar, pedir para salvar e explicar a regra de suspensão. Para Eco no boot, dizer que a RTX ficará bloqueada após reiniciar e como desfazer.
4. **Não apresentar estado pendente como concluído.** “Ativado para a próxima inicialização” difere de “economia máxima ativa agora”.
5. **Erro deve ter causa provável e próximo passo.** Ex.: “Não foi possível trocar o painel. Volte ao Standard e tente novamente”; incluir detalhes técnicos só em “Ver detalhes”.
6. **Sem números falsos.** Indisponível é diferente de zero; estimativa não é medição; leituras precisam mostrar quando foram atualizadas.
7. **Não bloquear interface sem explicação.** Busy state no botão em ação, progresso e cancelamento quando seguro. Desabilitados devem ter razão acessível por tooltip/descrição.
8. **Acessibilidade:** navegação completa por teclado, foco claro, rótulos para leitores de tela, área de clique confortável, cor não ser a única diferença e preferência por contraste/movimento reduzido.
9. **Consistência:** mesmos nomes dos modos e mesmos estados em Home, GPU e Bateria. Um controle duplicado reflete a mesma configuração.
10. **Técnico sob demanda:** seção “Avançado” recolhida, texto “para suporte técnico”; incluir copiar detalhes e preservar privacidade. Não mostrar JSON, paths, nomes de atributo ou comandos no fluxo principal.
11. **Atualização segura:** indicar fonte, quantidade e se exige reinício/autenticação; nunca sugerir BIOS via atualização geral do Linux sem suporte validado.
12. **Linguagem local:** português do Brasil, frases curtas e consistentes. Usar “ventoinha”, “na tomada”, “microfone”, “tela” e “perfil”.

---

## 7. Checklist de avaliação lado a lado

Ao comparar screenshots do Armoury Crate com o TUF Control, usar a mesma resolução e proporção de janela e verificar:

- [ ] Fundo, superfícies e contraste geral transmitem o mesmo ambiente escuro sem preto chapado?
- [ ] O vermelho de destaque tem intensidade e frequência parecidas, sem transformar cada card em uma cor diferente?
- [ ] Sidebar, alinhamento de cabeçalho, largura de conteúdo e respiros parecem parte da mesma família desktop?
- [ ] Títulos, subtítulos, descrições e valores têm hierarquia e densidade coerentes?
- [ ] Cards têm bordas, cantos, padding e alturas consistentes?
- [ ] Botões têm estados normal, hover, foco, pressionado, desabilitado e busy bem distinguíveis?
- [ ] A seleção ativa se reconhece de relance sem depender apenas de cor?
- [ ] Home apresenta dispositivo e poucos indicadores, em vez de ser uma tela de telemetria?
- [ ] GPU/MUX apresenta os três modos como escolhas de igual importância, com estado e consequência claros?
- [ ] GameVisual tem previews legíveis e uma ação óbvia por perfil?
- [ ] Desempenho separa escolha de perfil de leituras térmicas?
- [ ] Áudio deixa claro saída, microfone, bypass e indisponibilidade de serviço?
- [ ] Bateria comunica carga, política e economia da RTX sem expor estados de kernel?
- [ ] Sistema mantém diagnóstico técnico fora da superfície principal?
- [ ] Atualizações diferenciam sistema/app e não parecem um terminal embutido?
- [ ] Brilho não aparece na Home nem em Bateria; está acessível no hub secundário Tela e brilho?
- [ ] Layout reflowa para janela estreita sem cortes, rolagem horizontal ou botões inacessíveis?
- [ ] A interface mantém legibilidade em escala do sistema 100–150% e com fontes diferentes?
- [ ] Nenhum asset, logo ou marca ASUS/Dolby foi improvisado de forma enganosa?

### Referências locais (capturas atuais)

- `docs/img/tuf-control-visao-geral.png`
- `docs/img/tuf-control-gpu-mux.png`
- `docs/img/tuf-control-desempenho.png`
- `docs/img/tuf-control-gamevisual.png`
- `docs/img/tuf-control-audio.png`
- `docs/img/tuf-control-tela-brilho.png`
- `ui/qml/Main.qml` e componentes em `ui/qml/`

Estas capturas mostram a UI do TUF Control depois da implementação deste
documento. Para fidelidade comparativa, capturar também telas reais da mesma
versão/modelo do Armoury Crate que orientará o design e anotar versão,
resolução e funcionalidades disponíveis. Ajustar as aproximações deste
documento com base nessas capturas antes de perseguir fidelidade de pixel.
