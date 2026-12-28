# AUDIT — CRASHWORKS Visual & Director Update

## Fase 0 — auditoria do código real

**Escopo desta entrega:** somente a Fase 0. Nenhum arquivo de código foi alterado. O `AUDIT.md` é o único arquivo criado nesta etapa.

**Método:** leitura dos arquivos atuais de `scripts/`, `autoload/`, `scenes/`, `test/`, `tools/`, `project.godot`, `export_presets.cfg`, `default_bus_layout.tres` e `README.md`; busca estática de APIs; conferência de localização e dos WAVs.

**Limitação de validação:** o executável Godot 4.8 e o `gdparse` não estão disponíveis no ambiente atual desta auditoria. Os resultados de runners e do PCK mencionado no `README.md` são registrados abaixo como histórico documental, não como uma nova execução. Não há teste de navegador, celular ou render real nesta Fase 0.

## 1. Baseline confirmado

| Área | Evidência no workspace | Resultado |
|---|---|---|
| Engine e renderer | `project.godot`: features `4.8` e `GL Compatibility`; `gl_compatibility` em desktop, mobile e Web | Confirmado |
| Export Web | `export_presets.cfg`: `variant/thread_support=false`, `html/canvas_resize_policy=2`, `export_path="build/index.html"` | Confirmado no preset; export completo não validado |
| Autoloads | `GameState`, `AudioManager`, `AdsBridge`, `L10n`, `DebugOverlay` | Confirmado |
| Fluxo principal | `scripts/main.gd`: `Phase { LAB, RUN, REPLAY, REPORT, PAUSED }`, splash → main, restart e replay/report | Confirmado |
| Controle atual | Teclas R/C/TAB/ESC/M/Z/V, carga por espaço/mouse, drag de obstáculo e right-drag de ângulo | Confirmado |
| Protocolo HUD | `_on_hud_action(action, value)` com as actions atuais de placement, launch, cameras, replay, garage, contracts, settings, pause, zen, slowmo, mute, upgrades, vehicle, paint e reward | Confirmado |
| Câmeras atuais | `orbit_camera`, `close_camera`, `chase_camera`, `set_camera_mode`, `cycle_camera`, `orbit_by`, `set_orbit_target`, `update_camera` | Confirmado; há apenas três modos |
| Física e grupos | `crash_body`, `replay_body`, `replay_prop`, `obstacles`; snapshots e restore em `LabWorld` | Confirmado |
| Replay atual | `MAX_FRAMES=1200`, `FIXED_STEP=1/60`, frames com transforms/props e `sample()` por busca binária | Confirmado |
| Métricas | Fórmulas de damage, peak G, intrusion, crush, stars, score e reward em `CrashMetrics` | Confirmado |
| Save atual | `GameState` usa `user://crashworks_save.json`, versão 1, dinheiro inicial 600, upgrades, contracts e histórico de até 5 entradas | Confirmado |
| Áudio atual | `AudioManager` tem 8 players, buses SFX/UI/Ambient, seis SFX e ambient; runtime carrega `AudioStreamWAV` | Confirmado |
| Geração de SFX | `tools/generate_sfx.gd` gera sete WAVs; os sete arquivos estão como PCM 16-bit, mono, 22.050 Hz | Confirmado estaticamente |
| Localização | `EN` e `PT` têm 190 chaves cada, sem chaves faltando ou duplicadas na verificação | Confirmado |
| Compatibilidade estática | Busca não encontrou GPUParticles, Decal, SDFGI, VoxelGI, ReflectionProbe, AudioStreamGenerator ou effects/reverb/doppler em runtime | Confirmado por busca; não substitui teste visual |
| Conteúdo | Nenhum `.cs`; modelos atuais são procedurais com primitives; robô abstrato, sem assets de sangue/humanos identificados | Confirmado estaticamente |
| Testes existentes | `smoke_runner`, `workflow_runner`, `splash_runner`, `stress_runner` e `debris_pool_runner` | Confirmado como arquivos; execução nova não realizada |

### Histórico documental já registrado no README

O `README.md` registra, para o binário local 4.8: import headless, `gdparse`, smoke/workflow/splash/stress/debris com exit code 0 e contadores de falhas zero, save relido em segundo processo, e export somente de dados PCK com smoke a partir do PCK. Ele também registra expressamente que o export Web completo não foi validado por falta dos templates oficiais 4.8.

## 2. Divergências reais em relação à descrição fornecida

### 2.1 Contagens de linhas

As contagens abaixo foram medidas com `wc -l`; elas não alteram o comportamento, mas o baseline textual não corresponde exatamente aos arquivos atuais.

