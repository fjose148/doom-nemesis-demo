# Prompts de Ejecución en Paralelo — DOOM: PROTOCOLO NÉMESIS

Sigue este orden exacto para ejecutar los 3 agentes en simultáneo sobre sus worktrees sin generar conflictos en Git.

---

## Paso 0: Sincronizar la Arquitectura en los 3 Worktrees (Ejecutar una sola vez)

Antes de abrir los agentes, guarda estos documentos en `main` y propágalos a las 3 ramas de trabajo desde PowerShell:

```powershell
# 1. En el repo principal (C:\Users\jmfr1\Downloads\doom-nemesis-demo)
cd C:\Users\jmfr1\Downloads\doom-nemesis-demo
git add docs/ARCHITECTURE.md docs/PROMPTS_EJECUCION.md .kiro/steering/godot-standards.md
git commit -m "docs: architecture contracts, kiro steering, and execution prompts"

# 2. Propagar main a los 3 worktrees para que todos lean docs/ARCHITECTURE.md
cd C:\Users\jmfr1\Downloads\worktree-antigravity
git merge main

cd C:\Users\jmfr1\Downloads\worktree-devin
git merge main

cd C:\Users\jmfr1\Downloads\worktree-kiro
git merge main
```

> A partir de este punto puedes lanzar **Antigravity IDE**, **Devin Local** y **Kiro IDE** en paralelo.

---

## Agente 1: Antigravity IDE (`feat/core-3d`)
**Carpeta a abrir:** `C:\Users\jmfr1\Downloads\worktree-antigravity`

