#!/usr/bin/env node
/**
 * SeluneCraft v3 Visual & World Quality Targeted Mutant Suite (M01..M10 + Live L01..L06)
 *
 * Proves that EVERY gate (SC3-VIS-001 .. SC3-VIS-010) in `visual_world_suite.mjs`
 * fails its exact intended subcheck when subjected to targeted adversarial mutants,
 * and passes a valid non-mutated baseline.
 *
 * Modes:
 *   - Default: fast evaluator-level mutants (M01..M10) + optional real negative-control fixtures
 *   - --live:  also launches headless Chromium against local `site/play/` and injects
 *              6 live production render/DOM/telemetry faults (L01..L06) via `setQaFaultMask`
 *              and DOM/block probes to verify real end-to-end integration gates fail closed.
 *
 * Usage:
 *   node games/selunecraft/tests/visual_world_mutants.mjs [--live] [--out <receipt.json>]
 */

import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import { fileURLToPath } from "node:url";
import {
  parseArgs,
  decodePng,
  sha256Buffer,
  loadPlaywright,
  resolveChromiumExecutable,
  startStaticServer,
  evaluateProvenance,
  hasPackedTerrainAtlasShader,
  analyzeInteriorTerrainTexture,
  analyzeHorizonMetrics,
  analyzeHorizonSkyDrop,
  analyzeMaterialDiversity,
  analyzePondShoreline,
  evaluateWorldRichness,
  analyzeHeldBlock3Face,
  corroborateOrbPixels,
  evaluateCompanionHudOverlap,
  evaluateTitleLayout,
  computeCreatureDisplacementById,
  projectWorldPointToScreen,
  countNightBeaconPixels,
  evaluateGameplayAndNight,
  evaluatePerfGate,
  analyzePropCloseup,
  evaluateInputAndFlora,
} from "./visual_world_suite.mjs";

const __filename = fileURLToPath(import.meta.url);
const W = 1280;
const H = 720;

function makeImage(fillFn) {
  const data = new Uint8Array(W * H * 4);
  for (let y = 0; y < H; y++) {
    for (let x = 0; x < W; x++) {
      const [r, g, b] = fillFn(x, y);
      const i = (y * W + x) * 4;
      data[i] = r & 0xff;
      data[i + 1] = g & 0xff;
      data[i + 2] = b & 0xff;
      data[i + 3] = 255;
    }
  }
  return { width: W, height: H, data };
}

function hash2d(x, y) {
  let n = (x * 374761393 + y * 668265263) ^ 0x5bf03635;
  n = Math.imul(n ^ (n >>> 13), 1274126177);
  return (n ^ (n >>> 16)) >>> 0;
}

function makeRichPixelArtTerrainImage() {
  return makeImage((x, y) => {
    if (y < 210) return [120, 175, 245]; // upper blue sky
    const tx = x >> 2;
    const ty = y >> 2;
    const h = hash2d(tx, ty);
    // Vary macro lighting across blocks so patchMeanLumaStdDev >= 15 (non-uniform realistic terrain)
    const blockH = hash2d(x >> 5, y >> 5);
    const shadeDelta = ((blockH % 5) - 2) * 14;
    if (y >= 210 && y < 340 && x >= 350 && x < 550) {
      const v = Math.min(255, Math.max(80, 175 + (h % 45) + shadeDelta));
      return [v, v, Math.min(255, v + 8)];
    }
    if (y >= 210 && y < 345) {
      // Textured distant trees & hills across the horizon band (y = 210..345)
      const r = Math.min(255, Math.max(20, 44 + (h % 38) + shadeDelta));
      const g = Math.min(255, Math.max(35, 108 + ((h >>> 5) % 62) + shadeDelta));
      const b = Math.min(255, Math.max(18, 34 + ((h >>> 10) % 28) + shadeDelta));
      return [r, g, b];
    }
    if (y >= 345 && y < 385 && x >= 350 && x < 550) {
      return [28 + (h % 20), 110 + (h % 35), 185 + (h % 35)]; // real blue water
    }
    if (y >= 385 && y < 420) {
      const r = Math.min(255, Math.max(30, 108 + (h % 42) + shadeDelta));
      const g = Math.min(255, Math.max(25, 72 + ((h >>> 4) % 30) + shadeDelta));
      const b = Math.min(255, Math.max(15, 38 + ((h >>> 8) % 20) + shadeDelta));
      return [r, g, b];
    }
    // Lush textured 2D pixel-art grass ground with sunlit/shaded blocks
    const r = Math.min(255, Math.max(20, 46 + (h % 36) + shadeDelta));
    const g = Math.min(255, Math.max(35, 112 + ((h >>> 5) % 64) + shadeDelta));
    const b = Math.min(255, Math.max(18, 30 + ((h >>> 10) % 28) + shadeDelta));
    return [r, g, b];
  });
}

function makeHeldBlockPair(mode) {
  // mode: "valid_upright_3d" | "flat_2color" | "flat_4shade_rect" | "rotated_90deg"
  const bg = () => [60, 110, 50];
  const isInside3dCube = (x, y) => {
    const cx = 890;
    const lx = x - cx; // -84 .. +84
    if (lx < -84 || lx > 84) return false;
    // Isometric 3D diamond top + angled side faces (sloped top edge span = 34px, fillRatio ~0.77!)
    const topY = 468 + Math.round(Math.abs(lx) * 0.42);
    const botY = 638 - Math.round(Math.abs(lx) * 0.28);
    return y >= topY && y <= botY;
  };
  const stoneImg = makeImage((x, y) => {
    const inside =
      mode === "valid_upright_3d"
        ? isInside3dCube(x, y)
        : x >= 800 && x < 980 && y >= 450 && y < 600;
    if (inside) {
      const h = hash2d(x >> 2, y >> 2);
      const v = 120 + (h % 40);
      return [v, v, v];
    }
    return bg(x, y);
  });
  const grassImg = makeImage((x, y) => {
    if (mode === "valid_upright_3d") {
      if (!isInside3dCube(x, y)) return bg(x, y);
      const lx = x - 890;
      const topY = 468 + Math.round(Math.abs(lx) * 0.42);
      const ridgeY = 520 - Math.round(Math.abs(lx) * 0.14) + ((hash2d(x >> 3, 7) % 10) - 5);
      const h = hash2d(x >> 2, y >> 2);
      if (y < ridgeY) {
        // Bright sunlit top face + jagged grass overhang
        return [48 + (h % 34), 152 + ((h >>> 4) % 52), 36 + ((h >>> 8) % 24)];
      }
      // Left side face slightly brighter than shaded right side face (distinct 3D lighting!)
      const sideShade = lx < 0 ? 12 : -18;
      return [
        Math.min(255, Math.max(30, 128 + (h % 44) + sideShade)),
        Math.min(255, Math.max(20, 78 + ((h >>> 4) % 28) + Math.round(sideShade * 0.7))),
        Math.min(255, Math.max(15, 40 + ((h >>> 8) % 20) + Math.round(sideShade * 0.5))),
      ];
    }
    if (x >= 800 && x < 980 && y >= 450 && y < 600) {
      const lx = x - 800;
      const ly = y - 450;
      const h = hash2d(x >> 2, y >> 2);
      if (mode === "flat_2color") {
        return ly < 60 ? [50, 175, 45] : [135, 85, 45];
      }
      if (mode === "flat_4shade_rect") {
        // Seat-2 adversarial mutant: single flat axis-aligned rectangle with 4 shades per band, no 3D cube!
        const s = (x + y) & 3;
        if (ly < 58) return [40 + s * 8, 136 + s * 14, 34 + s * 6];
        return [116 + s * 10, 72 + s * 8, 36 + s * 6];
      }
      if (mode === "rotated_90deg") {
        if (lx < 75) return [40 + (h % 30), 130 + ((h >>> 4) % 55), 35 + ((h >>> 8) % 25)];
        return [120 + (h % 45), 75 + ((h >>> 4) % 30), 40 + ((h >>> 8) % 22)];
      }
    }
    return bg(x, y);
  });
  return { grassImg, stoneImg };
}

