# Jenevelle v4 Blender scripts

This folder holds scripts that run inside Blender's own interpreter.

Blender executes only Python, and its scene API is `bpy`. The `.py` files
here are in-Blender scripts: Blender runs them directly, and they cannot
be ported to MoonBit. For that reason the Warden check `WD-PY-001` (the
zero-Python rule) gives these scripts a narrow exemption. The exemption
is defined in one place, on `blender_python_exempt_files` in
`libs/warden/checks.mbt`.

The exemption is narrow:

- It covers exactly the ten file paths in that list, and nothing else.
  There is no folder or prefix rule, no transitive treatment through
  imports, and no check of file content.
- A new `.py` file in this folder still fails `WD-PY-001`, with or
  without `import bpy`. Adding a new Blender script needs an edit to
  the list in `blender_python_exempt_files`.
- A `.py` file anywhere else in the repository still fails `WD-PY-001`.

The ten approved files are:

- `export/blender_export_fixture.py`
- `export/capture_blender_reference.py`
- `jobs/scripts/author_pipeline.py`
- `jobs/scripts/inspect_blend.py`
- `jobs/scripts/stage_animate.py`
- `jobs/scripts/stage_bake.py`
- `jobs/scripts/stage_build.py`
- `jobs/scripts/stage_export.py`
- `jobs/scripts/stage_rig.py`
- `jobs/scripts/verify_slotted_reopen.py`

Owner ruling, 2026-12-11: the ten Blender scripts in this folder stay.
