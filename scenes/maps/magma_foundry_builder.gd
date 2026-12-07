class_name MagmaFoundryBuilder
extends ProceduralMapBase

# Magma Foundry: Volcanic industrial smelter & molten caldera.
# 9 named landmarks, central Crucible ring with geyser jump-pad core, Blast Furnace,
# Ore Refinery, Obsidian Ridge, Slag Docks, 4 outer volcanic bastions, and a live
# Molten Lava Caldera HazardZone below that burns & thermal-launches players!

var _m_basalt: StandardMaterial3D
var _m_basalt_dark: StandardMaterial3D
var _m_iron: StandardMaterial3D
var _m_iron_dark: StandardMaterial3D
var _m_grate: StandardMaterial3D
var _m_rust: StandardMaterial3D
var _m_hazard: StandardMaterial3D
var _m_concrete: StandardMaterial3D
var _m_lava: StandardMaterial3D
var _m_lava_bright: StandardMaterial3D
var _m_glow_amber: StandardMaterial3D
var _m_glow_red: StandardMaterial3D

static func build() -> Dictionary:
	var b := MagmaFoundryBuilder.new()
	return b._execute()

func _execute() -> Dictionary:
	_init_map_root("MagmaFoundryMap")
	_init_materials()

	_add_environment(
		Color(0.18, 0.05, 0.04),    # Smoldering volcanic sky top
		Color(0.82, 0.30, 0.10),    # Molten sunset horizon
		Color(0.32, 0.07, 0.02),    # Lava under-glow
		Color(0.75, 0.24, 0.06),    # Fiery ground horizon
		Vector3(-34.0, -40.0, 0.0), # Low dramatic volcanic sun
		Color(1.0, 0.68, 0.42),
		1.45,
		Color(0.45, 0.22, 0.14),
		0.65,
		true,
		Color(0.42, 0.16, 0.08),
		0.0025
	)
	_add_world_boundary_walls(148.0, 240.0)

	_build_molten_caldera_floor()
	_build_central_crucible()
	_build_blast_furnace()
	_build_ore_refinery()
	_build_obsidian_ridge()
	_build_slag_docks()
	_build_outer_bastions()
	_build_foundry_bridges()
	_build_volcanic_rim_cliffs()

	return _finalize_result(func(_xz: Vector3) -> float: return 0.0)

func _init_materials() -> void:
	if _is_headless:
		return
	_m_basalt = _get_mat(Color(0.20, 0.18, 0.19), 0.12, 0.88)
	_m_basalt_dark = _get_mat(Color(0.11, 0.10, 0.11), 0.15, 0.90)
	_m_iron = _get_mat(Color(0.30, 0.30, 0.32), 0.72, 0.42)
	_m_iron_dark = _get_mat(Color(0.15, 0.15, 0.17), 0.78, 0.38)
	_m_grate = _get_mat(Color(0.24, 0.22, 0.21), 0.65, 0.50)
	_m_rust = _get_mat(Color(0.54, 0.20, 0.11), 0.45, 0.58)
	_m_hazard = _get_mat(Color(0.92, 0.68, 0.10), 0.25, 0.45)
	_m_concrete = _get_mat(Color(0.36, 0.33, 0.31), 0.08, 0.85)
	_m_lava = _get_mat(Color(0.95, 0.25, 0.03), 0.0, 0.35, Color(1.0, 0.28, 0.03), 1.9)
	_m_lava_bright = _get_mat(Color(1.0, 0.68, 0.10), 0.0, 0.25, Color(1.0, 0.58, 0.06), 2.8)
	_m_glow_amber = _get_mat(Color(1.0, 0.68, 0.14), 0.2, 0.25, Color(1.0, 0.56, 0.08), 2.1)
	_m_glow_red = _get_mat(Color(1.0, 0.18, 0.08), 0.2, 0.25, Color(1.0, 0.15, 0.06), 2.4)

# ------------------------------------------------------------------------------
# MOLTEN LAVA CALDERA FLOOR (Y = -8.0) + LIVE THERMAL HAZARD ZONE
# ------------------------------------------------------------------------------

