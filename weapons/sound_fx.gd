class_name SoundFX
extends RefCounted

const SAMPLE_RATE: int = 22050
const MAX_CONCURRENT_3D: int = 20

static var _cache: Dictionary = {}
static var _initialized: bool = false
static var _load_task_id: int = -1
static var _active_3d_count: int = 0

static func preload_async() -> void:
	if _initialized or _load_task_id != -1:
		return
	if DisplayServer.get_name() == "headless":
		_initialized = true
		return
	_load_task_id = WorkerThreadPool.add_task(_generate_all_streams)

static func ensure_loaded() -> void:
	if _initialized:
		return
	if _load_task_id != -1:
		WorkerThreadPool.wait_for_task_completion(_load_task_id)
		_load_task_id = -1
		return
	if DisplayServer.get_name() == "headless":
		_initialized = true
		return
	_generate_all_streams()

static func _generate_all_streams() -> void:
	var generated := {
		"rifle": _make_gunshot(0.14, 180.0, 55.0, 0.85, 18.0),
		"shotgun": _make_gunshot(0.32, 130.0, 34.0, 1.0, 8.5),
		"smg": _make_gunshot(0.085, 290.0, 95.0, 0.72, 26.0),
		"minigun": _make_gunshot(0.075, 210.0, 70.0, 0.8, 24.0),
		"sniper": _make_sniper(0.42),
		"plasma": _make_plasma(0.18),
		"flame": _make_flame(0.16),
		"tesla": _make_tesla(0.24),
		"salvo": _make_salvo(0.46),
		"hand_cannon": _make_gunshot(0.34, 170.0, 38.0, 0.95, 9.5),
		"super_shotgun": _make_gunshot(0.48, 105.0, 26.0, 1.25, 6.2),
		"burst_rifle": _make_gunshot(0.11, 260.0, 82.0, 0.72, 22.0),
		"sawblade": _make_sawblade(0.34),
		"ricochet": _make_ricochet(0.22),
		"vortex": _make_vortex(0.58),
		"bfg": _make_bfg(0.72),
		"rocket": _make_rocket_whoosh(0.45),
		"thump": _make_thump(0.22),
		"railgun": _make_railgun(0.38),
		"explosion": _make_explosion(0.95),
		"impulse": _make_impulse(0.42),
		"bounce": _make_tone_burst(0.06, 520.0, 310.0, 0.35),
		"beep": _make_tone_burst(0.07, 1350.0, 1350.0, 0.3),
		"reload": _make_reload_click(0.18),
		"pickup": _make_pickup_chime(0.22),
		"hitmarker": _make_tone_burst(0.045, 1800.0, 900.0, 0.4),
		"kill": _make_kill_chime(0.26),
		"empty": _make_tone_burst(0.04, 420.0, 260.0, 0.25),
		"jump_pad": _make_jump_pad(0.32),
		"vehicle_enter": _make_vehicle_enter(0.28),
		"vehicle_exit": _make_tone_burst(0.14, 340.0, 140.0, 0.35),
		"tank_cannon": _make_tank_cannon(0.68),
		"autocannon": _make_gunshot(0.16, 150.0, 42.0, 0.92, 13.5),
		"vehicle_boost": _make_vehicle_boost(0.36),
		"vehicle_ram": _make_vehicle_ram(0.30),
		"dash": _make_dash(0.24),
		"grapple_fire": _make_grapple_fire(0.26),
		"slide": _make_slide(0.36),
		"storm_tick": _make_tone_burst(0.14, 190.0, 95.0, 0.32),
		"engine_hum": _make_engine_loop(60.0, 0.50, false),
		"hover_hum": _make_engine_loop(110.0, 0.50, true),
	}
	_cache = generated
	_initialized = true

static func get_stream(sound_name: String) -> AudioStreamWAV:
	ensure_loaded()
	return _cache.get(sound_name, null)

