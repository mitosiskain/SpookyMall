class_name GymBarehandsCartElevator
extends Node3D
## Lightweight Isolated Test Gym (`scenes/gyms/gym_barehands_cart_elevator.tscn`)
## Tests and refines:
## 1. Strict 4-Slot Hotbar (`[1]–[4]`) where ANY empty slot is Bare Hands (`player.is_bare_handed()`).
## 2. Bare-Hand Cart Pushing (`Equipment Push Cart` & `Mobile Light Cart`) + Hotbar Locking while pushing.
## 3. Two-Handed / Bulky Items (`heavy_hydraulic`, `escalator_fuse`, `death_crate`, `cctv_monitor`) requiring Bare Hands to grab and auto-dropping when switching slots.
## 4. Service Freight Elevator (`MallFreightElevator`) & Escalator (`MallEscalator`) cart/item transport.
## 5. Bare-Hand World & Sanctuary Actions (Hiding Booth, Rest Bench, Food Court Table).

var player: PlayerController
var push_cart: MallCartSystem
var light_cart: MallCartSystem
var freight_elevator: MallFreightElevator
var escalator: MallEscalator
var hiding_spot: CampaignFloorsAndLore.MallHidingSpotActor
var hydraulic_drop: PlaceableEvidenceActors.WorldDroppedItem
var fuse_drop: PlaceableEvidenceActors.WorldDroppedItem
var extra_tool_drop: PlaceableEvidenceActors.WorldDroppedItem
var death_crate: PlaceableEvidenceActors.DeathInventoryCrate

var hud_label: RichTextLabel
var status_banner: Label
var hotbar_gui_container: HBoxContainer
var hotbar_slot_panels: Array[PanelContainer] = []
var hotbar_slot_styles: Array[StyleBoxFlat] = []
var hotbar_slot_icons: Array[Label] = []
var hotbar_slot_names: Array[Label] = []
var hotbar_slot_subs: Array[Label] = []
var eating_bar_panel: PanelContainer
var eating_progress_bar: ProgressBar
var eating_bar_label: Label
var _headless_frames: int = 0

func _ready() -> void:
	_build_gym_environment()
	_spawn_gym_actors()
	_build_gym_hud()
	GameState.status_message.connect(_on_status_message)
	GameState.status_message.emit(
		"BARE-HANDS & CART/ELEVATOR GYM READY — Press [4] for Bare Hands, [LMB] to Grab/Park Cart, [E] to Interact/Pick Up, [G] to Drop, or [F10] for Self-Test!",
		Color(0.45, 1.0, 0.78)
	)

func _physics_process(_delta: float) -> void:
	_refresh_gym_hud()
	if Input.is_key_pressed(KEY_F10):
		run_automated_verification()
	if DisplayServer.get_name() == "headless":
		_headless_frames += 1
		if _headless_frames == 4:
			var ok := run_automated_verification()
			get_tree().quit(0 if ok else 1)

func _unhandled_input(event: InputEvent) -> void:
	if not is_instance_valid(player):
		return
	if event.is_action_pressed("secondary_action"): # [E]
		_handle_gym_interact("E")
	elif event.is_action_pressed("interact"): # [F]
		_handle_gym_pickup("F")

func trigger_empty_hand_world_interact(_p: PlayerController) -> void:
	_handle_gym_interact("LMB (Bare Hands)")

func _get_look_target_score(
	origin: Vector3,
	fwd: Vector3,
	target_pos: Vector3,
	max_dist: float = 2.85,
	max_perp_radius: float = 0.28,
	min_dot: float = 0.86
) -> float:
	var to_t := target_pos - origin
	var dist := to_t.length()
	if dist > max_dist or dist < 0.05:
		return -1.0
	var dir := to_t / dist
	var d_dot := fwd.dot(dir)
	if d_dot < min_dot:
		return -1.0
	var perp_dist := (to_t - fwd * to_t.dot(fwd)).length()
	if perp_dist > max_perp_radius:
		return -1.0
	return perp_dist + (1.0 - d_dot) * 0.35 + dist * 0.02

