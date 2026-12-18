import Base
import ../compiler/diff.bend as Diff
import ../compiler/emit.bend as Emit
import ../compiler/migrate.bend as Mig
import ./batch.bend as Batch
import ./client.bend as Client
import ./decode.bend as Decode

# Pure Bend2 native CLI runner for SQLite / Cloudflare D1 migrations.
# Lets any native Bend2 application expose `diff`, `sql`, `bend`, `json`,
# `status`, and `apply` subcommands in 1 line via `D1.run_migration_cli_env`.

def bool_exit(bad: Bool) -> U32:
  match bad:
    case True{}: (2 : U32)
    case False{}: (0 : U32)

def pick_str(cond: Bool, a: String, b: String) -> String:
  match cond:
    case True{}: a
    case False{}: b

def render_plan_fmt(+fmt: String, +plan: Diff.DiffPlan) -> String:
  pick_str(String.eq(fmt, "bend"), Emit.emit_diff_bend("next_migration", plan),
    pick_str(String.eq(fmt, "json"), Batch.encode_diff_plan_json("next_migration", plan) ++ "\n",
      Emit.render_diff_sql_preview(plan)))

def run_plan_cmd(+fmt: String, mp: Maybe<&2, Diff.DiffPlan>) -> IO(U32):
  match mp:
    case None{}:
      do IO<U32>:
        _ : Unit <- IO.print("bend-orm: no DiffPlan provided\n")
        IO.pure(U32, (1 : U32))
    case Some{+plan}:
      do IO<U32>:
        _ : Unit <- IO.print(render_plan_fmt(fmt, plan))
        IO.pure(U32, bool_exit(Diff.has_destructive(plan)))

type StatusAcc is Data:
  StatusAcc{text: String, drifted: Bool}

def format_status_match(eq: Bool, fname: String, stored: String, csum: String) -> StatusAcc:
  match eq:
    case True{}: StatusAcc{"[applied] " ++ fname ++ " (" ++ csum ++ ")\n", False{}}
    case False{}: StatusAcc{"[DRIFT!]  " ++ fname ++ " (db=" ++ stored ++ ", local=" ++ csum ++ ")\n", True{}}

def format_status_one_mode(mode: Mig.LedgerMode, found: Maybe<&2, String>, fname: String, +csum: String) -> StatusAcc:
  match mode:
    case Mig.LedgerWrangler{}:
      match found:
        case None{}: StatusAcc{"[pending] " ++ fname ++ " (wrangler)\n", False{}}
        case Some{_}: StatusAcc{"[applied] " ++ fname ++ " (wrangler)\n", False{}}
    case Mig.LedgerChecksum{}:
      match found:
        case None{}: StatusAcc{"[pending] " ++ fname ++ " (" ++ csum ++ ")\n", False{}}
        case Some{+stored}: format_status_match(String.eq(stored, csum), fname, stored, csum)

def merge_status(a: StatusAcc, b: StatusAcc) -> StatusAcc:
  match a:
    case StatusAcc{ta, da}:
      match b:
        case StatusAcc{tb, db}: StatusAcc{ta ++ tb, Bool.or(da, db)}

def format_status_lines_with(+mcfg: Mig.MigrationConfig, +ledger: List<&2, Client.AppliedEntry>, ms: List<&2, Mig.Migration>) -> StatusAcc:
  match ms:
    case Nil{}: StatusAcc{"", False{}}
    case Con{+m, rest}:
      +fname : String = Mig.config_filename(mcfg, m)
      merge_status(
        format_status_one_mode(Mig.config_mode(mcfg), Client.find_applied_checksum(ledger, fname), fname, Mig.migration_checksum(m)),
        format_status_lines_with(mcfg, ledger, rest)
      )

def print_status_acc(st: StatusAcc) -> IO(U32):
  match st:
    case StatusAcc{report, drifted}:
      do IO<U32>:
        _ : Unit <- IO.print(report)
        IO.pure(U32, bool_exit(drifted))

def print_status_result_with(+mcfg: Mig.MigrationConfig, ms: List<&2, Mig.Migration>, r: Result<&2, &2, String, Decode.BatchResponse>) -> IO(U32):
  match r:
    case Fail{e}:
      do IO<U32>:
        _ : Unit <- IO.print("ERROR: " ++ e ++ "\n")
        IO.pure(U32, (1 : U32))
    case Done{resp}:
      match resp:
        case Decode.BatchErr{e}:
          do IO<U32>:
            _ : Unit <- IO.print("ERROR: " ++ e ++ "\n")
            IO.pure(U32, (1 : U32))
        case Decode.BatchOk{sets}:
          ledger : List<&2, Client.AppliedEntry> = Client.rows_to_applied(Decode.result_rows(Decode.BatchOk{sets}, 1n))
          print_status_acc(format_status_lines_with(mcfg, ledger, ms))

