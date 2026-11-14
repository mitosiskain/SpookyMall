class_name GhostAmbientMischief
extends RefCounted

enum Task { STALK = 0, HIDE_WAIT = 1, SABOTAGE_LIGHT = 2, THROW_PROP = 3 }


static func count_active_light_switches(tree: SceneTree) -> int:
	var n: int = 0
	if tree == null: return 0
	for node in tree.get_nodes_in_group("wall_switches"):
		if node is WallSwitch and is_instance_valid(node) and (node as WallSwitch).can_sabotage_lights_off():
			n += 1
	return n


static func bind_wall_switches(tree: SceneTree, bound_map: Dictionary, callback: Callable) -> void:
	if tree == null: return
	for node in tree.get_nodes_in_group("wall_switches"):
		if node is WallSwitch and is_instance_valid(node) and not bound_map.has(node.get_instance_id()):
			bound_map[node.get_instance_id()] = true
			(node as WallSwitch).toggled_by_actor.connect(callback.bind(node as WallSwitch))


static func step_light_anger(
	anger: float, gain_scale: float, tree: SceneTree, lit_rate: float, base_decay: float, dark_bonus: float, delta: float
) -> float:
	var lit_banks: int = count_active_light_switches(tree)
	if lit_banks > 0:
		return clampf(anger + lit_rate * float(lit_banks) * delta * gain_scale, 0.0, 100.0)
	return maxf(0.0, anger - (base_decay + dark_bonus) * delta)


static func evaluate_switch_alert(new_state: bool, by_ghost: bool, sw: WallSwitch, ghost_pos: Vector3, max_off_hear_r: float) -> Dictionary:
	if by_ghost or sw == null or not is_instance_valid(sw) or not sw.has_target_lights() or not sw.linked_doors.is_empty():
		return {"valid": false}
	var fwd: Vector3 = Vector3(sw.global_basis.z.x, 0.0, sw.global_basis.z.z).normalized()
	var stand: Vector3 = Vector3(sw.global_position.x, ghost_pos.y, sw.global_position.z) + fwd * 0.85
	if not new_state and ghost_pos.distance_to(stand) > max_off_hear_r:
		return {"valid": false}
	return {"valid": true, "turned_on": new_state, "pos": stand, "look": fwd}


static func tick_sabotage_step(
	body: CharacterBody3D, navigator: GhostNavigator, visual_rig: GhostVisualRig, stand_pos: Vector3,
	sw: WallSwitch, arrived: bool, watched: bool, replan_left: float
) -> int:
	if sw == null or not is_instance_valid(sw) or not sw.can_sabotage_lights_off(): return 1
	if can_flip_switch_now(body.global_position, stand_pos, sw, arrived):
		if watched: return 2
		execute_switch_sabotage(body, navigator, visual_rig, sw)
		return 1
	return 1 if replan_left <= 0.0 else 0


static func tick_throw_step(
	tree: SceneTree, body: CharacterBody3D, navigator: GhostNavigator, visual_rig: GhostVisualRig, stand_pos: Vector3,
	prop: GrabbableProp, space: PhysicsDirectSpaceState3D, fling_speed: float, arrived: bool, watched: bool, replan_left: float
) -> int:
	if prop == null or not is_instance_valid(prop) or not prop.can_be_flung_by_ghost(): return 1
	if can_fling_prop_now(body.global_position, body.get_rid(), stand_pos, prop, space, arrived):
		if watched: return 2
		execute_prop_mischief(tree, body, navigator, visual_rig, prop, space, fling_speed)
		return 3
	return 1 if replan_left <= 0.0 else 0


