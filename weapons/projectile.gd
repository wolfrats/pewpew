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
	SAWBLADE,
	BLACK_HOLE,
	BFG_ORB,
	VORTEX_GRENADE,
	INCENDIARY,
}

static var _mesh_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}

var proj_id: int = 0
var rng_seed: int = 0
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
var _pulse_timer: float = 0.0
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
			fuse = 0.85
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
			gravity = -2.2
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
		Kind.SAWBLADE:
			gravity = 3.2
			fuse = 4.5
			bounces_left = 6
			can_stick = false
			explode_on_body = true
			core_color = Color(1.0, 0.52, 0.1)
		Kind.BLACK_HOLE:
			gravity = 0.0
			fuse = 4.2
			bounces_left = 0
			can_stick = false
			explode_on_body = true
			core_color = Color(0.78, 0.22, 1.0)
		Kind.BFG_ORB:
			gravity = 0.0
			fuse = 5.5
			bounces_left = 0
			can_stick = false
			explode_on_body = true
			core_color = Color(0.22, 1.0, 0.38)
		Kind.VORTEX_GRENADE:
			gravity = 25.0
			fuse = 1.45
			bounces_left = 3
			can_stick = false
			explode_on_body = false
			core_color = Color(0.85, 0.25, 1.0)
		Kind.INCENDIARY:
			gravity = 26.0
			fuse = 2.5
			bounces_left = 0
			can_stick = false
			explode_on_body = true
			core_color = Color(1.0, 0.45, 0.06)

	_build_visual()
	set_meta("start_pos", start_pos)

func _ready() -> void:
	if has_meta("start_pos"):
		global_position = get_meta("start_pos")
	if velocity.length() > 0.1 and (kind == Kind.ROCKET or kind == Kind.MICRO_ROCKET or kind == Kind.PLASMA_BOLT):
		look_at(global_position + velocity.normalized(), Vector3.UP)

