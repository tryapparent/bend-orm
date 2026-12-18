import Base
import ./compiler/ast.bend as Ast
import ./compiler/compile.bend as Compile
import ./compiler/ddl.bend as Ddl
import ./compiler/diff.bend as Diff
import ./compiler/migrate.bend as Mig
import ./compiler/schema.bend as S
import ./compiler/spec.bend as Spec
import ./orm.bend as Orm
import ./ddl.bend as DdlApi
import ./schema.bend as SchemaApi

# State invariant: next 1-based parameter index (?1, ?2, ...) == 1 + length(rev_params).
def st_wf(st: Compile.St) -> Type:
  match st:
    case Compile.St{next, rev}: {next == Succ{List.length(&2, Ast.Val, rev)} : Nat}

law init_wf: st_wf(Compile.st_init())
law push_preserves_wf: for +st: Compile.St for +v: Ast.Val for h: st_wf(st) st_wf(Compile.out_st(Compile.st_push(st, v)))
law push_val_preserves_wf: for +st: Compile.St for +v: Ast.Val for h: st_wf(st) st_wf(Compile.st_push_val(st, v))
law append_params_preserves_wf: for +vals: List<&2, Ast.Val> for +st: Compile.St for h: st_wf(st) st_wf(Compile.st_append_params(vals, st))
law out_wrap_preserves_wf: for +o: Compile.Out for +pre: String for +post: String for h: st_wf(Compile.out_st(o)) st_wf(Compile.out_st(Compile.out_wrap(o, pre, post)))
law out_bind_preserves_wf:
  for +o: Compile.Out
  for -f: String -> Compile.St -> Compile.Out
  for ho: st_wf(Compile.out_st(o))
  for hf: @+s: String -> @+st: Compile.St -> st_wf(st) -> st_wf(Compile.out_st(f(s, st)))
  st_wf(Compile.out_st(Compile.out_bind(o, f)))

law vals_preserves_wf: for +vals: List<&2, Ast.Val> for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_vals(vals, st)))
law in_vals_preserves_wf: for +neg: Bool for +lhs: String for +vals: List<&2, Ast.Val> for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_in_vals(neg, lhs, vals, st)))
law expr_preserves_wf: for +e: Ast.Expr for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_expr(e, st)))
law maybe_expr_preserves_wf: for +pre: String for +m: Maybe<&2, Ast.Expr> for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_maybe_expr(pre, m, st)))
law exprs_preserves_wf: for +xs: List<&2, Ast.Expr> for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_exprs(xs, st)))
law expr_rows_preserves_wf: for +rows: List<&2, List<&2, Ast.Expr>> for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_expr_rows(rows, st)))
law order_one_preserves_wf: for +o: Ast.OrderBy for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_order_one(o, st)))
law order_list_preserves_wf: for +xs: List<&2, Ast.OrderBy> for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_order_list(xs, st)))
law order_clause_preserves_wf: for +xs: List<&2, Ast.OrderBy> for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_order_clause(xs, st)))
law from_source_preserves_wf: for +mf: Maybe<&2, Ast.FromSource> for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_from_source(mf, st)))
law joins_preserves_wf: for +js: List<&2, Ast.Join> for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_joins(js, st)))
law select_items_preserves_wf: for +xs: List<&2, Ast.SelectItem> for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_select_items(xs, st)))
law returning_items_preserves_wf: for +xs: List<&2, Ast.SelectItem> for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_returning_items(xs, st)))
law subquery_preserves_wf: for +sq: Ast.SubQuery for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_subquery(sq, st)))
law subquery1_preserves_wf: for +sq: Ast.SubQuery1 for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_subquery1(sq, st)))
law subctes_preserves_wf: for +xs: List<&2, Ast.SubCte> for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_subctes(xs, st)))
law subcte_clause_preserves_wf: for +xs: List<&2, Ast.SubCte> for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_subcte_clause(xs, st)))
law subpred_preserves_wf: for +p: Ast.SubPred for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_subpred(p, st)))
law maybe_subpred_preserves_wf: for +pre: String for +mp: Maybe<&2, Ast.SubPred> for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_maybe_subpred(pre, mp, st)))
law subquery2_preserves_wf: for +sq: Ast.SubQuery2 for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_subquery2(sq, st)))
law subexpr_preserves_wf: for +e: Ast.SubExpr for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_subexpr(e, st)))
law rich_items_preserves_wf: for +xs: List<&2, Ast.RichSelectItem> for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_rich_items(xs, st)))
law rich_order_one_preserves_wf: for +o: Ast.RichOrderBy for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_rich_order_one(o, st)))
law rich_order_list_preserves_wf: for +xs: List<&2, Ast.RichOrderBy> for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_rich_order_list(xs, st)))
law rich_order_clause_preserves_wf: for +xs: List<&2, Ast.RichOrderBy> for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_rich_order_clause(xs, st)))
law pred_preserves_wf: for +p: Ast.Pred for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_pred(p, st)))
law maybe_pred_preserves_wf: for +pre: String for +mp: Maybe<&2, Ast.Pred> for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_maybe_pred(pre, mp, st)))
law select_preserves_wf: for +sq: Ast.SelectQuery for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_select(sq, st)))
law select_ex_preserves_wf: for +sq: Ast.SelectQuery for +fa: Maybe<&2, String> for +gb: List<&2, String> for +hv: Maybe<&2, Ast.Pred> for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_select_ex(sq, fa, gb, hv, st)))
law assigns_preserves_wf: for +xs: List<&2, Ast.Assign> for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_assigns(xs, st)))
law insert_source_preserves_wf: for +src: Ast.InsertSource for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_insert_source(src, st)))
law conflict_preserves_wf: for +c: Ast.Conflict for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_conflict(c, st)))
law query_preserves_wf: for +q: Ast.Query for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_query_st(q, st)))

