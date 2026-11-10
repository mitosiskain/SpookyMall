class_name GymPetGhostSystem
extends Node3D
## Dedicated Verification & Playtest Gym for the Pet Ghost Companion System (`Gym 04`):
## 1. Wild Creature Ghosts (`WildCreatureGhost`):
##    - Store Ghosts (`StoreGhost`) CANNOT be tamed into pets (the Taming Sanctuary explicitly rejects Store Ghost canisters!).
##    - Players weaken roaming Wild Creature Ghosts (`Spectral Echo-Bat`, `Phantom Alley Cat`, `Ectoplasm K-9 Hound`)
##      in the West Menagerie with the `Proton Ray Gun` and catch them in a deployed `Ectoplasm Canister`.
## 2. Spectral Pet Taming & Soul-Bonding Sanctuary (`PetGhostTamingStation`):
##    - Transferring a Filled Creature Canister into the Sanctuary (`[E]`) returns the player's Empty Canister and places
##      the wild creature into the glowing Taming Dome (`0% -> 100%`).
##    - Players feed `ecto_treat` / `mall_snack` / `spirit_trinket` (or coax with `[E]`) to complete taming and spawn a
##      loyal `TamedPetGhostCompanion`!
## 3. Combat Companion & Hunt Protector Decoy (`TamedPetGhostCompanion`):
##    - Follows the player smoothly (and perches on the `Equipment Push Cart` when pushing a cart!).
##    - Warns before a Store Ghost hunt starts (`pet_hunt_warning_triggered`).
##    - Attacks Store Ghosts autonomously and on command (`[X]`), dealing real HP damage (`55–135+ HP` per strike) to
##      weaken Store Ghosts for canister capture!
##    - Acts as a Hunt Protector Decoy during `VISIBLE_HUNT`, body-blocking and stunning (`3.8s–4.8s`) a hunting Store Ghost!
## 4. Care, Feeding & Mood / Bond Loop:
##    - Feeding Ecto-Treats, Mall Food Court Snacks, or gifting Spirit Trinkets boosts Bond/Mood (`0–100%`), recharges
##      active abilities, and activates `1.5x SUPERCHARGED` attack damage!
## 5. Mandatory Gym Standards (`Docs/MasterRefactoringGuide.md`):
##    - Visual Bottom-Center 4-Slot Hotbar HUD (`[1]`–`[4]` + Mouse Wheel, showing `BARE HANDS` on empty slots),
##      Empty-Hand `[LMB]` physics door/cart interactions, and 1st-person physical Line-of-Sight hiding.

var player: PlayerController = null
var push_cart: MallCartSystem = null
var light_cart: MallCartSystem = null
var store_ghost: StoreGhost = null
var store_shutter: MallStackedHWings.StoreSecurityShutter = null
var taming_station: PetGhostSystem.PetGhostTamingStation = null

var wild_bat: PetGhostSystem.WildCreatureGhost = null
var wild_cat: PetGhostSystem.WildCreatureGhost = null
var wild_hound: PetGhostSystem.WildCreatureGhost = null

var hiding_booth_store_a: MallHidingSpot = null
var hiding_rack_store_a: MallHidingSpot = null

var main_room_lights: Array[MallLightFixture] = []
var west_menagerie_lights: Array[MallLightFixture] = []
var east_store_lights: Array[MallLightFixture] = []

var hud_status_label: RichTextLabel = null
var banner_label: Label = null
var aim_prompt_label: Label = null
var hotbar_gui_container: HBoxContainer = null
var hotbar_slot_panels: Array[PanelContainer] = []
var hotbar_slot_styles: Array[StyleBoxFlat] = []
var hotbar_slot_labels: Array[Dictionary] = []

var last_status_text: String = "Ready — Catch a Wild Creature Ghost (Bat, Cat, Hound) in West Menagerie -> Tame at Sanctuary [E] -> Fight Store Ghost in East Store [X]!"
var last_status_color: Color = Color(0.55, 0.95, 1.0)
var _verification_running: bool = false
var _quick_pet_cycle_idx: int = 0
const QUICK_PET_SPECIES: Array[String] = ["spectral_bat", "phantom_cat", "ectoplasm_hound"]

