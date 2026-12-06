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
var nearby_vehicle: Vehicle = null
var _last_prompted_vehicle: Vehicle = null
var pitch: float = 0.0
var is_first_person: bool = false
var crosshair_spread: float = 0.0
var recoil_pitch: float = 0.0
var grenade_cooldown: float = 0.0
var hurt_dir: float = 0.0
var hurt_time: Vector3 = Vector3.ONE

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

	# Driving mode camera, aiming & vehicle controls
	if player.in_vehicle and player.current_vehicle != null and is_instance_valid(player.current_vehicle):
		_process_vehicle_control(delta)
		return

	# Restore camera pivot vertical offset when on foot
	camera_pivot.position.y = lerpf(camera_pivot.position.y, 0.0, minf(delta * 12.0, 1.0))

	# ADS & 1st/3rd person camera interpolation
	var spec := WeaponDB.get_weapon(player.equipped_weapon)
	var is_ads := Input.is_action_pressed(&"ads") and not player.dead and not player.spawning
	var target_fov: float = spec.get("ads_fov", 64.0) if is_ads else DEFAULT_FOV
	var target_len: float = 0.0 if is_first_person else (ADS_SPRING_LEN if is_ads else DEFAULT_SPRING_LEN)
	var target_x: float = 0.0 if is_first_person else (1.05 if is_ads else 1.25)

	camera.fov = lerpf(camera.fov, target_fov, minf(delta * 14.0, 1.0))
	spring_arm.spring_length = lerpf(spring_arm.spring_length, target_len, minf(delta * 14.0, 1.0))
	spring_arm.position.x = lerpf(spring_arm.position.x, target_x, minf(delta * 14.0, 1.0))
	if player.has_node("MeshInstance3D"):
		player.get_node("MeshInstance3D").visible = not is_first_person
	if player.has_node("Visor"):
		player.get_node("Visor").visible = not is_first_person

	# Hover labels & pickup check (E to pick up, auto-pickup for health/ammo!)
	_prune_visible_items()
	var hovered_item: Item = null
	for it in items_visible:
		if not it.taken:
			if it.pickup_type == "health" and player.health < Game.max_health:
				Game.pickup.rpc(it.item_id, player.peer_id)
				continue
			elif it.pickup_type == "ammo":
				Game.pickup.rpc(it.item_id, player.peer_id)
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
		Game.pickup.rpc(hovered_item.item_id, player.peer_id)

	# Nearby unoccupied vehicle detection & prompt
	_update_nearby_vehicle()
	if nearby_vehicle != null and hovered_item == null and not player.dead and not player.spawning:
		if Input.is_action_just_pressed(&"pick_up"):
			Game.request_enter_vehicle.rpc(nearby_vehicle.vehicle_id, player.peer_id)

	# Crosshair target detection
	var aim_hit := _raycast_from_camera(350.0)
	if not aim_hit.is_empty() and (aim_hit["collider"] is Player or aim_hit["collider"] is ExplosiveBarrel or (aim_hit["collider"] is Vehicle and not aim_hit["collider"].destroyed)):
		ui.set_reticule_state("ENEMY")
	elif hovered_item != null or nearby_vehicle != null:
		ui.set_reticule_state("ITEM")
	else:
		ui.set_reticule_state("DEFAULT")

	# Continuous / automatic firing while left mouse is held
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not player.dead and not player.spawning:
		if Input.is_action_pressed(&"shoot"):
			if spec["auto"] or Input.is_action_just_pressed(&"shoot"):
				_try_fire_weapon(delta, is_ads)
			if player.equipped_weapon == WeaponDB.WeaponId.MINIGUN:
				player.spin_weapon_barrels(delta)

