import Base
import ./compiler/ast.bend as Ast
import ./compiler/compile.bend as Compile
import ./compiler/ddl.bend as Ddl
import ./compiler/diff.bend as Diff
import ./compiler/emit.bend as Emit
import ./compiler/migrate.bend as Mig
import ./compiler/spec.bend as Spec

# Public declarative SQLite / D1 DDL & ordered Migration facade.

# Column types
def text_type() -> Ddl.ColType: Ddl.TText{}
def int_type() -> Ddl.ColType: Ddl.TInteger{}
def real_type() -> Ddl.ColType: Ddl.TReal{}
def blob_type() -> Ddl.ColType: Ddl.TBlob{}

# Foreign-key referential actions
def fk_no_action() -> Ddl.FkAction: Ddl.FkNoAction{}
def fk_restrict() -> Ddl.FkAction: Ddl.FkRestrict{}
def fk_cascade() -> Ddl.FkAction: Ddl.FkCascade{}
def fk_set_null() -> Ddl.FkAction: Ddl.FkSetNull{}
def fk_set_default() -> Ddl.FkAction: Ddl.FkSetDefault{}

# Static SQL literals (for DEFAULT and CHECK / partial-index IN lists)
def lit_null() -> Ast.Lit: Ast.LNull{}
def lit_text(v: String) -> Ast.Lit: Ast.LText{v}
def lit_nat(v: Nat) -> Ast.Lit: Ast.LNat{v}
def lit_int(neg: Bool, mag: Nat) -> Ast.Lit: Ast.LInt{neg, mag}
def lit_neg(mag: Nat) -> Ast.Lit: Ast.LInt{True{}, mag}

def texts_to_lits(xs: List<&2, String>) -> List<&2, Ast.Lit>:
  match xs:
    case Nil{}: Nil{}
    case Con{s, rest}: Con{Ast.LText{s}, texts_to_lits(rest)}

def nats_to_lits(xs: List<&2, Nat>) -> List<&2, Ast.Lit>:
  match xs:
    case Nil{}: Nil{}
    case Con{n, rest}: Con{Ast.LNat{n}, nats_to_lits(rest)}

# CHECK / partial-index expression helpers (parameter-free)
def expr_lit_null() -> Ast.Expr: Ast.ELitNull{}
def expr_lit_int(neg: Bool, mag: Nat) -> Ast.Expr: Ast.ELitInt{neg, mag}
def expr_lit_neg(mag: Nat) -> Ast.Expr: Ast.ELitInt{True{}, mag}
def not_e(e: Ast.Expr) -> Ast.Expr: Ast.ENot{e}
def between(e: Ast.Expr, low: Ast.Expr, high: Ast.Expr) -> Ast.Expr: Ast.EBetween{e, low, high}
def length(e: Ast.Expr) -> Ast.Expr: Ast.ELength{e}
def json_valid(e: Ast.Expr) -> Ast.Expr: Ast.EJsonValid{e}
def in_lits(e: Ast.Expr, lits: List<&2, Ast.Lit>) -> Ast.Expr: Ast.EInLit{e, lits}
def not_in_lits(e: Ast.Expr, lits: List<&2, Ast.Lit>) -> Ast.Expr: Ast.ENotInLit{e, lits}
def in_lit_texts(e: Ast.Expr, xs: List<&2, String>) -> Ast.Expr: Ast.EInLit{e, texts_to_lits(xs)}
def not_in_lit_texts(e: Ast.Expr, xs: List<&2, String>) -> Ast.Expr: Ast.ENotInLit{e, texts_to_lits(xs)}
def in_lit_nats(e: Ast.Expr, xs: List<&2, Nat>) -> Ast.Expr: Ast.EInLit{e, nats_to_lits(xs)}
def not_in_lit_nats(e: Ast.Expr, xs: List<&2, Nat>) -> Ast.Expr: Ast.ENotInLit{e, nats_to_lits(xs)}

