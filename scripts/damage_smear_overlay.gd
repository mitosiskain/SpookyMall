class_name DamageSmearOverlay
extends CanvasLayer

@export_group("Smear Timing & Intensity")
@export_range(0.15, 1.0, 0.05) var max_smear_alpha: float = 0.9
@export_range(0.05, 1.5, 0.05, "suffix:s") var peak_hold_seconds: float = 0.32
@export_range(0.3, 4.0, 0.1, "suffix:s") var fade_out_seconds: float = 1.65
@export var smear_tint: Color = Color(1.0, 0.92, 0.92, 1.0)

@onready var smear_root: Control = $SmearRoot
@onready var streaks: Array[Control] = [
	$SmearRoot/TopLeftSmear,
	$SmearRoot/TopRightSmear,
	$SmearRoot/BottomLeftSmear,
	$SmearRoot/BottomRightSmear,
	$SmearRoot/LeftSideStreak,
	$SmearRoot/RightSideStreak,
]

var _current_level: float = 0.0
var _hold_timer: float = 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_current_level = 0.0
	_apply_alpha(0.0)


func _process(delta: float) -> void:
	if _current_level <= 0.001:
		if smear_root.visible:
			_apply_alpha(0.0)
		return

	if _hold_timer > 0.0:
		_hold_timer = maxf(0.0, _hold_timer - delta)
	else:
		var rate: float = 1.0 / maxf(0.15, fade_out_seconds)
		_current_level = maxf(0.0, _current_level - rate * delta)

	var eased: float = _current_level * _current_level * (3.0 - 2.0 * _current_level)
	_apply_alpha(eased * max_smear_alpha)


func trigger_damage_smear(intensity: float = 1.0) -> void:
	_current_level = clampf(maxf(_current_level, intensity), 0.2, 1.0)
	_hold_timer = peak_hold_seconds
	for st in streaks:
		if st != null:
			st.modulate.a = _rng.randf_range(0.58, 1.0)
	_apply_alpha(_current_level * max_smear_alpha)


func _apply_alpha(alpha_val: float) -> void:
	if smear_root == null:
		return
	smear_root.visible = alpha_val > 0.002
	smear_root.modulate = Color(smear_tint.r, smear_tint.g, smear_tint.b, clampf(alpha_val, 0.0, 1.0))