| Arquivo | Prompt | Workspace atual |
|---|---:|---:|
| `scripts/main.gd` | 744 | 736 |
| `scripts/lab_world.gd` | 731 | 721 |
| `scripts/vehicle_assembly.gd` | 272 | 267 |
| `scripts/obstacle.gd` | 248 | 245 |
| `scripts/dummy_ragdoll.gd` | 177 | 174 |
| `scripts/debris_pool.gd` | 136 | 133 |
| `scripts/hud.gd` | 578 | 574 |

### 2.2 Divergências funcionais ou de interpretação

| ID | Achado real | Evidência | Consequência para o plano |
|---|---|---|---|
| D01 | O `crumple` atual não é um squash da raiz global do veículo; ele escala chassis, cabin e visuals de partes. | `VehicleAssembly.crumple()` em `scripts/vehicle_assembly.gd` | O dano localizado por painel precisa de uma nova representação; não se deve apenas renomear o método atual. |
| D02 | O seed de `break_parts` é reatribuído com base em speed/amount, apesar do seed inicial do assembly. | `setup()` usa `rng.seed = 991`; `break_parts()` recalcula `rng.seed` | É necessário definir uma política explícita de determinismo por assembly/impacto antes de garantir replay determinístico. |
| D03 | O contador inicial de placeables já inclui bricks, boxes e barrel. | `_reset_dynamic()` marca três obstáculos como placeable; `place_obstacle()` limita `placeable_count` a 5 | Inicialmente restam apenas duas colocações antes do cap, enquanto a UI apresenta `x/5`. A semântica do cap precisa ser definida antes do configurador. |
| D04 | A velocidade do replay é limitada a 0,1–1,0×, não a 0,05–2,0×. | Clamp em `main.set_replay_speed()` e slider em `CrashHUD._build_bottom()` | É uma alteração de contrato da UI/replay, com testes específicos. |
| D05 | O replay atual não grava eventos, trauma ou velocidade do chassi; também faz hide-all por frame e busca linear por ID. | `ReplayRecorder._capture_frame()`, `LabWorld.apply_replay_frame()` e `_body_by_id()` | São lacunas do escopo novo, não uma falha do baseline; exigem extensão sem quebrar `sample()` binário e snapshots. |
| D06 | Faíscas são alocadas como novos `CPUParticles3D` por impacto; o flash do barril também é alocado por evento. | `LabWorld._make_spark_burst()` e `explode_barrel()` | Confirma a necessidade do `impact_director` com pools; não há pool de emissores atual. |
| D07 | Só existem orbit, close e chase. Close usa offset fixo; orbit não tem anti-clip; não há auto-director, free-fly, photo mode ou gestos mobile. | `LabWorld._build_cameras()`, `set_camera_mode()`, `update_camera()` | O `camera_director` precisará migrar todos os chamadores e preservar `main._pointer_on_floor`. |
| D08 | Não há `mesh_kit`, texturas `ImageTexture`, `SurfaceTool`, `ArrayMesh` ou `MultiMesh` no código atual. O grid usa boxes e `Label3D`. | Busca estática e `LabWorld._build_track()` | Os modelos/ambiente novos são trabalho integralmente pendente. |
| D09 | Não existem os novos sons de crunch, vidro, desmoronamento, ejeção, slow-mo, chime ou hover. | `AudioManager.SFX_FILES` contém seis SFX + ambient; `tools/generate_sfx.gd` gera os sete atuais | Novos sons precisam ser gerados como WAV e adicionados à tabela, mantendo paridade de eventos. |
| D10 | Não há configurador com km/h exato, snap/rotação, duplicar/deletar, undo/redo, presets ou randomizar. | HUD atual tem sliders de ângulo/posição e ações place/clear; `main` não expõe esses comandos | É escopo novo; o cap e a semântica de D03 precisam ser resolvidos junto. |
| D11 | Não há P para pausa, `.` para frame-step ou slider de time-scale ao vivo. | `main._input()` e `_update_time_scale()` | Pause já existe via ESC; frame-step e time-scale devem ser adicionados sem quebrar hitstop/slow-mo. |
| D12 | Save é v1 e histórico guarda apenas métricas básicas; não há setup, thumbnail, ring buffer de 3 replays, comparação, favoritar ou export de setup. | `GameState.save_game()` e `record_run()` | Exige save v2 com migração aditiva e preservação do load v1. |
| D13 | DebugOverlay mostra FPS/corpos/draws/physics/nodes, mas não partículas, modo de câmera, phase ou gráfico de frame time. HUD não expõe telemetria completa ao vivo. | `autoload/debug_overlay.gd` e `scripts/hud.gd` | É necessário estender telemetria e medir os tiers de qualidade. |
| D14 | Não existem `camera_runner`, `configurator_runner` ou `replay_timeline_runner`. | Inventário de `test/` | Os runners novos são obrigatórios para os critérios de aceite. |
| D15 | `ThemeFactory.button()` define `FOCUS_NONE`; não há InputMap de gamepad nem gestos mobile implementados. | `ThemeFactory.button()`, `project.godot` e `_unhandled_input()` | O requisito de teclado/touch e o gamepad opcional precisam de projeto explícito, não apenas de novos botões. |

