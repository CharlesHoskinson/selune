#!/usr/bin/env python3
"""
Headless Blender 5.3.0 glTF 2.0 export & re-import fixture harness for Jenevelle v4
(`SWB4-221`..`SWB4-225`).

Runs strictly under:
  blender --background --factory-startup --python blender_export_fixture.py -- <subcommand> ...
"""

import argparse
import hashlib
import json
import math
import os
import sys

import bpy
from mathutils import Euler, Matrix, Vector


def b2g_point(v):
    """Pinned Blender (+X right, +Y forward, +Z up) -> glTF (+X right, +Y up, -Z forward)."""
    return [round(float(v.x), 6), round(float(v.z), 6), round(float(-v.y), 6)]


def b2g_vec(v):
    """Direction vector transform under M_b2g = [[1,0,0],[0,0,1],[0,-1,0]], det=+1."""
    return [round(float(v.x), 6), round(float(v.z), 6), round(float(-v.y), 6)]


def vec_list(v):
    return [round(float(v.x), 6), round(float(v.y), 6), round(float(v.z), 6)]


def quat_list(q):
    # Canonical hemisphere (qw >= 0) for deterministic comparison
    w, x, y, z = float(q.w), float(q.x), float(q.y), float(q.z)
    if w < 0.0:
        w, x, y, z = -w, -x, -y, -z
    return [round(x, 6), round(y, 6), round(z, 6), round(w, 6)]


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while True:
            chunk = f.read(65536)
            if not chunk:
                break
            h.update(chunk)
    return h.hexdigest()


BONE_SPEC = [
    # (name, parent, head_m, tail_m, roll_rad) — strictly asymmetric across X, Y, Z in meters
    ("Root", None, (0.0, 0.0, 0.0), (0.0, 0.0, 0.45), 0.0),
    ("Spine", "Root", (0.0, 0.0, 0.45), (0.06, 0.04, 1.15), 0.12),
    ("LeftShoulder", "Spine", (0.06, 0.04, 1.15), (0.38, 0.11, 1.38), 0.25),
    ("LeftHand", "LeftShoulder", (0.38, 0.11, 1.38), (0.86, 0.24, 1.22), -0.18),
    ("RightShoulder", "Spine", (0.06, 0.04, 1.15), (-0.31, -0.07, 1.44), -0.31),
    ("RightHand", "RightShoulder", (-0.31, -0.07, 1.44), (-0.63, 0.42, 1.71), 0.27),
]

CLIP_SPECS = [
    {
        "clip_id": "clip.hero.walk.primary",
        "action_name": "JnvAct_WalkPrimary",
        "slot_name": "HeroRig_WalkPrimary",
        "display_name": "Walk",  # Intentionally repeated display name (SWB4-222)
        "frame_start": 0,
        "frame_end": 24,
        "fps": 24,
        "interpolation": "LINEAR",
        "gltf_interpolation": "LINEAR",
        "bone": "LeftHand",
        "prop": "location",
        "axis_index": 2,
        "start_val": 0.0,
        "mid_val": 0.28,
        "end_val": 0.0,
        "sample_frame": 12,
    },
    {
        "clip_id": "clip.hero.walk.combat",
        "action_name": "JnvAct_WalkCombat",
        "slot_name": "HeroRig_WalkCombat",
        "display_name": "Walk",  # Repeated display name with distinct clip_id/slot/duration/interp
        "frame_start": 0,
        "frame_end": 36,
        "fps": 24,
        "interpolation": "CONSTANT",
        "gltf_interpolation": "STEP",
        "bone": "RightHand",
        "prop": "location",
        "axis_index": 1,
        "start_val": 0.0,
        "mid_val": -0.34,
        "end_val": -0.10,
        "sample_frame": 18,
    },
]


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    scene.unit_settings.length_unit = "METERS"
    scene.render.fps = 24
    scene.render.fps_base = 1.0
    scene.frame_start = 0
    scene.frame_end = 36
    scene.frame_set(0)
    return scene