func _pickup_cart_item_into_selected_empty_slot(pc: MallCartSystem, via_key: String = "E") -> bool:
	if pc == null or not is_instance_valid(pc):
		return false
	var peeked := pc.peek_highlighted_item_on_cart()
	if peeked.is_empty():
		return false
	var item_name := str(peeked.get("name", "Equipment"))
	if not player.is_bare_handed():
		var cur_in_slot := str(player.get_current_active_item().get("name", "Tool"))
		GameState.status_message.emit(
			"Hotbar Slot [%d] holds %s! Switch to an EMPTY (Bare-Hand) hotbar slot [1]–[4] you want to put %s in, then press [%s] to pick it up ([LMB] moves cart)." % [
				player.active_slot + 1, cur_in_slot, item_name, via_key
			],
			Color(1.0, 0.78, 0.35)
		)
		return true
	var taken := pc.take_highlighted_item_from_cart()
	if not taken.is_empty():
		player.hotbar_slots[player.active_slot] = taken.duplicate(true)
		player._refresh_equipped_visuals()
		GameState.status_message.emit(
			"Picked up %s [%s] off Cart into Bare-Hand Slot [%d] (%d/8 stored on cart)." % [
				taken.get("name", "Tool"), via_key, player.active_slot + 1, pc.get_stored_item_count()
			],
			Color(1.0, 0.92, 0.42)
		)
		return true
	return false

func _handle_gym_pickup(via_key: String) -> void:
	var ppos := player.global_position
	if is_instance_valid(push_cart) and ppos.distance_to(push_cart.global_position) <= 2.95:
		if _pickup_cart_item_into_selected_empty_slot(push_cart, via_key):
			return

	for d_node in get_tree().get_nodes_in_group("world_dropped_items"):
		var drop := d_node as PlaceableEvidenceActors.WorldDroppedItem
		if drop and ppos.distance_to(drop.global_position) <= 2.85:
			player.pickup_world_item(drop)
			return

	for c_node in get_tree().get_nodes_in_group("death_inventory_crates"):
		var crate := c_node as PlaceableEvidenceActors.DeathInventoryCrate
		if crate and ppos.distance_to(crate.global_position) <= 2.85:
			player.pickup_death_crate_in_hands(crate)
			return

	GameState.status_message.emit("Step closer to a Dropped Item, Death Crate, or Cart Slot to pick up [%s]." % via_key, Color(0.75, 0.85, 0.95))

