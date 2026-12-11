#!/usr/bin/env node
// Wrapper entry for `openspec/changes/jenevelle-v5/checks/acceptance/render-contracts-and-release`
// (`SWB5-121`, `SWB5-122`), delegating directly to `run-shader-req.mjs`.

import { runShaderRequirements } from "./run-shader-req.mjs";

const args = process.argv.slice(2);
const reqs = [];
let jsonMode = false;
for (let i = 0; i < args.length; i++) {
  if (args[i] === "--check" && i + 1 < args.length) {
    reqs.push(args[++i]);
  } else if (args[i] === "--json") {
    jsonMode = true;
  } else if (!args[i].startsWith("-")) {
    reqs.push(args[i]);
  }
}

if (reqs.length === 0) {
  console.error("Usage: check-abi-parity.mjs --check SWB5-121|SWB5-122");
  process.exit(64);
}

try {
  const res = await runShaderRequirements(reqs);
  if (jsonMode) {
    console.log(JSON.stringify(res, null, 2));
  } else {
    for (const r of reqs) {
      const v = res.requirements[r].verdict;
      console.log(
        `verdict=${v} requirement=${r} capability=render-contracts-and-release owner=N02 tier=L0 webgpu_class=${res.webgpu_classification.classification}`,
      );
    }
  }
  process.exit(res.verdict === "passed" ? 0 : 1);
} catch (err) {
  console.error(
    `verdict=failed capability=render-contracts-and-release owner=N02 tier=L0 error=${String(err?.message || err)}`,
  );
  process.exit(1);
}
