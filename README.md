# bend-orm

A pure, typed SQLite query builder, Cloudflare D1 batch encoder/decoder, and formally verified SQL compiler for **Bend2** (native and JS).

Eliminate hand-written SQL strings, positional `?1..?N` placeholder drift, and boilerplate affine JSON row decoding.

## Value Stream Architecture

Organized around flat **Value Stream-Aligned** modules (Team Topologies), each with `features.json`, `enablement/verification.json`, and `enablement/verify.sh`:

| Value Stream | BendHub Facades | Dependencies | Purpose |
| --- | --- | --- | --- |
| `compiler/` | `orm.bend`, `ddl.bend`, `schema.bend`, `LAWS.bend`, `PROOF.bend` | `Base` only | Pure SQLite DML/DDL AST (`GROUP BY`/`HAVING`, `CASE`, `LIKE`, `CAST`, `EXISTS`, `UNION`, bulk `INSERT`, partial-index upserts, triggers with `RAISE`/`NEW`/`OLD`, `ASC`/`DESC` & expression indexes), unified `SchemaSpec` + `TriggerSpec` + nullability/signed `IntCol`, FK-sorted schema differ + typed Bend2 emitter, configurable checksum/Wrangler migration ledger & filename separators, fork-join `par_compile_all`, and 68 machine-checked proofs |
| `d1/` | `batch.bend`, `decode.bend`, `d1.bend` | `compiler/`, `bend-kit-bytes`, `bend-kit-json`, `bend-kit-http` | Parallel Cloudflare D1 batch JSON encoder, `Data`-kinded parallel row decoder (`par_map_rows`, `Result`-based `req_*`/`opt_*`), authenticated HTTP client (`D1Config`, Bearer auth, SQLite error classification, batch chunking), and configurable checksum / Wrangler-compatible `apply_pending_migrations_with` runner |
| `platform/` | — | Node >= 22.18, `clang` | Pinned Bend2 2.0.41 toolchain, static fork-join parallelism enforcer (`task_node`), live SQLite integration suite, and Bend2-authored Git hooks (`.githooks/pre-commit`, `.githooks/pre-push`) |

## Quickstart & Agent Recipes (`apparent-bend-orm@0.4.0.0`)

### 1. Single-Source-of-Truth Schema → DDL + Typed Query Handles
Define each table and column **once** in `Schema.table_spec`, then derive both SQLite `STRICT` DDL and typed query handles (`TextCol`, `NatCol`, `IntCol`, `U32Col`, `BoolCol`, and nullable `Null*Col`):

```bend
import Base
import apparent-bend-orm@0.4.0.0/compiler/ast.bend as Ast
import apparent-bend-orm@0.4.0.0/compiler/spec.bend as SpecT
import apparent-bend-orm@0.4.0.0/orm.bend as Orm
import apparent-bend-orm@0.4.0.0/ddl.bend as Ddl
import apparent-bend-orm@0.4.0.0/schema.bend as Schema
import apparent-bend-orm@0.4.0.0/batch.bend as Batch
import apparent-bend-orm@0.4.0.0/decode.bend as Decode
import apparent-bend-orm@0.4.0.0/d1.bend as D1

def col_id() -> SpecT.ColSpec: Schema.text_col_spec("account_id", [Ddl.primary_key(), Ddl.not_null()])
def col_email() -> SpecT.ColSpec: Schema.text_col_spec("email", [Ddl.not_null(), Ddl.unique()])
def col_note() -> SpecT.ColSpec: Schema.text_col_spec("note", [Ddl.default_null()])

def accounts_table() -> SpecT.TableSpec:
  Schema.table_spec("accounts", [col_id(), col_email(), col_note()], Nil{}, [
    Schema.index_spec("idx_accounts_email", ["email"])
  ])

# Derive DDL & typed query handles from the exact same TableSpec:
def init_sql() -> String:
  Schema.render_schema_spec_sql(True{}, Schema.schema_spec([accounts_table()]))

def upsert_account(id: String, email: String, note: Maybe<&2, String>) -> Ast.Query:
  +t : SpecT.TableSpec = accounts_table()
  Schema.upsert_pk(
    Schema.table_from_spec(t),
    [
      Schema.t_field(Schema.text_col_from_spec(t, col_id()), id),
      Schema.t_field(Schema.text_col_from_spec(t, col_email()), email),
      Schema.nt_field(Schema.null_text_col_from_spec(t, col_note()), note)
    ],
    [Schema.t_set_excluded(Schema.text_col_from_spec(t, col_email()))]
  )
```

