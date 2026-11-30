extends CanvasLayer
## GameOverController.gd
## Overlay de alta prioridad (CanvasLayer layer=10) que muestra estadísticas finales.
## Se activa al recibir GameManager.game_over(final_stats).
## Permite reintentar o volver al menú principal.

@onready var _label_kills: Label    = $Background/CenterContainer/VBoxGameOver/LabelKills
@onready var _label_wave: Label     = $Background/CenterContainer/VBoxGameOver/LabelWave
@onready var _label_accuracy: Label = $Background/CenterContainer/VBoxGameOver/LabelAccuracy
@onready var _label_time: Label     = $Background/CenterContainer/VBoxGameOver/LabelTime
@onready var _btn_retry: Button     = $Background/CenterContainer/VBoxGameOver/BtnRetry
@onready var _btn_menu: Button      = $Background/CenterContainer/VBoxGameOver/BtnMenu


func _ready() -> void:
	visible = false

	# Conexión defensiva: game_over es señal extendida, no existe en el GameManager base
	if GameManager.has_signal("game_over"):
		GameManager.game_over.connect(_on_game_over)

	_btn_retry.pressed.connect(_on_retry)
	_btn_menu.pressed.connect(_on_menu)


func _on_game_over(final_stats: Dictionary) -> void:
	var kills: int       = final_stats.get("kills",         0)   as int
	var wave: int        = final_stats.get("wave",          1)   as int
	var accuracy: float  = final_stats.get("accuracy",      0.0) as float
	var time_s: float    = final_stats.get("time_survived", 0.0) as float

	_label_kills.text    = "BAJAS: %d" % kills
	_label_wave.text     = "OLEADA ALCANZADA: %d" % wave
	_label_accuracy.text = "PRECISIÓN: %d%%" % int(accuracy * 100.0)
	_label_time.text     = "TIEMPO: %.1fs" % time_s

	visible = true


func _on_retry() -> void:
	if GameManager.has_method("start_new_run"):
		GameManager.start_new_run()
	get_tree().change_scene_to_file("res://scenes/main/Main.tscn")


func _on_menu() -> void:
	if "current_state" in GameManager:
		GameManager.current_state = GameManager.GameState.MENU
	get_tree().change_scene_to_file("res://scenes/ui/MainMenu.tscn")
