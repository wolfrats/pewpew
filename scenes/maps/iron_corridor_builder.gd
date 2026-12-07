class_name IronCorridorBuilder
extends ProceduralMapBase

# Iron Corridor: A massive 520-meter-long dual-base canyon battleground built for
# Team Deathmatch & vehicle warfare! Features opposing fortified RED (North, Z=-232)
# and BLUE (South, Z=+232) spawn bases, dual vehicle motor pools + roof VTOL pads,
# forward choke bunkers, elevated flank catwalks, express jump-pad lanes, and a
# 3-tier Central Reactor Bridge packed with contested super-weapons.

var _m_ground: StandardMaterial3D
var _m_road: StandardMaterial3D
var _m_road_line: StandardMaterial3D
var _m_cliff: StandardMaterial3D
var _m_cliff_dark: StandardMaterial3D
var _m_concrete: StandardMaterial3D
var _m_steel: StandardMaterial3D
var _m_grate: StandardMaterial3D
var _m_red_armor: StandardMaterial3D
var _m_red_glow: StandardMaterial3D
var _m_blue_armor: StandardMaterial3D
var _m_blue_glow: StandardMaterial3D
var _m_gold_glow: StandardMaterial3D
var _m_container_orange: StandardMaterial3D
var _m_container_olive: StandardMaterial3D

static func build() -> Dictionary:
	var b := IronCorridorBuilder.new()
	return b._execute()

func _execute() -> Dictionary:
	_init_map_root("IronCorridorMap")
	_init_materials()

	# Team 1 (RED) spawns at North Base (Z=-232) facing South (+Z -> yaw = PI)
	# Team 2 (BLUE) spawns at South Base (Z=+232) facing North (-Z -> yaw = 0.0)
	_team_spawn_yaw = {1: PI, 2: 0.0}

	_add_environment(
		Color(0.14, 0.28, 0.56),   # Deep tactical dusk sky
		Color(0.86, 0.58, 0.42),   # Warm dramatic horizon
		Color(0.20, 0.22, 0.26),   # Slate valley floor
		Color(0.60, 0.48, 0.44),   # Hazy distant canyon
		Vector3(-30.0, 52.0, 0.0), # Cross-lighting across the long gorge
		Color(1.0, 0.92, 0.80),
		1.45,
		Color(0.42, 0.46, 0.54),
		0.62,
		true,
		Color(0.55, 0.52, 0.56),
		0.0007
	)
	# Rectangular 116m wide x 520m long boundary box!
	_add_world_boundary_box(58.0, 260.0, 260.0)

	_build_corridor_floor_and_cliffs()
	_build_team_base(1, -230.0, 1.0, _m_red_armor, _m_red_glow, Color(1.0, 0.24, 0.18), "RED CITADEL BASE")
	_build_team_base(2, 230.0, -1.0, _m_blue_armor, _m_blue_glow, Color(0.18, 0.72, 1.0), "BLUE BASTION BASE")
	_build_forward_outpost(-115.0, 1.0, _m_red_armor, _m_red_glow, Color(1.0, 0.32, 0.20), "red_outpost", "RED FORWARD BUNKER")
	_build_forward_outpost(115.0, -1.0, _m_blue_armor, _m_blue_glow, Color(0.22, 0.78, 1.0), "blue_outpost", "BLUE FORWARD BUNKER")
	_build_central_reactor_bridge()
	_build_highway_cover_and_flanks()

	return _finalize_result(func(_xz: Vector3) -> float: return 0.0)

