# OPEN DRIVE

Um sandbox de direção relaxante para navegador, feito em **Godot 4.8 stable**
(GDScript tipado, renderer Compatibility / WebGL2, export Web single-threaded).
Escolha a região, o clima, a hora do dia e o carro — e dirija sem pressa por
uma estrada que **não termina**, com trânsito leve, sem disputa, sem contratos e
sem progressão. Bater forte quebra o carro, mas **R** conserta e devolve à pista.
Deslizar de lado rende pontos de deslize, sem punição.

## O que há no jogo (0.9.0)

- **Rodovia de verdade no mesmo mundo**: a partir de ~2 km do início a estrada
  alarga numa rodovia dividida — duas faixas por sentido, canteiro central de
  concreto, acostamento, guard-rail, postes, passarelas, viaduto, semáforos,
  posto policial e viaturas com giroflex no trânsito. O mapa **Rodovia** é o
  atalho que já começa dentro dela.
- **Amassado real**: as batidas afundam a lataria (vértices deslocados com
  queda suave e perda de volume, acumulando) e portas/capô/capota só se
  desprendem quando a saúde daquela peça chega ao chão. O casco de colisão
  fecha o carro inteiro, sem frestas, e o interior é fechado.
- **Motor e impacto**: motor em duas camadas (grave/agudo) seguindo rotação,
  carga e marcha, impacto de lataria com variações (thud/bump/metal) e whoosh
  no turbo; o ambiente sonoro continua desligado.
- **Pilotagem com peso**: esterço progressivo com retorno natural, pedais
  suaves, câmbio com histerese e queda de torque na troca, turbo que dá tração
  nas rodas motrizes, fumaça de pneu/escapamento e chamas no escape.
- **HUD direto**: botões Clima, Hora, Carro e Mapa no topo (**F4 F6 F7 F8**),
  com modo **Auto** para clima e hora do dia que ciclam sozinhos.
- **Eventos aleatórios**: a cada 1–2 minutos o trânsito entra em "TODO MUNDO DE
  F1" ou "TODO MUNDO NO DRIFT" por ~20 s, com aviso no HUD.
- **Rodovia lotada com 14 carros** no mapa Rodovia; a rodovia por distância
  recebe a viatura de polícia quando você entra nela.

- **Trânsito contínuo e sem sustos**: carro ultrapassado sai de vista e volta à
  frente a 430 m com fade de 1,1 s; quem está à frente mantém o cruzeiro base
  (você alcança), quem está atrás acelera para acompanhar. A **Rodovia lotada**
  tem 14 carros em duas faixas e um aviso no HUD confirma o mapa escolhido.
- **Oficinas na estrada**: a cada ~1,6 km aparece um posto de serviço (pátio,
  cobertura, elevador e placa); parar no pátio com o carro conserta tudo com
  aviso e cooldown de 25 s.
- **Garagem / tunagem** no menu de pausa: tinta (6 cores ou original), motor
  (Econômico / Normal / Esportivo) e turbo (Leve / Padrão / Alto), salvos em
  `Settings` e aplicados na hora na física e no turbo.
- **Pontos por velocidade**: acima de 95 km/h sustentados um combo de velocidade
  sobe com o tempo e com o excedente de velocidade, banca depois de 1 s abaixo
  do limiar, aparece no HUD e tem recorde próprio salvo.
- **Trânsito vivo**: o cruzeiro acompanha a velocidade do jogador (82%), quem
  fica para trás acelera para alcançar e ninguém nasce na frente da câmera; a
  **Rodovia lotada** tem 14 carros em duas faixas (16 vagas de tráfego), pista
  de 12,8 m com faixas pintadas.
- **HUD limpo**: uma única leitura de velocidade no cluster (arco de rotações
  com ponteiro, número grande, km/h), marcha em pílula própria dimensionada
  pelo texto e barra TURBO com legenda e marcas de quarto; nada corta em
  900×600.
- **Cenário refinado**: pinheiros em quatro camadas com tronco afilado,
  folhosas com copa em blocos e galhos, arbustos, pedras, tufos de grama e
  postes de luz com cruzeta; casas com beiral, cumeeira, rodapé de pedra,
  janelas com moldura e veneziana (um ou dois pavimentos), porta com batente e
  degrau, varanda coberta e chaminé.
