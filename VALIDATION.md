# VALIDATION — OPEN DRIVE 0.2.0

Ambiente da validação: Windows x86_64, Godot **4.8.stable.official.6b1d9928d**,
templates Web 4.8 instalados, Node 24, Chrome instalado, Python 3.14.

## O que foi executado (rodada final, develop @ 0.2.0)

| Verificação | Comando | Resultado |
| --- | --- | --- |
| Importação do projeto | `godot --headless --path . --import` | exit 0, sem erros de script |
| Física do carro (solo plano, rampa, freio, ré, esterço, derrapagem, reset) | `godot --headless --path . test/car_runner.tscn` | `CAR_FAILURES=0` (21 checks) |
| Modelo do carro (cupê/picape, peças nomeadas, luzes, roda, pintura) | `godot --headless --path . test/car_model_runner.tscn` | `CAR_MODEL_FAILURES=0` (52 checks) |
| Mundo (estradas, curbs, guardrails, bueiro, vila, praça, colisores, texturas) | `godot --headless --path . test/world_runner.tscn` | `WORLD_FAILURES=0` (32 checks) |
| Fluxo real do jogo (menu inicial, input, aceleração, freio/ré, reset, câmera, pausa, mudo, áudio) | `godot --headless --path . test/drive_runner.tscn` | `DRIVE_FAILURES=0` (27 checks) |
| Interações (cones, barreiras, poças, restaurar cenário) | `godot --headless --path . test/props_runner.tscn` | `PROPS_FAILURES=0` (7 checks) |
| Áudio/telemetria/l10n (12 WAVs) | `godot --headless --path . test/audio_runner.tscn` | `AUDIO_FAILURES=0` (15 checks) |
| Atmosfera (perfis, transição, grade, janelas noturnas, F6) | `godot --headless --path . test/atmosphere_runner.tscn` | `ATMOSPHERE_FAILURES=0` (39 checks) |
| Clima (presets, transição, aderência, poças, neve, materiais de via, emissores, áudio) | `godot --headless --path . test/weather_runner.tscn` | `WEATHER_FAILURES=0` (35 checks) |
| Regiões + menu inicial (paletas, defaults, persistência, seletores, início) | `godot --headless --path . test/region_runner.tscn` | `REGION_FAILURES=0` (34 checks) |
| Desempenho em janela real (1280×720) | `godot --path . --resolution 1280x720 test/perf_runner.tscn` | `PERF_FAILURES=0` — 100,5 FPS, máx. 192 draw calls, 329 objetos, física média 0,56 ms |
| Checagens estáticas | `python tools/validate.py` | `VALIDATE_FAILURES=0 (checks=113)` |
| Export Web release | `godot --headless --path . --export-release "Web" build/index.html` | `index.html`, `index.js` (~283 KB), `index.pck` (~645 KB), `index.wasm` (~32 MB) |
| Navegador real | Chrome headless + CDP (`web_check.mjs`) contra `tools/serve_web.py` | WebGL2 Compatibility; 0 exceções; menu inicial, clique, W/D, C, resize 900×600, Esc e M/R exercitados com screenshots |

### Evidências visuais (janela real, 1280×720)

- `~/.capy/work/regions2/` — menu inicial, `alta_*` (Alta Montanha + neve) e
  `costa_*` (Costa Dourada, manhã).
- `~/.capy/work/merged/` — Vale Sereno limpo, chuva e neve (clima + arquitetura).
- `~/.capy/work/merged2/road_2.png` — asfalto depois de normalizar as cores de
  vértice (clima controla o tom pelo material).
- `~/.capy/work/atm2/after_*` — os cinco perfis de atmosfera (perseguidora e
  vista ampla) com a arquitetura nova.
- `~/.capy/work/web3/` — screenshots do export Web 0.2.0 (menu inicial,
  direção, câmera ampla redimensionada 900×600, pausa, após reset).

### Evidências do navegador

- Console do Chrome: apenas as três linhas de inicialização do Godot
  (`Godot Engine v4.8.stable`, `OpenGL ES 3.0 (WebGL 2.0 …) Compatibility`,
  `single-threaded, no GDExtension support`). `EXCEPTION_COUNT 0`.
- `DIMS {"inner":[900,600],"canvas":[900,600,900,600]}` — o canvas acompanha o
  redimensionamento.

### Métricas de desempenho (`perf_runner`, 1280×720, GPU real)

| Métrica | 0.1.0 | 0.2.0 |
| --- | --- | --- |
| FPS médio | 100,1 | 100,5 |
| Draw calls máx. | 288 | 192 |
| Objetos máx. | 427 | 329 |
| Física média | 0,58 ms | 0,56 ms |
| Orçamento de draw calls | 288/420 | 192/420 |

## 0.2.0 — o que foi entregue e como foi verificado

### Iluminação, céu e pós-processamento (spike Compatibility/WebGL2)

Sonda em janela real no renderer **Compatibility** (OpenGL 3.3, 1280×720) com a
mesma câmera do spawn (capturas originais em `~/.capy/work/lighting/`):