# Column constraints
def not_null() -> Ddl.ColConstraint: Ddl.CNotNull{}
def primary_key() -> Ddl.ColConstraint: Ddl.CPrimaryKey{}
def primary_key_autoincrement() -> Ddl.ColConstraint: Ddl.CPrimaryKeyAutoincrement{}
def unique() -> Ddl.ColConstraint: Ddl.CUnique{}
def default_lit(lit: Ast.Lit) -> Ddl.ColConstraint: Ddl.CDefault{lit}
def default_null() -> Ddl.ColConstraint: Ddl.CDefault{Ast.LNull{}}
def default_text(v: String) -> Ddl.ColConstraint: Ddl.CDefault{Ast.LText{v}}
def default_nat(v: Nat) -> Ddl.ColConstraint: Ddl.CDefault{Ast.LNat{v}}
def default_int(neg: Bool, mag: Nat) -> Ddl.ColConstraint: Ddl.CDefault{Ast.LInt{neg, mag}}
def default_num(digits: String) -> Ddl.ColConstraint: Ddl.CDefault{Ast.LNum{digits}}
def default_neg(mag: Nat) -> Ddl.ColConstraint: Ddl.CDefault{Ast.LInt{True{}, mag}}
def references(table: String, col: String) -> Ddl.ColConstraint: Ddl.CReferences{table, col, None{}, None{}}
def references_on_delete(table: String, col: String, act: Ddl.FkAction) -> Ddl.ColConstraint: Ddl.CReferences{table, col, Some{act}, None{}}
def references_full(table: String, col: String, on_del: Maybe<&2, Ddl.FkAction>, on_upd: Maybe<&2, Ddl.FkAction>) -> Ddl.ColConstraint: Ddl.CReferences{table, col, on_del, on_upd}
def check(expr: Ast.Expr) -> Ddl.ColConstraint: Ddl.CCheck{expr}

# Column definitions
def col_def(name: String, col_type: Ddl.ColType, constraints: List<&2, Ddl.ColConstraint>) -> Ddl.ColDef: Ddl.ColDef{name, col_type, constraints}
def text_col(name: String, constraints: List<&2, Ddl.ColConstraint>) -> Ddl.ColDef: Ddl.ColDef{name, Ddl.TText{}, constraints}
def int_col(name: String, constraints: List<&2, Ddl.ColConstraint>) -> Ddl.ColDef: Ddl.ColDef{name, Ddl.TInteger{}, constraints}
def real_col(name: String, constraints: List<&2, Ddl.ColConstraint>) -> Ddl.ColDef: Ddl.ColDef{name, Ddl.TReal{}, constraints}
def blob_col(name: String, constraints: List<&2, Ddl.ColConstraint>) -> Ddl.ColDef: Ddl.ColDef{name, Ddl.TBlob{}, constraints}

# Table constraints
def pk(cols: List<&2, String>) -> Ddl.TableConstraint: Ddl.TcPrimaryKey{cols}
def unique_cols(cols: List<&2, String>) -> Ddl.TableConstraint: Ddl.TcUnique{cols}
def foreign_key(cols: List<&2, String>, ref_table: String, ref_cols: List<&2, String>) -> Ddl.TableConstraint: Ddl.TcForeignKey{cols, ref_table, ref_cols, None{}, None{}}
def foreign_key_on_delete(cols: List<&2, String>, ref_table: String, ref_cols: List<&2, String>, act: Ddl.FkAction) -> Ddl.TableConstraint: Ddl.TcForeignKey{cols, ref_table, ref_cols, Some{act}, None{}}
def foreign_key_full(cols: List<&2, String>, ref_table: String, ref_cols: List<&2, String>, on_del: Maybe<&2, Ddl.FkAction>, on_upd: Maybe<&2, Ddl.FkAction>) -> Ddl.TableConstraint: Ddl.TcForeignKey{cols, ref_table, ref_cols, on_del, on_upd}
def table_check(expr: Ast.Expr) -> Ddl.TableConstraint: Ddl.TcCheck{expr}

