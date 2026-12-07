class_name Vehicle
extends CharacterBody3D

const SYNC_INTERVAL: float = 0.05 # 20 Hz compact driver -> server upload

var vehicle_id: int = 0
var vehicle_type: int = VehicleDB.VehicleType.BUGGY
var spec: Dictionary = {}

var spawn_pos: Vector3 = Vector3.ZERO
var spawn_yaw: float = 0.0

var hp: float = 260.0
var max_hp: float = 260.0
var boost: float = 100.0
var max_boost: float = 100.0
var driver_id: int = 0
var destroyed: bool = false
var is_boosting: bool = false
var respawn_timer: float = 0.0

var primary_cooldown: float = 0.0
var secondary_cooldown: float = 0.0
var hop_cooldown: float = 0.0
var _muzzle_toggle: bool = false

# Driver input state (set by PlayerController or AI each frame)
var input_throttle: float = 0.0
var input_steer: float = 0.0
var input_boost: bool = false
var input_space: bool = false
var input_descend: bool = false
var input_camera_yaw: float = 0.0
var input_aim_point: Vector3 = Vector3.ZERO
var has_aim_point: bool = false

# Internal physics & VFX state
var _knockback_vel: Vector3 = Vector3.ZERO
var _visual_root: Node3D = null
var _turret_yaw: Node3D = null
var _turret_pitch: Node3D = null
var _muzzle_primary: Marker3D = null
var _muzzle_secondary: Marker3D = null
var _wheels: Array[Node3D] = []
var _steer_pivots: Array[Node3D] = []
var _rotors: Array[Node3D] = []
var _boost_flames: Array[MeshInstance3D] = []
var _col_shape: CollisionShape3D = null
var _ram_area: Area3D = null
var _prompt_label: Label3D = null
var _engine_audio: AudioStreamPlayer3D = null

var _ram_cooldowns: Dictionary = {}
var _damage_smoke_timer: float = 0.0
var _boost_sfx_cooldown: float = 0.0
var _sync_timer: float = 0.0
var _upload_seq: int = 0
var _visual_pitch: float = 0.0
var _visual_roll: float = 0.0
var _hover_bob: float = 0.0
var _barrel_kick: float = 0.0
var _turret_pitch_base_z: float = 0.0

# Smooth remote snapshot interpolation buffer
var _net_interp: NetInterpBuffer = NetInterpBuffer.new()

func setup(p_id: int, p_type: int, p_spawn_pos: Vector3, p_spawn_yaw: float = 0.0) -> void:
	vehicle_id = p_id
	vehicle_type = p_type
	spec = VehicleDB.get_spec(vehicle_type)
	spawn_pos = p_spawn_pos
	spawn_yaw = p_spawn_yaw
	name = "Vehicle_%d" % vehicle_id
	max_hp = float(spec["max_hp"])
	hp = max_hp
	max_boost = float(spec["max_boost"])
	boost = max_boost

func _ready() -> void:
	if spec.is_empty():
		spec = VehicleDB.get_spec(vehicle_type)
		max_hp = float(spec["max_hp"])
		hp = max_hp
		max_boost = float(spec["max_boost"])
		boost = max_boost

	add_to_group("vehicles")
	collision_layer = 25 # Layer 1 (solid) + Layer 4 (bit 8, destructible) + Layer 5 (bit 16, vehicle)
	collision_mask = 25
	floor_max_angle = deg_to_rad(52.0)
	floor_snap_length = 0.65 if _is_ground_mode() else 0.0

	var body_size: Vector3 = spec["body_size"]
	var box := BoxShape3D.new()
	box.size = body_size
	_col_shape = CollisionShape3D.new()
	_col_shape.shape = box
	_col_shape.position = Vector3(0.0, body_size.y * 0.5 + 0.12, 0.0)
	add_child(_col_shape)

	_ram_area = Area3D.new()
	_ram_area.name = "RamArea"
	_ram_area.collision_layer = 0
	_ram_area.collision_mask = 2 | 8
	_ram_area.monitoring = true
	_ram_area.monitorable = false
	var ram_box := BoxShape3D.new()
	ram_box.size = body_size + Vector3(0.5, 0.4, 0.65)
	var ram_col := CollisionShape3D.new()
	ram_col.shape = ram_box
	ram_col.position = Vector3(0.0, body_size.y * 0.5 + 0.15, 0.0)
	_ram_area.add_child(ram_col)
	add_child(_ram_area)

	global_position = spawn_pos
	rotation = Vector3(0.0, spawn_yaw, 0.0)
	_net_interp.reset_to(spawn_pos, spawn_yaw)
	_hover_bob = randf_range(0.0, TAU)

	if DisplayServer.get_name() != "headless":
		var built := VehicleModelBuilder.build_vehicle_model(vehicle_type)
		_visual_root = built["root"]
		_turret_yaw = built["turret_yaw"]
		_turret_pitch = built["turret_pitch"]
		_muzzle_primary = built["muzzle_primary"]
		_muzzle_secondary = built["muzzle_secondary"]
		_wheels.assign(built["wheels"])
		_steer_pivots.assign(built["steer_pivots"])
		_rotors.assign(built["rotors"])
		_boost_flames.assign(built["boost_flames"])
		if _turret_pitch != null:
			_turret_pitch_base_z = _turret_pitch.position.z
		add_child(_visual_root)

		_prompt_label = Label3D.new()
		_prompt_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_prompt_label.font_size = 54
		_prompt_label.outline_size = 10
		_prompt_label.modulate = spec["accent"].lerp(Color.WHITE, 0.45)
		_prompt_label.position = Vector3(0.0, body_size.y + 1.45, 0.0)
		_prompt_label.text = "[%s] %s" % [Game.vehicle_key, spec["name"]]
		_prompt_label.visible = false
		add_child(_prompt_label)

		_setup_engine_audio()
	else:
		_turret_yaw = Node3D.new()
		_turret_yaw.position = Vector3(0.0, body_size.y, 0.0)
		add_child(_turret_yaw)
		_turret_pitch = Node3D.new()
		_turret_yaw.add_child(_turret_pitch)
		_muzzle_primary = Marker3D.new()
		_muzzle_primary.position = Vector3(0.0, 0.2, -body_size.z * 0.6)
		_turret_pitch.add_child(_muzzle_primary)
		_muzzle_secondary = Marker3D.new()
		_muzzle_secondary.position = Vector3(0.0, 0.2, -body_size.z * 0.6)
		_turret_pitch.add_child(_muzzle_secondary)

