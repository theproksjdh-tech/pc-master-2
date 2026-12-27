# PC Master 2: the full game (rebuild) - design and module contracts

Project: `/home/user/pc_master_next/game/` (Godot 4.5.1, GDScript, gl_compatibility, portrait 720x1280,
Android package `com.pcmaster.two`, app name "PC Master 2", installs next to the old game).
Also read `knowledge/project.md` (UI kit, feature contract, i18n, testing, GDScript traps). Where this file
and project.md differ about the game project, this file wins.

The previous game (v0.9.2) was lost except for its newest parts. This is a rebuild of the same game from
memory: an original mobile PC-repair workshop simulator. Do not claim anything is "the old code".

## What the game contains (target)
Workshop: a 3D room with a bench; a PC case with real parts placed in it; orbit camera by finger.
Orders: clients message the phone: build / repair / clean / upgrade / diagnose / virus; deadlines, pay,
reviews 1-5 stars, XP, levels. Buying: shop (new, delivery next day, some "today" for a fee), used market
listings with haggling, radio market (used parts in person, GPU donor chips), pawn shop, scrap yard,
auction. Workbench: install/remove parts with touch steps, screws, cables, power button, POST check, the
OS "Okna 11" (drivers, antivirus, benchmark, stress test), cleaning (3D dust), CPU repaste (cpu3d.gd),
diagnosis with inspect / test / microscope and a repair method choice (soldering, service jobs, GPU service,
PSU service, chip swap). A bad PSU can surge and burn other parts. Warranty seals on GPU/PSU. Upgrades:
rooms, tools, decor. City map with driving a van to places, later several cities. Quests, daily tasks,
achievements, story and tutorial. 12 languages.

## Files and owners (one owner writes each file)
- core: `scripts/data.gd`, `scripts/game.gd`, `i18n/src/i18n_core.py`, `tests/core_test.gd`,
  `knowledge/core_api.md`
- world: `scripts/world.gd`, `scripts/flow.gd`, `scripts/clean3d.gd`, `shaders/dust.gdshader`,
  `i18n/src/i18n_world.py`, `tests/world_test.gd`
- part models: `models/parts/**`, `models/room/**`, `art/thumbs/**`, Blender scripts in
  `/home/user/pc_master_next/models/parts/`
- shell UI: `scripts/main.gd`, `scripts/base_panel.gd`, `scripts/panels/{bench,inventory,workshop,settings}.gd`,
  `scripts/phone.gd`, `scripts/tutorial.gd`, `i18n/src/i18n_shell.py`, `tests/shell_test.gd`
- city (later): `scripts/city.gd`, `scripts/panels/place.gd`, `models/city/**`
- repair minigames (later): `scripts/minigames/{solder,service,desktop,benchmark}.gd`
- orchestrator only: `project.godot`, `scripts/ui.gd`, `scripts/icons*.gd`, `scripts/sfx.gd`,
  `export_presets.cfg`, `tools/build_apk.sh`
Already present and working (restored from the old game): `scripts/pcb.gd`,
`scripts/minigames/{scope,gpusvc,psusvc,chipswap}.gd`, `scripts/cpu3d.gd`, `shaders/{paste,lens}.gdshader`.
They may need small fixes by their new owners if an API changed; tell the orchestrator.

