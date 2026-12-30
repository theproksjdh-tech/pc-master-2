extends Node
## PC Master 2 static content: parts catalog, fault and repair tables, tools, places, rooms, clients,
## events, quests. Read-only at run time (state lives in Game). Text is i18n keys (i18n/src/i18n_core.py).

const CATS := ["case", "mb", "cpu", "cool", "ram", "gpu", "sto", "psu"]

var parts := {}

const FAULTS := {
	"psu_fuse": {"cat": "psu", "boot": "nopower", "fix": "smd", "see": false, "labor": 55, "cost": 3, "w": 3},
	"psu_caps": {"cat": "psu", "boot": "reboot", "fix": "caps", "see": true, "danger": 0.3, "labor": 50, "cost": 8, "w": 3},
	"psu_short": {"cat": "psu", "boot": "nopower", "fix": "smd", "see": true, "danger": 0.65, "labor": 70, "cost": 10, "w": 2},
	"psu_fan": {"cat": "psu", "boot": "reboot", "fix": "fan", "see": true, "labor": 30, "cost": 12, "w": 2},
	"psu_dead": {"cat": "psu", "boot": "nopower", "fix": "replace", "see": false, "labor": 25, "cost": 0, "w": 1},
	"gpu_paste": {"cat": "gpu", "boot": "hot_gpu", "fix": "gpu_service", "see": false, "labor": 50, "cost": 9, "w": 4},
	"gpu_fan": {"cat": "gpu", "boot": "hot_gpu", "fix": "fan", "see": true, "labor": 35, "cost": 15, "w": 3},
	"gpu_vram": {"cat": "gpu", "boot": "artifacts", "fix": "bga", "see": false, "labor": 120, "cost": 0, "w": 2},
	"gpu_conn": {"cat": "gpu", "boot": "noimage", "fix": "conn", "see": true, "labor": 75, "cost": 12, "w": 2},
	"gpu_bios": {"cat": "gpu", "boot": "noimage", "fix": "flash", "see": false, "labor": 45, "cost": 0, "w": 1},
	"gpu_dead": {"cat": "gpu", "boot": "noimage", "fix": "chip", "see": false, "labor": 160, "cost": 0, "w": 1},
	"ram_contacts": {"cat": "ram", "boot": "beeps", "fix": "contacts", "see": true, "labor": 20, "cost": 0, "w": 3},
	"ram_dead": {"cat": "ram", "boot": "beeps", "fix": "replace", "see": false, "labor": 20, "cost": 0, "w": 2},
	"mb_caps": {"cat": "mb", "boot": "nopost", "fix": "caps", "see": true, "labor": 60, "cost": 8, "w": 3},
	"mb_bios": {"cat": "mb", "boot": "nopost", "fix": "cmos", "see": false, "labor": 30, "cost": 0, "w": 2},
	"mb_battery": {"cat": "mb", "boot": "cmos_err", "fix": "battery", "see": false, "labor": 15, "cost": 3, "w": 2},
	"mb_pins": {"cat": "mb", "boot": "nopost", "fix": "pins", "see": true, "labor": 60, "cost": 0, "w": 2},
	"mb_dead": {"cat": "mb", "boot": "nopost", "fix": "replace", "see": false, "labor": 25, "cost": 0, "w": 1},
	"cpu_pins": {"cat": "cpu", "boot": "nopost", "fix": "pins", "see": true, "labor": 55, "cost": 0, "w": 2},
	"cpu_dead": {"cat": "cpu", "boot": "nopost", "fix": "replace", "see": false, "labor": 25, "cost": 0, "w": 1},
	"sto_bad": {"cat": "sto", "boot": "slow", "fix": "replace", "see": false, "labor": 35, "cost": 0, "w": 2},
	"sto_dead": {"cat": "sto", "boot": "noboot", "fix": "replace", "see": false, "labor": 25, "cost": 0, "w": 2},
	"cool_fan": {"cat": "cool", "boot": "hot_cpu", "fix": "fan", "see": true, "labor": 25, "cost": 10, "w": 3},
	"cool_pump": {"cat": "cool", "boot": "hot_cpu", "fix": "replace", "see": false, "labor": 25, "cost": 0, "w": 1},
	# burnt by a power surge: visible scorch marks, only a replacement helps
	"burnt": {"cat": "", "boot": "", "fix": "replace", "see": true, "labor": 30, "cost": 0, "w": 0},
}
const BURNT_BOOT := {"psu": "nopower", "mb": "nopost", "cpu": "nopost", "ram": "beeps", "gpu": "noimage", "sto": "noboot", "cool": "hot_cpu", "case": "nopower"}
const BOOT_SYMPTOM := {"nopower": "SYM_PSU", "nopost": "SYM_NOPOST", "beeps": "SYM_RAM", "noimage": "SYM_NOIMAGE", "noboot": "SYM_STO",
	"reboot": "SYM_REBOOT", "hot_gpu": "SYM_HOT_GPU", "hot_cpu": "SYM_HOT_CPU", "artifacts": "SYM_GPU", "cmos_err": "SYM_CMOS", "slow": "SYM_SLOW"}
## Tools a repair method needs.
const FIX_TOOL := {"caps": "solder", "smd": "solder", "conn": "solder", "bga": "hotair", "flash": "programmer", "chip": "hotair"}
## What a fault looks like under magnification ("" = nothing to see, find it by testing).
const FAULT_SIGN := {"psu_fuse": "fuse_blown", "psu_caps": "cap_swollen", "psu_short": "mosfet_burnt", "psu_fan": "fan_hair",
	"psu_dead": "board_burnt", "gpu_paste": "dry_paste", "gpu_fan": "fan_hair", "gpu_vram": "vram_balls", "gpu_conn": "conn_melted",
	"gpu_bios": "", "gpu_dead": "die_crack", "ram_contacts": "contacts_oxid", "ram_dead": "chip_crack", "mb_caps": "cap_swollen",
	"mb_bios": "", "mb_battery": "battery_old", "mb_pins": "pins_bent", "mb_dead": "board_burnt", "cpu_pins": "pins_bent",
	"cpu_dead": "substrate_burn", "sto_bad": "", "sto_dead": "", "cool_fan": "fan_hair", "cool_pump": "", "burnt": "board_burnt"}
const REPAIR_METHODS := {"gpu": ["gpu_service", "fan", "conn", "bga", "flash", "chip"], "psu": ["psu_service", "smd", "caps", "fan"],
	"mb": ["caps", "pins", "cmos", "battery"], "ram": ["contacts"], "cpu": ["pins"], "cool": ["fan"], "sto": []}
const FIX_ALT := {"psu_fan": ["psu_service"], "cool_fan": [], "gpu_fan": []}
const METHOD_ICONS := {"gpu_service": "gpu", "psu_service": "plug-zap", "fan": "fan", "conn": "plug", "bga": "thermometer-sun",
	"flash": "cpu", "smd": "flame", "caps": "battery-warning", "pins": "crosshair", "cmos": "refresh-cw", "battery": "battery-full", "contacts": "eraser", "chip": "microchip"}
const PGA_SOCKETS := ["AM4", "AM3+"]
## Faults you can spot with the naked eye (the rest need the microscope or a test).
const EYE_VISIBLE := ["burnt", "gpu_conn", "gpu_fan", "cool_fan", "mb_caps", "psu_fan", "cpu_pins"]
## Player level from which a fault can show up in orders.
const FAULT_LEVEL := {"ram_contacts": 1, "mb_battery": 1, "mb_bios": 1, "cool_fan": 1, "psu_fan": 1, "sto_bad": 1,
	"gpu_fan": 2, "gpu_paste": 2, "psu_dead": 2, "psu_fuse": 2, "ram_dead": 2, "cpu_pins": 2, "sto_dead": 2,
	"mb_caps": 3, "mb_pins": 3, "gpu_conn": 3, "psu_caps": 3, "psu_short": 3, "cool_pump": 3,
	"gpu_vram": 4, "gpu_bios": 4, "mb_dead": 4, "cpu_dead": 4, "gpu_dead": 5, "burnt": 99}

