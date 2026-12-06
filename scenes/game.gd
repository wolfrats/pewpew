# Autoloaded singleton managing matches, players, combat RPCs, and chaotic arena spawns.
extends Node

signal player_died(dead_id, killer_id, weapon_name)
signal player_hurt(hit_id, from_id, damage, is_crit)
signal hit_confirmed(shooter_id, target_id, damage, is_crit, killed)

const IP_ADDRESS: String = "izumi"#"ca.johnwesthoff.com"
const MAP_SCENE_PATH: String = "res://scenes/map.tscn"
const TERRAIN_DATA_DIR: String = "res://terrain_data"
const ITEM_SCENE_PATH: String = "res://scenes/items/item.tscn"
const PLAYER_SCENE_PATH: String = "res://player/player.tscn"
const PLAYER_CONTROLLER_SCENE_PATH: String = "res://player/player_controller.tscn"
const AI_SCENE_PATH: String = "res://player/ai.tscn"
const FastTerrainCollisionScript := preload("res://scenes/fast_terrain_collision.gd")
const MapExpansionBuilderScript := preload("res://scenes/map_features/map_expansion_builder.gd")
const NeonSkyportBuilderScript := preload("res://scenes/maps/neon_skyport_builder.gd")
const MagmaFoundryBuilderScript := preload("res://scenes/maps/magma_foundry_builder.gd")
const SunspireCanyonBuilderScript := preload("res://scenes/maps/sunspire_canyon_builder.gd")
const max_health: float = 100.0
const max_score: int = 15
const game_timer: float = 20.0
const max_players: int = 30

# Default arena bounds (updated dynamically per active map from MapDB)
const ARENA_CENTER := Vector3(280.0, 0.0, -140.0)
const ARENA_RADIUS: float = 155.0

enum GAME_TYPES {
	BATTLE_ROYALE = 13370,
	DEATH_MATCH = 13371,
}

enum _WarmupStage {
	IDLE,
	LOADING_RESOURCES,
	BUILDING_MAP,
	BUILDING_COLLISION,
	WARMUP_FRAME,
	READY,
}

var main: Node = null
var globalstate: GlobalState = null
var players: Node = null
var pickup_key: String = "E"
var vehicle_key: String = "F"

var menu: Control = null
var map: Node = null
var player_name: String = "Player"
var curr_item_id: int = 100
var can_start_game: bool = true
var can_join_br: bool = true
var fresh_load: bool = true
var br_kill_count: int = 0
var is_dedicated_server: bool = false
var is_offline_solo: bool = false

var active_game_type: GAME_TYPES = GAME_TYPES.DEATH_MATCH
var selected_map_id: String = MapDB.MAP_ORDER[0]
var active_map_id: String = ""
var arena_center: Vector3 = ARENA_CENTER
var arena_radius: float = ARENA_RADIUS
var active_outskirts_name: String = "VALLEY OUTSKIRTS"
var active_void_y: float = -80.0
var active_spawn_drop_height: float = 78.0

# Background preloading & map warmup state
var _warmup_stage: _WarmupStage = _WarmupStage.IDLE
var _threaded_paths: Array[String] = []
var _region_paths: Array[String] = []
var _map_scene: PackedScene = null
var _item_scene: PackedScene = null
var _player_scene: PackedScene = null
var _ai_scene: PackedScene = null
var _preloaded_regions: Array = []
var _warm_map: Node = null
var _active_procedural_map: Node = null
var _legacy_items_template: Node = null
var _terrain_collision: StaticBody3D = null
var _static_map_children: Array[Node] = []
var _warmup_frames_left: int = 0
var _citadel_expansion_cache: Dictionary = {}

# Procedural verticality & exploration expansion data (active map)
var map_landmarks: Array[Dictionary] = []
var map_ai_waypoints: Array[Vector3] = []
var map_spawn_points: Array[Vector3] = []
var _ground_height_fn: Callable = Callable()
var _expansion_pickups: Array[Dictionary] = []
var _expansion_barrels: Array[Vector3] = []
var _last_salvo_sfx_ms: Dictionary = {}

func _ready() -> void:
	set_process(false)
	_ensure_input_actions()
	SoundFX.preload_async()
	if InputMap.has_action(&"pick_up") and InputMap.action_get_events(&"pick_up").size() > 0:
		pickup_key = InputMap.action_get_events(&"pick_up")[0].as_text().replace(" (Physical)", "")
	if InputMap.has_action(&"enter_vehicle") and InputMap.action_get_events(&"enter_vehicle").size() > 0:
		vehicle_key = InputMap.action_get_events(&"enter_vehicle")[0].as_text().replace(" (Physical)", "")

	main = get_tree().root.get_node_or_null("Main")
	if main == null or main is AudioStreamPlayer:
		return
	globalstate = main.get_node_or_null("GlobalState")
	players = main.get_node_or_null("Players")

	menu = preload("res://scenes/menu.tscn").instantiate()
	main.add_child(menu)

	multiplayer.peer_connected.connect(spawn_player)
	multiplayer.peer_disconnected.connect(remove_player)

	# Kick off background threaded loading of map, terrain regions, and gameplay scenes immediately!
	_begin_background_preload()

func _exit_tree() -> void:
	if _legacy_items_template != null and is_instance_valid(_legacy_items_template) and not _legacy_items_template.is_inside_tree():
		_legacy_items_template.free()
		_legacy_items_template = null
	if _warm_map != null and is_instance_valid(_warm_map) and not _warm_map.is_inside_tree():
		_warm_map.free()
		_warm_map = null

func is_map_ready(map_id: String = "") -> bool:
	var target_id := map_id if map_id != "" else selected_map_id
	var info := MapDB.get_map(target_id)
	if not info["is_scene_map"]:
		return true
	return _warmup_stage == _WarmupStage.READY and _warm_map != null and is_instance_valid(_warm_map)

func select_map(map_id: String) -> void:
	if MapDB.is_valid_map(map_id):
		selected_map_id = map_id

func get_active_map_info() -> Dictionary:
	return MapDB.get_map(active_map_id if active_map_id != "" else selected_map_id)

func _begin_background_preload() -> void:
	if _warmup_stage != _WarmupStage.IDLE:
		return
	_threaded_paths.clear()
	_region_paths.clear()

	# Discover all Terrain3D region files so they load in parallel on worker threads.
	var dir := DirAccess.open(TERRAIN_DATA_DIR)
	if dir != null:
		for f in dir.get_files():
			var clean_name := f.trim_suffix(".remap")
			if clean_name.ends_with(".res"):
				var path := TERRAIN_DATA_DIR + "/" + clean_name
				if not _region_paths.has(path):
					_region_paths.append(path)

	_threaded_paths.append(MAP_SCENE_PATH)
	_threaded_paths.append(ITEM_SCENE_PATH)
	_threaded_paths.append(PLAYER_SCENE_PATH)
	_threaded_paths.append(PLAYER_CONTROLLER_SCENE_PATH)
	_threaded_paths.append(AI_SCENE_PATH)
	for rp in _region_paths:
		_threaded_paths.append(rp)

	for path in _threaded_paths:
		ResourceLoader.load_threaded_request(path)

	_warmup_stage = _WarmupStage.LOADING_RESOURCES
	if not OS.has_feature("dedicated_server"):
		set_process(true)

