# VALIDATION — OPEN DRIVE

Ambiente da validação: Windows x86_64, Godot **4.8.stable.official.6b1d9928d**,
templates Web 4.8 instalados, Node 24, Chrome instalado, Python 3.14.

## O que foi executado

| Verificação | Comando | Resultado |
| --- | --- | --- |
| Importação do projeto | `godot --headless --path . --import` | exit 0, sem erros de script |
| Física do carro (solo plano, rampa, freio, ré, esterço, derrapagem, reset) | `godot --headless --path . test/car_runner.tscn` | `CAR_FAILURES=0` |
| Modelo do carro (cupê + picape, peças nomeadas, malhas, luzes, rodas, troca de carroceria/cor) | `godot --headless --path . test/car_model_runner.tscn` | `CAR_MODEL_FAILURES=0` |
| Mundo (estradas, colisores, terreno, vegetação, props, poças, reset) | `godot --headless --path . test/world_runner.tscn` | `WORLD_FAILURES=0` |
| Fluxo real do jogo (intro, input, aceleração, freio/ré, reset, câmera, pausa, mudo, áudio) | `godot --headless --path . test/drive_runner.tscn` | `DRIVE_FAILURES=0` |
| Interações (cones, barreiras, poças, restaurar cenário) | `godot --headless --path . test/props_runner.tscn` | `PROPS_FAILURES=0` |
| Áudio/telemetria/l10n | `godot --headless --path . test/audio_runner.tscn` | `AUDIO_FAILURES=0` |
| Desempenho em janela real (1280×720) | `godot --path . test/perf_runner.tscn` | `PERF_FAILURES=0` — 99,8 FPS, máx. 145 draw calls, 282 objetos, física média 0,75 ms |
| Capturas do carro (frente, lateral, traseira, capô; cupê e picape) | `godot --path . --resolution 1280x720 test/car_showcase_runner.tscn -- --mode=world --out=C:/Users/muril/.capy/work/car/%d.png` | 8 PNGs 1280×720 em `~/.capy/work/car/` (+ `studio/` e `lights/`) |
| Checagens estáticas | `python tools/validate.py` | `VALIDATE_FAILURES=0 (checks=82)` |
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

### Carro v2 (modelo visual e segunda carroceria)

- `scripts/drive/car_model.gd` gera duas carrocerias sobre a mesma planta de
  rodas (`WHEEL_MOUNTS`, raio 0,34 m, largura 0,24 m): **cupê** (padrão,
  terracota/teto creme) e **picape** (dois tons, caçamba com estepe e caixa de
  ferramentas), escolhidas pelo export `body_style` do nó `Model`.
- Geometria fundida por material: 16 superfícies e ~8,3 mil triângulos no
  cupê (20 superfícies e ~11,4 mil na picape), em 11–12 nós de malha contra
  ~68 nós do modelo anterior. O probe de janela caiu de 280 para 145 draw
  calls máximos e de 417 para 282 objetos, mantendo ~100 FPS.
- Peças nomeadas: `Body`, `Glass`, `Interior`, `Wheel0..3` (`Spin/Wheel`),
  `HeadlightL/R`, `TailLightL/R` e `SpareTire` (picape). As lentes têm
  material emissivo próprio; `set_lights(on)`, `set_headlights(on)`,
  `set_brake_lights(on)` mudam a energia (farol 0,05→2,2; lanterna 0,08→1,0;
  freio 2,9). `set_body_style()` e `set_paint_color()` reconstroem o modelo.
- Dimensões visuais: 2,01 m × 4,21 m × (y −0,35..0,91) no cupê e
  2,02 m × 4,22 m × (y −0,35..0,94) na picape; a colisão `BoxShape3D`
  (1,74 × 0,62 × 3,86) e a física do `DriveCar` não foram alteradas.
- Limites: sem luz projetada (apenas emissivo), sem animação de limpador,
  volante ou suspensão visual além das rodas, e a picape não tem versão
  caçamba dupla.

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