func _build_molten_caldera_floor() -> void:
	# Huge glowing lava sea below the foundry walkways (solid crust underneath so players bounce rather than falling infinitely!)
	_add_slab(0.0, -8.2, 0.0, 310.0, 310.0, 2.0, _m_lava)

	# Bright magma veins & stepping basalt islands across the lava floor
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001337
	for _i in range(26):
		var vx := rng.randf_range(-105.0, 105.0)
		var vz := rng.randf_range(-105.0, 105.0)
		_add_box(Vector3(vx, -8.1, vz), Vector3(rng.randf_range(6.0, 20.0), 0.16, rng.randf_range(1.5, 4.0)), _m_lava_bright, Vector3(0.0, rng.randf_range(0.0, 180.0), 0.0), false, 0)

	# Cooled basalt stepping stones scattered around mid-caldera (safe islands at Y = -3.5)
	var rocks: Array = [
		Vector3(34.0, -3.5, -34.0),
		Vector3(-34.0, -3.5, -34.0),
		Vector3(34.0, -3.5, 34.0),
		Vector3(-34.0, -3.5, 34.0),
	]
	for rp in rocks:
		_add_cyl(Vector3(rp.x, rp.y - 3.0, rp.z), 7.5, 6.0, _m_basalt, 10, true)
		_add_jump_pad(rp, Vector3(-signf(rp.x) * 16.0, 27.0, -signf(rp.z) * 16.0), Color(1.0, 0.52, 0.10), 2.2)

	# Live HazardZone covering the molten lava surface (Y = -9.0 .. -5.8)
	_add_hazard_zone(
		Vector3(0.0, -7.4, 0.0),
		Vector3(295.0, 3.2, 295.0),
		28.0,
		Vector3(0.0, 31.0, 0.0),
		"Molten Lava",
		Color(1.0, 0.35, 0.05)
	)

# ------------------------------------------------------------------------------
# POI 1: THE CRUCIBLE (0, 0, 0) — Central Foundry Ring & Molten Geyser Core
# ------------------------------------------------------------------------------

