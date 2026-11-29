extends Node3D

@onready var navigation_region: NavigationRegion3D = $NavigationRegion3D


func _ready() -> void:
	if navigation_region.navigation_mesh != null and navigation_region.navigation_mesh.get_polygon_count() == 0:
		navigation_region.bake_navigation_mesh(false)

	if GameManager.current_state == GameManager.GameState.MENU:
		GameManager.start_new_run()
