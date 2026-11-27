class_name AudioStub
extends Node

## Tiny procedural audio generator - no external assets and no copied sounds.
## An AudioStreamGenerator is filled each frame with simple synthesised
## voices: sine "beeps" and a decaying noise "explosion".
##
## Usage: add as a child of any scene node, then call beep() / explosion().

@export var mix_rate: float = 22050.0
@export var buffer_length: float = 0.08
@export var master_gain: float = 0.35

var _player: AudioStreamPlayer = null
var _playback: AudioStreamGeneratorPlayback = null
var _voices: Array[Dictionary] = []
var _noise_seed: int = 12345


func _ready() -> void:
	ensure_ready()


func _process(_delta: float) -> void:
	ensure_ready()
	if _playback == null:
		return
	var frames: int = _playback.get_frames_available()
	if frames <= 0:
		return
	var step: float = 1.0 / maxf(1.0, mix_rate)
	var buffer := PackedVector2Array()
	buffer.resize(frames)
	for i in range(frames):
		var sample := 0.0
		for voice in _voices:
			sample += _sample_voice(voice, step)
		sample = clampf(sample * master_gain, -1.0, 1.0)
		buffer[i] = Vector2(sample, sample)
	_playback.push_buffer(buffer)

	var keep: Array[Dictionary] = []
	for voice in _voices:
		if float(voice["t"]) < float(voice["len"]):
			keep.append(voice)
	_voices = keep


## Lazily create the generator and player; safe to call repeatedly.
func ensure_ready() -> void:
	if _player != null and is_instance_valid(_player):
		return
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = mix_rate
	generator.buffer_length = buffer_length
	_player = AudioStreamPlayer.new()
	_player.name = "ProceduralAudio"
	_player.stream = generator
	add_child(_player)
	_player.play()
	_playback = _player.get_stream_playback() as AudioStreamGeneratorPlayback


func beep(freq: float = 660.0, duration: float = 0.12, gain: float = 0.55) -> void:
	ensure_ready()
	_voices.append({
		"kind": "tone",
		"freq": clampf(freq, 20.0, 12000.0),
		"t": 0.0,
		"len": maxf(0.01, duration),
		"gain": clampf(gain, 0.0, 1.0),
	})


func explosion(duration: float = 0.35, gain: float = 0.9) -> void:
	ensure_ready()
	_voices.append({
		"kind": "noise",
		"t": 0.0,
		"len": maxf(0.01, duration),
		"gain": clampf(gain, 0.0, 1.0),
	})


## Convenience names for common game events.
func play_sfx(name: String) -> void:
	match name:
		"bomb":
			beep(180.0, 0.08, 0.4)
		"place":
			beep(420.0, 0.07, 0.45)
		"powerup", "pickup":
			beep(880.0, 0.09, 0.5)
			beep(1320.0, 0.12, 0.35)
		"hurt":
			beep(150.0, 0.22, 0.6)
		"explosion", "blast":
			explosion(0.38, 0.9)
		"phase":
			beep(330.0, 0.18, 0.5)
			beep(495.0, 0.24, 0.4)
		_:
			beep(660.0, 0.12, 0.5)


func set_enabled(enabled: bool) -> void:
	ensure_ready()
	_player.volume_db = 0.0 if enabled else -80.0


func stop_all() -> void:
	_voices.clear()


# ----------------------------------------------------------------- helpers --
func _sample_voice(voice: Dictionary, dt: float) -> float:
	var t: float = float(voice["t"])
	var length: float = float(voice["len"])
	if t >= length:
		return 0.0
	voice["t"] = t + dt
	var envelope: float = clampf(1.0 - t / length, 0.0, 1.0)
	var gain: float = float(voice["gain"])

	if voice["kind"] == "tone":
		return sin(TAU * float(voice["freq"]) * t) * envelope * gain

	# Deterministic pseudo-noise: no RandomNumberGenerator state needed.
	_noise_seed = (_noise_seed * 1664525 + 1013904223) & 0xFFFFFFFF
	var noise: float = float((_noise_seed >> 8) & 0xFFFF) / 32767.5 - 1.0
	return noise * envelope * envelope * gain
