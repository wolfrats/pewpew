class_name Notes extends Control


func _ready():
	add_child(Note.spawn(Vector2(1, 1)))
