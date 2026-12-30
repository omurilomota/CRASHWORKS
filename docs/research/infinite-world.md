# Mundo infinito em Godot 4.8 Compatibility/WebGL2 — pesquisa e benchmarks

Nota técnica da branch `feature/infinite-research` para a 0.4.0: como trocar o
vale fechado de 640 m por terreno em chunks, estrada infinita analítica,
biomas que mudam ao dirigir e costa, dentro das restrições do projeto —
**Godot 4.8 stable**, **Compatibility/WebGL2**, export **Web single-threaded**
(sem `Thread`), física a 60 Hz e orçamento de ~420 draw calls.

Nada foi integrado ao jogo. O protótipo medido está em
`scripts/world/infinite_field.gd`; os números saem de:

- `test/bench_infinite_headless.tscn` (seams, determinismo, custo de malha,
  colisão, streaming simulado, ruído hash, estrada analítica);
- `test/bench_infinite_window.tscn` (janela 1280×720: construção de corpo em
  runtime, anel 5×5 vs 7×7, `visibility_range_end`, raycasts, 10 s a 25 m/s);
- `test/bench_infinite_capture.tscn` (capturas do protótipo).

Ambiente das medições: Windows x86_64, Godot 4.8.stable.official.6b1d9928d,
GeForce RTX 4060, monitor 100 Hz, binário de editor. **Ondas de carga na
máquina dobram os tempos de GDScript (mediana de 2 rodadas)**; os FPS ficam
estáveis em 100. Números de tempo abaixo são medianas; onde há faixa, é a
variação observada entre rodadas.

## TL;DR — recomendações

1. **Chunks de 64 m, grade 17×17 (16 células, passo 4 m)**: 289 vértices,
   512 triângulos; malha indexada + `ConcavePolygonShape3D` custa
   **1,4–2,1 ms** por chunk em janela (96 m/16 células: 1,6–2,1 ms). Anel 2
   (5×5 = 25 chunks) = 25 draw calls, **99,6 FPS**; anel 3 (7×7 = 49 chunks) =
   49 draw calls, **100 FPS**. Cabe folgado no orçamento de 420 draw calls.
2. **Só bordas novas**: o anel carrega 5 chunks por cruzamento de célula
   (até 11 num canto na diagonal); nunca reconstrua o interior. Histerese de
   1 chunk evita recarregar no vai-e-vem. A 25 m/s durante 10 s: 40 chunks
   construídos, 10 liberados, **100 FPS médios**, trabalho máximo por frame
   6,4–7,0 ms (1 chunk de 2–3 ms por vez, orçamento 4 ms/frame).
3. **Estrada analítica `x = f(z)`** com três senos (fórmulas abaixo; raio
   mínimo ~252 m, inclinação máx. ~0,28). Distância perpendicular corrigida
   pela inclinação custa **0,9–1,2 µs** e erra só **0,02–0,05 m** vs busca
   exaustiva; fita de asfalto (68 vértices/96 tris por 64 m) custa
   **0,10–0,15 ms** e fecha sem costura porque as duas pontas são amostradas
   em `z = chunk_z * 64 + i * step`.
4. **Ruído em GDScript**: use hash inteiro inline com máscara (`fast_value_noise`,
   0,53–1,53 µs/amostra) — nunca `_hash2`/`_rand` em chamadas aninhadas
   (6–13 µs). `FastNoiseLite` (C++) é ainda 3–10× mais rápido (0,12–0,20 µs)
   e é o certo para relevo e biomas; reserve o hash GDScript para
   espalhamento determinístico de props/cor e fórmulas simples.
5. **Colisão**: `HeightMapShape3D` é 14× mais barata que a côncava
   (0,05 ms vs 0,72 ms num chunk 33×33; 0,02–0,04 ms vs 0,13–0,20 ms num
   17×17); a côncava também é viável (49 corpos, raycast 3,1–3,7 µs).
   Recomendo heightmap para o terreno e côncava só para a fita de estrada
   (ou nenhuma, ver "evitar superfície dupla").
