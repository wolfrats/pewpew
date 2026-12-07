class_name NetMetrics
extends RefCounted

# Tracks RTT, jitter, estimated server clock offset, and per-peer anti-spam rate limits.

const PING_INTERVAL: float = 1.0

var local_rtt_sec: float = 0.0
var local_jitter_sec: float = 0.0
var server_time_offset: float = 0.0 # local_time + server_time_offset ~= server_time
var has_clock_sync: bool = false

# Server-side per-peer stats: peer_id -> {rtt_sec, jitter_sec, last_move_seq, last_veh_seq, last_fire_time, last_grenade_time}
var peers: Dictionary = {}

func clear() -> void:
	local_rtt_sec = 0.0
	local_jitter_sec = 0.0
	server_time_offset = 0.0
	has_clock_sync = false
	peers.clear()

func remove_peer(pid: int) -> void:
	peers.erase(pid)

func _ensure_peer(pid: int) -> Dictionary:
	if not peers.has(pid):
		peers[pid] = {
			"rtt_sec": 0.06,
			"jitter_sec": 0.01,
			"has_move_seq": false,
			"last_move_seq": 0,
			"has_veh_seq": false,
			"last_veh_seq": 0,
			"last_fire_time": 0.0,
			"last_grenade_time": 0.0,
			"last_veh_primary_time": 0.0,
			"last_veh_secondary_time": 0.0,
		}
	return peers[pid]

func on_client_pong(sent_local_time: float, server_time: float) -> void:
	var now_local := Time.get_ticks_msec() / 1000.0
	var sample_rtt := clampf(now_local - sent_local_time, 0.0, 2.0)
	var est_offset := (server_time + sample_rtt * 0.5) - now_local

	if not has_clock_sync:
		local_rtt_sec = sample_rtt
		local_jitter_sec = 0.005
		server_time_offset = est_offset
		has_clock_sync = true
	else:
		var rtt_diff := absf(sample_rtt - local_rtt_sec)
		local_jitter_sec = lerpf(local_jitter_sec, rtt_diff, 0.2)
		local_rtt_sec = lerpf(local_rtt_sec, sample_rtt, 0.22)
		# Gently nudge clock offset to avoid sudden jumps in interpolation playback
		var offset_err := est_offset - server_time_offset
		if absf(offset_err) > 0.4:
			server_time_offset = est_offset
		else:
			server_time_offset += offset_err * 0.12

func get_estimated_server_time() -> float:
	var now_local := Time.get_ticks_msec() / 1000.0
	return now_local + server_time_offset

func get_local_ping_ms() -> int:
	return int(round(local_rtt_sec * 1000.0))

func get_local_jitter_ms() -> int:
	return int(round(local_jitter_sec * 1000.0))

func server_record_peer_rtt(pid: int, rtt_sec: float, jitter_sec: float) -> void:
	var p := _ensure_peer(pid)
	p["rtt_sec"] = clampf(rtt_sec, 0.0, 1.5)
	p["jitter_sec"] = clampf(jitter_sec, 0.0, 0.5)

func get_peer_rtt_sec(pid: int) -> float:
	if peers.has(pid):
		return float(peers[pid]["rtt_sec"])
	return 0.05

func get_peer_ping_ms(pid: int) -> int:
	if peers.has(pid):
		return int(round(float(peers[pid]["rtt_sec"]) * 1000.0))
	return 0

func server_accept_move_seq(pid: int, seq: int) -> bool:
	var p := _ensure_peer(pid)
	if bool(p["has_move_seq"]) and not NetCodec.is_seq_newer(seq, int(p["last_move_seq"])):
		return false
	p["has_move_seq"] = true
	p["last_move_seq"] = seq
	return true

func server_accept_vehicle_seq(pid: int, seq: int) -> bool:
	var p := _ensure_peer(pid)
	if bool(p["has_veh_seq"]) and not NetCodec.is_seq_newer(seq, int(p["last_veh_seq"])):
		return false
	p["has_veh_seq"] = true
	p["last_veh_seq"] = seq
	return true

func server_check_rate_limit(pid: int, key: String, min_interval: float, now_sec: float) -> bool:
	var p := _ensure_peer(pid)
	var last_t: float = float(p.get(key, -100.0))
	if now_sec - last_t < min_interval:
		return false
	p[key] = now_sec
	return true
