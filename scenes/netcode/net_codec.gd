class_name NetCodec
extends RefCounted

# Compact binary encoding/decoding for high-frequency kinematic state packets.
# Uses PackedByteArray native encode/decode methods for minimal GC and wire overhead.

const PLAYER_ENTRY_BYTES: int = 27
const VEHICLE_ENTRY_BYTES: int = 26
const CLIENT_MOVE_BYTES: int = 25
const CLIENT_VEHICLE_BYTES: int = 28
const SNAPSHOT_HEADER_BYTES: int = 4

const FLAG_SPAWNING: int = 1 << 0
const FLAG_IN_VEHICLE: int = 1 << 1
const FLAG_DEAD: int = 1 << 2
const FLAG_BOOSTING: int = 1 << 0

static func is_seq_newer(seq: int, last_seq: int) -> bool:
	var diff := (seq - last_seq) & 0xFFFF
	return diff > 0 and diff < 32768

static func is_vec3_finite(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)

static func _enc_angle(rad: float) -> int:
	if not is_finite(rad):
		return 0
	return clampi(int(round(wrapf(rad, -PI, PI) / PI * 32767.0)), -32767, 32767)

static func _dec_angle(q: int) -> float:
	return float(q) / 32767.0 * PI

static func _enc_vel(v: float) -> int:
	if not is_finite(v):
		return 0
	return clampi(int(round(clampf(v, -255.0, 255.0) * 128.0)), -32767, 32767)

static func _dec_vel(q: int) -> float:
	return float(q) / 128.0

# ------------------------------------------------------------------------------
# Client -> Server: Local player kinematic update (25 bytes)
# Layout: seq(u16) pos(3xf32) vel(3xi16) yaw(i16) pitch(i16) flags(u8)
# ------------------------------------------------------------------------------
static func encode_client_move(seq: int, pos: Vector3, vel: Vector3, yaw: float, pitch: float, flags: int) -> PackedByteArray:
	var buf := PackedByteArray()
	buf.resize(CLIENT_MOVE_BYTES)
	buf.encode_u16(0, seq & 0xFFFF)
	buf.encode_float(2, pos.x)
	buf.encode_float(6, pos.y)
	buf.encode_float(10, pos.z)
	buf.encode_s16(14, _enc_vel(vel.x))
	buf.encode_s16(16, _enc_vel(vel.y))
	buf.encode_s16(18, _enc_vel(vel.z))
	buf.encode_s16(20, _enc_angle(yaw))
	buf.encode_s16(22, _enc_angle(pitch))
	buf.encode_u8(24, flags & 0xFF)
	return buf

static func decode_client_move(buf: PackedByteArray) -> Dictionary:
	if buf.size() < CLIENT_MOVE_BYTES:
		return {}
	var pos := Vector3(buf.decode_float(2), buf.decode_float(6), buf.decode_float(10))
	if not is_vec3_finite(pos):
		return {}
	return {
		"seq": buf.decode_u16(0),
		"pos": pos,
		"vel": Vector3(
			_dec_vel(buf.decode_s16(14)),
			_dec_vel(buf.decode_s16(16)),
			_dec_vel(buf.decode_s16(18))
		),
		"yaw": _dec_angle(buf.decode_s16(20)),
		"pitch": _dec_angle(buf.decode_s16(22)),
		"flags": buf.decode_u8(24),
	}

# ------------------------------------------------------------------------------
# Client -> Server: Locally driven vehicle kinematic update (27 bytes)
# Layout: seq(u16) vid(u8) pos(3xf32) vel(3xi16) yaw(i16) tyaw(i16) tpitch(i16) flags(u8)
# ------------------------------------------------------------------------------
static func encode_client_vehicle(seq: int, vid: int, pos: Vector3, vel: Vector3, yaw: float, tyaw: float, tpitch: float, boosting: bool) -> PackedByteArray:
	var buf := PackedByteArray()
	buf.resize(CLIENT_VEHICLE_BYTES)
	buf.encode_u16(0, seq & 0xFFFF)
	buf.encode_u8(2, vid & 0xFF)
	buf.encode_float(3, pos.x)
	buf.encode_float(7, pos.y)
	buf.encode_float(11, pos.z)
	buf.encode_s16(15, _enc_vel(vel.x))
	buf.encode_s16(17, _enc_vel(vel.y))
	buf.encode_s16(19, _enc_vel(vel.z))
	buf.encode_s16(21, _enc_angle(yaw))
	buf.encode_s16(23, _enc_angle(tyaw))
	buf.encode_s16(25, _enc_angle(tpitch))
	buf.encode_u8(27, FLAG_BOOSTING if boosting else 0)
	return buf

static func decode_client_vehicle(buf: PackedByteArray) -> Dictionary:
	if buf.size() < CLIENT_VEHICLE_BYTES:
		return {}
	var pos := Vector3(buf.decode_float(3), buf.decode_float(7), buf.decode_float(11))
	if not is_vec3_finite(pos):
		return {}
	return {
		"seq": buf.decode_u16(0),
		"vid": buf.decode_u8(2),
		"pos": pos,
		"vel": Vector3(
			_dec_vel(buf.decode_s16(15)),
			_dec_vel(buf.decode_s16(17)),
			_dec_vel(buf.decode_s16(19))
		),
		"yaw": _dec_angle(buf.decode_s16(21)),
		"tyaw": _dec_angle(buf.decode_s16(23)),
		"tpitch": _dec_angle(buf.decode_s16(25)),
		"boosting": (buf.decode_u8(27) & FLAG_BOOSTING) != 0,
	}

