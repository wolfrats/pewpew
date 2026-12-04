class_name ShooterVFX
extends RefCounted

static var screen_shake: float = 0.0

static func add_screen_shake(amount: float) -> void:
	screen_shake = clampf(screen_shake + amount, 0.0, 2.2)

static func spawn_tracer(parent: Node, from_pos: Vector3, to_pos: Vector3, color: Color = Color(1.0, 0.9, 0.45), radius: float = 0.032, duration: float = 0.07) -> void:
	if parent == null or not is_instance_valid(parent) or DisplayServer.get_name() == "headless":
		return
	var dist := from_pos.distance_to(to_pos)
	if dist < 0.15:
		return
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = dist
	cyl.radial_segments = 6
	beam.mesh = cyl

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color.r, color.g, color.b, 0.92)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 3.5
	beam.material_override = mat

	parent.add_child(beam)
	var mid := (from_pos + to_pos) * 0.5
	var dir := (to_pos - from_pos).normalized()
	beam.global_position = mid
	if absf(dir.dot(Vector3.UP)) > 0.99:
		beam.basis = Basis.looking_at(dir, Vector3.RIGHT) * Basis(Vector3.RIGHT, PI * 0.5)
	else:
		beam.basis = Basis.looking_at(dir, Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5)

	var tw := beam.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, duration)
	tw.tween_callback(beam.queue_free)

static func spawn_muzzle_flash(parent: Node, pos: Vector3, color: Color = Color(1.0, 0.78, 0.25), scale_mul: float = 1.0) -> void:
	if parent == null or not is_instance_valid(parent) or DisplayServer.get_name() == "headless":
		return
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = pos

	var mi := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.22 * scale_mul
	sph.height = 0.44 * scale_mul
	sph.radial_segments = 8
	sph.rings = 4
	mi.mesh = sph
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	mi.material_override = mat
	root.add_child(mi)

	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 4.0 * scale_mul
	light.omni_range = 8.0 * scale_mul
	root.add_child(light)

	var tw := root.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * 1.9, 0.055)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.06)
	tw.tween_property(light, "light_energy", 0.0, 0.06)
	tw.chain().tween_callback(root.queue_free)

