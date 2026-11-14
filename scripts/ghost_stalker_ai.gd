class_name GhostStalkerAI
extends CharacterBody3D

enum State { SHADOW_PATROL, AMBIENT_HIDE_WAIT, AMBIENT_SABOTAGE_LIGHT, AMBIENT_THROW_PROP, WAKE_PAUSE, FLANK_TO_REAR, CREEP_BEHIND, LOOM_BEHIND, SPOTTED_LINGER, DART_TO_COVER }
enum DoorMode { PHASE_UNLOCKED = 0, BLOCKED_ALWAYS = 1 }

@export_group("Identity & Escalation")
@export var ghost_name: String = "Aisle Mannequin Stalker"
@export_range(0.0, 100.0, 1.0) var starting_anger: float = 0.0
@export_range(0.1, 3.0, 0.05) var aggression_gain_scale: float = 1.0
@export_range(0.0, 10.0, 0.05, "suffix:/s") var anger_decay_per_sec: float = 0.55
@export_range(0.0, 80.0, 1.0) var stalk_escalation_anger: float = 34.0
@export_range(20.0, 100.0, 1.0) var attack_anger_threshold: float = 65.0
@export_group("Ambient Hiding, Lights & Mischief")
## Share of AI time (~0.60 = 60%) spent hiding/waiting, flipping lights off, or throwing props unless a player walks close.
@export_range(0.0, 0.95, 0.05) var ambient_time_ratio: float = 0.60
@export_range(3.0, 18.0, 0.5, "suffix:m") var proximity_wake_distance: float = 7.5
@export_range(0.15, 2.5, 0.05, "suffix:s") var proximity_wake_pause_seconds: float = 0.85
@export_range(0.0, 3.0, 0.05) var desire_hide_and_wait: float = 1.0
@export_range(0.0, 3.0, 0.05) var desire_turn_off_lights: float = 0.75
@export_range(0.0, 3.0, 0.05) var desire_throw_and_noise: float = 0.70
@export_range(2.0, 14.0, 0.5, "suffix:s") var hide_wait_min_seconds: float = 5.0
@export_range(3.0, 20.0, 0.5, "suffix:s") var hide_wait_max_seconds: float = 9.0
@export_range(5.0, 25.0, 0.5, "suffix:s") var stalk_bout_seconds: float = 9.5
@export_range(3.0, 13.0, 0.25, "suffix:m/s") var prop_fling_speed: float = 6.8
@export_group("Light, Visibility & Spotted Linger")
@export_range(0.05, 2.5, 0.02) var lit_visibility_threshold: float = 0.42
@export_range(0.4, 4.0, 0.05) var bright_flashlight_threshold: float = 1.15
@export_range(5.0, 35.0, 0.5, "suffix:m") var max_lit_spot_range: float = 22.0
@export_range(1.2, 6.0, 0.1, "suffix:m") var dark_close_spot_range: float = 2.7
@export_range(0.0, 25.0, 1.0, "suffix:deg") var player_fov_margin_degrees: float = 6.0
@export_range(0.15, 3.0, 0.05, "suffix:s") var spotted_linger_seconds: float = 0.88
@export_range(0.15, 2.5, 0.05, "suffix:s") var flashlight_linger_seconds: float = 0.62
@export_group("Sneaking, Looming & Soft Audio Cue")
@export_range(3.0, 14.0, 0.25, "suffix:m") var flank_ring_radius: float = 6.5
@export_range(-0.8, 0.2, 0.02) var rear_blindspot_dot: float = -0.20
@export_range(4.0, 18.0, 0.5, "suffix:m") var creep_enter_distance: float = 10.5
@export_range(1.4, 3.5, 0.05, "suffix:m") var loom_trigger_distance: float = 2.15
@export_range(1.1, 2.5, 0.05, "suffix:m") var loom_stand_distance: float = 1.50
@export_range(0.05, 1.5, 0.05, "suffix:s") var loom_cue_delay: float = 0.32
@export_range(1.2, 8.0, 0.2, "suffix:s") var loom_max_seconds: float = 3.8
@export_range(1.0, 10.0, 0.25, "suffix:s") var cover_cooldown_seconds: float = 3.0
@export_group("Movement & Doors")
@export_range(0.8, 6.0, 0.1, "suffix:m/s") var patrol_speed: float = 2.0
@export_range(1.2, 6.5, 0.1, "suffix:m/s") var mischief_walk_speed: float = 2.8
@export_range(2.0, 9.0, 0.1, "suffix:m/s") var flank_sneak_speed: float = 4.4
@export_range(2.5, 9.5, 0.1, "suffix:m/s") var creep_speed: float = 5.1
@export_range(3.5, 11.0, 0.1, "suffix:m/s") var dart_cover_speed: float = 6.6
@export var door_mode: DoorMode = DoorMode.PHASE_UNLOCKED
@export var can_open_doors_after_banging: bool = false
@export_range(0.3, 6.0, 0.1, "suffix:s") var door_bang_open_delay: float = 1.6
@export_group("Camera Flash, Props & Strike")
@export var camera_flash_forces_flee: bool = true
@export_range(0.0, 100.0, 1.0) var camera_flash_anger: float = 36.0
@export_range(0.0, 100.0, 1.0) var camera_no_flash_anger: float = 4.0
@export_range(3.0, 30.0, 0.5, "suffix:m") var camera_flash_max_range: float = 18.0
@export_range(0.0, 100.0, 1.0) var prop_throw_near_anger: float = 26.0
@export_range(0.0, 100.0, 1.0) var prop_direct_hit_anger: float = 48.0
@export_range(2.0, 25.0, 0.5, "suffix:m") var prop_hearing_radius: float = 11.0
@export_range(2.0, 16.0, 0.5, "suffix:m/s") var hit_knockback_speed: float = 8.4
@export_range(0.0, 6.0, 0.2, "suffix:m/s") var hit_upward_boost: float = 2.1
@export_range(0.0, 60.0, 1.0) var post_attack_anger_drop: float = 34.0