6. **`visibility_range_end` funciona no Compatibility**: esconder 24 chunks
   do anel externo derrubou os draw calls de 49 → 30. LOD de malha (grade 9)
   economiza só ~1 ms de construção — o ganho está em draw calls/GPU, não em CPU.
7. **`queue_free()`** é o padrão para remover chunk (retorna em 0,01 ms e o
   custo de destruição cai no fim do frame, ~1 ms/25 chunks); `free()`
   síncrono é barato também (0,35–0,40 ms/25 chunks).
8. **Não há GC stop-the-world**: o custo é liberar `ArrayMesh`/shapes no
   `queue_free` e o churn de dicionários/arrays por frame; evite alocações
   (dicionários, strings, lambdas de ordenação) dentro do loop de streaming.

## 1. Arquitetura de streaming

### Custo de construção de um chunk (headless, mediana de 5)

| Config | Passo | Vértices | Tris | Malha indexada | `SurfaceTool` plana | Côncava | Heightmap | **Completo** |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 64 m / 16 células (grid 17) | 4 m | 289 | 512 | 1,23–3,89 ms | 3,01–6,05 ms | 0,13–0,20 ms | 0,02–0,04 ms | **1,35–4,09 ms** |
| 64 m / 32 células (grid 33) | 2 m | 1.089 | 2.048 | 6,75–11,90 ms | 11,54–20,19 ms | 0,72–1,07 ms | 0,05–0,11 ms | **7,46–12,97 ms** |
| 64 m / 64 células (grid 65) | 1 m | 4.225 | 8.192 | 16,06–27,76 ms | 45,05–94,57 ms | 3,72–7,53 ms | 0,17–0,30 ms | **19,78–35,29 ms** |
| 128 m / 32 células (grid 33) | 4 m | 1.089 | 2.048 | 5,07–8,76 ms | 11,96–22,15 ms | 0,78–1,01 ms | 0,06–0,10 ms | **5,88–9,77 ms** |

- Malha **indexada** (`PackedVector3Array` + `add_surface_from_arrays`, normais
  suaves com halo de 1 amostra, cor por vértice) é 40–65% mais rápida que a
  plana via `SurfaceTool` (que o mundo atual usa) e usa 1 vértice por amostra
  em vez de 3 por triângulo. O passo 4 m do grid 17 é próximo dos 5 m atuais.
- A **halo de 1 amostra** (`(grid+2)²`) dá normais idênticas dos dois lados do
  seam; com diagonal fixa (00–11), posições e normais de borda são iguais
  **bit a bit** (testado em X e Z e com coordenadas negativas).
- **Memória por chunk 17×17**: 289 vértices × 40 B (12 pos + 12 normal + 16 cor)
  = **11,6 KB** + 512 tris × 3 × 4 B = 6,1 KB de índices → ~18 KB de malha;
  côncava 512 × 3 × 12 B = 18,4 KB de faces; heightmap 289 × 4 B = 1,2 KB.
  Grid 33: ~68 KB de malha + 73,7 KB de faces côncavas + 4,4 KB de heightmap.
- **Uma malha gigante vs chunks**: a malha única cresce O(n²), `SurfaceTool`
  e `ConcavePolygonShape3D` são recriados por inteiro a cada extensão e o
  rebuild gera hitch; chunks limitam trabalho, memória e permitem apagar o que
  ficou para trás. Com 49 chunks o custo é 49 draw calls (30 com
  `visibility_range_end`) contra ~200–212 do jogo atual; o total fica bem
  abaixo dos 420.

### Janela 1280×720 — custo real em runtime (RTX 4060, 100 Hz)

