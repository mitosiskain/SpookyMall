class_name GhostBlackoutAI
extends CharacterBody3D

enum State { DARK_PATROL, SNEAK_TO_SWITCH, STAGE_IN_DARK, FLEE_TO_DARK }
enum DoorMode { PHASE_UNLOCKED = 0, BLOCKED_ALWAYS = 1 }

@export_group("Identity & Light Sabotage")
@export var ghost_name: String = "Blackout Shade"
@export var slap_switch_while_fleeing: bool = true
@export var opportunistic_pass_sabotage: bool = true
@export_range(0.5, 8.0, 0.2, "suffix:s") var patrol_pause_min: float = 1.4
@export_range(1.0, 12.0, 0.2, "suffix:s") var patrol_pause_max: float = 3.0
@export_group("Upgraded Hearing & Vision (Zero God Mode)")
@export_range(6.0, 36.0, 0.5, "suffix:m") var walk_hearing_radius: float = 19.0
@export_range(12.0, 50.0, 0.5, "suffix:m") var sprint_hearing_radius: float = 31.0
@export_range(15.0, 65.0, 1.0, "suffix:m") var switch_hearing_radius: float = 44.0
@export_range(6.0, 38.0, 0.5, "suffix:m") var door_hearing_radius: float = 20.0
@export_range(4.0, 28.0, 0.5, "suffix:m") var flashlight_click_hearing_radius: float = 14.5
@export_range(8.0, 42.0, 0.5, "suffix:m") var vision_range: float = 26.0
@export_range(1.5, 9.0, 0.25, "suffix:m") var dark_vision_range: float = 4.0
@export_range(90.0, 360.0, 5.0, "suffix:deg") var vision_fov_degrees: float = 215.0
@export_range(5.0, 45.0, 1.0, "suffix:s") var belief_memory_seconds: float = 24.0
@export_range(5.0, 28.0, 0.5, "suffix:m") var avoid_player_radius: float = 13.5
@export_group("Light Avoidance & Stealth")
@export_range(0.05, 2.5, 0.02) var lit_visibility_threshold: float = 0.34
@export_range(1.0, 6.0, 0.1, "suffix:m") var dark_close_spot_range: float = 2.5
@export_range(0.0, 25.0, 1.0, "suffix:deg") var player_fov_margin_degrees: float = 6.0
@export_range(0.0, 0.8, 0.02, "suffix:s") var spotted_reaction_delay: float = 0.14
@export_range(4.0, 20.0, 0.5, "suffix:m") var safe_switch_clearance: float = 9.5
@export_range(1.0, 10.0, 0.25, "suffix:s") var stage_wait_seconds: float = 2.8
@export_range(1.0, 10.0, 0.25, "suffix:s") var flee_cooldown_seconds: float = 2.5
@export_group("Movement, Doors & Cornered Defense")
@export_range(1.0, 6.5, 0.1, "suffix:m/s") var dark_patrol_speed: float = 2.8
@export_range(1.5, 8.0, 0.05, "suffix:m/s") var sneak_sabotage_speed: float = 3.55
@export_range(2.0, 9.5, 0.1, "suffix:m/s") var lit_dash_speed: float = 5.6
@export_range(3.5, 11.5, 0.1, "suffix:m/s") var flee_speed: float = 7.2
@export var door_mode: DoorMode = DoorMode.PHASE_UNLOCKED
@export var can_open_doors_after_banging: bool = false
@export_range(0.3, 5.0, 0.1, "suffix:s") var door_bang_open_delay: float = 1.5
@export var cornered_defense_enabled: bool = true
@export_range(1.0, 3.2, 0.05, "suffix:m") var cornered_shove_distance: float = 1.65
@export_range(1.5, 12.0, 0.25, "suffix:s") var cornered_shove_cooldown: float = 5.5
@export var cornered_deals_knockback: bool = true
@export_range(2.0, 15.0, 0.5, "suffix:m/s") var hit_knockback_speed: float = 7.8
@export_range(0.0, 5.0, 0.2, "suffix:m/s") var hit_upward_boost: float = 1.9
@export_range(3.0, 30.0, 0.5, "suffix:m") var camera_flash_max_range: float = 18.0

