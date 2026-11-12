class_name PhotoPrinter
extends StaticBody3D

signal print_completed(photo_item: PrintedPhotoItem)

@export_group("Printer Settings")
@export var printer_name: String = "1-Hour Photo Kiosk"
@export_range(1.0, 15.0, 0.25, "suffix:m") var wireless_print_range: float = 4.5
@export_range(0.2, 8.0, 0.1, "suffix:s") var print_duration: float = 1.4
@export_range(0.0, 2.5, 0.05, "suffix:m/s") var eject_speed: float = 0.35
@export var printed_photo_prefab: PackedScene

@export_group("Diegetic Status LED")
@export var ready_led_color: Color = Color(0.24, 0.92, 0.68, 1.0)
@export var busy_led_color: Color = Color(1.0, 0.68, 0.22, 1.0)
@export_range(0.5, 6.0, 0.1) var led_emission_energy: float = 2.6

@onready var status_led_mesh: MeshInstance3D = get_node_or_null("StatusLedMesh") as MeshInstance3D
@onready var print_spawn_marker: Marker3D = $PrintSpawnMarker
@onready var print_audio: AudioStreamPlayer3D = get_node_or_null("PrintAudio") as AudioStreamPlayer3D

var _led_mat: StandardMaterial3D = null
var _is_printing: bool = false
var _print_timer: float = 0.0
var _blink_phase: float = 0.0
var _pending_texture: Texture2D = null
var _pending_caption: String = ""
var _pending_subject_id: String = ""
var _pending_exposure: String = "clear"


func _ready() -> void:
	add_to_group("photo_printers")
	if status_led_mesh and status_led_mesh.get_active_material(0) is StandardMaterial3D:
		_led_mat = (status_led_mesh.get_active_material(0) as StandardMaterial3D).duplicate()
		status_led_mesh.material_override = _led_mat
	_update_led(1.0)


func _process(delta: float) -> void:
	if not _is_printing:
		return
	_blink_phase += delta * 14.0
	_print_timer -= delta
	var pulse: float = 0.35 + 0.65 * (sin(_blink_phase) * 0.5 + 0.5)
	_update_led(pulse)
	if _print_timer <= 0.0:
		_finish_print_job()


func is_printing() -> bool:
	return _is_printing


func can_accept_print() -> bool:
	return not _is_printing and printed_photo_prefab != null


func get_prompt_text() -> String:
	if _is_printing:
		return "%s — Printing..." % printer_name
	return "%s   •   [Tab] Tablet to Print" % printer_name


func start_print_job(tex: Texture2D, caption: String = "", sub_id: String = "", exposure: String = "clear") -> bool:
	if not can_accept_print() or tex == null:
		return false
	_is_printing = true
	_print_timer = print_duration
	_blink_phase = 0.0
	_pending_texture = tex
	_pending_caption = caption
	_pending_subject_id = sub_id
	_pending_exposure = exposure
	_play_print_sound(0.66)
	_update_led(1.0)
	return true


func _finish_print_job() -> void:
	_is_printing = false
	var tex: Texture2D = _pending_texture
	var cap: String = _pending_caption
	var sub_id: String = _pending_subject_id
	var exp_state: String = _pending_exposure
	_pending_texture = null
	_pending_caption = ""
	_pending_subject_id = ""
	_pending_exposure = "clear"
	_update_led(1.0)

	if printed_photo_prefab == null or tex == null:
		return

	var spawned: Node = printed_photo_prefab.instantiate()
	var scene_root: Node = get_tree().current_scene if get_tree().current_scene else get_parent()
	scene_root.add_child(spawned)
	if spawned is Node3D:
		(spawned as Node3D).global_transform = print_spawn_marker.global_transform
	if spawned is PrintedPhotoItem:
		var photo := spawned as PrintedPhotoItem
		photo.apply_photo_data(tex, cap, sub_id, exp_state, true)
		photo.linear_velocity = print_spawn_marker.global_basis.z.normalized() * eject_speed
		_play_print_sound(0.92)
		print_completed.emit(photo)


func _update_led(intensity: float) -> void:
	if _led_mat == null:
		return
	var col: Color = busy_led_color if _is_printing else ready_led_color
	_led_mat.albedo_color = col
	_led_mat.emission_enabled = true
	_led_mat.emission = col
	_led_mat.emission_energy_multiplier = led_emission_energy * intensity


func _play_print_sound(pitch: float) -> void:
	if print_audio and DisplayServer.get_name() != "headless":
		print_audio.pitch_scale = pitch * randf_range(0.97, 1.03)
		print_audio.play()
