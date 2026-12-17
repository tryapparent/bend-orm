import Base
import ../../../compiler/ast.bend as Ast
import ../../../compiler/diff.bend as DiffT
import ../../../compiler/migrate.bend as MigT
import ../../../compiler/schema.bend as ST
import ../../../compiler/spec.bend as SpecT
import ../../../orm.bend as Orm
import ../../../ddl.bend as Ddl
import ../../../schema.bend as Schema
import ../../../batch.bend as Batch
import ../../../decode.bend as Decode
import ../../../d1/decode.bend as DecT

# End-to-end Bend2 host module verifying:
#   1. Single-source-of-truth SchemaSpec -> DDL + typed query handles
#   2. Declarative diff(v1, v2, hints) covering ADD COLUMN, index add/change,
#      RenameColumn hint, new table, and 4-step CHECK-widening table rebuild
#   3. Destructive-change guard (unguarded rename fails safe_migration)
#   4. Reviewable SQL preview & Bend2 source emitter

# Shared single-source-of-truth column specs
def col_acct_id() -> SpecT.ColSpec:
  Schema.text_col_spec("account_id", [Ddl.primary_key(), Ddl.not_null()])

def col_acct_email() -> SpecT.ColSpec:
  Schema.text_col_spec("email", [Ddl.not_null(), Ddl.unique()])

def col_acct_plan_v1() -> SpecT.ColSpec:
  Schema.text_col_spec("plan_tier", [Ddl.not_null(), Ddl.default_text("free")])

def col_acct_tier_v2() -> SpecT.ColSpec:
  Schema.text_col_spec("tier", [Ddl.not_null(), Ddl.default_text("free")])

def col_acct_note_v2() -> SpecT.ColSpec:
  Schema.text_col_spec("note", [Ddl.default_null()])

def col_run_id() -> SpecT.ColSpec:
  Schema.text_col_spec("run_id", [Ddl.primary_key(), Ddl.not_null(), Ddl.check(Orm.gt(Orm.length(Orm.col("run_id")), Orm.lit_nat(0n)))])

def col_run_acct() -> SpecT.ColSpec:
  Schema.text_col_spec("account_id", [Ddl.not_null(), Ddl.references_on_delete("accounts", "account_id", Ddl.fk_cascade())])

def col_run_status_v1() -> SpecT.ColSpec:
  Schema.text_col_spec("status", [Ddl.not_null(), Ddl.default_text("queued"), Ddl.check(Ddl.in_lit_texts(Orm.col("status"), ["queued", "running", "done"]))])

def col_run_status_v2() -> SpecT.ColSpec:
  Schema.text_col_spec("status", [Ddl.not_null(), Ddl.default_text("queued"), Ddl.check(Ddl.in_lit_texts(Orm.col("status"), ["queued", "running", "done", "cancelled"]))])

def col_run_priority() -> SpecT.ColSpec:
  Schema.nat_col_spec("priority", [Ddl.not_null(), Ddl.default_nat(0n), Ddl.check(Ddl.between(Orm.col("priority"), Orm.lit_nat(0n), Orm.lit_nat(100n)))])

def col_run_finished() -> SpecT.ColSpec:
  Schema.nat_col_spec("finished_ms", Nil{})

def col_run_summary_v2() -> SpecT.ColSpec:
  Schema.text_col_spec("summary", [Ddl.default_null()])

def col_audit_id() -> SpecT.ColSpec:
  Schema.text_col_spec("event_id", [Ddl.primary_key(), Ddl.not_null()])

def col_audit_acct() -> SpecT.ColSpec:
  Schema.text_col_spec("account_id", [Ddl.not_null(), Ddl.references_on_delete("accounts", "account_id", Ddl.fk_cascade())])

def col_audit_kind() -> SpecT.ColSpec:
  Schema.text_col_spec("kind", [Ddl.not_null()])

# v1 & v2 TableSpecs & SchemaSpecs
def accounts_v1() -> SpecT.TableSpec:
  Schema.table_spec(
    "accounts",
    [col_acct_id(), col_acct_email(), col_acct_plan_v1()],
    Nil{},
    [Schema.index_spec("idx_accounts_plan", ["plan_tier"])]
  )

def accounts_v2() -> SpecT.TableSpec:
  Schema.table_spec(
    "accounts",
    [col_acct_id(), col_acct_email(), col_acct_tier_v2(), col_acct_note_v2()],
    Nil{},
    [Schema.index_spec("idx_accounts_tier", ["tier"])]
  )