| Medida | Resultado |
| --- | --- |
| Chunk 64 m/16 células: malha + côncava (medição isolada) | 1,91 ms malha + 0,25 ms colisão = **2,13 ms** (outra rodada: 1,40 ms) |
| Chunk 96 m/16 células: malha + côncava | **2,10 ms** (outra rodada: 1,57 ms) |
| Fita de estrada 64 m / 16 segmentos | **0,10–0,15 ms**, 68 vértices, 96 tris |
| Fita de estrada 96 m / 24 segmentos | **0,13–0,20 ms**, 100 vértices, 144 tris |
| Construir + adicionar 25 chunks (5×5) na árvore | 45–49 ms no total (máx. 2,8–3,1 ms/chunk) |
| `free()` de 25 chunks | **0,35–0,40 ms** |
| `queue_free()` de 25 chunks | **0,007–0,011 ms** na chamada; ~1,0–1,2 ms no frame seguinte |
| Anel 5×5 (25 chunks) | 99,6 FPS, **30 draw calls** (25 terreno + 5 ambiente), 0 corpos ativos |
| Anel 7×7 (49 chunks) | 100,0 FPS, **49 draw calls**, pico de frame 10,4–10,9 ms (vsync 100 Hz) |
| `visibility_range_end = 170` no anel externo (24 chunks) | draw calls **49 → 30** |
| LOD grade 9 vs grade 17 (construção completa) | 1,07 ms vs 2,28 ms (ruído entre rodadas; ganho pequeno) |
| Raycast contra 49 chunks côncavos (600 raios verticais) | **3,1–3,7 µs/raio**, 600/600 acertos |
| Raycast da câmera por frame durante streaming | 17–20 µs/frame |

O primeiro anel síncrono (25 chunks em 45–56 ms) derruba 1–3 frames ao
carregar; no menu/carregamento isso é invisível. Em jogo, o streaming fatiado
manteve 100 FPS.

### Streaming contínuo (10 s a 25 m/s, orçamento 4 ms/frame)

| Métrica | Medido |
| --- | --- |
| Frames | 1.000 (10,0 s), **100 FPS médios** |
| Chunks construídos / liberados | 40 (inclui os 25 iniciais) / 10 |
| Construção média / pior chunk | 2,03–2,62 ms / **3,00–3,33 ms** |
| Trabalho do script por frame (médio / pior) | 0,15–0,19 ms / **6,35–7,02 ms** |
| Draw calls máx. / chunks carregados máx. | 37 / 30 |
| Raycasts | 1.000/1.000 acertos |

O pior frame passa do orçamento de 4 ms porque um chunk individual (2–3 ms)
pode começar perto do limite; se o hitch importar, **fatie o chunk em
etapas** (amostrar → malha → colisão) ou use orçamento de 2 ms. A 25 m/s,
atravessar uma célula de 64 m leva 2,56 s (153 frames a 100 Hz): uma coluna
de 5 chunks (5 × 2,1 ms = 10,5 ms) cabe em ~3 frames — folga enorme.

Streaming headless de 1,2 km a 100 km/h com grade 33 (2 m) e anel 2: 145
chunks, média 5,70 ms/chunk, 0,83 s de geração total, pior coluna 137,6 ms
(= 34,4 frames a 4 ms/frame contra 138 frames para atravessar a célula).
Grade 17 (4 m): média 1,40 ms, 0,20 s no total. Grade 33 a 128 m com anel 1:
9 chunks, 0,22 s; é a válvula de escape para hardware fraco.

### Vida útil do chunk

- Chunks estáticos são baratos de criar e destruir; o custo relevante é o
  `ArrayMesh` (buffer de GPU) e o `ConcavePolygonShape3D` (BVH). Ambos são
  liberados no `queue_free()`; 25 chunks custam ~1 ms no fim do frame.
- `free()` síncrono (0,35 ms/25) serve se não houver sinal/conexão pendente;
  use `queue_free()` por padrão (não bloqueia o frame).
- Histerese de 1 chunk (carrega raio 2, descarrega além de raio 3) evita
  reconstruções no vai-e-vem: teste `hysteresis_jitter_no_rebuild` construiu
  só a primeira coluna nova (5 chunks) e **0** reconstruções ao oscilar sobre
  a borda.
- Em movimento diagonal, o pior caso por canto é carregar a coluna + a linha
  + 1 canto = 11 chunks (anel 2), ~23 ms a 2,1 ms/chunk, ainda dentro dos
  ~153 frames até a próxima célula.
- Rebase periódico (a cada ~10 km) para não perder precisão de `float32`:
  deslocar todos os nós por um múltiplo inteiro de 64 m e manter o offset
  inteiro nas consultas ao campo.

