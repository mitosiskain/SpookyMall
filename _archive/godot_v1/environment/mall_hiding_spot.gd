@tool
class_name MallHidingSpot
extends Node3D
## Refactored Physical 1st-Person Mall Hiding Spot & Manual Physics Door Actor.
## Per `Docs/MasterRefactoringGuide.md`:
## - Hiding is NEVER a "Press E/F to snap into a seat" toggle. Players remain in 1st-Person and physically
##   walk/crouch out of the ghost's Line of Sight (behind partition walls, inside the hanging clothes of a
##   `CircularClothingRack`, or inside a `FittingRoomBooth` / `ServiceUtilityCloset`).
## - Changing Room Booths (`FittingRoomBooth`, `SaunaWoodenBooth`, `ServiceUtilityCloset`) feature a manual
##   hinged `MallPhysicsDoor` operated with Empty Hands (`[Hold LMB + Drag Mouse]`) to swing open or pull shut!
## - `CircularClothingRack` populates 16 3D hanging garments (coats, jackets, dresses on hangers) around the
##   circular rail with a front entry gap and garment curtain colliders that block ghost Line-of-Sight raycasts.

signal player_entered_hiding(player: PlayerController, undetected: bool)
signal player_exited_hiding(player: PlayerController)
signal hiding_spot_compromised(player: PlayerController, reason: String)