- **Picape corrigida**: a L200 agora enfrenta o sentido certo (o par de rodas
  dianteiro é definido no config e o eixo é validado no estúdio).
- **Câmera com o mouse** (0.7.1): arrastar com o botão direito ou esquerdo gira
  a câmera em volta do carro (yaw e altura limitados) e a roda aproxima ou
  afasta; depois de ~1,6 s sem mexer, ou ao acelerar, ela volta sozinha para
  trás do carro. Na câmera de capô o mouse não interfere.
- **Carros de artista (CC-BY 3.0)** para cupê, picape e hatch (Challenger do
  Grzybek, L200 do Muhammad Reyhan, Sports Hatchback do ReppenThe303, via Poly
  Pizza) refeitos por `scripts/drive/artist_kit.gd` nos entre-eixos, bitola e
  raio de roda do jogo, com a pintura trocável e créditos no `CREDITS.md`; a van
  segue no Kenney Car Kit (CC0).
- **Amassado e painéis que soltam**: cada batida empurra os vértices da
  lataria para dentro em volta do impacto e regenera as normais; portas, capô e
  tampa traseira viram destroços físicos em limiares de saúde, e **R** devolve
  tudo (malha e peças).
- **Três mapas** no menu inicial: **Estrada aberta** (padrão), **Rodovia
  lotada** (pista de 12,8 m, 12 carros em duas faixas, cruzeiro mais rápido) e
  **Estrada de terra** (pista sem faixas, chão de terra, menos trânsito). Também
  por `--map=<open|highway|dirt>`.
- **Trânsito sem nascer na frente**: quem fica para trás acelera para alcançar
  em vez de reaparecer à frente da câmera.
- **Motor e ambiente**: rotação casada com a velocidade e com a troca de
  marchas (com queda de pitch no câmbio); o leito constante de ambiente foi
  removido (o vento já acompanha a velocidade).
- **Painel de corrida redesenhado**: arco de rotações com ponteiro, velocidade
  no centro, marcha em pílula separada e barra TURBO com legenda.
- **Terreno com detalhe**: shader de chão com ruído macro/médio/fino, variação
  de cor, roughness e relevo falso, para o chão sair do aspecto de plástico.
- **Streaming sem pop-in**: os chunks são montados à frente do trajeto (faixa
  de 3 chunks na direção em que você está dirigindo, pontuada pelo ângulo de
  câmera), a camada de nuvens cobre 1,6 km e faz *wrap* com deriva e fade em
  vez de piscar, o trânsito recicla 240 m à frente / 200 m atrás e a câmera
  segue a transformação interpolada do carro com acompanhamento vertical
  amortecido.
- **Vilas, fazendas e marcos**: a cada ~720 m (jitter de ±140 m) aparece um
  conjunto determinístico conforme o bioma — casas com porta, telhado, chaminé
  e janelas, celeiro e silo no vale e na montanha, moinho de vento na costa,
  cercas ao longo do pátio — com colisão própria. As janelas ficam no mesmo
  mesh do marco (um draw por marco) e acendem quentes à noite pelo shader.
- **Direção e pedais mais macios**: curva de entrada do volante, acelerador e
  freio com rampa (sem "on/off"), freio-motor, assistência de contra-esterço,
  câmbio com marchas visíveis e retorno ao centro suave; a suspensão filtra o
  terreno e a câmera não treme mais.
- **Turbo de corrida (Shift) e HUD de painel**: barra de turbo que enche
  dirigindo e gasta em rajada (mais torque e FOV mais aberto), arco de
  rotações com ponteiro, número de marcha e barra de boost no canto inferior
  direito. Botão de turbo também aparece no toque.
- **Carros com mais detalhe**: sobre o Kenney Car Kit (CC0) entraram spoiler,
  barra de luzes, difusor, saias laterais e maçanetas, mantendo o mesmo custo
  de malha por carro.
- **Mundo infinito em chunks**: a estrada é uma curva analítica que nunca acaba
  (varia suave em z, sem emenda nem cerca), e o terreno, a vegetação e a
  colisão são gerados em chunks de 96 m (grade 16×16) em volta do carro, com
  anel de raio 2 — no máximo 25 chunks carregados, um construído por frame.
  Dirigir para qualquer lado encontra mundo novo, não um mapa que se repete.
