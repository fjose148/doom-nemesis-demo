# DOOM: PROTOCOLO NÉMESIS — Arquitectura Técnica y Contratos

**Versión:** 1.0 (Fase de Planificación)  
**Motor:** Godot 4.7 (`config/features=PackedStringArray("4.7")`, GDScript 4 tipado estático)  
**Assets 3D:** Blender 4.x exportando a `.glb`  
**IA Táctica:** Groq API (`llama-3.1-8b-instant` / `llama-3.3-70b-versatile`) o Google Gemini API (`gemini-2.5-flash`) en capa gratuita + **Respaldo Offline determinista obligatorio**

---

## 1. Presupuesto de Hardware, Rendimiento y Costo ($0)

El juego debe correr a **60 FPS constantes** en la laptop de presentación sin saturar los **2 GB de VRAM** de la **NVIDIA MX450** (Intel Core i5-1135G7, 24 GB RAM).

| Recurso | Presupuesto Estricto | Regla de Implementación |
| :--- | :--- | :--- |
| **Renderer Godot 4** | `mobile` (Forward Mobile) | Configurar `rendering/renderer/rendering_method="mobile"`. Prohibido `SDFGI`, `VoxelGI`, `SSR`, `SSIL` y `VolumetricFog`. |
| **VRAM Total** | `< 900 MB` (margen > 1 GB libre) | Texturas máximo **1024×1024 (1K)** para arena y **512×512** para enemigos/arma. Compresión VRAM activada (`S3TC/BPTC`). |
| **Polígonos en Escena** | `< 60,000` triángulos visibles | Arena: `< 20,000` tris. Arma viewmodel: `< 6,000` tris. Cada enemigo: `< 2,500` tris. Máximo `12` enemigos activos simultáneos. |
| **Iluminación** | Ligera / Horneada | 1 `DirectionalLight3D` con sombras (`shadow_atlas = 2048`) + máximo 4 `OmniLight3D` **sin sombras** (`shadow_enabled = false`) o `LightmapGI` horneada. |
| **Anti-Aliasing** | Bajo costo | `MSAA 3D` desactivado (`0`) o `2x` máximo; usar escala de render `1.0` (o `0.85` con FSR 1.0 si cae de 60 FPS). |
| **Costo Operativo** | `$0.00` | Godot 4, Blender 4.x, Groq/Gemini Free Tier, audio CC0/procedural, Git local. |

---

## 2. Estructura Exacta de Carpetas