# ==============================================================================
# 1. MANUAL HINGED PHYSICS DOOR (`MallPhysicsDoor`)
#    Operated in Empty Hands by holding [LMB] (`primary_use`) and dragging the mouse!
# ==============================================================================
class MallPhysicsDoor extends Node3D:
	signal door_angle_changed(new_angle_deg: float, is_closed: bool)
	signal door_unlatched()

	var parent_hiding_spot: MallHidingSpot = null
	var door_angle_deg: float = 74.0
	var min_angle_deg: float = 0.0
	var max_angle_deg: float = 108.0
	var angular_velocity_deg: float = 0.0
	var angular_damping: float = 185.0
	## Mouse-drag sensitivity for opening/closing the door (tuned down 5x from 15.5 -> 3.1 for controlled playtesting; ready for future Options UI).
	var door_drag_sensitivity: float = 3.1
	var is_locked: bool = false
	var is_being_grabbed: bool = false

	var door_static_body: StaticBody3D = null
	var door_panel_mesh: MeshInstance3D = null
	var handle_outer_mesh: MeshInstance3D = null
	var handle_inner_mesh: MeshInstance3D = null
	var door_hint_label: Label3D = null

	func _ready() -> void:
		add_to_group("manual_physics_doors")
		_build_door_geometry()
		if is_locked:
			door_angle_deg = 0.0
		_apply_door_transform()

	func _build_door_geometry() -> void:
		door_static_body = StaticBody3D.new()
		door_static_body.name = "PhysicsDoorLeafBody"
		add_child(door_static_body)

		# Physical collision leaf (spans X = 0.0..1.00m from the left hinge pivot, height 2.12m, thickness 0.08m)
		# Blocks both player movement and StoreGhost Line-of-Sight raycasts when closed!
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.00, 2.12, 0.08)
		col.shape = box
		col.position = Vector3(0.50, 1.06, 0.0)
		door_static_body.add_child(col)

		# Main Louvered Changing Room Door Leaf Mesh
		door_panel_mesh = MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.00, 2.10, 0.065)
		door_panel_mesh.mesh = bm
		door_panel_mesh.position = Vector3(0.50, 1.06, 0.0)
		var door_mat := StandardMaterial3D.new()
		door_mat.albedo_color = Color(0.46, 0.36, 0.28)
		door_mat.roughness = 0.48
		door_panel_mesh.material_override = door_mat
		door_static_body.add_child(door_panel_mesh)

		# Decorative louver slats on the door leaf so swinging motion is visually crisp
		var slat_mat := StandardMaterial3D.new()
		slat_mat.albedo_color = Color(0.36, 0.27, 0.20)
		slat_mat.roughness = 0.55
		for i in range(6):
			var slat := MeshInstance3D.new()
			var sbm := BoxMesh.new()
			sbm.size = Vector3(0.82, 0.06, 0.078)
			slat.mesh = sbm
			slat.position = Vector3(0.50, 0.55 + float(i) * 0.22, 0.0)
			slat.material_override = slat_mat
			door_static_body.add_child(slat)

		# Brass Handle (Exterior +Z and Interior -Z) near the unhinged edge (X = 0.86m)
		var brass_mat := StandardMaterial3D.new()
		brass_mat.albedo_color = Color(0.92, 0.78, 0.36)
		brass_mat.metallic = 0.82
		brass_mat.roughness = 0.24
		brass_mat.emission_enabled = true
		brass_mat.emission = Color(0.35, 0.28, 0.08)
		brass_mat.emission_energy_multiplier = 0.6

		handle_outer_mesh = MeshInstance3D.new()
		var h_box := BoxMesh.new()
		h_box.size = Vector3(0.05, 0.22, 0.07)
		handle_outer_mesh.mesh = h_box
		handle_outer_mesh.position = Vector3(0.86, 1.04, 0.065)
		handle_outer_mesh.material_override = brass_mat
		door_static_body.add_child(handle_outer_mesh)

		handle_inner_mesh = MeshInstance3D.new()
		handle_inner_mesh.mesh = h_box
		handle_inner_mesh.position = Vector3(0.86, 1.04, -0.065)
		handle_inner_mesh.material_override = brass_mat
		door_static_body.add_child(handle_inner_mesh)

		door_hint_label = Label3D.new()
		door_hint_label.position = Vector3(0.50, 1.48, 0.09)
		door_hint_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		door_hint_label.font_size = 16
		door_hint_label.outline_size = 5
		door_static_body.add_child(door_hint_label)
		_refresh_door_label()

	func is_closed_for_hiding() -> bool:
		return door_angle_deg <= 24.0

	func get_handle_world_position() -> Vector3:
		if handle_outer_mesh != null and handle_outer_mesh.is_inside_tree():
			return handle_outer_mesh.global_position
		return to_global(Vector3(0.86, 1.04, 0.0))

	func set_door_angle_immediate(angle_deg: float) -> void:
		door_angle_deg = clampf(angle_deg, min_angle_deg, max_angle_deg)
		angular_velocity_deg = 0.0
		_apply_door_transform()
		_refresh_door_label()
		door_angle_changed.emit(door_angle_deg, is_closed_for_hiding())

	func unlock_door() -> void:
		if not is_locked:
			return
		is_locked = false
		if parent_hiding_spot != null:
			parent_hiding_spot.is_locked = false
			parent_hiding_spot._refresh_spot_visual_state()
		angular_velocity_deg = 22.0
		_refresh_door_label()
		door_unlatched.emit()

	func begin_grab(p: PlayerController) -> bool:
		if is_locked:
			unlock_door()
			GameState.status_message.emit(
				"Unlatched %s Door [LMB]! Drag mouse while holding [LMB] to swing the door open or pull it closed." % (
					parent_hiding_spot.spot_display_name if parent_hiding_spot else "Changing Room"
				),
				Color(0.45, 1.0, 0.78)
			)
		is_being_grabbed = true
		if p != null and p.has_method("play_flashlight_click"):
			p.play_flashlight_click(true)
		_refresh_door_label()
		return true

	func end_grab() -> void:
		is_being_grabbed = false
		_refresh_door_label()

	## Converts Empty-Hand [LMB] mouse drag (`mouse_rel`) into physical door hinge angular velocity (`angular_velocity_deg`).
	## Projects `(cam_right * mouse_rel.x + cam_back * mouse_rel.y)` onto the door leaf's 3D opening tangent so dragging
	## works naturally whether standing outside the booth or standing inside pulling the door shut behind you!
	func apply_mouse_drag(mouse_rel: Vector2, _player_world_pos: Vector3, cam_basis: Basis) -> void:
		if is_locked:
			unlock_door()
		# In local hinge space, rotation.y = -door_angle_deg. Increasing door_angle_deg swings the door tip along local +Z (`global_transform.basis.z`).
		var open_tangent := global_transform.basis.z
		open_tangent.y = 0.0
		if open_tangent.length_squared() < 0.0001:
			open_tangent = Vector3(0.0, 0.0, 1.0)
		else:
			open_tangent = open_tangent.normalized()

		var cam_right := cam_basis.x
		cam_right.y = 0.0
		cam_right = cam_right.normalized() if cam_right.length_squared() > 0.0001 else Vector3.RIGHT

		var cam_back := cam_basis.z # Pulling mouse down (+mouse_rel.y) pulls toward the camera (+cam_basis.z)
		cam_back.y = 0.0
		cam_back = cam_back.normalized() if cam_back.length_squared() > 0.0001 else Vector3.BACK

		var world_drag_vec := cam_right * mouse_rel.x + cam_back * mouse_rel.y
		var tangent_push := world_drag_vec.dot(open_tangent)
		# Fallback if camera is nearly parallel to tangent so horizontal mouse drag always swings the door smoothly
		if absf(tangent_push) < 0.15 * mouse_rel.length():
			tangent_push = (mouse_rel.x - mouse_rel.y * 0.65)
		angular_velocity_deg = clampf(angular_velocity_deg + tangent_push * door_drag_sensitivity, -145.0, 145.0)

	func _physics_process(delta: float) -> void:
		if is_locked:
			door_angle_deg = 0.0
			angular_velocity_deg = 0.0
			_apply_door_transform()
			return

		if absf(angular_velocity_deg) > 0.05:
			var prev_closed := is_closed_for_hiding()
			door_angle_deg += angular_velocity_deg * delta
			# Gentle magnetic latch assist when pulling the door nearly shut (< 6°)
			if door_angle_deg < 6.0 and angular_velocity_deg < -5.0:
				door_angle_deg = 0.0
				angular_velocity_deg = 0.0
			elif door_angle_deg <= min_angle_deg:
				door_angle_deg = min_angle_deg
				angular_velocity_deg = 0.0
			elif door_angle_deg >= max_angle_deg:
				door_angle_deg = max_angle_deg
				angular_velocity_deg = 0.0
			else:
				var damp := angular_damping * (0.65 if is_being_grabbed else 1.0)
				angular_velocity_deg = move_toward(angular_velocity_deg, 0.0, damp * delta)

			_apply_door_transform()
			_refresh_door_label()
			var now_closed := is_closed_for_hiding()
			if prev_closed != now_closed:
				door_angle_changed.emit(door_angle_deg, now_closed)
				if parent_hiding_spot != null:
					parent_hiding_spot._refresh_spot_visual_state()

	func _apply_door_transform() -> void:
		rotation_degrees.y = -door_angle_deg

	func _refresh_door_label() -> void:
		if door_hint_label == null:
			return
		if is_locked:
			door_hint_label.text = "[LOCKED DOOR — Click LMB in Empty Hands to Unlatch & Drag]"
			door_hint_label.modulate = Color(1.0, 0.65, 0.30)
		elif is_being_grabbed:
			door_hint_label.text = "[GRABBING DOOR (%.0f°) — Drag Mouse to Swing | Release LMB]" % door_angle_deg
			door_hint_label.modulate = Color(0.45, 1.0, 0.82)
		elif is_closed_for_hiding():
			door_hint_label.text = "Door Closed (%.0f° — Blocks Ghost LoS)\n[Empty Hands: Hold LMB + Drag Mouse]" % door_angle_deg
			door_hint_label.modulate = Color(0.42, 0.96, 1.0)
		else:
			door_hint_label.text = "Door Open (%.0f°)\n[Empty Hands: Hold LMB + Drag Mouse to Close]" % door_angle_deg
			door_hint_label.modulate = Color(0.88, 0.94, 1.0)


