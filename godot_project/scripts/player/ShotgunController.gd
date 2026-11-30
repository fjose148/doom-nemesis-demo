extends Node3D
class_name ShotgunController

@export var fire_cooldown: float = 0.55
@export var pellet_count: int = 8
@export var pellet_damage: int = 15
@export var max_range: float = 40.0
@export var spread_angle_deg: float = 5.5
@export var collision_mask: int = 5

@onready var viewmodel_pivot: Node3D = $ViewmodelPivot
@onready var muzzle_flash: OmniLight3D = $MuzzleFlash
@onready var muzzle_flash_mesh: MeshInstance3D = $MuzzleFlashMesh
@onready var muzzle_sparks: GPUParticles3D = get_node_or_null("MuzzleSparks") as GPUParticles3D
@onready var impact_sparks_world: GPUParticles3D = get_node_or_null("ImpactSparksWorld") as GPUParticles3D
@onready var impact_sparks_enemy: GPUParticles3D = get_node_or_null("ImpactSparksEnemy") as GPUParticles3D

const IMPACT_POOL_SIZE: int = 6
const IMPACT_SURFACE_OFFSET: float = 0.03

var _cooldown_timer: float = 0.0
var _recoil_tween: Tween = null
var _flash_tween: Tween = null
var _rest_position: Vector3 = Vector3.ZERO
var _rest_rotation: Vector3 = Vector3.ZERO
var _world_impact_pool: Array[GPUParticles3D] = []
var _enemy_impact_pool: Array[GPUParticles3D] = []
var _world_impact_index: int = 0
var _enemy_impact_index: int = 0


func _ready() -> void:
	_rest_position = viewmodel_pivot.position
	_rest_rotation = viewmodel_pivot.rotation
	muzzle_flash.visible = false
	muzzle_flash.shadow_enabled = false
	muzzle_flash.light_energy = 0.0
	muzzle_flash_mesh.visible = false
	_world_impact_pool = _build_impact_pool(impact_sparks_world)
	_enemy_impact_pool = _build_impact_pool(impact_sparks_enemy)


func _process(delta: float) -> void:
	if _cooldown_timer > 0.0:
		_cooldown_timer = maxf(0.0, _cooldown_timer - delta)


func can_fire() -> bool:
	return _cooldown_timer <= 0.0


func try_fire(ray_origin: Vector3, ray_forward: Vector3, exclude_rids: Array[RID]) -> bool:
	if not can_fire():
		return false

	_cooldown_timer = fire_cooldown
	var any_hit: bool = _fire_pellets(ray_origin, ray_forward, exclude_rids)
	GameManager.register_shot(any_hit, "shotgun")
	_play_muzzle_flash()
	_play_recoil()
	return true


func _fire_pellets(ray_origin: Vector3, ray_forward: Vector3, exclude_rids: Array[RID]) -> bool:
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var forward_dir: Vector3 = ray_forward.normalized()
	var up_ref: Vector3 = Vector3.UP if absf(forward_dir.dot(Vector3.UP)) < 0.99 else Vector3.FORWARD
	var aim_basis: Basis = Basis.looking_at(forward_dir, up_ref)
	var max_spread_rad: float = deg_to_rad(spread_angle_deg)
	var any_hit: bool = false

	for pellet_index: int in range(pellet_count):
		var spread_dir: Vector3 = _get_cone_direction(aim_basis, max_spread_rad, pellet_index == 0)
		var ray_end: Vector3 = ray_origin + spread_dir * max_range
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			ray_origin,
			ray_end,
			collision_mask
		)
		query.hit_from_inside = false
		query.collide_with_areas = false
		query.collide_with_bodies = true
		query.exclude = exclude_rids

		var hit_result: Dictionary = space_state.intersect_ray(query)
		if hit_result.is_empty():
			continue

		var hit_enemy: bool = false
		var collider_obj: Object = hit_result.get("collider", null)
		if collider_obj is Node:
			var collider_node: Node = collider_obj as Node
			if collider_node.is_in_group("damageable") and collider_node.has_method("take_damage"):
				collider_node.call("take_damage", pellet_damage)
				any_hit = true
				hit_enemy = true

		var hit_position: Vector3 = hit_result.get("position", ray_end)
		var hit_normal: Vector3 = hit_result.get("normal", -spread_dir)
		_spawn_impact_sparks(hit_position, hit_normal, hit_enemy)

	return any_hit


