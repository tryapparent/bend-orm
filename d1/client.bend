import Base
import bend-kit-http@0.45.1.6/http.bend as Http
import bend-kit-http@0.45.1.6/pure.bend as Pure
import ../compiler/ast.bend as Ast
import ../compiler/migrate.bend as Mig
import ./batch.bend as Batch
import ./decode.bend as Decode

def pick_nonempty(empty: Bool, v: String, fallback: String) -> String:
  match empty:
    case True{}: fallback
    case False{}: v

def env_or_pick(r: Result<&1, &1, U32 & String, String>, fallback: String) -> String:
  match r:
    case Fail{(_, _)}: fallback
    case Done{+v}:
      pick_nonempty(String.is_empty(v), v, fallback)

def env_or(name: String, fallback: String) -> IO(String):
  do IO<String>:
    got : Result<&1, &1, U32 & String, String> <- IO.get_env(name)
    IO.pure(String, env_or_pick(got, fallback))

def post_batch(url: String, payload_json: String) -> IO(Result<&1, &1, Pure.Err, Pure.Res>):
  headers = Pure.set(Pure.empty(), "content-type", "application/json")
  Http.fetch("POST", url, headers, Pure.from_string(payload_json))

def err_text(err: Pure.Err) -> String:
  match err:
    case Pure.ErrUrl{}: "http_error:url"
    case Pure.ErrDns{}: "http_error:dns"
    case Pure.ErrConnect{code, why}: "http_error:connect:" ++ U32.show(code) ++ ":" ++ why
    case Pure.ErrTls{code, why}: "http_error:tls:" ++ U32.show(code) ++ ":" ++ why
    case Pure.ErrRead{code, why}: "http_error:read:" ++ U32.show(code) ++ ":" ++ why
    case Pure.ErrWrite{code, why}: "http_error:write:" ++ U32.show(code) ++ ":" ++ why
    case Pure.ErrTimeout{}: "http_error:timeout"
    case Pure.ErrRedirect{}: "http_error:redirect"
    case Pure.ErrBad{}: "http_error:bad"

def decode_http_status(ok: Bool, status: U32, text: String) -> Result<&2, &2, String, Decode.BatchResponse>:
  match ok:
    case True{}: Done{Decode.parse_batch_response(text)}
    case False{}: Fail{"http_status_" ++ U32.show(status) ++ ":" ++ text}

def decode_http_res(r: Result<&1, &1, Pure.Err, Pure.Res>) -> Result<&2, &2, String, Decode.BatchResponse>:
  match r:
    case Fail{err}: Fail{err_text(err)}
    case Done{res}:
      match res:
        case Pure.Res{+status, _, body}:
          decode_http_status(((status >= 200 : U32) && (status < 300 : U32) : Bool), status, Pure.to_string(body))

def exec_batch_at(url: String, qs: List<&2, Ast.Query>) -> IO(Result<&2, &2, String, Decode.BatchResponse>):
  do IO<Result<&2, &2, String, Decode.BatchResponse>>:
    res : Result<&1, &1, Pure.Err, Pure.Res> <- post_batch(url, Batch.encode_batch(qs))
    IO.pure(Result<&2, &2, String, Decode.BatchResponse>, decode_http_res(res))

def exec_one_at(url: String, q: Ast.Query) -> IO(Result<&2, &2, String, Decode.BatchResponse>):
  exec_batch_at(url, [q])

def exec_batch_env(env_var: String, fallback_url: String, qs: List<&2, Ast.Query>) -> IO(Result<&2, &2, String, Decode.BatchResponse>):
  do IO<Result<&2, &2, String, Decode.BatchResponse>>:
    url : String <- env_or(env_var, fallback_url)
    exec_batch_at(url, qs)

def exec_one_env(env_var: String, fallback_url: String, q: Ast.Query) -> IO(Result<&2, &2, String, Decode.BatchResponse>):
  exec_batch_env(env_var, fallback_url, [q])

