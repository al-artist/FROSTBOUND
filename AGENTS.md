# FROSTBOUND — Agent instructions

## Mission
Build an original Roblox multiplayer survival-extraction experience based on the included design. The hook is that colder weather unlocks better opportunities while making survival harder. Preserve this central trade-off.

## Read first
- GAME_DESIGN.md: product requirements and proposed defaults.
- DEVELOPMENT_PLAN.md: milestones and acceptance tests.
- TECHNICAL_DESIGN.md: suggested architecture and security.
- References/VISUAL_GUIDE.md and MAP_LAYOUT.png: art direction and topology.
- PROJECT_STATE.md: current confirmed state.

## Working rules
- Inspect existing files and tooling before writing. Do not assume Rojo, plugins, or any live Studio connection is installed. If needed, provide exact manual Studio setup steps and mark them pending. Do not claim to have run Studio unless actually tested.
- If an existing project is present, respect its conventions; do not delete, overwrite or regenerate unrelated files.
- Implement one milestone at a time. Start with M0/M1; no advanced systems before the core loop works. Use Luau and Roblox-native primitives where practical. Prefer simple graybox parts over heavy assets initially.
- Keep server authority over inventory, stats, loot, score, time, crafting, drops, and extraction. Client sends intent, not authoritative values. Validate types, distances, rate limits, ownership, state and transaction outcomes.
- Use shared configurable constants, modular services, clear names and typed Luau where useful. Avoid hard-coded tuning scattered across scripts.
- Keep interfaces readable on PC and mobile; support touch interactions and color-independent feedback.
- Use original art and licensed/authorized assets only. No copied specific game map, UI or assets; no monetization required for MVP.
- Do not install dependencies, publish, change live production data, enable paid services, or make destructive changes without explicit approval.
- Explain each completed step to the user in concise Arabic, provide paths and exact Studio steps, and report what was actually tested, remaining gaps, and next action.
- After each milestone update PROJECT_STATE.md with changes, verified results, blockers, and next step. Record any design deviations and reasons. Keep this document and the GDD in sync if the user approves a design change.
- Do not silently mark acceptance criteria passed. If Studio is unavailable provide a manual test checklist and mark untested items.
