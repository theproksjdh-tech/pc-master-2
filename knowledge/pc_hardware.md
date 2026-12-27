# PC Master technician's manual (pc_hardware.md)

Training reference for agents who design repair mechanics, client cases, faults, handbook articles and balance.
It explains how a PC works, how it fails, how a real technician proves what is wrong and how it is fixed.
Written by the `pc-expert` agent. Facts were checked in December 2026 (sources at the end).

## How to read this
- **[vendor]** = the detail differs between manufacturers, models or board revisions. In game text, keep it
  generic ("check the board manual"), never promise one exact behaviour.
- **[check]** = a rule of thumb or a value that should be re-verified before it is shown to the player as exact.
- Temperatures and voltages are typical ranges, not promises. A real technician reads the datasheet.
- Player-facing text must never teach something dangerous. When a real procedure is dangerous (PSU internals,
  lithium batteries, BGA work), the game should show the safety step as part of the fun.
- Game ids in `code` refer to `lab/scripts/data.gd` (FAULTS, tools, repair methods).

## Contents
1. How a computer works
2. Components: what they do, how they fail, how to check
3. Compatibility rules
4. Diagnosis: method and symptom trees
5. Step-by-step maintenance and repair procedures
6. Tools and how to use them
7. Safety
8. Common myths
9. Turning reality into game mechanics (fault map, numbers, mistakes, ideas)
10. Glossary (RU/EN) and sources

---

# 1. How a computer works

## 1.1 The big picture
A PC is a set of parts that talk to each other over fixed "roads", all fed by one power supply.

| Part | Job | Talks mostly over |
|---|---|---|
| CPU (processor) | runs the program instructions | memory channels, PCIe, chipset link |
| RAM | fast working memory, empties at power-off | memory channels (direct to CPU) |
| Motherboard | connects everything, regulates power, holds firmware | all of the below |
| Chipset (PCH) | extra lanes: USB, SATA, more PCIe, network, audio | link to CPU |
| GPU (graphics card) | draws frames, video, parallel maths | PCIe x16 to CPU; HDMI/DisplayPort out |
| Storage (HDD/SSD) | keeps data without power | SATA or PCIe (NVMe) |
| PSU | turns mains AC into DC rails 12 V, 5 V, 3.3 V, 5 V standby | cables |
| Cooling | moves heat from chips to the air | heatsinks, heatpipes, water, fans |

## 1.2 Power-on sequence (useful for diagnosis: find the step where it stops)
1. **Standby.** As soon as the PSU is switched on at the wall, the +5 V standby rail (5VSB) is alive. Some board
   LEDs may glow. USB may stay powered [vendor / BIOS setting].
2. **Power button.** The button only shorts two pins on the front-panel header. The board then pulls the PSU's
   PS_ON# line (pin 16, usually green wire) low to ground.
3. **PSU starts.** Main rails ramp up; after they are stable the PSU raises PWR_OK ("Power Good", pin 8,
   usually grey), typically 100-500 ms later [check]. Without PWR_OK the board holds the CPU in reset.
4. **Board voltage regulators (VRM)** create the CPU and RAM voltages.
5. **CPU leaves reset** and runs the firmware (UEFI, still called "BIOS") from a small SPI flash chip.
6. **POST** (power-on self test): initialise CPU, **train the memory** (finds stable timings), find a graphics
   adapter, initialise devices. DDR5 boards, especially AM5, can sit with a black screen for one to several
   minutes on the first boot, after a BIOS update or CMOS reset [vendor]. That is not a fault.
7. **Boot device.** The firmware loads the boot loader from the drive; then the operating system starts.

Where it stops: nothing at all (1-3: PSU, button, cables, board) -> fans spin but no POST (4-6: CPU power, CPU,
RAM, GPU, board) -> POST ok but no OS (7: drive, boot order, OS) -> OS runs but unstable (heat, RAM, PSU,
drivers, drive).

## 1.3 Data paths worth knowing
- RAM and the main GPU slot are wired **directly to the CPU**. That is why RAM faults or a badly seated GPU
  can stop POST completely.
- The chipset shares one link to the CPU. Devices behind it (SATA, many USB ports, some M.2 slots) share that
  bandwidth [vendor].
- PCIe is backward and forward compatible: a newer card works in an older slot and vice versa; speed follows the
  older side and the number of wired lanes (x16 slot may be wired x4 or x8).

---

# 2. Components

## 2.1 CPU (processor)
**What is inside.** One or more silicon dies with cores, caches and controllers (memory, PCIe), on a small green
substrate. Desktop chips usually have a metal lid (IHS, integrated heat spreader); laptop and many GPU chips are
bare die.

**Two ways of connecting to the board**
- **LGA** (pads on the chip, pins in the socket): all Intel desktop sockets since LGA775 and AMD AM5 (LGA1718).
  Bent pins = damaged motherboard.
- **PGA** (pins on the chip): AMD AM4 and older AMD desktop. Bent pins = damaged CPU (often fixable).

**Numbers a technician uses**
- TDP / "base power" is a design figure, not a hard limit of real draw. Boosting desktop CPUs can draw far more
  than the box number [vendor].
- Maximum temperature (Tjmax): roughly 89-95 C on AMD desktop Ryzen (model dependent), 100 C on many Intel Core
  chips, 105 C on Core Ultra 200S. At Tjmax the chip **throttles** (lowers clocks); much hotter and the system
  shuts down to protect itself. Modern CPUs running near their limit under heavy load is often normal behaviour
  [vendor]; idle high temperature is not.
- Idle is often 30-50 C, heavy load 60-90 C, depending on cooler, case and room.

**Integrated graphics.** Intel "F" models have no iGPU. Most AMD Ryzen desktop chips before the 7000 series have
none unless the name ends in "G"; Ryzen 7000/9000 desktop have a basic iGPU except "F" models [vendor]. Check
before telling a client "plug the monitor into the motherboard to test".

**How it fails.** Real CPU failures are rare compared with everything around them. Causes: bent pins (AM4),
damaged socket (LGA), overvoltage/bad firmware settings, cooling disasters, physical damage, a surge through a
failed PSU. Known real case: many Intel 13th/14th generation desktop chips degraded because of too-high voltage
requests ("Vmin shift"), showing as crashes; BIOS updates with microcode 0x129/0x12B and later prevent further
damage, already damaged chips need replacement under warranty. Lesson for game: a BIOS update can prevent
damage but cannot repair a damaged chip.

**Checks.** No POST + CPU debug LED: reseat the cooler and CPU, inspect socket/pins, check the CPU 4+4 pin power
plug, update BIOS for the CPU (flashback without CPU if the board supports it). Last step: known-good CPU.

**Game ids:** `cpu_pins` (nopost, fix `pins`), `cpu_dead` (nopost, `replace`), `hot_cpu` symptoms come from
`cool_fan` / `cool_pump`.

## 2.2 Motherboard
**Main pieces**
- **CPU socket**, **VRM** (voltage regulator: MOSFETs/power stages, chokes, capacitors around the socket),
  **chipset** with its heatsink, **RAM slots**, **PCIe slots**, **M.2 and SATA**, **SPI flash** with the firmware,
  **CMOS battery** (CR2032, 3 V), **headers** (front panel, fans, USB, audio, RGB), power inputs (24-pin ATX,
  4+4 or 8-pin EPS for the CPU).