func _exit_tree() -> void:
	Game.unregister_projectile(proj_id)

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

		Kind.SAWBLADE:
			var disc := MeshInstance3D.new()
			disc.mesh = _get_cyl(0.36, 0.36, 0.045, 12)
			disc.material_override = _get_mat(Color(1.0, 0.55, 0.12), true)
			disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(disc)

			var inner := MeshInstance3D.new()
			inner.mesh = _get_cyl(0.22, 0.22, 0.06, 10)
			inner.material_override = _get_mat(Color(0.22, 0.24, 0.28))
			inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(inner)

		Kind.BLACK_HOLE:
			var void_core := MeshInstance3D.new()
			void_core.mesh = _get_sph(0.36, 10, 6)
			void_core.material_override = _get_mat(Color(0.03, 0.01, 0.06), true)
			void_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(void_core)

			var aura := MeshInstance3D.new()
			aura.mesh = _get_sph(0.62, 10, 6)
			aura.material_override = _get_mat(Color(0.76, 0.18, 1.0), true, Color.BLACK, 0.0, 0.48)
			aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(aura)

			var disk := MeshInstance3D.new()
			disk.mesh = _get_cyl(0.95, 0.95, 0.05, 14)
			disk.material_override = _get_mat(Color(0.95, 0.42, 1.0), true, Color.BLACK, 0.0, 0.65)
			disk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			disk.rotation_degrees = Vector3(18, 0, 12)
			add_child(disk)

		Kind.BFG_ORB:
			var core := MeshInstance3D.new()
			core.mesh = _get_sph(0.45, 10, 6)
			core.material_override = _get_mat(Color(0.85, 1.0, 0.88), true)
			core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(core)

			var aura := MeshInstance3D.new()
			aura.mesh = _get_sph(0.78, 10, 6)
			aura.material_override = _get_mat(Color(0.18, 1.0, 0.36), true, Color.BLACK, 0.0, 0.55)
			aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(aura)

		_:
			var r := 0.15 if kind == Kind.CLUSTER_BOMBLET else 0.22
			var body := MeshInstance3D.new()
			body.mesh = _get_sph(r, 8, 5)
			body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if kind == Kind.STICKY:
				body.material_override = _get_mat(Color(0.15, 0.4, 0.95), false, Color(0.2, 0.85, 1.0), 1.6)
			elif kind == Kind.IMPULSE:
				body.material_override = _get_mat(Color(0.16, 0.72, 0.96), false, Color(0.35, 0.95, 1.0), 1.8)
			elif kind == Kind.VORTEX_GRENADE:
				body.material_override = _get_mat(Color(0.35, 0.08, 0.62), false, Color(0.85, 0.25, 1.0), 1.9)
			elif kind == Kind.INCENDIARY:
				body.material_override = _get_mat(Color(0.85, 0.2, 0.06), false, Color(1.0, 0.52, 0.08), 1.8)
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
	var effective_fuse := fuse if is_authority_sim else (fuse + 0.18)
	if _elapsed >= effective_fuse:
		detonate()
		return

	if kind == Kind.FLAME:
		var prog := _elapsed / maxf(fuse, 0.01)
		scale = Vector3.ONE * lerpf(0.7, 3.2, prog)
		velocity *= maxf(1.0 - delta * 1.4, 0.4)

	# Periodic in-flight special effects for Black Hole (gravity pull) & BFG Orb (emerald lightning tendrils)!
	if kind == Kind.BLACK_HOLE:
		_pulse_timer += delta
		if _pulse_timer >= 0.16:
			_pulse_timer = 0.0
			_pulse_black_hole()
	elif kind == Kind.BFG_ORB:
		_pulse_timer += delta
		if _pulse_timer >= 0.22:
			_pulse_timer = 0.0
			_pulse_bfg_tendrils()

	if _beacon_mesh != null:
		var remain := maxf(fuse - _elapsed, 0.05)
		var rate := lerpf(0.06, 0.28, clampf(remain / fuse, 0.0, 1.0))
		_blink_timer += delta
		if _blink_timer >= rate:
			_blink_timer = 0.0
			_blink_on = not _blink_on
			_beacon_mesh.material_override = _get_mat(core_color, true) if _blink_on else _get_mat(Color(0.1, 0.1, 0.1), true)
			if (kind == Kind.STICKY or kind == Kind.IMPULSE or kind == Kind.VORTEX_GRENADE) and _blink_on:
				SoundFX.play_3d(get_parent(), "beep", global_position, -10.0, 0.04, 45.0)

	if DisplayServer.get_name() != "headless":
		if kind == Kind.ROCKET or kind == Kind.MICRO_ROCKET or kind == Kind.GRENADE_SHELL:
			_smoke_timer += delta
			var interval := 0.045 if kind == Kind.ROCKET else 0.065
			if _smoke_timer >= interval:
				_smoke_timer = 0.0
				var puff_r := 0.18 if kind == Kind.ROCKET else 0.12
				var puff_col := Color(0.85, 0.72, 0.55, 0.5) if (kind == Kind.ROCKET or kind == Kind.MICRO_ROCKET) else Color(0.55, 0.55, 0.55, 0.38)
				ShooterVFX.spawn_smoke_puff(get_parent(), global_position, puff_r, puff_col, 0.28, 0.6)
		elif kind == Kind.FLAME or kind == Kind.INCENDIARY:
			_smoke_timer += delta
			if _smoke_timer >= 0.07:
				_smoke_timer = 0.0
				ShooterVFX.spawn_smoke_puff(get_parent(), global_position, 0.24, Color(1.0, 0.35, 0.06, 0.52), 0.26, 2.2)
		elif kind == Kind.SAWBLADE:
			_smoke_timer += delta
			if _smoke_timer >= 0.06:
				_smoke_timer = 0.0
				ShooterVFX.spawn_smoke_puff(get_parent(), global_position, 0.11, Color(1.0, 0.65, 0.2, 0.45), 0.18, 0.3)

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
		var is_direct_detonate := kind in [Kind.ROCKET, Kind.MICRO_ROCKET, Kind.PLASMA_BOLT, Kind.FLAME, Kind.BLACK_HOLE, Kind.BFG_ORB, Kind.INCENDIARY]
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
			var bounce_damp := 0.92 if kind == Kind.SAWBLADE else 0.56
			velocity = velocity.bounce(normal) * bounce_damp
			if kind == Kind.SAWBLADE:
				if DisplayServer.get_name() != "headless":
					ShooterVFX.spawn_impact_sparks(get_parent(), global_position, normal, Color(1.0, 0.72, 0.2), 6)
					SoundFX.play_3d(get_parent(), "ricochet", global_position, -2.0, 0.12, 110.0)
			else:
				if velocity.length() < 2.2:
					velocity = Vector3.ZERO
					gravity = 0.0
				SoundFX.play_3d(get_parent(), "bounce", global_position, -6.0, 0.12, 50.0)
			return
		else:
			if kind == Kind.GRENADE_SHELL or kind == Kind.SAWBLADE:
				detonate()
				return
			velocity = Vector3.ZERO
			gravity = 0.0
			return

	global_position = to_pos
	if (kind == Kind.ROCKET or kind == Kind.MICRO_ROCKET or kind == Kind.PLASMA_BOLT) and velocity.length() > 0.2:
		look_at(global_position + velocity.normalized(), Vector3.UP)
	elif kind == Kind.SAWBLADE:
		rotate_y(delta * 34.0)
	elif kind == Kind.BLACK_HOLE or kind == Kind.BFG_ORB:
		rotate_y(delta * 8.0)
		rotate_x(delta * 5.0)
	elif kind != Kind.FLAME:
		rotate_x(delta * 6.0)
		rotate_y(delta * 4.5)

