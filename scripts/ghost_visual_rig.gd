class_name GhostVisualRig
extends Node3D

@export_group("Aura Colors")
@export var calm_aura_color: Color = Color(0.45, 0.88, 1.0, 1.0)
@export var stealth_aura_color: Color = Color(0.62, 0.72, 0.95, 1.0)
@export var bluff_aura_color: Color = Color(1.0, 0.56, 0.18, 1.0)
@export var hunt_aura_color: Color = Color(1.0, 0.18, 0.16, 1.0)

@export_group("Presentation & Silhouette")
@export_range(0.0, 3.0, 0.05) var aura_intensity_scale: float = 1.0
@export_range(0.0, 0.15, 0.005, "suffix:m") var hover_bob_amplitude: float = 0.04
@export var loop_ambient_breath: bool = true
@export var body_material_override: Material = null

@export_group("Animation Overrides")
@export var idle_anim_override: String = ""
@export var walk_anim_override: String = ""
@export var run_anim_override: String = ""
@export var attack_anim_override: String = ""

@onready var aura_light: OmniLight3D = get_node_or_null("AuraLight") as OmniLight3D
@onready var breath_audio: AudioStreamPlayer3D = get_node_or_null("../AmbientBreathAudio") as AudioStreamPlayer3D
@onready var moan_audio: AudioStreamPlayer3D = get_node_or_null("../MoanAudio") as AudioStreamPlayer3D
@onready var growl_audio: AudioStreamPlayer3D = get_node_or_null("../GrowlAudio") as AudioStreamPlayer3D
@onready var laugh_audio: AudioStreamPlayer3D = get_node_or_null("../LaughAudio") as AudioStreamPlayer3D

var last_played_cue: String = ""

var _hover_time: float = 0.0
var _action_anim_timer: float = 0.0
var _anim_player: AnimationPlayer = null
var _anims: Dictionary = {"idle": "", "walk": "", "run": "", "attack": ""}


func _ready() -> void:
	if body_material_override != null:
		for child in find_children("*", "MeshInstance3D", true, false):
			(child as MeshInstance3D).material_override = body_material_override
	_setup_animations()
	if loop_ambient_breath and breath_audio and DisplayServer.get_name() != "headless":
		breath_audio.play()


func update_presentation(delta: float, horiz_speed: float, state_id: int, crouch_hide: bool) -> void:
	_hover_time += delta
	_action_anim_timer = maxf(0.0, _action_anim_timer - delta)
	var bob_y: float = (-0.22 if crouch_hide else 0.0) + sin(_hover_time * 3.1) * hover_bob_amplitude
	position.y = lerpf(position.y, bob_y, clampf(delta * 8.0, 0.0, 1.0))

	if aura_light != null:
		var col: Color = calm_aura_color
		var energy: float = 0.65
		if state_id == 5: # HUNT_CHASE
			col = hunt_aura_color
			energy = 1.9
		elif state_id == 4: # BLUFF_SCARE
			col = bluff_aura_color
			energy = 2.1
		elif state_id in [2, 3]: # FLEE_HIDE, STAGE_AMBUSH
			col = stealth_aura_color
			energy = 0.12 if crouch_hide else 0.32
		energy *= aura_intensity_scale
		aura_light.visible = energy > 0.005
		aura_light.light_color = aura_light.light_color.lerp(col, clampf(delta * 6.0, 0.0, 1.0))
		aura_light.light_energy = lerpf(aura_light.light_energy, energy, clampf(delta * 6.0, 0.0, 1.0))

	if _anim_player != null and _action_anim_timer <= 0.0:
		var want: String = String(_anims["run"]) if horiz_speed > 3.6 else (String(_anims["walk"]) if horiz_speed > 0.35 else String(_anims["idle"]))
		if want != "" and _anim_player.current_animation != want:
			_anim_player.play(want, 0.18)


func play_attack_swing() -> void:
	var atk: String = String(_anims["attack"])
	if _anim_player != null and atk != "":
		_anim_player.play(atk, 0.1)
		_action_anim_timer = 0.55


func play_breath_cue(pitch: float = 0.82) -> void:
	last_played_cue = "breath"
	_play_sfx(breath_audio, pitch)


func play_moan(pitch: float = 1.0) -> void:
	last_played_cue = "moan"
	_play_sfx(moan_audio, pitch)


func play_growl(pitch: float = 1.0) -> void:
	last_played_cue = "growl"
	_play_sfx(growl_audio, pitch)


func play_laugh(pitch: float = 1.0) -> void:
	last_played_cue = "laugh"
	_play_sfx(laugh_audio if laugh_audio != null else moan_audio, pitch)


func _setup_animations() -> void:
	_anim_player = find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim_player == null:
		return
	var list: PackedStringArray = _anim_player.get_animation_list()
	for anim_name: String in list:
		var low: String = anim_name.to_lower()
		if low == "idle":
			_anims["idle"] = anim_name
		elif low == "walk":
			_anims["walk"] = anim_name
		elif low in ["sprint", "run"]:
			_anims["run"] = anim_name
		elif low in ["push", "punch_cross"]:
			_anims["attack"] = anim_name
	for anim_name: String in list:
		var low: String = anim_name.to_lower()
		if low.contains("idle") and _anims["idle"] == "":
			_anims["idle"] = anim_name
		elif low.contains("walk") and _anims["walk"] == "":
			_anims["walk"] = anim_name
		elif (low.contains("sprint") or low.contains("run")) and _anims["run"] == "":
			_anims["run"] = anim_name
		elif low.contains("attack") and _anims["attack"] == "":
			_anims["attack"] = anim_name
	if idle_anim_override != "" and _anim_player.has_animation(idle_anim_override):
		_anims["idle"] = idle_anim_override
	if walk_anim_override != "" and _anim_player.has_animation(walk_anim_override):
		_anims["walk"] = walk_anim_override
	if run_anim_override != "" and _anim_player.has_animation(run_anim_override):
		_anims["run"] = run_anim_override
	if attack_anim_override != "" and _anim_player.has_animation(attack_anim_override):
		_anims["attack"] = attack_anim_override
	for key: String in ["idle", "walk", "run"]:
		var anim_id: String = String(_anims[key])
		if anim_id != "":
			var a: Animation = _anim_player.get_animation(anim_id)
			if a != null:
				a.loop_mode = Animation.LOOP_LINEAR


func _play_sfx(player_node: AudioStreamPlayer3D, pitch: float) -> void:
	if player_node != null and DisplayServer.get_name() != "headless":
		player_node.pitch_scale = pitch
		player_node.play()