### 2.3 Lacunas do escopo visual/director que ainda não existem

Os seguintes itens são **ausências do escopo novo**, não regressões do baseline:

- `scripts/art/mesh_kit.gd`, silhouettes distintas de Buggy/Van/Truck, chanfros, rodas detalhadas, decals e fundição de estáticos.
- Dano localizado em três estados por painel, com risco/fuligem e profundidade dirigida.
- Robô com esferas de junta, placa facial de robô, sensores ciano, série e chanfros, sem rosto humano.
- Bricks em MultiMesh, argamassa, concreto com vergalhões, crates com cantoneiras, barril com nervuras/banda e rampa com guard-rails.
- Piso com textura procedural, paredes com painéis, treliça/cabine/cabos, céu gradiente e redução de draw calls.
- Pools de faíscas/poeira, anéis de choque, vinheta/letterbox, FOV kick, marcas de pneu, rastro e fumaça.
- Modos hood/cockpit, wheel, side dolly, top telemetry, free fly e photo mode; auto-cuts e anti-clip.
- Events/trauma no replay, cache id→body, markers, A/B, frame-step, override de ângulo e auto-cut playback.
- Presets, undo/redo, histórico com thumbnails, replays e comparação, save v2 e telemetria/configurações novas.

## 3. Riscos que devem ser tratados antes ou durante a implementação

1. **Determinismo:** preservar seeds fixos e definir como eventos de impacto influençam `break_parts`; testar re-simulação, não apenas transforms.
2. **Alocação:** eliminar `CPUParticles3D.new()` por impacto e evitar alocações por frame nos caminhos quentes; medir antes/depois.
3. **Contratos:** manter Phase, actions HUD, grupos, snapshots, câmeras públicas, ThemeFactory, CrashMetrics, GameState v1, AudioManager e L10n.
4. **Performance Web:** usar CPUParticles, quads sem Decal e MultiMesh para estáticos; medir draw calls e payload antes de ampliar modelos.
5. **UI:** testar 800×450 e mobile com teclado/touch; `FOCUS_NONE` atual não deve ser copiado para os novos controles sem estratégia de foco.
6. **Web:** não afirmar export ou navegador validado sem templates, HTML/WASM e execução real.

## 4. Plano proposto por etapas

Cada etapa deve deixar o jogo verde, executar smoke e workflow estendidos e registrar o resultado no `CHANGELOG.md` a partir da primeira implementação.

1. **Modelos procedurais (`mesh_kit` + ThemeFactory):** criar kit de meshes/texturas cacheadas; atualizar veículo, robô e obstáculos sem mudar corpos, juntas, thresholds ou receive_impact.
2. **Ambiente:** substituir grid/ticks por textura procedural quando a medição indicar vantagem; adicionar painel/treliça/céu e medir draw calls.
3. **Impact director e áudio:** pools de emissores, efeitos proporcionais ao impulso, trauma/FOV/letterbox e novos WAVs gerados pela ferramenta existente.
4. **Camera director:** manter as três câmeras e a API pública; adicionar modos, auto-cuts, anti-clip, mobile e atualizar `_pointer_on_floor`.
5. **Replay timeline:** eventos/trauma/velocidade, cache, marcadores, A/B, frame-step, faixa 0,05–2,0× e controle manual de ângulo, preservando snapshot/restore e busca binária.
6. **Configurador, simulação e histórico:** km/h inverso, snap/rotação/duplicar/deletar/undo/redo/presets; frame-step/time-scale; save v2 com migração v1, thumbnails e ring buffer em memória.
7. **Settings, L10n e performance:** novos settings, paridade EN/PT-BR, DebugOverlay estendido, telemetria e stress com orçamentos mensuráveis.
8. **Validação final:** runners existentes + camera/configurator/replay timeline, 10 restarts, import e export. Se os templates oficiais 4.8 estiverem disponíveis, exportar Web, servir, testar Chrome/Edge/Firefox, áudio, mute, touch, resize e medir payload/FPS/draws. Caso contrário, registrar explicitamente **“export web NÃO validado”** e os passos exatos.

## 5. Estado da Fase 0

- `AUDIT.md` criado.
- Nenhum código de jogo, cena, script, teste ou configuração foi alterado.
- A implementação das fases 1–8 permanece pendente de aprovação deste audit.
