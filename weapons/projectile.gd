class_name ShooterProjectile
extends Node3D

enum Kind {
	ROCKET,
	GRENADE_SHELL,
	FRAG,
	CLUSTER,
	STICKY,
	CLUSTER_BOMBLET,
	PLASMA_BOLT,
	FLAME,
	MICRO_ROCKET,
	IMPULSE,
}

static var _mesh_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}

var kind: Kind = Kind.ROCKET
var velocity: Vector3 = Vector3.ZERO
var shooter_id: int = 0
var weapon_label: String = "RPG"
var damage: float = 100.0
var blast_radius: float = 12.0
var knockback: float = 34.0
var fuse: float = 4.0
var gravity: float = 0.0
var bounces_left: int = 0
var can_stick: bool = false
var explode_on_body: bool = true
var is_authority_sim: bool = true
var core_color: Color = Color(1.0, 0.45, 0.08)

var _elapsed: float = 0.0
var _stuck_target: Node3D = null
var _stuck_offset: Vector3 = Vector3.ZERO
var _blink_timer: float = 0.0
var _blink_on: bool = true
var _smoke_timer: float = 0.0
var _beacon_mesh: MeshInstance3D = null
var _detonated: bool = false

static func _get_cyl(top_r: float, bot_r: float, h: float, segs: int = 8) -> CylinderMesh:
	var key := "c|%.3f|%.3f|%.3f|%d" % [top_r, bot_r, h, segs]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var m := CylinderMesh.new()
	m.top_radius = top_r
	m.bottom_radius = bot_r
	m.height = h
	m.radial_segments = segs
	_mesh_cache[key] = m
	return m

static func _get_sph(r: float, segs: int = 8, rings: int = 5) -> SphereMesh:
	var key := "s|%.3f|%d|%d" % [r, segs, rings]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = segs
	m.rings = rings
	_mesh_cache[key] = m
	return m

static func _get_mat(col: Color, unshaded: bool = false, emission: Color = Color.BLACK, energy: float = 0.0, alpha: float = 1.0) -> StandardMaterial3D:
	var key := "%s|%d|%s|%.2f|%.2f" % [col.to_html(true), 1 if unshaded else 0, emission.to_html(true), energy, alpha]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if alpha < 0.99:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = energy
	_mat_cache[key] = m
	return m

func setup(p_kind: Kind, start_pos: Vector3, dir: Vector3, speed: float, p_shooter_id: int, p_damage: float, p_radius: float, p_knockback: float, p_weapon_label: String, p_authority: bool) -> void:
	kind = p_kind
	shooter_id = p_shooter_id
	damage = p_damage
	blast_radius = p_radius
	knockback = p_knockback
	weapon_label = p_weapon_label
	is_authority_sim = p_authority
	velocity = dir.normalized() * speed

	match kind:
		Kind.ROCKET:
			gravity = 0.5
			fuse = 6.0
			bounces_left = 0
			can_stick = false
			explode_on_body = true
			core_color = Color(1.0, 0.42, 0.08)
		Kind.MICRO_ROCKET:
			gravity = 0.8
			fuse = 5.0
			bounces_left = 0
			can_stick = false
			explode_on_body = true
			core_color = Color(1.0, 0.52, 0.14)
		Kind.GRENADE_SHELL:
			gravity = 24.0
			fuse = 2.0
			bounces_left = 2
			can_stick = false
			explode_on_body = true
			core_color = Color(1.0, 0.72, 0.12)
		Kind.FRAG:
			gravity = 26.0
			fuse = 2.1
			bounces_left = 4
			can_stick = false
			explode_on_body = false
			core_color = Color(1.0, 0.45, 0.1)
		Kind.CLUSTER:
			gravity = 26.0
			fuse = 1.75
			bounces_left = 4
			can_stick = false
			explode_on_body = false
			core_color = Color(1.0, 0.85, 0.12)
		Kind.STICKY:
			gravity = 24.0
			fuse = 1.65
			bounces_left = 0
			can_stick = true
			explode_on_body = false
			core_color = Color(0.2, 0.82, 1.0)
		Kind.CLUSTER_BOMBLET:
			gravity = 28.0
			fuse = randf_range(0.65, 1.15)
			bounces_left = 3
			can_stick = false
			explode_on_body = false
			core_color = Color(1.0, 0.6, 0.1)
		Kind.PLASMA_BOLT:
			gravity = 0.0
			fuse = 3.2
			bounces_left = 0
			can_stick = false
			explode_on_body = true
			core_color = Color(0.45, 0.85, 1.0)
		Kind.FLAME:
			gravity = -2.2 # slight heat rise!
			fuse = 0.82
			bounces_left = 0
			can_stick = false
			explode_on_body = true
			core_color = Color(1.0, 0.45, 0.06)
		Kind.IMPULSE:
			gravity = 25.0
			fuse = 1.35
			bounces_left = 3
			can_stick = false
			explode_on_body = false
			core_color = Color(0.35, 0.95, 1.0)

	_build_visual()
	set_meta("start_pos", start_pos)

