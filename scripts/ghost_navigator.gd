class_name GhostNavigator
extends NavigationAgent3D

signal door_banged(door: HingedDoor)

@onready var door_ray: RayCast3D = get_node_or_null("../DoorCheckRay") as RayCast3D

var detour_pos: Vector3 = Vector3.ZERO
var detour_timer: float = 0.0
var is_banging_door: bool = false
var _rattle_cd: float = 0.0
var _bang_door_id: int = 0
var _bang_elapsed: float = 0.0
var _opening_door_id: int = 0
var _leaf_exceptions: Dictionary = {}


func setup_for_body(body: PhysicsBody3D) -> void:
	if door_ray != null and body != null:
		door_ray.add_exception(body)


func tick_timers(delta: float) -> void:
	_rattle_cd = maxf(0.0, _rattle_cd - delta)
	detour_timer = maxf(0.0, detour_timer - delta)


func move_body_to(
	body: CharacterBody3D,
	delta: float,
	goal: Vector3,
	speed: float,
	blocked_by_closed_doors: bool,
	can_open_after_bang: bool,
	bang_open_delay: float
) -> bool:
	is_banging_door = false
	if NavigationServer3D.map_get_iteration_id(get_navigation_map()) == 0:
		return false
	if not body.is_on_floor():
		body.velocity += body.get_gravity() * delta

	var using_detour: bool = detour_timer > 0.0
	var active_goal: Vector3 = detour_pos if using_detour else goal
	target_position = active_goal

	var h_rem: float = Vector2(body.global_position.x - active_goal.x, body.global_position.z - active_goal.z).length()
	if is_navigation_finished() or h_rem <= 0.58:
		if using_detour:
			detour_timer = 0.0
			return false
		stop_horizontal(body, delta)
		return true

	var steer_pt: Vector3 = get_next_path_position()
	var door_step: Dictionary = _sync_doors_and_steer(
		body, delta, steer_pt, active_goal, goal, blocked_by_closed_doors, can_open_after_bang, bang_open_delay, using_detour
	)
	steer_pt = door_step["steer_pt"]
	if bool(door_step["blocked"]):
		face_towards(body, steer_pt, delta * 9.5)
		stop_horizontal(body, delta)
		return bool(door_step["give_up"])

	var dir := Vector3(steer_pt.x - body.global_position.x, 0.0, steer_pt.z - body.global_position.z)
	if dir.length_squared() > 0.001:
		dir = dir.normalized()
		face_towards(body, body.global_position + dir, delta * 9.5)

	body.velocity.x = move_toward(body.velocity.x, dir.x * speed, 24.0 * delta)
	body.velocity.z = move_toward(body.velocity.z, dir.z * speed, 24.0 * delta)
	body.move_and_slide()

	for i in range(body.get_slide_collision_count()):
		var col: Object = body.get_slide_collision(i).get_collider()
		if col is GrabbableProp and not (col as RigidBody3D).freeze:
			(col as RigidBody3D).apply_central_impulse(dir * 1.4)
	return false


func stop_horizontal(body: CharacterBody3D, delta: float) -> void:
	body.velocity.x = move_toward(body.velocity.x, 0.0, 22.0 * delta)
	body.velocity.z = move_toward(body.velocity.z, 0.0, 22.0 * delta)
	body.move_and_slide()


func face_towards(body: Node3D, world_pt: Vector3, blend: float) -> void:
	var flat := Vector3(world_pt.x - body.global_position.x, 0.0, world_pt.z - body.global_position.z)
	if flat.length_squared() > 0.001:
		body.rotation.y = lerp_angle(body.rotation.y, atan2(-flat.x, -flat.z), clampf(blend, 0.0, 1.0))


func resolve_closed_door_memory(body_pos: Vector3, last_known_pos: Vector3, max_range: float, memory_sec: float) -> Dictionary:
	for node in get_tree().get_nodes_in_group("hinged_doors"):
		var door := node as HingedDoor
		if door == null or not door.was_recently_closed(memory_sec):
			continue
		if body_pos.distance_to(door.global_position) > max_range or door.global_position.distance_to(last_known_pos) > 3.8:
			continue
		var door_n := Vector3(door.global_basis.z.x, 0.0, door.global_basis.z.z).normalized()
		var side: float = 1.0 if (body_pos - door.global_position).dot(door_n) >= 0.0 else -1.0
		var beyond := Vector3(door.global_position.x, body_pos.y, door.global_position.z) - door_n * (side * 1.65)
		if (beyond - door.global_position).dot(last_known_pos - door.global_position) < 2.2:
			return {"updated": true, "pos": beyond}
	return {"updated": false, "pos": last_known_pos}


