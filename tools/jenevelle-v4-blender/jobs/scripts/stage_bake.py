"""Pinned Blender 5.x headless stage: evaluate rational frame samples and verify slotted channelbags."""

from __future__ import annotations

import bpy


def _r6(v: float) -> float:
    out = round(float(v), 6)
    return 0.0 if out == 0.0 else out


def _vec3(v) -> list[float]:
    return [_r6(v.x), _r6(v.y), _r6(v.z)]


def _mat4(m) -> list[list[float]]:
    return [[_r6(m[r][c]) for c in range(4)] for r in range(4)]


def extract_canonical_slotted_actions() -> list[dict]:
    """Read actions strictly through action -> layers -> strips -> channelbag(slot)."""
    actions_out = []
    for action in sorted(bpy.data.actions, key=lambda a: a.name):
        clip_id = str(action.get("jenevelle_clip_id", ""))
        layers_out = []
        for layer in action.layers:
            strips_out = []
            for strip in layer.strips:
                bags_out = []
                for slot in sorted(action.slots, key=lambda s: s.identifier):
                    bag = strip.channelbag(slot)
                    if bag is None:
                        continue
                    fcurves_out = []
                    for fc in sorted(bag.fcurves, key=lambda c: (c.data_path, c.array_index)):
                        pts = [
                            [_r6(kp.co.x), _r6(kp.co.y)]
                            for kp in fc.keyframe_points
                        ]
                        fcurves_out.append(
                            {
                                "data_path": fc.data_path,
                                "array_index": int(fc.array_index),
                                "keyframes": pts,
                            }
                        )
                    bags_out.append(
                        {
                            "slot_identifier": slot.identifier,
                            "slot_name_display": slot.name_display,
                            "target_id_type": slot.target_id_type,
                            "clip_id": clip_id,
                            "fcurves": fcurves_out,
                        }
                    )
                strips_out.append({"strip_type": strip.type, "channelbags": bags_out})
            layers_out.append({"layer_name": layer.name, "strips": strips_out})

        actions_out.append(
            {
                "action_name": action.name,
                "clip_id": clip_id,
                "scene_revision": str(action.get("jenevelle_scene_revision", "")),
                "slots": [
                    {
                        "slot_identifier": s.identifier,
                        "slot_name_display": s.name_display,
                        "target_id_type": s.target_id_type,
                    }
                    for s in sorted(action.slots, key=lambda s: s.identifier)
                ],
                "layers": layers_out,
            }
        )
    return actions_out


def extract_target_bindings() -> list[dict]:
    """Collect authoritative (target_id_type, target_name, action_name, slot_identifier, clip_id)."""
    bindings = []
    for obj in sorted(bpy.data.objects, key=lambda o: o.name):
        ad = obj.animation_data
        if ad is not None and ad.action is not None:
            slot = ad.action_slot
            bindings.append(
                {
                    "target_id_type": "OBJECT",
                    "target_name": obj.name,
                    "action_name": ad.action.name,
                    "slot_identifier": slot.identifier if slot is not None else None,
                    "slot_name_display": slot.name_display if slot is not None else None,
                    "clip_id": str(ad.action.get("jenevelle_clip_id", "")),
                }
            )
    for cam in sorted(bpy.data.cameras, key=lambda c: c.name):
        ad = cam.animation_data
        if ad is not None and ad.action is not None:
            slot = ad.action_slot
            bindings.append(
                {
                    "target_id_type": "CAMERA",
                    "target_name": cam.name,
                    "action_name": ad.action.name,
                    "slot_identifier": slot.identifier if slot is not None else None,
                    "slot_name_display": slot.name_display if slot is not None else None,
                    "clip_id": str(ad.action.get("jenevelle_clip_id", "")),
                }
            )
    return sorted(bindings, key=lambda b: (b["target_id_type"], b["target_name"]))


