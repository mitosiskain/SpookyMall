class_name PhotoCameraItem
extends PickupItem

@export_group("Viewfinder & Rear LCD")
@export_range(25.0, 75.0, 0.5, "suffix:deg") var aim_fov: float = 50.0
@export_range(0.2, 1.0, 0.05) var aim_look_sensitivity_scale: float = 0.65
@export var aim_hand_offset: Vector3 = Vector3(-0.27, 0.16, 0.2)
@export var aim_hand_rotation_degrees: Vector3 = Vector3.ZERO
@export var lcd_preview_resolution: Vector2i = Vector2i(280, 210)
@export var photo_resolution: Vector2i = Vector2i(640, 480)

@export_group("Xenon Flash ([F] Toggle)")
@export var flash_enabled: bool = true
@export var flash_color: Color = Color(0.96, 0.98, 1.0, 1.0)
@export_range(1.0, 40.0, 0.5) var flash_peak_energy: float = 11.5
@export_range(3.0, 40.0, 0.5, "suffix:m") var flash_range: float = 20.0
@export_range(25.0, 110.0, 1.0, "suffix:deg") var flash_angle: float = 68.0
@export_range(0.05, 0.6, 0.01, "suffix:s") var flash_duration: float = 0.20
@export_range(0.2, 6.0, 0.1, "suffix:s") var flash_recharge_seconds: float = 1.35
@export_range(0.1, 2.0, 0.05, "suffix:s") var no_flash_cooldown_seconds: float = 0.35
@export_range(0.0, 8.0, 0.2) var flash_bounce_energy: float = 1.8

@export_group("Battery & Diegetic Indicators")
@export var drain_battery: bool = true
@export var has_battery: bool = true
@export_range(0.0, 1.0, 0.01) var battery_charge: float = 1.0
@export_range(30.0, 900.0, 10.0, "suffix:s") var lcd_battery_seconds: float = 240.0
@export_range(0.0, 0.5, 0.005) var flash_shot_battery_cost: float = 0.12
@export_range(0.0, 0.5, 0.005) var no_flash_shot_battery_cost: float = 0.04
@export_range(0.05, 0.5, 0.01) var low_battery_threshold: float = 0.26
@export var battery_prefab: PackedScene
@export var ready_led_color: Color = Color(0.22, 0.95, 0.48, 1.0)
@export var charging_led_color: Color = Color(1.0, 0.68, 0.18, 1.0)
@export var flash_armed_led_color: Color = Color(0.32, 0.88, 1.0, 1.0)
@export var dead_led_color: Color = Color(0.12, 0.13, 0.15, 1.0)

@onready var visual_root: Node3D = $VisualRoot
@onready var rear_lcd_mesh: MeshInstance3D = get_node_or_null("VisualRoot/RearLcdScreenMesh") as MeshInstance3D
@onready var status_led_mesh: MeshInstance3D = get_node_or_null("VisualRoot/StatusLedMesh") as MeshInstance3D
@onready var flash_led_mesh: MeshInstance3D = get_node_or_null("VisualRoot/FlashLedMesh") as MeshInstance3D
@onready var flash_window_mesh: MeshInstance3D = get_node_or_null("VisualRoot/FlashWindowMesh") as MeshInstance3D
@onready var lens_origin: Marker3D = $LensOriginMarker
@onready var flash_spot_light: SpotLight3D = $FlashSpotLight
@onready var flash_bounce_light: OmniLight3D = get_node_or_null("FlashBounceLight") as OmniLight3D
@onready var capture_viewport: SubViewport = $PhotoCaptureViewport
@onready var capture_camera: Camera3D = $PhotoCaptureViewport/CaptureCamera
@onready var shutter_audio: AudioStreamPlayer3D = get_node_or_null("ShutterAudio") as AudioStreamPlayer3D
@onready var click_audio: AudioStreamPlayer3D = get_node_or_null("ClickAudio") as AudioStreamPlayer3D
@onready var viewfinder_hud: CameraViewfinderHUD = $ViewfinderLayer

