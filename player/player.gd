extends CharacterBody3D
class_name Player

const GRAVITY = 30.0
const SPEED = 15.0
const JUMP_VELOCITY = 15.0
const SPAWN_HEIGHT: float = 300

@export var score: int = 0

@export var sync_pos = Vector3(0,0,0)
@export var sync_rot = Vector3(0,0,0)
@export var health: float = 100

@export var spawning: bool = false

@export var peer_name : String : 
	set(value):
		peer_name = value
		$Label3D.text = value
		
@export var peer_id : int : 
	set(value):
		peer_id = value
		name = str(peer_id)
		set_multiplayer_authority(peer_id)

var last_hit: int = 0

@onready var pickup_timer: int = 0

func _ready():
	# Set process functions for current player.
	var is_local = is_multiplayer_authority()
	#set_physics_process(!is_local)
	#Input.mouse_mode = Input.MOUSE_MODE_CAPTURED #for release yes
	spawning = true
	$Label3D.visible = not is_local
	global_position.y = SPAWN_HEIGHT
	if is_local:
		var pc = preload("res://player/player_controller.tscn").instantiate()
		add_child(pc)

func _physics_process(delta):
	$HalfRest.visible = spawning
	if $Synchronizer.get_multiplayer_authority() == multiplayer.get_unique_id():
		if is_on_floor():
			spawning = false
		else:
			if spawning:
				velocity.y -= GRAVITY / 4 * delta
			else:
				velocity.y -= GRAVITY * delta
		
		if Input.is_action_just_pressed("move_jump") and is_on_floor():
			velocity.y += JUMP_VELOCITY

		var input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
		var direction = (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
		
		if direction:
			if spawning:
				direction *= 4
			velocity.x = direction.x * SPEED
			velocity.z = direction.z * SPEED
		else:
			velocity.x = move_toward(velocity.x, 0, SPEED)
			velocity.z = move_toward(velocity.z, 0, SPEED)
		sync_rot = rotation_degrees
		sync_pos = global_position
		move_and_slide()
	else:
		global_position = global_position.lerp(sync_pos, .2)
		rotation_degrees.x = lerpf(rotation_degrees.x, sync_rot.x, .5)
		rotation_degrees.y = lerpf(rotation_degrees.y, sync_rot.y, .5)
		rotation_degrees.z = lerpf(rotation_degrees.z, sync_rot.z, .5)
		
func hurt(damage: float):
	Game.hurt_player.rpc(peer_id, damage)
