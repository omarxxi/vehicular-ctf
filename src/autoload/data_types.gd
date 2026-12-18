class_name DataTypes
extends RefCounted
## Shared base data structures and enums for Vehicular CTF.
## Owned by @orchestrator; workers request contract additions via @orchestrator.

const TEAM_NEUTRAL: int = -1
const TEAM_BLUE: int = 0
const TEAM_RED: int = 1

const FLAG_VAULT: StringName = &"VAULT"
const FLAG_CARRIED: StringName = &"CARRIED"
const FLAG_DROPPED: StringName = &"DROPPED"
const FLAG_RETURNED: StringName = &"RETURNED"
const FLAG_SCORED: StringName = &"SCORED"

const DOMAIN_GROUND: StringName = &"ground"
const DOMAIN_AIR: StringName = &"air"
const DOMAIN_WATER: StringName = &"water"

const ARMOR_FRAGILE: StringName = &"fragile"
const ARMOR_LIGHT: StringName = &"light"
const ARMOR_MEDIUM: StringName = &"medium"
const ARMOR_HEAVY: StringName = &"heavy"

const LAYER_TERRAIN_GROUND: int = 1
const LAYER_WALLS_STRUCTURES: int = 2
const LAYER_WATER_SURFACE: int = 3
const LAYER_GROUND_VEHICLES: int = 4
const LAYER_AIR_VEHICLES: int = 5
const LAYER_WATER_VEHICLES: int = 6
const LAYER_PROJECTILES: int = 7
const LAYER_MINES: int = 8
const LAYER_TRIGGERS: int = 9

## Reserved Milestone 3 Driver Bailout contract (ADR-001)
const DRIVER_BAILOUT_HP: int = 1
const DRIVER_CAN_CARRY_FLAG: bool = false
const DRIVER_CAN_CAPTURE_NODES: bool = true
const DRIVER_CAN_ENTER_BAY: bool = true


class VehicleData extends RefCounted:
	var id: StringName = &""
	var display_name: String = ""
	var phase: int = 1
	var hp: int = 180
	var speed: float = 0.0
	var accel: float = 0.0
	var turn_rate: float = 0.0
	var armor_class: StringName = &"fragile"
	var armor_percent: float = 0.05
	var water_speed_multiplier: float = 0.0
	var can_carry_flag: bool = false
	var can_clear_mines: bool = false
	var fuel_max: float = 180.0
	var fuel_drain_move_per_sec: float = 1.0
	var fuel_drain_idle_per_sec: float = 0.0
	var vision_radius: float = 24.0
	var role_tag: String = ""
	var weapon_summary: String = ""
	var ammo_primary: int = 0
	var ammo_secondary: int = 0
	var fire_cooldown_primary: float = 0.0
	var fire_cooldown_secondary: float = 0.0
	var domain: StringName = &"ground"
	var visual_scene_path: String = ""
	var sfx_keys: Dictionary = {}
	var turret_turn_rate: float = 0.0
	var structure_damage_multiplier: float = 1.0
	var min_forward_speed: float = 0.0
	var vertical_boost_capacity: float = 0.0

	static func from_dict(d: Dictionary) -> VehicleData:
		var v := VehicleData.new()
		v.id = StringName(str(d.get("id", "")))
		v.display_name = str(d.get("display_name", ""))
		v.phase = int(d.get("phase", 1))
		v.hp = int(d.get("hp", 180))
		v.speed = float(d.get("speed", 0.0))
		v.accel = float(d.get("accel", 0.0))
		v.turn_rate = float(d.get("turn_rate", 0.0))
		v.armor_class = StringName(str(d.get("armor_class", "fragile")))
		v.armor_percent = clampf(float(d.get("armor_percent", 0.0)), 0.0, 0.90)
		v.water_speed_multiplier = clampf(float(d.get("water_speed_multiplier", 0.0)), 0.0, 1.0)
		v.can_carry_flag = bool(d.get("can_carry_flag", false))
		v.can_clear_mines = bool(d.get("can_clear_mines", false))
		v.fuel_max = float(d.get("fuel_max", 180.0))
		v.fuel_drain_move_per_sec = float(d.get("fuel_drain_move_per_sec", 1.0))
		v.fuel_drain_idle_per_sec = float(d.get("fuel_drain_idle_per_sec", 0.0))
		v.vision_radius = float(d.get("vision_radius", 24.0))
		v.role_tag = str(d.get("role_tag", ""))
		v.weapon_summary = str(d.get("weapon_summary", ""))
		v.ammo_primary = int(d.get("ammo_primary", 0))
		v.ammo_secondary = int(d.get("ammo_secondary", 0))
		v.fire_cooldown_primary = maxf(0.0, float(d.get("fire_cooldown_primary", 0.0)))
		v.fire_cooldown_secondary = maxf(0.0, float(d.get("fire_cooldown_secondary", 0.0)))
		v.domain = StringName(str(d.get("domain", "ground")))
		v.visual_scene_path = str(d.get("visual_scene_path", ""))
		var raw_sfx: Variant = d.get("sfx_keys", {})
		v.sfx_keys = raw_sfx if raw_sfx is Dictionary else {}
		v.turret_turn_rate = float(d.get("turret_turn_rate", 0.0))
		v.structure_damage_multiplier = float(d.get("structure_damage_multiplier", 1.0))
		v.min_forward_speed = float(d.get("min_forward_speed", 0.0))
		v.vertical_boost_capacity = float(d.get("vertical_boost_capacity", 0.0))
		return v


