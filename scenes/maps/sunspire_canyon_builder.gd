class_name SunspireCanyonBuilder
extends ProceduralMapBase

# Sunspire Canyon: Golden-hour desert sandstone gorge, ancient 4-tier Solar Ziggurat,
# monumental Canyon Archway, Oasis Bazaar, Redrock Mesa, Windmill Outpost, and 4 outer
# desert canyon buttes with ground & rooftop combat plus desert updraft jump pads.

var _m_sand: StandardMaterial3D
var _m_sandstone: StandardMaterial3D
var _m_sandstone_dark: StandardMaterial3D
var _m_terracotta: StandardMaterial3D
var _m_adobe: StandardMaterial3D
var _m_wood: StandardMaterial3D
var _m_wood_dark: StandardMaterial3D
var _m_cloth_teal: StandardMaterial3D
var _m_cloth_ochre: StandardMaterial3D
var _m_water: StandardMaterial3D
var _m_foliage: StandardMaterial3D
var _m_gold: StandardMaterial3D
var _m_glow_gold: StandardMaterial3D
var _m_glow_teal: StandardMaterial3D

static func build() -> Dictionary:
	var b := SunspireCanyonBuilder.new()
	return b._execute()

func _execute() -> Dictionary:
	_init_map_root("SunspireCanyonMap")
	_init_materials()

	_add_environment(
		Color(0.18, 0.46, 0.82),    # Crisp desert azure zenith
		Color(0.95, 0.72, 0.44),    # Warm golden horizon
		Color(0.55, 0.34, 0.20),    # Red desert earth
		Color(0.88, 0.62, 0.38),    # Sunlit sandstone haze
		Vector3(-36.0, 42.0, 0.0),  # Golden hour sun
		Color(1.0, 0.90, 0.72),
		1.55,
		Color(0.58, 0.46, 0.34),
		0.62,
		true,
		Color(0.88, 0.68, 0.46),
		0.0014
	)
	_add_world_boundary_walls(148.0, 240.0)

	_build_canyon_floor_and_walls()
	_build_solar_ziggurat()
	_build_canyon_archway()
	_build_oasis_bazaar()
	_build_redrock_mesa()
	_build_windmill_outpost()
	_build_corner_buttes()
	_build_canyon_cover_and_bridges()

	return _finalize_result(func(_xz: Vector3) -> float: return 0.0)

func _init_materials() -> void:
	if _is_headless:
		return
	_m_sand = _get_mat(Color(0.82, 0.64, 0.42), 0.02, 0.94)
	_m_sandstone = _get_mat(Color(0.76, 0.47, 0.28), 0.04, 0.90)
	_m_sandstone_dark = _get_mat(Color(0.56, 0.31, 0.18), 0.05, 0.92)
	_m_terracotta = _get_mat(Color(0.68, 0.29, 0.18), 0.06, 0.85)
	_m_adobe = _get_mat(Color(0.85, 0.73, 0.55), 0.02, 0.88)
	_m_wood = _get_mat(Color(0.50, 0.33, 0.18), 0.04, 0.86)
	_m_wood_dark = _get_mat(Color(0.32, 0.20, 0.11), 0.06, 0.88)
	_m_cloth_teal = _get_mat(Color(0.14, 0.56, 0.60), 0.02, 0.82)
	_m_cloth_ochre = _get_mat(Color(0.88, 0.55, 0.14), 0.02, 0.82)
	_m_water = _get_mat(Color(0.12, 0.68, 0.72), 0.35, 0.14, Color(0.06, 0.34, 0.38), 0.35)
	_m_foliage = _get_mat(Color(0.24, 0.48, 0.20), 0.02, 0.85)
	_m_gold = _get_mat(Color(0.92, 0.74, 0.24), 0.82, 0.24)
	_m_glow_gold = _get_mat(Color(1.0, 0.82, 0.26), 0.3, 0.2, Color(1.0, 0.74, 0.18), 2.3)
	_m_glow_teal = _get_mat(Color(0.18, 0.92, 0.95), 0.2, 0.2, Color(0.14, 0.88, 0.92), 2.0)

# ------------------------------------------------------------------------------
# DESERT CANYON FLOOR & NATURAL ENCIRCLING REDROCK CLIFF WALLS
# ------------------------------------------------------------------------------