func _build_central_crucible() -> void:
	_reg_landmark("the_crucible", "THE CRUCIBLE", "Molten Core & Upper Smelter Ring", Vector3(0.0, 4.0, 0.0), 29.0)
	_reg_spawn_point(Vector3(14.0, 0.6, 0.0))
	_reg_spawn_point(Vector3(-14.0, 0.6, 0.0))
	_reg_spawn_point(Vector3(0.0, 0.6, 14.0))
	_reg_spawn_point(Vector3(0.0, 0.6, -14.0))

	# Main Crucible Ring Deck (Y = 0) surrounding a 12m x 12m open lava crucible shaft!
	_add_slab(0.0, 0.0, -14.0, 40.0, 12.0, 1.4, _m_iron_dark)
	_add_slab(0.0, 0.0, 14.0, 40.0, 12.0, 1.4, _m_iron_dark)
	_add_slab(-14.0, 0.0, 0.0, 12.0, 16.0, 1.4, _m_iron_dark)
	_add_slab(14.0, 0.0, 0.0, 12.0, 16.0, 1.4, _m_iron_dark)

	# Heavy support legs plunging into the lava below
	for sx in [-17.0, 17.0]:
		for sz in [-17.0, 17.0]:
			_add_pillar_range(sx, sz, -10.0, 12.0, 3.2, 3.2, _m_basalt_dark)
			_add_box(Vector3(sx, 11.0, sz), Vector3(3.5, 0.45, 3.5), _m_glow_amber, Vector3.ZERO, false)

	# Central Suspended Smelter Vat Platform right over the glowing core (Y = -2.2) with thermal Jump Pad!
	_add_cyl(Vector3(0.0, -3.2, 0.0), 5.2, 2.0, _m_iron_dark, 12, true)
	_add_cyl(Vector3(0.0, -2.0, 0.0), 5.4, 0.35, _m_glow_amber, 12, false)
	# 4 Narrow Crossing Beams into the Central Vat
	_add_slab(0.0, -0.8, -6.5, 3.2, 5.5, 0.5, _m_grate)
	_add_slab(0.0, -0.8, 6.5, 3.2, 5.5, 0.5, _m_grate)
	_add_slab(-6.5, -0.8, 0.0, 5.5, 3.2, 0.5, _m_grate)
	_add_slab(6.5, -0.8, 0.0, 5.5, 3.2, 0.5, _m_grate)
	_add_jump_pad(Vector3(0.0, -2.2, 0.0), Vector3(0.0, 36.5, 0.0), Color(1.0, 0.52, 0.08), 2.8)

	# Upper Smelter Catwalk Ring at Y = 12.0
	_add_slab(0.0, 12.0, -14.5, 38.0, 7.0, 0.75, _m_grate)
	_add_slab(0.0, 12.0, 14.5, 38.0, 7.0, 0.75, _m_grate)
	_add_slab(-14.5, 12.0, 0.0, 7.0, 22.0, 0.75, _m_grate)
	_add_slab(14.5, 12.0, 0.0, 7.0, 22.0, 0.75, _m_grate)

	# Guardrails with wide bridge gaps
	_add_cover_edge(Vector3(-18.5, 12.0, -17.8), Vector3(18.5, 12.0, -17.8), 1.2, 0.45, _m_iron, 7.0)
	_add_cover_edge(Vector3(-18.5, 12.0, 17.8), Vector3(18.5, 12.0, 17.8), 1.2, 0.45, _m_iron, 7.0)
	_add_cover_edge(Vector3(-18.5, 12.0, -17.8), Vector3(-18.5, 12.0, 17.8), 1.2, 0.45, _m_iron, 7.0)
	_add_cover_edge(Vector3(18.5, 12.0, -17.8), Vector3(18.5, 12.0, 17.8), 1.2, 0.45, _m_iron, 7.0)

	# High Overhead Crucible Crane Beam at Y = 20.0 (crosses East-West!)
	_add_pillar_range(-16.5, 0.0, 12.0, 20.0, 1.6, 1.6, _m_hazard)
	_add_pillar_range(16.5, 0.0, 12.0, 20.0, 1.6, 1.6, _m_hazard)
	_add_slab(0.0, 20.0, 0.0, 36.0, 4.0, 0.7, _m_hazard)
	_add_ramp(Vector3(-14.5, 12.0, -10.5), Vector3(-14.5, 20.0, -1.8), 3.2, 0.42, _m_grate, _m_iron, 0.2)
	_add_ramp(Vector3(14.5, 12.0, 10.5), Vector3(14.5, 20.0, 1.8), 3.2, 0.42, _m_grate, _m_iron, 0.2)

	# Twin Walkable Ramps from Main Deck (Y=0) up to Upper Ring (Y=12)
	_add_ramp(Vector3(-19.5, 0.0, 12.0), Vector3(-19.5, 12.0, -11.5), 4.0, 0.45, _m_grate, _m_iron, 0.3)
	_add_slab(-19.5, 12.0, -14.0, 5.2, 5.2, 0.45, _m_grate)
	_add_ramp(Vector3(19.5, 0.0, -12.0), Vector3(19.5, 12.0, 11.5), 4.0, 0.45, _m_grate, _m_iron, 0.3)
	_add_slab(19.5, 12.0, 14.0, 5.2, 5.2, 0.45, _m_grate)

	# Perimeter cover blocks on Main Deck
	for sx in [-12.0, 12.0]:
		for sz in [-12.0, 12.0]:
			_add_box(Vector3(sx, 1.1, sz), Vector3(3.8, 2.2, 1.1), _m_iron, Vector3(0.0, 45.0 if sx * sz > 0 else -45.0, 0.0))

	_add_light(Vector3(0.0, 3.0, 0.0), Color(1.0, 0.36, 0.06), 5.0, 34.0)
	_add_light(Vector3(0.0, 16.0, 0.0), Color(1.0, 0.55, 0.12), 4.0, 28.0)

	_reg_pickup("weapon", WeaponDB.WeaponId.BFG_CANNON, Vector3(0.0, 20.6, 0.0))
	_reg_pickup("weapon", WeaponDB.WeaponId.FLAMETHROWER, Vector3(0.0, 12.6, -14.5))
	_reg_pickup("weapon", WeaponDB.WeaponId.GRAVITY_CANNON, Vector3(0.0, 12.6, 14.5))
	_reg_pickup("weapon", WeaponDB.WeaponId.SAWBLADE_LAUNCHER, Vector3(0.0, 0.6, 10.0))
	_reg_pickup("weapon", WeaponDB.WeaponId.DOUBLE_BARREL, Vector3(-10.0, 0.6, -8.0))
	_reg_pickup("weapon", WeaponDB.WeaponId.HAND_CANNON, Vector3(10.0, 0.6, 8.0))
	_reg_pickup("weapon", WeaponDB.WeaponId.BURST_RIFLE, Vector3(10.0, 0.6, -8.0))
	_reg_pickup("health", 0, Vector3(-14.0, 0.6, 0.0))
	_reg_pickup("ammo", 0, Vector3(14.0, 0.6, 0.0))
	_reg_pickup("grapple", 0, Vector3(0.0, 0.6, -10.0))
	_reg_barrel(Vector3(-12.0, 0.0, 12.0))
	_reg_barrel(Vector3(12.0, 0.0, -12.0))
	_reg_barrel(Vector3(-12.0, 12.0, -14.5))
	_reg_barrel(Vector3(12.0, 12.0, 14.5))

