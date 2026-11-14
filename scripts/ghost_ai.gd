class_name GhostAI
extends CharacterBody3D

enum State { PATROL, INVESTIGATE, FLEE_HIDE, STAGE_AMBUSH, BLUFF_SCARE, HUNT_CHASE, COOLDOWN_RETREAT }
enum DoorMode { PHASE_UNLOCKED = 0, BLOCKED_WHILE_HUNTING = 1, BLOCKED_ALWAYS = 2 }

@export_group("Identity & Temperament")
@export var ghost_name: String = "Stockroom Prankster"
@export_range(0.0, 100.0, 1.0) var starting_anger: float = 0.0
@export_range(0.1, 3.0, 0.05) var aggression_gain_scale: float = 1.0
@export_range(0.0, 15.0, 0.25, "suffix:/s") var anger_decay_per_sec: float = 2.2
## 0.0 = timid (flees to cover when provoked), 1.0 = aggressive (ambushes & hunts).
@export_range(0.0, 1.0, 0.05) var fight_or_flight: float = 0.75
@export var lash_out_when_cornered: bool = true
@export_range(1.2, 5.0, 0.2, "suffix:m") var cornered_distance: float = 2.4

@export_group("Scare-Before-Attack & Thresholds")
@export var scare_before_attack: bool = true
@export_range(10.0, 90.0, 1.0) var scare_anger_threshold: float = 30.0
@export_range(20.0, 100.0, 1.0) var attack_anger_threshold: float = 70.0
@export_range(1.1, 3.5, 0.1, "suffix:m") var bluff_stop_distance: float = 1.65
@export_range(2.0, 15.0, 0.5, "suffix:s") var ambush_max_wait_seconds: float = 7.0

@export_group("Anger Triggers")
@export_range(0.0, 100.0, 1.0) var camera_flash_anger: float = 42.0
@export_range(0.0, 100.0, 1.0) var camera_no_flash_anger: float = 5.0
@export_range(2.0, 30.0, 0.5, "suffix:m") var camera_flash_max_range: float = 16.0
@export_range(0.0, 100.0, 1.0) var prop_throw_near_anger: float = 34.0
@export_range(0.0, 100.0, 1.0) var prop_direct_hit_anger: float = 55.0
@export_range(2.0, 25.0, 0.5, "suffix:m") var prop_hearing_radius: float = 11.5
@export_range(0.0, 40.0, 0.5, "suffix:/s") var personal_space_anger_per_sec: float = 0.0
@export_range(1.0, 8.0, 0.2, "suffix:m") var personal_space_radius: float = 2.6

@export_group("Movement, Vision & Doors")
@export_range(0.8, 6.0, 0.1, "suffix:m/s") var patrol_speed: float = 2.1
@export_range(0.0, 5.0, 0.2, "suffix:s") var patrol_wait_seconds: float = 1.2
@export_range(2.0, 10.0, 0.1, "suffix:m/s") var ambush_sneak_speed: float = 4.6
@export_range(2.5, 11.0, 0.1, "suffix:m/s") var flee_speed: float = 5.8
@export_range(2.5, 11.0, 0.1, "suffix:m/s") var chase_speed: float = 5.5
@export_range(4.0, 30.0, 0.5, "suffix:m") var sight_range: float = 14.5
@export_range(45.0, 180.0, 5.0, "suffix:deg") var sight_fov_degrees: float = 135.0
@export_range(1.5, 12.0, 0.5, "suffix:s") var lose_sight_search_seconds: float = 5.5
@export var door_mode: DoorMode = DoorMode.PHASE_UNLOCKED
@export var can_open_doors_after_banging: bool = true
@export_range(0.3, 8.0, 0.1, "suffix:s") var door_bang_open_delay: float = 1.8
@export_range(1.0, 10.0, 0.5, "suffix:s") var door_memory_seconds: float = 4.5

@export_group("Attack & Knockback")
@export_range(0.9, 2.4, 0.05, "suffix:m") var catch_distance: float = 1.38
@export_range(2.0, 16.0, 0.5, "suffix:m/s") var hit_knockback_speed: float = 8.5
@export_range(0.0, 6.0, 0.2, "suffix:m/s") var hit_upward_boost: float = 2.2
@export_range(1.0, 10.0, 0.25, "suffix:s") var post_attack_cooldown: float = 4.0
@export_range(0.0, 60.0, 1.0) var post_attack_anger_drop: float = 22.0

@onready var navigator: GhostNavigator = $NavigationAgent3D
@onready var visual_rig: GhostVisualRig = $VisualPivot
@onready var prop_hit_area: Area3D = get_node_or_null("PropHitArea") as Area3D

