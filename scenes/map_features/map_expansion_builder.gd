class_name MapExpansionBuilder
extends RefCounted

# Deterministic procedural verticality & exploration expansion for the arena.
# Builds 10 named landmarks, interconnected skybridges, covered bunker tunnels,
# climbable crane boom, rooftop scaffolding for existing houses, tactical cover,
# and a jump-pad launch network — all snapped accurately to Terrain3D heights.

static var _mat_cache: Dictionary = {}
static var _unit_box_mesh: BoxMesh = null
static var _unit_cyl_meshes: Dictionary = {}
static var _box_shape_cache: Dictionary = {}
static var _cyl_shape_cache: Dictionary = {}

const BATCH_CELL_SIZE: float = 100.0

var _terrain: Node = null
var _is_headless: bool = false
var _root: Node3D = null
var _world_body: StaticBody3D = null
var _visual_root: Node3D = null
var _pads_root: Node3D = null
var _lights_root: Node3D = null
var _visual_batches: Dictionary = {}

var _landmarks: Array[Dictionary] = []
var _pickups: Array[Dictionary] = []
var _barrels: Array[Vector3] = []
var _ai_waypoints: Array[Vector3] = []

# Shared palette materials
var _m_concrete: StandardMaterial3D
var _m_concrete_dark: StandardMaterial3D
var _m_steel: StandardMaterial3D
var _m_steel_dark: StandardMaterial3D
var _m_grate: StandardMaterial3D
var _m_wood: StandardMaterial3D
var _m_hazard_yellow: StandardMaterial3D
var _m_rust_red: StandardMaterial3D
var _m_navy: StandardMaterial3D
var _m_olive: StandardMaterial3D
var _m_stone: StandardMaterial3D
var _m_stage_black: StandardMaterial3D
var _m_glow_cyan: StandardMaterial3D
var _m_glow_amber: StandardMaterial3D
var _m_glow_magenta: StandardMaterial3D
var _m_glow_red: StandardMaterial3D

static func build(parent_map: Node, terrain: Node) -> Dictionary:
	var builder := MapExpansionBuilder.new()
	return builder._execute(parent_map, terrain)

func _execute(parent_map: Node, terrain: Node) -> Dictionary:
	_terrain = terrain
	_is_headless = DisplayServer.get_name() == "headless"

	_init_materials()

	_root = Node3D.new()
	_root.name = "MapExpansion"
	parent_map.add_child(_root)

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

	_lights_root = Node3D.new()
	_lights_root.name = "AccentLights"
	_root.add_child(_lights_root)

	# Build all 10 major exploration & verticality landmarks + interconnecting skybridges
	var cit_y := _build_central_citadel()
	var crane_y := _build_crane_yard(cit_y)
	_build_festival_soundstage(cit_y)
	_build_east_bunker(cit_y)
	var nw_y := _build_nw_radar_bastion()
	var ne_y := _build_ne_watchtower(cit_y)
	_build_north_skyway(nw_y, ne_y)
	_build_existing_building_upgrades(cit_y, crane_y, ne_y)
	_build_outer_outposts()
	_build_street_cover_and_parkour()
	_flush_visual_batches()

	return {
		"root": _root,
		"landmarks": _landmarks,
		"pickups": _pickups,
		"barrels": _barrels,
		"ai_waypoints": _ai_waypoints,
	}

# ------------------------------------------------------------------------------
# Material & Mesh/Shape Caches
# ------------------------------------------------------------------------------

func _init_materials() -> void:
	if _is_headless:
		return
	_m_concrete = _get_mat(Color(0.56, 0.57, 0.55), 0.05, 0.85)
	_m_concrete_dark = _get_mat(Color(0.32, 0.34, 0.36), 0.1, 0.82)
	_m_steel = _get_mat(Color(0.34, 0.39, 0.45), 0.65, 0.38)
	_m_steel_dark = _get_mat(Color(0.16, 0.19, 0.23), 0.72, 0.35)
	_m_grate = _get_mat(Color(0.26, 0.30, 0.34), 0.55, 0.52)
	_m_wood = _get_mat(Color(0.52, 0.35, 0.20), 0.05, 0.85)
	_m_hazard_yellow = _get_mat(Color(0.92, 0.70, 0.10), 0.25, 0.45)
	_m_rust_red = _get_mat(Color(0.68, 0.21, 0.15), 0.32, 0.58)
	_m_navy = _get_mat(Color(0.16, 0.28, 0.48), 0.3, 0.52)
	_m_olive = _get_mat(Color(0.25, 0.35, 0.22), 0.25, 0.62)
	_m_stone = _get_mat(Color(0.49, 0.46, 0.40), 0.05, 0.92)
	_m_stage_black = _get_mat(Color(0.11, 0.11, 0.14), 0.4, 0.45)
	_m_glow_cyan = _get_mat(Color(0.18, 0.90, 1.0), 0.2, 0.25, Color(0.15, 0.88, 1.0), 2.0)
	_m_glow_amber = _get_mat(Color(1.0, 0.72, 0.18), 0.2, 0.25, Color(1.0, 0.62, 0.12), 1.9)
	_m_glow_magenta = _get_mat(Color(0.96, 0.24, 0.88), 0.2, 0.25, Color(0.95, 0.20, 0.85), 2.1)
	_m_glow_red = _get_mat(Color(1.0, 0.18, 0.15), 0.2, 0.25, Color(1.0, 0.16, 0.12), 2.4)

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
	var bucket := 14 if segs > 10 else 8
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
# Geometry & Terrain Helpers
# ------------------------------------------------------------------------------

func _h(x: float, z: float) -> float:
	if _terrain != null and _terrain.data != null:
		var v: float = _terrain.data.get_height(Vector3(x, 0.0, z))
		if not is_nan(v) and absf(v) < 10000.0:
			return v
	return 0.0

func _h_max_footprint(cx: float, cz: float, rx: float, rz: float) -> float:
	var best := _h(cx, cz)
	for ox in [-rx, 0.0, rx]:
		for oz in [-rz, 0.0, rz]:
			best = maxf(best, _h(cx + ox, cz + oz))
	return best

func _h_min_footprint(cx: float, cz: float, rx: float, rz: float) -> float:
	var low := _h(cx, cz)
	for ox in [-rx, 0.0, rx]:
		for oz in [-rz, 0.0, rz]:
			low = minf(low, _h(cx + ox, cz + oz))
	return low

func _add_box(center: Vector3, size: Vector3, mat: StandardMaterial3D, rot_deg: Vector3 = Vector3.ZERO, collide: bool = true) -> void:
	var basis := Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))
	var xf := Transform3D(basis, center)
	_add_box_xf(xf, size, mat, collide)

func _add_box_xf(xf: Transform3D, size: Vector3, mat: StandardMaterial3D, collide: bool = true) -> void:
	if not _is_headless and mat != null:
		var cast_shadow := collide and not mat.emission_enabled
		_queue_visual(_get_unit_box_mesh(), mat, xf.scaled_local(size), cast_shadow)
	if collide:
		var col := CollisionShape3D.new()
		col.shape = _get_box_shape(size)
		col.transform = xf
		_world_body.add_child(col)

func _add_cyl(center: Vector3, radius: float, height: float, mat: StandardMaterial3D, segs: int = 12, collide: bool = true, rot_deg: Vector3 = Vector3.ZERO) -> void:
	var basis := Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))
	var xf := Transform3D(basis, center)
	if not _is_headless and mat != null:
		var cast_shadow := collide and not mat.emission_enabled
		_queue_visual(_get_unit_cyl_mesh(segs), mat, xf.scaled_local(Vector3(radius, height, radius)), cast_shadow)
	if collide:
		var col := CollisionShape3D.new()
		col.shape = _get_cyl_shape(radius, height)
		col.transform = xf
		_world_body.add_child(col)

func _add_pillar(x: float, z: float, top_y: float, width: float, depth: float, mat: StandardMaterial3D, sink: float = 7.0, collide: bool = true) -> void:
	var bottom_y := _h(x, z) - sink
	var height := maxf(top_y - bottom_y, 1.0)
	_add_box(Vector3(x, bottom_y + height * 0.5, z), Vector3(width, height, depth), mat, Vector3.ZERO, collide)

func _add_slab(cx: float, top_y: float, cz: float, width: float, depth: float, thickness: float, mat: StandardMaterial3D) -> void:
	_add_box(Vector3(cx, top_y - thickness * 0.5, cz), Vector3(width, thickness, depth), mat, Vector3.ZERO, true)

# Builds a walkable 3D ramp whose TOP surface runs seamlessly from `from_pt` to `to_pt`.
func _add_ramp(from_pt: Vector3, to_pt: Vector3, width: float, thickness: float, mat: StandardMaterial3D, rail_mat: StandardMaterial3D = null, extend_start: float = 0.75) -> void:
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
		var rail_w := 0.22
		for side in [-1.0, 1.0]:
			var r_center: Vector3
			r_center = mid + right * (side * (width * 0.5 - rail_w * 0.5)) + up_n * (rail_h * 0.5)
			_add_box_xf(Transform3D(basis, r_center), Vector3(rail_w, rail_h, total_len), rail_mat, true)

# Builds a ground-anchored ramp from terrain at (fx, fz) up to an elevated deck edge at (tx, top_y, tz).
func _add_ground_ramp(fx: float, fz: float, tx: float, top_y: float, tz: float, width: float, mat: StandardMaterial3D, rail_mat: StandardMaterial3D = null) -> void:
	var fy := _h(fx, fz)
	_add_ramp(Vector3(fx, fy, fz), Vector3(tx, top_y, tz), width, 0.55, mat, rail_mat, 1.4)

# Adds waist-high cover parapets along an edge segment with optional central doorway/gap.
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

func _add_jump_pad(pos: Vector3, launch_vel: Vector3, col: Color = Color(0.12, 0.88, 1.0), radius: float = 2.2, ground_pedestal: bool = false) -> void:
	if ground_pedestal:
		var ty := _h(pos.x, pos.z)
		if pos.y > ty + 0.3:
			_add_pillar(pos.x, pos.z, pos.y, radius * 1.7, radius * 1.7, _m_concrete_dark, 4.0, true)
	var pad := JumpPad.new()
	pad.launch_velocity = launch_vel
	pad.accent_color = col
	pad.pad_radius = radius
	pad.position = pos
	_pads_root.add_child(pad)

func _add_light(pos: Vector3, col: Color, energy: float = 3.5, range_m: float = 22.0) -> void:
	if _is_headless:
		return
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = range_m
	l.shadow_enabled = false
	l.distance_fade_enabled = true
	l.distance_fade_begin = 48.0
	l.distance_fade_length = 18.0
	l.position = pos
	_lights_root.add_child(l)

func _reg_landmark(id: String, title: String, subtitle: String, center: Vector3, radius: float) -> void:
	_landmarks.append({
		"id": id,
		"name": title,
		"subtitle": subtitle,
		"center": center,
		"radius": radius,
	})
	_ai_waypoints.append(center)