### 2.1 Repositorio Principal y Worktrees (Git)
Los 4 directorios hermanos en `C:\Users\jmfr1\Downloads\`:
- `C:\Users\jmfr1\Downloads\doom-nemesis-demo\` → Rama `main` (integración y docs)
- `C:\Users\jmfr1\Downloads\worktree-antigravity\` → Rama `feat/core-3d` (Antigravity IDE)
- `C:\Users\jmfr1\Downloads\worktree-devin\` → Rama `feat/ai-systems` (Devin Local)
- `C:\Users\jmfr1\Downloads\worktree-kiro\` → Rama `feat/ui-polish` (Kiro IDE)

### 2.2 Estructura dentro de `doom-nemesis-demo/` y `godot_project/`

```text
doom-nemesis-demo/
├── .kiro/
│   ├── steering/
│   │   └── godot-standards.md        # Reglas obligatorias para Kiro IDE
│   └── specs/                        # Especificaciones SDD generadas por Kiro
│       └── ui-polish/
│           ├── requirements.md
│           ├── design.md
│           └── tasks.md
├── blender_src/                      # Archivos .blend originales (ignorados por Git, opcional local)
├── docs/
│   ├── ARCHITECTURE.md               # Este contrato maestro
│   └── PROMPTS_EJECUCION.md          # Prompts atómicos para los 3 agentes
└── godot_project/
    ├── project.godot                 # Configuración central, InputMap, Autoloads, Layers
    ├── assets/
    │   ├── audio/                    # SFX (.wav/.ogg) y música arena (Kiro)
    │   ├── models/                   # Modelos .glb < 1K texturas (Antigravity / Devin)
    │   └── textures/                 # Texturas <= 1024x1024 (Antigravity)
    ├── scenes/
    │   ├── main/
    │   │   ├── Main.tscn             # Escena principal (Arena + Player + Lighting + SpawnPoints)
    │   │   └── ArenaProps.tscn       # Coberturas, rampas y pilares modulares (opcional)
    │   ├── player/
    │   │   ├── Player.tscn           # CharacterBody3D FPS + Camera3D + Shotgun + Raycasts
    │   │   └── Shotgun.tscn          # Modelo viewmodel, MuzzleFlash, Raycasts de perdigones
    │   ├── enemies/
    │   │   ├── EnemyRusher.tscn      # Variante rápida cuerpo a cuerpo ("rusher")
    │   │   ├── EnemyTank.tscn        # Variante pesada alta vida ("tank")
    │   │   ├── EnemyShooter.tscn     # Variante a distancia ("shooter")
    │   │   ├── EnemyProjectile.tscn  # Proyectil ligero para "shooter"
    │   │   └── WaveSpawner.tscn      # Nodo controlador de oleadas
    │   └── ui/
    │       ├── HUD.tscn              # HUD en partida + Panel IA + Hitmarker + AudioManager + CameraShake
    │       ├── MainMenu.tscn         # Pantalla de inicio (Jugar / Salir / Selector modo IA)
    │       └── GameOverScreen.tscn   # Pantalla de derrota / resumen de estadísticas
    └── scripts/
        ├── autoload/
        │   ├── GameManager.gd        # Bus de eventos desacoplado (ya existente, extendido según contrato)
        │   └── AIDirector.gd         # Director Táctico HTTP + Fallback offline
        ├── player/
        │   ├── PlayerController.gd   # Movimiento DOOM (aceleración rápida, salto, dash, take_damage)
        │   └── ShotgunController.gd  # Escopeta sin recarga, 8 perdigones RayCast3D, cooldown
        ├── enemies/
        │   ├── EnemyAI.gd            # IA base con NavigationAgent3D, máquina de estados y take_damage
        │   ├── EnemyProjectile.gd    # Movimiento lineal + colisión con grupo "player"
        │   └── WaveSpawner.gd        # Escucha director_decision_received e instancia enemigos
        └── ui/
            ├── HUDController.gd      # Vida, oleada, precisión, hitmarker, panel máquina de escribir
            ├── MainMenuController.gd # Lógica de inicio y transición a Main.tscn
            ├── GameOverController.gd # Resumen final y reinicio vía GameManager.start_new_run()
            ├── AudioManager.gd       # Reproductor desacoplado escuchando señales de GameManager
            └── CameraShake.gd        # Trauma/shake sobre Viewport Camera3D vía señales de GameManager
```

---

## 3. Contrato Completo del Autoload `GameManager.gd`

`GameManager.gd` (`res://scripts/autoload/GameManager.gd`) es el **único bus de eventos compartido** entre `feat/core-3d`, `feat/ai-systems` y `feat/ui-polish`. Ningún módulo de UI, IA o Jugador debe acoplarse directamente por ruta de nodo a los scripts de otro agente.

### 3.1 Estado Actual (Ya existente en `main`)
Los siguientes símbolos ya existen y **NO deben cambiar de firma ni renombrarse**:
- Señales:
  - `signal player_health_changed(current_hp: int, max_hp: int)`
  - `signal weapon_fired(hit_enemy: bool, weapon_name: String)`
  - `signal enemy_killed(enemy_type: String)`
  - `signal director_decision_received(decision: Dictionary)`
  - `signal wave_completed(wave_number: int)`
- Variables:
  - `var player_hp: int = 100`
  - `var max_hp: int = 100`
  - `var shots_fired: int = 0`
  - `var shots_hit: int = 0`
  - `var kills_count: int = 0`
  - `var current_wave: int = 1`
- Métodos:
  - `func register_shot(hit: bool, weapon: String) -> void`
  - `func register_kill(enemy_type: String) -> void`
  - `func get_accuracy() -> float`

### 3.2 Contrato Completo Extendido (Responsabilidad de `feat/core-3d`)
Antigravity IDE completará `GameManager.gd` preservando todo lo anterior y añadiendo exactamente los siguientes miembros:

```gdscript
# --- ENUMS Y ESTADO DE PARTIDA ---
enum GameState { MENU, PLAYING, PAUSED, GAME_OVER }

var current_state: GameState = GameState.MENU
var run_time_seconds: float = 0.0
var is_director_online: bool = false
var director_provider: String = "OFFLINE"

# --- SEÑALES ADICIONALES ---
signal game_started()
signal game_over(final_stats: Dictionary)
signal player_damaged(amount: int, source_position: Vector3)
signal wave_started(wave_number: int)
signal dash_used(cooldown_seconds: float)
signal director_status_changed(is_online: bool, provider: String)
```

#### Métodos Públicos Obligatorios de `GameManager`

