class_name MirrorScareDirector
extends Node3D

signal phase_changed(phase_name: String)
signal jumpscare_triggered()

enum ScarePhase {
	COVERED = 0,
	MIRROR_STALK = 1,
	CHECKED_BEHIND = 2,
	PRE_REVEAL_ARMED = 3,
	JUMPSCARE_ACTIVE = 4,
	COMPLETE = 5,
}

@export_group("Scene References")
@export var mirror: PlanarMirror
@export var mirror_cloth: MirrorCloth
@export var agatha: GhostAgatha
@export var player: PlayerController
@export var room_lights: Array[Light3D] = []

@export_group("Beat 1 — Mirror Reflection Pose")
@export_range(0.9, 3.0, 0.05, "suffix:m") var reflection_behind_distance: float = 1.7
@export_range(-0.8, 0.8, 0.02, "suffix:m") var reflection_side_offset: float = 0.52
@export_range(0.05, 2.0, 0.05, "suffix:s") var min_mirror_gaze_seconds: float = 0.25
@export var play_subtle_breath_in_reflection: bool = true

@export_group("Beats 2 & 3 — Turn Detection")
@export_range(85.0, 165.0, 1.0, "suffix:deg") var turn_away_angle_deg: float = 112.0
@export_range(65.0, 120.0, 1.0, "suffix:deg") var pre_reveal_turn_back_deg: float = 92.0
@export_range(20.0, 75.0, 1.0, "suffix:deg") var scare_lock_angle_deg: float = 46.0

@export_group("Beat 3 — Jumpscare Impact")
@export_range(0.75, 2.2, 0.05, "suffix:m") var jumpscare_distance_from_player: float = 1.32
@export_range(0.4, 1.2, 0.05, "suffix:m") var min_distance_from_mirror: float = 0.52
@export_range(0.0, 14.0, 0.5, "suffix:deg") var camera_jolt_pitch_deg: float = 4.5
@export_range(0.0, 14.0, 0.5, "suffix:deg") var camera_jolt_roll_deg: float = 6.5
@export var flicker_room_lights: bool = true
@export_range(0.15, 1.5, 0.05, "suffix:s") var flicker_duration: float = 0.55
@export var vanish_after_scare: bool = false
@export_range(1.0, 12.0, 0.25, "suffix:s") var scare_hold_duration: float = 4.5

@export_group("Mirror Room Clamp (XZ)")
@export var floor_y: float = 0.0
@export var room_bounds_min: Vector2 = Vector2(1.85, -3.55)
@export var room_bounds_max: Vector2 = Vector2(5.92, 1.45)

var phase: ScarePhase = ScarePhase.COVERED

var _mirror_gaze_time: float = 0.0
var _scare_elapsed: float = 0.0
var _flicker_timer: float = 0.0
var _base_light_energies: Array[float] = []


func _ready() -> void:
	if mirror_cloth == null and mirror != null:
		mirror_cloth = mirror.get_node_or_null("MirrorCloth") as MirrorCloth
	for l in room_lights:
		_base_light_energies.append(l.light_energy if l != null else 0.0)
	if mirror_cloth != null and not mirror_cloth.cloth_pull_started.is_connected(_on_cloth_pull_started):
		mirror_cloth.cloth_pull_started.connect(_on_cloth_pull_started)
	if agatha != null:
		agatha.hide_ghost()
	_set_phase(ScarePhase.COVERED)


func _process(delta: float) -> void:
	_update_light_flicker(delta)
	if player == null or mirror == null or agatha == null:
		return

	var cam: Camera3D = player.camera
	if cam == null:
		return

	var cam_fwd_xz: Vector3 = _flat_dir(-cam.global_basis.z)
	var mirror_center: Vector3 = mirror.get_mirror_center_global()
	var to_mirror_xz: Vector3 = _flat_dir(mirror_center - cam.global_position)
	var angle_to_mirror_deg: float = rad_to_deg(acos(clampf(cam_fwd_xz.dot(to_mirror_xz), -1.0, 1.0)))

	match phase:
		ScarePhase.MIRROR_STALK:
			if angle_to_mirror_deg <= 68.0:
				_mirror_gaze_time += delta
			if _mirror_gaze_time >= min_mirror_gaze_seconds and angle_to_mirror_deg >= turn_away_angle_deg:
				# Player turned around to check behind them — hide reflection ghost so she isn't anywhere!
				agatha.hide_ghost()
				_set_phase(ScarePhase.CHECKED_BEHIND)

		ScarePhase.CHECKED_BEHIND:
			# Wait until the player starts turning back toward the mirror (still safely outside FOV -> zero pop-in!)
			if angle_to_mirror_deg <= pre_reveal_turn_back_deg:
				var scare_pos: Vector3 = _compute_between_player_and_mirror_pos()
				agatha.show_in_real_world(scare_pos, player.global_position)
				_set_phase(ScarePhase.PRE_REVEAL_ARMED)

		ScarePhase.PRE_REVEAL_ARMED:
			# Fire jumpscare sting & jolt the exact moment the player's eyes lock onto Agatha!
			var to_agatha_xz: Vector3 = _flat_dir(agatha.global_position - cam.global_position)
			var angle_to_agatha_deg: float = rad_to_deg(acos(clampf(cam_fwd_xz.dot(to_agatha_xz), -1.0, 1.0)))
			if angle_to_agatha_deg <= scare_lock_angle_deg or angle_to_mirror_deg <= scare_lock_angle_deg:
				_trigger_jumpscare_impact()

		ScarePhase.JUMPSCARE_ACTIVE:
			_scare_elapsed += delta
			agatha.face_world_position(player.global_position)
			if vanish_after_scare and _scare_elapsed >= scare_hold_duration:
				agatha.hide_ghost()
				_set_phase(ScarePhase.COMPLETE)


