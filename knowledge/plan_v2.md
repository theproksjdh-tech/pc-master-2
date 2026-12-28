# PC Master 2, version 2.0: "a real workshop" (replaces plan_v11 where they differ)

The user builds PCs for a living and owns a workshop. Verdict on 1.0: "you just tap buttons and choose; I want to work it out
myself, feel like in real life: orders, resellers, find a broken PC with a 5090 + 9950X3D for pennies, fix it, flip it".
Rules, economy mode and owners of plan_v11 still apply (own files only, no renders/tests, one --import, 12 languages, 5-line report).

## Pillars
1. **Work it out yourself.** Nothing tells the player which part is broken or which action is next. No glow on the right slot, no
   "remaining: beeps, DRAM led" from the game, no auto pop-up verdict. The client only says what they see at home, in their own
   words, sometimes wrong. The player uses senses and tools: looks, listens (beep codes), debug LEDs, tries parts, measures.
   Guides exist only during the first order and when Settings > "Hints" is on (default off after the first order).
2. **Hands, not buttons.** On the bench the PC is the interface: tap a part/screw/plug/latch in 3D, pick a tool from a tool tray, do it.
   Any order that is physically possible is allowed; wrong moves have real consequences (cooler before 12 V plug, bent pins, forgotten
   standoffs, no thermal paste, fan cable not plugged, PSU switch off, RAM not clicked in).
3. **Learn like in life.** A Book (handbook pages to leaf through) and a video app on the phone ("РемТуб" / RemTube, own name and look, never
   YouTube branding). A video is an interactive 20-40 s scene: watch, then repeat it yourself. Watching gives a skill. Without the
   skill you may still try ordinary jobs, but clumsily and with no guide marks; advanced jobs (cable management, delid, BGA, chip swap)
   need the video first.
4. **Deals.** Whole PCs at flea market, pawn shop, scrap yard, ads: described by the seller, contents partly visible, truth hidden.
   Rare jackpots (top GPU/CPU in a dead PC). Inspect on the spot as far as the seller allows. Fix, clean, sell whole or in parts.
5. **Real talk.** Free text field in every chat. Offline parser understands numbers as prices, haggling, greetings, questions, thanks,
   rudeness, delays. People counter-offer like humans; a refusal is rare and has a reason; there is always a next step.
6. **Growing.** Start: garage, Celeron and Pentium machines. Room 0 garage, 1 room at home, 2 kiosk/shop, 3 service centre, 4 mall flagship.
   Moving to a bigger city. Workers (scout, repairer, seller) come after room 2.
7. **Beautiful.** Dark theme, baked rooms from the old game, camera glides between places instead of screen cuts.

## Old game (complete source v0.7.1)
`/home/user/old_src/full/` = readable reference and asset source. Already copied into game/: `art/portraits`, `art/audio` (lofi.wav, sfx),
`models/{city,city2,vehicles,props,rooms,decor}`. Reuse code freely (it is the user's own game). Its `scripts/data.gd` has the full
part list (171 parts incl. RTX 5090, Ryzen 9 9950X3D, Core i9) and `art/thumbs/<slug>.png`, `models/parts/<cat>/<slug>.glb`.

## Contracts
- `Data.parts`: union of both part lists (new game's fields; ids of existing saves stay valid).
- `scripts/talk.gd` (class_name Talk, core): `Talk.reply(ctx: Dictionary, text: String) -> Dictionary`
  ctx `{kind: "order"|"seller"|"buyer"|"story", order?/listing?/sale?, mem: {}}` (mem is kept by caller and saved);
  returns `{lines: [String already translated], action: ""|"price"|"accept"|"decline"|"counter"|"deadline"|"info", price: int, mood: -2..2}`.
  Parser knows Russian, English and the other 10 languages for the main intents; unknown text gets an in-character "didn't get it"
  with a hint of what can be asked. `Talk.suggest(ctx) -> [String]` = 3 quick replies. Core applies deals through the existing API.
- Whole PCs for sale: listing with `pc: {...}` (instead of `id`), `claims` (seller text keys), `visible: [cats]`, `truth` hidden, `price, min`,
  `patience`. `Game.look_listing(l, how) -> {text}` how: "look"|"power_on"|"open_side"|"ask"; `buy_listing` puts it into `Game.pcs`.
- Skills: `Data.SKILLS {id: {icon, lvl, advanced: bool, scene}}`, `Game.skills {id: true}`, `Game.has_skill(id)`, `Game.learn(id)`, signal `skills_changed`.
  ids: paste, ram, cooler, gpu, psu_cables, front_panel, cable_mgmt, dust, post_codes, multimeter, solder, bga, chip_swap, os_install, overclock, delid.
- `Game.hints: bool` (settings.hints). `Game.guide() -> bool` true during the first order or when hints are on.
- Symptoms: `Game.order_symptom` returns the client's words; `Game.power_on(pc) -> {fans, beeps: "short long" pattern, led, screen, smell, smoke, dies_after}` = what a
  human observes, never the diagnosis.
- Workers: `Game.workers [{id, role, name, level, wage, busy}]`, `Game.hire(id)`, results in the `end_day` summary.

## Order of work (two agents at a time)
A core: contracts above, balance. | A hands: free bench (flow.gd, world.gd, panels/bench.gd).
B phone: talk chat, video app, book, markets with whole PCs. | B repairs (solder, service, scope) finish.
C shell/home/rooms/transitions, city polish, desktop. | D final test, APK.
