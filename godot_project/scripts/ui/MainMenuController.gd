extends CanvasLayer
## MainMenuController.gd
## Lógica de la pantalla de menú principal.
## Muestra estado de la API key de Némesis.
## BtnPlay → GameManager.start_new_run() + cambio a Main.tscn
## BtnQuit → quit()

@onready var _btn_play: Button    = $CenterContainer/VBoxMenu/BtnPlay
@onready var _btn_quit: Button    = $CenterContainer/VBoxMenu/BtnQuit
@onready var _label_ai_status: Label = $CenterContainer/VBoxMenu/LabelAIStatus


func _ready() -> void:
	_btn_play.pressed.connect(_on_play_pressed)
	_btn_quit.pressed.connect(_on_quit_pressed)
	_update_ai_status()


func _update_ai_status() -> void:
	var api_key: String = OS.get_environment("NEMESIS_API_KEY")
	if api_key != "":
		_label_ai_status.text = "IA: ONLINE"
		_label_ai_status.modulate = Color(0.0, 1.0, 0.4, 1.0)
	else:
		_label_ai_status.text = "IA: OFFLINE (modo local)"
		_label_ai_status.modulate = Color(1.0, 0.65, 0.0, 1.0)


func _on_play_pressed() -> void:
	if GameManager.has_method("start_new_run"):
		GameManager.start_new_run()
	get_tree().change_scene_to_file("res://scenes/main/Main.tscn")


func _on_quit_pressed() -> void:
	get_tree().quit()
