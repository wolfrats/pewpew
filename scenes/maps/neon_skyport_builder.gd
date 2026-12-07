class_name NeonSkyportBuilder
extends ProceduralMapBase

# Neon Skyport: Midnight floating cyberpunk rooftop megacity.
# 9 named landmarks, multi-deck Helipad Nexus, lower safety undercroft catwalks,
# twin neon skybridges, reactor turbines, Club Overdrive soundstage, cargo airdock,
# 4 corner relay islands, and a dramatic distant skyline backdrop.

var _m_asphalt: StandardMaterial3D
var _m_slate: StandardMaterial3D
var _m_steel: StandardMaterial3D
var _m_steel_dark: StandardMaterial3D
var _m_grate: StandardMaterial3D
var _m_glass: StandardMaterial3D
var _m_white: StandardMaterial3D
var _m_skyline: StandardMaterial3D
var _m_rust: StandardMaterial3D
var _m_navy: StandardMaterial3D
var _m_glow_cyan: StandardMaterial3D
var _m_glow_magenta: StandardMaterial3D
var _m_glow_amber: StandardMaterial3D
var _m_glow_lime: StandardMaterial3D
var _m_glow_red: StandardMaterial3D

static func build() -> Dictionary:
	var b := NeonSkyportBuilder.new()
	return b._execute()

func _execute() -> Dictionary:
	_init_map_root("NeonSkyportMap")
	_init_materials()

	_add_environment(
		Color(0.03, 0.04, 0.14),    # Midnight indigo zenith
		Color(0.22, 0.10, 0.34),    # Synthwave violet horizon
		Color(0.02, 0.02, 0.07),    # Abyss below
		Color(0.14, 0.07, 0.24),    # Lower haze
		Vector3(-42.0, 28.0, 0.0),  # Cool moonlight
		Color(0.72, 0.80, 1.0),
		1.05,
		Color(0.26, 0.22, 0.42),
		0.72,
		true,
		Color(0.10, 0.07, 0.20),
		0.0022
	)
	_add_world_boundary_walls(148.0, 240.0)

	_build_helipad_nexus()
	_build_undercroft_ring()
	_build_north_penthouse()
	_build_south_cargo_airdock()
	_build_east_reactor_towers()
	_build_west_club_overdrive()
	_build_corner_islands()
	_build_cardinal_skybridges()
	_build_distant_skyline()

	return _finalize_result(func(_xz: Vector3) -> float: return 0.0)

func _init_materials() -> void:
	if _is_headless:
		return
	_m_asphalt = _get_mat(Color(0.16, 0.18, 0.23), 0.18, 0.78)
	_m_slate = _get_mat(Color(0.23, 0.26, 0.34), 0.35, 0.56)
	_m_steel = _get_mat(Color(0.32, 0.38, 0.48), 0.72, 0.34)
	_m_steel_dark = _get_mat(Color(0.12, 0.14, 0.20), 0.75, 0.32)
	_m_grate = _get_mat(Color(0.20, 0.25, 0.33), 0.62, 0.48)
	_m_glass = _get_mat(Color(0.14, 0.32, 0.48), 0.85, 0.12)
	_m_white = _get_mat(Color(0.84, 0.88, 0.94), 0.15, 0.55)
	_m_skyline = _get_mat(Color(0.06, 0.07, 0.14), 0.35, 0.72)
	_m_rust = _get_mat(Color(0.62, 0.18, 0.22), 0.38, 0.52)
	_m_navy = _get_mat(Color(0.14, 0.24, 0.46), 0.42, 0.48)
	_m_glow_cyan = _get_mat(Color(0.15, 0.94, 1.0), 0.2, 0.2, Color(0.12, 0.92, 1.0), 2.4)
	_m_glow_magenta = _get_mat(Color(1.0, 0.18, 0.85), 0.2, 0.2, Color(1.0, 0.16, 0.82), 2.4)
	_m_glow_amber = _get_mat(Color(1.0, 0.74, 0.16), 0.2, 0.2, Color(1.0, 0.65, 0.12), 2.2)
	_m_glow_lime = _get_mat(Color(0.32, 1.0, 0.45), 0.2, 0.2, Color(0.25, 1.0, 0.38), 2.2)
	_m_glow_red = _get_mat(Color(1.0, 0.18, 0.18), 0.2, 0.2, Color(1.0, 0.14, 0.14), 2.6)

# ------------------------------------------------------------------------------
# POI 1: H-PAD NEXUS (0, 0, 0) — Central Skyscraper Helipad & ATC Tower
# ------------------------------------------------------------------------------

