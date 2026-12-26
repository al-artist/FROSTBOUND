# FROSTBOUND — Game Design Document
Version 0.1 | Working title | Original concept | Roblox | 1–12 players (target)

## 1. Vision
A cooperative-leaning PvE survival game in a remote snowy region. The weather gets progressively colder. Players hunt, fish, scavenge, cook, craft, and shelter at clearly marked warmth stations. Unlike a purely punishing survival timer, colder conditions unlock routes, resources, challenges and rare loot. Players decide when to extract their rewards or risk another expedition for a higher score.

**Core promise:** the colder it gets, the more valuable the expedition becomes.
**Pillars:** meaningful risk/reward; active exploration over AFK survival; readable survival mechanics; variable events; satisfying loot and long-term progression.
Target session: ~15–60+ minutes with an early exit option. Endless mode continues beyond 60 min via escalating hazards and repeated events, not unbounded stat inflation.

## 2. Core loop
Spawn at the central village → gather wood and food → activate/replenish a visible fire → venture farther for loot → cook/craft/upgrade → receive weather/event warning → access newly available locations → choose extraction or higher-risk exploration → bank eligible loot and score → repeat in a new match.
- Fire is a staging point, not the end goal. Wood is finite per trip, distant rewards draw players outward, and active objectives matter to score.
- Solo is supported; team play provides shared warmth, rescues, coordinated hunting and event objectives. Proposed MVP: friendly PvE, no friendly fire, individual extraction/banked loot, no mandatory roles.
- Each run varies via loot locations, event selection, weather transitions and rare discoveries.

## 3. World and location design
Approximate starting map footprint: 750 × 750 studs, provisional; tune traversal speed first. Map north is up in References/MAP_LAYOUT.png. Distinct landmarks help players navigate snowstorms. Use terrain and safe traversable paths rather than a maze; no unavoidable cold traps.
| Zone | Purpose | Risk / reward | Access |
|---|---|---|---|
| Central Village | Spawn, tutorial, crafting, starter fire, extraction signal | Low; essentials | Start |
| Hunting Forest (west) | Wood, hunting, tracking | Low–mid; food and hides | Start |
| Frozen Lake (north) | Fishing on shore; island loot across ice | Mid; rare containers | Shore start; island opens at -25°C |
| Radio Tower (east) | Event announcements, supply signals | Mid; components | Start |
| Caves (southwest) | Minerals, shelter, hidden paths | Mid–high | Main entrance start; secondary entrance after storm |
| Research Lab (south) | Endgame story, special technology | High; epic+ loot | -40°C plus objective/power component |
Six obvious public fire stations: village, forest trail, tower trail, near lake shore, cave trail, lab approach. Fire icons, tall smoke/firelight, map legend and signs make them easy to locate. Avoid stations immediately on top of rare-loot objectives. Give every locked area a visible clue and access requirement. Do not damage/trap characters already in a route on closure.
Extraction zone: initially one obvious beacon near village; additional exits can be introduced after balancing. Mark on map and HUD during window; path should be achievable while cold.
MVP: graybox all landmarks, implement five functional zones first (village, forest, lake, tower, cave); lab may remain visibly locked until a later milestone.

## 4. Weather and survival
> **APPROVED REDESIGN v0.2 (2026-12-23) — Dynamic Threat Engine + Adaptive Survival.** The original linear stage timeline below has been replaced by wave-based "atmospheric pressure" cycles. The original 0 → -70 °C range is preserved as the escalation envelope.
>
> **Retired linear timeline (historical reference):** 0–10 min 0 °C (learn/gather), 10–20 min -10 °C (winds/first storms), 20–30 min -25 °C (lake unlocks), 30–45 min -40 °C (tougher wildlife; lab condition), 45–60 min -55 °C, 60+ min -70 °C (extreme cold; late loot). The lake unlock (-25 °C) and lab condition (-40 °C) now trigger whenever the live ambient reaches those values inside a wave.

### 4.1 Weather waves (Dynamic Threat Engine)
Weather runs in endless 9-minute cycles of four phases (server-elapsed time, all players share the run). Each new cycle escalates and every value is capped:

