extends CanvasLayer
## HUDController.gd
## Controla todos los elementos del HUD en partida:
##   - Barra HP y label numérico
##   - Contador de oleada y bajas
##   - Precisión
##   - Indicador de Dash (cooldown visual)
##   - Mira central y Hitmarker
##   - Viñeta de daño
##   - Panel Némesis con efecto máquina de escribir

# --- Referencias a nodos (paths relativos dentro de HUD.tscn) ---
@onready var _hp_bar: ProgressBar           = $VBoxTopLeft/LifeBar/HPBar
@onready var _label_hp: Label               = $VBoxTopLeft/LifeBar/LabelHP
@onready var _label_oleada: Label           = $VBoxTopLeft/LabelOleada
@onready var _label_bajas: Label            = $VBoxTopLeft/LabelBajas
@onready var _label_accuracy: Label         = $VBoxTopLeft/LabelAccuracy
@onready var _label_dash_status: Label      = $VBoxTopLeft/DashIndicator/LabelDashStatus
@onready var _dash_bar: ProgressBar         = $VBoxTopLeft/DashIndicator/DashBar
@onready var _hitmarker: Control            = $Crosshair/Hitmarker
@onready var _damage_vignette: ColorRect    = $DamageVignette
@onready var _label_director_status: Label  = $NemesisPanel/VBoxNemesis/LabelDirectorStatus
@onready var _label_taunt: Label            = $NemesisPanel/VBoxNemesis/LabelTaunt

# --- Estado interno ---
var _kills_count: int = 0
var _dash_timer: float = 0.0
var _dash_cooldown: float = 1.4

var _taunt_tween: Tween = null
var _damage_tween: Tween = null
var _hitmarker_tween: Tween = null
var _wave_tween: Tween = null
var _dash_tween: Tween = null
var _hp_color_tween: Tween = null

const COLOR_HP_OK: Color      = Color(0.2, 0.9, 0.3, 1.0)
const COLOR_HP_CRIT: Color    = Color(1.0, 0.15, 0.1, 1.0)
const COLOR_ONLINE: Color     = Color(0.0, 1.0, 0.4, 1.0)
const COLOR_OFFLINE: Color    = Color(1.0, 0.65, 0.0, 1.0)
const COLOR_DASH_READY: Color = Color(1.0, 1.0, 1.0, 1.0)
const COLOR_DASH_CD: Color    = Color(0.4, 0.4, 0.4, 1.0)


func _ready() -> void:
	# Inicializar estado visual
	_hitmarker.modulate.a = 0.0
	_damage_vignette.color = Color(0.85, 0.0, 0.0, 0.0)
	_label_taunt.visible_characters = 0
	_dash_bar.min_value = 0.0
	_dash_bar.max_value = 1.0
	_dash_bar.value = 1.0
	_label_dash_status.text = "DASH: LISTO"
	_label_dash_status.modulate = COLOR_DASH_READY

	# Señales base (siempre presentes en GameManager)
	GameManager.player_health_changed.connect(_on_health_changed)
	GameManager.weapon_fired.connect(_on_weapon_fired)
	GameManager.enemy_killed.connect(_on_enemy_killed)
	GameManager.director_decision_received.connect(_on_director_decision)

	# Señales extendidas (verificación defensiva para ejecución aislada en feat/ui-polish)
	if GameManager.has_signal("wave_started"):
		GameManager.wave_started.connect(_on_wave_started)
	if GameManager.has_signal("player_damaged"):
		GameManager.player_damaged.connect(_on_player_damaged)
	if GameManager.has_signal("dash_used"):
		GameManager.dash_used.connect(_on_dash_used)
	if GameManager.has_signal("director_status_changed"):
		GameManager.director_status_changed.connect(_on_director_status)

	# Valores iniciales
	_on_health_changed(GameManager.player_hp, GameManager.max_hp)
	_label_oleada.text = "OLEADA: %d" % GameManager.current_wave
	_label_bajas.text = "BAJAS: 0"
	_label_accuracy.text = "PRECISIÓN: 0%"
	if GameManager.get("is_director_online") == true:
		_on_director_status(true, str(GameManager.get("director_provider")))


