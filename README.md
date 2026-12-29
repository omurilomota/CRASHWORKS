# OPEN DRIVE

Um sandbox de direção relaxante para navegador, feito em **Godot 4.8 stable**
(GDScript tipado, renderer Compatibility / WebGL2, export Web single-threaded).
Escolha uma região, o clima e a hora do dia, e dirija sem pressa por estradas
tranquilas — sem disputa, sem contratos, sem progressão.

## O que há no jogo (0.2.0)

- **Três regiões** com paletas próprias de terreno, vegetação e casario, e
  atmosfera/clima sugeridos: **Vale Sereno** (colinas verdes, vila de telhados
  vermelhos, lagoa), **Alta Montanha** (pinhos, casas de madeira, neblina e
  neve) e **Costa Dourada** (campos dourados, casas caiadas, terracota).
- **Clima** com transições suaves: limpo, chuva e neve. Chuva escurece e
  espelha o asfalto, cresce as poças e levanta respingo nos pneus; neve cobre
  o chão, esbranquiça a pista e reduz a aderência (asfalto molhado 0,82;
  neve 0,55). Partículas são `CPUParticles3D` (compatíveis com WebGL2).
- **Cinco perfis de atmosfera** — manhã, dourada, nublado, crepúsculo e noite —
  com tonemap ACES, glow, névoa de profundidade, color grading em camada
  própria (atrás do HUD) e janelas emissivas à noite. Faróis e lanternas
  acendem à noite, no crepúsculo, com tempo fechado e na frenagem.
- **Vila nível 2**: dez casas em três estilos, capela, praça com fonte, muros,
  cercas, postes, guardrails, guias, sarjetas, faixas, bueiro de pedra com
  riacho e texturas procedurais (asfalto, terra, pedra, reboco, telha, madeira,
  água) geradas em runtime e cacheadas.
- **Carro v2**: cupê e picape procedurais, interior visível, rodas com pneus e
  aros modelados, faróis/lanternas nomeados e API de luzes; pintura
  configurável.
- **Menu inicial** com seletores de região, clima e hora do dia (persistidos em
  `user://open_drive.cfg`), e **menu de pausa** com volume, reset e restauração.
- **Física própria**: `RigidBody3D` + 4 raycasts de suspensão, motor, freio de
  mão traseiro real, derrapagem progressiva e aderência por superfície
  (asfalto, asfalto molhado, terra, grama, lama, poça, neve).

## Como jogar

Abra o jogo, escolha a região, o clima e a hora do dia no cartão inicial e
pressione **Dirigir** (ou simplesmente comece a dirigir: o cartão some ao
primeiro comando). A estrada asfaltada forma um laço; uma trilha de terra cruza
o vale e outra sobe até o mirante. Cones, barris, caixas, fardos de feno e
barreiras podem ser derrubados, e as poças diminuem a aderência.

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
godot --headless --path . test/world_runner.tscn
godot --headless --path . test/drive_runner.tscn
godot --headless --path . test/props_runner.tscn
godot --headless --path . test/audio_runner.tscn
godot --headless --path . test/atmosphere_runner.tscn
godot --headless --path . test/weather_runner.tscn
godot --headless --path . test/region_runner.tscn

# Probes que precisam de janela real
godot --path . --resolution 1280x720 test/perf_runner.tscn
godot --path . --resolution 1280x720 test/capture_runner.tscn -- --out=C:/tmp/shot_%d.png
godot --path . --resolution 1280x720 test/capture_runner.tscn -- --out=C:/tmp/costa_%d.png --region=costa_dourada
godot --path . --resolution 1280x720 test/capture_runner.tscn -- --out=C:/tmp/neve_%d.png --region=alta_montanha --weather=snow --weather-snap
godot --path . --resolution 1280x720 test/atmosphere_capture_runner.tscn -- --out=C:/tmp/atm/ --mode=after

