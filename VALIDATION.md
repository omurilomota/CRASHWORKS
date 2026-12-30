# VALIDATION — OPEN DRIVE 0.8.0

Ambiente da validação: Windows x86_64, Godot **4.8.stable.official.6b1d9928d**,
templates Web 4.8 instalados, Node 24, Chrome instalado, Python 3.14.

## O que foi executado (rodada final, 0.8.0)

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
| Desempenho em janela real (1280×720, jogo completo) | `godot --path . --resolution 1280x720 test/perf_runner.tscn` | `PERF_FAILURES=0` — 101,4 FPS, máx. 494 draw calls (orçamento 510: 6 carros de trânsito visíveis), 902 objetos, 11 corpos ativos, física média 0,70 ms |
| Marcos, vilas e fazendas (layout, bioma, colisão, janelas, determinismo) | `test/landmark_runner.tscn` | `LANDMARK_FAILURES=0` (11 checks) |
| Turbo e sensação de direção (rampas de pedal, boost, barra, câmbio, retorno ao centro) | `test/boost_runner.tscn` | `BOOST_FAILURES=0` (10 checks) |
| Mapas (presets, menu, persistência) | `test/map_runner.tscn` | `MAP_FAILURES=0` (11 checks) |
| Câmera com o mouse (giro, retorno, zoom, capô) | `test/chase_camera_runner.tscn` | `CAMERA_MOUSE_FAILURES=0` (10 checks) |
| Fluxo de trânsito (carros à frente, reentrada com fade, rodovia) | `test/traffic_flow_runner.tscn` | `TRAFFIC_FLOW_FAILURES=0` (6 checks) |
| Oficina, tunagem e pontos por velocidade | `test/garage_runner.tscn` | `GARAGE_FAILURES=0` (11 checks) |
| Rodovia em janela (faixas, trânsito, HUD) | `test/capture_runner.tscn -- --map=highway` | 71–78 FPS, 418–438 draws, 24 corpos ativos (14 carros + props) |
| Capturas em janela real | `test/capture_runner.tscn -- --out=...` | open: 74 FPS, 367 draws; dirt: 36 FPS, 284 draws (pista de terra sem faixas); highway: 51 FPS, 391 draws (pista larga, 12 carros) |
| Checagens estáticas | `python tools/validate.py` | `VALIDATE_FAILURES=0 (checks=199)` |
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

### Números da 0.5.0 (streaming, direção, turbo, marcos)

- **Streaming**: faixa de pré-construção de 3 chunks à frente do trajeto,
  trânsito reciclado a 240 m à frente / 200 m atrás, nuvens em tile de 1600 m
  com deriva e fade no wrap, câmera presa à transformação interpolada do carro.
- **Turbo (`boost_runner`)**: acelerador vai de 0,17 (0,05 s) a 1,00 (1 s) e
  volta a 0,00 meio segundo depois de soltar; Shift ativo leva o carro a
  87,9 km/h em 4 s contra 63,7 km/h sem turbo; a barra cai de 1,00 a 0,10 em
  3 s de rajada e volta para 0,44 em 2 s após soltar; soltar o volante leva o
  esterço de 0,27 rad a 0,000 rad em 1,2 s; 3ª marcha a 87,9 km/h.
- **Marcos (`landmark_runner`)**: sítios a cada 720 m ± 140 m, determinísticos,
  os três biomas produzem conjuntos (costa 4, montanha 19, vale 13 num trecho de
  36 sítios); malhas presentes no anel de spawn, nenhum vértice sobre a pista,
  colisão própria por marco, janelas acendem à noite (`glow_energy` > 1) e
  apagam de dia (0), pior construção de chunk < 12 ms.
- **Draw calls**: 343 (0.4.0) → 423 com carros detalhados, HUD de painel e
  marcos; orçamento do `perf_runner` subiu de 420 para 440, ainda a 100 FPS.

### Números da 0.8.0 (trânsito, oficina, garagem, velocidade)

