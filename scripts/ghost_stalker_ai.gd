class_name GhostStalkerAI
extends CharacterBody3D

enum State { SHADOW_PATROL, AMBIENT_HIDE_WAIT, AMBIENT_SABOTAGE_LIGHT, AMBIENT_THROW_PROP, WAKE_PAUSE, INVESTIGATE_LAST_KNOWN, FLANK_TO_REAR, CREEP_BEHIND, LOOM_BEHIND, SPOTTED_LINGER, DART_TO_COVER }
enum DoorMode { PHASE_UNLOCKED = 0, BLOCKED_ALWAYS = 1 }

@export_group("Identity & Light-Anger Cycle")
@export var ghost_name: String = "Aisle Mannequin Stalker"
@export_range(0.0, 100.0, 1.0) var starting_anger: float = 0.0
@export_range(0.1, 3.0, 0.05) var aggression_gain_scale: float = 1.0
@export_range(10.0, 85.0, 1.0) var stalk_anger_threshold: float = 46.0
@export_range(25.0, 100.0, 1.0) var attack_anger_threshold: float = 68.0
@export_range(0.0, 60.0, 1.0) var light_switch_on_anger: float = 18.0
@export_range(0.0, 10.0, 0.1, "suffix:/s") var lit_hallway_anger_per_sec: float = 1.8
@export_range(0.0, 10.0, 0.05, "suffix:/s") var anger_decay_per_sec: float = 0.80
@export_range(0.0, 10.0, 0.05, "suffix:/s") var dark_calm_decay_bonus: float = 1.40
@export_range(0.0, 60.0, 1.0) var post_scare_anger_drop: float = 24.0
@export_range(0.0, 60.0, 1.0) var post_attack_anger_drop: float = 38.0
@export_group("Perception, Footsteps & Avoidance")
@export_range(4.0, 26.0, 0.5, "suffix:m") var walk_hearing_radius: float = 11.5
@export_range(8.0, 38.0, 0.5, "suffix:m") var sprint_hearing_radius: float = 20.0
@export_range(1.5, 8.0, 0.1, "suffix:m") var dark_vision_range: float = 3.5
@export_range(4.0, 35.0, 0.5, "suffix:s") var last_known_memory_seconds: float = 16.0
@export_range(6.0, 28.0, 0.5, "suffix:m") var avoid_player_radius: float = 15.0
@export_range(3.0, 16.0, 0.5, "suffix:m") var proximity_wake_distance: float = 6.8
@export_range(0.15, 2.5, 0.05, "suffix:s") var proximity_wake_pause_seconds: float = 0.85
@export_range(7.0, 22.0, 0.5, "suffix:m") var investigate_handoff_distance: float = 12.5
@export_group("Calm Hiding, Lights & Mischief")
@export_range(0.0, 3.0, 0.05) var desire_hide_and_wait: float = 0.90
@export_range(0.0, 3.0, 0.05) var desire_turn_off_lights: float = 1.15
@export_range(0.0, 3.0, 0.05) var desire_throw_and_noise: float = 1.15
@export_range(1, 5, 1) var circle_sabotage_min_lights: int = 2
@export_range(2.0, 14.0, 0.5, "suffix:s") var hide_wait_min_seconds: float = 3.5
@export_range(3.0, 20.0, 0.5, "suffix:s") var hide_wait_max_seconds: float = 6.5
@export_range(3.5, 14.0, 0.25, "suffix:m/s") var prop_fling_speed: float = 7.4
@export_group("Light, Visibility & Spotted Linger")
@export_range(0.05, 2.5, 0.02) var lit_visibility_threshold: float = 0.36
@export_range(0.4, 4.0, 0.05) var bright_flashlight_threshold: float = 1.10
@export_range(5.0, 35.0, 0.5, "suffix:m") var max_lit_spot_range: float = 24.0
@export_range(1.2, 6.0, 0.1, "suffix:m") var dark_close_spot_range: float = 2.7
@export_range(0.0, 25.0, 1.0, "suffix:deg") var player_fov_margin_degrees: float = 6.0
@export_range(0.15, 3.0, 0.05, "suffix:s") var spotted_linger_seconds: float = 0.88
@export_range(0.15, 2.5, 0.05, "suffix:s") var flashlight_linger_seconds: float = 0.62
@export_group("Sneaking, Looming & Soft Audio Cue")
@export_range(3.0, 14.0, 0.25, "suffix:m") var flank_ring_radius: float = 6.5
@export_range(-0.8, 0.2, 0.02) var rear_blindspot_dot: float = -0.18
@export_range(4.0, 18.0, 0.5, "suffix:m") var creep_enter_distance: float = 10.5
@export_range(1.4, 3.5, 0.05, "suffix:m") var loom_trigger_distance: float = 2.15
@export_range(1.1, 2.5, 0.05, "suffix:m") var loom_stand_distance: float = 1.50
@export_range(0.05, 1.5, 0.05, "suffix:s") var loom_cue_delay: float = 0.32
@export_range(1.2, 8.0, 0.2, "suffix:s") var loom_max_seconds: float = 3.8
@export_range(5.0, 25.0, 0.5, "suffix:s") var stalk_bout_seconds: float = 12.0
@export_range(1.0, 10.0, 0.25, "suffix:s") var cover_cooldown_seconds: float = 2.8
@export_group("Movement, Camera Flash & Strike")
@export_range(0.8, 6.0, 0.1, "suffix:m/s") var patrol_speed: float = 2.6
@export_range(1.2, 6.5, 0.1, "suffix:m/s") var mischief_walk_speed: float = 3.9
@export_range(2.0, 9.0, 0.1, "suffix:m/s") var flank_sneak_speed: float = 4.6
@export_range(2.5, 9.5, 0.1, "suffix:m/s") var creep_speed: float = 5.2
@export_range(3.5, 11.0, 0.1, "suffix:m/s") var dart_cover_speed: float = 6.8
@export var door_mode: DoorMode = DoorMode.PHASE_UNLOCKED
@export var can_open_doors_after_banging: bool = false
@export_range(0.3, 6.0, 0.1, "suffix:s") var door_bang_open_delay: float = 1.6
@export var camera_flash_forces_flee: bool = true
@export_range(0.0, 100.0, 1.0) var camera_flash_anger: float = 36.0
@export_range(0.0, 100.0, 1.0) var camera_no_flash_anger: float = 4.0
@export_range(3.0, 30.0, 0.5, "suffix:m") var camera_flash_max_range: float = 18.0
@export_range(0.0, 100.0, 1.0) var prop_throw_near_anger: float = 26.0
@export_range(0.0, 100.0, 1.0) var prop_direct_hit_anger: float = 48.0
@export_range(2.0, 25.0, 0.5, "suffix:m") var prop_hearing_radius: float = 12.0
@export_range(2.0, 16.0, 0.5, "suffix:m/s") var hit_knockback_speed: float = 8.4
@export_range(0.0, 6.0, 0.2, "suffix:m/s") var hit_upward_boost: float = 2.1

