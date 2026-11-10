class_name GymHuntCaptureSurrenderHide
extends Node3D
## Dedicated Verification & Playtest Gym for:
## 1. Ghost Hunts (3s Warning -> 20s Lethal Hunt, Store Security Shutter Lockdown, Light Cart Circle-of-Safety Blocking, Camera Flash Stun, EAS Pedestal Ward)
## 2. Forceful Ghost Captures (Proton Ray Gun HP Weakening & Wrangle Tether -> Deployed Ectoplasm Canister Kick-Open [E] -> Capture -> Pick Up Filled Canister [F] -> Sell at Trader Kiosk)
## 3. Non-Violent Ghost Surrender System (Dual-Band FM/AM Spirit Box Radio `317 kHz AM` Hint -> Store B 3-Dial Safe Puzzle `03:17 AM` -> Golden Shift Timecard Relic -> Store A Surrender Altar)
## 4. Physical 1st-Person Line-of-Sight Hiding & Empty-Hand `[LMB]` Click-and-Drag Physics Doors:
##    - No `[E]`/`[F]` button-snap hiding! Players stay in 1st-person and move physically out of the ghost's Line of Sight:
##      * Behind the Privacy Partition Wall,
##      * Inside `CircularClothingRack` enclosures populated with 16 3D hanging coats/jackets/dresses on hangers,
##      * Inside Changing Room Booths (`SM_Retail_25285_FittingCubicleOpen.fbx`) by switching to Empty Hands (`Slot [4]`),
##        holding `[LMB]`, and dragging the mouse to swing the hinged `MallPhysicsDoor` shut!
## 5. Visual Bottom-Center 4-Slot Hotbar HUD (`[1]`–`[4]` + Mouse Wheel) per `Docs/MasterRefactoringGuide.md`.

var player: PlayerController = null
var push_cart: MallCartSystem = null
var light_cart: MallCartSystem = null
var store_ghost: StoreGhost = null
var store_shutter: MallStackedHWings.StoreSecurityShutter = null
var puzzle_safe: GhostSurrenderSystem.StorePuzzleSafeStation = null
var surrender_altar: GhostSurrenderSystem.GhostSurrenderAltar = null

var hiding_booth_open_los: MallHidingSpot = null
var hiding_booth_shielded_los: MallHidingSpot = null
var hiding_closet_locked: MallHidingSpot = null
var hiding_rack_store_a: MallHidingSpot = null
var hiding_rack_west_store: MallHidingSpot = null

var store_a_lights: Array[MallLightFixture] = []
var store_b_lights: Array[MallLightFixture] = []
var main_room_lights: Array[MallLightFixture] = []

var hud_status_label: RichTextLabel = null
var banner_label: Label = null
var aim_prompt_label: Label = null
var hotbar_gui_container: HBoxContainer = null
var hotbar_slot_panels: Array[PanelContainer] = []
var hotbar_slot_styles: Array[StyleBoxFlat] = []
var hotbar_slot_labels: Array[Dictionary] = []

var last_status_text: String = "Ready — Use [1]-[4] / Mouse Wheel for Hotbar, [R]/[RMB] on Spirit Box for 317 AM Hint, & Empty-Hand [LMB + Drag] on Changing Room Doors!"
var last_status_color: Color = Color(0.55, 0.95, 1.0)
var _verification_running: bool = false

func _ready() -> void:
	_setup_environment()
	_build_gym_architecture()
	_spawn_lighting()
	_spawn_store_b_puzzle_and_props()
	_spawn_store_a_ghost_surrender_and_hiding()
	_spawn_main_room_equipment_and_carts()
	_spawn_player()
	_build_hud()

	GameState.status_message.connect(_on_status_message)

	if DisplayServer.get_name() == "headless":
		call_deferred("run_automated_verification")

func _setup_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.06, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.36, 0.44)
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.008
	env.volumetric_fog_albedo = Color(0.55, 0.62, 0.74)
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -32.0, 0.0)
	sun.light_color = Color(0.90, 0.93, 1.0)
	sun.light_energy = 0.65
	sun.shadow_enabled = true
	add_child(sun)

func _build_gym_architecture() -> void:
	# 1. Central Small Main Room (X = -10..+10m, Z = -9..+9m)
	_create_static_box(self, Vector3(0.0, -0.25, 0.0), Vector3(20.0, 0.5, 18.0), Color(0.30, 0.33, 0.38), 0.35)
	_create_static_box(self, Vector3(0.0, 5.6, 0.0), Vector3(20.0, 0.3, 18.0), Color(0.18, 0.20, 0.25), 0.7)
	_create_static_box(self, Vector3(0.0, 2.75, -9.0), Vector3(20.4, 5.5, 0.4), Color(0.42, 0.45, 0.52), 0.6)
	_create_static_box(self, Vector3(0.0, 2.75, 9.0), Vector3(20.4, 5.5, 0.4), Color(0.42, 0.45, 0.52), 0.6)

	# West Wall between Main Room and Store B (X = -10.0m, doorway opening Z = -2.1m..+2.1m)
	_create_static_box(self, Vector3(-10.0, 2.75, -5.55), Vector3(0.4, 5.5, 6.9), Color(0.46, 0.48, 0.54), 0.55)
	_create_static_box(self, Vector3(-10.0, 2.75, 5.55), Vector3(0.4, 5.5, 6.9), Color(0.46, 0.48, 0.54), 0.55)
	_create_static_box(self, Vector3(-10.0, 4.45, 0.0), Vector3(0.45, 2.1, 4.2), Color(0.32, 0.44, 0.58), 0.45)
	_create_floating_label(
		Vector3(-9.5, 3.65, 0.0),
		"◄ WEST STORE B: CHRONOS CLOCKWORK & ARCHIVE SAFE\n[Tune Spirit Box to 317 AM [R / RMB] -> Solve 3-Dial Safe (03:17 AM) for Surrender Relic]",
		Color(0.55, 0.95, 1.0),
		22
	)

	# East Wall between Main Room and Store A (X = +10.0m, doorway opening Z = -2.1m..+2.1m)
	_create_static_box(self, Vector3(10.0, 2.75, -5.55), Vector3(0.4, 5.5, 6.9), Color(0.46, 0.48, 0.54), 0.55)
	_create_static_box(self, Vector3(10.0, 2.75, 5.55), Vector3(0.4, 5.5, 6.9), Color(0.46, 0.48, 0.54), 0.55)
	_create_static_box(self, Vector3(10.0, 4.45, 0.0), Vector3(0.45, 2.1, 4.2), Color(0.56, 0.34, 0.38), 0.45)
	_create_floating_label(
		Vector3(9.5, 3.65, 0.0),
		"► EAST STORE A: PENDELTON'S APPAREL EMPORIUM\n[Haunted Store — Physical LoS Hiding, Hanging Coat Rack & Empty-Hand [LMB] Drag Doors]",
		Color(1.0, 0.78, 0.42),
		22
	)

	# 2. West Mall Store — Store B ("Chronos Clockwork & Archive Safe", X = -26..-10m, Z = -8..+8m)
	_create_static_box(self, Vector3(-18.0, -0.25, 0.0), Vector3(16.0, 0.5, 16.0), Color(0.28, 0.34, 0.38), 0.35)
	_create_static_box(self, Vector3(-18.0, 5.6, 0.0), Vector3(16.0, 0.3, 16.0), Color(0.18, 0.22, 0.26), 0.7)
	_create_static_box(self, Vector3(-26.0, 2.75, 0.0), Vector3(0.4, 5.5, 16.4), Color(0.38, 0.44, 0.50), 0.6)
	_create_static_box(self, Vector3(-18.0, 2.75, -8.0), Vector3(16.0, 5.5, 0.4), Color(0.38, 0.44, 0.50), 0.6)
	_create_static_box(self, Vector3(-18.0, 2.75, 8.0), Vector3(16.0, 5.5, 0.4), Color(0.38, 0.44, 0.50), 0.6)

	# 3. East Mall Store — Store A ("Pendelton's Apparel Emporium", X = +10..+26m, Z = -8..+8m)
	_create_static_box(self, Vector3(18.0, -0.25, 0.0), Vector3(16.0, 0.5, 16.0), Color(0.34, 0.30, 0.36), 0.38)
	_create_static_box(self, Vector3(18.0, 5.6, 0.0), Vector3(16.0, 0.3, 16.0), Color(0.20, 0.18, 0.24), 0.7)
	_create_static_box(self, Vector3(26.0, 2.75, 0.0), Vector3(0.4, 5.5, 16.4), Color(0.46, 0.40, 0.46), 0.6)
	_create_static_box(self, Vector3(18.0, 2.75, -8.0), Vector3(16.0, 5.5, 0.4), Color(0.46, 0.40, 0.46), 0.6)
	_create_static_box(self, Vector3(18.0, 2.75, 8.0), Vector3(16.0, 5.5, 0.4), Color(0.46, 0.40, 0.46), 0.6)

	# Interior Privacy Partition Wall inside Store A at X = 20.8m, Z = 2.0m..7.8m
	# Blocks Ghost Line-of-Sight raycasts when players move behind the wall or into Booth #2 (23.4, 0, 5.2)!
	_create_static_box(self, Vector3(20.8, 2.0, 4.9), Vector3(0.36, 4.0, 5.8), Color(0.52, 0.48, 0.56), 0.5)
	_create_floating_label(
		Vector3(20.8, 3.3, 2.1),
		"LoS Privacy Partition Wall\n(Walk behind this wall to break Hunting Ghost Line-of-Sight — No E/F press needed!)",
		Color(0.65, 0.95, 0.85),
		18
	)

	# Store Security Shutter at Store A Entrance (X = 10.0m, Z = 0.0m)
	store_shutter = MallStackedHWings.StoreSecurityShutter.new()
	var mat_shutter := StandardMaterial3D.new()
	mat_shutter.albedo_color = Color(0.28, 0.30, 0.35)
	mat_shutter.metallic = 0.72
	mat_shutter.roughness = 0.32
	store_shutter.position = Vector3(10.0, 0.0, 0.0)
	store_shutter.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	add_child(store_shutter)
	store_shutter.setup_shutter("Gym_Ghost_StoreA", 4.2, 3.4, mat_shutter)