def runs_v1() -> SpecT.TableSpec:
  Schema.table_spec(
    "runs",
    [col_run_id(), col_run_acct(), col_run_status_v1(), col_run_priority(), col_run_finished()],
    [Ddl.table_check(Orm.or_e(Orm.ne(Orm.col("status"), Orm.lit_text("done")), Orm.is_not_null(Orm.col("finished_ms"))))],
    [
      Schema.partial_unique_index_spec("idx_runs_active_account", ["account_id"], Orm.is_null(Orm.col("finished_ms"))),
      Schema.index_spec("idx_runs_status", ["status", "priority"])
    ]
  )

def runs_v2() -> SpecT.TableSpec:
  Schema.table_spec(
    "runs",
    [col_run_id(), col_run_acct(), col_run_status_v2(), col_run_priority(), col_run_finished(), col_run_summary_v2()],
    [Ddl.table_check(Orm.or_e(Orm.ne(Orm.col("status"), Orm.lit_text("done")), Orm.is_not_null(Orm.col("finished_ms"))))],
    [
      Schema.partial_unique_index_spec("idx_runs_active_account", ["account_id"], Orm.is_null(Orm.col("finished_ms"))),
      Schema.index_spec("idx_runs_status", ["status", "account_id"])
    ]
  )

def audit_log_v2() -> SpecT.TableSpec:
  Schema.table_spec(
    "audit_log",
    [col_audit_id(), col_audit_acct(), col_audit_kind()],
    Nil{},
    [Schema.index_spec("idx_audit_account", ["account_id"])]
  )

def schema_v1() -> SpecT.SchemaSpec:
  Schema.schema_spec([accounts_v1(), runs_v1()])

def schema_v2() -> SpecT.SchemaSpec:
  Schema.schema_spec([accounts_v2(), runs_v2(), audit_log_v2()])

def v1_to_v2_hints() -> List<&2, DiffT.RenameHint>:
  [Ddl.rename_column("accounts", "plan_tier", "tier")]

def diff_v1_to_v2_plan() -> DiffT.DiffPlan:
  Ddl.diff_schema(schema_v1(), schema_v2(), v1_to_v2_hints(), "0002", "v1_to_v2")

def diff_v1_to_v2_unguarded_plan() -> DiffT.DiffPlan:
  Ddl.diff_schema(schema_v1(), schema_v2(), Nil{}, "0002", "v1_to_v2_unguarded")

# JS-host entrypoints
def v1_schema_sql() -> String:
  Schema.render_schema_spec_sql(True{}, schema_v1())

def v2_schema_sql() -> String:
  Schema.render_schema_spec_sql(True{}, schema_v2())

def diff_v1_to_v2_sql() -> String:
  Ddl.diff_sql_preview(diff_v1_to_v2_plan())

def diff_v1_to_v2_bend() -> String:
  Ddl.emit_diff_bend("m0002_v1_to_v2", diff_v1_to_v2_plan())

def diff_v1_to_v2_plan_json() -> String:
  Batch.encode_diff_plan_json("m0002_v1_to_v2", diff_v1_to_v2_plan())

def diff_unguarded_plan_json() -> String:
  Batch.encode_diff_plan_json("m0002_v1_to_v2_unguarded", diff_v1_to_v2_unguarded_plan())

def diff_v1_to_v2_is_safe() -> Bool:
  Bool.not(Ddl.diff_has_destructive(diff_v1_to_v2_plan()))

def diff_unguarded_is_destructive() -> Bool:
  Ddl.diff_has_destructive(diff_v1_to_v2_unguarded_plan())

def diff_unguarded_preview() -> String:
  Ddl.diff_sql_preview(diff_v1_to_v2_unguarded_plan())

def diff_v2_self_steps_count() -> Nat:
  List.length(&2, MigT.MigrationStep, Ddl.migration_steps(Ddl.diff_migration(schema_v2(), schema_v2(), Nil{}, "0003", "noop")))

# Typed queries built strictly from derived handles (zero duplicate names)
def insert_account_v1_prepared(acct_id: String, email: String, plan_tier: String) -> String:
  +t : SpecT.TableSpec = accounts_v1()
  Batch.encode_prepared_query(
    Schema.insert_into(Schema.table_from_spec(t), [
      Schema.t_field(Schema.text_col_from_spec(t, col_acct_id()), acct_id),
      Schema.t_field(Schema.text_col_from_spec(t, col_acct_email()), email),
      Schema.t_field(Schema.text_col_from_spec(t, col_acct_plan_v1()), plan_tier)
    ])
  )

