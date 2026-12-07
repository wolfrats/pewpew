# Main menu supporting instant Solo (Offline with chaotic bots) + Online Multiplayer + Dedicated Server + Map Selection.
extends Control

const CONNECT_TIMEOUT_SEC: float = 10.0

@onready var version = $Version
@onready var name_input: LineEdit = $VBoxContainer/Name
@onready var server_input: LineEdit = $VBoxContainer/ServerAddress
@onready var map_buttons_box: HBoxContainer = $VBoxContainer/MapButtons
@onready var map_title_label: Label = $VBoxContainer/MapInfoPanel/MapInfoVBox/MapTitle
@onready var map_desc_label: Label = $VBoxContainer/MapInfoPanel/MapInfoVBox/MapDesc
@onready var error_label: Label = $VBoxContainer/ErrorMessage
@onready var solo_dm_btn: Button = $VBoxContainer/SoloDM
@onready var solo_tdm_btn: Button = $VBoxContainer/SoloTDM
@onready var solo_br_btn: Button = $VBoxContainer/SoloBR
@onready var connect_dm_btn: Button = $VBoxContainer/ConnectDM
@onready var connect_tdm_btn: Button = $VBoxContainer/ConnectTDM
@onready var connect_br_btn: Button = $VBoxContainer/ConnectBR

var _launching: bool = false
var _map_buttons: Dictionary = {}
var _connect_elapsed: float = 0.0
var _active_connect_btn: Button = null

