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
	print("CRASHWORKS: generated 7 WAV files in res://audio/")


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
