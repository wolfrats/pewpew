class_name PlayerController
extends Node3D

@export var look_up_max := deg_to_rad(-80.0)
@export var look_down_max := deg_to_rad(80.0)
@export var mouse_sensitivity: float = 0.0028

const DEFAULT_FOV: float = 88.0
const DEFAULT_SPRING_LEN: float = 3.6
const ADS_SPRING_LEN: float = 1.9
const HURT_DISTANCE: float = 2.0

var items_visible: Array = []
var item_selected: int = 0
var _last_hovered_item: Item = null
var _pickup_debounce: Dictionary = {} # item_id -> cooldown sec
var nearby_vehicle: Vehicle = null
var _last_prompted_vehicle: Vehicle = null
var pitch: float = 0.0
var is_first_person: bool = false
var crosshair_spread: float = 0.0
var recoil_pitch: float = 0.0
var grenade_cooldown: float = 0.0
var _burst_shots_left: int = 0
var _burst_timer: float = 0.0
var _burst_weapon_id: int = -1
var hurt_dir: float = 0.0
var hurt_time: Vector3 = Vector3.ONE

# Killcam & Spectator Mode state
var killcam_active: bool = false
var killcam_timer: float = 0.0
var killcam_info: Dictionary = {}
var is_spectating: bool = false
var spectate_target_id: int = 0
var spectate_first_person: bool = false
var _spec_yaw: float = 0.0
var _spec_pitch: float = -0.24
var _death_pos: Vector3 = Vector3.ZERO

@onready var player: Player = $".."
@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var camera: Camera3D = $CameraPivot/SpringArm3D/PlayerCamera
@onready var ui: PlayerUI = $PlayerUI

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Game.player_died.connect(_on_player_died)
	Game.player_hurt.connect(_on_player_hurt)
	$HurtArrow.visible = false