def build_asymmetric_rig_scene(double_scale=False, merge_by_display_name=False):
    scene = clear_scene()
    scale_factor = 2.0 if double_scale else 1.0

    # 1. Build asymmetric armature in meters
    arm_data = bpy.data.armatures.new("JenevelleAsymRigData")
    arm_obj = bpy.data.objects.new("JenevelleAsymRig", arm_data)
    scene.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    arm_obj.select_set(True)

    bpy.ops.object.mode_set(mode="EDIT")
    edit_bones = arm_data.edit_bones
    created = {}
    for name, parent_name, head, tail, roll in BONE_SPEC:
        eb = edit_bones.new(name)
        eb.head = Vector(head) * scale_factor
        eb.tail = Vector(tail) * scale_factor
        eb.roll = roll
        if parent_name is not None:
            eb.parent = created[parent_name]
            eb.use_connect = False
        created[name] = eb
    bpy.ops.object.mode_set(mode="OBJECT")

    # Apply deterministic asymmetric rest-layer pose offset? Keep rest pose exact and animate via slotted actions.
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "XYZ"

    # 2. Build skinned asymmetric mesh (prism/limb boxes around each bone) with strictly normalized weights
    mesh_data = bpy.data.meshes.new("JenevelleAsymBodyMesh")
    verts = []
    faces = []
    vert_weights = []

    def add_bone_box(bone_name, parent_name, p0, p1, half_w):
        base = len(verts)
        v0 = Vector(p0) * scale_factor
        v1 = Vector(p1) * scale_factor
        d = (v1 - v0).normalized()
        ref = Vector((0.0, 1.0, 0.0)) if abs(d.y) < 0.9 else Vector((1.0, 0.0, 0.0))
        u = d.cross(ref).normalized() * (half_w * scale_factor)
        w = d.cross(u).normalized() * (half_w * scale_factor)
        ring0 = [v0 - u - w, v0 + u - w, v0 + u + w, v0 - u + w]
        ring1 = [v1 - u - w, v1 + u - w, v1 + u + w, v1 - u + w]
        for pt in ring0:
            verts.append((pt.x, pt.y, pt.z))
            if parent_name is not None:
                vert_weights.append([(bone_name, 0.75), (parent_name, 0.25)])
            else:
                vert_weights.append([(bone_name, 1.0)])
        for pt in ring1:
            verts.append((pt.x, pt.y, pt.z))
            vert_weights.append([(bone_name, 1.0)])
        faces.extend([
            (base + 0, base + 3, base + 2, base + 1),
            (base + 4, base + 5, base + 6, base + 7),
            (base + 0, base + 1, base + 5, base + 4),
            (base + 1, base + 2, base + 6, base + 5),
            (base + 2, base + 3, base + 7, base + 6),
            (base + 3, base + 0, base + 4, base + 7),
        ])

    for name, parent_name, head, tail, _roll in BONE_SPEC:
        hw = 0.07 if name in ("Root", "Spine") else 0.045
        add_bone_box(name, parent_name, head, tail, hw)

    mesh_data.from_pydata(verts, [], faces)
    mesh_data.update()

    # Add a simple deterministic Principled BSDF material
    mat = bpy.data.materials.new("JenevelleCoreMat")
    mat.use_nodes = True
    mesh_data.materials.append(mat)

    mesh_obj = bpy.data.objects.new("JenevelleAsymBody", mesh_data)
    scene.collection.objects.link(mesh_obj)
    # Keep skinned mesh at scene root (glTF 2.0 spec best practice: avoids NODE_SKINNED_MESH_NON_ROOT)
    arm_mod = mesh_obj.modifiers.new(name="Armature", type="ARMATURE")
    arm_mod.object = arm_obj

    vgroups = {}
    for name, *_ in BONE_SPEC:
        vgroups[name] = mesh_obj.vertex_groups.new(name=name)
    for vi, wlist in enumerate(vert_weights):
        total = sum(val for _, val in wlist)
        assert abs(total - 1.0) < 1e-6, f"Unnormalized weight on vertex {vi}: {total}"
        for bname, wval in wlist:
            vgroups[bname].add([vi], wval, "REPLACE")

    # 3. Build asymmetric camera in meters
    cam_data = bpy.data.cameras.new("ShotCameraData")
    cam_data.lens = 50.0
    cam_data.clip_start = 0.1
    cam_data.clip_end = 100.0
    cam_obj = bpy.data.objects.new("ShotCamera", cam_data)
    cam_obj.location = Vector((2.4, -3.7, 1.85)) * scale_factor
    cam_obj.rotation_mode = "XYZ"
    cam_obj.rotation_euler = Euler((1.18, 0.07, 0.56), "XYZ")
    scene.collection.objects.link(cam_obj)
    scene.camera = cam_obj

    # 4. Build two Blender 5.3 slotted actions with repeated display names ("Walk")
    arm_obj.animation_data_create()
    clip_records = []

    for idx, spec in enumerate(CLIP_SPECS):
        act = bpy.data.actions.new(spec["action_name"])
        slot = act.slots.new(id_type="OBJECT", name=spec["slot_name"])
        layer = act.layers.new(f"Layer_{idx}")
        strip = layer.strips.new(type="KEYFRAME")
        cb = strip.channelbag(slot, ensure=True)

        data_path = f'pose.bones["{spec["bone"]}"].{spec["prop"]}'
        mid_frame = (spec["frame_start"] + spec["frame_end"]) // 2
        for ax in range(3):
            fc = cb.fcurves.new(data_path=data_path, index=ax)
            if ax == spec["axis_index"]:
                pts = [
                    (float(spec["frame_start"]), float(spec["start_val"])),
                    (float(mid_frame), float(spec["mid_val"])),
                    (float(spec["frame_end"]), float(spec["end_val"])),
                ]
            else:
                pts = [
                    (float(spec["frame_start"]), 0.0),
                    (float(mid_frame), 0.0),
                    (float(spec["frame_end"]), 0.0),
                ]
            for fr, val in pts:
                kp = fc.keyframe_points.insert(fr, val)
                kp.interpolation = spec["interpolation"]
            fc.update()

        # Also keyframe Spine location slightly so multi-bone animation is exercised
        for ax in range(3):
            fc2 = cb.fcurves.new(data_path='pose.bones["Spine"].location', index=ax)
            mid_v = (0.06 if idx == 0 else -0.08) if ax == 1 else 0.0
            for fr, val in [
                (float(spec["frame_start"]), 0.0),
                (float(mid_frame), mid_v),
                (float(spec["frame_end"]), 0.0),
            ]:
                kp2 = fc2.keyframe_points.insert(fr, val)
                kp2.interpolation = spec["interpolation"]
            fc2.update()

        # Store provenance extras on the Blender action
        act["jenevelle_clip_id"] = spec["clip_id"]
        act["jenevelle_display_name"] = spec["display_name"]
        act["jenevelle_slot_identifier"] = slot.identifier
        act["jenevelle_slot_handle"] = int(slot.handle)

        # Push onto NLA track:
        # In normal mode, each clip gets a unique canonical NLA track name equal to clip_id
        # (so glTF animation names never collide even though display_name == "Walk" for both!).
        # In negative-control mutant mode (merge_by_display_name), both tracks use the repeated
        # display_name "Walk" so Blender merges them into a single glTF animation!
        track = arm_obj.animation_data.nla_tracks.new()
        track.name = spec["display_name"] if merge_by_display_name else spec["clip_id"]
        nla_strip = track.strips.new(
            name=spec["display_name"] if merge_by_display_name else spec["clip_id"],
            start=spec["frame_start"],
            action=act,
        )
        nla_strip.action_slot = slot
        nla_strip.frame_end = float(spec["frame_end"])
        track.mute = False

        clip_records.append({
            "clip_id": spec["clip_id"],
            "action_name": act.name,
            "display_name": spec["display_name"],
            "slot_identifier": slot.identifier,
            "slot_handle": int(slot.handle),
            "frame_start": spec["frame_start"],
            "frame_end": spec["frame_end"],
            "frame_count": spec["frame_end"] - spec["frame_start"],
            "duration_s": round((spec["frame_end"] - spec["frame_start"]) / float(spec["fps"]), 6),
            "sample_rate": {"num": spec["fps"], "den": 1},
            "blender_interpolation": spec["interpolation"],
            "gltf_interpolation": spec["gltf_interpolation"],
            "sample_frame": spec["sample_frame"],
            "track_name": track.name,
        })

    # Mute NLA while capturing rest-pose oracle, then evaluate each clip individually for animated samples
    for t in arm_obj.animation_data.nla_tracks:
        t.mute = True
    arm_obj.animation_data.action = None
    bpy.context.view_layer.update()

    return scene, arm_obj, mesh_obj, cam_obj, clip_records