# ==============================================================================
# 2. PHYSICAL HIDING ENCLOSURE (`MallHidingSpot`)
# ==============================================================================
@export var spot_type: String = "FittingRoomBooth"
@export var spot_display_name: String = "Enclosed Fitting Room Cubicle Booth"
@export var hidden_local_offset: Vector3 = Vector3(0.0, 0.0, 0.0)
@export var exit_local_offset: Vector3 = Vector3(0.0, 0.0, 1.35)
@export var is_locked: bool = false
@export var requires_master_key: bool = false
@export var witness_los_range: float = 8.5
@export var witness_close_range: float = 2.0
@export var auto_build_visuals: bool = false
@export var initial_door_angle_deg: float = 74.0

var occupied_without_witness: bool = false
var is_compromised_by_noise: bool = false
var occupant_player: PlayerController = null
var _entry_was_witnessed: bool = false
var indicator_light: OmniLight3D = null
var label_3d: Label3D = null
var visual_enclosure_root: Node3D = null
var _privacy_static_body: StaticBody3D = null
var physics_door: MallPhysicsDoor = null
var hanging_garments_root: Node3D = null

func _ready() -> void:
	add_to_group("hiding_spots")
	if auto_build_visuals:
		_build_default_enclosure_visuals()

	indicator_light = OmniLight3D.new()
	indicator_light.position = Vector3(0.0, 2.05, 0.0)
	indicator_light.light_energy = 1.35
	indicator_light.omni_range = 3.5
	add_child(indicator_light)

	label_3d = Label3D.new()
	label_3d.position = Vector3(0.0, 2.48, 0.0)
	label_3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label_3d.font_size = 19
	label_3d.outline_size = 6
	add_child(label_3d)
	_refresh_spot_visual_state()