static func play_3d(parent: Node, sound_name: String, pos: Vector3, volume_db: float = 0.0, pitch_jitter: float = 0.08, max_dist: float = 160.0) -> void:
	if parent == null or not is_instance_valid(parent) or DisplayServer.get_name() == "headless":
		return
	# Distance-cull & enforce voice budget so chaotic bot firefights stay crisp and fast
	var vp := parent.get_viewport()
	if vp != null:
		var cam := vp.get_camera_3d()
		if cam != null:
			var dist_sq := cam.global_position.distance_squared_to(pos)
			if dist_sq > max_dist * max_dist:
				return
			var is_priority := sound_name == "explosion" or sound_name == "impulse" or dist_sq < 400.0
			if _active_3d_count >= MAX_CONCURRENT_3D and not is_priority:
				return
	var stream := get_stream(sound_name)
	if stream == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	p.max_distance = max_dist
	p.unit_size = 18.0
	parent.add_child(p)
	p.global_position = pos
	_active_3d_count += 1
	p.tree_exiting.connect(func(): _active_3d_count = maxi(_active_3d_count - 1, 0))
	p.finished.connect(p.queue_free)
	p.play()

static func play_2d(parent: Node, sound_name: String, volume_db: float = -4.0, pitch_jitter: float = 0.05) -> void:
	if parent == null or not is_instance_valid(parent) or DisplayServer.get_name() == "headless":
		return
	var stream := get_stream(sound_name)
	if stream == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	parent.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()

static func _build_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v: int = clampi(int(samples[i] * 32767.0), -32768, 32767)
		bytes[i * 2] = v & 0xFF
		bytes[i * 2 + 1] = (v >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	return wav

static func _build_loop_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var wav := _build_wav(samples)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = samples.size()
	return wav

static func _make_gunshot(duration: float, f_start: float, f_end: float, noise_amt: float, decay: float) -> AudioStreamWAV:
	var n := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(f_start * 97.0 + duration * 1000.0)
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * decay)
		var freq := lerpf(f_start, f_end, clampf(t / (duration * 0.6), 0.0, 1.0))
		phase += TAU * freq / float(SAMPLE_RATE)
		var punch := sin(phase) * exp(-t * decay * 1.4)
		var white := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, white, 0.45)
		var sample := (punch * 0.65 + lp * noise_amt) * env
		buf[i] = clampf(tanh(sample * 1.8), -1.0, 1.0) * 0.85
	return _build_wav(buf)

static func _make_sniper(duration: float) -> AudioStreamWAV:
	var n := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5050
	var phase := 0.0
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var crack := rng.randf_range(-1.0, 1.0) * exp(-t * 28.0) * 1.4
		var tail := lerpf(lp, rng.randf_range(-1.0, 1.0), 0.22)
		lp = tail
		phase += TAU * lerpf(240.0, 36.0, clampf(t * 4.5, 0.0, 1.0)) / float(SAMPLE_RATE)
		var boom := sin(phase) * exp(-t * 8.0) * 0.9
		var sample := crack + boom + tail * exp(-t * 6.5) * 0.75
		buf[i] = clampf(tanh(sample * 1.9), -1.0, 1.0) * 0.9
	return _build_wav(buf)

static func _make_plasma(duration: float) -> AudioStreamWAV:
	var n := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var p1 := 0.0
	var p2 := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / duration
		var env := exp(-t * 14.0)
		p1 += TAU * lerpf(1650.0, 260.0, pow(u, 0.55)) / float(SAMPLE_RATE)
		p2 += TAU * lerpf(820.0, 130.0, u) / float(SAMPLE_RATE)
		var sample := (sin(p1) * 0.65 + sin(p2) * 0.45) * env
		buf[i] = clampf(tanh(sample * 1.8), -1.0, 1.0) * 0.8
	return _build_wav(buf)