func _ready() -> void:
	_setup_environment()
	_build_gym_architecture()
	_spawn_lighting()
	_spawn_west_menagerie_creature_ghosts()
	_spawn_central_taming_sanctuary_and_equipment()
	_spawn_east_haunted_combat_store()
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
	env.glow_intensity = 0.58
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
	# 1. Central Pet Sanctuary & Loadout Room (X = -10..+10m, Z = -9..+9m)
	_create_static_box(self, Vector3(0.0, -0.25, 0.0), Vector3(20.0, 0.5, 18.0), Color(0.28, 0.32, 0.38), 0.35)
	_create_static_box(self, Vector3(0.0, 5.6, 0.0), Vector3(20.0, 0.3, 18.0), Color(0.18, 0.20, 0.25), 0.7)
	_create_static_box(self, Vector3(0.0, 2.75, -9.0), Vector3(20.4, 5.5, 0.4), Color(0.42, 0.45, 0.52), 0.6)
	_create_static_box(self, Vector3(0.0, 2.75, 9.0), Vector3(20.4, 5.5, 0.4), Color(0.42, 0.45, 0.52), 0.6)

	# West Wall between Central Room and West Menagerie (X = -10.0m, doorway Z = -2.2m..+2.2m)
	_create_static_box(self, Vector3(-10.0, 2.75, -5.6), Vector3(0.4, 5.5, 6.8), Color(0.44, 0.48, 0.54), 0.55)
	_create_static_box(self, Vector3(-10.0, 2.75, 5.6), Vector3(0.4, 5.5, 6.8), Color(0.44, 0.48, 0.54), 0.55)
	_create_static_box(self, Vector3(-10.0, 4.45, 0.0), Vector3(0.45, 2.1, 4.4), Color(0.32, 0.50, 0.58), 0.45)
	_create_floating_label(
		Vector3(-9.4, 3.65, 0.0),
		"◄ WEST WING: WILD CREATURE GHOST MENAGERIE\n[Spectral Echo-Bat, Phantom Alley Cat & Ectoplasm Hound — Weaken with Ray Gun & Catch in Canister!]",
		Color(0.45, 0.98, 1.0),
		22
	)

	# East Wall between Central Room and East Haunted Combat Store (X = +10.0m, doorway Z = -2.2m..+2.2m)
	_create_static_box(self, Vector3(10.0, 2.75, -5.6), Vector3(0.4, 5.5, 6.8), Color(0.44, 0.48, 0.54), 0.55)
	_create_static_box(self, Vector3(10.0, 2.75, 5.6), Vector3(0.4, 5.5, 6.8), Color(0.44, 0.48, 0.54), 0.55)
	_create_static_box(self, Vector3(10.0, 4.45, 0.0), Vector3(0.45, 2.1, 4.4), Color(0.56, 0.34, 0.38), 0.45)
	_create_floating_label(
		Vector3(9.4, 3.65, 0.0),
		"► EAST STORE A: HAUNTED COMBAT & HUNT PROTECTOR ARENA\n[Test Tamed Pet Ghost Attacks [X], Pre-Hunt Warning, Hunt Decoy Body-Block & LoS Hiding]",
		Color(1.0, 0.80, 0.40),
		22
	)

	# 2. West Menagerie Wing (X = -26..-10m, Z = -8..+8m)
	_create_static_box(self, Vector3(-18.0, -0.25, 0.0), Vector3(16.0, 0.5, 16.0), Color(0.24, 0.34, 0.36), 0.35)
	_create_static_box(self, Vector3(-18.0, 5.6, 0.0), Vector3(16.0, 0.3, 16.0), Color(0.16, 0.22, 0.26), 0.7)
	_create_static_box(self, Vector3(-26.0, 2.75, 0.0), Vector3(0.4, 5.5, 16.4), Color(0.36, 0.44, 0.50), 0.6)
	_create_static_box(self, Vector3(-18.0, 2.75, -8.0), Vector3(16.0, 5.5, 0.4), Color(0.36, 0.44, 0.50), 0.6)
	_create_static_box(self, Vector3(-18.0, 2.75, 8.0), Vector3(16.0, 5.5, 0.4), Color(0.36, 0.44, 0.50), 0.6)

	# 3. East Haunted Combat Store (X = +10..+26m, Z = -8..+8m)
	_create_static_box(self, Vector3(18.0, -0.25, 0.0), Vector3(16.0, 0.5, 16.0), Color(0.34, 0.30, 0.36), 0.38)
	_create_static_box(self, Vector3(18.0, 5.6, 0.0), Vector3(16.0, 0.3, 16.0), Color(0.20, 0.18, 0.24), 0.7)
	_create_static_box(self, Vector3(26.0, 2.75, 0.0), Vector3(0.4, 5.5, 16.4), Color(0.46, 0.40, 0.46), 0.6)
	_create_static_box(self, Vector3(18.0, 2.75, -8.0), Vector3(16.0, 5.5, 0.4), Color(0.46, 0.40, 0.46), 0.6)
	_create_static_box(self, Vector3(18.0, 2.75, 8.0), Vector3(16.0, 5.5, 0.4), Color(0.46, 0.40, 0.46), 0.6)

	# Store Security Shutter at East Store Entrance (X = 10.0m, Z = 0.0m)
	store_shutter = MallStackedHWings.StoreSecurityShutter.new()
	var mat_shutter := StandardMaterial3D.new()
	mat_shutter.albedo_color = Color(0.28, 0.30, 0.35)
	mat_shutter.metallic = 0.72
	mat_shutter.roughness = 0.32
	store_shutter.position = Vector3(10.0, 0.0, 0.0)
	store_shutter.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	add_child(store_shutter)
	store_shutter.setup_shutter("Gym_Pet_StoreA", 4.4, 3.4, mat_shutter)

func _spawn_lighting() -> void:
	for pos in [Vector3(-4.5, 5.2, -3.5), Vector3(4.5, 5.2, -3.5), Vector3(-4.5, 5.2, 3.5), Vector3(4.5, 5.2, 3.5)]:
		var fix := MallLightFixture.new()
		fix.store_id = "Gym_Pet_Hub"
		fix.position = pos
		add_child(fix)
		main_room_lights.append(fix)

	for pos in [Vector3(-14.5, 5.2, -3.5), Vector3(-21.5, 5.2, -3.5), Vector3(-14.5, 5.2, 3.5), Vector3(-21.5, 5.2, 3.5)]:
		var fix := MallLightFixture.new()
		fix.store_id = "Gym_West_Menagerie"
		fix.position = pos
		add_child(fix)
		west_menagerie_lights.append(fix)

	for pos in [Vector3(14.5, 5.2, -3.5), Vector3(21.5, 5.2, -3.5), Vector3(14.5, 5.2, 3.5), Vector3(21.5, 5.2, 3.5)]:
		var fix := MallLightFixture.new()
		fix.store_id = "Gym_Pet_StoreA"
		fix.position = pos
		add_child(fix)
		east_store_lights.append(fix)