static func pick_sabotage_switch(
	tree: SceneTree, nav_map: RID, space: PhysicsDirectSpaceState3D, ghost_pos: Vector3,
	players: Array[PlayerController], base_exclude: Array[RID], avoid_pos: Vector3, has_avoid: bool, avoid_fresh: bool,
	travel_dir: Vector3 = Vector3.FORWARD, look_dir: Vector3 = Vector3.FORWARD
) -> Dictionary:
	var best_sw: WallSwitch = null; var best_stand: Vector3 = ghost_pos; var best_sc: float = -INF
	if tree == null: return {"switch": null, "stand_pos": ghost_pos}

	for node in tree.get_nodes_in_group("wall_switches"):
		if not (node is WallSwitch) or not is_instance_valid(node): continue
		var sw: WallSwitch = node as WallSwitch
		if not sw.can_sabotage_lights_off(): continue
		var avoid_d: float = Vector2(sw.global_position.x - avoid_pos.x, sw.global_position.z - avoid_pos.z).length() if has_avoid else 25.0
		if avoid_fresh and avoid_d < 8.5: continue
		if bool(GhostStealthSense.evaluate_player_sight(players, space, sw.global_position - Vector3(0.0, 1.15, 0.0), base_exclude, 4.0, 24.0)["watched"]):
			continue
		var fwd_flat: Vector3 = Vector3(sw.global_basis.z.x, 0.0, sw.global_basis.z.z).normalized()
		var raw_stand: Vector3 = Vector3(sw.global_position.x, ghost_pos.y, sw.global_position.z) + fwd_flat * 0.78
		var stand_pt: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, raw_stand) if nav_map.is_valid() else raw_stand
		if Vector2(stand_pt.x - sw.global_position.x, stand_pt.z - sw.global_position.z).length() > 1.55: continue
		if (stand_pt - sw.global_position).dot(sw.global_basis.z) <= 0.05: continue
		if nav_map.is_valid():
			var path: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, ghost_pos, stand_pt, true)
			if path.size() >= 2 and path[path.size() - 1].distance_to(stand_pt) > 1.25: continue
		var sc: float = GhostCircleRouter.score_trail_behind_switch(sw.global_position, stand_pt, ghost_pos, avoid_pos, travel_dir, look_dir, has_avoid)
		if sc > best_sc: best_sc = sc; best_sw = sw; best_stand = stand_pt
	return {"switch": best_sw, "stand_pos": best_stand}


static func pick_mischief_prop(
	tree: SceneTree, nav_map: RID, space: PhysicsDirectSpaceState3D, ghost_pos: Vector3, players: Array[PlayerController],
	base_exclude: Array[RID], avoid_pos: Vector3, has_avoid: bool, avoid_radius: float, last_prop: GrabbableProp,
	travel_dir: Vector3 = Vector3.FORWARD, look_dir: Vector3 = Vector3.FORWARD
) -> Dictionary:
	var best_prop: GrabbableProp = null; var best_stand: Vector3 = ghost_pos; var best_sc: float = -INF
	if tree == null: return {"prop": null, "stand_pos": ghost_pos}

	for node in tree.get_nodes_in_group("grabbable_props"):
		if not (node is GrabbableProp) or not is_instance_valid(node): continue
		var prop: GrabbableProp = node as GrabbableProp
		if not prop.can_be_flung_by_ghost(): continue
		var avoid_d: float = Vector2(prop.global_position.x - avoid_pos.x, prop.global_position.z - avoid_pos.z).length() if has_avoid else 22.0
		if has_avoid and avoid_d < maxf(7.0, avoid_radius * 0.6): continue
		if bool(GhostStealthSense.evaluate_player_sight(players, space, prop.global_position - Vector3(0.0, 0.85, 0.0), base_exclude, 4.0, 24.0)["watched"]):
			continue
		var raw_stand: Vector3 = Vector3(prop.global_position.x, ghost_pos.y, prop.global_position.z)
		var stand_pt: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, raw_stand) if nav_map.is_valid() else raw_stand
		if Vector2(stand_pt.x - prop.global_position.x, stand_pt.z - prop.global_position.z).length() > 1.55: continue
		if absf(prop.global_position.y - stand_pt.y) > 1.45: continue
		if nav_map.is_valid():
			var path: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, ghost_pos, stand_pt, true)
			if path.size() >= 2 and path[path.size() - 1].distance_to(stand_pt) > 1.25: continue
		var earshot_bonus: float = 16.0 - absf(avoid_d - 21.0) * 0.75 if has_avoid else 6.0
		var sc: float = earshot_bonus - ghost_pos.distance_to(stand_pt) * 0.95 + (-22.0 if prop == last_prop else 0.0) + randf_range(-3.5, 3.5)
		if has_avoid:
			if avoid_d < avoid_radius: sc -= (avoid_radius - avoid_d) * 4.5
			sc -= GhostCircleRouter.forward_cone_penalty(prop.global_position, avoid_pos, travel_dir, look_dir) * 0.55
		if sc > best_sc: best_sc = sc; best_prop = prop; best_stand = stand_pt
	return {"prop": best_prop, "stand_pos": best_stand}


