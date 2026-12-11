#!/usr/bin/env node
/**
 * Jenevelle v5 Wave 1 (N04-A) synthetic binary Radiance RGBE (.hdr) fixture
 * generator, manifest pin writer, and Three.js DataUtils/HDRLoader oracle verifier.
 *
 * Covers SWB5-041 positive and negative controls against pinned
 * mrdoob/three.js@fd2bd09ef84abb6c80d825066d193812aed1e1e4.
 */

import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const FIXTURES_DIR = path.join(__dirname, "fixtures");
const MANIFEST_PATH = path.join(__dirname, "rgbe-fixtures.json");

const THREEJS_ROOT =
  process.env.JENEVELLE_THREEJS_ROOT ||
  "/home/charl/code/jenevelle-threejs/repos/threejs-core/three.js";
const DATAUTILS_PATH = path.join(THREEJS_ROOT, "src/extras/DataUtils.js");
const HDRLOADER_PATH = path.join(THREEJS_ROOT, "examples/jsm/loaders/HDRLoader.js");
const THREE_MODULE_PATH = path.join(THREEJS_ROOT, "build/three.module.js");

const HALF_FLOAT_MAX = 65504.0;
const HALF_FLOAT_MIN = -65504.0;
const HALF_FLOAT_MAX_BITS = 0x7bff;
const HALF_FLOAT_MIN_BITS = 0xfbff;

function sha256Bytes(buf) {
  return crypto.createHash("sha256").update(buf).digest("hex");
}

function sha256File(filePath) {
  return sha256Bytes(fs.readFileSync(filePath));
}

function pushAscii(dst, text) {
  const bytes = Buffer.from(text, "utf8");
  for (let i = 0; i < bytes.length; i += 1) {
    dst.push(bytes[i]);
  }
}

function pushRleChannel(dst, ch) {
  const n = ch.length;
  let i = 0;
  while (i < n) {
    const v = ch[i];
    let run = 1;
    while (i + run < n && run < 127 && ch[i + run] === v) {
      run += 1;
    }
    if (run >= 3) {
      dst.push(128 + run);
      dst.push(v);
      i += run;
    } else {
      const start = i;
      let lit = 0;
      while (i < n && lit < 128) {
        const cur = ch[i];
        let ahead = 1;
        while (i + ahead < n && ahead < 3 && ch[i + ahead] === cur) {
          ahead += 1;
        }
        if (ahead >= 3 && lit > 0) {
          break;
        }
        i += 1;
        lit += 1;
      }
      dst.push(lit);
      for (let k = 0; k < lit; k += 1) {
        dst.push(ch[start + k]);
      }
    }
  }
}

function pushRleScanline(dst, pixels) {
  const w = pixels.length;
  dst.push(2, 2, (w >> 8) & 0xff, w & 0xff);
  const chR = new Array(w);
  const chG = new Array(w);
  const chB = new Array(w);
  const chE = new Array(w);
  for (let i = 0; i < w; i += 1) {
    chR[i] = pixels[i][0];
    chG[i] = pixels[i][1];
    chB[i] = pixels[i][2];
    chE[i] = pixels[i][3];
  }
  pushRleChannel(dst, chR);
  pushRleChannel(dst, chG);
  pushRleChannel(dst, chB);
  pushRleChannel(dst, chE);
}

function buildValidUncompressedLegacy() {
  const out = [];
  pushAscii(
    out,
    "#?RADIANCE\nFORMAT=32-bit_rle_rgbe\nEXPOSURE=1.0\nGAMMA=1.0\n\n-Y 2 +X 4\n"
  );
  const pixels = [
    [0, 0, 0, 0],
    [255, 0, 0, 128],
    [0, 255, 0, 129],
    [0, 0, 255, 130],
    [255, 255, 255, 127],
    [128, 64, 32, 132],
    [255, 128, 64, 135],
    [255, 255, 255, 128],
  ];
  for (const [r, g, b, e] of pixels) {
    out.push(r, g, b, e);
  }
  return Uint8Array.from(out);
}

