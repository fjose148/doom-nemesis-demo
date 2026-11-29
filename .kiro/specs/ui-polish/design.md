# Design — UI Polish (`feat/ui-polish`)

**Proyecto:** DOOM: PROTOCOLO NÉMESIS  
**Referencia:** `requirements.md`, `docs/ARCHITECTURE.md`, `.kiro/steering/godot-standards.md`

---

## 1. Árbol de Escenas UI

```
HUD.tscn
└── CanvasLayer (layer=1)
    ├── HUDController.gd  ← script raíz
    ├── VBoxContainer "TopLeft"
    │   ├── Label "LabelOleada"          → REQ-1.2
    │   └── Label "LabelBajas"           → REQ-1.2
    ├── HBoxContainer "LifeBar"
    │   ├── ProgressBar "HPBar"          → REQ-1.1
    │   └── Label "LabelHP"             → REQ-1.1
    ├── Label "LabelAccuracy"            → REQ-1.3
    ├── HBoxContainer "DashIndicator"   → REQ-1.4
    │   ├── Label "LabelDashStatus"
    │   └── ProgressBar "DashBar"
    ├── CenterContainer "Crosshair"      → REQ-1.5
    │   ├── ColorRect "CrossH"           (mira horizontal)
    │   └── ColorRect "CrossV"           (mira vertical)
    ├── Control "Hitmarker"              → REQ-1.5
    │   ├── ColorRect "HitLine1"         (diagonal /)
    │   └── ColorRect "HitLine2"         (diagonal \)
    ├── ColorRect "DamageVignette"       → REQ-1.6 (anchors=full rect, z=top)
    ├── PanelContainer "NemesisPanel"   → REQ-1.7
    │   └── VBoxContainer
    │       ├── Label "LabelNemesisTitle"
    │       ├── Label "LabelDirectorStatus"
    │       └── Label "LabelTaunt"
    ├── AudioManager   (Node, script AudioManager.gd)  → REQ-4
    └── CameraShake    (Node, script CameraShake.gd)   → REQ-5

MainMenu.tscn
└── CanvasLayer (layer=0)
    ├── MainMenuController.gd ← script raíz
    ├── CenterContainer
    │   └── VBoxContainer
    │       ├── Label "LabelTitle"       "DOOM: PROTOCOLO NÉMESIS"
    │       ├── Label "LabelAIStatus"    → REQ-2.4
    │       ├── Button "BtnPlay"         → REQ-2.2
    │       └── Button "BtnQuit"        → REQ-2.3

GameOverScreen.tscn
└── CanvasLayer (layer=10)        ← alta prioridad para overlay
    ├── GameOverController.gd ← script raíz
    ├── ColorRect "Background"   (semiopaco oscuro, anchors=full)
    └── CenterContainer
        └── VBoxContainer
            ├── Label "LabelTitle"      "NÉMESIS TE HA ELIMINADO"
            ├── Label "LabelKills"      → REQ-3.2
            ├── Label "LabelWave"       → REQ-3.2
            ├── Label "LabelAccuracy"   → REQ-3.2
            ├── Label "LabelTime"       → REQ-3.2
            ├── Button "BtnRetry"       → REQ-3.3
            └── Button "BtnMenu"        → REQ-3.4
```

---

## 2. Diseño de Scripts

### 2.1 `HUDController.gd`

```
extends CanvasLayer

Señales escuchadas (con verificación has_signal para las extendidas):
  - GameManager.player_health_changed  → _on_health_changed(hp, max_hp)
  - GameManager.weapon_fired           → _on_weapon_fired(hit, weapon)
  - GameManager.enemy_killed           → _on_enemy_killed(type)
  - GameManager.wave_started*          → _on_wave_started(n)
  - GameManager.player_damaged*        → _on_player_damaged(amount, pos)
  - GameManager.director_decision_received → _on_director_decision(decision)
  - GameManager.director_status_changed*  → _on_director_status(online, provider)
  - GameManager.dash_used*             → _on_dash_used(cooldown)

Variables de estado:
  - _kills_count: int = 0
  - _dash_timer: float = 0.0
  - _dash_cooldown: float = 0.0
  - _taunt_tween: Tween
  - _damage_tween: Tween
  - _hitmarker_tween: Tween
  - _wave_tween: Tween
  - _dash_tween: Tween

Lógica _process(delta):
  - Si _dash_timer > 0: decrementar, actualizar DashBar, cambiar color cuando llega a 0.
```