| Firma del Método | Emite Señal(es) | Quién lo Llama | Descripción |
| :--- | :--- | :--- | :--- |
| `start_new_run() -> void` | `game_started`, `player_health_changed`, `wave_started` | `MainMenuController`, `GameOverController` | Resetea `player_hp = max_hp`, `shots_fired = 0`, `shots_hit = 0`, `kills_count = 0`, `current_wave = 1`, `run_time_seconds = 0.0`, pone `current_state = GameState.PLAYING`. |
| `apply_player_damage(amount: int, source_position: Vector3 = Vector3.ZERO) -> void` | `player_health_changed`, `player_damaged`, (`game_over` si HP <= 0) | `PlayerController.take_damage()` | Resta `amount` (clamp `0..max_hp`). Si llega a `0`, cambia a `GameState.GAME_OVER`, libera cursor (`Input.MOUSE_MODE_VISIBLE`) y emite `game_over(get_final_stats())`. |
| `heal_player(amount: int) -> void` | `player_health_changed` | `PlayerController` / pickups | Suma `amount` sin superar `max_hp`. |
| `register_shot(hit: bool, weapon: String) -> void` | `weapon_fired` | `ShotgunController` | *(Existente)* Incrementa `shots_fired` y `shots_hit` si `hit == true`. |
| `register_kill(enemy_type: String) -> void` | `enemy_killed` | `EnemyAI` | *(Existente)* Incrementa `kills_count` y emite `enemy_killed(enemy_type)`. |
| `advance_wave() -> void` | `wave_completed`, `wave_started` | `WaveSpawner` | Emite `wave_completed(current_wave)`, suma `1` a `current_wave` y emite `wave_started(current_wave)`. |
| `notify_director_decision(decision: Dictionary) -> void` | `director_decision_received` | `AIDirector` | Re-emite la decisión validada hacia `WaveSpawner` y `HUDController`. |
| `notify_director_status(is_online: bool, provider: String) -> void` | `director_status_changed` | `AIDirector` | Actualiza `is_director_online` y `director_provider` (`"GROQ"`, `"GEMINI"` u `"OFFLINE"`). |
| `notify_dash(cooldown_seconds: float) -> void` | `dash_used` | `PlayerController` | Notifica al HUD y AudioManager que se ejecutó un dash. |
| `get_accuracy() -> float` | — | `AIDirector`, `HUDController` | *(Existente)* Retorna rango `0.0` a `1.0`. |
| `get_director_telemetry() -> Dictionary` | — | `AIDirector` | Retorna `{"hp": player_hp, "max_hp": max_hp, "accuracy": get_accuracy(), "kills": kills_count, "wave": current_wave, "shots_fired": shots_fired, "time_survived": run_time_seconds}`. |
| `get_final_stats() -> Dictionary` | — | `GameManager`, `GameOverController` | Retorna `{"kills": kills_count, "wave": current_wave, "accuracy": get_accuracy(), "time_survived": run_time_seconds}`. |

> **Nota sobre `_process(delta: float)` en `GameManager.gd`:** Cuando `current_state == GameState.PLAYING`, acumula `run_time_seconds += delta`.

---

## 4. Grupos de Nodos, Capas de Colisión y Firmas Obligatorias

### 4.1 Grupos de Nodos Estándar (`add_to_group` / Inspector)
| Grupo | Nodos que pertenecen | Uso Desacoplado |
| :--- | :--- | :--- |
| `"player"` | Nodo raíz `Player` (`CharacterBody3D`) | `EnemyAI` lo localiza con `get_tree().get_first_node_in_group("player")` para perseguir y atacar. |
| `"enemies"` | Nodo raíz de cada enemigo (`CharacterBody3D`) | `WaveSpawner` cuenta enemigos vivos con `get_tree().get_nodes_in_group("enemies").size()`. |
| `"damageable"` | Todos los enemigos (y opcionalmente barriles/objetivos) | `ShotgunController` verifica `collider.is_in_group("damageable")` antes de invocar `take_damage()`. |
| `"spawn_points"` | `Marker3D` ubicados en la arena (`Main.tscn`) | `WaveSpawner` obtiene posiciones seguras de aparición con `get_tree().get_nodes_in_group("spawn_points")`. |

### 4.2 Firmas de Métodos Obligatorias entre Escenas
- **En todo nodo del grupo `"damageable"` (`EnemyAI.gd`, etc.):**
  ```gdscript
  func take_damage(amount: int) -> void
  ```
- **En el nodo raíz `"player"` (`PlayerController.gd`):**
  ```gdscript
  func take_damage(amount: int) -> void
  ```
  Internamente `PlayerController.take_damage(amount)` debe invocar `GameManager.apply_player_damage(amount, global_position)` (o recibir posición opcional mediante un método auxiliar `take_damage_from(amount: int, source_pos: Vector3) -> void` si el atacante quiere pasar dirección, manteniendo `take_damage(amount: int)` como firma mínima garantizada).
