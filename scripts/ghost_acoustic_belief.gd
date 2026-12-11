class_name GhostAcousticBelief
extends RefCounted

var has_belief: bool = false
var believed_pos: Vector3 = Vector3.ZERO
var believed_vel_dir: Vector3 = Vector3.FORWARD
var believed_speed: float = 0.0
var believed_look_dir: Vector3 = Vector3.FORWARD
var belief_age: float = 999.0
var uncertainty_radius: float = 0.0
var direct_sight: bool = false
var last_stimulus_kind: String = "none"

var _prev_flashlights: Dictionary = {}
var _flashlights_primed: bool = false
var _door_sound_cd: Dictionary = {}


static func count_wall_occlusions(space: PhysicsDirectSpaceState3D, from_pt: Vector3, to_pt: Vector3, exclude: Array[RID]) -> int:
	if space == null or from_pt.distance_to(to_pt) <= 0.35:
		return 0
	var walls: int = 0
	var cur: Vector3 = from_pt
	var dir: Vector3 = (to_pt - from_pt).normalized()
	for _i in range(4):
		if cur.distance_to(to_pt) <= 0.42:
			break
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(cur, to_pt, 1, exclude))
		if hit.is_empty():
			break
		walls += 1
		cur = Vector3(hit["position"]) + dir * 0.48
	return walls


static func compute_acoustic_hearing(
	space: PhysicsDirectSpaceState3D, nav_map: RID, ears_pos: Vector3, source_pos: Vector3, base_radius: float, exclude: Array[RID]
) -> Dictionary:
	var euclid_d: float = Vector2(source_pos.x - ears_pos.x, source_pos.z - ears_pos.z).length()
	if base_radius <= 0.05 or euclid_d > base_radius * 1.05:
		return {"heard": false}
	var ears_eye: Vector3 = ears_pos + Vector3(0.0, 1.38, 0.0)
	var src_mid: Vector3 = source_pos + Vector3(0.0, 1.05, 0.0)
	if euclid_d <= base_radius and GhostTacticalSpot.has_clear_los(space, ears_eye, src_mid, exclude):
		return {"heard": true, "pos": source_pos, "scatter": 0.18, "strength": clampf(1.0 - euclid_d / base_radius, 0.08, 1.0)}

	var walls: int = count_wall_occlusions(space, ears_eye, src_mid, exclude)
	var path: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, ears_pos, source_pos, true) if nav_map.is_valid() else PackedVector3Array()
	var path_len: float = INF
	if path.size() >= 2 and path[path.size() - 1].distance_to(source_pos) <= 2.2:
		path_len = 0.0
		for i in range(1, path.size()):
			path_len += path[i - 1].distance_to(path[i])

	var scatter: float = 0.0
	var strength: float = 0.0
	var anchor: Vector3 = source_pos
	if path_len <= base_radius * 0.94 and path_len <= maxf(euclid_d * 1.58, euclid_d + 6.0):
		scatter = clampf(0.42 + (path_len - euclid_d) * 0.12, 0.42, 1.35)
		strength = clampf(0.92 - path_len / (base_radius * 0.98), 0.08, 0.92)
		if path.size() >= 3:
			anchor = source_pos.lerp(path[path.size() - 2], 0.18)
	elif walls <= 1 and euclid_d <= base_radius * 0.68:
		scatter = clampf(1.15 + euclid_d * 0.07, 1.15, 2.35)
		strength = clampf(0.66 - euclid_d / (base_radius * 0.72), 0.05, 0.66)
	elif walls == 2 and euclid_d <= base_radius * 0.42:
		scatter = clampf(1.95 + euclid_d * 0.09, 1.95, 3.30)
		strength = clampf(0.38 - euclid_d / (base_radius * 0.45), 0.04, 0.38)
	else:
		return {"heard": false}

	var noisy: Vector3 = anchor + Vector3(randf_range(-scatter, scatter), 0.0, randf_range(-scatter, scatter))
	if nav_map.is_valid():
		noisy = NavigationServer3D.map_get_closest_point(nav_map, noisy)
	return {"heard": true, "pos": noisy, "scatter": scatter, "strength": strength}