@onready var navigator: GhostNavigator = $NavigationAgent3D
@onready var visual_rig: GhostVisualRig = $VisualPivot
@onready var prop_hit_area: Area3D = get_node_or_null("PropHitArea") as Area3D
var anger: float = 0.0; var current_state: State = State.SHADOW_PATROL; var last_illumination: float = 0.0
var _patrol_idx: int = -1; var _target_pos: Vector3 = Vector3.ZERO; var _step_goal: Vector3 = Vector3.ZERO; var _tail_goal: Vector3 = Vector3.ZERO
var _state_timer: float = 0.0; var _replan_timer: float = 0.0; var _bout_timer: float = 0.0; var _circle_timer: float = 0.0; var _light_cache_timer: float = 0.0
var _has_last_known: bool = false; var _direct_sense: bool = false; var _last_known_age: float = 99.0; var _sabotage_streak: int = 0
var _last_known_pos: Vector3 = Vector3.ZERO; var _last_known_look: Vector3 = Vector3.FORWARD; var _known_travel_dir: Vector3 = Vector3.FORWARD
var _perceived_player: PlayerController = null; var _scene_lights: Array[Light3D] = []; var _bound_switches: Dictionary = {}
var _target_switch: WallSwitch = null; var _target_prop: GrabbableProp = null; var _last_flung_prop: GrabbableProp = null
var _cue_played: bool = false; var _prop_flung_done: bool = false; var _flash_bolt_pending: bool = false

