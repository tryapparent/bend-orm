import Base
import ../../../compiler/ast.bend as Ast
import ../../../compiler/ddl.bend as DdlT
import ../../../compiler/migrate.bend as MigT
import ../../../compiler/spec.bend as SpecT
import ../../../orm.bend as Orm
import ../../../ddl.bend as Ddl
import ../../../schema.bend as Schema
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

# v0.4.0 verification: triggers (RAISE + NEW/OLD + UPDATE OF), DESC & json_extract
# expression indexes, custom migrations_table, and hyphenated filenames.

def ddl_credit_ledger() -> DdlT.DdlStmt:
  Ddl.create_table_strict_if_not_exists(
    "credit_ledger",
    [
      Ddl.text_col("entry_id", [Ddl.primary_key(), Ddl.not_null()]),
      Ddl.text_col("account_id", [Ddl.not_null()]),
      Ddl.int_col("delta", [Ddl.not_null()])
    ],
    Nil{}
  )

def ddl_credit_audit() -> DdlT.DdlStmt:
  Ddl.create_table_strict_if_not_exists(
    "credit_audit",
    [
      Ddl.text_col("entry_id", [Ddl.primary_key(), Ddl.not_null()]),
      Ddl.text_col("account_id", [Ddl.not_null()]),
      Ddl.int_col("delta", [Ddl.not_null()])
    ],
    Nil{}
  )

def ddl_account_totals() -> DdlT.DdlStmt:
  Ddl.create_table_strict_if_not_exists(
    "account_totals",
    [
      Ddl.text_col("account_id", [Ddl.primary_key(), Ddl.not_null()]),
      Ddl.int_col("total", [Ddl.not_null(), Ddl.default_nat(0n)])
    ],
    Nil{}
  )

def ddl_run_status_audit() -> DdlT.DdlStmt:
  Ddl.create_table_strict_if_not_exists(
    "run_status_audit",
    [
      Ddl.text_col("run_id", [Ddl.not_null()]),
      Ddl.text_col("from_status", [Ddl.not_null()]),
      Ddl.text_col("to_status", [Ddl.not_null()])
    ],
    Nil{}
  )

def ddl_journal_entries() -> DdlT.DdlStmt:
  Ddl.create_table_strict_if_not_exists(
    "journal_entries",
    [
      Ddl.text_col("id", [Ddl.primary_key(), Ddl.not_null()]),
      Ddl.int_col("created_ms", [Ddl.not_null()]),
      Ddl.text_col("state_json", [Ddl.not_null(), Ddl.check(Orm.json_valid(Orm.col("state_json")))])
    ],
    Nil{}
  )

def trg_ledger_no_update() -> DdlT.DdlStmt:
  Ddl.create_trigger_if_not_exists(
    "trg_ledger_no_update",
    Ddl.trig_before(),
    Ddl.trig_update(),
    "credit_ledger",
    None{},
    [Ddl.trig_raise_abort("credit_ledger is append-only")]
  )

def trg_ledger_no_delete() -> DdlT.DdlStmt:
  Ddl.create_trigger_if_not_exists(
    "trg_ledger_no_delete",
    Ddl.trig_before(),
    Ddl.trig_delete(),
    "credit_ledger",
    None{},
    [Ddl.trig_raise_abort("credit_ledger cannot be deleted")]
  )

def trg_ledger_after_insert() -> DdlT.DdlStmt:
  Ddl.create_trigger_if_not_exists(
    "trg_ledger_after_insert",
    Ddl.trig_after(),
    Ddl.trig_insert(),
    "credit_ledger",
    Some{Orm.ne(Orm.new_col("delta"), Orm.lit_nat(0n))},
    [
      Ddl.trig_query(
        Orm.with_where(
          Orm.update("account_totals", [
            Orm.set("total", Orm.add(Orm.col("total"), Orm.new_col("delta")))
          ]),
          Orm.eq(Orm.col("account_id"), Orm.new_col("account_id"))
        )
      ),
      Ddl.trig_query(
        Orm.insert("credit_audit", [
          Orm.field("entry_id", Orm.new_col("entry_id")),
          Orm.field("account_id", Orm.new_col("account_id")),
          Orm.field("delta", Orm.new_col("delta"))
        ])
      )
    ]
  )

def trg_runs_status_audit() -> DdlT.DdlStmt:
  Ddl.create_trigger_if_not_exists(
    "trg_runs_status_audit",
    Ddl.trig_after(),
    Ddl.trig_update_of(["status"]),
    "runs",
    Some{Orm.ne(Orm.old_col("status"), Orm.new_col("status"))},
    [
      Ddl.trig_query(
        Orm.insert("run_status_audit", [
          Orm.field("run_id", Orm.new_col("run_id")),
          Orm.field("from_status", Orm.old_col("status")),
          Orm.field("to_status", Orm.new_col("status"))
        ])
      )
    ]
  )