| Phase (order) | Duration | Ambient (cycle 1) | Base loss /s | Wind chill | Exposed loss /s | Sheltered loss /s | Fire struggle | Fire heat |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 1. Calm (Calm Frost) | 180 s | 0 °C | 0.16 | 0.00 | 0.16 | 0.16 | 1.00× | 100 % |
| 2. Tension (Rising Wind) | 90 s | -12 °C | 0.20 | 0.45 | 0.29 | 0.227 | 1.15× | 92 % |
| 3. Storm (Blizzard) | 150 s | -30 °C | 0.25 | 1.50 | 0.625 | 0.3625 | 1.60× | 78 % |
| 4. Recovery (Cold Ebb) | 120 s | -8 °C | 0.18 | 0.15 | 0.207 | 0.1881 | 1.00× | 100 % |
| Escalation per completed cycle | — | -7 °C (min -70) | ×1.12 (cap 0.80) | +0.25 (cap 3.0) | — | — | +0.15 (cap 2.6) | phase value |

- Exposed loss = base × (1 + wind chill). Sheltered loss = base × (1 + wind chill × 0.30): shelter strips 70 % of the wind-chill component (the base cold remains).
- Wind direction is a configurable unit vector that rotates 22° per cycle; the 30 s "Blizzard front" warning appears as Tension ends; each phase change is announced with a toast/chip.
- **Snap Freeze (surprise):** each cycle has a **20 % chance** (rolled once per cycle) that the Storm phase contains a sudden Snap Freeze starting 15 s into the Blizzard and lasting 70 s: label "Snap Freeze", ambient -14 °C extra, base loss ×1.30, wind chill +0.90, fire struggle ×1.35, fire heat 60 %. A 6 s warning precedes it; toast "SNAP FREEZE!" when it hits. Example (cycle 1): -44 °C, exposed 1.105/s, sheltered 0.559/s, fire struggle 2.16×.
- **Shelter (wind protection):** simple server raycasts — any roof/canopy within 14 studs overhead, or any solid wall/mountain within 16 studs on the upwind side, counts as sheltered. Sheltered players ignore 70 % of wind chill even with no fire.
- **Fire vs storm:** while a storm struggles (Fire struggle > 1) an unshielded fire burns fuel faster and radiates less heat (Blizzard 78 %, Snap Freeze 60 %); inside its radius warmth gain is 3.0 × heat factor. **Hardwood** (new item, crafted from 2 Wood at a workbench) is premium fuel: "Stoke" on a lit fire adds +60 s fuel and a 60 s Storm Shield (max 120 s) during which the fire ignores storm struggle and keeps 100 % heat. World board shows "· STORM xN.N" or "· SHIELD m:ss".

### 4.2 Stats, cold debuffs and the last-chance grace period
**Stats:** Health 0–100; Warmth 0–100; Hunger 0–100; Stamina 0–100 (100 = full). Stats clamp to bounds. Warmth falls away from heat (weather loss above × insulation × shelter), rises near a lit fire (+3/s × heat factor). No fire stacking. Hunger falls 0.10/s idle, ×1.5 while moving; eating restores it.
**Cold Levels replace direct cold damage:**
| Level | Trigger (Warmth) | Effect |
|---|---|---|
| 1 Chilled | ≤ 50 | Slight camera shake + interaction speed -20 % (gather cooldown, cooking duration, fishing cast stretch ×1.25) |
| 2 Freezing | ≤ 20 | Sprint disabled (intent cleared, WalkSpeed back to 16) + blurry/tinted vision |
| 3 Hypothermia | 0 | Health drains 1.5/s ("accelerating" cold damage starts only here) + strongest frost overlay/shake |
- **Grace period:** while Health < 15, warmth loss is halved ("last chance" drama; does not stop Hypothermia damage or starvation).
- **Starvation** (Hunger 0) drains 1/s health independently. **Stamina-Survival link:** max stamina = 100 × (0.40 + 0.60 × hunger/100): a starving player has only 40 stamina. Sprinting drains 12/s, regenerates 8/s; hitting 0 sets Exhausted (must recover to 20 before sprinting again). Freezing locks sprint. Sprint is server-authoritative via a boolean intent remote (base WalkSpeed 16, sprint 22).
- **Visual/Ear feedback (client):** frost vignette overlay scaled by 1 − warmth/100, blur + blue tint from Level 2, camera shake from Level 1, HUD cold labels (CHILLED/FREEZING/HYPOTHERMIA with real loss rate), STAMINA row, "SHELTERED - NO WIND CHILL" badge during wind-chill phases, RUN button + Shift-to-sprint. HUD shows cycle, phase x/4, ambient temperature, next phase countdown and Snap Freeze/Blizzard warnings with text + colour.
- Numbers are starting design values, not real-world survival advice; weather phases/durations/snap chance/escalation live in `GameConfig.Weather`; Studio-only development test mode accelerates the clock server-side.
**Fire (carried from v0.1 + storm rules):** fixed visible Campfire stations with radius ~20 studs and capped fuel. Light with 2 Wood → 90 s; +1 Wood → +45 s (max 180 s); +1 Hardwood → +60 s and 60 s Storm Shield. Shared heat, per-player inventory consumption. Four states: unlit, lit, low fuel, out. World UI displays fuel, storm struggle/shield and prompt; HUD indicates warmth.
**Food:** basic berries, fish, rabbit meat, venison, cooked food. Raw ingredients may be cooked at active fire; no complicated recipe minigame initially. Sources regenerate with controlled cooldown, so newcomers are not permanently blocked.
**Hunt:** animals with simple wander/flee and health; use basic tools; wildlife drops meat and later hides. Fishing at specific nodes with timing/cooldown; avoid real-world hunting detail. Cooking consumes raw food, requires proximity to a lit station and gives finished food after short duration.
**Downed/death:** proposed co-op rescue window 25 s after health reaches zero, then run ends for that player; solo can go directly to run end initially. Banked rewards never lost; carried unextracted eligible loot is lost. Return to lobby/results, no same-run free reset or score duplication.

