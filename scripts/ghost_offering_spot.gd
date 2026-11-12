class_name GhostOfferingSpot
extends Area3D

signal offering_accepted(photo: PrintedPhotoItem)
signal offering_rejected(photo: PrintedPhotoItem, reason: String)

@export_group("Ghost & Photo Requirement")
@export var ghost_name: String = "Evelyn"
@export var required_subject_id: String = "paradise_beach"
@export var required_subject_label: String = "Paradise Beach"
@export var ghost_node: Node3D

@export_group("Go Into The Light Effect")
@export var ascend_light_color: Color = Color(0.62, 0.94, 1.0, 1.0)
@export var reject_light_color: Color = Color(1.0, 0.42, 0.24, 1.0)
@export_range(1.0, 8.0, 0.2, "suffix:s") var ascend_duration: float = 3.2
@export_range(0.4, 4.0, 0.1, "suffix:m") var ascend_rise_height: float = 1.65

@onready var pad_mesh: MeshInstance3D = $OfferingPadMesh
@onready var rest_marker: Marker3D = $OfferRestMarker
@onready var ascension_light: OmniLight3D = $AscensionLight
@onready var status_label: Label3D = $StatusLabel3D
@onready var sigh_audio: AudioStreamPlayer3D = get_node_or_null("GhostSighAudio") as AudioStreamPlayer3D
@onready var chime_audio: AudioStreamPlayer3D = get_node_or_null("ChimeAudio") as AudioStreamPlayer3D

var _is_resolved: bool = false
var _ascend_elapsed: float = 0.0
var _ghost_start_pos: Vector3 = Vector3.ZERO
var _ghost_start_scale: Vector3 = Vector3.ONE
var _ghost_mats: Array[StandardMaterial3D] = []
var _hover_hold_timer: float = 0.0
var _reject_flash_timer: float = 0.0
var _evaluated_ids: Dictionary = {}


func _ready() -> void:
	body_exited.connect(_on_body_exited)
	ascension_light.visible = false
	if status_label:
		status_label.text = "GHOST OFFERING TRAY\nPlace a Clear \"%s\" Photo Here" % required_subject_label


func _process(delta: float) -> void:
	if _is_resolved:
		_drive_ascension(delta)
		return

	if _reject_flash_timer > 0.0:
		_reject_flash_timer = maxf(0.0, _reject_flash_timer - delta)
		ascension_light.visible = _reject_flash_timer > 0.001
		ascension_light.light_color = reject_light_color
		ascension_light.light_energy = 3.5 * (_reject_flash_timer / 0.55)

	_scan_overlapping_photos(delta)


func is_resolved() -> bool:
	return _is_resolved


func _scan_overlapping_photos(delta: float) -> void:
	var candidate: PrintedPhotoItem = null
	for body in get_overlapping_bodies():
		if body is PrintedPhotoItem and not (body as PrintedPhotoItem).is_stowed:
			var pid: int = body.get_instance_id()
			if not _evaluated_ids.has(pid):
				candidate = body as PrintedPhotoItem
				break
	if candidate == null:
		_hover_hold_timer = 0.0
		return

	var grabber: PhysicsGrabber = _find_grabber_holding(candidate)
	if grabber != null:
		_hover_hold_timer += delta
		if _hover_hold_timer < 0.45:
			return
		grabber.release_held_prop()

	_hover_hold_timer = 0.0
	_evaluate_photo(candidate)