law compile_all_length:
  for +qs: List<&2, Ast.Query>
  {List.length(&2, Ast.SqlStmt, Compile.compile_all(qs)) == List.length(&2, Ast.Query, qs) : Nat}

law quote_ident_prefixed:
  for +name: String
  {String.starts_with(Compile.quote_ident(name), "\"") == True{} : Bool}

law quote_lit_prefixed:
  for +s: String
  {String.starts_with(Compile.quote_lit(s), "'") == True{} : Bool}

law injection_isolated_in_param:
  {Compile.compile(Orm.with_where(Orm.select("users", ["id"]), Orm.col_eq_text("name", "'; DROP TABLE users; --")))
    == Ast.SqlStmt{"SELECT \"id\" FROM \"users\" WHERE (\"name\" = ?1)", [Ast.VText{"'; DROP TABLE users; --"}]}
    : Ast.SqlStmt}

law ident_doubles_quotes:
  {Compile.quote_ident("a\"b") == "\"a\"\"b\"" : String}

law empty_in_is_false:
  {Compile.compile(Orm.with_where(Orm.select("users", ["id"]), Orm.in_texts(Orm.col("id"), Nil{})))
    == Ast.SqlStmt{"SELECT \"id\" FROM \"users\" WHERE (0 = 1)", Nil{}}
    : Ast.SqlStmt}

law col_constraint_preserves_wf: for +c: Ddl.ColConstraint for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Ddl.compile_col_constraint(c, st)))
law col_constraints_preserves_wf: for +cs: List<&2, Ddl.ColConstraint> for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Ddl.compile_col_constraints(cs, st)))
law col_def_preserves_wf: for +cd: Ddl.ColDef for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Ddl.compile_col_def(cd, st)))
law col_defs_preserves_wf: for +cds: List<&2, Ddl.ColDef> for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Ddl.compile_col_defs(cds, st)))
law table_constraint_preserves_wf: for +tc: Ddl.TableConstraint for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Ddl.compile_table_constraint(tc, st)))
law table_constraints_preserves_wf: for +tcs: List<&2, Ddl.TableConstraint> for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Ddl.compile_table_constraints(tcs, st)))
law index_key_preserves_wf: for +k: Ddl.IndexKey for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Ddl.compile_index_key(k, st)))
law index_keys_preserves_wf: for +ks: List<&2, Ddl.IndexKey> for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Ddl.compile_index_keys(ks, st)))
law trigger_stmt_preserves_wf: for +ts: Ddl.TriggerStmt for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Ddl.compile_trigger_stmt(ts, st)))
law trigger_body_preserves_wf: for +stmts: List<&2, Ddl.TriggerStmt> for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Ddl.compile_trigger_body(stmts, st)))
law ddl_preserves_wf: for +d: Ddl.DdlStmt for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Ddl.compile_ddl_st(d, st)))
law ledger_init_preserves_wf: for +cfg: Mig.MigrationConfig for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Ddl.compile_ddl_st(Mig.ledger_init_ddl_for(cfg), st)))
law list_applied_preserves_wf: for +cfg: Mig.MigrationConfig for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_query_st(Mig.list_applied_query_for(cfg), st)))
law record_migration_preserves_wf: for +cfg: Mig.MigrationConfig for +m: Mig.Migration for +ts: String for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Compile.compile_query_st(Mig.record_migration_query_for(cfg, m, ts), st)))
law migration_step_preserves_wf: for +s: Mig.MigrationStep for +st: Compile.St for h: st_wf(st) st_wf(Compile.out_st(Mig.compile_step_st(s, st)))

