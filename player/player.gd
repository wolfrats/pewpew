extends CharacterBody3D
class_name Player

const GRAVITY: float = 30.0
const SPEED: float = 16.0
const SPRINT_SPEED: float = 24.0
const JUMP_VELOCITY: float = 15.0
const SPAWN_HEIGHT: float = 78.0
const CLIENT_MOVE_INTERVAL: float = 0.04 # 25 Hz compact client -> server kinematic upload

# Movement tech tuning
const DASH_SPEED: float = 35.0
const DASH_COOLDOWN: float = 2.4
const SLIDE_INITIAL_SPEED: float = 31.0
const SLIDE_MAX_SPEED: float = 39.0
const SLIDE_MAX_DURATION: float = 1.05
const SLIDE_COOLDOWN: float = 0.55
const GRAPPLE_RANGE: float = 68.0
const GRAPPLE_PULL_SPEED: float = 42.0
const GRAPPLE_MAX_DURATION: float = 2.4
const GRAPPLE_COOLDOWN: float = 4.2
const GRAPPLE_CHARGES_PER_PICKUP: int = 5

@export var score: int = 0
@export var sync_pos: Vector3 = Vector3.ZERO
@export var sync_rot: Vector3 = Vector3.ZERO
@export var sync_pitch: float = 0.0
@export var health: float = 100.0
@export var spawning: bool = false
@export var dead: bool = false
@export var equipped_weapon: int = WeaponDB.WeaponId.ASSAULT_RIFLE:
	set(value):
		if equipped_weapon != value:
			equipped_weapon = value
			if is_inside_tree():
				_rebuild_held_weapon()

@export var peer_name: String = "":
	set(value):
		peer_name = value
		_update_name_label()

@export var team_id: int = 0:
	set(value):
		team_id = value
		if is_inside_tree():
			_apply_team_visuals()

@export var peer_id: int = 0:
	set(value):
		peer_id = value
		name = str(peer_id)
		if is_inside_tree():
			_apply_team_visuals()

var last_hit: int = 0
var last_weapon_hit: String = "Gun"
var respawn_timer: float = 0.0
var knockback_vel: Vector3 = Vector3.ZERO
var current_vehicle: Vehicle = null
var in_vehicle: bool = false
var last_net_move_time: float = 0.0

# Mobility tech state (Dash, Crouch-Slide, Grappling Hook)
var dash_cooldown: float = 0.0
var slide_cooldown: float = 0.0
var is_sliding: bool = false
var _slide_timer: float = 0.0
var _slide_dir: Vector3 = Vector3.ZERO
var _slide_speed: float = 0.0
var _slide_spark_timer: float = 0.0

var grapple_cooldown: float = 0.0
var grapple_charges: int = 0
var is_grappling: bool = false
var grapple_point: Vector3 = Vector3.ZERO
var _grapple_target: Node3D = null
var _grapple_offset: Vector3 = Vector3.ZERO
var _grapple_timer: float = 0.0
var _grapple_cable: MeshInstance3D = null

# Local weapon & grenade inventory (keyed by WeaponDB.WeaponId / GrenadeId)
var owned_weapons: Dictionary = {}
var grenades: Dictionary = {}
var active_grenade: int = WeaponDB.GrenadeId.FRAG
var is_reloading: bool = false
var reload_time_left: float = 0.0
var fire_cooldown: float = 0.0

var visual: PlayerVisual3D = null
var is_first_person_view: bool = false
var _damage_flash_timer: float = 0.0
var _damage_flash_color: Color = Color.WHITE
var _held_model: Node3D = null
var _weapon_kick: float = 0.0
var _net_interp: NetInterpBuffer = NetInterpBuffer.new()
var _move_upload_timer: float = 0.0
var _move_upload_seq: int = 0

@onready var weapon_mount: Node3D = $WeaponMount

