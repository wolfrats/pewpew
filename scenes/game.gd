# Autoloaded singleton managing matches, players, server-authoritative combat RPCs,
# batched binary snapshots, lag compensation, and chaotic arena spawns.
extends Node

signal player_died(dead_id, killer_id, weapon_name)
signal player_hurt(hit_id, from_id, damage, is_crit)
signal hit_confirmed(shooter_id, target_id, damage, is_crit, killed)

const IP_ADDRESS: String = "izumi" #"ca.johnwesthoff.com"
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
const IronCorridorBuilderScript := preload("res://scenes/maps/iron_corridor_builder.gd")
const StormZoneScript := preload("res://scenes/map_features/storm_zone.gd")

const max_health: float = 100.0
const max_score: int = 15
const tdm_max_score: int = 35
const game_timer: float = 20.0
const max_players: int = 30

# Networking cadence constants
const WORLD_SNAPSHOT_INTERVAL: float = 0.05  # 20 Hz batched server -> client snapshots
const HEARTBEAT_RESEND_SEC: float = 0.95     # Force-resend idle entities every ~1s
const PING_SYNC_INTERVAL: float = 2.0        # Broadcast peer ping table to scoreboard
const MAX_CLIENT_SPEED_MPS: float = 125.0    # Generous cap for rocket/impulse jumps while blocking wild teleports

# Default arena bounds (updated dynamically per active map from MapDB)
const ARENA_CENTER := Vector3(280.0, 0.0, -140.0)
const ARENA_RADIUS: float = 155.0

enum GAME_TYPES {
	BATTLE_ROYALE = 13370,
	DEATH_MATCH = 13371,
	TEAM_DEATH_MATCH = 13372,
}

enum Team {
	NONE = 0,
	RED = 1,
	BLUE = 2,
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
var storm_zone: Node3D = null
var player_name: String = "Player"
var server_host: String = IP_ADDRESS
var last_disconnect_reason: String = ""
var curr_item_id: int = 100
var can_start_game: bool = true
var can_join_br: bool = true
var fresh_load: bool = true
var br_kill_count: int = 0
var is_dedicated_server: bool = false
var is_offline_solo: bool = false

var active_game_type: GAME_TYPES = GAME_TYPES.DEATH_MATCH
var team_scores: Dictionary = {Team.RED: 0, Team.BLUE: 0}
var selected_map_id: String = MapDB.MAP_ORDER[0]
var active_map_id: String = ""
var arena_center: Vector3 = ARENA_CENTER
var arena_radius: float = ARENA_RADIUS
var active_outskirts_name: String = "VALLEY OUTSKIRTS"
var active_void_y: float = -80.0
var active_spawn_drop_height: float = 78.0

# Netcode subsystems
var net_metrics: NetMetrics = NetMetrics.new()
var lag_comp: LagCompHistory = LagCompHistory.new()
var peer_pings_ms: Dictionary = {} # peer_id -> ping_ms (replicated for scoreboard)

var _client_welcomed: bool = false
var _snapshot_timer: float = 0.0
var _snapshot_seq: int = 0
var _ping_timer: float = 0.0
var _ping_broadcast_timer: float = 0.0
var _last_world_snap_seq: int = 0
var _has_world_snap_seq: bool = false
var _last_sent_players: Dictionary = {}
var _last_sent_vehicles: Dictionary = {}
var _next_proj_id: int = 1
var _active_projectiles: Dictionary = {} # proj_id -> ShooterProjectile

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
var map_team_spawns: Dictionary = {1: [], 2: []}
var map_team_spawn_yaw: Dictionary = {1: PI, 2: 0.0}
var _ground_height_fn: Callable = Callable()
var _expansion_pickups: Array[Dictionary] = []
var _expansion_barrels: Array[Vector3] = []
var _last_salvo_sfx_ms: Dictionary = {}

func _ready() -> void:
	set_process(false)
	set_physics_process(true)
	_ensure_input_actions()
	SoundFX.preload_async()
	if InputMap.has_action(&"pick_up") and InputMap.action_get_events(&"pick_up").size() > 0:
		pickup_key = InputMap.action_get_events(&"pick_up")[0].as_text().replace(" (Physical)", "")
	if InputMap.has_action(&"enter_vehicle") and InputMap.action_get_events(&"enter_vehicle").size() > 0:
		vehicle_key = InputMap.action_get_events(&"enter_vehicle")[0].as_text().replace(" (Physical)", "")

	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

	main = get_tree().root.get_node_or_null("Main")
	if main == null or main is AudioStreamPlayer:
		return
	globalstate = main.get_node_or_null("GlobalState")
	players = main.get_node_or_null("Players")

	menu = preload("res://scenes/menu.tscn").instantiate()
	main.add_child(menu)

	# Kick off background threaded loading of map, terrain regions, and gameplay scenes immediately!
	_begin_background_preload()

func _exit_tree() -> void:
	if _legacy_items_template != null and is_instance_valid(_legacy_items_template) and not _legacy_items_template.is_inside_tree():
		_legacy_items_template.free()
		_legacy_items_template = null
	if _warm_map != null and is_instance_valid(_warm_map) and not _warm_map.is_inside_tree():
		_warm_map.free()
		_warm_map = null

# ------------------------------------------------------------------------------
# Authority & Time Helpers
# ------------------------------------------------------------------------------

func is_match_authority() -> bool:
	if is_offline_solo:
		return true
	if multiplayer == null or multiplayer.multiplayer_peer == null:
		return false
	return multiplayer.is_server()

func is_online_client() -> bool:
	if is_offline_solo or is_dedicated_server:
		return false
	if multiplayer == null or multiplayer.multiplayer_peer == null:
		return false
	if multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return false
	return not multiplayer.is_server()

func get_net_time() -> float:
	if is_online_client() and net_metrics.has_clock_sync:
		return net_metrics.get_estimated_server_time()
	return Time.get_ticks_msec() / 1000.0

func get_local_ping_ms() -> int:
	if is_offline_solo or not is_online_client():
		return 0
	return net_metrics.get_local_ping_ms()

func get_peer_ping_ms(pid: int) -> int:
	if pid < 0 or is_offline_solo:
		return -1
	if is_match_authority():
		if pid == multiplayer.get_unique_id():
			return 0
		return net_metrics.get_peer_ping_ms(pid)
	if pid == multiplayer.get_unique_id():
		return net_metrics.get_local_ping_ms()
	return int(peer_pings_ms.get(pid, -1))

static func sanitize_player_name(raw: String) -> String:
	var cleaned := raw.strip_edges().replace("[", "").replace("]", "").replace("\n", "").replace("\r", "")
	if cleaned.length() > 16:
		cleaned = cleaned.substr(0, 16)
	return cleaned if cleaned != "" else "ChaosPlayer"

# ------------------------------------------------------------------------------
# Team Deathmatch Helpers
# ------------------------------------------------------------------------------

func is_team_mode() -> bool:
	return active_game_type == GAME_TYPES.TEAM_DEATH_MATCH

func is_friendly(pid_a: int, pid_b: int) -> bool:
	if not is_team_mode() or pid_a == pid_b or pid_a == 0 or pid_b == 0:
		return false
	var pa := get_player(pid_a)
	var pb := get_player(pid_b)
	if pa == null or pb == null:
		return false
	return pa.team_id != Team.NONE and pa.team_id == pb.team_id

func get_team_name(team_id: int) -> String:
	if team_id == Team.RED:
		return "RED"
	if team_id == Team.BLUE:
		return "BLUE"
	return ""

func get_team_color(team_id: int) -> Color:
	if team_id == Team.RED:
		return Color(1.0, 0.28, 0.22)
	if team_id == Team.BLUE:
		return Color(0.22, 0.68, 1.0)
	return Color(1.0, 1.0, 1.0)

func pick_balanced_team() -> int:
	if not is_team_mode():
		return Team.NONE
	var red_total := 0
	var blue_total := 0
	var red_humans := 0
	var blue_humans := 0
	if players != null:
		for node in players.get_children():
			if node is Player:
				var p: Player = node
				if p.team_id == Team.RED:
					red_total += 1
					if p.peer_id > 0:
						red_humans += 1
				elif p.team_id == Team.BLUE:
					blue_total += 1
					if p.peer_id > 0:
						blue_humans += 1
	if blue_total < red_total:
		return Team.BLUE
	if red_total < blue_total:
		return Team.RED
	if blue_humans <= red_humans:
		return Team.BLUE
	return Team.RED

# ------------------------------------------------------------------------------
# Network Tick Loop (Batched Snapshots, Lag Comp Recording, Ping Probes)
# ------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if map == null or is_offline_solo or multiplayer == null or multiplayer.multiplayer_peer == null:
		return
	if multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return

	if is_match_authority():
		var now := Time.get_ticks_msec() / 1000.0
		var vehs := get_tree().get_nodes_in_group("vehicles")
		lag_comp.record_frame(now, players, vehs)

		var peers := multiplayer.get_peers()
		if peers.is_empty():
			return

		_snapshot_timer += delta
		if _snapshot_timer >= WORLD_SNAPSHOT_INTERVAL:
			_snapshot_timer = 0.0
			_server_broadcast_world_snapshot(now, vehs)

		_ping_broadcast_timer += delta
		if _ping_broadcast_timer >= PING_SYNC_INTERVAL:
			_ping_broadcast_timer = 0.0
			var table: Dictionary = {}
			for pid in peers:
				table[pid] = net_metrics.get_peer_ping_ms(pid)
			peer_pings_ms = table
			_sync_peer_pings_rpc.rpc(table)
	elif is_online_client() and _client_welcomed:
		_ping_timer += delta
		if _ping_timer >= NetMetrics.PING_INTERVAL:
			_ping_timer = 0.0
			_net_ping_rpc.rpc_id(
				Server.PEER_ID,
				Time.get_ticks_msec() / 1000.0,
				net_metrics.local_rtt_sec,
				net_metrics.local_jitter_sec
			)

func _server_broadcast_world_snapshot(now: float, vehs: Array) -> void:
	var p_entries: Array = []
	if players != null:
		for node in players.get_children():
			if not (node is Player):
				continue
			var p: Player = node
			var flags := 0
			if p.spawning:
				flags |= NetCodec.FLAG_SPAWNING
			if p.in_vehicle:
				flags |= NetCodec.FLAG_IN_VEHICLE
			if p.dead:
				flags |= NetCodec.FLAG_DEAD
			var pos := p.global_position
			var yaw := p.rotation.y
			var pitch := p.sync_pitch
			var vel := p.velocity

			var prev: Dictionary = _last_sent_players.get(p.peer_id, {})
			var should_send := prev.is_empty()
			if not should_send:
				if (now - float(prev["time"])) >= HEARTBEAT_RESEND_SEC:
					should_send = true
				elif int(prev["flags"]) != flags:
					should_send = true
				elif (prev["pos"] as Vector3).distance_squared_to(pos) > 0.0004:
					should_send = true
				elif absf(angle_difference(float(prev["yaw"]), yaw)) > 0.006:
					should_send = true
				elif absf(float(prev["pitch"]) - pitch) > 0.008:
					should_send = true
				elif vel.length_squared() > 0.02:
					should_send = true

			if should_send:
				p_entries.append({
					"id": p.peer_id,
					"pos": pos,
					"vel": vel,
					"yaw": yaw,
					"pitch": pitch,
					"flags": flags,
				})
				_last_sent_players[p.peer_id] = {
					"pos": pos,
					"yaw": yaw,
					"pitch": pitch,
					"flags": flags,
					"time": now,
				}

	var v_entries: Array = []
	for node in vehs:
		if not (node is Vehicle):
			continue
		var v: Vehicle = node
		if v.destroyed:
			continue
		var pos := v.global_position
		var yaw := v.rotation.y
		var vel := v.velocity
		var tyaw := v.get_turret_yaw()
		var tpitch := v.get_turret_pitch()
		var boosting := v.is_boosting

		var prev_v: Dictionary = _last_sent_vehicles.get(v.vehicle_id, {})
		var send_v := prev_v.is_empty()
		if not send_v:
			if (now - float(prev_v["time"])) >= HEARTBEAT_RESEND_SEC:
				send_v = true
			elif v.driver_id != 0 or vel.length_squared() > 0.04:
				send_v = true
			elif bool(prev_v["boosting"]) != boosting:
				send_v = true
			elif (prev_v["pos"] as Vector3).distance_squared_to(pos) > 0.001:
				send_v = true
			elif absf(angle_difference(float(prev_v["yaw"]), yaw)) > 0.008:
				send_v = true

		if send_v:
			v_entries.append({
				"vid": v.vehicle_id,
				"pos": pos,
				"vel": vel,
				"yaw": yaw,
				"tyaw": tyaw,
				"tpitch": tpitch,
				"boosting": boosting,
			})
			_last_sent_vehicles[v.vehicle_id] = {
				"pos": pos,
				"yaw": yaw,
				"boosting": boosting,
				"time": now,
			}