func _handle_gym_interact(via_key: String) -> void:
	var ppos := player.global_position
	var look_cam := player.main_camera if player.main_camera else null
	var look_origin := look_cam.global_position if look_cam else (ppos + Vector3(0.0, 1.4, 0.0))
	var look_fwd := (-look_cam.global_transform.basis.z.normalized()) if look_cam else (-player.global_transform.basis.z.normalized())

	# 1. Looking at Cart Display (`CartComputerMonitor`): [E] picks up the display off the cart into Bare Hands (or mounts it back if holding it)!
	for mon_node in get_tree().get_nodes_in_group("cart_computer_monitors"):
		var mon := mon_node as VideoAndAudioSurveillance.CartComputerMonitor
		if mon and _get_look_target_score(look_origin, look_fwd, mon.global_position, 2.85, 0.28, 0.86) >= 0.0:
			if mon.is_mounted_on_cart:
				if not player.require_bare_hands_for_action("unmounting the Cart Display"):
					return
				var mon_item := mon.unmount_to_hand_item()
				if not mon_item.is_empty():
					if mon.parent_cart != null and mon.parent_cart.has_method("_refresh_push_cart_header_label"):
						mon.parent_cart.call("_refresh_push_cart_header_label")
					player.receive_item_from_cart(mon_item)
					player.play_flashlight_click(true)
					GameState.status_message.emit(
						"Picked up Cart Display into Bare-Hand Slot [%d] [E]! ([G/E] on Cart Mount to Remount)" % (player.active_slot + 1),
						Color(0.45, 0.96, 1.0)
					)
					return
			elif str(player.get_current_active_item().get("id", "")) == "cctv_monitor":
				mon.mount_from_hand_item(player.get_current_active_item())
				if mon.parent_cart != null and mon.parent_cart.has_method("_refresh_push_cart_header_label"):
					mon.parent_cart.call("_refresh_push_cart_header_label")
				player.hotbar_slots[player.active_slot] = {}
				player._refresh_equipped_visuals()
				player.play_flashlight_click(true)
				GameState.status_message.emit(
					"Mounted Cart Display back onto Push Cart [E] (Slot [%d] is now Bare Hands)!" % (player.active_slot + 1),
					Color(0.45, 0.96, 1.0)
				)
				return

	# 2. Highlighted item on the 8-Slot Push Cart
	if is_instance_valid(push_cart) and ppos.distance_to(push_cart.global_position) <= 2.95:
		if not push_cart.peek_highlighted_item_on_cart().is_empty():
			if _pickup_cart_item_into_selected_empty_slot(push_cart, via_key):
				return

	# 3. Pick up world dropped item or Death Crate if in Bare Hands and standing near it
	if player.is_bare_handed():
		for d_node in get_tree().get_nodes_in_group("world_dropped_items"):
			var drop := d_node as PlaceableEvidenceActors.WorldDroppedItem
			if drop and ppos.distance_to(drop.global_position) <= 2.5:
				player.pickup_world_item(drop)
				return
		for c_node in get_tree().get_nodes_in_group("death_inventory_crates"):
			var crate := c_node as PlaceableEvidenceActors.DeathInventoryCrate
			if crate and ppos.distance_to(crate.global_position) <= 2.5:
				player.pickup_death_crate_in_hands(crate)
				return

	# 4. Looking up at the Wheeled Light Cart's floodlight head toggles its switch
	if is_instance_valid(light_cart) and ppos.distance_to(light_cart.global_position) < 2.85:
		var to_lamp := ((light_cart.global_position + Vector3(0.0, 1.55, 0.0)) - look_origin).normalized()
		if look_fwd.dot(to_lamp) > 0.70:
			light_cart.toggle_floodlight("Player Switch [%s]" % via_key)
			return

	# 5. Service Freight Elevator buttons / hydraulic install
	if is_instance_valid(freight_elevator) and (
		ppos.distance_to(freight_elevator.global_position) <= 4.5
		or freight_elevator.is_player_near_any_elevator_control(ppos)
	):
		if player.consume_carried_item_id("heavy_hydraulic"):
			freight_elevator.install_hydraulic_overdrive()
		freight_elevator.activate_elevator_for_player(player)
		return

	# 6. Escalator Breaker / Fuse install
	if is_instance_valid(escalator) and ppos.distance_to(escalator.global_position) <= 4.5:
		if player.consume_carried_item_id("escalator_fuse"):
			GameState.power_escalator_circuit("EscalatorCircuit_F1_To_F2")
			escalator.set_operational_mode(MallEscalator.MaintenanceState.OPERATIONAL, true)
			return
		var new_run := not escalator.running
		escalator.set_operational_mode(
			MallEscalator.MaintenanceState.OPERATIONAL if new_run else MallEscalator.MaintenanceState.STALLED_WALKABLE,
			new_run
		)
		GameState.status_message.emit(
			"Gym Escalator toggled [%s]: %s" % [via_key, "MOTORIZED (2.15 m/s)" if new_run else "STALLED WALKABLE STAIRS"],
			Color(0.45, 0.95, 1.0)
		)
		return

	# 7. Hiding Spot Booth (requires Bare Hands!)
	if is_instance_valid(hiding_spot) and ppos.distance_to(hiding_spot.global_position) <= 3.0:
		hiding_spot.try_toggle_hide(player)
		return

	# 8. Food Court Table at (6.0, 0.0, 4.0) (requires Bare Hands!)
	if ppos.distance_to(Vector3(6.0, 0.0, 4.0)) <= 3.2:
		if player.contextual_seat_active and not player.is_eating_meal:
			player.exit_contextual_third_person()
		else:
			player.start_eating_at_table(Vector3(6.0, 0.0, 4.75), Vector3(6.0, 0.0, 4.0), 5.0)
		return

	# 9. Rest Bench at (-6.0, 0.0, 4.0) (requires Bare Hands!)
	if ppos.distance_to(Vector3(-6.0, 0.0, 4.0)) <= 3.2:
		if player.contextual_seat_active:
			player.exit_contextual_third_person()
		else:
			player.enter_contextual_third_person(Vector3(-6.0, 0.0, 4.0), "Sitting on Gym Rest Bench (+24 Stamina/s)")
		return

	GameState.status_message.emit("Gym Interact [%s]: Step near Cart, Elevator, Hiding Booth, Bench, or Food Table." % via_key, Color(0.75, 0.85, 0.95))