var _equipped_inv: PlayerInventory = null
var _lcd_mat: StandardMaterial3D = null
var _led_mat: StandardMaterial3D = null
var _flash_led_mat: StandardMaterial3D = null
var _flash_win_mat: StandardMaterial3D = null
var _is_aiming: bool = false
var _is_holstered: bool = false
var _hide_for_capture: bool = false
var _capturing_shot: bool = false
var _aim_blend: float = 0.0
var _flash_timer: float = 0.0
var _recharge_timer: float = 0.0
var _blink_clock: float = 0.0

func _ready() -> void:
	super._ready()
	_lcd_mat = _dup_mat(rear_lcd_mesh)
	_led_mat = _dup_mat(status_led_mesh)
	_flash_led_mat = _dup_mat(flash_led_mesh)
	_flash_win_mat = _dup_mat(flash_window_mesh)
	_apply_flash_lights(0.0)
	_update_lcd_and_leds()
	_sync_model_visibility()

func _process(delta: float) -> void:
	_blink_clock += delta
	if _recharge_timer > 0.0:
		_recharge_timer = maxf(0.0, _recharge_timer - delta)
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		_apply_flash_lights(pow(_flash_timer / maxf(0.01, flash_duration), 1.7))
	elif flash_spot_light.visible:
		_apply_flash_lights(0.0)

	var is_held: bool = _equipped_inv != null and _equipped_inv.get_equipped_item() == self
	if is_held and drain_battery and has_battery and battery_charge > 0.0 and lcd_battery_seconds > 0.0:
		battery_charge = maxf(0.0, battery_charge - (delta / lcd_battery_seconds))

	var can_aim: bool = is_held and not (_equipped_inv.player_body and _equipped_inv.player_body.ui_modal_open)
	if DisplayServer.get_name() != "headless" and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		can_aim = false
	var wants_aim: bool = can_aim and Input.is_action_pressed("use_item")
	if wants_aim != _is_aiming:
		_set_aiming(wants_aim)

	_aim_blend = move_toward(_aim_blend, 1.0 if _is_aiming else 0.0, delta * 9.5)
	_sync_live_lcd_camera(is_held)
	_sync_model_visibility()
	_update_lcd_and_leds()

func on_equipped(inventory: Node) -> void:
	_equipped_inv = inventory as PlayerInventory
	_sync_model_visibility()

func on_unequipped() -> void:
	_set_aiming(false)
	_aim_blend = 0.0
	_equipped_inv = null
	if not _capturing_shot:
		capture_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_sync_model_visibility()
	_update_lcd_and_leds()

func set_holstered_visuals(holstered: bool) -> void:
	_is_holstered = holstered
	_sync_model_visibility()

func get_active_hand_offset() -> Vector3: return aim_hand_offset if _is_aiming else hand_offset
func get_active_hand_rotation_degrees() -> Vector3: return aim_hand_rotation_degrees if _is_aiming else hand_rotation_degrees
func get_equipped_action_hint() -> String:
	return "[Hold RMB + LMB] Snap   [F] Flash:%s   [R] Battery   [Tab] Tablet" % ("ON" if flash_enabled else "OFF")

func handle_equipped_input(event: InputEvent, inventory: Node) -> bool:
	if event.is_action_pressed("toggle_camera_flash"):
		flash_enabled = not flash_enabled
		_play_audio(click_audio, 1.15 if flash_enabled else 0.9)
		_update_lcd_and_leds()
		if inventory is PlayerInventory:
			(inventory as PlayerInventory).refresh_hud()
		return true
	if event.is_action_pressed("use_item") or event.is_action_released("use_item"):
		return true
	if _is_aiming and event.is_action_pressed("snap_photo"):
		_try_snap_photo(inventory as PlayerInventory)
		return true
	return false

