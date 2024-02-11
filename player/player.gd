extends CharacterBody3D

const GRAVITY = 30.0
const SPEED = 15.0
const JUMP_VELOCITY = 15.0

@export var sync_pos = Vector3(0,0,0)
@export var sync_rot = Vector3(0,0,0)

@export var look_up_max := deg_to_rad(-60)
@export var look_down_max := deg_to_rad(60)

@export var peer_name : String : 
	set(value):
		peer_name = value
		$Label3D.text = value

# Peer id.
@export var peer_id : int : 
	set(value):
		peer_id = value
		name = str(peer_id)
		set_multiplayer_authority(peer_id)

@onready var pickup_timer: int = 0

func _ready():
	# Set local camera.
	$CameraController/SpringArm3D/PlayerCamera.current = peer_id == multiplayer.get_unique_id()
	# Set process functions for current player.
	var is_local = is_multiplayer_authority()
	#Input.mouse_mode = Input.MOUSE_MODE_CAPTURED #for release yes
	set_process_input(is_local)

func _physics_process(delta):
	if $Synchronizer.get_multiplayer_authority() == multiplayer.get_unique_id():
		# Add the gravity.
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
			
		# Handle Jump.
		if Input.is_action_just_pressed("move_jump") and is_on_floor():
			velocity.y = JUMP_VELOCITY

		# Get the input direction and handle the movement/deceleration.
		var input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
		var direction = (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
		if direction:
			velocity.x = direction.x * SPEED
			velocity.z = direction.z * SPEED
		else:
			velocity.x = move_toward(velocity.x, 0, SPEED)
			velocity.z = move_toward(velocity.z, 0, SPEED)
		
		var raycast_target = $ViewCast.get_collider()
		get_tree().call_group("items", "hide_label")
		if raycast_target != null:
			if raycast_target is Item:
				raycast_target.show_label()
				if Input.is_action_just_pressed("pick_up"):
					print(raycast_target.item_name)
					Game.pickup.rpc(raycast_target.item_id)
		
		move_and_slide()
		sync_rot = rotation_degrees
		sync_pos = global_position
	else:
		global_position = global_position.lerp(sync_pos, .2)
		rotation_degrees.x = lerpf(rotation_degrees.x, sync_rot.x, .5)
		rotation_degrees.y = lerpf(rotation_degrees.y, sync_rot.y, .5)
		rotation_degrees.z = lerpf(rotation_degrees.z, sync_rot.z, .5)

func _input(event):
	#if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		#return
	if event is InputEventMouseMotion and Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		rotation.y += event.relative.x * -0.005
		rotation.x = clamp(rotation.x + event.relative.y * -0.005, look_up_max, look_down_max)
	# Handle body rotation.
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE else Input.MOUSE_MODE_VISIBLE
