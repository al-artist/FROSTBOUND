# Project state
Last updated: 2026-12-25 (v0.4.0 — Arabic kids edition, rebuilt huge circular world, axe/tree gathering, flashlight + day/night, hideouts, region reset)
Current milestone: **v0.4.0-arabic "Arabic Kids World (M3-lite)" implemented in the Studio place, verified with 266 automated checks + live playtests, and saved to `Place1.rbxl`.** Next: the user validates in play; then optional polish (audio, Blender assets).
Status: M0, M1, M2, the DTE rework (v0.3.0) and the v0.4.0 Arabic/kids redesign are implemented in the Studio place. No previous project was opened or modified. Nothing was published.

> **SAVE LOCATION:** `FROSTBOUND\Place1.rbxl` (local file, saved 2026-12-25 via `save_place`).

> **HISTORICAL NOTE:** the v0.3 sections below describe the state before v0.4. Where they mention 14 floating `Mesh_AlpTrees4` models, English UI/toasts, 26 items / 20 available, wood piles, a 640×640 map, 4 fires or "small" map — those are **superseded** by the v0.4 section directly below.

## v0.4.0 — Arabic kids edition, huge circular world, flashlight & region reset (built + verified 2026-12-25)
### 1. Arabic-first UI & content
- Every player-facing string is Arabic: HUD, pack, world boards/tags, prompts, toasts, item names/descriptions/effects, recipe names, weather phase labels, cold-level labels, survival/craft/loot/fishing/wildlife messages, and all signage (village welcome, campfire rules, 4 trail signs, pond, 5 station signs, 14 hideout markers, 8 boundary signs, watchtower).
- Roblox `BuilderSans*` fonts + `TextDirection.RightToLeft` in HUD/pack/world tags/signs; HUD and pack layouts are mirrored right-to-left.
- HUD adds a day/night chip ("الدورة n · نهار/غروب/ليل/فجر"), night/flashlight goal hints, Arabic stat statuses ("مستقر/بارد/متجمّد/…"), and a round Arabic "كشاف" button. The guide strip is numeric and kid-oriented ("هدفك: اذهب إلى شجرة واضغط زر الجمع لتقطيع الخشب." → "…اجمع 1 خشب آخر…" → "…اذهب إلى النار…").
- Item labels & helpers: `ItemDefinitions.RarityLabels / CategoryLabels / GetRarityLabel / GetCategoryLabel`.

### 2. Axe-first wood gathering (simplified)
- Starter kit: Rusty Axe equipped + Worn Knife + **Flashlight** in the 12-slot pack.
- 689 choppable trees (`Workspace.Trees`, `NodeKind="Tree"`): prompt "اقطع الخشب / الشجرة", 4 chops per tree (0.9 s per chop with Rusty Axe), +1 Wood per chop; after the 4th chop the tree falls & fades locally (pivot rotation + transparency), is disabled for 45 s and regrows. Wood piles were removed as a node type — trees are the wood source (stones and berry bushes remain in `ResourceNodes`).
- The axe is visibly held in the right hand and plays an overhead chop swing when a tree prompt is triggered (+ wood-chip particles and a short trunk shake) via `ClientBootstrap.hooks.onTreeChop`.
- Fire loop unchanged and simple: 2 Wood → light (90 s fuel), +1 Wood → +45 s (max 180 s), 20-stud warmth radius; prompts/boards/toasts are Arabic ("أشعل النار (2 خشب)" / "+ أضف خشبًا (1 خشب)").

### 3. Rebuilt world (BuildM3.luau) — huge circular map, grounded trees, hideouts
- Ground: circular snow disc radius 880 (1,760 studs across); playable radius 742; invisible collidable wall ring at r=750 (96 segments, `CanQuery=false`) + a 72-peak snow mountain ring at r≈792–838; 8 boundary signs ("حدود العالم — ارجع إلى القرية…"); `SurvivalService` also pulls anyone beyond r=742 back and sends an Arabic warning (5 s cooldown).
- The 14 floating `Mesh_AlpTrees4` models (hovering 7–15 studs) are **removed**; replaced by 5 procedural grounded "GiantTree_i" landmark spruces + a watchtower landmark at (420, 40) with beacon light.
- Trees: deterministic (seed 20261224) jittered 38-stud grid over the whole disc, density 0.28–0.82 with clumping + extra western forest + 10 hand-placed trees around the village edge (nearest tree 38.9 studs from spawn); exclusions: village (r<63), pond (+7), 25 trail segments (±8.6), fire stations (17), hideouts (23), crates/nodes/markers (8–9), landmarks (36–38). **Result: 689 trees, all with trunk bottom at y = 0.00**; ring distribution 0:13, 100:36, 200:62, 300:96, 400:121, 500:121, 600:184, 700:56.
- Village (4 cabins, plaza, spawn, Arabic signs), 5 packed-snow trails with amber guide posts, frozen pond at (−12,−215) r=38 + dock + 2 fishing spots + sign, workbench, 12 stones + 12 berry bushes, 4 supply crates.
- 6 campfires (village, forest, lake, hill, east, south), 18 loot containers total.
- **14 hideouts** (5 igloos, 5 lean-tos, 4 snow caves) at varied bearings/radii 143–614 with doors facing the village; each has an overhead roof (raycast-sheltered, roof hit at y 6.3–6.7), a warm lantern (PointLight), a "مخبأ" marker sign and a **Hideout-tier loot cache** inside (crate 2.1–2.2 studs from centre, doorway unobstructed).
- World totals: 5,592 parts; 35+ signs; 713 gatherable nodes (689 trees + 24 nodes), 6 campfires, 18 crates, 9 animals, 2 fishing spots.

