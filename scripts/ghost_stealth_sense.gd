class_name GhostStealthSense
extends RefCounted


static func get_active_players(tree: SceneTree) -> Array[PlayerController]:
	var out: Array[PlayerController] = []
	if tree == null: return out
	for node in tree.get_nodes_in_group("players"):
		if node is PlayerController and is_instance_valid(node):
			out.append(node as PlayerController)
	return out


static func pick_closest_player(players: Array[PlayerController], from_pos: Vector3) -> PlayerController:
	var best: PlayerController = null
	var best_d: float = INF
	for p: PlayerController in players:
		var d: float = from_pos.distance_to(p.global_position)
		if d < best_d:
			best_d = d; best = p
	return best


static func get_player_look_flat(player: PlayerController) -> Vector3:
	var raw: Vector3 = -player.camera.global_basis.z if player.camera != null else -player.global_basis.z
	var flat := Vector3(raw.x, 0.0, raw.z)
	return flat.normalized() if flat.length_squared() > 0.0001 else Vector3.FORWARD


static func collect_scene_lights(root: Node, ignore_subtree: Node) -> Array[Light3D]:
	var out: Array[Light3D] = []
	if root == null: return out
	for child in root.find_children("*", "Light3D", true, false):
		if child is Light3D and (ignore_subtree == null or (child != ignore_subtree and not ignore_subtree.is_ancestor_of(child))):
			out.append(child as Light3D)
	return out


static func player_carries_active_light(player: PlayerController) -> bool:
	if player == null: return false
	for child in player.find_children("*", "Light3D", true, false):
		if child is Light3D and (child as Light3D).is_visible_in_tree() and (child as Light3D).light_energy > 0.15:
			return true
	return false


static func sense_player_stimulus(
	players: Array[PlayerController], space: PhysicsDirectSpaceState3D, nav_map: RID, ghost_pos: Vector3, ghost_rid: RID,
	env: Environment, lights: Array[Light3D], lit_threshold: float, vision_range: float, dark_vision_range: float,
	walk_hear_r: float, sprint_hear_r: float
) -> Dictionary:
	var out := {"detected": false, "direct": false, "player": null, "pos": ghost_pos, "dist": INF}
	if space == null: return out
	var ghost_eye: Vector3 = ghost_pos + Vector3(0.0, 1.45, 0.0)
	for p: PlayerController in players:
		var d: float = Vector2(p.global_position.x - ghost_pos.x, p.global_position.z - ghost_pos.z).length()
		var excl: Array[RID] = [ghost_rid, p.get_rid()]
		var has_los: bool = d <= vision_range and GhostTacticalSpot.has_clear_los(space, ghost_eye, p.get_eye_global_position(), excl)
		if has_los:
			var p_lit: bool = d <= dark_vision_range or player_carries_active_light(p) or sample_illumination(env, lights, space, p.global_position + Vector3(0.0, 1.1, 0.0), excl) >= lit_threshold * 0.65
			if p_lit and d < float(out["dist"]):
				out = {"detected": true, "direct": true, "player": p, "pos": p.global_position, "dist": d}
				continue
		var noise_r: float = p.get_movement_noise_radius(walk_hear_r, sprint_hear_r)
		var eff_r: float = noise_r * (1.0 if has_los else 0.72)
		if eff_r > 0.1 and d <= eff_r and (not bool(out["direct"]) and d < float(out["dist"])):
			var heard_pos: Vector3 = p.global_position
			if not has_los:
				heard_pos += Vector3(randf_range(-1.1, 1.1), 0.0, randf_range(-1.1, 1.1))
				if nav_map.is_valid(): heard_pos = NavigationServer3D.map_get_closest_point(nav_map, heard_pos)
			out = {"detected": true, "direct": has_los, "player": p, "pos": heard_pos, "dist": d}
	return out


static func resolve_stimulus_look(stim: Dictionary, fallback_look: Vector3) -> Vector3:
	var p: PlayerController = stim["player"] as PlayerController
	if p == null: return fallback_look
	if bool(stim["direct"]): return get_player_look_flat(p)
	var v_flat := Vector3(p.velocity.x, 0.0, p.velocity.z)
	return v_flat.normalized() if v_flat.length_squared() > 0.25 else fallback_look


