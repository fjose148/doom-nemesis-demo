class_name WaveSpawner
extends Node
## Instancia enemigos según las decisiones del Director Táctico, respetando el
## presupuesto de 12 enemigos activos (MX450 / 60 FPS) y escalonando los spawns.

const MAX_ACTIVE_ENEMIES: int = 12
const SPAWN_STAGGER_SECONDS: float = 0.25
const INITIAL_SPAWN_DELAY: float = 2.0
const INITIAL_SPAWN_TYPE: String = "rusher"
const INITIAL_SPAWN_COUNT: int = 3
const DECISIONS_PER_WAVE: int = 2
const MIN_BATCHES_TO_CLEAR_WAVE: int = 2
const MIN_PLAYER_DISTANCE: float = 8.0
const SPAWN_JITTER_RADIUS: float = 0.5

@export var rusher_scene: PackedScene = preload("res://scenes/enemies/EnemyRusher.tscn")
@export var tank_scene: PackedScene = preload("res://scenes/enemies/EnemyTank.tscn")
@export var shooter_scene: PackedScene = preload("res://scenes/enemies/EnemyShooter.tscn")

var _spawn_queue: Array[Dictionary] = []
var _decisions_this_wave: int = 0
var _spawn_batches_this_wave: int = 0
var _last_spawn_point: Node3D = null
var _stagger_timer: Timer = null
var _initial_spawn_timer: Timer = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _playing_state_value: int = -1


func _ready() -> void:
	_rng.randomize()

	_stagger_timer = Timer.new()
	_stagger_timer.name = "StaggerTimer"
	_stagger_timer.wait_time = SPAWN_STAGGER_SECONDS
	_stagger_timer.one_shot = false
	add_child(_stagger_timer)
	_stagger_timer.timeout.connect(_spawn_next_in_queue)

	_initial_spawn_timer = Timer.new()
	_initial_spawn_timer.name = "InitialSpawnTimer"
	_initial_spawn_timer.wait_time = INITIAL_SPAWN_DELAY
	_initial_spawn_timer.one_shot = true
	add_child(_initial_spawn_timer)
	_initial_spawn_timer.timeout.connect(_on_initial_spawn_timeout)

	GameManager.director_decision_received.connect(_on_director_decision_received)
	GameManager.enemy_killed.connect(_on_enemy_killed)
	if GameManager.has_signal("game_started"):
		GameManager.connect("game_started", _on_game_started)

	if _is_game_active():
		_initial_spawn_timer.start()


func get_active_enemy_count() -> int:
	return get_tree().get_nodes_in_group("enemies").size()


func get_pending_spawn_count() -> int:
	return _spawn_queue.size()


func _on_director_decision_received(decision: Dictionary) -> void:
	if not _is_game_active():
		return
	var enemy_type: String = str(decision.get("enemy_type", INITIAL_SPAWN_TYPE))
	var spawn_count: int = clampi(_to_int(decision.get("spawn_count"), 1), 1, 8)
	var speed_multiplier: float = clampf(_to_float(decision.get("speed_multiplier"), 1.0), 0.8, 1.6)
	_queue_spawn_batch(enemy_type, spawn_count, speed_multiplier)

	_decisions_this_wave += 1
	if _decisions_this_wave >= DECISIONS_PER_WAVE:
		_advance_wave()


func _on_enemy_killed(_enemy_type: String) -> void:
	if _spawn_batches_this_wave >= MIN_BATCHES_TO_CLEAR_WAVE and _spawn_queue.is_empty() and get_active_enemy_count() == 0:
		_advance_wave()


func _on_game_started() -> void:
	_spawn_queue.clear()
	_stagger_timer.stop()
	_decisions_this_wave = 0
	_spawn_batches_this_wave = 0
	_last_spawn_point = null
	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		enemy.queue_free()
	_initial_spawn_timer.start()


func _on_initial_spawn_timeout() -> void:
	if _is_game_active():
		_queue_spawn_batch(INITIAL_SPAWN_TYPE, INITIAL_SPAWN_COUNT, 1.0)


func _queue_spawn_batch(enemy_type: String, count: int, speed_multiplier: float) -> int:
	var available_slots: int = MAX_ACTIVE_ENEMIES - get_active_enemy_count() - _spawn_queue.size()
	var to_queue: int = mini(count, available_slots)
	if to_queue <= 0:
		return 0
	for i: int in to_queue:
		_spawn_queue.append({"enemy_type": enemy_type, "speed_multiplier": speed_multiplier})
	_spawn_batches_this_wave += 1
	if _stagger_timer.is_stopped():
		_spawn_next_in_queue()
		if not _spawn_queue.is_empty():
			_stagger_timer.start()
	return to_queue