func _build_canyon_floor_and_walls() -> void:
	# Wide solid desert floor at Y = 0
	_add_slab(0.0, 0.0, 0.0, 320.0, 320.0, 4.0, _m_sand)

	# Decorative dry canyon floor sandstone flagstones & riverbed depressions (visual only)
	_add_box(Vector3(0.0, 0.02, 0.0), Vector3(54.0, 0.06, 54.0), _m_adobe, Vector3.ZERO, false, 0)
	_add_box(Vector3(0.0, 0.02, 0.0), Vector3(14.0, 0.05, 165.0), _m_sandstone, Vector3.ZERO, false, 0)
	_add_box(Vector3(0.0, 0.02, 0.0), Vector3(165.0, 0.05, 14.0), _m_sandstone, Vector3.ZERO, false, 0)

	# Dramatic stepped Redrock Canyon Cliffs ringing the arena at radius ~145m
	var rng := RandomNumberGenerator.new()
	rng.seed = 55102026
	for i in range(30):
		var ang := (float(i) / 30.0) * TAU
		var dist := rng.randf_range(140.0, 158.0)
		var cx := cos(ang) * dist
		var cz := sin(ang) * dist
		var h1 := rng.randf_range(26.0, 56.0)
		var w := rng.randf_range(30.0, 48.0)
		var d := rng.randf_range(18.0, 30.0)
		var yaw := rad_to_deg(-ang)
		_add_box(Vector3(cx, h1 * 0.5, cz), Vector3(w, h1, d), _m_sandstone, Vector3(0.0, yaw, 0.0), true)
		_add_box(Vector3(cx, h1 + 8.0, cz), Vector3(w * 0.72, 16.0, d * 0.72), _m_sandstone_dark, Vector3(0.0, yaw, 0.0), false)

# ------------------------------------------------------------------------------
# POI 1: SOLAR ZIGGURAT (0, 0, 0) — 4-Tier Stepped Desert Temple & Inner Vault
# ------------------------------------------------------------------------------