- **Trânsito**: `SPAWN_AHEAD` 430 m com fade de 1,1 s e `RECYCLE_BEHIND` 60 m;
  no teste de fluxo a 90 km/h sempre há ao menos um carro entre 10 e 700 m à
  frente, a reentrada mais próxima medida foi a 435 m e a rodovia carrega 14
  carros em 2 faixas (`traffic_flow_runner`).
- **Velocidade**: 5 s a 130 km/h rendem ~1000 pontos com o multiplicador
  chegando a ~3,1; cair abaixo de 95 km/h banca depois de 1 s e grava o recorde
  em `Settings.best_speed`.
- **Tunagem**: Esportivo = 1,14× torque e 1,08× velocidade máxima; Econômico =
  0,88× / 0,86×; turbo Alto = 1,35× o impulso, Leve = 0,75×; tinta entre 6 cores
  ou original, aplicada via `set_paint_color`.
- **Oficina**: posto a cada 1,65 km (z = 420 + n·1650), pátio de 13×9 m; carro
  parado dentro de 7 m do centro com saúde 78,4 volta a 100 e mostra o aviso.

### Hotfix 0.7.1 (orientação e câmera)

- **Carros invertidos**: a regra de flip do `ArtistKit` comparava pares de rodas
  que não eram do mesmo eixo (no cupê, `Wheel_001` e `Wheel_002` são de eixos
  diferentes). Os pares agora são por eixo nos três modelos e o estúdio mostra
  cupê, picape e hatch com a frente em -Z (`~/.capy/work/car7/s_0*.png`).
- **Câmera com o mouse**: arrastar (botão direito ou esquerdo) aplica
  `orbit_by(dx, dy)` — yaw limitado a ±π, pitch entre -0,30 e 0,85 rad — e a
  roda chama `zoom_by` (0,55×–1,7×). Depois de 1,6 s de pausa o offset volta
  para zero (ease de 2,2/s); `snap()` zera tudo; a câmera de capô ignora o
  mouse. `chase_camera_runner` cobre giro, movimento real da câmera, espera,
  retorno, limites de zoom e o modo capô.
- Captura em janela depois do hotfix: 75 FPS, 415 draws.

### Números da 0.7.0 (trânsito, HUD, cenário)

- **Trânsito**: `MAX_CARS` subiu de 8 para 16 e o mapa rodovia usa 14 carros em
  duas faixas; cruzeiro = máx(cruzeiro base, 82% da velocidade do jogador),
  com alcance extra de até 31 m/s para quem está mais de 45 m atrás. Reciclagem
  só atrás do jogador (300 m) e à frente a 900 m (além do *far* da câmera).
- **HUD**: velocidade única no cluster (a leitura do canto esquerdo ficou
  oculta, só a barra de dano permanece); pílula de marcha 66×50 px com rótulo
  de 9 px e número de 23 px; barra TURBO com legenda e marcas de quarto.
- **Cenário**: pinheiros de 4 camadas (até 7,5 m), folhosas com 5 blocos de
  copa e 3 galhos, arbustos de 3 blocos, 26 tufos de grama e um poste a cada
  46 m por chunk.
- **Casas**: ~32% dos sítios ganham dois pavimentos; moldura e veneziana em
  todas as janelas, batente e degrau na porta, varanda em ~60% das casas,
  chaminé em ~55%.
- **Picape**: `ArtistKit` agora deriva a orientação do par de rodas dianteiro
  definido no config (flip automático se necessário); a L200 fica com o capô em
  -Z como o cupê.

### Números da 0.6.0 (carros, mapas, áudio, HUD, terreno)

- **Carros**: cupê (Challenger), picape (L200) e hatch (Sports Hatchback) assados
  por `ArtistKit` com 11k/2,9k/33k triângulos; `car_model_runner` e
  `car_styles_runner` passam com os novos limites de pegada (comprimento até
  5,8 m) e orçamento de 30 superfícies por carro; van permanece Kenney.
