extends Node
## Director Táctico NÉMESIS.
## Cada 18 s envía la telemetría del jugador a Groq o Gemini (capa gratuita) y re-emite
## una decisión JSON saneada vía GameManager. Ante cualquier fallo usa un respaldo offline.

const DECISION_INTERVAL: float = 18.0
const HTTP_TIMEOUT: float = 4.5
const MAX_TAUNT_LENGTH: int = 120
const MIN_SPAWN_COUNT: int = 1
const MAX_SPAWN_COUNT: int = 8
const MIN_SPEED_MULTIPLIER: float = 0.8
const MAX_SPEED_MULTIPLIER: float = 1.6
const VALID_ENEMY_TYPES: Array[String] = ["rusher", "tank", "shooter"]
const DEFAULT_ENEMY_TYPE: String = "rusher"
const DEFAULT_TAUNT: String = "Némesis recalcula tu patrón de combate. No hay escapatoria."

const PROVIDER_GROQ: String = "GROQ"
const PROVIDER_GEMINI: String = "GEMINI"
const PROVIDER_OFFLINE: String = "OFFLINE"

const GROQ_URL: String = "https://api.groq.com/openai/v1/chat/completions"
const GROQ_MODEL: String = "llama-3.1-8b-instant"
const GEMINI_URL: String = "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent"

const ENV_KEY_API: String = "NEMESIS_API_KEY"
const ENV_KEY_PROVIDER: String = "NEMESIS_PROVIDER"
const USER_ENV_FILE: String = "user://nemesis.env"

const SYSTEM_PROMPT: String = "Eres NÉMESIS, el director táctico hostil de un FPS arena estilo DOOM. Analiza la telemetría del jugador y decide la siguiente oleada para desafiarlo sin hacerla imposible. Responde SOLO con un objeto JSON válido con exactamente estas claves: \"taunt\" (burla amenazante en español, máximo 120 caracteres), \"enemy_type\" (\"rusher\", \"tank\" o \"shooter\"), \"spawn_count\" (entero de 1 a 8) y \"speed_multiplier\" (número de 0.8 a 1.6). Tácticas: precisión alta -> shooter o tank; vida baja -> rusher veloces para rematar; jugador dominante -> más enemigos y más velocidad."

const OFFLINE_TAUNTS_FINISH: Array[String] = [
	"Te queda poca sangre, sujeto. Mis cazadores huelen tu miedo.",
	"Tu armadura está rota. Envío una jauría para rematarte.",
	"Respiras con dificultad. Terminemos esto rápido.",
]
const OFFLINE_TAUNTS_PRECISION: Array[String] = [
	"Precisión del %d%%. Interesante. Probemos contra blindaje pesado.",
	"Apuntas bien, sujeto. Veamos si esquivas fuego cruzado.",
	"Tu puntería me irrita. Despliego unidades de contención.",
]
const OFFLINE_TAUNTS_BALANCED: Array[String] = [
	"Oleada %d. Sigues vivo por pura estadística.",
	"Ajusto parámetros. Tu patrón de combate es predecible.",
	"Cada bala que fallas alimenta mis cálculos.",
]

var _api_key: String = ""
var _provider: String = PROVIDER_OFFLINE
var _decision_timer: Timer = null
var _http_request: HTTPRequest = null
var _request_in_flight: bool = false
var _pending_telemetry: Dictionary = {}
var _offline_rotation_index: int = 0
var _last_decision: Dictionary = {}
var _playing_state_value: int = -1


func _ready() -> void:
	_load_api_config()

	_http_request = HTTPRequest.new()
	_http_request.name = "DirectorHTTPRequest"
	_http_request.timeout = HTTP_TIMEOUT
	add_child(_http_request)
	_http_request.request_completed.connect(_on_request_completed)

	_decision_timer = Timer.new()
	_decision_timer.name = "DecisionTimer"
	_decision_timer.wait_time = DECISION_INTERVAL
	_decision_timer.one_shot = false
	_decision_timer.autostart = true
	add_child(_decision_timer)
	_decision_timer.timeout.connect(_on_decision_timer_timeout)

	if GameManager.has_signal("game_started"):
		GameManager.connect("game_started", _on_game_started)

	if _api_key.is_empty():
		_notify_status.call_deferred(false, PROVIDER_OFFLINE)


