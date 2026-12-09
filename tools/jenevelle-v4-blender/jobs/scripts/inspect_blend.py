"""Pinned Blender 5.x read-only inspection entry point (SWB4-205).

Strictly read-only: never invokes save, export, render-to-disk, or workspace mutation.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import bpy

sys.dont_write_bytecode = True

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

import stage_bake


def _parse_args() -> argparse.Namespace:
    argv = sys.argv
    user_argv = argv[argv.index("--") + 1 :] if "--" in argv else []
    parser = argparse.ArgumentParser(description="Jenevelle v4 read-only Blender inspection")
    parser.add_argument("--mode", required=True, choices=["api", "blend"])
    parser.add_argument("--blend", default="", help="Path to existing .blend file for read-only inspection")
    return parser.parse_args(user_argv)


def _inspect_api() -> dict:
    probe_action = bpy.data.actions.new("__JenevelleApiProbe__")
    has_slots = hasattr(probe_action, "slots")
    has_layers = hasattr(probe_action, "layers")
    has_channelbag = False
    if has_slots and has_layers:
        slot = probe_action.slots.new(id_type="OBJECT", name="Probe")
        layer = probe_action.layers.new(name="ProbeLayer")
        strip = layer.strips.new(type="KEYFRAME")
        has_channelbag = hasattr(strip, "channelbag") and callable(strip.channelbag)
        strip.channelbag(slot, ensure=True)
    bpy.data.actions.remove(probe_action)

    return {
        "schema_version": "jenevelle.inspect_api.v4",
        "read_only": True,
        "blender_version": list(bpy.app.version),
        "blender_version_string": bpy.app.version_string,
        "build_hash": bpy.app.build_hash.decode("utf-8", errors="replace"),
        "build_branch": bpy.app.build_branch.decode("utf-8", errors="replace"),
        "slotted_action_api": {
            "action_slots": has_slots,
            "action_layers": has_layers,
            "strip_channelbag": has_channelbag,
        },
        "gltf_exporter_available": hasattr(bpy.ops.export_scene, "gltf"),
    }


def _inspect_blend(blend_path: str) -> dict:
    if not blend_path or not os.path.isfile(blend_path):
        raise FileNotFoundError(f"Blend file not found for read-only inspection: {blend_path}")
    bpy.ops.wm.open_mainfile(filepath=blend_path, load_ui=False)
    scene = bpy.context.scene
    return {
        "schema_version": "jenevelle.inspect_blend.v4",
        "read_only": True,
        "blender_version_string": bpy.app.version_string,
        "scene_name": scene.name,
        "units": {
            "system": scene.unit_settings.system,
            "scale_length": round(float(scene.unit_settings.scale_length), 6),
            "length_unit": scene.unit_settings.length_unit,
        },
        "fps": int(scene.render.fps),
        "fps_base": round(float(scene.render.fps_base), 6),
        "objects": sorted(
            [{"name": o.name, "type": o.type} for o in bpy.data.objects],
            key=lambda item: item["name"],
        ),
        "actions": stage_bake.extract_canonical_slotted_actions(),
        "bindings": stage_bake.extract_target_bindings(),
    }


def main() -> int:
    args = _parse_args()
    if args.mode == "api":
        payload = _inspect_api()
    else:
        payload = _inspect_blend(args.blend)
    print("JENEVELLE_INSPECT_JSON:" + json.dumps(payload, sort_keys=True, separators=(",", ":")))
    return 0


if __name__ == "__main__":
    sys.exit(main())
