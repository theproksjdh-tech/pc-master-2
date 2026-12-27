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

## Workshop levels (Game.home). rent is paid every night.
const ROOMS := [
	{"name": "ROOM_0", "desc": "ROOM_0_D", "price": 0, "lvl": 1, "orders": 2, "offers": 3, "rent": 0, "icon": "bed"},
	{"name": "ROOM_1", "desc": "ROOM_1_D", "price": 350, "lvl": 2, "orders": 3, "offers": 4, "rent": 4, "icon": "warehouse"},
	{"name": "ROOM_2", "desc": "ROOM_2_D", "price": 1000, "lvl": 4, "orders": 4, "offers": 4, "rent": 10, "icon": "wrench"},
	{"name": "ROOM_3", "desc": "ROOM_3_D", "price": 2400, "lvl": 6, "orders": 5, "offers": 5, "rent": 20, "icon": "store"},
	{"name": "ROOM_4", "desc": "ROOM_4_D", "price": 5500, "lvl": 8, "orders": 6, "offers": 6, "rent": 35, "icon": "building-2"},
]

const CITIES := {"c1": {"name": "CITY_C1", "lvl": 1}, "c2": {"name": "CITY_C2", "lvl": 5}, "c3": {"name": "CITY_C3", "lvl": 7}}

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
