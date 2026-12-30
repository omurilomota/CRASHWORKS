# VALIDATION — OPEN DRIVE 0.3.0

Ambiente da validação: Windows x86_64, Godot **4.8.stable.official.6b1d9928d**,
templates Web 4.8 instalados, Node 24, Chrome instalado, Python 3.14.

## O que foi executado (rodada final, develop @ 0.3.0)

| Verificação | Comando | Resultado |
| --- | --- | --- |
| Importação do projeto | `godot --headless --path . --import` | exit 0, sem erros de script |
| Física base do carro | `test/car_runner.tscn` | `CAR_FAILURES=0` (21 checks) |
| Modelo e peças do carro | `test/car_model_runner.tscn` | `CAR_MODEL_FAILURES=0` (113 checks) |
| Carrocerias e tempo de montagem | `test/car_styles_runner.tscn` | `CAR_STYLES_FAILURES=0` (17 checks) |
| Física progressiva (0–100, frenagem, grip, drift, estabilidade) | `test/physics_runner.tscn` | `PHYSICS_FAILURES=0` (17 checks) |
| Mundo (estradas, chão exato, vila, texturas, props) | `test/world_runner.tscn` | `WORLD_FAILURES=0` (34 checks) |
| Fluxo real do jogo (menu, input, pausa, câmera, mudo, áudio) | `test/drive_runner.tscn` | `DRIVE_FAILURES=0` (27 checks) |
| Interações (cones, barreiras, poças, restaurar) | `test/props_runner.tscn` | `PROPS_FAILURES=0` (7 checks) |
| Áudio/telemetria/l10n | `test/audio_runner.tscn` | `AUDIO_FAILURES=0` (15 checks) |
| Atmosfera (perfis, transição, janelas noturnas, F6) | `test/atmosphere_runner.tscn` | `ATMOSPHERE_FAILURES=0` (39 checks) |
| Clima (presets, aderência, poças, neve, emissores) | `test/weather_runner.tscn` | `WEATHER_FAILURES=0` (36 checks) |
| Regiões + menu inicial + seletor de carro | `test/region_runner.tscn` | `REGION_FAILURES=0` (37 checks) |
| Trânsito (spawn, faixa, frenagem, retomada, reset) | `test/traffic_runner.tscn` | `TRAFFIC_FAILURES=0` (23 checks) |
| Dano (impactos, peças, penalidades, conserto, HUD) | `test/damage_runner.tscn` | `DAMAGE_FAILURES=0` (37 checks) |
| Desempenho em janela real (1280×720) | `godot --path . --resolution 1280x720 test/perf_runner.tscn` | `PERF_FAILURES=0` — 100,1 FPS, máx. 212 draw calls, 491 objetos, 8 corpos ativos, física média 0,63 ms |
| Pesquisa do mundo infinito (campo determinístico, chunks, colisão, streaming) | `godot --headless --path . test/bench_infinite_headless.tscn` | `INFINITE_BENCH_FAILURES=0` (45 checks) |
| Bench em janela do mundo infinito (5×5/7×7, raycasts, LOD, 10 s a 25 m/s) | `godot --path . --resolution 1280x720 test/bench_infinite_window.tscn` | `BENCH_FAILURES=0` — 100 FPS, 49 draws (7×7) / 30 (5×5), 3,1–3,7 µs/raycast, pior frame de trabalho 6,4–7,0 ms |
| Capturas do protótipo infinito (anel 5×5, seam na estrada) | `godot --path . test/bench_infinite_capture.tscn --resolution 1280x720` | 2 PNGs, 32 draw calls com céu e sol |
| Checagens estáticas | `python tools/validate.py` | `VALIDATE_FAILURES=0 (checks=138)` |
| Export Web release | `--export-release "Web" build/index.html` | `index.pck` (~716 KB), `index.wasm` (~32 MB) |
| Navegador real | Chrome headless + CDP (`web_check.mjs`) contra `tools/serve_web.py` | WebGL2 Compatibility; 0 exceções; menu (4 seletores), direção, câmera, resize 900×600, pausa e reset |
| Export Windows | `--export-release "Windows Desktop" build/windows/open_drive.exe` | executável único (~105 MB) que abre e fecha sem erros |

### Números da física (`physics_runner`, asfalto plano, 60 Hz)

| Métrica | Antes (0.2.0) | Agora (0.3.0) |
| --- | --- | --- |
| 0–100 km/h | 7,1 s | 7,4 s |
| Frenagem 80→0 | 26,0 m mas não parava (andaime) | 25,5 m em 2,30 s, sem rolagem |
| Aceleração lateral a 60 km/h | 0,95 g (esterço parcial já saturava) | 0,95 g no limite; 0,70 g com 20% de esterço (progressivo) |
| Freio de mão a 60 km/h (1 s) | 52,9° de deriva (pião), 1,99 rad/s | 20,3° de deriva, 0,99 rad/s, recupera reto ao soltar |
| Reta a 100 km/h por 4 s | 4 rodas, 0 toques | 4 rodas, 0 toques, rolagem 0,00° |

### Números do clima (`weather_runner`)

Mesmo teste de 2 s de aceleração: **seco 37,1 km/h → chuva 36,1 → neve 23,7**;
na neve o carro ainda esterça 0,60 rad em 1 s a ~23 km/h (`snow_still_steers`).
Aderência: asfalto 1,0; molhado 0,72; poça 0,70; neve 0,46; rolagem na neve 2,2.