- **Regiões viram biomas de verdade**: **Vale Sereno** (colinas verdes, pinheiros
  e folhosas), **Alta Montanha** (relevo alto, pinheiros, neblina e neve) e
  **Costa Dourada** (campos dourados, relevo baixo). A região escolhida no menu é
  só o ponto de partida: os biomas se misturam de forma contínua e mudam o
  terreno, as cores e as árvores pelo caminho.
- **Quatro carros** com modelos Kenney Car Kit 3.1 (CC0): cupê, picape, hatch e
  van — malhas low-poly reais, com rodas, faróis e lanternas; escolha no menu
  inicial (ou `--car=<id>`).
- **Clima** com transições suaves: limpo, chuva e neve. A chuva escurece e
  espelha o asfalto, cresce as poças e levanta respingo; a neve cobre o chão,
  esbranquiça a pista e reduz a aderência (asfalto seco 1,0; molhado 0,72;
  poça 0,70; neve 0,46 — no mesmo teste de 2 s o carro faz 37, 36 e 23 km/h e
  ainda esterça normalmente).
- **Cinco perfis de atmosfera** — manhã, dourada, nublado, crepúsculo e noite —
  com tonemap ACES, glow, névoa de profundidade, color grading em camada
  própria (atrás do HUD) e uma camada de nuvens low-poly que acompanha o carro.
  Faróis e lanternas acendem à noite, no crepúsculo, com tempo fechado e na
  frenagem.
- **Trânsito leve**: 4 carros de IA na faixa da direita da estrada infinita,
  que freiam atrás de você (e entre si), retomam quando o caminho abre e voltam
  para perto quando ficam para trás. Eles colidem de verdade, mas de forma
  tolerante — empurram, não travam o jogo.
- **Deslize com pontos**: enquanto o carro desliza de lado acima de ~22 km/h e
  ~9° de deriva, um combo sobe de multiplicador (até ×5); ele fica vivo por
  1,1 s depois do fim do deslize e então entra no total da sessão. O HUD mostra
  o combo ao vivo e o melhor total fica salvo.
- **Dano progressivo**: saúde de 100 a 0 conforme a pancada; retrovisores,
  acessório do teto, para-choques e escapamento soltam como destroços físicos;
  o carro perde potência, ganha puxada na direção e limite de velocidade, e um
  carro destruído ainda roda devagar. **R repara** e devolve à estrada; o HUD
  mostra a barra de dano.
- **Acessibilidade e leitura**: a barra do HUD lista **F4 (clima)** e
  **F6 (atmosfera)**, e um aviso rápido de primeira partida lembra as teclas
  (incluindo F3, telemetria).
- **Física própria e progressiva**: `RigidBody3D` + 4 raycasts de suspensão,
  barra estabilizadora, curva de pneu com queda suave depois do pico, círculo
  de atrito contínuo, transferência de carga, suspensão filtrada (sem tremer
  no terreno facetado de 60 Hz) e **interpolação de física** ligada (movimento
  suave acima de 60 FPS). A aderência muda por superfície (asfalto, molhado,
  terra, grama, lama, poça, neve).
- **Áudio gravado, licenças abertas**: os 12 WAVs são gravações/amostras CC0
  (derrapagem CC-BY 3.0), registradas em `CREDITS.md`; o motor, a derrapagem e
  o ambiente respondem a velocidade, superfície e clima.

## Como jogar

Abra o jogo, escolha região, clima, hora do dia e carro no cartão inicial e
pressione **Dirigir** (ou simplesmente comece a dirigir: o cartão some ao
primeiro comando). A estrada asfaltada segue para sempre: siga em frente e o
bioma, o relevo e a vegetação mudam aos poucos. Cones, barris, caixas, fardos
de feno e barreiras ficam às margens logo à frente do início e podem ser
derrubados; as poças diminuem a aderência. Puxar o freio de mão numa curva
rende pontos de deslize.

