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
@onready var _label_director_status: Label  = $NemesisPanel/VBoxNemesis/HBoxPortrait/VBoxDialog/LabelDirectorStatus
@onready var _label_taunt: Label            = $NemesisPanel/VBoxNemesis/HBoxPortrait/VBoxDialog/LabelTaunt
@onready var _portrait_rect: TextureRect    = $NemesisPanel/VBoxNemesis/HBoxPortrait/PortraitRect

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

	# Retrato holográfico CRT del Némesis
	_build_nemesis_portrait()

	# Señales base (siempre presentes en GameManager)
	GameManager.player_health_changed.connect(_on_health_changed)
	GameManager.weapon_fired.connect(_on_weapon_fired)
	GameManager.enemy_killed.connect(_on_enemy_killed)
	GameManager.director_decision_received.connect(_on_director_decision)

	# Señales extendidas (verificación defensiva para ejecución aislada en feat/ui-polish)
	if GameManager.has_signal("game_started"):
		GameManager.game_started.connect(_on_game_started)
	if GameManager.has_signal("wave_started"):
		GameManager.wave_started.connect(_on_wave_started)
	if GameManager.has_signal("player_damaged"):
		GameManager.player_damaged.connect(_on_player_damaged)
	if GameManager.has_signal("dash_used"):
		GameManager.dash_used.connect(_on_dash_used)
	if GameManager.has_signal("director_status_changed"):
		GameManager.director_status_changed.connect(_on_director_status)

	# Si el juego ya arrancó antes de que el HUD se instanciara, capturar el mouse ahora
	if GameManager.current_state == GameManager.GameState.PLAYING:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	# Sincronizar estado del Director al arrancar el HUD:
	# si el AIDirector ya tiene un estado conocido lo mostramos sin esperar la señal
	var director: Node = get_node_or_null("/root/AIDirector")
	if director != null:
		var provider: String = ""
		if director.has_method("get_provider"):
			provider = str(director.call("get_provider"))
		var is_online: bool = provider != "" and provider != "OFFLINE"
		_on_director_status(is_online, provider if provider != "" else "OFFLINE")
		# Forzar una decisión inmediata para que el Némesis hable desde el primer momento
		if is_online and director.has_method("request_decision"):
			director.call_deferred("request_decision")

	# Valores iniciales
	_on_health_changed(GameManager.player_hp, GameManager.max_hp)
	_label_oleada.text = "OLEADA: %d" % GameManager.current_wave
	_label_bajas.text = "BAJAS: 0"
	_label_accuracy.text = "PRECISIÓN: 0%"
	if GameManager.get("is_director_online") == true:
		_on_director_status(true, str(GameManager.get("director_provider")))


func _unhandled_input(event: InputEvent) -> void:
	# Permite recapturar el mouse haciendo clic izquierdo cuando el juego está activo
	# y el cursor quedó visible (p.ej. después de perder el foco o de un alt-tab).
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if GameManager.current_state == GameManager.GameState.PLAYING \
					and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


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

func _on_game_started() -> void:
	# Capturar el mouse en cuanto el GameManager confirma que el juego inició.
	# Esto resuelve la carrera entre Main.gd._ready() (que llama start_new_run)
	# y PlayerController._ready() (que chequea el estado del GameManager).
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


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


