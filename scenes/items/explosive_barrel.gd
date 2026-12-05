class_name ExplosiveBarrel
extends StaticBody3D

const MAX_HP: float = 35.0
const BLAST_RADIUS: float = 14.5
const BLAST_DAMAGE: float = 135.0
const BLAST_KNOCKBACK: float = 42.0
const RESPAWN_TIME: float = 24.0

var hp: float = MAX_HP
var exploded: bool = false
var _visual: Node3D = null
var _col: CollisionShape3D = null

static var _shared_shape: CylinderShape3D = null
static var _shared_red_mat: StandardMaterial3D = null
static var _shared_band_mat: StandardMaterial3D = null
static var _shared_body_mesh: CylinderMesh = null
static var _shared_band_mesh: CylinderMesh = null

static func _ensure_shared_resources() -> void:
	if _shared_shape == null:
		_shared_shape = CylinderShape3D.new()
		_shared_shape.radius = 0.62
		_shared_shape.height = 1.65
	if _shared_red_mat == null and DisplayServer.get_name() != "headless":
		_shared_red_mat = StandardMaterial3D.new()
		_shared_red_mat.albedo_color = Color(0.88, 0.12, 0.1)
		_shared_red_mat.metallic = 0.45
		_shared_red_mat.roughness = 0.35

		_shared_band_mat = StandardMaterial3D.new()
		_shared_band_mat.albedo_color = Color(1.0, 0.82, 0.08)
		_shared_band_mat.emission_enabled = true
		_shared_band_mat.emission = Color(1.0, 0.65, 0.05)
		_shared_band_mat.emission_energy_multiplier = 0.65

		_shared_body_mesh = CylinderMesh.new()
		_shared_body_mesh.top_radius = 0.58
		_shared_body_mesh.bottom_radius = 0.58
		_shared_body_mesh.height = 1.6
		_shared_body_mesh.radial_segments = 14

		_shared_band_mesh = CylinderMesh.new()
		_shared_band_mesh.top_radius = 0.61
		_shared_band_mesh.bottom_radius = 0.61
		_shared_band_mesh.height = 0.16
		_shared_band_mesh.radial_segments = 14

func _ready() -> void:
	_ensure_shared_resources()
	collision_layer = 9 # Layer 1 (solid) + Layer 4 (bit 8 = barrel/destructible)
	collision_mask = 0
	add_to_group("explosive_barrels")

	_col = CollisionShape3D.new()
	_col.shape = _shared_shape
	_col.position = Vector3(0, 0.825, 0)
	add_child(_col)

	_build_visual()

func _build_visual() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_visual = Node3D.new()
	add_child(_visual)

	var body := MeshInstance3D.new()
	body.mesh = _shared_body_mesh
	body.material_override = _shared_red_mat
	body.position = Vector3(0, 0.8, 0)
	_visual.add_child(body)

	for y in [0.45, 1.15]:
		var band := MeshInstance3D.new()
		band.mesh = _shared_band_mesh
		band.material_override = _shared_band_mat
		band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		band.position = Vector3(0, y, 0)
		_visual.add_child(band)

func take_damage(amount: float, from_id: int) -> void:
	if exploded:
		return
	hp -= amount
	ShooterVFX.spawn_impact_sparks(get_parent(), global_position + Vector3.UP * 0.9, Vector3.UP, Color(1.0, 0.6, 0.1), 5)
	if hp <= 0.0:
		_trigger_detonate(from_id)

func _trigger_detonate(from_id: int) -> void:
	if exploded:
		return
	exploded = true
	# Brief delay makes chain reactions cascade cinematically!
	get_tree().create_timer(0.11).timeout.connect(func():
		if not is_instance_valid(self):
			return
		var blast_pos := global_position + Vector3.UP * 0.85
		ShooterVFX.spawn_explosion(get_parent(), blast_pos, BLAST_RADIUS, Color(1.0, 0.32, 0.05))
		SoundFX.play_3d(get_parent(), "explosion", blast_pos, 3.0, 0.15, 240.0)
		if _visual:
			_visual.visible = false
		if _col:
			_col.set_deferred("disabled", true)
		if multiplayer.is_server() or Game.is_offline_solo:
			Game.apply_explosion_damage(blast_pos, BLAST_RADIUS, BLAST_DAMAGE, BLAST_KNOCKBACK, from_id, "Explosive Barrel")
		get_tree().create_timer(RESPAWN_TIME).timeout.connect(_respawn)
	)

func _respawn() -> void:
	if not is_instance_valid(self):
		return
	hp = MAX_HP
	exploded = false
	if _visual:
		_visual.visible = true
	if _col:
		_col.set_deferred("disabled", false)