const TOOLS := [
	{"id": "strap", "price": 25, "icon": "shield-check"},
	{"id": "multimeter", "price": 150, "icon": "gauge"},
	{"id": "postcard", "price": 90, "icon": "circuit-board"},
	{"id": "compressor", "price": 400, "icon": "wind"},
	{"id": "ties", "price": 40, "icon": "cable"},
	{"id": "paste_pro", "price": 120, "icon": "pipette"},
	{"id": "solder", "price": 600, "icon": "flame"},
	{"id": "psu_tester", "price": 70, "icon": "plug-zap"},
	{"id": "programmer", "price": 90, "icon": "binary"},
	{"id": "hotair", "price": 480, "icon": "thermometer-sun"},
	{"id": "microscope", "price": 320, "icon": "microscope"},
	{"id": "courier", "price": 900, "icon": "truck"},
]

## XP needed to go from level N to N+1 (index N-1); past the table +300 per level.
const XP_STEPS := [100, 180, 300, 450, 620, 800, 1000, 1200, 1450, 1700]

## Workshop levels (Game.home): garage, room at home, kiosk, service centre, mall flagship. rent is nightly.
const ROOMS := [
	{"name": "ROOM_0", "desc": "ROOM_0_D", "price": 0, "lvl": 1, "orders": 2, "offers": 3, "rent": 0, "icon": "warehouse"},
	{"name": "ROOM_1", "desc": "ROOM_1_D", "price": 400, "lvl": 2, "orders": 3, "offers": 4, "rent": 5, "icon": "house"},
	{"name": "ROOM_2", "desc": "ROOM_2_D", "price": 1500, "lvl": 4, "orders": 4, "offers": 4, "rent": 15, "icon": "store"},
	{"name": "ROOM_3", "desc": "ROOM_3_D", "price": 4500, "lvl": 6, "orders": 5, "offers": 5, "rent": 35, "icon": "wrench"},
	{"name": "ROOM_4", "desc": "ROOM_4_D", "price": 12000, "lvl": 9, "orders": 6, "offers": 6, "rent": 70, "icon": "building-2"},
]

## move = price of moving the workshop there (Game.move_home), pay = client pay multiplier.
const CITIES := {"c1": {"name": "CITY_C1", "lvl": 1, "move": 0, "pay": 1.0}, "c2": {"name": "CITY_C2", "lvl": 5, "move": 5000, "pay": 1.15},
	"c3": {"name": "CITY_C3", "lvl": 7, "move": 14000, "pay": 1.3}}

## Video lessons (RemTube). advanced: the job cannot be done at all before the video. Name SKILL_<ID>, _D.
const SKILLS := {
	"dust": {"icon": "brush", "lvl": 1, "advanced": false, "scene": "dust"},
	"ram": {"icon": "memory-stick", "lvl": 1, "advanced": false, "scene": "ram"},
	"paste": {"icon": "pipette", "lvl": 1, "advanced": false, "scene": "paste"},
	"cooler": {"icon": "fan", "lvl": 1, "advanced": false, "scene": "cooler"},
	"front_panel": {"icon": "plug", "lvl": 1, "advanced": false, "scene": "front_panel"},
	"psu_cables": {"icon": "plug-zap", "lvl": 1, "advanced": false, "scene": "psu_cables"},
	"gpu": {"icon": "gpu", "lvl": 1, "advanced": false, "scene": "gpu"},
	"post_codes": {"icon": "volume-2", "lvl": 1, "advanced": false, "scene": "post_codes"},
	"os_install": {"icon": "app-window", "lvl": 2, "advanced": false, "scene": "os_install"},
	"multimeter": {"icon": "gauge", "lvl": 2, "advanced": false, "scene": "multimeter"},
	"cable_mgmt": {"icon": "cable", "lvl": 3, "advanced": true, "scene": "cable_mgmt"},
	"solder": {"icon": "flame", "lvl": 3, "advanced": false, "scene": "solder"},
	"overclock": {"icon": "gauge-circle", "lvl": 4, "advanced": false, "scene": "overclock"},
	"delid": {"icon": "cpu", "lvl": 5, "advanced": true, "scene": "delid"},
	"bga": {"icon": "thermometer-sun", "lvl": 5, "advanced": true, "scene": "bga"},
	"chip_swap": {"icon": "microchip", "lvl": 6, "advanced": true, "scene": "chip_swap"},
}

## Staff, from room 2 on. role: "scout" finds bargains, "repairer" does simple work, "seller" sells.
const WORKERS := [
	{"id": "vitya", "name": "WK_VITYA", "role": "scout", "lvl": 4, "wage": 20, "price": 150, "skill": 1},
	{"id": "arsen", "name": "WK_ARSEN", "role": "seller", "lvl": 4, "wage": 25, "price": 200, "skill": 1},
	{"id": "sonya", "name": "WK_SONYA", "role": "repairer", "lvl": 5, "wage": 35, "price": 300, "skill": 1},
	{"id": "gleb", "name": "WK_GLEB", "role": "scout", "lvl": 7, "wage": 45, "price": 700, "skill": 2},
	{"id": "nika", "name": "WK_NIKA", "role": "repairer", "lvl": 8, "wage": 60, "price": 900, "skill": 2},
]

## People who buy whole computers from you (names NM_B1.. and a persona).
const BUYERS := {"NM_B1": "kind", "NM_B2": "stingy", "NM_B3": "gamer", "NM_B4": "picky", "NM_B5": "hurry", "NM_B6": "stingy"}

## open/close are hours; pos is a 0..1 point on the city map; name = "PLACE_" + id.to_upper().
const PLACES := {
	"home": {"icon": "house", "lvl": 1, "open": 0, "close": 24, "city": "c1", "pos": [0.5, 0.55]},
	"shop": {"icon": "store", "lvl": 1, "open": 9, "close": 21, "city": "c1", "pos": [0.3, 0.4]},
	"radio": {"icon": "radio", "lvl": 2, "open": 8, "close": 16, "city": "c1", "pos": [0.75, 0.3]},
	"pawn": {"icon": "hand-coins", "lvl": 2, "open": 10, "close": 19, "city": "c1", "pos": [0.22, 0.72]},
	"scrap": {"icon": "trash-2", "lvl": 3, "open": 9, "close": 17, "city": "c1", "pos": [0.85, 0.8]},
	"club": {"icon": "gamepad-2", "lvl": 3, "open": 12, "close": 23, "city": "c1", "pos": [0.62, 0.68]},
	"auction": {"icon": "gavel", "lvl": 4, "open": 11, "close": 18, "city": "c1", "pos": [0.55, 0.18]},
	"station": {"icon": "train-front", "lvl": 5, "open": 0, "close": 24, "city": "c1", "pos": [0.1, 0.15]},
	"port_market": {"icon": "ship", "lvl": 5, "open": 8, "close": 18, "city": "c2", "pos": [0.35, 0.45]},
	"port_station": {"icon": "train-front", "lvl": 5, "open": 0, "close": 24, "city": "c2", "pos": [0.8, 0.2]},
	"tech_surplus": {"icon": "factory", "lvl": 7, "open": 10, "close": 17, "city": "c3", "pos": [0.6, 0.55]},
	"tech_station": {"icon": "train-front", "lvl": 7, "open": 0, "close": 24, "city": "c3", "pos": [0.15, 0.8]},
}