	if p_entries.is_empty() and v_entries.is_empty():
		return

	_snapshot_seq = (_snapshot_seq + 1) & 0xFFFF
	var buf := NetCodec.encode_world_snapshot(_snapshot_seq, p_entries, v_entries)
	_recv_world_snapshot_rpc.rpc(now, buf)

@rpc("authority", "call_remote", "unreliable")
func _recv_world_snapshot_rpc(server_time: float, buf: PackedByteArray) -> void:
	if not _client_welcomed or map == null:
		return
	var decoded := NetCodec.decode_world_snapshot(buf)
	if decoded.is_empty():
		return
	var seq: int = int(decoded["seq"])
	if _has_world_snap_seq and not NetCodec.is_seq_newer(seq, _last_world_snap_seq):
		return
	_has_world_snap_seq = true
	_last_world_snap_seq = seq

	var local_id := multiplayer.get_unique_id()
	for pe in decoded["players"]:
		var pid: int = int(pe["id"])
		if pid == local_id:
			continue
		var p := get_player(pid)
		if p != null:
			p.push_net_snapshot(seq, server_time, pe["pos"], pe["vel"], float(pe["yaw"]), float(pe["pitch"]), int(pe["flags"]))

	for ve in decoded["vehicles"]:
		var vid: int = int(ve["vid"])
		var v := get_vehicle(vid)
		if v != null and not v.can_local_simulate():
			v.push_net_snapshot(seq, server_time, ve["pos"], ve["vel"], float(ve["yaw"]), float(ve["tyaw"]), float(ve["tpitch"]), bool(ve["boosting"]))

@rpc("any_peer", "call_remote", "unreliable")
func _net_ping_rpc(client_sent_time: float, reported_rtt: float, reported_jitter: float) -> void:
	if not is_match_authority():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0:
		return
	net_metrics.server_record_peer_rtt(sender, reported_rtt, reported_jitter)
	_net_pong_rpc.rpc_id(sender, client_sent_time, Time.get_ticks_msec() / 1000.0)

@rpc("authority", "call_remote", "unreliable")
func _net_pong_rpc(client_sent_time: float, server_time: float) -> void:
	net_metrics.on_client_pong(client_sent_time, server_time)

@rpc("authority", "call_remote", "unreliable")
func _sync_peer_pings_rpc(table: Dictionary) -> void:
	peer_pings_ms = table

# ------------------------------------------------------------------------------
# Client -> Server Kinematic Uploads
# ------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "unreliable")
func upload_client_move_rpc(buf: PackedByteArray) -> void:
	if not is_match_authority() or map == null:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0:
		return
	var decoded := NetCodec.decode_client_move(buf)
	if decoded.is_empty():
		return
	if not net_metrics.server_accept_move_seq(sender, int(decoded["seq"])):
		return
	var p := get_player(sender)
	if p == null or p.dead or p.in_vehicle:
		return

	var new_pos: Vector3 = decoded["pos"]
	if absf(new_pos.x) > 5000.0 or absf(new_pos.y) > 5000.0 or absf(new_pos.z) > 5000.0:
		return

	var now := Time.get_ticks_msec() / 1000.0
	var dt := clampf(now - p.last_net_move_time, 0.015, 0.5)
	if p.last_net_move_time > 0.0:
		var max_step := maxf(MAX_CLIENT_SPEED_MPS * dt, 16.0)
		var delta_vec := new_pos - p.global_position
		if delta_vec.length() > max_step:
			# Snap client back gently if a severe desync/teleport occurred
			_correct_player_pos_rpc.rpc_id(sender, p.global_position, p.velocity)
			return
	p.last_net_move_time = now

	p.global_position = new_pos
	p.velocity = decoded["vel"]
	p.rotation.y = float(decoded["yaw"])
	p.sync_pitch = float(decoded["pitch"])
	p.sync_pos = new_pos
	p.sync_rot = p.rotation_degrees
	var flags: int = int(decoded["flags"])
	# Server only allows spawning to clear (landing from drop), never re-enable arbitrarily
	if p.spawning and (flags & NetCodec.FLAG_SPAWNING) == 0:
		p.spawning = false

	# Authoritative void-fall detection
	if p.global_position.y < active_void_y and not p.dead:
		var killer_id := p.last_hit if p.last_hit != 0 else p.peer_id
		server_damage_player(p.peer_id, 9999.0, killer_id, "The Abyss", false)

@rpc("authority", "call_remote", "unreliable")
func _correct_player_pos_rpc(pos: Vector3, vel: Vector3) -> void:
	var me := get_player(multiplayer.get_unique_id())
	if me != null and not me.in_vehicle and not me.dead:
		me.global_position = pos
		me.velocity = vel

@rpc("any_peer", "call_remote", "unreliable")
func upload_client_vehicle_rpc(buf: PackedByteArray) -> void:
	if not is_match_authority() or map == null:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0:
		return
	var decoded := NetCodec.decode_client_vehicle(buf)
	if decoded.is_empty():
		return
	if not net_metrics.server_accept_vehicle_seq(sender, int(decoded["seq"])):
		return
	var v := get_vehicle(int(decoded["vid"]))
	if v == null or v.destroyed or v.driver_id != sender:
		return
	var new_pos: Vector3 = decoded["pos"]
	if absf(new_pos.x) > 5000.0 or absf(new_pos.y) > 5000.0 or absf(new_pos.z) > 5000.0:
		return
	v.apply_driver_upload(new_pos, float(decoded["yaw"]), decoded["vel"], float(decoded["tyaw"]), float(decoded["tpitch"]), bool(decoded["boosting"]))

# ------------------------------------------------------------------------------
# Join Handshake, Late-Join World Snapshot & Disconnection Handling
# ------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func client_hello_rpc(raw_name: String) -> void:
	if not is_match_authority() or map == null:
		return
	var pid := multiplayer.get_remote_sender_id()
	if pid <= 0:
		return
	if players != null and players.get_child_count() >= max_players + Server.BOT_NAMES.size():
		return

	var clean_name := sanitize_player_name(raw_name)
	var assigned_team := pick_balanced_team() if is_team_mode() else Team.NONE
	var p := spawn_player(pid, -1, assigned_team)
	if p == null:
		return
	p.peer_name = clean_name
	p.last_net_move_time = Time.get_ticks_msec() / 1000.0
	if active_game_type == GAME_TYPES.BATTLE_ROYALE and not fresh_load and globalstate != null and globalstate.is_game_over:
		p.dead = true

	# Force fresh snapshot broadcast on next tick
	_last_sent_players.clear()
	_last_sent_vehicles.clear()

	# Build complete late-join world snapshot for the newly connected client
	var player_list: Array = []
	if players != null:
		for node in players.get_children():
			if node is Player:
				player_list.append(_serialize_player_state(node))

	var taken_items: Array[int] = []
	var items_node := map.get_node_or_null("Items")
	if items_node != null:
		for c in items_node.get_children():
			if c is Item and c.taken:
				taken_items.append(c.item_id)

	var exploded_barrels: Array[String] = []
	for b in get_tree().get_nodes_in_group("explosive_barrels"):
		if b is ExplosiveBarrel and b.exploded:
			exploded_barrels.append(b.name)

	var vehicle_list: Array = []
	for node in get_tree().get_nodes_in_group("vehicles"):
		if node is Vehicle:
			var v: Vehicle = node
			vehicle_list.append({
				"vid": v.vehicle_id,
				"pos": v.global_position,
				"yaw": v.rotation.y,
				"vel": v.velocity,
				"tyaw": v.get_turret_yaw(),
				"tpitch": v.get_turret_pitch(),
				"hp": v.hp,
				"destroyed": v.destroyed,
				"driver_id": v.driver_id,
			})

	var welcome := {
		"map_id": active_map_id,
		"game_type": active_game_type,
		"is_game_over": globalstate.is_game_over if globalstate != null else false,
		"br_kill_count": br_kill_count,
		"team_scores": {Team.RED: int(team_scores.get(Team.RED, 0)), Team.BLUE: int(team_scores.get(Team.BLUE, 0))},
		"server_time": Time.get_ticks_msec() / 1000.0,
		"players": player_list,
		"taken_items": taken_items,
		"exploded_barrels": exploded_barrels,
		"vehicles": vehicle_list,
		"storm": storm_zone.serialize_state() if (storm_zone != null and is_instance_valid(storm_zone)) else {},
	}
	server_welcome_rpc.rpc_id(pid, welcome)

	# Notify all other existing clients about the newly joined human player
	var new_entry := _serialize_player_state(p)
	for other_id in multiplayer.get_peers():
		if other_id != pid:
			remote_player_joined_rpc.rpc_id(other_id, new_entry)

func _serialize_player_state(p: Player) -> Dictionary:
	return {
		"id": p.peer_id,
		"name": p.peer_name,
		"team_id": p.team_id,
		"pos": p.global_position,
		"yaw": p.rotation.y,
		"pitch": p.sync_pitch,
		"health": p.health,
		"score": p.score,
		"dead": p.dead,
		"spawning": p.spawning,
		"weapon": p.equipped_weapon,
		"vehicle_id": p.current_vehicle.vehicle_id if (p.in_vehicle and p.current_vehicle != null and is_instance_valid(p.current_vehicle)) else 0,
	}

@rpc("authority", "call_remote", "reliable")
func server_welcome_rpc(welcome: Dictionary) -> void:
	var server_map_id: String = str(welcome.get("map_id", MapDB.MAP_ORDER[0]))
	if MapDB.is_valid_map(server_map_id):
		selected_map_id = server_map_id
	active_game_type = int(welcome.get("game_type", GAME_TYPES.DEATH_MATCH)) as GAME_TYPES

	# Seed client clock estimate immediately before loading map
	var srv_time := float(welcome.get("server_time", Time.get_ticks_msec() / 1000.0))
	net_metrics.clear()
	net_metrics.on_client_pong(Time.get_ticks_msec() / 1000.0, srv_time)

	# Build map deterministically without spawning local bots/players yet
	load_map(true)

	br_kill_count = int(welcome.get("br_kill_count", 0))
	if welcome.has("team_scores") and welcome["team_scores"] is Dictionary:
		var ts: Dictionary = welcome["team_scores"]
		team_scores = {
			Team.RED: int(ts.get(Team.RED, ts.get(str(Team.RED), 0))),
			Team.BLUE: int(ts.get(Team.BLUE, ts.get(str(Team.BLUE), 0))),
		}
	else:
		team_scores = {Team.RED: 0, Team.BLUE: 0}
	if globalstate != null:
		globalstate.is_game_over = bool(welcome.get("is_game_over", false))
		globalstate.map_id = active_map_id

	# Sync already-taken pickups
	for tid in welcome.get("taken_items", []):
		var it := get_item(int(tid))
		if it != null:
			it.mark_taken()

	# Sync already-exploded barrels
	var barrels_node := map.get_node_or_null("Barrels") if map != null else null
	if barrels_node != null:
		for bname in welcome.get("exploded_barrels", []):
			var b := barrels_node.get_node_or_null(str(bname)) as ExplosiveBarrel
			if b != null:
				b.set_exploded_visual_state(true)

	# Sync vehicle positions, HP & destroyed status
	for vdata in welcome.get("vehicles", []):
		var v := get_vehicle(int(vdata["vid"]))
		if v != null:
			v.apply_welcome_state(vdata)

	# Sync Battle Royale Storm state for late joiners
	if storm_zone != null and is_instance_valid(storm_zone) and welcome.has("storm"):
		var sdata: Dictionary = welcome["storm"]
		if not sdata.is_empty():
			storm_zone.apply_state(sdata)

	# Spawn all players & bots from authoritative roster
	for pdata in welcome.get("players", []):
		_spawn_or_apply_remote_player(pdata)

	_client_welcomed = true
	_ping_timer = NetMetrics.PING_INTERVAL # Trigger first RTT probe immediately

@rpc("authority", "call_remote", "reliable")
func remote_player_joined_rpc(pdata: Dictionary) -> void:
	if not _client_welcomed or map == null:
		return
	_spawn_or_apply_remote_player(pdata)

@rpc("authority", "call_remote", "reliable")
func remote_player_left_rpc(pid: int) -> void:
	remove_player(pid)

func _spawn_or_apply_remote_player(pdata: Dictionary) -> void:
	var pid: int = int(pdata["id"])
	var wid: int = int(pdata.get("weapon", WeaponDB.WeaponId.ASSAULT_RIFLE))
	var tid: int = int(pdata.get("team_id", Team.NONE))
	var p := spawn_player(pid, wid, tid)
	if p == null:
		return
	p.team_id = tid
	p.peer_name = str(pdata.get("name", "Fighter"))
	var pos: Vector3 = pdata.get("pos", p.global_position)
	var yaw: float = float(pdata.get("yaw", 0.0))
	var pitch: float = float(pdata.get("pitch", 0.0))
	p.global_position = pos
	p.rotation.y = yaw
	p.sync_pos = pos
	p.sync_rot = Vector3(0.0, rad_to_deg(yaw), 0.0)
	p.sync_pitch = pitch
	p.health = float(pdata.get("health", max_health))
	p.score = int(pdata.get("score", 0))
	p.dead = bool(pdata.get("dead", false))
	p.spawning = bool(pdata.get("spawning", false))
	p.reset_net_interp(pos, yaw, pitch)