def capture_scene_oracle(scene, arm_obj, mesh_obj, cam_obj, clip_records):
    bpy.context.view_layer.update()
    depsgraph = bpy.context.evaluated_depsgraph_get()

    bones_oracle = {}
    for pb in arm_obj.pose.bones:
        world_mat = arm_obj.matrix_world @ pb.matrix
        world_head = arm_obj.matrix_world @ pb.head
        world_tail = arm_obj.matrix_world @ pb.tail
        bones_oracle[pb.name] = {
            "parent": pb.parent.name if pb.parent else None,
            "blender_head_m": vec_list(world_head),
            "blender_tail_m": vec_list(world_tail),
            "gltf_head_m": b2g_point(world_head),
            "gltf_tail_m": b2g_point(world_tail),
            "blender_quat": quat_list(world_mat.to_quaternion()),
        }

    # Mesh world-space bounding box in meters
    eval_mesh_obj = mesh_obj.evaluated_get(depsgraph)
    world_corners = [eval_mesh_obj.matrix_world @ Vector(c) for c in eval_mesh_obj.bound_box]
    b_min = [round(min(v[i] for v in world_corners), 6) for i in range(3)]
    b_max = [round(max(v[i] for v in world_corners), 6) for i in range(3)]
    b_dim = [round(b_max[i] - b_min[i], 6) for i in range(3)]

    g_corners = [b2g_point(v) for v in world_corners]
    g_min = [round(min(v[i] for v in g_corners), 6) for i in range(3)]
    g_max = [round(max(v[i] for v in g_corners), 6) for i in range(3)]

    # Camera world transform and basis vectors (Blender cameras look down local -Z, up +Y, right +X)
    cm = cam_obj.matrix_world
    cam_pos = cm.to_translation()
    cam_rot3 = cm.to_3x3().normalized()
    cam_right = cam_rot3 @ Vector((1.0, 0.0, 0.0))
    cam_up = cam_rot3 @ Vector((0.0, 1.0, 0.0))
    cam_fwd = cam_rot3 @ Vector((0.0, 0.0, -1.0))

    camera_oracle = {
        "name": cam_obj.name,
        "lens_mm": float(cam_obj.data.lens),
        "blender_position_m": vec_list(cam_pos),
        "gltf_position_m": b2g_point(cam_pos),
        "blender_right": vec_list(cam_right),
        "blender_up": vec_list(cam_up),
        "blender_forward": vec_list(cam_fwd),
        "gltf_right": b2g_vec(cam_right),
        "gltf_up": b2g_vec(cam_up),
        "gltf_forward": b2g_vec(cam_fwd),
    }

    # Sample animated bone pose for each clip individually
    clip_samples = {}
    tracks = list(arm_obj.animation_data.nla_tracks)
    for rec, tr in zip(clip_records, tracks):
        for other in tracks:
            other.mute = True
        tr.mute = False
        scene.frame_set(rec["sample_frame"])
        bpy.context.view_layer.update()
        sampled = {}
        for pb in arm_obj.pose.bones:
            wh = arm_obj.matrix_world @ pb.head
            wt = arm_obj.matrix_world @ pb.tail
            sampled[pb.name] = {
                "blender_head_m": vec_list(wh),
                "blender_tail_m": vec_list(wt),
                "gltf_head_m": b2g_point(wh),
                "gltf_tail_m": b2g_point(wt),
            }
        clip_samples[rec["clip_id"]] = {
            "sample_frame": rec["sample_frame"],
            "sample_rate": rec["sample_rate"],
            "bones": sampled,
        }

    # Re-enable all NLA tracks for export and reset to frame 0
    for tr in tracks:
        tr.mute = False
    scene.frame_set(0)
    bpy.context.view_layer.update()

    return {
        "schema": "jenevelle-v4-scene-oracle/1",
        "blender_version": bpy.app.version_string,
        "units": {
            "system": scene.unit_settings.system,
            "length_unit": scene.unit_settings.length_unit,
            "scale_length": float(scene.unit_settings.scale_length),
        },
        "coordinate_contract": {
            "source_frame": "blender_z_up_right_handed",
            "target_frame": "gltf_y_up_right_handed",
            "matrix_blender_to_gltf": [[1, 0, 0], [0, 0, 1], [0, -1, 0]],
            "determinant": 1,
        },
        "bones_rest": bones_oracle,
        "mesh_bbox": {
            "blender_min_m": b_min,
            "blender_max_m": b_max,
            "blender_dim_m": b_dim,
            "gltf_min_m": g_min,
            "gltf_max_m": g_max,
        },
        "camera": camera_oracle,
        "clips": clip_records,
        "clip_samples": clip_samples,
    }


