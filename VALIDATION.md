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
| Desempenho em janela real (1280×720) | `godot --path . test/perf_runner.tscn` | `PERF_FAILURES=0` — ~100 FPS, máx. 280 draw calls, 417 objetos, física média 0,72 ms |
| Checagens estáticas | `python tools/validate.py` | `VALIDATE_FAILURES=0 (checks=82)` |
| Arquitetura/ruas nível 2 (junções, guias, faixas, bueiro, guarda-corpos, vila, zonas reservadas) | `godot --headless --path . test/world_runner.tscn` | `WORLD_FAILURES=0` (32 checks, inclui 8 novos) |
| Captura dos pontos-chave da arquitetura (1280×720) | `godot --path . test/architecture_capture_runner.tscn -- --out=.../arch_%d.png` | 10 PNGs em `~/.capy/work/architecture/` |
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

### Spike de arquitetura e ruas nível 2 (`feature/architecture-v2`)

Mudanças de construção civil/vila e de estradas (sem tocar em luz, céu, carro,
clima ou física do carro). Entregues: 10 casas em 3 estilos (cottage com
alpendre, sobrado com varanda e telhado de quatro águas, solar com varanda
lateral) com embasamento, beirais, cumeeira, esquadrias com caixilho e
peitoril, portas paineladas, chaminés, calhas/condutores, muros baixos,
pilares e caminhos; capela com espadaña e praça com fonte; guias/sarjetas,
faixa de borda contínua, remendos, tachões, marcos de beira, leques de terra
nos encontros (pontas da trilha encaixadas na linha central do laço com
desvio 0,000 m), guarda-corpos nos aclives de terra e um bueiro/ponte de pedra
sobre um córrego escavado no terreno. Colisores: 126 formas de construção
(eram 53) e 80 formas de mobiliário de estrada (parapeitos, guarda-corpos).

| Métrica | Antes (develop) | Depois |
| --- | --- | --- |
| `PERF` draw calls máx. (janela 1280×720) | 280 | 296 (orçamento ≤ 350) |
| `PERF` objetos máx. | 419 | 435 |
| `PERF` física média | 0,58 ms | 0,63 ms |
| `PERF` FPS médio | 100,1 | 102,9 |
| Construção do mundo (headless, `DriveWorld`) | — | 0,56 s |
| Texturas procedurais (7 × 128 px, uma vez) | — | 108 ms (dentro dos 0,56 s) |
| Corpos estáticos diretos em `Roads` (contrato do teste) | 3 | 3 (mobiliário em `Roads/RoadFurniture`) |

Os materiais são 5 superfícies úmidas num único `ArrayMesh` de construções
(reboco, telha, pedra, madeira, detalhes) e 9 malhas de estrada (asfalto,
terra, ombro, guia, faixas, detalhes, guarda-corpos, ponte, córrego), com 7
texturas procedurais de 128 px geradas por `ProcTex` e cacheadas
estaticamente. A API pública de `RoadNetwork` (`sample_at`, `nearest`,
`nearest_transform`, `roads`, `build_visuals`) permaneceu compatível.

Capturas de referência (1280×720, `~/.capy/work/architecture/`):
`arch_0` vila na curva do spawn; `arch_1` solar com varanda e muro;
`arch_2` sobrado com varanda; `arch_3` capela e praça; `arch_4` bueiro/ponte
de pedra e córrego; `arch_5`/`arch_6` encontros da trilha com o laço;
`arch_7` rua com guias, faixa de borda e remendos; `arch_8` guarda-corpos no
aclive; `arch_9` cottage com alpendre; `game_0..5` são as capturas do jogo
normal. Limitação: o leito do córrego é grosseiro (grade de terreno de 5 m) e
as varandas/alpendres usam colisão em caixa (sem colisão por balaústre).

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
- `test/capture_runner` e `test/perf_runner` exigem janela; em ambiente sem
  display use apenas os runners headless.
