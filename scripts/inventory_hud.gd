class_name InventoryHUD
extends CanvasLayer

@export_group("Slot Colors")
@export var empty_bg_color: Color = Color(0.08, 0.09, 0.12, 0.66)
@export var filled_bg_color: Color = Color(0.13, 0.16, 0.21, 0.88)
@export var active_bg_color: Color = Color(0.19, 0.24, 0.33, 0.95)
@export var inactive_border_color: Color = Color(0.32, 0.36, 0.44, 0.65)
@export var active_border_color: Color = Color(0.98, 0.86, 0.38, 1.0)
@export var empty_text_color: Color = Color(0.55, 0.58, 0.65, 0.62)
@export var filled_text_color: Color = Color(0.95, 0.97, 1.0, 0.96)
@export var empty_accent_color: Color = Color(0.26, 0.29, 0.35, 0.45)

@export_group("Feedback Toast")
@export_range(0.5, 6.0, 0.25, "suffix:s") var feedback_duration: float = 2.2
@export var feedback_ok_color: Color = Color(0.42, 0.96, 0.62, 1.0)
@export var feedback_error_color: Color = Color(0.98, 0.48, 0.36, 1.0)

@onready var feedback_label: Label = $HUDRoot/BottomDock/FeedbackLabel
@onready var equipped_hint_label: Label = $HUDRoot/BottomDock/EquippedHintLabel
@onready var hotbar_row: HBoxContainer = $HUDRoot/BottomDock/HotbarRow

var _slot_panels: Array[PanelContainer] = []
var _slot_styles: Array[StyleBoxFlat] = []
var _slot_accents: Array[ColorRect] = []
var _slot_names: Array[Label] = []
var _slot_keys: Array[Label] = []
var _feedback_timer: float = 0.0


func _ready() -> void:
	add_to_group("inventory_hud")
	for child in hotbar_row.get_children():
		if child is PanelContainer:
			var panel := child as PanelContainer
			_slot_panels.append(panel)
			var base_style := panel.get_theme_stylebox("panel") as StyleBoxFlat
			var unique_style: StyleBoxFlat = base_style.duplicate() if base_style else StyleBoxFlat.new()
			panel.add_theme_stylebox_override("panel", unique_style)
			_slot_styles.append(unique_style)
			_slot_accents.append(panel.get_node("Margin/VBox/TopRow/AccentSwatch") as ColorRect)
			_slot_keys.append(panel.get_node("Margin/VBox/TopRow/SlotKeyLabel") as Label)
			_slot_names.append(panel.get_node("Margin/VBox/ItemNameLabel") as Label)
	feedback_label.visible = false
	equipped_hint_label.visible = false


func _process(delta: float) -> void:
	if _feedback_timer > 0.0:
		_feedback_timer = maxf(0.0, _feedback_timer - delta)
		if _feedback_timer <= 0.35:
			feedback_label.modulate.a = _feedback_timer / 0.35
		if _feedback_timer <= 0.0:
			feedback_label.visible = false


func refresh_hotbar(slots: Array[PickupItem], active_slot: int) -> void:
	if not is_node_ready():
		return

	var any_item: bool = false
	for i in range(_slot_panels.size()):
		if i >= slots.size():
			_slot_panels[i].visible = false
			continue
		_slot_panels[i].visible = true
		var item: PickupItem = slots[i]
		var is_active: bool = (i == active_slot)
		var style: StyleBoxFlat = _slot_styles[i]

		if item != null:
			any_item = true
			style.bg_color = active_bg_color if is_active else filled_bg_color
			_slot_accents[i].color = item.slot_accent_color
			_slot_names[i].text = item.prop_name
			_slot_names[i].modulate = filled_text_color
		else:
			style.bg_color = active_bg_color.darkened(0.28) if is_active else empty_bg_color
			_slot_accents[i].color = empty_accent_color
			_slot_names[i].text = "Empty"
			_slot_names[i].modulate = empty_text_color

		var border_col: Color = active_border_color if is_active else inactive_border_color
		var bw: int = 2 if is_active else 1
		style.border_color = border_col
		style.set_border_width_all(bw)
		_slot_keys[i].modulate = active_border_color if is_active else filled_text_color

	if active_slot >= 0 and active_slot < slots.size() and slots[active_slot] != null:
		var eq: PickupItem = slots[active_slot]
		var action_hint: String = eq.get_equipped_action_hint()
		var prefix: String = ("%s   " % action_hint) if not action_hint.is_empty() else ""
		equipped_hint_label.text = "%s   •   %s[G] Throw   [Q] Drop   [%d] Holster" % [eq.prop_name, prefix, active_slot + 1]
		equipped_hint_label.visible = true
	elif any_item:
		equipped_hint_label.text = "Hands Holstered / Empty   •   [1-%d / Scroll] Equip Slot" % slots.size()
		equipped_hint_label.visible = true
	else:
		equipped_hint_label.visible = false


func show_feedback(message: String, is_error: bool = false) -> void:
	if not is_node_ready():
		return
	feedback_label.text = message
	feedback_label.modulate = feedback_error_color if is_error else feedback_ok_color
	feedback_label.modulate.a = 1.0
	feedback_label.visible = true
	_feedback_timer = feedback_duration
