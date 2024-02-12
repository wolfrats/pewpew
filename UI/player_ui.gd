extends Control
class_name PlayerUI


@export var RETICULE_COLOR = {
	"DEFAULT": Color(255, 255, 255, 255),
	"ITEM": Color(0, 0, 255, 255),
	"ENEMY": Color(255, 0, 0, 255)
}
@export var reticule: ColorRect
@export var view_cast: RayCast3D
var reticule_color: Color
var reticule_size: Vector2

func _ready():
	pass

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _physics_process(_delta):
	get_tree().call_group("items", "hide_label")
	reticule.visible = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var raycast_target = view_cast.get_collider()
	#This is changing the color of the other player's reticule...?
	#Turning off the physics_process if you're not the multiplayer_authority just turns it off completely???
	match raycast_target:
		var r when r is Item:
			reticule.color = RETICULE_COLOR["ITEM"]
			raycast_target.show_label()
			if Input.is_action_just_pressed("pick_up"):
				print(raycast_target.item_name)
				Game.pickup.rpc(raycast_target.item_id)
		var r when r is Player:
			reticule.color = RETICULE_COLOR["ENEMY"]
		_: 
			reticule.color = RETICULE_COLOR["DEFAULT"]
