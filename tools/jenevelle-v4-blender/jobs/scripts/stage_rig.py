"""Pinned Blender 5.x headless stage: build asymmetric armatures and deterministic skin weights."""

from __future__ import annotations

import bpy
from mathutils import Vector


def _build_primary_armature(scene: bpy.types.Scene, palette: dict) -> bpy.types.Object:
    arm_data = bpy.data.armatures.new("RigPrimaryArmature")
    arm_obj = bpy.data.objects.new("RigPrimary", arm_data)
    scene.collection.objects.link(arm_obj)

    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    pr = palette["primary_rig"]
    arm_x = float(pr["right_arm_offset_x"])
    arm_len = float(pr["right_arm_length"])
    arm_tilt_y = float(pr["right_arm_tilt_y"])

    b_root = eb.new("root")
    b_root.head = Vector((0.0, 0.0, 0.0))
    b_root.tail = Vector((0.0, 0.0, 0.85))
    b_root.roll = 0.0

    b_spine = eb.new("spine_upper")
    b_spine.head = Vector((0.0, 0.0, 0.85))
    b_spine.tail = Vector((0.0, 0.05, 1.45))
    b_spine.parent = b_root
    b_spine.use_connect = True
    b_spine.roll = 0.0

    # Strictly asymmetric right-side bone (+X, slight +Y forward tilt)
    b_arm = eb.new("arm_right_asym")
    b_arm.head = Vector((0.18, 0.02, 1.28))
    b_arm.tail = Vector((0.18 + arm_len + arm_x * 0.15, 0.02 + arm_tilt_y, 1.32))
    b_arm.parent = b_spine
    b_arm.use_connect = False
    b_arm.roll = 0.125

    bpy.ops.object.mode_set(mode="OBJECT")

    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "XYZ"

    return arm_obj


def _bind_primary_mesh(arm_obj: bpy.types.Object, mesh_obj: bpy.types.Object) -> None:
    mesh_obj.parent = arm_obj
    mod = mesh_obj.modifiers.new(name="ArmatureDeform", type="ARMATURE")
    mod.object = arm_obj

    vg_root = mesh_obj.vertex_groups.new(name="root")
    vg_spine = mesh_obj.vertex_groups.new(name="spine_upper")
    vg_arm = mesh_obj.vertex_groups.new(name="arm_right_asym")

    for v in mesh_obj.data.vertices:
        idx = v.index
        x, _y, z = v.co.x, v.co.y, v.co.z
        if x > 0.24 and z > 1.05:
            vg_arm.add([idx], 1.0, "REPLACE")
        elif z >= 0.88:
            vg_spine.add([idx], 1.0, "REPLACE")
        else:
            vg_root.add([idx], 1.0, "REPLACE")


def _build_secondary_armature(scene: bpy.types.Scene, palette: dict) -> bpy.types.Object:
    sec = palette["secondary_rig"]
    sec_offset = Vector(tuple(float(c) for c in sec["beacon_offset"]))
    sec_h = float(sec["beacon_height"])

    arm_data = bpy.data.armatures.new("RigSecondaryArmature")
    arm_obj = bpy.data.objects.new("RigSecondary", arm_data)
    arm_obj.location = sec_offset
    scene.collection.objects.link(arm_obj)

    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    b_sec_root = eb.new("sec_root")
    b_sec_root.head = Vector((0.0, 0.0, 0.0))
    b_sec_root.tail = Vector((0.0, 0.0, sec_h * 0.5))
    b_sec_root.roll = 0.0

    b_tip = eb.new("beacon_tip")
    b_tip.head = Vector((0.0, 0.0, sec_h * 0.5))
    b_tip.tail = Vector((0.0, 0.0, sec_h))
    b_tip.parent = b_sec_root
    b_tip.use_connect = True
    b_tip.roll = 0.0

    bpy.ops.object.mode_set(mode="OBJECT")

    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "XYZ"

    return arm_obj


def _bind_secondary_mesh(arm_obj: bpy.types.Object, mesh_obj: bpy.types.Object) -> None:
    mesh_obj.location = Vector((0.0, 0.0, 0.0))
    mesh_obj.parent = arm_obj
    mod = mesh_obj.modifiers.new(name="ArmatureDeform", type="ARMATURE")
    mod.object = arm_obj

    vg_root = mesh_obj.vertex_groups.new(name="sec_root")
    vg_tip = mesh_obj.vertex_groups.new(name="beacon_tip")
    for v in mesh_obj.data.vertices:
        if v.co.z >= 0.325:
            vg_tip.add([v.index], 1.0, "REPLACE")
        else:
            vg_root.add([v.index], 1.0, "REPLACE")


def run_rig(spec: dict, ctx: dict) -> dict:
    """Create asymmetric RigPrimary (3 bones) and RigSecondary (2 bones) and bind meshes."""
    scene = bpy.context.scene
    palette = ctx["palette"]

    primary_arm = _build_primary_armature(scene, palette)
    _bind_primary_mesh(primary_arm, ctx["objects"]["primary_mesh"])

    secondary_arm = _build_secondary_armature(scene, palette)
    _bind_secondary_mesh(secondary_arm, ctx["objects"]["secondary_mesh"])

    ctx["objects"]["primary_rig"] = primary_arm
    ctx["objects"]["secondary_rig"] = secondary_arm

    return {
        "stage": "rig",
        "status": "ok",
        "rigs": {
            "RigPrimary": [b.name for b in primary_arm.data.bones],
            "RigSecondary": [b.name for b in secondary_arm.data.bones],
        },
    }