- **En `WaveSpawner.gd`:**
  - Escucha `GameManager.director_decision_received` y respeta el límite de **máximo 12 enemigos simultáneos** en escena para proteger los 60 FPS en la MX450.

### 4.3 Capas de Colisión Física (`project.godot`)
| Capa (Bit) | Nombre | Colisiona con (Mask) |
| :--- | :--- | :--- |
| `Layer 1` | `World` (Piso, muros, coberturas) | `Player`, `Enemies`, `Projectiles` |
| `Layer 2` | `Player` | `World`, `Enemies`, `EnemyProjectiles` |
| `Layer 3` | `Enemies` | `World`, `Player`, `Enemies` |
| `Layer 4` | `EnemyProjectiles` | `World`, `Player` |

- **Raycast de la Escopeta (`ShotgunController.gd`):** `collision_mask = 1 | 4` (bits de Layer 1 `World` + Layer 3 `Enemies`, es decir `1 + 4 = 5`), con `hit_from_inside = false` y excluyendo al propio `Player`.

### 4.4 Acciones de `InputMap` (`project.godot`)
- `move_forward` (`W`), `move_back` (`S`), `move_left` (`A`), `move_right` (`D`)
- `jump` (`Space`)
- `dash` (`Shift`)
- `shoot` (`Mouse Left Button`)
- `pause` (`Escape`)

---

## 5. Esquema JSON Estricto de `AIDirector.gd`

Cada **18.0 segundos** (solo cuando `GameManager.current_state == GameManager.GameState.PLAYING`), `AIDirector.gd` lee `GameManager.get_director_telemetry()` y realiza una petición HTTP asíncrona (`HTTPRequest`) a Groq API o Gemini API (leyendo la clave de variable de entorno `OS.get_environment("NEMESIS_API_KEY")` o un archivo local `.env` ignorado por Git).

### 5.1 Esquema JSON Obligatorio de Salida
Tanto la respuesta de la API como el respaldo offline **DEBEN** producir un `Dictionary` con exactamente estas 4 claves y tipos:

```json
{
  "taunt": "Tu puntería da lástima, sujeto. Envío cazadores rápidos.",
  "enemy_type": "rusher",
  "spawn_count": 4,
  "speed_multiplier": 1.25
}
```

| Clave | Tipo GDScript | Valores Permitidos / Rango | Regla de Sanitización en `AIDirector.gd` |
| :--- | :--- | :--- | :--- |
| `taunt` | `String` | No vacío, `<= 120` caracteres, en español | Si falta o está vacío, usar frase táctica por defecto. Truncar a 120 chars. |
| `enemy_type` | `String` | Enum estricto: `"rusher"`, `"tank"`, `"shooter"` | Si viene otro string, hacer fallback a `"rusher"`. |
| `spawn_count` | `int` | Rango `1` a `8` | Convertir a `int` y aplicar `clampi(val, 1, 8)`. |
| `speed_multiplier` | `float` | Rango `0.8` a `1.6` | Convertir a `float` y aplicar `clampf(val, 0.8, 1.6)`. |

### 5.2 Reglas de Resiliencia y Modo Offline Obligatorio
1. **Timeout HTTP:** Máximo `4.5` segundos (`request_node.timeout = 4.5`). Nunca bloquear el hilo principal.
2. **Activación Automática del Fallback Offline:** Si no hay API key configurada, si falla la red, si hay código HTTP != 200, si el JSON es inválido o excede el timeout:
   - `AIDirector.gd` ejecuta `_generate_offline_decision(telemetry: Dictionary) -> Dictionary` en `< 1 ms`.
   - Emite `GameManager.notify_director_status(false, "OFFLINE")`.
3. **Heurística del Fallback Offline:**
   - Si `accuracy >= 0.55` y `hp >= 60`: envía `"shooter"` o `"tank"` (`spawn_count = 3..5`, `speed_multiplier = 1.25`) con burla adaptativa.
   - Si `hp < 35`: envía `"rusher"` (`spawn_count = 2..3`, `speed_multiplier = 1.35`) intentando rematar al jugador.
   - Caso balanceado: rota entre `"rusher"`, `"tank"` y `"shooter"` escalando ligeramente con `wave`.
4. **Control de Oleadas:** Cada decisión recibida dispara el spawn en `WaveSpawner.gd`; cada 2 decisiones (o al limpiar oleada), `WaveSpawner` llama `GameManager.advance_wave()`.

---

## 6. Matriz Estricta de Propiedad de Archivos (0 Conflictos en Git)

