#!/usr/bin/env node
// Real Brave 158 browser round-trip capture CLI for N09 (SWB4-242 / SWB4-244).
// Usage:
//   node tools/jenevelle-v4-browser-qa/capture-roundtrip.mjs \
//     --glb <PATH> --clip <CLIP_ID> --frames 0,6,12,18 --rate 24 [--browser brave] [--out <JSON_PATH>]
//
// Boots Brave on the real GLB route, decodes the exact GLB bytes inside the Web Worker
// via compiled MoonBit `v4_gltf` + `v4_scene` + `v4_render`, renders each rational frame
// on WebGL2, and prints structured JSON with joint positions and real WebGL2 silhouette masks.

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { REAL_GLB_PATH, launchBrowser } from "./common.mjs";
import { startServer } from "./server.mjs";

function parseRate(rateArg) {
  const s = String(rateArg || "24").trim();
  if (s.includes("/")) {
    const [n, d] = s.split("/").map((v) => Math.max(1, Math.round(Number(v))));
    return { rateNum: n || 24, rateDen: d || 1 };
  }
  const n = Math.max(1, Math.round(Number(s)));
  return { rateNum: n || 24, rateDen: 1 };
}

function parseFrames(framesArg) {
  return String(framesArg || "0,6,12,18")
    .split(",")
    .map((s) => s.trim())
    .filter(Boolean)
    .map((s) => Number(s))
    .filter((n) => Number.isFinite(n) && n >= 0);
}

