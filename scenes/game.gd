# Autoloaded script/singleton
# Added to the root location
# Manages game states
extends Node

const PORT : int = 13370
const IP_ADDRESS: String = "127.0.0.1"

@onready var main : Node = get_tree().root.get_node("Main")
@onready var players : Node = main.get_node("Players")
@onready var pickup_key = InputMap.action_get_events(&"pick_up")[0].as_text().replace(" (Physical)", "")

@onready var RED_NOTE = preload("res://notes/note_material.tres").duplicate()
@onready var BLUE_NOTE = preload("res://notes/note_material.tres").duplicate()
@onready var GREEN_NOTE = preload("res://notes/note_material.tres").duplicate()
@onready var YELLOW_NOTE = preload("res://notes/note_material.tres").duplicate()

var menu : Control = null
var map : Node = null
var player_name : String = ""
var curr_item_id = 0



func _ready():
	menu = preload("res://scenes/menu.tscn").instantiate()
	main.add_child(menu)
	
	RED_NOTE.set("shader_parameter/replace_0", Color(1, 0, 0, 0.9))
	BLUE_NOTE.set("shader_parameter/replace_0", Color(0, 0, 1, 0.9))
	GREEN_NOTE.set("shader_parameter/replace_0", Color(0, 1, 0, 0.9))
	YELLOW_NOTE.set("shader_parameter/replace_0", Color(1, 1, 0, 0.9))
	
	# if multiplayer.is_server():
	multiplayer.peer_connected.connect(spawn_player)
	multiplayer.peer_disconnected.connect(remove_player)

func load_map():
	# Free old stuff.
	if map != null:
		map.queue_free()
	if menu != null:
		menu.queue_free()
	
	# Spawn map.
	map = preload("res://scenes/map.tscn").instantiate()
	main.add_child(map)
	
	if not multiplayer.is_server(): #do not spawn a player for the server
		var me = spawn_player(multiplayer.get_unique_id())
		me.peer_name = player_name

func spawn_player(id: int):
	if id == 1: #do not spawn a player for the server
		return
	var player = preload("res://player/player.tscn").instantiate()
	player.peer_id = id
	players.add_child(player, true)
	return player

func remove_player(id: int):
	if not players.has_node(str(id)):
		return
	players.get_node(str(id)).queue_free()
	
func get_player_name(id: int) -> String:
	if not players.has_node(str(id)):
		return ""
	return players.get_node(str(id)).peer_name

func new_item_id():
	curr_item_id += 1
	return curr_item_id

@rpc("call_remote", "any_peer", "reliable")
func pickup(item_id):
	var path = "Items/%s" % str(item_id)
	print("killing %s" % path)
	if not map.has_node(path):
		return
	map.get_node(path).taken = true
	
@rpc("call_remote", "any_peer", "unreliable")
func hurt_player(id: int, damage: float):
	if not players.has_node(str(id)):
		return
	players.get_node(str(id)).health -= damage
