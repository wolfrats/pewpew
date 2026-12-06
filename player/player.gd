extends CharacterBody3D
class_name Player

const GRAVITY: float = 30.0
const SPEED: float = 16.0
const SPRINT_SPEED: float = 24.0
const JUMP_VELOCITY: float = 15.0
const SPAWN_HEIGHT: float = 78.0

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
		if has_node("Label3D"):
			$Label3D.text = value

@export var peer_id: int = 0:
	set(value):
		peer_id = value
		name = str(peer_id)
		set_multiplayer_authority(peer_id)

var last_hit: int = 0
var last_weapon_hit: String = "Gun"
var respawn_timer: float = 0.0
var knockback_vel: Vector3 = Vector3.ZERO
var current_vehicle: Vehicle = null
var in_vehicle: bool = false

# Local weapon & grenade inventory (keyed by WeaponDB.WeaponId / GrenadeId)
var owned_weapons: Dictionary = {}
var grenades: Dictionary = {}
var active_grenade: int = WeaponDB.GrenadeId.FRAG
var is_reloading: bool = false
var reload_time_left: float = 0.0
var fire_cooldown: float = 0.0

var _held_model: Node3D = null
var _weapon_kick: float = 0.0

@onready var weapon_mount: Node3D = $WeaponMount

func _ready() -> void:
	var is_local := _is_locally_controlled_human()
	spawning = true
	dead = false
	health = Game.max_health
	$Label3D.visible = not is_local
	global_position = Game.get_random_arena_spawn()
	sync_pos = global_position

	# Give every player/bot a distinctive team/fighter tint on their body capsule
	if DisplayServer.get_name() != "headless" and has_node("MeshInstance3D"):
		var mat := StandardMaterial3D.new()
		if is_local:
			mat.albedo_color = Color(0.22, 0.58, 0.95)
		else:
			var hue := fmod(absf(float(peer_id) * 0.271828), 1.0)
			mat.albedo_color = Color.from_hsv(hue, 0.72, 0.85)
		$MeshInstance3D.material_override = mat

	_init_starter_loadout()
	_rebuild_held_weapon()

	if is_local:
		var pc := preload("res://player/player_controller.tscn").instantiate()
		add_child(pc)

func _is_locally_controlled_human() -> bool:
	if peer_id < 0:
		return false
	if Game.is_dedicated_server:
		return false
	return peer_id == multiplayer.get_unique_id()

func _init_starter_loadout() -> void:
	owned_weapons.clear()
	if Game.active_game_type == Game.GAME_TYPES.DEATH_MATCH:
		# Instant chaotic Deathmatch starter kit (find Minigun, Railgun, Volt Arc Cannon & Hydra Quad-Launcher on the map!)
		for wid in [
			WeaponDB.WeaponId.ASSAULT_RIFLE,
			WeaponDB.WeaponId.SHOTGUN,
			WeaponDB.WeaponId.SMG,
			WeaponDB.WeaponId.ROCKET_LAUNCHER,
			WeaponDB.WeaponId.GRENADE_LAUNCHER,
			WeaponDB.WeaponId.SNIPER,
			WeaponDB.WeaponId.PLASMA_RIFLE,
			WeaponDB.WeaponId.FLAMETHROWER,
		]:
			var s := WeaponDB.get_weapon(wid)
			owned_weapons[wid] = {"mag": s["mag_size"], "reserve": s["max_reserve"]}
		grenades = {
			WeaponDB.GrenadeId.FRAG: 4,
			WeaponDB.GrenadeId.CLUSTER: 3,
			WeaponDB.GrenadeId.STICKY: 3,
			WeaponDB.GrenadeId.IMPULSE: 4,
		}
	else:
		# Battle Royale: start with AR + grenades, loot heavy & energy guns around the map!
		var ar := WeaponDB.get_weapon(WeaponDB.WeaponId.ASSAULT_RIFLE)
		owned_weapons[WeaponDB.WeaponId.ASSAULT_RIFLE] = {"mag": ar["mag_size"], "reserve": ar["mag_size"] * 3}
		grenades = {
			WeaponDB.GrenadeId.FRAG: 2,
			WeaponDB.GrenadeId.CLUSTER: 1,
			WeaponDB.GrenadeId.STICKY: 1,
			WeaponDB.GrenadeId.IMPULSE: 2,
		}
	if peer_id >= 0:
		equipped_weapon = WeaponDB.WeaponId.ASSAULT_RIFLE
	elif not owned_weapons.has(equipped_weapon):
		var ws := WeaponDB.get_weapon(equipped_weapon)
		owned_weapons[equipped_weapon] = {"mag": ws["mag_size"], "reserve": 9999}
	active_grenade = WeaponDB.GrenadeId.FRAG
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
	return global_position + Vector3.UP * 0.45 - global_transform.basis.z * 1.1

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
	SoundFX.play_2d(self, "reload", -10.0, 0.15)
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
	return peer_id < 0 and (multiplayer.is_server() or Game.is_offline_solo)

