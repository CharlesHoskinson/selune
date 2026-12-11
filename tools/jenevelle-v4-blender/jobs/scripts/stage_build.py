"""Pinned Blender 5.x headless stage: build scene meshes, cameras, and targets."""

from __future__ import annotations

import json
import math
import os
import bpy
import bmesh
from mathutils import Vector


def _create_box_mesh(
    name: str,
    center: tuple[float, float, float],
    half_extents: tuple[float, float, float],
) -> bpy.types.Mesh:
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    hx, hy, hz = half_extents
    cx, cy, cz = center
    for v in bm.verts:
        v.co = Vector((v.co.x * 2.0 * hx + cx, v.co.y * 2.0 * hy + cy, v.co.z * 2.0 * hz + cz))
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    return mesh


def _create_asymmetric_primary_mesh(name: str, palette: dict) -> bpy.types.Mesh:
    """Create a clearly asymmetric mesh (torso + right-only extended arm + left hip marker)."""
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()

    pr = palette["primary_rig"]
    bx, by, bz = pr["body_half_extents"]
    arm_x = float(pr["right_arm_offset_x"])
    arm_len = float(pr["right_arm_length"])
    arm_tilt_y = float(pr["right_arm_tilt_y"])

    # Segment 1: Root pelvis/torso column from z=0.0 to z=1.10
    ret1 = bmesh.ops.create_cube(bm, size=1.0)
    for v in ret1["verts"]:
        v.co = Vector((v.co.x * 2.0 * bx, v.co.y * 2.0 * by, (v.co.z + 0.5) * 2.0 * bz + 0.1))

    # Segment 2: Upper torso block (slightly shifted forward in +Y for anterior/posterior asymmetry)
    ret2 = bmesh.ops.create_cube(bm, size=1.0)
    for v in ret2["verts"]:
        v.co = Vector((v.co.x * 0.44, v.co.y * 0.28 + 0.04, (v.co.z + 0.5) * 0.45 + 0.95))

    # Segment 3: Asymmetric right arm protruding strictly along +X with +Y tilt
    ret3 = bmesh.ops.create_cube(bm, size=1.0)
    for v in ret3["verts"]:
        x = (v.co.x + 0.5) * arm_len + arm_x * 0.45
        y = v.co.y * 0.14 + arm_tilt_y * (v.co.x + 0.5)
        z = v.co.z * 0.14 + 1.28
        v.co = Vector((x, y, z))

    # Segment 4: Small asymmetric left-shoulder fin (-X, +Z) for unambiguous handedness
    ret4 = bmesh.ops.create_cube(bm, size=1.0)
    for v in ret4["verts"]:
        v.co = Vector((v.co.x * 0.12 - 0.28, v.co.y * 0.10 - 0.05, v.co.z * 0.18 + 1.44))

    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    return mesh


def _attach_principled_material(obj: bpy.types.Object, mat_name: str, rgba: list[float]) -> None:
    mat = bpy.data.materials.new(name=mat_name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf is not None:
        bsdf.inputs["Base Color"].default_value = tuple(float(c) for c in rgba)
        bsdf.inputs["Roughness"].default_value = 0.45
    obj.data.materials.append(mat)


def run_build(spec: dict, asset_paths: dict[str, str], ctx: dict) -> dict:
    """Build deterministic scene geometry, cameras, and shared-display-name targets."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.name = "JenevelleV4Scene"
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    scene.unit_settings.length_unit = "METERS"

    palette_path = asset_paths["asymmetric_rig_palette_v1"]
    with open(palette_path, "r", encoding="utf-8") as fh:
        palette = json.load(fh)
    ctx["palette"] = palette

    # Primary asymmetric rig mesh
    primary_mesh = _create_asymmetric_primary_mesh("RigPrimaryMeshData", palette)
    primary_mesh_obj = bpy.data.objects.new("RigPrimaryMesh", primary_mesh)
    scene.collection.objects.link(primary_mesh_obj)
    _attach_principled_material(
        primary_mesh_obj,
        "Mat_RigPrimary",
        palette["primary_rig"]["base_color_rgba"],
    )

    # Secondary rig mesh (beacon pylon offset to -X, +Y)
    sec = palette["secondary_rig"]
    sec_offset = tuple(float(c) for c in sec["beacon_offset"])
    sec_h = float(sec["beacon_height"])
    sec_mesh = _create_box_mesh(
        "RigSecondaryMeshData",
        center=(0.0, 0.0, sec_h * 0.5),
        half_extents=(0.11, 0.11, sec_h * 0.5),
    )
    sec_mesh_obj = bpy.data.objects.new("RigSecondaryMesh", sec_mesh)
    sec_mesh_obj.location = Vector(sec_offset)
    scene.collection.objects.link(sec_mesh_obj)
    _attach_principled_material(
        sec_mesh_obj,
        "Mat_RigSecondary",
        sec["base_color_rgba"],
    )

    # Main camera from spec
    cam_spec = spec["camera"]
    cam_data = bpy.data.cameras.new(cam_spec["name"])
    cam_data.lens = float(cam_spec["lens_mm"])
    cam_data.clip_start = float(cam_spec["clip_start"])
    cam_data.clip_end = float(cam_spec["clip_end"])
    cam_obj = bpy.data.objects.new(cam_spec["name"], cam_data)
    cam_obj.location = Vector(tuple(float(v) for v in cam_spec["location"]))
    cam_obj.rotation_mode = "XYZ"
    cam_obj.rotation_euler = tuple(math.radians(float(a)) for a in cam_spec["rotation_deg"])
    scene.collection.objects.link(cam_obj)
    scene.camera = cam_obj

    # Equal-display-name slot fixture targets:
    #   1) Object named "SharedTarget" (slot identifier OBSharedTarget, name_display "SharedTarget")
    #   2) Camera datablock named "SharedTarget" (slot identifier CASharedTarget, name_display "SharedTarget")
    shared_empty = bpy.data.objects.new("SharedTarget", None)
    shared_empty.empty_display_type = "PLAIN_AXES"
    shared_empty.location = Vector((0.6, -0.4, 0.25))
    scene.collection.objects.link(shared_empty)

    shared_cam_data = bpy.data.cameras.new("SharedTarget")
    shared_cam_data.lens = 35.0
    shared_cam_obj = bpy.data.objects.new("SharedTargetCam", shared_cam_data)
    shared_cam_obj.location = Vector((1.5, -2.5, 1.4))
    shared_cam_obj.rotation_mode = "XYZ"
    shared_cam_obj.rotation_euler = (math.radians(78.0), 0.0, math.radians(24.0))
    scene.collection.objects.link(shared_cam_obj)

    ctx["objects"] = {
        "primary_mesh": primary_mesh_obj,
        "secondary_mesh": sec_mesh_obj,
        "main_camera": cam_obj,
        "shared_target_obj": shared_empty,
        "shared_target_cam_obj": shared_cam_obj,
        "shared_target_cam_data": shared_cam_data,
    }

    return {
        "stage": "build",
        "status": "ok",
        "object_count": len(scene.collection.objects),
        "primary_mesh_verts": len(primary_mesh.vertices),
        "secondary_mesh_verts": len(sec_mesh.vertices),
        "palette_asset_path": os.path.basename(palette_path),
    }
