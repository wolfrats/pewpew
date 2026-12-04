# Autoloaded singleton managing matches, players, combat RPCs, and chaotic arena spawns.
extends Node

signal player_died(dead_id, killer_id, weapon_name)
signal player_hurt(hit_id, from_id, damage, is_crit)
signal hit_confirmed(shooter_id, target_id, damage, is_crit, killed)

const IP_ADDRESS: String = "ca.johnwesthoff.com"
const max_health: float = 100.0
const max_score: int = 15
const game_timer: float = 20.0
const max_players: int = 30

# Central warzone around the town buildings on the terrain
const ARENA_CENTER := Vector3(280.0, 0.0, -140.0)
const ARENA_RADIUS: float = 115.0

enum GAME_TYPES {
	BATTLE_ROYALE = 13370,
	DEATH_MATCH = 13371,
}

var main: Node = null
var globalstate: GlobalState = null
var players: Node = null
var pickup_key: String = "E"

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

func _ready() -> void:
	_ensure_input_actions()
	SoundFX.ensure_loaded()
	if InputMap.has_action(&"pick_up") and InputMap.action_get_events(&"pick_up").size() > 0:
		pickup_key = InputMap.action_get_events(&"pick_up")[0].as_text().replace(" (Physical)", "")

	main = get_tree().root.get_node_or_null("Main")
	if main == null or main is AudioStreamPlayer:
		return
	globalstate = main.get_node_or_null("GlobalState")
	players = main.get_node_or_null("Players")

	menu = preload("res://scenes/menu.tscn").instantiate()
	main.add_child(menu)

	multiplayer.peer_connected.connect(spawn_player)
	multiplayer.peer_disconnected.connect(remove_player)

