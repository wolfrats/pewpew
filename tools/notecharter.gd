extends AudioStreamPlayer

var song_position_time = 0.0
var output = []

# Called when the node enters the scene tree for the first time.
func _ready():
	print("POGGERS")
	ChartReader.read_chart_file("res://tracks/track1.chart")
	pass


func _process(delta):
	if playing:
		song_position_time = get_playback_position() + AudioServer.get_time_since_last_mix()
		song_position_time -= AudioServer.get_output_latency()
		var note = 0
		if Input.is_action_just_pressed("move_forward"):
			note = 1
		if Input.is_action_just_pressed("move_right"):
			note = 2
		if Input.is_action_just_pressed("move_backward"):
			note = 3
		if Input.is_action_just_pressed("move_left"):
			note = 4
		if note > 0:
			output.append({"t": song_position_time, "c": note})



func _on_timer_timeout():
	play(0)


func _on_finished():
	print("DEAD!")
	var save_file = FileAccess.open("user://kys.json", FileAccess.WRITE)
	save_file.store_line(JSON.stringify(output))