@onready var navigator: GhostNavigator = $NavigationAgent3D
@onready var visual_rig: GhostVisualRig = $VisualPivot
@onready var prop_hit_area: Area3D = get_node_or_null("PropHitArea") as Area3D

var anger: float = 0.0; var current_state: State = State.SHADOW_PATROL; var last_illumination: float = 0.0
var _patrol_idx: int = -1; var _target_pos: Vector3 = Vector3.ZERO; var _tail_goal: Vector3 = Vector3.ZERO
var _state_timer: float = 0.0; var _replan_timer: float = 0.0; var _bout_timer: float = 0.0
var _ambient_logged_sec: float = 0.0; var _stalk_logged_sec: float = 0.0; var _light_cache_timer: float = 0.0
var _scene_lights: Array[Light3D] = []; var _target_switch: WallSwitch = null; var _target_prop: GrabbableProp = null
var _last_flung_prop: GrabbableProp = null; var _cue_played: bool = false; var _prop_flung_done: bool = false; var _flash_bolt_pending: bool = false

func _ready() -> void:
	add_to_group("ghost_entities"); anger = starting_anger; navigator.setup_for_body(self)
	if prop_hit_area and not prop_hit_area.body_entered.is_connected(_on_prop_area_entered): prop_hit_area.body_entered.connect(_on_prop_area_entered)
	call_deferred("_refresh_light_cache"); call_deferred("_advance_patrol")

func _physics_process(delta: float) -> void:
	navigator.tick_timers(delta)
	if visual_rig: visual_rig.update_presentation(delta, Vector2(velocity.x, velocity.z).length(), 0, false)
	if NavigationServer3D.map_get_iteration_id(navigator.get_navigation_map()) == 0: return
	_light_cache_timer -= delta; anger = maxf(0.0, anger - anger_decay_per_sec * delta)
	if _light_cache_timer <= 0.0: _refresh_light_cache()
	var players: Array[PlayerController] = GhostStealthSense.get_active_players(get_tree())
	var target_p: PlayerController = GhostStealthSense.pick_closest_player(players, global_position)
	if _flash_bolt_pending:
		_flash_bolt_pending = false; if visual_rig: visual_rig.play_moan(1.26)
		_enter_state(State.DART_TO_COVER, target_p, players); return
	_tick_state(delta, target_p, players)