## Proveedor configurado ("GROQ", "GEMINI" u "OFFLINE" si no hay API key).
func get_provider() -> String:
	return _provider


func get_last_decision() -> Dictionary:
	return _last_decision.duplicate()


## Fuerza un ciclo de decisión inmediato (útil para depuración y pruebas).
func request_decision() -> void:
	if _request_in_flight:
		return
	var telemetry: Dictionary = _collect_telemetry()
	if _api_key.is_empty():
		_apply_offline_decision(telemetry)
		return
	if _send_request(telemetry) != OK:
		_apply_offline_decision(telemetry)


## Valida una decisión cruda contra el esquema estricto de la Sección 5.1 de ARCHITECTURE.md.
## Devuelve {} si el valor no contiene ninguna clave reconocible.
func sanitize_decision(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var source: Dictionary = raw
	if not (source.has("taunt") or source.has("enemy_type") or source.has("spawn_count") or source.has("speed_multiplier")):
		return {}

	var taunt: String = str(source.get("taunt", "")).replace("\n", " ").replace("\r", " ").strip_edges()
	if taunt.is_empty():
		taunt = DEFAULT_TAUNT
	if taunt.length() > MAX_TAUNT_LENGTH:
		taunt = taunt.substr(0, MAX_TAUNT_LENGTH).strip_edges()

	var enemy_type: String = str(source.get("enemy_type", "")).strip_edges().to_lower()
	if not enemy_type in VALID_ENEMY_TYPES:
		enemy_type = DEFAULT_ENEMY_TYPE

	var spawn_count: int = clampi(_to_int(source.get("spawn_count"), 3), MIN_SPAWN_COUNT, MAX_SPAWN_COUNT)
	var speed_multiplier: float = clampf(_to_float(source.get("speed_multiplier"), 1.0), MIN_SPEED_MULTIPLIER, MAX_SPEED_MULTIPLIER)

	return {
		"taunt": taunt,
		"enemy_type": enemy_type,
		"spawn_count": spawn_count,
		"speed_multiplier": speed_multiplier,
	}


## Extrae y sanea el objeto JSON de un texto que puede venir envuelto en ```json ... ```.
func parse_decision_text(text: String) -> Dictionary:
	var start: int = text.find("{")
	var end: int = text.rfind("}")
	if start == -1 or end <= start:
		return {}
	return sanitize_decision(_parse_json_quiet(text.substr(start, end - start + 1)))


## Interpreta el cuerpo HTTP completo de Groq (OpenAI-compatible) o Gemini.
func parse_provider_response(body_text: String, provider: String) -> Dictionary:
	var envelope: Variant = _parse_json_quiet(body_text)
	if not envelope is Dictionary:
		return {}
	var content: String = _extract_message_content(envelope, provider)
	if content.is_empty():
		return {}
	return parse_decision_text(content)


func _on_decision_timer_timeout() -> void:
	if _request_in_flight or not _is_game_active():
		return
	request_decision()


func _on_game_started() -> void:
	if _request_in_flight:
		_http_request.cancel_request()
		_request_in_flight = false
	_offline_rotation_index = 0
	_decision_timer.start(DECISION_INTERVAL)
	# Primera decisión rápida: 2 s tras arrancar para que el Némesis hable de inmediato
	var quick_timer: SceneTreeTimer = get_tree().create_timer(2.0)
	quick_timer.timeout.connect(request_decision)


func _send_request(telemetry: Dictionary) -> Error:
	var user_prompt: String = _build_user_prompt(telemetry)
	var url: String = GROQ_URL
	var headers: PackedStringArray = PackedStringArray(["Content-Type: application/json"])
	var payload: Dictionary = {}

	if _provider == PROVIDER_GEMINI:
		url = GEMINI_URL
		headers.append("x-goog-api-key: %s" % _api_key)
		payload = {
			"systemInstruction": {"parts": [{"text": SYSTEM_PROMPT}]},
			"contents": [{"role": "user", "parts": [{"text": user_prompt}]}],
			"generationConfig": {
				"responseMimeType": "application/json",
				"responseSchema": {
					"type": "OBJECT",
					"properties": {
						"taunt": {"type": "STRING"},
						"enemy_type": {"type": "STRING", "enum": VALID_ENEMY_TYPES},
						"spawn_count": {"type": "INTEGER"},
						"speed_multiplier": {"type": "NUMBER"},
					},
					"required": ["taunt", "enemy_type", "spawn_count", "speed_multiplier"],
				},
				"temperature": 0.9,
				"maxOutputTokens": 200,
				"thinkingConfig": {"thinkingBudget": 0},
			},
		}
	else:
		headers.append("Authorization: Bearer %s" % _api_key)
		payload = {
			"model": GROQ_MODEL,
			"messages": [
				{"role": "system", "content": SYSTEM_PROMPT},
				{"role": "user", "content": user_prompt},
			],
			"temperature": 0.9,
			"max_tokens": 160,
			"response_format": {"type": "json_object"},
		}

	var err: Error = _http_request.request(url, headers, HTTPClient.METHOD_POST, JSON.stringify(payload))
	if err == OK:
		_request_in_flight = true
		_pending_telemetry = telemetry
	else:
		push_warning("AIDirector: no se pudo iniciar la petición HTTP (error %d). Usando modo offline." % err)
	return err


func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_request_in_flight = false
	var telemetry: Dictionary = _pending_telemetry
	_pending_telemetry = {}
	if not _is_game_active():
		return

	var decision: Dictionary = {}
	if result == HTTPRequest.RESULT_SUCCESS and response_code == 200:
		decision = parse_provider_response(body.get_string_from_utf8(), _provider)

	if decision.is_empty():
		push_warning("AIDirector: respuesta inválida de %s (result=%d, http=%d). Usando modo offline." % [_provider, result, response_code])
		if response_code == 401 or response_code == 403:
			push_warning("AIDirector: API key rechazada; se desactiva la IA online hasta reiniciar.")
			_api_key = ""
			_provider = PROVIDER_OFFLINE
		_apply_offline_decision(telemetry)
		return

	_notify_status(true, _provider)
	_dispatch_decision(decision)


func _apply_offline_decision(telemetry: Dictionary) -> void:
	_notify_status(false, PROVIDER_OFFLINE)
	_dispatch_decision(_generate_offline_decision(telemetry))


## Heurística táctica determinista (Sección 5.2.3 de ARCHITECTURE.md). Sin red ni aleatoriedad.
func _generate_offline_decision(telemetry: Dictionary) -> Dictionary:
	var hp: int = _to_int(telemetry.get("hp"), 100)
	var max_hp: int = maxi(_to_int(telemetry.get("max_hp"), 100), 1)
	var hp_percent: float = float(hp) * 100.0 / float(max_hp)
	var accuracy: float = _to_float(telemetry.get("accuracy"), 0.0)
	var wave: int = maxi(_to_int(telemetry.get("wave"), 1), 1)
	var rotation_index: int = _offline_rotation_index
	_offline_rotation_index += 1

	var decision: Dictionary = {}
	if hp_percent < 35.0:
		decision = {
			"taunt": OFFLINE_TAUNTS_FINISH[rotation_index % OFFLINE_TAUNTS_FINISH.size()],
			"enemy_type": "rusher",
			"spawn_count": 2 if wave < 3 else 3,
			"speed_multiplier": 1.35,
		}
	elif accuracy >= 0.55 and hp_percent >= 60.0:
		var taunt_template: String = OFFLINE_TAUNTS_PRECISION[rotation_index % OFFLINE_TAUNTS_PRECISION.size()]
		decision = {
			"taunt": taunt_template % roundi(accuracy * 100.0) if taunt_template.contains("%d") else taunt_template,
			"enemy_type": "shooter" if rotation_index % 2 == 0 else "tank",
			"spawn_count": clampi(3 + floori((wave - 1) / 2.0), 3, 5),
			"speed_multiplier": 1.25,
		}
	else:
		var enemy_type: String = VALID_ENEMY_TYPES[rotation_index % VALID_ENEMY_TYPES.size()]
		var base_count: int = 2 + floori(wave / 2.0)
		if enemy_type == "tank":
			base_count -= 1
		var taunt_template: String = OFFLINE_TAUNTS_BALANCED[rotation_index % OFFLINE_TAUNTS_BALANCED.size()]
		decision = {
			"taunt": taunt_template % wave if taunt_template.contains("%d") else taunt_template,
			"enemy_type": enemy_type,
			"spawn_count": clampi(base_count, 1, 6),
			"speed_multiplier": clampf(0.95 + 0.05 * float(wave - 1), MIN_SPEED_MULTIPLIER, 1.45),
		}
	return sanitize_decision(decision)


func _dispatch_decision(decision: Dictionary) -> void:
	_last_decision = decision.duplicate()
	if GameManager.has_method("notify_director_decision"):
		GameManager.call("notify_director_decision", decision)
	else:
		GameManager.director_decision_received.emit(decision)


func _notify_status(is_online: bool, provider: String) -> void:
	if GameManager.has_method("notify_director_status"):
		GameManager.call("notify_director_status", is_online, provider)
	elif GameManager.has_signal("director_status_changed"):
		GameManager.emit_signal("director_status_changed", is_online, provider)


func _collect_telemetry() -> Dictionary:
	if GameManager.has_method("get_director_telemetry"):
		var telemetry: Variant = GameManager.call("get_director_telemetry")
		if telemetry is Dictionary:
			return telemetry
	return {
		"hp": GameManager.player_hp,
		"max_hp": GameManager.max_hp,
		"accuracy": GameManager.get_accuracy(),
		"kills": GameManager.kills_count,
		"wave": GameManager.current_wave,
		"shots_fired": GameManager.shots_fired,
	}


func _build_user_prompt(telemetry: Dictionary) -> String:
	return "Telemetría del sujeto: vida %d/%d, precisión %d%%, bajas %d, oleada %d, disparos %d, tiempo %d s. Decide la siguiente oleada y responde solo con el JSON." % [
		_to_int(telemetry.get("hp"), 0),
		_to_int(telemetry.get("max_hp"), 100),
		roundi(_to_float(telemetry.get("accuracy"), 0.0) * 100.0),
		_to_int(telemetry.get("kills"), 0),
		_to_int(telemetry.get("wave"), 1),
		_to_int(telemetry.get("shots_fired"), 0),
		roundi(_to_float(telemetry.get("time_survived"), 0.0)),
	]


func _extract_message_content(envelope: Dictionary, provider: String) -> String:
	if provider == PROVIDER_GEMINI:
		var candidates: Variant = envelope.get("candidates")
		if not candidates is Array or (candidates as Array).is_empty():
			return ""
		var candidate: Variant = (candidates as Array)[0]
		if not candidate is Dictionary:
			return ""
		var content: Variant = (candidate as Dictionary).get("content")
		if not content is Dictionary:
			return ""
		var parts: Variant = (content as Dictionary).get("parts")
		if not parts is Array or (parts as Array).is_empty():
			return ""
		var part: Variant = (parts as Array)[0]
		if not part is Dictionary:
			return ""
		return str((part as Dictionary).get("text", ""))

	var choices: Variant = envelope.get("choices")
	if not choices is Array or (choices as Array).is_empty():
		return ""
	var choice: Variant = (choices as Array)[0]
	if not choice is Dictionary:
		return ""
	var message: Variant = (choice as Dictionary).get("message")
	if not message is Dictionary:
		return ""
	return str((message as Dictionary).get("content", ""))


func _is_game_active() -> bool:
	var state: Variant = GameManager.get("current_state")
	if state == null:
		return GameManager.player_hp > 0 and get_tree().get_first_node_in_group("player") != null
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


func _load_api_config() -> void:
	var file_values: Dictionary = {}
	for path: String in _get_env_file_candidates():
		if file_values.has(ENV_KEY_API):
			break
		_merge_env_file(path, file_values)

	var key: String = OS.get_environment(ENV_KEY_API).strip_edges()
	if key.is_empty():
		key = str(file_values.get(ENV_KEY_API, "")).strip_edges()
	var provider_hint: String = OS.get_environment(ENV_KEY_PROVIDER).strip_edges()
	if provider_hint.is_empty():
		provider_hint = str(file_values.get(ENV_KEY_PROVIDER, "")).strip_edges()

	_api_key = key
	_provider = _resolve_provider(key, provider_hint)


func _resolve_provider(key: String, provider_hint: String) -> String:
	if key.is_empty():
		return PROVIDER_OFFLINE
	var hint: String = provider_hint.to_upper()
	if hint == PROVIDER_GROQ or hint == PROVIDER_GEMINI:
		return hint
	if key.begins_with("AIza"):
		return PROVIDER_GEMINI
	return PROVIDER_GROQ


func _get_env_file_candidates() -> PackedStringArray:
	var candidates: PackedStringArray = PackedStringArray([USER_ENV_FILE])
	var project_dir: String = ProjectSettings.globalize_path("res://")
	if not project_dir.is_empty():
		candidates.append(project_dir.path_join(".env"))
		candidates.append(project_dir.path_join("../.env").simplify_path())
	if not OS.has_feature("editor"):
		candidates.append(OS.get_executable_path().get_base_dir().path_join(".env"))
	return candidates


func _merge_env_file(path: String, into: Dictionary) -> void:
	if not FileAccess.file_exists(path):
		return
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return
	while not file.eof_reached():
		var line: String = file.get_line().strip_edges()
		if line.is_empty() or line.begins_with("#"):
			continue
		if line.begins_with("export "):
			line = line.substr(7).strip_edges()
		var separator: int = line.find("=")
		if separator <= 0:
			continue
		var key: String = line.substr(0, separator).strip_edges()
		var value: String = line.substr(separator + 1).strip_edges()
		if value.length() >= 2 and ((value.begins_with("\"") and value.ends_with("\"")) or (value.begins_with("'") and value.ends_with("'"))):
			value = value.substr(1, value.length() - 2)
		if not into.has(key):
			into[key] = value


func _parse_json_quiet(text: String) -> Variant:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return null
	return json.data


func _to_int(value: Variant, fallback: int) -> int:
	match typeof(value):
		TYPE_INT:
			return value
		TYPE_FLOAT:
			var number: float = value
			return fallback if is_nan(number) or is_inf(number) else roundi(number)
		TYPE_STRING, TYPE_STRING_NAME:
			var text: String = str(value).strip_edges()
			return roundi(text.to_float()) if text.is_valid_float() else fallback
	return fallback


func _to_float(value: Variant, fallback: float) -> float:
	match typeof(value):
		TYPE_INT:
			return float(value)
		TYPE_FLOAT:
			var number: float = value
			return fallback if is_nan(number) or is_inf(number) else number
		TYPE_STRING, TYPE_STRING_NAME:
			var text: String = str(value).strip_edges()
			return text.to_float() if text.is_valid_float() else fallback
	return fallback
