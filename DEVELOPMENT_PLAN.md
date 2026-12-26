# Development roadmap — implement in order

Use graybox geometry and placeholder assets first. Every milestone ends with a Studio playtest or an explicit manual checklist if Studio is unavailable. Do not mark a milestone complete merely because code was created.

| Milestone | Deliverable | Acceptance |
|---|---|---|
| M0 – Setup | Inspect project, choose existing workflow or Studio-only/Rojo if explicitly available, initialize shared config, skeleton, test checklist | Clean baseline launches, no unrelated changes, user understands sync/setup |
| M1 – Core survival | Graybox village/forest, weather clock, server health/warmth/hunger, 2 fire stations, wood gathering, HUD | Player warms only near lit fire, fuel burns, stats clamp, cold escalates, two clients share fire but not inventory, invalid requests rejected |
| M2 – Food/loot | Hunting/fishing, cooking, containers, equipment, inventory/crafting | Gather → cook → eat restores hunger; server enforces quantity/stack/proximity; no double-claim; 25 item definitions introduced progressively |
| M3 – Map progression | Five playable zones, landmarks, six fire stations, route signs, -25°C lake unlock | Traversable paths, island inaccessible until unlocked, reasonable travel times and mobile controls, storms don't trap player |
| M4 – Dynamic events | Supply drop, lost train cache, legendary hunt | At most one major event; warnings, timers, valid spawns, expiry and rewards work; no duplicate claims; solo team variants |
| M5 – Extraction/score | Beacon window, carry vs bank, score and results | Early and later extractions work, overlapping/invalid attempts rejected, death/disconnect handled, no AFK farming, no duplicate payout |
| M6 – Persistence & ranking | Versioned profile, weekly/overall scores, safe retries, save feedback | Rejoin restores banked values, retry same run ID doesn't double-pay, offline/error mode communicates pending status, weekly rollover tested in dev |
| M7 – Polish & test | UI pass, onboarding, audio/lighting/low-poly art, mobile and multiplayer performance | First-time user can complete loop without explanation; PC/mobile readable; 1, 2, and target 12 player sessions tested where feasible |
| M8 – Expansion | Lab, cave discoveries, classes, base, collection, additional events | Each expansion independently tested; only after MVP loop proves enjoyable |

## First playable vertical slice (M1)
1. Establish server and shared config with adjustable/accelerated test clock.
2. Build graybox spawn and simple wooded area with two fires, a wood node and signage.
3. Implement server-owned clock/stats and replication to client HUD.
4. Implement wood inventory minimal data structure, gathering and fuel interactions.
5. Verify one player can gather wood → light fire → regain warmth → leave and cool → repeat.
6. Test 2 clients with shared fires and separate stocks, distant and rapid requests.
7. Update PROJECT_STATE.md and present results before M2.
No advanced persistence, paid integrations, complex terrain or large asset downloads in M1.

## Playtest questions
- Is there a useful choice every 2–5 minutes?
- Does leaving the fire feel rewarding rather than arbitrary punishment?
- Can players reliably find heat during a storm?
- Does each temperature tier unlock something exciting?
- Are early deaths understandable? Is solo viable? Is teamwork helpful?
- Can a first-time player reach extraction? Do they understand what is lost?
- Is the best score route active and varied, not camping or repetitive exploits?

## Test matrix
- Solo + 2 client simulation + target 12-player session.
- Warmth/hunger boundaries and simultaneous damage; fuel cap and extinction.
- Remote intent invalid types, spam, distant actions, nonexistent IDs, forged score/loot.
- Concurrent container claim/crafting/fire refill.
- Stage changes, missing path or spawn, event overlap and expiration.
- Extract/leave/death exactly around window close, repeated request, save failure/rejoin, duplicate run commit.
- Mobile controls, HUD overlaps, readable indicators in blizzard, lower graphics settings, streaming if enabled.
- Verify tuning with accelerated test clock, then actual real-time session; don't ship development controls to live users.

## Release gate
All M1–M7 core tests documented; known issues listed and triaged. Treat the 25-item catalog, times, drop probabilities and map scale as tunable proposals, not immutable requirements.
