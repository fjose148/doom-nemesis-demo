extends CanvasLayer
## MainMenuController.gd
## Lógica de la pantalla de menú principal.
## Muestra estado de la API key de Némesis.
## BtnPlay → GameManager.start_new_run() + cambio a Main.tscn
## BtnQuit → quit()

@onready var _btn_play: Button       = $CenterContainer/VBoxMenu/BtnPlay
@onready var _btn_quit: Button       = $CenterContainer/VBoxMenu/BtnQuit
@onready var _label_ai_status: Label = $CenterContainer/VBoxMenu/LabelAIStatus
@onready var _label_subtitle: Label  = $CenterContainer/VBoxMenu/LabelSubtitle

# Colores del subtítulo según estado IA
const COLOR_SUBTITLE_BASE: Color  = Color(0.75, 0.65, 0.55, 1.0)
const COLOR_SUBTITLE_ONLINE: Color = Color(0.0, 0.9, 0.5, 1.0)

var _intro_tween: Tween = null


func _ready() -> void:
	_btn_play.pressed.connect(_on_play_pressed)
	_btn_quit.pressed.connect(_on_quit_pressed)
	_update_ai_status()
	_play_subtitle_intro()


func _update_ai_status() -> void:
	var provider: String = ""
	var director: Node = get_node_or_null("/root/AIDirector")
	if director != null and director.has_method("get_provider"):
		provider = str(director.call("get_provider"))

	var api_key: String = OS.get_environment("NEMESIS_API_KEY")
	if api_key != "" or (provider != "" and provider != "OFFLINE"):
		_label_ai_status.text = "IA: ONLINE (%s)" % provider if provider != "" and provider != "OFFLINE" else "IA: ONLINE"
		_label_ai_status.modulate = Color(0.0, 1.0, 0.4, 1.0)
		_label_subtitle.modulate.a = 0.0  # se anima en _play_subtitle_intro
	else:
		_label_ai_status.text = "IA: OFFLINE (modo local)"
		_label_ai_status.modulate = Color(1.0, 0.65, 0.0, 1.0)


func _play_subtitle_intro() -> void:
	# El subtítulo arranca invisible y hace fade-in con un ligero retraso
	# respecto al título, dando sensación de aparición cinematográfica.
	_label_subtitle.modulate.a = 0.0

	if _intro_tween != null and _intro_tween.is_valid():
		_intro_tween.kill()

	_intro_tween = create_tween()
	# Espera 0.6 s mientras el jugador lee el título principal
	_intro_tween.tween_interval(0.6)
	# Fade-in suave de 1.4 s
	_intro_tween.tween_property(
		_label_subtitle, "modulate:a", 1.0, 1.4
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	# Pulso sutil: baja a 0.65 de alpha y vuelve a 1.0 (loop manual x2)
	_intro_tween.tween_property(
		_label_subtitle, "modulate:a", 0.65, 0.9
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_intro_tween.tween_property(
		_label_subtitle, "modulate:a", 1.0, 0.9
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_intro_tween.tween_property(
		_label_subtitle, "modulate:a", 0.65, 0.9
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_intro_tween.tween_property(
		_label_subtitle, "modulate:a", 1.0, 0.9
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _on_play_pressed() -> void:
	if GameManager.has_method("start_new_run"):
		GameManager.start_new_run()
	get_tree().change_scene_to_file("res://scenes/main/Main.tscn")


func _on_quit_pressed() -> void:
	get_tree().quit()
