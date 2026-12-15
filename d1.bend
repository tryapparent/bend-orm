import Base
import ./compiler/ast.bend as Ast
import ./compiler/migrate.bend as Mig
import ./d1/decode.bend as Decode
import ./d1/client.bend as Client

def exec_batch_at(url: String, qs: List<&2, Ast.Query>) -> IO(Result<&2, &2, String, Decode.BatchResponse>):
  Client.exec_batch_at(url, qs)

def exec_one_at(url: String, q: Ast.Query) -> IO(Result<&2, &2, String, Decode.BatchResponse>):
  Client.exec_one_at(url, q)

def exec_batch_env(env_var: String, fallback_url: String, qs: List<&2, Ast.Query>) -> IO(Result<&2, &2, String, Decode.BatchResponse>):
  Client.exec_batch_env(env_var, fallback_url, qs)

def exec_one_env(env_var: String, fallback_url: String, q: Ast.Query) -> IO(Result<&2, &2, String, Decode.BatchResponse>):
  Client.exec_one_env(env_var, fallback_url, q)

def exec_migration_at(url: String, m: Mig.Migration) -> IO(Result<&2, &2, String, Decode.BatchResponse>):
  Client.exec_migration_at(url, m)

def exec_migrations_at(url: String, ms: List<&2, Mig.Migration>) -> IO(Result<&2, &2, String, Decode.BatchResponse>):
  Client.exec_migrations_at(url, ms)

def exec_migration_env(env_var: String, fallback_url: String, m: Mig.Migration) -> IO(Result<&2, &2, String, Decode.BatchResponse>):
  Client.exec_migration_env(env_var, fallback_url, m)

def exec_migrations_env(env_var: String, fallback_url: String, ms: List<&2, Mig.Migration>) -> IO(Result<&2, &2, String, Decode.BatchResponse>):
  Client.exec_migrations_env(env_var, fallback_url, ms)