func _ready() -> void:
	add_to_group("ghost_entities"); anger = starting_anger; navigator.setup_for_body(self)
	if prop_hit_area and not prop_hit_area.body_entered.is_connected(_on_prop_area_entered): prop_hit_area.body_entered.connect(_on_prop_area_entered)
	call_deferred("_refresh_light_cache"); call_deferred("_advance_patrol")
func is_angry() -> bool: return anger >= stalk_anger_threshold
func has_player_memory() -> bool: return _has_last_known
func get_last_known_player_pos() -> Vector3: return _last_known_pos
func get_known_travel_dir() -> Vector3: return _known_travel_dir
func add_anger(raw_amount: float) -> void:
	if raw_amount > 0.0: anger = clampf(anger + raw_amount * aggression_gain_scale, 0.0, 100.0)
func _physics_process(delta: float) -> void:
	navigator.tick_timers(delta)
	if visual_rig: visual_rig.update_presentation(delta, Vector2(velocity.x, velocity.z).length(), 2 if is_angry() else 0, false)
	if NavigationServer3D.map_get_iteration_id(navigator.get_navigation_map()) == 0: return
	_light_cache_timer -= delta; if _light_cache_timer <= 0.0: _refresh_light_cache()
	anger = GhostAmbientMischief.step_light_anger(anger, aggression_gain_scale, get_tree(), lit_hallway_anger_per_sec, anger_decay_per_sec, dark_calm_decay_bonus, delta)
	var players: Array[PlayerController] = GhostStealthSense.get_active_players(get_tree())
	if _flash_bolt_pending:
		_flash_bolt_pending = false; if visual_rig: visual_rig.play_moan(1.26)
		_enter_state(State.DART_TO_COVER, players); return
	_tick_state(delta, players)
func on_camera_shot(shot_cam: Camera3D, used_flash: bool, cam_flash_range: float, cam_flash_angle: float, extra_exclude: Array[RID] = []) -> void:
	if not GhostStealthSense.is_hit_by_camera_shot(get_world_3d().direct_space_state, global_position, get_rid(), shot_cam, used_flash, minf(camera_flash_max_range, cam_flash_range) if used_flash else max_lit_spot_range, cam_flash_angle, extra_exclude): return
	add_anger(camera_flash_anger if used_flash else camera_no_flash_anger)
	_record_last_known(shot_cam.global_position, -Vector3(shot_cam.global_basis.z.x, 0.0, shot_cam.global_basis.z.z).normalized(), true)
	if used_flash and camera_flash_forces_flee: _flash_bolt_pending = true
func on_thrown_prop_impact(impact_pos: Vector3, direct_hit: bool) -> void:
	var dist: float = global_position.distance_to(impact_pos)
	if not direct_hit and dist > prop_hearing_radius: return
	add_anger((prop_direct_hit_anger if direct_hit else prop_throw_near_anger) * (1.0 if direct_hit else lerpf(1.0, 0.45, clampf(dist / maxf(1.0, prop_hearing_radius), 0.0, 1.0))))
	if not _direct_sense: _record_last_known(impact_pos, _last_known_look, false)
	if visual_rig: visual_rig.play_moan(1.18 if direct_hit else 1.02)
	_enter_state(State.DART_TO_COVER, GhostStealthSense.get_active_players(get_tree()))
