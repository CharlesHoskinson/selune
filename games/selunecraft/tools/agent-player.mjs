#!/usr/bin/env node
// Thin ESM launcher delegating to the compiled MoonBit (`--target js`) agent_player_mbt CLI.
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const toolsDir = path.dirname(fileURLToPath(import.meta.url));
const mbtDir = path.join(toolsDir, "agent_player_mbt");
const artifact = path.join(
  mbtDir,
  "_build/js/release/build/selunecraft_agent_player.js",
);

if (!fs.existsSync(artifact)) {
  execFileSync("moon", ["build", "--target", "js", "--release"], {
    cwd: mbtDir,
    stdio: ["ignore", "ignore", "inherit"],
  });
}

await import(pathToFileURL(artifact).href);