### 4. Dynamic weather + day/night
- Weather stays the DTE wave cycle (Calm→Tension→Storm→Recovery, escalating, 20 % Snap Freeze) with Arabic labels ("جوّ هادئ / رياح متصاعدة / عاصفة ثلجية / هدأة البرد / تجمّد مفاجئ") and Arabic announcements/warnings.
- New `GameConfig.DayNight`: 420 s cycle = Day 220 s (06:00–18:00), Dusk 40 s (18:00–21:00), Night 120 s (21:00–05:00), Dawn 40 s (05:00–06:00). `WeatherService.ResolveDayNight(elapsed)` is pure/tested; the snapshot gains `timeOfDay, dayPhase, dayLabel, daylight, isNight`. Night/Day transitions alert ("حلّ الليل! أمسك الكشاف (زر الكشاف أو حرف F)…" / "أشرق النهار من جديد.").
- New client `AtmosphereController`: clock extrapolated from the snapshot × timeScale, `Lighting.ClockTime/Brightness/Ambient/OutdoorAmbient/ExposureCompensation`, fog (Start/End/Color), Atmosphere density/haze/color, ColorCorrection, SunRays; storm/snap dim & thicken fog; camera-following snow ParticleEmitter (rate 10 calm → 70 tension → 260 storm → 420 snap). Night is dark (verified Brightness 0.54, FogEnd 225, ClockTime 02:06 during a Storm at ×40 dev clock).

### 5. Flashlight (practical night tool connected to loot)
- New item `Flashlight` ("كشاف", Uncommon, Utility gear, stack 1, value 45, Available): 27 catalog definitions, 21 available, 6 deferred. EffectText: "أمسكه (زر الكشاف أو حرف F) لترى طريقك في الظلام."
- Starter pack includes 1 Flashlight. Equip/stow via F (desktop), the round HUD "كشاف" button (touch), or the pack primary action ("أمسك الكشاف" / "أطفئ الكشاف") — all go through the existing server-validated `RequestEquip` (Utility slot).
- `HandItemsController` (new, client-only): detailed axe model (handle, grip wrap, rusty head, steel edge, pommel) welded into the right hand; detailed flashlight model (body, head, brass bezel, neon lens, grip, amber switch) welded into the hand. Equipping the flashlight hides the axe, raises the right arm (torso-space pitch +48°, roll −14°) and bends the elbow (+44°), aims the arm with the camera pitch, adds idle breathing + walk-bob sway, and projects a real `SpotLight` (range 80, angle 58°, shadows on, warm colour) from a lens-tracking beam part aimed along the camera look (smoothed); brightness lerps 2.0 (day) → 9.0 (night). Verified live: hand at torso-space (1.23, 0.18, −1.40), lens (0.97, −0.04, −2.94), flashlight axis · torso-forward = 0.97, beam · camera-look = 1.000, spot brightness 9.00 at night, axe hidden; releasing restores the axe, hides the flashlight, turns the beam off and lets default arm animations resume.
- Rig support: works with classic Motor6D avatars (C0 offsets) **and** the new Avatar Joint Upgrade rigs used by this Studio (AnimationConstraint joints). For AnimationConstraint rigs the controller writes `Transform` during `Stepped` (the Animator rewrites rig attachments every step, and RenderStepped/Heartbeat writes are overwritten before the solver). Discovered and fixed during live testing.
- Tunables live on the controller instance: `shared.FrostboundClient.controllers.HandItemsController.tunables` (`holdPitch/holdRoll/holdYaw/holdElbow/swingUp/swingDown/axeGrip/flashlightGrip`). (Note: `shared` is per-VM, so use a client-side script/command-bar context, not the plugin.)

### 6. Hideout loot tier
- `GameConfig.Loot.TierRollCount.Hideout = { Min = 3, Max = 4 }` rolls; `TierWeights.Hideout = { Common 30, Uncommon 38, Rare 22, Epic 7, Legendary 2.2, Mythic 0.8 }` (Epic/Legendary/Mythic fall back down to Rare → CaveOre). 600 seeded rolls: only available items, every roll 3–8 total items, Flashlight/Uncommon/Rare/Common all appear, Hideout yields more Flashlights than Early. Live loot from `cache_08`: "وجدت: قماش، خشب ×2، خام الكهف ×4." (pack 3→5 slots).

### 7. Distant-area natural reset (`RegionResetService`, new)
- Every 1 s, any gatherable node, looted container or dead/displaced animal farther than `World.RegionResetDistance = 300` studs (flat XZ) from every player returns to its natural state: nodes full uses + prompt + regrown; containers unlooted + prompt + visuals; animals alive at home. Campfires are intentionally never reset (shared warmth stations). Exposes `Step(positions?)` for tests and `_totalResets`.
- Live verification: chopped+depleted `Tree_382` and looted `cache_08` (player 1,057 studs away) both reset — tree `Depleted=false`, `RemainingUses=4`, local regrow restored pivot Y 3.40 & transparency 0; crate `Looted=false`, prompt enabled.