## Personalities: pay multiplier, extra deadline days, strictness of the review.
const PERSONAS := {
	"kind": {"pay": 1.0, "days": 1, "strict": 0},
	"picky": {"pay": 1.25, "days": 0, "strict": 1},
	"hurry": {"pay": 1.3, "days": -1, "strict": 0},
	"stingy": {"pay": 0.85, "days": 1, "strict": 0},
	"gamer": {"pay": 1.1, "days": 0, "strict": 0},
}

## Client id is also the i18n key of the name (show tr(order.client)); "who" is a one-line description key.
const CLIENTS := {
	"NM_GALYA": {"who": "WHO_GALYA", "pers": "kind", "hue": 0.95, "icon": "coffee"},
	"NM_OLEG": {"who": "WHO_OLEG", "pers": "stingy", "hue": 0.08, "icon": "car"},
	"NM_TIMUR": {"who": "WHO_TIMUR", "pers": "gamer", "hue": 0.6, "icon": "gamepad-2"},
	"NM_MARINA": {"who": "WHO_MARINA", "pers": "picky", "hue": 0.82, "icon": "palette"},
	"NM_ANNA": {"who": "WHO_ANNA", "pers": "kind", "hue": 0.33, "icon": "graduation-cap"},
	"NM_SASHA": {"who": "WHO_SASHA", "pers": "stingy", "hue": 0.55, "icon": "book-open"},
	"NM_IGOR": {"who": "WHO_IGOR", "pers": "picky", "hue": 0.13, "icon": "briefcase"},
	"NM_LIZA": {"who": "WHO_LIZA", "pers": "hurry", "hue": 0.75, "icon": "video"},
	"NM_BORIS": {"who": "WHO_BORIS", "pers": "picky", "hue": 0.45, "icon": "cog"},
	"NM_KARINA": {"who": "WHO_KARINA", "pers": "kind", "hue": 0.02, "icon": "images"},
	"NM_PASHA": {"who": "WHO_PASHA", "pers": "gamer", "hue": 0.68, "icon": "headphones"},
	"NM_VERA": {"who": "WHO_VERA", "pers": "hurry", "hue": 0.9, "icon": "store"},
	"NM_DENIS": {"who": "WHO_DENIS", "pers": "kind", "hue": 0.5, "icon": "terminal"},
	"NM_RUSLAN": {"who": "WHO_RUSLAN", "pers": "hurry", "hue": 0.04, "icon": "users"},
	"NM_KATYA": {"who": "WHO_KATYA", "pers": "kind", "hue": 0.27, "icon": "notebook-pen"},
	"NM_STEPAN": {"who": "WHO_STEPAN", "pers": "stingy", "hue": 0.22, "icon": "sprout"},
	"NM_MAX": {"who": "WHO_MAX", "pers": "gamer", "hue": 0.78, "icon": "sparkles"},
	"NM_ELENA": {"who": "WHO_ELENA", "pers": "hurry", "hue": 0.58, "icon": "heart-pulse"},
}

## Keys of all client names, in CLIENTS order.
const CLIENT_NAMES := ["NM_GALYA", "NM_OLEG", "NM_TIMUR", "NM_MARINA", "NM_ANNA", "NM_SASHA", "NM_IGOR", "NM_LIZA", "NM_BORIS",
	"NM_KARINA", "NM_PASHA", "NM_VERA", "NM_DENIS", "NM_RUSLAN", "NM_KATYA", "NM_STEPAN", "NM_MAX", "NM_ELENA"]

## Build requirements: minimal values checked by Game.deliver_issues().
const BUILDS := {
	"office": {"lvl": 3, "budget": 440, "labor": 60, "days": 4, "need": {}},
	"study": {"lvl": 3, "budget": 460, "labor": 65, "days": 4, "need": {"ssd": true}},
	"game": {"lvl": 4, "budget": 750, "labor": 90, "days": 4, "need": {"gpu": 90, "ssd": true}},
	"quiet": {"lvl": 4, "budget": 800, "labor": 100, "days": 5, "need": {"gpu": 90, "quiet": true}},
	"rgb": {"lvl": 5, "budget": 950, "labor": 120, "days": 5, "need": {"gpu": 100, "rgb": true}},
	"stream": {"lvl": 5, "budget": 1600, "labor": 160, "days": 5, "need": {"gpu": 170, "cores": 8, "ssd": true}},
}

const EVENTS := {
	"sale": {"icon": "badge-percent", "days": 2, "prices": {"gpu": 0.85}},
	"ram": {"icon": "trending-up", "days": 4, "prices": {"ram": 1.35}},
	"heat": {"icon": "sun", "days": 3, "heat": 8, "types": {"clean": 3}},
	"storm": {"icon": "zap", "days": 1, "faults": ["psu_dead", "psu_fuse", "psu_short", "mb_dead"]},
	"virus": {"icon": "bug", "days": 2, "types": {"virus": 5}},
	"school": {"icon": "graduation-cap", "days": 3, "types": {"build": 3, "upgrade": 2}},
	"holiday": {"icon": "gift", "days": 2, "pay": 1.15},
}

## Story goals in order. stat is Game.stats[stat], or "level"/"home"/"debt"/"tools" read from the state.
const QUESTS := [
	{"id": "first", "stat": "delivered", "goal": 1, "money": 20, "xp": 20},
	{"id": "clean", "stat": "cleans", "goal": 1, "money": 20, "xp": 20},
	{"id": "stars", "stat": "stars5", "goal": 2, "money": 30, "xp": 30},
	{"id": "tool", "stat": "tools", "goal": 1, "money": 30, "xp": 30},
	{"id": "scope", "stat": "scopes", "goal": 3, "money": 30, "xp": 30},
	{"id": "level3", "stat": "level", "goal": 3, "money": 50, "xp": 0},
	{"id": "radio", "stat": "visit_radio", "goal": 1, "money": 40, "xp": 30},
	{"id": "room", "stat": "home", "goal": 1, "money": 60, "xp": 50},
	{"id": "solder", "stat": "solder_repairs", "goal": 1, "money": 80, "xp": 60},
	{"id": "build", "stat": "done_build", "goal": 1, "money": 100, "xp": 80},
	{"id": "debt500", "stat": "debt_paid", "goal": 500, "money": 80, "xp": 60},
	{"id": "diag", "stat": "done_diagnose", "goal": 3, "money": 90, "xp": 70},
	{"id": "city", "stat": "visit_c2", "goal": 1, "money": 100, "xp": 80},
	{"id": "free", "stat": "debt", "goal": 0, "money": 300, "xp": 200},
]

## A gift for every real day: seven in a row, then again from the start.
const GIFTS := [{"money": 20}, {"money": 30}, {"box": "common"}, {"money": 50}, {"money": 80}, {"box": "rare"}, {"box": "epic"}]

## Boxes of old hardware. w = odds of the five rarities for each part inside.
const BOXES := {
	"common": {"price": 45, "n": 3, "w": [82, 15, 2.6, 0.35, 0.05], "color": Color("8a949a")},
	"rare": {"price": 190, "n": 4, "w": [30, 42, 23, 4.4, 0.6], "color": Color("4c86c6")},
	"epic": {"price": 720, "n": 5, "w": [3, 21, 46, 24, 6], "color": Color("9466d8")}}
const RARITY_COLORS := [Color("8a949a"), Color("6fb24a"), Color("4c86c6"), Color("9466d8"), Color("e6a23c")]
const RARITY_CUTS := [60, 180, 450, 1100]

