class_name InteractionReticle
extends CanvasLayer

enum ReticleState {
	IDLE,
	HOVER_GRABBABLE,
	HOLDING,
	BLOCKED,
}

@export_group("Appearance")
@export var show_prompt_text: bool = true
@export var idle_color: Color = Color(1.0, 1.0, 1.0, 0.45)
@export var hover_color: Color = Color(1.0, 0.86, 0.32, 0.95)
@export var holding_color: Color = Color(0.42, 0.95, 0.72, 0.88)
@export var blocked_color: Color = Color(0.95, 0.42, 0.35, 0.9)

@export_group("Dot Sizes")
@export_range(2.0, 24.0, 1.0, "suffix:px") var idle_size: float = 6.0
@export_range(2.0, 24.0, 1.0, "suffix:px") var hover_size: float = 11.0
@export_range(2.0, 24.0, 1.0, "suffix:px") var holding_size: float = 8.0
@export_range(2.0, 24.0, 1.0, "suffix:px") var blocked_size: float = 9.0

@onready var reticle_dot: Panel = $HUDRoot/CenterContainer/ReticleDot
@onready var prompt_label: Label = $HUDRoot/PromptLabel

var _current_state: ReticleState = ReticleState.IDLE
var _current_prompt: String = ""


func _ready() -> void:
	_apply_visuals(ReticleState.IDLE, "")


func set_reticle_state(state: ReticleState, prompt_text: String = "") -> void:
	if state == _current_state and prompt_text == _current_prompt:
		return
	_current_state = state
	_current_prompt = prompt_text
	_apply_visuals(state, prompt_text)


func _apply_visuals(state: ReticleState, prompt_text: String) -> void:
	if not is_node_ready():
		return

	var dot_px: float = idle_size
	var dot_col: Color = idle_color

	match state:
		ReticleState.HOVER_GRABBABLE:
			dot_px = hover_size
			dot_col = hover_color
		ReticleState.HOLDING:
			dot_px = holding_size
			dot_col = holding_color
		ReticleState.BLOCKED:
			dot_px = blocked_size
			dot_col = blocked_color

	reticle_dot.custom_minimum_size = Vector2(dot_px, dot_px)
	reticle_dot.self_modulate = dot_col

	if show_prompt_text and not prompt_text.is_empty():
		prompt_label.text = prompt_text
		prompt_label.visible = true
	else:
		prompt_label.text = ""
		prompt_label.visible = false