func _physics_process(delta: float) -> void:
	# Decay pickup request debounce timers
	if not _pickup_debounce.is_empty():
		var expired: Array = []
		for k in _pickup_debounce.keys():
			_pickup_debounce[k] = float(_pickup_debounce[k]) - delta
			if _pickup_debounce[k] <= 0.0:
				expired.append(k)
		for k in expired:
			_pickup_debounce.erase(k)

	# Hurt direction indicator arrow
	if $HurtArrow.visible:
		$HurtArrow.global_rotation = Vector3(-PI * 0.5, hurt_dir + PI, 0)
		$HurtArrow.global_position.y = player.global_position.y
		$HurtArrow.position.x = sin(hurt_dir - player.global_rotation.y) * HURT_DISTANCE
		$HurtArrow.position.z = cos(hurt_dir - player.global_rotation.y) * HURT_DISTANCE
		$HurtArrow.scale = hurt_time
		hurt_time *= 0.94
		if hurt_time.x < 0.1:
			$HurtArrow.visible = false

	if grenade_cooldown > 0.0:
		grenade_cooldown = maxf(grenade_cooldown - delta, 0.0)

	# Smooth recoil recovery & crosshair spread decay
	recoil_pitch = lerpf(recoil_pitch, 0.0, minf(delta * 12.0, 1.0))
	crosshair_spread = lerpf(crosshair_spread, 0.0, minf(delta * 10.0, 1.0))

	# Explosion screen shake decay
	ShooterVFX.screen_shake = maxf(ShooterVFX.screen_shake - delta * 2.8, 0.0)
	var shake_amt := ShooterVFX.screen_shake
	camera.h_offset = randf_range(-shake_amt, shake_amt) * 0.35
	camera.v_offset = randf_range(-shake_amt, shake_amt) * 0.35

	# Apply pitch + recoil to camera pivot and sync to player's held weapon mount
	camera_pivot.rotation.x = clampf(pitch + recoil_pitch, look_up_max, look_down_max)
	player.sync_pitch = camera_pivot.rotation.x

	# Handle Killcam & Spectator camera while dead; restore normal camera on respawn
	if player.dead:
		_process_dead_camera(delta)
		return
	elif killcam_active or is_spectating or camera.top_level:
		_exit_dead_camera()

	# Driving mode camera, aiming & vehicle controls
	if player.in_vehicle and player.current_vehicle != null and is_instance_valid(player.current_vehicle):
		_process_vehicle_control(delta)
		return

	# Smooth camera pivot height (crouch-slide drop vs standing)
	var target_pivot_y := -0.48 if player.is_sliding else 0.0
	camera_pivot.position.y = lerpf(camera_pivot.position.y, target_pivot_y, minf(delta * 14.0, 1.0))

	# ADS & 1st/3rd person camera interpolation (+ subtle speed FOV kick while sliding/grappling)
	var spec := WeaponDB.get_weapon(player.equipped_weapon)
	var is_ads := Input.is_action_pressed(&"ads") and not player.dead and not player.spawning
	var speed_fov_bonus := 8.0 if player.is_grappling else (6.0 if player.is_sliding else 0.0)
	var target_fov: float = spec.get("ads_fov", 64.0) if is_ads else (DEFAULT_FOV + speed_fov_bonus)
	var target_len: float = 0.0 if is_first_person else (ADS_SPRING_LEN if is_ads else DEFAULT_SPRING_LEN)
	var target_x: float = 0.0 if is_first_person else (1.05 if is_ads else 1.25)

	camera.fov = lerpf(camera.fov, target_fov, minf(delta * 14.0, 1.0))
	spring_arm.spring_length = lerpf(spring_arm.spring_length, target_len, minf(delta * 14.0, 1.0))
	spring_arm.position.x = lerpf(spring_arm.position.x, target_x, minf(delta * 14.0, 1.0))
	if player.has_node("MeshInstance3D"):
		player.get_node("MeshInstance3D").visible = not is_first_person
	if player.has_node("Visor"):
		player.get_node("Visor").visible = not is_first_person

	# Hover labels & pickup check (E to pick up, debounced auto-pickup for health/ammo)
	_prune_visible_items()
	var hovered_item: Item = null
	for it in items_visible:
		if not it.taken:
			if it.pickup_type == "health" and player.health < Game.max_health:
				_try_request_pickup(it.item_id)
				continue
			elif it.pickup_type == "ammo":
				_try_request_pickup(it.item_id)
				continue
			if hovered_item == null:
				hovered_item = it

	if _last_hovered_item != hovered_item:
		if _last_hovered_item != null and is_instance_valid(_last_hovered_item):
			_last_hovered_item.hide_label()
		_last_hovered_item = hovered_item
		if hovered_item != null:
			hovered_item.show_label()
	if hovered_item != null and Input.is_action_just_pressed(&"pick_up"):
		_try_request_pickup(hovered_item.item_id)

	# Nearby unoccupied vehicle detection & prompt
	_update_nearby_vehicle()
	if nearby_vehicle != null and hovered_item == null and not player.dead and not player.spawning:
		if Input.is_action_just_pressed(&"pick_up"):
			Game.request_enter_vehicle_local(nearby_vehicle.vehicle_id, player.peer_id)

	# Crosshair target detection
	var aim_hit := _raycast_from_camera(350.0)
	var hit_reticle := _get_reticle_state_for_collider(aim_hit.get("collider", null)) if not aim_hit.is_empty() else ""
	if hit_reticle != "":
		ui.set_reticule_state(hit_reticle)
	elif hovered_item != null or nearby_vehicle != null:
		ui.set_reticule_state("ITEM")
	else:
		ui.set_reticule_state("DEFAULT")

	# Process active multi-round burst (e.g. Viper Pulse DMR 3-round burst)
	if _burst_shots_left > 0:
		if player.dead or player.spawning or player.is_reloading or player.equipped_weapon != _burst_weapon_id:
			_burst_shots_left = 0
		else:
			_burst_timer -= delta
			if _burst_timer <= 0.0:
				_burst_shots_left -= 1
				var bspec := WeaponDB.get_weapon(_burst_weapon_id)
				_burst_timer = float(bspec.get("burst_delay", 0.065))
				_execute_single_shot(is_ads, true)

	# Continuous / automatic firing while left mouse is held
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not player.dead and not player.spawning:
		if Input.is_action_pressed(&"shoot"):
			if spec["auto"] or Input.is_action_just_pressed(&"shoot"):
				_try_fire_weapon(delta, is_ads)
			if player.equipped_weapon == WeaponDB.WeaponId.MINIGUN or player.equipped_weapon == WeaponDB.WeaponId.SAWBLADE_LAUNCHER:
				player.spin_weapon_barrels(delta)

func _try_request_pickup(item_id: int) -> void:
	if _pickup_debounce.has(item_id):
		return
	_pickup_debounce[item_id] = 0.35
	Game.request_pickup_local(item_id)

func _prune_visible_items() -> void:
	var kept: Array = []
	for it in items_visible:
		if is_instance_valid(it) and it is Item:
			kept.append(it)
	items_visible = kept

