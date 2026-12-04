class_name ShooterProjectile
extends Node3D

enum Kind {
	ROCKET,
	GRENADE_SHELL,
	FRAG,
	CLUSTER,
	STICKY,
	CLUSTER_BOMBLET,
}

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
var _smoke_timer: float = 0.0
var _glow_mat: StandardMaterial3D = null
var _detonated: bool = false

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

	_build_visual()
	# Position must be set after add_child; caller sets global_position = start_pos
	set_meta("start_pos", start_pos)

func _ready() -> void:
	if has_meta("start_pos"):
		global_position = get_meta("start_pos")
	if velocity.length() > 0.1 and kind == Kind.ROCKET:
		look_at(global_position + velocity.normalized(), Vector3.UP)

func _build_visual() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var mat := StandardMaterial3D.new()
	_glow_mat = StandardMaterial3D.new()
	_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow_mat.albedo_color = core_color

	match kind:
		Kind.ROCKET:
			mat.albedo_color = Color(0.25, 0.28, 0.25)
			var body := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.08
			cyl.bottom_radius = 0.10
			cyl.height = 0.72
			body.mesh = cyl
			body.material_override = mat
			body.rotation_degrees = Vector3(90, 0, 0)
			add_child(body)

			var tip := MeshInstance3D.new()
			var cone := CylinderMesh.new()
			cone.top_radius = 0.01
			cone.bottom_radius = 0.10
			cone.height = 0.26
			tip.mesh = cone
			tip.material_override = _glow_mat
			tip.position = Vector3(0, 0, -0.45)
			tip.rotation_degrees = Vector3(-90, 0, 0)
			add_child(tip)

			var flame := MeshInstance3D.new()
			var sph := SphereMesh.new()
			sph.radius = 0.15
			sph.height = 0.30
			flame.mesh = sph
			flame.material_override = _glow_mat
			flame.position = Vector3(0, 0, 0.42)
			add_child(flame)

			var light := OmniLight3D.new()
			light.light_color = core_color
			light.light_energy = 3.0
			light.omni_range = 7.0
			add_child(light)
		_:
			var r := 0.15 if kind == Kind.CLUSTER_BOMBLET else 0.22
			var body := MeshInstance3D.new()
			var sph := SphereMesh.new()
			sph.radius = r
			sph.height = r * 2.0
			sph.radial_segments = 10
			sph.rings = 6
			body.mesh = sph
			if kind == Kind.STICKY:
				mat.albedo_color = Color(0.15, 0.4, 0.95)
				mat.emission_enabled = true
				mat.emission = Color(0.2, 0.85, 1.0)
				mat.emission_energy_multiplier = 1.6
			elif kind == Kind.CLUSTER or kind == Kind.CLUSTER_BOMBLET:
				mat.albedo_color = Color(0.85, 0.55, 0.1)
				mat.emission_enabled = true
				mat.emission = Color(1.0, 0.75, 0.1)
				mat.emission_energy_multiplier = 1.2
			else:
				mat.albedo_color = Color(0.22, 0.36, 0.2)
			body.material_override = mat
			add_child(body)

			var beacon := MeshInstance3D.new()
			var bsph := SphereMesh.new()
			bsph.radius = r * 0.55
			bsph.height = r * 1.1
			beacon.mesh = bsph
			beacon.material_override = _glow_mat
			beacon.position = Vector3(0, r * 0.85, 0)
			add_child(beacon)

func _physics_process(delta: float) -> void:
	if _detonated:
		return
	_elapsed += delta
	if _elapsed >= fuse:
		detonate()
		return

	# Blinking beacon faster as fuse runs low
	if _glow_mat and kind != Kind.ROCKET:
		var remain := maxf(fuse - _elapsed, 0.05)
		var rate := lerpf(0.06, 0.28, clampf(remain / fuse, 0.0, 1.0))
		_blink_timer += delta
		if _blink_timer >= rate:
			_blink_timer = 0.0
			var bright := _glow_mat.albedo_color.r > 0.5 or _glow_mat.albedo_color.b > 0.5
			_glow_mat.albedo_color = Color(0.1, 0.1, 0.1) if bright else core_color
			if kind == Kind.STICKY and not bright:
				SoundFX.play_3d(get_parent(), "beep", global_position, -10.0, 0.04, 45.0)

	# Smoke trail for rockets and shells
	if (kind == Kind.ROCKET or kind == Kind.GRENADE_SHELL) and DisplayServer.get_name() != "headless":
		_smoke_timer += delta
		if _smoke_timer >= (0.025 if kind == Kind.ROCKET else 0.05):
			_smoke_timer = 0.0
			_spawn_smoke_puff()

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
	query.collision_mask = 1 | 2 | 8 # Terrain/Buildings (1), Players (2), Barrels (8)
	# Ignore shooter during first 0.12s so rockets don't clip your own face
	if _elapsed < 0.14:
		var shooter := Game.get_player(shooter_id)
		if shooter and is_instance_valid(shooter):
			query.exclude = [shooter.get_rid()]

	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		var collider = hit["collider"]
		var hit_pos: Vector3 = hit["position"]
		var normal: Vector3 = hit["normal"]
		global_position = hit_pos + normal * 0.12

		var hit_actor := (collider is Player) or (collider is ExplosiveBarrel)
		if explode_on_body and (kind == Kind.ROCKET or hit_actor):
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
	if kind == Kind.ROCKET and velocity.length() > 0.2:
		look_at(global_position + velocity.normalized(), Vector3.UP)
	else:
		rotate_x(delta * 6.0)
		rotate_y(delta * 4.5)

func _spawn_smoke_puff() -> void:
	var parent := get_parent()
	if parent == null:
		return
	var puff := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.18 if kind == Kind.ROCKET else 0.11
	sph.height = sph.radius * 2.0
	sph.radial_segments = 6
	sph.rings = 4
	puff.mesh = sph
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.85, 0.72, 0.55, 0.55) if kind == Kind.ROCKET else Color(0.55, 0.55, 0.55, 0.4)
	puff.material_override = mat
	parent.add_child(puff)
	puff.global_position = global_position
	var tw := puff.create_tween()
	tw.set_parallel(true)
	tw.tween_property(puff, "scale", Vector3.ONE * 2.6, 0.32)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.32)
	tw.chain().tween_callback(puff.queue_free)

func detonate() -> void:
	if _detonated:
		return
	_detonated = true
	var parent := get_parent()
	if parent == null:
		queue_free()
		return

	ShooterVFX.spawn_explosion(parent, global_position, blast_radius, core_color)
	SoundFX.play_3d(parent, "explosion", global_position, 2.0 if blast_radius >= 10.0 else -2.0, 0.12, 220.0)

	if is_authority_sim:
		Game.apply_explosion_damage(global_position, blast_radius, damage, knockback, shooter_id, weapon_label)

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