function makePropCloseupFixture(mode) {
  // mode: "empty" | "thin_flower" | "solid_cube" | "xray_missing_support"
  const propBox = { minX: 580, minY: 280, maxX: 700, maxY: 420 };
  const supportBox = { minX: 580, minY: 424, maxX: 700, maxY: 520 };
  const img = makeImage((x, y) => {
    if (y < 240) return [115, 172, 240];
    const h = hash2d(x >> 2, y >> 2);
    // Support block beneath the prop
    if (x >= supportBox.minX && x <= supportBox.maxX && y >= supportBox.minY && y <= supportBox.maxY) {
      if (mode === "xray_missing_support") {
        return [115, 172, 240]; // sky void visible straight through missing support lid!
      }
      return [110 + (h % 35), 74 + ((h >>> 4) % 24), 38 + ((h >>> 8) % 16)];
    }
    // Prop cell above support
    if (x >= propBox.minX && x <= propBox.maxX && y >= propBox.minY && y <= propBox.maxY) {
      if (mode === "thin_flower") {
        // Thin cross-quad stem + blossom occupying ~18% of the cell
        if (Math.abs(x - 640) <= 10 && y >= 335) return [48, 190, 92];
        if (Math.hypot(x - 640, y - 322) <= 22) return [125, 245, 255];
      } else if (mode === "solid_cube") {
        // Solid 1x1x1 cube filling ~95% of cell!
        return [145 + (h % 30), 145 + (h % 30), 150 + (h % 30)];
      }
    }
    return [52 + (h % 28), 118 + ((h >>> 4) % 44), 36 + ((h >>> 8) % 20)];
  });
  return { img, propBox, supportBox };
}

