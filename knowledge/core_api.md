# Core API: `scripts/data.gd` (autoload `Data`) and `scripts/game.gd` (autoload `Game`)

Owner: core agent. Contract of `knowledge/game.md` is implemented; everything below is stable, call only these.
Tests: `tests/core_test.gd` (bot plays weeks, checks every order type, saves and loads).

## Rules for callers (read first)
- `order.client`, `order.who`, `threads` keys, client `pc.name` and listing `seller`/`note` are **i18n keys**.
  Labels translate them by themselves; use `tr()` when you concatenate or take the first letter (avatar).
- Every text key in this API has 12 languages in `i18n/src/i18n_core.py` (also `FAULT_*`, `TOOL_*`, `PLACE_*`,
  `CITY_*`, `ROOM_n`, `Q_*`, `DAILY_*`, `EV_*`, `NM_*`, `WHO_*`, `KIND_*`, `ERR_*`, `POST_*`, `ISSUE_*`,
  `NOTE_*`, `MSG_*`, `SYM_*`, `REQ_*`, `REV_*`). Do not define these keys elsewhere (duplicate = build error).
- Shop lists `Data.shop_ids(cat)`: parts with `old = true` are used-market only (`buy_new` refuses them).
- Market offers: use `Game.haggle()` (listings carry hidden `min` and `patience`).
- The minute clock runs by itself and emits **`clock_changed`** only (never `changed`), so panels that watch
  `changed` are not rebuilt every few seconds. Set `Game.paused > 0` to stop it (tests: `clock_speed = 0`).
- Functions that fail emit `notify(text, "warn"|"bad")` themselves; you do not need to toast again.

## Data
- `CATS = ["case","mb","cpu","cool","ram","gpu","sto","psu"]` (assembly order).
- `parts[id] = {id, cat, brand, price, year, old, color?, ...}` (101 parts, DDR3 to DDR5):
  cpu `socket, perf, tdp, cores, threads, igpu` | gpu `perf, tdp, vram, length, fans, color` |
  mb `socket, ram, form ("ATX"|"mATX"), m2, color` | ram `type, gb, mhz, sticks, rgb, color` |
  psu `watt, grade (1 cheap .. 3 top)` | cool `cap (W), kind ("stock"|"tower"|"dual"|"aio"), height (mm), sockets[], rad` |
  sto `kind ("hdd"|"ssd"|"nvme"), gb` | case `color, glass, rgb, form, max_gpu, max_cool (mm), rad`.
- Fault tables (unchanged): `FAULTS, BURNT_BOOT, BOOT_SYMPTOM, FIX_TOOL, FAULT_SIGN, REPAIR_METHODS, FIX_ALT,
  METHOD_ICONS, PGA_SOCKETS`; extra `EYE_VISIBLE` (faults `inspect()` shows), `FAULT_LEVEL` (first level).
- `TOOLS [{id, price, icon}]`, `tool_info(id)`; names `tr("TOOL_"+id.to_upper())`, hint `..."_D"`.
- `ROOMS[0..4] = {name, desc, price, lvl, orders, offers, rent, icon}` (`Game.home` is the index).
- `CITIES {c1,c2,c3: {name, lvl}}`; `PLACES {id: {icon, lvl, open, close, city, pos:[x,y] 0..1}}`
  (home, shop, radio, pawn, scrap, club, auction, station, port_market, port_station, tech_surplus, tech_station);
  name `tr("PLACE_"+id.to_upper())`.
- `CLIENTS {NM_X: {who, pers, hue, icon}}`, `CLIENT_NAMES`, `PERSONAS`, `BUILDS`, `EVENTS {id: {icon, days, ...}}`
  (names `EV_<ID>`, `EV_<ID>_D`), `QUESTS`, `DAILY`, `XP_STEPS`.
- `get_part(id)`, `ids(cat)` (all), `shop_ids(cat := "")` (sold new), `short_name(id)`, `spec(id)` (one line),
  `slug(id)` (lowercase, other characters -> `_`), `model_path(id)` / `thumb_path(id)` (own `<slug>` file,
  else `PartModels.path/thumb`; check `ResourceLoader.exists`).

