class_name Conductor extends AudioStreamPlayer

@export var bpm: int
@export var time_signature: int

signal note_event(position)
signal measure_event(position)

#time in seconds into the song we are in with latency calculation
var song_position_time = 0.0
#legnth of time in seconds to play one beat
var sec_per_beat = 60.0 / bpm
#time in seconds into song the last note was reported
var last_reported_note_time = 0.0
var fading = false

@onready var offset_timer: Timer = $OffsetTimer

# Have to have some other node set the stream property of this to a song

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta):
	if playing:
		song_position_time = get_playback_position() + AudioServer.get_time_since_last_mix()
		song_position_time -= AudioServer.get_output_latency()
	report_note_time()
		
func report_note_time():
	if offset_timer.time_left > 0:
			song_position_time = -offset_timer.time_left
	if last_reported_note_time < song_position_time:
		emit_signal("note_event", song_position_time)
		last_reported_note_time = song_position_time

func _physics_process(delta):
	if fading:
		volume_db -= 12 * delta

func play_from_beat(beat, offset):
	play()
	seek(beat * sec_per_beat + offset)

func fade():
	fading = true

func count_down(song: String):
	stream = load(song)
	fading = false
	volume_db = 0.0
	last_reported_note_time = -INF
	offset_timer.wait_time = Note.SPEED - (AudioServer.get_time_to_next_mix() + AudioServer.get_output_latency())
	offset_timer.start()

func _on_offset_timer_timeout():
	play()
	offset_timer.stop()
	report_note_time()