# ------------------------------------------------------------------------------
# POI 2: NORTH — BLAST FURNACE (0, 5, -72)
# ------------------------------------------------------------------------------

func _build_blast_furnace() -> void:
	var cx := 0.0
	var cz := -72.0
	var y0 := 5.0
	var y1 := 13.0

	_reg_landmark("blast_furnace", "BLAST FURNACE", "Twin Smokestacks & Molten Chute", Vector3(cx, y0 + 3.0, cz), 28.0)
	_reg_spawn_point(Vector3(cx, y0 + 0.5, cz + 6.0))

	_add_pillar_range(cx, cz, -10.0, y0, 40.0, 32.0, _m_basalt)
	_add_slab(cx, y0, cz, 42.0, 34.0, 1.4, _m_iron_dark)

	# Massive Furnace Chamber with glowing molten core mouth & side pass-through tunnels
	_add_box(Vector3(cx, y0 + 4.0, cz - 10.0), Vector3(18.0, 8.0, 10.0), _m_iron)
	_add_box(Vector3(cx, y0 + 2.5, cz - 4.8), Vector3(7.5, 4.5, 0.5), _m_lava_bright, Vector3.ZERO, false) # glowing hearth mouth!
	# Twin Towering Industrial Smokestacks (+30m!)
	for sx in [-7.5, 7.5]:
		_add_cyl(Vector3(cx + sx, y0 + 18.0, cz - 11.0), 3.2, 26.0, _m_iron_dark, 12, true)
		_add_cyl(Vector3(cx + sx, y0 + 29.0, cz - 11.0), 3.45, 1.5, _m_rust, 12, false)
		_add_cyl(Vector3(cx + sx, y0 + 31.2, cz - 11.0), 2.2, 0.8, _m_glow_red, 10, false)

	# Upper Smelter Gallery (Y=13) wrapping front of furnace
	_add_slab(cx, y1, cz - 3.5, 34.0, 11.0, 0.75, _m_grate)
	_add_cover_edge(Vector3(cx - 16.5, y1, cz + 1.8), Vector3(cx + 16.5, y1, cz + 1.8), 1.2, 0.45, _m_iron, 6.0)
	_add_ramp(Vector3(cx - 17.5, y0, cz + 12.0), Vector3(cx - 17.5, y1, cz - 2.0), 3.6, 0.45, _m_grate, _m_iron, 0.3)
	_add_ramp(Vector3(cx + 17.5, y0, cz + 12.0), Vector3(cx + 17.5, y1, cz - 2.0), 3.6, 0.45, _m_grate, _m_iron, 0.3)

	# Southbound Express Launch Pad onto Crucible Upper Ring!
	_add_jump_pad(Vector3(cx, y1, cz - 1.0), Vector3(0.0, 29.0, 32.0), Color(1.0, 0.48, 0.08), 2.2)
	_add_light(Vector3(cx, y0 + 3.5, cz - 1.5), Color(1.0, 0.38, 0.06), 5.0, 30.0)

	_reg_pickup("weapon", WeaponDB.WeaponId.MINIGUN, Vector3(cx, y1 + 0.6, cz - 6.0))
	_reg_pickup("weapon", WeaponDB.WeaponId.ROCKET_LAUNCHER, Vector3(cx - 12.0, y0 + 0.6, cz - 6.0))
	_reg_pickup("health", 0, Vector3(cx + 12.0, y0 + 0.6, cz - 6.0))
	_reg_pickup("ammo", 0, Vector3(cx, y0 + 0.6, cz + 8.0))
	_reg_pickup("grapple", 0, Vector3(cx - 7.0, y0 + 0.6, cz + 8.0))
	_reg_barrel(Vector3(cx - 6.0, y0, cz + 6.0))
	_reg_barrel(Vector3(cx + 6.0, y0, cz + 6.0))

# ------------------------------------------------------------------------------
# POI 3: SOUTH — ORE REFINERY (0, 3, 72)
# ------------------------------------------------------------------------------