func _pulse_black_hole() -> void:
	if DisplayServer.get_name() != "headless" and get_parent() != null:
		ShooterVFX.spawn_shockwave(get_parent(), global_position, 4.5, Color(0.75, 0.22, 1.0))
	if not is_authority_sim:
		return
	var pull_radius := 14.5
	var r2 := pull_radius * pull_radius
	if Game.players != null:
		for node in Game.players.get_children():
			if not (node is Player):
				continue
			var p: Player = node
			if p.dead or p.spawning or p.in_vehicle or p.peer_id == shooter_id or Game.is_friendly(shooter_id, p.peer_id):
				continue
			var center := p.global_position + Vector3.UP * 0.5
			var to_orb := global_position - center
			var d2 := to_orb.length_squared()
			if d2 < r2 and d2 > 0.64:
				var strength := lerpf(16.0, 7.0, sqrt(d2) / pull_radius)
				var pull_dir := (to_orb.normalized() + Vector3.UP * 0.28).normalized()
				Game.server_apply_knockback(p.peer_id, pull_dir * strength)

func _pulse_bfg_tendrils() -> void:
	var zap_radius := 20.0
	var r2 := zap_radius * zap_radius
	var zaps_left := 2
	var parent := get_parent()
	if Game.players != null:
		for node in Game.players.get_children():
			if zaps_left <= 0:
				break
			if not (node is Player):
				continue
			var p: Player = node
			if p.dead or p.spawning or p.in_vehicle or p.peer_id == shooter_id or Game.is_friendly(shooter_id, p.peer_id):
				continue
			var center := p.global_position + Vector3.UP * 0.5
			if global_position.distance_squared_to(center) <= r2:
				zaps_left -= 1
				if DisplayServer.get_name() != "headless" and parent != null:
					ShooterVFX.spawn_lightning_arc(parent, global_position, center, Color(0.28, 1.0, 0.42), 5, 0.18)
				if is_authority_sim:
					Game.server_damage_player(p.peer_id, 22.0, shooter_id, weapon_label, false)

	if zaps_left > 0:
		for veh in get_tree().get_nodes_in_group("vehicles"):
			if zaps_left <= 0:
				break
			if veh is Vehicle and not veh.destroyed and veh.driver_id != shooter_id and not Game.is_friendly(shooter_id, veh.driver_id):
				var vpos: Vector3 = veh.global_position + Vector3.UP * 1.1
				if global_position.distance_squared_to(vpos) <= r2:
					zaps_left -= 1
					if DisplayServer.get_name() != "headless" and parent != null:
						ShooterVFX.spawn_lightning_arc(parent, global_position, vpos, Color(0.28, 1.0, 0.42), 5, 0.18)
					if is_authority_sim:
						Game.server_damage_vehicle(veh.vehicle_id, 32.0, shooter_id, weapon_label)

func detonate_at(exact_pos: Vector3) -> void:
	if _detonated:
		return
	global_position = exact_pos
	detonate()

