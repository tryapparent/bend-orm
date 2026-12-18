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

function toTarget(modPath) {
  return isAbsolute(modPath) ? modPath : resolve(process.cwd(), modPath);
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

function bendStr(s) {
  return JSON.stringify(String(s));
}

function fkActionBend(act) {
  const u = String(act || "").toUpperCase();
  if (u === "CASCADE") return "Ddl.fk_cascade()";
  if (u === "RESTRICT") return "Ddl.fk_restrict()";
  if (u === "SET NULL") return "Ddl.fk_set_null()";
  if (u === "SET DEFAULT") return "Ddl.fk_set_default()";
  return null;
}

function colSpecFn(sqlType) {
  const u = String(sqlType || "").toUpperCase();
  if (u.includes("INT")) return "Schema.int_col_spec";
  if (u.includes("REAL") || u.includes("FLOA") || u.includes("DOUB")) return "Schema.real_col_spec";
  if (u.includes("BLOB")) return "Schema.blob_col_spec";
  return "Schema.text_col_spec";
}

function defaultConstraintBend(dflt) {
  if (dflt === null || dflt === undefined) return null;
  const s = String(dflt).trim();
  if (/^NULL$/i.test(s)) return "Ddl.default_null()";
  if (/^'(.*)'$/s.test(s)) return `Ddl.default_text(${bendStr(s.slice(1, -1).replace(/''/g, "'"))})`;
  if (/^\d+$/.test(s)) return `Ddl.default_nat(${s}n)`;
  if (/^-\d+$/.test(s)) return `Ddl.default_neg(${s.slice(1)}n)`;
  return null;
}

function pullSchemaBend(dbPath) {
  const db = new DatabaseSync(dbPath, { readOnly: true });
  try {
    const tables = db
      .prepare("SELECT name, sql FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'd1_migrations%' ORDER BY name")
      .all();
    const lines = [
      "import Base",
      "import apparent-bend-orm@0.4.0.0/compiler/spec.bend as SpecT",
      "import apparent-bend-orm@0.4.0.0/ddl.bend as Ddl",
      "import apparent-bend-orm@0.4.0.0/schema.bend as Schema",
      "",
    ];
    const tableFns = [];
    for (const { name, sql } of tables) {
      const fn = `table_${name.replace(/[^A-Za-z0-9_]/g, "_")}`;
      tableFns.push(`${fn}()`);
      const cols = db.prepare(`PRAGMA table_info("${name}")`).all();
      const fks = db.prepare(`PRAGMA foreign_key_list("${name}")`).all();
      const ixs = db
        .prepare(`PRAGMA index_list("${name}")`)
        .all()
        .filter((ix) => ix.origin === "c")
        .sort((a, b) => a.name.localeCompare(b.name));
      const pkCols = cols.filter((c) => c.pk > 0).sort((a, b) => a.pk - b.pk);
      const isCompositePk = pkCols.length > 1;
      const singleFkByCol = new Map();
      for (const fk of fks) {
        if (!singleFkByCol.has(fk.from)) singleFkByCol.set(fk.from, fk);
      }
      const colLines = cols.map((c) => {
        const cs = [];
        if (c.pk === 1 && !isCompositePk) cs.push("Ddl.primary_key()");
        if (c.notnull) cs.push("Ddl.not_null()");
        const dflt = defaultConstraintBend(c.dflt_value);
        if (dflt) cs.push(dflt);
        const fk = singleFkByCol.get(c.name);
        if (fk) {
          const onDel = fkActionBend(fk.on_delete);
          cs.push(
            onDel
              ? `Ddl.references_on_delete(${bendStr(fk.table)}, ${bendStr(fk.to)}, ${onDel})`
              : `Ddl.references(${bendStr(fk.table)}, ${bendStr(fk.to)})`,
          );
        }
        const csStr = cs.length ? `[${cs.join(", ")}]` : "Nil{}";
        return `      ${colSpecFn(c.type)}(${bendStr(c.name)}, ${csStr})`;
      });
      const tcList = isCompositePk ? `[Ddl.pk([${pkCols.map((c) => bendStr(c.name)).join(", ")}])]` : "Nil{}";
      const ixLines = ixs.map((ix) => {
        const ixCols = db.prepare(`PRAGMA index_info("${ix.name}")`).all().map((c) => bendStr(c.name));
        const ctor = ix.unique ? "Schema.unique_index_spec" : "Schema.index_spec";
        return `      ${ctor}(${bendStr(ix.name)}, [${ixCols.join(", ")}])`;
      });
      const isStrict = /\bSTRICT\s*$/i.test(String(sql || ""));
      const tableCtor = isStrict ? "Schema.table_spec" : "Schema.table_spec_non_strict";
      lines.push(`def ${fn}() -> SpecT.TableSpec:`);
      lines.push(`  ${tableCtor}(`);
      lines.push(`    ${bendStr(name)},`);
      lines.push(`    [\n${colLines.join(",\n")}\n    ],`);
      lines.push(`    ${tcList},`);
      lines.push(ixLines.length ? `    [\n${ixLines.join(",\n")}\n    ]` : "    Nil{}");
      lines.push("  )");
      lines.push("");
    }
    lines.push("def pulled_schema() -> SpecT.SchemaSpec:");
    lines.push(tableFns.length ? `  Schema.schema_spec([${tableFns.join(", ")}])` : "  Schema.schema_spec(Nil{})");
    return `${lines.join("\n")}\n`;
  } finally {
    db.close();
  }
}

function usage() {
  console.error(`bend-orm migration CLI

Usage:
  bend-orm diff <module.bend> --fn <plan_json_fn> [--format json|sql|bend] [--allow-destructive]
  bend-orm write-sql <module.bend> --fn <plan_json_fn> --out <dir> [--allow-destructive]
  bend-orm dry-run <module.bend> --v1 <v1_sql_fn> --diff <plan_json_fn> [--v2 <v2_sql_fn>] [--allow-destructive]
  bend-orm pull <db.sqlite>
`);
}

async function main() {
  const { cmd, modPath, flags } = parseArgs(process.argv.slice(2));
  if (!cmd || !modPath || flags.help) {
    usage();
    process.exit(flags.help ? 0 : 1);
  }
  if (cmd === "pull") {
    process.stdout.write(pullSchemaBend(toTarget(modPath)));
    return;
  }
  const mod = await loadBendPolicy(toTarget(modPath));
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
