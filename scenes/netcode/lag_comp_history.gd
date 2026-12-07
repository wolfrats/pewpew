class_name LagCompHistory
extends RefCounted

# Server-side ring buffer of recent player & vehicle poses for lag-compensated
# hitscan/railgun/tesla hit validation without mutating PhysicsServer3D state.

const MAX_HISTORY_SEC: float = 0.70
const MAX_REWIND_SEC: float = 0.35
const PLAYER_CAPSULE_RADIUS: float = 0.58 # Slightly generous vs 0.50 visual capsule for crisp online hitreg
const PLAYER_HALF_SEG: float = 0.52       # Capsule segment spans [y - 0.52, y + 0.52], total height ~2.2m

var _frames: Array[Dictionary] = []

func clear() -> void:
	_frames.clear()

func record_frame(server_time: float, players_node: Node, vehicles_list: Array) -> void:
	var p_map: Dictionary = {}
	if players_node != null:
		for node in players_node.get_children():
			if node is Player:
				var p: Player = node
				if not p.dead and not p.spawning and not p.in_vehicle:
					p_map[p.peer_id] = p.global_position

	var v_map: Dictionary = {}
	for node in vehicles_list:
		if node is Vehicle:
			var v: Vehicle = node
			if not v.destroyed:
				v_map[v.vehicle_id] = {
					"pos": v.global_position,
					"yaw": v.rotation.y,
					"size": v.spec.get("body_size", Vector3(2.8, 1.5, 4.4)),
				}

	_frames.append({
		"time": server_time,
		"players": p_map,
		"vehicles": v_map,
	})

	var cutoff := server_time - MAX_HISTORY_SEC
	while _frames.size() > 2 and float(_frames[0]["time"]) < cutoff:
		_frames.remove_at(0)

# Samples a rewound player position at `target_time` (falls back to current position if unavailable).
func sample_player_pos(pid: int, target_time: float, fallback_pos: Vector3) -> Vector3:
	if _frames.is_empty():
		return fallback_pos
	var oldest: Dictionary = _frames[0]
	var newest: Dictionary = _frames[_frames.size() - 1]
	if target_time <= float(oldest["time"]):
		return oldest["players"].get(pid, fallback_pos)
	if target_time >= float(newest["time"]):
		return newest["players"].get(pid, fallback_pos)

	for i in range(_frames.size() - 1):
		var f0: Dictionary = _frames[i]
		var f1: Dictionary = _frames[i + 1]
		var t0 := float(f0["time"])
		var t1 := float(f1["time"])
		if target_time >= t0 and target_time <= t1:
			var has0: bool = f0["players"].has(pid)
			var has1: bool = f1["players"].has(pid)
			if has0 and has1:
				var p0: Vector3 = f0["players"][pid]
				var p1: Vector3 = f1["players"][pid]
				if p0.distance_squared_to(p1) > 400.0:
					return p1
				var alpha := clampf((target_time - t0) / maxf(t1 - t0, 0.0001), 0.0, 1.0)
				return p0.lerp(p1, alpha)
			elif has1:
				return f1["players"][pid]
			elif has0:
				return f0["players"][pid]
			return fallback_pos
	return fallback_pos

# Samples a rewound vehicle pose {pos, yaw, size} at `target_time`.
func sample_vehicle_pose(vid: int, target_time: float, fallback_pos: Vector3, fallback_yaw: float, fallback_size: Vector3) -> Dictionary:
	var fallback := {"pos": fallback_pos, "yaw": fallback_yaw, "size": fallback_size}
	if _frames.is_empty():
		return fallback
	var oldest: Dictionary = _frames[0]
	var newest: Dictionary = _frames[_frames.size() - 1]
	if target_time <= float(oldest["time"]):
		return oldest["vehicles"].get(vid, fallback)
	if target_time >= float(newest["time"]):
		return newest["vehicles"].get(vid, fallback)

	for i in range(_frames.size() - 1):
		var f0: Dictionary = _frames[i]
		var f1: Dictionary = _frames[i + 1]
		var t0 := float(f0["time"])
		var t1 := float(f1["time"])
		if target_time >= t0 and target_time <= t1:
			var has0: bool = f0["vehicles"].has(vid)
			var has1: bool = f1["vehicles"].has(vid)
			if has0 and has1:
				var d0: Dictionary = f0["vehicles"][vid]
				var d1: Dictionary = f1["vehicles"][vid]
				var p0: Vector3 = d0["pos"]
				var p1: Vector3 = d1["pos"]
				if p0.distance_squared_to(p1) > 400.0:
					return d1
				var alpha := clampf((target_time - t0) / maxf(t1 - t0, 0.0001), 0.0, 1.0)
				return {
					"pos": p0.lerp(p1, alpha),
					"yaw": lerp_angle(float(d0["yaw"]), float(d1["yaw"]), alpha),
					"size": d1["size"],
				}
			elif has1:
				return f1["vehicles"][vid]
			elif has0:
				return f0["vehicles"][vid]
			return fallback
	return fallback