func _build_solar_ziggurat() -> void:
	_reg_landmark("solar_ziggurat", "SOLAR ZIGGURAT", "4-Tier Sun Temple & Inner Vault", Vector3(0.0, 8.0, 0.0), 30.0)
	_reg_spawn_point(Vector3(0.0, 16.5, 0.0))
	_reg_spawn_point(Vector3(24.0, 0.5, 24.0))
	_reg_spawn_point(Vector3(-24.0, 0.5, -24.0))

	# Tier 1 Base (Y = 0 -> 4.5): 4 corner masonry blocks leaving a wide 10m cross-tunnel right through ground level!
	for sx in [-13.5, 13.5]:
		for sz in [-13.5, 13.5]:
			_add_box(Vector3(sx, 2.25, sz), Vector3(17.0, 4.5, 17.0), _m_sandstone)
	# Ceiling over the ground cross-tunnel (leaves 7m x 7m central skylight shaft!)
	_add_slab(0.0, 4.5, -13.5, 10.0, 17.0, 0.8, _m_sandstone_dark)
	_add_slab(0.0, 4.5, 13.5, 10.0, 17.0, 0.8, _m_sandstone_dark)
	_add_slab(-13.5, 4.5, 0.0, 17.0, 10.0, 0.8, _m_sandstone_dark)
	_add_slab(13.5, 4.5, 0.0, 17.0, 10.0, 0.8, _m_sandstone_dark)

	# Tier 2 Terrace (Y = 4.5 -> 9.0): 32m x 32m ring around central shaft
	_add_box(Vector3(0.0, 6.75, -10.5), Vector3(32.0, 4.5, 11.0), _m_adobe)
	_add_box(Vector3(0.0, 6.75, 10.5), Vector3(32.0, 4.5, 11.0), _m_adobe)
	_add_box(Vector3(-10.5, 6.75, 0.0), Vector3(11.0, 4.5, 10.0), _m_adobe)
	_add_box(Vector3(10.5, 6.75, 0.0), Vector3(11.0, 4.5, 10.0), _m_adobe)

	# Tier 3 Terrace (Y = 9.0 -> 13.5): 22m x 22m ring around central 7m shaft
	_add_box(Vector3(0.0, 11.25, -7.5), Vector3(22.0, 4.5, 7.0), _m_sandstone)
	_add_box(Vector3(0.0, 11.25, 7.5), Vector3(22.0, 4.5, 7.0), _m_sandstone)
	_add_box(Vector3(-7.5, 11.25, 0.0), Vector3(7.0, 4.5, 8.0), _m_sandstone)
	_add_box(Vector3(7.5, 11.25, 0.0), Vector3(7.0, 4.5, 8.0), _m_sandstone)

	# Tier 4 Summit Altar (Y = 13.5 -> 16.5): 13m x 13m open colonnade with Golden Sun Disk!
	for sx in [-5.2, 5.2]:
		for sz in [-5.2, 5.2]:
			_add_pillar_range(sx, sz, 13.5, 22.0, 1.8, 1.8, _m_adobe)
			_add_box(Vector3(sx, 22.4, sz), Vector3(2.2, 0.6, 2.2), _m_gold, Vector3.ZERO, false)
	# Golden Sun-Disk Obelisk floating above the temple summit
	_add_box(Vector3(0.0, 24.5, 0.0), Vector3(5.4, 5.4, 1.2), _m_gold, Vector3(0.0, 0.0, 45.0), false)
	_add_box(Vector3(0.0, 24.5, 0.0), Vector3(3.2, 3.2, 1.4), _m_glow_gold, Vector3(0.0, 0.0, 45.0), false)

	# 4 Grand Temple Stair-Ramps climbing straight up all 4 cardinal sides (Y=0 -> Y=13.5)!
	_add_ramp(Vector3(0.0, 0.0, -34.0), Vector3(0.0, 13.5, -10.5), 5.6, 0.8, _m_adobe, _m_sandstone_dark, 0.5)
	_add_ramp(Vector3(0.0, 0.0, 34.0), Vector3(0.0, 13.5, 10.5), 5.6, 0.8, _m_adobe, _m_sandstone_dark, 0.5)
	_add_ramp(Vector3(-34.0, 0.0, 0.0), Vector3(-10.5, 13.5, 0.0), 5.6, 0.8, _m_adobe, _m_sandstone_dark, 0.5)
	_add_ramp(Vector3(34.0, 0.0, 0.0), Vector3(10.5, 13.5, 0.0), 5.6, 0.8, _m_adobe, _m_sandstone_dark, 0.5)

	# Central Ground Vault Updraft Jump Pad launching straight up through the 7m skylight shaft to the Summit!
	_add_jump_pad(Vector3(0.0, 0.0, 0.0), Vector3(0.0, 35.0, 0.0), Color(1.0, 0.82, 0.20), 2.8)
	_add_light(Vector3(0.0, 4.0, 0.0), Color(1.0, 0.78, 0.28), 4.5, 28.0)

	_reg_pickup("weapon", WeaponDB.WeaponId.BFG_CANNON, Vector3(0.0, 14.1, -6.5))
	_reg_pickup("weapon", WeaponDB.WeaponId.GRAVITY_CANNON, Vector3(0.0, 14.1, 6.5))
	_reg_pickup("weapon", WeaponDB.WeaponId.SAWBLADE_LAUNCHER, Vector3(-13.5, 5.1, -13.5))
	_reg_pickup("weapon", WeaponDB.WeaponId.DOUBLE_BARREL, Vector3(13.5, 5.1, 13.5))
	_reg_pickup("weapon", WeaponDB.WeaponId.HAND_CANNON, Vector3(13.5, 5.1, -13.5))
	_reg_pickup("weapon", WeaponDB.WeaponId.BURST_RIFLE, Vector3(-13.5, 5.1, 13.5))
	_reg_pickup("health", 0, Vector3(8.0, 0.6, 0.0))
	_reg_pickup("ammo", 0, Vector3(-8.0, 0.6, 0.0))
	_reg_pickup("grapple", 0, Vector3(0.0, 0.6, 8.0))
	_reg_pickup("grapple", 0, Vector3(0.0, 0.6, -8.0))
	_reg_barrel(Vector3(12.0, 4.5, 12.0))
	_reg_barrel(Vector3(-12.0, 4.5, -12.0))
	_reg_barrel(Vector3(0.0, 9.0, -14.0))

# ------------------------------------------------------------------------------
# POI 2: NORTH — CANYON ARCHWAY (0, 0, -82)
# ------------------------------------------------------------------------------