func _build_helipad_nexus() -> void:
	_reg_landmark("hpad_nexus", "H-PAD NEXUS", "Central Helipad & ATC Spire", Vector3(0.0, 2.0, 0.0), 30.0)
	_reg_spawn_point(Vector3(0.0, 0.5, 0.0))
	_reg_spawn_point(Vector3(14.0, 0.5, 14.0))
	_reg_spawn_point(Vector3(-14.0, 0.5, -14.0))

	# Main skyscraper tower trunk descending into the night clouds below
	_add_box(Vector3(0.0, -34.0, 0.0), Vector3(40.0, 62.0, 40.0), _m_steel_dark, Vector3.ZERO, true)
	# Glowing vertical architectural stripes on the main tower shaft
	for sx in [-20.1, 20.1]:
		for sz in [-12.0, 12.0]:
			_add_box(Vector3(sx, -28.0, sz), Vector3(0.3, 50.0, 1.0), _m_glow_cyan, Vector3.ZERO, false)
	for sz in [-20.1, 20.1]:
		for sx in [-12.0, 12.0]:
			_add_box(Vector3(sx, -28.0, sz), Vector3(1.0, 50.0, 0.3), _m_glow_magenta, Vector3.ZERO, false)

	# Main Helipad Deck at Y = 0 (46m x 46m)
	_add_slab(0.0, 0.0, 0.0, 46.0, 46.0, 2.8, _m_asphalt)
	# Glowing perimeter trim
	_add_box(Vector3(0.0, -0.4, -23.1), Vector3(46.4, 0.45, 0.35), _m_glow_cyan, Vector3.ZERO, false)
	_add_box(Vector3(0.0, -0.4, 23.1), Vector3(46.4, 0.45, 0.35), _m_glow_cyan, Vector3.ZERO, false)
	_add_box(Vector3(-23.1, -0.4, 0.0), Vector3(0.35, 0.45, 46.4), _m_glow_cyan, Vector3.ZERO, false)
	_add_box(Vector3(23.1, -0.4, 0.0), Vector3(0.35, 0.45, 46.4), _m_glow_cyan, Vector3.ZERO, false)

	# Illuminated "H" Helipad Deck Emblem (pure visual flush strips)
	_add_box(Vector3(-5.5, 0.05, 0.0), Vector3(1.4, 0.08, 14.0), _m_glow_amber, Vector3.ZERO, false)
	_add_box(Vector3(5.5, 0.05, 0.0), Vector3(1.4, 0.08, 14.0), _m_glow_amber, Vector3.ZERO, false)
	_add_box(Vector3(0.0, 0.05, 0.0), Vector3(11.0, 0.08, 1.4), _m_glow_amber, Vector3.ZERO, false)

	# Low perimeter tactical guardrails with wide openings for the 4 cardinal bridges
	_add_cover_edge(Vector3(-22.5, 0.0, -22.5), Vector3(22.5, 0.0, -22.5), 1.25, 0.55, _m_slate, 12.0)
	_add_cover_edge(Vector3(-22.5, 0.0, 22.5), Vector3(22.5, 0.0, 22.5), 1.25, 0.55, _m_slate, 12.0)
	_add_cover_edge(Vector3(-22.5, 0.0, -22.5), Vector3(-22.5, 0.0, 22.5), 1.25, 0.55, _m_slate, 12.0)
	_add_cover_edge(Vector3(22.5, 0.0, -22.5), Vector3(22.5, 0.0, 22.5), 1.25, 0.55, _m_slate, 12.0)

	# 4 Corner Low Cover Bunkers on the Helipad
	for sx in [-14.0, 14.0]:
		for sz in [-14.0, 14.0]:
			_add_box(Vector3(sx, 1.15, sz), Vector3(4.5, 2.3, 1.2), _m_slate, Vector3(0.0, 45.0 if sx * sz > 0 else -45.0, 0.0))

	# Elevated Upper ATC Ring Deck at Y = 11.0 (supported by 4 massive corner pylons)
	for sx in [-15.5, 15.5]:
		for sz in [-15.5, 15.5]:
			_add_pillar_range(sx, sz, 0.0, 11.0, 2.6, 2.6, _m_steel)
			_add_box(Vector3(sx, 10.2, sz), Vector3(2.9, 0.4, 2.9), _m_glow_magenta, Vector3.ZERO, false)

	# 4 Ring Slabs framing a huge open 14m x 14m sky-well over the H-pad!
	_add_slab(0.0, 11.0, -14.0, 36.0, 8.0, 0.8, _m_steel_dark)
	_add_slab(0.0, 11.0, 14.0, 36.0, 8.0, 0.8, _m_steel_dark)
	_add_slab(-14.0, 11.0, 0.0, 8.0, 20.0, 0.8, _m_steel_dark)
	_add_slab(14.0, 11.0, 0.0, 8.0, 20.0, 0.8, _m_steel_dark)
	_add_cover_edge(Vector3(-17.6, 11.0, -17.6), Vector3(17.6, 11.0, -17.6), 1.15, 0.45, _m_steel, 8.0)
	_add_cover_edge(Vector3(-17.6, 11.0, 17.6), Vector3(17.6, 11.0, 17.6), 1.15, 0.45, _m_steel, 8.0)
	_add_cover_edge(Vector3(-17.6, 11.0, -17.6), Vector3(-17.6, 11.0, 17.6), 1.15, 0.45, _m_steel, 8.0)
	_add_cover_edge(Vector3(17.6, 11.0, -17.6), Vector3(17.6, 11.0, 17.6), 1.15, 0.45, _m_steel, 8.0)

	# Twin Wide Walkable Ramps from Helipad (Y=0) up to Upper ATC Ring (Y=11)
	_add_ramp(Vector3(-19.5, 0.0, 11.0), Vector3(-19.5, 11.0, -11.0), 4.0, 0.45, _m_grate, _m_steel, 0.4)
	_add_slab(-19.5, 11.0, -13.5, 5.2, 5.2, 0.45, _m_grate)
	_add_ramp(Vector3(19.5, 0.0, -11.0), Vector3(19.5, 11.0, 11.0), 4.0, 0.45, _m_grate, _m_steel, 0.4)
	_add_slab(19.5, 11.0, 13.5, 5.2, 5.2, 0.45, _m_grate)

	# ATC Crown Sniper Spire (Y = 19.5) on the North edge of the Upper Ring
	for sx in [-4.5, 4.5]:
		for sz in [-16.5, -11.5]:
			_add_pillar_range(sx, sz, 11.0, 19.5, 1.2, 1.2, _m_steel)
	_add_slab(0.0, 19.5, -14.0, 12.0, 8.0, 0.65, _m_steel_dark)
	_add_cover_edge(Vector3(-5.8, 19.5, -10.2), Vector3(5.8, 19.5, -10.2), 1.1, 0.35, _m_glass, 3.0)
	_add_cover_edge(Vector3(-5.8, 19.5, -17.8), Vector3(5.8, 19.5, -17.8), 1.1, 0.35, _m_glass, 3.0)
	# Broadcast Antenna Spire
	_add_cyl(Vector3(0.0, 27.0, -16.2), 0.42, 15.0, _m_steel, 8, true)
	_add_box(Vector3(0.0, 34.8, -16.2), Vector3(1.1, 1.1, 1.1), _m_glow_red, Vector3.ZERO, false)

	# Central Helipad Jump Pad launching straight up onto ATC Ring / Crown!
	_add_jump_pad(Vector3(0.0, 0.0, 0.0), Vector3(0.0, 31.0, -5.0), Color(0.15, 0.95, 1.0), 2.8)
	# Upper Ring Jump Pad launching up onto ATC Crown (+19.5m)
	_add_jump_pad(Vector3(0.0, 11.0, 14.0), Vector3(0.0, 26.5, -16.0), Color(1.0, 0.22, 0.85), 2.1)

	_add_light(Vector3(0.0, 5.0, 0.0), Color(0.25, 0.88, 1.0), 4.5, 32.0)
	_add_light(Vector3(0.0, 15.0, -14.0), Color(1.0, 0.3, 0.85), 3.8, 26.0)

	_reg_pickup("weapon", WeaponDB.WeaponId.BFG_CANNON, Vector3(0.0, 20.1, -14.0))
	_reg_pickup("weapon", WeaponDB.WeaponId.QUAD_ROCKET, Vector3(0.0, 11.6, 14.0))
	_reg_pickup("weapon", WeaponDB.WeaponId.GRAVITY_CANNON, Vector3(-14.0, 11.6, 0.0))
	_reg_pickup("weapon", WeaponDB.WeaponId.TESLA_CANNON, Vector3(14.0, 11.6, 0.0))
	_reg_pickup("weapon", WeaponDB.WeaponId.SAWBLADE_LAUNCHER, Vector3(0.0, 0.6, -10.0))
	_reg_pickup("weapon", WeaponDB.WeaponId.DOUBLE_BARREL, Vector3(-8.0, 0.6, 8.0))
	_reg_pickup("weapon", WeaponDB.WeaponId.HAND_CANNON, Vector3(8.0, 0.6, -8.0))
	_reg_pickup("weapon", WeaponDB.WeaponId.BURST_RIFLE, Vector3(8.0, 0.6, 8.0))
	_reg_pickup("health", 0, Vector3(-10.0, 0.6, 0.0))
	_reg_pickup("ammo", 0, Vector3(10.0, 0.6, 0.0))
	_reg_pickup("grapple", 0, Vector3(0.0, 0.6, 10.0))

	_reg_barrel(Vector3(-8.5, 0.0, -8.5))
	_reg_barrel(Vector3(8.5, 0.0, 8.5))
	_reg_barrel(Vector3(-12.5, 11.0, -12.5))
	_reg_barrel(Vector3(12.5, 11.0, 12.5))