static func _make_flame(duration: float) -> AudioStreamWAV:
	var n := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9876
	var lp1 := 0.0
	var lp2 := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / duration
		var env := sin(minf(u * 3.5, 1.0) * PI * 0.5) * (1.0 - u * 0.75)
		var w := rng.randf_range(-1.0, 1.0)
		lp1 = lerpf(lp1, w, 0.14)
		lp2 = lerpf(lp2, w, 0.35)
		var sample := (lp1 * 0.9 + lp2 * 0.45) * env
		buf[i] = clampf(tanh(sample * 1.7), -1.0, 1.0) * 0.72
	return _build_wav(buf)

static func _make_tesla(duration: float) -> AudioStreamWAV:
	var n := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 31415
	var p1 := 0.0
	var p2 := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 11.0)
		p1 += TAU * (620.0 + sin(t * 95.0) * 280.0) / float(SAMPLE_RATE)
		p2 += TAU * (1480.0 + sin(t * 160.0) * 420.0) / float(SAMPLE_RATE)
		var buzz := signf(sin(p1)) * 0.35 + sin(p2) * 0.45 + rng.randf_range(-0.6, 0.6) * exp(-t * 18.0)
		buf[i] = clampf(tanh(buzz * 1.6) * env, -1.0, 1.0) * 0.8
	return _build_wav(buf)

static func _make_salvo(duration: float) -> AudioStreamWAV:
	var n := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var lp := 0.0
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var pulse := exp(-absf(t - 0.02) * 45.0) + exp(-absf(t - 0.09) * 45.0) + exp(-absf(t - 0.16) * 45.0)
		var tail := exp(-t * 5.0)
		var white := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, white, 0.25)
		phase += TAU * lerpf(210.0, 62.0, clampf(t / duration, 0.0, 1.0)) / float(SAMPLE_RATE)
		var sample := (lp * 0.85 * tail + sin(phase) * 0.55 * (pulse * 0.7 + tail * 0.4))
		buf[i] = clampf(tanh(sample * 1.6), -1.0, 1.0) * 0.88
	return _build_wav(buf)

static func _make_impulse(duration: float) -> AudioStreamWAV:
	var n := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var p1 := 0.0
	var p2 := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / duration
		var env := exp(-t * 6.5)
		p1 += TAU * lerpf(580.0, 42.0, pow(u, 0.42)) / float(SAMPLE_RATE)
		p2 += TAU * lerpf(110.0, 32.0, u) / float(SAMPLE_RATE)
		var sample := (sin(p1) * 0.7 + sin(p2) * 0.85) * env
		buf[i] = clampf(tanh(sample * 1.7), -1.0, 1.0) * 0.9
	return _build_wav(buf)

static func _make_rocket_whoosh(duration: float) -> AudioStreamWAV:
	var n := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var lp := 0.0
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / duration
		var env := sin(minf(u * 4.0, 1.0) * PI * 0.5) * exp(-t * 4.5)
		var white := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, white, 0.18 + 0.25 * (1.0 - u))
		phase += TAU * lerpf(160.0, 65.0, u) / float(SAMPLE_RATE)
		buf[i] = clampf((lp * 0.85 + sin(phase) * 0.45) * env * 1.4, -1.0, 1.0) * 0.85
	return _build_wav(buf)

static func _make_thump(duration: float) -> AudioStreamWAV:
	var n := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 15.0)
		var freq := lerpf(220.0, 58.0, clampf(t * 8.0, 0.0, 1.0))
		phase += TAU * freq / float(SAMPLE_RATE)
		var sample := (sin(phase) * 0.85 + rng.randf_range(-0.3, 0.3) * exp(-t * 25.0)) * env
		buf[i] = clampf(sample * 1.3, -1.0, 1.0) * 0.85
	return _build_wav(buf)