- **Dano**: portas, capô e tampa traseira soltam em 80/70/60/40 de saúde como
  destroços físicos (limite de 4 destroços vivos), `dent_at` amassa a lataria
  em volta do impacto e `R` restaura malha e peças — `damage_runner` cobre tudo.
- **Mapas**: `DriveMap` define largura da pista, superfície, faixas, densidade
  e velocidade de cruzeiro do trânsito; estrada aberta 3,6 m de meia-largura
  com 4 carros, rodovia 6,4 m com 12 carros em 2 faixas a 16,5 m/s, terra 3,3 m
  sem faixas com 2 carros.
- **Áudio**: `ambient_loop.wav` regravado a partir do vento suave CC0 (sem
  pássaros); pitch do motor mistura rpm, velocidade e queda de marcha.
- **Terreno**: shader com 4 oitavas de ruído no chão (captura `terrain_2.png`).
- **Trânsito**: reciclagem apenas atrás do jogador (300 m) e alcance de
  reciclagem à frente de 900 m, com perseguição até 31 m/s.

### Evidências visuais (0.7.0)

- `~/.capy/work/land7/s_5.png` — pinheiros em camadas, folhosas, postes e HUD.
- `~/.capy/work/hud7/hw2_2.png` — rodovia lotada com faixas pintadas e HUD novo.
- `~/.capy/work/car6/fix3_00_pickup_side.png` — picape no sentido correto.
- `~/.capy/work/cand7/` — candidatos de picape/hatch avaliados e recusados
  (todos low-poly demais para substituir os modelos atuais).

### Evidências visuais (0.6.0)

- `~/.capy/work/car6/shot_00_coupe_rear.png`, `shot_01_coupe_side.png`,
  `shot_02_pickup_rear.png`, `w_01_pickup_side.png` — carros de artista no estúdio.
- `~/.capy/work/maps6/dirt_2.png`, `highway_2.png`, `terrain_2.png` — mapas de
  terra e rodovia lotada, e o terreno com detalhe.

### Evidências visuais (0.5.0)

- `~/.capy/work/landmarks6/shot_1.png` — vale com carro, estrada e HUD de
  painel (arco de rotações, marcha, barra de turbo) em janela real.
- `~/.capy/work/car5/v3_01_coupe_rear.png` — estúdio do cupê com os detalhes
  novos (spoiler, difusor, saias, barra de luzes).
- `~/.capy/work/landmarks5/` — capturas do primeiro passe dos marcos.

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
- **Troca de picape/hatch sem candidato à altura**: uma varredura na Poly
  Pizza (Quaternius, Kay Lousberg, Poly by Google, Zsky) só devolveu modelos de
  1–3 mil triângulos, mais simples que a L200 e o Sports Hatchback atuais; os
  dois foram mantidos e a picape teve o sentido corrigido.
- **Modelos dos carros**: cupê, picape e hatch vêm de GLBs CC-BY 3.0 de
  terceiros (ver créditos e a observação de marca no `CREDITS.md`); a van segue
  no Kenney Car Kit. Os GLBs são reconhecíveis como veículos reais — para build
  pública comercial vale reavaliar a política de marca.
- **Amassado**: é deslocamento de vértices na malha do artista (não há física
  de deformação nem troca de painéis além das portas/capô/tampa).
- **Marcos**: são caixas e telhados low-poly com janelas e colisão; não têm
  interior, LOD ou variação de telhado além do sorteio por sítio.
- **Nuvens**: tile de 1600 m com deriva e fade no wrap; não há oclusão
  volumétrica nem sombra projetada pelas nuvens.
- **Dano, trânsito e deslize** foram ajustados por medições automáticas e
  capturas; falta sessão longa de jogo humano para calibrar a sensação.
- **Nome**: "OPEN DRIVE" colide com a marca ASAM OpenDRIVE®; a auditoria de
  originalidade (`docs/ORIGINALITY.md`, `CREDITS.md`) recomenda checagem de
  marca/domínio antes de build pública.