func _build_canyon_archway() -> void:
	var cx := 0.0
	var cz := -82.0
	var arch_y := 13.5

	_reg_landmark("canyon_archway", "CANYON ARCHWAY", "Colossal Sandstone Bridge & Gorge", Vector3(cx, arch_y, cz), 29.0)
	_reg_spawn_point(Vector3(cx, arch_y + 0.5, cz))

	# Twin Colossal Sandstone Bridge Buttresses framing a 26m wide canyon pass
	_add_box(Vector3(cx - 21.0, arch_y * 0.5, cz), Vector3(16.0, arch_y, 16.0), _m_sandstone)
	_add_box(Vector3(cx + 21.0, arch_y * 0.5, cz), Vector3(16.0, arch_y, 16.0), _m_sandstone)

	# Upper Double-Wide Natural Rock Arch Span (Y = 13.5)
	_add_slab(cx, arch_y, cz, 58.0, 12.0, 2.6, _m_sandstone_dark)
	# Arch corbel supports underneath
	_add_box(Vector3(cx - 12.0, arch_y - 3.0, cz), Vector3(5.0, 4.0, 12.5), _m_sandstone)
	_add_box(Vector3(cx + 12.0, arch_y - 3.0, cz), Vector3(5.0, 4.0, 12.5), _m_sandstone)

	# Upper Bridge Battlements & Shaded Canopy
	_add_cover_edge(Vector3(cx - 26.0, arch_y, cz + 5.6), Vector3(cx + 26.0, arch_y, cz + 5.6), 1.25, 0.55, _m_adobe, 8.0)
	_add_cover_edge(Vector3(cx - 26.0, arch_y, cz - 5.6), Vector3(cx + 26.0, arch_y, cz - 5.6), 1.25, 0.55, _m_adobe, 8.0)

	# Smooth Canyon Ramps climbing onto both ends of the Archway from ground level!
	_add_ramp(Vector3(cx - 50.0, 0.0, cz + 6.0), Vector3(cx - 28.0, arch_y, cz), 5.0, 0.7, _m_sandstone, _m_sandstone_dark, 0.5)
	_add_ramp(Vector3(cx + 50.0, 0.0, cz + 6.0), Vector3(cx + 28.0, arch_y, cz), 5.0, 0.7, _m_sandstone, _m_sandstone_dark, 0.5)

	# Ground-to-Arch Jump Pad tucked inside the shaded canyon pass + Southbound Launch Pad!
	_add_jump_pad(Vector3(cx - 8.0, 0.0, cz + 9.0), Vector3(4.0, 31.0, -7.0), Color(0.18, 0.92, 0.95), 2.2)
	_add_jump_pad(Vector3(cx, arch_y, cz + 3.5), Vector3(0.0, 27.0, 34.0), Color(1.0, 0.78, 0.18), 2.2)

	_reg_pickup("weapon", WeaponDB.WeaponId.SNIPER, Vector3(cx, arch_y + 0.6, cz - 1.5))
	_reg_pickup("weapon", WeaponDB.WeaponId.ROCKET_LAUNCHER, Vector3(cx, 0.6, cz))
	_reg_pickup("health", 0, Vector3(cx - 10.0, arch_y + 0.6, cz))
	_reg_pickup("ammo", 0, Vector3(cx + 10.0, arch_y + 0.6, cz))
	_reg_barrel(Vector3(cx + 6.0, 0.0, cz + 3.0))
	_reg_barrel(Vector3(cx - 15.0, arch_y, cz))

# ------------------------------------------------------------------------------
# POI 3: SOUTH — OASIS BAZAAR (0, 0, 82)
# ------------------------------------------------------------------------------

