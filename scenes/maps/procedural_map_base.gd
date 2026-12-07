class_name ProceduralMapBase
extends RefCounted

# Shared high-FPS procedural map builder using spatially-batched MultiMeshInstance3D
# visuals, cached shared Box/Cylinder meshes & physics shapes, JumpPads, HazardZones,
# accent lights, named landmarks, AI waypoints, and deterministic spawn/loot tables.

const SunScript := preload("res://scenes/sun.gd")
const BATCH_CELL_SIZE: float = 100.0

static var _mat_cache: Dictionary = {}
static var _unit_box_mesh: BoxMesh = null
static var _unit_cyl_meshes: Dictionary = {}
static var _box_shape_cache: Dictionary = {}
static var _cyl_shape_cache: Dictionary = {}

var _is_headless: bool = false
var _root: Node3D = null
var _world_body: StaticBody3D = null
var _visual_root: Node3D = null
var _pads_root: Node3D = null
var _hazards_root: Node3D = null
var _lights_root: Node3D = null
var _visual_batches: Dictionary = {}

var _landmarks: Array[Dictionary] = []
var _pickups: Array[Dictionary] = []
var _barrels: Array[Vector3] = []
var _ai_waypoints: Array[Vector3] = []
var _spawn_points: Array[Vector3] = []
var _team_spawns: Dictionary = {1: [], 2: []}
var _team_spawn_yaw: Dictionary = {1: 0.0, 2: PI}

func _init_map_root(map_node_name: String) -> void:
	_is_headless = DisplayServer.get_name() == "headless"

	_root = Node3D.new()
	_root.name = map_node_name

	_world_body = StaticBody3D.new()
	_world_body.name = "ArchitectureCollision"
	_world_body.collision_layer = 1
	_world_body.collision_mask = 0
	_root.add_child(_world_body)

	_visual_root = Node3D.new()
	_visual_root.name = "ArchitectureVisuals"
	_root.add_child(_visual_root)

	_pads_root = Node3D.new()
	_pads_root.name = "JumpPads"
	_root.add_child(_pads_root)

	_hazards_root = Node3D.new()
	_hazards_root.name = "Hazards"
	_root.add_child(_hazards_root)

	_lights_root = Node3D.new()
	_lights_root.name = "AccentLights"
	_root.add_child(_lights_root)

func _finalize_result(ground_height_fn: Callable = Callable()) -> Dictionary:
	_flush_visual_batches()
	return {
		"root": _root,
		"landmarks": _landmarks,
		"pickups": _pickups,
		"barrels": _barrels,
		"ai_waypoints": _ai_waypoints,
		"spawn_points": _spawn_points,
		"team_spawns": _team_spawns,
		"team_spawn_yaw": _team_spawn_yaw,
		"ground_height_fn": ground_height_fn,
	}

# ------------------------------------------------------------------------------
# Environment & Sky Setup
# ------------------------------------------------------------------------------

func _add_environment(
	sky_top: Color,
	sky_horizon: Color,
	ground_bottom: Color,
	ground_horizon: Color,
	sun_rot_deg: Vector3,
	sun_color: Color,
	sun_energy: float,
	ambient_color: Color = Color(0.25, 0.28, 0.35),
	ambient_energy: float = 0.55,
	fog_enabled: bool = false,
	fog_color: Color = Color(0.5, 0.5, 0.5),
	fog_density: float = 0.002
) -> void:
	if _is_headless:
		return

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = sky_top
	sky_mat.sky_horizon_color = sky_horizon
	sky_mat.ground_bottom_color = ground_bottom
	sky_mat.ground_horizon_color = ground_horizon
	sky_mat.sky_curve = 0.18
	sky_mat.ground_curve = 0.14

	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.65
	env.glow_bloom = 0.14
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = ambient_color
	env.ambient_light_energy = ambient_energy
	if fog_enabled:
		env.fog_enabled = true
		env.fog_light_color = fog_color
		env.fog_density = fog_density
		env.fog_sky_affect = 0.35

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	_root.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "DirectionalLight3D"
	sun.set_script(SunScript)
	sun.rotation_degrees = sun_rot_deg
	sun.light_color = sun_color
	sun.light_energy = sun_energy
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 320.0
	_root.add_child(sun)

func _add_world_boundary_walls(half_extent: float, height: float = 260.0) -> void:
	_add_world_boundary_box(half_extent, half_extent, height)

