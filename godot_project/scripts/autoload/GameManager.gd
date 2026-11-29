extends Node

enum GameState { MENU, PLAYING, PAUSED, GAME_OVER }

# --- SEÑALES BASE (Contrato original, NO renombrar) ---
signal player_health_changed(current_hp: int, max_hp: int)
signal weapon_fired(hit_enemy: bool, weapon_name: String)
signal enemy_killed(enemy_type: String)
signal director_decision_received(decision: Dictionary)
signal wave_completed(wave_number: int)

# --- SEÑALES EXTENDIDAS ---
signal game_started()
signal game_over(final_stats: Dictionary)
signal player_damaged(amount: int, source_position: Vector3)
signal wave_started(wave_number: int)
signal dash_used(cooldown_seconds: float)
signal director_status_changed(is_online: bool, provider: String)

# --- VARIABLES BASE ---
var player_hp: int = 100
var max_hp: int = 100
var shots_fired: int = 0
var shots_hit: int = 0
var kills_count: int = 0
var current_wave: int = 1

# --- ESTADO Y TELEMETRÍA ---
var current_state: GameState = GameState.MENU
var run_time_seconds: float = 0.0
var is_director_online: bool = false
var director_provider: String = "OFFLINE"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	if current_state == GameState.PLAYING:
		run_time_seconds += delta


func start_new_run() -> void:
	player_hp = max_hp
	shots_fired = 0
	shots_hit = 0
	kills_count = 0
	current_wave = 1
	run_time_seconds = 0.0
	current_state = GameState.PLAYING
	game_started.emit()
	player_health_changed.emit(player_hp, max_hp)
	wave_started.emit(current_wave)


func apply_player_damage(amount: int, source_position: Vector3 = Vector3.ZERO) -> void:
	if current_state != GameState.PLAYING or amount <= 0 or player_hp <= 0:
		return

	player_hp = clampi(player_hp - amount, 0, max_hp)
	player_health_changed.emit(player_hp, max_hp)
	player_damaged.emit(amount, source_position)

	if player_hp <= 0:
		current_state = GameState.GAME_OVER
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		game_over.emit(get_final_stats())


func heal_player(amount: int) -> void:
	if amount <= 0 or current_state != GameState.PLAYING:
		return

	player_hp = clampi(player_hp + amount, 0, max_hp)
	player_health_changed.emit(player_hp, max_hp)


func register_shot(hit: bool, weapon: String) -> void:
	shots_fired += 1
	if hit:
		shots_hit += 1
	weapon_fired.emit(hit, weapon)


func register_kill(enemy_type: String) -> void:
	kills_count += 1
	enemy_killed.emit(enemy_type)


func advance_wave() -> void:
	wave_completed.emit(current_wave)
	current_wave += 1
	wave_started.emit(current_wave)


func notify_director_decision(decision: Dictionary) -> void:
	director_decision_received.emit(decision)


func notify_director_status(is_online: bool, provider: String) -> void:
	is_director_online = is_online
	director_provider = provider
	director_status_changed.emit(is_online, provider)


func notify_dash(cooldown_seconds: float) -> void:
	dash_used.emit(cooldown_seconds)


func toggle_pause() -> void:
	if current_state == GameState.PLAYING:
		current_state = GameState.PAUSED
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif current_state == GameState.PAUSED:
		current_state = GameState.PLAYING
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func get_accuracy() -> float:
	if shots_fired == 0:
		return 0.0
	return float(shots_hit) / float(shots_fired)


func get_director_telemetry() -> Dictionary:
	return {
		"hp": player_hp,
		"max_hp": max_hp,
		"accuracy": get_accuracy(),
		"kills": kills_count,
		"wave": current_wave,
		"shots_fired": shots_fired,
		"time_survived": run_time_seconds,
	}


func get_final_stats() -> Dictionary:
	return {
		"kills": kills_count,
		"wave": current_wave,
		"accuracy": get_accuracy(),
		"time_survived": run_time_seconds,
	}