| Ação | Teclado |
| --- | --- |
| Acelerar / frear / ré | **W S** ou **↑ ↓** |
| Dirigir | **A D** ou **← →** |
| Turbo (rajada) | **Shift** |
| Girar a câmera ao redor do carro (arrastar) e aproximar/afastar (roda) | **Mouse** (botão direito ou esquerdo + roda) |
| Freio de mão | **Espaço** |
| Voltar para a estrada mais próxima e reparar o carro | **R** |
| Alternar câmera (perseguidora, ampla, capô) | **C** |
| Pausa (voltar à estrada, reiniciar, restaurar cenário, volume) | **Esc** ou **P** |
| Silenciar | **M** |
| Telemetria | **F3** |
| Alternar clima (limpo, chuva, neve) | **F4** |
| Alternar atmosfera (manhã, dourada, nublado, crepúsculo, noite) | **F6** |
| Alternar carro | **F7** |
| Alternar mapa (aberto, rodovia, terra) | **F8** |
| Clima / Hora / Carro / Mapa também nos botões do topo do HUD | **clique** |

Em telas sensíveis ao toque aparecem botões de direção, acelerador, freio e
freio de mão.

## Rodar localmente

Requer o **Godot 4.8 stable** com os templates de exportação 4.8 instalados.

No **Linux**, baixe o binário do Godot 4.8 stable (`Godot_v4.8-stable_linux.x86_64`),
deixe-o no `PATH` como `godot` (ou use o caminho completo) e rode os mesmos
comandos desta seção — o projeto não tem nenhuma dependência de Windows:

```bash
git clone https://github.com/omurilomota/CRASHWORKS.git
cd CRASHWORKS
godot --headless --path . --import     # primeira vez: importa modelos e áudio
godot --path .                         # abre o jogo
```

```bash
# Abrir no editor e pressionar F5 (cena principal: scenes/main.tscn)
godot --path .

# Importar e rodar os testes headless
godot --headless --path . --import
godot --headless --path . test/car_runner.tscn
godot --headless --path . test/car_model_runner.tscn
godot --headless --path . test/car_styles_runner.tscn
godot --headless --path . test/physics_runner.tscn
godot --headless --path . test/world_runner.tscn
godot --headless --path . test/infinite_world_runner.tscn
godot --headless --path . test/infinite_probe_runner.tscn
godot --headless --path . test/drive_runner.tscn
godot --headless --path . test/props_runner.tscn
godot --headless --path . test/audio_runner.tscn
godot --headless --path . test/atmosphere_runner.tscn
godot --headless --path . test/weather_runner.tscn
godot --headless --path . test/region_runner.tscn
godot --headless --path . test/traffic_runner.tscn
godot --headless --path . test/damage_runner.tscn
godot --headless --path . test/drift_runner.tscn
godot --headless --path . test/landmark_runner.tscn
godot --headless --path . test/boost_runner.tscn
godot --headless --path . test/map_runner.tscn
godot --headless --path . test/bench_infinite_headless.tscn

# Probes que precisam de janela real
godot --path . --resolution 1280x720 test/perf_runner.tscn
godot --path . --resolution 1280x720 test/bench_infinite_window.tscn
godot --path . --resolution 1280x720 test/capture_runner.tscn -- --out=C:/tmp/shot_%d.png --car=hatch
godot --path . --resolution 1280x720 test/atmosphere_capture_runner.tscn -- --out=C:/tmp/atm/ --mode=after

python tools/validate.py
```

Cada runner imprime `*_FAILURES=N` e sai com código diferente de zero quando
algo falha. Argumentos de linha de comando do jogo:
`--weather=<clear|rain|snow>` (com `--weather-strength=0..1`, `--weather-snap`),
`--region=<vale_sereno|alta_montanha|costa_dourada>` e
`--car=<coupe|pickup|hatch|van>`.

## Export

```bash
mkdir -p build
godot --headless --path . --export-release "Web" build/index.html
python tools/serve_web.py build 8123
# abrir http://127.0.0.1:8123/index.html

mkdir -p build/windows
godot --headless --path . --export-release "Windows Desktop" build/windows/open_drive.exe
```

O preset `Web` usa `variant/thread_support=false`, Compatibility/WebGL2 e
`html/canvas_resize_policy=2`. O servidor local entrega `application/wasm` e
não precisa de COOP/COEP. O preset `Windows Desktop` embute o pck e gera um
executável único.

## Estrutura