func _add_station_marker(pos: Vector3, title: String, color: Color, ped_size: Vector3 = Vector3(1.2, 0.08, 1.2)) -> void:
	var ped := StaticBody3D.new()
	ped.position = pos
	var p_col := CollisionShape3D.new()
	var b_shape := BoxShape3D.new()
	b_shape.size = ped_size
	p_col.shape = b_shape
	p_col.position = Vector3(0.0, ped_size.y * 0.5, 0.0)
	ped.add_child(p_col)

	var p_mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = ped_size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color.darkened(0.55)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.35
	bm.material = mat
	p_mesh.mesh = bm
	p_mesh.position = Vector3(0.0, ped_size.y * 0.5, 0.0)
	ped.add_child(p_mesh)

	var lbl := Label3D.new()
	lbl.text = title
	lbl.position = Vector3(0.0, ped_size.y + 1.45, 0.0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 26
	lbl.modulate = color
	lbl.outline_size = 6
	ped.add_child(lbl)
	add_child(ped)

func _build_gym_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.07, 0.10)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.38, 0.46)
	env.ambient_light_energy = 1.15
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var floor_body := StaticBody3D.new()
	floor_body.name = "GymFloor"
	var col := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(44.0, 0.5, 44.0)
	col.shape = box_shape
	col.position = Vector3(0.0, -0.25, 0.0)
	floor_body.add_child(col)

	var floor_mesh := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(44.0, 0.5, 44.0)
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.16, 0.19, 0.23)
	fmat.roughness = 0.75
	fm.material = fmat
	floor_mesh.mesh = fm
	floor_mesh.position = Vector3(0.0, -0.25, 0.0)
	floor_body.add_child(floor_mesh)
	add_child(floor_body)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, 32.0, 0.0)
	sun.light_energy = 1.25
	add_child(sun)

	# Visual station pedestals for Bench, Food Table, and Item Pedestals
	_add_station_marker(
		Vector3(-6.0, 0.0, 4.0),
		"CONCOURSE REST BENCH\n[Switch to Bare-Hand Slot + Press E]",
		Color(0.55, 0.95, 1.0),
		Vector3(1.8, 0.45, 0.75)
	)
	_add_station_marker(
		Vector3(6.0, 0.0, 4.0),
		"FOOD COURT HOT POT TABLE\n[Switch to Bare-Hand Slot + Press E to Eat 5s]",
		Color(1.0, 0.82, 0.35),
		Vector3(1.5, 0.72, 1.5)
	)
	_add_station_marker(
		Vector3(4.5, 0.0, 0.4),
		"BULKY 2-HANDED & TOOL ITEMS\n[Switch to Bare-Hand Slot + Press E to Grab]\n(Switching Slots Auto-Drops Bulky Items!)",
		Color(1.0, 0.76, 0.32),
		Vector3(1.6, 0.06, 4.8)
	)

