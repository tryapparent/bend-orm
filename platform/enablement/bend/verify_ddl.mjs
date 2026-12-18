import assert from "node:assert/strict";
import { DatabaseSync } from "node:sqlite";

function execPrepared(db, jsonStr) {
  const { sql, params } = JSON.parse(jsonStr);
  const bound = params.map((v) => (typeof v === "boolean" ? (v ? 1 : 0) : v));
  const prepared = db.prepare(sql);
  if (/^\s*SELECT\b/i.test(sql) || /\bRETURNING\b/i.test(sql)) {
    return prepared.all(...bound);
  }
  return prepared.run(...bound);
}

export async function runDdlAndJsHostVerification(loadBendPolicy) {
  const host = await loadBendPolicy("platform/enablement/bend/ddl_host.bend");
  const manifest = JSON.parse(host.migration_manifest_json());
  assert.equal(manifest.length, 4);
  assert.equal(manifest[0].filename, "0001_init.sql");
  assert.equal(manifest[1].filename, "0002_add_note.sql");
  assert.equal(manifest[2].filename, "0003_widen_status.sql");
  assert.equal(manifest[3].filename, "0004_temp_drop.sql");
  assert.match(manifest[0].sql, /^-- Migration: 0001_init\nCREATE TABLE IF NOT EXISTS "d1_migrations"/);

  const db = new DatabaseSync(":memory:");
  try {
    db.exec("PRAGMA foreign_keys = ON;");

    // Apply migrations 0001 and 0002 (pre-rebuild)
    db.exec(host.pre_rebuild_sql());
    execPrepared(db, host.record_m1_prepared("2026-12-15T00:00:00Z"));
    const applied = execPrepared(db, host.list_migrations_prepared());
    assert.equal(applied.length, 1);
    assert.equal(applied[0].name, "0001_init.sql");

    // Test JS-compiled prepared { sql, params } upsert & NULLIF
    execPrepared(db, host.upsert_account_prepared("acct-1", "a@example.com", 10));
    execPrepared(db, host.upsert_account_prepared("acct-1", "a2@example.com", 25));
    const acct = db.prepare("SELECT email, credits FROM accounts WHERE account_id = 'acct-1'").get();
    assert.equal(acct.email, "a2@example.com");
    assert.equal(acct.credits, 25);

    // Insert a valid run with empty meta_json -> NULLIF('', '') stores NULL
    execPrepared(db, host.insert_run_prepared("run-1", "acct-1", "queued", 50, ""));
    // Duplicate ON CONFLICT DO NOTHING is ignored
    execPrepared(db, host.insert_run_prepared("run-1", "acct-1", "running", 99, "{}"));
    const r1 = db.prepare("SELECT status, priority, meta_json FROM runs WHERE run_id = 'run-1'").get();
    assert.equal(r1.status, "queued");
    assert.equal(r1.priority, 50);
    assert.equal(r1.meta_json, null);

    // Verify CHECK constraints & partial unique index are enforced by live SQLite
    assert.throws(() => execPrepared(db, host.insert_run_prepared("run-bad-status", "acct-1", "cancelled", 10, "")), /CHECK/);
    assert.throws(() => execPrepared(db, host.insert_run_prepared("run-bad-prio", "acct-1", "queued", 150, "")), /CHECK/);
    assert.throws(() => execPrepared(db, host.insert_run_prepared("run-bad-json", "acct-1", "queued", 10, "{bad")), /CHECK/);
    assert.throws(() => execPrepared(db, host.insert_run_prepared("run-bad-fk", "missing-acct", "queued", 10, "")), /FOREIGN KEY/);
    // Partial unique index rejects a second active run for acct-1
    assert.throws(() => execPrepared(db, host.insert_run_prepared("run-dup-active", "acct-1", "running", 10, "{}")), /UNIQUE/);

    // Finish run-1 so acct-1 can have another active run, and test table-level CHECK
    execPrepared(db, host.finish_run_prepared("run-1", 1000));

    // Apply migrations 0003 (table-rebuild widening CHECK to allow 'cancelled') and 0004 (DROP TABLE)
    db.exec("PRAGMA foreign_keys = OFF;");
    db.exec(host.post_rebuild_sql());
    db.exec("PRAGMA foreign_keys = ON;");

    // Existing row survived the table rebuild intact
    const r1After = db.prepare("SELECT status, finished_ms FROM runs WHERE run_id = 'run-1'").get();
    assert.equal(r1After.status, "done");
    assert.equal(r1After.finished_ms, 1000);

    // Widened CHECK now accepts 'cancelled' and valid JSON
    execPrepared(db, host.insert_run_prepared("run-2", "acct-1", "cancelled", 20, '{"ok":true}'));
    const r2 = db.prepare("SELECT status, meta_json FROM runs WHERE run_id = 'run-2'").get();
    assert.equal(r2.status, "cancelled");
    assert.equal(r2.meta_json, '{"ok":true}');

    // Scratch table was dropped by migration 0004
    const scratch = db.prepare("SELECT name FROM sqlite_master WHERE type='table' AND name='scratch'").get();
    assert.equal(scratch, undefined);

    // v0.4.0: hyphenated migration manifest, triggers (RAISE + NEW/OLD + UPDATE OF),
    // DESC & json_extract(...) expression indexes, and index-direction diffing
    const hyphenManifest = JSON.parse(host.v04_hyphen_manifest_json());
    assert.equal(hyphenManifest.length, 2);
    assert.equal(hyphenManifest[0].filename, "0001-credit-ledger.sql");
    assert.equal(hyphenManifest[1].filename, "0002-triggers-and-indexes.sql");

    db.exec(host.v04_migrations_sql());

    // 1. Trigger RAISE(ABORT, ...) enforcement on BEFORE UPDATE & BEFORE DELETE
    db.prepare("INSERT INTO account_totals (account_id, total) VALUES (?, ?)").run("acct-1", 100);
    db.prepare("INSERT INTO credit_ledger (entry_id, account_id, delta) VALUES (?, ?, ?)").run("e-1", "acct-1", 25);
    // WHEN (NEW.delta <> 0) skips 0-delta side effect
    db.prepare("INSERT INTO credit_ledger (entry_id, account_id, delta) VALUES (?, ?, ?)").run("e-0", "acct-1", 0);
    assert.throws(
      () => db.prepare("UPDATE credit_ledger SET delta = 999 WHERE entry_id = 'e-1'").run(),
      /credit_ledger is append-only/,
    );
    assert.throws(
      () => db.prepare("DELETE FROM credit_ledger WHERE entry_id = 'e-1'").run(),
      /credit_ledger cannot be deleted/,
    );

    // 2. AFTER INSERT trigger side effects referencing NEW.col
    const totalRow = db.prepare("SELECT total FROM account_totals WHERE account_id = 'acct-1'").get();
    assert.equal(totalRow.total, 125);
    const auditRows = db.prepare("SELECT entry_id, delta FROM credit_audit ORDER BY entry_id").all();
    assert.equal(auditRows.length, 1);
    assert.deepEqual({ ...auditRows[0] }, { entry_id: "e-1", delta: 25 });

    // 3. AFTER UPDATE OF "status" trigger referencing OLD.status / NEW.status
    db.prepare("UPDATE runs SET priority = 55 WHERE run_id = 'run-2'").run();
    assert.equal(db.prepare("SELECT COUNT(*) AS c FROM run_status_audit").get().c, 0);
    db.prepare("UPDATE runs SET status = 'running' WHERE run_id = 'run-2'").run();
    const statusAudit = db.prepare("SELECT run_id, from_status, to_status FROM run_status_audit").all();
    assert.equal(statusAudit.length, 1);
    assert.deepEqual({ ...statusAudit[0] }, { run_id: "run-2", from_status: "cancelled", to_status: "running" });

    // 4. DROP TRIGGER IF EXISTS removes the update guard cleanly
    db.exec(host.drop_ledger_update_trigger_sql());
    db.prepare("UPDATE credit_ledger SET delta = 30 WHERE entry_id = 'e-1'").run();
    assert.equal(db.prepare("SELECT delta FROM credit_ledger WHERE entry_id = 'e-1'").get().delta, 30);

    // 5. DESC column index & json_extract(...) partial expression index
    const descXinfo = db.prepare('PRAGMA index_xinfo("idx_journal_created_desc")').all();
    assert.equal(descXinfo[0].name, "created_ms");
    assert.equal(descXinfo[0].desc, 1);
    assert.equal(descXinfo[1].name, "id");
    assert.equal(descXinfo[1].desc, 0);

    const exprIdx = db
      .prepare("SELECT sql FROM sqlite_master WHERE type='index' AND name='idx_journal_cleanup_deadline'")
      .get();
    assert.match(exprIdx.sql, /json_extract\("state_json", '\$\.spec\.cleanupDeadlineMs'\) ASC/);
    db.prepare("INSERT INTO journal_entries (id, created_ms, state_json) VALUES (?, ?, ?)").run(
      "j-1",
      1000,
      '{"spec":{"cleanupDeadlineMs":5000}}',
    );
    const plan = db
      .prepare(
        `EXPLAIN QUERY PLAN SELECT id FROM journal_entries WHERE json_extract("state_json", '$.spec.cleanupDeadlineMs') = 5000`,
      )
      .all();
    assert.ok(
      plan.some((p) => String(p.detail).includes("idx_journal_cleanup_deadline")),
      `Expected query plan to use idx_journal_cleanup_deadline, got: ${JSON.stringify(plan)}`,
    );

    // 6. Schema diff detects sort-direction flip (ASC -> DESC)
    const flipSql = host.diff_index_dir_change_sql();
    assert.match(flipSql, /DROP INDEX IF EXISTS "idx_events_created"/);
    assert.match(flipSql, /CREATE INDEX IF NOT EXISTS "idx_events_created" ON "events" \("created_ms" DESC\)/);

    // 11. Verify v0.5.0 rich SQLite AST (ELitNum, json_type/array_length, AssignSub, json_each, WHEN EXISTS + CTE, DoUpdateSetWhere + RETURNING AS, chained QWithQuery/QWithNext, QSelectExists, QSelectFrom + json_group_array/json_object)
    const v5db = new DatabaseSync(":memory:");
    try {
      v5db.exec(host.v05_schema_sql());
      const up = v5db.prepare(host.v05_upsert_repo_sql());
      assert.deepEqual({ ...up.get("r1", "alice") }, { repoId: "r1", owner: "alice" });
      assert.deepEqual({ ...up.get("r2", "bob") }, { repoId: "r2", owner: "bob" });
      assert.equal(up.get("r1", "mallory"), undefined); // WHERE repos.owner = excluded.owner blocks hijack
      v5db.prepare("INSERT INTO revocations (id, rev, repo_ids) VALUES (?, ?, ?)").run("rev-1", 9007199254740991, '["r1"]');
      assert.equal(v5db.prepare("SELECT seq FROM revocations WHERE id = 'rev-1'").get().seq, 1);
      assert.equal(v5db.prepare("SELECT enabled FROM repos WHERE repo_id = 'r1'").get().enabled, 0);
      assert.equal(v5db.prepare("SELECT enabled FROM repos WHERE repo_id = 'r2'").get().enabled, 1);
      v5db.prepare("INSERT INTO retired (wf_id) VALUES (?)").run("wf-9");
      assert.throws(() => v5db.prepare("INSERT INTO intents (attempt_id) VALUES (?)").run("wf-9-12"), /retired workflow/);
      v5db.prepare("INSERT INTO intents (attempt_id) VALUES (?)").run("wf-10-1");
      assert.equal(v5db.prepare(host.v05_cte_exists_sql()).get("alice").hasEnabled, 1);
      const agg = JSON.parse(v5db.prepare(host.v05_json_agg_sql()).get().items);
      assert.deepEqual(agg, [{ id: "r1", en: 0 }, { id: "r2", en: 1 }]);
    } finally {
      v5db.close();
    }

    console.log("  [ddl]   4 migrations, table-rebuild CHECK widening, triggers (RAISE + NEW/OLD + WHEN EXISTS/CTE), DESC/json_extract indexes, v0.5.0 rich SQLite AST & JS-host {sql,params} verified against live SQLite");
  } finally {
    db.close();
  }
}