func _setup_engine_audio() -> void:
	var stream := SoundFX.get_stream(spec.get("engine_sound", "engine_hum"))
	if stream == null:
		return
	_engine_audio = AudioStreamPlayer3D.new()
	_engine_audio.stream = stream
	_engine_audio.volume_db = -14.0
	_engine_audio.max_distance = 120.0
	_engine_audio.unit_size = 14.0
	add_child(_engine_audio)

func _is_ground_mode() -> bool:
	var mode: String = spec.get("movement_mode", "wheeled")
	return mode == "wheeled" or mode == "tank"

func get_turret_yaw() -> float:
	return _turret_yaw.rotation.y if _turret_yaw != null else 0.0

func get_turret_pitch() -> float:
	return _turret_pitch.rotation.x if _turret_pitch != null else 0.0

func get_driver() -> Player:
	if driver_id == 0:
		return null
	return Game.get_player(driver_id)

func is_occupied() -> bool:
	return driver_id != 0

func can_local_simulate() -> bool:
	if destroyed:
		return Game.is_match_authority()
	if driver_id != 0:
		var drv := get_driver()
		if drv != null and is_instance_valid(drv):
			return drv.can_local_simulate()
	return Game.is_match_authority()

func set_prompt_visible(show: bool) -> void:
	if _prompt_label != null and is_instance_valid(_prompt_label):
		_prompt_label.visible = show and not destroyed and driver_id == 0
		if _prompt_label.visible:
			_prompt_label.text = "[%s] Enter %s  (%d HP)" % [Game.vehicle_key, spec["name"], int(ceil(hp))]

func get_seat_global_position() -> Vector3:
	var seat_off: Vector3 = spec.get("seat_offset", Vector3(0.0, 1.1, 0.0))
	if _visual_root != null and is_instance_valid(_visual_root):
		return _visual_root.to_global(seat_off)
	return to_global(seat_off)

func get_safe_exit_position() -> Vector3:
	var body_size: Vector3 = spec["body_size"]
	var half_w: float = body_size.x * 0.5 + 1.45
	var half_l: float = body_size.z * 0.5 + 1.65
	var right := global_transform.basis.x.normalized()
	var back := global_transform.basis.z.normalized()
	var center := global_position + Vector3.UP * (body_size.y * 0.55)

	var candidates: Array[Vector3] = [
		center - right * half_w,
		center + right * half_w,
		center + back * half_l,
		center - back * half_l,
		global_position + Vector3.UP * (body_size.y + 1.6),
	]

	var space := get_world_3d().direct_space_state
	for cand in candidates:
		var q := PhysicsRayQueryParameters3D.create(center, cand)
		q.collision_mask = 1
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return cand + Vector3.UP * 0.35
	return global_position + Vector3.UP * (body_size.y + 1.8)

func clear_inputs() -> void:
	input_throttle = 0.0
	input_steer = 0.0
	input_boost = false
	input_space = false
	input_descend = false
	has_aim_point = false
	is_boosting = false

func set_driver(pid: int) -> void:
	driver_id = pid
	if pid == 0:
		clear_inputs()
		if _engine_audio != null and _engine_audio.playing:
			_engine_audio.stop()
	else:
		if _prompt_label != null:
			_prompt_label.visible = false
		if _engine_audio != null and not _engine_audio.playing:
			_engine_audio.play()

func add_impulse(impulse: Vector3) -> void:
	var mass_scale := 0.45 if vehicle_type == VehicleDB.VehicleType.TANK else (1.05 if vehicle_type == VehicleDB.VehicleType.HOVERBIKE else 0.78)
	_knockback_vel += impulse * mass_scale
	velocity.y = maxf(velocity.y, 0.0) + impulse.y * 0.55 * mass_scale

