# Tasks — UI Polish (`feat/ui-polish`)

**Referencia:** `requirements.md`, `design.md`, `.kiro/steering/godot-standards.md`  
**Orden de ejecución:** Las tareas deben ejecutarse en el orden listado; cada una es atómica y verificable de forma independiente.

---

## TAREA 1: `AudioManager.gd` y recursos de audio

**Archivo a crear:** `godot_project/scripts/ui/AudioManager.gd`  
**Archivos opcionales de audio:** `godot_project/assets/audio/sfx_*.wav` (generados en runtime si no existen)

### Pasos
1. Crear `godot_project/scripts/ui/AudioManager.gd` como `extends Node`.
2. Declarar constante `POOL_SIZE: int = 8` y `const SFX_PATHS: Dictionary` con las 7 claves de SFX mapeadas a rutas `res://assets/audio/sfx_*.wav`.
3. Declarar `var _pool: Array[AudioStreamPlayer] = []` y `var _streams: Dictionary = {}`.
4. En `_ready()`:
   a. Crear `POOL_SIZE` nodos `AudioStreamPlayer`, añadirlos con `add_child()` y llenar `_pool`.
   b. Para cada clave/ruta en `SFX_PATHS`: intentar `ResourceLoader.load(path)`. Si retorna `null`, llamar `_generate_tone()` con parámetros apropiados y almacenar en `_streams[key]`.
   c. Conectar señales de `GameManager` usando los volúmenes definidos en REQ-4.4:
      - Siempre disponibles (conexión directa):
        - `GameManager.weapon_fired.connect(_on_weapon_fired)`
        - `GameManager.enemy_killed.connect(_on_enemy_killed)`
      - Extendidas (con `has_signal`):
        - `if GameManager.has_signal("player_damaged"): GameManager.player_damaged.connect(_on_player_damaged)`
        - `if GameManager.has_signal("dash_used"): GameManager.dash_used.connect(_on_dash_used)`
        - `if GameManager.has_signal("wave_started"): GameManager.wave_started.connect(_on_wave_started)`
        - `if GameManager.has_signal("director_decision_received")` (ya base pero verificar): `GameManager.director_decision_received.connect(_on_director_decision)`
5. Implementar `func _play(key: String, volume_db: float) -> void`: busca primer `AudioStreamPlayer` en `_pool` que no esté reproduciendo (`!player.playing`), asigna `.stream = _streams[key]`, `.volume_db = volume_db`, llama `.play()`.
6. Implementar `func _generate_tone(freq: float, duration: float, volume: float = 0.5) -> AudioStreamWAV`: genera PCM 16-bit a 22050 Hz como señal sinusoidal con fade-out lineal en el último 20% de la duración; retorna `AudioStreamWAV` listo.
7. Implementar handlers: `_on_weapon_fired(hit: bool, weapon: String)`, `_on_enemy_killed(type: String)`, `_on_player_damaged(amount: int, _pos: Vector3)`, `_on_dash_used(_cd: float)`, `_on_wave_started(_n: int)`, `_on_director_decision(decision: Dictionary)`.

### Verificación
- El script compila sin errores de GDScript 4 (tipado estático, sin sintaxis Godot 3).
- En ejecución aislada (sin `GameManager` extendido), el nodo no arroja errores en consola.
- El pool de 8 `AudioStreamPlayer` existe como hijos del nodo tras `_ready()`.

---

## TAREA 2: `CameraShake.gd`

**Archivo a crear:** `godot_project/scripts/ui/CameraShake.gd`

### Pasos
1. Crear `godot_project/scripts/ui/CameraShake.gd` como `extends Node`.
2. Declarar constantes `MAX_SHAKE_OFFSET: float = 8.0` y `DECAY_RATE: float = 1.5`.
3. Declarar `var _trauma: float = 0.0` y `var _time_acc: float = 0.0`.
4. Implementar `func add_trauma(amount: float) -> void`: `_trauma = clampf(_trauma + amount, 0.0, 1.0)`.
5. Implementar `func _process(delta: float) -> void`:
   - `if _trauma <= 0.0: return`
   - `_trauma = max(0.0, _trauma - DECAY_RATE * delta)`
   - `var cam: Camera3D = get_viewport().get_camera_3d()`
   - `if cam == null: return`
   - `_time_acc += delta`
   - `var shake: float = _trauma * _trauma * MAX_SHAKE_OFFSET`
   - `cam.h_offset = sin(_time_acc * 37.3) * shake`
   - `cam.v_offset = sin(_time_acc * 29.7) * shake`
