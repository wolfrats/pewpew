class_name Notes extends Control

const DIRECTIONS = [Vector2.ZERO, Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]

enum COLOR {
	NONE,
	RED,
	BLUE,
	GREEN,
	YELLOW
}

enum NOTE_STATE {
	MISS,
	EARLY,
	GOOD,
	PERFECT,
	LATE
}

var time: float = 0
var note: int = 0

signal hit(COLOR, NOTE_STATE)
signal missed(COLOR)



func _physics_process(delta):
	time += delta
	if time > .9:
		time = 0
		add_child(Note.spawn(note + 1))
		note = (note + 1) % 4
		
func try_hit(color):
	for c in self.get_children():
		if c.color == color:
			var hitstate = c.try_hit()
			if hitstate != NOTE_STATE.MISS:
				hit.emit(c.color, hitstate)
				print(NOTE_STATE.keys()[hitstate])
				return true
	return false
