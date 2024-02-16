extends Node3D


func _ready():
	for c in get_children():
		c.create_convex_collision()
