import bpy
import os
import subprocess

PROJECT_DIR = "/run/media/mitosiskain/Windows/Antigravity/spookymall"
OUT_GLB = os.path.join(PROJECT_DIR, "SourceAssets", "Characters", "Agatha.glb")
TARGET_HEIGHT_METERS = 1.524  # 5 feet tall
SOURCE_STANDING_HEIGHT = 60.78
SCALE_FACTOR = TARGET_HEIGHT_METERS / SOURCE_STANDING_HEIGHT

arm = bpy.data.objects.get("agatha_RIG_skeleton")
mesh = bpy.data.objects.get("agatha_RIG")
if not arm or not mesh:
    raise RuntimeError("agatha_RIG_skeleton or agatha_RIG not found in agatha.blend!")

# 1. Remove default scene clutter (Camera, Cube, Light) in memory only
for obj in list(bpy.data.objects):
    if obj not in (arm, mesh):
        bpy.data.objects.remove(obj, do_unlink=True)

# 2. Scale armature uniformly down to ~5 feet (1.524m)
arm.location = (0.0, 0.0, 0.0)
arm.scale = (SCALE_FACTOR, SCALE_FACTOR, SCALE_FACTOR)

# 3. Keep only the two requested animations: HandsBehindBack (1-keyframe) & Hello
act_still = bpy.data.actions.get("agatha_RIG_skeleton|idle.001")
act_hello = bpy.data.actions.get("agatha_RIG_skeleton|idle")
if not act_still or not act_hello:
    raise RuntimeError("Expected actions 'agatha_RIG_skeleton|idle.001' and 'agatha_RIG_skeleton|idle' not found!")

act_still.name = "HandsBehindBack"
act_hello.name = "Hello"

# Strip any object-level scale fcurves from actions so our 5ft scale is never overridden
def strip_object_scale_curves(act):
    if hasattr(act, "layers"):
        for layer in act.layers:
            for strip in layer.strips:
                if hasattr(strip, "channelbags"):
                    for bag in strip.channelbags:
                        for fc in list(bag.fcurves):
                            if fc.data_path in ("scale", "location", "rotation_euler", "rotation_quaternion"):
                                bag.fcurves.remove(fc)

strip_object_scale_curves(act_still)
strip_object_scale_curves(act_hello)

# Remove all other unused actions in memory so GLB only contains these 2 animations
for act in list(bpy.data.actions):
    if act not in (act_still, act_hello):
        bpy.data.actions.remove(act)

# Set active action cleanly with its Blender 5.x action_slot bound; export via ACTIONS mode
if not arm.animation_data:
    arm.animation_data_create()
for tr in list(arm.animation_data.nla_tracks):
    arm.animation_data.nla_tracks.remove(tr)

arm.animation_data.use_nla = False
arm.animation_data.action = act_hello
if hasattr(arm.animation_data, "action_slot") and len(act_hello.slots) > 0:
    arm.animation_data.action_slot = act_hello.slots[0]

# Ensure HandsBehindBack (single keyframe at frame 0) has a 2-frame hold so glTF exports a valid pose clip
act_still.use_frame_range = True
act_still.frame_start = 0.0
act_still.frame_end = 2.0

# 4. Fix PBR materials in memory for crisp Godot Forward+ rendering
def rebuild_pbr_material(mat_name, base_img, norm_img, roughness_val, emissive_img=None, emissive_strength=2.2, use_alpha_clip=False, double_sided=False):
    mat = bpy.data.materials.get(mat_name)
    if not mat:
        return
    nt = mat.node_tree
    nt.nodes.clear()

    out_node = nt.nodes.new("ShaderNodeOutputMaterial")
    out_node.location = (400, 0)

    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (100, 0)
    bsdf.inputs["Roughness"].default_value = roughness_val
    bsdf.inputs["Metallic"].default_value = 0.0
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.35
    nt.links.new(bsdf.outputs["BSDF"], out_node.inputs["Surface"])

    if base_img and base_img in bpy.data.images:
        tex_base = nt.nodes.new("ShaderNodeTexImage")
        tex_base.image = bpy.data.images[base_img]
        tex_base.image.colorspace_settings.name = "sRGB"
        tex_base.location = (-350, 220)
        nt.links.new(tex_base.outputs["Color"], bsdf.inputs["Base Color"])
        if use_alpha_clip:
            clip_node = nt.nodes.new("ShaderNodeMath")
            clip_node.operation = "GREATER_THAN"
            clip_node.inputs[1].default_value = 0.42
            clip_node.location = (-120, 120)
            nt.links.new(tex_base.outputs["Alpha"], clip_node.inputs[0])
            nt.links.new(clip_node.outputs["Value"], bsdf.inputs["Alpha"])

    if norm_img and norm_img in bpy.data.images:
        tex_norm = nt.nodes.new("ShaderNodeTexImage")
        tex_norm.image = bpy.data.images[norm_img]
        tex_norm.image.colorspace_settings.name = "Non-Color"
        tex_norm.location = (-500, -140)
        norm_map = nt.nodes.new("ShaderNodeNormalMap")
        norm_map.inputs["Strength"].default_value = 0.85
        norm_map.location = (-180, -140)
        nt.links.new(tex_norm.outputs["Color"], norm_map.inputs["Color"])
        nt.links.new(norm_map.outputs["Normal"], bsdf.inputs["Normal"])

    if emissive_img and emissive_img in bpy.data.images:
        tex_em = nt.nodes.new("ShaderNodeTexImage")
        tex_em.image = bpy.data.images[emissive_img]
        tex_em.image.colorspace_settings.name = "sRGB"
        tex_em.location = (-350, -400)
        if "Emission Color" in bsdf.inputs:
            nt.links.new(tex_em.outputs["Color"], bsdf.inputs["Emission Color"])
            bsdf.inputs["Emission Strength"].default_value = emissive_strength

    mat.use_backface_culling = not double_sided
    if use_alpha_clip:
        if hasattr(mat, "blend_method"):
            mat.blend_method = "CLIP"
        if hasattr(mat, "alpha_threshold"):
            mat.alpha_threshold = 0.42
    else:
        if hasattr(mat, "blend_method"):
            mat.blend_method = "OPAQUE"

rebuild_pbr_material("M_Agatha_Skin", "skin_f.png", "skin_n.png", 0.58, emissive_img="skin_fe.png", emissive_strength=2.3, use_alpha_clip=False, double_sided=False)
rebuild_pbr_material("M_Agatha_Hair", "hair_d.png", "hair_n.png", 0.72, use_alpha_clip=True, double_sided=True)
rebuild_pbr_material("M_Agatha_Dress_metal", "dress_f.png", "dress_n.png", 0.82, use_alpha_clip=False, double_sided=True)
rebuild_pbr_material("M_Agatha_Dress_metal.001", "dress_f.png", "dress_n.png", 0.82, use_alpha_clip=False, double_sided=True)

# 5. Export GLB with packed textures and both NLA animations
os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
bpy.ops.export_scene.gltf(
    filepath=OUT_GLB,
    export_format="GLB",
    use_selection=False,
    export_apply=False,
    export_animations=True,
    export_animation_mode="ACTIONS",
    export_force_sampling=True,
    export_skins=True,
    export_materials="EXPORT",
    export_image_format="AUTO",
)
print("Exported Agatha GLB to:", OUT_GLB)
