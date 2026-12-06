class_name VehicleModelBuilder
extends RefCounted

static var _mat_cache: Dictionary = {}
static var _box_cache: Dictionary = {}
static var _cyl_cache: Dictionary = {}
static var _sph_cache: Dictionary = {}

static func _mat(col: Color, metallic: float = 0.38, roughness: float = 0.42, emission: Color = Color.BLACK, emission_energy: float = 0.0, alpha: float = 1.0) -> StandardMaterial3D:
	var key := "%s|%.3f|%.3f|%s|%.3f|%.2f" % [col.to_html(true), metallic, roughness, emission.to_html(true), emission_energy, alpha]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	m.metallic = metallic
	m.roughness = roughness
	if alpha < 0.99:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emission_energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = emission_energy
	_mat_cache[key] = m
	return m

static func _get_box(size: Vector3) -> BoxMesh:
	if _box_cache.has(size):
		return _box_cache[size]
	var b := BoxMesh.new()
	b.size = size
	_box_cache[size] = b
	return b

static func _get_cyl(top_r: float, bot_r: float, h: float, segs: int = 12) -> CylinderMesh:
	var key := "%.3f|%.3f|%.3f|%d" % [top_r, bot_r, h, segs]
	if _cyl_cache.has(key):
		return _cyl_cache[key]
	var c := CylinderMesh.new()
	c.top_radius = top_r
	c.bottom_radius = bot_r
	c.height = h
	c.radial_segments = segs
	_cyl_cache[key] = c
	return c

static func _get_sph(r: float, segs: int = 12, rings: int = 6) -> SphereMesh:
	var key := "%.3f|%d|%d" % [r, segs, rings]
	if _sph_cache.has(key):
		return _sph_cache[key]
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = segs
	s.rings = rings
	_sph_cache[key] = s
	return s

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

