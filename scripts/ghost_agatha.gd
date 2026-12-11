class_name GhostAgatha
extends Node3D

@export_group("Animations")
@export var reflection_pose_anim: String = "HandsBehindBack"
@export var jumpscare_anim: String = "Hello"
@export_range(0.5, 2.5, 0.05) var jumpscare_anim_speed: float = 1.15

@export_group("Visual Layers")
@export_range(1, 20, 1) var mirror_only_visual_layer: int = 2
@export_range(1, 20, 1) var real_world_visual_layer: int = 1

@onready var model_root: Node3D = $AgathaModel
@onready var breath_audio: AudioStreamPlayer3D = get_node_or_null("BreathAudio") as AudioStreamPlayer3D
@onready var stinger_audio: AudioStreamPlayer3D = get_node_or_null("StingerAudio") as AudioStreamPlayer3D
@onready var chuckle_audio: AudioStreamPlayer3D = get_node_or_null("ChuckleAudio") as AudioStreamPlayer3D

var _anim_player: AnimationPlayer = null
var _meshes: Array[MeshInstance3D] = []


func _ready() -> void:
	_anim_player = find_child("AnimationPlayer", true, false) as AnimationPlayer
	for node in find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi != null:
			_meshes.append(mi)
	_configure_animation_loops()
	hide_ghost()


func hide_ghost() -> void:
	visible = false
	if _anim_player != null:
		_anim_player.stop()
	_stop_all_audio()


func show_in_mirror_only(world_pos: Vector3, face_world_pos: Vector3) -> void:
	global_position = world_pos
	face_world_position(face_world_pos)
	_apply_mesh_visibility_layers(1 << (mirror_only_visual_layer - 1), GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	visible = true
	play_reflection_pose()


func show_in_real_world(world_pos: Vector3, face_world_pos: Vector3) -> void:
	global_position = world_pos
	face_world_position(face_world_pos)
	_apply_mesh_visibility_layers(1 << (real_world_visual_layer - 1), GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	visible = true
	play_jumpscare_anim()


func face_world_position(target_world: Vector3) -> void:
	var flat_target := Vector3(target_world.x, global_position.y, target_world.z)
	if global_position.distance_squared_to(flat_target) > 0.0004:
		look_at(flat_target, Vector3.UP)


func play_reflection_pose() -> void:
	if _anim_player == null:
		return
	var anim_name: String = _resolve_animation_name(reflection_pose_anim)
	if anim_name != "":
		_anim_player.play(anim_name, 0.0, 0.0)
		_anim_player.seek(0.0, true)


func play_jumpscare_anim() -> void:
	if _anim_player == null:
		return
	var anim_name: String = _resolve_animation_name(jumpscare_anim)
	if anim_name != "":
		_anim_player.play(anim_name, 0.0, jumpscare_anim_speed)


func play_reflection_breath() -> void:
	if breath_audio != null and DisplayServer.get_name() != "headless":
		breath_audio.pitch_scale = 0.88
		breath_audio.play()


func play_jumpscare_sting() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if stinger_audio != null:
		stinger_audio.pitch_scale = 1.0
		stinger_audio.play()
	if chuckle_audio != null:
		chuckle_audio.pitch_scale = 1.24
		chuckle_audio.play()


func get_available_animations() -> PackedStringArray:
	return _anim_player.get_animation_list() if _anim_player != null else PackedStringArray()


func _configure_animation_loops() -> void:
	if _anim_player == null:
		return
	var scare_name: String = _resolve_animation_name(jumpscare_anim)
	if scare_name != "":
		var anim: Animation = _anim_player.get_animation(scare_name)
		if anim != null:
			anim.loop_mode = Animation.LOOP_LINEAR
	var pose_name: String = _resolve_animation_name(reflection_pose_anim)
	if pose_name != "":
		var pose_anim: Animation = _anim_player.get_animation(pose_name)
		if pose_anim != null:
			pose_anim.loop_mode = Animation.LOOP_NONE


func _resolve_animation_name(desired: String) -> String:
	if _anim_player == null or desired == "":
		return ""
	if _anim_player.has_animation(desired):
		return desired
	var lower_target: String = desired.to_lower()
	for anim_name: String in _anim_player.get_animation_list():
		if anim_name.to_lower().contains(lower_target):
			return anim_name
	return ""


func _apply_mesh_visibility_layers(layer_mask: int, shadow_mode: GeometryInstance3D.ShadowCastingSetting) -> void:
	for mi in _meshes:
		if is_instance_valid(mi):
			mi.layers = layer_mask
			mi.cast_shadow = shadow_mode


func _stop_all_audio() -> void:
	for player_node in [breath_audio, stinger_audio, chuckle_audio]:
		if player_node != null and player_node.playing:
			player_node.stop()
