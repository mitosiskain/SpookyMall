class_name PlayerController
extends CharacterBody3D

@export_group("Movement")
@export_range(1.0, 12.0, 0.1, "suffix:m/s") var walk_speed: float = 4.5
@export_range(2.0, 18.0, 0.1, "suffix:m/s") var sprint_speed: float = 7.5
@export_range(0.5, 8.0, 0.1, "suffix:m/s") var crouch_speed: float = 2.4
@export_range(1.0, 40.0, 0.5) var ground_acceleration: float = 18.0
@export_range(1.0, 40.0, 0.5) var ground_deceleration: float = 22.0
@export_range(0.0, 20.0, 0.5) var air_acceleration: float = 4.5

@export_group("Jump & Gravity")
@export_range(1.0, 12.0, 0.1, "suffix:m/s") var jump_velocity: float = 4.8
@export_range(0.2, 3.0, 0.05) var gravity_multiplier: float = 1.25

@export_group("Crouch")
@export var crouch_toggle_mode: bool = false
@export_range(1.2, 2.4, 0.05, "suffix:m") var standing_height: float = 1.8
@export_range(0.75, 1.6, 0.05, "suffix:m") var crouch_height: float = 1.05
@export_range(0.05, 0.4, 0.01, "suffix:m") var eye_offset_from_top: float = 0.15
@export_range(2.0, 30.0, 0.5) var crouch_transition_speed: float = 12.0

@export_group("Camera & Look")
@export_range(0.02, 1.0, 0.01, "suffix:deg/px") var mouse_sensitivity: float = 0.14
@export_range(45.0, 89.5, 0.5, "suffix:deg") var max_pitch_degrees: float = 88.0
@export_range(4.0, 30.0, 0.5) var fov_blend_speed: float = 14.0
@export var capture_mouse_on_start: bool = true
@export var hide_editor_capsule_in_game: bool = true

@onready var body_collision: CollisionShape3D = $BodyCollision
@onready var editor_body_mesh: MeshInstance3D = $EditorBodyMesh
@onready var ceiling_check: ShapeCast3D = $CeilingCheck
@onready var head_pivot: Node3D = $HeadPivot
@onready var camera: Camera3D = $HeadPivot/Camera3D
@onready var physics_grabber: PhysicsGrabber = get_node_or_null("HeadPivot/Camera3D/PhysicsGrabber") as PhysicsGrabber
@onready var player_inventory: PlayerInventory = get_node_or_null("HeadPivot/Camera3D/PlayerInventory") as PlayerInventory
@onready var damage_smear: DamageSmearOverlay = get_node_or_null("DamageSmearOverlay") as DamageSmearOverlay

var look_sensitivity_scale: float = 1.0
var ui_modal_open: bool = false
var base_fov: float = 75.0
var target_fov_override: float = -1.0

var _pitch_degrees: float = 0.0
var _jolt_pitch_deg: float = 0.0
var _jolt_roll_deg: float = 0.0
var _is_crouching: bool = false
var _crouch_toggled: bool = false


func _ready() -> void:
	add_to_group("players")
	ceiling_check.add_exception(self)
	_sync_ceiling_check()
	_apply_capsule_height(standing_height)
	head_pivot.position.y = standing_height - eye_offset_from_top
	_pitch_degrees = head_pivot.rotation_degrees.x
	if camera:
		base_fov = camera.fov

	if hide_editor_capsule_in_game and editor_body_mesh:
		editor_body_mesh.visible = false

	if capture_mouse_on_start and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if ui_modal_open:
		return

	if event.is_action_pressed("toggle_mouse_capture"):
		if DisplayServer.get_name() != "headless":
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			else:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return

	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			if DisplayServer.get_name() != "headless":
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return

	if event is InputEventMouseMotion:
		var eff_sens: float = mouse_sensitivity * look_sensitivity_scale
		rotate_y(deg_to_rad(-event.relative.x * eff_sens))
		_pitch_degrees = clampf(
			_pitch_degrees - event.relative.y * eff_sens,
			-max_pitch_degrees,
			max_pitch_degrees
		)
		head_pivot.rotation_degrees.x = _pitch_degrees

	if crouch_toggle_mode and event.is_action_pressed("crouch"):
		_crouch_toggled = not _crouch_toggled


