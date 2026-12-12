#!/usr/bin/env node
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync, statSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { loadBendPolicy } from "../bend/verify.mjs";

const rootDir = resolve(dirname(fileURLToPath(import.meta.url)), "../../..");

function git(cwd, ...args) {
  return execFileSync("git", args, { cwd, encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] });
}

function getStagedOrTreeFiles(cwd, treeRef) {
  if (treeRef) {
    return git(cwd, "ls-tree", "-r", "--name-only", treeRef)
      .split("\n")
      .map((s) => s.trim())
      .filter(Boolean);
  }
  return git(cwd, "diff", "--cached", "--name-only", "--diff-filter=ACMR")
    .split("\n")
    .map((s) => s.trim())
    .filter(Boolean);
}

function getAllTrackedAfterCommit(cwd, treeRef) {
  if (treeRef) return getStagedOrTreeFiles(cwd, treeRef);
  return git(cwd, "ls-files", "--cached")
    .split("\n")
    .map((s) => s.trim())
    .filter(Boolean);
}

function readCandidateBytes(cwd, file, treeRef) {
  if (treeRef) {
    return execFileSync("git", ["show", `${treeRef}:${file}`], { cwd, stdio: ["ignore", "pipe", "pipe"] });
  }
  return execFileSync("git", ["show", `:${file}`], { cwd, stdio: ["ignore", "pipe", "pipe"] });
}

function checkDirWidths(policy, files) {
  const dirs = new Map();
  for (const f of files) {
    const parts = f.split("/");
    for (let i = 0; i < parts.length; i++) {
      const parent = i === 0 ? "." : parts.slice(0, i).join("/");
      const child = parts[i];
      if (!dirs.has(parent)) dirs.set(parent, new Set());
      dirs.get(parent).add(child);
    }
  }
  for (const [dir, entries] of dirs) {
    if (dir === ".github" || dir.startsWith(".github/")) continue;
    const isRoot = dir === ".";
    if (!policy.dir_width_ok(isRoot, entries.size)) {
      const cap = isRoot ? 18 : 12;
      throw Error(`Directory width exceeded in "${dir}": ${entries.size} entries (max ${cap}).`);
    }
  }
}

export async function runPreCommit({ cwd = rootDir, treeRef = null, checkScope = true } = {}) {
  const policy = await loadBendPolicy("platform/enablement/git/policy.bend");
  const changed = getStagedOrTreeFiles(cwd, treeRef);
  if (changed.length === 0) return;

  if (checkScope && !treeRef) {
    const streams = new Set();
    for (const f of changed) {
      const top = f.includes("/") ? f.split("/")[0] : "";
      if (top && policy.is_stream(top)) streams.add(top);
    }
    if (streams.size > 1) {
      throw Error(
        `Commit touches multiple value streams (${[...streams].sort().join(", ")}). Split into one commit per value stream.`,
      );
    }
  }

  for (const f of changed) {
    if (f.toLowerCase().endsWith(".md") && !policy.markdown_allowed(f)) {
      throw Error(
        `Markdown file not allowed: "${f}". Restrict markdown to README.md, AGENTS.md, or <stream>/AGENTS.md.`,
      );
    }
    if (policy.non_bend_disallowed(f)) {
      throw Error(
        `Non-Bend2 source "${f}" outside platform/enablement/, .githooks/, or .github/. Library code must be written in Bend2.`,
      );
    }
    const buf = readCandidateBytes(cwd, f, treeRef);
    if (!f.toLowerCase().endsWith(".md") && !f.endsWith(".json")) {
      const lines = buf.toString("utf8").split("\n").length;
      if (!policy.source_lines_ok(lines)) {
        throw Error(`Source budget exceeded for "${f}": ${lines} lines (max 600). Split into smaller modules.`);
      }
    }
    if (f === "LICENSE") {
      const top5 = buf.toString("utf8").split("\n").slice(0, 5);
      if (!top5.some((l) => /^\s*SPDX-License-Identifier:\s*MIT\s*$/.test(l))) {
        throw Error("LICENSE must include SPDX-License-Identifier: MIT within its first 5 lines for BendHub.");
      }
    }
    if (f === "README.md") {
      if (!policy.readme_bytes_ok(buf.length)) {
        throw Error(`README.md size ${buf.length} bytes violates BendHub 1..65536 byte bound.`);
      }
    }
  }

  const allFiles = getAllTrackedAfterCommit(cwd, treeRef);
  checkDirWidths(policy, allFiles);

  if (!treeRef && existsSync(join(cwd, "README.md"))) {
    const sz = statSync(join(cwd, "README.md")).size;
    if (!policy.readme_bytes_ok(sz)) {
      throw Error(`README.md size ${sz} bytes violates BendHub 64 KiB cap.`);
    }
  }
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const args = process.argv.slice(2);
  const treeIdx = args.indexOf("--tree");
  const treeRef = treeIdx >= 0 ? args[treeIdx + 1] : null;
  const cwdIdx = args.indexOf("--cwd");
  const cwd = cwdIdx >= 0 ? resolve(args[cwdIdx + 1]) : rootDir;
  try {
    await runPreCommit({ cwd, treeRef, checkScope: !treeRef });
    console.log(`pre-commit policy OK (${treeRef ? `tree ${treeRef}` : "staged"})`);
  } catch (error) {
    console.error(`pre-commit policy FAILED: ${error.message}`);
    process.exit(1);
  }
}
