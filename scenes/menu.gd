# Main menu supporting instant Solo (Offline with chaotic bots) + Online Multiplayer + Dedicated Server + Map Selection.
extends Control

@onready var version = $Version
@onready var name_input: LineEdit = $VBoxContainer/Name
@onready var map_buttons_box: HBoxContainer = $VBoxContainer/MapButtons
@onready var map_title_label: Label = $VBoxContainer/MapInfoPanel/MapInfoVBox/MapTitle
@onready var map_desc_label: Label = $VBoxContainer/MapInfoPanel/MapInfoVBox/MapDesc
@onready var error_label: Label = $VBoxContainer/ErrorMessage
@onready var solo_dm_btn: Button = $VBoxContainer/SoloDM
@onready var solo_br_btn: Button = $VBoxContainer/SoloBR
@onready var connect_dm_btn: Button = $VBoxContainer/ConnectDM
@onready var connect_br_btn: Button = $VBoxContainer/ConnectBR

var _launching: bool = false
var _map_buttons: Dictionary = {}

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if OS.has_feature("dedicated_server"):
		Game.is_dedicated_server = true
		Game.is_offline_solo = false
		var server_certs = load("res://certs/cert.crt")
		var server_key = load("res://certs/key.key")
		var server_tls_options = TLSOptions.server(server_key, server_certs)

		var peer = WebSocketMultiplayerPeer.new()
		var user_args := OS.get_cmdline_user_args()
		var mode = Game.GAME_TYPES.BATTLE_ROYALE if user_args.has("br") else Game.GAME_TYPES.DEATH_MATCH
		Game.active_game_type = mode
		for arg in user_args:
			if arg.begins_with("map=") or arg.begins_with("--map="):
				var mid := arg.split("=", false, 1)[1]
				if MapDB.is_valid_map(mid):
					Game.select_map(mid)

		print("forming server, result is ", peer.create_server(mode, "0.0.0.0", server_tls_options))
		multiplayer.multiplayer_peer = peer
		multiplayer.get_unique_id()
		Game.load_map.call_deferred()
	else:
		if Game.player_name != "" and Game.player_name != "Player" and Game.player_name != "ChaosPlayer":
			name_input.text = Game.player_name
		_build_map_selector()
		_select_map_ui(Game.selected_map_id)
		name_input.grab_focus()
		version.text = "Version %s — Chaotic Shooter Edition (%d Maps)" % [ProjectSettings.get_setting("application/config/version"), MapDB.MAP_ORDER.size()]

func _build_map_selector() -> void:
	for c in map_buttons_box.get_children():
		c.queue_free()
	_map_buttons.clear()

	for mid in MapDB.get_map_ids():
		var info := MapDB.get_map(mid)
		var btn := Button.new()
		btn.text = info["name"]
		btn.custom_minimum_size = Vector2(132, 42)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 14)
		btn.pressed.connect(func(): _select_map_ui(mid))
		map_buttons_box.add_child(btn)
		_map_buttons[mid] = btn

func _select_map_ui(map_id: String) -> void:
	Game.select_map(map_id)
	var info := MapDB.get_map(Game.selected_map_id)
	var accent: Color = info["accent"]

	map_title_label.text = "%s  —  %s" % [info["name"], info["subtitle"]]
	map_title_label.add_theme_color_override("font_color", accent)
	map_desc_label.text = info["description"]

	for mid in _map_buttons.keys():
		var b: Button = _map_buttons[mid]
		var is_sel: bool = (mid == Game.selected_map_id)
		var b_info := MapDB.get_map(mid)
		var b_accent: Color = b_info["accent"]
		if is_sel:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(b_accent.r * 0.25, b_accent.g * 0.25, b_accent.b * 0.25, 0.95)
			sb.border_color = b_accent
			sb.set_border_width_all(2)
			sb.set_corner_radius_all(5)
			b.add_theme_stylebox_override("normal", sb)
			b.add_theme_stylebox_override("hover", sb)
			b.add_theme_stylebox_override("focus", sb)
			b.add_theme_color_override("font_color", Color.WHITE)
		else:
			b.remove_theme_stylebox_override("normal")
			b.remove_theme_stylebox_override("hover")
			b.remove_theme_stylebox_override("focus")
			b.add_theme_color_override("font_color", Color(0.82, 0.85, 0.92))

func _get_player_name() -> String:
	var n := name_input.text.strip_edges()
	return n if n != "" else "ChaosPlayer"

func _set_buttons_disabled(disabled: bool) -> void:
	solo_dm_btn.disabled = disabled
	solo_br_btn.disabled = disabled
	connect_dm_btn.disabled = disabled
	connect_br_btn.disabled = disabled
	for mid in _map_buttons.keys():
		var b: Button = _map_buttons[mid]
		b.disabled = disabled

func _start_solo_with_feedback(mode: Game.GAME_TYPES, btn: Button) -> void:
	if _launching:
		return
	_launching = true
	_set_buttons_disabled(true)
	if not Game.is_map_ready(Game.selected_map_id):
		btn.text = "Loading %s..." % MapDB.get_map(Game.selected_map_id)["name"]
		await get_tree().process_frame
	Game.start_solo(mode, _get_player_name(), Game.selected_map_id)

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