6. En `_ready()` conectar señales con verificación defensiva:
   - `GameManager.weapon_fired.connect(_on_weapon_fired)`
   - `if GameManager.has_signal("player_damaged"): GameManager.player_damaged.connect(_on_player_damaged)`
7. Handlers:
   - `func _on_weapon_fired(_hit: bool, _weapon: String) -> void: add_trauma(0.25)`
   - `func _on_player_damaged(amount: int, _pos: Vector3) -> void: add_trauma(clampf(float(amount) / 100.0, 0.1, 0.8))`

### Verificación
- El script compila sin errores.
- Si la escena se carga sin cámara 3D activa, no hay errores en consola (retorna silenciosamente).
- Después de `add_trauma(1.0)`, `_trauma` decae a `0.0` en aproximadamente `1.0 / DECAY_RATE ≈ 0.67s`.

---

## TAREA 3: `HUD.tscn` y `HUDController.gd`

**Archivos a crear:**
- `godot_project/scenes/ui/HUD.tscn`
- `godot_project/scripts/ui/HUDController.gd`

### Pasos — `HUDController.gd`
1. Crear `godot_project/scripts/ui/HUDController.gd` como `extends CanvasLayer`.
2. Declarar referencias `@onready` a todos los nodos UI del árbol (ver diseño sección 1):
   - `@onready var _hp_bar: ProgressBar`
   - `@onready var _label_hp: Label`
   - `@onready var _label_oleada: Label`
   - `@onready var _label_bajas: Label`
   - `@onready var _label_accuracy: Label`
   - `@onready var _label_dash_status: Label`
   - `@onready var _dash_bar: ProgressBar`
   - `@onready var _hitmarker: Control`
   - `@onready var _damage_vignette: ColorRect`
   - `@onready var _label_director_status: Label`
   - `@onready var _label_taunt: Label`
3. Declarar variables de estado:
   - `var _kills_count: int = 0`
   - `var _dash_timer: float = 0.0`
   - `var _dash_cooldown: float = 1.4`
   - `var _taunt_tween: Tween = null`
   - `var _damage_tween: Tween = null`
   - `var _hitmarker_tween: Tween = null`
   - `var _wave_tween: Tween = null`
4. En `_ready()` conectar señales:
   - Base (directas): `player_health_changed`, `weapon_fired`, `enemy_killed`, `director_decision_received`
   - Extendidas (con `has_signal`): `wave_started`, `player_damaged`, `dash_used`, `director_status_changed`
5. Implementar `_process(delta: float)` para el cooldown del dash.
6. Implementar todos los handlers de señal con lógica de Tween según `requirements.md`:
   - `_on_health_changed`: actualiza `_hp_bar.value`, `_label_hp.text`, cambia color con Tween.
   - `_on_weapon_fired`: actualiza precisión; si `hit == true` dispara hitmarker Tween (`0.12s`).
   - `_on_enemy_killed`: incrementa `_kills_count`, actualiza label.
   - `_on_wave_started`: actualiza label con flash de escala vía Tween (`0.3s`).
   - `_on_player_damaged`: reinicia `_damage_tween`, anima `_damage_vignette.modulate:a` (`0.0 → 0.45 → 0.0` en `0.4s`).
   - `_on_director_decision`: extrae `taunt`, reinicia `_taunt_tween`, anima `visible_characters` de `0` al total en `2.5s`.
   - `_on_director_status`: actualiza `_label_director_status.text` y color.
   - `_on_dash_used`: inicia cooldown visual.

### Pasos — `HUD.tscn`
1. Crear `godot_project/scenes/ui/HUD.tscn` con la jerarquía completa del diseño (sección 1).
2. Nodo raíz: `CanvasLayer` con `layer = 1`, script `res://scripts/ui/HUDController.gd`.
3. Configurar anchors y positions para cada contenedor según el diseño:
   - `TopLeft` (`VBoxContainer`): esquina superior izquierda, margin `12px`.
   - `LifeBar` (`HBoxContainer`): debajo de `TopLeft`, ancho fijo `220px`.
   - `LabelAccuracy`: debajo de `LifeBar`.
   - `DashIndicator`: debajo de `LabelAccuracy`.
   - `Crosshair` (`CenterContainer`): centrado en pantalla, tamaño `40×40`.
   - `Hitmarker` (`Control`): centrado en pantalla, mismo ancho que crosshair, `visible = false` por defecto.
   - `DamageVignette` (`ColorRect`): anchors `PRESET_FULL_RECT`, `color = Color(0.85, 0, 0, 0)`, `mouse_filter = MOUSE_FILTER_IGNORE`, z-index más alto.
   - `NemesisPanel` (`PanelContainer`): esquina superior derecha, ancho máximo `280px`.
