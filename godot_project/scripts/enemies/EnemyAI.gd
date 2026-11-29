class_name EnemyAI
extends CharacterBody3D
## Enemigo base de NÉMESIS: persigue al jugador con NavigationAgent3D y ataca
## cuerpo a cuerpo o con proyectiles cuando está en rango y tiene línea de visión.

enum State { CHASE, ATTACK, DEAD }

const TARGET_REFRESH_INTERVAL: float = 0.2
const ENEMY_COLLISION_LAYER: int = 4
const ENEMY_COLLISION_MASK: int = 7
const LINE_OF_SIGHT_MASK: int = 1
const ACCELERATION: float = 40.0
const TURN_SPEED: float = 10.0
const HIT_FLASH_DURATION: float = 0.08
const MIN_BUFF_MULTIPLIER: float = 0.5
const MAX_BUFF_MULTIPLIER: float = 2.0
const PLAYER_AIM_OFFSET: Vector3 = Vector3(0.0, 0.5, 0.0)
const HIT_FLASH_COLOR: Color = Color(1.0, 0.08, 0.05, 0.6)

@export var enemy_type: String = "rusher"
@export var max_hp: int = 60
@export var base_speed: float = 6.0
@export var attack_damage: int = 12
@export var attack_range: float = 2.2
@export var attack_cooldown: float = 1.0
@export var is_ranged: bool = false
@export var projectile_scene: PackedScene
@export var projectile_speed: float = 20.0
@export var eye_height: float = 1.3

static var _hit_flash_material: StandardMaterial3D = null

var hp: int = 0
var _state: State = State.CHASE
var _speed_multiplier: float = 1.0
var _target_refresh_timer: float = 0.0
var _attack_timer: float = 0.0
var _has_line_of_sight: bool = false
var _player: Node3D = null
var _meshes: Array[MeshInstance3D] = []
var _flash_tween: Tween = null
var _attack_tween: Tween = null
var _visual_base_scale: Vector3 = Vector3.ONE

@onready var _nav_agent: NavigationAgent3D = $NavigationAgent3D
@onready var _muzzle: Marker3D = get_node_or_null("Muzzle") as Marker3D
@onready var _visual: Node3D = get_node_or_null("Visual") as Node3D


func _ready() -> void:
	add_to_group("enemies")
	add_to_group("damageable")
	collision_layer = ENEMY_COLLISION_LAYER
	collision_mask = ENEMY_COLLISION_MASK
	hp = max_hp
	_attack_timer = attack_cooldown * 0.5
	_target_refresh_timer = randf() * TARGET_REFRESH_INTERVAL
	if _visual != null:
		_visual_base_scale = _visual.scale
	_collect_meshes(_visual if _visual != null else self)


func _physics_process(delta: float) -> void:
	if _state == State.DEAD:
		return

	_attack_timer = maxf(_attack_timer - delta, 0.0)
	if not is_on_floor():
		velocity += get_gravity() * delta

	_target_refresh_timer -= delta
	if _target_refresh_timer <= 0.0:
		_target_refresh_timer = TARGET_REFRESH_INTERVAL
		_refresh_target()

	if not _is_player_valid():
		_apply_horizontal_velocity(Vector3.ZERO, delta)
		move_and_slide()
		return

	var to_player: Vector3 = _player.global_position - global_position
	var flat_to_player: Vector3 = Vector3(to_player.x, 0.0, to_player.z)

	if to_player.length() <= attack_range and _has_line_of_sight:
		_state = State.ATTACK
		_apply_horizontal_velocity(Vector3.ZERO, delta)
		_face_direction(flat_to_player, delta)
		if _attack_timer <= 0.0:
			_perform_attack()
	else:
		_state = State.CHASE
		var move_direction: Vector3 = _get_move_direction()
		_apply_horizontal_velocity(move_direction * get_current_speed(), delta)
		_face_direction(move_direction if move_direction != Vector3.ZERO else flat_to_player, delta)

	move_and_slide()


## Firma obligatoria del grupo "damageable" (ARCHITECTURE.md Sección 4.2).
func take_damage(amount: int) -> void:
	if _state == State.DEAD or amount <= 0:
		return
	hp -= amount
	_play_hit_flash()
	if hp <= 0:
		_die()


## Ajuste de velocidad ordenado por el Director Táctico (speed_multiplier).
func apply_director_buff(speed_mult: float) -> void:
	_speed_multiplier = clampf(speed_mult, MIN_BUFF_MULTIPLIER, MAX_BUFF_MULTIPLIER)


func get_current_speed() -> float:
	return base_speed * _speed_multiplier


func is_dead() -> bool:
	return _state == State.DEAD