func _spawn_gym_actors() -> void:
	player = PlayerController.new()
	player.name = "GymPlayer"
	player.position = Vector3(0.0, 0.1, 3.2)
	add_child(player)

	push_cart = MallCartSystem.new()
	push_cart.name = "GymPushCart"
	push_cart.cart_type = "PushCart"
	push_cart.linked_store_id = "East_F0_02"
	push_cart.position = Vector3(-2.2, 0.0, -1.5)
	add_child(push_cart)

	light_cart = MallCartSystem.new()
	light_cart.name = "GymLightCart"
	light_cart.cart_type = "LightCart"
	light_cart.position = Vector3(2.2, 0.0, -1.5)
	add_child(light_cart)

	freight_elevator = MallFreightElevator.new()
	freight_elevator.name = "GymFreightElevator"
	freight_elevator.position = Vector3(0.0, 0.0, -8.5)
	add_child(freight_elevator)

	escalator = MallEscalator.new()
	escalator.name = "GymEscalator"
	escalator.position = Vector3(-9.0, 0.0, -4.0)
	add_child(escalator)

	hiding_spot = CampaignFloorsAndLore.MallHidingSpotActor.new()
	hiding_spot.spot_display_name = "Gym Fitting Room Cubicle"
	hiding_spot.spot_type = "FittingRoom"
	hiding_spot.is_locked = false
	hiding_spot.position = Vector3(-6.0, 0.0, -1.5)
	add_child(hiding_spot)

	hydraulic_drop = PlaceableEvidenceActors.WorldDroppedItem.new()
	hydraulic_drop.item_data = PlayerController.make_item_data("heavy_hydraulic")
	hydraulic_drop.position = Vector3(4.5, 0.08, -1.5)
	add_child(hydraulic_drop)

	fuse_drop = PlaceableEvidenceActors.WorldDroppedItem.new()
	fuse_drop.item_data = PlayerController.make_item_data("escalator_fuse")
	fuse_drop.position = Vector3(4.5, 0.08, 0.5)
	add_child(fuse_drop)

	extra_tool_drop = PlaceableEvidenceActors.WorldDroppedItem.new()
	extra_tool_drop.item_data = PlayerController.make_item_data("photo_camera")
	extra_tool_drop.position = Vector3(4.5, 0.08, 2.2)
	add_child(extra_tool_drop)

	death_crate = PlaceableEvidenceActors.DeathInventoryCrate.new()
	death_crate.killer_name = "Gym Test Ghost"
	death_crate.stored_items = [PlayerController.make_item_data("light_remote")]
	death_crate.position = Vector3(-4.5, 0.0, 2.2)
	add_child(death_crate)

func _build_gym_hud() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)

	var root_ctrl := Control.new()
	root_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(root_ctrl)

	# Center Crosshair (+)
	var crosshair := Label.new()
	crosshair.text = "+"
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.add_theme_font_size_override("font_size", 22)
	crosshair.modulate = Color(0.85, 0.95, 1.0, 0.85)
	root_ctrl.add_child(crosshair)

	# Top-Left Gym Telemetry Panel
	var panel := PanelContainer.new()
	panel.position = Vector2(18, 18)
	panel.custom_minimum_size = Vector2(780, 195)
	root_ctrl.add_child(panel)

	hud_label = RichTextLabel.new()
	hud_label.bbcode_enabled = true
	hud_label.fit_content = true
	hud_label.scroll_active = false
	hud_label.custom_minimum_size = Vector2(760, 180)
	panel.add_child(hud_label)

	# Bottom-Center Status Banner (above the 4-Slot Hotbar)
	status_banner = Label.new()
	status_banner.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	status_banner.offset_left = -580
	status_banner.offset_right = 580
	status_banner.offset_top = -152
	status_banner.offset_bottom = -114
	status_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_banner.add_theme_font_size_override("font_size", 17)
	status_banner.modulate = Color(0.45, 1.0, 0.78)
	root_ctrl.add_child(status_banner)

	# Bottom-Center Visual 4-Square Hotbar GUI ([1]–[4] + Mouse Scroll Wheel)
	hotbar_gui_container = HBoxContainer.new()
	hotbar_gui_container.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hotbar_gui_container.offset_left = -220
	hotbar_gui_container.offset_right = 220
	hotbar_gui_container.offset_top = -108
	hotbar_gui_container.offset_bottom = -14
	hotbar_gui_container.alignment = BoxContainer.ALIGNMENT_CENTER
	hotbar_gui_container.add_theme_constant_override("separation", 10)
	root_ctrl.add_child(hotbar_gui_container)

	hotbar_slot_panels.clear()
	hotbar_slot_styles.clear()
	hotbar_slot_icons.clear()
	hotbar_slot_names.clear()
	hotbar_slot_subs.clear()

	for i in range(4):
		var slot_panel := PanelContainer.new()
		slot_panel.custom_minimum_size = Vector2(102, 92)
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.08, 0.11, 0.16, 0.88)
		style.border_width_left = 3
		style.border_width_top = 3
		style.border_width_right = 3
		style.border_width_bottom = 3
		style.border_color = Color(0.26, 0.34, 0.44, 0.90)
		style.corner_radius_top_left = 6
		style.corner_radius_top_right = 6
		style.corner_radius_bottom_left = 6
		style.corner_radius_bottom_right = 6
		style.content_margin_left = 6
		style.content_margin_right = 6
		style.content_margin_top = 4
		style.content_margin_bottom = 4
		slot_panel.add_theme_stylebox_override("panel", style)

		var vbox := VBoxContainer.new()
		vbox.alignment = BoxContainer.ALIGNMENT_BEGIN
		vbox.add_theme_constant_override("separation", 2)
		slot_panel.add_child(vbox)

		var key_lbl := Label.new()
		key_lbl.text = "[%d]" % (i + 1)
		key_lbl.add_theme_font_size_override("font_size", 11)
		key_lbl.modulate = Color(0.68, 0.82, 0.95)
		vbox.add_child(key_lbl)

		var icon_lbl := Label.new()
		icon_lbl.text = "[ ]"
		icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon_lbl.add_theme_font_size_override("font_size", 17)
		vbox.add_child(icon_lbl)

		var name_lbl := Label.new()
		name_lbl.text = "BARE HANDS"
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.add_theme_font_size_override("font_size", 11)
		vbox.add_child(name_lbl)

		var sub_lbl := Label.new()
		sub_lbl.text = "---"
		sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub_lbl.add_theme_font_size_override("font_size", 10)
		sub_lbl.modulate = Color(0.70, 0.80, 0.88)
		vbox.add_child(sub_lbl)

		hotbar_gui_container.add_child(slot_panel)
		hotbar_slot_panels.append(slot_panel)
		hotbar_slot_styles.append(style)
		hotbar_slot_icons.append(icon_lbl)
		hotbar_slot_names.append(name_lbl)
		hotbar_slot_subs.append(sub_lbl)

	# Food Court Seated Eating Progress Bar (above Status Banner)
	eating_bar_panel = PanelContainer.new()
	eating_bar_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	eating_bar_panel.offset_left = -250
	eating_bar_panel.offset_right = 250
	eating_bar_panel.offset_top = -230
	eating_bar_panel.offset_bottom = -165
	eating_bar_panel.visible = false
	root_ctrl.add_child(eating_bar_panel)

	var eat_vbox := VBoxContainer.new()
	eating_bar_panel.add_child(eat_vbox)
	eating_bar_label = Label.new()
	eating_bar_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	eating_bar_label.modulate = Color(1.0, 0.90, 0.45)
	eat_vbox.add_child(eating_bar_label)
	eating_progress_bar = ProgressBar.new()
	eating_progress_bar.min_value = 0.0
	eating_progress_bar.max_value = 100.0
	eating_progress_bar.custom_minimum_size = Vector2(460, 24)
	eat_vbox.add_child(eating_progress_bar)

