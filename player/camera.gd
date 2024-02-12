extends Node3D
class_name CameraController




func _input(event):
	if (event.is_action_pressed("ads")):
		$SpringArm3D.spring_length = 2

	elif event.is_action_released("ads"):
		$SpringArm3D.spring_length = 3