func reload_equipped(inventory: Node) -> bool:
	var inv := inventory as PlayerInventory
	if inv == null:
		return false
	var res: Dictionary = BatteryCell.reload_chamber(inv, has_battery, battery_charge, battery_prefab)
	has_battery = bool(res["has_battery"])
	battery_charge = float(res["charge"])
	var act: String = String(res["action"])
	_play_audio(click_audio, 0.85 if act == "swapped" else (0.72 if act == "ejected" else 1.28))
	_update_lcd_and_leds()
	return true

func _set_aiming(active: bool) -> void:
	_is_aiming = active
	if _equipped_inv and _equipped_inv.player_body:
		_equipped_inv.player_body.target_fov_override = aim_fov if active else -1.0
		_equipped_inv.player_body.look_sensitivity_scale = aim_look_sensitivity_scale if active else 1.0

func _sync_live_lcd_camera(is_held: bool) -> void:
	if _capturing_shot:
		return
	if not (is_held and has_battery and battery_charge > 0.001 and DisplayServer.get_name() != "headless"):
		capture_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	capture_viewport.world_3d = get_viewport().world_3d
	capture_viewport.size = lcd_preview_resolution
	var cam: Camera3D = get_viewport().get_camera_3d()
	capture_camera.global_transform = cam.global_transform if (_is_aiming and cam != null) else lens_origin.global_transform
	capture_camera.fov = cam.fov if (_is_aiming and cam != null) else aim_fov
	capture_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS

func _try_snap_photo(inv: PlayerInventory) -> void:
	if _capturing_shot or _recharge_timer > 0.0 or not has_battery or battery_charge <= 0.001:
		_play_audio(click_audio, 1.32)
		return
	_capturing_shot = true
	var use_flash: bool = flash_enabled
	if drain_battery:
		battery_charge = maxf(0.0, battery_charge - (flash_shot_battery_cost if use_flash else no_flash_shot_battery_cost))
	_recharge_timer = flash_recharge_seconds if use_flash else no_flash_cooldown_seconds
	viewfinder_hud.trigger_shutter_blink(0.55 if use_flash else 0.22)
	if use_flash:
		_flash_timer = flash_duration
		_apply_flash_lights(1.0)
	_play_audio(shutter_audio, 1.0 if use_flash else 1.14)
	_capture_frame_async(inv, use_flash)

func _capture_frame_async(inv: PlayerInventory, used_flash: bool) -> void:
	_hide_for_capture = true
	_sync_model_visibility()
	capture_viewport.size = photo_resolution
	capture_viewport.world_3d = get_viewport().world_3d
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null:
		capture_camera.global_transform = cam.global_transform
		capture_camera.fov = cam.fov
	var exclude: Array[RID] = [get_rid()]
	if inv != null and inv.player_body != null:
		exclude.append(inv.player_body.get_rid())
	get_tree().call_group("ghost_entities", "on_camera_shot", capture_camera, used_flash, flash_range, flash_angle, exclude)
	if DisplayServer.get_name() != "headless":
		capture_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
	_hide_for_capture = false
	if not is_inside_tree():
		_capturing_shot = false
		return
	_sync_model_visibility()
	var img: Image = capture_viewport.get_texture().get_image() if (DisplayServer.get_name() != "headless" and capture_viewport.get_texture()) else null
	if img == null or img.is_empty():
		img = Image.create_empty(photo_resolution.x, photo_resolution.y, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.2, 0.22, 0.26, 1.0))
	var meta: Dictionary = PhotoSubject.evaluate_shot(capture_camera, get_tree(), img, used_flash, exclude)
	var tex := ImageTexture.create_from_image(img)
	if inv != null and inv.player_tablet is PlayerTablet:
		var num: int = (inv.player_tablet as PlayerTablet).add_captured_photo(tex, meta)
		var exp_s: String = String(meta.get("exposure", "clear"))
		if exp_s == "washed_out":
			inv.show_feedback("Photo #%d Washed Out by Flash! Try [F] Flash OFF" % num, true)
		elif exp_s == "too_dark":
			inv.show_feedback("Photo #%d Too Dark! Try [F] Flash ON" % num, true)
		else:
			var sub_t: String = String(meta.get("subject_title", ""))
			inv.show_feedback("Saved Photo #%d%s — [Tab] Tablet" % [num, (" (%s)" % sub_t) if not sub_t.is_empty() else ""], false)
	_capturing_shot = false