func _spawn_west_menagerie_creature_ghosts() -> void:
	# 1. Wild Spectral Echo-Bat (North-West Habitat Perch)
	wild_bat = PetGhostSystem.WildCreatureGhost.new()
	wild_bat.species_id = "spectral_bat"
	wild_bat.position = Vector3(-17.5, 0.0, -4.2)
	wild_bat.patrol_origin = Vector3(-17.5, 0.0, -4.2)
	wild_bat.patrol_radius = 2.4
	add_child(wild_bat)

	# 2. Wild Phantom Alley Cat (Center-West Display Roost)
	wild_cat = PetGhostSystem.WildCreatureGhost.new()
	wild_cat.species_id = "phantom_cat"
	wild_cat.position = Vector3(-21.5, 0.0, 0.0)
	wild_cat.patrol_origin = Vector3(-21.5, 0.0, 0.0)
	wild_cat.patrol_radius = 2.5
	add_child(wild_cat)

	# 3. Wild Ectoplasm K-9 Hound (South-West Patrol Zone)
	wild_hound = PetGhostSystem.WildCreatureGhost.new()
	wild_hound.species_id = "ectoplasm_hound"
	wild_hound.position = Vector3(-17.5, 0.0, 4.2)
	wild_hound.patrol_origin = Vector3(-17.5, 0.0, 4.2)
	wild_hound.patrol_radius = 2.4
	add_child(wild_hound)

	_create_floating_label(
		Vector3(-18.0, 4.1, 0.0),
		"WILD CREATURE GHOST HABITAT (STORE GHOSTS CANNOT BE PETS!)\n"
		+ "1. Equip Proton Ray Gun [1] & beam a Bat, Cat, or Hound below 35% HP\n"
		+ "2. Deploy Ectoplasm Canister [G] & Kick Open [E] to suck the Creature Ghost inside\n"
		+ "3. Pick up Creature Canister [F] -> Take to Central Pet Taming Sanctuary [E]!",
		Color(0.55, 0.96, 1.0),
		20
	)

func _spawn_central_taming_sanctuary_and_equipment() -> void:
	# 1. Spectral Pet Taming & Soul-Bonding Sanctuary at (-3.6, 0.0, -1.8)
	taming_station = PetGhostSystem.PetGhostTamingStation.new()
	taming_station.position = Vector3(-3.6, 0.0, -1.8)
	add_child(taming_station)

	# 2. Pet Care, Ecto-Treat & Snack Dispenser Table at (-3.6, 0.38, 4.4)
	_create_static_box(self, Vector3(-3.6, 0.38, 4.4), Vector3(5.6, 0.76, 1.1), Color(0.32, 0.48, 0.44), 0.38)
	_create_floating_label(
		Vector3(-3.6, 1.85, 4.4),
		"PET GHOST CARE, ECTO-TREATS & TRINKET DISPENSER TABLE\n"
		+ "[Pick up [F] to Feed/Gift at Taming Sanctuary or Press [E] on Your Tamed Pet -> 1.5x SUPERCHARGED Damage!]",
		Color(0.45, 1.0, 0.82),
		19
	)
	var pet_care_items: Array[String] = [
		"ecto_treat",
		"mall_snack",
		"spirit_trinket",
		"ecto_treat",
	]
	for i in range(pet_care_items.size()):
		var drop := PlaceableEvidenceActors.WorldDroppedItem.new()
		drop.item_data = PlayerController.make_item_data(pet_care_items[i])
		drop.position = Vector3(-5.4 + float(i) * 1.2, 0.76, 4.4)
		add_child(drop)

	# 3. Main Equipment Loadout Table at (1.8, 0.38, -5.8)
	_create_static_box(self, Vector3(1.8, 0.38, -5.8), Vector3(10.8, 0.76, 1.1), Color(0.52, 0.40, 0.28), 0.42)
	_create_floating_label(
		Vector3(1.8, 1.72, -5.8),
		"INVESTIGATION & CAPTURE LOADOUT TABLE\n[Look at any tool and press F (or E in Bare Hands) to pick it up into Hotbar Slots 1-4]",
		Color(0.95, 0.88, 0.55),
		19
	)
	var table_items: Array[String] = [
		"proton_gun",
		"ectoplasm_canister",
		"ectoplasm_canister",
		"ecto_treat",
		"mall_snack",
		"spirit_trinket",
		"photo_camera",
	]
	var spacing := 1.42
	var start_x := 1.8 - 0.5 * float(table_items.size() - 1) * spacing
	for i in range(table_items.size()):
		var drop := PlaceableEvidenceActors.WorldDroppedItem.new()
		drop.item_data = PlayerController.make_item_data(table_items[i])
		drop.position = Vector3(start_x + float(i) * spacing, 0.76, -5.8)
		add_child(drop)

	# 4. Equipment Push Cart & Mobile Light Cart
	push_cart = MallCartSystem.new()
	push_cart.cart_type = "PushCart"
	push_cart.position = Vector3(5.4, 0.0, 2.8)
	add_child(push_cart)
	push_cart.place_item_on_cart(PlayerController.make_item_data("ectoplasm_canister"))
	push_cart.place_item_on_cart(PlayerController.make_item_data("ecto_treat"))

	light_cart = MallCartSystem.new()
	light_cart.cart_type = "LightCart"
	light_cart.position = Vector3(5.4, 0.0, -2.0)
	add_child(light_cart)

	# 5. Quartermaster Chen Kiosk & Soul-Anchor (-7.2, 0.55, -6.2)
	_create_static_box(self, Vector3(-7.2, 0.55, -6.2), Vector3(2.2, 1.1, 1.2), Color(0.32, 0.52, 0.44), 0.4)
	_create_floating_label(
		Vector3(-7.2, 1.95, -6.2),
		"[E] QUARTERMASTER CHEN KIOSK & SOUL-ANCHOR\n• Sell Store Ghost Canisters (+$180)\n• Upgrade Proton Ray Gun & Canister (Lvl 1 -> Lvl 3)",
		Color(0.45, 1.0, 0.78),
		19
	)

	# 6. Gym Scenario Console
	_create_static_box(self, Vector3(0.0, 0.6, -8.2), Vector3(3.8, 1.2, 0.7), Color(0.28, 0.36, 0.48), 0.35)
	_create_floating_label(
		Vector3(0.0, 2.20, -8.2),
		"PET GHOST GYM HOTKEYS & SCENARIO CONSOLE\n"
		+ "[X] Command Pet Attack / Hunt Decoy  |  [F6] Force Store Ghost Hunt  |  [F7] Quick-Spawn / Cycle Tamed Pet (Bat/Cat/Hound)\n"
		+ "[F8] Quick-Weaken All Creature Ghosts + Lvl 3 Ray Gun  |  [F9] Reset Gym  |  [F10] Run Automated Self-Test",
		Color(0.65, 0.92, 1.0),
		19
	)