func _init_materials() -> void:
	if _is_headless:
		return
	_m_ground = _get_mat(Color(0.30, 0.31, 0.33), 0.06, 0.90)
	_m_road = _get_mat(Color(0.16, 0.17, 0.20), 0.10, 0.82)
	_m_road_line = _get_mat(Color(0.95, 0.78, 0.18), 0.1, 0.4, Color(0.95, 0.75, 0.15), 0.45)
	_m_cliff = _get_mat(Color(0.36, 0.33, 0.31), 0.05, 0.92)
	_m_cliff_dark = _get_mat(Color(0.23, 0.21, 0.22), 0.08, 0.92)
	_m_concrete = _get_mat(Color(0.46, 0.48, 0.50), 0.10, 0.80)
	_m_steel = _get_mat(Color(0.22, 0.25, 0.30), 0.72, 0.34)
	_m_grate = _get_mat(Color(0.28, 0.31, 0.36), 0.65, 0.42)
	_m_red_armor = _get_mat(Color(0.58, 0.14, 0.14), 0.38, 0.42)
	_m_red_glow = _get_mat(Color(1.0, 0.24, 0.18), 0.2, 0.2, Color(1.0, 0.20, 0.14), 2.5)
	_m_blue_armor = _get_mat(Color(0.14, 0.32, 0.64), 0.38, 0.42)
	_m_blue_glow = _get_mat(Color(0.18, 0.76, 1.0), 0.2, 0.2, Color(0.16, 0.72, 1.0), 2.5)
	_m_gold_glow = _get_mat(Color(1.0, 0.82, 0.22), 0.3, 0.2, Color(1.0, 0.74, 0.16), 2.2)
	_m_container_orange = _get_mat(Color(0.74, 0.34, 0.14), 0.32, 0.55)
	_m_container_olive = _get_mat(Color(0.28, 0.36, 0.24), 0.32, 0.55)

# ------------------------------------------------------------------------------
# 520m LONG FLOOR, CENTRAL HIGHWAY & ENCLOSING CANYON WALLS
# ------------------------------------------------------------------------------

func _build_corridor_floor_and_cliffs() -> void:
	# Main solid 124m x 536m valley floor at Y = 0
	_add_slab(0.0, 0.0, 0.0, 124.0, 536.0, 4.0, _m_ground)

	# Central 24m-wide armored vehicle highway running the full 460m between bases (visual strip)
	_add_box(Vector3(0.0, 0.02, 0.0), Vector3(24.0, 0.05, 456.0), _m_road, Vector3.ZERO, false, 0)
	# Dashed highway center stripe
	for z_step in range(-200, 204, 16):
		_add_box(Vector3(0.0, 0.05, float(z_step)), Vector3(0.55, 0.02, 8.0), _m_road_line, Vector3.ZERO, false, 0)

	# Dramatic stepped canyon walls lining West (X=-56) and East (X=+56) all 520m!
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261206
	for side in [-1.0, 1.0]:
		var sx: float = float(side) * 57.0
		for z_step in range(-250, 260, 28):
			var h := rng.randf_range(28.0, 52.0)
			var w := rng.randf_range(12.0, 18.0)
			_add_box(Vector3(sx, h * 0.5, float(z_step)), Vector3(w, h, 30.0), _m_cliff, Vector3.ZERO, true)
			_add_box(Vector3(sx + float(side) * 4.0, h + 7.0, float(z_step)), Vector3(w * 0.8, 14.0, 24.0), _m_cliff_dark, Vector3.ZERO, false)

	# End canyon backdrops behind Red (-260) and Blue (+260) bases
	_add_box(Vector3(0.0, 24.0, -262.0), Vector3(124.0, 48.0, 12.0), _m_cliff_dark, Vector3.ZERO, true)
	_add_box(Vector3(0.0, 24.0, 262.0), Vector3(124.0, 48.0, 12.0), _m_cliff_dark, Vector3.ZERO, true)

# ------------------------------------------------------------------------------
# FORTIFIED TEAM SPAWN BASE (Mirrored at Z=-230 for RED, Z=+230 for BLUE)
# dir_to_mid: +1.0 for RED (faces +Z), -1.0 for BLUE (faces -Z)
# ------------------------------------------------------------------------------