func _build_oasis_bazaar() -> void:
	var cx := 0.0
	var cz := 82.0

	_reg_landmark("oasis_bazaar", "OASIS BAZAAR", "Turquoise Pool & Market Rooftops", Vector3(cx, 3.0, cz), 30.0)
	_reg_spawn_point(Vector3(cx, 0.5, cz - 14.0))

	# Turquoise Oasis Water Pool in the center of the bazaar (shallow decorative basin)
	_add_box(Vector3(cx, 0.15, cz), Vector3(16.0, 0.3, 12.0), _m_water, Vector3.ZERO, false)
	# Stone pool rim
	_add_cover_edge(Vector3(cx - 8.4, 0.0, cz - 6.4), Vector3(cx + 8.4, 0.0, cz - 6.4), 0.55, 0.7, _m_adobe, 4.0)
	_add_cover_edge(Vector3(cx - 8.4, 0.0, cz + 6.4), Vector3(cx + 8.4, 0.0, cz + 6.4), 0.55, 0.7, _m_adobe, 4.0)

	# Stylised Desert Palm Trees around the Oasis!
	for palm_off in [Vector3(-10.0, 0.0, -7.5), Vector3(10.0, 0.0, -7.5), Vector3(-10.0, 0.0, 7.5), Vector3(10.0, 0.0, 7.5)]:
		var pp: Vector3 = Vector3(cx, 0.0, cz) + palm_off
		_add_cyl(Vector3(pp.x, 4.2, pp.z), 0.45, 8.4, _m_wood, 8, true)
		_add_box(Vector3(pp.x, 8.6, pp.z), Vector3(4.6, 0.5, 1.4), _m_foliage, Vector3(0.0, 20.0, 10.0), false)
		_add_box(Vector3(pp.x, 8.6, pp.z), Vector3(1.4, 0.5, 4.6), _m_foliage, Vector3(-10.0, 20.0, 0.0), false)

	# 4 Terraced Mudbrick Adobe Market Buildings around the Oasis (climbable flat roofs at Y = 5.5)
	var houses: Array = [
		[Vector3(cx - 18.0, 0.0, cz - 10.0), Vector3(11.0, 5.5, 11.0), _m_cloth_teal],
		[Vector3(cx + 18.0, 0.0, cz - 10.0), Vector3(11.0, 5.5, 11.0), _m_cloth_ochre],
		[Vector3(cx - 18.0, 0.0, cz + 12.0), Vector3(12.0, 6.5, 10.0), _m_cloth_ochre],
		[Vector3(cx + 18.0, 0.0, cz + 12.0), Vector3(12.0, 6.5, 10.0), _m_cloth_teal],
	]
	for h in houses:
		var hp: Vector3 = h[0]
		var hs: Vector3 = h[1]
		var awning_mat: StandardMaterial3D = h[2]
		_add_box(Vector3(hp.x, hs.y * 0.5, hp.z), hs, _m_adobe)
		_add_cover_edge(Vector3(hp.x - hs.x * 0.48, hs.y, hp.z - hs.z * 0.48), Vector3(hp.x + hs.x * 0.48, hs.y, hp.z - hs.z * 0.48), 1.0, 0.35, _m_terracotta, 3.0)
		# Colorful market cloth awning projecting toward the oasis
		var in_x := -signf(hp.x - cx)
		_add_box(Vector3(hp.x + in_x * (hs.x * 0.5 + 2.2), 3.4, hp.z), Vector3(4.4, 0.18, 6.5), awning_mat, Vector3(0.0, 0.0, in_x * 12.0), false)

	# Wooden Market Bridges connecting the Adobe Rooftops & Ramps from Ground!
	_add_slab(cx - 18.0, 5.5, cz + 1.0, 4.2, 12.0, 0.45, _m_wood)
	_add_slab(cx + 18.0, 5.5, cz + 1.0, 4.2, 12.0, 0.45, _m_wood)
	_add_slab(cx, 6.5, cz + 13.0, 26.0, 4.2, 0.5, _m_wood)
	_add_ramp(Vector3(cx - 18.0, 0.0, cz - 26.0), Vector3(cx - 18.0, 5.5, cz - 15.5), 3.6, 0.45, _m_wood, _m_wood_dark, 0.3)
	_add_ramp(Vector3(cx + 18.0, 0.0, cz - 26.0), Vector3(cx + 18.0, 5.5, cz - 15.5), 3.6, 0.45, _m_wood, _m_wood_dark, 0.3)

	# Northbound Oasis Updraft Jump Pad launching back toward Solar Ziggurat!
	_add_jump_pad(Vector3(cx, 6.5, cz + 12.5), Vector3(0.0, 31.0, -34.0), Color(0.18, 0.92, 0.95), 2.2)

	_reg_pickup("weapon", WeaponDB.WeaponId.SHOTGUN, Vector3(cx - 18.0, 6.1, cz - 10.0))
	_reg_pickup("weapon", WeaponDB.WeaponId.SMG, Vector3(cx + 18.0, 6.1, cz - 10.0))
	_reg_pickup("weapon", WeaponDB.WeaponId.FLAMETHROWER, Vector3(cx, 7.1, cz + 13.0))
	_reg_pickup("health", 0, Vector3(cx, 0.6, cz - 9.0))
	_reg_pickup("ammo", 0, Vector3(cx, 0.6, cz + 9.0))
	_reg_pickup("grapple", 0, Vector3(cx + 8.0, 0.6, cz - 13.0))
	_reg_barrel(Vector3(cx - 10.0, 0.0, cz))
	_reg_barrel(Vector3(cx + 10.0, 0.0, cz))

# ------------------------------------------------------------------------------
# POI 4: EAST — REDROCK MESA (84, 0, 0)
# ------------------------------------------------------------------------------