export function seedWranglerTakeoverTables(db) {
  db.exec(`
    CREATE TABLE d1_migrations (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT UNIQUE,
      applied_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL
    );
    INSERT INTO d1_migrations (name) VALUES ('0001-credit-ledger.sql');
    CREATE TABLE credit_ledger (
      entry_id TEXT PRIMARY KEY NOT NULL,
      delta INTEGER NOT NULL
    ) STRICT;
    INSERT INTO credit_ledger (entry_id, delta) VALUES ('e-seed', 10);
  `);
}

export function verifyWranglerTakeoverAndCustomLedger(db, stdout) {
  assert.match(
    stdout,
    /^MIGRATE wrangler1=applied:0002-credit-triggers\.sql\|skipped:0001-credit-ledger\.sql wrangler2=applied:\|skipped:0001-credit-ledger\.sql,0002-credit-triggers\.sql custom1=applied:0001_autopilot_init\.sql\|skipped: custom2=applied:\|skipped:0001_autopilot_init\.sql$/m,
  );
  // Pre-seeded Wrangler d1_migrations still has no checksum column and recorded only the pending migration
  const cols = db.prepare('PRAGMA table_info("d1_migrations")').all().map((c) => c.name);
  assert.deepEqual(cols, ["id", "name", "applied_at"]);
  const wrRows = db.prepare("SELECT name FROM d1_migrations ORDER BY name ASC").all().map((r) => r.name);
  assert.deepEqual(wrRows, ["0001-credit-ledger.sql", "0002-credit-triggers.sql"]);
  // Trigger installed by pending migration 0002-credit-triggers.sql is live on SQLite
  assert.throws(
    () => db.prepare("UPDATE credit_ledger SET delta = 99 WHERE entry_id = 'e-seed'").run(),
    /credit_ledger is append-only/,
  );
  // Custom per-stream checksum ledger table was created and populated
  const apRows = db.prepare("SELECT name, checksum FROM d1_migrations_autopilot").all();
  assert.equal(apRows.length, 1);
  assert.equal(apRows[0].name, "0001_autopilot_init.sql");
  assert.match(apRows[0].checksum, /^[0-9a-f]{8}$/);
  assert.ok(db.prepare("SELECT name FROM sqlite_master WHERE type='table' AND name='autopilot_stream_events'").get());
  console.log("  [mig]   native Wrangler d1_migrations takeover (no checksum + hyphenated names) & custom migrations_table verified against live SQLite");
}

