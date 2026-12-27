# CRASHWORKS — Laboratório de Impacto

Demo jogável de laboratório de impacto para **Godot 4.8 stable**. O jogador configura um veículo, carrega a potência, assiste ao impacto, revisa um replay cinematográfico e recebe um relatório com métricas, estrelas e recompensa. Não há humanos, sangue, game over punitivo, SDK de anúncios ou links externos dentro do jogo.

## 1. Versão alvo e restrições de web

- **Godot 4.8 stable**, GDScript com tipagem estática; sem C#.
- Renderer **Compatibility / WebGL2** (`gl_compatibility`) no `project.godot`, inclusive `rendering_method.web`.
- Export web **single-threaded**: `variant/thread_support=false` em `export_presets.cfg`.
- Física a 60 Hz em `_physics_process`; apresentação, cameras e scrub em `_process`.
- Áudio runtime somente com `AudioStreamWAV` importados. Não há síntese procedural, gerador de áudio, reverb ou doppler em runtime.
- O splash **TOQUE PARA ENTRAR** é o gesto que desbloqueia o áudio do navegador. O botão de mute no topo silencia todos os buses.
- Não há botão de fullscreen próprio; o portal controla isso.

## 2. Árvore do projeto

```text
CRASHWORKS/
├── project.godot
├── export_presets.cfg
├── default_bus_layout.tres
├── icon.svg
├── README.md
├── LICENSE
├── autoload/
│   ├── game_state.gd       # save local, dinheiro, upgrades, histórico
│   ├── audio_manager.gd    # WAV, unlock, mute global, pausa de foco
│   ├── ads_bridge.gd       # seam para futuros adaptadores, sem SDK
│   ├── l10n.gd             # EN + PT-BR
│   └── debug_overlay.gd    # F3: FPS, corpos, draw calls, physics
├── scenes/
│   ├── splash.tscn
│   └── main.tscn
├── test/
│   ├── stress.tscn         # N configurável, propositalmente acima do orçamento
│   ├── smoke_runner.*      # smoke do ciclo principal
│   ├── workflow_runner.*   # fluxo, audio, replay, save e reinícios
│   ├── splash_runner.*     # transição real splash → main
│   ├── stress_runner.*     # rebuild e telemetria da cena de estresse
│   └── debris_pool_runner.*  # identidade e limites do pool
├── scripts/
│   ├── main.gd             # states, launch, replay, report, contratos, UI actions
│   ├── lab_world.gd        # chamber, cameras, impacts, snapshots, quality
│   ├── vehicle_assembly.gd # chassis + panels/wheels + breakable 6DOF joints
│   ├── dummy_ragdoll.gd    # capsules/spheres + joints + ejection impulse
│   ├── obstacle.gd         # bricks, ramp, concrete, boxes, barrel, target
│   ├── debris_pool.gd      # fixed pool of 36 bodies, 6 s despawn
│   ├── replay_recorder.gd  # fixed-step transforms + prop visibility
│   ├── crash_metrics.gd    # damage, G, intrusion, stars, score, reward
│   ├── contract_book.gd    # three sequential demo contracts
│   ├── theme_factory.gd    # palette, materials, primitives, UI styles
│   ├── hud.gd              # responsive telemetry UI and modal panels
│   ├── splash.gd
│   └── stress.gd
├── tools/
│   ├── generate_sfx.gd     # EditorScript: synthesis + AudioStreamWAV.save_to_wav
│   └── serve_web.py        # local MIME application/wasm + optional .br/.gz
└── audio/
    ├── thud.wav
    ├── metal.wav
    ├── whoosh.wav
    ├── reward.wav
    ├── click.wav
    ├── contract.wav
    └── ambient.wav         # calm laboratory hum + pad, looped at runtime
```

As cenas são montadas por código para manter a demo autocontida e sem assets externos. Os primitivos são low-poly e os materiais usam a paleta âmbar/ciano/osso/grafite.

## 3. Rodar no editor

