# VALIDATION — OPEN DRIVE 0.4.0

Ambiente da validação: Windows x86_64, Godot **4.8.stable.official.6b1d9928d**,
templates Web 4.8 instalados, Node 24, Chrome instalado, Python 3.14.

## O que foi executado (rodada final, develop @ 0.4.0)

| Verificação | Comando | Resultado |
| --- | --- | --- |
| Importação do projeto | `godot --headless --path . --import` | exit 0, sem erros de script |
| Física base do carro | `test/car_runner.tscn` | `CAR_FAILURES=0` (21 checks) |
| Modelo e peças do carro (GLBs Kenney) | `test/car_model_runner.tscn` | `CAR_MODEL_FAILURES=0` (113 checks) |
| Carrocerias e tempo de montagem | `test/car_styles_runner.tscn` | `CAR_STYLES_FAILURES=0` (33 checks) |
| Física progressiva (0–100, frenagem, grip, drift, estabilidade) | `test/physics_runner.tscn` | `PHYSICS_FAILURES=0` (17 checks) |
| Mundo infinito integrado (estrada sem fim, biomas, chunks, colisão, clima) | `test/world_runner.tscn` | `WORLD_FAILURES=0` (27 checks) |
| Módulo do mundo infinito (campo, seams, colisão, LOD, orçamento) | `test/infinite_world_runner.tscn` | `INFINITE_WORLD_FAILURES=0` (33 checks) |
| Probe do mundo infinito | `test/infinite_probe_runner.tscn` | `INFINITE_PROBE_FAILURES=0` — 156 FPS, 1,45 ms/chunk (mediana 1,26, máx. 3,01), 25 chunks |
| Fluxo real do jogo (menu, input, pausa, câmera, mudo, áudio) | `test/drive_runner.tscn` | `DRIVE_FAILURES=0` (27 checks) |
| Interações (cones, barreiras, poças, restaurar) | `test/props_runner.tscn` | `PROPS_FAILURES=0` (7 checks) |
| Áudio/telemetria/l10n | `test/audio_runner.tscn` | `AUDIO_FAILURES=0` (54 checks) |
| Atmosfera (perfis, transição, nuvens, F6) | `test/atmosphere_runner.tscn` | `ATMOSPHERE_FAILURES=0` (39 checks) |
| Clima (presets, aderência, poças, neve, emissores) | `test/weather_runner.tscn` | `WEATHER_FAILURES=0` (36 checks) |
| Regiões + menu inicial + seletor de carro | `test/region_runner.tscn` | `REGION_FAILURES=0` (26 checks) |
| Trânsito (spawn, faixa, frenagem, retomada, reset) | `test/traffic_runner.tscn` | `TRAFFIC_FAILURES=0` (24 checks) |
| Dano (impactos, peças, penalidades, conserto, HUD) | `test/damage_runner.tscn` | `DAMAGE_FAILURES=0` (37 checks) |
| Deslize (combo, multiplicador, banco, recorde, HUD) | `test/drift_runner.tscn` | `DRIFT_FAILURES=0` (24 checks) |
| Pesquisa do mundo infinito (bench headless) | `test/bench_infinite_headless.tscn` | `INFINITE_BENCH_FAILURES=0` (45 checks) |
| Bench em janela do mundo infinito | `godot --path . --resolution 1280x720 test/bench_infinite_window.tscn` | `BENCH_FAILURES=0` — 100 FPS, 49 draws (7×7), 37 draws em streaming, 6,2 µs/raycast, pior frame de trabalho 6,30 ms |
| Desempenho em janela real (1280×720, jogo completo) | `godot --path . --resolution 1280x720 test/perf_runner.tscn` | `PERF_FAILURES=0` — 100,0 FPS, máx. 343 draw calls, 623 objetos, 13 corpos ativos, física média 0,84 ms (máx. 5,76 ms) |
| Capturas em janela real | `test/capture_runner.tscn -- --out=...` | 6 PNGs, 77 FPS, 248 draw calls, carro a 49 km/h |
| Checagens estáticas | `python tools/validate.py` | `VALIDATE_FAILURES=0 (checks=169)` |
| Export Web release | `--export-release "Web" build/index.html` | `index.pck` (~911 KB), `index.wasm` (~30,5 MB) |
| Navegador real | Chrome headless + CDP (`web_check.mjs`) contra `tools/serve_web.py` | WebGL2 Compatibility; 0 exceções; menu (4 seletores), direção, câmera, resize 900×600, pausa e reset |
| Export Windows | `--export-release "Windows Desktop" build/windows/open_drive.exe` | executável único (~100 MB) gerado |

### Números do mundo infinito (`world_runner`, `infinite_world_runner`, `infinite_probe_runner`)

- Estrada contínua: 4 km a frente do spawn sem falha, `|Δx|` máx. 1,89 m e
  `|Δy|` máx. 0,78 m por passo de 5 m; `road_never_ends` no módulo cobre 4 km.
- Streaming: 25 chunks carregados (anel 5×5), 1 chunk construído por frame,
  mediana 1,26 ms/chunk; mover o foco 3 chunks libera os antigos e o retorno
  os recarrega em 1 passo.
- Biomas: os três aparecem no campo; cada região encontra seu bioma inicial
  (`vale_sereno` em z=0, `alta_montanha` em z=300, `costa_dourada` em z=-1660);
  relevo da Alta Montanha > Costa Dourada em mais de 0,6 m na vizinhança do
  spawn; altura média alpina > 1,3× a da costa no módulo.
