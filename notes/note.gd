class_name Note extends Control

const DISTANCE: float = 2000
const SPEED: float = 6 #seconds before note hits
const MIN: float = 0.970 * SPEED
const MAX: float = 1.0 * SPEED
const TARGET: float = (MIN + MAX) / 2
const PERFECT_TOLERANCE: float = 0.005 * SPEED
const GOOD_TOLERANCE: float = 0.007 * SPEED

@export var time: float = 0
@export var start: Vector2 = Vector2(1, 1)
@export var color: Notes.COLOR = Notes.COLOR.NONE

static func spawn(note_color):
	var direction = Notes.DIRECTIONS[note_color]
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
	note.color = note_color
	return note

func _physics_process(delta):
	time += delta
	position = lerp(start, Vector2.ZERO, time / SPEED)
	if time >= SPEED:
		queue_free()

func try_hit():
	if time > MIN and time < MAX:
		queue_free()
		var offset = absf(time - TARGET)
		if offset < PERFECT_TOLERANCE:
			return Notes.NOTE_STATE.PERFECT
		if offset < GOOD_TOLERANCE:
			return Notes.NOTE_STATE.GOOD
		if time > TARGET:
			return Notes.NOTE_STATE.LATE
		else:
			return Notes.NOTE_STATE.EARLY
	return Notes.NOTE_STATE.MISS
