class_name PlayerController
extends CharacterBody3D
## Megamall Anomaly — Co-op Investigator Controller.
## Features:
## - 4-Slot Hotbar ([1]–[4]) + "Hands" Pseudo-5th Slot (carries Hands-Only items like Death Inventory Crate,
##   Heavy Hydraulic Assembly, Escalator Relay Fuse Box, or a 5th overflow tool when slots 1-4 are full).
## - Switching to [1]–[4] while holding an item in Hands automatically drops the Hands item if there is no slot for it.
## - On death: stores all player inventory inside a Death Inventory Crate (unusable until opened; opening spills
##   items onto the floor near where opened to prevent 4-slot hotbar overrides) and locks camera to 3rd-Person Ectoplasm Form.
## - Overhauled Stair & Escalator Slope Collision (52° max slope, 0.35m floor snap, and 0.42m kinematic stair step-up).

signal hotbar_changed(slot_index: int, tool_name: String, mode_detail: String)
signal vitality_updated(hp: float, stamina: float, ward_sec: float, active_buff: String)
signal camera_mode_changed(is_third_person: bool, context_reason: String)
signal player_died_with_inventory(death_pos: Vector3, killer_name: String, stored_items: Array)
signal meal_finished()

const WALK_SPEED: float = 4.5
const SPRINT_SPEED: float = 6.9
const JUMP_VELOCITY: float = 4.6
const MOUSE_SENSITIVITY: float = 0.0024
const MAX_STEP_HEIGHT: float = 0.42

## Co-op Multiplayer Peer ID (1 = Host / Solo, >1 = Joined Co-op Client)
var peer_id: int = 1
var nametag_label: Label3D = null
var _net_target_pos: Vector3 = Vector3(2.0, 0.1, 0.0)
var _net_target_yaw: float = 0.0
var _net_target_pitch: float = 0.0
var _net_velocity: Vector3 = Vector3.ZERO
var _net_held_item_label: String = "EMF Reader"
var _net_emitting_noise: bool = true
var _net_sync_timer: float = 0.0

var health: float = 100.0
var stamina: float = 100.0
var pink_salt_ward_timer: float = 0.0
var food_buff_timer: float = 0.0
var food_buff_name: String = "None"

## Death & Locked 3rd-Person Ectoplasm Form state
var is_floating_essence: bool = false
var last_death_position: Vector3 = Vector3.ZERO

## Camera state: First-Person default with smooth SpringArm3D transition to Third-Person
var is_third_person: bool = false
var contextual_seat_active: bool = false
var contextual_reason: String = "First-Person Investigator View"
var is_eating_meal: bool = false
var eating_timer: float = 0.0
var eating_duration: float = 5.0
var _camera_blend: float = 0.0
var _stride_phase: float = 0.0

## Hiding spot witness state (read by StoreGhost)
var is_hidden_without_witness: bool = false
var active_hiding_spot: Node3D = null

## Strict 4-Slot Hotbar ([1]-[4]) + "Hands" Pseudo-5th Slot
var active_slot: int = 0
var hotbar_slots: Array[Dictionary] = [{}, {}, {}, {}]
var hand_slot_item: Dictionary = {}

var use_fahrenheit: bool = false
var photo_exposures_left: int = 10
## Dual-Band FM / AM Spirit Box Channels:
## - FM Band (< 200.0): 87.9 FM, 91.5 FM, 98.3 FM, 104.7 FM
## - AM Band (>= 200.0): 317 kHz AM (03:17 AM Safe Clue & Emergency Broadcast), 660 kHz AM (Ghost EVP Band), 1080 kHz AM (Mall Security Loop)
var spirit_box_channels: Array[float] = [87.9, 91.5, 98.3, 104.7, 317.0, 660.0, 1080.0]
var spirit_box_channel_idx: int = 0 # 87.9 FM default ([R] toggles FM <-> 317 AM, [RMB] sweeps all channels)
var spirit_box_power_on: bool = true
var _radio_hint_broadcast_timer: float = 0.0
var grabbed_physics_door: Node3D = null
var uv_light_power_on: bool = true
var uv_narrow_beam: bool = true
var uv_prints_discovered: int = 0
var proton_heat: float = 0.0
var is_firing_proton: bool = false
var proton_wrangle_distances: Array[float] = [3.2, 1.8, 5.0]
var proton_wrangle_idx: int = 0 # 0 = 3.2m Tether, 1 = 1.8m Reel-In, 2 = 5.0m Push
var canister_radius_presets: Array[float] = [1.5, 2.2, 3.2]
var canister_radius_idx: int = 1 # 2.2m default circular capture range
var _tracked_ghost_world_pos: Vector3 = Vector3.ZERO
var _tracked_ghost_hp_text: String = ""
var voice_menu_open: bool = false
var helium_timer: float = 0.0
var is_mannequin_posed: bool = false
var audio_recorder_reverse_mode: bool = false
var sls_scan_timer: float = 0.0
var is_crouching: bool = false
var _crouch_toggle: bool = false
var walkie_channels: Array[String] = [
	"462.56 MHz (CH-1 Team)",
	"462.61 MHz (CH-2 Scout)",
	"462.66 MHz (CH-3 Cart)",
	"467.71 MHz (CH-4 Sweep)",
]
var walkie_channel_idx: int = 0

## Nodes built on _ready
var head_pivot: Node3D = null
var fp_eye_marker: Marker3D = null
var spring_arm: SpringArm3D = null
var main_camera: Camera3D = null
var belt_flashlight: SpotLight3D = null
var uv_spotlight: SpotLight3D = null
var flash_omni: OmniLight3D = null
var character_visual_root: Node3D = null
var ectoplasm_visual_root: Node3D = null
var ectoplasm_anim_player: AnimationPlayer = null
var indicator_rig: EquipmentIndicatorRig = null
var hand_crate_visual: Node3D = null
var heavy_part_visual: Node3D = null
var fuse_box_visual: Node3D = null
var voip_emitter: AudioStreamPlayer3D = null

## Dedicated Equipment & Flashlight Audio Players
var emf_beep_player: AudioStreamPlayer3D = null
var spirit_static_player: AudioStreamPlayer3D = null
var spirit_evp_player: AudioStreamPlayer3D = null
var flashlight_click_player: AudioStreamPlayer3D = null
var tool_sfx_player: AudioStreamPlayer3D = null
var _emf_beep_timer: float = 0.0
var _thermal_beep_timer: float = 0.0
var _current_emf_reading: int = 1
var _current_temp_reading_c: float = 20.5
var _sfx_click_on: AudioStream = null
var _sfx_click_off: AudioStream = null
var _sfx_emf_beep: AudioStream = null
var _sfx_thermal_beep: AudioStream = null
var _sfx_camera_shutter: AudioStream = null
var _sfx_spirit_static: AudioStream = null
var _sfx_spirit_evp_receptive: AudioStream = null
var _sfx_spirit_evp_corrupted: AudioStream = null

var _yaw: float = 0.0
var _pitch: float = 0.0
var _flash_decay: float = 0.0
var test_override_wish_dir: Vector3 = Vector3.ZERO

static func make_item_data(item_id: String) -> Dictionary:
	match item_id:
		"emf_reader", "emf_thermal":
			return {
				"id": "emf_reader",
				"name": "EMF Reader",
				"short_label": "EMF READER",
				"icon_symbol": "((o))",
				"accent_color": Color(0.28, 0.96, 0.56),
				"model_path": "res://SourceAssets/Equipment/Prepared/SM_EMFReader.fbx",
				"can_store_in_hotbar": true,
				"two_handed_slow": false,
				"indicator_slot": 0,
				"powered_on": true,
				"can_power_toggle": true,
				"makes_noise_when_on": true,
			}
		"thermal_scanner":
			return {
				"id": "thermal_scanner",
				"name": "Thermal Scanner",
				"short_label": "THERMOMETER",
				"icon_symbol": "[°C]",
				"accent_color": Color(0.32, 0.90, 1.0),
				"model_path": "res://SourceAssets/Equipment/Prepared/SM_Thermometer.fbx",
				"can_store_in_hotbar": true,
				"two_handed_slow": false,
				"indicator_slot": 1,
				"powered_on": false,
				"can_power_toggle": true,
				"makes_noise_when_on": true,
			}
		"spirit_box", "spirit_uv":
			return {
				"id": "spirit_box",
				"name": "Spirit Box",
				"short_label": "SPIRIT BOX",
				"icon_symbol": "~FM~",
				"accent_color": Color(0.96, 0.68, 0.28),
				"model_path": "res://SourceAssets/Equipment/Prepared/SM_SpiritBox_CC0.fbx",
				"can_store_in_hotbar": true,
				"two_handed_slow": false,
				"indicator_slot": 2,
				"powered_on": false,
				"can_power_toggle": true,
				"makes_noise_when_on": true,
				"spirit_freq": 87.9,
			}
		"uv_blacklight":
			return {
				"id": "uv_blacklight",
				"name": "UV Blacklight",
				"short_label": "UV LIGHT",
				"icon_symbol": "(UV)",
				"accent_color": Color(0.75, 0.45, 1.0),
				"model_path": "res://SourceAssets/Equipment/Prepared/SM_UVLight.fbx",
				"can_store_in_hotbar": true,
				"two_handed_slow": false,
				"indicator_slot": 3,
				"powered_on": false,
				"can_power_toggle": true,
				"makes_noise_when_on": false,
				"uv_narrow": true,
			}
		"photo_camera":
			return {
				"id": "photo_camera",
				"name": "Photo Camera (10 Exp)",
				"short_label": "PHOTO CAM",
				"icon_symbol": "[O]",
				"accent_color": Color(0.45, 0.85, 1.0),
				"model_path": "res://SourceAssets/Equipment/Prepared/SM_PhotoCamera.fbx",
				"can_store_in_hotbar": true,
				"two_handed_slow": false,
				"indicator_slot": 4,
				"powered_on": true,
				"can_power_toggle": false,
				"makes_noise_when_on": false,
			}
		"light_remote":
			return {
				"id": "light_remote",
				"name": "Light Remote Gun (60m)",
				"short_label": "LIGHT GUN",
				"icon_symbol": "=IR>",
				"accent_color": Color(1.0, 0.88, 0.35),
				"model_path": "res://SourceAssets/Equipment/Prepared/SM_MotionSensor.fbx",
				"can_store_in_hotbar": true,
				"two_handed_slow": false,
				"indicator_slot": 5,
				"powered_on": true,
				"can_power_toggle": false,
				"makes_noise_when_on": false,
			}
		"proton_gun":
			return {
				"id": "proton_gun",
				"name": "Proton Ray Gun",
				"short_label": "PROTON GUN",
				"icon_symbol": "⚡>>",
				"accent_color": Color(1.0, 0.45, 0.25),
				"model_path": "res://SourceAssets/Equipment/Prepared/SM_ProtonRayGun_T1.glb",
				"can_store_in_hotbar": true,
				"two_handed_slow": false,
				"indicator_slot": 6,
				"powered_on": true,
				"can_power_toggle": false,
				"makes_noise_when_on": false,
			}
		"ectoplasm_canister":
			return {
				"id": "ectoplasm_canister",
				"name": "Ectoplasm Canister",
				"short_label": "CANISTER",
				"icon_symbol": "[(_)]",
				"accent_color": Color(0.32, 1.0, 0.65),
				"model_path": "res://SourceAssets/Equipment/Prepared/SM_EctoplasmCanister.glb",
				"can_store_in_hotbar": true,
				"two_handed_slow": false,
				"indicator_slot": 7,
				"powered_on": true,
				"can_power_toggle": false,
				"makes_noise_when_on": false,
				"deployed_seconds_left": 18.0,
			}
		"filled_ectoplasm_canister":
			return {
				"id": "filled_ectoplasm_canister",
				"name": "Filled Canister ($180)",
				"short_label": "FULL ($180)",
				"icon_symbol": "[FULL]",
				"accent_color": Color(1.0, 0.86, 0.28),
				"model_path": "res://SourceAssets/Equipment/Prepared/SM_EctoplasmCanister.glb",
				"can_store_in_hotbar": true,
				"two_handed_slow": false,
				"indicator_slot": 8,
				"powered_on": true,
				"can_power_toggle": false,
				"makes_noise_when_on": false,
				"captured_entity": "Captured Ghost",
				"bounty_value": 180,
				"captured_store_id": "",
			}
		"heavy_hydraulic":
			return {
				"id": "heavy_hydraulic",
				"name": "Heavy Hydraulic Assembly",
				"short_label": "HYDRAULIC",
				"icon_symbol": "[HVY]",
				"accent_color": Color(1.0, 0.65, 0.22),
				"model_path": "res://SourceAssets/Equipment/Prepared/SM_HeavyHydraulicAssembly.glb",
				"can_store_in_hotbar": false,
				"two_handed_slow": true,
				"indicator_slot": -1,
			}
		"escalator_fuse":
			return {
				"id": "escalator_fuse",
				"name": "Escalator Relay Fuse Crate",
				"short_label": "FUSE CRATE",
				"icon_symbol": "[FUSE]",
				"accent_color": Color(0.32, 0.95, 0.68),
				"model_path": "res://SourceAssets/Equipment/Prepared/SM_MotionSensor.fbx",
				"can_store_in_hotbar": false,
				"two_handed_slow": false,
				"indicator_slot": -1,
			}
		"surrender_keep_relic":
			return {
				"id": "surrender_keep_relic",
				"name": "Golden Shift Timecard (Surrender Relic)",
				"short_label": "SHIFT RELIC",
				"icon_symbol": "[KEY]",
				"accent_color": Color(1.0, 0.86, 0.28),
				"model_path": "res://ExternalAssets/Mall/PolyHaven/decorative_book_set_01/SM_BookSoftcover04.fbx",
				"can_store_in_hotbar": true,
				"two_handed_slow": false,
				"indicator_slot": -1,
				"powered_on": false,
				"can_power_toggle": false,
				"makes_noise_when_on": false,
			}
		"ecto_treat":
			return {
				"id": "ecto_treat",
				"name": "Spectral Ecto-Treat (Pet Food & Taming)",
				"short_label": "ECTO-TREAT",
				"icon_symbol": "[TRT]",
				"accent_color": Color(0.38, 1.0, 0.82),
				"model_path": "",
				"can_store_in_hotbar": true,
				"two_handed_slow": false,
				"indicator_slot": -1,
				"powered_on": true,
				"can_power_toggle": false,
				"makes_noise_when_on": false,
				"tame_boost": 50.0,
				"mood_boost": 45.0,
			}
		"mall_snack":
			return {
				"id": "mall_snack",
				"name": "Food Court Salmon Bite (Pet Snack)",
				"short_label": "MALL SNACK",
				"icon_symbol": "[SNK]",
				"accent_color": Color(1.0, 0.78, 0.35),
				"model_path": "",
				"can_store_in_hotbar": true,
				"two_handed_slow": false,
				"indicator_slot": -1,
				"powered_on": true,
				"can_power_toggle": false,
				"makes_noise_when_on": false,
				"tame_boost": 38.0,
				"mood_boost": 40.0,
			}
		"spirit_trinket":
			return {
				"id": "spirit_trinket",
				"name": "Glowing Collar Bell Trinket (Pet Toy)",
				"short_label": "BELL TOY",
				"icon_symbol": "[BEL]",
				"accent_color": Color(0.85, 0.58, 1.0),
				"model_path": "",
				"can_store_in_hotbar": true,
				"two_handed_slow": false,
				"indicator_slot": -1,
				"powered_on": true,
				"can_power_toggle": false,
				"makes_noise_when_on": false,
				"tame_boost": 45.0,
				"mood_boost": 50.0,
			}
		_:
			if ExpandedMallGadgets.has_expanded_item(item_id):
				return ExpandedMallGadgets.get_expanded_item_catalog_entry(item_id)
			return {
				"id": item_id,
				"name": item_id,
				"short_label": item_id.to_upper(),
				"icon_symbol": "[*]",
				"accent_color": Color(0.75, 0.82, 0.90),
				"model_path": "",
				"can_store_in_hotbar": false,
				"two_handed_slow": false,
				"indicator_slot": -1,
			}

static func make_filled_canister_item_data(entity_name: String, bounty_val: int, store_id: String = "", is_creature: bool = false, creature_species: String = "") -> Dictionary:
	var d := make_item_data("filled_ectoplasm_canister")
	d["captured_entity"] = entity_name
	d["bounty_value"] = bounty_val
	d["captured_store_id"] = store_id
	d["is_creature_ghost"] = is_creature
	d["creature_species"] = creature_species
	if is_creature:
		d["name"] = "Creature Canister (%s — Tame at Sanctuary!)" % entity_name
		d["short_label"] = "PET CANISTER"
		d["icon_symbol"] = "[PET]"
		d["accent_color"] = Color(0.42, 0.96, 1.0)
	else:
		d["name"] = "Filled Canister (%s — $%d)" % [entity_name, bounty_val]
		d["short_label"] = "FULL ($%d)" % bounty_val
	return d

func is_local_player() -> bool:
	if Engine.is_editor_hint() or MultiplayerManager == null or not MultiplayerManager.is_coop_active:
		return true
	return peer_id == MultiplayerManager.get_local_peer_id()

func configure_for_peer(id: int) -> void:
	peer_id = id
	name = "Player_%d" % id
	_net_target_pos = global_position if is_inside_tree() else position
	_net_target_yaw = rotation.y
	if is_inside_tree():
		_apply_peer_role_visuals()

func _ready() -> void:
	add_to_group("players")
	# Configure CharacterBody3D slope & stair parameters for smooth escalators and platform stairs
	floor_stop_on_slope = true
	floor_constant_speed = true
	floor_block_on_wall = true
	floor_max_angle = deg_to_rad(52.0)
	floor_snap_length = 0.35
	safe_margin = 0.002

	_init_starting_4slot_hotbar()
	_build_player_hierarchy()
	_setup_equipment_audio_players()
	_apply_peer_role_visuals()
	AcousticVoipManager.voice_command_recognized.connect(_on_voice_command_for_revival)
	_refresh_equipped_visuals()

func _apply_peer_role_visuals() -> void:
	var local := is_local_player()
	if main_camera:
		main_camera.current = local
	if local:
		AcousticVoipManager.register_listener(self)
	if character_visual_root:
		character_visual_root.visible = (not local) and (not is_floating_essence)
	if indicator_rig:
		indicator_rig.visible = local
	if nametag_label:
		nametag_label.visible = not local
		_refresh_nametag_text()

func _refresh_nametag_text() -> void:
	if nametag_label == null:
		return
	var role_tag := " [HOST]" if peer_id == 1 else ""
	var item_str := _net_held_item_label if not is_local_player() else str(get_current_active_item().get("name", "Empty Hands"))
	if is_floating_essence:
		nametag_label.text = "INVESTIGATOR #%d%s — [ECTOPLASM FORM]" % [peer_id, role_tag]
		nametag_label.modulate = Color(0.35, 1.0, 0.95)
	else:
		var badge_colors := [
			Color(0.45, 0.96, 1.0),
			Color(1.0, 0.84, 0.35),
			Color(0.45, 1.0, 0.65),
			Color(0.85, 0.58, 1.0),
		]
		var col_idx := posmod(peer_id - 1, badge_colors.size())
		nametag_label.text = "INVESTIGATOR #%d%s\n[%s | HP %.0f%%]" % [peer_id, role_tag, item_str, health]
		nametag_label.modulate = badge_colors[col_idx]

func _init_starting_4slot_hotbar() -> void:
	# Slot [4] starts as Bare Hands ({}) so the player immediately has a Bare-Hand slot for pushing carts, interacting & picking up items!
	# (The starting UV Blacklight is pre-racked on the Equipment Push Cart's Shelf Slot #1).
	hotbar_slots = [
		make_item_data("emf_reader"),
		make_item_data("thermal_scanner"),
		make_item_data("spirit_box"),
		{},
	]
	hand_slot_item = {}
	active_slot = 0

## Returns true when the player is alive and their currently selected [1]-[4] hotbar slot is empty (Bare Hands).
func is_bare_handed() -> bool:
	if is_floating_essence:
		return false
	return get_current_active_item().is_empty()

func is_empty_hand_active() -> bool:
	return is_bare_handed()

func has_empty_hotbar_slot() -> bool:
	return _find_first_empty_hotbar_slot() != -1

func require_bare_hands_for_action(action_name: String) -> bool:
	if is_floating_essence:
		return false
	if is_pushing_cart():
		GameState.status_message.emit(
			"Hands are gripping the Cart! Press [LMB] to release/park the Cart before %s." % action_name,
			Color(1.0, 0.72, 0.35)
		)
		return false
	if not is_bare_handed():
		var held_name: String = str(get_current_active_item().get("name", "an item"))
		GameState.status_message.emit(
			"Bare Hands required for %s (currently holding %s)! Switch to an Empty (Bare-Hand) Hotbar Slot [1-4] or press [G] to drop/cart it first." % [action_name, held_name],
			Color(1.0, 0.72, 0.35)
		)
		return false
	return true

func get_looked_at_cart(max_dist: float = 3.1, min_dot: float = 0.52) -> MallCartSystem:
	if not is_inside_tree():
		return null
	var origin := main_camera.global_position if main_camera else (global_position + Vector3(0.0, 1.55, 0.0))
	var fwd := (-main_camera.global_transform.basis.z.normalized()) if main_camera else (-global_transform.basis.z.normalized())
	var best_cart: MallCartSystem = null
	var best_score := 999.0
	for node in get_tree().get_nodes_in_group("mall_carts"):
		var c := node as MallCartSystem
		if c == null or absf(c.global_position.y - global_position.y) > 2.2:
			continue
		var d := global_position.distance_to(c.global_position)
		if d > max_dist:
			continue
		for h_y in [0.55, 0.95, 1.35]:
			var pt := c.global_position + Vector3(0.0, h_y, 0.0)
			var to_pt := pt - origin
			var pt_len := to_pt.length()
			if pt_len > 0.10:
				var dot_val := fwd.dot(to_pt / pt_len)
				if dot_val >= min_dot:
					var score := d * (1.15 - dot_val)
					if score < best_score:
						best_score = score
						best_cart = c
	return best_cart

## Returns the closest `MallPhysicsDoor` in group `"manual_physics_doors"` that the player is looking at within `max_dist`.
func get_looked_at_physics_door(max_dist: float = 2.95, min_dot: float = 0.48) -> Node3D:
	if not is_inside_tree():
		return null
	var origin := main_camera.global_position if main_camera else (global_position + Vector3(0.0, 1.55, 0.0))
	var fwd := (-main_camera.global_transform.basis.z.normalized()) if main_camera else (-global_transform.basis.z.normalized())
	var best_door: Node3D = null
	var best_score := 999.0
	for node in get_tree().get_nodes_in_group("manual_physics_doors"):
		var d_node := node as Node3D
		if d_node == null or absf(d_node.global_position.y - global_position.y) > 2.4:
			continue
		var handle_pos: Vector3 = d_node.call("get_handle_world_position") if d_node.has_method("get_handle_world_position") else (d_node.global_position + Vector3(0.45, 1.05, 0.0))
		var center_pos: Vector3 = d_node.global_position.lerp(handle_pos, 0.55)
		var dist := global_position.distance_to(center_pos)
		if dist > max_dist:
			continue
		for probe: Vector3 in [handle_pos, center_pos, d_node.global_position + Vector3(0.25, 1.10, 0.0)]:
			var to_pt: Vector3 = probe - origin
			var pt_len: float = to_pt.length()
			if pt_len > 0.08:
				var dot_val := fwd.dot(to_pt / pt_len)
				if dot_val >= min_dot:
					var score := dist * (1.15 - dot_val)
					if score < best_score:
						best_score = score
						best_door = d_node
	return best_door