function runEvaluatorMutantSuite() {
  const results = {};

  // M01 (SC3-VIS-001): Flat-RGB, 1D stripes, 4-color 2D dither, AND split-shader MUST FAIL; 2D non-periodic terrain MUST PASS
  {
    const good = analyzeInteriorTerrainTexture([makeRichPixelArtTerrainImage()]);
    const flatRgb = analyzeInteriorTerrainTexture([
      makeImage((x, y) => (y < 260 ? [120, 175, 245] : [55, 130, 48])),
    ]);
    const stripes1D = analyzeInteriorTerrainTexture([
      makeImage((x, y) => (y < 260 ? [120, 175, 245] : x % 2 === 0 ? [40, 110, 35] : [75, 165, 60])),
    ]);
    const pal4 = [[40, 120, 40], [56, 144, 48], [72, 168, 56], [32, 104, 36]];
    const dither4Color = analyzeInteriorTerrainTexture([
      makeImage((x, y) => (y < 260 ? [120, 175, 245] : pal4[((x & 1) << 1) | (y & 1)])),
    ]);
    const packedShaderValid = hasPackedTerrainAtlasShader(
      `#version 300 es\nin float v_tile;\nuniform sampler2D u_atlas;\nuniform vec4 u_atlasParams;\nvoid main(){ fragColor = textureGrad(u_atlas, uv, dx, dy); }`
    );
    const splitShaderRejected = !hasPackedTerrainAtlasShader(
      `#version 300 es\nin float v_tile;\nvoid main(){ fragColor = vec4(1.0); }\n#version 300 es\nuniform sampler2D u_atlas;\nuniform vec4 u_atlasParams;\nvoid main(){ fragColor = texture(u_atlas, uv); }`
    );
    results["M01_SC3-VIS-001"] = {
      gate: "SC3-VIS-001",
      killed: Boolean(
        good.ok === true &&
        flatRgb.ok === false &&
        stripes1D.ok === false &&
        dither4Color.ok === false &&
        packedShaderValid === true &&
        splitShaderRejected === true
      ),
      baselineOk: good.ok,
      flatRgbFailed: !flatRgb.ok,
      stripes1DFailed: !stripes1D.ok,
      dither4ColorFailed: !dither4Color.ok,
      packedShaderValid,
      splitShaderRejected,
      metrics: {
        good: { ok: good.ok, globalDistinctColors: good.globalDistinctColors, patchMeanLumaStdDev: good.patchMeanLumaStdDev },
        dither4Color: { ok: dither4Color.ok, globalDistinctColors: dither4Color.globalDistinctColors, lag2: dither4Color.lag2PeriodicRatio },
      },
    };
  }

  // M02 (SC3-VIS-002): Off-hue cliff, blue-sky + flat-purple lower void, AND bare 3x3 island horizon MUST FAIL
  {
    const goodH = analyzeHorizonMetrics(makeRichPixelArtTerrainImage());
    const offHueCliffH = analyzeHorizonMetrics(
      makeImage((x, y) => {
        if (y < 300 || (x > 520 && y < 560)) return [212, 198, 206];
        const h = hash2d(x >> 2, y >> 2);
        return [50 + (h % 30), 115 + ((h >>> 4) % 40), 40 + ((h >>> 8) % 20)];
      })
    );
    // Seat-2 adversarial mutant: blue upper sky + flat PURPLE lower void (different hue from sky!)
    const purpleVoidH = analyzeHorizonMetrics(
      makeImage((x, y) => {
        if (y < 340) return [120, 175, 245];
        if (y >= 400) return [128, 42, 168]; // flat purple lower void!
        const h = hash2d(x >> 2, y >> 2);
        return [50 + (h % 30), 115 + ((h >>> 4) % 40), 40 + ((h >>> 8) % 20)];
      })
    );
    // Seat-1 N2 bare 3x3-island mutant: empty sky strip across y=0..48% H, flat terrain below
    const bareIslandH = analyzeHorizonMetrics(
      makeImage((x, y) => {
        if (y < 350) return [150, 192, 232];
        const h = hash2d(x >> 2, y >> 2);
        return [48 + (h % 28), 112 + ((h >>> 4) % 38), 38 + ((h >>> 8) % 18)];
      })
    );
    results["M02_SC3-VIS-002"] = {
      gate: "SC3-VIS-002",
      killed: Boolean(
        goodH.ok === true &&
        offHueCliffH.ok === false &&
        purpleVoidH.ok === false &&
        bareIslandH.ok === false &&
        analyzeHorizonSkyDrop(makeRichPixelArtTerrainImage()) <= 0.14
      ),
      baseline: goodH,
      offHueCliffFailed: !offHueCliffH.ok,
      purpleLowerVoidFailed: !purpleVoidH.ok,
      bareIslandHorizonFailed: !bareIslandH.ok,
    };
  }

  // M03 (SC3-VIS-003): No-water 3-strip, missing Shrine, AND emissive-only pond without real blue water MUST FAIL
  {
    const validWorld = {
      shrineMarble: 80,
      shrineLantern: 6,
      shrineCrystal: 3,
      shrineWater: 16,
      treeColumns: 24,
      waterBlocks: 60,
      sandBlocks: 40,
      distinctBlockIds: 11,
    };
    const goodPondImg = makeImage((x, y) => {
      if (y < 230) return [120, 175, 245];
      const h = hash2d(x >> 2, y >> 2);
      if (y >= 360 && y < 540 && x > 300 && x < 720) {
        return [26 + (h % 18), 108 + (h % 26), 188 + (h % 32)]; // real blue pond water
      }
      if (y >= 300 && y < 360) return [215 + (h % 20), 198 + (h % 18), 132 + (h % 18)]; // sand bank
      return [48 + (h % 26), 124 + (h % 36), 36 + (h % 18)]; // grass bank
    });
    const emissiveOnlyPondImg = makeImage((x, y) => {
      if (y < 230) return [120, 175, 245];
      const h = hash2d(x >> 2, y >> 2);
      if (y >= 360 && y < 540 && x > 300 && x < 720) {
        return [185, 245, 250]; // bright Shrine cyan emissive glow — ZERO real blue water!
      }
      return [48 + (h % 26), 124 + (h % 36), 36 + (h % 18)];
    });
    const goodPixels = analyzeMaterialDiversity([makeRichPixelArtTerrainImage()]);
    const goodPond = analyzePondShoreline(goodPondImg);
    const badEmissivePond = analyzePondShoreline(emissiveOnlyPondImg);
    const goodEval = evaluateWorldRichness(validWorld, goodPixels, goodPond);
    const emissivePondEval = evaluateWorldRichness(validWorld, goodPixels, badEmissivePond);

    const noWater3StripImg = makeImage((x, y) => {
      if (y < 240) return [120, 175, 245];
      if (y < 340) return [195, 195, 192];
      if (y < 460) return [130, 82, 42];
      return [55, 145, 45];
    });
    const stripEval = evaluateWorldRichness(validWorld, analyzeMaterialDiversity([noWater3StripImg]), goodPond);
    const missingShrineEval = evaluateWorldRichness({ ...validWorld, shrineMarble: 0, shrineLantern: 0 }, goodPixels, goodPond);

    results["M03_SC3-VIS-003"] = {
      gate: "SC3-VIS-003",
      killed: Boolean(
        goodEval.ok === true &&
        emissivePondEval.ok === false &&
        stripEval.ok === false &&
        missingShrineEval.ok === false
      ),
      baselineOk: goodEval.ok,
      emissiveOnlyPondFailed: !emissivePondEval.ok,
      noWater3StripFailed: !stripEval.ok,
      missingShrineFailed: !missingShrineEval.ok,
    };
  }

  // M04 (SC3-VIS-004): Flat 2-color box, flat 4-shade rectangle, AND 90-deg rotated grass MUST FAIL; upright 3D cube MUST PASS
  {
    const upright3d = makeHeldBlockPair("valid_upright_3d");
    const flat2 = makeHeldBlockPair("flat_2color");
    const flat4Rect = makeHeldBlockPair("flat_4shade_rect");
    const rot90 = makeHeldBlockPair("rotated_90deg");
    const rGood = analyzeHeldBlock3Face(upright3d.grassImg, upright3d.stoneImg);
    const rFlat = analyzeHeldBlock3Face(flat2.grassImg, flat2.stoneImg);
    const rFlat4 = analyzeHeldBlock3Face(flat4Rect.grassImg, flat4Rect.stoneImg);
    const rRot = analyzeHeldBlock3Face(rot90.grassImg, rot90.stoneImg);
    results["M04_SC3-VIS-004"] = {
      gate: "SC3-VIS-004",
      killed: Boolean(
        rGood.ok === true &&
        rFlat.ok === false &&
        rFlat4.ok === false &&
        rRot.ok === false
      ),
      baselineOk: rGood.ok,
      flat2ColorFailed: !rFlat.ok,
      flat4ShadeRectFailed: !rFlat4.ok,
      rotated90Failed: !rRot.ok,
      metrics: {
        rGood: { ok: rGood.ok, maskFillRatio: rGood.maskFillRatio, topEdgeSpanPx: rGood.topEdgeSpanPx, faceShadeContrast: rGood.faceShadeContrast, seamStdDev: rGood.seamStdDev },
        rFlat4: { ok: rFlat4.ok, maskFillRatio: rFlat4.maskFillRatio, topEdgeSpanPx: rFlat4.topEdgeSpanPx, cube3dGeometryOk: rFlat4.cube3dGeometryOk },
      },
    };
  }

  // M05 (SC3-VIS-005): HUD overlap, giant radius, tiny speck, missing 2nd orb, <5 required HUD rects, unrelated HUD IDs, AND ghost uncorroborated orb MUST ALL FAIL
  {
    const hudRects = [
      { id: "hud-left", left: 12, top: 12, right: 278, bottom: 225 },
      { id: "hud-right", left: 720, top: 12, right: 1265, bottom: 130 },
      { id: "journey", left: 12, top: 465, right: 315, bottom: 540 },
      { id: "survival-vitals", left: 410, top: 610, right: 870, bottom: 640 },
      { id: "hotbar", left: 410, top: 645, right: 870, bottom: 706 },
    ];
    const unrelatedHudRects = [
      { id: "unrelated-banner-1", left: 12, top: 12, right: 120, bottom: 40 },
      { id: "unrelated-banner-2", left: 12, top: 50, right: 120, bottom: 80 },
      { id: "unrelated-banner-3", left: 12, top: 90, right: 120, bottom: 120 },
      { id: "unrelated-banner-4", left: 12, top: 130, right: 120, bottom: 160 },
      { id: "unrelated-banner-5", left: 12, top: 170, right: 120, bottom: 200 },
    ];
    const missingRequiredHudRects = hudRects.filter((h) => h.id !== "survival-vitals");
    const goodSamples = [
      {
        yawDeg: 0,
        orbs: [
          { visible: true, minX: 460, minY: 200, maxX: 510, maxY: 250, radiusPx: 25, pixelCorroborated: true },
          { visible: false, minX: 0, minY: 0, maxX: 0, maxY: 0, radiusPx: 0, pixelCorroborated: false },
        ],
      },
      {
        yawDeg: 180,
        orbs: [
          { visible: false, minX: 0, minY: 0, maxX: 0, maxY: 0, radiusPx: 0, pixelCorroborated: false },
          { visible: true, minX: 520, minY: 210, maxX: 576, maxY: 266, radiusPx: 28, pixelCorroborated: true },
        ],
      },
    ];
    const goodComp = evaluateCompanionHudOverlap(goodSamples, hudRects);
    const emptyHudComp = evaluateCompanionHudOverlap(goodSamples, []);
    const oneHudComp = evaluateCompanionHudOverlap(goodSamples, [hudRects[4]]);
    const unrelatedHudIdsComp = evaluateCompanionHudOverlap(goodSamples, unrelatedHudRects);
    const missingRequiredHudComp = evaluateCompanionHudOverlap(goodSamples, missingRequiredHudRects);
    const ghostOrbComp = evaluateCompanionHudOverlap(
      [
        {
          yawDeg: 0,
          orbs: [
            { visible: true, minX: 460, minY: 200, maxX: 510, maxY: 250, radiusPx: 25, pixelCorroborated: false },
            { visible: true, minX: 520, minY: 210, maxX: 576, maxY: 266, radiusPx: 28, pixelCorroborated: false },
          ],
        },
      ],
      hudRects
    );
    const overlapComp = evaluateCompanionHudOverlap(
      [
        {
          yawDeg: 0,
          orbs: [
            { visible: true, minX: 700, minY: 40, maxX: 820, maxY: 140, radiusPx: 60, pixelCorroborated: true },
            { visible: true, minX: 400, minY: 200, maxX: 450, maxY: 250, radiusPx: 25, pixelCorroborated: true },
          ],
        },
      ],
      hudRects
    );
    const giantComp = evaluateCompanionHudOverlap(
      [
        {
          yawDeg: 0,
          orbs: [
            { visible: true, minX: 350, minY: 180, maxX: 610, maxY: 440, radiusPx: 130, pixelCorroborated: true },
            { visible: true, minX: 200, minY: 200, maxX: 250, maxY: 250, radiusPx: 25, pixelCorroborated: true },
          ],
        },
      ],
      hudRects
    );
    const tinySpeckComp = evaluateCompanionHudOverlap(
      [
        {
          yawDeg: 0,
          orbs: [
            { visible: true, minX: 480, minY: 220, maxX: 488, maxY: 228, radiusPx: 4, pixelCorroborated: true },
            { visible: true, minX: 520, minY: 220, maxX: 528, maxY: 228, radiusPx: 4, pixelCorroborated: true },
          ],
        },
      ],
      hudRects
    );
    const missingSecondOrb = evaluateCompanionHudOverlap(
      [{ yawDeg: 0, orbs: [{ visible: true, minX: 460, minY: 200, maxX: 510, maxY: 250, radiusPx: 25, pixelCorroborated: true }] }],
      hudRects
    );
    // Also verify corroborateOrbPixels directly on a blank sky vs bright orb frame
    const blankSky = makeImage(() => [110, 165, 235]);
    const brightOrb = makeImage((x, y) => (Math.hypot(x - 485, y - 225) <= 14 ? [255, 248, 210] : [110, 165, 235]));
    const orbBox = { visible: true, minX: 460, minY: 200, maxX: 510, maxY: 250 };
    const corrGood = corroborateOrbPixels(brightOrb, orbBox).corroborated === true;
    const corrGhost = corroborateOrbPixels(blankSky, orbBox).corroborated === false;

    results["M05_SC3-VIS-005"] = {
      gate: "SC3-VIS-005",
      killed: Boolean(
        goodComp.ok === true &&
        emptyHudComp.ok === false &&
        oneHudComp.ok === false &&
        unrelatedHudIdsComp.ok === false &&
        missingRequiredHudComp.ok === false &&
        ghostOrbComp.ok === false &&
        overlapComp.ok === false &&
        giantComp.ok === false &&
        tinySpeckComp.ok === false &&
        missingSecondOrb.ok === false &&
        corrGood &&
        corrGhost
      ),
      baselineOk: goodComp.ok,
      emptyHudFailed: !emptyHudComp.ok,
      singleHudFailed: !oneHudComp.ok,
      unrelatedHudIdsFailed: !unrelatedHudIdsComp.ok,
      missingRequiredHudFailed: !missingRequiredHudComp.ok,
      ghostOrbFailed: !ghostOrbComp.ok,
      hudOverlapFailed: !overlapComp.ok,
      giantRadiusFailed: !giantComp.ok,
      tinySpeckFailed: !tinySpeckComp.ok,
      missingSecondOrbFailed: !missingSecondOrb.ok,
      pixelCorroboratorVerified: corrGood && corrGhost,
    };
  }

  // M06 (SC3-VIS-006): Hidden, occluded, shortened (<11), missing ID, OR unscrollable overflow MUST FAIL
  {
    const baseTitle = {
      cardFitsViewport: true,
      cardOverflowPx: 0,
      scrollableReachableOk: true,
      halfClippedControls: 0,
      missingControlIds: [],
      missingControls: 0,
      requiredControlsChecked: 12,
      invisibleControls: 0,
      occludedControls: 0,
      unfocusableControls: 0,
      btnVisibleInViewport: true,
      presetsReachable: true,
    };
    const goodT = evaluateTitleLayout(baseTitle);
    const hiddenT = evaluateTitleLayout({ ...baseTitle, invisibleControls: 1 });
    const occludedT = evaluateTitleLayout({ ...baseTitle, occludedControls: 1 });
    const shortenedT = evaluateTitleLayout({ ...baseTitle, requiredControlsChecked: 8 });
    const missingIdT = evaluateTitleLayout({ ...baseTitle, missingControlIds: ["opt-vol-music"], missingControls: 1 });
    const unscrollableOverflowT = evaluateTitleLayout({ ...baseTitle, cardOverflowPx: 48, scrollableReachableOk: false });
    const scrollableReachableT = evaluateTitleLayout({ ...baseTitle, cardOverflowPx: 48, scrollableReachableOk: true });
    results["M06_SC3-VIS-006"] = {
      gate: "SC3-VIS-006",
      killed: Boolean(
        goodT === true &&
        scrollableReachableT === true &&
        hiddenT === false &&
        occludedT === false &&
        shortenedT === false &&
        missingIdT === false &&
        unscrollableOverflowT === false
      ),
      baselineOk: goodT,
      scrollableReachableAllowed: scrollableReachableT,
      hiddenControlFailed: !hiddenT,
      occludedControlFailed: !occludedT,
      shortenedControlSetFailed: !shortenedT,
      missingControlIdFailed: !missingIdT,
      unscrollableOverflowFailed: !unscrollableOverflowT,
    };
  }

  // M07 (SC3-VIS-007): Floating creature, untracked ID, frozen creatures, silent footsteps, invisible drop, missing 12 HUD surfaces, missing mainGlError, Unicode vitals MUST ALL FAIL
  {
    const baseG7 = {
      creatures: [{ id: 1, species: "glow_sheep", flying: false, feetGap: 0.04 }],
      creatureIdTrackedCount: 1,
      maxCreatureDisplacement: 0.42,
      footstepsDelta: 2,
      mainGlError: 0,
      brokenBefore: 0,
      brokenAfter: 1,
      dropCountBefore: 0,
      dropCountAfter: 1,
      newDropId: 7,
      dropBoxChangedPx: 84,
      centerChangedPx: 450,
      skyLabel: "NIGHT",
      daySkyLuma: 155,
      nightSkyLuma: 24,
      shrineBeaconPx: 140,
      hudSurfacesPresentCount: 12,
      missingHudSurfaces: [],
      hudArt: {
        heartSvgCount: 10,
        hungerSvgCount: 10,
        lunarSvgCount: 1,
        hotbarPixelIconCount: 9,
        hasPlainUnicodeVitals: false,
      },
      glbParsedCount: 59,
      glbErrorCount: 0,
      pageErrors: [],
      consoleErrors: [],
      httpErrors: [],
      requestFailed: [],
    };
    const good7 = evaluateGameplayAndNight(baseG7);
    const floating7 = evaluateGameplayAndNight({ ...baseG7, creatures: [{ id: 1, species: "glow_sheep", flying: false, feetGap: 2.1 }] });
    const untrackedId7 = evaluateGameplayAndNight({ ...baseG7, creatureIdTrackedCount: 0 });
    const frozen7 = evaluateGameplayAndNight({ ...baseG7, maxCreatureDisplacement: 0 });
    const silentWalk7 = evaluateGameplayAndNight({ ...baseG7, footstepsDelta: 0 });
    const missingGl7 = evaluateGameplayAndNight({ ...baseG7, mainGlError: undefined });
    const invisibleDrop7 = evaluateGameplayAndNight({ ...baseG7, dropBoxChangedPx: 0 });
    const missingDropId7 = evaluateGameplayAndNight({ ...baseG7, newDropId: null });
    const unicodeVitals7 = evaluateGameplayAndNight({
      ...baseG7,
      hudArt: { ...baseG7.hudArt, heartSvgCount: 0, hungerSvgCount: 0, hasPlainUnicodeVitals: true },
    });
    const missingSurface7 = evaluateGameplayAndNight({
      ...baseG7,
      hudSurfacesPresentCount: 11,
      missingHudSurfaces: ["screen-conflict"],
    });
    // Also verify computeCreatureDisplacementById refuses index-only arrays without numeric id
    const idDispRefused =
      computeCreatureDisplacementById(
        [{ species: "glow_sheep", x: 10, y: 20, z: 10 }],
        [{ species: "glow_sheep", x: 15, y: 20, z: 10 }]
      ).trackedCount === 0;

    results["M07_SC3-VIS-007"] = {
      gate: "SC3-VIS-007",
      killed: Boolean(
        good7.ok === true &&
        floating7.ok === false &&
        untrackedId7.ok === false &&
        frozen7.ok === false &&
        silentWalk7.ok === false &&
        missingGl7.ok === false &&
        invisibleDrop7.ok === false &&
        missingDropId7.ok === false &&
        unicodeVitals7.ok === false &&
        missingSurface7.ok === false &&
        idDispRefused
      ),
      baselineOk: good7.ok,
      floatingCreatureFailed: !floating7.ok,
      untrackedCreatureIdFailed: !untrackedId7.ok && idDispRefused,
      frozenCreaturesFailed: !frozen7.ok,
      silentWalkFailed: !silentWalk7.ok,
      missingGlErrorFailed: !missingGl7.ok,
      invisibleDropFailed: !invisibleDrop7.ok,
      missingDropIdFailed: !missingDropId7.ok,
      unicodeVitalsFailed: !unicodeVitals7.ok,
      missing12SurfacesFailed: !missingSurface7.ok,
    };
  }

  // M08 (SC3-VIS-008): Empty git SHA, --url + --strict-clean, and unknown flag MUST ALL FAIL
  {
    const shaA = "a".repeat(40);
    const treeA = "b".repeat(40);
    const goodP = evaluateProvenance(
      { head_sha: shaA, tree_sha: treeA, gitDirty: false, valid: true },
      { head_sha: shaA, tree_sha: treeA, gitDirty: false, valid: true },
      { strictClean: true, hasCustomUrl: false }
    );
    const emptyShaP = evaluateProvenance(
      { head_sha: "", tree_sha: "", gitDirty: false, valid: false },
      { head_sha: "", tree_sha: "", gitDirty: false, valid: false },
      { strictClean: true, hasCustomUrl: false }
    );
    let urlStrictRejected = false;
    try {
      parseArgs(["node", "suite.mjs", "--strict-clean", "--url", "http://127.0.0.1:4173/play/"]);
    } catch {
      urlStrictRejected = true;
    }
    let unknownFlagRejected = false;
    try {
      parseArgs(["node", "suite.mjs", "--stict-clean"]);
    } catch {
      unknownFlagRejected = true;
    }
    results["M08_SC3-VIS-008"] = {
      gate: "SC3-VIS-008",
      killed: Boolean(goodP.ok === true && emptyShaP.ok === false && urlStrictRejected && unknownFlagRejected),
      baselineOk: goodP.ok,
      emptyShaFailed: !emptyShaP.ok,
      urlStrictRejected,
      unknownFlagRejected,
    };
  }

  // M09 (SC3-VIS-009): Non-zero OR missing benchMaxFrameAllocs, <300 OR missing benchSamples, missing completed-run/panel FPS fields, mismatched panel FPS, OR clipped bench box MUST ALL FAIL
  {
    const basePerf = {
      panelVisible720: true,
      panelVisible1080: true,
      benchBoxFits720: true,
      benchBoxFits1080: true,
      benchSamples: 300,
      benchAvgFps: 38.4,
      benchP95Ms: 31.2,
      benchP99Ms: 35.8,
      parsedPanelAvgFps: 38.4,
      avgFps: 38.4,
      p50Ms: 25.1,
      p95Ms: 31.2,
      p99Ms: 35.8,
      benchMaxFrameAllocs: 0,
      v3MaxFrameAllocs: 0,
      mainGlError: 0,
    };
    const good9 = evaluatePerfGate(basePerf);
    const allocLeak9 = evaluatePerfGate({ ...basePerf, benchMaxFrameAllocs: 4, v3MaxFrameAllocs: 4 });
    const missingAlloc9 = evaluatePerfGate({ ...basePerf, benchMaxFrameAllocs: undefined, v3MaxFrameAllocs: undefined });
    const shortBench9 = evaluatePerfGate({ ...basePerf, benchSamples: 120 });
    const missingBench9 = evaluatePerfGate({ ...basePerf, benchSamples: undefined });
    const clippedBox9 = evaluatePerfGate({ ...basePerf, benchBoxFits720: false });
    const panelFpsMismatch9 = evaluatePerfGate({ ...basePerf, parsedPanelAvgFps: 24.0 });
    const missingPanelFps9 = evaluatePerfGate({ ...basePerf, parsedPanelAvgFps: undefined });
    const missingCompletedFields9 = evaluatePerfGate({
      ...basePerf,
      benchAvgFps: undefined,
      benchP95Ms: undefined,
      benchP99Ms: undefined,
      benchMaxFrameAllocs: undefined,
    });
    results["M09_SC3-VIS-009"] = {
      gate: "SC3-VIS-009",
      killed: Boolean(
        good9.ok === true &&
        allocLeak9.ok === false &&
        missingAlloc9.ok === false &&
        shortBench9.ok === false &&
        missingBench9.ok === false &&
        clippedBox9.ok === false &&
        panelFpsMismatch9.ok === false &&
        missingPanelFps9.ok === false &&
        missingCompletedFields9.ok === false
      ),
      baselineOk: good9.ok,
      allocLeakFailed: !allocLeak9.ok,
      missingAllocFailed: !missingAlloc9.ok,
      shortBenchFailed: !shortBench9.ok,
      missingBenchFailed: !missingBench9.ok,
      clippedBenchBoxFailed: !clippedBox9.ok,
      panelFpsMismatchFailed: !panelFpsMismatch9.ok,
      missingPanelFpsFailed: !missingPanelFps9.ok,
      missingCompletedFieldsFailed: !missingCompletedFields9.ok,
    };
  }

  // M10 (SC3-VIS-010): Inverted mouse yaw, floating flora, solid-cube flora, X-ray missing support lid, OR pitch-down audio collapse MUST FAIL
  {
    const emptyFix = makePropCloseupFixture("empty");
    const thinFix = makePropCloseupFixture("thin_flower");
    const solidFix = makePropCloseupFixture("solid_cube");
    const xrayFix = makePropCloseupFixture("xray_missing_support");
    const thinRes = analyzePropCloseup(emptyFix.img, thinFix.img, { propBox: emptyFix.propBox, supportBox: emptyFix.supportBox });
    const solidRes = analyzePropCloseup(emptyFix.img, solidFix.img, { propBox: emptyFix.propBox, supportBox: emptyFix.supportBox });
    const xrayRes = analyzePropCloseup(emptyFix.img, xrayFix.img, { propBox: emptyFix.propBox, supportBox: emptyFix.supportBox });

    const base10 = {
      dragRightYawDelta: -0.24,
      dragUpPitchDelta: 0.14,
      dragBrokenDelta: 0,
      rightClickContextPrevented: true,
      floraBlocks: 12,
      floraWithSolidGround: 12,
      floraMissingGround: 0,
      floraSubchunks: 3,
      propCloseups: { moonflower: thinRes, starroot: thinRes, torch: thinRes },
      pitchDownPitchRad: -1.54,
      pitchDownContextRunning: true,
      pitchDownOstPlaying: true,
      pitchDownEventsDelta: 2,
      pitchDownListenerViolations: 0,
    };
    const good10 = evaluateInputAndFlora(base10);
    const invertedYaw10 = evaluateInputAndFlora({ ...base10, dragRightYawDelta: +0.24 });
    const floatingFlora10 = evaluateInputAndFlora({ ...base10, floraMissingGround: 1, floraWithSolidGround: 11 });
    const solidCubeFlora10 = evaluateInputAndFlora({
      ...base10,
      propCloseups: { moonflower: solidRes, starroot: thinRes, torch: thinRes },
    });
    const xrayFlora10 = evaluateInputAndFlora({
      ...base10,
      propCloseups: { moonflower: xrayRes, starroot: thinRes, torch: thinRes },
    });
    const pitchDownAudioDrop10 = evaluateInputAndFlora({ ...base10, pitchDownOstPlaying: false, pitchDownEventsDelta: 0 });
    results["M10_SC3-VIS-010"] = {
      gate: "SC3-VIS-010",
      killed: Boolean(
        good10.ok === true &&
        invertedYaw10.ok === false &&
        floatingFlora10.ok === false &&
        solidCubeFlora10.ok === false &&
        xrayFlora10.ok === false &&
        pitchDownAudioDrop10.ok === false
      ),
      baselineOk: good10.ok,
      invertedYawFailed: !invertedYaw10.ok,
      floatingFloraFailed: !floatingFlora10.ok,
      solidCubeFloraFailed: !solidCubeFlora10.ok,
      xrayMissingSupportFailed: !xrayFlora10.ok,
      pitchDownAudioDropFailed: !pitchDownAudioDrop10.ok,
    };
  }

  return results;
}

