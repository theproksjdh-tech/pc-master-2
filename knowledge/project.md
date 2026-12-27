# PC Master: project handbook (read this first)

## What the game is
PC Master is an original mobile PC-repair workshop simulator (Godot 4.5.1, GDScript, Android, portrait
720x1280, gl_compatibility, 12 languages). The player runs a small repair shop: takes client orders, buys
parts, assembles PCs on a 3D bench, cleans and repastes them, finds faults, repairs boards, sells builds,
travels around several cities, decorates the shop. Latest released version: **0.9.2**.

The user is on a phone and cannot run code. They only install APKs and look at screenshots.
They write in Russian; report back in plain, short Russian.

## Where things are
- The full source of the game is NOT in this container. The container was replaced; only the user's
  `pc_master_source_v0.9.2.zip` holds it (they may send it later). Never pretend to have it, never guess
  what a missing file contains and then claim it is the real one.
- `/home/user/pc_master_next/` is the workspace:
  - `reference/pc_master/` files restored byte-for-byte from the session record (pcb.gd, scope.gd, gpusvc.gd,
    psusvc.gd, chipswap.gd, cpu3d.gd, shaders, i18n_v11-13). Read-only reference for style and conventions.
  - `lab/` standalone Godot project "PC Master Lab" (own APK `com.pcmaster.lab`). New features are built and
    tested here, then copied into the game later.
  - `knowledge/` handbooks written for and by the agents.
  - `.claude/agents/` agent definitions.
  - `models/` Blender scripts, exported GLB files and renders.

## Full game features that already exist (do not rebuild these as if they were new)
3D assembly of case/motherboard/CPU/cooler/RAM/GPU/storage/PSU with screws and cables; 3D dust cleaning with
a compressor/brush; 3D CPU repaste; microscope inspection with a choice of repair method; GPU service (pads,
paste); PSU service (discharge, dust, fan oil); GPU core swap with donor chips; soldering (capacitors, SMD,
connector, BGA reflow); service jobs (fan swap, contact cleaning, bent pins, CMOS reset, battery, BIOS flash);
power surge from a bad PSU; warranty seals; a PC operating system "Okna 11" (system info, device manager,
drivers, antivirus, task manager, stress test, benchmark, games); city map with car travel across several
cities; phone messenger with clients, haggling, listings; shop, used market, auctions, radio market, pawn
shop; order types build/repair/clean/upgrade/diagnose/virus; quests, daily tasks, achievements, leaderboard,
story, tutorial; decor; OC contest.
Fault ids (cat_fault): see `lab/scripts/data.gd` FAULTS (copied from the game).
Tools the player can buy: strap, multimeter, postcard, compressor, ties, paste_pro, solder, psu_tester,
programmer, hotair, microscope, courier.

## Lab layout and contracts
```
lab/project.godot            autoloads Data, Game, Sfx (stubs with the game's API names)
lab/scripts/ui.gd            class_name UI: palette, fonts, widgets (same signatures as the game)
lab/scripts/icons.gd         class_name Icons: Icons.tex("name", px) from the embedded Lucide set
lab/scripts/main.gd          hub; run_minigame / push_overlay / pop_overlay / toast / dialog / shot / wait
lab/features/index.json      list of features shown in the hub (id, script, icon, color, hidden)
lab/scripts/minigames/*.gd   minigames
lab/scripts/screens/*.gd     full-screen menus
lab/content/*.json           content data
lab/i18n/src/*.py            translation sources -> lab/i18n/strings.csv
lab/tools/gen_i18n.py        builds and checks strings.csv
lab/tests/*.gd               developer tests: `func run(main)`; may await
```

### Feature contract (both minigames and screens)
- `extends Control`, full screen. `signal done(result)`; emit it exactly once to close.
- Opened by the hub with `run_minigame(script, setup, on_done)`. Before `_ready`, the hub may set `main`
  (only if the script declares `var main`) and, for restored minigames, `inst`.
- MUST work when opened with no setup at all (generate its own demo data if a var is empty).
- Every screen needs a visible way out (a close/back button emitting `done`). Android has no other back path
  in the lab unless you handle `NOTIFICATION_WM_GO_BACK_REQUEST`.
