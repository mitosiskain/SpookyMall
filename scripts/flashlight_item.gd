class_name FlashlightItem
extends PickupItem

@export_group("Light Beam")
@export var is_turned_on: bool = false
@export var beam_color: Color = Color(1.0, 0.94, 0.82, 1.0)
@export_range(0.5, 16.0, 0.1) var max_spot_energy: float = 5.2
@export_range(2.0, 60.0, 0.5, "suffix:m") var spot_range: float = 24.0
@export_range(10.0, 80.0, 0.5, "suffix:deg") var spot_angle: float = 36.0
@export_range(0.1, 4.0, 0.05) var spot_attenuation: float = 1.15
@export var enable_shadows: bool = true
@export_range(0.0, 2.0, 0.05) var bounce_fill_energy: float = 0.24
@export_range(0.5, 6.0, 0.1, "suffix:m") var bounce_fill_range: float = 1.8

@export_group("Battery & Diegetic Flicker")
@export var drain_battery: bool = true
@export var has_battery: bool = true
@export_range(0.0, 1.0, 0.01) var battery_charge: float = 1.0
@export_range(5.0, 900.0, 5.0, "suffix:s") var full_battery_seconds: float = 180.0
@export_range(0.05, 0.6, 0.01) var low_battery_threshold: float = 0.30
@export_range(0.02, 0.4, 0.01) var flicker_threshold: float = 0.18
@export_range(0.05, 0.8, 0.05) var min_dim_factor: float = 0.20
@export var battery_prefab: PackedScene

@onready var visual_root: Node3D = $VisualRoot
@onready var flashlight_model: Node3D = get_node_or_null("VisualRoot/FlashlightModel") as Node3D
@onready var lens_glow_mesh: MeshInstance3D = get_node_or_null("VisualRoot/LensGlowMesh") as MeshInstance3D
@onready var beam_spot_light: SpotLight3D = $BeamSpotLight
@onready var lens_fill_light: OmniLight3D = get_node_or_null("LensFillLight") as OmniLight3D
@onready var click_on_audio: AudioStreamPlayer3D = get_node_or_null("ClickOnAudio") as AudioStreamPlayer3D
@onready var click_off_audio: AudioStreamPlayer3D = get_node_or_null("ClickOffAudio") as AudioStreamPlayer3D

var _lens_mat: StandardMaterial3D = null
var _switch_node: Node3D = null
var _switch_base_pos: Vector3 = Vector3.ZERO
var _flicker_time: float = 0.0


func _ready() -> void:
	_flicker_time = float(get_instance_id() % 997) * 0.13
	if lens_glow_mesh and lens_glow_mesh.get_active_material(0) is StandardMaterial3D:
		_lens_mat = (lens_glow_mesh.get_active_material(0) as StandardMaterial3D).duplicate()
		lens_glow_mesh.material_override = _lens_mat
	if flashlight_model:
		_switch_node = flashlight_model.find_child("*switch*", true, false) as Node3D
		if _switch_node:
			_switch_base_pos = _switch_node.position
	_sync_beam_static_settings()
	_update_switch_mesh()
	_apply_light_output(_compute_diegetic_output())


func _process(delta: float) -> void:
	if is_turned_on and has_battery and battery_charge > 0.0:
		_flicker_time += delta
		if drain_battery and full_battery_seconds > 0.0:
			battery_charge = maxf(0.0, battery_charge - (delta / full_battery_seconds))
		_apply_light_output(_compute_diegetic_output())
	elif beam_spot_light.visible or (lens_fill_light != null and lens_fill_light.visible):
		_apply_light_output(0.0)


func use_equipped(_inventory: Node) -> bool:
	toggle_power()
	return true


func reload_equipped(inventory: Node) -> bool:
	var inv := inventory as PlayerInventory
	if inv == null:
		return false

	var best_cell: BatteryCell = _find_best_battery_in_slots(inv.get_slots())
	var can_swap_in: bool = best_cell != null and (not has_battery or best_cell.charge_ratio > battery_charge + 0.005)

	if can_swap_in:
		var incoming_charge: float = best_cell.charge_ratio
		if has_battery:
			var outgoing_charge: float = battery_charge
			battery_charge = incoming_charge
			best_cell.set_charge_ratio(outgoing_charge)
			inv.refresh_hud()
		else:
			has_battery = true
			battery_charge = incoming_charge
			best_cell.consume_key()
		_play_audio(click_on_audio, 0.78)
		_apply_light_output(_compute_diegetic_output())
		return true

	if has_battery:
		var ejected_charge: float = battery_charge
		has_battery = false
		battery_charge = 0.0
		_apply_light_output(0.0)
		if battery_prefab != null:
			var spawned: Node = battery_prefab.instantiate()
			if spawned is BatteryCell:
				(spawned as BatteryCell).set_charge_ratio(ejected_charge)
			if spawned is PickupItem:
				inv.eject_item_in_front(spawned as PickupItem)
			else:
				spawned.queue_free()
		_play_audio(click_off_audio, 0.74)
		return true

	_play_audio(click_off_audio, 1.28)
	return true


