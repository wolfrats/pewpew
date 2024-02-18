# Main menu
extends Control
#TODO - have the connect button be two buttons: Death Match and BR.  Depending on which one is hit sets Game.active_game_mode

@onready var version = $Version

func _ready():
	if OS.has_feature("dedicated_server"):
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
		$VBoxContainer/Name.grab_focus()
		version.text = "Version %s" % ProjectSettings.get_setting("application/config/version")

func _on_connection_established(_id: int):
	# needed to satisfy
	
	Game.player_name = $"VBoxContainer/Name".text
	# here is where we set can_join_br to false after a timeout
	Game.load_map()
	
#func _input(event):
	#if event.is_action_pressed("ui_text_submit"):
		#_on_connect_br_pressed()

func start_game(mode: Game.GAME_TYPES):
	print(Game.can_start_game)
	print(Game.active_game_type != mode)
	var _other_mode = "Battle Royale" if mode == Game.GAME_TYPES.BATTLE_ROYALE else "Death Match"
	if !$"VBoxContainer/Name".text.strip_edges():
		$VBoxContainer/ErrorMessage.text = "Name Required!"
		$"VBoxContainer/Name".text = ""
		$VBoxContainer/ErrorMessage.visible = true
		return
	#if (!Game.can_start_game and Game.active_game_type != mode):
		#$VBoxContainer/ErrorMessage.text = "Cannot create gamemode of this type.  Server in use for %s." %other_mode
		#$VBoxContainer/ErrorMessage.visible = true
		#return
	#if (Game.active_game_type == Game.GAME_TYPES.BATTLE_ROYALE and Game.can_join_br == false):
		#$VBoxContainer/ErrorMessage.text = "Cannot join Battle Royale game in progress."
		#$VBoxContainer/ErrorMessage.visible = true
		#return
		
	$VBoxContainer/ErrorMessage.visible = false
	Game.active_game_type = mode
	#Game.can_start_game = false
	print(Game.IP_ADDRESS + ":" + str(mode))
	var peer = WebSocketMultiplayerPeer.new()
	var client_tls_options = TLSOptions.client_unsafe()
	print(peer.create_client("wss://" + Game.IP_ADDRESS + ":" + str(mode), client_tls_options))
	#peer.create_client("localhost", Game.PORT)
	multiplayer.multiplayer_peer = peer
	peer.connect(&"peer_connected", _on_connection_established.bind())



func _on_connect_br_pressed():
	start_game(Game.GAME_TYPES.BATTLE_ROYALE)


func _on_connect_dm_pressed():
	start_game(Game.GAME_TYPES.DEATH_MATCH)
