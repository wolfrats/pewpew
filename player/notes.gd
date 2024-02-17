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
var track = []
var started: bool = false

signal hit(COLOR, NOTE_STATE)
signal missed(COLOR)
signal track_ended

func _ready():
	pass
	
func _physics_process(delta):
	time += delta
	
	if not started:
		return
		
	while track.size() > 0 and time + Note.SPEED >= track[-1]["t"]:
		var note = track.pop_back()
		add_child(Note.spawn(note["c"]))
		
	if track.size() == 0:
		track_ended.emit()
		restart()
		
func try_hit(color):
	for c in self.get_children():
		if c.color == color:
			var hitstate = c.try_hit()
			if hitstate != NOTE_STATE.MISS:
				hit.emit(c.color, hitstate)
				print(NOTE_STATE.keys()[hitstate])
				return hitstate
	return NOTE_STATE.MISS

func restart():
	time = 0
	started = true
	track = ChartReader.read_chart_file("res://tracks/track1.chart")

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