static func _make_railgun(duration: float) -> AudioStreamWAV:
	var n := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001
	var p1 := 0.0
	var p2 := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / duration
		var env := exp(-t * 7.5)
		p1 += TAU * lerpf(1400.0, 110.0, pow(u, 0.5)) / float(SAMPLE_RATE)
		p2 += TAU * lerpf(320.0, 48.0, u) / float(SAMPLE_RATE)
		var zap := sin(p1) * 0.55 + sin(p2) * 0.65 + rng.randf_range(-0.4, 0.4) * exp(-t * 18.0)
		buf[i] = clampf(tanh(zap * 1.9) * env, -1.0, 1.0) * 0.85
	return _build_wav(buf)

static func _make_explosion(duration: float) -> AudioStreamWAV:
	var n := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	var lp1 := 0.0
	var lp2 := 0.0
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / duration
		var sub_env := exp(-t * 4.5)
		var rumble_env := exp(-t * 3.1)
		var crack_env := exp(-t * 16.0)
		phase += TAU * lerpf(95.0, 26.0, clampf(u * 1.5, 0.0, 1.0)) / float(SAMPLE_RATE)
		var white := rng.randf_range(-1.0, 1.0)
		lp1 = lerpf(lp1, white, 0.09)
		lp2 = lerpf(lp2, white, 0.42)
		var sample := sin(phase) * 0.9 * sub_env + lp1 * 1.35 * rumble_env + lp2 * 0.75 * crack_env
		buf[i] = clampf(tanh(sample * 1.6), -1.0, 1.0) * 0.92
	return _build_wav(buf)

static func _make_tone_burst(duration: float, f0: float, f1: float, amp: float) -> AudioStreamWAV:
	var n := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / duration
		phase += TAU * lerpf(f0, f1, u) / float(SAMPLE_RATE)
		buf[i] = sin(phase) * (1.0 - u) * amp
	return _build_wav(buf)

static func _make_reload_click(duration: float) -> AudioStreamWAV:
	var n := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var c1 := exp(-absf(t - 0.02) * 140.0)
		var c2 := exp(-absf(t - 0.11) * 120.0)
		var click := (c1 + c2 * 1.2) * (rng.randf_range(-0.5, 0.5) + sin(t * TAU * 920.0) * 0.5)
		buf[i] = clampf(click * 0.5, -1.0, 1.0)
	return _build_wav(buf)

static func _make_pickup_chime(duration: float) -> AudioStreamWAV:
	var n := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / duration
		var freq := 660.0 if u < 0.45 else 990.0
		phase += TAU * freq / float(SAMPLE_RATE)
		buf[i] = sin(phase) * (1.0 - u) * 0.35
	return _build_wav(buf)

static func _make_kill_chime(duration: float) -> AudioStreamWAV:
	var n := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / duration
		var freq := 587.0 if u < 0.35 else (880.0 if u < 0.65 else 1175.0)
		phase += TAU * freq / float(SAMPLE_RATE)
		buf[i] = sin(phase) * (1.0 - u * 0.85) * 0.4
	return _build_wav(buf)

static func _make_jump_pad(duration: float) -> AudioStreamWAV:
	var n := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	var sub_phase := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / duration
		var env := sin(minf(u * 5.0, 1.0) * PI * 0.5) * exp(-t * 5.2)
		var freq := lerpf(160.0, 740.0, pow(u, 0.65))
		phase += TAU * freq / float(SAMPLE_RATE)
		sub_phase += TAU * (freq * 0.5) / float(SAMPLE_RATE)
		var sample := (sin(phase) * 0.65 + sin(sub_phase) * 0.45) * env
		buf[i] = clampf(sample * 0.85, -1.0, 1.0)
	return _build_wav(buf)

