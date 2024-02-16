# Main menu
extends Control
#TODO - have the connect button be two buttons: Death Match and BR.  Depending on which one is hit sets Game.active_game_mode
func _ready():
	if OS.has_feature("dedicated_server"):
		var peer = WebSocketMultiplayerPeer.new()
		print("forming server, result is ", peer.create_server(Game.PORT, "0.0.0.0"))
		multiplayer.multiplayer_peer = peer
		multiplayer.get_unique_id()
		Game.load_map.call_deferred()
	else:
		$VBoxContainer/Name.grab_focus()

func _on_connection_established(_id: int):
	# needed to satisfy
	Game.player_name = $"VBoxContainer/Name".text
	Game.load_map()
	
func _input(event):
	if event.is_action_pressed("ui_text_submit"):
		_on_connect_pressed()


func _on_connect_pressed():
	if !$"VBoxContainer/Name".text.strip_edges():
		$VBoxContainer/ErrorMessage.text = "Name Required!"
		$"VBoxContainer/Name".text = ""
		$VBoxContainer/ErrorMessage.visible = true
		return
	$VBoxContainer/ErrorMessage.visible = false
	var peer = WebSocketMultiplayerPeer.new()
	print(peer.create_client(Game.IP_ADDRESS + ":" + str(Game.PORT)))
	#peer.create_client("localhost", Game.PORT)
	multiplayer.multiplayer_peer = peer
	peer.connect(&"peer_connected", _on_connection_established.bind())
