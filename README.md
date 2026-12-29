# OPEN DRIVE

Um sandbox de direção relaxante para navegador, feito em **Godot 4.8 stable**
(GDScript tipado, renderer Compatibility / WebGL2, export Web single-threaded).
Escolha a região, o clima, a hora do dia e o carro — e dirija sem pressa por
estradas tranquilas, com trânsito leve, sem disputa, sem contratos, sem
progressão. Bater forte quebra o carro, mas **R** conserta e devolve à pista.

## O que há no jogo (0.3.0)

- **Três regiões** com paletas próprias de terreno, vegetação e casario, e
  atmosfera/clima sugeridos: **Vale Sereno** (colinas verdes, vila de telhados
  vermelhos, lagoa), **Alta Montanha** (pinhos, casas de madeira, neblina e
  neve) e **Costa Dourada** (campos dourados, casas caiadas, terracota).
- **Quatro carros**: cupê, picape, hatch e van — carrocerias procedurais, com
  interior visível, rodas modeladas, faróis e lanternas; escolha no menu
  inicial (ou `--car=<id>`).
- **Clima** com transições suaves: limpo, chuva e neve. A chuva escurece e
  espelha o asfalto, cresce as poças e levanta respingo; a neve cobre o chão,
  esbranquiça a pista e reduz a aderência (asfalto seco 1,0; molhado 0,72;
  poça 0,70; neve 0,46 — no mesmo teste de 2 s o carro faz 37, 36 e 23 km/h e
  ainda esterça normalmente).
- **Cinco perfis de atmosfera** — manhã, dourada, nublado, crepúsculo e noite —
  com tonemap ACES, glow, névoa de profundidade, color grading em camada
  própria (atrás do HUD) e janelas emissivas à noite (alinhadas aos vidros
  reais das casas). Faróis e lanternas acendem à noite, no crepúsculo, com tempo
  fechado e na frenagem.
- **Trânsito leve**: 4 carros de IA no laço asfaltado, cada um na sua faixa,
  que freiam atrás de você (e entre si) e retomam quando o caminho abre. Eles
  colidem de verdade, mas de forma tolerante — empurram, não travam o jogo.
- **Dano progressivo**: saúde de 100 a 0 conforme a pancada; retrovisores,
  acessório do teto, para-choques e escapamento soltam como destroços físicos;
  o carro perde potência, ganha puxada na direção e limite de velocidade, e um
  carro destruído ainda roda devagar. **R repara** e devolve à estrada; o HUD
  mostra a barra de dano.
- **Acessibilidade e leitura**: a barra do HUD lista **F4 (clima)** e
  **F6 (atmosfera)**, e um aviso rápido de primeira partida lembra as teclas
  (incluindo F3, telemetria).
- **Vila nível 2**: dez casas em três estilos, capela, praça com fonte, muros,
  cercas, postes, guardrails, guias, sarjetas, faixas, bueiro de pedra com
  riacho e texturas procedurais geradas em runtime e cacheadas.
- **Física própria e progressiva**: `RigidBody3D` + 4 raycasts de suspensão,
  barra estabilizadora, curva de pneu com queda suave depois do pico, círculo
  de atrito contínuo, transferência de carga, suspensão filtrada (sem tremer
  no terreno facetado de 60 Hz) e **interpolação de física** ligada (movimento
  suave acima de 60 FPS). A aderência muda por superfície (asfalto, molhado,
  terra, grama, lama, poça, neve).

## Como jogar

Abra o jogo, escolha região, clima, hora do dia e carro no cartão inicial e
pressione **Dirigir** (ou simplesmente comece a dirigir: o cartão some ao
primeiro comando). A estrada asfaltada forma um laço; uma trilha de terra cruza
o vale e outra sobe até o mirante. Cones, barris, caixas, fardos de feno e
barreiras podem ser derrubados, e as poças diminuem a aderência.

| Ação | Teclado |
| --- | --- |
| Acelerar / frear / ré | **W S** ou **↑ ↓** |
| Dirigir | **A D** ou **← →** |
| Freio de mão | **Espaço** |
| Voltar para a estrada mais próxima e reparar o carro | **R** |
| Alternar câmera (perseguidora, ampla, capô) | **C** |
| Pausa (voltar à estrada, reiniciar, restaurar cenário, volume) | **Esc** ou **P** |
| Silenciar | **M** |
| Telemetria | **F3** |
| Alternar clima (limpo, chuva, neve) | **F4** |
| Alternar atmosfera (manhã, dourada, nublado, crepúsculo, noite) | **F6** |

