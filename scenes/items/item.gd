class_name Item
extends CharacterBody3D

const GRAVITY = 30.0
const RESPAWN_DELAY = 18.0

@export var sync_pos = Vector3.ZERO
@export var sync_rot = Vector3.ZERO

@export var pickup_type: String = "weapon" # "weapon", "health", "ammo"
@export var weapon_id: int = WeaponDB.WeaponId.ASSAULT_RIFLE
@export var skin: Color = Color(1, 1, 1)

# Legacy exported properties kept for map.tscn compatibility (ignored if set)
@export var base_damage: float = 1.0
@export var perfect_multiplier: float = 2.0
@export var bad_multiplier: float = 0.6

@export var item_id: int = 0:
	set(value):
		item_id = value
		name = str(value)

@export var taken: bool = false

var og_pos: Vector3 = Vector3.ZERO
var _respawn_timer: float = 0.0
var _visual_root: Node3D = null
var _bob_time: float = 0.0
var _settled: bool = false

@onready var _col_shape: CollisionShape3D = get_node_or_null("CollisionShape3D")
@onready var _label: Label3D = get_node_or_null("Label3D")

static var _shared_ring_mesh: TorusMesh = null
static var _ring_mat_cache: Dictionary = {}

static func _get_ring_mesh() -> TorusMesh:
	if _shared_ring_mesh == null:
		_shared_ring_mesh = TorusMesh.new()
		_shared_ring_mesh.inner_radius = 0.72
		_shared_ring_mesh.outer_radius = 0.92
	return _shared_ring_mesh

static func _get_ring_material(glow_col: Color) -> StandardMaterial3D:
	var key := glow_col.to_html(true)
	if _ring_mat_cache.has(key):
		return _ring_mat_cache[key]
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.albedo_color = glow_col
	_ring_mat_cache[key] = rmat
	return rmat

@export var item_name: String = "":
	set(value):
		item_name = value
		_update_label()

func _ready() -> void:
	set_multiplayer_authority(Server.PEER_ID)
	set_physics_process(true)
	add_to_group("items")
	_bob_time = randf_range(0.0, TAU)

	# Hide legacy guitar mesh if present and build procedural pickup mesh
	if has_node("MeshInstance3D"):
		$MeshInstance3D.visible = false

	# If placed in map.tscn as legacy "guitar", convert deterministically into diverse shooter weapons!
	if item_name == "guitar" or item_name == "":
		pickup_type = "weapon"
		var idx := maxi(item_id, 1)
		weapon_id = idx % WeaponDB.get_weapon_count()
		item_name = WeaponDB.get_weapon(weapon_id)["name"]

	_build_visual()
	_update_label()

	if is_multiplayer_authority():
		if item_id <= 0:
			item_id = Game.new_item_id()
			name = str(item_id)
	og_pos = global_position
	sync_pos = global_position

func _build_visual() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _visual_root and is_instance_valid(_visual_root):
		_visual_root.queue_free()
	_visual_root = Node3D.new()
	_visual_root.name = "PickupVisual"
	add_child(_visual_root)

	var model := WeaponModelBuilder.build_pickup_visual(pickup_type, weapon_id)
	model.position = Vector3(0, 0.75, 0)
	_visual_root.add_child(model)

	# Glowing halo ring beneath pickup so it stands out on terrain
	var ring := MeshInstance3D.new()
	ring.mesh = _get_ring_mesh()
	var glow_col: Color
	if pickup_type == "health":
		glow_col = Color(0.2, 1.0, 0.35, 0.75)
	elif pickup_type == "ammo":
		glow_col = Color(1.0, 0.85, 0.15, 0.75)
	else:
		glow_col = WeaponDB.get_weapon(weapon_id)["accent"]
		glow_col.a = 0.78
	ring.material_override = _get_ring_material(glow_col)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = Vector3(0, 0.18, 0)
	_visual_root.add_child(ring)

func _update_label() -> void:
	if not has_node("Label3D"):
		return
	var display_name := item_name
	if pickup_type == "weapon":
		display_name = WeaponDB.get_weapon(weapon_id)["name"]
	elif pickup_type == "health":
		display_name = "Medkit (+50 HP)"
	elif pickup_type == "ammo":
		display_name = "Ammo & Grenades Crate"
	$Label3D.text = "[%s] %s" % [Game.pickup_key, display_name]

func _physics_process(delta: float) -> void:
	visible = not taken
	if _col_shape != null and _col_shape.disabled != taken:
		_col_shape.disabled = taken

	if _visual_root != null and not taken:
		var cam := get_viewport().get_camera_3d()
		if cam == null or cam.global_position.distance_squared_to(global_position) <= 10000.0:
			_bob_time += delta
			_visual_root.rotation.y += delta * 1.4
			_visual_root.position.y = sin(_bob_time * 2.6) * 0.18

	if is_multiplayer_authority():
		if taken and Game.active_game_type == Game.GAME_TYPES.DEATH_MATCH:
			_respawn_timer += delta
			if _respawn_timer >= RESPAWN_DELAY:
				_respawn_timer = 0.0
				taken = false
		if not taken and not _settled:
			if not is_on_floor():
				velocity.y -= GRAVITY * delta
				move_and_slide()
				sync_pos = global_position
				sync_rot = rotation_degrees
			else:
				velocity.y = 0.0
				_settled = true
				sync_pos = global_position
	else:
		if global_position.distance_squared_to(sync_pos) > 0.0004:
			global_position = global_position.lerp(sync_pos, 0.25)
			rotation_degrees = rotation_degrees.lerp(sync_rot, 0.4)

	if _label != null and _label.visible:
		_label.global_position = global_position + Vector3.UP * 2.1

func mark_taken() -> void:
	taken = true
	_respawn_timer = 0.0

func hide_label() -> void:
	if has_node("Label3D"):
		$Label3D.visible = false

func show_label() -> void:
	if has_node("Label3D") and not taken:
		$Label3D.visible = true

func reset() -> void:
	global_position = og_pos
	sync_pos = og_pos
	taken = false
	_settled = false
	_respawn_timer = 0.0
