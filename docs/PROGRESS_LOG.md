# Progress Log

Checkpoint tracker for **Vehicular CTF**. Update at the end of every phase or milestone PR.

| Phase | Planned Hours | Actual Hours | Open / Closed Issues | CI Status (Win / Android / macOS) | Balance / Playtest Notes |
| --- | --- | --- | --- | --- | --- |
| **P0:** Repo, CI & Charter | 6–10 | 1 | 0 / 1 | **PASS** / Deferred (P7) / Deferred (P7) | Complete (`PR #1` merged into `develop`). Repo skeleton, `AGENTS.md`, charter, Godot 4.8 config, and CI green. |
| **P1:** Spec & Map Design | 8–12 | 1 | 0 / 1 | **PASS** / Deferred (P7) / Deferred (P7) | Complete (`PR #2` merged into `develop`). `SPEC.md`, `ARCHITECTURE.md`, `DATA_SCHEMA.md`, `MAP_DESIGN.md`, `MILESTONES.md` approved. |
| **P2 (M1):** Core 4-Unit Modules | 20–25 | 2 | 0 / 4 | **PASS** / Deferred (P7) / Deferred (P7) | **Complete (`develop @ 55dd790`).** All 4 swarm streams (`PR #5` maps/CTF, `PR #7` vehicles/input, `PR #6` camera/UI/AI/audio, `PR #4` headless tests & CI) merged cleanly with zero conflicts. |
| **P2 (M2):** Playable Vertical Slice | 20–30 | 1 | 0 / 1 | **In Progress** / Deferred (P7) / Deferred (P7) | `feat/m2-vertical-slice`: wired `src/main.tscn`/`src/main.gd` (1P vs CPU, 2P Split-Screen, Pause, Post-Match, `MapBuilder`, `BotBrain`, `VehicleBayUI`, `MatchHUD`, `MinimapOverlay`) + headless vertical-slice smoke test (`v0.1.0`). |
| **P3:** AI, Split-Screen & Sound Hooks | 30–40 | 0 | 0 / 0 | — / Deferred (P7) / Deferred (P7) | Pending Map 2 (`map_02_canyon_run`), AI pathfinding polish, and placeholder CC0 `.ogg`/`.wav` audio assets. |
| **P4:** MVP Playtest & Balance Gate | 10–15 | 0 | 0 / 0 | — / Deferred (P7) / Deferred (P7) | Pending playtest balance tuning in JSON and Windows MVP Alpha (`v0.4.0`). |
| **P5:** 8-Unit Roster Expansion | 40–55 | 0 | 0 / 0 | — / Deferred (P7) / Deferred (P7) | Pending Submarine, Jet, Jetpack Trooper, Mecha + deep-water/air counter balance. |
| **P6:** Assets, VFX & Audio Pass | 30–45 | 0 | 0 / 0 | — / Deferred (P7) / Deferred (P7) | Pending low-poly `.glb` models, textures, particle VFX, and final `.ogg`/`.wav` audio. |
| **P7:** QA, Android & macOS Ports | 25–40 | 0 | 0 / 0 | — / Pending / Pending | Pending mobile touch/UI scaling, Android & macOS export presets, and `v1.0.0` release. |
