# Auditoria de originalidade — OPEN DRIVE

Data: 2026-12-29 · Base: `develop` 28a9bc4 · Escopo: pesquisa, comparação e
recomendações (nenhum código de jogo foi alterado).

## Veredito

**O OPEN DRIVE não está copiando ninguém.** O jogo tem mundo, carro, física,
áudio, UI e textos próprios, e todo o conteúdo é gerado pelo próprio
repositório (ver [`CREDITS.md`](../CREDITS.md)). O que ele compartilha com Slow
Roads, OpenRacer, BeamNG.drive e os projetos Godot são **convenções de gênero**
(dirigir sem objetivo, WASD, câmera perseguidora, "R volta para a estrada") e o
fato de ser um jogo de direção em navegador — nada disso é protegível nem
distintivo de alguém.

Há **um risco real, e é de nome**: "OPEN DRIVE" colide com a marca registrada
**ASAM OpenDRIVE®** (formato de descrição de redes de estradas usado em
simulação de condução, registro US 6.791.710), com o serviço de nuvem
**OpenDrive** e, em menor grau, com o jogo open-source **OpenRacer**. Para o MVP
interno é irrelevante; antes de publicar (build público, Steam, domínio, loja),
vale renomear ou qualificar o nome. Detalhes em [Riscos](#riscos-e-recomendações).

## Método

- **Código lido:** `README.md`, `VALIDATION.md`, `project.godot`,
  `scripts/main.gd`, `scripts/drive/car.gd`, `scripts/drive/car_model.gd`,
  `scripts/camera/chase_camera.gd`, `scripts/world/world.gd`,
  `scripts/world/road_network.gd`, `scripts/world/buildings.gd`,
  `scripts/ui/hud.gd`, `scripts/ui/pause_menu.gd`, `autoload/l10n.gd`,
  `tools/generate_audio.py`, `tools/validate.py`, `icon.svg`.
- **Jogo rodado:** `test/capture_runner.tscn` em janela 1280×720 — 6 capturas
  (`shot_0..5.png`) mostrando intro, estrada asfaltada na vila, saída para a
  grama com marcas de derrapagem, câmera ampla/capô; resumo do probe:
  `fps=91 draws=251 objects=414 bodies=2`.
- **Repositório auditado:** varredura de strings de copyright/licença/URL em
  todos os `.gd/.py/.tscn/.tres/.cfg/.godot/.md`; inventário de binários;
  regeneração dos WAVs por `tools/generate_audio.py` e comparação byte a byte.
- **Fontes web (consultadas em 2026-12-29):**
  - Slow Roads: <https://slowroads.io/>, <https://topograph.io/slowroads>
    (press kit), <https://store.steampowered.com/app/3431300/Slow_Roads/>,
    <https://www.pcgamer.com/explore-endless-roads-in-this-beautiful-driving-game-that-runs-in-your-browser/>,
    <https://web.dev/case-studies/slow-roads>
  - OpenRacer: <https://openracer.eu/>,
    <https://github.com/digi-chris/OpenRacer>,
    <https://github.com/WeArtStudioNL/openracer-agent-port>
  - BeamNG.drive: <https://www.beamng.com/game/about/physics/>,
    <https://en.wikipedia.org/wiki/BeamNG.drive>,
    <https://store.steampowered.com/app/284160>
  - Godot — Truck Town (demo oficial): <https://github.com/godotengine/godot-demo-projects/tree/master/3d/truck_town>
  - Kenney Starter Kit Racing: <https://github.com/KenneyNL/Starter-Kit-Racing>
  - kirca/godot_vehicle_arcade: <https://github.com/kirca/godot_vehicle_arcade>
  - Colisão de nome: <https://www.asam.net/standards/detail/opendrive/>,
    <https://trademarks.justia.com/792/68/asam-79268490.html>,
    <https://en.wikipedia.org/wiki/OpenDRIVE_(specification)>,
    <https://www.opendrive.com/>

## O que o OPEN DRIVE é hoje (descrito a partir do código e das capturas)

- **Nome e proposta:** "OPEN DRIVE — A relaxing low-poly driving sandbox";
  sandbox de direção sem disputa, contratos, progressão ou placar.
- **Mundo:** vale fixo de 640 m × 640 m (grade 129×129, semente fixa, sem
  geração em runtime) com colinas facetadas, uma lagoa, vila, celeiro/silo,
  moinho no mirante e praça. Sem clima, sem ciclo dia/noite, sem trânsito.
- **Estradas:** splines Catmull-Rom reamostradas por comprimento de arco que
  achatam o terreno; laço asfaltado (~770 m), trilha de terra (~480 m) e
  subida até o moinho; placas "VILA" e "LAGOA".
- **Carro:** cupê procedural low-poly (1,70 × 0,50 × 3,80 m, chanfros via
  `MeshKit`), terracota `#e0653f` com teto creme `#f2e5cb`, vidro `#1c313d`,
  rodas de 5 raios; sem interior, sem marca.
- **Física:** `RigidBody3D` + 4 raycasts de suspensão próprios
  (`scripts/drive/car.gd`), aderência por superfície (asfalto 1.0, terra 0.84,
  grama 0.68, lama 0.56, poça 0.74), freio de mão traseiro, 6 marchas por
  faixas de velocidade (0, 7, 13, 20, 28, 37, 60 m/s), força 6,6 kN, massa
  1150 kg. Não usa `VehicleBody3D`.
- **Câmera:** perseguidora com mola, 3 modos (chase/wide/hood), FOV por
  velocidade, anti-travessia e trauma de impacto.
- **Visual:** cor por vértice em um material compartilhado; árvores/arbustos/
  pedras/nuvens em `MultiMesh`; céu procedural azul `#3d6ea6` → horizonte
  `#f4cfa4`, névoa quente `#e9d3b4`, sol `(-38°, -52°)`; árvores de copa
  esférica e pinheiros cônicos, casas brancas de telha terracota.
- **UI/HUD:** velocímetro numérico grande no canto inferior esquerdo (km/h),
  três botões-pílula translúcidos no topo direito (Câmera/Som/Pausa), dica de
  controles que some em 9 s, cartão de intro com título e subtítulo, toasts;
  menu de pausa central com volume, controles e 5 ações; botões touch para
  celular. Fonte padrão do Godot, `StyleBoxFlat` escuro translúcido (raio 10).
- **Controles:** WASD/setas, Espaço freio de mão, R voltar à estrada, C câmera,
  Esc/P pausa, M mudo, F3 telemetria; preferências em `user://open_drive.cfg`.
- **Áudio:** 10 WAVs 16-bit mono 22,05 kHz sintetizados por
  `tools/generate_audio.py` (motor, derrapagem, vento, cascalho, ambiente,
  splash, thud, bump, metal, click); em runtime só há loops com pitch/volume
  guiados pela telemetria. Sem música.
- **Texto e documentação:** PT-BR e EN (`autoload/l10n.gd`), tom curto e
  calmo ("Um passeio sem pressa por estradas tranquilas."); README e
  VALIDATION detalhados, em português.

## Comparação por eixo

### Referências conhecidas (Slow Roads, OpenRacer, BeamNG.drive)

| Eixo | OPEN DRIVE | Slow Roads | OpenRacer | BeamNG.drive |
| --- | --- | --- | --- | --- |
| **Nome** | OPEN DRIVE (duas palavras genéricas; ver risco de marca) | Slow Roads®, marca de Topograph Interactive (Anslo) | OpenRacer (comunidade, GPLv3) | BeamNG.drive (marca comercial) |
| **Identidade visual** | Low-poly facetado, cor por vértice, copas esféricas, paleta quente de fim de tarde | 3D realista leve com texturas desenhadas à mão/fotos, grama e árvores detalhadas, shaders de terreno; foco em paisagem | Sim GT3 realista (Porsche 992 GT3 R em Portimão com LiDAR), HUD de corrida, três.js | Sim realista, soft-body, interiores e deformação; 12+ mapas |
| **Paleta** | Terracota/creme, verde `#6f9c4b`, céu azul→pêssego, névoa `#e9d3b4` | Cores naturais por estação/clima/hora do dia | Cinzas de pista, asfalto, HUD azul/branco | Realista, variada por mapa |
| **Modelo do carro** | Um cupê procedural chanfrado, sem interior, cor própria | 5 veículos (Coupe, Coach/Bus, Bike, Hatch, Sports) com interiors funcionais e personalização | Carros reais licenciados/glTF + editor de carros | Frota licenciada/ficcional com peças e tuning |
| **Mundo / terreno** | Vale fechado de 640 m, semente fixa, feito à mão no código (vila, lagoa, moinho) | Infinito, procedural por seed, 3 locais (Hills, Coast, Off-World) com clima/estação/hora | Circuito(s) reais (Portimão) + editor de pistas | 12+ mapas abertos, cenários e missões |
| **Estradas** | Splines Catmull-Rom que achatam o terreno; laço, trilha de terra e subida ao moinho | Midline gerada passo a passo (10 m) minimizando inclinação, nunca se cruza; 15 km de horizonte; estilos casual/winding/paved/off-road | Circuito real com 15 curvas; linha de corrida | Malhas de estrada manuais por mapa |
| **UI/HUD** | Minimalista: velocímetro, 3 botões, intro, pausa; sem mapa nem minimapa | Minimalista; configurações extensas, perfil, HUD de veículo | HUD de corrida completo: voltas, pneus, combustível, mapa, ghosts, editor | HUD de sim + menus + cenários + editor |
| **Controles** | WASD/setas, Espaço, R, C, Esc, M, F3; touch na tela | Teclado, gamepad, volante (sem FFB), touch; autodrive/autosteer/autospeed | Teclado, gamepad, volante com FFB, shifter | Teclado, gamepad, volante com FFB |
| **Física / código** | GDScript, `RigidBody3D` + raycasts próprios, aderência por superfície | JS/three.js custom, modelo arcade por veículo (steer lock, downforce, aero) | JS/three.js, GPLv3, soft-body de nós/barras, suspensão quarter-car, pneus térmicos | Engine própria (Torque3D derivada), soft-body nós/barras |
| **Áudio** | 10 WAVs sintetizados por script próprio, loops com pitch/volume; sem música | Samples gravados + música local/streaming no Steam | Som de motor calculado (port de engine-sim) via AudioWorklet | Áudio realista gravado |
| **Texto / documentação** | PT-BR e EN, tom calmo; README/VALIDATION em PT | EN + 13 idiomas no Steam; changelog público | EN; site com docs técnicas e "Built with Claude Code" | EN + vários idiomas; loja e wiki |

### Projetos abertos em Godot (referência de engine)

| Eixo | OPEN DRIVE | Godot Truck Town (demo oficial, MIT) | Kenney Starter Kit Racing (MIT; assets CC0) | kirca/godot_vehicle_arcade (sem licença declarada) |
| --- | --- | --- | --- | --- |
| **Proposta** | Sandbox relaxante; um cupê, um vale | Demo de caminhões e reboques | Template de corrida arcade em GridMap | Demo de física arcade (carro e moto) |
| **Física** | `RigidBody3D` + raycast próprio, grip por superfície | `VehicleBody3D` + joints (`ConeJointTwist3D`, `PinJoint3D`) | `VehicleBody3D` (controles arcade, fumaça) | Suspensão por raycast, resistência pneu/estrada |
| **Arte** | 100% procedural (malhas e cores em código) | GLB com créditos de terceiros (Sketchfab) | GLB/sons Kenney CC0 | Primitivas |
| **Mundo** | Vale procedural determinístico | Cidade montada à mão | Pistas por GridMap | Pista de teste |
| **UI/Controles** | HUD mínimo próprio, PT-BR/EN, touch | Speedometer, moods, touch (auto-acelera) | HUD de volta | Mínima |
| **O que coincide** | — | Engine Godot, WASD/setas, C para câmera, touch em mobile | Engine Godot, WASD, fumaça/derrapagem | Técnica de suspensão por raycast (amplamente publicada) |
| **O que difere** | — | Sem `VehicleBody3D`, sem caminhões, sem moods, sem cidade | Sem GridMap, sem GLB, sem corrida | Sem modo arcade, sem GridMap, sem GLB |

## Semelhanças específicas e classificação

| Semelhança observada | Com quem | Classificação | Ação |
| --- | --- | --- | --- |
| "Dirigir sem objetivo/placar, relaxar" | Slow Roads, gênero inteiro | Convenção de gênero | Nenhuma; é a proposta do produto |
| R volta à estrada; C alterna câmera; Espaço freio de mão; WASD/setas | Praticamente todo jogo de direção (Slow Roads, Truck Town, OpenRacer) | Convenção de gênero / ergonomia | Nenhuma |
| Câmera perseguidora com 3 modos e FOV por velocidade | Slow Roads (chase/far/first person, FOV por velocidade) | Convenção + recurso comum | Nenhuma |
| Velocímetro no canto + botões discretos no topo | HUDs minimalistas em geral | Escolha estética comum | Nenhuma |
| Cupê de dois lugares como veículo padrão | Slow Roads (Coupe), Starter Kit (carros) | Escolha comum; visual e construção próprios | Nenhuma |
| Estradas por spline que achatam o terreno | Técnica padrão de jogos de estrada | Implementação própria (Catmull-Rom, 2.5 m de espaçamento) | Nenhuma |
| Suspensão por raycast em `RigidBody3D` | kirca/godot_vehicle_arcade e tutoriais públicos | Técnica pública; código autoral (5 superfícies, 6 marchas, handbrake) | Nenhuma |
| Mundo low-poly de colinas com vila e lagoa | Vocabulário visual comum (não há copia de layout, modelos ou paleta de ninguém) | Próprio | Nenhuma |
| Nome com "OPEN" + termo de estrada | OpenRacer, ASAM OpenDRIVE, OpenDrive | **Risco de marca** | Ver abaixo |

### O que é claramente próprio

- O vale de 640 m com vila, lagoa, moinho no mirante, praça, placas "VILA" e
  "LAGOA", semente fixa e composição de câmera das capturas.
- O cupê chanfrado terracota/creme e todas as malhas procedurais (`MeshKit`,
  `MeshMerge`, `MultiMesh`).
- A física raycast com grip por superfície, 6 marchas por faixa e telemetria
  própria (F3).
- O conjunto de 10 WAVs sintetizados por script Python do próprio repo.
- A paleta de fim de tarde (céu `#3d6ea6`→`#f4cfa4`, névoa `#e9d3b4`), o HUD
  de pílulas e o cartão de intro.
- O tom de voz e os textos PT-BR/EN, o ícone SVG, README e VALIDATION.

## Riscos e recomendações

| # | Risco | Gravidade | Recomendação concreta |
| --- | --- | --- | --- |
| R1 | **Nome "OPEN DRIVE"** colide com a marca registrada **ASAM OpenDRIVE®** (US 6.791.710, ASAM e.V.), com o serviço **OpenDrive** (nuvem) e lembra **OpenRacer** | Média (alta antes de publicar) | Ainda no MVP, manter como codename. Antes de build público/Steam/domínio: buscar marca em INPI/USPTO e domínio; se houver conflito, renomear para algo próprio (ex.: um topônimo do vale, "Vale do Moinho", "Terracotta Valley", "Colina Aberta") ou qualificar claramente ("OPEN DRIVE — Valley Sandbox"). Não registrar marca nem publicar loja com o nome atual sem essa checagem. |
| R2 | Proximidade de pitch com **Slow Roads** ("relaxing driving", "só dirigir") pode fazer mídia/usuários lerem como clone | Baixa | Não copiar termos nem trade dress de Slow Roads (nem "endless", "zen", "slow"); posicionar o OPEN DRIVE pelo que é diferente: **vale pequeno e desenhado à mão, low-poly, offline, sem geração infinita, com física própria e objetos destrutíveis**. A página de Slow Roads é CC BY-NC-ND 4.0 — não reutilizar texto, imagens ou capturas dela. |
| R3 | Capturas/estilo "low-poly vibe" lembrar outros jogos cozy | Baixa | Manter a identidade já existente (terracota/creme, moinho, placas em PT-BR) e evitar seguir mudanças visuais de Slow Roads (ex.: modelos mais realistas, texturas fotorreferenciadas). |
| R4 | Adicionar no futuro assets externos sem licença | Média | Seguir `CREDITS.md`; usar a checklist de re-verificação em `CREDITS.md` em cada PR que tocar `audio/`, arte ou UI. |
| R5 | Reuso de código do CRASHWORKS (projeto anterior do mesmo autor) | Nenhuma | Já documentado no README; mesmo autor e mesma licença MIT. |
| R6 | Nomes de lugares genéricos ("VILA", "LAGOA") | Nenhuma | São genéricos e próprios; se quiser mais personalidade, criar topônimos próprios (ver checklist). |

### Recomendações de identidade para as próximas fases

1. Escolher um nome próprio (ou um topônimo do vale) antes de qualquer
   publicação externa — é a única ação com prazo real.
2. Manter a paleta quente de fim de tarde e o cupê terracota/creme como marca
   registrada visual do projeto; evitar trocar o carro por um modelo real.
3. Se um dia houver modo "viagem infinita"/procedural, diferenciar pelo visual
   e pelo nome; não usar os termos de Slow Roads.
4. Publicar a página do jogo com capturas próprias e a frase de posicionamento
   ("um vale pequeno, low-poly, feito à mão — não um mundo infinito").
5. Registrar cada asset novo em `CREDITS.md` na mesma PR.

## Checklist de identidade própria (próximas fases)

Copie para a PR/issue de cada fase e marque o que a mudança preserva.

**Paleta**
- [ ] Fundo/UI escuro translúcido (`#12141a` a ~50%) com texto creme `#f9f4ea`.
- [ ] Destaque terracota `#e0653f` e creme `#f2e5cb` (carro, CTAs quentes).
- [ ] Cenário: verde `#6f9c4b`, céu `#3d6ea6` → horizonte `#f4cfa4`, névoa
      `#e9d3b4`; sem cores saturadas fora dessa família.

**Formas**
- [ ] Chanfros arredondados (`MeshKit.bevel_box`) em veículos e props.
- [ ] Copas esféricas + pinheiros cônicos; casas brancas de telha terracota.
- [ ] UI com cantos 10 px, borda 1 px translúcida, sem gradientes pesados.

**Tipografia da UI**
- [ ] Fonte padrão do Godot (sem fonte externa) até haver licença registrada.
- [ ] Títulos em caixa alta ("OPEN DRIVE", "PAUSA"); corpo 15–22 px.
- [ ] Velocímetro numérico grande no canto inferior esquerdo; ações em
      pílulas no topo direito.

**Sons**
- [ ] Novos sons via `tools/generate_audio.py` (16-bit mono 22,05 kHz, loop
      por múltiplos inteiros de 1/duração); nada de samples sem licença.
- [ ] Motor/vento/derrapagem controlados por telemetria; UI com `click.wav`.

**Nomes de lugares e textos**
- [ ] Topônimos próprios e curtos, em PT-BR ("Vila", "Lagoa", "Moinho do
      Mirante", ou novos nomes do mesmo vale); placas em caixa alta.
- [ ] Tom de voz: calmo, direto, sem gírias e sem superlativos ("Um passeio
      sem pressa por estradas tranquilas.").
- [ ] EN espelhando o PT-BR em `autoload/l10n.gd`; sem termos de outros jogos
      ("zen", "endless", "slow").

**Controles e câmera**
- [ ] WASD/setas, Espaço, R, C, Esc/P, M, F3 mantidos; touch espelhando.
- [ ] Câmera perseguidora com mola + FOV por velocidade; modos
      perseguidora/ampla/capô.

**Governança**
- [ ] Nenhum asset novo sem entrada em `CREDITS.md` (autor, URL, licença,
      modificações).
- [ ] Antes de publicar: checar marca/domínio do nome escolhido.