func _refresh_target() -> void:
	if not _is_player_valid():
		_player = get_tree().get_first_node_in_group("player") as Node3D
	if not _is_player_valid():
		_has_line_of_sight = false
		return
	_nav_agent.target_position = _player.global_position
	var in_range: bool = global_position.distance_to(_player.global_position) <= attack_range + 1.0
	_has_line_of_sight = in_range and _check_line_of_sight()


func _is_player_valid() -> bool:
	return _player != null and is_instance_valid(_player) and _player.is_inside_tree()


func _check_line_of_sight() -> bool:
	var from: Vector3 = global_position + Vector3.UP * eye_height
	var to: Vector3 = _player.global_position + PLAYER_AIM_OFFSET
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to, LINE_OF_SIGHT_MASK, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _get_move_direction() -> Vector3:
	var target_point: Vector3 = _player.global_position
	if _is_navigation_ready() and not _nav_agent.is_navigation_finished():
		var next_point: Vector3 = _nav_agent.get_next_path_position()
		if next_point.distance_squared_to(global_position) > 0.0025:
			target_point = next_point
	var direction: Vector3 = target_point - global_position
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		return Vector3.ZERO
	return direction.normalized()


func _is_navigation_ready() -> bool:
	var navigation_map: RID = _nav_agent.get_navigation_map()
	return navigation_map.is_valid() and NavigationServer3D.map_get_iteration_id(navigation_map) > 0


func _apply_horizontal_velocity(target_velocity: Vector3, delta: float) -> void:
	velocity.x = move_toward(velocity.x, target_velocity.x, ACCELERATION * delta)
	velocity.z = move_toward(velocity.z, target_velocity.z, ACCELERATION * delta)


func _face_direction(direction: Vector3, delta: float) -> void:
	if direction.length_squared() < 0.001:
		return
	var target_yaw: float = atan2(-direction.x, -direction.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(TURN_SPEED * delta, 0.0, 1.0))


func _perform_attack() -> void:
	_attack_timer = attack_cooldown
	if is_ranged and projectile_scene != null:
		_fire_projectile()
	else:
		_deal_melee_damage()
	_play_attack_telegraph()


func _deal_melee_damage() -> void:
	if _player.has_method("take_damage_from"):
		_player.call("take_damage_from", attack_damage, global_position)
	elif _player.has_method("take_damage"):
		_player.call("take_damage", attack_damage)


func _fire_projectile() -> void:
	var projectile: Node3D = projectile_scene.instantiate() as Node3D
	if projectile == null:
		return
	var container: Node = get_tree().current_scene if get_tree().current_scene != null else get_parent()
	container.add_child(projectile)
	var origin: Vector3 = _muzzle.global_position if _muzzle != null else global_position + Vector3.UP * eye_height
	projectile.global_position = origin
	var direction: Vector3 = (_player.global_position + PLAYER_AIM_OFFSET - origin).normalized()
	if projectile.has_method("launch"):
		projectile.call("launch", direction, projectile_speed, attack_damage)


func _die() -> void:
	_state = State.DEAD
	hp = 0
	remove_from_group("enemies")
	remove_from_group("damageable")
	collision_layer = 0
	collision_mask = 0
	set_physics_process(false)
	GameManager.register_kill(enemy_type)
	queue_free()


func _play_hit_flash() -> void:
	if _meshes.is_empty():
		return
	var overlay: StandardMaterial3D = _get_hit_flash_material()
	for mesh: MeshInstance3D in _meshes:
		mesh.material_overlay = overlay
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_interval(HIT_FLASH_DURATION)
	_flash_tween.tween_callback(_clear_hit_flash)


func _clear_hit_flash() -> void:
	for mesh: MeshInstance3D in _meshes:
		if is_instance_valid(mesh):
			mesh.material_overlay = null


func _play_attack_telegraph() -> void:
	if _visual == null:
		return
	if _attack_tween != null and _attack_tween.is_valid():
		_attack_tween.kill()
	_visual.scale = _visual_base_scale
	_attack_tween = create_tween()
	_attack_tween.tween_property(_visual, "scale", _visual_base_scale * 1.12, 0.06)
	_attack_tween.tween_property(_visual, "scale", _visual_base_scale, 0.1)


func _collect_meshes(node: Node) -> void:
	for child: Node in node.get_children():
		if child is MeshInstance3D:
			_meshes.append(child as MeshInstance3D)
		_collect_meshes(child)


static func _get_hit_flash_material() -> StandardMaterial3D:
	if _hit_flash_material == null:
		_hit_flash_material = StandardMaterial3D.new()
		_hit_flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_hit_flash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_hit_flash_material.albedo_color = HIT_FLASH_COLOR
	return _hit_flash_material
