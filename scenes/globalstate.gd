class_name GlobalState extends Node

@export var is_game_over: bool = false
@export var map_id: String = "citadel_valley"

func _ready() -> void:
	set_multiplayer_authority(Server.PEER_ID)

func end_game() -> void:
	if not is_game_over:
		is_game_over = true
		if Game.is_match_authority():
			if not Game.is_offline_solo:
				Game._sync_game_over_rpc.rpc(true)
			$Timer.start(30)

func _on_timer_timeout() -> void:
	if Game.is_match_authority():
		is_game_over = false
		Game.server_reset_match()
