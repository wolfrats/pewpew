# Autoloaded script/singleton
# Added to the root location
# Manages game states
extends Node

#const PORT : int = 13370
const IP_ADDRESS: String = "127.0.0.1"
const max_health: float = 100
#ammount of kills needed to win death match
const max_score = 30
# how long the server will wait after the first player joins BR before starting in seconds
const game_timer = 20.0
#how many players are allowed in a game (maybe should differentiate between death match and br)
const max_players = 30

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
var can_start_game = true
var can_join_br = true

enum GAME_TYPES {
	BATTLE_ROYALE = 13370,
	DEATH_MATCH = 13371
}


var active_game_type: GAME_TYPES = GAME_TYPES.BATTLE_ROYALE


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
	#we should probably check the length of the array of nodes in the real_player group.  If it's ever 0, that means all real players left and we should kill the game
	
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
	var p = players.get_node(str(id))
	p.health -= damage
	p.last_hit = multiplayer.get_remote_sender_id()

#we're assuming players can only die by other players; no hazards or storm
@rpc("call_remote", "any_peer", "reliable")
func die(dead_id: int, killer_id: int):
	var dead_guy = players.get_node(str(dead_id))
	var killer_score = players.get_node(str(dead_id)).score
	killer_score += 1
	#TODO - add a dead state to the player controller; when in dead state, make their player invisible; set it to true here
	#Other option: have a physics process on the player that turns them invisible if their healh is less than or equal to 0
	match active_game_type:
		GAME_TYPES.DEATH_MATCH:
			#move dead_guy to some other point on the map
			dead_guy.health = max_health
			#set the dead state to false or don't do anything if being visible is dependent on health > 0
			if killer_score >= max_score:
				and_the_winner_is(killer_id)
		GAME_TYPES.BATTLE_ROYALE:
			pass # take dead_guy's camera and attach it to the player who killed them; not sure what to do when that next player dies; culminates in a and_the_winner_is call

func and_the_winner_is(winner_id: int):
	#get all nodes in the real_player group (player_controller) display a win screen for the winner and loss screen for everyone else
	#after x seconds, kick everyone back out to the menu
	pass