### 2. Declarative Schema Diffing, Destructive Guards & Migration CLI
Diff `(v1, v2)` with explicit rename hints (`Ddl.rename_table`, `Ddl.rename_column`). `Ddl.diff_schema` automatically sorts tables topologically by `REFERENCES`, emits `ADD COLUMN` / `RENAME COLUMN` / index diffs or 4-step `CHECK`-widening table rebuilds, and flags any unguarded drops:

```bend
def plan_v2_json() -> String:
  plan = Ddl.diff_schema(schema_v1(), schema_v2(), [Ddl.rename_column("accounts", "plan_tier", "tier")], "0002", "v1_to_v2")
  Batch.encode_diff_plan_json("m0002_v1_to_v2", plan)
```

Use the installable zero-dependency **`bend-orm`** CLI (`npx github:tryapparent/bend-orm ...` or `node platform/enablement/bend/cli.mjs ...`) to inspect diffs, dry-run against live SQLite (`PRAGMA foreign_key_check` + fresh-`v2` parity), write Wrangler `d1_migrations/*.sql` files (exits `2` on unguarded destructive changes), or introspect an existing SQLite DB into Bend2 `SchemaSpec` code:

```bash
bend-orm diff my_schema.bend --fn plan_v2_json --format sql
bend-orm dry-run my_schema.bend --v1 v1_sql --diff plan_v2_json --v2 v2_sql
bend-orm write-sql my_schema.bend --fn plan_v2_json --out d1_migrations/
bend-orm pull .wrangler/state/v3/d1/miniflare-D1DatabaseObject/local.sqlite
```

For pure native Bend2 apps (zero Node/JS runtime), wire `D1.run_migration_cli_env` in `main()`:

```bend
def main() -> IO(U32):
  D1.run_migration_cli_env([m0001(), m0002()], Some{plan_v2()})
# Run with: BEND_ORM_CMD=status|apply|diff|sql|bend|json D1_URL=... D1_TOKEN=... ./migrate
```

### 3. Triggers, Expression/Sorted Indexes & Wrangler Takeover Runner
```bend
# Append-only trigger (RAISE(ABORT, ...)) + AFTER UPDATE OF trigger (OLD/NEW):
def trg_no_update() -> DdlT.DdlStmt:
  Ddl.create_trigger_if_not_exists("trg_ledger_no_update", Ddl.trig_before(), Ddl.trig_update(), "credit_ledger", None{}, [Ddl.trig_raise_abort("credit_ledger is append-only")])

# DESC sort order + json_extract(...) expression index:
def idx_cleanup() -> DdlT.DdlStmt:
  Ddl.create_partial_key_index(False{}, True{}, "idx_deadline", "sandbox_journal", [Ddl.ix_col_desc("created_ms"), Ddl.ix_expr_asc(Orm.json_extract(Orm.col("state_json"), "$.spec.cleanupDeadlineMs"))], Orm.is_not_null(Orm.json_extract(Orm.col("state_json"), "$.spec.cleanupDeadlineMs")))

# Take over a live Wrangler d1_migrations table (no checksum column, hyphenated filenames):
def migrate_wrangler(url: String, token: String, ts: String):
  D1.apply_pending_migrations_wrangler(D1.config_bearer(url, token), "d1_migrations", "-", [m0001(), m0002()], ts)

# Or use a per-stream checksum-verified ledger table:
def migrate_stream(url: String, token: String, ts: String):
  D1.apply_pending_migrations_in_table(D1.config_bearer(url, token), "d1_migrations_autopilot", [m0001()], ts)

# Result-returning row decoding with column-level error diagnostics:
# Decode.req_text(row, c_email) -> Done{String} | Fail{"decode:email:expected_TEXT_got_NULL"}
# Decode.opt_text(row, c_note)  -> Done{Maybe<String>}
# Decode.req_int(row, c_delta)  -> Done{SignedInt}
# D1.classify_sql_error(err)    -> ErrUnique | ErrForeignKey | ErrCheck | ErrNotNull | ErrBusy | ErrOther
```

### Agent Cheat Sheet (Bend2 Rules for Zero-Retry Codegen)
- **Top-down definition order**: define helper `def`s *before* callers (no forward references or mutual recursion; pass a continuation if needed).
- **No `match` on computed expressions**: `match` only scrutinizes a parameter or matched field — extract a small helper `def` for branching on `Bool` / `Maybe` / `Result`.
- **Affine reuse**: prefix `Data` parameters/bindings with `+` (e.g. `+t : SpecT.TableSpec`) when referenced more than once.
- **Native fork-join parallelism**: use `Par.par_batch` (closed `~leaf`) or `Par.par_batch_ctx` (runtime context) instead of linear list loops for batch work.