Em telas sensíveis ao toque aparecem botões de direção, acelerador, freio e
freio de mão.

## Rodar localmente

Requer o **Godot 4.8 stable** com os templates de exportação 4.8 instalados.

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
godot --headless --path . test/drive_runner.tscn
godot --headless --path . test/props_runner.tscn
godot --headless --path . test/audio_runner.tscn
godot --headless --path . test/atmosphere_runner.tscn
godot --headless --path . test/weather_runner.tscn
godot --headless --path . test/region_runner.tscn
godot --headless --path . test/traffic_runner.tscn
godot --headless --path . test/damage_runner.tscn

# Probes que precisam de janela real
godot --path . --resolution 1280x720 test/perf_runner.tscn
godot --path . --resolution 1280x720 test/capture_runner.tscn -- --out=C:/tmp/shot_%d.png --car=hatch
godot --path . --resolution 1280x720 test/atmosphere_capture_runner.tscn -- --out=C:/tmp/atm/ --mode=after

python tools/validate.py
```

Cada runner imprime `*_FAILURES=N` e sai com código diferente de zero quando
algo falha. Os sons são gerados offline por `python tools/generate_audio.py`
(12 WAVs, 16-bit mono, 22,05 kHz). Argumentos de linha de comando do jogo:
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
executável único (testado abrindo e fechando sem erros).

## Estrutura

```text
scenes/
  main.tscn                 # cena principal: World, Car, Damage, Traffic, CameraRig, FX, Weather, UI
  car.tscn                  # RigidBody3D do carro + colisão + Model
scripts/
  main.gd                   # fluxo do jogo, inputs, menu inicial, pausa, câmera, luzes, áudio
  drive/car.gd              # física raycast: suspensão, motor, pneus, derrapagem, estado de dano
  drive/car_model.gd        # carrocerias procedurais (cupê, picape, hatch, van), peças destacáveis, rodas e lâmpadas
  drive/damage.gd           # saúde, limiares de peças, destroços e penalidades progressivas
  traffic/traffic_system.gd # carros de IA seguindo as splines com espaçamento e frenagem
  camera/chase_camera.gd    # perseguidora com mola, FOV por velocidade e anti-travessia
  world/world.gd            # terreno, lagoa, luz/céu/névoa, região, superfícies, poças e reset
  world/region.gd           # presets das três regiões (paletas, clima e atmosfera padrão)
  world/atmosphere.gd       # perfis de atmosfera, transições, brilho de janelas noturno
  world/color_grade.gd      # CanvasLayer de color grading (atrás do HUD) + shader
  world/road_network.gd     # estradas por spline, curbs, faixas, guardrails, bueiro e colisão
  world/scenery.gd          # árvores, arbustos, pedras, juncos e nuvens (MultiMesh)
  world/buildings.gd        # vila, capela, praça, muros, cercas e placas
  world/props.gd            # cones, barris, caixas, feno, barreiras e poças
  weather/weather_system.gd # chuva, neve, respingo, cobertura de neve e aderência
  fx/drive_fx.gd            # poeira, fumaça, respingo e marcas de derrapagem
  ui/hud.gd, ui/pause_menu.gd, ui/start_menu.gd
  art/mesh_kit.gd           # caixas chanfradas procedurais com cache
  art/mesh_merge.gd         # junta primitivas com cor por vértice
  art/proc_tex.gd           # texturas procedurais 128 px e materiais compartilhados
autoload/
  settings.gd               # preferências persistentes (áudio, câmera, região/clima/hora/carro)
  l10n.gd                   # PT-BR / EN
  audio_manager.gd          # loops (motor, vento, derrapagem, cascalho, ambiente, chuva, neve) e SFX
  debug_overlay.gd          # F3
