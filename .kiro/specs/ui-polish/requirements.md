# Requirements — UI Polish (`feat/ui-polish`)

**Proyecto:** DOOM: PROTOCOLO NÉMESIS  
**Rama:** `feat/ui-polish`  
**Motor:** Godot 4.7 — GDScript 4 con tipado estático  
**Responsable:** Kiro IDE  
**Restricción absoluta:** Solo archivos bajo `.kiro/specs/`, `godot_project/scenes/ui/`, `godot_project/scripts/ui/` y `godot_project/assets/audio/`. Comunicación exclusiva a través de `GameManager` (Autoload).

---

## REQ-1: HUD en Partida (`HUD.tscn` / `HUDController.gd`)

### REQ-1.1: Barra de Vida
- **RF-1.1.1:** El HUD debe mostrar la vida actual del jugador como valor numérico (`Label`) y como barra visual (`ProgressBar` o `TextureProgressBar`).
- **RF-1.1.2:** Ambos elementos se actualizan al recibir la señal `GameManager.player_health_changed(current_hp: int, max_hp: int)`.
- **RF-1.1.3:** Cuando `current_hp < 30` la barra debe mostrarse en rojo (`Color(1, 0.15, 0.1)`); en caso contrario, en verde (`Color(0.2, 0.9, 0.3)`). La transición usa `Tween` sobre `modulate`.
- **RNF-1.1.1:** La actualización no puede alocar objetos nuevos en cada frame; solo actualizar propiedades existentes.

### REQ-1.2: Contador de Oleada y Bajas
- **RF-1.2.1:** Un `Label` muestra `OLEADA: {n}` actualizado al recibir `GameManager.wave_started(wave_number: int)`.
- **RF-1.2.2:** Un `Label` muestra `BAJAS: {n}` actualizado al recibir `GameManager.enemy_killed(enemy_type: String)`, incrementando un contador interno.
- **RF-1.2.3:** El inicio de una nueva oleada (`wave_started`) debe producir un flash breve de `0.3s` en el texto de oleada (escala de `1.0` a `1.25` y vuelve a `1.0` vía `Tween`).

### REQ-1.3: Indicador de Precisión
- **RF-1.3.1:** Un `Label` muestra `PRECISIÓN: {pct}%` donde `pct = int(GameManager.get_accuracy() * 100)`.
- **RF-1.3.2:** Se refresca cada vez que se recibe `GameManager.weapon_fired(hit_enemy: bool, weapon_name: String)`.

### REQ-1.4: Indicador de Dash
- **RF-1.4.1:** Un `TextureRect` o `ColorRect` con icono/indicador de dash muestra estado `LISTO` (color blanco brillante) o `COOLDOWN` (color gris `Color(0.4, 0.4, 0.4)`) con una barra de progreso de `1.4s`.
- **RF-1.4.2:** Al recibir `GameManager.dash_used(cooldown_seconds: float)` inicia el cooldown visual; al expirar vuelve a `LISTO`.

### REQ-1.5: Mira Central y Hitmarker
- **RF-1.5.1:** Una mira central fija (cruz simple, `ColorRect` o `TextureRect`) siempre visible durante el estado `PLAYING`.
- **RF-1.5.2:** Al recibir `GameManager.weapon_fired(hit_enemy: bool, _weapon_name)` con `hit_enemy == true`, un hitmarker en forma de X (`TextureRect` o dos `ColorRect` rotados) destella durante exactamente `0.12s` (rojo/naranja) y luego se oculta.
- **RNF-1.5.1:** El hitmarker usa `Tween` sobre `modulate:a` sin instanciar nuevos nodos.

### REQ-1.6: Viñeta de Daño
- **RF-1.6.1:** Un `ColorRect` que cubre toda la pantalla con color rojo semitransparente (`Color(0.85, 0.0, 0.0, 0.0)`) se hace visible brevemente (`alpha 0.0 → 0.45 → 0.0` en `0.4s` total) al recibir `GameManager.player_damaged(amount: int, source_position: Vector3)`.
- **RNF-1.6.1:** Solo un efecto de viñeta activo a la vez; si llega un segundo daño antes de que termine, reinicia el tween desde el principio.

### REQ-1.7: Panel NÉMESIS / Director Táctico
- **RF-1.7.1:** Un panel esquinero (`PanelContainer` o `NinePatchRect`) en la esquina superior derecha muestra el encabezado `NÉMESIS // DIRECTOR TÁCTICO`.
- **RF-1.7.2:** Un `Label` de estado muestra `[IA ONLINE]` en verde o `[MODO OFFLINE]` en naranja/amarillo, actualizado al recibir `GameManager.director_status_changed(is_online: bool, provider: String)`.
- **RF-1.7.3:** Al recibir `GameManager.director_decision_received(decision: Dictionary)`, extrae `decision["taunt"]` (máximo 120 chars) y lo muestra mediante efecto máquina de escribir: `visible_characters` avanza de `0` al total de caracteres en `2.5s` usando `Tween`.
- **RF-1.7.4:** Si llega una nueva burla antes de que termine la anterior, el tween anterior se detiene y se reinicia con el nuevo texto.
- **RNF-1.7.1:** El efecto máquina de escribir usa `visible_characters` (propiedad entera de `Label`), sin reconstruir strings ni alocar memoria por frame.

---

## REQ-2: Pantalla de Menú Principal (`MainMenu.tscn` / `MainMenuController.gd`)

