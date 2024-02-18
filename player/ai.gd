extends Node3D

const DAMAGE_FREQUENCY_MIN = 250
const DAMAGE_FREQUENCY_MAX = 1500
const RANGE = 400

@onready var player: Player = $".."
@onready var input_dir: Vector2 = Vector2(randf_range(-1, 1), randf_range(-1, 1))
var angry_at = null
var next_hit = 0


func _ready():
	player.global_position.x += randf_range(-400, 400)
	player.global_position.z += randf_range(-400, 400)
	player.held_color = Color(1, 1, 1, 0.3)
	player.held_item = 1
	Game.player_died.connect(on_player_died.bind())
	
# Called every frame. 'delta' is the elapsed time since the previous frame.
func _physics_process(delta):
	player.handle_movement(delta, false, input_dir)
	if player.spawning:
		angry_at = null
	if angry_at != null:
		var enemy = Game.get_player(angry_at)
		if enemy == null:
			return
		player.look_at(enemy.global_position)
		if next_hit < Time.get_ticks_msec():
			print("%d is hurting %d" % [player.peer_id, angry_at])
			if enemy.spawning:
				angry_at = null
				return
			enemy.hurt(2, player.peer_id)
			attack()
	

func _on_timer_timeout():
	input_dir = Vector2(randf_range(-1, 1), randf_range(-1, 1))
	var dir = Vector3(player.global_position.x - input_dir.x, player.global_position.y, player.global_position.z - input_dir.y)
	
	if randi_range(1, 10) == 2 and angry_at == null:
		var targets = Game.players.get_children().filter(func(x): return player.global_position.distance_to(x.global_position) < RANGE)
		if targets.size() > 0:
			angry_at = targets[randi_range(0, targets.size() - 1)].peer_id
			if angry_at == player.peer_id:
				angry_at = null
	elif randi_range(1, 10) == 2 and angry_at == null:
		var homedir = -(player.global_position.normalized())
		input_dir = Vector2(homedir.x + randf_range(-0.05, 0.05), homedir.z + randf_range(-0.05, 0.05))
	elif randi_range(1, 3) == 2:
		angry_at = null

func attack():
	next_hit = Time.get_ticks_msec() + randi_range(DAMAGE_FREQUENCY_MIN, DAMAGE_FREQUENCY_MAX)
	var enemy = Game.get_player(angry_at)
	if enemy == null:
		return
	var dir = (player.global_position - enemy.global_position).normalized()
	input_dir = Vector2(dir.x + randf_range(-0.05, 0.05), dir.z + randf_range(-0.05, 0.05))

func hurt():
	if angry_at == null:
		angry_at = player.last_hit
		attack()
	angry_at = player.last_hit

func on_player_died(dead_id, killer_id):
	# if you died or your target died, go back to normal
	if dead_id == player.peer_id or killer_id == player.peer_id or dead_id == angry_at:
		angry_at = null
		
	if killer_id == player.peer_id:
		player.health = Game.max_health
