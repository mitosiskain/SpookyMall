class_name BatteryCell
extends PickupItem

@export_group("Battery Charge")
@export_range(0.0, 1.0, 0.01) var charge_ratio: float = 1.0:
	set(value):
		charge_ratio = clampf(value, 0.0, 1.0)
		if is_node_ready():
			_update_diegetic_visuals()

@export var charged_name: String = "Battery Cell Pack"
@export var dead_name: String = "Dead Battery Cell"

@export_group("Diegetic Band Colors")
@export var full_band_color: Color = Color(0.38, 0.86, 0.52, 1.0)
@export var low_band_color: Color = Color(0.95, 0.68, 0.20, 1.0)
@export var dead_band_color: Color = Color(0.24, 0.13, 0.13, 1.0)
@export_range(0.0, 2.0, 0.05) var band_emission_energy: float = 0.55

@onready var band_mesh: MeshInstance3D = get_node_or_null("BandMesh") as MeshInstance3D

var _band_mat: StandardMaterial3D = null


func _ready() -> void:
	if not is_dead() and not prop_name.is_empty() and prop_name != dead_name:
		charged_name = prop_name
	if band_mesh and band_mesh.get_active_material(0) is StandardMaterial3D:
		_band_mat = (band_mesh.get_active_material(0) as StandardMaterial3D).duplicate()
		band_mesh.material_override = _band_mat
	_update_diegetic_visuals()


func is_dead() -> bool:
	return charge_ratio <= 0.005


func set_charge_ratio(new_ratio: float) -> void:
	charge_ratio = clampf(new_ratio, 0.0, 1.0)
	_update_diegetic_visuals()


static func reload_chamber(inv: PlayerInventory, has_bat: bool, cur_charge: float, bat_prefab: PackedScene) -> Dictionary:
	var best: BatteryCell = null
	for s in inv.get_slots():
		if s is BatteryCell and not (s as BatteryCell).is_dead() and (best == null or (s as BatteryCell).charge_ratio > best.charge_ratio):
			best = s as BatteryCell
	if best != null and (not has_bat or best.charge_ratio > cur_charge + 0.005):
		var incoming: float = best.charge_ratio
		if has_bat:
			best.set_charge_ratio(cur_charge)
			inv.refresh_hud()
		else:
			best.consume_key()
		return {"action": "swapped", "has_battery": true, "charge": incoming}
	if has_bat:
		if bat_prefab != null:
			var sp: Node = bat_prefab.instantiate()
			if sp is BatteryCell:
				(sp as BatteryCell).set_charge_ratio(cur_charge)
			if sp is PickupItem:
				inv.eject_item_in_front(sp as PickupItem)
		return {"action": "ejected", "has_battery": false, "charge": 0.0}
	return {"action": "empty", "has_battery": false, "charge": 0.0}


func _update_diegetic_visuals() -> void:
	if is_dead():
		prop_name = dead_name
		slot_accent_color = Color(0.48, 0.24, 0.24, 1.0)
	else:
		prop_name = charged_name
		slot_accent_color = full_band_color.lerp(low_band_color, clampf(1.0 - charge_ratio * 1.4, 0.0, 1.0))

	if _band_mat == null:
		return

	if is_dead():
		_band_mat.albedo_color = dead_band_color
		_band_mat.emission_enabled = false
	else:
		var col: Color
		if charge_ratio >= 0.35:
			var t: float = clampf((charge_ratio - 0.35) / 0.65, 0.0, 1.0)
			col = low_band_color.lerp(full_band_color, t)
		else:
			var t: float = clampf(charge_ratio / 0.35, 0.0, 1.0)
			col = dead_band_color.lerp(low_band_color, t)
		_band_mat.albedo_color = col
		_band_mat.emission_enabled = true
		_band_mat.emission = col
		_band_mat.emission_energy_multiplier = band_emission_energy * lerpf(0.25, 1.0, charge_ratio)