static func _make_vehicle_enter(duration: float) -> AudioStreamWAV:
	var n := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / duration
		var latch := exp(-absf(t - 0.03) * 95.0) * sin(t * TAU * 420.0) * 0.65
		var freq := lerpf(65.0, 145.0, pow(u, 0.7))
		phase += TAU * freq / float(SAMPLE_RATE)
		var purr := (sin(phase) * 0.6 + sin(phase * 2.0) * 0.35) * sin(minf(u * 2.5, 1.0) * PI * 0.5) * (1.0 - u * 0.6)
		buf[i] = clampf((latch + purr) * 0.8, -1.0, 1.0)
	return _build_wav(buf)

static func _make_tank_cannon(duration: float) -> AudioStreamWAV:
	var n := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 120120
	var lp1 := 0.0
	var lp2 := 0.0
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / duration
		phase += TAU * lerpf(115.0, 28.0, clampf(u * 2.0, 0.0, 1.0)) / float(SAMPLE_RATE)
		var w := rng.randf_range(-1.0, 1.0)
		lp1 = lerpf(lp1, w, 0.12)
		lp2 = lerpf(lp2, w, 0.45)
		var sample := sin(phase) * 1.15 * exp(-t * 5.2) + lp1 * 1.25 * exp(-t * 4.0) + lp2 * 0.85 * exp(-t * 18.0)
		buf[i] = clampf(tanh(sample * 1.8), -1.0, 1.0) * 0.94
	return _build_wav(buf)

static func _make_vehicle_boost(duration: float) -> AudioStreamWAV:
	var n := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 80057
	var lp := 0.0
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / duration
		var env := sin(minf(u * 4.5, 1.0) * PI * 0.5) * exp(-t * 3.8)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.24)
		phase += TAU * lerpf(180.0, 520.0, pow(u, 0.6)) / float(SAMPLE_RATE)
		var sample := (lp * 0.95 + sin(phase) * 0.45) * env
		buf[i] = clampf(tanh(sample * 1.5), -1.0, 1.0) * 0.85
	return _build_wav(buf)

static func _make_vehicle_ram(duration: float) -> AudioStreamWAV:
	var n := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7474
	var lp := 0.0
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 11.5)
		phase += TAU * lerpf(160.0, 42.0, clampf(t * 6.0, 0.0, 1.0)) / float(SAMPLE_RATE)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.35)
		var crunch := (sin(phase) * 0.8 + lp * 0.95) * env
		buf[i] = clampf(tanh(crunch * 2.0), -1.0, 1.0) * 0.9
	return _build_wav(buf)

