class_name PlayerTablet
extends CanvasLayer

@export_group("Scene References")
@export var player_body: PlayerController
@export var player_inventory: PlayerInventory

@export_group("Gallery & Colors")
@export_range(4, 64, 1) var max_saved_photos: int = 24
@export var printer_ready_color: Color = Color(0.36, 0.94, 0.66, 1.0)
@export var printer_busy_color: Color = Color(1.0, 0.74, 0.28, 1.0)
@export var printer_offline_color: Color = Color(0.58, 0.62, 0.7, 0.85)
@export var exposure_warn_color: Color = Color(1.0, 0.62, 0.34, 1.0)

@onready var printer_status_label: Label = $TabletBezel/Margin/RootVBox/HeaderRow/PrinterStatusLabel
@onready var close_button: Button = $TabletBezel/Margin/RootVBox/HeaderRow/CloseButton
@onready var gallery_title_label: Label = $TabletBezel/Margin/RootVBox/ContentRow/PhotosColumn/GalleryHeaderRow/GalleryTitleLabel
@onready var prev_button: Button = $TabletBezel/Margin/RootVBox/ContentRow/PhotosColumn/GalleryHeaderRow/PrevButton
@onready var photo_counter_label: Label = $TabletBezel/Margin/RootVBox/ContentRow/PhotosColumn/GalleryHeaderRow/PhotoCounterLabel
@onready var next_button: Button = $TabletBezel/Margin/RootVBox/ContentRow/PhotosColumn/GalleryHeaderRow/NextButton
@onready var delete_button: Button = $TabletBezel/Margin/RootVBox/ContentRow/PhotosColumn/GalleryHeaderRow/DeleteButton
@onready var photo_texture_rect: TextureRect = $TabletBezel/Margin/RootVBox/ContentRow/PhotosColumn/PhotoScreenFrame/PhotoTextureRect
@onready var empty_gallery_label: Label = $TabletBezel/Margin/RootVBox/ContentRow/PhotosColumn/PhotoScreenFrame/EmptyGalleryLabel
@onready var photo_quality_label: Label = $TabletBezel/Margin/RootVBox/ContentRow/PhotosColumn/PhotoQualityLabel
@onready var caption_edit: LineEdit = $TabletBezel/Margin/RootVBox/ContentRow/PhotosColumn/CaptionEdit
@onready var print_button: Button = $TabletBezel/Margin/RootVBox/ContentRow/PhotosColumn/PrintRow/PrintButton
@onready var notes_edit: TextEdit = $TabletBezel/Margin/RootVBox/ContentRow/NotesColumn/NotesEdit

var is_open: bool = false

var _photos: Array[Dictionary] = []
var _selected_index: int = -1
var _next_photo_number: int = 1
var _nearest_printer: PhotoPrinter = null
var _updating_caption_field: bool = false

func _ready() -> void:
	close_button.pressed.connect(func() -> void: set_tablet_open(false))
	prev_button.pressed.connect(func() -> void: _step_photo(-1))
	next_button.pressed.connect(func() -> void: _step_photo(1))
	delete_button.pressed.connect(_delete_selected_photo)
	print_button.pressed.connect(_print_selected_photo)
	caption_edit.text_changed.connect(_on_caption_edited)
	set_tablet_open(false)

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_tablet") and not event.is_echo():
		set_tablet_open(not is_open)
		get_viewport().set_input_as_handled()
	elif is_open and event.is_action_pressed("toggle_mouse_capture") and not event.is_echo():
		set_tablet_open(false)
		get_viewport().set_input_as_handled()

func _process(_delta: float) -> void:
	if is_open:
		_refresh_printer_ui()

func set_tablet_open(open_now: bool) -> void:
	is_open = open_now
	visible = is_open
	if player_body:
		player_body.ui_modal_open = is_open
	if not is_open and is_inside_tree():
		get_viewport().gui_release_focus()
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if is_open else Input.MOUSE_MODE_CAPTURED
	if is_open:
		_refresh_gallery_ui()
		_refresh_printer_ui()

func add_captured_photo(tex: Texture2D, meta: Dictionary = {}) -> int:
	if tex == null:
		return -1
	if _photos.size() >= max_saved_photos:
		_photos.pop_front()
	var num: int = _next_photo_number
	_next_photo_number += 1
	var sub_title: String = String(meta.get("subject_title", "")).strip_edges()
	var default_cap: String = sub_title if not sub_title.is_empty() else ("Photo #%d" % num)
	_photos.append({
		"number": num,
		"texture": tex,
		"caption": default_cap,
		"subject_id": String(meta.get("subject_id", "")),
		"subject_title": sub_title,
		"exposure": String(meta.get("exposure", "clear")),
	})
	_selected_index = _photos.size() - 1
	if is_open:
		_refresh_gallery_ui()
		_refresh_printer_ui()
	return num

func get_photo_count() -> int: return _photos.size()

