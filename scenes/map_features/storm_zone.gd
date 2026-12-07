class_name StormZone
extends Node3D

# Server-authoritative shrinking Battle Royale Energy Storm with visual glowing
# cylinder wall, target next-zone beacon ring, and smooth client prediction.

const PHASES: Array[Dictionary] = [
	{"wait": 20.0, "shrink": 24.0, "radius_mult": 0.72, "dps": 4.0},
	{"wait": 15.0, "shrink": 22.0, "radius_mult": 0.44, "dps": 8.0},
	{"wait": 12.0, "shrink": 18.0, "radius_mult": 0.22, "dps": 14.0},
	{"wait": 10.0, "shrink": 15.0, "radius_mult": 0.08, "dps": 22.0},
	{"wait": 8.0,  "shrink": 14.0, "radius_mult": 0.0,  "dps": 32.0},
]

const DAMAGE_TICK_INTERVAL: float = 1.0
const WALL_HEIGHT: float = 280.0

var active: bool = false
var phase_index: int = 0
var is_shrinking: bool = false
var phase_timer: float = 20.0
var phase_duration: float = 20.0

var current_center: Vector3 = Vector3.ZERO
var current_radius: float = 180.0
var start_center: Vector3 = Vector3.ZERO
var start_radius: float = 180.0
var next_center: Vector3 = Vector3.ZERO
var next_radius: float = 120.0
var current_dps: float = 4.0

var _base_center: Vector3 = Vector3.ZERO
var _base_radius: float = 155.0
var _damage_tick_timer: float = 0.0
var _wall_mesh: MeshInstance3D = null
var _ring_mesh: MeshInstance3D = null
var _next_ring_mesh: MeshInstance3D = null

func setup(arena_center: Vector3, arena_radius: float) -> void:
	name = "StormZone"
	_base_center = Vector3(arena_center.x, 0.0, arena_center.z)
	_base_radius = maxf(arena_radius, 40.0)
	_reset_internal()

func _ready() -> void:
	_build_visuals()
	_update_visual_transforms()

func _reset_internal() -> void:
	active = true
	phase_index = 0
	is_shrinking = false
	current_center = _base_center
	current_radius = _base_radius * 1.18
	start_center = current_center
	start_radius = current_radius
	_damage_tick_timer = 0.0

	var p0: Dictionary = PHASES[0]
	phase_duration = float(p0["wait"])
	phase_timer = phase_duration
	current_dps = float(p0["dps"])
	next_radius = _base_radius * float(p0["radius_mult"])
	next_center = _pick_next_center(current_center, current_radius, next_radius)

func reset_storm() -> void:
	_reset_internal()
	_update_visual_transforms()
	if Game.is_match_authority() and not Game.is_offline_solo:
		Game.server_broadcast_storm_state(serialize_state())

func _pick_next_center(from_center: Vector3, from_rad: float, to_rad: float) -> Vector3:
	if to_rad <= 1.0:
		return from_center
	var max_shift := maxf((from_rad - to_rad) * 0.55, 0.0)
	if max_shift < 2.0:
		return from_center
	var ang := randf() * TAU
	var dist := randf_range(0.0, max_shift)
	return Vector3(from_center.x + cos(ang) * dist, 0.0, from_center.z + sin(ang) * dist)

func serialize_state() -> Dictionary:
	return {
		"active": active,
		"phase_index": phase_index,
		"is_shrinking": is_shrinking,
		"phase_timer": phase_timer,
		"phase_duration": phase_duration,
		"current_center": current_center,
		"current_radius": current_radius,
		"start_center": start_center,
		"start_radius": start_radius,
		"next_center": next_center,
		"next_radius": next_radius,
		"current_dps": current_dps,
	}

func apply_state(data: Dictionary) -> void:
	if data.is_empty():
		return
	active = bool(data.get("active", true))
	phase_index = int(data.get("phase_index", 0))
	is_shrinking = bool(data.get("is_shrinking", false))
	phase_timer = float(data.get("phase_timer", 20.0))
	phase_duration = maxf(float(data.get("phase_duration", 20.0)), 0.01)
	current_center = data.get("current_center", _base_center)
	current_radius = float(data.get("current_radius", _base_radius))
	start_center = data.get("start_center", current_center)
	start_radius = float(data.get("start_radius", current_radius))
	next_center = data.get("next_center", current_center)
	next_radius = float(data.get("next_radius", current_radius * 0.7))
	current_dps = float(data.get("current_dps", 4.0))
	_update_visual_transforms()

func is_point_in_storm(pos: Vector3) -> bool:
	if not active:
		return false
	var dx := pos.x - current_center.x
	var dz := pos.z - current_center.z
	return (dx * dx + dz * dz) > (current_radius * current_radius)

func get_distance_to_safe(pos: Vector3) -> float:
	if not active:
		return 0.0
	var dx := pos.x - current_center.x
	var dz := pos.z - current_center.z
	return maxf(sqrt(dx * dx + dz * dz) - current_radius, 0.0)

func _build_visuals() -> void:
	if DisplayServer.get_name() == "headless":
		return

	# 1. Translucent animated energy cylinder storm wall (open-ended, visible from inside & outside)
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = WALL_HEIGHT
	cyl.radial_segments = 48
	cyl.rings = 1
	cyl.cap_top = false
	cyl.cap_bottom = false

	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform vec4 wall_color : source_color = vec4(0.68, 0.14, 0.98, 0.34);
