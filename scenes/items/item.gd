class_name Item extends CharacterBody3D

# MUST BE MADE BY A SPAWNER OR RPC TO BE SYNCED!!!

const GRAVITY = 30.0
const SPEED = 15.0
const JUMP_VELOCITY = 10.0

@export var sync_pos = Vector3(0,0,0)
@export var sync_rot = Vector3(0,0,0)

@export var base_damage: float = 1
@export var perfect_multiplier: float = 2.0
@export var bad_multiplier: float = 0.6
@export var skin: Color = Color(1, 1, 1)

@export var item_id = 0 :
	set(value):
		item_id = value
		name = str(value)
		
@export var taken = false

var og_pos = Vector3.ZERO

@export var item_name : String : 
	set(value):
		item_name = value
		$Label3D.text = "Press %s to pick up %s " % [Game.pickup_key, value]

func _ready():
	# Set process functions for current player.
	set_multiplayer_authority(1)
	set_physics_process(true)
	var is_local = is_multiplayer_authority()
	visible = false
	
	if not multiplayer.is_server():
		var material = $MeshInstance3D.get("surface_material_override/0").duplicate()
		material.albedo_color = skin
		$MeshInstance3D.set("surface_material_override/0", material)
		
	if is_local:
		item_id = Game.new_item_id()
		name = str(item_id)
	og_pos = global_position

func _physics_process(delta):
	if get_multiplayer_authority() == multiplayer.get_unique_id():
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		velocity.x = move_toward(velocity.x, 0, SPEED)
		velocity.z = move_toward(velocity.z, 0, SPEED)
		move_and_slide()
		sync_rot = rotation_degrees
		sync_pos = global_position
	else:
		global_position = global_position.lerp(sync_pos, .2)
		rotation_degrees.x = lerpf(rotation_degrees.x, sync_rot.x, .5)
		rotation_degrees.y = lerpf(rotation_degrees.y, sync_rot.y, .5)
		rotation_degrees.z = lerpf(rotation_degrees.z, sync_rot.z, .5)
		$Label3D.global_position = global_position + (Vector3.UP * 2)
		visible = not taken
		$CollisionShape3D.disabled = taken

func hide_label():
	$Label3D.visible = false
	
func show_label():
	$Label3D.visible = true

func reset():
	global_position = og_pos
	taken = false