func _build_redrock_mesa() -> void:
	var cx := 84.0
	var cz := 0.0
	var y1 := 6.0
	var y2 := 13.0

	_reg_landmark("redrock_mesa", "REDROCK MESA", "Stepped Canyon Plateau & Overlook", Vector3(cx, y2, cz), 28.0)
	_reg_spawn_point(Vector3(cx, y2 + 0.5, cz))

	# Stepped layered sandstone mesa
	_add_box(Vector3(cx, y1 * 0.5, cz), Vector3(36.0, y1, 44.0), _m_sandstone)
	_add_box(Vector3(cx + 6.0, (y1 + y2) * 0.5, cz), Vector3(22.0, y2 - y1, 30.0), _m_sandstone_dark)

	# Ancient Stone Watch Pavilion on Mesa Summit
	for sz in [-6.0, 6.0]:
		_add_pillar_range(cx + 2.0, cz + sz, y2, y2 + 5.0, 1.4, 1.4, _m_adobe)
		_add_pillar_range(cx + 11.0, cz + sz, y2, y2 + 5.0, 1.4, 1.4, _m_adobe)
	_add_slab(cx + 6.5, y2 + 5.2, cz, 12.0, 15.0, 0.7, _m_terracotta)
	_add_cover_edge(Vector3(cx - 4.5, y2, cz - 14.5), Vector3(cx - 4.5, y2, cz + 14.5), 1.2, 0.45, _m_sandstone, 6.0)

	# Winding canyon trails climbing up both tiers
	_add_ramp(Vector3(cx - 26.0, 0.0, cz - 14.0), Vector3(cx - 17.5, y1, cz - 14.0), 5.0, 0.65, _m_sandstone, null, 0.5)
	_add_ramp(Vector3(cx - 26.0, 0.0, cz + 14.0), Vector3(cx - 17.5, y1, cz + 14.0), 5.0, 0.65, _m_sandstone, null, 0.5)
	_add_ramp(Vector3(cx - 11.0, y1, cz - 18.0), Vector3(cx - 5.0, y2, cz - 8.0), 4.2, 0.55, _m_wood, _m_wood_dark, 0.3)
	_add_ramp(Vector3(cx - 11.0, y1, cz + 18.0), Vector3(cx - 5.0, y2, cz + 8.0), 4.2, 0.55, _m_wood, _m_wood_dark, 0.3)

	# Westbound Mesa Slingshot Jump Pad launching right toward the Solar Ziggurat!
	_add_jump_pad(Vector3(cx - 2.0, y2, cz), Vector3(-36.0, 27.0, 0.0), Color(1.0, 0.78, 0.18), 2.3)

	_reg_pickup("weapon", WeaponDB.WeaponId.MINIGUN, Vector3(cx + 6.5, y2 + 0.6, cz))
	_reg_pickup("weapon", WeaponDB.WeaponId.PLASMA_RIFLE, Vector3(cx - 12.0, y1 + 0.6, cz))
	_reg_pickup("health", 0, Vector3(cx + 6.5, y2 + 0.6, cz - 9.0))
	_reg_pickup("ammo", 0, Vector3(cx + 6.5, y2 + 0.6, cz + 9.0))
	_reg_pickup("grapple", 0, Vector3(cx - 12.0, y1 + 0.6, cz + 9.0))
	_reg_barrel(Vector3(cx - 11.0, y1, cz - 5.0))
	_reg_barrel(Vector3(cx - 11.0, y1, cz + 5.0))

# ------------------------------------------------------------------------------
# POI 5: WEST — WINDMILL OUTPOST (-84, 0, 0)
# ------------------------------------------------------------------------------

func _build_windmill_outpost() -> void:
	var cx := -84.0
	var cz := 0.0
	var y1 := 5.5
	var y2 := 12.0

	_reg_landmark("windmill_outpost", "WINDMILL OUTPOST", "Frontier Adobe Fort & Watchtower", Vector3(cx, y1 + 3.0, cz), 28.0)
	_reg_spawn_point(Vector3(cx, 0.5, cz))

	# Fortified Adobe Courtyard Walls with wide East & North/South gates
	_add_box(Vector3(cx - 15.0, 2.8, cz), Vector3(1.8, 5.6, 30.0), _m_adobe)
	_add_box(Vector3(cx, 2.8, cz - 15.0), Vector3(28.0, 5.6, 1.8), _m_adobe)
	_add_box(Vector3(cx, 2.8, cz + 15.0), Vector3(28.0, 5.6, 1.8), _m_adobe)
	_add_box(Vector3(cx + 14.0, 2.8, cz - 10.0), Vector3(1.8, 5.6, 10.0), _m_adobe)
	_add_box(Vector3(cx + 14.0, 2.8, cz + 10.0), Vector3(1.8, 5.6, 10.0), _m_adobe)

	# Walkable Fort Rampart Catwalks at Y = 5.5
	_add_slab(cx - 12.0, y1, cz, 5.5, 29.0, 0.55, _m_wood)
	_add_slab(cx, y1, cz - 12.5, 26.0, 4.8, 0.55, _m_wood)
	_add_slab(cx, y1, cz + 12.5, 26.0, 4.8, 0.55, _m_wood)
	_add_ramp(Vector3(cx + 8.0, 0.0, cz - 10.5), Vector3(cx - 6.0, y1, cz - 10.5), 3.6, 0.45, _m_wood, _m_wood_dark, 0.3)
	_add_ramp(Vector3(cx + 8.0, 0.0, cz + 10.5), Vector3(cx - 6.0, y1, cz + 10.5), 3.6, 0.45, _m_wood, _m_wood_dark, 0.3)

	# Frontier Wooden Windmill Watchtower at West side (Y = 12.0 deck + giant crossed windmill blades!)
	for sx in [-13.5, -6.5]:
		for sz in [-4.0, 4.0]:
			_add_pillar_range(cx + sx, cz + sz, 0.0, y2, 1.1, 1.1, _m_wood_dark)
	_add_slab(cx - 10.0, y2, cz, 9.5, 10.5, 0.65, _m_wood)
	_add_ramp(Vector3(cx - 12.0, y1, cz - 12.0), Vector3(cx - 12.0, y2, cz - 4.8), 3.0, 0.4, _m_wood, _m_wood_dark, 0.2)
	# Windmill Mast & Static Crossed Wooden Blades (iconic silhouette!)
	_add_pillar_range(cx - 13.0, cz, y2, y2 + 10.0, 1.4, 1.4, _m_wood_dark)
	_add_box(Vector3(cx - 11.8, y2 + 8.5, cz), Vector3(0.4, 14.0, 1.6), _m_cloth_ochre, Vector3(32.0, 0.0, 0.0), false)
	_add_box(Vector3(cx - 11.8, y2 + 8.5, cz), Vector3(0.4, 1.6, 14.0), _m_cloth_ochre, Vector3(32.0, 0.0, 0.0), false)

	_add_jump_pad(Vector3(cx - 7.5, y2, cz), Vector3(36.0, 27.0, 0.0), Color(1.0, 0.78, 0.18), 2.2)

	_reg_pickup("weapon", WeaponDB.WeaponId.GRENADE_LAUNCHER, Vector3(cx - 10.0, y2 + 0.6, cz + 2.5))
	_reg_pickup("weapon", WeaponDB.WeaponId.ASSAULT_RIFLE, Vector3(cx, 0.6, cz))
	_reg_pickup("grapple", 0, Vector3(cx + 8.0, 0.6, cz))
	_reg_pickup("health", 0, Vector3(cx + 2.0, y1 + 0.6, cz - 12.5))
	_reg_pickup("ammo", 0, Vector3(cx + 2.0, y1 + 0.6, cz + 12.5))
	_reg_barrel(Vector3(cx + 6.0, 0.0, cz - 4.0))
	_reg_barrel(Vector3(cx + 6.0, 0.0, cz + 4.0))

