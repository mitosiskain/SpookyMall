class_name PlanarMirror
extends Node3D

@export_group("Mirror Setup")
@export var starts_covered: bool = true
@export var mirror_size: Vector2 = Vector2(1.45, 2.15)
@export_range(256, 2048, 64) var resolution_height: int = 896
@export_range(1, 20, 1) var mirror_only_visual_layer: int = 2
@export_range(1, 20, 1) var mirror_surface_visual_layer: int = 3
@export_range(2.0, 40.0, 0.5, "suffix:m") var max_render_distance: float = 16.0
@export_range(0.0, 0.08, 0.005, "suffix:m") var near_clip_bias: float = 0.01
@export var enable_occlusion_culling: bool = true

@export_group("Glass Appearance")
@export var mirror_tint: Color = Color(0.95, 0.97, 0.96, 1.0)
@export_range(0.5, 2.0, 0.02) var reflection_brightness: float = 1.08
@export_range(0.0, 1.0, 0.02) var edge_vignette: float = 0.24
@export_range(0.0, 0.5, 0.01) var dust_amount: float = 0.065

@onready var mirror_surface: MeshInstance3D = $MirrorSurface
@onready var mirror_viewport: SubViewport = $MirrorViewport
@onready var mirror_camera: Camera3D = $MirrorViewport/MirrorCamera
@onready var mirror_cloth: MirrorCloth = get_node_or_null("MirrorCloth") as MirrorCloth
@onready var frame_body: StaticBody3D = get_node_or_null("FrameBody") as StaticBody3D

var is_actively_rendering: bool = false

var _mirror_shader_mat: ShaderMaterial = null
var _occlusion_rids: Array[RID] = []


func _ready() -> void:
	# Run after PlayerController camera updates so reflections never lag by a frame.
	process_priority = 50
	if mirror_cloth != null:
		mirror_cloth.set_covered_immediately(starts_covered)
	_configure_viewport_and_surface()
	_cache_self_rids()


func _process(_delta: float) -> void:
	var main_cam: Camera3D = get_viewport().get_camera_3d()
	if main_cam == null or mirror_viewport == null or mirror_camera == null or mirror_surface == null:
		return

	_ensure_main_camera_hides_mirror_only_layer(main_cam)

	if mirror_cloth != null and mirror_cloth.is_fully_covering():
		_set_viewport_active(false)
		return

	var surf_xform: Transform3D = mirror_surface.global_transform
	var mirror_center: Vector3 = surf_xform.origin
	var right_axis: Vector3 = surf_xform.basis.x.normalized()
	var up_axis: Vector3 = surf_xform.basis.y.normalized()
	var normal_axis: Vector3 = surf_xform.basis.z.normalized()

	var cam_pos: Vector3 = main_cam.global_position
	var to_cam: Vector3 = cam_pos - mirror_center
	var plane_dist: float = to_cam.dot(normal_axis)

	if plane_dist <= 0.015 or to_cam.length() > max_render_distance:
		_set_viewport_active(false)
		return

	if not _is_mirror_in_camera_frustum(main_cam, mirror_center, right_axis, up_axis):
		_set_viewport_active(false)
		return

	if enable_occlusion_culling and not _has_line_of_sight(main_cam, mirror_center, right_axis, normal_axis):
		_set_viewport_active(false)
		return

	_set_viewport_active(true)

	# Virtual camera mirrored across the mirror plane, looking out along +normal_axis.
	var reflected_pos: Vector3 = cam_pos - normal_axis * (2.0 * plane_dist)
	var cam_x: Vector3 = -right_axis
	var cam_y: Vector3 = up_axis
	var cam_z: Vector3 = -normal_axis
	mirror_camera.global_transform = Transform3D(Basis(cam_x, cam_y, cam_z).orthonormalized(), reflected_pos)

	# Off-axis frustum matching the exact mirror rectangle at the mirror plane (clips everything behind mirror).
	var rel: Vector3 = mirror_center - reflected_pos
	var off_x: float = rel.dot(cam_x)
	var off_y: float = rel.dot(cam_y)
	var z_near_exact: float = maxf(0.02, plane_dist + near_clip_bias)
	var z_near: float = maxf(0.05, z_near_exact)
	var near_scale: float = z_near / maxf(plane_dist, 0.001)
	var z_far: float = maxf(z_near + 25.0, main_cam.far)

	mirror_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	mirror_camera.set_frustum(
		mirror_size.y * near_scale,
		Vector2(off_x, off_y) * near_scale,
		z_near,
		z_far
	)