def exec_migration_at(url: String, m: Mig.Migration) -> IO(Result<&2, &2, String, Decode.BatchResponse>):
  do IO<Result<&2, &2, String, Decode.BatchResponse>>:
    res : Result<&1, &1, Pure.Err, Pure.Res> <- post_batch(url, Batch.encode_migration_batch(m))
    IO.pure(Result<&2, &2, String, Decode.BatchResponse>, decode_http_res(res))

def exec_migrations_at(url: String, ms: List<&2, Mig.Migration>) -> IO(Result<&2, &2, String, Decode.BatchResponse>):
  do IO<Result<&2, &2, String, Decode.BatchResponse>>:
    res : Result<&1, &1, Pure.Err, Pure.Res> <- post_batch(url, Batch.encode_migrations_batch(ms))
    IO.pure(Result<&2, &2, String, Decode.BatchResponse>, decode_http_res(res))

def exec_migration_env(env_var: String, fallback_url: String, m: Mig.Migration) -> IO(Result<&2, &2, String, Decode.BatchResponse>):
  do IO<Result<&2, &2, String, Decode.BatchResponse>>:
    url : String <- env_or(env_var, fallback_url)
    exec_migration_at(url, m)

def exec_migrations_env(env_var: String, fallback_url: String, ms: List<&2, Mig.Migration>) -> IO(Result<&2, &2, String, Decode.BatchResponse>):
  do IO<Result<&2, &2, String, Decode.BatchResponse>>:
    url : String <- env_or(env_var, fallback_url)
    exec_migrations_at(url, ms)

# Authenticated D1 client, error classification, batch chunking & migration runner
# --------------------------------------------------------------------------------

type D1Config is Data:
  D1Config{url: String, bearer_token: Maybe<&2, String>}

type SqlErrKind is Data:
  ErrUnique{}
  ErrForeignKey{}
  ErrCheck{}
  ErrNotNull{}
  ErrBusy{}
  ErrOther{}

type AppliedEntry is Data:
  AppliedEntry{name: String, checksum: String}

type MigrateReport is Data:
  MigrateReport{applied: List<&2, String>, skipped: List<&2, String>}

def config(url: String) -> D1Config: D1Config{url, None{}}
def config_bearer(url: String, token: String) -> D1Config: D1Config{url, Some{token}}

def post_batch_with_tok(tok: Maybe<&2, String>, url: String, payload_json: String) -> IO(Result<&1, &1, Pure.Err, Pure.Res>):
  match tok:
    case None{}:
      headers = Pure.set(Pure.empty(), "content-type", "application/json")
      Http.fetch("POST", url, headers, Pure.from_string(payload_json))
    case Some{t}:
      headers = Pure.set(Pure.set(Pure.empty(), "content-type", "application/json"), "authorization", "Bearer " ++ t)
      Http.fetch("POST", url, headers, Pure.from_string(payload_json))

def post_batch_cfg(cfg: D1Config, payload_json: String) -> IO(Result<&1, &1, Pure.Err, Pure.Res>):
  match cfg:
    case D1Config{url, tok}:
      post_batch_with_tok(tok, url, payload_json)

def exec_payload_cfg(cfg: D1Config, payload_json: String) -> IO(Result<&2, &2, String, Decode.BatchResponse>):
  do IO<Result<&2, &2, String, Decode.BatchResponse>>:
    res : Result<&1, &1, Pure.Err, Pure.Res> <- post_batch_cfg(cfg, payload_json)
    IO.pure(Result<&2, &2, String, Decode.BatchResponse>, decode_http_res(res))

def exec_batch_cfg(cfg: D1Config, qs: List<&2, Ast.Query>) -> IO(Result<&2, &2, String, Decode.BatchResponse>):
  exec_payload_cfg(cfg, Batch.encode_batch(qs))

def exec_one_cfg(cfg: D1Config, q: Ast.Query) -> IO(Result<&2, &2, String, Decode.BatchResponse>):
  exec_batch_cfg(cfg, [q])

# Pure Bend2 substring check & SQLite error classification
def str_pick_bool(cond: Bool, when_true: Bool, when_false: Bool) -> Bool:
  match cond:
    case True{}: when_true
    case False{}: when_false