- Minigame vars used by the game: `mode: String`, `inst: Dictionary`, `pc: Dictionary`, `points: int`.
  `done(ok: bool)` where `ok = _mistakes < 3` is the usual pattern.
- Layout: `set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)`, `mouse_filter = STOP`, header built with
  `UI.mg_header(self)`, bottom bar = PanelContainer anchored `PRESET_BOTTOM_WIDE` with
  `grow_vertical = GROW_DIRECTION_BEGIN`, drawing in `_draw()` or child Control with `draw` signal,
  lay out positions in `_process` once `size` is known.
- Input: mouse events (`InputEventMouseButton/Motion`) - touch is emulated as mouse.
- Feel: every action has `Sfx.play(...)`, important moments `Sfx.vibrate(ms)`, mistakes turn the hint
  `UI.WARN`/`UI.DANGER`, success ends with `UI.bump(button)` and `Sfx.play("win")`.
- Fingers are fat: touch targets at least 80 px in 720-wide space; show what the finger hides above it.
- Read `reference/pc_master/scripts/minigames/chipswap.gd` and `gpusvc.gd` before writing a minigame.

### UI helpers (lab/scripts/ui.gd; signatures must not change)
`UI.label(text, sz, color, wrap, font)`, `UI.title(text, sz, color)`, `UI.icon(name, color, sz)`,
`UI.button(text, cb, color, min_h, font, icon)`, `UI.primary(text, cb, min_h, icon)`,
`UI.icon_button(icon, cb, color, sz, icol)`, `UI.color_button(b, color)`, `UI.card(color, pad, radius)`,
`UI.ribbon_card(title, color, icon) -> [card, vbox]`, `UI.glow_card(c1, c2, pad, radius)`, `UI.vbox(sep)`,
`UI.hbox(sep)`, `UI.spacer()`, `UI.scroll()`, `UI.hscroll()`, `UI.bar(value, color, h)`, `UI.badge(text,
color, sz, icon)`, `UI.avatar(name, color, sz)`, `UI.hero_icon(icon, color, sz)`, `UI.mg_header(parent)`,
`UI.pop_in(c, delay)`, `UI.bump(c)`, `UI.clear(node)`, `UI.money(n)`, `UI.box/shadow_box/grad_box/chunky`.
Palette: BG PANEL CARD CARD2 LINE ACCENT ACCENT_B ACCENT2 GREEN WARN GOLD MONEY DANGER PURPLE TEXT MUTED DARK
ON_DARK. Fonts: UI.font_body, UI.font_bold, UI.font_title.
Progress (lab/scripts/progress.gd): `Progress.add("water_loop_done")`, `Progress.best("water_loop_stars", 3)`,
`Progress.value(key)`; minigames record `<id>_done` and `<id>_stars` (1..3) when finished successfully.
Hub: `main.toast(text, "good"|"bad"|"warn"|"info")`, `main.dialog(title, text, [[label, callable, color]], true, icon)`,
`main.push_overlay(control, dim, full) -> root`, `main.pop_overlay(root)`.

### i18n (12 languages, no hard-coded visible text)
Columns: ru, en, uk, es, pt_BR, de, fr, tr, pl, zh_CN, ja, ko. All text via `tr("KEY")`.
Each feature owns one file `lab/i18n/src/i18n_lab_<area>.py` with `S = {"PREFIX_KEY": [12 strings]}` and, for
keys built at run time, `DYNAMIC = [...]`. Use a unique key prefix for your area. Placeholders `{name}` must be
identical in all 12 columns. Run `python3 lab/tools/gen_i18n.py` until it prints no errors and no MISSING.
Russian is the player's language: write it first and make it natural; keep strings short, they must fit a phone.

