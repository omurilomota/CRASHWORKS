# CRASHWORKS — Laboratório de Impacto

Demo jogável de laboratório de impacto para **Godot 4.8 stable**. Configure um veículo, defina o lançamento, assista ao impacto, revise o replay e receba métricas, estrelas e recompensa. Robôs são abstratos; não há humanos, sangue, SDK de anúncios ou assets externos.

## 1. Target e restrições

- Godot 4.8, GDScript tipado, sem C#; renderer **Compatibility / WebGL2**.
- Física explícita a **60 Hz** em `_physics_process`; apresentação, câmera e scrub em `_process`.
- Export Web **single-threaded** (`variant/thread_support=false`).
- Áudio runtime somente com `AudioStreamWAV` importados. A síntese fica no EditorScript `tools/generate_sfx.gd`; não há generator, reverb ou Doppler em runtime.
- CPUParticles apenas. Não são usados GPUParticles, Decal, SDFGI, VoxelGI, volumetric fog ou ReflectionProbe.
- O splash **TOQUE PARA ENTRAR** desbloqueia o áudio. Não há botão de fullscreen próprio.

## 2. Estrutura principal

```text
autoload/
  game_state.gd          # save v2 aditivo, progresso, settings, histórico em memória
  audio_manager.gd       # WAV, buses, unlock, mute e volumes
  l10n.gd                # EN + PT-BR
  debug_overlay.gd       # F3 telemetry
scripts/
  main.gd                # Phase, launch, replay, report e actions HUD
  lab_world.gd           # chamber, physics groups, snapshots e cameras
  art/mesh_kit.gd        # cached procedural geometry/textures
  vehicle_assembly.gd    # Buggy/Van/Truck + localized panel damage
  dummy_ragdoll.gd       # abstract robot
  obstacle.gd            # bricks/ramp/concrete/boxes/barrel/target
  fx/impact_director.gd  # pooled CPUParticles/quads and overlays
  camera/camera_director.gd # ten camera modes, auto cuts and photo mode
  replay_recorder.gd     # fixed-step events/transforms/trauma/speed
  ui/replay_timeline.gd  # colored markers and mouse/touch scrub
  configurator.gd        # exact km/h, commands, presets and randomize
  configurator_command.gd # executable undo/redo commands
  quality_director.gd    # hysteretic auto-quality
  input_setup.gd         # keyboard/gamepad InputMap
  tutorial.gd            # contextual hints
  contract_book.gd       # six contracts
test/
  smoke_runner.*, workflow_runner.*, splash_runner.*, stress_runner.*, debris_pool_runner.*
  camera_runner.*, configurator_runner.*, replay_timeline_runner.*
  contracts_runner.*, l10n_runner.*, save_migration_runner.*
  determinism_runner.*, perf_budget_runner.*
tools/
  generate_sfx.gd        # 17 SFX + ambient = 18 WAVs
  validate.py            # static acceptance checks
  serve_web.py           # local Web server with WASM MIME
```

As cenas são montadas por código para manter o projeto autocontido. A paleta e os helpers permanecem em `ThemeFactory`.

## 3. Rodar e gerar áudio

1. Abra o projeto no **Godot 4.8 stable** e deixe a importação completar.
2. Pressure **F5**. O splash entra na câmara com clique/toque.
3. Para regenerar os sons, abra `tools/generate_sfx.gd` no Script Editor e execute o **EditorScript**. Ele grava PCM 16-bit mono a 22.050 Hz em `res://audio/`; volte ao editor para reimportar os 18 WAVs.
4. Para estresse isoladamente, abra `test/stress.tscn` e use **Executar Cena**.

Os runners podem ser executados com o binário Godot, por exemplo:

```bash
godot --headless --path . test/smoke_runner.tscn
godot --headless --path . test/workflow_runner.tscn
godot --headless --path . test/camera_runner.tscn
godot --headless --path . test/configurator_runner.tscn
godot --headless --path . test/replay_timeline_runner.tscn
godot --headless --path . test/contracts_runner.tscn
godot --headless --path . test/l10n_runner.tscn
godot --headless --path . test/save_migration_runner.tscn
godot --headless --path . test/determinism_runner.tscn
godot --headless --path . test/perf_budget_runner.tscn
python3 tools/validate.py
```

Cada runner imprime `*_FAILURES=N` e retorna exit code 0 somente sem falhas. Os runners de save/preset usam arquivos `user://` isolated e não devem ser usados para apagar o save real.