func _on_wall_switch_toggled(new_state: bool, by_ghost: bool, sw: WallSwitch) -> void:
	var res: Dictionary = GhostAmbientMischief.evaluate_switch_alert(new_state, by_ghost, sw, global_position, sprint_hearing_radius)
	if not bool(res["valid"]): return
	_record_last_known(Vector3(res["pos"]), Vector3(res["look"]), false)
	if bool(res["turned_on"]):
		add_anger(light_switch_on_anger)
		if (is_angry() or GhostAmbientMischief.count_active_light_switches(get_tree()) >= circle_sabotage_min_lights) and current_state in [State.SHADOW_PATROL, State.AMBIENT_HIDE_WAIT, State.AMBIENT_THROW_PROP]:
			_choose_next_action(GhostStealthSense.get_active_players(get_tree()))
func _record_last_known(world_pos: Vector3, look_dir: Vector3, direct: bool, player_vel: Vector3 = Vector3.ZERO) -> void:
	var nav_map: RID = navigator.get_navigation_map(); var snapped: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, world_pos) if nav_map.is_valid() else world_pos
	_known_travel_dir = GhostCircleRouter.update_travel_dir(_known_travel_dir, _last_known_pos, _has_last_known, snapped, player_vel, look_dir); _last_known_pos = snapped
	if look_dir.length_squared() > 0.001: _last_known_look = look_dir.normalized()
	_has_last_known = true; _last_known_age = 0.0; _direct_sense = direct
func _update_perception(delta: float, players: Array[PlayerController], space: PhysicsDirectSpaceState3D) -> void:
	var stim: Dictionary = GhostStealthSense.sense_player_stimulus(players, space, navigator.get_navigation_map(), global_position, get_rid(), get_world_3d().environment, _scene_lights, lit_visibility_threshold, max_lit_spot_range, dark_vision_range, walk_hearing_radius, sprint_hearing_radius)
	if bool(stim["detected"]):
		_perceived_player = stim["player"] as PlayerController
		_record_last_known(Vector3(stim["pos"]), GhostStealthSense.resolve_stimulus_look(stim, _last_known_look), bool(stim["direct"]), _perceived_player.velocity if _perceived_player != null else Vector3.ZERO)
	else:
		_direct_sense = false
		if _has_last_known: _last_known_age += delta; if _last_known_age >= last_known_memory_seconds: _has_last_known = false; _perceived_player = null
func _enter_state(next: State, players: Array[PlayerController]) -> void:
	current_state = next; _state_timer = 0.0; _replan_timer = 0.0; _circle_timer = 0.0; _step_goal = _target_pos
	if next in [State.INVESTIGATE_LAST_KNOWN, State.FLANK_TO_REAR, State.CREEP_BEHIND, State.DART_TO_COVER]: _sabotage_streak = 0
	match next:
		State.SHADOW_PATROL: _advance_patrol()
		State.AMBIENT_HIDE_WAIT: _state_timer = randf_range(2.0, 3.4) if is_angry() else randf_range(hide_wait_min_seconds, maxf(hide_wait_min_seconds, hide_wait_max_seconds)); _replan_timer = 22.0
		State.AMBIENT_SABOTAGE_LIGHT: _replan_timer = 28.0
		State.AMBIENT_THROW_PROP: _prop_flung_done = false; _replan_timer = 24.0
		State.WAKE_PAUSE: velocity.x = 0.0; velocity.z = 0.0; _state_timer = proximity_wake_pause_seconds
		State.INVESTIGATE_LAST_KNOWN: _target_pos = _last_known_pos; _state_timer = 2.4; _replan_timer = 24.0
		State.FLANK_TO_REAR: _bout_timer = stalk_bout_seconds; _pick_flank(players)
		State.CREEP_BEHIND: _tail_goal = _last_known_pos - _last_known_look * loom_stand_distance; _state_timer = 1.1
		State.LOOM_BEHIND: _cue_played = false; _state_timer = loom_max_seconds
		State.SPOTTED_LINGER: velocity.x = 0.0; velocity.z = 0.0; _state_timer = flashlight_linger_seconds if last_illumination >= bright_flashlight_threshold else spotted_linger_seconds
		State.DART_TO_COVER:
			_target_pos = GhostStealthSense.pick_dark_cover_escape(get_tree(), get_world_3d().direct_space_state, global_position, players, [get_rid()], get_world_3d().environment, _scene_lights, lit_visibility_threshold, _last_known_pos, _has_last_known, _known_travel_dir, _last_known_look); _state_timer = cover_cooldown_seconds; _replan_timer = 16.0