func _build_default_enclosure_visuals() -> void:
	if visual_enclosure_root != null:
		return
	visual_enclosure_root = Node3D.new()
	visual_enclosure_root.name = "HidingEnclosureVisuals"
	add_child(visual_enclosure_root)

	if spot_type == "CircularClothingRack":
		_build_circular_clothing_rack_with_garments()
		return

	# For FittingRoomBooth, SaunaWoodenBooth, SleepPodBunk, and ServiceUtilityCloset:
	# Build clean 3-sided booth privacy walls (Left, Right, Back, Top Header, Door Jambs, & Interior Mirror)
	# and mount ONLY our single hinged `MallPhysicsDoor` across the front (+Z) — no overlaid static FBX cubicle meshes with baked fixed doors!
	var wall_col := Color(0.46, 0.40, 0.54)
	match spot_type:
		"SaunaWoodenBooth":
			wall_col = Color(0.68, 0.48, 0.30)
		"SleepPodBunk":
			wall_col = Color(0.28, 0.40, 0.56)
		"ServiceUtilityCloset":
			wall_col = Color(0.32, 0.37, 0.43)

	# Build 3-sided booth privacy walls (Left X=-0.56m, Right X=+0.56m, Back Z=-0.58m, Top Header Z=+0.58m)
	# leaving the front +Z doorway (width 1.00m, height 2.12m) open so the player can walk inside in 1st-person!
	_privacy_static_body = StaticBody3D.new()
	_privacy_static_body.name = "BoothPrivacyWalls"
	visual_enclosure_root.add_child(_privacy_static_body)
	_add_wall_panel(_privacy_static_body, Vector3(-0.56, 1.12, 0.0), Vector3(0.08, 2.24, 1.24), wall_col.darkened(0.22))
	_add_wall_panel(_privacy_static_body, Vector3(0.56, 1.12, 0.0), Vector3(0.08, 2.24, 1.24), wall_col.darkened(0.22))
	_add_wall_panel(_privacy_static_body, Vector3(0.0, 1.12, -0.58), Vector3(1.20, 2.24, 0.08), wall_col.darkened(0.22))
	_add_wall_panel(_privacy_static_body, Vector3(0.0, 2.18, 0.58), Vector3(1.20, 0.14, 0.08), wall_col.darkened(0.15))
	# Front left & right door jamb trim posts so the hinged door frames cleanly without any ghost/overlay geometry
	_add_wall_panel(_privacy_static_body, Vector3(-0.54, 1.06, 0.58), Vector3(0.08, 2.12, 0.09), wall_col.darkened(0.32))
	_add_wall_panel(_privacy_static_body, Vector3(0.54, 1.06, 0.58), Vector3(0.08, 2.12, 0.09), wall_col.darkened(0.32))

	# Interior dressing mirror on the inside of the back wall (Z = -0.53m)
	var mirror_mi := MeshInstance3D.new()
	var mirror_bm := BoxMesh.new()
	mirror_bm.size = Vector3(0.68, 1.15, 0.015)
	mirror_mi.mesh = mirror_bm
	mirror_mi.position = Vector3(0.0, 1.32, -0.53)
	var mirror_mat := StandardMaterial3D.new()
	mirror_mat.albedo_color = Color(0.78, 0.86, 0.94)
	mirror_mat.metallic = 0.92
	mirror_mat.roughness = 0.08
	mirror_mi.material_override = mirror_mat
	visual_enclosure_root.add_child(mirror_mi)

	# Mount the Manual Hinged Physics Door at the front-left jamb (-0.50, 0.0, +0.58)
	physics_door = MallPhysicsDoor.new()
	physics_door.name = "ChangingRoomPhysicsDoor"
	physics_door.parent_hiding_spot = self
	physics_door.position = Vector3(-0.50, 0.0, 0.58)
	physics_door.is_locked = is_locked
	physics_door.door_angle_deg = 0.0 if is_locked else initial_door_angle_deg
	visual_enclosure_root.add_child(physics_door)

