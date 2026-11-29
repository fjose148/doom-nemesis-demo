# Reglas de Ingeniería Godot 4 — DOOM: PROTOCOLO NÉMESIS

Estas reglas son obligatorias para toda especificación (`requirements.md`, `design.md`, `tasks.md`) y código generado en la rama `feat/ui-polish`. Lee `docs/ARCHITECTURE.md` antes de crear archivos.

## 1. Estándares de GDScript 4 (Godot 4.7)
- **Tipado estático obligatorio:** Todas las variables, parámetros y retornos deben declarar tipo explícito (`var hp: int = 100`, `func _on_weapon_fired(hit: bool, weapon_name: String) -> void:`).
- **Sintaxis exclusiva de Godot 4:** Usa `@onready`, `@export`, `await`, `super()`, `Tween` vía `create_tween()`, y conexión moderna de señales (`GameManager.weapon_fired.connect(_on_weapon_fired)`). **Prohibido** usar sintaxis de Godot 3 (`onready`, `export`, `yield`, `connect("sig", self, "fn")`).
- **Nombres y estilo:** `snake_case` para variables/funciones/señales, `PascalCase` para clases y nodos, `UPPER_SNAKE_CASE` para constantes.

## 2. Desacoplamiento Estricto vía `GameManager`
- Toda comunicación entre UI/Audio/VFX y el juego ocurre **únicamente** a través de las señales y métodos públicos del Autoload `GameManager` (`res://scripts/autoload/GameManager.gd`):
  - Escuchar: `player_health_changed`, `weapon_fired`, `enemy_killed`, `director_decision_received`, `wave_started`, `wave_completed`, `player_damaged`, `game_started`, `game_over`, `director_status_changed`, `dash_used`.
  - Llamar: `GameManager.start_new_run()`, `GameManager.get_accuracy()`, `GameManager.get_final_stats()`.
- **Prohibido** acceder por ruta directa (`get_node("/root/Main/Player")`, `$"../Player"`, etc.) a nodos de `Player`, `EnemyAI`, `WaveSpawner` o `AIDirector`.
- **Nota sobre compilación aislada:** En la rama `feat/ui-polish`, `GameManager.gd` puede tener inicialmente solo las 5 señales base antes del merge final. Al conectar señales extendidas (`player_damaged`, `game_over`, `game_started`, `wave_started`, `director_status_changed`, `dash_used`), verifica defensivamente con `if GameManager.has_signal("..."): GameManager.connect("...", ...)` o usa los métodos existentes sin romper la ejecución aislada de `HUD.tscn`.

## 3. Propiedad de Archivos y Prohibiciones (Cero Conflictos Git)
- **SOLO puedes crear o modificar archivos en:**
  - `.kiro/specs/`
  - `godot_project/scenes/ui/`
  - `godot_project/scripts/ui/`
  - `godot_project/assets/audio/`
- **TERMINANTEMENTE PROHIBIDO crear, editar o borrar archivos en:**
  - `godot_project/scenes/player/` y `godot_project/scripts/player/`
  - `godot_project/scenes/main/`
  - `godot_project/scenes/enemies/` y `godot_project/scripts/enemies/`
  - `godot_project/scripts/autoload/` (incluyendo `GameManager.gd` y `AIDirector.gd`)
  - `godot_project/project.godot`

## 4. Arquitectura de Audio y `CameraShake` sin Tocar `Player`
- `AudioManager.gd` y `CameraShake.gd` deben vivir dentro de `godot_project/scripts/ui/` e instanciarse como nodos hijos dentro de `godot_project/scenes/ui/HUD.tscn`.
- `CameraShake.gd` debe aplicar el temblor consultando `var cam: Camera3D = get_viewport().get_camera_3d()` y modificando únicamente `cam.h_offset` y `cam.v_offset` (con decaimiento suave en `_process(delta)`). Si `cam == null` (ej. probando `HUD.tscn` aislado en 2D), debe retornar sin error.
- `AudioManager.gd` debe generar o reproducir SFX ligeros (`.wav`/`.ogg` cortos o síntesis `AudioStreamGenerator` si faltan archivos externos) con un pool máximo de `8` `AudioStreamPlayer` para no saturar CPU.

## 5. Restricciones de Rendimiento (NVIDIA MX450 2 GB VRAM / 60 FPS)
- No uses shaders de pantalla completa costosos (`Blur`, `ChromaticAberration` multipasada) en `CanvasLayer`. Para viñeta de daño, hitmarker y flash usa `ColorRect` / `TextureRect` con `Tween` sobre `modulate:a`.
- El efecto máquina de escribir de las burlas de `AIDirector` debe usar `visible_characters` con `Tween` (sin reconstruir strings cada frame ni allocar memoria innecesaria).
- Texturas o sprites UI máximo `512x512`.
