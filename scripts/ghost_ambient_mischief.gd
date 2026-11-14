class_name GhostAmbientMischief
extends RefCounted

enum Task { STALK = 0, HIDE_WAIT = 1, SABOTAGE_LIGHT = 2, THROW_PROP = 3 }


static func min_dist_to_players(players: Array[PlayerController], world_pos: Vector3) -> float:
	var best: float = INF
	for p: PlayerController in players:
		var d: float = Vector2(p.global_position.x - world_pos.x, p.global_position.z - world_pos.z).length()
		if d < best:
			best = d
	return best


static func should_choose_ambient(ambient_ratio: float, logged_ambient: float, logged_stalk: float) -> bool:
	if ambient_ratio <= 0.01: return false
	if ambient_ratio >= 0.99: return true
	var total: float = logged_ambient + logged_stalk
	if total < 0.6: return randf() < ambient_ratio
	var deficit: float = ambient_ratio - (logged_ambient / total)
	return randf() < clampf(ambient_ratio + deficit * 4.2, 0.05, 0.97)


static func pick_sabotage_switch(
	tree: SceneTree, nav_map: RID, space: PhysicsDirectSpaceState3D, ghost_pos: Vector3,
	players: Array[PlayerController], base_exclude: Array[RID], min_player_dist: float
) -> Dictionary:
	var best_sw: WallSwitch = null
	var best_stand: Vector3 = ghost_pos
	var best_sc: float = -INF
	if tree == null: return {"switch": null, "stand_pos": ghost_pos}

	var safe_p_dist: float = maxf(3.8, min_player_dist * 0.78)
	for node in tree.get_nodes_in_group("wall_switches"):
		if not (node is WallSwitch) or not is_instance_valid(node): continue
		var sw: WallSwitch = node as WallSwitch
		if not sw.can_sabotage_lights_off(): continue
		var p_dist: float = min_dist_to_players(players, sw.global_position)
		if p_dist < safe_p_dist: continue
		if bool(GhostStealthSense.evaluate_player_sight(players, space, sw.global_position - Vector3(0.0, 1.15, 0.0), base_exclude, 4.0, 22.0)["watched"]):
			continue
		var fwd_flat: Vector3 = Vector3(sw.global_basis.z.x, 0.0, sw.global_basis.z.z).normalized()
		var raw_stand: Vector3 = Vector3(sw.global_position.x, ghost_pos.y, sw.global_position.z) + fwd_flat * 0.78
		var stand_pt: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, raw_stand) if nav_map.is_valid() else raw_stand
		if Vector2(stand_pt.x - sw.global_position.x, stand_pt.z - sw.global_position.z).length() > 1.55: continue
		if (stand_pt - sw.global_position).dot(sw.global_basis.z) <= 0.05: continue
		if nav_map.is_valid():
			var path: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, ghost_pos, stand_pt, true)
			if path.size() >= 2 and path[path.size() - 1].distance_to(stand_pt) > 1.25: continue
		var sc: float = clampf(p_dist * 1.35, 0.0, 24.0) - ghost_pos.distance_to(stand_pt) * 1.35 + randf_range(-2.5, 2.5)
		if sc > best_sc:
			best_sc = sc; best_sw = sw; best_stand = stand_pt
	return {"switch": best_sw, "stand_pos": best_stand}