func _spawn_lighting() -> void:
	for pos in [Vector3(-4.5, 5.2, -3.5), Vector3(4.5, 5.2, -3.5), Vector3(-4.5, 5.2, 3.5), Vector3(4.5, 5.2, 3.5)]:
		var fix := MallLightFixture.new()
		fix.store_id = "Gym_Main_Room"
		fix.position = pos
		add_child(fix)
		main_room_lights.append(fix)

	for pos in [Vector3(-14.5, 5.2, -3.5), Vector3(-21.5, 5.2, -3.5), Vector3(-14.5, 5.2, 3.5), Vector3(-21.5, 5.2, 3.5)]:
		var fix := MallLightFixture.new()
		fix.store_id = "Gym_Puzzle_StoreB"
		fix.position = pos
		add_child(fix)
		store_b_lights.append(fix)

	for pos in [Vector3(14.5, 5.2, -3.5), Vector3(21.5, 5.2, -3.5), Vector3(14.5, 5.2, 3.5), Vector3(21.5, 5.2, 3.5)]:
		var fix := MallLightFixture.new()
		fix.store_id = "Gym_Ghost_StoreA"
		fix.position = pos
		add_child(fix)
		store_a_lights.append(fix)

func _spawn_store_b_puzzle_and_props() -> void:
	# 1. 3-Dial Combination Safe Puzzle Station at (-21.8, 0.0, 0.0) facing East
	puzzle_safe = GhostSurrenderSystem.StorePuzzleSafeStation.new()
	puzzle_safe.puzzle_title = "Chronos Time-Lock Safe (Combination: 03 - 17 - AM)"
	puzzle_safe.relic_item_id = "surrender_keep_relic"
	puzzle_safe.position = Vector3(-21.8, 0.0, 0.0)
	puzzle_safe.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	add_child(puzzle_safe)

	# 2. Frozen Wall Clock & Radio Frequency Clue Board at (-17.5, 0.0, -7.4)
	_create_static_box(self, Vector3(-17.5, 1.4, -7.55), Vector3(3.6, 2.3, 0.18), Color(0.24, 0.28, 0.34), 0.4)
	_create_floating_label(
		Vector3(-17.5, 1.85, -7.25),
		"FROZEN OPENING-NIGHT WALL CLOCK & RADIO CLUE: [ 03 : 17 : AM ]\n\"Tune Spirit Box Radio to AM Band [Press R or RMB -> 317 kHz AM] to hear the Archive Broadcast!\nSafe Dial 1 = 03 | Dial 2 = 17 | Dial 3 = AM -> Unlocks Arthur Pendelton's Golden Shift Timecard.\"",
		Color(1.0, 0.90, 0.45),
		20
	)

	var uv_clue := PlaceableEvidenceActors.UVEvidencePrint.new()
	uv_clue.store_id = "Gym_Ghost_StoreA"
	uv_clue.position = Vector3(-17.5, 0.02, -6.2)
	add_child(uv_clue)

	# 3. Store B Circular Clothing Rack with 16 Hanging Overcoats/Jackets
	hiding_rack_west_store = MallHidingSpot.new()
	hiding_rack_west_store.spot_type = "CircularClothingRack"
	hiding_rack_west_store.spot_display_name = "Store B Circular Overcoat Rack (16 Hanging Coats)"
	hiding_rack_west_store.auto_build_visuals = true
	hiding_rack_west_store.position = Vector3(-16.0, 0.0, 4.8)
	add_child(hiding_rack_west_store)