audio/                      # 12 WAVs sintetizados (16-bit mono, 22.05 kHz)
test/                       # 13 runners headless, probe de performance e capturas visuais
tools/                      # generate_audio.py, validate.py, serve_web.py
CREDITS.md, docs/ORIGINALITY.md
```

## Decisões técnicas

- **Física própria em vez de `VehicleBody3D`.** Um spike comparou as duas
  abordagens em bancada headless: o modelo com `RigidBody3D` + 4 raycasts de
  suspensão entrega curva estável, deriva progressiva e aderência por
  superfície; o `VehicleBody3D` dava ~2,17 g e pião de ~93° no freio de mão.
  Na 0.3.0 a curva de pneu virou progressiva (sobe até o pico e cai 28% em vez
  de cortar no limite), entrou barra estabilizadora nos dois eixos, círculo de
  atrito suave, frenagem sem travar as rodas e normal de contato filtrada por
  roda. Medido no `physics_runner`: 0–100 em 7,4 s; 80→0 em 25,5 m; 0,95 g a
  60 km/h; freio de mão a 60 km/h fica em ~20° de deriva (era 53° e pião); 100
  km/h reto em 4 s com as 4 rodas no chão e zero contatos.
- **Interpolação de física.** A física roda a 60 Hz e a renderização passa
  disso; `physics/common/physics_interpolation` está ligado para o carro e a
  câmera não tremerem ("flicks") em telas de 90–144 Hz. Teleportes usam
  `reset_physics_interpolation()`.
- **Chão exato.** `terrain_height()` interpola o triângulo exato da malha
  (mesma diagonal do `_build_terrain`), então props, árvores e poças assentam
  no chão visível — `world_runner` confere desvio 0,0000 m e 0 props flutuando.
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
- **Trânsito barato.** Cada carro de IA é um `RigidBody3D` cinemático com uma
  malha única colorida por vértice e rodas compartilhadas: ~8 draw calls por
  carro. Eles seguem a spline por comprimento de arco na faixa da direita, com
  alvo de velocidade por distância (freiam atrás do jogador e entre si) e
  retomam quando o caminho abre. Somam ~32 draw calls no pior caso.
- **Visual low-poly coerente.** Um material com cor por vértice é compartilhado
  por construções, vegetação, props e faixas; árvores/arbustos/pedras/nuvens
  usam MultiMesh; ruas, calçadas e construções usam texturas procedurais
  (`ProcTex`) e o clima controla o tom do asfalto/terra/ombro em materiais
  dedicados.
- **Atmosfera e pós-processamento.** `scripts/world/atmosphere.gd` concentra
  cinco perfis nomeados (`morning`, `golden`, `overcast`, `dusk`, `night`) com
  transição suave via `apply_profile(nome, instant)`/`cycle_profile()`; o mundo
  usa o perfil padrão da região (dourada no Vale Sereno) e **F6** alterna para
  teste. O Compatibility/WebGL2 do 4.8 entrega ACES, glow, ajustes de
  cor/saturação, névoa de profundidade e sombras de dois splits (quatro splits
  custam ~155 draw calls a mais).
- **Áudio sintetizado offline.** `tools/generate_audio.py` gera os 12 WAVs; em
  runtime só há `AudioStreamWAV` em loop com pitch/volume do motor, derrapagem,
  vento, chuva e neve; o desbloqueio acontece no primeiro gesto do usuário.
- **Reaproveitamento do CRASHWORKS.** `MeshKit`, o padrão de áudio importado +
  unlock, a paleta de materiais e o `tools/serve_web.py`; o resto foi removido
  e o histórico Git preserva. `CREDITS.md` e `docs/ORIGINALITY.md` registram que
  nada foi copiado de terceiros (ressalva: o nome "OPEN DRIVE" colide com a
  marca ASAM OpenDRIVE® — verifique marca/domínio antes de publicação pública).

## Limites reais de validação

O export Web é exercitado em **Chrome headless (WebGL2/SwiftShader)** em
1280×720 e 900×600: carrega sem exceções, inicia, dirige com teclado simulado,
troca câmera, redimensiona, pausa, silencia e reinicia. Ainda **não** foram
verificados: ouvir o áudio em aparelho real, controles touch em celular/tablet,
FPS em GPU integrada de celular, Firefox e Safari. FPS no probe de janela fica
em ~100 na máquina de desenvolvimento, mas o teste de navegador usa renderização
por software e serve só para conferir comportamento, não desempenho.

Detalhes e evidências ficam em `VALIDATION.md`.