## Builds the `CircularClothingRack` with `SM_Retail_25210_RoundHangingRail.fbx`, 16 3D hanging garments
## on wire coat hangers around the circular rail, a front parting gap so the player can slip inside, and
## C-shaped garment curtain colliders that physically block hunting ghost Line-of-Sight raycasts!
func _build_circular_clothing_rack_with_garments() -> void:
	var model_path := "res://ExternalAssets/Mall/RetailKit/ImportReady/SM_Retail_25210_RoundHangingRail.fbx"
	var chrome_col := Color(0.76, 0.80, 0.86)
	var spawned_rail := false
	if ResourceLoader.exists(model_path):
		var packed := load(model_path) as PackedScene
		if packed:
			var inst := packed.instantiate()
			MallPbrMaterialLibrary.beautify_model_materials(inst, model_path, chrome_col)
			visual_enclosure_root.add_child(inst)
			spawned_rail = true

	var chrome_mat := StandardMaterial3D.new()
	chrome_mat.albedo_color = chrome_col
	chrome_mat.metallic = 0.85
	chrome_mat.roughness = 0.22

	if not spawned_rail:
		var ring_mi := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.48
		torus.outer_radius = 0.52
		ring_mi.mesh = torus
		ring_mi.position = Vector3(0.0, 1.48, 0.0)
		ring_mi.material_override = chrome_mat
		visual_enclosure_root.add_child(ring_mi)

	# Generate 16 hanging garments (coats, jackets, dresses on wire hangers) around the circular rack!
	# Leave a 70-degree entry gap at the front (+Z, angle 0 rad) so players can slip inside the center of the rack!
	hanging_garments_root = Node3D.new()
	hanging_garments_root.name = "HangingGarments"
	visual_enclosure_root.add_child(hanging_garments_root)

	var fabric_palette: Array[Color] = [
		Color(0.18, 0.24, 0.38), # Navy Wool Overcoat
		Color(0.48, 0.16, 0.22), # Burgundy Velvet Jacket
		Color(0.68, 0.54, 0.36), # Camel Trench Coat
		Color(0.22, 0.34, 0.26), # Forest Green Parka
		Color(0.26, 0.26, 0.30), # Charcoal Suit Jacket
		Color(0.44, 0.30, 0.52), # Plum Evening Dress
		Color(0.58, 0.28, 0.20), # Rust Corduroy Coat
		Color(0.30, 0.44, 0.52), # Slate Denim Jacket
	]

	var garment_count := 16
	var start_angle := deg_to_rad(36.0)
	var end_angle := deg_to_rad(324.0)
	var radius := 0.48
	for i in range(garment_count):
		var t := float(i) / float(garment_count - 1)
		var ang := lerpf(start_angle, end_angle, t)
		# Angle 0 is +Z (front entry gap): x = sin(ang) * r, z = cos(ang) * r
		var gx := sin(ang) * radius
		var gz := cos(ang) * radius
		var g_node := Node3D.new()
		g_node.position = Vector3(gx, 0.0, gz)
		# Orient garment tangential/radial to the circular rail
		g_node.rotation.y = ang + deg_to_rad(12.0 if (i % 2 == 0) else -12.0)
		hanging_garments_root.add_child(g_node)

		# 1. Chrome Wire Hanger Hook & Shoulder Bar at Y = 1.42..1.50m
		var hook_mi := MeshInstance3D.new()
		var hook_cyl := CylinderMesh.new()
		hook_cyl.top_radius = 0.008
		hook_cyl.bottom_radius = 0.008
		hook_cyl.height = 0.12
		hook_mi.mesh = hook_cyl
		hook_mi.position = Vector3(0.0, 1.46, 0.0)
		hook_mi.material_override = chrome_mat
		g_node.add_child(hook_mi)

		var bar_mi := MeshInstance3D.new()
		var bar_box := BoxMesh.new()
		bar_box.size = Vector3(0.36, 0.025, 0.03)
		bar_mi.mesh = bar_box
		bar_mi.position = Vector3(0.0, 1.39, 0.0)
		bar_mi.material_override = chrome_mat
		g_node.add_child(bar_mi)

		# 2. Hanging Coat / Jacket / Dress Body + Sleeves
		var col_fabric: Color = fabric_palette[i % fabric_palette.size()]
		var fab_mat := StandardMaterial3D.new()
		fab_mat.albedo_color = col_fabric
		fab_mat.roughness = 0.82

		var coat_len := 1.08 if (i % 3 == 0) else (0.94 if (i % 2 == 0) else 0.84)
		var body_mi := MeshInstance3D.new()
		var body_box := BoxMesh.new()
		body_box.size = Vector3(0.38, coat_len, 0.14)
		body_mi.mesh = body_box
		body_mi.position = Vector3(0.0, 1.38 - coat_len * 0.5, 0.0)
		body_mi.material_override = fab_mat
		g_node.add_child(body_mi)

		# Left & Right Hanging Sleeves
		for side in [-1.0, 1.0]:
			var slv := MeshInstance3D.new()
			var slv_box := BoxMesh.new()
			slv_box.size = Vector3(0.09, coat_len * 0.68, 0.12)
			slv.mesh = slv_box
			slv.position = Vector3(side * 0.21, 1.34 - (coat_len * 0.34), 0.0)
			slv.rotation_degrees.z = side * -5.0
			slv.material_override = fab_mat
			g_node.add_child(slv)

	# 3. C-Shaped Garment Curtain Colliders (`_privacy_static_body`)
	#    Blocks StoreGhost Line-of-Sight raycasts through the hanging coats on Left, Right, Back-Left, Back, and Back-Right,
	#    while keeping the Front (+Z) parting gap open so the player can walk into the center of the rack!
	_privacy_static_body = StaticBody3D.new()
	_privacy_static_body.name = "ClothingRackGarmentColliders"
	visual_enclosure_root.add_child(_privacy_static_body)

	var curtain_segments := [
		{"pos": Vector3(-0.52, 0.85, 0.18), "rot_y": -20.0, "size": Vector3(0.12, 1.55, 0.52)},
		{"pos": Vector3(-0.36, 0.85, -0.38), "rot_y": 42.0, "size": Vector3(0.12, 1.55, 0.56)},
		{"pos": Vector3(0.0, 0.85, -0.54), "rot_y": 90.0, "size": Vector3(0.12, 1.55, 0.56)},
		{"pos": Vector3(0.36, 0.85, -0.38), "rot_y": -42.0, "size": Vector3(0.12, 1.55, 0.56)},
		{"pos": Vector3(0.52, 0.85, 0.18), "rot_y": 20.0, "size": Vector3(0.12, 1.55, 0.52)},
	]
	for seg in curtain_segments:
		var col := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = seg["size"]
		col.shape = b
		col.position = seg["pos"]
		col.rotation_degrees.y = float(seg["rot_y"])
		_privacy_static_body.add_child(col)

