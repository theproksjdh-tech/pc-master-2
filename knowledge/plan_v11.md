# PC Master 2 v1.1: big upgrade (all agents work in parallel)

User: "improve everything: models, interface, gameplay; full freedom; maximum; NO checks until the very end".
So: no screenshot rounds, no play tests. Allowed: one headless `--import` in your copy before handing over.
The orchestrator tests once at the end. Because nobody checks midway, stick to the contracts below EXACTLY.

## Rules
- Work in `/home/user/agent_work/v11_<name>/game` (fresh copy of `/home/user/pc_master_next/game`, without .godot).
- Copy back ONLY the files you own. Never copy a file you don't own, even if you changed it locally: if you need a
  change there, write it into your report (file, function, exact change). Copying stale shared files broke the last build.
- Style: dark theme `design_shots/stil_1_temnyi.png`; colours only from `UI`; text on a fill `UI.ink(fill)`; lime only for the
  one main action, prices, ok state and guides. Rubik. No emoji. Sentence case. Touch targets >= 64 px. Safe text for German.
- Every text through i18n in 12 languages in your own `i18n/src/i18n_<name>.py` (new keys, unique prefix).
- Feel: short jobs (20-60 s), forgiving, clear guide marks, sound (Sfx) and vibration on every success, no tedious rubbing
  (nearly done counts as done). The user hates "long and stuffy" cleaning and "I don't know what to do" steps:
  always one plain instruction plus an animated pointer on the exact spot.
- Original names/art only in new work. Cheap phones: few draw calls, no per-frame allocations, textures <= 1024.
- No git. No signing keys or passwords anywhere. Save working states often: usage may run out at any time.

## Owners
| name | files |
|---|---|
| core | scripts/data.gd, scripts/game.gd, i18n_core.py, tests/core_test.gd |
| shell | scripts/main.gd, base_panel.gd, phone.gd, tutorial.gd, panels/* except map.gd, screens/*, i18n_shell.py, tests/shell_test.gd |
| world | scripts/world.gd, world_geo.gd, flow.gd, clean3d.gd, cpu3d.gd, shaders/*, i18n_world.py, tests/world_test.gd |
| parts | scripts/part_models.gd, models/**, art/thumbs/**, /home/user/pc_master_next/models/** |
| repair | scripts/minigames/{scope,solder,service,gpusvc,psusvc,chipswap}.gd, scripts/pcb.gd, i18n_repair.py, tests/repair_test.gd |
| city | scripts/city/**, scripts/panels/map.gd, i18n_city.py, tests/city_test.gd |
| desk | scripts/minigames/{desktop,laptop,data_recovery,water_loop}.gd, i18n_desk.py, i18n_lab_{laptop,recovery,water}.py, tests/desk_test.gd |
| orchestrator | ui.gd, icons*, sfx.gd, project.godot, export_presets.cfg, tools/ |

## Contracts
1. Minigame: `extends Control`, `signal done(ok)`, exported vars set before `_ready` by `main.run_minigame(script, setup, on_done)`.
   Must emit `done` exactly once and work standalone. Repairs get `inst` and `mode` (= method id). `solder.gd`: smd, caps, conn, bga.
   `service.gd`: fan, contacts, pins, cmos, battery, flash. Mapping is `main.METHOD_SCRIPTS`.
2. `minigames/desktop.gd`: var `pc`. Opened by `flow.start("os", ...)`. Uses `Game.set_sys`, `run_bench`, `bench_calc`, `pc_dirt`.
3. New order types `laptop`, `recovery`, `water` (core): `order.job = true`, no PC. `Game.accept` puts them to stage "on_bench".
   Shell shows a "start work" button that calls `main.start_job(order)`: runs `minigames/{laptop|data_recovery|water_loop}.gd`
   with `g.set("order", order)`, then `Game.finish_job(order, ok: bool) -> int` (core: pays, review, xp; on fail lets the
   player retry, small penalty). desk makes the three scripts accept `order` (may be {}).
4. Core additions for shell/world: `Game.achievements() -> [{id, icon, title, desc, goal, value, done, claimed, money}]`, `claim_achievement(id) -> int`;
   `Data.DECOR [{id, slot, price, lvl, icon}]` (names `DECOR_<ID>`), `Game.decor {id: true}`, `Game.buy_decor(id) -> bool`, signal `decor_changed`;
   slots (one item visible per slot): wall_l, wall_r, shelf, desk_l, desk_r, floor, lamp, mat. World draws them (`world.set_decor(Game.decor)`,
   called by world itself on `decor_changed`). Combo: `Game.streak` (perfect orders in a row, pay bonus up to +25%).
   Story: `QUESTS` extended to about 40 with chapters (`chapter` 1..5).
5. City: `scripts/city/city_view.gd` extends Control, embedded by panels/map.gd; it calls `Game.travel(place)` once on arrival
   and opens the place page of map.gd. Order houses: `order.house`.
6. Parts: keep every existing GLB name, coordinate system and node names; new props `models/room/*.glb` (origin on the floor/desk
   point, metres scaled as the existing room) and `models/decor/<decor id>.glb`; world falls back to boxes when a file is missing.
   Decor ids (fixed): poster_retro, poster_chip, neon_pc, clock_wall, shelf_books, shelf_trophies, plant_desk, cat_figure, mug,
   radio_set, lamp_arch, lamp_led, mat_red, mat_circuit, chair_pro, robot_floor.

## Economy mode (user request, overrides the above)
Usage is limited. Two agents at a time. Read only the parts of files you need (grep, line ranges), write each file in one go, no
rewrites for taste, no renders or tests, one `--import` at the end. Drop optional extras before core features. Report in 5 lines.