func _add_world_boundary_box(half_x: float, half_z: float, height: float = 260.0) -> void:
	var t := 8.0
	var cy := height * 0.35
	var wall_specs: Array = [
		[Vector3(0.0, cy, -half_z), Vector3(half_x * 2.0 + t * 2.0, height, t)],
		[Vector3(0.0, cy, half_z), Vector3(half_x * 2.0 + t * 2.0, height, t)],
		[Vector3(-half_x, cy, 0.0), Vector3(t, height, half_z * 2.0 + t * 2.0)],
		[Vector3(half_x, cy, 0.0), Vector3(t, height, half_z * 2.0 + t * 2.0)],
	]
	for ws in wall_specs:
		var col := CollisionShape3D.new()
		col.shape = _get_box_shape(ws[1])
		col.position = ws[0]
		_world_body.add_child(col)

# ------------------------------------------------------------------------------
# Material & Mesh/Shape Caches
# ------------------------------------------------------------------------------

static func _get_mat(col: Color, metallic: float, roughness: float, emission: Color = Color.BLACK, emission_energy: float = 0.0) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f|%s|%.2f" % [col.to_html(true), metallic, roughness, emission.to_html(true), emission_energy]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metallic
	m.roughness = roughness
	if emission_energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = emission_energy
	_mat_cache[key] = m
	return m

static func _qvec(v: Vector3) -> Vector3:
	return Vector3(snappedf(v.x, 0.05), snappedf(v.y, 0.05), snappedf(v.z, 0.05))

static func _get_unit_box_mesh() -> BoxMesh:
	if _unit_box_mesh == null:
		_unit_box_mesh = BoxMesh.new()
		_unit_box_mesh.size = Vector3.ONE
	return _unit_box_mesh

static func _get_box_shape(size: Vector3) -> BoxShape3D:
	var q := _qvec(size)
	if _box_shape_cache.has(q):
		return _box_shape_cache[q]
	var s := BoxShape3D.new()
	s.size = q
	_box_shape_cache[q] = s
	return s

static func _get_unit_cyl_mesh(segs: int = 12) -> CylinderMesh:
	var bucket := 16 if segs > 12 else (12 if segs > 8 else 8)
	if _unit_cyl_meshes.has(bucket):
		return _unit_cyl_meshes[bucket]
	var m := CylinderMesh.new()
	m.top_radius = 1.0
	m.bottom_radius = 1.0
	m.height = 1.0
	m.radial_segments = bucket
	_unit_cyl_meshes[bucket] = m
	return m

static func _get_cyl_shape(radius: float, height: float) -> CylinderShape3D:
	var key := "%.2f|%.2f" % [snappedf(radius, 0.05), snappedf(height, 0.05)]
	if _cyl_shape_cache.has(key):
		return _cyl_shape_cache[key]
	var s := CylinderShape3D.new()
	s.radius = radius
	s.height = height
	_cyl_shape_cache[key] = s
	return s

func _queue_visual(mesh: Mesh, mat: StandardMaterial3D, xf: Transform3D, cast_shadow: bool) -> void:
	var cx := int(floor(xf.origin.x / BATCH_CELL_SIZE))
	var cz := int(floor(xf.origin.z / BATCH_CELL_SIZE))
	var key := "%d|%d|%d|%d|%d" % [mesh.get_instance_id(), mat.get_instance_id(), 1 if cast_shadow else 0, cx, cz]
	if not _visual_batches.has(key):
		_visual_batches[key] = {
			"mesh": mesh,
			"mat": mat,
			"shadow": cast_shadow,
			"transforms": [],
		}
	_visual_batches[key]["transforms"].append(xf)

