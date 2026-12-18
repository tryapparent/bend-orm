import Base
import ../../../compiler/ast.bend as Ast
import ../../../compiler/migrate.bend as MigT
import ../../../compiler/schema.bend as S
import ../../../orm.bend as Orm
import ../../../ddl.bend as Ddl
import ../../../schema.bend as Schema
import ../../../d1/batch.bend as Batch
import ../../../d1/decode.bend as Decode
import ../../../d1/client.bend as D1

# Typed table & column definitions (Drizzle / Kysely style).
def tbl_autopilot_runs() -> S.Table:
  Schema.table("autopilot_runs", ["run_id"])

def col_ap_run_id() -> S.TextCol:
  Schema.text_col(tbl_autopilot_runs(), "run_id")

def col_ap_acct() -> S.TextCol:
  Schema.text_col(tbl_autopilot_runs(), "account_id")

def col_ap_repo() -> S.TextCol:
  Schema.text_col(tbl_autopilot_runs(), "repository_id")

def col_ap_status() -> S.TextCol:
  Schema.text_col(tbl_autopilot_runs(), "status")

def col_ap_prio() -> S.U32Col:
  Schema.u32_col(tbl_autopilot_runs(), "priority_score")

def tbl_settlements() -> S.Table:
  Schema.table("autopilot_credit_settlements", ["settlement_id"])

def col_stl_id() -> S.TextCol:
  Schema.text_col(tbl_settlements(), "settlement_id")

def col_stl_run_id() -> S.TextCol:
  Schema.text_col(tbl_settlements(), "run_id")

def col_stl_reserved() -> S.U32Col:
  Schema.u32_col(tbl_settlements(), "reserved_credits")

def col_stl_state() -> S.TextCol:
  Schema.text_col(tbl_settlements(), "settlement_state")

# Builds all SQLite/D1 query patterns without raw SQL strings, executes them
# against a live HTTP D1-compatible SQLite gateway, and verifies decoded rows.

def q_insert_workflow_completion(delivery_id: String, inst_id: String, repo_id: String, run_id: String, attempt: Nat) -> Ast.Query:
  Orm.on_conflict_do_nothing(
    Orm.insert("github_workflow_completions", [
      Orm.field_text("delivery_id", delivery_id),
      Orm.field_text("installation_id", inst_id),
      Orm.field_text("repository_id", repo_id),
      Orm.field_text("run_id", run_id),
      Orm.field_nat("attempt", attempt)
    ]),
    Nil{}
  )

def q_upsert_history_sync(acct: String, inst: String, repo: String, attempted: Nat,
    listed: Maybe<&2, Nat>, scan_through: Maybe<&2, Nat>, scan_before: Maybe<&2, Nat>) -> Ast.Query:
  Orm.on_conflict_do_update(
    Orm.insert("github_actions_history_sync", [
      Orm.field_text("account_id", acct),
      Orm.field_text("installation_id", inst),
      Orm.field_text("repository_id", repo),
      Orm.field_nat("attempted_ms", attempted),
      Orm.field_maybe_nat("listed_through_ms", listed),
      Orm.field_maybe_nat("scan_through_ms", scan_through),
      Orm.field_maybe_nat("scan_before_ms", scan_before)
    ]),
    ["account_id", "installation_id", "repository_id"],
    Orm.set_excluded_all(["attempted_ms", "listed_through_ms", "scan_through_ms", "scan_before_ms"])
  )

def q_upsert_history_run(acct: String, inst: String, repo: String, run_id: String,
    created: Nat, summary: String, details: Maybe<&2, String>, checked: Nat) -> Ast.Query:
  Orm.on_conflict_do_update(
    Orm.insert("github_actions_history_runs", [
      Orm.field_text("account_id", acct),
      Orm.field_text("installation_id", inst),
      Orm.field_text("repository_id", repo),
      Orm.field_text("run_id", run_id),
      Orm.field_nat("created_ms", created),
      Orm.field_text("summary", summary),
      Orm.field_maybe_text("details", details),
      Orm.field_nat("details_checked_ms", checked)
    ]),
    ["account_id", "installation_id", "repository_id", "run_id"],
    [
      Orm.set_excluded("summary"),
      Orm.set("details", Orm.coalesce(Orm.excluded("details"), Orm.qual("github_actions_history_runs", "details"))),
      Orm.set_excluded("details_checked_ms")
    ]
  )