def insert_account_v2_prepared(acct_id: String, email: String, tier: String) -> String:
  +t : SpecT.TableSpec = accounts_v2()
  Batch.encode_prepared_query(
    Schema.insert_into(Schema.table_from_spec(t), [
      Schema.t_field(Schema.text_col_from_spec(t, col_acct_id()), acct_id),
      Schema.t_field(Schema.text_col_from_spec(t, col_acct_email()), email),
      Schema.t_field(Schema.text_col_from_spec(t, col_acct_tier_v2()), tier)
    ])
  )

def opt_nat(flag: Bool, v: Nat) -> Maybe<&2, Nat>:
  match flag:
    case True{}: Some{v}
    case False{}: None{}

def insert_run_v1_prepared(run_id: String, acct_id: String, status: String, prio: Nat, has_fin: Bool, fin_ms: Nat) -> String:
  +t : SpecT.TableSpec = runs_v1()
  Batch.encode_prepared_query(
    Schema.insert_into(Schema.table_from_spec(t), [
      Schema.t_field(Schema.text_col_from_spec(t, col_run_id()), run_id),
      Schema.t_field(Schema.text_col_from_spec(t, col_run_acct()), acct_id),
      Schema.t_field(Schema.text_col_from_spec(t, col_run_status_v1()), status),
      Schema.n_field(Schema.nat_col_from_spec(t, col_run_priority()), prio),
      Schema.n_field_maybe(Schema.nat_col_from_spec(t, col_run_finished()), opt_nat(has_fin, fin_ms))
    ])
  )

def insert_run_v2_prepared(run_id: String, acct_id: String, status: String, prio: Nat, has_fin: Bool, fin_ms: Nat) -> String:
  +t : SpecT.TableSpec = runs_v2()
  Batch.encode_prepared_query(
    Schema.insert_into(Schema.table_from_spec(t), [
      Schema.t_field(Schema.text_col_from_spec(t, col_run_id()), run_id),
      Schema.t_field(Schema.text_col_from_spec(t, col_run_acct()), acct_id),
      Schema.t_field(Schema.text_col_from_spec(t, col_run_status_v2()), status),
      Schema.n_field(Schema.nat_col_from_spec(t, col_run_priority()), prio),
      Schema.n_field_maybe(Schema.nat_col_from_spec(t, col_run_finished()), opt_nat(has_fin, fin_ms))
    ])
  )

def insert_audit_v2_prepared(event_id: String, acct_id: String, kind: String) -> String:
  +t : SpecT.TableSpec = audit_log_v2()
  Batch.encode_prepared_query(
    Schema.insert_into(Schema.table_from_spec(t), [
      Schema.t_field(Schema.text_col_from_spec(t, col_audit_id()), event_id),
      Schema.t_field(Schema.text_col_from_spec(t, col_audit_acct()), acct_id),
      Schema.t_field(Schema.text_col_from_spec(t, col_audit_kind()), kind)
    ])
  )

# Topological FK sort verification (child listed before parent)
def reverse_order_v2() -> SpecT.SchemaSpec:
  Schema.schema_spec([audit_log_v2(), runs_v2(), accounts_v2()])

def reverse_order_init_sql() -> String:
  Ddl.diff_sql_preview(Ddl.diff_schema(Schema.schema_spec(Nil{}), reverse_order_v2(), Nil{}, "0001", "topo_init"))

def reverse_order_drop_sql() -> String:
  Ddl.diff_sql_preview(Ddl.diff_schema(reverse_order_v2(), Schema.schema_spec(Nil{}), Nil{}, "0002", "topo_drop"))

# Migration checksum determinism
def m0002_checksum() -> String:
  Ddl.migration_checksum(Ddl.diff_plan_migration(diff_v1_to_v2_plan()))

def ledger_init_sql() -> String:
  Ddl.render(Ddl.d1_migrations_ledger_table())

def record_m2_checksum_prepared(applied_at: String) -> String:
  Batch.encode_prepared_query(Ddl.record_migration_checksum(Ddl.diff_plan_migration(diff_v1_to_v2_plan()), applied_at))

def list_checksums_prepared() -> String:
  Batch.encode_prepared_query(Ddl.list_applied_checksums())