func _process(_delta: float) -> void:
	if is_dedicated_server or main == null or not is_instance_valid(main):
		set_process(false)
		return

	match _warmup_stage:
		_WarmupStage.LOADING_RESOURCES:
			for path in _threaded_paths:
				var st := ResourceLoader.load_threaded_get_status(path)
				if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
					return
			_collect_preloaded_resources()
			_warmup_stage = _WarmupStage.BUILDING_MAP
		_WarmupStage.BUILDING_MAP:
			_build_warm_map_base()
			_warmup_stage = _WarmupStage.BUILDING_COLLISION
		_WarmupStage.BUILDING_COLLISION:
			if _terrain_collision == null or _terrain_collision.build_step(3):
				_attach_terrain_collision()
				_warmup_frames_left = 1
				_warmup_stage = _WarmupStage.WARMUP_FRAME
		_WarmupStage.WARMUP_FRAME:
			if _warmup_frames_left > 0:
				_warmup_frames_left -= 1
				return
			# Keep Citadel Valley warm in memory, detached while idling on the menu so
			# switching to any other map has zero WorldEnvironment/physics conflicts.
			if map == null and _warm_map != null and is_instance_valid(_warm_map):
				_set_map_active(_warm_map, false)
				if _warm_map.get_parent() == main:
					main.remove_child(_warm_map)
			_warmup_stage = _WarmupStage.READY
			set_process(false)
		_:
			set_process(false)

func _collect_preloaded_resources() -> void:
	_map_scene = _get_or_load_threaded(MAP_SCENE_PATH) as PackedScene
	_item_scene = _get_or_load_threaded(ITEM_SCENE_PATH) as PackedScene
	_player_scene = _get_or_load_threaded(PLAYER_SCENE_PATH) as PackedScene
	_ai_scene = _get_or_load_threaded(AI_SCENE_PATH) as PackedScene
	# Ensure player_controller.tscn is cached too
	_get_or_load_threaded(PLAYER_CONTROLLER_SCENE_PATH)

	_preloaded_regions.clear()
	for rp in _region_paths:
		var reg = _get_or_load_threaded(rp)
		if reg != null:
			_preloaded_regions.append(reg)

func _get_or_load_threaded(path: String) -> Resource:
	var st := ResourceLoader.load_threaded_get_status(path)
	if st == ResourceLoader.THREAD_LOAD_LOADED or st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		var res := ResourceLoader.load_threaded_get(path)
		if res != null:
			return res
	return ResourceLoader.load(path)

func _build_warm_map_base() -> void:
	if _warm_map != null and is_instance_valid(_warm_map):
		return
	if _map_scene == null:
		_map_scene = ResourceLoader.load(MAP_SCENE_PATH) as PackedScene

	_warm_map = _map_scene.instantiate()

	# Detach static Items from map.tscn before entering tree so MultiplayerSynchronizers
	# only register after multiplayer.multiplayer_peer is configured for a match.
	var items_node := _warm_map.get_node_or_null("Items")
	if items_node != null:
		_warm_map.remove_child(items_node)
		if _legacy_items_template != null and is_instance_valid(_legacy_items_template):
			_legacy_items_template.free()
		_legacy_items_template = items_node

	# Disable unused interactive grass heightmap generation.
	var grass := _warm_map.get_node_or_null("SimpleGrassTextured")
	if grass != null and "interactive" in grass:
		grass.interactive = false

	# Disable Terrain3D's slow 7.5s built-in FULL_GAME collision builder and feed
	# our parallel-loaded region resources directly into Terrain3DData (~1ms!).
	var terrain := _warm_map.get_node_or_null("Terrain3D")
	var use_preloaded_regions := terrain != null and not _preloaded_regions.is_empty()
	if terrain != null:
		terrain.collision_mode = 0 # Terrain3DCollision.CollisionMode.DISABLED
		if use_preloaded_regions:
			terrain.data_directory = ""

	main.add_child(_warm_map)
	main.move_child(_warm_map, 0)

	if use_preloaded_regions and terrain.data != null:
		var first_reg = _preloaded_regions[0]
		if first_reg.has_method("get_region_size"):
			terrain.region_size = first_reg.get_region_size()
		var last_idx := _preloaded_regions.size() - 1
		for i in range(_preloaded_regions.size()):
			terrain.data.add_region(_preloaded_regions[i], i == last_idx)
		_preloaded_regions.clear()

	# Build deterministic vertical POIs, skybridges, tunnels, rooftop access & jump pads!
	var expansion: Dictionary = MapExpansionBuilderScript.build(_warm_map, terrain)
	_citadel_expansion_cache = {
		"landmarks": expansion["landmarks"],
		"ai_waypoints": expansion["ai_waypoints"],
		"pickups": expansion["pickups"],
		"barrels": expansion["barrels"],
	}
	map_landmarks = expansion["landmarks"]
	map_ai_waypoints = expansion["ai_waypoints"]
	_expansion_pickups = expansion["pickups"]
	_expansion_barrels = expansion["barrels"]

	_static_map_children.clear()
	for child in _warm_map.get_children():
		_static_map_children.append(child)

	if terrain != null and terrain.data != null:
		_terrain_collision = FastTerrainCollisionScript.new()
		_terrain_collision.setup(terrain)

func _attach_terrain_collision() -> void:
	if _terrain_collision != null and is_instance_valid(_terrain_collision) and _warm_map != null and is_instance_valid(_warm_map):
		if _terrain_collision.get_parent() == null:
			_warm_map.add_child(_terrain_collision)
			_static_map_children.append(_terrain_collision)

func _ensure_warm_map_ready() -> void:
	set_process(false)
	if _warmup_stage == _WarmupStage.IDLE:
		_begin_background_preload()
		set_process(false)
	if _warmup_stage == _WarmupStage.LOADING_RESOURCES:
		_collect_preloaded_resources()
		_warmup_stage = _WarmupStage.BUILDING_MAP
	if _warmup_stage == _WarmupStage.BUILDING_MAP:
		_build_warm_map_base()
		_warmup_stage = _WarmupStage.BUILDING_COLLISION
	if _warmup_stage == _WarmupStage.BUILDING_COLLISION:
		if _terrain_collision != null:
			_terrain_collision.finish_build()
		_attach_terrain_collision()
		_warmup_stage = _WarmupStage.READY
	elif _warmup_stage == _WarmupStage.WARMUP_FRAME:
		_warmup_stage = _WarmupStage.READY