## Game: state
`money, debt, rep (0..100), xp, level, day, minute (480 = 8:00, max 1439), home (0..4), place, city,
tools {id: true}, inventory [inst], pcs [pc], bench_pc (uid or -1), orders [order], threads {client: [msg]},
unread {client: n}, deliveries [{id, day, price}], used [listing], flea [listing], stalls {pawn, scrap,
auction, club, port_market, tech_surplus: [listing]}, selling [{inst, price, day}], chips {gpu id: [dud,...]},
chip_stall [{uid, id, price, tested, dud}], reviews [{day, client, stars, text_key, args, pay, type}],
stats {}, today {spent, income, orders}, event {id, left}, quest_i, daily [], settings {lang, sound, vibro},
started, tutorial (free for the shell), week_paid, paused, autosave, clock_speed, rng`.

Signals: `changed, inventory_changed, pcs_changed, orders_changed, market_changed, messages_changed,
place_changed, city_changed, day_ended(summary), level_up(level), notify(text, kind "good"|"info"|"warn"|"bad"),
quest_changed, reviewed(review), earned(amount), xp_gained(amount), clock_changed(minute)`.

## Data shapes
- inst `{u, id, c (0..100), d (dirt 0..1), b (broken), k (fault known), f (fault id or ""), s (gpu/psu seal 1|0)}`
  + optional `seen, rep, rep_seen, fresh, cl (belongs to the client of PC uid cl: cannot be sold), own`.
- pc `{uid, owner "client"|"me", name, parts {cat: inst}, flags {cat: {...}, sys: {...}}, paste 0..1,
  order (uid or -1), tested, score, temp}`.
  Flags and `install()` defaults: case `{panel:false}`, mb `{screws:true}`, cpu `{ok:true}`,
  cool `{film:false, fan:false, order:true, paste:true}`, ram `{dual: sticks>=2}`,
  gpu `{screw:true, power: tdp<=75}`, sto `{cable: nvme}`, psu `{atx:false, eps:false, fan_down:true}`;
  `sys {front, os, xmp, cables 0..1, drv, virus 0..3}` (cables not connected by `install`).
- order `{uid, type "repair"|"clean"|"virus"|"diagnose"|"upgrade"|"build", client, who, pers, sym, fault, pay,
  labor, budget, deposit, req (key or ""), need {gpu?, cpu?, ram?, cores?, ssd?, rgb?, quiet?, cool?},
  cat, fault_u, orig, repl, deadline (day), accepted, stage "offer"|"pickup"|"on_bench"|"ready"|"done",
  house (0..11, city map), pc (uid or -1), pcdata, hue, made, haggled, paste}`.
  `pay` is the total; `deposit` (part of it) comes on accept, `deliver` pays the rest. Deposit: repair that needs a
new part or a donor chip = the whole part budget; upgrade = price of the new part; build = 65% of the budget.
Safety net: a player with less than 100 and no cleaning/virus order gets a free cleaning offer at once (after
spending, paying debt, or at day end).
- message `{from "client"|"me", text_key, args, day, minute}` (format `tr(text_key).format(args)`).
- listing `{uid, market, id, c, d, f, s, price, min, seller, note, patience, known, checked, day}` (+`rival`
  for auction lots). `market`: used, radio, pawn, scrap, club, port_market, tech_surplus, auction.
- `end_day()` summary `{day, income, spent, orders, arrived [id], failed [client], sold [id], rent, fee,
  event (new event id or ""), offers}`.

## Game: functions
Start and save: `new_game()`, `save_game()`, `load_game() -> bool` (false: no save; missing fields are filled),
`uid()`.

Parts and computers: `make_inst(id, cond := 100, dirt := 0.0, broken := false)`, `part(inst)`,
`new_pc(owner)`, `find_pc(uid)`, `bench()`, `put_on_bench(pc)`, `start_build()` (empty own PC on the bench),
`fit_error(pc, inst) -> "" | "ERR_*"`, `install(pc, inst, flags := {}) -> bool` (from inventory),
`uninstall_error(pc, cat) -> "" | "ERR_*"`, `uninstall(pc, cat) -> bool` (to inventory),
`set_flag(pc, cat, key, value)`, `cables_missing(pc) -> [{cat, key, spot}]` (spot = `World.SPOTS` key),
`connect_cables(pc, quality := 0.75)` (plugs all; `ties` tool +0.2), `pc_dirt(pc) -> 0..1`,
`set_dust(pc, cat, d)`, `finish_clean(pc)` (end of the cleaning minigame), `set_paste(pc, q 0..1)`,
`set_sys(pc, "os"|"drv"|"virus"|"xmp"|"front"|"cables", value)`.