## Other repairers in town: score = base + grow for every day.
const MASTERS := [
	{"name": "Kolya_PC", "base": 6, "grow": 3}, {"name": "TechnoBro", "base": 14, "grow": 4},
	{"name": "Mikhalych", "base": 30, "grow": 4}, {"name": "Stas", "base": 45, "grow": 7},
	{"name": "PC_Doctor", "base": 80, "grow": 6}, {"name": "Masha_IT", "base": 130, "grow": 8},
	{"name": "Servis-24", "base": 220, "grow": 10}, {"name": "MegaComp", "base": 400, "grow": 14}]

## Daily task pool: three are drawn every morning.
const DAILY := [
	{"id": "deliver", "stat": "delivered", "goal": 1, "money": 15, "lvl": 1},
	{"id": "deliver2", "stat": "delivered", "goal": 2, "money": 35, "lvl": 2},
	{"id": "clean", "stat": "cleans", "goal": 1, "money": 15, "lvl": 1},
	{"id": "repair", "stat": "repairs", "goal": 1, "money": 20, "lvl": 1},
	{"id": "inspect", "stat": "scopes", "goal": 2, "money": 15, "lvl": 1},
	{"id": "bench", "stat": "benchmarks", "goal": 2, "money": 15, "lvl": 2},
	{"id": "used", "stat": "bought_used", "goal": 1, "money": 15, "lvl": 1},
	{"id": "stars", "stat": "stars5", "goal": 1, "money": 25, "lvl": 2},
]


func _init() -> void:
	_fill_cpus()
	_fill_gpus()
	_fill_boards()
	_fill_ram()
	_fill_psu()
	_fill_coolers()
	_fill_storage()
	_fill_cases()
	_fill_more()


func _add(id: String, cat: String, price: int, year: int, extra := {}) -> void:
	var brand: String = id.split(" ")[0]
	if id.begins_with("be quiet!"):
		brand = "be quiet!"
	elif id.begins_with("Cooler Master"):
		brand = "Cooler Master"
	elif id.begins_with("Fractal"):
		brand = "Fractal Design"
	var p := {"id": id, "cat": cat, "price": price, "brand": brand, "year": year, "old": false}
	p.merge(extra, true)
	parts[id] = p


func _cpu(id: String, price: int, year: int, socket: String, cores: int, threads: int, tdp: int, perf: int, igpu: bool, old := false) -> void:
	_add(id, "cpu", price, year, {"socket": socket, "cores": cores, "threads": threads, "tdp": tdp, "perf": perf, "igpu": igpu, "old": old})


func _fill_cpus() -> void:
	_cpu("Intel Core i3-2120", 25, 2011, "LGA1155", 2, 4, 65, 18, true, true)
	_cpu("Intel Core i5-3470", 40, 2012, "LGA1155", 4, 4, 77, 27, true, true)
	_cpu("Intel Core i5-4460", 45, 2014, "LGA1150", 4, 4, 84, 29, true, true)
	_cpu("Intel Core i7-4790K", 85, 2014, "LGA1150", 4, 8, 88, 40, true, true)
	_cpu("AMD FX-6300", 35, 2012, "AM3+", 6, 6, 95, 20, false, true)
	_cpu("Intel Core i5-7500", 55, 2017, "LGA1151", 4, 4, 65, 34, true, true)
	_cpu("Intel Core i5-9400F", 75, 2019, "LGA1151 v2", 6, 6, 65, 48, false)
	_cpu("Intel Core i3-10100F", 70, 2020, "LGA1200", 4, 8, 65, 45, false)
	_cpu("Intel Core i5-10400F", 95, 2020, "LGA1200", 6, 12, 65, 55, false)
	_cpu("Intel Core i5-12400F", 125, 2022, "LGA1700", 6, 12, 65, 72, false)
	_cpu("Intel Core i5-13600K", 250, 2022, "LGA1700", 14, 20, 125, 98, true)
	_cpu("Intel Core i7-14700K", 340, 2023, "LGA1700", 20, 28, 125, 112, true)
	_cpu("Intel Core Ultra 5 245K", 240, 2024, "LGA1851", 14, 14, 125, 95, true)
	_cpu("AMD Ryzen 5 1600", 55, 2017, "AM4", 6, 12, 65, 40, false, true)
	_cpu("AMD Ryzen 5 3600", 90, 2019, "AM4", 6, 12, 65, 58, false)
	_cpu("AMD Ryzen 5 5600", 130, 2022, "AM4", 6, 12, 65, 72, false)
	_cpu("AMD Ryzen 5 5600G", 140, 2021, "AM4", 6, 12, 65, 64, true)
	_cpu("AMD Ryzen 7 5800X3D", 290, 2022, "AM4", 8, 16, 105, 95, false)
	_cpu("AMD Ryzen 5 7600", 190, 2023, "AM5", 6, 12, 65, 84, true)
	_cpu("AMD Ryzen 7 7800X3D", 370, 2023, "AM5", 8, 16, 120, 122, true)
	_cpu("AMD Ryzen 7 9800X3D", 470, 2024, "AM5", 8, 16, 120, 140, true)


func _gpu(id: String, price: int, year: int, tdp: int, perf: int, vram: int, length: int, fans: int, color: String, old := false) -> void:
	_add(id, "gpu", price, year, {"tdp": tdp, "perf": perf, "vram": vram, "length": length, "fans": fans, "color": color, "old": old})


func _fill_gpus() -> void:
	_gpu("NVIDIA GeForce GT 710", 45, 2016, 19, 6, 2, 145, 1, "#2b2f36")
	_gpu("NVIDIA GeForce GTX 1050 Ti", 110, 2016, 75, 30, 4, 170, 1, "#23272e", true)
	_gpu("NVIDIA GeForce GTX 1060 6GB", 130, 2016, 120, 52, 6, 250, 2, "#1f2328", true)
	_gpu("NVIDIA GeForce GTX 1080 Ti", 230, 2017, 250, 96, 11, 267, 2, "#2a2a2c", true)
	_gpu("NVIDIA GeForce GTX 1650", 150, 2019, 75, 38, 4, 170, 1, "#2c3038")
	_gpu("NVIDIA GeForce RTX 2060", 190, 2019, 160, 88, 6, 230, 2, "#34383f", true)
	_gpu("NVIDIA GeForce RTX 3060", 290, 2021, 170, 102, 12, 240, 2, "#20242a")
	_gpu("NVIDIA GeForce RTX 3070", 380, 2020, 220, 133, 8, 285, 2, "#3a3d42", true)
	_gpu("NVIDIA GeForce RTX 4060", 300, 2023, 115, 112, 8, 245, 2, "#24282e")
	_gpu("NVIDIA GeForce RTX 4070 SUPER", 610, 2024, 220, 180, 12, 300, 3, "#1b1d20")
	_gpu("NVIDIA GeForce RTX 4090", 1800, 2022, 450, 310, 24, 336, 3, "#141518", true)
	_gpu("NVIDIA GeForce RTX 5060", 310, 2025, 145, 134, 8, 240, 2, "#2f343c")
	_gpu("NVIDIA GeForce RTX 5080", 1100, 2025, 360, 270, 16, 304, 3, "#17191d")
	_gpu("AMD Radeon RX 580 8GB", 120, 2017, 185, 50, 8, 260, 2, "#3b1f22", true)
	_gpu("AMD Radeon RX 6600", 220, 2021, 132, 96, 8, 240, 2, "#2a2024")
	_gpu("AMD Radeon RX 6700 XT", 310, 2021, 230, 122, 12, 267, 2, "#2b1c1f", true)
	_gpu("AMD Radeon RX 7800 XT", 510, 2023, 263, 178, 16, 300, 3, "#1f1718")
	_gpu("AMD Radeon RX 9070 XT", 650, 2025, 304, 232, 16, 320, 3, "#191415")
	_gpu("Intel Arc B580", 270, 2024, 190, 116, 12, 272, 2, "#20264a")


