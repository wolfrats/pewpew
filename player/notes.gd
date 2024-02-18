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

var track = []
var started: bool = false

signal hit(COLOR, NOTE_STATE)
signal missed(COLOR)

@onready var conductor: Conductor = $"../../../Conductor"

func _ready():
	conductor.note_event.connect(process_notes.bind())
	
func process_notes(time):
	if not started:
		return

	while track.size() > 0 and time + Note.SPEED >= track[-1]["t"]:
		var note = track.pop_back()
		add_child(Note.spawn(note["c"]))
		
		
func try_hit(color):
	for c in self.get_children():
		if c.color == color:
			var hitstate = c.try_hit()
			if hitstate != NOTE_STATE.MISS:
				hit.emit(c.color, hitstate)
				return hitstate
	hit.emit(COLOR.NONE, NOTE_STATE.MISS)
	return NOTE_STATE.MISS

func restart():
	conductor.count_down("res://tracks/track1.mp3")
	started = true
	track = ChartReader.read_chart_file("res://tracks/track1.chart")
	for c in self.get_children():
		c.queue_free()

func load_track(track):
	if not FileAccess.file_exists(track):
		return
	var save_game = FileAccess.open(track, FileAccess.READ)
	var json = JSON.new()
	var json_string = save_game.get_line()
	var parse_result = json.parse(json_string)
	if parse_result != OK:
		print("JSON Parse Error: ", json.get_error_message(), "in ", json_string, " at line ", json.get_error_line())
		return []
	var data = json.get_data()
	return data