func _ready() -> void:
	set_multiplayer_authority(Server.PEER_ID)
	var is_local := _is_locally_controlled_human()
	var st := Game.get_spawn_transform(team_id)
	spawning = bool(st["use_chute"])
	dead = false
	health = Game.max_health
	$Label3D.visible = not is_local
	global_position = st["pos"]
	rotation.y = float(st["yaw"])
	sync_pos = global_position
	sync_rot = rotation_degrees
	_net_interp.reset_to(global_position, rotation.y, sync_pitch)

	if DisplayServer.get_name() != "headless":
		visual = PlayerVisual3D.new()
		visual.name = "Visual3D"
		visual.position = Vector3(0.0, -1.0, 0.0)
		add_child(visual)
		if not Game.player_hurt.is_connected(_on_player_hurt_visual):
			Game.player_hurt.connect(_on_player_hurt_visual)

	_apply_team_visuals()

	_init_starter_loadout()
	_rebuild_held_weapon()

	if is_local:
		var pc := preload("res://player/player_controller.tscn").instantiate()
		add_child(pc)

func _update_name_label() -> void:
	if not has_node("Label3D"):
		return
	var lbl: Label3D = $Label3D
	if team_id == Game.Team.RED:
		lbl.text = "[RED] " + peer_name
		lbl.modulate = Color(1.0, 0.36, 0.28)
	elif team_id == Game.Team.BLUE:
		lbl.text = "[BLUE] " + peer_name
		lbl.modulate = Color(0.32, 0.78, 1.0)
	else:
		lbl.text = peer_name
		lbl.modulate = Color(1.0, 1.0, 1.0)

func _apply_team_visuals() -> void:
	_update_name_label()
	if DisplayServer.get_name() == "headless" or visual == null or not is_instance_valid(visual):
		return
	var profile := PlayerVisual3D.make_profile_for_peer(peer_id, team_id, _is_locally_controlled_human())
	visual.apply_profile(profile)

func set_body_visible(is_visible: bool) -> void:
	if visual != null and is_instance_valid(visual):
		visual.visible = is_visible

func _on_player_hurt_visual(pid: int, _from: int, _damage: float, is_crit: bool) -> void:
	if pid != peer_id or visual == null or not is_instance_valid(visual):
		return
	_damage_flash_timer = 0.14
	_damage_flash_color = Color(1.0, 0.72, 0.18) if is_crit else Color(1.0, 0.25, 0.22)

func _update_visual(delta: float) -> void:
	if visual == null or not is_instance_valid(visual):
		return
	var horiz_spd := Vector2(velocity.x, velocity.z).length()
	var grounded := is_on_floor() if can_local_simulate() else (absf(velocity.y) < 1.8 and not spawning)
	var has_grip := (not dead and not in_vehicle and not is_first_person_view and weapon_mount != null and weapon_mount.visible)
	var grip_world := weapon_mount.to_global(Vector3(0.0, -0.03, 0.06)) if has_grip else Vector3.ZERO
	visual.animate(
		delta,
		horiz_spd,
		grounded,
		dead,
		is_sliding,
		spawning,
		in_vehicle,
		sync_pitch,
		has_grip,
		grip_world
	)
	if _damage_flash_timer > 0.0:
		_damage_flash_timer = maxf(0.0, _damage_flash_timer - delta)
		visual.set_modulate_color(_damage_flash_color)
	else:
		visual.set_modulate_color(Color.WHITE)

func _is_locally_controlled_human() -> bool:
	if peer_id < 0:
		return false
	if Game.is_dedicated_server:
		return false
	if multiplayer == null or multiplayer.multiplayer_peer == null:
		return false
	return peer_id == multiplayer.get_unique_id()

func push_net_snapshot(seq: int, server_time: float, pos: Vector3, vel: Vector3, yaw: float, pitch: float, flags: int) -> void:
	if _is_locally_controlled_human():
		return
	spawning = (flags & NetCodec.FLAG_SPAWNING) != 0
	if (flags & NetCodec.FLAG_DEAD) != 0 and not dead:
		dead = true
	sync_pos = pos
	sync_rot = Vector3(0.0, rad_to_deg(yaw), 0.0)
	_net_interp.push_snapshot(seq, server_time, pos, vel, yaw, pitch)

func reset_net_interp(pos: Vector3, yaw: float, pitch: float = 0.0) -> void:
	_net_interp.reset_to(pos, yaw, pitch)