law compile_steps_length:
  for +xs: List<&2, Mig.MigrationStep>
  {List.length(&2, Ast.SqlStmt, Mig.compile_steps(xs)) == List.length(&2, Mig.MigrationStep, xs) : Nat}

law create_table_strict_sql:
  {Ddl.compile_ddl(DdlApi.create_table_strict_if_not_exists(
    "jobs",
    [
      DdlApi.text_col("id", [DdlApi.primary_key(), DdlApi.not_null(), DdlApi.check(Orm.gt(Orm.length(Orm.col("id")), Orm.lit_nat(0n)))]),
      DdlApi.text_col("status", [DdlApi.not_null(), DdlApi.default_text("queued"), DdlApi.check(DdlApi.in_lit_texts(Orm.col("status"), ["queued", "done"]))]),
      DdlApi.text_col("meta", [DdlApi.check(Orm.json_valid(Orm.col("meta")))])
    ],
    Nil{}
  ))
    == Ast.SqlStmt{"CREATE TABLE IF NOT EXISTS \"jobs\" (\"id\" TEXT PRIMARY KEY NOT NULL CHECK ((length(\"id\") > 0)), \"status\" TEXT NOT NULL DEFAULT 'queued' CHECK ((\"status\" IN ('queued', 'done'))), \"meta\" TEXT CHECK (json_valid(\"meta\"))) STRICT", Nil{}}
    : Ast.SqlStmt}

law create_partial_index_sql:
  {Ddl.compile_ddl(DdlApi.create_partial_index(True{}, True{}, "idx_jobs_open", "jobs", ["id"], Orm.is_null(Orm.col("finished_ms"))))
    == Ast.SqlStmt{"CREATE UNIQUE INDEX IF NOT EXISTS \"idx_jobs_open\" ON \"jobs\" (\"id\") WHERE (\"finished_ms\" IS NULL)", Nil{}}
    : Ast.SqlStmt}

law migration_filename_format:
  {Mig.filename(Mig.migration("0001", "init", Nil{})) == "0001_init.sql" : String}

law migration_filename_hyphen_format:
  {Mig.filename_hyphen(Mig.migration("0001", "credit-ledger", Nil{})) == "0001-credit-ledger.sql" : String}

law create_trigger_raise_sql:
  {Ddl.compile_ddl(DdlApi.create_trigger_if_not_exists(
    "trg_ledger_no_update", DdlApi.trig_before(), DdlApi.trig_update(), "credit_ledger", None{},
    [DdlApi.trig_raise_abort("credit_ledger is append-only")]
  ))
    == Ast.SqlStmt{"CREATE TRIGGER IF NOT EXISTS \"trg_ledger_no_update\" BEFORE UPDATE ON \"credit_ledger\" FOR EACH ROW BEGIN SELECT RAISE(ABORT, 'credit_ledger is append-only'); END", Nil{}}
    : Ast.SqlStmt}

