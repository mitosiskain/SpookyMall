"""Procedural Blender builder for SM_DigitalCamera.glb (Godot-native -Z forward, +Y up, meter scale)."""
from pathlib import Path
import math
import bpy

OUT_PATH = Path(__file__).resolve().parent / "Prepared" / "SM_DigitalCamera.glb"
OUT_PATH.parent.mkdir(parents=True, exist_ok=True)


def clear_scene() -> None:
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for mesh in list(bpy.data.meshes):
        bpy.data.meshes.remove(mesh, do_unlink=True)
    for mat in list(bpy.data.materials):
        bpy.data.materials.remove(mat, do_unlink=True)


def make_mat(name: str, color: tuple, metallic: float = 0.2, roughness: float = 0.45):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (*color, 1.0)
        bsdf.inputs["Metallic"].default_value = metallic
        bsdf.inputs["Roughness"].default_value = roughness
    return mat


def add_beveled_box(name: str, size: tuple, loc: tuple, mat, bevel_width: float = 0.004, segments: int = 3):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    bev = obj.modifiers.new(name="Bevel", type="BEVEL")
    bev.width = bevel_width
    bev.segments = segments
    bpy.ops.object.modifier_apply(modifier=bev.name)
    bpy.ops.object.shade_smooth()
    obj.data.materials.append(mat)
    return obj


def add_cyl(name: str, radius: float, depth: float, loc: tuple, rot: tuple, mat, vertices: int = 32):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    bev = obj.modifiers.new(name="Bevel", type="BEVEL")
    bev.width = min(0.0018, depth * 0.15)
    bev.segments = 2
    bpy.ops.object.modifier_apply(modifier=bev.name)
    bpy.ops.object.shade_smooth()
    obj.data.materials.append(mat)
    return obj


def build() -> None:
    clear_scene()

    m_body = make_mat("M_DigCam_Body", (0.20, 0.22, 0.25), metallic=0.65, roughness=0.36)
    m_grip = make_mat("M_DigCam_Grip", (0.09, 0.10, 0.11), metallic=0.05, roughness=0.78)
    m_silver = make_mat("M_DigCam_Silver", (0.72, 0.75, 0.79), metallic=0.88, roughness=0.24)
    m_dark = make_mat("M_DigCam_DarkTrim", (0.11, 0.12, 0.14), metallic=0.35, roughness=0.42)
    m_glass = make_mat("M_DigCam_LensGlass", (0.05, 0.12, 0.22), metallic=0.15, roughness=0.06)

    # Note: With export_yup=True, Blender +Y -> Godot -Z (lens forward), Blender -Y -> Godot +Z (rear LCD)
    add_beveled_box("ChassisBody", (0.136, 0.038, 0.080), (0.0, 0.0, 0.0), m_body, bevel_width=0.005, segments=3)
    add_beveled_box("RightGrip", (0.034, 0.042, 0.076), (0.053, 0.004, -0.001), m_grip, bevel_width=0.008, segments=4)
    add_beveled_box("TopAccentStrip", (0.130, 0.034, 0.006), (0.0, 0.0, 0.039), m_silver, bevel_width=0.002, segments=2)

    # Top controls (Shutter + Mode Dial)
    add_cyl("ShutterButton", 0.0075, 0.006, (0.048, 0.007, 0.043), (0.0, 0.0, 0.0), m_silver, vertices=24)
    add_cyl("ModeDial", 0.011, 0.007, (0.020, -0.002, 0.043), (0.0, 0.0, 0.0), m_dark, vertices=24)

    # Front telescoping digital zoom lens (+Y in Blender -> -Z in Godot)
    rot_fwd = (math.radians(90.0), 0.0, 0.0)
    add_cyl("LensRingOuter", 0.029, 0.018, (-0.012, 0.024, -0.002), rot_fwd, m_silver, vertices=36)
    add_cyl("LensBarrelMid", 0.0245, 0.020, (-0.012, 0.038, -0.002), rot_fwd, m_dark, vertices=36)
    add_cyl("LensBarrelTip", 0.021, 0.012, (-0.012, 0.050, -0.002), rot_fwd, m_silver, vertices=36)
    add_cyl("LensGlassElement", 0.0185, 0.003, (-0.012, 0.0555, -0.002), rot_fwd, m_glass, vertices=32)

    # Front Xenon Flash housing
    add_beveled_box("FrontFlashHousing", (0.030, 0.005, 0.015), (-0.046, 0.019, 0.024), m_silver, bevel_width=0.0015, segments=2)

    # Rear LCD Bezel (-Y in Blender -> +Z in Godot)
    add_beveled_box("RearLcdBezel", (0.082, 0.004, 0.062), (-0.014, -0.0195, -0.003), m_dark, bevel_width=0.0015, segments=2)

    # Rear tactile buttons next to LCD
    add_cyl("RearDpadRing", 0.011, 0.004, (0.046, -0.0195, -0.010), rot_fwd, m_silver, vertices=24)
    add_cyl("RearFlashBtn", 0.0045, 0.004, (0.040, -0.0195, 0.010), rot_fwd, m_dark, vertices=18)
    add_cyl("RearMenuBtn", 0.0045, 0.004, (0.053, -0.0195, 0.010), rot_fwd, m_dark, vertices=18)

    bpy.ops.export_scene.gltf(
        filepath=str(OUT_PATH),
        export_format="GLB",
        export_yup=True,
        export_apply=True,
    )
    print(f"EXPORTED_OK: {OUT_PATH}")


if __name__ == "__main__":
    build()