func _build_ore_refinery() -> void:
	var cx := 0.0
	var cz := 72.0
	var y0 := 3.0
	var y1 := 10.0

	_reg_landmark("ore_refinery", "ORE REFINERY", "Crusher Hoppers & Conveyor Decks", Vector3(cx, y0 + 2.5, cz), 27.0)
	_reg_spawn_point(Vector3(cx, y0 + 0.5, cz))

	_add_pillar_range(cx, cz, -10.0, y0, 38.0, 30.0, _m_basalt)
	_add_slab(cx, y0, cz, 40.0, 32.0, 1.4, _m_concrete)

	# Twin Giant Ore Silos on SE & SW corners
	for sx in [-12.0, 12.0]:
		_add_cyl(Vector3(cx + sx, y0 + 5.0, cz + 9.0), 4.6, 10.0, _m_rust, 12, true)
		_add_cyl(Vector3(cx + sx, y0 + 9.2, cz + 9.0), 4.8, 0.6, _m_hazard, 12, false)

	# Crusher Deck Bridge connecting the tops of both Ore Silos at Y=10
	_add_slab(cx, y1, cz + 9.0, 30.0, 8.5, 0.75, _m_grate)
	_add_cover_edge(Vector3(cx - 14.5, y1, cz + 4.9), Vector3(cx + 14.5, y1, cz + 4.9), 1.15, 0.4, _m_iron, 6.0)
	_add_ramp(Vector3(cx - 15.0, y0, cz - 7.0), Vector3(cx - 15.0, y1, cz + 5.0), 3.6, 0.45, _m_grate, _m_iron, 0.3)
	_add_ramp(Vector3(cx + 15.0, y0, cz - 7.0), Vector3(cx + 15.0, y1, cz + 5.0), 3.6, 0.45, _m_grate, _m_iron, 0.3)

	# Ground-level Crusher Cover Blocks
	_add_box(Vector3(cx - 6.0, y0 + 1.3, cz - 4.0), Vector3(4.2, 2.6, 2.4), _m_iron)
	_add_box(Vector3(cx + 6.0, y0 + 1.3, cz - 4.0), Vector3(4.2, 2.6, 2.4), _m_iron)

	_add_jump_pad(Vector3(cx, y1, cz + 6.5), Vector3(0.0, 30.0, -32.0), Color(1.0, 0.72, 0.14), 2.2)
	_add_light(Vector3(cx, y0 + 5.0, cz), Color(1.0, 0.65, 0.18), 3.8, 28.0)

	_reg_pickup("weapon", WeaponDB.WeaponId.GRENADE_LAUNCHER, Vector3(cx, y1 + 0.6, cz + 9.0))
	_reg_pickup("weapon", WeaponDB.WeaponId.SHOTGUN, Vector3(cx, y0 + 0.6, cz - 3.0))
	_reg_pickup("health", 0, Vector3(cx - 12.0, y0 + 0.6, cz - 2.0))
	_reg_pickup("ammo", 0, Vector3(cx + 12.0, y0 + 0.6, cz - 2.0))
	_reg_pickup("grapple", 0, Vector3(cx, y0 + 0.6, cz + 6.0))
	_reg_barrel(Vector3(cx, y0, cz + 1.0))
	_reg_barrel(Vector3(cx - 6.0, y1, cz + 9.0))

# ------------------------------------------------------------------------------
# POI 4: EAST — OBSIDIAN RIDGE (74, 8, 0)
# ------------------------------------------------------------------------------

