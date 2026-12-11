class_name PlayerInventory
extends Node3D

@export_group("Hotbar")
@export_range(1, 4, 1) var slot_count: int = 4
@export var auto_equip_when_hands_empty: bool = true

@export_group("Hand Pose")
@export var hand_rest_offset: Vector3 = Vector3(0.28, -0.22, -0.48)
@export_range(4.0, 30.0, 0.5) var hand_transition_speed: float = 14.0

@export_group("Drop & Throw Feel")
@export_range(0.4, 1.8, 0.05, "suffix:m") var spawn_distance: float = 0.9
@export_range(0.0, 8.0, 0.2, "suffix:m/s") var drop_forward_speed: float = 2.2
@export_range(0.0, 3.0, 0.1, "suffix:m/s") var drop_upward_boost: float = 0.6
@export_range(2.0, 25.0, 0.5, "suffix:m/s") var throw_base_speed: float = 11.0
@export_range(0.0, 4.0, 0.1, "suffix:m/s") var throw_upward_boost: float = 1.05

@export_group("Scene References")
@export var player_body: PlayerController
@export var physics_grabber: PhysicsGrabber
@export var inventory_hud: InventoryHUD
@export var player_tablet: Node

@onready var reach_ray: RayCast3D = $ReachRay
@onready var hand_item_pivot: Node3D = $HandItemPivot
@onready var hand_contact_area: Area3D = $HandItemPivot/HandContactArea
@onready var stowed_items_root: Node3D = $StowedItems
@onready var shoulder_mount: Marker3D = get_node_or_null("ShoulderMount") as Marker3D

var _slots: Array[PickupItem] = []
var _active_slot: int = 0
var _last_equipped_item: PickupItem = null
var _recent_drop_body: RigidBody3D = null
var _drop_exception_timer: float = 0.0

func _ready() -> void:
	_slots.resize(slot_count)
	hand_item_pivot.position = hand_rest_offset
	reach_ray.target_position = Vector3(0.0, 0.0, -spawn_distance)
	if player_body:
		reach_ray.add_exception(player_body)
	if physics_grabber and not physics_grabber.request_stow_held_item.is_connected(_on_grabber_request_stow):
		physics_grabber.request_stow_held_item.connect(_on_grabber_request_stow)
	_sync_equipped_visuals(true)
	_push_hud_state()

func _unhandled_input(event: InputEvent) -> void:
	if DisplayServer.get_name() != "headless" and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var eq: PickupItem = get_equipped_item()
	if eq != null and eq.handle_equipped_input(event, self):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("use_item"):
		if eq != null and eq.use_equipped(self):
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("reload_item"):
		if eq != null and eq.reload_equipped(self):
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("stow_item"):
		_handle_stow_input()
		return
	if event.is_action_pressed("drop_item"):
		drop_equipped_item()
		return
	if event.is_action_pressed("throw_prop"):
		var grabber_busy: bool = physics_grabber != null and (physics_grabber.get_held_body() != null or physics_grabber.get_active_door() != null)
		if not grabber_busy and eq != null:
			throw_equipped_item()
			get_viewport().set_input_as_handled()
			return
	for i in range(slot_count):
		if event.is_action_pressed("hotbar_slot_%d" % (i + 1)):
			select_or_toggle_slot(i)
			return
	if event.is_action_pressed("hotbar_next"):
		_cycle_slot(1)
	elif event.is_action_pressed("hotbar_prev"):
		_cycle_slot(-1)

func _physics_process(delta: float) -> void:
	if _drop_exception_timer > 0.0:
		_drop_exception_timer = maxf(0.0, _drop_exception_timer - delta)
		if _drop_exception_timer <= 0.0 and is_instance_valid(_recent_drop_body) and player_body:
			_recent_drop_body.remove_collision_exception_with(player_body)
			player_body.remove_collision_exception_with(_recent_drop_body)
			_recent_drop_body = null

	var blend: float = clampf(hand_transition_speed * delta, 0.0, 1.0)
	hand_item_pivot.position = hand_item_pivot.position.lerp(hand_rest_offset, blend)
	var eq: PickupItem = get_equipped_item()
	if eq != null:
		var r: Vector3 = eq.get_active_hand_rotation_degrees()
		var target_basis := Basis.from_euler(Vector3(deg_to_rad(r.x), deg_to_rad(r.y), deg_to_rad(r.z)))
		eq.basis = eq.basis.orthonormalized().slerp(target_basis, blend)
		eq.position = eq.position.lerp(eq.get_active_hand_offset(), blend)

