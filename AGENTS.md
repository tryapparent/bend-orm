# AGENTS.md

1. You are only done when changes are verified and green on CI/CD.
2. All library and policy code must be written in **Bend2**, structured for **parallel execution** using balanced fork-join trees (`compiler/parallel.bend`, `a b = f(left) f(right)`); migrate what you touch.
3. Follow **Value Stream-Aligned Architecture** (Team Topologies): flat value streams at repo root (`compiler/`, `d1/`, `platform/`), each with `features.json`, `enablement/verification.json`, and `enablement/verify.sh`. Keep commits scoped to one value stream.
4. Credentials live in 1Password (`Hermes` vault); never print secrets.

## Architecture & Native Constraints
- `compiler/` — pure SQLite AST, typed `Table`/`Col` schemas, fork-join parallel batch compiler (`par_compile_all`), and `LAWS.bend`/`PROOF.bend` (`Base` only, zero `@unsafe` or foreign effects).
- `d1/` — Cloudflare D1 batch JSON encoder, `Data`-kinded parallel row decoder (`par_map_rows`), and native HTTP client (`bend-kit-http`).
- `platform/` — pinned Bend2 2.0.41 toolchain, static fork-join parallelism enforcer (`>= 1` first-party `task_node`), live SQLite integration suite, and Bend2-authored Git hooks (`platform/enablement/git/policy.bend`).
- Keep `Ast.Expr` directly structurally recursive (no `List<&2, Expr>`) and `Ast.Query` recursive (via `QWith`) so `comp.ts` boxes `Query` to 1 word and never hits `WIDE = 247` in large batches.
- Never interpolate user values into SQL text — values enter strictly through `Ast.Val` (`?1..?N`), identifiers via `quote_ident`, static literals via `quote_lit`.
- Every AST/compiler change must extend `LAWS.bend`/`PROOF.bend` (`0 TODOs`, `0 unfilled laws`) and pass live SQLite integration.
- Keep `SPDX-License-Identifier: MIT` in the top 5 lines of `LICENSE` and `README.md` under 64 KiB (BendHub limits).

## Local Setup & Verification
```bash
node platform/enablement/git/install.mjs   # activates .githooks/pre-commit & pre-push
node platform/enablement/git/verify.mjs    # tests Bend2 Git policy hooks
node platform/enablement/bend/verify.mjs   # runs all streams, 27 proofs, fork-join check & live SQLite
```
SemVer tags (`vX.Y.Z`) publish `apparent-bend-orm@X.Y.Z.0` to `hub.bend-lang.org` via `.github/workflows/release.yml`.