func _ready() -> void:
	set_process(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var user_args := OS.get_cmdline_user_args()
	if OS.has_feature("dedicated_server") or user_args.has("--dedicated"):
		Game.is_dedicated_server = true
		Game.is_offline_solo = false
		var use_plain_ws := user_args.has("--no-tls") or user_args.has("no-tls")
		var server_tls_options: TLSOptions = null
		if not use_plain_ws:
			server_tls_options = _load_server_tls_options(user_args)
			if server_tls_options == null:
				get_tree().quit(1)
				return

		var peer := WebSocketMultiplayerPeer.new()
		_configure_ws_peer(peer)
		var mode := Game.GAME_TYPES.DEATH_MATCH
		if user_args.has("br") or user_args.has("--br"):
			mode = Game.GAME_TYPES.BATTLE_ROYALE
		elif user_args.has("tdm") or user_args.has("--tdm"):
			mode = Game.GAME_TYPES.TEAM_DEATH_MATCH
		Game.active_game_type = mode
		for arg in user_args:
			if arg.begins_with("map=") or arg.begins_with("--map="):
				var mid := arg.split("=", false, 1)[1]
				if MapDB.is_valid_map(mid):
					Game.select_map(mid)

		var bind_err := peer.create_server(mode, "0.0.0.0", server_tls_options)
		print("forming server (port %d, tls=%s), result is %d" % [mode, str(server_tls_options != null), bind_err])
		if bind_err != OK:
			push_error("Failed to bind server on port %d (err=%d)" % [mode, bind_err])
			get_tree().quit(1)
			return
		multiplayer.multiplayer_peer = peer
		multiplayer.get_unique_id()
		Game.load_map.call_deferred(false)
	else:
		if Game.player_name != "" and Game.player_name != "Player" and Game.player_name != "ChaosPlayer":
			name_input.text = Game.player_name
		if server_input != null:
			server_input.text = Game.server_host
		if Game.last_disconnect_reason != "":
			error_label.text = Game.last_disconnect_reason
			error_label.visible = true
			Game.last_disconnect_reason = ""
		_build_map_selector()
		_select_map_ui(Game.selected_map_id)
		name_input.grab_focus()
		version.text = "Version %s — Chaotic Shooter Edition (%d Maps)" % [ProjectSettings.get_setting("application/config/version"), MapDB.MAP_ORDER.size()]

func _exit_tree() -> void:
	if multiplayer.connected_to_server.is_connected(_on_connected_to_server):
		multiplayer.connected_to_server.disconnect(_on_connected_to_server)
	if multiplayer.connection_failed.is_connected(_on_connection_failed):
		multiplayer.connection_failed.disconnect(_on_connection_failed)

static func _configure_ws_peer(peer: WebSocketMultiplayerPeer) -> void:
	peer.outbound_buffer_size = 262144
	peer.inbound_buffer_size = 262144
	peer.max_queued_packets = 4096
	peer.handshake_timeout = 8.0

func _process(delta: float) -> void:
	if not _launching or _active_connect_btn == null:
		set_process(false)
		return
	_connect_elapsed += delta
	if _connect_elapsed >= CONNECT_TIMEOUT_SEC:
		_abort_connection("Connection timed out. Check server address or try Solo + Bots!")

func _try_load_tls_pair(cert_path: String, key_path: String) -> TLSOptions:
	if not FileAccess.file_exists(cert_path) or not FileAccess.file_exists(key_path):
		return null
	var cert := X509Certificate.new()
	var key := CryptoKey.new()
	if cert.load(cert_path) != OK or key.load(key_path) != OK:
		return null
	print("Loaded server TLS certificate from ", cert_path)
	return TLSOptions.server(key, cert)

func _resolve_cli_path(raw_path: String, exe_dir: String) -> String:
	if FileAccess.file_exists(raw_path):
		return raw_path
	if raw_path.is_relative_path():
		var candidate := exe_dir.path_join(raw_path)
		if FileAccess.file_exists(candidate):
			return candidate
	return raw_path

func _load_server_tls_options(user_args: PackedStringArray) -> TLSOptions:
	var exe_dir := OS.get_executable_path().get_base_dir()
	var custom_cert := ""
	var custom_key := ""
	for arg in user_args:
		if arg.begins_with("--cert=") or arg.begins_with("cert="):
			custom_cert = arg.split("=", false, 1)[1]
		elif arg.begins_with("--key=") or arg.begins_with("key="):
			custom_key = arg.split("=", false, 1)[1]

	if custom_cert != "" or custom_key != "":
		var resolved_cert := _resolve_cli_path(custom_cert, exe_dir)
		var resolved_key := _resolve_cli_path(custom_key, exe_dir)
		var custom_tls := _try_load_tls_pair(resolved_cert, resolved_key)
		if custom_tls == null:
			push_error("Failed to load TLS certificate/key from CLI arguments (--cert='%s', --key='%s')." % [custom_cert, custom_key])
		return custom_tls

	var ext_tls := _try_load_tls_pair(exe_dir.path_join("certs/cert.crt"), exe_dir.path_join("certs/key.key"))
	if ext_tls != null:
		return ext_tls

	var res_tls := _try_load_tls_pair("res://certs/cert.crt", "res://certs/key.key")
	if res_tls != null:
		return res_tls

	if ResourceLoader.exists("res://certs/cert.crt") and ResourceLoader.exists("res://certs/key.key"):
		var server_certs: X509Certificate = load("res://certs/cert.crt")
		var server_key: CryptoKey = load("res://certs/key.key")
		if server_certs != null and server_key != null:
			print("Loaded bundled server TLS certificate from res://certs/")
			return TLSOptions.server(server_key, server_certs)

	push_error("Server TLS certificate not found! Run ./generate_certs.sh (Linux) or generate_certs.bat / generate_certs.ps1 (Windows) to generate certs/cert.crt and certs/key.key.")
	return null

func _build_map_selector() -> void:
	for c in map_buttons_box.get_children():
		c.queue_free()
	_map_buttons.clear()

	for mid in MapDB.get_map_ids():
		var info := MapDB.get_map(mid)
		var btn := Button.new()
		btn.text = info["name"]
		btn.custom_minimum_size = Vector2(118, 40)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 13)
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
	return Game.sanitize_player_name(name_input.text)

