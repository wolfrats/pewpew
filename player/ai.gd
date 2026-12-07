extends Node3D

const DETECT_RANGE: float = 210.0
const FIRE_RANGE: float = 165.0

@onready var player: Player = $".."
var input_dir: Vector2 = Vector2.ZERO
var strafe_sign: float = 1.0
var target_id: int = 0
var fire_timer: float = 0.0
var grenade_timer: float = 4.0
var jump_timer: float = 1.5
var burst_remaining: int = 0
var burst_pause: float = 0.0

const BOT_WEAPON_POOL: Array[int] = [
	WeaponDB.WeaponId.ASSAULT_RIFLE,
	WeaponDB.WeaponId.SHOTGUN,
	WeaponDB.WeaponId.SMG,
	WeaponDB.WeaponId.ROCKET_LAUNCHER,
	WeaponDB.WeaponId.GRENADE_LAUNCHER,
	WeaponDB.WeaponId.MINIGUN,
	WeaponDB.WeaponId.RAILGUN,
	WeaponDB.WeaponId.SNIPER,
	WeaponDB.WeaponId.PLASMA_RIFLE,
	WeaponDB.WeaponId.FLAMETHROWER,
	WeaponDB.WeaponId.TESLA_CANNON,
	WeaponDB.WeaponId.QUAD_ROCKET,
	WeaponDB.WeaponId.HAND_CANNON,
	WeaponDB.WeaponId.DOUBLE_BARREL,
	WeaponDB.WeaponId.BURST_RIFLE,
	WeaponDB.WeaponId.SAWBLADE_LAUNCHER,
	WeaponDB.WeaponId.GRAVITY_CANNON,
	WeaponDB.WeaponId.BFG_CANNON,
]

static func pick_random_weapon_id() -> int:
	return BOT_WEAPON_POOL.pick_random()

func _ready() -> void:
	if player.owned_weapons.has(player.equipped_weapon):
		var spec := WeaponDB.get_weapon(player.equipped_weapon)
		player.owned_weapons[player.equipped_weapon] = {"mag": spec["mag_size"], "reserve": 9999}
	else:
		_assign_random_weapon()
	strafe_sign = -1.0 if randf() < 0.5 else 1.0
	grenade_timer = randf_range(3.5, 9.0)
	jump_timer = randf_range(1.0, 3.0)
	Game.player_died.connect(_on_player_died)

func _assign_random_weapon() -> void:
	var wid: int = pick_random_weapon_id()
	player.equipped_weapon = wid
	var spec := WeaponDB.get_weapon(wid)
	player.owned_weapons[wid] = {"mag": spec["mag_size"], "reserve": 9999}
	Game.server_notify_bot_weapon(player.peer_id, wid)

func _get_ideal_distance(wid: int) -> float:
	match wid:
		WeaponDB.WeaponId.FLAMETHROWER, WeaponDB.WeaponId.DOUBLE_BARREL:
			return 11.0
		WeaponDB.WeaponId.SHOTGUN:
			return 14.0
		WeaponDB.WeaponId.TESLA_CANNON, WeaponDB.WeaponId.SAWBLADE_LAUNCHER:
			return 22.0
		WeaponDB.WeaponId.HAND_CANNON:
			return 26.0
		WeaponDB.WeaponId.BURST_RIFLE, WeaponDB.WeaponId.GRAVITY_CANNON, WeaponDB.WeaponId.BFG_CANNON:
			return 38.0
		WeaponDB.WeaponId.SNIPER, WeaponDB.WeaponId.RAILGUN:
			return 54.0
		_:
			return 32.0