def q_enqueue_merge(inst: String, repo: String, pr_id: String, pr_num: String, queued: Nat, next: Nat) -> Ast.Query:
  Orm.on_conflict_do_nothing(
    Orm.insert("merge_observation_queue", [
      Orm.field_text("installation_id", inst),
      Orm.field_text("repository_id", repo),
      Orm.field_text("pull_request_id", pr_id),
      Orm.field_text("pull_request_number", pr_num),
      Orm.field_nat("queued_ms", queued),
      Orm.field_nat("next_ms", next)
    ]),
    ["installation_id", "repository_id", "pull_request_id"]
  )

def q_claim_merge(now_ms: Nat, next_ms: Nat) -> Ast.Query:
  sub = Orm.subquery(
    "merge_observation_queue",
    Orm.sel_cols(["installation_id", "repository_id", "pull_request_id"]),
    Orm.and_exprs([Orm.col_is_null("finished_ms"), Orm.col_le_nat("next_ms", now_ms)]),
    Orm.asc_all(["next_ms", "installation_id", "repository_id", "pull_request_id"]),
    Some{Orm.lit_nat(1n)}
  )
  Orm.returning(
    Orm.with_pred(
      Orm.update("merge_observation_queue", [Orm.set_nat("next_ms", next_ms)]),
      Orm.pred_tuple_eq(["installation_id", "repository_id", "pull_request_id"], sub)
    ),
    ["pull_request_id", "installation_id", "repository_id", "pull_request_number", "queued_ms", "next_ms"]
  )

def q_finish_merge(inst: String, repo: String, pr_id: String, expected_next: Nat, finished: Nat) -> Ast.Query:
  Orm.with_where_all(
    Orm.update("merge_observation_queue", [Orm.set_nat("finished_ms", finished)]),
    [
      Orm.col_eq_text("installation_id", inst),
      Orm.col_eq_text("repository_id", repo),
      Orm.col_eq_text("pull_request_id", pr_id),
      Orm.col_eq_nat("next_ms", expected_next),
      Orm.col_is_null("finished_ms")
    ]
  )

def q_ingest_span(span_id: String, repo_id: String, workflow: String, attempt: Nat, ingested: Nat) -> Ast.Query:
  Orm.on_conflict_do_nothing(
    Orm.insert("agent_spans", [
      Orm.field_text("span_id", span_id),
      Orm.field_text("repository_id", repo_id),
      Orm.field_text("workflow_or_tool", workflow),
      Orm.field_nat("attempt", attempt),
      Orm.field_nat("ingested_ms", ingested)
    ]),
    ["span_id"]
  )

def q_list_spans(repo_id: String, limit: Nat) -> Ast.Query:
  Orm.with_limit_nat(
    Orm.with_order(
      Orm.with_where(
        Orm.select("agent_spans", ["span_id", "repository_id", "workflow_or_tool", "attempt", "ingested_ms"]),
        Orm.col_eq_text("repository_id", repo_id)
      ),
      [Orm.desc("ingested_ms")]
    ),
    limit
  )