@onready var navigator: GhostNavigator = $NavigationAgent3D
@onready var visual_rig: GhostVisualRig = $VisualPivot
@onready var prop_hit_area: Area3D = get_node_or_null("PropHitArea") as Area3D
var current_state: State = State.DARK_PATROL; var last_illumination: float = 0.0; var sabotaged_switches_count: int = 0
var belief := GhostAcousticBelief.new(); var _scene_lights: Array[Light3D] = []; var _bound_switches: Dictionary = {}
var _target_switch: WallSwitch = null; var _target_pos: Vector3 = Vector3.ZERO; var _step_goal: Vector3 = Vector3.ZERO
var _patrol_idx: int = -1; var _state_timer: float = 0.0; var _replan_timer: float = 0.0; var _route_timer: float = 0.0
var _light_cache_timer: float = 0.0; var _exposed_timer: float = 0.0; var _shove_cd: float = 0.0
var _in_cover_pose: bool = false; var _flash_bolt_pending: bool = false

func _ready() -> void:
	add_to_group("ghost_entities"); navigator.setup_for_body(self)
	if prop_hit_area and not prop_hit_area.body_entered.is_connected(_on_prop_area_entered):
		prop_hit_area.body_entered.connect(_on_prop_area_entered)
	call_deferred("_refresh_light_cache"); call_deferred("_replan_next_goal")

func has_player_memory() -> bool: return belief.has_belief
func get_last_known_player_pos() -> Vector3: return belief.get_expected_player_pos(navigator.get_navigation_map())
func get_known_travel_dir() -> Vector3: return belief.believed_vel_dir

func _physics_process(delta: float) -> void:
	navigator.tick_timers(delta); _shove_cd = maxf(0.0, _shove_cd - delta)
	var h_spd: float = Vector2(velocity.x, velocity.z).length()
	if visual_rig: visual_rig.update_presentation(delta, h_spd, 2, _in_cover_pose and h_spd < 0.25)
	if NavigationServer3D.map_get_iteration_id(navigator.get_navigation_map()) == 0: return
	_light_cache_timer -= delta
	if _light_cache_timer <= 0.0: _refresh_light_cache()
	if _flash_bolt_pending:
		_flash_bolt_pending = false
		if visual_rig: visual_rig.play_moan(1.24)
		_enter_state(State.FLEE_TO_DARK); return
	_tick_ai(delta)

func on_camera_shot(shot_cam: Camera3D, used_flash: bool, cam_flash_range: float, cam_flash_angle: float, extra_exclude: Array[RID] = []) -> void:
	var max_r: float = minf(camera_flash_max_range, cam_flash_range) if used_flash else vision_range
	if not GhostStealthSense.is_hit_by_camera_shot(get_world_3d().direct_space_state, global_position, get_rid(), shot_cam, used_flash, max_r, cam_flash_angle, extra_exclude): return
	var cam_look := -Vector3(shot_cam.global_basis.z.x, 0.0, shot_cam.global_basis.z.z).normalized()
	belief.ingest_impulse_stimulus(shot_cam.global_position, cam_look, 0.25 if used_flash else 1.2, "camera", navigator.get_navigation_map())
	if used_flash: _flash_bolt_pending = true

func on_thrown_prop_impact(impact_pos: Vector3, direct_hit: bool) -> void:
	var nav_map: RID = navigator.get_navigation_map()
	var h: Dictionary = GhostAcousticBelief.compute_acoustic_hearing(get_world_3d().direct_space_state, nav_map, global_position, impact_pos, walk_hearing_radius, [get_rid()])
	if direct_hit or bool(h["heard"]):
		belief.ingest_impulse_stimulus(impact_pos, belief.believed_look_dir, 0.5 if direct_hit else float(h.get("scatter", 1.2)), "prop", nav_map)
		if direct_hit or global_position.distance_to(impact_pos) <= 7.0:
			if visual_rig: visual_rig.play_moan(1.18)
			_enter_state(State.FLEE_TO_DARK)