## 4. Controles

| Ação | Desktop / gamepad | Touch / mobile |
| --- | --- | --- |
| Entrar / desbloquear áudio | clique ou toque no splash | toque no splash |
| Posicionar obstáculo | arraste no chão | arraste com o dedo |
| Ângulo da rampa | right-drag vertical ou slider | slider |
| Posição inicial | slider | slider |
| Carregar e lançar | segure **ESPAÇO** ou botão; gamepad **A** | segure e solte o botão |
| Câmera | **C** / gamepad **X** | botão de câmera |
| Slow-mo | **V** / gamepad D-pad up | botão SLOW-MO |
| Replay / play-pause | botão REPLAY / gamepad D-pad down | botão REPLAY |
| Scrub e velocidade | sliders / timeline | sliders / timeline |
| Frame-step | **.** / gamepad left shoulder | botão FRAME STEP |
| Loop A/B | botões A, B e LOOP | botões grandes |
| Override de ângulo do replay | slider YAW / botão OVERRIDE | slider e botão |
| Câmeras | órbita, close, chase, hood, cockpit, wheel, side, top, free, photo | botões e gestos |
| Relatório | **TAB** ou botão | botão REPORT |
| Restart | **R** / gamepad **Y** | botão RESTART |
| Pausa | **ESC/P** / gamepad **B/Start** | botão de pausa |
| Mute | **M** ou botão no topo | botão no topo |
| Zen / Diário | **Z** ou botões no topo | botões no topo |
| Debug | **F3** | teclado conectado |

Os controles têm foco de teclado/gamepad e alvos de pelo menos 44 px. Nos campos de texto, os atalhos globais não interceptam a digitação.

## 5. Configurador, replay e histórico

- O cap é **8 obstáculos do jogador**; os obstáculos iniciais do layout não contam. A UI mostra `player_count/8`.
- Snap de **0,5 m**, rotação de **15°**, duplicar/deletar, undo/redo, presets JSON e randomize seedado.
- O km/h exibido e a potência de launch usam a mesma inverse, incluindo power do veículo e upgrades.
- Replay grava eventos, trauma e velocidade do chassi em steps de **1/60 s**, com até **1800 frames**. Speed vai de **0,05× a 2,0×**.
- O histórico mantém até cinco runs persistidos, thumbnails em memória e **três replays em memória**. Thumbnails/frames não são serializados no save v2.
- Save v2 preserva dados v1; comparação, favorito e export de setup estão no painel de histórico.

## 6. Conteúdo e performance

- Seis contratos sequenciais, dois cosméticos funcionais na garage, estatísticas Zen e desafio diário com seed derivado da data UTC.
- Tutorial contextual dispensável para lab, run, replay e configurador; EN/PT-BR têm paridade de chaves.
- Orçamentos: **70 corpos ativos**, pool de debris **36/24/14** por qualidade com cap de pool **60**, e meta de aproximadamente **150 draw calls** no chamber.
- Auto-quality usa histerese sobre FPS, draw calls e corpos. F3 mostra FPS, corpos, draws, physics/process, phase, câmera, qualidade, partículas, trauma e frame time.
- A cena de estresse permite medir deliberadamente acima do orçamento normal.

## 7. Export Web single-thread

**export web NÃO validado**

Para validar de fato:

1. Instale os **export templates oficiais da mesma versão 4.8 stable**.
2. Exporte o preset Web com `variant/thread_support=false`, Compatibility e `html/canvas_resize_policy=2` para `build/index.html`.
3. Sirva com `python3 tools/serve_web.py build 8000` e teste em Chrome, Edge e Firefox reais.
4. Verifique áudio/unlock/mute, touch, resize, FPS, draw calls e payload. Não ative threads nem use templates de terceiros.

Enquanto esses passos não forem executados, não afirmar export ou.browser válido. O servidor local define `application/wasm` e não exige COOP/COEP para o build single-threaded.

## 8. Validação

Consulte `VALIDATION.md` para o relatório verificado vs não verificado e `CHANGELOG.md` para as entradas por milestone. Os resultados históricos do baseline ficam em `AUDIT.md`; eles **não** são apresentados como execução fresh das edits atuais.

O status atual é honesto:.static analyzer e verificações de arquivos são ferramentas de suporte, não substitutos de import, runners, render, áudio ou navegador.
