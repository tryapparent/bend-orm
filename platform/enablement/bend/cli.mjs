#!/usr/bin/env node
import { mkdirSync, writeFileSync } from "node:fs";
import { isAbsolute, join, relative, resolve } from "node:path";
import { DatabaseSync } from "node:sqlite";
import { loadBendPolicy, rootDir } from "./verify.mjs";

function parseArgs(argv) {
  const cmd = argv[0];
  const modPath = argv[1];
  const flags = {};
  for (let i = 2; i < argv.length; i++) {
    const a = argv[i];
    if (a.startsWith("--")) {
      const k = a.slice(2);
      if (i + 1 < argv.length && !argv[i + 1].startsWith("--")) {
        flags[k] = argv[++i];
      } else {
        flags[k] = true;
      }
    }
  }
  return { cmd, modPath, flags };
}

function toRel(modPath) {
  const abs = isAbsolute(modPath) ? modPath : resolve(process.cwd(), modPath);
  return relative(rootDir, abs);
}

function checkDestructive(plan, allowDestructive) {
  if (plan.safe || allowDestructive) return true;
  console.error(`BLOCKED: ${plan.filename} contains ${plan.destructive.length} destructive change(s):`);
  for (const d of plan.destructive) {
    if (d.kind === "drop_table") {
      console.error(`  - DROP TABLE "${d.table}" (pass Ddl.rename_table if this is a rename, or --allow-destructive)`);
    } else {
      console.error(`  - DROP COLUMN "${d.table}"."${d.column}" (pass Ddl.rename_column if this is a rename, or --allow-destructive)`);
    }
  }
  return false;
}

function inspectDb(db) {
  const tables = db
    .prepare("SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name")
    .all()
    .map((r) => r.name);
  const out = {};
  for (const t of tables) {
    out[t] = {
      cols: db.prepare(`PRAGMA table_info("${t}")`).all().map((c) => ({
        name: c.name,
        type: c.type,
        notnull: c.notnull,
        dflt_value: c.dflt_value,
        pk: c.pk,
      })),
      indexes: db
        .prepare(`PRAGMA index_list("${t}")`)
        .all()
        .filter((ix) => ix.origin === "c")
        .map((ix) => ({
          name: ix.name,
          unique: ix.unique,
          partial: ix.partial,
          cols: db.prepare(`PRAGMA index_info("${ix.name}")`).all().map((c) => c.name),
        }))
        .sort((a, b) => a.name.localeCompare(b.name)),
    };
  }
  return out;
}

function usage() {
  console.error(`bend-orm migration CLI

Usage:
  cli.mjs diff <module.bend> --fn <plan_json_fn> [--format json|sql|bend] [--allow-destructive]
  cli.mjs write-sql <module.bend> --fn <plan_json_fn> --out <dir> [--allow-destructive]
  cli.mjs dry-run <module.bend> --v1 <v1_sql_fn> --diff <plan_json_fn> [--v2 <v2_sql_fn>] [--allow-destructive]
`);
}

async function main() {
  const { cmd, modPath, flags } = parseArgs(process.argv.slice(2));
  if (!cmd || !modPath || flags.help) {
    usage();
    process.exit(flags.help ? 0 : 1);
  }
  const mod = await loadBendPolicy(toRel(modPath));
  const allowDestructive = Boolean(flags["allow-destructive"]);

  if (cmd === "diff") {
    const fn = flags.fn;
    if (!fn || typeof mod[fn] !== "function") {
      throw Error(`Missing or unknown --fn "${fn ?? ""}" in ${modPath}`);
    }
    const plan = JSON.parse(mod[fn]());
    const fmt = flags.format || "json";
    if (fmt === "sql") process.stdout.write(plan.sql);
    else if (fmt === "bend") process.stdout.write(plan.bend);
    else console.log(JSON.stringify(plan, null, 2));
    if (!checkDestructive(plan, allowDestructive)) process.exit(2);
    return;
  }

  if (cmd === "write-sql") {
    const fn = flags.fn;
    const outDir = flags.out;
    if (!fn || typeof mod[fn] !== "function") throw Error(`Missing or unknown --fn "${fn ?? ""}"`);
    if (!outDir) throw Error("Missing --out <dir>");
    const plan = JSON.parse(mod[fn]());
    if (!checkDestructive(plan, allowDestructive)) process.exit(2);
    mkdirSync(outDir, { recursive: true });
    const target = join(outDir, plan.filename);
    writeFileSync(target, plan.sql, "utf8");
    console.log(JSON.stringify({ written: target, checksum: plan.checksum, statements: plan.statements.length }));
    return;
  }

  if (cmd === "dry-run") {
    const v1Fn = flags.v1;
    const diffFn = flags.diff;
    const v2Fn = flags.v2;
    if (!v1Fn || typeof mod[v1Fn] !== "function") throw Error(`Missing or unknown --v1 "${v1Fn ?? ""}"`);
    if (!diffFn || typeof mod[diffFn] !== "function") throw Error(`Missing or unknown --diff "${diffFn ?? ""}"`);
    const plan = JSON.parse(mod[diffFn]());
    if (!checkDestructive(plan, allowDestructive)) process.exit(2);

    const db = new DatabaseSync(":memory:");
    try {
      db.exec("PRAGMA foreign_keys = ON;");
      db.exec(mod[v1Fn]());
      db.exec("PRAGMA foreign_keys = OFF;");
      db.exec(plan.sql);
      db.exec("PRAGMA foreign_keys = ON;");
      const fkViolations = db.prepare("PRAGMA foreign_key_check").all();
      if (fkViolations.length > 0) {
        throw Error(`PRAGMA foreign_key_check failed: ${JSON.stringify(fkViolations)}`);
      }
      let parity = null;
      if (v2Fn) {
        if (typeof mod[v2Fn] !== "function") throw Error(`Unknown --v2 "${v2Fn}"`);
        const fresh = new DatabaseSync(":memory:");
        try {
          fresh.exec("PRAGMA foreign_keys = ON;");
          fresh.exec(mod[v2Fn]());
          const a = JSON.stringify(inspectDb(db));
          const b = JSON.stringify(inspectDb(fresh));
          parity = a === b;
          if (!parity) throw Error("Migrated schema does not match fresh v2 schema");
        } finally {
          fresh.close();
        }
      }
      console.log(
        JSON.stringify({
          ok: true,
          filename: plan.filename,
          checksum: plan.checksum,
          statements: plan.statements.length,
          fk_violations: 0,
          v2_parity: parity,
        }),
      );
    } finally {
      db.close();
    }
    return;
  }

  usage();
  process.exit(1);
}

main().catch((err) => {
  console.error(`bend-orm cli error: ${err.message}`);
  process.exit(1);
});