func _mb(id: String, price: int, year: int, socket: String, ram: String, form: String, m2: bool, color: String, old := false) -> void:
	_add(id, "mb", price, year, {"socket": socket, "ram": ram, "form": form, "m2": m2, "color": color, "old": old})


func _fill_boards() -> void:
	_mb("Gigabyte GA-B75M-D3H", 55, 2012, "LGA1155", "DDR3", "mATX", false, "#1d3b5c", true)
	_mb("ASUS H81M-K", 45, 2013, "LGA1150", "DDR3", "mATX", false, "#3a2f28", true)
	_mb("Gigabyte GA-78LMT-USB3", 45, 2012, "AM3+", "DDR3", "mATX", false, "#1d3b5c", true)
	_mb("ASUS H110M-K", 55, 2016, "LGA1151", "DDR4", "mATX", false, "#2b2f36", true)
	_mb("ASUS PRIME H310M-E", 60, 2018, "LGA1151 v2", "DDR4", "mATX", true, "#33363c")
	_mb("ASRock H410M-HDV", 65, 2020, "LGA1200", "DDR4", "mATX", true, "#202226")
	_mb("MSI MAG B560 TOMAHAWK WIFI", 130, 2021, "LGA1200", "DDR4", "ATX", true, "#1c1d22")
	_mb("ASUS PRIME B450M-A", 70, 2018, "AM4", "DDR4", "mATX", true, "#30343c")
	_mb("Gigabyte B550 AORUS ELITE", 140, 2020, "AM4", "DDR4", "ATX", true, "#14161a")
	_mb("ASUS PRIME H610M-K D4", 80, 2022, "LGA1700", "DDR4", "mATX", true, "#30343c")
	_mb("MSI PRO B760-P WIFI DDR4", 130, 2023, "LGA1700", "DDR4", "ATX", true, "#24262b")
	_mb("MSI PRO B760M-A WIFI", 150, 2023, "LGA1700", "DDR5", "mATX", true, "#2a2c31")
	_mb("Gigabyte Z790 AORUS ELITE AX", 240, 2022, "LGA1700", "DDR5", "ATX", true, "#121317")
	_mb("MSI MAG B860 TOMAHAWK WIFI", 230, 2025, "LGA1851", "DDR5", "ATX", true, "#1d1f24")
	_mb("Gigabyte A620M GAMING X", 110, 2023, "AM5", "DDR5", "mATX", true, "#1c1e23")
	_mb("ASUS TUF GAMING B650-PLUS WIFI", 180, 2022, "AM5", "DDR5", "ATX", true, "#202022")
	_mb("MSI MAG X870 TOMAHAWK", 300, 2024, "AM5", "DDR5", "ATX", true, "#101114")


func _ram(id: String, price: int, year: int, type: String, gb: int, mhz: int, sticks: int, rgb: bool, color: String, old := false) -> void:
	_add(id, "ram", price, year, {"type": type, "gb": gb, "mhz": mhz, "sticks": sticks, "rgb": rgb, "color": color, "old": old})


func _fill_ram() -> void:
	_ram("Kingston ValueRAM 4GB DDR3-1600", 10, 2012, "DDR3", 4, 1600, 1, false, "#1f6b3a")
	_ram("Kingston HyperX Fury 8GB DDR3-1600", 20, 2014, "DDR3", 8, 1600, 2, false, "#c0392b", true)
	_ram("Corsair Vengeance 16GB DDR3-1866", 35, 2013, "DDR3", 16, 1866, 2, false, "#1d1d1f", true)
	_ram("Crucial 8GB DDR4-2400", 25, 2017, "DDR4", 8, 2400, 1, false, "#1f6b3a")
	_ram("Kingston FURY Beast 16GB DDR4-3200", 45, 2021, "DDR4", 16, 3200, 2, false, "#18191c")
	_ram("G.Skill Ripjaws V 32GB DDR4-3600", 80, 2019, "DDR4", 32, 3600, 2, false, "#8b1e1e")
	_ram("Corsair Vengeance RGB Pro 32GB DDR4-3600", 95, 2019, "DDR4", 32, 3600, 2, true, "#1b1c20")
	_ram("Crucial 16GB DDR5-4800", 60, 2022, "DDR5", 16, 4800, 1, false, "#232528")
	_ram("Kingston FURY Beast 32GB DDR5-5600", 110, 2023, "DDR5", 32, 5600, 2, false, "#18191c")
	_ram("G.Skill Trident Z5 RGB 32GB DDR5-6000", 135, 2022, "DDR5", 32, 6000, 2, true, "#c9ced6")


func _psu(id: String, price: int, year: int, watt: int, grade: int, color: String, old := false) -> void:
	_add(id, "psu", price, year, {"watt": watt, "grade": grade, "color": color, "old": old})


func _fill_psu() -> void:
	_psu("AeroCool VX Plus 450W", 28, 2016, 450, 1, "#1a1a1a")
	_psu("Chieftec 500W", 40, 2015, 500, 1, "#333333")
	_psu("Cooler Master MWE 550 Bronze V2", 55, 2021, 550, 2, "#1b1b1b")
	_psu("Corsair CX650", 70, 2020, 650, 2, "#151515")
	_psu("be quiet! Pure Power 12 M 750W", 110, 2023, 750, 3, "#0d0d0d")
	_psu("Seasonic Focus GX-650", 95, 2019, 650, 3, "#1e1e1e")
	_psu("Seasonic Focus GX-850", 130, 2019, 850, 3, "#1e1e1e")
	_psu("Corsair RM850x", 140, 2021, 850, 3, "#222222")


func _cool(id: String, price: int, year: int, kind: String, cap: int, color: String, height: int, sockets: Array, rad := 0, old := false) -> void:
	_add(id, "cool", price, year, {"kind": kind, "cap": cap, "color": color, "height": height, "sockets": sockets, "rad": rad, "old": old})


func _fill_coolers() -> void:
	var intel_all := ["LGA1155", "LGA1150", "LGA1151", "LGA1151 v2", "LGA1200", "LGA1700"]
	var amd_new := ["AM4", "AM5"]
	var modern := ["LGA1155", "LGA1150", "LGA1151", "LGA1151 v2", "LGA1200", "LGA1700", "LGA1851", "AM4", "AM5"]
	_cool("Intel Stock Cooler", 6, 2012, "stock", 75, "#b9bec6", 47, intel_all)
	_cool("AMD Wraith Stealth", 9, 2017, "stock", 75, "#9aa0a8", 54, amd_new)
	_cool("AMD FX Stock Cooler", 6, 2012, "stock", 125, "#8d939b", 65, ["AM3+"], 0, true)
	_cool("DeepCool GAMMAXX 400", 22, 2014, "tower", 130, "#2563eb", 155, modern + ["AM3+"])
	_cool("Cooler Master Hyper 212 EVO", 30, 2012, "tower", 150, "#a7adb5", 159, modern)
	_cool("DeepCool AK400", 35, 2022, "tower", 180, "#d7dbe0", 155, modern)
	_cool("Thermalright Peerless Assassin 120 SE", 38, 2022, "dual", 245, "#9fa6b0", 155, modern)
	_cool("Noctua NH-D15", 110, 2014, "dual", 260, "#b98a5e", 165, modern + ["AM3+"])
	_cool("Arctic Liquid Freezer III 240", 85, 2024, "aio", 260, "#101013", 60, modern, 240)
	_cool("Arctic Liquid Freezer III 360", 105, 2024, "aio", 330, "#101013", 60, modern, 360)


