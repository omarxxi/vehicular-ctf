class_name AchievementService
extends RefCounted
## Platform-ready Achievement Service (Milestone 4).
## Stores unlocked string IDs locally via ProfileManager and exposes an optional
## platform adapter Callable (for future Steamworks / Google Play Games drop-in).

signal achievement_unlocked(achievement_id: String, definition: Dictionary)

var platform_adapter: Callable = Callable()


func unlock(profile_manager: Object, achievement_id: String) -> bool:
	if profile_manager == null or achievement_id.is_empty():
		return false
	if not profile_manager.has_method("has_achievement") or not profile_manager.has_method("grant_achievement"):
		return false
	if bool(profile_manager.call("has_achievement", achievement_id)):
		return false

	var granted: bool = bool(profile_manager.call("grant_achievement", achievement_id))
	if not granted:
		return false

	var def: Dictionary = {}
	if profile_manager.has_method("get_achievement_definition"):
		def = profile_manager.call("get_achievement_definition", achievement_id)

	if platform_adapter.is_valid():
		platform_adapter.call(achievement_id, def)

	achievement_unlocked.emit(achievement_id, def)
	return true


func evaluate_match_achievements(profile_manager: Object, match_summary: Dictionary) -> Array[String]:
	var newly_unlocked: Array[String] = []
	if profile_manager == null:
		return newly_unlocked

	var captures: int = int(match_summary.get("captures", 0))
	var breaches: int = int(match_summary.get("flag_building_breaches", 0))
	var structs_destroyed: int = int(match_summary.get("structures_destroyed", 0))
	var deaths: int = int(match_summary.get("deaths", 0))
	var won: bool = bool(match_summary.get("won", false))

	var stats: Dictionary = profile_manager.call("get_lifetime_stats") if profile_manager.has_method("get_lifetime_stats") else {}
	var total_captures: int = int(stats.get("captures", 0))
	var total_holds: int = int(stats.get("objective_holds", 0))
	var total_kills: int = int(stats.get("vehicles_destroyed", 0))
	var rank_idx: int = int(profile_manager.call("get_rank_index")) if profile_manager.has_method("get_rank_index") else 0

	if captures >= 1 or total_captures >= 1:
		if unlock(profile_manager, "ach_first_flag"):
			newly_unlocked.append("ach_first_flag")
	if won and deaths == 0:
		if unlock(profile_manager, "ach_zero_death_win"):
			newly_unlocked.append("ach_zero_death_win")
	if total_holds >= 5:
		if unlock(profile_manager, "ach_radar_master"):
			newly_unlocked.append("ach_radar_master")
	if breaches >= 1 or int(stats.get("flag_building_breaches", 0)) >= 1:
		if unlock(profile_manager, "ach_destroy_flag_bunker"):
			newly_unlocked.append("ach_destroy_flag_bunker")
	if structs_destroyed >= 3:
		if unlock(profile_manager, "ach_bridge_breaker"):
			newly_unlocked.append("ach_bridge_breaker")
	if total_kills >= 10:
		if unlock(profile_manager, "ach_heli_mine_sweeper"):
			newly_unlocked.append("ach_heli_mine_sweeper")
	if rank_idx >= 9:
		if unlock(profile_manager, "ach_commander_general"):
			newly_unlocked.append("ach_commander_general")

	return newly_unlocked