func _reg_pickup(pickup_type: String, wid: int, pos: Vector3) -> void:
	_pickups.append({"type": pickup_type, "wid": wid, "pos": pos})

func _reg_barrel(pos: Vector3) -> void:
	_barrels.append(pos)

# ------------------------------------------------------------------------------
# POI 1: CENTRAL CITADEL (280, y, -140) — 4-Tier Vertical Fortress & Vault
# ------------------------------------------------------------------------------

func _build_central_citadel() -> float:
	var cx := 280.0
	var cz := -140.0
	var base_y := _h_max_footprint(cx, cz, 14.0, 14.0)
	var floor0_y := base_y + 0.4
	var tier1_y := base_y + 7.0
	var tier2_y := base_y + 14.0
	var tier3_y := base_y + 21.5

	_reg_landmark("central_citadel", "CENTRAL CITADEL", "4-Tier Command Spire & Vault", Vector3(cx, tier1_y, cz), 27.0)

	# Ground-level concrete foundation plinth (sunk deep into terrain)
	var low_y := _h_min_footprint(cx, cz, 15.0, 15.0) - 6.0
	var plinth_h := maxf(floor0_y - low_y, 2.0)
	_add_box(Vector3(cx, low_y + plinth_h * 0.5, cz), Vector3(30.0, plinth_h, 30.0), _m_concrete_dark)

	# Smooth perimeter ground approach ramps onto the plinth on all 4 sides
	_add_ground_ramp(cx, cz + 19.5, cx, floor0_y, cz + 15.0, 6.5, _m_concrete)
	_add_ground_ramp(cx, cz - 19.5, cx, floor0_y, cz - 15.0, 6.5, _m_concrete)
	_add_ground_ramp(cx + 19.5, cz, cx + 15.0, floor0_y, cz, 6.5, _m_concrete)
	_add_ground_ramp(cx - 19.5, cz, cx - 15.0, floor0_y, cz, 6.5, _m_concrete)

	# Heavy corner bastions & colonnade pillars supporting Tier 1 (+7m)
	for sx in [-12.5, 12.5]:
		for sz in [-12.5, 12.5]:
			_add_box(Vector3(cx + sx, (floor0_y + tier1_y) * 0.5, cz + sz), Vector3(3.4, tier1_y - floor0_y, 3.4), _m_concrete)
			# Accent trim bands on corners
			_add_box(Vector3(cx + sx, tier1_y - 0.6, cz + sz), Vector3(3.7, 0.45, 3.7), _m_glow_cyan, Vector3.ZERO, false)

	# Interior vault cover walls (4 L-shaped cover blocks around central launch shaft)
	for sx in [-5.5, 5.5]:
		for sz in [-5.5, 5.5]:
			_add_box(Vector3(cx + sx, floor0_y + 1.4, cz + sz), Vector3(2.4, 2.8, 2.4), _m_steel_dark)

	# Tier 1 Mezzanine (+7m): 4 slabs framing a 7m x 7m central vertical shaft!
	_add_slab(cx, tier1_y, cz - 8.75, 28.0, 10.5, 0.8, _m_concrete) # North wing
	_add_slab(cx, tier1_y, cz + 8.75, 28.0, 10.5, 0.8, _m_concrete) # South wing
	_add_slab(cx - 8.75, tier1_y, cz, 10.5, 7.0, 0.8, _m_concrete)  # West bridge
	_add_slab(cx + 8.75, tier1_y, cz, 10.5, 7.0, 0.8, _m_concrete)  # East bridge

	# Waist-high cover battlements around Tier 1 perimeter (with wide bridge openings)
	_add_cover_edge(Vector3(cx - 13.5, tier1_y, cz - 13.5), Vector3(cx + 13.5, tier1_y, cz - 13.5), 1.25, 0.6, _m_concrete, 7.0)
	_add_cover_edge(Vector3(cx - 13.5, tier1_y, cz + 13.5), Vector3(cx + 13.5, tier1_y, cz + 13.5), 1.25, 0.6, _m_concrete, 7.0)
	_add_cover_edge(Vector3(cx - 13.5, tier1_y, cz - 13.5), Vector3(cx - 13.5, tier1_y, cz + 13.5), 1.25, 0.6, _m_concrete, 7.0)
	_add_cover_edge(Vector3(cx + 13.5, tier1_y, cz - 13.5), Vector3(cx + 13.5, tier1_y, cz + 13.5), 1.25, 0.6, _m_concrete, 7.0)

	# Twin wide exterior walkable ramps from Ground to Tier 1 (SW & NE)
	_add_ground_ramp(cx - 16.2, cz + 18.0, cx - 16.2, tier1_y, cz + 2.5, 4.4, _m_grate, _m_steel)
	_add_slab(cx - 16.2, tier1_y, cz, 5.6, 5.6, 0.55, _m_grate) # landing into West opening
	_add_ground_ramp(cx + 16.2, cz - 18.0, cx + 16.2, tier1_y, cz - 2.5, 4.4, _m_grate, _m_steel)
	_add_slab(cx + 16.2, tier1_y, cz, 5.6, 5.6, 0.55, _m_grate) # landing into East opening

	# Central Vertical Jump Pad Shaft: blasts from Ground Vault straight up to Tier 2 (+14m)!
	_add_jump_pad(Vector3(cx, floor0_y, cz), Vector3(0.0, 32.5, 0.0), Color(0.12, 0.92, 1.0), 2.5)
	_add_light(Vector3(cx, floor0_y + 4.0, cz), Color(0.25, 0.85, 1.0), 4.0, 26.0)

	# Structural columns from Tier 1 to Tier 2 (+14m)
	for sx in [-8.2, 8.2]:
		for sz in [-8.2, 8.2]:
			_add_box(Vector3(cx + sx, (tier1_y + tier2_y) * 0.5, cz + sz), Vector3(2.2, tier2_y - tier1_y, 2.2), _m_steel)

	# Tier 2 Command Deck (+14m): 19m x 19m ring with an unobstructed 8m x 8m central shaft!
	_add_slab(cx, tier2_y, cz - 6.75, 19.0, 5.5, 0.75, _m_steel_dark) # North deck
	_add_slab(cx, tier2_y, cz + 6.75, 19.0, 5.5, 0.75, _m_steel_dark) # South deck
	_add_slab(cx - 6.75, tier2_y, cz, 5.5, 8.0, 0.75, _m_steel_dark)  # West deck
	_add_slab(cx + 6.75, tier2_y, cz, 5.5, 8.0, 0.75, _m_steel_dark)  # East deck

	# Tier 2 perimeter cover walls
	_add_cover_edge(Vector3(cx - 9.2, tier2_y, cz - 9.2), Vector3(cx + 9.2, tier2_y, cz - 9.2), 1.2, 0.5, _m_steel, 5.5)
	_add_cover_edge(Vector3(cx - 9.2, tier2_y, cz + 9.2), Vector3(cx + 9.2, tier2_y, cz + 9.2), 1.2, 0.5, _m_steel, 5.5)
	_add_cover_edge(Vector3(cx - 9.2, tier2_y, cz - 9.2), Vector3(cx - 9.2, tier2_y, cz + 9.2), 1.2, 0.5, _m_steel, 5.5)
	_add_cover_edge(Vector3(cx + 9.2, tier2_y, cz - 9.2), Vector3(cx + 9.2, tier2_y, cz + 9.2), 1.2, 0.5, _m_steel, 5.5)
	# Glowing amber band around Tier 2
	_add_box(Vector3(cx, tier2_y - 0.35, cz - 9.5), Vector3(19.2, 0.35, 0.3), _m_glow_amber, Vector3.ZERO, false)
	_add_box(Vector3(cx, tier2_y - 0.35, cz + 9.5), Vector3(19.2, 0.35, 0.3), _m_glow_amber, Vector3.ZERO, false)

	# Walkable switchback ramp from Tier 1 (+7m) to Tier 2 (+14m) along North exterior
	var mid12_y := (tier1_y + tier2_y) * 0.5
	_add_ramp(Vector3(cx - 11.2, tier1_y, cz - 11.4), Vector3(cx + 1.0, mid12_y, cz - 11.4), 3.4, 0.45, _m_grate, _m_steel, 0.2)
	_add_slab(cx + 4.0, mid12_y, cz - 11.4, 6.2, 4.0, 0.45, _m_grate)
	_add_ramp(Vector3(cx + 6.5, mid12_y, cz - 11.4), Vector3(cx + 11.5, tier2_y, cz - 2.0), 3.4, 0.45, _m_grate, _m_steel, 0.2)
	_add_slab(cx + 10.8, tier2_y, cz - 1.5, 3.6, 4.5, 0.45, _m_grate)

	# Tier 3 Sniper Crown (+21.5m): 11m x 11m panoramic observation deck
	for sx in [-4.5, 4.5]:
		for sz in [-4.5, 4.5]:
			_add_box(Vector3(cx + sx, (tier2_y + tier3_y) * 0.5, cz + sz), Vector3(1.2, tier3_y - tier2_y, 1.2), _m_steel_dark)
	_add_slab(cx, tier3_y, cz - 2.0, 11.0, 11.0, 0.65, _m_steel_dark)
	_add_cover_edge(Vector3(cx - 5.2, tier3_y, cz - 7.2), Vector3(cx + 5.2, tier3_y, cz - 7.2), 1.15, 0.4, _m_steel, 2.8)
	_add_cover_edge(Vector3(cx - 5.2, tier3_y, cz + 3.2), Vector3(cx + 5.2, tier3_y, cz + 3.2), 1.15, 0.4, _m_steel, 3.5)
	_add_cover_edge(Vector3(cx - 5.2, tier3_y, cz - 7.2), Vector3(cx - 5.2, tier3_y, cz + 3.2), 1.15, 0.4, _m_steel, 2.8)
	_add_cover_edge(Vector3(cx + 5.2, tier3_y, cz - 7.2), Vector3(cx + 5.2, tier3_y, cz + 3.2), 1.15, 0.4, _m_steel, 2.8)

	# Broadcast Spire Antenna rising +13m above Sniper Crown (visible across whole map!)
	_add_cyl(Vector3(cx, tier3_y + 6.5, cz - 5.2), 0.45, 13.0, _m_steel, 8, true)
	_add_box(Vector3(cx, tier3_y + 10.2, cz - 5.2), Vector3(4.5, 0.35, 0.35), _m_hazard_yellow, Vector3.ZERO, false)
	_add_box(Vector3(cx, tier3_y + 13.2, cz - 5.2), Vector3(0.9, 0.9, 0.9), _m_glow_red, Vector3.ZERO, false)

	# Access from Tier 2 (+14m) to Tier 3 (+21.5m): Jump Pad on Tier 2 South + Walkable West Ramp!
	_add_jump_pad(Vector3(cx, tier2_y, cz + 6.8), Vector3(0.0, 24.5, -5.0), Color(1.0, 0.72, 0.15), 2.0)
	_add_ramp(Vector3(cx - 7.8, tier2_y, cz + 8.0), Vector3(cx - 7.8, tier3_y, cz - 2.6), 2.8, 0.4, _m_grate, _m_steel, 0.2)
	_add_slab(cx - 6.6, tier3_y, cz - 2.0, 3.8, 4.0, 0.4, _m_grate)

	# Citadel Pickups & Barrels across all 4 vertical tiers
	_reg_pickup("health", 0, Vector3(cx - 7.5, floor0_y + 0.6, cz))
	_reg_pickup("ammo", 0, Vector3(cx + 7.5, floor0_y + 0.6, cz))
	_reg_pickup("grapple", 0, Vector3(cx, floor0_y + 0.6, cz + 7.5))
	_reg_pickup("weapon", WeaponDB.WeaponId.PLASMA_RIFLE, Vector3(cx, tier1_y + 0.6, cz - 8.5))
	_reg_pickup("weapon", WeaponDB.WeaponId.GRAVITY_CANNON, Vector3(cx, tier1_y + 0.6, cz + 8.5))
	_reg_pickup("weapon", WeaponDB.WeaponId.QUAD_ROCKET, Vector3(cx, tier2_y + 0.6, cz - 6.6))
	_reg_pickup("ammo", 0, Vector3(cx + 6.8, tier2_y + 0.6, cz + 6.5))
	_reg_pickup("weapon", WeaponDB.WeaponId.RAILGUN, Vector3(cx, tier3_y + 0.6, cz - 1.5))
	_reg_pickup("weapon", WeaponDB.WeaponId.BFG_CANNON, Vector3(cx - 3.2, tier3_y + 0.6, cz - 3.5))
	_reg_pickup("health", 0, Vector3(cx + 3.2, tier3_y + 0.6, cz - 3.5))

	_reg_barrel(Vector3(cx - 9.0, floor0_y, cz + 8.0))
	_reg_barrel(Vector3(cx + 9.0, floor0_y, cz - 8.0))
	_reg_barrel(Vector3(cx - 9.5, tier1_y, cz - 9.5))
	_reg_barrel(Vector3(cx + 9.5, tier1_y, cz + 9.5))
	_reg_barrel(Vector3(cx - 6.0, tier2_y, cz - 5.5))
	_reg_barrel(Vector3(cx + 6.0, tier2_y, cz - 5.5))

	return base_y

