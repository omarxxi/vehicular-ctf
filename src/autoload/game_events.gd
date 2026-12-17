extends Node
## Global cross-module event bus (Autoload: GameEvents).
## All systems communicate through these typed signals rather than hardcoded node paths.

@warning_ignore("unused_signal")
signal flag_state_changed(team_id: int, new_state: StringName, carrier_id: int, world_pos: Vector3)

@warning_ignore("unused_signal")
signal unit_destroyed(unit_id: int, team_id: int, vehicle_type: StringName, killer_id: int, world_pos: Vector3)

@warning_ignore("unused_signal")
signal structure_destroyed(structure_id: StringName, structure_type: StringName, team_id: int, world_pos: Vector3)

@warning_ignore("unused_signal")
signal score_updated(team_id: int, new_score: int, score_limit: int)

@warning_ignore("unused_signal")
signal vehicle_bay_requested(player_id: int, team_id: int, action: StringName)

@warning_ignore("unused_signal")
signal sfx_requested(event_key: StringName, world_pos: Vector3, is_spatial: bool)