func _get_reticle_state_for_collider(col: Object, own_vehicle: Vehicle = null) -> String:
	if col == null:
		return ""
	if col is Player:
		return "ALLY" if Game.is_friendly(player.peer_id, (col as Player).peer_id) else "ENEMY"
	if col is ExplosiveBarrel:
		return "ENEMY"
	if col is Vehicle:
		var veh: Vehicle = col
		if veh == own_vehicle or veh.destroyed:
			return ""
		if veh.driver_id != 0 and Game.is_friendly(player.peer_id, veh.driver_id):
			return "ALLY"
		return "ENEMY"
	return ""

func _raycast_from_camera(max_dist: float) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var origin := camera.global_position
	var forward := -camera.global_transform.basis.z
	var q := PhysicsRayQueryParameters3D.create(origin, origin + forward * max_dist)
	q.collision_mask = 1 | 2 | 8
	var exclude_list: Array[RID] = [player.get_rid()]
	if player.in_vehicle and player.current_vehicle != null and is_instance_valid(player.current_vehicle):
		exclude_list.append(player.current_vehicle.get_rid())
	q.exclude = exclude_list
	return space.intersect_ray(q)

func on_entered_vehicle(v: Vehicle) -> void:
	if _last_prompted_vehicle != null and is_instance_valid(_last_prompted_vehicle):
		_last_prompted_vehicle.set_prompt_visible(false)
	_last_prompted_vehicle = null
	nearby_vehicle = null
	if _last_hovered_item != null and is_instance_valid(_last_hovered_item):
		_last_hovered_item.hide_label()
	_last_hovered_item = null
	if spring_arm != null and v != null and is_instance_valid(v):
		spring_arm.add_excluded_object(v.get_rid())

func on_exited_vehicle(_v: Vehicle) -> void:
	if spring_arm != null:
		spring_arm.clear_excluded_objects()

func _update_nearby_vehicle() -> void:
	var best: Vehicle = null
	var best_d2 := 6.4 * 6.4
	if not player.dead and not player.spawning:
		for node in get_tree().get_nodes_in_group("vehicles"):
			if not (node is Vehicle):
				continue
			var v: Vehicle = node
			if v.destroyed or v.is_occupied():
				continue
			var d2 := player.global_position.distance_squared_to(v.global_position + Vector3.UP * 0.8)
			if d2 < best_d2:
				best_d2 = d2
				best = v
	nearby_vehicle = best
	if _last_prompted_vehicle != best:
		if _last_prompted_vehicle != null and is_instance_valid(_last_prompted_vehicle):
			_last_prompted_vehicle.set_prompt_visible(false)
		_last_prompted_vehicle = best
	if best != null:
		best.set_prompt_visible(true)

func _process_vehicle_control(delta: float) -> void:
	var v: Vehicle = player.current_vehicle
	var is_zoom := Input.is_action_pressed(&"ads") and not v.has_secondary_weapon() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var target_fov := 62.0 if is_zoom else (DEFAULT_FOV + 11.0 if v.is_boosting else DEFAULT_FOV + 4.0)
	var target_len := 0.0 if is_first_person else float(v.spec.get("cam_distance", 7.8))
	var hood_off: Vector3 = v.spec.get("hood_cam_offset", Vector3(0.0, 2.0, -0.4))
	var seat_off: Vector3 = v.spec.get("seat_offset", Vector3(0.0, 1.0, 0.0))
	var target_pivot_y := (hood_off.y - seat_off.y) if is_first_person else (float(v.spec.get("cam_height", 3.0)) - seat_off.y - 0.65)

	camera.fov = lerpf(camera.fov, target_fov, minf(delta * 10.0, 1.0))
	spring_arm.spring_length = lerpf(spring_arm.spring_length, target_len, minf(delta * 10.0, 1.0))
	spring_arm.position.x = lerpf(spring_arm.position.x, 0.0, minf(delta * 12.0, 1.0))
	camera_pivot.position.y = lerpf(camera_pivot.position.y, target_pivot_y, minf(delta * 10.0, 1.0))

	var hide_body := is_first_person or bool(v.spec.get("hide_driver", false))
	if player.has_node("MeshInstance3D"):
		player.get_node("MeshInstance3D").visible = not hide_body
	if player.has_node("Visor"):
		player.get_node("Visor").visible = not hide_body

	var aim_hit := _raycast_from_camera(360.0)
	var aim_point: Vector3 = aim_hit["position"] if not aim_hit.is_empty() else (camera.global_position - camera.global_transform.basis.z * 360.0)
	var veh_reticle := _get_reticle_state_for_collider(aim_hit.get("collider", null), v) if not aim_hit.is_empty() else ""
	ui.set_reticule_state(veh_reticle if veh_reticle != "" else "DEFAULT")

	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or player.dead:
		v.clear_inputs()
		return

	v.input_throttle = Input.get_axis(&"move_backward", &"move_forward")
	v.input_steer = Input.get_axis(&"move_left", &"move_right")
	v.input_boost = Input.is_action_pressed(&"sprint")
	v.input_space = Input.is_action_pressed(&"move_jump")
	v.input_descend = Input.is_action_pressed(&"vehicle_descend")
	v.input_camera_yaw = player.rotation.y
	v.input_aim_point = aim_point
	v.has_aim_point = true

	if Input.is_action_pressed(&"shoot"):
		if v.try_fire_primary(aim_point, player.peer_id, false):
			crosshair_spread = clampf(crosshair_spread + 6.0, 0.0, 42.0)
	if Input.is_action_pressed(&"ads") and v.has_secondary_weapon():
		if v.try_fire_secondary(aim_point, player.peer_id, false):
			crosshair_spread = clampf(crosshair_spread + 3.5, 0.0, 42.0)