func _init_starter_loadout() -> void:
	owned_weapons.clear()
	var ar := WeaponDB.get_weapon(WeaponDB.WeaponId.ASSAULT_RIFLE)
	if Game.active_game_type == Game.GAME_TYPES.DEATH_MATCH or Game.active_game_type == Game.GAME_TYPES.TEAM_DEATH_MATCH:
		owned_weapons[WeaponDB.WeaponId.ASSAULT_RIFLE] = {"mag": ar["mag_size"], "reserve": ar["max_reserve"]}
		grenades = {
			WeaponDB.GrenadeId.FRAG: 4,
			WeaponDB.GrenadeId.CLUSTER: 3,
			WeaponDB.GrenadeId.STICKY: 3,
			WeaponDB.GrenadeId.IMPULSE: 4,
			WeaponDB.GrenadeId.VORTEX: 3,
			WeaponDB.GrenadeId.INCENDIARY: 3,
		}
	else:
		owned_weapons[WeaponDB.WeaponId.ASSAULT_RIFLE] = {"mag": ar["mag_size"], "reserve": ar["mag_size"] * 3}
		grenades = {
			WeaponDB.GrenadeId.FRAG: 2,
			WeaponDB.GrenadeId.CLUSTER: 1,
			WeaponDB.GrenadeId.STICKY: 1,
			WeaponDB.GrenadeId.IMPULSE: 2,
			WeaponDB.GrenadeId.VORTEX: 1,
			WeaponDB.GrenadeId.INCENDIARY: 1,
		}
	if peer_id >= 0:
		equipped_weapon = WeaponDB.WeaponId.ASSAULT_RIFLE
	elif not owned_weapons.has(equipped_weapon):
		var ws := WeaponDB.get_weapon(equipped_weapon)
		owned_weapons[equipped_weapon] = {"mag": ws["mag_size"], "reserve": 9999}
	active_grenade = WeaponDB.GrenadeId.FRAG
	grapple_charges = 0
	is_reloading = false
	reload_time_left = 0.0

func _rebuild_held_weapon() -> void:
	if weapon_mount == null or DisplayServer.get_name() == "headless":
		return
	for c in weapon_mount.get_children():
		c.queue_free()
	_held_model = WeaponModelBuilder.build_weapon_model(equipped_weapon)
	weapon_mount.add_child(_held_model)

func get_muzzle_global_position() -> Vector3:
	if _held_model and is_instance_valid(_held_model) and _held_model.has_node("Muzzle"):
		return _held_model.get_node("Muzzle").global_position
	return global_position + Vector3.UP * 0.05 - global_transform.basis.z * 1.1

func apply_weapon_kick(amount: float) -> void:
	_weapon_kick = clampf(_weapon_kick + amount, 0.0, 0.45)

func spin_weapon_barrels(delta: float) -> void:
	if _held_model and is_instance_valid(_held_model) and _held_model.has_node("Spinner"):
		_held_model.get_node("Spinner").rotate_z(delta * 28.0)

func select_weapon(weapon_id: int) -> bool:
	if not owned_weapons.has(weapon_id):
		return false
	if equipped_weapon == weapon_id:
		return true
	is_reloading = false
	reload_time_left = 0.0
	equipped_weapon = weapon_id
	if _is_locally_controlled_human():
		SoundFX.play_2d(self, "reload", -10.0, 0.15)
		if Game.is_online_client():
			Game.request_select_weapon_rpc.rpc_id(Server.PEER_ID, weapon_id)
	return true

func cycle_weapon(step: int) -> void:
	var keys := owned_weapons.keys()
	if keys.size() <= 1:
		return
	keys.sort()
	var idx := keys.find(equipped_weapon)
	if idx == -1:
		idx = 0
	else:
		idx = posmod(idx + step, keys.size())
	select_weapon(keys[idx])

func start_reload() -> void:
	if is_reloading or dead:
		return
	if not owned_weapons.has(equipped_weapon):
		return
	var spec := WeaponDB.get_weapon(equipped_weapon)
	var state: Dictionary = owned_weapons[equipped_weapon]
	if state["mag"] >= spec["mag_size"] or state["reserve"] <= 0:
		return
	is_reloading = true
	reload_time_left = spec["reload_time"]
	if _is_locally_controlled_human():
		SoundFX.play_2d(self, "reload", -4.0, 0.05)

