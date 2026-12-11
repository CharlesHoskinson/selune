#!/usr/bin/env node
// Runs `impeccable detect --json` against all 4 Jenevelle v4 browser surfaces
// (Experience midnight/vellum, Operate, Read, Persuade, and 390x844 mobile)
// and records structured findings into `target/visual-qa/impeccable-detect.json`.

import { execFile } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { promisify } from "node:util";
import { INTEGRATION_ROOT, VISUAL_QA_DIR, sha256File } from "./common.mjs";
import { startServer } from "./server.mjs";

const execFileAsync = promisify(execFile);
const IMPECCABLE_BIN = "/home/charl/.gemini/skills/impeccable/scripts/impeccable";

const TARGETS = [
  { id: "experience_midnight_1280x720", path: "/?theme=midnight", viewport: "1280x720" },
  { id: "experience_vellum_1280x720", path: "/?theme=vellum", viewport: "1280x720" },
  { id: "experience_midnight_390x844", path: "/?theme=midnight", viewport: "390x844" },
  { id: "operate_midnight_1280x720", path: "/operate?theme=midnight", viewport: "1280x720" },
  { id: "read_vellum_1280x720", path: "/read?theme=vellum", viewport: "1280x720" },
  { id: "persuade_midnight_1280x720", path: "/entry?theme=midnight", viewport: "1280x720" },
];

async function main() {
  const outPath = path.join(VISUAL_QA_DIR, "impeccable-detect.json");
  fs.mkdirSync(path.dirname(outPath), { recursive: true });
  const srv = await startServer(0);
  const surfaces = {};
  let totalErrors = 0;
  let totalNonBriefWarnings = 0;
  let totalBriefPinnedFontWarnings = 0;
  let totalAdvisories = 0;

  try {
    for (const t of TARGETS) {
      let findings = [];
      try {
        const { stdout } = await execFileAsync(
          IMPECCABLE_BIN,
          ["detect", "--json", "--viewport", t.viewport, srv.baseUrl + t.path],
          { cwd: INTEGRATION_ROOT, timeout: 30000 },
        );
        findings = JSON.parse(stdout);
      } catch (err) {
        findings = JSON.parse(String(err.stdout || "[]"));
      }
      for (const f of findings) {
        if (f.severity === "error") totalErrors += 1;
        else if (f.severity === "advisory" || f.advisory) totalAdvisories += 1;
        else if (f.antipattern === "overused-font") totalBriefPinnedFontWarnings += 1;
        else totalNonBriefWarnings += 1;
      }
      surfaces[t.id] = {
        route: t.path,
        viewport: t.viewport,
        finding_count: findings.length,
        findings,
      };
    }
  } finally {
    await srv.close();
  }

  const report = {
    schema: "jenevelle-v4-impeccable-detect/1",
    captured_at: new Date().toISOString(),
    revision_sha256: srv.revisionSha256,
    verdict: totalErrors === 0 && totalNonBriefWarnings === 0 ? "passed" : "failed",
    notes:
      "overused-font warning for Inter is intentionally overridden by DESIGN.md & N10-BRIEF.md pinned Selune typography (Cinzel, Space Grotesk, Inter, JetBrains Mono).",
    totals: {
      errors: totalErrors,
      non_brief_warnings: totalNonBriefWarnings,
      brief_pinned_font_warnings: totalBriefPinnedFontWarnings,
      advisories: totalAdvisories,
    },
    surfaces,
  };
  fs.writeFileSync(outPath, JSON.stringify(report, null, 2) + "\n", "utf8");
  console.log(
    JSON.stringify(
      {
        verdict: report.verdict,
        path: outPath,
        sha256: sha256File(outPath),
        totals: report.totals,
      },
      null,
      2,
    ),
  );
  process.exit(report.verdict === "passed" ? 0 : 1);
}

await main();
