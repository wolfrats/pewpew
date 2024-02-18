extends Node3D

@onready var player: Player = $".."
@onready var input_dir: Vector2 = Vector2(randf_range(-1, 1), randf_range(-1, 1))

func _ready():
	player.global_position.x += randf_range(-400, 400)
	player.global_position.z += randf_range(-400, 400)
	player.held_color = Color(1, 1, 1, 0.3)
	player.held_item = 1
	
# Called every frame. 'delta' is the elapsed time since the previous frame.
func _physics_process(delta):
	player.handle_movement(delta, false, input_dir)
	

func _on_timer_timeout():
	input_dir = Vector2(randf_range(-1, 1), randf_range(-1, 1))