def str_contains(+hay: String, +needle: String) -> Bool:
  match hay:
    case SNil{}: String.is_empty(needle)
    case SCon{ch, rest}:
      str_pick_bool(String.starts_with(SCon{ch, rest}, needle), True{}, str_contains(rest, needle))

def pick_err(cond: Bool, k: SqlErrKind, fallback: SqlErrKind) -> SqlErrKind:
  match cond:
    case True{}: k
    case False{}: fallback

def classify_sql_error(+msg: String) -> SqlErrKind:
  pick_err(str_contains(msg, "UNIQUE constraint"), ErrUnique{},
  pick_err(str_contains(msg, "FOREIGN KEY constraint"), ErrForeignKey{},
  pick_err(str_contains(msg, "CHECK constraint"), ErrCheck{},
  pick_err(str_contains(msg, "NOT NULL constraint"), ErrNotNull{},
  pick_err(Bool.or(str_contains(msg, "SQLITE_BUSY"), str_contains(msg, "database is locked")), ErrBusy{},
    ErrOther{})))))

# Automatic batch chunking for D1 statement limits
type QueryChunk is Data:
  QueryChunk{head: List<&2, Ast.Query>, tail: List<&2, Ast.Query>}

def take_queries(n: Nat, xs: List<&2, Ast.Query>, acc: List<&2, Ast.Query>) -> QueryChunk:
  match n:
    case 0n: QueryChunk{List.reverse(&2, Ast.Query, acc), xs}
    case 1n+p:
      match xs:
        case Nil{}: QueryChunk{List.reverse(&2, Ast.Query, acc), Nil{}}
        case Con{q, rest}: take_queries(p, rest, Con{q, acc})

def chunk_next(tail: List<&2, Ast.Query>, acc: List<&2, Decode.ResultSet>, r: Result<&2, &2, String, Decode.BatchResponse>, cont: List<&2, Ast.Query> -> List<&2, Decode.ResultSet> -> IO(Result<&2, &2, String, List<&2, Decode.ResultSet>>)) -> IO(Result<&2, &2, String, List<&2, Decode.ResultSet>>):
  match r:
    case Fail{e}: IO.pure(Result<&2, &2, String, List<&2, Decode.ResultSet>>, Fail{e})
    case Done{resp}:
      match resp:
        case Decode.BatchErr{e}: IO.pure(Result<&2, &2, String, List<&2, Decode.ResultSet>>, Fail{e})
        case Decode.BatchOk{sets}: cont(tail, List.append(&2, Decode.ResultSet, acc, sets))

def exec_chunk_step(+cfg: D1Config, ch: QueryChunk, acc: List<&2, Decode.ResultSet>, cont: List<&2, Ast.Query> -> List<&2, Decode.ResultSet> -> IO(Result<&2, &2, String, List<&2, Decode.ResultSet>>)) -> IO(Result<&2, &2, String, List<&2, Decode.ResultSet>>):
  match ch:
    case QueryChunk{head, tail}:
      do IO<Result<&2, &2, String, List<&2, Decode.ResultSet>>>:
        r : Result<&2, &2, String, Decode.BatchResponse> <- exec_batch_cfg(cfg, head)
        chunk_next(tail, acc, r, cont)

def exec_batch_chunked_go(fuel: Nat, +cfg: D1Config, +max_stmts: Nat, qs: List<&2, Ast.Query>, acc: List<&2, Decode.ResultSet>) -> IO(Result<&2, &2, String, List<&2, Decode.ResultSet>>):
  match fuel:
    case 0n: IO.pure(Result<&2, &2, String, List<&2, Decode.ResultSet>>, Done{acc})
    case 1n+p:
      match qs:
        case Nil{}: IO.pure(Result<&2, &2, String, List<&2, Decode.ResultSet>>, Done{acc})
        case Con{q, rest}:
          exec_chunk_step(cfg, take_queries(max_stmts, Con{q, rest}, Nil{}), acc, rem => next_acc => exec_batch_chunked_go(p, cfg, max_stmts, rem, next_acc))

