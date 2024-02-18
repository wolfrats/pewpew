class_name PlayerController extends Node3D

@export var look_up_max := deg_to_rad(-60)
@export var look_down_max := deg_to_rad(60)

var lock_on_frames: int = 0
var items_visible: Array = []
var item_selected: int = 0

enum PLAYER_STATE {
	IS_LOCKED_IN,
	IS_RHYTHM_GAMING,
	IS_A_NORMIE
}

const GRAVITY = 30.0
const SPEED = 15.0
const JUMP_VELOCITY = 15.0

const LOCK_ON_TIME: int = 120
const LOCK_ON_DECAY: int = 1 #subtracted every frame
const LOCK_ON_SPEED: int = 6 #added when locking, so only LOCK_ON_SPEED - LOCK_ON_DECAY is netted per frame

const DEFAULT_FOV = 88.3
const DEFAULT_VIEW_DISTANCE = 3.0
const DEFAULT_SPEED = 0.4

const ADS_FOV = 70.2
const ADS_VIEW_DISTANCE = 2.0
const ADS_SPEED = 0.2
const MIN_LOCK_DISTANCE = 2
const HURT_DISTANCE = 2

const FULL_COLOR = Color(1, 1, 1, 1)
const TRANSLUCENT_COLOR = Color(1, 1, 1, 0.5)

const OFFSET: Vector3 = Vector3(1, 0, 0)

@onready var player: Player = $".."
@onready var aim_cast: RayCast3D = $AimCast
@onready var ui: PlayerUI = $PlayerUI
@onready var camera: Camera3D = $SpringArm3D/PlayerCamera
@onready var spring_arm: SpringArm3D = $SpringArm3D
var current_state: PLAYER_STATE = PLAYER_STATE.IS_A_NORMIE
var chosen_color: Notes.COLOR = Notes.COLOR.NONE
var hurt_dir = 0
var hurt_time = Vector3.ONE
func _ready():
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED #for release yes
	Game.player_died.connect(on_player_died.bind())
	Game.player_hurt.connect(on_player_hurt.bind())
	$Conductor.finished.connect(song_over.bind())

func _physics_process(_delta):
	
	#if not player.is_on_floor():
		#player.velocity.y -= GRAVITY * delta
		#
	#if Input.is_action_just_pressed("move_jump") and player.is_on_floor():
		#player.velocity.y += JUMP_VELOCITY
#
	#var input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	#var direction = (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	#if direction:
		#player.velocity.x = direction.x * SPEED
		#player.velocity.z = direction.z * SPEED
	#else:
		#player.velocity.x = move_toward(player.velocity.x, 0, SPEED)
		#player.velocity.z = move_toward(player.velocity.z, 0, SPEED)
	#player.sync_rot = rotation_degrees
	#player.sync_pos = global_position
	#player.move_and_slide()
	if $HurtArrow.visible:
		$HurtArrow.scale = hurt_time
		$HurtArrow.global_rotation = Vector3(-PI/2, hurt_dir + PI, 0)
		$HurtArrow.global_position.y = player.global_position.y
		$HurtArrow.position.x = sin(hurt_dir - player.global_rotation.y) * HURT_DISTANCE
		$HurtArrow.position.z = cos(hurt_dir - player.global_rotation.y) * HURT_DISTANCE
		$HurtArrow.scale = hurt_time
		hurt_time *= 0.95
		if hurt_time.x < 0.1:
			$HurtArrow.visible = false
			
	get_tree().call_group("items", "hide_label")
	
	if current_state == PLAYER_STATE.IS_A_NORMIE and $Conductor.playing:
		$Conductor.stop()
		
	if current_state != PLAYER_STATE.IS_LOCKED_IN:
		lock_on_frames = max(lock_on_frames - LOCK_ON_DECAY, 0)
	
	if Input.is_action_pressed("ads") and player.held_item > 0:
		spring_arm.spring_length = lerpf(spring_arm.spring_length, ADS_VIEW_DISTANCE, ADS_SPEED)
		camera.fov = lerpf(camera.fov, ADS_FOV, ADS_SPEED)
	else:
		spring_arm.spring_length = lerpf(spring_arm.spring_length, DEFAULT_VIEW_DISTANCE, DEFAULT_SPEED)
		camera.fov = lerpf(camera.fov, DEFAULT_FOV, DEFAULT_SPEED)
	if current_state == PLAYER_STATE.IS_LOCKED_IN || current_state == PLAYER_STATE.IS_RHYTHM_GAMING and ui.target.global_position.distance_to(player.global_position) > MIN_LOCK_DISTANCE:
		player.look_at(ui.target.global_position + (player.global_position - camera.global_position))
	if current_state != PLAYER_STATE.IS_LOCKED_IN:
		lock_on_frames = max(lock_on_frames - LOCK_ON_DECAY, 0)

	var raycast_target = aim_cast.get_collider()
	if (raycast_target == null or raycast_target is Terrain3D) and items_visible.size() > item_selected:
		raycast_target = items_visible[item_selected]
	


	match raycast_target:
		var r when r is Item:
			change_reticule_color(ui.RETICULE_COLOR["ITEM"])
			raycast_target.show_label()
			if Input.is_action_just_pressed(&"pick_up") and not raycast_target.taken:
				Game.pickup.rpc(raycast_target.item_id)
				player.held_item = raycast_target.item_id
				player.held_color = raycast_target.skin
		var r when r is Player:
			if not current_state == PLAYER_STATE.IS_RHYTHM_GAMING:
				if Input.is_action_pressed(&"ads") and player.held_item > 0:
					lock_on_frames = min(lock_on_frames + LOCK_ON_SPEED, LOCK_ON_TIME)
				change_reticule_color(ui.RETICULE_COLOR["ENEMY" if lock_on_frames < LOCK_ON_TIME else "LOCK"])
				if lock_on_frames >= LOCK_ON_TIME && Input.is_action_pressed(&"ads"):
					current_state = PLAYER_STATE.IS_LOCKED_IN
				elif Input.is_action_just_released(&"ads"):
					current_state = PLAYER_STATE.IS_A_NORMIE
				ui.target = r
		_: 
			change_reticule_color(ui.RETICULE_COLOR["DEFAULT"])
			if current_state != PLAYER_STATE.IS_RHYTHM_GAMING:
				current_state = PLAYER_STATE.IS_A_NORMIE

	$PlayerUI/RhythmReticule/Red.self_modulate = FULL_COLOR if chosen_color == Notes.COLOR.RED else TRANSLUCENT_COLOR
	$PlayerUI/RhythmReticule/Blue.self_modulate = FULL_COLOR if chosen_color == Notes.COLOR.BLUE else TRANSLUCENT_COLOR
	$PlayerUI/RhythmReticule/Green.self_modulate = FULL_COLOR if chosen_color == Notes.COLOR.GREEN else TRANSLUCENT_COLOR
	$PlayerUI/RhythmReticule/Yellow.self_modulate = FULL_COLOR if chosen_color == Notes.COLOR.YELLOW else TRANSLUCENT_COLOR