static func choose_calm_or_ambient_task(
	w_hide: float, w_lights: float, w_throw: float, tree: SceneTree, nav_map: RID, space: PhysicsDirectSpaceState3D,
	ghost_pos: Vector3, players: Array[PlayerController], base_exclude: Array[RID], env: Environment, lights: Array[Light3D],
	lit_threshold: float, avoid_pos: Vector3, has_avoid: bool, avoid_fresh: bool, avoid_radius: float, last_prop: GrabbableProp,
	travel_dir: Vector3 = Vector3.FORWARD, look_dir: Vector3 = Vector3.FORWARD, force_lights: bool = false
) -> Dictionary:
	var sw_res: Dictionary = pick_sabotage_switch(tree, nav_map, space, ghost_pos, players, base_exclude, avoid_pos, has_avoid, avoid_fresh, travel_dir, look_dir) if (w_lights > 0.01 or force_lights) else {"switch": null, "stand_pos": ghost_pos}
	if force_lights and sw_res["switch"] != null:
		return {"task": Task.SABOTAGE_LIGHT, "target_pos": sw_res["stand_pos"], "switch": sw_res["switch"], "prop": null}
	var pr_res: Dictionary = pick_mischief_prop(tree, nav_map, space, ghost_pos, players, base_exclude, avoid_pos, has_avoid, avoid_radius, last_prop, travel_dir, look_dir) if w_throw > 0.01 else {"prop": null, "stand_pos": ghost_pos}
	var eff_hide: float = maxf(0.0, w_hide)
	var eff_lights: float = (maxf(0.0, w_lights) * 1.65) if sw_res["switch"] != null else 0.0
	var eff_throw: float = maxf(0.0, w_throw) if pr_res["prop"] != null else 0.0
	var sum_w: float = eff_hide + eff_lights + eff_throw
	if sum_w > 0.001:
		var roll: float = randf() * sum_w
		if roll < eff_lights:
			return {"task": Task.SABOTAGE_LIGHT, "target_pos": sw_res["stand_pos"], "switch": sw_res["switch"], "prop": null}
		if roll < eff_lights + eff_throw:
			return {"task": Task.THROW_PROP, "target_pos": pr_res["stand_pos"], "switch": null, "prop": pr_res["prop"]}

	var hide_pt: Vector3 = GhostStealthSense.pick_dark_cover_escape(tree, space, ghost_pos, players, base_exclude, env, lights, lit_threshold, avoid_pos, has_avoid, travel_dir, look_dir)
	return {"task": Task.HIDE_WAIT, "target_pos": hide_pt, "switch": null, "prop": null}


static func try_angry_trail_sabotage(
	angry: bool, has_mem: bool, direct_sense: bool, sensed_dist: float, creep_dist: float, min_lights: int, streak: int,
	mem_fresh: bool, tree: SceneTree, nav_map: RID, space: PhysicsDirectSpaceState3D, ghost_pos: Vector3,
	players: Array[PlayerController], base_exclude: Array[RID], avoid_pos: Vector3, travel_dir: Vector3, look_dir: Vector3
) -> Dictionary:
	if not angry or not has_mem or streak >= 2 or (direct_sense and sensed_dist <= creep_dist) or count_active_light_switches(tree) < min_lights:
		return {"switch": null, "stand_pos": ghost_pos}
	return pick_sabotage_switch(tree, nav_map, space, ghost_pos, players, base_exclude, avoid_pos, has_mem, mem_fresh, travel_dir, look_dir)