- Clima no mundo novo: chuva → `asphalt_wet` e poças +45%; neve → `snow` no
  nome da superfície e terreno coberto pelo shader `terrain_snow.gdshader`
  (`snow_level=1.0` mistura 88% de branco sobre a cor do bioma); limpar
  restaura tudo. Pedido de revisão atendido: a neve é geometria/vel vetorial
  real do terreno, não só um nó invisível.
- Revisão (rodada 1) corrigida: trânsito respeita jogador em z negativo (Costa
  Dourada), deslize pontua nos dois sentidos (slip assinado vira módulo),
  neve visível no terreno, rótulos de mudo atualizam ao alternar, e
  `region_runner`/`audio_runner` não pulam mais checagens por erro de cast ou
  por falta de `await`.

### Números da física (`physics_runner`, asfalto plano, 60 Hz)

| Métrica | Valor (0.3.0 → 0.4.0, inalterado) |
| --- | --- |
| 0–100 km/h | 7,4 s |
| Frenagem 80→0 | 25,5 m em 2,30 s, sem rolagem |
| Aceleração lateral a 60 km/h | 0,95 g no limite; 0,70 g com 20% de esterço |
| Freio de mão a 60 km/h (1 s) | 20,3° de deriva, 0,99 rad/s, recupera reto ao soltar |
| Reta a 100 km/h por 4 s | 4 rodas, 0 toques, rolagem 0,00° |

### Números do clima (`weather_runner`)

Mesmo teste de 2 s de aceleração: **seco 37,1 km/h → chuva 36,1 → neve 23,7**;
na neve o carro ainda esterça 0,60 rad em 1 s a ~23 km/h (`snow_still_steers`).
Aderência: asfalto 1,0; molhado 0,72; poça 0,70; neve 0,46; rolagem na neve 2,2.

### Números do dano (`damage_runner`, 37 checks)

Pancadas < 160 não fazem nada; 700 → 78,4 de saúde; peças caem em 80/70/60/40/
30/20; destroços limitados a 4 e removidos após 14 s; carro destruído faz
30,3 km/h em 4 s contra 65,4 km/h saudável e continua esterçando; `repair()`/R
restauram saúde, peças, penalidades e destroços; HUD mostra "Dano N%".

### Números do trânsito (`traffic_runner`, 23 checks)

4 carros na faixa da direita da estrada infinita, erro de faixa 0,000 m, altura
0,000 m acima do deck, 35–40 km/h de cruzeiro, 32,7 m em 5 s, param 7,5 m atrás
do jogador parado na faixa e retomam quando livre.

### Números do deslize (`drift_runner`, 22 checks)

Uma volta de 45 km/h a 20° rende 23,7 pontos no primeiro segundo (×1,63) e 35,0
no segundo; 30 frames de correção dentro da graça mantêm o combo; 1,5 s reto
banca 59 pontos, marca recorde e grava em `user://open_drive.cfg`; o segundo
combo soma sem repetir o aviso de recorde; colisão encurta a janela de graça.

### Evidências visuais (0.4.0)

- `~/.capy/work/w4/fair_2.png` — estrada infinita com trânsito, nuvens novas,
  props às margens e puddle na pista.
- `~/.capy/work/w4/snowfix_2.png` — Alta Montanha com neve depois do shader de
  neve (chão branco, árvores nevadas).
- `~/.capy/work/w4/alpine_2.png` — Alta Montanha com neve antes do shader.
- `~/.capy/work/w4/coast_1.png` — Costa Dourada (câmera ampla).
- `~/.capy/work/web5/web_driving_2.png` — o mesmo mundo rodando no Chrome (WebGL2).
- Evidências das fases anteriores continuam em `~/.capy/work/{cars4,w3,w3b,damage,traffic,atm3,web4}`.

## Limitações e o que NÃO foi validado

- **Ouvir o áudio**: estado dos players, unlock, mute, volumes e ausência de
  erros foram verificados; a qualidade sonora percebida das gravações CC0 não
  foi ouvida por uma pessoa nesta rodada.
- **Controles touch**: existem e são testados quanto à presença apenas por
  código; não foram exercitados em aparelho sensível ao toque.
- **Desempenho em hardware modesto/celular**: medido apenas na máquina de
  desenvolvimento (GPU real em janela, ~100 FPS) e no Chrome headless com
  SwiftShader (sem valor de desempenho).
- **Firefox e Safari**: não testados. Só Chrome/Edge (Chromium) local.
- `test/capture_runner`, `test/atmosphere_capture_runner`, `test/car_showcase_runner`,
  `test/bench_infinite_window` e `test/perf_runner` exigem janela.
- **Sem construções no mundo infinito**: casas, vilas e marcos ainda não
  existem; o brilho de janelas noturno da atmosfera fica pronto mas sem janelas
  (`window_glow_mesh` confere 0 superfícies).
- **Nuvens**: a camada low-poly acompanha o carro em período de 760 m, mas é
  estática (não há deriva de vento).
- **Dano, trânsito e deslize** foram ajustados por medições automáticas e
  capturas; falta sessão longa de jogo humano para calibrar a sensação.
- **Nome**: "OPEN DRIVE" colide com a marca ASAM OpenDRIVE®; a auditoria de
  originalidade (`docs/ORIGINALITY.md`, `CREDITS.md`) recomenda checagem de
  marca/domínio antes de build pública.