def q_reserve_boat_pilot(key: String, wallet: String, size: String, ttl: Nat, +microusd: Nat, pilot_limit: Nat) -> Ast.Query:
  sum_sub = Orm.subquery(
    "boat_spend_reservations",
    [Orm.sel_expr(Orm.coalesce(Orm.sum(Orm.col("microusd")), Orm.lit_nat(0n)))],
    None{},
    Nil{},
    None{}
  )
  sel_q = Orm.select_values_query(
    [
      Orm.sel_expr(Orm.param_text(key)),
      Orm.sel_expr(Orm.param_text(wallet)),
      Orm.sel_expr(Orm.param_text(size)),
      Orm.sel_expr(Orm.param_nat(ttl)),
      Orm.sel_expr(Orm.param_nat(microusd))
    ],
    Some{Orm.pred_sub_le(sum_sub, Orm.sub(Orm.param_nat(pilot_limit), Orm.param_nat(microusd)))}
  )
  Orm.on_conflict_do_nothing(
    Orm.insert_from("boat_spend_reservations",
      ["creation_key", "wallet_id", "machine_size", "ttl_seconds", "microusd"], sel_q),
    ["creation_key"]
  )

def q_read_reservation(key: String) -> Ast.Query:
  Orm.with_where(
    Orm.select_items("boat_spend_reservations", [
      Orm.sel_as("wallet_id", "walletId"),
      Orm.sel_as("machine_size", "machineSize"),
      Orm.sel_as("ttl_seconds", "ttlSeconds"),
      Orm.sel("microusd")
    ]),
    Orm.col_eq_text("creation_key", key)
  )

def q_insert_sandbox_journal(acct: String, inst: String, repo: String, job_id: String,
    attempt: String, phase: String, slot: String, state_json: String) -> Ast.Query:
  sel_q = Orm.select_query(
    "daily_jobs",
    [
      Orm.sel("account_id"),
      Orm.sel("installation_id"),
      Orm.sel("repository_id"),
      Orm.sel("job_id"),
      Orm.sel_expr(Orm.param_text(attempt)),
      Orm.sel_expr(Orm.param_text(phase)),
      Orm.sel_expr(Orm.param_text(slot)),
      Orm.sel_expr(Orm.lit_nat(0n)),
      Orm.sel_expr(Orm.param_text(state_json))
    ],
    Orm.pred_all([
      Orm.col_eq_text("account_id", acct),
      Orm.col_eq_text("installation_id", inst),
      Orm.col_eq_text("repository_id", repo),
      Orm.col_eq_text("job_id", job_id),
      Orm.col_is_null("finished_ms")
    ]),
    Nil{},
    None{}
  )
  Orm.returning(
    Orm.on_conflict_do_nothing(
      Orm.insert_from("sandbox_journal",
        ["account_id", "installation_id", "repository_id", "job_id", "attempt_id", "phase", "slot", "revision", "state_json"],
        sel_q),
      ["account_id", "installation_id", "repository_id", "job_id", "attempt_id", "phase", "slot"]
    ),
    ["revision"]
  )

def q_update_sandbox_journal(acct: String, inst: String, repo: String, job_id: String,
    attempt: String, phase: String, slot: String, +state_json: String, expected_rev: Nat) -> Ast.Query:
  Orm.returning(
    Orm.with_where_all(
      Orm.update("sandbox_journal", [
        Orm.set("revision", Orm.add(Orm.col("revision"), Orm.lit_nat(1n))),
        Orm.set_text("state_json", state_json)
      ]),
      [
        Orm.col_eq_text("account_id", acct),
        Orm.col_eq_text("installation_id", inst),
        Orm.col_eq_text("repository_id", repo),
        Orm.col_eq_text("job_id", job_id),
        Orm.col_eq_text("attempt_id", attempt),
        Orm.col_eq_text("phase", phase),
        Orm.col_eq_text("slot", slot),
        Orm.col_eq_nat("revision", expected_rev),
        Orm.ne(Orm.json_extract(Orm.col("state_json"), "$.stage"), Orm.lit_text("finished")),
        Orm.eq(Orm.json_extract(Orm.col("state_json"), "$.spec"), Orm.json_extract(Orm.param_text(state_json), "$.spec")),
        Orm.eq(Orm.json_extract(Orm.col("state_json"), "$.creation"), Orm.json_extract(Orm.param_text(state_json), "$.creation"))
      ]
    ),
    ["revision"]
  )