### 2.2 `MainMenuController.gd`

```
extends CanvasLayer

_ready():
  - BtnPlay.pressed.connect(_on_play_pressed)
  - BtnQuit.pressed.connect(_on_quit_pressed)
  - Comprobar OS.get_environment("NEMESIS_API_KEY") para LabelAIStatus

_on_play_pressed():
  - GameManager.start_new_run()  [verificar has_method]
  - get_tree().change_scene_to_file("res://scenes/main/Main.tscn")

_on_quit_pressed():
  - get_tree().quit()
```

### 2.3 `GameOverController.gd`

```
extends CanvasLayer

_ready():
  - visible = false
  - Conectar defensivamente: if GameManager.has_signal("game_over"):
      GameManager.game_over.connect(_on_game_over)
  - BtnRetry.pressed.connect(_on_retry)
  - BtnMenu.pressed.connect(_on_menu)

_on_game_over(final_stats: Dictionary):
  - Rellenar Labels con final_stats
  - visible = true

_on_retry():
  - GameManager.start_new_run() [has_method check]
  - get_tree().change_scene_to_file("res://scenes/main/Main.tscn")

_on_menu():
  - get_tree().change_scene_to_file("res://scenes/ui/MainMenu.tscn")
```

### 2.4 `AudioManager.gd`

```
extends Node

Constantes:
  POOL_SIZE: int = 8
  SFX_PATHS: Dictionary = {
    "shotgun": "res://assets/audio/sfx_shotgun_fire.wav",
    "hit":     "res://assets/audio/sfx_hit_confirm.wav",
    "hurt":    "res://assets/audio/sfx_player_hurt.wav",
    "down":    "res://assets/audio/sfx_enemy_down.wav",
    "dash":    "res://assets/audio/sfx_dash.wav",
    "wave":    "res://assets/audio/sfx_wave_alert.wav",
    "taunt":   "res://assets/audio/sfx_nemesis_taunt.wav",
  }

Variables:
  _pool: Array[AudioStreamPlayer] = []
  _streams: Dictionary = {}   # key → AudioStream (precargado o generado)

_ready():
  - Crear pool de 8 AudioStreamPlayer con add_child()
  - Para cada clave de SFX_PATHS: intentar ResourceLoader.load(); si null → _generate_tone(freq, dur)
  - Conectar señales de GameManager defensivamente

_play(key: String, volume_db: float):
  - Busca primer player .stream_paused o !.playing en _pool
  - Asigna .stream, .volume_db, llama .play()

_generate_tone(freq: float, duration: float) → AudioStreamWAV:
  - Genera PCM 16-bit a 22050 Hz, forma de onda sinusoidal con fade out,
    envuelta en AudioStreamWAV, fill_samples()
```

### 2.5 `CameraShake.gd`

```
extends Node

Constantes:
  MAX_SHAKE_OFFSET: float = 8.0
  DECAY_RATE: float = 1.5

Variables:
  _trauma: float = 0.0
  _time_acc: float = 0.0

_process(delta):
  - Si _trauma <= 0: return
  - _trauma = max(0.0, _trauma - DECAY_RATE * delta)
  - var cam: Camera3D = get_viewport().get_camera_3d()
  - Si cam == null: return
  - var shake: float = _trauma * _trauma * MAX_SHAKE_OFFSET
  - _time_acc += delta
  - cam.h_offset = sin(_time_acc * 37.3) * shake
  - cam.v_offset = sin(_time_acc * 29.7) * shake

func add_trauma(amount: float) -> void:
  - _trauma = clampf(_trauma + amount, 0.0, 1.0)

Señales:
  - weapon_fired → add_trauma(0.25)
  - player_damaged → add_trauma(clampf(amount / 100.0, 0.1, 0.8))
```

---

## 3. Estilo Visual (Referencia DOOM sci-fi / infierno)