func has_free_slot() -> bool: return _find_target_stow_slot() != -1
func get_slots() -> Array[PickupItem]: return _slots
func refresh_hud() -> void: _push_hud_state()

func get_equipped_item() -> PickupItem:
	if _active_slot < 0 or _active_slot >= _slots.size():
		return null
	return _slots[_active_slot] if is_instance_valid(_slots[_active_slot]) else null

func select_or_toggle_slot(slot_idx: int) -> void:
	if slot_idx < 0 or slot_idx >= _slots.size():
		return
	_active_slot = -1 if _active_slot == slot_idx else slot_idx
	_sync_equipped_visuals(false)
	_push_hud_state()

func eject_item_in_front(item: PickupItem) -> void:
	if item != null:
		_place_item_in_front(item, drop_forward_speed * 0.9, drop_upward_boost * 0.5, false)

func show_feedback(message: String, is_error: bool = false) -> void:
	if inventory_hud:
		inventory_hud.show_feedback(message, is_error)

func try_stow_item(item: PickupItem) -> bool:
	if item == null or not is_instance_valid(item) or not item.stowable or item.is_stowed:
		return false
	var target_slot: int = _find_target_stow_slot()
	if target_slot == -1:
		show_feedback("Hotbar Full (4/4)", true)
		return false
	if physics_grabber and physics_grabber.get_held_body() == item:
		physics_grabber.release_held_prop()
	var hands_were_empty: bool = (get_equipped_item() == null)
	item.enter_stowed_state()
	if not item.consumed.is_connected(_on_stowed_item_consumed):
		item.consumed.connect(_on_stowed_item_consumed)
	_slots[target_slot] = item
	if auto_equip_when_hands_empty and hands_were_empty:
		_active_slot = target_slot
	_sync_equipped_visuals(true)
	_push_hud_state()
	return true

func drop_equipped_item() -> void: _release_equipped_to_world(drop_forward_speed, drop_upward_boost, false)
func throw_equipped_item() -> void:
	var eq: PickupItem = get_equipped_item()
	if eq != null:
		eq.mark_thrown_by_player()
	_release_equipped_to_world(throw_base_speed, throw_upward_boost, true)

func _release_equipped_to_world(forward_speed: float, upward_boost: float, scale_by_mass: bool) -> void:
	var item: PickupItem = get_equipped_item()
	if item == null:
		return
	_slots[_active_slot] = null
	if item.consumed.is_connected(_on_stowed_item_consumed):
		item.consumed.disconnect(_on_stowed_item_consumed)
	_place_item_in_front(item, forward_speed, upward_boost, scale_by_mass)
	_sync_equipped_visuals(false)
	_push_hud_state()

