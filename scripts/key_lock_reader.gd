class_name KeyLockReader
extends Area3D

signal key_accepted(key_id: String)
signal key_rejected(attempted_key_id: String)

@export_group("Lock Identity & Matching")
@export var reader_name: String = "Card Reader"
@export var required_key_id: String = "security_card"
@export var required_key_display_name: String = "Security Keycard"
@export var consume_key_on_unlock: bool = false
@export var allow_relock_on_touch: bool = false
@export var swing_door_on_unlock: bool = false
@export_range(0.2, 3.0, 0.05, "suffix:s") var trigger_cooldown: float = 0.85

@export_group("Linked Doors")
@export var linked_doors: Array[HingedDoor] = []

@export_group("Indicator Colors")
@export var locked_led_color: Color = Color(0.95, 0.22, 0.18, 1.0)
@export var unlocked_led_color: Color = Color(0.22, 0.9, 0.46, 1.0)
@export var rejected_led_color: Color = Color(1.0, 0.55, 0.12, 1.0)

@onready var status_led: MeshInstance3D = $StatusLED

var _led_mat: StandardMaterial3D = null
var _cooldown_timer: float = 0.0
var _reject_flash_timer: float = 0.0


func _ready() -> void:
	if status_led and status_led.get_active_material(0) is StandardMaterial3D:
		_led_mat = (status_led.get_active_material(0) as StandardMaterial3D).duplicate()
		status_led.material_override = _led_mat

	for door in linked_doors:
		if door == null:
			continue
		door.register_lock_reader(self)
		if not door.lock_state_changed.is_connected(_on_door_lock_changed):
			door.lock_state_changed.connect(_on_door_lock_changed)

	_refresh_led_visual()


func _physics_process(delta: float) -> void:
	if _cooldown_timer > 0.0:
		_cooldown_timer = maxf(0.0, _cooldown_timer - delta)

	if _reject_flash_timer > 0.0:
		_reject_flash_timer = maxf(0.0, _reject_flash_timer - delta)
		var pulse_on: bool = fmod(_reject_flash_timer, 0.14) > 0.07
		_apply_led_color(rejected_led_color if pulse_on else locked_led_color, 3.0)
		if _reject_flash_timer <= 0.0:
			_refresh_led_visual()

	if _cooldown_timer > 0.0:
		return

	for area in get_overlapping_areas():
		var inv_node: Node = area.get_parent().get_parent() if (area and area.get_parent()) else null
		if inv_node and inv_node.has_method("get_equipped_item"):
			var held_item: PickupItem = inv_node.call("get_equipped_item") as PickupItem
			if held_item != null and try_process_item(held_item):
				return

	for body in get_overlapping_bodies():
		if body is PickupItem and try_process_item(body as PickupItem):
			return


func matches_item(item: PickupItem) -> bool:
	return item != null and is_instance_valid(item) and not required_key_id.is_empty() and item.key_id == required_key_id


func try_process_item(item: PickupItem) -> bool:
	if item == null or not is_instance_valid(item) or item.key_id.is_empty():
		return false

	var currently_locked: bool = _any_linked_door_locked()

	if item.key_id == required_key_id:
		if currently_locked:
			_cooldown_timer = trigger_cooldown
			var used_name: String = item.prop_name
			for door in linked_doors:
				if door == null:
					continue
				if swing_door_on_unlock:
					door.trigger_switch_swing(true)
				else:
					door.set_locked(false)

			if consume_key_on_unlock:
				_notify_hud("Unlocked — %s (Used %s)" % [reader_name, used_name], false)
				item.consume_key()
			else:
				_notify_hud("Unlocked — %s" % reader_name, false)

			_refresh_led_visual()
			key_accepted.emit(required_key_id)
			return true

		if allow_relock_on_touch:
			_cooldown_timer = trigger_cooldown
			for door in linked_doors:
				if door:
					door.set_locked(true)
			_notify_hud("Locked — %s" % reader_name, false)
			_refresh_led_visual()
			return true
		return false

	if currently_locked:
		_cooldown_timer = trigger_cooldown
		_reject_flash_timer = 0.42
		for door in linked_doors:
			if door:
				door.try_locked_rattle()
		_notify_hud("Wrong Key — Needs %s" % required_key_display_name, true)
		key_rejected.emit(item.key_id)
		return true

	return false


func _any_linked_door_locked() -> bool:
	for door in linked_doors:
		if door and door.is_locked:
			return true
	return false


func _notify_hud(message: String, is_error: bool) -> void:
	var hud := get_tree().get_first_node_in_group("inventory_hud") as InventoryHUD
	if hud:
		hud.show_feedback(message, is_error)


func _on_door_lock_changed(_locked: bool) -> void:
	if _reject_flash_timer <= 0.0:
		_refresh_led_visual()


func _refresh_led_visual() -> void:
	var col: Color = locked_led_color if _any_linked_door_locked() else unlocked_led_color
	_apply_led_color(col, 2.2)


func _apply_led_color(col: Color, energy: float) -> void:
	if _led_mat == null:
		return
	_led_mat.albedo_color = col
	_led_mat.emission_enabled = true
	_led_mat.emission = col
	_led_mat.emission_energy_multiplier = energy
