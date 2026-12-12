# bend-orm

A pure, typed SQLite query builder, Cloudflare D1 batch encoder/decoder, and formally verified SQL compiler for **Bend2** (native and JS).

Eliminate hand-written SQL strings, positional `?1..?N` placeholder drift, and boilerplate affine JSON row decoding.

## Modules

| Module | Dependencies | Purpose |
| --- | --- | --- |
| `orm.bend` | `Base` only | Typed SQLite query builder (`SELECT`, `INSERT`, `UPDATE`, `DELETE`, `ON CONFLICT`, `RETURNING`, subqueries, `json_extract`, `COALESCE`, `NULLIF`, `MAX`, `SUM`, etc.) + compiler to `SqlStmt{sql, params}` |
| `batch.bend` | `orm.bend`, `bend-kit-bytes`, `bend-kit-json` | Encodes queries/batches into Cloudflare D1 `{ "statements": [{ "sql", "params" }] }` JSON |
| `decode.bend` | `bend-kit-bytes`, `bend-kit-json` | Parses D1 batch responses into `Data`-kinded (`&2`) `Row`/`Cell` values with typed `row_text`, `row_nat`, `row_u32`, `row_bool` lookups |
| `d1.bend` | `batch.bend`, `decode.bend`, `bend-kit-http` | Native HTTP client (`exec_one_at`, `exec_batch_at`, `exec_batch_env`) for Cloudflare D1 batch gateways |
| `LAWS.bend` & `PROOF.bend` | `Base` only | 23 machine-checked Bend2 proofs (parameter-count conservation over all ASTs, identifier quoting, injection isolation) |

## Quick Example

```bend
import Base
import bend-orm@0.1.0.0/src/ast.bend as Ast
import bend-orm@0.1.0.0/orm.bend as Orm
import bend-orm@0.1.0.0/d1.bend as D1
import bend-orm@0.1.0.0/decode.bend as Decode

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

## Verification

Requires Node.js >= 22.18 (for built-in `node:sqlite` and `--experimental-transform-types`) and `clang`:

```bash
node scripts/verify.mjs
```

This runs:
1. Typechecking across all modules (`orm.bend`, `batch.bend`, `decode.bend`, `d1.bend`, `publish.bend`, `tests/integration.bend`)
2. Full proof verification of all 23 laws in `LAWS.bend` / `PROOF.bend` (0 TODOs, 0 unfilled laws, 0 foreign effects)
3. Native Bend2-to-C-to-binary compilation (`clang -O3`) of `tests/integration.bend`
4. Live end-to-end execution of 24 real SQLite/D1 statements (upserts, `COALESCE`, `NULLIF`, `MAX`, `json_extract` optimistic locking, correlated scalar/tuple subqueries, `RETURNING`, `DELETE`, SQL-injection isolation, and `Decode` row round-trips) over HTTP against SQLite.

## Publishing to BendHub

```bash
bend login
bend publish.bend --publish bend-orm@0.1.0.0
```

## License

MIT — see [LICENSE](LICENSE).
