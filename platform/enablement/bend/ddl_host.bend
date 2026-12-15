import Base
import ../../../compiler/ast.bend as Ast
import ../../../compiler/ddl.bend as DdlT
import ../../../compiler/migrate.bend as MigT
import ../../../orm.bend as Orm
import ../../../ddl.bend as Ddl
import ../../../batch.bend as Batch

# Pure Bend2 module compiled to JS via js_lib(book, true) to verify declarative
# SQLite/D1 DDL, ordered migrations, table-rebuild evolution, and Cloudflare
# Worker { sql, params } host ergonomics end-to-end against live SQLite.

def ddl_accounts() -> DdlT.DdlStmt:
  Ddl.create_table_strict_if_not_exists(
    "accounts",
    [
      Ddl.text_col("account_id", [Ddl.primary_key(), Ddl.not_null(), Ddl.check(Orm.gt(Orm.length(Orm.col("account_id")), Orm.lit_nat(0n)))]),
      Ddl.text_col("email", [Ddl.not_null(), Ddl.unique()]),
      Ddl.int_col("credits", [Ddl.not_null(), Ddl.default_nat(0n)]),
      Ddl.real_col("weight", [Ddl.default_nat(1n)]),
      Ddl.blob_col("avatar", [Ddl.default_null()])
    ],
    Nil{}
  )

def ddl_runs_v1() -> DdlT.DdlStmt:
  Ddl.create_table_strict_if_not_exists(
    "runs",
    [
      Ddl.text_col("run_id", [Ddl.primary_key(), Ddl.not_null(), Ddl.check(Orm.gt(Orm.length(Orm.col("run_id")), Orm.lit_nat(0n)))]),
      Ddl.text_col("account_id", [Ddl.not_null(), Ddl.references_on_delete("accounts", "account_id", Ddl.fk_cascade())]),
      Ddl.text_col("status", [Ddl.not_null(), Ddl.default_text("queued"), Ddl.check(Ddl.in_lit_texts(Orm.col("status"), ["queued", "running", "done"]))]),
      Ddl.int_col("priority", [Ddl.not_null(), Ddl.default_nat(0n), Ddl.check(Ddl.between(Orm.col("priority"), Orm.lit_nat(0n), Orm.lit_nat(100n)))]),
      Ddl.text_col("meta_json", [Ddl.check(Orm.or_e(Orm.is_null(Orm.col("meta_json")), Orm.json_valid(Orm.col("meta_json"))))]),
      Ddl.int_col("finished_ms", Nil{})
    ],
    [
      Ddl.table_check(Orm.or_e(Orm.ne(Orm.col("status"), Orm.lit_text("done")), Orm.is_not_null(Orm.col("finished_ms"))))
    ]
  )

def ddl_runs_v2() -> DdlT.DdlStmt:
  Ddl.create_table_strict(
    "runs",
    [
      Ddl.text_col("run_id", [Ddl.primary_key(), Ddl.not_null(), Ddl.check(Orm.gt(Orm.length(Orm.col("run_id")), Orm.lit_nat(0n)))]),
      Ddl.text_col("account_id", [Ddl.not_null(), Ddl.references_on_delete("accounts", "account_id", Ddl.fk_cascade())]),
      Ddl.text_col("status", [Ddl.not_null(), Ddl.default_text("queued"), Ddl.check(Ddl.in_lit_texts(Orm.col("status"), ["queued", "running", "done", "cancelled"]))]),
      Ddl.int_col("priority", [Ddl.not_null(), Ddl.default_nat(0n), Ddl.check(Ddl.between(Orm.col("priority"), Orm.lit_nat(0n), Orm.lit_nat(100n)))]),
      Ddl.text_col("meta_json", [Ddl.check(Orm.or_e(Orm.is_null(Orm.col("meta_json")), Orm.json_valid(Orm.col("meta_json"))))]),
      Ddl.int_col("finished_ms", Nil{}),
      Ddl.text_col("note", [Ddl.default_null()])
    ],
    [
      Ddl.table_check(Orm.or_e(Orm.ne(Orm.col("status"), Orm.lit_text("done")), Orm.is_not_null(Orm.col("finished_ms"))))
    ]
  )

def ddl_run_artifacts() -> DdlT.DdlStmt:
  Ddl.create_table_strict_if_not_exists(
    "run_artifacts",
    [
      Ddl.text_col("run_id", [Ddl.not_null()]),
      Ddl.text_col("slot", [Ddl.not_null()]),
      Ddl.text_col("digest", [Ddl.not_null()])
    ],
    [
      Ddl.pk(["run_id", "slot"]),
      Ddl.unique_cols(["run_id", "digest"]),
      Ddl.foreign_key_on_delete(["run_id"], "runs", ["run_id"], Ddl.fk_cascade())
    ]
  )