func _physics_process(delta: float) -> void:
	if not is_instance_valid(player):
		return

	if player.in_vehicle and player.current_vehicle != null and is_instance_valid(player.current_vehicle):
		_process_vehicle_ai(delta)
		return

	var do_jump := false
	jump_timer -= delta
	if jump_timer <= 0.0:
		jump_timer = randf_range(1.4, 4.2)
		if randf() < 0.45 and not player.spawning and not player.dead:
			do_jump = true
	if not player.spawning and not player.dead and player.is_on_wall() and player.is_on_floor():
		do_jump = true

	player.handle_movement(delta, do_jump, input_dir, false)

	if player.spawning or player.dead:
		target_id = 0
		return

	if fire_timer > 0.0:
		fire_timer -= delta
	if burst_pause > 0.0:
		burst_pause -= delta
	if grenade_timer > 0.0:
		grenade_timer -= delta

	var enemy := Game.get_player(target_id) if target_id != 0 else null
	if enemy == null or not is_instance_valid(enemy) or enemy.dead or enemy.spawning or Game.is_friendly(player.peer_id, enemy.peer_id):
		target_id = 0
		enemy = null

	if enemy != null:
		var to_enemy := enemy.global_position - player.global_position
		var dist := to_enemy.length()
		if dist > DETECT_RANGE * 1.25:
			target_id = 0
			return

		var flat_dir := Vector3(to_enemy.x, 0.0, to_enemy.z)
		if flat_dir.length_squared() > 0.01:
			var desired_yaw := atan2(-flat_dir.x, -flat_dir.z)
			player.rotation.y = lerp_angle(player.rotation.y, desired_yaw, minf(delta * 8.0, 1.0))

		var horiz := maxf(Vector2(to_enemy.x, to_enemy.z).length(), 0.1)
		player.sync_pitch = clampf(atan2(to_enemy.y, horiz), deg_to_rad(-55.0), deg_to_rad(55.0))

		var ideal_dist := _get_ideal_distance(player.equipped_weapon)
		var forward_push := 0.0
		if dist > ideal_dist + 8.0:
			forward_push = -1.0
		elif dist < ideal_dist - 6.0:
			forward_push = 0.85
		input_dir = Vector2(strafe_sign * 0.85, forward_push).normalized()

		var max_fire_dist := 34.0 if player.equipped_weapon == WeaponDB.WeaponId.FLAMETHROWER else FIRE_RANGE
		var wants_fire := dist <= max_fire_dist and fire_timer <= 0.0 and burst_pause <= 0.0
		var wants_grenade := grenade_timer <= 0.0 and dist > 10.0 and dist < 55.0
		if (wants_fire or wants_grenade) and _has_line_of_sight(enemy):
			if wants_grenade:
				_throw_bot_grenade(enemy)
				grenade_timer = randf_range(5.5, 11.0)
			if wants_fire:
				_fire_bot_weapon(enemy)

func _has_line_of_sight(enemy: Player) -> bool:
	var space := get_world_3d().direct_space_state
	var from_p := player.global_position + Vector3.UP * 0.7
	var to_p := enemy.global_position + Vector3.UP * 0.6
	var q := PhysicsRayQueryParameters3D.create(from_p, to_p)
	q.collision_mask = 1 | 2
	var ex: Array[RID] = [player.get_rid()]
	if player.in_vehicle and player.current_vehicle != null and is_instance_valid(player.current_vehicle):
		ex.append(player.current_vehicle.get_rid())
	q.exclude = ex
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return true
	if hit["collider"] == enemy:
		return true
	if enemy.in_vehicle and hit["collider"] == enemy.current_vehicle:
		return true
	return false

func _count_ai_drivers() -> int:
	var count := 0
	for node in get_tree().get_nodes_in_group("vehicles"):
		if node is Vehicle and not node.destroyed and node.driver_id < 0:
			count += 1
	return count

func _try_board_nearby_vehicle() -> void:
	if player.dead or player.spawning or player.in_vehicle:
		return
	var max_ai_drivers := 4 if Game.active_map_id == "iron_corridor" else 2
	if _count_ai_drivers() >= max_ai_drivers:
		return
	var open_ground_map := Game.active_map_id == "citadel_valley" or Game.active_map_id == "sunspire_canyon" or Game.active_map_id == "iron_corridor"
	var best: Vehicle = null
	var best_d2 := 16.0 * 16.0
	for node in get_tree().get_nodes_in_group("vehicles"):
		if not (node is Vehicle):
			continue
		var v: Vehicle = node
		if v.destroyed or v.is_occupied():
			continue
		if not open_ground_map and v.vehicle_type != VehicleDB.VehicleType.VTOL:
			continue
		var d2 := player.global_position.distance_squared_to(v.global_position)
		if d2 < best_d2:
			best_d2 = d2
			best = v
	if best != null:
		Game.request_enter_vehicle_local(best.vehicle_id, player.peer_id)