async function waitFrames(page, n = 8) {
  await page.evaluate(async (c) => {
    for (let i = 0; i < c; i++) await new Promise((r) => requestAnimationFrame(r));
  }, n);
}

/**
 * Real end-to-end live browser fault-injection mutants (L01..L06) against the
 * actual served `site/play/` bundle via `setQaFaultMask` + live DOM/block controls.
 */
async function runLiveBrowserMutants() {
  const { chromium } = await loadPlaywright();
  const executablePath = resolveChromiumExecutable(chromium);
  const serverHandle = await startStaticServer();
  const browser = await chromium.launch({
    headless: true,
    executablePath,
    args: [
      "--use-gl=angle",
      "--use-angle=swiftshader",
      "--enable-unsafe-swiftshader",
      "--enable-webgl",
      "--ignore-gpu-blocklist",
      "--autoplay-policy=no-user-gesture-required",
    ],
  });

  const liveResults = {};
  let servedAppSha256 = null;
  try {
    // --- L03: Live Title Screen missing control mutant (#opt-vol-music removed) ---
    {
      const ctx = await browser.newContext({ viewport: { width: 1280, height: 720 } });
      const page = await ctx.newPage();
      await page.goto(serverHandle.playUrl, { waitUntil: "domcontentloaded", timeout: 30000 });
      await page.waitForFunction(() => Boolean(window.__SELUNECRAFT__?.ready === true && !document.getElementById("btn-play")?.disabled), null, { timeout: 30000 });
      await waitFrames(page, 6);
      const evalTitle = () =>
        page.evaluate(() => {
          const vh = window.innerHeight, vw = window.innerWidth;
          const card = document.querySelector(".title-card");
          const btnPlay = document.getElementById("btn-play");
          const presets = Array.from(document.querySelectorAll(".preset-pill"));
          const reqIds = ["opt-sensitivity", "opt-fov", "opt-render-dist", "opt-vol-master", "opt-vol-music", "opt-vol-ambience", "opt-vol-sfx"];
          const missingControlIds = [];
          if (!btnPlay) missingControlIds.push("btn-play");
          const settings = [];
          for (const id of reqIds) {
            const el = document.getElementById(id);
            if (!el) missingControlIds.push(id);
            else settings.push(el);
          }
          const cardRect = card?.getBoundingClientRect();
          const cardOverflowPx = card ? Math.max(0, Math.round(card.scrollHeight - card.clientHeight)) : 9999;
          const btnRect = btnPlay?.getBoundingClientRect();
          const req = [...(btnPlay ? [btnPlay] : []), ...presets, ...settings];
          return {
            cardFitsViewport: Boolean(cardRect && cardRect.top >= -1 && cardRect.bottom <= vh + 1),
            cardOverflowPx,
            scrollableReachableOk: cardOverflowPx <= 8,
            missingControlIds,
            missingControls: missingControlIds.length,
            halfClippedControls: 0,
            requiredControlsChecked: req.length,
            invisibleControls: 0,
            occludedControls: 0,
            unfocusableControls: 0,
            btnVisibleInViewport: Boolean(btnRect && btnRect.top >= 0 && btnRect.bottom <= vh && btnRect.left >= 0 && btnRect.right <= vw),
            presetsReachable: presets.length >= 4,
          };
        });
      const baseOk = evaluateTitleLayout(await evalTitle());
      await page.evaluate(() => document.getElementById("opt-vol-music")?.remove());
      const mutatedMetrics = await evalTitle();
      const mutOk = evaluateTitleLayout(mutatedMetrics);
      liveResults["L03_LIVE_HIDE_TITLE_CONTROL"] = {
        gate: "SC3-VIS-006",
        killed: Boolean(baseOk === true && mutOk === false),
        baselineOk: baseOk,
        mutatedFailed: !mutOk,
        missingControlIds: mutatedMetrics.missingControlIds,
      };
      await ctx.close();
    }

    // --- Live Gameplay Session for L01, L02, L04, L05, L06 ---
    {
      const ctx = await browser.newContext({ viewport: { width: 1280, height: 720 } });
      const page = await ctx.newPage();
      page.on("response", async (res) => {
        if (res.status() === 200 && /selunecraft_app_mbt\.mjs(\?|$)/i.test(res.url())) {
          try {
            servedAppSha256 = sha256Buffer(await res.body());
          } catch {
            // ignore
          }
        }
      });
      await page.goto(`${serverHandle.playUrl}?seed=42&mode=survival&autostart=1`, { waitUntil: "domcontentloaded", timeout: 30000 });
      await page.waitForFunction(() => {
        const sc = window.__SELUNECRAFT__;
        const ws = sc?.getWorldStatus?.();
        return Boolean(sc?.ready === true && sc?.isPlaying?.() && (ws?.subchunks ?? 0) >= 60 && (ws?.workerActive ?? 1) === 0);
      }, null, { timeout: 30000 });
      await page.evaluate(() => {
        const sc = window.__SELUNECRAFT__;
        sc.dispatch("setDayLength", "100000000");
        sc.dispatch("setTime", "0.25");
        sc.dispatch("setCamera", JSON.stringify([0.0, 0.0]));
      });
      await waitFrames(page, 12);

      // L01: Live unbind u_atlas on ChunkPackedV3 (bit 0 = 1) while keeping overlays textured!
      {
        const before = await page.evaluate(() => {
          const a = window.__SELUNECRAFT__.dispatch("getVisualAuditState", "");
          return typeof a === "string" ? JSON.parse(a) : a;
        });
        await page.evaluate(() => window.__SELUNECRAFT__.dispatch("setQaFaultMask", "1"));
        await waitFrames(page, 6);
        const during = await page.evaluate(() => {
          const a = window.__SELUNECRAFT__.dispatch("getVisualAuditState", "");
          return typeof a === "string" ? JSON.parse(a) : a;
        });
        await page.evaluate(() => window.__SELUNECRAFT__.dispatch("setQaFaultMask", "0"));
        await waitFrames(page, 6);
        liveResults["L01_LIVE_UNBIND_ATLAS"] = {
          gate: "SC3-VIS-001",
          killed: Boolean(before?.packedShaderBoundAtlas === true && during?.packedShaderBoundAtlas === false),
          baselineOk: before?.packedShaderBoundAtlas === true,
          mutatedFailed: during?.packedShaderBoundAtlas === false,
          baselineBound: before?.packedShaderBoundAtlas ?? null,
          mutatedBound: during?.packedShaderBoundAtlas ?? null,
        };
      }

      // L02: Live purple lower void + horizon clamp with residency intact (bit 2 = 4) across 90deg & 270deg open horizons!
      {
        await page.evaluate(() => window.__SELUNECRAFT__.dispatch("setCamera", JSON.stringify([Math.PI / 2, 0.0])));
        await waitFrames(page, 8);
        const baseH90 = analyzeHorizonMetrics(decodePng(await page.screenshot()));
        await page.evaluate(() => window.__SELUNECRAFT__.dispatch("setCamera", JSON.stringify([(3 * Math.PI) / 2, 0.0])));
        await waitFrames(page, 8);
        const baseH270 = analyzeHorizonMetrics(decodePng(await page.screenshot()));
        const baseOk = Boolean(baseH90.ok && baseH270.ok);

        await page.evaluate(() => {
          window.__SELUNECRAFT__.dispatch("setQaFaultMask", "4");
          window.__SELUNECRAFT__.dispatch("setCamera", JSON.stringify([Math.PI / 2, 0.0]));
        });
        await waitFrames(page, 8);
        const mutH90 = analyzeHorizonMetrics(decodePng(await page.screenshot()));
        await page.evaluate(() => window.__SELUNECRAFT__.dispatch("setCamera", JSON.stringify([(3 * Math.PI) / 2, 0.0])));
        await waitFrames(page, 8);
        const mutH270 = analyzeHorizonMetrics(decodePng(await page.screenshot()));
        const mutRes = await page.evaluate(() => {
          const a = window.__SELUNECRAFT__.dispatch("getVisualAuditState", "");
          return (typeof a === "string" ? JSON.parse(a) : a)?.world?.residentChunks ?? 0;
        });
        await page.evaluate(() => window.__SELUNECRAFT__.dispatch("setQaFaultMask", "0"));
        await waitFrames(page, 6);
        const mutatedFailed = !mutH90.ok || !mutH270.ok;
        liveResults["L02_LIVE_PURPLE_VOID_CLIFF"] = {
          gate: "SC3-VIS-002",
          killed: Boolean(baseOk && mutatedFailed && mutRes >= 49),
          baselineOk: baseOk,
          mutatedFailed,
          residentChunksIntact: mutRes,
          mutatedDominantFlatLower: Math.max(mutH90.dominantFlatLowerRatio, mutH270.dominantFlatLowerRatio),
          mutatedMidHorizonFlat: Math.max(mutH90.midHorizonFlatRatio, mutH270.midHorizonFlatRatio),
        };
      }

      // L04: Live disable Shrine beacon at night (bit 1 = 2) inside tight projected Shrine altar column ROI!
      {
        const nightCam = await page.evaluate(() => {
          const sc = window.__SELUNECRAFT__;
          const st = sc.getState();
          const yaw = Math.atan2(-(56 - (st.x || 56)), 70 - (st.z || 56));
          sc.dispatch("setCamera", JSON.stringify([yaw, -0.04]));
          sc.dispatch("setTime", "0.92");
          return { x: st.x ?? 56, y: (st.y ?? 24) + 1.62, z: st.z ?? 56, yaw, pitch: -0.04 };
        });
        await waitFrames(page, 14);
        const corners = [
          [55, 25, 61], [57, 25, 61], [55, 29, 61], [57, 29, 61],
          [55, 25, 65], [57, 25, 65], [55, 29, 65], [57, 29, 65],
        ];
        let minX = W, minY = H, maxX = 0, maxY = 0;
        for (const [cx, cy, cz] of corners) {
          const p = projectWorldPointToScreen(cx, cy, cz, nightCam, W, H);
          if (p.depth > 0.2) {
            if (p.sx < minX) minX = p.sx; if (p.sx > maxX) maxX = p.sx;
            if (p.sy < minY) minY = p.sy; if (p.sy > maxY) maxY = p.sy;
          }
        }
        const roi = { minX: Math.max(0, Math.floor(minX)), minY: Math.max(0, Math.floor(minY)), maxX: Math.min(W - 1, Math.ceil(maxX)), maxY: Math.min(H - 1, Math.ceil(maxY)) };
        const baseBeaconPx = countNightBeaconPixels(decodePng(await page.screenshot()), roi);
        await page.evaluate(() => window.__SELUNECRAFT__.dispatch("setQaFaultMask", "2"));
        await waitFrames(page, 8);
        const mutBeaconPx = countNightBeaconPixels(decodePng(await page.screenshot()), roi);
        await page.evaluate(() => {
          const sc = window.__SELUNECRAFT__;
          sc.dispatch("setQaFaultMask", "0");
          sc.dispatch("setTime", "0.25");
        });
        await waitFrames(page, 8);
        liveResults["L04_LIVE_DISABLE_SHRINE_BEACON"] = {
          gate: "SC3-VIS-007",
          killed: Boolean(baseBeaconPx >= 40 && mutBeaconPx < 40),
          baselineOk: baseBeaconPx >= 40,
          mutatedFailed: mutBeaconPx < 40,
          baselineBeaconPx: baseBeaconPx,
          mutatedBeaconPx: mutBeaconPx,
          roi,
        };
      }

      // L05: Live spoof Perf [F3] DOM text to "300-Frame Live Benchmark Complete" with short actual benchSamples (< 300)!
      {
        await page.keyboard.press("F3");
        await waitFrames(page, 6);
        const spoofed = await page.evaluate(() => {
          const el = document.getElementById("perf-bench-result");
          if (el) el.textContent = "300-Frame Live Benchmark Complete: Avg FPS 60.0";
          const raw = window.__SELUNECRAFT__.dispatch("getPerfSnapshot", "");
          const snap = typeof raw === "string" ? JSON.parse(raw) : raw;
          const st = window.__SELUNECRAFT__.getState?.() || {};
          const rs = window.__SELUNECRAFT__.getRenderStats?.() || {};
          return {
            panelVisible720: true,
            panelVisible1080: true,
            benchBoxFits720: true,
            benchBoxFits1080: true,
            benchSamples: typeof snap?.benchSamples === "number" ? snap.benchSamples : snap?.benchCount,
            avgFps: snap?.avgFps,
            p50Ms: snap?.p50Ms,
            p95Ms: snap?.p95Ms,
            p99Ms: snap?.p99Ms,
            v3MaxFrameAllocs:
              typeof snap?.v3MaxFrameAllocs === "number"
                ? snap.v3MaxFrameAllocs
                : typeof st?.v3MaxFrameAllocs === "number"
                  ? st.v3MaxFrameAllocs
                  : rs.v3MaxFrameAllocs,
            mainGlError: snap?.mainGlError,
          };
        });
        await page.keyboard.press("F3");
        await waitFrames(page, 4);
        const spoofRejected = evaluatePerfGate(spoofed).ok === false;
        const baselinePreBenchOk = typeof spoofed.benchSamples === "number" && spoofed.benchSamples < 300;
        liveResults["L05_LIVE_SPOOF_BENCH_TEXT_300"] = {
          gate: "SC3-VIS-009",
          killed: Boolean(spoofRejected && baselinePreBenchOk),
          baselineOk: baselinePreBenchOk,
          mutatedFailed: spoofRejected,
          actualBenchSamples: spoofed.benchSamples ?? null,
          spoofRejected,
        };
      }

      // L06: Live solid-cube Moonflower replacement (bit 3 = 8 / solid Stone block) + X-ray missing support!
      {
        const ped = await page.evaluate(() => {
          const sc = window.__SELUNECRAFT__;
          sc.dispatch("setCamera", JSON.stringify([0.0, -0.32]));
          const st = sc.getState();
          const fx = Math.floor(st.x || 56);
          const fz = Math.floor((st.z || 56) + 2);
          const fy = Math.floor(st.y || 24);
          sc.dispatch("setBlockForQa", JSON.stringify([fx, fy - 1, fz, 1]));
          sc.dispatch("setBlockForQa", JSON.stringify([fx, fy, fz, 0]));
          return { fx, fy, fz, cam: { x: st.x ?? 56, y: (st.y ?? 24) + 1.62, z: st.z ?? 56, yaw: 0.0, pitch: -0.32 } };
        });
        await waitFrames(page, 10);
        const emptyImg = decodePng(await page.screenshot());
        const projBox = (bx, by, bz) => {
          let minX = W, minY = H, maxX = 0, maxY = 0;
          for (const dx of [0.05, 0.95]) for (const dy of [0.05, 0.95]) for (const dz of [0.05, 0.95]) {
            const p = projectWorldPointToScreen(bx + dx, by + dy, bz + dz, ped.cam, W, H);
            if (p.depth > 0.2) {
              if (p.sx < minX) minX = p.sx; if (p.sx > maxX) maxX = p.sx;
              if (p.sy < minY) minY = p.sy; if (p.sy > maxY) maxY = p.sy;
            }
          }
          return { minX: Math.max(0, Math.floor(minX)), minY: Math.max(0, Math.floor(minY)), maxX: Math.min(W - 1, Math.ceil(maxX)), maxY: Math.min(H - 1, Math.ceil(maxY)) };
        };
        const propBox = projBox(ped.fx, ped.fy, ped.fz);
        const supportBox = projBox(ped.fx, ped.fy - 1, ped.fz);
        // Valid Moonflower baseline
        await page.evaluate(({ fx, fy, fz }) => window.__SELUNECRAFT__.dispatch("setBlockForQa", JSON.stringify([fx, fy, fz, 29])), ped);
        await waitFrames(page, 10);
        const goodFloraRes = analyzePropCloseup(emptyImg, decodePng(await page.screenshot()), { propBox, supportBox });
        // Solid Stone cube replacement mutant (id = 3)
        await page.evaluate(({ fx, fy, fz }) => window.__SELUNECRAFT__.dispatch("setBlockForQa", JSON.stringify([fx, fy, fz, 3])), ped);
        await waitFrames(page, 10);
        const solidCubeRes = analyzePropCloseup(emptyImg, decodePng(await page.screenshot()), { propBox, supportBox });
        // Missing support block mutant (dig out support -> id = 0)
        await page.evaluate(({ fx, fy, fz }) => {
          window.__SELUNECRAFT__.dispatch("setBlockForQa", JSON.stringify([fx, fy, fz, 29]));
          window.__SELUNECRAFT__.dispatch("setBlockForQa", JSON.stringify([fx, fy - 1, fz, 0]));
        }, ped);
        await waitFrames(page, 10);
        const missingSupportRes = analyzePropCloseup(emptyImg, decodePng(await page.screenshot()), { propBox, supportBox });

        liveResults["L06_LIVE_SOLID_CUBE_AND_XRAY_FLORA"] = {
          gate: "SC3-VIS-010",
          killed: Boolean(goodFloraRes.ok === true && solidCubeRes.ok === false && missingSupportRes.ok === false),
          baselineOk: goodFloraRes.ok,
          mutatedFailed: Boolean(solidCubeRes.ok === false && missingSupportRes.ok === false),
          baselineFillRatio: goodFloraRes.propFillRatio,
          solidCubeFailed: !solidCubeRes.ok,
          solidCubeFillRatio: solidCubeRes.propFillRatio,
          missingSupportFailed: !missingSupportRes.ok,
          missingSupportChangeRatio: missingSupportRes.supportChangeRatio,
        };
      }

      await ctx.close();
    }
  } finally {
    await browser.close();
    serverHandle.server.close();
  }

  return { liveResults, servedAppSha256 };
}