## 2. Estrada infinita analítica

### Centreline `x = f(z)`

```gdscript
static func line_x(z: float) -> float:
    return 18.0 * sin(z * 0.008 + 0.4) + 6.0 * sin(z * 0.017 + 1.3) + 1.0 * sin(z * 0.033 + 2.1)

static func line_slope(z: float) -> float:
    return 18.0 * 0.008 * cos(z * 0.008 + 0.4) + 6.0 * 0.017 * cos(z * 0.017 + 1.3) + 1.0 * 0.033 * cos(z * 0.033 + 2.1)
```

- Comprimentos de onda ~785 m, ~370 m e ~190 m; **inclinação máxima 0,279
  (15,6°)**; |f''| máx. 0,004 → **raio mínimo ~252 m** → a 100 km/h a
  aceleração lateral é ~3,1 m/s² (0,31 g), curva relaxante.
- Trocar amplitudes/fases pela seed dá estradas diferentes; os mesmos três
  senos com fases distintas servem para o campo de biomas/colinas.

### Distância à estrada (para `surface_for`, spawn e reset)

```gdscript
static func line_distance(x: float, z: float) -> float:
    var s: float = line_slope(z)
    return absf(x - line_x(z)) / sqrt(1.0 + s * s)
```

- Custo: **0,94–1,18 µs** por chamada; erro máximo **0,019–0,052 m** contra
  busca exaustiva de 240 amostras — suficiente para decidir asfalto
  (`d < 4,2`), acostamento e spawn.
- Para o ponto mais próximo (reset/`R`), itere o ponto fixo
  `z ← zp + (x - f(z)) * f'(z)` 3 vezes partindo de `zp` (converge porque
  `|f'| ≤ 0,28`); depois `pos = (f(z), road_y(z) + 0,62, z)` e o heading sai
  do vetor tangente `(f'(z), 0, 1).normalized()`.
- Para o carro/trânsito basta `line_distance`; para colisão de pista use
  `d < 3,6` como asfalto.

### Elevação e fita

```gdscript
static func line_y(z: float) -> float:
    var y0 := base_height(line_x(z - 8.0), z - 8.0)
    var y1 := base_height(line_x(z), z)
    var y2 := base_height(line_x(z + 8.0), z + 8.0)
    return (y0 + 2.0 * y1 + y2) / 4.0
```

- Média ponderada de 16 m suaviza o relevo; o terreno no corredor é
  escavado para `line_y(z) - 0,12` (mesma lógica de `_height_core` atual),
  com blend até 14 m do centro.
- Fita de asfalto: 4 vértices por linha (borda, faixa central, faixa central,
  borda), com deslocamento perpendicular `nx = 1/sqrt(1+s²)`,
  `nz = -s·nx`, `y = line_y(z) + 0,07`. 64 m/16 segmentos = 17 linhas,
  68 vértices, 96 triângulos, **0,10–0,15 ms**; 96 m/24 segmentos: 100
  vértices, 144 tris, 0,13–0,20 ms.
- **Sem costura**: as linhas são amostradas em `z = chunk_z * 64 + i * step`;
  o último vértice de um chunk e o primeiro do seguinte vêm de `z` idêntico
  e do mesmo campo puro → iguais bit a bit (teste `ribbon_seam_exact`).

## 3. Ruído determinístico em GDScript (sem libs externas)

Implementação testada (hash inteiro inline, sem alocação; `seed` é inteiro):

