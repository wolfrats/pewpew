class_name PlayerController extends Node3D

const DEFAULT_FOV = 88.3
const DEFAULT_VIEW_DISTANCE = 3.0
const DEFAULT_SPEED = 0.4

const ADS_FOV = 70.2
const ADS_VIEW_DISTANCE = 2.0
const ADS_SPEED = 0.2

const OFFSET: Vector3 = Vector3(1, 0, 0)

func _physics_process(_delta):
	if Input.is_action_pressed("ads"):
		$SpringArm3D.spring_length = lerpf($SpringArm3D.spring_length, ADS_VIEW_DISTANCE, ADS_SPEED)
		$SpringArm3D/PlayerCamera.fov = lerpf($SpringArm3D/PlayerCamera.fov, ADS_FOV, ADS_SPEED)
	else:
		$SpringArm3D.spring_length = lerpf($SpringArm3D.spring_length, DEFAULT_VIEW_DISTANCE, DEFAULT_SPEED)
		$SpringArm3D/PlayerCamera.fov = lerpf($SpringArm3D/PlayerCamera.fov, DEFAULT_FOV, DEFAULT_SPEED)
	
	if $PlayerUI.is_locked_on:
		#look_at($PlayerUI.target.global_position)
		#$"..".global_rotation = global_rotation
		#rotation = Vector3.ZERO
		$"..".look_at($PlayerUI.target.global_position + ($"..".global_position - $SpringArm3D/PlayerCamera.global_position))
