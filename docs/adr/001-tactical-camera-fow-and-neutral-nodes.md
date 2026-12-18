# ADR-001: Pulled-Back Tactical Camera, Fog of War, Per-Vehicle Vision & 25s Neutral Capture Nodes

- **Status:** Accepted (Milestone 2.5 — `v0.2.5`)
- **Date:** 2026-12-18
- **Decision Makers:** Project Lead & `@orchestrator`

---

## Context
Early Milestone 2 playtesting on `map_01_coastal_bastion` evaluated whether vehicular combat should support a First-Person View (FPV) cockpit camera versus an angled overhead tactical camera. In an asymmetrical CTF game with 1-hit Jeeps, hidden landmines, destructible bridges, and local 2P split-screen:
1. FPV obscures spatial awareness of flanking mines, turrets, and bridge bottlenecks, and degrades readability in local 2P split-screen.
2. Without Fog of War (FoW), a pulled-back camera gives omniscient visibility of enemy vehicle swaps and Jeep flag routes, reducing stealth and scouting tension.
3. Mid-map lanes lacked secondary strategic objectives to contest between flag runs.

## Decision
1. **Formally Discard First-Person View (FPV):** The game commits permanently to a **pulled-back angled overhead tactical camera** (`TacticalCamera`, default height `38.0m`, clamped `[26.0m, 56.0m]`) with an outer terrain apron framing the `48×32` playable grid.
2. **Per-Vehicle Fog of War Vision Radii:** Every vehicle defines a `vision_radius` in `data/vehicles/<id>.json` creating an explicit scout-vs-armor tradeoff:
   - `jeep`: `34.0m` (widest FOV, fragile 1-hit scout & flag carrier)
   - `helicopter`: `30.0m` (fast air scout & sole mine clearer)
   - `tank`: `24.0m` (balanced combatant)
   - `asv`: `18.0m` (narrowest FOV, heaviest siege armor)
   - Friendly base turrets provide `32.0m` vision.
3. **25-Second Neutral Capture Objectives:** Maps include neutral mid-map strategic nodes (`CaptureNode`) requiring **25.0 seconds** of uncontested hold inside the capture ring:
   - **Central Sonar/Radar Station:** Grants `48.0m` vision radius through Fog of War.
   - **Opposing Mid-Lane Firing Towers (×2):** Each grants `30.0m` vision radius and auto-fires on enemy vehicles in range.

## Consequences
- **Positive:** Stronger tactical readability in both `1P vs CPU` and `2P Split-Screen`; reinforces Jeep scouting value; creates mid-map skirmishes over Radar/Towers; lightweight circle-based FoW scales cleanly to Android (Phase P7).
- **Schedule Impact:** Absorbed into Milestone 2.5 (`v0.2.5`) prior to Phase 3 map/AI expansion. No breaking changes to `VehicleBase` or `VisualRoot` contracts.