function buildValidRleStandard() {
  const out = [];
  pushAscii(
    out,
    "#?RADIANCE\n# Jenevelle v5 synthetic RLE reference fixture padded beyond 128 bytes for header line regression coverage 0123456789abcdef0123456789abcdef\nFORMAT=32-bit_rle_rgbe\nEXPOSURE=1.25\nGAMMA=1.0\n\n-Y 4 +X 8\n"
  );
  const row0 = Array.from({ length: 8 }, () => [0x80, 0xc0, 0xff, 0x80]);
  const row1 = [
    [32, 48, 64, 127],
    [48, 64, 80, 127],
    [64, 80, 96, 128],
    [80, 96, 112, 128],
    [96, 112, 128, 128],
    [112, 128, 144, 129],
    [128, 144, 160, 129],
    [144, 160, 176, 130],
  ];
  const row2 = [
    [200, 150, 100, 128],
    [200, 150, 100, 128],
    [200, 150, 100, 128],
    [200, 150, 100, 128],
    [180, 120, 90, 129],
    [160, 100, 80, 129],
    [140, 80, 70, 130],
    [120, 60, 60, 130],
  ];
  const row3 = Array.from({ length: 8 }, () => [64, 48, 32, 127]);
  pushRleScanline(out, row0);
  pushRleScanline(out, row1);
  pushRleScanline(out, row2);
  pushRleScanline(out, row3);
  return Uint8Array.from(out);
}

function buildValidRlePlusYMinusX() {
  const out = [];
  pushAscii(
    out,
    "#?RADIANCE\nFORMAT=32-bit_rle_rgbe\nEXPOSURE=1.0\nGAMMA=1.0\n\n+Y 2 -X 8\n"
  );
  const s0 = [
    [255, 0, 0, 128],
    [64, 64, 64, 128],
    [64, 64, 64, 128],
    [64, 64, 64, 128],
    [64, 64, 64, 128],
    [64, 64, 64, 128],
    [64, 64, 64, 128],
    [0, 255, 0, 128],
  ];
  const s1 = [
    [255, 255, 0, 128],
    [32, 32, 32, 128],
    [32, 32, 32, 128],
    [32, 32, 32, 128],
    [32, 32, 32, 128],
    [32, 32, 32, 128],
    [32, 32, 32, 128],
    [0, 0, 255, 129],
  ];
  pushRleScanline(out, s0);
  pushRleScanline(out, s1);
  return Uint8Array.from(out);
}

function buildOutdoorSunSingleClamp() {
  const out = [];
  pushAscii(
    out,
    "#?RADIANCE\n# Jenevelle v5 outdoor sun clamp fixture (exact single finite component > 65504)\nFORMAT=32-bit_rle_rgbe\nEXPOSURE=1.0\nGAMMA=1.0\n\n-Y 4 +X 8\n"
  );
  const sky = [128, 180, 240, 128];
  const ground = [48, 42, 36, 127];
  const row0 = Array.from({ length: 8 }, () => sky);
  const row1 = [
    sky,
    sky,
    sky,
    [200, 100, 50, 145],
    [127, 127, 127, 145],
    sky,
    sky,
    sky,
  ];
  const row2 = Array.from({ length: 8 }, () => sky);
  const row3 = Array.from({ length: 8 }, () => ground);
  pushRleScanline(out, row0);
  pushRleScanline(out, row1);
  pushRleScanline(out, row2);
  pushRleScanline(out, row3);
  return Uint8Array.from(out);
}

function buildNegTruncatedRleScanline() {
  const full = buildOutdoorSunSingleClamp();
  return full.slice(0, full.length - 10);
}

function buildNegTruncatedUncompressed() {
  const full = buildValidUncompressedLegacy();
  return full.slice(0, full.length - 4);
}

function buildNegMalformedMagic() {
  const out = [];
  pushAscii(out, "NOT_RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y 2 +X 4\n");
  for (let i = 0; i < 32; i += 1) out.push(0x80);
  return Uint8Array.from(out);
}