uniform vec4 edge_color : source_color = vec4(0.95, 0.35, 1.0, 0.75);
void fragment() {
	float scan = sin(UV.y * 120.0 - TIME * 4.5) * 0.5 + 0.5;
	float diag = sin((UV.x * 96.0 + UV.y * 40.0) - TIME * 2.4) * 0.5 + 0.5;
	float band = smoothstep(0.65, 1.0, scan) * 0.35 + smoothstep(0.75, 1.0, diag) * 0.25;
	float fres = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.2);
	vec3 col = mix(wall_color.rgb, edge_color.rgb, clamp(band + fres * 0.7, 0.0, 1.0));
	float alpha = clamp(wall_color.a + band * 0.25 + fres * 0.28, 0.14, 0.78);
	ALBEDO = col * 1.4;
	ALPHA = alpha;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh

	_wall_mesh = MeshInstance3D.new()
	_wall_mesh.name = "StormWall"
	_wall_mesh.mesh = cyl
	_wall_mesh.material_override = mat
	_wall_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wall_mesh)

	# 2. Bright glowing ring along the ground perimeter of current storm wall
	var ring := CylinderMesh.new()
	ring.top_radius = 1.0
	ring.bottom_radius = 1.0
	ring.height = 1.6
	ring.radial_segments = 48
	ring.cap_top = false
	ring.cap_bottom = false
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.albedo_color = Color(0.96, 0.32, 1.0, 0.85)
	_ring_mesh = MeshInstance3D.new()
	_ring_mesh.name = "StormBaseRing"
	_ring_mesh.mesh = ring
	_ring_mesh.material_override = rmat
	_ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring_mesh)

	# 3. Subtle cyan beacon ring showing the NEXT safe zone boundary
	var next_ring := CylinderMesh.new()
	next_ring.top_radius = 1.0
	next_ring.bottom_radius = 1.0
	next_ring.height = 18.0
	next_ring.radial_segments = 40
	next_ring.cap_top = false
	next_ring.cap_bottom = false
	var nmat := StandardMaterial3D.new()
	nmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	nmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	nmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	nmat.albedo_color = Color(0.25, 0.92, 1.0, 0.16)
	_next_ring_mesh = MeshInstance3D.new()
	_next_ring_mesh.name = "NextSafeRing"
	_next_ring_mesh.mesh = next_ring
	_next_ring_mesh.material_override = nmat
	_next_ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_next_ring_mesh)

func _update_visual_transforms() -> void:
	if _wall_mesh == null:
		return
	var r := maxf(current_radius, 0.05)
	var ground_y := Game.get_terrain_height(current_center)
	_wall_mesh.visible = active and current_radius > 0.1
	_wall_mesh.global_position = Vector3(current_center.x, ground_y + WALL_HEIGHT * 0.35, current_center.z)
	_wall_mesh.scale = Vector3(r, 1.0, r)

	_ring_mesh.visible = active and current_radius > 0.1
	_ring_mesh.global_position = Vector3(current_center.x, ground_y + 1.2, current_center.z)
	_ring_mesh.scale = Vector3(r, 1.0, r)

	var nr := maxf(next_radius, 0.05)
	var nground_y := Game.get_terrain_height(next_center)
	_next_ring_mesh.visible = active and next_radius > 1.0 and phase_index < PHASES.size()
	_next_ring_mesh.global_position = Vector3(next_center.x, nground_y + 9.0, next_center.z)
	_next_ring_mesh.scale = Vector3(nr, 1.0, nr)

func _physics_process(delta: float) -> void:
	if not active:
		return
	if Game.globalstate != null and Game.globalstate.is_game_over:
		return

	# Advance countdown / shrink interpolation smoothly on both server and clients
	if phase_index < PHASES.size():
		phase_timer = maxf(phase_timer - delta, 0.0)
		if is_shrinking:
			var t := clampf(1.0 - (phase_timer / maxf(phase_duration, 0.01)), 0.0, 1.0)
			current_radius = lerpf(start_radius, next_radius, t)
			current_center = start_center.lerp(next_center, t)

		if Game.is_match_authority() and phase_timer <= 0.0:
			_server_advance_phase()

	_update_visual_transforms()

	# Server-authoritative storm tick damage
	if Game.is_match_authority():
		_damage_tick_timer += delta
		if _damage_tick_timer >= DAMAGE_TICK_INTERVAL:
			_damage_tick_timer = 0.0
			_server_apply_storm_damage()

func _server_advance_phase() -> void:
	if phase_index >= PHASES.size():
		return
	var spec: Dictionary = PHASES[phase_index]
	if not is_shrinking:
		# Begin shrinking toward next_center / next_radius
		is_shrinking = true
		start_center = current_center
		start_radius = current_radius
		phase_duration = float(spec["shrink"])
		phase_timer = phase_duration
		current_dps = float(spec["dps"])
	else:
		# Finish current shrink & queue next phase
		current_center = next_center
		current_radius = next_radius
		is_shrinking = false
		phase_index += 1
		if phase_index < PHASES.size():
			var next_spec: Dictionary = PHASES[phase_index]
			phase_duration = float(next_spec["wait"])
			phase_timer = phase_duration
			current_dps = float(next_spec["dps"])
			next_radius = _base_radius * float(next_spec["radius_mult"])
			next_center = _pick_next_center(current_center, current_radius, next_radius)
		else:
			current_radius = 0.0
			next_radius = 0.0
			phase_timer = 0.0

	if not Game.is_offline_solo:
		Game.server_broadcast_storm_state(serialize_state())

func _server_apply_storm_damage() -> void:
	if Game.players == null or current_dps <= 0.0:
		return
	for node in Game.players.get_children():
		if not (node is Player):
			continue
		var p: Player = node
		if p.dead or p.spawning:
			continue
		if is_point_in_storm(p.global_position):
			var killer_id := p.last_hit if (p.last_hit != 0 and p.last_hit != p.peer_id) else p.peer_id
			Game.server_damage_player(p.peer_id, current_dps, killer_id, "The Storm", false)