func launch(launch_vel: Vector3) -> void:
	var scale_mult := 0.75 if vehicle_type == VehicleDB.VehicleType.TANK else 1.05
	velocity.y = maxf(velocity.y, launch_vel.y * scale_mult)
	velocity.x = launch_vel.x * scale_mult
	velocity.z = launch_vel.z * scale_mult
	_knockback_vel.x = launch_vel.x * 0.5
	_knockback_vel.z = launch_vel.z * 0.5

func push_net_snapshot(seq: int, server_time: float, pos: Vector3, vel: Vector3, yaw: float, tyaw: float, tpitch: float, boosting: bool) -> void:
	if can_local_simulate():
		return
	is_boosting = boosting
	_net_interp.push_snapshot(seq, server_time, pos, vel, yaw, 0.0, tyaw, tpitch)

func apply_driver_upload(pos: Vector3, yaw: float, vel: Vector3, tyaw: float, tpitch: float, boosting: bool) -> void:
	global_position = pos
	rotation.y = yaw
	velocity = vel
	is_boosting = boosting
	if _turret_yaw != null:
		_turret_yaw.rotation.y = tyaw
	if _turret_pitch != null:
		_turret_pitch.rotation.x = tpitch

func apply_welcome_state(vdata: Dictionary) -> void:
	var pos: Vector3 = vdata.get("pos", spawn_pos)
	var yaw: float = float(vdata.get("yaw", spawn_yaw))
	var tyaw: float = float(vdata.get("tyaw", 0.0))
	var tpitch: float = float(vdata.get("tpitch", 0.0))
	global_position = pos
	rotation.y = yaw
	velocity = vdata.get("vel", Vector3.ZERO)
	hp = float(vdata.get("hp", max_hp))
	if _turret_yaw != null:
		_turret_yaw.rotation.y = tyaw
	if _turret_pitch != null:
		_turret_pitch.rotation.x = tpitch
	_net_interp.reset_to(pos, yaw, 0.0, tyaw, tpitch)

	var is_dest := bool(vdata.get("destroyed", false))
	destroyed = is_dest
	if _visual_root != null:
		_visual_root.visible = not is_dest
	if _col_shape != null:
		_col_shape.set_deferred("disabled", is_dest)
	if _ram_area != null:
		_ram_area.set_deferred("monitoring", not is_dest)

func apply_authoritative_damage(new_hp: float, from_id: int, _weapon_name: String = "") -> void:
	if destroyed:
		return
	hp = clampf(new_hp, 0.0, max_hp)
	if DisplayServer.get_name() != "headless":
		ShooterVFX.spawn_impact_sparks(get_parent(), global_position + Vector3.UP * 1.1, Vector3.UP, Color(1.0, 0.72, 0.2), 5)
	if hp <= 0.0:
		destroy_vehicle(from_id)

func destroy_vehicle(killer_id: int) -> void:
	if destroyed:
		return
	destroyed = true
	respawn_timer = float(spec.get("respawn_time", 22.0))
	is_boosting = false
	velocity = Vector3.ZERO
	_knockback_vel = Vector3.ZERO

	var blast_pos := global_position + Vector3.UP * 1.2
	var prev_driver_id := driver_id

	if prev_driver_id != 0:
		var drv := get_driver()
		set_driver(0)
		if drv != null and is_instance_valid(drv):
			drv.detach_from_vehicle(blast_pos + Vector3.UP * 1.2, Vector3(randf_range(-6.0, 6.0), 14.0, randf_range(-6.0, 6.0)))
			if Game.is_match_authority() and not drv.dead:
				var credit_id := killer_id if killer_id != 0 else prev_driver_id
				Game.server_damage_player(prev_driver_id, 78.0, credit_id, spec["name"] + " Explosion", true)

	if DisplayServer.get_name() != "headless":
		ShooterVFX.spawn_explosion(get_parent(), blast_pos, float(spec["explosion_radius"]), spec["accent"])
		SoundFX.play_3d(get_parent(), "explosion", blast_pos, 3.0, 0.12, 260.0)
		if _visual_root != null:
			_visual_root.visible = false
		if _prompt_label != null:
			_prompt_label.visible = false
		if _engine_audio != null and _engine_audio.playing:
			_engine_audio.stop()

	if _col_shape != null:
		_col_shape.set_deferred("disabled", true)
	if _ram_area != null:
		_ram_area.set_deferred("monitoring", false)

	if Game.is_match_authority():
		Game.apply_explosion_damage(
			blast_pos,
			float(spec["explosion_radius"]),
			float(spec["explosion_damage"]),
			float(spec["explosion_knockback"]),
			killer_id,
			spec["name"] + " Explosion",
			0.55
		)

func respawn_vehicle() -> void:
	destroyed = false
	hp = max_hp
	boost = max_boost
	respawn_timer = 0.0
	velocity = Vector3.ZERO
	_knockback_vel = Vector3.ZERO
	set_driver(0)
	global_position = spawn_pos
	rotation = Vector3(0.0, spawn_yaw, 0.0)
	_net_interp.reset_to(spawn_pos, spawn_yaw)
	_visual_pitch = 0.0
	_visual_roll = 0.0
	if _visual_root != null:
		_visual_root.visible = true
		_visual_root.rotation = Vector3.ZERO
		_visual_root.position = Vector3.ZERO
	if _turret_yaw != null:
		_turret_yaw.rotation = Vector3.ZERO
	if _turret_pitch != null:
		_turret_pitch.rotation = Vector3.ZERO
	if _col_shape != null:
		_col_shape.set_deferred("disabled", false)
	if _ram_area != null:
		_ram_area.set_deferred("monitoring", true)
	if DisplayServer.get_name() != "headless":
		ShooterVFX.spawn_shockwave(get_parent(), spawn_pos + Vector3.UP * 0.5, 4.5, spec["accent"])