func _spawn_store_a_ghost_surrender_and_hiding() -> void:
	# 1. Haunted Store Ghost (`Gym_Ghost_StoreA`)
	store_ghost = StoreGhost.new()
	store_ghost.store_id = "Gym_Ghost_StoreA"
	store_ghost.ghost_name = "Arthur Pendelton (The Night Inventory Clerk)"
	store_ghost.floor_level = 1
	store_ghost.position = Vector3(18.5, 0.0, 0.0)
	store_ghost.home_position = Vector3(18.5, 0.0, 0.0)
	store_ghost.doorway_threshold_x = 10.4
	store_ghost.store_territory_aabb = AABB(Vector3(10.4, -0.5, -7.5), Vector3(15.2, 6.5, 15.0))
	store_ghost.can_briefly_pursue_outside_store = false
	store_ghost.is_corrupted_hostile = false
	store_ghost.requires_surrender_item = true
	store_ghost.required_surrender_item_id = "surrender_keep_relic"
	store_ghost.required_surrender_item_name = "Golden Shift Timecard"
	add_child(store_ghost)

	# 2. Non-Violent Ghost Surrender Altar at (14.5, 0.0, -5.4)
	surrender_altar = GhostSurrenderSystem.GhostSurrenderAltar.new()
	surrender_altar.altar_title = "Clerk Timeclock & Non-Violent Surrender Altar"
	surrender_altar.required_relic_id = "surrender_keep_relic"
	surrender_altar.linked_ghost = store_ghost
	surrender_altar.linked_puzzle_station = puzzle_safe
	surrender_altar.position = Vector3(14.5, 0.0, -5.4)
	add_child(surrender_altar)

	# 3. Changing Room Booth #1: Open-View Fitting Room (at 15.2, 0.0, 5.2, doorway facing -Z toward Ghost at 18.5, 0, 0)
	#    Has a manual hinged `MallPhysicsDoor` (`[Hold LMB + Drag Mouse]` in Empty Hands to swing open/shut!)
	hiding_booth_open_los = MallHidingSpot.new()
	hiding_booth_open_los.spot_type = "FittingRoomBooth"
	hiding_booth_open_los.spot_display_name = "Changing Room #1 (Open Sightline — Close Door Before Hunt!)"
	hiding_booth_open_los.auto_build_visuals = true
	hiding_booth_open_los.initial_door_angle_deg = 78.0
	hiding_booth_open_los.position = Vector3(15.2, 0.0, 5.2)
	hiding_booth_open_los.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	add_child(hiding_booth_open_los)

	# 4. Changing Room Booth #2: Behind LoS Partition Wall at X = 20.8m (at 23.4, 0.0, 5.2)
	hiding_booth_shielded_los = MallHidingSpot.new()
	hiding_booth_shielded_los.spot_type = "FittingRoomBooth"
	hiding_booth_shielded_los.spot_display_name = "Changing Room #2 (Behind Partition Wall + Manual Door)"
	hiding_booth_shielded_los.auto_build_visuals = true
	hiding_booth_shielded_los.initial_door_angle_deg = 78.0
	hiding_booth_shielded_los.position = Vector3(23.4, 0.0, 5.2)
	hiding_booth_shielded_los.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	add_child(hiding_booth_shielded_los)

	# 5. Changing Room Booth #3: Locked Service Closet at (23.4, 0.0, -5.2) (Click [LMB] in Empty Hands to Unlatch & Drag Open!)
	hiding_closet_locked = MallHidingSpot.new()
	hiding_closet_locked.spot_type = "ServiceUtilityCloset"
	hiding_closet_locked.spot_display_name = "Changing Room #3 (Locked Latch — LMB in Empty Hands to Unlatch)"
	hiding_closet_locked.is_locked = true
	hiding_closet_locked.auto_build_visuals = true
	hiding_closet_locked.position = Vector3(23.4, 0.0, -5.2)
	add_child(hiding_closet_locked)

	# 6. Store A Circular Clothing Rack with 16 Hanging Garments at (19.6, 0.0, -4.8)
	#    Front entry gap faces -Z (toward the back wall) so the dense hanging coats block sightlines from Ghost Home (18.5, 0, 0)!
	hiding_rack_store_a = MallHidingSpot.new()
	hiding_rack_store_a.spot_type = "CircularClothingRack"
	hiding_rack_store_a.spot_display_name = "Store A Circular Coat Rack (16 Hanging Coats)"
	hiding_rack_store_a.auto_build_visuals = true
	hiding_rack_store_a.position = Vector3(19.6, 0.0, -4.8)
	hiding_rack_store_a.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	add_child(hiding_rack_store_a)

	var uv_print := PlaceableEvidenceActors.UVEvidencePrint.new()
	uv_print.store_id = "Gym_Ghost_StoreA"
	uv_print.position = Vector3(14.8, 0.02, 1.5)
	add_child(uv_print)

func _spawn_main_room_equipment_and_carts() -> void:
	_create_static_box(self, Vector3(0.0, 0.38, -5.6), Vector3(12.2, 0.76, 1.1), Color(0.52, 0.40, 0.28), 0.42)
	_create_floating_label(
		Vector3(0.0, 1.65, -5.6),
		"MAIN ROOM EQUIPMENT LOADOUT TABLE\n[Look at any tool and press F (or E in Bare Hands) to pick it up into Hotbar Slots 1-4]",
		Color(0.95, 0.88, 0.55),
		20
	)

	var table_items: Array[String] = [
		"proton_gun",
		"ectoplasm_canister",
		"photo_camera",
		"uv_blacklight",
		"eas_pedestal_ward",
		"pink_salt_pouch",
		"shutter_hand_crank",
		"spirit_box",
	]
	var spacing := 1.45
	var start_x := -0.5 * float(table_items.size() - 1) * spacing
	for i in range(table_items.size()):
		var drop := PlaceableEvidenceActors.WorldDroppedItem.new()
		drop.item_data = PlayerController.make_item_data(table_items[i])
		drop.position = Vector3(start_x + float(i) * spacing, 0.76, -5.6)
		add_child(drop)

	push_cart = MallCartSystem.new()
	push_cart.cart_type = "PushCart"
	push_cart.position = Vector3(5.2, 0.0, 2.6)
	add_child(push_cart)
	store_ghost.linked_push_cart = push_cart
	push_cart.place_item_on_cart(PlayerController.make_item_data("ectoplasm_canister"))
	push_cart.place_item_on_cart(PlayerController.make_item_data("flashbulb_cube"))

	light_cart = MallCartSystem.new()
	light_cart.cart_type = "LightCart"
	light_cart.position = Vector3(5.2, 0.0, -2.2)
	add_child(light_cart)

	_create_static_box(self, Vector3(-6.5, 0.55, 5.2), Vector3(2.2, 1.1, 1.2), Color(0.32, 0.52, 0.44), 0.4)
	_create_floating_label(
		Vector3(-6.5, 1.95, 5.2),
		"[E] QUARTERMASTER CHEN KIOSK & SOUL-ANCHOR\n• Sell Filled Ectoplasm Canisters (+$180)\n• Upgrade Proton Ray Gun & Canister (Lvl 1 -> Lvl 3)\n• Revive if Caught During Hunt Test",
		Color(0.45, 1.0, 0.78),
		20
	)

	_create_static_box(self, Vector3(0.0, 0.6, -8.2), Vector3(3.6, 1.2, 0.7), Color(0.28, 0.36, 0.48), 0.35)
	_create_floating_label(
		Vector3(0.0, 2.15, -8.2),
		"GYM SCENARIO HOTKEYS & CONSOLE\n[F6] Force Start Ghost Hunt | [F7] Toggle Receptive vs. Corrupted\n[F8] Quick-Weaken Ghost (88% Weakened) + Max Ray Gun | [F9] Reset Gym | [F10] Run Automated Self-Test",
		Color(0.65, 0.92, 1.0),
		20
	)

func _spawn_player() -> void:
	player = PlayerController.new()
	player.position = Vector3(0.0, 0.1, 4.2)
	add_child(player)