# ------------------------------------------------------------------------------
# LOWER UNDERCROFT SAFETY CATWALK RING (Y = -7.5)
# ------------------------------------------------------------------------------

func _build_undercroft_ring() -> void:
	var uy := -7.5
	# Ring catwalk wrapping the central tower at radius ~30m — saves players knocked off edges!
	_add_slab(0.0, uy, -29.0, 62.0, 5.5, 0.65, _m_grate)
	_add_slab(0.0, uy, 29.0, 62.0, 5.5, 0.65, _m_grate)
	_add_slab(-29.0, uy, 0.0, 5.5, 52.5, 0.65, _m_grate)
	_add_slab(29.0, uy, 0.0, 5.5, 52.5, 0.65, _m_grate)

	# 4 Recovery Jump Pads at the undercroft corners blasting straight back onto the Helipad Deck!
	for sx in [-29.0, 29.0]:
		for sz in [-29.0, 29.0]:
			_add_jump_pad(Vector3(sx, uy, sz), Vector3(-signf(sx) * 14.0, 27.0, -signf(sz) * 14.0), Color(0.28, 1.0, 0.45), 2.3)
			_add_box(Vector3(sx, uy + 0.3, sz), Vector3(5.6, 0.25, 5.6), _m_glow_lime, Vector3.ZERO, false)

	_reg_pickup("health", 0, Vector3(0.0, uy + 0.6, -29.0))
	_reg_pickup("ammo", 0, Vector3(0.0, uy + 0.6, 29.0))
	_reg_waypoint(Vector3(0.0, uy + 1.0, -29.0))
	_reg_waypoint(Vector3(0.0, uy + 1.0, 29.0))

# ------------------------------------------------------------------------------
# POI 2: NORTH — NEON PENTHOUSE (0, 4, -74)
# ------------------------------------------------------------------------------