def q_upsert_cleanup_recovery(key: String, sandbox_id: String, op_id: String, disp: String, updated: Nat) -> Ast.Query:
  Orm.returning(
    Orm.on_conflict_do_update(
      Orm.insert("boat_cleanup_recovery", [
        Orm.field_text("creation_key", key),
        Orm.field("sandbox_id", Orm.nullif(Orm.param_text(sandbox_id), Orm.lit_text(""))),
        Orm.field("operation_id", Orm.nullif(Orm.param_text(op_id), Orm.lit_text(""))),
        Orm.field_text("disposition", disp),
        Orm.field_nat("updated_ms", updated)
      ]),
      ["creation_key"],
      [
        Orm.set("sandbox_id", Orm.coalesce(Orm.excluded("sandbox_id"), Orm.qual("boat_cleanup_recovery", "sandbox_id"))),
        Orm.set("operation_id", Orm.coalesce(Orm.excluded("operation_id"), Orm.qual("boat_cleanup_recovery", "operation_id"))),
        Orm.set_excluded("disposition"),
        Orm.set("updated_ms", Orm.max2(Orm.qual("boat_cleanup_recovery", "updated_ms"), Orm.excluded("updated_ms")))
      ]
    ),
    ["creation_key"]
  )

def q_insert_autopilot_run(run_id: String, acct: String, repo: String, prio: U32, +created: U32) -> Ast.Query:
  Orm.on_conflict_do_nothing(
    Orm.insert("autopilot_runs", [
      Orm.field_text("run_id", run_id),
      Orm.field_text("account_id", acct),
      Orm.field_text("repository_id", repo),
      Orm.field_lit_text("trigger_kind", "manual_signup"),
      Orm.field_lit_text("status", "queued"),
      Orm.field_u32("priority_score", prio),
      Orm.field_lit_text("draft_pr_url", ""),
      Orm.field_lit_nat("speedup_bps", 0n),
      Orm.field_u32("created_ms", created),
      Orm.field_u32("updated_ms", created)
    ]),
    ["run_id"]
  )

def q_insert_settlement(stl_id: String, run_id: String, acct: String, reserved: U32, settled_ms: U32) -> Ast.Query:
  Schema.insert_ignore_pk(tbl_settlements(), [
    Schema.t_field(col_stl_id(), stl_id),
    Schema.t_field(col_stl_run_id(), run_id),
    Orm.field_text("account_id", acct),
    Schema.u_field(col_stl_reserved(), reserved),
    Orm.field_lit_nat("deducted_credits", 0n),
    Orm.field_lit_nat("refunded_credits", 0n),
    Schema.t_field(col_stl_state(), "reserved"),
    Orm.field_lit_text("reason", "manual_signup_reserve"),
    Orm.field_u32("settled_ms", settled_ms)
  ])

def q_join_runs_with_settlements(run_ids: List<&2, String>) -> Ast.Query:
  Orm.with_where(
    Schema.inner_join_table(
      Schema.select_from(tbl_autopilot_runs(), [
        Schema.t_sel_qual(col_ap_run_id()),
        Schema.u_sel_qual(col_ap_prio()),
        Schema.u_sel_qual(col_stl_reserved()),
        Schema.t_sel_qual(col_stl_state())
      ]),
      tbl_settlements(),
      Schema.t_eq_col(col_ap_run_id(), col_stl_run_id())
    ),
    Orm.in_texts(Schema.t_qual(col_ap_run_id()), run_ids)
  )

def q_count_spans_page(repo_id: String) -> Ast.Query:
  Orm.with_where(
    Orm.select_items("agent_spans", [Orm.sel_expr_as(Orm.count_all(), "total")]),
    Orm.col_eq_text("repository_id", repo_id)
  )

def q_empty_in_spans() -> Ast.Query:
  Orm.with_where(
    Orm.select("agent_spans", ["span_id"]),
    Orm.in_texts(Orm.col("span_id"), Nil{})
  )