Cada agente trabaja **exclusivamente** en su worktree y solo puede crear/modificar archivos en sus rutas asignadas.

| Ruta / Archivo | Propietario Único | Rama / Worktree | Prohibido para los demás |
| :--- | :--- | :--- | :--- |
| `godot_project/project.godot` | **Antigravity IDE** | `feat/core-3d` (`worktree-antigravity`) | Devin y Kiro **PROHIBIDO** editar |
| `godot_project/scripts/autoload/GameManager.gd` | **Antigravity IDE** | `feat/core-3d` (`worktree-antigravity`) | Devin y Kiro **PROHIBIDO** editar |
| `godot_project/scenes/main/*` | **Antigravity IDE** | `feat/core-3d` (`worktree-antigravity`) | Devin y Kiro **PROHIBIDO** editar |
| `godot_project/scenes/player/*` | **Antigravity IDE** | `feat/core-3d` (`worktree-antigravity`) | Devin y Kiro **PROHIBIDO** editar |
| `godot_project/scripts/player/*` | **Antigravity IDE** | `feat/core-3d` (`worktree-antigravity`) | Devin y Kiro **PROHIBIDO** editar |
| `godot_project/assets/textures/*` | **Antigravity IDE** | `feat/core-3d` (`worktree-antigravity`) | Devin y Kiro **PROHIBIDO** editar |
| `godot_project/assets/models/*` | **Antigravity IDE** (arena/arma) / **Devin** (enemigos `.glb` con prefijo `enemy_`) | Separados por prefijo `arena_*`/`weapon_*` vs `enemy_*` | No sobrescribir modelos ajenos |
| `godot_project/scripts/autoload/AIDirector.gd` | **Devin Local** | `feat/ai-systems` (`worktree-devin`) | Antigravity y Kiro **PROHIBIDO** editar |
| `godot_project/scripts/enemies/*` | **Devin Local** | `feat/ai-systems` (`worktree-devin`) | Antigravity y Kiro **PROHIBIDO** editar |
| `godot_project/scenes/enemies/*` | **Devin Local** | `feat/ai-systems` (`worktree-devin`) | Antigravity y Kiro **PROHIBIDO** editar |
| `godot_project/scenes/ui/*` | **Kiro IDE** | `feat/ui-polish` (`worktree-kiro`) | Antigravity y Devin **PROHIBIDO** editar |
| `godot_project/scripts/ui/*` | **Kiro IDE** | `feat/ui-polish` (`worktree-kiro`) | Antigravity y Devin **PROHIBIDO** editar |
| `godot_project/assets/audio/*` | **Kiro IDE** | `feat/ui-polish` (`worktree-kiro`) | Antigravity y Devin **PROHIBIDO** editar |
| `.kiro/specs/*` | **Kiro IDE** | `feat/ui-polish` (`worktree-kiro`) | Antigravity y Devin **PROHIBIDO** editar |

### 6.1 Estrategia de Desacoplamiento en Desarrollo Aislado
- **Kiro (`CameraShake.gd` y `AudioManager.gd`)**:
  - `AudioManager.gd` y `CameraShake.gd` se instancian como nodos hijos dentro de `HUD.tscn` (en `scenes/ui/`).
  - `CameraShake.gd` accede a la cámara activa mediante `get_viewport().get_camera_3d()` y modifica únicamente `h_offset` y `v_offset` al recibir `GameManager.weapon_fired` o `GameManager.player_damaged`. Así Kiro **nunca** toca `Player.tscn`.
- **Devin (`WaveSpawner.tscn` y `EnemyAI.gd`)**:
  - `WaveSpawner.gd` localiza los puntos de aparición mediante `get_tree().get_nodes_in_group("spawn_points")` y el `NavigationRegion3D` por clase/grupo, sin rutas fijas hacia `Main.tscn`.
  - Si durante pruebas aisladas en `worktree-devin` necesita probar enemigos, crea una escena temporal o la elimina antes del commit final, sin tocar `scenes/main/Main.tscn`.
- **Integración Final en `main`**:
  1. Mergear `feat/core-3d` → `main`
  2. Mergear `feat/ai-systems` → `main`
  3. Mergear `feat/ui-polish` → `main`
  4. Paso único de ensamblaje en `main` (cero conflictos): registrar `AIDirector="*res://scripts/autoload/AIDirector.gd"` en `project.godot`, establecer `run/main_scene="res://scenes/ui/MainMenu.tscn"` (o `Main.tscn` según flujo), e instanciar `HUD.tscn` y `WaveSpawner.tscn` dentro de `Main.tscn`.
