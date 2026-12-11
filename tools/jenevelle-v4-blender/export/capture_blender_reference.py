#!/usr/bin/env python3
"""
Real headless Blender 5.3.0 pose & shading-independent silhouette reference capture
for synchronized round-trip verification (`SWB4-244`, `R1-H06`).

Loads the exact pinned GLB (`asymmetric_rig.glb`, sha256 `a3878669...`) in Blender 5.3.0,
evaluates exact skinned joint world positions/orientations in glTF (+X right, +Y up, -Z fwd)
meters, AND rasterizes the evaluated deformed mesh triangles into a deterministic binary
silhouette mask (completely independent of lighting/shading!) at rational frames
`0/24`, `6/24`, `12/24`, `18/24`.

Supports three deterministic projection modes:
- `--projection runtime-cam` (exact shared perspective MVP matching Brave WebGL2 viewport:
   eye=[1.9, 1.45, 3.15], target=[-0.12, 0.72, -0.05], yfov=38 deg, near=0.1, far=50.0, 960x540)
- `--projection ortho` (front orthographic bounds `[-1.5, 1.5] x [-0.25, 2.0]`)
- `--projection camera` (exact GLB `MainShotCam` perspective camera)
"""

import argparse
import base64
import hashlib
import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while True:
            chunk = f.read(65536)
            if not chunk:
                break
            h.update(chunk)
    return h.hexdigest()


def sha256_bytes(data):
    return hashlib.sha256(data).hexdigest()


def b2g_point(v):
    """Blender (+X right, +Y fwd, +Z up) -> glTF (+X right, +Y up, -Z fwd)."""
    return (float(v.x), float(v.z), float(-v.y))


def b2g_quat(q_blender):
    """Conjugate Blender rotation into glTF Y-up frame: M_g = M_b2g * M_b * M_b2g^T."""
    m_b2g = Matrix(((1.0, 0.0, 0.0), (0.0, 0.0, 1.0), (0.0, -1.0, 0.0)))
    m_g = m_b2g @ q_blender.to_matrix() @ m_b2g.transposed()
    q = m_g.to_quaternion()
    w, x, y, z = float(q.w), float(q.x), float(q.y), float(q.z)
    if w < 0.0:
        w, x, y, z = -w, -x, -y, -z
    return (x, y, z, w)


def project_ortho(pt_gltf, width, height, xmin, xmax, ymin, ymax):
    x, y, _z = pt_gltf
    u = (x - xmin) / (xmax - xmin)
    v = 1.0 - (y - ymin) / (ymax - ymin)
    return (u * width, v * height)


def build_runtime_camera_mvp(width, height):
    """Exact OpenGL/WebGL2 perspective MVP matching runtime camera contract in glTF Y-up meters."""
    eye = (1.9, 1.45, 3.15)
    tgt = (-0.12, 0.72, -0.05)
    fx, fy, fz = tgt[0] - eye[0], tgt[1] - eye[1], tgt[2] - eye[2]
    fl = math.sqrt(fx * fx + fy * fy + fz * fz)
    f = (fx / fl, fy / fl, fz / fl)
    rx, ry, rz = -f[2], 0.0, f[0]
    rl = math.sqrt(rx * rx + ry * ry + rz * rz)
    r = (rx / rl, ry / rl, rz / rl)
    u = (
        r[1] * f[2] - r[2] * f[1],
        r[2] * f[0] - r[0] * f[2],
        r[0] * f[1] - r[1] * f[0],
    )
    # Column-major view matrix V
    v = [
        r[0], u[0], -f[0], 0.0,
        r[1], u[1], -f[1], 0.0,
        r[2], u[2], -f[2], 0.0,
        -(r[0] * eye[0] + r[1] * eye[1] + r[2] * eye[2]),
        -(u[0] * eye[0] + u[1] * eye[1] + u[2] * eye[2]),
        (f[0] * eye[0] + f[1] * eye[1] + f[2] * eye[2]),
        1.0,
    ]
    aspect = float(width) / float(height)
    fov_rad = math.radians(38.0)
    s = 1.0 / math.tan(fov_rad * 0.5)
    near, far = 0.1, 50.0
    nf = 1.0 / (near - far)
    p = [
        s / aspect, 0.0, 0.0, 0.0,
        0.0, s, 0.0, 0.0,
        0.0, 0.0, (far + near) * nf, -1.0,
        0.0, 0.0, 2.0 * far * near * nf, 0.0,
    ]
    mvp = [0.0] * 16
    for col in range(4):
        for row in range(4):
            mvp[col * 4 + row] = (
                p[0 * 4 + row] * v[col * 4 + 0]
                + p[1 * 4 + row] * v[col * 4 + 1]
                + p[2 * 4 + row] * v[col * 4 + 2]
                + p[3 * 4 + row] * v[col * 4 + 3]
            )
    return mvp


