# Progress Log

Checkpoint tracker for **Vehicular CTF**. Update at the end of every phase or milestone PR.

| Phase | Planned Hours | Actual Hours | Open / Closed Issues | CI Status (Win / Android / macOS) | Balance / Playtest Notes |
| --- | --- | --- | --- | --- | --- |
| **P0:** Repo, CI & Charter | 6–10 | 1 | 0 / 1 | **PASS** / Deferred (P7) / Deferred (P7) | Complete (`PR #1` merged into `develop`). Repo skeleton, `AGENTS.md`, charter, Godot 4.8 config, and CI green. |
| **P1:** Spec & Map Design | 8–12 | 1 | 0 / 1 | **PASS** / Deferred (P7) / Deferred (P7) | Complete (`PR #2` merged into `develop`). `SPEC.md`, `ARCHITECTURE.md`, `DATA_SCHEMA.md`, `MAP_DESIGN.md`, `MILESTONES.md` approved. |
| **P2 (M1):** Core 4-Unit Modules | 20–25 | 2 | 0 / 4 | **PASS** / Deferred (P7) / Deferred (P7) | **Complete (`develop @ 55dd790`).** All 4 swarm streams (`PR #5`, `PR #7`, `PR #6`, `PR #4`) merged cleanly with zero conflicts. |
| **P2 (M2):** Playable Vertical Slice | 10–15 | 1 | 0 / 1 | **PASS** / Deferred (P7) / Deferred (P7) | **Complete (`PR #8`, `v0.1.0`).** Wired `src/main.tscn`/`src/main.gd`, pause/post-match UI, headless smoke test, and Windows `x86_64` export artifact. |
| **P2 (M2.5):** Tactical UI, FoW, 1000 HP & Audio Overhaul | 10–15 | 2 | 0 / 2 | **PASS** / Deferred (P7) / Deferred (P7) | **Complete (`PR #10`, `v0.2.5`).** ADR-001 (1000 HP scale, armor %, weapon damage matrix, 1200 HP Flag Building, Jeep `0.30x` water float + pontoons, 1P/2P bridge destructibility rule, M3 Driver Bailout contract), Music Modes, C&C dashboard, FoW, 25s Radar/Towers, Announcer, and UnitLostOverlay skull/laugh. |
| **P2 (M2.6):** Controls, 2P HUD, Lighting & Combat Stabilization | 8–12 | 4 | 0 / 5 | **PASS** / Deferred (P7) / Deferred (P7) | **Complete (`PR #11`–`PR #15`, `v0.2.6`–`v0.2.6.4`).** 1P KB/M mouse aim, 2P shared KB, P1/P2 gamepad separation, 2P HUD fix, `day`/`dusk`/`night` lighting + seamless water, swept anti-tunneling projectiles (no self-hit), 12m tall Helicopter/Ground `ResupplyBay`, billboarded `1200 HP` Flag Building HP bar + hit flash, intact-bridge water-blocker bypass + Jeep abyss clamp, rebalanced 1000 HP damage scale, `110 deg/s` Tank turret + Jeep mouse aim, Tier 1 (`800 HP`, `60m`) & Tier 2 (`1000 HP`, `68–74m`) ground+AA projectile towers, and FoW-fair multi-vehicle `BotBrain`. |
| **P3:** AI, Split-Screen & Sound Hooks | 30–40 | 0 | 0 / 0 | — / Deferred (P7) / Deferred (P7) | Pending Map 2 (`map_02_canyon_run`), AI pathfinding polish, and populated CC0/PD `.ogg`/`.wav` audio assets. |
| **P4:** MVP Playtest & Balance Gate | 10–15 | 0 | 0 / 0 | — / Deferred (P7) / Deferred (P7) | Pending playtest balance tuning in JSON and Windows MVP Alpha (`v0.4.0`). |
| **P5:** 8-Unit Roster Expansion | 40–55 | 0 | 0 / 0 | — / Deferred (P7) / Deferred (P7) | Pending Submarine, Jet, Jetpack Trooper, Mecha + deep-water/air counter balance. |
| **P6:** Assets, VFX & Audio Pass | 30–45 | 0 | 0 / 0 | — / Deferred (P7) / Deferred (P7) | Pending low-poly `.glb` models, textures, particle VFX, and final `.ogg`/`.wav` audio. |
| **P7:** QA, Android & macOS Ports | 25–40 | 0 | 0 / 0 | — / Pending / Pending | Pending mobile touch/UI scaling, Android & macOS export presets, and `v1.0.0` release. |
