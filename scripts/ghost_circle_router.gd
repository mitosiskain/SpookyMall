class_name GhostCircleRouter
extends RefCounted


static func update_travel_dir(
	current_dir: Vector3, prev_pos: Vector3, had_prev: bool, new_pos: Vector3, player_vel: Vector3, fallback_dir: Vector3 = Vector3.ZERO
) -> Vector3:
	var out: Vector3 = current_dir if current_dir.length_squared() > 0.01 else Vector3.FORWARD
	if not had_prev and fallback_dir.length_squared() > 0.01:
		var fb := Vector3(fallback_dir.x, 0.0, fallback_dir.z)
		if fb.length_squared() > 0.01:
			out = fb.normalized()
	if had_prev:
		var step := Vector3(new_pos.x - prev_pos.x, 0.0, new_pos.z - prev_pos.z)
		if step.length() >= 2.0:
			out = (out * 0.28 + step.normalized() * 0.72).normalized()
	var v_flat := Vector3(player_vel.x, 0.0, player_vel.z)
	if v_flat.length() >= 1.1:
		out = (out * 0.38 + v_flat.normalized() * 0.62).normalized()
	return out.normalized() if out.length_squared() > 0.001 else Vector3.FORWARD


static func compute_trail_goal(nav_map: RID, last_known_pos: Vector3, travel_dir: Vector3, offset: float = 3.8) -> Vector3:
	var raw_trail: Vector3 = last_known_pos - travel_dir * offset
	var trail_pt: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, raw_trail) if nav_map.is_valid() else raw_trail
	return trail_pt if trail_pt.distance_to(last_known_pos) <= offset + 2.7 else last_known_pos


static func forward_cone_penalty(pt: Vector3, player_pos: Vector3, travel_dir: Vector3, look_dir: Vector3) -> float:
	var rel := Vector3(pt.x - player_pos.x, 0.0, pt.z - player_pos.z)
	var d: float = rel.length()
	if d < 0.5: return 160.0
	var dir: Vector3 = rel / d
	var t_dot: float = travel_dir.dot(dir)
	var l_dot: float = look_dir.dot(dir)
	var ahead_pt: Vector3 = player_pos + travel_dir * 13.0
	var ahead_d: float = Vector2(pt.x - ahead_pt.x, pt.z - ahead_pt.z).length()
	var pen: float = 0.0
	if d < 9.5: pen += (9.5 - d) * 11.0
	if ahead_d < 14.0: pen += (14.0 - ahead_d) * 9.0
	var fwd: float = maxf(t_dot, l_dot * 0.85)
	if fwd > 0.12:
		pen += fwd * 155.0 * clampf(1.15 - d / 75.0, 0.45, 1.0)
	elif t_dot < -0.10:
		pen -= (-t_dot) * 42.0
	return pen


static func score_trail_behind_switch(
	sw_pos: Vector3, stand_pt: Vector3, ghost_pos: Vector3, player_pos: Vector3,
	travel_dir: Vector3, look_dir: Vector3, has_player_mem: bool
) -> float:
	var travel_cost: float = ghost_pos.distance_to(stand_pt) * 0.45
	if not has_player_mem:
		return 20.0 - travel_cost + randf_range(-2.0, 2.0)
	var rel := Vector3(sw_pos.x - player_pos.x, 0.0, sw_pos.z - player_pos.z)
	var d: float = rel.length()
	var dir: Vector3 = rel / maxf(0.001, d)
	var t_dot: float = travel_dir.dot(dir)
	var l_dot: float = look_dir.dot(dir)
	var ahead_pt: Vector3 = player_pos + travel_dir * 13.0
	var ahead_d: float = Vector2(sw_pos.x - ahead_pt.x, sw_pos.z - ahead_pt.z).length()
	var sc: float = clampf(d * 0.90, 0.0, 24.0) + (-t_dot) * 52.0 - travel_cost + randf_range(-2.0, 2.0)
	if ahead_d < 14.0:
		sc -= (14.0 - ahead_d) * 8.0
	if maxf(t_dot, l_dot) > 0.18 and d < 28.0:
		sc -= 85.0
	return sc


static func _point_clearance(sp: Vector3, player_pos: Vector3, ahead_pt: Vector3, travel_dir: Vector3) -> float:
	var d_p: float = Vector2(sp.x - player_pos.x, sp.z - player_pos.z).length()
	var d_a: float = Vector2(sp.x - ahead_pt.x, sp.z - ahead_pt.z).length()
	var rel := Vector3(sp.x - player_pos.x, 0.0, sp.z - player_pos.z)
	var eff: float = minf(d_p, d_a - 1.5)
	if d_p < 22.0 and rel.length() > 0.5 and travel_dir.dot(rel.normalized()) > 0.20:
		eff = minf(eff, d_p - 5.0)
	return eff