law create_trigger_after_update_of_sql:
  {Ddl.compile_ddl(DdlApi.create_trigger_if_not_exists(
    "trg_runs_status_audit", DdlApi.trig_after(), DdlApi.trig_update_of(["status"]), "runs",
    Some{Orm.ne(Orm.old_col("status"), Orm.new_col("status"))},
    [DdlApi.trig_query(Orm.insert("status_history", [
      Orm.field("run_id", Orm.new_col("run_id")), Orm.field("from_status", Orm.old_col("status")), Orm.field("to_status", Orm.new_col("status"))
    ]))]
  ))
    == Ast.SqlStmt{"CREATE TRIGGER IF NOT EXISTS \"trg_runs_status_audit\" AFTER UPDATE OF \"status\" ON \"runs\" FOR EACH ROW WHEN (OLD.\"status\" <> NEW.\"status\") BEGIN INSERT INTO \"status_history\" (\"run_id\", \"from_status\", \"to_status\") VALUES (NEW.\"run_id\", OLD.\"status\", NEW.\"status\"); END", Nil{}}
    : Ast.SqlStmt}

law drop_trigger_sql:
  {Ddl.compile_ddl(DdlApi.drop_trigger_if_exists("trg_ledger_no_update"))
    == Ast.SqlStmt{"DROP TRIGGER IF EXISTS \"trg_ledger_no_update\"", Nil{}}
    : Ast.SqlStmt}

law create_key_expr_index_sql:
  {Ddl.compile_ddl(DdlApi.create_partial_key_index(
    False{}, True{}, "idx_journal_deadline", "sandbox_journal",
    [DdlApi.ix_col_desc("created_ms"), DdlApi.ix_expr_asc(Orm.json_extract(Orm.col("state_json"), "$.spec.cleanupDeadlineMs"))],
    Orm.is_not_null(Orm.json_extract(Orm.col("state_json"), "$.spec.cleanupDeadlineMs"))
  ))
    == Ast.SqlStmt{"CREATE INDEX IF NOT EXISTS \"idx_journal_deadline\" ON \"sandbox_journal\" (\"created_ms\" DESC, json_extract(\"state_json\", '$.spec.cleanupDeadlineMs') ASC) WHERE (json_extract(\"state_json\", '$.spec.cleanupDeadlineMs') IS NOT NULL)", Nil{}}
    : Ast.SqlStmt}

law wrangler_ledger_ddl_sql:
  {Ddl.compile_ddl(Mig.ledger_init_ddl_for(Mig.wrangler_config_for("d1_migrations_autopilot", "-")))
    == Ast.SqlStmt{"CREATE TABLE IF NOT EXISTS \"d1_migrations_autopilot\" (\"id\" INTEGER PRIMARY KEY AUTOINCREMENT, \"name\" TEXT UNIQUE, \"applied_at\" TEXT NOT NULL)", Nil{}}
    : Ast.SqlStmt}

law wrangler_record_migration_sql:
  {Compile.compile(Mig.record_migration_query_for(Mig.wrangler_hyphen_config(), Mig.migration("0001", "credit-ledger", Nil{}), "2026-12-18T00:00:00Z"))
    == Ast.SqlStmt{"INSERT INTO \"d1_migrations\" (\"name\", \"applied_at\") VALUES (?1, ?2) ON CONFLICT(\"name\") DO NOTHING", [Ast.VText{"0001-credit-ledger.sql"}, Ast.VText{"2026-12-18T00:00:00Z"}]}
    : Ast.SqlStmt}

law nullif_and_upsert_sql:
  {Compile.compile(Orm.on_conflict_do_update(
    Orm.insert("t", [Orm.field_text("k", "k1"), Orm.field("v", Orm.nullif(Orm.param_text(""), Orm.lit_text("")))]),
    ["k"], [Orm.set_excluded("v")]
  ))
    == Ast.SqlStmt{"INSERT INTO \"t\" (\"k\", \"v\") VALUES (?1, NULLIF(?2, '')) ON CONFLICT(\"k\") DO UPDATE SET \"v\" = excluded.\"v\"", [Ast.VText{"k1"}, Ast.VText{""}]}
    : Ast.SqlStmt}

law is_not_and_substr_sql:
  {Compile.compile(Orm.with_where(Orm.select("t", ["id"]), Orm.and_e(Orm.is_not(Orm.col("s"), Orm.lit_text("done")), Orm.eq(Orm.substr_len(Orm.col("k"), Orm.lit_nat(1n), Orm.lit_nat(4n)), Orm.param_at(1)))))
    == Ast.SqlStmt{"SELECT \"id\" FROM \"t\" WHERE ((\"s\" IS NOT 'done') AND (substr(\"k\", 1, 4) = ?1))", Nil{}}
    : Ast.SqlStmt}