func _set_map_active(target_map: Node, active: bool) -> void:
	if target_map == null or not is_instance_valid(target_map):
		return
	target_map.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
	for child in target_map.get_children():
		if child is Camera3D:
			child.current = active
		elif child is Node3D:
			child.visible = active

func _reset_warm_map_dynamic_nodes() -> void:
	if _warm_map == null or not is_instance_valid(_warm_map):
		return
	var to_free: Array[Node] = []
	for child in _warm_map.get_children():
		if not _static_map_children.has(child):
			to_free.append(child)
	for n in to_free:
		n.free()

func _ensure_input_actions() -> void:
	var key_bindings := {
		&"reload": [KEY_R],
		&"throw_grenade": [KEY_G],
		&"cycle_grenade": [KEY_Q],
		&"sprint": [KEY_SHIFT],
		&"toggle_camera": [KEY_V],
		&"enter_vehicle": [KEY_F],
		&"vehicle_descend": [KEY_C, KEY_CTRL],
		&"weapon_1": [KEY_1],
		&"weapon_2": [KEY_2],
		&"weapon_3": [KEY_3],
		&"weapon_4": [KEY_4],
		&"weapon_5": [KEY_5],
		&"weapon_6": [KEY_6],
		&"weapon_7": [KEY_7],
		&"weapon_8": [KEY_8],
		&"weapon_9": [KEY_9],
		&"weapon_10": [KEY_0],
		&"weapon_11": [KEY_MINUS],
		&"weapon_12": [KEY_EQUAL],
	}
	for action_name in key_bindings:
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		if InputMap.action_get_events(action_name).is_empty():
			for kc in key_bindings[action_name]:
				var ev := InputEventKey.new()
				ev.physical_keycode = kc
				InputMap.action_add_event(action_name, ev)

	if not InputMap.has_action(&"weapon_next"):
		InputMap.add_action(&"weapon_next")
		var wu := InputEventMouseButton.new()
		wu.button_index = MOUSE_BUTTON_WHEEL_UP
		InputMap.action_add_event(&"weapon_next", wu)
	if not InputMap.has_action(&"weapon_prev"):
		InputMap.add_action(&"weapon_prev")
		var wd := InputEventMouseButton.new()
		wd.button_index = MOUSE_BUTTON_WHEEL_DOWN
		InputMap.action_add_event(&"weapon_prev", wd)
	# Also allow middle mouse button to throw grenade!
	var mmb_exists := false
	for ev in InputMap.action_get_events(&"throw_grenade"):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_MIDDLE:
			mmb_exists = true
	if not mmb_exists:
		var mmb := InputEventMouseButton.new()
		mmb.button_index = MOUSE_BUTTON_MIDDLE
		InputMap.action_add_event(&"throw_grenade", mmb)

func start_solo(mode: GAME_TYPES, p_name: String, map_id: String = "") -> void:
	is_offline_solo = true
	is_dedicated_server = false
	active_game_type = mode
	if map_id != "" and MapDB.is_valid_map(map_id):
		selected_map_id = map_id
	player_name = p_name if p_name.strip_edges() != "" else "ChaosPlayer"
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	load_map()

func switch_map(map_id: String) -> void:
	if not MapDB.is_valid_map(map_id):
		return
	selected_map_id = map_id
	load_map()

func return_to_menu() -> void:
	if players != null:
		for p in players.get_children():
			p.free()

	_deactivate_current_map()
	map = null
	active_map_id = ""
	if globalstate != null:
		globalstate.is_game_over = false

	multiplayer.multiplayer_peer = null
	is_offline_solo = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	if menu == null or not is_instance_valid(menu):
		menu = preload("res://scenes/menu.tscn").instantiate()
		main.add_child(menu)

func _deactivate_current_map() -> void:
	if _active_procedural_map != null and is_instance_valid(_active_procedural_map):
		if _active_procedural_map.get_parent() != null:
			_active_procedural_map.get_parent().remove_child(_active_procedural_map)
		_active_procedural_map.free()
		_active_procedural_map = null
	if _warm_map != null and is_instance_valid(_warm_map):
		_reset_warm_map_dynamic_nodes()
		_set_map_active(_warm_map, false)
		if _warm_map.get_parent() == main:
			main.remove_child(_warm_map)

func _apply_map_metadata(map_id: String) -> Dictionary:
	var info := MapDB.get_map(map_id)
	active_map_id = info["id"]
	selected_map_id = active_map_id
	arena_center = info["arena_center"]
	arena_radius = info["arena_radius"]
	active_outskirts_name = info["outskirts_name"]
	active_void_y = info["void_y"]
	active_spawn_drop_height = info["spawn_drop_height"]
	if globalstate != null and (multiplayer.is_server() or is_offline_solo):
		globalstate.map_id = active_map_id
	return info

func get_terrain_height(xz_pos: Vector3) -> float:
	if _ground_height_fn.is_valid():
		return float(_ground_height_fn.call(xz_pos))
	var target_map := map if map != null else _warm_map
	if target_map != null and target_map.has_node("Terrain3D"):
		var terrain := target_map.get_node("Terrain3D")
		if terrain.data != null:
			var h: float = terrain.data.get_height(xz_pos)
			if not is_nan(h) and absf(h) < 10000.0:
				return h
	return 0.0