1. Abra a pasta do projeto no **Godot 4.8 stable**.
2. Deixe o editor importar os sete WAVs e os scripts (`F5` no editor também importa).
3. Pressione **F5 / Executar Projeto**. O splash aparece; um clique/toque entra diretamente na câmara.
4. Para testar a cena de estresse isoladamente, abra `test/stress.tscn` e use **Executar Cena**, ou navegue até ela pelo project manager.

### Gerar os SFX novamente (opcional)

Os WAVs já estão incluídos para que o projeto funcione sem etapa adicional. Para regenerá-los:

1. Abra `tools/generate_sfx.gd` no Script Editor.
2. Execute o **EditorScript** com o botão **Run** da aba de script.
3. O script cria `res://audio/` se necessário, sintetiza PCM 16-bit mono a 22.050 Hz e chama `AudioStreamWAV.save_to_wav()` para `thud`, `metal`, `whoosh`, `reward`, `click`, `contract` e `ambient`.
4. Volte ao projeto e deixe o editor reimportar os arquivos. O runtime apenas carrega e toca esses streams.

## 4. Controles

| Ação | Desktop | Touch / mobile |
| --- | --- | --- |
| Entrar / desbloquear áudio | clique em **TOQUE PARA ENTRAR** | toque no splash |
| Posicionar obstáculo | arraste o obstáculo no chão | arraste com o dedo |
| Ângulo da rampa | arraste verticalmente com o botão direito ou use o slider | slider de ângulo |
| Posição inicial | slider | slider |
| Carregar e lançar | segure **ESPAÇO** ou o botão grande; solte | segure e solte o botão grande |
| Câmera | **C** ou botão | botão de câmera |
| Slow-mo manual | **V** ou botão SLOW-MO | botão SLOW-MO |
| Replay / play-pause | botão REPLAY | botão REPLAY |
| Scrub e velocidade | sliders no replay | sliders no replay |
| Câmeras prontas | ÓRBITA, CLOSE, CHASE | botões grandes no replay |
| Relatório | **TAB** ou botão | botão REPORT |
| Restart instantâneo | **R** ou botão | botão RESTART |
| Mute global | **M** ou botão no topo | botão no topo |
| Zen | **Z** ou botão no topo | botão no topo |
| Pausa | **ESC** | botão de pausa do sistema/ESC quando disponível |
| Debug | **F3** | teclado conectado, se disponível |

O replay permite órbita livre arrastando a câmara, além das câmeras de impacto e chase. A velocidade vai de 0,1× a 1,0×. Sair do replay/restaurar o lab recupera o snapshot de física capturado antes de reiniciar o próximo teste.

## 5. Export Web single-thread

1. No editor, baixe os **export templates correspondentes à versão 4.8 stable** em *Manage Export Templates*.
2. Abra *Project → Export*, selecione o preset **Web** já incluído em `export_presets.cfg`.
3. Confirme:
   - `variant/thread_support=false`;
   - renderer Compatibility no projeto, inclusive `rendering_method.web=gl_compatibility`;
   - `html/canvas_resize_policy=2` para redimensionamento;
   - caminho de saída `build/index.html`.
4. Exporte para desktop/web com os templates oficiais. Não ative threads, Forward+ ou Mobile.
5. Para reduzir payload, use o template web otimizado da versão instalada, desabilite features não utilizadas e remova assets que não fazem parte da demo. Não inclua templates de depuração no pacote de produção.
6. Opcionalmente comprima os artefatos no servidor:

```bash
gzip -9 -k build/index.wasm
# se o Brotli estiver instalado:
brotli -f -k build/index.wasm
```

O `.wasm` normalmente reduz bastante com gzip/Brotli. Os arquivos `.br` e `.gz` são opcionais; o export funciona sem eles.

### Servir localmente

```bash
python3 tools/serve_web.py build 8000
```

Abra `http://localhost:8000/`. O servidor define `application/wasm` para `.wasm`, `application/octet-stream` para `.pck` e serve `.br`/`.gz` quando o navegador aceita a compressão. Não são necessários headers COOP/COEP porque o export é single-threaded. Em produção, configure o mesmo MIME e compressão no CDN/servidor do portal.