function inspectSchemaState(db, tables) {
  const state = {};
  for (const t of tables) {
    const cols = db.prepare(`PRAGMA table_info("${t}")`).all().map((c) => ({
      name: c.name,
      type: c.type,
      notnull: c.notnull,
      dflt_value: c.dflt_value,
      pk: c.pk,
    }));
    const indexes = db
      .prepare(`PRAGMA index_list("${t}")`)
      .all()
      .filter((ix) => ix.origin === "c")
      .map((ix) => ({
        name: ix.name,
        unique: ix.unique,
        partial: ix.partial,
        cols: db.prepare(`PRAGMA index_info("${ix.name}")`).all().map((c) => c.name),
      }))
      .sort((a, b) => a.name.localeCompare(b.name));
    state[t] = { cols, indexes };
  }
  return state;
}

export async function runSpecAndDiffVerification(loadBendPolicy) {
  const host = await loadBendPolicy("platform/enablement/bend/spec_diff_host.bend");

  // Destructive-change safety guard & self-diff idempotence
  assert.equal(host.diff_v1_to_v2_is_safe(), true);
  assert.equal(host.diff_unguarded_is_destructive(), true);
  assert.match(host.diff_unguarded_preview(), /^-- WARNING: DESTRUCTIVE DROP COLUMN "accounts"\."plan_tier"/);
  assert.equal(host.diff_v2_self_steps_count(), 0);

  // Bend2 source emitter output check (typed Ddl.step_ddl constructors)
  const emittedBend = host.diff_v1_to_v2_bend();
  assert.match(emittedBend, /^# Generated migration: 0002_v1_to_v2\ndef m0002_v1_to_v2\(\) -> MigT\.Migration:/);
  assert.match(emittedBend, /Ddl\.migration\("0002", "v1_to_v2", \[/);
  assert.match(emittedBend, /Ddl\.step_ddl\(Ddl\.alter_rename_column\("accounts", "plan_tier", "tier"\)\)/);
  assert.match(emittedBend, /Ddl\.step_ddl\(Ddl\.drop_index_if_exists\("idx_accounts_plan"\)\)/);
  assert.match(emittedBend, /Ddl\.step_ddl\(Ddl\.create_index_if_not_exists\("idx_accounts_tier", "accounts", \["tier"\]\)\)/);

  // Topological FK sort: child listed before parent still creates accounts before runs & audit_log
  const topoInitSql = host.reverse_order_init_sql();
  assert.ok(topoInitSql.indexOf('CREATE TABLE IF NOT EXISTS "accounts"') < topoInitSql.indexOf('CREATE TABLE IF NOT EXISTS "runs"'));
  assert.ok(topoInitSql.indexOf('CREATE TABLE IF NOT EXISTS "accounts"') < topoInitSql.indexOf('CREATE TABLE IF NOT EXISTS "audit_log"'));
  const topoDropSql = host.reverse_order_drop_sql();
  assert.ok(topoDropSql.indexOf('DROP TABLE IF EXISTS "audit_log"') < topoDropSql.indexOf('DROP TABLE IF EXISTS "accounts"'));
  assert.ok(topoDropSql.indexOf('DROP TABLE IF EXISTS "runs"') < topoDropSql.indexOf('DROP TABLE IF EXISTS "accounts"'));

  // Deterministic 8-char hex migration checksum & structured DiffPlan JSON
  const csum = host.m0002_checksum();
  assert.match(csum, /^[0-9a-f]{8}$/);
  assert.equal(csum, host.m0002_checksum());
  const planJson = JSON.parse(host.diff_v1_to_v2_plan_json());
  assert.equal(planJson.filename, "0002_v1_to_v2.sql");
  assert.equal(planJson.checksum, csum);
  assert.equal(planJson.safe, true);
  assert.deepEqual(planJson.destructive, []);
  assert.equal(planJson.statements.length, 12);
  const unguardedJson = JSON.parse(host.diff_unguarded_plan_json());
  assert.equal(unguardedJson.safe, false);
  assert.deepEqual(unguardedJson.destructive, [{ kind: "drop_column", table: "accounts", column: "plan_tier" }]);

  // Result-based Decode + signed Int verification
  const probeResp = JSON.stringify({ ok: true, results: [{ results: [{ delta: -42, note: null, label: "not-a-nat" }] }] });
  assert.equal(host.decode_probe_results(probeResp), "-42|NULL|decode:label:expected_NAT_got_TEXT");

  const diffSql = host.diff_v1_to_v2_sql();
  assert.match(diffSql, /ALTER TABLE "accounts" RENAME COLUMN "plan_tier" TO "tier"/);
  assert.match(diffSql, /ALTER TABLE "accounts" ADD COLUMN "note" TEXT DEFAULT NULL/);
  assert.match(diffSql, /DROP INDEX IF EXISTS "idx_accounts_plan"/);
  assert.match(diffSql, /CREATE INDEX IF NOT EXISTS "idx_accounts_tier" ON "accounts" \("tier"\)/);
  assert.match(diffSql, /ALTER TABLE "runs" RENAME TO "__bend_rebuild_runs"/);
  assert.match(diffSql, /CREATE TABLE IF NOT EXISTS "audit_log"/);

  const migratedDb = new DatabaseSync(":memory:");
  const freshDb = new DatabaseSync(":memory:");
  try {
    // 1. Migrated DB: apply v1, seed rows via derived typed handles, apply diff(v1, v2)
    migratedDb.exec("PRAGMA foreign_keys = ON;");
    migratedDb.exec(host.v1_schema_sql());
    execPrepared(migratedDb, host.insert_account_v1_prepared("acct-1", "a@example.com", "pro"));
    execPrepared(migratedDb, host.insert_run_v1_prepared("run-1", "acct-1", "done", 80, true, 1000));
    execPrepared(migratedDb, host.insert_run_v1_prepared("run-2", "acct-1", "queued", 40, false, 0));
    // v1 rejects 'cancelled'
    assert.throws(() => execPrepared(migratedDb, host.insert_run_v1_prepared("run-c", "acct-1", "cancelled", 10, true, 1500)), /CHECK/);

    // Apply generated diff(v1, v2)
    migratedDb.exec("PRAGMA foreign_keys = OFF;");
    migratedDb.exec(diffSql);
    migratedDb.exec("PRAGMA foreign_keys = ON;");

    // Seeded rows survived rename + ADD COLUMN + 4-step table rebuild intact
    const mAcct = migratedDb.prepare("SELECT account_id, email, tier, note FROM accounts WHERE account_id='acct-1'").get();
    assert.deepEqual({ ...mAcct }, { account_id: "acct-1", email: "a@example.com", tier: "pro", note: null });
    const mRunsBefore = migratedDb.prepare("SELECT run_id, status, priority, finished_ms, summary FROM runs ORDER BY run_id").all();
    assert.equal(mRunsBefore.length, 2);
    assert.deepEqual({ ...mRunsBefore[0] }, { run_id: "run-1", status: "done", priority: 80, finished_ms: 1000, summary: null });
    assert.deepEqual({ ...mRunsBefore[1] }, { run_id: "run-2", status: "queued", priority: 40, finished_ms: null, summary: null });

    // Post-migration v2 constraints & new table work
    execPrepared(migratedDb, host.insert_run_v2_prepared("run-3", "acct-1", "cancelled", 20, true, 2000));
    execPrepared(migratedDb, host.insert_audit_v2_prepared("ev-1", "acct-1", "migrated"));
    // Partial unique index still blocks a second active (finished_ms IS NULL) run for acct-1
    assert.throws(() => execPrepared(migratedDb, host.insert_run_v2_prepared("run-dup", "acct-1", "running", 10, false, 0)), /UNIQUE/);
    // New audit_log FK enforced
    assert.throws(() => execPrepared(migratedDb, host.insert_audit_v2_prepared("ev-bad", "no-acct", "x")), /FOREIGN KEY/);

    // 2. Fresh v2 DB: apply v2 directly, seed same logical state, assert identical schema & behavior
    freshDb.exec("PRAGMA foreign_keys = ON;");
    freshDb.exec(host.v2_schema_sql());
    execPrepared(freshDb, host.insert_account_v2_prepared("acct-1", "a@example.com", "pro"));
    execPrepared(freshDb, host.insert_run_v2_prepared("run-1", "acct-1", "done", 80, true, 1000));
    execPrepared(freshDb, host.insert_run_v2_prepared("run-2", "acct-1", "queued", 40, false, 0));
    execPrepared(freshDb, host.insert_run_v2_prepared("run-3", "acct-1", "cancelled", 20, true, 2000));
    execPrepared(freshDb, host.insert_audit_v2_prepared("ev-1", "acct-1", "migrated"));
    assert.throws(() => execPrepared(freshDb, host.insert_run_v2_prepared("run-dup", "acct-1", "running", 10, false, 0)), /UNIQUE/);
    assert.throws(() => execPrepared(freshDb, host.insert_audit_v2_prepared("ev-bad", "no-acct", "x")), /FOREIGN KEY/);

    const tables = ["accounts", "runs", "audit_log"];
    assert.deepEqual(inspectSchemaState(migratedDb, tables), inspectSchemaState(freshDb, tables));
    assert.deepEqual(
      migratedDb.prepare("SELECT * FROM accounts ORDER BY account_id").all(),
      freshDb.prepare("SELECT * FROM accounts ORDER BY account_id").all(),
    );
    assert.deepEqual(
      migratedDb.prepare("SELECT * FROM runs ORDER BY run_id").all(),
      freshDb.prepare("SELECT * FROM runs ORDER BY run_id").all(),
    );
    assert.deepEqual(
      migratedDb.prepare("SELECT * FROM audit_log ORDER BY event_id").all(),
      freshDb.prepare("SELECT * FROM audit_log ORDER BY event_id").all(),
    );

    // 3. Verify checksum ledger + new Query AST features on live SQLite
    migratedDb.exec(host.ledger_init_sql());
    execPrepared(migratedDb, host.record_m2_checksum_prepared("2026-12-17T00:00:00Z"));
    const ledgerRows = execPrepared(migratedDb, host.list_checksums_prepared());
    assert.equal(ledgerRows.length, 1);
    assert.equal(ledgerRows[0].name, "0002_v1_to_v2.sql");
    assert.equal(ledgerRows[0].checksum, csum);

    // Bulk multi-row INSERT
    execPrepared(migratedDb, host.bulk_insert_audit_prepared());
    assert.equal(migratedDb.prepare("SELECT COUNT(*) AS c FROM audit_log").get().c, 3);

    // GROUP BY + HAVING + AVG + COUNT(DISTINCT)
    const grp = execPrepared(migratedDb, host.group_having_stats_prepared());
    assert.equal(grp.length, 1);
    assert.equal(grp[0].account_id, "acct-1");
    assert.equal(grp[0].distinct_statuses, 3);

    // LIKE + CASE WHEN + CAST + LOWER + UPPER + ||
    const exprRes = execPrepared(migratedDb, host.expr_showcase_prepared());
    assert.equal(exprRes.length, 1);
    assert.deepEqual({ ...exprRes[0] }, { tier_up: "PRO", domain_kind: "internal", tag: "42!" });

    // Table alias + EXISTS + UNION ALL
    const unionRes = execPrepared(migratedDb, host.exists_alias_union_prepared());
    assert.equal(unionRes.length, 4); // 1 account + 3 audit_log events

    // Partial-index upsert: ON CONFLICT("account_id") WHERE ("finished_ms" IS NULL) DO UPDATE
    execPrepared(migratedDb, host.partial_upsert_active_run_prepared("run-new", "acct-1", 99));
    const activeRun = migratedDb.prepare("SELECT run_id, status, priority FROM runs WHERE finished_ms IS NULL").get();
    assert.equal(activeRun.run_id, "run-2");
    assert.equal(activeRun.status, "running");
    assert.equal(activeRun.priority, 99);

    console.log("  [diff]  unified SchemaSpec + diff(v1, v2) + topo FK sort + checksum ledger + extended SQL AST + Result Decode verified against live SQLite");
  } finally {
    migratedDb.close();
    freshDb.close();
  }
}