```text
scenes/
  main.tscn                 # cena principal: World, Car, Damage, Traffic, CameraRig, FX, Weather, UI
  car.tscn                  # RigidBody3D do carro + colisão + Model
scripts/
  main.gd                   # fluxo do jogo, inputs, menu inicial, pausa, câmera, luzes, áudio
  drive/car.gd              # física raycast: suspensão, motor, pneus, derrapagem, estado de dano
  drive/car_model.gd        # carro montado a partir dos GLBs do Kenney Car Kit, peças e rodas
  drive/car_kit.gd          # carrega/cozinha as malhas do kit (CC0)
  drive/damage.gd           # saúde, limiares de peças, destroços e penalidades progressivas
  drive/drift_score.gd      # combo de deslize, multiplicador, total e recorde
  traffic/traffic_system.gd # carros de IA seguindo a estrada infinita com espaçamento e frenagem
  camera/chase_camera.gd    # perseguidora com mola, FOV por velocidade e anti-travessia
  world/world.gd            # DriveWorld: stream de chunks, céu/luz/névoa, nuvens, clima, poças e reset
  world/infinite/           # mundo infinito: estrada analítica, biomas, chunks e proxy de estrada
  world/region.gd           # presets das três regiões (paletas, clima e atmosfera padrão)
  world/atmosphere.gd       # perfis de atmosfera, transições, cor das nuvens e brilho de janelas
  world/color_grade.gd      # CanvasLayer de color grading (atrás do HUD) + shader
  world/props.gd            # cones, barris, caixas, feno, barreiras e poças
  weather/weather_system.gd # chuva, neve, respingo, cobertura de neve e aderência
  fx/drive_fx.gd            # poeira, fumaça, respingo e marcas de derrapagem
  ui/hud.gd, ui/pause_menu.gd, ui/start_menu.gd
  art/mesh_kit.gd           # caixas chanfradas procedurais com cache
  art/mesh_merge.gd         # junta primitivas com cor por vértice
  art/proc_tex.gd           # texturas procedurais 128 px e materiais compartilhados
models/cars/kenney/         # Kenney Car Kit 3.1 (CC0) + License.txt
autoload/
  settings.gd               # preferências persistentes (áudio, câmera, região/clima/hora/carro, recorde de deslize)
  l10n.gd                   # PT-BR / EN
  audio_manager.gd          # loops (motor, vento, derrapagem, cascalho, ambiente, chuva, neve) e SFX
  debug_overlay.gd          # F3
audio/                      # 12 WAVs CC0/CC-BY
docs/research/infinite-world.md  # blueprint medido do mundo infinito
test/                       # 15 runners headless, probes de performance, bench e capturas
tools/                      # generate_audio.py, validate.py, serve_web.py
CREDITS.md, docs/ORIGINALITY.md
```

## Decisões técnicas

- **Mundo infinito em vez de mapa maior.** A estrada é `x(z)` — soma de três
  senos com derivada analítica — e o relevo é avaliado por função; nada é
  guardado em memória além dos chunks vivos. O blueprint medido em
  `docs/research/infinite-world.md` (chunks de 64 m, `HeightMapShape3D`,
  `FastNoiseLite`) foi adaptado para chunks de 96 m com grade 16×16, colisão
  `HeightMapShape3D` e uma construção por frame: ~1,3 ms de mediana por chunk,
  pior frame da troca de anel bem abaixo de 1 s, 25 chunks e ~343 draw calls
  no pior caso em janela real. A malha do terreno usa o mesmo valor da função de
  altura, então carro, props e árvores pisam onde a malha aparece.
- **Regiões como biomas.** `biome_field.gd` decide o peso de cada bioma por
  ruído de baixa frequência; os pesos interpolam paleta, altura e densidade de
  vegetação, então a paisagem muda de verdade enquanto se dirige. A região do
  menu apenas escolhe o `z` inicial onde aquele bioma aparece.
- **Física própria em vez de `VehicleBody3D`.** Um spike comparou as duas
  abordagens em bancada headless: o modelo com `RigidBody3D` + 4 raycasts de
  suspensão entrega curva estável, deriva progressiva e aderência por
  superfície; o `VehicleBody3D` dava ~2,17 g e pião de ~93° no freio de mão.
  Na 0.3.0 a curva de pneu virou progressiva (sobe até o pico e cai 28% em vez
  de cortar no limite), entrou barra estabilizadora nos dois eixos, círculo de
  atrito suave, frenagem sem travar as rodas e normal de contato filtrada por
  roda. Medido no `physics_runner`: 0–100 em 7,4 s; 80→0 em 25,5 m; 0,95 g a
  60 km/h; freio de mão a 60 km/h fica em ~20° de deriva; 100 km/h reto em 4 s
  com as 4 rodas no chão e zero contatos.