def project_gltf_with_col_major_mvp(pt_gltf, mvp, width, height):
    x, y, z = pt_gltf
    cx = mvp[0] * x + mvp[4] * y + mvp[8] * z + mvp[12]
    cy = mvp[1] * x + mvp[5] * y + mvp[9] * z + mvp[13]
    cz = mvp[2] * x + mvp[6] * y + mvp[10] * z + mvp[14]
    cw = mvp[3] * x + mvp[7] * y + mvp[11] * z + mvp[15]
    if abs(cw) < 1e-9:
        return None
    ndc_x = cx / cw
    ndc_y = cy / cw
    ndc_z = cz / cw
    if ndc_z < -1.0 or ndc_z > 1.0:
        return None
    # WebGL2 viewport transform (y=0 top-down row-major to match readPixels flip)
    px = (ndc_x * 0.5 + 0.5) * width
    py = (1.0 - (ndc_y * 0.5 + 0.5)) * height
    return (px, py)


def build_blender_camera_mvp(cam_obj, width, height):
    view_inv = cam_obj.matrix_world.inverted()
    depsgraph = bpy.context.evaluated_depsgraph_get()
    proj = cam_obj.calc_matrix_camera(depsgraph, x=width, y=height, scale_x=1.0, scale_y=1.0)
    return proj @ view_inv


def project_camera_blender_pt(pt_blender, mvp, width, height):
    v4 = mvp @ Vector((pt_blender.x, pt_blender.y, pt_blender.z, 1.0))
    if abs(v4.w) < 1e-9:
        return None
    ndc_x = v4.x / v4.w
    ndc_y = v4.y / v4.w
    ndc_z = v4.z / v4.w
    if ndc_z < -1.0 or ndc_z > 1.0:
        return None
    px = (ndc_x * 0.5 + 0.5) * width
    py = (1.0 - (ndc_y * 0.5 + 0.5)) * height
    return (px, py)


def rasterize_triangles_binary_mask(tris_2d, width, height):
    """Fast scanline triangle rasterizer -> bytearray(width*height) binary mask (0/1)."""
    mask = bytearray(width * height)
    for (x0, y0), (x1, y1), (x2, y2) in tris_2d:
        area = (x1 - x0) * (y2 - y0) - (y1 - y0) * (x2 - x0)
        if abs(area) < 1e-9:
            continue
        # Sort vertices by y ascending
        pts = sorted([(x0, y0), (x1, y1), (x2, y2)], key=lambda p: p[1])
        (ax, ay), (bx, by), (cx, cy) = pts
        y_start = max(0, int(math.floor(ay)))
        y_end = min(height - 1, int(math.ceil(cy)))
        if y_start > y_end:
            continue
        dy_ac = cy - ay
        if abs(dy_ac) < 1e-9:
            continue
        dy_ab = by - ay
        dy_bc = cy - by
        for py in range(y_start, y_end + 1):
            sy = py + 0.5
            if sy < ay or sy > cy:
                continue
            x_ac = ax + (cx - ax) * ((sy - ay) / dy_ac)
            if sy < by:
                if abs(dy_ab) < 1e-9:
                    continue
                x_other = ax + (bx - ax) * ((sy - ay) / dy_ab)
            else:
                if abs(dy_bc) < 1e-9:
                    x_other = bx
                else:
                    x_other = bx + (cx - bx) * ((sy - by) / dy_bc)
            xl, xr = (x_ac, x_other) if x_ac <= x_other else (x_other, x_ac)
            px0 = max(0, int(math.ceil(xl - 0.5)))
            px1 = min(width - 1, int(math.floor(xr - 0.5)))
            if px0 <= px1:
                row_off = py * width
                mask[row_off + px0 : row_off + px1 + 1] = b"\x01" * (px1 - px0 + 1)
    return bytes(mask)


def pack_1bit_msb(mask):
    """Packs 0/1 byte mask into 1bit-row-major-msb format matching capture-roundtrip.mjs."""
    n = len(mask)
    out = bytearray((n + 7) >> 3)
    for i, val in enumerate(mask):
        if val:
            out[i >> 3] |= 1 << (7 - (i & 7))
    return bytes(out)