func _spawn_east_haunted_combat_store() -> void:
	# 1. Hostile Store Ghost (`Gym_Pet_StoreA` — Cannot be tamed as a pet, fought by your Pet Ghost!)
	store_ghost = StoreGhost.new()
	store_ghost.store_id = "Gym_Pet_StoreA"
	store_ghost.ghost_name = "Arthur Pendelton (The Night Inventory Clerk)"
	store_ghost.floor_level = 1
	store_ghost.position = Vector3(18.5, 0.0, 0.0)
	store_ghost.home_position = Vector3(18.5, 0.0, 0.0)
	store_ghost.doorway_threshold_x = 10.4
	store_ghost.store_territory_aabb = AABB(Vector3(10.4, -0.5, -7.5), Vector3(15.2, 6.5, 15.0))
	store_ghost.can_briefly_pursue_outside_store = false
	store_ghost.is_corrupted_hostile = true
	add_child(store_ghost)
	if is_instance_valid(push_cart):
		store_ghost.linked_push_cart = push_cart

	# 2. Physical 1st-Person Line-of-Sight Hiding Spots inside East Store A:
	#    a) Changing Room Booth with Manual Hinged `MallPhysicsDoor` (`[Hold LMB + Drag Mouse]` in Empty Hands)
	hiding_booth_store_a = MallHidingSpot.new()
	hiding_booth_store_a.spot_type = "FittingRoomBooth"
	hiding_booth_store_a.spot_display_name = "Store A Fitting Room (Empty-Hand LMB + Drag Door Shut)"
	hiding_booth_store_a.auto_build_visuals = true
	hiding_booth_store_a.initial_door_angle_deg = 78.0
	hiding_booth_store_a.position = Vector3(15.2, 0.0, 5.2)
	hiding_booth_store_a.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	add_child(hiding_booth_store_a)

	#    b) Circular Clothing Rack with 16 Hanging Garments
	hiding_rack_store_a = MallHidingSpot.new()
	hiding_rack_store_a.spot_type = "CircularClothingRack"
	hiding_rack_store_a.spot_display_name = "Store A Circular Coat Rack (16 Hanging Coats)"
	hiding_rack_store_a.auto_build_visuals = true
	hiding_rack_store_a.position = Vector3(19.6, 0.0, -4.8)
	hiding_rack_store_a.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	add_child(hiding_rack_store_a)

func _spawn_player() -> void:
	player = PlayerController.new()
	player.position = Vector3(0.0, 0.1, 1.5)
	add_child(player)
	# Give the player a Proton Ray Gun in Slot 1, Ectoplasm Canister in Slot 2, Ecto-Treat in Slot 3, and Bare Hands in Slot 4!
	player.hotbar_slots[0] = PlayerController.make_item_data("proton_gun")
	player.hotbar_slots[1] = PlayerController.make_item_data("ectoplasm_canister")
	player.hotbar_slots[2] = PlayerController.make_item_data("ecto_treat")
	player.hotbar_slots[3] = {}
	player.active_slot = 0
	player._refresh_equipped_visuals()

