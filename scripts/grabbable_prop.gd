class_name GrabbableProp
extends RigidBody3D

@export var prop_name: String = "Prop"
@export var grabbable: bool = true
@export_range(0.0, 3.0, 0.05, "suffix:m") var hold_distance_override: float = 0.0

var _thrown_expire_msec: int = 0
var _thrown_noise_emitted: bool = false
var _thrown_hit_ghosts: Dictionary = {}


func mark_thrown_by_player(arm_seconds: float = 2.8) -> void:
	_thrown_expire_msec = Time.get_ticks_msec() + int(arm_seconds * 1000.0)
	_thrown_noise_emitted = false
	_thrown_hit_ghosts.clear()
	contact_monitor = true
	max_contacts_reported = maxi(max_contacts_reported, 4)
	if not body_entered.is_connected(_on_thrown_body_entered):
		body_entered.connect(_on_thrown_body_entered)


func is_active_player_throw() -> bool:
	return Time.get_ticks_msec() < _thrown_expire_msec


func register_direct_ghost_hit(ghost: Node) -> void:
	if ghost == null or not is_active_player_throw() or _thrown_noise_emitted or linear_velocity.length() < 2.2:
		return
	var gid: int = ghost.get_instance_id()
	if _thrown_hit_ghosts.has(gid):
		return
	_thrown_hit_ghosts[gid] = true
	_thrown_expire_msec = 0
	if ghost.has_method("on_thrown_prop_impact"):
		ghost.call("on_thrown_prop_impact", global_position, true)


func _on_thrown_body_entered(other: Node) -> void:
	if not is_active_player_throw() or other == null or other is PlayerController:
		return
	if other.is_in_group("ghost_entities"):
		register_direct_ghost_hit(other)
		return
	if _thrown_noise_emitted:
		return
	_thrown_noise_emitted = true
	_thrown_expire_msec = 0
	for ghost in get_tree().get_nodes_in_group("ghost_entities"):
		if is_instance_valid(ghost) and not _thrown_hit_ghosts.has(ghost.get_instance_id()):
			if ghost.has_method("on_thrown_prop_impact"):
				ghost.call("on_thrown_prop_impact", global_position, false)
