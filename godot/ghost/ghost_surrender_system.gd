@tool
class_name GhostSurrenderSystem
extends Node3D
## Modular Non-Violent Ghost Surrender & Cross-Store Puzzle System.
## Provides:
## 1. `StorePuzzleSafeStation`: Interactive 3-Dial Combination Safe Puzzle (`03 : 17 : AM`) placed in a neighboring
##    mall store that unlocks and spawns the Ghost's Surrender Relic (`surrender_keep_relic`).
## 2. `GhostSurrenderAltar`: Ritual / Timeclock Altar placed inside the Haunted Store where investigators inspect
##    disposition tells (Receptive vs. Corrupted) and present the Surrender Relic to trigger a Non-Violent Ghost Surrender
##    (or trigger an Enraged Backfire Hunt if the Ghost is Corrupted!).

# ------------------------------------------------------------------------------
# 1. Cross-Store 3-Dial Safe Puzzle Station (`StorePuzzleSafeStation`)
# ------------------------------------------------------------------------------
class StorePuzzleSafeStation extends Node3D:
	signal puzzle_step_advanced(current_step: int, total_steps: int)
	signal puzzle_solved(spawned_relic_drop: PlaceableEvidenceActors.WorldDroppedItem)

	const DIAL_TARGETS: Array[String] = ["03 (HOUR)", "17 (MINUTE)", "AM (MERIDIAN)"]

	@export var puzzle_title: String = "Chronos Time-Lock Safe (Combination: 03 - 17 - AM)"
	@export var relic_item_id: String = "surrender_keep_relic"
	@export var require_all_three_dials: bool = true

	var current_dial_step: int = 0
	var is_solved: bool = false
	var spawned_relic_drop: PlaceableEvidenceActors.WorldDroppedItem = null
	var safe_door_pivot: Node3D = null
	var dial_meshes: Array[MeshInstance3D] = []
	var dial_mats: Array[StandardMaterial3D] = []
	var status_light: OmniLight3D = null
	var label_3d: Label3D = null

	func _ready() -> void:
		add_to_group("surrender_puzzle_stations")
		_build_safe_puzzle_visuals()
		_refresh_puzzle_visuals()

	func _build_safe_puzzle_visuals() -> void:
		# Pedestal & heavy steel safe cabinet
		var ped_sb := StaticBody3D.new()
		var ped_col := CollisionShape3D.new()
		var ped_box := BoxShape3D.new()
		ped_box.size = Vector3(1.4, 1.35, 0.9)
		ped_col.shape = ped_box
		ped_col.position = Vector3(0.0, 0.675, 0.0)
		ped_sb.add_child(ped_col)
		add_child(ped_sb)

		var base_mi := MeshInstance3D.new()
		var base_bm := BoxMesh.new()
		base_bm.size = Vector3(1.4, 0.85, 0.9)
		base_mi.mesh = base_bm
		base_mi.position = Vector3(0.0, 0.425, 0.0)
		var base_mat := StandardMaterial3D.new()
		base_mat.albedo_color = Color(0.20, 0.24, 0.30)
		base_mat.metallic = 0.55
		base_mat.roughness = 0.38
		base_mi.material_override = base_mat
		add_child(base_mi)

		# Safe body housing above pedestal
		var safe_mi := MeshInstance3D.new()
		var safe_bm := BoxMesh.new()
		safe_bm.size = Vector3(0.95, 0.68, 0.68)
		safe_mi.mesh = safe_bm
		safe_mi.position = Vector3(0.0, 1.18, -0.06)
		var safe_mat := StandardMaterial3D.new()
		safe_mat.albedo_color = Color(0.14, 0.17, 0.22)
		safe_mat.metallic = 0.72
		safe_mat.roughness = 0.28
		safe_mi.material_override = safe_mat
		add_child(safe_mi)

		# Hinged Safe Door with 3 Combination Dials
		safe_door_pivot = Node3D.new()
		safe_door_pivot.position = Vector3(-0.44, 1.18, 0.28)
		add_child(safe_door_pivot)

		var door_mi := MeshInstance3D.new()
		var door_bm := BoxMesh.new()
		door_bm.size = Vector3(0.88, 0.60, 0.08)
		door_mi.mesh = door_bm
		door_mi.position = Vector3(0.44, 0.0, 0.0)
		var door_mat := StandardMaterial3D.new()
		door_mat.albedo_color = Color(0.28, 0.33, 0.40)
		door_mat.metallic = 0.78
		door_mat.roughness = 0.25
		door_mi.material_override = door_mat
		safe_door_pivot.add_child(door_mi)

		dial_meshes.clear()
		dial_mats.clear()
		for i in range(3):
			var d_mi := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.085
			cyl.bottom_radius = 0.085
			cyl.height = 0.06
			d_mi.mesh = cyl
			d_mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			d_mi.position = Vector3(0.20 + float(i) * 0.24, 0.04, 0.06)
			var d_mat := StandardMaterial3D.new()
			d_mat.albedo_color = Color(0.85, 0.55, 0.20)
			d_mat.emission_enabled = true
			d_mat.emission = Color(0.95, 0.55, 0.15)
			d_mat.emission_energy_multiplier = 1.4
			d_mi.material_override = d_mat
			safe_door_pivot.add_child(d_mi)
			dial_meshes.append(d_mi)
			dial_mats.append(d_mat)

		status_light = OmniLight3D.new()
		status_light.position = Vector3(0.0, 1.75, 0.35)
		status_light.light_color = Color(1.0, 0.65, 0.22)
		status_light.light_energy = 1.8
		status_light.omni_range = 4.2
		add_child(status_light)

		label_3d = Label3D.new()
		label_3d.position = Vector3(0.0, 2.08, 0.0)
		label_3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label_3d.font_size = 21
		label_3d.outline_size = 6
		add_child(label_3d)

	func _refresh_puzzle_visuals() -> void:
		for i in range(dial_mats.size()):
			var aligned := is_solved or (i < current_dial_step)
			dial_mats[i].albedo_color = Color(0.25, 1.0, 0.62) if aligned else Color(0.95, 0.58, 0.20)
			dial_mats[i].emission = Color(0.20, 0.95, 0.55) if aligned else Color(0.95, 0.52, 0.15)
			dial_mats[i].emission_energy_multiplier = 2.6 if aligned else 1.2
			if i < dial_meshes.size():
				dial_meshes[i].rotation_degrees.y = 120.0 if aligned else 0.0

		if safe_door_pivot:
			safe_door_pivot.rotation_degrees.y = -105.0 if is_solved else 0.0

		if status_light:
			status_light.light_color = Color(0.28, 1.0, 0.62) if is_solved else Color(1.0, 0.68, 0.25)
			status_light.light_energy = 2.4 if is_solved else 1.6

		if label_3d:
			if is_solved:
				var item_status := (
					"Pick Up Golden Shift Timecard [F / E in Bare Hands]!"
					if is_instance_valid(spawned_relic_drop)
					else "Relic Retrieved — Take to Ghost Store Surrender Altar [E]!"
				)
				label_3d.text = "%s\n[SAFE UNLOCKED: 03 : 17 : AM] — %s" % [puzzle_title, item_status]
				label_3d.modulate = Color(0.38, 1.0, 0.68)
			else:
				var next_dial := DIAL_TARGETS[clampi(current_dial_step, 0, DIAL_TARGETS.size() - 1)]
				label_3d.text = "[E] %s\n• Progress: %d / 3 Dials Aligned (Next Dial: %s)\n• Solve to Unlock Non-Violent Surrender Relic!" % [
					puzzle_title, current_dial_step, next_dial
				]
				label_3d.modulate = Color(1.0, 0.86, 0.38)

	## Advances the 3-dial combination puzzle by 1 step (or unlocks immediately if `require_all_three_dials == false`).
	func interact_puzzle(p: PlayerController = null) -> bool:
		if is_solved:
			if is_instance_valid(spawned_relic_drop) and is_instance_valid(p):
				p.pickup_world_item(spawned_relic_drop)
				_refresh_puzzle_visuals()
				return true
			GameState.status_message.emit(
				"Safe Puzzle is already solved! Take the Golden Shift Timecard to the Haunted Store's Surrender Altar [E].",
				Color(0.45, 1.0, 0.78)
			)
			return true

		if is_instance_valid(p) and p.has_method("play_flashlight_click"):
			p.play_flashlight_click(true)

		if not require_all_three_dials:
			return solve_immediately()

		current_dial_step += 1
		puzzle_step_advanced.emit(current_dial_step, 3)
		if current_dial_step >= 3:
			return solve_immediately()

		var aligned_label := DIAL_TARGETS[current_dial_step - 1]
		var next_label := DIAL_TARGETS[current_dial_step]
		_refresh_puzzle_visuals()
		GameState.status_message.emit(
			"SAFE PUZZLE DIAL %d/3 LOCKED IN [%s]! Press [E] again to align Dial %d/3 [%s]." % [
				current_dial_step, aligned_label, current_dial_step + 1, next_label
			],
			Color(1.0, 0.88, 0.38)
		)
		return true

	## Immediately completes the combination puzzle, swings open the safe door, and spawns the Surrender Relic.
	func solve_immediately() -> bool:
		current_dial_step = 3
		is_solved = true
		if not is_instance_valid(spawned_relic_drop):
			spawned_relic_drop = PlaceableEvidenceActors.WorldDroppedItem.new()
			spawned_relic_drop.item_data = PlayerController.make_item_data(relic_item_id)
			var parent_node := get_parent() if get_parent() != null else self
			parent_node.add_child(spawned_relic_drop)
			spawned_relic_drop.global_position = global_position + Vector3(0.0, 0.92, 0.52)
		_refresh_puzzle_visuals()
		puzzle_solved.emit(spawned_relic_drop)
		GameState.status_message.emit(
			"SAFE COMBINATION [03:17 AM] SOLVED! Safe unlocked — press [F] (or [E] in Bare Hands) to pick up the Golden Shift Timecard!",
			Color(0.38, 1.0, 0.68)
		)
		return true

	## Resets the puzzle and cleans up any uncollected relic drop on the pedestal.
	func reset_puzzle() -> void:
		current_dial_step = 0
		is_solved = false
		if is_instance_valid(spawned_relic_drop):
			spawned_relic_drop.remove_from_group("world_dropped_items")
			spawned_relic_drop.queue_free()
		spawned_relic_drop = null
		_refresh_puzzle_visuals()