func get_mirror_center_global() -> Vector3:
	return mirror_surface.global_position if mirror_surface != null else global_position


func get_mirror_normal_global() -> Vector3:
	return mirror_surface.global_basis.z.normalized() if mirror_surface != null else global_basis.z.normalized()


func get_mirror_right_global() -> Vector3:
	return mirror_surface.global_basis.x.normalized() if mirror_surface != null else global_basis.x.normalized()


func _set_viewport_active(active: bool) -> void:
	is_actively_rendering = active
	mirror_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED


func _is_mirror_in_camera_frustum(cam: Camera3D, center: Vector3, right_axis: Vector3, up_axis: Vector3) -> bool:
	var hw: float = mirror_size.x * 0.52
	var hh: float = mirror_size.y * 0.52
	var samples: Array[Vector3] = [
		center,
		center - right_axis * hw + up_axis * hh,
		center + right_axis * hw + up_axis * hh,
		center - right_axis * hw - up_axis * hh,
		center + right_axis * hw - up_axis * hh,
	]
	for pt in samples:
		if cam.is_position_in_frustum(pt):
			return true
	# Close-up safeguard when player stands inches from the glass and all 4 corners straddle FOV edges.
	if cam.global_position.distance_to(center) < 2.2:
		var cam_fwd: Vector3 = -cam.global_basis.z.normalized()
		return cam_fwd.dot((center - cam.global_position).normalized()) > 0.05
	return false


func _has_line_of_sight(cam: Camera3D, center: Vector3, right_axis: Vector3, normal_axis: Vector3) -> bool:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space == null:
		return true
	var excl: Array[RID] = _occlusion_rids.duplicate()
	var player_node: Node = get_tree().get_first_node_in_group("players")
	if player_node is CollisionObject3D:
		excl.append((player_node as CollisionObject3D).get_rid())

	var hw: float = mirror_size.x * 0.42
	var target_pts: Array[Vector3] = [
		center + normal_axis * 0.04,
		center - right_axis * hw + normal_axis * 0.04,
		center + right_axis * hw + normal_axis * 0.04,
	]
	for pt in target_pts:
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, pt, 1, excl)
		var hit: Dictionary = space.intersect_ray(q)
		if hit.is_empty():
			return true
	return false


func _configure_viewport_and_surface() -> void:
	if mirror_surface != null:
		var quad := mirror_surface.mesh as QuadMesh
		if quad != null:
			quad.size = mirror_size
		mirror_surface.layers = 1 << (mirror_surface_visual_layer - 1)
		mirror_surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		var base_mat: Material = mirror_surface.get_active_material(0)
		if base_mat is ShaderMaterial:
			_mirror_shader_mat = (base_mat as ShaderMaterial).duplicate() as ShaderMaterial
			mirror_surface.material_override = _mirror_shader_mat

	if mirror_viewport != null:
		var aspect: float = mirror_size.x / maxf(mirror_size.y, 0.05)
		var vp_w: int = maxi(128, int(round(float(resolution_height) * aspect)))
		mirror_viewport.size = Vector2i(vp_w, resolution_height)
		if _mirror_shader_mat != null:
			_mirror_shader_mat.set_shader_parameter("reflection_tex", mirror_viewport.get_texture())
			_mirror_shader_mat.set_shader_parameter("mirror_tint", mirror_tint)
			_mirror_shader_mat.set_shader_parameter("reflection_brightness", reflection_brightness)
			_mirror_shader_mat.set_shader_parameter("edge_vignette", edge_vignette)
			_mirror_shader_mat.set_shader_parameter("dust_amount", dust_amount)

	if mirror_camera != null:
		# Render normal world (layer 1) + mirror-only entities & player body (layer 2), skip mirror surface layer (layer 3).
		var world_bit: int = 1
		var mirror_only_bit: int = 1 << (mirror_only_visual_layer - 1)
		mirror_camera.cull_mask = world_bit | mirror_only_bit


func _cache_self_rids() -> void:
	_occlusion_rids.clear()
	if frame_body != null:
		_occlusion_rids.append(frame_body.get_rid())
	if mirror_cloth != null:
		_occlusion_rids.append(mirror_cloth.get_rid())


func _ensure_main_camera_hides_mirror_only_layer(main_cam: Camera3D) -> void:
	var mirror_only_bit: int = 1 << (mirror_only_visual_layer - 1)
	if (main_cam.cull_mask & mirror_only_bit) != 0:
		main_cam.cull_mask &= ~mirror_only_bit