func _on_wall_switch_toggled(new_state: bool, by_ghost: bool, sw: WallSwitch) -> void:
	if by_ghost or sw == null or not sw.has_target_lights() or not sw.linked_doors.is_empty(): return
	belief.record_switch_event(new_state, by_ghost, sw, get_world_3d().direct_space_state, navigator.get_navigation_map(), global_position, get_rid(), switch_hearing_radius, vision_range)
	if new_state and current_state in [State.DARK_PATROL, State.STAGE_IN_DARK]: _replan_next_goal()

func _enter_state(next: State) -> void:
	current_state = next; _state_timer = 0.0; _route_timer = 0.0; _in_cover_pose = false; _step_goal = _target_pos
	var nav_map: RID = navigator.get_navigation_map(); var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	match next:
		State.DARK_PATROL:
			var p_res: Dictionary = GhostLightSaboteurPlanner.pick_dark_patrol_spot(get_tree(), nav_map, space, global_position, _patrol_idx, belief, _get_base_excl(), get_world_3d().environment, _scene_lights, lit_visibility_threshold, avoid_player_radius)
			_patrol_idx = int(p_res["index"]); _target_pos = Vector3(p_res["pos"]); _state_timer = randf_range(patrol_pause_min, maxf(patrol_pause_min, patrol_pause_max)); _replan_timer = 18.0
		State.SNEAK_TO_SWITCH: _replan_timer = 26.0
		State.STAGE_IN_DARK: _state_timer = stage_wait_seconds; _replan_timer = 18.0
		State.FLEE_TO_DARK:
			_target_switch = null
			_target_pos = GhostLightSaboteurPlanner.pick_dark_hideout(get_tree(), nav_map, space, global_position, belief, _get_base_excl(), get_world_3d().environment, _scene_lights, lit_visibility_threshold, avoid_player_radius)
			_state_timer = flee_cooldown_seconds; _replan_timer = 15.0

