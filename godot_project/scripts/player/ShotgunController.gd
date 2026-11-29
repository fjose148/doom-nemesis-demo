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

var _cooldown_timer: float = 0.0
var _recoil_tween: Tween = null
var _flash_tween: Tween = null
var _rest_position: Vector3 = Vector3.ZERO
var _rest_rotation: Vector3 = Vector3.ZERO


func _ready() -> void:
	_rest_position = viewmodel_pivot.position
	_rest_rotation = viewmodel_pivot.rotation
	muzzle_flash.visible = false
	muzzle_flash.shadow_enabled = false
	muzzle_flash.light_energy = 0.0
	muzzle_flash_mesh.visible = false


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

		var collider_obj: Object = hit_result.get("collider", null)
		if collider_obj is Node:
			var collider_node: Node = collider_obj as Node
			if collider_node.is_in_group("damageable") and collider_node.has_method("take_damage"):
				collider_node.call("take_damage", pellet_damage)
				any_hit = true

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

	_flash_tween = create_tween()
	_flash_tween.set_parallel(true)
	_flash_tween.tween_property(muzzle_flash, "light_energy", 0.0, 0.08)
	_flash_tween.tween_property(muzzle_flash_mesh, "scale", Vector3.ONE * 0.25, 0.06)
	_flash_tween.set_parallel(false)
	_flash_tween.tween_callback(_hide_muzzle_flash)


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