4. Instanciar como hijos del nodo raíz:
   - `AudioManager` (Node, script `res://scripts/ui/AudioManager.gd`)
   - `CameraShake` (Node, script `res://scripts/ui/CameraShake.gd`)
5. Verificar que las rutas `@onready` en `HUDController.gd` coincidan exactamente con los nombres de nodo en `HUD.tscn`.

### Verificación
- `HUD.tscn` carga sin errores en Godot 4.7.
- Ningún `@onready` referencia a nodos fuera de `scenes/ui/HUD.tscn`.
- No se usa sintaxis Godot 3 en ningún script.
- `AudioManager` y `CameraShake` aparecen como hijos del nodo raíz en la escena.

---

## TAREA 4: `MainMenu.tscn` y `MainMenuController.gd`

**Archivos a crear:**
- `godot_project/scenes/ui/MainMenu.tscn`
- `godot_project/scripts/ui/MainMenuController.gd`

### Pasos — `MainMenuController.gd`
1. Crear `godot_project/scripts/ui/MainMenuController.gd` como `extends CanvasLayer`.
2. Declarar `@onready var _btn_play: Button`, `@onready var _btn_quit: Button`, `@onready var _label_ai_status: Label`.
3. En `_ready()`:
   - `_btn_play.pressed.connect(_on_play_pressed)`
   - `_btn_quit.pressed.connect(_on_quit_pressed)`
   - Comprobar `OS.get_environment("NEMESIS_API_KEY")`:
     - Si no vacío: `_label_ai_status.text = "IA: ONLINE"`, color verde.
     - Si vacío: `_label_ai_status.text = "IA: OFFLINE (modo local)"`, color naranja.
4. `func _on_play_pressed() -> void`:
   - `if GameManager.has_method("start_new_run"): GameManager.start_new_run()`
   - `get_tree().change_scene_to_file("res://scenes/main/Main.tscn")`
5. `func _on_quit_pressed() -> void`: `get_tree().quit()`

### Pasos — `MainMenu.tscn`
1. Crear `godot_project/scenes/ui/MainMenu.tscn`.
2. Nodo raíz: `CanvasLayer` con `layer = 0`, script `res://scripts/ui/MainMenuController.gd`.
3. Fondo: `ColorRect` `PRESET_FULL_RECT` con `Color(0.04, 0.0, 0.0, 1.0)` (negro rojizo DOOM).
4. `CenterContainer` → `VBoxContainer` (alineación centrada, separación `24px`):
   - `Label "LabelTitle"`: texto `"DOOM: PROTOCOLO NÉMESIS"`, tamaño fuente `32`, color `Color(1.0, 0.15, 0.05)`.
   - `Label "LabelAIStatus"`: tamaño fuente `14`.
   - `Button "BtnPlay"`: texto `"JUGAR"`, tamaño mínimo `200×48`.
   - `Button "BtnQuit"`: texto `"SALIR"`, tamaño mínimo `200×48`.

### Verificación
- La escena carga sin errores.
- El botón `SALIR` llama `quit()` correctamente.
- En ausencia de `Main.tscn` (rama aislada), el botón `JUGAR` no falla en `_ready()`; solo falla en `pressed` si la escena de destino no existe, lo cual es esperado en `feat/ui-polish`.

---

## TAREA 5: `GameOverScreen.tscn` y `GameOverController.gd`

**Archivos a crear:**
- `godot_project/scenes/ui/GameOverScreen.tscn`
- `godot_project/scripts/ui/GameOverController.gd`

### Pasos — `GameOverController.gd`
1. Crear `godot_project/scripts/ui/GameOverController.gd` como `extends CanvasLayer`.
2. Declarar `@onready` refs: `_label_kills`, `_label_wave`, `_label_accuracy`, `_label_time` (todos `Label`), `_btn_retry`, `_btn_menu` (ambos `Button`).
3. En `_ready()`:
   - `visible = false`
   - Conexión defensiva: `if GameManager.has_signal("game_over"): GameManager.game_over.connect(_on_game_over)`
   - `_btn_retry.pressed.connect(_on_retry)`
   - `_btn_menu.pressed.connect(_on_menu)`