### Prompt 1.1 — Bus de Eventos (`GameManager.gd`) y Configuración MX450 (`project.godot`)
```text
Actúa como Tech Lead de Godot 4.7. Lee primero `docs/ARCHITECTURE.md` completo y respeta estrictamente la matriz de propiedad de archivos (solo puedes tocar `godot_project/project.godot`, `godot_project/scripts/autoload/GameManager.gd`, `scenes/main/*`, `scenes/player/*`, `scripts/player/*`, `assets/textures/*` y modelos propios `arena_*`/`weapon_*` en `assets/models/*`).

Tarea 1 (Cimientos y Contrato):
1. Actualiza `godot_project/scripts/autoload/GameManager.gd` implementando el contrato completo descrito en la Sección 3 de `docs/ARCHITECTURE.md` (manteniendo intactas las 5 señales y 3 métodos existentes, y añadiendo el enum `GameState`, variables de estado/tiempo, señales adicionales y métodos públicos con tipado estático estricto).
2. Configura `godot_project/project.godot`:
   - Renderer `mobile` (`rendering/renderer/rendering_method="mobile"`) optimizado para NVIDIA MX450 2 GB VRAM / 60 FPS (sin SDFGI, sin VoxelGI, sin SSR/SSIL/VolumetricFog, `shadow_atlas` <= 2048).
   - Nombra las 4 capas de física 3D: Layer 1 `World`, Layer 2 `Player`, Layer 3 `Enemies`, Layer 4 `EnemyProjectiles`.
   - Crea las acciones en `[input]`: `move_forward` (W), `move_back` (S), `move_left` (A), `move_right` (D), `jump` (Space), `dash` (Shift), `shoot` (Click izquierdo), `pause` (Escape).
   - No registres todavía `AIDirector.gd` en `[autoload]` porque pertenece a otra rama.

Al terminar, ejecuta una verificación de sintaxis GDScript o carga headless de Godot si está disponible en PATH y haz commit en `feat/core-3d`.
```

### Prompt 1.2 — Controlador FPS DOOM y Escopeta (`Player` y `Shotgun`)
```text
Lee la Sección 4 de `docs/ARCHITECTURE.md`. Trabajando únicamente dentro de `godot_project/scenes/player/` y `godot_project/scripts/player/`:

Tarea 2 (Player FPS + Escopeta sin recarga):
1. Crea `godot_project/scripts/player/ShotgunController.gd` y la escena `godot_project/scenes/player/Shotgun.tscn`:
   - Arma estilo DOOM sin recarga (`fire_cooldown = 0.55s`), con viewmodel 3D low-poly ligero (< 6k tris) o primitivas estilizadas PBR, `OmniLight3D` de fogonazo breve (sin sombras) y retroceso visual con `Tween`.
   - Al disparar (`shoot`), lanza 8 rayos (`PhysicsRayQueryParameters3D` o `RayCast3D` con dispersión cónica, alcance 40m, `collision_mask = 5` para `World` + `Enemies`).
   - Cada perdigón que impacte un nodo en grupo `"damageable"` llama `collider.take_damage(15)` (120 daño total a quemarropa).
   - Llama `GameManager.register_shot(any_hit, "shotgun")` una vez por disparo.
2. Crea `godot_project/scripts/player/PlayerController.gd` y `godot_project/scenes/player/Player.tscn`:
   - `CharacterBody3D` en grupo `"player"` (Layer 2 `Player`, Mask `1 | 4 | 8` según tabla de colisión; evita quedar atrapado con enemigos).
   - Movimiento rápido estilo DOOM (`SPEED = 11.5`, aceleración/fricción ágil en suelo y aire, salto `JUMP_VELOCITY = 6.8`), captura de ratón en `PLAYING`, rotación suave de `Head/Camera3D`.
   - Dash direccional con `Shift` (`DASH_SPEED = 24.0`, duración `0.18s`, cooldown `1.4s`) que llama `GameManager.notify_dash(1.4)`.
   - Implementa `func take_damage(amount: int) -> void` llamando a `GameManager.apply_player_damage(amount, global_position)`.

No modifiques archivos de UI ni de enemigos. Haz commit en `feat/core-3d`.
```

### Prompt 1.3 — Arena 3D Cerrada y Navegación (`Main.tscn`)
```text
Lee la Sección 1, 2 y 4 de `docs/ARCHITECTURE.md`. Trabajando únicamente en `godot_project/scenes/main/`, `godot_project/assets/textures/` y `godot_project/assets/models/`:

Tarea 3 (Arena Cerrada 60 FPS / < 2 GB VRAM):
1. Construye `godot_project/scenes/main/Main.tscn`:
   - Arena cerrada tipo industrial/infierno sci-fi (~50m x 50m) con suelo, muros perimetrales, plataformas bajas con rampas y 4-6 pilares de cobertura para combate vertical/dash. Usa texturas <= 1K o materiales `StandardMaterial3D` ligeros (< 20k tris totales).
   - Toda la geometría estática de arena debe estar dentro de un `NavigationRegion3D` con `NavigationMesh` configurado y listo (Layer 1 `World` en StaticBody3D).
   - Iluminación optimizada MX450: 1 `WorldEnvironment` (sin SDFGI/SSAO/SSIL/VolumetricFog, solo glow muy sutil opcional), 1 `DirectionalLight3D` con sombras y máximo 3 `OmniLight3D` ambientales con `shadow_enabled = false`.
   - Crea un nodo `SpawnPoints` con 8 `Marker3D` elevados `0.2m` sobre el suelo en distintas esquinas/pasillos, todos asignados al grupo `"spawn_points"`.
   - Instancia `res://scenes/player/Player.tscn` en el centro de la arena.
   - Agrega un script mínimo `Main.gd` (si es necesario para llamar `GameManager.start_new_run()` cuando `Main.tscn` se ejecute directamente en pruebas, solo si `current_state == MENU`).
2. Establece `run/main_scene="res://scenes/main/Main.tscn"` en `project.godot`.

Verifica que `Main.tscn` cargue sin errores y haz commit en `feat/core-3d`.
```

---

## Agente 2: Devin Local (`feat/ai-systems`)
**Carpeta a abrir:** `C:\Users\jmfr1\Downloads\worktree-devin`

### Prompt 2.1 — Autoload `AIDirector.gd` (API Gratuita + Respaldo Offline)
```text
Actúa como AI Systems Engineer en Godot 4.7. Lee primero `docs/ARCHITECTURE.md` completo y respeta la matriz de propiedad de archivos: SOLO puedes crear/editar `godot_project/scripts/autoload/AIDirector.gd`, `godot_project/scripts/enemies/*`, `godot_project/scenes/enemies/*` y modelos con prefijo `enemy_` en `godot_project/assets/models/`. PROHIBIDO editar `GameManager.gd`, `project.godot`, `scenes/main/*`, `scenes/player/*` o `scenes/ui/*`.

Nota importante de rama aislada: En tu rama `feat/ai-systems`, `GameManager.gd` solo tiene las 5 señales y 3 métodos base hasta el merge final. Para que tu código compile y funcione tanto en tu rama como tras el merge, usa los métodos base (`get_accuracy()`, `player_hp`, `max_hp`, `kills_count`, `current_wave`, `shots_fired`) y emite decisiones verificando `if GameManager.has_method("notify_director_decision"): GameManager.notify_director_decision(decision) else: GameManager.director_decision_received.emit(decision)`. Haz lo mismo para `notify_director_status`.

Tarea 1 (`AIDirector.gd`):
1. Crea `godot_project/scripts/autoload/AIDirector.gd` (`extends Node`) con:
   - Un `Timer` de `18.0` segundos (`autostart = true`) y un `HTTPRequest` con `timeout = 4.5`.
   - Soporte para **Groq API** (`https://api.groq.com/openai/v1/chat/completions`, modelo `llama-3.1-8b-instant`) o **Gemini API** (`gemini-2.5-flash`), leyendo la API key desde `OS.get_environment("NEMESIS_API_KEY")` o un archivo local `user://nemesis.env` / `res://../.env` si existe.
   - Al vencer los 18s (solo si el juego está activo; si existe `current_state` verifica `PLAYING`), envía telemetría (`hp`, `accuracy`, `kills`, `wave`) exigiendo respuesta JSON estricta:
     `{"taunt": String, "enemy_type": "rusher"|"tank"|"shooter", "spawn_count": int, "speed_multiplier": float}`.
   - Sanitiza estrictamente la respuesta: `taunt` <= 120 chars en español, `enemy_type` en `["rusher", "tank", "shooter"]` (fallback `"rusher"`), `spawn_count` clamp `1..8`, `speed_multiplier` clamp `0.8..1.6`.
   - **Respaldo Offline Obligatorio:** Si no hay API key, falla el HTTP, hay timeout o JSON inválido, ejecuta `_generate_offline_decision()` usando heurística táctica según `accuracy`, `player_hp` y `current_wave`, e informa estado `"OFFLINE"`.

Haz commit en `feat/ai-systems`.
```

### Prompt 2.2 — Enemigos 3D con `NavigationAgent3D` (`EnemyAI.gd`)
```text
Lee la Sección 4 y 5 de `docs/ARCHITECTURE.md`. Trabajando únicamente en `godot_project/scripts/enemies/` y `godot_project/scenes/enemies/`:

Tarea 2 (Enemigos 3D):
1. Crea `godot_project/scripts/enemies/EnemyAI.gd` (`extends CharacterBody3D`):
   - Tipado estático estricto (Godot 4.7).
   - Agrega el nodo automáticamente a los grupos `"enemies"` y `"damageable"` en `_ready()`.
   - Configura `CollisionLayer = 4` (Layer 3 `Enemies`), `CollisionMask = 7` (`World + Player + Enemies`).
   - Propiedades `@export`: `enemy_type: String = "rusher"`, `max_hp: int = 60`, `base_speed: float = 6.0`, `attack_damage: int = 12`, `attack_range: float = 2.2`, `attack_cooldown: float = 1.0`, `is_ranged: bool = false`, `projectile_scene: PackedScene`.
   - Método público `func apply_director_buff(speed_mult: float) -> void` para ajustar la velocidad de movimiento.
   - Persecución mediante `NavigationAgent3D` hacia `get_tree().get_first_node_in_group("player")`, actualizando el target cada `0.2s` (no cada frame) para ahorrar CPU.
   - Ataque melee o disparo de `EnemyProjectile.tscn` (si `is_ranged == true`), invocando `player.take_damage(attack_damage)` cuando esté en rango y haya línea de visión.
   - Firma obligatoria: `func take_damage(amount: int) -> void`. Al recibir daño, parpadea brevemente en rojo el material (feedback visual ligero) y si `hp <= 0` llama `GameManager.register_kill(enemy_type)` y `queue_free()`.
2. Crea `godot_project/scripts/enemies/EnemyProjectile.gd` y `godot_project/scenes/enemies/EnemyProjectile.tscn` (`Area3D` en Layer 4 `EnemyProjectiles`, Mask `1 | 2`, destruye al chocar con mundo o llama `body.take_damage(damage)` si `body.is_in_group("player")`).
3. Crea las 3 escenas ligeras (< 2,500 tris por enemigo, mallas simples estilizadas si no hay `.glb` aún):
   - `EnemyRusher.tscn` (`enemy_type="rusher"`, `max_hp=50`, `base_speed=8.5`, rojo agresivo)
   - `EnemyTank.tscn` (`enemy_type="tank"`, `max_hp=180`, `base_speed=4.2`, escala mayor, naranja/gris blindado)
   - `EnemyShooter.tscn` (`enemy_type="shooter"`, `max_hp=80`, `base_speed=5.2`, `is_ranged=true`, `attack_range=18.0`, púrpura/cian)

Haz commit en `feat/ai-systems`.
```

### Prompt 2.3 — `WaveSpawner.tscn` y `WaveSpawner.gd`
```text
Lee la Sección 4 y 5 de `docs/ARCHITECTURE.md`. Trabajando únicamente en `godot_project/scripts/enemies/` y `godot_project/scenes/enemies/`:

Tarea 3 (WaveSpawner desacoplado):
1. Crea `godot_project/scripts/enemies/WaveSpawner.gd` y `godot_project/scenes/enemies/WaveSpawner.tscn` (`extends Node`):
   - Referencias `@export` (con `preload` por defecto) a `EnemyRusher.tscn`, `EnemyTank.tscn`, `EnemyShooter.tscn`.
   - Se conecta en `_ready()` a `GameManager.director_decision_received`.
   - Al recibir `decision: Dictionary`:
     - Lee `enemy_type`, `spawn_count` y `speed_multiplier`.
     - Verifica `var active_enemies: int = get_tree().get_nodes_in_group("enemies").size()`. Respeta un tope estricto de `MAX_ACTIVE_ENEMIES = 12` (presupuesto MX450 60 FPS), recortando el spawn actual si excedería 12.
     - Obtiene los puntos de spawn con `get_tree().get_nodes_in_group("spawn_points")`. Elige puntos aleatorios (preferentemente a > 8m del jugador) e instancia los enemigos bajo `get_tree().current_scene` con un ligero desfase temporal (`0.25s` entre cada spawn) para evitar picos de frame.
     - Aplica `enemy.apply_director_buff(speed_multiplier)`.
   - Lleva un contador de decisiones recibidas en la oleada actual; cada 2 decisiones del director (o cuando se hayan eliminado todos los enemigos de la oleada tras >= 2 spawns), avanza la oleada llamando `if GameManager.has_method("advance_wave"): GameManager.advance_wave()`.
   - Incluye un spawn inicial suave de 3 `"rusher"` a los `2.0s` de iniciar partida para que la arena tenga acción inmediata antes del primer ciclo de 18s de `AIDirector`.

Haz commit en `feat/ai-systems`.
```

---

## Agente 3: Kiro IDE (`feat/ui-polish`) — Spec-Driven Development
**Carpeta a abrir:** `C:\Users\jmfr1\Downloads\worktree-kiro`

### Prompt 3.1 — Especificación SDD (`requirements.md` y `design.md`)
```text
Lee `.kiro/steering/godot-standards.md` y `docs/ARCHITECTURE.md`. Vamos a trabajar con Spec-Driven Development para la feature `ui-polish` en `.kiro/specs/ui-polish/`.

Paso 1: Genera `.kiro/specs/ui-polish/requirements.md` y `.kiro/specs/ui-polish/design.md` cubriendo:
1. `HUD.tscn` + `HUDController.gd`:
   - Barra de vida numérica y visual (`player_health_changed`), contador de oleada y bajas (`wave_started` / `enemy_killed`), precisión % (`get_accuracy()`), indicador de Dash listo/cooldown (`dash_used`).
   - Mira central dinámica + Hitmarker en X que destella 0.12s al conectar disparo (`weapon_fired(true, ...)`).
   - Viñeta roja en bordes al recibir daño (`player_damaged`).
   - Panel "NÉMESIS // DIRECTOR TÁCTICO" en la esquina superior con indicador de estado (`[IA ONLINE]` / `[MODO OFFLINE]`) y efecto máquina de escribir (`visible_characters` vía `Tween`) mostrando `decision["taunt"]` al llegar `director_decision_received`.
2. Pantallas `MainMenu.tscn` (`MainMenuController.gd`) y `GameOverScreen.tscn` (`GameOverController.gd`) mostrando estadísticas finales (`kills`, `wave`, `accuracy`, `time_survived`) y botón de reintentar llamando `GameManager.start_new_run()`.
3. `AudioManager.gd` (nodo hijo en `HUD.tscn`, pool máximo 8 `AudioStreamPlayer`, SFX para disparo de escopeta, hitmarker, daño al jugador, baja de enemigo, dash, alerta de nueva oleada/burla de Némesis; usa síntesis procedural o WAVs ligeros en `assets/audio/` para garantizar 0 dependencias faltantes).
4. `CameraShake.gd` (nodo hijo en `HUD.tscn`, escucha `weapon_fired` y `player_damaged` y sacude `get_viewport().get_camera_3d()` mediante `h_offset`/`v_offset`).

Recuerda las prohibiciones absolutas de `.kiro/steering/godot-standards.md`: no tocar `scenes/player/`, `scenes/main/`, `scenes/enemies/`, `scripts/autoload/` ni `project.godot`.
```

### Prompt 3.2 — Plan de Tareas (`tasks.md`)
```text
Con base en `.kiro/specs/ui-polish/requirements.md`, `.kiro/specs/ui-polish/design.md` y `.kiro/steering/godot-standards.md`, genera `.kiro/specs/ui-polish/tasks.md` con tareas atómicas, ordenadas y verificables para implementar:
1. `scripts/ui/AudioManager.gd` y recursos de audio en `assets/audio/`
2. `scripts/ui/CameraShake.gd`
3. `scenes/ui/HUD.tscn` y `scripts/ui/HUDController.gd`
4. `scenes/ui/MainMenu.tscn` y `scripts/ui/MainMenuController.gd`
5. `scenes/ui/GameOverScreen.tscn` y `scripts/ui/GameOverController.gd`

Asegúrate de incluir en las tareas la verificación defensiva de señales extendidas (`has_signal`) para que las escenas UI no fallen al probarse aisladas en `feat/ui-polish` antes del merge final.
```

### Prompt 3.3 — Ejecución de Tareas en `feat/ui-polish`
```text
Ejecuta todas las tareas definidas en `.kiro/specs/ui-polish/tasks.md` en orden, respetando estrictamente el tipado estático de GDScript 4 y las restricciones de `.kiro/steering/godot-standards.md`.
Al finalizar:
- Verifica que no modificaste ningún archivo fuera de `.kiro/specs/`, `godot_project/scenes/ui/`, `godot_project/scripts/ui/` y `godot_project/assets/audio/`.
- Verifica que `HUD.tscn`, `MainMenu.tscn` y `GameOverScreen.tscn` tienen referencias válidas y no usan sintaxis de Godot 3.
- Haz commit de los cambios en la rama `feat/ui-polish`.
```

---

## Paso Final: Integración en `main` (0 Conflictos)

Cuando los 3 agentes terminen y hagan commit en sus respectivas ramas:

### 1. Mergear las 3 ramas en `doom-nemesis-demo` (`main`)
```powershell
cd C:\Users\jmfr1\Downloads\doom-nemesis-demo
git checkout main
git merge feat/core-3d
git merge feat/ai-systems
git merge feat/ui-polish
```

### 2. Prompt de Ensamblaje Final (en `C:\Users\jmfr1\Downloads\doom-nemesis-demo`, rama `main`)
```text
Las ramas `feat/core-3d`, `feat/ai-systems` y `feat/ui-polish` ya están mergeadas en `main`. Realiza únicamente el cableado final de integración:
1. En `godot_project/project.godot`:
   - Agrega `AIDirector="*res://scripts/autoload/AIDirector.gd"` en `[autoload]` debajo de `GameManager`.
   - Establece `run/main_scene="res://scenes/ui/MainMenu.tscn"`.
2. En `godot_project/scenes/main/Main.tscn`:
   - Instancia `res://scenes/ui/HUD.tscn` como hijo de la escena principal.
   - Instancia `res://scenes/enemies/WaveSpawner.tscn` como hijo de la escena principal.
3. Verifica que `MainMenuController.gd` transiciona correctamente a `res://scenes/main/Main.tscn` tras `GameManager.start_new_run()`, y que `GameOverScreen.tscn` se muestra (como overlay o cambio de escena) al emitirse `GameManager.game_over`.
4. Ejecuta una prueba funcional completa (inicio → disparo → hitmarker → burla de AIDirector tras 18s o modo offline → oleada → Game Over → reintento) y confirma 60 FPS en el profiler/monitor.
```