func _evaluate_photo(photo: PrintedPhotoItem) -> void:
	_evaluated_ids[photo.get_instance_id()] = true
	if photo.subject_id == required_subject_id and photo.exposure_state == "clear":
		_accept_offering(photo)
		return

	var msg: String = ""
	var reason: String = photo.exposure_state
	if photo.exposure_state == "washed_out":
		msg = "Offering Rejected — Washed out by flash glare! Press [F] Flash OFF & retake."
	elif photo.exposure_state == "too_dark":
		msg = "Offering Rejected — Photo is too dark to see!"
	else:
		reason = "wrong_subject"
		msg = "Offering Rejected — %s longs to see %s." % [ghost_name, required_subject_label]

	_reject_flash_timer = 0.55
	photo.linear_velocity = (global_basis.z.normalized() * 1.35) + Vector3(0.0, 0.95, 0.0)
	if status_label:
		status_label.text = msg
		status_label.modulate = Color(1.0, 0.65, 0.42, 1.0)
	_toast_hud(msg, true)
	_play_audio(chime_audio, 0.58)
	offering_rejected.emit(photo, reason)


func _accept_offering(photo: PrintedPhotoItem) -> void:
	_is_resolved = true
	_ascend_elapsed = 0.0
	photo.freeze = true
	photo.linear_velocity = Vector3.ZERO
	photo.angular_velocity = Vector3.ZERO
	photo.global_transform = rest_marker.global_transform

	if ghost_node != null:
		_ghost_start_pos = ghost_node.global_position
		_ghost_start_scale = ghost_node.scale
		_prepare_ghost_ascension_materials(ghost_node)

	ascension_light.light_color = ascend_light_color
	ascension_light.light_energy = 6.5
	ascension_light.visible = true
	var ok_msg: String = "%s gazes at %s... and goes into the light." % [ghost_name, required_subject_label]
	if status_label:
		status_label.text = "OFFERING ACCEPTED\n" + ok_msg
		status_label.modulate = ascend_light_color
	_toast_hud(ok_msg, false)
	_play_audio(sigh_audio, 1.08)
	_play_audio(chime_audio, 1.35)
	offering_accepted.emit(photo)


func _drive_ascension(delta: float) -> void:
	_ascend_elapsed += delta
	var t: float = clampf(_ascend_elapsed / maxf(0.2, ascend_duration), 0.0, 1.0)
	var bell: float = sin(t * PI)
	ascension_light.light_energy = lerpf(0.8, 9.0, bell)
	if ghost_node != null and is_instance_valid(ghost_node):
		var ease_up: float = t * t * (3.0 - 2.0 * t)
		ghost_node.global_position = _ghost_start_pos + Vector3(0.0, ascend_rise_height * ease_up, 0.0)
		ghost_node.rotate_y(delta * 0.85)
		var shrink: float = lerpf(1.0, 0.12, pow(t, 2.2))
		ghost_node.scale = _ghost_start_scale * shrink
		for m in _ghost_mats:
			m.albedo_color = Color(ascend_light_color.r, ascend_light_color.g, ascend_light_color.b, 1.0 - pow(t, 1.6))
			m.emission_energy_multiplier = lerpf(1.2, 5.5, bell)
		if t >= 1.0:
			ghost_node.visible = false


func _prepare_ghost_ascension_materials(root_node: Node) -> void:
	_ghost_mats.clear()
	for child in root_node.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = ascend_light_color
		mat.emission_enabled = true
		mat.emission = ascend_light_color
		mat.emission_energy_multiplier = 1.5
		mi.material_override = mat
		_ghost_mats.append(mat)


func _find_grabber_holding(body: RigidBody3D) -> PhysicsGrabber:
	for node in get_tree().root.find_children("*", "PhysicsGrabber", true, false):
		if node is PhysicsGrabber and (node as PhysicsGrabber).get_held_body() == body:
			return node as PhysicsGrabber
	return null


func _on_body_exited(body: Node) -> void:
	if body != null:
		_evaluated_ids.erase(body.get_instance_id())


func _toast_hud(msg: String, is_err: bool) -> void:
	var hud := get_tree().get_first_node_in_group("inventory_hud") as InventoryHUD
	if hud:
		hud.show_feedback(msg, is_err)


func _play_audio(player: AudioStreamPlayer3D, pitch: float) -> void:
	if player and DisplayServer.get_name() != "headless":
		player.pitch_scale = pitch
		player.play()