func _build_obsidian_ridge() -> void:
	var cx := 74.0
	var cz := 0.0
	var y0 := 6.0
	var y1 := 13.0

	_reg_landmark("obsidian_ridge", "OBSIDIAN RIDGE", "Basalt Cliffs & Cave Archway", Vector3(cx, y0 + 3.0, cz), 27.0)
	_reg_spawn_point(Vector3(cx - 4.0, y0 + 0.5, cz))

	# Stepped volcanic basalt plateau
	_add_pillar_range(cx, cz, -10.0, y0, 36.0, 42.0, _m_basalt)
	_add_slab(cx + 7.5, y1, cz, 16.0, 34.0, 7.0, _m_basalt_dark)

	# Carved Rock Cave Archway tunnel along the East cliff edge (at y0 = 6)
	_add_slab(cx - 5.0, y1, cz, 12.0, 14.0, 1.4, _m_basalt) # Arch roof spanning over center!
	_add_box(Vector3(cx - 5.0, y0 + 3.2, cz - 10.0), Vector3(11.0, 6.4, 6.0), _m_basalt)
	_add_box(Vector3(cx - 5.0, y0 + 3.2, cz + 10.0), Vector3(11.0, 6.4, 6.0), _m_basalt)
	# Glowing magma fissure veins on the cliff face
	_add_box(Vector3(cx - 0.6, y0 + 2.5, cz), Vector3(0.4, 4.5, 1.8), _m_lava_bright, Vector3.ZERO, false)

	# Ramps climbing from Lower Plateau (Y=6) up to Obsidian Cliff Crest (Y=13)
	_add_ramp(Vector3(cx - 10.0, y0, cz - 18.0), Vector3(cx + 2.0, y1, cz - 14.0), 4.0, 0.5, _m_basalt_dark, null, 0.3)
	_add_ramp(Vector3(cx - 10.0, y0, cz + 18.0), Vector3(cx + 2.0, y1, cz + 14.0), 4.0, 0.5, _m_basalt_dark, null, 0.3)

	# Westbound High Sniper Slingshot Pad shooting right over the Crucible!
	_add_jump_pad(Vector3(cx - 6.0, y1, cz), Vector3(-34.0, 27.0, 0.0), Color(1.0, 0.42, 0.10), 2.3)
	_add_light(Vector3(cx - 5.0, y0 + 3.5, cz), Color(1.0, 0.32, 0.05), 4.0, 24.0)

	_reg_pickup("weapon", WeaponDB.WeaponId.SNIPER, Vector3(cx + 6.0, y1 + 0.6, cz))
	_reg_pickup("weapon", WeaponDB.WeaponId.TESLA_CANNON, Vector3(cx - 5.0, y0 + 0.6, cz))
	_reg_pickup("health", 0, Vector3(cx + 6.0, y1 + 0.6, cz - 10.0))
	_reg_pickup("ammo", 0, Vector3(cx + 6.0, y1 + 0.6, cz + 10.0))
	_reg_pickup("grapple", 0, Vector3(cx + 6.0, y1 + 0.6, cz + 5.0))
	_reg_barrel(Vector3(cx - 9.0, y0, cz - 4.0))
	_reg_barrel(Vector3(cx + 2.0, y1, cz + 4.0))

# ------------------------------------------------------------------------------
# POI 5: WEST — SLAG DOCKS (-74, 3, 0)
# ------------------------------------------------------------------------------

func _build_slag_docks() -> void:
	var cx := -74.0
	var cz := 0.0
	var y0 := 3.0
	var y1 := 10.0

	_reg_landmark("slag_docks", "SLAG DOCKS", "Iron Foundry Hall & Roof Skylights", Vector3(cx, y0 + 2.5, cz), 27.0)
	_reg_spawn_point(Vector3(cx, y0 + 0.5, cz))

	_add_pillar_range(cx, cz, -10.0, y0, 36.0, 40.0, _m_basalt)
	_add_slab(cx, y0, cz, 38.0, 42.0, 1.4, _m_iron_dark)

	# Covered Industrial Foundry Warehouse (with wide N/S/E open bays + skylight roof at Y=10)
	var wall_h := y1 - y0 - 0.6
	_add_box(Vector3(cx - 14.0, y0 + wall_h * 0.5, cz), Vector3(1.2, wall_h, 28.0), _m_rust) # West solid wall
	_add_box(Vector3(cx + 12.0, y0 + wall_h * 0.5, cz - 10.5), Vector3(1.2, wall_h, 9.0), _m_iron)
	_add_box(Vector3(cx + 12.0, y0 + wall_h * 0.5, cz + 10.5), Vector3(1.2, wall_h, 9.0), _m_iron)
	# Roof deck with central skylight opening
	_add_slab(cx - 1.0, y1, cz - 10.0, 28.0, 10.0, 0.75, _m_iron)
	_add_slab(cx - 1.0, y1, cz + 10.0, 28.0, 10.0, 0.75, _m_iron)
	_add_slab(cx - 10.0, y1, cz, 10.0, 10.0, 0.75, _m_iron)
	_add_slab(cx + 8.0, y1, cz, 10.0, 10.0, 0.75, _m_iron)

	# Interior Smelting Ingot Stacks (CQB cover)
	_add_box(Vector3(cx - 4.0, y0 + 1.3, cz - 5.5), Vector3(3.5, 2.6, 3.5), _m_iron)
	_add_box(Vector3(cx - 4.0, y0 + 1.3, cz + 5.5), Vector3(3.5, 2.6, 3.5), _m_iron)
	_add_ramp(Vector3(cx + 15.0, y0, cz - 17.0), Vector3(cx + 6.0, y1, cz - 14.0), 3.6, 0.45, _m_grate, _m_iron, 0.3)
	_add_ramp(Vector3(cx + 15.0, y0, cz + 17.0), Vector3(cx + 6.0, y1, cz + 14.0), 3.6, 0.45, _m_grate, _m_iron, 0.3)

	_add_jump_pad(Vector3(cx + 9.0, y1, cz), Vector3(34.0, 28.0, 0.0), Color(1.0, 0.58, 0.10), 2.2)
	_add_light(Vector3(cx, y0 + 4.5, cz), Color(1.0, 0.52, 0.14), 4.2, 28.0)

	_reg_pickup("weapon", WeaponDB.WeaponId.PLASMA_RIFLE, Vector3(cx - 1.0, y0 + 0.6, cz))
	_reg_pickup("weapon", WeaponDB.WeaponId.SMG, Vector3(cx + 8.0, y1 + 0.6, cz - 8.0))
	_reg_pickup("health", 0, Vector3(cx - 9.0, y0 + 0.6, cz))
	_reg_pickup("ammo", 0, Vector3(cx - 9.0, y1 + 0.6, cz))
	_reg_barrel(Vector3(cx + 2.0, y0, cz - 6.0))
	_reg_barrel(Vector3(cx + 2.0, y0, cz + 6.0))

