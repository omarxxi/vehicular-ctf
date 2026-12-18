# ADR-001: Pulled-Back Tactical Camera, Fog of War, 1000 HP Scale, Flag Building & Rules Lock-In

- **Status:** Accepted (Milestone 2.5 — `v0.2.5`)
- **Date:** 2026-12-18
- **Supersedes:** `001-tactical-camera-fow-and-neutral-nodes.md` (consolidated lock-in)

---

## Decisions

1. **First-Person View (FPV) Formally Discarded:**
   - The game commits permanently to a **pulled-back angled overhead tactical camera** (`TacticalCamera`, default height `38.0m`, clamped `[26.0m, 56.0m]`) with an outer terrain apron framing the `48×32` playable grid.
2. **Fog of War & Per-Vehicle Vision Radii:**
   - Per-team `FogOfWarManager` conceals enemy vehicles and mines outside friendly vision circles:
     - `jeep`: `34.0m` (widest FOV, fast scout & flag carrier)
     - `helicopter`: `30.0m` (air scout & sole mine clearer)
     - `tank`: `24.0m` (all-rounder combatant)
     - `asv`: `18.0m` (narrowest FOV, heaviest siege breacher)
     - Friendly Base Turrets: `32.0m`; Captured Central Radar: `48.0m`; Captured Firing Towers: `30.0m`.
3. **1000 HP Reference Scale & Weapon-vs-Target Damage Matrix:**
   - Replaces legacy `1 HP` / `220 HP` scale with a unified **1000 HP reference scale** + percentage armor mitigation (`effective_dmg = base_dmg * weapon_vs_armor_mult * (1.0 - armor_percent)`):
     - `jeep`: **180 HP**, **5% armor** (`armor_percent = 0.05`)
     - `helicopter`: **220 HP**, **10% armor** (`armor_percent = 0.10`)
     - `tank`: **750 HP**, **35% armor** (`armor_percent = 0.35`)
     - `asv`: **1000 HP**, **50% armor** (`armor_percent = 0.50`)
4. **1200 HP Destructible Flag Building Gate:**
   - Each team's flag is locked inside a destructible **`1200 HP` Flag Building**. Destroying that building exposes the flag so **only the enemy Jeep** (`can_carry_flag == true`) can pick it up and return it.
5. **Jeep Water Float (`water_speed_multiplier: 0.30`):**
   - The Recon Jeep can cross deep-water channels in float mode at **`30%` of land speed** (70% slower, configurable via `water_speed_multiplier` in `data/vehicles/jeep.json`) with a visual pontoon indicator under `VisualRoot`.
6. **Mode-Specific Bridge Destruction Rule:**
   - **`1P vs CPU`:** Destructible bridges **enabled** for strategic route denial.
   - **`2P Split-Screen`:** Destructible bridges **disabled** (`is_invulnerable = true`) so local couch PvP stays fast and never bogs down into bridge-stall stalemates.
7. **Driver Bailout (Reserved Contract for Milestone 3):**
   - When implemented in M3, an ejected pilot/driver has **`1 HP`**, can capture neutral Radar/Firing Towers (`25.0s` hold) and enter friendly Resupply Bays to deploy a new vehicle, and **strictly cannot carry the flag** (`can_carry_flag = false`).
