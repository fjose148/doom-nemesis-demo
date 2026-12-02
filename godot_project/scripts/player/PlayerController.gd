extends CharacterBody3D
class_name PlayerController

const SPEED: float               = 11.5
const JUMP_VELOCITY: float       = 6.8
const DASH_SPEED: float          = 24.0
const DASH_DURATION: float       = 0.18
const DASH_COOLDOWN: float       = 1.4
const GRAVITY: float             = 18.0
const GROUND_ACCEL: float        = 18.0
const GROUND_FRICTION: float     = 14.0
const AIR_ACCEL: float           = 8.0
const BASE_FOV: float            = 90.0
const DASH_FOV: float            = 98.0
const DEFAULT_COLLISION_MASK: int = 13  # World(1) | Enemies(4) | EnemyProjectiles(8)
const DASH_COLLISION_MASK: int    = 9   # World(1) | EnemyProjectiles(8)

# Sensibilidad del mouse (radianes por píxel)
@export var mouse_sensitivity: float = 0.0022

# Velocidad de giro con flechas (radianes por segundo)
@export var arrow_look_speed: float  = 1.8

@onready var head: Node3D          = $Head
@onready var camera: Camera3D      = $Head/Camera3D
@onready var shotgun: ShotgunController = $Head/Camera3D/Shotgun

var _is_dashing: bool          = false
var _dash_timer: float         = 0.0
var _dash_cooldown_timer: float = 0.0
var _dash_direction: Vector3   = Vector3.ZERO
var _bob_time: float           = 0.0
var _shotgun_rest_pos: Vector3 = Vector3.ZERO
var _fov_tween: Tween          = null


func _ready() -> void:
	add_to_group("player")
	collision_layer = 2
	collision_mask  = DEFAULT_COLLISION_MASK
	_shotgun_rest_pos = shotgun.position
	camera.fov = BASE_FOV

	GameManager.game_started.connect(_on_game_started)
	GameManager.game_over.connect(_on_game_over)

	# Captura inmediata si ya estamos jugando (p.ej. recarga de escena)
	if GameManager.current_state == GameManager.GameState.PLAYING:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	# ── Pausa ────────────────────────────────────────────────────────────────
	if event.is_action_pressed("pause"):
		if GameManager.current_state == GameManager.GameState.PLAYING \
				or GameManager.current_state == GameManager.GameState.PAUSED:
			GameManager.toggle_pause()
		return

	if GameManager.current_state != GameManager.GameState.PLAYING:
		return

	# ── Clic izquierdo: recaptura el cursor si se soltó ──────────────────────
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT \
				and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return

	# ── Movimiento de cámara con mouse ───────────────────────────────────────
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		rotate_y(-motion.relative.x * mouse_sensitivity)
		head.rotate_x(-motion.relative.y * mouse_sensitivity)
		head.rotation.x = clampf(head.rotation.x, deg_to_rad(-85.0), deg_to_rad(85.0))


func _physics_process(delta: float) -> void:
	# ── Captura agresiva del mouse: si estamos jugando y el cursor está libre,
	#    lo capturamos aquí sin esperar un clic ni una señal. Esto resuelve la
	#    carrera de _ready() entre Main.gd y PlayerController. ─────────────────
	if GameManager.current_state == GameManager.GameState.PLAYING \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	if _dash_cooldown_timer > 0.0:
		_dash_cooldown_timer = maxf(0.0, _dash_cooldown_timer - delta)

	if GameManager.current_state != GameManager.GameState.PLAYING:
		velocity = Vector3.ZERO
		return

	# ── Rotación de cámara con teclas de flecha ───────────────────────────────
	# Leemos los keycodes físicos directamente para no depender de project.godot
	var arrow_x: float = 0.0
	var arrow_y: float = 0.0
	if Input.is_physical_key_pressed(KEY_LEFT):
		arrow_x -= 1.0
	if Input.is_physical_key_pressed(KEY_RIGHT):
		arrow_x += 1.0
	if Input.is_physical_key_pressed(KEY_UP):
		arrow_y += 1.0
	if Input.is_physical_key_pressed(KEY_DOWN):
		arrow_y -= 1.0

	if arrow_x != 0.0 or arrow_y != 0.0:
		rotate_y(-arrow_x * arrow_look_speed * delta)
		head.rotate_x(arrow_y * arrow_look_speed * delta)
		head.rotation.x = clampf(head.rotation.x, deg_to_rad(-85.0), deg_to_rad(85.0))

	# ── Movimiento y dash ─────────────────────────────────────────────────────
	if _is_dashing:
		_process_dash(delta)
	else:
		_process_standard_movement(delta)

	move_and_slide()
	_update_weapon_bob(delta)
	_handle_shooting()