| Recurso | Resultado no Compatibility 4.8 |
| --- | --- |
| Tonemap ACES | Escolhido: alto contraste, brancos com ombro sem estourar |
| Tonemap Linear/Reinhard/Filmic | Estouram brancos (Linear/Reinhard) ou clareiam demais (Filmic) |
| Glow (screen, threshold HDR) | Funciona: halo em brancos e faróis |
| Névoa de profundidade + céu procedural | Funcionam (`fog_sky_affect`, cores do céu, sol do céu) |
| Sombras direcionais 4 splits | Funcionam, mas custam ~155 draw calls a mais e estouram o orçamento |
| Sombras direcionais 2 splits | Nítidas no primeiro plano e dentro do orçamento |
| Shader de tela em CanvasLayer | Funciona; camada 0 desenha depois do 3D e antes do HUD (camada 1) |
| SSAO / SSR / SDFGI / Volumetric Fog | Não existem no Compatibility; bloqueados no `validate.py` |

Perfis entregues (`morning`, `golden`, `overcast`, `dusk`, `night`, com alias
em PT-BR): **dourada** é o padrão do Vale Sereno; **manhã** fria e nítida;
**nublado** com sol fraco e ambiente alto; **crepúsculo** laranja com glow
suave e janelas a 60%; **noite** com lua azul, glow 1,0 e painéis de janela
emissivos. `atmosphere_runner` confere cada perfil e a transição; a captura
`atmosphere_capture_runner` fotografa os cinco perfis na mesma câmera.

### Clima (`weather_runner`, 35 checks)

- `clear → rain → snow` com fade suave; emissores de chuva/neve/respingo ligam e
  desligam; respingo nos pneus só em piso asfaltado/molhado/neve.
- Aderência: asfalto seco 1,0; **asfalto molhado 0,82; neve 0,55** (medido em
  pista reta: 37,0 → 36,2 → 25,4 km/h no mesmo teste).
- Poças crescem com chuva e encolhem com neve; a cobertura de neve é uma malha
  própria com alpha dirigido pela intensidade.
- Céu/sol/névoa misturam o look do clima sobre a base do perfil de atmosfera
  atual; quando a atmosfera reescreve esses valores, o clima recaptura a base e
  reaplica o nível corrente (por isso **F4** e **F6** não brigam).
- Material de via (asfalto/terra/ombro) tem tom e rugosidade próprios,
  verificados no runner (`rain_road_wet`, `snow_road_bright`).
- Áudio: loops `rain_loop.wav` e `snow_loop.wav` registrados no
  `AudioManager`, audible/muffling verificados.

### Arquitetura, ruas e regiões (`world_runner` 32, `region_runner` 34)

- `ProcTex`: 7 texturas procedurais 128 px geradas uma vez e cacheadas
  (asfalto, terra, pedra, reboco, telha, madeira, água — `proc_textures_cached`).
- Ruas: curbs/guias, ombros, faixas contínuas e tracejadas, remendos de asfalto,
  postes delineadores, guardrails, interseções e bueiro de pedra com riacho.
- Vila: 10 casas em 3 estilos, capela, praça com fonte, muros e cercas;
  zonas reservadas (`village_reserved_zones`, `village_density`).
- Regiões: 3 presets (`vale_sereno`, `alta_montanha`, `costa_dourada`) com
  paletas distintas de terreno, folhagem e casario, e defaults de clima e
  atmosfera. O mundo aplica a região escolhida (CLI `--region=` ou preferência
  salva); o menu inicial mostra os seletores, persiste a escolha em
  `user://open_drive.cfg`, e o teste `region_runner` confirma que a paleta, o
  clima e a atmosfera escolhidos entram em vigor.

## Limitações e o que NÃO foi validado

- **Ouvir o áudio**: estado dos players, unlock, mute, volumes e ausência de
  erros foram verificados; a qualidade sonora percebida não foi ouvida por
  ninguém neste processo.
- **Controles touch**: os botões existem e são construídos/testados quanto à
  presença apenas por código; não foram exercitados em aparelho sensível ao
  toque nem em emulação touch.
- **Desempenho em hardware modesto/celular**: medido apenas na máquina de
  desenvolvimento (GPU real em janela, ~100 FPS) e no Chrome headless com
  SwiftShader (sem valor de desempenho).
- **Firefox e Safari**: não testados. Só Chrome/Edge (Chromium) local.
- **Safari/iOS audio unlock e fullscreen**: fora do escopo desta rodada.
- **Deformação de carroceria, múltiplos veículos, geração infinita**: fora do
  escopo.
- `test/capture_runner`, `test/atmosphere_capture_runner` e `test/perf_runner`
  exigem janela; em ambiente sem display use apenas os runners headless.
- **Iluminação/WebGL2 real:** os perfis de atmosfera foram validados na janela
  Compatibility (OpenGL 3.3) da máquina de desenvolvimento; o export Web foi
  conferido em Chrome/SwiftShader (menu inicial, direção, câmera, pausa, reset),
  sem reprodução dedicada dos cinco perfis de atmosfera nesse renderer.
- **Nome**: "OPEN DRIVE" colide com a marca ASAM OpenDRIVE®; a auditoria de
  originalidade (`docs/ORIGINALITY.md`, `CREDITS.md`) recomenda checagem de
  marca/domínio antes de build pública.
