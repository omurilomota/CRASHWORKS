# OPEN DRIVE

Um sandbox de direção relaxante para navegador, feito em **Godot 4.8 stable**
(GDScript tipado, renderer Compatibility / WebGL2, export Web single-threaded).
Entre em um carrinho baixo-poli e dirija sem pressa por uma pequena região de
colinas, vila, lagoa e estradas de terra — sem disputa, sem contratos, sem
progressão.

## Como jogar

Abra o jogo, clique/toque/pressione uma tecla na tela inicial e comece a
dirigir. A estrada asfaltada forma um laço; uma trilha de terra cruza o vale e
uma trilha sobe até o moinho no mirante. Cones, barris, caixas, fardos de feno
e barreiras podem ser derrubados, e as poças diminuem a aderência e levantam
respingo.

| Ação | Teclado |
| --- | --- |
| Acelerar / frear / ré | **W S** ou **↑ ↓** |
| Dirigir | **A D** ou **← →** |
| Freio de mão | **Espaço** |
| Voltar para a estrada mais próxima | **R** |
| Alternar câmera (perseguidora, ampla, capô) | **C** |
| Pausa (voltar à estrada, reiniciar, restaurar cenário, volume) | **Esc** ou **P** |
| Silenciar | **M** |
| Telemetria | **F3** |
| Alternar atmosfera (dev: manhã, dourada, nublado, crepúsculo, noite) | **F4** |

Em telas sensíveis ao toque aparecem botões de direção, acelerador, freio e
freio de mão. O menu de pausa tem os mesmos comandos e um slider de volume; as
preferências ficam em `user://open_drive.cfg`.

## Rodar localmente

Requer o **Godot 4.8 stable** com os templates de exportação 4.8 instalados.

```bash
# Abrir no editor e pressionar F5 (cena principal: scenes/main.tscn)
godot --path .

# Importar e rodar os testes headless
godot --headless --path . --import
godot --headless --path . test/car_runner.tscn
godot --headless --path . test/car_model_runner.tscn
godot --headless --path . test/world_runner.tscn
godot --headless --path . test/drive_runner.tscn
godot --headless --path . test/props_runner.tscn
godot --headless --path . test/audio_runner.tscn
godot --headless --path . test/atmosphere_runner.tscn

# Probes que precisam de janela real
godot --path . --resolution 1280x720 test/perf_runner.tscn
godot --path . --resolution 1280x720 test/capture_runner.tscn -- --out=C:/tmp/shot_%d.png
godot --path . --resolution 1280x720 test/atmosphere_capture_runner.tscn -- --out=C:/tmp/atm/ --mode=after

python tools/validate.py
```

Cada runner imprime `*_FAILURES=N` e sai com código diferente de zero quando
algo falha. Os sons são gerados offline por `python tools/generate_audio.py`.

## Export Web

```bash
mkdir -p build
godot --headless --path . --export-release "Web" build/index.html
python tools/serve_web.py build 8123
# abrir http://127.0.0.1:8123/index.html
```

O preset `Web` usa `variant/thread_support=false`, Compatibility/WebGL2 e
`html/canvas_resize_policy=2`. O servidor local entrega `application/wasm` e
não precisa de COOP/COEP.

## Estrutura

```text
scenes/
  main.tscn                 # cena principal editável: World, Car, CameraRig, FX, UI
  car.tscn                  # RigidBody3D do carro + colisão + Model
scripts/
  main.gd                   # fluxo do jogo, inputs, pausa, câmera, reset e áudio
  drive/car.gd              # física raycast: suspensão, motor, pneus, derrapagem
  drive/car_model.gd        # carrocerias procedurais (cupê e picape), interior, rodas e lâmpadas
  camera/chase_camera.gd    # perseguidora com mola, FOV por velocidade e anti-travessia
  world/world.gd            # terreno, lagoa, luz/céu/névoa, reset e superfícies
  world/atmosphere.gd       # perfis de atmosfera, transições, brilho de janelas noturno
  world/color_grade.gd      # CanvasLayer de color grading (atrás do HUD) + shader
  world/road_network.gd     # estradas por spline, malhas, faixas e colisão
  world/scenery.gd          # árvores, arbustos, pedras, juncos e nuvens (MultiMesh)
  world/buildings.gd        # vila, celeiro, silo, cercas, placas, praça e moinho
  world/props.gd            # cones, barris, caixas, feno, barreiras e poças
  fx/drive_fx.gd            # poeira, fumaça, respingo e marcas de derrapagem
  ui/hud.gd, ui/pause_menu.gd
  art/mesh_kit.gd           # caixas chanfradas procedurais com cache
  art/mesh_merge.gd         # junta primitivas com cor por vértice
autoload/
  settings.gd               # preferências persistentes
  l10n.gd                   # PT-BR / EN
  audio_manager.gd          # loops (motor, vento, derrapagem, cascalho, ambiente) e SFX
  debug_overlay.gd          # F3
audio/                      # 10 WAVs sintetizados (16-bit mono, 22.05 kHz)
test/                       # runners headless, probe de performance e captura visual
tools/                      # generate_audio.py, validate.py, serve_web.py
```

