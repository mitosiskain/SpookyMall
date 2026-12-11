class_name PlayerVisualRig
extends Node3D

@export_group("Mirror Continuity & Layers")
## Visual layer for the full player body (layer 2 = visible in all PlanarMirrors, hidden from own 1st-person camera).
@export_range(1, 20, 1) var mirror_body_visual_layer: int = 2
@export var cast_body_shadow: bool = true
@export_range(-0.3, 0.3, 0.01, "suffix:m") var back_offset_z: float = 0.08
@export_range(-0.6, 0.0, 0.02, "suffix:m") var crouch_drop_y: float = -0.36

@export_group("Animations")
@export var idle_anim: String = "UAL_Idle"
@export var walk_anim: String = "UAL_Walk"
@export var sprint_anim: String = "UAL_Jog_Fwd"
@export_range(0.1, 2.0, 0.05, "suffix:m/s") var walk_speed_threshold: float = 0.35
@export_range(2.5, 9.0, 0.1, "suffix:m/s") var sprint_speed_threshold: float = 5.4

@export_group("Head Pitch Look")
@export var sync_head_pitch: bool = true
@export_range(0.0, 1.0, 0.05) var head_pitch_weight: float = 0.45
@export_range(5.0, 50.0, 1.0, "suffix:deg") var max_head_pitch_deg: float = 28.0

@export_group("Scene References")
@export var player_body: PlayerController

var _anim_player: AnimationPlayer = null
var _skeleton: Skeleton3D = null
var _head_bone_idx: int = -1
var _neck_bone_idx: int = -1
var _head_rest_rot: Quaternion = Quaternion.IDENTITY
var _neck_rest_rot: Quaternion = Quaternion.IDENTITY
var _base_pos: Vector3 = Vector3.ZERO


func _ready() -> void:
	# Run after child AnimationPlayer (priority 0) so additive head pitch never gets overwritten or accumulated.
	process_priority = 5
	if player_body == null:
		player_body = get_parent() as PlayerController
	_base_pos = position
	position = Vector3(_base_pos.x, _base_pos.y, _base_pos.z + back_offset_z)

	_apply_mirror_body_layers()
	_setup_animations_and_skeleton()


func _process(delta: float) -> void:
	if player_body == null:
		return

	var target_y: float = _base_pos.y + (crouch_drop_y if player_body.is_crouching() else 0.0)
	position.y = lerpf(position.y, target_y, clampf(delta * 10.0, 0.0, 1.0))

	_update_locomotion_animation()
	_update_head_pitch()


func _apply_mirror_body_layers() -> void:
	var mask: int = 1 << (mirror_body_visual_layer - 1)
	var shadow_mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_body_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for node in find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi != null:
			mi.layers = mask
			mi.cast_shadow = shadow_mode


func _setup_animations_and_skeleton() -> void:
	_anim_player = find_child("AnimationPlayer", true, false) as AnimationPlayer
	_skeleton = find_child("Skeleton3D", true, false) as Skeleton3D
	if _skeleton != null:
		_head_bone_idx = _skeleton.find_bone("head.x")
		_neck_bone_idx = _skeleton.find_bone("neck.x")
		if _head_bone_idx >= 0:
			_head_rest_rot = _skeleton.get_bone_rest(_head_bone_idx).basis.get_rotation_quaternion()
		if _neck_bone_idx >= 0:
			_neck_rest_rot = _skeleton.get_bone_rest(_neck_bone_idx).basis.get_rotation_quaternion()

	if _anim_player == null:
		return
	for desired in [idle_anim, walk_anim, sprint_anim]:
		var resolved: String = _resolve_anim(desired)
		if resolved != "":
			var anim: Animation = _anim_player.get_animation(resolved)
			if anim != null:
				anim.loop_mode = Animation.LOOP_LINEAR
	var start_idle: String = _resolve_anim(idle_anim)
	if start_idle != "":
		_anim_player.play(start_idle)


func _update_locomotion_animation() -> void:
	if _anim_player == null:
		return
	var h_spd: float = Vector2(player_body.velocity.x, player_body.velocity.z).length()
	var want: String = idle_anim
	var play_speed: float = 1.0
	if h_spd >= sprint_speed_threshold:
		want = sprint_anim
		play_speed = clampf(h_spd / 6.2, 0.85, 1.35)
	elif h_spd >= walk_speed_threshold:
		want = walk_anim
		play_speed = clampf(h_spd / 2.8, 0.7, 1.45)

	var resolved: String = _resolve_anim(want)
	if resolved != "" and _anim_player.current_animation != resolved:
		_anim_player.play(resolved, 0.18, play_speed)
	elif resolved != "":
		_anim_player.speed_scale = play_speed


func _update_head_pitch() -> void:
	if not sync_head_pitch or _skeleton == null or player_body.head_pivot == null:
		return
	var pitch_deg: float = clampf(player_body.head_pivot.rotation_degrees.x * head_pitch_weight, -max_head_pitch_deg, max_head_pitch_deg)
	var pitch_rad: float = deg_to_rad(-pitch_deg)
	var animating: bool = _anim_player != null and _anim_player.is_playing()
	if _neck_bone_idx >= 0:
		var base_n: Quaternion = _skeleton.get_bone_pose_rotation(_neck_bone_idx) if animating else _neck_rest_rot
		_skeleton.set_bone_pose_rotation(_neck_bone_idx, base_n * Quaternion(Vector3.RIGHT, pitch_rad * 0.4))
	if _head_bone_idx >= 0:
		var base_h: Quaternion = _skeleton.get_bone_pose_rotation(_head_bone_idx) if animating else _head_rest_rot
		_skeleton.set_bone_pose_rotation(_head_bone_idx, base_h * Quaternion(Vector3.RIGHT, pitch_rad * 0.6))


func _resolve_anim(desired: String) -> String:
	if _anim_player == null or desired == "":
		return ""
	if _anim_player.has_animation(desired):
		return desired
	var low: String = desired.to_lower()
	var stripped: String = low
	if stripped.ends_with("_loop"):
		stripped = stripped.left(stripped.length() - 5)
	elif stripped.ends_with("-loop"):
		stripped = stripped.left(stripped.length() - 5)
	for a_name: String in _anim_player.get_animation_list():
		if a_name.to_lower() == stripped:
			return a_name
	for a_name: String in _anim_player.get_animation_list():
		var al: String = a_name.to_lower()
		if al.contains(stripped) or (stripped != "" and stripped.contains(al)):
			return a_name
	return ""