var anger: float = 0.0
var current_state: State = State.PATROL
var _patrol_idx: int = -1
var _active_spot: GhostTacticalSpot = null
var _target_pos := Vector3.ZERO
var _last_known_pos := Vector3.ZERO
var _state_timer: float = 0.0
var _search_timer: float = 0.0
var _scare_armed: bool = false
var _bluff_lingering: bool = false

func _ready() -> void:
	add_to_group("ghost_entities")
	anger = starting_anger
	navigator.setup_for_body(self)
	if not navigator.door_banged.is_connected(_on_navigator_door_banged):
		navigator.door_banged.connect(_on_navigator_door_banged)
	if prop_hit_area and not prop_hit_area.body_entered.is_connected(_on_prop_area_entered):
		prop_hit_area.body_entered.connect(_on_prop_area_entered)
	call_deferred("_advance_patrol")

func _physics_process(delta: float) -> void:
	navigator.tick_timers(delta)
	var h_spd: float = Vector2(velocity.x, velocity.z).length()
	if visual_rig: visual_rig.update_presentation(delta, h_spd, int(current_state), current_state in [State.STAGE_AMBUSH, State.FLEE_HIDE] and h_spd < 0.35)
	if NavigationServer3D.map_get_iteration_id(navigator.get_navigation_map()) == 0: return
	var player := get_tree().get_first_node_in_group("players") as PlayerController
	_update_anger(delta, player)
	_tick_state(delta, player)

func add_anger(raw_amount: float) -> void:
	if raw_amount <= 0.0: return
	var prev: float = anger
	anger = clampf(anger + raw_amount * aggression_gain_scale, 0.0, 100.0)
	if anger >= scare_anger_threshold and (prev < scare_anger_threshold or current_state in [State.PATROL, State.INVESTIGATE]):
		_scare_armed = true

func on_camera_shot(shot_cam: Camera3D, used_flash: bool, cam_flash_range: float, cam_flash_angle: float, extra_exclude: Array[RID] = []) -> void:
	if shot_cam == null: return
	var chest: Vector3 = global_position + Vector3(0.0, 1.15, 0.0)
	var dist: float = shot_cam.global_position.distance_to(chest)
	var max_r: float = minf(camera_flash_max_range, cam_flash_range) if used_flash else sight_range
	var local_pt: Vector3 = shot_cam.global_transform.affine_inverse() * chest
	if dist > max_r or dist < 0.15 or local_pt.z >= -0.05: return
	if used_flash:
		if (-shot_cam.global_basis.z.normalized()).dot((chest - shot_cam.global_position) / dist) < cos(deg_to_rad(maxf(cam_flash_angle * 0.5, shot_cam.fov * 0.62))): return
	else:
		var tan_v: float = tan(deg_to_rad(shot_cam.fov * 0.5))
		if absf(local_pt.x / (-local_pt.z * tan_v * (4.0 / 3.0))) > 0.88 or absf(local_pt.y / (-local_pt.z * tan_v)) > 0.88: return
	var excl: Array[RID] = extra_exclude.duplicate()
	if not excl.has(get_rid()): excl.append(get_rid())
	if not GhostTacticalSpot.has_clear_los(get_world_3d().direct_space_state, shot_cam.global_position, chest, excl): return
	var base_a: float = camera_flash_anger if used_flash else camera_no_flash_anger
	var falloff: float = lerpf(1.0, 0.72, clampf((dist - 6.0) / maxf(1.0, max_r - 6.0), 0.0, 1.0)) if used_flash else 1.0
	_apply_stimulus(base_a * falloff, shot_cam.global_position, used_flash)

func on_thrown_prop_impact(impact_pos: Vector3, direct_hit: bool) -> void:
	var dist: float = global_position.distance_to(impact_pos)
	if not direct_hit and dist > prop_hearing_radius: return
	var falloff: float = 1.0 if direct_hit else lerpf(1.0, 0.45, clampf(dist / maxf(1.0, prop_hearing_radius), 0.0, 1.0))
	_apply_stimulus((prop_direct_hit_anger if direct_hit else prop_throw_near_anger) * falloff, impact_pos, direct_hit)

func _apply_stimulus(anger_gain: float, source_pos: Vector3, sharp_hit: bool) -> void:
	if anger_gain <= 0.0: return
	add_anger(anger_gain)
	var player := get_tree().get_first_node_in_group("players") as PlayerController
	_last_known_pos = player.global_position if player else source_pos
	if anger < scare_anger_threshold and current_state == State.PATROL:
		_enter_state(State.INVESTIGATE, player, source_pos)
	else:
		if visual_rig: visual_rig.play_moan(1.12 if sharp_hit else 0.96)
		_evaluate_provoked(player)