static func is_hit_by_camera_shot(
	space: PhysicsDirectSpaceState3D, ghost_pos: Vector3, ghost_rid: RID,
	shot_cam: Camera3D, used_flash: bool, max_range: float, cam_flash_angle: float, extra_exclude: Array[RID]
) -> bool:
	if shot_cam == null or space == null: return false
	var chest: Vector3 = ghost_pos + Vector3(0.0, 1.18, 0.0)
	var dist: float = shot_cam.global_position.distance_to(chest)
	var local_pt: Vector3 = shot_cam.global_transform.affine_inverse() * chest
	if dist > max_range or dist < 0.15 or local_pt.z >= -0.05: return false
	if used_flash:
		if (-shot_cam.global_basis.z.normalized()).dot((chest - shot_cam.global_position) / dist) < cos(deg_to_rad(maxf(cam_flash_angle * 0.5, shot_cam.fov * 0.62))):
			return false
	else:
		var tan_v: float = tan(deg_to_rad(shot_cam.fov * 0.5))
		if absf(local_pt.x / (-local_pt.z * tan_v * (4.0 / 3.0))) > 0.88 or absf(local_pt.y / (-local_pt.z * tan_v)) > 0.88:
			return false
	var excl: Array[RID] = extra_exclude.duplicate()
	if not excl.has(ghost_rid): excl.append(ghost_rid)
	return GhostTacticalSpot.has_clear_los(space, shot_cam.global_position, chest, excl)


static func sample_illumination(env: Environment, lights: Array[Light3D], space: PhysicsDirectSpaceState3D, world_pos: Vector3, exclude_rids: Array[RID]) -> float:
	var total: float = 0.02
	if env != null:
		var ac: Color = env.ambient_light_color
		total = env.ambient_light_energy * (ac.r * 0.2126 + ac.g * 0.7152 + ac.b * 0.0722) * 0.42
	if space == null: return total
	for light: Light3D in lights:
		if not is_instance_valid(light) or not light.is_visible_in_tree() or light.light_energy <= 0.01: continue
		if light is OmniLight3D:
			var omni := light as OmniLight3D
			var d: float = omni.global_position.distance_to(world_pos)
			if d >= omni.omni_range: continue
			var contrib: float = omni.light_energy * pow(clampf(1.0 - d / maxf(0.1, omni.omni_range), 0.0, 1.0), maxf(0.45, omni.omni_attenuation))
			if contrib > 0.05 and GhostTacticalSpot.has_clear_los(space, omni.global_position, world_pos, exclude_rids): total += contrib
		elif light is SpotLight3D:
			var spot := light as SpotLight3D
			var d: float = spot.global_position.distance_to(world_pos)
			if d >= spot.spot_range or d < 0.05: continue
			var cos_a: float = (-spot.global_basis.z.normalized()).dot((world_pos - spot.global_position) / d)
			var cos_lim: float = cos(deg_to_rad(spot.spot_angle * 0.5))
			if cos_a <= cos_lim: continue
			var rim: float = clampf((cos_a - cos_lim) / maxf(0.02, 1.0 - cos_lim), 0.0, 1.0)
			var contrib: float = spot.light_energy * pow(clampf(1.0 - d / maxf(0.1, spot.spot_range), 0.0, 1.0), maxf(0.45, spot.spot_attenuation)) * sqrt(rim)
			if contrib > 0.05 and GhostTacticalSpot.has_clear_los(space, spot.global_position, world_pos, exclude_rids): total += contrib
	return total