static func spawn_impact_sparks(parent: Node, pos: Vector3, normal: Vector3, color: Color = Color(1.0, 0.85, 0.35), count: int = 6) -> void:
	if parent == null or not is_instance_valid(parent) or DisplayServer.get_name() == "headless":
		return
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = pos

	var box := BoxMesh.new()
	box.size = Vector3.ONE * 0.14
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color

	var tw := root.create_tween()
	tw.set_parallel(true)
	for i in range(count):
		var sp := MeshInstance3D.new()
		sp.mesh = box
		sp.material_override = mat
		root.add_child(sp)
		var v := (normal + Vector3(randf_range(-0.9, 0.9), randf_range(-0.4, 1.0), randf_range(-0.9, 0.9))).normalized() * randf_range(1.2, 4.0)
		tw.tween_property(sp, "position", v, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(sp, "scale", Vector3.ZERO, 0.24)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.24)
	tw.chain().tween_callback(root.queue_free)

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

	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = pos

	# 1. Inner bright fireball
	var fire := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 1.0
	sph.height = 2.0
	sph.radial_segments = 14
	sph.rings = 8
	fire.mesh = sph
	var fire_mat := StandardMaterial3D.new()
	fire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fire_mat.albedo_color = Color(1.0, 0.92, 0.45, 0.95)
	fire.material_override = fire_mat
	root.add_child(fire)

	# 2. Outer orange-red blast cloud
	var cloud := MeshInstance3D.new()
	cloud.mesh = sph
	var cloud_mat := StandardMaterial3D.new()
	cloud_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cloud_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cloud_mat.albedo_color = Color(core_color.r, core_color.g, core_color.b, 0.72)
	cloud.material_override = cloud_mat
	root.add_child(cloud)

	# 3. Expanding shockwave ring
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.75
	torus.outer_radius = 1.0
	torus.rings = 16
	torus.ring_segments = 8
	ring.mesh = torus
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.albedo_color = Color(1.0, 0.85, 0.55, 0.85)
	ring.material_override = ring_mat
	root.add_child(ring)

	# 4. Bright flash light
	var light := OmniLight3D.new()
	light.light_color = core_color
	light.light_energy = 12.0
	light.omni_range = radius * 3.0
	root.add_child(light)

	# 5. Flying fiery debris chunks + smoke puffs
	var chunk_mesh := BoxMesh.new()
	chunk_mesh.size = Vector3.ONE * clampf(radius * 0.08, 0.25, 0.65)
	var chunk_mat := StandardMaterial3D.new()
	chunk_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	chunk_mat.albedo_color = core_color.lightened(0.25)

	var smoke_mat := StandardMaterial3D.new()
	smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_mat.albedo_color = Color(0.16, 0.15, 0.14, 0.7)

	var tw := root.create_tween()
	tw.set_parallel(true)

	tw.tween_property(fire, "scale", Vector3.ONE * (radius * 0.65), 0.22).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(fire_mat, "albedo_color", Color(core_color.r, core_color.g * 0.4, 0.05, 0.0), 0.35)

	tw.tween_property(cloud, "scale", Vector3.ONE * (radius * 0.95), 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(cloud_mat, "albedo_color", Color(0.15, 0.12, 0.12, 0.0), 0.55)

	tw.tween_property(ring, "scale", Vector3(radius * 1.45, 0.4, radius * 1.45), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring_mat, "albedo_color:a", 0.0, 0.35)

	tw.tween_property(light, "light_energy", 0.0, 0.38)

	for i in range(12):
		var debris := MeshInstance3D.new()
		debris.mesh = chunk_mesh
		debris.material_override = chunk_mat
		root.add_child(debris)
		var dir := Vector3(randf_range(-1.0, 1.0), randf_range(0.25, 1.3), randf_range(-1.0, 1.0)).normalized()
		var target := dir * randf_range(radius * 0.7, radius * 1.9)
		tw.tween_property(debris, "position", target, 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(debris, "rotation_degrees", Vector3(randf_range(-360, 360), randf_range(-360, 360), randf_range(-360, 360)), 0.6)
		tw.tween_property(debris, "scale", Vector3.ZERO, 0.6)

	for i in range(5):
		var puff := MeshInstance3D.new()
		puff.mesh = sph
		puff.material_override = smoke_mat
		puff.position = Vector3(randf_range(-1.0, 1.0), randf_range(0.0, 1.0), randf_range(-1.0, 1.0)) * (radius * 0.25)
		puff.scale = Vector3.ONE * (radius * 0.2)
		root.add_child(puff)
		tw.tween_property(puff, "position:y", puff.position.y + randf_range(3.0, 8.0), 0.85)
		tw.tween_property(puff, "scale", Vector3.ONE * (radius * 0.55), 0.85)
	tw.tween_property(smoke_mat, "albedo_color:a", 0.0, 0.85)

	tw.chain().tween_callback(root.queue_free)

static func spawn_damage_number(parent: Node, pos: Vector3, amount: float, is_crit: bool = false, label_prefix: String = "") -> void:
	if parent == null or not is_instance_valid(parent) or DisplayServer.get_name() == "headless":
		return
	var lbl := Label3D.new()
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.font_size = 76 if is_crit else 52
	lbl.outline_size = 10
	lbl.text = "%s-%d" % [label_prefix, int(round(amount))]
	lbl.modulate = Color(1.0, 0.9, 0.1) if is_crit else Color(1.0, 0.32, 0.22)
	parent.add_child(lbl)
	lbl.global_position = pos + Vector3(randf_range(-0.5, 0.5), 1.4, randf_range(-0.5, 0.5))

	var tw := lbl.create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "global_position:y", lbl.global_position.y + 2.4, 0.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.75)
	tw.chain().tween_callback(lbl.queue_free)
