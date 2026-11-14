class_name HingedDoor
extends Node3D

signal lock_state_changed(locked: bool)

@export_group("Door Identity & Lock")
@export var door_name: String = "Door"
@export var locked_prompt_override: String = ""
@export var is_locked: bool = false:
	set(value):
		is_locked = value
		if is_node_ready():
			_refresh_lock_state()
## If true, locking this door also prevents phasing ghosts from walking through it.
@export var blocks_ghosts_when_locked: bool = true

@export_group("Swing Limits & Feel")
@export_range(-135.0, 0.0, 1.0, "suffix:deg") var min_angle_degrees: float = 0.0
@export_range(0.0, 135.0, 1.0, "suffix:deg") var max_angle_degrees: float = 100.0
@export_range(0.5, 8.0, 0.25) var mouse_swing_sensitivity: float = 2.4
@export_range(1.0, 14.0, 0.5, "suffix:rad/s") var max_swing_speed: float = 6.5
@export_range(0.5, 8.0, 0.5, "suffix:deg") var latch_angle_degrees: float = 3.0
@export_range(30.0, 120.0, 5.0, "suffix:deg") var switch_open_angle_degrees: float = 90.0
@export_range(1.0, 8.0, 0.25, "suffix:rad/s") var motor_swing_speed: float = 3.2

@export_group("Indicator Colors")
@export var locked_indicator_color: Color = Color(0.95, 0.22, 0.18, 1.0)
@export var unlocked_indicator_color: Color = Color(0.22, 0.88, 0.45, 1.0)

@onready var door_leaf: RigidBody3D = $DoorLeaf
@onready var hinge_joint: HingeJoint3D = $HingeJoint3D
@onready var handle_assembly: Node3D = $DoorLeaf/HandleAssembly
@onready var lock_light_mesh: MeshInstance3D = $DoorLeaf/LockLightMesh

var _hinge_local_pos: Vector3 = Vector3(-0.53, 1.1, 0.0)
var _indicator_mat: StandardMaterial3D = null
var _is_player_dragging: bool = false
var _drag_target_omega: float = 0.0
var _motor_active: bool = false
var _motor_target_deg: float = 0.0
var _rattle_timer: float = 0.0
var _lock_readers: Array[Node] = []
var _was_open_for_memory: bool = false
var _last_closed_msec: int = -99999


func _ready() -> void:
	add_to_group("hinged_doors")
	_hinge_local_pos = door_leaf.position
	door_leaf.can_sleep = false
	if lock_light_mesh and lock_light_mesh.get_active_material(0) is StandardMaterial3D:
		_indicator_mat = (lock_light_mesh.get_active_material(0) as StandardMaterial3D).duplicate()
		lock_light_mesh.material_override = _indicator_mat
	_apply_joint_limits()
	_refresh_lock_state()


func _physics_process(delta: float) -> void:
	if _rattle_timer > 0.0:
		_rattle_timer = maxf(0.0, _rattle_timer - delta)
		if handle_assembly:
			handle_assembly.rotation_degrees.z = sin(_rattle_timer * 55.0) * 12.0 * (_rattle_timer / 0.28)
			if _rattle_timer <= 0.0:
				handle_assembly.rotation_degrees.z = 0.0

	var angle_deg: float = get_current_angle_degrees()
	if absf(angle_deg) >= 14.0:
		_was_open_for_memory = true
	elif _was_open_for_memory and absf(angle_deg) <= 8.0:
		_was_open_for_memory = false
		_last_closed_msec = Time.get_ticks_msec()

	if is_locked and not _motor_active and absf(angle_deg) <= latch_angle_degrees:
		_snap_closed_and_freeze(true)
		return

	if _is_player_dragging:
		var up_axis: Vector3 = global_basis.y.normalized()
		var desired_ang_vel: Vector3 = up_axis * _drag_target_omega
		door_leaf.angular_velocity = door_leaf.angular_velocity.move_toward(desired_ang_vel, 48.0 * delta)
		_drag_target_omega = move_toward(_drag_target_omega, 0.0, 28.0 * delta)
		return

	if _motor_active:
		var diff_deg: float = _motor_target_deg - angle_deg
		if absf(diff_deg) < 0.8:
			_motor_active = false
			door_leaf.angular_velocity = Vector3.ZERO
			if is_equal_approx(_motor_target_deg, 0.0):
				_snap_closed_and_freeze(is_locked)
		else:
			var omega: float = clampf(deg_to_rad(diff_deg) * 4.5, -motor_swing_speed, motor_swing_speed)
			door_leaf.angular_velocity = global_basis.y.normalized() * omega
		return

	# Gentle latch settle near 0 degrees when nearly stopped
	if absf(angle_deg) < latch_angle_degrees and door_leaf.angular_velocity.length() < 0.45:
		var pull_omega: float = deg_to_rad(-angle_deg) * 5.0
		door_leaf.angular_velocity = door_leaf.angular_velocity.move_toward(
			global_basis.y.normalized() * pull_omega,
			15.0 * delta
		)


func get_locked_prompt() -> String:
	return locked_prompt_override if not locked_prompt_override.is_empty() else ("Locked — %s" % door_name)


func register_lock_reader(reader: Node) -> void:
	if reader and not _lock_readers.has(reader):
		_lock_readers.append(reader)