# ------------------------------------------------------------------------------
# POIs 6-9: 4 CORNER DESERT BUTTES & WATCH SPIRES
# ------------------------------------------------------------------------------

func _build_corner_buttes() -> void:
	var buttes: Array = [
		{"id": "ne_sun_spire", "name": "NE SUN SPIRE", "sub": "Sandstone Obelisk & Cliff", "pos": Vector3(68.0, 0.0, -68.0), "wid": WeaponDB.WeaponId.RAILGUN},
		{"id": "nw_scorpion_caves", "name": "NW SCORPION ARCH", "sub": "Rock Tunnel & High Ledge", "pos": Vector3(-68.0, 0.0, -68.0), "wid": WeaponDB.WeaponId.ROCKET_LAUNCHER},
		{"id": "se_pillars", "name": "SE TEMPLE PILLARS", "sub": "Ruined Colonnade", "pos": Vector3(68.0, 0.0, 68.0), "wid": WeaponDB.WeaponId.TESLA_CANNON},
		{"id": "sw_canyon_relay", "name": "SW CANYON TOWER", "sub": "Timber Scaffolding Perch", "pos": Vector3(-68.0, 0.0, 68.0), "wid": WeaponDB.WeaponId.SNIPER},
	]

	for b in buttes:
		var p: Vector3 = b["pos"]
		var top_y := 8.5
		var sx := signf(p.x)
		var sz := signf(p.z)
		_reg_landmark(b["id"], b["name"], b["sub"], p + Vector3(0.0, top_y, 0.0), 22.0)
		_reg_spawn_point(p + Vector3(0.0, top_y + 0.5, 0.0))

		# Flat-topped desert sandstone butte with climbing ramp & obelisk spire
		_add_box(Vector3(p.x, top_y * 0.5, p.z), Vector3(20.0, top_y, 20.0), _m_sandstone)
		_add_box(Vector3(p.x + sx * 5.0, top_y + 4.5, p.z + sz * 5.0), Vector3(3.4, 9.0, 3.4), _m_terracotta)
		_add_box(Vector3(p.x + sx * 5.0, top_y + 9.4, p.z + sz * 5.0), Vector3(2.2, 0.9, 2.2), _m_glow_gold, Vector3.ZERO, false)
		_add_cover_edge(Vector3(p.x - sx * 9.5, top_y, p.z - 9.0), Vector3(p.x - sx * 9.5, top_y, p.z + 9.0), 1.15, 0.45, _m_adobe, 5.0)

		# Walkable ramp climbing up from the desert canyon floor
		_add_ramp(Vector3(p.x - sx * 24.0, 0.0, p.z - sz * 4.0), Vector3(p.x - sx * 10.0, top_y, p.z - sz * 4.0), 4.2, 0.6, _m_sandstone_dark, null, 0.4)

		# Updraft Jump Pad arcing back toward the central Solar Ziggurat!
		_add_jump_pad(Vector3(p.x - sx * 4.5, top_y, p.z - sz * 4.5), Vector3(-sx * 28.0, 29.0, -sz * 28.0), Color(1.0, 0.78, 0.18), 2.1)

		_reg_pickup("weapon", b["wid"], p + Vector3(0.0, top_y + 0.6, 0.0))
		_reg_pickup("health", 0, p + Vector3(-sx * 14.0, 0.6, -sz * 10.0))
		_reg_pickup("ammo", 0, p + Vector3(sx * 4.0, top_y + 0.6, -sz * 5.0))
		_reg_barrel(p + Vector3(-sx * 12.0, 0.0, -sz * 12.0))

