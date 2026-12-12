#!/usr/bin/env node
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { runPreCommit } from "./pre-commit.mjs";

const rootDir = resolve(dirname(fileURLToPath(import.meta.url)), "../../..");
const STREAMS = ["compiler", "d1", "platform"];

function git(...args) {
  return execFileSync("git", args, { cwd: rootDir, encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] }).trim();
}

function changedPaths(remote) {
  try {
    const base = git("rev-parse", "--verify", `${remote}/main`);
    const out = git("diff", "--name-only", `${base}..HEAD`);
    return out ? out.split("\n").filter(Boolean) : [];
  } catch {
    return git("ls-tree", "-r", "--name-only", "HEAD").split("\n").filter(Boolean);
  }
}

export function selectStreams(paths) {
  const selected = [];
  for (const stream of STREAMS) {
    const vPath = join(rootDir, stream, "enablement", "verification.json");
    if (!existsSync(vPath)) continue;
    const spec = JSON.parse(readFileSync(vPath, "utf8"));
    const hit = paths.some((p) =>
      spec.inputs.some((inp) => (inp.endsWith("/") ? p.startsWith(inp) : p === inp)),
    );
    if (hit) selected.push(stream);
  }
  return selected;
}

async function main() {
  const remote = process.argv[2] || "origin";
  await runPreCommit({ cwd: rootDir, treeRef: "HEAD", checkScope: false });

  const paths = changedPaths(remote);
  const streams = selectStreams(paths);
  if (streams.length === 0) {
    console.log("pre-push: no value-stream verification inputs changed; policy checks passed.");
    return;
  }

  console.log(`pre-push: verifying streams [${streams.join(", ")}] for ${paths.length} changed path(s)...`);
  for (const stream of streams) {
    const script = join(rootDir, stream, "enablement", "verify.sh");
    execFileSync("bash", [script, "--push"], { cwd: rootDir, stdio: "inherit" });
  }
  console.log("pre-push: all selected value streams passed.");
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  await main();
}
