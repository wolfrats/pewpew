class_name Notes extends Control

const DIRECTIONS = [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]

var time: float = 0
var note: int = 0


func _physics_process(delta):
	time += delta
	if time > 1:
		time = 0
		add_child(Note.spawn(DIRECTIONS[note]))
		note = (note + 1) % 4
