class_name CaveAudio
extends Node

## Procedural cave audio: real-time synthesized voices, zero audio files.
## JS parity: AudioStreamGenerator at 22050 Hz, short buffer, voices mix
## into push_frame() in _process. Safe headless: when no playback exists,
## voices simply age out without touching an audio device.

const MIX_RATE: float = 22050.0
const BUFFER_LENGTH: float = 0.08
const DRIP_ECHO_DELAY: float = 0.19
const DRIP_ECHO_FEEDBACK: float = 0.34
const DRIP_ECHO_WET: float = 0.30
const EXP_DECAY: float = 9.2103  # ln(10000): exponential ramp to ~0.0001

var _muted: bool = false
var _player: AudioStreamPlayer = null
var _generator: AudioStreamGenerator = null
var _voices: Array = []
var _drip_timer: float = 1.5
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _waterfall_gain: float = 0.0
var _waterfall_target: float = 0.0
var _waterfall_lp: float = 0.0
var _waterfall_lp2: float = 0.0


func _ready() -> void:
	_rng.randomize()
	_ensure_setup()
	_try_play()


func _ensure_setup() -> void:
	if _player != null:
		return
	_generator = AudioStreamGenerator.new()
	_generator.mix_rate = MIX_RATE
	_generator.buffer_length = BUFFER_LENGTH
	_player = AudioStreamPlayer.new()
	_player.stream = _generator
	_player.bus = "Master"
	add_child(_player)
	_try_play()


func _try_play() -> void:
	# play() errors outside the tree and prints when inactive; only start
	# playback once inside the tree (headless dummy driver is fine).
	if _player != null and is_inside_tree() and not _player.playing:
		_player.play()


func set_muted(m: bool) -> void:
	_muted = m
	if _muted:
		_waterfall_target = 0.0


func is_muted() -> bool:
	return _muted


func _filter_coeff(freq: float) -> float:
	if freq <= 0.0:
		return 1.0
	return clampf(1.0 - exp(-TAU * freq / MIX_RATE), 0.001, 1.0)


func _add_voice(kind: String, freq: float, freq_end: float, dur: float, vol: float, delay: float, wave: String = "sine", filter_freq: float = 0.0, filter_type: String = "lowpass") -> void:
	if _muted:
		return
	_ensure_setup()
	var v: Dictionary = {
		"kind": kind, "t": -delay, "dur": dur, "freq": freq,
		"freq_end": freq_end, "vol": vol, "wave": wave, "phase": 0.0,
		"lp": 0.0, "lp2": 0.0,
		"c_fast": _filter_coeff(filter_freq),
		"c_slow": _filter_coeff(maxf(filter_freq * 0.35, 40.0)),
		"filter_type": filter_type,
	}
	if kind == "drip":
		var buf := PackedFloat32Array()
		buf.resize(maxi(int(DRIP_ECHO_DELAY * MIX_RATE), 1))
		buf.fill(0.0)
		v["echo_buf"] = buf
		v["echo_idx"] = 0
	_voices.append(v)


func _tone(freq: float, dur: float, wave: String, vol: float, slide_to: float = 0.0, delay: float = 0.0) -> void:
	_add_voice("tone", freq, slide_to, dur, vol, delay, wave)


func _noise(dur: float, filter_type: String, freq: float, _q: float, vol: float, delay: float = 0.0, freq_end: float = 0.0) -> void:
	_add_voice("noise", freq, freq_end, dur, vol, delay, "sine", freq, filter_type)


func _voice_freq(v: Dictionary) -> float:
	var freq: float = float(v["freq"])
	var freq_end: float = float(v["freq_end"])
	if freq_end > 0.0 and freq > 0.0:
		var k: float = clampf(float(v["t"]) / maxf(float(v["dur"]), 0.001), 0.0, 1.0)
		return freq * pow(maxf(freq_end, 20.0) / freq, k)
	return freq


func _voice_sample(v: Dictionary, step: float) -> float:
	var t: float = float(v["t"]) + step
	v["t"] = t
	if t < 0.0:
		return 0.0
	var dur: float = float(v["dur"])
	if t > dur:
		return 0.0
	var vol: float = float(v["vol"])
	var env: float = vol * exp(-EXP_DECAY * t / maxf(dur, 0.001))
	var kind: String = str(v["kind"])
	if kind == "noise":
		var n: float = _rng.randf_range(-1.0, 1.0)
		var c_fast: float = float(v["c_fast"])
		var c_slow: float = float(v["c_slow"])
		var lp: float = float(v["lp"]) + c_fast * (n - float(v["lp"]))
		var lp2: float = float(v["lp2"]) + c_slow * (n - float(v["lp2"]))
		v["lp"] = lp
		v["lp2"] = lp2
		var out: float = lp
		var ft: String = str(v["filter_type"])
		if ft == "highpass":
			out = n - lp
		elif ft == "bandpass":
			out = lp - lp2
		return out * env * 2.2
	var phase: float = float(v["phase"]) + TAU * _voice_freq(v) * step
	v["phase"] = phase
	var s: float = sin(phase)
	var wave: String = str(v["wave"])
	var dry: float = s
	if wave == "square":
		dry = (1.0 if s >= 0.0 else -1.0) * 0.55
	elif wave == "triangle":
		dry = asin(clampf(s, -1.0, 1.0)) * (2.0 / PI)
	dry *= env
	if kind == "drip":
		var buf: PackedFloat32Array = v["echo_buf"]
		var idx: int = int(v["echo_idx"])
		var delayed: float = buf[idx]
		buf[idx] = dry + DRIP_ECHO_FEEDBACK * delayed
		v["echo_buf"] = buf
		v["echo_idx"] = (idx + 1) % buf.size()
		return dry + DRIP_ECHO_WET * delayed
	return dry