static func pick_mischief_prop(
	tree: SceneTree, nav_map: RID, space: PhysicsDirectSpaceState3D, ghost_pos: Vector3,
	players: Array[PlayerController], base_exclude: Array[RID], min_player_dist: float, last_prop: GrabbableProp
) -> Dictionary:
	var best_prop: GrabbableProp = null
	var best_stand: Vector3 = ghost_pos
	var best_sc: float = -INF
	if tree == null: return {"prop": null, "stand_pos": ghost_pos}

	var safe_p_dist: float = maxf(4.5, min_player_dist)
	for node in tree.get_nodes_in_group("grabbable_props"):
		if not (node is GrabbableProp) or not is_instance_valid(node): continue
		var prop: GrabbableProp = node as GrabbableProp
		if not prop.can_be_flung_by_ghost(): continue
		var p_dist: float = min_dist_to_players(players, prop.global_position)
		if p_dist < safe_p_dist: continue
		if bool(GhostStealthSense.evaluate_player_sight(players, space, prop.global_position - Vector3(0.0, 0.85, 0.0), base_exclude, 4.0, 22.0)["watched"]):
			continue
		var raw_stand: Vector3 = Vector3(prop.global_position.x, ghost_pos.y, prop.global_position.z)
		var stand_pt: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, raw_stand) if nav_map.is_valid() else raw_stand
		if Vector2(stand_pt.x - prop.global_position.x, stand_pt.z - prop.global_position.z).length() > 1.55: continue
		if absf(prop.global_position.y - stand_pt.y) > 1.45: continue
		if nav_map.is_valid():
			var path: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, ghost_pos, stand_pt, true)
			if path.size() >= 2 and path[path.size() - 1].distance_to(stand_pt) > 1.25: continue
		var sc: float = clampf(p_dist * 1.1, 0.0, 22.0) - ghost_pos.distance_to(stand_pt) * 1.45 + (-18.0 if prop == last_prop else 0.0) + randf_range(-3.0, 3.0)
		if sc > best_sc:
			best_sc = sc; best_prop = prop; best_stand = stand_pt
	return {"prop": best_prop, "stand_pos": best_stand}


static func choose_far_task(
	ambient_ratio: float, logged_ambient: float, logged_stalk: float, w_hide: float, w_lights: float, w_throw: float,
	tree: SceneTree, nav_map: RID, space: PhysicsDirectSpaceState3D, ghost_pos: Vector3, players: Array[PlayerController],
	base_exclude: Array[RID], env: Environment, lights: Array[Light3D], lit_threshold: float, min_p_dist: float, last_prop: GrabbableProp
) -> Dictionary:
	if not should_choose_ambient(ambient_ratio, logged_ambient, logged_stalk):
		return {"task": Task.STALK, "target_pos": ghost_pos, "switch": null, "prop": null}

	var sw_res: Dictionary = pick_sabotage_switch(tree, nav_map, space, ghost_pos, players, base_exclude, min_p_dist) if w_lights > 0.01 else {"switch": null, "stand_pos": ghost_pos}
	var pr_res: Dictionary = pick_mischief_prop(tree, nav_map, space, ghost_pos, players, base_exclude, min_p_dist, last_prop) if w_throw > 0.01 else {"prop": null, "stand_pos": ghost_pos}
	var eff_hide: float = maxf(0.0, w_hide)
	var eff_lights: float = maxf(0.0, w_lights) if sw_res["switch"] != null else 0.0
	var eff_throw: float = maxf(0.0, w_throw) if pr_res["prop"] != null else 0.0
	var sum_w: float = eff_hide + eff_lights + eff_throw
	if sum_w > 0.001:
		var roll: float = randf() * sum_w
		if roll < eff_lights:
			return {"task": Task.SABOTAGE_LIGHT, "target_pos": sw_res["stand_pos"], "switch": sw_res["switch"], "prop": null}
		if roll < eff_lights + eff_throw:
			return {"task": Task.THROW_PROP, "target_pos": pr_res["stand_pos"], "switch": null, "prop": pr_res["prop"]}

	var hide_pt: Vector3 = GhostStealthSense.pick_dark_cover_escape(tree, space, ghost_pos, players, base_exclude, env, lights, lit_threshold)
	return {"task": Task.HIDE_WAIT, "target_pos": hide_pt, "switch": null, "prop": null}


static func can_flip_switch_now(ghost_pos: Vector3, stand_pos: Vector3, sw: WallSwitch, arrived: bool) -> bool:
	if sw == null or not is_instance_valid(sw): return false
	if not arrived and Vector2(ghost_pos.x - stand_pos.x, ghost_pos.z - stand_pos.z).length() > 0.85: return false
	if (ghost_pos - sw.global_position).dot(sw.global_basis.z) <= 0.05: return false
	return Vector2(ghost_pos.x - sw.global_position.x, ghost_pos.z - sw.global_position.z).length() <= 1.45


