extends Node
## CameraShake.gd
## Aplica temblor de cámara modificando h_offset / v_offset de la Camera3D activa.
## No toca Player.tscn ni ninguna escena fuera de ui/.
## Si get_camera_3d() retorna null (prueba aislada 2D), retorna silenciosamente.

const MAX_SHAKE_OFFSET: float = 0.18
const DECAY_RATE: float = 1.5

var _trauma: float = 0.0
var _time_acc: float = 0.0


func _ready() -> void:
	# Señal base, siempre disponible
	GameManager.weapon_fired.connect(_on_weapon_fired)
	# Señal extendida, verificación defensiva
	if GameManager.has_signal("player_damaged"):
		GameManager.player_damaged.connect(_on_player_damaged)


func _process(delta: float) -> void:
	if _trauma <= 0.0:
		return

	_trauma = max(0.0, _trauma - DECAY_RATE * delta)

	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return

	_time_acc += delta
	var shake: float = _trauma * _trauma * MAX_SHAKE_OFFSET
	cam.h_offset = sin(_time_acc * 37.3) * shake
	cam.v_offset = sin(_time_acc * 29.7) * shake

	# Cuando el trauma termina, resetear offsets exactamente a cero
	if _trauma <= 0.0:
		cam.h_offset = 0.0
		cam.v_offset = 0.0


func add_trauma(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)


# --- Handlers ---

func _on_weapon_fired(_hit: bool, _weapon: String) -> void:
	add_trauma(0.25)


func _on_player_damaged(amount: int, _pos: Vector3) -> void:
	add_trauma(clampf(float(amount) / 100.0, 0.1, 0.8))
