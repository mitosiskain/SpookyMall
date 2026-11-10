@tool
class_name PetGhostSystem
extends Node3D
## Megamall Anomaly — Pet Ghost Creature Capture, Taming, Care/Feeding & Combat Companion System.
##
## Core Rules:
## 1. Store Ghosts (human spirits bound to retail stores) CANNOT be tamed as pets.
## 2. Wild Creature Ghosts (`WildCreatureGhost`: Spectral Bat, Phantom Cat, Ectoplasm Hound) roam the mall,
##    can be weakened with the `Proton Ray Gun`, and are sucked into a deployed `Ectoplasm Canister`.
## 3. Taking a Filled Creature Canister to the `PetGhostTamingStation` places the creature into the
##    Containment & Bonding Dome, where players calm/feed it (`0% -> 100%`) to tame it into a loyal
##    `TamedPetGhostCompanion` (and get their empty `Ectoplasm Canister` back!).
## 4. Tamed Pet Ghosts follow the player (or perch on the `Equipment Push Cart`), warn before Store Ghost hunts,
##    intercept/body-block hunting Store Ghosts as a Hunt Protector Decoy, and actively attack Store Ghosts
##    to deal real HP damage!
## 5. Feeding the Pet Ghost `ecto_treat`, `mall_snack`, or gifting a `spirit_trinket` boosts its Bond/Mood (`0-100%`),
##    recharges its active ability, and grants a `1.5x` Supercharged Spectral Damage buff!

const SPECIES_CATALOG: Dictionary = {
	"spectral_bat": {
		"species_id": "spectral_bat",
		"display_name": "Pip the Spectral Echo-Bat",
		"short_label": "ECHO-BAT",
		"max_hp": 140.0,
		"weight": 1.2,
		"hover_height": 1.35,
		"base_damage": 55.0,
		"attack_stun": 1.8,
		"decoy_stun": 3.8,
		"attack_cooldown": 3.0,
		"primary_color": Color(0.64, 0.40, 1.0),
		"accent_color": Color(0.35, 0.96, 1.0),
		"attack_name": "Sonic Echo-Shriek Bolt",
		"favorite_treat": "ecto_treat",
	},
	"phantom_cat": {
		"species_id": "phantom_cat",
		"display_name": "Nyx the Phantom Alley Cat",
		"short_label": "PHANTOM CAT",
		"max_hp": 165.0,
		"weight": 1.4,
		"hover_height": 0.42,
		"base_damage": 70.0,
		"attack_stun": 2.2,
		"decoy_stun": 4.5,
		"attack_cooldown": 2.8,
		"primary_color": Color(0.28, 0.96, 0.70),
		"accent_color": Color(0.72, 1.0, 0.42),
		"attack_name": "Spectral Claw Pounce",
		"favorite_treat": "mall_snack",
	},
	"ectoplasm_hound": {
		"species_id": "ectoplasm_hound",
		"display_name": "Buster the Ectoplasm K-9 Hound",
		"short_label": "ECTO-HOUND",
		"max_hp": 195.0,
		"weight": 1.7,
		"hover_height": 0.48,
		"base_damage": 90.0,
		"attack_stun": 2.6,
		"decoy_stun": 4.8,
		"attack_cooldown": 3.2,
		"primary_color": Color(0.32, 0.86, 1.0),
		"accent_color": Color(1.0, 0.80, 0.28),
		"attack_name": "Heavy Ectoplasm Fang Chomp",
		"favorite_treat": "spirit_trinket",
	},
}

static func get_species_info(species_id: String) -> Dictionary:
	if SPECIES_CATALOG.has(species_id):
		return SPECIES_CATALOG[species_id]
	return SPECIES_CATALOG["phantom_cat"]