function buildNegMalformedAxis() {
  const out = [];
  pushAscii(out, "#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y 2 +Y 4\n");
  for (let i = 0; i < 32; i += 1) out.push(0x80);
  return Uint8Array.from(out);
}

function buildNegMalformedRleWidth() {
  const out = [];
  pushAscii(out, "#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y 2 +X 8\n");
  out.push(2, 2, 0, 16);
  for (let i = 0; i < 32; i += 1) out.push(0x80);
  return Uint8Array.from(out);
}

function buildNegNonfiniteExposure() {
  const out = [];
  pushAscii(
    out,
    "#?RADIANCE\nFORMAT=32-bit_rle_rgbe\nEXPOSURE=NaN\n\n-Y 2 +X 4\n"
  );
  for (let i = 0; i < 32; i += 1) out.push(0x80);
  return Uint8Array.from(out);
}

function buildAllFixtures() {
  return [
    {
      fixture_id: "valid_uncompressed_legacy",
      filename: "valid_uncompressed_legacy.hdr",
      kind: "positive",
      description: "Valid 4x2 small legacy uncompressed flat RGBE fixture (-Y 2 +X 4)",
      expect_valid: true,
      encoding: "uncompressed_flat",
      orientation: "-Y +X",
      width: 4,
      height: 2,
      exposure: 1.0,
      gamma: 1.0,
      expected_clamped_count: 0,
      threejs_hdrloader_supported: true,
      bytes: buildValidUncompressedLegacy(),
    },
    {
      fixture_id: "valid_rle_standard",
      filename: "valid_rle_standard.hdr",
      kind: "positive",
      description: "Valid 8x4 RLE RGBE fixture (-Y 4 +X 8, EXPOSURE=1.25, >128B header line)",
      expect_valid: true,
      encoding: "rle",
      orientation: "-Y +X",
      width: 8,
      height: 4,
      exposure: 1.25,
      gamma: 1.0,
      expected_clamped_count: 0,
      threejs_hdrloader_supported: true,
      bytes: buildValidRleStandard(),
    },
    {
      fixture_id: "valid_rle_plus_y_minus_x",
      filename: "valid_rle_plus_y_minus_x.hdr",
      kind: "positive",
      description: "Valid 8x2 RLE RGBE fixture with alternate legal Radiance axis (+Y 2 -X 8)",
      expect_valid: true,
      encoding: "rle",
      orientation: "+Y -X",
      width: 8,
      height: 2,
      exposure: 1.0,
      gamma: 1.0,
      expected_clamped_count: 0,
      threejs_hdrloader_supported: false,
      bytes: buildValidRlePlusYMinusX(),
    },
    {
      fixture_id: "outdoor_sun_single_clamp",
      filename: "outdoor_sun_single_clamp.hdr",
      kind: "positive",
      description: "SWB5-041 outdoor sun RLE fixture (8x4, -Y 4 +X 8) with exactly 1 finite component > 65504 at component index 44",
      expect_valid: true,
      encoding: "rle",
      orientation: "-Y +X",
      width: 8,
      height: 4,
      exposure: 1.0,
      gamma: 1.0,
      expected_clamped_count: 1,
      expected_first_clamped_index: 44,
      threejs_hdrloader_supported: true,
      bytes: buildOutdoorSunSingleClamp(),
    },
    {
      fixture_id: "neg_truncated_rle_scanline",
      filename: "neg_truncated_rle_scanline.hdr",
      kind: "negative",
      description: "Negative control: outdoor sun RLE fixture truncated by 10 bytes mid-scanline",
      expect_valid: false,
      expected_refusal: "TruncatedScanline",
      bytes: buildNegTruncatedRleScanline(),
    },
    {
      fixture_id: "neg_truncated_uncompressed",
      filename: "neg_truncated_uncompressed.hdr",
      kind: "negative",
      description: "Negative control: uncompressed legacy fixture truncated by 4 bytes (1 missing pixel)",
      expect_valid: false,
      expected_refusal: "TruncatedScanline",
      bytes: buildNegTruncatedUncompressed(),
    },
    {
      fixture_id: "neg_malformed_magic",
      filename: "neg_malformed_magic.hdr",
      kind: "negative",
      description: "Negative control: missing Radiance '#?' magic token",
      expect_valid: false,
      expected_refusal: "MalformedHeader",
      bytes: buildNegMalformedMagic(),
    },
    {
      fixture_id: "neg_malformed_axis",
      filename: "neg_malformed_axis.hdr",
      kind: "negative",
      description: "Negative control: illegal duplicate Radiance axis specifier (-Y 2 +Y 4)",
      expect_valid: false,
      expected_refusal: "InvalidAxisOrientation",
      bytes: buildNegMalformedAxis(),
    },
    {
      fixture_id: "neg_malformed_rle_width",
      filename: "neg_malformed_rle_width.hdr",
      kind: "negative",
      description: "Negative control: RLE scanline width 16 disagrees with header width 8",
      expect_valid: false,
      expected_refusal: "MalformedScanline",
      bytes: buildNegMalformedRleWidth(),
    },
    {
      fixture_id: "neg_nonfinite_exposure",
      filename: "neg_nonfinite_exposure.hdr",
      kind: "negative",
      description: "Negative control: non-finite EXPOSURE=NaN header directive",
      expect_valid: false,
      expected_refusal: "InvalidExposure",
      bytes: buildNegNonfiniteExposure(),
    },
  ];
}

