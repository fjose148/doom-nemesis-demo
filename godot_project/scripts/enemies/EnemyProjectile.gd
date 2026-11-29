class_name EnemyProjectile
extends Area3D
## Proyectil lineal del enemigo "shooter". Daña al grupo "player" y se destruye al chocar.

const PROJECTILE_COLLISION_LAYER: int = 8
const PROJECTILE_COLLISION_MASK: int = 3

@export var speed: float = 20.0
@export var damage: int = 10
@export var lifetime: float = 4.0

var _direction: Vector3 = Vector3.FORWARD
var _age: float = 0.0
var _has_hit: bool = false


func _ready() -> void:
	collision_layer = PROJECTILE_COLLISION_LAYER
	collision_mask = PROJECTILE_COLLISION_MASK
	monitorable = false
	body_entered.connect(_on_body_entered)


func launch(direction: Vector3, new_speed: float = -1.0, new_damage: int = -1) -> void:
	if direction.length_squared() > 0.0001:
		_direction = direction.normalized()
	if new_speed > 0.0:
		speed = new_speed
	if new_damage > 0:
		damage = new_damage


func _physics_process(delta: float) -> void:
	if _has_hit:
		return
	_age += delta
	if _age >= lifetime:
		queue_free()
		return

	var from: Vector3 = global_position
	var to: Vector3 = from + _direction * speed * delta
	# Barrido con rayo para no atravesar muros finos a alta velocidad.
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to, PROJECTILE_COLLISION_MASK)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		global_position = hit.get("position", to)
		_impact(hit.get("collider") as Node)
		return
	global_position = to


func _on_body_entered(body: Node3D) -> void:
	_impact(body)


func _impact(body: Node) -> void:
	if _has_hit:
		return
	_has_hit = true
	if body != null and body.is_in_group("player"):
		if body.has_method("take_damage_from"):
			body.call("take_damage_from", damage, global_position)
		elif body.has_method("take_damage"):
			body.call("take_damage", damage)
	queue_free()
