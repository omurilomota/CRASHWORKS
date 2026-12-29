@tool
extends EditorScript
## Run once from the Godot Script editor: Select tools/generate_sfx.gd -> Run.
## This is editor-only synthesis. Runtime playback uses imported WAV streams only.
## Output: 16-bit mono PCM WAV files in res://audio/.

const RATE: int = 22050


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://audio"))
	_save_wav("thud", _thud(0.48), false)
	_save_wav("metal", _metal(0.72), false)
	_save_wav("whoosh", _whoosh(0.78), false)
	_save_wav("reward", _reward(0.62), false)
	_save_wav("click", _click(0.14), false)
	_save_wav("contract", _contract(1.05), false)
	_save_wav("ambient", _ambient(8.0), true)
	_save_wav("crunch_a", _noise_burst(0.42, 401, 115.0, 10.0), false)
	_save_wav("crunch_b", _noise_burst(0.48, 402, 145.0, 9.0), false)
	_save_wav("crunch_c", _noise_burst(0.36, 403, 92.0, 12.0), false)
	_save_wav("glass", _glass(0.72), false)
	_save_wav("brick_crumble", _noise_burst(0.82, 404, 72.0, 5.5), false)
	_save_wav("eject_whoosh", _whoosh(0.58), false)
	_save_wav("slowmo_in", _slowmo_sweep(0.48, 220.0, 65.0), false)
	_save_wav("slowmo_out", _slowmo_sweep(0.48, 65.0, 220.0), false)
	_save_wav("star_chime", _reward(0.72), false)
	_save_wav("ui_hover", _click(0.09), false)
	_save_wav("explosion_boost", _explosion(1.15), false)
	print("CRASHWORKS: generated 18 WAV files in res://audio/")


func _samples(duration: float) -> PackedFloat32Array:
	var result: PackedFloat32Array = PackedFloat32Array()
	result.resize(int(duration * RATE))
	return result


func _thud(duration: float) -> PackedFloat32Array:
	var result: PackedFloat32Array = _samples(duration)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 101
	for i: int in range(result.size()):
		var t: float = float(i) / RATE
		var envelope: float = exp(-t * 8.5)
		var body: float = sin(TAU * (82.0 - 38.0 * t) * t) * 0.82
		var knock: float = sin(TAU * 147.0 * t) * exp(-t * 24.0) * 0.22
		result[i] = clampf((body + knock + rng.randf_range(-0.16, 0.16)) * envelope, -1.0, 1.0)
	return result


func _metal(duration: float) -> PackedFloat32Array:
	var result: PackedFloat32Array = _samples(duration)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 202
	for i: int in range(result.size()):
		var t: float = float(i) / RATE
		var envelope: float = exp(-t * 5.2)
		var tone: float = sin(TAU * 313.0 * t) * 0.28 + sin(TAU * 527.0 * t) * 0.22 + sin(TAU * 811.0 * t) * 0.16 + sin(TAU * 1211.0 * t) * 0.1
		result[i] = clampf((tone + rng.randf_range(-0.28, 0.28)) * envelope, -1.0, 1.0)
	return result


func _whoosh(duration: float) -> PackedFloat32Array:
	var result: PackedFloat32Array = _samples(duration)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 303
	var filtered: float = 0.0
	for i: int in range(result.size()):
		var t: float = float(i) / RATE
		var u: float = t / duration
		filtered = lerpf(filtered, rng.randf_range(-1.0, 1.0), 0.075)
		var envelope: float = pow(sin(PI * u), 2.0)
		var air: float = sin(TAU * (170.0 + 520.0 * u) * t) * 0.12
		result[i] = clampf((filtered * 0.72 + air) * envelope, -1.0, 1.0)
	return result


func _reward(duration: float) -> PackedFloat32Array:
	var result: PackedFloat32Array = _samples(duration)
	var frequencies: Array[float] = [523.25, 659.25, 783.99]
	for i: int in range(result.size()):
		var t: float = float(i) / RATE
		var step: int = mini(2, int(t / 0.18))
		var local: float = fmod(t, 0.18)
		var frequency: float = frequencies[step]
		var envelope: float = exp(-local * 8.0) * (1.0 - t / duration * 0.35)
		result[i] = sin(TAU * frequency * t) * envelope * 0.42
	return result


