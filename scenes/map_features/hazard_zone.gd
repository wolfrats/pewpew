class_name HazardZone
extends Area3D

@export var box_size: Vector3 = Vector3(40.0, 4.0, 40.0)
@export var damage_per_tick: float = 30.0
@export var tick_interval: float = 0.55
@export var updraft_velocity: Vector3 = Vector3(0.0, 29.0, 0.0)
@export var hazard_label: String = "Molten Lava"
@export var spark_color: Color = Color(1.0, 0.35, 0.06)

var _cooldowns: Dictionary = {}
var _overlapping: Array[Player] = []
var _overlapping_vehicles: Array[Vehicle] = []

func _ready() -> void:
	collision_layer = 0
	collision_mask = 2 | 16
	monitoring = true
	monitorable = false

	var shape := BoxShape3D.new()
	shape.size = box_size
	var col := CollisionShape3D.new()
	col.shape = shape
	add_child(col)

	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

func _on_body_entered(body: Node) -> void:
	if body is Player:
		var p: Player = body
		if not _overlapping.has(p):
			_overlapping.append(p)
		_apply_hazard(p)
	elif body is Vehicle:
		var v: Vehicle = body
		if not _overlapping_vehicles.has(v):
			_overlapping_vehicles.append(v)
		_apply_vehicle_hazard(v)

func _on_body_exited(body: Node) -> void:
	if body is Player:
		_overlapping.erase(body)
	elif body is Vehicle:
		_overlapping_vehicles.erase(body)

func _physics_process(delta: float) -> void:
	if not _cooldowns.is_empty():
		var expired: Array = []
		for k in _cooldowns.keys():
			_cooldowns[k] = float(_cooldowns[k]) - delta
			if _cooldowns[k] <= 0.0:
				expired.append(k)
		for k in expired:
			_cooldowns.erase(k)

	if _overlapping.is_empty() and _overlapping_vehicles.is_empty():
		return

	var valid_list: Array[Player] = []
	for p in _overlapping:
		if is_instance_valid(p):
			valid_list.append(p)
			_apply_hazard(p)
	_overlapping = valid_list

	var valid_vlist: Array[Vehicle] = []
	for v in _overlapping_vehicles:
		if is_instance_valid(v):
			valid_vlist.append(v)
			_apply_vehicle_hazard(v)
	_overlapping_vehicles = valid_vlist

func _apply_hazard(p: Player) -> void:
	if p.dead or p.spawning:
		return
	var id := p.get_instance_id()
	if _cooldowns.has(id):
		return
	_cooldowns[id] = tick_interval

	if p.can_local_simulate():
		var killer_id := p.last_hit if p.last_hit != 0 else p.peer_id
		p.hurt(damage_per_tick, killer_id, hazard_label, false)
		if updraft_velocity.length_squared() > 0.1:
			# Launch upward & nudged back toward arena center so players can scramble onto walkways!
			var to_center := Vector3(-p.global_position.x, 0.0, -p.global_position.z)
			var horiz := to_center.normalized() * 14.0 if to_center.length_squared() > 16.0 else Vector3.ZERO
			p.launch(updraft_velocity + horiz)

	if DisplayServer.get_name() != "headless":
		ShooterVFX.spawn_impact_sparks(get_parent(), p.global_position + Vector3.UP * 0.4, Vector3.UP, spark_color, 10)
		SoundFX.play_3d(get_parent(), "flame", p.global_position, -2.0, 0.1, 90.0)

func _apply_vehicle_hazard(v: Vehicle) -> void:
	if v.destroyed:
		return
	var id := v.get_instance_id()
	if _cooldowns.has(id):
		return
	_cooldowns[id] = tick_interval
	if v.can_local_simulate():
		Game.damage_vehicle.rpc(v.vehicle_id, damage_per_tick * 1.4, v.driver_id, hazard_label)
		if updraft_velocity.length_squared() > 0.1:
			var to_center := Vector3(-v.global_position.x, 0.0, -v.global_position.z)
			var horiz := to_center.normalized() * 14.0 if to_center.length_squared() > 16.0 else Vector3.ZERO
			v.launch(updraft_velocity + horiz)
	if DisplayServer.get_name() != "headless":
		ShooterVFX.spawn_impact_sparks(get_parent(), v.global_position + Vector3.UP * 0.6, Vector3.UP, spark_color, 12)
		SoundFX.play_3d(get_parent(), "flame", v.global_position, -2.0, 0.1, 100.0)