static func _add_cyl(parent: Node3D, top_r: float, bot_r: float, height: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, segs: int = 12, cast_shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _get_cyl(top_r, bot_r, height, segs)
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	if not cast_shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func _add_boost_flame(parent: Node3D, pos: Vector3, accent: Color, scale_vec: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var flame_mat := _mat(accent, 0.0, 0.2, accent, 3.0, 0.88)
	var mi := _add_cyl(parent, 0.02, 0.24, 1.3, pos, flame_mat, Vector3(-90.0, 0.0, 0.0), 8, false)
	mi.scale = scale_vec
	mi.visible = false
	return mi

static func build_vehicle_model(vehicle_type: int) -> Dictionary:
	var spec := VehicleDB.get_spec(vehicle_type)
	var root := Node3D.new()
	root.name = "VehicleVisual"

	var body_mat := _mat(spec["color"], 0.48, 0.36)
	var dark_mat := _mat(spec["secondary_color"], 0.58, 0.38)
	var metal_mat := _mat(Color(0.32, 0.36, 0.42), 0.72, 0.30)
	var tire_mat := _mat(Color(0.08, 0.09, 0.11), 0.12, 0.85)
	var glass_mat := _mat(Color(0.10, 0.22, 0.34), 0.85, 0.10, Color(0.12, 0.55, 0.85), 0.45, 0.86)
	var accent_mat := _mat(spec["accent"], 0.25, 0.22, spec["accent"], 2.2)
	var headlight_mat := _mat(Color(1.0, 0.96, 0.82), 0.1, 0.15, Color(1.0, 0.94, 0.76), 2.5)
	var taillight_mat := _mat(Color(1.0, 0.14, 0.12), 0.1, 0.2, Color(1.0, 0.14, 0.12), 2.0)

	var turret_yaw := Node3D.new()
	turret_yaw.name = "TurretYaw"
	root.add_child(turret_yaw)

	var turret_pitch := Node3D.new()
	turret_pitch.name = "TurretPitch"
	turret_yaw.add_child(turret_pitch)

	var muzzle_primary := Marker3D.new()
	muzzle_primary.name = "MuzzlePrimary"
	turret_pitch.add_child(muzzle_primary)

	var muzzle_secondary := Marker3D.new()
	muzzle_secondary.name = "MuzzleSecondary"
	turret_pitch.add_child(muzzle_secondary)

	var wheels: Array[Node3D] = []
	var steer_pivots: Array[Node3D] = []
	var rotors: Array[Node3D] = []
	var boost_flames: Array[MeshInstance3D] = []

	match vehicle_type:
		VehicleDB.VehicleType.BUGGY:
			# Chassis & sloped armor hood
			_add_box(root, Vector3(1.85, 0.52, 3.85), Vector3(0.0, 0.68, 0.0), body_mat)
			_add_box(root, Vector3(1.65, 0.34, 1.35), Vector3(0.0, 0.96, -1.25), body_mat, Vector3(12.0, 0.0, 0.0))
			_add_box(root, Vector3(1.98, 0.26, 0.36), Vector3(0.0, 0.62, -2.02), dark_mat) # Bullbar bumper
			_add_box(root, Vector3(1.82, 0.26, 0.30), Vector3(0.0, 0.62, 2.00), dark_mat) # Rear bumper
			# Side skirts & glowing stripe
			for sx in [-0.98, 0.98]:
				_add_box(root, Vector3(0.14, 0.28, 2.15), Vector3(sx, 0.68, 0.05), dark_mat)
				_add_box(root, Vector3(0.06, 0.10, 2.05), Vector3(sx * 1.05, 0.78, 0.05), accent_mat, Vector3.ZERO, false)
			# Cabin interior & bucket seat
			_add_box(root, Vector3(1.45, 0.16, 1.35), Vector3(0.0, 0.85, 0.22), dark_mat)
			_add_box(root, Vector3(0.75, 0.72, 0.16), Vector3(0.0, 1.24, 0.68), dark_mat, Vector3(-12.0, 0.0, 0.0))
			# Roll cage pillars & roof frame
			for sx in [-0.76, 0.76]:
				_add_cyl(root, 0.055, 0.055, 1.05, Vector3(sx, 1.40, -0.58), metal_mat, Vector3(-24.0, 0.0, 0.0), 8)
				_add_cyl(root, 0.055, 0.055, 0.98, Vector3(sx, 1.42, 0.92), metal_mat, Vector3(18.0, 0.0, 0.0), 8)
				_add_cyl(root, 0.055, 0.055, 1.28, Vector3(sx, 1.85, 0.16), metal_mat, Vector3(90.0, 0.0, 0.0), 8)
			_add_box(root, Vector3(1.52, 0.10, 1.18), Vector3(0.0, 1.88, 0.18), dark_mat) # Roof plate
			# Rear engine block & dual turbo exhausts
			_add_box(root, Vector3(1.30, 0.54, 0.92), Vector3(0.0, 1.15, 1.42), metal_mat)
			for sx in [-0.46, 0.46]:
				_add_cyl(root, 0.11, 0.13, 0.62, Vector3(sx, 1.12, 1.92), dark_mat, Vector3(90.0, 0.0, 0.0), 10)
				boost_flames.append(_add_boost_flame(root, Vector3(sx, 1.12, 2.75), spec["accent"], Vector3(0.9, 1.0, 0.9)))
			# Headlights & taillights
			for sx in [-0.62, 0.62]:
				_add_box(root, Vector3(0.32, 0.16, 0.08), Vector3(sx, 0.88, -1.96), headlight_mat, Vector3.ZERO, false)
				_add_box(root, Vector3(0.34, 0.14, 0.08), Vector3(sx, 0.88, 1.96), taillight_mat, Vector3.ZERO, false)
			# 4 Chunky Off-Road Wheels
			var wheel_offsets := [
				{"pos": Vector3(-1.18, 0.54, -1.35), "front": true},
				{"pos": Vector3(1.18, 0.54, -1.35), "front": true},
				{"pos": Vector3(-1.22, 0.58, 1.32), "front": false},
				{"pos": Vector3(1.22, 0.58, 1.32), "front": false},
			]
			for wo in wheel_offsets:
				var pivot := Node3D.new()
				pivot.position = wo["pos"]
				root.add_child(pivot)
				if wo["front"]:
					steer_pivots.append(pivot)
				var wheel := Node3D.new()
				pivot.add_child(wheel)
				var wr := 0.52 if wo["front"] else 0.58
				_add_cyl(wheel, wr, wr, 0.44, Vector3.ZERO, tire_mat, Vector3(0.0, 0.0, 90.0), 14)
				_add_cyl(wheel, wr * 0.55, wr * 0.55, 0.46, Vector3.ZERO, metal_mat, Vector3(0.0, 0.0, 90.0), 10, false)
				_add_box(wheel, Vector3(0.48, wr * 0.9, 0.12), Vector3.ZERO, accent_mat, Vector3.ZERO, false)
				wheels.append(wheel)
			# Roof Twin Autocannon Turret
			turret_yaw.position = Vector3(0.0, 1.96, 0.18)
			_add_cyl(turret_yaw, 0.36, 0.42, 0.24, Vector3(0.0, 0.10, 0.0), metal_mat, Vector3.ZERO, 12)
			turret_pitch.position = Vector3(0.0, 0.28, 0.0)
			_add_box(turret_pitch, Vector3(0.56, 0.26, 0.58), Vector3(0.0, 0.0, -0.05), dark_mat)
			_add_cyl(turret_pitch, 0.055, 0.065, 1.25, Vector3(-0.18, 0.02, -0.78), metal_mat, Vector3(90.0, 0.0, 0.0), 8)
			_add_cyl(turret_pitch, 0.055, 0.065, 1.25, Vector3(0.18, 0.02, -0.78), metal_mat, Vector3(90.0, 0.0, 0.0), 8)
			_add_box(turret_pitch, Vector3(0.46, 0.08, 0.18), Vector3(0.0, 0.14, -0.25), accent_mat, Vector3.ZERO, false)
			muzzle_primary.position = Vector3(-0.18, 0.02, -1.46)
			muzzle_secondary.position = Vector3(0.18, 0.02, -1.46)

		VehicleDB.VehicleType.HOVERBIKE:
			# Sleek cyberpunk twin-fork fuselage
			_add_box(root, Vector3(0.76, 0.46, 2.25), Vector3(0.0, 0.62, 0.15), body_mat)
			# Twin forward interceptor forks
			for sx in [-0.38, 0.38]:
				_add_box(root, Vector3(0.24, 0.28, 1.65), Vector3(sx, 0.58, -1.05), body_mat, Vector3(4.0, 0.0, 0.0))
				_add_box(root, Vector3(0.08, 0.10, 1.50), Vector3(sx * 1.25, 0.62, -1.05), accent_mat, Vector3.ZERO, false)
			# Forward energy core between forks
			_add_box(root, Vector3(0.44, 0.12, 0.95), Vector3(0.0, 0.55, -1.10), accent_mat, Vector3.ZERO, false)
			# Windshield cowling & handlebars
			_add_box(root, Vector3(0.68, 0.36, 0.72), Vector3(0.0, 0.96, -0.45), glass_mat, Vector3(28.0, 0.0, 0.0))
			_add_cyl(root, 0.04, 0.04, 1.05, Vector3(0.0, 1.04, -0.15), metal_mat, Vector3(0.0, 0.0, 90.0), 8)
			# Saddle & tail fin
			_add_box(root, Vector3(0.56, 0.22, 0.92), Vector3(0.0, 0.88, 0.42), dark_mat)
			_add_box(root, Vector3(0.14, 0.46, 0.88), Vector3(0.0, 1.02, 1.20), body_mat, Vector3(-22.0, 0.0, 0.0))
			# Side intake pods
			for sx in [-0.58, 0.58]:
				_add_box(root, Vector3(0.32, 0.36, 1.35), Vector3(sx, 0.64, 0.55), dark_mat)
				_add_box(root, Vector3(0.28, 0.12, 0.08), Vector3(sx, 0.68, -0.14), headlight_mat, Vector3.ZERO, false)
			# Underneath glowing hover-repulsor pads
			for z_pad in [-0.95, 0.85]:
				_add_cyl(root, 0.46, 0.36, 0.14, Vector3(0.0, 0.28, z_pad), accent_mat, Vector3.ZERO, 12, false)
			# Rear jet thruster + boost flame
			_add_cyl(root, 0.26, 0.32, 0.55, Vector3(0.0, 0.68, 1.48), metal_mat, Vector3(90.0, 0.0, 0.0), 12)
			boost_flames.append(_add_boost_flame(root, Vector3(0.0, 0.68, 2.45), spec["accent"], Vector3(1.25, 1.5, 1.25)))
			# Twin forward plasma blasters
			turret_yaw.position = Vector3(0.0, 0.62, -1.2)
			turret_pitch.position = Vector3.ZERO
			for sx in [-0.52, 0.52]:
				_add_cyl(turret_pitch, 0.06, 0.08, 0.75, Vector3(sx, 0.0, -0.35), dark_mat, Vector3(90.0, 0.0, 0.0), 8)
				_add_cyl(turret_pitch, 0.075, 0.075, 0.16, Vector3(sx, 0.0, -0.68), accent_mat, Vector3(90.0, 0.0, 0.0), 8, false)
			muzzle_primary.position = Vector3(-0.52, 0.0, -0.82)
			muzzle_secondary.position = Vector3(0.52, 0.0, -0.82)

		VehicleDB.VehicleType.TANK:
			# Heavy sloped armored hull
			_add_box(root, Vector3(2.75, 1.05, 4.75), Vector3(0.0, 0.92, 0.0), body_mat)
			_add_box(root, Vector3(2.65, 0.62, 1.10), Vector3(0.0, 0.96, -2.25), body_mat, Vector3(28.0, 0.0, 0.0)) # Glacis plate
			_add_box(root, Vector3(2.55, 0.38, 1.35), Vector3(0.0, 1.48, 1.45), dark_mat) # Rear engine deck
			# Armored Track Sponsons & Road Wheels
			for sx in [-1.52, 1.52]:
				_add_box(root, Vector3(0.66, 0.92, 5.15), Vector3(sx, 0.56, 0.0), dark_mat)
				_add_box(root, Vector3(0.72, 0.24, 5.25), Vector3(sx, 1.04, 0.0), body_mat) # Fender skirt
				_add_box(root, Vector3(0.08, 0.12, 4.40), Vector3(sx + signf(sx) * 0.35, 1.06, 0.0), accent_mat, Vector3.ZERO, false)
				for rz in [-1.9, -0.95, 0.0, 0.95, 1.9]:
					var wheel := Node3D.new()
					wheel.position = Vector3(sx, 0.42, rz)
					root.add_child(wheel)
					_add_cyl(wheel, 0.40, 0.40, 0.56, Vector3.ZERO, tire_mat, Vector3(0.0, 0.0, 90.0), 10, false)
					_add_box(wheel, Vector3(0.58, 0.42, 0.10), Vector3.ZERO, metal_mat, Vector3.ZERO, false)
					wheels.append(wheel)
			# Headlights & exhaust flames
			for sx in [-0.95, 0.95]:
				_add_box(root, Vector3(0.38, 0.20, 0.10), Vector3(sx, 1.18, -2.42), headlight_mat, Vector3.ZERO, false)
				_add_cyl(root, 0.14, 0.16, 0.45, Vector3(sx, 1.24, 2.48), metal_mat, Vector3(90.0, 0.0, 0.0), 8)
				boost_flames.append(_add_boost_flame(root, Vector3(sx, 1.24, 3.25), spec["accent"], Vector3(1.1, 1.1, 1.1)))
			# 360-degree Heavy Armored Turret
			turret_yaw.position = Vector3(0.0, 1.52, -0.15)
			_add_box(turret_yaw, Vector3(2.25, 0.84, 2.55), Vector3(0.0, 0.42, 0.08), body_mat)
			_add_box(turret_yaw, Vector3(1.85, 0.58, 0.72), Vector3(0.0, 0.40, -1.25), body_mat, Vector3(20.0, 0.0, 0.0))
			_add_cyl(turret_yaw, 0.48, 0.52, 0.28, Vector3(0.45, 0.92, 0.35), dark_mat, Vector3.ZERO, 12) # Commander cupola
			_add_box(turret_yaw, Vector3(2.30, 0.12, 1.40), Vector3(0.0, 0.62, 0.20), accent_mat, Vector3.ZERO, false)
			# Main 120mm Cannon + Coaxial MG
			turret_pitch.position = Vector3(0.0, 0.44, -1.15)
			_add_box(turret_pitch, Vector3(0.95, 0.46, 0.55), Vector3(0.0, 0.0, -0.10), dark_mat) # Mantlet
			_add_cyl(turret_pitch, 0.14, 0.18, 3.55, Vector3(0.0, 0.02, -1.95), metal_mat, Vector3(90.0, 0.0, 0.0), 12)
			_add_cyl(turret_pitch, 0.22, 0.22, 0.55, Vector3(0.0, 0.02, -1.35), dark_mat, Vector3(90.0, 0.0, 0.0), 10) # Bore evacuator
			_add_box(turret_pitch, Vector3(0.36, 0.32, 0.48), Vector3(0.0, 0.02, -3.72), dark_mat) # Muzzle brake
			_add_cyl(turret_pitch, 0.055, 0.06, 1.65, Vector3(0.38, -0.04, -1.05), dark_mat, Vector3(90.0, 0.0, 0.0), 8) # Coaxial MG
			muzzle_primary.position = Vector3(0.0, 0.02, -4.05)
			muzzle_secondary.position = Vector3(0.38, -0.04, -1.95)

		VehicleDB.VehicleType.VTOL:
			# Gunship fuselage + glowing canopy
			_add_box(root, Vector3(1.75, 1.05, 4.15), Vector3(0.0, 1.05, 0.0), body_mat)
			_add_box(root, Vector3(1.38, 0.68, 1.55), Vector3(0.0, 1.24, -1.75), glass_mat, Vector3(18.0, 0.0, 0.0))
			_add_box(root, Vector3(1.35, 0.26, 2.25), Vector3(0.0, 0.46, 0.15), dark_mat) # Landing skids hull
			for sx in [-0.95, 0.95]:
				_add_box(root, Vector3(0.16, 0.14, 3.10), Vector3(sx, 0.14, 0.05), metal_mat)
				_add_cyl(root, 0.06, 0.06, 0.45, Vector3(sx * 0.85, 0.36, -0.85), metal_mat, Vector3(0.0, 0.0, -18.0 if sx > 0 else 18.0), 6)
				_add_cyl(root, 0.06, 0.06, 0.45, Vector3(sx * 0.85, 0.36, 0.95), metal_mat, Vector3(0.0, 0.0, -18.0 if sx > 0 else 18.0), 6)
			# Swept Wings & Ducted Tilt-Rotor Nacelles
			_add_box(root, Vector3(4.95, 0.24, 1.45), Vector3(0.0, 1.32, 0.10), body_mat)
			_add_box(root, Vector3(4.80, 0.08, 0.22), Vector3(0.0, 1.46, 0.10), accent_mat, Vector3.ZERO, false)
			for sx in [-2.35, 2.35]:
				# Nacelle ring housing
				_add_cyl(root, 0.82, 0.86, 0.56, Vector3(sx, 1.24, 0.08), dark_mat, Vector3.ZERO, 14)
				_add_cyl(root, 0.68, 0.68, 0.14, Vector3(sx, 0.94, 0.08), accent_mat, Vector3.ZERO, 12, false) # Downward thruster glow
				var rotor := Node3D.new()
				rotor.position = Vector3(sx, 1.32, 0.08)
				root.add_child(rotor)
				_add_box(rotor, Vector3(1.38, 0.05, 0.16), Vector3.ZERO, metal_mat, Vector3.ZERO, false)
				_add_box(rotor, Vector3(0.16, 0.05, 1.38), Vector3.ZERO, metal_mat, Vector3.ZERO, false)
				rotors.append(rotor)
			# Tail boom & twin angled V-tail fins
			_add_box(root, Vector3(0.82, 0.62, 1.65), Vector3(0.0, 1.18, 2.55), dark_mat)
			for sx in [-0.52, 0.52]:
				_add_box(root, Vector3(0.14, 0.95, 1.05), Vector3(sx, 1.68, 2.95), body_mat, Vector3(-16.0, 0.0, -24.0 if sx > 0 else 24.0))
				_add_cyl(root, 0.22, 0.28, 0.55, Vector3(sx * 0.9, 1.08, 2.35), metal_mat, Vector3(90.0, 0.0, 0.0), 10)
				boost_flames.append(_add_boost_flame(root, Vector3(sx * 0.9, 1.08, 3.25), spec["accent"], Vector3(1.2, 1.4, 1.2)))
			# Twin under-wing rocket pods + chin autocannon
			turret_yaw.position = Vector3(0.0, 0.72, -1.65)
			turret_pitch.position = Vector3.ZERO
			_add_cyl(turret_pitch, 0.08, 0.10, 1.15, Vector3(0.0, -0.05, -0.58), metal_mat, Vector3(90.0, 0.0, 0.0), 8)
			for sx in [-1.45, 1.45]:
				_add_box(turret_pitch, Vector3(0.46, 0.42, 0.96), Vector3(sx, 0.36, 1.15), dark_mat)
				_add_box(turret_pitch, Vector3(0.38, 0.34, 0.08), Vector3(sx, 0.36, 0.65), accent_mat, Vector3.ZERO, false)
			muzzle_primary.position = Vector3(-1.45, 0.36, 0.45)
			muzzle_secondary.position = Vector3(0.0, -0.05, -1.25)

	return {
		"root": root,
		"turret_yaw": turret_yaw,
		"turret_pitch": turret_pitch,
		"muzzle_primary": muzzle_primary,
		"muzzle_secondary": muzzle_secondary,
		"wheels": wheels,
		"steer_pivots": steer_pivots,
		"rotors": rotors,
		"boost_flames": boost_flames,
	}