func _set_buttons_disabled(disabled: bool) -> void:
	solo_dm_btn.disabled = disabled
	solo_tdm_btn.disabled = disabled
	solo_br_btn.disabled = disabled
	connect_dm_btn.disabled = disabled
	connect_tdm_btn.disabled = disabled
	connect_br_btn.disabled = disabled
	if server_input != null:
		server_input.editable = not disabled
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

func _on_solo_tdm_pressed() -> void:
	_start_solo_with_feedback(Game.GAME_TYPES.TEAM_DEATH_MATCH, solo_tdm_btn)

func _on_solo_br_pressed() -> void:
	_start_solo_with_feedback(Game.GAME_TYPES.BATTLE_ROYALE, solo_br_btn)

func _on_connected_to_server() -> void:
	Game.player_name = _get_player_name()
	if _active_connect_btn != null:
		_active_connect_btn.text = "Syncing Arena..."
	Game.client_hello_rpc.rpc_id(Server.PEER_ID, Game.player_name)

func _on_connection_failed() -> void:
	_abort_connection("Could not connect to server. Try Solo + Bots!")

func _abort_connection(msg: String) -> void:
	set_process(false)
	_launching = false
	_active_connect_btn = null
	_connect_elapsed = 0.0
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	_set_buttons_disabled(false)
	connect_dm_btn.text = "Join Online Deathmatch"
	connect_tdm_btn.text = "Join Online Team Deathmatch"
	connect_br_btn.text = "Join Online Battle Royale"
	error_label.text = msg
	error_label.visible = true

func _build_server_url(raw_host: String, mode_port: int) -> String:
	var h := raw_host.strip_edges()
	if h == "":
		h = Game.IP_ADDRESS
	Game.server_host = h
	if h.begins_with("ws://") or h.begins_with("wss://"):
		if h.count(":") >= 2:
			return h
		return "%s:%d" % [h, mode_port]
	if ":" in h:
		return "wss://" + h
	return "wss://%s:%d" % [h, mode_port]

func start_online_game(mode: Game.GAME_TYPES, btn: Button) -> void:
	if _launching:
		return
	var n := name_input.text.strip_edges()
	if n == "":
		error_label.text = "Enter a Display Name to join online!"
		error_label.visible = true
		return

	_launching = true
	_active_connect_btn = btn
	_connect_elapsed = 0.0
	_set_buttons_disabled(true)
	btn.text = "Connecting..."
	error_label.visible = false
	Game.is_offline_solo = false
	Game.is_dedicated_server = false
	Game.active_game_type = mode

	var raw_host := server_input.text if server_input != null else Game.server_host
	var url := _build_server_url(raw_host, int(mode))
	var peer := WebSocketMultiplayerPeer.new()
	_configure_ws_peer(peer)
	var tls_opts: TLSOptions = TLSOptions.client_unsafe() if url.begins_with("wss://") else null
	var err := peer.create_client(url, tls_opts)
	print("Connecting to ", url, " -> ", err)
	if err != OK:
		_on_connection_failed()
		return

	multiplayer.multiplayer_peer = peer
	if not multiplayer.connection_failed.is_connected(_on_connection_failed):
		multiplayer.connection_failed.connect(_on_connection_failed)
	if not multiplayer.connected_to_server.is_connected(_on_connected_to_server):
		multiplayer.connected_to_server.connect(_on_connected_to_server)
	set_process(true)

func _on_connect_br_pressed() -> void:
	start_online_game(Game.GAME_TYPES.BATTLE_ROYALE, connect_br_btn)

func _on_connect_tdm_pressed() -> void:
	start_online_game(Game.GAME_TYPES.TEAM_DEATH_MATCH, connect_tdm_btn)

func _on_connect_dm_pressed() -> void:
	start_online_game(Game.GAME_TYPES.DEATH_MATCH, connect_dm_btn)