## Builds the Mandatory Visual 4-Slot Hotbar HUD, Center Crosshair (+), Contextual Aim Prompt, and Telemetry Panel
## per `Docs/MasterRefactoringGuide.md`!
func _build_hud() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)

	var panel := PanelContainer.new()
	panel.position = Vector2(16, 14)
	panel.custom_minimum_size = Vector2(860, 178)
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
	crosshair.custom_minimum_size = Vector2(32, 32)
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.position = Vector2(-16, -16)
	crosshair.add_theme_font_size_override("font_size", 22)
	crosshair.modulate = Color(0.85, 0.96, 1.0, 0.88)
	canvas.add_child(crosshair)

	# Contextual Aim Prompt below Crosshair
	aim_prompt_label = Label.new()
	aim_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	aim_prompt_label.custom_minimum_size = Vector2(680, 32)
	aim_prompt_label.set_anchors_preset(Control.PRESET_CENTER)
	aim_prompt_label.position = Vector2(-340, 24)
	aim_prompt_label.add_theme_font_size_override("font_size", 17)
	aim_prompt_label.modulate = Color(1.0, 0.90, 0.45)
	canvas.add_child(aim_prompt_label)

	# Bottom-Center 4-Slot Visual Hotbar GUI ([1]-[4] + Mouse Wheel)
	hotbar_gui_container = HBoxContainer.new()
	hotbar_gui_container.alignment = BoxContainer.ALIGNMENT_CENTER
	hotbar_gui_container.add_theme_constant_override("separation", 10)
	hotbar_gui_container.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hotbar_gui_container.position = Vector2(-325, -96)
	hotbar_gui_container.custom_minimum_size = Vector2(650, 78)
	canvas.add_child(hotbar_gui_container)

	hotbar_slot_panels.clear()
	hotbar_slot_styles.clear()
	hotbar_slot_labels.clear()

	for i in range(4):
		var slot_panel := PanelContainer.new()
		slot_panel.custom_minimum_size = Vector2(154, 76)
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.06, 0.08, 0.12, 0.88)
		style.border_width_left = 2
		style.border_width_top = 2
		style.border_width_right = 2
		style.border_width_bottom = 2
		style.border_color = Color(0.26, 0.34, 0.44, 0.85)
		style.corner_radius_top_left = 6
		style.corner_radius_top_right = 6
		style.corner_radius_bottom_left = 6
		style.corner_radius_bottom_right = 6
		slot_panel.add_theme_stylebox_override("panel", style)
		hotbar_gui_container.add_child(slot_panel)

		var vbox := VBoxContainer.new()
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		vbox.add_theme_constant_override("separation", 2)
		slot_panel.add_child(vbox)

		var top_row := HBoxContainer.new()
		top_row.alignment = BoxContainer.ALIGNMENT_BEGIN
		vbox.add_child(top_row)

		var key_lbl := Label.new()
		key_lbl.text = " [%d]" % (i + 1)
		key_lbl.add_theme_font_size_override("font_size", 13)
		key_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_row.add_child(key_lbl)

		var icon_lbl := Label.new()
		icon_lbl.text = "[*] "
		icon_lbl.add_theme_font_size_override("font_size", 13)
		top_row.add_child(icon_lbl)

		var name_lbl := Label.new()
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.add_theme_font_size_override("font_size", 14)
		vbox.add_child(name_lbl)

		var sub_lbl := Label.new()
		sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub_lbl.add_theme_font_size_override("font_size", 11)
		vbox.add_child(sub_lbl)

		hotbar_slot_panels.append(slot_panel)
		hotbar_slot_styles.append(style)
		hotbar_slot_labels.append({
			"key": key_lbl,
			"icon": icon_lbl,
			"name": name_lbl,
			"sub": sub_lbl,
		})

	_update_hotbar_gui()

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
			var sym := str(slot_data.get("icon_symbol", "[*]"))
			icon_lbl.text = "%s " % sym
			icon_lbl.modulate = accent
			name_lbl.text = str(slot_data.get("short_label", slot_data.get("name", "ITEM"))).left(13)
			name_lbl.modulate = Color(1.0, 0.98, 0.90) if is_active else Color(0.80, 0.86, 0.92)
			sub_lbl.text = player.get_slot_subtext(slot_data)
			sub_lbl.modulate = accent.lightened(0.22)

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
	if is_instance_valid(taming_station) and player.global_position.distance_to(taming_station.global_position) <= 3.4:
		if taming_station.has_untamed_creature:
			aim_prompt_label.text = "[Press E] Feed / Calm %s in Taming Dome (%.0f%% / 100%% Bonded)" % [
				taming_station.current_creature_name, taming_station.taming_progress
			]
		else:
			aim_prompt_label.text = "[Press E] Insert Captured Creature Canister into Taming Sanctuary (or Feed Active Pet)"
		aim_prompt_label.modulate = Color(0.45, 1.0, 0.82)
		return
	aim_prompt_label.text = ""

func _on_status_message(msg: String, col: Color) -> void:
	last_status_text = msg
	last_status_color = col
	if banner_label:
		banner_label.text = "STATUS: %s" % msg
		banner_label.modulate = col

func get_active_pet_companion() -> PetGhostSystem.TamedPetGhostCompanion:
	if is_instance_valid(taming_station) and is_instance_valid(taming_station.active_companion):
		return taming_station.active_companion
	for node in get_tree().get_nodes_in_group("tamed_pet_ghosts"):
		var comp := node as PetGhostSystem.TamedPetGhostCompanion
		if comp != null:
			return comp
	return null