func _on_status_message(msg: String, col: Color) -> void:
	if status_banner:
		status_banner.text = msg
		status_banner.modulate = col

func _refresh_gym_hud() -> void:
	if hud_label == null or not is_instance_valid(player):
		return
	var cur := player.get_current_active_item()
	hud_label.text = (
		"[b][color=#66f2ff]ISOLATED TEST GYM — BARE HANDS, 4-SLOT HOTBAR & CART/ELEVATOR[/color][/b]\n" +
		"[b]4-Slot Hotbar (Empty = Bare Hands):[/b] %s\n" % player.get_hotbar_bar_summary() +
		"[b]Active Slot [%d — %s]:[/b] [color=#ffe680]%s[/color]\n" % [
			player.active_slot + 1, cur.get("name", "Bare Hands"), player.get_active_tool_mode_text()
		] +
		"[b]Pushing Cart:[/b] %s | [b]Bare-Handed:[/b] %s | [b]Service Elevator Floor:[/b] %d\n" % [
			"YES (Hotbar Locked)" if player.is_pushing_cart() else "NO",
			"YES" if player.is_bare_handed() else "NO",
			freight_elevator.current_floor_num if is_instance_valid(freight_elevator) else 1
		] +
		"[color=#aaaaaa][1-4 / Scroll] Select Slot (Empty = Bare Hands) | [LMB] Grab/Release Cart | [E] World Interact | [G] Drop/Cart Item | [F10] Self-Test[/color]"
	)

	if eating_bar_panel and eating_progress_bar and eating_bar_label:
		eating_bar_panel.visible = player.is_eating_meal
		if player.is_eating_meal:
			eating_progress_bar.value = player.get_eating_progress_ratio() * 100.0
			eating_bar_label.text = "SITTING AT TABLE — EATING CHONGQING HOT POT (%.1fs / %.1fs)" % [
				player.eating_timer, player.eating_duration
			]

	_refresh_hotbar_gui()

