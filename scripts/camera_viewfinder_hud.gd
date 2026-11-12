class_name CameraViewfinderHUD
extends CanvasLayer

@export var flash_on_color: Color = Color(0.32, 0.88, 1.0, 1.0)
@export var flash_off_color: Color = Color(0.65, 0.7, 0.78, 0.85)
@export var warn_color: Color = Color(1.0, 0.68, 0.18, 1.0)

@onready var viewfinder_root: Control = $ViewfinderRoot
@onready var flash_mode_label: Label = $ViewfinderRoot/FlashModeLabel
@onready var finder_led_pip: ColorRect = $ViewfinderRoot/FinderLedPip
@onready var shutter_blink_rect: ColorRect = $ViewfinderRoot/ShutterBlinkRect

var _blink_alpha: float = 0.0


func _ready() -> void:
	visible = false


func _process(delta: float) -> void:
	if _blink_alpha > 0.0:
		_blink_alpha = maxf(0.0, _blink_alpha - delta * 4.5)
		shutter_blink_rect.color.a = _blink_alpha


func trigger_shutter_blink(peak_alpha: float) -> void:
	_blink_alpha = peak_alpha
	shutter_blink_rect.color.a = _blink_alpha


func update_overlay(aim_blend: float, powered: bool, flash_enabled: bool, led_color: Color, led_lit: bool) -> void:
	visible = aim_blend > 0.52
	if not visible:
		return
	viewfinder_root.modulate.a = clampf((aim_blend - 0.52) / 0.35, 0.0, 1.0)
	finder_led_pip.color = led_color if led_lit else Color(0.18, 0.2, 0.22, 0.75)
	if not powered:
		flash_mode_label.text = "BATTERY EMPTY  [R]"
		flash_mode_label.modulate = warn_color
	elif flash_enabled:
		flash_mode_label.text = "FLASH: ON  [F]"
		flash_mode_label.modulate = flash_on_color
	else:
		flash_mode_label.text = "FLASH: OFF  [F]"
		flash_mode_label.modulate = flash_off_color