func add_anger(raw_amount: float) -> void:
	if raw_amount > 0.0: anger = clampf(anger + raw_amount * aggression_gain_scale, 0.0, 100.0)
func on_camera_shot(shot_cam: Camera3D, used_flash: bool, cam_flash_range: float, cam_flash_angle: float, extra_exclude: Array[RID] = []) -> void:
	if not GhostStealthSense.is_hit_by_camera_shot(get_world_3d().direct_space_state, global_position, get_rid(), shot_cam, used_flash, minf(camera_flash_max_range, cam_flash_range) if used_flash else max_lit_spot_range, cam_flash_angle, extra_exclude): return
	add_anger(camera_flash_anger if used_flash else camera_no_flash_anger)
	if used_flash and camera_flash_forces_flee: _flash_bolt_pending = true
func on_thrown_prop_impact(impact_pos: Vector3, direct_hit: bool) -> void:
	var dist: float = global_position.distance_to(impact_pos)
	if not direct_hit and dist > prop_hearing_radius: return
	add_anger((prop_direct_hit_anger if direct_hit else prop_throw_near_anger) * (1.0 if direct_hit else lerpf(1.0, 0.45, clampf(dist / maxf(1.0, prop_hearing_radius), 0.0, 1.0))))
	if visual_rig: visual_rig.play_moan(1.18 if direct_hit else 1.02)
	var players: Array[PlayerController] = GhostStealthSense.get_active_players(get_tree())
	_enter_state(State.DART_TO_COVER, GhostStealthSense.pick_closest_player(players, global_position), players)
func _enter_state(next: State, target_p: PlayerController, players: Array[PlayerController]) -> void:
	current_state = next; _state_timer = 0.0; _replan_timer = 0.0
	match next:
		State.SHADOW_PATROL: _advance_patrol()
		State.AMBIENT_HIDE_WAIT: _state_timer = randf_range(hide_wait_min_seconds, maxf(hide_wait_min_seconds, hide_wait_max_seconds)); _replan_timer = 9.5
		State.AMBIENT_SABOTAGE_LIGHT: _replan_timer = 11.0
		State.AMBIENT_THROW_PROP: _prop_flung_done = false; _replan_timer = 11.0
		State.WAKE_PAUSE: velocity.x = 0.0; velocity.z = 0.0; _state_timer = proximity_wake_pause_seconds
		State.FLANK_TO_REAR: _bout_timer = stalk_bout_seconds; _pick_flank(target_p, players)
		State.CREEP_BEHIND: _tail_goal = target_p.global_position if target_p != null else global_position
		State.LOOM_BEHIND: _cue_played = false; _state_timer = loom_max_seconds
		State.SPOTTED_LINGER: velocity.x = 0.0; velocity.z = 0.0; _state_timer = flashlight_linger_seconds if last_illumination >= bright_flashlight_threshold else spotted_linger_seconds
		State.DART_TO_COVER:
			_target_pos = GhostStealthSense.pick_dark_cover_escape(get_tree(), get_world_3d().direct_space_state, global_position, players, [get_rid()], get_world_3d().environment, _scene_lights, lit_visibility_threshold)
			_state_timer = cover_cooldown_seconds; _replan_timer = 7.5