## 5. Cold unlocks the map
- Lake ice becomes safe when the live ambient temperature reaches -25 °C or below (Deep Freeze phase or escalated storms/Blizzards), revealing a hidden island cache and shortcut; use bridges/fallback safe route during development.
- A blizzard event reveals a sealed or snow-buried secondary cave entrance.
- At -40°C the lab's fictional temperature-locked system enables its power repair objective; entering still requires a component. Story explanation: automated cryogenic protocol, not simply machinery working because it's cold.
- Rare deposits spawn at colder tiers; directional clues guide exploration. New routes are visible or telegraphed before opening.
- Rare wildlife and unique loot become more common but scarcity rises elsewhere; never remove every food/fire route.
- Every cold tier must change player decisions, not only health drain.

## 6. Loot and inventory
Rarities: Common (gray), Uncommon (green), Rare (blue), Epic (purple), Legendary (orange), Mythic (red/ice glow). Show icon/text as well as color. Higher rarity means meaningful utility, not just larger numbers.
Proposed inventory: 12 slots, stackables have per-item limits, gear slots separate (tool/outerwear/utility). Item data defines ID, display name, stack size, value, rarity, effects, recipe and whether it can be banked. Server assigns loot from container tables; only one claimant per item.
MVP item catalog (25 entries + Hardwood added by the DTE redesign = 26 definitions; all balance values proposed):
| Item | Rarity | Function |
|---|---|---|
| Wood | Common | Fire fuel (+45 s) |
| Hardwood | Uncommon | DTE addition: premium fire fuel (+60 s) + 60 s storm shield when stoked; crafted from 2 Wood at a workbench |
| Stone | Common | Craft material |
| Berries | Common | Small hunger restore |
| Raw Fish | Common | Cook ingredient |
| Raw Rabbit Meat | Common | Cook ingredient |
| Cooked Fish | Common | Food |
| Cooked Meat | Common | Food |
| Cloth | Common | Clothing material |
| Rusty Axe | Common | Wood gathering |
| Worn Knife | Common | Basic hunting |
| Scrap Metal | Common | Repair/craft |
| Fishing Rod | Uncommon | Fishing |
| Insulated Coat | Uncommon | Cold resistance |
| Hide | Uncommon | Clothing craft |
| Raw Venison | Uncommon | Cook ingredient |
| Rope | Uncommon | Craft material |
| Reinforced Axe | Uncommon | Better gathering |
| Medkit | Uncommon | Health restore |
| Portable Heater | Rare | Temporary warmth; scarce fuel |
| Power Cell | Rare | Heater/lab objective |
| Cave Ore | Rare | Advanced material |
| Thermal Goggles | Epic | Reveal tracks/points of interest |
| Heater Blueprint | Epic | Unlocks prototype heater recipe |
| Frost Suit | Legendary | High insulation, not immunity |
| Unknown Energy Core | Mythic | Rare extractable relic / story objective |
Rarity curve: low-tier areas predominantly common; late/event areas increase chances of rare+; tune via simulations. Example early container weights 75/20/4/0.9/0.1/0%, late rare cache 30/35/23/9/2.5/0.5%. Weights illustrative, no paid random purchases.
Crafting: simple recipe menu at relevant workstation. Examples: coat = cloth + hides, reinforced axe = rusty axe + scrap + rope, cooked meat = one valid raw meat. Material consumption and output are one validated transaction. Blueprints and relics support collection goals.
Loot storage: extractable gear/materials and collectibles convert into account resources/collection entries or a persistent stash later. Run-only food/wood not banked by default. MVP all runs start with equal starter gear; avoid runaway gear advantage; stash equipment deployment is post-MVP, pending design approval.