func _prune_visible_items() -> void:
	var kept: Array = []
	for it in items_visible:
		if is_instance_valid(it) and it is Item:
			kept.append(it)
	items_visible = kept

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
	if not aim_hit.is_empty() and (aim_hit["collider"] is Player or aim_hit["collider"] is ExplosiveBarrel or (aim_hit["collider"] is Vehicle and aim_hit["collider"] != v and not aim_hit["collider"].destroyed)):
		ui.set_reticule_state("ENEMY")
	else:
		ui.set_reticule_state("DEFAULT")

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
	if player.fire_cooldown > 0.0 or player.is_reloading:
		return
	var wid := player.equipped_weapon
	if not player.owned_weapons.has(wid):
		return
	var state: Dictionary = player.owned_weapons[wid]
	var spec := WeaponDB.get_weapon(wid)

	if state["mag"] <= 0:
		if state["reserve"] > 0:
			player.start_reload()
		else:
			player.fire_cooldown = 0.25
			SoundFX.play_2d(self, "empty", -6.0, 0.08)
		return

	state["mag"] -= 1
	player.fire_cooldown = spec["fire_rate"]

	# Compute exact aim point from center of screen
	var aim_hit := _raycast_from_camera(spec["range"])
	var aim_point: Vector3 = aim_hit["position"] if not aim_hit.is_empty() else (camera.global_position - camera.global_transform.basis.z * spec["range"])
	var muzzle_pos := player.get_muzzle_global_position()
	var base_dir := (aim_point - muzzle_pos).normalized()

	# Recoil, weapon kick, crosshair bloom, and camera punch
	var rec: float = spec["recoil"]
	recoil_pitch = clampf(recoil_pitch + deg_to_rad(rec * (0.55 if is_ads else 0.95)), 0.0, deg_to_rad(14.0))
	player.apply_weapon_kick(clampf(rec * 0.055, 0.05, 0.35))
	crosshair_spread = clampf(crosshair_spread + rec * 5.0, 0.0, 48.0)
	if rec >= 3.5:
		ShooterVFX.add_screen_shake(rec * 0.06)

	var spread: float = spec["ads_spread"] if is_ads else spec["spread"]
	var proj_type: int = spec["projectile"]

	if proj_type in [
		WeaponDB.ProjectileType.ROCKET,
		WeaponDB.ProjectileType.GRENADE_SHELL,
		WeaponDB.ProjectileType.PLASMA_BOLT,
		WeaponDB.ProjectileType.FLAME,
		WeaponDB.ProjectileType.MICRO_ROCKET,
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

		var salvo_count: int = spec.get("pellets", 1)
		for _s in range(salvo_count):
			var shot_dir := _apply_spread(base_dir, spread)
			if kind == ShooterProjectile.Kind.GRENADE_SHELL:
				shot_dir = (shot_dir + Vector3.UP * 0.14).normalized()
			Game.spawn_projectile_rpc.rpc(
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
		# Hitscan (AR, Shotgun, SMG, Minigun, Sniper), Piercing Railgun, or Chain-Lightning Tesla Cannon!
		var pellets: int = spec["pellets"]
		var hit_points: Array = []
		var hit_normals: Array = []
		var space := get_world_3d().direct_space_state
		var max_range: float = spec["range"]
		var headshot_mult: float = spec.get("headshot_mult", 1.5)

		for _p in range(pellets):
			var shot_dir := _apply_spread(base_dir, spread)
			var ray_origin := camera.global_position
			var ray_dir := (aim_point - ray_origin).normalized()
			ray_dir = _apply_spread(ray_dir, spread)
			var q := PhysicsRayQueryParameters3D.create(ray_origin, ray_origin + ray_dir * max_range)
			q.collision_mask = 1 | 2 | 8
			q.exclude = [player.get_rid()]
			var res := space.intersect_ray(q)

			if not res.is_empty():
				var hp: Vector3 = res["position"]
				var hn: Vector3 = res["normal"]
				var col = res["collider"]
				hit_points.append(hp)
				hit_normals.append(hn)

				if col is Player and not col.dead and not col.spawning:
					var is_headshot: bool = hp.y > col.global_position.y + 0.42
					var dmg: float = spec["damage"] * (headshot_mult if is_headshot else 1.0)
					col.hurt(dmg, player.peer_id, spec["name"], is_headshot)
					var kb: Vector3 = (shot_dir + Vector3.UP * 0.25).normalized() * float(spec["knockback"])
					Game.apply_knockback_rpc.rpc(col.peer_id, kb)
				elif col is ExplosiveBarrel:
					col.take_damage(spec["damage"], player.peer_id)
				elif col is Vehicle and not col.destroyed:
					Game.damage_vehicle.rpc(col.vehicle_id, spec["damage"], player.peer_id, spec["name"])

				if proj_type == WeaponDB.ProjectileType.RAIL_BEAM:
					Game.apply_explosion_damage(hp, spec["blast_radius"], spec["damage"] * 0.6, spec["knockback"], player.peer_id, spec["name"])
				elif proj_type == WeaponDB.ProjectileType.LIGHTNING_ARC and (col is Player or col is ExplosiveBarrel or col is Vehicle):
					var chain_pts := Game.apply_chain_lightning(hp, col, player.peer_id, spec["damage"] * 0.65, spec.get("chain_count", 2), spec.get("chain_radius", 18.0), spec["knockback"] * 0.7, spec["name"])
					for cp in chain_pts:
						hit_points.append(cp)
						hit_normals.append(Vector3.UP)
			else:
				hit_points.append(muzzle_pos + shot_dir * max_range)
				hit_normals.append(-shot_dir)

		Game.broadcast_shot.rpc(player.peer_id, wid, muzzle_pos, hit_points, hit_normals)

	# Auto-reload when magazine hits 0
	if state["mag"] <= 0 and state["reserve"] > 0:
		player.start_reload()

func _try_throw_grenade() -> void:
	if grenade_cooldown > 0.0 or player.dead or player.spawning:
		return
	var gid := player.active_grenade
	var count: int = player.grenades.get(gid, 0)
	if count <= 0:
		# Try switching to any grenade type we still have!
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

	Game.spawn_projectile_rpc.rpc(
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
		var sens := mouse_sensitivity * (0.6 if Input.is_action_pressed(&"ads") else 1.0)
		player.rotation.y -= event.relative.x * sens
		pitch = clampf(pitch - event.relative.y * sens, look_up_max, look_down_max)

	if event.is_action_pressed(&"ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED

	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return

	if event.is_action_pressed(&"enter_vehicle") and not player.dead and not player.spawning:
		if player.in_vehicle and player.current_vehicle != null and is_instance_valid(player.current_vehicle):
			Game.request_exit_vehicle.rpc(player.current_vehicle.vehicle_id, player.peer_id)
		elif nearby_vehicle != null and is_instance_valid(nearby_vehicle) and not nearby_vehicle.destroyed and not nearby_vehicle.is_occupied():
			Game.request_enter_vehicle.rpc(nearby_vehicle.vehicle_id, player.peer_id)
		return

	if event.is_action_pressed(&"toggle_camera"):
		is_first_person = not is_first_person
		return

	if player.in_vehicle:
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

func _on_player_died(dead_id: int, killer_id: int, _weapon_name: String) -> void:
	if killer_id == player.peer_id and dead_id != player.peer_id:
		# Reward aggressive chaotic kills with a small heal + extra grenade!
		player.health = minf(player.health + 25.0, Game.max_health)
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
