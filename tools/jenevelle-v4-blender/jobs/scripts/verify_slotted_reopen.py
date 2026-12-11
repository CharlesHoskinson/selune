"""Pinned Blender 5.x slotted Action reopen verifier & negative-control mutant harness (SWB4-203).

Strictly traverses action -> layer -> strip -> channelbag(slot). Never reads legacy action.fcurves.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import bpy

sys.dont_write_bytecode = True


def _parse_args() -> argparse.Namespace:
    argv = sys.argv
    user_argv = argv[argv.index("--") + 1 :] if "--" in argv else []
    parser = argparse.ArgumentParser(description="Verify reopened Blender 5.x slotted action bindings")
    parser.add_argument("--blend", required=True, help="Authored .blend file to reopen")
    parser.add_argument("--spec", required=True, help="Scene spec JSON with declared slot bindings")
    parser.add_argument(
        "--mode",
        default="verify",
        choices=[
            "verify",
            "mutant_flatten_display_name",
            "mutant_unbind_slot",
            "mutant_missing_slot",
            "mutant_mismatch_clip",
        ],
    )
    return parser.parse_args(user_argv)


def _resolve_target(target_id_type: str, target_name: str):
    if target_id_type == "OBJECT":
        return bpy.data.objects.get(target_name)
    if target_id_type == "CAMERA":
        return bpy.data.cameras.get(target_name)
    if target_id_type == "ARMATURE":
        return bpy.data.armatures.get(target_name)
    return None


def _collect_channelbag_keys(action: bpy.types.Action, slot) -> list[tuple[str, int, int]]:
    """Read keyframes strictly through action -> layers -> strips -> channelbag(slot)."""
    if not hasattr(action, "layers"):
        raise RuntimeError("Action does not expose Blender 5.x layered/slotted API")
    keys = []
    for layer in action.layers:
        for strip in layer.strips:
            bag = strip.channelbag(slot)
            if bag is None:
                continue
            for fc in sorted(bag.fcurves, key=lambda c: (c.data_path, c.array_index)):
                keys.append((fc.data_path, int(fc.array_index), len(fc.keyframe_points)))
    return keys


def _verify_authoritative(spec: dict, expected_clip_override: str | None = None, extra_missing_slot: bool = False) -> dict:
    clip_spec = spec["clips"][0]
    expected_clip_id = expected_clip_override if expected_clip_override is not None else str(clip_spec["clip_id"])
    action_name = str(clip_spec["action_name"])

    errors = []
    action = bpy.data.actions.get(action_name)
    if action is None:
        return {"ok": False, "errors": [{"code": "missing_action", "action_name": action_name}]}

    authored_clip_id = str(action.get("jenevelle_clip_id", ""))
    if authored_clip_id != expected_clip_id:
        errors.append(
            {
                "code": "clip_id_mismatch",
                "expected_clip_id": expected_clip_id,
                "authored_clip_id": authored_clip_id,
            }
        )

    slots_by_id = {s.identifier: s for s in action.slots}
    declared_slots = list(clip_spec["slots"])
    if extra_missing_slot:
        declared_slots.append(
            {
                "slot_identifier": "OBGhostRigMissing",
                "slot_name_display": "GhostRigMissing",
                "target_id_type": "OBJECT",
                "target_name": "RigPrimary",
                "channels": [{"data_path": "location", "array_index": 0, "keyframes": [[1, 0]]}],
            }
        )

    verified_bindings = []
    rig_channel_sets: dict[str, set[tuple[str, int]]] = {}

    for slot_decl in declared_slots:
        slot_id = str(slot_decl["slot_identifier"])
        id_type = str(slot_decl["target_id_type"])
        target_name = str(slot_decl["target_name"])

        slot = slots_by_id.get(slot_id)
        if slot is None:
            errors.append({"code": "missing_action_slot", "slot_identifier": slot_id})
            continue

        if slot.target_id_type != id_type:
            errors.append(
                {
                    "code": "slot_id_type_mismatch",
                    "slot_identifier": slot_id,
                    "expected": id_type,
                    "actual": slot.target_id_type,
                }
            )

        target = _resolve_target(id_type, target_name)
        if target is None or target.animation_data is None:
            errors.append(
                {
                    "code": "missing_target_animation_data",
                    "target_id_type": id_type,
                    "target_name": target_name,
                }
            )
            continue

        ad = target.animation_data
        if ad.action is None or ad.action.name != action_name:
            errors.append(
                {
                    "code": "unbound_action",
                    "target_name": target_name,
                    "expected_action": action_name,
                    "actual_action": ad.action.name if ad.action else None,
                }
            )
            continue

        if ad.action_slot is None:
            errors.append(
                {
                    "code": "unbound_action_slot",
                    "target_id_type": id_type,
                    "target_name": target_name,
                    "expected_slot_identifier": slot_id,
                }
            )
            continue

        if ad.action_slot.identifier != slot_id:
            errors.append(
                {
                    "code": "slot_binding_mismatch",
                    "target_name": target_name,
                    "expected_slot_identifier": slot_id,
                    "actual_slot_identifier": ad.action_slot.identifier,
                }
            )
            continue

        bag_keys = _collect_channelbag_keys(action, slot)
        expected_channels = sorted(
            (str(ch["data_path"]), int(ch["array_index"]), len(ch["keyframes"]))
            for ch in slot_decl["channels"]
        )
        if bag_keys != expected_channels:
            errors.append(
                {
                    "code": "channelbag_mismatch",
                    "slot_identifier": slot_id,
                    "expected": expected_channels,
                    "actual": bag_keys,
                }
            )
            continue

        if target_name in ("RigPrimary", "RigSecondary"):
            rig_channel_sets[target_name] = {(dp, idx) for (dp, idx, _cnt) in bag_keys}

        verified_bindings.append(
            {
                "identity": [slot.identifier, authored_clip_id],
                "slot_identifier": slot.identifier,
                "slot_name_display": slot.name_display,
                "target_id_type": slot.target_id_type,
                "target_name": target_name,
                "channel_count": len(bag_keys),
            }
        )

    # Confirm the two rig objects have strictly disjoint animated channels
    if "RigPrimary" in rig_channel_sets and "RigSecondary" in rig_channel_sets:
        overlap = sorted(rig_channel_sets["RigPrimary"].intersection(rig_channel_sets["RigSecondary"]))
        if overlap:
            errors.append({"code": "rig_channels_not_disjoint", "overlap": overlap})

    return {
        "ok": len(errors) == 0,
        "action_name": action_name,
        "clip_id": authored_clip_id,
        "verified_bindings": verified_bindings,
        "errors": errors,
    }


def _run_mutant_flatten_display_name(spec: dict) -> dict:
    """Negative-control mutant: flatten slot IDs by name_display and detect collision on compare."""
    clip_spec = spec["clips"][0]
    action = bpy.data.actions[str(clip_spec["action_name"])]

    flattened_map: dict[str, dict] = {}
    collisions = []
    for slot in sorted(action.slots, key=lambda s: s.identifier):
        flat_key = slot.name_display
        entry = {
            "slot_identifier": slot.identifier,
            "target_id_type": slot.target_id_type,
            "name_display": slot.name_display,
        }
        if flat_key in flattened_map:
            collisions.append(
                {
                    "code": "slot_display_name_collision",
                    "flattened_name": flat_key,
                    "first_slot": flattened_map[flat_key],
                    "colliding_slot": entry,
                }
            )
        else:
            flattened_map[flat_key] = entry

    # Compare flattened adapter output against declared slot-to-target table
    declared_count = len(clip_spec["slots"])
    surviving_count = len(flattened_map)
    return {
        "ok": len(collisions) == 0 and surviving_count == declared_count,
        "mutant": "flatten_slot_by_display_name",
        "declared_slot_count": declared_count,
        "flattened_unique_count": surviving_count,
        "collisions": collisions,
        "errors": collisions,
    }


def main() -> int:
    args = _parse_args()
    if not os.path.isfile(args.blend):
        print(f"Blend file missing: {args.blend}", file=sys.stderr)
        return 2

    with open(args.spec, "r", encoding="utf-8") as fh:
        spec = json.load(fh)

    bpy.ops.wm.open_mainfile(filepath=args.blend, load_ui=False)

    if args.mode == "verify":
        result = _verify_authoritative(spec)
    elif args.mode == "mutant_flatten_display_name":
        result = _run_mutant_flatten_display_name(spec)
    elif args.mode == "mutant_unbind_slot":
        rig_sec = bpy.data.objects["RigSecondary"]
        rig_sec.animation_data.action_slot = None
        result = _verify_authoritative(spec)
    elif args.mode == "mutant_missing_slot":
        result = _verify_authoritative(spec, extra_missing_slot=True)
    elif args.mode == "mutant_mismatch_clip":
        result = _verify_authoritative(spec, expected_clip_override="mismatched_clip_99")
    else:
        return 2

    print("JENEVELLE_SLOTTED_RESULT:" + json.dumps(result, sort_keys=True, separators=(",", ":")))
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    sys.exit(main())