# DDL statements
def create_table(name: String, cols: List<&2, Ddl.ColDef>, constraints: List<&2, Ddl.TableConstraint>) -> Ddl.DdlStmt:
  Ddl.CreateTable{False{}, name, cols, constraints, False{}}

def create_table_strict(name: String, cols: List<&2, Ddl.ColDef>, constraints: List<&2, Ddl.TableConstraint>) -> Ddl.DdlStmt:
  Ddl.CreateTable{False{}, name, cols, constraints, True{}}

def create_table_if_not_exists(name: String, cols: List<&2, Ddl.ColDef>, constraints: List<&2, Ddl.TableConstraint>) -> Ddl.DdlStmt:
  Ddl.CreateTable{True{}, name, cols, constraints, False{}}

def create_table_strict_if_not_exists(name: String, cols: List<&2, Ddl.ColDef>, constraints: List<&2, Ddl.TableConstraint>) -> Ddl.DdlStmt:
  Ddl.CreateTable{True{}, name, cols, constraints, True{}}

# Index keys (sort direction + expression keys)
def ix_col(col: String) -> Ddl.IndexKey: Ddl.IxCol{col, None{}}
def ix_col_asc(col: String) -> Ddl.IndexKey: Ddl.IxCol{col, Some{Ast.Asc{}}}
def ix_col_desc(col: String) -> Ddl.IndexKey: Ddl.IxCol{col, Some{Ast.Desc{}}}
def ix_expr(expr: Ast.Expr) -> Ddl.IndexKey: Ddl.IxExpr{expr, None{}}
def ix_expr_asc(expr: Ast.Expr) -> Ddl.IndexKey: Ddl.IxExpr{expr, Some{Ast.Asc{}}}
def ix_expr_desc(expr: Ast.Expr) -> Ddl.IndexKey: Ddl.IxExpr{expr, Some{Ast.Desc{}}}

# Trigger timing, events, RAISE actions & body statements
def trig_before() -> Ddl.TriggerTiming: Ddl.TrigBefore{}
def trig_after() -> Ddl.TriggerTiming: Ddl.TrigAfter{}
def trig_instead_of() -> Ddl.TriggerTiming: Ddl.TrigInsteadOf{}
def trig_insert() -> Ddl.TriggerEvent: Ddl.TrigInsert{}
def trig_update() -> Ddl.TriggerEvent: Ddl.TrigUpdate{Nil{}}
def trig_update_of(cols: List<&2, String>) -> Ddl.TriggerEvent: Ddl.TrigUpdate{cols}
def trig_delete() -> Ddl.TriggerEvent: Ddl.TrigDelete{}
def raise_ignore() -> Ast.RaiseAction: Ast.RaiseIgnore{}
def raise_rollback(msg: String) -> Ast.RaiseAction: Ast.RaiseRollback{msg}
def raise_abort(msg: String) -> Ast.RaiseAction: Ast.RaiseAbort{msg}
def raise_fail(msg: String) -> Ast.RaiseAction: Ast.RaiseFail{msg}
def trig_query(q: Ast.Query) -> Ddl.TriggerStmt: Ddl.TrigQuery{q}
def trig_raise(act: Ast.RaiseAction) -> Ddl.TriggerStmt: Ddl.TrigRaise{act}
def trig_raise_ignore() -> Ddl.TriggerStmt: Ddl.TrigRaise{Ast.RaiseIgnore{}}
def trig_raise_rollback(msg: String) -> Ddl.TriggerStmt: Ddl.TrigRaise{Ast.RaiseRollback{msg}}
def trig_raise_abort(msg: String) -> Ddl.TriggerStmt: Ddl.TrigRaise{Ast.RaiseAbort{msg}}
def trig_raise_fail(msg: String) -> Ddl.TriggerStmt: Ddl.TrigRaise{Ast.RaiseFail{msg}}