func _ready() -> void:
	if has_meta("start_pos"):
		global_position = get_meta("start_pos")
	if velocity.length() > 0.1 and (kind == Kind.ROCKET or kind == Kind.MICRO_ROCKET or kind == Kind.PLASMA_BOLT):
		look_at(global_position + velocity.normalized(), Vector3.UP)

func _build_visual() -> void:
	if DisplayServer.get_name() == "headless":
		return

	var glow_mat := _get_mat(core_color, true)

	match kind:
		Kind.ROCKET, Kind.MICRO_ROCKET:
			var sc := 0.72 if kind == Kind.MICRO_ROCKET else 1.0
			var body_mat := _get_mat(Color(0.25, 0.28, 0.25))
			var body := MeshInstance3D.new()
			body.mesh = _get_cyl(0.08 * sc, 0.10 * sc, 0.72 * sc, 8)
			body.material_override = body_mat
			body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			body.rotation_degrees = Vector3(90, 0, 0)
			add_child(body)

			var tip := MeshInstance3D.new()
			tip.mesh = _get_cyl(0.01 * sc, 0.10 * sc, 0.26 * sc, 8)
			tip.material_override = glow_mat
			tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			tip.position = Vector3(0, 0, -0.45 * sc)
			tip.rotation_degrees = Vector3(-90, 0, 0)
			add_child(tip)

			var flame := MeshInstance3D.new()
			flame.mesh = _get_sph(0.15 * sc, 6, 4)
			flame.material_override = glow_mat
			flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			flame.position = Vector3(0, 0, 0.42 * sc)
			add_child(flame)

		Kind.PLASMA_BOLT:
			var core := MeshInstance3D.new()
			core.mesh = _get_sph(0.18, 8, 5)
			core.material_override = _get_mat(Color(0.85, 0.98, 1.0), true)
			core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			core.scale = Vector3(1.0, 1.0, 2.2)
			add_child(core)

			var halo := MeshInstance3D.new()
			halo.mesh = _get_sph(0.30, 8, 5)
			halo.material_override = _get_mat(Color(0.68, 0.28, 1.0), true, Color.BLACK, 0.0, 0.55)
			halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			halo.scale = Vector3(1.0, 1.0, 1.8)
			add_child(halo)

		Kind.FLAME:
			var fire := MeshInstance3D.new()
			fire.mesh = _get_sph(0.28, 6, 4)
			fire.material_override = _get_mat(Color(1.0, 0.58, 0.1), true, Color.BLACK, 0.0, 0.85)
			fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(fire)

		_:
			var r := 0.15 if kind == Kind.CLUSTER_BOMBLET else 0.22
			var body := MeshInstance3D.new()
			body.mesh = _get_sph(r, 8, 5)
			body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if kind == Kind.STICKY:
				body.material_override = _get_mat(Color(0.15, 0.4, 0.95), false, Color(0.2, 0.85, 1.0), 1.6)
			elif kind == Kind.IMPULSE:
				body.material_override = _get_mat(Color(0.16, 0.72, 0.96), false, Color(0.35, 0.95, 1.0), 1.8)
			elif kind == Kind.CLUSTER or kind == Kind.CLUSTER_BOMBLET:
				body.material_override = _get_mat(Color(0.85, 0.55, 0.1), false, Color(1.0, 0.75, 0.1), 1.2)
			else:
				body.material_override = _get_mat(Color(0.22, 0.36, 0.2))
			add_child(body)

			_beacon_mesh = MeshInstance3D.new()
			_beacon_mesh.mesh = _get_sph(r * 0.55, 6, 4)
			_beacon_mesh.material_override = glow_mat
			_beacon_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_beacon_mesh.position = Vector3(0, r * 0.85, 0)
			add_child(_beacon_mesh)