func launch(launch_vel: Vector3) -> void:
	spawning = false
	velocity.y = maxf(launch_vel.y, velocity.y)
	knockback_vel.x = launch_vel.x
	knockback_vel.z = launch_vel.z
	velocity.x = launch_vel.x
	velocity.z = launch_vel.z

func _exit_tree() -> void:
	if current_vehicle != null and is_instance_valid(current_vehicle) and current_vehicle.driver_id == peer_id:
		current_vehicle.set_driver(0)

func attach_to_vehicle(v: Vehicle) -> void:
	if v == null or not is_instance_valid(v):
		return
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
	if has_node("MeshInstance3D"):
		$MeshInstance3D.visible = not hide_body
	if has_node("Visor"):
		$Visor.visible = not hide_body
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
	if has_node("MeshInstance3D"):
		$MeshInstance3D.visible = true
	if has_node("Visor"):
		$Visor.visible = true
	global_position = exit_pos
	sync_pos = exit_pos
	velocity = exit_vel
	knockback_vel = Vector3(exit_vel.x, 0.0, exit_vel.z)
	if _is_locally_controlled_human():
		var pc := get_node_or_null("PlayerController")
		if pc != null and pc.has_method("on_exited_vehicle"):
			pc.on_exited_vehicle(prev_v)

func respawn_full() -> void:
	if in_vehicle:
		if current_vehicle != null and is_instance_valid(current_vehicle) and current_vehicle.driver_id == peer_id:
			current_vehicle.set_driver(0)
		detach_from_vehicle(global_position)
	score = 0
	health = Game.max_health
	dead = false
	spawning = true
	last_hit = 0
	knockback_vel = Vector3.ZERO
	velocity = Vector3.ZERO
	global_position = Game.get_random_arena_spawn()
	sync_pos = global_position
	_init_starter_loadout()
	_rebuild_held_weapon()