func _add_wall_panel(sb: StaticBody3D, local_pos: Vector3, sz: Vector3, col: Color) -> void:
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = sz
	c.shape = b
	c.position = local_pos
	sb.add_child(c)

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.position = local_pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.6
	mi.material_override = mat
	sb.add_child(mi)

## Continuously monitors whether any player is physically inside this hiding enclosure in 1st-person!
## No `[E]` or `[F]` button press is required to hide — just step inside out of Line-of-Sight (and pull the door shut)!
func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint() or not is_inside_tree():
		return

	var found_inside: PlayerController = null
	var inside_radius := 0.52 if spot_type == "CircularClothingRack" else 0.58
	for p_node in get_tree().get_nodes_in_group("players"):
		var p := p_node as PlayerController
		if p == null or p.is_floating_essence:
			continue
		var local_pt := to_local(p.global_position)
		if absf(local_pt.y) <= 1.8 and absf(local_pt.x) <= inside_radius and absf(local_pt.z) <= inside_radius:
			found_inside = p
			break

	if found_inside != null:
		var newly_entered := (occupant_player != found_inside)
		if newly_entered:
			occupant_player = found_inside
			is_compromised_by_noise = false
			_entry_was_witnessed = has_hunting_ghost_witness(found_inside)
			if "active_hiding_spot" in found_inside:
				found_inside.set("active_hiding_spot", self)

		# Re-evaluate physical Line-of-Sight concealment every physics frame:
		# If a hunting ghost currently has unobstructed Line of Sight (e.g. changing room door left wide open in plain view!),
		# the player is witnessed. If the door is closed (or partition wall / hanging clothes block LoS) and entry was unwitnessed,
		# the player is concealed!
		var currently_visible_to_ghost := has_hunting_ghost_witness(found_inside)
		if currently_visible_to_ghost:
			_entry_was_witnessed = true
		occupied_without_witness = (not _entry_was_witnessed) and (not currently_visible_to_ghost) and (not is_compromised_by_noise)
		found_inside.is_hidden_without_witness = occupied_without_witness
		_refresh_spot_visual_state()

		if newly_entered:
			player_entered_hiding.emit(found_inside, occupied_without_witness)
	elif is_instance_valid(occupant_player):
		# Player physically walked out of the enclosure (unless held by a legacy contextual_seat_active test)
		if not occupant_player.contextual_seat_active:
			var prev_p := occupant_player
			occupant_player = null
			occupied_without_witness = false
			is_compromised_by_noise = false
			_entry_was_witnessed = false
			if "active_hiding_spot" in prev_p and prev_p.get("active_hiding_spot") == self:
				prev_p.set("active_hiding_spot", null)
			_refresh_spot_visual_state()
			player_exited_hiding.emit(prev_p)