func _process(delta: float) -> void:
	if _dash_timer > 0.0:
		_dash_timer -= delta
		if _dash_timer <= 0.0:
			_dash_timer = 0.0
			_dash_bar.value = 1.0
			_label_dash_status.text = "DASH: LISTO"
			_label_dash_status.modulate = COLOR_DASH_READY
		else:
			_dash_bar.value = 1.0 - (_dash_timer / _dash_cooldown)


# --- Handlers de señales ---

func _on_health_changed(current_hp: int, max_hp: int) -> void:
	_hp_bar.max_value = float(max_hp)
	_hp_bar.value = float(current_hp)
	_label_hp.text = "%d / %d" % [current_hp, max_hp]

	var target_color: Color = COLOR_HP_OK if current_hp >= 30 else COLOR_HP_CRIT
	if _hp_bar.modulate != target_color:
		if _hp_color_tween != null and _hp_color_tween.is_valid():
			_hp_color_tween.kill()
		_hp_color_tween = create_tween()
		_hp_color_tween.tween_property(_hp_bar, "modulate", target_color, 0.25)


func _on_weapon_fired(hit: bool, _weapon: String) -> void:
	# Actualizar precisión
	_label_accuracy.text = "PRECISIÓN: %d%%" % int(GameManager.get_accuracy() * 100.0)

	if not hit:
		return

	# Hitmarker flash 0.12s
	if _hitmarker_tween != null and _hitmarker_tween.is_valid():
		_hitmarker_tween.kill()
	_hitmarker.modulate.a = 1.0
	_hitmarker_tween = create_tween()
	_hitmarker_tween.tween_property(_hitmarker, "modulate:a", 0.0, 0.12)


func _on_enemy_killed(_type: String) -> void:
	_kills_count += 1
	_label_bajas.text = "BAJAS: %d" % _kills_count


func _on_wave_started(wave_number: int) -> void:
	_label_oleada.text = "OLEADA: %d" % wave_number

	# Flash de escala 1.0 → 1.25 → 1.0 en 0.3s
	if _wave_tween != null and _wave_tween.is_valid():
		_wave_tween.kill()
	_label_oleada.scale = Vector2.ONE
	_wave_tween = create_tween()
	_wave_tween.tween_property(_label_oleada, "scale", Vector2(1.25, 1.25), 0.15)
	_wave_tween.tween_property(_label_oleada, "scale", Vector2.ONE, 0.15)


func _on_player_damaged(_amount: int, _pos: Vector3) -> void:
	# Reiniciar tween si ya estaba activo
	if _damage_tween != null and _damage_tween.is_valid():
		_damage_tween.kill()
	_damage_vignette.color = Color(0.85, 0.0, 0.0, 0.0)
	_damage_tween = create_tween()
	_damage_tween.tween_property(_damage_vignette, "color:a", 0.45, 0.1)
	_damage_tween.tween_property(_damage_vignette, "color:a", 0.0,  0.3)


func _on_director_decision(decision: Dictionary) -> void:
	var taunt: String = decision.get("taunt", "") as String
	if taunt == "":
		return
	# Truncar por seguridad
	if taunt.length() > 120:
		taunt = taunt.substr(0, 120)

	_label_taunt.text = taunt
	_label_taunt.visible_characters = 0

	# Reiniciar tween máquina de escribir
	if _taunt_tween != null and _taunt_tween.is_valid():
		_taunt_tween.kill()
	_taunt_tween = create_tween()
	_taunt_tween.tween_property(_label_taunt, "visible_characters", taunt.length(), 2.5)


func _on_director_status(is_online: bool, provider: String) -> void:
	if is_online:
		_label_director_status.text = "[IA ONLINE] %s" % provider
		_label_director_status.modulate = COLOR_ONLINE
	else:
		_label_director_status.text = "[MODO OFFLINE]"
		_label_director_status.modulate = COLOR_OFFLINE


func _on_dash_used(cooldown_seconds: float) -> void:
	_dash_cooldown = cooldown_seconds
	_dash_timer = cooldown_seconds
	_label_dash_status.text = "DASH: COOLDOWN"
	_label_dash_status.modulate = COLOR_DASH_CD
	_dash_bar.value = 0.0