static func evaluate_path_clearance(path: PackedVector3Array, player_pos: Vector3, travel_dir: Vector3) -> Dictionary:
	var plen: float = 0.0
	for i in range(1, path.size()):
		plen += path[i - 1].distance_to(path[i])
	if path.size() < 2 or plen < 0.5:
		return {"crosses": false, "min_clear": 30.0, "length": plen}

	var ahead_pt: Vector3 = player_pos + travel_dir * 9.0
	var start_eff: float = _point_clearance(path[0], player_pos, ahead_pt, travel_dir)
	var min_clear: float = 99.0
	var cur_d: float = minf(3.0, plen * 0.35)
	while cur_d <= plen + 0.01:
		var sp: Vector3 = GhostStealthSense.point_along_path(path, minf(cur_d, plen))
		var eff: float = _point_clearance(sp, player_pos, ahead_pt, travel_dir)
		var escaping_start: bool = cur_d < 12.5 and start_eff < 9.5 and eff >= start_eff + cur_d * 0.42
		if not escaping_start and eff < min_clear:
			min_clear = eff
		cur_d += 3.0
	if min_clear > 90.0:
		min_clear = _point_clearance(path[path.size() - 1], player_pos, ahead_pt, travel_dir)
	return {"crosses": min_clear < 9.5, "min_clear": min_clear, "length": plen}


static func pick_circling_step_goal(
	tree: SceneTree, nav_map: RID, space: PhysicsDirectSpaceState3D, ghost_pos: Vector3, final_goal: Vector3,
	players: Array[PlayerController], base_exclude: Array[RID], player_pos: Vector3,
	travel_dir: Vector3, look_dir: Vector3, has_mem: bool
) -> Vector3:
	if not has_mem or tree == null or not nav_map.is_valid():
		return final_goal
	if Vector2(ghost_pos.x - final_goal.x, ghost_pos.z - final_goal.z).length() <= 4.8:
		return final_goal

	var direct_path: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, ghost_pos, final_goal, true)
	var direct_eval: Dictionary = evaluate_path_clearance(direct_path, player_pos, travel_dir)
	if not bool(direct_eval["crosses"]):
		return final_goal

	var excl: Array[RID] = base_exclude.duplicate()
	for p: PlayerController in players:
		if not excl.has(p.get_rid()): excl.append(p.get_rid())

	var best_wp: Vector3 = final_goal
	var best_sc: float = -INF
	var direct_clear: float = float(direct_eval["min_clear"])
	var direct_len: float = float(direct_eval["length"])
	for node in tree.get_nodes_in_group("ghost_tactical_spots"):
		if not (node is GhostTacticalSpot) or not is_instance_valid(node): continue
		var wp: Vector3 = (node as Node3D).global_position
		if Vector2(ghost_pos.x - wp.x, ghost_pos.z - wp.z).length() < 3.8: continue
		if bool(GhostStealthSense.evaluate_player_sight(players, space, wp, excl, 5.0, 24.0)["watched"]): continue
		var leg1: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, ghost_pos, wp, true)
		var leg2: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, wp, final_goal, true)
		var e1: Dictionary = evaluate_path_clearance(leg1, player_pos, travel_dir)
		var e2: Dictionary = evaluate_path_clearance(leg2, player_pos, travel_dir)
		var min_c: float = minf(float(e1["min_clear"]), float(e2["min_clear"]))
		if min_c <= direct_clear + 1.2: continue
		var mid_watched: bool = false
		if leg1.size() >= 2:
			for frac: float in [0.22, 0.48, 0.75]:
				if bool(GhostStealthSense.evaluate_player_sight(players, space, GhostStealthSense.point_along_path(leg1, float(e1["length"]) * frac), excl, 4.0, 22.0)["watched"]):
					mid_watched = true; break
		var tot_len: float = float(e1["length"]) + float(e2["length"])
		var progress: float = clampf((direct_len - float(e2["length"])) * 0.65, -18.0, 18.0)
		var sc: float = minf(min_c, 16.0) * 9.5 - tot_len * 0.50 + progress - (80.0 if mid_watched else 0.0) - forward_cone_penalty(wp, player_pos, travel_dir, look_dir) * 0.35
		if sc > best_sc:
			best_sc = sc
			best_wp = wp
	return best_wp


static func step_circling_move(
	body: CharacterBody3D, navigator: GhostNavigator, delta: float, goal: Vector3, spd: float,
	blocked_doors: bool, can_open_bang: bool, bang_delay: float, players: Array[PlayerController],
	player_pos: Vector3, travel_dir: Vector3, look_dir: Vector3, has_mem: bool, step_goal: Vector3, circle_timer: float
) -> Dictionary:
	var t: float = circle_timer - delta
	var sg: Vector3 = step_goal
	if t <= 0.0 or Vector2(body.global_position.x - sg.x, body.global_position.z - sg.z).length() <= 1.6:
		sg = pick_circling_step_goal(body.get_tree(), navigator.get_navigation_map(), body.get_world_3d().direct_space_state, body.global_position, goal, players, [body.get_rid()], player_pos, travel_dir, look_dir, has_mem)
		t = 0.75
	if sg.distance_to(goal) > 0.5:
		navigator.move_body_to(body, delta, sg, spd, blocked_doors, can_open_bang, bang_delay)
		return {"arrived": false, "step": sg, "timer": t}
	var arr: bool = navigator.move_body_to(body, delta, goal, spd, blocked_doors, can_open_bang, bang_delay)
	return {"arrived": arr, "step": sg, "timer": t}