| Elemento | Color Principal | Fuente / Tipografía |
| :--- | :--- | :--- |
| Texto HUD general | `Color(0.9, 0.9, 0.9)` (blanco grisáceo) | `ThemeDB.fallback_font` bold |
| Barra HP (sano) | `Color(0.2, 0.9, 0.3)` | — |
| Barra HP (crítico < 30%) | `Color(1.0, 0.15, 0.1)` | — |
| Hitmarker | `Color(1.0, 0.3, 0.1, 1.0)` | — |
| Viñeta daño | `Color(0.85, 0.0, 0.0, 0.45)` | — |
| Panel Némesis fondo | `Color(0.05, 0.0, 0.0, 0.85)` | — |
| Director ONLINE | `Color(0.0, 1.0, 0.4)` | — |
| Director OFFLINE | `Color(1.0, 0.65, 0.0)` | — |
| Mira | `Color(1.0, 1.0, 1.0, 0.85)` | — |
| Fondo GameOver | `Color(0.0, 0.0, 0.0, 0.75)` | — |

---

## 4. Gestión de Señales Defensiva

Dado que `GameManager.gd` en la rama `feat/ui-polish` solo contiene las 5 señales base antes del merge, todas las señales extendidas deben conectarse con el patrón:

```gdscript
if GameManager.has_signal("player_damaged"):
    GameManager.player_damaged.connect(_on_player_damaged)
```

Señales **base** (siempre disponibles, conexión directa sin `has_signal`):
- `player_health_changed`
- `weapon_fired`
- `enemy_killed`
- `director_decision_received`
- `wave_completed`

Señales **extendidas** (conectar solo con `has_signal`):
- `wave_started`
- `player_damaged`
- `game_over`
- `dash_used`
- `director_status_changed`
- `game_started`

---

## 5. Flujo de Estados UI

```
[MainMenu.tscn]
    │  BtnPlay → GameManager.start_new_run() + change_scene(Main.tscn)
    ▼
[Main.tscn]  ← (creado por Agente 1, rama feat/core-3d)
  instancia HUD.tscn como hijo
    │
    │  game_over signal
    ▼
[GameOverScreen.tscn] (overlay, CanvasLayer layer=10)
    │  BtnRetry → GameManager.start_new_run() + change_scene(Main.tscn)
    │  BtnMenu  → change_scene(MainMenu.tscn)
    ▼
  (ciclo)
```

---

## 6. Archivos de Audio Requeridos

| Archivo | Generación | Frecuencia (si procedural) | Duración |
| :--- | :--- | :--- | :--- |
| `sfx_shotgun_fire.wav` | Procedural fallback | 180 Hz (ruido bajo) | 0.25s |
| `sfx_hit_confirm.wav` | Procedural fallback | 1200 Hz, tono corto | 0.08s |
| `sfx_player_hurt.wav` | Procedural fallback | 300 Hz descendente | 0.20s |
| `sfx_enemy_down.wav` | Procedural fallback | 220 Hz pulso | 0.15s |
| `sfx_dash.wav` | Procedural fallback | 800 Hz ascendente | 0.12s |
| `sfx_wave_alert.wav` | Procedural fallback | 440→880 Hz | 0.30s |
| `sfx_nemesis_taunt.wav` | Procedural fallback | 320 Hz tono oscuro | 0.25s |

Todos los archivos `.wav` generados por `AudioManager._generate_tone()` viven en `res://assets/audio/` si se persisten, o en memoria como `AudioStreamWAV` sin archivos si se genera en runtime.

---

## 7. Consideraciones de Rendimiento

- `DamageVignette`: `ColorRect` con `anchors_preset = PRESET_FULL_RECT`. El `Tween` modifica solo `modulate:a`. Sin shaders.
- Hitmarker: 2 `ColorRect` con `rotation` a `±45°`. Solo `modulate:a` via `Tween`.
- Panel Némesis: `Label.visible_characters` avanza via `Tween` método `tween_property`. Sin loops de string en `_process`.
- AudioManager: pool pre-asignado en `_ready()`. `_play()` busca jugador libre sin alocar.
- CameraShake: sin Tween, lógica en `_process` con aritmética float directa. < 10 μs por frame.
