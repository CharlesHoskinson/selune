#!/usr/bin/env node
/**
 * Jenevelle v5 Cloud Viewport Render & Telemetry Module + Automate Session Metadata Helper
 *
 * Strictly host-agnostic (OR-05): zero inline scripts or inline styles (100% strict CSP).
 * Served at `/assets/v5/v5-cloud-viewport.mjs` alongside `N10-B2`'s real
 * `v5-loader-app-fast.mjs`, `v5-shell-core.mjs`, content-addressed compiled MoonBit
 * bridge (`/assets/v5/compiled/v5_browser_bridge.<sha256>.mjs`), and pinned Blender 5.3.0
 * glTF fixture (`/assets/v5/asymmetric_rig.glb`).
 */

import https from "node:https";
import { buildHttpsAuthContext, createRedactor } from "./launcher-seam.mjs";

export const V5_CLOUD_VIEWPORT_SCRIPT = `// Jenevelle v5 Live Assembled Candidate Cloud Viewport & Telemetry Driver (Strict CSP ES Module)
(async function () {
  "use strict";

  var params = new URLSearchParams(window.location.search);
  var forceWebGL2 = params.get("forceWebGL2") === "1" || params.get("backend") === "webgl2";
  var tStart = performance.now();

  var bridgeUrl = (document.body && document.body.getAttribute("data-bridge-url")) || "";
  var bridgeShaExpected = (document.body && document.body.getAttribute("data-bridge-sha256")) || "";
  var candidateTreeAttr = (document.body && document.body.getAttribute("data-candidate-tree")) || "";
  var abiShaAttr = (document.body && document.body.getAttribute("data-abi-sha256")) || "";

  async function sha256HexIfAvailable(buf) {
    if (typeof crypto === "undefined" || !crypto.subtle || typeof crypto.subtle.digest !== "function") {
      return null;
    }
    var digest = await crypto.subtle.digest("SHA-256", buf);
    return Array.from(new Uint8Array(digest), function (b) {
      return b.toString(16).padStart(2, "0");
    }).join("");
  }

  // Wait up to 4000ms for real N10-B2 v5-shell-core bootstrap (manifest verification + deferred chunks).
  async function waitForV5Shell(maxWaitMs) {
    var deadline = performance.now() + maxWaitMs;
    while (performance.now() < deadline) {
      var st = window.__jenevelleV5State;
      if (st && st.markMap && (st.markMap.deferred_bootstrap_admitted !== undefined || st.refusal)) {
        return st;
      }
      await new Promise(function (r) { setTimeout(r, 40); });
    }
    return window.__jenevelleV5State || null;
  }

  function nextFrame() {
    return new Promise(function (resolve) {
      if (typeof requestAnimationFrame === "function") {
        requestAnimationFrame(function (ts) { resolve(ts); });
      } else {
        setTimeout(function () { resolve(performance.now()); }, 16);
      }
    });
  }

  function countPixelStats(rgbaA, rgbaB, bgR, bgG, bgB) {
    var nonBg = 0;
    var diffBytes = 0;
    var len = rgbaA.length;
    for (var i = 0; i < len; i += 4) {
      var dr = Math.abs(rgbaA[i] - bgR);
      var dg = Math.abs(rgbaA[i + 1] - bgG);
      var db = Math.abs(rgbaA[i + 2] - bgB);
      if (dr + dg + db > 14) nonBg += 1;
    }
    if (rgbaB && rgbaB.length === len) {
      for (var j = 0; j < len; j += 1) {
        if (Math.abs(rgbaA[j] - rgbaB[j]) > 2) diffBytes += 1;
      }
    }
    return { non_bg: nonBg, total_pixels: len / 4, frame_diff_bytes: diffBytes };
  }

  function replaceCanvasElement(oldCanvas) {
    var fresh = document.createElement("canvas");
    fresh.id = oldCanvas.id;
    fresh.width = oldCanvas.width;
    fresh.height = oldCanvas.height;
    fresh.className = oldCanvas.className;
    if (oldCanvas.parentNode) {
      oldCanvas.parentNode.replaceChild(fresh, oldCanvas);
    }
    return fresh;
  }

  // Parse real GLB 2.0 binary (/assets/v5/asymmetric_rig.glb) into flat [px,py,pz,nx,ny,nz] triangles.
  function parseGlbTriangles(arrayBuf) {
    var dv = new DataView(arrayBuf);
    if (arrayBuf.byteLength < 20 || dv.getUint32(0, true) !== 0x46546c67) {
      throw new Error("invalid_glb_magic");
    }
    var offset = 12;
    var jsonText = null;
    var binOffset = -1;
    var binLength = 0;
    while (offset + 8 <= arrayBuf.byteLength) {
      var chunkLen = dv.getUint32(offset, true);
      var chunkType = dv.getUint32(offset + 4, true);
      offset += 8;
      if (chunkType === 0x4e4f534a) {
        var bytes = new Uint8Array(arrayBuf, offset, chunkLen);
        jsonText = new TextDecoder().decode(bytes);
      } else if (chunkType === 0x004e4942) {
        binOffset = offset;
        binLength = chunkLen;
      }
      offset += chunkLen;
    }
    if (!jsonText || binOffset < 0) {
      throw new Error("glb_missing_json_or_bin_chunk");
    }
    var gltf = JSON.parse(jsonText);
    var bufferViews = gltf.bufferViews || [];
    var accessors = gltf.accessors || [];
    var meshes = gltf.meshes || [];

    function readVec3Array(accIdx) {
      var acc = accessors[accIdx];
      var bv = bufferViews[acc.bufferView];
      var base = binOffset + (bv.byteOffset || 0) + (acc.byteOffset || 0);
      var stride = bv.byteStride || 12;
      var out = new Float32Array(acc.count * 3);
      for (var i = 0; i < acc.count; i += 1) {
        var p = base + i * stride;
        out[i * 3] = dv.getFloat32(p, true);
        out[i * 3 + 1] = dv.getFloat32(p + 4, true);
        out[i * 3 + 2] = dv.getFloat32(p + 8, true);
      }
      return out;
    }

    function readIndexArray(accIdx) {
      var acc = accessors[accIdx];
      var bv = bufferViews[acc.bufferView];
      var base = binOffset + (bv.byteOffset || 0) + (acc.byteOffset || 0);
      var out = new Uint32Array(acc.count);
      for (var i = 0; i < acc.count; i += 1) {
        if (acc.componentType === 5121) {
          out[i] = dv.getUint8(base + i);
        } else if (acc.componentType === 5123) {
          out[i] = dv.getUint16(base + i * 2, true);
        } else {
          out[i] = dv.getUint32(base + i * 4, true);
        }
      }
      return out;
    }

    var rawTris = [];
    var totalSourceVerts = 0;
    var minX = Infinity, minY = Infinity, minZ = Infinity;
    var maxX = -Infinity, maxY = -Infinity, maxZ = -Infinity;

    for (var m = 0; m < meshes.length; m += 1) {
      var prims = meshes[m].primitives || [];
      for (var pIdx = 0; pIdx < prims.length; pIdx += 1) {
        var prim = prims[pIdx];
        if (!prim.attributes || prim.attributes.POSITION === undefined) continue;
        var pos = readVec3Array(prim.attributes.POSITION);
        totalSourceVerts += pos.length / 3;
        var nrm = prim.attributes.NORMAL !== undefined ? readVec3Array(prim.attributes.NORMAL) : null;
        var indices = prim.indices !== undefined ? readIndexArray(prim.indices) : null;
        var count = indices ? indices.length : pos.length / 3;

        for (var v = 0; v < pos.length; v += 3) {
          if (pos[v] < minX) minX = pos[v];
          if (pos[v] > maxX) maxX = pos[v];
          if (pos[v + 1] < minY) minY = pos[v + 1];
          if (pos[v + 1] > maxY) maxY = pos[v + 1];
          if (pos[v + 2] < minZ) minZ = pos[v + 2];
          if (pos[v + 2] > maxZ) maxZ = pos[v + 2];
        }

        for (var t = 0; t + 2 < count; t += 3) {
          var i0 = indices ? indices[t] : t;
          var i1 = indices ? indices[t + 1] : t + 1;
          var i2 = indices ? indices[t + 2] : t + 2;
          var x0 = pos[i0 * 3], y0 = pos[i0 * 3 + 1], z0 = pos[i0 * 3 + 2];
          var x1 = pos[i1 * 3], y1 = pos[i1 * 3 + 1], z1 = pos[i1 * 3 + 2];
          var x2 = pos[i2 * 3], y2 = pos[i2 * 3 + 1], z2 = pos[i2 * 3 + 2];
          var ux = x1 - x0, uy = y1 - y0, uz = z1 - z0;
          var vx = x2 - x0, vy = y2 - y0, vz = z2 - z0;
          var fx = uy * vz - uz * vy;
          var fy = uz * vx - ux * vz;
          var fz = ux * vy - uy * vx;
          var fl = Math.hypot(fx, fy, fz) || 1.0;
          fx /= fl; fy /= fl; fz /= fl;

          var n0x = nrm ? nrm[i0 * 3] : fx, n0y = nrm ? nrm[i0 * 3 + 1] : fy, n0z = nrm ? nrm[i0 * 3 + 2] : fz;
          var n1x = nrm ? nrm[i1 * 3] : fx, n1y = nrm ? nrm[i1 * 3 + 1] : fy, n1z = nrm ? nrm[i1 * 3 + 2] : fz;
          var n2x = nrm ? nrm[i2 * 3] : fx, n2y = nrm ? nrm[i2 * 3 + 1] : fy, n2z = nrm ? nrm[i2 * 3 + 2] : fz;
          rawTris.push(
            x0, y0, z0, n0x, n0y, n0z,
            x1, y1, z1, n1x, n1y, n1z,
            x2, y2, z2, n2x, n2y, n2z
          );
        }
      }
    }

    var cx = (minX + maxX) * 0.5;
    var cy = (minY + maxY) * 0.5;
    var cz = (minZ + maxZ) * 0.5;
    var extent = Math.max(maxX - minX, maxY - minY, maxZ - minZ) || 1.0;
    var scale = 1.45 / extent;
    var verts = new Float32Array(rawTris.length);
    for (var k = 0; k < rawTris.length; k += 6) {
      verts[k] = (rawTris[k] - cx) * scale;
      verts[k + 1] = (rawTris[k + 1] - cy) * scale;
      verts[k + 2] = (rawTris[k + 2] - cz) * scale;
      verts[k + 3] = rawTris[k + 3];
      verts[k + 4] = rawTris[k + 4];
      verts[k + 5] = rawTris[k + 5];
    }
    return {
      interleaved: verts,
      drawVertexCount: verts.length / 6,
      triangleCount: verts.length / 18,
      sourceVertexCount: totalSourceVerts
    };
  }

  var shellState = await waitForV5Shell(4000);
  var canvas = document.getElementById("jenevelle-canvas");
  if (!canvas) {
    canvas = document.createElement("canvas");
    canvas.id = "jenevelle-canvas";
    canvas.width = 640;
    canvas.height = 360;
    document.body.appendChild(canvas);
  }

  // Load real pinned Blender 5.3.0 asymmetric_rig.glb over strict same-origin fetch.
  var glbMeta = {
    loaded: false,
    bytes: 0,
    sha256: null,
    vertex_count: 0,
    triangle_count: 0,
    error: null
  };
  var meshData = null;
  try {
    var glbResp = await fetch("/assets/v5/asymmetric_rig.glb", { cache: "no-store" });
    if (!glbResp.ok) throw new Error("glb_http_" + glbResp.status);
    var glbBuf = await glbResp.arrayBuffer();
    glbMeta.bytes = glbBuf.byteLength;
    glbMeta.sha256 = await sha256HexIfAvailable(glbBuf);
    meshData = parseGlbTriangles(glbBuf);
    glbMeta.loaded = meshData.triangleCount > 0;
    glbMeta.vertex_count = meshData.sourceVertexCount;
    glbMeta.triangle_count = meshData.triangleCount;
  } catch (glbErr) {
    glbMeta.error = String((glbErr && glbErr.message) || glbErr);
  }

  // Dynamically import the real compiled MoonBit v5_browser/bridge ES module under strict CSP.
  var bridgeInfo = {
    loaded: false,
    url: bridgeUrl,
    sha256: bridgeShaExpected,
    assembly_webgpu: null,
    assembly_webgl2: null,
    error: null
  };
  if (bridgeUrl) {
    try {
      var bridgeMod = await import(bridgeUrl);
      bridgeInfo.loaded = true;
      var rev = glbMeta.sha256 || "a3878669dc6f2048804109181d93856f770c4f7710c748e217486369bc332f22";
      var tree = candidateTreeAttr || "0000000000000000000000000000000000000000";
      var prof = abiShaAttr || "3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146";
      var gen = shellState && shellState.generation ? shellState.generation : 1;
      if (typeof bridgeMod.v5_assemble_candidate_json === "function") {
        bridgeInfo.assembly_webgpu = JSON.parse(
          bridgeMod.v5_assemble_candidate_json("webgpu", tree, rev, bridgeShaExpected || rev, prof, gen)
        );
        bridgeInfo.assembly_webgl2 = JSON.parse(
          bridgeMod.v5_assemble_candidate_json("webgl2", tree, rev, bridgeShaExpected || rev, prof, gen)
        );
      }
    } catch (bErr) {
      bridgeInfo.error = String((bErr && bErr.message) || bErr);
    }
  }

  var adapterObs = {
    adapter_present: false,
    is_fallback_adapter: null,
    vendor: "",
    architecture: "",
    device: "",
    description: ""
  };
  var unitLimits = {
    maxSampledTexturesPerShaderStage: null,
    maxSamplersPerShaderStage: null,
    MAX_TEXTURE_IMAGE_UNITS: null
  };
  var nativeWgsl = {
    real_gpu_device: false,
    wgsl_submissions: 0,
    readbacks_ok: false
  };
  var webgl2Info = {
    available: false,
    renderer: "",
    vendor: "",
    unmasked_renderer: "",
    unmasked_vendor: ""
  };

  var activeBackend = "none";
  var webgl2PixelsOk = false;
  var sampledRegions = [];
  var animationChanged = false;
  var frameSamplesMs = [];
  var cpuStagingMs = 0;
  var gpuTimestampAvailable = false;
  var gpuTimingMs = null;
  var webgpuBoundCanvas = false;
  var errorNote = null;

  // --- Attempt 1: Native WebGPU WGSL Pipeline rendering real asymmetric_rig.glb + GPU Readback ---
  if (meshData && meshData.drawVertexCount > 0 && !forceWebGL2 && navigator.gpu && typeof navigator.gpu.requestAdapter === "function") {
    try {
      var adapter = await navigator.gpu.requestAdapter();
      if (adapter) {
        var info = adapter.info || {};
        adapterObs.adapter_present = true;
        adapterObs.is_fallback_adapter =
          typeof info.isFallbackAdapter === "boolean"
            ? info.isFallbackAdapter
            : typeof adapter.isFallbackAdapter === "boolean"
              ? adapter.isFallbackAdapter
              : null;
        adapterObs.vendor = typeof info.vendor === "string" ? info.vendor : "";
        adapterObs.architecture = typeof info.architecture === "string" ? info.architecture : "";
        adapterObs.device = typeof info.device === "string" ? info.device : "";
        adapterObs.description = typeof info.description === "string" ? info.description : "";
        if (adapter.limits) {
          unitLimits.maxSampledTexturesPerShaderStage =
            Number(adapter.limits.maxSampledTexturesPerShaderStage || 0);
          unitLimits.maxSamplersPerShaderStage =
            Number(adapter.limits.maxSamplersPerShaderStage || 0);
        }

        var device = await adapter.requestDevice();
        var ctx = canvas.getContext("webgpu");
        if (device && ctx) {
          webgpuBoundCanvas = true;
          var preferredFmt = navigator.gpu.getPreferredCanvasFormat
            ? navigator.gpu.getPreferredCanvasFormat()
            : "bgra8unorm";
          ctx.configure({ device: device, format: preferredFmt, alphaMode: "opaque" });

          var wgslCode = [
            "struct Uniforms { phase: f32, aspect: f32, _p2: f32, _p3: f32 };",
            "@group(0) @binding(0) var<uniform> u: Uniforms;",
            "struct VSIn { @location(0) pos: vec3<f32>, @location(1) nrm: vec3<f32> };",
            "struct VSOut { @builtin(position) pos: vec4<f32>, @location(0) nrm: vec3<f32>, @location(1) worldPos: vec3<f32> };",
            "@vertex fn vs(in: VSIn) -> VSOut {",
            "  let cy = cos(u.phase); let sy = sin(u.phase);",
            "  let p1 = vec3<f32>(in.pos.x * cy - in.pos.z * sy, in.pos.y, in.pos.x * sy + in.pos.z * cy);",
            "  let n1 = normalize(vec3<f32>(in.nrm.x * cy - in.nrm.z * sy, in.nrm.y, in.nrm.x * sy + in.nrm.z * cy));",
            "  let z = p1.z + 2.3;",
            "  var out: VSOut;",
            "  out.pos = vec4<f32>((p1.x * 1.45) / u.aspect, p1.y * 1.45, (z - 0.5) / 5.0, z * 0.65);",
            "  out.nrm = n1;",
            "  out.worldPos = p1;",
            "  return out;",
            "}",
            "@fragment fn fs(in: VSOut) -> @location(0) vec4<f32> {",
            "  let n = normalize(in.nrm);",
            "  let lightDir = normalize(vec3<f32>(0.55, 0.72, 0.42));",
            "  let ndl = max(dot(n, lightDir), 0.0);",
            "  let hemi = 0.28 + 0.22 * (n.y * 0.5 + 0.5);",
            "  let baseCol = vec3<f32>(0.34, 0.62, 0.92) + 0.25 * abs(in.worldPos);",
            "  let col = clamp(baseCol * (hemi + 0.85 * ndl), vec3<f32>(0.0), vec3<f32>(1.0));",
            "  return vec4<f32>(col, 1.0);",
            "}"
          ].join("\\n");

          var shaderMod = device.createShaderModule({ code: wgslCode });
          var vertBuf = device.createBuffer({
            size: meshData.interleaved.byteLength,
            usage: GPUBufferUsage.VERTEX | GPUBufferUsage.COPY_DST
          });
          device.queue.writeBuffer(vertBuf, 0, meshData.interleaved);

          var uniBuf = device.createBuffer({
            size: 16,
            usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST
          });
          var bgl = device.createBindGroupLayout({
            entries: [{ binding: 0, visibility: GPUShaderStage.VERTEX | GPUShaderStage.FRAGMENT, buffer: { type: "uniform" } }]
          });
          var bg = device.createBindGroup({
            layout: bgl,
            entries: [{ binding: 0, resource: { buffer: uniBuf } }]
          });
          var pipeLayout = device.createPipelineLayout({ bindGroupLayouts: [bgl] });
          var vertLayout = [{
            arrayStride: 24,
            attributes: [
              { shaderLocation: 0, offset: 0, format: "float32x3" },
              { shaderLocation: 1, offset: 12, format: "float32x3" }
            ]
          }];

          var depthTex = device.createTexture({
            size: [canvas.width, canvas.height, 1],
            format: "depth24plus",
            usage: GPUTextureUsage.RENDER_ATTACHMENT
          });
          var canvasPipe = device.createRenderPipeline({
            layout: pipeLayout,
            vertex: { module: shaderMod, entryPoint: "vs", buffers: vertLayout },
            fragment: { module: shaderMod, entryPoint: "fs", targets: [{ format: preferredFmt }] },
            primitive: { topology: "triangle-list", cullMode: "none" },
            depthStencil: { format: "depth24plus", depthWriteEnabled: true, depthCompare: "less-equal" }
          });

          var rbW = 64, rbH = 64, bytesPerRow = 256;
          var rbTex = device.createTexture({
            size: [rbW, rbH, 1],
            format: "rgba8unorm",
            usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.COPY_SRC
          });
          var rbDepthTex = device.createTexture({
            size: [rbW, rbH, 1],
            format: "depth24plus",
            usage: GPUTextureUsage.RENDER_ATTACHMENT
          });
          var rbPipe = device.createRenderPipeline({
            layout: pipeLayout,
            vertex: { module: shaderMod, entryPoint: "vs", buffers: vertLayout },
            fragment: { module: shaderMod, entryPoint: "fs", targets: [{ format: "rgba8unorm" }] },
            primitive: { topology: "triangle-list", cullMode: "none" },
            depthStencil: { format: "depth24plus", depthWriteEnabled: true, depthCompare: "less-equal" }
          });

          var aspect = canvas.width / Math.max(1, canvas.height);

          async function renderAndReadback(phaseVal) {
            var stageT0 = performance.now();
            device.queue.writeBuffer(uniBuf, 0, new Float32Array([phaseVal, aspect, 0, 0]));
            var enc = device.createCommandEncoder();
            var cPass = enc.beginRenderPass({
              colorAttachments: [{
                view: ctx.getCurrentTexture().createView(),
                clearValue: { r: 0.04, g: 0.07, b: 0.14, a: 1.0 },
                loadOp: "clear",
                storeOp: "store"
              }],
              depthStencilAttachment: {
                view: depthTex.createView(),
                depthClearValue: 1.0,
                depthLoadOp: "clear",
                depthStoreOp: "store"
              }
            });
            cPass.setPipeline(canvasPipe);
            cPass.setBindGroup(0, bg);
            cPass.setVertexBuffer(0, vertBuf);
            cPass.draw(meshData.drawVertexCount);
            cPass.end();

            var rPass = enc.beginRenderPass({
              colorAttachments: [{
                view: rbTex.createView(),
                clearValue: { r: 0.04, g: 0.07, b: 0.14, a: 1.0 },
                loadOp: "clear",
                storeOp: "store"
              }],
              depthStencilAttachment: {
                view: rbDepthTex.createView(),
                depthClearValue: 1.0,
                depthLoadOp: "clear",
                depthStoreOp: "store"
              }
            });
            rPass.setPipeline(rbPipe);
            rPass.setBindGroup(0, bg);
            rPass.setVertexBuffer(0, vertBuf);
            rPass.draw(meshData.drawVertexCount);
            rPass.end();

            var readBuf = device.createBuffer({
              size: bytesPerRow * rbH,
              usage: GPUBufferUsage.COPY_DST | GPUBufferUsage.MAP_READ
            });
            enc.copyTextureToBuffer(
              { texture: rbTex },
              { buffer: readBuf, bytesPerRow: bytesPerRow },
              [rbW, rbH, 1]
            );
            device.queue.submit([enc.finish()]);
            nativeWgsl.wgsl_submissions += 1;
            cpuStagingMs = Math.max(cpuStagingMs, performance.now() - stageT0);

            await readBuf.mapAsync(GPUMapMode.READ);
            var copy = new Uint8Array(readBuf.getMappedRange().slice(0));
            readBuf.unmap();
            readBuf.destroy();
            return copy;
          }

          var rb0 = await renderAndReadback(0.2);
          var prevTs = await nextFrame();
          for (var f = 1; f <= 10; f += 1) {
            var stageStart = performance.now();
            device.queue.writeBuffer(uniBuf, 0, new Float32Array([0.2 + f * 0.22, aspect, 0, 0]));
            var encF = device.createCommandEncoder();
            var passF = encF.beginRenderPass({
              colorAttachments: [{
                view: ctx.getCurrentTexture().createView(),
                clearValue: { r: 0.04, g: 0.07, b: 0.14, a: 1.0 },
                loadOp: "clear",
                storeOp: "store"
              }],
              depthStencilAttachment: {
                view: depthTex.createView(),
                depthClearValue: 1.0,
                depthLoadOp: "clear",
                depthStoreOp: "store"
              }
            });
            passF.setPipeline(canvasPipe);
            passF.setBindGroup(0, bg);
            passF.setVertexBuffer(0, vertBuf);
            passF.draw(meshData.drawVertexCount);
            passF.end();
            device.queue.submit([encF.finish()]);
            nativeWgsl.wgsl_submissions += 1;
            cpuStagingMs = Math.max(cpuStagingMs, performance.now() - stageStart);
            var curTs = await nextFrame();
            frameSamplesMs.push(Math.max(0.001, curTs - prevTs));
            prevTs = curTs;
          }
          var rb1 = await renderAndReadback(2.4);
          var stats = countPixelStats(rb0, rb1, 10, 18, 36);
          nativeWgsl.real_gpu_device = true;
          nativeWgsl.readbacks_ok = stats.non_bg > 0 && stats.frame_diff_bytes > 0;
          activeBackend = "webgpu";
          sampledRegions = [{
            name: "webgpu_asymmetric_rig_readback_64x64",
            non_bg: stats.non_bg,
            total_pixels: stats.total_pixels,
            frame_diff_bytes: stats.frame_diff_bytes
          }];
          animationChanged = stats.frame_diff_bytes > 0;
        }
      }
    } catch (e) {
      errorNote = String((e && e.message) || e);
    }
  }

  // --- Attempt 2: Real WebGL2 GLSL ES 3.00 Pipeline rendering real asymmetric_rig.glb ---
  if (activeBackend !== "webgpu" && meshData && meshData.drawVertexCount > 0) {
    if (webgpuBoundCanvas) {
      canvas = replaceCanvasElement(canvas);
    }
    try {
      var gl = canvas.getContext("webgl2", { preserveDrawingBuffer: true, antialias: true, depth: true });
      if (gl) {
        webgl2Info.available = true;
        unitLimits.MAX_TEXTURE_IMAGE_UNITS = Number(gl.getParameter(gl.MAX_TEXTURE_IMAGE_UNITS) || 0);
        webgl2Info.renderer = String(gl.getParameter(gl.RENDERER) || "");
        webgl2Info.vendor = String(gl.getParameter(gl.VENDOR) || "");
        var dbg = gl.getExtension("WEBGL_debug_renderer_info");
        if (dbg) {
          webgl2Info.unmasked_renderer = String(gl.getParameter(dbg.UNMASKED_RENDERER_WEBGL) || "");
          webgl2Info.unmasked_vendor = String(gl.getParameter(dbg.UNMASKED_VENDOR_WEBGL) || "");
        }

        var vsSrc = [
          "#version 300 es",
          "in vec3 aPos;",
          "in vec3 aNrm;",
          "uniform float uPhase;",
          "uniform float uAspect;",
          "out vec3 vNrm;",
          "out vec3 vWorldPos;",
          "void main() {",
          "  float cy = cos(uPhase); float sy = sin(uPhase);",
          "  vec3 p1 = vec3(aPos.x * cy - aPos.z * sy, aPos.y, aPos.x * sy + aPos.z * cy);",
          "  vec3 n1 = normalize(vec3(aNrm.x * cy - aNrm.z * sy, aNrm.y, aNrm.x * sy + aNrm.z * cy));",
          "  float z = p1.z + 2.3;",
          "  gl_Position = vec4((p1.x * 1.45) / uAspect, p1.y * 1.45, (z - 2.3) * 0.4, z * 0.65);",
          "  vNrm = n1;",
          "  vWorldPos = p1;",
          "}"
        ].join("\\n");
        var fsSrc = [
          "#version 300 es",
          "precision highp float;",
          "in vec3 vNrm;",
          "in vec3 vWorldPos;",
          "out vec4 outCol;",
          "void main() {",
          "  vec3 n = normalize(vNrm);",
          "  vec3 lightDir = normalize(vec3(0.55, 0.72, 0.42));",
          "  float ndl = max(dot(n, lightDir), 0.0);",
          "  float hemi = 0.28 + 0.22 * (n.y * 0.5 + 0.5);",
          "  vec3 baseCol = vec3(0.34, 0.62, 0.92) + 0.25 * abs(vWorldPos);",
          "  vec3 col = clamp(baseCol * (hemi + 0.85 * ndl), vec3(0.0), vec3(1.0));",
          "  outCol = vec4(col, 1.0);",
          "}"
        ].join("\\n");

        function compile(type, src) {
          var s = gl.createShader(type);
          gl.shaderSource(s, src);
          gl.compileShader(s);
          if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) {
            throw new Error(gl.getShaderInfoLog(s) || "shader_compile_failed");
          }
          return s;
        }

        var prog = gl.createProgram();
        gl.attachShader(prog, compile(gl.VERTEX_SHADER, vsSrc));
        gl.attachShader(prog, compile(gl.FRAGMENT_SHADER, fsSrc));
        gl.linkProgram(prog);
        if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) {
          throw new Error(gl.getProgramInfoLog(prog) || "program_link_failed");
        }

        var vbo = gl.createBuffer();
        gl.bindBuffer(gl.ARRAY_BUFFER, vbo);
        gl.bufferData(gl.ARRAY_BUFFER, meshData.interleaved, gl.STATIC_DRAW);

        var locPos = gl.getAttribLocation(prog, "aPos");
        var locNrm = gl.getAttribLocation(prog, "aNrm");
        var locPhase = gl.getUniformLocation(prog, "uPhase");
        var locAspect = gl.getUniformLocation(prog, "uAspect");

        gl.useProgram(prog);
        gl.enable(gl.DEPTH_TEST);
        gl.depthFunc(gl.LEQUAL);
        gl.enableVertexAttribArray(locPos);
        gl.vertexAttribPointer(locPos, 3, gl.FLOAT, false, 24, 0);
        gl.enableVertexAttribArray(locNrm);
        gl.vertexAttribPointer(locNrm, 3, gl.FLOAT, false, 24, 12);

        var glAspect = canvas.width / Math.max(1, canvas.height);

        function drawGlFrame(phaseVal) {
          var s0 = performance.now();
          gl.viewport(0, 0, canvas.width, canvas.height);
          gl.clearColor(0.04, 0.07, 0.14, 1.0);
          gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
          gl.uniform1f(locPhase, phaseVal);
          gl.uniform1f(locAspect, glAspect);
          gl.drawArrays(gl.TRIANGLES, 0, meshData.drawVertexCount);
          gl.finish();
          cpuStagingMs = Math.max(cpuStagingMs, performance.now() - s0);
        }

        var rx = Math.floor(canvas.width / 2) - 48;
        var ry = Math.floor(canvas.height / 2) - 48;
        drawGlFrame(0.2);
        var px0 = new Uint8Array(96 * 96 * 4);
        gl.readPixels(rx, ry, 96, 96, gl.RGBA, gl.UNSIGNED_BYTE, px0);

        var prevTsGl = await nextFrame();
        for (var gf = 1; gf <= 10; gf += 1) {
          drawGlFrame(0.2 + gf * 0.22);
          var curTsGl = await nextFrame();
          frameSamplesMs.push(Math.max(0.001, curTsGl - prevTsGl));
          prevTsGl = curTsGl;
        }
        drawGlFrame(2.4);
        var px1 = new Uint8Array(96 * 96 * 4);
        gl.readPixels(rx, ry, 96, 96, gl.RGBA, gl.UNSIGNED_BYTE, px1);

        var glStats = countPixelStats(px0, px1, 10, 18, 36);
        activeBackend = "webgl2";
        webgl2PixelsOk = glStats.non_bg > 0 && glStats.frame_diff_bytes > 0;
        sampledRegions = [{
          name: "webgl2_asymmetric_rig_readpixels_96x96",
          non_bg: glStats.non_bg,
          total_pixels: glStats.total_pixels,
          frame_diff_bytes: glStats.frame_diff_bytes
        }];
        animationChanged = glStats.frame_diff_bytes > 0;
      }
    } catch (glErr) {
      errorNote = (errorNote ? errorNote + "; " : "") + String((glErr && glErr.message) || glErr);
    }
  }

  window.__JENEVELLE_CLOUD_RESULT__ = {
    active_backend: activeBackend,
    webgl2_pixels_ok: webgl2PixelsOk,
    adapter_observation: adapterObs,
    native_wgsl_execution: nativeWgsl,
    unit_allocation_limits: unitLimits,
    webgl2_info: webgl2Info,
    assembled_candidate: {
      bridge_loaded: bridgeInfo.loaded,
      bridge_sha256: bridgeInfo.sha256,
      bridge_assembly_webgpu: bridgeInfo.assembly_webgpu,
      bridge_assembly_webgl2: bridgeInfo.assembly_webgl2,
      bridge_error: bridgeInfo.error,
      glb_loaded: glbMeta.loaded,
      glb_bytes: glbMeta.bytes,
      glb_sha256: glbMeta.sha256,
      glb_vertex_count: glbMeta.vertex_count,
      glb_triangle_count: glbMeta.triangle_count,
      glb_error: glbMeta.error
    },
    user_agent: navigator.userAgent || "",
    is_secure_context: Boolean(window.isSecureContext),
    v5_candidate_shell: {
      present: Boolean(shellState),
      flavor: shellState ? shellState.flavor : null,
      manifest_verified: shellState ? Boolean(shellState.manifestVerified) : false,
      admitted_deferred_count:
        shellState && Array.isArray(shellState.admittedDeferred)
          ? shellState.admittedDeferred.length
          : 0,
      worker_ready: shellState ? Boolean(shellState.workerReady) : false,
      generation: shellState ? shellState.generation : 0,
      refusal: shellState ? shellState.refusal : null
    },
    pixel_evidence: {
      viewport: { width: window.innerWidth, height: window.innerHeight },
      render_target: { width: canvas.width, height: canvas.height },
      sampled_regions: sampledRegions,
      animation_or_skinned_change: animationChanged
    },
    timing_raw: {
      frame_samples_ms: frameSamplesMs,
      clock_source: "performance.now",
      cpu_staging_interval_ms: cpuStagingMs,
      gpu_timestamp_available: gpuTimestampAvailable,
      gpu_timing_ms: gpuTimingMs
    },
    elapsed_ms: Number((performance.now() - tStart).toFixed(2)),
    error_note: errorNote
  };
  window.__JENEVELLE_CLOUD_DONE__ = true;
})();
`;