func _tick_state(delta: float, players: Array[PlayerController]) -> void:
	if players.is_empty():
		if current_state != State.SHADOW_PATROL: _enter_state(State.SHADOW_PATROL, players)
		if _move(delta, _target_pos, patrol_speed): _advance_patrol()
		return
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state; var excl: Array[RID] = [get_rid()]
	for p: PlayerController in players: excl.append(p.get_rid())
	_update_perception(delta, players, space)
	last_illumination = GhostStealthSense.sample_illumination(get_world_3d().environment, _scene_lights, space, global_position + Vector3(0.0, 1.18, 0.0), excl)
	var sight: Dictionary = GhostStealthSense.evaluate_player_sight(players, space, global_position, [get_rid()], player_fov_margin_degrees, max_lit_spot_range)
	var watched: bool = bool(sight["watched"]); var watch_dist: float = float(sight["min_dist"])
	var real_p: PlayerController = GhostStealthSense.pick_closest_player(players, global_position)
	var actor: PlayerController = (sight["watcher"] as PlayerController) if sight["watcher"] != null else real_p
	var exposed: bool = watched and (last_illumination >= lit_visibility_threshold or watch_dist <= dark_close_spot_range)
	var real_dist: float = Vector2(global_position.x - real_p.global_position.x, global_position.z - real_p.global_position.z).length()
	var sensed_dist: float = Vector2(global_position.x - _last_known_pos.x, global_position.z - _last_known_pos.z).length() if _has_last_known else INF
	var known_dot: float = _last_known_look.dot(Vector3(global_position.x - _last_known_pos.x, 0.0, global_position.z - _last_known_pos.z) / maxf(0.001, sensed_dist)) if _has_last_known else 1.0
	match current_state:
		State.SHADOW_PATROL: _choose_next_action(players)
		State.AMBIENT_HIDE_WAIT:
			if _check_ambient_interrupt(exposed, watch_dist, sensed_dist, actor, players): return
			if is_angry() and _has_last_known: _choose_next_action(players); return
			_replan_timer -= delta
			if _move_circling(delta, _target_pos, patrol_speed, players):
				navigator.stop_horizontal(self, delta); _state_timer -= delta; if _state_timer <= 0.0: _choose_next_action(players)
			elif _replan_timer <= 0.0: _choose_next_action(players)
		State.AMBIENT_SABOTAGE_LIGHT:
			if _check_ambient_interrupt(exposed, watch_dist, sensed_dist, actor, players): return
			_replan_timer -= delta
			var sr: int = GhostAmbientMischief.tick_sabotage_step(self, navigator, visual_rig, _target_pos, _target_switch, _move_circling(delta, _target_pos, flank_sneak_speed if is_angry() else mischief_walk_speed, players), watched, _replan_timer)
			if sr == 2: _enter_state(State.DART_TO_COVER, players)
			elif sr == 1: _target_switch = null; _choose_next_action(players)
		State.AMBIENT_THROW_PROP:
			if _check_ambient_interrupt(exposed, watch_dist, sensed_dist, actor, players): return
			if _prop_flung_done:
				navigator.stop_horizontal(self, delta); _state_timer -= delta; if _state_timer <= 0.0: _choose_next_action(players)
				return
			_replan_timer -= delta
			var tr: int = GhostAmbientMischief.tick_throw_step(get_tree(), self, navigator, visual_rig, _target_pos, _target_prop, space, prop_fling_speed, _move_circling(delta, _target_pos, mischief_walk_speed, players), watched, _replan_timer)
			if tr == 2: _enter_state(State.DART_TO_COVER, players)
			elif tr == 3: _last_flung_prop = _target_prop; _target_prop = null; _prop_flung_done = true; _state_timer = 0.85
			elif tr == 1: _target_prop = null; _choose_next_action(players)
		State.WAKE_PAUSE:
			velocity.x = 0.0; velocity.z = 0.0; move_and_slide()
			if _handle_exposed(exposed, watch_dist, actor, players, 0.25): return
			_state_timer -= delta; if _state_timer <= 0.0:
				_enter_state((State.CREEP_BEHIND if (sensed_dist <= creep_enter_distance and known_dot <= rear_blindspot_dot and not watched) else State.FLANK_TO_REAR) if is_angry() else State.DART_TO_COVER, players)
		State.INVESTIGATE_LAST_KNOWN:
			if _handle_exposed(exposed, watch_dist, actor, players, 0.25): return
			if not is_angry() or not _has_last_known: _choose_next_action(players); return
			if _direct_sense or (sensed_dist <= investigate_handoff_distance and _last_known_age < 3.5): _enter_state(State.FLANK_TO_REAR, players); return
			_target_pos = GhostCircleRouter.compute_trail_goal(navigator.get_navigation_map(), _last_known_pos, _known_travel_dir); _replan_timer -= delta
			if _move_circling(delta, _target_pos, flank_sneak_speed, players):
				navigator.stop_horizontal(self, delta); _state_timer -= delta; if _state_timer <= 0.0: _has_last_known = false; _choose_next_action(players)
			elif _replan_timer <= 0.0: _has_last_known = false; _choose_next_action(players)
		State.FLANK_TO_REAR:
			if _handle_exposed(exposed, watch_dist, actor, players, 0.25): return
			if not is_angry() or not _has_last_known: _choose_next_action(players); return
			if sensed_dist <= creep_enter_distance and known_dot <= rear_blindspot_dot and not watched: _enter_state(State.CREEP_BEHIND, players); return
			_bout_timer -= delta; _replan_timer -= delta
			if _bout_timer <= 0.0: _choose_next_action(players); return
			if _move_circling(delta, _target_pos, flank_sneak_speed, players) or _replan_timer <= 0.0: _pick_flank(players)
		State.CREEP_BEHIND:
			if _handle_exposed(exposed, watch_dist, actor, players, 0.35): return
			if not is_angry() or not _has_last_known: _choose_next_action(players); return
			if _direct_sense and known_dot > 0.18 and sensed_dist > 2.4: _enter_state(State.FLANK_TO_REAR, players); return
			var want_tail: Vector3 = _last_known_pos - _last_known_look * loom_stand_distance
			if navigator.get_navigation_map().is_valid(): want_tail = NavigationServer3D.map_get_closest_point(navigator.get_navigation_map(), want_tail)
			_tail_goal = _tail_goal.lerp(want_tail, clampf(delta * 7.5, 0.0, 1.0))
			var arrived_tail: bool = _move(delta, _tail_goal, lerpf(1.7, creep_speed, clampf((sensed_dist - loom_stand_distance) / 1.6, 0.0, 1.0)))
			if real_dist <= loom_trigger_distance and _has_los(real_p): _enter_state(State.LOOM_BEHIND, players)
			elif arrived_tail and not _direct_sense:
				_state_timer -= delta; if _state_timer <= 0.0: _has_last_known = false; _choose_next_action(players)
		State.LOOM_BEHIND:
			_state_timer -= delta; var real_look: Vector3 = GhostStealthSense.get_player_look_flat(real_p)
			var real_dot: float = real_look.dot(Vector3(global_position.x - real_p.global_position.x, 0.0, global_position.z - real_p.global_position.z) / maxf(0.001, real_dist))
			if not _cue_played and (loom_max_seconds - _state_timer) >= loom_cue_delay: _cue_played = true; if visual_rig: visual_rig.play_breath_cue(0.78)
			if watched or real_dot >= 0.30 or real_dist <= 0.72: _trigger_close_encounter(actor, players)
			elif real_dist > loom_trigger_distance + 1.9: _enter_state(State.FLANK_TO_REAR, players)
			elif _state_timer <= 0.0:
				if real_dist <= 2.45 and _has_los(real_p): _trigger_close_encounter(real_p, players)
				else: _enter_state(State.DART_TO_COVER, players)
			elif real_dist > loom_stand_distance + 0.22: _move(delta, real_p.global_position - real_look * loom_stand_distance, 2.2)
			else: navigator.stop_horizontal(self, delta); navigator.face_towards(self, real_p.global_position, delta * 9.0)
		State.SPOTTED_LINGER:
			velocity.x = 0.0; velocity.z = 0.0; move_and_slide(); _state_timer -= delta
			if real_dist <= 1.55 and _has_los(real_p): _trigger_close_encounter(real_p, players)
			elif _state_timer <= 0.0:
				if visual_rig: visual_rig.play_moan(1.32)
				_enter_state(State.DART_TO_COVER, players)
		State.DART_TO_COVER:
			_replan_timer -= delta; var in_cov: bool = _move_circling(delta, _target_pos, dart_cover_speed, players)
			if in_cov: _state_timer -= delta; if _has_last_known: navigator.face_towards(self, _last_known_pos, delta * 6.0)
			if in_cov and exposed and watch_dist < 5.0 and _state_timer < cover_cooldown_seconds - 0.5: _enter_state(State.DART_TO_COVER, players)
			elif (in_cov and _state_timer <= 0.0) or (not in_cov and _replan_timer <= 0.0): _choose_next_action(players)