func _update_anger(delta: float, player: PlayerController) -> void:
	var sees: bool = _can_see(player)
	if player and personal_space_anger_per_sec > 0.0 and global_position.distance_to(player.global_position) <= personal_space_radius and sees:
		add_anger(personal_space_anger_per_sec * delta)
	elif current_state != State.HUNT_CHASE or not sees:
		anger = maxf(0.0, anger - anger_decay_per_sec * delta)
		if anger < scare_anger_threshold * 0.7:
			_scare_armed = false
	if current_state not in [State.COOLDOWN_RETREAT, State.BLUFF_SCARE]:
		_evaluate_provoked(player)

func _evaluate_provoked(player: PlayerController) -> void:
	if player == null: return
	var timid: bool = fight_or_flight < 0.45
	var snap: bool = timid and lash_out_when_cornered and anger >= attack_anger_threshold and global_position.distance_to(player.global_position) <= cornered_distance
	if (not timid or snap) and anger >= attack_anger_threshold and current_state != State.HUNT_CHASE:
		_enter_state(State.HUNT_CHASE, player)
	elif timid and anger >= scare_anger_threshold and current_state != State.FLEE_HIDE:
		_enter_state(State.FLEE_HIDE, player)
	elif not timid and scare_before_attack and _scare_armed and anger >= scare_anger_threshold and current_state not in [State.STAGE_AMBUSH, State.BLUFF_SCARE, State.HUNT_CHASE]:
		_enter_state(State.STAGE_AMBUSH, player)

func _enter_state(next: State, player: PlayerController, custom_pt := Vector3.ZERO) -> void:
	current_state = next
	_bluff_lingering = false
	_state_timer = 0.0
	var space := get_world_3d().direct_space_state
	var excl: Array[RID] = [get_rid()]
	if player != null: excl.append(player.get_rid())
	match next:
		State.PATROL: _advance_patrol()
		State.INVESTIGATE:
			_target_pos = custom_pt
			_state_timer = 2.6
		State.FLEE_HIDE, State.COOLDOWN_RETREAT:
			_active_spot = GhostTacticalSpot.pick_best_hide_spot(get_tree(), space, global_position, player.get_eye_global_position() if player else global_position, excl)
			_target_pos = _active_spot.global_position if _active_spot else global_position
			_state_timer = post_attack_cooldown if next == State.COOLDOWN_RETREAT else 4.0
		State.STAGE_AMBUSH:
			_active_spot = GhostTacticalSpot.pick_best_ambush_spot(get_tree(), space, global_position, player.global_position, player.velocity, player.get_eye_global_position(), excl)
			if _active_spot == null or (global_position.distance_to(player.global_position) < 4.2 and _has_los(player)):
				_enter_state(State.BLUFF_SCARE, player)
				return
			_target_pos = _active_spot.global_position
			_state_timer = ambush_max_wait_seconds
		State.BLUFF_SCARE:
			_scare_armed = false
			_state_timer = 4.2
			if visual_rig: visual_rig.play_growl(1.18)
		State.HUNT_CHASE:
			_scare_armed = false
			_search_timer = lose_sight_search_seconds
			_last_known_pos = player.global_position if player else global_position
			if visual_rig: visual_rig.play_growl(0.92)

func _move(delta: float, goal: Vector3, spd: float) -> bool:
	var blocked: bool = (door_mode == DoorMode.BLOCKED_ALWAYS) or (door_mode == DoorMode.BLOCKED_WHILE_HUNTING and current_state == State.HUNT_CHASE)
	return navigator.move_body_to(self, delta, goal, spd, blocked, can_open_doors_after_banging, door_bang_open_delay)

func _tick_state(delta: float, player: PlayerController) -> void:
	match current_state:
		State.PATROL:
			if _move(delta, _target_pos, patrol_speed):
				_state_timer += delta
				if _state_timer >= patrol_wait_seconds: _advance_patrol()
		State.INVESTIGATE:
			if _move(delta, _target_pos, patrol_speed * 1.35):
				_state_timer -= delta
				rotate_y(delta * 1.4)
				if _state_timer <= 0.0: _enter_state(State.PATROL, player)
		State.FLEE_HIDE:
			if _move(delta, _target_pos, flee_speed) and player:
				navigator.face_towards(self, player.global_position, delta * 6.0)
				if _has_los(player) and global_position.distance_to(player.global_position) < 5.5:
					_enter_state(State.FLEE_HIDE, player)
			if anger < scare_anger_threshold * 0.65: _enter_state(State.PATROL, player)
		State.STAGE_AMBUSH:
			_state_timer -= delta
			var in_spot: bool = _move(delta, _target_pos, ambush_sneak_speed)
			if player:
				if in_spot: navigator.face_towards(self, player.global_position, delta * 8.0)
				var r: float = _active_spot.ambush_trigger_radius if _active_spot else 3.4
				var d: float = global_position.distance_to(player.global_position)
				if (d <= r and _has_los(player)) or (in_spot and d <= r * 1.15) or _state_timer <= 0.0:
					_enter_state(State.BLUFF_SCARE, player)
		State.BLUFF_SCARE:
			_tick_bluff(delta, player)
		State.HUNT_CHASE:
			_tick_hunt(delta, player)
		State.COOLDOWN_RETREAT:
			_state_timer -= delta
			_move(delta, _target_pos, ambush_sneak_speed)
			if _state_timer <= 0.0: _enter_state(State.PATROL, player)