## Builds procedural 3D articulated creature visuals for a Bat, Cat, or Hound.
static func build_creature_mesh_hierarchy(parent_node: Node3D, species_id: String, is_tamed_style: bool = false) -> Dictionary:
	var info := get_species_info(species_id)
	var p_col: Color = info["primary_color"]
	var a_col: Color = info["accent_color"]
	if is_tamed_style:
		p_col = p_col.lightened(0.14)

	var root := Node3D.new()
	root.name = "CreatureVisualRoot"
	parent_node.add_child(root)

	var body_mat := StandardMaterial3D.new()
	body_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	body_mat.albedo_color = Color(p_col.r, p_col.g, p_col.b, 0.84 if is_tamed_style else 0.76)
	body_mat.emission_enabled = true
	body_mat.emission = p_col
	body_mat.emission_energy_multiplier = 2.4 if is_tamed_style else 1.8

	var accent_mat := StandardMaterial3D.new()
	accent_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	accent_mat.albedo_color = Color(a_col.r, a_col.g, a_col.b, 0.92)
	accent_mat.emission_enabled = true
	accent_mat.emission = a_col
	accent_mat.emission_energy_multiplier = 3.2

	var eye_mat := StandardMaterial3D.new()
	eye_mat.albedo_color = Color(1.0, 0.98, 0.75)
	eye_mat.emission_enabled = true
	eye_mat.emission = a_col.lightened(0.35)
	eye_mat.emission_energy_multiplier = 4.2

	var anim_parts: Dictionary = {
		"root": root,
		"body_mat": body_mat,
		"accent_mat": accent_mat,
		"wing_l": null,
		"wing_r": null,
		"tail": null,
		"head": null,
		"collar": null,
	}

	if species_id == "spectral_bat":
		# 1. Bat Torso & Head
		var torso := MeshInstance3D.new()
		var t_sph := SphereMesh.new()
		t_sph.radius = 0.18
		t_sph.height = 0.42
		torso.mesh = t_sph
		torso.material_override = body_mat
		root.add_child(torso)

		var head := Node3D.new()
		head.position = Vector3(0.0, 0.14, -0.16)
		root.add_child(head)
		anim_parts["head"] = head

		var head_mi := MeshInstance3D.new()
		var h_sph := SphereMesh.new()
		h_sph.radius = 0.13
		h_sph.height = 0.26
		head_mi.mesh = h_sph
		head_mi.material_override = body_mat
		head.add_child(head_mi)

		# Large Sonic Bat Ears
		for side in [-1.0, 1.0]:
			var ear := MeshInstance3D.new()
			var cone := CylinderMesh.new()
			cone.top_radius = 0.01
			cone.bottom_radius = 0.065
			cone.height = 0.22
			ear.mesh = cone
			ear.position = Vector3(side * 0.09, 0.16, 0.0)
			ear.rotation_degrees = Vector3(10.0, 0.0, -side * 18.0)
			ear.material_override = accent_mat
			head.add_child(ear)

			var eye := MeshInstance3D.new()
			var e_sph := SphereMesh.new()
			e_sph.radius = 0.028
			e_sph.height = 0.056
			eye.mesh = e_sph
			eye.position = Vector3(side * 0.055, 0.03, -0.11)
			eye.material_override = eye_mat
			head.add_child(eye)

		# Articulated Flapping Bat Wings
		for side in [-1.0, 1.0]:
			var wing_pivot := Node3D.new()
			wing_pivot.position = Vector3(side * 0.14, 0.04, 0.0)
			root.add_child(wing_pivot)

			var wing_mi := MeshInstance3D.new()
			var w_box := BoxMesh.new()
			w_box.size = Vector3(0.52, 0.025, 0.34)
			wing_mi.mesh = w_box
			wing_mi.position = Vector3(side * 0.24, 0.0, 0.02)
			wing_mi.material_override = accent_mat
			wing_pivot.add_child(wing_mi)

			if side < 0.0:
				anim_parts["wing_l"] = wing_pivot
			else:
				anim_parts["wing_r"] = wing_pivot

	elif species_id == "phantom_cat":
		# 2. Sleek Phantom Cat Body, Pointed Ears, Legs & Swaying Tail
		var torso := MeshInstance3D.new()
		var t_box := BoxMesh.new()
		t_box.size = Vector3(0.24, 0.24, 0.56)
		torso.mesh = t_box
		torso.position = Vector3(0.0, 0.12, 0.0)
		torso.material_override = body_mat
		root.add_child(torso)

		var head := Node3D.new()
		head.position = Vector3(0.0, 0.28, -0.28)
		root.add_child(head)
		anim_parts["head"] = head

		var head_mi := MeshInstance3D.new()
		var h_sph := SphereMesh.new()
		h_sph.radius = 0.135
		h_sph.height = 0.25
		head_mi.mesh = h_sph
		head_mi.material_override = body_mat
		head.add_child(head_mi)

		for side in [-1.0, 1.0]:
			var ear := MeshInstance3D.new()
			var prism := CylinderMesh.new()
			prism.top_radius = 0.008
			prism.bottom_radius = 0.052
			prism.height = 0.14
			ear.mesh = prism
			ear.position = Vector3(side * 0.08, 0.13, 0.02)
			ear.rotation_degrees = Vector3(0.0, 0.0, -side * 14.0)
			ear.material_override = accent_mat
			head.add_child(ear)

			var eye := MeshInstance3D.new()
			var e_sph := SphereMesh.new()
			e_sph.radius = 0.026
			e_sph.height = 0.052
			eye.mesh = e_sph
			eye.position = Vector3(side * 0.052, 0.02, -0.115)
			eye.material_override = eye_mat
			head.add_child(eye)

		for leg_offs in [
			Vector3(-0.08, -0.06, -0.19),
			Vector3(0.08, -0.06, -0.19),
			Vector3(-0.08, -0.06, 0.19),
			Vector3(0.08, -0.06, 0.19),
		]:
			var leg := MeshInstance3D.new()
			var l_cyl := CylinderMesh.new()
			l_cyl.top_radius = 0.035
			l_cyl.bottom_radius = 0.028
			l_cyl.height = 0.24
			leg.mesh = l_cyl
			leg.position = leg_offs
			leg.material_override = body_mat
			root.add_child(leg)

		var tail_pivot := Node3D.new()
		tail_pivot.position = Vector3(0.0, 0.20, 0.28)
		root.add_child(tail_pivot)
		anim_parts["tail"] = tail_pivot

		var tail_mi := MeshInstance3D.new()
		var tail_cyl := CylinderMesh.new()
		tail_cyl.top_radius = 0.024
		tail_cyl.bottom_radius = 0.032
		tail_cyl.height = 0.44
		tail_mi.mesh = tail_cyl
		tail_mi.position = Vector3(0.0, 0.18, 0.10)
		tail_mi.rotation_degrees = Vector3(-38.0, 0.0, 0.0)
		tail_mi.material_override = accent_mat
		tail_pivot.add_child(tail_mi)

	else:
		# 3. Ectoplasm K-9 Guard Hound Body, Snout, Ears, Collar & Wagging Tail
		var torso := MeshInstance3D.new()
		var t_box := BoxMesh.new()
		t_box.size = Vector3(0.30, 0.30, 0.66)
		torso.mesh = t_box
		torso.position = Vector3(0.0, 0.16, 0.0)
		torso.material_override = body_mat
		root.add_child(torso)

		var head := Node3D.new()
		head.position = Vector3(0.0, 0.34, -0.34)
		root.add_child(head)
		anim_parts["head"] = head

		var head_mi := MeshInstance3D.new()
		var h_box := BoxMesh.new()
		h_box.size = Vector3(0.24, 0.22, 0.24)
		head_mi.mesh = h_box
		head_mi.material_override = body_mat
		head.add_child(head_mi)

		var snout := MeshInstance3D.new()
		var s_box := BoxMesh.new()
		s_box.size = Vector3(0.14, 0.12, 0.18)
		snout.mesh = s_box
		snout.position = Vector3(0.0, -0.03, -0.16)
		snout.material_override = accent_mat
		head.add_child(snout)

		for side in [-1.0, 1.0]:
			var ear := MeshInstance3D.new()
			var e_box := BoxMesh.new()
			e_box.size = Vector3(0.06, 0.15, 0.08)
			ear.mesh = e_box
			ear.position = Vector3(side * 0.10, 0.14, 0.02)
			ear.rotation_degrees = Vector3(12.0, 0.0, -side * 10.0)
			ear.material_override = accent_mat
			head.add_child(ear)

			var eye := MeshInstance3D.new()
			var e_sph := SphereMesh.new()
			e_sph.radius = 0.028
			e_sph.height = 0.056
			eye.mesh = e_sph
			eye.position = Vector3(side * 0.065, 0.04, -0.12)
			eye.material_override = eye_mat
			head.add_child(eye)

		for leg_offs in [
			Vector3(-0.10, -0.06, -0.22),
			Vector3(0.10, -0.06, -0.22),
			Vector3(-0.10, -0.06, 0.22),
			Vector3(0.10, -0.06, 0.22),
		]:
			var leg := MeshInstance3D.new()
			var l_cyl := CylinderMesh.new()
			l_cyl.top_radius = 0.042
			l_cyl.bottom_radius = 0.035
			l_cyl.height = 0.28
			leg.mesh = l_cyl
			leg.position = leg_offs
			leg.material_override = body_mat
			root.add_child(leg)

		var tail_pivot := Node3D.new()
		tail_pivot.position = Vector3(0.0, 0.24, 0.33)
		root.add_child(tail_pivot)
		anim_parts["tail"] = tail_pivot

		var tail_mi := MeshInstance3D.new()
		var tail_cyl := CylinderMesh.new()
		tail_cyl.top_radius = 0.022
		tail_cyl.bottom_radius = 0.038
		tail_cyl.height = 0.36
		tail_mi.mesh = tail_cyl
		tail_mi.position = Vector3(0.0, 0.14, 0.08)
		tail_mi.rotation_degrees = Vector3(-42.0, 0.0, 0.0)
		tail_mi.material_override = accent_mat
		tail_pivot.add_child(tail_mi)

	# Tamed Soul-Bond Collar Ring
	if is_tamed_style:
		var collar := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.11
		torus.outer_radius = 0.145
		collar.mesh = torus
		collar.position = Vector3(0.0, 0.18 if species_id != "spectral_bat" else 0.08, -0.16)
		collar.rotation_degrees = Vector3(65.0, 0.0, 0.0)
		collar.material_override = accent_mat
		root.add_child(collar)
		anim_parts["collar"] = collar

	return anim_parts