func _build_team_base(team_id: int, base_z: float, dir_to_mid: float, armor_mat: StandardMaterial3D, glow_mat: StandardMaterial3D, light_col: Color, title: String) -> void:
	var lm_id := "red_base" if team_id == 1 else "blue_base"
	_reg_landmark(lm_id, title, "Fortified Team Spawn & Motor Pool", Vector3(0.0, 4.0, base_z), 38.0)

	# Register 6 well-spaced, sheltered team spawn points inside the spawn bay!
	var spawn_z := base_z - dir_to_mid * 6.0
	for sx in [-14.0, -7.0, 0.0, 7.0, 14.0]:
		_reg_team_spawn(team_id, Vector3(sx, 1.2, spawn_z))
	_reg_team_spawn(team_id, Vector3(0.0, 1.2, base_z + dir_to_mid * 3.0))

	# Raised armored base apron (Y = 0 -> 0.4)
	_add_slab(0.0, 0.4, base_z, 76.0, 38.0, 0.8, _m_concrete)

	# Back fortress wall + side bunker walls enclosing the Spawn Bay
	var back_z := base_z - dir_to_mid * 16.0
	var front_z := base_z + dir_to_mid * 15.0
	_add_box(Vector3(0.0, 6.0, back_z), Vector3(68.0, 12.0, 3.0), _m_steel)
	_add_box(Vector3(0.0, 10.5, back_z + dir_to_mid * 1.6), Vector3(54.0, 1.2, 0.4), glow_mat, Vector3.ZERO, false)

	for side in [-1.0, 1.0]:
		var s := float(side)
		_add_box(Vector3(s * 33.0, 6.0, base_z), Vector3(3.0, 12.0, 34.0), _m_steel)
		# Front armored bastion wings (leaving a wide 24m central exit gate + two 8m side gates)
		_add_box(Vector3(s * 20.5, 4.5, front_z), Vector3(17.0, 9.0, 2.8), armor_mat)
		# Glowing team stripe on front wall
		_add_box(Vector3(s * 20.5, 7.6, front_z + dir_to_mid * 1.5), Vector3(15.0, 0.7, 0.3), glow_mat, Vector3.ZERO, false)

	# Protective blast baffle in front of spawn bay (blocks long-range spawn sniping!)
	_add_box(Vector3(0.0, 3.0, base_z + dir_to_mid * 7.5), Vector3(14.0, 5.2, 1.8), armor_mat)
	_add_box(Vector3(0.0, 4.8, base_z + dir_to_mid * 8.5), Vector3(12.0, 0.5, 0.25), glow_mat, Vector3.ZERO, false)

	# Upper Fortress Roof Deck (Y = 12.0) covering the spawn bay & hosting the VTOL Helipad!
	_add_slab(0.0, 12.0, base_z - dir_to_mid * 2.0, 66.0, 28.0, 1.0, _m_concrete)
	# Helipad glowing H-frame marker on center roof
	_add_box(Vector3(0.0, 12.05, base_z - dir_to_mid * 2.0), Vector3(14.0, 0.12, 14.0), _m_road, Vector3.ZERO, false, 0)
	_add_box(Vector3(-4.2, 12.12, base_z - dir_to_mid * 2.0), Vector3(0.8, 0.08, 8.5), glow_mat, Vector3.ZERO, false, 0)
	_add_box(Vector3(4.2, 12.12, base_z - dir_to_mid * 2.0), Vector3(0.8, 0.08, 8.5), glow_mat, Vector3.ZERO, false, 0)
	_add_box(Vector3(0.0, 12.12, base_z - dir_to_mid * 2.0), Vector3(8.4, 0.08, 0.8), glow_mat, Vector3.ZERO, false, 0)

	# Twin Tall Sniper Towers & Giant Team Beacon Pylons (visible 520m away!)
	for side in [-1.0, 1.0]:
		var s := float(side)
		var tx := s * 28.0
		var tz := front_z - dir_to_mid * 2.0
		# Tower body from Y=12 -> 21
		_add_box(Vector3(tx, 16.5, tz), Vector3(9.0, 9.0, 9.0), _m_steel)
		_add_slab(tx, 21.0, tz, 11.0, 11.0, 0.6, _m_grate)
		# Chest-high front battlement parapet on tower top
		_add_box(Vector3(tx, 22.0, tz + dir_to_mid * 5.0), Vector3(10.5, 1.5, 0.6), armor_mat)
		# Towering glowing beacon spire (Y=21 -> 44)
		_add_box(Vector3(tx, 32.5, tz - dir_to_mid * 3.2), Vector3(1.8, 23.0, 1.8), _m_steel)
		_add_box(Vector3(tx, 39.0, tz - dir_to_mid * 3.2), Vector3(2.3, 10.0, 2.3), glow_mat, Vector3.ZERO, false)

		# Wide interior ramps up to the Roof Deck (Y=0.4 -> 12.0)
		_add_ramp(
			Vector3(s * 24.0, 0.4, base_z + dir_to_mid * 10.0),
			Vector3(s * 24.0, 12.0, base_z - dir_to_mid * 10.0),
			4.6, 0.5, _m_grate, _m_steel
		)
		# Jump pad from Roof Deck up to Sniper Tower top!
		_add_jump_pad(Vector3(s * 18.0, 12.0, tz), Vector3(s * 7.0, 22.0, 0.0), light_col, 2.0)

	# Express Front Catapult Jump Pads launching infantry fast down the corridor!
	for side in [-1.0, 1.0]:
		_add_jump_pad(
			Vector3(float(side) * 26.0, 0.4, front_z + dir_to_mid * 6.0),
			Vector3(0.0, 24.0, dir_to_mid * 36.0),
			light_col,
			2.4
		)

	# Base Lighting
	_add_light(Vector3(0.0, 7.5, base_z), light_col, 4.5, 34.0)
	_add_light(Vector3(0.0, 18.0, front_z), light_col, 4.0, 36.0)

	# Base Armory Pickups (Medkits, Ammo, Sniper, Rockets, Sawblade, Burst Rifle)
	_reg_pickup("health", 0, Vector3(-11.0, 1.0, base_z + dir_to_mid * 2.0))
	_reg_pickup("ammo", 0, Vector3(11.0, 1.0, base_z + dir_to_mid * 2.0))
	_reg_pickup("grapple", 0, Vector3(0.0, 1.0, base_z + dir_to_mid * 2.0))
	_reg_pickup("weapon", WeaponDB.WeaponId.ROCKET_LAUNCHER, Vector3(-18.0, 1.0, base_z))
	_reg_pickup("weapon", WeaponDB.WeaponId.SAWBLADE_LAUNCHER, Vector3(18.0, 1.0, base_z))
	_reg_pickup("weapon", WeaponDB.WeaponId.SNIPER, Vector3(-28.0, 21.6, front_z - dir_to_mid * 2.0))
	_reg_pickup("weapon", WeaponDB.WeaponId.RAILGUN, Vector3(28.0, 21.6, front_z - dir_to_mid * 2.0))
	_reg_pickup("weapon", WeaponDB.WeaponId.DOUBLE_BARREL, Vector3(-6.0, 12.6, front_z - dir_to_mid * 4.0))
	_reg_pickup("weapon", WeaponDB.WeaponId.HAND_CANNON, Vector3(6.0, 12.6, front_z - dir_to_mid * 4.0))

	# Explosive barrels outside the front gates for base defense / assaults
	_reg_barrel(Vector3(-13.0, 0.4, front_z + dir_to_mid * 4.5))
	_reg_barrel(Vector3(13.0, 0.4, front_z + dir_to_mid * 4.5))
	_reg_barrel(Vector3(0.0, 12.0, front_z - dir_to_mid * 3.0))

	# AI forward rally waypoint right outside base
	_reg_waypoint(Vector3(0.0, 1.0, base_z + dir_to_mid * 42.0))