### 8. Files changed in v0.4
- Shared: `GameConfig.lua` (v0.4.0: DayNight, World, Flashlight, Gather.Tree, Loot Hideout tier, Arabic labels/names, starter Flashlight), `ItemDefinitions.lua` (Arabic, +Flashlight, +label helpers).
- Server: `ResourceService.lua` (Trees folder, `ResetNode/GetNodes`, Arabic), `LootService.lua` (Hideout tier, `ResetContainer/GetContainers`, Arabic), `RegionResetService.lua` (new), `CampfireService.lua`, `InteractionService.lua`, `InventoryService.lua`, `CraftService.lua`, `FishingService.lua`, `WildlifeService.lua` (+`ResetAnimal/GetAnimals`), `SurvivalService.lua` (Arabic + boundary clamp), `WeatherService.lua` (day/night + Arabic), `Bootstrap.server.lua` (+RegionResetService, world-ready log).
- Client: `HUDController.lua`, `InventoryController.lua`, `WorldUIController.lua` (tree fall/regrow, wood chips, Arabic boards), `InteractionController.lua` (F flashlight, tree-chop hook), `AtmosphereController.lua` (new), `HandItemsController.lua` (new), `ClientBootstrap.client.lua` (controller order: HUD, Effects, Atmosphere, HandItems, Inventory, WorldUI, Interaction).
- Tools/tests: `src/tools/BuildM3.luau` (new world builder), `V04SelfTest.luau` (new), M1/DTE/M2 tests updated for Arabic strings, starter Flashlight, 27/21 catalog and the live `Trees` folder.
- Unchanged: `NetSchema.lua` (9 remotes, no new remotes), `EffectsController.lua`.

## v0.4 tests actually performed (2026-12-25)
### A. Automated harnesses (Server playtest; `ServerScriptService.Tests`, mirrored in `src/tests/`)
- **M1SelfTest — 69 passed, 0 failed** (starter kit now includes Flashlight; 4 used slots → 8 free; Arabic rate-limit/full-pack messages).
- **DTESelfTest — 71 passed, 0 failed** (Arabic phase/snap labels and Arabic Stoke/gather/sprint message checks).
- **M2SelfTest — 90 passed, 0 failed** (27 items / 21 available incl. Flashlight; Arabic messages across equip/gather/cook/craft/loot/hunt/fish/rate-limit).
- **V04SelfTest (new) — 36 passed, 0 failed** (day/night resolver across the full 420 s cycle incl. wrap; snapshot day fields at t=60 and t=300; RegionReset sweep with far/near nodes, containers, animals + total counter + no-players case; 600 Hideout rolls richer than Early and only available items; starter Flashlight equip/re-equip rejection/unequip/Arabic messages; Arabic labels, 9 Arabic recipe names, config presence).
- Total: **266 checks, 0 failed**.

### B. Live 1-client playtest (scripted via MCP + real F key input)
- **Bootstrap log**: "World ready: 713 gatherable nodes (trees + nodes), 6 campfires, 18 crates, 9 animals." + "Server bootstrap complete (v0.4.0-arabic, Arabic Kids World (M3-lite))." Console clean (no client/server errors).
- **HUD**: stageChip "الدورة 1 · نهار", temp "−8°م", stage "هدأة البرد", next "التالي: جوّ هادئ (−7°م) خلال 00:40", guide "هدفك: اذهب إلى شجرة واضغط زر الجمع لتقطيع الخشب.", pack "الحقيبة 2/12", stats rows "الصحة/الدفء/الجوع/الطاقة" with Arabic values & statuses, timer "المدة 08:20", buttons "ركض" + "كشاف".
- **Tree chopping end-to-end** (teleported 6 studs from Tree_382; triggered through the client RemoteEvent path after a real E press did not register from the tool context): 4 chops → RemainingUses 4→3→2→1→0, Depleted=true, prompt disabled, local fall animation (Tier1/Trunk transparency → 1.00, pivot Y 3.40 → 0.53), HUD wood "× 4", hint "جاهز لإشعال النار".
- **Fire lighting end-to-end**: teleported to village fire → Light → Lit=true, State=Lit, Fuel 50→90 s, smoke emitter + flames + PointLight enabled; HUD wood "× 2", warmth "دافئ 100", guide "أنت تتدفأ عند النار. انطلق لاستكشاف الغابة — راقب دفءك."; world board "نار القرية | مشتعلة · وقود 0:50 | prompt + أضف خشبًا (1 خشب)".
- **Hideout cache loot end-to-end**: teleported into hideout_08 (lean-to) → Loot cache_08 → Looted=true, prompt disabled, pack 3/12 → 5/12, toast "نجاح وجدت: قماش، خشب ×2، خام الكهف ×4."
- **Region reset end-to-end**: teleported 1,057 studs away → after the 1 s sweep cache_08 Looted=false + prompt enabled, Tree_382 Depleted=false / RemainingUses=4 / prompt enabled and regrew locally (pivot Y 3.40, transparency 0).
- **Flashlight pose/beam**: F → hold=1, ax hidden (tmod 1) / flashlight visible (tmod 0), hand torso-rel (1.23, 0.18, −1.40), lens (0.97, −0.04, −2.94), axis diff 0.97, beam·cameraLook 1.000, SpotLight enabled (brightness 2.0 day, 9.00 night, range 80, angle 58, shadows on), HUD button amber "مضاء"; F again → hold=0, beam off, axe visible, arm returns to the animated rest pose (hand 1.51, −0.89, −0.40).
- **Dynamic weather + day/night at ×40 dev clock**: saw Storm ("عاصفة ثلجية", −70 °C, "العاصفة تُضعف النار ×2.5 - قوّها بالخشب الصلب", Cycle 7, snow rate 239, FogEnd 412, ClockTime 18.65) → Tension/Dusk (Cycle 12, ClockTime 21.75) → Night/Storm (Cycle 22, "ليل", ClockTime 02:06, Brightness 0.54, FogEnd 225, snow rate … , flashlight brightness 9.00); dev badge "ساعة الاختبار ×40"; attribute reset to 1 and cleared from Edit-mode Workspace before saving.