# ==============================================================================
# 1. WildCreatureGhost: Roaming Spectral Animal (Bat, Cat, Hound)
#    Can be weakened with the Proton Ray Gun and captured in an Ectoplasm Canister!
# ==============================================================================
class WildCreatureGhost extends CharacterBody3D:
	signal creature_captured(species_id: String, creature_name: String, canister_pos: Vector3)

	@export var species_id: String = "phantom_cat"
	@export var creature_display_name: String = "Nyx the Phantom Alley Cat"
	@export var short_species_label: String = "PHANTOM CAT"
	@export var patrol_origin: Vector3 = Vector3.ZERO
	@export var patrol_radius: float = 4.2
	@export var max_ghost_hp: float = 165.0
	@export var ghost_weight: float = 1.4
	@export var hover_height: float = 0.42
	@export var hp_regen_per_second: float = 2.0
	@export var regen_delay_after_beam: float = 4.0

	var ghost_hp: float = 165.0
	var weakened_percent: float = 0.0
	var is_captured: bool = false
	var is_tamed: bool = false
	var _beamed_timer: float = 0.0
	var _regen_delay_timer: float = 0.0
	var _wrangle_target: Vector3 = Vector3.ZERO
	var _wrangle_pull_speed: float = 0.0
	var _anim_phase: float = 0.0
	var _patrol_angle: float = 0.0

	var visual_parts: Dictionary = {}
	var omni_light: OmniLight3D = null
	var label_3d: Label3D = null
	var creature_audio: AudioStreamPlayer3D = null

	func _ready() -> void:
		add_to_group("creature_ghosts")
		var info := PetGhostSystem.get_species_info(species_id)
		creature_display_name = str(info.get("display_name", creature_display_name))
		short_species_label = str(info.get("short_label", short_species_label))
		max_ghost_hp = float(info.get("max_hp", 165.0))
		ghost_weight = float(info.get("weight", 1.4))
		hover_height = float(info.get("hover_height", 0.42))
		ghost_hp = max_ghost_hp
		if patrol_origin == Vector3.ZERO:
			patrol_origin = global_position
		_patrol_angle = randf() * TAU

		var col := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 0.34
		col.shape = sph
		col.position = Vector3(0.0, hover_height, 0.0)
		add_child(col)

		visual_parts = PetGhostSystem.build_creature_mesh_hierarchy(self, species_id, false)
		var root_node: Node3D = visual_parts.get("root")
		if root_node:
			root_node.position = Vector3(0.0, hover_height, 0.0)

		omni_light = OmniLight3D.new()
		omni_light.position = Vector3(0.0, hover_height + 0.25, 0.0)
		omni_light.light_color = info.get("primary_color", Color(0.35, 0.95, 0.85))
		omni_light.light_energy = 1.6
		omni_light.omni_range = 4.2
		add_child(omni_light)

		label_3d = Label3D.new()
		label_3d.position = Vector3(0.0, hover_height + 0.65, 0.0)
		label_3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label_3d.font_size = 20
		label_3d.outline_size = 6
		add_child(label_3d)
		_refresh_label()

		creature_audio = AudioStreamPlayer3D.new()
		creature_audio.max_distance = 16.0
		var wav_path := "res://SourceAssets/GhostSounds/SW_Ghost_InvisibleBreath.wav"
		if ResourceLoader.exists(wav_path):
			creature_audio.stream = load(wav_path)
		add_child(creature_audio)

	func _refresh_label() -> void:
		if label_3d == null:
			return
		if is_captured:
			label_3d.text = "%s [CAPTURED IN CANISTER — TAME AT SANCTUARY!]" % creature_display_name
			label_3d.modulate = Color(0.42, 1.0, 0.88)
			return
		var catch_ready := (ghost_hp <= max_ghost_hp * 0.35 or weakened_percent >= 65.0)
		if catch_ready:
			label_3d.text = "WILD %s [HP: %.0f / %.0f (%.0f%% WEAKENED) — READY FOR CANISTER!]\n[Wrangle Into Open Ectoplasm Canister -> Tame at Pet Sanctuary!]" % [
				short_species_label, ghost_hp, max_ghost_hp, weakened_percent
			]
			label_3d.modulate = Color(0.35, 1.0, 0.65)
		else:
			label_3d.text = "WILD CREATURE GHOST: %s [HP: %.0f / %.0f | Wt: %.1f]\n[Beam with Proton Ray Gun (<35%% HP) -> Catch in Canister -> Tame Into Pet!]" % [
				creature_display_name, ghost_hp, max_ghost_hp, ghost_weight
			]
			label_3d.modulate = Color(0.62, 0.92, 1.0)

	func apply_proton_beam(delta: float, beam_target_pos: Vector3, ray_power: float, ray_dps: float) -> void:
		if is_captured or is_tamed:
			return
		_beamed_timer = 0.28
		_regen_delay_timer = regen_delay_after_beam
		_wrangle_target = beam_target_pos
		ghost_hp = maxf(0.0, ghost_hp - ray_dps * 1.15 * delta)
		weakened_percent = clampf((1.0 - (ghost_hp / maxf(1.0, max_ghost_hp))) * 100.0, 0.0, 100.0)
		var power_vs_wt := clampf(ray_power / maxf(0.5, ghost_weight), 0.35, 2.8)
		_wrangle_pull_speed = clampf(1.1 + power_vs_wt * (1.25 + 1.85 * (weakened_percent / 100.0)), 1.0, 4.2)
		_refresh_label()

	func capture_into_canister(canister_pos: Vector3) -> void:
		if is_captured:
			return
		is_captured = true
		visible = false
		global_position = canister_pos
		GameState.status_message.emit(
			"CAUGHT WILD CREATURE GHOST [%s] IN ECTOPLASM CANISTER! Press [F] to pick up the Creature Canister and take it to the Pet Taming Sanctuary!" % creature_display_name,
			Color(0.42, 0.98, 1.0)
		)
		creature_captured.emit(species_id, creature_display_name, canister_pos)

	func reset_wild_creature() -> void:
		is_captured = false
		is_tamed = false
		visible = true
		ghost_hp = max_ghost_hp
		weakened_percent = 0.0
		_beamed_timer = 0.0
		_regen_delay_timer = 0.0
		global_position = patrol_origin
		_refresh_label()

	func _physics_process(delta: float) -> void:
		if Engine.is_editor_hint() or is_captured or is_tamed:
			return
		_anim_phase += delta * (9.5 if species_id == "spectral_bat" else 5.2)
		var root_node: Node3D = visual_parts.get("root")
		if root_node:
			root_node.position.y = hover_height + sin(_anim_phase) * (0.09 if species_id == "spectral_bat" else 0.035)
		var wing_l: Node3D = visual_parts.get("wing_l")
		var wing_r: Node3D = visual_parts.get("wing_r")
		if wing_l and wing_r:
			var flap_deg := sin(_anim_phase * 2.2) * 34.0
			wing_l.rotation_degrees.z = flap_deg
			wing_r.rotation_degrees.z = -flap_deg
		var tail_node: Node3D = visual_parts.get("tail")
		if tail_node:
			tail_node.rotation_degrees.y = sin(_anim_phase * 1.6) * 28.0

		if _beamed_timer > 0.0:
			_beamed_timer = maxf(0.0, _beamed_timer - delta)
			var to_tether := _wrangle_target - global_position
			to_tether.y = 0.0
			var evade := Vector3(cos(_anim_phase * 0.8), 0.0, sin(_anim_phase * 1.1)) * 0.55 * delta
			var pull_step := Vector3.ZERO
			if to_tether.length() > 0.12:
				pull_step = to_tether.normalized() * minf(_wrangle_pull_speed * delta, to_tether.length())
			var move_vec := evade + pull_step
			if move_vec.length() > 0.002:
				velocity = move_vec / maxf(delta, 0.001)
				look_at(global_position + move_vec.normalized(), Vector3.UP)
				move_and_slide()
			return

		if _regen_delay_timer > 0.0:
			_regen_delay_timer = maxf(0.0, _regen_delay_timer - delta)
		elif ghost_hp < max_ghost_hp:
			ghost_hp = minf(max_ghost_hp, ghost_hp + hp_regen_per_second * delta)
			weakened_percent = clampf((1.0 - (ghost_hp / maxf(1.0, max_ghost_hp))) * 100.0, 0.0, 100.0)
			_refresh_label()

		# Roaming habitat patrol (slowed when weakened)
		var speed_scale := 0.32 if (ghost_hp <= max_ghost_hp * 0.35 or weakened_percent >= 65.0) else 1.0
		_patrol_angle += delta * 0.65 * speed_scale
		var target_pt := patrol_origin + Vector3(cos(_patrol_angle) * patrol_radius, 0.0, sin(_patrol_angle * 1.3) * (patrol_radius * 0.72))
		var to_pt := target_pt - global_position
		to_pt.y = 0.0
		if to_pt.length() > 0.15:
			var step_spd := 1.45 * speed_scale
			velocity = to_pt.normalized() * step_spd
			look_at(global_position + to_pt.normalized(), Vector3.UP)
			move_and_slide()