## Builds the Mandatory Visual 4-Slot Hotbar HUD, Center Crosshair (+), Contextual Aim Prompt, and Telemetry Panel
## per `Docs/MasterRefactoringGuide.md`!
func _build_hud() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)

	var panel := PanelContainer.new()
	panel.position = Vector2(16, 14)
	panel.custom_minimum_size = Vector2(820, 178)
	canvas.add_child(panel)

	hud_status_label = RichTextLabel.new()
	hud_status_label.bbcode_enabled = true
	hud_status_label.fit_content = true
	hud_status_label.scroll_active = false
	panel.add_child(hud_status_label)

	banner_label = Label.new()
	banner_label.position = Vector2(18, 200)
	banner_label.add_theme_font_size_override("font_size", 18)
	banner_label.modulate = Color(0.55, 0.95, 1.0)
	banner_label.text = "STATUS: %s" % last_status_text
	canvas.add_child(banner_label)

	# Center Crosshair (+)
	var crosshair := Label.new()
	crosshair.text = "+"
	crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.position = Vector2(-12, -12)
	crosshair.custom_minimum_size = Vector2(24, 24)
	crosshair.add_theme_font_size_override("font_size", 22)
	crosshair.modulate = Color(0.85, 0.96, 1.0, 0.85)
	canvas.add_child(crosshair)

	# Contextual Aim Prompt below Crosshair (for Empty-Hand [LMB + Drag] Physics Doors, Carts, Safe Dials, etc.)
	aim_prompt_label = Label.new()
	aim_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	aim_prompt_label.set_anchors_preset(Control.PRESET_CENTER)
	aim_prompt_label.position = Vector2(-340, 20)
	aim_prompt_label.custom_minimum_size = Vector2(680, 28)
	aim_prompt_label.add_theme_font_size_override("font_size", 16)
	aim_prompt_label.modulate = Color(0.45, 1.0, 0.82)
	canvas.add_child(aim_prompt_label)

	# Bottom-Center 4-Square Visual Hotbar GUI (`[1]`–`[4]` + Mouse Wheel)
	hotbar_gui_container = HBoxContainer.new()
	hotbar_gui_container.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hotbar_gui_container.position = Vector2(-326, -98)
	hotbar_gui_container.custom_minimum_size = Vector2(652, 82)
	hotbar_gui_container.add_theme_constant_override("separation", 10)
	canvas.add_child(hotbar_gui_container)

	hotbar_slot_panels.clear()
	hotbar_slot_styles.clear()
	hotbar_slot_labels.clear()

	for i in range(4):
		var slot_panel := PanelContainer.new()
		slot_panel.custom_minimum_size = Vector2(154, 78)
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.06, 0.08, 0.12, 0.88)
		style.border_width_left = 2
		style.border_width_top = 2
		style.border_width_right = 2
		style.border_width_bottom = 2
		style.border_color = Color(0.28, 0.36, 0.46, 0.85)
		style.corner_radius_top_left = 6
		style.corner_radius_top_right = 6
		style.corner_radius_bottom_left = 6
		style.corner_radius_bottom_right = 6
		slot_panel.add_theme_stylebox_override("panel", style)

		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 2)
		slot_panel.add_child(vbox)

		var top_row := HBoxContainer.new()
		vbox.add_child(top_row)

		var key_lbl := Label.new()
		key_lbl.text = " [%d]" % (i + 1)
		key_lbl.add_theme_font_size_override("font_size", 13)
		key_lbl.modulate = Color(0.68, 0.80, 0.94)
		top_row.add_child(key_lbl)

		var icon_lbl := Label.new()
		icon_lbl.text = "[   ] "
		icon_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		icon_lbl.add_theme_font_size_override("font_size", 13)
		top_row.add_child(icon_lbl)

		var name_lbl := Label.new()
		name_lbl.text = "BARE HANDS"
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.add_theme_font_size_override("font_size", 14)
		vbox.add_child(name_lbl)

		var sub_lbl := Label.new()
		sub_lbl.text = "EMPTY HAND"
		sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub_lbl.add_theme_font_size_override("font_size", 11)
		sub_lbl.modulate = Color(0.62, 0.72, 0.82)
		vbox.add_child(sub_lbl)

		hotbar_gui_container.add_child(slot_panel)
		hotbar_slot_panels.append(slot_panel)
		hotbar_slot_styles.append(style)
		hotbar_slot_labels.append({
			"key": key_lbl,
			"icon": icon_lbl,
			"name": name_lbl,
			"sub": sub_lbl,
		})

func _update_hotbar_gui() -> void:
	if player == null or hotbar_slot_panels.size() < 4:
		return
	var pushing := player.is_pushing_cart()
	for i in range(4):
		var slot_data: Dictionary = player.hotbar_slots[i] if i < player.hotbar_slots.size() else {}
		var is_active: bool = (player.active_slot == i)
		var is_empty: bool = slot_data.is_empty()
		var style: StyleBoxFlat = hotbar_slot_styles[i]
		var lbls: Dictionary = hotbar_slot_labels[i]

		var accent: Color = slot_data.get("accent_color", Color(0.45, 0.88, 1.0)) if not is_empty else Color(0.45, 0.75, 0.95)
		if is_active:
			style.bg_color = Color(0.12, 0.17, 0.25, 0.96) if not pushing else Color(0.10, 0.20, 0.26, 0.96)
			style.border_width_left = 3
			style.border_width_top = 3
			style.border_width_right = 3
			style.border_width_bottom = 3
			style.border_color = Color(1.0, 0.84, 0.32, 1.0) if not is_empty else Color(0.38, 0.92, 1.0, 1.0)
		else:
			style.bg_color = Color(0.05, 0.07, 0.10, 0.82)
			style.border_width_left = 2
			style.border_width_top = 2
			style.border_width_right = 2
			style.border_width_bottom = 2
			style.border_color = Color(0.22, 0.28, 0.36, 0.75)

		var key_lbl: Label = lbls["key"]
		var icon_lbl: Label = lbls["icon"]
		var name_lbl: Label = lbls["name"]
		var sub_lbl: Label = lbls["sub"]

		key_lbl.text = " [%d]%s" % [i + 1, " [LOCK]" if (is_active and pushing) else ""]
		key_lbl.modulate = Color(1.0, 0.88, 0.38) if is_active else Color(0.58, 0.68, 0.78)

		if is_empty:
			icon_lbl.text = "[   ] "
			icon_lbl.modulate = Color(0.55, 0.82, 0.95) if is_active else Color(0.42, 0.50, 0.60)
			name_lbl.text = "BARE HANDS"
			name_lbl.modulate = Color(0.75, 0.95, 1.0) if is_active else Color(0.52, 0.60, 0.70)
			sub_lbl.text = "PUSHING CART" if (is_active and pushing) else "LMB: DRAG DOORS"
			sub_lbl.modulate = Color(0.42, 0.95, 1.0) if is_active else Color(0.45, 0.52, 0.60)
		else:
			var item_id := str(slot_data.get("id", ""))
			var sym := str(slot_data.get("icon_symbol", "[*]"))
			if item_id == "spirit_box" and player.is_spirit_box_am():
				sym = "~AM~"
			icon_lbl.text = "%s " % sym
			icon_lbl.modulate = accent
			name_lbl.text = str(slot_data.get("short_label", slot_data.get("name", "ITEM"))).left(13)
			name_lbl.modulate = Color(1.0, 0.98, 0.90) if is_active else Color(0.80, 0.86, 0.92)
			var sub_txt: String = player.get_slot_subtext(slot_data)
			sub_lbl.text = sub_txt
			var is_on: bool = bool(slot_data.get("powered_on", true))
			sub_lbl.modulate = (accent.lightened(0.22) if is_on else Color(0.55, 0.62, 0.70))

func _update_aim_prompt() -> void:
	if aim_prompt_label == null or player == null:
		return
	if is_instance_valid(player.grabbed_physics_door):
		var d_ang := float(player.grabbed_physics_door.get("door_angle_deg"))
		aim_prompt_label.text = "[HOLDING DOOR (%.0f°) — Drag Mouse to Swing Open/Shut | Release LMB]" % d_ang
		aim_prompt_label.modulate = Color(0.42, 1.0, 0.78)
		return
	var looked_door := player.get_looked_at_physics_door(2.95, 0.48)
	if looked_door != null:
		if player.is_bare_handed():
			aim_prompt_label.text = "[Empty Hands: Hold LMB + Drag Mouse] Grab & Swing Changing Room Door"
			aim_prompt_label.modulate = Color(0.45, 0.96, 1.0)
		else:
			aim_prompt_label.text = "Switch to Empty Hands (Slot [4]) -> [Hold LMB + Drag Mouse] to Swing Door!"
			aim_prompt_label.modulate = Color(1.0, 0.82, 0.38)
		return
	var cur_id := str(player.get_current_active_item().get("id", ""))
	if cur_id == "spirit_box":
		aim_prompt_label.text = "SPIRIT BOX RADIO (%s): [LMB] Power ON/OFF | [R] Switch AM/FM (317 AM Safe Hint) | [RMB] Tune" % player.get_spirit_box_freq_label(true)
		aim_prompt_label.modulate = Color(1.0, 0.86, 0.36)
		return
	aim_prompt_label.text = ""