static func evaluate_player_sight(players: Array[PlayerController], space: PhysicsDirectSpaceState3D, ghost_pos: Vector3, base_exclude: Array[RID], fov_margin_deg: float, max_range: float) -> Dictionary:
	var res := {"watched": false, "min_dist": INF, "watcher": null}
	if space == null: return res
	var chest: Vector3 = ghost_pos + Vector3(0.0, 1.18, 0.0)
	var head: Vector3 = ghost_pos + Vector3(0.0, 1.58, 0.0)
	for p: PlayerController in players:
		var eye: Vector3 = p.get_eye_global_position()
		var d: float = eye.distance_to(chest)
		if d > max_range or d < 0.08: continue
		var cam_fwd: Vector3 = (-p.camera.global_basis.z.normalized()) if p.camera != null else (-p.global_basis.z.normalized())
		var fov_deg: float = p.camera.fov if p.camera != null else 75.0
		if cam_fwd.dot((chest - eye) / d) < cos(deg_to_rad(clampf(fov_deg * 0.68 + fov_margin_deg, 28.0, 84.0))): continue
		var excl: Array[RID] = base_exclude.duplicate()
		if not excl.has(p.get_rid()): excl.append(p.get_rid())
		if (GhostTacticalSpot.has_clear_los(space, eye, chest, excl) or GhostTacticalSpot.has_clear_los(space, eye, head, excl)) and d < float(res["min_dist"]):
			res["watched"] = true; res["min_dist"] = d; res["watcher"] = p
	return res


static func is_point_exposed_to_players(players: Array[PlayerController], space: PhysicsDirectSpaceState3D, pt: Vector3, base_exclude: Array[RID], env: Environment, lights: Array[Light3D], lit_threshold: float, dark_close_range: float) -> bool:
	var sight: Dictionary = evaluate_player_sight(players, space, pt, base_exclude, 4.0, 22.0)
	if not bool(sight["watched"]): return false
	if float(sight["min_dist"]) <= dark_close_range: return true
	return sample_illumination(env, lights, space, pt + Vector3(0.0, 1.18, 0.0), base_exclude) >= lit_threshold


static func pick_sightline_safe_flank(
	tree: SceneTree, nav_map: RID, space: PhysicsDirectSpaceState3D, ghost_pos: Vector3, anchor_pos: Vector3, look_f: Vector3,
	players: Array[PlayerController], base_exclude: Array[RID], env: Environment, lights: Array[Light3D], lit_threshold: float, flank_radius: float
) -> Vector3:
	var excl: Array[RID] = base_exclude.duplicate()
	for p: PlayerController in players:
		if not excl.has(p.get_rid()): excl.append(p.get_rid())
	var raw_pts: Array[Vector3] = []
	for node in tree.get_nodes_in_group("ghost_tactical_spots"):
		if node is GhostTacticalSpot and is_instance_valid(node): raw_pts.append((node as Node3D).global_position)
	for deg: float in [180.0, 138.0, -138.0, 104.0, -104.0]:
		var sample: Vector3 = anchor_pos + look_f.rotated(Vector3.UP, deg_to_rad(deg)) * flank_radius
		raw_pts.append(NavigationServer3D.map_get_closest_point(nav_map, sample) if nav_map.is_valid() else sample)

	var top_pts: Array[Vector3] = []; var top_scores: Array[float] = []
	for pt: Vector3 in raw_pts:
		var p_dist: float = anchor_pos.distance_to(pt)
		if p_dist < 2.4 or p_dist > 30.0: continue
		var rearness: float = -look_f.dot(Vector3(pt.x - anchor_pos.x, 0.0, pt.z - anchor_pos.z).normalized())
		var exposed: bool = is_point_exposed_to_players(players, space, pt, excl, env, lights, lit_threshold, 3.6)
		var illum: float = sample_illumination(env, lights, space, pt + Vector3(0.0, 1.18, 0.0), excl)
		var sc: float = rearness * 46.0 - absf(p_dist - flank_radius) * 2.8 - ghost_pos.distance_to(pt) * 0.55 + (-75.0 if exposed else (28.0 if illum < lit_threshold else 6.0))
		if rearness < -0.15: sc -= 55.0
		_insert_top_candidate(top_pts, top_scores, pt, sc, 5)

	var best_pt: Vector3 = top_pts[0] if not top_pts.is_empty() else (anchor_pos - look_f * 3.5)
	var best_final: float = -INF
	for i in range(top_pts.size()):
		var cand: Vector3 = top_pts[i]; var final_sc: float = top_scores[i]
		if nav_map.is_valid():
			var path: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, ghost_pos, cand, true)
			if path.size() >= 2:
				if path[path.size() - 1].distance_to(cand) > 2.2: final_sc -= 120.0
				var plen: float = 0.0
				for k in range(1, path.size()): plen += path[k - 1].distance_to(path[k])
				final_sc -= plen * 0.85
				for frac: float in [0.24, 0.50, 0.76]:
					var mid_pt: Vector3 = point_along_path(path, plen * frac)
					if is_point_exposed_to_players(players, space, mid_pt, excl, env, lights, lit_threshold, 3.8): final_sc -= 88.0
					var rel_m := Vector3(mid_pt.x - anchor_pos.x, 0.0, mid_pt.z - anchor_pos.z)
					if rel_m.length() < 16.0 and rel_m.length() > 0.4 and look_f.dot(rel_m.normalized()) > 0.18: final_sc -= 95.0
		if final_sc > best_final: best_final = final_sc; best_pt = cand
	return best_pt


