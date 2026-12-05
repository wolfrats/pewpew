# Main menu supporting instant Solo (Offline with chaotic bots) + Online Multiplayer + Dedicated Server.
extends Control

@onready var version = $Version
@onready var name_input: LineEdit = $VBoxContainer/Name
@onready var error_label: Label = $VBoxContainer/ErrorMessage
@onready var solo_dm_btn: Button = $VBoxContainer/SoloDM
@onready var solo_br_btn: Button = $VBoxContainer/SoloBR
@onready var connect_dm_btn: Button = $VBoxContainer/ConnectDM
@onready var connect_br_btn: Button = $VBoxContainer/ConnectBR

var _launching: bool = false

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

func _set_buttons_disabled(disabled: bool) -> void:
	solo_dm_btn.disabled = disabled
	solo_br_btn.disabled = disabled
	connect_dm_btn.disabled = disabled
	connect_br_btn.disabled = disabled

func _start_solo_with_feedback(mode: Game.GAME_TYPES, btn: Button) -> void:
	if _launching:
		return
	_launching = true
	_set_buttons_disabled(true)
	if not Game.is_map_ready():
		btn.text = "Loading Arena..."
		await get_tree().process_frame
	Game.start_solo(mode, _get_player_name())

func _on_solo_dm_pressed() -> void:
	_start_solo_with_feedback(Game.GAME_TYPES.DEATH_MATCH, solo_dm_btn)

func _on_solo_br_pressed() -> void:
	_start_solo_with_feedback(Game.GAME_TYPES.BATTLE_ROYALE, solo_br_btn)

func _on_connection_established(_id: int) -> void:
	Game.player_name = _get_player_name()
	Game.load_map()

func _on_connection_failed() -> void:
	_launching = false
	_set_buttons_disabled(false)
	connect_dm_btn.text = "Join Online Deathmatch"
	connect_br_btn.text = "Join Online Battle Royale"
	error_label.text = "Could not connect to server. Try Solo + Bots!"
	error_label.visible = true

func start_online_game(mode: Game.GAME_TYPES, btn: Button) -> void:
	if _launching:
		return
	var n := name_input.text.strip_edges()
	if n == "":
		error_label.text = "Enter a Display Name to join online!"
		error_label.visible = true
		return

	_launching = true
	_set_buttons_disabled(true)
	btn.text = "Connecting..."
	error_label.visible = false
	Game.is_offline_solo = false
	Game.is_dedicated_server = false
	Game.active_game_type = mode
	var peer = WebSocketMultiplayerPeer.new()
	var client_tls_options = TLSOptions.client_unsafe()
	var url := "wss://" + Game.IP_ADDRESS + ":" + str(mode)
	var err := peer.create_client(url, client_tls_options)
	print("Connecting to ", url, " -> ", err)
	if err != OK:
		_on_connection_failed()
		return
	multiplayer.multiplayer_peer = peer
	if not multiplayer.connection_failed.is_connected(_on_connection_failed):
		multiplayer.connection_failed.connect(_on_connection_failed)
	peer.peer_connected.connect(_on_connection_established)

func _on_connect_br_pressed() -> void:
	start_online_game(Game.GAME_TYPES.BATTLE_ROYALE, connect_br_btn)

func _on_connect_dm_pressed() -> void:
	start_online_game(Game.GAME_TYPES.DEATH_MATCH, connect_dm_btn)