func _tick_bluff(delta: float, player: PlayerController) -> void:
	_state_timer -= delta
	if player == null or _state_timer <= 0.0:
		_enter_state(State.COOLDOWN_RETREAT, player)
		return
	if _bluff_lingering:
		navigator.stop_horizontal(self, delta)
		navigator.face_towards(self, player.global_position, delta * 10.0)
		return
	_move(delta, player.global_position, chase_speed * 1.12)
	if global_position.distance_to(player.global_position) <= bluff_stop_distance and _has_los(player):
		_bluff_lingering = true
		_state_timer = 0.65
		anger = maxf(0.0, anger - 8.0)
		player.apply_camera_jolt(4.8, 6.2)
		if visual_rig: visual_rig.play_attack_swing()

func _tick_hunt(delta: float, player: PlayerController) -> void:
	if player == null:
		_enter_state(State.PATROL, null)
		return
	if _can_see(player) or (global_position.distance_to(player.global_position) < 4.0 and _has_los(player)):
		_last_known_pos = player.global_position
		_search_timer = lose_sight_search_seconds
	else:
		var mem: Dictionary = navigator.resolve_closed_door_memory(global_position, _last_known_pos, sight_range, door_memory_seconds)
		if bool(mem["updated"]):
			_last_known_pos = mem["pos"]
			_search_timer = maxf(_search_timer, lose_sight_search_seconds)
		_search_timer = maxf(_search_timer, 2.5) if navigator.is_banging_door else (_search_timer - delta)
		if _search_timer <= 0.0:
			anger = minf(anger, attack_anger_threshold - 10.0)
			_enter_state(State.PATROL, player)
			return
	if _move(delta, _last_known_pos, chase_speed): rotate_y(delta * 2.2)
	var h_dist: float = Vector2(global_position.x - player.global_position.x, global_position.z - player.global_position.z).length()
	if h_dist <= catch_distance and absf(global_position.y - player.global_position.y) < 1.8 and _has_los(player):
		var push := Vector3(player.global_position.x - global_position.x, 0.0, player.global_position.z - global_position.z).normalized()
		if push.length_squared() < 0.01: push = -global_basis.z.normalized()
		player.receive_ghost_hit(push * hit_knockback_speed + Vector3(0.0, hit_upward_boost, 0.0), 1.0)
		if visual_rig:
			visual_rig.play_attack_swing()
			visual_rig.play_growl(0.85)
		anger = maxf(0.0, anger - post_attack_anger_drop)
		_enter_state(State.COOLDOWN_RETREAT, player)

func _on_navigator_door_banged(_door: HingedDoor) -> void:
	if visual_rig:
		visual_rig.play_attack_swing()
		visual_rig.play_growl(1.04)

func _advance_patrol() -> void:
	_state_timer = 0.0
	var res: Dictionary = GhostTacticalSpot.pick_next_patrol(get_tree(), _patrol_idx)
	_patrol_idx = int(res.get("index", 0))
	_active_spot = res.get("spot") as GhostTacticalSpot
	_target_pos = _active_spot.global_position if _active_spot else global_position

func _has_los(player: PlayerController) -> bool:
	if player == null: return false
	var excl: Array[RID] = [get_rid(), player.get_rid()]
	return GhostTacticalSpot.has_clear_los(get_world_3d().direct_space_state, global_position + Vector3(0.0, 1.38, 0.0), player.get_eye_global_position(), excl)

func _can_see(player: PlayerController) -> bool:
	if player == null or global_position.distance_to(player.global_position) > sight_range:
		return false
	var to_p: Vector3 = (player.global_position - global_position).normalized()
	return (-global_basis.z.normalized()).dot(Vector3(to_p.x, 0.0, to_p.z).normalized()) >= cos(deg_to_rad(sight_fov_degrees * 0.5)) and _has_los(player)

func _on_prop_area_entered(body: Node) -> void:
	if body is GrabbableProp and (body as GrabbableProp).is_active_player_throw():
		(body as GrabbableProp).register_direct_ghost_hit(self)