async function main() {
  const args = process.argv.slice(2);
  let glbPath = REAL_GLB_PATH;
  let clipId = "walk_cycle_01";
  let framesArg = "0,6,12,18";
  let rateArg = "24";
  let browserName = "brave";
  let outPath = null;

  for (let i = 0; i < args.length; i += 1) {
    const a = args[i];
    if (a === "--glb") glbPath = path.resolve(args[++i] || REAL_GLB_PATH);
    else if (a === "--clip") clipId = args[++i] || "walk_cycle_01";
    else if (a === "--frames") framesArg = args[++i] || "0,6,12,18";
    else if (a === "--rate") rateArg = args[++i] || "24";
    else if (a === "--browser") browserName = args[++i] || "brave";
    else if (a === "--out") outPath = path.resolve(args[++i] || "");
  }

  if (!fs.existsSync(glbPath)) {
    console.error(JSON.stringify({ ok: false, error: `GLB file not found: ${glbPath}` }));
    process.exit(2);
  }

  const frames = parseFrames(framesArg);
  const { rateNum, rateDen } = parseRate(rateArg);
  const fpsDenForClock = Math.max(1, Math.round(rateNum / rateDen));

  const srv = await startServer(0, { customGlbPath: glbPath });
  const handle = await launchBrowser(browserName);
  const consoleErrors = [];
  const pageErrors = [];

  try {
    const ctx = await handle.browser.newContext({ viewport: { width: 1280, height: 720 } });
    const page = await ctx.newPage();
    page.on("pageerror", (e) => pageErrors.push(String(e.message || e)));
    page.on("console", (m) => {
      if (m.type() === "error") consoleErrors.push(m.text());
    });

    const url = `${srv.baseUrl}/?theme=midnight&glb=/assets/custom.glb&clip=${encodeURIComponent(clipId)}&rate=${rateNum}/${rateDen}`;
    await page.goto(url, { waitUntil: "load" });
    await page.waitForFunction(
      () => {
        const fn = window.__jenevelleGetState;
        return typeof fn === "function" && Boolean(fn().startupMarks?.scene_activated);
      },
      null,
      { timeout: 15000 },
    );

    const bootState = await page.evaluate(() => {
      const st = window.__jenevelleGetState();
      return {
        backend: st.backend,
        wasmRuntime: st.wasmRuntime,
        refusal: st.refusal,
        decodedGlb: st.decodedGlb,
      };
    });

    if (bootState.refusal || !bootState.decodedGlb?.ok) {
      const failOut = {
        ok: false,
        verdict: bootState.refusal?.verdict || "failed",
        browser: handle.name,
        browser_version: handle.version,
        glb_path: glbPath,
        refusal: bootState.refusal,
        console_errors: consoleErrors,
        page_errors: pageErrors,
      };
      console.log(JSON.stringify(failOut, null, 2));
      await ctx.close();
      process.exit(1);
    }

    const frameResults = [];
    for (const frameIndex of frames) {
      const captured = await page.evaluate(
        async ({ fIdx, cId }) => {
          const evalRes = await window.__jenevelleEvaluateFrame(fIdx, cId, "/assets/custom.glb");
          if (!evalRes || !evalRes.settled) {
            return { ok: false, evalRes };
          }
          await new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r)));
          const st = window.__jenevelleGetState();
          const canvas = document.getElementById("scene-canvas");
          const gl = canvas ? canvas.getContext("webgl2") : null;
          if (!canvas || !gl) {
            return { ok: false, error: "WebGL2 context unavailable on #scene-canvas" };
          }
          const w = canvas.width;
          const h = canvas.height;
          const px = new Uint8Array(w * h * 4);
          gl.readPixels(0, 0, w, h, gl.RGBA, gl.UNSIGNED_BYTE, px);

          // Corner pixel (top-left in WebGL bottom-up coordinates = row h-1, col 0) is background clearColor
          const bgIdx = (h - 1) * w * 4;
          const bgR = px[bgIdx];
          const bgG = px[bgIdx + 1];
          const bgB = px[bgIdx + 2];

          const bitBytes = new Uint8Array(Math.ceil((w * h) / 8));
          let pixelsOn = 0;
          let minX = w;
          let minY = h;
          let maxX = -1;
          let maxY = -1;

          // Store top-down row-major 1-bit mask (MSB first)
          for (let y = 0; y < h; y += 1) {
            const glRow = h - 1 - y;
            for (let x = 0; x < w; x += 1) {
              const p = (glRow * w + x) * 4;
              const diff =
                Math.abs(px[p] - bgR) +
                Math.abs(px[p + 1] - bgG) +
                Math.abs(px[p + 2] - bgB);
              if (diff > 14) {
                pixelsOn += 1;
                if (x < minX) minX = x;
                if (x > maxX) maxX = x;
                if (y < minY) minY = y;
                if (y > maxY) maxY = y;
                const bitIdx = y * w + x;
                bitBytes[bitIdx >> 3] |= 1 << (7 - (bitIdx & 7));
              }
            }
          }

          let bin = "";
          const chunk = 0x8000;
          for (let i = 0; i < bitBytes.length; i += chunk) {
            bin += String.fromCharCode.apply(null, bitBytes.subarray(i, i + chunk));
          }
          const maskB64 = btoa(bin);
          const joints = Array.isArray(st.decodedGlb?.joints) ? st.decodedGlb.joints : [];

          return {
            ok: true,
            glb_sha256: st.decodedGlb.glbSha256,
            subtle_sha256: st.decodedGlb.subtleSha256,
            vertex_count: st.decodedGlb.vertexCount,
            triangle_count: st.decodedGlb.triangleCount,
            single_batch_envelope_valid: st.decodedGlb.singleBatchEnvelopeValid,
            time_sec: st.decodedGlb.timeSec,
            joint_names: joints.map((j) => j.name),
            joint_positions: joints.map((j) => j.blender_pos),
            joint_positions_gltf: joints.map((j) => j.gltf_pos),
            joints,
            silhouette_pixels_on: pixelsOn,
            silhouette_bbox:
              pixelsOn > 0
                ? {
                    min_x: minX,
                    min_y: minY,
                    max_x: maxX,
                    max_y: maxY,
                    width: maxX - minX + 1,
                    height: maxY - minY + 1,
                  }
                : null,
            silhouette_mask_width: w,
            silhouette_mask_height: h,
            silhouette_mask_format: "1bit-row-major-msb",
            silhouette_mask_b64: maskB64,
          };
        },
        { fIdx: frameIndex, cId: clipId },
      );

      if (!captured.ok) {
        console.error(JSON.stringify({ ok: false, frame_index: frameIndex, detail: captured }, null, 2));
        await ctx.close();
        process.exit(1);
      }

      frameResults.push({
        frame_index: frameIndex,
        rational_time_num: frameIndex,
        rational_time_den: fpsDenForClock,
        time_sec: captured.time_sec,
        joint_names: captured.joint_names,
        joint_positions: captured.joint_positions,
        joint_positions_gltf: captured.joint_positions_gltf,
        joints: captured.joints,
        silhouette_pixels_on: captured.silhouette_pixels_on,
        silhouette_bbox: captured.silhouette_bbox,
        silhouette_mask_width: captured.silhouette_mask_width,
        silhouette_mask_height: captured.silhouette_mask_height,
        silhouette_mask_format: captured.silhouette_mask_format,
        silhouette_mask_b64: captured.silhouette_mask_b64,
      });
    }

    await ctx.close();

    const output = {
      schema: "jenevelle-v4-browser-roundtrip/1",
      ok: consoleErrors.length === 0 && pageErrors.length === 0,
      verdict: consoleErrors.length === 0 && pageErrors.length === 0 ? "passed" : "failed",
      browser: handle.name,
      browser_version: handle.version,
      backend: bootState.backend,
      wasm_runtime: bootState.wasmRuntime,
      glb_path: glbPath,
      glb_sha256: bootState.decodedGlb.glbSha256,
      subtle_sha256: bootState.decodedGlb.subtleSha256,
      vertex_count: bootState.decodedGlb.vertexCount,
      triangle_count: bootState.decodedGlb.triangleCount,
      single_batch_envelope_valid: bootState.decodedGlb.singleBatchEnvelopeValid,
      clip_id: clipId,
      rate_num: rateNum,
      rate_den: rateDen,
      frames: frameResults,
      console_errors: consoleErrors,
      page_errors: pageErrors,
    };

    const jsonText = JSON.stringify(output, null, 2) + "\n";
    if (outPath) {
      fs.mkdirSync(path.dirname(outPath), { recursive: true });
      fs.writeFileSync(outPath, jsonText, "utf8");
    }
    process.stdout.write(jsonText);
    process.exit(output.ok ? 0 : 1);
  } finally {
    await handle.browser.close();
    await srv.close();
  }
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  await main();
}
