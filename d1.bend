import Base
import ./compiler/ast.bend as Ast
import ./compiler/diff.bend as Diff
import ./compiler/migrate.bend as Mig
import ./d1/decode.bend as Decode
import ./d1/client.bend as Client
import ./d1/cli.bend as Cli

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

def config(url: String) -> Client.D1Config: Client.config(url)
def config_bearer(url: String, token: String) -> Client.D1Config: Client.config_bearer(url, token)
def exec_batch_cfg(cfg: Client.D1Config, qs: List<&2, Ast.Query>) -> IO(Result<&2, &2, String, Decode.BatchResponse>): Client.exec_batch_cfg(cfg, qs)
def exec_one_cfg(cfg: Client.D1Config, q: Ast.Query) -> IO(Result<&2, &2, String, Decode.BatchResponse>): Client.exec_one_cfg(cfg, q)
def exec_batch_chunked(+cfg: Client.D1Config, +max_stmts: Nat, qs: List<&2, Ast.Query>) -> IO(Result<&2, &2, String, List<&2, Decode.ResultSet>>): Client.exec_batch_chunked(cfg, max_stmts, qs)
def classify_sql_error(+msg: String) -> Client.SqlErrKind: Client.classify_sql_error(msg)
def apply_pending_migrations_with(+cfg: Client.D1Config, +mcfg: Mig.MigrationConfig, ms: List<&2, Mig.Migration>, +applied_at: String) -> IO(Result<&2, &2, String, Client.MigrateReport>): Client.apply_pending_migrations_with(cfg, mcfg, ms, applied_at)
def apply_pending_migrations_in_table(+cfg: Client.D1Config, table: String, ms: List<&2, Mig.Migration>, +applied_at: String) -> IO(Result<&2, &2, String, Client.MigrateReport>): Client.apply_pending_migrations_in_table(cfg, table, ms, applied_at)
def apply_pending_migrations_wrangler(+cfg: Client.D1Config, table: String, filename_sep: String, ms: List<&2, Mig.Migration>, +applied_at: String) -> IO(Result<&2, &2, String, Client.MigrateReport>): Client.apply_pending_migrations_wrangler(cfg, table, filename_sep, ms, applied_at)
def apply_pending_migrations_cfg(+cfg: Client.D1Config, ms: List<&2, Mig.Migration>, +applied_at: String) -> IO(Result<&2, &2, String, Client.MigrateReport>): Client.apply_pending_migrations_cfg(cfg, ms, applied_at)
def apply_pending_migrations_at(url: String, ms: List<&2, Mig.Migration>, +applied_at: String) -> IO(Result<&2, &2, String, Client.MigrateReport>): Client.apply_pending_migrations_at(url, ms, applied_at)
def run_migration_cli_with(+cmd: String, +cfg: Client.D1Config, +mcfg: Mig.MigrationConfig, +ms: List<&2, Mig.Migration>, +plan: Maybe<&2, Diff.DiffPlan>, +applied_at: String) -> IO(U32): Cli.run_migration_cli_with(cmd, cfg, mcfg, ms, plan, applied_at)
def run_migration_cli(+cmd: String, +cfg: Client.D1Config, +ms: List<&2, Mig.Migration>, +plan: Maybe<&2, Diff.DiffPlan>, +applied_at: String) -> IO(U32): Cli.run_migration_cli(cmd, cfg, ms, plan, applied_at)
def run_migration_cli_env(+ms: List<&2, Mig.Migration>, +plan: Maybe<&2, Diff.DiffPlan>) -> IO(U32): Cli.run_migration_cli_env(ms, plan)