func step_perception(
	delta: float, tree: SceneTree, space: PhysicsDirectSpaceState3D, nav_map: RID,
	ghost_pos: Vector3, ghost_fwd: Vector3, ghost_rid: RID, env: Environment, lights: Array[Light3D],
	lit_thresh: float, vision_r: float, dark_vision_r: float, vision_fov_deg: float,
	walk_hear_r: float, sprint_hear_r: float, door_hear_r: float, click_hear_r: float, memory_sec: float
) -> void:
	for k in _door_sound_cd.keys():
		var left: float = float(_door_sound_cd[k]) - delta
		if left <= 0.0:
			_door_sound_cd.erase(k)
		else:
			_door_sound_cd[k] = left
	direct_sight = false
	if has_belief:
		belief_age += delta
		if belief_age >= memory_sec:
			has_belief = false
			believed_speed = 0.0
	if tree == null or space == null:
		return

	var cos_half_fov: float = cos(deg_to_rad(clampf(vision_fov_deg * 0.5, 35.0, 180.0)))
	var ghost_eye: Vector3 = ghost_pos + Vector3(0.0, 1.44, 0.0)
	var best_strength: float = -1.0
	var best_pos: Vector3 = Vector3.ZERO
	var best_look: Vector3 = believed_look_dir
	var best_scatter: float = 0.0
	var best_kind: String = ""

	for p: PlayerController in GhostStealthSense.get_active_players(tree):
		var excl: Array[RID] = [ghost_rid, p.get_rid()]
		var d: float = Vector2(p.global_position.x - ghost_pos.x, p.global_position.z - ghost_pos.z).length()
		var to_p := Vector3(p.global_position.x - ghost_pos.x, 0.0, p.global_position.z - ghost_pos.z)
		var in_fov: bool = d <= 2.6 or (to_p.length_squared() > 0.001 and ghost_fwd.dot(to_p.normalized()) >= cos_half_fov)
		if d <= vision_r and in_fov and GhostTacticalSpot.has_clear_los(space, ghost_eye, p.get_eye_global_position(), excl):
			var vis: bool = d <= dark_vision_r or GhostStealthSense.player_carries_active_light(p) or GhostStealthSense.sample_illumination(env, lights, space, p.global_position + Vector3(0.0, 1.1, 0.0), excl) >= lit_thresh * 0.60
			if vis:
				ingest_direct_sight(p, nav_map)
				_sync_flashlight_clicks(tree, space, nav_map, ghost_pos, [ghost_rid], 0.0)
				return
		var beam: Dictionary = _sense_visible_flashlight_pool(p, space, nav_map, ghost_eye, ghost_fwd, cos_half_fov, vision_r, excl)
		if bool(beam["seen"]) and float(beam["strength"]) > best_strength:
			best_strength = float(beam["strength"]); best_pos = Vector3(beam["pos"])
			best_look = Vector3(beam["look"]); best_scatter = 1.1; best_kind = "flashlight_beam"
		var h_spd: float = Vector2(p.velocity.x, p.velocity.z).length()
		var move_r: float = p.get_movement_noise_radius(walk_hear_r, sprint_hear_r)
		if move_r <= 0.01 and not p.is_crouching() and h_spd >= 0.46:
			move_r = walk_hear_r * 0.36
		var foot: Dictionary = compute_acoustic_hearing(space, nav_map, ghost_pos, p.global_position, move_r, excl)
		if bool(foot["heard"]) and float(foot["strength"]) > best_strength:
			best_strength = float(foot["strength"]); best_pos = Vector3(foot["pos"])
			best_look = believed_look_dir; best_scatter = float(foot["scatter"]); best_kind = "footsteps"

	var click_res: Dictionary = _sync_flashlight_clicks(tree, space, nav_map, ghost_pos, [ghost_rid], click_hear_r)
	if bool(click_res["heard"]) and float(click_res["strength"]) > best_strength:
		best_strength = float(click_res["strength"]); best_pos = Vector3(click_res["pos"])
		best_scatter = float(click_res["scatter"]); best_kind = "flashlight_click"
	var door_res: Dictionary = _sense_door_acoustics(tree, space, nav_map, ghost_pos, [ghost_rid], door_hear_r)
	if bool(door_res["heard"]) and float(door_res["strength"]) > best_strength:
		best_strength = float(door_res["strength"]); best_pos = Vector3(door_res["pos"])
		best_scatter = float(door_res["scatter"]); best_kind = "door"
	if best_strength > 0.0:
		ingest_impulse_stimulus(best_pos, best_look, best_scatter, best_kind, nav_map)