def create_index(name: String, table: String, cols: List<&2, String>) -> Ddl.DdlStmt:
  Ddl.CreateIndex{False{}, False{}, name, table, Ddl.cols_to_index_keys(cols), None{}}

def create_index_if_not_exists(name: String, table: String, cols: List<&2, String>) -> Ddl.DdlStmt:
  Ddl.CreateIndex{False{}, True{}, name, table, Ddl.cols_to_index_keys(cols), None{}}

def create_unique_index(name: String, table: String, cols: List<&2, String>) -> Ddl.DdlStmt:
  Ddl.CreateIndex{True{}, False{}, name, table, Ddl.cols_to_index_keys(cols), None{}}

def create_unique_index_if_not_exists(name: String, table: String, cols: List<&2, String>) -> Ddl.DdlStmt:
  Ddl.CreateIndex{True{}, True{}, name, table, Ddl.cols_to_index_keys(cols), None{}}

def create_partial_index(unique_flag: Bool, if_not_exists: Bool, name: String, table: String, cols: List<&2, String>, where_pred: Ast.Expr) -> Ddl.DdlStmt:
  Ddl.CreateIndex{unique_flag, if_not_exists, name, table, Ddl.cols_to_index_keys(cols), Some{where_pred}}

def create_index_keys(unique_flag: Bool, if_not_exists: Bool, name: String, table: String, keys: List<&2, Ddl.IndexKey>, where_pred: Maybe<&2, Ast.Expr>) -> Ddl.DdlStmt:
  Ddl.CreateIndex{unique_flag, if_not_exists, name, table, keys, where_pred}

def create_key_index(name: String, table: String, keys: List<&2, Ddl.IndexKey>) -> Ddl.DdlStmt:
  Ddl.CreateIndex{False{}, False{}, name, table, keys, None{}}

def create_key_index_if_not_exists(name: String, table: String, keys: List<&2, Ddl.IndexKey>) -> Ddl.DdlStmt:
  Ddl.CreateIndex{False{}, True{}, name, table, keys, None{}}

def create_unique_key_index(name: String, table: String, keys: List<&2, Ddl.IndexKey>) -> Ddl.DdlStmt:
  Ddl.CreateIndex{True{}, False{}, name, table, keys, None{}}

def create_unique_key_index_if_not_exists(name: String, table: String, keys: List<&2, Ddl.IndexKey>) -> Ddl.DdlStmt:
  Ddl.CreateIndex{True{}, True{}, name, table, keys, None{}}

def create_partial_key_index(unique_flag: Bool, if_not_exists: Bool, name: String, table: String, keys: List<&2, Ddl.IndexKey>, where_pred: Ast.Expr) -> Ddl.DdlStmt:
  Ddl.CreateIndex{unique_flag, if_not_exists, name, table, keys, Some{where_pred}}

def create_trigger(name: String, timing: Ddl.TriggerTiming, event: Ddl.TriggerEvent, table: String, when_pred: Maybe<&2, Ast.Expr>, body: List<&2, Ddl.TriggerStmt>) -> Ddl.DdlStmt:
  Ddl.CreateTrigger{False{}, name, timing, event, table, when_pred, body}

def create_trigger_if_not_exists(name: String, timing: Ddl.TriggerTiming, event: Ddl.TriggerEvent, table: String, when_pred: Maybe<&2, Ast.Expr>, body: List<&2, Ddl.TriggerStmt>) -> Ddl.DdlStmt:
  Ddl.CreateTrigger{True{}, name, timing, event, table, when_pred, body}

def create_trigger_pred(name: String, timing: Ddl.TriggerTiming, event: Ddl.TriggerEvent, table: String, when_pred: Maybe<&2, Ast.Pred>, body: List<&2, Ddl.TriggerStmt>) -> Ddl.DdlStmt:
  Ddl.CreateTriggerPred{False{}, name, timing, event, table, when_pred, body}