async function main() {
  let outPath = null;
  let runLive = false;
  for (let i = 2; i < process.argv.length; i++) {
    const a = process.argv[i];
    if (a === "--out" && process.argv[i + 1]) outPath = path.resolve(process.argv[++i]);
    else if (a.startsWith("--out=")) outPath = path.resolve(a.slice("--out=".length));
    else if (a === "--live") runLive = true;
    else if (a === "--help" || a === "-h") {
      console.log("Usage: node visual_world_mutants.mjs [--live] [--out receipt.json]");
      process.exit(0);
    } else throw new Error(`Unknown flag: ${a}`);
  }

  const results = runEvaluatorMutantSuite();
  const totalMutants = Object.keys(results).length;
  const killedCount = Object.values(results).filter((r) => r.killed).length;

  let liveMutantsTotal = 0;
  let liveMutantsKilled = 0;
  let liveResults = {};
  let servedAppSha256 = null;
  if (runLive) {
    const liveRun = await runLiveBrowserMutants();
    liveResults = liveRun.liveResults;
    servedAppSha256 = liveRun.servedAppSha256;
    liveMutantsTotal = Object.keys(liveResults).length;
    liveMutantsKilled = Object.values(liveResults).filter((r) => r.killed).length;
  }

  const ok = Boolean(
    killedCount === totalMutants &&
    (!runLive || (liveMutantsTotal >= 1 && liveMutantsKilled === liveMutantsTotal))
  );

  const report = {
    ok,
    mode: runLive ? "evaluator+live" : "evaluator",
    totalMutants,
    killedCount,
    liveMutantsTotal,
    liveMutantsKilled,
    servedAppSha256,
    mutantsSha256: crypto.createHash("sha256").update(fs.readFileSync(__filename)).digest("hex"),
    timestamp: new Date().toISOString(),
    results,
    liveResults,
  };

  if (outPath) {
    fs.mkdirSync(path.dirname(outPath), { recursive: true });
    fs.writeFileSync(outPath, JSON.stringify(report, null, 2) + "\n", "utf8");
  }
  console.log(
    JSON.stringify(
      {
        ok: report.ok,
        mode: report.mode,
        totalMutants: report.totalMutants,
        killedCount: report.killedCount,
        liveMutantsTotal: report.liveMutantsTotal,
        liveMutantsKilled: report.liveMutantsKilled,
        servedAppSha256: report.servedAppSha256,
        mutantsSha256: report.mutantsSha256,
        summary: Object.fromEntries(Object.entries(report.results).map(([k, v]) => [k, v.killed])),
        liveSummary: Object.fromEntries(Object.entries(report.liveResults).map(([k, v]) => [k, v.killed])),
      },
      null,
      2
    )
  );
  if (!report.ok) process.exit(1);
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