### C. Bugs found & fixed during v0.4
1. `AtmosphereController`: statement starting with `(emitter :: any)` was an ambiguous-syntax compile error → replaced with a local `e`.
2. `ParticleEmitter.EmissionDirection` is an enum, not a Vector3 (AtmosphereController snow + BuildM3 smoke) → `Enum.NormalId.Bottom / Top`.
3. This Studio spawns avatars with the **Avatar Joint Upgrade** (`AnimationConstraint` + rig attachments, no Motor6D). `HandItemsController` initially found no joints (no axe/hand pose). Fix: support both joint technologies. Attachment edits are reset by the Animator every step, and `Transform` writes in RenderStepped/Heartbeat are overwritten before the solver; writing `AnimationConstraint.Transform` in `RunService.Stepped` is what the solver uses — verified numerically (hand/lens positions & axis). Hold angles were then tuned to 48°/44°/−14°.
4. `V04SelfTest` reset mock reused fresh tables per call (test bug) → shared tables; verified 36/36.
5. `BuildM3` stage-2 partial build after the EmissionDirection error → folders cleared and stage re-run.

### D. Known gaps / notes for the user
- This session could not display screenshots/images, so Arabic **glyph rendering and the exact look of the hand/flashlight pose were verified numerically & by text properties, not by eye** — please glance at the HUD/pack/boards and the flashlight grip when you play. If the grip feels high/low, tweak `holdPitch/holdRoll/holdElbow` in `HandItemsController.tunables`.
- The old `Mesh_AlpTrees4` meshes were deleted when the world was rebuilt (replaced by procedural giant trees); they are no longer in the saved place.
- Try the tree prompt with a real E press on your side: the MCP keyboard tool did not trigger the ProximityPrompt in this automated context (the prompt itself is enabled, correctly labelled "اقطع الخشب / الشجرة", and the server path for `Gather` on `tree_382` worked), so the E-key UI path is the one thing best confirmed manually.
- Hideout caches are one-per-hideout and reset by distance/time; hideouts are static shelters (roof + lantern + sign + cache), no beds or extra stations inside.
- No audio yet; Blender GLBs still un-imported; place is a local `.rbxl`; nothing published.
- Manual test checklist: (1) join → Arabic HUD, axe in hand; walk to a tree past the village edge → "اقطع الخشب" → wood rises and the tree falls after 4 chops; (2) with 2 wood press the village fire prompt → fire lights and warms; (3) press F (or the "كشاف" button) → flashlight in raised hand with a beam; at night it is clearly needed; F again returns the axe; (4) follow "مخبأ" signs to an igloo/lean-to/snow cave and loot "صندوق المخبأ"; walk >300 studs away and back → crate restocked and trees regrown; (5) walk to the rim (mountains + "حدود العالم" signs) → pushed back with a warning; (6) watch weather/light cycle with `workspace:SetAttribute("FrostboundDevTimeScale", 30)` on the Server (clear with nil afterwards).

