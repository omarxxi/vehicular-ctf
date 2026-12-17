# Project Charter — Vehicular CTF

## 1. Objective & Vision
Build a **100% clean-room 3D vehicular Capture-the-Flag (CTF)** action game inspired by the asymmetrical vehicle mechanics of *Return Fire* (1995), targeting **Godot 4.8-stable (GDScript)**. All code, 3D models, textures, maps, audio, UI, and documentation are original or permissively licensed (MIT / CC0).

- **Primary Objective:** Capture the enemy flag from their fortified bunker vault using the fragile **1-hit Jeep** and return it safely to your home base.
- **Secondary Objective:** Destroy enemy vehicles, automated base turrets, walls, bridges, and base infrastructure to open attack lanes and deny defenders.

## 2. Game Modes
- **PvCPU:** Single-player against AI-controlled bot opponents.
- **Local 2P Split-Screen:** Couch multiplayer on a single display with independent camera viewports and Gamepad / Keyboard+Mouse bindings.

## 3. Platform Priority Order
1. **Windows (`x86_64`)** — Primary development & MVP release platform (Phases P0–P4).
2. **Android** — Mobile port with touch/on-screen controls + gamepad polish (Phase P7).
3. **macOS** — Desktop port with signed/notarized `.app`/`.dmg` packaging (Phase P7).

## 4. Scope Split

### Phase 1 — MVP (Original 4-Unit Roster, Phases P0–P4)
- **4 Core Vehicles:**
  - **Jeep:** Fast, fragile **1-hit armor**, **sole flag carrier**.
  - **Tank:** Armored all-rounder with rotating turret cannon.
  - **ASV (Armored Support Vehicle):** Heavy breacher and minelayer.
  - **Helicopter:** Fast air unit and **sole mine-clearer**.
- **Core Gameplay Systems:**
  - CTF flag state machine (`Vault -> Carried -> Dropped -> Returned -> Scored`).
  - Destructible walls, bridges, and bunkers; automated base turrets.
  - Home-base fuel/ammo replenishment and vehicle bay selector.
- **Maps:** Data-driven JSON graybox maps (`data/maps/*.json`) rendered with primitive CSG geometry (2 balanced MVP maps: 1 coastal/bridge map reserving deep-water channels for Phase 2 Submarine, 1 fortified canyon map).
- **Display & Controls:** `1920x1080` scalable viewport (`canvas_items` / `expand`), remappable Gamepad + Keyboard/Mouse bindings, toggleable HUD & minimap.
- **Placeholder-First Architecture:** Decoupled `VisualRoot` child nodes + `AudioManager` autoload driven by `data/audio_manifest.json` with placeholder/CC0 audio.

### Phase 2 — Expansion & Polish (8-Unit Roster & Cross-Platform Ports, Phases P5–P7)
- **4 New Vehicles:**
  - **Submarine:** Coastal deep-water flanker with torpedoes.
  - **Jet:** High-speed non-hover interceptor / airstrike unit.
  - **Jetpack Trooper:** Agile infiltrator / C4 saboteur (non-flag-carrier).
  - **Mecha:** Heavy siege walker.
- **Production Assets:** Swap primitive placeholders under `VisualRoot` for cohesive low-poly `.glb`/`.gltf` models, stylized textures, particle VFX, and final CC0/original `.ogg` music and `.wav` SFX.
- **Cross-Platform Ports:** Android and macOS export presets, mobile UI scaling, and release packaging.

## 5. Out-of-Scope (v1.0)
- **Online multiplayer** or dedicated server infrastructure (may be re-evaluated post-v1.0).
- **Ads, in-app purchases (IAP),** or live-service monetization backends.
- **Proprietary decompilation**, reverse-engineering, or reuse of copyrighted assets, names, or audio.
- Photorealistic / Unreal-style rendering pipelines.

## 6. Technical Stack
| Layer | Selection |
| --- | --- |
| Engine | Godot 4.8-stable (GDScript) |
| 3D Physics | Jolt Physics 3D |
| Ground Vehicle Suspension | Vendored MIT `HaileNegash/godot4-vehicle-framework` (`addons/arcade_vehicle/`) |
| CI & Automated Builds | GitHub Actions (`firebelley/godot-export@v8.0.0` + headless Godot 4.8 check) |
| Audio | Godot Audio Buses (`Master -> Music, SFX, UI, Voice`), `.ogg` music, `.wav` SFX |

## 7. Milestone Gates (Definition of Done)
- **MVP Gate (End of P4, `v0.4.0`):** Windows build launches cleanly; player can select any of the 4 MVP vehicles, destroy turrets/walls, capture the enemy flag exclusively with the 1-hit Jeep, return it to score against a CPU bot or 2nd local player, hear routed SFX, and complete a full match with zero crashes.
- **v1.0 Gate (End of P7, `v1.0.0`):** All 8 vehicles balanced and selectable, production low-poly `.glb` assets & audio wired via manifests, 1080p+ scaling verified, remappable inputs persisted, and clean CI exports verified for Windows, Android, and macOS.
