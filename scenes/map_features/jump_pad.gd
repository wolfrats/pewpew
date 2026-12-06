class_name JumpPad
extends Node3D

@export var launch_velocity: Vector3 = Vector3(0.0, 28.0, 0.0)
@export var pad_radius: float = 2.2
@export var accent_color: Color = Color(0.12, 0.88, 1.0)
@export var cooldown_per_body: float = 0.45

var _cooldowns: Dictionary = {}
var _pulse_time: float = 0.0
var _rings: Array[MeshInstance3D] = []
var _arrow: MeshInstance3D = null

static var _base_mesh: CylinderMesh = null
static var _ring_mesh: TorusMesh = null
static var _chevron_mesh: PrismMesh = null
static var _base_mat: StandardMaterial3D = null
static var _ring_mats: Dictionary = {}

static func _ensure_shared() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _base_mesh == null:
		_base_mesh = CylinderMesh.new()
		_base_mesh.top_radius = 1.0
		_base_mesh.bottom_radius = 1.18
		_base_mesh.height = 0.34
		_base_mesh.radial_segments = 16

		_ring_mesh = TorusMesh.new()
		_ring_mesh.inner_radius = 0.72
		_ring_mesh.outer_radius = 0.94
		_ring_mesh.rings = 16
		_ring_mesh.ring_segments = 8

		_chevron_mesh = PrismMesh.new()
		_chevron_mesh.size = Vector3(0.85, 0.75, 0.24)

		_base_mat = StandardMaterial3D.new()
		_base_mat.albedo_color = Color(0.14, 0.17, 0.22)
		_base_mat.metallic = 0.65
		_base_mat.roughness = 0.32

static func _get_glow_mat(col: Color) -> StandardMaterial3D:
	var key := col.to_html(true)
	if _ring_mats.has(key):
		return _ring_mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 2.2
	m.roughness = 0.2
	_ring_mats[key] = m
	return m

func _ready() -> void:
	_ensure_shared()
	_pulse_time = randf_range(0.0, TAU)

	# Trigger area detects Players (layer 2) and Vehicles (layer 5 / bit 16)
	var area := Area3D.new()
	area.name = "TriggerArea"
	area.collision_layer = 0
	area.collision_mask = 2 | 16
	area.monitoring = true
	area.monitorable = false
	var shape := CylinderShape3D.new()
	shape.radius = pad_radius
	shape.height = 1.6
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(0.0, 0.85, 0.0)
	area.add_child(col)
	add_child(area)
	area.body_entered.connect(_on_body_entered)

	# Solid thin base so players can stand on the rim cleanly
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var bshape := CylinderShape3D.new()
	bshape.radius = pad_radius * 1.05
	bshape.height = 0.34
	var bcol := CollisionShape3D.new()
	bcol.shape = bshape
	bcol.position = Vector3(0.0, 0.17, 0.0)
	body.add_child(bcol)
	add_child(body)

	_build_visual()

func _build_visual() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var base := MeshInstance3D.new()
	base.mesh = _base_mesh
	base.material_override = _base_mat
	base.scale = Vector3(pad_radius, 1.0, pad_radius)
	base.position = Vector3(0.0, 0.17, 0.0)
	add_child(base)

	var glow_mat := _get_glow_mat(accent_color)
	for i in range(2):
		var ring := MeshInstance3D.new()
		ring.mesh = _ring_mesh
		ring.material_override = glow_mat
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var sc := pad_radius * (0.95 - i * 0.28)
		ring.scale = Vector3(sc, 0.7, sc)
		ring.position = Vector3(0.0, 0.36 + i * 0.35, 0.0)
		add_child(ring)
		_rings.append(ring)

	# Floating directional arrow showing launch trajectory
	_arrow = MeshInstance3D.new()
	_arrow.mesh = _chevron_mesh
	_arrow.material_override = glow_mat
	_arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arrow.position = Vector3(0.0, 1.15, 0.0)
	var horiz := Vector3(launch_velocity.x, 0.0, launch_velocity.z)
	if horiz.length() > 1.0:
		var yaw := atan2(horiz.x, horiz.z)
		_arrow.rotation = Vector3(deg_to_rad(28.0), yaw, 0.0)
	add_child(_arrow)

func _physics_process(delta: float) -> void:
	if not _cooldowns.is_empty():
		var expired: Array = []
		for k in _cooldowns.keys():
			_cooldowns[k] = float(_cooldowns[k]) - delta
			if _cooldowns[k] <= 0.0:
				expired.append(k)
		for k in expired:
			_cooldowns.erase(k)

	if DisplayServer.get_name() == "headless":
		return
	var cam := get_viewport().get_camera_3d()
	if cam != null and cam.global_position.distance_squared_to(global_position) > 22500.0:
		return
	_pulse_time += delta * 3.4
	for i in range(_rings.size()):
		var phase := fmod(_pulse_time + float(i) * 1.5, 3.0) / 3.0
		_rings[i].position.y = 0.34 + phase * 1.35
		var s := pad_radius * lerpf(0.92, 0.45, phase)
		_rings[i].scale = Vector3(s, 0.65, s)
	if _arrow != null:
		_arrow.position.y = 1.25 + sin(_pulse_time * 1.3) * 0.25

func _on_body_entered(body: Node) -> void:
	if body is Vehicle:
		var v: Vehicle = body
		if v.destroyed:
			return
		var vid := v.get_instance_id()
		if _cooldowns.has(vid):
			return
		_cooldowns[vid] = cooldown_per_body
		if v.can_local_simulate():
			v.launch(launch_velocity)
		if DisplayServer.get_name() != "headless":
			SoundFX.play_3d(get_parent(), "jump_pad", global_position + Vector3.UP * 0.5, -1.0, 0.06, 110.0)
			ShooterVFX.spawn_impact_sparks(get_parent(), global_position + Vector3.UP * 0.5, Vector3.UP, accent_color, 10)
		return

	if not (body is Player):
		return
	var p: Player = body
	if p.dead:
		return
	var id := p.get_instance_id()
	if _cooldowns.has(id):
		return
	_cooldowns[id] = cooldown_per_body

	# Apply launch only for locally simulated bodies (human owner or server/solo bots)
	if p.can_local_simulate():
		p.launch(launch_velocity)

	if DisplayServer.get_name() != "headless":
		SoundFX.play_3d(get_parent(), "jump_pad", global_position + Vector3.UP * 0.5, -1.5, 0.06, 95.0)
		ShooterVFX.spawn_impact_sparks(get_parent(), global_position + Vector3.UP * 0.5, Vector3.UP, accent_color, 8)
