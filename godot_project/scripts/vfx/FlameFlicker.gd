extends OmniLight3D
## Parpadeo barato de luz de fuego (sin sombras) para braseros.

@export var base_energy: float = 2.2
@export var flicker_amount: float = 0.35
@export var flicker_speed: float = 9.0
@export var phase: float = 0.0

var _time: float = 0.0


func _ready() -> void:
	shadow_enabled = false
	_time = phase


func _process(delta: float) -> void:
	_time += delta * flicker_speed
	var wave: float = sin(_time) * 0.5 + sin(_time * 2.37 + 1.3) * 0.3 + sin(_time * 5.11 + 0.7) * 0.2
	light_energy = base_energy * (1.0 + wave * flicker_amount)