func _build_north_penthouse() -> void:
	var cx := 0.0
	var cz := -74.0
	var y0 := 4.0
	var y1 := 11.5

	_reg_landmark("neon_penthouse", "NEON PENTHOUSE", "Skyline Terrace & Glass Lounge", Vector3(cx, y0 + 2.0, cz), 26.0)
	_reg_spawn_point(Vector3(cx, y0 + 0.5, cz))

	# Skyscraper shaft below
	_add_box(Vector3(cx, y0 - 34.0, cz), Vector3(34.0, 66.0, 28.0), _m_steel_dark)
	_add_slab(cx, y0, cz, 38.0, 32.0, 2.4, _m_slate)
	_add_box(Vector3(cx, y0 - 0.3, cz + 16.1), Vector3(38.2, 0.4, 0.3), _m_glow_magenta, Vector3.ZERO, false)

	# Perimeter glass/steel railing (open on South toward bridge)
	_add_cover_edge(Vector3(cx - 18.5, y0, cz - 15.5), Vector3(cx + 18.5, y0, cz - 15.5), 1.25, 0.45, _m_glass, 0.0)
	_add_cover_edge(Vector3(cx - 18.5, y0, cz + 15.5), Vector3(cx + 18.5, y0, cz + 15.5), 1.25, 0.45, _m_slate, 12.0)
	_add_cover_edge(Vector3(cx - 18.5, y0, cz - 15.5), Vector3(cx - 18.5, y0, cz + 15.5), 1.25, 0.45, _m_slate, 7.0)
	_add_cover_edge(Vector3(cx + 18.5, y0, cz - 15.5), Vector3(cx + 18.5, y0, cz + 15.5), 1.25, 0.45, _m_slate, 7.0)

	# Penthouse Glass Pavilion (pass-through lounge at north end) + Upper Terrace (Y=11.5)
	for sx in [-12.0, -4.0, 4.0, 12.0]:
		_add_pillar_range(cx + sx, cz - 11.0, y0, y1, 1.3, 1.3, _m_white)
		_add_pillar_range(cx + sx, cz - 1.5, y0, y1, 1.3, 1.3, _m_white)
	_add_box(Vector3(cx, y0 + 2.0, cz - 11.0), Vector3(14.0, 4.0, 0.65), _m_glass) # Rear wall
	_add_slab(cx, y1, cz - 6.2, 28.0, 12.0, 0.75, _m_slate)
	_add_cover_edge(Vector3(cx - 13.6, y1, cz - 0.5), Vector3(cx + 13.6, y1, cz - 0.5), 1.15, 0.4, _m_glass, 5.0)

	# Giant Neon Billboard Frame above Penthouse
	_add_pillar_range(cx - 11.0, cz - 11.8, y1, y1 + 11.0, 0.9, 0.9, _m_steel)
	_add_pillar_range(cx + 11.0, cz - 11.8, y1, y1 + 11.0, 0.9, 0.9, _m_steel)
	_add_box(Vector3(cx, y1 + 7.5, cz - 11.8), Vector3(21.0, 5.5, 0.55), _m_steel_dark, Vector3.ZERO, false)
	_add_box(Vector3(cx, y1 + 10.4, cz - 11.8), Vector3(22.0, 0.45, 0.7), _m_glow_magenta, Vector3.ZERO, false)
	_add_box(Vector3(cx, y1 + 4.6, cz - 11.8), Vector3(22.0, 0.45, 0.7), _m_glow_cyan, Vector3.ZERO, false)

	# Side Ramps up to Penthouse Upper Terrace
	_add_ramp(Vector3(cx - 15.8, y0, cz + 11.0), Vector3(cx - 15.8, y1, cz - 3.5), 3.6, 0.45, _m_grate, _m_steel, 0.3)
	_add_ramp(Vector3(cx + 15.8, y0, cz + 11.0), Vector3(cx + 15.8, y1, cz - 3.5), 3.6, 0.45, _m_grate, _m_steel, 0.3)

	# Southbound Express Launch Pad from Upper Terrace straight onto ATC Ring!
	_add_jump_pad(Vector3(cx, y1, cz - 2.5), Vector3(0.0, 29.0, 32.0), Color(1.0, 0.2, 0.85), 2.2)

	_add_light(Vector3(cx, y0 + 4.2, cz - 5.0), Color(1.0, 0.25, 0.85), 4.2, 28.0)

	_reg_pickup("weapon", WeaponDB.WeaponId.SNIPER, Vector3(cx - 7.5, y1 + 0.6, cz - 5.0))
	_reg_pickup("weapon", WeaponDB.WeaponId.SMG, Vector3(cx + 7.5, y0 + 0.6, cz + 6.0))
	_reg_pickup("health", 0, Vector3(cx, y0 + 0.6, cz - 6.0))
	_reg_pickup("ammo", 0, Vector3(cx + 7.5, y1 + 0.6, cz - 5.0))
	_reg_pickup("grapple", 0, Vector3(cx - 7.5, y0 + 0.6, cz + 6.0))
	_reg_barrel(Vector3(cx - 6.0, y0, cz + 7.0))
	_reg_barrel(Vector3(cx + 6.0, y0, cz + 7.0))

# ------------------------------------------------------------------------------
# POI 3: SOUTH — CARGO AIRDOCK (0, 2, 74)
# ------------------------------------------------------------------------------