## Formal Guarantees (`LAWS.bend` & `PROOF.bend`)

- **Parameter-count conservation (`query_preserves_wf`)**: Universally proven by structural induction over all `Expr`, `SubQuery`, `Pred`, `SelectQuery`, `InsertSource`, `Conflict`, and `Query` ASTs — the next `?N` placeholder index is always `1 + len(params)`.
- **Batch arity (`compile_all_length`)**: Compiling a list of `N` queries always yields `N` `SqlStmt`s.
- **Identifier & literal quoting**: Every table/column/alias identifier is double-quoted (`"..."`, doubling internal `"`), and static string literals are single-quoted (`'...'`, doubling internal `'`).
- **Injection isolation**: User values enter exclusively through `Val` (`EParam`), which always compiles to `?N` placeholders with values isolated in `params`.

## Reference ORMs & Design Inspiration

`bend-orm` draws from the strongest patterns across widely used and well-loved ORMs and typed SQL builders, while intentionally avoiding traditional ORM footguns (implicit change tracking, lazy-loaded N+1 queries, opaque runtime query engines, and reflection).

### Mainstream Reference Collection

| Library | Language | Category | What Developers Love | Pitfalls to Avoid |
| --- | --- | --- | --- | --- |
| [**Drizzle ORM**](https://github.com/drizzle-team/drizzle-orm) | TypeScript | Code-first ORM + SQL-like builder | "If you know SQL, you know Drizzle"; 1:1 SQL surface, tiny footprint, great edge/serverless cold starts | Weak compile-time clause rejection compared to a typed AST; migration diffing rough edges |
| [**Kysely**](https://github.com/kysely-org/kysely) | TypeScript | Pure type-safe SQL query builder | Zero magic, immutable composable AST, exact type inference across joins/aliases/CTEs/subqueries | Bring-your-own schema/migrations; verbose for boilerplate CRUD |
| [**Prisma**](https://github.com/prisma/prisma) | TypeScript | Schema-first ORM + migrations | Best-in-class onboarding, single declarative schema contract, ergonomic nested writes & migrations | Heavy query-engine runtime/cold starts; awkward escape hatch for complex analytical SQL |
| [**SQLx**](https://github.com/transact-rs/sqlx) | Rust | Async SQL toolkit | Real SQL checked against the live/cached DB schema at compile time; zero ORM abstraction tax | No relation-graph layer; compile-time DB/offline cache maintenance; dynamic filtering is clunky |
| [**Diesel**](https://github.com/diesel-rs/diesel) | Rust | Compile-time type-safe DSL & ORM | Strongest compile-time relational checks in mainstream systems languages; zero-cost runtime | Cryptic trait-bound compiler errors; dynamic queries require boxing (`into_boxed()`) |
| [**SeaORM / SeaQuery**](https://github.com/SeaQL/sea-orm) ([SeaQuery](https://github.com/SeaQL/sea-query)) | Rust | Layered ORM over pure SQL AST | Clean separation between a dialect-neutral SQL AST (`SeaQuery`) and higher-level entities (`SeaORM`) | More checks deferred to runtime than Diesel; verbose `ActiveModel` (`Set`/`NotSet`) updates |
| [**sqlc**](https://github.com/sqlc-dev/sqlc) | Go (+ multi-lang) | SQL-first static code generator | Write plain `.sql` migrations + queries, generate zero-overhead typed functions; DBA & LLM friendly | Dynamic optional filters require SQL workarounds; external codegen loop |
| [**Ecto**](https://github.com/elixir-ecto/ecto) | Elixir | Functional data mapper + query DSL | Complete separation of pure data (`Query`, `Changeset`) from I/O (`Repo`); zero hidden N+1 queries | Verbose multi-step transactions (`Ecto.Multi`); explicit preloads surprise ActiveRecord users |
| [**SQLAlchemy 2.0**](https://github.com/sqlalchemy/sqlalchemy) | Python | Dual-layer SQL Core + Data Mapper | Unified `select()` expression AST + native `Mapped[T]` typing; supports full SQL (CTEs, windows) | Tuple-vs-scalar `Row` traps; large legacy 1.x vs. 2.x idiom split |
| [**EF Core + LINQ**](https://github.com/dotnet/efcore) | C# / .NET | Language-integrated ORM + Unit of Work | Native expression-tree readability, IDE refactoring, composable `IQueryable<T>` | Default change-tracking overhead (`.AsNoTracking()`), lazy-loading N+1, opaque generated SQL |
| [**Ent**](https://github.com/ent/ent) | Go | Graph-oriented schema-as-code ORM | Strongly typed graph traversals and safe large-scale schema refactors | Heavy codegen footprint for small services |

### Functional & Strongly-Typed Precedents

- [**Rel8**](https://github.com/circuithub/rel8) / [**Opaleye**](https://github.com/tomjaguarpaw/haskell-opaleye) (*Haskell*) — Higher-Kinded Data (`Row f`) so a single schema definition serves as query expressions, decoded records, and null-lifted `LEFT JOIN` targets.
- [**Doobie**](https://github.com/typelevel/doobie) & [**ZIO Quill**](https://github.com/zio/zio-quill) (*Scala*) — Pure composable DB programs (`ConnectionIO[A]`) decoupled from execution, and compile-time SQL translation.
- [**Caqti**](https://github.com/paurkedal/ocaml-caqti) & [**Petrol**](https://github.com/Gbury/petrol) (*OCaml*) — Typed parameter/result combinators and GADT-checked SQL DSLs.

### Principles Carried Into `bend-orm`

1. **Pure queries, explicit I/O boundary** *(Ecto, Doobie)* — `orm.bend` builds immutable `Ast.Query` values with zero side effects; execution happens only at `d1.bend` (`IO`).
2. **SQL-shaped, parameterized AST separated from transport** *(Drizzle, Kysely, SeaQuery)* — queries mirror SQL 1:1 and compile to `SqlStmt{sql, params}` with automatic `?1..?N` numbering and a proven parameter-count invariant (`LAWS.bend` / `PROOF.bend`).
3. **Explicit raw-SQL escape hatch** *(SQLx, Kysely, Drizzle)* — `Orm.raw(sql, params)` guarantees you never hit a brick wall on vendor-specific SQL.
4. **No hidden magic** — no implicit change tracking, no lazy-loaded associations, no reflection, and no opaque runtime query engine.

## Verification & Git Hooks

Requires Node.js >= 22.18 (for built-in `node:sqlite` and `--experimental-transform-types`) and `clang`:

```bash
node platform/enablement/git/install.mjs   # activate .githooks/pre-commit & pre-push
node platform/enablement/git/verify.mjs    # verify Bend2 Git policy hooks
node platform/enablement/bend/verify.mjs   # verify all streams, 68 proofs, fork-join sites & live SQLite
```

Or run any value stream individually: `bash compiler/enablement/verify.sh`, `bash d1/enablement/verify.sh`, `bash platform/enablement/verify.sh`.

This verifies:
1. Bend2-authored Git policy (`platform/enablement/git/policy.bend`: single-stream commit scope, Bend2-first source rule, directory width, source size budget, BendHub `LICENSE`/`README.md` caps)
2. Typechecking across all modules (`compiler/*`, `d1/*`, root facades, `publish.bend`, `platform/enablement/bend/ddl_host.bend`, `platform/enablement/bend/spec_diff_host.bend`, `platform/enablement/bend/integration.bend`)
3. Full proof verification of all 68 laws in `LAWS.bend` / `PROOF.bend` (0 TODOs, 0 unfilled laws, 0 foreign effects)
4. Static parallel fork-join enforcement (`>= 1` first-party `task_node` fork site in generated C) + native `clang -O3` build
5. Live end-to-end execution of 30 native HTTP SQLite/D1 statements, 4 declarative DDL/table-rebuild migrations, and unified `SchemaSpec` + `diff(v1, v2)` migrations (rename hint, `ADD COLUMN`, index diff, 4-step `CHECK`-widening table rebuild, fresh-`v2` parity) against SQLite.

## Publishing to BendHub (CI/CD & Manual)

> Note: BendHub reserves package names shorter than 12 characters for auction, so this repo publishes under **`apparent-bend-orm`**.

### Automated CI/CD Release (SemVer)
Push a standard SemVer tag (`vMAJOR.MINOR.PATCH`, starting at `v0.0.1`) or run the **Release to BendHub** workflow manually once `BENDAI_KEY` is configured as a repository secret:

```bash
git tag v0.0.1
git push origin v0.0.1
```

[`.github/workflows/release.yml`](.github/workflows/release.yml) automatically maps SemVer `vX.Y.Z` to BendHub's 4-part version `X.Y.Z.0` (e.g., `v0.0.1` → `apparent-bend-orm@0.0.1.0`), runs `node scripts/verify.mjs`, publishes `publish.bend` to `hub.bend-lang.org`, verifies the published `0x...` content hash is reachable, and creates a GitHub Release with import snippets.

### Manual Publish
```bash
bend login
bend publish.bend --publish apparent-bend-orm@0.0.1.0
```

## License

MIT — see [LICENSE](LICENSE).