func _tick_state(delta: float, target_p: PlayerController, players: Array[PlayerController]) -> void:
	if target_p == null:
		if current_state != State.SHADOW_PATROL: _enter_state(State.SHADOW_PATROL, null, players)
		if _move(delta, _target_pos, patrol_speed): _advance_patrol()
		return
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state; var excl: Array[RID] = [get_rid()]
	for p: PlayerController in players: excl.append(p.get_rid())
	last_illumination = GhostStealthSense.sample_illumination(get_world_3d().environment, _scene_lights, space, global_position + Vector3(0.0, 1.18, 0.0), excl)
	var sight: Dictionary = GhostStealthSense.evaluate_player_sight(players, space, global_position, [get_rid()], player_fov_margin_degrees, max_lit_spot_range)
	var watched: bool = bool(sight["watched"]); var watch_dist: float = float(sight["min_dist"])
	var actor: PlayerController = (sight["watcher"] as PlayerController) if sight["watcher"] != null else target_p
	var exposed: bool = watched and (last_illumination >= lit_visibility_threshold or watch_dist <= dark_close_spot_range)
	var rel_flat := Vector3(global_position.x - target_p.global_position.x, 0.0, global_position.z - target_p.global_position.z)
	var h_dist: float = rel_flat.length(); var look_f: Vector3 = GhostStealthSense.get_player_look_flat(target_p)
	var look_dot: float = look_f.dot(rel_flat / maxf(0.001, h_dist))
	if h_dist > proximity_wake_distance:
		var decay: float = exp(-delta / 75.0); _ambient_logged_sec *= decay; _stalk_logged_sec *= decay
		if current_state in [State.AMBIENT_HIDE_WAIT, State.AMBIENT_SABOTAGE_LIGHT, State.AMBIENT_THROW_PROP]: _ambient_logged_sec += delta
		elif current_state in [State.FLANK_TO_REAR, State.CREEP_BEHIND, State.LOOM_BEHIND]: _stalk_logged_sec += delta
	match current_state:
		State.SHADOW_PATROL: _next_after_idle(h_dist, target_p, players)
		State.AMBIENT_HIDE_WAIT:
			if _check_ambient_interrupt(exposed, watch_dist, h_dist, actor, target_p, players): return
			_replan_timer -= delta
			if _move(delta, _target_pos, patrol_speed):
				navigator.stop_horizontal(self, delta); _state_timer -= delta
				if _state_timer <= 0.0: _start_far_decision(target_p, players)
			elif _replan_timer <= 0.0: _start_far_decision(target_p, players)
		State.AMBIENT_SABOTAGE_LIGHT:
			if _check_ambient_interrupt(exposed, watch_dist, h_dist, actor, target_p, players): return
			if _target_switch == null or not is_instance_valid(_target_switch) or not _target_switch.can_sabotage_lights_off(): _start_far_decision(target_p, players); return
			_replan_timer -= delta
			if GhostAmbientMischief.can_flip_switch_now(global_position, _target_pos, _target_switch, _move(delta, _target_pos, mischief_walk_speed)):
				if watched: _enter_state(State.DART_TO_COVER, target_p, players); return
				GhostAmbientMischief.execute_switch_sabotage(self, navigator, visual_rig, _target_switch)
				_target_switch = null; _refresh_light_cache(); _start_far_decision(target_p, players)
			elif _replan_timer <= 0.0: _start_far_decision(target_p, players)
		State.AMBIENT_THROW_PROP:
			if _check_ambient_interrupt(exposed, watch_dist, h_dist, actor, target_p, players): return
			if _prop_flung_done:
				navigator.stop_horizontal(self, delta); _state_timer -= delta
				if _state_timer <= 0.0: _start_far_decision(target_p, players)
				return
			if _target_prop == null or not is_instance_valid(_target_prop) or not _target_prop.can_be_flung_by_ghost(): _start_far_decision(target_p, players); return
			_replan_timer -= delta
			if GhostAmbientMischief.can_fling_prop_now(global_position, get_rid(), _target_pos, _target_prop, space, _move(delta, _target_pos, mischief_walk_speed)):
				if watched: _enter_state(State.DART_TO_COVER, target_p, players); return
				GhostAmbientMischief.execute_prop_mischief(self, navigator, visual_rig, _target_prop, space, prop_fling_speed)
				_last_flung_prop = _target_prop; _target_prop = null; _prop_flung_done = true; _state_timer = 0.75
			elif _replan_timer <= 0.0: _start_far_decision(target_p, players)
		State.WAKE_PAUSE:
			velocity.x = 0.0; velocity.z = 0.0; move_and_slide()
			if _handle_exposed(exposed, watch_dist, actor, target_p, players, 0.25): return
			_state_timer -= delta
			if _state_timer <= 0.0: _enter_state(State.CREEP_BEHIND if (h_dist <= creep_enter_distance and look_dot <= rear_blindspot_dot and not watched) else State.FLANK_TO_REAR, target_p, players)
		State.FLANK_TO_REAR:
			if _handle_exposed(exposed, watch_dist, actor, target_p, players, 0.25): return
			if h_dist <= creep_enter_distance and look_dot <= rear_blindspot_dot and not watched: _enter_state(State.CREEP_BEHIND, target_p, players); return
			if h_dist > proximity_wake_distance:
				_bout_timer -= delta; if _bout_timer <= 0.0: _start_far_decision(target_p, players); return
			else: _bout_timer = maxf(_bout_timer, 4.0)
			_replan_timer -= delta
			if _move(delta, _target_pos, flank_sneak_speed) or _replan_timer <= 0.0: _pick_flank(target_p, players)
		State.CREEP_BEHIND:
			if _handle_exposed(exposed, watch_dist, actor, target_p, players, 0.35): return
			if look_dot > 0.18 and h_dist > 2.4: _enter_state(State.FLANK_TO_REAR, target_p, players); return
			var want_tail: Vector3 = target_p.global_position - look_f * loom_stand_distance
			if navigator.get_navigation_map().is_valid(): want_tail = NavigationServer3D.map_get_closest_point(navigator.get_navigation_map(), want_tail)
			_tail_goal = _tail_goal.lerp(want_tail, clampf(delta * 7.5, 0.0, 1.0))
			_move(delta, _tail_goal, lerpf(1.6, creep_speed, clampf((h_dist - loom_stand_distance) / 1.6, 0.0, 1.0)))
			if h_dist <= loom_trigger_distance and _has_los(target_p): _enter_state(State.LOOM_BEHIND, target_p, players)
		State.LOOM_BEHIND:
			_state_timer -= delta
			if not _cue_played and (loom_max_seconds - _state_timer) >= loom_cue_delay:
				_cue_played = true; if visual_rig: visual_rig.play_breath_cue(0.78)
			if watched or look_dot >= 0.30 or h_dist <= 0.72: _trigger_close_encounter(actor, players)
			elif h_dist > loom_trigger_distance + 1.9: _enter_state(State.FLANK_TO_REAR, target_p, players)
			elif _state_timer <= 0.0:
				if h_dist <= 2.45 and _has_los(target_p): _trigger_close_encounter(target_p, players)
				else: _enter_state(State.DART_TO_COVER, target_p, players)
			elif h_dist > loom_stand_distance + 0.22: _move(delta, target_p.global_position - look_f * loom_stand_distance, 2.2)
			else: navigator.stop_horizontal(self, delta); navigator.face_towards(self, target_p.global_position, delta * 9.0)
		State.SPOTTED_LINGER:
			velocity.x = 0.0; velocity.z = 0.0; move_and_slide(); _state_timer -= delta
			if h_dist <= 1.55 and _has_los(target_p): _trigger_close_encounter(target_p, players)
			elif _state_timer <= 0.0:
				if visual_rig: visual_rig.play_moan(1.32)
				_enter_state(State.DART_TO_COVER, target_p, players)
		State.DART_TO_COVER:
			_replan_timer -= delta; var in_cov: bool = _move(delta, _target_pos, dart_cover_speed)
			if in_cov: navigator.face_towards(self, target_p.global_position, delta * 6.0); _state_timer -= delta
			if in_cov and exposed and watch_dist < 5.0 and _state_timer < cover_cooldown_seconds - 0.5: _enter_state(State.DART_TO_COVER, target_p, players)
			elif (in_cov and _state_timer <= 0.0) or (not in_cov and _replan_timer <= 0.0): _next_after_idle(h_dist, target_p, players)

