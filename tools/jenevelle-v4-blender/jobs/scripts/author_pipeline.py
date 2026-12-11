"""Pinned Blender 5.x headless authoring entry point: build -> rig -> animate -> bake -> export."""

from __future__ import annotations

import argparse
import json
import os
import sys
import traceback

sys.dont_write_bytecode = True

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

import stage_build
import stage_rig
import stage_animate
import stage_bake
import stage_export


def _parse_args() -> argparse.Namespace:
    argv = sys.argv
    if "--" in argv:
        user_argv = argv[argv.index("--") + 1 :]
    else:
        user_argv = []
    parser = argparse.ArgumentParser(description="Jenevelle v4 headless Blender authoring pipeline")
    parser.add_argument("--spec", required=True, help="Path to validated scene_spec JSON")
    parser.add_argument("--assets-root", required=True, help="Root directory for referenced assets")
    parser.add_argument("--output-dir", required=True, help="Isolated staging output directory")
    parser.add_argument(
        "--fault-mode",
        default="",
        choices=["", "ui_context_failure", "export_failure"],
        help="Optional deterministic fault injection mode for acceptance negative controls",
    )
    return parser.parse_args(user_argv)


def main() -> int:
    args = _parse_args()
    os.makedirs(args.output_dir, exist_ok=True)
    trace_path = os.path.join(args.output_dir, "stage_trace.json")

    with open(args.spec, "r", encoding="utf-8") as fh:
        spec = json.load(fh)

    asset_paths = {}
    for asset in spec.get("assets", []):
        asset_paths[asset["asset_id"]] = os.path.join(args.assets_root, asset["rel_path"])

    trace = {
        "schema_version": "jenevelle.stage_trace.v4",
        "scene_revision": spec.get("scene_revision"),
        "clip_id": spec.get("clip_id"),
        "seed": spec.get("seed"),
        "fault_mode": args.fault_mode,
        "completed_stages": [],
        "failed_stage": None,
        "error_type": None,
        "error_message": None,
        "stages": {},
    }

    ctx: dict = {}
    current_stage = "init"
    try:
        current_stage = "build"
        trace["stages"]["build"] = stage_build.run_build(spec, asset_paths, ctx)
        trace["completed_stages"].append("build")

        current_stage = "rig"
        trace["stages"]["rig"] = stage_rig.run_rig(spec, ctx)
        trace["completed_stages"].append("rig")

        current_stage = "animate"
        trace["stages"]["animate"] = stage_animate.run_animate(spec, ctx)
        trace["completed_stages"].append("animate")

        current_stage = "bake"
        trace["stages"]["bake"] = stage_bake.run_bake(spec, ctx, fault_mode=args.fault_mode)
        trace["completed_stages"].append("bake")

        current_stage = "export"
        trace["stages"]["export"] = stage_export.run_export(
            spec, ctx, args.output_dir, fault_mode=args.fault_mode
        )
        trace["completed_stages"].append("export")
    except Exception as exc:  # noqa: BLE001
        trace["failed_stage"] = current_stage
        trace["error_type"] = type(exc).__name__
        trace["error_message"] = str(exc).strip()
        trace["traceback_tail"] = traceback.format_exc().splitlines()[-6:]
        with open(trace_path, "w", encoding="utf-8") as fh:
            json.dump(trace, fh, sort_keys=True, indent=2)
            fh.write("\n")
        print(
            f"JENEVELLE_STAGE_FAILURE stage={current_stage} type={type(exc).__name__} msg={exc}",
            file=sys.stderr,
        )
        return 1

    with open(trace_path, "w", encoding="utf-8") as fh:
        json.dump(trace, fh, sort_keys=True, indent=2)
        fh.write("\n")
    print("JENEVELLE_PIPELINE_OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