# ------------------------------------------------------------------------------
# FORWARD CHOKE-POINT BUNKERS (Z = -115 Red Outpost, Z = +115 Blue Outpost)
# ------------------------------------------------------------------------------

func _build_forward_outpost(cz: float, dir_to_mid: float, armor_mat: StandardMaterial3D, glow_mat: StandardMaterial3D, light_col: Color, lm_id: String, title: String) -> void:
	_reg_landmark(lm_id, title, "Armored Highway Gatehouse & Overlook", Vector3(0.0, 4.0, cz), 30.0)
	_reg_spawn_point(Vector3(0.0, 9.2, cz))

	# Twin flanking bunker houses on West (-22) and East (+22) leaving 22m highway arch open in middle!
	for side in [-1.0, 1.0]:
		var s := float(side)
		var bx := s * 22.0
		_add_box(Vector3(bx, 4.0, cz), Vector3(16.0, 8.0, 18.0), _m_concrete)
		_add_box(Vector3(bx, 6.8, cz + dir_to_mid * 9.1), Vector3(12.0, 0.7, 0.3), glow_mat, Vector3.ZERO, false)
		# Ramp up from rear side to bunker roof (Y=0 -> 8.0)
		_add_ramp(
			Vector3(bx, 0.0, cz - dir_to_mid * 21.0),
			Vector3(bx, 8.0, cz - dir_to_mid * 8.5),
			4.4, 0.45, _m_grate, _m_steel
		)

	# Armored Skybridge spanning overhead across the highway at Y = 8.0!
	_add_slab(0.0, 8.0, cz, 30.0, 11.0, 0.8, _m_steel)
	# Chest-high cover parapets on both faces of the overpass
	_add_cover_edge(Vector3(-13.0, 8.0, cz + 5.2), Vector3(13.0, 8.0, cz + 5.2), 1.35, 0.55, armor_mat, 4.5)
	_add_cover_edge(Vector3(-13.0, 8.0, cz - 5.2), Vector3(13.0, 8.0, cz - 5.2), 1.35, 0.55, armor_mat, 4.5)

	# Jump pads on highway sides launching onto the Overpass or forward toward Mid!
	_add_jump_pad(Vector3(-15.5, 0.0, cz + dir_to_mid * 13.0), Vector3(0.0, 22.0, dir_to_mid * 30.0), light_col, 2.1)
	_add_jump_pad(Vector3(15.5, 0.0, cz + dir_to_mid * 13.0), Vector3(0.0, 22.0, dir_to_mid * 30.0), light_col, 2.1)

	_add_light(Vector3(0.0, 6.5, cz), light_col, 3.8, 28.0)

	# Pickups & Barrels
	_reg_pickup("weapon", WeaponDB.WeaponId.MINIGUN, Vector3(-22.0, 8.6, cz))
	_reg_pickup("weapon", WeaponDB.WeaponId.TESLA_CANNON, Vector3(22.0, 8.6, cz))
	_reg_pickup("weapon", WeaponDB.WeaponId.QUAD_ROCKET, Vector3(0.0, 8.6, cz))
	_reg_pickup("health", 0, Vector3(-13.0, 0.6, cz))
	_reg_pickup("ammo", 0, Vector3(13.0, 0.6, cz))
	_reg_pickup("grapple", 0, Vector3(0.0, 0.6, cz))

	_reg_barrel(Vector3(-9.5, 0.0, cz + dir_to_mid * 7.0))
	_reg_barrel(Vector3(9.5, 0.0, cz + dir_to_mid * 7.0))
	_reg_barrel(Vector3(0.0, 8.0, cz + dir_to_mid * 2.5))

	_reg_waypoint(Vector3(-22.0, 8.5, cz))
	_reg_waypoint(Vector3(22.0, 8.5, cz))