func _flush_visual_batches() -> void:
	if _is_headless or _visual_batches.is_empty():
		_visual_batches.clear()
		return
	for key in _visual_batches:
		var batch: Dictionary = _visual_batches[key]
		var xforms: Array = batch["transforms"]
		var count := xforms.size()
		if count == 0:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = batch["mesh"]
		mm.instance_count = count
		for i in range(count):
			mm.set_instance_transform(i, xforms[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = batch["mat"]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if batch["shadow"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visual_root.add_child(mmi)
	_visual_batches.clear()

# ------------------------------------------------------------------------------
# Geometry Primitives
# ------------------------------------------------------------------------------

func _add_box(center: Vector3, size: Vector3, mat: StandardMaterial3D, rot_deg: Vector3 = Vector3.ZERO, collide: bool = true, cast_shadow_override: int = -1) -> void:
	var basis := Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))
	var xf := Transform3D(basis, center)
	_add_box_xf(xf, size, mat, collide, cast_shadow_override)

func _add_box_xf(xf: Transform3D, size: Vector3, mat: StandardMaterial3D, collide: bool = true, cast_shadow_override: int = -1) -> void:
	if not _is_headless and mat != null:
		var cast_shadow := (collide and not mat.emission_enabled) if cast_shadow_override < 0 else (cast_shadow_override == 1)
		_queue_visual(_get_unit_box_mesh(), mat, xf.scaled_local(size), cast_shadow)
	if collide:
		var col := CollisionShape3D.new()
		col.shape = _get_box_shape(size)
		col.transform = xf
		_world_body.add_child(col)

func _add_cyl(center: Vector3, radius: float, height: float, mat: StandardMaterial3D, segs: int = 12, collide: bool = true, rot_deg: Vector3 = Vector3.ZERO, cast_shadow_override: int = -1) -> void:
	var basis := Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))
	var xf := Transform3D(basis, center)
	if not _is_headless and mat != null:
		var cast_shadow := (collide and not mat.emission_enabled) if cast_shadow_override < 0 else (cast_shadow_override == 1)
		_queue_visual(_get_unit_cyl_mesh(segs), mat, xf.scaled_local(Vector3(radius, height, radius)), cast_shadow)
	if collide:
		var col := CollisionShape3D.new()
		col.shape = _get_cyl_shape(radius, height)
		col.transform = xf
		_world_body.add_child(col)

func _add_slab(cx: float, top_y: float, cz: float, width: float, depth: float, thickness: float, mat: StandardMaterial3D) -> void:
	_add_box(Vector3(cx, top_y - thickness * 0.5, cz), Vector3(width, thickness, depth), mat, Vector3.ZERO, true)

func _add_pillar_range(x: float, z: float, bottom_y: float, top_y: float, width: float, depth: float, mat: StandardMaterial3D, collide: bool = true) -> void:
	var h := maxf(top_y - bottom_y, 0.5)
	_add_box(Vector3(x, bottom_y + h * 0.5, z), Vector3(width, h, depth), mat, Vector3.ZERO, collide)

func _add_ramp(from_pt: Vector3, to_pt: Vector3, width: float, thickness: float, mat: StandardMaterial3D, rail_mat: StandardMaterial3D = null, extend_start: float = 0.4) -> void:
	var raw_dir := to_pt - from_pt
	var raw_len := raw_dir.length()
	if raw_len < 0.2:
		return
	var forward := raw_dir / raw_len
	var p0 := from_pt - forward * extend_start
	var p1 := to_pt
	var total_len := p0.distance_to(p1)
	var mid := (p0 + p1) * 0.5

	var right := forward.cross(Vector3.UP)
	if right.length_squared() < 0.0001:
		right = Vector3.RIGHT
	else:
		right = right.normalized()
	var up_n := right.cross(forward).normalized()
	var basis := Basis(right, up_n, -forward)
	var center := mid - up_n * (thickness * 0.5)
	_add_box_xf(Transform3D(basis, center), Vector3(width, thickness, total_len), mat, true)

	if rail_mat != null:
		var rail_h := 0.85
		var rail_w := 0.24
		for side in [-1.0, 1.0]:
			var s_f: float = float(side)
			var r_center: Vector3 = mid + right * (s_f * (width * 0.5 - rail_w * 0.5)) + up_n * (rail_h * 0.5)
			_add_box_xf(Transform3D(basis, r_center), Vector3(rail_w, rail_h, total_len), rail_mat, true)