func _sto(id: String, price: int, year: int, kind: String, gb: int, color: String, old := false) -> void:
	_add(id, "sto", price, year, {"kind": kind, "gb": gb, "color": color, "old": old})


func _fill_storage() -> void:
	_sto("WD Blue 500GB", 25, 2014, "hdd", 500, "#2b4c8c")
	_sto("WD Blue 1TB", 40, 2015, "hdd", 1000, "#2b4c8c")
	_sto("Kingston A400 240GB", 22, 2017, "ssd", 240, "#3b3b3f")
	_sto("Samsung 870 EVO 500GB", 50, 2021, "ssd", 500, "#26272b")
	_sto("Kingston NV2 500GB", 35, 2022, "nvme", 500, "#22242a")
	_sto("WD Black SN770 1TB", 70, 2022, "nvme", 1000, "#141416")
	_sto("Samsung 990 PRO 2TB", 170, 2022, "nvme", 2000, "#1b1b1e")
	_sto("Samsung 990 PRO 4TB", 320, 2023, "nvme", 4000, "#1b1b1e")


func _case(id: String, price: int, year: int, color: String, glass: bool, rgb: bool, form: String, max_gpu: int, max_cool: int, rad: int, old := false) -> void:
	_add(id, "case", price, year, {"color": color, "glass": glass, "rgb": rgb, "form": form, "max_gpu": max_gpu, "max_cool": max_cool, "rad": rad, "old": old})


func _fill_cases() -> void:
	_case("OEM Office Tower", 18, 2012, "#cfc6b0", false, false, "mATX", 260, 135, 0, true)
	_case("DeepCool MATREXX 30", 36, 2019, "#161719", true, false, "mATX", 250, 151, 120)
	_case("AeroCool Cylon", 42, 2018, "#111114", true, true, "ATX", 320, 155, 240)
	_case("Cooler Master MasterBox Q300L", 46, 2018, "#101012", true, false, "mATX", 360, 158, 240)
	_case("NZXT H5 Flow", 90, 2022, "#f1f3f5", true, false, "ATX", 365, 165, 280)
	_case("Corsair 4000D Airflow", 95, 2020, "#17181b", true, false, "ATX", 360, 170, 280)
	_case("be quiet! Pure Base 500DX", 105, 2020, "#0f1013", true, true, "ATX", 369, 190, 360)
	_case("Lian Li O11 Dynamic EVO", 170, 2021, "#e9ebee", true, true, "ATX", 420, 167, 360)