## Data model (plain Dictionaries, saved as JSON)
- `Data.parts[id]`: `{id, cat, brand, price, year, ...}`; cpu: `socket, perf, tdp, cores`; gpu:
  `perf, tdp, vram, length, fans`; mb: `socket, ram ("DDR3"|"DDR4"|"DDR5"), form ("ATX"|"mATX")`;
  ram: `type, gb, mhz, rgb`; psu: `watt`; cool: `cap (watts it can cool), kind ("stock"|"tower"|"dual"|"aio"),
  color`; sto: `kind ("hdd"|"ssd"|"nvme"), gb`; case: `color, glass, rgb`.
  `Data.CATS = ["case","mb","cpu","cool","ram","gpu","sto","psu"]` (this is also the assembly order).
  Real product names as ids (e.g. "AMD Ryzen 5 5600", "NVIDIA GeForce RTX 4060", "Kingston FURY Beast 16GB
  DDR4-3200", "be quiet! Pure Power 12 M 750W"), 70-100 parts covering DDR3-DDR5 eras.
- inst (one physical part): `{u:int, id:String, c:int 0..100, d:float 0..1 dirt, b:bool broken, k:bool fault
  known, f:String fault id, s:int (gpu/psu seal 1 intact / 0 opened)}` plus optional flags
  `seen, sus, rep, rep_seen, fresh`.
- pc: `{uid:int, owner:"client"|"me", name:String, parts:{cat: inst}, flags:{cat: {...}}, paste:float 0..1,
  order:int (-1), tested:bool, score:int, temp:int}`
  flags: case{panel}, mb{screws}, cpu{ok}, cool{film,fan,order,paste}, ram{dual}, gpu{screw,power},
  sto{cable}, psu{atx,eps,fan_down}; sys{front, os, xmp, cables: float, drv, virus: int}.
- order: `{uid, type, client, who, sym (i18n key), fault, pay, labor, budget, req (i18n key or ""),
  deadline:int (day), accepted:bool, stage:"offer"|"pickup"|"on_bench"|"ready"|"done", house:int, pc:int
  (uid or -1), pcdata:Dictionary (client's PC until picked up), hue:float}`
- Faults: exactly `Data.FAULTS` as in `scripts/data.gd` (keep every id, field and value; FAULT_SIGN,
  REPAIR_METHODS, FIX_ALT, METHOD_ICONS, FIX_TOOL, PGA_SOCKETS, BURNT_BOOT, BOOT_SYMPTOM too).
- Tools: `Data.TOOLS = [{id, price, icon}]`: strap 25, multimeter 150, postcard 90, compressor 400, ties 40,
  paste_pro 120, solder 600, psu_tester 70, programmer 90, hotair 480, microscope 320, courier 900.

## Game autoload (core owns; others call only these, add more in core_api.md)
State: `money, debt, rep, xp, level, day, minute (8:00 = 480), home (room level 0-4), place (String),
city (String), tools {}, inventory [], pcs [], bench_pc (uid), orders [], threads {} (client -> [messages
{from, text_key, args, day, minute}]), deliveries [], used [], flea [], chips {}, chip_stall [], reviews [],
stats {}, today {}, settings {lang, sound, vibro}, started, tutorial, paused`.
Signals: `changed, inventory_changed, pcs_changed, orders_changed, market_changed, messages_changed,
place_changed, city_changed, day_ended(summary), level_up(level), notify(text, kind), quest_changed,
reviewed(review), earned(amount), xp_gained(amount)`.
Methods (signatures):
`new_game()`, `save_game()`, `load_game() -> bool`, `uid() -> int`,
`make_inst(id, cond := 100, dirt := 0.0, broken := false) -> Dictionary`, `part(inst) -> Dictionary`,
`new_pc(owner) -> Dictionary`, `find_pc(uid) -> Dictionary`, `bench() -> Dictionary`, `put_on_bench(pc)`,
`start_build() -> Dictionary`, `fit_error(pc, inst) -> String` ("" or "ERR_*"), `install(pc, inst, flags := {})`,
`uninstall(pc, cat)`, `new_price(id) -> int`, `value(inst) -> int`, `buy_new(id, express := false) -> bool`,
`buy_listing(listing) -> bool`, `quick_sell(inst)`, `sell_part(inst, price)`, `buy_tool(id) -> bool`,
`gen_order() -> Dictionary`, `accept(order)`, `decline(order)`, `pickup(order)`, `can_deliver(order, pc) -> bool`,
`deliver(order, pc) -> int`, `order_symptom(order) -> String`, `find_order(uid) -> Dictionary`,
`ready_pc(order) -> Dictionary`,
`post_check(pc) -> {ok, fan_error, no_boot, cmos_err, slow, reason}`, `bench_calc(pc) -> {ok, perf, score, fps,
temp, gpu_temp, idle_temp, throttle, reboot, artifacts, virus, has_driver, ...}`, `run_bench(pc) -> Dictionary`,
`fault_of(inst)`, `set_fault(inst, f)`, `pick_fault(id, only_dead := false)`, `fault_fix(inst)`,
`can_repair(inst)`, `inspect(inst) -> {fault, seal}`, `reveal(inst)`, `repair_part(inst, ok, opened := true)`,
`apply_repair(inst, method, ok) -> "fixed"|"failed"|"no_help"|"serviced"|"nothing"|"dud"`,
`method_fixes(inst, method)`, `scope_found(inst, signs)`, `chip_count(id)`, `buy_chip(entry)`,
`salvage_chip(inst)`, `take_chip(id)`, `power_surge(pc) -> String`, `pc_dirt(pc) -> float`,
`finish_clean(pc)`, `set_paste(pc, q)`, `set_sys(pc, key, value)`, `add_time(minutes)`, `add_xp(n)`,
`bump(stat, n := 1)`, `end_day()`, `travel(place) -> int minutes`, `is_open(place) -> bool`.
`Data` also: `short_name(id)`, `spec(id)`, `ids(cat)`, `slug(id)`, `model_path(id)`, `thumb_path(id)`,
`CLIENT_NAMES`, `PLACES {id: {icon, lvl, open, close, city}}`, `ROOMS` (workshop levels).

## 3D bench: coordinates and World API (world owns; restored cpu3d.gd depends on it)
Case-local coordinates in metres, Y up, open side of the case toward +Z (camera). Case is about
L(x)=0.44, H=0.48, W(z)=0.22 with its bottom at y=0; front of the case is -X (drive cage), rear/IO +X.
Motherboard: vertical plane at `MB_Z = -0.08`, parts stick out toward +Z. CPU socket at
`SOCKET = Vector3(0.1, 0.37, MB_Z)`.
`SPOTS = {"case": (0,0.24,0), "socket": (0.1,0.37,MB_Z+0.01), "ram": (0.035,0.37,MB_Z+0.03),
"pcie": (0.12,0.24,-0.04), "gpu_power": (0,0.25,0.03), "psu": (0.14,0.06,0.07), "sto": (-0.13,0.04,0),
"m2": (0.09,0.305,MB_Z+0.01), "front": (-0.01,0.155,MB_Z+0.01), "atx": (-0.04,0.33,MB_Z+0.015),
"eps": (0.16,0.44,MB_Z+0.015), "fan_hdr": (0.06,0.44,MB_Z+0.01), "top": (0.05,0.42,0)}`
EVERY part model is authored in case coordinates (origin = case origin): placing a part is just adding its
GLB at the origin. CPU: green substrate 0.0375 square centred on SOCKET at z0 = SOCKET.z+0.0050 (LGA/AM5) or
+0.0087 (AM4/AM3+), heat spreader up to about z0+0.0034. Cooler base contact face at z = SOCKET.z+0.012.
World (`extends Node3D`, script world.gd) members: `cam: Camera3D, pc_root: Node3D, room, part_nodes {cat:
Node3D}, part_uids {}, extras {} (e.g. "ghost"), yaw, pitch, dist, pivot, v_off, _target {pivot, dist,
v_off}, _last_input, t, SOCKET, SPOTS`; methods `refresh_pc(), screen_point(local) -> Vector2,
set_focus(on), focus_spot(spot, d), focus_point(global_point, d), enable_picking(on),
pick(screen) -> {cat, pos, normal, fan} or {}, pick_all(screen, max := 6) -> Array, spawn(path) -> Node3D,
set_power(on), set_part_dust(cat, d), show_paste(q), surge_fx(), dust_puff(local, n := 40)`.

## Shell UI (main.gd)
`main.world`, `main.overlay`, `main.run_minigame(script, setup, on_done)`, `main.push_overlay(c, dim, full)`,
`main.pop_overlay(root)`, `main.toast(text, kind)`, `main.dialog(title, text, buttons, closable, icon)`,
`main.open_panel(id, arg := null)`, `main.close_panel()`, `main.current_panel` (BasePanel), `main.current_id`,
`main.start_flow(kind, pc, inst := {}, cat := "")` (kind: "install", "clean", "cables", "os"; implemented by
flow.gd), `main.repair(inst)` (opens scope.gd, then `do_repair(inst, method)` runs the minigame and calls
Game.apply_repair), `main.go_map()`, `main.shot/wait` for tests (keep the `--shot/--test` harness).
BasePanel (`class_name BasePanel extends Control`): virtual `title() -> String` (i18n key), `watch() -> Array
of signals`, `accent() -> Color`, `build()`; helpers `body: VBoxContainer, scroller, main, mark_dirty(),
tabs(names, current, cb), empty_note(key)`.

## Balance targets (starting values, tune with tests)
Start: money 120, debt 1500, level 1, day 1. A first repair order should be finishable in the first 5 minutes
of play with the money at hand. XP per level roughly 100, 180, 300, 450... Unlocks by level: used market 1,
radio market 2, pawn 2, scrap 3, club 3, auction 4, stations/other cities 5+.

## Rules for every module
Work in a private copy (`/home/user/agent_work/<name>/game`), copy only your owned files back, early and
again at the end. Keep each file's public API stable and written down. All text via i18n (12 languages).
Test with `--import` and `--test`, read your screenshots, report honestly what is not done.
