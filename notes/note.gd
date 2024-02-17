class_name Note extends Control

const DISTANCE: float = 2000
const SPEED: float = 6 #seconds before note hits

const START: float = 100
const END: float = 5

const TARGET: float = 50
const PERFECT_TOLERANCE: float = 10
const GOOD_TOLERANCE: float = 20

@export var time: float = 0
@export var start: Vector2 = Vector2(1, 1)
@export var color: Notes.COLOR = Notes.COLOR.NONE

var dead = false

@onready var animation_player = $AnimationPlayer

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
	if time >= SPEED or dead:
		queue_free()

func try_hit():
	var dist: float = position.distance_to(Vector2.ZERO)
	if dist < START and dist > END and not dead:
		dead = true
		#queue_free()
		var offset = absf(dist - TARGET)
		if offset < PERFECT_TOLERANCE:
			return Notes.NOTE_STATE.PERFECT
		if offset < GOOD_TOLERANCE:
			return Notes.NOTE_STATE.GOOD
		if dist < TARGET:
			return Notes.NOTE_STATE.LATE
		else:
			return Notes.NOTE_STATE.EARLY
	animation_player.play("miss")
	return Notes.NOTE_STATE.MISS
