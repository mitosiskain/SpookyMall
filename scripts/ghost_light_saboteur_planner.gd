class_name GhostLightSaboteurPlanner
extends RefCounted


static func compute_switch_stand(sw: WallSwitch, ghost_y: float, nav_map: RID) -> Vector3:
	var fwd: Vector3 = Vector3(sw.global_basis.z.x, 0.0, sw.global_basis.z.z).normalized()
	var raw: Vector3 = Vector3(sw.global_position.x, ghost_y, sw.global_position.z) + fwd * 0.78
	return NavigationServer3D.map_get_closest_point(nav_map, raw) if nav_map.is_valid() else raw


static func evaluate_path_risk(
	path: PackedVector3Array, space: PhysicsDirectSpaceState3D, env: Environment, lights: Array[Light3D],
	excl: Array[RID], lit_thresh: float, belief: GhostAcousticBelief, nav_map: RID, trim_end_m: float
) -> Dictionary:
	var plen: float = 0.0
	for i in range(1, path.size()):
		plen += path[i - 1].distance_to(path[i])
	if path.size() < 2 or plen < 0.6:
		return {"length": plen, "lit_hits": 0, "belief_pen": 0.0}

	var has_bel: bool = belief != null and belief.has_belief and belief.belief_age < 18.0
	var exp_p: Vector3 = belief.get_expected_player_pos(nav_map) if has_bel else Vector3.ZERO
	var lit_hits: int = 0
	var belief_pen: float = 0.0
	var max_d: float = maxf(1.2, plen - trim_end_m)
	var cur_d: float = minf(2.6, max_d * 0.45)
	while cur_d <= max_d + 0.01:
		var sp: Vector3 = GhostStealthSense.point_along_path(path, minf(cur_d, plen))
		if GhostStealthSense.sample_illumination(env, lights, space, sp + Vector3(0.0, 1.15, 0.0), excl) >= lit_thresh:
			lit_hits += 1
		if has_bel:
			var rel := Vector3(sp.x - exp_p.x, 0.0, sp.z - exp_p.z)
			var dp: float = rel.length()
			if dp < 10.5:
				belief_pen += (10.5 - dp) * 5.2
			if dp > 0.4 and dp < 17.0 and belief.believed_vel_dir.dot(rel / dp) > 0.22:
				belief_pen += 22.0
		cur_d += 2.2
	return {"length": plen, "lit_hits": lit_hits, "belief_pen": belief_pen}


static func pick_sabotage_plan(
	tree: SceneTree, nav_map: RID, space: PhysicsDirectSpaceState3D, ghost_pos: Vector3,
	belief: GhostAcousticBelief, excl: Array[RID], env: Environment, lights: Array[Light3D],
	lit_thresh: float, safe_clearance: float
) -> Dictionary:
	if tree == null:
		return {"mode": "none", "switch": null, "goal": ghost_pos}

	var best_sw: WallSwitch = null
	var best_stand: Vector3 = ghost_pos
	var best_sc: float = -INF
	var best_guarded: bool = false
	var has_bel: bool = belief != null and belief.has_belief
	var exp_p: Vector3 = belief.get_expected_player_pos(nav_map) if has_bel else Vector3.ZERO

	for node in tree.get_nodes_in_group("wall_switches"):
		if not (node is WallSwitch) or not is_instance_valid(node):
			continue
		var sw := node as WallSwitch
		if not sw.can_sabotage_lights_off():
			continue
		var stand_pt: Vector3 = compute_switch_stand(sw, ghost_pos.y, nav_map)
		if Vector2(stand_pt.x - sw.global_position.x, stand_pt.z - sw.global_position.z).length() > 1.55:
			continue
		if (stand_pt - sw.global_position).dot(sw.global_basis.z) <= 0.05:
			continue
		var path: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, ghost_pos, stand_pt, true) if nav_map.is_valid() else PackedVector3Array()
		if path.size() >= 2 and path[path.size() - 1].distance_to(stand_pt) > 1.30:
			continue

		var p_eval: Dictionary = evaluate_path_risk(path, space, env, lights, excl, lit_thresh, belief, nav_map, 3.8)
		var light_count: float = minf(float(sw.target_lights.size()), 9.0)
		var sc: float = 32.0 + light_count * 3.2 - float(p_eval["length"]) * 0.58 - float(p_eval["lit_hits"]) * 14.0 - float(p_eval["belief_pen"]) * 0.45 + randf_range(-1.8, 1.8)
		var guarded: bool = false

		if has_bel:
			var rel := Vector3(stand_pt.x - exp_p.x, 0.0, stand_pt.z - exp_p.z)
			var d_bel: float = rel.length()
			var dir_sw: Vector3 = rel / maxf(0.01, d_bel)
			var v_dot: float = belief.believed_vel_dir.dot(dir_sw)
			var l_dot: float = belief.believed_look_dir.dot(dir_sw)
			if v_dot < -0.12 and d_bel >= safe_clearance:
				sc += (-v_dot) * 34.0
			var bel_los: bool = d_bel < 25.0 and GhostTacticalSpot.has_clear_los(space, exp_p + Vector3(0.0, 1.5, 0.0), stand_pt + Vector3(0.0, 1.15, 0.0), excl)
			if belief.belief_age < 9.0 and (d_bel < safe_clearance or (bel_los and maxf(v_dot, l_dot) > 0.14 and d_bel < safe_clearance + 8.0)):
				guarded = true
				sc -= 135.0

		if sc > best_sc:
			best_sc = sc
			best_sw = sw
			best_stand = stand_pt
			best_guarded = guarded

	if best_sw == null:
		return {"mode": "none", "switch": null, "goal": ghost_pos}
	if best_guarded:
		var stage_pt: Vector3 = pick_dark_staging_spot(tree, nav_map, space, ghost_pos, best_stand, belief, excl, env, lights, lit_thresh, safe_clearance)
		return {"mode": "stage", "switch": best_sw, "goal": stage_pt}
	return {"mode": "sabotage", "switch": best_sw, "goal": best_stand}