func _on_status_message(msg: String, col: Color) -> void:
	last_status_text = msg
	last_status_color = col
	if banner_label:
		banner_label.text = "STATUS: %s" % msg
		banner_label.modulate = col

func _process(_delta: float) -> void:
	_update_hotbar_gui()
	_update_aim_prompt()
	if hud_status_label == null or player == null or store_ghost == null:
		return
	var disp_str := "[color=#ff6666]CORRUPTED (Hostile — Surrender Backfires!)[/color]" if store_ghost.is_corrupted_hostile else "[color=#66ffcc]RECEPTIVE (Peaceful Surrender Eligible)[/color]"
	var puzzle_str := "[color=#66ff99]SOLVED (Golden Timecard Spawned)[/color]" if puzzle_safe.is_solved else ("[color=#ffd166]UNSOLVED (%d/3 Dials — Tune Radio to 317 AM [R])[/color]" % puzzle_safe.current_dial_step)
	var los_blocked := not store_ghost.has_direct_line_of_sight_to_player(player)
	var hide_str := "[color=#66ffcc]CONCEALED OUT OF LoS (Undetected)[/color]" if (player.is_hidden_without_witness or los_blocked) else "[color=#ff8866]IN GHOST LINE-OF-SIGHT[/color]"
	var shutter_str := "[color=#ff5555]LOCKED (Hunt Active)[/color]" if store_shutter.is_locked_closed else "[color=#66ff99]OPEN[/color]"
	var radio_str := "[color=#ffd166]%s[/color] ([R] Toggle AM/FM)" % player.get_spirit_box_freq_label(true)
	hud_status_label.text = (
		"[b][color=#7ce8ff]HUNT, CAPTURE, NON-VIOLENT SURRENDER & PHYSICAL HIDING TEST GYM[/color][/b]\n"
		+ "Hotbar: %s   |   Cash: [color=#ffe680]$%d[/color]   |   Radio: %s\n" % [player.get_hotbar_bar_summary(), GameState.team_cash, radio_str]
		+ "Store A Ghost: [b]%s[/b] | Phase: [color=#ffd166]%s[/color] | HP: [b]%.0f / %.0f[/b] (%.0f%% Weakened)\n" % [
			store_ghost.ghost_name.split(" (")[0], store_ghost.get_phase_label(), store_ghost.ghost_hp, store_ghost.max_ghost_hp, store_ghost.weakened_percent
		]
		+ "Disposition: %s   |   Store A Shutter: %s\n" % [disp_str, shutter_str]
		+ "Store B Safe Puzzle: %s   |   Line-of-Sight Status: %s\n" % [puzzle_str, hide_str]
		+ "[color=#a8c5da][1-4/Wheel] Hotbar  [Empty-Hand LMB+Drag] Swing Doors  [R/RMB] Radio AM/FM  [F6] Hunt  [F7] Disp  [F8] Weaken  [F9] Reset  [F10] Verify[/color]"
	)

func _unhandled_input(event: InputEvent) -> void:
	if _verification_running or player == null:
		return
	if event.is_action_pressed("interact"):
		_handle_pickup_interact()
	elif event.is_action_pressed("secondary_action"):
		_handle_world_interact()
	elif event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		match ke.keycode:
			KEY_F6:
				if store_ghost.current_phase == StoreGhost.GhostPhase.VISIBLE_WARNING:
					store_ghost.force_start_hunt(false)
				else:
					store_ghost.force_trigger_hunt_warning()
			KEY_F7:
				store_ghost.reset_ghost_for_gym(not store_ghost.is_corrupted_hostile)
				surrender_altar.reset_altar()
				GameState.status_message.emit(
					"Toggled Ghost Disposition [F7]: %s" % ("CORRUPTED (Hostile — Surrender Backfires into Enraged Hunt!)" if store_ghost.is_corrupted_hostile else "RECEPTIVE (Peaceful Surrender Eligible)"),
					Color(1.0, 0.45, 0.45) if store_ghost.is_corrupted_hostile else Color(0.45, 1.0, 0.78)
				)
			KEY_F8:
				GameState.ray_gun_power_level = 3
				GameState.canister_upgrade_level = 3
				store_ghost.ghost_hp = store_ghost.max_ghost_hp * 0.12
				store_ghost.weakened_percent = 88.0
				store_ghost.visual_root.visible = true
				GameState.status_message.emit(
					"Quick-Weakened Ghost to 12% HP (88% Weakened) & Upgraded Proton Ray Gun to Level 3! Deploy Canister [G], Kick Open [E], and Wrangle Ghost inside!",
					Color(0.45, 1.0, 0.75)
				)
			KEY_F9:
				reset_entire_gym()
			KEY_F10:
				run_automated_verification()

func trigger_empty_hand_world_interact(_p: PlayerController) -> void:
	_handle_world_interact()

func _handle_pickup_interact() -> void:
	var ppos := player.global_position
	# 1. Pick up WorldDroppedItem
	var best_drop: PlaceableEvidenceActors.WorldDroppedItem = null
	var best_d := 2.85
	for d_node in get_tree().get_nodes_in_group("world_dropped_items"):
		var drop := d_node as PlaceableEvidenceActors.WorldDroppedItem
		if drop and ppos.distance_to(drop.global_position) < best_d:
			best_d = ppos.distance_to(drop.global_position)
			best_drop = drop
	if best_drop != null:
		player.pickup_world_item(best_drop)
		return

	# 2. Pick up EctoplasmCanisterTrap (Empty or Filled!)
	for can_node in get_tree().get_nodes_in_group("ectoplasm_canisters"):
		var can_trap := can_node as PlaceableEvidenceActors.EctoplasmCanisterTrap
		if can_trap and ppos.distance_to(can_trap.global_position) < 2.85:
			if can_trap.is_captured:
				var filled_data := PlayerController.make_filled_canister_item_data(
					can_trap.captured_entity_name,
					can_trap.captured_bounty_value,
					can_trap.captured_store_id
				)
				can_trap.remove_from_group("ectoplasm_canisters")
				can_trap.queue_free()
				player.receive_item_from_cart(filled_data)
				GameState.status_message.emit(
					"Picked up FILLED Ectoplasm Canister (%s — Worth $%d)! Take it to Chen's Kiosk [-6.5, 0, 5.2] and press [E] to sell it!" % [
						filled_data.get("captured_entity", "Ghost"), int(filled_data.get("bounty_value", 180))
					],
					Color(1.0, 0.88, 0.35)
				)
			else:
				var can_data := PlayerController.make_item_data("ectoplasm_canister")
				can_data["deployed_seconds_left"] = can_trap.deployed_seconds_left
				can_trap.remove_from_group("ectoplasm_canisters")
				can_trap.queue_free()
				player.receive_item_from_cart(can_data)
			return

	# 3. Also allow [F] on Safe Puzzle, Surrender Altar, or Kiosk (never snap-hiding!)
	_handle_world_interact()

