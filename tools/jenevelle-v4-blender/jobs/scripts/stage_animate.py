"""Pinned Blender 5.x headless stage: author slotted Actions via action -> layer -> strip -> channelbag."""

from __future__ import annotations

import math
import random
import bpy


def _insert_fcurve_points(
    channelbag,
    data_path: str,
    array_index: int,
    keyframes: list[tuple[float, float]],
) -> None:
    fc = channelbag.fcurves.new(data_path=data_path, index=array_index)
    for frame, value in keyframes:
        kp = fc.keyframe_points.insert(float(frame), float(value))
        kp.interpolation = "LINEAR"
    fc.update()


def _resolve_target_datablock(target_id_type: str, target_name: str):
    if target_id_type == "OBJECT":
        if target_name not in bpy.data.objects:
            raise KeyError(f"Declared OBJECT target not found: {target_name}")
        return bpy.data.objects[target_name]
    if target_id_type == "CAMERA":
        if target_name not in bpy.data.cameras:
            raise KeyError(f"Declared CAMERA target not found: {target_name}")
        return bpy.data.cameras[target_name]
    if target_id_type == "ARMATURE":
        if target_name not in bpy.data.armatures:
            raise KeyError(f"Declared ARMATURE target not found: {target_name}")
        return bpy.data.armatures[target_name]
    raise ValueError(f"Unsupported target_id_type: {target_id_type}")


def run_animate(spec: dict, ctx: dict) -> dict:
    """Create Blender 5.x slotted Action(s) and bind each channelbag strictly to its declared slot."""
    scene = bpy.context.scene
    rate = spec["rate"]
    scene.render.fps = int(rate["num"])
    scene.render.fps_base = float(rate["den"])

    shot = spec["shots"][0]
    frame_start = int(shot["frame_start"])
    frame_end = int(shot["frame_end"])
    scene.frame_start = frame_start
    scene.frame_end = frame_end

    seed = int(spec["seed"])
    rng = random.Random(seed)
    # Deterministic seed-derived micro-amplitude and phase offset (rounded to 6 decimals)
    seed_amp = round(0.05 + rng.uniform(0.01, 0.09), 6)
    seed_phase = round(rng.uniform(0.0, math.pi * 0.5), 6)
    ctx["seed_params"] = {"seed": seed, "seed_amp": seed_amp, "seed_phase": seed_phase}

    clip_spec = spec["clips"][0]
    clip_id = str(clip_spec["clip_id"])
    action_name = str(clip_spec["action_name"])
    layer_name = str(clip_spec.get("layer_name", "BaseLayer"))

    action = bpy.data.actions.new(name=action_name)
    action["jenevelle_clip_id"] = clip_id
    action["jenevelle_scene_revision"] = str(spec["scene_revision"])
    action["jenevelle_seed"] = seed

    layer = action.layers.new(name=layer_name)
    strip = layer.strips.new(type="KEYFRAME")

    bound_slots = []
    for slot_decl in clip_spec["slots"]:
        id_type = str(slot_decl["target_id_type"])
        display_name = str(slot_decl["slot_name_display"])
        expected_identifier = str(slot_decl["slot_identifier"])
        target_name = str(slot_decl["target_name"])

        slot = action.slots.new(id_type=id_type, name=display_name)
        if slot.identifier != expected_identifier:
            raise RuntimeError(
                f"Blender assigned slot identifier {slot.identifier!r}, expected {expected_identifier!r}"
            )

        bag = strip.channelbag(slot, ensure=True)
        for ch in slot_decl["channels"]:
            data_path = str(ch["data_path"])
            idx = int(ch["array_index"])
            seed_scale = float(ch.get("seed_scale", 0.0))
            pts = []
            for kf in ch["keyframes"]:
                f = float(kf[0])
                base_val = float(kf[1])
                if seed_scale != 0.0:
                    t = (f - frame_start) / max(1.0, float(frame_end - frame_start))
                    delta = seed_scale * seed_amp * math.sin(2.0 * math.pi * t + seed_phase)
                    val = round(base_val + delta, 6)
                else:
                    val = round(base_val, 6)
                pts.append((f, val))
            _insert_fcurve_points(bag, data_path, idx, pts)

        target = _resolve_target_datablock(id_type, target_name)
        target.animation_data_create()
        target.animation_data.action = action
        target.animation_data.action_slot = slot

        bound_slots.append(
            {
                "slot_identifier": slot.identifier,
                "slot_name_display": slot.name_display,
                "target_id_type": slot.target_id_type,
                "target_name": target_name,
                "clip_id": clip_id,
                "fcurve_count": len(bag.fcurves),
            }
        )

    ctx["action"] = action
    return {
        "stage": "animate",
        "status": "ok",
        "action_name": action.name,
        "clip_id": clip_id,
        "layer_name": layer.name,
        "slot_count": len(action.slots),
        "seed_params": ctx["seed_params"],
        "bound_slots": bound_slots,
    }