# ------------------------------------------------------------------------------
# CENTRAL REACTOR BRIDGE & SKYSPAN (Z = 0, Midfield Focal Point!)
# ------------------------------------------------------------------------------

func _build_central_reactor_bridge() -> void:
	_reg_landmark("central_reactor", "CENTRAL REACTOR SPAN", "3-Tier Midfield Bridge & Super-Weapon Hub", Vector3(0.0, 8.0, 0.0), 34.0)
	_reg_spawn_point(Vector3(0.0, 15.6, 0.0))

	# 4 monumental bridge piers creating a wide vehicle underpass at Y=0 -> 6.5
	for sx in [-16.0, 16.0]:
		for sz in [-12.0, 12.0]:
			_add_box(Vector3(sx, 3.25, sz), Vector3(6.5, 6.5, 6.5), _m_steel)

	# Tier 2: Main Reactor Bridge Deck (Y = 6.5, 48m wide x 34m deep)
	_add_slab(0.0, 6.5, 0.0, 48.0, 34.0, 0.9, _m_concrete)
	# Wide vehicle-driveable ramps ascending onto the center deck from North (-Z) and South (+Z)
	_add_ramp(Vector3(0.0, 0.0, -35.0), Vector3(0.0, 6.5, -16.5), 14.0, 0.6, _m_road, _m_steel)
	_add_ramp(Vector3(0.0, 0.0, 35.0), Vector3(0.0, 6.5, 16.5), 14.0, 0.6, _m_road, _m_steel)

	# Cover walls on Tier 2 deck
	for sx in [-12.0, 12.0]:
		_add_box(Vector3(sx, 7.7, 0.0), Vector3(1.4, 2.4, 12.0), _m_steel)
	_add_box(Vector3(0.0, 7.6, -15.5), Vector3(8.0, 2.0, 1.0), _m_red_armor)
	_add_box(Vector3(0.0, 7.6, 15.5), Vector3(8.0, 2.0, 1.0), _m_blue_armor)

	# Tier 3: Elevated Reactor Core Overlook (Y = 15.0) supported by 4 angled steel columns
	for sx in [-9.0, 9.0]:
		for sz in [-7.0, 7.0]:
			_add_pillar_range(sx, sz, 6.5, 15.0, 1.6, 1.6, _m_steel)
	_add_slab(0.0, 15.0, 0.0, 24.0, 18.0, 0.7, _m_grate)
	_add_box(Vector3(0.0, 15.05, 0.0), Vector3(24.4, 0.45, 0.5), _m_gold_glow, Vector3.ZERO, false)
	# Low chest cover on Tier 3
	_add_cover_edge(Vector3(-10.0, 15.0, -8.5), Vector3(10.0, 15.0, -8.5), 1.25, 0.45, _m_steel, 4.0)
	_add_cover_edge(Vector3(-10.0, 15.0, 8.5), Vector3(10.0, 15.0, 8.5), 1.25, 0.45, _m_steel, 4.0)

	# Glowing central energy core column in the underpass
	_add_cyl(Vector3(0.0, 3.25, 0.0), 2.1, 6.5, _m_gold_glow, 14, true)
	_add_light(Vector3(0.0, 10.5, 0.0), Color(1.0, 0.82, 0.25), 5.0, 38.0)

	# Jump Pads launching onto Tier 3 Overlook from West & East deck wings
	_add_jump_pad(Vector3(-19.5, 6.5, 0.0), Vector3(9.5, 22.0, 0.0), Color(1.0, 0.82, 0.22), 2.2)
	_add_jump_pad(Vector3(19.5, 6.5, 0.0), Vector3(-9.5, 22.0, 0.0), Color(1.0, 0.82, 0.22), 2.2)

	# Contested Midfield Super-Weapons!
	_reg_pickup("weapon", WeaponDB.WeaponId.BFG_CANNON, Vector3(0.0, 15.6, 0.0))
	_reg_pickup("weapon", WeaponDB.WeaponId.GRAVITY_CANNON, Vector3(-18.0, 7.1, -10.0))
	_reg_pickup("weapon", WeaponDB.WeaponId.GRAVITY_CANNON, Vector3(18.0, 7.1, 10.0))
	_reg_pickup("weapon", WeaponDB.WeaponId.PLASMA_RIFLE, Vector3(-18.0, 7.1, 10.0))
	_reg_pickup("weapon", WeaponDB.WeaponId.FLAMETHROWER, Vector3(18.0, 7.1, -10.0))
	_reg_pickup("health", 0, Vector3(-6.0, 0.6, 0.0))
	_reg_pickup("health", 0, Vector3(6.0, 0.6, 0.0))
	_reg_pickup("ammo", 0, Vector3(0.0, 7.1, -8.0))
	_reg_pickup("ammo", 0, Vector3(0.0, 7.1, 8.0))

	_reg_barrel(Vector3(-8.0, 6.5, -11.0))
	_reg_barrel(Vector3(8.0, 6.5, 11.0))
	_reg_barrel(Vector3(-8.0, 6.5, 11.0))
	_reg_barrel(Vector3(8.0, 6.5, -11.0))
	_reg_barrel(Vector3(0.0, 0.0, -10.0))
	_reg_barrel(Vector3(0.0, 0.0, 10.0))

	_reg_waypoint(Vector3(0.0, 7.0, 0.0))
	_reg_waypoint(Vector3(-18.0, 7.0, 0.0))
	_reg_waypoint(Vector3(18.0, 7.0, 0.0))