func _check_ambient_interrupt(exposed: bool, watch_dist: float, sensed_dist: float, actor: PlayerController, players: Array[PlayerController]) -> bool:
	if _handle_exposed(exposed, watch_dist, actor, players, 0.25): return true
	var code: int = GhostAmbientMischief.check_ambient_sound_interrupt(_has_last_known, _last_known_age, current_state == State.AMBIENT_SABOTAGE_LIGHT, _direct_sense, sensed_dist, creep_enter_distance, is_angry(), proximity_wake_distance)
	if code == 1: _enter_state(State.WAKE_PAUSE, players); return true
	if code == 2: _enter_state(State.FLANK_TO_REAR, players); return true
	if code == 3: _choose_next_action(players); return true
	return false
func _handle_exposed(exposed: bool, watch_dist: float, actor: PlayerController, players: Array[PlayerController], pad: float) -> bool:
	if not exposed: return false
	if watch_dist <= loom_trigger_distance + pad: _trigger_close_encounter(actor, players)
	else: _enter_state(State.SPOTTED_LINGER, players)
	return true
func _choose_next_action(players: Array[PlayerController]) -> void:
	var nav_map: RID = navigator.get_navigation_map(); var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var d: float = Vector2(global_position.x - _last_known_pos.x, global_position.z - _last_known_pos.z).length() if _has_last_known else INF
	var angry_sw: Dictionary = GhostAmbientMischief.try_angry_trail_sabotage(is_angry(), _has_last_known, _direct_sense, d, creep_enter_distance, circle_sabotage_min_lights, _sabotage_streak, _last_known_age < 6.0, get_tree(), nav_map, space, global_position, players, [get_rid()], _last_known_pos, _known_travel_dir, _last_known_look)
	if angry_sw["switch"] != null:
		_sabotage_streak += 1; _target_switch = angry_sw["switch"] as WallSwitch; _target_pos = Vector3(angry_sw["stand_pos"]); _enter_state(State.AMBIENT_SABOTAGE_LIGHT, players); return
	if is_angry() and _has_last_known:
		_enter_state(State.FLANK_TO_REAR if (_direct_sense or d <= investigate_handoff_distance) else State.INVESTIGATE_LAST_KNOWN, players); return
	var many_lit: bool = GhostAmbientMischief.count_active_light_switches(get_tree()) >= circle_sabotage_min_lights
	var plan: Dictionary = GhostAmbientMischief.choose_calm_or_ambient_task(0.35 if is_angry() else desire_hide_and_wait, desire_turn_off_lights, desire_throw_and_noise, get_tree(), nav_map, space, global_position, players, [get_rid()], get_world_3d().environment, _scene_lights, lit_visibility_threshold, _last_known_pos, _has_last_known, _has_last_known and _last_known_age < 6.0, avoid_player_radius, _last_flung_prop, _known_travel_dir, _last_known_look, many_lit)
	_target_switch = plan["switch"] as WallSwitch; _target_prop = plan["prop"] as GrabbableProp; _target_pos = Vector3(plan["target_pos"]); var task: int = int(plan["task"])
	if task == GhostAmbientMischief.Task.SABOTAGE_LIGHT and _target_switch != null: _enter_state(State.AMBIENT_SABOTAGE_LIGHT, players)
	elif task == GhostAmbientMischief.Task.THROW_PROP and _target_prop != null: _enter_state(State.AMBIENT_THROW_PROP, players)
	else: _enter_state(State.AMBIENT_HIDE_WAIT, players)