	var vid: int = int(pdata.get("vehicle_id", 0))
	if vid > 0:
		var v := get_vehicle(vid)
		if v != null and not v.destroyed:
			v.set_driver(pid)
			p.attach_to_vehicle(v)

func _on_peer_disconnected(id: int) -> void:
	net_metrics.remove_peer(id)
	_last_sent_players.erase(id)
	peer_pings_ms.erase(id)

	if is_match_authority():
		var p := get_player(id)
		if p != null and p.in_vehicle and p.current_vehicle != null and is_instance_valid(p.current_vehicle):
			var vid := p.current_vehicle.vehicle_id
			var exit_pos := p.current_vehicle.get_safe_exit_position()
			_apply_exit_vehicle_rpc.rpc(vid, id, exit_pos, Vector3.ZERO)
		remove_player(id)
		if not is_offline_solo and not multiplayer.get_peers().is_empty():
			remote_player_left_rpc.rpc(id)
	else:
		remove_player(id)

func _on_server_disconnected() -> void:
	if is_offline_solo or is_dedicated_server:
		return
	return_to_menu("Lost connection to server.")

# ------------------------------------------------------------------------------
# Background Preloading & Map Warmup
# ------------------------------------------------------------------------------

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
	if not OS.has_feature("dedicated_server") and not OS.get_cmdline_user_args().has("--dedicated"):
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

	var items_node := _warm_map.get_node_or_null("Items")
	if items_node != null:
		_warm_map.remove_child(items_node)
		if _legacy_items_template != null and is_instance_valid(_legacy_items_template):
			_legacy_items_template.free()
		_legacy_items_template = items_node

	var grass := _warm_map.get_node_or_null("SimpleGrassTextured")
	if grass != null and "interactive" in grass:
		grass.interactive = false

	var terrain := _warm_map.get_node_or_null("Terrain3D")
	var use_preloaded_regions := terrain != null and not _preloaded_regions.is_empty()
	if terrain != null:
		terrain.collision_mode = 0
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
		&"dash": [KEY_ALT],
		&"grapple": [KEY_T],
		&"crouch_slide": [KEY_C, KEY_CTRL],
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
		&"weapon_13": [KEY_BRACKETLEFT],
		&"weapon_14": [KEY_BRACKETRIGHT],
		&"weapon_15": [KEY_Z],
		&"weapon_16": [KEY_X],
		&"weapon_17": [KEY_B],
		&"weapon_18": [KEY_N],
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
	var mmb_exists := false
	for ev in InputMap.action_get_events(&"throw_grenade"):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_MIDDLE:
			mmb_exists = true
	if not mmb_exists:
		var mmb := InputEventMouseButton.new()
		mmb.button_index = MOUSE_BUTTON_MIDDLE
		InputMap.action_add_event(&"throw_grenade", mmb)
	# Side mouse buttons also trigger Dash (XButton1) and Grapple (XButton2)
	var xb1_exists := false
	for ev in InputMap.action_get_events(&"dash"):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_XBUTTON1:
			xb1_exists = true
	if not xb1_exists:
		var xb1 := InputEventMouseButton.new()
		xb1.button_index = MOUSE_BUTTON_XBUTTON1
		InputMap.action_add_event(&"dash", xb1)
	var xb2_exists := false
	for ev in InputMap.action_get_events(&"grapple"):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_XBUTTON2:
			xb2_exists = true
	if not xb2_exists:
		var xb2 := InputEventMouseButton.new()
		xb2.button_index = MOUSE_BUTTON_XBUTTON2
		InputMap.action_add_event(&"grapple", xb2)

# ------------------------------------------------------------------------------
# Match Lifecycle
# ------------------------------------------------------------------------------

func start_solo(mode: GAME_TYPES, p_name: String, map_id: String = "") -> void:
	is_offline_solo = true
	is_dedicated_server = false
	last_disconnect_reason = ""
	active_game_type = mode
	if map_id != "" and MapDB.is_valid_map(map_id):
		selected_map_id = map_id
	player_name = sanitize_player_name(p_name)
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	load_map(false)

func switch_map(map_id: String) -> void:
	if not MapDB.is_valid_map(map_id):
		return
	selected_map_id = map_id
	load_map(false)

func return_to_menu(reason: String = "") -> void:
	last_disconnect_reason = reason
	_client_welcomed = false
	_active_projectiles.clear()
	_last_sent_players.clear()
	_last_sent_vehicles.clear()
	_has_world_snap_seq = false
	lag_comp.clear()
	net_metrics.clear()
	peer_pings_ms.clear()

	if players != null:
		for p in players.get_children():
			p.free()

	_deactivate_current_map()
	map = null
	storm_zone = null
	active_map_id = ""
	if globalstate != null:
		globalstate.is_game_over = false

	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null
	is_offline_solo = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	if menu == null or not is_instance_valid(menu):
		menu = preload("res://scenes/menu.tscn").instantiate()
		main.add_child(menu)

func _deactivate_current_map() -> void:
	storm_zone = null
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
	if globalstate != null and is_match_authority():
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
		var jitter := 1.8 if dh <= 0.5 else 5.5
		var jx := randf_range(-jitter, jitter)
		var jz := randf_range(-jitter, jitter)
		return Vector3(sp.x + jx, sp.y + dh, sp.z + jz)
	var angle := randf() * TAU
	var dist := randf_range(16.0, arena_radius * 0.88)
	var pos := arena_center + Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
	var ground_y := get_terrain_height(pos)
	return Vector3(pos.x, ground_y + dh, pos.z)

func get_spawn_transform(team_id: int = 0, drop_height: float = -1.0) -> Dictionary:
	var dh := drop_height if drop_height >= 0.0 else active_spawn_drop_height
	var use_chute := dh > 0.5
	if team_id > 0:
		var team_pts: Array = map_team_spawns.get(team_id, [])
		if not team_pts.is_empty():
			var sp: Vector3 = team_pts.pick_random()
			var jitter := 1.6 if not use_chute else 4.0
			var pos := Vector3(sp.x + randf_range(-jitter, jitter), sp.y + dh, sp.z + randf_range(-jitter, jitter))
			var yaw: float = float(map_team_spawn_yaw.get(team_id, PI if team_id == Team.RED else 0.0))
			return {"pos": pos, "yaw": yaw, "use_chute": use_chute}

		# Non-base maps in TDM: assign opposite sides (RED North -Z, BLUE South +Z)
		var side_pts: Array[Vector3] = []
		for pt in map_spawn_points:
			if (team_id == Team.RED and pt.z <= arena_center.z) or (team_id == Team.BLUE and pt.z >= arena_center.z):
				side_pts.append(pt)
		if not side_pts.is_empty():
			var sp2: Vector3 = side_pts.pick_random()
			var j2 := 2.0 if not use_chute else 4.5
			var pos2 := Vector3(sp2.x + randf_range(-j2, j2), sp2.y + dh, sp2.z + randf_range(-j2, j2))
			return {"pos": pos2, "yaw": PI if team_id == Team.RED else 0.0, "use_chute": use_chute}

		var base_ang := randf_range(-PI * 0.85, -PI * 0.15) if team_id == Team.RED else randf_range(PI * 0.15, PI * 0.85)
		var dist := randf_range(arena_radius * 0.42, arena_radius * 0.85)
		var pos3 := arena_center + Vector3(cos(base_ang) * dist, 0.0, sin(base_ang) * dist)
		pos3.y = get_terrain_height(pos3) + dh
		return {"pos": pos3, "yaw": PI if team_id == Team.RED else 0.0, "use_chute": use_chute}

	var fallback_pos := get_random_arena_spawn(dh)
	return {"pos": fallback_pos, "yaw": randf_range(0.0, TAU), "use_chute": use_chute}

func _build_procedural_map(map_id: String) -> Dictionary:
	match map_id:
		"neon_skyport":
			return NeonSkyportBuilderScript.build()
		"magma_foundry":
			return MagmaFoundryBuilderScript.build()
		"sunspire_canyon":
			return SunspireCanyonBuilderScript.build()
		"iron_corridor":
			return IronCorridorBuilderScript.build()
		_:
			return NeonSkyportBuilderScript.build()

func load_map(is_remote_welcome: bool = false) -> void:
	if players != null:
		for p in players.get_children():
			p.free()

	if menu != null and is_instance_valid(menu):
		menu.queue_free()
		menu = null

	_active_projectiles.clear()
	_last_sent_players.clear()
	_last_sent_vehicles.clear()
	_has_world_snap_seq = false
	lag_comp.clear()
	fresh_load = true
	curr_item_id = 100
	br_kill_count = 0
	team_scores = {Team.RED: 0, Team.BLUE: 0}
	map_team_spawns = {1: [], 2: []}
	map_team_spawn_yaw = {1: PI, 2: 0.0}
	_deactivate_current_map()

	var info := _apply_map_metadata(selected_map_id)
	if info["is_scene_map"]:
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

		if _legacy_items_template != null and is_instance_valid(_legacy_items_template):
			var fresh_items := _legacy_items_template.duplicate()
			fresh_items.name = "Items"
			map.add_child(fresh_items)
	else:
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
		map_team_spawns = built.get("team_spawns", {1: [], 2: []})
		map_team_spawn_yaw = built.get("team_spawn_yaw", {1: PI, 2: 0.0})
		_ground_height_fn = built["ground_height_fn"]

	_populate_chaotic_arena()

	# Remote clients receive their authoritative player/bot roster inside server_welcome_rpc!
	if is_remote_welcome:
		return

	if _ai_scene == null:
		_ai_scene = ResourceLoader.load(AI_SCENE_PATH) as PackedScene
	var ai_script = preload("res://player/ai.gd")
	var bot_count: int = Server.BOT_NAMES.size()
	if is_team_mode() and not is_dedicated_server:
		# 6 RED bots + 5 BLUE bots + 1 local BLUE human = balanced 6v6!
		bot_count = mini(11, Server.BOT_NAMES.size())
	for i in range(bot_count):
		var bot_id := -4 - i
		var initial_wid: int = ai_script.pick_random_weapon_id()
		var bot_team: int = (Team.RED if (i % 2 == 0) else Team.BLUE) if is_team_mode() else Team.NONE
		var bot: Player = spawn_player(bot_id, initial_wid, bot_team)
		bot.set_multiplayer_authority(Server.PEER_ID)
		bot.peer_name = Server.BOT_NAMES[i]
		if is_match_authority():
			bot.add_child(_ai_scene.instantiate())