func _has_ground_ahead(v: Vehicle) -> bool:
	if v.vehicle_type == VehicleDB.VehicleType.VTOL:
		return true
	var space := get_world_3d().direct_space_state
	var probe_origin := v.global_position - v.global_transform.basis.z * 8.5 + Vector3.UP * 3.0
	var q := PhysicsRayQueryParameters3D.create(probe_origin, probe_origin - Vector3.UP * 14.0)
	q.collision_mask = 1
	q.exclude = [v.get_rid()]
	return not space.intersect_ray(q).is_empty()

func _process_vehicle_ai(delta: float) -> void:
	var v: Vehicle = player.current_vehicle
	if player.dead or v.destroyed:
		return
	if v.hp < v.max_hp * 0.22:
		Game.request_exit_vehicle_local(v.vehicle_id, player.peer_id)
		return

	var enemy := Game.get_player(target_id) if target_id != 0 else null
	if enemy == null or not is_instance_valid(enemy) or enemy.dead or enemy.spawning or Game.is_friendly(player.peer_id, enemy.peer_id):
		target_id = 0
		enemy = null

	var steer_target := Game.arena_center
	var in_br_storm := false
	if Game.storm_zone != null and is_instance_valid(Game.storm_zone) and Game.storm_zone.active:
		var sd := Vector2(v.global_position.x - Game.storm_zone.current_center.x, v.global_position.z - Game.storm_zone.current_center.z).length()
		if sd > maxf(Game.storm_zone.current_radius * 0.85, 6.0):
			steer_target = Game.storm_zone.next_center
			in_br_storm = true
	if enemy != null and not in_br_storm:
		steer_target = enemy.global_position
		var aim_pos := enemy.global_position + Vector3(randf_range(-0.8, 0.8), 0.6, randf_range(-0.8, 0.8))
		v.input_aim_point = aim_pos
		v.has_aim_point = true
		var dist := v.global_position.distance_to(enemy.global_position)
		if dist <= FIRE_RANGE * 1.1 and _has_line_of_sight(enemy):
			v.try_fire_primary(aim_pos, player.peer_id, true)
			if v.has_secondary_weapon() and dist < 85.0:
				v.try_fire_secondary(aim_pos, player.peer_id, true)
	else:
		v.has_aim_point = false
		if not Game.map_ai_waypoints.is_empty():
			var wp_idx := posmod(absi(player.peer_id) + int(Time.get_ticks_msec() / 5000), Game.map_ai_waypoints.size())
			steer_target = Game.map_ai_waypoints[wp_idx]

	var to_target := steer_target - v.global_position
	var flat_to := Vector3(to_target.x, 0.0, to_target.z)
	var desired_yaw := atan2(-flat_to.x, -flat_to.z) if flat_to.length_squared() > 1.0 else v.rotation.y
	var yaw_diff := wrapf(desired_yaw - v.rotation.y, -PI, PI)

	if v.vehicle_type == VehicleDB.VehicleType.VTOL:
		v.input_camera_yaw = desired_yaw
		var dist_xz := flat_to.length()
		v.input_throttle = 0.85 if dist_xz > 36.0 else (-0.35 if dist_xz < 18.0 else 0.15)
		v.input_steer = strafe_sign * 0.65
		var target_alt := Game.get_terrain_height(v.global_position) + 22.0
		if enemy != null:
			target_alt = maxf(target_alt, enemy.global_position.y + 12.0)
		v.input_space = v.global_position.y < target_alt - 2.0
		v.input_descend = v.global_position.y > target_alt + 4.0
		v.input_boost = dist_xz > 65.0 and v.boost > 35.0
	else:
		var safe_ahead := _has_ground_ahead(v)
		if not safe_ahead:
			v.input_throttle = -0.8
			v.input_steer = strafe_sign
			v.input_boost = false
		else:
			v.input_steer = clampf(-yaw_diff * 1.4, -1.0, 1.0)
			var dist_xz := flat_to.length()
			var ideal := 28.0 if v.vehicle_type == VehicleDB.VehicleType.TANK else 16.0
			v.input_throttle = 0.9 if dist_xz > ideal else 0.35
			v.input_boost = dist_xz > 55.0 and absf(yaw_diff) < 0.4 and v.boost > 40.0
		v.input_space = false
		v.input_descend = false
	player.rotation.y = lerp_angle(player.rotation.y, desired_yaw, minf(delta * 5.0, 1.0))