def exec_batch_chunked(+cfg: D1Config, +max_stmts: Nat, +qs: List<&2, Ast.Query>) -> IO(Result<&2, &2, String, List<&2, Decode.ResultSet>>):
  exec_batch_chunked_go(List.length(&2, Ast.Query, qs), cfg, max_stmts, qs, Nil{})

# Checksum-verified ordered migration runner
def row_to_applied(+r: Decode.Row) -> AppliedEntry:
  AppliedEntry{Decode.row_text_or(r, "name", ""), Decode.row_text_or(r, "checksum", "")}

def rows_to_applied(rows: List<&2, Decode.Row>) -> List<&2, AppliedEntry>:
  Decode.par_map_rows(~AppliedEntry, ~r => row_to_applied(r), rows)

def pick_checksum(eq: Bool, csum: String, fallback: Maybe<&2, String>) -> Maybe<&2, String>:
  match eq:
    case True{}: Some{csum}
    case False{}: fallback

def find_applied_checksum(xs: List<&2, AppliedEntry>, +fname: String) -> Maybe<&2, String>:
  match xs:
    case Nil{}: None{}
    case Con{e, rest}:
      match e:
        case AppliedEntry{n, c}: pick_checksum(String.eq(n, fname), c, find_applied_checksum(rest, fname))

def check_drift(eq: Bool, fname: String, stored: String, got: String, rest_run: IO(Result<&2, &2, String, MigrateReport>)) -> IO(Result<&2, &2, String, MigrateReport>):
  match eq:
    case True{}: rest_run
    case False{}: IO.pure(Result<&2, &2, String, MigrateReport>, Fail{"migration_drift:" ++ fname ++ ":expected_" ++ stored ++ "_got_" ++ got})

def after_apply_one(fname: String, r: Result<&2, &2, String, Decode.BatchResponse>, cont: List<&2, String> -> IO(Result<&2, &2, String, MigrateReport>), applied_acc: List<&2, String>) -> IO(Result<&2, &2, String, MigrateReport>):
  match r:
    case Fail{e}: IO.pure(Result<&2, &2, String, MigrateReport>, Fail{e})
    case Done{resp}:
      match resp:
        case Decode.BatchErr{e}: IO.pure(Result<&2, &2, String, MigrateReport>, Fail{e})
        case Decode.BatchOk{_}: cont(Con{fname, applied_acc})

def check_applied_mode(
  mode: Mig.LedgerMode,
  fname: String,
  +stored: String,
  +csum: String,
  rest_run: IO(Result<&2, &2, String, MigrateReport>)
) -> IO(Result<&2, &2, String, MigrateReport>):
  match mode:
    case Mig.LedgerWrangler{}: rest_run
    case Mig.LedgerChecksum{}:
      check_drift(String.eq(stored, csum), fname, stored, csum, rest_run)

def run_one_migration_with(
  found: Maybe<&2, String>,
  +cfg: D1Config,
  +mcfg: Mig.MigrationConfig,
  +m: Mig.Migration,
  +applied_at: String,
  applied_acc: List<&2, String>,
  skipped_acc: List<&2, String>,
  cont: List<&2, String> -> List<&2, String> -> IO(Result<&2, &2, String, MigrateReport>)
) -> IO(Result<&2, &2, String, MigrateReport>):
  match found:
    case Some{+stored}:
      +fname : String = Mig.config_filename(mcfg, m)
      +csum : String = Mig.migration_checksum(m)
      check_applied_mode(Mig.config_mode(mcfg), fname, stored, csum, cont(applied_acc, Con{fname, skipped_acc}))
    case None{}:
      +fname : String = Mig.config_filename(mcfg, m)
      steps_with_rec : List<&2, Mig.MigrationStep> = List.append(&2, Mig.MigrationStep, Mig.migration_steps(m), [Mig.MStepQuery{Mig.record_migration_query_for(mcfg, m, applied_at)}])
      payload : String = Batch.encode_stmts(Mig.par_compile_steps(steps_with_rec))
      do IO<Result<&2, &2, String, MigrateReport>>:
        r : Result<&2, &2, String, Decode.BatchResponse> <- exec_payload_cfg(cfg, payload)
        after_apply_one(fname, r, next_app => cont(next_app, skipped_acc), applied_acc)