- Form factors: ATX 305x244 mm, Micro-ATX 244x244 mm, Mini-ITX 170x170 mm (E-ATX is bigger) [check for odd sizes].
- **Standoffs** are the brass spacers between board and case. A missing or an extra standoff can short the back
  of the board: classic "new build does not turn on".

**BIOS / UEFI.** Firmware settings (boot order, RAM profile, fan curves, virtualization). Settings and the clock
survive power-off thanks to the CMOS battery (newer boards keep settings in flash; the battery still keeps the
clock) [vendor]. **CMOS reset** = clear settings with the jumper/button or by unplugging and removing the battery
for a few minutes. **BIOS update** rewrites the flash: a power cut can brick the board; many boards can recover
with USB flashback / "Q-Flash Plus"-type buttons, even with no CPU [vendor].

**How it fails**
| Fault | Signs | Game id |
|---|---|---|
| swollen/leaking capacitors (older or cheap boards) | crashes, no POST, visible bulged tops | `mb_caps` |
| corrupted firmware or bad settings | no POST after update/overclock | `mb_bios` |
| dead CMOS battery | wrong clock/date, "CMOS checksum error", settings lost after unplugging | `mb_battery` |
| bent socket pins (LGA) | no POST, missing RAM channel or PCIe lanes, random errors | `mb_pins` |
| burnt VRM / shorted component | burnt smell, scorch, instant shutdown or no power | `mb_dead`, `burnt` |
| broken slot/port, cracked trace | one device dead | |

**Checks.** Look first (bulges, burns, corrosion, bent pins, foreign metal, loose screws under the board). Debug
LEDs or two-digit code display [vendor]. Minimal boot outside the case on a non-conductive surface. Multimeter:
look for shorts on the power inputs with everything unplugged (values depend on the board).

**Note for design.** The game fixes `mb_bios` with a CMOS reset. In reality a corrupted firmware image needs a
re-flash (flashback or programmer); a CMOS reset only cures wrong settings. A new "flash" case can use the
`programmer` tool.

## 2.3 RAM (system memory)
**Types (not interchangeable):** DDR3 240-pin, DDR4 288-pin, DDR5 288-pin desktop DIMMs (the notch is in a
different place); laptop SO-DIMMs: DDR3 204, DDR4 260, DDR5 262 pins. Typical voltages: DDR3 1.5 V (DDR3L
1.35 V), DDR4 1.2 V, DDR5 1.1 V. The board supports only one generation.

**Speed.** Without a profile RAM runs at a safe JEDEC speed. The advertised speed needs **XMP** (Intel) or
**EXPO** (AMD) enabled in BIOS - technically an overclock, so a too-aggressive profile can cause instability.

**Slots.** Two sticks go into the slots the manual marks, on most 4-slot boards the 2nd and 4th from the CPU
(A2 + B2), to run in dual channel. Mixing different kits often works but is not guaranteed.

**How it fails.** Poor contact or oxidised contacts, a bad chip, incompatibility, unstable XMP/EXPO settings.
Signs: beeps, DRAM debug LED, boot loops, random blue screens (MEMORY_MANAGEMENT and others), corrupted files,
less memory shown than installed.

**Checks.** Reseat; test one stick at a time, then slot by slot; disable XMP/EXPO; run a memory test (MemTest86
from a USB stick, or Windows Memory Diagnostic for a quick pass). Several full passes are needed to trust a
result; one error = real problem.

**Contact cleaning.** Isopropyl alcohol and a lint-free swab is the safe way. A soft eraser is a common field
trick but it can wear the gold plating and leaves crumbs; if the game uses an eraser gesture, say "gently".

**Game ids:** `ram_contacts` (beeps, `contacts`), `ram_dead` (beeps, `replace`).

## 2.4 GPU (video card)
**Parts.** GPU chip (die, often bare under the cooler), **VRAM** chips around it (GDDR6/6X/7), **VRM** (power
stages, chokes, capacitors), a small **firmware chip** (VBIOS), display outputs, PCIe edge connector, cooler
with heatpipes/vapor chamber, fans, backplate. **Thermal paste** covers the die, **thermal pads** bridge VRAM and
VRM to the cooler.

**Power.** Up to 75 W from the x16 slot; 6-pin +75 W; 8-pin +150 W; 12VHPWR / 12V-2x6 16-pin up to 600 W. Cards
draw short spikes far above their average, which can trip an undersized or old PSU.

**Temperatures (typical, [vendor]).** Core 60-85 C under load; "hotspot"/junction runs higher than core; AMD
junction is within spec up to 110 C; GDDR6X memory throttles around 110 C. A hotspot far above the core (tens of
degrees) often means poor contact or old paste. Many cards **stop their fans at idle** (zero-RPM mode): silent
fans at the desktop are not a fault.

**How it fails**
| Fault | Signs | Game id |
|---|---|---|
| dried paste / squashed pads | high temps, loud fans, throttling, shutdowns under load | `gpu_paste` |
| fan bearing worn, fluff on hub | rattle, fan stuck or slow, overheating | `gpu_fan` |
| VRAM chip or its joints faulty | coloured blocks, stripes, checkerboard, crashes; often visible already in BIOS | `gpu_vram` |
| 16-pin not fully seated -> melting | burnt smell, melted plastic, black screen | `gpu_conn` |
| wrong/corrupted VBIOS | no picture, not recognised | `gpu_bios` |
| dead GPU core / shorted VRM | no picture, PC won't start (short), fans only | `gpu_dead`, `burnt` |

**Checks.** Try another cable/output/monitor; test the card in another PC, or the PC with another card/iGPU;
read temperatures and clocks under load (stress test/benchmark); look for artifacts before the driver loads
(hardware) versus only in one game (software/driver); remove drivers cleanly and reinstall; inspect the power
connector for discoloration.

**Real repair vs game.** A "reflow" may revive cracked joints for a while, baking the card in a kitchen oven is a
temporary and toxic hack. A faulty VRAM chip is normally replaced (and the new one placed/reballed), reflow alone
is usually not a lasting fix. The game's `bga` action is a fair simplification if it shows "replace chip" feeling.
A core swap needs a matching donor chip and professional BGA equipment, some chips are tied to firmware [vendor].

## 2.5 Storage
### Hard disk (HDD)
Spinning platters (5400/7200 rpm typical), heads flying a few nanometres above them on air or helium. Never open
a drive outside a clean room: one dust speck can crash the head. Signs of failure: **clicking, ticking or
scraping** (mechanical: stop powering it), buzzing without spin-up (stuck motor or heads stuck), very slow reads,
freezes when opening some files, SMART warnings.

### SSD (SATA 2.5", M.2 SATA, M.2 NVMe, PCIe cards)
NAND flash + controller (+ often a DRAM cache or a host memory buffer). No moving parts, far faster; fails more
suddenly (controller or firmware death, "disk vanished from BIOS"), or turns read-only when worn out. NAND wears
with writes; unpowered drives slowly lose charge, especially worn drives stored hot - do not use an SSD as a
cold archive [check].

**TRIM.** When a file is deleted the OS tells the SSD which blocks are free; the drive soon stops returning the
old data. So "undelete" usually fails on a modern SSD. Stop using the drive immediately anyway.

