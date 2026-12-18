#!/usr/bin/env node
import assert from "node:assert/strict";
import { execFile, execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import {
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  renameSync,
  rmSync,
  statSync,
  writeFileSync,
} from "node:fs";
import http from "node:http";
import { dirname, isAbsolute, join, resolve } from "node:path";
import { DatabaseSync } from "node:sqlite";
import { fileURLToPath, pathToFileURL } from "node:url";
import { promisify } from "node:util";
import {
  runDdlAndJsHostVerification,
  runSpecAndDiffVerification,
  seedWranglerTakeoverTables,
  verifyWranglerTakeoverAndCustomLedger,
} from "./verify_ddl.mjs";

const execFileAsync = promisify(execFile);
export const rootDir = resolve(dirname(fileURLToPath(import.meta.url)), "../../..");
const manifestPath = join(rootDir, "platform", "enablement", "bend", "manifest.json");
const manifest = JSON.parse(readFileSync(manifestPath, "utf8"));

const inputs = [
  ...Object.entries(manifest.sources).map(([file, digest]) => ({
    file,
    digest,
    url: `https://raw.githubusercontent.com/bendlang/bend/${manifest.revision}/bend2/${file}`,
  })),
  ...Object.entries(manifest.packages).map(([entry, digest]) => ({
    file: `bend-lib/${entry}`,
    digest,
    url: `https://hub.bend-lang.org/${entry}`,
  })),
];
const bundleKey = createHash("sha256").update(JSON.stringify(manifest)).digest("hex");

function verifyBytes(file, digest, bytes) {
  if (createHash("sha256").update(bytes).digest("hex") !== digest) {
    throw Error(`Bend2 integrity check failed for ${file}`);
  }
  return { file, bytes };
}

function readBundle(dir) {
  return inputs.map(({ file, digest }) => verifyBytes(file, digest, readFileSync(join(dir, file))));
}

async function fetchBundle() {
  return Promise.all(
    inputs.map(async ({ file, digest, url }) => {
      const response = await fetch(url, { signal: AbortSignal.timeout(30_000), redirect: "error" });
      if (!response.ok) throw Error(`Bend2 download failed for ${file} (HTTP ${response.status})`);
      return verifyBytes(file, digest, Buffer.from(await response.arrayBuffer()));
    }),
  );
}

function writeBundle(dir, bundle) {
  for (const { file, bytes } of bundle) {
    const target = join(dir, file);
    mkdirSync(dirname(target), { recursive: true, mode: 0o700 });
    writeFileSync(target, bytes, { flag: "wx", mode: 0o600 });
  }
  const namesDir = join(dir, "bend-lib", "names");
  mkdirSync(namesDir, { recursive: true, mode: 0o700 });
  for (const [name, hash] of Object.entries(manifest.packageNames)) {
    writeFileSync(join(namesDir, name), `${hash}\n`, { flag: "wx", mode: 0o600 });
  }
}

export async function ensureCompiler() {
  const candidates = [
    process.env.BEND_NATIVE_BUNDLE,
    join(rootDir, ".bend-cache", bundleKey),
  ].filter(Boolean);

  for (const dir of candidates) {
    try {
      readBundle(resolve(dir));
      return resolve(dir);
    } catch {}
  }

  const targetDir = join(rootDir, ".bend-cache", bundleKey);
  console.log(`Downloading pinned Bend2 ${manifest.version} bundle...`);
  const bundle = await fetchBundle();
  mkdirSync(dirname(targetDir), { recursive: true, mode: 0o700 });
  const staging = mkdtempSync(join(dirname(targetDir), "install-"));
  try {
    writeBundle(staging, bundle);
    try {
      renameSync(staging, targetDir);
    } catch (error) {
      if (error?.code !== "EEXIST" && error?.code !== "ENOTEMPTY") throw error;
    }
    readBundle(targetDir);
    return targetDir;
  } finally {
    rmSync(staging, { recursive: true, force: true });
  }
}

function runBendScript(bundleDir, script, args, timeoutMs = 480_000) {
  return execFileSync(
    process.execPath,
    ["--stack-size=8192", "--experimental-transform-types", "--input-type=module", "-e", script, ...args],
    {
      cwd: bundleDir,
      timeout: timeoutMs,
      killSignal: "SIGKILL",
      encoding: "utf8",
      stdio: ["ignore", "pipe", "inherit"],
      env: {
        ...process.env,
        BEND_NO_TELEMETRY: "1",
        BEND_LIB: join(bundleDir, "bend-lib"),
        BEND_HUB: "http://127.0.0.1:1",
        BENDTT: "",
      },
    },
  );
}

export async function loadBendPolicy(relPath) {
  const bundleDir = await ensureCompiler();
  const absPath = isAbsolute(relPath) ? relPath : join(rootDir, relPath);
  const hash = createHash("sha256")
    .update(bundleKey)
    .update(readFileSync(absPath))
    .digest("hex")
    .slice(0, 16);
  const cacheDir = join(rootDir, ".bend-cache", "js");
  mkdirSync(cacheDir, { recursive: true });
  const outPath = join(cacheDir, `${hash}.mjs`);
  if (!existsSync(outPath)) {
    const script = `
      import * as Bend from "./bend.ts";
      import { js_lib } from "./comp.ts";
      import { writeFileSync } from "node:fs";
      const [input, output] = process.argv.slice(1);
      const book = Bend.book_nil();
      try {
        await Bend.book_load(book, input, "", new Map());
        Bend.book_valid(book, 0);
        if (book.hols) throw Error("Incomplete Bend2 policy");
        writeFileSync(output, js_lib(book, true));
      } catch (error) {
        console.error(error?.$ === "Err" ? Bend.err_show(error) : String(error));
        process.exitCode = 1;
      }
    `;
    runBendScript(bundleDir, script, [absPath, outPath]);
  }
  return (await import(pathToFileURL(outPath).href)).default;
}

export function checkModule(bundleDir, relPath, { requireAllLawsFilled = false } = {}) {
  const absPath = join(rootDir, relPath);
  const script = `
    import * as Bend from "./bend.ts";
    const [input, checkLaws] = process.argv.slice(1);
    const book = Bend.book_nil();
    try {
      await Bend.book_load(book, input, "", new Map());
      Bend.book_valid(book, 0);
      if (book.hols) throw Error("Incomplete Bend2 source (" + book.hols + " TODOs)");
      if (checkLaws === "1") {
        const unfilled = Object.entries(book.tlds)
          .filter(([, t]) => t.$ === "Def" && t.l && t.e === undefined && !t.b)
          .map(([k]) => k);
        if (unfilled.length) throw Error("Unfilled laws: " + unfilled.join(", "));
        const foreign = Object.entries(book.tlds)
          .filter(([, t]) => t.$ === "Def" && t.i !== undefined && !t.b)
          .map(([k]) => k);
        if (foreign.length) throw Error("Proofs depend on foreign effects: " + foreign.join(", "));
        const laws = Object.entries(book.tlds)
          .filter(([, t]) => t.$ === "Def" && t.l && !t.b)
          .map(([k]) => k);
        console.log("PROOFS:" + laws.length);
      } else {
        console.log("OK");
      }
    } catch (error) {
      console.error(error?.$ === "Err" ? Bend.err_show(error) : String(error));
      process.exitCode = 1;
    }
  `;
  const out = runBendScript(bundleDir, script, [absPath, requireAllLawsFilled ? "1" : "0"]).trim();
  console.log(`  [check] ${relPath} -> ${out}`);
}

export function inspectForkSites(cSource) {
  const matches = [...cSource.matchAll(/task_node\(\s*e\s*,\s*(FID_[A-Za-z0-9_]+_j\d+)\s*,/g)].map((m) => m[1]);
  return [...new Set(matches)].filter((name) => !/^FID_0x[0-9a-f]{32}_/.test(name));
}

function compileNative(bundleDir, relPath, outDir, binName, { minForkSites = 1 } = {}) {
  const absSource = join(rootDir, relPath);
  const cPath = join(outDir, `${binName}.c`);
  const binPath = join(outDir, binName);
  const script = `
    import * as Bend from "./bend.ts";
    import { compile_book } from "./comp.ts";
    import { writeFileSync } from "node:fs";
    const [input, output] = process.argv.slice(1);
    const book = Bend.book_nil();
    try {
      await Bend.book_load(book, input, "", new Map());
      Bend.book_valid(book, 0);
      if (book.hols) throw Error("Incomplete Bend2 source");
      writeFileSync(output, compile_book(book));
    } catch (error) {
      console.error(error?.$ === "Err" ? Bend.err_show(error) : String(error));
      process.exitCode = 1;
    }
  `;
  const t0 = performance.now();
  runBendScript(bundleDir, script, [absSource, cPath]);
  const bendMs = Math.round(performance.now() - t0);
  const cSource = readFileSync(cPath, "utf8");
  const forkSites = inspectForkSites(cSource);
  assert.ok(
    forkSites.length >= minForkSites,
    `Parallelism check failed: found ${forkSites.length} first-party fork-join site(s) in ${relPath}, required >= ${minForkSites}`,
  );
  const t1 = performance.now();
  execFileSync("clang", ["-std=c11", "-O3", cPath, "-lpthread", "-lm", "-ldl", "-o", binPath], {
    timeout: 300_000,
    killSignal: "SIGKILL",
    stdio: "inherit",
  });
  const clangMs = Math.round(performance.now() - t1);
  console.log(
    `  [build] ${relPath} -> ${binName} (bend=${bendMs}ms, clang=${clangMs}ms, forkSites=${forkSites.length} [${forkSites.join(", ")}], bin=${statSync(binPath).size} bytes)`,
  );
  return { binPath, forkSites };
}

function verifyBendHubPackaging() {
  const license = readFileSync(join(rootDir, "LICENSE"), "utf8");
  const top5 = license.split("\n").slice(0, 5);
  assert.ok(
    top5.some((l) => /^\s*SPDX-License-Identifier:\s*MIT\s*$/.test(l)),
    "LICENSE must include SPDX-License-Identifier: MIT in top 5 lines for BendHub",
  );
  const readmePath = join(rootDir, "README.md");
  assert.ok(existsSync(readmePath), "README.md must exist beside publish.bend");
  const readmeBytes = statSync(readmePath).size;
  assert.ok(readmeBytes > 0 && readmeBytes <= 65_536, `README.md size ${readmeBytes} out of BendHub 64 KiB limit`);
  console.log(`  [hub]   LICENSE (SPDX MIT) + README.md (${readmeBytes} bytes) OK`);
}

function setupSqlite() {
  const db = new DatabaseSync(":memory:");
  db.exec(`
    CREATE TABLE github_workflow_completions (
      delivery_id TEXT PRIMARY KEY NOT NULL,
      installation_id TEXT NOT NULL,
      repository_id TEXT NOT NULL,
      run_id TEXT NOT NULL,
      attempt INTEGER NOT NULL
    ) STRICT;

    CREATE TABLE github_actions_history_sync (
      account_id TEXT NOT NULL,
      installation_id TEXT NOT NULL,
      repository_id TEXT NOT NULL,
      attempted_ms INTEGER NOT NULL,
      listed_through_ms INTEGER,
      scan_through_ms INTEGER,
      scan_before_ms INTEGER,
      PRIMARY KEY (account_id, installation_id, repository_id)
    ) STRICT;

    CREATE TABLE github_actions_history_runs (
      account_id TEXT NOT NULL,
      installation_id TEXT NOT NULL,
      repository_id TEXT NOT NULL,
      run_id TEXT NOT NULL,
      created_ms INTEGER NOT NULL,
      summary TEXT NOT NULL,
      details TEXT,
      details_checked_ms INTEGER NOT NULL,
      PRIMARY KEY (account_id, installation_id, repository_id, run_id)
    ) STRICT;

    CREATE TABLE merge_observation_queue (
      installation_id TEXT NOT NULL,
      repository_id TEXT NOT NULL,
      pull_request_id TEXT NOT NULL,
      pull_request_number TEXT NOT NULL,
      queued_ms INTEGER NOT NULL,
      next_ms INTEGER NOT NULL,
      finished_ms INTEGER,
      PRIMARY KEY (installation_id, repository_id, pull_request_id)
    ) STRICT;

    CREATE TABLE agent_spans (
      span_id TEXT PRIMARY KEY NOT NULL,
      repository_id TEXT NOT NULL,
      workflow_or_tool TEXT NOT NULL,
      attempt INTEGER NOT NULL,
      ingested_ms INTEGER NOT NULL
    ) STRICT;

    CREATE TABLE boat_spend_reservations (
      creation_key TEXT PRIMARY KEY NOT NULL,
      wallet_id TEXT NOT NULL,
      machine_size TEXT NOT NULL,
      ttl_seconds INTEGER NOT NULL,
      microusd INTEGER NOT NULL
    ) STRICT;

    CREATE TABLE daily_jobs (
      account_id TEXT NOT NULL,
      installation_id TEXT NOT NULL,
      repository_id TEXT NOT NULL,
      job_id TEXT NOT NULL,
      finished_ms INTEGER,
      PRIMARY KEY (account_id, installation_id, repository_id, job_id)
    ) STRICT;
    INSERT INTO daily_jobs VALUES ('acct-1', 'inst-1', 'repo-1', 'job-1', NULL);

    CREATE TABLE sandbox_journal (
      account_id TEXT NOT NULL,
      installation_id TEXT NOT NULL,
      repository_id TEXT NOT NULL,
      job_id TEXT NOT NULL,
      attempt_id TEXT NOT NULL,
      phase TEXT NOT NULL,
      slot TEXT NOT NULL,
      revision INTEGER NOT NULL,
      state_json TEXT NOT NULL,
      PRIMARY KEY (account_id, installation_id, repository_id, job_id, attempt_id, phase, slot)
    ) STRICT;

    CREATE TABLE boat_cleanup_recovery (
      creation_key TEXT PRIMARY KEY NOT NULL,
      sandbox_id TEXT,
      operation_id TEXT,
      disposition TEXT NOT NULL,
      updated_ms INTEGER NOT NULL
    ) STRICT;

    CREATE TABLE autopilot_runs (
      run_id TEXT PRIMARY KEY NOT NULL,
      account_id TEXT NOT NULL,
      repository_id TEXT NOT NULL,
      trigger_kind TEXT NOT NULL,
      status TEXT NOT NULL,
      priority_score INTEGER NOT NULL,
      draft_pr_url TEXT NOT NULL,
      speedup_bps INTEGER NOT NULL,
      created_ms INTEGER NOT NULL,
      updated_ms INTEGER NOT NULL
    ) STRICT;

    CREATE TABLE autopilot_credit_settlements (
      settlement_id TEXT PRIMARY KEY NOT NULL,
      run_id TEXT NOT NULL,
      account_id TEXT NOT NULL,
      reserved_credits INTEGER NOT NULL,
      deducted_credits INTEGER NOT NULL,
      refunded_credits INTEGER NOT NULL,
      settlement_state TEXT NOT NULL,
      reason TEXT NOT NULL,
      settled_ms INTEGER NOT NULL
    ) STRICT;
  `);
  return db;
}

async function runLiveSqliteIntegration(binPath) {
  const db = setupSqlite();
  seedWranglerTakeoverTables(db);
  const executedSql = [];

  const server = http.createServer(async (req, res) => {
    if (req.method !== "POST" || req.url !== "/batch") {
      res.writeHead(404, { "content-type": "application/json" });
      res.end(JSON.stringify({ ok: false, error: "not_found" }));
      return;
    }
    const chunks = [];
    for await (const chunk of req) chunks.push(chunk);
    const body = JSON.parse(Buffer.concat(chunks).toString("utf8"));
    try {
      db.exec("BEGIN");
      const results = [];
      for (const stmt of body.statements) {
        executedSql.push(stmt);
        const prepared = db.prepare(stmt.sql);
        const params = (stmt.params ?? []).map((v) => (typeof v === "boolean" ? (v ? 1 : 0) : v));
        const hasRows = /^\s*SELECT\b/i.test(stmt.sql) || /\bRETURNING\b/i.test(stmt.sql);
        if (hasRows) {
          const rows = prepared.all(...params);
          results.push({ results: rows, meta: {} });
        } else {
          const info = prepared.run(...params);
          results.push({ results: [], meta: { changes: Number(info.changes) } });
        }
      }
      db.exec("COMMIT");
      res.writeHead(200, { "content-type": "application/json" });
      res.end(JSON.stringify({ ok: true, results }));
    } catch (error) {
      try {
        db.exec("ROLLBACK");
      } catch {}
      res.writeHead(500, { "content-type": "application/json" });
      res.end(JSON.stringify({ ok: false, error: String(error) }));
    }
  });

  await new Promise((r) => server.listen(0, "127.0.0.1", r));
  const { port } = server.address();
  const url = `http://127.0.0.1:${port}/batch`;

  try {
    const { stdout, stderr } = await execFileAsync(binPath, [], {
      encoding: "utf8",
      timeout: 30_000,
      env: { ...process.env, D1_TEST_URL: url },
    });
    if (stderr) console.error(stderr);
    console.log("  [run]   native binary output:");
    for (const line of stdout.trim().split("\n")) console.log(`          ${line}`);

    assert.match(stdout, /^OK seed sets=17$/m);
    assert.match(
      stdout,
      /^DECODED span_id=sp-3 span_wf=lint\.yml par_spans=3 walletId=w-1 microusd=400 claimed_pr=pr-1 rev0=0 rev1=1 stale_len=0 rec_key=ck-1 del_id=sp-2 join_run=ap-1 join_res=42 span_cnt=2 empty_in=0 paged_id=sp-3$/m,
    );

    assert.equal(db.prepare("SELECT COUNT(*) AS c FROM github_workflow_completions").get().c, 1);

    const syncRow = db.prepare("SELECT * FROM github_actions_history_sync").get();
    assert.equal(syncRow.attempted_ms, 200);
    assert.equal(syncRow.listed_through_ms, 180);
    assert.equal(syncRow.scan_through_ms, 150);
    assert.equal(syncRow.scan_before_ms, null);

    const runRow = db.prepare("SELECT * FROM github_actions_history_runs").get();
    assert.equal(runRow.summary, '{"s":2}');
    assert.equal(runRow.details, '{"d":1}');
    assert.equal(runRow.details_checked_ms, 30);

    const spans = db.prepare("SELECT span_id, workflow_or_tool FROM agent_spans ORDER BY ingested_ms ASC").all();
    assert.equal(spans.length, 2);
    assert.equal(spans[0].span_id, "sp-1");
    assert.equal(spans[0].workflow_or_tool, "'; DROP TABLE agent_spans; --");
    assert.equal(spans[1].span_id, "sp-3");

    const reservations = db.prepare("SELECT creation_key, microusd FROM boat_spend_reservations").all();
    assert.equal(reservations.length, 1);
    assert.equal(reservations[0].creation_key, "ck-1");

    const rec = db.prepare("SELECT * FROM boat_cleanup_recovery").get();
    assert.equal(rec.sandbox_id, "sb-1");
    assert.equal(rec.operation_id, "op-9");
    assert.equal(rec.disposition, "verified");
    assert.equal(rec.updated_ms, 250);

    const journal = db.prepare("SELECT revision, state_json FROM sandbox_journal").get();
    assert.equal(journal.revision, 1);
    assert.equal(JSON.parse(journal.state_json).step, 2);

    const pr1 = db.prepare("SELECT next_ms, finished_ms FROM merge_observation_queue WHERE pull_request_id='pr-1'").get();
    assert.equal(pr1.next_ms, 900);
    assert.equal(pr1.finished_ms, 950);
    const pr2 = db.prepare("SELECT next_ms, finished_ms FROM merge_observation_queue WHERE pull_request_id='pr-2'").get();
    assert.equal(pr2.next_ms, 500);
    assert.equal(pr2.finished_ms, null);

    const ap = db.prepare("SELECT * FROM autopilot_runs").get();
    assert.equal(ap.run_id, "ap-1");
    assert.equal(ap.trigger_kind, "manual_signup");
    assert.equal(ap.status, "queued");
    assert.equal(ap.priority_score, 95);
    assert.equal(ap.created_ms, 12345);
    assert.equal(ap.updated_ms, 12345);

    verifyWranglerTakeoverAndCustomLedger(db, stdout);
    assert.equal(executedSql.length, 42);
    console.log(`  [sql]   all ${executedSql.length} generated SQLite statements verified against live SQLite`);
  } finally {
    server.close();
    db.close();
  }
}

async function runCli() {
  const args = process.argv.slice(2);
  const streamIdx = args.indexOf("--stream");
  const stream = streamIdx >= 0 ? args[streamIdx + 1] : "all";
  console.log(`=== bend-orm verification (stream=${stream}) ===`);
  verifyBendHubPackaging();
  const bundleDir = await ensureCompiler();

  if (stream === "compiler" || stream === "all") {
    for (const mod of [
      "compiler/ast.bend",
      "compiler/schema.bend",
      "compiler/parallel.bend",
      "compiler/compile.bend",
      "compiler/ddl.bend",
      "compiler/migrate.bend",
      "compiler/spec.bend",
      "compiler/diff.bend",
      "compiler/emit.bend",
      "orm.bend",
      "ddl.bend",
      "schema.bend",
    ]) {
      checkModule(bundleDir, mod);
    }
    checkModule(bundleDir, "PROOF.bend", { requireAllLawsFilled: true });
  }

  if (stream === "d1" || stream === "all") {
    for (const mod of ["d1/batch.bend", "d1/decode.bend", "d1/client.bend", "d1/cli.bend", "batch.bend", "decode.bend", "d1.bend"]) {
      checkModule(bundleDir, mod);
    }
  }

  if (stream === "platform" || stream === "all") {
    for (const mod of [
      "platform/enablement/git/policy.bend",
      "publish.bend",
      "platform/enablement/bend/ddl_host.bend",
      "platform/enablement/bend/spec_diff_host.bend",
      "platform/enablement/bend/integration.bend",
    ]) {
      checkModule(bundleDir, mod);
    }
  }

  if (stream === "d1" || stream === "platform" || stream === "all") {
    await runDdlAndJsHostVerification(loadBendPolicy);
    await runSpecAndDiffVerification(loadBendPolicy);
    const scratch = mkdtempSync(join(rootDir, ".tmp-"));
    try {
      const { binPath } = compileNative(bundleDir, "platform/enablement/bend/integration.bend", scratch, "integration", {
        minForkSites: 1,
      });
      await runLiveSqliteIntegration(binPath);
    } finally {
      rmSync(scratch, { recursive: true, force: true });
    }
  }
  console.log(`=== STREAM ${stream.toUpperCase()} PASSED ===`);
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  await runCli();
}