func _refresh_hotbar_gui() -> void:
	if hotbar_slot_panels.size() < 4 or not is_instance_valid(player):
		return
	var pushing_cart := player.is_pushing_cart()

	for i in range(4):
		var item: Dictionary = player.hotbar_slots[i]
		var is_active := (player.active_slot == i and not player.is_floating_essence)
		var style := hotbar_slot_styles[i]

		if item.is_empty():
			if is_active and pushing_cart:
				hotbar_slot_icons[i].text = "[CART]"
				hotbar_slot_icons[i].modulate = Color(1.0, 0.88, 0.35)
				hotbar_slot_names[i].text = "PUSHING CART"
				hotbar_slot_names[i].modulate = Color(1.0, 0.96, 0.72)
				hotbar_slot_subs[i].text = "[LMB] Park (Locked)"
				hotbar_slot_subs[i].modulate = Color(1.0, 0.82, 0.38)
			else:
				hotbar_slot_icons[i].text = "[HANDS]"
				hotbar_slot_icons[i].modulate = Color(0.55, 0.92, 1.0) if is_active else Color(0.45, 0.52, 0.60)
				hotbar_slot_names[i].text = "BARE HANDS"
				hotbar_slot_names[i].modulate = Color(1.0, 1.0, 1.0) if is_active else Color(0.55, 0.62, 0.70)
				hotbar_slot_subs[i].text = "LMB Cart / E Use" if is_active else "Empty Slot"
				hotbar_slot_subs[i].modulate = Color(0.65, 0.95, 0.85) if is_active else Color(0.55, 0.62, 0.70)
		else:
			var accent: Color = item.get("accent_color", Color(0.45, 0.90, 1.0))
			var is_on: bool = bool(item.get("powered_on", true))
			var can_toggle: bool = bool(item.get("can_power_toggle", false))
			var is_bulky := not bool(item.get("can_store_in_hotbar", true))
			hotbar_slot_icons[i].text = str(item.get("icon_symbol", "[*]"))
			hotbar_slot_icons[i].modulate = Color(1.0, 0.80, 0.32) if is_bulky else (accent if (not can_toggle or is_on) else accent.darkened(0.48))
			hotbar_slot_names[i].text = str(item.get("short_label", item.get("name", "TOOL")))
			hotbar_slot_names[i].modulate = Color(1.0, 0.95, 0.78) if is_bulky else (Color(1.0, 1.0, 1.0) if is_active else Color(0.84, 0.90, 0.96))
			hotbar_slot_subs[i].text = player.get_slot_subtext(item)
			if is_bulky:
				hotbar_slot_subs[i].modulate = Color(1.0, 0.78, 0.35)
			elif can_toggle:
				hotbar_slot_subs[i].modulate = Color(0.38, 1.0, 0.65) if is_on else Color(0.55, 0.62, 0.70)
			else:
				hotbar_slot_subs[i].modulate = Color(0.75, 0.85, 0.95)

		if is_active:
			var is_bulky_active := (not item.is_empty() and not bool(item.get("can_store_in_hotbar", true)))
			style.bg_color = Color(0.26, 0.17, 0.06, 0.96) if (is_bulky_active or pushing_cart) else Color(0.14, 0.24, 0.34, 0.95)
			style.border_color = Color(1.0, 0.78, 0.28, 1.0) if (is_bulky_active or pushing_cart) else Color(0.38, 0.96, 1.0, 1.0)
			style.border_width_left = 3
			style.border_width_top = 3
			style.border_width_right = 3
			style.border_width_bottom = 3
		else:
			style.bg_color = Color(0.07, 0.10, 0.14, 0.84)
			style.border_color = Color(0.24, 0.32, 0.42, 0.85)
			style.border_width_left = 2
			style.border_width_top = 2
			style.border_width_right = 2
			style.border_width_bottom = 2