def idx_journal_created_desc() -> DdlT.DdlStmt:
  Ddl.create_key_index_if_not_exists(
    "idx_journal_created_desc",
    "journal_entries",
    [Ddl.ix_col_desc("created_ms"), Ddl.ix_col_asc("id")]
  )

def idx_journal_cleanup_deadline() -> DdlT.DdlStmt:
  Ddl.create_partial_key_index(
    False{},
    True{},
    "idx_journal_cleanup_deadline",
    "journal_entries",
    [Ddl.ix_expr_asc(Orm.json_extract(Orm.col("state_json"), "$.spec.cleanupDeadlineMs"))],
    Orm.is_not_null(Orm.json_extract(Orm.col("state_json"), "$.spec.cleanupDeadlineMs"))
  )

def m_v04_0001_ledger() -> MigT.Migration:
  Ddl.migration("0001", "credit-ledger", [
    Ddl.step_ddl(ddl_credit_ledger()),
    Ddl.step_ddl(ddl_credit_audit()),
    Ddl.step_ddl(ddl_account_totals()),
    Ddl.step_ddl(ddl_run_status_audit()),
    Ddl.step_ddl(ddl_journal_entries())
  ])

def m_v04_0002_triggers_and_indexes() -> MigT.Migration:
  Ddl.migration("0002", "triggers-and-indexes", [
    Ddl.step_ddl(trg_ledger_no_update()),
    Ddl.step_ddl(trg_ledger_no_delete()),
    Ddl.step_ddl(trg_ledger_after_insert()),
    Ddl.step_ddl(trg_runs_status_audit()),
    Ddl.step_ddl(idx_journal_created_desc()),
    Ddl.step_ddl(idx_journal_cleanup_deadline())
  ])

def v04_migrations_sql() -> String:
  Ddl.render_migrations_sql([m_v04_0001_ledger(), m_v04_0002_triggers_and_indexes()])

def v04_hyphen_manifest_json() -> String:
  Batch.encode_migration_manifest_with_sep("-", [m_v04_0001_ledger(), m_v04_0002_triggers_and_indexes()])

def drop_ledger_update_trigger_sql() -> String:
  Ddl.render(Ddl.drop_trigger_if_exists("trg_ledger_no_update"))

def diff_index_dir_change_sql() -> String:
  +cols : List<&2, SpecT.ColSpec> = [
    Schema.text_col_spec("id", [Ddl.primary_key(), Ddl.not_null()]),
    Schema.nat_col_spec("created_ms", [Ddl.not_null()])
  ]
  s1 : SpecT.SchemaSpec = Schema.schema_spec([
    Schema.table_spec("events", cols, Nil{}, [Schema.key_index_spec("idx_events_created", [Ddl.ix_col_asc("created_ms")])])
  ])
  s2 : SpecT.SchemaSpec = Schema.schema_spec([
    Schema.table_spec("events", cols, Nil{}, [Schema.key_index_spec("idx_events_created", [Ddl.ix_col_desc("created_ms")])])
  ])
  Ddl.diff_sql_preview(Ddl.diff_schema(s1, s2, Nil{}, "0002", "flip_index_dir"))

