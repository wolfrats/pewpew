class_name Note extends Control

const DISTANCE: float = 300
const SPEED: float = 1

@export var time: float = 0
@export var start: Vector2 = Vector2(1, 1)

static func spawn(direction):
	var note: Note = preload("res://notes/note.tscn").instantiate()
	note.flip_h = direction.x < 0
	note.flip_v = direction.y < 0
	if not note.flip_h and not note.flip_v:
		note.material = Game.RED_NOTE
	if not note.flip_h and note.flip_v:
		note.material = Game.GREEN_NOTE
	if note.flip_h and not note.flip_v:
		note.material = Game.BLUE_NOTE
	if note.flip_h and note.flip_v:
		note.material = Game.YELLOW_NOTE
	note.start = -DISTANCE * direction
	note.position = note.start
	return note

func _physics_process(delta):
	time += delta
	position = lerp(start, Vector2.ZERO, time / SPEED)
	if time >= SPEED:
		queue_free()
