extends Control
class_name PlayerUI


const SHAKE_DURATION = 0.5
const SHAKE_MAGNITUDE = 1.0
const SHAKE_FREQUENCY = 1000.0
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
@onready var rhythm_reticule_wings = $RhythmReticule.get_children()

var target: Node3D = null

var focused_fin: int = -1
var elapsed_time = 0.0
var start_time = 0.0
var starting_fin_positions = []

func _ready():
	for i in rhythm_reticule_wings:
		if i is TextureRect:
			starting_fin_positions.push_back(Vector2(i.position))

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _physics_process(_delta):
	$RhythmTime.visible = player_controller.current_state != player_controller.PLAYER_STATE.IS_A_NORMIE
	reticule.visible = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and player_controller.current_state != player_controller.PLAYER_STATE.IS_RHYTHM_GAMING
	rhythm_game_reticule.visible = player_controller.current_state == player_controller.PLAYER_STATE.IS_RHYTHM_GAMING
	$RhythmTime.text = "Press %s to Rock!" % rhythm_game if player_controller.current_state == player_controller.PLAYER_STATE.IS_LOCKED_IN else "Press %s to Bail Out!" %rhythm_game
	
	if (focused_fin != -1):
		print(focused_fin)
		elapsed_time = get_physics_process_delta_time() - start_time
		if elapsed_time >= SHAKE_DURATION:
			#rhythm_reticule_wings[focused_fin].position = starting_fin_positions[focused_fin]
			focused_fin = -1
			return
		var offset_x = sin(elapsed_time * SHAKE_FREQUENCY) * SHAKE_MAGNITUDE
		var offset_y = cos(elapsed_time * SHAKE_FREQUENCY) * SHAKE_MAGNITUDE
		rhythm_reticule_wings[focused_fin].position += Vector2(offset_x, offset_y)

func you_effed_it(quad: int):
	#take the rhythm_reticule_wings arrays and animate the one that is in the position of quad
	focused_fin = quad
	start_time = get_physics_process_delta_time()