func _physics_process(delta: float) -> void:
	if camera:
		var desired_fov: float = target_fov_override if target_fov_override > 0.0 else base_fov
		camera.fov = lerpf(camera.fov, desired_fov, clampf(fov_blend_speed * delta, 0.0, 1.0))

	if absf(_jolt_pitch_deg) > 0.001 or absf(_jolt_roll_deg) > 0.001:
		_jolt_pitch_deg = move_toward(_jolt_pitch_deg, 0.0, 28.0 * delta)
		_jolt_roll_deg = move_toward(_jolt_roll_deg, 0.0, 34.0 * delta)
		head_pivot.rotation_degrees.x = clampf(_pitch_degrees + _jolt_pitch_deg, -max_pitch_degrees, max_pitch_degrees)
		head_pivot.rotation_degrees.z = _jolt_roll_deg

	_update_crouch(delta)

	if not is_on_floor():
		var gravity: Vector3 = get_gravity() * gravity_multiplier
		velocity += gravity * delta
	elif not ui_modal_open and Input.is_action_just_pressed("jump"):
		velocity.y = jump_velocity

	var input_vec: Vector2 = Vector2.ZERO if ui_modal_open else Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	var wish_dir: Vector3 = (global_basis * Vector3(input_vec.x, 0.0, input_vec.y)).normalized()

	var target_speed: float = walk_speed
	if _is_crouching:
		target_speed = crouch_speed
	elif not ui_modal_open and Input.is_action_pressed("sprint"):
		target_speed = sprint_speed

	var target_horizontal: Vector3 = wish_dir * target_speed
	var current_horizontal := Vector3(velocity.x, 0.0, velocity.z)

	var accel: float
	if is_on_floor():
		accel = ground_acceleration if wish_dir.length_squared() > 0.001 else ground_deceleration
	else:
		accel = air_acceleration

	current_horizontal = current_horizontal.move_toward(target_horizontal, accel * delta)
	velocity.x = current_horizontal.x
	velocity.z = current_horizontal.z

	move_and_slide()


func _update_crouch(delta: float) -> void:
	var wants_crouch: bool = _is_crouching if ui_modal_open else (_crouch_toggled if crouch_toggle_mode else Input.is_action_pressed("crouch"))

	if wants_crouch and not _is_crouching:
		_is_crouching = true
		_apply_capsule_height(crouch_height)
	elif not wants_crouch and _is_crouching:
		ceiling_check.force_shapecast_update()
		if not ceiling_check.is_colliding():
			_is_crouching = false
			_crouch_toggled = false
			_apply_capsule_height(standing_height)

	var current_height: float = crouch_height if _is_crouching else standing_height
	var target_eye_y: float = current_height - eye_offset_from_top
	head_pivot.position.y = lerpf(head_pivot.position.y, target_eye_y, clampf(crouch_transition_speed * delta, 0.0, 1.0))


func _apply_capsule_height(height_value: float) -> void:
	var capsule := body_collision.shape as CapsuleShape3D
	if capsule:
		capsule.height = height_value
	body_collision.position.y = height_value * 0.5


func _sync_ceiling_check() -> void:
	var sphere := ceiling_check.shape as SphereShape3D
	var r: float = sphere.radius if sphere else 0.32
	ceiling_check.position = Vector3(0.0, crouch_height - r, 0.0)
	ceiling_check.target_position = Vector3(0.0, maxf(0.0, standing_height - crouch_height), 0.0)


func get_eye_global_position() -> Vector3:
	return camera.global_position if camera != null else (global_position + Vector3(0.0, 1.5, 0.0))


func is_crouching() -> bool:
	return _is_crouching


func get_movement_noise_radius(walk_radius: float, sprint_radius: float) -> float:
	if not is_on_floor() and absf(velocity.y) > 1.2:
		return sprint_radius
	var h_spd: float = Vector2(velocity.x, velocity.z).length()
	if _is_crouching or h_spd < 0.65:
		return 0.0
	if h_spd > walk_speed + 0.8:
		return sprint_radius
	return lerpf(walk_radius * 0.6, walk_radius, clampf(h_spd / maxf(0.5, walk_speed), 0.0, 1.0))


func apply_camera_jolt(pitch_deg: float, roll_deg: float) -> void:
	_jolt_pitch_deg = clampf(_jolt_pitch_deg + pitch_deg, -18.0, 18.0)
	_jolt_roll_deg = clampf(_jolt_roll_deg + roll_deg, -18.0, 18.0)
	head_pivot.rotation_degrees.x = clampf(_pitch_degrees + _jolt_pitch_deg, -max_pitch_degrees, max_pitch_degrees)
	head_pivot.rotation_degrees.z = _jolt_roll_deg


func receive_ghost_hit(push_velocity: Vector3, smear_intensity: float = 1.0) -> void:
	velocity = Vector3(push_velocity.x, maxf(velocity.y, push_velocity.y), push_velocity.z)
	var roll_sign: float = -1.0 if fmod(float(Time.get_ticks_msec()), 2.0) < 1.0 else 1.0
	apply_camera_jolt(6.5, 8.5 * roll_sign)
	if physics_grabber != null and physics_grabber.get_held_body() != null:
		physics_grabber.release_held_prop()
	elif player_inventory != null and player_inventory.get_equipped_item() != null:
		player_inventory.drop_equipped_item()
	if damage_smear != null:
		damage_smear.trigger_damage_smear(smear_intensity)