func _refresh_spot_visual_state() -> void:
	if label_3d == null:
		return
	var door_closed := (physics_door == null) or physics_door.is_closed_for_hiding()
	if is_locked or (physics_door != null and physics_door.is_locked):
		if indicator_light:
			indicator_light.light_color = Color(1.0, 0.55, 0.20)
		label_3d.text = "%s (%s) [DOOR LOCKED]\n(Empty Hands: Click [LMB] on Door Handle to Unlatch & Drag Open)" % [
			spot_display_name, spot_type
		]
		label_3d.modulate = Color(1.0, 0.68, 0.35)
	elif is_instance_valid(occupant_player):
		if occupied_without_witness and not is_compromised_by_noise:
			if indicator_light:
				indicator_light.light_color = Color(0.22, 0.92, 1.0)
			var cover_note := "Door Closed — LoS Blocked" if physics_door != null and door_closed else "Out of Ghost Line-of-Sight"
			label_3d.text = "%s [CONCEALED — %s]\n(Keep Electronic Gadgets OFF! Walk out or Drag Door [LMB] to Exit)" % [
				spot_display_name, cover_note
			]
			label_3d.modulate = Color(0.45, 0.98, 1.0)
		else:
			if indicator_light:
				indicator_light.light_color = Color(1.0, 0.22, 0.22)
			var danger_tag := "COMPROMISED BY GADGET NOISE!" if is_compromised_by_noise else (
				"DOOR OPEN IN GHOST LINE-OF-SIGHT!" if (physics_door != null and not door_closed) else "WITNESSED BY HUNTING GHOST!"
			)
			label_3d.text = "%s [DANGER: %s]\n(Pull Door Shut with Empty-Hand [LMB] Drag BEFORE Ghost Sees You!)" % [
				spot_display_name, danger_tag
			]
			label_3d.modulate = Color(1.0, 0.35, 0.35)
	else:
		if indicator_light:
			indicator_light.light_color = Color(0.35, 0.95, 0.65)
		if spot_type == "CircularClothingRack":
			label_3d.text = "%s (Hanging Clothes Cover)\n[Walk/Crouch Inside Hanging Coats to Break Ghost Line-of-Sight]" % spot_display_name
		else:
			var d_state := "Door Closed" if door_closed else "Door Open"
			label_3d.text = "%s [%s]\n[Walk Inside & Hold LMB + Drag Mouse in Empty Hands to Close Door]" % [
				spot_display_name, d_state
			]
		label_3d.modulate = Color(0.72, 0.94, 0.85)

## Checks whether any active hunting StoreGhost has unobstructed 3D physics raycast Line-of-Sight to `entering_player`.
## Note: `_privacy_static_body` (booth walls / hanging coats) and `physics_door` (when closed) are NOT excluded from the raycast,
## so closed changing-room doors, booth walls, hanging clothes, and partition walls all physically block the ghost's sightline!
func has_hunting_ghost_witness(entering_player: PlayerController) -> bool:
	if not is_instance_valid(entering_player):
		return false
	var ppos := entering_player.global_position
	var player_eye := ppos + Vector3(0.0, 1.15 if entering_player.is_crouching else 1.45, 0.0)
	var space_state := get_world_3d().direct_space_state if get_world_3d() != null else null

	for g_node in get_tree().get_nodes_in_group("store_ghosts"):
		var ghost := g_node as StoreGhost
		if ghost == null or ghost.is_resolved or ghost.current_phase != StoreGhost.GhostPhase.VISIBLE_HUNT:
			continue
		if absf(ghost.global_position.y - ppos.y) > 3.0:
			continue
		var dist := ghost.global_position.distance_to(ppos)
		if dist > witness_los_range:
			continue
		if dist <= 1.25:
			return true
		if space_state != null:
			var ghost_eye := ghost.global_position + Vector3(0.0, 1.48, 0.0)
			var rq := PhysicsRayQueryParameters3D.create(ghost_eye, player_eye)
			rq.exclude = [ghost.get_rid(), entering_player.get_rid()]
			var hit := space_state.intersect_ray(rq)
			if hit.is_empty():
				return true
		else:
			if dist < 4.5:
				return true
	return false

