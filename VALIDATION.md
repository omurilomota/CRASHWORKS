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
| Clima (presets, transições, superfícies, poças, neve, névoa, partículas CPU, áudio, aderência) | `godot --headless --path . test/weather_runner.tscn` | `WEATHER_FAILURES=0` (35 checagens) |
| Desempenho em janela real (1280×720) | `godot --path . test/perf_runner.tscn` | `PERF_FAILURES=0` — ~100 FPS, máx. 280 draw calls, 417 objetos, física média 0,72 ms |
| Checagens estáticas | `python tools/validate.py` | `VALIDATE_FAILURES=0 (checks=89)` |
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

### Clima (branch `feature/weather`)

Probe de janela real, 1280×720, 6 s dirigindo, mesmo cenário, `--weather=<preset> --weather-snap`:

| Preset | FPS médio | Draw calls máx. | Objetos máx. | Física média | Processo médio | Velocidade final do carro |
| --- | --- | --- | --- | --- | --- | --- |
| `clear` | 100,0 | 283 | 422 | 0,55 ms | 11,99 ms | 91,9 km/h |
| `rain` | 100,2 | 286 | 425 | 0,51 ms | 14,18 ms | 91,5 km/h |
| `snow` | 100,2 | 346 | 485 | 0,54 ms | 14,01 ms | 69,0 km/h |

- O custo de GPU é de +3 draw calls na chuva e +63 na neve (cobertura branca do
  terreno, uma malha única criada sob demanda); FPS não caiu em relação ao
  limpo. O carro chega a ~69 km/h em 6 s na neve contra ~92 km/h no seco,
  efeito da aderência menor (`snow` 0,55 e `asphalt_wet` 0,82).
- No runner headless: transição de chuva 0→0,26 em 0,3 s de um fade de 1,2 s e
  1,00 ao final; neve 1,00 com chuva 0; poças vão de 3,30 m para 4,79 m na
  chuva e 1,32 m na neve; asfalto molhado com rugosidade 0,28 (seco 0,92) e
  névoa de 0,0011 para 0,0044 (chuva) e 0,0062 (neve); em bancada, 0–2 s:
  37,0 km/h no seco, 36,2 km/h no molhado e 25,4 km/h na neve.
- Capturas em `~/.capy/work/weather/` (`clear_*.png`, `rain_*.png`,
  `snow_*.png`, 1280×720, câmera perseguidora nos frames 1–3).
- Não validado: percepção sonora dos novos loops, desempenho em GPU de celular
  e navegador (o export Web não foi refeito neste branch).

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