# ==============================================================================
# 2. TamedPetGhostCompanion: Loyal Following Companion, Pre-Hunt Scout,
#    Hunt Protector Decoy & Store Ghost Combat Attacker!
# ==============================================================================
class TamedPetGhostCompanion extends CharacterBody3D:
	signal pet_attacked_store_ghost(species_id: String, target_ghost: StoreGhost, damage_dealt: float, was_decoy: bool)
	signal pet_mood_changed(new_mood: float, mood_tier: String)
	signal pet_hunt_warning_triggered(store_ghost: StoreGhost)

	@export var species_id: String = "phantom_cat"
	@export var pet_name: String = "Nyx the Phantom Alley Cat"
	@export var short_species_label: String = "PHANTOM CAT"

	var owner_player: PlayerController = null
	var hover_height: float = 0.42
	var base_attack_damage: float = 70.0
	var attack_stun_sec: float = 2.2
	var decoy_stun_sec: float = 4.5
	var attack_cooldown_max: float = 2.8
	var attack_cooldown: float = 0.0
	var decoy_cooldown_max: float = 10.0
	var decoy_cooldown: float = 0.0
	var bond_mood: float = 80.0 # 0..100% (>= 75% = Supercharged 1.5x Damage!)
	var ability_energy: float = 100.0 # 0..100%
	var total_damage_dealt_to_ghosts: float = 0.0
	var total_attacks_performed: int = 0
	var total_hunt_decoys_performed: int = 0
	var total_treats_fed: int = 0
	var is_perched_on_cart: bool = false
	var is_warned_for_current_hunt: bool = false

	var visual_parts: Dictionary = {}
	var pet_omni: OmniLight3D = null
	var label_3d: Label3D = null
	var attack_beam_mesh: MeshInstance3D = null
	var attack_beam_mat: StandardMaterial3D = null
	var _attack_beam_timer: float = 0.0
	var _anim_phase: float = 0.0
	var _lunge_target: Vector3 = Vector3.ZERO
	var _lunge_timer: float = 0.0

	func setup_from_species(spec_id: String, p_owner: PlayerController = null) -> void:
		species_id = spec_id
		owner_player = p_owner
		var info := PetGhostSystem.get_species_info(species_id)
		pet_name = str(info.get("display_name", "Phantom Pet"))
		short_species_label = str(info.get("short_label", "PET GHOST"))
		hover_height = float(info.get("hover_height", 0.42))
		base_attack_damage = float(info.get("base_damage", 70.0))
		attack_stun_sec = float(info.get("attack_stun", 2.2))
		decoy_stun_sec = float(info.get("decoy_stun", 4.5))
		attack_cooldown_max = float(info.get("attack_cooldown", 2.8))
		if is_inside_tree():
			_rebuild_companion_visuals()

	func _ready() -> void:
		add_to_group("tamed_pet_ghosts")
		setup_from_species(species_id, owner_player)

	func _rebuild_companion_visuals() -> void:
		for c in get_children():
			c.queue_free()

		var info := PetGhostSystem.get_species_info(species_id)
		visual_parts = PetGhostSystem.build_creature_mesh_hierarchy(self, species_id, true)
		var root_node: Node3D = visual_parts.get("root")
		if root_node:
			root_node.position = Vector3(0.0, hover_height, 0.0)

		pet_omni = OmniLight3D.new()
		pet_omni.position = Vector3(0.0, hover_height + 0.30, 0.0)
		pet_omni.light_color = info.get("accent_color", Color(0.45, 1.0, 0.80))
		pet_omni.light_energy = 2.2
		pet_omni.omni_range = 5.5
		add_child(pet_omni)

		label_3d = Label3D.new()
		label_3d.position = Vector3(0.0, hover_height + 0.68, 0.0)
		label_3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label_3d.font_size = 20
		label_3d.outline_size = 6
		add_child(label_3d)

		# Spectral Strike Beam / Slash Visual
		attack_beam_mesh = MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.055
		cyl.bottom_radius = 0.095
		cyl.height = 1.0
		attack_beam_mesh.mesh = cyl
		attack_beam_mat = StandardMaterial3D.new()
		attack_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var a_col: Color = info.get("accent_color", Color(0.42, 1.0, 0.85))
		attack_beam_mat.albedo_color = Color(a_col.r, a_col.g, a_col.b, 0.88)
		attack_beam_mat.emission_enabled = true
		attack_beam_mat.emission = a_col
		attack_beam_mat.emission_energy_multiplier = 4.8
		attack_beam_mesh.material_override = attack_beam_mat
		attack_beam_mesh.visible = false
		add_child(attack_beam_mesh)

		_refresh_companion_label()

	func get_damage_multiplier() -> float:
		if bond_mood >= 75.0:
			return 1.50
		elif bond_mood >= 40.0:
			return 1.15
		return 0.85

	func get_mood_tier_label() -> String:
		if bond_mood >= 75.0:
			return "SUPERCHARGED (1.5x DMG)"
		elif bond_mood >= 40.0:
			return "HAPPY (1.15x DMG)"
		return "HUNGRY (Feed Ecto-Treat!)"

	func _refresh_companion_label() -> void:
		if label_3d == null:
			return
		var cd_str := "READY" if attack_cooldown <= 0.05 else ("%.1fs" % attack_cooldown)
		var decoy_str := "DECOY READY" if decoy_cooldown <= 0.05 else ("Decoy %.1fs" % decoy_cooldown)
		var perch_tag := " [PERCHED ON CART]" if is_perched_on_cart else ""
		label_3d.text = "★ TAMED PET: %s%s\n[Mood: %.0f%% (%s) | Strike: %s | %s | Dealt: %.0f HP]" % [
			pet_name, perch_tag, bond_mood, get_mood_tier_label(), cd_str, decoy_str, total_damage_dealt_to_ghosts
		]
		label_3d.modulate = Color(0.45, 1.0, 0.82) if bond_mood >= 75.0 else Color(0.72, 0.95, 1.0)

	## Feeds an Ecto-Treat, Mall Snack, or gifts a Spirit Trinket to boost Bond/Mood, refill Ability Energy, and ready all attacks!
	func feed_or_gift_pet(item_name: String, mood_boost: float = 45.0) -> void:
		total_treats_fed += 1
		bond_mood = clampf(bond_mood + mood_boost, 0.0, 100.0)
		ability_energy = 100.0
		attack_cooldown = 0.0
		decoy_cooldown = 0.0
		_refresh_companion_label()
		pet_mood_changed.emit(bond_mood, get_mood_tier_label())
		GameState.status_message.emit(
			"FED PET GHOST [%s] WITH %s! Bond/Mood: %.0f%% (%s) — Active Strike & Hunt Decoy 100%% Recharged!" % [
				pet_name, item_name, bond_mood, get_mood_tier_label()
			],
			Color(0.38, 1.0, 0.78)
		)

	## Commands the Pet Ghost to immediately strike the nearest Store Ghost (or perform a Hunt Protector Decoy Intercept if hunting)!
	func trigger_active_pet_ability(target_override: StoreGhost = null) -> float:
		var target := target_override if is_instance_valid(target_override) else _find_nearest_active_store_ghost(18.0)
		if target == null:
			GameState.status_message.emit(
				"%s chirps attentively (Mood %.0f%%) — No active Store Ghost within 18m to attack right now!" % [pet_name, bond_mood],
				Color(0.55, 0.95, 1.0)
			)
			return 0.0

		var is_hunting := (target.current_phase == StoreGhost.GhostPhase.VISIBLE_HUNT or target.current_phase == StoreGhost.GhostPhase.VISIBLE_WARNING)
		return execute_attack_on_store_ghost(target, is_hunting, true)

	## Performs a spectral attack or Hunt Decoy Body-Block against `target_ghost`, dealing real HP damage!
	func execute_attack_on_store_ghost(target_ghost: StoreGhost, as_hunt_decoy: bool = false, is_commanded_burst: bool = false) -> float:
		if not is_instance_valid(target_ghost) or target_ghost.is_resolved:
			return 0.0

		var info := PetGhostSystem.get_species_info(species_id)
		var atk_title := str(info.get("attack_name", "Spectral Strike"))
		var dmg := base_attack_damage * get_damage_multiplier()
		if is_commanded_burst:
			dmg *= 1.25
		var stun_dur := decoy_stun_sec if as_hunt_decoy else (attack_stun_sec if is_commanded_burst else 0.65)

		# Lunge visually toward the Store Ghost and show the spectral strike beam
		var ghost_chest := target_ghost.global_position + Vector3(0.0, 1.1, 0.0)
		_lunge_target = target_ghost.global_position + (global_position - target_ghost.global_position).normalized() * 1.25
		_lunge_timer = 0.55
		_show_attack_beam_toward(ghost_chest)

		var dealt := target_ghost.apply_pet_ghost_attack(dmg, stun_dur, short_species_label, as_hunt_decoy)
		total_damage_dealt_to_ghosts += dealt
		total_attacks_performed += 1
		attack_cooldown = attack_cooldown_max
		if as_hunt_decoy:
			total_hunt_decoys_performed += 1
			decoy_cooldown = decoy_cooldown_max
		bond_mood = maxf(20.0, bond_mood - (4.0 if as_hunt_decoy else 2.0))
		ability_energy = maxf(0.0, ability_energy - (25.0 if as_hunt_decoy else 12.0))
		_refresh_companion_label()

		if as_hunt_decoy:
			GameState.status_message.emit(
				"PET HUNT PROTECTOR DECOY! %s intercepted %s with %s (-%.0f HP & Stunned %.1fs)! (Ghost HP: %.0f/%.0f)" % [
					pet_name, target_ghost.ghost_name.split(" (")[0], atk_title, dealt, stun_dur, target_ghost.ghost_hp, target_ghost.max_ghost_hp
				],
				Color(1.0, 0.88, 0.35)
			)
		else:
			GameState.status_message.emit(
				"PET GHOST ATTACK! %s hit %s with %s for -%.0f HP! (Ghost HP: %.0f / %.0f | %.0f%% Weakened)" % [
					pet_name, target_ghost.ghost_name.split(" (")[0], atk_title, dealt, target_ghost.ghost_hp, target_ghost.max_ghost_hp, target_ghost.weakened_percent
				],
				Color(0.42, 0.98, 1.0)
			)

		pet_attacked_store_ghost.emit(species_id, target_ghost, dealt, as_hunt_decoy)
		return dealt

	func _show_attack_beam_toward(world_target: Vector3) -> void:
		if attack_beam_mesh == null:
			return
		var start_pt := global_position + Vector3(0.0, hover_height + 0.15, 0.0)
		var diff := world_target - start_pt
		var dist := maxf(0.2, diff.length())
		attack_beam_mesh.visible = true
		_attack_beam_timer = 0.38
		var mid := start_pt + diff * 0.5
		attack_beam_mesh.global_position = mid
		attack_beam_mesh.scale = Vector3(1.0, dist, 1.0)
		if diff.normalized().abs().dot(Vector3.UP) < 0.98:
			attack_beam_mesh.look_at(world_target, Vector3.UP)
			attack_beam_mesh.rotate_object_local(Vector3.RIGHT, PI * 0.5)

	func _find_nearest_active_store_ghost(max_range: float = 15.0) -> StoreGhost:
		var best_g: StoreGhost = null
		var best_d := max_range
		for node in get_tree().get_nodes_in_group("store_ghosts"):
			var g := node as StoreGhost
			if g and not g.is_resolved:
				var d := global_position.distance_to(g.global_position)
				if d <= best_d:
					best_d = d
					best_g = g
		return best_g

	func _physics_process(delta: float) -> void:
		if Engine.is_editor_hint():
			return
		_anim_phase += delta * (10.0 if species_id == "spectral_bat" else 5.8)
		if attack_cooldown > 0.0:
			attack_cooldown = maxf(0.0, attack_cooldown - delta)
		if decoy_cooldown > 0.0:
			decoy_cooldown = maxf(0.0, decoy_cooldown - delta)
		if _attack_beam_timer > 0.0:
			_attack_beam_timer = maxf(0.0, _attack_beam_timer - delta)
			if _attack_beam_timer <= 0.0 and attack_beam_mesh:
				attack_beam_mesh.visible = false
		ability_energy = minf(100.0, ability_energy + 4.0 * delta)

		var root_node: Node3D = visual_parts.get("root")
		if root_node:
			root_node.position.y = hover_height + sin(_anim_phase) * (0.08 if species_id == "spectral_bat" else 0.03)
		var wing_l: Node3D = visual_parts.get("wing_l")
		var wing_r: Node3D = visual_parts.get("wing_r")
		if wing_l and wing_r:
			var flap_deg := sin(_anim_phase * 2.2) * 32.0
			wing_l.rotation_degrees.z = flap_deg
			wing_r.rotation_degrees.z = -flap_deg
		var tail_node: Node3D = visual_parts.get("tail")
		if tail_node:
			tail_node.rotation_degrees.y = sin(_anim_phase * 2.0) * 32.0

		# Check nearby Store Ghosts for:
		# 1) Pre-Hunt / Hunt Warning Alert
		# 2) Emergency Hunt Protector Decoy Intercept
		# 3) Autonomous Combat Strike when Store Ghost is visible, hunting, or being beamed by the player!
		var nearest_ghost := _find_nearest_active_store_ghost(16.0)
		if nearest_ghost != null:
			var g_phase := nearest_ghost.current_phase
			var pre_hunt_imminent := (
				g_phase == StoreGhost.GhostPhase.VISIBLE_WARNING
				or g_phase == StoreGhost.GhostPhase.VISIBLE_HUNT
				or (g_phase == StoreGhost.GhostPhase.INITIAL_ACTIVITY and (nearest_ghost.phase_duration - nearest_ghost.phase_timer) <= 5.0)
			)
			if pre_hunt_imminent and not is_warned_for_current_hunt:
				is_warned_for_current_hunt = true
				pet_hunt_warning_triggered.emit(nearest_ghost)
				GameState.status_message.emit(
					"PET PRE-HUNT WARNING! %s bristles & shrieks — %s is about to HUNT! (Press [X] for Pet Decoy / Attack or Hide Out of LoS!)" % [
						pet_name, nearest_ghost.ghost_name.split(" (")[0]
					],
					Color(1.0, 0.78, 0.28)
				)
			elif not pre_hunt_imminent:
				is_warned_for_current_hunt = false

			# Emergency Hunt Protector Decoy Intercept if a hunting Store Ghost closes in on the player!
			var player_dist_to_ghost := nearest_ghost.global_position.distance_to(owner_player.global_position) if is_instance_valid(owner_player) else 999.0
			if g_phase == StoreGhost.GhostPhase.VISIBLE_HUNT and nearest_ghost.stun_timer <= 0.05 and decoy_cooldown <= 0.0 and player_dist_to_ghost <= 4.5:
				execute_attack_on_store_ghost(nearest_ghost, true, false)
			elif attack_cooldown <= 0.0 and global_position.distance_to(nearest_ghost.global_position) <= 11.5:
				var ghost_engaged := (
					g_phase == StoreGhost.GhostPhase.VISIBLE_WARNING
					or g_phase == StoreGhost.GhostPhase.VISIBLE_HUNT
					or nearest_ghost._beamed_timer > 0.0
					or (is_instance_valid(owner_player) and owner_player.is_firing_proton)
					or nearest_ghost.weakened_percent > 0.0
				)
				if ghost_engaged:
					execute_attack_on_store_ghost(nearest_ghost, false, false)

		# Movement: Lunge toward ghost during attack, perch on cart if player is pushing cart, or follow beside player
		if _lunge_timer > 0.0:
			_lunge_timer = maxf(0.0, _lunge_timer - delta)
			global_position = global_position.lerp(_lunge_target, clampf(delta * 12.0, 0.0, 1.0))
		elif is_instance_valid(owner_player):
			var follow_goal := owner_player.global_position + owner_player.global_transform.basis.x * -1.15 + (-owner_player.global_transform.basis.z) * 0.85
			is_perched_on_cart = false
			if owner_player.is_pushing_cart():
				for c_node in get_tree().get_nodes_in_group("mall_carts"):
					var c := c_node as MallCartSystem
					if c and c.is_attached_to_player and c.attached_player == owner_player:
						follow_goal = c.global_position + Vector3(0.0, 0.88, 0.0)
						is_perched_on_cart = true
						break
			var to_goal := follow_goal - global_position
			if not is_perched_on_cart:
				to_goal.y = 0.0
			if to_goal.length() > 0.18:
				var spd := clampf(to_goal.length() * 3.8, 1.8, 7.2)
				if is_perched_on_cart:
					global_position = global_position.lerp(follow_goal, clampf(delta * 10.0, 0.0, 1.0))
				else:
					velocity = to_goal.normalized() * spd
					look_at(global_position + Vector3(to_goal.x, 0.0, to_goal.z).normalized(), Vector3.UP)
					move_and_slide()
			else:
				velocity = Vector3.ZERO

		_refresh_companion_label()


