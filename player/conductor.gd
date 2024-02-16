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
#time in seconds the notes start to fall before song actually starts
var time_before_start = 0.0


@onready var offset_timer: Timer = $OffsetTimer

# Have to have some other node set the stream property of this to a song

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta):
	if playing:
		song_position_time = get_playback_position() + AudioServer.get_time_since_last_mix()
		song_position_time -= AudioServer.get_output_latency()
		report_note_time()

func report_note_time():
	if last_reported_note_time < song_position_time:
		emit_signal("note_event", song_position_time)
		last_reported_note_time = song_position_time

func note_queue_offset():
	#One measure of offset between music and notes
	time_before_start = sec_per_beat * time_signature
	offset_timer.wait_time = sec_per_beat
	offset_timer.start()

func play_from_beat(beat, offset):
	play()
	seek(beat * sec_per_beat)
	time_before_start = offset

func _on_offset_timer_timeout():
	song_position_time += sec_per_beat
	if song_position_time < time_before_start - sec_per_beat:
		offset_timer.start()
	elif is_equal_approx(song_position_time, time_before_start - sec_per_beat):
		offset_timer.wait_time = offset_timer.wait_time - (AudioServer.get_time_to_next_mix() + AudioServer.get_output_latency())
		offset_timer.start()
	else:
		play()
		offset_timer.stop()
	report_note_time()
