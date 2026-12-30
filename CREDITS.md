# CREDITS — OPEN DRIVE

Estado atual (verificado em 2026-12-29, base `develop` 28a9bc4; atualizado em
2026-12-30): **o conteúdo do OPEN DRIVE é próprio, com uma única exceção
registrada**, o Kenney Car Kit (CC0) em `models/cars/kenney/` — ver
[Kenney Car Kit](#kenney-car-kit-carroçarias-low-poly). Não há fontes, músicas
ou trechos de código de terceiros no repositório.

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
| Áudio (10 WAVs em `audio/`) | Sintetizado offline por `tools/generate_audio.py` (só stdlib: `wave`, `math`, `random`, `struct`) | Próprio — MIT | Regenerar o script reproduz os 10 arquivos byte a byte (comparado por hash/PCM em 2026-12-29) |
| Ícone (`icon.svg`) | SVG vetorial escrito à mão (sol, colina, estrada) | Próprio — MIT | `icon.svg`, sem fontes ou bitmaps embutidos |
| Malhas 3D (terreno, estradas, construções, vegetação, props, FX, rodas/cabine/lanternas/peças destacáveis dos carros) | Procedurais em runtime (`MeshKit`, `SurfaceTool`, `MultiMesh`, primitivas do Godot) | Próprio — MIT | — |
| Carroçarias dos carros (`models/cars/kenney/*.glb`) | Kenney Car Kit 3.1, recortado e refeito em `scripts/drive/car_kit.gd` | Kenney — CC0 1.0 | Ver [Kenney Car Kit](#kenney-car-kit-carroçarias-low-poly) abaixo |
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