func _click(duration: float) -> PackedFloat32Array:
	var result: PackedFloat32Array = _samples(duration)
	for i: int in range(result.size()):
		var t: float = float(i) / RATE
		result[i] = sin(TAU * 1180.0 * t) * exp(-t * 42.0) * 0.32
	return result


func _contract(duration: float) -> PackedFloat32Array:
	var result: PackedFloat32Array = _samples(duration)
	for i: int in range(result.size()):
		var t: float = float(i) / RATE
		var envelope: float = minf(1.0, t * 18.0) * minf(1.0, (duration - t) * 8.0)
		var pulse: float = 0.65 + 0.35 * sin(TAU * 3.0 * t)
		result[i] = (sin(TAU * 659.25 * t) * 0.24 + sin(TAU * 880.0 * t) * 0.16) * envelope * pulse
	return result


func _ambient(duration: float) -> PackedFloat32Array:
	var result: PackedFloat32Array = _samples(duration)
	for i: int in range(result.size()):
		var t: float = float(i) / RATE
		var lfo: float = 0.72 + 0.28 * sin(TAU * 0.125 * t)
		var hum: float = sin(TAU * 55.0 * t) * 0.12
		var pad: float = (sin(TAU * 110.0 * t) * 0.07 + sin(TAU * 164.81 * t) * 0.045 + sin(TAU * 220.0 * t) * 0.025) * lfo
		result[i] = clampf(hum + pad, -1.0, 1.0)
	return result


func _noise_burst(duration: float, seed_value: int, frequency: float, decay: float) -> PackedFloat32Array:
	var result: PackedFloat32Array = _samples(duration)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	var filtered: float = 0.0
	for i: int in range(result.size()):
		var t: float = float(i) / RATE
		filtered = lerpf(filtered, rng.randf_range(-1.0, 1.0), 0.22)
		var envelope: float = exp(-t * decay) * minf(1.0, t * 90.0)
		var body: float = sin(TAU * frequency * t) * 0.42
		result[i] = clampf((filtered * 0.55 + body) * envelope, -1.0, 1.0)
	return result


func _glass(duration: float) -> PackedFloat32Array:
	var result: PackedFloat32Array = _samples(duration)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 505
	for i: int in range(result.size()):
		var t: float = float(i) / RATE
		var envelope: float = exp(-t * 6.0)
		var tone: float = sin(TAU * 1760.0 * t) * 0.18 + sin(TAU * 2637.0 * t) * 0.12
		var shard: float = rng.randf_range(-0.22, 0.22) * exp(-fmod(t, 0.09) * 35.0)
		result[i] = clampf((tone + shard) * envelope, -1.0, 1.0)
	return result


func _slowmo_sweep(duration: float, start_hz: float, end_hz: float) -> PackedFloat32Array:
	var result: PackedFloat32Array = _samples(duration)
	for i: int in range(result.size()):
		var t: float = float(i) / RATE
		var u: float = t / duration
		var frequency: float = lerpf(start_hz, end_hz, u)
		var envelope: float = sin(PI * u)
		result[i] = sin(TAU * frequency * t) * envelope * 0.28
	return result


func _explosion(duration: float) -> PackedFloat32Array:
	var result: PackedFloat32Array = _samples(duration)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 606
	var filtered: float = 0.0
	for i: int in range(result.size()):
		var t: float = float(i) / RATE
		filtered = lerpf(filtered, rng.randf_range(-1.0, 1.0), 0.12)
		var envelope: float = exp(-t * 4.2) * minf(1.0, t * 70.0)
		var sub: float = sin(TAU * (58.0 - 24.0 * t) * t) * 0.65
		result[i] = clampf((filtered * 0.65 + sub) * envelope, -1.0, 1.0)
	return result


func _save_wav(file_name: String, samples: PackedFloat32Array, looping: bool) -> void:
	var stream: AudioStreamWAV = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	var pcm: PackedByteArray = PackedByteArray()
	pcm.resize(samples.size() * 2)
	for i: int in range(samples.size()):
		var value: int = int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		pcm.encode_s16(i * 2, value)
	stream.data = pcm
	if looping:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = samples.size()
	var path: String = "res://audio/" + file_name + ".wav"
	stream.save_to_wav(path)
	print("  " + path)