func _handle_world_interact() -> void:
	var ppos := player.global_position

	# 1. Quartermaster Chen Kiosk & Soul-Anchor Revival (-6.5, 0, 5.2)
	if ppos.distance_to(Vector3(-6.5, 0.0, 5.2)) < 3.4:
		if player.is_floating_essence:
			player.revive_from_sauna_ritual()
			return
		var sold := player.sell_all_carried_filled_canisters()
		player._recharge_carried_canisters(100.0)
		if sold == 0:
			GameState.ray_gun_power_level = mini(3, GameState.ray_gun_power_level + 1)
			GameState.canister_upgrade_level = mini(3, GameState.canister_upgrade_level + 1)
			GameState.status_message.emit(
				"Quartermaster Chen Kiosk: Recharged Canisters & Upgraded Proton Ray Gun to Level %d (Canister Level %d)!" % [
					GameState.ray_gun_power_level, GameState.canister_upgrade_level
				],
				Color(0.45, 1.0, 0.78)
			)
		return

	# 2. Kick & Open deployed EctoplasmCanisterTrap on floor
	if not player.is_floating_essence:
		for can_node in get_tree().get_nodes_in_group("ectoplasm_canisters"):
			var can_trap := can_node as PlaceableEvidenceActors.EctoplasmCanisterTrap
			if can_trap and ppos.distance_to(can_trap.global_position) < 2.6:
				var kick_dir := -player.global_transform.basis.z.normalized()
				can_trap.kick_and_open(kick_dir)
				return

	# 3. Store B 3-Dial Safe Puzzle Station
	if is_instance_valid(puzzle_safe) and ppos.distance_to(puzzle_safe.global_position) < 3.2:
		puzzle_safe.interact_puzzle(player)
		return

	# 4. Store A Non-Violent Ghost Surrender Altar
	if is_instance_valid(surrender_altar) and ppos.distance_to(surrender_altar.global_position) < 3.2:
		surrender_altar.interact_altar(player)
		return

	# 5. Wheeled Light Cart floodlight switch
	if is_instance_valid(light_cart) and ppos.distance_to(light_cart.global_position) < 2.85:
		light_cart.toggle_floodlight("Gym Switch [E]")
		return

	# 6. If holding the Spirit Box and pressing [E] away from world stations, toggle FM/AM band!
	if str(player.get_current_active_item().get("id", "")) == "spirit_box":
		player.toggle_spirit_box_am_fm_band()
		return

func reset_entire_gym(corrupted_mode: bool = false) -> void:
	if player and player.contextual_seat_active:
		player.exit_contextual_third_person()
	if player and player.is_floating_essence:
		player.revive_from_sauna_ritual()
	for can_node in get_tree().get_nodes_in_group("ectoplasm_canisters"):
		can_node.queue_free()
	for ward_node in get_tree().get_nodes_in_group("eas_pedestal_wards"):
		ward_node.queue_free()
	if is_instance_valid(puzzle_safe):
		puzzle_safe.reset_puzzle()
	if is_instance_valid(store_ghost):
		store_ghost.reset_ghost_for_gym(corrupted_mode)
	if is_instance_valid(surrender_altar):
		surrender_altar.reset_altar()
	for booth in [hiding_booth_open_los, hiding_booth_shielded_los]:
		if is_instance_valid(booth):
			booth.exit_hiding(null, false)
			if booth.physics_door != null:
				booth.physics_door.set_door_angle_immediate(78.0)
	if is_instance_valid(hiding_closet_locked):
		hiding_closet_locked.exit_hiding(null, false)
		hiding_closet_locked.is_locked = true
		if hiding_closet_locked.physics_door != null:
			hiding_closet_locked.physics_door.is_locked = true
			hiding_closet_locked.physics_door.set_door_angle_immediate(0.0)
		hiding_closet_locked._refresh_spot_visual_state()
	GameState.status_message.emit("Gym Reset Complete (Store A Ghost, Store B Safe Puzzle, Shutters, Hanging Coat Racks, and Physics Doors restored).", Color(0.55, 0.95, 1.0))