- **RF-2.1:** Muestra el título `DOOM: PROTOCOLO NÉMESIS` y dos botones: `JUGAR` y `SALIR`.
- **RF-2.2:** El botón `JUGAR` llama `GameManager.start_new_run()` y luego cambia de escena a `res://scenes/main/Main.tscn` vía `get_tree().change_scene_to_file(...)`.
- **RF-2.3:** El botón `SALIR` llama `get_tree().quit()`.
- **RF-2.4:** Un indicador opcional muestra si la API key de Némesis está configurada (`OS.get_environment("NEMESIS_API_KEY") != ""`), mostrando `IA: ONLINE` o `IA: OFFLINE (modo local)`.
- **RNF-2.1:** La pantalla funciona de forma aislada en `feat/ui-polish` sin que `Main.tscn` exista. La transición solo ocurre en runtime; no se precargan recursos de otras ramas.

---

## REQ-3: Pantalla de Game Over (`GameOverScreen.tscn` / `GameOverController.gd`)

- **RF-3.1:** Se muestra al recibir `GameManager.game_over(final_stats: Dictionary)`. Puede implementarse como overlay (`CanvasLayer` de alta prioridad activado con `visible = true`) o como cambio de escena.
- **RF-3.2:** Muestra las estadísticas finales del diccionario `final_stats`:
  - `Bajas: {kills}`
  - `Oleada alcanzada: {wave}`
  - `Precisión: {accuracy * 100}%`
  - `Tiempo: {time_survived}s`
- **RF-3.3:** Un botón `REINTENTAR` llama `GameManager.start_new_run()` y vuelve a `res://scenes/main/Main.tscn`.
- **RF-3.4:** Un botón `MENÚ PRINCIPAL` cambia a `res://scenes/ui/MainMenu.tscn`.
- **RNF-3.1:** `GameOverController.gd` verifica `GameManager.has_signal("game_over")` antes de conectarse, para no romper pruebas aisladas.

---

## REQ-4: Gestor de Audio (`AudioManager.gd`)

- **RF-4.1:** Instanciado como nodo hijo dentro de `HUD.tscn`. Usa un pool estático de máximo **8** `AudioStreamPlayer` para evitar saturar CPU.
- **RF-4.2:** Reproduce SFX para los siguientes eventos:
  | Evento | Señal de `GameManager` | SFX |
  | :--- | :--- | :--- |
  | Disparo de escopeta | `weapon_fired` | `sfx_shotgun_fire` |
  | Hitmarker (impacto) | `weapon_fired(true, ...)` | `sfx_hit_confirm` |
  | Daño al jugador | `player_damaged` | `sfx_player_hurt` |
  | Baja de enemigo | `enemy_killed` | `sfx_enemy_down` |
  | Dash ejecutado | `dash_used` | `sfx_dash` |
  | Nueva oleada | `wave_started` | `sfx_wave_alert` |
  | Burla de Némesis | `director_decision_received` | `sfx_nemesis_taunt` |
- **RF-4.3:** Si un archivo `.wav`/`.ogg` no existe en `assets/audio/`, genera el SFX mediante `AudioStreamGenerator` procedural (tono simple de duración <= `0.3s`) para garantizar cero dependencias externas rotas.
- **RF-4.4:** Verifica defensivamente cada señal con `has_signal` antes de conectar.
- **RNF-4.1:** Volúmenes: disparo `0 dB`, impacto `-3 dB`, daño `-2 dB`, baja `-4 dB`, dash `-6 dB`, oleada `-5 dB`, burla `-8 dB`.

---

## REQ-5: Temblor de Cámara (`CameraShake.gd`)

- **RF-5.1:** Instanciado como nodo hijo dentro de `HUD.tscn`.
- **RF-5.2:** Al recibir `GameManager.weapon_fired(hit_enemy, weapon_name)` aplica un trauma de `0.25` (disparo de escopeta).
- **RF-5.3:** Al recibir `GameManager.player_damaged(amount, source_position)` aplica un trauma proporcional al daño: `trauma = clampf(amount / 100.0, 0.1, 0.8)`.
- **RF-5.4:** El temblor modifica únicamente `cam.h_offset` y `cam.v_offset` usando una función de ruido (o `sin(Time.get_ticks_msec())` con múltiples frecuencias) con decaimiento cuadrático en `_process(delta)`: `trauma = max(0.0, trauma - DECAY_RATE * delta)`.
- **RF-5.5:** Si `get_viewport().get_camera_3d()` retorna `null` (modo de prueba aislado en 2D), el nodo retorna sin error y sin mensaje en consola.
- **RNF-5.1:** `MAX_SHAKE_OFFSET = 8.0` unidades. `DECAY_RATE = 1.5`.

---

## REQ-6: Restricciones Globales

- **RG-1:** Todo el código GDScript usa tipado estático estricto (Godot 4.7): variables con tipo explícito, retornos de función declarados, sin uso de `Variant` implícito donde se conoce el tipo.
- **RG-2:** Sintaxis exclusiva Godot 4: `@onready`, `@export`, `create_tween()`, conexión de señales con `.connect()`.
- **RG-3:** Ningún archivo creado en esta rama toca `scenes/player/`, `scenes/main/`, `scenes/enemies/`, `scripts/autoload/` ni `project.godot`.
- **RG-4:** Texturas y sprites de UI: máximo `512×512` px.
- **RG-5:** No usar shaders de pantalla completa costosos (`Blur`, `ChromaticAberration` multipasada). Efectos visuales mediante `ColorRect`/`TextureRect` + `Tween` sobre `modulate`.
- **RG-6:** Señales extendidas de `GameManager` (`player_damaged`, `game_over`, `wave_started`, `dash_used`, `director_status_changed`) conectadas defensivamente con `has_signal()` para permitir ejecución aislada antes del merge.