func _get_cone_direction(aim_basis: Basis, max_angle_rad: float, is_center_pellet: bool) -> Vector3:
	if is_center_pellet:
		return (-aim_basis.z).normalized()

	var phi: float = randf() * TAU
	var theta: float = sqrt(randf()) * max_angle_rad
	var sin_theta: float = sin(theta)
	var local_dir: Vector3 = Vector3(
		sin_theta * cos(phi),
		sin_theta * sin(phi),
		-cos(theta)
	)
	return (aim_basis * local_dir).normalized()


func _play_muzzle_flash() -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()

	muzzle_flash.visible = true
	muzzle_flash.light_energy = 3.5
	muzzle_flash_mesh.visible = true
	muzzle_flash_mesh.scale = Vector3.ONE * randf_range(0.85, 1.2)
	muzzle_flash_mesh.rotation.z = randf() * TAU
	if muzzle_sparks != null:
		muzzle_sparks.restart()

	_flash_tween = create_tween()
	_flash_tween.set_parallel(true)
	_flash_tween.tween_property(muzzle_flash, "light_energy", 0.0, 0.08)
	_flash_tween.tween_property(muzzle_flash_mesh, "scale", Vector3.ONE * 0.25, 0.06)
	_flash_tween.set_parallel(false)
	_flash_tween.tween_callback(_hide_muzzle_flash)


func _build_impact_pool(template: GPUParticles3D) -> Array[GPUParticles3D]:
	var pool: Array[GPUParticles3D] = []
	if template == null:
		return pool
	template.emitting = false
	pool.append(template)
	for i: int in range(IMPACT_POOL_SIZE - 1):
		var emitter: GPUParticles3D = template.duplicate() as GPUParticles3D
		emitter.emitting = false
		add_child(emitter)
		pool.append(emitter)
	return pool


func _spawn_impact_sparks(hit_position: Vector3, hit_normal: Vector3, hit_enemy: bool) -> void:
	var pool: Array[GPUParticles3D] = _enemy_impact_pool if hit_enemy else _world_impact_pool
	if pool.is_empty():
		return

	var emitter: GPUParticles3D
	if hit_enemy:
		emitter = pool[_enemy_impact_index]
		_enemy_impact_index = (_enemy_impact_index + 1) % pool.size()
	else:
		emitter = pool[_world_impact_index]
		_world_impact_index = (_world_impact_index + 1) % pool.size()

	var normal: Vector3 = hit_normal.normalized() if hit_normal.length_squared() > 0.0001 else Vector3.UP
	var spark_basis: Basis
	if normal.dot(Vector3.UP) < -0.999:
		spark_basis = Basis(Vector3.RIGHT, PI)
	else:
		spark_basis = Basis(Quaternion(Vector3.UP, normal))
	emitter.global_transform = Transform3D(spark_basis, hit_position + normal * IMPACT_SURFACE_OFFSET)
	emitter.restart()


func _hide_muzzle_flash() -> void:
	muzzle_flash.visible = false
	muzzle_flash_mesh.visible = false


func _play_recoil() -> void:
	if _recoil_tween != null and _recoil_tween.is_valid():
		_recoil_tween.kill()

	viewmodel_pivot.position = _rest_position
	viewmodel_pivot.rotation = _rest_rotation

	var kick_pos: Vector3 = _rest_position + Vector3(0.0, 0.025, 0.14)
	var kick_rot: Vector3 = _rest_rotation + Vector3(deg_to_rad(13.0), 0.0, deg_to_rad(-2.5))

	_recoil_tween = create_tween()
	_recoil_tween.set_parallel(true)
	_recoil_tween.tween_property(viewmodel_pivot, "position", kick_pos, 0.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_recoil_tween.tween_property(viewmodel_pivot, "rotation", kick_rot, 0.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_recoil_tween.set_parallel(false)
	_recoil_tween.set_parallel(true)
	_recoil_tween.tween_property(viewmodel_pivot, "position", _rest_position, 0.30).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_recoil_tween.tween_property(viewmodel_pivot, "rotation", _rest_rotation, 0.30).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