func _tick_ai(delta: float) -> void:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state; var nav_map: RID = navigator.get_navigation_map()
	var env: Environment = get_world_3d().environment; var players: Array[PlayerController] = GhostStealthSense.get_active_players(get_tree())
	var excl: Array[RID] = _get_base_excl(); var fwd: Vector3 = -Vector3(global_basis.z.x, 0.0, global_basis.z.z).normalized()
	belief.step_perception(delta, get_tree(), space, nav_map, global_position, fwd, get_rid(), env, _scene_lights, lit_visibility_threshold, vision_range, dark_vision_range, vision_fov_degrees, walk_hearing_radius, sprint_hearing_radius, door_hearing_radius, flashlight_click_hearing_radius, belief_memory_seconds)
	last_illumination = GhostStealthSense.sample_illumination(env, _scene_lights, space, global_position + Vector3(0.0, 1.15, 0.0), excl)
	if _handle_world_exposure(delta, players, space, nav_map): return

	match current_state:
		State.DARK_PATROL:
			if GhostAmbientMischief.count_active_light_switches(get_tree()) > 0: _replan_next_goal(); return
			if belief.has_belief and belief.belief_age < 2.5 and global_position.distance_to(belief.get_expected_player_pos(nav_map)) < avoid_player_radius * 0.68:
				_target_pos = GhostLightSaboteurPlanner.pick_dark_hideout(get_tree(), nav_map, space, global_position, belief, excl, env, _scene_lights, lit_visibility_threshold, avoid_player_radius)
				_enter_state(State.STAGE_IN_DARK); return
			_replan_timer -= delta
			if _move_stealth(delta, _target_pos, lit_dash_speed if last_illumination >= lit_visibility_threshold else dark_patrol_speed, 0.5):
				_in_cover_pose = true; navigator.stop_horizontal(self, delta); _state_timer -= delta
				if _state_timer <= 0.0: _replan_next_goal()
			elif _replan_timer <= 0.0: _replan_next_goal()

		State.SNEAK_TO_SWITCH:
			if _target_switch == null or not is_instance_valid(_target_switch) or not _target_switch.can_sabotage_lights_off():
				_target_switch = null; _replan_next_goal(); return
			if last_illumination < lit_visibility_threshold and belief.has_belief and belief.belief_age < 4.5 and belief.get_expected_player_pos(nav_map).distance_to(_target_pos) < safe_switch_clearance:
				_replan_next_goal(); return
			if opportunistic_pass_sabotage:
				var pass_sw: WallSwitch = GhostLightSaboteurPlanner.find_passing_lit_switch(get_tree(), global_position, 1.45)
				if pass_sw != null and pass_sw != _target_switch: _flip_switch_off(pass_sw)
			_replan_timer -= delta
			var arrived: bool = _move_stealth(delta, _target_pos, lit_dash_speed if last_illumination >= lit_visibility_threshold else sneak_sabotage_speed, 3.8)
			if GhostAmbientMischief.can_flip_switch_now(global_position, _target_pos, _target_switch, arrived):
				_flip_switch_off(_target_switch); _target_switch = null; _replan_next_goal()
			elif _replan_timer <= 0.0: _target_switch = null; _replan_next_goal()

		State.STAGE_IN_DARK:
			_replan_timer -= delta
			if _move_stealth(delta, _target_pos, lit_dash_speed if last_illumination >= lit_visibility_threshold else sneak_sabotage_speed, 0.5):
				_in_cover_pose = true; navigator.stop_horizontal(self, delta)
				if belief.has_belief: navigator.face_towards(self, belief.get_expected_player_pos(nav_map), delta * 6.0)
				_state_timer -= delta
				if _state_timer <= 0.0: _replan_next_goal()
			elif _replan_timer <= 0.0: _replan_next_goal()

		State.FLEE_TO_DARK:
			if slap_switch_while_fleeing:
				var esc_sw: WallSwitch = GhostLightSaboteurPlanner.find_passing_lit_switch(get_tree(), global_position, 1.52)
				if esc_sw != null: _flip_switch_off(esc_sw)
			_replan_timer -= delta
			if _move_stealth(delta, _target_pos, flee_speed, 0.5):
				_in_cover_pose = true; navigator.stop_horizontal(self, delta)
				if belief.has_belief: navigator.face_towards(self, belief.get_expected_player_pos(nav_map), delta * 6.5)
				_state_timer -= delta
				if last_illumination >= lit_visibility_threshold and _state_timer < flee_cooldown_seconds - 0.5:
					_enter_state(State.FLEE_TO_DARK); return
				if _state_timer <= 0.0: _replan_next_goal()
			elif _replan_timer <= 0.0: _replan_next_goal()

func _handle_world_exposure(delta: float, players: Array[PlayerController], space: PhysicsDirectSpaceState3D, nav_map: RID) -> bool:
	if players.is_empty(): _exposed_timer = 0.0; return false
	var sight: Dictionary = GhostStealthSense.evaluate_player_sight(players, space, global_position, [get_rid()], player_fov_margin_degrees, vision_range)
	var watched: bool = bool(sight["watched"]); var watch_d: float = float(sight["min_dist"])
	if watched and (last_illumination >= lit_visibility_threshold or watch_d <= dark_close_spot_range):
		var watcher := sight["watcher"] as PlayerController
		_exposed_timer = 99.0 if (belief.direct_sight or watch_d <= 8.5 or GhostStealthSense.player_carries_active_light(watcher)) else (_exposed_timer + delta)
		if _exposed_timer >= spotted_reaction_delay:
			belief.ingest_direct_sight(watcher, nav_map)
			if cornered_defense_enabled and watch_d <= cornered_shove_distance and _shove_cd <= 0.0:
				_execute_cornered_shove(watcher); _enter_state(State.FLEE_TO_DARK); return true
			if current_state != State.FLEE_TO_DARK:
				if visual_rig: visual_rig.play_breath_cue(0.95)
				_enter_state(State.FLEE_TO_DARK); return true
	else:
		_exposed_timer = maxf(0.0, _exposed_timer - delta * 3.0)
	if current_state == State.FLEE_TO_DARK and cornered_defense_enabled and _shove_cd <= 0.0:
		var near_p: PlayerController = GhostStealthSense.pick_closest_player(players, global_position)
		if near_p != null and global_position.distance_to(near_p.global_position) <= cornered_shove_distance * 0.88 and GhostTacticalSpot.has_clear_los(space, global_position + Vector3(0.0, 1.25, 0.0), near_p.get_eye_global_position(), [get_rid(), near_p.get_rid()]):
			belief.ingest_direct_sight(near_p, nav_map); _execute_cornered_shove(near_p)
	return false

