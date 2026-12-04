# Main menu supporting instant Solo (Offline with chaotic bots) + Online Multiplayer + Dedicated Server.
extends Control

@onready var version = $Version
@onready var name_input: LineEdit = $VBoxContainer/Name
@onready var error_label: Label = $VBoxContainer/ErrorMessage

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if OS.has_feature("dedicated_server"):
		Game.is_dedicated_server = true
		Game.is_offline_solo = false
		var server_certs = load("res://certs/cert.crt")
		var server_key = load("res://certs/key.key")
		var server_tls_options = TLSOptions.server(server_key, server_certs)

		var peer = WebSocketMultiplayerPeer.new()
		var mode = Game.GAME_TYPES.BATTLE_ROYALE if OS.get_cmdline_user_args().has("br") else Game.GAME_TYPES.DEATH_MATCH
		Game.active_game_type = mode

		print("forming server, result is ", peer.create_server(mode, "0.0.0.0", server_tls_options))
		multiplayer.multiplayer_peer = peer
		multiplayer.get_unique_id()
		Game.load_map.call_deferred()
	else:
		name_input.grab_focus()
		version.text = "Version %s — Chaotic Shooter Edition" % ProjectSettings.get_setting("application/config/version")

func _get_player_name() -> String:
	var n := name_input.text.strip_edges()
	return n if n != "" else "ChaosPlayer"

func _on_solo_dm_pressed() -> void:
	Game.start_solo(Game.GAME_TYPES.DEATH_MATCH, _get_player_name())

func _on_solo_br_pressed() -> void:
	Game.start_solo(Game.GAME_TYPES.BATTLE_ROYALE, _get_player_name())

func _on_connection_established(_id: int) -> void:
	Game.player_name = _get_player_name()
	Game.load_map()

func start_online_game(mode: Game.GAME_TYPES) -> void:
	var n := name_input.text.strip_edges()
	if n == "":
		error_label.text = "Enter a Display Name to join online!"
		error_label.visible = true
		return

	error_label.visible = false
	Game.is_offline_solo = false
	Game.is_dedicated_server = false
	Game.active_game_type = mode
	var peer = WebSocketMultiplayerPeer.new()
	var client_tls_options = TLSOptions.client_unsafe()
	var url := "wss://" + Game.IP_ADDRESS + ":" + str(mode)
	print("Connecting to ", url, " -> ", peer.create_client(url, client_tls_options))
	multiplayer.multiplayer_peer = peer
	peer.peer_connected.connect(_on_connection_established)

func _on_connect_br_pressed() -> void:
	start_online_game(Game.GAME_TYPES.BATTLE_ROYALE)

func _on_connect_dm_pressed() -> void:
	start_online_game(Game.GAME_TYPES.DEATH_MATCH)