func _ensure_input_actions() -> void:
	var key_bindings := {
		&"reload": [KEY_R],
		&"throw_grenade": [KEY_G],
		&"cycle_grenade": [KEY_Q],
		&"sprint": [KEY_SHIFT],
		&"toggle_camera": [KEY_V],
		&"weapon_1": [KEY_1],
		&"weapon_2": [KEY_2],
		&"weapon_3": [KEY_3],
		&"weapon_4": [KEY_4],
		&"weapon_5": [KEY_5],
		&"weapon_6": [KEY_6],
		&"weapon_7": [KEY_7],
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

func start_solo(mode: GAME_TYPES, p_name: String) -> void:
	is_offline_solo = true
	is_dedicated_server = false
	active_game_type = mode
	player_name = p_name if p_name.strip_edges() != "" else "ChaosPlayer"
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	load_map()

func get_terrain_height(xz_pos: Vector3) -> float:
	if map != null and map.has_node("Terrain3D"):
		var terrain := map.get_node("Terrain3D")
		if terrain.data != null:
			var h: float = terrain.data.get_height(xz_pos)
			if not is_nan(h) and absf(h) < 10000.0:
				return h
	return 0.0

func get_random_arena_spawn(drop_height: float = 65.0) -> Vector3:
	var angle := randf() * TAU
	var dist := randf_range(12.0, ARENA_RADIUS)
	var pos := ARENA_CENTER + Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
	var ground_y := get_terrain_height(pos)
	return Vector3(pos.x, ground_y + drop_height, pos.z)

func load_map() -> void:
	if map != null:
		map.free()
		map = null
	if players != null and (multiplayer.is_server() or is_offline_solo):
		for p in players.get_children():
			p.free()

	if menu != null and is_instance_valid(menu):
		menu.queue_free()
		menu = null

	fresh_load = true
	curr_item_id = 100
	br_kill_count = 0

	map = preload("res://scenes/map.tscn").instantiate()
	main.add_child(map)

	_populate_chaotic_arena()

	# Spawn chaotic AI bots
	for i in Server.BOT_NAMES.size():
		var bot_id := -4 - i
		var bot: Player = spawn_player(bot_id)
		bot.set_multiplayer_authority(Server.PEER_ID)
		bot.peer_name = Server.BOT_NAMES[i]
		if multiplayer.is_server() or is_offline_solo:
			bot.add_child(preload("res://player/ai.tscn").instantiate())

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

	var item_scene := preload("res://scenes/items/item.tscn")
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261204 # Deterministic across server & clients!

	# Spawn heavy weapons, medkits, and ammo/grenade crates around the town warzone
	var arena_pickups: Array = [
		{"type": "weapon", "wid": WeaponDB.WeaponId.ROCKET_LAUNCHER, "pos": Vector3(270, 0, -110)},
		{"type": "weapon", "wid": WeaponDB.WeaponId.MINIGUN, "pos": Vector3(310, 0, -145)},
		{"type": "weapon", "wid": WeaponDB.WeaponId.RAILGUN, "pos": Vector3(245, 0, -165)},
		{"type": "weapon", "wid": WeaponDB.WeaponId.GRENADE_LAUNCHER, "pos": Vector3(340, 0, -115)},
		{"type": "weapon", "wid": WeaponDB.WeaponId.SHOTGUN, "pos": Vector3(285, 0, -90)},
		{"type": "weapon", "wid": WeaponDB.WeaponId.SMG, "pos": Vector3(235, 0, -125)},
		{"type": "weapon", "wid": WeaponDB.WeaponId.ROCKET_LAUNCHER, "pos": Vector3(360, 0, -180)},
		{"type": "weapon", "wid": WeaponDB.WeaponId.MINIGUN, "pos": Vector3(205, 0, -140)},
		{"type": "weapon", "wid": WeaponDB.WeaponId.RAILGUN, "pos": Vector3(325, 0, -210)},
		{"type": "weapon", "wid": WeaponDB.WeaponId.GRENADE_LAUNCHER, "pos": Vector3(260, 0, -210)},
		{"type": "health", "wid": 0, "pos": Vector3(275, 0, -140)},
		{"type": "health", "wid": 0, "pos": Vector3(330, 0, -130)},
		{"type": "health", "wid": 0, "pos": Vector3(230, 0, -180)},
		{"type": "health", "wid": 0, "pos": Vector3(375, 0, -105)},
		{"type": "ammo", "wid": 0, "pos": Vector3(295, 0, -125)},
		{"type": "ammo", "wid": 0, "pos": Vector3(255, 0, -150)},
		{"type": "ammo", "wid": 0, "pos": Vector3(345, 0, -160)},
		{"type": "ammo", "wid": 0, "pos": Vector3(215, 0, -110)},
		{"type": "ammo", "wid": 0, "pos": Vector3(310, 0, -195)},
	]

	for p in arena_pickups:
		var item: Item = item_scene.instantiate()
		item.pickup_type = p["type"]
		item.weapon_id = p["wid"]
		item.item_id = new_item_id()
		if p["type"] == "weapon":
			item.item_name = WeaponDB.get_weapon(p["wid"])["name"]
		elif p["type"] == "health":
			item.item_name = "Medkit"
		else:
			item.item_name = "Ammo & Grenades"
		var pos: Vector3 = p["pos"]
		pos.y = get_terrain_height(pos) + 0.6
		items_node.add_child(item)
		item.global_position = pos
		item.og_pos = pos
		item.sync_pos = pos

	# Scatter 28 explosive barrels in clusters for glorious chain reactions!
	for i in range(28):
		var barrel := ExplosiveBarrel.new()
		barrel.name = "Barrel_%d" % i
		var ang := rng.randf() * TAU
		var dist := rng.randf_range(10.0, ARENA_RADIUS * 1.05)
		var bpos := ARENA_CENTER + Vector3(cos(ang) * dist, 0.0, sin(ang) * dist)
		bpos.y = get_terrain_height(bpos)
		barrels_node.add_child(barrel)
		barrel.global_position = bpos

func spawn_player(id: int) -> Player:
	if id == 1 and is_dedicated_server:
		return null
	if players.has_node(str(id)):
		return players.get_node(str(id))
	var player: Player = preload("res://player/player.tscn").instantiate()
	player.peer_id = id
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
	var is_rail: bool = spec["projectile"] == WeaponDB.ProjectileType.RAIL_BEAM
	var flash_scale := 1.8 if is_rail else (1.5 if weapon_id == WeaponDB.WeaponId.SHOTGUN else 1.0)
	ShooterVFX.spawn_muzzle_flash(map, muzzle_pos, spec["tracer_color"], flash_scale)
	SoundFX.play_3d(map, spec["sound"], muzzle_pos, -1.0 if shooter_id == multiplayer.get_unique_id() else -4.0, 0.09, 180.0)

	for i in range(hit_points.size()):
		var hp: Vector3 = hit_points[i]
		var hn: Vector3 = hit_normals[i] if i < hit_normals.size() else Vector3.UP
		if is_rail:
			ShooterVFX.spawn_tracer(map, muzzle_pos, hp, spec["tracer_color"], 0.11, 0.32)
			ShooterVFX.spawn_explosion(map, hp, spec["blast_radius"], spec["accent"])
		else:
			ShooterVFX.spawn_tracer(map, muzzle_pos, hp, spec["tracer_color"], 0.028, 0.075)
			ShooterVFX.spawn_impact_sparks(map, hp, hn, spec["tracer_color"], 4)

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
	elif kind == ShooterProjectile.Kind.GRENADE_SHELL:
		SoundFX.play_3d(map, "thump", start_pos, -1.0, 0.08, 150.0)
		ShooterVFX.spawn_muzzle_flash(map, start_pos, Color(1.0, 0.85, 0.2), 1.3)

func apply_explosion_damage(pos: Vector3, radius: float, max_damage: float, max_knockback: float, shooter_id: int, weapon_label: String) -> void:
	if players != null:
		for node in players.get_children():
			if not (node is Player):
				continue
			var p: Player = node
			if p.dead or p.spawning:
				continue
			var center := p.global_position + Vector3.UP * 0.5
			var dist := center.distance_to(pos)
			if dist > radius:
				continue
			var falloff := clampf(1.0 - (dist / radius) * 0.78, 0.2, 1.0)
			var dmg := max_damage * falloff
			# Self-damage is reduced so rocket-jumping is chaotic & fun!
			if p.peer_id == shooter_id:
				dmg *= 0.35
			var push_dir := (center - pos)
			if push_dir.length() < 0.25:
				push_dir = Vector3.UP
			else:
				push_dir = push_dir.normalized()
			# Add upward lift so blasts send people flying!
			push_dir = (push_dir + Vector3.UP * 0.65).normalized()
			var impulse := push_dir * (max_knockback * falloff)
			apply_knockback_rpc.rpc(p.peer_id, impulse)
			hurt_player.rpc(p.peer_id, dmg, shooter_id, weapon_label, falloff > 0.88)

	# Trigger nearby explosive barrels for chain reactions!
	for barrel in get_tree().get_nodes_in_group("explosive_barrels"):
		if barrel is ExplosiveBarrel and not barrel.exploded:
			var bdist: float = barrel.global_position.distance_to(pos)
			if bdist <= radius * 1.15:
				barrel.take_damage(max_damage, shooter_id)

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
