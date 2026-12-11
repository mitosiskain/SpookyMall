class_name PhysicsGrabber
extends Node3D

signal request_stow_held_item(item: PickupItem)

@export_group("Controls & Reach")
@export var hold_to_grab_mode: bool = false
@export var allow_any_rigidbody: bool = true
@export_range(1.0, 5.0, 0.1, "suffix:m") var max_grab_reach: float = 2.8
@export_range(0.8, 3.0, 0.05, "suffix:m") var default_hold_distance: float = 1.55
@export_range(1.5, 6.0, 0.1, "suffix:m") var break_distance: float = 3.4
@export_range(0.0, 1.0, 0.05) var door_drag_camera_scale: float = 0.12

@export_group("Weight & Spring Feel")
## 1.0 = full mass-based lag, sag, and throw scaling; 0.0 = snappy uniform hold.
@export_range(0.0, 1.0, 0.05) var weight_influence: float = 1.0
@export_range(1.0, 100.0, 0.5, "suffix:kg") var max_lift_mass: float = 25.0
@export_range(4.0, 40.0, 0.5) var follow_stiffness: float = 20.0
@export_range(50.0, 2000.0, 10.0, "suffix:N") var max_carry_force: float = 480.0
@export_range(2.0, 30.0, 0.5, "suffix:m/s") var max_carry_speed: float = 14.0
@export_range(0.0, 0.06, 0.002, "suffix:m/kg") var gravity_sag_per_kg: float = 0.016
@export_range(0.0, 0.6, 0.02, "suffix:m") var max_gravity_sag: float = 0.3
@export_range(2.0, 30.0, 0.5) var angular_stiffness: float = 14.0

@export_group("Throw")
@export_range(2.0, 25.0, 0.5, "suffix:m/s") var throw_base_speed: float = 11.5
@export_range(0.0, 4.0, 0.1, "suffix:m/s") var throw_upward_boost: float = 1.1

@export_group("Scene References")
@export var player_body: PlayerController
@export var reticle: InteractionReticle

var can_stow_items: bool = true
var equipped_hotbar_item: PickupItem = null

@onready var grab_ray: RayCast3D = $GrabRay
@onready var hold_anchor: Marker3D = $HoldAnchor

var _held_body: RigidBody3D = null
var _grab_relative_basis: Basis = Basis.IDENTITY
var _prev_can_sleep: bool = true
var _prev_ccd: bool = false
var _active_door: HingedDoor = null
var _door_grab_local_point: Vector3 = Vector3.ZERO

func _ready() -> void:
	grab_ray.target_position = Vector3(0.0, 0.0, -max_grab_reach)
	hold_anchor.position = Vector3(0.0, -0.08, -default_hold_distance)
	if player_body:
		grab_ray.add_exception(player_body)

func _unhandled_input(event: InputEvent) -> void:
	if DisplayServer.get_name() != "headless" and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return

	if _active_door != null:
		if event is InputEventMouseMotion:
			_route_mouse_to_door(event as InputEventMouseMotion)
		elif event.is_action_released("grab_prop"):
			_release_active_door()
		return

	if _held_body != null:
		if (hold_to_grab_mode and event.is_action_released("grab_prop")) or (not hold_to_grab_mode and event.is_action_pressed("grab_prop")):
			if not hold_to_grab_mode and _held_body is PickupItem and _try_interact_while_holding_pickup():
				return
			release_held_prop()
		elif event.is_action_pressed("throw_prop"):
			throw_held_prop()
		return

	if event.is_action_pressed("grab_prop"):
		_handle_empty_hands_lmb()

func _physics_process(delta: float) -> void:
	grab_ray.target_position.z = -max_grab_reach

	if _active_door != null:
		if not is_instance_valid(_active_door) or _active_door.is_locked or not Input.is_action_pressed("grab_prop"):
			_release_active_door()
			return
		var grab_world: Vector3 = _active_door.door_leaf.to_global(_door_grab_local_point)
		if global_position.distance_to(grab_world) > break_distance:
			_release_active_door()
			return
		if player_body and player_body.velocity.length_squared() > 0.02:
			var tangent: Vector3 = _compute_door_tangent(_active_door, grab_world)
			_active_door.add_walk_pull_omega(player_body.velocity.dot(tangent) * 21.0 * delta)
		_set_reticle(InteractionReticle.ReticleState.HOLDING, "[Move Mouse] Swing %s" % _active_door.door_name)
		return

	if _held_body != null:
		if not is_instance_valid(_held_body):
			_held_body = null
			_set_reticle(InteractionReticle.ReticleState.IDLE, "")
			return
		_drive_held_body(delta)
		if _held_body != null:
			var drop_hint: String = "Release LMB" if hold_to_grab_mode else "[LMB] Drop"
			var prompt: String = "%s   [G] Throw" % drop_hint
			if _held_body is PickupItem and (_held_body as PickupItem).stowable:
				prompt += "   [E] Stow" if can_stow_items else "   (Hotbar Full)"
			_set_reticle(InteractionReticle.ReticleState.HOLDING, prompt)
		return

	_update_empty_hands_hover()


