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
@export var dead: bool = false
@export var held_item: int = 0
@export var held_color: Color = Color.FOREST_GREEN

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
var init_pos: Vector3 = Vector3.ZERO
var guitar_material = null

@onready var pickup_timer: int = 0

func _ready():
	# Set process functions for current player.
	var is_local = is_multiplayer_authority()
	#set_physics_process(!is_local)
	spawning = true
	$Label3D.visible = not is_local
	global_position.y = SPAWN_HEIGHT
	init_pos = global_position
	
	if not multiplayer.is_server():
		guitar_material = $Guitar.get("surface_material_override/0").duplicate()
		$Guitar.set("surface_material_override/0", guitar_material)
	
	if is_local:
		var pc = preload("res://player/player_controller.tscn").instantiate()
		add_child(pc)

func _physics_process(delta):
	$HalfRest.visible = spawning
	
	$Guitar.visible = held_item > 0
	if held_item > 0 and not multiplayer.is_server():
		guitar_material.albedo_color = held_color
	
	collision_mask = 1 if spawning else 3
	
	if dead:
		scale *= 0.99
		if scale.x < 0.1:
			scale = 0.1 * Vector3.ONE
	else:
		scale = Vector3.ONE
		
	if $Synchronizer.get_multiplayer_authority() == multiplayer.get_unique_id() and not multiplayer.is_server():
		var input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
		var do_jump = Input.is_action_just_pressed("move_jump")
		handle_movement(delta, do_jump, input_dir)
	else:
		global_position = global_position.lerp(sync_pos, .2)
		rotation_degrees.x = lerpf(rotation_degrees.x, sync_rot.x, .5)
		rotation_degrees.y = lerpf(rotation_degrees.y, sync_rot.y, .5)
		rotation_degrees.z = lerpf(rotation_degrees.z, sync_rot.z, .5)
		
func hurt(damage: float, from: int = 1):
	if from == 1:
		from = multiplayer.get_unique_id()
	Game.hurt_player.rpc(peer_id, damage, from)
	
	
func handle_movement(delta: float, do_jump: bool, input_dir: Vector2):
	if is_on_floor():
		spawning = false
	else:
		if spawning:
			velocity.y -= GRAVITY / 4 * delta
		else:
			velocity.y -= GRAVITY * delta
	
	if do_jump and is_on_floor() and not dead:
		velocity.y += JUMP_VELOCITY

	var direction = (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	
	if direction and not dead:
		if spawning:
			direction *= 4
		velocity.x = direction.x * SPEED
		velocity.z = direction.z * SPEED
	else:
		velocity.x = move_toward(velocity.x, 0, SPEED)
		velocity.z = move_toward(velocity.z, 0, SPEED)
		
	if health < 0:
		if not dead:
			Game.die.rpc(peer_id, last_hit)
			dead = true
			
	if dead and Game.active_game_type == Game.GAME_TYPES.DEATH_MATCH and scale.x < 0.2:
		global_position = init_pos
		global_position.x += randf_range(-400, 400)
		global_position.z += randf_range(-400, 400)
		dead = false
		spawning = true
		held_item = 0
		
	move_and_slide()
	sync_rot = rotation_degrees
	sync_pos = global_position