func _physics_process(delta: float) -> void:
	if primary_cooldown > 0.0:
		primary_cooldown = maxf(primary_cooldown - delta, 0.0)
	if secondary_cooldown > 0.0:
		secondary_cooldown = maxf(secondary_cooldown - delta, 0.0)
	if hop_cooldown > 0.0:
		hop_cooldown = maxf(hop_cooldown - delta, 0.0)
	if _boost_sfx_cooldown > 0.0:
		_boost_sfx_cooldown = maxf(_boost_sfx_cooldown - delta, 0.0)

	if not _ram_cooldowns.is_empty():
		var expired: Array = []
		for k in _ram_cooldowns.keys():
			_ram_cooldowns[k] = float(_ram_cooldowns[k]) - delta
			if _ram_cooldowns[k] <= 0.0:
				expired.append(k)
		for k in expired:
			_ram_cooldowns.erase(k)

	if destroyed:
		if Game.is_match_authority():
			respawn_timer -= delta
			if respawn_timer <= 0.0:
				Game.server_respawn_vehicle(vehicle_id)
		return

	if driver_id != 0:
		var drv := get_driver()
		if drv == null or not is_instance_valid(drv) or drv.dead:
			set_driver(0)

	if can_local_simulate():
		_simulate_physics(delta)
		_update_turret_aim(delta)
		if Game.is_match_authority():
			_check_ram_impacts()
			_check_void_fall()

		# Online human driver uploads compact binary state to server at 20 Hz
		if Game.is_online_client() and driver_id == multiplayer.get_unique_id():
			_sync_timer += delta
			if _sync_timer >= SYNC_INTERVAL:
				_sync_timer = 0.0
				_upload_seq = (_upload_seq + 1) & 0xFFFF
				var buf := NetCodec.encode_client_vehicle(
					_upload_seq,
					vehicle_id,
					global_position,
					velocity,
					rotation.y,
					get_turret_yaw(),
					get_turret_pitch(),
					is_boosting
				)
				Game.upload_client_vehicle_rpc.rpc_id(Server.PEER_ID, buf)
	elif Game.is_match_authority():
		# Server hosting a remote human driver validates ram impacts & void falls authoritatively
		_check_ram_impacts()
		_check_void_fall()
	elif _net_interp.has_data():
		var sampled := _net_interp.sample(Game.get_net_time())
		if not sampled.is_empty():
			global_position = sampled["pos"]
			rotation.y = float(sampled["yaw"])
			velocity = sampled["vel"]
			if _turret_yaw != null:
				_turret_yaw.rotation.y = float(sampled["tyaw"])
			if _turret_pitch != null:
				_turret_pitch.rotation.x = float(sampled["tpitch"])

	_update_visuals_and_audio(delta)

func _simulate_physics(delta: float) -> void:
	var mode: String = spec.get("movement_mode", "wheeled")
	var occupied := driver_id != 0

	var wants_boost := occupied and input_boost and (absf(input_throttle) > 0.1 or (mode == "vtol" and (absf(input_steer) > 0.1 or input_space)))
	if wants_boost and boost > 4.0:
		if not is_boosting and _boost_sfx_cooldown <= 0.0:
			_boost_sfx_cooldown = 0.65
			SoundFX.play_3d(get_parent(), "vehicle_boost", global_position, -3.0, 0.08, 120.0)
		is_boosting = true
		boost = maxf(boost - float(spec["boost_drain"]) * delta, 0.0)
	else:
		is_boosting = false
		boost = minf(boost + float(spec["boost_regen"]) * delta, max_boost)

	var kb_drag := 6.0 if is_on_floor() else 1.8
	_knockback_vel.x = move_toward(_knockback_vel.x, 0.0, kb_drag * 4.0 * delta)
	_knockback_vel.z = move_toward(_knockback_vel.z, 0.0, kb_drag * 4.0 * delta)
	_knockback_vel.y = 0.0

	if mode == "vtol":
		_simulate_vtol(delta, occupied)
	elif mode == "hover":
		_simulate_hoverbike(delta, occupied)
	else:
		_simulate_ground_vehicle(delta, occupied, mode == "tank")

	move_and_slide()

