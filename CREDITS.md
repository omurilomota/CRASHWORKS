# CREDITS — OPEN DRIVE

Estado atual (verificado em 2026-12-29, base `develop` 28a9bc4; atualizado em
2026-12-30): **o conteúdo do OPEN DRIVE é próprio, com duas exceções
registradas** — o Kenney Car Kit (CC0) em `models/cars/kenney/`, ver
[Kenney Car Kit](#kenney-car-kit-carroçarias-low-poly), e os 12 WAVs de
`audio/`, gravações CC0 (e uma CC-BY 3.0) creditadas na seção
[Áudio gravado](#áudio-gravado-cc0--cc-by-30). Não há fontes, músicas ou
trechos de código de terceiros no repositório.

## Política de assets externos

1. **Só entra asset com licença explícita e verificável.** Nada de "achei na
   internet", rip de jogo comercial ou arquivo sem origem.
2. **Licenças aceitas:** CC0 (preferida para arte e som), CC-BY 4.0 (com
   crédito), MIT / Apache-2.0 / BSD para código ou ferramentas. CC-BY-NC,
   CC-BY-ND, GPL e "todos os direitos reservados" **não** entram sem aprovação
   explícita do dono do projeto, porque travam uso comercial e derivados.
3. **Registro obrigatório** em `CREDITS.md` na mesma PR que adiciona o asset:
   autor, URL de origem, licença (com link), arquivo(s) e modificações feitas.
4. **Sem marcas, personagens ou trade dress de terceiros.** Veículos, nomes de
   lugares e sons devem ser genéricos ou próprios, nunca uma cópia reconhecível
   de um modelo real, de outro jogo ou de uma franquia.
5. **Sem asset de jogo comercial** (Slow Roads, BeamNG.drive, OpenRacer, Forza,
   etc.), mesmo que o arquivo circule por aí. Ideias e convenções de gênero
   (câmera perseguidora, WASD, "R para voltar à estrada") não são assets, mas
   arte, áudio, texto e código não podem ser reaproveitados.
6. **Assets gerados pelo próprio repo** (scripts em `tools/`, malhas
   procedurais em `scripts/art/`, SVG do ícone) são considerados próprios e
   licenciados junto com o projeto sob MIT (ver `LICENSE`).

## Estado atual

| Categoria | Origem | Autor / licença | Evidência |
| --- | --- | --- | --- |
| Código GDScript (`scripts/`, `autoload/`, `test/`) | Escrito para o OPEN DRIVE; reaproveita ideias e utilitários do CRASHWORKS, que é do mesmo autor e do mesmo repositório | Murilo Mota — MIT (`LICENSE`, © 2026) | `git log`; nenhum arquivo com cabeçalho de terceiros |
| Áudio (12 WAVs em `audio/`) | Gravações CC0 / CC-BY 3.0 editadas offline por `tools/generate_audio.py` | Ver seção [Áudio gravado](#áudio-gravado-cc0--cc-by-30) | Licenças e URLs de origem por arquivo na seção abaixo; fontes não ficam no repo, só os WAVs processados |
| Ícone (`icon.svg`) | SVG vetorial escrito à mão (sol, colina, estrada) | Próprio — MIT | `icon.svg`, sem fontes ou bitmaps embutidos |
| Malhas 3D (terreno, estradas, construções, vegetação, props, FX, rodas/cabine/lanternas/peças destacáveis dos carros) | Procedurais em runtime (`MeshKit`, `SurfaceTool`, `MultiMesh`, primitivas do Godot) | Próprio — MIT | — |
| Carroçarias dos carros (`models/cars/kenney/*.glb`) | Kenney Car Kit 3.1, recortado e refeito em `scripts/drive/car_kit.gd` (van e reserva) | Kenney — CC0 1.0 | Ver [Kenney Car Kit](#kenney-car-kit-carroçarias-low-poly) abaixo |
| Carroçarias de artista (`models/cars/extra/*.glb`) | 2015 Dodge Challenger (Grzybek), Mitsubishi L200 (Muhammad Reyhan), Sports Hatchback (ReppenThe303), via Poly Pizza; refeitas em `scripts/drive/artist_kit.gd` | CC-BY 3.0 — crédito obrigatório | Ver [Carros de artista (CC-BY 3.0)](#carros-de-artista-cc-by-30) abaixo |
| Texturas / sprites | Nenhuma em tempo de execução; `models/cars/kenney/Textures/colormap.png` só é lida na importação para classificar as faces do kit | Próprio — MIT / Kenney — CC0 | `find . -name '*.png' -o -name '*.jpg' -o -name '*.webp'` só acha a paleta do kit (fora de `.godot/`) |
| Fontes | Fonte padrão do tema do Godot (embutida no engine) | Godot Engine — MIT | Nenhum `.ttf`, `.otf` ou `.woff` no repo |
| UI / HUD | Construída em código (`scripts/ui/hud.gd`, `pause_menu.gd`) com `StyleBoxFlat` | Próprio — MIT | — |
| Textos (PT-BR / EN) | Escritos para o projeto (`autoload/l10n.gd`) | Próprio — MIT | — |
| Engine / templates de exportação | Godot Engine 4.8 stable | Godot Foundation — MIT | Dependência de runtime, não redistribuída no repo |
| `.import` e `.uid` | Gerados pelo Godot ao importar o projeto | Godot Engine | Recriáveis com `godot --headless --path . --import` |

Nenhum comentário de copyright de terceiros, link externo de asset ou arquivo
binário sem origem foi encontrado no repositório (varredura por
`copyright|license|http(s)://|third-party|credit` em `.gd`, `.py`, `.tscn`,
`.tres`, `.cfg`, `.godot` e `.md`), exceto os arquivos do Kenney Car Kit
listados abaixo, que trazem a própria licença em `models/cars/kenney/License.txt`.

## Assets externos

### Kenney Car Kit (carroçarias low-poly)

- **Arquivos:** `models/cars/kenney/sedan-sports.glb`, `models/cars/kenney/hatchback-sports.glb`, `models/cars/kenney/truck.glb`, `models/cars/kenney/van.glb`, `models/cars/kenney/Textures/colormap.png`, `models/cars/kenney/License.txt` (licença original do pacote)
- **Autor:** Kenney (www.kenney.nl)
- **Origem:** https://kenney.nl/assets/car-kit — pacote "Car Kit 3.1", 45 assets, baixado em 2026-12-29
- **Licença:** CC0 1.0 Universal (domínio público) — https://creativecommons.org/publicdomain/zero/1.0/
- **Modificações:** dos 45 modelos do pacote só entraram as quatro carroçarias usadas pelo jogo (cupê, picape, hatch e van). As malhas não são desenhadas com a textura original: `scripts/drive/car_kit.gd` lê cada `.glb` e a paleta `colormap.png`, reclassifica cada triângulo pela cor da paleta em `paint` / `trim` / `chrome` / `plate` / `glass`, reescala e reposiciona os eixos para casar com o trem de rodagem do jogo (bitola, entre-eixos e raio do pneu de `CarModel`) e reemite os triângulos com os materiais planos da casa. As rodas saem da malha de roda do próprio kit (redimensionada e espelhada); vidros, cabine, lanternas e peças destacáveis (retrovisores, bagageiro, para-choques, escapamento) são geometria própria do OPEN DRIVE.

### Carros de artista (CC-BY 3.0)

Os três modelos entraram em 2026-12-30 para as carrocerias de cupê, picape e
hatch (a van continua no Kenney Car Kit, CC0). As malhas são reescritas em
tempo de carga por `scripts/drive/artist_kit.gd`: cada `.glb` é orientado,
escalado para os entre-eixos e o raio de roda do jogo, tem os materiais
remapeados para a paleta da casa (`paint`, `trim`, `chrome`, `plate`, `amber`,
`glass`), os painéis de porta, capô e tampa separados em lotes próprios (para
amassar e soltar) e as rodas normalizadas para o pneu do jogo.

- **2015 Dodge Challenger** — `models/cars/extra/challenger.glb`
  - **Autor:** Grzybek
  - **Origem:** https://poly.pizza/m/1jB8I4t5w4
  - **Licença:** CC-BY 3.0 (https://creativecommons.org/licenses/by/3.0/)
  - **Modificações:** orientação, escala, remapeamento de materiais, divisão de painéis e normalização das rodas, como descrito acima.
- **Mitsubishi L200** — `models/cars/extra/l200.glb`
  - **Autor:** Muhammad Reyhan
  - **Origem:** https://poly.pizza/m/4qjS9tFhsJg
  - **Licença:** CC-BY 3.0 (https://creativecommons.org/licenses/by/3.0/)
  - **Modificações:** as mesmas do modelo acima (materiais classificados por nome/cor).
- **Sports Hatchback** — `models/cars/extra/hatch.glb`
  - **Autor:** ReppenThe303
  - **Origem:** https://poly.pizza/m/DobtD8JyoW
  - **Licença:** CC-BY 3.0 (https://creativecommons.org/licenses/by/3.0/)
  - **Modificações:** as mesmas do modelo acima (rodas compostas por aro + pneu do próprio arquivo).

Crédito obrigatório (CC-BY 3.0): *"2015 Dodge Challenger" por Grzybek,
"Mitsubishi L200" por Muhammad Reyhan e "Sports Hatchback" por ReppenThe303,
via Poly Pizza, licença CC-BY 3.0, com as modificações listadas.*

Observação de marca: o jogo não usa nomes de montadora nem logotipos — os
carros aparecem como "Coupé", "Pickup" e "Hatch". Antes de uma build pública
com uso comercial, vale reavaliar se os modelos reconhecíveis de veículos reais
são aceitáveis para a política de marca do projeto (item 4 da política acima).

## Áudio gravado (CC0 / CC-BY 3.0)

Os 12 WAVs de `audio/` substituem a síntese antiga por gravações reais. Todos
foram convertidos para mono, 22.05 kHz, 16-bit PCM; loops foram cortados e
crossfaded (loop do arquivo inteiro) e todos passaram por normalização de pico.
O script `tools/generate_audio.py` baixa cada fonte para um cache local
(`~/.cache/open_drive_audio`), refaz o processamento e é reproduzível
(`pip install numpy soundfile`; as fontes não são versionadas).

| Arquivo | Autor | Origem | Licença | Modificações |
| --- | --- | --- | --- | --- |
| `engine_loop.wav` | domasx2 | https://opengameart.org/content/racing-car-engine-sound-loops (`loop_2.wav`) | CC0 1.0 (https://creativecommons.org/publicdomain/zero/1.0/) | reamostrado de 44.1 kHz, repetido em tile com crossfade de 0.10 s até 2.0 s, normalizado |
| `skid_loop.wav` | audible-edge (Tom Haigh), edição de loop por qubodup (Iwan Gabovitch) | https://opengameart.org/content/car-tire-squeal-skid-loop (`tires_squal_loop.wav`) | **CC-BY 3.0** (https://creativecommons.org/licenses/by/3.0/) | reamostrado de 96 kHz/24-bit, 2.0 s dos 3.0 s, crossfade de 0.25 s, normalizado |
| `wind_loop.wav` | IgnasD | https://opengameart.org/content/wind (`wind.zip`, `Wind.ogg`) | CC0 1.0 | reamostrado de 44.1 kHz, 3.0 s, crossfade de 0.40 s, normalizado |
| `gravel_loop.wav` | seth-m | https://freesound.org/people/seth-m/sounds/341069/ (`gravel road`, preview HQ MP3) | CC0 1.0 | trecho de 2.5 s, mono, crossfade de 0.20 s, normalizado |
| `ambient_loop.wav` | IgnasD | https://opengameart.org/content/wind (`wind.zip`, `Wind2.ogg`) | CC0 1.0 | sem pássaros (0.6.0): `Wind2.ogg` reamostrado, passa-baixa duplo em 700 Hz e 400 Hz, 6.0 s, crossfade de 0.60 s, normalizado a 0.38 |
| `rain_loop.wav` | rubberduck | https://opengameart.org/content/40-cc0-water-splash-slime-sfx (`water-splash-slime-sfx.zip`, `loop_rain.ogg`) | CC0 1.0 | reamostrado de 48 kHz, 3.5 s, crossfade de 0.30 s, normalizado |
| `snow_loop.wav` | IgnasD | https://opengameart.org/content/wind (`wind.zip`, `Wind2.ogg`) | CC0 1.0 | passa-baixa em 380 Hz sobre o vento, 3.0 s, crossfade de 0.50 s, normalizado (hush suave de neve) |
| `splash.wav` | rubberduck | https://opengameart.org/content/40-cc0-water-splash-slime-sfx (`splash_08.ogg`) | CC0 1.0 | reamostrado de 48 kHz, cortado em 0.58 s, fade-in/out, normalizado |
| `thud.wav` | Kenney (www.kenney.nl) | https://kenney.nl/assets/impact-sounds (`impactSoft_heavy_000.ogg`, espelho https://github.com/mge372585-png/kenney-audio-packs) | CC0 1.0 | reamostrado de 44.1 kHz, cortado em 0.50 s, normalizado |
| `bump.wav` | Kenney (www.kenney.nl) | https://kenney.nl/assets/impact-sounds (`impactWood_medium_000.ogg`, mesmo espelho) | CC0 1.0 | reamostrado de 44.1 kHz, cortado em 0.29 s, normalizado |
| `metal.wav` | Kenney (www.kenney.nl) | https://kenney.nl/assets/impact-sounds (`impactMetal_medium_000.ogg`, mesmo espelho) | CC0 1.0 | reamostrado de 44.1 kHz, cortado em 0.27 s, normalizado |
| `click.wav` | Kenney (www.kenney.nl) | https://kenney.nl/assets/interface-sounds (`click_001.ogg`, mesmo espelho) | CC0 1.0 | reamostrado de 44.1 kHz, cortado em 0.07 s, normalizado |

Crédito obrigatório da única fonte CC-BY: *"Car tire squeal skid loop" por
audible-edge (Tom Haigh), loop edit por qubodup (Iwan Gabovitch), licença
CC-BY 3.0, via OpenGameArt.*

## Como registrar um asset externo no futuro

Adicione uma linha na tabela acima e, se o asset tiver crédito obrigatório,
uma seção no formato:

```markdown
### <Nome do asset>

- **Arquivo:** `caminho/no/repo.ext`
- **Autor:** <nome / handle>
- **Origem:** <URL da página original>
- **Licença:** <CC0 1.0 | CC-BY 4.0 | MIT | ...> (<URL da licença>)
- **Modificações:** <ex.: recortado, reamostrado para 22.05 kHz, recolorido>
```

## Re-verificação rápida

```bash
python tools/validate.py
python tools/generate_audio.py   # e conferir `git status audio/` limpo
git ls-files | grep -Ei '\.(png|jpg|jpeg|webp|glb|gltf|obj|fbx|blend|ttf|otf|ogg|mp3)$'
grep -rniE 'copyright|third.?party|license' --include='*.gd' --include='*.py' .
```

A auditoria de originalidade frente a outros jogos (Slow Roads, OpenRacer,
BeamNG.drive e projetos Godot) está em [`docs/ORIGINALITY.md`](docs/ORIGINALITY.md).