func get_current_spirit_box_freq() -> float:
	if spirit_box_channels.is_empty():
		return 87.9
	return spirit_box_channels[clampi(spirit_box_channel_idx, 0, spirit_box_channels.size() - 1)]

func is_spirit_box_am() -> bool:
	return get_current_spirit_box_freq() >= 200.0

func get_spirit_box_freq_label(short_form: bool = false) -> String:
	var f := get_current_spirit_box_freq()
	if f >= 200.0:
		return ("%.0f AM" % f) if short_form else ("%.0f kHz AM" % f)
	return ("%.1f FM" % f) if short_form else ("%.1f MHz FM" % f)

## Toggles the Spirit Box Radio directly between FM Band (87.9–104.7 FM) and AM Band (317 / 660 / 1080 kHz AM)!
func toggle_spirit_box_am_fm_band() -> void:
	if is_spirit_box_am():
		spirit_box_channel_idx = 0 # 87.9 FM
	else:
		spirit_box_channel_idx = 4 # 317 kHz AM (03:17 AM Safe Clue & Emergency Broadcast!)
	var freq := get_current_spirit_box_freq()
	AcousticVoipManager.active_spirit_box_channel = freq
	# Ensure any carried Spirit Box is powered ON so the player immediately hears the broadcast!
	for i in range(4):
		if not hotbar_slots[i].is_empty() and str(hotbar_slots[i].get("id", "")) == "spirit_box":
			hotbar_slots[i]["powered_on"] = true
			hotbar_slots[i]["spirit_freq"] = freq
	spirit_box_power_on = true
	play_flashlight_click(true)
	_refresh_equipped_visuals()
	_trigger_spirit_box_radio_broadcast(true)

## Plays an audible voice/EVP hint broadcast on `spirit_evp_player` and displays the radio transmission on the HUD!
func _trigger_spirit_box_radio_broadcast(immediate_feedback: bool = false) -> void:
	_radio_hint_broadcast_timer = 0.0
	var freq := get_current_spirit_box_freq()
	var g := _get_nearest_ghost()
	var ghost_dist := global_position.distance_to(g.global_position) if (g != null and not g.is_resolved) else 999.0

	# Play audible radio voice clip over `spirit_evp_player`
	if spirit_evp_player != null:
		var chosen_stream: AudioStream = _sfx_spirit_evp_receptive
		var chosen_pitch: float = 1.0
		if absf(freq - 317.0) < 1.0 or absf(freq - 1080.0) < 1.0:
			var clue_wav := "res://ExternalAssets/Voice/ValidationSamples/give_me_a_sign.wav"
			if ResourceLoader.exists(clue_wav):
				chosen_stream = load(clue_wav)
			chosen_pitch = 0.94
		elif g != null and not g.is_resolved and ghost_dist <= 22.0:
			chosen_stream = _sfx_spirit_evp_corrupted if g.is_corrupted_hostile else _sfx_spirit_evp_receptive
			chosen_pitch = 0.86 if g.is_corrupted_hostile else 1.02
		else:
			var scan_wav := "res://ExternalAssets/Voice/ValidationSamples/where_are_you.wav"
			if ResourceLoader.exists(scan_wav):
				chosen_stream = load(scan_wav)
			chosen_pitch = 0.98
		if chosen_stream != null:
			spirit_evp_player.stream = chosen_stream
			spirit_evp_player.volume_db = 3.5
			spirit_evp_player.pitch_scale = chosen_pitch
			spirit_evp_player.play()

	if absf(freq - 317.0) < 1.0:
		GameState.status_message.emit(
			"RADIO BROADCAST [317 kHz AM — Emergency Archive]: \"...Power failed at 03 : 17 : AM... West Store B Safe Code is 03 - 17 - AM (Golden Shift Timecard inside)...\"",
			Color(1.0, 0.88, 0.35)
		)
	elif absf(freq - 660.0) < 1.0:
		if g != null and not g.is_resolved:
			if g.is_corrupted_hostile:
				GameState.status_message.emit(
					"RADIO EVP [660 kHz AM — %s]: \"...DO NOT TOUCH THE SAFE... LEAVE OR DIE!\" [CORRUPTED HOSTILE — SURRENDER WILL BACKFIRE!]" % g.ghost_name.split(" (")[0],
					Color(1.0, 0.38, 0.38)
				)
			else:
				GameState.status_message.emit(
					"RADIO EVP [660 kHz AM — %s]: \"...My shift ended at 03 : 17 : AM... Unlock the West Safe (03-17-AM) and bring my Timecard to the Altar...\" [RECEPTIVE]" % g.ghost_name.split(" (")[0],
					Color(0.45, 1.0, 0.82)
				)
		else:
			GameState.status_message.emit(
				"RADIO [660 kHz AM — Ghost EVP Band]: \"...Safe time-lock frozen at 03 : 17 : AM...\" ([RMB] Tune | [R] Switch AM/FM)",
				Color(1.0, 0.84, 0.38)
			)
	elif absf(freq - 1080.0) < 1.0:
		GameState.status_message.emit(
			"RADIO [1080 kHz AM — Mall Security Loop]: \"...Hide out of Line-of-Sight inside Changing Rooms (Hold LMB + Drag Door Shut in Empty Hands) or inside Hanging Clothes Racks...\"",
			Color(0.55, 0.95, 1.0)
		)
	elif immediate_feedback:
		var ghost_hint := ""
		if g != null and not g.is_resolved and ghost_dist <= 20.0:
			ghost_hint = " — EVP HINT: \"%s\" (Switch to 317 AM [R / RMB] for Safe Code Clue!)" % g.get_disposition_tell_short()
		else:
			ghost_hint = " (Press [R] or [RMB] to switch to 317 kHz AM for the Safe Puzzle Hint!)"
		GameState.status_message.emit(
			"Spirit Box Tuned to %s%s" % [get_spirit_box_freq_label(), ghost_hint],
			Color(0.95, 0.72, 0.35)
		)

func _build_player_hierarchy() -> void:
	var col := CollisionShape3D.new()
	var cap_shape := CapsuleShape3D.new()
	cap_shape.radius = 0.35
	cap_shape.height = 1.78
	col.shape = cap_shape
	col.position = Vector3(0, 0.89, 0)
	add_child(col)

	# 1. Living Low-Poly Investigator Character (1.78m exact 1:1 scale)
	character_visual_root = Node3D.new()
	add_child(character_visual_root)
	var char_path := "res://SourceAssets/Characters/NormalizedLowPoly/Investigator_LowPoly.glb"
	if ResourceLoader.exists(char_path):
		var packed := load(char_path) as PackedScene
		if packed:
			var inst := packed.instantiate() as Node3D
			inst.scale = Vector3.ONE
			inst.rotation_degrees = Vector3(0.0, 180.0, 0.0)
			character_visual_root.add_child(inst)
	character_visual_root.visible = false

	# 2. Dead Locked 3rd-Person Ectoplasm Form (1.55m floating ghost mesh + cyan aura + overhead death notice)
	ectoplasm_visual_root = Node3D.new()
	add_child(ectoplasm_visual_root)
	var ecto_path := "res://SourceAssets/Characters/NormalizedLowPoly/Player_Ectoplasm_Form.glb"
	if ResourceLoader.exists(ecto_path):
		var ecto_packed := load(ecto_path) as PackedScene
		if ecto_packed:
			var ecto_inst := ecto_packed.instantiate() as Node3D
			ecto_inst.scale = Vector3.ONE
			ecto_inst.rotation_degrees = Vector3(0.0, 180.0, 0.0)
			ectoplasm_visual_root.add_child(ecto_inst)
			ectoplasm_anim_player = _find_anim_player(ecto_inst)
			_apply_ectoplasm_material_recursive(ecto_inst)

	var ecto_light := OmniLight3D.new()
	ecto_light.position = Vector3(0, 1.1, 0)
	ecto_light.light_color = Color(0.25, 0.95, 1.0)
	ecto_light.light_energy = 2.6
	ecto_light.omni_range = 5.5
	ectoplasm_visual_root.add_child(ecto_light)

	var ecto_label := Label3D.new()
	ecto_label.position = Vector3(0, 1.95, 0)
	ecto_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	ecto_label.font_size = 22
	ecto_label.outline_size = 6
	ecto_label.text = "ECTOPLASM FORM (YOU ARE DEAD)\n[Locked 3rd-Person View — Float to South Sauna & Press F or 9 to Revive]"
	ecto_label.modulate = Color(0.35, 1.0, 0.95)
	ectoplasm_visual_root.add_child(ecto_label)
	ectoplasm_visual_root.visible = false

	head_pivot = Node3D.new()
	head_pivot.position = Vector3(0, 1.60, 0)
	add_child(head_pivot)

	fp_eye_marker = Marker3D.new()
	head_pivot.add_child(fp_eye_marker)

	spring_arm = SpringArm3D.new()
	spring_arm.spring_length = 2.85
	spring_arm.margin = 0.25
	spring_arm.position = Vector3(0.35, 0.25, 0.0)
	head_pivot.add_child(spring_arm)

	main_camera = Camera3D.new()
	main_camera.fov = 75.0
	main_camera.current = true
	# Hide Visual Layer 2 (3D Stick-Figure Skeletons) from the naked eye so they ONLY appear on the SLS Camera's LCD Viewfinder!
	main_camera.set_cull_mask_value(2, false)
	head_pivot.add_child(main_camera)

	# Belt Flashlight (T) — positioned forward of the first-person viewmodel plane on the left-chest side
	# so equipped right-hand tools (EMF Reader, Camera, Spirit Box, etc.) never occlude or shadow the beam.
	belt_flashlight = SpotLight3D.new()
	belt_flashlight.position = Vector3(-0.12, -0.08, -0.58)
	belt_flashlight.light_color = Color(1.0, 0.96, 0.88)
	belt_flashlight.light_energy = 3.8
	belt_flashlight.light_volumetric_fog_energy = 1.8
	belt_flashlight.spot_range = 20.0
	belt_flashlight.spot_angle = 30.0
	belt_flashlight.shadow_enabled = true
	head_pivot.add_child(belt_flashlight)

	# UV Blacklight Cone — positioned at the front emitter nozzle ahead of the viewmodel
	uv_spotlight = SpotLight3D.new()
	uv_spotlight.position = Vector3(0.26, -0.18, -0.60)
	uv_spotlight.light_color = Color(0.58, 0.22, 1.0)
	uv_spotlight.light_energy = 4.5
	uv_spotlight.light_volumetric_fog_energy = 2.8
	uv_spotlight.spot_range = 9.5
	uv_spotlight.spot_angle = 22.0
	uv_spotlight.visible = false
	head_pivot.add_child(uv_spotlight)

	# Photo Camera Xenon Flash burst
	flash_omni = OmniLight3D.new()
	flash_omni.light_color = Color(0.92, 0.97, 1.0)
	flash_omni.light_energy = 0.0
	flash_omni.omni_range = 9.5
	flash_omni.visible = false
	head_pivot.add_child(flash_omni)

	# Diegetic 3D Equipment Indicator Rig (tucked cleanly in lower-right view with shadow casting disabled)
	indicator_rig = EquipmentIndicatorRig.new()
	indicator_rig.position = Vector3(0.30, -0.25, -0.44)
	head_pivot.add_child(indicator_rig)

	# 1. Hands-Only Visual: Death Inventory Crate held in Hands
	hand_crate_visual = Node3D.new()
	hand_crate_visual.position = Vector3(0.0, -0.34, -0.56)
	PlaceableEvidenceActors.DeathInventoryCrate._build_crate_visuals(hand_crate_visual)
	_disable_shadows_recursive(hand_crate_visual)
	hand_crate_visual.visible = false
	head_pivot.add_child(hand_crate_visual)

	# 2. Hands-Only Visual: Two-Handed Heavy Hydraulic Assembly
	heavy_part_visual = Node3D.new()
	heavy_part_visual.position = Vector3(0.0, -0.30, -0.58)
	var heavy_path := "res://SourceAssets/Equipment/Prepared/SM_HeavyHydraulicAssembly.glb"
	if ResourceLoader.exists(heavy_path):
		var hp_packed := load(heavy_path) as PackedScene
		if hp_packed:
			heavy_part_visual.add_child(hp_packed.instantiate())
	_disable_shadows_recursive(heavy_part_visual)
	heavy_part_visual.visible = false
	head_pivot.add_child(heavy_part_visual)

	# 3. Hands-Only Visual: Escalator Relay Fuse Crate
	fuse_box_visual = Node3D.new()
	fuse_box_visual.position = Vector3(0.18, -0.26, -0.48)
	var fuse_mi := MeshInstance3D.new()
	var fuse_bm := BoxMesh.new()
	fuse_bm.size = Vector3(0.26, 0.18, 0.22)
	fuse_mi.mesh = fuse_bm
	var fuse_mat := StandardMaterial3D.new()
	fuse_mat.albedo_color = Color(0.22, 0.85, 0.55)
	fuse_mat.emission_enabled = true
	fuse_mat.emission = Color(0.15, 0.75, 0.45)
	fuse_mat.emission_energy_multiplier = 1.2
	fuse_mi.material_override = fuse_mat
	fuse_box_visual.add_child(fuse_mi)
	_disable_shadows_recursive(fuse_box_visual)
	fuse_box_visual.visible = false
	head_pivot.add_child(fuse_box_visual)

	_disable_shadows_recursive(character_visual_root)
	_disable_shadows_recursive(ectoplasm_visual_root)

	voip_emitter = AudioStreamPlayer3D.new()
	voip_emitter.bus = &"VoIP_Room"
	voip_emitter.max_distance = 25.0
	add_child(voip_emitter)

	# Overhead Investigator Co-op Nametag (visible to teammates and in 3rd-person view)
	nametag_label = Label3D.new()
	nametag_label.position = Vector3(0.0, 2.02, 0.0)
	nametag_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	nametag_label.font_size = 20
	nametag_label.outline_size = 6
	nametag_label.visible = false
	add_child(nametag_label)

func _setup_equipment_audio_players() -> void:
	if ResourceLoader.exists("res://SourceAssets/EquipmentSounds/SW_Flashlight_Click_On.wav"):
		_sfx_click_on = load("res://SourceAssets/EquipmentSounds/SW_Flashlight_Click_On.wav")
	if ResourceLoader.exists("res://SourceAssets/EquipmentSounds/SW_Flashlight_Click_Off.wav"):
		_sfx_click_off = load("res://SourceAssets/EquipmentSounds/SW_Flashlight_Click_Off.wav")
	if ResourceLoader.exists("res://SourceAssets/EquipmentSounds/SW_EMF_Beep.wav"):
		_sfx_emf_beep = load("res://SourceAssets/EquipmentSounds/SW_EMF_Beep.wav")
	if ResourceLoader.exists("res://SourceAssets/EquipmentSounds/SW_Thermal_Beep.wav"):
		_sfx_thermal_beep = load("res://SourceAssets/EquipmentSounds/SW_Thermal_Beep.wav")
	if ResourceLoader.exists("res://SourceAssets/EquipmentSounds/SW_Camera_FlashShutter.wav"):
		_sfx_camera_shutter = load("res://SourceAssets/EquipmentSounds/SW_Camera_FlashShutter.wav")
	if ResourceLoader.exists("res://SourceAssets/SpiritBox/SW_SpiritBox_Scan.wav"):
		_sfx_spirit_static = load("res://SourceAssets/SpiritBox/SW_SpiritBox_Scan.wav")
	if ResourceLoader.exists("res://SourceAssets/SpiritBox/SW_SpiritBox_Placeholder.wav"):
		_sfx_spirit_evp_receptive = load("res://SourceAssets/SpiritBox/SW_SpiritBox_Placeholder.wav")
	if ResourceLoader.exists("res://SourceAssets/GhostSounds/SW_Ghost_HuntGrowl.wav"):
		_sfx_spirit_evp_corrupted = load("res://SourceAssets/GhostSounds/SW_Ghost_HuntGrowl.wav")

	emf_beep_player = AudioStreamPlayer3D.new()
	emf_beep_player.stream = _sfx_emf_beep
	emf_beep_player.max_distance = 14.0
	head_pivot.add_child(emf_beep_player)

	spirit_static_player = AudioStreamPlayer3D.new()
	spirit_static_player.stream = _sfx_spirit_static
	spirit_static_player.volume_db = -7.0
	spirit_static_player.max_distance = 14.0
	head_pivot.add_child(spirit_static_player)

	spirit_evp_player = AudioStreamPlayer3D.new()
	spirit_evp_player.stream = _sfx_spirit_evp_receptive
	spirit_evp_player.volume_db = 2.0
	spirit_evp_player.max_distance = 18.0
	head_pivot.add_child(spirit_evp_player)

	flashlight_click_player = AudioStreamPlayer3D.new()
	flashlight_click_player.stream = _sfx_click_on
	flashlight_click_player.volume_db = 0.0
	flashlight_click_player.max_distance = 12.0
	head_pivot.add_child(flashlight_click_player)

	tool_sfx_player = AudioStreamPlayer3D.new()
	tool_sfx_player.max_distance = 16.0
	head_pivot.add_child(tool_sfx_player)

func play_flashlight_click(turned_on: bool) -> void:
	if flashlight_click_player == null:
		return
	flashlight_click_player.stream = _sfx_click_on if turned_on else _sfx_click_off
	if flashlight_click_player.stream:
		flashlight_click_player.pitch_scale = randf_range(0.96, 1.04)
		flashlight_click_player.play()

func _disable_shadows_recursive(node: Node) -> void:
	if node == null:
		return
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in node.get_children():
		_disable_shadows_recursive(c)

func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for c in node.get_children():
		var found := _find_anim_player(c)
		if found:
			return found
	return null

func _apply_ectoplasm_material_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.32, 0.95, 0.92, 0.72)
		mat.emission_enabled = true
		mat.emission = Color(0.20, 0.88, 0.95)
		mat.emission_energy_multiplier = 2.5
		mi.material_override = mat
	for c in node.get_children():
		_apply_ectoplasm_material_recursive(c)

func _play_ecto_anim(anim_name: String) -> void:
	if ectoplasm_anim_player and ectoplasm_anim_player.has_animation(anim_name):
		if ectoplasm_anim_player.current_animation != anim_name:
			ectoplasm_anim_player.play(anim_name)

## Returns the currently held item dictionary from the active [1]-[4] hotbar slot (Empty dictionary `{}` = Bare Hands).
func get_current_active_item() -> Dictionary:
	if active_slot >= 0 and active_slot < 4:
		return hotbar_slots[active_slot]
	return {}

func is_item_powered_on(item_data: Dictionary) -> bool:
	if item_data.is_empty():
		return false
	return bool(item_data.get("powered_on", true))

## Returns true if the player is carrying `item_id` in any of the 4 hotbar slots AND it is currently powered ON.
func is_carrying_powered_on_item_id(item_id: String) -> bool:
	for s in hotbar_slots:
		if not s.is_empty() and str(s.get("id", "")) == item_id and bool(s.get("powered_on", false)):
			return true
	return false

## Returns the list of noise-making gadgets currently left ON on the player's body (which ghosts can hear to locate the player!).
func get_active_noisy_device_names() -> Array[String]:
	var noisy: Array[String] = []
	if is_floating_essence:
		return noisy
	for s in hotbar_slots:
		if not s.is_empty() and bool(s.get("powered_on", false)) and bool(s.get("makes_noise_when_on", false)):
			noisy.append(str(s.get("name", "Gadget")))
	if is_firing_proton:
		noisy.append("Proton Stream")
	return noisy

## Returns true if any noise-making gadget (EMF Reader, Spirit Box, Thermal Scanner) is currently left ON on the player.
func is_emitting_device_noise() -> bool:
	if not is_local_player():
		return _net_emitting_noise and not is_floating_essence
	return not get_active_noisy_device_names().is_empty()

## Toggles the power state (ON / OFF) of the currently held gadget in the active [1]-[4] hotbar slot.
func toggle_active_gadget_power() -> void:
	var cur := get_current_active_item()
	if cur.is_empty() or not bool(cur.get("can_power_toggle", false)):
		return
	var next_on := not bool(cur.get("powered_on", true))
	if active_slot >= 0 and active_slot < 4 and not hotbar_slots[active_slot].is_empty():
		hotbar_slots[active_slot]["powered_on"] = next_on

	var cur_id: String = str(cur.get("id", ""))
	if cur_id == "spirit_box":
		spirit_box_power_on = next_on
		if next_on:
			_trigger_spirit_box_radio_broadcast(true)
			return
	elif cur_id == "uv_blacklight":
		uv_light_power_on = next_on
		if next_on:
			GameState.discover_lore("LORE_UV_CIPHER_01", true)

	play_flashlight_click(next_on)
	_refresh_equipped_visuals()
	var item_name: String = str(cur.get("name", "Gadget"))
	var noise_note := " (Emitting Electronic Sound — Ghosts Can Hear!)" if (next_on and bool(cur.get("makes_noise_when_on", false))) else (" (Silent — Safe to Hide)" if not next_on else "")
	GameState.status_message.emit(
		"%s Power: %s%s" % [item_name, "ON" if next_on else "OFF", noise_note],
		Color(0.42, 1.0, 0.72) if next_on else Color(0.75, 0.82, 0.90)
	)

func is_carrying_item_id(item_id: String) -> bool:
	for s in hotbar_slots:
		if s.get("id", "") == item_id:
			return true
	return false

func consume_carried_item_id(item_id: String) -> bool:
	if active_slot >= 0 and active_slot < 4 and hotbar_slots[active_slot].get("id", "") == item_id:
		hotbar_slots[active_slot] = {}
		_refresh_equipped_visuals()
		return true
	for i in range(4):
		if hotbar_slots[i].get("id", "") == item_id:
			hotbar_slots[i] = {}
			_refresh_equipped_visuals()
			return true
	return false

func _find_first_empty_hotbar_slot() -> int:
	for i in range(4):
		if hotbar_slots[i].is_empty():
			return i
	return -1

func _unhandled_input(event: InputEvent) -> void:
	if not is_local_player():
		return
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		if is_instance_valid(grabbed_physics_door) and Input.is_action_pressed("primary_use"):
			if grabbed_physics_door.has_method("apply_mouse_drag") and main_camera != null:
				grabbed_physics_door.call("apply_mouse_drag", event.relative, global_position, main_camera.global_transform.basis)
			# Slightly dampen camera look while dragging a door with the mouse so the door stays in view
			_yaw -= event.relative.x * MOUSE_SENSITIVITY * 0.22
			_pitch = clampf(_pitch - event.relative.y * MOUSE_SENSITIVITY * 0.22, deg_to_rad(-82.0), deg_to_rad(82.0))
			rotation.y = _yaw
			head_pivot.rotation.x = _pitch
		else:
			_yaw -= event.relative.x * MOUSE_SENSITIVITY
			_pitch = clampf(_pitch - event.relative.y * MOUSE_SENSITIVITY, deg_to_rad(-82.0), deg_to_rad(82.0))
			rotation.y = _yaw
			head_pivot.rotation.x = _pitch

	if event is InputEventMouseButton:
		if not event.pressed and event.button_index == MOUSE_BUTTON_LEFT and is_instance_valid(grabbed_physics_door):
			if grabbed_physics_door.has_method("end_grab"):
				grabbed_physics_door.call("end_grab")
			grabbed_physics_door = null
		elif event.pressed:
			if event.button_index == MOUSE_BUTTON_LEFT and Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED and not voice_menu_open:
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			elif event.button_index == MOUSE_BUTTON_WHEEL_UP and not is_floating_essence and not voice_menu_open:
				cycle_hotbar_slot(-1)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and not is_floating_essence and not voice_menu_open:
				cycle_hotbar_slot(1)

	if event is InputEventKey and event.pressed and not event.echo and not is_floating_essence and not voice_menu_open:
		var ke := event as InputEventKey
		if ke.keycode == KEY_R and is_carrying_item_id("spirit_box"):
			toggle_spirit_box_am_fm_band()
			return

	if event.is_action_pressed("ui_cancel"):
		if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		else:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