# Increment 1 SQL AST completeness probes (bulk insert, GROUP BY/HAVING, CASE, LIKE, CAST, EXISTS, alias, UNION ALL, partial-index upsert)
def bulk_insert_audit_prepared() -> String:
  Batch.encode_prepared_query(
    Orm.insert_many("audit_log", ["event_id", "account_id", "kind"], [
      [Orm.param_text("ev-2"), Orm.param_text("acct-1"), Orm.param_text("login")],
      [Orm.param_text("ev-3"), Orm.param_text("acct-1"), Orm.param_text("login")]
    ])
  )

def group_having_stats_prepared() -> String:
  Batch.encode_prepared_query(
    Orm.with_having(
      Orm.with_group_by(
        Orm.select_items("runs", [
          Orm.sel("account_id"),
          Orm.sel_expr_as(Orm.avg(Orm.col("priority")), "avg_prio"),
          Orm.sel_expr_as(Orm.count_distinct(Orm.col("status")), "distinct_statuses")
        ]),
        ["account_id"]
      ),
      Orm.ge(Orm.count_all(), Orm.param_nat(2n))
    )
  )

def expr_showcase_prepared() -> String:
  Batch.encode_prepared_query(
    Orm.with_where(
      Orm.select_items("accounts", [
        Orm.sel_expr_as(Orm.upper(Orm.col("tier")), "tier_up"),
        Orm.sel_expr_as(Orm.case_when(Orm.like(Orm.lower(Orm.col("email")), Orm.param_text("%@example.com")), Orm.lit_text("internal"), Orm.lit_text("external")), "domain_kind"),
        Orm.sel_expr_as(Orm.concat(Orm.cast_text(Orm.lit_nat(42n)), Orm.lit_text("!")), "tag")
      ]),
      Orm.like(Orm.col("email"), Orm.param_text("a%"))
    )
  )

def exists_alias_union_prepared() -> String:
  q1 : Ast.Query = Orm.with_pred(
    Orm.from_as(Orm.select_items("accounts", [Orm.sel_expr_as(Orm.qual("a", "account_id"), "id")]), "a"),
    Orm.pred_exists(Orm.subquery("runs", [Orm.sel("run_id")], Some{Orm.eq(Orm.qual("runs", "account_id"), Orm.qual("a", "account_id"))}, Nil{}, None{}))
  )
  q2 : Ast.Query = Orm.select_items("audit_log", [Orm.sel_expr_as(Orm.col("event_id"), "id")])
  Batch.encode_prepared_query(Orm.union_all(q1, q2))

def partial_upsert_active_run_prepared(run_id: String, acct_id: String, prio: Nat) -> String:
  Batch.encode_prepared_query(
    Orm.on_conflict_where_do_update(
      Orm.insert("runs", [
        Orm.field_text("run_id", run_id),
        Orm.field_text("account_id", acct_id),
        Orm.field_text("status", "running"),
        Orm.field_nat("priority", prio)
      ]),
      ["account_id"],
      Orm.is_null(Orm.col("finished_ms")),
      [Orm.set_excluded("priority"), Orm.set_text("status", "running")]
    )
  )

# Increment 2 Result-based Decode + signed Int verification
def fmt_req_int(res: Result<&2, &2, String, ST.SignedInt>) -> String:
  match res:
    case Fail{e}: e
    case Done{si}:
      match si:
        case ST.SignedInt{True{}, mag}: "-" ++ Nat.show(mag)
        case ST.SignedInt{False{}, mag}: Nat.show(mag)

def fmt_opt_text(res: Result<&2, &2, String, Maybe<&2, String>>) -> String:
  match res:
    case Fail{e}: e
    case Done{m}:
      match m:
        case None{}: "NULL"
        case Some{v}: v

def fmt_req_nat(res: Result<&2, &2, String, Nat>) -> String:
  match res:
    case Fail{e}: e
    case Done{n}: Nat.show(n)

def decode_first_row(rows: List<&2, DecT.Row>) -> String:
  match rows:
    case Nil{}: "empty"
    case Con{+r, _}:
      +t : ST.Table = Schema.table("probe", ["id"])
      fmt_req_int(Decode.req_int(r, Schema.int_col(t, "delta")))
        ++ "|" ++ fmt_opt_text(Decode.opt_text(r, Schema.null_text_col(t, "note")))
        ++ "|" ++ fmt_req_nat(Decode.req_nat(r, Schema.nat_col(t, "label")))

def decode_probe_results(resp_json: String) -> String:
  decode_first_row(Decode.first_rows(Decode.parse_batch_response(resp_json)))