# ==============================================================================
# 3. PetGhostTamingStation: Spectral Pet Taming & Soul-Bonding Sanctuary
#    • Rejects Store Ghost canisters (Store Ghosts cannot be pets!).
#    • Accepts Creature Ghost canisters (Bat, Cat, Hound) and returns Empty Canister.
#    • Tames the creature via Ecto-Treats / Snacks / Trinkets or soothing [E] steps!
# ==============================================================================
class PetGhostTamingStation extends Node3D:
	signal creature_placed_in_tamer(species_id: String, creature_name: String)
	signal taming_progressed(species_id: String, progress_pct: float)
	signal pet_ghost_tamed(species_id: String, pet_name: String, companion: TamedPetGhostCompanion)
	signal store_ghost_rejected(store_ghost_name: String)

	var has_untamed_creature: bool = false
	var current_species_id: String = ""
	var current_creature_name: String = ""
	var taming_progress: float = 0.0
	var active_companion: TamedPetGhostCompanion = null

	var dome_mesh: MeshInstance3D = null
	var dome_mat: StandardMaterial3D = null
	var dome_light: OmniLight3D = null
	var preview_holder: Node3D = null
	var preview_parts: Dictionary = {}
	var station_label: Label3D = null
	var _preview_phase: float = 0.0

	func _ready() -> void:
		add_to_group("pet_taming_stations")
		_build_station_visuals()
		_refresh_station_visuals()

	func _build_station_visuals() -> void:
		# 1. Sanctuary Pedestal Base
		var base_body := StaticBody3D.new()
		add_child(base_body)
		var base_col := CollisionShape3D.new()
		var b_cyl := CylinderShape3D.new()
		b_cyl.radius = 1.15
		b_cyl.height = 0.72
		base_col.shape = b_cyl
		base_col.position = Vector3(0.0, 0.36, 0.0)
		base_body.add_child(base_col)

		var base_mi := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 1.10
		bm.bottom_radius = 1.18
		bm.height = 0.72
		base_mi.mesh = bm
		base_mi.position = Vector3(0.0, 0.36, 0.0)
		var base_mat := StandardMaterial3D.new()
		base_mat.albedo_color = Color(0.22, 0.28, 0.38)
		base_mat.metallic = 0.55
		base_mat.roughness = 0.35
		base_mi.material_override = base_mat
		base_body.add_child(base_mi)

		# 2. Translucent Spectral Taming Dome
		dome_mesh = MeshInstance3D.new()
		var d_cyl := CylinderMesh.new()
		d_cyl.top_radius = 0.92
		d_cyl.bottom_radius = 0.95
		d_cyl.height = 1.75
		dome_mesh.mesh = d_cyl
		dome_mesh.position = Vector3(0.0, 1.58, 0.0)
		dome_mat = StandardMaterial3D.new()
		dome_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dome_mat.albedo_color = Color(0.25, 0.88, 1.0, 0.22)
		dome_mat.emission_enabled = true
		dome_mat.emission = Color(0.20, 0.82, 0.95)
		dome_mat.emission_energy_multiplier = 1.6
		dome_mesh.material_override = dome_mat
		add_child(dome_mesh)

		dome_light = OmniLight3D.new()
		dome_light.position = Vector3(0.0, 1.65, 0.0)
		dome_light.light_color = Color(0.35, 0.95, 1.0)
		dome_light.light_energy = 2.2
		dome_light.omni_range = 5.5
		add_child(dome_light)

		preview_holder = Node3D.new()
		preview_holder.position = Vector3(0.0, 1.15, 0.0)
		add_child(preview_holder)

		station_label = Label3D.new()
		station_label.position = Vector3(0.0, 2.85, 0.0)
		station_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		station_label.font_size = 21
		station_label.outline_size = 6
		add_child(station_label)

	func _refresh_station_visuals() -> void:
		if station_label == null:
			return
		if has_untamed_creature:
			var info := PetGhostSystem.get_species_info(current_species_id)
			var fav_id := str(info.get("favorite_treat", "ecto_treat"))
			station_label.text = (
				"SPECTRAL PET TAMING SANCTUARY — [UNTAMED: %s]\n" % current_creature_name.to_upper()
				+ "Taming Bond Progress: [ %.0f%% / 100%% ]  (Favorite Treat: %s)\n" % [taming_progress, fav_id.to_upper()]
				+ "[Press E (or Hold Treat/Snack/Trinket + E) to Feed, Calm & Tame Into Your Pet Companion!]"
			)
			station_label.modulate = Color(1.0, 0.88, 0.35)
			if dome_mat:
				dome_mat.albedo_color = Color(1.0, 0.82, 0.28, 0.28)
				dome_mat.emission = Color(1.0, 0.78, 0.25)
		elif is_instance_valid(active_companion):
			station_label.text = (
				"SPECTRAL PET TAMING SANCTUARY — [ACTIVE PET: %s]\n" % active_companion.pet_name.to_upper()
				+ "[Bring Another Captured Creature Canister + Press E to Swap Pets, or Press E to Boost Pet Mood!]"
			)
			station_label.modulate = Color(0.42, 1.0, 0.78)
			if dome_mat:
				dome_mat.albedo_color = Color(0.28, 1.0, 0.72, 0.20)
				dome_mat.emission = Color(0.22, 0.92, 0.65)
		else:
			station_label.text = (
				"SPECTRAL PET TAMING & SOUL-BONDING SANCTUARY\n"
				+ "• Catch a Wild Creature Ghost (Bat, Cat, or Hound) in an Ectoplasm Canister\n"
				+ "• Bring Filled Creature Canister Here & Press [E] to Insert & Tame!\n"
				+ "(Note: Human Store Ghosts CANNOT be tamed into pets!)"
			)
			station_label.modulate = Color(0.52, 0.95, 1.0)
			if dome_mat:
				dome_mat.albedo_color = Color(0.25, 0.88, 1.0, 0.22)
				dome_mat.emission = Color(0.20, 0.82, 0.95)

	func _rebuild_preview_creature(spec_id: String) -> void:
		for c in preview_holder.get_children():
			c.queue_free()
		preview_parts = {}
		if spec_id.is_empty():
			return
		preview_parts = PetGhostSystem.build_creature_mesh_hierarchy(preview_holder, spec_id, false)

	## Main player interaction entry point (`[E]` or Empty-Hand `[LMB]`) at the Taming Sanctuary.
	func interact_taming_station(player: PlayerController) -> bool:
		if player == null:
			return false

		# 1. If a wild creature is currently inside the Taming Dome (`has_untamed_creature`), progress taming!
		if has_untamed_creature:
			return _advance_taming_step(player)

		# 2. Check if the player is carrying a Filled Ectoplasm Canister in their 4-slot hotbar
		var creature_slot := -1
		var store_ghost_slot := -1
		for i in range(4):
			var s: Dictionary = player.hotbar_slots[i]
			if not s.is_empty() and str(s.get("id", "")) == "filled_ectoplasm_canister":
				if bool(s.get("is_creature_ghost", false)):
					creature_slot = i
					break
				else:
					store_ghost_slot = i

		# Also check if a Filled EctoplasmCanisterTrap is sitting on the floor within 3.2m of the Taming Station
		var floor_creature_canister: PlaceableEvidenceActors.EctoplasmCanisterTrap = null
		var floor_store_canister: PlaceableEvidenceActors.EctoplasmCanisterTrap = null
		if creature_slot == -1:
			for c_node in get_tree().get_nodes_in_group("ectoplasm_canisters"):
				var c_trap := c_node as PlaceableEvidenceActors.EctoplasmCanisterTrap
				if c_trap and c_trap.is_captured and global_position.distance_to(c_trap.global_position) <= 3.5:
					if c_trap.is_creature_ghost:
						floor_creature_canister = c_trap
						break
					else:
						floor_store_canister = c_trap

		if creature_slot != -1:
			var c_data: Dictionary = player.hotbar_slots[creature_slot]
			var spec_id := str(c_data.get("creature_species", "phantom_cat"))
			var c_name := str(c_data.get("captured_entity", "Wild Creature Ghost"))
			# Return an Empty Recharged Ectoplasm Canister to the player's slot!
			player.hotbar_slots[creature_slot] = PlayerController.make_item_data("ectoplasm_canister")
			player._refresh_equipped_visuals()
			insert_captured_creature_for_taming(spec_id, c_name)
			return true
		elif floor_creature_canister != null:
			var spec_id := floor_creature_canister.captured_creature_species
			var c_name := floor_creature_canister.captured_entity_name
			floor_creature_canister.remove_from_group("ectoplasm_canisters")
			floor_creature_canister.queue_free()
			player.receive_item_from_cart(PlayerController.make_item_data("ectoplasm_canister"))
			insert_captured_creature_for_taming(spec_id, c_name)
			return true
		elif store_ghost_slot != -1 or floor_store_canister != null:
			var sg_name := ""
			if store_ghost_slot != -1:
				sg_name = str(player.hotbar_slots[store_ghost_slot].get("captured_entity", "Store Ghost"))
			else:
				sg_name = floor_store_canister.captured_entity_name
			GameState.status_message.emit(
				"CANNOT TAME STORE GHOST [%s]! Store Ghosts are bound human spirits and cannot be pets — sell Store Ghost canisters to Trader Chen, and catch a Wild Creature Ghost (Bat, Cat, or Hound) instead!" % sg_name,
				Color(1.0, 0.42, 0.42)
			)
			store_ghost_rejected.emit(sg_name)
			return false

		# 3. If the player already has an active TamedPetGhostCompanion and interacts with the Sanctuary, feed/recharge the pet!
		if is_instance_valid(active_companion):
			var consumed_treat := _try_consume_player_treat(player)
			var treat_label: String = str(consumed_treat.get("name", "Sanctuary Ectoplasm Infusion"))
			var boost := float(consumed_treat.get("mood_boost", 45.0))
			active_companion.feed_or_gift_pet(treat_label, boost)
			_refresh_station_visuals()
			return true

		GameState.status_message.emit(
			"Pet Taming Sanctuary: Catch a Wild Creature Ghost (Bat, Cat, or Hound) in an Ectoplasm Canister and bring it here [E] to tame it!",
			Color(0.55, 0.95, 1.0)
		)
		return false

	func insert_captured_creature_for_taming(spec_id: String, creature_name: String = "") -> void:
		var info := PetGhostSystem.get_species_info(spec_id)
		current_species_id = str(info.get("species_id", spec_id))
		current_creature_name = creature_name if not creature_name.is_empty() else str(info.get("display_name", "Creature Ghost"))
		has_untamed_creature = true
		taming_progress = 0.0
		_rebuild_preview_creature(current_species_id)
		_refresh_station_visuals()
		GameState.status_message.emit(
			"TRANSFERRED [%s] INTO PET TAMING SANCTUARY (Empty Canister Returned)! Press [E] (or hold an Ecto-Treat / Snack / Trinket + [E]) to tame it (0%% / 100%%)!" % current_creature_name,
			Color(1.0, 0.88, 0.35)
		)
		creature_placed_in_tamer.emit(current_species_id, current_creature_name)

	func _try_consume_player_treat(player: PlayerController) -> Dictionary:
		if player == null:
			return {}
		# Check active slot first, then any hotbar slot for `ecto_treat`, `mall_snack`, or `spirit_trinket`
		var treat_ids := ["ecto_treat", "mall_snack", "spirit_trinket"]
		var cur := player.get_current_active_item()
		if treat_ids.has(str(cur.get("id", ""))):
			var copy := cur.duplicate(true)
			player.hotbar_slots[player.active_slot] = {}
			player._refresh_equipped_visuals()
			return copy
		for i in range(4):
			var s: Dictionary = player.hotbar_slots[i]
			if not s.is_empty() and treat_ids.has(str(s.get("id", ""))):
				var copy := s.duplicate(true)
				player.hotbar_slots[i] = {}
				player._refresh_equipped_visuals()
				return copy
		return {}

	func _advance_taming_step(player: PlayerController) -> bool:
		var treat := _try_consume_player_treat(player)
		var step_gain := 35.0
		var method_desc := "Gentle Soothing Coax"
		if not treat.is_empty():
			step_gain = float(treat.get("tame_boost", 50.0))
			var info := PetGhostSystem.get_species_info(current_species_id)
			if str(treat.get("id", "")) == str(info.get("favorite_treat", "")):
				step_gain += 15.0
			method_desc = "Fed %s" % str(treat.get("name", "Ecto-Treat"))

		taming_progress = clampf(taming_progress + step_gain, 0.0, 100.0)
		taming_progressed.emit(current_species_id, taming_progress)

		if taming_progress >= 100.0:
			_complete_taming(player)
		else:
			_refresh_station_visuals()
			GameState.status_message.emit(
				"TAMING [%s] (%s): %.0f%% / 100%% Bonded! Press [E] again (or feed another Ecto-Treat/Snack) to finish taming!" % [
					current_creature_name, method_desc, taming_progress
				],
				Color(0.45, 1.0, 0.82)
			)
		return true

	func _complete_taming(player: PlayerController) -> TamedPetGhostCompanion:
		var tamed_species := current_species_id
		var tamed_name := current_creature_name
		has_untamed_creature = false
		taming_progress = 100.0
		_rebuild_preview_creature("")

		if is_instance_valid(active_companion):
			active_companion.queue_free()
			active_companion = null

		var comp := TamedPetGhostCompanion.new()
		comp.species_id = tamed_species
		comp.owner_player = player
		comp.position = global_position + Vector3(0.0, 0.15, 1.65)
		get_parent().add_child(comp)
		comp.setup_from_species(tamed_species, player)
		comp.bond_mood = 100.0
		comp._refresh_companion_label()
		active_companion = comp

		_refresh_station_visuals()
		GameState.status_message.emit(
			"★ PET GHOST TAMED! [%s] is now your loyal companion! It follows you, warns before hunts, body-blocks hunting ghosts, and attacks Store Ghosts! ([X] Command Attack/Decoy)" % comp.pet_name,
			Color(0.35, 1.0, 0.72)
		)
		pet_ghost_tamed.emit(tamed_species, tamed_name, comp)
		return comp

	func reset_station() -> void:
		has_untamed_creature = false
		current_species_id = ""
		current_creature_name = ""
		taming_progress = 0.0
		_rebuild_preview_creature("")
		if is_instance_valid(active_companion):
			active_companion.queue_free()
			active_companion = null
		_refresh_station_visuals()

	func _physics_process(delta: float) -> void:
		if Engine.is_editor_hint() or not has_untamed_creature:
			return
		_preview_phase += delta * 4.5
		if preview_holder:
			preview_holder.rotation.y += delta * 1.4
			preview_holder.position.y = 1.15 + sin(_preview_phase) * 0.08