func _physics_process(delta: float) -> void:
	if _detonated:
		return
	_elapsed += delta
	if _elapsed >= fuse:
		detonate()
		return

	# Expanding roaring flame orb as it flies
	if kind == Kind.FLAME:
		var prog := _elapsed / maxf(fuse, 0.01)
		scale = Vector3.ONE * lerpf(0.7, 3.2, prog)
		velocity *= maxf(1.0 - delta * 1.4, 0.4)

	# Blinking beacon faster as fuse runs low (uses shared materials — zero per-frame allocations)
	if _beacon_mesh != null:
		var remain := maxf(fuse - _elapsed, 0.05)
		var rate := lerpf(0.06, 0.28, clampf(remain / fuse, 0.0, 1.0))
		_blink_timer += delta
		if _blink_timer >= rate:
			_blink_timer = 0.0
			_blink_on = not _blink_on
			_beacon_mesh.material_override = _get_mat(core_color, true) if _blink_on else _get_mat(Color(0.1, 0.1, 0.1), true)
			if (kind == Kind.STICKY or kind == Kind.IMPULSE) and _blink_on:
				SoundFX.play_3d(get_parent(), "beep", global_position, -10.0, 0.04, 45.0)

	# Lightweight pooled smoke/plasma/ember trails
	if DisplayServer.get_name() != "headless":
		if kind == Kind.ROCKET or kind == Kind.MICRO_ROCKET or kind == Kind.GRENADE_SHELL:
			_smoke_timer += delta
			var interval := 0.045 if kind == Kind.ROCKET else 0.065
			if _smoke_timer >= interval:
				_smoke_timer = 0.0
				var puff_r := 0.18 if kind == Kind.ROCKET else 0.12
				var puff_col := Color(0.85, 0.72, 0.55, 0.5) if (kind == Kind.ROCKET or kind == Kind.MICRO_ROCKET) else Color(0.55, 0.55, 0.55, 0.38)
				ShooterVFX.spawn_smoke_puff(get_parent(), global_position, puff_r, puff_col, 0.28, 0.6)
		elif kind == Kind.FLAME:
			_smoke_timer += delta
			if _smoke_timer >= 0.07:
				_smoke_timer = 0.0
				ShooterVFX.spawn_smoke_puff(get_parent(), global_position, 0.24, Color(1.0, 0.35, 0.06, 0.52), 0.26, 2.2)

	# Stuck sticky grenade follows its target!
	if _stuck_target != null:
		if is_instance_valid(_stuck_target):
			global_position = _stuck_target.global_position + _stuck_offset
		return

	velocity.y -= gravity * delta
	var from_pos := global_position
	var to_pos := from_pos + velocity * delta

	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from_pos, to_pos)
	query.collision_mask = 1 | 2 | 8
	if _elapsed < 0.14:
		var shooter := Game.get_player(shooter_id)
		if shooter and is_instance_valid(shooter):
			var ex: Array[RID] = [shooter.get_rid()]
			if shooter.in_vehicle and shooter.current_vehicle != null and is_instance_valid(shooter.current_vehicle):
				ex.append(shooter.current_vehicle.get_rid())
			query.exclude = ex

	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		var collider = hit["collider"]
		var hit_pos: Vector3 = hit["position"]
		var normal: Vector3 = hit["normal"]
		global_position = hit_pos + normal * 0.12

		var hit_actor := (collider is Player) or (collider is ExplosiveBarrel) or (collider is Vehicle)
		var is_direct_detonate := kind == Kind.ROCKET or kind == Kind.MICRO_ROCKET or kind == Kind.PLASMA_BOLT or kind == Kind.FLAME
		if explode_on_body and (is_direct_detonate or hit_actor):
			detonate()
			return
		elif can_stick:
			velocity = Vector3.ZERO
			if collider is Node3D:
				_stuck_target = collider
				_stuck_offset = global_position - collider.global_position
			SoundFX.play_3d(get_parent(), "beep", global_position, -4.0, 0.05, 60.0)
			return
		elif bounces_left > 0:
			bounces_left -= 1
			velocity = velocity.bounce(normal) * 0.56
			if velocity.length() < 2.2:
				velocity = Vector3.ZERO
				gravity = 0.0
			SoundFX.play_3d(get_parent(), "bounce", global_position, -6.0, 0.12, 50.0)
			return
		else:
			if kind == Kind.GRENADE_SHELL:
				detonate()
				return
			velocity = Vector3.ZERO
			gravity = 0.0
			return

	global_position = to_pos
	if (kind == Kind.ROCKET or kind == Kind.MICRO_ROCKET or kind == Kind.PLASMA_BOLT) and velocity.length() > 0.2:
		look_at(global_position + velocity.normalized(), Vector3.UP)
	elif kind != Kind.FLAME:
		rotate_x(delta * 6.0)
		rotate_y(delta * 4.5)

