class_name Note extends Control

@export var time: float = 0

static func spawn(direction):
	var note: Note = preload("res://notes/note.tscn").instantiate()
	note.velocity = direction
	note.flip_h = direction.x < 0
	note.flip_v = direction.y < 0
	if not note.flip_h and not note.flip_v:
		note.material.set("shader_parameter/replace_0", Color(1, 0, 0, 0.9))
	if not note.flip_h and note.flip_v:
		note.material.set("shader_parameter/replace_0", Color(0, 1, 0, 0.9))
	if note.flip_h and not note.flip_v:
		note.material.set("shader_parameter/replace_0", Color(0, 0, 1, 0.9))
	if note.flip_h and note.flip_v:
		note.material.set("shader_parameter/replace_0", Color(1, 1, 0, 0.9))
	return note

func _physics_process(delta):
	time += delta
	