def create_trigger_pred_if_not_exists(name: String, timing: Ddl.TriggerTiming, event: Ddl.TriggerEvent, table: String, when_pred: Maybe<&2, Ast.Pred>, body: List<&2, Ddl.TriggerStmt>) -> Ddl.DdlStmt:
  Ddl.CreateTriggerPred{True{}, name, timing, event, table, when_pred, body}

def alter_add_column(table: String, col: Ddl.ColDef) -> Ddl.DdlStmt:
  Ddl.AlterAddColumn{table, col}

def alter_rename_table(table: String, new_name: String) -> Ddl.DdlStmt:
  Ddl.AlterRenameTable{table, new_name}

def alter_rename_column(table: String, old_col: String, new_col: String) -> Ddl.DdlStmt:
  Ddl.AlterRenameColumn{table, old_col, new_col}

def drop_table(name: String) -> Ddl.DdlStmt:
  Ddl.DropTable{False{}, name}

def drop_table_if_exists(name: String) -> Ddl.DdlStmt:
  Ddl.DropTable{True{}, name}

def drop_index(name: String) -> Ddl.DdlStmt:
  Ddl.DropIndex{False{}, name}

def drop_index_if_exists(name: String) -> Ddl.DdlStmt:
  Ddl.DropIndex{True{}, name}

def drop_trigger(name: String) -> Ddl.DdlStmt:
  Ddl.DropTrigger{False{}, name}

def drop_trigger_if_exists(name: String) -> Ddl.DdlStmt:
  Ddl.DropTrigger{True{}, name}

# Compilation
def compile(d: Ddl.DdlStmt) -> Ast.SqlStmt: Ddl.compile_ddl(d)
def render(d: Ddl.DdlStmt) -> String: Ddl.render_ddl(d)
def compile_all(ds: List<&2, Ddl.DdlStmt>) -> List<&2, Ast.SqlStmt>: Ddl.compile_ddl_all(ds)
def par_compile_all(ds: List<&2, Ddl.DdlStmt>) -> List<&2, Ast.SqlStmt>: Ddl.par_compile_ddl_all(ds)

# Ordered Migrations & Schema Evolution
def step_ddl(d: Ddl.DdlStmt) -> Mig.MigrationStep: Mig.step_ddl(d)
def step_query(q: Ast.Query) -> Mig.MigrationStep: Mig.step_query(q)
def migration(version: String, name: String, steps: List<&2, Mig.MigrationStep>) -> Mig.Migration: Mig.migration(version, name, steps)
def migration_version(m: Mig.Migration) -> String: Mig.migration_version(m)
def migration_name(m: Mig.Migration) -> String: Mig.migration_name(m)
def migration_steps(m: Mig.Migration) -> List<&2, Mig.MigrationStep>: Mig.migration_steps(m)
def migration_filename(m: Mig.Migration) -> String: Mig.filename(m)
def migration_filename_with_sep(sep: String, m: Mig.Migration) -> String: Mig.filename_with_sep(sep, m)
def migration_filename_hyphen(m: Mig.Migration) -> String: Mig.filename_hyphen(m)

def compile_step(s: Mig.MigrationStep) -> Ast.SqlStmt: Mig.compile_step(s)
def compile_steps(xs: List<&2, Mig.MigrationStep>) -> List<&2, Ast.SqlStmt>: Mig.compile_steps(xs)
def par_compile_steps(xs: List<&2, Mig.MigrationStep>) -> List<&2, Ast.SqlStmt>: Mig.par_compile_steps(xs)
def compile_migration(m: Mig.Migration) -> List<&2, Ast.SqlStmt>: Mig.compile_migration(m)
def par_compile_migration(m: Mig.Migration) -> List<&2, Ast.SqlStmt>: Mig.par_compile_migration(m)
def compile_migrations(ms: List<&2, Mig.Migration>) -> List<&2, Ast.SqlStmt>: Mig.compile_migrations(ms)