func _step_photo(step: int) -> void:
	if _photos.is_empty():
		return
	_selected_index = posmod(_selected_index + step, _photos.size())
	_refresh_gallery_ui()
	_refresh_printer_ui()

func _delete_selected_photo() -> void:
	if _selected_index < 0 or _selected_index >= _photos.size():
		return
	_photos.remove_at(_selected_index)
	_selected_index = clampi(_selected_index, 0, _photos.size() - 1) if not _photos.is_empty() else -1
	_refresh_gallery_ui()
	_refresh_printer_ui()

func _on_caption_edited(new_text: String) -> void:
	if _updating_caption_field or _selected_index < 0 or _selected_index >= _photos.size():
		return
	_photos[_selected_index]["caption"] = new_text

func _print_selected_photo() -> void:
	if _selected_index < 0 or _selected_index >= _photos.size():
		return
	_nearest_printer = _find_nearest_printer()
	if _nearest_printer == null or not _nearest_printer.can_accept_print():
		_refresh_printer_ui()
		return
	var entry: Dictionary = _photos[_selected_index]
	var tex := entry["texture"] as Texture2D
	var cap: String = String(entry["caption"]).strip_edges()
	var sub_id: String = String(entry.get("subject_id", ""))
	var exp_state: String = String(entry.get("exposure", "clear"))
	if _nearest_printer.start_print_job(tex, cap, sub_id, exp_state):
		if player_inventory:
			player_inventory.show_feedback("Printing '%s' at %s" % [cap if not cap.is_empty() else "Photo", _nearest_printer.printer_name], false)
		_refresh_printer_ui()

func _find_nearest_printer() -> PhotoPrinter:
	if player_body == null or not is_inside_tree():
		return null
	var origin: Vector3 = player_body.global_position
	var best: PhotoPrinter = null
	var best_dist: float = INF
	for node in get_tree().get_nodes_in_group("photo_printers"):
		if node is PhotoPrinter:
			var p := node as PhotoPrinter
			var d: float = origin.distance_to(p.global_position)
			if d <= p.wireless_print_range and d < best_dist:
				best = p
				best_dist = d
	return best

func _refresh_gallery_ui() -> void:
	var total: int = _photos.size()
	gallery_title_label.text = "CAPTURED PHOTOS (%d/%d)" % [total, max_saved_photos]
	var has_photos: bool = total > 0 and _selected_index >= 0 and _selected_index < total
	prev_button.disabled = total <= 1
	next_button.disabled = total <= 1
	delete_button.disabled = not has_photos
	caption_edit.editable = has_photos
	empty_gallery_label.visible = not has_photos
	photo_texture_rect.visible = has_photos

	_updating_caption_field = true
	if has_photos:
		var entry: Dictionary = _photos[_selected_index]
		photo_counter_label.text = "%d / %d" % [_selected_index + 1, total]
		photo_texture_rect.texture = entry["texture"] as Texture2D
		caption_edit.text = String(entry["caption"])
		var sub_txt: String = String(entry.get("subject_title", ""))
		if sub_txt.is_empty():
			sub_txt = "General Scene"
		var exp_raw: String = String(entry.get("exposure", "clear"))
		var exp_txt: String = "Clear"
		if exp_raw == "washed_out":
			exp_txt = "Washed Out (Flash Glare — Try [F] Flash OFF)"
		elif exp_raw == "too_dark":
			exp_txt = "Too Dark (Try [F] Flash ON)"
		photo_quality_label.text = "Subject: %s   •   Exposure: %s" % [sub_txt, exp_txt]
		photo_quality_label.modulate = printer_ready_color if exp_raw == "clear" else exposure_warn_color
	else:
		photo_counter_label.text = "0 / 0"
		photo_texture_rect.texture = null
		caption_edit.text = ""
		photo_quality_label.text = "Subject: —   •   Exposure: —"
		photo_quality_label.modulate = printer_offline_color
	_updating_caption_field = false

func _refresh_printer_ui() -> void:
	_nearest_printer = _find_nearest_printer()
	var has_photo: bool = not _photos.is_empty() and _selected_index >= 0
	if _nearest_printer == null:
		printer_status_label.text = "Printer: Out of Range"
		printer_status_label.modulate = printer_offline_color
		print_button.disabled = true
		print_button.text = "Move Near a Photo Printer to Print"
	elif _nearest_printer.is_printing():
		printer_status_label.text = "Printer Busy: %s..." % _nearest_printer.printer_name
		printer_status_label.modulate = printer_busy_color
		print_button.disabled = true
		print_button.text = "Printing Photo..."
	else:
		var dist: float = player_body.global_position.distance_to(_nearest_printer.global_position) if player_body else 0.0
		printer_status_label.text = "Printer Ready: %s (%.1fm)" % [_nearest_printer.printer_name, dist]
		printer_status_label.modulate = printer_ready_color
		print_button.disabled = not has_photo
		print_button.text = "Print Photo to %s" % _nearest_printer.printer_name if has_photo else "Take a Photo First to Print"