# ------------------------------------------------------------------------------
# POI 2: CRANE YARD & CONTAINER MAZE (204, y, -145)
# ------------------------------------------------------------------------------

func _build_crane_yard(cit_base_y: float) -> float:
	var cx := 204.0
	var cz := -145.0
	var base_y := _h_max_footprint(cx, cz, 16.0, 14.0)
	var deck1_y := base_y + 3.6
	var deck2_y := base_y + 7.2
	var crane_mid_y := base_y + 11.0
	var crane_cab_y := base_y + 18.0

	_reg_landmark("crane_yard", "CRANE YARD", "Container Maze & Sky Boom", Vector3(cx, deck1_y, cz), 30.0)

	# Helper to place a solid or hollow pass-through shipping container
	# Container 1 (Hollow pass-through, North-South at X=194, Z=-144)
	_build_container(194.0, base_y, -144.0, 4.2, 3.6, 11.0, _m_rust_red, true, false)
	# Container 2 (Hollow pass-through, East-West at X=210, Z=-154)
	_build_container(210.0, base_y, -154.0, 11.0, 3.6, 4.2, _m_navy, true, true)
	# Container 3 (Solid base container at X=202, Z=-134)
	_build_container(202.0, base_y, -134.0, 10.5, 3.6, 4.2, _m_olive, false, true)
	# Container 4 (Solid base container at X=217, Z=-143)
	_build_container(217.0, base_y, -143.0, 4.2, 3.6, 10.5, _m_hazard_yellow, false, false)

	# Second-tier stacked containers (+3.6m to +7.2m) creating overhangs & parkour ledges!
	_build_container(194.0, deck1_y, -141.0, 4.2, 3.6, 10.5, _m_navy, true, false)
	_build_container(212.0, deck1_y, -154.0, 10.5, 3.6, 4.2, _m_rust_red, false, true)

	# Ramps climbing onto Container Tier 1 & Tier 2
	_add_ground_ramp(202.0, -125.0, 202.0, deck1_y, -131.9, 3.4, _m_grate, _m_steel)
	_add_ramp(Vector3(202.0, deck1_y, -136.1), Vector3(196.1, deck2_y, -141.0), 3.0, 0.4, _m_grate, _m_steel, 0.2)
	_add_ramp(Vector3(217.0, deck1_y, -143.8), Vector3(217.0, deck2_y, -151.9), 3.2, 0.4, _m_grate, _m_steel, 0.2)
	# Overhead catwalk linking the two Tier-2 container roofs
	_add_slab(204.5, deck2_y, -148.0, 17.5, 3.2, 0.45, _m_grate)

	# Towering Yellow Lattice Construction Crane at (206, y, -143)
	var crx := 206.0
	var crz := -143.0
	# 4 corner steel mast legs sunk into ground up to +23m
	var mast_top := base_y + 23.5
	for ox in [-1.5, 1.5]:
		for oz in [-1.5, 1.5]:
			_add_pillar(crx + ox, crz + oz, mast_top, 0.55, 0.55, _m_hazard_yellow, 6.0, true)
	# Cross-bracing rings every 4m along mast
	for h_off in [4.0, 8.0, 12.0, 16.0, 20.0]:
		_add_box(Vector3(crx, base_y + h_off, crz), Vector3(3.4, 0.35, 3.4), _m_hazard_yellow, Vector3.ZERO, false)

	# Crane mid maintenance deck (+11m) + smooth ramp up from container deck (+7.2m)
	_add_slab(crx, crane_mid_y, crz - 4.5, 7.0, 6.0, 0.5, _m_grate)
	_add_ramp(Vector3(215.2, deck2_y, -152.0), Vector3(crx + 1.5, crane_mid_y, crz - 6.8), 2.8, 0.4, _m_grate, _m_hazard_yellow, 0.2)

	# Crane Operator Cab Deck (+18m)
	_add_slab(crx, crane_cab_y, crz, 7.6, 7.6, 0.6, _m_steel_dark)
	_add_box(Vector3(crx - 2.4, crane_cab_y + 1.6, crz - 2.4), Vector3(2.8, 3.2, 2.8), _m_hazard_yellow) # cab housing
	_add_cover_edge(Vector3(crx - 3.6, crane_cab_y, crz + 3.6), Vector3(crx + 3.6, crane_cab_y, crz + 3.6), 1.1, 0.35, _m_hazard_yellow, 2.4)
	_add_box(Vector3(crx, mast_top + 0.5, crz), Vector3(0.9, 0.9, 0.9), _m_glow_amber, Vector3.ZERO, false)

	# Crane Base Jump Pad launching straight up to Crane Mid (+11m) & Mid Jump Pad to Cab (+18m)!
	_add_jump_pad(Vector3(crx - 5.5, base_y + 0.2, crz + 4.5), Vector3(2.5, 29.0, -5.0), Color(1.0, 0.78, 0.12), 2.1, true)
	_add_jump_pad(Vector3(crx, crane_mid_y, crz - 5.2), Vector3(0.0, 23.0, 4.0), Color(1.0, 0.78, 0.12), 1.9)

	# Walkable 48m Horizontal Crane Boom extending East toward Central Citadel!
	var boom_y := crane_cab_y + 0.5
	# Counterweight tail extending West (X=192..203)
	_add_slab(197.0, boom_y, crz, 12.0, 3.0, 0.6, _m_hazard_yellow)
	_add_box(Vector3(192.5, boom_y + 1.2, crz), Vector3(3.2, 2.4, 3.6), _m_concrete_dark) # counterweight block
	# Main East Boom (X=209..258)
	_add_slab(233.5, boom_y, crz, 49.0, 2.8, 0.55, _m_hazard_yellow)
	# Overhead lattice truss beams (visual flair)
	_add_box(Vector3(233.5, boom_y + 3.6, crz), Vector3(49.0, 0.35, 0.35), _m_hazard_yellow, Vector3.ZERO, false)
	for bx in [214.0, 222.0, 230.0, 238.0, 246.0, 254.0]:
		_add_box(Vector3(bx, boom_y + 1.8, crz - 1.3), Vector3(0.3, 3.6, 0.3), _m_hazard_yellow, Vector3.ZERO, false)
		_add_box(Vector3(bx, boom_y + 1.8, crz + 1.3), Vector3(0.3, 3.6, 0.3), _m_hazard_yellow, Vector3.ZERO, false)

	# Suspended Hanging Cargo Platform beneath the Crane Boom!
	# Positioned at (244, cit_base_y + 14.0, -143) — connects straight to Central Citadel Tier 2 (+14m)!
	var hang_y := cit_base_y + 14.0
	var hang_x := 244.0
	_add_slab(hang_x, hang_y, crz, 9.0, 7.0, 0.65, _m_steel_dark)
	# 4 steel suspension cables up to the crane boom
	for ox in [-4.0, 4.0]:
		for oz in [-3.0, 3.0]:
			var cable_h := maxf(boom_y - hang_y, 1.0)
			_add_cyl(Vector3(hang_x + ox, hang_y + cable_h * 0.5, crz + oz), 0.12, cable_h, _m_steel, 6, false)
	# Skybridge from Hanging Cargo Platform East into Central Citadel Command Deck (+14m)!
	_add_ramp(Vector3(hang_x + 4.5, hang_y, crz), Vector3(270.5, cit_base_y + 14.0, -140.0), 3.6, 0.45, _m_grate, _m_steel, 0.2)
	# Walkable ramp linking Crane Boom tip and Hanging Cargo Platform (both directions!)
	_add_ramp(Vector3(256.5, boom_y, crz + 1.8), Vector3(hang_x + 3.5, hang_y, crz + 2.5), 2.6, 0.38, _m_grate, _m_hazard_yellow, 0.2)

	# Pickups & Barrels in Crane Yard
	_reg_pickup("weapon", WeaponDB.WeaponId.FLAMETHROWER, Vector3(194.0, base_y + 0.6, -144.0)) # inside hollow container
	_reg_pickup("health", 0, Vector3(210.0, base_y + 0.6, -154.0)) # inside hollow container
	_reg_pickup("weapon", WeaponDB.WeaponId.SAWBLADE_LAUNCHER, Vector3(194.0, deck2_y + 0.6, -141.0)) # high container stack
	_reg_pickup("ammo", 0, Vector3(crx + 2.0, crane_cab_y + 0.6, crz + 1.5)) # crane cab
	_reg_pickup("weapon", WeaponDB.WeaponId.SNIPER, Vector3(hang_x, hang_y + 0.6, crz)) # hanging cargo cage!
	_reg_pickup("health", 0, Vector3(230.0, boom_y + 0.6, crz)) # mid crane boom!
	_reg_pickup("grapple", 0, Vector3(201.0, base_y + 0.6, -145.0)) # crane yard deck

	_reg_barrel(Vector3(204.0, base_y + 0.1, -148.0))
	_reg_barrel(Vector3(204.0, deck2_y, -148.0))
	_reg_barrel(Vector3(hang_x - 2.5, hang_y, crz + 2.0))

	return base_y

