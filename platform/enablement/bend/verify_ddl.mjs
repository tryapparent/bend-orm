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

    console.log("  [ddl]   4 migrations, table-rebuild CHECK widening, partial index & JS-host {sql,params} verified against live SQLite");
  } finally {
    db.close();
  }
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
