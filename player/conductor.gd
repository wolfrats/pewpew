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
var start_time = 0

var songs = {
	"res://tracks/track1.mp3": preload("res://tracks/track1.mp3")
}

@onready var offset_timer: Timer = $OffsetTimer

# Have to have some other node set the stream property of this to a song

func do_notes():
	if playing:
		song_position_time = get_playback_position() + AudioServer.get_time_since_last_mix()
		if not OS.has_feature("web"):
			song_position_time -= AudioServer.get_output_latency()
	report_note_time()

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta):
	do_notes()
		
func report_note_time():
	if not playing:
		song_position_time = -offset_timer.time_left
		if OS.has_feature("web"):
			song_position_time = (Time.get_ticks_msec() - start_time) / 1000.0
	if last_reported_note_time < song_position_time:
		emit_signal("note_event", song_position_time)
		last_reported_note_time = song_position_time

func _physics_process(delta):
	do_notes()
	if fading:
		volume_db -= 12 * delta

func play_from_beat(beat, offset):
	play()
	seek(beat * sec_per_beat + offset)

func fade():
	fading = true

func count_down(song: String):
	stream = songs[song]
	fading = false
	volume_db = 0.0
	song_position_time = -9
	last_reported_note_time = -9
	offset_timer.wait_time = Note.SPEED #- (AudioServer.get_time_to_next_mix() + AudioServer.get_output_latency())
	offset_timer.start()
	start_time = Time.get_ticks_msec() + 3000

func _on_offset_timer_timeout():
	play()
	offset_timer.stop()
	report_note_time()


