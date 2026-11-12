class_name PrintedPhotoItem
extends PickupItem

@export_group("Photo Print")
@export var photo_caption: String = ""
@export var subject_id: String = ""
@export var exposure_state: String = "clear"
@export var photo_texture: Texture2D
@export_range(0.0, 6.0, 0.1, "suffix:s") var develop_seconds: float = 1.8
@export var blank_paper_color: Color = Color(0.95, 0.93, 0.87, 1.0)

@onready var photo_image_mesh: MeshInstance3D = $PhotoImageMesh
@onready var develop_veil_mesh: MeshInstance3D = get_node_or_null("DevelopVeilMesh") as MeshInstance3D

var _photo_mat: StandardMaterial3D = null
var _veil_mat: StandardMaterial3D = null
var _develop_remaining: float = 0.0


func _ready() -> void:
	super._ready()
	if photo_image_mesh and photo_image_mesh.get_active_material(0) is StandardMaterial3D:
		_photo_mat = (photo_image_mesh.get_active_material(0) as StandardMaterial3D).duplicate()
		photo_image_mesh.material_override = _photo_mat
	if develop_veil_mesh and develop_veil_mesh.get_active_material(0) is StandardMaterial3D:
		_veil_mat = (develop_veil_mesh.get_active_material(0) as StandardMaterial3D).duplicate()
		develop_veil_mesh.material_override = _veil_mat
	_sync_photo_visuals()


func _process(delta: float) -> void:
	if _develop_remaining > 0.0:
		_develop_remaining = maxf(0.0, _develop_remaining - delta)
		_update_develop_veil()


func apply_photo_data(tex: Texture2D, caption: String = "", sub_id: String = "", exposure: String = "clear", animate_develop: bool = true) -> void:
	photo_texture = tex
	photo_caption = caption.strip_edges()
	subject_id = sub_id
	exposure_state = exposure
	prop_name = ("Photo: %s" % photo_caption) if not photo_caption.is_empty() else "Printed Photo"
	_develop_remaining = develop_seconds if (animate_develop and develop_seconds > 0.01) else 0.0
	_sync_photo_visuals()


func get_equipped_action_hint() -> String:
	return "[Photo Print]"


func _sync_photo_visuals() -> void:
	if _photo_mat:
		_photo_mat.albedo_texture = photo_texture
		_photo_mat.albedo_color = Color.WHITE if photo_texture != null else blank_paper_color
	_update_develop_veil()


func _update_develop_veil() -> void:
	if develop_veil_mesh == null or _veil_mat == null:
		return
	if _develop_remaining > 0.001 and develop_seconds > 0.01:
		var ratio: float = clampf(_develop_remaining / develop_seconds, 0.0, 1.0)
		develop_veil_mesh.visible = true
		_veil_mat.albedo_color = Color(blank_paper_color.r, blank_paper_color.g, blank_paper_color.b, ratio * 0.96)
	else:
		develop_veil_mesh.visible = false
