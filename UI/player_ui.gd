extends Control
class_name PlayerUI

const KILL_FEED_SAYINGS: Array[String] = [
	"[b][color=red]%s[/color][/b] made [b]%s[/b] face the music!\n",
	"[b][color=red]%s[/color][/b] rocked [b]%s[/b]'s face off!\n",
	"[b][color=red]%s[/color][/b] laid the symphonic smack-down on [b]%s[/b]!\n",
	"[b][color=red]%s[/color][/b] sonic-blasted [b]%s[/b] away!\n",
	"[b][color=red]%s[/color][/b] musically maimed [b]%s[/b]!\n",
	"[b][color=red]%s[/color][/b] showed [b]%s[/b] the true meaning of Death Metal!\n"
	]
const SCORE_SAYING = "[b][color=red]%s[/color][/b] - [b]%d[/b]\n"
const GAME_OVER_SAYING = "[b][color=blue]GAME OVER[/color][/b]\n"
const SHAKE_DURATION = 0.5
const SHAKE_MAGNITUDE = 3.0
const SHAKE_FREQUENCY = 1000.0

const KILL_FEED_DURATION = 5.0
#const LOCK_ON_TIME: int = 120
#const LOCK_ON_DECAY: int = 1 #subtracted every frame
#const LOCK_ON_SPEED: int = 3 #added when locking, so only LOCK_ON_SPEED - LOCK_ON_DECAY is netted per frame

@export var RETICULE_COLOR = {
	"DEFAULT": Color(255, 255, 255, 255),
	"ITEM": Color(0, 0, 255, 255),
	"ENEMY": Color(255, 0, 0, 255),
	"LOCK": Color(.3, 1, 0, 1),
}

@export var reticule: ColorRect
@export var rhythm_game_reticule: ReferenceRect
@export var aim_cast: RayCast3D
@export var view_cast: Area3D

@onready var rhythm_game = InputMap.action_get_events(&"rhythm_game")[0].as_text().replace(" (Physical)", "")
@onready var player_controller = $".."
@onready var player: Player = $"../../"
@onready var rhythm_reticule_wings = $RhythmReticule.get_children()
@onready var kill_feed_bg: ColorRect = $KillFeedBG
@onready var kill_feed: RichTextLabel = $KillFeedBG/KillFeed
@onready var rhythm_status: Label = $RhythmStatus
@onready var notes: Notes = $RhythmReticule/Notes
@onready var health: ColorRect = $HealthBarRed/HealthBarGreen
@onready var health_text: Label = $HealthBarRed/HealthAmount
@onready var conductor: Conductor = $"../Conductor"
@onready var flub_player: AudioStreamPlayer = $"../FlubPlayer"

var target: Node3D = null

var focused_fin: int = -1
var elapsed_shake_time = 0.0
var start_time = 0.0
var starting_fin_positions = []
var shake_times = []
var time = 0.0
var show_kill_feed = false
var elapsed_kill_feed_display_time = 0.0
var kill_feed_started: float = 0.0
var flubs=[]
#var random = RandomNumberGenerator.new()

func _ready():
	flubs.append(preload("res://tracks/flub1.wav"))
	flubs.append(preload("res://tracks/flub2.wav"))
	kill_feed.scroll_following = true
	kill_feed.scroll_active = false
	Game.connect(&"player_died", populate_kill_feed.bind())
	notes.connect(&"hit", show_rhythm_status.bind())
	for i in rhythm_reticule_wings:
		if i is TextureRect:
			starting_fin_positions.push_back(Vector2(i.position))
			shake_times.push_back(0.0)
	flub_player.finished.connect(_on_flub_player_finished.bind())