func change_reticule_color(color: Color):
	ui.reticule.color = color

func _input(event):
	if event.is_action_pressed(&"cycle_selection"):
		item_selected += 1
		if item_selected >= items_visible.size():
			item_selected = 0
	if event is InputEventMouseMotion and Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		if current_state == PLAYER_STATE.IS_A_NORMIE:
			player.rotation.y += event.relative.x * -0.005
			player.rotation.x = clamp(player.rotation.x + event.relative.y * -0.005, look_up_max, look_down_max)
		if event.relative.x > 0 and event.relative.y < 0:
			chosen_color = Notes.COLOR.BLUE
		if event.relative.x < 0 and event.relative.y < 0:
			chosen_color = Notes.COLOR.RED
		if event.relative.x > 0 and event.relative.y > 0:
			chosen_color = Notes.COLOR.YELLOW
		if event.relative.x < 0 and event.relative.y > 0:
			chosen_color = Notes.COLOR.GREEN
	if event.is_action_pressed(&"shoot"):
		var hit_state = $PlayerUI/RhythmReticule/Notes.try_hit(chosen_color)
		if hit_state == Notes.NOTE_STATE.MISS:
			#animate the reticule wing of the chosen color
			ui.you_effed_it(chosen_color)
			pass
		if hit_state != Notes.NOTE_STATE.MISS and ui.target != null and player.held_item > 0:
			var guitar = Game.get_item(player.held_item)
			var damage = guitar.base_damage
			match hit_state:
				Notes.NOTE_STATE.PERFECT:
					damage *= guitar.perfect_multiplier
				Notes.NOTE_STATE.GOOD:
					damage *= 1
				_:
					damage *= guitar.bad_multiplier
			ui.target.hurt(damage)
	if event.is_action_released(&"ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE else Input.MOUSE_MODE_VISIBLE
	if event.is_action_pressed(&"rhythm_game") and current_state == PLAYER_STATE.IS_RHYTHM_GAMING:
		$Conductor.fade()
		player.health *= 0.8
		current_state = PLAYER_STATE.IS_A_NORMIE
	if event.is_action_pressed(&"rhythm_game") && current_state == PLAYER_STATE.IS_LOCKED_IN:
		current_state = PLAYER_STATE.IS_RHYTHM_GAMING
		lock_on_frames = 0
		$PlayerUI/RhythmReticule/Notes.restart()


func _on_view_cast_body_entered(body):
	if not items_visible.has(body):
		items_visible.append(body)

func _on_view_cast_body_exited(body):
	items_visible.pop_at(items_visible.find(body))

func on_player_died(dead_id, killer_id):
	# if you died or your target died, go back to normal
	if (ui.target != null and dead_id == ui.target.peer_id) or dead_id == player.peer_id:
		current_state = PLAYER_STATE.IS_A_NORMIE
		$Conductor.fade()
		
	if killer_id == player.peer_id:
		player.health = Game.max_health

func on_player_hurt(pid, from):
	# if you died or your target died, go back to normal
	if pid != player.peer_id:
		return
		
	var enemy = Game.get_player(from)
	if enemy == null: 
		return
		
	$HurtArrow.visible = true
	$HurtArrow.scale = Vector3.ONE
	hurt_time = Vector3.ONE
	hurt_dir= Vector2(player.global_position.z, player.global_position.x).angle_to_point(Vector2(enemy.global_position.z, enemy.global_position.x))
	$HurtArrow.global_rotation = Vector3(-PI/2, hurt_dir + PI, 0)
	$HurtArrow.position.x = sin(hurt_dir - player.global_rotation.y) * HURT_DISTANCE
	$HurtArrow.position.z = cos(hurt_dir - player.global_rotation.y) * HURT_DISTANCE

func song_over():
	player.health = -1