func _try_fire_weapon(_delta: float, is_ads: bool) -> void:
	if player.fire_cooldown > 0.0 or player.is_reloading or _burst_shots_left > 0:
		return
	var wid := player.equipped_weapon
	if not player.owned_weapons.has(wid):
		return
	var spec := WeaponDB.get_weapon(wid)
	var bcount: int = int(spec.get("burst_count", 1))
	if not _execute_single_shot(is_ads, false):
		return
	if bcount > 1:
		_burst_shots_left = bcount - 1
		_burst_weapon_id = wid
		_burst_timer = float(spec.get("burst_delay", 0.065))

func _execute_single_shot(is_ads: bool, is_burst_followup: bool) -> bool:
	var wid := player.equipped_weapon
	if not player.owned_weapons.has(wid):
		return false
	var state: Dictionary = player.owned_weapons[wid]
	var spec := WeaponDB.get_weapon(wid)

	if state["mag"] <= 0:
		_burst_shots_left = 0
		if state["reserve"] > 0:
			player.start_reload()
		else:
			player.fire_cooldown = 0.25
			SoundFX.play_2d(self, "empty", -6.0, 0.08)
		return false

	state["mag"] -= 1
	if not is_burst_followup:
		player.fire_cooldown = spec["fire_rate"]

	# Compute exact aim point from center of screen
	var aim_hit := _raycast_from_camera(spec["range"])
	var aim_point: Vector3 = aim_hit["position"] if not aim_hit.is_empty() else (camera.global_position - camera.global_transform.basis.z * spec["range"])
	var muzzle_pos := player.get_muzzle_global_position()
	var base_dir := (aim_point - muzzle_pos).normalized()

	# Recoil, weapon kick, crosshair bloom, camera punch, and optional self-recoil impulse (Super Doom-Stick!)
	var rec: float = spec["recoil"]
	recoil_pitch = clampf(recoil_pitch + deg_to_rad(rec * (0.55 if is_ads else 0.95)), 0.0, deg_to_rad(14.0))
	player.apply_weapon_kick(clampf(rec * 0.055, 0.05, 0.35))
	crosshair_spread = clampf(crosshair_spread + rec * 5.0, 0.0, 48.0)
	if rec >= 3.5:
		ShooterVFX.add_screen_shake(rec * 0.06)
	var self_kb: float = float(spec.get("self_recoil_impulse", 0.0))
	if self_kb > 0.0:
		var push_back := camera.global_transform.basis.z.normalized() * self_kb
		player.add_knockback(push_back)

	var spread: float = spec["ads_spread"] if is_ads else spec["spread"]
	var proj_type: int = spec["projectile"]

	if proj_type in [
		WeaponDB.ProjectileType.ROCKET,
		WeaponDB.ProjectileType.GRENADE_SHELL,
		WeaponDB.ProjectileType.PLASMA_BOLT,
		WeaponDB.ProjectileType.FLAME,
		WeaponDB.ProjectileType.MICRO_ROCKET,
		WeaponDB.ProjectileType.SAWBLADE,
		WeaponDB.ProjectileType.BLACK_HOLE,
		WeaponDB.ProjectileType.BFG_ORB,
	]:
		var kind := ShooterProjectile.Kind.ROCKET
		if proj_type == WeaponDB.ProjectileType.GRENADE_SHELL:
			kind = ShooterProjectile.Kind.GRENADE_SHELL
		elif proj_type == WeaponDB.ProjectileType.PLASMA_BOLT:
			kind = ShooterProjectile.Kind.PLASMA_BOLT
		elif proj_type == WeaponDB.ProjectileType.FLAME:
			kind = ShooterProjectile.Kind.FLAME
		elif proj_type == WeaponDB.ProjectileType.MICRO_ROCKET:
			kind = ShooterProjectile.Kind.MICRO_ROCKET
		elif proj_type == WeaponDB.ProjectileType.SAWBLADE:
			kind = ShooterProjectile.Kind.SAWBLADE
		elif proj_type == WeaponDB.ProjectileType.BLACK_HOLE:
			kind = ShooterProjectile.Kind.BLACK_HOLE
		elif proj_type == WeaponDB.ProjectileType.BFG_ORB:
			kind = ShooterProjectile.Kind.BFG_ORB

		var salvo_count: int = spec.get("pellets", 1)
		var shot_dirs := PackedVector3Array()
		for _s in range(salvo_count):
			var shot_dir := _apply_spread(base_dir, spread)
			if kind == ShooterProjectile.Kind.GRENADE_SHELL:
				shot_dir = (shot_dir + Vector3.UP * 0.14).normalized()
			shot_dirs.append(shot_dir)

		if Game.is_match_authority():
			for shot_dir in shot_dirs:
				Game.server_spawn_projectile(
					player.peer_id,
					kind,
					muzzle_pos + shot_dir * 0.5,
					shot_dir,
					spec["projectile_speed"],
					spec["damage"],
					spec["blast_radius"],
					spec["knockback"],
					spec["name"]
				)
		else:
			Game.request_fire_projectile_rpc.rpc_id(Server.PEER_ID, wid, false, muzzle_pos, shot_dirs)
	else:
		# Hitscan, Piercing Railgun, or Chain-Lightning Tesla Cannon
		var pellets: int = spec["pellets"]
		var ray_origin := camera.global_position
		var cam_base_dir := (aim_point - ray_origin).normalized()
		var shot_dirs := PackedVector3Array()
		for _p in range(pellets):
			shot_dirs.append(_apply_spread(cam_base_dir, spread))

		if Game.is_match_authority():
			Game.server_execute_hitscan(player.peer_id, wid, muzzle_pos, ray_origin, shot_dirs, 1.0, false, 0.0, true)
		else:
			# Immediate 0ms client-side visual feedback (no local damage — server validates with lag comp!)
			var hit_points: Array = []
			var hit_normals: Array = []
			var space := get_world_3d().direct_space_state
			var max_range: float = spec["range"]
			for ray_dir in shot_dirs:
				var q := PhysicsRayQueryParameters3D.create(ray_origin, ray_origin + ray_dir * max_range)
				q.collision_mask = 1 | 2 | 8
				q.exclude = [player.get_rid()]
				var res := space.intersect_ray(q)
				if not res.is_empty():
					hit_points.append(res["position"])
					hit_normals.append(res["normal"])
				else:
					hit_points.append(muzzle_pos + ray_dir * max_range)
					hit_normals.append(-ray_dir)
			Game.play_shot_vfx(player.peer_id, wid, muzzle_pos, hit_points, hit_normals)
			Game.request_fire_hitscan_rpc.rpc_id(Server.PEER_ID, wid, muzzle_pos, ray_origin, shot_dirs, Game.get_net_time())

	# Auto-reload when magazine hits 0
	if state["mag"] <= 0 and state["reserve"] > 0:
		_burst_shots_left = 0
		player.start_reload()
	return true

