extends CharacterBody3D

const GRAVITY = 30.0
const SPEED = 15.0
const JUMP_VELOCITY = 10.0

@export var sync_pos = Vector3(0,0,0)
@export var sync_rot = Vector3(0,0,0)
@export var item_id = 0

@export var item_name : String : 
	set(value):
		item_name = value
		$Label3D.text = value

func _ready():
	# Set process functions for current player.
	set_multiplayer_authority(1)
	var is_local = is_multiplayer_authority()
	set_process_input(is_local)
	set_process(is_local)
	if is_local:
		item_id = Game.new_item_id()

func _physics_process(delta):
	if $Synchronizer.get_multiplayer_authority() == multiplayer.get_unique_id():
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