func _trigger_close_encounter(victim: PlayerController, players: Array[PlayerController]) -> void:
	if victim != null: _record_last_known(victim.global_position, GhostStealthSense.get_player_look_flat(victim), true, victim.velocity)
	anger = GhostAmbientMischief.apply_close_encounter(self, navigator, visual_rig, victim, anger, attack_anger_threshold, hit_knockback_speed, hit_upward_boost, post_attack_anger_drop, post_scare_anger_drop)
	_enter_state(State.DART_TO_COVER, players)
func _pick_flank(players: Array[PlayerController]) -> void:
	var heading: Vector3 = _last_known_look if _direct_sense else (_known_travel_dir if _known_travel_dir.length_squared() > 0.01 else _last_known_look)
	_target_pos = GhostStealthSense.pick_sightline_safe_flank(get_tree(), navigator.get_navigation_map(), get_world_3d().direct_space_state, global_position, _last_known_pos, heading, players, [get_rid()], get_world_3d().environment, _scene_lights, lit_visibility_threshold, flank_ring_radius); _replan_timer = 2.4
func _move_circling(delta: float, goal: Vector3, spd: float, players: Array[PlayerController]) -> bool:
	var r: Dictionary = GhostCircleRouter.step_circling_move(self, navigator, delta, goal, spd, door_mode == DoorMode.BLOCKED_ALWAYS, can_open_doors_after_banging, door_bang_open_delay, players, _last_known_pos, _known_travel_dir, _last_known_look, _has_last_known, _step_goal, _circle_timer)
	_step_goal = Vector3(r["step"]); _circle_timer = float(r["timer"]); return bool(r["arrived"])