def idx_runs_active_account() -> DdlT.DdlStmt:
  Ddl.create_partial_index(
    True{},
    True{},
    "idx_runs_active_account",
    "runs",
    ["account_id"],
    Orm.is_null(Orm.col("finished_ms"))
  )

def m0001_init() -> MigT.Migration:
  Ddl.migration("0001", "init", [
    Ddl.step_ddl(Ddl.d1_migrations_table()),
    Ddl.step_ddl(ddl_accounts()),
    Ddl.step_ddl(ddl_runs_v1()),
    Ddl.step_ddl(ddl_run_artifacts()),
    Ddl.step_ddl(idx_runs_active_account()),
    Ddl.step_ddl(Ddl.create_index_if_not_exists("idx_runs_status", "runs", ["status", "priority"]))
  ])

def m0002_add_note() -> MigT.Migration:
  Ddl.migration("0002", "add_note", [
    Ddl.step_ddl(Ddl.alter_add_column("runs", Ddl.text_col("note", [Ddl.default_null()]))),
    Ddl.step_ddl(Ddl.drop_index_if_exists("idx_runs_status")),
    Ddl.step_ddl(Ddl.create_index_if_not_exists("idx_runs_status_v2", "runs", ["status", "account_id"]))
  ])

def m0003_widen_status() -> MigT.Migration:
  Ddl.migration(
    "0003",
    "widen_status",
    Ddl.rebuild_table_steps(
      "runs",
      "runs_old",
      ddl_runs_v2(),
      ["run_id", "account_id", "status", "priority", "meta_json", "finished_ms", "note"],
      [
        idx_runs_active_account(),
        Ddl.create_index_if_not_exists("idx_runs_status_v2", "runs", ["status", "account_id"])
      ]
    )
  )

def m0004_temp_drop() -> MigT.Migration:
  Ddl.migration("0004", "temp_drop", [
    Ddl.step_ddl(Ddl.create_table_strict_if_not_exists("scratch", [Ddl.text_col("id", [Ddl.primary_key(), Ddl.not_null()])], Nil{})),
    Ddl.step_ddl(Ddl.drop_table_if_exists("scratch"))
  ])

def pre_rebuild_migrations() -> List<&2, MigT.Migration>:
  [m0001_init(), m0002_add_note()]

def post_rebuild_migrations() -> List<&2, MigT.Migration>:
  [m0003_widen_status(), m0004_temp_drop()]

def all_migrations() -> List<&2, MigT.Migration>:
  [m0001_init(), m0002_add_note(), m0003_widen_status(), m0004_temp_drop()]

# JS-host callable entrypoints (return JSON strings or SQL text directly)
def migration_manifest_json() -> String:
  Batch.encode_migration_manifest(all_migrations())

def pre_rebuild_sql() -> String:
  Ddl.render_migrations_sql(pre_rebuild_migrations())

def post_rebuild_sql() -> String:
  Ddl.render_migrations_sql(post_rebuild_migrations())

def upsert_account_prepared(account_id: String, email: String, credits: Nat) -> String:
  Batch.encode_prepared_query(
    Orm.on_conflict_do_update(
      Orm.insert("accounts", [
        Orm.field_text("account_id", account_id),
        Orm.field_text("email", email),
        Orm.field_nat("credits", credits)
      ]),
      ["account_id"],
      [Orm.set_excluded("email"), Orm.set_excluded("credits")]
    )
  )

def insert_run_prepared(run_id: String, account_id: String, status: String, priority: Nat, meta_json: String) -> String:
  Batch.encode_prepared_query(
    Orm.on_conflict_do_nothing(
      Orm.insert("runs", [
        Orm.field_text("run_id", run_id),
        Orm.field_text("account_id", account_id),
        Orm.field_text("status", status),
        Orm.field_nat("priority", priority),
        Orm.field("meta_json", Orm.nullif(Orm.param_text(meta_json), Orm.lit_text("")))
      ]),
      ["run_id"]
    )
  )

def finish_run_prepared(run_id: String, finished_ms: Nat) -> String:
  Batch.encode_prepared_query(
    Orm.with_where(
      Orm.update("runs", [
        Orm.set_text("status", "done"),
        Orm.set_nat("finished_ms", finished_ms)
      ]),
      Orm.col_eq_text("run_id", run_id)
    )
  )

def record_m1_prepared(applied_at: String) -> String:
  Batch.encode_prepared_query(Ddl.record_migration(m0001_init(), applied_at))

def list_migrations_prepared() -> String:
  Batch.encode_prepared_query(Ddl.list_applied_migrations())