func get_held_body() -> RigidBody3D: return _held_body
func get_active_door() -> HingedDoor: return _active_door

func get_hovered_collider() -> Object:
	grab_ray.force_raycast_update()
	return grab_ray.get_collider() if grab_ray.is_colliding() else null

func _is_direct_interactable(col: Object) -> bool:
	if col == null or not col.has_method("interact") or not col.has_method("get_prompt_text"):
		return false
	return bool(col.call("can_interact")) if col.has_method("can_interact") else true

func _handle_empty_hands_lmb() -> void:
	var col: Object = get_hovered_collider()
	if col == null:
		return
	if col is WallSwitch:
		(col as WallSwitch).interact()
	elif _is_direct_interactable(col):
		col.call("interact")
	elif col is Node and (col as Node).get_parent() is HingedDoor:
		var door := (col as Node).get_parent() as HingedDoor
		if door.is_locked and equipped_hotbar_item != null and door.try_unlock_with_item(equipped_hotbar_item):
			return
		_start_door_drag(door)
	else:
		_try_grab_prop(col)

func _try_interact_while_holding_pickup() -> bool:
	var col: Object = get_hovered_collider()
	if col is WallSwitch:
		(col as WallSwitch).interact()
		return true
	if _is_direct_interactable(col):
		col.call("interact")
		return true
	if col is Node and (col as Node).get_parent() is HingedDoor:
		var door := (col as Node).get_parent() as HingedDoor
		var held_pickup := _held_body as PickupItem
		var unlocked_now: bool = door.is_locked and door.try_unlock_with_item(held_pickup)
		if is_instance_valid(held_pickup) and held_pickup.stowable and can_stow_items:
			request_stow_held_item.emit(held_pickup)
		if not unlocked_now:
			_start_door_drag(door)
		return true
	return false

func _start_door_drag(door: HingedDoor) -> void:
	if door.begin_player_drag():
		_active_door = door
		_door_grab_local_point = door.door_leaf.to_local(grab_ray.get_collision_point())
		if player_body:
			player_body.look_sensitivity_scale = door_drag_camera_scale

func _update_empty_hands_hover() -> void:
	if not grab_ray.is_colliding():
		_set_reticle(InteractionReticle.ReticleState.IDLE, "")
		return
	var col: Object = grab_ray.get_collider()
	if col is WallSwitch:
		_set_reticle(InteractionReticle.ReticleState.HOVER_GRABBABLE, (col as WallSwitch).get_prompt_text())
	elif _is_direct_interactable(col):
		_set_reticle(InteractionReticle.ReticleState.HOVER_GRABBABLE, String(col.call("get_prompt_text")))
	elif col is PhotoPrinter:
		_set_reticle(InteractionReticle.ReticleState.HOVER_GRABBABLE, (col as PhotoPrinter).get_prompt_text())
	elif col is Node and (col as Node).get_parent() is HingedDoor:
		var door := (col as Node).get_parent() as HingedDoor
		if door.is_locked:
			if equipped_hotbar_item != null and door.can_unlock_with_item(equipped_hotbar_item):
				_set_reticle(InteractionReticle.ReticleState.HOVER_GRABBABLE, "[LMB] Unlock %s" % door.door_name)
			else:
				_set_reticle(InteractionReticle.ReticleState.BLOCKED, door.get_locked_prompt())
		else:
			_set_reticle(InteractionReticle.ReticleState.HOVER_GRABBABLE, "[Hold LMB] %s" % door.door_name)
	else:
		var candidate: RigidBody3D = _as_grabbable_rigidbody(col)
		if candidate == null:
			_set_reticle(InteractionReticle.ReticleState.IDLE, "")
		elif candidate.mass > max_lift_mass:
			_set_reticle(InteractionReticle.ReticleState.BLOCKED, "Too Heavy (%.0f kg)" % candidate.mass)
		elif candidate is PickupItem and (candidate as PickupItem).stowable:
			var stow_prefix: String = "[E] Stow %s" % (candidate as PickupItem).prop_name if can_stow_items else "[Hotbar Full]"
			_set_reticle(InteractionReticle.ReticleState.HOVER_GRABBABLE, "%s   [LMB] Grab" % stow_prefix)
		else:
			var label: String = (candidate as GrabbableProp).prop_name if candidate is GrabbableProp else candidate.name
			_set_reticle(InteractionReticle.ReticleState.HOVER_GRABBABLE, "[LMB] Grab %s" % label)

func _route_mouse_to_door(motion: InputEventMouseMotion) -> void:
	var grab_world: Vector3 = _active_door.door_leaf.to_global(_door_grab_local_point)
	var tangent: Vector3 = _compute_door_tangent(_active_door, grab_world)
	var mouse_push: Vector3 = global_basis.x * motion.relative.x + (-global_basis.z) * (-motion.relative.y)
	_active_door.add_mouse_swing_input(mouse_push.dot(tangent))

