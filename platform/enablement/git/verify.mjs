#!/usr/bin/env node
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { runPreCommit } from "./pre-commit.mjs";
import { selectStreams } from "./pre-push.mjs";

function git(cwd, ...args) {
  return execFileSync("git", args, {
    cwd,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
    env: {
      ...process.env,
      GIT_AUTHOR_NAME: "Test",
      GIT_AUTHOR_EMAIL: "test@example.com",
      GIT_COMMITTER_NAME: "Test",
      GIT_COMMITTER_EMAIL: "test@example.com",
      GIT_CONFIG_COUNT: "1",
      GIT_CONFIG_KEY_0: "commit.gpgsign",
      GIT_CONFIG_VALUE_0: "false",
    },
  });
}

async function runTests() {
  const dir = mkdtempSync(join(tmpdir(), "bend-orm-hooks-"));
  try {
    git(dir, "init", "-b", "main");
    mkdirSync(join(dir, "compiler"), { recursive: true });
    mkdirSync(join(dir, "d1"), { recursive: true });
    writeFileSync(join(dir, "LICENSE"), "MIT License\n\nCopyright (c) 2026 Apparent\nSPDX-License-Identifier: MIT\n");
    writeFileSync(join(dir, "README.md"), "# bend-orm\n");
    writeFileSync(join(dir, "compiler", "ok.bend"), "import Base\n");
    git(dir, "add", "LICENSE", "README.md", "compiler/ok.bend");

    // 1. Valid single-stream commit passes.
    await runPreCommit({ cwd: dir });
    git(dir, "commit", "-m", "init");

    // 2. Multi-stream commit fails.
    writeFileSync(join(dir, "compiler", "a.bend"), "import Base\n");
    writeFileSync(join(dir, "d1", "b.bend"), "import Base\n");
    git(dir, "add", "compiler/a.bend", "d1/b.bend");
    await assert.rejects(() => runPreCommit({ cwd: dir }), /multiple value streams/i);
    git(dir, "reset", "HEAD", "compiler/a.bend", "d1/b.bend");

    // 3. Disallowed nested Markdown fails.
    writeFileSync(join(dir, "compiler", "notes.md"), "# nope\n");
    git(dir, "add", "compiler/notes.md");
    await assert.rejects(() => runPreCommit({ cwd: dir }), /Markdown file not allowed/i);
    git(dir, "reset", "HEAD", "compiler/notes.md");

    // 4. Non-Bend2 code outside platform/enablement fails.
    writeFileSync(join(dir, "compiler", "helper.js"), "export const x = 1;\n");
    git(dir, "add", "compiler/helper.js");
    await assert.rejects(() => runPreCommit({ cwd: dir }), /Non-Bend2 source/i);
    git(dir, "reset", "HEAD", "compiler/helper.js");

    // 5. Pre-push planner selects exact affected streams.
    assert.deepEqual(selectStreams(["compiler/ast.bend"]), ["compiler", "d1"]);
    assert.deepEqual(selectStreams(["d1/batch.bend"]), ["d1"]);
    assert.deepEqual(selectStreams(["platform/enablement/git/policy.bend"]), ["platform"]);

    console.log("  [hooks] pre-commit & pre-push policy tests PASSED (5/5)");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

await runTests();