static func check_ambient_sound_interrupt(
	has_mem: bool, mem_age: float, is_sabotaging: bool, direct_sense: bool, sensed_dist: float, creep_dist: float, angry: bool, wake_dist: float
) -> int:
	if not has_mem or mem_age > 0.35: return 0
	if is_sabotaging:
		return (2 if angry else 1) if ((direct_sense and sensed_dist <= creep_dist * 0.75) or sensed_dist <= 4.2) else 0
	if angry: return 3
	return 1 if (sensed_dist <= wake_dist and (direct_sense or sensed_dist <= 4.5)) else 0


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
	var best_dir: Vector3 = base_dir; var best_clear: float = -1.0
	var origin: Vector3 = prop.global_position + Vector3(0.0, 0.25, 0.0); var excl: Array[RID] = [prop.get_rid()]
	for deg: float in [0.0, 52.0, -52.0, 108.0, -108.0, 165.0]:
		var cand: Vector3 = base_dir.rotated(Vector3.UP, deg_to_rad(deg + randf_range(-14.0, 14.0)))
		var clear_d: float = 4.2
		if space != null:
			var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + cand * 4.2, 1, excl))
			if not hit.is_empty(): clear_d = origin.distance_to(Vector3(hit["position"]))
		if clear_d > best_clear: best_clear = clear_d; best_dir = cand
	prop.fling_by_ghost(best_dir * fling_speed + Vector3(0.0, randf_range(2.2, 3.6), 0.0), Vector3(randf_range(-8.5, 8.5), randf_range(-10.5, 10.5), randf_range(-8.5, 8.5)))


static func execute_switch_sabotage(body: CharacterBody3D, navigator: GhostNavigator, visual_rig: GhostVisualRig, sw: WallSwitch) -> void:
	navigator.face_towards(body, sw.global_position, 1.0)
	if visual_rig: visual_rig.play_attack_swing()
	sw.interact(true)


static func execute_prop_mischief(tree: SceneTree, body: CharacterBody3D, navigator: GhostNavigator, visual_rig: GhostVisualRig, prop: GrabbableProp, space: PhysicsDirectSpaceState3D, fling_speed: float) -> void:
	var p_origin: Vector3 = prop.global_position
	navigator.face_towards(body, p_origin, 1.0)
	fling_prop_noisily(prop, body.global_position, space, fling_speed)
	# Scatter one adjacent crate in the stack/cluster if present for an unmistakable multi-box crash!
	if tree != null:
		for node in tree.get_nodes_in_group("grabbable_props"):
			if node is GrabbableProp and node != prop and is_instance_valid(node):
				var extra := node as GrabbableProp
				if extra.can_be_flung_by_ghost() and extra.global_position.distance_to(p_origin) <= 1.85:
					fling_prop_noisily(extra, body.global_position, space, fling_speed * 0.82)
					break
	if visual_rig:
		visual_rig.play_attack_swing()
		visual_rig.play_laugh(randf_range(0.94, 1.08))


static func apply_close_encounter(
	body: CharacterBody3D, navigator: GhostNavigator, visual_rig: GhostVisualRig, victim: PlayerController,
	anger: float, attack_thresh: float, kb_speed: float, up_boost: float, post_attack_drop: float, post_scare_drop: float
) -> float:
	if victim == null: return anger
	navigator.face_towards(body, victim.global_position, 1.0)
	if anger >= attack_thresh:
		var push := Vector3(victim.global_position.x - body.global_position.x, 0.0, victim.global_position.z - body.global_position.z).normalized()
		if push.length_squared() < 0.01: push = -body.global_basis.z.normalized()
		victim.receive_ghost_hit(push * kb_speed + Vector3(0.0, up_boost, 0.0), 1.0)
		if visual_rig: visual_rig.play_attack_swing(); visual_rig.play_growl(0.86)
		return maxf(0.0, anger - post_attack_drop)
	victim.apply_camera_jolt(6.0, 7.6 * (-1.0 if fmod(float(Time.get_ticks_msec()), 2.0) < 1.0 else 1.0))
	if visual_rig: visual_rig.play_attack_swing(); visual_rig.play_growl(1.18)
	return maxf(0.0, anger - post_scare_drop)