python tools/validate.py
```

Cada runner imprime `*_FAILURES=N` e sai com código diferente de zero quando
algo falha. Os sons são gerados offline por `python tools/generate_audio.py`
(12 WAVs, 16-bit mono, 22,05 kHz). Argumentos de linha de comando do jogo:
`--weather=<clear|rain|snow>` (com `--weather-strength=0..1`, `--weather-snap`)
e `--region=<vale_sereno|alta_montanha|costa_dourada>`.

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
  main.tscn                 # cena principal: World, Car, CameraRig, FX, Weather, UI (HUD, PauseMenu, StartMenu)
  car.tscn                  # RigidBody3D do carro + colisão + Model
scripts/
  main.gd                   # fluxo do jogo, inputs, menu inicial, pausa, câmera, luzes, áudio
  drive/car.gd              # física raycast: suspensão, motor, pneus, derrapagem
  drive/car_model.gd        # carrocerias procedurais (cupê e picape), interior, rodas e lâmpadas
  camera/chase_camera.gd    # perseguidora com mola, FOV por velocidade e anti-travessia
  world/world.gd            # terreno, lagoa, luz/céu/névoa, região, superfícies, poças e reset
  world/region.gd           # presets das três regiões (paletas, clima e atmosfera padrão)
  world/atmosphere.gd       # perfis de atmosfera, transições, brilho de janelas noturno
  world/color_grade.gd      # CanvasLayer de color grading (atrás do HUD) + shader
  world/road_network.gd     # estradas por spline, curbs, faixas, guardrails, bueiro e colisão
  world/scenery.gd          # árvores, arbustos, pedras, juncos e nuvens (MultiMesh)
  world/buildings.gd        # vila, capela, praça, muros, cercas e placas
  world/props.gd            # cones, barris, caixas, feno, barreiras e poças
  weather/weather_system.gd # chuva, neve, respingo, cobertura de neve e ADERÊNCIA
  fx/drive_fx.gd            # poeira, fumaça, respingo e marcas de derrapagem
  ui/hud.gd, ui/pause_menu.gd, ui/start_menu.gd
  art/mesh_kit.gd           # caixas chanfradas procedurais com cache
  art/mesh_merge.gd         # junta primitivas com cor por vértice
  art/proc_tex.gd           # texturas procedurais 128 px e materiais compartilhados
autoload/
  settings.gd               # preferências persistentes (áudio, câmera, região/clima/hora)
  l10n.gd                   # PT-BR / EN
  audio_manager.gd          # loops (motor, vento, derrapagem, cascalho, ambiente, chuva, neve) e SFX
  debug_overlay.gd          # F3
audio/                      # 12 WAVs sintetizados (16-bit mono, 22.05 kHz)
test/                       # runners headless, probe de performance e capturas visuais
tools/                      # generate_audio.py, validate.py, serve_web.py
CREDITS.md, docs/ORIGINALITY.md
```

## Decisões técnicas

- **Física própria em vez de `VehicleBody3D`.** Um spike comparou as duas
  abordagens em bancada headless: o modelo com `RigidBody3D` + 4 raycasts de
  suspensão entrega curva estável (~0,98 g), deriva progressiva (~10°) e
  aderência por superfície; o `VehicleBody3D` dava ~2,17 g e pião de ~93° no
  freio de mão. A força de tração final ficou em 6,6 kN (~53 km/h em 3 s).
- **Mundo compacto e determinístico.** 640 m × 640 m com grade facetada de
  129×129; estradas são splines Catmull-Rom reamostradas por comprimento de
  arco que achatam o terreno ao redor. O laço asfaltado tem ~770 m, a trilha de
  terra ~480 m e há uma subida até o mirante. Tudo é gerado por semente fixa.
- **Regiões como paleta + defaults.** `DriveRegion` guarda as paletas de
  terreno, folhagem e casario e o clima/atmosfera sugeridos; a geografia, as
  estradas e os props continuam idênticos, então uma região nunca quebra
  colisão, reset ou testes. Trocar de região no menu recarrega a cena com a
  paleta nova.
- **Visual low-poly coerente.** Um material com cor por vértice é compartilhado
  por construções, vegetação, props e faixas; árvores/arbustos/pedras/nuvens
  usam MultiMesh. Ruas, calçadas e construções usam texturas procedurais
  (`ProcTex`) com UV compacto e material próprio; o clima controla o tom do
  asfalto/terra/ombro nesses materiais dedicados, sem afetar o resto da cena.
- **Atmosfera e pós-processamento.** `scripts/world/atmosphere.gd` concentra
  cinco perfis nomeados (`morning`, `golden`, `overcast`, `dusk`, `night`) com
  transição suave via `apply_profile(nome, instant)`/`cycle_profile()`; o mundo
  usa o perfil padrão da região (dourada no Vale Sereno) e **F6** alterna os
  perfis para teste. O Compatibility/WebGL2 do 4.8 entrega tonemap ACES, glow,
  ajustes de cor/saturação, névoa de profundidade e sombras direcionais de dois
  splits (quatro splits custam ~155 draw calls a mais). À noite as janelas da
  vila ganham painéis emissivos próprios e os faróis/lanternas do carro acendem.
- **Clima em `CPUParticles3D`.** Chuva, neve, respingos e respingo de pneu
  seguem o carro, `local_coords=false`, com `fixed_fps=30` e sem sombra; a
  cobertura de neve é uma malha própria gerada uma vez. O clima recaptura a
  base visual quando a atmosfera reescreve céu/sol/névoa, então **F6** e **F4**
  convivem sem sobrescrever um ao outro.
- **Áudio sintetizado offline.** `tools/generate_audio.py` gera os 12 WAVs. Em
  runtime só há `AudioStreamWAV` em loop, com pitch/volume do motor,
  derrapagem, vento, chuva e neve atualizados pela telemetria do carro. O áudio
  só é desbloqueado no primeiro gesto do usuário.
- **Reaproveitamento do CRASHWORKS.** Aproveitei a ideia de malhas procedurais
  com cache (`MeshKit`), o padrão de áudio importado + unlock, a paleta de
  materiais e o `tools/serve_web.py`. Foram removidos o laboratório de impacto,
  contratos, configurador, replay, robô, câmera cinematográfica e sistemas de
  progressão; o histórico Git preserva tudo. `CREDITS.md` e
  `docs/ORIGINALITY.md` registram que nada foi copiado de terceiros (o único
  ponto de atenção é o nome "OPEN DRIVE", marca da ASAM para o formato
  OpenDRIVE® — verifique marca/domínio antes de uma publicação pública).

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
