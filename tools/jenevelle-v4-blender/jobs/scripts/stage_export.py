"""Pinned Blender 5.x headless stage: save .blend, export .glb, write canonical JSON dump."""

from __future__ import annotations

import json
import os
import bpy


def run_export(spec: dict, ctx: dict, output_dir: str, fault_mode: str = "") -> dict:
    """Save .blend, export deterministic core glTF 2.0 .glb, and write canonical_scene.json."""
    os.makedirs(output_dir, exist_ok=True)
    blend_path = os.path.join(output_dir, "asymmetric_rig.blend")
    glb_path = os.path.join(output_dir, "asymmetric_rig.glb")
    canonical_path = os.path.join(output_dir, "asymmetric_rig_meta.json")

    bpy.ops.wm.save_as_mainfile(filepath=blend_path, compress=False)

    if fault_mode == "export_failure":
        raise RuntimeError(
            "Induced exporter failure after staging .blend (SWB4-206 fault injection)"
        )

    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format="GLB",
        export_yup=True,
        export_cameras=True,
        export_skins=True,
        export_animations=True,
        export_animation_mode="ACTIONS",
        export_bake_animation=True,
        export_anim_slide_to_zero=True,
        export_draco_mesh_compression_enable=False,
    )

    canonical_json = json.dumps(
        ctx["canonical_scene"],
        sort_keys=True,
        separators=(",", ":"),
        ensure_ascii=True,
    )
    with open(canonical_path, "w", encoding="utf-8") as fh:
        fh.write(canonical_json + "\n")

    return {
        "stage": "export",
        "status": "ok",
        "blend_size": os.path.getsize(blend_path),
        "glb_size": os.path.getsize(glb_path),
        "canonical_meta_size": os.path.getsize(canonical_path),
    }