## Returns true if the player is currently attached to and pushing any cart (Equipment Push Cart or Wheeled Light Cart).
func is_pushing_cart() -> bool:
	if not is_inside_tree():
		return false
	for node in get_tree().get_nodes_in_group("mall_carts"):
		var c := node as MallCartSystem
		if c and c.is_attached_to_player and c.attached_player == self:
			return true
	return false

func _physics_process(delta: float) -> void:
	if not is_local_player():
		_tick_remote_peer_interpolation(delta)
		return

	_update_camera_transition(delta)
	_update_vitality_and_buffs(delta)
	_handle_tool_and_hotbar_inputs(delta)
	_tick_live_equipment_indicators(delta)

	if _flash_decay > 0.0:
		_flash_decay = maxf(0.0, _flash_decay - delta * 6.0)
		flash_omni.light_energy = _flash_decay * 14.0
		flash_omni.visible = _flash_decay > 0.02

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if input_dir.length() > 0.1 and contextual_seat_active and not is_floating_essence:
		if not is_eating_meal:
			exit_contextual_third_person()

	var is_slow_heavy := bool(get_current_active_item().get("two_handed_slow", false)) and helium_timer <= 0.0
	var pushing_cart := is_pushing_cart()
	var wish_dir := test_override_wish_dir if test_override_wish_dir != Vector3.ZERO else (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
	if is_mannequin_posed and (wish_dir != Vector3.ZERO or str(get_current_active_item().get("id", "")) != "mannequin_disguise"):
		is_mannequin_posed = false
		if not contextual_seat_active:
			is_third_person = false
			contextual_reason = "First-Person Investigator View"
			camera_mode_changed.emit(false, contextual_reason)
		GameState.status_message.emit("Mannequin Pose broken by movement!", Color(1.0, 0.78, 0.35))
	var is_moving := (wish_dir != Vector3.ZERO and not contextual_seat_active and not is_mannequin_posed)

	if not is_on_floor():
		velocity.y -= 9.8 * delta
	elif Input.is_action_just_pressed("jump") and not contextual_seat_active and not is_slow_heavy and not pushing_cart:
		_crouch_toggle = false
		is_crouching = false
		velocity.y = JUMP_VELOCITY

	var speed := WALK_SPEED
	var is_sprinting := false
	if is_floating_essence:
		speed = 6.2
	elif pushing_cart:
		# Cannot sprint while pushing a cart, and moving a cart consumes extra stamina (18.0/s)!
		is_sprinting = false
		if is_moving:
			stamina = maxf(0.0, stamina - 18.0 * delta)
			speed = (WALK_SPEED * 0.82) if stamina > 2.0 else (WALK_SPEED * 0.42)
		else:
			stamina = minf(100.0, stamina + 4.5 * delta)
			speed = WALK_SPEED * 0.82
		if is_crouching:
			speed *= 0.72
	elif is_slow_heavy:
		speed = WALK_SPEED * 0.50
		if is_moving:
			stamina = maxf(0.0, stamina - 10.0 * delta)
		else:
			stamina = minf(100.0, stamina + 6.0 * delta)
	elif Input.is_action_pressed("sprint") and stamina > 5.0 and is_moving:
		_crouch_toggle = false
		is_crouching = false
		speed = SPRINT_SPEED
		is_sprinting = true
		stamina = maxf(0.0, stamina - 14.0 * delta)
	else:
		stamina = minf(100.0, stamina + 9.0 * delta)
		if is_crouching:
			speed = WALK_SPEED * 0.65

	if pink_salt_ward_timer > 0.0 and not is_slow_heavy:
		speed *= 1.15
	if food_buff_timer > 0.0 and ("Hot Pot" in food_buff_name or "Salt Broth" in food_buff_name) and not is_slow_heavy:
		speed *= (1.25 if "Hot Pot" in food_buff_name else 1.15)
	if helium_timer > 0.0:
		speed *= 1.30

	if is_moving:
		velocity.x = wish_dir.x * speed
		velocity.z = wish_dir.z * speed
		_stride_phase += delta * (12.0 if is_sprinting else 8.0)
		character_visual_root.position.y = abs(sin(_stride_phase)) * 0.045
		_play_ecto_anim("sprint" if is_sprinting else "walk")
	else:
		velocity.x = move_toward(velocity.x, 0.0, speed * 8.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, speed * 8.0 * delta)
		var target_char_y := -0.22 if contextual_seat_active else 0.0
		character_visual_root.position.y = lerpf(character_visual_root.position.y, target_char_y, 0.2)
		_play_ecto_anim("idle")

	if is_floating_essence:
		_stride_phase += delta * 3.2
		ectoplasm_visual_root.position.y = 0.12 + sin(_stride_phase) * 0.08

	_try_stair_step_up(delta, wish_dir)
	move_and_slide()

	if MultiplayerManager != null and MultiplayerManager.is_coop_active and multiplayer.has_multiplayer_peer():
		_net_sync_timer += delta
		if _net_sync_timer >= 0.04:
			_net_sync_timer = 0.0
			var cur_item_name := str(get_current_active_item().get("name", "Empty Hands"))
			_rpc_sync_remote_state.rpc(
				global_position,
				rotation.y,
				head_pivot.rotation.x,
				velocity,
				is_floating_essence,
				belt_flashlight.visible,
				uv_spotlight.visible,
				cur_item_name,
				health,
				is_emitting_device_noise(),
				is_hidden_without_witness,
				contextual_seat_active
			)

func _tick_remote_peer_interpolation(delta: float) -> void:
	if main_camera and main_camera.current:
		main_camera.current = false
	if indicator_rig:
		indicator_rig.visible = false
	global_position = global_position.lerp(_net_target_pos, clampf(delta * 16.0, 0.0, 1.0))
	rotation.y = lerp_angle(rotation.y, _net_target_yaw, clampf(delta * 16.0, 0.0, 1.0))
	if head_pivot:
		head_pivot.rotation.x = lerpf(head_pivot.rotation.x, _net_target_pitch, clampf(delta * 16.0, 0.0, 1.0))
	velocity = _net_velocity

	var horiz_speed := Vector2(_net_velocity.x, _net_velocity.z).length()
	if horiz_speed > 0.25:
		_stride_phase += delta * (12.0 if horiz_speed > 5.2 else 8.0)
		character_visual_root.position.y = abs(sin(_stride_phase)) * 0.045
		_play_ecto_anim("sprint" if horiz_speed > 5.2 else "walk")
	else:
		var target_char_y := -0.22 if contextual_seat_active else 0.0
		character_visual_root.position.y = lerpf(character_visual_root.position.y, target_char_y, 0.2)
		_play_ecto_anim("idle")

	if is_floating_essence:
		_stride_phase += delta * 3.2
		ectoplasm_visual_root.position.y = 0.12 + sin(_stride_phase) * 0.08

	character_visual_root.visible = not is_floating_essence
	ectoplasm_visual_root.visible = is_floating_essence
	if nametag_label:
		nametag_label.visible = true
		_refresh_nametag_text()

@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_sync_remote_state(
	pos: Vector3,
	yaw: float,
	pitch: float,
	vel: Vector3,
	dead_ecto: bool,
	flashlight_on: bool,
	uv_on: bool,
	held_item_label: String,
	hp: float,
	emitting_noise: bool,
	hidden_undetected: bool,
	seated: bool
) -> void:
	if is_local_player():
		return
	_net_target_pos = pos
	_net_target_yaw = yaw
	_net_target_pitch = pitch
	_net_velocity = vel
	is_floating_essence = dead_ecto
	if belt_flashlight:
		belt_flashlight.visible = flashlight_on
	if uv_spotlight:
		uv_spotlight.visible = uv_on
	_net_held_item_label = held_item_label
	health = hp
	_net_emitting_noise = emitting_noise
	is_hidden_without_witness = hidden_undetected
	contextual_seat_active = seated
	_refresh_nametag_text()

## Kinematic Stair Step-Up for small platform stairs and thresholds up to MAX_STEP_HEIGHT (0.42m).
## Strictly ignores sloped ramps/escalators so `move_and_slide()` climbs slopes smoothly without vertical bounce!
func _try_stair_step_up(delta: float, wish_dir: Vector3) -> void:
	if wish_dir == Vector3.ZERO or not is_on_floor() or velocity.y > 0.1:
		return
	var horiz_motion := Vector3(velocity.x * delta, 0.0, velocity.z * delta)
	if horiz_motion.length_squared() < 0.00001:
		return
	# Only step up if horizontal movement hits a near-vertical step riser (never a walkable slope/ramp!)
	var horiz_col := KinematicCollision3D.new()
	if not test_move(global_transform, horiz_motion, horiz_col):
		return
	var front_normal := horiz_col.get_normal()
	if absf(front_normal.y) > 0.20:
		return
	var up_vec := Vector3(0.0, MAX_STEP_HEIGHT, 0.0)
	if test_move(global_transform, up_vec):
		return
	var step_xf := global_transform.translated(up_vec)
	var lookahead := horiz_motion.normalized() * maxf(horiz_motion.length(), 0.14)
	if test_move(step_xf, lookahead):
		return
	step_xf = step_xf.translated(lookahead)
	var down_collision := KinematicCollision3D.new()
	if test_move(step_xf, Vector3(0.0, -MAX_STEP_HEIGHT, 0.0), down_collision):
		var normal := down_collision.get_normal()
		# Require the top of the step to be flat horizontal (<= 4 degrees), never a sloped ramp!
		if normal.angle_to(Vector3.UP) <= deg_to_rad(4.0):
			var step_rise := MAX_STEP_HEIGHT - down_collision.get_travel().length()
			if step_rise > 0.015 and step_rise <= MAX_STEP_HEIGHT:
				var lift_vec := Vector3(0.0, step_rise + 0.01, 0.0)
				if not test_move(global_transform, lift_vec):
					global_position += lift_vec

func _update_camera_transition(delta: float) -> void:
	# While dead (is_floating_essence), 3rd-person view on the Ectoplasm Form is strictly locked!
	if is_floating_essence:
		is_third_person = true
	if head_pivot:
		var target_head_y := 1.02 if (is_crouching and not is_floating_essence and not contextual_seat_active) else 1.60
		head_pivot.position.y = lerpf(head_pivot.position.y, target_head_y, clampf(delta * 11.0, 0.0, 1.0))
	var target_blend: float = 1.0 if is_third_person else 0.0
	_camera_blend = lerpf(_camera_blend, target_blend, clampf(delta * 8.5, 0.0, 1.0))
	var fp_pos := fp_eye_marker.global_position
	var tp_pos := head_pivot.to_global(Vector3(0.35, 0.35, 2.75))
	main_camera.global_position = fp_pos.lerp(tp_pos, _camera_blend)

	character_visual_root.visible = (_camera_blend > 0.18) and not is_floating_essence
	ectoplasm_visual_root.visible = is_floating_essence
	if nametag_label:
		nametag_label.visible = (_camera_blend > 0.35) and not is_floating_essence
		if nametag_label.visible:
			_refresh_nametag_text()

	var cur_item := get_current_active_item()
	var ind_slot: int = cur_item.get("indicator_slot", -1)
	var fp_visible := (_camera_blend < 0.55) and not is_floating_essence
	indicator_rig.visible = fp_visible and (ind_slot >= 0)
	hand_crate_visual.visible = (not is_floating_essence) and (cur_item.get("id", "") == "death_crate")
	heavy_part_visual.visible = (not is_floating_essence) and (cur_item.get("id", "") == "heavy_hydraulic")
	fuse_box_visual.visible = (not is_floating_essence) and (cur_item.get("id", "") == "escalator_fuse")

func enter_contextual_third_person(seat_world_pos: Vector3, reason: String) -> void:
	if is_floating_essence:
		return
	if not require_bare_hands_for_action(reason):
		return
	contextual_seat_active = true
	is_third_person = true
	contextual_reason = reason
	global_position = Vector3(seat_world_pos.x, global_position.y, seat_world_pos.z)
	velocity = Vector3.ZERO
	camera_mode_changed.emit(true, reason)
	GameState.status_message.emit("3rd-Person Camera Active: %s (Press WASD or [B] to stand up)" % reason, Color(0.55, 0.95, 1.0))

## Sits the player down at the Food Court table in 3rd-Person View for a minimum of `min_duration` (5.0s) while the eating bar fills up!
func start_eating_at_table(seat_world_pos: Vector3, table_look_target: Vector3, min_duration: float = 5.0) -> void:
	if is_floating_essence:
		return
	if not require_bare_hands_for_action("sitting at the Food Court Table to eat"):
		return
	is_eating_meal = true
	eating_timer = 0.0
	eating_duration = maxf(5.0, min_duration)
	contextual_seat_active = true
	is_third_person = true
	global_position = Vector3(seat_world_pos.x, global_position.y, seat_world_pos.z)
	velocity = Vector3.ZERO
	var to_table := table_look_target - global_position
	to_table.y = 0.0
	if to_table.length() > 0.05:
		look_at(global_position + to_table.normalized(), Vector3.UP)
		_yaw = rotation.y
	contextual_reason = "Sitting at Food Court Table — Eating Chongqing Hot Pot (0%)"
	camera_mode_changed.emit(true, contextual_reason)
	GameState.status_message.emit(
		"Sitting at Food Court Table — Eating Chongqing Hot Pot (%.0fs minimum seated meal — watch the bar fill up!)." % eating_duration,
		Color(1.0, 0.82, 0.35)
	)

func get_eating_progress_ratio() -> float:
	if not is_eating_meal or eating_duration <= 0.0:
		return 0.0
	return clampf(eating_timer / eating_duration, 0.0, 1.0)

func exit_contextual_third_person() -> void:
	if is_floating_essence or is_eating_meal:
		return
	if is_instance_valid(active_hiding_spot):
		var spot := active_hiding_spot
		active_hiding_spot = null
		if spot.has_method("exit_hiding"):
			spot.call("exit_hiding", self, true)
	contextual_seat_active = false
	is_third_person = false
	is_hidden_without_witness = false
	contextual_reason = "First-Person Investigator View"
	camera_mode_changed.emit(false, contextual_reason)

## Pick up a Death Inventory Crate into the active Bare-Hand [1]-[4] slot (Two-Handed / Bulky — switching away from the slot drops it!)
func pickup_death_crate_in_hands(crate: PlaceableEvidenceActors.DeathInventoryCrate) -> void:
	if is_floating_essence or not is_instance_valid(crate):
		return
	if not require_bare_hands_for_action("grabbing the two-handed Death Inventory Crate"):
		return

	var stored: Array[Dictionary] = []
	for item in crate.stored_items:
		stored.append((item as Dictionary).duplicate(true))

	hotbar_slots[active_slot] = {
		"id": "death_crate",
		"name": "Death Inventory Crate (%d Sealed Items)" % stored.size(),
		"short_label": "DEATH CRATE",
		"icon_symbol": "[CRATE]",
		"accent_color": Color(1.0, 0.76, 0.28),
		"model_path": "",
		"can_store_in_hotbar": false,
		"two_handed_slow": false,
		"indicator_slot": -1,
		"crate_items": stored,
		"killer_name": crate.killer_name,
	}
	crate.remove_from_group("death_inventory_crates")
	crate.queue_free()
	_refresh_equipped_visuals()
	GameState.status_message.emit(
		"CARRYING DEATH INVENTORY CRATE IN SLOT [%d] (%d Items Sealed — Unusable Until Opened)! Press [LMB]/[RMB] to Open & Spill Items to Floor, or switch slots/[G] to Drop Crate." % [active_slot + 1, stored.size()],
		Color(1.0, 0.72, 0.28)
	)

## Open the Death Inventory Crate currently held in the active [1]-[4] slot -> spills all stored items onto the floor!
func open_carried_death_crate() -> void:
	var cur := get_current_active_item()
	if cur.get("id", "") != "death_crate":
		return
	var stored: Array = cur.get("crate_items", [])
	hotbar_slots[active_slot] = {}
	_refresh_equipped_visuals()
	PlaceableEvidenceActors.DeathInventoryCrate.spill_items_onto_floor(get_parent(), global_position, stored)

## Pick up an individual item off the floor into a 1-4 hotbar slot (strictly 4 slots — no 5th slot!).
## Bulky / Two-Handed items (`can_store_in_hotbar == false`) require the active slot to be Bare Hands (`is_bare_handed()`),
## and automatically drop onto the floor if the player switches away from that slot!
func pickup_world_item(drop_node: PlaceableEvidenceActors.WorldDroppedItem) -> void:
	if is_floating_essence or not is_instance_valid(drop_node):
		return
	if is_pushing_cart():
		GameState.status_message.emit(
			"Hands are gripping the Cart! Press [LMB] to release/park the Cart before picking up items.",
			Color(1.0, 0.72, 0.35)
		)
		return
	var data: Dictionary = drop_node.item_data.duplicate(true)
	var can_hotbar: bool = bool(data.get("can_store_in_hotbar", true))

	if not can_hotbar:
		if not is_bare_handed():
			GameState.status_message.emit(
				"Bare Hands required to grab two-handed %s! Switch to an Empty (Bare-Hand) Hotbar Slot [1-4] (or press [G] to drop your held item) first." % data.get("name", "Item"),
				Color(1.0, 0.72, 0.35)
			)
			return
		hotbar_slots[active_slot] = data
		drop_node.remove_from_group("world_dropped_items")
		drop_node.queue_free()
		_refresh_equipped_visuals()
		GameState.status_message.emit(
			"Carrying two-handed %s in Slot [%d] (Cannot be pocketed — switching away from Slot [%d] or pressing [G] drops it to the floor)!" % [
				data.get("name", "Item"), active_slot + 1, active_slot + 1
			],
			Color(1.0, 0.78, 0.32)
		)
		return

	# Regular pocketable tool: prefer active_slot if empty; otherwise first empty hotbar slot 0..3
	var target_slot := active_slot if hotbar_slots[active_slot].is_empty() else _find_first_empty_hotbar_slot()
	if target_slot == -1:
		GameState.status_message.emit(
			"All 4 Hotbar Slots [1-4] are full! Press [G] to drop an item or stow tools on the 8-Slot Equipment Push Cart first.",
			Color(1.0, 0.72, 0.35)
		)
		return

	hotbar_slots[target_slot] = data
	drop_node.remove_from_group("world_dropped_items")
	drop_node.queue_free()
	if is_bare_handed() or target_slot == active_slot:
		active_slot = target_slot
	_refresh_equipped_visuals()
	GameState.status_message.emit("Picked up %s into Hotbar Slot [%d]!" % [data.get("name", "Item"), target_slot + 1], Color(0.45, 1.0, 0.72))

func pickup_item_by_id_into_inventory_or_hands(item_id: String) -> void:
	var data := make_item_data(item_id)
	receive_item_from_cart(data)

func receive_item_from_cart(data: Dictionary) -> bool:
	if data.is_empty():
		return false
	var can_hotbar: bool = bool(data.get("can_store_in_hotbar", true))
	var target_slot := active_slot if hotbar_slots[active_slot].is_empty() else _find_first_empty_hotbar_slot()
	if target_slot != -1:
		if not can_hotbar and target_slot != active_slot:
			# Bulky items must be held in the active slot; if the current active slot holds another bulky item, drop it first.
			if not hotbar_slots[active_slot].is_empty() and not bool(hotbar_slots[active_slot].get("can_store_in_hotbar", true)):
				_drop_active_hotbar_slot_to_floor()
				target_slot = active_slot
			else:
				active_slot = target_slot
		hotbar_slots[target_slot] = data.duplicate(true)
		_refresh_equipped_visuals()
		return true

	# All 4 hotbar slots [1-4] are occupied -> drop the active slot item to the floor to make room in active_slot (never use a 5th slot!)
	_drop_active_hotbar_slot_to_floor()
	hotbar_slots[active_slot] = data.duplicate(true)
	_refresh_equipped_visuals()
	return true

func _try_place_held_item_on_push_cart() -> bool:
	var cur_item := get_current_active_item()
	if cur_item.is_empty() or str(cur_item.get("id", "")) == "death_crate":
		return false
	var best_pc: MallCartSystem = null
	var best_d := 2.95
	for node in get_tree().get_nodes_in_group("push_carts"):
		var pc := node as MallCartSystem
		if pc and pc.can_accept_item_from_player(self):
			var d := global_position.distance_to(pc.global_position)
			if d < best_d:
				best_d = d
				best_pc = pc
	if best_pc == null:
		return false

	var item_copy := cur_item.duplicate(true)
	item_copy["spirit_freq"] = spirit_box_channels[spirit_box_channel_idx]
	item_copy["uv_narrow"] = uv_narrow_beam
	if item_copy.has("ir_night_vision_on"):
		item_copy["ir_night_vision_on"] = bool(cur_item.get("ir_night_vision_on", true))
	var placed_slot := best_pc.place_item_on_cart(item_copy)
	if placed_slot == -1:
		return false

	if active_slot >= 0 and active_slot < 4:
		hotbar_slots[active_slot] = {}

	_refresh_equipped_visuals()
	if placed_slot == 200:
		GameState.status_message.emit(
			"Mounted Portable CCTV Monitor onto the Push Cart's Front Display Mount! ([E] in Bare Hands to pick it back up, [LMB] Power, [RMB] Cycle Cameras)",
			Color(0.35, 1.0, 0.78)
		)
	elif placed_slot >= 100:
		GameState.status_message.emit(
			"Hung %s onto Equipment Push Cart Exterior Hook #%d! (Look at hook + [E]/[F] in Bare Hands to take back)." % [
				item_copy.get("name", "Camera Rig"), (placed_slot - 100) + 1
			],
			Color(0.35, 1.0, 0.78)
		)
	else:
		GameState.status_message.emit(
			"Placed %s into Highlighted Push Cart Slot #%d/8 (%d/8 stored | Look at item + [E]/[F] in Bare Hands to take back)." % [
				item_copy.get("name", "Tool"), placed_slot + 1, best_pc.get_stored_item_count()
			],
			Color(0.35, 1.0, 0.78)
		)
	return true

## Computes the exact world position on the floor, table, counter, or shelf where the player is looking!
func get_exact_look_drop_position(default_dist: float = 1.35, height_offset: float = 0.0) -> Vector3:
	var eye_pos := main_camera.global_position if main_camera else (global_position + Vector3(0.0, 1.55, 0.0))
	var look_dir := (-main_camera.global_transform.basis.z.normalized()) if main_camera else (-global_transform.basis.z.normalized())
	var horiz_fwd := -global_transform.basis.z
	horiz_fwd.y = 0.0
	if horiz_fwd.length_squared() < 0.001:
		horiz_fwd = Vector3(0.0, 0.0, -1.0)
	else:
		horiz_fwd = horiz_fwd.normalized()

	var space_state := get_world_3d().direct_space_state if get_world_3d() else null
	if space_state != null:
		var excl: Array[RID] = [get_rid()]
		var max_ray_dist := 2.65
		var ray_q := PhysicsRayQueryParameters3D.create(eye_pos, eye_pos + look_dir * max_ray_dist)
		ray_q.exclude = excl
		var hit := space_state.intersect_ray(ray_q)
		if not hit.is_empty():
			var hit_pos: Vector3 = hit["position"]
			var hit_norm: Vector3 = hit["normal"]
			if hit_norm.y >= 0.45 and absf(hit_pos.y - global_position.y) <= 1.85:
				# Looked directly at a floor, table, bench, or counter top!
				return hit_pos + Vector3(0.0, height_offset, 0.0)
			# Hit a wall or vertical prop -> pull back 0.22m from the wall and drop straight down to the surface below!
			var pullback := hit_pos + Vector3(hit_norm.x, 0.0, hit_norm.z).normalized() * 0.22
			var down_q := PhysicsRayQueryParameters3D.create(pullback + Vector3(0.0, 0.6, 0.0), pullback + Vector3(0.0, -3.0, 0.0))
			down_q.exclude = excl
			var down_hit := space_state.intersect_ray(down_q)
			if not down_hit.is_empty():
				return (down_hit["position"] as Vector3) + Vector3(0.0, height_offset, 0.0)
			return Vector3(pullback.x, global_position.y + height_offset, pullback.z)

		# No direct hit within 2.65m (e.g. looking horizontally) -> project `default_dist` along look ray & raycast down to floor/table!
		var aim_pt := eye_pos + look_dir * default_dist
		var horiz_vec := Vector2(aim_pt.x - global_position.x, aim_pt.z - global_position.z)
		var h_len := clampf(horiz_vec.length(), 0.55, 2.25)
		var h_dir := (horiz_vec / maxf(horiz_vec.length(), 0.001)) if horiz_vec.length() > 0.01 else Vector2(horiz_fwd.x, horiz_fwd.z)
		var probe_top := Vector3(global_position.x + h_dir.x * h_len, clampf(aim_pt.y + 0.5, global_position.y + 0.2, global_position.y + 1.8), global_position.z + h_dir.y * h_len)
		var probe_bot := Vector3(probe_top.x, global_position.y - 2.5, probe_top.z)
		var down_q2 := PhysicsRayQueryParameters3D.create(probe_top, probe_bot)
		down_q2.exclude = excl
		var down_hit2 := space_state.intersect_ray(down_q2)
		if not down_hit2.is_empty():
			return (down_hit2["position"] as Vector3) + Vector3(0.0, height_offset, 0.0)

	return global_position + horiz_fwd * default_dist + Vector3(0.0, height_offset, 0.0)

func _drop_hand_item_to_floor(_reason: String) -> void:
	_drop_active_hotbar_slot_to_floor()

func _drop_active_hotbar_slot_to_floor() -> void:
	if active_slot < 0 or active_slot >= 4 or hotbar_slots[active_slot].is_empty():
		GameState.status_message.emit("Hotbar Slot [%d] (Bare Hands) is already empty." % (active_slot + 1), Color(0.75, 0.8, 0.85))
		return
	var item_data := hotbar_slots[active_slot]
	var drop_pos := get_exact_look_drop_position(1.30, 0.0)
	if str(item_data.get("id", "")) == "death_crate":
		var crate := PlaceableEvidenceActors.DeathInventoryCrate.new()
		for it in item_data.get("crate_items", []):
			crate.stored_items.append((it as Dictionary).duplicate(true))
		crate.killer_name = str(item_data.get("killer_name", "Store Ghost"))
		crate.position = drop_pos
		get_parent().add_child(crate)
		hotbar_slots[active_slot] = {}
		_refresh_equipped_visuals()
		GameState.status_message.emit("Dropped %s at looked-at spot (Slot [%d] is now Bare Hands)." % [item_data.get("name", "Death Crate"), active_slot + 1], Color(1.0, 0.72, 0.35))
		return
	elif str(item_data.get("id", "")) == "filled_ectoplasm_canister":
		var f_trap := PlaceableEvidenceActors.EctoplasmCanisterTrap.new()
		f_trap.position = drop_pos
		get_parent().add_child(f_trap)
		f_trap._mark_filled_with_ghost(
			str(item_data.get("captured_entity", "Captured Ghost")),
			int(item_data.get("bounty_value", 180)),
			str(item_data.get("captured_store_id", "")),
			bool(item_data.get("is_creature_ghost", false)),
			str(item_data.get("creature_species", ""))
		)
		hotbar_slots[active_slot] = {}
		_refresh_equipped_visuals()
		GameState.status_message.emit("Set %s down where you are looking (Look at it + [F] to pick up!)." % item_data.get("name", "Filled Canister"), Color(1.0, 0.86, 0.32))
		return

	item_data["spirit_freq"] = spirit_box_channels[spirit_box_channel_idx]
	item_data["uv_narrow"] = uv_narrow_beam
	var drop := PlaceableEvidenceActors.WorldDroppedItem.new()
	drop.item_data = item_data.duplicate(true)
	drop.position = drop_pos
	drop.rotation.y = rotation.y
	get_parent().add_child(drop)
	var was_on := bool(item_data.get("powered_on", false)) and bool(item_data.get("can_power_toggle", false))
	hotbar_slots[active_slot] = {}
	_refresh_equipped_visuals()
	GameState.status_message.emit(
		"Dropped %s where you are looking (Slot [%d] is now Bare Hands | %s)." % [
			item_data.get("name", "Tool"),
			active_slot + 1,
			"LEFT ON — Still functioning & making sound on the ground!" if was_on else "Switched OFF"
		],
		Color(0.45, 1.0, 0.72) if was_on else Color(0.85, 0.9, 1.0)
	)

## Lethal Catch -> Pack all Player Inventory into a Death Inventory Crate + Locked 3rd-Person Ectoplasm Form
func on_caught_by_store_ghost(killer_name: String) -> void:
	if is_floating_essence:
		return
	if pink_salt_ward_timer > 0.0:
		pink_salt_ward_timer = 0.0
		GameState.status_message.emit("HIMALAYAN PINK SALT WARD SHATTERED — Saved you from %s's lethal catch!" % killer_name, Color(1.0, 0.65, 0.88))
		return

	GameState.total_death_tally += 1
	last_death_position = global_position
	contextual_seat_active = false
	uv_spotlight.visible = false
	is_firing_proton = false

	# Pack all 4 hotbar items into the Death Inventory Crate!
	var crate_items: Array[Dictionary] = []
	for i in range(4):
		if not hotbar_slots[i].is_empty():
			if hotbar_slots[i].get("id", "") == "death_crate":
				for sub in hotbar_slots[i].get("crate_items", []):
					crate_items.append((sub as Dictionary).duplicate(true))
			else:
				crate_items.append(hotbar_slots[i].duplicate(true))
			hotbar_slots[i] = {}
	hand_slot_item = {}

	_refresh_equipped_visuals()
	player_died_with_inventory.emit(last_death_position, killer_name, crate_items)

	if GameState.sauna_soul_anchor_lit:
		GameState.sauna_soul_anchor_lit = false
		global_position = Vector3(-48.0, 0.35, 0.0)
		health = 100.0
		GameState.status_message.emit(
			"SOUL-ANCHOR RESURRECTION at Himalayan Sauna Biome! Your %d items are sealed inside a Death Inventory Crate at your death site — carry it in Hands [F] & open it [LMB/E]! (Deaths: %d)" % [crate_items.size(), GameState.total_death_tally],
			Color(1.0, 0.55, 0.78)
		)
	else:
		is_floating_essence = true
		is_third_person = true
		contextual_reason = "DEAD — LOCKED 3RD-PERSON ECTOPLASM FORM (Revive at West Himalayan Sauna Biome [F/9]!)"
		camera_mode_changed.emit(true, contextual_reason)
		GameState.status_message.emit(
			"YOU DIED (Killed by %s)! Inventory sealed in a Death Crate. Camera locked to 3rd-Person Ectoplasm Form — float to West Himalayan Sauna Biome & press [F/9] to revive! (Deaths: %d)" % [killer_name, GameState.total_death_tally],
			Color(1.0, 0.3, 0.35)
		)

func revive_from_sauna_ritual() -> void:
	if not is_floating_essence:
		return
	is_floating_essence = false
	is_third_person = false
	health = 100.0
	stamina = 100.0
	contextual_reason = "First-Person Investigator View (Find & Open Your Death Inventory Crate!)"
	camera_mode_changed.emit(false, contextual_reason)
	_refresh_equipped_visuals()
	GameState.status_message.emit(
		"SAUNA VOICE RITUAL COMPLETE — Resurrected in 1st-Person View! Return to your Death Inventory Crate [F] to carry it in Hands, then open it [LMB/E] to drop your items!",
		Color(0.4, 1.0, 0.75)
	)

func _on_voice_command_for_revival(phrase: String, _speaker_pos: Vector3, _freq: float) -> void:
	if is_floating_essence and ((global_position.x <= -32.0 and absf(global_position.z) <= 38.0) or global_position.distance_to(Vector3(-48.0, 0.0, 0.0)) < 12.0 or global_position.distance_to(Vector3(-11.0, 0.0, 11.0)) < 7.0):
		if "shift is over" in phrase.to_lower() or "where are you" in phrase.to_lower():
			revive_from_sauna_ritual()

func _update_vitality_and_buffs(delta: float) -> void:
	if pink_salt_ward_timer > 0.0:
		pink_salt_ward_timer = maxf(0.0, pink_salt_ward_timer - delta)
	if helium_timer > 0.0:
		helium_timer = maxf(0.0, helium_timer - delta)
	if food_buff_timer > 0.0:
		food_buff_timer = maxf(0.0, food_buff_timer - delta)
		if food_buff_timer <= 0.0:
			food_buff_name = "None"

	if is_eating_meal:
		eating_timer = minf(eating_duration, eating_timer + delta)
		health = minf(100.0, health + 10.0 * delta)
		stamina = minf(100.0, stamina + 16.0 * delta)
		var pct := int(round(get_eating_progress_ratio() * 100.0))
		contextual_reason = "Sitting at Food Court Table — Eating Meal (%d%% | %.1fs / %.1fs)" % [pct, eating_timer, eating_duration]
		if eating_timer >= eating_duration:
			is_eating_meal = false
			var parent_node := get_parent()
			var camp_exp: Object = parent_node.get("campaign_expansion") if parent_node != null else null
			if camp_exp != null and camp_exp.has_method("apply_selected_meal_buff"):
				camp_exp.call("apply_selected_meal_buff", self)
			else:
				food_buff_timer = 90.0
				food_buff_name = "Chongqing Hot Pot (+25% Speed)"
				GameState.status_message.emit(
					"Finished Eating Chongqing Hot Pot! (+HP/Stamina Filled, +45% Light Cart Battery, 90s Speed Surge — Press WASD to Stand Up!)",
					Color(0.45, 1.0, 0.72)
				)
			contextual_reason = "Finished Eating at Food Court Table (Press WASD or [B] to Stand Up)"
			meal_finished.emit()
	elif contextual_seat_active:
		if "Rest Bench" in contextual_reason:
			stamina = minf(100.0, stamina + 24.0 * delta)
			health = minf(100.0, health + 8.0 * delta)
		elif "Pink Salt" in contextual_reason or "Spa" in contextual_reason:
			health = minf(100.0, health + 18.0 * delta)
			stamina = minf(100.0, stamina + 30.0 * delta)
			pink_salt_ward_timer = 60.0

	vitality_updated.emit(health, stamina, pink_salt_ward_timer, food_buff_name)

func _handle_tool_and_hotbar_inputs(delta: float) -> void:
	if Input.is_action_just_pressed("toggle_flashlight"):
		belt_flashlight.visible = not belt_flashlight.visible
		play_flashlight_click(belt_flashlight.visible)
		GameState.status_message.emit("Belt Flashlight [T]: %s" % ("ON" if belt_flashlight.visible else "OFF"), Color(0.95, 0.95, 0.7))

	if Input.is_action_just_pressed("crouch") and not Input.is_key_pressed(KEY_CTRL):
		_crouch_toggle = not _crouch_toggle
		var now_crouching := _crouch_toggle or Input.is_key_pressed(KEY_CTRL)
		GameState.status_message.emit(
			"Crouch / Squat [C/Ctrl]: %s" % ("CROUCHING (Eye-Level with Cart CCTV Display & Low Tables)" if now_crouching else "STANDING"),
			Color(0.65, 0.95, 1.0)
		)
	is_crouching = (_crouch_toggle or Input.is_key_pressed(KEY_CTRL)) and not is_floating_essence and not contextual_seat_active

	if Input.is_action_just_pressed("camera_perspective"):
		if is_floating_essence:
			GameState.status_message.emit("Locked in 3rd-Person Ectoplasm Form while DEAD! Float to the South Sauna Shrine (-11, 0, 11) and press [F] or [J] to resurrect.", Color(0.35, 1.0, 0.95))
		elif is_eating_meal:
			GameState.status_message.emit("Still eating at the Food Court table (%.1fs remaining)!" % maxf(0.0, eating_duration - eating_timer), Color(1.0, 0.85, 0.35))
		else:
			contextual_seat_active = false
			is_third_person = not is_third_person
			contextual_reason = "3rd-Person Overview [V/F5]" if is_third_person else "First-Person Investigator View"
			camera_mode_changed.emit(is_third_person, contextual_reason)

	if is_floating_essence:
		is_firing_proton = false
		if spirit_static_player and spirit_static_player.playing:
			spirit_static_player.stop()
		return

	# [B] Walkie-Talkie / Voice Press-to-Talk (Dedicated 3rd Button for Walkie-Talkie & Proximity Voice)
	if Input.is_action_just_pressed("push_to_talk") and not voice_menu_open:
		play_flashlight_click(true)
		var wt_ch: String = walkie_channels[clampi(walkie_channel_idx, 0, walkie_channels.size() - 1)]
		if is_carrying_powered_on_item_id("walkie_talkie"):
			AcousticVoipManager.emit_spoken_phrase("Where are you?")
			GameState.status_message.emit(
				"WALKIE-TALKIE PRESS-TO-TALK [B] (%s): Transmitting live across the mall! (Radio static can attract hunting ghosts!)" % wt_ch,
				Color(0.45, 0.98, 0.72)
			)
		elif is_carrying_item_id("walkie_talkie"):
			GameState.status_message.emit(
				"Walkie-Talkie is currently switched OFF! Select it and press [LMB] to turn it ON before pressing [B] to transmit.",
				Color(1.0, 0.78, 0.35)
			)
		else:
			AcousticVoipManager.emit_spoken_phrase("Where are you?")
			GameState.status_message.emit(
				"Voice Press-to-Talk [B]: Spoke aloud into local room acoustics (Carry a powered-on Walkie-Talkie for full-mall radio transmission!).",
				Color(0.55, 0.92, 1.0)
			)

	# [G] Place on Equipment Push Cart (if standing near Push Cart with placement outline active),
	#     OR Deploy Held Ectoplasm Canister / Video Camera / Audio Recorder / Laser Grid / EAS Ward / Decoy on Floor, OR Drop Item on Floor
	if Input.is_action_just_pressed("drop_item"):
		if _try_place_held_item_on_push_cart():
			return
		var drop_id := str(get_current_active_item().get("id", ""))
		if drop_id == "ectoplasm_canister":
			_deploy_held_ectoplasm_canister()
			return
		elif drop_id == "video_camera" or drop_id == "assembled_video_rig":
			_deploy_held_video_camera()
			return
		elif drop_id == "audio_recorder":
			_deploy_held_audio_recorder()
			return
		elif drop_id == "laser_grid_dome":
			_deploy_held_laser_grid_dome()
			return
		elif drop_id == "eas_pedestal_ward":
			_deploy_held_eas_pedestal_ward()
			return
		elif drop_id == "talkboy_decoy":
			_deploy_held_talkboy_decoy()
			return
		_drop_active_hotbar_slot_to_floor()
		return

	if voice_menu_open:
		return

	# Strict 4-Slot Hotbar selection [1]–[4] (Empty slot = Bare Hands!)
	if Input.is_action_just_pressed("hotbar_1"):
		_select_hotbar_slot(0)
	elif Input.is_action_just_pressed("hotbar_2"):
		_select_hotbar_slot(1)
	elif Input.is_action_just_pressed("hotbar_3"):
		_select_hotbar_slot(2)
	elif Input.is_action_just_pressed("hotbar_4"):
		_select_hotbar_slot(3)

	var cur_item := get_current_active_item()
	var cur_id: String = cur_item.get("id", "")

	# If holding the Death Inventory Crate in the active slot: stored items are NOT usable until opened!
	# Pressing Primary Use [LMB] or Secondary [RMB] opens the crate and spills all items onto the floor!
	if cur_id == "death_crate":
		if (Input.is_action_just_pressed("tool_secondary") or Input.is_action_just_pressed("primary_use")) and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
			open_carried_death_crate()
		return

	# [RMB] ("tool_secondary"): Secondary / Alt Function of Equipped Item OR Toggle Night-Vision on an Actual Placed Video Camera
	# OR Open Cart Display Menu / Cycle Photos & Cameras when aiming directly at a Mounted Cart Display!
	if Input.is_action_just_pressed("tool_secondary") and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		var look_origin := main_camera.global_position if main_camera else (global_position + Vector3(0.0, 1.4, 0.0))
		var look_fwd := (-main_camera.global_transform.basis.z.normalized()) if main_camera else (-global_transform.basis.z.normalized())
		for cam_node in get_tree().get_nodes_in_group("placed_video_cameras"):
			var pcam := cam_node as VideoAndAudioSurveillance.PlacedVideoCameraActor
			if pcam and global_position.distance_to(pcam.global_position) < 3.0:
				var cam_head_pos := pcam.global_position + Vector3(0.0, 1.35 if pcam.is_on_tripod_stand else 0.20, 0.0)
				var to_cam := (cam_head_pos - look_origin).normalized()
				if look_fwd.dot(to_cam) > 0.55:
					pcam.toggle_night_vision()
					play_flashlight_click(pcam.ir_night_vision_on)
					return
		# If aiming directly at a mounted Cart Display, [RMB] opens the Cart Display & Still Photo Gallery Menu (and cycles photos/cameras)!
		if cur_id != "cctv_monitor":
			for mon_node in get_tree().get_nodes_in_group("cart_computer_monitors"):
				var mon := mon_node as VideoAndAudioSurveillance.CartComputerMonitor
				if mon and mon.is_mounted_on_cart and global_position.distance_to(mon.global_position) < 2.8:
					var to_mon := (mon.global_position - look_origin).normalized()
					if look_fwd.dot(to_mon) > 0.72:
						if get_parent() != null and get_parent().has_method("open_cart_display_menu"):
							get_parent().call("open_cart_display_menu", mon)
						else:
							mon.cycle_camera_or_pan()
						play_flashlight_click(true)
						return
		_use_secondary_mode_toggle(cur_id)

	if cur_id == "proton_gun" and Input.is_action_pressed("primary_use") and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		if proton_heat < 99.0:
			is_firing_proton = true
			proton_heat = minf(100.0, proton_heat + 16.0 * delta)
			_pitch = clampf(_pitch + randf_range(-0.002, 0.0025), deg_to_rad(-82.0), deg_to_rad(82.0))
			head_pivot.rotation.x = _pitch
			_tick_proton_beam_targets(delta)
		else:
			is_firing_proton = false
			_tracked_ghost_world_pos = Vector3.ZERO
	else:
		is_firing_proton = false
		_tracked_ghost_world_pos = Vector3.ZERO
		proton_heat = maxf(0.0, proton_heat - 28.0 * delta)

	# Release any grabbed physics door if LMB is no longer held, player switched out of Empty Hands, or walked out of reach
	if is_instance_valid(grabbed_physics_door):
		if not Input.is_action_pressed("primary_use") or not is_bare_handed() or global_position.distance_to(grabbed_physics_door.global_position) > 3.35:
			if grabbed_physics_door.has_method("end_grab"):
				grabbed_physics_door.call("end_grab")
			grabbed_physics_door = null

	if cur_id != "proton_gun" and Input.is_action_just_pressed("primary_use") and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		# 1. In Empty Hands (`cur_id.is_empty()`), holding [LMB] on a Changing Room / Closet Physics Door grabs it so mouse drag swings it!
		if cur_id.is_empty():
			var looked_door := get_looked_at_physics_door(2.95, 0.48)
			if looked_door != null:
				grabbed_physics_door = looked_door
				if grabbed_physics_door.has_method("begin_grab"):
					grabbed_physics_door.call("begin_grab", self)
				return
		# 2. [LMB] Moves / Releases the Cart whenever looking at a Cart (requires Bare Hands to start pushing!) or when already pushing a Cart!
		var looked_cart := get_looked_at_cart(3.15, 0.52)
		if is_pushing_cart():
			for node in get_tree().get_nodes_in_group("mall_carts"):
				var c := node as MallCartSystem
				if c and c.is_attached_to_player and c.attached_player == self:
					c.detach_from_player(false)
					return
		elif looked_cart != null:
			looked_cart.toggle_attach(self)
			return
		_use_primary_tool_action(cur_id)

## Cycles through the 4 hotbar slots [1]-[4] via Mouse Wheel Up (-1) or Mouse Wheel Down (+1).
func cycle_hotbar_slot(step: int) -> void:
	if is_pushing_cart():
		GameState.status_message.emit(
			"Hands are gripping the Cart! Press [LMB] to release/park the Cart before cycling hotbar slots [1-4].",
			Color(1.0, 0.72, 0.35)
		)
		return
	var next_slot := (active_slot + step) % 4
	if next_slot < 0:
		next_slot += 4
	_select_hotbar_slot(next_slot)

## Switching to a [1]-[4] hotbar slot:
## - Blocked while actively pushing a Cart (`is_pushing_cart()`).
## - If the currently active slot holds a Two-Handed / Bulky item (`can_store_in_hotbar == false`, e.g. Death Crate, Heavy Hydraulic, Escalator Fuse, CCTV Monitor, Assembled Video Rig),
##   switching away from that slot automatically drops the bulky item onto the floor!
func _select_hotbar_slot(slot: int) -> void:
	if is_pushing_cart():
		GameState.status_message.emit(
			"Hands are gripping the Cart! Press [LMB] to release/park the Cart before switching hotbar slots [1-4].",
			Color(1.0, 0.72, 0.35)
		)
		return
	var clamped := clampi(slot, 0, 3)
	if clamped != active_slot and active_slot >= 0 and active_slot < 4 and not hotbar_slots[active_slot].is_empty():
		var cur_held := hotbar_slots[active_slot]
		if not bool(cur_held.get("can_store_in_hotbar", true)):
			var dropped_name := str(cur_held.get("name", "Bulky Item"))
			_drop_active_hotbar_slot_to_floor()
			GameState.status_message.emit(
				"Dropped two-handed %s onto the floor (Bulky items cannot be pocketed when switching to Slot [%d])." % [dropped_name, clamped + 1],
				Color(1.0, 0.76, 0.32)
			)

	active_slot = clamped
	_refresh_equipped_visuals()

func get_slot_subtext(item_data: Dictionary) -> String:
	if item_data.is_empty():
		return "EMPTY HAND"
	var item_id: String = str(item_data.get("id", ""))
	var is_on: bool = bool(item_data.get("powered_on", true))
	match item_id:
		"emf_reader":
			return ("ON (LVL %d)" % _current_emf_reading) if is_on else "OFF (SILENT)"
		"thermal_scanner":
			if not is_on:
				return "OFF (SILENT)"
			return "ON (IR °F)" if use_fahrenheit else "ON (IR °C)"
		"spirit_box":
			return ("ON %s" % get_spirit_box_freq_label(true)) if is_on else "OFF [LMB:ON]"
		"uv_blacklight":
			if not is_on:
				return "OFF"
			return "ON 22° UV" if uv_narrow_beam else "ON 40° UV"
		"photo_camera":
			return "%d/10 EXP" % photo_exposures_left
		"light_remote":
			return "60m IR"
		"proton_gun":
			var r_lvl: int = GameState.ray_gun_power_level if "ray_gun_power_level" in GameState else 1
			return "LVL %d (%.0f%%)" % [r_lvl, proton_heat]
		"ectoplasm_canister":
			var max_t: float = GameState.get_canister_max_deployed_time() if GameState.has_method("get_canister_max_deployed_time") else 18.0
			var chg: float = float(item_data.get("deployed_seconds_left", max_t))
			return "%.0fs | R:%.1fm" % [chg, canister_radius_presets[clampi(canister_radius_idx, 0, canister_radius_presets.size() - 1)]]
		"filled_ectoplasm_canister":
			if bool(item_data.get("is_creature_ghost", false)):
				return "TAME [E]"
			return "SELL ($%d)" % int(item_data.get("bounty_value", 180))
		"ecto_treat", "mall_snack", "spirit_trinket":
			return "FEED/TAME [E]"
		"video_camera", "assembled_video_rig":
			if not is_on:
				return "OFF [LMB:ON]"
			return "B&W NV [RMB]" if bool(item_data.get("ir_night_vision_on", true)) else "COLOR [RMB]"
		"cctv_monitor":
			if not is_on:
				return "OFF [LMB:ON]"
			if int(item_data.get("display_mode", 0)) == 1:
				var ph_cnt: int = GameState.captured_still_photos.size() if "captured_still_photos" in GameState else 0
				return "PHOTOS (%d)" % ph_cnt
			return "CAM %02d [RMB:NEXT]" % (int(item_data.get("active_cam_idx", 0)) + 1)
		"walkie_talkie":
			return ("ON CH-%d [B:PTT]" % (walkie_channel_idx + 1)) if is_on else "OFF (SILENT)"
		"death_crate":
			var items: Array = item_data.get("crate_items", [])
			return "%d SEALED" % items.size()
		"heavy_hydraulic":
			return "2-HANDED"
		"escalator_fuse":
			return "RELAY FUSE"
		"surrender_keep_relic":
			return "OFFER [E]"
		_:
			return "READY"

func get_carried_camera_night_vision() -> bool:
	var cur := get_current_active_item()
	var cid := str(cur.get("id", ""))
	if cid == "video_camera" or cid == "assembled_video_rig":
		return bool(cur.get("ir_night_vision_on", true))
	for s in hotbar_slots:
		if not s.is_empty() and str(s.get("id", "")) == "video_camera":
			return bool(s.get("ir_night_vision_on", true))
	return true

func _refresh_equipped_visuals() -> void:
	var cur_item := get_current_active_item()
	var ind_slot: int = cur_item.get("indicator_slot", -1)
	var model_path: String = cur_item.get("model_path", "")
	var cur_on: bool = is_item_powered_on(cur_item)
	uv_spotlight.visible = (ind_slot == 3 and cur_on and not is_floating_essence)
	if spirit_static_player:
		var should_play_static := (is_carrying_powered_on_item_id("spirit_box") and not is_floating_essence)
		if should_play_static and not spirit_static_player.playing:
			spirit_static_player.volume_db = -16.5
			spirit_static_player.play()
		elif not should_play_static and spirit_static_player.playing:
			spirit_static_player.stop()
	if ind_slot >= 0 and indicator_rig:
		indicator_rig.setup_for_slot(ind_slot, model_path)
	hotbar_changed.emit(active_slot, cur_item.get("name", "Empty Hands"), get_active_tool_mode_text())

func _tick_live_equipment_indicators(delta: float) -> void:
	# Track highest floor reached (Floor 1 = 0.0m, Floor 2 = 8.50m, Floor 3 = 17.00m) so Quartermaster Chen's Trader Shop unlocks higher-floor upgrades!
	if global_position.y >= 14.5:
		if GameState.current_floor < 3:
			GameState.notify_floor_reached(3)
		else:
			GameState.current_floor = 3
	elif global_position.y >= 6.5:
		if GameState.current_floor < 2:
			GameState.notify_floor_reached(2)
		else:
			GameState.current_floor = 2
	elif global_position.y < 3.5 and GameState.current_floor != 1:
		GameState.current_floor = 1

	# Recharge any carried empty Ectoplasm Canisters in inventory/Hands!
	_recharge_carried_canisters(delta)

	var cur_item := get_current_active_item()
	var cur_id_str: String = str(cur_item.get("id", ""))
	var ind_slot: int = cur_item.get("indicator_slot", -1)
	var cur_on: bool = is_item_powered_on(cur_item)

	# Reveal invisible GhostOrbs when looking through IR Video Camera (with Night-Vision ON), Assembled Rig, Portable CCTV Monitor, SLS Camera, Ecto-ViewMaster, or near a mounted Cart Monitor!
	var cam_nv_on := bool(cur_item.get("ir_night_vision_on", true))
	var ir_vision_active := (
		cur_on
		and (
			((cur_id_str == "video_camera" or cur_id_str == "assembled_video_rig") and cam_nv_on)
			or cur_id_str == "cctv_monitor"
			or cur_id_str == "sls_camera"
			or cur_id_str == "ecto_viewmaster"
		)
	)
	if not ir_vision_active:
		for mon_node in get_tree().get_nodes_in_group("cart_computer_monitors"):
			var mon := mon_node as VideoAndAudioSurveillance.CartComputerMonitor
			if mon and mon.is_mounted_on_cart and mon.is_monitor_powered_on and global_position.distance_to(mon.global_position) < 3.2:
				ir_vision_active = true
				break
	for orb_node in get_tree().get_nodes_in_group("ghost_orbs"):
		if orb_node and orb_node.has_method("set_ir_revealed"):
			orb_node.call("set_ir_revealed", ir_vision_active)
			if ir_vision_active and global_position.distance_to((orb_node as Node3D).global_position) <= 12.0:
				var orb_sid: String = str(orb_node.get("store_id"))
				if not orb_sid.is_empty():
					GameState.record_evidence(orb_sid, "Ghost Orbs / Shy Video Entity", 55)

	var g := _get_nearest_ghost()
	var emf_lvl: int = 1
	var temp_c: float = 20.5
	var spirit_tell: String = "STATIC SCANNING..."
	var cur_sb_freq := get_current_spirit_box_freq()
	if absf(cur_sb_freq - 317.0) < 1.0:
		spirit_tell = "SAFE HINT: 03 - 17 - AM"
	elif absf(cur_sb_freq - 660.0) < 1.0:
		spirit_tell = "EVP: 03:17 AM TIMECARD"
	elif absf(cur_sb_freq - 1080.0) < 1.0:
		spirit_tell = "HIDE OUT OF GHOST LoS"
	var weak_pct: float = 0.0
	var ghost_dist: float = 999.0

	if g and not g.is_resolved:
		ghost_dist = global_position.distance_to(g.global_position)
		weak_pct = g.weakened_percent
		if ghost_dist <= 16.0 and absf(cur_sb_freq - 317.0) >= 1.0:
			spirit_tell = g.get_disposition_tell_short()
		if ghost_dist <= 2.6:
			emf_lvl = 5
			temp_c = -6.8
			if ind_slot == 0 and cur_on:
				GameState.record_evidence(g.store_id, "EMF-5", 35)
			elif ind_slot == 1 and cur_on:
				GameState.record_evidence(g.store_id, "Freezing Temps", 35)
		elif ghost_dist <= 3.6 or g.current_phase == StoreGhost.GhostPhase.VISIBLE_HUNT:
			emf_lvl = 4
			temp_c = -3.8
			if ind_slot == 1 and cur_on:
				GameState.record_evidence(g.store_id, "Freezing Temps", 35)
		elif ghost_dist <= 6.5:
			emf_lvl = 3
			temp_c = 1.5
		elif ghost_dist <= 12.0:
			emf_lvl = 2
			temp_c = 5.5

	var ghost_hp_summary := _tracked_ghost_hp_text
	if ghost_hp_summary.is_empty() and g and not g.is_resolved and ghost_dist <= 12.0:
		ghost_hp_summary = "HP %.0f/%.0f [E: PULL]" % [g.ghost_hp, g.max_ghost_hp]

	# Also check nearby Hallway Gremlins so the Proton Ray Gun readout shows Gremlin HP & weakening % when beaming/near a Gremlin!
	for gr_node in get_tree().get_nodes_in_group("hallway_gremlins"):
		var grem := gr_node as PlaceableEvidenceActors.HallwayGremlin
		if grem and not grem.is_captured and not grem.is_vanished_in_walls:
			var d_gr := global_position.distance_to(grem.global_position)
			if d_gr < ghost_dist or grem.weakened_percent > weak_pct:
				weak_pct = grem.weakened_percent
				if _tracked_ghost_hp_text.is_empty() and d_gr <= 12.0:
					ghost_hp_summary = "GREMLIN HP %.0f/%.0f" % [grem.ghost_hp, grem.max_ghost_hp]

	_current_emf_reading = emf_lvl
	_current_temp_reading_c = temp_c

	# 1. EMF Reader Audio Beeping: plays if the player is carrying a powered-ON EMF Reader (in hand or hotbar)!
	#    Turning the EMF Reader OFF ([LMB]) immediately silences it so ghosts cannot track its beeps!
	if is_carrying_powered_on_item_id("emf_reader") and emf_beep_player and not is_floating_essence:
		var intervals := [1.30, 0.58, 0.30, 0.15, 0.075]
		var pitches := [0.88, 1.05, 1.25, 1.50, 1.80]
		var vols := [-13.0, -8.5, -5.0, -2.0, 0.5]
		var idx := clampi(emf_lvl - 1, 0, 4)
		var stow_offset := 0.0 if (ind_slot == 0 and cur_on) else -4.5
		_emf_beep_timer += delta
		if _emf_beep_timer >= intervals[idx]:
			_emf_beep_timer = 0.0
			emf_beep_player.pitch_scale = pitches[idx]
			emf_beep_player.volume_db = vols[idx] + stow_offset
			emf_beep_player.play()
	else:
		_emf_beep_timer = 0.0

	# 2. Thermal Scanner Freezing Chirp: chirps when a powered-ON Thermometer detects <0°C!
	if is_carrying_powered_on_item_id("thermal_scanner") and temp_c < 0.0 and tool_sfx_player and _sfx_thermal_beep and not is_floating_essence:
		_thermal_beep_timer += delta
		if _thermal_beep_timer >= 1.8:
			_thermal_beep_timer = 0.0
			tool_sfx_player.stream = _sfx_thermal_beep
			tool_sfx_player.pitch_scale = 1.15
			tool_sfx_player.play()
	else:
		_thermal_beep_timer = 0.0

	# 3. Spirit Box Radio Static Loop + Periodic Audible Hint Broadcasts (plays while Spirit Box is powered ON in hand or hotbar!)
	if spirit_static_player and not is_floating_essence:
		if is_carrying_powered_on_item_id("spirit_box"):
			if not spirit_static_player.playing:
				spirit_static_player.play()
			var stow_atten := 0.0 if (ind_slot == 2 and cur_on) else -5.0
			spirit_static_player.volume_db = lerpf(-13.0, -19.5, clampf(ghost_dist / 16.0, 0.0, 1.0)) + stow_atten
			spirit_static_player.pitch_scale = randf_range(0.96, 1.05) if ghost_dist < 8.0 else 1.0
			_radio_hint_broadcast_timer += delta
			if _radio_hint_broadcast_timer >= 6.5:
				_trigger_spirit_box_radio_broadcast(false)
		elif spirit_static_player.playing:
			spirit_static_player.stop()
			_radio_hint_broadcast_timer = 0.0

	if ind_slot < 0:
		return

	# 4. UV Blacklight Cone Detection
	if uv_spotlight.visible:
		var forward := -main_camera.global_transform.basis.z.normalized()
		var max_r := 9.5 if uv_narrow_beam else 6.2
		var max_ang := 22.0 if uv_narrow_beam else 40.0
		for p in get_tree().get_nodes_in_group("uv_evidence_prints"):
			var uv_p := p as PlaceableEvidenceActors.UVEvidencePrint
			if uv_p:
				var to_p := uv_p.global_position - main_camera.global_position
				if to_p.length() <= max_r and rad_to_deg(forward.angle_to(to_p.normalized())) <= max_ang:
					if uv_p.illuminate_by_uv():
						uv_prints_discovered += 1
		for gr in get_tree().get_nodes_in_group("hallway_gremlins"):
			var grem := gr as PlaceableEvidenceActors.HallwayGremlin
			if grem:
				var to_g := grem.global_position - main_camera.global_position
				if to_g.length() <= max_r and rad_to_deg(forward.angle_to(to_g.normalized())) <= max_ang:
					grem.stun_gremlin("UV Blacklight Beam")

	var photo_lock := "AIM AT GHOST / UV / LEDGER"
	if g and not g.is_resolved and ghost_dist <= 12.0:
		if g.current_phase == StoreGhost.GhostPhase.VISIBLE_WARNING or g.current_phase == StoreGhost.GhostPhase.VISIBLE_HUNT:
			photo_lock = "LOCK: 5-STAR GHOST [$100 + 4s STUN]"
		else:
			photo_lock = "LOCK: 4-STAR ECTOPLASM [$65]"

	var fix_info := "AIM AT FIXTURE / LIGHT CART"
	if ind_slot == 5:
		var aimed_fix := _find_aimed_light_fixture()
		if aimed_fix:
			fix_info = "[%s] Mode: %d" % [aimed_fix.store_id, int(aimed_fix.current_mode)]
	else:
		fix_info = ""

	# --------------------------------------------------------------------------
	# 5. Non-Ghost Presences & Uncanny Mannequin / NPC / Electrical Detection!
	#    - SLS Stick-Pose Camera (`ind_slot == 11`): updates 3D wireframe stick-figure
	#      skeletons on Mannequins, NPCs, Co-op Players & Ghosts on Visual Layer 2!
	#    - Thermal Scanner (`ind_slot == 1`): detects Human Body Heat (36.8°C),
	#      Uncanny Mannequin Residual Warmth (29.8°C-33.4°C?!), Sauna/Hot Pot Heat, & Zoltar!
	#    - EMF Reader (`ind_slot == 0`): detects Electrical Machinery & Mannequin Armatures (EMF 2-3)!
	#    - Spirit Box (`ind_slot == 2`): picks up Mannequin/Zoltar/Muzak FM bleed-through!
	#    - Photo Camera (`ind_slot == 4`): shows viewfinder locks on Mannequins, NPCs & Players!
	# --------------------------------------------------------------------------
	var cam_eye := main_camera.global_position if main_camera else (global_position + Vector3(0.0, 1.55, 0.0))
	var cam_fwd := (-main_camera.global_transform.basis.z.normalized()) if main_camera else (-global_transform.basis.z.normalized())

	if ind_slot == 11 and cur_on:
		VideoAndAudioSurveillance.update_world_sls_skeletons(get_tree(), delta, global_position, self)
		photo_lock = _get_sls_camera_viewfinder_status(cam_eye, cam_fwd, g, ghost_dist)
	else:
		var non_ghost := _scan_non_ghost_environment_presences(cam_eye, cam_fwd)
		if emf_lvl <= 1 and int(non_ghost.get("emf_lvl", 1)) > 1:
			emf_lvl = int(non_ghost["emf_lvl"])
			_current_emf_reading = emf_lvl
			if ind_slot == 0:
				fix_info = str(non_ghost.get("emf_label", "ELECTRICAL FIELD"))
		if ghost_dist > 12.0 and non_ghost.has("temp_c"):
			temp_c = float(non_ghost["temp_c"])
			_current_temp_reading_c = temp_c
			if ind_slot == 1:
				fix_info = str(non_ghost.get("temp_label", ""))
		if ghost_dist > 16.0 and not str(non_ghost.get("spirit_bleed", "")).is_empty():
			spirit_tell = str(non_ghost["spirit_bleed"])
		if ind_slot == 4 and photo_lock == "AIM AT GHOST / UV / LEDGER" and not str(non_ghost.get("photo_subject", "")).is_empty():
			photo_lock = str(non_ghost["photo_subject"])

	var max_can_t: float = GameState.get_canister_max_deployed_time() if GameState.has_method("get_canister_max_deployed_time") else 18.0
	var cur_can_charge: float = float(cur_item.get("deployed_seconds_left", max_can_t))
	var filled_lbl: String = ""
	if str(cur_item.get("id", "")) == "filled_ectoplasm_canister":
		filled_lbl = "FULL: $%d (%s)" % [int(cur_item.get("bounty_value", 180)), str(cur_item.get("captured_entity", "Ghost")).left(12)]
	var cctv_idx: int = int(cur_item.get("active_cam_idx", 0))
	var mon_mode: int = int(cur_item.get("display_mode", 0))
	var mon_p_idx: int = int(cur_item.get("active_photo_idx", 0))

	indicator_rig.update_indicators(
		ind_slot,
		emf_lvl,
		temp_c,
		use_fahrenheit,
		photo_exposures_left,
		photo_lock,
		spirit_box_channels[spirit_box_channel_idx],
		spirit_tell,
		uv_prints_discovered,
		uv_narrow_beam,
		fix_info,
		proton_heat,
		is_firing_proton,
		weak_pct,
		cur_on,
		_tracked_ghost_world_pos,
		ghost_hp_summary,
		canister_radius_presets[clampi(canister_radius_idx, 0, canister_radius_presets.size() - 1)],
		cur_can_charge,
		filled_lbl,
		cam_nv_on,
		cctv_idx,
		mon_mode,
		mon_p_idx
	)

func _recharge_carried_canisters(delta: float) -> void:
	var max_t: float = GameState.get_canister_max_deployed_time() if GameState.has_method("get_canister_max_deployed_time") else 18.0
	var rate: float = 6.0 * (1.5 if GameState.canister_upgrade_level >= 2 else 1.0)
	for i in range(4):
		if not hotbar_slots[i].is_empty() and str(hotbar_slots[i].get("id", "")) == "ectoplasm_canister":
			var cur_t: float = float(hotbar_slots[i].get("deployed_seconds_left", max_t))
			if cur_t < max_t:
				hotbar_slots[i]["deployed_seconds_left"] = minf(max_t, cur_t + rate * delta)

func get_carried_filled_canisters_count() -> int:
	var cnt := 0
	for i in range(4):
		if not hotbar_slots[i].is_empty() and str(hotbar_slots[i].get("id", "")) == "filled_ectoplasm_canister":
			cnt += 1
	return cnt

func get_carried_filled_canisters_total_value() -> int:
	var total := 0
	for i in range(4):
		if not hotbar_slots[i].is_empty() and str(hotbar_slots[i].get("id", "")) == "filled_ectoplasm_canister":
			total += int(hotbar_slots[i].get("bounty_value", 180))
	return total

## Sells all Filled Ectoplasm Canisters carried by the player to Trader Chen (Once Full Must Be Sold & Players Must Buy a New Canister!).
func sell_all_carried_filled_canisters() -> int:
	var sold_count := 0
	var total_earned := 0
	var names_sold: Array[String] = []
	for i in range(4):
		if not hotbar_slots[i].is_empty() and str(hotbar_slots[i].get("id", "")) == "filled_ectoplasm_canister":
			var b_val: int = int(hotbar_slots[i].get("bounty_value", 180))
			var ent_name: String = str(hotbar_slots[i].get("captured_entity", "Captured Ghost"))
			var s_id: String = str(hotbar_slots[i].get("captured_store_id", ""))
			if not s_id.is_empty():
				GameState.resolved_stores[s_id] = "Sold Filled Ectoplasm Canister to Trader Chen ($%d)" % b_val
			total_earned += b_val
			sold_count += 1
			names_sold.append(ent_name)
			hotbar_slots[i] = {}

	if sold_count > 0:
		_refresh_equipped_visuals()
		GameState.add_cash(total_earned, "Sold %d Filled Ectoplasm Canister(s) [%s] to Trader Chen" % [sold_count, ", ".join(names_sold)])
		GameState.status_message.emit(
			"SOLD %d FILLED ECTOPLASM CANISTER(S) TO TRADER CHEN FOR +$%d! (Buy a new Empty Ectoplasm Canister for $35 to catch another ghost!)" % [sold_count, total_earned],
			Color(0.35, 1.0, 0.72)
		)
	return sold_count

func _tick_proton_beam_targets(delta: float) -> void:
	_tracked_ghost_world_pos = Vector3.ZERO
	_tracked_ghost_hp_text = ""
	var forward := -main_camera.global_transform.basis.z.normalized()
	var ray_power: float = GameState.get_ray_gun_power_value() if GameState.has_method("get_ray_gun_power_value") else 1.0
	var ray_dps: float = GameState.get_ray_gun_dps() if GameState.has_method("get_ray_gun_dps") else 28.0
	var wrangle_dist: float = proton_wrangle_distances[clampi(proton_wrangle_idx, 0, proton_wrangle_distances.size() - 1)]
	var beam_target_pos := global_position + Vector3(forward.x, 0.0, forward.z).normalized() * wrangle_dist
	beam_target_pos.y = global_position.y

	var best_track_pos := Vector3.ZERO
	var best_track_dist := 999.0

	for node in get_tree().get_nodes_in_group("store_ghosts"):
		var g := node as StoreGhost
		if g and not g.is_resolved:
			var chest_pos := g.global_position + Vector3(0.0, 1.0, 0.0)
			var to_g := chest_pos - main_camera.global_position
			var d := to_g.length()
			if d <= 10.5 and rad_to_deg(forward.angle_to(to_g.normalized())) <= 32.0:
				g.apply_proton_beam(delta, beam_target_pos, ray_power, ray_dps)
				if d < best_track_dist:
					best_track_dist = d
					best_track_pos = chest_pos
					_tracked_ghost_hp_text = "HP %.0f/%.0f [SLOWED]" % [g.ghost_hp, g.max_ghost_hp]

	for gr in get_tree().get_nodes_in_group("hallway_gremlins"):
		var grem := gr as PlaceableEvidenceActors.HallwayGremlin
		if grem and not grem.is_captured and not grem.is_vanished_in_walls:
			var chest_pos := grem.global_position + Vector3(0.0, 0.48, 0.0)
			var to_gr := chest_pos - main_camera.global_position
			var d := to_gr.length()
			if d <= 10.5 and rad_to_deg(forward.angle_to(to_gr.normalized())) <= 32.0:
				grem.apply_proton_beam(delta, beam_target_pos, ray_power, ray_dps)
				if d < best_track_dist:
					best_track_dist = d
					best_track_pos = chest_pos
					_tracked_ghost_hp_text = "GREMLIN HP %.0f/%.0f" % [grem.ghost_hp, grem.max_ghost_hp]

	for cg_node in get_tree().get_nodes_in_group("creature_ghosts"):
		var cg := cg_node as Node3D
		if cg and not bool(cg.get("is_captured")) and not bool(cg.get("is_tamed")):
			var hover_h := float(cg.get("hover_height")) if cg.get("hover_height") != null else 0.55
			var chest_pos := cg.global_position + Vector3(0.0, hover_h, 0.0)
			var to_cg := chest_pos - main_camera.global_position
			var d := to_cg.length()
			if d <= 10.5 and rad_to_deg(forward.angle_to(to_cg.normalized())) <= 34.0:
				if cg.has_method("apply_proton_beam"):
					cg.call("apply_proton_beam", delta, beam_target_pos, ray_power, ray_dps)
				if d < best_track_dist:
					best_track_dist = d
					best_track_pos = chest_pos
					_tracked_ghost_hp_text = "%s HP %.0f/%.0f" % [
						str(cg.get("short_species_label")), float(cg.get("ghost_hp")), float(cg.get("max_ghost_hp"))
					]

	# If a ghost is locked in the beam, the Ray Gun visually tracks it AND softly tracks its movement with the camera!
	if best_track_pos != Vector3.ZERO:
		_tracked_ghost_world_pos = best_track_pos
		var to_target := best_track_pos - head_pivot.global_position
		var horiz_len := Vector2(to_target.x, to_target.z).length()
		if horiz_len > 0.25:
			var desired_yaw := atan2(-to_target.x, -to_target.z)
			var desired_pitch := clampf(atan2(to_target.y, horiz_len), deg_to_rad(-82.0), deg_to_rad(82.0))
			_yaw = lerp_angle(_yaw, desired_yaw, clampf(delta * 2.1, 0.0, 1.0))
			_pitch = lerpf(_pitch, desired_pitch, clampf(delta * 1.8, 0.0, 1.0))
			rotation.y = _yaw
			head_pivot.rotation.x = _pitch

## Sets the separate Ectoplasm Canister item from the player's hotbar onto the floor in CLOSED state!
## Walk up to it and press [E] to KICK & OPEN it so it starts sucking the ghost in!
func _deploy_held_ectoplasm_canister() -> bool:
	var cur := get_current_active_item()
	if str(cur.get("id", "")) != "ectoplasm_canister":
		return false
	var max_t: float = GameState.get_canister_max_deployed_time() if GameState.has_method("get_canister_max_deployed_time") else 18.0
	var carried_charge: float = float(cur.get("deployed_seconds_left", max_t))
	if active_slot >= 0 and active_slot < 4 and str(hotbar_slots[active_slot].get("id", "")) == "ectoplasm_canister":
		hotbar_slots[active_slot] = {}
	else:
		return false

	var chosen_radius: float = canister_radius_presets[clampi(canister_radius_idx, 0, canister_radius_presets.size() - 1)]
	var trap := PlaceableEvidenceActors.EctoplasmCanisterTrap.new()
	trap.max_deployed_seconds = max_t
	trap.deployed_seconds_left = clampf(carried_charge, 1.0, max_t)
	trap.is_open_sucking = false
	trap.position = get_exact_look_drop_position(1.35, 0.0)
	get_parent().add_child(trap)
	trap.set_capture_radius(chosen_radius)
	play_flashlight_click(true)
	_refresh_equipped_visuals()
	GameState.status_message.emit(
		"Set Ectoplasm Canister on the floor (CLOSED, %.0fs charge | %.1fm circle)! Press [E] near the canister to KICK & OPEN it to start sucking the ghost in!" % [
			trap.deployed_seconds_left, chosen_radius
		],
		Color(0.35, 1.0, 0.65)
	)
	return true

func _use_secondary_mode_toggle(cur_id: String) -> void:
	match cur_id:
		"emf_reader":
			if emf_beep_player:
				emf_beep_player.pitch_scale = 1.15
				emf_beep_player.play()
			GameState.status_message.emit("EMF Reader Calibrated [RMB] (Current Field: EMF Level %d/5)" % _current_emf_reading, Color(0.45, 1.0, 0.68))
		"thermal_scanner":
			use_fahrenheit = not use_fahrenheit
			if tool_sfx_player and _sfx_thermal_beep:
				tool_sfx_player.stream = _sfx_thermal_beep
				tool_sfx_player.play()
			GameState.status_message.emit("Thermal Scanner Units [RMB]: %s" % ("Fahrenheit (°F)" if use_fahrenheit else "Celsius (°C)"), Color(0.65, 0.95, 1.0))
		"spirit_box":
			spirit_box_channel_idx = (spirit_box_channel_idx + 1) % spirit_box_channels.size()
			var freq: float = get_current_spirit_box_freq()
			AcousticVoipManager.active_spirit_box_channel = freq
			if active_slot >= 0 and active_slot < 4 and not hotbar_slots[active_slot].is_empty():
				hotbar_slots[active_slot]["powered_on"] = true
				hotbar_slots[active_slot]["spirit_freq"] = freq
			spirit_box_power_on = true
			play_flashlight_click(true)
			_refresh_equipped_visuals()
			_trigger_spirit_box_radio_broadcast(true)
			if absf(freq - 104.7) < 0.1:
				GameState.discover_lore("LORE_RADIO_104_7", true)
		"uv_blacklight":
			uv_narrow_beam = not uv_narrow_beam
			uv_spotlight.spot_angle = 22.0 if uv_narrow_beam else 40.0
			uv_spotlight.spot_range = 9.5 if uv_narrow_beam else 6.2
			play_flashlight_click(uv_narrow_beam)
			GameState.status_message.emit("UV Blacklight Beam [RMB]: %s" % ("22° Focused (9.5m)" if uv_narrow_beam else "40° Flood (6.2m)"), Color(0.75, 0.50, 1.0))
		"light_remote":
			_fire_light_remote_gun()
		"proton_gun":
			proton_wrangle_idx = (proton_wrangle_idx + 1) % proton_wrangle_distances.size()
			var mode_names := ["3.2m Standard Tether", "1.8m Reel-In Pull (Closer to You)", "5.0m Push Back (Farther Away)"]
			play_flashlight_click(true)
			GameState.status_message.emit(
				"Proton Ray Gun Wrangle Tether [RMB]: %s — Move/turn while beaming to drag the ghost toward a deployed Ectoplasm Canister!" % mode_names[proton_wrangle_idx],
				Color(0.45, 0.95, 1.0)
			)
		"ectoplasm_canister":
			canister_radius_idx = (canister_radius_idx + 1) % canister_radius_presets.size()
			var r_val: float = canister_radius_presets[canister_radius_idx]
			play_flashlight_click(true)
			_refresh_equipped_visuals()
			GameState.status_message.emit(
				"Ectoplasm Canister Circular Capture Range [RMB]: %.1fm Radius (Press [LMB] or [G] to set on floor, then [E] to kick & open!)" % r_val,
				Color(0.35, 1.0, 0.72)
			)
		"filled_ectoplasm_canister":
			var cur_f := get_current_active_item()
			GameState.status_message.emit(
				"Canister is FULL (%s — Worth $%d)! Once full it must be sold — take it to Trader Chen [-14.2, 0, 0] and press [E]!" % [
					str(cur_f.get("captured_entity", "Ghost")), int(cur_f.get("bounty_value", 180))
				],
				Color(1.0, 0.88, 0.35)
			)
		"video_camera", "assembled_video_rig":
			var cur_cam := get_current_active_item()
			var next_nv := not bool(cur_cam.get("ir_night_vision_on", true))
			if active_slot >= 0 and active_slot < 4 and not hotbar_slots[active_slot].is_empty():
				hotbar_slots[active_slot]["ir_night_vision_on"] = next_nv
			play_flashlight_click(next_nv)
			_refresh_equipped_visuals()
			GameState.status_message.emit(
				"Video Camera Night-Vision [RMB]: %s (View on flip-out side screen when ON [LMB], or place camera with [G]!)" % (
					"BLACK & WHITE ENHANCED LIGHT ON (Zero World Light)" if next_nv else "STANDARD COLOR FEED (Night-Vision OFF)"
				),
				Color(0.90, 0.94, 1.0) if next_nv else Color(0.80, 0.86, 0.94)
			)
		"cctv_monitor":
			var cur_mon := get_current_active_item()
			var cur_disp_mode := int(cur_mon.get("display_mode", 0))
			var photos: Array = GameState.captured_still_photos if "captured_still_photos" in GameState else []
			play_flashlight_click(true)
			if cur_disp_mode == 1 or (VideoAndAudioSurveillance.get_placed_cameras_sorted(get_tree()).is_empty() and not photos.is_empty()):
				hotbar_slots[active_slot]["display_mode"] = 1
				if photos.is_empty():
					GameState.status_message.emit(
						"Cart Display [RMB]: 0 Still Photos taken yet! Equip a Still Camera and press [LMB] to snap photos (or press [LMB] to open the Cart Display Menu).",
						Color(0.85, 0.92, 1.0)
					)
				else:
					var next_p_idx := (int(cur_mon.get("active_photo_idx", 0)) + 1) % photos.size()
					hotbar_slots[active_slot]["active_photo_idx"] = next_p_idx
					var p_entry: Dictionary = photos[next_p_idx]
					GameState.status_message.emit(
						"Cart Display Still Photo Gallery [RMB] (%d/%d): %s (%d★ | +$%d)! (Press [LMB] for Display Menu, or [E]/[G] near Cart to mount)" % [
							next_p_idx + 1, photos.size(), str(p_entry.get("title", "Still Photo")), int(p_entry.get("stars", 0)), int(p_entry.get("reward", 0))
						],
						Color(0.45, 1.0, 0.78)
					)
				_refresh_equipped_visuals()
				return
			var cams := VideoAndAudioSurveillance.get_placed_cameras_sorted(get_tree())
			if cams.is_empty():
				GameState.status_message.emit(
					"Cart Display [RMB]: No deployed Video Cameras or Still Photos yet — press [LMB] to open the Cart Display Menu!",
					Color(0.85, 0.92, 1.0)
				)
				return
			var cur_idx := int(cur_mon.get("active_cam_idx", 0))
			var next_idx := (cur_idx + 1) % cams.size()
			hotbar_slots[active_slot]["active_cam_idx"] = next_idx
			_refresh_equipped_visuals()
			var sel_cam := cams[next_idx]
			_log_handheld_cctv_bounty(next_idx)
			GameState.status_message.emit(
				"Cart Display [RMB]: Cycled to Camera Location CAM %02d [%s] (%d/%d)! (Press [LMB] for Photo Gallery Menu, or [E]/[G] near Cart to mount)" % [
					sel_cam.camera_index, sel_cam.store_id, next_idx + 1, cams.size()
				],
				Color(0.88, 0.94, 1.0)
			)
		"camera_stand":
			if not _try_combine_video_camera_and_stand():
				_drop_hand_item_to_floor("Placed Camera Tripod Stand on Floor")
		"audio_recorder":
			audio_recorder_reverse_mode = not audio_recorder_reverse_mode
			_play_back_handheld_audio_recorder(audio_recorder_reverse_mode)
		"sls_camera", "ecto_viewmaster", "barcode_scanner", "parabolic_mic", "laser_grid_dome", "flashbulb_cube", "pink_salt_pouch", "hinoki_censer", "eas_pedestal_ward", "talkboy_decoy", "uv_chalk_spray", "shutter_hand_crank", "master_keyring", "floor_sweeper", "walkie_talkie", "pa_intercom_hack", "cart_tow_hook", "gremlin_zapper_cage", "cart_proximity_horn", "jump_starter_pack", "helium_balloon", "mannequin_disguise", "price_slasher_baton":
			_execute_expanded_gadget_action(cur_id, true)

func _use_primary_tool_action(cur_id: String) -> void:
	# If looking directly at a deployed PlacedVideoCameraActor within 2.8m, [LMB] toggles its power ON/OFF!
	var look_origin := main_camera.global_position if main_camera else (global_position + Vector3(0.0, 1.6, 0.0))
	var look_fwd := (-main_camera.global_transform.basis.z.normalized()) if main_camera else (-global_transform.basis.z.normalized())
	for cam_node in get_tree().get_nodes_in_group("placed_video_cameras"):
		var pcam := cam_node as VideoAndAudioSurveillance.PlacedVideoCameraActor
		if pcam and global_position.distance_to(pcam.global_position) < 2.8:
			var cam_head_pos := pcam.global_position + Vector3(0.0, 1.35 if pcam.is_on_tripod_stand else 0.20, 0.0)
			var to_cam := (cam_head_pos - look_origin).normalized()
			if look_fwd.dot(to_cam) > 0.65:
				pcam.toggle_power()
				play_flashlight_click(pcam.is_powered_on)
				return

	# If Empty Hand is active (`cur_id == ""`), [LMB] interacts with world environment objects!
	if cur_id.is_empty():
		if get_parent() != null and get_parent().has_method("trigger_empty_hand_world_interact"):
			get_parent().call("trigger_empty_hand_world_interact", self)
		return

	match cur_id:
		"emf_reader", "thermal_scanner", "spirit_box", "uv_blacklight":
			toggle_active_gadget_power()
		"photo_camera":
			_snap_evidence_photo()
		"light_remote":
			_fire_light_remote_gun()
		"ectoplasm_canister":
			_deploy_held_ectoplasm_canister()
		"filled_ectoplasm_canister":
			var cur_f := get_current_active_item()
			GameState.status_message.emit(
				"Canister is FULL (%s — Worth $%d)! Take it to Trader Chen [-14.2, 0, 0] and press [E] to sell it and buy a new Empty Canister!" % [
					str(cur_f.get("captured_entity", "Ghost")), int(cur_f.get("bounty_value", 180))
				],
				Color(1.0, 0.88, 0.35)
			)
		"video_camera", "assembled_video_rig":
			if not _try_combine_video_camera_and_stand():
				toggle_active_gadget_power()
		"cctv_monitor":
			var cur_mon := get_current_active_item()
			if get_parent() != null and get_parent().has_method("open_cart_display_menu"):
				var any_mon: VideoAndAudioSurveillance.CartComputerMonitor = null
				for m_node in get_tree().get_nodes_in_group("cart_computer_monitors"):
					any_mon = m_node as VideoAndAudioSurveillance.CartComputerMonitor
					if any_mon != null:
						break
				get_parent().call("open_cart_display_menu", any_mon)
			else:
				var next_mode := 1 if int(cur_mon.get("display_mode", 0)) == 0 else 0
				hotbar_slots[active_slot]["display_mode"] = next_mode
				_refresh_equipped_visuals()
			if is_item_powered_on(get_current_active_item()):
				_log_handheld_cctv_bounty(int(cur_mon.get("active_cam_idx", 0)))
		"camera_stand":
			if not _try_combine_video_camera_and_stand():
				_drop_active_hotbar_slot_to_floor()
		"audio_recorder":
			_record_handheld_evp_sample()
		"sls_camera", "ecto_viewmaster", "barcode_scanner", "parabolic_mic", "laser_grid_dome", "flashbulb_cube", "pink_salt_pouch", "hinoki_censer", "eas_pedestal_ward", "talkboy_decoy", "uv_chalk_spray", "shutter_hand_crank", "master_keyring", "floor_sweeper", "walkie_talkie", "pa_intercom_hack", "cart_tow_hook", "gremlin_zapper_cage", "cart_proximity_horn", "jump_starter_pack", "helium_balloon", "mannequin_disguise", "price_slasher_baton":
			_execute_expanded_gadget_action(cur_id, false)

func _log_handheld_cctv_bounty(cam_idx: int) -> void:
	for mon_node in get_tree().get_nodes_in_group("cart_computer_monitors"):
		var mon := mon_node as VideoAndAudioSurveillance.CartComputerMonitor
		if mon != null:
			mon.active_cam_idx = cam_idx
			if mon.snapshot_cooldown <= 0.0:
				mon.capture_video_snapshot()
			return

func _infer_nearest_store_id() -> String:
	var g := _get_nearest_ghost()
	if g != null:
		return g.store_id
	return "East_F0_02"

func _try_hang_held_camera_on_push_cart_hook() -> bool:
	var cur := get_current_active_item()
	var cid := str(cur.get("id", ""))
	if cid != "video_camera" and cid != "assembled_video_rig":
		return false
	for pc_node in get_tree().get_nodes_in_group("push_carts"):
		var pc := pc_node as MallCartSystem
		if pc and global_position.distance_to(pc.global_position) < 2.95 and pc.has_method("hang_item_on_exterior_hook"):
			var hook_item := cur.duplicate(true)
			hook_item["powered_on"] = true
			var h_idx: int = int(pc.call("hang_item_on_exterior_hook", hook_item))
			if h_idx != -1:
				consume_carried_item_id(cid)
				play_flashlight_click(true)
				return true
	return false

func _try_combine_video_camera_and_stand() -> bool:
	var has_cam := is_carrying_item_id("video_camera")
	var has_stand := is_carrying_item_id("camera_stand")
	if has_cam and has_stand:
		consume_carried_item_id("video_camera")
		consume_carried_item_id("camera_stand")
		receive_item_from_cart(make_item_data("assembled_video_rig"))
		play_flashlight_click(true)
		_refresh_equipped_visuals()
		GameState.status_message.emit(
			"Snapped Video Camera onto Tripod Stand -> Carrying Assembled Video Camera Rig in Slot [%d] (1.45m Eye-Level + Motorized Pan | [LMB/G] Place on Floor, [E] Hang on Cart Hook)!" % (active_slot + 1),
			Color(0.35, 1.0, 0.78)
		)
		return true
	# Also check if a PlacedVideoCameraActor (unmounted) or dropped `video_camera` is within 2.6m while holding `camera_stand`
	if has_stand:
		for cam_node in get_tree().get_nodes_in_group("placed_video_cameras"):
			var pcam := cam_node as VideoAndAudioSurveillance.PlacedVideoCameraActor
			if pcam and not pcam.is_on_tripod_stand and global_position.distance_to(pcam.global_position) < 2.6:
				consume_carried_item_id("camera_stand")
				pcam.attach_tripod_stand()
				play_flashlight_click(true)
				return true
		for d_node in get_tree().get_nodes_in_group("world_dropped_items"):
			var drop := d_node as PlaceableEvidenceActors.WorldDroppedItem
			if drop and str(drop.item_data.get("id", "")) == "video_camera" and global_position.distance_to(drop.global_position) < 2.6:
				drop.remove_from_group("world_dropped_items")
				drop.queue_free()
				consume_carried_item_id("camera_stand")
				receive_item_from_cart(make_item_data("assembled_video_rig"))
				play_flashlight_click(true)
				_refresh_equipped_visuals()
				GameState.status_message.emit(
					"Snapped Video Camera onto Tripod Stand -> Carrying Assembled Video Camera Rig in Slot [%d] (1.45m Eye-Level | [LMB/G] Place on Floor)!" % (active_slot + 1),
					Color(0.35, 1.0, 0.78)
				)
				return true
	# Or if holding `video_camera` and standing within 2.6m of a dropped `camera_stand`
	if has_cam:
		for d_node in get_tree().get_nodes_in_group("world_dropped_items"):
			var drop := d_node as PlaceableEvidenceActors.WorldDroppedItem
			if drop and str(drop.item_data.get("id", "")) == "camera_stand" and global_position.distance_to(drop.global_position) < 2.6:
				drop.remove_from_group("world_dropped_items")
				drop.queue_free()
				consume_carried_item_id("video_camera")
				receive_item_from_cart(make_item_data("assembled_video_rig"))
				play_flashlight_click(true)
				_refresh_equipped_visuals()
				GameState.status_message.emit(
					"Snapped Video Camera onto Tripod Stand -> Carrying Assembled Video Camera Rig in HANDS (1.45m Eye-Level | [LMB/G] Place on Floor)!",
					Color(0.35, 1.0, 0.78)
				)
				return true
	return false

func _deploy_held_video_camera() -> bool:
	var cur := get_current_active_item()
	var cid := str(cur.get("id", ""))
	if cid != "video_camera" and cid != "assembled_video_rig":
		return false
	var is_mounted := (cid == "assembled_video_rig") or bool(cur.get("is_on_tripod_stand", false))
	var pwr_state := bool(cur.get("powered_on", true))
	var nv_state := bool(cur.get("ir_night_vision_on", true))
	consume_carried_item_id(cid)
	var cam_actor := VideoAndAudioSurveillance.PlacedVideoCameraActor.new()
	cam_actor.is_on_tripod_stand = is_mounted
	cam_actor.is_powered_on = pwr_state
	cam_actor.ir_night_vision_on = nv_state
	cam_actor.store_id = _infer_nearest_store_id()
	cam_actor.position = get_exact_look_drop_position(1.25, 0.0)
	cam_actor.rotation.y = rotation.y
	get_parent().add_child(cam_actor)
	play_flashlight_click(true)
	GameState.status_message.emit(
		"Placed %s [G] where you are looking in [%s] (Power: %s | %s)! View on side LCD screen or Cart Display ([E] on Camera rotates +35°, [LMB] Power, [RMB] Night-Vision)!" % [
			"Assembled Tripod Video Rig (1.45m)" if is_mounted else "Night-Vision Video Camera (0.25m)",
			cam_actor.store_id,
			"ON" if pwr_state else "OFF",
			"B&W Night-Vision ON" if nv_state else "Standard Color"
		],
		Color(0.88, 0.94, 1.0)
	)
	return true

func _deploy_held_audio_recorder() -> bool:
	if not consume_carried_item_id("audio_recorder"):
		return false
	var rec := VideoAndAudioSurveillance.ParanormalAudioRecorderActor.new()
	rec.recorded_store_id = _infer_nearest_store_id()
	rec.is_recording = true
	rec.position = get_exact_look_drop_position(1.20, 0.0)
	rec.rotation.y = rotation.y
	get_parent().add_child(rec)
	play_flashlight_click(true)
	GameState.status_message.emit(
		"Placed Paranormal Audio Recorder on floor in [%s]! Recording sub-audible EVP audio (Press [E] after 4.0s to play back for +$75 Bounty)!" % rec.recorded_store_id,
		Color(0.42, 1.0, 0.78)
	)
	return true

func _record_handheld_evp_sample() -> void:
	play_flashlight_click(true)
	var g := _get_nearest_ghost()
	if g and not g.is_resolved and global_position.distance_to(g.global_position) <= 15.0:
		GameState.record_evidence(g.store_id, "Recorded EVP Audio", 45)
		GameState.status_message.emit(
			"Paranormal Audio Recorder: Captured High-Gain EVP magnetic tape sample from [%s]! Press [E] to play back (Forward / Reversed) for +$75 Bounty & Disposition Tell!" % g.store_id,
			Color(0.42, 1.0, 0.78)
		)
	else:
		GameState.status_message.emit(
			"Paranormal Audio Recorder: Recording ambient room audio... Step within 15m of a Haunted Store Ghost or press [G] to place on floor!",
			Color(0.85, 0.90, 0.96)
		)

func _play_back_handheld_audio_recorder(reverse_mode: bool) -> void:
	play_flashlight_click(true)
	var g := _get_nearest_ghost()
	if g and not g.is_resolved and global_position.distance_to(g.global_position) <= 18.0:
		if spirit_evp_player:
			spirit_evp_player.stream = _sfx_spirit_evp_corrupted if g.is_corrupted_hostile else _sfx_spirit_evp_receptive
			if spirit_evp_player.stream:
				spirit_evp_player.pitch_scale = (0.78 if reverse_mode else 0.88) if g.is_corrupted_hostile else (1.12 if reverse_mode else 1.0)
				spirit_evp_player.play()
		GameState.record_evidence(g.store_id, "Recorded EVP Audio", 45)
		var b_key := "EVP_PLAYBACK_%s" % g.store_id
		if not GameState.powered_circuits.has(b_key):
			GameState.powered_circuits[b_key] = true
			GameState.add_cash(75, "Verified EVP Audio Recording Playback (%s)" % g.store_id)
		var tell_str := (
			"CORRUPTED EVP TELL (Reversed Distortion: \"DO NOT UNSEAL THE ARCADIA VAULT — LEAVE OR DIE!\")"
			if g.is_corrupted_hostile
			else "RECEPTIVE EVP TELL (Mournful Whisper: \"Please... tell management my shift is finally over...\")"
		)
		GameState.status_message.emit(
			"EVP TAPE PLAYBACK [%s] (%s): %s" % ["REVERSED" if reverse_mode else "FORWARD", g.store_id, tell_str],
			Color(1.0, 0.45, 0.45) if g.is_corrupted_hostile else Color(0.42, 1.0, 0.82)
		)
	else:
		GameState.status_message.emit(
			"EVP Tape Playback [%s]: Static hiss only — record within 15m of a Haunted Store Ghost first!" % ("REVERSED" if reverse_mode else "FORWARD"),
			Color(0.82, 0.88, 0.95)
		)

func _deploy_held_laser_grid_dome() -> bool:
	if not consume_carried_item_id("laser_grid_dome"):
		return false
	var dome := ExpandedMallGadgets.LaserGridDomeActor.new()
	dome.store_id = _infer_nearest_store_id()
	dome.position = get_exact_look_drop_position(1.25, 0.0)
	get_parent().add_child(dome)
	play_flashlight_click(true)
	GameState.status_message.emit(
		"Deployed D.O.T.S. Laser Grid Projector Dome where you are looking (5.5m Green Laser Matrix — Outlines Invisible Ghosts & Logs SLS/Laser Evidence)!",
		Color(0.32, 1.0, 0.55)
	)
	return true

func _deploy_held_eas_pedestal_ward() -> bool:
	if not consume_carried_item_id("eas_pedestal_ward"):
		return false
	var ward := ExpandedMallGadgets.EASPedestalWardActor.new()
	ward.store_id = _infer_nearest_store_id()
	ward.position = get_exact_look_drop_position(1.25, 0.0)
	get_parent().add_child(ward)
	play_flashlight_click(true)
	GameState.status_message.emit(
		"Deployed Hacked EAS Anti-Theft Pedestal Ward! Will blare a 110dB retail alarm & cancel 1 Lethal Hunt within 6.5m before burning out its fuse!",
		Color(0.42, 0.95, 1.0)
	)
	return true

func _deploy_held_talkboy_decoy() -> bool:
	if not consume_carried_item_id("talkboy_decoy"):
		return false
	var decoy := ExpandedMallGadgets.TalkBoyDecoyActor.new()
	decoy.position = get_exact_look_drop_position(1.35, 0.0)
	get_parent().add_child(decoy)
	play_flashlight_click(true)
	GameState.status_message.emit(
		"Threw TalkBoy Voice-Loop Decoy onto floor! Looping 4.0s voice clip for 25.0s to lure sound-hunting Ghosts & Hallway Gremlins!",
		Color(1.0, 0.78, 0.32)
	)
	return true

func _execute_expanded_gadget_action(cur_id: String, is_secondary: bool) -> void:
	var g := _get_nearest_ghost()
	var g_dist := global_position.distance_to(g.global_position) if (g != null and not g.is_resolved) else 999.0
	var cam_eye := main_camera.global_position if main_camera else (global_position + Vector3(0.0, 1.55, 0.0))
	var cam_fwd := (-main_camera.global_transform.basis.z.normalized()) if main_camera else (-global_transform.basis.z.normalized())
	match cur_id:
		"sls_camera":
			if is_secondary:
				toggle_active_gadget_power()
				return
			play_flashlight_click(true)
			if not is_item_powered_on(get_current_active_item()):
				toggle_active_gadget_power()
				return
			if g != null and g_dist <= 11.0 and cam_fwd.dot((g.global_position + Vector3(0.0, 1.0, 0.0) - cam_eye).normalized()) >= 0.55:
				g.visual_root.visible = true
				GameState.record_evidence(g.store_id, "SLS / Laser Silhouette", 50)
				var posture_tell := "VIOLENT TWITCHING STICK-FIGURE [CORRUPTED TELL!]" if g.is_corrupted_hostile else "CALM BROWSING STICK-FIGURE [RECEPTIVE TELL!]"
				GameState.status_message.emit("SLS Depth Camera Lock (%.1fm): Outlined %s — %s" % [g_dist, g.ghost_name, posture_tell], Color(0.35, 1.0, 0.88))
				return
			# Non-ghost stick-pose subjects (Mannequins, NPCs, Co-op Players)!
			var best_mannequin: Node3D = _find_aimed_group_node("mall_mannequins", cam_eye, cam_fwd, 14.0, 0.68)
			if best_mannequin != null:
				var m_dist := global_position.distance_to(best_mannequin.global_position)
				var m_title := str(best_mannequin.get_meta("mannequin_name", "Retail Display Mannequin"))
				GameState.status_message.emit(
					"SLS STICK-POSE ANOMALY (%.1fm — %s): The fiberglass mannequin is motionless, but on the SLS depth screen its stick-figure skeleton is breathing, tilting its neck, and turning its head to stare directly at you..." % [m_dist, m_title],
					Color(1.0, 0.48, 0.25)
				)
				return
			var best_npc: Node3D = _find_aimed_group_node("mall_npcs", cam_eye, cam_fwd, 15.0, 0.68)
			if best_npc != null:
				var n_dist := global_position.distance_to(best_npc.global_position)
				var n_title := str(best_npc.get_meta("npc_name", "Mall Staff NPC"))
				GameState.status_message.emit(
					"SLS Stick-Pose Camera (%.1fm): Mapped non-ghost skeletal rig on %s [Articulated Posture Active]." % [n_dist, n_title],
					Color(0.55, 1.0, 0.45)
				)
				return
			for p_node in get_tree().get_nodes_in_group("players"):
				var p3d := p_node as Node3D
				if p3d and p3d != self and global_position.distance_to(p3d.global_position) <= 15.0:
					if cam_fwd.dot(((p3d.global_position + Vector3(0.0, 1.0, 0.0)) - cam_eye).normalized()) >= 0.65:
						GameState.status_message.emit(
							"SLS Stick-Pose Camera: Mapped live 3D stick-figure skeleton on Co-op Teammate Investigator!",
							Color(0.35, 1.0, 0.78)
						)
						return
			GameState.status_message.emit(
				"SLS Stick-Pose Camera: Aim LCD Viewfinder at Store Mannequins, NPCs, Co-op Players, or Haunted Stores to see live 3D Stick-Figure Skeletons! ([RMB] Power ON/OFF)",
				Color(0.45, 1.0, 0.68)
			)
		"laser_grid_dome":
			_deploy_held_laser_grid_dome()
		"barcode_scanner":
			play_flashlight_click(true)
			if g != null and g_dist <= 9.5 and cam_fwd.dot((g.global_position + Vector3(0.0, 1.0, 0.0) - cam_eye).normalized()) >= 0.55:
				GameState.record_evidence(g.store_id, "Cursed Barcode ($6.66)", 40)
				var sku_key := "BARCODE_%s" % g.store_id
				if not GameState.powered_circuits.has(sku_key):
					GameState.powered_circuits[sku_key] = true
					GameState.add_cash(25, "Retail Barcode Scanner Audit (%s)" % g.store_id)
				var price_tell := "CURSED SKU [$6.66 / ERROR-999 — CORRUPTED HOSTILE!]" if g.is_corrupted_hostile else "VALID SKU [$19.95 — RECEPTIVE TO PEACE!]"
				GameState.status_message.emit("POS Laser Barcode Scan [%s]: %s" % [g.store_id, price_tell], Color(1.0, 0.45, 0.42) if g.is_corrupted_hostile else Color(0.45, 1.0, 0.72))
				return
			# Non-Ghost Barcode Scans: Mannequins, NPCs, Co-op Teammates & Carts!
			var aimed_man := _find_aimed_group_node("mall_mannequins", cam_eye, cam_fwd, 7.5, 0.72)
			if aimed_man != null:
				var m_sku := str(aimed_man.get_meta("barcode_sku", "SKU #0000-M: DISPLAY MANNEQUIN [WARNING: POSE DRIFT DETECTED]"))
				GameState.status_message.emit("POS Barcode Scan [NON-GHOST ANOMALY]: %s — Wait, why does its tag say 'DO NOT TURN YOUR BACK ON IT'?!" % m_sku, Color(1.0, 0.52, 0.28))
				return
			var aimed_npc := _find_aimed_group_node("mall_npcs", cam_eye, cam_fwd, 7.5, 0.72)
			if aimed_npc != null:
				var n_sku := str(aimed_npc.get_meta("barcode_sku", "EMP #1994: ARCADIA MALL STAFF"))
				GameState.status_message.emit("POS Barcode Scan [NON-GHOST PRESENCE]: %s" % n_sku, Color(0.55, 0.96, 0.72))
				return
			var aimed_cart := _find_aimed_group_node("mall_carts", cam_eye, cam_fwd, 6.5, 0.72)
			if aimed_cart != null:
				GameState.status_message.emit("POS Barcode Scan [FACILITIES ASSET]: SKU #ARC-CART-08 — HEAVY UTILITY CART [PROPERTY OF ARCADIA MALL]", Color(0.75, 0.92, 1.0))
				return
			GameState.status_message.emit("POS Barcode Scanner: Aim at Store Mannequins, NPCs, Carts, or step within 9.5m of a Haunted Store Ghost ($6.66 vs $19.95)!", Color(1.0, 0.75, 0.45))
		"parabolic_mic":
			if is_secondary:
				toggle_active_gadget_power()
				return
			play_flashlight_click(true)
			if g != null and g_dist <= 30.0 and cam_fwd.dot((g.global_position + Vector3(0.0, 1.0, 0.0) - cam_eye).normalized()) >= 0.65:
				var db_val := lerpf(88.0, 32.0, clampf(g_dist / 30.0, 0.0, 1.0))
				GameState.record_evidence(g.store_id, "Parabolic Whisper (30m)", 40)
				GameState.status_message.emit(
					"Parabolic Dish [30m Range]: Locked onto [%s] at %.1fm (%.1f dB — %s)" % [g.store_id, g_dist, db_val, g.get_disposition_tell_short()],
					Color(0.55, 0.96, 1.0)
				)
				return
			# Non-Ghost Directional Acoustic Presences (Mannequins creaking/breathing, NPCs, Elevator/Onsen)!
			var para_man := _find_aimed_group_node("mall_mannequins", cam_eye, cam_fwd, 24.0, 0.80)
			if para_man != null:
				var pm_dist := global_position.distance_to(para_man.global_position)
				var pm_snd := str(para_man.get_meta("parabolic_sound", "Display Mannequin: Faint fiberglass joint creak... & muffled breathing?! (26 dB)"))
				GameState.status_message.emit(
					"Parabolic Dish [NON-GHOST ACOUSTIC @ %.1fm]: %s" % [pm_dist, pm_snd],
					Color(1.0, 0.58, 0.28)
				)
				return
			var para_npc := _find_aimed_group_node("mall_npcs", cam_eye, cam_fwd, 28.0, 0.78)
			if para_npc != null:
				var pn_dist := global_position.distance_to(para_npc.global_position)
				var pn_snd := str(para_npc.get_meta("parabolic_sound", "Mall Staff: Ambient rustling (32 dB)"))
				GameState.status_message.emit(
					"Parabolic Dish [NON-GHOST ACOUSTIC @ %.1fm]: %s" % [pn_dist, pn_snd],
					Color(0.55, 0.98, 0.75)
				)
				return
			GameState.status_message.emit("Parabolic Dish [30m]: Aim directional dish at Store Mannequins, NPCs, or Haunted Stores to eavesdrop on faint sounds!", Color(0.75, 0.88, 0.96))
		"ecto_viewmaster":
			play_flashlight_click(true)
			if g != null and g_dist <= 14.0:
				g.visual_root.visible = true
				GameState.record_evidence(g.store_id, "Ghost Orbs / Shy Video Entity", 55)
				GameState.status_message.emit("Ecto-ViewMaster 3D Reel: Spectral filter revealed %s & floating Ghost Orbs in [%s]!" % [g.ghost_name, g.store_id], Color(0.95, 0.45, 1.0))
			else:
				GameState.status_message.emit("Ecto-ViewMaster 3D Reel: Clicked to next spectral slide (Reveals Ghost Orbs & Invisible Ghosts within 14m).", Color(0.95, 0.65, 1.0))
		"flashbulb_cube":
			consume_carried_item_id("flashbulb_cube")
			_flash_decay = 1.35
			flash_omni.visible = true
			play_flashlight_click(true)
			for node in get_tree().get_nodes_in_group("store_ghosts"):
				var sg := node as StoreGhost
				if sg and not sg.is_resolved and global_position.distance_to(sg.global_position) <= 9.0:
					sg.apply_camera_flash_stun(5.5)
			for gr in get_tree().get_nodes_in_group("hallway_gremlins"):
				var grem := gr as PlaceableEvidenceActors.HallwayGremlin
				if grem and global_position.distance_to(grem.global_position) <= 9.0:
					grem.stun_gremlin("360° Disposable Flashbulb Cube")
			GameState.status_message.emit("360° MAGNESIUM FLASHBULB CUBE DETONATED! All ghosts & Gremlins within 9.0m stunned for 5.5s!", Color(1.0, 0.96, 0.55))
		"pink_salt_pouch":
			var cur_pouch := get_current_active_item()
			var charges_left: int = int(cur_pouch.get("charges", 3)) - 1
			var salt_line := ExpandedMallGadgets.PinkSaltLineActor.new()
			salt_line.store_id = _infer_nearest_store_id()
			salt_line.position = get_exact_look_drop_position(1.20, 0.0)
			salt_line.rotation.y = rotation.y
			get_parent().add_child(salt_line)
			if charges_left <= 0:
				consume_carried_item_id("pink_salt_pouch")
			else:
				if active_slot >= 0 and active_slot < 4 and str(hotbar_slots[active_slot].get("id", "")) == "pink_salt_pouch":
					hotbar_slots[active_slot]["charges"] = charges_left
				_refresh_equipped_visuals()
			GameState.status_message.emit("Poured 1.8m Himalayan Pink Salt Threshold Line (%d/3 charges left) — Stuns hunting ghosts for 4.0s & forces a UV footprint!" % max(0, charges_left), Color(1.0, 0.65, 0.85))
		"hinoki_censer":
			consume_carried_item_id("hinoki_censer")
			pink_salt_ward_timer = maxf(pink_salt_ward_timer, 15.0)
			if g != null and g_dist <= 9.0:
				g.apply_camera_flash_stun(6.0)
			GameState.status_message.emit("Lit Hinoki Cedar & Mugwort Smudge Censer! (+15s Pink Salt Ward & blinded nearby ghosts for 6.0s!)", Color(0.55, 1.0, 0.72))
		"eas_pedestal_ward":
			_deploy_held_eas_pedestal_ward()
		"talkboy_decoy":
			_deploy_held_talkboy_decoy()
		"uv_chalk_spray":
			play_flashlight_click(true)
			if is_secondary:
				for st_node in get_tree().get_nodes_in_group("uv_wall_stencils"):
					var st := st_node as ExpandedMallGadgets.UVWallStencilActor
					if st and global_position.distance_to(st.global_position) < 3.0:
						st.cycle_symbol()
						return
			var stencil := ExpandedMallGadgets.UVWallStencilActor.new()
			stencil.position = get_exact_look_drop_position(1.15, 0.0)
			stencil.rotation.y = rotation.y
			get_parent().add_child(stencil)
			GameState.status_message.emit("Sprayed Glowing UV Wayfinding Stencil on floor/wall ([E] Cycle Symbol: Arrow / Cleared Check / Corrupted Skull)!", Color(0.78, 0.45, 1.0))
		"shutter_hand_crank":
			play_flashlight_click(true)
			for sh_node in get_tree().get_nodes_in_group("store_security_shutters"):
				var sh := sh_node as Node3D
				if sh and global_position.distance_to(sh.global_position) < 8.5 and sh.has_method("force_unlock_shutter"):
					sh.call("force_unlock_shutter")
			for esc_node in get_tree().get_nodes_in_group("mall_escalators"):
				var esc := esc_node as MallEscalator
				if esc and global_position.distance_to(esc.global_position) < 8.0:
					esc.set_operational_mode(MallEscalator.MaintenanceState.OPERATIONAL, true)
			if not GameState.powered_circuits.has("SHUTTER_CRANK_BONUS"):
				GameState.powered_circuits["SHUTTER_CRANK_BONUS"] = true
				GameState.add_cash(30, "Emergency Shutter Hand-Crank Maintenance")
			GameState.status_message.emit("Emergency Shutter Hand-Crank: Manually cranked open nearby store security shutters & unjammed escalator drive!", Color(1.0, 0.82, 0.35))
		"master_keyring":
			play_flashlight_click(true)
			GameState.discover_lore("LORE_LEDGER_WEST_F1_02", true)
			if not GameState.powered_circuits.has("KEYRING_BONUS"):
				GameState.powered_circuits["KEYRING_BONUS"] = true
				GameState.add_cash(35, "Mall Security Master Keyring Safe Unlock")
			GameState.status_message.emit("Mall Security Master Keyring: Unlocked Store Manager Safe & Display Case (+$35 + Store Ledger Lore)!", Color(1.0, 0.88, 0.42))
		"floor_sweeper":
			play_flashlight_click(true)
			var swept_any := false
			for hz_node in get_tree().get_nodes_in_group("brickworkz_hazards"):
				var hz := hz_node as ExpandedMallGadgets.BrickworkzFloorHazard
				if hz and not hz.is_swept_clean and global_position.distance_to(hz.global_position) < 4.5:
					hz.sweep_clean()
					swept_any = true
			if not swept_any:
				GameState.status_message.emit(" Concourse Floor Sweeper: Swept floor path clean (Use inside BRICKWORKZ [West_F2_01] to clear noisy plastic brick hazards for +$15!).", Color(0.55, 0.92, 0.68))
		"walkie_talkie":
			if not is_secondary:
				toggle_active_gadget_power()
			else:
				walkie_channel_idx = (walkie_channel_idx + 1) % walkie_channels.size()
				var ch_label: String = walkie_channels[walkie_channel_idx]
				play_flashlight_click(true)
				_refresh_equipped_visuals()
				GameState.status_message.emit(
					"Walkie-Talkie Channel / Sweep [RMB]: %s (Press [LMB] to turn ON/OFF, or press [B] for Press-to-Talk!)" % ch_label,
					Color(0.45, 0.95, 0.68)
				)
		"pa_intercom_hack":
			play_flashlight_click(true)
			AcousticVoipManager.emit_spoken_phrase("Where are you?")
			GameState.status_message.emit("Store PA Intercom Hack: Broadcasted Muzak & Voice Prompt over ceiling PA speakers across the floor!", Color(0.95, 0.65, 1.0))
		"cart_tow_hook":
			for c_node in get_tree().get_nodes_in_group("mall_carts"):
				var c := c_node as MallCartSystem
				if c and global_position.distance_to(c.global_position) < 3.5:
					consume_carried_item_id("cart_tow_hook")
					c.install_tow_hook()
					return
			GameState.status_message.emit("Step within 3.5m of any Push Cart or Light Cart and press [LMB] to install the 2-Cart Train Tow-Hook!", Color(0.90, 0.85, 0.55))
		"gremlin_zapper_cage":
			for lc_node in get_tree().get_nodes_in_group("light_carts"):
				var lc := lc_node as MallCartSystem
				if lc and global_position.distance_to(lc.global_position) < 3.5:
					consume_carried_item_id("gremlin_zapper_cage")
					lc.install_gremlin_zapper_cage()
					return
			for ch_node in get_tree().get_nodes_in_group("cart_chargers"):
				var ch := ch_node as ExpandedMallGadgets.MallCartChargerStation
				if ch and global_position.distance_to(ch.global_position) < 3.5:
					consume_carried_item_id("gremlin_zapper_cage")
					ch.install_zapper_cage()
					return
			GameState.status_message.emit("Step within 3.5m of the Mobile Light Cart or Wall Cart Charger and press [LMB] to install the Gremlin Zapper Cage!", Color(0.45, 0.92, 1.0))
		"cart_proximity_horn":
			for c_node in get_tree().get_nodes_in_group("mall_carts"):
				var c := c_node as MallCartSystem
				if c and global_position.distance_to(c.global_position) < 3.5:
					consume_carried_item_id("cart_proximity_horn")
					c.install_proximity_horn()
					return
			GameState.status_message.emit("Step within 3.5m of any Push Cart or Light Cart and press [LMB] to install the 15m Ultrasonic Proximity Horn!", Color(1.0, 0.88, 0.35))
		"jump_starter_pack":
			consume_carried_item_id("jump_starter_pack")
			for lc_node in get_tree().get_nodes_in_group("light_carts"):
				var lc := lc_node as MallCartSystem
				if lc:
					lc.boost_battery(65.0)
			_recharge_carried_canisters(100.0)
			play_flashlight_click(true)
			GameState.status_message.emit("Heavy-Duty Battery Jump-Starter: Boosted Mobile Light Cart +65% & Recharged all carried Ectoplasm Canisters to 100%!", Color(1.0, 0.55, 0.25))
		"helium_balloon":
			consume_carried_item_id("helium_balloon")
			helium_timer = 20.0
			play_flashlight_click(true)
			GameState.status_message.emit("INHALED HELIUM BALLOON (20.0s)! +30% Move Speed, Heavy Carry Penalty Negated, and Voice Pitch Shifted +8 Semitones!", Color(1.0, 0.45, 0.78))
		"mannequin_disguise":
			is_mannequin_posed = not is_mannequin_posed
			is_third_person = is_mannequin_posed
			contextual_reason = "MANNEQUIN DISGUISE POSE (Stand Still & Silent — Ghosts Walk Past!)" if is_mannequin_posed else "First-Person Investigator View"
			camera_mode_changed.emit(is_third_person, contextual_reason)
			GameState.status_message.emit(
				"Mannequin Torso Disguise: %s" % ("POSED STILL (Ghosts ignore you while motionless & silent!)" if is_mannequin_posed else "Exited Mannequin Pose"),
				Color(0.92, 0.88, 0.82)
			)
		"price_slasher_baton":
			play_flashlight_click(true)
			var hit_gremlin := false
			for gr in get_tree().get_nodes_in_group("hallway_gremlins"):
				var grem := gr as PlaceableEvidenceActors.HallwayGremlin
				if grem and global_position.distance_to(grem.global_position) <= 3.8:
					grem.ghost_hp = maxf(0.0, grem.ghost_hp - 85.0)
					grem.weakened_percent = clampf((1.0 - (grem.ghost_hp / maxf(grem.max_ghost_hp, 1.0))) * 100.0, 0.0, 100.0)
					grem.stun_gremlin("Price-Slasher Stun Baton (Zero Proton Heat!)")
					hit_gremlin = true
			if not hit_gremlin:
				GameState.status_message.emit("Swung Price-Slasher Stun Baton (Zero Proton Heat — Stand within 3.8m of a Hallway Gremlin to stun & weaken it!).", Color(1.0, 0.72, 0.25))

## Speaks a phrase from the [J] On-Screen Voice Command Menu (plays human voice sample + triggers Spirit Box Ghost EVP audio response!)
func speak_voice_prompt(phrase: String) -> void:
	var lower := phrase.to_lower()
	var sample_path := "res://ExternalAssets/Voice/ValidationSamples/where_are_you.wav"
	if "leave me alone" in lower:
		sample_path = "res://ExternalAssets/Voice/ValidationSamples/leave_me_alone.wav"
	elif "sign" in lower or "write" in lower:
		sample_path = "res://ExternalAssets/Voice/ValidationSamples/give_me_a_sign.wav"
	elif "shift is over" in lower or "who" in lower or "old" in lower:
		sample_path = "res://ExternalAssets/Voice/ValidationSamples/come_here.wav"

	var voice_pitch := 1.58 if helium_timer > 0.0 else 1.0
	if tool_sfx_player and ResourceLoader.exists(sample_path):
		tool_sfx_player.stream = load(sample_path)
		tool_sfx_player.pitch_scale = voice_pitch
		tool_sfx_player.play()

	if MultiplayerManager != null and MultiplayerManager.is_coop_active and multiplayer.has_multiplayer_peer():
		_rpc_play_remote_voice_sample.rpc(sample_path)

	AcousticVoipManager.emit_spoken_phrase(phrase)

	# If a Ghost is within 18m, play the Ghost's EVP voice response through the Spirit Box!
	var g := _get_nearest_ghost()
	if g and not g.is_resolved and global_position.distance_to(g.global_position) <= 18.0 and spirit_evp_player:
		spirit_evp_player.stream = _sfx_spirit_evp_corrupted if g.is_corrupted_hostile else _sfx_spirit_evp_receptive
		if spirit_evp_player.stream:
			spirit_evp_player.pitch_scale = randf_range(0.82, 0.94) if g.is_corrupted_hostile else randf_range(0.95, 1.05)
			spirit_evp_player.play()

@rpc("any_peer", "call_remote", "reliable")
func _rpc_play_remote_voice_sample(sample_path: String) -> void:
	if voip_emitter and ResourceLoader.exists(sample_path):
		voip_emitter.stream = load(sample_path)
		voip_emitter.pitch_scale = 1.0
		voip_emitter.play()

func _snap_evidence_photo() -> void:
	if photo_exposures_left <= 0:
		play_flashlight_click(false)
		GameState.status_message.emit("Photo Camera out of film exposures (0/10)!", Color(1.0, 0.4, 0.4))
		return
	var snap_tex: Texture2D = indicator_rig.capture_still_viewfinder_image() if indicator_rig != null else null
	photo_exposures_left -= 1
	_flash_decay = 1.0
	flash_omni.visible = true
	if tool_sfx_player and _sfx_camera_shutter:
		tool_sfx_player.stream = _sfx_camera_shutter
		tool_sfx_player.pitch_scale = 1.0
		tool_sfx_player.play()

	for gr in get_tree().get_nodes_in_group("hallway_gremlins"):
		var grem := gr as PlaceableEvidenceActors.HallwayGremlin
		if grem and global_position.distance_to(grem.global_position) <= 7.5:
			grem.stun_gremlin("Camera Xenon Flash")

	var near_sid := _infer_nearest_store_id()
	var ghost := _get_nearest_ghost()
	if ghost and not ghost.is_resolved:
		var dist := global_position.distance_to(ghost.global_position)
		if (ghost.current_phase == StoreGhost.GhostPhase.VISIBLE_WARNING or ghost.current_phase == StoreGhost.GhostPhase.VISIBLE_HUNT) and dist <= 12.0:
			var g_title := "5-Star Ghost Photograph (%s)" % ghost.ghost_name
			GameState.add_cash(100, g_title.to_upper())
			GameState.register_still_photo(snap_tex, g_title, 5, 100, ghost.store_id)
			if dist <= 6.5:
				ghost.apply_camera_flash_stun(4.0)
			return
		elif dist <= 8.5:
			var e_title := "4-Star Ectoplasmic / UV Evidence (%s)" % ghost.store_id
			GameState.add_cash(65, "4-STAR ECTOPLASMIC / UV EVIDENCE PHOTO")
			GameState.register_still_photo(snap_tex, e_title, 4, 65, ghost.store_id)
			return

	var cam_eye := main_camera.global_position if main_camera else (global_position + Vector3(0.0, 1.55, 0.0))
	var cam_fwd := (-main_camera.global_transform.basis.z.normalized()) if main_camera else (-global_transform.basis.z.normalized())
	var aimed_man := _find_aimed_group_node("mall_mannequins", cam_eye, cam_fwd, 9.5, 0.72)
	if aimed_man != null:
		var m_name := str(aimed_man.get_meta("mannequin_name", "Uncanny Display Mannequin"))
		GameState.add_cash(30, "2-STAR UNCANNY MANNEQUIN PHOTO")
		GameState.register_still_photo(snap_tex, "2-Star Uncanny Mannequin (%s)" % m_name, 2, 30, near_sid)
		GameState.status_message.emit(
			"Polaroid Developed (+$30 — Saved to Cart Display Gallery): You photographed the Display Mannequin... In the flash exposure, its head is tilted 30° toward the lens.",
			Color(1.0, 0.62, 0.32)
		)
		return

	var aimed_npc := _find_aimed_group_node("mall_npcs", cam_eye, cam_fwd, 9.5, 0.72)
	if aimed_npc != null:
		var n_name := str(aimed_npc.get_meta("npc_name", "Mall Staff")).split(" (")[0]
		GameState.add_cash(30, "2-STAR SUBJECT PHOTO (%s)" % n_name.to_upper())
		GameState.register_still_photo(snap_tex, "2-Star Subject (%s)" % n_name, 2, 30, near_sid)
		return

	GameState.add_cash(30, "2-STAR ANOMALY / PROP PHOTO")
	GameState.register_still_photo(snap_tex, "2-Star Mall Anomaly / Prop (%s)" % near_sid, 2, 30, near_sid)

func _find_aimed_group_node(group_name: String, origin: Vector3, forward: Vector3, max_dist: float, min_dot: float = 0.72) -> Node3D:
	var best_node: Node3D = null
	var best_score := 999.0
	for node in get_tree().get_nodes_in_group(group_name):
		var n3d := node as Node3D
		if n3d == null or n3d == self:
			continue
		var target_pt := n3d.global_position + Vector3(0.0, 0.95, 0.0)
		var to_n := target_pt - origin
		var d := to_n.length()
		if d > 0.15 and d <= max_dist and absf(n3d.global_position.y - global_position.y) <= 3.8:
			var dot_val := forward.dot(to_n / d)
			if dot_val >= min_dot:
				var score := d * (1.15 - dot_val)
				if score < best_score:
					best_score = score
					best_node = n3d
	return best_node

func _get_sls_camera_viewfinder_status(origin: Vector3, forward: Vector3, g: StoreGhost, ghost_dist: float) -> String:
	if g != null and not g.is_resolved and ghost_dist <= 13.0:
		var to_g := (g.global_position + Vector3(0.0, 1.0, 0.0)) - origin
		if forward.dot(to_g.normalized()) >= 0.62:
			return "SLS POSE: PARANORMAL ENTITY [%s — LMB LOG]" % g.ghost_name.left(14)

	var aimed_man := _find_aimed_group_node("mall_mannequins", origin, forward, 16.0, 0.68)
	if aimed_man != null:
		var m_dist := global_position.distance_to(aimed_man.global_position)
		if m_dist < 4.2:
			return "SLS POSE: MANNEQUIN [SKELETON REACHING AT YOU?!]"
		return "SLS POSE: MANNEQUIN [SKELETON HEAD TRACKING YOU!]"

	var aimed_npc := _find_aimed_group_node("mall_npcs", origin, forward, 16.0, 0.68)
	if aimed_npc != null:
		var n_name := str(aimed_npc.get_meta("npc_name", "Mall Staff")).split(" (")[0]
		return "SLS POSE: %s [NON-GHOST RIG]" % n_name.to_upper()

	for p_node in get_tree().get_nodes_in_group("players"):
		var p3d := p_node as Node3D
		if p3d and p3d != self and global_position.distance_to(p3d.global_position) <= 16.0:
			var to_p := (p3d.global_position + Vector3(0.0, 1.0, 0.0)) - origin
			if forward.dot(to_p.normalized()) >= 0.68:
				return "SLS POSE: CO-OP INVESTIGATOR [HUMAN RIG]"

	return "SLS STICK-POSE VIEW [Mannequins / NPCs / Players / Ghosts]"

func _scan_non_ghost_environment_presences(origin: Vector3, forward: Vector3) -> Dictionary:
	var result: Dictionary = {}

	# 1. Check Store Mannequins in front of the player (Uncanny Warmth 29.8°C-33.4°C, EMF-2 Armature, Spirit Box Retail Tape Bleed, Photo Subject!)
	var aimed_man := _find_aimed_group_node("mall_mannequins", origin, forward, 6.5, 0.72)
	if aimed_man != null:
		var m_dist := global_position.distance_to(aimed_man.global_position)
		var m_temp := float(aimed_man.get_meta("body_temp_c", 31.2))
		result["temp_c"] = m_temp
		result["temp_label"] = "MANNEQUIN WARMTH?! (WHY WARM?)"
		result["photo_subject"] = "SUBJECT: MANNEQUIN [UNCANNY POSE]"
		if m_dist <= 2.8:
			result["emf_lvl"] = 2
			result["emf_label"] = "MANNEQUIN ARMATURE HUM"
		if m_dist <= 4.2:
			result["spirit_bleed"] = "\"...HOLD YOUR POSE... DON'T BLINK...\""
		return result

	# 2. Check Mall NPCs (Quartermaster Chen, Hot Pot Chef, Zoltar Automaton, Elena Vance Echo)
	var aimed_npc := _find_aimed_group_node("mall_npcs", origin, forward, 7.0, 0.70)
	if aimed_npc != null:
		var n_name := str(aimed_npc.get_meta("npc_name", "Mall Staff")).split(" (")[0]
		var n_temp := float(aimed_npc.get_meta("body_temp_c", 36.8))
		var is_human := bool(aimed_npc.get_meta("is_living_human", true))
		result["temp_c"] = n_temp
		result["temp_label"] = ("HUMAN BODY HEAT: %s" % n_name.to_upper()) if is_human else ("ANOMALOUS TEMP: %s" % n_name.to_upper())
		result["photo_subject"] = "SUBJECT: %s" % n_name.to_upper()
		if "Zoltar" in n_name and global_position.distance_to(aimed_npc.global_position) <= 4.0:
			result["emf_lvl"] = 3
			result["emf_label"] = "UNPLUGGED AUTOMATON COIL?!"
			result["spirit_bleed"] = "\"...YOUR FLOOR IS NOT LISTED...\""
		return result

	# 3. Check Co-op Players in front of the player (36.8°C Human Body Heat)
	for p_node in get_tree().get_nodes_in_group("players"):
		var p3d := p_node as Node3D
		if p3d and p3d != self and global_position.distance_to(p3d.global_position) <= 6.5:
			var to_p := (p3d.global_position + Vector3(0.0, 1.0, 0.0)) - origin
			if forward.dot(to_p.normalized()) >= 0.72:
				result["temp_c"] = 36.8
				result["temp_label"] = "TEAMMATE BODY HEAT (36.8°C)"
				result["photo_subject"] = "SUBJECT: CO-OP INVESTIGATOR"
				if p3d.has_method("is_emitting_device_noise") and bool(p3d.call("is_emitting_device_noise")):
					result["emf_lvl"] = 2
					result["emf_label"] = "TEAMMATE ACTIVE GEAR EMF"
				return result

	# 4. Check Non-Ghost Electrical Machinery (Cart Chargers, Powered Light Carts, Freight Elevator) for EMF 2-3 & Transformer Warmth!
	for ch_node in get_tree().get_nodes_in_group("cart_chargers"):
		var ch := ch_node as Node3D
		if ch and global_position.distance_to(ch.global_position) <= 3.8:
			result["emf_lvl"] = 3
			result["emf_label"] = "240V CHARGER TRANSFORMER"
			result["temp_c"] = 34.5
			result["temp_label"] = "CHARGER COIL HEAT (34.5°C)"
			return result

	for lc_node in get_tree().get_nodes_in_group("light_carts"):
		var lc := lc_node as MallCartSystem
		if lc and lc.is_floodlight_on and global_position.distance_to(lc.global_position) <= 3.2:
			result["emf_lvl"] = 2
			result["emf_label"] = "18,000 LM BALLAST FIELD"
			result["temp_c"] = 33.0
			result["temp_label"] = "FLOODLIGHT BALLAST WARMTH"
			return result

	for fe_node in get_tree().get_nodes_in_group("freight_elevators"):
		var fe := fe_node as Node3D
		if fe and global_position.distance_to(fe.global_position) <= 4.5:
			result["emf_lvl"] = 2
			result["emf_label"] = "ELEVATOR 3-PHASE RELAY"
			result["temp_c"] = 28.5
			result["temp_label"] = "HYDRAULIC MOTOR WARMTH"
			return result

	# 5. Check Geothermal Onsen / Sauna Biome & Food Court Hot Pot Heat!
	if global_position.x <= -36.0 and absf(global_position.z) <= 36.0 and global_position.y < 4.0:
		result["temp_c"] = 48.5
		result["temp_label"] = "SAUNA / GEOTHERMAL STEAM"
	elif global_position.distance_to(Vector3(-18.0, 0.0, -32.0)) <= 4.5:
		result["temp_c"] = 62.0
		result["temp_label"] = "SIMMERING HOT POT BROTH"

	# 6. Check 104.7 FM Mall Muzak Bleed on Spirit Box
	if absf(spirit_box_channels[spirit_box_channel_idx] - 104.7) < 0.15:
		result["spirit_bleed"] = "104.7 FM: 1998 ARCADIA MUZAK BLEED"

	return result

func _find_aimed_light_fixture() -> MallLightFixture:
	var origin := main_camera.global_position
	var forward := -main_camera.global_transform.basis.z.normalized()
	var best_fixture: MallLightFixture = null
	var best_dot: float = 0.72
	for node in get_tree().get_nodes_in_group("mall_light_fixtures"):
		var fix := node as MallLightFixture
		if fix == null:
			continue
		var to_fix := fix.global_position - origin
		if to_fix.length() <= 60.0:
			var d := forward.dot(to_fix.normalized())
			if d > best_dot:
				best_dot = d
				best_fixture = fix
	return best_fixture

func _fire_light_remote_gun() -> void:
	play_flashlight_click(true)
	var origin := main_camera.global_position
	var forward := -main_camera.global_transform.basis.z.normalized()
	for node in get_tree().get_nodes_in_group("light_carts"):
		var lc := node as MallCartSystem
		if lc:
			var to_lc := (lc.global_position + Vector3(0.0, 1.4, 0.0)) - origin
			if to_lc.length() <= 60.0 and forward.dot(to_lc.normalized()) > 0.80:
				lc.toggle_floodlight("Light Remote Gun [60m]")
				return

	var best_fixture := _find_aimed_light_fixture()
	if best_fixture:
		var new_mode := best_fixture.cycle_remote_mode()
		GameState.status_message.emit("Light Remote Gun [60m] -> Fixture [%s]: %s" % [best_fixture.store_id, new_mode], Color(1.0, 0.92, 0.45))
	else:
		for node in get_tree().get_nodes_in_group("mall_light_fixtures"):
			var fix := node as MallLightFixture
			if fix and fix.global_position.distance_to(global_position) < 14.0:
				fix.cycle_remote_mode()
		GameState.status_message.emit("Light Remote Gun -> Cycled nearby zone fixtures (100% / 45% Dim / OFF)", Color(1.0, 0.92, 0.45))

func _get_nearest_ghost() -> StoreGhost:
	var best: StoreGhost = null
	var best_d: float = 999.0
	for node in get_tree().get_nodes_in_group("store_ghosts"):
		var g := node as StoreGhost
		if g and not g.is_resolved:
			var d := global_position.distance_to(g.global_position)
			if d < best_d:
				best_d = d
				best = g
	return best

func get_hotbar_bar_summary() -> String:
	var parts: Array[String] = []
	for i in range(4):
		var slot_name: String = hotbar_slots[i].get("name", "Bare Hands").split(" (")[0]
		if active_slot == i:
			parts.append("[color=#ffe680][b][%d: %s][/b][/color]" % [i + 1, slot_name])
		else:
			parts.append("[%d: %s]" % [i + 1, slot_name])
	var lock_note := "  |  [color=#66f2ff][b][PUSHING CART — HOTBAR LOCKED][/b][/color]" if is_pushing_cart() else ""
	return "%s%s" % [" ".join(parts), lock_note]

func get_active_tool_mode_text() -> String:
	if is_floating_essence:
		return "DEAD (Ectoplasm Form) — Float to South Sauna (-11, 0, 11) & Press [E] or [J] to Revive!"
	var cur := get_current_active_item()
	var cur_id: String = cur.get("id", "")
	var cur_on: bool = is_item_powered_on(cur)
	match cur_id:
		"death_crate":
			return "TWO-HANDED CRATE (Items Sealed & Unusable!) — Press [LMB] or [RMB] to Open & Spill Items to Floor (Switching [1-4] Drops)!"
		"heavy_hydraulic":
			return "TWO-HANDED CARRY (-50% Speed | Switching [1-4] or [G] Drops | [E] Install at F2 Freight Elevator)"
		"escalator_fuse":
			return "TWO-HANDED RELAY FUSE CRATE ([E] Insert at Escalator Breaker | Switching [1-4] or [G] Drops)"
		"emf_reader":
			return "5-LED EMF Reader [%s] ([LMB] Toggle ON/OFF | [RMB] Calibrate | [G] Drop)" % ("ON — Beeping" if cur_on else "OFF — Silent")
		"thermal_scanner":
			return "Digital IR Thermometer [%s] ([LMB] Toggle ON/OFF | [RMB] °C/°F | [G] Drop)" % ("ON" if cur_on else "OFF — Silent")
		"spirit_box":
			return "Spirit Box Radio %s [%s] ([LMB] ON/OFF | [RMB] Tune FM/AM | [R] Switch AM/FM Band | [J/B] Speak | [G] Drop)" % [
				get_spirit_box_freq_label(), "ON — Broadcast Active" if cur_on else "OFF — Silent"
			]
		"uv_blacklight":
			return "UV Blacklight [%s] ([LMB] Toggle ON/OFF | [RMB] 22°/40° Beam | [G] Drop)" % ("ON" if cur_on else "OFF")
		"photo_camera":
			return "Exposures: %d/10 | [LMB] Snap Photo ($30-$100 + Saved to Cart Display Gallery | [G] Drop)" % photo_exposures_left
		"light_remote":
			return "60m Light Remote ([LMB/RMB] Toggle Ceiling Fixtures or Light Cart | [G] Drop)"
		"proton_gun":
			var r_lvl: int = GameState.ray_gun_power_level if "ray_gun_power_level" in GameState else 1
			var r_dps: float = GameState.get_ray_gun_dps() if GameState.has_method("get_ray_gun_dps") else 28.0
			var tether_m: float = proton_wrangle_distances[clampi(proton_wrangle_idx, 0, proton_wrangle_distances.size() - 1)]
			return "Ray Gun Lvl %d (%.0f DPS | Heat %.0f%%) | [Hold LMB] Damage, Slow, Track & Wrangle (%.1fm) | [RMB] Pull/Push Dist" % [r_lvl, r_dps, proton_heat, tether_m]
		"ectoplasm_canister":
			var r_m: float = canister_radius_presets[clampi(canister_radius_idx, 0, canister_radius_presets.size() - 1)]
			var max_t: float = GameState.get_canister_max_deployed_time() if GameState.has_method("get_canister_max_deployed_time") else 18.0
			var chg_t: float = float(cur.get("deployed_seconds_left", max_t))
			return "Empty Canister (Charge: %.0fs/%.0fs | Circle: %.1fm) | [LMB/G] Set on Floor | [RMB] Circle Size (Kick & Open on Floor with [E]!)" % [chg_t, max_t, r_m]
		"filled_ectoplasm_canister":
			return "FILLED CANISTER (%s — Worth $%d) | Once Full Must Be Sold to Trader Chen [E]!" % [
				str(cur.get("captured_entity", "Ghost")), int(cur_f_or_cur_entity_val(cur))
			]
		"video_camera":
			var nv_on := bool(cur.get("ir_night_vision_on", true))
			return "Video Camera [%s] ([LMB] Toggle ON/OFF | [RMB] Night-Vision | [G] Place Camera)" % ("IR NIGHT-VISION ON" if nv_on else "COLOR (NV OFF)")
		"camera_stand":
			return "TWO-HANDED Camera Tripod Stand ([LMB/RMB] Snap Video Camera onto Stand | Switching [1-4] or [G] Places on Floor)"
		"assembled_video_rig":
			var nv_on_rig := bool(cur.get("ir_night_vision_on", true))
			return "TWO-HANDED Assembled Video Camera Rig [%s] ([LMB] Toggle ON/OFF | [RMB] Night-Vision | Switching [1-4] or [G] Places Rig)" % ("IR NIGHT-VISION ON" if nv_on_rig else "COLOR (NV OFF)")
		"cctv_monitor":
			var ph_cnt: int = GameState.captured_still_photos.size() if "captured_still_photos" in GameState else 0
			return "TWO-HANDED Cart Display ([LMB] Open Photo Gallery (%d) & CCTV Menu | [RMB] Next Photo/Cam | [E/G] Mount on Cart)" % ph_cnt
		"audio_recorder":
			return "Paranormal Audio Recorder ([LMB] Record High-Gain EVP | [RMB] Playback %s (+$75) | [G] Place on Floor)" % ("REVERSED" if audio_recorder_reverse_mode else "FORWARD")
		"walkie_talkie":
			var wt_ch: String = walkie_channels[clampi(walkie_channel_idx, 0, walkie_channels.size() - 1)]
			return "2-Way Walkie-Talkie [%s | %s] ([LMB] Toggle ON/OFF | [RMB] Channel/Sweep | [B] Press-to-Talk)" % ["ON" if cur_on else "OFF", wt_ch]
		_:
			if not cur.is_empty():
				return "%s ([LMB] Use Item | [RMB] Secondary Function | [E] World Interact | [G] Drop/Place)" % str(cur.get("name", "Gadget"))
			if is_pushing_cart():
				return "BARE HANDS (Slot [%d] — GRIPPING & PUSHING CART) — Hotbar Locked | Press [LMB] to Release & Park Cart!" % (active_slot + 1)
			if is_instance_valid(grabbed_physics_door):
				return "BARE HANDS (Slot [%d] — GRABBING DOOR) — Hold [LMB] & Drag Mouse to Swing Door Open/Shut!" % (active_slot + 1)
			return "BARE HANDS (Slot [%d]) — [Hold LMB + Drag Mouse] Swing Changing Room Doors | [LMB] Grab Cart | [F/E] Pick Up & World Interact!" % (active_slot + 1)

func cur_f_or_cur_entity_val(cur: Dictionary) -> int:
	return int(cur.get("bounty_value", 180))