func _compute_door_tangent(door: HingedDoor, grab_world: Vector3) -> Vector3:
	var up_axis: Vector3 = door.global_basis.y.normalized()
	var arm: Vector3 = grab_world - door.get_hinge_world_position()
	arm -= up_axis * arm.dot(up_axis)
	return up_axis.cross(arm if arm.length_squared() >= 0.01 else door.door_leaf.global_basis.x).normalized()

func _release_active_door() -> void:
	if _active_door and is_instance_valid(_active_door):
		_active_door.end_player_drag()
	_active_door = null
	if player_body:
		player_body.look_sensitivity_scale = 1.0


func _try_grab_prop(col: Object) -> void:
	var body: RigidBody3D = _as_grabbable_rigidbody(col)
	if body == null or body.mass > max_lift_mass:
		return
	_held_body = body
	_prev_can_sleep = body.can_sleep
	_prev_ccd = body.continuous_cd
	body.sleeping = false
	body.can_sleep = false
	body.continuous_cd = true
	var hold_dist: float = (body as GrabbableProp).hold_distance_override if (body is GrabbableProp and (body as GrabbableProp).hold_distance_override > 0.0) else default_hold_distance
	hold_anchor.position = Vector3(0.0, -0.08, -hold_dist)
	var ref_basis: Basis = player_body.global_basis if player_body else global_basis
	_grab_relative_basis = (ref_basis.orthonormalized().inverse() * body.global_basis.orthonormalized()).orthonormalized()
	grab_ray.add_exception(body)
	if player_body:
		body.add_collision_exception_with(player_body)
		player_body.add_collision_exception_with(body)

func release_held_prop() -> void:
	if _held_body == null:
		return
	var body: RigidBody3D = _held_body
	_held_body = null
	if is_instance_valid(body):
		grab_ray.remove_exception(body)
		body.can_sleep = _prev_can_sleep
		body.continuous_cd = _prev_ccd
		if player_body:
			body.remove_collision_exception_with(player_body)
			player_body.remove_collision_exception_with(body)

func throw_held_prop() -> void:
	if _held_body == null:
		return
	var body: RigidBody3D = _held_body
	var eff_mass: float = lerpf(1.0, maxf(body.mass, 0.25), weight_influence)
	release_held_prop()
	if is_instance_valid(body):
		if body is GrabbableProp:
			(body as GrabbableProp).mark_thrown_by_player()
		var throw_speed: float = throw_base_speed / pow(eff_mass, 0.4)
		var p_vel: Vector3 = (player_body.velocity * 0.45) if player_body else Vector3.ZERO
		body.linear_velocity = -global_basis.z.normalized() * throw_speed + Vector3(0.0, throw_upward_boost, 0.0) + p_vel

func _drive_held_body(delta: float) -> void:
	var eff_mass: float = lerpf(1.0, maxf(_held_body.mass, 0.25), weight_influence)
	var sag_y: float = clampf((eff_mass - 1.5) * gravity_sag_per_kg * weight_influence, 0.0, max_gravity_sag)
	var offset: Vector3 = (hold_anchor.global_position - Vector3(0.0, sag_y, 0.0)) - _held_body.global_position
	if offset.length() > break_distance:
		release_held_prop()
		return
	var base_vel: Vector3 = (player_body.velocity * 0.65) if player_body else Vector3.ZERO
	var desired_vel: Vector3 = (offset * (follow_stiffness / pow(eff_mass, 0.45)) + base_vel).limit_length(max_carry_speed)
	var max_arm_accel: float = max_carry_force / eff_mass
	var grav_comp: Vector3 = (-_held_body.get_gravity() * delta).limit_length(max_arm_accel * delta)
	_held_body.linear_velocity = (_held_body.linear_velocity + grav_comp).move_toward(desired_vel + grav_comp, max_arm_accel * delta)

	var ref_basis: Basis = player_body.global_basis if player_body else global_basis
	var target_basis: Basis = (ref_basis.orthonormalized() * _grab_relative_basis).orthonormalized()
	var q: Quaternion = (target_basis * _held_body.global_basis.orthonormalized().inverse()).orthonormalized().get_rotation_quaternion()
	if q.w < 0.0:
		q = -q
	var desired_ang_vel := Vector3.ZERO
	if q.get_angle() > 0.005 and q.get_axis().is_normalized():
		desired_ang_vel = (q.get_axis() * q.get_angle() * (angular_stiffness / pow(eff_mass, 0.35))).limit_length(12.0)
	_held_body.angular_velocity = _held_body.angular_velocity.move_toward(desired_ang_vel, 45.0 * delta)


func _as_grabbable_rigidbody(col: Object) -> RigidBody3D:
	if col is GrabbableProp:
		return (col as GrabbableProp) if ((col as GrabbableProp).grabbable and not (col as GrabbableProp).freeze) else null
	if allow_any_rigidbody and col is RigidBody3D and not (col as RigidBody3D).freeze:
		return col as RigidBody3D
	return null

func _set_reticle(state: InteractionReticle.ReticleState, prompt: String) -> void:
	if reticle:
		reticle.set_reticle_state(state, prompt)
