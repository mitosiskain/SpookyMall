class_name GhostTacticalSpot
extends Marker3D

enum SpotType {
	PATROL = 0,
	HIDING_COVER = 1,
	CHOKEPOINT_AMBUSH = 2,
}

@export_group("Tactical Spot")
@export var spot_type: SpotType = SpotType.PATROL
@export_range(1.2, 8.0, 0.2, "suffix:m") var ambush_trigger_radius: float = 3.4
@export var hide_editor_marker_in_game: bool = true

@onready var editor_marker_root: Node3D = get_node_or_null("EditorMarkerRoot") as Node3D


func _ready() -> void:
	add_to_group("ghost_tactical_spots")
	if hide_editor_marker_in_game and editor_marker_root != null:
		editor_marker_root.visible = false


static func has_clear_los(space: PhysicsDirectSpaceState3D, from_pos: Vector3, to_pos: Vector3, exclude_rids: Array[RID] = []) -> bool:
	if space == null:
		return false
	var query := PhysicsRayQueryParameters3D.create(from_pos, to_pos, 1, exclude_rids)
	return space.intersect_ray(query).is_empty()


static func get_spots_of_type(tree: SceneTree, desired_type: SpotType) -> Array[GhostTacticalSpot]:
	var out: Array[GhostTacticalSpot] = []
	if tree == null:
		return out
	for node in tree.get_nodes_in_group("ghost_tactical_spots"):
		if node is GhostTacticalSpot and is_instance_valid(node) and (node as GhostTacticalSpot).spot_type == desired_type:
			out.append(node as GhostTacticalSpot)
	return out


static func pick_next_patrol(tree: SceneTree, current_index: int) -> Dictionary:
	var spots: Array[GhostTacticalSpot] = get_spots_of_type(tree, SpotType.PATROL)
	if spots.is_empty():
		return {"spot": null, "index": 0}
	var next_idx: int = posmod(current_index + 1, spots.size())
	return {"spot": spots[next_idx], "index": next_idx}


static func pick_best_hide_spot(
	tree: SceneTree,
	space: PhysicsDirectSpaceState3D,
	ghost_pos: Vector3,
	player_eye: Vector3,
	exclude_rids: Array[RID]
) -> GhostTacticalSpot:
	var candidates: Array[GhostTacticalSpot] = get_spots_of_type(tree, SpotType.HIDING_COVER)
	if candidates.is_empty():
		candidates = get_spots_of_type(tree, SpotType.CHOKEPOINT_AMBUSH)
	var best: GhostTacticalSpot = null
	var best_score: float = -INF
	var player_flat := Vector3(player_eye.x, ghost_pos.y, player_eye.z)
	var to_player: Vector3 = (player_flat - ghost_pos).normalized()

	for spot in candidates:
		var spot_pos: Vector3 = spot.global_position
		var spot_eye: Vector3 = spot_pos + Vector3(0.0, 1.25, 0.0)
		var occluded: bool = not has_clear_los(space, player_eye, spot_eye, exclude_rids)
		var p_dist: float = player_flat.distance_to(spot_pos)
		var g_dist: float = ghost_pos.distance_to(spot_pos)
		var score: float = (55.0 if occluded else -30.0) + clampf(p_dist * 2.5, 0.0, 32.0) - g_dist * 1.1
		if g_dist > 0.5 and (spot_pos - ghost_pos).normalized().dot(to_player) > 0.65:
			score -= 28.0
		if score > best_score:
			best_score = score
			best = spot
	return best


static func pick_best_ambush_spot(
	tree: SceneTree,
	space: PhysicsDirectSpaceState3D,
	ghost_pos: Vector3,
	player_pos: Vector3,
	player_vel: Vector3,
	player_eye: Vector3,
	exclude_rids: Array[RID]
) -> GhostTacticalSpot:
	var candidates: Array[GhostTacticalSpot] = get_spots_of_type(tree, SpotType.CHOKEPOINT_AMBUSH)
	for cover in get_spots_of_type(tree, SpotType.HIDING_COVER):
		candidates.append(cover)
	var best: GhostTacticalSpot = null
	var best_score: float = -INF
	var has_vel: bool = Vector2(player_vel.x, player_vel.z).length_squared() > 0.25
	var vel_dir: Vector3 = Vector3(player_vel.x, 0.0, player_vel.z).normalized() if has_vel else Vector3.ZERO
	var to_player: Vector3 = (player_pos - ghost_pos).normalized()

	for spot in candidates:
		var spot_pos: Vector3 = spot.global_position
		var spot_eye: Vector3 = spot_pos + Vector3(0.0, 1.25, 0.0)
		var occluded: bool = not has_clear_los(space, player_eye, spot_eye, exclude_rids)
		var p_dist: float = player_pos.distance_to(spot_pos)
		var g_dist: float = ghost_pos.distance_to(spot_pos)
		var score: float = 0.0 if spot.spot_type == SpotType.CHOKEPOINT_AMBUSH else -8.0
		score += 62.0 if occluded else -40.0
		if p_dist < 2.6:
			score -= 60.0
		score -= absf(p_dist - 6.2) * 2.6 + g_dist * 1.55
		if has_vel and p_dist > 0.5:
			score += vel_dir.dot((spot_pos - player_pos).normalized()) * 22.0
		if g_dist > 0.5 and (spot_pos - ghost_pos).normalized().dot(to_player) > 0.65:
			score -= 26.0
		if score > best_score:
			best_score = score
			best = spot
	return best


static func pick_flank_detour(
	tree: SceneTree,
	nav_map: RID,
	ghost_pos: Vector3,
	blocked_door: Node3D,
	goal_pos: Vector3
) -> Vector3:
	if tree == null or blocked_door == null:
		return goal_pos
	var blocked_pos: Vector3 = blocked_door.global_position
	var blocked_n := Vector3(blocked_door.global_basis.z.x, 0.0, blocked_door.global_basis.z.z).normalized()
	var ghost_side: float = 1.0 if (ghost_pos - blocked_pos).dot(blocked_n) >= 0.0 else -1.0
	var world_inward: Vector3 = -blocked_n * ghost_side

	var best_door_pt: Vector3 = Vector3.ZERO
	var best_door_cost: float = INF
	for node in tree.get_nodes_in_group("hinged_doors"):
		if not (node is HingedDoor) or node == blocked_door:
			continue
		var other := node as HingedDoor
		if other.is_locked and other.blocks_ghosts_when_locked:
			continue
		var along := Vector3(other.global_position.x - blocked_pos.x, 0.0, other.global_position.z - blocked_pos.z)
		if along.length() < 1.5:
			continue
		var candidate: Vector3 = other.global_position + along.normalized() * 1.65 + world_inward * 0.95
		if nav_map.is_valid():
			candidate = NavigationServer3D.map_get_closest_point(nav_map, candidate)
		var cost: float = ghost_pos.distance_to(other.global_position) + candidate.distance_to(goal_pos)
		if cost < best_door_cost:
			best_door_cost = cost
			best_door_pt = candidate
	if best_door_cost < INF:
		return best_door_pt

	var best_pt: Vector3 = goal_pos
	var best_score: float = -INF
	for node in tree.get_nodes_in_group("ghost_tactical_spots"):
		if not (node is GhostTacticalSpot) or not is_instance_valid(node):
			continue
		var pt: Vector3 = (node as Node3D).global_position
		var dist_from_block: float = pt.distance_to(blocked_pos)
		if dist_from_block < 5.0:
			continue
		var score: float = dist_from_block * 0.8 - pt.distance_to(goal_pos) * 1.4
		if score > best_score:
			best_score = score
			best_pt = pt
	return best_pt