```gdscript
static func fast_value_noise(x: float, z: float, seed: int) -> float:
    var ix: int = int(floor(x))
    var iz: int = int(floor(z))
    var fx: float = x - float(ix)
    var fz: float = z - float(iz)
    var ux: float = fx * fx * (3.0 - 2.0 * fx)
    var uz: float = fz * fz * (3.0 - 2.0 * fz)
    var kx: int = ix * 374761393
    var kz: int = iz * 668265263
    var sd: int = seed * 144665
    var h00: int = (kx + kz + sd) & 0x7fffffff
    h00 = ((h00 ^ (h00 >> 13)) * 1274126177) & 0x7fffffff
    var h10: int = (kx + 374761393 + kz + sd) & 0x7fffffff
    h10 = ((h10 ^ (h10 >> 13)) * 1274126177) & 0x7fffffff
    var h01: int = (kx + kz + 668265263 + sd) & 0x7fffffff
    h01 = ((h01 ^ (h01 >> 13)) * 1274126177) & 0x7fffffff
    var h11: int = (kx + 374761393 + kz + 668265263 + sd) & 0x7fffffff
    h11 = ((h11 ^ (h11 >> 13)) * 1274126177) & 0x7fffffff
    var a: float = float(h00 & 0xffffff) / 16777215.0
    var b: float = float(h10 & 0xffffff) / 16777215.0
    var c: float = float(h01 & 0xffffff) / 16777215.0
    var d: float = float(h11 & 0xffffff) / 16777215.0
    return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uz) * 2.0 - 1.0
```

Tempos medidos (headless, por amostra):

| Implementação | µs/amostra |
| --- | --- |
| `FastNoiseLite.get_noise_2d` (C++, 1 oitava) | **0,12–0,20** |
| `fast_value_noise` acima (hash inline, GDScript) | **0,53–1,53** |
| `line_distance` (2 senos + sqrt) | 0,94–1,18 |
| Ruído por hash com funções aninhadas (`_hash2`, `_rand`) | 6,0–13,0 |
| Campo de altura completo (4 camadas FastNoiseLite + estrada) | 3,2–5,3 |

- O gargalo em GDScript é **chamada de função**, não aritmética: inline o
  hash (4 blocos copiados) e máscara `& 0x7fffffff` em cada multiplicação
  para não estourar sinal. Nunca crie dicionários/arrays no laço interno.
- Use `FastNoiseLite` (nativo, sem dependência externa) para relevo e biomas;
  `fast_value_noise` para scatter de props/pedras/cor quando quiser seed
  explícita e controle fino, ou para campos modulados por distância da
  estrada.

### Biomas e transição visível

- Duas amostras `FastNoiseLite` de baixa frequência (~1/520 e ~1/650,
  seeds fixas) em coordenadas de mundo; `w_montanha = smoothstep(-0.05, 0.35,
  n1)` e `w_costa = smoothstep(0.10, 0.45, n2)`. Pesos normalizados para as
  três paletas de `DriveRegion` (vale_sereno, alta_montanha, costa_dourada).
- Blobs de ~500 m: a 25 m/s a paisagem muda de bioma a cada ~20 s; a
  transição é suave porque altura e cor usam os mesmos pesos (`lerp` em
  cadeia ou mistura de cores).
- **Altura**: multiplique a amplitude do relevo pelo peso — vale 6 m,
  montanha 18 m + crista (`1 - abs(noise)`), costa 3 m. O relevo base é o
  mesmo campo, só modulado.
- **Costa**: um lado do mapa aquático: `ramp = smoothstep(160, 320,
  x - line_x(z))` (lado +x da estrada); `h = lerp(h, SEA_LEVEL - 2.5, ramp)`
  com `SEA_LEVEL = -1.2`. Areia quando `h < SEA_LEVEL + 0.9`
  (`sand` da paleta, com blend `smoothstep`); água com um plano grande
  (2 triângulos) seguindo a câmera em passos de 64 m, material azul
  translúcido/roughness baixo como a lagoa atual. Como a máscara depende de
  `x - f(z)`, a costa acompanha a estrada em qualquer z.
- Opcional: mostrar o nome do bioma no HUD por 2 s quando o peso dominante
  muda (feedback visível de "mudou o bioma").

## 4. Integração com os sistemas atuais

- **Substituição do `DriveWorld`**: `ChunkStreamer` (dono dos chunks, fila por
  distância, orçamento 2–4 ms/frame, histerese) expõe `height_at`,
  `terrain_height`, `surface_for`, `nearest_road`. `car.gd`, `camera`,
  `traffic`, `weather` e `debug_overlay` continuam chamando a mesma API.
  `DriveRegion` vira pesos de bioma; o menu escolhe seed/bioma inicial.
