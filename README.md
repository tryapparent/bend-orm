# bend-orm

A pure, typed SQLite query builder, Cloudflare D1 batch encoder/decoder, and formally verified SQL compiler for **Bend2** (native and JS).

Eliminate hand-written SQL strings, positional `?1..?N` placeholder drift, and boilerplate affine JSON row decoding.

## Modules

| Module | Dependencies | Purpose |
| --- | --- | --- |
| `orm.bend` | `Base` only | Typed SQLite query builder (`SELECT`, `DISTINCT`, `INNER`/`LEFT JOIN`, `IN`/`NOT IN`, `INSERT`, `UPDATE`, `DELETE`, `ON CONFLICT`, `RETURNING`, `LIMIT`/`OFFSET`, `COUNT(*)`, subqueries, `json_extract`, `COALESCE`, `NULLIF`, `MAX`, `SUM`, etc.) + compiler to `SqlStmt{sql, params}` |
| `schema.bend` | `orm.bend` (`Base` only) | Drizzle/Kysely-style typed `Table` + `TextCol`/`NatCol`/`U32Col`/`BoolCol` descriptors shared across queries and row decoders |
| `batch.bend` | `orm.bend`, `bend-kit-bytes`, `bend-kit-json` | Encodes queries/batches into Cloudflare D1 `{ "statements": [{ "sql", "params" }] }` JSON |
| `decode.bend` | `bend-kit-bytes`, `bend-kit-json` | Parses D1 batch responses into `Data`-kinded (`&2`) `Row`/`Cell` values with string or typed-column (`get_text`, `get_nat`, `get_u32`, `get_bool`) lookups |
| `d1.bend` | `batch.bend`, `decode.bend`, `bend-kit-http` | Native HTTP client (`exec_one_at`, `exec_batch_at`, `exec_batch_env`) for Cloudflare D1 batch gateways |
| `LAWS.bend` & `PROOF.bend` | `Base` only | 27 machine-checked Bend2 proofs (parameter-count conservation over all ASTs, empty `IN` safety, identifier quoting, injection isolation) |

## Quick Example

```bend
import Base
import apparent-bend-orm@0.0.1.0/src/ast.bend as Ast
import apparent-bend-orm@0.0.1.0/orm.bend as Orm
import apparent-bend-orm@0.0.1.0/d1.bend as D1
import apparent-bend-orm@0.0.1.0/decode.bend as Decode

def upsert_span(span_id: String, repo_id: String, workflow: String, attempt: Nat, ingested_ms: Nat) -> Ast.Query:
  Orm.on_conflict_do_nothing(
    Orm.insert("agent_spans", [
      Orm.field_text("span_id", span_id),
      Orm.field_text("repository_id", repo_id),
      Orm.field_text("workflow_or_tool", workflow),
      Orm.field_nat("attempt", attempt),
      Orm.field_nat("ingested_ms", ingested_ms)
    ]),
    ["span_id"]
  )

def list_spans(repo_id: String, limit: Nat) -> Ast.Query:
  Orm.with_limit_nat(
    Orm.with_order(
      Orm.with_where(
        Orm.select("agent_spans", ["span_id", "workflow_or_tool", "attempt"]),
        Orm.col_eq_text("repository_id", repo_id)
      ),
      [Orm.desc("ingested_ms")]
    ),
    limit
  )

def run(repo_id: String) -> IO(Result<&2, &2, String, Decode.BatchResponse>):
  D1.exec_batch_env("D1_BATCH_URL", "http://d1.internal/batch", [
    upsert_span("sp-1", repo_id, "ci.yml", 1n, 1700000000n),
    list_spans(repo_id, 20n)
  ])
```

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

## Verification

Requires Node.js >= 22.18 (for built-in `node:sqlite` and `--experimental-transform-types`) and `clang`:

```bash
node scripts/verify.mjs
```

This runs:
1. Typechecking across all modules (`orm.bend`, `schema.bend`, `batch.bend`, `decode.bend`, `d1.bend`, `publish.bend`, `tests/integration.bend`)
2. Full proof verification of all 27 laws in `LAWS.bend` / `PROOF.bend` (0 TODOs, 0 unfilled laws, 0 foreign effects)
3. Native Bend2-to-C-to-binary compilation (`clang -O3`) of `tests/integration.bend`
4. Live end-to-end execution of 30 real SQLite/D1 statements (typed `Table`/`Col` schemas, `INNER JOIN`, `IN` / empty `IN`, `COUNT(*)`, `LIMIT`/`OFFSET`, upserts, `COALESCE`, `NULLIF`, `MAX`, `json_extract` optimistic locking, correlated scalar/tuple subqueries, `RETURNING`, `DELETE`, SQL-injection isolation, and `Decode` row round-trips) over HTTP against SQLite.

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