## Helper for automated verification & legacy callers:
## Moves/steps the player physically into (or out of) the hiding enclosure in 1st-person (never locking 3rd-person seats!)
## and closes/opens the manual physics door.
func try_toggle_hide(p: PlayerController) -> bool:
	if not is_instance_valid(p) or p.is_floating_essence:
		return false

	# 1. If locked, unlatch the physics door first!
	if is_locked or (physics_door != null and physics_door.is_locked):
		if p.has_method("require_bare_hands_for_action") and not p.is_carrying_item_id("master_keyring"):
			if not p.require_bare_hands_for_action("unlatching %s" % spot_display_name):
				return true
		is_locked = false
		if physics_door != null:
			physics_door.unlock_door()
			physics_door.set_door_angle_immediate(78.0)
		_refresh_spot_visual_state()
		GameState.status_message.emit(
			"Unlatched %s! Walk inside and drag the door shut with [LMB] in Empty Hands." % spot_display_name,
			Color(0.45, 1.0, 0.75)
		)
		return true

	# 2. If the player is already inside this hiding spot, open the door and step out to `exit_local_offset`!
	if occupant_player == p:
		exit_hiding(p, true)
		return true

	# 3. Require Bare Hands (Empty Hand) to manually pull the door / enter via try_toggle_hide
	if p.has_method("require_bare_hands_for_action") and not p.require_bare_hands_for_action("operating %s" % spot_display_name):
		return true

	# 4. Check whether a hunting ghost can see the player right now BEFORE the door is pulled shut
	var witnessed_before_closing := has_hunting_ghost_witness(p)
	var hide_world_pos := to_global(hidden_local_offset)
	p.global_position = Vector3(hide_world_pos.x, p.global_position.y, hide_world_pos.z)
	p.velocity = Vector3.ZERO
	if physics_door != null:
		physics_door.set_door_angle_immediate(0.0)

	occupant_player = p
	_entry_was_witnessed = witnessed_before_closing
	is_compromised_by_noise = false
	occupied_without_witness = not witnessed_before_closing
	p.is_hidden_without_witness = occupied_without_witness
	if "active_hiding_spot" in p:
		p.set("active_hiding_spot", self)
	_refresh_spot_visual_state()
	player_entered_hiding.emit(p, occupied_without_witness)
	return true

## Compromises the hiding spot when a hidden player leaves a noisy electronic gadget ON or speaks aloud near a hunting ghost.
func compromise_hiding_spot(reason: String = "Active Electronic Gadget Noise") -> void:
	occupied_without_witness = false
	is_compromised_by_noise = true
	if is_instance_valid(occupant_player):
		occupant_player.is_hidden_without_witness = false
	_refresh_spot_visual_state()
	if is_instance_valid(occupant_player):
		hiding_spot_compromised.emit(occupant_player, reason)

## Exits the hiding spot cleanly and resets both the Hiding Spot and PlayerController states.
func exit_hiding(p: PlayerController = null, teleport_to_exit: bool = true) -> void:
	var target_p := p if is_instance_valid(p) else occupant_player
	occupant_player = null
	occupied_without_witness = false
	is_compromised_by_noise = false
	_entry_was_witnessed = false
	if physics_door != null and not is_locked:
		physics_door.set_door_angle_immediate(78.0)
	if is_instance_valid(target_p):
		target_p.is_hidden_without_witness = false
		if "active_hiding_spot" in target_p and target_p.get("active_hiding_spot") == self:
			target_p.set("active_hiding_spot", null)
		if target_p.contextual_seat_active:
			target_p.exit_contextual_third_person()
		if teleport_to_exit:
			var out_pos := to_global(exit_local_offset)
			target_p.global_position = Vector3(out_pos.x, target_p.global_position.y, out_pos.z)
		GameState.status_message.emit("Stepped out of %s." % spot_display_name, Color(0.78, 0.88, 0.98))
		player_exited_hiding.emit(target_p)
	_refresh_spot_visual_state()