- **Neve**: o `weather` atual constrói uma malha de cobertura a partir de
  `world.terrain_faces`. Por chunk: ou clone as faces daquele chunk (malha
  de neve própria, visível quando `_weather_snow > 0,002`, `albedo.a =
  snow * 0,92`), ou marque cada chunk com uma segunda superfície/material
  de neve e altere `material_override` globalmente. Melhor: gerar a malha de
  neve **sob demanda** no primeiro floco e guardar por chunk; nunca
  reconstruir por frame.
- **Poças e props**: scatter determinístico por chunk com
  `fast_value_noise(hash(coord)+i)`; poças só na fita de asfalto (distância
  < 4,2 m), cones/barris/fardos no acostamento a cada ~30–60 m de `z`;
  guardar por chunk e liberar com ele; teto de props por chunk (ex.: 8) e
  `MultiMesh` para pedras/árvores/casas (≤ 2 MultiMesh por chunk, material
  compartilhado).
- **Trânsito**: o `DriveTraffic` hoje segue `network.roads[0]` (spline
  fechada). Trocar por progresso `s = z` em cada carro: posição
  `(line_x(z) ± lane, line_y(z) + 0,65, z)`, heading do tangente
  `(line_slope(z), 0, 1)`, velocidade 35–40 km/h, frenagem por distância em
  `z` ao carro do jogador; despawn além de ~200 m e spawn à frente. A
  verificação de faixa vira `line_distance`.
- **Janelas emissivas (atmosfera)**: casas dos chunks devem compartilhar o
  **mesmo material** de vidro; `DriveAtmosphere` já atualiza um material
  global — garanta que os chunks usem a instância compartilhada (não crie
  material por chunk) para não recompilar shader nem perder o glow noturno.
- **Reset/spawn**: usar o ponto fixo da seção 2 (`nearest_point_on_line`),
  sempre na pista; funciona em qualquer z, sem spline.
- **Evitar superfície dupla**: o terreno já é escavado para `line_y(z) -
  0,12` sob a pista; **não** dê colisor à fita visual de asfalto (só o
  terreno colide) e calcule `surface = "asphalt"` por `line_distance`. Assim
  não há dois `ConcavePolygonShape3D` sobrepostos, raycast duplicado nem
  z-fighting; a fita só desenha 7 cm acima. Se a fita tiver colisor, desligue
  a colisão do terreno no corredor ou use um único corpo por chunk.
- **Câmera**: `visibility_range_end` no anel externo e névoa escondem o
  carregamento; a distância de visão do anel 2 (64 m) cobre ±160 m — a
  25 m/s dá ~6 s de antecipação; a 50 m/s (180 km/h) use anel 3 ou chunks
  de 96 m.
- **Colisão do terreno**: recomendo `HeightMapShape3D` por chunk (escala
  uniforme `step`, dados em unidades de grade, diagonal fixa igual à malha);
  é 14× mais barato de criar e tiny na memória. Se o módulo usar
  `ConcavePolygonShape3D`, os números acima mostram que também cabe (0,13–0,20
  ms/chunk 17×17, 49 corpos sem custo de raycast perceptível).

## 5. Testes que precisam ser reescritos/adaptados

- `world_runner` (640 m, `GRID 129`, 3 estradas fixas, `heights`, spawn,
  reset): trocar por checagens de seam, determinismo por coord, campo de
  altura, `line_distance`/reset, histerese e anel carregado.
- `drive_runner` (menu/região/hud no cenário fixo): região vira bioma/seed;
  pausa e reset continuam iguais.
- `weather_runner` (neve construída de `terrain_faces`): validar overlay de
  neve por chunk e `set_weather`.
- `traffic_runner`: laço fechado → progresso em `z` na estrada analítica.
- `props_runner` / `region_runner` / `atmosphere_runner`: props e cores por
  chunk, biomas, janelas compartilhadas.
- `perf_runner`: medir o streamer (draw calls 5×5/7×7, streaming a 25 m/s).
- `physics_runner` e `car_runner` não mudam (superfícies planas).
- Manter `bench_infinite_*` como gate de regressão dos números desta nota.

## 6. Riscos e armadilhas (Godot 4.8 Compatibility/WebGL2)

