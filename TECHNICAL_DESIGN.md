# Technical design — suggested, not existing code
Luau / Roblox Studio. Adapt to existing project structure. This package does not install a toolchain or contain executable scripts. Consult current Roblox docs when implementing APIs or platform-specific service behavior.

## Suggested structure (Roblox instance hierarchy)
```text
ReplicatedStorage/
  Shared/
    GameConfig, ItemDefinitions, Types, NetSchema
  Remotes/
    RequestInteract, RequestCraft, RequestEquip, RequestUse, RequestExtract
    PlayerState, WeatherState, EventState, Notification
ServerScriptService/
  Bootstrap.server
  Services/
    RunServiceAdapter, WeatherService, SurvivalService
    InventoryService, CampfireService, ResourceService
    WildlifeService, LootService, CraftService, EventService
    ExtractionService, ScoreService, ProfileService
ServerStorage/
  Templates/ (original or authorized assets)
Workspace/
  Map/ (Village, Forest, Lake, Tower, Caves, LabLandmark)
  FireStations/, ResourceNodes/, LootSpawns/, ExtractionZones/
StarterPlayer/
  StarterPlayerScripts/
    ClientBootstrap.client, Controllers/
StarterGui/
  SurvivalHUD, InventoryUI, RunResults
```
Use project convention for Rojo filenames if Rojo is installed. Avoid name confusion with Roblox's built-in RunService.

## Authority and lifecycle
Each match: Lobby → Active → Ending → Closed. Weather stages are server-controlled; stage changes signal map routes, loot tables, events and HUD. Per-player run status: Active → (Downed optional) → Dead or Extracting → Extracted; define cancel/failure transitions. Use one server-owned run ID and per-player transaction ID.
Server holds canonical stats/inventory and validates intents. Client HUD observes replicated snapshots/deltas; interpolate visuals only. Run a server simulation at a configurable fixed tick (~1 s) and compute elapsed time from authoritative clock; avoid one render loop per fire or player. Use actual elapsed delta with reasonable clamping and catch-up behavior. Centralize cleanup on player leave/match end.
Collection tags/attributes may identify map instances; never trust client-sent instance ownership or distance. Station config: station ID, world anchor, heat radius, current fuel, cap. Server marks interaction availability; client shows prompts.

## Remote and transaction contract (conceptual)
- RequestInteract(action, targetId): allowlisted action (Gather, Light, Fuel, Loot, Fish, Cook, Repair); server validates active run, alive state, actual target, distance, cooldown, tool/materials, line-of-sight where appropriate.
- RequestCraft(recipeId), RequestUse(itemId), RequestEquip(itemId): validate item ownership, recipe/workstation requirement, capacity, state. Reject invalid/negative quantities; derive amounts on server.
- RequestExtract(zoneId): validate open window, proximity, active player, uninterrupted duration and server clock. Only one active attempt. Lock/finalize exactly once by unique transaction ID.
- PlayerState: own health/warmth/hunger, inventory snapshot or versioned deltas, score estimate; WeatherState: stage, ambient, server clock, next shift; EventState: event type/location/deadline; Notification: readable success/error.
Apply per-player rate limits. Avoid trusting client position alone or allowing client-selected loot rarity/count, score, run duration or item value. Bound IDs and payload lengths; reject malformed, unknown, excessive requests. Keep authoritative loot rolls server-only. Avoid exposing other users' private inventory.
Atomic within match: check availability → reserve/consume → grant → record → acknowledge, with rollback or retry on failure. Avoid yielding between checks and critical state mutation unless protected.

## Proposed persistence schema
```text
Profile { schemaVersion, xp, bankedResources, unlockedBlueprints,
          collection, cosmetics, personalBest, weeklyBestByPeriod,
          recentCommittedRunIds, updatedAt }
RunRecord { runId, playerId, entryAt, status, eligibleLoot,
            scoreComponents, stage, extractionTransactionId }
```
Persistence should use server-side, version-aware update operations with bounded retry/backoff, migrations and test/studio-safe data separation. Maintain idempotency in profile commit; leaderboard updates can be retried separately without duplicate reward. Bound recent IDs with a safe retention policy; design for replay and partial-write failures before enabling live persistence. Save confirmed results only after commit; failure path tells the player pending/not saved and allows controlled retry. No hard-coded credentials or production resets. Clarify offline/disconnect policy in the implementation before release.

## Performance
Prototype with simple collision geometry, reusable assets, distance-aware effects and small NPC limits. Avoid constantly replicating per-frame survival data. Profile actual clients and lower-end mobile before adding high-density snowfall, lighting or NPCs. Use pooling only if measurements justify it. Keep visual blur and snow density adjustable, signs visible.

## Configuration groups
WeatherStages, TimeScale(dev only), SurvivalRates, Fire, HungerFood, InventoryLimits, RarityTables, Recipes, Wildlife, EventIntervals, ZoneGates, Extraction, ScoreWeights, Persistence, Accessibility. All proposed values in GDD should live here and be easy to tune.