func _simulate_ground_vehicle(delta: float, occupied: bool, is_tank: bool) -> void:
	var fwd := -global_transform.basis.z
	var right := global_transform.basis.x
	var horiz_vel := Vector3(velocity.x, 0.0, velocity.z)
	var fwd_speed := horiz_vel.dot(fwd)
	var lat_speed := horiz_vel.dot(right)

	var on_ground := is_on_floor()
	if not on_ground:
		velocity.y -= float(spec["gravity"]) * delta
	elif velocity.y < 0.0:
		velocity.y = -1.5

	var drifting := occupied and input_space and not is_tank and on_ground
	var anchor_brake := occupied and input_space and is_tank

	if occupied and absf(input_steer) > 0.02:
		var turn_rate: float = float(spec["turn_rate"])
		if is_tank:
			rotation.y -= input_steer * turn_rate * delta
		else:
			var speed_factor := clampf(absf(fwd_speed) / 8.0, 0.25, 1.0)
			if not on_ground:
				speed_factor *= 0.35
			var rev_sign := -1.0 if fwd_speed < -1.2 else 1.0
			var drift_mult := float(spec["drift_turn_mult"]) if drifting else 1.0
			rotation.y -= input_steer * turn_rate * drift_mult * speed_factor * rev_sign * delta
			fwd = -global_transform.basis.z
			right = global_transform.basis.x

	var top_speed := float(spec["boost_speed"]) if is_boosting else float(spec["max_speed"])
	var rev_speed := float(spec["reverse_speed"])
	var accel := float(spec["accel"]) * (1.45 if is_boosting else 1.0)
	var brake_decel := float(spec["brake_decel"])
	var coast_decel := float(spec["coast_decel"])

	if on_ground:
		if anchor_brake:
			fwd_speed = move_toward(fwd_speed, 0.0, brake_decel * 1.8 * delta)
		elif occupied and input_throttle > 0.05:
			if fwd_speed < 0.0:
				fwd_speed = move_toward(fwd_speed, 0.0, brake_decel * delta)
			else:
				fwd_speed = move_toward(fwd_speed, top_speed * input_throttle, accel * delta)
		elif occupied and input_throttle < -0.05:
			if fwd_speed > 0.0:
				fwd_speed = move_toward(fwd_speed, 0.0, brake_decel * delta)
			else:
				fwd_speed = move_toward(fwd_speed, rev_speed * input_throttle, accel * 0.85 * delta)
		else:
			var stop_rate := coast_decel * (1.8 if not occupied else 1.0)
			fwd_speed = move_toward(fwd_speed, 0.0, stop_rate * delta)

		var grip := float(spec["drift_grip"]) if drifting else float(spec["lateral_grip"])
		lat_speed = move_toward(lat_speed, 0.0, grip * 6.5 * delta)
		var new_horiz := fwd * fwd_speed + right * lat_speed + _knockback_vel
		velocity.x = new_horiz.x
		velocity.z = new_horiz.z
	else:
		velocity.x = move_toward(velocity.x, _knockback_vel.x, 3.0 * delta)
		velocity.z = move_toward(velocity.z, _knockback_vel.z, 3.0 * delta)

func _simulate_hoverbike(delta: float, occupied: bool) -> void:
	var fwd := -global_transform.basis.z
	var right := global_transform.basis.x
	var horiz_vel := Vector3(velocity.x, 0.0, velocity.z)
	var fwd_speed := horiz_vel.dot(fwd)
	var lat_speed := horiz_vel.dot(right)

	if occupied and absf(input_steer) > 0.02:
		var rev_sign := -1.0 if fwd_speed < -2.5 else 1.0
		rotation.y -= input_steer * float(spec["turn_rate"]) * rev_sign * delta
		fwd = -global_transform.basis.z
		right = global_transform.basis.x

	var hover_h: float = float(spec["hover_height"])
	var space := get_world_3d().direct_space_state
	var ray_origin := global_position + Vector3.UP * 0.65
	var q := PhysicsRayQueryParameters3D.create(ray_origin, ray_origin - Vector3.UP * (hover_h + 2.4))
	q.collision_mask = 1
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)

	var near_ground := false
	if not hit.is_empty():
		var dist_to_floor: float = (global_position.y - hit["position"].y)
		if dist_to_floor <= hover_h + 1.25:
			near_ground = true
			var target_h := hover_h if occupied else 0.45
			var height_err := target_h - dist_to_floor
			var spring_accel := height_err * 62.0 - velocity.y * 8.5
			velocity.y += spring_accel * delta
		else:
			velocity.y -= float(spec["gravity"]) * delta
	else:
		velocity.y -= float(spec["gravity"]) * delta

	if occupied and input_space and near_ground and hop_cooldown <= 0.0:
		velocity.y = float(spec["hop_velocity"])
		hop_cooldown = 0.65
		if DisplayServer.get_name() != "headless":
			SoundFX.play_3d(get_parent(), "jump_pad", global_position, -5.0, 0.12, 80.0)
			ShooterVFX.spawn_impact_sparks(get_parent(), global_position, Vector3.UP, spec["accent"], 7)

	var top_speed := float(spec["boost_speed"]) if is_boosting else float(spec["max_speed"])
	var accel := float(spec["accel"]) * (1.45 if is_boosting else 1.0)
	if occupied and input_throttle > 0.05:
		fwd_speed = move_toward(fwd_speed, top_speed * input_throttle, accel * delta)
	elif occupied and input_throttle < -0.05:
		fwd_speed = move_toward(fwd_speed, float(spec["reverse_speed"]) * input_throttle, float(spec["brake_decel"]) * delta)
	else:
		fwd_speed = move_toward(fwd_speed, 0.0, float(spec["coast_decel"]) * (1.8 if not occupied else 1.0) * delta)

	lat_speed = move_toward(lat_speed, 0.0, float(spec["lateral_grip"]) * 5.0 * delta)
	var new_horiz := fwd * fwd_speed + right * lat_speed + _knockback_vel
	velocity.x = new_horiz.x
	velocity.z = new_horiz.z