def run_migrations_loop_with(
  +cfg: D1Config,
  +mcfg: Mig.MigrationConfig,
  +ledger: List<&2, AppliedEntry>,
  ms: List<&2, Mig.Migration>,
  +applied_at: String,
  applied_acc: List<&2, String>,
  skipped_acc: List<&2, String>
) -> IO(Result<&2, &2, String, MigrateReport>):
  match ms:
    case Nil{}:
      IO.pure(Result<&2, &2, String, MigrateReport>, Done{MigrateReport{List.reverse(&2, String, applied_acc), List.reverse(&2, String, skipped_acc)}})
    case Con{+m, rest}:
      run_one_migration_with(
        find_applied_checksum(ledger, Mig.config_filename(mcfg, m)),
        cfg,
        mcfg,
        m,
        applied_at,
        applied_acc,
        skipped_acc,
        next_app => next_skip => run_migrations_loop_with(cfg, mcfg, ledger, rest, applied_at, next_app, next_skip)
      )

def after_ledger_init_with(
  +cfg: D1Config,
  +mcfg: Mig.MigrationConfig,
  ms: List<&2, Mig.Migration>,
  +applied_at: String,
  r: Result<&2, &2, String, Decode.BatchResponse>
) -> IO(Result<&2, &2, String, MigrateReport>):
  match r:
    case Fail{e}: IO.pure(Result<&2, &2, String, MigrateReport>, Fail{e})
    case Done{resp}:
      match resp:
        case Decode.BatchErr{e}: IO.pure(Result<&2, &2, String, MigrateReport>, Fail{e})
        case Decode.BatchOk{sets}:
          ledger : List<&2, AppliedEntry> = rows_to_applied(Decode.result_rows(Decode.BatchOk{sets}, 1n))
          run_migrations_loop_with(cfg, mcfg, ledger, ms, applied_at, Nil{}, Nil{})

def apply_pending_migrations_with(
  +cfg: D1Config,
  +mcfg: Mig.MigrationConfig,
  ms: List<&2, Mig.Migration>,
  +applied_at: String
) -> IO(Result<&2, &2, String, MigrateReport>):
  init_steps : List<&2, Mig.MigrationStep> = [
    Mig.MStepDdl{Mig.ledger_init_ddl_for(mcfg)},
    Mig.MStepQuery{Mig.list_applied_query_for(mcfg)}
  ]
  do IO<Result<&2, &2, String, MigrateReport>>:
    r : Result<&2, &2, String, Decode.BatchResponse> <- exec_payload_cfg(cfg, Batch.encode_stmts(Mig.par_compile_steps(init_steps)))
    after_ledger_init_with(cfg, mcfg, ms, applied_at, r)

def apply_pending_migrations_in_table(+cfg: D1Config, table: String, ms: List<&2, Mig.Migration>, +applied_at: String) -> IO(Result<&2, &2, String, MigrateReport>):
  apply_pending_migrations_with(cfg, Mig.migration_config_table(table), ms, applied_at)

def apply_pending_migrations_wrangler(+cfg: D1Config, table: String, filename_sep: String, ms: List<&2, Mig.Migration>, +applied_at: String) -> IO(Result<&2, &2, String, MigrateReport>):
  apply_pending_migrations_with(cfg, Mig.wrangler_config_for(table, filename_sep), ms, applied_at)

def apply_pending_migrations_cfg(+cfg: D1Config, ms: List<&2, Mig.Migration>, +applied_at: String) -> IO(Result<&2, &2, String, MigrateReport>):
  apply_pending_migrations_with(cfg, Mig.default_migration_config(), ms, applied_at)

def apply_pending_migrations_at(url: String, ms: List<&2, Mig.Migration>, +applied_at: String) -> IO(Result<&2, &2, String, MigrateReport>):
  apply_pending_migrations_cfg(config(url), ms, applied_at)