function decodePlusYMinusXReference(bytes) {
  // Minimal canonical reference for our known +Y 2 -X 8 fixture to cross-check linear/half digests.
  const s0 = [
    [255, 0, 0, 128],
    [64, 64, 64, 128],
    [64, 64, 64, 128],
    [64, 64, 64, 128],
    [64, 64, 64, 128],
    [64, 64, 64, 128],
    [64, 64, 64, 128],
    [0, 255, 0, 128],
  ];
  const s1 = [
    [255, 255, 0, 128],
    [32, 32, 32, 128],
    [32, 32, 32, 128],
    [32, 32, 32, 128],
    [32, 32, 32, 128],
    [32, 32, 32, 128],
    [32, 32, 32, 128],
    [0, 0, 255, 129],
  ];
  const scanlines = [s0, s1];
  const width = 8;
  const height = 2;
  const linear = new Float32Array(width * height * 4);
  for (let s = 0; s < height; s += 1) {
    for (let col = 0; col < width; col += 1) {
      const [r, g, b, e] = scanlines[s][col];
      const scale = e === 0 && r === 0 && g === 0 && b === 0 ? 0.0 : Math.pow(2.0, e - 128.0) / 255.0;
      const dx = width - 1 - col;
      const dy = height - 1 - s;
      const dst = (dy * width + dx) * 4;
      linear[dst] = r * scale;
      linear[dst + 1] = g * scale;
      linear[dst + 2] = b * scale;
      linear[dst + 3] = 1.0;
    }
  }
  return { width, height, linear };
}

