class_name GrabbableProp
extends RigidBody3D

@export var prop_name: String = "Prop"
@export var grabbable: bool = true
@export var allow_ghost_fling: bool = true
@export_range(0.0, 3.0, 0.05, "suffix:m") var hold_distance_override: float = 0.0

@onready var impact_audio: AudioStreamPlayer3D = get_node_or_null("ImpactClatterAudio") as AudioStreamPlayer3D

var _thrown_expire_msec: int = 0
var _thrown_noise_emitted: bool = false
var _thrown_hit_ghosts: Dictionary = {}
var _quiet_until_msec: int = 0


func _ready() -> void:
	add_to_group("grabbable_props")
	_quiet_until_msec = Time.get_ticks_msec() + 500
	contact_monitor = true
	max_contacts_reported = maxi(max_contacts_reported, 4)
	if not body_entered.is_connected(_on_thrown_body_entered):
		body_entered.connect(_on_thrown_body_entered)


func can_be_flung_by_ghost() -> bool:
	return allow_ghost_fling and grabbable and not (self is PickupItem) and not freeze and can_sleep and is_visible_in_tree()


func fling_by_ghost(impulse_vel: Vector3, spin_vel: Vector3) -> void:
	_thrown_expire_msec = 0
	sleeping = false
	linear_velocity = impulse_vel
	angular_velocity = spin_vel
	if impact_audio != null:
		impact_audio.pitch_scale = randf_range(0.54, 0.68)
		impact_audio.volume_db = -2.5
		impact_audio.play()
		_quiet_until_msec = Time.get_ticks_msec() + 90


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
	var spd: float = linear_velocity.length()
	var now_ms: int = Time.get_ticks_msec()
	if impact_audio != null and now_ms >= _quiet_until_msec and spd >= 1.35:
		_quiet_until_msec = now_ms + 135
		impact_audio.pitch_scale = randf_range(0.40, 0.56)
		impact_audio.volume_db = lerpf(-8.5, 1.5, clampf((spd - 1.35) / 6.5, 0.0, 1.0))
		impact_audio.play()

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
