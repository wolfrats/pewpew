class_name ShooterVFX
extends RefCounted

static var screen_shake: float = 0.0

const MAX_ACTIVE_PARTICLES: int = 96
const MAX_DYNAMIC_LIGHTS: int = 5
const SPARK_CULL_DIST_SQ: float = 125.0 * 125.0
const SMOKE_CULL_DIST_SQ: float = 115.0 * 115.0
const FLASH_LIGHT_DIST_SQ: float = 42.0 * 42.0

static var _unit_cyl: CylinderMesh = null
static var _unit_sph: SphereMesh = null
static var _unit_sph_low: SphereMesh = null
static var _unit_box: BoxMesh = null
static var _unit_torus: TorusMesh = null
static var _shared_mat: ShaderMaterial = null
static var _driver: _VFXDriver = null


class _VFXDriver extends Node:
	# Compact arrays of active managed visual effects driven in a single _process loop
	# (eliminates per-shot SceneTreeTween and StandardMaterial3D allocations).
	var entries: Array[Dictionary] = []
	var particle_count: int = 0
	var light_count: int = 0

	func _process(delta: float) -> void:
		if entries.is_empty():
			return
		var i := entries.size() - 1
		while i >= 0:
			var e: Dictionary = entries[i]
			var node: Node3D = e["node"]
			if node == null or not is_instance_valid(node):
				_release_counts(e)
				entries.remove_at(i)
				i -= 1
				continue
			var t: float = float(e["t"]) + delta
			var dur: float = float(e["dur"])
			if t >= dur:
				_release_counts(e)
				node.queue_free()
				entries.remove_at(i)
				i -= 1
				continue
			e["t"] = t
			var u := clampf(t / dur, 0.0, 1.0)
			var kind: int = e["kind"]
			if kind == 0:
				# Fade-only mesh (tracer / lightning segment)
				var col: Color = e["col"]
				col.a = e["a0"] * (1.0 - u)
				(node as MeshInstance3D).set_instance_shader_parameter(&"tint_color", col)
			elif kind == 1:
				# Scale + color fade mesh (muzzle flash, smoke, fireball, shockwave ring)
				var ease_u := 1.0 - (1.0 - u) * (1.0 - u)
				node.scale = (e["s0"] as Vector3).lerp(e["s1"] as Vector3, ease_u)
				if e.has("vel"):
					node.position += (e["vel"] as Vector3) * delta
				var col: Color = (e["c0"] as Color).lerp(e["c1"] as Color, u)
				(node as MeshInstance3D).set_instance_shader_parameter(&"tint_color", col)
			elif kind == 2:
				# Moving / shrinking particle (spark, debris chunk)
				var ease_u := 1.0 - (1.0 - u) * (1.0 - u)
				node.position = (e["p0"] as Vector3).lerp(e["p1"] as Vector3, ease_u)
				node.scale = (e["s0"] as Vector3) * (1.0 - u)
				if e.has("spin"):
					node.rotation += (e["spin"] as Vector3) * delta
				var col: Color = e["col"]
				col.a = e["a0"] * (1.0 - u)
				(node as MeshInstance3D).set_instance_shader_parameter(&"tint_color", col)
			elif kind == 3:
				# Fading OmniLight3D
				(node as OmniLight3D).light_energy = float(e["e0"]) * (1.0 - u)
			elif kind == 4:
				# Floating Label3D damage number
				var ease_u := 1.0 - (1.0 - u) * (1.0 - u)
				node.global_position.y = float(e["y0"]) + 2.4 * ease_u
				(node as Label3D).modulate.a = 1.0 - u
			i -= 1

	func _release_counts(e: Dictionary) -> void:
		if e.get("is_particle", false):
			particle_count = maxi(particle_count - 1, 0)
		if e.get("is_light", false):
			light_count = maxi(light_count - 1, 0)