## 7. Dynamic events
One major event at a time for MVP; configurable scheduler (~every 6–10 min), advance warning, marker, expiry and cooldown. Example encounters:
1. Supply Drop: temporary rare crate at random valid ground location, announced by radio. Reach before snow buries it.
2. Lost Train: abandoned freight train site with a timed equipment cache (no moving train necessary for MVP prototype). Opens temporarily and closes without trapping players.
3. Legendary Hunt: uncommon tracks guide a group toward rare wildlife and valuable materials.
4. Blackout (post-MVP or fourth event): tower/lab power fails; repair stations or rely on campfires.
MVP implement three of the above (supply drop, train, hunt). Event reward once per valid claim/completion; stage-aware loot. Mix solo and co-op achievable objectives; no required permanent PvP.
Optional later: sudden ice fog, rescue beacon, cave reveal.

## 8. Extraction, risk and rewards
Proposed: first extraction window at minute 15, repeats every 10 minutes, open ~90 seconds with warnings 60/30 seconds ahead; holding interact uninterrupted ~5 s in marked zone starts server-validated extraction. A player may cancel/miss a window and continue the run.
- Bank eligible carried loot, score and run achievements atomically as supported by the persistence layer; show confirmed results only once. Exiting ends the player's run; teammates can continue.
- Death loses eligible unbanked loot. Previously banked items/earned progression safe.
- Time bonus increases at risk tiers, e.g. ×1 at early, ×1.25 at 20m, ×1.6 at 30m, ×2 at 45m, max ×2.5 at 60m. Reward growth must remain capped and tunable.
- Original illustrative example: 2,450 points guaranteed now vs 4,900 potential later. Not a guaranteed payout; actual score depends on activities and survival.
- MVP same-server extraction summary/return, later lobby transition and server routing. Handle disconnect and failed save without granting duplicates; do not silently report success.

## 9. Score & leaderboards
Proposed formula: FinalScore = floor((active-survival points + extractable loot value + event objective points + discovery points + rescue points + hunting milestones) × risk multiplier).
Starter weights: active minutes ×10 (only if recently completed meaningful actions); discovery +75 once per location; event completion +150; genuine rescue +50 with cooldown; rare hunt +100 once; loot values by rarity e.g. 5/15/40/100/250/500. Use server-derived timestamps and accounting. Cap repeated same actions; wood chopping near fire alone must not dominate. Final score only committed on successful extraction (optional separate survival-record/death metric).
Display current estimated score with label, duration and extract status. Persistent weekly, global personal-best and friends leaderboards are target features; MVP weekly/overall first, friends later where supported. Define weekly resets by UTC and retain prior best. Ordered ranking display and retry strategy should be verified in Studio/test environment; no mock rank as live data.

## 10. Long-term progression (after core MVP)
XP/levels, permanent recipe blueprints, trophy collection/animal journal, cosmetics, titles and base customization, daily/weekly objectives and classes (hunter, engineer, explorer, medic). Prefer sidegrades and cosmetic rewards; starter gear remains viable. Example: explorer identifies trails sooner, medic speeds rescue, engineer repairs efficiently, hunter tracks animals. Keep events, achievements and collections varied; don't rely on endless stat grinding. Optional future monetization: cosmetic only, no paid loot advantages planned.

## 11. UX and art
Snowy low-poly/stylized 3D, warm orange refuges contrasting cold blue-gray landscapes, clear silhouettes. Original designs only. HUD: health, warmth, hunger, current temperature, next weather shift, run time, estimated score, event alert, nearby interaction prompt and extraction availability. Inventory shows item details, rarity text, quantity and equip/use actions. Color, text and icons together. Mobile-friendly touch targets; accessible controls and snow visibility, adjustable effects where useful.
Tutorial in first safe minutes: show fire, obtain wood, light, hunt/fish, cook, loot, then announce first extraction. Explain loss/banking before first extraction decision.
 