def q_paged_spans(repo_id: String, lim: Nat, off: Nat) -> Ast.Query:
  Orm.with_offset_nat(
    Orm.with_limit_nat(
      Orm.with_order(
        Orm.with_where(
          Orm.select("agent_spans", ["span_id"]),
          Orm.col_eq_text("repository_id", repo_id)
        ),
        [Orm.asc("ingested_ms")]
      ),
      lim
    ),
    off
  )

def q_delete_span(span_id: String) -> Ast.Query:
  Orm.returning(
    Orm.with_where(Orm.delete("agent_spans"), Orm.col_eq_text("span_id", span_id)),
    ["span_id"]
  )

def first_row_text(rows: List<&2, Decode.Row>, key: String) -> String:
  match rows:
    case Nil{}: "<empty>"
    case Con{r, _}: Decode.row_text_or(r, key, "<missing>")

def first_row_nat(rows: List<&2, Decode.Row>, key: String) -> String:
  match rows:
    case Nil{}: "<empty>"
    case Con{r, _}: Nat.show(Decode.row_nat_or(r, key, 999999n))

def first_row_text_col(rows: List<&2, Decode.Row>, c: S.TextCol) -> String:
  match rows:
    case Nil{}: "<empty>"
    case Con{r, _}: Decode.get_text_or(r, c, "<missing>")

def first_row_u32_col(rows: List<&2, Decode.Row>, c: S.U32Col) -> String:
  match rows:
    case Nil{}: "<empty>"
    case Con{r, _}: U32.show(Decode.get_u32_or(r, c, 999999))

def report_batch(label: String, res: Result<&2, &2, String, Decode.BatchResponse>) -> IO(Unit):
  match res:
    case Fail{err}:
      IO.print("ERR " ++ label ++ " " ++ err ++ "\n")
    case Done{resp}:
      match resp:
        case Decode.BatchErr{err}:
          IO.print("D1_ERR " ++ label ++ " " ++ err ++ "\n")
        case Decode.BatchOk{sets}:
          IO.print("OK " ++ label ++ " sets=" ++ Nat.show(List.length(&2, Decode.ResultSet, sets)) ++ "\n")

def check_read_result(res: Result<&2, &2, String, Decode.BatchResponse>) -> IO(Unit):
  match res:
    case Fail{err}:
      IO.print("ERR read " ++ err ++ "\n")
    case Done{resp}:
      match resp:
        case Decode.BatchErr{err}:
          IO.print("D1_ERR read " ++ err ++ "\n")
        case Decode.BatchOk{sets}:
          +r_ok : Decode.BatchResponse = Decode.BatchOk{sets}
          +spans : List<&2, Decode.Row> = Decode.result_rows(r_ok, 0n)
          span_ids : List<&2, String> = Decode.par_map_rows(~String, ~r => Decode.row_text_or(r, "span_id", ""), spans)
          +resv : List<&2, Decode.Row> = Decode.result_rows(r_ok, 1n)
          claimed : List<&2, Decode.Row> = Decode.result_rows(r_ok, 2n)
          j_ins : List<&2, Decode.Row> = Decode.result_rows(r_ok, 3n)
          j_upd : List<&2, Decode.Row> = Decode.result_rows(r_ok, 4n)
          j_stale : List<&2, Decode.Row> = Decode.result_rows(r_ok, 5n)
          rec_key : List<&2, Decode.Row> = Decode.result_rows(r_ok, 6n)
          del_id : List<&2, Decode.Row> = Decode.result_rows(r_ok, 7n)
          +joined : List<&2, Decode.Row> = Decode.result_rows(r_ok, 9n)
          cnt : List<&2, Decode.Row> = Decode.result_rows(r_ok, 10n)
          empty_in : List<&2, Decode.Row> = Decode.result_rows(r_ok, 11n)
          paged : List<&2, Decode.Row> = Decode.result_rows(r_ok, 12n)
          IO.print("DECODED"
            ++ " span_id=" ++ first_row_text(spans, "span_id")
            ++ " span_wf=" ++ first_row_text(spans, "workflow_or_tool")
            ++ " par_spans=" ++ Nat.show(List.length(&2, String, span_ids))
            ++ " walletId=" ++ first_row_text(resv, "walletId")
            ++ " microusd=" ++ first_row_nat(resv, "microusd")
            ++ " claimed_pr=" ++ first_row_text(claimed, "pull_request_id")
            ++ " rev0=" ++ first_row_nat(j_ins, "revision")
            ++ " rev1=" ++ first_row_nat(j_upd, "revision")
            ++ " stale_len=" ++ Nat.show(List.length(&2, Decode.Row, j_stale))
            ++ " rec_key=" ++ first_row_text(rec_key, "creation_key")
            ++ " del_id=" ++ first_row_text(del_id, "span_id")
            ++ " join_run=" ++ first_row_text_col(joined, col_ap_run_id())
            ++ " join_res=" ++ first_row_u32_col(joined, col_stl_reserved())
            ++ " span_cnt=" ++ first_row_nat(cnt, "total")
            ++ " empty_in=" ++ Nat.show(List.length(&2, Decode.Row, empty_in))
            ++ " paged_id=" ++ first_row_text(paged, "span_id")
            ++ "\n")