func _build_container(cx: float, floor_y: float, cz: float, sx: float, sy: float, sz: float, mat: StandardMaterial3D, hollow: bool, open_along_x: bool) -> void:
	# Support base sunk into terrain if ground-level
	var ty := _h(cx, cz)
	if floor_y <= ty + 1.5:
		_add_pillar(cx, cz, floor_y, sx - 0.2, sz - 0.2, _m_concrete_dark, 5.0, true)
	if not hollow:
		_add_box(Vector3(cx, floor_y + sy * 0.5, cz), Vector3(sx, sy, sz), mat)
		return
	var wall_t := 0.35
	# Floor & Roof
	_add_box(Vector3(cx, floor_y + wall_t * 0.5, cz), Vector3(sx, wall_t, sz), _m_steel_dark)
	_add_box(Vector3(cx, floor_y + sy - wall_t * 0.5, cz), Vector3(sx, wall_t, sz), mat)
	# Two side walls leaving opposite ends wide open to run through!
	if open_along_x:
		_add_box(Vector3(cx, floor_y + sy * 0.5, cz - sz * 0.5 + wall_t * 0.5), Vector3(sx, sy, wall_t), mat)
		_add_box(Vector3(cx, floor_y + sy * 0.5, cz + sz * 0.5 - wall_t * 0.5), Vector3(sx, sy, wall_t), mat)
	else:
		_add_box(Vector3(cx - sx * 0.5 + wall_t * 0.5, floor_y + sy * 0.5, cz), Vector3(wall_t, sy, sz), mat)
		_add_box(Vector3(cx + sx * 0.5 - wall_t * 0.5, floor_y + sy * 0.5, cz), Vector3(wall_t, sy, sz), mat)

# ------------------------------------------------------------------------------
# POI 3: FESTIVAL SOUNDSTAGE (214, y, -88) — Concert Stage & Lighting Truss
# ------------------------------------------------------------------------------

func _build_festival_soundstage(cit_base_y: float) -> float:
	var cx := 214.0
	var cz := -88.0
	var base_y := _h_max_footprint(cx, cz, 14.0, 11.0)
	var stage_y := base_y + 2.4
	var truss_y := base_y + 12.2

	_reg_landmark("soundstage", "FESTIVAL SOUNDSTAGE", "Main Stage & Overhead Rigging", Vector3(cx, stage_y + 2.0, cz), 25.0)

	# Main stage deck (24m x 16m) sunk into ground
	var low_y := _h_min_footprint(cx, cz, 13.0, 9.0) - 6.0
	var deck_h := maxf(stage_y - low_y, 2.5)
	_add_box(Vector3(cx, low_y + deck_h * 0.5, cz), Vector3(24.0, deck_h, 16.0), _m_stage_black)
	# Neon stage apron strip
	_add_box(Vector3(cx, stage_y - 0.3, cz - 8.15), Vector3(24.0, 0.4, 0.25), _m_glow_magenta, Vector3.ZERO, false)

	# Front & side stage ramps
	_add_ground_ramp(cx, cz - 14.5, cx, stage_y, cz - 8.0, 5.0, _m_stage_black)
	_add_ground_ramp(cx - 17.0, cz, cx - 12.0, stage_y, cz, 4.0, _m_stage_black)

	# Backstage enclosed Green Room along the south edge of the stage (with twin open doorways)
	var wall_h := 4.4
	_add_box(Vector3(cx, stage_y + wall_h * 0.5, cz + 7.5), Vector3(22.0, wall_h, 0.7), _m_stage_black) # back wall
	_add_box(Vector3(cx, stage_y + wall_h * 0.5, cz + 2.5), Vector3(11.0, wall_h, 0.7), _m_stage_black) # front backdrop (open on left & right!)
	_add_box(Vector3(cx, stage_y + wall_h + 0.25, cz + 5.0), Vector3(22.4, 0.55, 5.6), _m_steel_dark) # backstage roof (+6.8m)
	_add_box(Vector3(cx, stage_y + 3.0, cz + 2.05), Vector3(9.5, 1.4, 0.25), _m_glow_magenta, Vector3.ZERO, false) # neon band sign
	_add_light(Vector3(cx, stage_y + 3.4, cz - 1.5), Color(0.95, 0.28, 0.90), 4.0, 24.0)

	# Massive Stepped Speaker / Amp Stacks on West & East stage wings (climbable parkour hops!)
	for side in [-1.0, 1.0]:
		var sx: float
		sx= cx + side * 10.2
		_add_box(Vector3(sx, stage_y + 1.5, cz - 4.0), Vector3(3.4, 3.0, 3.6), _m_stage_black) # +5.4m
		_add_box(Vector3(sx, stage_y + 3.1, cz - 0.2), Vector3(3.4, 6.2, 3.6), _m_stage_black) # +8.6m
		# Glowing woofer accent rings
		_add_box(Vector3(sx, stage_y + 4.8, cz - 2.1), Vector3(2.2, 1.6, 0.2), _m_glow_cyan, Vector3.ZERO, false)

	# 4 Tall Steel Truss Towers supporting the Overhead Lighting Catwalk (+12.2m)
	for ox in [-11.0, 11.0]:
		for oz in [-7.0, 7.0]:
			_add_box(Vector3(cx + ox, (stage_y + truss_y) * 0.5, cz + oz), Vector3(1.1, truss_y - stage_y, 1.1), _m_steel)

	# Overhead Lighting Truss Catwalk (+12.2m) — U-shaped gantry overlooking the stage & plaza
	_add_slab(cx, truss_y, cz - 6.8, 24.0, 3.4, 0.55, _m_grate) # Front gantry
	_add_slab(cx, truss_y, cz + 6.8, 24.0, 3.4, 0.55, _m_grate) # Rear gantry
	_add_slab(cx - 10.4, truss_y, cz, 3.2, 10.2, 0.55, _m_grate) # West cross-catwalk
	_add_slab(cx + 10.4, truss_y, cz, 3.2, 10.2, 0.55, _m_grate) # East cross-catwalk
	_add_cover_edge(Vector3(cx - 11.8, truss_y, cz - 8.3), Vector3(cx + 11.8, truss_y, cz - 8.3), 1.05, 0.35, _m_steel, 4.5)

	# Walkable ramp from Backstage Roof (+6.8m) up to Rear Lighting Gantry (+12.2m)
	_add_ramp(Vector3(cx - 9.0, stage_y + wall_h + 0.5, cz + 5.0), Vector3(cx + 3.0, truss_y, cz + 6.8), 3.0, 0.4, _m_grate, _m_steel, 0.2)
	# Ramp from Stage up to Backstage Roof (positioned cleanly between West speakers and backdrop)
	_add_ramp(Vector3(cx - 6.8, stage_y, cz - 6.0), Vector3(cx - 6.8, stage_y + wall_h + 0.5, cz + 2.4), 2.8, 0.4, _m_grate, _m_steel, 0.2)

	# Stage-Dive Jump Pad on front-right stage launching straight onto Building2 rooftop OR Truss!
	_add_jump_pad(Vector3(cx + 6.5, stage_y, cz - 4.5), Vector3(18.0, 31.0, 9.0), Color(0.95, 0.25, 0.90), 2.1)
	# Stage-Left jump pad arcing cleanly up onto the Front Overhead Lighting Gantry
	_add_jump_pad(Vector3(cx - 6.5, stage_y, cz - 4.0), Vector3(0.0, 26.5, -5.5), Color(0.18, 0.92, 1.0), 1.9)

	# Ramped Skybridge connecting Soundstage Overhead Truss (+12.2m) NE to Central Citadel Mezzanine (+7m)!
	_add_ramp(Vector3(cx + 11.5, truss_y, cz - 6.8), Vector3(265.5, cit_base_y + 7.0, -128.0), 3.4, 0.48, _m_grate, _m_steel, 0.2)
	_add_pillar(245.0, -110.0, (truss_y + cit_base_y + 7.0) * 0.5 - 0.3, 1.4, 1.4, _m_steel_dark, 6.0, true)

	# Pickups & Barrels at Soundstage
	_reg_pickup("weapon", WeaponDB.WeaponId.FLAMETHROWER, Vector3(cx - 3.5, stage_y + 0.6, cz + 5.0)) # backstage green room
	_reg_pickup("health", 0, Vector3(cx + 3.5, stage_y + 0.6, cz + 5.0)) # backstage green room
	_reg_pickup("weapon", WeaponDB.WeaponId.GRAVITY_CANNON, Vector3(cx, truss_y + 0.6, cz - 6.8)) # lighting truss
	_reg_pickup("ammo", 0, Vector3(cx, stage_y + 0.6, cz - 2.0)) # center stage

	_reg_barrel(Vector3(cx + 8.0, stage_y, cz + 5.0))
	_reg_barrel(Vector3(cx - 4.0, truss_y, cz - 6.8))

	return base_y

# ------------------------------------------------------------------------------
# POI 4: EAST BUNKER & COVERED TUNNELS (340, y, -128)
# ------------------------------------------------------------------------------