def run_status_with(cfg: Client.D1Config, +mcfg: Mig.MigrationConfig, ms: List<&2, Mig.Migration>) -> IO(U32):
  init_steps : List<&2, Mig.MigrationStep> = [
    Mig.MStepDdl{Mig.ledger_init_ddl_for(mcfg)},
    Mig.MStepQuery{Mig.list_applied_query_for(mcfg)}
  ]
  do IO<U32>:
    r : Result<&2, &2, String, Decode.BatchResponse> <- Client.exec_payload_cfg(cfg, Batch.encode_stmts(Mig.par_compile_steps(init_steps)))
    print_status_result_with(mcfg, ms, r)

def run_status(cfg: Client.D1Config, ms: List<&2, Mig.Migration>) -> IO(U32):
  run_status_with(cfg, Mig.default_migration_config(), ms)

def join_names(xs: List<&2, String>) -> String:
  match xs:
    case Nil{}: "(none)"
    case Con{h, t}: String.join(Con{h, t}, ", ")

def print_apply_result(r: Result<&2, &2, String, Client.MigrateReport>) -> IO(U32):
  match r:
    case Fail{e}:
      do IO<U32>:
        _ : Unit <- IO.print("ERROR: " ++ e ++ "\n")
        IO.pure(U32, (1 : U32))
    case Done{rep}:
      match rep:
        case Client.MigrateReport{applied, skipped}:
          do IO<U32>:
            _ : Unit <- IO.print("APPLIED: " ++ join_names(applied) ++ "\nSKIPPED: " ++ join_names(skipped) ++ "\n")
            IO.pure(U32, (0 : U32))

def run_apply_with(+cfg: Client.D1Config, +mcfg: Mig.MigrationConfig, ms: List<&2, Mig.Migration>, +applied_at: String) -> IO(U32):
  do IO<U32>:
    r : Result<&2, &2, String, Client.MigrateReport> <- Client.apply_pending_migrations_with(cfg, mcfg, ms, applied_at)
    print_apply_result(r)

def run_apply(+cfg: Client.D1Config, ms: List<&2, Mig.Migration>, +applied_at: String) -> IO(U32):
  run_apply_with(cfg, Mig.default_migration_config(), ms, applied_at)

def pick_io_u32(cond: Bool, when_true: IO(U32), when_false: IO(U32)) -> IO(U32):
  match cond:
    case True{}: when_true
    case False{}: when_false

def run_migration_cli_with(+cmd: String, +cfg: Client.D1Config, +mcfg: Mig.MigrationConfig, +ms: List<&2, Mig.Migration>, +plan: Maybe<&2, Diff.DiffPlan>, +applied_at: String) -> IO(U32):
  pick_io_u32(Bool.or(String.eq(cmd, "diff"), String.eq(cmd, "sql")), run_plan_cmd("sql", plan),
  pick_io_u32(String.eq(cmd, "bend"), run_plan_cmd("bend", plan),
  pick_io_u32(String.eq(cmd, "json"), run_plan_cmd("json", plan),
  pick_io_u32(String.eq(cmd, "apply"), run_apply_with(cfg, mcfg, ms, applied_at),
  pick_io_u32(String.eq(cmd, "status"), run_status_with(cfg, mcfg, ms),
    do IO<U32>:
      _ : Unit <- IO.print("Usage: BEND_ORM_CMD=status|apply|diff|sql|bend|json\n")
      IO.pure(U32, (1 : U32)))))))

def run_migration_cli(+cmd: String, +cfg: Client.D1Config, +ms: List<&2, Mig.Migration>, +plan: Maybe<&2, Diff.DiffPlan>, +applied_at: String) -> IO(U32):
  run_migration_cli_with(cmd, cfg, Mig.default_migration_config(), ms, plan, applied_at)

def opt_token_if(empty: Bool, tok: String) -> Maybe<&2, String>:
  match empty:
    case True{}: None{}
    case False{}: Some{tok}

def opt_token(+tok: String) -> Maybe<&2, String>:
  opt_token_if(String.is_empty(tok), tok)

def parse_ledger_mode_flag(is_wrangler: Bool) -> Mig.LedgerMode:
  match is_wrangler:
    case True{}: Mig.LedgerWrangler{}
    case False{}: Mig.LedgerChecksum{}

def parse_ledger_mode(s: String) -> Mig.LedgerMode:
  parse_ledger_mode_flag(String.eq(s, "wrangler"))

def run_migration_cli_env(+ms: List<&2, Mig.Migration>, +plan: Maybe<&2, Diff.DiffPlan>) -> IO(U32):
  do IO<U32>:
    cmd  : String <- Client.env_or("BEND_ORM_CMD", "status")
    url  : String <- Client.env_or("D1_URL", "http://127.0.0.1:8787/batch")
    tok  : String <- Client.env_or("D1_TOKEN", "")
    ts   : String <- Client.env_or("BEND_ORM_APPLIED_AT", "1970-01-01T00:00:00Z")
    tbl  : String <- Client.env_or("BEND_ORM_MIGRATIONS_TABLE", "d1_migrations")
    mode : String <- Client.env_or("BEND_ORM_LEDGER_MODE", "checksum")
    sep  : String <- Client.env_or("BEND_ORM_FILENAME_SEP", "_")
    run_migration_cli_with(cmd, Client.D1Config{url, opt_token(tok)}, Mig.MigrationConfig{tbl, parse_ledger_mode(mode), sep}, ms, plan, ts)
