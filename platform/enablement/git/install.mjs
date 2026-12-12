#!/usr/bin/env node
import { execFileSync } from "node:child_process";
import { chmodSync, existsSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { ensureCompiler } from "../bend/verify.mjs";

const rootDir = resolve(dirname(fileURLToPath(import.meta.url)), "../../..");

await ensureCompiler();
for (const rel of [
  ".githooks/pre-commit",
  ".githooks/pre-push",
  "compiler/enablement/verify.sh",
  "d1/enablement/verify.sh",
  "platform/enablement/verify.sh",
]) {
  const p = join(rootDir, rel);
  if (existsSync(p)) chmodSync(p, 0o755);
}
execFileSync("git", ["config", "core.hooksPath", ".githooks"], { cwd: rootDir, stdio: "inherit" });
console.log("Installed tracked .githooks (pre-commit + pre-push) and verified Bend2 compiler bundle.");