func _physics_process(delta):
	health.anchor_right = player.health / Game.max_health
	health_text.text = str(floor(player.health))
	
	var rhythm_game_check = player_controller.current_state == player_controller.PLAYER_STATE.IS_RHYTHM_GAMING
	if !show_kill_feed:
		elapsed_kill_feed_display_time = 0.0
	$RhythmTime.visible = player_controller.current_state != player_controller.PLAYER_STATE.IS_A_NORMIE
	rhythm_status.visible = rhythm_game_check
	if !rhythm_status.visible:
		rhythm_status.text = ""
	reticule.visible = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and player_controller.current_state != player_controller.PLAYER_STATE.IS_RHYTHM_GAMING
	rhythm_game_reticule.visible = rhythm_game_check
	$RhythmTime.text = "Press %s to Rock!" % rhythm_game if player_controller.current_state == player_controller.PLAYER_STATE.IS_LOCKED_IN else "Press %s to Bail Out!" %rhythm_game
	time += delta
	
	if OS.has_feature("web") and not conductor.fading and conductor.volume_db < 0:
		conductor.volume_db += delta*16
		if conductor.volume_db > 0:
			conductor.volume_db = 0
		
	for i in shake_times.size():
		elapsed_shake_time = time - shake_times[i]
		if elapsed_shake_time >= SHAKE_DURATION:
			rhythm_reticule_wings[i].position = starting_fin_positions[i]
			continue
		var offset_x = sin(elapsed_shake_time * SHAKE_FREQUENCY) * SHAKE_MAGNITUDE
		var offset_y = cos(elapsed_shake_time * SHAKE_FREQUENCY) * SHAKE_MAGNITUDE
		rhythm_reticule_wings[i].position += Vector2(offset_x, offset_y)
		
	if show_kill_feed:
		if elapsed_kill_feed_display_time >= KILL_FEED_DURATION:
			kill_feed_bg.set_modulate(lerp(kill_feed_bg.get_modulate(), Color(255, 255, 255, 0), 0.1))
			show_kill_feed = !is_zero_approx(kill_feed_bg.get_modulate().a)
		else:
			elapsed_kill_feed_display_time = time - kill_feed_started
			kill_feed_bg.set_modulate(lerp(kill_feed_bg.get_modulate(), Color(255, 255, 255, 1), 0.1))
	
	if Input.is_action_pressed("cycle_selection") or Game.globalstate.is_game_over:
		populate_score_poard()
		$GameFrame.visible = true
	else:
		$GameFrame.visible = false
		
func you_effed_it(quad: Notes.COLOR):
	if player_controller.current_state == PlayerController.PLAYER_STATE.IS_RHYTHM_GAMING:
		if is_zero_approx(conductor.volume_db):
			conductor.volume_db -= 48
		flub_player.stream = flubs.pick_random()
		flub_player.play()
		#if OS.has_feature("web"):
		#	return
		var i = 0
		match quad:
			Notes.COLOR.RED:
				i = 0
			Notes.COLOR.BLUE:
				i = 1
			Notes.COLOR.GREEN:
				i = 2
			Notes.COLOR.YELLOW:
				i = 3
			_:
				i = 0
		shake_times[i] = time
	
func populate_kill_feed(killed_id: int, killer_id: int):
	var killed = Game.get_player_name(killed_id)
	var killer = Game.get_player_name(killer_id)
	kill_feed.append_text(KILL_FEED_SAYINGS.pick_random() %[killer, killed])
	show_kill_feed = true
	kill_feed_started = Time.get_ticks_msec() / 1000
	
func populate_score_poard():
	$GameFrame/Scores.text = ""
	$GameFrame/Scores.clear()
	if Game.globalstate.is_game_over:
		$GameFrame/Scores.append_text(GAME_OVER_SAYING)
	for p in Game.players.get_children():
		$GameFrame/Scores.append_text(SCORE_SAYING %[p.peer_name, p.score])
	
func show_rhythm_status(color: Notes.COLOR, status: Notes.NOTE_STATE):
	#rhythm_status.remove_theme_color_override("font_color")
	match color:
		notes.COLOR.RED:
			rhythm_status.add_theme_color_override("font_color", Color.RED)
		notes.COLOR.BLUE:
			rhythm_status.add_theme_color_override("font_color", Color.BLUE)
		notes.COLOR.GREEN:
			rhythm_status.add_theme_color_override("font_color", Color.GREEN)
		notes.COLOR.YELLOW:
			rhythm_status.add_theme_color_override("font_color", Color.YELLOW)
		_:
			rhythm_status.add_theme_color_override("font_color", Color.WHITE)
		
	rhythm_status.text = "%s!" %notes.NOTE_STATE.find_key(status)
	
	
func _on_flub_player_finished():
	if OS.has_feature("web"):
		return
	if is_equal_approx(conductor.volume_db, -48.0):
		conductor.volume_db += 48