func _build_south_cargo_airdock() -> void:
	var cx := 0.0
	var cz := 74.0
	var y0 := 2.0
	var y1 := 5.6
	var y2 := 9.2

	_reg_landmark("cargo_airdock", "CARGO AIRDOCK", "Floating Freight & Container Stacks", Vector3(cx, y0 + 2.0, cz), 27.0)
	_reg_spawn_point(Vector3(cx, y0 + 0.5, cz))

	_add_box(Vector3(cx, y0 - 34.0, cz), Vector3(36.0, 66.0, 30.0), _m_steel_dark)
	_add_slab(cx, y0, cz, 40.0, 34.0, 2.4, _m_asphalt)
	_add_box(Vector3(cx, y0 - 0.3, cz - 17.1), Vector3(40.2, 0.4, 0.3), _m_glow_amber, Vector3.ZERO, false)

	_add_cover_edge(Vector3(cx - 19.5, y0, cz - 16.5), Vector3(cx + 19.5, y0, cz - 16.5), 1.25, 0.45, _m_steel, 12.0)
	_add_cover_edge(Vector3(cx - 19.5, y0, cz + 16.5), Vector3(cx + 19.5, y0, cz + 16.5), 1.25, 0.45, _m_steel, 0.0)
	_add_cover_edge(Vector3(cx - 19.5, y0, cz - 16.5), Vector3(cx - 19.5, y0, cz + 16.5), 1.25, 0.45, _m_steel, 7.0)
	_add_cover_edge(Vector3(cx + 19.5, y0, cz - 16.5), Vector3(cx + 19.5, y0, cz + 16.5), 1.25, 0.45, _m_steel, 7.0)

	# Shipping container maze (2 hollow pass-throughs + stacked upper tier)
	_add_container(cx - 11.0, y0, cz + 2.0, 4.4, 3.6, 12.0, _m_rust, _m_steel_dark, true, false)
	_add_container(cx + 11.0, y0, cz + 2.0, 4.4, 3.6, 12.0, _m_navy, _m_steel_dark, true, false)
	_add_container(cx, y0, cz + 11.5, 13.0, 3.6, 4.4, _m_steel, _m_steel_dark, false, true)
	_add_container(cx - 11.0, y1, cz + 4.0, 4.4, 3.6, 10.0, _m_navy, _m_steel_dark, false, false)
	_add_container(cx + 11.0, y1, cz + 4.0, 4.4, 3.6, 10.0, _m_rust, _m_steel_dark, false, false)

	# Overhead Cargo Gantry Bridge linking stacked containers at Y = 9.2
	_add_slab(cx, y2, cz + 4.0, 26.5, 4.2, 0.55, _m_grate)
	_add_ramp(Vector3(cx - 6.0, y0, cz - 10.0), Vector3(cx - 11.0, y1, cz - 4.0), 3.4, 0.4, _m_grate, _m_steel, 0.3)
	_add_ramp(Vector3(cx + 6.0, y0, cz - 10.0), Vector3(cx + 11.0, y1, cz - 4.0), 3.4, 0.4, _m_grate, _m_steel, 0.3)
	_add_ramp(Vector3(cx, y1, cz + 11.5), Vector3(cx, y2, cz + 6.1), 3.6, 0.4, _m_grate, _m_steel, 0.2)

	# Northbound Launch Pad from Cargo Gantry to Central Helipad!
	_add_jump_pad(Vector3(cx, y2, cz + 3.8), Vector3(0.0, 29.0, -32.0), Color(1.0, 0.75, 0.14), 2.1)

	_add_light(Vector3(cx, y0 + 5.5, cz), Color(1.0, 0.72, 0.22), 4.0, 28.0)

	_reg_pickup("weapon", WeaponDB.WeaponId.ROCKET_LAUNCHER, Vector3(cx, y2 + 0.6, cz + 4.0))
	_reg_pickup("weapon", WeaponDB.WeaponId.SHOTGUN, Vector3(cx - 11.0, y0 + 0.6, cz + 2.0))
	_reg_pickup("weapon", WeaponDB.WeaponId.GRENADE_LAUNCHER, Vector3(cx + 11.0, y0 + 0.6, cz + 2.0))
	_reg_pickup("health", 0, Vector3(cx, y0 + 0.6, cz - 5.0))
	_reg_pickup("grapple", 0, Vector3(cx, y0 + 0.6, cz + 6.0))
	_reg_barrel(Vector3(cx - 5.5, y0, cz + 5.0))
	_reg_barrel(Vector3(cx + 5.5, y0, cz + 5.0))

# ------------------------------------------------------------------------------
# POI 4: EAST — REACTOR TOWERS (74, 5, 0)
# ------------------------------------------------------------------------------

func _build_east_reactor_towers() -> void:
	var cx := 74.0
	var cz := 0.0
	var y0 := 5.0
	var y1 := 13.5

	_reg_landmark("reactor_towers", "REACTOR TOWERS", "Twin Plasma Turbines & Core Bridge", Vector3(cx, y0 + 2.0, cz), 27.0)
	_reg_spawn_point(Vector3(cx, y0 + 0.5, cz))

	_add_box(Vector3(cx, y0 - 34.0, cz), Vector3(30.0, 66.0, 36.0), _m_steel_dark)
	_add_slab(cx, y0, cz, 34.0, 40.0, 2.4, _m_slate)
	_add_box(Vector3(cx - 17.1, y0 - 0.3, cz), Vector3(0.3, 0.4, 40.2), _m_glow_cyan, Vector3.ZERO, false)

	_add_cover_edge(Vector3(cx - 16.5, y0, cz - 19.5), Vector3(cx - 16.5, y0, cz + 19.5), 1.25, 0.45, _m_steel, 12.0)
	_add_cover_edge(Vector3(cx + 16.5, y0, cz - 19.5), Vector3(cx + 16.5, y0, cz + 19.5), 1.25, 0.45, _m_steel, 0.0)
	_add_cover_edge(Vector3(cx - 16.5, y0, cz - 19.5), Vector3(cx + 16.5, y0, cz - 19.5), 1.25, 0.45, _m_steel, 7.0)
	_add_cover_edge(Vector3(cx - 16.5, y0, cz + 19.5), Vector3(cx + 16.5, y0, cz + 19.5), 1.25, 0.45, _m_steel, 7.0)

	# Twin Glowing Plasma Turbine Cores (North @ cz-9.5, South @ cz+9.5)
	for sz in [-9.5, 9.5]:
		_add_cyl(Vector3(cx + 3.0, y0 + 9.0, cz + sz), 3.6, 18.0, _m_steel, 12, true)
		_add_cyl(Vector3(cx + 3.0, y0 + 9.0, cz + sz), 4.0, 2.2, _m_glow_cyan, 12, false)
		_add_cyl(Vector3(cx + 3.0, y0 + 15.0, cz + sz), 4.0, 1.4, _m_glow_cyan, 12, false)
		# Upper Reactor Catwalk Collar around each turbine at Y=13.5
		_add_slab(cx + 3.0, y1, cz + sz, 13.5, 13.5, 0.65, _m_grate)

	# Bridge linking the two Reactor Collars at Y=13.5
	_add_slab(cx + 3.0, y1, cz, 8.5, 8.0, 0.65, _m_grate)
	# Ramps climbing from Main Deck (Y=5) to Upper Core Bridge (Y=13.5)
	_add_ramp(Vector3(cx - 11.0, y0, cz - 13.5), Vector3(cx - 3.6, y1, cz - 9.5), 3.6, 0.45, _m_grate, _m_steel, 0.3)
	_add_ramp(Vector3(cx - 11.0, y0, cz + 13.5), Vector3(cx - 3.6, y1, cz + 9.5), 3.6, 0.45, _m_grate, _m_steel, 0.3)

	# Westbound Plasma Launch Pad blasting straight back onto the Helipad ATC Ring!
	_add_jump_pad(Vector3(cx - 2.0, y1, cz), Vector3(-34.0, 27.0, 0.0), Color(0.15, 0.94, 1.0), 2.2)
	_add_light(Vector3(cx + 3.0, y0 + 10.0, cz), Color(0.18, 0.92, 1.0), 4.8, 30.0)

	_reg_pickup("weapon", WeaponDB.WeaponId.MINIGUN, Vector3(cx + 3.0, y1 + 0.6, cz))
	_reg_pickup("weapon", WeaponDB.WeaponId.TESLA_CANNON, Vector3(cx - 7.0, y0 + 0.6, cz))
	_reg_pickup("health", 0, Vector3(cx + 9.0, y0 + 0.6, cz))
	_reg_pickup("ammo", 0, Vector3(cx + 3.0, y1 + 0.6, cz - 13.5))
	_reg_barrel(Vector3(cx - 4.0, y0, cz - 5.0))
	_reg_barrel(Vector3(cx - 4.0, y0, cz + 5.0))