func record_switch_event(
	new_state: bool, by_ghost: bool, sw: WallSwitch, space: PhysicsDirectSpaceState3D,
	nav_map: RID, ghost_pos: Vector3, ghost_rid: RID, switch_hear_r: float, vision_r: float
) -> bool:
	if by_ghost or sw == null or not is_instance_valid(sw):
		return false
	var fwd: Vector3 = Vector3(sw.global_basis.z.x, 0.0, sw.global_basis.z.z).normalized()
	var stand: Vector3 = Vector3(sw.global_position.x, ghost_pos.y, sw.global_position.z) + fwd * 0.82
	var heard: Dictionary = compute_acoustic_hearing(space, nav_map, ghost_pos, stand, switch_hear_r, [ghost_rid])
	if bool(heard["heard"]):
		ingest_impulse_stimulus(Vector3(heard["pos"]), fwd, float(heard["scatter"]) * 0.65, "switch_click", nav_map)
		return true
	if new_state and space != null:
		var ghost_eye: Vector3 = ghost_pos + Vector3(0.0, 1.44, 0.0)
		for l in sw.target_lights:
			if l != null and is_instance_valid(l) and ghost_eye.distance_to(l.global_position) <= vision_r * 1.25:
				if GhostTacticalSpot.has_clear_los(space, ghost_eye, Vector3(l.global_position.x, 1.2, l.global_position.z), [ghost_rid]):
					ingest_impulse_stimulus(stand, fwd, 1.8, "light_spill", nav_map)
					return true
	return false


func ingest_direct_sight(player: PlayerController, nav_map: RID) -> void:
	if player == null:
		return
	var snapped: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, player.global_position) if nav_map.is_valid() else player.global_position
	var v_flat := Vector3(player.velocity.x, 0.0, player.velocity.z)
	if v_flat.length() >= 0.65:
		believed_vel_dir = v_flat.normalized()
		believed_speed = v_flat.length()
	elif has_belief and snapped.distance_to(believed_pos) >= 1.2:
		believed_vel_dir = Vector3(snapped.x - believed_pos.x, 0.0, snapped.z - believed_pos.z).normalized()
	believed_look_dir = GhostStealthSense.get_player_look_flat(player)
	believed_pos = snapped; uncertainty_radius = 0.2; belief_age = 0.0
	has_belief = true; direct_sight = true; last_stimulus_kind = "sight"


func ingest_impulse_stimulus(world_pos: Vector3, look_hint: Vector3, scatter: float, kind: String, nav_map: RID) -> void:
	var snapped: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, world_pos) if nav_map.is_valid() else world_pos
	if has_belief and belief_age < 9.5:
		var step := Vector3(snapped.x - believed_pos.x, 0.0, snapped.z - believed_pos.z)
		if step.length() >= 1.45:
			believed_vel_dir = (believed_vel_dir * 0.28 + step.normalized() * 0.72).normalized()
			believed_speed = clampf(step.length() / maxf(0.28, belief_age), 1.4, 7.5)
	elif look_hint.length_squared() > 0.01:
		believed_vel_dir = Vector3(look_hint.x, 0.0, look_hint.z).normalized()
	if look_hint.length_squared() > 0.01:
		believed_look_dir = Vector3(look_hint.x, 0.0, look_hint.z).normalized()
	elif believed_vel_dir.length_squared() > 0.01:
		believed_look_dir = believed_vel_dir
	believed_pos = snapped; uncertainty_radius = clampf(scatter, 0.25, 4.5); belief_age = 0.0
	has_belief = true; last_stimulus_kind = kind