def cmd_export(args):
    double_scale = args.mutant == "double-scale"
    wrong_axis = args.mutant == "wrong-axis"
    merge_by_display = args.mutant == "merge-by-display-name"

    scene, arm_obj, mesh_obj, cam_obj, clip_records = build_asymmetric_rig_scene(
        double_scale=double_scale,
        merge_by_display_name=merge_by_display,
    )

    oracle = capture_scene_oracle(scene, arm_obj, mesh_obj, cam_obj, clip_records)
    oracle["export_profile"] = args.profile
    oracle["mutant"] = args.mutant or "none"

    if args.oracle_out:
        os.makedirs(os.path.dirname(os.path.abspath(args.oracle_out)), exist_ok=True)
        with open(args.oracle_out, "w", encoding="utf-8") as f:
            json.dump(oracle, f, indent=2, sort_keys=True)

    os.makedirs(os.path.dirname(os.path.abspath(args.glb_out)), exist_ok=True)

    export_kwargs = dict(
        filepath=args.glb_out,
        export_format="GLB",
        export_yup=(not wrong_axis),
        export_cameras=True,
        export_skins=True,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_merge_animation="NLA_TRACK" if merge_by_display else "NONE",
        export_extras=True,
        export_bake_animation=False,
        export_force_sampling=False,
        export_optimize_animation_size=False,
        export_anim_slide_to_zero=True,
    )

    if args.profile == "draco":
        export_kwargs["export_draco_mesh_compression_enable"] = True
        export_kwargs["export_draco_mesh_compression_level"] = 6
        export_kwargs["export_draco_position_quantization"] = 14
        export_kwargs["export_draco_normal_quantization"] = 10
    elif args.profile == "meshopt":
        export_kwargs["export_meshopt_compression_enable"] = True
        export_kwargs["export_meshopt_extension"] = "EXT_meshopt_compression"

    res = bpy.ops.export_scene.gltf(**export_kwargs)
    if "FINISHED" not in res:
        raise RuntimeError(f"Blender glTF export failed: {res}")

    print(
        json.dumps(
            {
                "status": "exported",
                "glb_out": args.glb_out,
                "glb_bytes": os.path.getsize(args.glb_out),
                "glb_sha256": sha256_file(args.glb_out),
                "profile": args.profile,
                "mutant": args.mutant or "none",
            }
        )
    )