func finish_reload() -> void:
	is_reloading = false
	reload_time_left = 0.0
	if not owned_weapons.has(equipped_weapon):
		return
	var spec := WeaponDB.get_weapon(equipped_weapon)
	var state: Dictionary = owned_weapons[equipped_weapon]
	var needed: int = spec["mag_size"] - state["mag"]
	var take: int = mini(needed, state["reserve"])
	state["mag"] += take
	state["reserve"] -= take
	if _is_locally_controlled_human():
		SoundFX.play_2d(self, "reload", -3.0, 0.04)

func apply_pickup(pickup_type: String, wid: int) -> void:
	if pickup_type == "health":
		health = minf(health + 50.0, Game.max_health)
	elif pickup_type == "ammo":
		for k in owned_weapons.keys():
			var s := WeaponDB.get_weapon(k)
			owned_weapons[k]["reserve"] = mini(owned_weapons[k]["reserve"] + s["mag_size"] * 2, s["max_reserve"])
		for gk in grenades.keys():
			grenades[gk] = mini(grenades[gk] + 2, 8)
	elif pickup_type == "grapple":
		grapple_charges += GRAPPLE_CHARGES_PER_PICKUP
	else:
		var s := WeaponDB.get_weapon(wid)
		var was_new := not owned_weapons.has(wid)
		if was_new:
			owned_weapons[wid] = {"mag": s["mag_size"], "reserve": s["max_reserve"]}
		else:
			owned_weapons[wid]["mag"] = s["mag_size"]
			owned_weapons[wid]["reserve"] = s["max_reserve"]
		if was_new or wid in [
			WeaponDB.WeaponId.ROCKET_LAUNCHER,
			WeaponDB.WeaponId.MINIGUN,
			WeaponDB.WeaponId.RAILGUN,
			WeaponDB.WeaponId.TESLA_CANNON,
			WeaponDB.WeaponId.QUAD_ROCKET,
			WeaponDB.WeaponId.SAWBLADE_LAUNCHER,
			WeaponDB.WeaponId.GRAVITY_CANNON,
			WeaponDB.WeaponId.BFG_CANNON,
		]:
			equipped_weapon = wid
			is_reloading = false
			reload_time_left = 0.0
	if _is_locally_controlled_human():
		SoundFX.play_2d(self, "pickup", -3.0, 0.08)

func add_knockback(impulse: Vector3) -> void:
	knockback_vel += impulse
	velocity.y = maxf(velocity.y, 0.0) + impulse.y * 0.72

func can_local_simulate() -> bool:
	if _is_locally_controlled_human():
		return true
	return peer_id < 0 and Game.is_match_authority()

func launch(launch_vel: Vector3) -> void:
	spawning = false
	velocity.y = maxf(launch_vel.y, velocity.y)
	knockback_vel.x = launch_vel.x
	knockback_vel.z = launch_vel.z
	velocity.x = launch_vel.x
	velocity.z = launch_vel.z

func _exit_tree() -> void:
	_clear_grapple_visual()
	if current_vehicle != null and is_instance_valid(current_vehicle) and current_vehicle.driver_id == peer_id:
		current_vehicle.set_driver(0)

func reset_mobility_state() -> void:
	is_sliding = false
	_slide_timer = 0.0
	_slide_speed = 0.0
	stop_grapple(false, false)
	dash_cooldown = 0.0
	slide_cooldown = 0.0
	grapple_cooldown = 0.0