func _simulate_vtol(delta: float, occupied: bool) -> void:
	if not occupied:
		if not is_on_floor():
			velocity.y -= float(spec["gravity"]) * delta
		else:
			velocity.y = -0.5
		velocity.x = move_toward(velocity.x, 0.0, 18.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 18.0 * delta)
		return

	rotation.y = lerp_angle(rotation.y, input_camera_yaw, minf(delta * 5.5, 1.0))

	var fwd := -global_transform.basis.z
	var right := global_transform.basis.x
	var move_vec := (fwd * input_throttle + right * input_steer)
	if move_vec.length_squared() > 1.0:
		move_vec = move_vec.normalized()

	var top_speed := float(spec["boost_speed"]) if is_boosting else float(spec["max_speed"])
	var accel := float(spec["accel"]) * (1.5 if is_boosting else 1.0)
	var desired_horiz := move_vec * top_speed + _knockback_vel
	velocity.x = move_toward(velocity.x, desired_horiz.x, accel * delta)
	velocity.z = move_toward(velocity.z, desired_horiz.z, accel * delta)

	var desired_vy := 0.0
	if input_space:
		desired_vy = 22.0 if is_boosting else 17.5
	elif input_descend:
		desired_vy = -17.0
	velocity.y = move_toward(velocity.y, desired_vy, 38.0 * delta)

	var max_alt: float = spawn_pos.y + 62.0
	if global_position.y > max_alt and velocity.y > 0.0:
		velocity.y = minf(velocity.y, (max_alt - global_position.y) * 4.0)

	if Game.active_map_id == "iron_corridor":
		if global_position.x > 55.0:
			velocity.x = move_toward(velocity.x, -24.0, 45.0 * delta)
		elif global_position.x < -55.0:
			velocity.x = move_toward(velocity.x, 24.0, 45.0 * delta)
		if global_position.z > 256.0:
			velocity.z = move_toward(velocity.z, -24.0, 45.0 * delta)
		elif global_position.z < -256.0:
			velocity.z = move_toward(velocity.z, 24.0, 45.0 * delta)
	else:
		var offset := Vector2(global_position.x - Game.arena_center.x, global_position.z - Game.arena_center.z)
		var max_r: float = Game.arena_radius * 1.24
		if offset.length() > max_r:
			var push_in := -offset.normalized() * 24.0
			velocity.x = move_toward(velocity.x, push_in.x, 45.0 * delta)
			velocity.z = move_toward(velocity.z, push_in.y, 45.0 * delta)

func _update_turret_aim(delta: float) -> void:
	if _turret_yaw == null or _turret_pitch == null:
		return
	if driver_id == 0 or not has_aim_point:
		_turret_yaw.rotation.y = lerp_angle(_turret_yaw.rotation.y, 0.0, minf(delta * 4.0, 1.0))
		_turret_pitch.rotation.x = lerpf(_turret_pitch.rotation.x, 0.0, minf(delta * 4.0, 1.0))
		return

	var local_target := to_local(input_aim_point) - _turret_yaw.position
	var desired_yaw := atan2(-local_target.x, -local_target.z)
	var horiz_dist := maxf(Vector2(local_target.x, local_target.z).length(), 0.2)
	var desired_pitch := atan2(local_target.y, horiz_dist)

	var mode: String = spec.get("movement_mode", "wheeled")
	if mode == "hover" or mode == "vtol":
		desired_yaw = clampf(desired_yaw, deg_to_rad(-30.0), deg_to_rad(30.0))
		desired_pitch = clampf(desired_pitch, deg_to_rad(-42.0), deg_to_rad(38.0))
	else:
		desired_pitch = clampf(desired_pitch, deg_to_rad(-18.0), deg_to_rad(42.0))

	var track_speed := 6.5 if vehicle_type == VehicleDB.VehicleType.TANK else 14.0
	_turret_yaw.rotation.y = lerp_angle(_turret_yaw.rotation.y, desired_yaw, minf(delta * track_speed, 1.0))
	_turret_pitch.rotation.x = lerpf(_turret_pitch.rotation.x, desired_pitch, minf(delta * track_speed, 1.0))