static func pick_stealth_step_goal(
	tree: SceneTree, nav_map: RID, space: PhysicsDirectSpaceState3D, ghost_pos: Vector3, final_goal: Vector3,
	belief: GhostAcousticBelief, excl: Array[RID], env: Environment, lights: Array[Light3D], lit_thresh: float, trim_end_m: float
) -> Vector3:
	if tree == null or not nav_map.is_valid() or Vector2(ghost_pos.x - final_goal.x, ghost_pos.z - final_goal.z).length() <= 5.2:
		return final_goal
	var direct_path: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, ghost_pos, final_goal, true)
	var d_eval: Dictionary = evaluate_path_risk(direct_path, space, env, lights, excl, lit_thresh, belief, nav_map, trim_end_m)
	var direct_cost: float = float(d_eval["lit_hits"]) * 32.0 + float(d_eval["belief_pen"])
	if direct_cost < 16.0:
		return final_goal

	var best_wp: Vector3 = final_goal
	var best_total: float = direct_cost + float(d_eval["length"]) * 0.72
	for node in tree.get_nodes_in_group("ghost_tactical_spots"):
		if not (node is GhostTacticalSpot) or not is_instance_valid(node):
			continue
		var wp: Vector3 = (node as Node3D).global_position
		if Vector2(ghost_pos.x - wp.x, ghost_pos.z - wp.z).length() < 3.8:
			continue
		if GhostStealthSense.sample_illumination(env, lights, space, wp + Vector3(0.0, 1.15, 0.0), excl) >= lit_thresh:
			continue
		var leg1: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, ghost_pos, wp, true)
		var leg2: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, wp, final_goal, true)
		var e1: Dictionary = evaluate_path_risk(leg1, space, env, lights, excl, lit_thresh, belief, nav_map, 0.5)
		var e2: Dictionary = evaluate_path_risk(leg2, space, env, lights, excl, lit_thresh, belief, nav_map, trim_end_m)
		var cand_cost: float = (float(e1["lit_hits"]) + float(e2["lit_hits"])) * 32.0 + float(e1["belief_pen"]) + float(e2["belief_pen"]) + (float(e1["length"]) + float(e2["length"])) * 0.72
		if cand_cost + 14.0 < best_total:
			best_total = cand_cost
			best_wp = wp
	return best_wp


static func pick_dark_staging_spot(
	tree: SceneTree, nav_map: RID, space: PhysicsDirectSpaceState3D, ghost_pos: Vector3, near_goal: Vector3,
	belief: GhostAcousticBelief, excl: Array[RID], env: Environment, lights: Array[Light3D], lit_thresh: float, safe_clearance: float
) -> Vector3:
	var has_bel: bool = belief != null and belief.has_belief
	var exp_p: Vector3 = belief.get_expected_player_pos(nav_map) if has_bel else near_goal
	var best_pt: Vector3 = ghost_pos
	var best_sc: float = -INF
	for node in tree.get_nodes_in_group("ghost_tactical_spots"):
		if not (node is GhostTacticalSpot) or not is_instance_valid(node):
			continue
		var spot := node as GhostTacticalSpot
		var pt: Vector3 = spot.global_position
		var illum: float = GhostStealthSense.sample_illumination(env, lights, space, pt + Vector3(0.0, 1.15, 0.0), excl)
		var d_sw: float = Vector2(pt.x - near_goal.x, pt.z - near_goal.z).length()
		var d_bel: float = Vector2(pt.x - exp_p.x, pt.z - exp_p.z).length()
		var occl: bool = not GhostTacticalSpot.has_clear_los(space, exp_p + Vector3(0.0, 1.5, 0.0), pt + Vector3(0.0, 1.15, 0.0), excl)
		var sc: float = (70.0 if illum < lit_thresh else -95.0) + (42.0 if occl else -30.0) - absf(d_sw - 12.5) * 2.1 - ghost_pos.distance_to(pt) * 0.55
		if d_bel < safe_clearance:
			sc -= (safe_clearance - d_bel) * 10.0
		if spot.spot_type == GhostTacticalSpot.SpotType.HIDING_COVER:
			sc += 15.0
		if sc > best_sc:
			best_sc = sc
			best_pt = pt
	return best_pt


