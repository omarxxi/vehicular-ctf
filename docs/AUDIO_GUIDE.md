# Audio Architecture & Classical War Music Guide (`AUDIO_GUIDE.md`)

All audio in **Vehicular CTF** is **100% clean-room**, decoupled via `data/audio_manifest.json`, and routed exclusively through the `AudioManager` autoload onto the 4 buses defined in `default_bus_layout.tres` (`Master` -> `Music`, `SFX`, `UI`, `Voice`).

---

## 1. Format & Missing-Asset Safety Rules
- **Music & Looping Ambience (`Music` bus):** `.ogg` (Ogg Vorbis) only.
- **Short Rapid-Fire SFX & UI Feedback (`SFX`, `UI` buses):** `.wav` (uncompressed PCM) only.
- **Tactical Announcer Callouts (`Voice` bus):** `.wav` or `.ogg`, queued non-overlapping via `AnnouncerService` (`src/audio/announcer_service.gd`) with simultaneous radio subtitle toasts (`[COMMAND] ...`).
- **Missing-File Safety:** During graybox and early MVP milestones, manifest keys may point to placeholder paths not yet populated on disk. `AudioManager` logs a single warning per missing key and remains completely silent and error-free.

---

## 2. Dynamic Classical War Music Slots (`data/audio_manifest.json`)

Final music tracks **must** be **public-domain classical war / dramatic orchestral compositions** sourced strictly from **CC0 / Public Domain orchestral recordings** (e.g., Musopen CC0, Wikimedia Commons PD-sound, or original MIDI/orchestral renders). Never use copyrighted commercial recordings or proprietary game soundtracks.

| Manifest Key | Bus | Format | Dynamic Trigger | Suggested Public-Domain Classical Repertoire |
| --- | --- | --- | --- | --- |
| `music_menu` | `Music` | `.ogg` | Main Menu & Match Setup | Verdi — *Dies Irae* (softened/percussive intro) or Mussorgsky — *Promenade* |
| `music_jeep_chase` | `Music` | `.ogg` | Driving Recon Jeep (fast pursuit) | Rimsky-Korsakov — *Flight of the Bumblebee* / Rossini — *William Tell Overture (Finale)* |
| `music_tank_march` | `Music` | `.ogg` | Driving Main Battle Tank | Holst — *Mars, the Bringer of War* (PD regions) or Mussorgsky — *Great Gate of Kiev* |
| `music_asv_siege` | `Music` | `.ogg` | Driving Heavy Breacher ASV | Grieg — *In the Hall of the Mountain King* |
| `music_heli_raid` | `Music` | `.ogg` | Piloting Attack Helicopter | Wagner — *Ride of the Valkyries* |
| `music_flag_carrier` | `Music` | `.ogg` | Friendly/Player Jeep carrying enemy flag | Verdi — *Requiem: Dies Irae* (high-intensity sprint) |
| `music_overtime` | `Music` | `.ogg` | Sudden Death Overtime | Mussorgsky — *Night on Bald Mountain* |

### 2.1 Music Playback Modes (`Settings -> SOUND`, persisted in `user://settings.cfg`)
- **`TACTICAL CUES` (Default):** Plays an `8–15s` orchestral stinger on vehicle deploy or major match event (flag stolen, overtime), then fades out cleanly so tactical SFX and announcer callouts stay crystal clear.
- **`CLASSIC FULL`:** Continuous looping classical war soundtrack switching dynamically by active vehicle / flag state.
- **`OFF`:** Disables `Music` bus playback while keeping `SFX`, `UI`, and `Voice` active.

---

## 3. Announcer & Feedback Hooks
- **`AnnouncerService` (`Voice` bus):**
  - Non-overlapping FIFO queue with per-event cooldowns (`4.0s` default) to prevent callout spam during chaotic fights.
  - Subscribed to `GameEvents` for: `voice_match_start`, `voice_flag_stolen`, `voice_flag_dropped`, `voice_flag_returned`, `voice_flag_scored`, `voice_radar_captured`, `voice_radar_lost`, `voice_tower_captured`, `voice_tower_lost`, `voice_low_fuel`, `voice_overtime`, `voice_victory`, and `voice_defeat`.
- **Vehicle Loss Feedback (`SFX` bus):**
  - `unit_lost_laugh` (`res://assets/audio/sfx/unit_lost_laugh.wav`) plays alongside `UnitLostOverlay` when a player's active vehicle is destroyed.
