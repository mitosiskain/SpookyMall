class_name MirrorCloth
extends StaticBody3D

signal cloth_pull_started()
signal cloth_removed()

@export_group("Cloth Interaction")
@export var prompt_label: String = "Pull Off Cloth"
@export var starts_covered: bool = true
@export_range(0.15, 2.0, 0.05, "suffix:s") var pull_duration: float = 0.48
@export var drop_local_offset: Vector3 = Vector3(1.58, -1.35, 0.16)
@export var drop_local_rotation_deg: Vector3 = Vector3(88.0, -18.0, -24.0)
@export var drop_local_scale: Vector3 = Vector3(0.58, 0.12, 0.22)
@export var hide_after_drop: bool = true
@export_range(1, 20, 1) var pull_hide_from_mirror_layer: int = 3

@onready var cloth_visual: Node3D = $ClothVisual
@onready var hitbox: CollisionShape3D = $CollisionShape3D
@onready var pull_audio: AudioStreamPlayer3D = get_node_or_null("PullAudio") as AudioStreamPlayer3D

var is_covered: bool = true

var _is_removing: bool = false
var _remove_elapsed: float = 0.0
var _start_pos: Vector3 = Vector3.ZERO
var _start_rot: Vector3 = Vector3.ZERO
var _start_scale: Vector3 = Vector3.ONE


func _ready() -> void:
	is_covered = starts_covered
	if cloth_visual != null:
		_start_pos = cloth_visual.position
		_start_rot = cloth_visual.rotation_degrees
		_start_scale = cloth_visual.scale
		cloth_visual.visible = is_covered
	if hitbox != null:
		hitbox.disabled = not is_covered


func _process(delta: float) -> void:
	if not _is_removing or cloth_visual == null:
		return

	_remove_elapsed += delta
	var t: float = clampf(_remove_elapsed / maxf(0.05, pull_duration), 0.0, 1.0)
	# Smooth tug-then-drop curve
	var slide_t: float = 1.0 - pow(1.0 - t, 2.4)
	var crumple_t: float = smoothstep(0.28, 1.0, t)

	var arc_z: float = sin(t * PI) * 0.24
	cloth_visual.position = _start_pos.lerp(_start_pos + drop_local_offset, slide_t) + Vector3(0.0, 0.0, arc_z)
	cloth_visual.rotation_degrees = _start_rot.lerp(_start_rot + drop_local_rotation_deg, crumple_t)
	cloth_visual.scale = _start_scale.lerp(_start_scale * drop_local_scale, crumple_t)

	if t >= 1.0:
		_is_removing = false
		if hide_after_drop:
			cloth_visual.visible = false
		cloth_removed.emit()


func can_interact() -> bool:
	return is_covered and not _is_removing


func is_fully_covering() -> bool:
	return is_covered and not _is_removing


func get_prompt_text() -> String:
	return "[LMB / E] %s" % prompt_label


func interact() -> void:
	if not can_interact():
		return
	is_covered = false
	_is_removing = true
	_remove_elapsed = 0.0
	if hitbox != null:
		hitbox.disabled = true
	_set_cloth_visual_layers(1 << (pull_hide_from_mirror_layer - 1))
	if pull_audio != null and DisplayServer.get_name() != "headless":
		pull_audio.pitch_scale = randf_range(0.96, 1.04)
		pull_audio.play()
	cloth_pull_started.emit()


func set_covered_immediately(covered: bool) -> void:
	starts_covered = covered
	is_covered = covered
	_is_removing = false
	_remove_elapsed = 0.0
	if cloth_visual != null:
		cloth_visual.visible = covered
		cloth_visual.position = _start_pos
		cloth_visual.rotation_degrees = _start_rot
		cloth_visual.scale = _start_scale
	if hitbox != null:
		hitbox.disabled = not covered
	_set_cloth_visual_layers(1)


func reset_cloth() -> void:
	set_covered_immediately(true)


func _set_cloth_visual_layers(layer_mask: int) -> void:
	if cloth_visual == null:
		return
	for node in cloth_visual.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).layers = layer_mask