def render_migration_sql(m: Mig.Migration) -> String: Mig.render_migration_sql(m)
def render_migrations_sql(ms: List<&2, Mig.Migration>) -> String: Mig.render_migrations_sql(ms)

def rebuild_table_steps(
  +table_name: String,
  +temp_name: String,
  new_table_ddl: Ddl.DdlStmt,
  +copy_cols: List<&2, String>,
  post_indexes: List<&2, Ddl.DdlStmt>
) -> List<&2, Mig.MigrationStep>:
  Mig.rebuild_table_steps(table_name, temp_name, new_table_ddl, copy_cols, post_indexes)

def rebuild_table_mapped_steps(
  +old_table_name: String,
  +new_table_name: String,
  +temp_name: String,
  new_table_ddl: Ddl.DdlStmt,
  +dest_cols: List<&2, String>,
  +src_cols: List<&2, String>,
  post_indexes: List<&2, Ddl.DdlStmt>
) -> List<&2, Mig.MigrationStep>:
  Mig.rebuild_table_mapped_steps(old_table_name, new_table_name, temp_name, new_table_ddl, dest_cols, src_cols, post_indexes)

def d1_migrations_table() -> Ddl.DdlStmt: Mig.d1_migrations_table()
def record_migration(m: Mig.Migration, applied_at: String) -> Ast.Query: Mig.record_migration_query(m, applied_at)
def list_applied_migrations() -> Ast.Query: Mig.list_applied_migrations_query()
def migration_checksum(m: Mig.Migration) -> String: Mig.migration_checksum(m)
def d1_migrations_ledger_table() -> Ddl.DdlStmt: Mig.d1_migrations_ledger_table()
def record_migration_checksum(+m: Mig.Migration, applied_at: String) -> Ast.Query: Mig.record_migration_checksum_query(m, applied_at)
def list_applied_checksums() -> Ast.Query: Mig.list_applied_checksums_query()

def ledger_checksum() -> Mig.LedgerMode: Mig.LedgerChecksum{}
def ledger_wrangler() -> Mig.LedgerMode: Mig.LedgerWrangler{}
def migration_config(table: String, mode: Mig.LedgerMode, filename_sep: String) -> Mig.MigrationConfig: Mig.migration_config(table, mode, filename_sep)
def default_migration_config() -> Mig.MigrationConfig: Mig.default_migration_config()
def wrangler_migration_config() -> Mig.MigrationConfig: Mig.wrangler_migration_config()
def wrangler_hyphen_config() -> Mig.MigrationConfig: Mig.wrangler_hyphen_config()
def migration_config_table(table: String) -> Mig.MigrationConfig: Mig.migration_config_table(table)
def wrangler_config_for(table: String, filename_sep: String) -> Mig.MigrationConfig: Mig.wrangler_config_for(table, filename_sep)
def config_filename(cfg: Mig.MigrationConfig, m: Mig.Migration) -> String: Mig.config_filename(cfg, m)
def migrations_table_ddl(table: String) -> Ddl.DdlStmt: Mig.migrations_table_ddl(table)
def wrangler_migrations_table_ddl(table: String) -> Ddl.DdlStmt: Mig.wrangler_migrations_table_ddl(table)
def migrations_ledger_table_ddl(table: String) -> Ddl.DdlStmt: Mig.migrations_ledger_table_ddl(table)
def record_migration_in_table(table: String, fname: String, applied_at: String) -> Ast.Query: Mig.record_migration_in_table(table, fname, applied_at)
def record_migration_checksum_in_table(table: String, fname: String, checksum: String, applied_at: String) -> Ast.Query: Mig.record_migration_checksum_in_table(table, fname, checksum, applied_at)
def list_applied_migrations_in_table(table: String) -> Ast.Query: Mig.list_applied_migrations_in_table(table)
def list_applied_checksums_in_table(table: String) -> Ast.Query: Mig.list_applied_checksums_in_table(table)
def ledger_init_ddl_for(cfg: Mig.MigrationConfig) -> Ddl.DdlStmt: Mig.ledger_init_ddl_for(cfg)
def list_applied_query_for(cfg: Mig.MigrationConfig) -> Ast.Query: Mig.list_applied_query_for(cfg)
def record_migration_query_for(cfg: Mig.MigrationConfig, +m: Mig.Migration, applied_at: String) -> Ast.Query: Mig.record_migration_query_for(cfg, m, applied_at)