# ------------------------------------------------------------------------------
# POI 5: WEST — CLUB OVERDRIVE (-74, 3, 0)
# ------------------------------------------------------------------------------

func _build_west_club_overdrive() -> void:
	var cx := -74.0
	var cz := 0.0
	var y0 := 3.0
	var y1 := 11.5

	_reg_landmark("club_overdrive", "CLUB OVERDRIVE", "Neon Soundstage & Laser Truss", Vector3(cx, y0 + 2.0, cz), 27.0)
	_reg_spawn_point(Vector3(cx, y0 + 0.5, cz))

	_add_box(Vector3(cx, y0 - 34.0, cz), Vector3(30.0, 66.0, 36.0), _m_steel_dark)
	_add_slab(cx, y0, cz, 34.0, 40.0, 2.4, _m_asphalt)
	_add_box(Vector3(cx + 17.1, y0 - 0.3, cz), Vector3(0.3, 0.4, 40.2), _m_glow_magenta, Vector3.ZERO, false)

	_add_cover_edge(Vector3(cx + 16.5, y0, cz - 19.5), Vector3(cx + 16.5, y0, cz + 19.5), 1.25, 0.45, _m_slate, 12.0)
	_add_cover_edge(Vector3(cx - 16.5, y0, cz - 19.5), Vector3(cx - 16.5, y0, cz + 19.5), 1.25, 0.45, _m_slate, 0.0)
	_add_cover_edge(Vector3(cx - 16.5, y0, cz - 19.5), Vector3(cx + 16.5, y0, cz - 19.5), 1.25, 0.45, _m_slate, 7.0)
	_add_cover_edge(Vector3(cx - 16.5, y0, cz + 19.5), Vector3(cx + 16.5, y0, cz + 19.5), 1.25, 0.45, _m_slate, 7.0)

	# Glowing Synthwave Dancefloor Strips
	for i in range(-2, 3):
		var col_mat := _m_glow_magenta if i % 2 == 0 else _m_glow_cyan
		_add_box(Vector3(cx + 4.0, y0 + 0.04, cz + float(i) * 4.5), Vector3(14.0, 0.08, 0.5), col_mat, Vector3.ZERO, false)

	# West DJ Stage & Twin Mega-Speaker Stacks
	_add_slab(cx - 9.0, y0 + 2.2, cz, 10.0, 22.0, 2.2, _m_steel_dark)
	_add_ramp(Vector3(cx - 0.5, y0, cz), Vector3(cx - 4.0, y0 + 2.2, cz), 6.0, 0.4, _m_steel_dark, null, 0.2)
	for sz in [-11.5, 11.5]:
		_add_box(Vector3(cx - 9.5, y0 + 4.5, cz + sz), Vector3(5.0, 9.0, 5.0), _m_steel_dark)
		_add_box(Vector3(cx - 6.9, y0 + 6.2, cz + sz), Vector3(0.25, 3.0, 3.2), _m_glow_cyan, Vector3.ZERO, false)
		_add_box(Vector3(cx - 6.9, y0 + 2.5, cz + sz), Vector3(0.25, 2.4, 3.2), _m_glow_magenta, Vector3.ZERO, false)

	# Overhead Laser Lighting Gantry at Y = 11.5
	for ox in [-12.0, 10.0]:
		for oz in [-12.0, 12.0]:
			_add_pillar_range(cx + ox, cz + oz, y0, y1, 1.1, 1.1, _m_steel)
	_add_slab(cx - 1.0, y1, cz - 11.0, 24.0, 4.2, 0.55, _m_grate)
	_add_slab(cx - 1.0, y1, cz + 11.0, 24.0, 4.2, 0.55, _m_grate)
	_add_slab(cx + 9.0, y1, cz, 4.2, 18.0, 0.55, _m_grate)
	_add_ramp(Vector3(cx - 10.0, y0 + 2.2, cz - 14.5), Vector3(cx + 3.0, y1, cz - 11.5), 3.4, 0.4, _m_grate, _m_steel, 0.2)
	_add_ramp(Vector3(cx - 10.0, y0 + 2.2, cz + 14.5), Vector3(cx + 3.0, y1, cz + 11.5), 3.4, 0.4, _m_grate, _m_steel, 0.2)

	# Eastbound Stage-Dive Jump Pad shooting back toward Helipad Nexus!
	_add_jump_pad(Vector3(cx + 9.0, y1, cz), Vector3(34.0, 27.0, 0.0), Color(1.0, 0.22, 0.85), 2.2)
	_add_light(Vector3(cx, y0 + 6.5, cz), Color(0.95, 0.22, 0.88), 4.5, 30.0)

	_reg_pickup("weapon", WeaponDB.WeaponId.FLAMETHROWER, Vector3(cx - 8.5, y0 + 2.8, cz))
	_reg_pickup("weapon", WeaponDB.WeaponId.PLASMA_RIFLE, Vector3(cx + 9.0, y1 + 0.6, cz - 8.0))
	_reg_pickup("health", 0, Vector3(cx + 3.0, y0 + 0.6, cz - 12.0))
	_reg_pickup("ammo", 0, Vector3(cx + 3.0, y0 + 0.6, cz + 12.0))
	_reg_pickup("grapple", 0, Vector3(cx + 4.0, y0 + 0.6, cz))
	_reg_barrel(Vector3(cx + 4.0, y0, cz - 6.0))
	_reg_barrel(Vector3(cx + 4.0, y0, cz + 6.0))