func _check_ambient_interrupt(exposed: bool, watch_dist: float, h_dist: float, actor: PlayerController, target_p: PlayerController, players: Array[PlayerController]) -> bool:
	if _handle_exposed(exposed, watch_dist, actor, target_p, players, 0.25): return true
	if h_dist <= proximity_wake_distance: _enter_state(State.WAKE_PAUSE, target_p, players); return true
	return false
func _handle_exposed(exposed: bool, watch_dist: float, actor: PlayerController, target_p: PlayerController, players: Array[PlayerController], pad: float) -> bool:
	if not exposed: return false
	if watch_dist <= loom_trigger_distance + pad: _trigger_close_encounter(actor, players)
	else: _enter_state(State.SPOTTED_LINGER, target_p, players)
	return true
func _next_after_idle(h_dist: float, target_p: PlayerController, players: Array[PlayerController]) -> void:
	if h_dist <= proximity_wake_distance: _enter_state(State.FLANK_TO_REAR, target_p, players)
	else: _start_far_decision(target_p, players)
func _start_far_decision(target_p: PlayerController, players: Array[PlayerController]) -> void:
	var plan: Dictionary = GhostAmbientMischief.choose_far_task(ambient_time_ratio, _ambient_logged_sec, _stalk_logged_sec, desire_hide_and_wait, desire_turn_off_lights, desire_throw_and_noise, get_tree(), navigator.get_navigation_map(), get_world_3d().direct_space_state, global_position, players, [get_rid()], get_world_3d().environment, _scene_lights, lit_visibility_threshold, proximity_wake_distance, _last_flung_prop)
	_target_switch = plan["switch"] as WallSwitch; _target_prop = plan["prop"] as GrabbableProp; _target_pos = Vector3(plan["target_pos"])
	var task: int = int(plan["task"])
	if task == GhostAmbientMischief.Task.SABOTAGE_LIGHT and _target_switch != null: _enter_state(State.AMBIENT_SABOTAGE_LIGHT, target_p, players)
	elif task == GhostAmbientMischief.Task.THROW_PROP and _target_prop != null: _enter_state(State.AMBIENT_THROW_PROP, target_p, players)
	elif task == GhostAmbientMischief.Task.HIDE_WAIT: _enter_state(State.AMBIENT_HIDE_WAIT, target_p, players)
	else: _enter_state(State.FLANK_TO_REAR, target_p, players)