func can_unlock_with_item(item: PickupItem) -> bool:
	if not is_locked or item == null or not is_instance_valid(item):
		return false
	for reader in _lock_readers:
		if is_instance_valid(reader) and reader.call("matches_item", item):
			return true
	return false


func try_unlock_with_item(item: PickupItem) -> bool:
	if not is_locked or item == null or not is_instance_valid(item):
		return false
	for reader in _lock_readers:
		if is_instance_valid(reader) and reader.call("matches_item", item):
			return reader.call("try_process_item", item)
	for reader in _lock_readers:
		if is_instance_valid(reader) and reader.call("try_process_item", item):
			return false
	return false


func get_current_angle_degrees() -> float:
	return rad_to_deg(door_leaf.rotation.y)


func get_hinge_world_position() -> Vector3:
	return to_global(_hinge_local_pos)


func begin_player_drag() -> bool:
	if is_locked:
		try_locked_rattle()
		return false
	_motor_active = false
	_is_player_dragging = true
	_drag_target_omega = 0.0
	door_leaf.freeze = false
	door_leaf.sleeping = false
	return true


func end_player_drag() -> void:
	_is_player_dragging = false
	_drag_target_omega = 0.0


func add_mouse_swing_input(projected_pixels: float) -> void:
	if not _is_player_dragging:
		return
	var impulse: float = projected_pixels * mouse_swing_sensitivity * 0.08
	_drag_target_omega = clampf(_drag_target_omega + impulse, -max_swing_speed, max_swing_speed)


func add_walk_pull_omega(omega_rad: float) -> void:
	if not _is_player_dragging:
		return
	_drag_target_omega = clampf(_drag_target_omega + omega_rad, -max_swing_speed, max_swing_speed)


func try_locked_rattle() -> void:
	_rattle_timer = 0.28


func set_locked(locked: bool) -> void:
	is_locked = locked


func toggle_locked() -> void:
	set_locked(not is_locked)


func trigger_switch_swing(force_unlock: bool = false) -> void:
	if force_unlock and is_locked:
		set_locked(false)
	if is_locked:
		try_locked_rattle()
		return
	_is_player_dragging = false
	door_leaf.freeze = false
	door_leaf.sleeping = false
	var is_presently_closed: bool = absf(get_current_angle_degrees()) < 15.0
	_motor_target_deg = clampf(switch_open_angle_degrees, min_angle_degrees, max_angle_degrees) if is_presently_closed else 0.0
	_motor_active = true


func is_effectively_closed(threshold_deg: float = 28.0) -> bool:
	return absf(get_current_angle_degrees()) < threshold_deg


func was_recently_closed(within_sec: float = 4.5) -> bool:
	return is_effectively_closed(18.0) and (Time.get_ticks_msec() - _last_closed_msec) <= int(within_sec * 1000.0)


func trigger_ghost_bang() -> void:
	_rattle_timer = 0.34
	if not is_locked and not _is_player_dragging and not _motor_active and is_effectively_closed(16.0):
		door_leaf.freeze = false
		door_leaf.sleeping = false
		var sign_dir: float = 1.0 if max_angle_degrees >= 45.0 else -1.0
		door_leaf.angular_velocity = global_basis.y.normalized() * (sign_dir * 0.32)


func try_ghost_open(opener_world_pos: Vector3 = global_position) -> bool:
	if is_locked:
		try_locked_rattle()
		return false
	var target_deg: float
	if min_angle_degrees <= -45.0 and max_angle_degrees >= 45.0:
		var local_z: float = to_local(opener_world_pos).z
		target_deg = clampf(-switch_open_angle_degrees if local_z < 0.0 else switch_open_angle_degrees, min_angle_degrees, max_angle_degrees)
	elif max_angle_degrees >= 45.0:
		target_deg = clampf(switch_open_angle_degrees, min_angle_degrees, max_angle_degrees)
	else:
		target_deg = clampf(-switch_open_angle_degrees, min_angle_degrees, max_angle_degrees)
	if not _is_player_dragging and absf(get_current_angle_degrees()) < 72.0:
		door_leaf.freeze = false
		door_leaf.sleeping = false
		_motor_target_deg = target_deg
		_motor_active = true
	return true


func _apply_joint_limits() -> void:
	hinge_joint.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, deg_to_rad(-max_angle_degrees))
	hinge_joint.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, deg_to_rad(-min_angle_degrees))
	hinge_joint.set_flag(HingeJoint3D.FLAG_USE_LIMIT, true)


func _snap_closed_and_freeze(should_freeze: bool) -> void:
	door_leaf.angular_velocity = Vector3.ZERO
	door_leaf.linear_velocity = Vector3.ZERO
	door_leaf.position = _hinge_local_pos
	door_leaf.rotation = Vector3.ZERO
	door_leaf.freeze = should_freeze


func _refresh_lock_state() -> void:
	if not is_locked:
		door_leaf.freeze = false
		door_leaf.sleeping = false
	elif absf(get_current_angle_degrees()) <= latch_angle_degrees:
		_snap_closed_and_freeze(true)

	if _indicator_mat:
		var col: Color = locked_indicator_color if is_locked else unlocked_indicator_color
		_indicator_mat.albedo_color = col
		_indicator_mat.emission_enabled = true
		_indicator_mat.emission = col
		_indicator_mat.emission_energy_multiplier = 2.0

	lock_state_changed.emit(is_locked)
