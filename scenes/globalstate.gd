class_name GlobalState extends Node

@export var is_game_over: bool = false
@export var map_id: String = "citadel_valley"

func _ready():
	set_multiplayer_authority(Server.PEER_ID)


func end_game():
	if not is_game_over:
		is_game_over = true
		$Timer.start(30)


func _on_timer_timeout():
	is_game_over = false
	Game.reset.rpc()