# ------------------------------------------------------------------------------
# POIs 6-9: 4 CORNER RELAY ISLANDS + DIAGONAL BRIDGES & JUMP PADS
# ------------------------------------------------------------------------------

func _build_corner_islands() -> void:
	var corners: Array = [
		{
			"id": "ne_data_vault",
			"name": "NE DATA VAULT",
			"sub": "Server Spire & Relay Pad",
			"pos": Vector3(60.0, 7.0, -60.0),
			"glow": _m_glow_cyan,
			"pad_col": Color(0.15, 0.94, 1.0),
			"wid": WeaponDB.WeaponId.SNIPER,
		},
		{
			"id": "nw_drone_deck",
			"name": "NW DRONE DECK",
			"sub": "Automated Hangar Pad",
			"pos": Vector3(-60.0, 6.0, -60.0),
			"glow": _m_glow_magenta,
			"pad_col": Color(1.0, 0.22, 0.85),
			"wid": WeaponDB.WeaponId.QUAD_ROCKET,
		},
		{
			"id": "se_fuel_depot",
			"name": "SE FUEL DEPOT",
			"sub": "Cryo Tanks & Blast Pad",
			"pos": Vector3(60.0, 5.0, 60.0),
			"glow": _m_glow_amber,
			"pad_col": Color(1.0, 0.75, 0.14),
			"wid": WeaponDB.WeaponId.ROCKET_LAUNCHER,
		},
		{
			"id": "sw_sky_garden",
			"name": "SW SKY GARDEN",
			"sub": "Neon Conservatory Deck",
			"pos": Vector3(-60.0, 5.5, 60.0),
			"glow": _m_glow_lime,
			"pad_col": Color(0.28, 1.0, 0.45),
			"wid": WeaponDB.WeaponId.RAILGUN,
		},
	]

	for c in corners:
		var p: Vector3 = c["pos"]
		_reg_landmark(c["id"], c["name"], c["sub"], p + Vector3(0.0, 2.0, 0.0), 21.0)
		_reg_spawn_point(p + Vector3(0.0, 0.5, 0.0))

		# Island skyscraper base & 24m x 24m rooftop slab
		_add_box(Vector3(p.x, p.y - 34.0, p.z), Vector3(20.0, 66.0, 20.0), _m_steel_dark)
		_add_slab(p.x, p.y, p.z, 24.0, 24.0, 2.2, _m_slate)
		_add_box(Vector3(p.x, p.y - 0.3, p.z - 12.1), Vector3(24.2, 0.4, 0.3), c["glow"], Vector3.ZERO, false)
		_add_box(Vector3(p.x, p.y - 0.3, p.z + 12.1), Vector3(24.2, 0.4, 0.3), c["glow"], Vector3.ZERO, false)

		# Central mini-structure cover & beacon tower
		_add_box(Vector3(p.x + signf(p.x) * 4.5, p.y + 2.4, p.z + signf(p.z) * 4.5), Vector3(5.5, 4.8, 5.5), _m_steel_dark)
		_add_box(Vector3(p.x + signf(p.x) * 4.5, p.y + 5.1, p.z + signf(p.z) * 4.5), Vector3(5.8, 0.35, 5.8), c["glow"], Vector3.ZERO, false)
		_add_cyl(Vector3(p.x + signf(p.x) * 6.0, p.y + 9.0, p.z + signf(p.z) * 6.0), 0.32, 9.0, _m_steel, 8, false)

		# Perimeter cover facing inward
		var in_x := -signf(p.x)
		var in_z := -signf(p.z)
		_add_box(Vector3(p.x + in_x * 8.0, p.y + 0.7, p.z), Vector3(0.6, 1.4, 8.0), _m_steel)
		_add_box(Vector3(p.x, p.y + 0.7, p.z + in_z * 8.0), Vector3(8.0, 1.4, 0.6), _m_steel)

		# Express Jump Pad launching diagonally straight to Central Helipad Nexus!
		_add_jump_pad(Vector3(p.x + in_x * 5.0, p.y, p.z + in_z * 5.0), Vector3(in_x * 26.0, 29.0, in_z * 26.0), c["pad_col"], 2.2)

		# Walkable outer perimeter catwalks linking each Corner Island to its 2 adjacent Cardinal Rooftops!
		var adj_x_target := Vector3(signf(p.x) * 19.0, 4.0 if p.z < 0 else 2.0, signf(p.z) * 74.0)
		_add_ramp(Vector3(p.x + in_x * 12.0, p.y, p.z + signf(p.z) * 5.0), adj_x_target, 4.4, 0.55, _m_grate, _m_steel, 0.2)

		var adj_z_target := Vector3(signf(p.x) * 74.0, 5.0 if p.x > 0 else 3.0, signf(p.z) * 20.0)
		_add_ramp(Vector3(p.x + signf(p.x) * 5.0, p.y, p.z + in_z * 12.0), adj_z_target, 4.4, 0.55, _m_grate, _m_steel, 0.2)

		_reg_pickup("weapon", c["wid"], p + Vector3(-signf(p.x) * 1.0, 0.6, -signf(p.z) * 1.0))
		_reg_pickup("health", 0, p + Vector3(signf(p.x) * 7.5, 0.6, -signf(p.z) * 6.0))
		_reg_pickup("ammo", 0, p + Vector3(-signf(p.x) * 6.0, 0.6, signf(p.z) * 7.5))
		_reg_barrel(p + Vector3(0.0, 0.0, in_z * 4.0))