# ------------------------------------------------------------------------------
# HIGHWAY COVER, SHIPPING CONTAINERS & ELEVATED FLANK CANYON CATWALKS
# ------------------------------------------------------------------------------

func _build_highway_cover_and_flanks() -> void:
	# Elevated West (X=-41) and East (X=+41) flank catwalks spanning between the Forward Outposts and Mid!
	for side in [-1.0, 1.0]:
		var s := float(side)
		var fx := s * 41.0
		var lm_id := "west_catwalk" if s < 0 else "east_catwalk"
		var lm_name := "WEST FLANK CATWALK" if s < 0 else "EAST FLANK CATWALK"
		_reg_landmark(lm_id, lm_name, "High-Speed Grapple & Sniper Trench", Vector3(fx, 6.0, 0.0), 22.0)

		# Elevated flank bridge running from Z=-105 to Z=+105 at Y = 6.5
		_add_slab(fx, 6.5, 0.0, 10.0, 210.0, 0.65, _m_grate)
		# Support piers every 35m
		for zp in range(-95, 100, 35):
			_add_pillar_range(fx, float(zp), 0.0, 6.5, 2.4, 2.4, _m_steel)
		# Ramps descending at both ends (Z=-105 -> -125 and Z=+105 -> +125)
		_add_ramp(Vector3(fx, 0.0, -126.0), Vector3(fx, 6.5, -104.0), 6.0, 0.5, _m_grate, _m_steel)
		_add_ramp(Vector3(fx, 0.0, 126.0), Vector3(fx, 6.5, 104.0), 6.0, 0.5, _m_grate, _m_steel)
		# Cross-walkway connecting flank catwalk directly into Central Reactor Deck at Z=0!
		_add_slab(s * 30.0, 6.5, 0.0, 14.0, 8.0, 0.6, _m_grate)

		# Mid-catwalk cover & power pickups
		for cz in [-60.0, 0.0, 60.0]:
			_add_box(Vector3(fx - s * 4.2, 7.6, cz), Vector3(0.7, 2.2, 8.0), _m_steel)
			_reg_waypoint(Vector3(fx, 7.0, cz))
		_reg_pickup("weapon", WeaponDB.WeaponId.BURST_RIFLE, Vector3(fx, 7.1, -60.0))
		_reg_pickup("weapon", WeaponDB.WeaponId.BURST_RIFLE, Vector3(fx, 7.1, 60.0))
		_reg_pickup("health", 0, Vector3(fx, 7.1, 0.0))
		_reg_pickup("grapple", 0, Vector3(fx, 7.1, -15.0))
		_reg_barrel(Vector3(fx, 6.5, -30.0))
		_reg_barrel(Vector3(fx, 6.5, 30.0))

	# Tactical highway cover clusters between bases & bunkers (Z = +-165 and +-62)
	for z_zone in [-165.0, -62.0, 62.0, 165.0]:
		var mat_c := _m_container_orange if absf(z_zone) > 100.0 else _m_container_olive
		# Hollow drive-through / walk-through shipping containers along highway shoulders
		_add_container(-20.0, 0.0, z_zone, 5.5, 4.4, 13.0, mat_c, _m_steel, true, false)
		_add_container(20.0, 0.0, z_zone, 5.5, 4.4, 13.0, mat_c, _m_steel, true, false)
		# Low concrete highway dividers & angled steel barriers
		_add_box(Vector3(-8.5, 0.9, z_zone - 6.0), Vector3(3.4, 1.8, 1.2), _m_concrete, Vector3(0.0, 18.0, 0.0))
		_add_box(Vector3(8.5, 0.9, z_zone + 6.0), Vector3(3.4, 1.8, 1.2), _m_concrete, Vector3(0.0, -18.0, 0.0))
		_reg_barrel(Vector3(-14.0, 0.0, z_zone))
		_reg_barrel(Vector3(14.0, 0.0, z_zone))
		_reg_waypoint(Vector3(0.0, 1.0, z_zone))
		# Overhead steel grapple arches spanning the highway every 100m!
		_add_pillar_range(-28.0, z_zone, 0.0, 18.0, 2.2, 2.2, _m_steel)
		_add_pillar_range(28.0, z_zone, 0.0, 18.0, 2.2, 2.2, _m_steel)
		_add_box(Vector3(0.0, 18.5, z_zone), Vector3(58.0, 1.8, 2.2), _m_steel)
		var arch_glow := _m_red_glow if z_zone < 0.0 else _m_blue_glow
		_add_box(Vector3(0.0, 17.5, z_zone), Vector3(32.0, 0.45, 2.4), arch_glow, Vector3.ZERO, false)

	# Mid-highway ammo/medkits at +-165 and +-62
	for z_m in [-165.0, 165.0]:
		_reg_pickup("ammo", 0, Vector3(-20.0, 0.6, z_m))
		_reg_pickup("health", 0, Vector3(20.0, 0.6, z_m))
	for z_m in [-62.0, 62.0]:
		_reg_pickup("weapon", WeaponDB.WeaponId.SHOTGUN, Vector3(-20.0, 0.6, z_m))
		_reg_pickup("weapon", WeaponDB.WeaponId.SMG, Vector3(20.0, 0.6, z_m))
