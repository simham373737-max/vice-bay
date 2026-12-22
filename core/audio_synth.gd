class_name AudioSynth
extends Node

## Lightweight real-time procedural audio synthesizer using AudioStreamGenerator.
## Zero external audio files: engine hum, drift tire screech, rain & ocean surf,
## police siren sweep, collision thuds, boost whoosh, race chimes, and toggleable
## "Vice Radio" chill synthwave chord/bass loop.

const SAMPLE_RATE: float = 22050.0

var _player: AudioStreamPlayer = null
var _playback: AudioStreamGeneratorPlayback = null

var _phase_engine: float = 0.0
var _phase_siren: float = 0.0
var _phase_radio: float = 0.0
var _phase_chord: float = 0.0
var _phase_chime: float = 0.0

var _siren_lfo: float = 0.0
var _radio_step: float = 0.0
var _thud_env: float = 0.0
var _boost_env: float = 0.0
var _chime_env: float = 0.0
var _chime_freq: float = 660.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

# Chill A-minor / F-major / C-major / G-major synthwave progression
const BASS_NOTES: PackedFloat32Array = [110.0, 87.31, 130.81, 98.0]
const CHORD_ROOTS: PackedFloat32Array = [220.0, 174.61, 261.63, 196.0]


func _ready() -> void:
	_rng.seed = 8081986
	var stream: AudioStreamGenerator = AudioStreamGenerator.new()
	stream.mix_rate = SAMPLE_RATE
	stream.buffer_length = 0.14

	_player = AudioStreamPlayer.new()
	_player.stream = stream
	_player.volume_db = -6.0
	add_child(_player)
	_player.play()
	_playback = _player.get_stream_playback() as AudioStreamGeneratorPlayback

	GameState.boost_triggered.connect(func(_s: float) -> void: _boost_env = 1.0)
	GameState.collision_impact.connect(func(i: float) -> void: _thud_env = maxf(_thud_env, i))
	GameState.checkpoint_chime.connect(func(fin: bool) -> void:
		_chime_env = 1.0
		_chime_freq = 880.0 if fin else 660.0
	)


func _process(_delta: float) -> void:
	if _playback == null:
		return
	var frames_avail: int = _playback.get_frames_available()
	if frames_avail <= 0:
		return
	var vol: float = 0.0 if (GameState.audio_muted or GameState.is_paused) else GameState.master_volume * 0.42
	if vol <= 0.001:
		for _i: int in range(frames_avail):
			_playback.push_frame(Vector2.ZERO)
		return

	var dt: float = 1.0 / SAMPLE_RATE
	var rpm: float = GameState.vehicle_rpm_norm
	var driving: bool = GameState.is_driving
	var drift: float = GameState.vehicle_drift_amount
	var rain_amt: float = 1.0 if GameState.is_rain else 0.0
	var wanted: bool = GameState.wanted_stars > 0
	var radio_on: bool = GameState.radio_enabled and GameState.has_started

	for _i: int in range(frames_avail):
		var s: float = 0.0

		# Soft distant ocean surf + rain hiss
		var noise: float = _rng.randf_range(-1.0, 1.0)
		s += noise * (0.018 + rain_amt * 0.065)

		# Engine hum (RPM-mapped saw/sine blend)
		if driving:
			var freq: float = lerpf(56.0, 195.0, rpm)
			_phase_engine = fmod(_phase_engine + freq * dt, 1.0)
			var eng: float = sin(_phase_engine * TAU) * 0.22 + (2.0 * _phase_engine - 1.0) * 0.09
			s += eng * (0.45 + rpm * 0.55)

			# Tire screech during drift
			if drift > 0.05:
				s += noise * drift * 0.14

		# Police siren sweep when Wanted >= 1
		if wanted:
			_siren_lfo = fmod(_siren_lfo + 0.65 * dt, 1.0)
			var sf: float = lerpf(620.0, 1120.0, sin(_siren_lfo * TAU) * 0.5 + 0.5)
			_phase_siren = fmod(_phase_siren + sf * dt, 1.0)
			s += sin(_phase_siren * TAU) * 0.075

		# Collision thud
		if _thud_env > 0.005:
			s += (noise * 0.4 + sin(_thud_env * 28.0) * 0.6) * _thud_env * 0.35
			_thud_env *= 0.9985

		# Drift auto-boost whoosh
		if _boost_env > 0.005:
			s += noise * _boost_env * 0.18
			_boost_env *= 0.9992

		# Race checkpoint / garage chime
		if _chime_env > 0.005:
			_phase_chime = fmod(_phase_chime + _chime_freq * dt, 1.0)
			s += sin(_phase_chime * TAU) * _chime_env * 0.22
			_chime_env *= 0.9993

		# Vice Radio chill synthwave bass + warm pad chord
		if radio_on:
			_radio_step = fmod(_radio_step + 0.28 * dt, 4.0)
			var bar: int = int(_radio_step) % 4
			var bf: float = BASS_NOTES[bar]
			var cf: float = CHORD_ROOTS[bar]
			_phase_radio = fmod(_phase_radio + bf * dt, 1.0)
			_phase_chord = fmod(_phase_chord + cf * dt, 1.0)
			var pulse: float = 0.55 + 0.45 * sin(_radio_step * TAU * 2.0)
			s += sin(_phase_radio * TAU) * 0.12 * pulse
			s += (sin(_phase_chord * TAU) + sin(_phase_chord * 1.5 * TAU) * 0.5) * 0.045

		var out_val: float = clampf(s * vol, -0.92, 0.92)
		_playback.push_frame(Vector2(out_val, out_val))
