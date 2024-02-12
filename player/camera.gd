extends Node3D
class_name CameraController


func _physics_process(_delta):
	if Input.is_action_pressed("ads"):
		$SpringArm3D.spring_length = lerpf($SpringArm3D.spring_length, 2.0, 0.2)
	else:
		$SpringArm3D.spring_length = lerpf($SpringArm3D.spring_length, 3.0, 0.2)