def compute_mask_metrics(mask, width, height):
    area_px = 0
    min_x = width
    min_y = height
    max_x = -1
    max_y = -1
    for py in range(height):
        row_off = py * width
        row = mask[row_off : row_off + width]
        if any(row):
            for px, v in enumerate(row):
                if v:
                    area_px += 1
                    if px < min_x:
                        min_x = px
                    if px > max_x:
                        max_x = px
            if py < min_y:
                min_y = py
            if py > max_y:
                max_y = py
    if area_px == 0:
        min_x = min_y = max_x = max_y = 0
    packed = pack_1bit_msb(mask)
    return {
        "area_px": float(area_px),
        "coverage": round(float(area_px) / float(width * height), 6),
        "bbox_min_x": float(min_x),
        "bbox_min_y": float(min_y),
        "bbox_max_x": float(max_x),
        "bbox_max_y": float(max_y),
        "iou_against_reference": 1.0,
        "edge_chamfer_px": 0.0,
        "mask_digest": sha256_bytes(packed),
        "mask_width": width,
        "mask_height": height,
        "mask_format": "1bit-row-major-msb",
        "mask_b64": base64.b64encode(packed).decode("ascii"),
    }


def main():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    else:
        argv = []

    p = argparse.ArgumentParser(description="Blender 5.3.0 reference pose + silhouette capture")
    p.add_argument("--glb-in", required=True)
    p.add_argument("--out", required=True)
    p.add_argument("--scene-revision", type=int, default=1)
    p.add_argument("--clip-id", default="walk_cycle_01")
    p.add_argument("--frames", default="0,6,12,18")
    p.add_argument("--rate-den", type=int, default=24)
    p.add_argument("--projection", choices=["runtime-cam", "ortho", "camera"], default="runtime-cam")
    p.add_argument("--camera-name", default="MainShotCam")
    p.add_argument("--width", type=int, default=960)
    p.add_argument("--height", type=int, default=540)
    p.add_argument("--ortho-bounds", default="-1.5,1.5,-0.25,2.0")
    args = p.parse_args(argv)

    glb_sha = sha256_file(args.glb_in)
    frames = [int(x.strip()) for x in args.frames.split(",") if x.strip() != ""]
    xmin, xmax, ymin, ymax = [float(x.strip()) for x in args.ortho_bounds.split(",")]

    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    scene.render.fps = args.rate_den
    scene.render.fps_base = 1.0

    res = bpy.ops.import_scene.gltf(filepath=args.glb_in)
    if "FINISHED" not in res:
        raise RuntimeError(f"Blender glTF import failed: {res}")

    armatures = [o for o in scene.objects if o.type == "ARMATURE"]
    bone_shape_objs = set()
    for arm in armatures:
        for pb in arm.pose.bones:
            if pb.custom_shape is not None:
                bone_shape_objs.add(pb.custom_shape.name)
    scene_meshes = [
        o
        for o in scene.objects
        if o.type == "MESH"
        and o.name not in bone_shape_objs
        and not o.name.startswith("Icosphere")
        and o.name in bpy.context.view_layer.objects
    ]
    cam_obj = scene.objects.get(args.camera_name)
    if args.projection == "camera" and cam_obj is None:
        raise RuntimeError(f"Camera not found in GLB: {args.camera_name}")

    runtime_mvp = build_runtime_camera_mvp(args.width, args.height) if args.projection == "runtime-cam" else None

    samples = []
    for fnum in frames:
        scene.frame_set(fnum)
        bpy.context.view_layer.update()
        dg = bpy.context.evaluated_depsgraph_get()

        joints = []
        for arm in sorted(armatures, key=lambda o: o.name):
            for pb in arm.pose.bones:
                world_head_b = arm.matrix_world @ pb.head
                world_mat_b = arm.matrix_world @ pb.matrix
                gx, gy, gz = b2g_point(world_head_b)
                qx, qy, qz, qw = b2g_quat(world_mat_b.to_quaternion())
                joints.append({
                    "name": pb.name,
                    "armature": arm.name,
                    "x": round(gx, 6),
                    "y": round(gy, 6),
                    "z": round(gz, 6),
                    "qx": round(qx, 6),
                    "qy": round(qy, 6),
                    "qz": round(qz, 6),
                    "qw": round(qw, 6),
                })
        joints.sort(key=lambda j: j["name"])

        cam_mvp = build_blender_camera_mvp(cam_obj, args.width, args.height) if args.projection == "camera" else None
        tris_2d = []
        for mobj in scene_meshes:
            eval_obj = mobj.evaluated_get(dg)
            mesh = eval_obj.to_mesh()
            mesh.calc_loop_triangles()
            mw = eval_obj.matrix_world
            verts_b = [mw @ v.co for v in mesh.vertices]
            for tri in mesh.loop_triangles:
                i0, i1, i2 = tri.vertices[0], tri.vertices[1], tri.vertices[2]
                if args.projection == "runtime-cam":
                    p0 = project_gltf_with_col_major_mvp(b2g_point(verts_b[i0]), runtime_mvp, args.width, args.height)
                    p1 = project_gltf_with_col_major_mvp(b2g_point(verts_b[i1]), runtime_mvp, args.width, args.height)
                    p2 = project_gltf_with_col_major_mvp(b2g_point(verts_b[i2]), runtime_mvp, args.width, args.height)
                    if p0 is not None and p1 is not None and p2 is not None:
                        tris_2d.append((p0, p1, p2))
                elif args.projection == "ortho":
                    p0 = project_ortho(b2g_point(verts_b[i0]), args.width, args.height, xmin, xmax, ymin, ymax)
                    p1 = project_ortho(b2g_point(verts_b[i1]), args.width, args.height, xmin, xmax, ymin, ymax)
                    p2 = project_ortho(b2g_point(verts_b[i2]), args.width, args.height, xmin, xmax, ymin, ymax)
                    tris_2d.append((p0, p1, p2))
                else:
                    p0 = project_camera_blender_pt(verts_b[i0], cam_mvp, args.width, args.height)
                    p1 = project_camera_blender_pt(verts_b[i1], cam_mvp, args.width, args.height)
                    p2 = project_camera_blender_pt(verts_b[i2], cam_mvp, args.width, args.height)
                    if p0 is not None and p1 is not None and p2 is not None:
                        tris_2d.append((p0, p1, p2))
            eval_obj.to_mesh_clear()

        mask = rasterize_triangles_binary_mask(tris_2d, args.width, args.height)
        sil = compute_mask_metrics(mask, args.width, args.height)

        sample_body = {
            "source_kind": "BlenderReference",
            "identity": {
                "scene_revision": args.scene_revision,
                "artifact_digest": glb_sha,
                "clip_id": args.clip_id,
                "clock": {"frame_num": fnum, "rate_den": args.rate_den},
            },
            "shading_tag": "blender-5.3.0-binary-silhouette-unshaded",
            "joints": joints,
            "silhouette": sil,
        }
        cap_digest = sha256_bytes(json.dumps(sample_body, sort_keys=True).encode("utf-8"))
        sample_body["capture_digest"] = cap_digest
        samples.append(sample_body)

    out_doc = {
        "schema": "jenevelle-v4-blender-reference-capture/1",
        "blender_version": bpy.app.version_string,
        "glb_path": os.path.abspath(args.glb_in),
        "glb_sha256": glb_sha,
        "scene_revision": args.scene_revision,
        "clip_id": args.clip_id,
        "rate_den": args.rate_den,
        "projection": {
            "mode": args.projection,
            "width": args.width,
            "height": args.height,
            "ortho_bounds": [xmin, xmax, ymin, ymax] if args.projection == "ortho" else None,
            "camera_name": args.camera_name if args.projection == "camera" else None,
        },
        "meshes_evaluated": [o.name for o in scene_meshes],
        "samples": samples,
    }

    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    with open(args.out, "w", encoding="utf-8") as f:
        json.dump(out_doc, f, indent=2, sort_keys=True)
        f.write("\n")

    print(
        json.dumps(
            {
                "status": "captured",
                "glb_sha256": glb_sha,
                "projection": args.projection,
                "resolution": f"{args.width}x{args.height}",
                "meshes_evaluated": out_doc["meshes_evaluated"],
                "frame_count": len(samples),
                "areas_px": [s["silhouette"]["area_px"] for s in samples],
                "bboxes": [
                    [
                        s["silhouette"]["bbox_min_x"],
                        s["silhouette"]["bbox_min_y"],
                        s["silhouette"]["bbox_max_x"],
                        s["silhouette"]["bbox_max_y"],
                    ]
                    for s in samples
                ],
                "out": args.out,
            }
        )
    )


if __name__ == "__main__":
    main()