func _check_ram_impacts() -> void:
	if not Game.is_match_authority() or _ram_area == null or driver_id == 0:
		return
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	var min_ram: float = float(spec.get("ram_min_speed", 16.0))
	if horiz_speed < min_ram:
		return

	var travel_dir := Vector3(velocity.x, 0.0, velocity.z).normalized()
	for body in _ram_area.get_overlapping_bodies():
		if body is Player:
			var p: Player = body
			if p.peer_id == driver_id or p.dead or p.spawning or p.in_vehicle or Game.is_friendly(driver_id, p.peer_id):
				continue
			var key := p.get_instance_id()
			if _ram_cooldowns.has(key):
				continue
			_ram_cooldowns[key] = 0.7
			var speed_ratio := clampf(horiz_speed / maxf(float(spec["max_speed"]), 1.0), 0.6, 1.8)
			var dmg: float = float(spec["ram_damage"]) * speed_ratio
			var kb: Vector3 = (travel_dir + Vector3.UP * 0.55).normalized() * (float(spec["ram_knockback"]) * speed_ratio)
			Game.server_damage_player(p.peer_id, dmg, driver_id, spec["name"] + " Roadkill", speed_ratio > 1.25)
			Game.server_apply_knockback(p.peer_id, kb)
			if DisplayServer.get_name() != "headless":
				SoundFX.play_3d(get_parent(), "vehicle_ram", p.global_position, 1.0, 0.1, 140.0)
				ShooterVFX.spawn_impact_sparks(get_parent(), p.global_position + Vector3.UP * 0.6, Vector3.UP, Color(1.0, 0.7, 0.2), 10)
		elif body is ExplosiveBarrel:
			var barrel: ExplosiveBarrel = body
			if not barrel.exploded:
				Game.server_damage_barrel(barrel, 999.0, driver_id)

func _check_void_fall() -> void:
	if Game.is_match_authority() and global_position.y < Game.active_void_y:
		Game.server_damage_vehicle(vehicle_id, 9999.0, driver_id, "The Abyss")

func _update_visuals_and_audio(delta: float) -> void:
	if DisplayServer.get_name() == "headless" or _visual_root == null:
		return

	var fwd := -global_transform.basis.z
	var right := global_transform.basis.x
	var fwd_speed := Vector3(velocity.x, 0.0, velocity.z).dot(fwd)
	var lat_speed := Vector3(velocity.x, 0.0, velocity.z).dot(right)
	var speed := velocity.length()
	var mode: String = spec.get("movement_mode", "wheeled")

	for w in _wheels:
		w.rotate_x(-fwd_speed * delta * 1.9)
	for sp in _steer_pivots:
		var target_steer := -input_steer * deg_to_rad(28.0) if driver_id != 0 else 0.0
		sp.rotation.y = lerpf(sp.rotation.y, target_steer, minf(delta * 10.0, 1.0))

	var rotor_speed := (26.0 if is_boosting else 19.0) if driver_id != 0 else 3.5
	for r in _rotors:
		r.rotate_y(rotor_speed * delta)

	var target_pitch := 0.0
	var target_roll := 0.0
	if mode == "wheeled" or mode == "tank":
		if is_on_floor():
			var n := get_floor_normal()
			var local_n := global_transform.basis.inverse() * n
			target_pitch = clampf(atan2(local_n.z, maxf(local_n.y, 0.1)), deg_to_rad(-30.0), deg_to_rad(30.0))
			target_roll = clampf(-atan2(local_n.x, maxf(local_n.y, 0.1)), deg_to_rad(-28.0), deg_to_rad(28.0))
		if mode == "wheeled" and driver_id != 0:
			target_roll += input_steer * clampf(absf(fwd_speed) / 35.0, 0.0, 1.0) * deg_to_rad(7.0)
	elif mode == "hover":
		_hover_bob += delta * 3.8
		_visual_root.position.y = sin(_hover_bob) * 0.10
		target_roll = -input_steer * deg_to_rad(24.0) if driver_id != 0 else 0.0
		target_pitch = -clampf(fwd_speed / 65.0, -0.35, 0.5) * deg_to_rad(14.0)
	elif mode == "vtol":
		_hover_bob += delta * 3.0
		_visual_root.position.y = sin(_hover_bob) * (0.14 if driver_id != 0 else 0.0)
		target_pitch = -clampf(fwd_speed / 42.0, -1.0, 1.0) * deg_to_rad(18.0)
		target_roll = -clampf(lat_speed / 36.0, -1.0, 1.0) * deg_to_rad(22.0)

	_visual_pitch = lerpf(_visual_pitch, target_pitch, minf(delta * 8.0, 1.0))
	_visual_roll = lerpf(_visual_roll, target_roll, minf(delta * 8.0, 1.0))
	_visual_root.rotation.x = _visual_pitch
	_visual_root.rotation.z = _visual_roll

	if _barrel_kick > 0.001 and _turret_pitch != null:
		_barrel_kick = lerpf(_barrel_kick, 0.0, minf(delta * 9.0, 1.0))
		_turret_pitch.position.z = _turret_pitch_base_z + _barrel_kick
	elif _turret_pitch != null and absf(_turret_pitch.position.z - _turret_pitch_base_z) > 0.001:
		_turret_pitch.position.z = _turret_pitch_base_z

	for fl in _boost_flames:
		fl.visible = is_boosting
		if is_boosting:
			var jitter := randf_range(0.85, 1.35)
			fl.scale.y = jitter * 1.45

	if _engine_audio != null and driver_id != 0:
		if not _engine_audio.playing:
			_engine_audio.play()
		var speed_ratio := clampf(speed / maxf(float(spec["max_speed"]), 1.0), 0.0, 1.6)
		_engine_audio.pitch_scale = lerpf(_engine_audio.pitch_scale, 0.82 + speed_ratio * 0.65 + (0.28 if is_boosting else 0.0), minf(delta * 8.0, 1.0))
		_engine_audio.volume_db = lerpf(-16.0, -8.5, clampf(speed_ratio * 0.8 + (0.3 if is_boosting else 0.0), 0.0, 1.0))

	var hp_ratio := hp / maxf(max_hp, 1.0)
	if hp_ratio < 0.5:
		_damage_smoke_timer += delta
		var interval := 0.14 if hp_ratio < 0.25 else 0.28
		if _damage_smoke_timer >= interval:
			_damage_smoke_timer = 0.0
			var smoke_col := Color(1.0, 0.36, 0.06, 0.65) if hp_ratio < 0.25 else Color(0.18, 0.18, 0.20, 0.52)
			ShooterVFX.spawn_smoke_puff(get_parent(), global_position + Vector3.UP * 1.4, 0.45, smoke_col, 0.55, 2.4)