func _sync_doors_and_steer(
	body: CharacterBody3D,
	delta: float,
	steer_pt: Vector3,
	active_goal: Vector3,
	final_goal: Vector3,
	blocked_by_closed_doors: bool,
	can_open_after_bang: bool,
	bang_open_delay: float,
	using_detour: bool
) -> Dictionary:
	var out := {"blocked": false, "give_up": false, "steer_pt": steer_pt}
	for node in body.get_tree().get_nodes_in_group("hinged_doors"):
		if not (node is HingedDoor):
			continue
		var door := node as HingedDoor
		var door_id: int = door.get_instance_id()
		var leaf: RigidBody3D = door.door_leaf
		var door_c := Vector3(door.global_position.x, body.global_position.y, door.global_position.z)
		var rel := Vector3(body.global_position.x - door_c.x, 0.0, body.global_position.z - door_c.z)
		var d_horiz: float = rel.length()
		if d_horiz > 1.9 and _opening_door_id == door_id:
			_opening_door_id = 0

		var sealed_lock: bool = door.is_locked and door.blocks_ghosts_when_locked
		var can_phase: bool = (not blocked_by_closed_doors) and (not sealed_lock)
		var is_open: bool = not door.is_effectively_closed(34.0)
		if leaf != null:
			_set_leaf_exception(body, leaf, can_phase or is_open or _opening_door_id == door_id)
		if d_horiz > 1.85:
			continue

		var door_n := Vector3(door.global_basis.z.x, 0.0, door.global_basis.z.z).normalized()
		var door_x := Vector3(door.global_basis.x.x, 0.0, door.global_basis.x.z).normalized()
		var signed_n: float = rel.dot(door_n)
		var lat_x: float = rel.dot(door_x)
		var steer_n: float = Vector3(steer_pt.x - door_c.x, 0.0, steer_pt.z - door_c.z).dot(door_n)
		if absf(steer_n) <= 0.18:
			steer_n = Vector3(active_goal.x - door_c.x, 0.0, active_goal.z - door_c.z).dot(door_n)
		if absf(steer_n) <= 0.08:
			continue
		var exit_side: float = 1.0 if steer_n > 0.0 else -1.0
		if signed_n * exit_side >= 0.34 or absf(lat_x) > 0.92:
			continue
		if signed_n * exit_side < -0.35:
			var to_steer := Vector3(steer_pt.x - body.global_position.x, 0.0, steer_pt.z - body.global_position.z)
			if to_steer.length_squared() > 0.001 and to_steer.normalized().dot((-rel).normalized()) < 0.25:
				continue

		if can_phase or is_open:
			_bang_door_id = 0
			_bang_elapsed = 0.0
			out["steer_pt"] = (door_c - door_n * (exit_side * 0.38)) if (signed_n * exit_side < -0.2 and absf(lat_x) > 0.16) else (door_c + door_n * (exit_side * 0.62))
			return out
		if d_horiz >= 0.88:
			out["steer_pt"] = door_c - door_n * (exit_side * 0.62)
			return out
		if not door.is_locked and can_open_after_bang:
			if _opening_door_id != door_id:
				is_banging_door = true
				if _bang_door_id != door_id:
					_bang_door_id = door_id
					_bang_elapsed = 0.0
				_bang_elapsed += delta
				if _rattle_cd <= 0.0:
					door.trigger_ghost_bang()
					door_banged.emit(door)
					_rattle_cd = 0.58
				if _bang_elapsed >= bang_open_delay:
					_opening_door_id = door_id
					if leaf != null:
						_set_leaf_exception(body, leaf, true)
					door.try_ghost_open(body.global_position)
					_bang_elapsed = 0.0
			out["blocked"] = true
			out["steer_pt"] = door_c
			return out
		if _rattle_cd <= 0.0:
			door.trigger_ghost_bang()
			door_banged.emit(door)
			_rattle_cd = 1.25
		if not using_detour:
			detour_pos = GhostTacticalSpot.pick_flank_detour(body.get_tree(), get_navigation_map(), body.global_position, door, final_goal)
			detour_timer = 8.0
			out["blocked"] = true
			out["give_up"] = false
		else:
			out["blocked"] = true
			out["give_up"] = true
		return out
	return out


func _set_leaf_exception(body: PhysicsBody3D, leaf: RigidBody3D, enable: bool) -> void:
	var id: int = leaf.get_instance_id()
	if bool(_leaf_exceptions.get(id, false)) == enable:
		return
	if enable:
		body.add_collision_exception_with(leaf)
	else:
		body.remove_collision_exception_with(leaf)
	_leaf_exceptions[id] = enable