### Testing (mandatory, there is no other way to know it works)
```
cd /home/user/pc_master_next/lab
python3 tools/gen_i18n.py
timeout 600 /root/tools/godot --headless --path . --import      # catches parse errors (grep "SCRIPT ERROR\|Parse Error")
timeout 600 xvfb-run -a -s "-screen 0 720x1280x24" /root/tools/godot --path . --resolution 720x1280 \
    --fixed-fps 60 -- --test=res://tests/<your>_test.gd --lang=ru --out=/tmp/<your dir>
timeout 300 xvfb-run ... -- --shot=<feature id> --lang=ru --out=...   # one screenshot of one feature
```
A test script: `extends RefCounted` with `func run(main)`; use `await main.wait(sec)` and
`await main.shot("name")`; drive the minigame by calling its functions AND by synthesizing
InputEventMouseButton/Motion into `_gui_input` (that is how a real finger arrives). Look at your
screenshots with the Read tool; fix overlaps, cut-off text, unreadable colours. Check `--lang=de` too (long words).
Only run Godot under `timeout`. Put temporary files in your scratchpad, not in the project.

## GDScript traps that have bitten this project
- `:=` cannot infer from Variant (dictionary values, `get()`, untyped calls): write `var x: Type = ...`.
  Warnings like inference_on_variant are errors and stop the whole script from loading.
- Lambdas capture locals by value at creation: a button used inside its own callback is null there.
  Create with `func(): pass` and `pressed.connect` afterwards, or store it in an Array ref.
- Two loop variables with the same name in one function scope is an error.
- `UI.button` callbacks already play the click sound.
- `_draw` of a child Control must be requested with `queue_redraw()` after data changes.
- Typed arrays: `Array.map/filter` return untyped Array.

## Merge plan (when the game's zip arrives)
1. Copy `lab/scripts/minigames/<new>.gd` to the game's `scripts/minigames/`, screens to `scripts/screens/`,
   `content/` as is; add `lab/i18n/src/i18n_lab_*.py` to `tools/gen_i18n.py`; copy used icons if missing.
2. Hook into the game: new order types / faults in `scripts/game.gd` (gen_order, apply_repair), buttons in
   `scripts/panels/*`. Each feature must say in its file header exactly what it needs from Game/Data.
3. Run the game's own tests (autotest, taptest, flowtest, tour) before building.

## Honesty rules
Report what was actually run and seen. If something is stubbed, untested or half done, say so.
Never invent hardware facts: verify doubtful ones (WebSearch) or leave them out.

## Content contracts (lab/content/*.json)
Language maps always have all 12 keys: ru en uk es pt_BR de fr tr pl zh_CN ja ko. UI picks the current locale,
falling back to "en". Icons are names from lab/scripts/icons_data.gd. Colors are "#rrggbb".

### encyclopedia.json (written by pc-expert, shown by screens/encyclopedia.gd)
```
{"categories": [{"id": "parts", "icon": "cpu", "color": "#2f8cff", "name": LANGMAP}],
 "articles": [{"id": "cpu", "cat": "parts", "icon": "cpu", "title": LANGMAP, "summary": LANGMAP,
   "body": LANGMAP,            // plain text, paragraphs separated by \n\n
   "facts": {"ru": ["..", ".."], ...},   // 2-4 short bullet facts per language, same count in each
   "related": ["gpu", "psu"]}]}
```

### clients.json (written by pc-expert (cases), shown by screens/clients.gd)
A diagnostic puzzle: the client complains; the player performs actions that reveal clues (each costs time),
then names the cause.
```
{"cases": [{"id": "c01", "name": LANGMAP, "color": "#hex", "job": LANGMAP, "difficulty": 1,
  "device": "pc",              // pc | laptop | gpu | drive
  "story": LANGMAP,            // what the client says
  "actions": [{"id": "listen", "icon": "ear", "label": LANGMAP, "result": LANGMAP, "useful": true, "minutes": 5}],  // 4-6
  "causes": [{"id": "psu", "label": LANGMAP, "correct": true}],   // 3-4, exactly one correct
  "fix": LANGMAP,              // what was done, shown after solving
  "reward": 40,                // coins
  "tip": LANGMAP}]}            // one real-world lesson
```
Stars for a solved case: 3 if the player needed no more actions than there are useful ones, 2 if one or two
extra, else 1; a wrong cause costs one star (the case can be retried). Progress: the clients screen stores
`Progress.best("case_<id>", stars)` and keeps `cases_solved` / `cases_stars` totals.

### models.json (written by model-artist, shown by screens/models.gd)
`{"models": [{"id": "microscope", "glb": "res://models/microscope.glb", "thumb": "res://models/thumbs/microscope.png",
"name": LANGMAP, "desc": LANGMAP}]}`