func try_dash(input_dir: Vector2) -> bool:
	if dead or spawning or in_vehicle or dash_cooldown > 0.0:
		return false
	if is_grappling:
		stop_grapple(false, true)
	is_sliding = false
	var dash_dir: Vector3
	if input_dir.length_squared() > 0.04:
		dash_dir = (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
	else:
		dash_dir = -transform.basis.z
		dash_dir.y = 0.0
		dash_dir = dash_dir.normalized()
	dash_cooldown = DASH_COOLDOWN
	knockback_vel = dash_dir * DASH_SPEED
	velocity.x = dash_dir.x * DASH_SPEED
	velocity.z = dash_dir.z * DASH_SPEED
	if not is_on_floor():
		velocity.y = maxf(velocity.y, 4.5)
	Game.notify_dash_local(global_position, dash_dir)
	return true

func start_grapple(anchor_pos: Vector3, hit_collider: Object = null) -> bool:
	if dead or spawning or in_vehicle or grapple_cooldown > 0.0 or grapple_charges <= 0:
		return false
	grapple_charges -= 1
	is_sliding = false
	is_grappling = true
	grapple_point = anchor_pos
	_grapple_timer = 0.0
	if hit_collider is Vehicle:
		_grapple_target = hit_collider as Node3D
		_grapple_offset = anchor_pos - _grapple_target.global_position
	else:
		_grapple_target = null
		_grapple_offset = Vector3.ZERO
	_ensure_grapple_visual()
	Game.notify_grapple_local(get_muzzle_global_position(), anchor_pos)
	return true

func stop_grapple(slingshot_jump: bool = false, start_cd: bool = true) -> void:
	if not is_grappling:
		return
	is_grappling = false
	_grapple_target = null
	_grapple_timer = 0.0
	if start_cd:
		grapple_cooldown = GRAPPLE_COOLDOWN
	_clear_grapple_visual()
	if slingshot_jump:
		velocity.y = maxf(velocity.y, JUMP_VELOCITY * 1.18)
		knockback_vel.x = velocity.x * 0.72
		knockback_vel.z = velocity.z * 0.72

func _ensure_grapple_visual() -> void:
	if DisplayServer.get_name() == "headless" or Game.map == null:
		return
	if _grapple_cable != null and is_instance_valid(_grapple_cable):
		return
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.032
	cyl.bottom_radius = 0.032
	cyl.height = 1.0
	cyl.radial_segments = 6
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.28, 0.96, 1.0)
	_grapple_cable = MeshInstance3D.new()
	_grapple_cable.name = "GrappleCable_%d" % peer_id
	_grapple_cable.mesh = cyl
	_grapple_cable.material_override = mat
	_grapple_cable.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Game.map.add_child(_grapple_cable)

func _update_grapple_visual() -> void:
	if _grapple_cable == null or not is_instance_valid(_grapple_cable):
		return
	var start_p := get_muzzle_global_position()
	var diff := grapple_point - start_p
	var dist := diff.length()
	if dist < 0.2:
		_grapple_cable.visible = false
		return
	_grapple_cable.visible = true
	var dir := diff / dist
	_grapple_cable.global_position = (start_p + grapple_point) * 0.5
	var rot_basis: Basis
	if absf(dir.dot(Vector3.UP)) > 0.99:
		rot_basis = Basis.looking_at(dir, Vector3.RIGHT) * Basis(Vector3.RIGHT, PI * 0.5)
	else:
		rot_basis = Basis.looking_at(dir, Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5)
	_grapple_cable.basis = rot_basis.scaled_local(Vector3(1.0, dist, 1.0))

func _clear_grapple_visual() -> void:
	if _grapple_cable != null and is_instance_valid(_grapple_cable):
		_grapple_cable.queue_free()
	_grapple_cable = null

func attach_to_vehicle(v: Vehicle) -> void:
	if v == null or not is_instance_valid(v):
		return
	is_sliding = false
	stop_grapple(false, false)
	current_vehicle = v
	in_vehicle = true
	spawning = false
	is_reloading = false
	reload_time_left = 0.0
	velocity = Vector3.ZERO
	knockback_vel = Vector3.ZERO
	if has_node("CollisionShape3D"):
		$CollisionShape3D.set_deferred("disabled", true)
	if weapon_mount != null:
		weapon_mount.visible = false
	var hide_body: bool = bool(v.spec.get("hide_driver", false))
	set_body_visible(not hide_body)
	global_position = v.get_seat_global_position()
	sync_pos = global_position
	if _is_locally_controlled_human():
		rotation.y = v.rotation.y
		var pc := get_node_or_null("PlayerController")
		if pc != null and pc.has_method("on_entered_vehicle"):
			pc.on_entered_vehicle(v)

func detach_from_vehicle(exit_pos: Vector3, exit_vel: Vector3 = Vector3.ZERO) -> void:
	var prev_v := current_vehicle
	current_vehicle = null
	in_vehicle = false
	if has_node("CollisionShape3D"):
		$CollisionShape3D.set_deferred("disabled", false)
	set_body_visible(not is_first_person_view)
	global_position = exit_pos
	sync_pos = exit_pos
	velocity = exit_vel
	knockback_vel = Vector3(exit_vel.x, 0.0, exit_vel.z)
	last_net_move_time = 0.0
	_net_interp.reset_to(exit_pos, rotation.y, sync_pitch)
	if _is_locally_controlled_human():
		var pc := get_node_or_null("PlayerController")
		if pc != null and pc.has_method("on_exited_vehicle"):
			pc.on_exited_vehicle(prev_v)

