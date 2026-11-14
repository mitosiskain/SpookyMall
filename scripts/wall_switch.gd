class_name WallSwitch
extends StaticBody3D

signal toggled(new_state: bool)
signal toggled_by_actor(new_state: bool, by_ghost: bool)

enum DoorAction {
	UNLOCK_TOGGLE = 0,
	SWING_OPEN_CLOSE = 1,
	UNLOCK_AND_SWING = 2,
}

@export_group("Switch Setup")
@export var switch_name: String = "Light Switch"
@export var is_on: bool = false
@export var sync_targets_on_ready: bool = true

@export_group("Linked Lights")
@export var target_lights: Array[Light3D] = []

@export_group("Linked Doors")
@export var linked_doors: Array[HingedDoor] = []
@export_enum("Unlock Toggle", "Swing Open Or Close", "Unlock And Swing Open") var door_action: int = DoorAction.UNLOCK_TOGGLE

@export_group("Visual Colors")
@export var on_led_color: Color = Color(0.25, 0.95, 0.48, 1.0)
@export var off_led_color: Color = Color(0.95, 0.32, 0.2, 1.0)

@onready var rocker_pivot: Node3D = $RockerPivot
@onready var indicator_led: MeshInstance3D = $IndicatorLED
@onready var click_on_audio: AudioStreamPlayer3D = get_node_or_null("ClickOnAudio") as AudioStreamPlayer3D
@onready var click_off_audio: AudioStreamPlayer3D = get_node_or_null("ClickOffAudio") as AudioStreamPlayer3D

var _led_mat: StandardMaterial3D = null


func _ready() -> void:
	add_to_group("wall_switches")
	if indicator_led and indicator_led.get_active_material(0) is StandardMaterial3D:
		_led_mat = (indicator_led.get_active_material(0) as StandardMaterial3D).duplicate()
		indicator_led.material_override = _led_mat

	_update_switch_visuals()
	if sync_targets_on_ready:
		_apply_light_state()
		if door_action == DoorAction.UNLOCK_TOGGLE:
			for door in linked_doors:
				if door:
					door.set_locked(not is_on)


func interact(by_ghost: bool = false) -> void:
	is_on = not is_on
	_update_switch_visuals()
	_apply_light_state()
	_apply_door_action()
	var sfx: AudioStreamPlayer3D = click_on_audio if is_on else click_off_audio
	if sfx != null:
		sfx.pitch_scale = randf_range(0.93, 1.04)
		sfx.play()
	toggled.emit(is_on)
	toggled_by_actor.emit(is_on, by_ghost)


func has_target_lights() -> bool:
	for light in target_lights:
		if light != null and is_instance_valid(light):
			return true
	return false


func can_sabotage_lights_off() -> bool:
	return is_on and linked_doors.is_empty() and has_target_lights()


func get_prompt_text() -> String:
	return "[LMB] %s" % switch_name


func _apply_light_state() -> void:
	for light in target_lights:
		if light:
			light.visible = is_on


func _apply_door_action() -> void:
	for door in linked_doors:
		if door == null:
			continue
		match door_action:
			DoorAction.UNLOCK_TOGGLE:
				door.set_locked(not is_on)
			DoorAction.SWING_OPEN_CLOSE:
				door.trigger_switch_swing(false)
			DoorAction.UNLOCK_AND_SWING:
				door.trigger_switch_swing(true)


func _update_switch_visuals() -> void:
	if rocker_pivot:
		rocker_pivot.rotation_degrees.x = -22.0 if is_on else 22.0
	if _led_mat:
		var col: Color = on_led_color if is_on else off_led_color
		_led_mat.albedo_color = col
		_led_mat.emission_enabled = true
		_led_mat.emission = col
		_led_mat.emission_energy_multiplier = 2.2