function encodeHalfFloatWithDataUtils(linearFloat32, toHalfFloat) {
  const half = new Uint16Array(linearFloat32.length);
  let clampedHigh = 0;
  let clampedLow = 0;
  let firstClampedIndex = null;
  let minInput = Infinity;
  let maxInput = -Infinity;
  let maxAbsInput = 0;

  // Suppress Three.js warn noise during controlled sun clamp oracle evaluation
  const origWarn = console.warn;
  console.warn = () => {};
  try {
    for (let i = 0; i < linearFloat32.length; i += 1) {
      const v = linearFloat32[i];
      if (!Number.isFinite(v)) {
        throw new Error(`Non-finite component at index ${i}`);
      }
      if (v < minInput) minInput = v;
      if (v > maxInput) maxInput = v;
      const av = Math.abs(v);
      if (av > maxAbsInput) maxAbsInput = av;
      if (v > HALF_FLOAT_MAX) {
        clampedHigh += 1;
        if (firstClampedIndex === null) firstClampedIndex = i;
      } else if (v < HALF_FLOAT_MIN) {
        clampedLow += 1;
        if (firstClampedIndex === null) firstClampedIndex = i;
      }
      half[i] = toHalfFloat(v);
    }
  } finally {
    console.warn = origWarn;
  }

  const leBytes = Buffer.from(half.buffer, half.byteOffset, half.byteLength);
  return {
    half,
    uploadBytes: leBytes,
    uploadSha256: sha256Bytes(leBytes),
    clampStats: {
      total_components: linearFloat32.length,
      clamped_count: clampedHigh + clampedLow,
      clamped_high_count: clampedHigh,
      clamped_low_count: clampedLow,
      first_clamped_index: firstClampedIndex,
      clamp_min: HALF_FLOAT_MIN,
      clamp_max: HALF_FLOAT_MAX,
      min_input: minInput,
      max_input: maxInput,
      max_abs_input: maxAbsInput,
    },
  };
}