func _spawn_next_in_queue() -> void:
	if _spawn_queue.is_empty() or not _is_game_active():
		_spawn_queue.clear()
		_stagger_timer.stop()
		return
	var entry: Dictionary = _spawn_queue.pop_front()
	if get_active_enemy_count() < MAX_ACTIVE_ENEMIES:
		_spawn_enemy(str(entry.get("enemy_type", INITIAL_SPAWN_TYPE)), _to_float(entry.get("speed_multiplier"), 1.0))
	if _spawn_queue.is_empty():
		_stagger_timer.stop()


func _spawn_enemy(enemy_type: String, speed_multiplier: float) -> Node3D:
	var scene: PackedScene = _get_scene_for_type(enemy_type)
	var spawn_points: Array[Node3D] = _get_spawn_points()
	if scene == null or spawn_points.is_empty():
		push_warning("WaveSpawner: no hay escena para '%s' o no existen nodos en el grupo 'spawn_points'." % enemy_type)
		return null

	var enemy: Node3D = scene.instantiate() as Node3D
	var container: Node = get_tree().current_scene if get_tree().current_scene != null else get_parent()
	var spawn_position: Vector3 = _pick_spawn_position(spawn_points)
	# Posicionar antes de entrar al árbol: evita que el cuerpo aparezca un frame en el origen.
	if container is Node3D:
		enemy.position = (container as Node3D).global_transform.affine_inverse() * spawn_position
	else:
		enemy.position = spawn_position
	container.add_child(enemy)
	if enemy.has_method("apply_director_buff"):
		enemy.call("apply_director_buff", speed_multiplier)
	return enemy


func _pick_spawn_position(spawn_points: Array[Node3D]) -> Vector3:
	var candidates: Array[Node3D] = []
	var player: Node3D = get_tree().get_first_node_in_group("player") as Node3D
	if player != null:
		for point: Node3D in spawn_points:
			if point.global_position.distance_to(player.global_position) >= MIN_PLAYER_DISTANCE:
				candidates.append(point)
	if candidates.is_empty():
		candidates = spawn_points.duplicate()
	if candidates.size() > 1 and _last_spawn_point != null:
		candidates.erase(_last_spawn_point)

	var chosen: Node3D = candidates[_rng.randi_range(0, candidates.size() - 1)]
	_last_spawn_point = chosen
	var jitter: Vector3 = Vector3(_rng.randf_range(-SPAWN_JITTER_RADIUS, SPAWN_JITTER_RADIUS), 0.0, _rng.randf_range(-SPAWN_JITTER_RADIUS, SPAWN_JITTER_RADIUS))
	return chosen.global_position + jitter


func _get_spawn_points() -> Array[Node3D]:
	var points: Array[Node3D] = []
	for node: Node in get_tree().get_nodes_in_group("spawn_points"):
		if node is Node3D:
			points.append(node as Node3D)
	return points


func _get_scene_for_type(enemy_type: String) -> PackedScene:
	match enemy_type:
		"tank":
			return tank_scene
		"shooter":
			return shooter_scene
	return rusher_scene


func _advance_wave() -> void:
	_decisions_this_wave = 0
	_spawn_batches_this_wave = 0
	if GameManager.has_method("advance_wave"):
		GameManager.call("advance_wave")


func _is_game_active() -> bool:
	var state: Variant = GameManager.get("current_state")
	if state == null:
		return true
	return int(state) == _get_playing_state_value()


func _get_playing_state_value() -> int:
	if _playing_state_value < 0:
		_playing_state_value = 1
		var game_manager_script: Script = GameManager.get_script() as Script
		if game_manager_script != null:
			var game_state: Variant = game_manager_script.get_script_constant_map().get("GameState")
			if game_state is Dictionary:
				_playing_state_value = int((game_state as Dictionary).get("PLAYING", 1))
	return _playing_state_value


func _to_int(value: Variant, fallback: int) -> int:
	if value is int:
		return value
	if value is float:
		return roundi(value)
	if value is String and (value as String).is_valid_float():
		return roundi((value as String).to_float())
	return fallback


func _to_float(value: Variant, fallback: float) -> float:
	if value is float or value is int:
		return float(value)
	if value is String and (value as String).is_valid_float():
		return (value as String).to_float()
	return fallback