Power and tests: `post_check(pc) -> {ok, fan_error, no_boot, cmos_err, slow, reason (POST_* key),
boot ("nopower"|"nopost"|"beeps"|"noimage"|"noboot"|""), led ("CPU"|"DRAM"|"VGA"|"BOOT"|""), beeps}`,
`bench_calc(pc) -> {ok, perf, score, fps, temp, gpu_temp, idle_temp, throttle, reboot, artifacts, virus,
has_driver, single_channel, load_w, psu_w, reason}` (no side effects), `run_bench(pc)` (saves score/temp,
takes time), `power_surge(pc) -> burnt cat or ""` (call when powering on; bad PSUs can burn parts).

Diagnosis and repair: `fault_of`, `set_fault`, `pick_fault(id, only_dead := false)`, `fault_fix`, `can_repair`,
`inspect(inst) -> {fault (only visible ones), seal}`, `reveal(inst)`, `test_part(inst) -> {done, need (tool id
if missing), broken, fault}` (PSU needs psu_tester or multimeter, board postcard or multimeter),
`scope_found(inst, signs)`, `method_fixes(inst, m)`, `repair_part(inst, ok, opened := true)`,
`apply_repair(inst, method, ok) -> "fixed"|"failed"|"no_help"|"serviced"|"nothing"|"dud"` (call after the
minigame), `chip_count(id)`, `take_chip(id)`, `buy_chip(entry)`, `salvage_chip(inst)` (needs hotair),
`chip_price(id, tested) -> int` (stall price of a donor chip).

Money and shops: `new_price(id)`, `price_factor(cat)`, `express_fee(id)`, `express_price(id)` (price + fee;
courier tool: no fee), `buy_new(id, express := false) -> bool` (express: now, +60 min; else next morning),
`value(inst)`, `quick_price(inst)` / `quick_sell_price`, `quick_sell(inst) -> money`,
`sell_part(inst, price)`, `list_for_sale(inst, price)`, `unlist(entry)` (entry of `selling`),
`pc_value(pc)`, `sell_pc(pc)` (own PCs), `buy_tool(id)`, `max_orders()`, `upgrade_room()` / `buy_room()`,
`pay_debt(amount) -> paid`.

Markets: `market(id) -> listings`, `haggle(listing, offer) -> {result "accept"|"counter"|"refuse"|"gone",
price}`, `check_listing(listing) -> {checked, broken, fault}` (look in person, not for "used"),
`buy_listing(listing) -> bool`, `bid(lot, amount) -> {result "won"|"outbid"|"low"|"gone", price}`.

Orders and phone: `gen_order(type := "")`, `accept(order) -> bool` (limit `max_orders()`), `decline(order)`,
`haggle_order(order, ask) -> {result, pay}` (once, offers only), `pickup(order) -> pc` (also starts a build,
bench is set), `find_order(uid)`, `active_orders()`, `order_pc(order)`, `order_symptom(order)`,
`order_requirement(order)` (formatted text), `deliver_issues(order, pc) -> [ISSUE_*|POST_* keys]` (show as a
checklist), `can_deliver(order, pc)`, `ready_pc(order)`, `deliver(order, pc) -> money` (review, XP, rep),
`mark_read(client)`, `unread_total()`. `stage` switches between "on_bench" and "ready" automatically.

Time, progress, places: `add_time(minutes)`, `is_late()` (22:00+), `xp_need(lv := -1)` / `xp_next()`,
`add_xp(n)`, `bump(stat, n := 1)`, `end_day() -> summary` (parcels, sales, rent, events, markets, new offers,
daily tasks, autosave), `unlocked(place_or_city)`, `travel(place) -> minutes`, `travel_time(place)` /
`travel_minutes`, `is_open(place)`, `quest() -> {id, title, desc, goal, value, done, money, xp}` (title/desc
are keys; {} when done), `claim_quest()`, `daily_tasks() -> [{id, title, goal, value, done, claimed, money}]`,
`claim_daily(i)`.

## Day-one story (for the tutorial)
`new_game()` gives two offers: NM_GALYA repair (`ram_contacts`: beeps, `POST_RAM`; fix by "contacts" after the
scope, or replace with the new "Kingston ValueRAM 4GB DDR3-1600", ~$15 express) and NM_OLEG cleaning (only
dust, no money needed). Start: $120, debt $1500.
