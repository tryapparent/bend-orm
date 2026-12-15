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
