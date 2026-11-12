class_name PickupItem
extends GrabbableProp

signal consumed(item: PickupItem)

@export_group("Inventory & Key")
@export var stowable: bool = true
## Leave empty for normal items; set an ID (e.g. "security_card") to unlock matching KeyLockReaders.
@export var key_id: String = ""
@export var slot_accent_color: Color = Color(0.68, 0.78, 0.92, 1.0)
@export var force_ccd_in_world: bool = true

@export_group("First-Person Hand Pose")
@export var hand_offset: Vector3 = Vector3.ZERO
@export var hand_rotation_degrees: Vector3 = Vector3.ZERO

var is_stowed: bool = false

var _saved_collision_layer: int = 1
var _saved_collision_mask: int = 1
var _saved_can_sleep: bool = true
var _saved_ccd: bool = true


func _ready() -> void:
	if force_ccd_in_world:
		continuous_cd = true
	_saved_collision_layer = collision_layer
	_saved_collision_mask = collision_mask
	_saved_can_sleep = can_sleep
	_saved_ccd = continuous_cd


func enter_stowed_state() -> void:
	if not is_stowed:
		_saved_collision_layer = collision_layer
		_saved_collision_mask = collision_mask
		_saved_can_sleep = can_sleep
		_saved_ccd = continuous_cd
	is_stowed = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	freeze = true
	collision_layer = 0
	collision_mask = 0


func exit_stowed_state(world_transform: Transform3D) -> void:
	is_stowed = false
	set_holstered_visuals(false)
	visible = true
	global_transform = world_transform
	collision_layer = _saved_collision_layer
	collision_mask = _saved_collision_mask
	can_sleep = _saved_can_sleep
	continuous_cd = true if force_ccd_in_world else _saved_ccd
	freeze = false
	sleeping = false


func consume_key() -> void:
	consumed.emit(self)
	queue_free()


func use_equipped(_inventory: Node) -> bool:
	return false


func handle_equipped_input(_event: InputEvent, _inventory: Node) -> bool:
	return false


func reload_equipped(_inventory: Node) -> bool:
	return false


func on_equipped(_inventory: Node) -> void:
	pass


func on_unequipped() -> void:
	pass


func get_active_hand_offset() -> Vector3:
	return hand_offset


func get_active_hand_rotation_degrees() -> Vector3:
	return hand_rotation_degrees


func keep_stowed_node_active() -> bool:
	return false


func set_holstered_visuals(_holstered: bool) -> void:
	pass


func get_equipped_action_hint() -> String:
	return ""
