class_name NetInterpBuffer
extends RefCounted

# Jitter-adaptive snapshot interpolation buffer with bounded dead-reckoning
# and proper angle-wrapped yaw interpolation for smooth remote players & vehicles.

const MAX_SNAPSHOTS: int = 16
const SNAP_TELEPORT_DIST_SQ: float = 22.0 * 22.0
const MAX_EXTRAPOLATION_SEC: float = 0.14
const MIN_INTERP_DELAY: float = 0.065
const MAX_INTERP_DELAY: float = 0.22

var _snapshots: Array[Dictionary] = []
var _has_seq: bool = false
var _last_seq: int = 0
var _interp_delay: float = 0.09
var _last_recv_local: float = 0.0
var _avg_interval: float = 0.05
var _jitter: float = 0.01

func clear() -> void:
	_snapshots.clear()
	_has_seq = false
	_last_seq = 0

func has_data() -> bool:
	return not _snapshots.is_empty()

func get_interp_delay() -> float:
	return _interp_delay

func reset_to(pos: Vector3, yaw: float, pitch: float = 0.0, tyaw: float = 0.0, tpitch: float = 0.0) -> void:
	clear()
	var now := Time.get_ticks_msec() / 1000.0
	_snapshots.append({
		"time": now,
		"pos": pos,
		"vel": Vector3.ZERO,
		"yaw": yaw,
		"pitch": pitch,
		"tyaw": tyaw,
		"tpitch": tpitch,
	})

func push_snapshot(seq: int, server_time: float, pos: Vector3, vel: Vector3, yaw: float, pitch: float = 0.0, tyaw: float = 0.0, tpitch: float = 0.0) -> void:
	if not NetCodec.is_vec3_finite(pos):
		return
	if _has_seq and not NetCodec.is_seq_newer(seq, _last_seq):
		return
	_has_seq = true
	_last_seq = seq

	var now_local := Time.get_ticks_msec() / 1000.0
	if _last_recv_local > 0.0:
		var dt := now_local - _last_recv_local
		if dt > 0.005 and dt < 0.5:
			var err := absf(dt - _avg_interval)
			_avg_interval = lerpf(_avg_interval, dt, 0.12)
			_jitter = lerpf(_jitter, err, 0.15)
			var target_delay := clampf(_avg_interval * 1.7 + _jitter * 2.0, MIN_INTERP_DELAY, MAX_INTERP_DELAY)
			_interp_delay = lerpf(_interp_delay, target_delay, 0.1)
	_last_recv_local = now_local

	# Use local arrival time blended with server_time deltas so clock skew doesn't break interpolation
	var snap_time := server_time
	if not _snapshots.is_empty():
		var prev: Dictionary = _snapshots[_snapshots.size() - 1]
		# Teleport detection (e.g., respawn across map): flush old trail immediately
		if prev["pos"].distance_squared_to(pos) > SNAP_TELEPORT_DIST_SQ:
			_snapshots.clear()
		elif snap_time <= float(prev["time"]):
			snap_time = float(prev["time"]) + 0.001

	_snapshots.append({
		"time": snap_time,
		"pos": pos,
		"vel": vel,
		"yaw": yaw,
		"pitch": pitch,
		"tyaw": tyaw,
		"tpitch": tpitch,
	})
	while _snapshots.size() > MAX_SNAPSHOTS:
		_snapshots.remove_at(0)

# Samples the interpolated state at `render_server_time = estimated_server_time - _interp_delay`.
func sample(estimated_server_time: float) -> Dictionary:
	var count := _snapshots.size()
	if count == 0:
		return {}
	if count == 1:
		var only: Dictionary = _snapshots[0]
		return {
			"pos": only["pos"],
			"vel": only["vel"],
			"yaw": only["yaw"],
			"pitch": only["pitch"],
			"tyaw": only["tyaw"],
			"tpitch": only["tpitch"],
			"teleported": false,
		}

	var render_time := estimated_server_time - _interp_delay

	# Drop snapshots older than needed (keep at least one before render_time)
	while _snapshots.size() > 2 and float(_snapshots[1]["time"]) <= render_time:
		_snapshots.remove_at(0)

	count = _snapshots.size()
	var first: Dictionary = _snapshots[0]
	var last: Dictionary = _snapshots[count - 1]

	# Render time before oldest buffered snapshot
	if render_time <= float(first["time"]):
		return {
			"pos": first["pos"],
			"vel": first["vel"],
			"yaw": first["yaw"],
			"pitch": first["pitch"],
			"tyaw": first["tyaw"],
			"tpitch": first["tpitch"],
			"teleported": false,
		}

	# Render time ahead of newest snapshot -> bounded dead-reckoning extrapolation
	if render_time >= float(last["time"]):
		var extra := minf(render_time - float(last["time"]), MAX_EXTRAPOLATION_SEC)
		# Damp extrapolation smoothly so brief packet stalls don't overshoot into walls
		var damp := 1.0 - (extra / (MAX_EXTRAPOLATION_SEC * 2.0))
		var vel: Vector3 = last["vel"]
		return {
			"pos": last["pos"] + vel * (extra * damp),
			"vel": vel,
			"yaw": last["yaw"],
			"pitch": last["pitch"],
			"tyaw": last["tyaw"],
			"tpitch": last["tpitch"],
			"teleported": false,
		}

	# Find bracketing snapshots [s0, s1]
	for i in range(count - 1):
		var s0: Dictionary = _snapshots[i]
		var s1: Dictionary = _snapshots[i + 1]
		var t0: float = float(s0["time"])
		var t1: float = float(s1["time"])
		if render_time >= t0 and render_time <= t1:
			var span := maxf(t1 - t0, 0.0001)
			var alpha := clampf((render_time - t0) / span, 0.0, 1.0)
			# Cubic Hermite spline for smooth curved motion using endpoint velocities
			var p0: Vector3 = s0["pos"]
			var p1: Vector3 = s1["pos"]
			var m0: Vector3 = s0["vel"] * span
			var m1: Vector3 = s1["vel"] * span
			var pos := _hermite(p0, p1, m0, m1, alpha)
			# Guard against wild overshoot if velocity spiked on a sudden stop/turn
			var lin_pos := p0.lerp(p1, alpha)
			if pos.distance_squared_to(lin_pos) > 4.0:
				pos = lin_pos
			return {
				"pos": pos,
				"vel": (s0["vel"] as Vector3).lerp(s1["vel"], alpha),
				"yaw": lerp_angle(float(s0["yaw"]), float(s1["yaw"]), alpha),
				"pitch": lerpf(float(s0["pitch"]), float(s1["pitch"]), alpha),
				"tyaw": lerp_angle(float(s0["tyaw"]), float(s1["tyaw"]), alpha),
				"tpitch": lerpf(float(s0["tpitch"]), float(s1["tpitch"]), alpha),
				"teleported": false,
			}

	return {
		"pos": last["pos"],
		"vel": last["vel"],
		"yaw": last["yaw"],
		"pitch": last["pitch"],
		"tyaw": last["tyaw"],
		"tpitch": last["tpitch"],
		"teleported": false,
	}

static func _hermite(p0: Vector3, p1: Vector3, m0: Vector3, m1: Vector3, t: float) -> Vector3:
	var t2 := t * t
	var t3 := t2 * t
	var h00 := 2.0 * t3 - 3.0 * t2 + 1.0
	var h10 := t3 - 2.0 * t2 + t
	var h01 := -2.0 * t3 + 3.0 * t2
	var h11 := t3 - t2
	return p0 * h00 + m0 * h10 + p1 * h01 + m1 * h11