func toggle_power() -> void:
	is_turned_on = not is_turned_on
	_update_switch_mesh()
	_play_audio(click_on_audio if is_turned_on else click_off_audio, 1.0)
	_apply_light_output(_compute_diegetic_output())


func keep_stowed_node_active() -> bool:
	return true


func set_holstered_visuals(holstered: bool) -> void:
	if visual_root:
		visual_root.visible = not holstered


func get_equipped_action_hint() -> String:
	return "[RMB] Toggle   [R] Battery"


func _find_best_battery_in_slots(slots: Array[PickupItem]) -> BatteryCell:
	var best: BatteryCell = null
	for slot_item in slots:
		if slot_item is BatteryCell and not (slot_item as BatteryCell).is_dead():
			var cell := slot_item as BatteryCell
			if best == null or cell.charge_ratio > best.charge_ratio:
				best = cell
	return best


func _sync_beam_static_settings() -> void:
	beam_spot_light.light_color = beam_color
	beam_spot_light.spot_range = spot_range
	beam_spot_light.spot_angle = spot_angle
	beam_spot_light.spot_attenuation = spot_attenuation
	beam_spot_light.shadow_enabled = enable_shadows
	if lens_fill_light:
		lens_fill_light.light_color = beam_color
		lens_fill_light.omni_range = bounce_fill_range


func _compute_diegetic_output() -> float:
	if not is_turned_on or not has_battery or battery_charge <= 0.0:
		return 0.0

	var output: float = 1.0
	if low_battery_threshold > 0.001 and battery_charge < low_battery_threshold:
		var dim_t: float = clampf(battery_charge / low_battery_threshold, 0.0, 1.0)
		output = lerpf(min_dim_factor, 1.0, sqrt(dim_t))

	if flicker_threshold > 0.001 and battery_charge < flicker_threshold:
		var stress: float = 1.0 - clampf(battery_charge / flicker_threshold, 0.0, 1.0)
		var wave_a: float = sin(_flicker_time * 14.3) * 0.5 + 0.5
		var wave_b: float = sin(_flicker_time * 33.7 + 1.7) * 0.5 + 0.5
		var waver: float = lerpf(1.0, 0.55 + 0.45 * (wave_a * 0.65 + wave_b * 0.35), stress * 0.75)
		var dip_gate: float = sin(_flicker_time * 4.7) * sin(_flicker_time * 8.3 + 0.6)
		if stress > 0.3 and dip_gate > (0.86 - stress * 0.28):
			waver *= lerpf(0.38, 0.08, stress)
		output *= waver

	return maxf(0.0, output)


func _apply_light_output(factor: float) -> void:
	_sync_beam_static_settings()
	var active: bool = factor > 0.001
	beam_spot_light.visible = active
	beam_spot_light.light_energy = max_spot_energy * factor
	if lens_fill_light:
		lens_fill_light.visible = active and bounce_fill_energy > 0.001
		lens_fill_light.light_energy = bounce_fill_energy * factor

	if _lens_mat:
		if active:
			_lens_mat.albedo_color = beam_color.lerp(Color.WHITE, 0.35)
			_lens_mat.emission_enabled = true
			_lens_mat.emission = beam_color
			_lens_mat.emission_energy_multiplier = 3.2 * factor
		else:
			_lens_mat.albedo_color = Color(0.22, 0.23, 0.25, 0.85)
			_lens_mat.emission_enabled = false


func _update_switch_mesh() -> void:
	if _switch_node:
		_switch_node.position = _switch_base_pos + Vector3(0.0, 0.0, 0.0035 if is_turned_on else -0.0015)


func _play_audio(player: AudioStreamPlayer3D, pitch: float) -> void:
	if player and DisplayServer.get_name() != "headless":
		player.pitch_scale = pitch * randf_range(0.96, 1.04)
		player.play()