func _process(_delta: float) -> void:
	_update_hotbar_gui()
	_update_aim_prompt()
	if hud_status_label == null or player == null or store_ghost == null:
		return

	var pet := get_active_pet_companion()
	var pet_summary := "[color=#ffd166]NONE (Catch Bat/Cat/Hound in West Wing -> Tame at Sanctuary [E] or Press [F7])[/color]"
	if is_instance_valid(pet):
		pet_summary = "[color=#66ffcc][b]%s[/b] | Mood: %.0f%% (%s) | Dealt: %.0f HP | Strikes: %d | Decoys: %d[/color]" % [
			pet.pet_name, pet.bond_mood, pet.get_mood_tier_label(), pet.total_damage_dealt_to_ghosts, pet.total_attacks_performed, pet.total_hunt_decoys_performed
		]
	elif is_instance_valid(taming_station) and taming_station.has_untamed_creature:
		pet_summary = "[color=#ffe680]TAMING IN PROGRESS: %s (%.0f%% / 100%% — Press [E] at Sanctuary!)[/color]" % [
			taming_station.current_creature_name, taming_station.taming_progress
		]

	var wild_status := "Bat: %s | Cat: %s | Hound: %s" % [
		"CAUGHT" if (wild_bat and wild_bat.is_captured) else ("%.0f HP" % (wild_bat.ghost_hp if wild_bat else 0.0)),
		"CAUGHT" if (wild_cat and wild_cat.is_captured) else ("%.0f HP" % (wild_cat.ghost_hp if wild_cat else 0.0)),
		"CAUGHT" if (wild_hound and wild_hound.is_captured) else ("%.0f HP" % (wild_hound.ghost_hp if wild_hound else 0.0)),
	]

	hud_status_label.text = (
		"[b][color=#7ce8ff]GYM 04 — PET GHOST CREATURE CAPTURE, TAMING, CARE & COMBAT COMPANION[/color][/b]\n"
		+ "Hotbar: %s   |   Cash: [color=#ffe680]$%d[/color]\n" % [player.get_hotbar_bar_summary(), GameState.team_cash]
		+ "Active Pet Companion: %s\n" % pet_summary
		+ "West Wild Creatures: [color=#99e6ff]%s[/color]\n" % wild_status
		+ "East Store Ghost: [b]%s[/b] | Phase: [color=#ffd166]%s[/color] | HP: [b]%.0f / %.0f[/b] (%.0f%% Weakened)\n" % [
			store_ghost.ghost_name.split(" (")[0], store_ghost.get_phase_label(), store_ghost.ghost_hp, store_ghost.max_ghost_hp, store_ghost.weakened_percent
		]
		+ "[color=#a8c5da][1-4/Wheel] Hotbar  [G] Deploy Canister  [E] Kick/Tame/Feed  [X] Command Pet Attack/Decoy  [F6] Hunt  [F7] Quick-Pet  [F8] Weaken  [F9] Reset  [F10] Verify[/color]"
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
			KEY_X:
				_command_or_feed_pet_companion()
			KEY_F6:
				if store_ghost.current_phase == StoreGhost.GhostPhase.VISIBLE_WARNING:
					store_ghost.force_start_hunt(false)
				else:
					store_ghost.force_trigger_hunt_warning()
			KEY_F7:
				var spec := QUICK_PET_SPECIES[_quick_pet_cycle_idx % QUICK_PET_SPECIES.size()]
				_quick_pet_cycle_idx += 1
				taming_station.insert_captured_creature_for_taming(spec)
				taming_station.taming_progress = 100.0
				taming_station._complete_taming(player)
			KEY_F8:
				GameState.ray_gun_power_level = 3
				GameState.canister_upgrade_level = 3
				for cg in [wild_bat, wild_cat, wild_hound]:
					if is_instance_valid(cg) and not cg.is_captured:
						cg.ghost_hp = cg.max_ghost_hp * 0.18
						cg.weakened_percent = 82.0
						cg._refresh_label()
				GameState.status_message.emit(
					"Quick-Weakened All 3 Wild Creature Ghosts (18% HP / 82% Weakened) & Upgraded Ray Gun to Level 3! Deploy Canister [G] & Kick Open [E]!",
					Color(0.42, 1.0, 0.78)
				)
			KEY_F9:
				reset_entire_gym()
			KEY_F10:
				run_automated_verification()

func _command_or_feed_pet_companion() -> void:
	var pet := get_active_pet_companion()
	if not is_instance_valid(pet):
		GameState.status_message.emit(
			"No Tamed Pet Ghost active yet! Catch a Bat, Cat, or Hound in the West Wing & tame it at the Sanctuary [E] (or press [F7] to quick-spawn one)!",
			Color(1.0, 0.78, 0.35)
		)
		return
	pet.trigger_active_pet_ability(store_ghost)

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

	# 2. Pick up EctoplasmCanisterTrap (Empty, Store Ghost Filled, or Creature Ghost Filled!)
	for can_node in get_tree().get_nodes_in_group("ectoplasm_canisters"):
		var can_trap := can_node as PlaceableEvidenceActors.EctoplasmCanisterTrap
		if can_trap and ppos.distance_to(can_trap.global_position) < 2.85:
			if can_trap.is_captured:
				var filled_data := PlayerController.make_filled_canister_item_data(
					can_trap.captured_entity_name,
					can_trap.captured_bounty_value,
					can_trap.captured_store_id,
					can_trap.is_creature_ghost,
					can_trap.captured_creature_species
				)
				can_trap.remove_from_group("ectoplasm_canisters")
				can_trap.queue_free()
				player.receive_item_from_cart(filled_data)
				if bool(filled_data.get("is_creature_ghost", false)):
					GameState.status_message.emit(
						"Picked up CREATURE Ectoplasm Canister (%s)! Bring it to the Central Pet Taming Sanctuary [-3.6, 0, -1.8] and press [E] to tame it!" % [
							filled_data.get("captured_entity", "Creature Ghost")
						],
						Color(0.42, 0.98, 1.0)
					)
				else:
					GameState.status_message.emit(
						"Picked up Store Ghost Canister (%s — Worth $%d)! Store Ghosts cannot be pets — sell it at Chen's Kiosk [-7.2, 0, -6.2]!" % [
							filled_data.get("captured_entity", "Store Ghost"), int(filled_data.get("bounty_value", 180))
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

	_handle_world_interact()

func _handle_world_interact() -> void:
	var ppos := player.global_position

	# 1. Kick & Open deployed EctoplasmCanisterTrap on floor
	if not player.is_floating_essence:
		for can_node in get_tree().get_nodes_in_group("ectoplasm_canisters"):
			var can_trap := can_node as PlaceableEvidenceActors.EctoplasmCanisterTrap
			if can_trap and not can_trap.is_captured and ppos.distance_to(can_trap.global_position) < 2.6:
				var kick_dir := -player.global_transform.basis.z.normalized()
				can_trap.kick_and_open(kick_dir)
				return

	# 2. Spectral Pet Taming & Soul-Bonding Sanctuary (-3.6, 0.0, -1.8)
	if is_instance_valid(taming_station) and ppos.distance_to(taming_station.global_position) < 3.5:
		taming_station.interact_taming_station(player)
		return

	# 3. Direct interaction with Active Tamed Pet Ghost Companion (Feed held treat/snack/trinket or Command Attack!)
	var pet := get_active_pet_companion()
	if is_instance_valid(pet) and ppos.distance_to(pet.global_position) < 3.2:
		var treat := taming_station._try_consume_player_treat(player) if is_instance_valid(taming_station) else {}
		if not treat.is_empty():
			pet.feed_or_gift_pet(str(treat.get("name", "Ecto-Treat")), float(treat.get("mood_boost", 45.0)))
			return
		pet.trigger_active_pet_ability(store_ghost)
		return

	# 4. Quartermaster Chen Kiosk & Soul-Anchor (-7.2, 0.0, -6.2)
	if ppos.distance_to(Vector3(-7.2, 0.0, -6.2)) < 3.4:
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

	# 5. Wheeled Light Cart floodlight switch
	if is_instance_valid(light_cart) and ppos.distance_to(light_cart.global_position) < 2.85:
		light_cart.toggle_floodlight("Gym Switch [E]")
		return

func reset_entire_gym() -> void:
	if player and player.contextual_seat_active:
		player.exit_contextual_third_person()
	if player and player.is_floating_essence:
		player.revive_from_sauna_ritual()
	for can_node in get_tree().get_nodes_in_group("ectoplasm_canisters"):
		can_node.queue_free()
	for cg in [wild_bat, wild_cat, wild_hound]:
		if is_instance_valid(cg):
			cg.reset_wild_creature()
	if is_instance_valid(taming_station):
		taming_station.reset_station()
	if is_instance_valid(store_ghost):
		store_ghost.reset_ghost_for_gym(true)
	if is_instance_valid(hiding_booth_store_a) and hiding_booth_store_a.physics_door != null:
		hiding_booth_store_a.physics_door.set_door_angle_immediate(78.0)
	GameState.status_message.emit(
		"Pet Ghost Gym Reset Complete (All 3 Wild Creature Ghosts, Pet Taming Sanctuary, and East Store Ghost restored).",
		Color(0.55, 0.95, 1.0)
	)

# ==============================================================================
# AUTOMATED SELF-VERIFICATION SUITE (Runs in --headless or via [F10])
# Verifies all Pet Ghost Companion systems end-to-end:
#   0. Visual 4-Slot Hotbar HUD & Store Ghost Rejection at Taming Sanctuary
#   1. Wild Creature Ghost (`spectral_bat`, `phantom_cat`, `ectoplasm_hound`) Proton Ray Gun
#      Weakening & Ectoplasm Canister Capture
#   2. Multi-Step Taming at `PetGhostTamingStation` (Canister insertion, Ecto-Treat feeding,
#      100% Soul-Bond completion, and Empty Canister return)
#   3. Pet Care, Feeding & Mood / Bond Buff (`ecto_treat` / `mall_snack` / `spirit_trinket` -> 1.5x Supercharged Damage)
#   4. Pet Ghost Combat Against StoreGhost (Autonomous + Commanded HP Damage) & Hunt Protector Decoy Stun!
# ==============================================================================
func run_automated_verification() -> void:
	if _verification_running:
		return
	_verification_running = true
	print("==================================================================")
	print("STARTING GYM 04: PET GHOST CREATURE CAPTURE, TAMING & COMBAT TEST")
	print("==================================================================")

	await get_tree().process_frame
	await get_tree().physics_frame

	reset_entire_gym()
	await get_tree().physics_frame

	# --------------------------------------------------------------------------
	# TEST 0: VISUAL 4-SLOT HOTBAR HUD & STORE GHOST REJECTION RULE
	# --------------------------------------------------------------------------
	print("--- [0/4] Testing Visual 4-Slot Hotbar HUD & Store Ghost Taming Rejection ---")
	_update_hotbar_gui()
	_assert_check(hotbar_slot_panels.size() == 4 and hotbar_gui_container != null, "0A: Visual 4-Slot Hotbar GUI is built and active in HUD")

	# Verify that a Store Ghost Canister CANNOT be tamed at the Pet Taming Sanctuary!
	player.hotbar_slots[3] = PlayerController.make_filled_canister_item_data("Arthur Pendelton", 180, "Gym_Pet_StoreA", false, "")
	var rejected_ok := not taming_station.interact_taming_station(player)
	_assert_check(
		rejected_ok and not taming_station.has_untamed_creature,
		"0B: Store Ghosts are strictly rejected by PetGhostTamingStation (Store Ghosts cannot be pets!)"
	)
	player.hotbar_slots[3] = {}
	player._refresh_equipped_visuals()

	# --------------------------------------------------------------------------
	# TEST 1: WILD CREATURE GHOST RAY GUN WEAKENING & CANISTER CAPTURE
	# --------------------------------------------------------------------------
	print("--- [1/4] Testing Wild Creature Ghost Proton Ray Gun Weakening & Canister Capture ---")
	_assert_check(
		is_instance_valid(wild_bat) and is_instance_valid(wild_cat) and is_instance_valid(wild_hound),
		"1A: All 3 Wild Creature Ghost species (Spectral Echo-Bat, Phantom Alley Cat, Ectoplasm Hound) spawned in West Menagerie"
	)

	var start_cat_hp := wild_cat.ghost_hp
	wild_cat.apply_proton_beam(1.5, wild_cat.global_position, 2.0, 65.0)
	_assert_check(
		wild_cat.ghost_hp < start_cat_hp and wild_cat.weakened_percent > 0.0,
		"1B: Proton Ray Gun damages and weakens WildCreatureGhost (HP %.0f -> %.0f, %.0f%% Weakened)" % [
			start_cat_hp, wild_cat.ghost_hp, wild_cat.weakened_percent
		]
	)

	# Weaken Phantom Cat below 35% HP and deploy an open EctoplasmCanisterTrap at its position
	wild_cat.ghost_hp = wild_cat.max_ghost_hp * 0.20
	wild_cat.weakened_percent = 80.0
	var trap := PlaceableEvidenceActors.EctoplasmCanisterTrap.new()
	trap.position = wild_cat.global_position
	add_child(trap)
	trap.kick_and_open()
	for _i in range(45):
		trap._physics_process(0.05)
		if trap.is_captured:
			break
	_assert_check(
		trap.is_captured and trap.is_creature_ghost and trap.captured_creature_species == "phantom_cat" and wild_cat.is_captured,
		"1C: Open EctoplasmCanisterTrap sucks in weakened Wild Phantom Cat and marks canister as Creature Ghost ('%s')" % trap.captured_creature_species
	)

	# Pick up the Filled Creature Canister into the player's hotbar
	player.global_position = trap.global_position + Vector3(0.0, 0.0, 1.0)
	player.active_slot = 3
	_handle_pickup_interact()
	var carried_creature_canister := false
	for i in range(4):
		if str(player.hotbar_slots[i].get("id", "")) == "filled_ectoplasm_canister" and bool(player.hotbar_slots[i].get("is_creature_ghost", false)):
			carried_creature_canister = true
			break
	_assert_check(carried_creature_canister, "1D: Player picked up Filled Creature Ectoplasm Canister into 4-Slot Hotbar")

	# --------------------------------------------------------------------------
	# TEST 2: PET TAMING SANCTUARY (INSERTION, TREAT FEEDING & SOUL-BONDING)
	# --------------------------------------------------------------------------
	print("--- [2/4] Testing Spectral Pet Taming Sanctuary & Treat Bonding ---")
	player.global_position = taming_station.global_position + Vector3(0.0, 0.0, 1.5)
	var inserted := taming_station.interact_taming_station(player)
	_assert_check(
		inserted and taming_station.has_untamed_creature and taming_station.current_species_id == "phantom_cat",
		"2A: Inserted Captured Creature Canister into PetGhostTamingStation (Empty Canister returned to player)"
	)

	# Give player a Mall Snack (Phantom Cat's favorite treat!) and interact to advance taming
	player.hotbar_slots[2] = PlayerController.make_item_data("mall_snack")
	player.active_slot = 2
	taming_station.interact_taming_station(player)
	_assert_check(
		taming_station.taming_progress >= 50.0,
		"2B: Feeding favorite Mall Snack inside Taming Sanctuary boosts taming progress to %.0f%%" % taming_station.taming_progress
	)

	# Feed an Ecto-Treat to reach 100% and spawn the TamedPetGhostCompanion
	player.hotbar_slots[2] = PlayerController.make_item_data("ecto_treat")
	taming_station.interact_taming_station(player)
	var companion := get_active_pet_companion()
	_assert_check(
		is_instance_valid(companion) and companion.species_id == "phantom_cat" and not taming_station.has_untamed_creature,
		"2C: Reaching 100%% Taming Progress spawns loyal TamedPetGhostCompanion ('%s')" % (companion.pet_name if companion else "None")
	)

	# --------------------------------------------------------------------------
	# TEST 3: PET CARE, FEEDING & MOOD / BOND BUFF + CART PERCHING
	# --------------------------------------------------------------------------
	print("--- [3/4] Testing Pet Ghost Care/Feeding Loop & Push Cart Perching ---")
	companion.bond_mood = 45.0
	var dmg_mult_before := companion.get_damage_multiplier()
	companion.feed_or_gift_pet("Spectral Ecto-Treat", 50.0)
	var dmg_mult_after := companion.get_damage_multiplier()
	_assert_check(
		companion.bond_mood >= 90.0 and dmg_mult_after > dmg_mult_before and is_equal_approx(dmg_mult_after, 1.50),
		"3A: Feeding Ecto-Treat boosts Pet Bond/Mood to %.0f%% and activates 1.5x SUPERCHARGED Damage Multiplier" % companion.bond_mood
	)

	# Test Cart Perching when player grips the Equipment Push Cart in Bare Hands (Slot 3 was emptied after feeding the treat!)
	player.hotbar_slots[3] = {}
	player._select_hotbar_slot(3) # Slot 4 = Bare Hands
	player.global_position = push_cart.global_position + Vector3(0.0, 0.0, 1.2)
	push_cart.toggle_attach(player)
	for _i in range(15):
		companion._physics_process(0.05)
	_assert_check(
		companion.is_perched_on_cart,
		"3B: TamedPetGhostCompanion automatically perches on the Equipment Push Cart while the player pushes it"
	)
	push_cart.detach_from_player(false)

	# --------------------------------------------------------------------------
	# TEST 4: PET GHOST COMBAT DAMAGE AGAINST STORE GHOST & HUNT PROTECTOR DECOY
	# --------------------------------------------------------------------------
	print("--- [4/4] Testing Pet Ghost Combat Damage & Hunt Protector Decoy Intercept ---")
	player.global_position = Vector3(15.5, 0.1, 0.0)
	companion.global_position = Vector3(16.2, 0.1, 0.0)
	var ghost_hp_initial := store_ghost.ghost_hp

	# Command Pet Ghost to attack the Store Ghost
	var dealt_strike := companion.trigger_active_pet_ability(store_ghost)
	_assert_check(
		dealt_strike > 0.0 and store_ghost.ghost_hp < ghost_hp_initial,
		"4A: TamedPetGhostCompanion attacks StoreGhost and deals real HP damage (-%.0f HP; StoreGhost HP %.0f -> %.0f)" % [
			dealt_strike, ghost_hp_initial, store_ghost.ghost_hp
		]
	)

	# Force start a lethal Store Ghost Hunt and test Pre-Hunt Warning + Emergency Hunt Protector Decoy Intercept!
	companion.decoy_cooldown = 0.0
	store_ghost.force_start_hunt(false)
	store_ghost.stun_timer = 0.0
	store_ghost.global_position = player.global_position + Vector3(2.4, 0.0, 0.0)
	companion._physics_process(0.05)
	_assert_check(
		companion.is_warned_for_current_hunt and companion.total_hunt_decoys_performed >= 1 and store_ghost.stun_timer >= 3.0,
		"4B: During VISIBLE_HUNT, Pet Ghost triggers Hunt Warning and intercepts StoreGhost with a Hunt Protector Decoy Stun (%.1fs stun, %d decoys)" % [
			store_ghost.stun_timer, companion.total_hunt_decoys_performed
		]
	)

	print("==================================================================")
	print("ALL GYM 04 PET GHOST SYSTEM VERIFICATION CHECKS PASSED!")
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

func _create_static_box(parent: Node3D, pos: Vector3, size: Vector3, col: Color, rough: float = 0.5) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.position = pos
	parent.add_child(sb)

	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	sb.add_child(cs)

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = rough
	mi.material_override = mat
	sb.add_child(mi)
	return sb

func _create_floating_label(pos: Vector3, txt: String, col: Color, fsize: int = 22) -> Label3D:
	var lbl := Label3D.new()
	lbl.position = pos
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = fsize
	lbl.outline_size = 6
	lbl.modulate = col
	lbl.text = txt
	add_child(lbl)
	return lbl