	if not is_dedicated_server:
		var local_id := multiplayer.get_unique_id()
		var local_team: int = Team.BLUE if is_team_mode() else Team.NONE
		var me: Player = spawn_player(local_id, -1, local_team)
		if me:
			me.peer_name = player_name
	if is_match_authority() and globalstate != null:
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
			{"type": "weapon", "wid": WeaponDB.WeaponId.HAND_CANNON, "pos": Vector3(264, 0, -132)},
			{"type": "weapon", "wid": WeaponDB.WeaponId.DOUBLE_BARREL, "pos": Vector3(294, 0, -124)},
			{"type": "weapon", "wid": WeaponDB.WeaponId.BURST_RIFLE, "pos": Vector3(284, 0, -154)},
			{"type": "weapon", "wid": WeaponDB.WeaponId.SAWBLADE_LAUNCHER, "pos": Vector3(254, 0, -142)},
			{"type": "health", "wid": 0, "pos": Vector3(244, 0, -148)},
			{"type": "health", "wid": 0, "pos": Vector3(310, 0, -138)},
			{"type": "health", "wid": 0, "pos": Vector3(276, 0, -184)},
			{"type": "ammo", "wid": 0, "pos": Vector3(260, 0, -104)},
			{"type": "ammo", "wid": 0, "pos": Vector3(296, 0, -176)},
			{"type": "ammo", "wid": 0, "pos": Vector3(178, 0, -158)},
			{"type": "ammo", "wid": 0, "pos": Vector3(382, 0, -144)},
			{"type": "grapple", "wid": 0, "pos": Vector3(258, 0, -118)},
			{"type": "grapple", "wid": 0, "pos": Vector3(304, 0, -160)},
		]
		for p in ground_pickups:
			var pos: Vector3 = p["pos"]
			pos.y = get_terrain_height(pos) + 0.6
			_spawn_arena_pickup(items_node, item_scene, p["type"], p["wid"], pos)

	for ep in _expansion_pickups:
		_spawn_arena_pickup(items_node, item_scene, ep["type"], ep["wid"], ep["pos"])

	var barrel_idx := 0
	for bpos in _expansion_barrels:
		var barrel := ExplosiveBarrel.new()
		barrel.name = "Barrel_%d" % barrel_idx
		barrel_idx += 1
		barrels_node.add_child(barrel)
		barrel.global_position = bpos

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

	var vehicles_node := Node3D.new()
	vehicles_node.name = "Vehicles"
	map.add_child(vehicles_node)
	_spawn_map_vehicles(vehicles_node)

	# Spawn Shrinking Energy Storm in Battle Royale mode!
	storm_zone = null
	if active_game_type == GAME_TYPES.BATTLE_ROYALE:
		var sz = StormZoneScript.new()
		sz.setup(arena_center, arena_radius)
		map.add_child(sz)
		storm_zone = sz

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
		"iron_corridor":
			specs = [
				# RED Citadel Base fleet (North, Z=-200..-232, facing South yaw=PI)
				{"type": VehicleDB.VehicleType.TANK, "pos": Vector3(0.0, 0.45, -198.0), "yaw": PI, "terrain": false},
				{"type": VehicleDB.VehicleType.BUGGY, "pos": Vector3(-15.0, 0.45, -196.0), "yaw": PI, "terrain": false},
				{"type": VehicleDB.VehicleType.HOVERBIKE, "pos": Vector3(15.0, 0.9, -196.0), "yaw": PI, "terrain": false},
				{"type": VehicleDB.VehicleType.VTOL, "pos": Vector3(0.0, 12.45, -230.0), "yaw": PI, "terrain": false},
				# BLUE Bastion Base fleet (South, Z=+200..+232, facing North yaw=0.0)
				{"type": VehicleDB.VehicleType.TANK, "pos": Vector3(0.0, 0.45, 198.0), "yaw": 0.0, "terrain": false},
				{"type": VehicleDB.VehicleType.BUGGY, "pos": Vector3(15.0, 0.45, 196.0), "yaw": 0.0, "terrain": false},
				{"type": VehicleDB.VehicleType.HOVERBIKE, "pos": Vector3(-15.0, 0.9, 196.0), "yaw": 0.0, "terrain": false},
				{"type": VehicleDB.VehicleType.VTOL, "pos": Vector3(0.0, 12.45, 230.0), "yaw": 0.0, "terrain": false},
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
	elif pickup_type == "grapple":
		item.item_name = "Grapple Hook"
	else:
		item.item_name = "Ammo & Grenades"
	items_node.add_child(item)
	item.global_position = pos
	item.og_pos = pos
	item.sync_pos = pos

func spawn_player(id: int, initial_weapon: int = -1, initial_team: int = 0) -> Player:
	if id == Server.PEER_ID and is_dedicated_server:
		return null
	if players == null:
		return null
	if players.has_node(str(id)):
		return players.get_node(str(id))
	if _player_scene == null:
		_player_scene = ResourceLoader.load(PLAYER_SCENE_PATH) as PackedScene
	var player: Player = _player_scene.instantiate()
	player.peer_id = id
	player.team_id = initial_team
	if initial_weapon >= 0:
		player.equipped_weapon = initial_weapon
	players.add_child(player, true)
	fresh_load = false
	return player

func remove_player(id: int) -> void:
	if players == null or not players.has_node(str(id)):
		return
	players.get_node(str(id)).queue_free()

	if is_dedicated_server and not fresh_load and multiplayer.get_peers().is_empty():
		print("All human players left — resetting match.")
		load_map(false)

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

func get_barrel(barrel_name: String) -> ExplosiveBarrel:
	if map == null:
		return null
	return map.get_node_or_null("Barrels/%s" % barrel_name) as ExplosiveBarrel

# ------------------------------------------------------------------------------
# Weapon Selection Sync
# ------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func request_select_weapon_rpc(wid: int) -> void:
	if not is_match_authority():
		return
	var pid := multiplayer.get_remote_sender_id()
	if pid <= 0 or wid < 0 or wid >= WeaponDB.get_weapon_count():
		return
	var p := get_player(pid)
	if p == null or p.dead:
		return
	p.equipped_weapon = wid
	for other in multiplayer.get_peers():
		if other != pid:
			_sync_player_weapon_rpc.rpc_id(other, pid, wid)

@rpc("authority", "call_remote", "reliable")
func _sync_player_weapon_rpc(pid: int, wid: int) -> void:
	var p := get_player(pid)
	if p != null and wid >= 0 and wid < WeaponDB.get_weapon_count():
		p.equipped_weapon = wid

func server_notify_bot_weapon(bot_id: int, wid: int) -> void:
	if is_match_authority() and not is_offline_solo and not multiplayer.get_peers().is_empty():
		_sync_player_weapon_rpc.rpc(bot_id, wid)

# ------------------------------------------------------------------------------
# Vehicles (Authoritative Enter/Exit, Damage, Destruction & Respawn)
# ------------------------------------------------------------------------------

func request_enter_vehicle_local(vid: int, explicit_player_id: int = 0) -> void:
	if is_match_authority():
		var pid := explicit_player_id if explicit_player_id != 0 else multiplayer.get_unique_id()
		_server_handle_enter_vehicle(vid, pid)
	else:
		request_enter_vehicle.rpc_id(Server.PEER_ID, vid)

@rpc("any_peer", "call_remote", "reliable")
func request_enter_vehicle(vid: int, _unused_pid: int = 0) -> void:
	if not is_match_authority():
		return
	var pid := multiplayer.get_remote_sender_id()
	if pid <= 0:
		return
	_server_handle_enter_vehicle(vid, pid)

func _server_handle_enter_vehicle(vid: int, pid: int) -> void:
	var v := get_vehicle(vid)
	if v == null or v.destroyed or v.is_occupied():
		return
	var p := get_player(pid)
	if p == null or p.dead or p.spawning or p.in_vehicle:
		return
	if p.global_position.distance_squared_to(v.global_position) > 20.0 * 20.0:
		return
	if is_offline_solo:
		_apply_enter_vehicle_local(vid, pid)
	else:
		_apply_enter_vehicle_rpc.rpc(vid, pid)

@rpc("authority", "call_local", "reliable")
func _apply_enter_vehicle_rpc(vid: int, pid: int) -> void:
	_apply_enter_vehicle_local(vid, pid)

func _apply_enter_vehicle_local(vid: int, pid: int) -> void:
	var v := get_vehicle(vid)
	var p := get_player(pid)
	if v == null or p == null or v.destroyed:
		return
	v.set_driver(pid)
	p.attach_to_vehicle(v)
	if map != null and DisplayServer.get_name() != "headless":
		SoundFX.play_3d(map, "vehicle_enter", v.global_position, -2.0, 0.06, 90.0)

func request_exit_vehicle_local(vid: int, explicit_player_id: int = 0) -> void:
	if is_match_authority():
		var pid := explicit_player_id if explicit_player_id != 0 else multiplayer.get_unique_id()
		_server_handle_exit_vehicle(vid, pid)
	else:
		request_exit_vehicle.rpc_id(Server.PEER_ID, vid)

@rpc("any_peer", "call_remote", "reliable")
func request_exit_vehicle(vid: int, _unused_pid: int = 0) -> void:
	if not is_match_authority():
		return
	var pid := multiplayer.get_remote_sender_id()
	if pid <= 0:
		return
	_server_handle_exit_vehicle(vid, pid)

func _server_handle_exit_vehicle(vid: int, pid: int) -> void:
	var v := get_vehicle(vid)
	if v == null or v.driver_id != pid:
		return
	var exit_pos := v.get_safe_exit_position()
	var exit_vel := Vector3(v.velocity.x * 0.45, maxf(v.velocity.y * 0.3, 4.5), v.velocity.z * 0.45)
	if is_offline_solo:
		_apply_exit_vehicle_local(vid, pid, exit_pos, exit_vel)
	else:
		_apply_exit_vehicle_rpc.rpc(vid, pid, exit_pos, exit_vel)

@rpc("authority", "call_local", "reliable")
func _apply_exit_vehicle_rpc(vid: int, pid: int, exit_pos: Vector3, exit_vel: Vector3) -> void:
	_apply_exit_vehicle_local(vid, pid, exit_pos, exit_vel)

func _apply_exit_vehicle_local(vid: int, pid: int, exit_pos: Vector3, exit_vel: Vector3) -> void:
	var v := get_vehicle(vid)
	var p := get_player(pid)
	if v != null and v.driver_id == pid:
		v.set_driver(0)
	if p != null and p.in_vehicle:
		p.detach_from_vehicle(exit_pos, exit_vel)
	if map != null and DisplayServer.get_name() != "headless":
		SoundFX.play_3d(map, "vehicle_exit", exit_pos, -3.0, 0.06, 80.0)

func server_damage_vehicle(vid: int, damage: float, from_id: int, weapon_name: String = "Gun") -> void:
	if not is_match_authority():
		return
	var v := get_vehicle(vid)
	if v == null or v.destroyed or damage <= 0.0:
		return
	if v.driver_id != 0 and is_friendly(v.driver_id, from_id):
		return
	var prev_driver := v.driver_id
	var new_hp := maxf(v.hp - damage, 0.0)
	var will_destroy := new_hp <= 0.0
	if is_offline_solo:
		_apply_vehicle_damage_local(vid, damage, new_hp, from_id, prev_driver, will_destroy, weapon_name)
	else:
		_apply_vehicle_damage_rpc.rpc(vid, damage, new_hp, from_id, prev_driver, will_destroy, weapon_name)

@rpc("authority", "call_local", "reliable")
func _apply_vehicle_damage_rpc(vid: int, damage: float, new_hp: float, from_id: int, prev_driver: int, will_destroy: bool, weapon_name: String) -> void:
	_apply_vehicle_damage_local(vid, damage, new_hp, from_id, prev_driver, will_destroy, weapon_name)

func _apply_vehicle_damage_local(vid: int, damage: float, new_hp: float, from_id: int, prev_driver: int, will_destroy: bool, weapon_name: String) -> void:
	var v := get_vehicle(vid)
	if v == null or v.destroyed:
		return
	v.apply_authoritative_damage(new_hp, from_id, weapon_name)
	if map != null and DisplayServer.get_name() != "headless" and from_id == multiplayer.get_unique_id() and prev_driver != from_id:
		ShooterVFX.spawn_damage_number(map, v.global_position + Vector3.UP * 2.4, damage, will_destroy, "DESTROYED! " if will_destroy else "")
		hit_confirmed.emit(from_id, -9999 - vid, damage, will_destroy, will_destroy)

func server_respawn_vehicle(vid: int) -> void:
	if not is_match_authority():
		return
	if is_offline_solo:
		var v := get_vehicle(vid)
		if v != null:
			v.respawn_vehicle()
	else:
		respawn_vehicle_rpc.rpc(vid)

@rpc("authority", "call_local", "reliable")
func respawn_vehicle_rpc(vid: int) -> void:
	var v := get_vehicle(vid)
	if v != null:
		v.respawn_vehicle()

@rpc("authority", "call_remote", "unreliable")
func broadcast_vehicle_shot(shooter_id: int, muzzle_pos: Vector3, hit_pos: Vector3, hit_normal: Vector3, tracer_color: Color, sound_name: String) -> void:
	play_vehicle_shot_vfx(shooter_id, muzzle_pos, hit_pos, hit_normal, tracer_color, sound_name)

func play_vehicle_shot_vfx(shooter_id: int, muzzle_pos: Vector3, hit_pos: Vector3, hit_normal: Vector3, tracer_color: Color, sound_name: String) -> void:
	if map == null or DisplayServer.get_name() == "headless":
		return
	ShooterVFX.spawn_muzzle_flash(map, muzzle_pos, tracer_color, 1.45)
	ShooterVFX.spawn_tracer(map, muzzle_pos, hit_pos, tracer_color, 0.048, 0.09)
	ShooterVFX.spawn_impact_sparks(map, hit_pos, hit_normal, tracer_color, 4)
	SoundFX.play_3d(map, sound_name, muzzle_pos, -1.0 if shooter_id == multiplayer.get_unique_id() else -4.0, 0.08, 190.0)

# ------------------------------------------------------------------------------
# Pickups (Authoritative Validation + Broadcast)
# ------------------------------------------------------------------------------

func request_pickup_local(item_id: int) -> void:
	if is_match_authority():
		_server_handle_pickup(item_id, multiplayer.get_unique_id())
	else:
		pickup.rpc_id(Server.PEER_ID, item_id)

@rpc("any_peer", "call_remote", "reliable")
func pickup(item_id: int, _unused_picker_id: int = 0) -> void:
	if not is_match_authority():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id <= 0:
		return
	_server_handle_pickup(item_id, sender_id)

func _server_handle_pickup(item_id: int, sender_id: int) -> void:
	var item := get_item(item_id)
	if item == null or item.taken:
		return
	var p := get_player(sender_id)
	if p == null or p.dead or p.spawning or p.in_vehicle:
		return
	if p.global_position.distance_squared_to(item.global_position) > 12.0 * 12.0:
		return
	if is_offline_solo:
		_apply_pickup_local(item_id, sender_id, item.pickup_type, item.weapon_id)
	else:
		_apply_pickup_rpc.rpc(item_id, sender_id, item.pickup_type, item.weapon_id)

@rpc("authority", "call_local", "reliable")
func _apply_pickup_rpc(item_id: int, player_id: int, pickup_type: String, weapon_id: int) -> void:
	_apply_pickup_local(item_id, player_id, pickup_type, weapon_id)

func _apply_pickup_local(item_id: int, player_id: int, pickup_type: String, weapon_id: int) -> void:
	var item := get_item(item_id)
	if item != null:
		item.mark_taken()
	var p := get_player(player_id)
	if p != null:
		p.apply_pickup(pickup_type, weapon_id)

func server_respawn_item(item_id: int) -> void:
	if not is_match_authority():
		return
	if is_offline_solo:
		var it := get_item(item_id)
		if it != null:
			it.mark_available()
	else:
		_respawn_item_rpc.rpc(item_id)

@rpc("authority", "call_local", "reliable")
func _respawn_item_rpc(item_id: int) -> void:
	var it := get_item(item_id)
	if it != null:
		it.mark_available()

# ------------------------------------------------------------------------------
# Explosive Barrels (Server-Authoritative Damage, Detonation & Respawn)
# ------------------------------------------------------------------------------

func server_damage_barrel(barrel: ExplosiveBarrel, amount: float, from_id: int) -> void:
	if not is_match_authority() or barrel == null or not is_instance_valid(barrel) or barrel.exploded or amount <= 0.0:
		return
	barrel.hp -= amount
	if barrel.hp <= 0.0:
		barrel.exploded = true
		var bname := barrel.name
		get_tree().create_timer(0.11).timeout.connect(func():
			if map == null:
				return
			var b := get_barrel(bname)
			if b == null or not is_instance_valid(b):
				return
			if is_offline_solo:
				b.play_detonate_effects()
			else:
				_barrel_detonate_rpc.rpc(bname)
			var blast_pos := b.global_position + Vector3.UP * 0.85
			apply_explosion_damage(blast_pos, ExplosiveBarrel.BLAST_RADIUS, ExplosiveBarrel.BLAST_DAMAGE, ExplosiveBarrel.BLAST_KNOCKBACK, from_id, "Explosive Barrel")
			get_tree().create_timer(ExplosiveBarrel.RESPAWN_TIME).timeout.connect(func():
				if map == null:
					return
				var rb := get_barrel(bname)
				if rb == null or not is_instance_valid(rb):
					return
				if is_offline_solo:
					rb.respawn_barrel()
				else:
					_barrel_respawn_rpc.rpc(bname)
			)
		)
	else:
		if is_offline_solo:
			barrel.play_hit_sparks()
		elif not multiplayer.get_peers().is_empty():
			_barrel_spark_rpc.rpc(barrel.name)

@rpc("authority", "call_local", "unreliable")
func _barrel_spark_rpc(barrel_name: String) -> void:
	var b := get_barrel(barrel_name)
	if b != null:
		b.play_hit_sparks()

@rpc("authority", "call_local", "reliable")
func _barrel_detonate_rpc(barrel_name: String) -> void:
	var b := get_barrel(barrel_name)
	if b != null:
		b.play_detonate_effects()

@rpc("authority", "call_local", "reliable")
func _barrel_respawn_rpc(barrel_name: String) -> void:
	var b := get_barrel(barrel_name)
	if b != null:
		b.respawn_barrel()

# ------------------------------------------------------------------------------
# Server-Authoritative Combat: Lag-Compensated Hitscan, Railgun & Tesla
# ------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func request_fire_hitscan_rpc(wid: int, muzzle_pos: Vector3, ray_origin: Vector3, shot_dirs: PackedVector3Array, client_server_time: float) -> void:
	if not is_match_authority() or map == null:
		return
	var shooter_id := multiplayer.get_remote_sender_id()
	if shooter_id <= 0:
		return
	if wid < 0 or wid >= WeaponDB.get_weapon_count():
		return
	if not NetCodec.is_vec3_finite(muzzle_pos) or not NetCodec.is_vec3_finite(ray_origin):
		return
	var shooter := get_player(shooter_id)
	if shooter == null or shooter.dead or shooter.spawning or shooter.in_vehicle:
		return

	var spec := WeaponDB.get_weapon(wid)
	var proj_type: int = int(spec["projectile"])
	if proj_type not in [WeaponDB.ProjectileType.HITSCAN, WeaponDB.ProjectileType.RAIL_BEAM, WeaponDB.ProjectileType.LIGHTNING_ARC]:
		return

	var now := Time.get_ticks_msec() / 1000.0
	var min_rate: float = float(spec["fire_rate"])
	if spec.has("burst_delay"):
		min_rate = minf(min_rate, float(spec["burst_delay"]))
	if not net_metrics.server_check_rate_limit(shooter_id, "last_fire_time", min_rate * 0.72, now):
		return
	if ray_origin.distance_squared_to(shooter.global_position) > 16.0 * 16.0:
		ray_origin = shooter.global_position + Vector3.UP * 0.6
	if muzzle_pos.distance_squared_to(shooter.global_position) > 8.0 * 8.0:
		muzzle_pos = shooter.get_muzzle_global_position()

	var max_pellets: int = int(spec["pellets"])
	if shot_dirs.size() > max_pellets:
		shot_dirs.resize(max_pellets)

	var peer_rtt := net_metrics.get_peer_rtt_sec(shooter_id)
	var est_rewind := now - clampf(peer_rtt * 0.5 + 0.085, 0.0, LagCompHistory.MAX_REWIND_SEC)
	var rewind_time := est_rewind
	if is_finite(client_server_time) and absf(client_server_time - est_rewind) < 0.2:
		rewind_time = clampf(client_server_time, now - LagCompHistory.MAX_REWIND_SEC, now)

	server_execute_hitscan(shooter_id, wid, muzzle_pos, ray_origin, shot_dirs, 1.0, true, rewind_time, false)

func server_execute_hitscan(
	shooter_id: int,
	wid: int,
	muzzle_pos: Vector3,
	ray_origin: Vector3,
	shot_dirs: PackedVector3Array,
	dmg_mult: float = 1.0,
	use_lag_comp: bool = false,
	rewind_time: float = 0.0,
	play_for_shooter: bool = true
) -> void:
	if map == null:
		return
	var shooter := get_player(shooter_id)
	if shooter == null or shooter.dead or shooter.spawning:
		return

	var spec := WeaponDB.get_weapon(wid)
	var proj_type: int = int(spec["projectile"])
	var max_range: float = float(spec["range"])
	var headshot_mult: float = float(spec.get("headshot_mult", 1.5))
	var base_dmg: float = float(spec["damage"]) * dmg_mult
	var space := shooter.get_world_3d().direct_space_state

	var static_exclude: Array[RID] = [shooter.get_rid()]
	var vehicles := get_tree().get_nodes_in_group("vehicles")
	if use_lag_comp:
		for node in vehicles:
			if node is Vehicle and is_instance_valid(node):
				static_exclude.append(node.get_rid())

	var hit_points: Array = []
	var hit_normals: Array = []
	var extra_chain_pts: Array[Vector3] = []

	for raw_dir in shot_dirs:
		if not NetCodec.is_vec3_finite(raw_dir) or raw_dir.length_squared() < 0.0001:
			continue
		var ray_dir := raw_dir.normalized()

		var best_dist := max_range
		var best_pos := ray_origin + ray_dir * max_range
		var best_norm := -ray_dir
		var best_col: Object = null
		var best_headshot := false

		if use_lag_comp:
			# 1. Static geometry & explosive barrels
			var q := PhysicsRayQueryParameters3D.create(ray_origin, ray_origin + ray_dir * max_range)
			q.collision_mask = 1 | 8
			q.exclude = static_exclude
			var res := space.intersect_ray(q)
			if not res.is_empty():
				best_pos = res["position"]
				best_norm = res["normal"]
				best_dist = ray_origin.distance_to(best_pos)
				best_col = res["collider"]

			# 2. Lag-compensated player capsules
			if players != null:
				for node in players.get_children():
					if not (node is Player):
						continue
					var cand: Player = node
					if cand.peer_id == shooter_id or cand.dead or cand.spawning or cand.in_vehicle:
						continue
					var rewound_pos := lag_comp.sample_player_pos(cand.peer_id, rewind_time, cand.global_position)
					var phit := LagCompHistory.intersect_ray_player_capsule(ray_origin, ray_dir, best_dist, rewound_pos)
					if not phit.is_empty() and float(phit["dist"]) < best_dist:
						best_dist = float(phit["dist"])
						best_pos = phit["position"]
						best_norm = phit["normal"]
						best_col = cand
						best_headshot = bool(phit["is_headshot"])

			# 3. Lag-compensated vehicles
			for node in vehicles:
				if not (node is Vehicle):
					continue
				var veh: Vehicle = node
				if veh.destroyed:
					continue
				var vpose := lag_comp.sample_vehicle_pose(
					veh.vehicle_id,
					rewind_time,
					veh.global_position,
					veh.rotation.y,
					veh.spec.get("body_size", Vector3(2.8, 1.5, 4.4))
				)
				var vhit := LagCompHistory.intersect_ray_vehicle_obb(ray_origin, ray_dir, best_dist, vpose["pos"], float(vpose["yaw"]), vpose["size"])
				if not vhit.is_empty() and float(vhit["dist"]) < best_dist:
					best_dist = float(vhit["dist"])
					best_pos = vhit["position"]
					best_norm = vhit["normal"]
					best_col = veh
					best_headshot = false
		else:
			var q := PhysicsRayQueryParameters3D.create(ray_origin, ray_origin + ray_dir * max_range)
			q.collision_mask = 1 | 2 | 8
			q.exclude = [shooter.get_rid()]
			var res := space.intersect_ray(q)
			if not res.is_empty():
				best_pos = res["position"]
				best_norm = res["normal"]
				best_col = res["collider"]
				if best_col is Player:
					best_headshot = best_pos.y > (best_col as Player).global_position.y + 0.42

		hit_points.append(best_pos)
		hit_normals.append(best_norm)

		if best_col != null:
			if best_col is Player:
				var target_p: Player = best_col
				if not target_p.dead and not target_p.spawning and not is_friendly(target_p.peer_id, shooter_id):
					var dmg := base_dmg * (headshot_mult if (best_headshot and shooter_id > 0) else 1.0)
					server_damage_player(target_p.peer_id, dmg, shooter_id, spec["name"], best_headshot and shooter_id > 0)
					if shooter_id > 0:
						var kb := (ray_dir + Vector3.UP * 0.25).normalized() * float(spec["knockback"])
						server_apply_knockback(target_p.peer_id, kb)
			elif best_col is ExplosiveBarrel:
				server_damage_barrel(best_col as ExplosiveBarrel, float(spec["damage"]), shooter_id)
			elif best_col is Vehicle and not (best_col as Vehicle).destroyed:
				var vmult := 0.65 if shooter_id < 0 else 1.0
				server_damage_vehicle((best_col as Vehicle).vehicle_id, float(spec["damage"]) * vmult, shooter_id, spec["name"])

			if proj_type == WeaponDB.ProjectileType.RAIL_BEAM:
				var rail_mult := 0.45 if shooter_id < 0 else 0.6
				apply_explosion_damage(best_pos, float(spec["blast_radius"]), float(spec["damage"]) * rail_mult, float(spec["knockback"]), shooter_id, spec["name"])
			elif proj_type == WeaponDB.ProjectileType.LIGHTNING_ARC and (best_col is Player or best_col is ExplosiveBarrel or best_col is Vehicle):
				var chain_mult := 0.38 if shooter_id < 0 else 0.65
				var chain_pts := apply_chain_lightning(
					best_pos,
					best_col,
					shooter_id,
					float(spec["damage"]) * chain_mult,
					int(spec.get("chain_count", 2)),
					float(spec.get("chain_radius", 18.0)),
					float(spec["knockback"]) * 0.7,
					spec["name"]
				)
				for cp in chain_pts:
					hit_points.append(cp)
					hit_normals.append(Vector3.UP)
					extra_chain_pts.append(cp)

	if is_offline_solo:
		play_shot_vfx(shooter_id, wid, muzzle_pos, hit_points, hit_normals)
	else:
		if play_for_shooter and DisplayServer.get_name() != "headless":
			play_shot_vfx(shooter_id, wid, muzzle_pos, hit_points, hit_normals)
		for peer_id in multiplayer.get_peers():
			if peer_id == shooter_id and not play_for_shooter:
				# Send any server-computed Tesla chain arcs or Railgun blast back to shooter
				if proj_type == WeaponDB.ProjectileType.LIGHTNING_ARC and not extra_chain_pts.is_empty():
					_show_lightning_chains_rpc.rpc_id(peer_id, wid, hit_points[0], extra_chain_pts)
				elif proj_type == WeaponDB.ProjectileType.RAIL_BEAM and not hit_points.is_empty():
					_show_rail_impact_rpc.rpc_id(peer_id, wid, hit_points[0])
				continue
			broadcast_shot.rpc_id(peer_id, shooter_id, wid, muzzle_pos, hit_points, hit_normals)

@rpc("authority", "call_remote", "unreliable")
func _show_lightning_chains_rpc(weapon_id: int, origin: Vector3, chain_points: Array) -> void:
	if map == null or DisplayServer.get_name() == "headless":
		return
	var spec := WeaponDB.get_weapon(weapon_id)
	var prev := origin
	for cp in chain_points:
		var pt: Vector3 = cp
		ShooterVFX.spawn_lightning_arc(map, prev, pt, spec["tracer_color"], 4, 0.16)
		ShooterVFX.spawn_impact_sparks(map, pt, Vector3.UP, spec["tracer_color"], 4)
		prev = pt

@rpc("authority", "call_remote", "unreliable")
func _show_rail_impact_rpc(weapon_id: int, pos: Vector3) -> void:
	if map == null or DisplayServer.get_name() == "headless":
		return
	var spec := WeaponDB.get_weapon(weapon_id)
	ShooterVFX.spawn_explosion(map, pos, float(spec["blast_radius"]), spec["accent"])

@rpc("authority", "call_remote", "unreliable")
func broadcast_shot(shooter_id: int, weapon_id: int, muzzle_pos: Vector3, hit_points: Array, hit_normals: Array) -> void:
	play_shot_vfx(shooter_id, weapon_id, muzzle_pos, hit_points, hit_normals)

func play_shot_vfx(shooter_id: int, weapon_id: int, muzzle_pos: Vector3, hit_points: Array, hit_normals: Array) -> void:
	if map == null or DisplayServer.get_name() == "headless":
		return
	var spec := WeaponDB.get_weapon(weapon_id)
	var proj_type: int = int(spec["projectile"])
	var is_rail := proj_type == WeaponDB.ProjectileType.RAIL_BEAM
	var is_lightning := proj_type == WeaponDB.ProjectileType.LIGHTNING_ARC
	var flash_scale := 1.8 if is_rail else (1.55 if weapon_id in [WeaponDB.WeaponId.SHOTGUN, WeaponDB.WeaponId.SNIPER, WeaponDB.WeaponId.DOUBLE_BARREL, WeaponDB.WeaponId.HAND_CANNON] else 1.0)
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

	var tracer_rad: float = float(spec.get("tracer_radius", 0.028))
	var tracer_dur: float = float(spec.get("tracer_duration", 0.075))
	var spark_cnt := 2 if hit_points.size() > 3 else 4
	for i in range(hit_points.size()):
		var hp: Vector3 = hit_points[i]
		var hn: Vector3 = hit_normals[i] if i < hit_normals.size() else Vector3.UP
		if is_rail:
			ShooterVFX.spawn_tracer(map, muzzle_pos, hp, spec["tracer_color"], 0.11, 0.32)
			ShooterVFX.spawn_explosion(map, hp, float(spec["blast_radius"]), spec["accent"])
		else:
			ShooterVFX.spawn_tracer(map, muzzle_pos, hp, spec["tracer_color"], tracer_rad, tracer_dur)
			ShooterVFX.spawn_impact_sparks(map, hp, hn, spec["tracer_color"], spark_cnt)

# ------------------------------------------------------------------------------
# Server-Authoritative Vehicle Weapons
# ------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func request_fire_vehicle_weapon_rpc(vid: int, is_primary: bool, muzzle_pos: Vector3, aim_point: Vector3, client_server_time: float) -> void:
	if not is_match_authority() or map == null:
		return
	var shooter_id := multiplayer.get_remote_sender_id()
	if shooter_id <= 0:
		return
	if not NetCodec.is_vec3_finite(muzzle_pos) or not NetCodec.is_vec3_finite(aim_point):
		return
	var v := get_vehicle(vid)
	if v == null or v.destroyed or v.driver_id != shooter_id:
		return
	var wspec: Dictionary = v.spec.get("primary_weapon" if is_primary else "secondary_weapon", {})
	if wspec.is_empty() or wspec.get("kind", "zoom") == "zoom":
		return
	var now := Time.get_ticks_msec() / 1000.0
	var rl_key := "last_veh_primary_time" if is_primary else "last_veh_secondary_time"
	if not net_metrics.server_check_rate_limit(shooter_id, rl_key, float(wspec["fire_rate"]) * 0.72, now):
		return
	if muzzle_pos.distance_squared_to(v.global_position) > 12.0 * 12.0:
		muzzle_pos = v._get_muzzle_pos(is_primary)

	var peer_rtt := net_metrics.get_peer_rtt_sec(shooter_id)
	var est_rewind := now - clampf(peer_rtt * 0.5 + 0.085, 0.0, LagCompHistory.MAX_REWIND_SEC)
	var rewind_time := est_rewind
	if is_finite(client_server_time) and absf(client_server_time - est_rewind) < 0.2:
		rewind_time = clampf(client_server_time, now - LagCompHistory.MAX_REWIND_SEC, now)

	server_execute_vehicle_weapon(v, wspec, muzzle_pos, aim_point, shooter_id, false, true, rewind_time, false)

func server_execute_vehicle_weapon(
	v: Vehicle,
	wspec: Dictionary,
	muzzle_pos: Vector3,
	aim_point: Vector3,
	shooter_id: int,
	is_ai: bool,
	use_lag_comp: bool = false,
	rewind_time: float = 0.0,
	play_for_shooter: bool = true
) -> void:
	if map == null or v == null or v.destroyed:
		return
	var kind: String = str(wspec.get("kind", "hitscan"))
	var base_dir := (aim_point - muzzle_pos).normalized()
	if base_dir.length_squared() < 0.01:
		base_dir = -v.global_transform.basis.z
	var spread: float = float(wspec.get("spread", 0.015)) * (1.8 if is_ai else 1.0)
	var dmg_mult := 0.58 if is_ai else 1.0
	var weapon_label: String = "%s %s" % [v.spec["short_name"], wspec["name"]]

	if kind == "hitscan":
		var shot_dir := v._apply_spread(base_dir, spread)
		var max_range: float = float(wspec.get("range", 300.0))
		var space := v.get_world_3d().direct_space_state
		var drv := v.get_driver()
		var vehicles := get_tree().get_nodes_in_group("vehicles")

		var best_dist := max_range
		var hit_pos := muzzle_pos + shot_dir * max_range
		var hit_norm := -shot_dir
		var best_col: Object = null

		if use_lag_comp:
			var exclude_rids: Array[RID] = [v.get_rid()]
			if drv != null and is_instance_valid(drv):
				exclude_rids.append(drv.get_rid())
			for node in vehicles:
				if node is Vehicle and is_instance_valid(node) and node != v:
					exclude_rids.append(node.get_rid())
			var q := PhysicsRayQueryParameters3D.create(muzzle_pos, muzzle_pos + shot_dir * max_range)
			q.collision_mask = 1 | 8
			q.exclude = exclude_rids
			var res := space.intersect_ray(q)
			if not res.is_empty():
				hit_pos = res["position"]
				hit_norm = res["normal"]
				best_dist = muzzle_pos.distance_to(hit_pos)
				best_col = res["collider"]

			if players != null:
				for node in players.get_children():
					if not (node is Player):
						continue
					var cand: Player = node
					if cand.peer_id == shooter_id or cand.dead or cand.spawning or cand.in_vehicle:
						continue
					var rpos := lag_comp.sample_player_pos(cand.peer_id, rewind_time, cand.global_position)
					var phit := LagCompHistory.intersect_ray_player_capsule(muzzle_pos, shot_dir, best_dist, rpos)
					if not phit.is_empty() and float(phit["dist"]) < best_dist:
						best_dist = float(phit["dist"])
						hit_pos = phit["position"]
						hit_norm = phit["normal"]
						best_col = cand

			for node in vehicles:
				if not (node is Vehicle) or node == v or node.destroyed:
					continue
				var ov: Vehicle = node
				var vpose := lag_comp.sample_vehicle_pose(ov.vehicle_id, rewind_time, ov.global_position, ov.rotation.y, ov.spec.get("body_size", Vector3(2.8, 1.5, 4.4)))
				var vhit := LagCompHistory.intersect_ray_vehicle_obb(muzzle_pos, shot_dir, best_dist, vpose["pos"], float(vpose["yaw"]), vpose["size"])
				if not vhit.is_empty() and float(vhit["dist"]) < best_dist:
					best_dist = float(vhit["dist"])
					hit_pos = vhit["position"]
					hit_norm = vhit["normal"]
					best_col = ov
		else:
			var exclude_rids: Array[RID] = [v.get_rid()]
			if drv != null and is_instance_valid(drv):
				exclude_rids.append(drv.get_rid())
			var q := PhysicsRayQueryParameters3D.create(muzzle_pos, muzzle_pos + shot_dir * max_range)
			q.collision_mask = 1 | 2 | 8
			q.exclude = exclude_rids
			var res := space.intersect_ray(q)
			if not res.is_empty():
				hit_pos = res["position"]
				hit_norm = res["normal"]
				best_col = res["collider"]

		if best_col != null:
			var dmg: float = float(wspec["damage"]) * dmg_mult
			if best_col is Player and not (best_col as Player).dead and not (best_col as Player).spawning and not is_friendly((best_col as Player).peer_id, shooter_id):
				server_damage_player((best_col as Player).peer_id, dmg, shooter_id, weapon_label, false)
				var kb := (shot_dir + Vector3.UP * 0.2).normalized() * float(wspec.get("knockback", 6.0))
				server_apply_knockback((best_col as Player).peer_id, kb)
			elif best_col is ExplosiveBarrel:
				server_damage_barrel(best_col as ExplosiveBarrel, dmg, shooter_id)
			elif best_col is Vehicle and best_col != v and not (best_col as Vehicle).destroyed:
				server_damage_vehicle((best_col as Vehicle).vehicle_id, dmg, shooter_id, weapon_label)

		var tcol: Color = wspec.get("tracer_color", v.spec["accent"])
		var sname: String = str(wspec.get("sound", "autocannon"))
		if is_offline_solo:
			play_vehicle_shot_vfx(shooter_id, muzzle_pos, hit_pos, hit_norm, tcol, sname)
		else:
			if play_for_shooter and DisplayServer.get_name() != "headless":
				play_vehicle_shot_vfx(shooter_id, muzzle_pos, hit_pos, hit_norm, tcol, sname)
			for pid in multiplayer.get_peers():
				if pid == shooter_id and not play_for_shooter:
					continue
				broadcast_vehicle_shot.rpc_id(pid, shooter_id, muzzle_pos, hit_pos, hit_norm, tcol, sname)
	else:
		var proj_kind := ShooterProjectile.Kind.ROCKET
		if kind == "plasma":
			proj_kind = ShooterProjectile.Kind.PLASMA_BOLT
		elif kind == "micro_rocket":
			proj_kind = ShooterProjectile.Kind.MICRO_ROCKET
		var count: int = int(wspec.get("pellets", 1))
		for i in range(count):
			var shot_dir := v._apply_spread(base_dir, spread)
			var spawn_p := muzzle_pos
			if v.vehicle_type == VehicleDB.VehicleType.VTOL and count == 2:
				var side := -1.45 if i == 0 else 1.45
				spawn_p = v._turret_pitch.to_global(Vector3(side, 0.36, 0.25)) if v._turret_pitch != null else muzzle_pos
			server_spawn_projectile(
				shooter_id,
				proj_kind,
				spawn_p + shot_dir * 0.55,
				shot_dir,
				float(wspec.get("projectile_speed", 90.0)),
				float(wspec["damage"]) * dmg_mult,
				float(wspec.get("blast_radius", 8.0)),
				float(wspec.get("knockback", 28.0)),
				weapon_label
			)

# ------------------------------------------------------------------------------
# Server-Authoritative Projectiles & Deterministic Detonation Sync
# ------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func request_fire_projectile_rpc(id_val: int, is_grenade: bool, start_pos: Vector3, shot_dirs: PackedVector3Array) -> void:
	if not is_match_authority() or map == null:
		return
	var shooter_id := multiplayer.get_remote_sender_id()
	if shooter_id <= 0 or not NetCodec.is_vec3_finite(start_pos):
		return
	var shooter := get_player(shooter_id)
	if shooter == null or shooter.dead or shooter.spawning or shooter.in_vehicle:
		return
	if start_pos.distance_squared_to(shooter.global_position) > 9.0 * 9.0:
		start_pos = shooter.get_muzzle_global_position()

	var now := Time.get_ticks_msec() / 1000.0
	if is_grenade:
		if id_val < 0 or id_val >= WeaponDB.get_grenade_count():
			return
		if not net_metrics.server_check_rate_limit(shooter_id, "last_grenade_time", 0.42, now):
			return
		if shot_dirs.is_empty():
			return
		var gspec := WeaponDB.get_grenade(id_val)
		var gkind := ShooterProjectile.Kind.FRAG
		if id_val == WeaponDB.GrenadeId.CLUSTER:
			gkind = ShooterProjectile.Kind.CLUSTER
		elif id_val == WeaponDB.GrenadeId.STICKY:
			gkind = ShooterProjectile.Kind.STICKY
		elif id_val == WeaponDB.GrenadeId.IMPULSE:
			gkind = ShooterProjectile.Kind.IMPULSE
		elif id_val == WeaponDB.GrenadeId.VORTEX:
			gkind = ShooterProjectile.Kind.VORTEX_GRENADE
		elif id_val == WeaponDB.GrenadeId.INCENDIARY:
			gkind = ShooterProjectile.Kind.INCENDIARY
		var dir := shot_dirs[0]
		if not NetCodec.is_vec3_finite(dir) or dir.length_squared() < 0.0001:
			return
		server_spawn_projectile(
			shooter_id,
			gkind,
			start_pos,
			dir.normalized(),
			float(gspec["speed"]),
			float(gspec["damage"]),
			float(gspec["blast_radius"]),
			float(gspec["knockback"]),
			str(gspec["name"])
		)
	else:
		if id_val < 0 or id_val >= WeaponDB.get_weapon_count():
			return
		var spec := WeaponDB.get_weapon(id_val)
		if not net_metrics.server_check_rate_limit(shooter_id, "last_fire_time", float(spec["fire_rate"]) * 0.72, now):
			return
		var proj_type: int = int(spec["projectile"])
		var kind := ShooterProjectile.Kind.ROCKET
		match proj_type:
			WeaponDB.ProjectileType.ROCKET:
				kind = ShooterProjectile.Kind.ROCKET
			WeaponDB.ProjectileType.GRENADE_SHELL:
				kind = ShooterProjectile.Kind.GRENADE_SHELL
			WeaponDB.ProjectileType.PLASMA_BOLT:
				kind = ShooterProjectile.Kind.PLASMA_BOLT
			WeaponDB.ProjectileType.FLAME:
				kind = ShooterProjectile.Kind.FLAME
			WeaponDB.ProjectileType.MICRO_ROCKET:
				kind = ShooterProjectile.Kind.MICRO_ROCKET
			WeaponDB.ProjectileType.SAWBLADE:
				kind = ShooterProjectile.Kind.SAWBLADE
			WeaponDB.ProjectileType.BLACK_HOLE:
				kind = ShooterProjectile.Kind.BLACK_HOLE
			WeaponDB.ProjectileType.BFG_ORB:
				kind = ShooterProjectile.Kind.BFG_ORB
			_:
				return
		var max_count: int = int(spec.get("pellets", 1))
		var count := mini(shot_dirs.size(), max_count)
		for i in range(count):
			var d := shot_dirs[i]
			if not NetCodec.is_vec3_finite(d) or d.length_squared() < 0.0001:
				continue
			var nd := d.normalized()
			server_spawn_projectile(
				shooter_id,
				kind,
				start_pos + nd * 0.5,
				nd,
				float(spec["projectile_speed"]),
				float(spec["damage"]),
				float(spec["blast_radius"]),
				float(spec["knockback"]),
				str(spec["name"])
			)

func server_spawn_projectile(shooter_id: int, kind: int, start_pos: Vector3, dir: Vector3, speed: float, damage: float, radius: float, knockback: float, weapon_label: String) -> void:
	if not is_match_authority() or map == null:
		return
	var proj_id := _next_proj_id
	_next_proj_id += 1
	var rng_seed := int(randi())
	if is_offline_solo:
		_spawn_projectile_local(proj_id, shooter_id, kind, start_pos, dir, speed, damage, radius, knockback, weapon_label, rng_seed)
	elif kind == ShooterProjectile.Kind.FLAME:
		_spawn_projectile_unreliable_rpc.rpc(proj_id, shooter_id, kind, start_pos, dir, speed, damage, radius, knockback, weapon_label, rng_seed)
	else:
		_spawn_projectile_reliable_rpc.rpc(proj_id, shooter_id, kind, start_pos, dir, speed, damage, radius, knockback, weapon_label, rng_seed)

@rpc("authority", "call_local", "reliable")
func _spawn_projectile_reliable_rpc(proj_id: int, shooter_id: int, kind: int, start_pos: Vector3, dir: Vector3, speed: float, damage: float, radius: float, knockback: float, weapon_label: String, rng_seed: int) -> void:
	_spawn_projectile_local(proj_id, shooter_id, kind, start_pos, dir, speed, damage, radius, knockback, weapon_label, rng_seed)

@rpc("authority", "call_local", "unreliable")
func _spawn_projectile_unreliable_rpc(proj_id: int, shooter_id: int, kind: int, start_pos: Vector3, dir: Vector3, speed: float, damage: float, radius: float, knockback: float, weapon_label: String, rng_seed: int) -> void:
	_spawn_projectile_local(proj_id, shooter_id, kind, start_pos, dir, speed, damage, radius, knockback, weapon_label, rng_seed)

func _spawn_projectile_local(proj_id: int, shooter_id: int, kind: int, start_pos: Vector3, dir: Vector3, speed: float, damage: float, radius: float, knockback: float, weapon_label: String, rng_seed: int) -> void:
	if map == null:
		return
	var proj := ShooterProjectile.new()
	var is_auth := is_match_authority()
	proj.proj_id = proj_id
	proj.rng_seed = rng_seed
	proj.setup(kind as ShooterProjectile.Kind, start_pos, dir, speed, shooter_id, damage, radius, knockback, weapon_label, is_auth)
	if proj_id > 0:
		_active_projectiles[proj_id] = proj
	map.add_child(proj)

	if DisplayServer.get_name() == "headless":
		return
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
	elif kind == ShooterProjectile.Kind.SAWBLADE:
		SoundFX.play_3d(map, "sawblade", start_pos, -1.5, 0.08, 150.0)
		ShooterVFX.spawn_muzzle_flash(map, start_pos, Color(1.0, 0.58, 0.12), 1.35)
	elif kind == ShooterProjectile.Kind.BLACK_HOLE:
		SoundFX.play_3d(map, "vortex", start_pos, 0.5, 0.06, 185.0)
		ShooterVFX.spawn_muzzle_flash(map, start_pos, Color(0.82, 0.24, 1.0), 1.9)
	elif kind == ShooterProjectile.Kind.BFG_ORB:
		SoundFX.play_3d(map, "bfg", start_pos, 2.0, 0.05, 220.0)
		ShooterVFX.spawn_muzzle_flash(map, start_pos, Color(0.22, 1.0, 0.38), 2.3)

func unregister_projectile(proj_id: int) -> void:
	if proj_id > 0:
		_active_projectiles.erase(proj_id)

func server_notify_projectile_detonated(proj_id: int, pos: Vector3, kind: int) -> void:
	unregister_projectile(proj_id)
	if not is_match_authority() or is_offline_solo or proj_id <= 0 or multiplayer.get_peers().is_empty():
		return
	if kind == ShooterProjectile.Kind.FLAME:
		_detonate_projectile_unreliable_rpc.rpc(proj_id, pos)
	else:
		_detonate_projectile_reliable_rpc.rpc(proj_id, pos)

@rpc("authority", "call_remote", "reliable")
func _detonate_projectile_reliable_rpc(proj_id: int, pos: Vector3) -> void:
	_apply_remote_projectile_detonation(proj_id, pos)

@rpc("authority", "call_remote", "unreliable")
func _detonate_projectile_unreliable_rpc(proj_id: int, pos: Vector3) -> void:
	_apply_remote_projectile_detonation(proj_id, pos)

func _apply_remote_projectile_detonation(proj_id: int, pos: Vector3) -> void:
	var proj = _active_projectiles.get(proj_id, null)
	_active_projectiles.erase(proj_id)
	if proj != null and is_instance_valid(proj):
		(proj as ShooterProjectile).detonate_at(pos)

# ------------------------------------------------------------------------------
# Explosions, Chain Lightning & Knockback (Server-Authoritative)
# ------------------------------------------------------------------------------

func apply_chain_lightning(origin_pos: Vector3, primary_target: Node, shooter_id: int, chain_damage: float, max_chains: int, chain_radius: float, knockback: float, weapon_label: String) -> Array[Vector3]:
	var chain_points: Array[Vector3] = []
	if not is_match_authority():
		return chain_points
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
				if p.dead or p.spawning or p.peer_id == shooter_id or hit_nodes.has(p) or is_friendly(p.peer_id, shooter_id):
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
			if veh is Vehicle and not veh.destroyed and veh.driver_id != shooter_id and not is_friendly(veh.driver_id, shooter_id) and not hit_nodes.has(veh):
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
			server_damage_player(target_p.peer_id, chain_damage, shooter_id, weapon_label, false)
			var kb_dir := (best_pos - cur_pos).normalized()
			server_apply_knockback(target_p.peer_id, (kb_dir + Vector3.UP * 0.2).normalized() * knockback)
		elif best_node is ExplosiveBarrel:
			server_damage_barrel(best_node as ExplosiveBarrel, chain_damage, shooter_id)
		elif best_node is Vehicle:
			server_damage_vehicle((best_node as Vehicle).vehicle_id, chain_damage, shooter_id, weapon_label)
		cur_pos = best_pos

	return chain_points

func apply_explosion_damage(pos: Vector3, radius: float, max_damage: float, max_knockback: float, shooter_id: int, weapon_label: String, self_damage_mult: float = 0.35) -> void:
	if not is_match_authority():
		return
	if players != null:
		for node in players.get_children():
			if not (node is Player):
				continue
			var p: Player = node
			if p.dead or p.spawning or p.in_vehicle:
				continue
			if p.peer_id != shooter_id and is_friendly(p.peer_id, shooter_id):
				continue
			var center := p.global_position + Vector3.UP * 0.5
			var dist := center.distance_to(pos)
			if dist > radius:
				continue
			var falloff := clampf(1.0 - (dist / radius) * 0.78, 0.2, 1.0)
			var dmg := max_damage * falloff
			if p.peer_id == shooter_id:
				dmg *= self_damage_mult
			var is_pull := max_knockback < 0.0
			var push_dir := (pos - center) if is_pull else (center - pos)
			if push_dir.length() < 0.25:
				push_dir = Vector3.UP
			else:
				push_dir = push_dir.normalized()
			push_dir = (push_dir + Vector3.UP * (0.55 if is_pull else 0.65)).normalized()
			var impulse := push_dir * (absf(max_knockback) * falloff)
			server_apply_knockback(p.peer_id, impulse)
			if dmg > 0.1:
				server_damage_player(p.peer_id, dmg, shooter_id, weapon_label, falloff > 0.88)

	for barrel in get_tree().get_nodes_in_group("explosive_barrels"):
		if barrel is ExplosiveBarrel and not barrel.exploded:
			var bdist: float = barrel.global_position.distance_to(pos)
			if bdist <= radius * 1.15:
				server_damage_barrel(barrel, max_damage, shooter_id)

	for veh in get_tree().get_nodes_in_group("vehicles"):
		if veh is Vehicle and not veh.destroyed:
			if veh.driver_id != 0 and is_friendly(veh.driver_id, shooter_id):
				continue
			var vcenter: Vector3 = veh.global_position + Vector3.UP * 1.1
			var vdist := vcenter.distance_to(pos)
			if vdist <= radius * 1.25:
				var falloff := clampf(1.0 - (vdist / (radius * 1.25)) * 0.72, 0.25, 1.0)
				var vdmg := max_damage * falloff * (0.4 if veh.driver_id == shooter_id else 1.0)
				if vdmg > 0.5:
					server_damage_vehicle(veh.vehicle_id, vdmg, shooter_id, weapon_label)
				var is_vpull := max_knockback < 0.0
				var push_dir := (pos - vcenter) if is_vpull else (vcenter - pos)
				push_dir = Vector3.UP if push_dir.length() < 0.25 else (push_dir.normalized() + Vector3.UP * 0.45).normalized()
				var vimpulse := push_dir * (absf(max_knockback) * falloff)
				if veh.driver_id > 0 and not is_offline_solo and veh.driver_id != multiplayer.get_unique_id():
					_apply_vehicle_impulse_rpc.rpc_id(veh.driver_id, veh.vehicle_id, vimpulse)
				else:
					veh.add_impulse(vimpulse)

@rpc("authority", "call_remote", "unreliable")
func _apply_vehicle_impulse_rpc(vid: int, impulse: Vector3) -> void:
	var v := get_vehicle(vid)
	if v != null:
		v.add_impulse(impulse)

func server_apply_knockback(pid: int, impulse: Vector3) -> void:
	if not is_match_authority():
		return
	var p := get_player(pid)
	if p == null:
		return
	if is_offline_solo or pid < 0 or pid == multiplayer.get_unique_id():
		p.add_knockback(impulse)
	else:
		# Send knockback directly to the owning client (and apply locally on server for consistency)
		p.add_knockback(impulse)
		apply_knockback_rpc.rpc_id(pid, pid, impulse)

@rpc("authority", "call_remote", "unreliable")
func apply_knockback_rpc(id: int, impulse: Vector3) -> void:
	var p := get_player(id)
	if p != null:
		p.add_knockback(impulse)

# ------------------------------------------------------------------------------
# Server-Authoritative Health, Deaths, Respawns & Match Reset
# ------------------------------------------------------------------------------

func server_damage_player(id: int, damage: float, from: int, weapon_name: String = "Gun", is_crit: bool = false) -> void:
	if not is_match_authority() or damage <= 0.0:
		return
	if is_friendly(id, from):
		return
	var p := get_player(id)
	if p == null or p.dead or p.spawning:
		return

	p.health -= damage
	p.last_hit = from
	p.last_weapon_hit = weapon_name
	var new_health := p.health
	var will_kill := p.health <= 0.0

	if id < 0 and p.has_node("AI"):
		p.get_node("AI").hurt(from)

	if is_offline_solo:
		_apply_player_hurt_local(id, from, damage, new_health, is_crit, will_kill)
	else:
		_apply_player_hurt_rpc.rpc(id, from, damage, new_health, is_crit, will_kill)

	if will_kill:
		var killer_id := p.last_hit if p.last_hit != 0 else id
		_server_kill_player(p, killer_id, weapon_name)

@rpc("authority", "call_local", "reliable")
func _apply_player_hurt_rpc(id: int, from: int, damage: float, new_health: float, is_crit: bool, will_kill: bool) -> void:
	_apply_player_hurt_local(id, from, damage, new_health, is_crit, will_kill)

func _apply_player_hurt_local(id: int, from: int, damage: float, new_health: float, is_crit: bool, will_kill: bool) -> void:
	var p := get_player(id)
	if p == null:
		return
	p.health = new_health
	p.last_hit = from
	player_hurt.emit(id, from, damage, is_crit)

	if map != null and DisplayServer.get_name() != "headless" and from == multiplayer.get_unique_id() and id != from:
		ShooterVFX.spawn_damage_number(map, p.global_position + Vector3.UP, damage, is_crit, "CRIT " if is_crit else "")
	hit_confirmed.emit(from, id, damage, is_crit, will_kill)

func _server_kill_player(dead_guy: Player, killer_id: int, weapon_name: String) -> void:
	if dead_guy.dead:
		return
	if dead_guy.in_vehicle and dead_guy.current_vehicle != null and is_instance_valid(dead_guy.current_vehicle):
		_server_handle_exit_vehicle(dead_guy.current_vehicle.vehicle_id, dead_guy.peer_id)

	dead_guy.dead = true
	dead_guy.respawn_timer = 2.6

	var killer := get_player(killer_id)
	var killer_score := 0
	var killer_health := max_health
	if killer != null and killer_id != dead_guy.peer_id and not is_friendly(dead_guy.peer_id, killer_id):
		killer.score += 1
		killer_score = killer.score
		if active_game_type == GAME_TYPES.TEAM_DEATH_MATCH and killer.team_id in [Team.RED, Team.BLUE]:
			team_scores[killer.team_id] = int(team_scores.get(killer.team_id, 0)) + 1
		# Authoritative kill reward heal (+25 human, +30 bot)
		var heal_amt := 30.0 if killer_id < 0 else 25.0
		killer.health = minf(killer.health + heal_amt, max_health)
		killer_health = killer.health
	elif killer != null:
		killer_score = killer.score
		killer_health = killer.health

	var red_sc: int = int(team_scores.get(Team.RED, 0))
	var blue_sc: int = int(team_scores.get(Team.BLUE, 0))
	if is_offline_solo:
		_apply_player_death_local(dead_guy.peer_id, killer_id, weapon_name, killer_score, killer_health, red_sc, blue_sc)
	else:
		_apply_player_death_rpc.rpc(dead_guy.peer_id, killer_id, weapon_name, killer_score, killer_health, red_sc, blue_sc)

	match active_game_type:
		GAME_TYPES.DEATH_MATCH:
			if killer != null and killer.score >= max_score:
				and_the_winner_is(killer_id)
		GAME_TYPES.TEAM_DEATH_MATCH:
			if red_sc >= tdm_max_score or blue_sc >= tdm_max_score:
				and_the_winner_is(killer_id)
		GAME_TYPES.BATTLE_ROYALE:
			br_kill_count += 1
			var alive := 0
			if players != null:
				for node in players.get_children():
					if node is Player and not node.dead:
						alive += 1
			if alive <= 1:
				and_the_winner_is(killer_id)

@rpc("authority", "call_local", "reliable")
func _apply_player_death_rpc(dead_id: int, killer_id: int, weapon_name: String, killer_score: int, killer_health: float, red_score: int = 0, blue_score: int = 0) -> void:
	_apply_player_death_local(dead_id, killer_id, weapon_name, killer_score, killer_health, red_score, blue_score)

func _apply_player_death_local(dead_id: int, killer_id: int, weapon_name: String, killer_score: int, killer_health: float, red_score: int = 0, blue_score: int = 0) -> void:
	var dead_guy := get_player(dead_id)
	if dead_guy == null:
		return
	dead_guy.dead = true
	dead_guy.health = 0.0
	dead_guy.grapple_charges = 0
	dead_guy.respawn_timer = 2.6

	if is_team_mode():
		team_scores[Team.RED] = red_score
		team_scores[Team.BLUE] = blue_score

	var killer := get_player(killer_id)
	if killer != null and killer_id != dead_id:
		killer.score = killer_score
		killer.health = killer_health

	player_died.emit(dead_id, killer_id, weapon_name)

	if map != null and DisplayServer.get_name() != "headless":
		ShooterVFX.spawn_impact_sparks(map, dead_guy.global_position + Vector3.UP, Vector3.UP, Color(1.0, 0.25, 0.15), 14)

func server_respawn_player(pid: int) -> void:
	if not is_match_authority():
		return
	var p := get_player(pid)
	if p == null:
		return
	var st := get_spawn_transform(p.team_id)
	var spawn_pos: Vector3 = st["pos"]
	var spawn_yaw: float = float(st["yaw"])
	var use_chute: bool = bool(st["use_chute"])
	if is_offline_solo:
		p.apply_authoritative_respawn(spawn_pos, spawn_yaw, use_chute)
	else:
		_apply_player_respawn_rpc.rpc(pid, spawn_pos, spawn_yaw, use_chute)

@rpc("authority", "call_local", "reliable")
func _apply_player_respawn_rpc(pid: int, spawn_pos: Vector3, spawn_yaw: float = NAN, use_chute: bool = true) -> void:
	var p := get_player(pid)
	if p != null:
		p.apply_authoritative_respawn(spawn_pos, spawn_yaw, use_chute)

@rpc("authority", "call_remote", "reliable")
func _sync_game_over_rpc(over: bool) -> void:
	if globalstate != null:
		globalstate.is_game_over = over

func server_reset_match() -> void:
	if not is_match_authority():
		return
	var spawns: Dictionary = {}
	if players != null:
		for node in players.get_children():
			if node is Player:
				spawns[node.peer_id] = get_spawn_transform(node.team_id)
	if is_offline_solo:
		_apply_match_reset_local(spawns)
	else:
		_apply_match_reset_rpc.rpc(spawns)

@rpc("authority", "call_local", "reliable")
func _apply_match_reset_rpc(spawns: Dictionary) -> void:
	_apply_match_reset_local(spawns)

func _apply_match_reset_local(spawns: Dictionary) -> void:
	team_scores = {Team.RED: 0, Team.BLUE: 0}
	if globalstate != null:
		globalstate.is_game_over = false
	if players != null:
		for p in players.get_children():
			if p is Player:
				var raw_sp = spawns.get(p.peer_id, null)
				if raw_sp is Dictionary:
					var sp_dict: Dictionary = raw_sp
					p.respawn_full(sp_dict["pos"], float(sp_dict.get("yaw", NAN)), bool(sp_dict.get("use_chute", true)))
				elif raw_sp is Vector3:
					p.respawn_full(raw_sp)
				else:
					var st := get_spawn_transform(p.team_id)
					p.respawn_full(st["pos"], float(st["yaw"]), bool(st["use_chute"]))
	if map != null and map.has_node("Items"):
		for i in map.get_node("Items").get_children():
			if i is Item:
				i.reset()
	for b in get_tree().get_nodes_in_group("explosive_barrels"):
		if b is ExplosiveBarrel:
			b.respawn_barrel()
	for veh in get_tree().get_nodes_in_group("vehicles"):
		if veh is Vehicle:
			veh.respawn_vehicle()
	if storm_zone != null and is_instance_valid(storm_zone):
		storm_zone.reset_storm()
	br_kill_count = 0

func server_broadcast_storm_state(state: Dictionary) -> void:
	if is_match_authority() and not is_offline_solo and not multiplayer.get_peers().is_empty():
		_sync_storm_state_rpc.rpc(state)

@rpc("authority", "call_remote", "reliable")
func _sync_storm_state_rpc(state: Dictionary) -> void:
	if storm_zone != null and is_instance_valid(storm_zone):
		storm_zone.apply_state(state)

# ------------------------------------------------------------------------------
# Mobility VFX Sync (Dash & Grapple Hook)
# ------------------------------------------------------------------------------

func notify_dash_local(pos: Vector3, dir: Vector3) -> void:
	play_dash_vfx(pos, dir, true)
	if is_online_client():
		_request_dash_vfx_rpc.rpc_id(Server.PEER_ID, pos, dir)

@rpc("any_peer", "call_remote", "unreliable")
func _request_dash_vfx_rpc(pos: Vector3, dir: Vector3) -> void:
	if not is_match_authority() or not NetCodec.is_vec3_finite(pos) or not NetCodec.is_vec3_finite(dir):
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0:
		return
	for pid in multiplayer.get_peers():
		if pid != sender:
			_broadcast_dash_vfx_rpc.rpc_id(pid, pos, dir)

@rpc("authority", "call_remote", "unreliable")
func _broadcast_dash_vfx_rpc(pos: Vector3, dir: Vector3) -> void:
	play_dash_vfx(pos, dir, false)

func play_dash_vfx(pos: Vector3, dir: Vector3, is_local: bool) -> void:
	if map == null or DisplayServer.get_name() == "headless":
		return
	ShooterVFX.spawn_shockwave(map, pos + Vector3.UP * 0.2, 2.2, Color(0.28, 0.92, 1.0))
	ShooterVFX.spawn_impact_sparks(map, pos + Vector3.UP * 0.4, -dir, Color(0.35, 0.95, 1.0), 6)
	SoundFX.play_3d(map, "dash", pos, -2.5 if is_local else -6.0, 0.08, 95.0)

func notify_grapple_local(from_pos: Vector3, anchor_pos: Vector3) -> void:
	play_grapple_vfx(from_pos, anchor_pos, true)
	if is_online_client():
		_request_grapple_vfx_rpc.rpc_id(Server.PEER_ID, from_pos, anchor_pos)

@rpc("any_peer", "call_remote", "unreliable")
func _request_grapple_vfx_rpc(from_pos: Vector3, anchor_pos: Vector3) -> void:
	if not is_match_authority() or not NetCodec.is_vec3_finite(from_pos) or not NetCodec.is_vec3_finite(anchor_pos):
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender <= 0:
		return
	for pid in multiplayer.get_peers():
		if pid != sender:
			_broadcast_grapple_vfx_rpc.rpc_id(pid, from_pos, anchor_pos)

@rpc("authority", "call_remote", "unreliable")
func _broadcast_grapple_vfx_rpc(from_pos: Vector3, anchor_pos: Vector3) -> void:
	play_grapple_vfx(from_pos, anchor_pos, false)

func play_grapple_vfx(from_pos: Vector3, anchor_pos: Vector3, is_local: bool) -> void:
	if map == null or DisplayServer.get_name() == "headless":
		return
	ShooterVFX.spawn_tracer(map, from_pos, anchor_pos, Color(0.25, 0.95, 1.0), 0.045, 0.22)
	ShooterVFX.spawn_impact_sparks(map, anchor_pos, Vector3.UP, Color(0.35, 0.95, 1.0), 7)
	SoundFX.play_3d(map, "grapple_fire", from_pos, -1.5 if is_local else -5.0, 0.07, 110.0)

func and_the_winner_is(_winner_id: int) -> void:
	if is_match_authority() and globalstate != null:
		globalstate.end_game()