def m_wrangler_0001() -> MigT.Migration:
  Ddl.migration("0001", "credit-ledger", [
    Ddl.step_ddl(Ddl.create_table_strict_if_not_exists(
      "credit_ledger",
      [Ddl.text_col("entry_id", [Ddl.primary_key(), Ddl.not_null()]), Ddl.int_col("delta", [Ddl.not_null()])],
      Nil{}
    ))
  ])

def m_wrangler_0002() -> MigT.Migration:
  Ddl.migration("0002", "credit-triggers", [
    Ddl.step_ddl(Ddl.create_trigger_if_not_exists(
      "trg_credit_ledger_no_update",
      Ddl.trig_before(),
      Ddl.trig_update(),
      "credit_ledger",
      None{},
      [Ddl.trig_raise_abort("credit_ledger is append-only")]
    ))
  ])

def m_autopilot_0001() -> MigT.Migration:
  Ddl.migration("0001", "autopilot_init", [
    Ddl.step_ddl(Ddl.create_table_strict_if_not_exists(
      "autopilot_stream_events",
      [Ddl.text_col("event_id", [Ddl.primary_key(), Ddl.not_null()])],
      Nil{}
    ))
  ])

def fmt_mig_res(r: Result<&2, &2, String, D1.MigrateReport>) -> String:
  match r:
    case Fail{e}: "ERR:" ++ e
    case Done{rep}:
      match rep:
        case D1.MigrateReport{applied, skipped}:
          "applied:" ++ String.join(applied, ",") ++ "|skipped:" ++ String.join(skipped, ",")