func detonate() -> void:
	if _detonated:
		return
	_detonated = true
	var parent := get_parent()
	if parent == null:
		queue_free()
		return

	if kind == Kind.FLAME:
		ShooterVFX.spawn_smoke_puff(parent, global_position, 0.65, Color(1.0, 0.42, 0.05, 0.72), 0.36, 3.0)
		ShooterVFX.spawn_impact_sparks(parent, global_position, Vector3.UP, Color(1.0, 0.75, 0.15), 3)
	elif kind == Kind.PLASMA_BOLT:
		ShooterVFX.spawn_shockwave(parent, global_position, blast_radius, core_color)
		ShooterVFX.spawn_impact_sparks(parent, global_position, Vector3.UP, core_color, 5)
		SoundFX.play_3d(parent, "plasma", global_position, -5.0, 0.14, 95.0)
	elif kind == Kind.IMPULSE:
		ShooterVFX.spawn_shockwave(parent, global_position, blast_radius, core_color)
		ShooterVFX.spawn_impact_sparks(parent, global_position, Vector3.UP, core_color, 10)
		SoundFX.play_3d(parent, "impulse", global_position, 2.0, 0.08, 190.0)
	else:
		ShooterVFX.spawn_explosion(parent, global_position, blast_radius, core_color)
		SoundFX.play_3d(parent, "explosion", global_position, 2.0 if blast_radius >= 10.0 else -2.0, 0.12, 220.0)

	if is_authority_sim:
		var self_mult := 0.0 if kind == Kind.IMPULSE else (0.15 if kind == Kind.FLAME else 0.35)
		Game.apply_explosion_damage(global_position, blast_radius, damage, knockback, shooter_id, weapon_label, self_mult)

	# Cluster grenade splits into 5 chaotic mini-bomblets!
	if kind == Kind.CLUSTER:
		var spec := WeaponDB.get_grenade(WeaponDB.GrenadeId.CLUSTER)
		var count: int = spec.get("bomblets", 5)
		for i in range(count):
			var ang := i * TAU / float(count) + randf_range(-0.25, 0.25)
			var b_dir := Vector3(cos(ang) * 0.75, randf_range(0.65, 1.15), sin(ang) * 0.75).normalized()
			var bomblet := ShooterProjectile.new()
			bomblet.setup(
				Kind.CLUSTER_BOMBLET,
				global_position + Vector3.UP * 0.6,
				b_dir,
				randf_range(11.0, 17.0),
				shooter_id,
				spec.get("bomblet_damage", 60.0),
				spec.get("bomblet_radius", 8.0),
				22.0,
				"Cluster",
				is_authority_sim
			)
			parent.add_child(bomblet)

	queue_free()
