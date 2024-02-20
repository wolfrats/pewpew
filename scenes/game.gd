# Autoloaded script/singleton
# Added to the root location
# Manages game states
extends Node

signal player_died(dead_id, killer_id)
signal player_hurt(hit_id, from_id)

#const PORT : int = 13370
const IP_ADDRESS: String = "ca.johnwesthoff.com"
const max_health: float = 100
#ammount of kills needed to win death match
const max_score = 10
# how long the server will wait after the first player joins BR before starting in seconds
const game_timer = 20.0
#how many players are allowed in a game (maybe should differentiate between death match and br)
const max_players = 30

enum GAME_TYPES {
	BATTLE_ROYALE = 13370,
	DEATH_MATCH = 13371
}

@onready var main : Node = get_tree().root.get_node("Main")
@onready var globalstate : GlobalState = main.get_node("GlobalState")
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
var fresh_load = true
var br_kill_count = 0

var active_game_type: GAME_TYPES = GAME_TYPES.BATTLE_ROYALE

func _ready():
	if main is AudioStreamPlayer:
		return
	menu = preload("res://scenes/menu.tscn").instantiate()
	main.add_child(menu)
	
	RED_NOTE.set("shader_parameter/replace_0", Color(1, 0, 0, 0.9))
	BLUE_NOTE.set("shader_parameter/replace_0", Color(0, 0, 1, 0.9))
	GREEN_NOTE.set("shader_parameter/replace_0", Color(0, 1, 0, 0.9))
	YELLOW_NOTE.set("shader_parameter/replace_0", Color(1, 1, 0, 0.9))
	
	# if multiplayer.is_server():
	multiplayer.peer_connected.connect(spawn_player)
	multiplayer.peer_disconnected.connect(remove_player)
	ChartReader.read_chart_file("res://tracks/track1.chart")

func load_map():
	# Free old stuff.
	if map != null:
		map.free()
		if multiplayer.is_server():
			for p in players.get_children():
				p.free()

	if menu != null:
		menu.queue_free()
	fresh_load = true
	curr_item_id = 0
	br_kill_count = 0
	# Spawn map.
	map = preload("res://scenes/map.tscn").instantiate()
	main.add_child(map)
	
	# spawn bots for all players
	for i in Server.BOT_NAMES.size():
		var bot_id = -4 - i
		var bot = spawn_player(bot_id)
		bot.set_multiplayer_authority(Server.PEER_ID)
		bot.peer_name = Server.BOT_NAMES[i]
		if multiplayer.is_server():
			bot.add_child(preload("res://player/ai.tscn").instantiate())
		
	if not multiplayer.is_server(): #do not spawn a player for the server
		var me = spawn_player(multiplayer.get_unique_id())
		me.peer_name = player_name
	else:
		globalstate.is_game_over = false

func spawn_player(id: int):
	if id == 1: #do not spawn a player for the server
		return
	var player = preload("res://player/player.tscn").instantiate()
	player.peer_id = id
	players.add_child(player, true)
	fresh_load = false
	return player
	
	
@rpc("call_remote", "any_peer", "reliable")
func remove_ai(id: int):
	remove_player(id)

func remove_player(id: int):
	if not players.has_node(str(id)):
		return
	players.get_node(str(id)).queue_free()

	if multiplayer.is_server() and not fresh_load and not multiplayer.get_peers():
		print("RELOADED!")
		load_map()
	
func get_player_name(id: int) -> String:
	if not players.has_node(str(id)):
		return ""
	return players.get_node(str(id)).peer_name

func new_item_id():
	curr_item_id += 1
	return curr_item_id

@rpc("call_remote", "any_peer", "reliable")
func pickup(item_id):
	if not multiplayer.is_server():
		return
		
	var path = "Items/%s" % str(item_id)
	var player_path = str(multiplayer.get_remote_sender_id())
	print("killing %s" % path)
	if not map.has_node(path):
		return
	var item = map.get_node(path)
	item.taken = true
	if players.has_node(player_path):
		var player = players.get_node(player_path)
		if player.held_item > 0:
			var new_item_path = "Items/%s" % str(player.held_item)
			var new_item = map.get_node(new_item_path)
			new_item.taken = false
			new_item.global_position = item.global_position 
			new_item.global_rotation = item.global_rotation
	
@rpc("call_local", "any_peer", "reliable")
func reset():
	for p in players.get_children():
		p.health = -1
		p.score = 0
		p.held_item = 0
		p.last_hit = 0
		
	for i in map.get_node("Items").get_children():
		i.reset()
	
@rpc("call_local", "any_peer", "unreliable")
func hurt_player(id: int, damage: float, from: int):
	if not players.has_node(str(id)):
		return
	var p = players.get_node(str(id))
	if p == null:
		return
	p.health -= damage
	p.last_hit = from
	player_hurt.emit(id, from)
	if id < 0 and multiplayer.is_server():
		p.get_node("AI").hurt()

#we're assuming players can only die by other players; no hazards or storm
@rpc("call_local", "any_peer", "reliable")
func die(dead_id: int, killer_id: int):
	var dead_guy = players.get_node(str(dead_id))
	if killer_id == 0:
		dead_guy.health = max_health
		return
	print("%d: %d killed %d" % [multiplayer.get_unique_id(), killer_id, dead_id])
	var killer = players.get_node(str(killer_id))
	if killer == null or dead_guy == null:
		return
	player_died.emit(dead_id, killer_id)	
	killer.score += 1
	#TODO - add a dead state to the player controller; when in dead state, make their player invisible; set it to true here
	#Other option: have a physics process on the player that turns them invisible if their healh is less than or equal to 0

	match active_game_type:
		GAME_TYPES.DEATH_MATCH:
			#move dead_guy to some other point on the map
			dead_guy.health = max_health
			#set the dead state to false or don't do anything if being visible is dependent on health > 0
			if killer.score >= max_score:
				and_the_winner_is(killer_id)
		GAME_TYPES.BATTLE_ROYALE:
			br_kill_count += 1
			#To take care of cases where the final players kill each other at roughly the same time
			if br_kill_count >= players.get_child_count() - 1:
				and_the_winner_is(killer_id)
			pass # take dead_guy's camera and attach it to the player who killed them; not sure what to do when that next player dies; culminates in a and_the_winner_is call
	if multiplayer.is_server():
		# drop items unless AI
		if dead_guy.held_item > 0 and dead_guy.peer_id > 0:
			var new_item_path = "Items/%s" % str(dead_guy.held_item)
			var new_item = map.get_node(new_item_path)
			new_item.global_position = dead_guy.global_position + Vector3.UP * 20
			new_item.taken = false

func get_item(item_id: int):
	return map.get_node("Items/%s" % str(item_id))

func get_player(pid: int):
	return players.get_node(str(pid))

func and_the_winner_is(_winner_id: int):
	if multiplayer.is_server():
		globalstate.end_game()
