class_name PlayerController extends Node3D

@export var look_up_max := deg_to_rad(-60)
@export var look_down_max := deg_to_rad(60)

enum STATE_BUT_NOT_ACTUALLY_BUT_ACTUALLY {
	IS_LOCKED_IN,
	IS_RHYTHM_GAMING,
	IS_A_NORMIE
}


const DEFAULT_FOV = 88.3
const DEFAULT_VIEW_DISTANCE = 3.0
const DEFAULT_SPEED = 0.4

const ADS_FOV = 70.2
const ADS_VIEW_DISTANCE = 2.0
const ADS_SPEED = 0.2

const OFFSET: Vector3 = Vector3(1, 0, 0)
@onready var player_maybe: Player = get_parent_node_3d()

func _physics_process(_delta):
	if Input.is_action_pressed("ads"):
		$SpringArm3D.spring_length = lerpf($SpringArm3D.spring_length, ADS_VIEW_DISTANCE, ADS_SPEED)
		$SpringArm3D/PlayerCamera.fov = lerpf($SpringArm3D/PlayerCamera.fov, ADS_FOV, ADS_SPEED)
	else:
		$SpringArm3D.spring_length = lerpf($SpringArm3D.spring_length, DEFAULT_VIEW_DISTANCE, DEFAULT_SPEED)
		$SpringArm3D/PlayerCamera.fov = lerpf($SpringArm3D/PlayerCamera.fov, DEFAULT_FOV, DEFAULT_SPEED)
	if $PlayerUI.is_locked_on && player_maybe is Player:
		#look_at($PlayerUI.target.global_position)
		#$"..".global_rotation = global_rotation
		#rotation = Vector3.ZERO
		#TODO look into lerping or try tweening again
		player_maybe.look_at($PlayerUI.target.global_position + (player_maybe.global_position - $SpringArm3D/PlayerCamera.global_position))

func _input(event):
	#potential TODO - move input to the PlayerController.  Once there, we can turn this off if the player is locked on to prevent pulling away
	if event is InputEventMouseMotion and Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		if not $PlayerUI.is_locked_on:
			player_maybe.rotation.y += event.relative.x * -0.005
			player_maybe.rotation.x = clamp(player_maybe.rotation.x + event.relative.y * -0.005, look_up_max, look_down_max)
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE else Input.MOUSE_MODE_VISIBLE