func _add_cover_edge(p_start: Vector3, p_end: Vector3, height: float, thickness: float, mat: StandardMaterial3D, gap_width: float = 0.0) -> void:
	var delta := p_end - p_start
	var total_len := delta.length()
	if total_len < 0.3:
		return
	var dir := delta / total_len
	var yaw := rad_to_deg(atan2(dir.x, dir.z))
	if gap_width > 0.2 and total_len > gap_width + 1.0:
		var seg_len := (total_len - gap_width) * 0.5
		var c1 := p_start + dir * (seg_len * 0.5) + Vector3.UP * (height * 0.5)
		var c2 := p_end - dir * (seg_len * 0.5) + Vector3.UP * (height * 0.5)
		_add_box(c1, Vector3(thickness, height, seg_len), mat, Vector3(0.0, yaw, 0.0), true)
		_add_box(c2, Vector3(thickness, height, seg_len), mat, Vector3(0.0, yaw, 0.0), true)
	else:
		var c := (p_start + p_end) * 0.5 + Vector3.UP * (height * 0.5)
		_add_box(c, Vector3(thickness, height, total_len), mat, Vector3(0.0, yaw, 0.0), true)

func _add_container(cx: float, floor_y: float, cz: float, sx: float, sy: float, sz: float, mat: StandardMaterial3D, inner_mat: StandardMaterial3D, hollow: bool, open_along_x: bool) -> void:
	if not hollow:
		_add_box(Vector3(cx, floor_y + sy * 0.5, cz), Vector3(sx, sy, sz), mat)
		return
	var wall_t := 0.35
	_add_box(Vector3(cx, floor_y + wall_t * 0.5, cz), Vector3(sx, wall_t, sz), inner_mat)
	_add_box(Vector3(cx, floor_y + sy - wall_t * 0.5, cz), Vector3(sx, wall_t, sz), mat)
	if open_along_x:
		_add_box(Vector3(cx, floor_y + sy * 0.5, cz - sz * 0.5 + wall_t * 0.5), Vector3(sx, sy, wall_t), mat)
		_add_box(Vector3(cx, floor_y + sy * 0.5, cz + sz * 0.5 - wall_t * 0.5), Vector3(sx, sy, wall_t), mat)
	else:
		_add_box(Vector3(cx - sx * 0.5 + wall_t * 0.5, floor_y + sy * 0.5, cz), Vector3(wall_t, sy, sz), mat)
		_add_box(Vector3(cx + sx * 0.5 - wall_t * 0.5, floor_y + sy * 0.5, cz), Vector3(wall_t, sy, sz), mat)

func _add_jump_pad(pos: Vector3, launch_vel: Vector3, col: Color = Color(0.12, 0.88, 1.0), radius: float = 2.2) -> void:
	var pad := JumpPad.new()
	pad.launch_velocity = launch_vel
	pad.accent_color = col
	pad.pad_radius = radius
	pad.position = pos
	_pads_root.add_child(pad)

func _add_hazard_zone(pos: Vector3, size: Vector3, damage: float, updraft: Vector3, label: String, spark_col: Color) -> void:
	var hz := HazardZone.new()
	hz.position = pos
	hz.box_size = size
	hz.damage_per_tick = damage
	hz.updraft_velocity = updraft
	hz.hazard_label = label
	hz.spark_color = spark_col
	_hazards_root.add_child(hz)

func _add_light(pos: Vector3, col: Color, energy: float = 3.5, range_m: float = 24.0) -> void:
	if _is_headless:
		return
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = range_m
	l.shadow_enabled = false
	l.distance_fade_enabled = true
	l.distance_fade_begin = 55.0
	l.distance_fade_length = 20.0
	l.position = pos
	_lights_root.add_child(l)

# ------------------------------------------------------------------------------
# Gameplay Data Registration
# ------------------------------------------------------------------------------

func _reg_landmark(id: String, title: String, subtitle: String, center: Vector3, radius: float) -> void:
	_landmarks.append({
		"id": id,
		"name": title,
		"subtitle": subtitle,
		"center": center,
		"radius": radius,
	})
	_ai_waypoints.append(center)

func _reg_waypoint(pos: Vector3) -> void:
	_ai_waypoints.append(pos)

func _reg_spawn_point(pos: Vector3) -> void:
	_spawn_points.append(pos)

func _reg_team_spawn(team_id: int, pos: Vector3) -> void:
	if not _team_spawns.has(team_id):
		_team_spawns[team_id] = []
	_team_spawns[team_id].append(pos)
	_spawn_points.append(pos)

func _reg_pickup(pickup_type: String, wid: int, pos: Vector3) -> void:
	_pickups.append({"type": pickup_type, "wid": wid, "pos": pos})

func _reg_barrel(pos: Vector3) -> void:
	_barrels.append(pos)