func apply_authoritative_respawn(spawn_pos: Vector3, spawn_yaw: float = NAN, use_chute: bool = true) -> void:
	if in_vehicle:
		if current_vehicle != null and is_instance_valid(current_vehicle) and current_vehicle.driver_id == peer_id:
			current_vehicle.set_driver(0)
		detach_from_vehicle(spawn_pos)
	global_position = spawn_pos
	if is_finite(spawn_yaw):
		rotation.y = spawn_yaw
	sync_pos = spawn_pos
	sync_rot = rotation_degrees
	velocity = Vector3.ZERO
	knockback_vel = Vector3.ZERO
	health = Game.max_health
	dead = false
	spawning = use_chute
	last_hit = 0
	respawn_timer = 0.0
	last_net_move_time = 0.0
	_damage_flash_timer = 0.0
	if visual != null and is_instance_valid(visual):
		visual.reset_pose()
	reset_mobility_state()
	_init_starter_loadout()
	_rebuild_held_weapon()
	_net_interp.reset_to(spawn_pos, rotation.y, 0.0)

func respawn_full(spawn_pos: Vector3 = Vector3.INF, spawn_yaw: float = NAN, use_chute: bool = true) -> void:
	score = 0
	if NetCodec.is_vec3_finite(spawn_pos):
		apply_authoritative_respawn(spawn_pos, spawn_yaw, use_chute)
	else:
		var st := Game.get_spawn_transform(team_id)
		apply_authoritative_respawn(st["pos"], float(st["yaw"]), bool(st["use_chute"]))

func _physics_process(delta: float) -> void:
	# Server-authoritative Deathmatch / TDM respawn countdown (clients also decrement for HUD timer)
	if dead and (Game.active_game_type == Game.GAME_TYPES.DEATH_MATCH or Game.active_game_type == Game.GAME_TYPES.TEAM_DEATH_MATCH):
		respawn_timer = maxf(respawn_timer - delta, 0.0)
		if Game.is_match_authority() and respawn_timer <= 0.0:
			Game.server_respawn_player(peer_id)
			return

	if in_vehicle:
		if current_vehicle == null or not is_instance_valid(current_vehicle) or current_vehicle.destroyed:
			detach_from_vehicle(global_position + Vector3.UP * 1.4)
		else:
			$ChuteVisual.visible = false
			if weapon_mount:
				weapon_mount.visible = false
			var hide_body: bool = bool(current_vehicle.spec.get("hide_driver", false))
			if not _is_locally_controlled_human():
				set_body_visible(not hide_body)
				rotation.y = current_vehicle.rotation.y
			global_position = current_vehicle.get_seat_global_position()
			sync_pos = global_position
			sync_rot = rotation_degrees
			scale = Vector3.ONE
			_update_visual(delta)
			return

	$ChuteVisual.visible = spawning
	if weapon_mount:
		weapon_mount.visible = not dead
		weapon_mount.rotation.x = sync_pitch
		_weapon_kick = lerpf(_weapon_kick, 0.0, minf(delta * 14.0, 1.0))
		weapon_mount.position = Vector3(0.36, 0.56, -0.38 + _weapon_kick) if is_first_person_view else Vector3(0.41, -0.02, -0.34 + _weapon_kick)
		if equipped_weapon == WeaponDB.WeaponId.SAWBLADE_LAUNCHER and not dead:
			spin_weapon_barrels(delta * 0.45)

	collision_mask = 1 if spawning else (1 | 2 | 8)

	if fire_cooldown > 0.0:
		fire_cooldown = maxf(fire_cooldown - delta, 0.0)
	if dash_cooldown > 0.0:
		dash_cooldown = maxf(dash_cooldown - delta, 0.0)
	if slide_cooldown > 0.0:
		slide_cooldown = maxf(slide_cooldown - delta, 0.0)
	if grapple_cooldown > 0.0:
		grapple_cooldown = maxf(grapple_cooldown - delta, 0.0)

	if is_reloading:
		reload_time_left -= delta
		if reload_time_left <= 0.0:
			finish_reload()

	if dead:
		is_sliding = false
		grapple_charges = 0
		if is_grappling:
			stop_grapple(false, false)
		scale = scale.lerp(Vector3(0.1, 0.1, 0.1), minf(delta * 6.0, 1.0))
	elif is_sliding:
		scale = scale.lerp(Vector3(1.05, 0.58, 1.05), minf(delta * 14.0, 1.0))
	else:
		scale = scale.lerp(Vector3.ONE, minf(delta * 14.0, 1.0))

	if _is_locally_controlled_human():
		var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
		var do_jump := Input.is_action_just_pressed("move_jump")
		var is_sprinting := Input.is_action_pressed("sprint") and not Input.is_action_pressed("ads")
		var wants_slide := Input.is_action_pressed(&"crouch_slide")
		if Input.is_action_just_pressed(&"dash"):
			try_dash(input_dir)
		handle_movement(delta, do_jump, input_dir, is_sprinting, wants_slide)

		# Upload compact binary kinematic state to server at 25 Hz
		if Game.is_online_client() and not dead:
			_move_upload_timer += delta
			if _move_upload_timer >= CLIENT_MOVE_INTERVAL:
				_move_upload_timer = 0.0
				_move_upload_seq = (_move_upload_seq + 1) & 0xFFFF
				var flags := NetCodec.FLAG_SPAWNING if spawning else 0
				var buf := NetCodec.encode_client_move(_move_upload_seq, global_position, velocity, rotation.y, sync_pitch, flags)
				Game.upload_client_move_rpc.rpc_id(Server.PEER_ID, buf)
	elif Game.is_online_client() and _net_interp.has_data():
		# Smooth snapshot interpolation + bounded dead reckoning for remote players & bots
		var sampled := _net_interp.sample(Game.get_net_time())
		if not sampled.is_empty():
			global_position = sampled["pos"]
			velocity = sampled["vel"]
			rotation.y = float(sampled["yaw"])
			sync_pitch = float(sampled["pitch"])
			sync_pos = global_position
			sync_rot = rotation_degrees

	_update_visual(delta)