**Encryption.** Windows 11 (24H2) enables device encryption on many fresh installs when a Microsoft account is
used; the recovery key is stored in that account. Without the key the data is effectively gone, even if the drive
is healthy. Always ask the client about it.

### M.2 / interfaces
M.2 is only a shape. Inside it can be **SATA** (slow, ~550 MB/s) or **NVMe over PCIe** (several GB/s). Keys:
B-key, M-key, B+M. A card can fit physically and still not work if the slot does not support its protocol
[vendor]. 2280 = 22 mm wide, 80 mm long, the most common size. Some M.2 slots disable a SATA port [vendor].

### SMART (the drive's health report)
| Attribute | Meaning |
|---|---|
| 05 Reallocated sectors | bad sectors already replaced by spares |
| C5 (197) Current pending | unstable sectors waiting to be replaced - warning sign |
| C6 (198) Uncorrectable | data that could not be read - serious |
| C7 (199) CRC errors | transfer errors: usually cable/connector, not the disk |
| NVMe "Percentage used" | share of rated write endurance consumed (can exceed 100%) |
| NVMe "Available spare" / "Media errors" | spare blocks left / unrecovered errors |

A "good" SMART does not guarantee health; a bad one means back up now. Tools: CrystalDiskInfo, smartmontools.

**Game ids:** `sto_bad` (slow, `replace`), `sto_dead` (noboot, `replace`).

## 2.6 PSU (power supply)
**Stages inside, mains to output:** fuse and surge parts (MOV), EMI filter, bridge rectifier, **PFC boost
converter**, **large bulk capacitor(s)**, switching transistors, transformer, secondary rectifiers, filter
capacitors, DC-DC modules for 5 V and 3.3 V, control/supervisor chip.