4. `func _on_game_over(final_stats: Dictionary) -> void`:
   - Extraer valores con tipos explícitos y defecto seguro:
     ```gdscript
     var kills: int = final_stats.get("kills", 0) as int
     var wave: int = final_stats.get("wave", 1) as int
     var accuracy: float = final_stats.get("accuracy", 0.0) as float
     var time_s: float = final_stats.get("time_survived", 0.0) as float
     ```
   - Actualizar labels.
   - `visible = true`
5. `func _on_retry() -> void`:
   - `if GameManager.has_method("start_new_run"): GameManager.start_new_run()`
   - `get_tree().change_scene_to_file("res://scenes/main/Main.tscn")`
6. `func _on_menu() -> void`:
   - `get_tree().change_scene_to_file("res://scenes/ui/MainMenu.tscn")`

### Pasos — `GameOverScreen.tscn`
1. Crear `godot_project/scenes/ui/GameOverScreen.tscn`.
2. Nodo raíz: `CanvasLayer` con `layer = 10` (overlay de alta prioridad), script `res://scripts/ui/GameOverController.gd`, `visible = false`.
3. `ColorRect "Background"`: `PRESET_FULL_RECT`, `Color(0.0, 0.0, 0.0, 0.75)`.
4. `CenterContainer` → `VBoxContainer` (separación `16px`):
   - `Label "LabelTitle"`: `"NÉMESIS TE HA ELIMINADO"`, tamaño `28`, color `Color(1.0, 0.1, 0.05)`.
   - `Label "LabelKills"`: `"BAJAS: 0"`, tamaño `18`.
   - `Label "LabelWave"`: `"OLEADA: 1"`, tamaño `18`.
   - `Label "LabelAccuracy"`: `"PRECISIÓN: 0%"`, tamaño `18`.
   - `Label "LabelTime"`: `"TIEMPO: 0s"`, tamaño `18`.
   - `Button "BtnRetry"`: `"REINTENTAR"`, tamaño mínimo `200×44`.
   - `Button "BtnMenu"`: `"MENÚ PRINCIPAL"`, tamaño mínimo `200×44`.

### Verificación
- La escena carga sin errores.
- `visible = false` en `_ready()` sin que `game_over` haya sido emitida.
- `has_signal("game_over")` devuelve `false` con el `GameManager.gd` base (solo 5 señales), y el nodo no arroja error.
- Cuando se llama manualmente `_on_game_over({...})` en tests, los labels se actualizan correctamente.

---

## TAREA 6: Commit en `feat/ui-polish`

### Pasos
1. Verificar que únicamente los siguientes paths fueron creados o modificados:
   - `.kiro/specs/ui-polish/requirements.md`
   - `.kiro/specs/ui-polish/design.md`
   - `.kiro/specs/ui-polish/tasks.md`
   - `godot_project/scenes/ui/HUD.tscn`
   - `godot_project/scenes/ui/MainMenu.tscn`
   - `godot_project/scenes/ui/GameOverScreen.tscn`
   - `godot_project/scripts/ui/HUDController.gd`
   - `godot_project/scripts/ui/MainMenuController.gd`
   - `godot_project/scripts/ui/GameOverController.gd`
   - `godot_project/scripts/ui/AudioManager.gd`
   - `godot_project/scripts/ui/CameraShake.gd`
   - `godot_project/assets/audio/` (archivos opcionales `.wav` si se persisten)
2. Confirmar que **ningún** archivo fuera de esas rutas fue tocado.
3. Ejecutar `git diff --name-only` para validar el punto anterior.
4. `git add` de todos los archivos listados.
5. `git commit -m "feat(ui-polish): HUD, MainMenu, GameOver, AudioManager, CameraShake — SDD completo"`.

### Verificación Final
- `git status` muestra árbol limpio.
- No hay referencias a rutas de `scenes/player/`, `scenes/main/`, `scenes/enemies/`, `scripts/autoload/`, ni `project.godot` en ningún script creado.
- `HUD.tscn`, `MainMenu.tscn`, `GameOverScreen.tscn` no usan nodos obsoletos de Godot 3 (`KinematicBody`, `Spatial`, etc.).