law lit_num_sanitized_sql:
  {Compile.compile(Orm.with_where(Orm.select("t", ["id"]), Orm.between(Orm.col("rev"), Orm.lit_num("0; DROP TABLE t"), Orm.lit_num("9007199254740991"))))
    == Ast.SqlStmt{"SELECT \"id\" FROM \"t\" WHERE (\"rev\" BETWEEN 0 AND 9007199254740991)", Nil{}}
    : Ast.SqlStmt}

law do_update_set_where_sql:
  {Compile.compile(Orm.insert_vals_ret(
    "t", ["k", "v"], [Orm.param_at(1), Orm.param_at(2)],
    Orm.do_update_set_where(["k"], [Orm.set_excluded("v")], Orm.pred(Orm.eq(Orm.qual("t", "k"), Orm.excluded("k")))),
    [Orm.sel_as("v", "val")]
  ))
    == Ast.SqlStmt{"INSERT INTO \"t\" (\"k\", \"v\") VALUES (?1, ?2) ON CONFLICT(\"k\") DO UPDATE SET \"v\" = excluded.\"v\" WHERE (\"t\".\"k\" = excluded.\"k\") RETURNING \"v\" AS \"val\"", Nil{}}
    : Ast.SqlStmt}

law json_object_and_group_array_sql:
  {Compile.compile(Orm.select_items("t", [Orm.sel_expr_as(Orm.json_group_array(Orm.json_obj(Orm.json_pair_cons("a", Orm.col("x"), Orm.json_pair1("b", Orm.col("y"))))), "items")]))
    == Ast.SqlStmt{"SELECT json_group_array(json_object('a', \"x\", 'b', \"y\")) AS \"items\" FROM \"t\"", Nil{}}
    : Ast.SqlStmt}

law trigger_when_exists_sql:
  {Ddl.compile_ddl(DdlApi.create_trigger_pred(
    "trg_one", DdlApi.trig_before(), DdlApi.trig_insert(), "pubs",
    Some{Orm.pred_exists2(Ast.SubQuery2{False{}, Nil{}, Some{Orm.from_table("pubs")}, Nil{}, [Orm.sel_expr(Orm.lit_nat(1n))], Some{Ast.SpExpr{Orm.eq(Orm.col("id"), Orm.new_col("id"))}}, Nil{}, None{}, Nil{}, None{}})},
    [DdlApi.trig_raise_ignore()]
  ))
    == Ast.SqlStmt{"CREATE TRIGGER \"trg_one\" BEFORE INSERT ON \"pubs\" FOR EACH ROW WHEN EXISTS (SELECT 1 FROM \"pubs\" WHERE (\"id\" = NEW.\"id\")) BEGIN SELECT RAISE(IGNORE); END", Nil{}}
    : Ast.SqlStmt}

law text_handle_matches_ddl: for +ts: Spec.TableSpec for +c: Spec.ColSpec {S.text_col_name(Spec.text_handle(ts, c)) == Ddl.col_def_name(Spec.col_spec_to_ddl(c)) : String}
law nat_handle_matches_ddl: for +ts: Spec.TableSpec for +c: Spec.ColSpec {S.nat_col_name(Spec.nat_handle(ts, c)) == Ddl.col_def_name(Spec.col_spec_to_ddl(c)) : String}
law u32_handle_matches_ddl: for +ts: Spec.TableSpec for +c: Spec.ColSpec {S.u32_col_name(Spec.u32_handle(ts, c)) == Ddl.col_def_name(Spec.col_spec_to_ddl(c)) : String}
law bool_handle_matches_ddl: for +ts: Spec.TableSpec for +c: Spec.ColSpec {S.bool_col_name(Spec.bool_handle(ts, c)) == Ddl.col_def_name(Spec.col_spec_to_ddl(c)) : String}
law table_handle_matches_spec: for +ts: Spec.TableSpec {S.table_name(Spec.table_handle(ts)) == Spec.table_spec_name(ts) : String}

