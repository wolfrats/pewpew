class_name WeaponModelBuilder
extends RefCounted

static var _mat_cache: Dictionary = {}
static var _box_cache: Dictionary = {}
static var _cyl_cache: Dictionary = {}

static func _mat(col: Color, metallic: float = 0.35, roughness: float = 0.45, emission: Color = Color.BLACK, emission_energy: float = 0.0) -> StandardMaterial3D:
	var key := "%s|%.3f|%.3f|%s|%.3f" % [col.to_html(true), metallic, roughness, emission.to_html(true), emission_energy]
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

static func _get_box(size: Vector3) -> BoxMesh:
	if _box_cache.has(size):
		return _box_cache[size]
	var box := BoxMesh.new()
	box.size = size
	_box_cache[size] = box
	return box

static func _get_cyl(top_radius: float, bottom_radius: float, height: float, radial_segments: int = 10) -> CylinderMesh:
	var key := "%.4f|%.4f|%.4f|%d" % [top_radius, bottom_radius, height, radial_segments]
	if _cyl_cache.has(key):
		return _cyl_cache[key]
	var cyl := CylinderMesh.new()
	cyl.top_radius = top_radius
	cyl.bottom_radius = bottom_radius
	cyl.height = height
	cyl.radial_segments = radial_segments
	_cyl_cache[key] = cyl
	return cyl