func _fire_bot_weapon(enemy: Player) -> void:
	var wid := player.equipped_weapon
	var spec := WeaponDB.get_weapon(wid)
	var muzzle := player.get_muzzle_global_position()
	var aim_pos := enemy.global_position + Vector3(randf_range(-0.9, 0.9), randf_range(0.1, 0.9), randf_range(-0.9, 0.9))
	var base_dir := (aim_pos - muzzle).normalized()

	var bot_rate: float = maxf(spec["fire_rate"] * 1.45, 0.11)
	fire_timer = bot_rate
	if spec["auto"] and spec["fire_rate"] < 0.2:
		burst_remaining -= 1
		if burst_remaining <= 0:
			burst_remaining = randi_range(4, 10)
			burst_pause = randf_range(0.45, 1.05)

	player.apply_weapon_kick(0.12)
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

		var pellets: int = spec.get("pellets", 1)
		var spread: float = maxf(spec["spread"] * 1.35, 0.03)
		for _p in range(pellets):
			var shot_dir := (base_dir + Vector3(randf_range(-spread, spread), randf_range(-spread * 0.7, spread), randf_range(-spread, spread))).normalized()
			if kind == ShooterProjectile.Kind.GRENADE_SHELL:
				shot_dir = (shot_dir + Vector3.UP * 0.22).normalized()
			Game.server_spawn_projectile(
				player.peer_id,
				kind,
				muzzle + shot_dir * 0.7,
				shot_dir,
				spec["projectile_speed"] * 0.88,
				spec["damage"] * 0.55,
				spec["blast_radius"],
				spec["knockback"],
				spec["name"]
			)
	else:
		var pellets: int = spec["pellets"]
		var spread: float = maxf(spec["spread"] * 1.65, 0.045)
		var shot_dirs := PackedVector3Array()
		for _i in range(pellets):
			var shot_dir := (base_dir + Vector3(randf_range(-spread, spread), randf_range(-spread, spread), randf_range(-spread, spread))).normalized()
			shot_dirs.append(shot_dir)
		Game.server_execute_hitscan(player.peer_id, wid, muzzle, muzzle, shot_dirs, 0.52, false, 0.0, true)

func _throw_bot_grenade(enemy: Player) -> void:
	var gid: int = [
		WeaponDB.GrenadeId.FRAG,
		WeaponDB.GrenadeId.CLUSTER,
		WeaponDB.GrenadeId.STICKY,
		WeaponDB.GrenadeId.IMPULSE,
		WeaponDB.GrenadeId.VORTEX,
		WeaponDB.GrenadeId.INCENDIARY,
	].pick_random()
	var gspec := WeaponDB.get_grenade(gid)
	var origin := player.global_position + Vector3.UP * 1.1
	var to_enemy := (enemy.global_position - origin).normalized()
	var throw_dir := (to_enemy + Vector3.UP * 0.36).normalized()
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

	Game.server_spawn_projectile(
		player.peer_id,
		kind,
		origin + throw_dir * 0.8,
		throw_dir,
		gspec["speed"] * 0.9,
		gspec["damage"] * 0.6,
		gspec["blast_radius"],
		gspec["knockback"],
		gspec["name"]
	)

