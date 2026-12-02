extends OmniLight3D
## EnemyGlowPulse.gd
## Pulso sinusoidal para luces de visor/núcleo de enemigos.
## Compatible con los EnemyRusher y EnemyShooter.

@export var base_energy: float  = 2.0
@export var pulse_speed: float  = 3.0   ## Hz equivalente del pulso
@export var pulse_amount: float = 0.5   ## Fracción del base_energy que oscila (0–1)

var _time: float = 0.0


func _ready() -> void:
	light_energy = base_energy


func _process(delta: float) -> void:
	_time += delta * pulse_speed
	# Dos senoides sumados para irregularidad orgánica
	var wave: float = sin(_time) * 0.6 + sin(_time * 1.73 + 0.9) * 0.4
	light_energy = base_energy * (1.0 + wave * pulse_amount)