## Decisões técnicas

- **Física própria em vez de `VehicleBody3D`.** Um spike comparou as duas
  abordagens em bancada headless (mesma massa, pneus e potência). O modelo
  próprio com `RigidBody3D` + 4 raycasts de suspensão deu curva estável de
  ~0,98 g e derrapagem progressiva (~10° de ângulo de deriva com o freio de
  mão), enquanto o `VehicleBody3D` entregou ~2,17 g irreais e um giro de ~93°
  no handbrake, além de um pneu opaco de ajustar. O modelo próprio permite
  aderência por superfície (asfalto, terra, grama, lama, poça) e freio de mão
  traseiro real.
- **Mundo compacto e determinístico.** 640 m × 640 m com grade facetada de
  129×129; estradas são splines Catmull-Rom reamostradas por comprimento de
  arco que também achatam o terreno ao redor. O laço asfaltado tem ~770 m, a
  trilha de terra ~480 m e há uma subida até o moinho. O cenário é gerado por
  semente fixa, sem geração em tempo de execução.
- **Visual low-poly coerente.** Um material com cor por vértice é compartilhado
  por construções, vegetação, props e faixas; árvores/arbustos/pedras/nuvens
  usam MultiMesh; sombras direcionais de dois splits, céu procedural e névoa
  quente de fim de tarde. O carro usa chanfros gerados por `MeshKit` (cache de
  malhas) e um cupê terracota de teto creme.
- **Atmosfera e pós-processamento.** `scripts/world/atmosphere.gd` concentra
  cinco perfis nomeados (`morning`, `golden`, `overcast`, `dusk`, `night`) com
  transição suave via `apply_profile(nome, instant)`/`cycle_profile()`; o
  mundo usa `golden` por padrão e a tecla **F4** alterna os perfis para teste.
  O Compatibility/WebGL2 do 4.8 entrega tonemap ACES, glow, ajustes de
  cor/saturação, névoa de profundidade e sombras direcionais; cada perfil
  define sol, céu procedural, névoa, exposição, glow, tonalidade das nuvens e
  os parâmetros de um color grading leve em CanvasLayer (camada 0, atrás do
  HUD na camada 1): curva lift/gain, contraste, saturação e vinheta. À noite
  as janelas da vila ganham painéis emissivos próprios (sem alterar a malha
  das casas) e a lua fria ilumina o vale. Quatro splits de sombra funcionam,
  mas custam ~155 draw calls a mais; o padrão mantém dois splits para caber
  no orçamento de 420 draw calls do `perf_runner`.
- **Áudio sintetizado offline.** `tools/generate_audio.py` gera os 10 WAVs. Em
  runtime só há `AudioStreamWAV` em loop, com pitch/volume do motor,
  derrapagem e vento atualizados pela telemetria do carro. O áudio só é
  desbloqueado no primeiro gesto do usuário.
- **Reaproveitamento do CRASHWORKS.** Aproveitei a ideia de malhas procedurais
  com cache (`MeshKit`), o padrão de áudio importado + unlock, a paleta de
  materiais e o `tools/serve_web.py`. Foram removidos o laboratório de
  impacto, contratos, configurador, replay, robô, câmera cinematográfica e
  sistemas de progressão; o histórico Git preserva tudo.

## Limites reais de validação

O export Web foi gerado e exercitado em **Chrome headless (WebGL2/SwiftShader)**
em 1280×720 e 900×600: carregou sem exceções, iniciou o jogo, dirigiu com
teclado simulado, trocou câmera, redimensionou o canvas, pausou, silenciou e
reiniciou. Ainda **não** foram verificados: ouvir o áudio em aparelho real,
controles touch em celular/tablet, FPS em GPU integrada de celular, Firefox e
Safari. FPS no probe de janela fica em ~100 na máquina de desenvolvimento, mas
o teste de navegador usa renderização por software e serve só para conferir
comportamento, não desempenho.

Detalhes e evidências ficam em `VALIDATION.md`.