static func pick_dark_cover_escape(
	tree: SceneTree, space: PhysicsDirectSpaceState3D, ghost_pos: Vector3, players: Array[PlayerController], base_exclude: Array[RID],
	env: Environment, lights: Array[Light3D], lit_threshold: float, avoid_pos: Vector3 = Vector3.ZERO, has_avoid: bool = false,
	travel_dir: Vector3 = Vector3.FORWARD, look_dir: Vector3 = Vector3.FORWARD
) -> Vector3:
	var excl: Array[RID] = base_exclude.duplicate()
	for p: PlayerController in players:
		if not excl.has(p.get_rid()): excl.append(p.get_rid())
	var ref_pos: Vector3 = avoid_pos if has_avoid else (pick_closest_player(players, ghost_pos).global_position if not players.is_empty() else ghost_pos)
	var to_ref: Vector3 = Vector3(ref_pos.x - ghost_pos.x, 0.0, ref_pos.z - ghost_pos.z).normalized()
	var best_pt: Vector3 = ghost_pos; var best_sc: float = -INF
	for node in tree.get_nodes_in_group("ghost_tactical_spots"):
		if not (node is GhostTacticalSpot) or not is_instance_valid(node): continue
		var spot := node as GhostTacticalSpot
		var pt: Vector3 = spot.global_position
		var g_dist: float = ghost_pos.distance_to(pt)
		if g_dist < 2.5: continue
		var occluded: bool = not bool(evaluate_player_sight(players, space, pt, excl, 6.0, 26.0)["watched"])
		var illum: float = sample_illumination(env, lights, space, pt + Vector3(0.0, 1.18, 0.0), excl)
		var r_dist: float = Vector2(ref_pos.x - pt.x, ref_pos.z - pt.z).length()
		var sc: float = (68.0 if occluded else -45.0) + (28.0 if illum < lit_threshold else -12.0) + clampf(r_dist * 2.1, 0.0, 44.0) - g_dist * 0.75 + randf_range(-3.0, 3.0)
		if has_avoid:
			if r_dist < 14.0: sc -= (14.0 - r_dist) * 5.5
			sc -= GhostCircleRouter.forward_cone_penalty(pt, ref_pos, travel_dir, look_dir) * 0.75
		if spot.spot_type == GhostTacticalSpot.SpotType.HIDING_COVER: sc += 14.0
		if to_ref.length_squared() > 0.1 and Vector3(pt.x - ghost_pos.x, 0.0, pt.z - ghost_pos.z).normalized().dot(to_ref) > 0.78: sc -= 46.0
		if sc > best_sc: best_sc = sc; best_pt = pt
	return best_pt


static func _insert_top_candidate(pts: Array[Vector3], scores: Array[float], pt: Vector3, sc: float, cap: int) -> void:
	var idx: int = pts.size()
	for i in range(scores.size()):
		if sc > scores[i]: idx = i; break
	if idx < cap:
		pts.insert(idx, pt); scores.insert(idx, sc)
		if pts.size() > cap: pts.resize(cap); scores.resize(cap)


static func point_along_path(path: PackedVector3Array, target_d: float) -> Vector3:
	var acc: float = 0.0
	for i in range(1, path.size()):
		var seg: float = path[i - 1].distance_to(path[i])
		if acc + seg >= target_d and seg > 0.001: return path[i - 1].lerp(path[i], (target_d - acc) / seg)
		acc += seg
	return path[path.size() - 1]
