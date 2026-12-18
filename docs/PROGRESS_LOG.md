# Progress Log

Checkpoint tracker for **Vehicular CTF**. Update at the end of every phase or milestone PR.

| Phase | Planned Hours | Actual Hours | Open / Closed Issues | CI Status (Win / Android / macOS) | Balance / Playtest Notes |
| --- | --- | --- | --- | --- | --- |
| **P0:** Repo, CI & Charter | 6–10 | 1 | 0 / 1 | **PASS** / Deferred (P7) / Deferred (P7) | Complete (`PR #1` merged into `develop`). Repo skeleton, `AGENTS.md`, charter, Godot 4.8 config, and CI green. |
| **P1:** Spec & Map Design | 8–12 | 1 | 0 / 1 | **PASS** / Deferred (P7) / Deferred (P7) | Complete (`PR #2` merged into `develop`). `SPEC.md`, `ARCHITECTURE.md`, `DATA_SCHEMA.md`, `MAP_DESIGN.md`, `MILESTONES.md` approved. |
| **P2 (M1):** Core 4-Unit Modules | 20–25 | 2 | 0 / 4 | **PASS** / Deferred (P7) / Deferred (P7) | **Complete (`develop @ 55dd790`).** All 4 swarm streams (`PR #5`, `PR #7`, `PR #6`, `PR #4`) merged cleanly with zero conflicts. |
| **P2 (M2):** Playable Vertical Slice | 10–15 | 1 | 0 / 1 | **PASS** / Deferred (P7) / Deferred (P7) | **Complete (`PR #8`, `v0.1.0`).** Wired `src/main.tscn`/`src/main.gd`, pause/post-match UI, headless smoke test, and Windows `x86_64` export artifact. |
| **P2 (M2.5):** Tactical UI, FoW, Neutral Nodes & Audio | 10–15 | 1 | 0 / 1 | **In Progress** / Deferred (P7) / Deferred (P7) | `feat/m2-5-ui-fow-objectives` (`v0.2.5`): ADR-001 (FPV discarded), fuel drain fix (150–240s active, 0 idle/bay), interactive stat-card `VehicleBayUI`, C&C tactical dashboard HUD, single 2P top bar, `tactical_theme.tres`, `MapSetupMenu`, `SettingsMenu` (`user://settings.cfg`), wider camera + outer apron, `FogOfWarManager`, 25s `CaptureNode` (Radar 48m + 2 Firing Towers 30m), `AnnouncerService`, `UnitLostOverlay` skull/laugh, and classical war `.ogg` music slots. |
| **P3:** AI, Split-Screen & Sound Hooks | 30–40 | 0 | 0 / 0 | — / Deferred (P7) / Deferred (P7) | Pending Map 2 (`map_02_canyon_run`), AI pathfinding polish, and populated CC0/PD `.ogg`/`.wav` audio assets. |
| **P4:** MVP Playtest & Balance Gate | 10–15 | 0 | 0 / 0 | — / Deferred (P7) / Deferred (P7) | Pending playtest balance tuning in JSON and Windows MVP Alpha (`v0.4.0`). |
| **P5:** 8-Unit Roster Expansion | 40–55 | 0 | 0 / 0 | — / Deferred (P7) / Deferred (P7) | Pending Submarine, Jet, Jetpack Trooper, Mecha + deep-water/air counter balance. |
| **P6:** Assets, VFX & Audio Pass | 30–45 | 0 | 0 / 0 | — / Deferred (P7) / Deferred (P7) | Pending low-poly `.glb` models, textures, particle VFX, and final `.ogg`/`.wav` audio. |
| **P7:** QA, Android & macOS Ports | 25–40 | 0 | 0 / 0 | — / Pending / Pending | Pending mobile touch/UI scaling, Android & macOS export presets, and `v1.0.0` release. |