static func _make_engine_loop(base_freq: float, duration: float, is_hover: bool) -> AudioStreamWAV:
	# Choose exact integer cycles so loop wraps cleanly with zero click
	var cycles := maxi(int(round(base_freq * duration)), 1)
	var exact_freq := float(cycles) / duration
	var n := int(round(duration * SAMPLE_RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var p := TAU * exact_freq * t
		var s := 0.0
		if is_hover:
			s = sin(p) * 0.45 + sin(p * 2.0) * 0.25 + sin(p * 3.0) * 0.14 + sin(p * 0.5) * 0.20
		else:
			s = sin(p) * 0.52 + sin(p * 2.0) * 0.34 + sin(p * 3.0) * 0.22 + sin(p * 4.0) * 0.12
		buf[i] = clampf(tanh(s * 1.2) * 0.38, -1.0, 1.0)
	return _build_loop_wav(buf)

static func _make_sawblade(duration: float) -> AudioStreamWAV:
	var n := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var p1 := 0.0
	var p2 := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / duration
		var env := sin(minf(u * 6.0, 1.0) * PI * 0.5) * exp(-t * 5.8)
		p1 += TAU * lerpf(520.0, 1480.0, pow(u, 0.45)) / float(SAMPLE_RATE)
		p2 += TAU * lerpf(1040.0, 2250.0, u) / float(SAMPLE_RATE)
		var saw := (fmod(p1 / TAU, 1.0) * 2.0 - 1.0) * 0.55 + sin(p2) * 0.45
		buf[i] = clampf(tanh(saw * 1.8) * env, -1.0, 1.0) * 0.82
	return _build_wav(buf)

static func _make_ricochet(duration: float) -> AudioStreamWAV:
	var n := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var p1 := 0.0
	var p2 := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / duration
		var env := exp(-t * 14.0)
		p1 += TAU * lerpf(2400.0, 780.0, pow(u, 0.5)) / float(SAMPLE_RATE)
		p2 += TAU * lerpf(3650.0, 1280.0, u) / float(SAMPLE_RATE)
		var ping := (sin(p1) * 0.6 + sin(p2) * 0.4) * env
		buf[i] = clampf(ping * 1.2, -1.0, 1.0) * 0.72
	return _build_wav(buf)

static func _make_vortex(duration: float) -> AudioStreamWAV:
	var n := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var p1 := 0.0
	var p2 := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / duration
		var env := sin(minf(u * 3.5, 1.0) * PI * 0.5) * exp(-t * 3.4)
		var warble := 1.0 + sin(t * TAU * 14.0) * 0.25
		p1 += TAU * lerpf(160.0, 48.0, u) * warble / float(SAMPLE_RATE)
		p2 += TAU * lerpf(420.0, 95.0, pow(u, 0.7)) / float(SAMPLE_RATE)
		var sample := (sin(p1) * 0.85 + sin(p2) * 0.45) * env
		buf[i] = clampf(tanh(sample * 1.9), -1.0, 1.0) * 0.88
	return _build_wav(buf)

static func _make_bfg(duration: float) -> AudioStreamWAV:
	var n := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9000
	var p1 := 0.0
	var p2 := 0.0
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / duration
		var env := sin(minf(u * 5.0, 1.0) * PI * 0.5) * exp(-t * 3.2)
		p1 += TAU * lerpf(920.0, 52.0, pow(u, 0.4)) / float(SAMPLE_RATE)
		p2 += TAU * lerpf(185.0, 34.0, u) / float(SAMPLE_RATE)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.18)
		var sample := (sin(p1) * 0.65 + sin(p2) * 0.95 + lp * 0.75 * exp(-t * 4.5)) * env
		buf[i] = clampf(tanh(sample * 2.0), -1.0, 1.0) * 0.94
	return _build_wav(buf)

static func _make_dash(duration: float) -> AudioStreamWAV:
	var n := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4040
	var lp := 0.0
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / duration
		var env := sin(minf(u * 5.0, 1.0) * PI * 0.5) * exp(-t * 9.5)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.30)
		phase += TAU * lerpf(640.0, 170.0, pow(u, 0.55)) / float(SAMPLE_RATE)
		var sample := (lp * 0.95 + sin(phase) * 0.55) * env
		buf[i] = clampf(tanh(sample * 1.6), -1.0, 1.0) * 0.78
	return _build_wav(buf)

static func _make_grapple_fire(duration: float) -> AudioStreamWAV:
	var n := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var p1 := 0.0
	var p2 := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / duration
		var click := exp(-absf(t - 0.015) * 140.0) * sin(t * TAU * 1850.0) * 0.9
		var env := exp(-t * 8.5)
		p1 += TAU * lerpf(420.0, 1520.0, pow(u, 0.5)) / float(SAMPLE_RATE)
		p2 += TAU * lerpf(840.0, 2100.0, u) / float(SAMPLE_RATE)
		var zip := (sin(p1) * 0.5 + sin(p2) * 0.35) * env
		buf[i] = clampf((click + zip) * 0.8, -1.0, 1.0) * 0.78
	return _build_wav(buf)

static func _make_slide(duration: float) -> AudioStreamWAV:
	var n := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 6161
	var lp := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var u := t / duration
		var env := sin(minf(u * 4.0, 1.0) * PI * 0.5) * (1.0 - u * 0.85)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.16)
		buf[i] = clampf(lp * env * 1.35, -1.0, 1.0) * 0.62
	return _build_wav(buf)