## Parts carried over from the first game (full list) and the Celerons and Pentiums a garage starts with.
func _fill_more() -> void:
	# name, price, year, socket, cores, threads, tdp, perf, igpu, old
	for c in [["Intel Celeron G530", 5, 2011, "LGA1155", 2, 2, 65, 12, true, true], ["Intel Pentium G2030", 8, 2013, "LGA1155", 2, 2, 55, 15, true, true],
			["Intel Celeron G1840", 7, 2014, "LGA1150", 2, 2, 53, 14, true, true], ["Intel Pentium G3258", 14, 2014, "LGA1150", 2, 2, 53, 17, true, true],
			["Intel Celeron G3930", 12, 2017, "LGA1151", 2, 2, 51, 17, true, true], ["Intel Pentium G4560", 22, 2017, "LGA1151", 2, 4, 54, 26, true, true],
			["Intel Celeron G5905", 30, 2020, "LGA1200", 2, 2, 58, 22, true, false], ["Intel Pentium Gold G6400", 45, 2020, "LGA1200", 2, 4, 58, 29, true, false],
			["Intel Celeron G6900", 40, 2022, "LGA1700", 2, 2, 46, 30, true, false], ["AMD Athlon 200GE", 20, 2018, "AM4", 2, 4, 35, 22, true, true],
			["AMD Athlon II X4 640", 10, 2010, "AM3+", 4, 4, 95, 17, false, true], ["Intel Core i3-2100", 12, 2011, "LGA1155", 2, 4, 65, 17, true, true],
			["Intel Core i5-2500K", 28, 2011, "LGA1155", 4, 4, 95, 26, true, true], ["Intel Core i7-2600K", 40, 2011, "LGA1155", 4, 8, 95, 31, true, true],
			["Intel Core i7-3770K", 55, 2012, "LGA1155", 4, 8, 77, 34, true, true], ["AMD FX-8350", 35, 2012, "AM3+", 8, 8, 125, 26, false, true],
			["Intel Core i5-6500", 45, 2015, "LGA1151", 4, 4, 65, 33, true, true], ["Intel Core i7-6700K", 90, 2015, "LGA1151", 4, 8, 91, 43, true, true],
			["Intel Core i7-7700K", 110, 2017, "LGA1151", 4, 8, 91, 47, true, true], ["Intel Core i3-8100", 50, 2017, "LGA1151 v2", 4, 4, 65, 34, true, false],
			["Intel Core i5-8400", 75, 2017, "LGA1151 v2", 6, 6, 65, 46, true, false], ["Intel Core i7-8700K", 140, 2017, "LGA1151 v2", 6, 12, 95, 58, true, false],
			["Intel Core i5-9600K", 110, 2018, "LGA1151 v2", 6, 6, 95, 53, true, false], ["Intel Core i9-9900K", 200, 2018, "LGA1151 v2", 8, 16, 95, 68, true, false],
			["Intel Core i5-11400F", 110, 2021, "LGA1200", 6, 12, 65, 62, false, false], ["Intel Core i9-10900K", 280, 2020, "LGA1200", 10, 20, 125, 76, true, false],
			["Intel Core i7-12700K", 250, 2021, "LGA1700", 12, 20, 125, 99, true, false], ["Intel Core i9-13900K", 420, 2022, "LGA1700", 24, 32, 125, 134, true, false],
			["Intel Core i9-14900K", 480, 2023, "LGA1700", 24, 32, 125, 139, true, false], ["Intel Core Ultra 9 285K", 580, 2024, "LGA1851", 24, 24, 125, 139, true, false],
			["AMD Ryzen 5 2600", 65, 2018, "AM4", 6, 12, 65, 45, false, true], ["AMD Ryzen 7 3700X", 140, 2019, "AM4", 8, 16, 65, 66, false, false],
			["AMD Ryzen 9 3900X", 220, 2019, "AM4", 12, 24, 105, 80, false, false], ["AMD Ryzen 5 5600X", 140, 2020, "AM4", 6, 12, 65, 75, false, false],
			["AMD Ryzen 7 5700X3D", 200, 2024, "AM4", 8, 16, 105, 85, false, false], ["AMD Ryzen 9 5950X", 380, 2020, "AM4", 16, 32, 105, 100, false, false],
			["AMD Ryzen 5 7600X", 220, 2022, "AM5", 6, 12, 105, 90, true, false], ["AMD Ryzen 9 7950X", 550, 2022, "AM5", 16, 32, 170, 132, true, false],
			["AMD Ryzen 5 9600X", 250, 2024, "AM5", 6, 12, 65, 98, true, false], ["AMD Ryzen 9 9950X3D", 700, 2025, "AM5", 16, 32, 170, 160, true, false]]:
		_cpu(c[0], c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8], c[9])
	# name, price, year, tdp, perf, vram, length, fans, color, old
	for g in [["NVIDIA GeForce GTX 660", 30, 2012, 140, 22, 2, 240, 2, "#2b2b2e", true], ["NVIDIA GeForce GTX 750 Ti", 35, 2014, 60, 17, 2, 170, 1, "#2b2b2e", true],
			["NVIDIA GeForce GTX 760", 40, 2013, 170, 26, 2, 240, 2, "#222327", true], ["NVIDIA GeForce GTX 960", 55, 2015, 120, 31, 2, 240, 2, "#232428", true],
			["NVIDIA GeForce GTX 970", 75, 2014, 145, 44, 4, 267, 2, "#232428", true], ["AMD Radeon RX 470", 80, 2016, 120, 46, 4, 240, 2, "#331d1f", true],
			["NVIDIA GeForce GTX 1070", 140, 2016, 150, 66, 8, 267, 2, "#28292d", true], ["NVIDIA GeForce GTX 1080", 180, 2016, 180, 80, 8, 267, 2, "#28292d", true],
			["NVIDIA GeForce GTX 1660 Super", 150, 2019, 125, 66, 6, 230, 2, "#2a2d33", true], ["NVIDIA GeForce RTX 2070 Super", 240, 2019, 215, 106, 8, 270, 2, "#2f3237", true],
			["NVIDIA GeForce RTX 2080 Ti", 360, 2018, 250, 132, 11, 270, 2, "#2f3237", true], ["NVIDIA GeForce RTX 3060 Ti", 310, 2020, 200, 120, 8, 240, 2, "#22252b", true],
			["NVIDIA GeForce RTX 3080", 500, 2020, 320, 167, 10, 290, 3, "#1e2025", true], ["NVIDIA GeForce RTX 3090", 720, 2020, 350, 186, 24, 310, 3, "#17181b", true],
			["AMD Radeon RX 6800 XT", 420, 2020, 300, 175, 16, 270, 3, "#231416", true], ["NVIDIA GeForce RTX 4060 Ti", 390, 2023, 160, 130, 8, 240, 2, "#24282e", false],
			["NVIDIA GeForce RTX 4070", 540, 2023, 200, 160, 12, 240, 2, "#24282e", false], ["NVIDIA GeForce RTX 4080", 1000, 2022, 320, 235, 16, 310, 3, "#17181b", true],
			["AMD Radeon RX 7600", 250, 2023, 165, 104, 8, 204, 2, "#2a2024", false], ["AMD Radeon RX 7900 XTX", 880, 2022, 355, 248, 24, 290, 3, "#141012", false],
			["NVIDIA GeForce RTX 5070", 560, 2025, 250, 182, 12, 242, 2, "#2f343c", false], ["NVIDIA GeForce RTX 5070 Ti", 750, 2025, 300, 238, 16, 304, 3, "#23262c", false],
			["NVIDIA GeForce RTX 5090", 2100, 2025, 575, 390, 32, 340, 3, "#101114", false]]:
		_gpu(g[0], g[1], g[2], g[3], g[4], g[5], g[6], g[7], g[8], g[9])
	# name, price, year, socket, ram, form, m2, color, old
	for m in [["ASUS P8H61-M LX", 25, 2011, "LGA1155", "DDR3", "mATX", false, "#1d5c3b", true], ["Gigabyte GA-Z77X-UD3H", 45, 2012, "LGA1155", "DDR3", "ATX", false, "#1d3b5c", true],
			["Gigabyte GA-970A-DS3P", 35, 2012, "AM3+", "DDR3", "ATX", false, "#1d3b5c", true], ["MSI H81M-P33", 30, 2014, "LGA1150", "DDR3", "mATX", false, "#3a2f28", true],
			["ASUS Z97-A", 55, 2014, "LGA1150", "DDR3", "ATX", true, "#2b2f36", true], ["Gigabyte H110M-S2H", 40, 2016, "LGA1151", "DDR4", "mATX", false, "#2b2f36", true],
			["ASUS Z170-A", 65, 2015, "LGA1151", "DDR4", "ATX", true, "#2b2f36", true], ["MSI B360M PRO-VDH", 55, 2018, "LGA1151 v2", "DDR4", "mATX", true, "#26282d", true],
			["ASUS ROG STRIX Z390-E", 110, 2018, "LGA1151 v2", "DDR4", "ATX", true, "#17181c", true], ["MSI B460M-A PRO", 70, 2020, "LGA1200", "DDR4", "mATX", true, "#26282d", false],
			["ASUS TUF Gaming Z590-PLUS", 130, 2021, "LGA1200", "DDR4", "ATX", true, "#1c1d20", false], ["MSI PRO B660M-A DDR4", 110, 2022, "LGA1700", "DDR4", "mATX", true, "#24262b", false],
			["Gigabyte B760M DS3H DDR4", 105, 2023, "LGA1700", "DDR4", "mATX", true, "#202226", false], ["ASUS ROG STRIX Z790-E", 330, 2022, "LGA1700", "DDR5", "ATX", true, "#121317", false],
			["ASUS ROG MAXIMUS Z890 HERO", 600, 2024, "LGA1851", "DDR5", "ATX", true, "#0f1013", false], ["MSI B350 TOMAHAWK", 50, 2017, "AM4", "DDR4", "ATX", true, "#2b1a1a", true],
			["ASUS TUF B450-PLUS", 70, 2018, "AM4", "DDR4", "ATX", true, "#1c1d20", false], ["MSI B550-A PRO", 100, 2020, "AM4", "DDR4", "ATX", true, "#24262b", false],
			["ASUS ROG STRIX X570-E", 220, 2019, "AM4", "DDR4", "ATX", true, "#121317", false], ["Gigabyte B650 AORUS ELITE AX", 190, 2022, "AM5", "DDR5", "ATX", true, "#14161a", false],
			["ASUS ROG CROSSHAIR X870E HERO", 630, 2024, "AM5", "DDR5", "ATX", true, "#0f1013", false]]:
		_mb(m[0], m[1], m[2], m[3], m[4], m[5], m[6], m[7], m[8])
	# name, price, year, type, gb, mhz, sticks, rgb, color, old
	for r in [["Samsung 2GB DDR3-1333", 3, 2010, "DDR3", 2, 1333, 1, false, "#1f6b3a", true], ["Kingston 4GB DDR3-1333", 6, 2012, "DDR3", 4, 1333, 1, false, "#1f6b3a", true],
			["Corsair Vengeance 8GB DDR3-1600", 15, 2012, "DDR3", 8, 1600, 2, false, "#1d1d1f", true], ["Kingston HyperX 16GB DDR3-1866", 28, 2013, "DDR3", 16, 1866, 2, false, "#2566d6", true],
			["Crucial 8GB DDR4-2666", 14, 2018, "DDR4", 8, 2666, 1, false, "#1f6b3a", false], ["Kingston HyperX Fury 8GB DDR4-2400", 18, 2016, "DDR4", 8, 2400, 1, false, "#18191c", true],
			["Corsair Vengeance LPX 16GB DDR4-3200", 35, 2019, "DDR4", 16, 3200, 2, false, "#141416", false], ["G.Skill Trident Z RGB 32GB DDR4-3600", 70, 2018, "DDR4", 32, 3600, 2, true, "#2a2c31", false],
			["Kingston Fury Renegade 32GB DDR4-3600", 80, 2021, "DDR4", 32, 3600, 2, true, "#141416", false], ["Kingston Fury Beast 16GB DDR5-5200", 55, 2022, "DDR5", 16, 5200, 2, false, "#18191c", false],
			["Corsair Vengeance 32GB DDR5-6000", 95, 2023, "DDR5", 32, 6000, 2, false, "#141416", false], ["TeamGroup T-Force Delta RGB 32GB DDR5-6400", 125, 2023, "DDR5", 32, 6400, 2, true, "#e9ecf3", false],
			["Corsair Dominator Titanium 64GB DDR5-6600", 260, 2024, "DDR5", 64, 6600, 2, true, "#c9ced6", false]]:
		_ram(r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9])
	# name, price, year, watt, grade, old
	for u in [["Noname 400W", 12, 2010, 400, 1, true], ["DeepCool PK550D", 45, 2021, 550, 2, false], ["be quiet! System Power 10 650W", 65, 2023, 650, 2, false],
			["Cooler Master MWE 750 Gold", 80, 2021, 750, 2, false], ["Corsair RM750e", 95, 2023, 750, 3, false], ["MSI MPG A1000G", 170, 2022, 1000, 3, false],
			["be quiet! Dark Power 13 1000W", 240, 2022, 1000, 3, false], ["Corsair HX1200i", 260, 2022, 1200, 3, false], ["ASUS ROG Thor 1600W", 450, 2023, 1600, 3, false]]:
		_psu(u[0], u[1], u[2], u[3], u[4], "#141416", u[5])
	var modern := ["LGA1155", "LGA1150", "LGA1151", "LGA1151 v2", "LGA1200", "LGA1700", "LGA1851", "AM4", "AM5"]
	# name, price, year, kind, cap, color, height, rad
	for k in [["be quiet! Pure Rock 2", 40, 2019, "tower", 150, "#1a1a1a", 155, 0], ["Arctic Freezer 36", 35, 2024, "tower", 170, "#1f1f22", 159, 0],
			["Noctua NH-U12S", 70, 2013, "tower", 175, "#9c7a5a", 158, 0], ["DeepCool AK620", 60, 2021, "dual", 210, "#1a1a1c", 160, 0],
			["Corsair iCUE H150i Elite", 190, 2021, "aio", 285, "#1a1a1c", 60, 360], ["Lian Li Galahad II 360", 150, 2023, "aio", 285, "#ebebf0", 60, 360],
			["NZXT Kraken Elite 360", 260, 2023, "aio", 290, "#e6e6eb", 60, 360]]:
		_cool(k[0], k[1], k[2], k[3], k[4], k[5], k[6], modern, k[7])
	# name, price, year, kind, gb, old
	for d in [["Hitachi 160GB", 5, 2009, "hdd", 160, true], ["Seagate Barracuda 500GB", 12, 2012, "hdd", 500, true], ["Seagate IronWolf 4TB", 95, 2018, "hdd", 4000, false],
			["Crucial MX500 500GB", 35, 2018, "ssd", 500, false], ["Samsung 870 EVO 1TB", 65, 2021, "ssd", 1000, false], ["Crucial P3 1TB", 50, 2022, "nvme", 1000, false],
			["Samsung 980 1TB", 65, 2021, "nvme", 1000, false], ["WD Black SN850X 2TB", 140, 2023, "nvme", 2000, false]]:
		_sto(d[0], d[1], d[2], d[3], d[4], "#22242a", d[5])
	# name, price, year, color, glass, rgb, form, max_gpu, max_cool, rad, old
	for x in [["Office ATX Case", 8, 2008, "#bfbdb3", false, false, "ATX", 280, 150, 0, true], ["Zalman S3", 35, 2015, "#1f1f22", false, false, "ATX", 330, 162, 240, false],
			["DeepCool MATREXX 40", 40, 2019, "#1a1a1c", true, false, "mATX", 320, 165, 240, false], ["NZXT H510", 70, 2019, "#f2f2f5", true, false, "ATX", 369, 165, 280, false],
			["Lian Li Lancool 216", 95, 2022, "#1f1f22", true, true, "ATX", 392, 180, 360, false], ["HYTE Y70", 230, 2023, "#d9d9e6", true, true, "ATX", 422, 170, 360, false],
			["Jonsbo D41 Mesh Pink", 70, 2023, "#f59ec2", true, false, "ATX", 400, 168, 360, false], ["Montech AIR 903 MAX", 80, 2023, "#1a1a1c", true, true, "ATX", 400, 180, 360, false],
			["Fractal Design North", 140, 2023, "#2a3330", true, false, "ATX", 355, 170, 360, false], ["Corsair 2500X", 150, 2024, "#f0f0f5", true, true, "mATX", 400, 170, 360, false],
			["NZXT H9 Flow", 165, 2023, "#1a1a1c", true, true, "ATX", 435, 165, 360, false], ["be quiet! Dark Base 701", 190, 2022, "#121214", true, true, "ATX", 430, 190, 420, false],
			["Cooler Master HAF 700", 280, 2022, "#52555c", true, true, "ATX", 490, 166, 420, false]]:
		_case(x[0], x[1], x[2], x[3], x[4], x[5], x[6], x[7], x[8], x[9], x[10])