func _place_item_in_front(item: PickupItem, forward_speed: float, upward_boost: float, scale_by_mass: bool) -> void:
	reach_ray.target_position = Vector3(0.0, 0.0, -spawn_distance)
	reach_ray.force_raycast_update()
	var safe_dist: float = spawn_distance
	if reach_ray.is_colliding():
		safe_dist = clampf(global_position.distance_to(reach_ray.get_collision_point()) - 0.18, 0.26, spawn_distance)
	var forward_dir: Vector3 = -global_basis.z.normalized()
	var drop_pos: Vector3 = global_position + forward_dir * safe_dist + Vector3(0.0, -0.08, 0.0)
	var flat_yaw: Basis = player_body.global_basis.orthonormalized() if player_body else global_basis.orthonormalized()
	var scene_root: Node = get_tree().current_scene if get_tree().current_scene else get_parent()
	if item.get_parent() == null:
		scene_root.add_child(item)
	else:
		item.reparent(scene_root, false)
	item.exit_stowed_state(Transform3D(flat_yaw, drop_pos))
	if player_body:
		if is_instance_valid(_recent_drop_body):
			_recent_drop_body.remove_collision_exception_with(player_body)
			player_body.remove_collision_exception_with(_recent_drop_body)
		item.add_collision_exception_with(player_body)
		player_body.add_collision_exception_with(item)
		_recent_drop_body = item
		_drop_exception_timer = 0.25
	var final_speed: float = (forward_speed / pow(maxf(item.mass, 0.25), 0.35)) if scale_by_mass else forward_speed
	var carry_vel: Vector3 = (player_body.velocity * 0.45) if player_body else Vector3.ZERO
	item.linear_velocity = forward_dir * final_speed + Vector3(0.0, upward_boost, 0.0) + carry_vel

func _on_stowed_item_consumed(item: PickupItem) -> void:
	for i in range(_slots.size()):
		if _slots[i] == item:
			_slots[i] = null
	_sync_equipped_visuals(false)
	_push_hud_state()

func _on_grabber_request_stow(item: PickupItem) -> void: try_stow_item(item)

func _handle_stow_input() -> void:
	if physics_grabber == null:
		return
	var held: RigidBody3D = physics_grabber.get_held_body()
	if held is PickupItem and (held as PickupItem).stowable:
		try_stow_item(held as PickupItem)
		return
	var hovered: Object = physics_grabber.get_hovered_collider()
	if hovered is PickupItem and (hovered as PickupItem).stowable:
		try_stow_item(hovered as PickupItem)
	elif hovered != null and hovered.has_method("interact") and (not hovered.has_method("can_interact") or bool(hovered.call("can_interact"))):
		hovered.call("interact")

func _cycle_slot(step: int) -> void:
	if _slots.is_empty():
		return
	_active_slot = (0 if step > 0 else (_slots.size() - 1)) if _active_slot < 0 else posmod(_active_slot + step, _slots.size())
	_sync_equipped_visuals(false)
	_push_hud_state()

func _find_target_stow_slot() -> int:
	if _active_slot >= 0 and _active_slot < _slots.size() and _slots[_active_slot] == null:
		return _active_slot
	for i in range(_slots.size()):
		if _slots[i] == null:
			return i
	return -1

func _sync_equipped_visuals(snap_pose: bool) -> void:
	var new_eq: PickupItem = get_equipped_item()
	if _last_equipped_item != new_eq:
		if is_instance_valid(_last_equipped_item):
			_last_equipped_item.on_unequipped()
		_last_equipped_item = new_eq
		if new_eq != null:
			new_eq.on_equipped(self)
	for i in range(_slots.size()):
		var item: PickupItem = _slots[i]
		if item == null or not is_instance_valid(item):
			continue
		if i == _active_slot:
			item.set_holstered_visuals(false)
			if item.get_parent() != hand_item_pivot:
				item.reparent(hand_item_pivot, false)
				snap_pose = true
			item.visible = true
			if snap_pose:
				item.position = item.hand_offset
				item.rotation_degrees = item.hand_rotation_degrees
		elif item.keep_stowed_node_active() and shoulder_mount != null:
			if item.get_parent() != shoulder_mount:
				item.reparent(shoulder_mount, false)
			item.visible = true
			item.set_holstered_visuals(true)
			item.position = Vector3.ZERO
			item.rotation_degrees = Vector3.ZERO
		else:
			item.set_holstered_visuals(false)
			if item.get_parent() != stowed_items_root:
				item.reparent(stowed_items_root, false)
			item.visible = false
			item.position = Vector3.ZERO

func _push_hud_state() -> void:
	if physics_grabber:
		physics_grabber.can_stow_items = has_free_slot()
		physics_grabber.equipped_hotbar_item = get_equipped_item()
	if inventory_hud:
		inventory_hud.refresh_hotbar(_slots, _active_slot)