func _apply_flash_lights(factor: float) -> void:
	var on_now: bool = factor > 0.002
	flash_spot_light.light_color = flash_color
	flash_spot_light.spot_range = flash_range
	flash_spot_light.spot_angle = flash_angle
	flash_spot_light.visible = on_now
	flash_spot_light.light_energy = flash_peak_energy * factor
	if flash_bounce_light:
		flash_bounce_light.light_color = flash_color
		flash_bounce_light.visible = on_now and flash_bounce_energy > 0.01
		flash_bounce_light.light_energy = flash_bounce_energy * factor
	if _flash_win_mat:
		_flash_win_mat.emission_enabled = on_now
		_flash_win_mat.emission = flash_color
		_flash_win_mat.emission_energy_multiplier = 6.0 * factor

func _update_lcd_and_leds() -> void:
	var powered: bool = has_battery and battery_charge > 0.001
	var is_held: bool = _equipped_inv != null and _equipped_inv.get_equipped_item() == self
	if _lcd_mat:
		if powered and is_held and DisplayServer.get_name() != "headless":
			var vtex: ViewportTexture = capture_viewport.get_texture()
			_lcd_mat.albedo_color = Color.WHITE
			_lcd_mat.albedo_texture = vtex
			_lcd_mat.emission_enabled = true
			_lcd_mat.emission = Color.WHITE
			_lcd_mat.emission_texture = vtex
			_lcd_mat.emission_energy_multiplier = lerpf(0.45, 0.9, clampf(battery_charge / maxf(0.05, low_battery_threshold), 0.0, 1.0))
		else:
			_lcd_mat.albedo_color = Color(0.04, 0.05, 0.06, 1.0)
			_lcd_mat.albedo_texture = null
			_lcd_mat.emission_enabled = false
	var col: Color = dead_led_color
	var energy: float = 0.0
	if powered:
		if _recharge_timer > 0.0:
			col = charging_led_color
			energy = 2.8 * (1.0 if sin(_blink_clock * 20.0) > -0.1 else 0.15)
		elif battery_charge <= low_battery_threshold:
			col = charging_led_color
			energy = 2.4 * (0.25 + 0.75 * (sin(_blink_clock * 7.5) * 0.5 + 0.5))
		else:
			col = ready_led_color
			energy = 2.6
	_set_led(_led_mat, col, energy)
	_set_led(_flash_led_mat, flash_armed_led_color, 2.5 if (powered and flash_enabled) else 0.0)
	if viewfinder_hud:
		viewfinder_hud.update_overlay(_aim_blend, powered, flash_enabled, col, energy > 0.2)

func _sync_model_visibility() -> void:
	if visual_root:
		visual_root.visible = (not _is_holstered) and (not _hide_for_capture) and (_aim_blend < 0.72)

func _dup_mat(mi: MeshInstance3D) -> StandardMaterial3D:
	if mi != null and mi.get_active_material(0) is StandardMaterial3D:
		var m := (mi.get_active_material(0) as StandardMaterial3D).duplicate()
		mi.material_override = m
		return m
	return null

func _set_led(mat: StandardMaterial3D, col: Color, energy: float) -> void:
	if mat:
		mat.albedo_color = col if energy > 0.05 else dead_led_color
		mat.emission_enabled = energy > 0.05
		mat.emission = col
		mat.emission_energy_multiplier = energy

func _play_audio(player: AudioStreamPlayer3D, pitch: float) -> void:
	if player and DisplayServer.get_name() != "headless":
		player.pitch_scale = pitch * randf_range(0.97, 1.03)
		player.play()