func get_phase_name() -> String:
	return String(ScarePhase.keys()[phase])


func _on_cloth_pull_started() -> void:
	if phase != ScarePhase.COVERED or player == null or mirror == null or agatha == null:
		return
	var refl_pos: Vector3 = _compute_behind_player_reflection_pos()
	agatha.show_in_mirror_only(refl_pos, mirror.get_mirror_center_global())
	if play_subtle_breath_in_reflection:
		agatha.play_reflection_breath()
	_mirror_gaze_time = 0.0
	_set_phase(ScarePhase.MIRROR_STALK)


func _compute_behind_player_reflection_pos() -> Vector3:
	var m_normal: Vector3 = _flat_dir(mirror.get_mirror_normal_global())
	var m_right: Vector3 = _flat_dir(mirror.get_mirror_right_global())
	var p_pos: Vector3 = player.global_position
	var raw_pos: Vector3 = p_pos + m_normal * reflection_behind_distance + m_right * reflection_side_offset
	return _clamp_to_room(raw_pos)


func _compute_between_player_and_mirror_pos() -> Vector3:
	var m_center: Vector3 = mirror.get_mirror_center_global()
	var m_normal: Vector3 = _flat_dir(mirror.get_mirror_normal_global())
	var m_right: Vector3 = _flat_dir(mirror.get_mirror_right_global())
	var p_flat := Vector3(player.global_position.x, floor_y, player.global_position.z)
	var m_flat := Vector3(m_center.x, floor_y, m_center.z)

	var to_mirror: Vector3 = m_flat - p_flat
	var dist_to_mirror: float = to_mirror.length()
	var dir_to_mirror: Vector3 = to_mirror.normalized() if dist_to_mirror > 0.05 else -m_normal

	# Keep Agatha strictly between the player and the mirror surface without clipping either.
	var max_dist_before_glass: float = maxf(0.45, dist_to_mirror - min_distance_from_mirror)
	var spawn_dist: float = minf(jumpscare_distance_from_player, max_dist_before_glass)
	var candidate: Vector3 = p_flat + dir_to_mirror * spawn_dist

	# Guarantee safe clearance from mirror plane even if player backed up close to the glass.
	var signed_from_mirror: float = (candidate - m_flat).dot(m_normal)
	if signed_from_mirror < min_distance_from_mirror:
		candidate += m_normal * (min_distance_from_mirror - signed_from_mirror)
	if candidate.distance_to(p_flat) < 0.78:
		candidate = m_flat + m_normal * min_distance_from_mirror + m_right * 0.42
	return _clamp_to_room(candidate)


func _trigger_jumpscare_impact() -> void:
	_scare_elapsed = 0.0
	_set_phase(ScarePhase.JUMPSCARE_ACTIVE)
	agatha.face_world_position(player.global_position)
	agatha.play_jumpscare_sting()
	if player != null and (camera_jolt_pitch_deg > 0.01 or camera_jolt_roll_deg > 0.01):
		player.apply_camera_jolt(camera_jolt_pitch_deg, camera_jolt_roll_deg)
	if flicker_room_lights:
		_flicker_timer = flicker_duration
	jumpscare_triggered.emit()


func _update_light_flicker(delta: float) -> void:
	if _flicker_timer <= 0.0:
		return
	_flicker_timer = maxf(0.0, _flicker_timer - delta)
	var frac: float = _flicker_timer / maxf(0.05, flicker_duration)
	var pulse: float = 1.0 if _flicker_timer <= 0.0 else (0.18 if fmod(frac * 11.0, 1.0) < 0.42 else 1.25)
	for i in range(room_lights.size()):
		if room_lights[i] != null:
			room_lights[i].light_energy = _base_light_energies[i] * pulse


func _clamp_to_room(pos: Vector3) -> Vector3:
	return Vector3(
		clampf(pos.x, room_bounds_min.x, room_bounds_max.x),
		floor_y,
		clampf(pos.z, room_bounds_min.y, room_bounds_max.y)
	)


func _flat_dir(v: Vector3) -> Vector3:
	var f := Vector3(v.x, 0.0, v.z)
	return f.normalized() if f.length_squared() > 0.00001 else Vector3(0.0, 0.0, -1.0)


func _set_phase(new_phase: ScarePhase) -> void:
	phase = new_phase
	phase_changed.emit(get_phase_name())