## 12. Release boundaries
MVP: 5 playable regions + lab landmark, basic survival, campfires, hunting/fishing/cooking, 25 item definitions (advanced effects may unlock later with no dead items presented as functional), crafting/equipment, 3 events, cold lake route, extraction, score, leaderboard, basic save handling, PC/mobile UI.
Post-MVP: functional lab, cave secrets, full class/base progression, more rare tools, expanded animal and event systems, cosmetics, deeper story and friends ranking.
Non-goals: copying any existing Roblox game or assets, PvP-first combat, large open-world procedural generation in v0, paid mechanics before core fun, indefinite play without active objectives.

## 13. v0.4.0 � Arabic kids edition & huge circular world (user-approved change, 2026-12-25)
This section supersedes conflicting details in earlier sections (English UI, wood piles, 25/26 items, the 640�640 map, 4 fires) and deliberately optimises for a simple, readable children's experience.

- **Language:** all player-facing text is Arabic (HUD, pack, prompts, boards, signs, toasts, item names/descriptions, recipes, weather and cold labels). UI uses right-to-left layout with Roblox Builder Sans fonts.
- **Axe-first wood loop:** the character always starts with a Rusty Axe in the right hand and a Flashlight in the pack. Wood comes from clearly visible, grounded trees (689 across the map): walk up, press "���� �����", 4 chops bring the tree down with a chop swing, wood chips and a fall animation; the tree regrows after 45 s. Dedicated wood-pile nodes are gone. Fire rules stay simple: 2 Wood to light (90 s), 1 Wood adds 45 s (max 180 s), 20-stud warmth radius.
- **World:** a huge circular snow field (playable radius 742 studs, ~1,760 studs across) with a clear boundary � an invisible wall ring at r=750 inside a ring of snow mountains, 8 "���� ������" signs, and a server pull-back with an Arabic warning. Landmarks (village, watchtower at 420/40, five giant spruce landmarks, frozen pond at ?12/?215, six campfires, five lit trails with amber guide posts, fourteen hideouts) give distinct places to navigate by so the map never feels like a loop. Trees are deterministically scattered (dense, clumped, extra western forest, none floating).
- **Weather + day/night:** the DTE wave cycle continues with Arabic labels, now paired with a 420 s day/night cycle (Day 220 s, Dusk 40 s, Night 120 s, Dawn 40 s). Snowfall particles, fog, sky brightness, ambient colour and exposure follow the weather and time of day; nights are dark so the flashlight matters.
- **Hideouts & loot:** fourteen light shelters (igloo, lean-to, snow cave) with a roof (counts as wind shelter), a warm lantern, an Arabic marker sign and a Hideout-tier supply cache (3�4 rolls, better rarity odds; only available items, possibly including a spare Flashlight, Medkit, Hardwood, Insulated Coat, Cave Ore�). Four ordinary supply crates remain in the village and by the pond.
- **Flashlight:** new Utility item "����" (Uncommon, 27th catalog entry ? 27 definitions, 21 available). Hold/stow with F, the round HUD "����" button, or from the pack. When held, the axe is swapped for a detailed flashlight in a raised right-hand carry pose that follows the camera pitch, with idle/walk sway and a real SpotLight beam from the lens along the view direction (range 80, 58� cone, shadows on, brighter at night).
- **Distant-area reset:** anything left in a non-natural state (chopped trees, picked bushes, mined stones, looted crates, dead or displaced animals) that is more than 300 studs from every player is returned to its natural state by a 1 s server sweep (`RegionResetService`). Returning later shows a fresh area; campfires are shared and are never reset.
- **Loot table summary (additions):** Flashlight is Uncommon/Utility (stack 1, value 45, not bankable). Hideout tier = Common 30 / Uncommon 38 / Rare 22 / Epic 7 / Legendary 2.2 / Mythic 0.8 with 3�4 rolls; Early tier unchanged.
- **Not changed:** survival numbers (warmth, cold levels, stamina, hunger), fire fuel maths, weather wave timings/escalation, crafting recipes and the 9-remote NetSchema stay as documented in sections 4�6.