- **Shaders/materiais por chunk**: cada `StandardMaterial3D` novo compila
  variante e quebra o glow das janelas; use **um material compartilhado**
  para terreno, um para estrada, um para vidro; cor vem do vertex color.
- **MultiMesh por chunk**: aceita no Compatibility, mas cada MultiMesh tem
  upload próprio; limite a 1–2 por chunk e compartilhe malha/material.
- **Sombras**: `DirectionalLight3D` com sombra re-renderiza os chunks; o
  anel 7×7 com sombras ainda deu 100 FPS (49 draws), mas em GPU fraca desligue
  `cast_shadow` ou `visibility_range_end` no anel externo.
- **Física**: recriar `ConcavePolygonShape3D` no meio do movimento causa
  atualização de broadphase; 25 chunks em 45 ms na carga inicial é o único
  hitch grande. Raycasts são baratos (3–4 µs contra 49 corpos), mas evite
  mudar a forma do corpo do terreno por frame.
- **Alocações por frame**: o loop de streaming não deve criar dicionários,
  arrays de sort nem strings de debug a cada frame; fila persistente e sort
  só quando a célula muda. Isso foi feito no bench e o trabalho médio ficou
  em 0,15 ms/frame.
- **Hitch do orçamento**: construir um chunk inteiro (2–3 ms) pode estourar
  o orçamento de 4 ms se começado tarde; use 2 ms ou etapas (amostragem →
  malha → colisão). Pior frame medido: 6,4–7,0 ms.
- **`visibility_range_end`**: funciona no Compatibility (49 → 30 draws), mas
  não há fade suave por padrão; o pop some com névoa/anel largo. Não conta
  como LOD de malha — construção de grade 9 não é muito mais barata que 17
  (overhead fixo domina).
- **WebGL2**: mantenha texturas procedurais compartilhadas (o `ProcTex` já
  cacheia); não crie textura por chunk; o export Web é single-thread, então
  todo o orçamento é main thread (os números desktop têm folga de ~4×, mas
  re-meça no Chrome antes de fechar as constantes).
- **float32 longe da origem**: rebase a cada ~10 km (offset inteiro de
  chunks) para não perder precisão de posição/colisão.
- **Props/casas por chunk** não foram cronometrados neste estudo (só o
  terreno e a fita); eles são o provável novo gargalo de draw calls e tempo
  de geração — orce separadamente com `MultiMesh` e teto por chunk.
- **Mundo atual**: a vila, a lagoa e o riacho da 0.3.0 não cabem no campo
  analítico puro; se quiser preservá-los, trate-os como um "hub" artesanal
  de 5×5 chunks com máscara de blend de ~64 m antes do infinito.

## 7. Reprodução

```bash
PROJ=$(cygpath -m "$PWD")
/c/Users/muril/bin/godot --headless --path "$PROJ" --import
/c/Users/muril/bin/godot --headless --path "$PROJ" test/bench_infinite_headless.tscn
/c/Users/muril/bin/godot --path "$PROJ" --resolution 1280x720 test/bench_infinite_window.tscn
/c/Users/muril/bin/godot --path "$PROJ" --resolution 1280x720 test/bench_infinite_capture.tscn -- \
  --out=C:/Users/muril/.capy/work/infinite/shot_%d.png
```

Saídas esperadas: `INFINITE_BENCH_FAILURES=0` (headless, 45 checks),
`BENCH_FAILURES=0` (janela). O bench headless também imprime
`BENCH height_us_per_sample`, `BENCH gdscript_value_noise_us_per_sample`,
`BENCH line_distance_max_error_m`, `BUILD ...`, `STREAM ...`.

Arquivos desta pesquisa:

- `docs/research/infinite-world.md` (este documento)
- `scripts/world/infinite_field.gd` — protótipo: campo de altura, estrada
  analítica `x = f(z)`, fita, ruído hash, biomas/costa não implementados
  (só proposta acima), malha indexada, colisor côncavo/heightmap
- `test/bench_infinite_headless.gd/.tscn`
- `test/bench_infinite_window.gd/.tscn`
- `test/bench_infinite_capture.gd/.tscn`
