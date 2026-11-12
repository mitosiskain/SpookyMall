class_name PhotoSubject
extends Marker3D

@export_group("Photo Subject")
@export var subject_id: String = "paradise_beach"
@export var subject_title: String = "Paradise Beach"
@export_range(0.5, 25.0, 0.5, "suffix:m") var max_capture_distance: float = 8.5
## True for self-lit or spotlighted displays (like posters) that blow out if blasted up close with Flash ON.
@export var already_lit_subject: bool = false
@export_range(0.0, 15.0, 0.25, "suffix:m") var flash_washout_distance: float = 4.2
## Used as fallback hint when testing in --headless mode where GPU luminance isn't rendered.
@export var unlit_dark_zone_hint: bool = false


func _ready() -> void:
	add_to_group("photo_subjects")


static func evaluate_shot(cam: Camera3D, tree: SceneTree, img: Image, used_flash: bool, exclude_rids: Array[RID] = []) -> Dictionary:
	var result := {
		"subject_id": "",
		"subject_title": "",
		"exposure": "clear",
	}
	if cam == null or tree == null:
		return result

	var best_sub: PhotoSubject = null
	var best_dist: float = INF
	var best_center_err: float = INF
	var inv_cam: Transform3D = cam.global_transform.affine_inverse()
	var tan_v: float = tan(deg_to_rad(cam.fov * 0.5))
	var tan_h: float = tan_v * (4.0 / 3.0)
	var space: PhysicsDirectSpaceState3D = cam.get_world_3d().direct_space_state if cam.get_world_3d() else null

	for node in tree.get_nodes_in_group("photo_subjects"):
		if not (node is PhotoSubject) or not (node as Node3D).is_visible_in_tree():
			continue
		var sub := node as PhotoSubject
		var dist: float = cam.global_position.distance_to(sub.global_position)
		if dist > sub.max_capture_distance or dist < 0.15:
			continue
		var local_pt: Vector3 = inv_cam * sub.global_position
		if local_pt.z >= -0.08:
			continue
		var ndc_x: float = local_pt.x / (-local_pt.z * tan_h)
		var ndc_y: float = local_pt.y / (-local_pt.z * tan_v)
		if absf(ndc_x) > 0.82 or absf(ndc_y) > 0.82:
			continue
		if space != null and dist > 0.35:
			var dir: Vector3 = (sub.global_position - cam.global_position) / dist
			var query := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position + dir * (dist - 0.28))
			var sub_excl: Array[RID] = exclude_rids.duplicate()
			if sub.get_parent() is CollisionObject3D:
				sub_excl.append((sub.get_parent() as CollisionObject3D).get_rid())
			query.exclude = sub_excl
			if not space.intersect_ray(query).is_empty():
				continue
		var center_err: float = Vector2(ndc_x, ndc_y).length()
		if center_err < best_center_err:
			best_center_err = center_err
			best_sub = sub
			best_dist = dist

	if best_sub != null:
		result["subject_id"] = best_sub.subject_id
		result["subject_title"] = best_sub.subject_title
		if best_sub.already_lit_subject and used_flash and best_dist <= best_sub.flash_washout_distance:
			result["exposure"] = "washed_out"
			return result
		if DisplayServer.get_name() == "headless" and best_sub.unlit_dark_zone_hint and not used_flash:
			result["exposure"] = "too_dark"
			return result

	if DisplayServer.get_name() != "headless" and img != null and not img.is_empty():
		var w: int = img.get_width()
		var h: int = img.get_height()
		var luma_sum: float = 0.0
		var blown_count: int = 0
		var samples: int = 0
		for gx in range(8):
			for gy in range(6):
				var px: int = clampi(int(lerpf(w * 0.2, w * 0.8, float(gx) / 7.0)), 0, w - 1)
				var py: int = clampi(int(lerpf(h * 0.2, h * 0.8, float(gy) / 5.0)), 0, h - 1)
				var c: Color = img.get_pixel(px, py)
				var luma: float = c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
				luma_sum += luma
				if luma > 0.88:
					blown_count += 1
				samples += 1
		if samples > 0:
			var mean_luma: float = luma_sum / float(samples)
			var blown_ratio: float = float(blown_count) / float(samples)
			if blown_ratio > 0.46 or mean_luma > 0.84:
				result["exposure"] = "washed_out"
			elif mean_luma < 0.042:
				result["exposure"] = "too_dark"

	return result