static func can_fling_prop_now(ghost_pos: Vector3, ghost_rid: RID, stand_pos: Vector3, prop: GrabbableProp, space: PhysicsDirectSpaceState3D, arrived: bool) -> bool:
	if prop == null or not is_instance_valid(prop): return false
	if not arrived and Vector2(ghost_pos.x - stand_pos.x, ghost_pos.z - stand_pos.z).length() > 0.95: return false
	if Vector2(ghost_pos.x - prop.global_position.x, ghost_pos.z - prop.global_position.z).length() > 1.55: return false
	return GhostTacticalSpot.has_clear_los(space, ghost_pos + Vector3(0.0, 0.9, 0.0), prop.global_position + Vector3(0.0, 0.2, 0.0), [ghost_rid, prop.get_rid()])


static func fling_prop_noisily(prop: GrabbableProp, ghost_pos: Vector3, space: PhysicsDirectSpaceState3D, fling_speed: float) -> void:
	if prop == null or not is_instance_valid(prop): return
	var base_dir: Vector3 = Vector3(prop.global_position.x - ghost_pos.x, 0.0, prop.global_position.z - ghost_pos.z)
	base_dir = base_dir.normalized() if base_dir.length_squared() > 0.001 else Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
	var best_dir: Vector3 = base_dir
	var best_clear: float = -1.0
	var origin: Vector3 = prop.global_position + Vector3(0.0, 0.25, 0.0)
	var excl: Array[RID] = [prop.get_rid()]
	for deg: float in [0.0, 52.0, -52.0, 108.0, -108.0, 165.0]:
		var cand: Vector3 = base_dir.rotated(Vector3.UP, deg_to_rad(deg + randf_range(-14.0, 14.0)))
		var clear_d: float = 3.8
		if space != null:
			var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + cand * 3.8, 1, excl))
			if not hit.is_empty(): clear_d = origin.distance_to(Vector3(hit["position"]))
		if clear_d > best_clear: best_clear = clear_d; best_dir = cand
	prop.fling_by_ghost(best_dir * fling_speed + Vector3(0.0, randf_range(2.0, 3.2), 0.0), Vector3(randf_range(-7.5, 7.5), randf_range(-9.5, 9.5), randf_range(-7.5, 7.5)))


static func execute_switch_sabotage(body: CharacterBody3D, navigator: GhostNavigator, visual_rig: GhostVisualRig, sw: WallSwitch) -> void:
	navigator.face_towards(body, sw.global_position, 1.0)
	if visual_rig: visual_rig.play_attack_swing()
	sw.interact()


static func execute_prop_mischief(body: CharacterBody3D, navigator: GhostNavigator, visual_rig: GhostVisualRig, prop: GrabbableProp, space: PhysicsDirectSpaceState3D, fling_speed: float) -> void:
	navigator.face_towards(body, prop.global_position, 1.0)
	fling_prop_noisily(prop, body.global_position, space, fling_speed)
	if visual_rig: visual_rig.play_attack_swing(); visual_rig.play_moan(randf_range(0.84, 1.06))


static func apply_close_encounter(
	body: CharacterBody3D, navigator: GhostNavigator, visual_rig: GhostVisualRig, victim: PlayerController,
	anger: float, aggro_scale: float, attack_thresh: float, kb_speed: float, up_boost: float, post_drop: float, stalk_gain: float
) -> float:
	if victim == null: return anger
	navigator.face_towards(body, victim.global_position, 1.0)
	if anger >= attack_thresh:
		var push := Vector3(victim.global_position.x - body.global_position.x, 0.0, victim.global_position.z - body.global_position.z).normalized()
		if push.length_squared() < 0.01: push = -body.global_basis.z.normalized()
		victim.receive_ghost_hit(push * kb_speed + Vector3(0.0, up_boost, 0.0), 1.0)
		if visual_rig: visual_rig.play_attack_swing(); visual_rig.play_growl(0.86)
		return maxf(0.0, anger - post_drop)
	victim.apply_camera_jolt(6.0, 7.6 * (-1.0 if fmod(float(Time.get_ticks_msec()), 2.0) < 1.0 else 1.0))
	if visual_rig: visual_rig.play_attack_swing(); visual_rig.play_growl(1.18)
	return clampf(anger + stalk_gain * aggro_scale, 0.0, 100.0)
