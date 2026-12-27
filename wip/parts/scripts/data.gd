extends Node
## Lab stub of the game's Data autoload: the same constant and function names, a small set of parts.
## FAULTS and the repair tables are copied from the main game so new content stays compatible.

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


func _init() -> void:
	_add("NVIDIA GeForce RTX 3070", "gpu", 390, {"tdp": 220, "perf": 133})
	_add("NVIDIA GeForce RTX 2060", "gpu", 190, {"tdp": 160, "perf": 88})
	_add("AMD Radeon RX 6700 XT", "gpu", 310, {"tdp": 230, "perf": 122})
	_add("NVIDIA GeForce GTX 1060 6GB", "gpu", 100, {"tdp": 120, "perf": 52})
	_add("Seasonic Focus GX-850", "psu", 130, {"watt": 850})
	_add("Chieftec 500W", "psu", 40, {"watt": 500})
	_add("MSI MAG X870 TOMAHAWK", "mb", 300, {"socket": "AM5"})
	_add("ASUS PRIME B450M-A", "mb", 70, {"socket": "AM4"})
	_add("AMD Ryzen 5 3600", "cpu", 90, {"socket": "AM4", "tdp": 65})
	_add("Intel Core i5-12400F", "cpu", 120, {"socket": "LGA1700", "tdp": 65})
	_add("AMD Ryzen 7 9800X3D", "cpu", 480, {"socket": "AM5", "tdp": 120})
	_add("G.Skill Trident Z5 RGB 32GB DDR5-6000", "ram", 120, {"gb": 32})
	_add("Intel Stock Cooler", "cool", 5, {"kind": "stock"})
	_add("DeepCool GAMMAXX 400", "cool", 22, {"kind": "tower"})
	_add("Noctua NH-D15", "cool", 110, {"kind": "dual"})
	_add("Arctic Liquid Freezer III 360", "cool", 100, {"kind": "aio"})
	_add("WD Blue 1TB", "sto", 40, {"kind": "hdd", "gb": 1000})
	_add("Samsung 990 PRO 4TB", "sto", 320, {"kind": "nvme", "gb": 4000})


func _add(id: String, cat: String, price: int, extra := {}) -> void:
	var p := {"id": id, "cat": cat, "price": price, "brand": id.split(" ")[0], "year": 2022}
	p.merge(extra)
	parts[id] = p


func get_part(id: String) -> Dictionary:
	return parts.get(id, {})


func ids(cat: String) -> Array:
	return parts.keys().filter(func(i): return parts[i].cat == cat)


func short_name(id: String) -> String:
	return id.replace("NVIDIA GeForce ", "").replace("AMD Radeon ", "").replace("Intel Core ", "").replace("AMD Ryzen", "Ryzen")


func spec(id: String) -> String:
	var p: Dictionary = parts.get(id, {})
	return str(p.get("socket", p.get("kind", p.get("watt", ""))))
