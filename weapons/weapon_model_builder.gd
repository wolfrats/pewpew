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

static func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _get_box(size)
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

static func _add_cyl(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3(90, 0, 0)) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _get_cyl(radius, radius, height, 10)
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

static func build_weapon_model(weapon_id: int) -> Node3D:
	var spec := WeaponDB.get_weapon(weapon_id)
	var root := Node3D.new()
	root.name = "WeaponModel_%d" % weapon_id

	var body_mat := _mat(spec["color"], 0.45, 0.4)
	var dark_mat := _mat(Color(0.12, 0.13, 0.16), 0.55, 0.35)
	var accent_mat := _mat(spec["accent"], 0.3, 0.3, spec["accent"], 0.7)

	var muzzle := Marker3D.new()
	muzzle.name = "Muzzle"
	root.add_child(muzzle)

	match weapon_id:
		WeaponDB.WeaponId.ASSAULT_RIFLE:
			_add_box(root, Vector3(0.11, 0.14, 0.65), Vector3(0, 0, -0.15), body_mat)
			_add_box(root, Vector3(0.09, 0.12, 0.32), Vector3(0, -0.02, 0.28), dark_mat) # stock
			_add_box(root, Vector3(0.07, 0.24, 0.11), Vector3(0, -0.18, -0.18), dark_mat, Vector3(14, 0, 0)) # mag
			_add_cyl(root, 0.032, 0.55, Vector3(0, 0.02, -0.62), dark_mat) # barrel
			_add_box(root, Vector3(0.07, 0.06, 0.24), Vector3(0, 0.10, -0.08), accent_mat) # optic
			muzzle.position = Vector3(0, 0.02, -0.92)

		WeaponDB.WeaponId.SHOTGUN:
			_add_box(root, Vector3(0.12, 0.14, 0.48), Vector3(0, 0, -0.05), body_mat)
			_add_box(root, Vector3(0.10, 0.13, 0.38), Vector3(0, -0.05, 0.32), body_mat, Vector3(-10, 0, 0)) # wood stock
			_add_cyl(root, 0.042, 0.78, Vector3(0, 0.04, -0.58), dark_mat) # main barrel
			_add_cyl(root, 0.035, 0.65, Vector3(0, -0.03, -0.52), dark_mat) # tube
			_add_box(root, Vector3(0.13, 0.10, 0.24), Vector3(0, -0.05, -0.45), accent_mat) # pump
			muzzle.position = Vector3(0, 0.04, -1.0)

		WeaponDB.WeaponId.SMG:
			_add_box(root, Vector3(0.10, 0.14, 0.42), Vector3(0, 0, -0.10), body_mat)
			_add_box(root, Vector3(0.06, 0.30, 0.07), Vector3(0, -0.22, -0.16), dark_mat, Vector3(8, 0, 0)) # stick mag
			_add_cyl(root, 0.03, 0.28, Vector3(0, 0.02, -0.40), dark_mat) # suppressor/barrel
			_add_box(root, Vector3(0.11, 0.04, 0.26), Vector3(0, 0.08, -0.12), accent_mat) # rail stripe
			muzzle.position = Vector3(0, 0.02, -0.56)

		WeaponDB.WeaponId.ROCKET_LAUNCHER:
			_add_cyl(root, 0.13, 1.35, Vector3(0, 0.05, -0.15), body_mat) # launch tube
			_add_cyl(root, 0.16, 0.16, Vector3(0, 0.05, 0.55), dark_mat) # rear exhaust bell
			_add_cyl(root, 0.15, 0.16, Vector3(0, 0.05, -0.82), dark_mat) # front ring
			# Red rocket warhead peeking out front!
			var cone := MeshInstance3D.new()
			cone.mesh = _get_cyl(0.015, 0.11, 0.34, 16)
			cone.material_override = accent_mat
			cone.position = Vector3(0, 0.05, -0.96)
			cone.rotation_degrees = Vector3(-90, 0, 0)
			root.add_child(cone)
			_add_box(root, Vector3(0.08, 0.18, 0.08), Vector3(0, -0.12, -0.2), dark_mat) # grip
			muzzle.position = Vector3(0, 0.05, -1.16)

		WeaponDB.WeaponId.GRENADE_LAUNCHER:
			_add_box(root, Vector3(0.12, 0.15, 0.42), Vector3(0, 0.02, 0.05), body_mat)
			_add_cyl(root, 0.15, 0.26, Vector3(0, -0.02, -0.24), accent_mat) # revolving drum
			_add_cyl(root, 0.075, 0.52, Vector3(0, 0.03, -0.60), dark_mat) # thick 40mm barrel
			_add_box(root, Vector3(0.09, 0.12, 0.28), Vector3(0, -0.02, 0.34), dark_mat) # stock
			muzzle.position = Vector3(0, 0.03, -0.90)

		WeaponDB.WeaponId.MINIGUN:
			_add_box(root, Vector3(0.28, 0.26, 0.50), Vector3(0, -0.04, 0.05), body_mat) # motor housing
			_add_box(root, Vector3(0.22, 0.05, 0.36), Vector3(0, 0.14, 0.02), accent_mat) # top handle
			var spinner := Node3D.new()
			spinner.name = "Spinner"
			spinner.position = Vector3(0, -0.04, -0.55)
			root.add_child(spinner)
			for i in range(6):
				var ang := i * TAU / 6.0
				_add_cyl(spinner, 0.026, 0.92, Vector3(cos(ang) * 0.085, sin(ang) * 0.085, 0), dark_mat)
			_add_cyl(spinner, 0.125, 0.06, Vector3(0, 0, -0.22), accent_mat) # clamp ring
			_add_cyl(spinner, 0.125, 0.06, Vector3(0, 0, 0.22), dark_mat)
			muzzle.position = Vector3(0, -0.04, -1.06)

		WeaponDB.WeaponId.RAILGUN:
			_add_box(root, Vector3(0.14, 0.18, 0.65), Vector3(0, 0, -0.05), body_mat)
			_add_box(root, Vector3(0.05, 0.06, 0.88), Vector3(-0.065, 0.03, -0.68), body_mat) # left rail
			_add_box(root, Vector3(0.05, 0.06, 0.88), Vector3(0.065, 0.03, -0.68), body_mat) # right rail
			_add_box(root, Vector3(0.05, 0.035, 0.86), Vector3(0, 0.03, -0.66), accent_mat) # glowing plasma core
			_add_box(root, Vector3(0.09, 0.08, 0.30), Vector3(0, 0.14, -0.10), dark_mat) # scope
			muzzle.position = Vector3(0, 0.03, -1.16)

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
		_add_box(root, Vector3(0.38, 0.12, 0.58), Vector3(0, 0, 0), red)
		_add_box(root, Vector3(0.12, 0.34, 0.58), Vector3(0, 0, 0), red)
		return root
	else:
		# Ammo / Grenade crate
		var root := Node3D.new()
		var olive := _mat(Color(0.24, 0.34, 0.18), 0.3, 0.6)
		var yellow := _mat(Color(1.0, 0.8, 0.1), 0.2, 0.4, Color(1.0, 0.75, 0.1), 0.6)
		_add_box(root, Vector3(0.85, 0.52, 0.60), Vector3.ZERO, olive)
		_add_box(root, Vector3(0.88, 0.10, 0.63), Vector3(0, 0.06, 0), yellow)
		return root