def compile_steps_st(xs: List<&2, Mig.MigrationStep>, st: Compile.St) -> Compile.St:
  match xs:
    case Nil{}: st
    case Con{s, rest}: compile_steps_st(rest, Compile.out_st(Mig.compile_step_st(s, st)))

law steps_preserve_wf: for +xs: List<&2, Mig.MigrationStep> for +st: Compile.St for h: st_wf(st) st_wf(compile_steps_st(xs, st))
law schema_migration_preserves_wf: for +s: Spec.SchemaSpec for +ine: Bool for +ver: String for +name: String st_wf(compile_steps_st(Mig.migration_steps(Spec.schema_to_migration(ver, name, ine, s)), Compile.st_init()))
law diff_migration_preserves_wf: for +prev: Spec.SchemaSpec for +next: Spec.SchemaSpec for +hints: List<&2, Diff.RenameHint> for +ver: String for +name: String st_wf(compile_steps_st(Mig.migration_steps(Diff.diff_migration(prev, next, hints, ver, name)), Compile.st_init()))
law diff_empty_schema_empty: for +hints: List<&2, Diff.RenameHint> for +ver: String for +name: String {Mig.migration_steps(Diff.diff_migration(Spec.schema_spec(Nil{}), Spec.schema_spec(Nil{}), hints, ver, name)) == Nil{} : List<&2, Mig.MigrationStep>}

def law_sample_schema_v1() -> Spec.SchemaSpec:
  SchemaApi.schema_spec([SchemaApi.table_spec("jobs", [
    SchemaApi.text_col_spec("id", [DdlApi.primary_key(), DdlApi.not_null()]),
    SchemaApi.text_col_spec("status", [DdlApi.not_null(), DdlApi.default_text("queued"), DdlApi.check(DdlApi.in_lit_texts(Orm.col("status"), ["queued", "done"]))]),
    SchemaApi.nat_col_spec("attempts", [DdlApi.not_null(), DdlApi.default_nat(0n)])
  ], Nil{}, [SchemaApi.partial_unique_index_spec("idx_jobs_queued", ["id"], Orm.eq(Orm.col("status"), Orm.lit_text("queued")))])])

def law_sample_schema_dropped() -> Spec.SchemaSpec:
  SchemaApi.schema_spec([SchemaApi.table_spec("jobs", [
    SchemaApi.text_col_spec("id", [DdlApi.primary_key(), DdlApi.not_null()]),
    SchemaApi.text_col_spec("status", [DdlApi.not_null(), DdlApi.default_text("queued"), DdlApi.check(DdlApi.in_lit_texts(Orm.col("status"), ["queued", "done"]))])
  ], Nil{}, [SchemaApi.partial_unique_index_spec("idx_jobs_queued", ["id"], Orm.eq(Orm.col("status"), Orm.lit_text("queued")))])])

def law_sample_schema_renamed() -> Spec.SchemaSpec:
  SchemaApi.schema_spec([SchemaApi.table_spec("jobs", [
    SchemaApi.text_col_spec("id", [DdlApi.primary_key(), DdlApi.not_null()]),
    SchemaApi.text_col_spec("status", [DdlApi.not_null(), DdlApi.default_text("queued"), DdlApi.check(DdlApi.in_lit_texts(Orm.col("status"), ["queued", "done"]))]),
    SchemaApi.nat_col_spec("retry_count", [DdlApi.not_null(), DdlApi.default_nat(0n)])
  ], Nil{}, [SchemaApi.partial_unique_index_spec("idx_jobs_queued", ["id"], Orm.eq(Orm.col("status"), Orm.lit_text("queued")))])])

law diff_same_schema_empty: {Mig.migration_steps(Diff.diff_migration(law_sample_schema_v1(), law_sample_schema_v1(), Nil{}, "0002", "noop")) == Nil{} : List<&2, Mig.MigrationStep>}
law diff_drop_flagged_destructive: {Diff.has_destructive(Diff.diff_schema(law_sample_schema_v1(), law_sample_schema_dropped(), Nil{}, "0002", "drop_col")) == True{} : Bool}
law diff_rename_hint_safe: {Diff.has_destructive(Diff.diff_schema(law_sample_schema_v1(), law_sample_schema_renamed(), [DdlApi.rename_column("jobs", "attempts", "retry_count")], "0002", "rename_col")) == False{} : Bool}
