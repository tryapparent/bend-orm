import Base
import ./compiler/ast.bend as Ast
import ./compiler/ddl.bend as Ddl
import ./compiler/diff.bend as Diff
import ./compiler/migrate.bend as Mig
import ./d1/batch.bend as B

def encode_prepared_stmt(stmt: Ast.SqlStmt) -> String: B.encode_prepared_stmt(stmt)
def encode_prepared_query(q: Ast.Query) -> String: B.encode_prepared_query(q)
def encode_prepared_ddl(d: Ddl.DdlStmt) -> String: B.encode_prepared_ddl(d)
def encode_stmts(stmts: List<&2, Ast.SqlStmt>) -> String: B.encode_stmts(stmts)
def encode_stmt(stmt: Ast.SqlStmt) -> String: B.encode_stmt(stmt)
def encode_batch(qs: List<&2, Ast.Query>) -> String: B.encode_batch(qs)
def encode_query(q: Ast.Query) -> String: B.encode_query(q)
def encode_ddl_batch(ds: List<&2, Ddl.DdlStmt>) -> String: B.encode_ddl_batch(ds)
def encode_migration_batch(m: Mig.Migration) -> String: B.encode_migration_batch(m)
def encode_migrations_batch(ms: List<&2, Mig.Migration>) -> String: B.encode_migrations_batch(ms)
def encode_migration_manifest(ms: List<&2, Mig.Migration>) -> String: B.encode_migration_manifest(ms)
def encode_migration_manifest_with_sep(sep: String, ms: List<&2, Mig.Migration>) -> String: B.encode_migration_manifest_with_sep(sep, ms)
def encode_diff_plan_json(fn_name: String, +plan: Diff.DiffPlan) -> String: B.encode_diff_plan_json(fn_name, plan)