# ------------------------------------------------------------------------------
# Mounted Vehicle Weapons
# ------------------------------------------------------------------------------

func try_fire_primary(aim_point: Vector3, shooter_id: int, is_ai: bool = false) -> bool:
	if destroyed or primary_cooldown > 0.0:
		return false
	var wspec: Dictionary = spec.get("primary_weapon", {})
	if wspec.is_empty():
		return false
	var rate: float = float(wspec["fire_rate"]) * (1.45 if is_ai else 1.0)
	primary_cooldown = rate
	_fire_weapon_spec(wspec, aim_point, shooter_id, true, is_ai)
	return true

func try_fire_secondary(aim_point: Vector3, shooter_id: int, is_ai: bool = false) -> bool:
	if destroyed or secondary_cooldown > 0.0:
		return false
	var wspec: Dictionary = spec.get("secondary_weapon", {})
	if wspec.is_empty() or wspec.get("kind", "zoom") == "zoom":
		return false
	var rate: float = float(wspec["fire_rate"]) * (1.45 if is_ai else 1.0)
	secondary_cooldown = rate
	_fire_weapon_spec(wspec, aim_point, shooter_id, false, is_ai)
	return true

func has_secondary_weapon() -> bool:
	var wspec: Dictionary = spec.get("secondary_weapon", {})
	return not wspec.is_empty() and wspec.get("kind", "zoom") != "zoom"

func _get_muzzle_pos(is_primary: bool) -> Vector3:
	if is_primary:
		if vehicle_type == VehicleDB.VehicleType.BUGGY or vehicle_type == VehicleDB.VehicleType.HOVERBIKE:
			_muzzle_toggle = not _muzzle_toggle
			if _muzzle_toggle and _muzzle_secondary != null:
				return _muzzle_secondary.global_position
		if _muzzle_primary != null:
			return _muzzle_primary.global_position
	else:
		if _muzzle_secondary != null:
			return _muzzle_secondary.global_position
	return global_position + Vector3.UP * 1.6 - global_transform.basis.z * 2.4

func _fire_weapon_spec(wspec: Dictionary, aim_point: Vector3, shooter_id: int, is_primary: bool, is_ai: bool) -> void:
	var kind: String = str(wspec.get("kind", "hitscan"))
	var muzzle_pos := _get_muzzle_pos(is_primary)

	if Game.is_match_authority():
		Game.server_execute_vehicle_weapon(self, wspec, muzzle_pos, aim_point, shooter_id, is_ai, false, 0.0, true)
	else:
		if kind == "hitscan":
			# Immediate local tracer feedback while server validates with lag comp
			var base_dir := (aim_point - muzzle_pos).normalized()
			if base_dir.length_squared() < 0.01:
				base_dir = -global_transform.basis.z
			var max_range: float = float(wspec.get("range", 300.0))
			var space := get_world_3d().direct_space_state
			var q := PhysicsRayQueryParameters3D.create(muzzle_pos, muzzle_pos + base_dir * max_range)
			q.collision_mask = 1 | 2 | 8
			var ex: Array[RID] = [get_rid()]
			var drv := get_driver()
			if drv != null and is_instance_valid(drv):
				ex.append(drv.get_rid())
			q.exclude = ex
			var res := space.intersect_ray(q)
			var hit_pos: Vector3 = res["position"] if not res.is_empty() else (muzzle_pos + base_dir * max_range)
			var hit_norm: Vector3 = res["normal"] if not res.is_empty() else -base_dir
			Game.play_vehicle_shot_vfx(shooter_id, muzzle_pos, hit_pos, hit_norm, wspec.get("tracer_color", spec["accent"]), str(wspec.get("sound", "autocannon")))
		Game.request_fire_vehicle_weapon_rpc.rpc_id(Server.PEER_ID, vehicle_id, is_primary, muzzle_pos, aim_point, Game.get_net_time())

	if kind == "rocket":
		_barrel_kick = 0.45
		if DisplayServer.get_name() != "headless":
			SoundFX.play_3d(get_parent(), wspec.get("sound", "tank_cannon"), muzzle_pos, 2.5, 0.06, 230.0)
			if shooter_id == multiplayer.get_unique_id():
				ShooterVFX.add_screen_shake(0.32)

func _apply_spread(dir: Vector3, spread: float) -> Vector3:
	if spread <= 0.0:
		return dir
	return (dir + Vector3(randf_range(-spread, spread), randf_range(-spread, spread), randf_range(-spread, spread))).normalized()