# ------------------------------------------------------------------------------
# 4 CARDINAL NEON SKYBRIDGES (Helipad Nexus <-> 4 Main Rooftops)
# ------------------------------------------------------------------------------

func _build_cardinal_skybridges() -> void:
	# North Skybridge: Helipad (0, 0, -23) <-> Penthouse (0, 4, -58)
	_build_skybridge(Vector3(0.0, 0.0, -23.0), Vector3(0.0, 4.0, -58.0), _m_glow_magenta)
	# South Skybridge: Helipad (0, 0, 23) <-> Cargo Airdock (0, 2, 57)
	_build_skybridge(Vector3(0.0, 0.0, 23.0), Vector3(0.0, 2.0, 57.0), _m_glow_amber)
	# East Skybridge: Helipad (23, 0, 0) <-> Reactor Towers (57, 5, 0)
	_build_skybridge(Vector3(23.0, 0.0, 0.0), Vector3(57.0, 5.0, 0.0), _m_glow_cyan)
	# West Skybridge: Helipad (-23, 0, 0) <-> Club Overdrive (-57, 3, 0)
	_build_skybridge(Vector3(-23.0, 0.0, 0.0), Vector3(-57.0, 3.0, 0.0), _m_glow_magenta)

	# Upper High-Altitude Express Skywalks from ATC Ring (Y=11) out toward North & East
	_add_ramp(Vector3(0.0, 11.0, -18.0), Vector3(0.0, 11.5, -62.0), 3.6, 0.48, _m_grate, _m_steel, 0.2)
	_add_ramp(Vector3(18.0, 11.0, 0.0), Vector3(67.0, 13.5, 0.0), 3.6, 0.48, _m_grate, _m_steel, 0.2)

func _build_skybridge(from_pt: Vector3, to_pt: Vector3, neon_mat: StandardMaterial3D) -> void:
	_add_ramp(from_pt, to_pt, 7.6, 0.75, _m_asphalt, _m_steel, 0.3)
	var mid := (from_pt + to_pt) * 0.5
	var dir := (to_pt - from_pt).normalized()
	var right := dir.cross(Vector3.UP).normalized()
	# Mid-bridge tactical cover shields & neon overhead arch
	_add_box(mid + right * 2.2 + Vector3.UP * 0.75, Vector3(1.6, 1.4, 1.6), _m_slate)
	_add_box(mid - right * 2.2 + Vector3.UP * 0.75, Vector3(1.6, 1.4, 1.6), _m_slate)
	_add_box(mid + Vector3.UP * 5.2, Vector3(8.2, 0.45, 0.65) if absf(dir.z) > 0.5 else Vector3(0.65, 0.45, 8.2), neon_mat, Vector3.ZERO, false)
	_reg_barrel(mid + right * 2.0 + Vector3.UP * 0.1)
	_reg_waypoint(mid + Vector3.UP * 1.0)

# ------------------------------------------------------------------------------
# DISTANT CYBERPUNK SKYLINE SILHOUETTE (Pure visual backdrop, zero collision)
# ------------------------------------------------------------------------------

func _build_distant_skyline() -> void:
	if _is_headless:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 4042077
	var neon_mats := [_m_glow_cyan, _m_glow_magenta, _m_glow_amber, _m_glow_lime]
	for i in range(36):
		var ang := (float(i) / 36.0) * TAU + rng.randf_range(-0.05, 0.05)
		var dist := rng.randf_range(168.0, 235.0)
		var tx := cos(ang) * dist
		var tz := sin(ang) * dist
		var w := rng.randf_range(16.0, 32.0)
		var d := rng.randf_range(16.0, 32.0)
		var h := rng.randf_range(75.0, 170.0)
		var top_y := rng.randf_range(-10.0, 72.0)
		_add_box(Vector3(tx, top_y - h * 0.5, tz), Vector3(w, h, d), _m_skyline, Vector3(0.0, rng.randf_range(0.0, 90.0), 0.0), false, 0)
		var nm: StandardMaterial3D = neon_mats[i % neon_mats.size()]
		_add_box(Vector3(tx, top_y + 0.4, tz), Vector3(w * 0.92, 0.9, d * 0.92), nm, Vector3.ZERO, false, 0)
