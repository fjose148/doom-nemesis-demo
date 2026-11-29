extends Node
## AudioManager.gd
## Pool de 8 AudioStreamPlayer desacoplado de la lógica de juego.
## Escucha señales de GameManager y reproduce SFX ligeros.
## Si un archivo no existe en assets/audio/, genera un tono PCM procedural.

const POOL_SIZE: int = 8

const SFX_PATHS: Dictionary = {
	"shotgun": "res://assets/audio/sfx_shotgun_fire.wav",
	"hit":     "res://assets/audio/sfx_hit_confirm.wav",
	"hurt":    "res://assets/audio/sfx_player_hurt.wav",
	"down":    "res://assets/audio/sfx_enemy_down.wav",
	"dash":    "res://assets/audio/sfx_dash.wav",
	"wave":    "res://assets/audio/sfx_wave_alert.wav",
	"taunt":   "res://assets/audio/sfx_nemesis_taunt.wav",
}

# Volúmenes en dB por clave SFX
const SFX_VOLUMES: Dictionary = {
	"shotgun": 0.0,
	"hit":    -3.0,
	"hurt":   -2.0,
	"down":   -4.0,
	"dash":   -6.0,
	"wave":   -5.0,
	"taunt":  -8.0,
}

var _pool: Array[AudioStreamPlayer] = []
var _streams: Dictionary = {}


func _ready() -> void:
	# Crear pool de reproductores
	for i: int in range(POOL_SIZE):
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.bus = "Master"
		add_child(player)
		_pool.append(player)

	# Cargar o generar cada SFX
	_streams["shotgun"] = _load_or_generate("shotgun", 180.0, 0.25)
	_streams["hit"]     = _load_or_generate("hit",     1200.0, 0.08)
	_streams["hurt"]    = _load_or_generate("hurt",    300.0,  0.20)
	_streams["down"]    = _load_or_generate("down",    220.0,  0.15)
	_streams["dash"]    = _load_or_generate("dash",    800.0,  0.12)
	_streams["wave"]    = _load_or_generate("wave",    440.0,  0.30)
	_streams["taunt"]   = _load_or_generate("taunt",   320.0,  0.25)

	# Conectar señales base (siempre disponibles)
	GameManager.weapon_fired.connect(_on_weapon_fired)
	GameManager.enemy_killed.connect(_on_enemy_killed)
	GameManager.director_decision_received.connect(_on_director_decision)

	# Conectar señales extendidas defensivamente
	if GameManager.has_signal("player_damaged"):
		GameManager.player_damaged.connect(_on_player_damaged)
	if GameManager.has_signal("dash_used"):
		GameManager.dash_used.connect(_on_dash_used)
	if GameManager.has_signal("wave_started"):
		GameManager.wave_started.connect(_on_wave_started)


func _load_or_generate(key: String, freq: float, duration: float) -> AudioStream:
	var path: String = SFX_PATHS.get(key, "")
	if path != "" and ResourceLoader.exists(path):
		var res: Resource = ResourceLoader.load(path)
		if res is AudioStream:
			return res as AudioStream
	return _generate_tone(freq, duration)


func _play(key: String) -> void:
	var stream: AudioStream = _streams.get(key, null)
	if stream == null:
		return
	var volume_db: float = SFX_VOLUMES.get(key, 0.0)
	for player: AudioStreamPlayer in _pool:
		if not player.playing:
			player.stream = stream
			player.volume_db = volume_db
			player.play()
			return
	# Si todos ocupados, usa el primero (sobreescribe el más antiguo no es crítico para SFX)
	_pool[0].stop()
	_pool[0].stream = stream
	_pool[0].volume_db = volume_db
	_pool[0].play()


func _generate_tone(freq: float, duration: float) -> AudioStream:
	const SAMPLE_RATE: int = 22050
	var num_samples: int = int(SAMPLE_RATE * duration)
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false

	var data: PackedByteArray = PackedByteArray()
	data.resize(num_samples * 2)  # 2 bytes por sample (16-bit)

	var fade_start: int = int(num_samples * 0.80)

	for i: int in range(num_samples):
		var t: float = float(i) / float(SAMPLE_RATE)
		var sample: float = sin(TAU * freq * t)

		# Fade-out lineal en el último 20%
		if i >= fade_start:
			var fade: float = 1.0 - float(i - fade_start) / float(num_samples - fade_start)
			sample *= fade

		var value: int = int(clamp(sample * 28000.0, -32768.0, 32767.0))
		# Little-endian 16-bit
		data[i * 2]     = value & 0xFF
		data[i * 2 + 1] = (value >> 8) & 0xFF

	wav.data = data
	return wav


# --- Handlers de señales ---

func _on_weapon_fired(hit: bool, _weapon: String) -> void:
	_play("shotgun")
	if hit:
		_play("hit")


func _on_enemy_killed(_type: String) -> void:
	_play("down")


func _on_player_damaged(_amount: int, _pos: Vector3) -> void:
	_play("hurt")


func _on_dash_used(_cooldown: float) -> void:
	_play("dash")


func _on_wave_started(_wave: int) -> void:
	_play("wave")


func _on_director_decision(_decision: Dictionary) -> void:
	_play("taunt")
