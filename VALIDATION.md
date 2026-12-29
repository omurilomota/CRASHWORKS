# VALIDATION — OPEN DRIVE

Ambiente da validação: Windows x86_64, Godot **4.8.stable.official.6b1d9928d**,
templates Web 4.8 instalados, Node 24, Chrome instalado, Python 3.14.

## O que foi executado

| Verificação | Comando | Resultado |
| --- | --- | --- |
| Importação do projeto | `godot --headless --path . --import` | exit 0, sem erros de script |
| Física do carro (solo plano, rampa, freio, ré, esterço, derrapagem, reset) | `godot --headless --path . test/car_runner.tscn` | `CAR_FAILURES=0` |
| Mundo (estradas, colisores, terreno, vegetação, props, poças, reset) | `godot --headless --path . test/world_runner.tscn` | `WORLD_FAILURES=0` |
| Fluxo real do jogo (intro, input, aceleração, freio/ré, reset, câmera, pausa, mudo, áudio) | `godot --headless --path . test/drive_runner.tscn` | `DRIVE_FAILURES=0` |
| Interações (cones, barreiras, poças, restaurar cenário) | `godot --headless --path . test/props_runner.tscn` | `PROPS_FAILURES=0` |
| Áudio/telemetria/l10n | `godot --headless --path . test/audio_runner.tscn` | `AUDIO_FAILURES=0` |
| Atmosfera (perfis, transição, grade atrás do HUD, janelas noturnas, F4) | `godot --headless --path . test/atmosphere_runner.tscn` | `ATMOSPHERE_FAILURES=0` (40 checks) |
| Desempenho em janela real (1280×720) | `godot --path . test/perf_runner.tscn` | `PERF_FAILURES=0` — 100,1 FPS, máx. 288 draw calls, 427 objetos, física média 0,58 ms |
| Checagens estáticas | `python tools/validate.py` | `VALIDATE_FAILURES=0 (checks=97)` |
| Export Web release | `godot --headless --path . --export-release "Web" build/index.html` | `index.html`, `index.js` (~283 KB), `index.pck` (~398 KB), `index.wasm` (~32 MB) |
| Navegador real | Chrome headless + CDP (`web_check.mjs`) contra `tools/serve_web.py` | WebGL2 Compatibility; 0 exceções; intro, clique, W/D, C, resize 900×600, Esc e M/R exercitados com screenshots |

### Evidências do navegador

- Console do Chrome: apenas as três linhas de inicialização do Godot
  (`Godot Engine v4.8.stable`, `OpenGL ES 3.0 (WebGL 2.0 …) Compatibility`,
  `single-threaded, no GDExtension support`). `EXCEPTION_COUNT 0`.
- `DIMS {"inner":[900,600],"canvas":[900,600,900,600]}` — o canvas acompanha o
  redimensionamento.
- Screenshots em `~/.capy/work/web/` (intro, direção a 45 km/h, curva com
  marcas de derrapagem, câmera ampla redimensionada, pausa, após reset).

### Números do spike de física (bancada headless, mesmo carro/pneus)

| Métrica | Raycast próprio | `VehicleBody3D` |
| --- | --- | --- |
| 0–100 km/h | 10,3 s (força inicial 4,4 kN; ajustada depois) | não atingiu no sentido correto (sinal invertido no teste) |
| Frenagem 80 km/h | 25,5 m | 7,2 m (força 9 kN) |
| Curva 60 km/h | 0,98 g, 2,9° de rolagem | 2,17 g, 5,9° |
| Freio de mão (deriva a 1 s) | 2,03 rad/s, 10° de deriva | 1,97 rad/s, 93° (pião) |
| Velocidade máxima | 124 km/h | 204 km/h |
| Rampa 12° | subiu 40 m em 4 s | subiu 62 m em 4 s |

O raycast próprio foi escolhido por permitir curva progressiva, deriva
controlável e aderência por superfície. A força de tração final foi ajustada
para 6,6 kN (≈53 km/h em 3 s no teste automatizado).