## 6. Teste no celular e orçamento

1. Abra `test/stress.tscn` no editor ou exporte uma build para o dispositivo.
2. Use o `SpinBox` da tela ou a propriedade exportada `body_count` (1–300) e pressione **APPLY**.
3. Observe **F3** (ou o readout da cena de estresse): FPS, corpos ativos, draw calls e tempo de physics.
4. A cena de estresse é propositalmente capaz de exceder o orçamento; ela serve para medir o aparelho antes de confiar no conteúdo.

Orçamento da demo normal:

- até **70 corpos ativos** no chamber;
- pool fixo de **36 debris** (limite de projeto 60), despawn após aproximadamente 6 s;
- sleeping bodies ativado;
- uma directional light com sombra na qualidade Alta/Média; sombra blob, névoa e menos partículas na Baixa;
- pool de debris reduz para 24 (Média) ou 14 (Baixa);
- primitivos low-poly, materiais procedurais e luzes emissivas fake;
- meta de draw calls de até aproximadamente 150 no chamber normal. **Os números reais dependem do dispositivo e devem ser medidos na cena de estresse.**

## 7. Física, dano, replay e relatório

- O chassi é um `RigidBody3D`; painéis e rodas são corpos conectados por `Generic6DOFJoint3D`.
- As juntas são monitoradas em physics. Acima do threshold de velocidade, a junta é removida e a peça vira corpo livre.
- A deformação é uma crumple procedural nos meshes afetados, não uma animação predefinida. Chunks, faíscas e fumaça/poeira acompanham o evento.
- `dano = f(velocidade_relative, massa, ângulo frontal, rigidez)` é calculado em `crash_metrics.gd`; pico de G usa `|Δv| / dt / 9.81`.
- O dummy é abstrato, com quadrantes preto/osso, cápsulas e juntas. O ejetor aplica impulse no torso e libera as articulações.
- O barril aplica um impulso radial, sem gore e sem dano a humanos.
- O recorder salva transforms em steps fixos e visibilidade dos props. O replay pausa a simulation, permite scrub/velocidade/câmeras e restaura o snapshot ao sair.
- O relatório mostra velocidade, pico de G, amassado, peças, ejeção, dano, estrelas, recorde e os últimos cinco runs. O save usa `user://crashworks_save.json`.
- Os três contratos são sequenciais e verificam métricas do run do lançamento. Zen pausa a progresão de contratos.

## 8. Monetização e AdsBridge

`autoload/ads_bridge.gd` expõe `request_interstitial()` entre contratos e `request_rewarded(id)` no botão de recompensa do relatório. A demo **não carrega SDK e não exibe anúncios**. Os métodos são o ponto de integração futura para um adaptador de portal. O bônus 2× está claramente marcado como demo local.

## 9. Validação realizada neste workspace

### Baseline Godot 4.3 (antes da migração)

**Verificado de fato:**