func _try_throw_grenade() -> void:
	if grenade_cooldown > 0.0 or player.dead or player.spawning:
		return
	var gid := player.active_grenade
	var count: int = player.grenades.get(gid, 0)
	if count <= 0:
		for k in player.grenades.keys():
			if player.grenades[k] > 0:
				player.active_grenade = k
				gid = k
				count = player.grenades[k]
				break
	if count <= 0:
		SoundFX.play_2d(self, "empty", -6.0)
		return

	player.grenades[gid] = count - 1
	grenade_cooldown = 0.55

	var gspec := WeaponDB.get_grenade(gid)
	var throw_origin := player.global_position + Vector3.UP * 0.8 - camera.global_transform.basis.z * 0.8
	var throw_dir := (-camera.global_transform.basis.z + Vector3.UP * 0.28).normalized()
	var kind := ShooterProjectile.Kind.FRAG
	if gid == WeaponDB.GrenadeId.CLUSTER:
		kind = ShooterProjectile.Kind.CLUSTER
	elif gid == WeaponDB.GrenadeId.STICKY:
		kind = ShooterProjectile.Kind.STICKY
	elif gid == WeaponDB.GrenadeId.IMPULSE:
		kind = ShooterProjectile.Kind.IMPULSE
	elif gid == WeaponDB.GrenadeId.VORTEX:
		kind = ShooterProjectile.Kind.VORTEX_GRENADE
	elif gid == WeaponDB.GrenadeId.INCENDIARY:
		kind = ShooterProjectile.Kind.INCENDIARY

	if Game.is_match_authority():
		Game.server_spawn_projectile(
			player.peer_id,
			kind,
			throw_origin,
			throw_dir,
			gspec["speed"],
			gspec["damage"],
			gspec["blast_radius"],
			gspec["knockback"],
			gspec["name"]
		)
	else:
		var dirs := PackedVector3Array([throw_dir])
		Game.request_fire_projectile_rpc.rpc_id(Server.PEER_ID, gid, true, throw_origin, dirs)