# ------------------------------------------------------------------------------
# 2. Haunted Store Non-Violent Surrender Altar (`GhostSurrenderAltar`)
# ------------------------------------------------------------------------------
class GhostSurrenderAltar extends Node3D:
	signal surrender_ritual_attempted(ghost: StoreGhost, succeeded: bool, backfired_enraged: bool)

	@export var altar_title: String = "Clerk Timeclock & Non-Violent Surrender Altar"
	@export var required_relic_id: String = "surrender_keep_relic"

	var linked_ghost: StoreGhost = null
	var linked_puzzle_station: StorePuzzleSafeStation = null
	var altar_light: OmniLight3D = null
	var label_3d: Label3D = null
	var placed_relic_visual: MeshInstance3D = null

	func _ready() -> void:
		add_to_group("ghost_surrender_altars")
		_build_altar_visuals()
		_refresh_altar_label()

	func _build_altar_visuals() -> void:
		var ped_sb := StaticBody3D.new()
		var ped_col := CollisionShape3D.new()
		var ped_box := BoxShape3D.new()
		ped_box.size = Vector3(1.2, 0.92, 0.82)
		ped_col.shape = ped_box
		ped_col.position = Vector3(0.0, 0.46, 0.0)
		ped_sb.add_child(ped_col)
		add_child(ped_sb)

		var desk_mi := MeshInstance3D.new()
		var desk_bm := BoxMesh.new()
		desk_bm.size = Vector3(1.2, 0.92, 0.82)
		desk_mi.mesh = desk_bm
		desk_mi.position = Vector3(0.0, 0.46, 0.0)
		var desk_mat := StandardMaterial3D.new()
		desk_mat.albedo_color = Color(0.38, 0.28, 0.22)
		desk_mat.roughness = 0.48
		desk_mi.material_override = desk_mat
		add_child(desk_mi)

		# Ledger Book on Altar
		var book_path := "res://ExternalAssets/Mall/PolyHaven/decorative_book_set_01/SM_BookHardcover02.fbx"
		if ResourceLoader.exists(book_path):
			var packed := load(book_path) as PackedScene
			if packed:
				var inst := packed.instantiate() as Node3D
				inst.position = Vector3(-0.22, 0.93, 0.0)
				add_child(inst)

		# Golden Timecard Slot Visual (visible once relic is delivered)
		placed_relic_visual = MeshInstance3D.new()
		var r_bm := BoxMesh.new()
		r_bm.size = Vector3(0.28, 0.06, 0.20)
		placed_relic_visual.mesh = r_bm
		placed_relic_visual.position = Vector3(0.24, 0.95, 0.0)
		var r_mat := StandardMaterial3D.new()
		r_mat.albedo_color = Color(1.0, 0.84, 0.25)
		r_mat.emission_enabled = true
		r_mat.emission = Color(1.0, 0.78, 0.20)
		r_mat.emission_energy_multiplier = 2.6
		placed_relic_visual.material_override = r_mat
		placed_relic_visual.visible = false
		add_child(placed_relic_visual)

		altar_light = OmniLight3D.new()
		altar_light.position = Vector3(0.0, 1.55, 0.0)
		altar_light.light_color = Color(0.42, 0.96, 1.0)
		altar_light.light_energy = 1.65
		altar_light.omni_range = 4.2
		add_child(altar_light)

		label_3d = Label3D.new()
		label_3d.position = Vector3(0.0, 1.98, 0.0)
		label_3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label_3d.font_size = 20
		label_3d.outline_size = 6
		add_child(label_3d)

	func _process(_delta: float) -> void:
		if Engine.is_editor_hint():
			return
		_refresh_altar_label()

	func _refresh_altar_label() -> void:
		if label_3d == null:
			return
		if not is_instance_valid(linked_ghost):
			label_3d.text = "[E] %s" % altar_title
			return

		if linked_ghost.is_resolved:
			var mode_str := (
				"NON-VIOLENT SURRENDER COMPLETE (+$120)"
				if linked_ghost.is_surrendered_peacefully
				else "CAPTURED IN ECTOPLASM CANISTER"
			)
			label_3d.text = "%s\n[%s — %s]" % [altar_title, linked_ghost.ghost_name, mode_str]
			label_3d.modulate = Color(0.38, 1.0, 0.72)
			if altar_light:
				altar_light.light_color = Color(0.35, 1.0, 0.68)
			return

		var disp_tell := (
			"LEDGER TELL: 'DO NOT TOUCH MY STOCK' [CORRUPTED — PEACE WILL BACKFIRE!]"
			if linked_ghost.is_corrupted_hostile
			else "LEDGER TELL: 'Just one last clock-out...' [RECEPTIVE TO NON-VIOLENT SURRENDER]"
		)
		var req_status := "Ready — Press [E] to Trigger Non-Violent Surrender!"
		if linked_ghost.requires_surrender_item and not linked_ghost.surrender_offering_fulfilled:
			if is_instance_valid(linked_puzzle_station) and not linked_puzzle_station.is_solved:
				req_status = "Step 1: Solve Safe Puzzle (03:17 AM) in Neighbor Store to Unlock Golden Timecard"
			else:
				req_status = "Step 2: Bring Golden Shift Timecard & Press [E] Here to Offer Surrender"

		label_3d.text = "[E] %s\n• %s\n• %s" % [altar_title, disp_tell, req_status]
		label_3d.modulate = Color(1.0, 0.45, 0.42) if linked_ghost.is_corrupted_hostile else Color(0.52, 0.96, 1.0)
		if altar_light:
			altar_light.light_color = Color(1.0, 0.32, 0.32) if linked_ghost.is_corrupted_hostile else Color(0.38, 0.92, 1.0)

	## Interacts with the Altar to offer the Surrender Relic (from Player inventory or dropped on the altar)
	## and trigger the Ghost's Non-Violent Surrender (or Corrupted Enraged Backfire!).
	func interact_altar(p: PlayerController = null) -> bool:
		if not is_instance_valid(linked_ghost):
			return false
		if linked_ghost.is_resolved:
			GameState.status_message.emit("%s is already resolved!" % linked_ghost.ghost_name, Color(0.45, 1.0, 0.78))
			return false

		GameState.record_evidence(linked_ghost.store_id, "Ghost Writing", 40)

		# Check if a dropped Surrender Relic is sitting right on/near the altar (<= 2.2m)
		if linked_ghost.requires_surrender_item and not linked_ghost.surrender_offering_fulfilled:
			if is_instance_valid(p) and p.consume_carried_item_id(required_relic_id):
				linked_ghost.fulfill_surrender_requirement()
				if placed_relic_visual:
					placed_relic_visual.visible = true
			else:
				for d_node in get_tree().get_nodes_in_group("world_dropped_items"):
					var drop := d_node as PlaceableEvidenceActors.WorldDroppedItem
					if drop and str(drop.item_data.get("id", "")) == required_relic_id and global_position.distance_to(drop.global_position) <= 2.2:
						drop.remove_from_group("world_dropped_items")
						drop.queue_free()
						linked_ghost.fulfill_surrender_requirement()
						if placed_relic_visual:
							placed_relic_visual.visible = true
						break

		var succeeded := linked_ghost.try_peaceful_resolution(p)
		if succeeded and placed_relic_visual:
			placed_relic_visual.visible = true
		var backfired := (not succeeded and linked_ghost.is_enraged)
		_refresh_altar_label()
		surrender_ritual_attempted.emit(linked_ghost, succeeded, backfired)
		return succeeded

	func reset_altar() -> void:
		if placed_relic_visual:
			placed_relic_visual.visible = false
		_refresh_altar_label()
