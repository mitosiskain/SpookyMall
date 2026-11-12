class_name GhostNavigator
extends NavigationAgent3D

@onready var door_ray: RayCast3D = get_node_or_null("../DoorCheckRay") as RayCast3D

var detour_pos: Vector3 = Vector3.ZERO
var detour_timer: float = 0.0
var _rattle_cd: float = 0.0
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
	can_open_doors: bool,
	allow_flank_detour: bool
) -> bool:
	if NavigationServer3D.map_get_iteration_id(get_navigation_map()) == 0:
		return false
	if not body.is_on_floor():
		body.velocity += body.get_gravity() * delta

	var using_detour: bool = allow_flank_detour and detour_timer > 0.0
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
	var door_step: Dictionary = _sync_doors_and_steer(body, steer_pt, active_goal, goal, can_open_doors, allow_flank_detour, using_detour)
	steer_pt = door_step["steer_pt"]
	if bool(door_step["blocked"]):
		face_towards(body, steer_pt, delta * 9.0)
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


func _sync_doors_and_steer(
	body: CharacterBody3D,
	steer_pt: Vector3,
	active_goal: Vector3,
	final_goal: Vector3,
	can_open_doors: bool,
	allow_flank: bool,
	using_detour: bool
) -> Dictionary:
	var out := {"blocked": false, "give_up": false, "steer_pt": steer_pt}
	for node in body.get_tree().get_nodes_in_group("hinged_doors"):
		if not (node is HingedDoor):
			continue
		var door := node as HingedDoor
		var leaf: RigidBody3D = door.door_leaf
		if leaf != null:
			var passable: bool = (not door.is_locked and can_open_doors) or not door.is_effectively_closed(36.0)
			_set_leaf_exception(body, leaf, passable)

		var door_c := Vector3(door.global_position.x, body.global_position.y, door.global_position.z)
		var rel := Vector3(body.global_position.x - door_c.x, 0.0, body.global_position.z - door_c.z)
		var d_horiz: float = rel.length()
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

		if not door.is_locked and can_open_doors:
			door.try_ghost_open(door_c - door_n * (exit_side * 0.6))
			if door.is_effectively_closed(30.0) and d_horiz < 1.25:
				out["blocked"] = true
				out["steer_pt"] = door_c
				return out
			out["steer_pt"] = (door_c - door_n * (exit_side * 0.38)) if (signed_n * exit_side < -0.2 and absf(lat_x) > 0.16) else (door_c + door_n * (exit_side * 0.62))
			return out
		elif not door.is_effectively_closed(36.0):
			out["steer_pt"] = (door_c - door_n * (exit_side * 0.38)) if (signed_n * exit_side < -0.2 and absf(lat_x) > 0.16) else (door_c + door_n * (exit_side * 0.62))
			return out
		elif d_horiz < 1.35:
			if _rattle_cd <= 0.0:
				door.try_locked_rattle()
				_rattle_cd = 1.35
			if allow_flank and not using_detour:
				detour_pos = GhostTacticalSpot.pick_flank_detour(body.get_tree(), door.global_position, final_goal)
				detour_timer = 4.0
				out["blocked"] = true
				out["give_up"] = false
			else:
				out["blocked"] = true
				out["give_up"] = true
			return out
	return out


func _set_leaf_exception(body: PhysicsBody3D, leaf: RigidBody3D, enable: bool) -> void:
	var id: int = leaf.get_instance_id()
	var prev: bool = bool(_leaf_exceptions.get(id, false))
	if prev == enable:
		return
	if enable:
		body.add_collision_exception_with(leaf)
	else:
		body.remove_collision_exception_with(leaf)
	_leaf_exceptions[id] = enable