func get_expected_player_pos(nav_map: RID) -> Vector3:
	if not has_belief:
		return Vector3.ZERO
	var lead: float = clampf(belief_age, 0.0, 3.0) * clampf(believed_speed * 0.50, 0.0, 3.4)
	if lead <= 0.25:
		return believed_pos
	var raw: Vector3 = believed_pos + believed_vel_dir * lead
	var snapped: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, raw) if nav_map.is_valid() else raw
	return snapped if snapped.distance_to(raw) <= 2.4 else believed_pos


func get_current_uncertainty() -> float:
	return clampf(uncertainty_radius + belief_age * 0.62, 0.25, 16.0)


func _sense_visible_flashlight_pool(
	p: PlayerController, space: PhysicsDirectSpaceState3D, nav_map: RID, ghost_eye: Vector3,
	ghost_fwd: Vector3, cos_half_fov: float, vision_r: float, excl: Array[RID]
) -> Dictionary:
	for child in p.find_children("*", "SpotLight3D", true, false):
		var spot := child as SpotLight3D
		if spot == null or not spot.is_visible_in_tree() or spot.light_energy <= 0.25:
			continue
		var b_dir: Vector3 = -spot.global_basis.z.normalized()
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(spot.global_position, spot.global_position + b_dir * minf(spot.spot_range, 20.0), 1, excl))
		var pool_pt: Vector3 = (Vector3(hit["position"]) - b_dir * 0.28) if not hit.is_empty() else (spot.global_position + b_dir * 6.5)
		var to_pool := Vector3(pool_pt.x - ghost_eye.x, 0.0, pool_pt.z - ghost_eye.z)
		if ghost_eye.distance_to(pool_pt) <= vision_r and to_pool.length_squared() > 0.05 and ghost_fwd.dot(to_pool.normalized()) >= cos_half_fov:
			if GhostTacticalSpot.has_clear_los(space, ghost_eye, pool_pt, excl):
				var est: Vector3 = pool_pt - Vector3(b_dir.x, 0.0, b_dir.z).normalized() * minf(spot.global_position.distance_to(pool_pt), 5.2)
				return {"seen": true, "pos": NavigationServer3D.map_get_closest_point(nav_map, est) if nav_map.is_valid() else est, "look": Vector3(b_dir.x, 0.0, b_dir.z).normalized(), "strength": 0.76}
	return {"seen": false}


func _sync_flashlight_clicks(tree: SceneTree, space: PhysicsDirectSpaceState3D, nav_map: RID, ghost_pos: Vector3, excl: Array[RID], hear_r: float) -> Dictionary:
	var out := {"heard": false, "strength": 0.0}
	for fl_node in tree.root.find_children("*", "FlashlightItem", true, false):
		var fl := fl_node as FlashlightItem
		if fl == null or not is_instance_valid(fl):
			continue
		var id: int = fl.get_instance_id()
		if _flashlights_primed and _prev_flashlights.has(id) and bool(_prev_flashlights[id]) != fl.is_turned_on and hear_r > 0.1:
			var h: Dictionary = compute_acoustic_hearing(space, nav_map, ghost_pos, fl.global_position, hear_r, excl)
			if bool(h["heard"]) and float(h["strength"]) > float(out["strength"]):
				out = h
		_prev_flashlights[id] = fl.is_turned_on
	_flashlights_primed = true
	return out


func _sense_door_acoustics(tree: SceneTree, space: PhysicsDirectSpaceState3D, nav_map: RID, ghost_pos: Vector3, excl: Array[RID], hear_r: float) -> Dictionary:
	var out := {"heard": false, "strength": 0.0}
	for node in tree.get_nodes_in_group("hinged_doors"):
		var door := node as HingedDoor
		if hear_r <= 0.1 or door == null or door.door_leaf == null or ghost_pos.distance_to(door.global_position) <= 1.65:
			continue
		var id: int = door.get_instance_id()
		if _door_sound_cd.has(id) or door.door_leaf.angular_velocity.length() < 0.72:
			continue
		_door_sound_cd[id] = 0.95
		var h: Dictionary = compute_acoustic_hearing(space, nav_map, ghost_pos, door.global_position, hear_r, excl)
		if bool(h["heard"]) and float(h["strength"]) > float(out["strength"]):
			out = h
	return out