class MapData extends RefCounted:
	var map_id: StringName = &""
	var display_name: String = ""
	var biome: StringName = &"coastal"
	var time_of_day: StringName = &"day"
	var default_weather: StringName = &"clear"
	var tile_size_m: float = 10.0
	var grid_width: int = 0
	var grid_height: int = 0
	var tile_legend: Dictionary = {}
	var grid: Array = []
	var team_bases: Array = []
	var flag_vaults: Array = []
	var spawn_bays: Array = []
	var destructible_walls: Array = []
	var destructible_bridges: Array = []
	var turrets: Array = []
	var deep_water_channels: Array = []
	var neutral_nodes: Array = []
	var infantry_squads: Array = []

	static func from_dict(d: Dictionary) -> MapData:
		var m := MapData.new()
		m.map_id = StringName(str(d.get("map_id", "")))
		m.display_name = str(d.get("display_name", ""))
		m.biome = StringName(str(d.get("biome", "coastal")).to_lower())
		m.time_of_day = StringName(str(d.get("time_of_day", "day")).to_lower())
		m.default_weather = StringName(str(d.get("weather", d.get("default_weather", "clear"))).to_lower())
		m.tile_size_m = float(d.get("tile_size_m", 10.0))
		m.grid_width = int(d.get("grid_width", 0))
		m.grid_height = int(d.get("grid_height", 0))
		var raw_legend: Variant = d.get("tile_legend", {})
		m.tile_legend = raw_legend if raw_legend is Dictionary else {}
		m.grid = d.get("grid", []) if d.get("grid", []) is Array else []
		m.team_bases = d.get("team_bases", []) if d.get("team_bases", []) is Array else []
		m.flag_vaults = d.get("flag_vaults", []) if d.get("flag_vaults", []) is Array else []
		m.spawn_bays = d.get("spawn_bays", []) if d.get("spawn_bays", []) is Array else []
		m.destructible_walls = d.get("destructible_walls", []) if d.get("destructible_walls", []) is Array else []
		m.destructible_bridges = d.get("destructible_bridges", []) if d.get("destructible_bridges", []) is Array else []
		m.turrets = d.get("turrets", []) if d.get("turrets", []) is Array else []
		m.deep_water_channels = d.get("deep_water_channels", []) if d.get("deep_water_channels", []) is Array else []
		m.neutral_nodes = d.get("neutral_nodes", []) if d.get("neutral_nodes", []) is Array else []
		m.infantry_squads = d.get("infantry_squads", []) if d.get("infantry_squads", []) is Array else []
		return m


class AudioEntry extends RefCounted:
	var event_key: StringName = &""
	var path: String = ""
	var bus: StringName = &"SFX"
	var volume_db: float = 0.0
	var max_distance: float = 0.0
	var loop: bool = false

	static func from_dict(key: StringName, d: Dictionary) -> AudioEntry:
		var e := AudioEntry.new()
		e.event_key = key
		e.path = str(d.get("path", ""))
		e.bus = StringName(str(d.get("bus", "SFX")))
		e.volume_db = float(d.get("volume_db", 0.0))
		e.max_distance = float(d.get("max_distance", 0.0))
		e.loop = bool(d.get("loop", false))
		return e