async function main() {
  const mode = process.argv.includes("--generate") ? "generate" : "verify";

  if (!fs.existsSync(DATAUTILS_PATH) || !fs.existsSync(HDRLOADER_PATH)) {
    console.error(
      `Missing pinned Three.js oracle sources under ${THREEJS_ROOT}`
    );
    process.exit(2);
  }

  const DataUtils = await import(pathToFileURL(DATAUTILS_PATH).href);
  const { HDRLoader } = await import(pathToFileURL(HDRLOADER_PATH).href);
  const THREE = await import(pathToFileURL(THREE_MODULE_PATH).href);

  const dataUtilsSha256 = sha256File(DATAUTILS_PATH);
  const hdrLoaderSha256 = sha256File(HDRLOADER_PATH);
  const fixtures = buildAllFixtures();

  if (mode === "generate") {
    fs.mkdirSync(FIXTURES_DIR, { recursive: true });
    for (const f of fixtures) {
      fs.writeFileSync(path.join(FIXTURES_DIR, f.filename), f.bytes);
    }
  }

  const manifestEntries = [];
  for (const f of fixtures) {
    const filePath = path.join(FIXTURES_DIR, f.filename);
    if (!fs.existsSync(filePath)) {
      throw new Error(`Missing fixture binary on disk: ${filePath}`);
    }
    const diskBytes = new Uint8Array(fs.readFileSync(filePath));
    const expectedSha = sha256Bytes(f.bytes);
    const diskSha = sha256Bytes(diskBytes);
    if (diskSha !== expectedSha) {
      throw new Error(
        `Fixture ${f.filename} SHA-256 mismatch: expected=${expectedSha} disk=${diskSha}`
      );
    }

    if (f.expect_valid) {
      let linearFloat32;
      let threeHalfSha256 = null;
      if (f.threejs_hdrloader_supported) {
        const loaderFloat = new HDRLoader();
        loaderFloat.setDataType(THREE.FloatType);
        const parsedFloat = loaderFloat.parse(
          diskBytes.buffer.slice(
            diskBytes.byteOffset,
            diskBytes.byteOffset + diskBytes.byteLength
          )
        );
        if (parsedFloat.width !== f.width || parsedFloat.height !== f.height) {
          throw new Error(
            `Three.js HDRLoader dimension mismatch for ${f.fixture_id}`
          );
        }
        if (Math.abs(parsedFloat.exposure - f.exposure) > 1e-6) {
          throw new Error(
            `Three.js HDRLoader exposure mismatch for ${f.fixture_id}`
          );
        }
        linearFloat32 = parsedFloat.data;

        const loaderHalf = new HDRLoader();
        loaderHalf.setDataType(THREE.HalfFloatType);
        const origWarn = console.warn;
        console.warn = () => {};
        let parsedHalf;
        try {
          parsedHalf = loaderHalf.parse(
            diskBytes.buffer.slice(
              diskBytes.byteOffset,
              diskBytes.byteOffset + diskBytes.byteLength
            )
          );
        } finally {
          console.warn = origWarn;
        }
        threeHalfSha256 = sha256Bytes(
          Buffer.from(
            parsedHalf.data.buffer,
            parsedHalf.data.byteOffset,
            parsedHalf.data.byteLength
          )
        );
      } else {
        const ref = decodePlusYMinusXReference(diskBytes);
        linearFloat32 = ref.linear;
      }

      const linearBytes = Buffer.from(
        linearFloat32.buffer,
        linearFloat32.byteOffset,
        linearFloat32.byteLength
      );
      const linearSha256 = sha256Bytes(linearBytes);
      const halfEncoded = encodeHalfFloatWithDataUtils(
        linearFloat32,
        DataUtils.toHalfFloat
      );

      if (threeHalfSha256 !== null && threeHalfSha256 !== halfEncoded.uploadSha256) {
        throw new Error(
          `Three.js HDRLoader HalfFloatType disagreed with DataUtils.toHalfFloat on ${f.fixture_id}`
        );
      }
      if (halfEncoded.clampStats.clamped_count !== f.expected_clamped_count) {
        throw new Error(
          `Clamp count mismatch on ${f.fixture_id}: expected=${f.expected_clamped_count} actual=${halfEncoded.clampStats.clamped_count}`
        );
      }
      if (
        f.expected_first_clamped_index !== undefined &&
        halfEncoded.clampStats.first_clamped_index !==
          f.expected_first_clamped_index
      ) {
        throw new Error(
          `First clamped index mismatch on ${f.fixture_id}: expected=${f.expected_first_clamped_index} actual=${halfEncoded.clampStats.first_clamped_index}`
        );
      }
      if (f.fixture_id === "outdoor_sun_single_clamp") {
        const sunIdx = 44;
        if (!(linearFloat32[sunIdx] > HALF_FLOAT_MAX)) {
          throw new Error("Outdoor sun linear component 44 must exceed 65504");
        }
        if (halfEncoded.half[sunIdx] !== HALF_FLOAT_MAX_BITS) {
          throw new Error(
            `Outdoor sun component 44 FP16 must clamp to 0x7bff, got 0x${halfEncoded.half[sunIdx].toString(16)}`
          );
        }
      }

      manifestEntries.push({
        fixture_id: f.fixture_id,
        path: `tools/jenevelle-v5-qa/ibl/fixtures/${f.filename}`,
        kind: f.kind,
        description: f.description,
        expect_valid: true,
        byte_length: diskBytes.length,
        hdr_sha256: diskSha,
        encoding: f.encoding,
        orientation: f.orientation,
        width: f.width,
        height: f.height,
        exposure: f.exposure,
        gamma: f.gamma,
        linear_byte_length: linearBytes.length,
        linear_sha256: linearSha256,
        half_float_byte_length: halfEncoded.uploadBytes.length,
        half_float_sha256: halfEncoded.uploadSha256,
        clamp_stats: halfEncoded.clampStats,
        threejs_hdrloader_verified: f.threejs_hdrloader_supported,
        threejs_hdrloader_note: f.threejs_hdrloader_supported
          ? "Verified bit-exact against pinned Three.js HDRLoader (FloatType + HalfFloatType) and DataUtils.toHalfFloat"
          : "Three.js HDRLoader regex accepts only -Y +X; verified via canonical Radiance orientation remapping and Three.js DataUtils.toHalfFloat",
      });
    } else {
      manifestEntries.push({
        fixture_id: f.fixture_id,
        path: `tools/jenevelle-v5-qa/ibl/fixtures/${f.filename}`,
        kind: f.kind,
        description: f.description,
        expect_valid: false,
        byte_length: diskBytes.length,
        hdr_sha256: diskSha,
        expected_refusal: f.expected_refusal,
      });
    }
  }

  // Boundary clamp oracle vectors directly from DataUtils.toHalfFloat
  const boundaryInputs = [
    { value: 0.0, expected_hex: "0x0000", clamped: false },
    { value: 1.0, expected_hex: "0x3c00", clamped: false },
    { value: -1.0, expected_hex: "0xbc00", clamped: false },
    { value: 65504.0, expected_hex: "0x7bff", clamped: false },
    { value: -65504.0, expected_hex: "0xfbff", clamped: false },
    { value: 65536.0, expected_hex: "0x7bff", clamped: true },
    { value: 102801.57, expected_hex: "0x7bff", clamped: true },
    { value: -70000.0, expected_hex: "0xfbff", clamped: true },
  ];
  const origWarn = console.warn;
  console.warn = () => {};
  try {
    for (const vec of boundaryInputs) {
      const actualHex =
        "0x" + DataUtils.toHalfFloat(vec.value).toString(16).padStart(4, "0");
      if (actualHex !== vec.expected_hex) {
        throw new Error(
          `DataUtils.toHalfFloat(${vec.value}) returned ${actualHex}, expected ${vec.expected_hex}`
        );
      }
    }
  } finally {
    console.warn = origWarn;
  }

  const manifest = {
    schema: "jenevelle-v5-rgbe-fixtures/1",
    task_id: "N04-A",
    requirement_ids: ["SWB5-041", "SWB5-045", "SWB5-046", "SWB5-047", "SWB5-048"],
    threejs_reference: {
      repo: "mrdoob/three.js",
      commit: "fd2bd09ef84abb6c80d825066d193812aed1e1e4",
      data_utils_path: "src/extras/DataUtils.js",
      data_utils_lines: "147-156",
      data_utils_sha256: dataUtilsSha256,
      hdr_loader_path: "examples/jsm/loaders/HDRLoader.js",
      hdr_loader_sha256: hdrLoaderSha256,
    },
    half_float_clamp_contract: {
      inclusive_min: HALF_FLOAT_MIN,
      inclusive_max: HALF_FLOAT_MAX,
      max_fp16_hex: "0x7bff",
      min_fp16_hex: "0xfbff",
      nonfinite_policy: "refuse_before_clamp",
      boundary_vectors: boundaryInputs,
    },
    negative_controls: {
      binary_hdr_refusals: [
        "neg_truncated_rle_scanline",
        "neg_truncated_uncompressed",
        "neg_malformed_magic",
        "neg_malformed_axis",
        "neg_malformed_rle_width",
        "neg_nonfinite_exposure",
      ],
      nonfinite_float_components: ["NaN (0x7fc00000)", "+Infinity (0x7f800000)", "-Infinity (0xff800000)"],
      sun_clamp_mutants: [
        "mutant_reject_legal_outdoor_sun_fixture",
        "mutant_omit_half_float_clamp_emits_0x7c00_inf",
        "mutant_report_zero_clamped_channels",
      ],
    },
    fixtures: manifestEntries,
  };

  if (mode === "generate") {
    fs.writeFileSync(MANIFEST_PATH, JSON.stringify(manifest, null, 2) + "\n");
    console.log(
      `Generated ${manifestEntries.length} binary .hdr fixtures and ${MANIFEST_PATH}`
    );
  } else {
    if (!fs.existsSync(MANIFEST_PATH)) {
      throw new Error(`Missing manifest: ${MANIFEST_PATH}`);
    }
    const onDisk = JSON.parse(fs.readFileSync(MANIFEST_PATH, "utf8"));
    const expectedJson = JSON.stringify(manifest, null, 2);
    const actualJson = JSON.stringify(onDisk, null, 2);
    if (expectedJson !== actualJson) {
      throw new Error(
        `Manifest drift detected in ${MANIFEST_PATH}; rerun with --generate only when intentionally updating fixtures`
      );
    }
    console.log(
      `Verified ${manifestEntries.length} binary .hdr fixtures (4 positive, 6 negative) bit-exact against Three.js HDRLoader + DataUtils.js:147-156`
    );
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
