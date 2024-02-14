extends Control
class_name PlayerUI



const LOCK_ON_TIME: int = 120
const LOCK_ON_DECAY: int = 1 #subtracted every frame
const LOCK_ON_SPEED: int = 3 #added when locking, so only LOCK_ON_SPEED - LOCK_ON_DECAY is netted per frame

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

var items_visible: Array = []
var item_selected: int = 0
var lock_on_frames: int = 0
var is_locked_on: bool = false
var target: Node3D = null
var in_rhythm_game := false

func _ready():
	$RhythmTime.text = "Press %s to Rock!" % rhythm_game

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _physics_process(_delta):
	$RhythmTime.visible = is_locked_on and not in_rhythm_game
	get_tree().call_group("items", "hide_label")
	reticule.visible = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not in_rhythm_game
	rhythm_game_reticule.visible = in_rhythm_game
	
	if not is_locked_on:
		lock_on_frames = max(lock_on_frames - LOCK_ON_DECAY, 0)
	
	if item_selected >= items_visible.size():
		item_selected = 0
		
	var raycast_target = aim_cast.get_collider()		
	if (raycast_target == null or raycast_target is Terrain3D) and items_visible.size() > item_selected:
		raycast_target = items_visible[item_selected]
		
	match raycast_target:
		var r when r is Item:
			reticule.color = RETICULE_COLOR["ITEM"]
			raycast_target.show_label()
			if Input.is_action_just_pressed(&"pick_up"):
				Game.pickup.rpc(raycast_target.item_id)
		var r when r is Player:
			if Input.is_action_pressed(&"ads") and not in_rhythm_game:
				lock_on_frames = min(lock_on_frames + LOCK_ON_SPEED, LOCK_ON_TIME)
			reticule.color = RETICULE_COLOR["ENEMY" if lock_on_frames < LOCK_ON_TIME else "LOCK"]
			target = r
		_: 
			reticule.color = RETICULE_COLOR["DEFAULT"]
<<<<<<< HEAD
	is_locked_on = (lock_on_frames >= LOCK_ON_TIME && Input.is_action_pressed(&"ads")) || in_rhythm_game
=======
	is_locked_on = (lock_on_frames >= LOCK_ON_TIME and Input.is_action_pressed(&"ads") and reticule.color == RETICULE_COLOR["LOCK"]) or in_rhythm_game
>>>>>>> dfcaff55053ee818ae7a4873c6c0cd437e882c1d

func _on_view_cast_body_entered(body):
	if not self.items_visible.has(body):
		self.items_visible.append(body)

func _input(event):
	if Input.is_action_just_pressed(&"rhythm_game") && in_rhythm_game:
		is_locked_on = false
		in_rhythm_game = false
	if event.is_action_pressed(&"cycle_selection"):
		item_selected += 1
<<<<<<< HEAD
	#! Not working
	if event.is_action_pressed(&"rhythm_game") && is_locked_on:
		in_rhythm_game = true
	if event.is_action_pressed(&"rhythm_game") && in_rhythm_game:
		is_locked_on = false
		in_rhythm_game = false
=======
	if Input.is_action_just_pressed(&"rhythm_game") && is_locked_on:
		in_rhythm_game = true
		lock_on_frames = 0
>>>>>>> dfcaff55053ee818ae7a4873c6c0cd437e882c1d

func _on_view_cast_body_exited(body):
	self.items_visible.pop_at(self.items_visible.find(body))