func _prune_voices() -> void:
	for i in range(_voices.size() - 1, -1, -1):
		var v: Dictionary = _voices[i]
		if float(v["t"]) > float(v["dur"]):
			_voices.remove_at(i)


func _waterfall_sample(step: float) -> float:
	if _waterfall_gain <= 0.0005:
		return 0.0
	var n: float = _rng.randf_range(-1.0, 1.0)
	var c_fast: float = _filter_coeff(750.0)
	var c_slow: float = _filter_coeff(260.0)
	_waterfall_lp += c_fast * (n - _waterfall_lp)
	_waterfall_lp2 += c_slow * (n - _waterfall_lp2)
	return (_waterfall_lp - _waterfall_lp2) * _waterfall_gain * 2.2


func _process(dt: float) -> void:
	_try_play()
	var playback: AudioStreamGeneratorPlayback = null
	if _player != null and _player.playing:
		playback = _player.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback == null:
		for v in _voices:
			v["t"] = float(v["t"]) + dt
		_prune_voices()
		return
	var step: float = 1.0 / MIX_RATE
	var frames: int = mini(playback.get_frames_available(), 8192)
	for i in range(frames):
		var s: float = _waterfall_sample(step)
		for v in _voices:
			s += _voice_sample(v, step)
		if _muted:
			s = 0.0
		s = clampf(s, -1.0, 1.0)
		playback.push_frame(Vector2(s, s))
	_prune_voices()


func play_carabiner() -> void:
	# Crisp metallic double-clink.
	_tone(3300.0, 0.07, "square", 0.10, 2600.0, 0.0)
	_tone(4700.0, 0.05, "triangle", 0.12, 3800.0, 0.0)
	_noise(0.05, "highpass", 4000.0, 0.7, 0.16, 0.0)
	_tone(2900.0, 0.07, "square", 0.09, 2200.0, 0.055)
	_tone(4100.0, 0.06, "triangle", 0.10, 3200.0, 0.055)
	_noise(0.04, "highpass", 3500.0, 0.7, 0.12, 0.055)


func play_ascend_click() -> void:
	# Mechanical cam ratchet click.
	_noise(0.045, "bandpass", 1900.0, 4.0, 0.28, 0.0)
	_tone(950.0, 0.04, "square", 0.10, 700.0, 0.0)
	_noise(0.035, "bandpass", 2400.0, 4.0, 0.18, 0.035)


func play_rappel_tick(fast: bool = false) -> void:
	# Filtered rope-friction whoosh through the descender.
	if fast:
		_noise(0.13, "bandpass", 1500.0, 1.1, 0.20, 0.0, 900.0)
	else:
		_noise(0.20, "bandpass", 900.0, 1.1, 0.13, 0.0, 600.0)


func play_footstep(crawling: bool = false) -> void:
	if crawling:
		_noise(0.18, "bandpass", 420.0, 1.4, 0.14, 0.0, 260.0)
		_noise(0.08, "lowpass", 500.0, 0.8, 0.08, 0.02)
	else:
		_noise(0.07, "lowpass", 520.0, 0.8, 0.15, 0.0, 240.0)
		_tone(140.0, 0.05, "sine", 0.06, 90.0, 0.0)


func play_jump() -> void:
	_tone(300.0, 0.14, "sine", 0.12, 540.0, 0.0)
	_noise(0.08, "bandpass", 700.0, 1.0, 0.06, 0.0, 1200.0)


func play_land(hard: bool = false) -> void:
	if hard:
		_noise(0.28, "lowpass", 320.0, 0.7, 0.45, 0.0, 120.0)
		_tone(95.0, 0.22, "sine", 0.35, 55.0, 0.0)
	else:
		_noise(0.12, "lowpass", 420.0, 0.7, 0.22, 0.0, 180.0)
		_tone(130.0, 0.10, "sine", 0.14, 85.0, 0.0)


func play_survey_scan() -> void:
	# Retro 3-note rising chime.
	_tone(660.0, 0.20, "triangle", 0.18, 0.0, 0.0)
	_tone(880.0, 0.20, "triangle", 0.18, 0.0, 0.09)
	_tone(1320.0, 0.32, "triangle", 0.20, 0.0, 0.18)
	_tone(1980.0, 0.18, "sine", 0.07, 0.0, 0.18)


func play_lamp_toggle() -> void:
	_noise(0.035, "highpass", 2500.0, 0.7, 0.22, 0.0)
	_tone(2100.0, 0.035, "square", 0.10, 1500.0, 0.0)
	_noise(0.03, "highpass", 2500.0, 0.7, 0.14, 0.04)


func play_warn() -> void:
	# Urgent double low beep.
	_tone(220.0, 0.13, "square", 0.16, 200.0, 0.0)
	_tone(220.0, 0.13, "square", 0.16, 200.0, 0.18)


func play_drip() -> void:
	# Reverberant downward pitch-bend water droplet.
	_add_voice("drip", 950.0, 340.0, 0.16, 0.16, 0.0, "sine")


func update_ambient(dt: float, in_waterfall: bool) -> void:
	var step: float = minf(dt, 0.1) if dt > 0.0 else 0.0
	_waterfall_target = 0.11 if (in_waterfall and not _muted) else 0.0
	var tau: float = 0.25 if _waterfall_target > _waterfall_gain else 0.18
	var k: float = 1.0 - exp(-step / tau) if step > 0.0 else 0.0
	_waterfall_gain += (_waterfall_target - _waterfall_gain) * k
	if _muted:
		return
	_drip_timer -= step
	if _drip_timer <= 0.0:
		play_drip()
		_drip_timer = 1.1 + randf() * 3.4



