# AGENTS.md

## Scope & Rules
- Public MIT Bend2 package (`tryapparent/bend-orm`, published on BendHub as `apparent-bend-orm`).
- Write all library code in **Bend2**; keep `scripts/verify.mjs` zero-dependency Node >= 22.18 (`node:sqlite` + `--experimental-transform-types`).
- Keep `orm.bend`, `schema.bend`, `LAWS.bend`, and `PROOF.bend` pure (`Base` only, zero `@unsafe` or foreign effects).
- Keep `d1.bend` (HTTP transport via `bend-kit-http`) isolated from the pure core.
- Never interpolate user values into SQL strings — all user data enters via `Ast.Val` (`?1..?N`), identifiers via `quote_ident`, static literals via `quote_lit`.

## Architecture & Bend2 Native Constraints
- `src/ast.bend` → `src/schema.bend` → `src/compile.bend` is a strictly layered DAG (no mutual def cycles).
- Keep `Ast.Expr` directly structurally recursive (no `List<&2, Expr>`) so `compile_expr` terminates structurally and `PROOF.bend` stays simple.
- Keep `Ast.Query` recursive (via `QWith`) so `comp.ts` boxes it to 1 word; unboxed multi-word `Query` values trip `comp.ts`'s `WIDE = 247` frame limit in large D1 batches.
- Every new AST/compiler construct must preserve `st_wf` (`next == 1 + len(params)`) in `LAWS.bend` and `PROOF.bend`, and be exercised against live SQLite in `tests/integration.bend` + `scripts/verify.mjs`.
- Re-export any new public module in `publish.bend` so BendHub bundles it.

## Packaging & Releases
- Keep `SPDX-License-Identifier: MIT` within the first 5 lines of `LICENSE` and `README.md` under 64 KiB (BendHub limits).
- Releases use SemVer tags (`vX.Y.Z`), which `.github/workflows/release.yml` maps to BendHub 4-part versions (`apparent-bend-orm@X.Y.Z.0`) using `secrets.BENDAI_KEY` (backed up in 1Password `Hermes` vault).
- Downstream repos like Plow can pin commits directly via GitHub raw SHA-256 digests so development never blocks on BendHub releases.

## Verification
Run before every commit/push:
```bash
node scripts/verify.mjs
```
(Optionally set `BEND_NATIVE_BUNDLE` to reuse a local cached Bend2 2.0.41 bundle.) CI (`.github/workflows/ci.yml`) must pass on `main`.