func _build_east_bunker(cit_base_y: float) -> float:
	var cx := 340.0
	var cz := -128.0
	var base_y := _h_max_footprint(cx, cz, 14.0, 15.0)
	var floor_y := base_y + 0.35
	var roof_y := base_y + 6.5

	_reg_landmark("east_bunker", "EAST BUNKER", "Covered Tunnels & Roof Terrace", Vector3(cx, floor_y + 3.0, cz), 27.0)

	# Grounded concrete floor slab (28m x 30m)
	var low_y := _h_min_footprint(cx, cz, 14.5, 15.5) - 6.0
	var base_h := maxf(floor_y - low_y, 2.0)
	_add_box(Vector3(cx, low_y + base_h * 0.5, cz), Vector3(28.0, base_h, 30.0), _m_concrete_dark)

	# Smooth approach ramps into the 4 bunker tunnel portals (N, S, E, W)
	_add_ground_ramp(cx, cz - 19.0, cx, floor_y, cz - 15.0, 5.5, _m_concrete_dark)
	_add_ground_ramp(cx, cz + 19.0, cx, floor_y, cz + 15.0, 5.5, _m_concrete_dark)
	_add_ground_ramp(cx - 18.0, cz, cx - 14.0, floor_y, cz, 5.5, _m_concrete_dark)
	_add_ground_ramp(cx + 18.0, cz, cx + 14.0, floor_y, cz, 5.5, _m_concrete_dark)

	# Bunker Outer Walls with wide doorways & pillbox firing windows (height = roof_y - floor_y)
	var wall_h := roof_y - floor_y - 0.8
	# West wall (facing Central Citadel): 2 wall sections with center doorway & pillbox slits
	_add_box(Vector3(cx - 13.5, floor_y + wall_h * 0.5, cz - 9.2), Vector3(1.1, wall_h, 11.5), _m_concrete)
	_add_box(Vector3(cx - 13.5, floor_y + wall_h * 0.5, cz + 9.2), Vector3(1.1, wall_h, 11.5), _m_concrete)
	# East wall
	_add_box(Vector3(cx + 13.5, floor_y + wall_h * 0.5, cz - 9.2), Vector3(1.1, wall_h, 11.5), _m_concrete)
	_add_box(Vector3(cx + 13.5, floor_y + wall_h * 0.5, cz + 9.2), Vector3(1.1, wall_h, 11.5), _m_concrete)
	# North & South walls with wide tunnel portals
	_add_box(Vector3(cx - 8.5, floor_y + wall_h * 0.5, cz - 14.5), Vector3(10.8, wall_h, 1.1), _m_concrete)
	_add_box(Vector3(cx + 8.5, floor_y + wall_h * 0.5, cz - 14.5), Vector3(10.8, wall_h, 1.1), _m_concrete)
	_add_box(Vector3(cx - 8.5, floor_y + wall_h * 0.5, cz + 14.5), Vector3(10.8, wall_h, 1.1), _m_concrete)
	_add_box(Vector3(cx + 8.5, floor_y + wall_h * 0.5, cz + 14.5), Vector3(10.8, wall_h, 1.1), _m_concrete)

	# Interior Partition Walls creating an explorable cross-tunnel & hidden Armory Room!
	_add_box(Vector3(cx - 5.5, floor_y + wall_h * 0.5, cz - 6.5), Vector3(0.9, wall_h, 7.5), _m_concrete_dark)
	_add_box(Vector3(cx + 5.5, floor_y + wall_h * 0.5, cz + 6.5), Vector3(0.9, wall_h, 7.5), _m_concrete_dark)
	_add_box(Vector3(cx + 6.5, floor_y + wall_h * 0.5, cz - 5.5), Vector3(7.5, wall_h, 0.9), _m_concrete_dark)
	_add_box(Vector3(cx - 6.5, floor_y + wall_h * 0.5, cz + 5.5), Vector3(7.5, wall_h, 0.9), _m_concrete_dark)

	# Warm industrial ceiling lamps inside the covered tunnels!
	_add_light(Vector3(cx, roof_y - 1.4, cz), Color(1.0, 0.65, 0.25), 4.5, 24.0)
	_add_light(Vector3(cx - 8.0, roof_y - 1.4, cz - 8.0), Color(1.0, 0.55, 0.2), 3.0, 16.0)
	_add_light(Vector3(cx + 8.0, roof_y - 1.4, cz + 8.0), Color(1.0, 0.55, 0.2), 3.0, 16.0)
	_add_box(Vector3(cx, roof_y - 1.0, cz), Vector3(3.2, 0.25, 0.6), _m_glow_amber, Vector3.ZERO, false)

	# Heavy Reinforced Bunker Roof Terrace (+6.5m) with an interior stairwell cutout on NE side
	_add_slab(cx - 3.5, roof_y, cz, 21.0, 30.0, 0.85, _m_concrete) # West/Center main roof
	_add_slab(cx + 10.5, roof_y, cz + 7.5, 7.0, 15.0, 0.85, _m_concrete) # SE roof
	_add_slab(cx + 10.5, roof_y, cz - 12.0, 7.0, 6.0, 0.85, _m_concrete) # NE cap (leaves 7m x 9m stair shaft!)

	# Interior Bunker Stair-Ramp climbing from Tunnel Floor up through the NE shaft onto the Roof Terrace!
	_add_ramp(Vector3(cx + 10.0, floor_y, cz + 2.5), Vector3(cx + 10.0, roof_y, cz - 9.0), 4.0, 0.45, _m_grate, _m_steel, 0.2)

	# Exterior South Ramp up to the Bunker Roof Terrace
	_add_ground_ramp(cx - 10.0, cz + 28.0, cx - 10.0, roof_y, cz + 15.0, 4.0, _m_concrete, _m_concrete_dark)

	# Fortified Roof Terrace Cover Parapets & Watch Pillbox
	_add_cover_edge(Vector3(cx - 13.6, roof_y, cz - 14.6), Vector3(cx + 13.6, roof_y, cz - 14.6), 1.25, 0.55, _m_concrete, 5.5)
	_add_cover_edge(Vector3(cx - 13.6, roof_y, cz + 14.6), Vector3(cx + 13.6, roof_y, cz + 14.6), 1.25, 0.55, _m_concrete, 5.5)
	_add_cover_edge(Vector3(cx - 13.6, roof_y, cz - 14.6), Vector3(cx - 13.6, roof_y, cz + 14.6), 1.25, 0.55, _m_concrete, 7.0)
	_add_cover_edge(Vector3(cx + 13.6, roof_y, cz - 14.6), Vector3(cx + 13.6, roof_y, cz + 14.6), 1.25, 0.55, _m_concrete, 5.5)
	# Mid-roof tactical cover walls
	_add_box(Vector3(cx - 3.0, roof_y + 0.75, cz - 4.0), Vector3(5.0, 1.5, 0.8), _m_concrete_dark)
	_add_box(Vector3(cx + 2.0, roof_y + 0.75, cz + 5.0), Vector3(0.8, 1.5, 5.0), _m_concrete_dark)

	# Fortified Skybridge connecting East Bunker Roof Terrace West directly into Central Citadel Mezzanine (+7m)!
	_add_ramp(Vector3(cx - 14.0, roof_y, cz - 2.0), Vector3(294.0, cit_base_y + 7.0, -140.0), 4.5, 0.6, _m_concrete, _m_steel, 0.2)
	_add_pillar(310.0, -135.0, (roof_y + cit_base_y + 7.0) * 0.5 - 0.3, 2.0, 2.0, _m_concrete_dark, 6.0, true)

	# Jump Pad on SE Bunker Roof launching East onto Building4's roof!
	_add_jump_pad(Vector3(cx + 10.5, roof_y, cz + 11.0), Vector3(24.0, 30.0, 15.0), Color(0.15, 0.92, 1.0), 2.1)

	# Pickups & Barrels inside tunnels and on roof
	_reg_pickup("weapon", WeaponDB.WeaponId.TESLA_CANNON, Vector3(cx - 9.0, floor_y + 0.6, cz - 9.0)) # NW armory room
	_reg_pickup("health", 0, Vector3(cx, floor_y + 0.6, cz)) # central tunnel hub
	_reg_pickup("ammo", 0, Vector3(cx + 9.0, floor_y + 0.6, cz + 9.0)) # SE tunnel corner
	_reg_pickup("weapon", WeaponDB.WeaponId.MINIGUN, Vector3(cx - 3.0, roof_y + 0.6, cz)) # bunker roof terrace
	_reg_pickup("grapple", 0, Vector3(cx + 3.0, roof_y + 0.6, cz)) # bunker roof terrace

	_reg_barrel(Vector3(cx - 3.5, floor_y, cz - 2.5))
	_reg_barrel(Vector3(cx + 3.5, floor_y, cz + 2.5))
	_reg_barrel(Vector3(cx - 8.0, roof_y, cz - 6.0))
	_reg_barrel(Vector3(cx + 5.0, roof_y, cz + 6.0))

	return base_y

# ------------------------------------------------------------------------------
# POI 5: NW RADAR BASTION (212, y, -210)
# ------------------------------------------------------------------------------

func _build_nw_radar_bastion() -> float:
	var cx := 212.0
	var cz := -210.0
	var base_y := _h_max_footprint(cx, cz, 10.0, 10.0)
	var floor_y := base_y + 0.3
	var mid_y := base_y + 6.5
	var top_y := base_y + 12.5

	_reg_landmark("nw_radar_bastion", "NW RADAR BASTION", "Fortified Tower & Comms Dish", Vector3(cx, top_y, cz), 23.0)

	# Ground bunker base
	_add_pillar(cx, cz, floor_y, 19.0, 19.0, _m_concrete_dark, 6.0, true)
	for sx in [-8.0, 8.0]:
		for sz in [-8.0, 8.0]:
			_add_box(Vector3(cx + sx, (floor_y + top_y) * 0.5, cz + sz), Vector3(2.4, top_y - floor_y, 2.4), _m_concrete)

	# Mid Gallery (+6.5m) & Top Radar Deck (+12.5m)
	_add_slab(cx, mid_y, cz, 19.0, 19.0, 0.7, _m_concrete)
	_add_slab(cx, top_y, cz, 17.5, 17.5, 0.7, _m_steel_dark)
	_add_cover_edge(Vector3(cx - 8.4, top_y, cz - 8.4), Vector3(cx + 8.4, top_y, cz - 8.4), 1.2, 0.45, _m_concrete, 4.0)
	_add_cover_edge(Vector3(cx - 8.4, top_y, cz + 8.4), Vector3(cx + 8.4, top_y, cz + 8.4), 1.2, 0.45, _m_concrete, 4.0)
	_add_cover_edge(Vector3(cx - 8.4, top_y, cz - 8.4), Vector3(cx - 8.4, top_y, cz + 8.4), 1.2, 0.45, _m_concrete, 4.0)
	_add_cover_edge(Vector3(cx + 8.4, top_y, cz - 8.4), Vector3(cx + 8.4, top_y, cz + 8.4), 1.2, 0.45, _m_concrete, 6.0) # East open to North Skyway!

	# Iconic Giant Tilted Radar Dish on NW corner
	_add_cyl(Vector3(cx - 5.5, top_y + 2.8, cz - 5.5), 0.7, 5.6, _m_steel, 8, true)
	_add_cyl(Vector3(cx - 5.5, top_y + 6.2, cz - 5.5), 4.2, 0.55, _m_concrete, 14, false, Vector3(38.0, -35.0, 0.0))
	_add_cyl(Vector3(cx - 4.4, top_y + 7.4, cz - 4.4), 0.35, 2.8, _m_glow_cyan, 8, false, Vector3(38.0, -35.0, 0.0))

	# Switchback Ramps: Ground -> Mid (+6.5m) -> Top (+12.5m) aligned with West doorway gap
	_add_ground_ramp(cx + 6.0, cz + 12.0, cx - 9.0, mid_y, cz + 12.0, 3.6, _m_grate, _m_steel)
	_add_slab(cx - 10.8, mid_y, cz + 10.8, 5.4, 5.4, 0.5, _m_grate)
	_add_ramp(Vector3(cx - 11.4, mid_y, cz + 9.0), Vector3(cx - 11.4, top_y, cz - 1.8), 3.2, 0.45, _m_grate, _m_steel, 0.2)
	_add_slab(cx - 10.0, top_y, cz - 1.0, 4.6, 4.4, 0.5, _m_grate)

	# Exterior South Jump Pad (open sky!) launching onto Top Radar Deck + South Launch Pad toward Crane Yard!
	var nw_pad_y := _h(cx + 6.5, cz + 12.5)
	_add_jump_pad(Vector3(cx + 6.5, nw_pad_y + 0.1, cz + 12.5), Vector3(0.0, 31.5, -14.0), Color(0.15, 0.9, 1.0), 2.1, true)
	_add_jump_pad(Vector3(cx, top_y, cz + 6.5), Vector3(-2.0, 22.0, 24.0), Color(0.15, 0.9, 1.0), 1.9)

	_reg_pickup("weapon", WeaponDB.WeaponId.ROCKET_LAUNCHER, Vector3(cx + 2.5, top_y + 0.6, cz))
	_reg_pickup("ammo", 0, Vector3(cx - 2.0, mid_y + 0.6, cz + 2.0))
	_reg_pickup("health", 0, Vector3(cx, floor_y + 0.6, cz - 4.0))
	_reg_barrel(Vector3(cx + 5.5, top_y, cz - 4.5))
	_reg_barrel(Vector3(cx - 5.0, mid_y, cz + 5.0))

	return base_y