static func _ensure_resources() -> void:
	if _unit_cyl != null:
		return
	_unit_cyl = CylinderMesh.new()
	_unit_cyl.top_radius = 1.0
	_unit_cyl.bottom_radius = 1.0
	_unit_cyl.height = 1.0
	_unit_cyl.radial_segments = 6

	_unit_sph = SphereMesh.new()
	_unit_sph.radius = 1.0
	_unit_sph.height = 2.0
	_unit_sph.radial_segments = 12
	_unit_sph.rings = 6

	_unit_sph_low = SphereMesh.new()
	_unit_sph_low.radius = 1.0
	_unit_sph_low.height = 2.0
	_unit_sph_low.radial_segments = 6
	_unit_sph_low.rings = 4

	_unit_box = BoxMesh.new()
	_unit_box.size = Vector3.ONE

	_unit_torus = TorusMesh.new()
	_unit_torus.inner_radius = 0.75
	_unit_torus.outer_radius = 1.0
	_unit_torus.rings = 14
	_unit_torus.ring_segments = 6

	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back;
instance uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
instance uniform float brightness = 1.0;
void fragment() {
	ALBEDO = tint_color.rgb * brightness;
	ALPHA = tint_color.a;
}
"""
	_shared_mat = ShaderMaterial.new()
	_shared_mat.shader = sh


static func _get_driver(parent: Node) -> _VFXDriver:
	if _driver != null and is_instance_valid(_driver) and _driver.is_inside_tree():
		return _driver
	var host := Game.map if (Game.map != null and is_instance_valid(Game.map)) else parent
	_driver = _VFXDriver.new()
	_driver.name = "VFXDriver"
	host.add_child(_driver)
	return _driver


static func _camera_dist_sq(parent: Node, pos: Vector3) -> float:
	var vp := parent.get_viewport()
	if vp == null:
		return 0.0
	var cam := vp.get_camera_3d()
	if cam == null:
		return 0.0
	return cam.global_position.distance_squared_to(pos)


static func _make_vfx_mesh(mesh: Mesh, color: Color, brightness: float = 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _shared_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_instance_shader_parameter(&"tint_color", color)
	mi.set_instance_shader_parameter(&"brightness", brightness)
	return mi


static func add_screen_shake(amount: float) -> void:
	screen_shake = clampf(screen_shake + amount, 0.0, 2.2)


static func spawn_tracer(parent: Node, from_pos: Vector3, to_pos: Vector3, color: Color = Color(1.0, 0.9, 0.45), radius: float = 0.032, duration: float = 0.07) -> void:
	if parent == null or not is_instance_valid(parent) or DisplayServer.get_name() == "headless":
		return
	var dist := from_pos.distance_to(to_pos)
	if dist < 0.15:
		return
	_ensure_resources()
	var drv := _get_driver(parent)
	var col := Color(color.r, color.g, color.b, 0.92)
	var beam := _make_vfx_mesh(_unit_cyl, col, 2.4)
	parent.add_child(beam)

	var mid := (from_pos + to_pos) * 0.5
	var dir := (to_pos - from_pos) / dist
	beam.global_position = mid
	var rot_basis: Basis
	if absf(dir.dot(Vector3.UP)) > 0.99:
		rot_basis = Basis.looking_at(dir, Vector3.RIGHT) * Basis(Vector3.RIGHT, PI * 0.5)
	else:
		rot_basis = Basis.looking_at(dir, Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5)
	beam.basis = rot_basis.scaled_local(Vector3(radius, dist, radius))

	drv.entries.append({
		"node": beam,
		"kind": 0,
		"t": 0.0,
		"dur": duration,
		"col": col,
		"a0": 0.92,
	})


static func spawn_lightning_arc(parent: Node, from_pos: Vector3, to_pos: Vector3, color: Color = Color(0.35, 0.85, 1.0), segments: int = 6, duration: float = 0.14) -> void:
	if parent == null or not is_instance_valid(parent) or DisplayServer.get_name() == "headless":
		return
	var dist := from_pos.distance_to(to_pos)
	if dist < 0.2:
		return
	var seg_count := clampi(segments, 2, 7)
	var dir := (to_pos - from_pos) / dist
	var side_a := dir.cross(Vector3.UP)
	if side_a.length_squared() < 0.01:
		side_a = dir.cross(Vector3.RIGHT)
	side_a = side_a.normalized()
	var side_b := dir.cross(side_a).normalized()
	var jitter_amp := clampf(dist * 0.07, 0.18, 1.35)

	var prev := from_pos
	for i in range(1, seg_count + 1):
		var frac := float(i) / float(seg_count)
		var pt := from_pos.lerp(to_pos, frac)
		if i < seg_count:
			pt += side_a * randf_range(-jitter_amp, jitter_amp) + side_b * randf_range(-jitter_amp, jitter_amp)
		spawn_tracer(parent, prev, pt, color, 0.055, duration)
		prev = pt


static func spawn_muzzle_flash(parent: Node, pos: Vector3, color: Color = Color(1.0, 0.78, 0.25), scale_mul: float = 1.0) -> void:
	if parent == null or not is_instance_valid(parent) or DisplayServer.get_name() == "headless":
		return
	var d2 := _camera_dist_sq(parent, pos)
	if d2 > SPARK_CULL_DIST_SQ * 2.2:
		return
	_ensure_resources()
	var drv := _get_driver(parent)
	var col0 := Color(color.r, color.g, color.b, 0.95)
	var col1 := Color(color.r, color.g, color.b, 0.0)
	var mi := _make_vfx_mesh(_unit_sph_low, col0, 2.2)
	parent.add_child(mi)
	mi.global_position = pos
	var r0 := 0.22 * scale_mul
	mi.scale = Vector3.ONE * r0
	drv.entries.append({
		"node": mi,
		"kind": 1,
		"t": 0.0,
		"dur": 0.06,
		"s0": Vector3.ONE * r0,
		"s1": Vector3.ONE * (r0 * 1.9),
		"c0": col0,
		"c1": col1,
	})

	if d2 <= FLASH_LIGHT_DIST_SQ and drv.light_count < MAX_DYNAMIC_LIGHTS:
		var light := OmniLight3D.new()
		light.light_color = color
		light.light_energy = 3.5 * scale_mul
		light.omni_range = 7.5 * scale_mul
		light.shadow_enabled = false
		parent.add_child(light)
		light.global_position = pos
		drv.light_count += 1
		drv.entries.append({
			"node": light,
			"kind": 3,
			"t": 0.0,
			"dur": 0.06,
			"e0": light.light_energy,
			"is_light": true,
		})


static func spawn_smoke_puff(parent: Node, pos: Vector3, start_radius: float = 0.18, color: Color = Color(0.85, 0.72, 0.55, 0.55), duration: float = 0.30, rise_speed: float = 0.8) -> void:
	if parent == null or not is_instance_valid(parent) or DisplayServer.get_name() == "headless":
		return
	if _camera_dist_sq(parent, pos) > SMOKE_CULL_DIST_SQ:
		return
	_ensure_resources()
	var drv := _get_driver(parent)
	if drv.particle_count >= MAX_ACTIVE_PARTICLES:
		return
	var puff := _make_vfx_mesh(_unit_sph_low, color, 1.0)
	parent.add_child(puff)
	puff.global_position = pos
	var s0 := Vector3.ONE * start_radius
	puff.scale = s0
	var c1 := Color(color.r, color.g, color.b, 0.0)
	drv.particle_count += 1
	drv.entries.append({
		"node": puff,
		"kind": 1,
		"t": 0.0,
		"dur": duration,
		"s0": s0,
		"s1": s0 * 2.6,
		"c0": color,
		"c1": c1,
		"vel": Vector3(0.0, rise_speed, 0.0),
		"is_particle": true,
	})


static func spawn_impact_sparks(parent: Node, pos: Vector3, normal: Vector3, color: Color = Color(1.0, 0.85, 0.35), count: int = 5) -> void:
	if parent == null or not is_instance_valid(parent) or DisplayServer.get_name() == "headless":
		return
	if _camera_dist_sq(parent, pos) > SPARK_CULL_DIST_SQ:
		return
	_ensure_resources()
	var drv := _get_driver(parent)
	var budget := MAX_ACTIVE_PARTICLES - drv.particle_count
	if budget <= 0:
		return
	var actual := mini(count, budget)
	var col := Color(color.r, color.g, color.b, 0.95)
	for _i in range(actual):
		var sp := _make_vfx_mesh(_unit_box, col, 1.8)
		parent.add_child(sp)
		sp.global_position = pos
		sp.scale = Vector3.ONE * 0.14
		var v := (normal + Vector3(randf_range(-0.9, 0.9), randf_range(-0.4, 1.0), randf_range(-0.9, 0.9))).normalized() * randf_range(1.2, 4.0)
		drv.particle_count += 1
		drv.entries.append({
			"node": sp,
			"kind": 2,
			"t": 0.0,
			"dur": 0.22,
			"p0": pos,
			"p1": pos + v,
			"s0": Vector3.ONE * 0.14,
			"col": col,
			"a0": 0.95,
			"is_particle": true,
		})


static func spawn_shockwave(parent: Node, pos: Vector3, radius: float = 10.0, color: Color = Color(0.25, 0.88, 1.0)) -> void:
	if parent == null or not is_instance_valid(parent) or DisplayServer.get_name() == "headless":
		return
	_ensure_resources()
	var drv := _get_driver(parent)
	var c0 := Color(color.r, color.g, color.b, 0.9)
	var c1 := Color(color.r, color.g, color.b, 0.0)
	var ring := _make_vfx_mesh(_unit_torus, c0, 2.5)
	parent.add_child(ring)
	ring.global_position = pos
	ring.scale = Vector3(0.5, 0.35, 0.5)
	drv.entries.append({
		"node": ring,
		"kind": 1,
		"t": 0.0,
		"dur": 0.34,
		"s0": Vector3(0.5, 0.35, 0.5),
		"s1": Vector3(radius * 1.45, 0.45, radius * 1.45),
		"c0": c0,
		"c1": c1,
	})


static func spawn_explosion(parent: Node, pos: Vector3, radius: float = 10.0, core_color: Color = Color(1.0, 0.45, 0.08)) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	# Apply camera shake based on distance to active camera
	var cam := parent.get_viewport().get_camera_3d()
	if cam:
		var dist := cam.global_position.distance_to(pos)
		var shake := clampf((1.0 - dist / (radius * 7.5)) * (radius / 8.0), 0.0, 1.5)
		if shake > 0.02:
			add_screen_shake(shake)

	if DisplayServer.get_name() == "headless":
		return

	_ensure_resources()
	var drv := _get_driver(parent)

	# 1. Inner bright fireball
	var fire_c0 := Color(1.0, 0.92, 0.45, 0.95)
	var fire_c1 := Color(core_color.r, core_color.g * 0.4, 0.05, 0.0)
	var fire := _make_vfx_mesh(_unit_sph, fire_c0, 2.4)
	parent.add_child(fire)
	fire.global_position = pos
	fire.scale = Vector3.ONE * 0.5
	drv.entries.append({
		"node": fire,
		"kind": 1,
		"t": 0.0,
		"dur": 0.32,
		"s0": Vector3.ONE * 0.5,
		"s1": Vector3.ONE * (radius * 0.65),
		"c0": fire_c0,
		"c1": fire_c1,
	})

	# 2. Outer blast cloud
	var cloud_c0 := Color(core_color.r, core_color.g, core_color.b, 0.72)
	var cloud_c1 := Color(0.15, 0.12, 0.12, 0.0)
	var cloud := _make_vfx_mesh(_unit_sph, cloud_c0, 1.5)
	parent.add_child(cloud)
	cloud.global_position = pos
	cloud.scale = Vector3.ONE * 0.6
	drv.entries.append({
		"node": cloud,
		"kind": 1,
		"t": 0.0,
		"dur": 0.52,
		"s0": Vector3.ONE * 0.6,
		"s1": Vector3.ONE * (radius * 0.95),
		"c0": cloud_c0,
		"c1": cloud_c1,
	})

	# 3. Expanding shockwave ring
	spawn_shockwave(parent, pos, radius, Color(1.0, 0.85, 0.55))

	# 4. Bright flash light (budgeted so overlapping explosions don't stall Forward+ clustering)
	if drv.light_count < MAX_DYNAMIC_LIGHTS:
		var light := OmniLight3D.new()
		light.light_color = core_color
		light.light_energy = 10.0
		light.omni_range = radius * 2.6
		light.shadow_enabled = false
		parent.add_child(light)
		light.global_position = pos
		drv.light_count += 1
		drv.entries.append({
			"node": light,
			"kind": 3,
			"t": 0.0,
			"dur": 0.35,
			"e0": 10.0,
			"is_light": true,
		})

	# 5. Flying fiery debris chunks + smoke puffs (distance-aware & capped)
	if _camera_dist_sq(parent, pos) <= SPARK_CULL_DIST_SQ * 2.5:
		var chunk_size := clampf(radius * 0.08, 0.24, 0.62)
		var chunk_col := core_color.lightened(0.25)
		chunk_col.a = 0.95
		var debris_count := mini(8, maxi(0, MAX_ACTIVE_PARTICLES - drv.particle_count))
		for _i in range(debris_count):
			var debris := _make_vfx_mesh(_unit_box, chunk_col, 1.7)
			parent.add_child(debris)
			debris.global_position = pos
			debris.scale = Vector3.ONE * chunk_size
			var dir := Vector3(randf_range(-1.0, 1.0), randf_range(0.25, 1.3), randf_range(-1.0, 1.0)).normalized()
			var target := pos + dir * randf_range(radius * 0.7, radius * 1.8)
			drv.particle_count += 1
			drv.entries.append({
				"node": debris,
				"kind": 2,
				"t": 0.0,
				"dur": 0.55,
				"p0": pos,
				"p1": target,
				"s0": Vector3.ONE * chunk_size,
				"spin": Vector3(randf_range(-8.0, 8.0), randf_range(-8.0, 8.0), randf_range(-8.0, 8.0)),
				"col": chunk_col,
				"a0": 0.95,
				"is_particle": true,
			})

		var smoke_c0 := Color(0.16, 0.15, 0.14, 0.65)
		var smoke_c1 := Color(0.16, 0.15, 0.14, 0.0)
		var smoke_count := mini(3, maxi(0, MAX_ACTIVE_PARTICLES - drv.particle_count))
		for _i in range(smoke_count):
			var puff := _make_vfx_mesh(_unit_sph_low, smoke_c0, 1.0)
			parent.add_child(puff)
			puff.global_position = pos + Vector3(randf_range(-1.0, 1.0), randf_range(0.0, 1.0), randf_range(-1.0, 1.0)) * (radius * 0.25)
			var s0 := Vector3.ONE * (radius * 0.2)
			puff.scale = s0
			drv.particle_count += 1
			drv.entries.append({
				"node": puff,
				"kind": 1,
				"t": 0.0,
				"dur": 0.75,
				"s0": s0,
				"s1": Vector3.ONE * (radius * 0.55),
				"c0": smoke_c0,
				"c1": smoke_c1,
				"vel": Vector3(0.0, randf_range(3.5, 8.0), 0.0),
				"is_particle": true,
			})


static func spawn_damage_number(parent: Node, pos: Vector3, amount: float, is_crit: bool = false, label_prefix: String = "") -> void:
	if parent == null or not is_instance_valid(parent) or DisplayServer.get_name() == "headless":
		return
	var drv := _get_driver(parent)
	var lbl := Label3D.new()
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.font_size = 76 if is_crit else 52
	lbl.outline_size = 10
	lbl.text = "%s-%d" % [label_prefix, int(round(amount))]
	lbl.modulate = Color(1.0, 0.9, 0.1) if is_crit else Color(1.0, 0.32, 0.22)
	parent.add_child(lbl)
	lbl.global_position = pos + Vector3(randf_range(-0.5, 0.5), 1.4, randf_range(-0.5, 0.5))
	drv.entries.append({
		"node": lbl,
		"kind": 4,
		"t": 0.0,
		"dur": 0.72,
		"y0": lbl.global_position.y,
	})