def main() -> IO(Unit):
  state0 : String = "{\"stage\":\"running\",\"spec\":\"s1\",\"creation\":\"c1\"}"
  state1 : String = "{\"stage\":\"running\",\"spec\":\"s1\",\"creation\":\"c1\",\"step\":2}"
  state_bad : String = "{\"stage\":\"running\",\"spec\":\"DIFFERENT\",\"creation\":\"c1\"}"
  evil : String = "'; DROP TABLE agent_spans; --"
  do IO<Unit>:
    url : String <- D1.env_or("D1_TEST_URL", "http://127.0.0.1:18787/batch")
    +cfg : D1.D1Config = D1.config(url)
    r1 : Result<&2, &2, String, Decode.BatchResponse> <- D1.exec_batch_cfg(cfg, [
      q_insert_workflow_completion("del-1", "inst-1", "repo-1", "run-1", 1n),
      q_insert_workflow_completion("del-1", "inst-1", "repo-1", "run-1", 1n),
      q_upsert_history_sync("acct-1", "inst-1", "repo-1", 100n, Some{90n}, None{}, None{}),
      q_upsert_history_sync("acct-1", "inst-1", "repo-1", 200n, Some{180n}, Some{150n}, None{}),
      q_upsert_history_run("acct-1", "inst-1", "repo-1", "run-1", 10n, "{\"s\":1}", Some{"{\"d\":1}"}, 20n),
      q_upsert_history_run("acct-1", "inst-1", "repo-1", "run-1", 10n, "{\"s\":2}", None{}, 30n),
      q_enqueue_merge("inst-1", "repo-1", "pr-2", "2", 10n, 500n),
      q_enqueue_merge("inst-1", "repo-1", "pr-1", "1", 10n, 100n),
      q_ingest_span("sp-1", "repo-1", evil, 1n, 1000n),
      q_ingest_span("sp-2", "repo-1", "ci.yml", 2n, 2000n),
      q_reserve_boat_pilot("ck-1", "w-1", "m4", 600n, 400n, 500n),
      q_reserve_boat_pilot("ck-2", "w-1", "m4", 600n, 200n, 500n),
      q_upsert_cleanup_recovery("ck-1", "sb-1", "", "pending", 100n),
      q_upsert_cleanup_recovery("ck-1", "", "op-9", "done", 90n),
      q_insert_autopilot_run("ap-1", "acct-1", "repo-1", 95, 12345),
      q_insert_settlement("stl-ap-1", "ap-1", "acct-1", 42, 12345),
      q_ingest_span("sp-3", "repo-1", "lint.yml", 1n, 3000n)
    ])
    _ : Unit <- report_batch("seed", r1)
    r2 : Result<&2, &2, String, Decode.BatchResponse> <- D1.exec_batch_cfg(cfg, [
      q_list_spans("repo-1", 5n),
      q_read_reservation("ck-1"),
      q_claim_merge(200n, 900n),
      q_insert_sandbox_journal("acct-1", "inst-1", "repo-1", "job-1", "att-1", "base", "0", state0),
      q_update_sandbox_journal("acct-1", "inst-1", "repo-1", "job-1", "att-1", "base", "0", state1, 0n),
      q_update_sandbox_journal("acct-1", "inst-1", "repo-1", "job-1", "att-1", "base", "0", state_bad, 1n),
      q_upsert_cleanup_recovery("ck-1", "", "", "verified", 250n),
      q_delete_span("sp-2"),
      q_finish_merge("inst-1", "repo-1", "pr-1", 900n, 950n),
      q_join_runs_with_settlements(["ap-1", "ap-missing"]),
      q_count_spans_page("repo-1"),
      q_empty_in_spans(),
      q_paged_spans("repo-1", 1n, 1n)
    ])
    _ : Unit <- check_read_result(r2)
    +wr_ms : List<&2, MigT.Migration> = [m_wrangler_0001(), m_wrangler_0002()]
    +ap_ms : List<&2, MigT.Migration> = [m_autopilot_0001()]
    w1 : Result<&2, &2, String, D1.MigrateReport> <- D1.apply_pending_migrations_wrangler(cfg, "d1_migrations", "-", wr_ms, "2026-12-18T00:00:00Z")
    w2 : Result<&2, &2, String, D1.MigrateReport> <- D1.apply_pending_migrations_wrangler(cfg, "d1_migrations", "-", wr_ms, "2026-12-18T00:00:00Z")
    c1 : Result<&2, &2, String, D1.MigrateReport> <- D1.apply_pending_migrations_in_table(cfg, "d1_migrations_autopilot", ap_ms, "2026-12-18T00:00:00Z")
    c2 : Result<&2, &2, String, D1.MigrateReport> <- D1.apply_pending_migrations_in_table(cfg, "d1_migrations_autopilot", ap_ms, "2026-12-18T00:00:00Z")
    IO.print("MIGRATE wrangler1=" ++ fmt_mig_res(w1) ++ " wrangler2=" ++ fmt_mig_res(w2) ++ " custom1=" ++ fmt_mig_res(c1) ++ " custom2=" ++ fmt_mig_res(c2) ++ "\n")