func detonate() -> void:
	if _detonated:
		return
	_detonated = true
	var parent := get_parent()
	if parent == null:
		queue_free()
		return

	if DisplayServer.get_name() != "headless":
		if kind == Kind.FLAME:
			ShooterVFX.spawn_smoke_puff(parent, global_position, 0.65, Color(1.0, 0.42, 0.05, 0.72), 0.36, 3.0)
			ShooterVFX.spawn_impact_sparks(parent, global_position, Vector3.UP, Color(1.0, 0.75, 0.15), 3)
		elif kind == Kind.PLASMA_BOLT:
			ShooterVFX.spawn_shockwave(parent, global_position, blast_radius, core_color)
			ShooterVFX.spawn_impact_sparks(parent, global_position, Vector3.UP, core_color, 5)
			SoundFX.play_3d(parent, "plasma", global_position, -5.0, 0.14, 95.0)
		elif kind == Kind.SAWBLADE:
			ShooterVFX.spawn_impact_sparks(parent, global_position, Vector3.UP, Color(1.0, 0.65, 0.15), 10)
			ShooterVFX.spawn_shockwave(parent, global_position, blast_radius, core_color)
			SoundFX.play_3d(parent, "ricochet", global_position, 1.0, 0.1, 140.0)
		elif kind == Kind.IMPULSE:
			ShooterVFX.spawn_shockwave(parent, global_position, blast_radius, core_color)
			ShooterVFX.spawn_impact_sparks(parent, global_position, Vector3.UP, core_color, 10)
			SoundFX.play_3d(parent, "impulse", global_position, 2.0, 0.08, 190.0)
		elif kind == Kind.BLACK_HOLE or kind == Kind.VORTEX_GRENADE:
			ShooterVFX.spawn_explosion(parent, global_position, blast_radius, core_color)
			ShooterVFX.spawn_shockwave(parent, global_position, blast_radius * 1.15, Color(0.95, 0.35, 1.0))
			SoundFX.play_3d(parent, "vortex", global_position, 2.5, 0.08, 220.0)
		elif kind == Kind.BFG_ORB:
			ShooterVFX.spawn_explosion(parent, global_position, blast_radius, core_color)
			ShooterVFX.spawn_shockwave(parent, global_position, blast_radius * 1.3, Color(0.45, 1.0, 0.55))
			SoundFX.play_3d(parent, "explosion", global_position, 3.5, 0.08, 260.0)
			SoundFX.play_3d(parent, "bfg", global_position, 1.0, 0.06, 260.0)
		else:
			ShooterVFX.spawn_explosion(parent, global_position, blast_radius, core_color)
			SoundFX.play_3d(parent, "explosion", global_position, 2.0 if blast_radius >= 10.0 else -2.0, 0.12, 220.0)

	if is_authority_sim:
		Game.server_notify_projectile_detonated(proj_id, global_position, kind)
		var self_mult := 0.0 if kind == Kind.IMPULSE else (0.15 if (kind == Kind.FLAME or kind == Kind.INCENDIARY) else 0.35)
		Game.apply_explosion_damage(global_position, blast_radius, damage, knockback, shooter_id, weapon_label, self_mult)
	else:
		Game.unregister_projectile(proj_id)

	# Deterministic cluster bomblet split across server & all clients!
	if kind == Kind.CLUSTER:
		var spec := WeaponDB.get_grenade(WeaponDB.GrenadeId.CLUSTER)
		var count: int = spec.get("bomblets", 5)
		var crng := RandomNumberGenerator.new()
		crng.seed = rng_seed if rng_seed != 0 else 20261206
		for i in range(count):
			var ang := i * TAU / float(count) + crng.randf_range(-0.25, 0.25)
			var b_dir := Vector3(cos(ang) * 0.75, crng.randf_range(0.65, 1.15), sin(ang) * 0.75).normalized()
			var b_speed := crng.randf_range(11.0, 17.0)
			var b_fuse := crng.randf_range(0.65, 1.15)
			var bomblet := ShooterProjectile.new()
			bomblet.setup(
				Kind.CLUSTER_BOMBLET,
				global_position + Vector3.UP * 0.6,
				b_dir,
				b_speed,
				shooter_id,
				spec.get("bomblet_damage", 60.0),
				spec.get("bomblet_radius", 8.0),
				22.0,
				"Cluster",
				is_authority_sim
			)
			bomblet.fuse = b_fuse
			parent.add_child(bomblet)
	elif kind == Kind.INCENDIARY:
		# Deterministic thermite fire-burst spreading 6 blazing flames!
		var spec := WeaponDB.get_grenade(WeaponDB.GrenadeId.INCENDIARY)
		var count: int = spec.get("flames", 6)
		var crng := RandomNumberGenerator.new()
		crng.seed = rng_seed if rng_seed != 0 else 20261207
		for i in range(count):
			var ang := i * TAU / float(count) + crng.randf_range(-0.2, 0.2)
			var f_dir := Vector3(cos(ang), crng.randf_range(0.18, 0.45), sin(ang)).normalized()
			var flame := ShooterProjectile.new()
			flame.setup(
				Kind.FLAME,
				global_position + Vector3.UP * 0.45,
				f_dir,
				crng.randf_range(9.0, 15.0),
				shooter_id,
				spec.get("flame_damage", 28.0),
				spec.get("flame_radius", 5.5),
				6.0,
				"Thermite",
				is_authority_sim
			)
			flame.fuse = crng.randf_range(0.85, 1.35)
			parent.add_child(flame)

	queue_free()