func _process_standard_movement(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = JUMP_VELOCITY

	var input_vec: Vector2 = Input.get_vector(
		"move_left", "move_right", "move_forward", "move_back"
	)
	var wish_dir: Vector3 = (
		global_transform.basis * Vector3(input_vec.x, 0.0, input_vec.y)
	).normalized()

	if Input.is_action_just_pressed("dash") and _dash_cooldown_timer <= 0.0:
		_start_dash(wish_dir)
		return

	var horizontal_vel: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	if is_on_floor():
		if wish_dir.length_squared() > 0.001:
			horizontal_vel = horizontal_vel.lerp(
				wish_dir * SPEED, minf(1.0, GROUND_ACCEL * delta)
			)
		else:
			horizontal_vel = horizontal_vel.lerp(
				Vector3.ZERO, minf(1.0, GROUND_FRICTION * delta)
			)
	else:
		if wish_dir.length_squared() > 0.001:
			horizontal_vel = horizontal_vel.lerp(
				wish_dir * SPEED, minf(1.0, AIR_ACCEL * delta)
			)

	velocity.x = horizontal_vel.x
	velocity.z = horizontal_vel.z


func _start_dash(wish_dir: Vector3) -> void:
	_dash_direction = wish_dir if wish_dir.length_squared() > 0.001 \
			else (-global_transform.basis.z).normalized()
	_dash_direction.y = 0.0
	_dash_direction    = _dash_direction.normalized()

	_is_dashing          = true
	_dash_timer          = DASH_DURATION
	_dash_cooldown_timer = DASH_COOLDOWN
	collision_mask       = DASH_COLLISION_MASK

	velocity.x = _dash_direction.x * DASH_SPEED
	velocity.z = _dash_direction.z * DASH_SPEED
	velocity.y = maxf(velocity.y, 0.0)

	GameManager.notify_dash(DASH_COOLDOWN)
	_play_dash_fov()


func _process_dash(delta: float) -> void:
	_dash_timer -= delta
	velocity.x   = _dash_direction.x * DASH_SPEED
	velocity.z   = _dash_direction.z * DASH_SPEED
	velocity.y   = 0.0

	if _dash_timer <= 0.0:
		_is_dashing    = false
		collision_mask = DEFAULT_COLLISION_MASK
		velocity.x    *= 0.55
		velocity.z    *= 0.55


func _play_dash_fov() -> void:
	if _fov_tween != null and _fov_tween.is_valid():
		_fov_tween.kill()
	_fov_tween = create_tween()
	_fov_tween.tween_property(camera, "fov", DASH_FOV, 0.06) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_fov_tween.tween_property(camera, "fov", BASE_FOV, 0.18) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)


func _update_weapon_bob(delta: float) -> void:
	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and horiz_speed > 1.0 and not _is_dashing:
		_bob_time += delta * horiz_speed * 0.9
		var offset_x: float = cos(_bob_time * 0.5) * 0.012
		var offset_y: float = absf(sin(_bob_time)) * -0.014
		shotgun.position = shotgun.position.lerp(
			_shotgun_rest_pos + Vector3(offset_x, offset_y, 0.0),
			minf(1.0, 12.0 * delta)
		)
	else:
		shotgun.position = shotgun.position.lerp(
			_shotgun_rest_pos, minf(1.0, 10.0 * delta)
		)


func _handle_shooting() -> void:
	# Disparo con clic izquierdo (requiere cursor capturado) O con tecla E (siempre)
	var fire_mouse: bool = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
			and Input.is_action_pressed("shoot")
	var fire_key: bool = Input.is_physical_key_pressed(KEY_E)
	if not fire_mouse and not fire_key:
		return
	var exclude_rids: Array[RID] = [get_rid()]
	shotgun.try_fire(
		camera.global_position,
		-camera.global_transform.basis.z,
		exclude_rids
	)


func take_damage(amount: int) -> void:
	GameManager.apply_player_damage(amount, global_position)


func take_damage_from(amount: int, source_position: Vector3) -> void:
	GameManager.apply_player_damage(amount, source_position)


func _on_game_started() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_game_over(_final_stats: Dictionary) -> void:
	_is_dashing    = false
	collision_mask = DEFAULT_COLLISION_MASK
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