# ------------------------------------------------------------------------------
# POI 6: NE WATCHTOWER (334, y, -206)
# ------------------------------------------------------------------------------

func _build_ne_watchtower(cit_base_y: float) -> float:
	var cx := 334.0
	var cz := -206.0
	var base_y := _h_max_footprint(cx, cz, 9.0, 9.0)
	var floor_y := base_y + 0.3
	var mid_y := base_y + 6.5
	var top_y := base_y + 12.5

	_reg_landmark("ne_watchtower", "NE WATCHTOWER", "Guard Bastion & High Skybridge", Vector3(cx, top_y, cz), 22.0)

	_add_pillar(cx, cz, floor_y, 17.0, 17.0, _m_concrete_dark, 6.0, true)
	for sx in [-7.2, 7.2]:
		for sz in [-7.2, 7.2]:
			_add_box(Vector3(cx + sx, (floor_y + top_y) * 0.5, cz + sz), Vector3(2.1, top_y - floor_y, 2.1), _m_stone)

	_add_slab(cx, mid_y, cz, 17.0, 17.0, 0.7, _m_concrete)
	_add_slab(cx, top_y, cz, 16.5, 16.5, 0.7, _m_steel_dark)
	_add_cover_edge(Vector3(cx - 7.8, top_y, cz - 7.8), Vector3(cx + 7.8, top_y, cz - 7.8), 1.2, 0.45, _m_stone, 4.0)
	_add_cover_edge(Vector3(cx - 7.8, top_y, cz + 7.8), Vector3(cx + 7.8, top_y, cz + 7.8), 1.2, 0.45, _m_stone, 5.5)
	_add_cover_edge(Vector3(cx - 7.8, top_y, cz - 7.8), Vector3(cx - 7.8, top_y, cz + 7.8), 1.2, 0.45, _m_stone, 6.0)
	_add_cover_edge(Vector3(cx + 7.8, top_y, cz - 7.8), Vector3(cx + 7.8, top_y, cz + 7.8), 1.2, 0.45, _m_stone, 4.5)

	# Roof canopy over NE corner + Aviation Beacon
	_add_box(Vector3(cx + 4.0, top_y + 4.4, cz - 4.0), Vector3(6.5, 0.5, 6.5), _m_steel_dark)
	_add_box(Vector3(cx + 4.0, top_y + 5.2, cz - 4.0), Vector3(0.8, 0.8, 0.8), _m_glow_red, Vector3.ZERO, false)

	# Walkable switchback ramps up NE Watchtower aligned with East doorway gap
	_add_ground_ramp(cx - 5.5, cz + 11.2, cx + 8.5, mid_y, cz + 11.2, 3.4, _m_grate, _m_steel)
	_add_slab(cx + 10.2, mid_y, cz + 10.0, 5.2, 5.2, 0.5, _m_grate)
	_add_ramp(Vector3(cx + 10.8, mid_y, cz + 8.5), Vector3(cx + 10.8, top_y, cz - 2.0), 3.2, 0.45, _m_grate, _m_steel, 0.2)
	_add_slab(cx + 9.4, top_y, cz - 1.0, 4.4, 4.2, 0.5, _m_grate)

	# High-Altitude Skybridge linking NE Watchtower (+12.5m) SW directly to Central Citadel Command Deck (+14m)!
	_add_ramp(Vector3(cx - 6.0, top_y, cz + 8.0), Vector3(289.0, cit_base_y + 14.0, -149.0), 3.8, 0.52, _m_grate, _m_steel, 0.2)
	# Mid-span support pier
	var mid_x := (cx - 6.0 + 289.0) * 0.5
	var mid_z := (cz + 8.0 - 149.0) * 0.5
	_add_pillar(mid_x, mid_z, (top_y + cit_base_y + 14.0) * 0.5 - 0.4, 1.8, 1.8, _m_concrete_dark, 6.0, true)

	_reg_pickup("weapon", WeaponDB.WeaponId.MINIGUN, Vector3(cx, top_y + 0.6, cz - 2.0))
	_reg_pickup("health", 0, Vector3(cx - 3.5, mid_y + 0.6, cz))
	_reg_barrel(Vector3(cx - 4.0, top_y, cz + 5.0))
	_reg_barrel(Vector3(mid_x, (top_y + cit_base_y + 14.0) * 0.5, mid_z))

	return base_y

# ------------------------------------------------------------------------------
# NORTH SKYWAY — 105m Elevated Bridge Spanning NW Radar Bastion <-> NE Watchtower
# ------------------------------------------------------------------------------

func _build_north_skyway(nw_base_y: float, ne_base_y: float) -> void:
	var y_west := nw_base_y + 12.5
	var y_east := ne_base_y + 12.5
	var z_line := -208.0

	# Main continuous spanned skyway from X=220.5 to X=325.5
	_add_ramp(Vector3(220.5, y_west, z_line), Vector3(325.5, y_east, z_line), 4.4, 0.65, _m_concrete, _m_steel, 0.2)

	# Support stone arches & mid-bridge cover niches every ~24m
	for i in range(4):
		var t := float(i + 1) / 5.0
		var px := lerpf(220.5, 325.5, t)
		var py := lerpf(y_west, y_east, t)
		_add_pillar(px, z_line - 1.8, py - 0.5, 1.6, 1.2, _m_stone, 6.0, true)
		_add_pillar(px, z_line + 1.8, py - 0.5, 1.6, 1.2, _m_stone, 6.0, true)
		# Small cover shields along the bridge deck
		if i == 1 or i == 2:
			_add_box(Vector3(px, py + 0.7, z_line + 1.9), Vector3(4.5, 1.35, 0.4), _m_steel_dark)
			_add_box(Vector3(px, py + 0.7, z_line - 1.9), Vector3(4.5, 1.35, 0.4), _m_steel_dark)

	# Central Drop-Spur & Jump Pad Platform at X=273 (right in front of Building3!)
	var mid_y := lerpf(y_west, y_east, 0.5)
	_add_slab(273.0, mid_y, z_line - 5.5, 8.5, 7.5, 0.6, _m_steel_dark)
	_add_pillar(273.0, z_line - 8.0, mid_y - 0.5, 2.0, 2.0, _m_concrete_dark, 6.0, true)
	# Ground jump pad directly beneath the Skyway center launching right up onto it!
	var ground_under := _h(273.0, z_line + 4.0)
	_add_jump_pad(Vector3(273.0, ground_under + 0.1, z_line + 4.0), Vector3(0.0, 31.0, -5.0), Color(0.15, 0.92, 1.0), 2.2, true)

	_reg_pickup("ammo", 0, Vector3(273.0, mid_y + 0.6, z_line - 5.0))
	_reg_pickup("weapon", WeaponDB.WeaponId.ASSAULT_RIFLE, Vector3(248.0, lerpf(y_west, y_east, 0.26) + 0.6, z_line))
	_reg_barrel(Vector3(296.0, lerpf(y_west, y_east, 0.72), z_line))

# ------------------------------------------------------------------------------
# ROOFTOP UPGRADES & ACCESS FOR EXISTING TOWN BUILDINGS (Building1..6)
# ------------------------------------------------------------------------------