# ------------------------------------------------------------------------------
# POIs 6-9: 4 CORNER VOLCANIC BASTIONS + OUTER CATWALK NETWORK
# ------------------------------------------------------------------------------

func _build_outer_bastions() -> void:
	var bastions: Array = [
		{"id": "ne_chimney", "name": "NE CHIMNEY STACK", "sub": "Exhaust Tower & Overlook", "pos": Vector3(62.0, 7.0, -62.0), "wid": WeaponDB.WeaponId.RAILGUN},
		{"id": "nw_magma_vent", "name": "NW MAGMA VENT", "sub": "Thermal Geyser Bastion", "pos": Vector3(-62.0, 6.0, -62.0), "wid": WeaponDB.WeaponId.FLAMETHROWER},
		{"id": "se_cooling_vats", "name": "SE COOLING VATS", "sub": "Slag Silo Outpost", "pos": Vector3(62.0, 5.5, 62.0), "wid": WeaponDB.WeaponId.QUAD_ROCKET},
		{"id": "sw_forge_gate", "name": "SW FORGE GATE", "sub": "Iron Bulwark & Rampart", "pos": Vector3(-62.0, 5.0, 62.0), "wid": WeaponDB.WeaponId.MINIGUN},
	]

	for b in bastions:
		var p: Vector3 = b["pos"]
		_reg_landmark(b["id"], b["name"], b["sub"], p + Vector3(0.0, 2.0, 0.0), 21.0)
		_reg_spawn_point(p + Vector3(0.0, 0.5, 0.0))

		_add_pillar_range(p.x, p.z, -10.0, p.y, 22.0, 22.0, _m_basalt)
		_add_slab(p.x, p.y, p.z, 24.0, 24.0, 1.2, _m_iron_dark)

		# Industrial tower / vent pillar
		var sx := signf(p.x)
		var sz := signf(p.z)
		_add_cyl(Vector3(p.x + sx * 5.0, p.y + 7.5, p.z + sz * 5.0), 3.0, 15.0, _m_iron, 10, true)
		_add_cyl(Vector3(p.x + sx * 5.0, p.y + 15.2, p.z + sz * 5.0), 2.1, 0.6, _m_lava_bright, 10, false)

		# Cover barricades
		_add_box(Vector3(p.x - sx * 7.5, p.y + 0.75, p.z), Vector3(0.7, 1.5, 7.5), _m_iron)
		_add_box(Vector3(p.x, p.y + 0.75, p.z - sz * 7.5), Vector3(7.5, 1.5, 0.7), _m_iron)

		# Diagonal express thermal pad toward Crucible
		_add_jump_pad(Vector3(p.x - sx * 5.0, p.y, p.z - sz * 5.0), Vector3(-sx * 26.0, 29.0, -sz * 26.0), Color(1.0, 0.45, 0.08), 2.2)

		# Connect each corner bastion to its 2 adjacent cardinal POIs via iron catwalk ramps
		var target_ns := Vector3(sx * 20.0, 5.0 if sz < 0 else 3.0, sz * 72.0)
		_add_ramp(Vector3(p.x - sx * 12.0, p.y, p.z + sz * 4.0), target_ns, 4.4, 0.55, _m_grate, _m_iron, 0.2)

		var target_ew := Vector3(sx * 74.0, 6.0 if sx > 0 else 3.0, sz * 20.0)
		_add_ramp(Vector3(p.x + sx * 4.0, p.y, p.z - sz * 12.0), target_ew, 4.4, 0.55, _m_grate, _m_iron, 0.2)

		_reg_pickup("weapon", b["wid"], p + Vector3(-sx * 1.5, 0.6, -sz * 1.5))
		_reg_pickup("health", 0, p + Vector3(sx * 7.0, 0.6, -sz * 6.0))
		_reg_pickup("ammo", 0, p + Vector3(-sx * 6.0, 0.6, sz * 7.0))
		_reg_barrel(p + Vector3(0.0, 0.0, -sz * 4.0))