- Um binário local Godot `4.3.stable.custom_build` foi compilado a partir das fontes 4.3. O import headless isolado do editor terminou com exit code 0; o log contém somente o aviso de build sobre oclusão desativada.
- Todos os arquivos `.gd`, incluindo os runners de teste, passaram no parser GDScript do `gdtoolkit` (`gdparse`, exit code 0). Isso valida sintaxe, não substitui a execução pelo Godot.
- A paridade das chaves EN/PT-BR foi verificada: 190 chaves em cada idioma, sem chaves faltando.
- Os sete WAVs estão presentes como PCM 16-bit mono a 22.050 Hz. O runtime carrega os streams importados; a geração opcional por `tools/generate_sfx.gd` não foi executada neste workspace.
- `test/splash_runner.gd` (executado via `--script`) executou a transição real do splash para `res://scenes/main.tscn`: `SPLASH_FAILURES=0`.
- `test/smoke_runner.tscn` executou LAB → RUN → impacto → REPLAY → REPORT → replay do relatório → restart, com exit code 0 e sem diagnósticos de mesh no log validado. Várias execuções repetidas também passaram.
- `test/workflow_runner.tscn` passou com `WORKFLOW_FAILURES=0`: unlock de audio, estado de reprodução de SFX, mute em todos os buses, pausa/resume do ambiente, HUD, qualidade, idioma, obstáculos, lançamento/impacto, scrub e play/pause do replay, relatório/recompensa, save/reload e 10 reinícios. O save também foi relido em um segundo processo, confirmando dinheiro, contratos e a quantidade de registros de histórico.
- `test/stress_runner.tscn` passou com `STRESS_FAILURES=0`, cobrindo 120 → 17 → 40 corpos, rebuild e limpeza. FPS e draw calls headless (`1` e `0` no log) não são evidência de desempenho.
- `test/debris_pool_runner.tscn` passou com `DEBRIS_POOL_FAILURES=0`: reutiliza a mesma instância de `RigidBody3D` e o mesmo `BoxMesh`, resize do mesh, limite, `trim_to_limit` e reset.
- Um fixture local de `tools/serve_web.py` confirmou `application/wasm`, `application/octet-stream` para `.pck`, descompressão gzip com `Vary: Accept-Encoding` e ausência de COOP/COEP.

**Ainda pendente ou não verificado:**

- No baseline 4.3, o export Web foi tentado, mas o Godot não encontrou `web_nothreads_debug.zip` nem `web_nothreads_release.zip`. Não há build Web validada nem teste de execução no navegador neste workspace.
- Não há teste visual com renderizador real, input/audio em hardware, Chrome/Edge/Firefox, touch mobile ou medição de FPS/draw calls/payload no dispositivo alvo.
- Para release, use o Godot 4.8 stable oficial e os templates de export da mesma versão; o binário local é apenas para validação.

### Migração para Godot 4.8

**Verificado de fato:**

- Alvo atualizado para `4.8` e renderer Compatibility configurado para desktop, mobile e Web.
- Um binário local `4.8.stable.custom_build` foi compilado a partir da tag oficial `4.8-stable` (`6b1d9928daae3867beddb1110a99468b4b09cf34`). Para caber na memória do workspace, foi usado um build mínimo de validação, sem as traduções da documentação do editor e sem fontconfig; o GDScript, as cenas e o renderer Compatibility foram mantidos.
- O import headless do editor terminou com exit code 0. Os diagnósticos foram restritos ao fontconfig desativado no build mínimo; não houve erros de script ou de recurso do projeto.
- Todos os arquivos `.gd`, incluindo os runners, passaram no `gdparse` (exit code 0). A auditoria das mudanças de API do guia oficial 4.8 não encontrou usos afetados no projeto.
- `test/smoke_runner.tscn`, `test/workflow_runner.tscn`, `test/splash_runner.gd`, `test/stress_runner.tscn` e `test/debris_pool_runner.tscn` executaram com exit code 0. Workflow, splash, stress e debris pool registraram zero falhas; o smoke cobriu impacto, replay, relatório, replay do relatório e restart.
- O save foi relido em um segundo processo 4.8 com os mesmos valores do JSON (`money=2099`, `completed_contracts=1`, `history=1`) e `SAVE_SECOND_PROCESS_FAILURES=0`.
- O export somente de dados `--export-pack Web` terminou com exit code 0 e gerou um PCK de 679 KB. O smoke também executou diretamente desse PCK, com exit code 0 e sem erros de script ou recurso.
- O import 4.8 gerou os 24 arquivos `.gd.uid` dos scripts e atualizou as opções de `icon.svg.import`.

**Ainda pendente ou não verificado:**

- O export Web completo não foi validado: os templates oficiais 4.8 não puderam ser baixados neste sandbox porque o redirect para `release-assets.githubusercontent.com` foi bloqueado. Não há HTML/WASM exportado nem teste de execução no navegador.
- Permanecem pendentes os testes visuais com renderizador real, input/audio em hardware, navegadores, touch mobile e medição de desempenho no dispositivo alvo.

Nenhum resultado de teste de navegador, celular ou desempenho em dispositivo real é afirmado nesta entrega.
