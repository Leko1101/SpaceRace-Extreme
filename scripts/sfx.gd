extends Node
## Töne, komplett im Code erzeugt. Ein Triebwerkskanal je Spieler.

const RATE := 22050

var engines: Array[AudioStreamPlayer] = []
var shots: Array[AudioStreamPlayer] = []
var sounds := {}


func _ready() -> void:
	var rumble := _make(1.0, func(_i: int, _t: float) -> float: return randf_range(-1.0, 1.0), 0.12, 0.0)
	rumble.loop_mode = AudioStreamWAV.LOOP_FORWARD
	rumble.loop_begin = 0
	rumble.loop_end = RATE
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.stream = rumble
		p.volume_db = -80.0
		p.pitch_scale = 0.9 + 0.2 * i
		add_child(p)
		p.play()
		engines.append(p)
	for i in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		shots.append(p)
	sounds["boom"] = _make(1.2, func(_i: int, t: float) -> float: return randf_range(-1.0, 1.0) * exp(-t * 4.0), 0.25)
	sounds["stage"] = _make(0.25, func(_i: int, t: float) -> float: return randf_range(-1.0, 1.0) * exp(-t * 20.0), 0.6)
	sounds["click"] = _make(0.05, func(_i: int, t: float) -> float: return sin(t * TAU * 660.0) * exp(-t * 60.0) * 0.4, 1.0)
	sounds["buy"] = _make(0.3, func(_i: int, t: float) -> float: return sin(t * TAU * (660.0 if t < 0.1 else 990.0)) * exp(-t * 8.0) * 0.4, 1.0)
	sounds["win"] = _make(1.4, func(_i: int, t: float) -> float: return sin(t * TAU * [523.0, 659.0, 784.0, 1047.0][mini(3, int(t / 0.18))]) * exp(-t * 1.5) * 0.5, 1.0)


func _exit_tree() -> void:
	for p in engines + shots:
		p.stop()


## smooth < 1 dämpft hohe Töne. Die letzten fade Sekunden klingen aus, sonst knackt das Ende.
func _make(length: float, wave: Callable, smooth: float, fade := 0.02) -> AudioStreamWAV:
	var n := int(length * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var v := 0.0
	for i in n:
		var raw: float = wave.call(i, float(i) / RATE)
		v += (raw - v) * smooth
		var out := minf((n - 1 - i) / (fade * RATE), 1.0) if fade > 0.0 else 1.0
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * out * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = data
	return s


func play(sound: String) -> void:
	for p in shots:
		if not p.playing:
			p.stream = sounds[sound]
			p.volume_db = -6.0
			p.play()
			return


func set_engine(player: int, power: float) -> void:
	engines[player].volume_db = linear_to_db(clampf(power, 0.0001, 1.0)) - 2.0