func _on_timer_timeout() -> void:
	if not is_instance_valid(player) or player.dead:
		return

	if randf() < 0.45:
		strafe_sign = -strafe_sign

	if not player.in_vehicle and randf() < 0.25:
		_try_board_nearby_vehicle()

	# Battle Royale Storm avoidance: prioritize moving into the safe zone!
	if Game.storm_zone != null and is_instance_valid(Game.storm_zone) and Game.storm_zone.active:
		var s_off := Vector2(player.global_position.x - float(Game.storm_zone.current_center.x), player.global_position.z - float(Game.storm_zone.current_center.z))
		var safe_r: float = maxf(float(Game.storm_zone.current_radius) * 0.84, 5.0)
		if s_off.length() > safe_r:
			var next_c: Vector3 = Game.storm_zone.next_center
			var to_safe := next_c - player.global_position
			to_safe.y = 0.0
			if to_safe.length_squared() > 1.0:
				player.rotation.y = atan2(-to_safe.x, -to_safe.z)
			input_dir = Vector2(0.0, -1.0)
			target_id = 0
			return

	if Game.active_map_id == "iron_corridor":
		if absf(player.global_position.x) > 54.0 or absf(player.global_position.z) > 252.0:
			var back := (Game.arena_center - player.global_position).normalized()
			player.rotation.y = atan2(-back.x, -back.z)
			input_dir = Vector2(0.0, -1.0)
			target_id = 0
			return
	else:
		var offset_from_arena := Vector2(player.global_position.x - Game.arena_center.x, player.global_position.z - Game.arena_center.z)
		if offset_from_arena.length_squared() > (Game.arena_radius * 1.25) * (Game.arena_radius * 1.25):
			var back := (Game.arena_center - player.global_position).normalized()
			var desired_yaw := atan2(-back.x, -back.z)
			player.rotation.y = desired_yaw
			input_dir = Vector2(0.0, -1.0)
			target_id = 0
			return

	if target_id == 0 or randf() < 0.25:
		var best: Player = null
		var best_dist_sq := DETECT_RANGE * DETECT_RANGE
		for node in Game.players.get_children():
			if not (node is Player):
				continue
			var cand: Player = node
			if cand == player or cand.dead or cand.spawning or Game.is_friendly(player.peer_id, cand.peer_id):
				continue
			var d_sq := player.global_position.distance_squared_to(cand.global_position)
			if d_sq < best_dist_sq:
				best_dist_sq = d_sq
				best = cand
		if best != null:
			target_id = best.peer_id
		elif not Game.map_ai_waypoints.is_empty() and randf() < (0.9 if Game.active_map_id == "iron_corridor" else 0.65):
			var wp: Vector3 = _pick_patrol_waypoint()
			var to_wp := Vector3(wp.x - player.global_position.x, 0.0, wp.z - player.global_position.z)
			if to_wp.length_squared() > 64.0:
				player.rotation.y = atan2(-to_wp.x, -to_wp.z)
			else:
				player.rotation.y += randf_range(-1.4, 1.4)
			input_dir = Vector2(randf_range(-0.25, 0.25), -1.0).normalized()
		else:
			player.rotation.y += randf_range(-1.4, 1.4)
			input_dir = Vector2(randf_range(-0.4, 0.4), -1.0).normalized()

func _pick_patrol_waypoint() -> Vector3:
	if Game.active_map_id == "iron_corridor" and Game.is_team_mode():
		# Push forward toward the Central Reactor Bridge & enemy half!
		var forward_wps: Array[Vector3] = []
		for pt in Game.map_ai_waypoints:
			if player.team_id == Game.Team.RED and pt.z >= player.global_position.z - 20.0:
				forward_wps.append(pt)
			elif player.team_id == Game.Team.BLUE and pt.z <= player.global_position.z + 20.0:
				forward_wps.append(pt)
		if not forward_wps.is_empty():
			return forward_wps.pick_random()
	return Game.map_ai_waypoints.pick_random()

func hurt(from_id: int = 0) -> void:
	if from_id != 0 and from_id != player.peer_id and not Game.is_friendly(player.peer_id, from_id):
		target_id = from_id
	elif player.last_hit != 0 and player.last_hit != player.peer_id and not Game.is_friendly(player.peer_id, player.last_hit):
		target_id = player.last_hit

func _on_player_died(dead_id: int, _killer_id: int, _weapon_name: String) -> void:
	if dead_id == player.peer_id:
		target_id = 0
		_assign_random_weapon()
	elif dead_id == target_id:
		target_id = 0