static func pick_dark_hideout(
	tree: SceneTree, nav_map: RID, space: PhysicsDirectSpaceState3D, ghost_pos: Vector3,
	belief: GhostAcousticBelief, excl: Array[RID], env: Environment, lights: Array[Light3D], lit_thresh: float, avoid_radius: float
) -> Vector3:
	var has_bel: bool = belief != null and belief.has_belief
	var exp_p: Vector3 = belief.get_expected_player_pos(nav_map) if has_bel else ghost_pos
	var to_exp: Vector3 = Vector3(exp_p.x - ghost_pos.x, 0.0, exp_p.z - ghost_pos.z).normalized()
	var best_pt: Vector3 = ghost_pos
	var best_sc: float = -INF
	for node in tree.get_nodes_in_group("ghost_tactical_spots"):
		if not (node is GhostTacticalSpot) or not is_instance_valid(node):
			continue
		var spot := node as GhostTacticalSpot
		var pt: Vector3 = spot.global_position
		var g_dist: float = ghost_pos.distance_to(pt)
		if g_dist < 2.6:
			continue
		var illum: float = GhostStealthSense.sample_illumination(env, lights, space, pt + Vector3(0.0, 1.15, 0.0), excl)
		var sc: float = (82.0 if illum < lit_thresh else -95.0) - g_dist * 0.68 + (18.0 if spot.spot_type == GhostTacticalSpot.SpotType.HIDING_COVER else 0.0) + randf_range(-2.5, 2.5)
		if has_bel:
			var d_bel: float = Vector2(pt.x - exp_p.x, pt.z - exp_p.z).length()
			var occl: bool = not GhostTacticalSpot.has_clear_los(space, exp_p + Vector3(0.0, 1.5, 0.0), pt + Vector3(0.0, 1.15, 0.0), excl)
			sc += (52.0 if occl else -38.0) + clampf(d_bel * 2.2, 0.0, 42.0)
			if d_bel < avoid_radius:
				sc -= (avoid_radius - d_bel) * 6.5
			if d_bel > 0.5 and belief.believed_vel_dir.dot(Vector3(pt.x - exp_p.x, 0.0, pt.z - exp_p.z) / d_bel) > 0.22:
				sc -= 36.0
			if to_exp.length_squared() > 0.1 and Vector3(pt.x - ghost_pos.x, 0.0, pt.z - ghost_pos.z).normalized().dot(to_exp) > 0.72:
				sc -= 48.0
		if sc > best_sc:
			best_sc = sc
			best_pt = pt
	return best_pt


static func pick_dark_patrol_spot(
	tree: SceneTree, nav_map: RID, space: PhysicsDirectSpaceState3D, ghost_pos: Vector3, current_idx: int,
	belief: GhostAcousticBelief, excl: Array[RID], env: Environment, lights: Array[Light3D], lit_thresh: float, avoid_radius: float
) -> Dictionary:
	var spots: Array[GhostTacticalSpot] = GhostTacticalSpot.get_spots_of_type(tree, GhostTacticalSpot.SpotType.PATROL)
	if spots.is_empty():
		spots = GhostTacticalSpot.get_spots_of_type(tree, GhostTacticalSpot.SpotType.HIDING_COVER)
	if spots.is_empty():
		return {"pos": ghost_pos, "index": 0}
	var has_bel: bool = belief != null and belief.has_belief and belief.belief_age < 16.0
	var exp_p: Vector3 = belief.get_expected_player_pos(nav_map) if has_bel else Vector3.ZERO
	var best_idx: int = posmod(current_idx + 1, spots.size())
	var best_sc: float = -INF
	for offset in range(1, spots.size() + 1):
		var idx: int = posmod(current_idx + offset, spots.size())
		var pt: Vector3 = spots[idx].global_position
		var illum: float = GhostStealthSense.sample_illumination(env, lights, space, pt + Vector3(0.0, 1.15, 0.0), excl)
		var sc: float = (45.0 if illum < lit_thresh else -65.0) - float(offset) * 3.5 + randf_range(-2.0, 2.0)
		if has_bel:
			var d_bel: float = Vector2(pt.x - exp_p.x, pt.z - exp_p.z).length()
			if d_bel < avoid_radius:
				sc -= (avoid_radius - d_bel) * 5.5
		if sc > best_sc:
			best_sc = sc
			best_idx = idx
	return {"pos": spots[best_idx].global_position, "index": best_idx}


static func find_passing_lit_switch(tree: SceneTree, ghost_pos: Vector3, reach_r: float = 1.48) -> WallSwitch:
	if tree == null:
		return null
	for node in tree.get_nodes_in_group("wall_switches"):
		if not (node is WallSwitch) or not is_instance_valid(node):
			continue
		var sw := node as WallSwitch
		if not sw.can_sabotage_lights_off():
			continue
		if (ghost_pos - sw.global_position).dot(sw.global_basis.z) <= 0.04:
			continue
		if Vector2(ghost_pos.x - sw.global_position.x, ghost_pos.z - sw.global_position.z).length() <= reach_r:
			return sw
	return null