def run_bake(spec: dict, ctx: dict, fault_mode: str = "") -> dict:
    """Evaluate rational key sample frames and assemble canonical pose/camera/action dump."""
    if fault_mode == "ui_context_failure":
        # Real headless UI-only operator failure (SWB4-202 negative control)
        bpy.ops.view3d.view_selected()

    scene = bpy.context.scene
    shot = spec["shots"][0]
    frame_start = int(shot["frame_start"])
    frame_end = int(shot["frame_end"])
    sample_frames = sorted(
        {
            frame_start,
            frame_start + (frame_end - frame_start) // 4,
            frame_start + (frame_end - frame_start) // 2,
            frame_start + (3 * (frame_end - frame_start)) // 4,
            frame_end,
        }
    )

    samples = []
    depsgraph = bpy.context.evaluated_depsgraph_get()
    for frame in sample_frames:
        scene.frame_set(frame)
        depsgraph.update()

        armatures = {}
        for arm_name in ("RigPrimary", "RigSecondary"):
            arm_obj = bpy.data.objects[arm_name]
            eval_arm = arm_obj.evaluated_get(depsgraph)
            bones = {}
            for pb in sorted(eval_arm.pose.bones, key=lambda b: b.name):
                world_head = eval_arm.matrix_world @ pb.head
                world_tail = eval_arm.matrix_world @ pb.tail
                bones[pb.name] = {
                    "world_head": _vec3(world_head),
                    "world_tail": _vec3(world_tail),
                    "pose_location": _vec3(pb.location),
                    "pose_rotation_euler": _vec3(pb.rotation_euler),
                }
            armatures[arm_name] = {
                "world_location": _vec3(eval_arm.matrix_world.translation),
                "bones": bones,
            }

        cam_obj = bpy.data.objects[spec["camera"]["name"]].evaluated_get(depsgraph)
        shared_obj = bpy.data.objects["SharedTarget"].evaluated_get(depsgraph)
        shared_cam = bpy.data.cameras["SharedTarget"].evaluated_get(depsgraph)

        samples.append(
            {
                "frame": frame,
                "rational_time": {
                    "num": frame - frame_start,
                    "den": int(spec["rate"]["num"]),
                    "rate_num": int(spec["rate"]["num"]),
                    "rate_den": int(spec["rate"]["den"]),
                },
                "armatures": armatures,
                "main_camera": {
                    "name": cam_obj.name,
                    "lens_mm": _r6(cam_obj.data.lens),
                    "matrix_world": _mat4(cam_obj.matrix_world),
                },
                "shared_target_object_location": _vec3(shared_obj.matrix_world.translation),
                "shared_target_camera_lens_mm": _r6(shared_cam.lens),
            }
        )

    meshes = {}
    for m_name in ("RigPrimaryMesh", "RigSecondaryMesh"):
        obj = bpy.data.objects[m_name]
        meshes[m_name] = {
            "vertex_count": len(obj.data.vertices),
            "polygon_count": len(obj.data.polygons),
            "vertices": [_vec3(v.co) for v in obj.data.vertices],
            "vertex_groups": [vg.name for vg in obj.vertex_groups],
        }

    ctx["canonical_scene"] = {
        "schema_version": "jenevelle.canonical_scene.v4",
        "blender_version": bpy.app.version_string,
        "scene_revision": str(spec["scene_revision"]),
        "clip_id": str(spec["clip_id"]),
        "rate": {"num": int(spec["rate"]["num"]), "den": int(spec["rate"]["den"])},
        "seed": int(spec["seed"]),
        "seed_params": ctx["seed_params"],
        "units": {
            "system": scene.unit_settings.system,
            "scale_length": _r6(scene.unit_settings.scale_length),
            "length_unit": scene.unit_settings.length_unit,
        },
        "meshes": meshes,
        "actions": extract_canonical_slotted_actions(),
        "bindings": extract_target_bindings(),
        "samples": samples,
    }

    return {
        "stage": "bake",
        "status": "ok",
        "sample_frames": sample_frames,
        "binding_count": len(ctx["canonical_scene"]["bindings"]),
    }