# Declarative Schema-Diff Migration Generator & Emitters
def rename_table(from_table: String, to_table: String) -> Diff.RenameHint:
  Diff.RenameTable{from_table, to_table}

def rename_column(table: String, from_col: String, to_col: String) -> Diff.RenameHint:
  Diff.RenameColumn{table, from_col, to_col}

def diff_schema(
  prev: Spec.SchemaSpec,
  next: Spec.SchemaSpec,
  +hints: List<&2, Diff.RenameHint>,
  version: String,
  name: String
) -> Diff.DiffPlan:
  Diff.diff_schema(prev, next, hints, version, name)

def diff_migration(
  prev: Spec.SchemaSpec,
  next: Spec.SchemaSpec,
  +hints: List<&2, Diff.RenameHint>,
  version: String,
  name: String
) -> Mig.Migration:
  Diff.diff_migration(prev, next, hints, version, name)

def diff_plan_migration(p: Diff.DiffPlan) -> Mig.Migration: Diff.plan_migration(p)
def diff_plan_destructive(p: Diff.DiffPlan) -> List<&2, Diff.DestructiveChange>: Diff.plan_destructive(p)
def diff_has_destructive(p: Diff.DiffPlan) -> Bool: Diff.has_destructive(p)
def diff_safe_migration(p: Diff.DiffPlan) -> Maybe<&2, Mig.Migration>: Diff.safe_migration(p)
def diff_sql_preview(p: Diff.DiffPlan) -> String: Emit.render_diff_sql_preview(p)
def emit_migration_bend(fn_name: String, m: Mig.Migration) -> String: Emit.emit_migration_bend(fn_name, m)
def emit_diff_bend(fn_name: String, p: Diff.DiffPlan) -> String: Emit.emit_diff_bend(fn_name, p)

# Live SQLite introspection & PRAGMA helpers
def introspect_tables_query() -> Ast.Query:
  Ast.QRaw{"SELECT \"name\", \"sql\" FROM \"sqlite_master\" WHERE \"type\" = 'table' AND \"name\" NOT LIKE 'sqlite_%' ORDER BY \"name\" ASC", Nil{}}

def introspect_indexes_query() -> Ast.Query:
  Ast.QRaw{"SELECT \"name\", \"tbl_name\", \"sql\" FROM \"sqlite_master\" WHERE \"type\" = 'index' AND \"sql\" IS NOT NULL ORDER BY \"name\" ASC", Nil{}}

def introspect_triggers_query() -> Ast.Query:
  Ast.QRaw{"SELECT \"name\", \"tbl_name\", \"sql\" FROM \"sqlite_master\" WHERE \"type\" = 'trigger' AND \"sql\" IS NOT NULL ORDER BY \"name\" ASC", Nil{}}

def pragma_foreign_keys_off() -> Ast.Query: Ast.QRaw{"PRAGMA foreign_keys = OFF", Nil{}}
def pragma_foreign_keys_on() -> Ast.Query: Ast.QRaw{"PRAGMA foreign_keys = ON", Nil{}}
def pragma_foreign_key_check() -> Ast.Query: Ast.QRaw{"PRAGMA foreign_key_check", Nil{}}