### Números do dano (`damage_runner`, 37 checks)

Pancadas < 160 não fazem nada; 700 → 78,4 de saúde; peças caem em 80/70/60/40/
30/20 (retrovisores, acessório do teto, para-choques, escapamento); destroços
limitados a 4 e removidos após 14 s; carro destruído faz 30,3 km/h em 4 s
contra 65,4 km/h saudável e continua esterçando; `repair()`/R restauram saúde,
peças, penalidades e destroços; HUD mostra "Dano N%" e o aviso de peça perdida.

### Números do trânsito (`traffic_runner`, 23 checks)

4 carros no laço, erro de faixa 0,000 m, altura 0,001 m acima do deck, 35–40
km/h de cruzeiro, 32,7 m em 5 s, param 7,4 m atrás do jogador parado na faixa e
retomam quando livre; ~8 draw calls por carro (pior caso da cena 212 draw calls).

### Números da pesquisa do mundo infinito (`infinite_bench_runner`, branch `feature/infinite-research`)

Branch de pesquisa (não integrada ao jogo): protótipo de campo determinístico
com estradas em treliça deformada, chunks de 64 m, grade 33×33 (passo 2 m,
1.089 vértices, 2.048 triângulos). Detalhes em
[`docs/research/infinite-world.md`](docs/research/infinite-world.md).

| Métrica | Medido |
| --- | --- |
| Amostra de altura (campo completo, com distância de estrada) | 3,23 µs (hash GDScript: 6,0 µs; `FastNoiseLite` direto: 0,12 µs) |
| Chunk 64/33: malha indexada / `SurfaceTool` plana | 6,75 ms / 11,54 ms |
| Chunk 64/33: colisão côncava / `HeightMapShape3D` | 0,72 ms / 0,05 ms |
| Chunk 64/33 completo (malha indexada + côncava) | 7,46 ms |
| Chunk 64/17 completo (passo 4 m) | 1,35 ms |
| Streaming de 1,2 km a 100 km/h, anel raio 2 | 145 chunks, 0,83 s no total, 25 chunks/25 draw calls carregados, pior coluna 137,6 ms = 34,4 frames a 4 ms/frame (célula leva 138 frames) |
| Chunk 128/33, anel raio 1 | 45 chunks, 0,22 s, 9 draw calls |
| Histerese (vai-e-vem na borda) | 1 coluna nova (5 chunks), 0 reconstruções |
| Seams entre chunks vizinhos | posições e normais idênticas bit a bit em X e Z; determinismo bit a bit |

### Evidências visuais

- `~/.capy/work/w3b/hatch_1.png` — hatch dirigindo (HUD com barra de dano).
- `~/.capy/work/w3/van_2.png` — van na câmera do capô.
- `~/.capy/work/damage/damage_1.png` — dano 48%, aviso de peça perdida, para-choque traseiro ausente.
- `~/.capy/work/web4/web_intro.png` — menu inicial 0.3.0 no Web (com seletor de carro).
- `~/.capy/work/traffic/` — carros de IA na faixa.
- `~/.capy/work/atm3/after_night_chase.png` — janelas noturnas alinhadas às fachadas.
- `~/.capy/work/physics-tune/shot_*.png` — carro ao acelerar e esterçar.
- `~/.capy/work/infinite/shot_0.png` — protótipo do mundo infinito: anel 5×5
  de chunks com estradas cruzando as bordas sem emenda visível.
- `~/.capy/work/infinite/shot_1.png` — a mesma estrada atravessando o seam
  em x = 64 m na altura do capô.

## Limitações e o que NÃO foi validado

- **Ouvir o áudio**: estado dos players, unlock, mute, volumes e ausência de
  erros foram verificados; a qualidade sonora percebida não foi ouvida.
- **Controles touch**: existem e são testados quanto à presença apenas por
  código; não foram exercitados em aparelho sensível ao toque (e ainda são
  botões comuns, sem multitouch real).
- **Desempenho em hardware modesto/celular**: medido apenas na máquina de
  desenvolvimento (GPU real em janela, ~100 FPS) e no Chrome headless com
  SwiftShader (sem valor de desempenho).
- **Firefox e Safari**: não testados. Só Chrome/Edge (Chromium) local.
- `test/capture_runner`, `test/atmosphere_capture_runner`, `test/car_showcase_runner`
  e `test/perf_runner` exigem janela; em ambiente sem display use os headless.
- **Dano e trânsito** foram ajustados por medições automáticas e capturas; falta
  uma sessão longa de jogo humano para calibrar a sensação (quanto tempo até o
  carro destruir, se o trânsito irrita ou ajuda o clima relaxante).
- **Nome**: "OPEN DRIVE" colide com a marca ASAM OpenDRIVE®; a auditoria de
  originalidade (`docs/ORIGINALITY.md`, `CREDITS.md`) recomenda checagem de
  marca/domínio antes de build pública.
- **Mapa infinito por chunks e modo drift** são previstos para a 0.4.0. A
  pesquisa e os benchmarks estão em `docs/research/infinite-world.md`; o
  protótipo foi medido no binário de editor no desktop (RTX 4060), não no
  Chrome/Web nem em hardware modesto, e coisas como LOD, cenário por chunk e
  o hub artesanal + mundo infinito ainda não foram implementados.