# Exact ray-vs-vertical-capsule test. Returns distance `t` along ray (or -1.0 if no hit).
static func intersect_ray_player_capsule(ray_origin: Vector3, ray_dir: Vector3, max_dist: float, player_pos: Vector3, radius: float = PLAYER_CAPSULE_RADIUS) -> Dictionary:
	var seg_a := player_pos + Vector3(0.0, -PLAYER_HALF_SEG, 0.0)
	var seg_b := player_pos + Vector3(0.0, PLAYER_HALF_SEG, 0.0)
	var r2 := radius * radius

	# Check closest point between ray segment [origin, origin + dir * max_dist] and vertical capsule axis [seg_a, seg_b]
	var u := ray_dir * max_dist
	var v := seg_b - seg_a
	var w := ray_origin - seg_a
	var a := u.dot(u)
	var b := u.dot(v)
	var c := v.dot(v)
	var d := u.dot(w)
	var e := v.dot(w)
	var denom := a * c - b * b

	var sc := 0.0
	var tc := 0.0
	if denom < 0.00001:
		tc = clampf(e / maxf(c, 0.00001), 0.0, 1.0)
		sc = clampf((b * tc - d) / maxf(a, 0.00001), 0.0, 1.0)
	else:
		sc = clampf((b * e - c * d) / denom, 0.0, 1.0)
		tc = (a * e - b * d) / denom
		if tc < 0.0:
			tc = 0.0
			sc = clampf(-d / maxf(a, 0.00001), 0.0, 1.0)
		elif tc > 1.0:
			tc = 1.0
			sc = clampf((b - d) / maxf(a, 0.00001), 0.0, 1.0)

	var closest_ray := ray_origin + u * sc
	var closest_seg := seg_a + v * tc
	var diff := closest_ray - closest_seg
	var dist_sq := diff.length_squared()
	if dist_sq > r2:
		return {}

	# Pull hit point back to entry surface of capsule
	var pullback := sqrt(maxf(r2 - dist_sq, 0.0))
	var hit_dist := maxf(sc * max_dist - pullback, 0.0)
	var hit_pos := ray_origin + ray_dir * hit_dist
	var hit_normal := (hit_pos - closest_seg).normalized()
	if hit_normal.length_squared() < 0.01:
		hit_normal = -ray_dir
	var is_headshot := hit_pos.y > player_pos.y + 0.40
	return {
		"dist": hit_dist,
		"position": hit_pos,
		"normal": hit_normal,
		"is_headshot": is_headshot,
	}

# Exact ray-vs-oriented-bounding-box test for rewound vehicles.
static func intersect_ray_vehicle_obb(ray_origin: Vector3, ray_dir: Vector3, max_dist: float, veh_pos: Vector3, veh_yaw: float, body_size: Vector3) -> Dictionary:
	var inv_basis := Basis(Vector3.UP, -veh_yaw)
	var box_center := veh_pos + Vector3(0.0, body_size.y * 0.5 + 0.12, 0.0)
	var local_origin := inv_basis * (ray_origin - box_center)
	var local_dir := inv_basis * ray_dir
	var half := body_size * 0.5 + Vector3(0.22, 0.22, 0.22) # Slight margin for turret/wheels

	var tmin := 0.0
	var tmax := max_dist
	var hit_normal_local := Vector3.UP

	for axis in range(3):
		var o_val: float = local_origin[axis]
		var d_val: float = local_dir[axis]
		var h_val: float = half[axis]
		if absf(d_val) < 0.00001:
			if o_val < -h_val or o_val > h_val:
				return {}
		else:
			var inv_d := 1.0 / d_val
			var t1 := (-h_val - o_val) * inv_d
			var t2 := (h_val - o_val) * inv_d
			var n_sign := -1.0
			if t1 > t2:
				var tmp := t1
				t1 = t2
				t2 = tmp
				n_sign = 1.0
			if t1 > tmin:
				tmin = t1
				hit_normal_local = Vector3.ZERO
				hit_normal_local[axis] = n_sign
			tmax = minf(tmax, t2)
			if tmin > tmax:
				return {}

	var hit_pos := ray_origin + ray_dir * tmin
	var world_normal := Basis(Vector3.UP, veh_yaw) * hit_normal_local
	return {
		"dist": tmin,
		"position": hit_pos,
		"normal": world_normal.normalized(),
	}