func _physics_process(delta: float) -> void:
	if in_vehicle:
		if current_vehicle == null or not is_instance_valid(current_vehicle) or current_vehicle.destroyed:
			detach_from_vehicle(global_position + Vector3.UP * 1.4)
		else:
			$ChuteVisual.visible = false
			if weapon_mount:
				weapon_mount.visible = false
			var hide_body: bool = bool(current_vehicle.spec.get("hide_driver", false))
			if not _is_locally_controlled_human():
				if has_node("MeshInstance3D"):
					$MeshInstance3D.visible = not hide_body
				if has_node("Visor"):
					$Visor.visible = not hide_body
				rotation.y = current_vehicle.rotation.y
			global_position = current_vehicle.get_seat_global_position()
			sync_pos = global_position
			sync_rot = rotation_degrees
			scale = Vector3.ONE
			if health <= 0.0 and not dead and can_local_simulate():
				var vid := current_vehicle.vehicle_id
				Game.request_exit_vehicle.rpc(vid, peer_id)
				dead = true
				respawn_timer = 2.6
				var killer_id := last_hit if last_hit != 0 else peer_id
				Game.die.rpc(peer_id, killer_id, last_weapon_hit)
			return

	$ChuteVisual.visible = spawning
	if weapon_mount:
		weapon_mount.visible = not dead
		weapon_mount.rotation.x = sync_pitch
		_weapon_kick = lerpf(_weapon_kick, 0.0, minf(delta * 14.0, 1.0))
		weapon_mount.position = Vector3(0.42, 0.28, -0.35 + _weapon_kick)

	collision_mask = 1 if spawning else (1 | 2 | 8)

	if fire_cooldown > 0.0:
		fire_cooldown = maxf(fire_cooldown - delta, 0.0)

	if is_reloading:
		reload_time_left -= delta
		if reload_time_left <= 0.0:
			finish_reload()

	if dead:
		scale = scale.lerp(Vector3(0.1, 0.1, 0.1), minf(delta * 6.0, 1.0))
	else:
		scale = Vector3.ONE

	if _is_locally_controlled_human():
		var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
		var do_jump := Input.is_action_just_pressed("move_jump")
		var is_sprinting := Input.is_action_pressed("sprint") and not Input.is_action_pressed("ads")
		handle_movement(delta, do_jump, input_dir, is_sprinting)
	elif not (peer_id < 0 and (multiplayer.is_server() or Game.is_offline_solo)):
		# Remote peer interpolation
		global_position = global_position.lerp(sync_pos, 0.25)
		rotation_degrees.y = lerpf(rotation_degrees.y, sync_rot.y, 0.45)

func hurt(damage: float, from: int = 1, weapon_name: String = "Gun", is_crit: bool = false) -> void:
	if from == 1 and not Game.is_offline_solo:
		from = multiplayer.get_unique_id()
	Game.hurt_player.rpc(peer_id, damage, from, weapon_name, is_crit)

func handle_movement(delta: float, do_jump: bool, input_dir: Vector2, is_sprinting: bool = false) -> void:
	if is_on_floor():
		spawning = false
	else:
		if spawning:
			velocity.y -= (GRAVITY * 0.22) * delta
			velocity.y = maxf(velocity.y, -18.0)
		else:
			velocity.y -= GRAVITY * delta

	if do_jump and is_on_floor() and not dead:
		velocity.y = JUMP_VELOCITY

	var move_speed := SPRINT_SPEED if is_sprinting else SPEED
	var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()

	var desired_x := 0.0
	var desired_z := 0.0
	if direction and not dead:
		if spawning:
			move_speed = SPEED * 3.0
		desired_x = direction.x * move_speed
		desired_z = direction.z * move_speed

	# Decay blast knockback smoothly so explosions launch players across the map!
	var kb_drag := 8.0 if is_on_floor() else 1.4
	knockback_vel.x = move_toward(knockback_vel.x, 0.0, kb_drag * 4.0 * delta)
	knockback_vel.z = move_toward(knockback_vel.z, 0.0, kb_drag * 4.0 * delta)
	knockback_vel.y = 0.0

	var accel := 95.0 if is_on_floor() else 28.0
	velocity.x = move_toward(velocity.x, desired_x + knockback_vel.x, accel * delta)
	velocity.z = move_toward(velocity.z, desired_z + knockback_vel.z, accel * delta)

	# Keep players from falling into the void forever
	if global_position.y < Game.active_void_y and not dead:
		health = -1.0
		last_weapon_hit = "The Abyss"
		if last_hit == 0:
			last_hit = peer_id

	if health <= 0.0 and not dead:
		dead = true
		respawn_timer = 2.6
		var killer_id := last_hit if last_hit != 0 else peer_id
		Game.die.rpc(peer_id, killer_id, last_weapon_hit)

	if dead and Game.active_game_type == Game.GAME_TYPES.DEATH_MATCH:
		respawn_timer -= delta
		if respawn_timer <= 0.0:
			global_position = Game.get_random_arena_spawn()
			velocity = Vector3.ZERO
			knockback_vel = Vector3.ZERO
			health = Game.max_health
			dead = false
			spawning = true
			last_hit = 0
			_init_starter_loadout()
			_rebuild_held_weapon()

	move_and_slide()
	sync_rot = rotation_degrees
	sync_pos = global_position
