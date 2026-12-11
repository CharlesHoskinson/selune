#!/usr/bin/env node
/**
 * Jenevelle v4 Capture & Motion Review CLI (`SWB4-121..127`).
 *
 * Compiles and invokes the pure MoonBit `hoskinson/jenevelle/v4_review/js_export`
 * ESM module to evaluate motion metrics, generate deterministic HTML/SVG Read-mode
 * evidence surfaces (contact sheet, trail overlay, metric plots), audit semantic
 * accessibility, execute real positive + negative controls, and optionally invoke
 * N10's browser capture hook (`tools/jenevelle-v4-browser-qa/run-case.mjs`).
 */

import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { existsSync, mkdirSync, readFileSync, statSync, writeFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const REPO_ROOT = path.resolve(__dirname, "../..");
const MOON_MOD_ROOT = path.join(REPO_ROOT, "libs/jenevelle");
const DEFAULT_BRIEF_PATH = path.join(
  REPO_ROOT,
  "skills/jenevelle-v4/fixtures/shot-brief-01.json",
);
const DEFAULT_TARGET_DIR =
  process.env.V4_REVIEW_TARGET_DIR ||
  "/home/charl/.cache/ai-scratch/v4-build-worker-07";
const DEFAULT_OUT_DIR = path.join(__dirname, "out");
const DEFAULT_N10_HOOK = path.join(
  REPO_ROOT,
  "tools/jenevelle-v4-browser-qa/run-case.mjs",
);

const ALL_REQS = [
  "SWB4-121",
  "SWB4-122",
  "SWB4-123",
  "SWB4-124",
  "SWB4-125",
  "SWB4-126",
  "SWB4-127",
];

function sha256String(content) {
  return createHash("sha256").update(content, "utf8").digest("hex");
}

function sha256File(filePath) {
  return createHash("sha256").update(readFileSync(filePath)).digest("hex");
}

function parseArgs(argv) {
  const args = {
    command: argv[0] || "help",
    target: argv[1] || "",
    brief: DEFAULT_BRIEF_PATH,
    targetDir: DEFAULT_TARGET_DIR,
    outDir: DEFAULT_OUT_DIR,
    browserQaHook: DEFAULT_N10_HOOK,
    invokeBrowserHook: false,
    rebuild: false,
  };
  let i = args.command === "verify" ? 2 : 1;
  while (i < argv.length) {
    const a = argv[i];
    if (a === "--brief" && i + 1 < argv.length) {
      args.brief = path.resolve(argv[++i]);
    } else if (a === "--target-dir" && i + 1 < argv.length) {
      args.targetDir = path.resolve(argv[++i]);
    } else if (a === "--out-dir" && i + 1 < argv.length) {
      args.outDir = path.resolve(argv[++i]);
    } else if (a === "--browser-qa-hook" && i + 1 < argv.length) {
      args.browserQaHook = path.resolve(argv[++i]);
    } else if (a === "--invoke-browser-hook") {
      args.invokeBrowserHook = true;
    } else if (a === "--rebuild") {
      args.rebuild = true;
    } else {
      throw new Error(`Unknown CLI argument: ${a}`);
    }
    i += 1;
  }
  return args;
}

function newestSourceMtimeMs(dir) {
  let latest = 0;
  const entries = [
    "moon.pkg",
    "types.mbt",
    "predicates.mbt",
    "rational.mbt",
    "metrics.mbt",
    "workflow.mbt",
    "surface.mbt",
    "codec.mbt",
    "js_export/moon.pkg",
    "js_export/exports.mbt",
  ];
  for (const rel of entries) {
    const full = path.join(dir, rel);
    if (existsSync(full)) {
      const m = statSync(full).mtimeMs;
      if (m > latest) latest = m;
    }
  }
  return latest;
}

async function loadMoonBitReviewModule(targetDir, forceRebuild) {
  const jsBundlePath = path.join(
    targetDir,
    "js/debug/build/v4_review/js_export/js_export.js",
  );
  const srcRoot = path.join(MOON_MOD_ROOT, "v4_review");
  const needsBuild =
    forceRebuild ||
    !existsSync(jsBundlePath) ||
    statSync(jsBundlePath).mtimeMs < newestSourceMtimeMs(srcRoot);

  if (needsBuild) {
    mkdirSync(targetDir, { recursive: true });
    const moonBin = process.env.MOON_BIN || path.join(process.env.HOME || "", ".moon/bin/moon");
    const cmd = existsSync(moonBin) ? moonBin : "moon";
    execFileSync(
      cmd,
      [
        "build",
        "--frozen",
        "--deny-warn",
        "--target",
        "js",
        "--target-dir",
        targetDir,
        "v4_review/js_export",
      ],
      {
        cwd: MOON_MOD_ROOT,
        stdio: ["ignore", "pipe", "pipe"],
        env: {
          ...process.env,
          LC_ALL: "C",
          TZ: "UTC",
        },
      },
    );
  }
  if (!existsSync(jsBundlePath)) {
    throw new Error(`Compiled MoonBit JS bundle missing: ${jsBundlePath}`);
  }
  const modUrl = `${pathToFileURL(jsBundlePath).href}?t=${statSync(jsBundlePath).mtimeMs}`;
  const mod = await import(modUrl);
  return { mod, jsBundlePath };
}

function loadBriefJson(briefPath) {
  if (briefPath && existsSync(briefPath)) {
    const text = readFileSync(briefPath, "utf8");
    return {
      briefJson: text,
      briefPath,
      briefSha256: sha256String(text),
      loaded: true,
    };
  }
  return {
    briefJson: "",
    briefPath: briefPath || null,
    briefSha256: null,
    loaded: false,
  };
}

function writeArtifact(outDir, filename, content) {
  mkdirSync(outDir, { recursive: true });
  const fullPath = path.join(outDir, filename);
  writeFileSync(fullPath, content, "utf8");
  return {
    file: filename,
    path: fullPath,
    bytes: Buffer.byteLength(content, "utf8"),
    sha256: sha256String(content),
  };
}

function maybeRunBrowserHook(args, reportMidnightPath, reportVellumPath) {
  const hookExists = existsSync(args.browserQaHook);
  if (!args.invokeBrowserHook) {
    return {
      hook_path: args.browserQaHook,
      hook_available: hookExists,
      invoked: false,
      verdict: "unsupported",
      note: hookExists
        ? "N10 browser QA hook detected; pass --invoke-browser-hook to capture browser PNGs."
        : "N10 browser QA hook not invoked (optional cross-lane hook).",
    };
  }
  if (!hookExists) {
    return {
      hook_path: args.browserQaHook,
      hook_available: false,
      invoked: false,
      verdict: "unsupported",
      note: "Requested N10 browser QA hook path does not exist on disk.",
    };
  }
  try {
    const out = execFileSync(
      process.execPath,
      [
        args.browserQaHook,
        "--surface",
        reportMidnightPath,
        "--surface-vellum",
        reportVellumPath,
      ],
      {
        cwd: REPO_ROOT,
        encoding: "utf8",
        timeout: 120000,
      },
    );
    return {
      hook_path: args.browserQaHook,
      hook_available: true,
      invoked: true,
      verdict: "passed",
      stdout_excerpt: out.slice(0, 400),
    };
  } catch (err) {
    return {
      hook_path: args.browserQaHook,
      hook_available: true,
      invoked: true,
      verdict: "tool-error",
      error: String(err.message || err),
    };
  }
}

async function cmdGenerate(args) {
  const { mod, jsBundlePath } = await loadMoonBitReviewModule(
    args.targetDir,
    args.rebuild,
  );
  const brief = loadBriefJson(args.brief);
  const bundleStr = mod.js_run_canonical_review_json(brief.briefJson);
  const bundle = JSON.parse(bundleStr);

  const contactMidnight = mod.js_render_contact_sheet_svg(brief.briefJson, "midnight");
  const contactVellum = mod.js_render_contact_sheet_svg(brief.briefJson, "vellum");
  const trailMidnight = mod.js_render_trail_overlay_svg(brief.briefJson, "midnight");
  const trailVellum = mod.js_render_trail_overlay_svg(brief.briefJson, "vellum");
  const plotsMidnight = mod.js_render_metric_plots_svg(brief.briefJson, "midnight");
  const plotsVellum = mod.js_render_metric_plots_svg(brief.briefJson, "vellum");
  const htmlMidnight = mod.js_render_report_html(brief.briefJson, "midnight");
  const htmlVellum = mod.js_render_report_html(brief.briefJson, "vellum");

  const auditMidnight = JSON.parse(mod.js_audit_surface_json(htmlMidnight));
  const auditVellum = JSON.parse(mod.js_audit_surface_json(htmlVellum));

  const artifacts = [
    writeArtifact(args.outDir, "review-bundle.json", `${JSON.stringify(bundle, null, 2)}\n`),
    writeArtifact(args.outDir, "contact-sheet-midnight.svg", `${contactMidnight}\n`),
    writeArtifact(args.outDir, "contact-sheet-vellum.svg", `${contactVellum}\n`),
    writeArtifact(args.outDir, "trail-overlay-midnight.svg", `${trailMidnight}\n`),
    writeArtifact(args.outDir, "trail-overlay-vellum.svg", `${trailVellum}\n`),
    writeArtifact(args.outDir, "metric-plots-midnight.svg", `${plotsMidnight}\n`),
    writeArtifact(args.outDir, "metric-plots-vellum.svg", `${plotsVellum}\n`),
    writeArtifact(args.outDir, "report-midnight.html", htmlMidnight),
    writeArtifact(args.outDir, "report-vellum.html", htmlVellum),
  ];

  const hookRecord = maybeRunBrowserHook(
    args,
    path.join(args.outDir, "report-midnight.html"),
    path.join(args.outDir, "report-vellum.html"),
  );

  const overallOk =
    bundle.verdict === "passed" &&
    auditMidnight.verdict === "passed" &&
    auditVellum.verdict === "passed";

  const manifest = {
    schema_version: "jenevelle-v4-review-surface-manifest/1.0.0",
    verdict: overallOk ? "passed" : "failed",
    moonbit_js_bundle: jsBundlePath,
    moonbit_js_bundle_sha256: sha256File(jsBundlePath),
    shot_brief_path: brief.briefPath,
    shot_brief_loaded: brief.loaded,
    shot_brief_sha256: brief.briefSha256,
    scene_revision: bundle.metrics?.scene_revision || null,
    clip_id: bundle.metrics?.clip_id || null,
    stage: bundle.stage || null,
    has_valid_final_approval: Boolean(bundle.has_valid_final_approval),
    intervention_count: bundle.intervention_count ?? null,
    surface_audits: {
      midnight: auditMidnight,
      vellum: auditVellum,
    },
    browser_capture_hook: hookRecord,
    artifacts,
  };
  writeArtifact(args.outDir, "surface-manifest.json", `${JSON.stringify(manifest, null, 2)}\n`);
  process.stdout.write(`${JSON.stringify(manifest, null, 2)}\n`);
  process.exit(overallOk ? 0 : 1);
}

async function cmdVerify(args) {
  const reqId = args.target;
  const targets = reqId === "all" ? ALL_REQS : [reqId];
  for (const t of targets) {
    if (!ALL_REQS.includes(t)) {
      process.stderr.write(`Unknown requirement ID for motion-review-and-capture: ${t}\n`);
      process.exit(64);
    }
  }

  const { mod, jsBundlePath } = await loadMoonBitReviewModule(
    args.targetDir,
    args.rebuild,
  );
  const brief = loadBriefJson(args.brief);
  const results = [];
  let allPassed = true;

  for (const r of targets) {
    const res = JSON.parse(mod.js_verify_requirement_json(r, brief.briefJson));
    // Extra CLI-level artifact checks for SWB4-122 and SWB4-125 on real emitted SVG/HTML files.
    if (r === "SWB4-122") {
      const contactSvg = mod.js_render_contact_sheet_svg(brief.briefJson, "midnight");
      const trailSvg = mod.js_render_trail_overlay_svg(brief.briefJson, "midnight");
      const plotsSvg = mod.js_render_metric_plots_svg(brief.briefJson, "midnight");
      const svgOk =
        contactSvg.startsWith("<svg ") &&
        contactSvg.includes("<title>Contact Sheet:") &&
        trailSvg.startsWith("<svg ") &&
        trailSvg.includes("Trail Overlay") &&
        plotsSvg.startsWith("<svg ") &&
        plotsSvg.includes("Motion Metric Traces");
      res.cli_svg_artifacts_ok = svgOk;
      if (!svgOk) {
        res.verdict = "failed";
        res.positive_control_passed = false;
      }
    }
    if (r === "SWB4-125") {
      const htmlM = mod.js_render_report_html(brief.briefJson, "midnight");
      const htmlV = mod.js_render_report_html(brief.briefJson, "vellum");
      const auditM = JSON.parse(mod.js_audit_surface_json(htmlM));
      const auditV = JSON.parse(mod.js_audit_surface_json(htmlV));
      const scriptMutant = JSON.parse(
        mod.js_audit_surface_json(`${htmlM}<script>alert(1)</script>`),
      );
      const canvasMutant = JSON.parse(
        mod.js_audit_surface_json(
          "<!DOCTYPE html><html><body><main data-surface-mode=\"read\"><h1>x</h1><canvas></canvas></main></body></html>",
        ),
      );
      const surfaceOk =
        auditM.verdict === "passed" &&
        auditV.verdict === "passed" &&
        scriptMutant.verdict === "failed" &&
        canvasMutant.verdict === "failed" &&
        !htmlM.includes("<script") &&
        !htmlM.includes("<canvas");
      res.cli_surface_audit_ok = surfaceOk;
      if (!surfaceOk) {
        res.verdict = "failed";
        res.negative_control_passed = false;
      }
    }
    if (
      res.verdict !== "passed" ||
      res.positive_control_passed !== true ||
      res.negative_control_passed !== true
    ) {
      allPassed = false;
    }
    results.push(res);
  }

  const output = {
    tool: "tools/jenevelle-v4-review/review-cli.mjs",
    verdict: allPassed ? "passed" : "failed",
    moonbit_js_bundle: jsBundlePath,
    shot_brief_loaded: brief.loaded,
    shot_brief_sha256: brief.briefSha256,
    results,
  };
  process.stdout.write(`${JSON.stringify(output, null, 2)}\n`);
  process.exit(allPassed ? 0 : 1);
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  if (args.command === "generate") {
    await cmdGenerate(args);
  } else if (args.command === "verify") {
    await cmdVerify(args);
  } else {
    process.stdout.write(
      [
        "Usage:",
        "  node tools/jenevelle-v4-review/review-cli.mjs generate [--brief PATH] [--out-dir DIR] [--target-dir DIR] [--browser-qa-hook PATH] [--invoke-browser-hook] [--rebuild]",
        "  node tools/jenevelle-v4-review/review-cli.mjs verify <SWB4-121..127|all> [--brief PATH] [--target-dir DIR] [--rebuild]",
      ].join("\n") + "\n",
    );
    process.exit(args.command === "help" || args.command === "--help" ? 0 : 64);
  }
}

main().catch((err) => {
  process.stderr.write(`review-cli error: ${err?.stack || err}\n`);
  process.exit(1);
});