# ---------------------------------------------------------------------------
# Generación procedural del retrato holográfico CRT del Némesis (64×64 px)
# ---------------------------------------------------------------------------
# Paleta:
#   BG_DARK  — fondo casi negro con leve tinte cyan
#   CYAN     — cian brillante para bordes y líneas de silueta
#   GREEN    — verde neón para detalles interiores
#   SCAN     — franja oscura semitransparente para efecto scanline CRT
# ---------------------------------------------------------------------------
func _build_nemesis_portrait() -> void:
	const SIZE: int = 64

	# Colores base (RGBA8)
	var BG_DARK:  Color = Color(0.03, 0.06, 0.08, 1.0)
	var CYAN:     Color = Color(0.0,  0.95, 0.85, 1.0)
	var GREEN:    Color = Color(0.1,  1.0,  0.3,  1.0)
	var SCAN:     Color = Color(0.0,  0.0,  0.0,  0.45)

	var img: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	img.fill(BG_DARK)

	# --- Silueta cráneo cibernético ---
	# La imagen se construye con primitivos simples: elipses, rectángulos y líneas
	# dibujadas píxel a píxel para evitar dependencias externas.

	# Función auxiliar interna: dibuja un punto si está dentro del canvas
	# (GDScript no admite lambdas con captura de img, así que usamos un helper inline)

	# 1. Cráneo exterior: óvalo 44×46 centrado en (32, 28)
	_draw_ellipse_outline(img, 32, 28, 22, 23, CYAN)

	# 2. Relleno tenue interior del cráneo (aro interior más pequeño)
	_draw_ellipse_outline(img, 32, 28, 20, 21, Color(0.0, 0.4, 0.35, 1.0))

	# 3. Órbitas oculares: dos óvalos pequeños con relleno verde
	_fill_ellipse(img, 24, 27, 5, 4, Color(0.0, 0.08, 0.06, 1.0))
	_draw_ellipse_outline(img, 24, 27, 5, 4, CYAN)
	_fill_ellipse(img, 40, 27, 5, 4, Color(0.0, 0.08, 0.06, 1.0))
	_draw_ellipse_outline(img, 40, 27, 5, 4, CYAN)

	# Pupila/led verde en cada ojo
	_fill_ellipse(img, 24, 27, 2, 2, GREEN)
	_fill_ellipse(img, 40, 27, 2, 2, GREEN)

	# 4. Nariz: triángulo simple (3 líneas verticales)
	for dy: int in range(0, 5):
		var w: int = 1 + dy / 3
		for dx: int in range(-w, w + 1):
			_set_pixel_safe(img, 32 + dx, 33 + dy, CYAN)

	# 5. Mandíbula inferior — línea horizontal + dientes (segmentos verticales)
	for x: int in range(20, 45):
		_set_pixel_safe(img, x, 44, CYAN)
	# Dientes: 4 segmentos
	for t: int in [22, 27, 32, 37]:
		for dy: int in range(1, 4):
			_set_pixel_safe(img, t, 44 + dy, GREEN)

	# 6. Implante craneal superior: línea horizontal + 3 antenas
	for x: int in range(26, 39):
		_set_pixel_safe(img, x, 6, CYAN)
	for ax: int in [28, 32, 36]:
		for dy: int in range(1, 5):
			_set_pixel_safe(img, ax, 6 - dy, GREEN)

	# 7. Líneas de circuito en las mejillas (detalles cibernéticos)
	# Izquierda
	for x: int in range(10, 20):
		_set_pixel_safe(img, x, 32, Color(0.0, 0.6, 0.5, 1.0))
	for y: int in range(32, 40):
		_set_pixel_safe(img, 10, y, Color(0.0, 0.6, 0.5, 1.0))
	# Derecha
	for x: int in range(44, 54):
		_set_pixel_safe(img, x, 32, Color(0.0, 0.6, 0.5, 1.0))
	for y: int in range(32, 40):
		_set_pixel_safe(img, 53, y, Color(0.0, 0.6, 0.5, 1.0))

	# 8. Scanlines CRT: franja oscura cada 2 líneas horizontales
	for y: int in range(0, SIZE, 2):
		for x: int in range(0, SIZE):
			var current: Color = img.get_pixel(x, y)
			# Mezcla aditiva inversa: oscurece con alpha blend manual
			var r: float = current.r * (1.0 - SCAN.a)
			var g: float = current.g * (1.0 - SCAN.a)
			var b: float = current.b * (1.0 - SCAN.a)
			img.set_pixel(x, y, Color(r, g, b, 1.0))

	# 9. Borde exterior del frame (1 px)
	for x: int in range(0, SIZE):
		_set_pixel_safe(img, x, 0, CYAN)
		_set_pixel_safe(img, x, SIZE - 1, CYAN)
	for y: int in range(0, SIZE):
		_set_pixel_safe(img, 0, y, CYAN)
		_set_pixel_safe(img, SIZE - 1, y, CYAN)

	# Asignar textura al nodo
	_portrait_rect.texture = ImageTexture.create_from_image(img)


# Helpers geométricos puros — trabajan directamente sobre la Image recibida

func _set_pixel_safe(img: Image, x: int, y: int, color: Color) -> void:
	if x >= 0 and x < img.get_width() and y >= 0 and y < img.get_height():
		img.set_pixel(x, y, color)


func _draw_ellipse_outline(img: Image, cx: int, cy: int, rx: int, ry: int, color: Color) -> void:
	# Rasterización de elipse por parámetro (Bresenham adaptado con paso angular)
	var steps: int = 180
	for i: int in range(steps):
		var angle: float = (float(i) / float(steps)) * TAU
		var px: int = int(round(float(cx) + float(rx) * cos(angle)))
		var py: int = int(round(float(cy) + float(ry) * sin(angle)))
		_set_pixel_safe(img, px, py, color)


func _fill_ellipse(img: Image, cx: int, cy: int, rx: int, ry: int, color: Color) -> void:
	for dy: int in range(-ry, ry + 1):
		for dx: int in range(-rx, rx + 1):
			var nx: float = float(dx) / float(rx)
			var ny: float = float(dy) / float(ry)
			if nx * nx + ny * ny <= 1.0:
				_set_pixel_safe(img, cx + dx, cy + dy, color)