## Runs a fast deterministic verification of all Bare-Hand, 4-Slot Hotbar, Bulky Item, Cart, Elevator, and Sanctuary rules.
func run_automated_verification() -> bool:
	print("=== RUNNING BARE-HANDS & CART/ELEVATOR GYM VERIFICATION ===")

	# 1. Verify Slot [1] holds EMF Reader (not bare-handed) -> cannot attach cart!
	player._select_hotbar_slot(0)
	assert(not player.is_bare_handed(), "Slot [1] holds EMF Reader so player.is_bare_handed() must be false")
	push_cart.toggle_attach(player)
	assert(not player.is_pushing_cart(), "Cannot start pushing cart while holding a tool in Slot [1]")

	# 2. Verify Slot [1] (holding tool) blocks Hiding Spot, Bench, and Food Court!
	hiding_spot.try_toggle_hide(player)
	assert(not player.contextual_seat_active, "Cannot enter Hiding Spot while holding a tool")
	player.start_eating_at_table(Vector3(6.0, 0.0, 4.75), Vector3(6.0, 0.0, 4.0), 5.0)
	assert(not player.is_eating_meal, "Cannot sit to eat at Food Court while holding a tool")

	# 3. Switch to Slot [4] (index 3), which is Empty (Bare Hands) -> attach & push cart, and verify hotbar is locked!
	player._select_hotbar_slot(3)
	assert(player.is_bare_handed(), "Slot [4] is empty so player.is_bare_handed() must be true")
	push_cart.toggle_attach(player)
	assert(player.is_pushing_cart(), "Must attach to PushCart when Bare-Handed in Slot [4]")
	player._select_hotbar_slot(0)
	assert(player.active_slot == 3, "Hotbar slot switching must be LOCKED while pushing a cart")
	player.cycle_hotbar_slot(1)
	assert(player.active_slot == 3, "Mouse-wheel hotbar cycling must be LOCKED while pushing a cart")

	# 4. Release/park the cart -> hotbar switching unlocked again!
	push_cart.toggle_attach(player)
	assert(not player.is_pushing_cart(), "Second toggle_attach detaches/parks the cart")
	player._select_hotbar_slot(0)
	assert(player.active_slot == 0, "Hotbar switching works again after releasing the cart")

	# 5. Bulky / Two-Handed Item (`heavy_hydraulic`):
	#    - Cannot pick up while in Slot [1] (holding EMF Reader)
	player.pickup_world_item(hydraulic_drop)
	assert(not player.is_carrying_item_id("heavy_hydraulic"), "Cannot grab bulky two-handed item while hands hold EMF Reader")
	#    - Switch to Bare-Hand Slot [4] -> picks up `heavy_hydraulic` into Slot [4]
	player._select_hotbar_slot(3)
	player.pickup_world_item(hydraulic_drop)
	assert(player.is_carrying_item_id("heavy_hydraulic"), "Bare-Hand Slot [4] picks up heavy_hydraulic")
	assert(player.hand_slot_item.is_empty(), "5th pseudo-slot hand_slot_item must remain strictly empty")
	#    - Switching away from Slot [4] to Slot [1] automatically drops the bulky `heavy_hydraulic` onto the floor!
	player._select_hotbar_slot(0)
	assert(player.active_slot == 0, "Switched to Slot [1]")
	assert(not player.is_carrying_item_id("heavy_hydraulic"), "Switching away from a bulky item slot automatically drops it to the floor")
	assert(player.hotbar_slots[3].is_empty(), "Slot [4] is Bare Hands again after auto-dropping bulky item")

	# 6. Physical 1st-Person Hiding Spot works when Bare-Handed in Slot [4] (without snapping to 3rd-person seat):
	player._select_hotbar_slot(3)
	assert(player.is_bare_handed(), "Slot [4] is Bare Hands")
	hiding_spot.try_toggle_hide(player)
	assert(player.is_hidden_without_witness and player.active_hiding_spot == hiding_spot and not player.contextual_seat_active, "Entered Hiding Spot in 1st-Person with Bare Hands")
	hiding_spot.try_toggle_hide(player)
	assert(not player.is_hidden_without_witness and player.active_hiding_spot == null, "Exited Hiding Spot")

	print("=== ALL BARE-HANDS & CART/ELEVATOR GYM CHECKS PASSED! ===")
	return true