def v05_schema_sql() -> String:
  t_rev = Ddl.create_table_strict_if_not_exists("revocations", [
    Ddl.text_col("id", [Ddl.primary_key(), Ddl.not_null()]),
    Ddl.int_col("seq", [Ddl.not_null(), Ddl.default_num("0")]),
    Ddl.int_col("rev", [Ddl.not_null(), Ddl.check(Orm.between(Orm.col("rev"), Orm.lit_num("0"), Orm.lit_num("9007199254740991")))]),
    Ddl.text_col("repo_ids", [Ddl.check(Orm.or_e(Orm.is_null(Orm.col("repo_ids")), Orm.and_e(Orm.eq(Orm.json_type(Orm.col("repo_ids")), Orm.lit_text("array")), Orm.between(Orm.json_array_length(Orm.col("repo_ids")), Orm.lit_nat(1n), Orm.lit_nat(100n)))))])
  ], Nil{})
  t_repos = Ddl.create_table_strict_if_not_exists("repos", [
    Ddl.text_col("repo_id", [Ddl.primary_key(), Ddl.not_null()]),
    Ddl.text_col("owner", [Ddl.not_null()]),
    Ddl.int_col("enabled", [Ddl.not_null(), Ddl.default_nat(1n)])
  ], Nil{})
  t_ret = Ddl.create_table_strict_if_not_exists("retired", [
    Ddl.text_col("wf_id", [Ddl.primary_key(), Ddl.not_null()])
  ], Nil{})
  t_intents = Ddl.create_table_strict_if_not_exists("intents", [
    Ddl.text_col("attempt_id", [Ddl.primary_key(), Ddl.not_null()])
  ], Nil{})
  trg_seq = Ddl.create_trigger_if_not_exists(
    "trg_rev_seq", Ddl.trig_after(), Ddl.trig_insert(), "revocations", None{},
    [Ddl.trig_query(Orm.with_where(
      Orm.update("revocations", [Orm.set_sub("seq", Ast.SubQuery1{False{}, Some{Orm.from_table("revocations")}, Nil{}, [Orm.sel_expr(Orm.add(Orm.max_agg(Orm.col("seq")), Orm.lit_nat(1n)))], None{}, Nil{}, None{}, Nil{}, None{}})]),
      Orm.eq(Orm.col("id"), Orm.new_col("id"))
    ))]
  )
  trg_dis = Ddl.create_trigger_if_not_exists(
    "trg_rev_disable", Ddl.trig_after(), Ddl.trig_insert(), "revocations", None{},
    [Ddl.trig_query(Orm.with_pred(
      Orm.update("repos", [Orm.set("enabled", Orm.lit_nat(0n))]),
      Orm.pred_in_sub2(Orm.col("repo_id"), Ast.SubQuery2{False{}, Nil{}, Some{Orm.from_json_each(Orm.new_col("repo_ids"), None{})}, Nil{}, [Orm.sel("value")], None{}, Nil{}, None{}, Nil{}, None{}})
    ))]
  )
  cte1 : Ast.SubCte = Ast.SubCte{"r", Ast.SubQuery1{False{}, Some{Orm.from_table("retired")}, Nil{}, [Orm.sel_expr_as(Orm.substr(Orm.new_col("attempt_id"), Orm.add(Orm.length(Orm.col("wf_id")), Orm.lit_nat(2n))), "suffix")], Some{Orm.eq(Orm.substr_len(Orm.new_col("attempt_id"), Orm.lit_nat(1n), Orm.add(Orm.length(Orm.col("wf_id")), Orm.lit_nat(1n))), Orm.concat(Orm.col("wf_id"), Orm.lit_text("-")))}, Nil{}, None{}, Nil{}, None{}}}
  trg_ret = Ddl.create_trigger_pred_if_not_exists(
    "trg_block_retired", Ddl.trig_before(), Ddl.trig_insert(), "intents",
    Some{Orm.pred_exists2(Ast.SubQuery2{False{}, [cte1], Some{Orm.from_table("r")}, Nil{}, [Orm.sel_expr(Orm.lit_nat(1n))], Some{Ast.SpExpr{Orm.not_glob(Orm.col("suffix"), Orm.lit_text("*[^0-9]*"))}}, Nil{}, None{}, Nil{}, None{}})},
    [Ddl.trig_raise_abort("retired workflow")]
  )
  Ddl.render_migration_sql(Ddl.migration("0001", "v05", [
    Ddl.step_ddl(t_rev), Ddl.step_ddl(t_repos), Ddl.step_ddl(t_ret), Ddl.step_ddl(t_intents),
    Ddl.step_ddl(trg_seq), Ddl.step_ddl(trg_dis), Ddl.step_ddl(trg_ret)
  ]))

def v05_upsert_repo_sql() -> String:
  Orm.stmt_sql(Orm.compile(Orm.insert_vals_ret(
    "repos", ["repo_id", "owner", "enabled"], [Orm.param_at(1), Orm.param_at(2), Orm.lit_nat(1n)],
    Orm.do_update_set_where(["repo_id"], [Orm.set("enabled", Orm.lit_nat(1n))], Orm.pred(Orm.eq(Orm.qual("repos", "owner"), Orm.excluded("owner")))),
    [Orm.sel_as("repo_id", "repoId"), Orm.sel_as("owner", "owner")]
  )))

def v05_cte_exists_sql() -> String:
  q1 = Orm.with_where(Orm.select("repos", ["repo_id"]), Orm.is_not(Orm.col("owner"), Orm.param_at(1)))
  q2 = Orm.with_where(Orm.select("repos", ["repo_id"]), Orm.eq(Orm.col("enabled"), Orm.lit_nat(1n)))
  Orm.stmt_sql(Orm.compile(Orm.with_query("a", q1, Orm.with_next("b", q2, Orm.select_exists(Orm.select("b", ["repo_id"]), Some{"hasEnabled"})))))

def v05_json_agg_sql() -> String:
  inner = Orm.with_order(Orm.select("repos", ["repo_id", "enabled"]), [Orm.asc("repo_id")])
  Orm.stmt_sql(Orm.compile(Ast.QSelectFrom{
    inner, None{}, Nil{},
    [Ast.RichSel{Ast.SeJsonGroupArray{Ast.SeJsonObj{Ast.SeJsonPairCons{"id", Ast.SeExpr{Orm.col("repo_id")}, Ast.SeJsonPair1{"en", Ast.SeExpr{Orm.col("enabled")}}}}}, Some{"items"}}],
    None{}, Nil{}, None{}, Nil{}, None{}
  }))