def cmd_reimport(args):
    scene = clear_scene()
    res = bpy.ops.import_scene.gltf(filepath=args.glb_in)
    if "FINISHED" not in res:
        raise RuntimeError(f"Blender glTF re-import failed: {res}")

    bpy.context.view_layer.update()
    depsgraph = bpy.context.evaluated_depsgraph_get()

    arm_obj = None
    mesh_obj = None
    cam_obj = None
    for obj in scene.objects:
        if obj.type == "ARMATURE" and arm_obj is None:
            arm_obj = obj
        elif obj.type == "MESH" and mesh_obj is None:
            mesh_obj = obj
        elif obj.type == "CAMERA" and cam_obj is None:
            cam_obj = obj

    if arm_obj is None or mesh_obj is None or cam_obj is None:
        raise RuntimeError(
            f"Missing re-imported objects: arm={arm_obj}, mesh={mesh_obj}, cam={cam_obj}"
        )

    # Disable NLA / active action to measure rest pose
    saved_action = None
    saved_slot = None
    tracks = []
    if arm_obj.animation_data:
        saved_action = arm_obj.animation_data.action
        saved_slot = getattr(arm_obj.animation_data, "action_slot", None)
        tracks = list(arm_obj.animation_data.nla_tracks)
        for tr in tracks:
            tr.mute = True
        arm_obj.animation_data.action = None
    for pb in arm_obj.pose.bones:
        pb.location = (0.0, 0.0, 0.0)
        pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
        pb.rotation_euler = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)
    scene.frame_set(0)
    bpy.context.view_layer.update()

    bones_reimp = {}
    for pb in arm_obj.pose.bones:
        wh = arm_obj.matrix_world @ pb.head
        wt = arm_obj.matrix_world @ pb.tail
        world_mat = arm_obj.matrix_world @ pb.matrix
        bones_reimp[pb.name] = {
            "parent": pb.parent.name if pb.parent else None,
            "blender_head_m": vec_list(wh),
            "blender_tail_m": vec_list(wt),
            "gltf_head_m": b2g_point(wh),
            "gltf_tail_m": b2g_point(wt),
            "blender_quat": quat_list(world_mat.to_quaternion()),
        }

    eval_mesh_obj = mesh_obj.evaluated_get(depsgraph)
    world_corners = [eval_mesh_obj.matrix_world @ Vector(c) for c in eval_mesh_obj.bound_box]
    b_min = [round(min(v[i] for v in world_corners), 6) for i in range(3)]
    b_max = [round(max(v[i] for v in world_corners), 6) for i in range(3)]
    b_dim = [round(b_max[i] - b_min[i], 6) for i in range(3)]

    cm = cam_obj.matrix_world
    cam_pos = cm.to_translation()
    cam_rot3 = cm.to_3x3().normalized()
    camera_reimp = {
        "name": cam_obj.name,
        "blender_position_m": vec_list(cam_pos),
        "gltf_position_m": b2g_point(cam_pos),
        "blender_right": vec_list(cam_rot3 @ Vector((1.0, 0.0, 0.0))),
        "blender_up": vec_list(cam_rot3 @ Vector((0.0, 1.0, 0.0))),
        "blender_forward": vec_list(cam_rot3 @ Vector((0.0, 0.0, -1.0))),
    }

    # Inspect re-imported actions & slots
    reimported_actions = []
    for act in bpy.data.actions:
        interps = set()
        frame_min = None
        frame_max = None
        slots = [s.identifier for s in act.slots]
        for layer in act.layers:
            for st in layer.strips:
                for slot in act.slots:
                    cb = st.channelbag(slot, ensure=False)
                    if cb is None:
                        continue
                    for fc in cb.fcurves:
                        for kp in fc.keyframe_points:
                            interps.add(kp.interpolation)
                            fr = float(kp.co.x)
                            frame_min = fr if frame_min is None else min(frame_min, fr)
                            frame_max = fr if frame_max is None else max(frame_max, fr)
        reimported_actions.append({
            "name": act.name,
            "slots": slots,
            "frame_min": frame_min,
            "frame_max": frame_max,
            "duration_s": round(((frame_max or 0.0) - (frame_min or 0.0)) / 24.0, 6),
            "interpolations": sorted(interps),
        })

    # Sample animated poses for each re-imported action on the armature
    action_samples = {}
    for act in bpy.data.actions:
        if not arm_obj.animation_data:
            arm_obj.animation_data_create()
        for tr in arm_obj.animation_data.nla_tracks:
            tr.mute = True
        arm_obj.animation_data.action = act
        if len(act.slots) > 0:
            arm_obj.animation_data.action_slot = act.slots[0]
        # Match sample frame from CLIP_SPECS if name matches, else frame 13
        sframe = 13
        for sp in CLIP_SPECS:
            if sp["clip_id"] in act.name:
                sframe = sp["sample_frame"]
        scene.frame_set(sframe)
        bpy.context.view_layer.update()
        sampled = {}
        for pb in arm_obj.pose.bones:
            wh = arm_obj.matrix_world @ pb.head
            wt = arm_obj.matrix_world @ pb.tail
            sampled[pb.name] = {
                "blender_head_m": vec_list(wh),
                "blender_tail_m": vec_list(wt),
                "gltf_head_m": b2g_point(wh),
                "gltf_tail_m": b2g_point(wt),
            }
        action_samples[act.name] = {"sample_frame": sframe, "bones": sampled}

    out_data = {
        "schema": "jenevelle-v4-reimport-report/1",
        "glb_in": args.glb_in,
        "glb_sha256": sha256_file(args.glb_in),
        "blender_version": bpy.app.version_string,
        "bones_rest": bones_reimp,
        "mesh_bbox": {
            "blender_min_m": b_min,
            "blender_max_m": b_max,
            "blender_dim_m": b_dim,
        },
        "camera": camera_reimp,
        "actions": reimported_actions,
        "action_samples": action_samples,
    }

    if args.report_out:
        os.makedirs(os.path.dirname(os.path.abspath(args.report_out)), exist_ok=True)
        with open(args.report_out, "w", encoding="utf-8") as f:
            json.dump(out_data, f, indent=2, sort_keys=True)

    print(json.dumps({"status": "reimported", "glb_sha256": out_data["glb_sha256"], "action_count": len(reimported_actions)}))


def main():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    else:
        argv = []

    parser = argparse.ArgumentParser(description="Jenevelle v4 Blender 5.3 glTF fixture tool")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_exp = sub.add_parser("export")
    p_exp.add_argument("--glb-out", required=True)
    p_exp.add_argument("--oracle-out", required=True)
    p_exp.add_argument("--profile", choices=["core", "draco", "meshopt"], default="core")
    p_exp.add_argument("--mutant", choices=["none", "wrong-axis", "double-scale", "merge-by-display-name"], default="none")

    p_re = sub.add_parser("reimport")
    p_re.add_argument("--glb-in", required=True)
    p_re.add_argument("--report-out", required=True)

    args = parser.parse_args(argv)
    if args.cmd == "export":
        cmd_export(args)
    elif args.cmd == "reimport":
        cmd_reimport(args)


if __name__ == "__main__":
    main()