# ------------------------------------------------------------------------------
# 4 CARDINAL IRON BLAST BRIDGES (Crucible <-> 4 Foundry POIs)
# ------------------------------------------------------------------------------

func _build_foundry_bridges() -> void:
	_build_blast_bridge(Vector3(0.0, 0.0, -20.0), Vector3(0.0, 5.0, -55.0))
	_build_blast_bridge(Vector3(0.0, 0.0, 20.0), Vector3(0.0, 3.0, 56.0))
	_build_blast_bridge(Vector3(20.0, 0.0, 0.0), Vector3(56.0, 6.0, 0.0))
	_build_blast_bridge(Vector3(-20.0, 0.0, 0.0), Vector3(-55.0, 3.0, 0.0))

	# High Upper-Ring Bridges connecting Crucible Y=12 straight to Blast Furnace & Obsidian Ridge!
	_add_ramp(Vector3(0.0, 12.0, -18.0), Vector3(0.0, 13.0, -66.5), 3.8, 0.5, _m_grate, _m_iron, 0.2)
	_add_ramp(Vector3(18.0, 12.0, 0.0), Vector3(62.5, 13.0, 0.0), 3.8, 0.5, _m_grate, _m_iron, 0.2)

func _build_blast_bridge(from_pt: Vector3, to_pt: Vector3) -> void:
	_add_ramp(from_pt, to_pt, 7.2, 0.8, _m_iron_dark, _m_rust, 0.3)
	var mid := (from_pt + to_pt) * 0.5
	_add_pillar_range(mid.x, mid.z, -10.0, mid.y - 0.5, 2.8, 2.8, _m_basalt_dark)
	var dir := (to_pt - from_pt).normalized()
	var right := dir.cross(Vector3.UP).normalized()
	_add_box(mid + right * 2.2 + Vector3.UP * 0.75, Vector3(1.5, 1.4, 1.5), _m_iron)
	_add_box(mid - right * 2.2 + Vector3.UP * 0.75, Vector3(1.5, 1.4, 1.5), _m_iron)
	_reg_barrel(mid + right * 1.8 + Vector3.UP * 0.1)
	_reg_waypoint(mid + Vector3.UP * 1.0)

# ------------------------------------------------------------------------------
# VOLCANIC CALDERA RIM CLIFFS (Visual dramatic volcano walls encircling map)
# ------------------------------------------------------------------------------

func _build_volcanic_rim_cliffs() -> void:
	if _is_headless:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 77742
	for i in range(28):
		var ang := (float(i) / 28.0) * TAU
		var dist := rng.randf_range(148.0, 172.0)
		var cx := cos(ang) * dist
		var cz := sin(ang) * dist
		var h := rng.randf_range(52.0, 108.0)
		var w := rng.randf_range(34.0, 56.0)
		var d := rng.randf_range(22.0, 38.0)
		_add_box(Vector3(cx, h * 0.5 - 14.0, cz), Vector3(w, h, d), _m_basalt_dark, Vector3(0.0, rad_to_deg(-ang), 0.0), false, 0)
		if i % 3 == 0:
			# Glowing lava waterfall streak down the caldera wall!
			var in_dir := Vector3(-cos(ang), 0.0, -sin(ang))
			_add_box(Vector3(cx, h * 0.35 - 10.0, cz) + in_dir * (d * 0.48), Vector3(3.2, h * 0.72, 1.2), _m_lava_bright, Vector3(0.0, rad_to_deg(-ang), 0.0), false, 0)