func _apply_spread(dir: Vector3, spread: float) -> Vector3:
	if spread <= 0.0:
		return dir
	var jitter := Vector3(
		randf_range(-spread, spread),
		randf_range(-spread, spread),
		randf_range(-spread, spread)
	)
	return (dir + jitter).normalized()

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if player.dead and is_spectating:
			_spec_yaw -= event.relative.x * mouse_sensitivity
			_spec_pitch = clampf(_spec_pitch - event.relative.y * mouse_sensitivity, deg_to_rad(-65.0), deg_to_rad(25.0))
			return
		var sens := mouse_sensitivity * (0.6 if Input.is_action_pressed(&"ads") else 1.0)
		player.rotation.y -= event.relative.x * sens
		pitch = clampf(pitch - event.relative.y * sens, look_up_max, look_down_max)

	if event.is_action_pressed(&"ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED

	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return

	# Spectator & Killcam controls while dead
	if player.dead:
		if killcam_active and Game.active_game_type == Game.GAME_TYPES.BATTLE_ROYALE:
			if event.is_action_pressed(&"shoot") or event.is_action_pressed(&"move_jump"):
				killcam_active = false
				is_spectating = true
				_ensure_valid_spectate_target()
				return
		if is_spectating:
			if event.is_action_pressed(&"shoot") or (event is InputEventKey and event.pressed and event.keycode == KEY_RIGHT):
				cycle_spectate_target(1)
			elif event.is_action_pressed(&"ads") or (event is InputEventKey and event.pressed and event.keycode == KEY_LEFT):
				cycle_spectate_target(-1)
			elif event.is_action_pressed(&"toggle_camera"):
				spectate_first_person = not spectate_first_person
		return

	if event.is_action_pressed(&"enter_vehicle") and not player.dead and not player.spawning:
		if player.in_vehicle and player.current_vehicle != null and is_instance_valid(player.current_vehicle):
			Game.request_exit_vehicle_local(player.current_vehicle.vehicle_id, player.peer_id)
		elif nearby_vehicle != null and is_instance_valid(nearby_vehicle) and not nearby_vehicle.destroyed and not nearby_vehicle.is_occupied():
			Game.request_enter_vehicle_local(nearby_vehicle.vehicle_id, player.peer_id)
		return

	if event.is_action_pressed(&"toggle_camera"):
		is_first_person = not is_first_person
		return

	if player.in_vehicle:
		return

	if event.is_action_pressed(&"grapple") and not player.dead and not player.spawning:
		if player.is_grappling:
			player.stop_grapple(false, true)
		else:
			_try_fire_grapple()
		return

	if event.is_action_pressed(&"reload"):
		player.start_reload()
	elif event.is_action_pressed(&"throw_grenade"):
		_try_throw_grenade()
	elif event.is_action_pressed(&"cycle_grenade"):
		player.active_grenade = (player.active_grenade + 1) % WeaponDB.get_grenade_count()
		SoundFX.play_2d(self, "reload", -12.0, 0.12)
	elif event.is_action_pressed(&"weapon_next"):
		player.cycle_weapon(-1)
	elif event.is_action_pressed(&"weapon_prev"):
		player.cycle_weapon(1)
	else:
		for i in range(WeaponDB.get_weapon_count()):
			if event.is_action_pressed("weapon_%d" % (i + 1)):
				player.select_weapon(i)
				break

func _unhandled_input(event: InputEvent) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _on_view_cast_body_entered(body: Node) -> void:
	if body is Item and not items_visible.has(body):
		items_visible.append(body)

func _on_view_cast_body_exited(body: Node) -> void:
	var idx := items_visible.find(body)
	if idx >= 0:
		items_visible.remove_at(idx)

func _try_fire_grapple() -> void:
	if player.grapple_charges <= 0 or player.grapple_cooldown > 0.0:
		return
	var space := get_world_3d().direct_space_state
	var origin := camera.global_position
	var forward := -camera.global_transform.basis.z
	var q := PhysicsRayQueryParameters3D.create(origin, origin + forward * Player.GRAPPLE_RANGE)
	q.collision_mask = 1 | 8 | 16 # World geometry, barrels, vehicles
	q.exclude = [player.get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		SoundFX.play_2d(self, "empty", -8.0, 0.05)
		return
	player.start_grapple(hit["position"], hit["collider"])

func _exit_dead_camera() -> void:
	killcam_active = false
	killcam_timer = 0.0
	is_spectating = false
	spectate_target_id = 0
	spectate_first_person = false
	if camera != null:
		camera.top_level = false
		camera.transform = Transform3D.IDENTITY
		camera.fov = DEFAULT_FOV

func get_spectate_target() -> Player:
	if spectate_target_id == 0:
		return null
	var p := Game.get_player(spectate_target_id)
	if p != null and is_instance_valid(p) and not p.dead:
		return p
	return null

func _get_alive_fighters() -> Array[Player]:
	var alive: Array[Player] = []
	if Game.players == null:
		return alive
	for node in Game.players.get_children():
		if node is Player:
			var p: Player = node
			if not p.dead and p.peer_id != player.peer_id:
				alive.append(p)
	return alive

func _ensure_valid_spectate_target() -> void:
	var cur := get_spectate_target()
	if cur != null:
		return
	var alive := _get_alive_fighters()
	if not alive.is_empty():
		spectate_target_id = alive[0].peer_id
	else:
		spectate_target_id = 0

func cycle_spectate_target(step: int) -> void:
	var alive := _get_alive_fighters()
	if alive.is_empty():
		spectate_target_id = 0
		return
	var cur_idx := -1
	for i in range(alive.size()):
		if alive[i].peer_id == spectate_target_id:
			cur_idx = i
			break
	if cur_idx == -1:
		spectate_target_id = alive[0].peer_id
	else:
		spectate_target_id = alive[posmod(cur_idx + step, alive.size())].peer_id

func _process_dead_camera(delta: float) -> void:
	if camera == null:
		return
	if not camera.top_level:
		camera.top_level = true

	camera.fov = lerpf(camera.fov, DEFAULT_FOV, minf(delta * 8.0, 1.0))

	if killcam_active:
		killcam_timer = maxf(killcam_timer - delta, 0.0)
		var killer := Game.get_player(int(killcam_info.get("killer_id", 0)))
		var is_self := bool(killcam_info.get("self_kill", false))
		if not is_self and killer != null and is_instance_valid(killer) and not killer.dead:
			var focus := killer.global_position + Vector3.UP * 0.9
			var to_victim := (_death_pos - focus)
			to_victim.y = 0.0
			var dir := to_victim.normalized() if to_victim.length_squared() > 0.25 else Vector3(0.0, 0.0, 1.0)
			var cam_goal := focus + dir * 6.2 + Vector3.UP * 2.4
			camera.global_position = camera.global_position.lerp(cam_goal, minf(delta * 6.5, 1.0))
			if camera.global_position.distance_squared_to(focus) > 0.25:
				camera.look_at(focus, Vector3.UP)
		else:
			# Self-kill or killer also dead: cinematic slow orbit around death spot
			_spec_yaw += delta * 0.65
			var cam_goal := _death_pos + Vector3(sin(_spec_yaw) * 6.5, 3.2, cos(_spec_yaw) * 6.5)
			camera.global_position = camera.global_position.lerp(cam_goal, minf(delta * 5.0, 1.0))
			if camera.global_position.distance_squared_to(_death_pos + Vector3.UP * 0.5) > 0.25:
				camera.look_at(_death_pos + Vector3.UP * 0.5, Vector3.UP)

		if killcam_timer <= 0.0 and Game.active_game_type == Game.GAME_TYPES.BATTLE_ROYALE:
			killcam_active = false
			is_spectating = true
			_ensure_valid_spectate_target()
		return

	if is_spectating:
		_ensure_valid_spectate_target()
		var target := get_spectate_target()
		if target == null:
			_spec_yaw += delta * 0.35
			var fallback_pos := Game.arena_center + Vector3(sin(_spec_yaw) * 35.0, 28.0, cos(_spec_yaw) * 35.0)
			camera.global_position = camera.global_position.lerp(fallback_pos, minf(delta * 4.0, 1.0))
			camera.look_at(Game.arena_center, Vector3.UP)
			return

		var focus := target.global_position + Vector3.UP * (1.2 if target.in_vehicle else 0.7)
		if spectate_first_person:
			var yaw := target.rotation.y
			var tpitch := target.sync_pitch
			var fwd := (Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tpitch)) * Vector3(0.0, 0.0, -1.0)
			var eye := focus + fwd * 0.65
			camera.global_position = camera.global_position.lerp(eye, minf(delta * 18.0, 1.0))
			camera.look_at(eye + fwd * 25.0, Vector3.UP)
		else:
			var dist := 9.2 if target.in_vehicle else 5.6
			var offset := Basis(Vector3.UP, _spec_yaw) * Basis(Vector3.RIGHT, _spec_pitch) * Vector3(0.0, 0.0, dist)
			var desired := focus + offset
			var space := get_world_3d().direct_space_state
			var q := PhysicsRayQueryParameters3D.create(focus, desired)
			q.collision_mask = 1
			var ex: Array[RID] = [target.get_rid()]
			if target.in_vehicle and target.current_vehicle != null and is_instance_valid(target.current_vehicle):
				ex.append(target.current_vehicle.get_rid())
			q.exclude = ex
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				desired = (hit["position"] as Vector3) - offset.normalized() * 0.4
			camera.global_position = camera.global_position.lerp(desired, minf(delta * 12.0, 1.0))
			if camera.global_position.distance_squared_to(focus) > 0.25:
				camera.look_at(focus, Vector3.UP)

func _on_player_died(dead_id: int, killer_id: int, weapon_name: String) -> void:
	if dead_id == player.peer_id:
		_death_pos = player.global_position
		_spec_yaw = player.rotation.y
		_spec_pitch = -0.24
		var killer := Game.get_player(killer_id)
		var is_self := (killer_id == player.peer_id or killer == null)
		var dist_m := int(round(_death_pos.distance_to(killer.global_position))) if (not is_self and killer != null) else 0
		var killer_hp := maxi(int(ceil(killer.health)), 0) if (not is_self and killer != null) else 0
		killcam_info = {
			"killer_id": killer_id,
			"killer_name": Game.get_player_name(killer_id),
			"weapon_name": weapon_name,
			"distance_m": dist_m,
			"killer_hp": killer_hp,
			"self_kill": is_self,
		}
		killcam_active = true
		killcam_timer = 3.0
		is_spectating = false
		spectate_target_id = killer_id if (not is_self and killer != null and not killer.dead) else 0
	elif is_spectating and dead_id == spectate_target_id:
		# Auto-follow whoever eliminated our spectated target!
		var next_k := Game.get_player(killer_id)
		if next_k != null and not next_k.dead and killer_id != player.peer_id:
			spectate_target_id = killer_id
		else:
			cycle_spectate_target(1)
	elif killer_id == player.peer_id and dead_id != player.peer_id:
		# Health reward is already applied authoritatively by server; award extra grenade + SFX locally
		player.grenades[player.active_grenade] = mini(player.grenades.get(player.active_grenade, 0) + 1, 8)
		SoundFX.play_2d(self, "kill", -3.0, 0.05)

func _on_player_hurt(pid: int, from: int, _damage: float, _is_crit: bool) -> void:
	if pid != player.peer_id:
		return
	var enemy := Game.get_player(from)
	if enemy == null or enemy == player:
		return
	$HurtArrow.visible = true
	$HurtArrow.scale = Vector3.ONE
	hurt_time = Vector3.ONE
	hurt_dir = Vector2(player.global_position.z, player.global_position.x).angle_to_point(
		Vector2(enemy.global_position.z, enemy.global_position.x)
	)
	$HurtArrow.global_rotation = Vector3(-PI * 0.5, hurt_dir + PI, 0)
	$HurtArrow.position.x = sin(hurt_dir - player.global_rotation.y) * HURT_DISTANCE
	$HurtArrow.position.z = cos(hurt_dir - player.global_rotation.y) * HURT_DISTANCE