## Approved v0.2 redesign (v0.3.0-dte, historical — see v0.4 notes above for what changed since)
### 1. Dynamic Threat Engine (WeatherService rewritten)
- Replaced the linear 6-stage timeline with endless **wave cycles** (`CycleOrder = Calm → Tension → Storm → Recovery`, 180/90/150/120 s = 540 s per cycle).
- Cycle 1 phase values: Calm 0 °C base 0.16 wind 0.00 struggle 1.00 heat 100 % · Tension −12 °C base 0.20 wind 0.45 struggle 1.15 heat 92 % · Storm "Blizzard" −30 °C base 0.25 wind 1.50 struggle 1.60 heat 78 % · Recovery −8 °C base 0.18 wind 0.15 struggle 1.00 heat 100 %.
- Escalation per completed cycle (capped, endless): ambient −7 °C (min −70), base loss ×1.12 (cap 0.80), wind chill +0.25 (cap 3.0), fire struggle +0.15 (cap 2.6). Wind direction (unit XZ vector) rotates 22° per cycle.
- Loss model: **exposed = base × (1 + windChill)**; **sheltered = base × (1 + windChill × 0.30)** — i.e. shelter strips 70 % of the wind-chill component, while the base cold still applies. (The blueprint's `windEffect 0.3` multiplied the whole loss; chosen model keeps fire/gear relevant and matches "ignore the wind-chill factor".)
- **Snap Freeze:** 20 % chance rolled once per cycle (`WeatherService:_ensureSnapRolled`); inside that cycle's Storm it starts 15 s in and lasts 70 s: label "Snap Freeze", ambient −14 °C, base loss ×1.30, wind chill +0.90, fire struggle ×1.35, fire heat 0.60, 6 s advance warning. Cycle 1 example: −44 °C, exposed 1.105/s, sheltered 0.559/s, fire struggle 2.16.
- Warnings/announcements: "Blizzard front in 30 s" toast at the end of Tension, "SNAP FREEZE in 6 s" toast, "SNAP FREEZE!" alert, phase-shift toasts with hint text, 1 s snapshot broadcasts + immediate push on phase/snap change.
- WeatherState snapshot (new shape): phaseId, phaseIndex, phaseCount, label, ambient, baseLoss, windChill, exposedLoss, shelteredLoss, isStorm, isSnapFreeze, cycleIndex, runElapsed, phaseRemaining, nextPhaseId/nextLabel/nextAmbient/nextIsStorm/nextWindChill/nextBaseLoss, warning, warningKind ("storm"/"snap"/"snap_active"), snapStartsIn, fireStruggle, fireHeat, windDirection, timeScale.
- Pure helper `WeatherService.ResolveTimeline(elapsed)` for tests; `GetWeather()` is also usable without `Start()`.

### 2. Adaptive Survival (SurvivalService rewritten)
- New **Stamina** (0–100): `maxStamina = 100 × (0.40 + 0.60 × hunger/100)` (hunger 0 → 40, hunger 50 → 70, hunger 100 → 100). Sprint drains 12/s, regenerates 8/s; hitting 0 sets `exhausted` (cannot sprint again until stamina ≥ 20). Freezing (Cold Level 2) clears the sprint intent and forces WalkSpeed 16. Walking/running still drains hunger at 1.5× (was 1.35×), moving detected via `Humanoid.MoveDirection` or horizontal root velocity.
- Sprint authority: client sends only a boolean intent (`RequestSprint` remote; Shift keys on desktop, RUN button in HUD for tap/click). Server decides, sets `Humanoid.WalkSpeed` (16 base / 22 sprint), owns stamina and exhaustion; intent refused with a toast while Freezing/exhausted.
- **Cold Levels** (warmth ≤ 50 / ≤ 20 / ≤ 0):
  - Level 1 **Chilled**: light camera shake + interaction speed −20 % → gathering cooldown, cooking duration and fishing cast duration are divided by 0.8 (verified 0.9→1.125 s, 3.0→3.75 s, 2.6→3.25 s).
  - Level 2 **Freezing**: sprint disabled + blurry/tinted vision.
  - Level 3 **Hypothermia**: only here does cold health drain begin — 1.5 health/s. Starvation (hunger 0) still drains 1.0/s; both stack to 2.5/s.
- **Grace period:** while Health < 15, warmth loss is halved (0.5×). Does not stop Hypothermia/starvation damage.
- Cold-level transition toasts (Chilled / Freezing / Hypothermia / "warm again" etc.); hunger warning hysteresis kept.
- Extended **PlayerState snapshot**: adds stamina, maxStamina, sprinting, exhausted, coldLevel (0–3), coldLabel, sheltered, frostOverlay (1 − warmth/100), shaking (coldLevel ≥ 1); status reflects cold levels ("Chilled"/"Freezing"/"Hypothermia"/"Hypothermia + Starving"…); warmthRate now carries the effective, shelter-adjusted loss.
- Death (unchanged policy): respawn at village after 3 s restores health/warmth/hunger/stamina/exhausted/coldLevel; WalkSpeed reset to 16.

### 3. Shelter logic (raycasts)
- `SurvivalService:_checkShelter(root)`: overhead ray up 14 studs (roofs, canopies, tree cover) OR horizontal ray 16 studs toward the upwind side (opposite `weather.windDirection`); own character excluded. No hit → exposed. Config `Weather.Shelter` (WindFactor 0.3, RaycastDistance 16, OverheadDistance 14, OriginHeight 1.6).
- Test seam `survival._shelterOverride` (true/false/nil) for deterministic unit tests.
- RaycastDistance was reduced 22 → 16 after live discovery that the village trail sign board at ~16.8 studs was making the spawn point "sheltered".
- HUD shows a "SHELTERED - NO WIND CHILL" badge while sheltered and the current phase has windChill > 0.05.

### 4. Fire storms + Hardwood
- `CampfireService` is now weather-aware: each tick reads `fireStruggle` / `fireHeat` from the weather snapshot. Unshielded lit fires burn fuel at `1 × struggle` and radiate `3.0 × heat` warmth/s (Blizzard 1.6×/0.78 → +2.34/s; Snap Freeze 2.16×/0.60 → +1.8/s). New station fields/attributes: `Struggle`, `Shield`, `Heat` (replicated for world UI).
- **Hardwood** item (26th catalog entry; 20 available; crafted at Workbench: Wood ×2 → Hardwood ×1; recipes now 9). New action **`Stoke`** (via `RequestInteract`; triggered from the pack UI when selecting Hardwood near a lit fire): consumes 1 Hardwood → +60 s fuel (cap 180 s) and +60 s Storm Shield (cap 120 s); while shielded the fire ignores storm struggle and keeps 100 % heat; rejected when the fire is unlit or both fuel and shield are full. World board shows "· STORM xN.N" / "· SHIELD m:ss". Fuel/lighting rules (2 Wood → 90 s, +45 s per Wood) unchanged.

### 5. Client visual/feedback (new EffectsController + rewritten HUD)
- **EffectsController** (new, client-only, driven by PlayerState fields): four-edge frost vignette overlay (UIGradient transparency driven by `frostOverlay`), `Lighting.ClientFrostBlur` blur (0 → ~13 at Freezing → ~24 at Hypothermia), `Lighting.ClientFrostTint` (desaturation/contrast/cool tint), camera shake via `Humanoid.CameraOffset` amplitude 0.06 / 0.12 / 0.2 studs by cold level; all smoothed in RenderStepped, shake decays to zero.
- **HUDController** (rewritten): weather card shows "CYCLE n - PHASE x/4", big ambient temperature, phase/Snap Freeze label, warning chip ("BLIZZARD FRONT", "SNAP FREEZE SOON", "SNAP FREEZE") and a context line (next phase countdown; "BLIZZARD in mm:ss - seek fire or shelter"; "Fires struggle xN.N - stoke Hardwood"; "SNAP FREEZE - fires struggle xN.N"; "SNAP FREEZE in mm:ss - take cover!"). Stats card grew to 4 rows: HEALTH, WARMTH (CHILLED/FREEZING/HYPOTHERMIA + real rate), HUNGER, **STAMINA** (SPRINTING/SPRINT LOCKED/EXHAUSTED/LOW/READY). Guide strip adds a Freezing hint (get behind cover / campfire, sprint locked). Cover badge on the right column. **RUN** button (bottom-right, 74 px, amber "RUNNING" while sprinting, warning ring when locked/exhausted) wired to `RequestSprint`.
- **InteractionController**: Shift (left/right) key hold → sprint intent; workbench prompt still opens pack locally; all prompts validated.
- **InventoryController**: selecting **Hardwood** shows "STOKE FIRE (HARDWOOD)" as its primary action; sends `RequestInteract("Stoke", nearestLitFireId)` when near a lit fire, otherwise a local warning toast. Tracks nearest lit fire id during its station proximity poll.
- **WorldUIController**: fire board status appends storm/shield info and listens to `Struggle`/`Shield` attributes; all other tags unchanged.
- **ClientBootstrap**: adds EffectsController and `RequestSprint`; controllers order: HUD, Effects, Inventory, WorldUI, Interaction.

### 6. Shared config / data changes
- `GameConfig.Version = "0.3.0-dte"`; new/changed blocks: Weather (Phases, CycleOrder, Escalation, SnapFreeze, Wind, Shelter), Survival (ColdLevels, Damage, Grace, Stamina, ActiveHungerMultiplier 1.5), Fire (HardwoodFuelSeconds 60, HardwoodShieldSeconds 60, MaxShieldSeconds 120, StormStruggleThreshold 1.05), Recipes (+hardwood, 9 total), Interaction.Actions (+Stoke). Old `Weather.Stages` timeline and `Fire` low-fuel/light/fuel values stay compatible where unchanged.
- `ItemDefinitions`: +Hardwood (Uncommon, Material, stack 10, value 12, Available) → 26 items, 20 available, 6 deferred.
- `NetSchema`: +`RequestSprint` (9 remotes total; created in the place's Remotes folder).
- `GAME_DESIGN.md`: §4 rewritten for the approved redesign (waves table, escalation, Snap Freeze, shelter, cold-debuff table, grace, stamina, storm fire + Hardwood); §5 lake unlock now reads "live ambient ≤ −25 °C"; §6 catalog notes 26 definitions (+Hardwood row).
- Unchanged files: ResourceService/CraftService/FishingService gained only the interaction-speed factor; LootService, WildlifeService, WorldUI tags, BuildM1/BuildM2 tools are untouched by the rework (no map rebuild needed).

## Tests actually performed (2026-12-23, DTE phase)
### A. Automated harnesses (Server playtest; stored in `ServerScriptService.Tests`, mirrored in `src/tests/`)
- **M1SelfTest — 69 passed, 0 failed** (weather-stage section removed; survival section rewritten for DTE: calm −0.16/s, moving hunger 1.5×, blizzard exposed 0.625/s vs sheltered 0.3625/s, grace −0.08/s, Chilled/Freezing no health loss + interaction speed 0.8, Hypothermia 1.5/s at warmth 0, hypothermia+starvation 2.5/s, max stamina 99.94/69.94/40 with hunger, sprint 12/s & WalkSpeed 22, Freezing lock, exhaustion lockout/clear, +3/s fire, no stack, lethal hypothermia death/respawn fields restored; all earlier inventory/campfire/gather/rate-limit checks retained).
- **DTESelfTest (new) — 71 passed, 0 failed**: cycle = 540 s; phase boundaries 10/180/270/420/540/1080 s; cycle-1 phase values (incl. exposed/sheltered losses, fire struggle/heat); Blizzard warning at Tension end; cycle 2 & 3 escalations (−37/−44 °C, base 0.28/0.3136, wind 1.75/2.0, struggle 1.75/1.9); caps at cycle 30 (−70 °C, 0.80, 3.0, 2.6); wind rotation 22°; Snap Freeze window (no snap at storm start, 5 s warning with snapStartsIn 5, active values −44 °C/2.4/0.325/1.105/0.559/2.16/0.60, ends after 70 s); seeded 20 000-cycle chance within 18.5–21.5 %; exposed vs sheltered survival sims; grace; cold levels 1/2/3 and thresholds; hypothermia+starvation; stamina-hunger link; sprint/WalkSpeed/Freezing lock/exhaustion; sprint-intent validation (non-boolean, accept, release, refused when Freezing); raycast shelter with real parts (open ground false, wall 10 studs upwind true, wall downwind false, roof overhead true, roof removed false); chilled gather cooldown 1.125 s, chilled cooking 3.75 s, chilled fishing cast 3.25 s; fire burn calm 5 s/5 fuel, Blizzard 5 s/8 fuel & heat 0.78, heat gain +2.34/s, Stoke without Hardwood rejected, Stoke +60 s fuel/60 s shield, shielded burn 1×/heat 1.0/+3.0/s, shield expiry returns to struggle, Snap Freeze burn 2.16×/10.8 fuel/heat 0.6/+1.8/s, Stoke restores, max-stoke rejection without consuming Hardwood, Stoke on Out fire rejected.
- **M2SelfTest — 90 passed, 0 failed** (updated for 26 items/20 available/9 recipes/Hardwood, DTE `baseLoss` stages, and new insulated-coat numbers −1.2 vs −1.6 per 10 s calm exposure).
### B. Live 1-client playtests (scripted via MCP; plus real keyboard input for movement)
- **Wave cycle at ×30 dev clock**: HUD moved through CYCLE 1 Calm (0 °C) → Rising Wind (−12 °C, cooling −0.23/s sheltered) → Blizzard → **Snap Freeze** (−44 °C, "SNAP FREEZE", "fires struggle x2.2", cooling −0.56/s) → Blizzard → Cold Ebb (−8 °C, −0.19/s) → CYCLE 2 Calm (−7 °C) → Tension (−19 °C) → Blizzard → Snap Freeze (−51 °C, x2.4) → Cold Ebb (−15 °C). Toasts observed: Rising Wind shift, "Blizzard front in 30 seconds…", "SNAP FREEZE in 6 seconds!…", "SNAP FREEZE! Wind chill surges, fires struggle…", Blizzard/Cold Ebb/Calm shift messages. `TEST CLOCK x30` badge shown.
- **Live escalation stress**: the untouched 1× server ran into CYCLE 8 Blizzard (−70 °C, capped) showing sheltered cooling −1.05/s = base 0.552 × (1 + 3.0×0.3) — matching the config formulas live.
- **Live cold visuals/HUD**: at warmth 0 the HUD showed warmth "HYPOTHERMIA -0.73/s 0", health "LOSING 1.5/s 85", stamina "SPRINT LOCKED 85", cover "SHELTERED - NO WIND CHILL", guide "Freezing! Get behind cover…", `ClientFrostBlur.Size = 24.0`, `ClientFrostTint.Saturation = −0.28`, `Humanoid.CameraOffset` magnitude ≈ 0.12 (shake active).
- **Live sprint (real W-key hold + RequestSprint)**: while moving → `sprinting=true`, `WalkSpeed=22`, stamina 76.56 → 64.39 over 1.3 s (12/s), HUD STAMINA "SPRINTING", RUN button "RUNNING" amber; max stamina 88.58 with hunger ≈ 81 % (hunger-stamina link live); after release → `sprinting=false`, `WalkSpeed=16`, stamina 64.39 → 72.39 (+8/s), HUD "READY"/"RUN".
- **Live Hardwood chain**: gather ×4 (Wood 4) → craft hardwood at workbench (Wood 2, Hardwood 1) → Light (2 Wood) → Stoke → fire attributes `Lit, Fuel 149, Shield 59, Struggle 1, Heat 1`; board "LIT - 2:29 fuel · SHIELD 0:59"; prompt "Fire is fully stoked"; toasts "Village Campfire is lit (1:30 of fuel)." / "Stoked Village Campfire with Hardwood: +60 s fuel, storm shield 1:00."; standing 4 s at the shielded fire → "WARMED", rate +3.0/s, warmth 100.
- **Live shelter contrast**: at open ground (60, 60) `sheltered=false` and cover badge empty (Calm, windChill 0); at (−4.5, 31.5) under the user-added tree canopy `sheltered=true`; cover badge "SHELTERED - NO WIND CHILL" appeared during wind-chill phases.
- **Bugs found & fixed during the phase**: (1) RaycastDistance 22 caused the village trail sign to shelter the spawn → set to 16 and re-ran DTE (71/0); (2) three harness arithmetic expectations ignored the 1 s hunger drain feeding max-stamina (99.94 / 69.94 / 87.91) → corrected; (3) a test-script attempt to move the character with `Humanoid:Move` from the command bar is overridden by the default PlayerModule — real keyboard input was used instead (server-side `MoveDirection`/velocity are confirmed to replicate in real play).
- **Known harness caveats**: the Studio copies of the test modules are identical in checks to `src/tests` (check-call counts equal: 70/91/72) but omit some comment lines.

## Not yet verified / remaining gaps
- A real **2-player** session for M2/DTE (shared fire/crate/single-claimant logic verified with mocks; live tests are 1 client).
- Mobile/touch: RUN button placement vs the Roblox jump button and the pack panel fit are untested on a device; Shift sprint is desktop-only (button works for tap/click).
- Visual review by a human is still required for the new overlays/blur/shake, weather card layout, and the 14 user-added giant tree meshes (one overlaps the spawn/canopy).
- **Wolves** (the stated reason for the stamina-hunger link) are not implemented yet — planned with wildlife expansion (M3/M4).
- Hardwood currently comes only from a Workbench recipe (Wood ×2 → Hardwood); no world loot-table entry or gathering node yet.
- The lake −25 °C unlock / lab −40 °C thresholds are documented in the GDD but the map systems for them are M3.
- Snap Freeze in live play was seen twice in three cycles (chance); the 20 % roll is statistically verified by the 20 000-cycle seeded test.
- Blender GLBs remain un-imported (place unpublished → no Open Cloud asset permissions); place is still a local `.rbxl`; no audio yet.

## Suggested improvements (not applied – need approval)
- Add wolves to the hunting forest (will make hunger→stamina→escape matter directly) once M3 wildlife/hunting expands; consider a sprint-only "stagger" when Chilled.
- Add Hardwood to crate loot (Uncommon pool) and/or a deadwood gathering node so storms don't force a workbench trip.
- Sort/clean the 14 `Mesh_AlpTrees4` models into `Workspace.Map/Forest` and verify they do not collide with the spawn or existing trees; consider removing duplicates.
- Optionally show the current wind direction on the HUD when exposed (arrow text like "WIND: NW") so the shelter raycast is readable.

## Manual test checklist for the DTE update (run with the M1/M2 lists)
1. Start a playtest, open the pack (Tab/PACK card) and confirm STAMINA row + RUN button exist; hold Shift while walking → runs at the higher speed (stamina drains ~12/s, button turns amber "RUNNING"); release → walks again and stamina refills (+8/s). Let stamina hit 0 → "Out of breath", cannot sprint until the bar passes ~20.
2. Watch the weather card through one full cycle (9 min at 1×, or set `workspace:SetAttribute("FrostboundDevTimeScale", 30)` in the Server command bar for ~18 s cycles): Calm → Rising Wind (wind chill starts, cooling rate rises) → "BLIZZARD FRONT" warning → Blizzard (next line "Fires struggle x1.6 - stoke Hardwood") → Cold Ebb → next cycle is 7 °C colder.
3. During a Blizzard or Snap Freeze, stand at the village fire without Hardwood: note it burns faster (fuel drops >1/s) and warms less (+2.34/s in a Blizzard). Select Hardwood in the pack near the lit fire → "STOKE FIRE (HARDWOOD)" → board shows "· SHIELD 0:59", fuel burn returns to 1/s and warming returns to +3.0/s; shield expires after 60 s.
4. Stand in the open during Rising Wind/Blizzard: cooling rate is the exposed one (e.g. 0.29 / 0.625/s). Stand with a wall/cabin upwind or under a roof/canopy: badge "SHELTERED - NO WIND CHILL" and cooling drops to the sheltered rate (0.227 / 0.3625/s).
5. Let warmth fall below 50 → "CHILLED" (screen shakes slightly; gathering/cooking/fishing visibly slower by ~20 %); below 20 → "FREEZING" (sprint locked, blurry tinted view, no health loss); at 0 → "HYPOTHERMIA", health drains 1.5/s. Recover by a fire and confirm the "warm again" toast and clear visuals.
6. At health below 15, confirm warmth drops at half speed (grace period) while hypothermia damage still applies.
7. Report anything that fails/differs; then M3 (five zones, six fires, lake −25 °C unlock, route signs, traversal/mobile controls) starts.
Automated checks (Server playtest command bar):
`print(require(game:GetService("ServerScriptService").Tests.M1SelfTest))`, `.Tests.DTESelfTest`, `.Tests.M2SelfTest`.

## How to work with this project in future sessions
- Tuning lives in `ReplicatedStorage.Shared.GameConfig` and `ItemDefinitions`; keep `src/` and Studio in sync.
- Weather engine: `WeatherService` (waves/escalation/snap) → snapshot → `SurvivalService` (warmth/stamina/cold levels), `CampfireService` (struggle/shield/heat), HUD/Effects.
- `src/tools/BuildM1.luau` / `BuildM2.luau` rebuild the map (no DTE map changes were needed).
- Tests: `ServerScriptService.Tests.{M1SelfTest, DTESelfTest, M2SelfTest}` + `src/tests/`.
- Save via `save_place` (local file `Place1.rbxl`).
- Dev clock: `workspace:SetAttribute("FrostboundDevTimeScale", 30)` inside a Server playtest (Studio only); clear with `nil`.

## Open decisions
- What to do with the 14 added `Mesh_AlpTrees4` models (keep as forest? they are huge ~100 studs tall and cover the spawn).
- Whether "Stoke" should also be available as a second fire prompt (currently via the pack UI only) and whether Hardwood should drop from crates.
- Confirm the shelter formula (wind-chill-only ×0.30) vs the literal blueprint (whole loss ×0.3).
- Whether to add wolves in M3 (stamina-hunger link) or keep them for M4 events.
- Everything previously open (publishing, Blender import, PvP/classes/stash, persistence/leaderboards, monetization stance).

## Next task
User runs the DTE/M2/M1 checklists and reports issues; then **M3 – Map progression**: five zones (village, hunting forest with wolves, frozen lake with −25 °C island unlock, radio tower, caves), six fire stations, route signs, traversal/mobile controls, and Blender asset import if the place is published.