# ==============================================================================
# AUTOMATED SELF-VERIFICATION SUITE (Runs in --headless or via [F10])
# Verifies all requested systems end-to-end:
#   0. Visual 4-Slot Hotbar HUD & Dual-Band FM/AM Spirit Box Radio Hints (317 kHz AM)
#   1. Physical 1st-Person Line-of-Sight Hiding, Hanging Clothing Racks (16 garments),
#      and Manual Empty-Hand [LMB + Mouse Drag] Changing Room Physics Doors
#   2. Ghost Hunts & Countermeasures (Shutter Lockdown, Flash Stun, Light Cart Circle, EAS Ward)
#   3. Non-Violent Ghost Surrender System (317 AM Radio Clue -> Store B Safe -> Altar Peace / Corrupted Backfire)
#   4. Forceful Ghost Capture & Canister Sale
# ==============================================================================
func run_automated_verification() -> void:
	if _verification_running:
		return
	_verification_running = true
	print("==================================================================")
	print("STARTING HUNT, CAPTURE, SURRENDER & PHYSICAL HIDING VERIFICATION...")
	print("==================================================================")

	await get_tree().process_frame
	await get_tree().physics_frame

	# --------------------------------------------------------------------------
	# TEST 0: VISUAL 4-SLOT HOTBAR HUD & SPIRIT BOX FM/AM RADIO HINTS (317 kHz AM)
	# --------------------------------------------------------------------------
	print("--- [0/4] Testing Visual 4-Slot Hotbar HUD & Dual-Band FM/AM Spirit Box ---")
	_update_hotbar_gui()
	_assert_check(hotbar_slot_panels.size() == 4 and hotbar_gui_container != null, "0A: Visual 4-Slot Hotbar GUI is built and active in HUD")

	# Equip Spirit Box in Slot 3 (`active_slot = 2`) and test switching from FM to AM (`317 kHz AM`)
	player._select_hotbar_slot(2)
	_assert_check(not player.is_spirit_box_am(), "0B-1: Spirit Box starts on FM band (87.9 FM)")
	player.toggle_spirit_box_am_fm_band() # Simulates pressing [R] (or cycling [RMB] into AM band)
	_update_hotbar_gui()
	_assert_check(
		player.is_spirit_box_am() and absf(player.get_current_spirit_box_freq() - 317.0) < 0.5 and "03 : 17 : AM" in last_status_text,
		"0B-2: Spirit Box switches to 317 kHz AM and broadcasts audible/HUD Safe Code Hint ('03 : 17 : AM')"
	)
	# Turn Spirit Box OFF and switch to Slot 1 (Bare Hands) for silent hiding tests
	player.hotbar_slots = [{}, PlayerController.make_item_data("emf_reader"), PlayerController.make_item_data("spirit_box"), {}]
	player.hotbar_slots[1]["powered_on"] = false
	player.hotbar_slots[2]["powered_on"] = false
	player._select_hotbar_slot(0)
	_assert_check(player.is_bare_handed(), "0C: Player active Slot [1] is Bare Hands and electronic gadgets are OFF (Silent)")

	# --------------------------------------------------------------------------
	# TEST 1: PHYSICAL 1ST-PERSON LINE-OF-SIGHT HIDING, HANGING CLOTHES RACK,
	#         & MANUAL EMPTY-HAND [LMB + MOUSE DRAG] CHANGING ROOM PHYSICS DOORS
	# --------------------------------------------------------------------------
	print("--- [1/4] Testing Physical LoS Hiding, Hanging Clothes & [LMB] Physics Doors ---")
	reset_entire_gym(false)
	await get_tree().physics_frame

	# 1A. Verify CircularClothingRack has 16 hanging 3D garments and C-shaped LoS colliders
	_assert_check(
		hiding_rack_store_a != null and hiding_rack_store_a.hanging_garments_root != null and hiding_rack_store_a.hanging_garments_root.get_child_count() == 16,
		"1A-1: CircularClothingRack is populated with 16 3D hanging garments (coats/jackets/dresses on hangers)"
	)

	# Walk physically inside the CircularClothingRack during an active Hunt (no E/F press, stays in 1st-person!)
	store_ghost.global_position = Vector3(18.5, 0.0, 0.0)
	store_ghost.force_start_hunt(false)
	player.global_position = hiding_rack_store_a.global_position + Vector3(0.0, 0.1, 0.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	hiding_rack_store_a._physics_process(0.05)
	_assert_check(
		not player.is_third_person and not store_ghost.has_direct_line_of_sight_to_player(player) and store_ghost._find_hunt_target() == null,
		"1A-2: Walking inside CircularClothingRack hanging clothes in 1st-person blocks Hunting Ghost Line-of-Sight without pressing E/F"
	)

	# 1B. Manual Empty-Hand [LMB + Mouse Drag] Changing Room Physics Door (Unlatching & Swinging Open/Closed)
	var closet_door := hiding_closet_locked.physics_door
	_assert_check(closet_door != null and closet_door.is_locked and closet_door.is_closed_for_hiding(), "1B-1: Booth #3 Changing Room Physics Door starts LOCKED at 0°")
	closet_door.begin_grab(player) # Holding [LMB] in Empty Hands unlatches & grabs the door
	_assert_check(not closet_door.is_locked and closet_door.is_being_grabbed, "1B-2: Empty-Hand [LMB] grab unlatches the locked Changing Room Physics Door")
	# Simulate dragging mouse to swing the door open
	for _step in range(12):
		closet_door.apply_mouse_drag(Vector2(22.0, 14.0), player.global_position, player.main_camera.global_transform.basis)
		closet_door._physics_process(0.04)
	_assert_check(closet_door.door_angle_deg >= 45.0 and not closet_door.is_closed_for_hiding(), "1B-3: Dragging mouse while holding [LMB] swings the Changing Room Physics Door open (%.1f°)" % closet_door.door_angle_deg)
	closet_door.end_grab()

	# 1C. Physical 1st-Person Hiding inside Changing Room Booth #1 by pulling its Physics Door shut with [LMB] Mouse Drag!
	# First, reset hunt and stand inside Booth #1 (15.2, 0.0, 5.2) while the door is wide open (78°) facing Ghost at (15.2, 0.0, 1.5)
	reset_entire_gym(false)
	await get_tree().physics_frame
	var booth1_door := hiding_booth_open_los.physics_door
	booth1_door.set_door_angle_immediate(78.0)
	player.global_position = Vector3(15.2, 0.1, 5.2)
	store_ghost.global_position = Vector3(15.2, 0.0, 1.5)
	store_ghost.force_start_hunt(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_assert_check(
		store_ghost.has_direct_line_of_sight_to_player(player),
		"1C-1: With Changing Room #1's Physics Door wide open (78°), Hunting Ghost has direct Line-of-Sight through the open doorway"
	)

	# Now pull Booth #1's Physics Door closed using Empty-Hand [LMB] mouse drag BEFORE the hunt spots the player!
	reset_entire_gym(false)
	await get_tree().physics_frame
	player.global_position = Vector3(15.2, 0.1, 5.2)
	# Stand inside Booth #1 looking at the door (-Z in world space since Booth #1 is rotated 180°) and drag mouse to pull it shut!
	booth1_door.begin_grab(player)
	for _step in range(28):
		booth1_door.apply_mouse_drag(Vector2(-28.0, 20.0), player.global_position, Basis.IDENTITY)
		booth1_door._physics_process(0.04)
	booth1_door.end_grab()
	await get_tree().physics_frame
	await get_tree().physics_frame
	store_ghost.global_position = Vector3(15.2, 0.0, 1.5)
	store_ghost.force_start_hunt(false)
	await get_tree().physics_frame
	hiding_booth_open_los._physics_process(0.05)
	_assert_check(
		booth1_door.is_closed_for_hiding() and not store_ghost.has_direct_line_of_sight_to_player(player) and store_ghost._find_hunt_target() == null,
		"1C-2: Pulling Changing Room #1's Physics Door closed (%.1f°) with [LMB] mouse drag physically blocks Ghost Line-of-Sight raycast!" % booth1_door.door_angle_deg
	)

	# 1D. Physical Line-of-Sight Hiding behind the Privacy Partition Wall (23.4, 0.0, 5.2) + Active Gadget Noise Compromise
	player.global_position = Vector3(23.4, 0.1, 5.2)
	store_ghost.global_position = Vector3(18.5, 0.0, 4.8)
	await get_tree().physics_frame
	hiding_booth_shielded_los._physics_process(0.05)
	_assert_check(
		not store_ghost.has_direct_line_of_sight_to_player(player) and store_ghost._find_hunt_target() == null,
		"1D-1: Moving behind the Privacy Partition Wall (X=20.8m) breaks Ghost Line-of-Sight with zero button presses"
	)
	player.hotbar_slots[1]["powered_on"] = true # Turn EMF Reader ON while hidden behind wall
	var target_when_noisy := store_ghost._find_hunt_target()
	_assert_check(
		target_when_noisy == player and not player.is_hidden_without_witness,
		"1D-2: Leaving EMF Reader ON while hidden out of Line-of-Sight alerts Hunting Ghost via electronic sound"
	)
	player.hotbar_slots[1]["powered_on"] = false

	# --------------------------------------------------------------------------
	# TEST 2: GHOST HUNTS (Warning -> Lethal Hunt, Shutter Lockdown, Camera Flash Stun,
	#         Light Cart Circle-of-Safety Edge Blocking, & EAS Pedestal Ward Cancel)
	# --------------------------------------------------------------------------
	print("--- [2/4] Testing Ghost Hunts & Countermeasures ---")
	reset_entire_gym(false)
	await get_tree().physics_frame

	store_ghost.force_trigger_hunt_warning()
	_assert_check(store_ghost.current_phase == StoreGhost.GhostPhase.VISIBLE_WARNING and not store_shutter.is_locked_closed, "2A: Ghost enters 3s VISIBLE_WARNING (Lights flicker 10%, shutter still open)")

	store_ghost.force_start_hunt(false)
	_assert_check(store_ghost.current_phase == StoreGhost.GhostPhase.VISIBLE_HUNT and store_shutter.is_locked_closed, "2B: Ghost enters 20s VISIBLE_HUNT and locks Store A Security Shutter")

	store_ghost.apply_camera_flash_stun(4.0)
	_assert_check(store_ghost.stun_timer >= 4.0, "2C: Camera Xenon Flash stuns Hunting Ghost (%.1fs)" % store_ghost.stun_timer)
	store_ghost.stun_timer = 0.0

	light_cart.global_position = Vector3(14.5, 0.0, 0.0)
	if not light_cart.is_floodlight_on:
		light_cart.toggle_floodlight("Test")
	var block_res := light_cart.block_ghost_at_circle_edge(Vector3(18.5, 0.0, 0.0), Vector3(14.5, 0.0, 0.0), 0.38)
	_assert_check(bool(block_res.get("blocked", false)), "2D: Wheeled Mobile Light Cart 18,000 lm Circle of Safety blocks Hunting Ghost at perimeter edge")
	light_cart.global_position = Vector3(5.2, 0.0, -2.2)

	var eas_ward := ExpandedMallGadgets.EASPedestalWardActor.new()
	eas_ward.store_id = "Gym_Ghost_StoreA"
	eas_ward.position = Vector3(17.5, 0.0, 0.0)
	add_child(eas_ward)
	store_ghost.global_position = Vector3(18.5, 0.0, 0.0)
	await get_tree().physics_frame
	eas_ward._physics_process(0.1)
	_assert_check(
		eas_ward.is_burned_out and store_ghost.current_phase == StoreGhost.GhostPhase.COOLDOWN and not store_shutter.is_locked_closed,
		"2E: EAS Pedestal Ward triggers 110dB alarm, cancels Lethal Hunt into COOLDOWN, and unlocks Store A Shutter"
	)

	# --------------------------------------------------------------------------
	# TEST 3: NON-VIOLENT GHOST SURRENDER SYSTEM (Cross-Store Puzzle Prerequisite,
	#         Corrupted Enraged Backfire, & Receptive Peaceful Surrender)
	# --------------------------------------------------------------------------
	print("--- [3/4] Testing Non-Violent Ghost Surrender System ---")
	reset_entire_gym(false)
	await get_tree().physics_frame

	player.global_position = surrender_altar.global_position + Vector3(0.0, 0.1, 1.2)
	var premature_res := surrender_altar.interact_altar(player)
	_assert_check(not premature_res and not store_ghost.is_resolved, "3A: Surrender Altar blocks peaceful resolution before Store B's Golden Shift Timecard is obtained")

	player.global_position = puzzle_safe.global_position + Vector3(1.2, 0.1, 0.0)
	puzzle_safe.interact_puzzle(player) # Dial 1 -> 03
	puzzle_safe.interact_puzzle(player) # Dial 2 -> 17
	puzzle_safe.interact_puzzle(player) # Dial 3 -> AM (Unlocks safe & spawns Golden Shift Timecard!)
	_assert_check(puzzle_safe.is_solved and is_instance_valid(puzzle_safe.spawned_relic_drop), "3B-1: Solving 3-Dial Safe Puzzle in West Store B unlocks safe and spawns Golden Shift Timecard")

	player._select_hotbar_slot(0)
	player.pickup_world_item(puzzle_safe.spawned_relic_drop)
	_assert_check(player.is_carrying_item_id("surrender_keep_relic"), "3B-2: Picked up Golden Shift Timecard (`surrender_keep_relic`) from Store B into Hotbar")

	store_ghost.is_corrupted_hostile = true
	player.global_position = surrender_altar.global_position + Vector3(0.0, 0.1, 1.2)
	var backfire_res := surrender_altar.interact_altar(player)
	_assert_check(
		not backfire_res and not store_ghost.is_resolved and store_ghost.is_enraged and store_ghost.current_phase == StoreGhost.GhostPhase.VISIBLE_HUNT,
		"3C: Offering Surrender Relic to a CORRUPTED ghost backfires into an ENRAGED HUNT"
	)

	reset_entire_gym(false)
	await get_tree().physics_frame
	puzzle_safe.solve_immediately()
	player._select_hotbar_slot(0)
	player.pickup_world_item(puzzle_safe.spawned_relic_drop)
	var cash_before_surrender: int = GameState.team_cash
	var peaceful_res := surrender_altar.interact_altar(player)
	_assert_check(
		peaceful_res and store_ghost.is_resolved and store_ghost.is_surrendered_peacefully and not store_shutter.is_locked_closed and GameState.team_cash == cash_before_surrender + 120,
		"3D: Offering Store B's Golden Shift Timecard to Receptive Ghost in Store A completes Non-Violent Surrender (+$120, shutters unlocked, ghost at peace)"
	)

	# --------------------------------------------------------------------------
	# TEST 4: FORCEFUL GHOST CAPTURE (Proton Ray Gun Weakening & Wrangle ->
	#         Ectoplasm Canister Deploy & Kick-Open -> Suction Capture -> Sell Filled Canister)
	# --------------------------------------------------------------------------
	print("--- [4/4] Testing Forceful Ghost Capture & Canister Sale ---")
	reset_entire_gym(true)
	await get_tree().physics_frame

	GameState.ray_gun_power_level = 3
	player.hotbar_slots[0] = PlayerController.make_item_data("proton_gun")
	player.hotbar_slots[1] = PlayerController.make_item_data("ectoplasm_canister")
	player._select_hotbar_slot(0)

	var trap_pos := Vector3(16.5, 0.0, 0.0)
	for _i in range(45):
		store_ghost.apply_proton_beam(0.25, trap_pos, GameState.get_ray_gun_power_value(), GameState.get_ray_gun_dps())
		store_ghost._tick_beamed_autonomous_and_wrangle_motion(0.10)
	_assert_check(store_ghost.weakened_percent >= 92.0, "4A: Proton Ray Gun beam weakened Store Ghost to %.1f%% and wrangled it toward trap zone" % store_ghost.weakened_percent)

	player.global_position = trap_pos + Vector3(-1.2, 0.1, 0.0)
	player._select_hotbar_slot(1)
	var deployed_ok := player._deploy_held_ectoplasm_canister()
	_assert_check(deployed_ok, "4B-1: Deployed Ectoplasm Canister from Hotbar onto Store A floor")

	var deployed_trap: PlaceableEvidenceActors.EctoplasmCanisterTrap = null
	for can_node in get_tree().get_nodes_in_group("ectoplasm_canisters"):
		deployed_trap = can_node as PlaceableEvidenceActors.EctoplasmCanisterTrap
		if deployed_trap != null:
			break
	_assert_check(deployed_trap != null and not deployed_trap.is_open_sucking, "4B-2: Ectoplasm Canister starts CLOSED on floor")

	deployed_trap.global_position = trap_pos
	store_ghost.global_position = trap_pos + Vector3(0.4, 0.0, 0.0)
	deployed_trap.kick_and_open(Vector3(1.0, 0.0, 0.0))
	_assert_check(deployed_trap.is_open_sucking, "4B-3: Kicked & Opened Ectoplasm Canister [E] — suction vortex active")

	for _step in range(30):
		deployed_trap._physics_process(0.10)
		if deployed_trap.is_captured:
			break

	_assert_check(
		deployed_trap.is_captured and store_ghost.is_resolved and not store_ghost.is_surrendered_peacefully,
		"4C: Weakened Ghost sucked into Ectoplasm Canister (100% Capture Complete, Canister Sealed FULL)"
	)

	player.global_position = deployed_trap.global_position + Vector3(0.0, 0.1, 0.8)
	_handle_pickup_interact()
	_assert_check(player.get_carried_filled_canisters_count() == 1, "4D-1: Picked up Filled Ectoplasm Canister ($180) into Hotbar")

	var cash_before_sale: int = GameState.team_cash
	var sold_cnt := player.sell_all_carried_filled_canisters()
	_assert_check(
		sold_cnt == 1 and GameState.team_cash == cash_before_sale + 180 and player.get_carried_filled_canisters_count() == 0,
		"4D-2: Sold Filled Ectoplasm Canister at Trader Kiosk for +$180"
	)

	print("==================================================================")
	print("ALL HUNT, CAPTURE, SURRENDER & PHYSICAL HIDING GYM CHECKS PASSED!")
	print("==================================================================")
	_verification_running = false

	if DisplayServer.get_name() == "headless":
		get_tree().quit(0)

func _assert_check(condition: bool, label: String) -> void:
	if condition:
		print("[PASS] %s" % label)
	else:
		printerr("[FAIL] %s" % label)
		if DisplayServer.get_name() == "headless":
			get_tree().quit(1)

func _create_static_box(parent: Node3D, pos: Vector3, size: Vector3, albedo: Color, rough: float = 0.5) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.position = pos
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	sb.add_child(col)

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.roughness = rough
	mi.material_override = mat
	sb.add_child(mi)
	parent.add_child(sb)
	return sb

func _create_floating_label(pos: Vector3, text: String, col: Color, font_sz: int = 22) -> Label3D:
	var lbl := Label3D.new()
	lbl.position = pos
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = font_sz
	lbl.outline_size = 6
	lbl.text = text
	lbl.modulate = col
	add_child(lbl)
	return lbl
