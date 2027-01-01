# OPEN DRIVE — roteiro aprovado (0.9.0 → 1.0)

Aprovado por Murilo em 2026-12-30 ("Pode ser, tome sempre cuidado com os recursos desse pc, use com cuidado sempre.").
Regra de recursos: ondas de 2–3 subagentes no máximo, nunca vários Godot ao mesmo tempo (rodar testes do main em série),
descartar worktrees/ops concluídos, capturas em resolução 1280x720 e só quando necessário.

## Fase 1 — 0.9.0 (integrar o que está rodando)
- [x] 18 áudio (feat/091-audio, ca325b3) — mergeado 787c704; AUDIO_FAILURES=0
- [x] 22 rodovia por distância no mesmo mundo (feat/091-highway, 6fc9d1d) — mergeado 558d19d; highway/world/landmark/map OK; infinite_world flaky 1 falha depois 0 (revisar)
- [ ] Rodovia: revisar carro em faixa (captura z=2450 mostra o carro no lado do canteiro central, possível contramão) e marcas brancas na faixa esquerda
- [x] 19 amassado real + colisão (feat/091-dent-collision)
- [x] 20 pilotagem/nitro/fumaça/tremor (feat/091-feel)
- [x] 21 HUD direto + clima/atmosfera automáticos (feat/091-hud)
- [x] 23 eventos aleatórios (feat/091-events)
- [x] Revisar diffs, merge na ordem 18,19,20,21,22,23, resolver conflitos no main.gd
- [x] Glue: toast de evento no HUD; viatura de polícia no trânsito da rodovia
- [x] Suíte completa (29 runners) + validate + perf_runner (orçamento 510) + capturas (rodovia, HUD, oficina em ladeira)
- [x] Bump 0.9.0, tag v0.9.0, push main, atualizar pasta em Documentos (stash/pop)

## Fase 2 — 0.9.1 Rodovia viva
- [x] Trânsito de rodovia: faixas por sentido, mais rápido, caminhões/ônibus, semáforo respeitado
- [x] Posto policial: viatura com giroflex, perseguição em excesso de velocidade (heat simples)
- [x] Placas de km/saída, cones/obra, posto de gasolina, túnel e ponte em trecho de rodovia
- [x] Suíte + validate + perf + capturas; tag v0.9.1; pasta do usuário

- [x] Extra: caminhões e vans na rodovia, carros visuais na contramão, placas de km/saída, obra, posto de gasolina e túnel (feito direto no main, sem subagentes)
## Fase 3 — 0.9.2 Carro e direção com peso
- [ ] Suspensão/transferência de peso, mão de freio, câmbio manual/auto
- [ ] Modos de câmera + FOV por velocidade, suporte a gamepad
- [ ] Dano profundo: vidro trincado, farol/lanterna apagados, fumaça de motor, pintura riscada, roda desalinhada
- [ ] Marcas de pneu e faíscas; suíte + capturas; tag v0.9.2

## Fase 4 — 0.10 Mundo e atmosfera
- [ ] Clima afetando física (chuva com menos aderência e poça, neve, névoa)
- [ ] Noite com faróis e postes acesos
- [ ] Mais marcos: cidadezinha, fazenda, rio/ponte, mirante
- [ ] Suíte + capturas; tag v0.10.0

## Fase 5 — 0.11 Objetivo de jogo
- [ ] Desafios e carimbos de lugares, recordes salvos, desbloqueios
- [ ] Garagem: pintura/aro; minimapa com rodovia/oficina
- [ ] Suíte + capturas; tag v0.11.0

## Fase 6 — 0.11.1 Caos
- [ ] Mais eventos aleatórios com aviso no HUD; tag v0.11.1

## Fase 7 — 1.0
- [ ] Performance, export Web real (templates 4.8 presentes), QA em 2 rodadas de capturas
- [ ] Remap/qualidade/volume; tag v1.0.0; pasta do usuário

## Regras de autonomia
- Sempre main verde; commit direto no main; tag por versão; sem PR.
- Decisão destrutiva/irreversível ou de produto: anotar e seguir o caminho conservador.
- Atualizar este arquivo a cada passo concluído.

## Estado (2026-12-30 ~22:20)
- 0.9.0 publicada: main 91c4a38, tag v0.9.0, pasta do usuário sincronizada.
- Corrigido após captura: mão direita na rodovia (canteiro à esquerda) para carro e trânsito.
- perf: draws 513/520, fps ~100. infinite_world deu 1 falha intermitente (observar).
- Fase 2 (0.9.1) em andamento: subagentes 24 (trânsito/contramão/caminhões), 25 (polícia/perseguição), 26 (placas/obra/posto/ponte/túnel).