# ------------------------------------------------------------------------------
# Server -> Clients: Single batched world snapshot per tick
# Header (4B): p_count(u8), v_count(u8), seq(u16)
# Player entry (27B): pid(s32), pos(3xf32), vel(3xi16), yaw(i16), pitch(i16), flags(u8)
# Vehicle entry (26B): vid(u8), pos(3xf32), vel(3xi16), yaw(i16), tyaw(i16), tpitch(i16), flags(u8)
# ------------------------------------------------------------------------------
static func encode_world_snapshot(seq: int, player_entries: Array, vehicle_entries: Array) -> PackedByteArray:
	var p_count := mini(player_entries.size(), 255)
	var v_count := mini(vehicle_entries.size(), 255)
	var total := SNAPSHOT_HEADER_BYTES + p_count * PLAYER_ENTRY_BYTES + v_count * VEHICLE_ENTRY_BYTES
	var buf := PackedByteArray()
	buf.resize(total)
	buf.encode_u8(0, p_count)
	buf.encode_u8(1, v_count)
	buf.encode_u16(2, seq & 0xFFFF)

	var off := SNAPSHOT_HEADER_BYTES
	for i in range(p_count):
		var e: Dictionary = player_entries[i]
		var pos: Vector3 = e["pos"]
		var vel: Vector3 = e["vel"]
		buf.encode_s32(off, int(e["id"]))
		buf.encode_float(off + 4, pos.x)
		buf.encode_float(off + 8, pos.y)
		buf.encode_float(off + 12, pos.z)
		buf.encode_s16(off + 16, _enc_vel(vel.x))
		buf.encode_s16(off + 18, _enc_vel(vel.y))
		buf.encode_s16(off + 20, _enc_vel(vel.z))
		buf.encode_s16(off + 22, _enc_angle(float(e["yaw"])))
		buf.encode_s16(off + 24, _enc_angle(float(e["pitch"])))
		buf.encode_u8(off + 26, int(e["flags"]) & 0xFF)
		off += PLAYER_ENTRY_BYTES

	for i in range(v_count):
		var e: Dictionary = vehicle_entries[i]
		var pos: Vector3 = e["pos"]
		var vel: Vector3 = e["vel"]
		buf.encode_u8(off, int(e["vid"]) & 0xFF)
		buf.encode_float(off + 1, pos.x)
		buf.encode_float(off + 5, pos.y)
		buf.encode_float(off + 9, pos.z)
		buf.encode_s16(off + 13, _enc_vel(vel.x))
		buf.encode_s16(off + 15, _enc_vel(vel.y))
		buf.encode_s16(off + 17, _enc_vel(vel.z))
		buf.encode_s16(off + 19, _enc_angle(float(e["yaw"])))
		buf.encode_s16(off + 21, _enc_angle(float(e["tyaw"])))
		buf.encode_s16(off + 23, _enc_angle(float(e["tpitch"])))
		buf.encode_u8(off + 25, FLAG_BOOSTING if bool(e["boosting"]) else 0)
		off += VEHICLE_ENTRY_BYTES

	return buf

static func decode_world_snapshot(buf: PackedByteArray) -> Dictionary:
	if buf.size() < SNAPSHOT_HEADER_BYTES:
		return {}
	var p_count := buf.decode_u8(0)
	var v_count := buf.decode_u8(1)
	var seq := buf.decode_u16(2)
	var expected := SNAPSHOT_HEADER_BYTES + p_count * PLAYER_ENTRY_BYTES + v_count * VEHICLE_ENTRY_BYTES
	if buf.size() < expected:
		return {}

	var players_out: Array[Dictionary] = []
	players_out.resize(p_count)
	var off := SNAPSHOT_HEADER_BYTES
	for i in range(p_count):
		var pos := Vector3(buf.decode_float(off + 4), buf.decode_float(off + 8), buf.decode_float(off + 12))
		players_out[i] = {
			"id": buf.decode_s32(off),
			"pos": pos,
			"vel": Vector3(
				_dec_vel(buf.decode_s16(off + 16)),
				_dec_vel(buf.decode_s16(off + 18)),
				_dec_vel(buf.decode_s16(off + 20))
			),
			"yaw": _dec_angle(buf.decode_s16(off + 22)),
			"pitch": _dec_angle(buf.decode_s16(off + 24)),
			"flags": buf.decode_u8(off + 26),
		}
		off += PLAYER_ENTRY_BYTES

	var vehicles_out: Array[Dictionary] = []
	vehicles_out.resize(v_count)
	for i in range(v_count):
		var pos := Vector3(buf.decode_float(off + 1), buf.decode_float(off + 5), buf.decode_float(off + 9))
		vehicles_out[i] = {
			"vid": buf.decode_u8(off),
			"pos": pos,
			"vel": Vector3(
				_dec_vel(buf.decode_s16(off + 13)),
				_dec_vel(buf.decode_s16(off + 15)),
				_dec_vel(buf.decode_s16(off + 17))
			),
			"yaw": _dec_angle(buf.decode_s16(off + 19)),
			"tyaw": _dec_angle(buf.decode_s16(off + 21)),
			"tpitch": _dec_angle(buf.decode_s16(off + 23)),
			"boosting": (buf.decode_u8(off + 25) & FLAG_BOOSTING) != 0,
		}
		off += VEHICLE_ENTRY_BYTES

	return {
		"seq": seq,
		"players": players_out,
		"vehicles": vehicles_out,
	}