- **Interpolação de física.** A física roda a 60 Hz e a renderização passa
  disso; `physics/common/physics_interpolation` está ligado para o carro e a
  câmera não tremerem ("flicks") em telas de 90–144 Hz. Teleportes usam
  `reset_physics_interpolation()`.
- **Clima em `CPUParticles3D`.** Chuva, neve, respingos e respingo de pneu
  seguem o carro, `local_coords=false`, `fixed_fps=30` e sem sombra; a
  cobertura de neve é uma malha própria. O clima recaptura a base visual quando
  a atmosfera reescreve céu/sol/névoa, então **F4** e **F6** convivem.
- **Dano simples e previsível.** Acima de 160 de impacto a pancada vira dano
  (2–26 por golpe, com cooldown de 0,3 s e peso por tipo: cone 0,55, capotagem
  0,80, trânsito/sólido 1,0); peças caem em 80/70/60/40/30/20; em saúde 0 o
  carro fica com 45% da força, 80% de aderência, puxada de direção e teto de
  58% da velocidade. As peças destacáveis reusam os lotes do corpo, então não
  somam draw calls; destroços são `RigidBody3D` limitados a 4 e removidos após
  14 s.
- **Deslize sem punição.** `DriftScore` mede velocidade e ângulo de deriva das
  rodas no chão, soma pontos por segundo com multiplicador crescente e só
  guarda o total depois do fim do deslize; colisão só encurta a janela de
  graça. O melhor total é salvo em `user://open_drive.cfg`.
- **Trânsito barato.** Cada carro de IA é um `RigidBody3D` cinemático com uma
  malha única colorida por vértice e rodas compartilhadas: ~8 draw calls por
  carro. Eles seguem a estrada por distância z na faixa da direita, com alvo de
  velocidade por distância (freiam atrás do jogador e entre si) e retomam
  quando o caminho abre.
- **Visual low-poly coerente.** Um material com cor por vértice é compartilhado
  por vegetação, pedras e nuvens; o terreno usa cor por vértice vinda da paleta
  do bioma e o asfalto/ombro usam texturas procedurais (`ProcTex`) em materiais
  compartilhados, que o clima tinge.
- **Atmosfera e pós-processamento.** `scripts/world/atmosphere.gd` concentra
  cinco perfis nomeados (`morning`, `golden`, `overcast`, `dusk`, `night`) com
  transição suave via `apply_profile(nome, instant)`/`cycle_profile()`; o mundo
  usa o perfil padrão da região (dourada no Vale Sereno) e **F6** alterna para
  teste. O Compatibility/WebGL2 do 4.8 entrega ACES, glow, ajustes de
  cor/saturação, névoa de profundidade e sombras de dois splits.
- **Assets de terceiros só com licença registrada.** Carros: Kenney Car Kit 3.1
  (CC0). Áudio: gravações CC0, com `skid_loop` CC-BY 3.0. `CREDITS.md` guarda
  origem e licença de cada arquivo; `docs/ORIGINALITY.md` registra a ressalva do
  nome "OPEN DRIVE" (colide com a marca ASAM OpenDRIVE® — verifique
  marca/domínio antes de publicação pública).

## Limites reais de validação

O export Web é exercitado em **Chrome headless (WebGL2/SwiftShader)** em
1280×720 e 900×600: carrega sem exceções, inicia, dirige com teclado simulado,
troca câmera, redimensiona, pausa, silencia e reinicia. Ainda **não** foram
verificados: ouvir o áudio em aparelho real, controles touch em celular/tablet,
FPS em GPU integrada de celular, Firefox e Safari. FPS no probe de janela fica
em ~100 na máquina de desenvolvimento, mas o teste de navegador usa renderização
por software e serve só para conferir comportamento, não desempenho.

Ainda não existem construções, vilas ou marcos no mundo infinito (só estrada,
terreno, vegetação, pedras, props e nuvens), então o brilho de janelas noturno
segue pronto mas sem janelas para iluminar.

Detalhes e evidências ficam em `VALIDATION.md`.