func _build_existing_building_upgrades(cit_base_y: float, crane_base_y: float, ne_base_y: float) -> void:
	# 1. South Twin Houses (Building1 @ 287.4,-74.9 and Building2 @ 256.3,-74.9)
	# Build a shared elevated Sniper Overlook Deck nestled between & above their front eaves (~Y=11.5)
	# plus a skybridge running North straight to Central Citadel Mezzanine (+7m)!
	var s_base := _h(272.0, -76.0)
	var s_deck_y := s_base + 11.5
	_add_slab(272.0, s_deck_y, -75.0, 24.0, 7.0, 0.6, _m_wood)
	_add_pillar(262.0, -75.0, s_deck_y - 0.4, 1.4, 1.4, _m_steel_dark, 6.0, true)
	_add_pillar(282.0, -75.0, s_deck_y - 0.4, 1.4, 1.4, _m_steel_dark, 6.0, true)
	_add_cover_edge(Vector3(260.2, s_deck_y, -78.2), Vector3(283.8, s_deck_y, -78.2), 1.15, 0.4, _m_wood, 5.0)
	# Ramp from ground up to South Overlook Deck
	_add_ground_ramp(244.0, -84.0, 260.0, s_deck_y, -75.0, 3.6, _m_wood, _m_steel)
	# Skybridge from South Overlook Deck North into Central Citadel Mezzanine (+7m)!
	_add_ramp(Vector3(276.0, s_deck_y, -78.5), Vector3(280.0, cit_base_y + 7.0, -126.0), 3.8, 0.5, _m_grate, _m_steel, 0.2)
	_add_pillar(278.0, -102.0, (s_deck_y + cit_base_y + 7.0) * 0.5 - 0.3, 1.6, 1.6, _m_steel_dark, 6.0, true)
	# Rooftop access Jump Pad beside Building1 (East side) up onto its high roof ridge (~17m)
	var b1_g := _h(310.0, -68.0)
	_add_jump_pad(Vector3(310.0, b1_g + 0.1, -68.0), Vector3(-11.0, 35.0, 2.0), Color(1.0, 0.72, 0.15), 2.1, true)
	_reg_pickup("weapon", WeaponDB.WeaponId.ROCKET_LAUNCHER, Vector3(272.0, s_deck_y + 0.6, -75.0))
	_reg_barrel(Vector3(278.0, (s_deck_y + cit_base_y + 7.0) * 0.5, -102.0))

	# 2. North House (Building3 @ 273.7, -229.1)
	# Scaffolding platform along its front (south) face linking up to the North Skyway!
	var b3_g := _h(273.0, -226.0)
	var b3_deck_y := b3_g + 12.0
	_add_slab(273.0, b3_deck_y, -223.0, 14.0, 5.5, 0.55, _m_wood)
	_add_pillar(267.0, -223.0, b3_deck_y - 0.4, 1.2, 1.2, _m_steel_dark, 6.0, true)
	_add_pillar(279.0, -223.0, b3_deck_y - 0.4, 1.2, 1.2, _m_steel_dark, 6.0, true)
	# Short bridge connecting Building3 Scaffold Deck to North Skyway Drop-Spur
	_add_ramp(Vector3(273.0, b3_deck_y, -220.2), Vector3(273.0, _h(273.0, -208.0) + 12.5, -214.0), 3.6, 0.45, _m_grate, _m_steel, 0.2)
	_reg_pickup("health", 0, Vector3(273.0, b3_deck_y + 0.6, -223.0))

	# 3. East House South (Building4 @ 391.2, 5.3, -90.4)
	# Exterior scaffolding deck on its West face (~Y = 14.5) + ramp from ground
	var b4_g := _h(378.0, -90.0)
	var b4_deck_y := maxf(b4_g + 9.5, 14.5)
	_add_slab(378.5, b4_deck_y, -90.0, 6.5, 18.0, 0.55, _m_wood)
	_add_pillar(376.0, -82.0, b4_deck_y - 0.4, 1.2, 1.2, _m_steel_dark, 6.0, true)
	_add_pillar(376.0, -98.0, b4_deck_y - 0.4, 1.2, 1.2, _m_steel_dark, 6.0, true)
	_add_cover_edge(Vector3(375.5, b4_deck_y, -98.5), Vector3(375.5, b4_deck_y, -81.5), 1.1, 0.35, _m_wood, 4.5)
	_add_ground_ramp(374.0, -68.0, 378.5, b4_deck_y, -81.0, 3.2, _m_wood, _m_steel)
	_reg_pickup("weapon", WeaponDB.WeaponId.SMG, Vector3(378.5, b4_deck_y + 0.6, -90.0))

	# 4. East House North (Building5 @ 365.8, 5.8, -197.9)
	# Elevated wooden balcony deck on its West face connecting to NE Watchtower!
	var b5_g := _h(352.0, -198.0)
	var b5_deck_y := maxf(b5_g + 9.0, 14.5)
	_add_slab(352.5, b5_deck_y, -198.0, 6.0, 16.0, 0.55, _m_wood)
	_add_pillar(350.0, -191.0, b5_deck_y - 0.4, 1.2, 1.2, _m_steel_dark, 6.0, true)
	_add_pillar(350.0, -205.0, b5_deck_y - 0.4, 1.2, 1.2, _m_steel_dark, 6.0, true)
	_add_ramp(Vector3(349.5, b5_deck_y, -203.0), Vector3(342.2, ne_base_y + 12.5, -206.0), 3.0, 0.42, _m_grate, _m_steel, 0.2)
	_reg_pickup("ammo", 0, Vector3(352.5, b5_deck_y + 0.6, -198.0))

	# 5. West House (Building6 @ 150.3, 5.8, -127.4)
	# Elevated steel rooftop sniper gallery on its East face + ramp & bridge to Crane Yard!
	var b6_g := _h(164.0, -128.0)
	var b6_deck_y := maxf(b6_g + 9.2, 14.5)
	_add_slab(164.0, b6_deck_y, -128.0, 6.8, 20.0, 0.55, _m_wood)
	_add_pillar(166.8, -119.0, b6_deck_y - 0.4, 1.2, 1.2, _m_steel_dark, 6.0, true)
	_add_pillar(166.8, -137.0, b6_deck_y - 0.4, 1.2, 1.2, _m_steel_dark, 6.0, true)
	_add_cover_edge(Vector3(167.0, b6_deck_y, -137.5), Vector3(167.0, b6_deck_y, -118.5), 1.1, 0.35, _m_wood, 5.0)
	_add_ground_ramp(166.0, -104.0, 164.0, b6_deck_y, -118.0, 3.4, _m_wood, _m_steel)
	# Skybridge from Building6 Deck East into Crane Yard Tier-2 Container Roof!
	_add_ramp(Vector3(167.4, b6_deck_y, -134.0), Vector3(192.0, crane_base_y + 7.2, -141.0), 3.2, 0.45, _m_grate, _m_steel, 0.2)
	_reg_pickup("weapon", WeaponDB.WeaponId.RAILGUN, Vector3(164.0, b6_deck_y + 0.6, -128.0))

	# Also add a ground-to-deck Jump Pad between East Bunker and Building5 for fast East rotation
	var mid_eb := _h(358.0, -164.0)
	_add_jump_pad(Vector3(358.0, mid_eb + 0.1, -164.0), Vector3(-6.0, 29.0, -14.0), Color(0.15, 0.92, 1.0), 2.1, true)

# ------------------------------------------------------------------------------
# POIs 7-10: OUTER EXPLORATION OUTPOSTS (North, East, South, West Overlooks)
# ------------------------------------------------------------------------------

func _build_outer_outposts() -> void:
	_build_north_ridge_outpost()
	_build_east_cliff_relay()
	_build_south_canyon_ruins()
	_build_west_quarry_silo()

func _build_north_ridge_outpost() -> void:
	var cx := 278.0
	var cz := -290.0
	var base_y := _h_max_footprint(cx, cz, 10.0, 8.0)
	var deck_y := base_y + 8.5

	_reg_landmark("north_ridge", "NORTH RIDGE OUTPOST", "Highland Sniper Perch", Vector3(cx, deck_y, cz), 25.0)

	# Covered dugout shelter at base
	var floor_y := base_y + 0.25
	_add_pillar(cx, cz, floor_y, 14.0, 10.0, _m_stone, 6.0, true)
	_add_box(Vector3(cx, floor_y + 2.2, cz - 4.5), Vector3(13.0, 4.4, 0.9), _m_stone)
	_add_box(Vector3(cx - 6.2, floor_y + 2.2, cz), Vector3(0.9, 4.4, 9.0), _m_stone)
	_add_box(Vector3(cx + 6.2, floor_y + 2.2, cz), Vector3(0.9, 4.4, 9.0), _m_stone)
	_add_slab(cx, floor_y + 4.7, cz, 14.4, 10.4, 0.6, _m_wood)
	_add_light(Vector3(cx, floor_y + 3.4, cz), Color(1.0, 0.72, 0.3), 3.0, 16.0)

	# Elevated Sniper Watchtower Platform (+8.5m)
	for sx in [-5.8, 5.8]:
		for sz in [-4.0, 4.0]:
			_add_pillar(cx + sx, cz + sz, deck_y, 1.2, 1.2, _m_steel_dark, 6.0, true)
	_add_slab(cx, deck_y, cz, 14.0, 10.5, 0.6, _m_wood)
	_add_cover_edge(Vector3(cx - 6.6, deck_y, cz + 4.9), Vector3(cx + 6.6, deck_y, cz + 4.9), 1.15, 0.4, _m_steel_dark, 3.0)
	_add_cover_edge(Vector3(cx - 6.6, deck_y, cz - 4.9), Vector3(cx + 6.6, deck_y, cz - 4.9), 1.15, 0.4, _m_steel_dark, 3.0)

	# Walkable ramp from West side up to Sniper Deck
	_add_ground_ramp(cx - 21.0, cz + 2.0, cx - 7.0, deck_y, cz + 2.0, 3.4, _m_wood, _m_steel)

	# Southbound Express Launch Pad arcing back over Building3 onto the North Skyway!
	_add_jump_pad(Vector3(cx, deck_y, cz + 3.0), Vector3(0.0, 30.0, 28.0), Color(0.15, 0.92, 1.0), 2.1)

	_reg_pickup("weapon", WeaponDB.WeaponId.SNIPER, Vector3(cx - 3.5, deck_y + 0.6, cz - 1.0))
	_reg_pickup("health", 0, Vector3(cx, floor_y + 0.6, cz))
	_reg_pickup("ammo", 0, Vector3(cx + 3.5, deck_y + 0.6, cz - 1.0))
	_reg_barrel(Vector3(cx + 4.0, floor_y, cz + 3.5))

func _build_east_cliff_relay() -> void:
	var cx := 434.0
	var cz := -148.0
	var base_y := _h_max_footprint(cx, cz, 10.0, 10.0)
	var deck1_y := base_y + 5.0
	var deck2_y := base_y + 11.0

	_reg_landmark("east_relay", "EAST CLIFF RELAY", "Radio Tower & Slingshot Ridge", Vector3(cx, deck2_y, cz), 25.0)

	# Stepped comms platforms
	_add_pillar(cx, cz, deck1_y, 16.0, 16.0, _m_concrete_dark, 8.0, true)
	_add_slab(cx + 2.0, deck2_y, cz - 2.0, 11.0, 11.0, 0.65, _m_steel_dark)
	for sx in [-2.8, 6.8]:
		for sz in [-6.8, 2.8]:
			_add_box(Vector3(cx + sx, (deck1_y + deck2_y) * 0.5, cz + sz), Vector3(1.1, deck2_y - deck1_y, 1.1), _m_steel)
	_add_cover_edge(Vector3(cx - 3.2, deck2_y, cz - 7.2), Vector3(cx - 3.2, deck2_y, cz + 3.2), 1.15, 0.4, _m_steel, 3.2)

	# Ramps climbing up both tiers (aligned with deck2 West doorway gap)
	_add_ground_ramp(cx - 12.0, cz + 14.0, cx - 4.0, deck1_y, cz + 8.0, 3.6, _m_grate, _m_steel)
	_add_ramp(Vector3(cx - 5.5, deck1_y, cz + 7.5), Vector3(cx - 5.5, deck2_y, cz - 2.5), 3.0, 0.4, _m_grate, _m_steel, 0.2)
	_add_slab(cx - 4.2, deck2_y, cz - 2.0, 3.8, 3.8, 0.4, _m_grate)

	# Tall Red-and-White Radio Mast (+24m above deck2)
	for seg in range(6):
		var seg_mat := _m_rust_red if seg % 2 == 0 else _m_concrete
		_add_cyl(Vector3(cx + 5.5, deck2_y + 2.0 + float(seg) * 4.0, cz - 5.5), maxf(0.85 - float(seg) * 0.1, 0.25), 4.0, seg_mat, 8, seg < 2)
	_add_box(Vector3(cx + 5.5, deck2_y + 24.5, cz - 5.5), Vector3(1.1, 1.1, 1.1), _m_glow_red, Vector3.ZERO, false)

	# High-powered Westbound Slingshot Jump Pad launching right over Building4/5 into the town!
	_add_jump_pad(Vector3(cx - 1.5, deck2_y, cz - 1.0), Vector3(-34.0, 32.0, 5.0), Color(1.0, 0.45, 0.12), 2.3)

	_reg_pickup("weapon", WeaponDB.WeaponId.PLASMA_RIFLE, Vector3(cx + 2.5, deck2_y + 0.6, cz + 1.0))
	_reg_pickup("health", 0, Vector3(cx + 4.5, deck1_y + 0.6, cz + 5.0))
	_reg_pickup("ammo", 0, Vector3(cx - 5.0, deck1_y + 0.6, cz - 3.0))
	_reg_barrel(Vector3(cx + 1.5, deck1_y, cz + 6.0))