func get_part(id: String) -> Dictionary:
	return parts.get(id, {})


func ids(cat: String) -> Array:
	return parts.keys().filter(func(i): return parts[i].cat == cat)


## Parts the computer shop sells new (older generations are used-market only).
func shop_ids(cat := "") -> Array:
	return parts.keys().filter(func(i): return (cat == "" or parts[i].cat == cat) and not parts[i].old)


func short_name(id: String) -> String:
	return id.replace("NVIDIA GeForce ", "").replace("AMD Radeon ", "").replace("Intel Core ", "").replace("AMD Ryzen", "Ryzen").replace("AMD FX", "FX")


## One compact spec line, e.g. "AM4 · 6/12 · 65W".
func spec(id: String) -> String:
	var p: Dictionary = parts.get(id, {})
	if p.is_empty():
		return ""
	match str(p.cat):
		"cpu":
			return "%s · %d/%d · %dW" % [p.socket, p.cores, p.threads, p.tdp]
		"gpu":
			return "%dGB · %dW · %dmm" % [p.vram, p.tdp, p.length]
		"mb":
			return "%s · %s · %s" % [p.socket, p.ram, p.form]
		"ram":
			return "%s · %dGB ×%d · %d" % [p.type, p.gb, p.sticks, p.mhz]
		"psu":
			return "%dW" % p.watt
		"cool":
			return "%s · %dW" % [tr("KIND_" + str(p.kind).to_upper()), p.cap]
		"sto":
			var cap_text: String = "%dTB" % int(p.gb / 1000.0) if int(p.gb) >= 1000 else "%dGB" % p.gb
			return "%s · %s" % [str(p.kind).to_upper(), cap_text]
		"case":
			return "%s · %d/%d mm" % [p.form, p.max_gpu, p.max_cool]
	return ""


## File-safe name of a part: lower case, runs of other characters become one "_".
func slug(id: String) -> String:
	var out := ""
	for ch in id.to_lower():
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			out += ch
		elif out != "" and not out.ends_with("_"):
			out += "_"
	return out.trim_suffix("_")


## The model to show for a part: its own res://models/parts/<slug>.glb if there is one, else the choice of
## scripts/part_models.gd by the part's attributes. Check ResourceLoader.exists() before loading.
func model_path(id: String) -> String:
	return _asset(id, "res://models/parts/%s.glb" % slug(id), "path")


## Same for the icon picture: res://art/thumbs/<slug>.png or PartModels.thumb(id).
func thumb_path(id: String) -> String:
	return _asset(id, "res://art/thumbs/%s.png" % slug(id), "thumb")


func _asset(id: String, own: String, method: String) -> String:
	if ResourceLoader.exists(own) or not ResourceLoader.exists("res://scripts/part_models.gd"):
		return own
	var picker: Script = load("res://scripts/part_models.gd")
	var found := str(picker.call(method, id))
	return found if found != "" else own


func tool_info(id: String) -> Dictionary:
	for t in TOOLS:
		if t.id == id:
			return t
	return {}