func _move(delta: float, goal: Vector3, spd: float) -> bool:
	return navigator.move_body_to(self, delta, goal, spd, door_mode == DoorMode.BLOCKED_ALWAYS, can_open_doors_after_banging, door_bang_open_delay)
func _advance_patrol() -> void:
	var res: Dictionary = GhostTacticalSpot.pick_next_patrol(get_tree(), _patrol_idx); _patrol_idx = int(res.get("index", 0))
	_target_pos = (res.get("spot") as GhostTacticalSpot).global_position if res.get("spot") is GhostTacticalSpot else global_position
func _has_los(player: PlayerController) -> bool:
	return player != null and GhostTacticalSpot.has_clear_los(get_world_3d().direct_space_state, global_position + Vector3(0.0, 1.38, 0.0), player.get_eye_global_position(), [get_rid(), player.get_rid()])
func _refresh_light_cache() -> void:
	_light_cache_timer = 1.0; if get_tree() == null: return
	_scene_lights = GhostStealthSense.collect_scene_lights(get_tree().root, self)
	GhostAmbientMischief.bind_wall_switches(get_tree(), _bound_switches, _on_wall_switch_toggled)
func _on_prop_area_entered(body: Node) -> void:
	if body is GrabbableProp and (body as GrabbableProp).is_active_player_throw(): (body as GrabbableProp).register_direct_ghost_hit(self)