# ------------------------------------------------------------------------------
# DESERT CANYON BOULDERS, COVER RUINS & TIMBER SUSPENSION BRIDGES
# ------------------------------------------------------------------------------

func _build_canyon_cover_and_bridges() -> void:
	# High Timber Suspension Bridge linking Solar Ziggurat Tier 3 (Y=13.5) East to Redrock Mesa (Y=13.0)!
	_add_ramp(Vector3(11.0, 13.5, 0.0), Vector3(68.0, 13.0, 0.0), 4.0, 0.5, _m_wood, _m_wood_dark, 0.2)
	_add_pillar_range(39.0, -1.8, 0.0, 13.0, 1.4, 1.4, _m_sandstone_dark)
	_add_pillar_range(39.0, 1.8, 0.0, 13.0, 1.4, 1.4, _m_sandstone_dark)

	# High Timber Suspension Bridge linking Solar Ziggurat Tier 3 (Y=13.5) North to Canyon Archway (Y=13.5)!
	_add_ramp(Vector3(0.0, 13.5, -11.0), Vector3(0.0, 13.5, -76.0), 4.0, 0.5, _m_wood, _m_wood_dark, 0.2)
	_add_pillar_range(-1.8, -44.0, 0.0, 13.2, 1.4, 1.4, _m_sandstone_dark)
	_add_pillar_range(1.8, -44.0, 0.0, 13.2, 1.4, 1.4, _m_sandstone_dark)

	# Scattered sandstone cover boulders & ruined walls across the open desert floor
	var boulders: Array = [
		[Vector3(36.0, 0.0, -34.0), Vector3(6.0, 3.2, 4.5), 25.0],
		[Vector3(-36.0, 0.0, -34.0), Vector3(6.5, 3.6, 4.2), -20.0],
		[Vector3(36.0, 0.0, 34.0), Vector3(5.8, 3.0, 5.0), 15.0],
		[Vector3(-36.0, 0.0, 34.0), Vector3(6.2, 3.4, 4.8), -30.0],
		[Vector3(48.0, 0.0, -14.0), Vector3(4.5, 2.2, 2.5), 10.0],
		[Vector3(48.0, 0.0, 14.0), Vector3(4.5, 2.2, 2.5), -12.0],
		[Vector3(-48.0, 0.0, -14.0), Vector3(4.5, 2.2, 2.5), -15.0],
		[Vector3(-48.0, 0.0, 14.0), Vector3(4.5, 2.2, 2.5), 18.0],
		[Vector3(-16.0, 0.0, -48.0), Vector3(5.0, 2.4, 2.2), 20.0],
		[Vector3(16.0, 0.0, -48.0), Vector3(5.0, 2.4, 2.2), -20.0],
		[Vector3(-16.0, 0.0, 48.0), Vector3(5.0, 2.4, 2.2), -15.0],
		[Vector3(16.0, 0.0, 48.0), Vector3(5.0, 2.4, 2.2), 15.0],
	]
	for b in boulders:
		var bp: Vector3 = b[0]
		var bs: Vector3 = b[1]
		var yaw: float = b[2]
		_add_box(Vector3(bp.x, bs.y * 0.5, bp.z), bs, _m_sandstone, Vector3(0.0, yaw, 0.0), true)

	# Ground-level bonus pickups & barrels along the desert floor crossroads
	_reg_pickup("weapon", WeaponDB.WeaponId.QUAD_ROCKET, Vector3(39.0, 14.1, 0.0))
	_reg_pickup("ammo", 0, Vector3(0.0, 14.1, -44.0))
	_reg_pickup("health", 0, Vector3(36.0, 0.6, -42.0))
	_reg_pickup("health", 0, Vector3(-36.0, 0.6, 42.0))
	_reg_barrel(Vector3(39.0, 13.3, 0.0))
	_reg_barrel(Vector3(0.0, 13.5, -44.0))
	_reg_barrel(Vector3(32.0, 0.0, 26.0))
	_reg_barrel(Vector3(-32.0, 0.0, -26.0))