func hurt(damage: float, from: int = 1, weapon_name: String = "Gun", is_crit: bool = false) -> void:
	if Game.is_match_authority():
		Game.server_damage_player(peer_id, damage, from, weapon_name, is_crit)

func handle_movement(delta: float, do_jump: bool, input_dir: Vector2, is_sprinting: bool = false, wants_slide: bool = false) -> void:
	# Active Grappling Hook physics override
	if is_grappling and not dead:
		_grapple_timer += delta
		if _grapple_target != null:
			if is_instance_valid(_grapple_target) and not (_grapple_target is Vehicle and (_grapple_target as Vehicle).destroyed):
				grapple_point = _grapple_target.global_position + _grapple_offset
			else:
				stop_grapple(false, true)
		if is_grappling:
			var to_anchor := grapple_point - global_position
			var dist := to_anchor.length()
			if do_jump:
				stop_grapple(true, true)
			elif dist <= 3.2 or _grapple_timer >= GRAPPLE_MAX_DURATION:
				var vault_pop := dist <= 3.2
				stop_grapple(false, true)
				if vault_pop:
					velocity.y = maxf(velocity.y, 11.5)
			else:
				var pull_dir := to_anchor / maxf(dist, 0.01)
				var strafe_vec := transform.basis.x * input_dir.x * 9.0
				var desired_v := pull_dir * GRAPPLE_PULL_SPEED + Vector3(0.0, 3.5, 0.0) + strafe_vec
				velocity = velocity.lerp(desired_v, minf(delta * 10.0, 1.0))
				knockback_vel = Vector3.ZERO
				spawning = false
				_update_grapple_visual()
				move_and_slide()
				sync_rot = rotation_degrees
				sync_pos = global_position
				return

	if is_on_floor():
		spawning = false
	else:
		if spawning:
			velocity.y -= (GRAVITY * 0.22) * delta
			velocity.y = maxf(velocity.y, -18.0)
		else:
			velocity.y -= GRAVITY * delta

	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	var move_speed := SPRINT_SPEED if is_sprinting else SPEED
	var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()

	# Crouch-Slide entry & slope-boosted momentum
	if wants_slide and is_on_floor() and not dead and not spawning:
		if not is_sliding and slide_cooldown <= 0.0 and horiz_speed > 9.5:
			is_sliding = true
			_slide_timer = SLIDE_MAX_DURATION
			_slide_dir = Vector3(velocity.x, 0.0, velocity.z).normalized() if horiz_speed > 1.0 else direction
			if _slide_dir.length_squared() < 0.01:
				_slide_dir = -transform.basis.z
				_slide_dir.y = 0.0
				_slide_dir = _slide_dir.normalized()
			_slide_speed = maxf(horiz_speed + 7.0, SLIDE_INITIAL_SPEED)
			if _is_locally_controlled_human() and Game.map != null:
				SoundFX.play_3d(Game.map, "slide", global_position, -4.0, 0.1, 60.0)
	elif is_sliding:
		is_sliding = false
		slide_cooldown = SLIDE_COOLDOWN

	var did_slide_jump := false
	if is_sliding:
		if do_jump and is_on_floor() and not dead:
			# Slide-Jump: preserve horizontal slide speed + extra vertical pop!
			is_sliding = false
			did_slide_jump = true
			slide_cooldown = SLIDE_COOLDOWN
			velocity.y = JUMP_VELOCITY * 1.15
			knockback_vel.x = _slide_dir.x * (_slide_speed * 0.65)
			knockback_vel.z = _slide_dir.z * (_slide_speed * 0.65)
		elif not is_on_floor():
			is_sliding = false
			slide_cooldown = SLIDE_COOLDOWN
		else:
			_slide_timer -= delta
			# Mild steering carve while sliding
			if absf(input_dir.x) > 0.05:
				var right := transform.basis.x
				right.y = 0.0
				_slide_dir = (_slide_dir + right.normalized() * (input_dir.x * delta * 1.8)).normalized()
			# Downhill slope boost vs flat friction
			var floor_n := get_floor_normal()
			var slope_push := floor_n.dot(_slide_dir) # Positive when moving downhill!
			if slope_push > 0.07:
				_slide_speed = minf(_slide_speed + slope_push * 42.0 * delta, SLIDE_MAX_SPEED)
				_slide_timer = minf(_slide_timer + delta * 0.55, SLIDE_MAX_DURATION)
			else:
				_slide_speed = move_toward(_slide_speed, 0.0, 19.0 * delta)
			velocity.x = _slide_dir.x * _slide_speed + knockback_vel.x
			velocity.z = _slide_dir.z * _slide_speed + knockback_vel.z
			_slide_spark_timer += delta
			if _slide_spark_timer >= 0.09 and Game.map != null and DisplayServer.get_name() != "headless":
				_slide_spark_timer = 0.0
				ShooterVFX.spawn_smoke_puff(Game.map, global_position - Vector3.UP * 0.7, 0.16, Color(0.75, 0.72, 0.65, 0.4), 0.24, 0.6)
			if _slide_timer <= 0.0 or _slide_speed < 8.5:
				is_sliding = false
				slide_cooldown = SLIDE_COOLDOWN

	if not is_sliding:
		if do_jump and is_on_floor() and not dead and not did_slide_jump:
			velocity.y = JUMP_VELOCITY

		var desired_x := 0.0
		var desired_z := 0.0
		if direction and not dead:
			if spawning:
				move_speed = SPEED * 3.0
			desired_x = direction.x * move_speed
			desired_z = direction.z * move_speed

		var kb_drag := 8.0 if is_on_floor() else 1.4
		knockback_vel.x = move_toward(knockback_vel.x, 0.0, kb_drag * 4.0 * delta)
		knockback_vel.z = move_toward(knockback_vel.z, 0.0, kb_drag * 4.0 * delta)
		knockback_vel.y = 0.0

		var accel := 95.0 if is_on_floor() else 28.0
		velocity.x = move_toward(velocity.x, desired_x + knockback_vel.x, accel * delta)
		velocity.z = move_toward(velocity.z, desired_z + knockback_vel.z, accel * delta)

	# Authoritative void-fall detection (for solo player & server bots; online humans checked on server upload too)
	if Game.is_match_authority() and global_position.y < Game.active_void_y and not dead:
		var killer_id := last_hit if last_hit != 0 else peer_id
		Game.server_damage_player(peer_id, 9999.0, killer_id, "The Abyss", false)

	move_and_slide()
	sync_rot = rotation_degrees
	sync_pos = global_position