**Dangerous voltage.** With active PFC (most modern units) the bulk capacitor is charged to about **380-400 V DC**;
without it, about 325 V on 230 V mains. It can stay charged after unplugging. Primary heatsinks can be live.
This is why opening PSUs is for trained people only. (The game's "325 V" is a fair simplification.)

**Rails and limits (ATX).** +12 V (CPU, GPU - the main load), +5 V, +3.3 V, -12 V (rarely used), +5VSB.
Tolerance about +/-5% for +12/+5/+3.3 V (newer ATX 3.x allows about -7% on 12 V and -8% on the PCIe/16-pin path
during load [check]); -12 V +/-10%.

**24-pin landmarks:** pin 8 PWR_OK (grey), pin 9 +5VSB (purple), pin 16 PS_ON# (green), black = ground.
Modular cables are often all black: count pins from the latch.

**Protections:** OCP (over-current), OVP/UVP (over/under-voltage), SCP (short), OPP (over-power), OTP
(over-temperature). A PSU that clicks and stops is often protecting itself from a short.

**Quality marks.** 80 PLUS (Bronze, Gold, Platinum, Titanium) measures efficiency at set loads (20/50/100%, and
10% for Titanium), not reliability or ripple. ATX 3.x units are designed to ride through GPU power spikes (the
spec requires short excursions up to 200% of rating for units above 450 W with the 16-pin connector).

**Cables: the most expensive mistake.** Modular PSU cables are **not interchangeable** between brands or even
models - same plug, different pinout: it can destroy drives, board and GPU instantly. CPU (EPS 8/4+4) and PCIe
(6+2) plugs look alike but are wired differently: never force one into the other.

**How it fails:** blown fuse (usually something behind it shorted), dried or bulged capacitors (reboots under
load, ripple), shorted MOSFET/rectifier (instant trip, smell), seized fan (overheating, shutdown), surge damage.
Coil whine under load is noise, not by itself a fault [vendor].

**Game ids:** `psu_fuse`, `psu_caps`, `psu_short`, `psu_fan`, `psu_dead`; `burnt` when a bad PSU takes parts with
it. Design note: a blown fuse alone should not be a "solder and done" fix in advanced cases - check for the short
first, otherwise the new fuse blows with a bang (great mistake feedback).

## 2.7 Cooling and thermal interface
**Air.** Heatsink base on the chip, heatpipes (sealed pipes with a little fluid that evaporates at the hot end)
carry heat into fins; a fan blows through. **AIO liquid** = factory-sealed loop: block+pump, hoses, radiator,
fans. **Custom loop** = user-assembled blocks, pump, reservoir, radiator, tubing, fittings.

**Fan types/bearings:** sleeve (cheap, quieter at first, dislikes heat and horizontal mounting [check]), ball
(long life, a bit louder), fluid-dynamic (quiet, long life). 3-pin = voltage controlled, 4-pin = PWM.

**Thermal paste** fills microscopic air gaps between two flat metal surfaces. It is not glue and more is not
better. Liquid metal (gallium alloys) conducts electricity and **eats aluminium**; use only where the maker did,
on copper/nickel. **Thermal pads** bridge bigger gaps (VRAM, VRM, SSD) and must match the **original
thickness** (commonly 0.5 to 3 mm): too thick and the cooler does not touch the die, too thin and the pad does
not touch the chip.

**How cooling fails:** dust mat in fins, dead fan, paste dried out or pumped out, plastic film left on a new
cooler, loose mounting, AIO pump dead or air-bound, blocked loop, case with no airflow.

**Game ids:** `cool_fan`, `cool_pump` (hot_cpu).

## 2.8 Case and airflow
Cool air should come in front/bottom/side and leave back/top. More intake than exhaust ("positive pressure")
keeps less dust inside, because filtered intakes push air out through gaps. Cables tucked away help a little and
make service much easier. A PC on a thick carpet or inside a closed cabinet suffocates.

## 2.9 Monitor, cables, peripherals
- With a graphics card installed, the monitor goes into the **card**, not the motherboard (the onboard outputs
  may be disabled, or the game runs on the weak iGPU).
- Check the monitor's **input source**; try another cable. HDMI/DisplayPort cables do fail.
- A faulty USB device or a bent pin in a USB port can stop a boot or cause shutdowns - unplug everything except
  keyboard when diagnosing.

## 2.10 Laptops: same parts, tighter rules
- CPU and GPU are almost always soldered; RAM and SSD are soldered in many thin models [vendor].
- One cooling system (heatpipes + one or two fans) often serves CPU and GPU together.
- The battery keeps the board **powered even when "off"**: disconnect it (or use the BIOS "disable built-in
  battery"/service mode where available [vendor]) before touching anything.
- Screws differ in length; ribbon cables use tiny latches; plastic clips break if pried carelessly.
- Charging goes through the board: a dead charger, a damaged DC jack or USB-C port, a charging chip or the
  battery can each cause "does not charge".

---

# 3. Compatibility rules

## 3.1 CPU, socket, chipset, BIOS
The socket must match physically **and** the board's firmware must know the CPU.

| Socket | Type | CPUs | RAM | Notes |
|---|---|---|---|---|
| AM4 | PGA | Ryzen 1000-5000 (desktop) | DDR4 | support depends on chipset + BIOS [vendor] |
| AM5 (LGA1718) | LGA | Ryzen 7000 / 8000 / 9000 | DDR5 only | new CPUs may need a BIOS update |
| LGA1151 | LGA | Intel 6th-9th gen | DDR3/4 [vendor] | 8th/9th gen need 300-series boards |
| LGA1200 | LGA | Intel 10th-11th gen | DDR4 | |
| LGA1700 | LGA | Intel 12th-14th gen | DDR4 **or** DDR5, set by board | |
| LGA1851 | LGA | Core Ultra 200S | DDR5 | |
| LGA1954 | LGA | announced next Intel desktop (Nova Lake), expected 2027 | | [check] |

- "Same socket" does not mean "works": check the board's CPU support list.
- Chipset sets features (overclocking, number of ports/lanes), not only support.
- A board may need a BIOS update before a newer CPU; with USB flashback this can be done without a CPU [vendor].

## 3.2 RAM
- Generation fixed by the board; DDR4 and DDR5 are not interchangeable.
- Desktop DIMM vs laptop SO-DIMM are different sizes.
- Capacity per slot and total has a board limit; speed depends on CPU + board + profile.
- Matched kits are safest; four sticks often cannot reach as high a speed as two [vendor].

## 3.3 Physical fit
- **Case size vs board:** ATX case takes ATX/mATX/ITX; an ITX case takes only ITX.
- **GPU length and thickness** (2-4 slots) vs case clearance, front radiator, cables.
- **CPU cooler height** vs case side panel; tall tower coolers can also block the first RAM slot (tall RAM).
- **Radiator size** (120/140/240/280/360 mm) vs case mounts and fan thickness.
- PSU form factor: ATX vs SFX (small cases).

## 3.4 Power
- Budget: CPU real draw + GPU board power + about 50-100 W for the rest, then 20-40% headroom; follow the GPU
  maker's recommended PSU wattage.
- Needed plugs: 24-pin, CPU EPS (4+4 or 8, some boards two), enough PCIe 6+2 or a 16-pin for the GPU, SATA
  power for drives/fans/controllers.
- 16-pin (12VHPWR / 12V-2x6): push until it clicks and no gap remains; do not bend the cable sharply right at the
  plug [vendor, often ~35 mm straight]; re-check after moving the PC. The newer 12V-2x6 has shorter sense pins, so a
  half-inserted plug is less likely to deliver full power - still check.

## 3.5 Storage interfaces
- M.2 slot must support the drive's protocol (SATA or NVMe) and length; a PCIe 5.0 drive in a 3.0 slot runs, slower.
- Some M.2 slots share lanes with SATA ports or a PCIe slot [vendor] - "my second drive vanished" after adding an
  M.2 is often this.
- A 2.5" SATA SSD needs both a data cable and a power cable.

## 3.6 Cooler mounting
- Right bracket for the socket (some coolers need a free adapter kit for newer sockets [vendor]).
- Remove the protective film from the cooler base. Plug the fan into **CPU_FAN** (pump into AIO_PUMP or CPU_FAN
  as the manual says), otherwise the BIOS may stop with "CPU fan error".

## 3.7 Classic traps checklist (great for case content)
- [ ] CPU power (EPS) not plugged: lights/fans, but no POST.
- [ ] GPU power plug missing: black screen or a warning message on the screen.
- [ ] Monitor plugged into the motherboard.
- [ ] RAM not clicked in fully / wrong slots / XMP off.
- [ ] Missing standoff or extra standoff (short).
- [ ] Front panel header swapped: power button does nothing.
- [ ] Film left on the cooler or the M.2 heatsink pad.
- [ ] PSU switch at the back off, or wrong voltage switch on very old units [vendor].
- [ ] Windows on the old drive still first in boot order.
- [ ] Modular cables from another PSU.

---

# 4. Diagnosis

## 4.1 Method (how a good technician thinks)
1. **Ask.** What exactly happens? Since when? What changed (new part, update, move, spill, storm)? How often?
   Noises, smells? Is the data important (back it up first)?
2. **Reproduce** and watch: lights, fans, beeps, debug LEDs, messages.
3. **Look and listen** (power off, unplugged): dust, burns, bulges, loose plugs, bent pins, liquid traces.
4. **Cheap checks first**: cables, sockets, switches, monitor input, reseating, CMOS reset.
5. **Isolate**: minimal configuration (board, CPU, cooler, one RAM stick, iGPU or one GPU, PSU), add parts back
   one at a time. Swap with a known-good part, **one change at a time**.
6. **Measure**: temperatures, voltages, SMART, event logs, memory test, stress test.
7. **Only then** buy parts. After the fix, test under load and confirm the original symptom is gone.

## 4.2 Symptom trees
Format: symptom -> likely causes (most common first) -> how to check -> fix.

### A. Nothing at all (no lights, no fans) - game symptom `nopower`
1. Wall socket, cord, PSU rear switch, power strip -> try another socket/cord.
2. Front panel: button or header -> briefly short the two PWR_SW pins with a screwdriver (board powered);
   if it starts, the button/cable is at fault.
3. 24-pin / EPS not seated.
4. Short somewhere (PSU goes into protection): unplug GPU, drives, extra cables, try again; check standoffs.
5. PSU test: unplug from board, bridge pin 16 (PS_ON#) to a neighbouring ground (15 or 17); fan should spin
   (semi-passive units may not) -> measure rails. Passing this test does **not** prove it is good under load.
6. Board dead / burnt (scorch marks, smell).
**Game:** `psu_fuse`, `psu_short`, `psu_dead`, `mb_dead`, `burnt`.

### B. Turns on for a second, stops, maybe retries
- Short (component, standoff, plug in wrong port) -> strip to minimum, check standoffs, look for heat/burns.
- CPU cooler not mounted -> thermal trip within seconds.
- PSU protection / failing PSU.
- Memory training/retry on new hardware or after CMOS reset: may reboot itself once or twice [vendor] - wait.
- RAM incompatible or not seated.
**Game:** `psu_short`, `psu_caps`, `cool_fan`/`cool_pump`, `ram_dead`.

### C. Fans and lights, black screen, no POST
1. Monitor: powered, right input, cable into GPU, another cable/monitor.
2. Debug LED / code: **CPU** (CPU, pins, EPS plug, BIOS version), **DRAM** (reseat, one stick, other slot, wait
   for training), **VGA** (reseat GPU, power plugs, try iGPU/another card), **BOOT** (no boot drive).
3. Beeps (speaker needed): meaning depends on the BIOS maker [vendor]. Repeating long beeps often = memory;
   one long + two or three short often = graphics. Always read the manual.
4. Clear CMOS. 5. Minimal boot outside the case. 6. Try known-good RAM, GPU, PSU, then CPU/board.
**Game:** `ram_contacts`, `ram_dead`, `gpu_conn`, `gpu_bios`, `gpu_dead`, `mb_bios`, `mb_pins`, `cpu_pins`,
`cpu_dead`, `mb_caps`.

### D. Boots, but no picture or "no signal" later
- Driver issue (works in safe mode, fails after driver loads) -> clean driver reinstall.
- GPU overheating/defect, unstable overclock, weak PSU.
- Cable/monitor: replace cable, lower refresh rate, other output.
- Laptop: external monitor works -> internal screen, cable or backlight.

### E. Random reboots or shutdowns
- **Heat** (check temperatures, dust, fan curves).
- **PSU** (especially shutdowns when the game starts; GPU spikes; aged capacitors).
- **RAM / XMP** (disable profile, memory test).
- **Drivers / Windows**: Event Viewer "Kernel-Power 41" only means "power lost unexpectedly", not the cause;
  WHEA errors point to hardware.
- **Firmware/CPU**: update BIOS (e.g. the Intel 13/14th gen microcode fix).
- **Mains**: loose socket, bad power strip; a UPS helps.
**Game:** `psu_caps`, `psu_fan` (overheats then shuts), `gpu_paste`, `cool_fan`, `ram_dead`.

### F. Blue screens and freezes
- Read the stop code: MEMORY_MANAGEMENT -> RAM test; WHEA_UNCORRECTABLE_ERROR -> hardware/voltage/heat;
  INACCESSIBLE_BOOT_DEVICE -> drive/driver/SATA mode changed; VIDEO_TDR_FAILURE -> GPU driver or GPU.
- Freeze + disk activity light stuck, very slow file opening -> drive (SMART).
- Since a recent update/driver -> roll back.
- Stress CPU, GPU and RAM separately to find the culprit.

### G. CPU overheating
dust in fins -> fan not spinning/unplugged -> paste old or forgotten -> film left on cooler -> loose mounting
(push-pin not locked) -> pump dead/air bubble (AIO: pump not spinning, one hose hot and one cold) -> fan curve
too gentle -> case airflow -> very high power limits (BIOS) [vendor].
Check temperature at idle and load; compare with cooler's ability. **Game:** `hot_cpu`, `cool_fan`, `cool_pump`.

### H. GPU overheating or throttling
dust in heatsink -> fan stuck/worn -> paste dried -> pads squashed or wrong thickness after a bad service ->
case airflow. Large gap between core and hotspot suggests bad contact. **Game:** `gpu_paste`, `gpu_fan`.

### I. Artifacts (colour blocks, stripes, flicker, garbled textures)
- Appear already in BIOS/before drivers -> hardware (VRAM, core joints, connector).
- Only under load/heat -> overheating or overclock -> lower clocks, clean, check temps.
- Only in one app -> software/driver; reinstall driver.
- Lines on one monitor only -> monitor/cable.
**Game:** `gpu_vram`, symptom `artifacts`.

### J. Slow computer
Check: Windows on an HDD? RAM nearly full (heavy swapping)? Thermal throttling? Nearly full SSD? Too many
startup programs? Malware? Failing disk (pending sectors, very slow reads)? Power plan / laptop on battery?
Fixes: SSD upgrade is the biggest visible improvement for old PCs, then RAM. **Game:** `slow`, `sto_bad`.

### K. Noise
Rattle/grind -> fan bearing or cable touching blades. Whine that changes with load -> coil whine. Ticking/
clicking from a drive -> back up, stop. Gurgling in water loop -> air or low coolant. Loud at idle -> dust, fan
curve, background tasks.

### L. Drive not detected / "No bootable device"
BIOS sees the drive? No -> cables/power, other port, M.2 reseat, SATA/NVMe support of the slot; drive dead.
Yes -> boot order, boot mode (UEFI vs legacy), damaged bootloader, BitLocker prompting for key.
HDD spins but clicks -> mechanical: power off; recovery lab. **Game:** `noboot`, `sto_dead`.

### M. Data loss / deleted files
Stop writing to the drive. HDD: clone, then recover from the image. SSD with TRIM: usually gone - check the
Recycle Bin, cloud sync, backups, "previous versions". Encrypted: need the key.

### N. Clock resets / "CMOS checksum error"
CR2032 flat (typically after several years) -> replace (note BIOS settings first; some laptops have a soldered or
taped battery [vendor]). **Game:** `cmos_err`, `mb_battery`.

### O. USB / ports / audio / network
Front header loose? Driver? Disabled in BIOS? Damaged port (metal fragments can short 5 V and shut the PC down)?
Another device/port? Wi-Fi: antennas connected?

### P. After a power surge / storm / burnt smell
Unplug immediately. Look for scorch marks. PSU first (MOV/fuse), then board, then drives. A surge through a bad
PSU can damage several parts - test each on a good PSU. Replace the damaged PSU; do not "just change the fuse".
**Game:** `burnt`, `BURNT_BOOT`.

### Q. Laptop: no power / not charging
Charger and cable (measure voltage) -> DC jack / USB-C port (wobble, debris) -> battery health (OS report) ->
remove the battery and try on the charger alone [vendor] -> charging circuit on the board (specialist).

### R. Laptop overheats / loud
Blocked vents (used on a bed or blanket), dust mat between fan and fins, old paste, fan failing. Clean the fins
after removing the fan if possible.

### S. Liquid spill
Power off at once (hold the button), unplug charger, disconnect the battery, turn upside-down in a tent shape,
open and remove liquid/residue with 90-99% isopropyl alcohol (sugar/salt leave corrosive residue; distilled water
may be needed first), let dry fully. **Do not use rice**, do not use a hair dryer on hot. Check later for
corrosion. A swollen battery must not be charged.

### T. Water loop problems
Leak (check fittings first; power off everything), pump noisy or not moving (air, too little coolant, dead),
temps high (air pocket, blocked block, mixed metals corrosion gunk, plasticiser from soft tubing clouding
blocks), discoloured coolant (change and flush).

---

# 5. Step-by-step maintenance and repair procedures

## 5.0 Before any work
1. Ask about data; back up if the machine still works.
2. Shut down (not sleep), switch PSU off, unplug from the wall, press the power button once to drain standby.
3. ESD: wrist strap or touch bare grounded metal of the case; clean dry table; avoid carpet; hold boards by edges.
4. Photograph cables and screw positions before disconnecting.

## 5.1 Dust cleaning
1. Open the side panel. Work outside or near an open window.
2. Hold fan blades still (finger or a cable tie) while blowing: over-spinning wears bearings and a spinning fan
   can act as a little generator (the electrical risk is small, the mechanical one is real).
3. Short bursts of air from a few centimetres: heatsinks, GPU fins, PSU intake, filters. Keep the can upright
   (tilted cans spit liquid).
4. Brush filters; wash them only if removable and dry them completely.
5. Do not use a household vacuum on parts (static, knocking off small components).
6. Close, run, compare temperatures. Frequency: roughly every 3-12 months depending on home, pets, smoke.

## 5.2 Repaste the CPU and remount the cooler
1. Optional: run a load for a few minutes to warm the old paste (easier to remove). Power off.
2. Unplug the fan. Loosen cooler screws **crosswise, a few turns at a time** (push-pins: quarter turn to unlock).
3. Twist the cooler gently before lifting - do not yank; on AM4 a stuck cooler can pull the CPU out and bend pins.
4. Clean both surfaces with isopropyl alcohol and a lint-free wipe until shiny. Keep alcohol and crumbs out of
   the socket.
5. LGA/AM5: CPU stays in the socket. AM4: keep the lever closed; if the CPU came out, check pins under light.
6. New paste: a small pea/rice-grain dot in the centre (or a thin line/cross for big chips). The mounting
   pressure spreads it. For bare dies (laptops, GPUs) cover the whole die with a thin even layer.
7. Mount straight down, do not slide around; tighten crosswise in small steps until the stops; reconnect fan
   to CPU_FAN.
8. Check idle and load temperatures.
**Game mistakes:** film left on the block, too little/too much paste, one screw tightened fully first (tilt),
fan not plugged.

## 5.3 Mount a new CPU (desktop)
LGA: open the lever and load plate, lift the plastic cap, hold the CPU by the edges, align the triangle and
notches, **lower it flat without sliding**, close (the cap pops off on its own on Intel) [vendor], keep the cap.
PGA: lift the lever, drop the CPU with the triangle aligned, it must fall in with zero force, close the lever.

## 5.4 GPU service: paste and pads (matches `gpusvc` minigame)
Warranty note: opening may void warranty [vendor, law varies]. Photograph everything.
1. Remove backplate screws; the 4 screws around the die (X-bracket) hold the cooler with spring pressure -
   loosen crosswise.
2. Unplug the fan/RGB cables before pulling the cooler away (they are short).
3. Lift the cooler; old paste can glue it - warm a little, twist gently.
4. Measure old pad thickness (calipers) **before** removing: VRAM, VRM, chokes can all be different.
5. Clean die and residues with isopropyl alcohol; watch tiny components next to the die.
6. New pads: exact same thickness, peel both films, cover each chip.
7. Paste on the die, thin and complete. Reassemble, plug fan, tighten X-bracket crosswise, then the rest.
8. Test: temperatures, hotspot, memory junction (if readable), fan speed, artifacts.

## 5.5 PSU service (trained technician only; matches `psusvc` minigame)
Real advice for a client: do not open a PSU, replace it. If serviced by a professional:
1. Unplug and wait.
2. Remove lid screws (one often hidden under a warranty sticker).
3. The lid carries the fan: lift gently, unplug the fan lead.
4. **Discharge the bulk capacitor** through a power resistor with insulated probes/tool, then measure with a
   multimeter until close to zero. Never short it with a screwdriver.
5. Blow out dust, clean the fan, replace or oil a sleeve bearing where possible.
6. Inspect for bulged capacitors, burnt parts, bad joints.
7. Reassemble, check cable lengths are not pinched, test under load.

## 5.6 Storage: replace, clone, recover
**Moving a system to a new SSD:** clone with cloning software (or clean install). Keep the old drive until the new
one is proven. Set boot order.
**Recovering a failing drive (the professional way):**
1. Stop using it. Do not run repair tools (chkdsk, defrag) on a physically failing disk.
2. Connect it as a second drive (dock/adapter). If it clicks, power off and send to a lab.
3. Image it sector by sector with a tool that skips bad areas first and retries later (GNU ddrescue style).
4. Recover files from the **image**, never write to the patient.
5. Save to a different drive, verify files open.
**Dead HDD electronics:** a donor board only works if the drive's ROM/adaptive data (often in an 8-pin chip, e.g.
U12 on many WD boards, or inside the controller) is moved over [vendor]. Never just swap the board.
**Dead SSD controller:** specialist lab; often not recoverable.
**Disposal:** use Secure Erase / Sanitize or physically destroy; simple deletion is not enough for HDDs.

## 5.7 Motherboard jobs
**CMOS reset:** power off and unplug -> short CLR_CMOS pins (or press the button) for a few seconds, or remove the
battery for a few minutes -> reassemble -> reconfigure BIOS (date, boot order, XMP, fan curves).
**Battery:** note settings, pry the CR2032 gently with a plastic tool (the clip is small), insert plus side up.
**BIOS update:** right file for the exact board **revision**; never cut power; from BIOS utility or USB flashback.
**BIOS chip with a programmer (CH341A etc.):** first read and save the original chip twice and compare; many
cheap CH341A boards put 5 V on data lines - dangerous for 3.3 V chips, and 1.8 V chips need an adapter [vendor];
write, verify.
**Bent LGA pins:** bright light and magnification; move one pin at a time with a fine needle or tweezers back to
the pattern of its neighbours. One snapped pin = often board replacement.
**Bent PGA pins (CPU):** a mechanical-pencil tip or a thin card in the rows; very gentle, few tries.
**Swollen capacitors:** replace with the same capacitance, voltage rating **equal or higher**, low-ESR type,
right polarity (stripe = minus). Multi-layer boards need patient heating.
**RAM contacts:** isopropyl, swab, dry, reseat until both latches click.
**Fan swap:** note size (80/92/120/140 mm), thickness, connector (3/4-pin), airflow arrow on the frame.

## 5.8 Soldering and BGA rework
**Tools:** temperature-controlled iron, flux, solder, wick, tweezers, magnification, fume extraction.
**Temperatures:** leaded Sn63Pb37 melts at 183 C; lead-free SAC305 at about 217-220 C. Iron tips commonly run
320-370 C (hotter tip is not faster if the joint is large; use flux and a bigger tip).
**Good joint:** shiny (leaded) or satin (lead-free), concave fillet, wets both pad and lead. Bad: ball on top
(cold joint), bridge between pads.
**BGA rework** (chips with balls underneath): preheat the whole board from below (commonly about 150-180 C) so it
does not warp, apply flux, heat the chip with hot air or infrared along a profile, lift with vacuum pen only when
all balls are molten, clean pads with wick, reball the chip through a stencil (or use a new pre-balled chip),
place with pin-1 aligned, reflow, cool slowly. Keep package peak below about 245-260 C (lead-free limits, by
package size). Overheating kills chips and lifts pads. The `chipswap` minigame (217-245 C, burn 265 C) fits.

## 5.9 Laptop teardown and repaste
1. Back up, shut down, unplug charger. Check for a BIOS "disable internal battery" / service mode [vendor].
2. Remove bottom screws; map them by position (lay them out on a paper drawing): a long screw in a short hole
   can punch through the board.
3. Open clips with a plastic pick, never a metal knife. Check for screws under rubber feet or labels [vendor].
4. **Disconnect the battery first** (connector, not by pulling wires).
5. Ribbon cables (ZIF): flip up or slide the lock, then slide the ribbon out; never pull on a locked one.
6. Antenna connectors pop straight up.
7. Heatsink: loosen screws in the **numbered** order (tighten in the same numbers' order); warm old paste; lift
   straight.
8. Clean fan and fins, clean dies, repaste (dies: thin even coat). Some gaming laptops use liquid metal
   [vendor]: it is conductive, do not smear it onto components; reapplying needs care and containment.
9. Keep every pad in its place; replace squashed pads with the same thickness.
10. Reassemble in reverse, reconnect battery last, test temperatures, keyboard, camera, Wi-Fi, charging.

## 5.10 Custom water loop (matches the lab's `water_loop` idea)
**Parts:** water blocks (CPU/GPU), radiator(s) + fans, pump, reservoir, tubing (soft PVC/EPDM or hard PETG/
acrylic), compression fittings (standard thread G1/4), coolant.
**Metals:** copper, brass, nickel together are fine; **never put aluminium** with them (galvanic corrosion).
**Build order:** plan the path (reservoir above the pump inlet, so the pump is always fed) -> flush new radiators
-> mount blocks (remove film) -> cut and bend tubes (hard tubing: heat evenly, insert a silicone cord) -> seat
tubes fully and tighten collars -> fill the reservoir -> **leak test with only the pump powered** (PSU jumpered,
motherboard and GPU unpowered, paper towels under every joint) -> run pump in short bursts, top up, **never run
the pump dry** -> tilt the case to release bubbles -> run for hours (often 12-24 h) watching towels -> connect the
rest -> monitor temps.
**Maintenance:** check level monthly, change coolant every 6-24 months [vendor], clean blocks if flow drops;
coolant temperature normally stays well under about 60 C (pumps and soft parts have limits [vendor]).
**AIO note:** sealed; pump life is finite; keep the radiator so that the pump is not the highest point (air
collects at the top).

## 5.11 Build a PC from parts (assembly order)
CPU into the board (outside the case) -> RAM -> M.2 SSD (remove the film from its heatsink pad) -> cooler
(film!) -> quick test boot outside the case (optional) -> I/O shield + standoffs in case -> board in -> PSU ->
cables (24-pin, CPU EPS) -> front panel headers -> drives -> GPU (latch clicks) + PCIe power -> cable ties ->
first boot -> BIOS (date, XMP/EXPO, boot order) -> OS -> drivers -> temperature and stability test.

---

# 6. Tools and how to use them

| Tool (game id) | Real use | How / tips | Limits |
|---|---|---|---|
| Wrist strap (`strap`) | keeps your body at the case's potential | clip to bare case metal; built-in ~1 MOhm resistor protects the person | no protection against mains |
| ESD mat | safe work surface | grounded | |
| Screwdrivers | PH0/PH1/PH2, Torx in laptops/OEM | right size avoids stripped heads | magnetic tips are fine near boards, mind tiny screws |
| Spudger / picks | open clips | plastic, not metal | |
| Tweezers (ESD) | small parts, pins | fine tips | |
| Caliper | pad thickness | measure without squashing | |
| Multimeter (`multimeter`) | volts, continuity, resistance, diode | DC volts: black to ground, red to point; continuity/resistance **only with power off** | core rails read very low resistance normally - do not call it a short [vendor]; never probe mains side untrained |
| PSU tester (`psu_tester`) | shows rail voltages and Power Good delay | plug 24-pin etc. | tests under almost no load; "pass" is not proof |
| POST card (`postcard`) | shows POST codes | PCI/PCIe/LPC slot; codes differ by BIOS maker | on modern boards the built-in debug LEDs/digits are often more useful [vendor] |
| Compressed air / blower (`compressor`) | dust | short bursts, hold fans | can condense, upright cans |
| Brush, isopropyl alcohol (90-99%), lint-free wipes | cleaning | alcohol evaporates fast | flammable |
| Cable ties (`ties`) | tidy cables, airflow, service | not too tight on cables | |
| Thermal paste (`paste_pro` = better compound) | chip-to-cooler contact | small amount | better paste = a few degrees, not a miracle |
| Soldering station (`solder`) | capacitors, connectors, SMD | flux, temp control | |
| Hot air / preheater (`hotair`) | BGA, shields, plugs | preheat, profile | |
| Programmer (`programmer`) | BIOS / VBIOS chips | clip or desolder, back up first | voltage traps |
| Microscope (`microscope`) | cracked joints, burnt parts, corrosion, old repairs | good light | only shows what is visible |
| Thermal camera | hot/shorted parts | with low current-limited voltage | specialist |
| Dock / USB adapter | connect a patient drive | | some adapters block TRIM/SMART |
| Software | HWiNFO (temps), CrystalDiskInfo (SMART), MemTest86, stress tests, Event Viewer | | |

---

# 7. Safety

**ESD.** A spark too small to feel can damage chips, sometimes only weakening them (failure later). Ground
yourself, antistatic bags (metallised "shielding" bags protect best), avoid wool and carpet.

**Mains and capacitors.** Unplug before opening anything. Never open a PSU or monitor casually; CRTs and PSU
capacitors can kill. Do not work on a powered PC with metal tools.

**Lithium batteries.** Never puncture, bend, crush or pry hard. A swollen battery has produced gas: stop using
and charging it, replace it, take the old one to e-waste recycling (not household bin). If it smokes or burns:
get people away, call emergency services; small devices can be cooled with lots of water if it is safe to do so;
the smoke is toxic - do not breathe it.

**Fumes and chemicals.** Solder flux and overheated boards give off harmful fumes: ventilate. Isopropyl is
flammable. Do not bake boards in a kitchen oven.

**Sharp and hot.** Cheap cases have sharp edges; heatsinks and solder joints stay hot.

**Water.** Coolant plus electricity = shorts: leak test unpowered; dry completely after any spill.

**Client data and trust.** The data belongs to the client. Do not browse it. Back up before risky work, ask before
wiping, note the BitLocker/recovery key question.

---

# 8. Common myths (good material for the handbook and quiz-like cases)
1. "More thermal paste cools better." No: a thin layer; excess squeezes out. Conductive types can short.
2. "Paste must be changed every few months." Usually years; change when temps rise or after removing a cooler.
3. "A bigger PSU wastes power." The PC draws only what it needs; efficiency varies with load.
4. "If it turns on, the PSU is fine." Voltages can sag or ripple under load.
5. "Just change the blown fuse." Something usually shorted.
6. "Baking the graphics card fixes it." Temporary at best, toxic, can finish it off.
7. "Rice saves a wet laptop." No; it gives corrosion time.
8. "A magnet wipes a computer." Ordinary magnets do not wipe HDDs or SSDs in practice.
9. "Deleted files are always recoverable." Not on SSDs with TRIM.
10. "Static cannot hurt modern parts." It can, silently.
11. "A household vacuum is perfect for cleaning inside." Static and knocked parts - use air.
12. "An SSD needs defragmenting." No; Windows runs TRIM.
13. "Silent GPU fans at the desktop mean they are broken." Zero-RPM mode is normal.
14. "Water cooling needs no care." Loops need checks and fresh coolant; pumps age.
15. "A CPU that reaches its temperature limit is dying." No: it throttles to protect itself - but find out why.
16. "Two different RAM sticks never work together." Often they do, but speed follows the slower one and stability
    is not guaranteed.

---

# 9. Turning reality into game mechanics

## 9.1 Fault map (game FAULTS)
| Fault id | What it is really | How the player can prove it | Fix in game | Realism hint / extra idea |
|---|---|---|---|---|
| `psu_fuse` | input fuse blown | PSU tester dead; multimeter: fuse open | smd | first show a short check; new fuse pops if short stays |
| `psu_caps` | bulged/dried capacitors | reboots under load; see bulge | caps | ripple view on an "oscilloscope" later |
| `psu_short` | shorted MOSFET/rectifier | instant trip, smell; microscope burn | smd | discharge step, danger 0.65 ok |
| `psu_fan` | seized/dirty fan | hot, shutdown; fan does not spin | fan | semi-passive trap: fan may idle |
| `psu_dead` | beyond repair | no rails | replace | |
| `gpu_paste` | dried paste/pads | high temps, big hotspot gap | gpu_service | pad thickness choice |
| `gpu_fan` | bad fan | rattle, stuck | fan | zero-RPM trap |
| `gpu_vram` | bad VRAM/joints | artifacts even before drivers | bga | "replace memory chip" framing |
| `gpu_conn` | melted 16-pin / damaged connector | discoloured plastic | conn | cause: not fully seated |
| `gpu_bios` | corrupted VBIOS | no image, device unknown | flash | back up first |
| `gpu_dead` | core failure | no image, core short | chip | donor match |
| `ram_contacts` | oxidised/dirty contacts | beeps, DRAM LED, works after reseat | contacts | alcohol vs eraser choice |
| `ram_dead` | bad chip | memory test errors | replace | one stick at a time |
| `mb_caps` | bulged caps | crashes, visual | caps | polarity mistake |
| `mb_bios` | bad settings/firmware | no POST after change | cmos | add "flashback" variant |
| `mb_battery` | flat CR2032 | clock resets | battery | |
| `mb_pins` | bent LGA pins | microscope/flashlight | pins | one-at-a-time straightening |
| `mb_dead` | burnt board | scorch, short | replace | |
| `cpu_pins` | bent PGA pins | visual | pins | only AM4-type |
| `cpu_dead` | dead CPU | known-good swap | replace | rare! make it rare |
| `sto_bad` | failing sectors | SMART C5/C6, slow | replace | clone first = bonus |
| `sto_dead` | dead drive | not detected / clicking | replace | recovery side quest |
| `cool_fan` | dead/blocked CPU fan | temps, fan still | fan | |
| `cool_pump` | dead AIO pump | hot fast, cold radiator | replace | pump header check |
| `burnt` | surge damage | scorch marks | replace | check PSU first |

## 9.2 Numbers to show on screens
Temps: CPU idle 30-50, load 60-90, throttle 95-105; GPU load 60-85, hotspot up to 100-110; NVMe load up to
~70-80 before throttling [vendor]; coolant 30-45.
Volts: +12.0 (11.4-12.6), +5.0 (4.75-5.25), +3.3 (3.14-3.47), 5VSB 5.0. CMOS battery 3.0 (weak below ~2.8 [check]).
Solder: leaded 183, lead-free 217-220, peak 245, burn 260-265.

## 9.3 Mistakes with believable consequences
- No discharge before touching the PSU: zap flash, fail.
- Wrong pad thickness: temps stay high / hotspot warning.
- Film left on cooler: instant overheating.
- Forced PCIe cable into CPU socket / mixed modular cable: smoke, part burns.
- Screwdriver on a powered board: short -> `burnt`.
- Writing to the patient disk: recovered files count goes down.
- Puncturing a battery: fire scene, restart.
- Long screw into short hole: board damaged.
- No strap on a dry day (humidity slider?): small chance of latent damage.
- Not backing up before wiping: client anger, lower rating.

## 9.4 Mechanic ideas (one gesture = one real action)
- **Minimal boot puzzle:** remove parts one by one until POST returns.
- **Beep/LED reader:** match the sound/LED pattern to a cause.
- **Multimeter probe:** drag two probes to test points; read numbers.
- **SMART screen:** pick the dangerous attribute.
- **Rail meter:** find the sagging rail under load.
- **Pad matcher:** caliper read, choose thickness.
- **Cable router:** pick the correct cable from a box of look-alikes.
- **Screw map:** remember where each laptop screw goes.
- **Leak watch:** during the loop test, tap a drop as soon as it appears.
- **Data rescue triage:** which files to copy first before the drive dies.

---

# 10. Glossary (RU / EN) and sources

## 10.1 Terms
процессор CPU; материнская плата motherboard; сокет socket; чипсет chipset; оперативная память (ОЗУ) RAM;
видеокарта graphics card; блок питания (БП) PSU; накопитель drive; жёсткий диск HDD; термопаста thermal paste;
термопрокладка thermal pad; кулер cooler; радиатор heatsink/radiator; водоблок water block; помпа pump;
резервуар reservoir; шлейф ribbon cable; пайка soldering; реболл reball; прошивка firmware; батарейка CMOS
CMOS battery; диагностика diagnosis; статика / ЭСР static / ESD; постовая (POST) карта POST card; мультиметр
multimeter.

## 10.2 Sources used to check facts (December 2026)
- Intel ATX 3.x PSU design guide (doc 336521): https://cdrdv2-public.intel.com/336521/336521_Rev2p1a.pdf
- Seasonic, ATX 3.0 vs 3.1: https://knowledge.seasonic.com/article/79-comparison-atx-3-0-vs-atx-3-1-standards
- ATX 3.0 excursion tables: https://www.tomshardware.com/news/intel-atx-v3-psu-standard/2
- 16-pin connector: https://en.wikipedia.org/wiki/12VHPWR
- Modular PSU cable compatibility: https://www.seasonic.com/cable-compatibility ,
  https://www.asus.com/global/support/FAQ/1056866/
- Intel Vmin shift and microcode 0x129/0x12B: https://www.theregister.com/2024/09/26/intel_0x12b_raptor_lake/
- AMD Ryzen 7 9800X3D spec (95 C): https://www.amd.com/en/products/processors/desktops/ryzen/9000-series/amd-ryzen-7-9800x3d.html
- Core Ultra 200S 105 C: https://www.tomshardware.com/pc-components/cooling/intel-core-ultra-7-265k-cooling-testing-how-much-does-it-take-to-keep-arrow-lake-cool-in-msis-mpg-velox-100r-pc-case/2
- Nova Lake / LGA1954 timing (leaks, not launched): https://www.tomshardware.com/pc-components/cpus/intels-one-two-punch-plan-in-desktop-cpus-is-taking-shape-z990-spotted-nova-lake-detailed-raptor-lake-next-teased
- AMD junction 110 C: https://www.tomshardware.com/news/amd-rx-5700-graphics-card-thermal-management,40144.html
- GDDR6X 110 C: https://www.tomshardware.com/news/hwinfo64-adds-gddr6x-temp-monitoring-rtx30series
- Solder alloys and reflow: https://jlcpcb.com/blog/solder-melting-point-guide
- M.2 keys: https://www.dell.com/support/kbdoc/en-us/000144170
- TRIM and recovery: https://blog.elcomsoft.com/2025/06/what-trim-drat-and-dzat-really-mean-for-ssd-forensics/
- Windows 11 24H2 device encryption: https://www.tomshardware.com/software/windows/windows-11-24h2-will-enable-bitlocker-encryption-for-everyone-happens-on-both-clean-installs-and-reinstalls
- CH341A voltage warning: https://github.com/OpenIPC/wiki/blob/master/en/hardware-programmer-ch341a-voltage-fix.md
- Liquid metal and aluminium: https://www.gamersnexus.net/guides/3362-how-liquid-metal-affects-copper-nickel-and-aluminum-corrosion-test
- ESD strap resistor: https://www.wikipedia.org/wiki/Ground_strap
- Battery fires (FAA SAFO): https://nbaa.org/wp-content/uploads/2018/06/SAFO09013.pdf
- SSD retention (JESD218 summaries): https://anandtech.com/show/9248
- Mixed metals in loops: https://www.corsair.com/us/en/explorer/diy-builder/custom-cooling/can-i-use-copper-and-aluminum-in-the-same-loop/

Items **not** independently verified (general trade knowledge, keep hedged in game): coolant change intervals,
typical idle temperatures, leak-test duration, paste amounts, cooler screw order conventions, 80 PLUS 230 V
table values.
