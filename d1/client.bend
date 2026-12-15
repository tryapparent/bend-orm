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
