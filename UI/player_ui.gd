extends Control
class_name PlayerUI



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

var item_selected: int = 0
var target: Node3D = null

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _physics_process(_delta):
	$RhythmTime.visible = player_controller.current_state != player_controller.STATE_BUT_NOT_ACTUALLY_BUT_ACTUALLY.IS_A_NORMIE
	get_tree().call_group("items", "hide_label")
	reticule.visible = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and player_controller.current_state != player_controller.STATE_BUT_NOT_ACTUALLY_BUT_ACTUALLY.IS_RHYTHM_GAMING
	rhythm_game_reticule.visible = player_controller.current_state == player_controller.STATE_BUT_NOT_ACTUALLY_BUT_ACTUALLY.IS_RHYTHM_GAMING
	$RhythmTime.text = "Press %s to Rock!" % rhythm_game if player_controller.current_state == player_controller.STATE_BUT_NOT_ACTUALLY_BUT_ACTUALLY.IS_LOCKED_IN else "Press %s to Bail Out!" %rhythm_game

func _input(event):		
	if event.is_action_pressed(&"cycle_selection"):
		item_selected += 1