/**
 * Queries BrowserStack Automate Session REST API over HTTPS Basic auth to
 * capture sanitized provider-observed OS/browser/device metadata.
 * NEVER fabricates provider graphics corroboration if absent from API payload.
 */
export async function fetchBrowserStackSessionMetadata(sessionId, credentials, redactor = null) {
  const safeRedactor = redactor || createRedactor(credentials);
  const urlStr = `https://api.browserstack.com/automate/sessions/${encodeURIComponent(sessionId)}.json`;
  const authCtx = buildHttpsAuthContext(credentials, urlStr);
  if (!authCtx.ok) {
    return { ok: false, reason: authCtx.reason, session: null };
  }

  return new Promise((resolve) => {
    const req = https.get(
      urlStr,
      {
        headers: {
          Authorization: authCtx.headers.Authorization,
          Accept: "application/json",
        },
        timeout: 12000,
      },
      (res) => {
        const chunks = [];
        res.on("data", (c) => chunks.push(c));
        res.on("end", () => {
          const raw = Buffer.concat(chunks).toString("utf8");
          try {
            const parsed = JSON.parse(raw);
            const s = parsed && parsed.automation_session ? parsed.automation_session : {};
            const sanitized = safeRedactor.redactValue({
              hashed_id: s.hashed_id || sessionId,
              name: s.name || null,
              os: s.os || null,
              os_version: s.os_version || null,
              browser: s.browser || null,
              browser_version: s.browser_version || null,
              device: s.device || null,
              status: s.status || null,
              duration_s: typeof s.duration === "number" ? s.duration : null,
              reason: s.reason || null,
            });
            resolve({
              ok: res.statusCode >= 200 && res.statusCode < 300,
              http_status: res.statusCode,
              session: sanitized,
              provider_graphics_corroboration: {
                available: false,
                gpu_model: null,
                driver: null,
                graphics_backend: null,
                reason: "browserstack_automate_api_omits_host_gpu_driver_backend",
              },
            });
          } catch {
            resolve({
              ok: false,
              http_status: res.statusCode,
              reason: "session_meta_parse_error",
              session: null,
              provider_graphics_corroboration: {
                available: false,
                gpu_model: null,
                driver: null,
                graphics_backend: null,
              },
            });
          }
        });
      }
    );
    req.on("timeout", () => {
      req.destroy(new Error("session_meta_timeout"));
    });
    req.on("error", (err) => {
      resolve({
        ok: false,
        reason: safeRedactor.redactString((err && err.message) || "session_meta_error"),
        session: null,
        provider_graphics_corroboration: {
          available: false,
          gpu_model: null,
          driver: null,
          graphics_backend: null,
        },
      });
    });
  });
}