func _replan_next_goal() -> void:
	if NavigationServer3D.map_get_iteration_id(navigator.get_navigation_map()) == 0: return
	var plan: Dictionary = GhostLightSaboteurPlanner.pick_sabotage_plan(get_tree(), navigator.get_navigation_map(), get_world_3d().direct_space_state, global_position, belief, _get_base_excl(), get_world_3d().environment, _scene_lights, lit_visibility_threshold, safe_switch_clearance)
	var mode: String = String(plan["mode"])
	if mode == "sabotage" and plan["switch"] is WallSwitch:
		_target_switch = plan["switch"] as WallSwitch; _target_pos = Vector3(plan["goal"]); _enter_state(State.SNEAK_TO_SWITCH)
	elif mode == "stage":
		_target_switch = plan["switch"] as WallSwitch; _target_pos = Vector3(plan["goal"]); _enter_state(State.STAGE_IN_DARK)
	else:
		_target_switch = null; _enter_state(State.DARK_PATROL)

func _move_stealth(delta: float, goal: Vector3, spd: float, trim_end_m: float) -> bool:
	_route_timer -= delta
	if _route_timer <= 0.0 or Vector2(global_position.x - _step_goal.x, global_position.z - _step_goal.z).length() <= 1.55:
		_step_goal = GhostLightSaboteurPlanner.pick_stealth_step_goal(get_tree(), navigator.get_navigation_map(), get_world_3d().direct_space_state, global_position, goal, belief, _get_base_excl(), get_world_3d().environment, _scene_lights, lit_visibility_threshold, trim_end_m)
		_route_timer = 3.2 if _step_goal.distance_to(goal) > 0.55 else 1.4
	if _step_goal.distance_to(goal) > 0.55:
		navigator.move_body_to(self, delta, _step_goal, spd, door_mode == DoorMode.BLOCKED_ALWAYS, can_open_doors_after_banging, door_bang_open_delay)
		return false
	return navigator.move_body_to(self, delta, goal, spd, door_mode == DoorMode.BLOCKED_ALWAYS, can_open_doors_after_banging, door_bang_open_delay)

func _flip_switch_off(sw: WallSwitch) -> void:
	navigator.face_towards(self, sw.global_position, 1.0)
	if visual_rig: visual_rig.play_attack_swing()
	sw.interact(true); sabotaged_switches_count += 1

func _execute_cornered_shove(victim: PlayerController) -> void:
	_shove_cd = cornered_shove_cooldown; navigator.face_towards(self, victim.global_position, 1.0)
	if cornered_deals_knockback:
		var push := Vector3(victim.global_position.x - global_position.x, 0.0, victim.global_position.z - global_position.z).normalized()
		if push.length_squared() < 0.01: push = -global_basis.z.normalized()
		victim.receive_ghost_hit(push * hit_knockback_speed + Vector3(0.0, hit_upward_boost, 0.0), 0.75)
	else:
		victim.apply_camera_jolt(5.5, 7.0)
	if visual_rig: visual_rig.play_attack_swing(); visual_rig.play_growl(1.08)

func _get_base_excl() -> Array[RID]:
	var excl: Array[RID] = [get_rid()]
	for p: PlayerController in GhostStealthSense.get_active_players(get_tree()): excl.append(p.get_rid())
	return excl

func _refresh_light_cache() -> void:
	_light_cache_timer = 1.0
	if get_tree() == null: return
	_scene_lights = GhostStealthSense.collect_scene_lights(get_tree().root, self)
	GhostAmbientMischief.bind_wall_switches(get_tree(), _bound_switches, _on_wall_switch_toggled)

func _on_prop_area_entered(body: Node) -> void:
	if body is GrabbableProp and (body as GrabbableProp).is_active_player_throw():
		(body as GrabbableProp).register_direct_ghost_hit(self)