func _build_south_canyon_ruins() -> void:
	var cx := 294.0
	var cz := -22.0
	var base_y := _h_max_footprint(cx, cz, 16.0, 8.0)
	var arch_y := base_y + 9.2

	_reg_landmark("south_ruins", "SOUTH CANYON RUINS", "Broken Viaduct & Hidden Vault", Vector3(cx, arch_y, cz), 26.0)

	# 4 Massive Stone Viaduct Piers spanning East-West
	var pier_xs := [cx - 16.0, cx - 5.5, cx + 5.5, cx + 16.0]
	for px in pier_xs:
		_add_pillar(px, cz, arch_y, 3.8, 7.2, _m_stone, 8.0, true)

	# Broken Viaduct Upper Roadway (with an exciting 6m jumpable gap in the middle!)
	_add_slab(cx - 11.0, arch_y, cz, 15.0, 7.4, 0.9, _m_stone) # West span
	_add_slab(cx + 11.0, arch_y, cz, 15.0, 7.4, 0.9, _m_stone) # East span
	# Ruined broken parapet blocks along top
	_add_box(Vector3(cx - 14.0, arch_y + 0.85, cz - 3.3), Vector3(6.5, 1.7, 0.65), _m_stone)
	_add_box(Vector3(cx + 13.0, arch_y + 0.85, cz - 3.3), Vector3(7.5, 1.7, 0.65), _m_stone)
	_add_box(Vector3(cx - 9.0, arch_y + 0.65, cz + 3.3), Vector3(8.0, 1.3, 0.65), _m_stone)

	# Rubble/Ramp climbs up both East and West ends of the viaduct!
	_add_ground_ramp(cx - 33.0, cz, cx - 18.5, arch_y, cz, 4.6, _m_stone)
	_add_ground_ramp(cx + 33.0, cz, cx + 18.5, arch_y, cz, 4.6, _m_stone)

	# Shaded Hidden Alcove beneath the East arch with loot
	var g_mid := _h(cx + 10.5, cz)
	_add_box(Vector3(cx + 10.5, g_mid + 1.1, cz + 3.2), Vector3(7.0, 2.2, 0.8), _m_stone)
	_add_light(Vector3(cx + 10.5, g_mid + 3.5, cz), Color(1.0, 0.65, 0.25), 3.0, 15.0)

	# Northbound Jump Pad on the West Viaduct Span launching onto Building1/2 rooftops!
	_add_jump_pad(Vector3(cx - 10.0, arch_y, cz - 1.0), Vector3(-6.0, 31.0, -25.0), Color(0.15, 0.92, 1.0), 2.1)

	_reg_pickup("weapon", WeaponDB.WeaponId.QUAD_ROCKET, Vector3(cx + 10.5, g_mid + 0.6, cz)) # hidden under arch
	_reg_pickup("health", 0, Vector3(cx + 12.0, arch_y + 0.6, cz)) # east span top
	_reg_pickup("ammo", 0, Vector3(cx - 14.0, arch_y + 0.6, cz)) # west span top
	_reg_barrel(Vector3(cx, _h(cx, cz), cz))

func _build_west_quarry_silo() -> void:
	var cx := 108.0
	var cz := -168.0
	var base_y := _h_max_footprint(cx, cz, 12.0, 12.0)
	var silo_h := 12.5
	var top_y := base_y + silo_h

	_reg_landmark("west_quarry", "WEST QUARRY SILOS", "Twin Industrial Silos & Lookout", Vector3(cx, top_y, cz), 25.0)

	# Twin giant steel cylinders (South Silo @ cz+6.5, North Silo @ cz-6.5)
	var s1z := cz + 6.5
	var s2z := cz - 6.5
	var low1 := _h(cx, s1z) - 7.0
	var h1 := maxf(top_y - low1, 6.0)
	_add_cyl(Vector3(cx, low1 + h1 * 0.5, s1z), 5.2, h1, _m_steel, 14, true)
	var low2 := _h(cx, s2z) - 7.0
	var h2 := maxf(top_y - low2, 6.0)
	_add_cyl(Vector3(cx, low2 + h2 * 0.5, s2z), 5.2, h2, _m_steel, 14, true)

	# Decorative yellow hazard bands around silos
	_add_cyl(Vector3(cx, top_y - 1.2, s1z), 5.35, 0.7, _m_hazard_yellow, 14, false)
	_add_cyl(Vector3(cx, top_y - 1.2, s2z), 5.35, 0.7, _m_hazard_yellow, 14, false)

	# Walkable catwalk bridge connecting the tops of the two silos + guardrails
	_add_slab(cx, top_y, cz, 4.2, 13.0, 0.5, _m_grate)
	_add_cover_edge(Vector3(cx + 4.4, top_y, s2z - 2.5), Vector3(cx + 4.4, top_y, s2z + 2.5), 1.1, 0.35, _m_steel_dark)

	# Two-flight steel stair ramp climbing cleanly up the East side of the twin silos
	var mid_y := base_y + 6.2
	_add_ground_ramp(cx + 8.5, s1z + 14.0, cx + 8.5, mid_y, s1z + 0.5, 3.2, _m_grate, _m_steel)
	_add_slab(cx + 8.5, mid_y, s1z - 1.5, 4.4, 4.4, 0.45, _m_grate)
	_add_pillar(cx + 8.5, s1z - 1.5, mid_y - 0.3, 1.2, 1.2, _m_steel_dark, 6.0, true)
	_add_ramp(Vector3(cx + 8.5, mid_y, s1z - 3.2), Vector3(cx + 8.5, top_y, s2z - 1.5), 3.0, 0.4, _m_grate, _m_steel, 0.2)
	_add_slab(cx + 6.2, top_y, s2z - 1.5, 5.5, 4.2, 0.45, _m_grate)

	# Eastbound Jump Pad on South Silo top launching up onto Building6's rooftop!
	_add_jump_pad(Vector3(cx + 1.5, top_y, s1z), Vector3(24.0, 29.0, 18.0), Color(1.0, 0.78, 0.12), 2.1)

	_reg_pickup("weapon", WeaponDB.WeaponId.RAILGUN, Vector3(cx, top_y + 0.6, s2z)) # north silo top
	_reg_pickup("weapon", WeaponDB.WeaponId.GRENADE_LAUNCHER, Vector3(cx, _h(cx, cz) + 0.6, cz)) # tucked between silos at ground
	_reg_pickup("health", 0, Vector3(cx + 8.0, mid_y + 0.6, s1z - 3.2)) # mid landing
	_reg_barrel(Vector3(cx + 2.5, _h(cx + 2.5, cz), cz))

# ------------------------------------------------------------------------------
# STREET-LEVEL COVER, PARKOUR CRATES & CONNECTING ALLEYS
# ------------------------------------------------------------------------------

func _build_street_cover_and_parkour() -> void:
	# Tactical Jersey Barriers & Crate Clusters placed around open plazas so ground combat
	# has tight sightline breaks, flanking cover, and climbable parkour hops!
	var barrier_specs: Array = [
		# West Plaza (between Citadel and Crane Yard)
		[Vector3(246.0, 0.0, -126.0), 0.0],
		[Vector3(242.0, 0.0, -158.0), 35.0],
		[Vector3(232.0, 0.0, -112.0), -25.0],
		# East Plaza (between Citadel and East Bunker)
		[Vector3(312.0, 0.0, -118.0), 15.0],
		[Vector3(314.0, 0.0, -158.0), -20.0],
		# North Courtyard (between Citadel and North Skyway)
		[Vector3(256.0, 0.0, -178.0), 10.0],
		[Vector3(298.0, 0.0, -182.0), -18.0],
		[Vector3(276.0, 0.0, -192.0), 0.0],
		# South Courtyard (between Citadel and Building1/2)
		[Vector3(252.0, 0.0, -104.0), 25.0],
		[Vector3(304.0, 0.0, -100.0), -30.0],
		# Outer Trail Markers / Roadblocks guiding exploration outward
		[Vector3(382.0, 0.0, -148.0), 85.0],
		[Vector3(172.0, 0.0, -162.0), 70.0],
		[Vector3(282.0, 0.0, -258.0), 5.0],
		[Vector3(288.0, 0.0, -48.0), -10.0],
	]

	for spec in barrier_specs:
		var p: Vector3 = spec[0]
		var yaw: float = spec[1]
		var gy := _h(p.x, p.z)
		# Concrete jersey barrier sunk 1.5m into terrain, standing 1.35m tall
		_add_box(Vector3(p.x, gy - 0.1, p.z), Vector3(5.6, 2.9, 1.05), _m_concrete, Vector3(0.0, yaw, 0.0), true)
		_add_box(Vector3(p.x, gy + 1.38, p.z), Vector3(5.6, 0.22, 1.12), _m_hazard_yellow, Vector3(0.0, yaw, 0.0), false)

	# Climbable Stepped Crate Clusters (give mini verticality & quick cover anywhere in the courtyards!)
	var crate_clusters: Array = [
		Vector3(248.0, 0.0, -144.0),
		Vector3(308.0, 0.0, -138.0),
		Vector3(264.0, 0.0, -172.0),
		Vector3(294.0, 0.0, -108.0),
		Vector3(236.0, 0.0, -180.0),
		Vector3(322.0, 0.0, -174.0),
	]
	for cp in crate_clusters:
		var gy := _h(cp.x, cp.z)
		_add_pillar(cp.x, cp.z, gy + 1.9, 2.4, 2.4, _m_wood, 3.0, true)
		_add_pillar(cp.x + 2.5, cp.z + 0.6, gy + 3.4, 2.2, 2.2, _m_olive, 3.0, true)
		_add_pillar(cp.x - 1.6, cp.z + 2.1, gy + 1.2, 1.8, 1.8, _m_wood, 3.0, true)

	# Add a few extra street-level barrels near choke points
	for bp in [
		Vector3(244.0, 0.0, -138.0),
		Vector3(314.0, 0.0, -146.0),
		Vector3(276.0, 0.0, -186.0),
		Vector3(260.0, 0.0, -98.0),
	]:
		_reg_barrel(Vector3(bp.x, _h(bp.x, bp.z), bp.z))