## Iluminação, céu e pós-processamento (spike Compatibility/WebGL2)

Sonda em janela real no renderer **Compatibility** (OpenGL 3.3, RTX 4060,
1280×720) com a mesma câmera do spawn; capturas em `~/.capy/work/lighting/`
(`p0_baseline` … `p7_shadows4` para a sonda; `before_<perfil>_<vista>.png` e
`after_<perfil>_<vista>.png` para comparação com `atmosphere_capture_runner`).

| Recurso | Resultado no Compatibility 4.8 | Evidência |
| --- | --- | --- |
| Tonemap Linear/Reinhard | Funcionam, mas estouram brancos (paredes/carro viram branco puro) | `p1_linear`, `p2_reinhard` |
| Tonemap Filmic | Funciona; era o padrão antigo, ainda clareia demais as paredes | `p0_baseline` |
| Tonemap ACES | Funciona e é o escolhido: alto contraste, brancos com ombro sem estourar | `p3_aces` |
| Tonemap AgX | Funciona, porém muito dessaturado e leitoso para o low-poly | `p4_agx` |
| Ajustes de brilho/contraste/saturação (`Environment.adjustment_*`) | Funcionam | `p5_adjust` |
| Glow (screen/bloom, threshold HDR) | Funciona: halo visível em brancos e faróis | `p6_glow` |
| Névoa de profundidade + céu procedural | Funcionam (`fog_sky_affect`, cores do céu, sol do céu) | perfis `after_*` |
| Sombras direcionais 4 splits | Funcionam, mas somam ~155 draw calls (435 vs 280) e estouram o orçamento de 420 | `p7_shadows4`, `perf_runner` |
| Sombras direcionais 2 splits (150–170 m, bias 0,04/1,2) | Nítidas no primeiro plano e dentro do orçamento (288 draw calls) | perfis `after_*` |
| Shader de tela em CanvasLayer (`hint_screen_texture`, contraste, saturação, lift/gain, vinheta) | Funciona; camada 0 desenha depois do 3D e antes do HUD (camada 1) | `after_*`, `atmosphere_runner` |
| Volumetric Fog / SSAO / SSR / SDFGI | Não existem no Compatibility; fora do escopo (bloqueados no `validate.py`) | — |

Perfis entregues (transição suave de 2 s; `manhã/dourada/nublado/crepúsculo/noite`
também aceitos como alias): **dourada** é o padrão do mundo (sol baixo quente
com `sun_energy` 1,35, ACES `exposure` 0,96, névoa âmbar 0,0013, sombras de dois
splits a 170 m); **manhã** fria e nítida; **nublado** com sol fraco (0,5) e
ambiente alto (0,70); **crepúsculo** laranja com glow suave e janelas a 60%;
**noite** com lua azul (0,62), ambiente 0,82, exposição 1,18, glow 1,0 e
painéis de janela emissivos (fade por alpha, sem tocar na malha das casas).

| Métrica (`perf_runner`, 1280×720) | Antes | Depois |
| --- | --- | --- |
| FPS médio | 99,8 | 100,1 |
| Draw calls máx. | 280 | 288 |
| Objetos máx. | 417 | 427 |
| Física média | 0,52 ms | 0,58 ms |
| Orçamento de draw calls | 280/420 | 288/420 |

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
  escopo da primeira versão.
- `test/capture_runner`, `test/atmosphere_capture_runner` e `test/perf_runner`
  exigem janela; em ambiente sem display use apenas os runners headless.
- **Iluminação/WebGL2 real:** os perfis foram validados na janela
  Compatibility (OpenGL 3.3) da máquina de desenvolvimento; o brilho do glow e
  a curva do shader de tela não foram recolocados no Chrome/SwiftShader do
  export Web nesta rodada. O `atmosphere_capture_runner` só fotografa a vista
  do spawn (perseguidora e ampla); as outras regiões foram conferidas pelas
  capturas do `capture_runner` com o perfil padrão.