static func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, cast_shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _get_box(size)
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	if not cast_shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func _add_cyl(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3(90, 0, 0), cast_shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _get_cyl(radius, radius, height, 10)
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	if not cast_shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func build_weapon_model(weapon_id: int) -> Node3D:
	var spec := WeaponDB.get_weapon(weapon_id)
	var root := Node3D.new()
	root.name = "WeaponModel_%d" % weapon_id

	var body_mat := _mat(spec["color"], 0.45, 0.4)
	var dark_mat := _mat(Color(0.12, 0.13, 0.16), 0.55, 0.35)
	var accent_mat := _mat(spec["accent"], 0.3, 0.3, spec["accent"], 0.7)
	var copper_mat := _mat(Color(0.78, 0.44, 0.18), 0.75, 0.28)

	var muzzle := Marker3D.new()
	muzzle.name = "Muzzle"
	root.add_child(muzzle)

	match weapon_id:
		WeaponDB.WeaponId.ASSAULT_RIFLE:
			_add_box(root, Vector3(0.11, 0.14, 0.65), Vector3(0, 0, -0.15), body_mat)
			_add_box(root, Vector3(0.09, 0.12, 0.32), Vector3(0, -0.02, 0.28), dark_mat)
			_add_box(root, Vector3(0.07, 0.24, 0.11), Vector3(0, -0.18, -0.18), dark_mat, Vector3(14, 0, 0))
			_add_cyl(root, 0.032, 0.55, Vector3(0, 0.02, -0.62), dark_mat)
			_add_box(root, Vector3(0.07, 0.06, 0.24), Vector3(0, 0.10, -0.08), accent_mat, Vector3.ZERO, false)
			muzzle.position = Vector3(0, 0.02, -0.92)

		WeaponDB.WeaponId.SHOTGUN:
			_add_box(root, Vector3(0.12, 0.14, 0.48), Vector3(0, 0, -0.05), body_mat)
			_add_box(root, Vector3(0.10, 0.13, 0.38), Vector3(0, -0.05, 0.32), body_mat, Vector3(-10, 0, 0))
			_add_cyl(root, 0.042, 0.78, Vector3(0, 0.04, -0.58), dark_mat)
			_add_cyl(root, 0.035, 0.65, Vector3(0, -0.03, -0.52), dark_mat)
			_add_box(root, Vector3(0.13, 0.10, 0.24), Vector3(0, -0.05, -0.45), accent_mat, Vector3.ZERO, false)
			muzzle.position = Vector3(0, 0.04, -1.0)

		WeaponDB.WeaponId.SMG:
			_add_box(root, Vector3(0.10, 0.14, 0.42), Vector3(0, 0, -0.10), body_mat)
			_add_box(root, Vector3(0.06, 0.30, 0.07), Vector3(0, -0.22, -0.16), dark_mat, Vector3(8, 0, 0))
			_add_cyl(root, 0.03, 0.28, Vector3(0, 0.02, -0.40), dark_mat)
			_add_box(root, Vector3(0.11, 0.04, 0.26), Vector3(0, 0.08, -0.12), accent_mat, Vector3.ZERO, false)
			muzzle.position = Vector3(0, 0.02, -0.56)

		WeaponDB.WeaponId.ROCKET_LAUNCHER:
			_add_cyl(root, 0.13, 1.35, Vector3(0, 0.05, -0.15), body_mat)
			_add_cyl(root, 0.16, 0.16, Vector3(0, 0.05, 0.55), dark_mat)
			_add_cyl(root, 0.15, 0.16, Vector3(0, 0.05, -0.82), dark_mat)
			var cone := MeshInstance3D.new()
			cone.mesh = _get_cyl(0.015, 0.11, 0.34, 12)
			cone.material_override = accent_mat
			cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			cone.position = Vector3(0, 0.05, -0.96)
			cone.rotation_degrees = Vector3(-90, 0, 0)
			root.add_child(cone)
			_add_box(root, Vector3(0.08, 0.18, 0.08), Vector3(0, -0.12, -0.2), dark_mat)
			muzzle.position = Vector3(0, 0.05, -1.16)

		WeaponDB.WeaponId.GRENADE_LAUNCHER:
			_add_box(root, Vector3(0.12, 0.15, 0.42), Vector3(0, 0.02, 0.05), body_mat)
			_add_cyl(root, 0.15, 0.26, Vector3(0, -0.02, -0.24), accent_mat)
			_add_cyl(root, 0.075, 0.52, Vector3(0, 0.03, -0.60), dark_mat)
			_add_box(root, Vector3(0.09, 0.12, 0.28), Vector3(0, -0.02, 0.34), dark_mat)
			muzzle.position = Vector3(0, 0.03, -0.90)

		WeaponDB.WeaponId.MINIGUN:
			_add_box(root, Vector3(0.28, 0.26, 0.50), Vector3(0, -0.04, 0.05), body_mat)
			_add_box(root, Vector3(0.22, 0.05, 0.36), Vector3(0, 0.14, 0.02), accent_mat, Vector3.ZERO, false)
			var spinner := Node3D.new()
			spinner.name = "Spinner"
			spinner.position = Vector3(0, -0.04, -0.55)
			root.add_child(spinner)
			for i in range(6):
				var ang := i * TAU / 6.0
				_add_cyl(spinner, 0.026, 0.92, Vector3(cos(ang) * 0.085, sin(ang) * 0.085, 0), dark_mat)
			_add_cyl(spinner, 0.125, 0.06, Vector3(0, 0, -0.22), accent_mat, Vector3(90, 0, 0), false)
			_add_cyl(spinner, 0.125, 0.06, Vector3(0, 0, 0.22), dark_mat)
			muzzle.position = Vector3(0, -0.04, -1.06)

		WeaponDB.WeaponId.RAILGUN:
			_add_box(root, Vector3(0.14, 0.18, 0.65), Vector3(0, 0, -0.05), body_mat)
			_add_box(root, Vector3(0.05, 0.06, 0.88), Vector3(-0.065, 0.03, -0.68), body_mat)
			_add_box(root, Vector3(0.05, 0.06, 0.88), Vector3(0.065, 0.03, -0.68), body_mat)
			_add_box(root, Vector3(0.05, 0.035, 0.86), Vector3(0, 0.03, -0.66), accent_mat, Vector3.ZERO, false)
			_add_box(root, Vector3(0.09, 0.08, 0.30), Vector3(0, 0.14, -0.10), dark_mat)
			muzzle.position = Vector3(0, 0.03, -1.16)

		WeaponDB.WeaponId.SNIPER:
			# Sleek heavy .50 cal anti-materiel sniper rifle
			_add_box(root, Vector3(0.10, 0.14, 0.64), Vector3(0, 0, -0.06), body_mat)
			_add_box(root, Vector3(0.085, 0.14, 0.38), Vector3(0, -0.03, 0.40), dark_mat) # stock + cheek rest
			_add_box(root, Vector3(0.06, 0.18, 0.12), Vector3(0, -0.15, -0.14), dark_mat) # heavy .50 mag
			_add_cyl(root, 0.028, 0.98, Vector3(0, 0.02, -0.84), dark_mat) # long precision barrel
			_add_box(root, Vector3(0.10, 0.075, 0.16), Vector3(0, 0.02, -1.34), body_mat) # muzzle brake
			_add_cyl(root, 0.045, 0.44, Vector3(0, 0.14, -0.10), dark_mat) # sniper scope tube
			_add_cyl(root, 0.054, 0.05, Vector3(0, 0.14, -0.32), accent_mat, Vector3(90, 0, 0), false) # green optic lens
			muzzle.position = Vector3(0, 0.02, -1.44)

		WeaponDB.WeaponId.PLASMA_RIFLE:
			# Futuristic bullpup plasma rifle with glowing violet/cyan energy coils
			var cyan_mat := _mat(Color(0.35, 0.92, 1.0), 0.2, 0.25, Color(0.35, 0.92, 1.0), 1.2)
			_add_box(root, Vector3(0.15, 0.18, 0.72), Vector3(0, 0.0, -0.12), body_mat)
			_add_box(root, Vector3(0.12, 0.13, 0.28), Vector3(0, -0.04, 0.32), dark_mat) # bullpup buttstock
			_add_box(root, Vector3(0.17, 0.07, 0.34), Vector3(0, 0.04, -0.38), accent_mat, Vector3.ZERO, false) # plasma chamber
			_add_box(root, Vector3(0.05, 0.05, 0.36), Vector3(-0.07, 0.03, -0.66), dark_mat) # left prong
			_add_box(root, Vector3(0.05, 0.05, 0.36), Vector3(0.07, 0.03, -0.66), dark_mat) # right prong
			_add_cyl(root, 0.035, 0.40, Vector3(0, 0.03, -0.64), cyan_mat, Vector3(90, 0, 0), false) # energy core
			muzzle.position = Vector3(0, 0.03, -0.88)

		WeaponDB.WeaponId.FLAMETHROWER:
			# Heavy industrial flamethrower with underslung fuel tank & pilot flame nozzle
			_add_box(root, Vector3(0.16, 0.16, 0.62), Vector3(0, 0.02, -0.08), body_mat)
			_add_cyl(root, 0.11, 0.48, Vector3(0, -0.15, -0.18), body_mat) # pressurized fuel tank
			_add_cyl(root, 0.055, 0.56, Vector3(0, 0.03, -0.64), dark_mat) # wide nozzle shroud
			_add_cyl(root, 0.068, 0.12, Vector3(0, 0.03, -0.88), copper_mat) # brass nozzle tip
			_add_box(root, Vector3(0.04, 0.04, 0.14), Vector3(0, -0.04, -0.94), accent_mat, Vector3.ZERO, false) # glowing pilot flame
			_add_box(root, Vector3(0.10, 0.05, 0.28), Vector3(0, 0.13, -0.04), dark_mat) # top carry handle
			muzzle.position = Vector3(0, 0.03, -1.02)

		WeaponDB.WeaponId.TESLA_CANNON:
			# Copper-ringed Tesla coil gun with glowing electric emitter forks
			_add_box(root, Vector3(0.16, 0.18, 0.54), Vector3(0, 0, 0.0), body_mat)
			_add_cyl(root, 0.042, 0.72, Vector3(0, 0.02, -0.58), dark_mat) # central core rod
			for z_off in [-0.36, -0.52, -0.68, -0.84]:
				_add_cyl(root, 0.095, 0.045, Vector3(0, 0.02, z_off), copper_mat) # copper induction coils
				_add_cyl(root, 0.062, 0.025, Vector3(0, 0.02, z_off - 0.07), accent_mat, Vector3(90, 0, 0), false) # glowing arc rings
			_add_box(root, Vector3(0.035, 0.035, 0.22), Vector3(-0.075, 0.02, -1.0), accent_mat, Vector3(0, 12, 0), false)
			_add_box(root, Vector3(0.035, 0.035, 0.22), Vector3(0.075, 0.02, -1.0), accent_mat, Vector3(0, -12, 0), false)
			muzzle.position = Vector3(0, 0.02, -1.10)

		WeaponDB.WeaponId.QUAD_ROCKET:
			# Chunky 2x2 quad-tube shoulder missile pod with 4 visible glowing warheads
			_add_box(root, Vector3(0.32, 0.32, 1.05), Vector3(0, 0.06, -0.15), body_mat)
			_add_box(root, Vector3(0.35, 0.06, 0.16), Vector3(0, 0.22, -0.45), accent_mat, Vector3.ZERO, false) # hazard stripe
			_add_box(root, Vector3(0.10, 0.10, 0.28), Vector3(0.21, 0.12, -0.22), dark_mat) # side targeting pod
			for ox in [-0.075, 0.075]:
				for oy in [-0.075, 0.075]:
					_add_cyl(root, 0.062, 1.12, Vector3(ox, 0.06 + oy, -0.16), dark_mat)
					var tip := MeshInstance3D.new()
					tip.mesh = _get_cyl(0.012, 0.052, 0.18, 8)
					tip.material_override = accent_mat
					tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					tip.position = Vector3(ox, 0.06 + oy, -0.78)
					tip.rotation_degrees = Vector3(-90, 0, 0)
					root.add_child(tip)
			_add_box(root, Vector3(0.08, 0.18, 0.08), Vector3(0, -0.16, -0.15), dark_mat)
			muzzle.position = Vector3(0, 0.06, -0.92)

		WeaponDB.WeaponId.HAND_CANNON:
			# Chunky chrome .500 magnum revolver / hand cannon with ribbed barrel & golden cylinder
			_add_box(root, Vector3(0.085, 0.12, 0.24), Vector3(0, 0.0, -0.02), body_mat) # frame
			_add_box(root, Vector3(0.075, 0.22, 0.10), Vector3(0, -0.14, 0.10), dark_mat, Vector3(-18, 0, 0)) # grip
			_add_cyl(root, 0.068, 0.14, Vector3(0, 0.01, -0.10), accent_mat, Vector3(90, 0, 0), false) # revolving cylinder
			_add_box(root, Vector3(0.065, 0.09, 0.44), Vector3(0, 0.04, -0.36), body_mat) # heavy vented barrel shroud
			_add_cyl(root, 0.026, 0.48, Vector3(0, 0.045, -0.38), dark_mat) # bore
			_add_box(root, Vector3(0.03, 0.03, 0.05), Vector3(0, 0.095, -0.54), accent_mat, Vector3.ZERO, false) # front sight
			muzzle.position = Vector3(0, 0.045, -0.64)

		WeaponDB.WeaponId.DOUBLE_BARREL:
			# Side-by-side twin-barrel super shotgun with carved wooden stock & brass breech
			var brass_mat := _mat(Color(0.86, 0.68, 0.22), 0.8, 0.26)
			_add_box(root, Vector3(0.14, 0.12, 0.30), Vector3(0, -0.02, 0.08), brass_mat) # breech
			_add_box(root, Vector3(0.10, 0.13, 0.38), Vector3(0, -0.06, 0.38), body_mat, Vector3(-14, 0, 0)) # wood stock
			_add_box(root, Vector3(0.15, 0.075, 0.28), Vector3(0, -0.04, -0.22), body_mat) # wood forend
			_add_cyl(root, 0.046, 0.72, Vector3(-0.048, 0.03, -0.44), dark_mat) # left barrel
			_add_cyl(root, 0.046, 0.72, Vector3(0.048, 0.03, -0.44), dark_mat) # right barrel
			_add_box(root, Vector3(0.04, 0.03, 0.18), Vector3(0, 0.075, -0.68), accent_mat, Vector3.ZERO, false) # glowing front rib
			muzzle.position = Vector3(0, 0.03, -0.84)

		WeaponDB.WeaponId.BURST_RIFLE:
			# Sleek tactical bullpup 3-round pulse DMR with carry optic & emerald laser rail
			_add_box(root, Vector3(0.11, 0.16, 0.70), Vector3(0, 0.0, -0.08), body_mat)
			_add_box(root, Vector3(0.09, 0.15, 0.24), Vector3(0, -0.02, 0.32), dark_mat) # buttplate
			_add_box(root, Vector3(0.065, 0.22, 0.10), Vector3(0, -0.17, 0.14), dark_mat, Vector3(-8, 0, 0)) # rear bullpup mag
			_add_box(root, Vector3(0.09, 0.07, 0.42), Vector3(0, 0.12, -0.10), dark_mat) # carry optic rail
			_add_box(root, Vector3(0.05, 0.03, 0.46), Vector3(0, 0.16, -0.12), accent_mat, Vector3.ZERO, false) # glowing green optic strip
			_add_cyl(root, 0.028, 0.48, Vector3(0, 0.02, -0.62), dark_mat)
			_add_box(root, Vector3(0.08, 0.06, 0.12), Vector3(0, 0.02, -0.86), body_mat) # compensator
			muzzle.position = Vector3(0, 0.02, -0.96)

		WeaponDB.WeaponId.SAWBLADE_LAUNCHER:
			# Industrial yellow disc launcher with exposed glowing spinning sawblade in front slot!
			_add_box(root, Vector3(0.26, 0.16, 0.68), Vector3(0, 0.0, -0.12), body_mat)
			_add_box(root, Vector3(0.30, 0.04, 0.46), Vector3(0, 0.09, -0.26), dark_mat) # top shroud
			_add_box(root, Vector3(0.30, 0.04, 0.46), Vector3(0, -0.09, -0.26), dark_mat) # bottom shroud
			_add_box(root, Vector3(0.06, 0.05, 0.40), Vector3(-0.14, 0.0, -0.42), accent_mat, Vector3.ZERO, false)
			_add_box(root, Vector3(0.06, 0.05, 0.40), Vector3(0.14, 0.0, -0.42), accent_mat, Vector3.ZERO, false)
			var saw_spin := Node3D.new()
			saw_spin.name = "Spinner"
			saw_spin.position = Vector3(0, 0.0, -0.66)
			saw_spin.rotation_degrees = Vector3(90, 0, 0)
			root.add_child(saw_spin)
			_add_cyl(saw_spin, 0.19, 0.022, Vector3.ZERO, accent_mat, Vector3.ZERO, false) # glowing hot blade disc
			_add_cyl(saw_spin, 0.06, 0.032, Vector3.ZERO, dark_mat, Vector3.ZERO, false) # center hub
			muzzle.position = Vector3(0, 0.0, -0.92)

		WeaponDB.WeaponId.GRAVITY_CANNON:
			# Dark-matter vortex launcher with 3 curving containment prongs & levitating violet core
			var core_mat := _mat(Color(0.12, 0.02, 0.22), 0.1, 0.1, Color(0.85, 0.22, 1.0), 2.2)
			_add_box(root, Vector3(0.20, 0.20, 0.56), Vector3(0, 0.0, 0.02), body_mat)
			_add_cyl(root, 0.14, 0.12, Vector3(0, 0.0, -0.30), dark_mat)
			for i in range(3):
				var ang := i * TAU / 3.0 + PI * 0.166
				var px := cos(ang) * 0.13
				var py := sin(ang) * 0.13
				_add_box(root, Vector3(0.045, 0.045, 0.58), Vector3(px, py, -0.58), dark_mat)
				_add_box(root, Vector3(0.035, 0.035, 0.20), Vector3(px * 0.78, py * 0.78, -0.84), accent_mat, Vector3.ZERO, false)
			var orb := MeshInstance3D.new()
			var sph := SphereMesh.new()
			sph.radius = 0.095
			sph.height = 0.19
			sph.radial_segments = 10
			sph.rings = 6
			orb.mesh = sph
			orb.material_override = core_mat
			orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			orb.position = Vector3(0, 0.0, -0.72)
			root.add_child(orb)
			muzzle.position = Vector3(0, 0.0, -1.00)

		WeaponDB.WeaponId.BFG_CANNON:
			# Colossal iconic emerald-glowing BFG-9000 super-cannon
			var core_glow := _mat(Color(0.28, 1.0, 0.42), 0.1, 0.15, Color(0.22, 1.0, 0.38), 2.5)
			_add_box(root, Vector3(0.32, 0.28, 0.88), Vector3(0, 0.02, -0.14), body_mat) # massive chassis
			_add_box(root, Vector3(0.38, 0.12, 0.50), Vector3(0, 0.02, -0.26), dark_mat) # side cooling armor
			_add_box(root, Vector3(0.39, 0.05, 0.42), Vector3(0, 0.04, -0.26), core_glow, Vector3.ZERO, false) # glowing emerald vent core
			_add_box(root, Vector3(0.20, 0.08, 0.46), Vector3(0, 0.18, -0.18), dark_mat) # top bridge
			_add_cyl(root, 0.13, 0.48, Vector3(0, 0.02, -0.78), dark_mat) # wide plasma accelerator barrel
			_add_cyl(root, 0.095, 0.10, Vector3(0, 0.02, -1.00), core_glow, Vector3(90, 0, 0), false) # glowing emitter ring
			_add_box(root, Vector3(0.10, 0.20, 0.10), Vector3(0, -0.18, -0.12), dark_mat)
			muzzle.position = Vector3(0, 0.02, -1.14)

	return root

static func build_pickup_visual(pickup_type: String, weapon_id: int) -> Node3D:
	if pickup_type == "weapon":
		var m := build_weapon_model(weapon_id)
		m.scale = Vector3.ONE * 1.45
		return m
	elif pickup_type == "health":
		var root := Node3D.new()
		var white := _mat(Color(0.95, 0.95, 0.95), 0.1, 0.35)
		var red := _mat(Color(0.95, 0.12, 0.12), 0.1, 0.3, Color(1.0, 0.15, 0.15), 0.8)
		_add_box(root, Vector3(0.75, 0.45, 0.55), Vector3.ZERO, white)
		_add_box(root, Vector3(0.38, 0.12, 0.58), Vector3(0, 0, 0), red, Vector3.ZERO, false)
		_add_box(root, Vector3(0.12, 0.34, 0.58), Vector3(0, 0, 0), red, Vector3.ZERO, false)
		return root
	elif pickup_type == "grapple":
		var root := Node3D.new()
		var dark := _mat(Color(0.16, 0.20, 0.24), 0.55, 0.38)
		var steel := _mat(Color(0.66, 0.74, 0.80), 0.78, 0.24)
		var cyan := _mat(Color(0.22, 0.96, 0.82), 0.25, 0.22, Color(0.22, 0.96, 0.82), 1.4)
		# Launcher chassis & angled grip
		_add_box(root, Vector3(0.22, 0.24, 0.72), Vector3(0.0, 0.04, 0.02), dark)
		_add_box(root, Vector3(0.14, 0.36, 0.18), Vector3(0.0, -0.22, 0.24), dark, Vector3(18, 0, 0))
		# Cable spool / energy reel
		_add_cyl(root, 0.17, 0.28, Vector3(0.0, 0.05, 0.06), steel, Vector3(0, 0, 90))
		_add_cyl(root, 0.13, 0.31, Vector3(0.0, 0.05, 0.06), cyan, Vector3(0, 0, 90), false)
		# Forward launcher barrel & glowing collar
		_add_cyl(root, 0.075, 0.42, Vector3(0.0, 0.07, -0.44), steel, Vector3(90, 0, 0))
		_add_cyl(root, 0.105, 0.09, Vector3(0.0, 0.07, -0.34), cyan, Vector3(90, 0, 0), false)
		# 3-prong grappling claw at tip
		_add_cyl(root, 0.06, 0.14, Vector3(0.0, 0.07, -0.68), steel, Vector3(90, 0, 0))
		_add_box(root, Vector3(0.055, 0.32, 0.065), Vector3(0.0, 0.22, -0.74), steel, Vector3(-38, 0, 0))
		_add_box(root, Vector3(0.055, 0.32, 0.065), Vector3(-0.15, -0.04, -0.74), steel, Vector3(34, 0, 48))
		_add_box(root, Vector3(0.055, 0.32, 0.065), Vector3(0.15, -0.04, -0.74), steel, Vector3(34, 0, -48))
		root.scale = Vector3.ONE * 1.25
		return root
	else:
		var root := Node3D.new()
		var olive := _mat(Color(0.24, 0.34, 0.18), 0.3, 0.6)
		var yellow := _mat(Color(1.0, 0.8, 0.1), 0.2, 0.4, Color(1.0, 0.75, 0.1), 0.6)
		_add_box(root, Vector3(0.85, 0.52, 0.60), Vector3.ZERO, olive)
		_add_box(root, Vector3(0.88, 0.10, 0.63), Vector3(0, 0.06, 0), yellow, Vector3.ZERO, false)
		return root