func _trigger_close_encounter(victim: PlayerController, players: Array[PlayerController]) -> void:
	anger = GhostAmbientMischief.apply_close_encounter(self, navigator, visual_rig, victim, anger, aggression_gain_scale, attack_anger_threshold, hit_knockback_speed, hit_upward_boost, post_attack_anger_drop, stalk_escalation_anger)
	_enter_state(State.DART_TO_COVER, victim, players)
func _pick_flank(target_p: PlayerController, players: Array[PlayerController]) -> void:
	_target_pos = GhostStealthSense.pick_sightline_safe_flank(get_tree(), navigator.get_navigation_map(), get_world_3d().direct_space_state, global_position, target_p, players, [get_rid()], get_world_3d().environment, _scene_lights, lit_visibility_threshold, flank_ring_radius); _replan_timer = 0.85
func _move(delta: float, goal: Vector3, spd: float) -> bool:
	return navigator.move_body_to(self, delta, goal, spd, door_mode == DoorMode.BLOCKED_ALWAYS, can_open_doors_after_banging, door_bang_open_delay)
func _advance_patrol() -> void:
	var res: Dictionary = GhostTacticalSpot.pick_next_patrol(get_tree(), _patrol_idx); _patrol_idx = int(res.get("index", 0))
	_target_pos = (res.get("spot") as GhostTacticalSpot).global_position if res.get("spot") is GhostTacticalSpot else global_position
func _has_los(player: PlayerController) -> bool:
	return player != null and GhostTacticalSpot.has_clear_los(get_world_3d().direct_space_state, global_position + Vector3(0.0, 1.38, 0.0), player.get_eye_global_position(), [get_rid(), player.get_rid()])
func _refresh_light_cache() -> void:
	_light_cache_timer = 1.0; if get_tree() != null: _scene_lights = GhostStealthSense.collect_scene_lights(get_tree().root, self)
func _on_prop_area_entered(body: Node) -> void:
	if body is GrabbableProp and (body as GrabbableProp).is_active_player_throw(): (body as GrabbableProp).register_direct_ghost_hit(self)