func get_landmark_at(pos: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_d2 := INF
	for lm in map_landmarks:
		var c: Vector3 = lm["center"]
		var r: float = lm["radius"]
		var dx := pos.x - c.x
		var dz := pos.z - c.z
		var d2 := dx * dx + dz * dz
		if d2 <= r * r and d2 < best_d2:
			best_d2 = d2
			best = lm
	return best

func get_random_arena_spawn(drop_height: float = -1.0) -> Vector3:
	var dh := drop_height if drop_height >= 0.0 else active_spawn_drop_height
	if not map_spawn_points.is_empty():
		var sp: Vector3 = map_spawn_points.pick_random()
		var jx := randf_range(-5.5, 5.5)
		var jz := randf_range(-5.5, 5.5)
		return Vector3(sp.x + jx, sp.y + dh, sp.z + jz)
	var angle := randf() * TAU
	var dist := randf_range(16.0, arena_radius * 0.88)
	var pos := arena_center + Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
	var ground_y := get_terrain_height(pos)
	return Vector3(pos.x, ground_y + dh, pos.z)

func _build_procedural_map(map_id: String) -> Dictionary:
	match map_id:
		"neon_skyport":
			return NeonSkyportBuilderScript.build()
		"magma_foundry":
			return MagmaFoundryBuilderScript.build()
		"sunspire_canyon":
			return SunspireCanyonBuilderScript.build()
		_:
			return NeonSkyportBuilderScript.build()

func load_map() -> void:
	if players != null and (multiplayer.is_server() or is_offline_solo):
		for p in players.get_children():
			p.free()
	elif players != null:
		for p in players.get_children():
			p.free()

	if menu != null and is_instance_valid(menu):
		menu.queue_free()
		menu = null

	# Sync server's map_id on remote online clients if available
	if not is_offline_solo and not multiplayer.is_server() and globalstate != null and MapDB.is_valid_map(globalstate.map_id):
		selected_map_id = globalstate.map_id

	fresh_load = true
	curr_item_id = 100
	br_kill_count = 0
	_deactivate_current_map()

	var info := _apply_map_metadata(selected_map_id)
	if info["is_scene_map"]:
		# Citadel Valley: reuse pre-warmed Terrain3D scene map!
		if _warm_map == null or not is_instance_valid(_warm_map):
			_warmup_stage = _WarmupStage.IDLE
		_ensure_warm_map_ready()
		_reset_warm_map_dynamic_nodes()

		if _warm_map.get_parent() == null:
			main.add_child(_warm_map)
			main.move_child(_warm_map, 0)
		map = _warm_map
		_set_map_active(map, true)

		_ground_height_fn = Callable()
		map_spawn_points = []
		if not _citadel_expansion_cache.is_empty():
			map_landmarks = _citadel_expansion_cache["landmarks"]
			map_ai_waypoints = _citadel_expansion_cache["ai_waypoints"]
			_expansion_pickups = _citadel_expansion_cache["pickups"]
			_expansion_barrels = _citadel_expansion_cache["barrels"]

		# Re-attach a fresh copy of the map's static Items after multiplayer_peer is ready.
		if _legacy_items_template != null and is_instance_valid(_legacy_items_template):
			var fresh_items := _legacy_items_template.duplicate()
			fresh_items.name = "Items"
			map.add_child(fresh_items)
	else:
		# Pause background Citadel Valley warmup while playing a procedural map
		set_process(false)
		var built: Dictionary = _build_procedural_map(active_map_id)
		_active_procedural_map = built["root"]
		main.add_child(_active_procedural_map)
		main.move_child(_active_procedural_map, 0)
		map = _active_procedural_map
		map_landmarks = built["landmarks"]
		map_ai_waypoints = built["ai_waypoints"]
		_expansion_pickups = built["pickups"]
		_expansion_barrels = built["barrels"]
		map_spawn_points = built["spawn_points"]
		_ground_height_fn = built["ground_height_fn"]

	_populate_chaotic_arena()

	# Spawn chaotic AI bots (pre-pick weapon before add_child to avoid double weapon-model builds)
	if _ai_scene == null:
		_ai_scene = ResourceLoader.load(AI_SCENE_PATH) as PackedScene
	var ai_script = preload("res://player/ai.gd")
	for i in Server.BOT_NAMES.size():
		var bot_id := -4 - i
		var initial_wid: int = ai_script.pick_random_weapon_id()
		var bot: Player = spawn_player(bot_id, initial_wid)
		bot.set_multiplayer_authority(Server.PEER_ID)
		bot.peer_name = Server.BOT_NAMES[i]
		if multiplayer.is_server() or is_offline_solo:
			bot.add_child(_ai_scene.instantiate())

	# Spawn local human player (both offline solo/listen-server AND remote clients!)
	if not is_dedicated_server:
		var local_id := multiplayer.get_unique_id()
		var me: Player = spawn_player(local_id)
		if me:
			me.peer_name = player_name
	if multiplayer.is_server() or is_offline_solo:
		if globalstate:
			globalstate.is_game_over = false

func _populate_chaotic_arena() -> void:
	if map == null:
		return
	var items_node := map.get_node_or_null("Items")
	if items_node == null:
		items_node = Node.new()
		items_node.name = "Items"
		map.add_child(items_node)

	var barrels_node := Node.new()
	barrels_node.name = "Barrels"
	map.add_child(barrels_node)

	if _item_scene == null:
		_item_scene = ResourceLoader.load(ITEM_SCENE_PATH) as PackedScene
	var item_scene := _item_scene
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261204 # Deterministic across server & clients!

	var info := MapDB.get_map(active_map_id)
	if info["is_scene_map"]:
		# Ground-level plaza pickups around Citadel Valley's open courtyards
		var ground_pickups: Array = [
			{"type": "weapon", "wid": WeaponDB.WeaponId.SHOTGUN, "pos": Vector3(246, 0, -112)},
			{"type": "weapon", "wid": WeaponDB.WeaponId.SMG, "pos": Vector3(312, 0, -162)},
			{"type": "weapon", "wid": WeaponDB.WeaponId.ROCKET_LAUNCHER, "pos": Vector3(252, 0, -176)},
			{"type": "weapon", "wid": WeaponDB.WeaponId.GRENADE_LAUNCHER, "pos": Vector3(308, 0, -104)},
			{"type": "weapon", "wid": WeaponDB.WeaponId.SNIPER, "pos": Vector3(236, 0, -138)},
			{"type": "weapon", "wid": WeaponDB.WeaponId.PLASMA_RIFLE, "pos": Vector3(320, 0, -144)},
			{"type": "weapon", "wid": WeaponDB.WeaponId.FLAMETHROWER, "pos": Vector3(270, 0, -110)},
			{"type": "weapon", "wid": WeaponDB.WeaponId.TESLA_CANNON, "pos": Vector3(286, 0, -178)},
			{"type": "weapon", "wid": WeaponDB.WeaponId.QUAD_ROCKET, "pos": Vector3(242, 0, -162)},
			{"type": "health", "wid": 0, "pos": Vector3(244, 0, -148)},
			{"type": "health", "wid": 0, "pos": Vector3(310, 0, -138)},
			{"type": "health", "wid": 0, "pos": Vector3(276, 0, -184)},
			{"type": "ammo", "wid": 0, "pos": Vector3(260, 0, -104)},
			{"type": "ammo", "wid": 0, "pos": Vector3(296, 0, -176)},
			{"type": "ammo", "wid": 0, "pos": Vector3(178, 0, -158)},
			{"type": "ammo", "wid": 0, "pos": Vector3(382, 0, -144)},
		]

		for p in ground_pickups:
			var pos: Vector3 = p["pos"]
			pos.y = get_terrain_height(pos) + 0.6
			_spawn_arena_pickup(items_node, item_scene, p["type"], p["wid"], pos)

	# Elevated rooftop, tower, crane, bunker & outpost exploration loot!
	for ep in _expansion_pickups:
		_spawn_arena_pickup(items_node, item_scene, ep["type"], ep["wid"], ep["pos"])

	# Place explosive barrels on bridges, bunker interiors, rooftops, and street choke points!
	var barrel_idx := 0
	for bpos in _expansion_barrels:
		var barrel := ExplosiveBarrel.new()
		barrel.name = "Barrel_%d" % barrel_idx
		barrel_idx += 1
		barrels_node.add_child(barrel)
		barrel.global_position = bpos

	# Scatter 16 additional ground barrels across open-ground maps (Citadel Valley & Sunspire Canyon)
	if active_map_id == "citadel_valley" or active_map_id == "sunspire_canyon":
		for _i in range(16):
			var barrel := ExplosiveBarrel.new()
			barrel.name = "Barrel_%d" % barrel_idx
			barrel_idx += 1
			var ang := rng.randf() * TAU
			var dist := rng.randf_range(36.0, arena_radius * 0.88)
			var bpos := arena_center + Vector3(cos(ang) * dist, 0.0, sin(ang) * dist)
			bpos.y = get_terrain_height(bpos)
			barrels_node.add_child(barrel)
			barrel.global_position = bpos

	# Spawn arena vehicle fleet!
	var vehicles_node := Node3D.new()
	vehicles_node.name = "Vehicles"
	map.add_child(vehicles_node)
	_spawn_map_vehicles(vehicles_node)

func _spawn_map_vehicles(vehicles_node: Node) -> void:
	var specs: Array = []
	match active_map_id:
		"citadel_valley":
			specs = [
				{"type": VehicleDB.VehicleType.BUGGY, "pos": Vector3(248.0, 0.0, -106.0), "yaw": -0.5, "terrain": true},
				{"type": VehicleDB.VehicleType.BUGGY, "pos": Vector3(318.0, 0.0, -172.0), "yaw": 2.6, "terrain": true},
				{"type": VehicleDB.VehicleType.HOVERBIKE, "pos": Vector3(232.0, 0.0, -162.0), "yaw": -1.2, "terrain": true},
				{"type": VehicleDB.VehicleType.HOVERBIKE, "pos": Vector3(324.0, 0.0, -108.0), "yaw": 1.8, "terrain": true},
				{"type": VehicleDB.VehicleType.TANK, "pos": Vector3(266.0, 0.0, -186.0), "yaw": 3.0, "terrain": true},
				{"type": VehicleDB.VehicleType.TANK, "pos": Vector3(294.0, 0.0, -92.0), "yaw": 0.1, "terrain": true},
				{"type": VehicleDB.VehicleType.VTOL, "pos": Vector3(226.0, 0.0, -124.0), "yaw": -1.5, "terrain": true},
				{"type": VehicleDB.VehicleType.VTOL, "pos": Vector3(336.0, 0.0, -166.0), "yaw": 1.5, "terrain": true},
			]
		"sunspire_canyon":
			specs = [
				{"type": VehicleDB.VehicleType.BUGGY, "pos": Vector3(46.0, 0.4, 46.0), "yaw": 0.78, "terrain": false},
				{"type": VehicleDB.VehicleType.BUGGY, "pos": Vector3(-46.0, 0.4, -46.0), "yaw": -2.35, "terrain": false},
				{"type": VehicleDB.VehicleType.HOVERBIKE, "pos": Vector3(-46.0, 0.8, 46.0), "yaw": -0.78, "terrain": false},
				{"type": VehicleDB.VehicleType.HOVERBIKE, "pos": Vector3(46.0, 0.8, -46.0), "yaw": 2.35, "terrain": false},
				{"type": VehicleDB.VehicleType.TANK, "pos": Vector3(56.0, 0.4, -18.0), "yaw": 1.4, "terrain": false},
				{"type": VehicleDB.VehicleType.TANK, "pos": Vector3(-56.0, 0.4, 18.0), "yaw": -1.7, "terrain": false},
				{"type": VehicleDB.VehicleType.VTOL, "pos": Vector3(-18.0, 0.4, -56.0), "yaw": 3.1, "terrain": false},
				{"type": VehicleDB.VehicleType.VTOL, "pos": Vector3(18.0, 0.4, 56.0), "yaw": 0.0, "terrain": false},
			]
		"neon_skyport":
			specs = [
				{"type": VehicleDB.VehicleType.VTOL, "pos": Vector3(0.0, 0.4, 15.0), "yaw": 0.0, "terrain": false},
				{"type": VehicleDB.VehicleType.VTOL, "pos": Vector3(0.0, 2.4, 74.0), "yaw": 0.0, "terrain": false},
				{"type": VehicleDB.VehicleType.HOVERBIKE, "pos": Vector3(15.0, 0.8, -15.0), "yaw": 2.35, "terrain": false},
				{"type": VehicleDB.VehicleType.HOVERBIKE, "pos": Vector3(0.0, 4.8, -66.0), "yaw": 3.14, "terrain": false},
				{"type": VehicleDB.VehicleType.HOVERBIKE, "pos": Vector3(-68.0, 3.8, 0.0), "yaw": -1.57, "terrain": false},
				{"type": VehicleDB.VehicleType.BUGGY, "pos": Vector3(-14.0, 0.4, 14.0), "yaw": -0.78, "terrain": false},
			]
		"magma_foundry":
			specs = [
				{"type": VehicleDB.VehicleType.VTOL, "pos": Vector3(0.0, 5.4, -64.0), "yaw": 3.14, "terrain": false},
				{"type": VehicleDB.VehicleType.VTOL, "pos": Vector3(0.0, 3.4, 66.0), "yaw": 0.0, "terrain": false},
				{"type": VehicleDB.VehicleType.HOVERBIKE, "pos": Vector3(-15.0, 0.8, 13.0), "yaw": -0.78, "terrain": false},
				{"type": VehicleDB.VehicleType.HOVERBIKE, "pos": Vector3(15.0, 0.8, -13.0), "yaw": 2.35, "terrain": false},
				{"type": VehicleDB.VehicleType.BUGGY, "pos": Vector3(-70.0, 3.4, 8.0), "yaw": -1.57, "terrain": false},
				{"type": VehicleDB.VehicleType.TANK, "pos": Vector3(-70.0, 3.4, -8.0), "yaw": -1.57, "terrain": false},
			]
		_:
			specs = [
				{"type": VehicleDB.VehicleType.BUGGY, "pos": arena_center + Vector3(22.0, 0.0, 0.0), "yaw": 0.0, "terrain": true},
				{"type": VehicleDB.VehicleType.HOVERBIKE, "pos": arena_center + Vector3(-22.0, 0.0, 0.0), "yaw": 0.0, "terrain": true},
			]

	for i in range(specs.size()):
		var s: Dictionary = specs[i]
		var pos: Vector3 = s["pos"]
		if s.get("terrain", false):
			pos.y = get_terrain_height(pos) + (0.9 if s["type"] == VehicleDB.VehicleType.HOVERBIKE else 0.45)
		var v := Vehicle.new()
		v.setup(i + 1, int(s["type"]), pos, float(s["yaw"]))
		vehicles_node.add_child(v)

func _spawn_arena_pickup(items_node: Node, item_scene: PackedScene, pickup_type: String, wid: int, pos: Vector3) -> void:
	var item: Item = item_scene.instantiate()
	item.pickup_type = pickup_type
	item.weapon_id = wid
	item.item_id = new_item_id()
	if pickup_type == "weapon":
		item.item_name = WeaponDB.get_weapon(wid)["name"]
	elif pickup_type == "health":
		item.item_name = "Medkit"
	else:
		item.item_name = "Ammo & Grenades"
	items_node.add_child(item)
	item.global_position = pos
	item.og_pos = pos
	item.sync_pos = pos

func spawn_player(id: int, initial_weapon: int = -1) -> Player:
	if id == 1 and is_dedicated_server:
		return null
	if players.has_node(str(id)):
		return players.get_node(str(id))
	if _player_scene == null:
		_player_scene = ResourceLoader.load(PLAYER_SCENE_PATH) as PackedScene
	var player: Player = _player_scene.instantiate()
	player.peer_id = id
	if initial_weapon >= 0:
		player.equipped_weapon = initial_weapon
	players.add_child(player, true)
	fresh_load = false
	return player

@rpc("call_remote", "any_peer", "reliable")
func remove_ai(id: int) -> void:
	remove_player(id)

func remove_player(id: int) -> void:
	if players == null or not players.has_node(str(id)):
		return
	players.get_node(str(id)).queue_free()

	if is_dedicated_server and not fresh_load and not multiplayer.get_peers():
		print("RELOADED!")
		load_map()

func get_player_name(id: int) -> String:
	if players == null or not players.has_node(str(id)):
		return "The Environment"
	return players.get_node(str(id)).peer_name

func new_item_id() -> int:
	curr_item_id += 1
	return curr_item_id

func get_item(item_id: int) -> Item:
	if map == null:
		return null
	return map.get_node_or_null("Items/%s" % str(item_id))

func get_player(pid: int) -> Player:
	if players == null:
		return null
	return players.get_node_or_null(str(pid))

func get_vehicle(vid: int) -> Vehicle:
	if map == null:
		return null
	return map.get_node_or_null("Vehicles/Vehicle_%d" % vid) as Vehicle

@rpc("call_local", "any_peer", "reliable")
func request_enter_vehicle(vid: int, explicit_player_id: int = 0) -> void:
	if not (multiplayer.is_server() or is_offline_solo):
		return
	var v := get_vehicle(vid)
	if v == null or v.destroyed or v.is_occupied():
		return
	var pid := explicit_player_id
	if pid == 0:
		pid = multiplayer.get_remote_sender_id()
		if pid == 0:
			pid = multiplayer.get_unique_id()
	var p := get_player(pid)
	if p == null or p.dead or p.spawning or p.in_vehicle:
		return
	if p.global_position.distance_squared_to(v.global_position) > 20.0 * 20.0:
		return
	_apply_enter_vehicle_rpc.rpc(vid, pid)

@rpc("call_local", "any_peer", "reliable")
func _apply_enter_vehicle_rpc(vid: int, pid: int) -> void:
	var v := get_vehicle(vid)
	var p := get_player(pid)
	if v == null or p == null or v.destroyed:
		return
	v.set_driver(pid)
	p.attach_to_vehicle(v)
	if map != null and DisplayServer.get_name() != "headless":
		SoundFX.play_3d(map, "vehicle_enter", v.global_position, -2.0, 0.06, 90.0)

@rpc("call_local", "any_peer", "reliable")
func request_exit_vehicle(vid: int, explicit_player_id: int = 0) -> void:
	if not (multiplayer.is_server() or is_offline_solo):
		return
	var v := get_vehicle(vid)
	var pid := explicit_player_id
	if pid == 0:
		pid = multiplayer.get_remote_sender_id()
		if pid == 0:
			pid = multiplayer.get_unique_id()
	if v == null or v.driver_id != pid:
		return
	var exit_pos := v.get_safe_exit_position()
	var exit_vel := Vector3(v.velocity.x * 0.45, maxf(v.velocity.y * 0.3, 4.5), v.velocity.z * 0.45)
	_apply_exit_vehicle_rpc.rpc(vid, pid, exit_pos, exit_vel)

@rpc("call_local", "any_peer", "reliable")
func _apply_exit_vehicle_rpc(vid: int, pid: int, exit_pos: Vector3, exit_vel: Vector3) -> void:
	var v := get_vehicle(vid)
	var p := get_player(pid)
	if v != null and v.driver_id == pid:
		v.set_driver(0)
	if p != null and p.in_vehicle:
		p.detach_from_vehicle(exit_pos, exit_vel)
	if map != null and DisplayServer.get_name() != "headless":
		SoundFX.play_3d(map, "vehicle_exit", exit_pos, -3.0, 0.06, 80.0)

@rpc("call_local", "any_peer", "reliable")
func damage_vehicle(vid: int, damage: float, from_id: int, weapon_name: String = "Gun") -> void:
	var v := get_vehicle(vid)
	if v == null or v.destroyed:
		return
	var prev_driver := v.driver_id
	var will_destroy := (v.hp - damage) <= 0.0
	v.apply_damage(damage, from_id, weapon_name)
	if map != null and from_id == multiplayer.get_unique_id() and prev_driver != from_id:
		ShooterVFX.spawn_damage_number(map, v.global_position + Vector3.UP * 2.4, damage, will_destroy, "DESTROYED! " if will_destroy else "")
		hit_confirmed.emit(from_id, -9999 - vid, damage, will_destroy, will_destroy)

@rpc("call_local", "any_peer", "reliable")
func respawn_vehicle_rpc(vid: int) -> void:
	var v := get_vehicle(vid)
	if v != null:
		v.respawn_vehicle()

@rpc("call_remote", "any_peer", "unreliable")
func sync_vehicle_state(vid: int, pos: Vector3, yaw: float, vel: Vector3, tyaw: float, tpitch: float, boosting: bool, new_hp: float) -> void:
	var v := get_vehicle(vid)
	if v != null:
		v.apply_remote_state(pos, yaw, vel, tyaw, tpitch, boosting, new_hp)

@rpc("call_local", "any_peer", "unreliable")
func broadcast_vehicle_shot(shooter_id: int, muzzle_pos: Vector3, hit_pos: Vector3, hit_normal: Vector3, tracer_color: Color, sound_name: String) -> void:
	if map == null:
		return
	ShooterVFX.spawn_muzzle_flash(map, muzzle_pos, tracer_color, 1.45)
	ShooterVFX.spawn_tracer(map, muzzle_pos, hit_pos, tracer_color, 0.048, 0.09)
	ShooterVFX.spawn_impact_sparks(map, hit_pos, hit_normal, tracer_color, 4)
	SoundFX.play_3d(map, sound_name, muzzle_pos, -1.0 if shooter_id == multiplayer.get_unique_id() else -4.0, 0.08, 190.0)

@rpc("call_local", "any_peer", "reliable")
func pickup(item_id: int, explicit_picker_id: int = 0) -> void:
	if not (multiplayer.is_server() or is_offline_solo):
		return
	var item := get_item(item_id)
	if item == null or item.taken:
		return
	var sender_id := explicit_picker_id
	if sender_id == 0:
		sender_id = multiplayer.get_remote_sender_id()
		if sender_id == 0:
			sender_id = multiplayer.get_unique_id()
	var player := get_player(sender_id)
	if player == null:
		return
	item.mark_taken()
	_grant_pickup_rpc.rpc(sender_id, item.pickup_type, item.weapon_id)

@rpc("call_local", "any_peer", "reliable")
func _grant_pickup_rpc(player_id: int, pickup_type: String, weapon_id: int) -> void:
	var p := get_player(player_id)
	if p == null:
		return
	p.apply_pickup(pickup_type, weapon_id)

@rpc("call_local", "any_peer", "unreliable")
func broadcast_shot(shooter_id: int, weapon_id: int, muzzle_pos: Vector3, hit_points: Array, hit_normals: Array) -> void:
	if map == null:
		return
	var spec := WeaponDB.get_weapon(weapon_id)
	var proj_type: int = spec["projectile"]
	var is_rail := proj_type == WeaponDB.ProjectileType.RAIL_BEAM
	var is_lightning := proj_type == WeaponDB.ProjectileType.LIGHTNING_ARC
	var flash_scale := 1.8 if is_rail else (1.5 if weapon_id == WeaponDB.WeaponId.SHOTGUN or weapon_id == WeaponDB.WeaponId.SNIPER else 1.0)
	ShooterVFX.spawn_muzzle_flash(map, muzzle_pos, spec["tracer_color"], flash_scale)
	SoundFX.play_3d(map, spec["sound"], muzzle_pos, -1.0 if shooter_id == multiplayer.get_unique_id() else -4.0, 0.09, 180.0)

	if is_lightning:
		var prev_pos := muzzle_pos
		for i in range(hit_points.size()):
			var hp: Vector3 = hit_points[i]
			var hn: Vector3 = hit_normals[i] if i < hit_normals.size() else Vector3.UP
			ShooterVFX.spawn_lightning_arc(map, prev_pos, hp, spec["tracer_color"], 6 if i == 0 else 4, 0.16)
			ShooterVFX.spawn_impact_sparks(map, hp, hn, spec["tracer_color"], 4)
			prev_pos = hp
		return

	var tracer_rad: float = spec.get("tracer_radius", 0.028)
	var tracer_dur: float = spec.get("tracer_duration", 0.075)
	var spark_cnt := 2 if hit_points.size() > 3 else 4
	for i in range(hit_points.size()):
		var hp: Vector3 = hit_points[i]
		var hn: Vector3 = hit_normals[i] if i < hit_normals.size() else Vector3.UP
		if is_rail:
			ShooterVFX.spawn_tracer(map, muzzle_pos, hp, spec["tracer_color"], 0.11, 0.32)
			ShooterVFX.spawn_explosion(map, hp, spec["blast_radius"], spec["accent"])
		else:
			ShooterVFX.spawn_tracer(map, muzzle_pos, hp, spec["tracer_color"], tracer_rad, tracer_dur)
			ShooterVFX.spawn_impact_sparks(map, hp, hn, spec["tracer_color"], spark_cnt)

func apply_chain_lightning(origin_pos: Vector3, primary_target: Node, shooter_id: int, chain_damage: float, max_chains: int, chain_radius: float, knockback: float, weapon_label: String) -> Array[Vector3]:
	var chain_points: Array[Vector3] = []
	var hit_nodes: Array = [primary_target]
	var cur_pos := origin_pos
	var radius_sq := chain_radius * chain_radius

	for _step in range(max_chains):
		var best_node: Node3D = null
		var best_pos := Vector3.ZERO
		var best_d2 := radius_sq

		if players != null:
			for node in players.get_children():
				if not (node is Player):
					continue
				var p: Player = node
				if p.dead or p.spawning or p.peer_id == shooter_id or hit_nodes.has(p):
					continue
				var center := p.global_position + Vector3.UP * 0.5
				var d2 := cur_pos.distance_squared_to(center)
				if d2 < best_d2:
					best_d2 = d2
					best_node = p
					best_pos = center

		for barrel in get_tree().get_nodes_in_group("explosive_barrels"):
			if barrel is ExplosiveBarrel and not barrel.exploded and not hit_nodes.has(barrel):
				var bpos: Vector3 = barrel.global_position + Vector3.UP * 0.8
				var d2 := cur_pos.distance_squared_to(bpos)
				if d2 < best_d2:
					best_d2 = d2
					best_node = barrel
					best_pos = bpos

		for veh in get_tree().get_nodes_in_group("vehicles"):
			if veh is Vehicle and not veh.destroyed and veh.driver_id != shooter_id and not hit_nodes.has(veh):
				var vpos: Vector3 = veh.global_position + Vector3.UP * 1.1
				var d2 := cur_pos.distance_squared_to(vpos)
				if d2 < best_d2:
					best_d2 = d2
					best_node = veh
					best_pos = vpos

		if best_node == null:
			break

		hit_nodes.append(best_node)
		chain_points.append(best_pos)
		if best_node is Player:
			var target_p: Player = best_node
			target_p.hurt(chain_damage, shooter_id, weapon_label, false)
			var kb_dir := (best_pos - cur_pos).normalized()
			apply_knockback_rpc.rpc(target_p.peer_id, (kb_dir + Vector3.UP * 0.2).normalized() * knockback)
		elif best_node is ExplosiveBarrel:
			(best_node as ExplosiveBarrel).take_damage(chain_damage, shooter_id)
		elif best_node is Vehicle:
			damage_vehicle.rpc((best_node as Vehicle).vehicle_id, chain_damage, shooter_id, weapon_label)
		cur_pos = best_pos

	return chain_points

@rpc("call_local", "any_peer", "reliable")
func spawn_projectile_rpc(shooter_id: int, kind: int, start_pos: Vector3, dir: Vector3, speed: float, damage: float, radius: float, knockback: float, weapon_label: String) -> void:
	if map == null:
		return
	var proj := ShooterProjectile.new()
	var is_auth := multiplayer.is_server() or is_offline_solo
	proj.setup(kind as ShooterProjectile.Kind, start_pos, dir, speed, shooter_id, damage, radius, knockback, weapon_label, is_auth)
	map.add_child(proj)

	if kind == ShooterProjectile.Kind.ROCKET:
		SoundFX.play_3d(map, "rocket", start_pos, -1.0, 0.08, 170.0)
		ShooterVFX.spawn_muzzle_flash(map, start_pos, Color(1.0, 0.5, 0.1), 1.8)
	elif kind == ShooterProjectile.Kind.MICRO_ROCKET:
		var now_ms := Time.get_ticks_msec()
		var last_ms: int = int(_last_salvo_sfx_ms.get(shooter_id, 0))
		if now_ms - last_ms > 90:
			_last_salvo_sfx_ms[shooter_id] = now_ms
			SoundFX.play_3d(map, "salvo", start_pos, -1.0, 0.07, 175.0)
			ShooterVFX.spawn_muzzle_flash(map, start_pos, Color(1.0, 0.55, 0.15), 1.5)
	elif kind == ShooterProjectile.Kind.GRENADE_SHELL:
		SoundFX.play_3d(map, "thump", start_pos, -1.0, 0.08, 150.0)
		ShooterVFX.spawn_muzzle_flash(map, start_pos, Color(1.0, 0.85, 0.2), 1.3)
	elif kind == ShooterProjectile.Kind.PLASMA_BOLT:
		SoundFX.play_3d(map, "plasma", start_pos, -2.5, 0.08, 140.0)
		ShooterVFX.spawn_muzzle_flash(map, start_pos, Color(0.45, 0.85, 1.0), 1.1)
	elif kind == ShooterProjectile.Kind.FLAME:
		SoundFX.play_3d(map, "flame", start_pos, -6.0, 0.14, 70.0)
		ShooterVFX.spawn_muzzle_flash(map, start_pos, Color(1.0, 0.5, 0.08), 0.9)

func apply_explosion_damage(pos: Vector3, radius: float, max_damage: float, max_knockback: float, shooter_id: int, weapon_label: String, self_damage_mult: float = 0.35) -> void:
	if players != null:
		for node in players.get_children():
			if not (node is Player):
				continue
			var p: Player = node
			if p.dead or p.spawning or p.in_vehicle:
				continue
			var center := p.global_position + Vector3.UP * 0.5
			var dist := center.distance_to(pos)
			if dist > radius:
				continue
			var falloff := clampf(1.0 - (dist / radius) * 0.78, 0.2, 1.0)
			var dmg := max_damage * falloff
			# Self-damage is reduced (or 0 for Impulse Grenades) so rocket/impulse-jumping is chaotic & fun!
			if p.peer_id == shooter_id:
				dmg *= self_damage_mult
			var push_dir := (center - pos)
			if push_dir.length() < 0.25:
				push_dir = Vector3.UP
			else:
				push_dir = push_dir.normalized()
			push_dir = (push_dir + Vector3.UP * 0.65).normalized()
			var impulse := push_dir * (max_knockback * falloff)
			apply_knockback_rpc.rpc(p.peer_id, impulse)
			if dmg > 0.1:
				hurt_player.rpc(p.peer_id, dmg, shooter_id, weapon_label, falloff > 0.88)

	# Trigger nearby explosive barrels for chain reactions!
	for barrel in get_tree().get_nodes_in_group("explosive_barrels"):
		if barrel is ExplosiveBarrel and not barrel.exploded:
			var bdist: float = barrel.global_position.distance_to(pos)
			if bdist <= radius * 1.15:
				barrel.take_damage(max_damage, shooter_id)

	# Damage & push nearby vehicles!
	for veh in get_tree().get_nodes_in_group("vehicles"):
		if veh is Vehicle and not veh.destroyed:
			var vcenter: Vector3 = veh.global_position + Vector3.UP * 1.1
			var vdist := vcenter.distance_to(pos)
			if vdist <= radius * 1.25:
				var falloff := clampf(1.0 - (vdist / (radius * 1.25)) * 0.72, 0.25, 1.0)
				var vdmg := max_damage * falloff * (0.4 if veh.driver_id == shooter_id else 1.0)
				if vdmg > 0.5:
					damage_vehicle.rpc(veh.vehicle_id, vdmg, shooter_id, weapon_label)
				var push_dir := (vcenter - pos)
				push_dir = Vector3.UP if push_dir.length() < 0.25 else (push_dir.normalized() + Vector3.UP * 0.45).normalized()
				veh.add_impulse(push_dir * (max_knockback * falloff))

@rpc("call_local", "any_peer", "unreliable")
func apply_knockback_rpc(id: int, impulse: Vector3) -> void:
	var p := get_player(id)
	if p:
		p.add_knockback(impulse)

@rpc("call_local", "any_peer", "reliable")
func reset() -> void:
	if players != null:
		for p in players.get_children():
			if p is Player:
				p.respawn_full()
	if map != null and map.has_node("Items"):
		for i in map.get_node("Items").get_children():
			if i is Item:
				i.reset()
	for veh in get_tree().get_nodes_in_group("vehicles"):
		if veh is Vehicle:
			veh.respawn_vehicle()
	br_kill_count = 0

@rpc("call_local", "any_peer", "reliable")
func hurt_player(id: int, damage: float, from: int, weapon_name: String = "Gun", is_crit: bool = false) -> void:
	var p := get_player(id)
	if p == null or p.dead or p.spawning:
		return
	p.health -= damage
	p.last_hit = from
	p.last_weapon_hit = weapon_name
	player_hurt.emit(id, from, damage, is_crit)

	if map != null and from == multiplayer.get_unique_id() and id != from:
		ShooterVFX.spawn_damage_number(map, p.global_position + Vector3.UP, damage, is_crit, "CRIT " if is_crit else "")

	var will_kill := p.health <= 0.0
	hit_confirmed.emit(from, id, damage, is_crit, will_kill)

	if id < 0 and (multiplayer.is_server() or is_offline_solo) and p.has_node("AI"):
		p.get_node("AI").hurt(from)

@rpc("call_local", "any_peer", "reliable")
func die(dead_id: int, killer_id: int, weapon_name: String = "Gun") -> void:
	var dead_guy := get_player(dead_id)
	if dead_guy == null:
		return
	if killer_id == 0:
		dead_guy.health = max_health
		return

	var killer := get_player(killer_id)
	player_died.emit(dead_id, killer_id, weapon_name)
	if killer != null and killer_id != dead_id:
		killer.score += 1

	# Chaotic death burst!
	if map != null:
		ShooterVFX.spawn_impact_sparks(map, dead_guy.global_position + Vector3.UP, Vector3.UP, Color(1.0, 0.25, 0.15), 14)

	match active_game_type:
		GAME_TYPES.DEATH_MATCH:
			if killer != null and killer.score >= max_score:
				and_the_winner_is(killer_id)
		GAME_TYPES.BATTLE_ROYALE:
			br_kill_count += 1
			if br_kill_count >= players.get_child_count() - 1:
				and_the_winner_is(killer_id)

func and_the_winner_is(_winner_id: int) -> void:
	if (multiplayer.is_server() or is_offline_solo) and globalstate:
		globalstate.end_game()
